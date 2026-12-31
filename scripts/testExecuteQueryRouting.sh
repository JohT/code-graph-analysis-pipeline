#!/usr/bin/env bash

# Tests that "executeQueryFunctions.sh" selects the Relate query interface only by RELATE_QUERY_INTERFACE.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

SCRIPTS_DIR=${SCRIPTS_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null && pwd -P )}

# Prints the interface a query is routed to. The interfaces themselves are replaced to not need a database.
# Parameters: environment variable assignments for the routing
route_query() {
    env "${@}" SCRIPTS_DIR="${SCRIPTS_DIR}" bash -c '
        source "${SCRIPTS_DIR}/executeQueryFunctions.sh"
        execute_cypher_http() { echo "HTTP"; }
        _execute_cypher_relate_cli() { echo "CLI"; }
        GRAPH_DATABASE="Relate" execute_cypher "query.cypher"
    ' 2>/dev/null || echo "failed"
}

assert_route() {
    local description="${1}"
    local expected="${2}"
    local actual
    shift 2
    actual=$(route_query "${@}")
    if [ "${actual}" != "${expected}" ]; then
        echo "testExecuteQueryRouting: FAILED: ${description}. Expected <${expected}>, got <${actual}>." >&2
        exit 1
    fi
    echo "testExecuteQueryRouting: PASSED: ${description}"
}

unset RELATE_QUERY_INTERFACE RELATE_BOLT_URI

assert_route "CLI is the default" "CLI" "IGNORED="
assert_route "A Bolt URI alone doesn't select HTTP" "CLI" "RELATE_BOLT_URI=bolt://127.0.0.1:7692"
assert_route "HTTP is selected explicitly" "HTTP" "RELATE_QUERY_INTERFACE=HTTP"
assert_route "An unknown interface is rejected" "failed" "RELATE_QUERY_INTERFACE=Bolt"
