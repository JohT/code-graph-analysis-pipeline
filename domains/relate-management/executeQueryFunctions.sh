#!/usr/bin/env bash

# Provides functions to execute Cypher queries using either Neo4j or Relate database.
# 
# This version supports both Neo4j (default) and Relate via the GRAPH_DATABASE environment variable.
# - GRAPH_DATABASE=Neo4j (default): uses Neo4j's HTTP API or cypher-shell
# - GRAPH_DATABASE=Relate: uses Relate CLI (requires RELATE_BIN to be set)
#
# Requires:
# - detectRelateConfiguration.sh (for auto-detection of GRAPH_DATABASE, RELATE_BIN, RELATE_DATABASE)
# - executeQuery.sh (for Neo4j HTTP API mode)

# Fail on any error ("-e" = exit on first error, "-o pipefail" exist on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

## Get this "scripts" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution. 
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
SCRIPTS_DIR=${SCRIPTS_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )} # Repository directory containing the shell scripts

# Source auto-detection logic (must be before validation)
source "${SCRIPTS_DIR}/detectRelateConfiguration.sh"

# Validate Relate configuration before using it
_validate_relate_before_use() {
    if [ -z "${RELATE_BIN}" ]; then
        echo "executeQueryFunctions: Error: RELATE_BIN not found. Set TOOLS_DIRECTORY to point to Relate installation." >&2
        return 1
    fi
    if [ ! -x "${RELATE_BIN}" ]; then
        echo "executeQueryFunctions: Error: RELATE_BIN <${RELATE_BIN}> is not executable" >&2
        return 1
    fi
    if [ -z "${RELATE_DATABASE}" ]; then
        echo "executeQueryFunctions: Error: RELATE_DATABASE environment variable is not set" >&2
        return 1
    fi
}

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

