#!/usr/bin/env bash

# Utilizes Neo4j's HTTP API to execute a Cypher query from an input file and provides the results in CSV format.
# Use it when "cypher-shell" is not present, not flexible enough or to avoid an additional dependency.

# It requires "cURL" ( https://curl.se ) and "jq" ( https://stedolan.github.io/jq ) to be installed.
# The environment variable NEO4J_INITIAL_PASSWORD needs to be set.

# Using "cypher-shell" that comes with Neo4j server is much simpler to use:
# cat $cypher_query_file_name | $NEO4J_HOME/bin/cypher-shell -u neo4j -p password --format plain --param "number ⇒ 3"

# Note: These command line arguments are supported:
# -> "filename" of the cypher query file (required, unnamed first argument)
# -> "--no_source_reference" to not append the cypher query file name as last CSV column
# -> any following key=value arguments are used as query parameters

# Note: With GRAPH_DATABASE=Relate the query is sent to Relate's HTTP Query API instead.
#       The server needs to be running (see domains/relate-management/startRelate.sh).

# Requires markdown/formatQueryResultAsMarkdownTable.sh
# Requires domains/relate-management/convertRelateQueryResponse.sh (Relate only)

# Fail on any error ("-e" = exit on first error, "-o pipefail" exist on errors within piped commands)
set -o errexit -o pipefail

## Get this "scripts" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution. 
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
SCRIPTS_DIR=${SCRIPTS_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )} # Repository directory containing the shell scripts
#echo "executeQuery: SCRIPTS_DIR=$SCRIPTS_DIR" >&2

MARKDOWN_SCRIPTS_DIR=${MARKDOWN_SCRIPTS_DIR:-"${SCRIPTS_DIR}/markdown"}
#echo "executeQuery: MARKDOWN_SCRIPTS_DIR=${MARKDOWN_SCRIPTS_DIR}" >&2

# Overrideable Defaults
NEO4J_HTTP_PORT=${NEO4J_HTTP_PORT:-"7474"} # Neo4j HTTP API port for executing queries
NEO4J_HTTP_TRANSACTION_ENDPOINT=${NEO4J_HTTP_TRANSACTION_ENDPOINT:-"db/neo4j/tx/commit"} # Since Neo4j v5: "db/<name>/tx/commit", Neo4j v4: "db/data/transaction/commit"

RELATE_HTTP_HOST=${RELATE_HTTP_HOST:-"127.0.0.1"} # Relate HTTP API host
RELATE_HTTP_PORT=${RELATE_HTTP_PORT:-"7691"}      # Relate HTTP API port
DOMAINS_DIRECTORY=${DOMAINS_DIRECTORY:-"${SCRIPTS_DIR}/../domains"}
GRAPH_DATABASE=${GRAPH_DATABASE:-"Neo4j"}

# Local constants
ERROR_COLOR='\033[0;31m'
NO_COLOR='\033[0m'

# Check if environment variable is set (Relate uses a generated token file instead)
if [ "${GRAPH_DATABASE}" != "Relate" ] && [ -z "${NEO4J_INITIAL_PASSWORD}" ]; then
    echo "executeQuery requires environment variable NEO4J_INITIAL_PASSWORD to be set first. Use 'export NEO4J_INITIAL_PASSWORD=<your-own-password>'." >&2
    exit 1
fi

# Input Arguments: Initialize arguments and set default values for optional ones
cypher_query_file_name=""
no_source_reference=false
omit_query_error_highlighting=false
output_markdown_table=false
query_parameters=""

# Input Arguments: Function to print usage information
print_usage() {
    echo "executeQuery Usage: $0 <filename> [--no-source-reference-column] [--omit-query-error-highlighting] [--output-markdown-table]" >&2
    echo "Options:" >&2
    echo "  --no-source-reference-column: Exclude the source reference column" >&2
    echo "  --omit-query-error-highlighting: Log query errors in same color as infos" >&2
    echo "  --output-markdown-table: Output the result as markdown table instead of CSV" >&2
}

# Input Arguments: Parse the command-line arguments
while [[ $# -gt 0 ]]; do
    arg="$1"
    case $arg in
        --no-source-reference-column)
            no_source_reference=true
            shift
            ;;
        --omit-query-error-highlighting)
            omit_query_error_highlighting=true
            shift
            ;;
        --output-markdown-table)
            output_markdown_table=true
            shift
            ;;
        *)
            if [[ -z "${cypher_query_file_name}" ]]; then
                # Input Arguments: Read the first unnamed input argument containing the name of the cypher file
                cypher_query_file_name="${arg}"
                #echo "Cypher File: $cypher_query_file_name"
                
                # Input Arguments: Check the first input argument to be a valid file
                if [ ! -f "${cypher_query_file_name}" ] ; then
                  echo "executeQuery Error: Invalid cypher query filename ${cypher_query_file_name}." >&2
                  print_usage
                  exit 1
                fi
            else
                # Convert key=value argument to JSON "key": "value" and strip all incoming quotes first
                json_parameter=$(echo "${arg}" | sed "s/[\"\']//g" | awk -F'='  '{ print "\""$1"\": \""$2"\""}'| grep -iv '\"#')
                if [[ -z "${query_parameters}" ]]; then
                  # Add first query parameter directly
                  query_parameters="${json_parameter}"
                else
                  # Append next query parameter separated by a comma and a space 
                  query_parameters="${query_parameters}, ${json_parameter}"
                fi
            fi
            shift
            ;;
    esac
