#!/usr/bin/env bash

# Provides functions to execute Cypher queries using either "executeQuery.sh" (HTTP API of Neo4j or Relate),
# Neo4j's "cypher-shell", or the Relate CLI.
#
# The active database is selected by the GRAPH_DATABASE environment variable:
#   GRAPH_DATABASE=Neo4j (default) — routes to Neo4j HTTP API
#   GRAPH_DATABASE=Relate          — routes to the Relate interface selected by RELATE_QUERY_INTERFACE:
#                                    "CLI" (default, requires RELATE_BIN and RELATE_DATABASE) or "HTTP" (running server)
#
# Requires executeQuery.sh (for HTTP mode)

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

## Get this "scripts" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution. 
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
SCRIPTS_DIR=${SCRIPTS_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )} # Repository directory containing the shell scripts

# Default GRAPH_DATABASE to Neo4j when not set; never auto-detect
GRAPH_DATABASE=${GRAPH_DATABASE:-"Neo4j"}

# Set by startRelate.sh and stopRelate.sh
RELATE_QUERY_INTERFACE=${RELATE_QUERY_INTERFACE:-"CLI"} # How to query Relate: "CLI" (no server running) or "HTTP" (server running)

# Extract the value of one key out of a "key=value" array e.g. for query parameters. 
# The first argument is the name of the target key.
# All following arguments are the "key=value" parameters.
# Example: `extractQueryParameter "b" "a=1" "b=2" "c=3"` returns `2`
extractQueryParameter() {
    local target_key="${1:-}"
    if [ -z "${target_key}" ]; then
        echo "extractQueryParameter: Error: target_key parameter is required" >&2
        return 1
    fi
    shift # skip first argument containing the target key

    for arg in "${@}"; do
        key=$(echo "$arg" | cut -d'=' -f1)
        value=$(echo "$arg" | cut -d'=' -f2)
        if [ "${key}" = "${target_key}" ]; then
            echo "${value}"
            return 0
        fi
    done
    # Key not found; return silently (consistent with existing behavior of not echoing anything)
    return 0
}

# ============================================================================
# Relate CLI Functions
# ============================================================================

# Validates that RELATE_BIN and RELATE_DATABASE are set and usable before a Relate query
_validate_relate_before_use() {
    if [ -z "${RELATE_BIN:-}" ]; then
        echo "executeQueryFunctions: Error: RELATE_BIN is not set. Run domains/relate-management/setupRelate.sh first." >&2
        return 1
    fi
    if [ ! -x "${RELATE_BIN}" ]; then
        echo "executeQueryFunctions: Error: RELATE_BIN <${RELATE_BIN}> is not executable." >&2
        return 1
    fi
    if [ -z "${RELATE_DATABASE:-}" ]; then
        echo "executeQueryFunctions: Error: RELATE_DATABASE is not set." >&2
        return 1
    fi
}

# Executes a Cypher query file via the Relate CLI and returns CSV output.
# Parameters: <cypher-file> [key=value ...]
_execute_cypher_relate_cli() {
    local cypherFileName="${1}"
    _validate_relate_before_use || return 1

    if [ ! -f "${cypherFileName}" ]; then
        echo "executeQueryFunctions: Error: Cypher file <${cypherFileName}> not found" >&2
        return 1
    fi

    local query
    query=$(cat "${cypherFileName}")

    # --max-rows 0 disables the default 100-row limit so LIMIT in the query is respected
    local -a relate_cmd=("${RELATE_BIN}" "query" "-d" "${RELATE_DATABASE}" "--csv" "--max-rows" "0")

    shift
    while [ $# -gt 0 ]; do
        local arg="${1}"
        if [[ "${arg}" == *"="* ]]; then
            relate_cmd+=("--param" "${arg}")
        fi
        shift
    done

    echo "${query}" | "${relate_cmd[@]}"
}

# Routes a Relate query to the interface selected by RELATE_QUERY_INTERFACE.
# A running server holds the exclusive write lock of the database, so only the HTTP API can write then.
# The CLI is used during import and enrichment, before the server starts.
_execute_cypher_relate() {
    case "${RELATE_QUERY_INTERFACE}" in
        HTTP) execute_cypher_http "${@}" ;;
        CLI) _execute_cypher_relate_cli "${@}" ;;
        *)
            echo "executeQueryFunctions: Error: RELATE_QUERY_INTERFACE <${RELATE_QUERY_INTERFACE}> must be 'CLI' or 'HTTP'." >&2
            return 1
            ;;
    esac
}