# Execute a Cypher query file using Relate CLI and return CSV output
_execute_cypher_relate() {
    _validate_relate_before_use || return 1
    
    local cypherFileName="${1}"
    
    if [ ! -f "${cypherFileName}" ]; then
        echo "executeQueryFunctions: Error: Cypher file <${cypherFileName}> not found" >&2
        return 1
    fi

    # Read the query from the file
    local query
    query=$(cat "${cypherFileName}")
    
    # Build relate command with database flag
    # --max-rows 0: disable default row limit (100) so queries with LIMIT are not prematurely truncated
    local relate_cmd=("${RELATE_BIN}" "query" "-d" "${RELATE_DATABASE}" "--csv" "--max-rows" "0")
    
    # Add query parameters if provided (key=value arguments after the filename)
    shift
    while [[ $# -gt 0 ]]; do
        local arg="${1}"
        if [[ "${arg}" == *"="* ]]; then
            # Extract key and value from key=value format
            local key="${arg%%=*}"
            local value="${arg#*=}"
            # Add as Relate parameter
            relate_cmd+=("--param" "${key}=${value}")
        fi
        shift
    done
    
    # Execute the query and return CSV output
    echo "${query}" | "${relate_cmd[@]}" || return 1
}

# Execute a Cypher query file using Relate CLI and return number of result lines
_execute_cypher_relate_number_of_lines_in_result() {
    local temp_output
    if ! temp_output=$(_execute_cypher_relate "${@}"); then
        return 1
    fi
    local results
    results=$(echo "${temp_output}" | wc -l | awk '{print $1}')
    results=$((results - 1))
    echo "${results}"
}

# Function to execute a cypher query - delegates to database-specific implementation
execute_cypher() { 
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate "${@}"
    else
        execute_cypher_http "${@}"
    fi
}

# Function to execute a cypher query and return just the number of results
execute_cypher_summarized() { 
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate_summarized "${@}"
    else
        execute_cypher_http_summarized "${@}"
    fi
}

# Relate-specific: summarized output
_execute_cypher_relate_summarized() {
    local cypherFileName="${1}"
    local results
    results=$(_execute_cypher_relate_number_of_lines_in_result "${@}")
    echo "$(basename -- "${cypherFileName}") (via relate) result lines: ${results}"
}

# Function to execute a cypher query and fail if there is no result
execute_cypher_expect_results() { 
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate_expect_results "${@}"
    else
        execute_cypher_http_expect_results "${@}"
    fi
}

# Function to execute all Cypher queries in the given filenames and return the first non-empty result
execute_cypher_queries_until_results() { 
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate_queries_until_results "${@}"
    else
        execute_cypher_http_queries_until_results "${@}"
    fi
}

# Function to execute a cypher query and return the number of result lines
execute_cypher_number_of_lines_in_result() { 
    if [ "${GRAPH_DATABASE}" = "Relate" ]; then
        _execute_cypher_relate_number_of_lines_in_result "${@}"
    else
        _execute_cypher_http_number_of_lines_in_result "${@}"
    fi
}

# Relate-specific: fail on no results
_execute_cypher_relate_expect_results() {
    local cypherFileName="${1}"
    local results
    results=$(_execute_cypher_relate_number_of_lines_in_result "${@}")
    if [[ "${results}" -lt 1 ]]; then
        echo "$(basename -- "${cypherFileName}") (via relate) Error: Expected at least one entry but was ${results}" >&2
        exit 1
    fi
}

# Relate-specific: execute queries until results
_execute_cypher_relate_queries_until_results() {
    local cypherFileNames=""
    local remaining=""
    
    while [[ $# -gt 0 ]]; do
        local arg="${1}"

        if [ "${arg#*"="}" == "${arg}" ]; then
            # The argument doesn't contain an equal sign and 
            # is therefore considered to be a filename (first arguments).
            cypherFileNames+="\n${arg}"
            shift
        else
            # The argument contains an equal sign and is therefore the first query parameter.
            # Save remaining arguments for use in subshell, then stop processing filenames.
            remaining="${*}"
            break;
        fi
    done
    cypherFileNames="${cypherFileNames#'\n'}"

    echo -e "${cypherFileNames}" | while read -r cypherFileName; do
        # Word splitting intentional: expanding remaining parameters as separate arguments
        # shellcheck disable=SC2086
        local results
        results=$(_execute_cypher_relate "${cypherFileName}" ${remaining})
        
        local resultsCount
        resultsCount=$(echo "${results}" | wc -l)
        resultsCount=$((resultsCount - 1))

        if [[ "${resultsCount}" -gt 0 ]]; then
            # Return the results when they aren't empty.
            echo -en "${results}"
            break;
        fi    
    done
}

# ============================================================================
# Neo4j HTTP API Functions (unchanged from original)
# ============================================================================

# Function to execute a cypher query from the given file (first argument) with the default method
# (These are the original Neo4j implementations, kept for backward compatibility)

# Function to execute a cypher query from the given file (first and only argument) using Neo4j's HTTP API
execute_cypher_http() { 
    # (Neo4j HTTP API Script) Execute the Cypher query contained in the file and print the results as CSV
    source "${SCRIPTS_DIR}/../scripts/executeQuery.sh" "${@}" # "${@}": Get all function arguments and forward them
}

# Function to execute a cypher query from the given file (first and only argument) 
# and returning number of resulting lines using Neo4j's HTTP API
_execute_cypher_http_number_of_lines_in_result() {
    local temp_output
    if ! temp_output=$( execute_cypher_http "${@}" ); then # "${@}"= Get all function arguments and forward them
        return 1
    fi
    local results
    results=$( echo "${temp_output}" | wc -l | awk '{print $1}' )
    results=$((results - 1))
    echo "${results}"
}

# Function to execute a cypher query from the given file (first and only argument) 
# with a summarized (console) output using Neo4j's HTTP API
execute_cypher_http_summarized() {
    local cypherFileName="${1}" # Get the Cypher file name from the first argument
    local results
    results=$( _execute_cypher_http_number_of_lines_in_result "${@}" ) # "${@}"= Get all function arguments and forward them
    echo "$(basename -- "${cypherFileName}") (via http) result lines: ${results}"
}

# Function to execute a cypher query from the given file (first and only argument) 
# that fails on no result using Neo4j's HTTP API
execute_cypher_http_expect_results() { 
    local cypherFileName="${1}" # Get the Cypher file name from the first argument
    local results
    results=$( _execute_cypher_http_number_of_lines_in_result "${@}" ) # "${@}"= Get all function arguments and forward them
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
        local arg="${1}" # Get the value of the current argument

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

    echo -e "${cypherFileNames}" | while read -r cypherFileName; do
        # Word splitting intentional: expanding remaining parameters as separate arguments
        # shellcheck disable=SC2086
        local results
        results=$( execute_cypher_http "${cypherFileName}" ${remaining} )

        local resultsCount
        resultsCount=$(echo "${results}" | wc -l)
        resultsCount=$((resultsCount - 1))

        if [[ "${resultsCount}" -gt 0 ]]; then
        # Return the results when they aren't empty.
            echo -en "${results}"
            break;
        fi    
    done
}

cypher_shell_query_parameters() {
    local query_parameters=""
    shift # ignore first argument containing the query file name

    while [[ $# -gt 0 ]]; do
        local arg="${1}"
        # Convert key=value argument to JSON "key": "value"
        local json_parameter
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
    local cypherFileName="${1}"

    # Check if NEO4J_BIN exists
    if [ ! -d "${NEO4J_BIN}" ] ; then
        echo "executeQuery: Error: Neo4j Binary Directory <${NEO4J_BIN}> doesn't exist. Please run setupNeo4j.sh first." >&2
        exit 1
    fi

    # Extract query parameters out of the key=value pair arguments that follow the first argument (query filename)
    local query_parameters
    query_parameters=$(cypher_shell_query_parameters "${@}")
    echo "executeQuery: query_parameters=${query_parameters}"

    # (Neo4j Cypher Shell CLI) Execute the Cypher query contained in the file and print the results as CSV
    cat "${cypherFileName}" | NEO4J_HOME="${NEO4J_DIRECTORY}" ${NEO4J_BIN}/cypher-shell -u neo4j -p "${NEO4J_INITIAL_PASSWORD}" --format plain --param "${query_parameters}" || exit 1

    # Display the name of the Cypher file without its path at the bottom of the CSV (or console) separated by an empty line
    echo ""
    echo "\"Source Cypher File:\",\"$(basename -- "${cypherFileName}")\""
}

# Function to execute a cypher query from the given file (first and only argument) 
# and returning number of resulting lines using "cypher-shell" provided by Neo4j
_execute_cypher_shell_number_of_lines_in_result() {
    local results
    results=$( execute_cypher_http "${@}" | wc -l | awk '{print $1}' ) # "${@}"= Get all function arguments and forward them
    results=$((results - 1))
    echo "${results}"
}

# Function to execute a cypher query from the given file (first and only argument) 
# with a summarized (console) output using "cypher-shell" provided by Neo4j
execute_cypher_shell_summarized() { 
    local cypherFileName="${1}" # Get the Cypher file name from the first argument
    local results
    results=$( _execute_cypher_shell_number_of_lines_in_result "${@}" ) # "${@}"= Get all function arguments and forward them
    echo "$(basename -- "${cypherFileName}") (via cypher-shell) result lines: ${results}"
}

# Function to execute a cypher query from the given file (first and only argument) that fails on no result using "cypher-shell" provided by Neo4j
execute_cypher_shell_expect_results() { 
    local cypherFileName="${1}"  # Get the Cypher file name from the first argument
    local results
    results=$( _execute_cypher_shell_number_of_lines_in_result "${@}" ) # "${@}"= Get all function arguments and forward them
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
        local arg="${1}" # Get the value of the current argument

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

    echo -e "${cypherFileNames}" | while read -r cypherFileName; do
        local results
        results=$( execute_cypher_shell "${cypherFileName}" "${@}" )

        local resultsCount
        resultsCount=$(echo "${results}" | wc -l)
        resultsCount=$((resultsCount - 1))

        if [[ "${resultsCount}" -gt 0 ]]; then
        # Return the results when they aren't empty.
            echo -en "${results}"
            break;
        fi    
    done
}