done

#echo "executeQuery: query_parameters: ${query_parameters}"

# Set the color for error messages
error_message_color="${ERROR_COLOR}"
if [ "${omit_query_error_highlighting}" = "true" ] ; then
  error_message_color="${NO_COLOR}"
  echo "executeQuery: Ommiting error highlighting" >&2
fi

# Read the file that contains the Cypher query
original_cypher_query=$(<"${cypher_query_file_name}")
#echo "executeQuery: Original Query: $original_cypher_query"

# Encode the string containing the Cypher query to be used inside JSON using jq ( https://stedolan.github.io/jq )
# Be sure to put double quotes around the original Cypher query to prevent newlines from beeing removed. 
# -R means "raw input"
# -s means "include linebreaks"
# -a means "ascii output"
# . means "output the root of the JSON document"
# Source: https://stackoverflow.com/questions/10053678/escaping-characters-in-bash-for-json
cypher_query=$(echo -n "${original_cypher_query}" | jq -Rsa .)
#echo "executeQuery: Cypher Query JSON Encoded: $cypher_query"

# Select endpoint, credentials and request body of the HTTP API of the graph database
if [ "${GRAPH_DATABASE}" = "Relate" ]; then
  # Relate persists its generated "user:password" credentials next to the database directory
  relate_auth_token_file="${RELATE_DATABASE:-}.auth-token"
  if [ ! -f "${relate_auth_token_file}" ]; then
    echo "executeQuery: Error: Relate auth token file not found: ${relate_auth_token_file} (check RELATE_DATABASE)" >&2
    exit 1
  fi
  query_api_credentials=$(<"${relate_auth_token_file}")
  # curl prompts interactively for a password when "-u" has no password, so fail instead of waiting
  if [[ "${query_api_credentials}" != *:* ]]; then
    echo "executeQuery: Error: Relate auth token file ${relate_auth_token_file} must contain 'user:password'." >&2
    exit 1
  fi
  query_api_url="http://${RELATE_HTTP_HOST}:${RELATE_HTTP_PORT}/db/neo4j/query/v2"
  cypher_query_for_api="{\"statement\":${cypher_query},\"parameters\":{${query_parameters}}}"
else
  query_api_credentials="neo4j:${NEO4J_INITIAL_PASSWORD}"
  query_api_url="http://localhost:${NEO4J_HTTP_PORT}/${NEO4J_HTTP_TRANSACTION_ENDPOINT}"
  # Put the query inside the structure that is expected by the Neo4j HTTP API
  cypher_query_for_api="{\"statements\":[{\"statement\":${cypher_query},\"parameters\":{${query_parameters}},\"includeStats\": false}]}"
fi
#echo "executeQuery: Cypher Query for API: ${cypher_query_for_api}"

# Calls the HTTP API using cURL ( https://curl.se )
if ! cypher_query_result=$(curl --silent -S --fail-with-body -H Accept:application/json -H Content-Type:application/json \
     -u "${query_api_credentials}" \
     "${query_api_url}" \
     -d "${cypher_query_for_api}" 2>&1) ;
then
  echo -e "${error_message_color}${cypher_query_file_name}: ${cypher_query_result}${NO_COLOR}" >&2
  echo -e "${error_message_color}Parameters: ${query_parameters}${NO_COLOR}" >&2
  exit 1
fi
#echo "executeQuery: Cypher Query OK Result: ${cypher_query_result}"

# If there is a error message print it to syserr >&2 in error color
error_message=$( echo "${cypher_query_result}" | jq -r '.errors[0] // empty' )
if [[ -n "${error_message}" ]]; then
  # Set the message color to red if the query errors should be highlighted
  echo -e "${error_message_color}${cypher_query_file_name}: ${error_message}${NO_COLOR}" >&2
  echo -e "${error_message_color}Parameters: ${query_parameters}${NO_COLOR}" >&2
  exit 1
fi

# Convert Relate's response into the Neo4j format so that both share the output formatting below
if [ "${GRAPH_DATABASE}" = "Relate" ]; then
  # shellcheck source=../domains/relate-management/convertRelateQueryResponse.sh
  source "${DOMAINS_DIRECTORY}/relate-management/convertRelateQueryResponse.sh"
  cypher_query_result=$(echo -n "${cypher_query_result}" | convert_relate_response_to_neo4j_format)
fi

if [ "${output_markdown_table}" = "true" ] ; then
  #echo "executeQuery: Will output in Markdown Table Format" >&2
  echo -n "${cypher_query_result}" | "${MARKDOWN_SCRIPTS_DIR}/formatQueryResultAsMarkdownTable.sh"
else
  # Output results in CSV format
  if [ "${no_source_reference}" = true ] ; then
    echo -n "${cypher_query_result}" | jq -r '(.results[0])? | .columns,(.data[].row)? | map(if type == "array" then join(",") else . end) | flatten | @csv'
  else
    repository_root="$(CDPATH=. cd -- "${SCRIPTS_DIR}/.." && pwd -P)"
    cypher_query_file_relative_name="${cypher_query_file_name#${repository_root}/}"
    sourceFileReferenceInfo="Source Cypher File: ${cypher_query_file_relative_name}"
    echo -n "${cypher_query_result}" | jq -r --arg sourceReference "${sourceFileReferenceInfo}" '(.results[0])? | .columns + [$sourceReference], (.data[].row)? + [""]  | map(if type == "array" then join(",") else . end) | flatten | @csv'
  fi
fi