# Returns the number of result rows (excluding header) from a Relate query.
_execute_cypher_relate_number_of_lines_in_result() {
    local temp_output
    temp_output=$(_execute_cypher_relate "${@}") || return 1
    local count
    count=$(echo "${temp_output}" | wc -l | awk '{print $1}')
    echo $((count - 1))
}

# Executes a Relate query and prints a summary line with the result count.
_execute_cypher_relate_summarized() {
    local cypherFileName="${1}"
    local results
    results=$(_execute_cypher_relate_number_of_lines_in_result "${@}")
    echo "$(basename -- "${cypherFileName}") (via relate) result lines: ${results}"
}

# Executes a Relate query and exits with an error if no rows are returned.
_execute_cypher_relate_expect_results() {
    local cypherFileName="${1}"
    local results
    results=$(_execute_cypher_relate_number_of_lines_in_result "${@}")
    if [ "${results}" -lt 1 ]; then
        echo "$(basename -- "${cypherFileName}") (via relate) Error: Expected at least one entry but was ${results}" >&2
        exit 1
    fi
}

# Executes each Cypher file in turn and returns the first non-empty result.
# Takes one or more filenames as first arguments followed by optional key=value parameters.
_execute_cypher_relate_queries_until_results() {
    local cypherFileNames=""
    local remaining=""

    while [ $# -gt 0 ]; do
        local arg="${1}"
        if [ "${arg#*"="}" = "${arg}" ]; then
            cypherFileNames+=$'\n'"${arg}"
            shift
        else
            remaining="${*}"
            break
        fi
    done
    cypherFileNames="${cypherFileNames#$'\n'}"

    echo -e "${cypherFileNames}" | while read -r cypherFileName; do
        local results
        # Word splitting intentional: expanding remaining parameters as separate arguments
        # shellcheck disable=SC2086
        results=$(_execute_cypher_relate "${cypherFileName}" ${remaining})

        local resultsCount
        resultsCount=$(echo "${results}" | wc -l)
        resultsCount=$((resultsCount - 1))

        if [ "${resultsCount}" -gt 0 ]; then
            echo -en "${results}"
            break
        fi
    done
}

# ============================================================================
# Default routing — delegates to Relate or Neo4j based on GRAPH_DATABASE
# ============================================================================

# Function to execute a cypher query from the given file (first argument) with the default method
execute_cypher() {
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate "${@}"
    else
        execute_cypher_http "${@}"
    fi
}

# Function to execute a cypher query from the given file (first argument) with the default method and just return the number of results
execute_cypher_summarized() {
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate_summarized "${@}"
    else
        execute_cypher_http_summarized "${@}"
    fi
}

# Function to execute a cypher query from the given file (first argument) with the default method and fail if there is no result
execute_cypher_expect_results() {
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate_expect_results "${@}"
    else
        execute_cypher_http_expect_results "${@}"
    fi
}

# Function to execute all Cypher queries in the given filesnames and returns the first non empty result with the default method.
execute_cypher_queries_until_results() {
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate_queries_until_results "${@}"
    else
        execute_cypher_http_queries_until_results "${@}"
    fi
}

# Function to execute a cypher query and return just the number of result rows.
execute_cypher_number_of_lines_in_result() {
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate_number_of_lines_in_result "${@}"
    else
        execute_cypher_http_number_of_lines_in_result "${@}"
    fi
}

# ============================================================================
# Neo4j HTTP API Functions
# ============================================================================

# Function to execute a cypher query from the given file (first and only argument) using Neo4j's HTTP API
execute_cypher_http() { 
    # (Neo4j HTTP API Script) Execute the Cypher query contained in the file and print the results as CSV
    source "${SCRIPTS_DIR}/executeQuery.sh" "${@}" # "${@}": Get all function arguments and forward them
}

# Function to execute a cypher query from the given file (first and only argument) 
# and returning number of resulting lines using Neo4j's HTTP API
execute_cypher_http_number_of_lines_in_result() {
    local temp_output
    if ! temp_output=$( execute_cypher_http "${@}" ); then # "${@}"= Get all function arguments and forward them
        return 1
    fi
    results=$( echo "${temp_output}" | wc -l | awk '{print $1}' )
    results=$((results - 1))
    echo "${results}"
}

# Function to execute a cypher query from the given file (first and only argument) 
# with a summarized (console) output using Neo4j's HTTP API
execute_cypher_http_summarized() {
    cypherFileName="${1}" # Get the Cypher file name from the first argument
    results=$( execute_cypher_http_number_of_lines_in_result "${@}" ) # "${@}"= Get all function arguments and forward them
    echo "$(basename -- "${cypherFileName}") (via http) result lines: ${results}"
}

# Function to execute a cypher query from the given file (first and only argument) 
# that fails on no result using Neo4j's HTTP API
execute_cypher_http_expect_results() { 
    cypherFileName="${1}" # Get the Cypher file name from the first argument
    results=$( execute_cypher_http_number_of_lines_in_result "${@}" ) # "${@}"= Get all function arguments and forward them
    if [[ "${results}" -lt 1 ]]; then
        echo "$(basename -- "${cypherFileName}") (via http) Error: Expected at least one entry but was ${results}" >&2
        exit 1
    fi
}

# Executes all Cypher queries in the given filesnames and returns the first non empty result.
# If all queries lead to an empty result then the last (empty) result is returned.
# Takes one or more filenames as first arguments followed by optional query parameters (key=value).
execute_cypher_http_queries_until_results() {
    local cypherFileNames=""
    local remaining=""
    
    while [[ $# -gt 0 ]]; do
        arg="${1}" # Get the value of the current argument

        if [ "${arg#*"="}" == "${arg}" ]; then
            # The argument doesn't contain an equal sign and 
            # is therefore considered to be a filename (first arguments).
            cypherFileNames+="\n${arg}"
            shift # iterate to the next argument
        else
            # The argument contains an equal sign and is therefore the first query parameter.
            # Save remaining arguments for use in subshell, then stop processing filenames.
            remaining="${*}"
            break;
        fi
    done
    cypherFileNames="${cypherFileNames#'\n'}" # remove the leading new line character

    # echo -e "debug execute_cypher_http_queries_until_results: ------------------"
    # echo -e "debug execute_cypher_http_queries_until_results: cypherFileNames=${cypherFileNames}"
    # echo -e "debug execute_cypher_http_queries_until_results: remaining=${remaining}"
    # echo -e "debug execute_cypher_http_queries_until_results: ------------------"

    echo -e "${cypherFileNames}" | while read -r cypherFileName; do
        # echo "debug execute_cypher_until_results: execute cypherFileName=${cypherFileName}"
        # Word splitting intentional: expanding remaining parameters as separate arguments
        # shellcheck disable=SC2086
        results=$( execute_cypher_http "${cypherFileName}" ${remaining} )
        # echo "debug execute_cypher_http_queries_until_results: results=${results}"

        resultsCount=$(echo "${results}" | wc -l)
        resultsCount=$((resultsCount - 1))
        # echo "debug execute_cypher_http_queries_until_results: resultsCount=${resultsCount}"

        if [[ "${resultsCount}" -gt 0 ]]; then
        # Return the results when they aren't empty.
            echo -en "${results}"
            break;
        fi    
    done
}

cypher_shell_query_parameters() {
    query_parameters=""
    shift # ignore first argument containing the query file name

    while [[ $# -gt 0 ]]; do
        arg="${1}"
        # Convert key=value argument to JSON "key": "value"
        json_parameter=$(echo "${arg}" | sed "s/[\"\']//g" | awk -F'='  '{print ""$1": \""$2"\""}'| grep -iv '\"#')
        if [[ -z "${query_parameters}" ]]; then
            # Add first query parameter directly
            query_parameters="${json_parameter}"
        else
            # Append next query parameter separated by a comma and a space 
            query_parameters="${query_parameters}, ${json_parameter}"
        fi
        shift # iterate to next argument
    done
    echo "{${query_parameters}}"
}

# Function to execute a cypher query from the given file (first and only argument) using "cypher-shell" provided by Neo4j
execute_cypher_shell() { 
    # Get the Cypher file name from the first argument
    cypherFileName="${1}"

    # Check if NEO4J_BIN exists
    if [ ! -d "${NEO4J_BIN}" ] ; then
        echo "executeQuery: Error: Neo4j Binary Directory <${NEO4J_BIN}> doesn't exist. Please run setupNeo4j.sh first." >&2
        exit 1
    fi

    # Extract query parameters out of the key=value pair arguments that follow the first argument (query filename)
    query_parameters=$(cypher_shell_query_parameters "${@}")
    echo "executeQuery: query_parameters=${query_parameters}"

    # (Neo4j Cypher Shell CLI) Execute the Cypher query contained in the file and print the results as CSV
    cat $cypherFileName | NEO4J_HOME="${NEO4J_DIRECTORY}" ${NEO4J_BIN}/cypher-shell -u neo4j -p "${NEO4J_INITIAL_PASSWORD}" --format plain --param "${query_parameters}" || exit 1

    # Display the name of the Cypher file without its path at the bottom of the CSV (or console) separated by an empty line
    echo ""
    echo "\"Source Cypher File:\",\"$(basename -- "${cypherFileName}")\""
}

# Function to execute a cypher query from the given file (first and only argument) 
# and returning number of resulting lines using "cypher-shell" provided by Neo4j
execute_cypher_shell_number_of_lines_in_result() {
    results=$( execute_cypher_http "${@}" | wc -l | awk '{print $1}' ) # "${@}"= Get all function arguments and forward them
    results=$((results - 1))
    echo "${results}"
}

# Function to execute a cypher query from the given file (first and only argument) 
# with a summarized (console) output using "cypher-shell" provided by Neo4j
execute_cypher_shell_summarized() { 
    cypherFileName="${1}" # Get the Cypher file name from the first argument
    results=$( execute_cypher_shell_number_of_lines_in_result "${@}" ) # "${@}"= Get all function arguments and forward them
    echo "$(basename -- "${cypherFileName}") (via cypher-shell) result lines: ${results}"
}

# Function to execute a cypher query from the given file (first and only argument) that fails on no result using "cypher-shell" provided by Neo4j
execute_cypher_shell_expect_results() { 
    cypherFileName="${1}"  # Get the Cypher file name from the first argument
    results=$( execute_cypher_shell_number_of_lines_in_result "${@}" ) # "${@}"= Get all function arguments and forward them
    if [[ "${results}" -lt 1 ]]; then
        echo "$(basename -- "${cypherFileName}") (via cypher-shell) Error: Expected at least one entry but was ${results}" >&2
        exit 1
    fi
}

# Executes all Cypher queries in the given filesnames and returns the first non empty result using "cypher-shell" provided by Neo4j.
# If all queries lead to an empty result then the last (empty) result is returned.
# Takes one or more filenames as first arguments followed by optional query parameters (key=value).
execute_cypher_shell_queries_until_results() {
    local cypherFileNames=""
    
    while [[ $# -gt 0 ]]; do
        arg="${1}" # Get the value of the current argument

        if [ "${arg#*"="}" == "${arg}" ]; then
            # The argument doesn't contain an equal sign and 
            # is therefore considered to be a filename (first arguments).
            cypherFileNames+="\n${arg}"
        else
            # The argument contains an equal sign and is therefore the first query parameter.
            # Keep the argument pointer unchanged (no shift) to use ${@} for all remaining arguments.
            break;
        fi
        shift # iterate to the next argument
    done
    cypherFileNames="${cypherFileNames#'\n'}" # remove the leading new line character

    # echo -e "debug execute_cypher_shell_queries_until_results: ------------------"
    # echo -e "debug execute_cypher_shell_queries_until_results: cypherFileNames=${cypherFileNames}"
    # echo -e "debug execute_cypher_shell_queries_until_results: additional arguments=${*}"
    # echo -e "debug execute_cypher_shell_queries_until_results: ------------------"

    echo -e "${cypherFileNames}" | while read -r cypherFileName; do
        # echo "debug execute_cypher_until_results: execute cypherFileName=${cypherFileName}"
        results=$( execute_cypher_shell "${cypherFileName}" "${@}" )
        # echo "debug execute_cypher_shell_queries_until_results: results=${results}"

        resultsCount=$(echo "${results}" | wc -l)
        resultsCount=$((resultsCount - 1))
        # echo "debug execute_cypher_shell_queries_until_results: resultsCount=${resultsCount}"

        if [[ "${resultsCount}" -gt 0 ]]; then
        # Return the results when they aren't empty.
            echo -en "${results}"
            break;
        fi    
    done
}