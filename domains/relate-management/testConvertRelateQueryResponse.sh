#!/usr/bin/env bash

# Tests convertRelateQueryResponse.sh. Does not require a running Relate server.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
set -o errexit -o pipefail

SCRIPT_NAME=$(basename "${0}")

# CDPATH reduces the scope of cd to prevent unintended directory changes.
TEST_DIRECTORY=$(CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd -P)

# shellcheck source=convertRelateQueryResponse.sh
source "${TEST_DIRECTORY}/convertRelateQueryResponse.sh"

assert_conversion() {
    local test_name="${1}"
    local relate_response="${2}"
    local expected="${3}"
    local actual
    echo "${SCRIPT_NAME}: ${test_name}"
    actual=$(echo "${relate_response}" | convert_relate_response_to_neo4j_format)
    if [ "${actual}" != "${expected}" ]; then
        echo "${SCRIPT_NAME}: ${test_name}: expected <${expected}> but got <${actual}>" >&2
        exit 1
    fi
}

assert_conversion "converts columns and rows" \
    '{"data":{"fields":["name","count"],"values":[["a",1],["b",null]]},"bookmarks":[]}' \
    '{"results":[{"columns":["name","count"],"data":[{"row":["a",1]},{"row":["b",null]}]}]}'

assert_conversion "keeps list values" \
    '{"data":{"fields":["list"],"values":[[[1,2]]]}}' \
    '{"results":[{"columns":["list"],"data":[{"row":[[1,2]]}]}]}'

assert_conversion "keeps columns of an empty result" \
    '{"data":{"fields":["name"],"values":[]}}' \
    '{"results":[{"columns":["name"],"data":[]}]}'

echo "${SCRIPT_NAME}: Tests finished successfully."
