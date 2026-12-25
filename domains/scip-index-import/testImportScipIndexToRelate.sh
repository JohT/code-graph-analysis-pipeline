#!/usr/bin/env bash

# Tests importScipIndexToRelate.sh rebuild behavior when RELATE_DATABASE already exists.
# Verifies skip mode leaves the existing database untouched and rebuild mode recreates it.
# Uses mock RELATE_BIN and mocked query helper scripts. No Neo4j or Relate installation required.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

## Get this "domains/scip-index-import" directory if not already set
SCIP_INDEX_IMPORT_TEST_DIR=${SCIP_INDEX_IMPORT_TEST_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null && pwd -P )}

SCRIPT="${SCIP_INDEX_IMPORT_TEST_DIR}/importScipIndexToRelate.sh"

PASS_COUNT=0
FAIL_COUNT=0
TEMP_DIR=""
MOCK_SCRIPTS_DIR=""
MOCK_RELATE_BIN=""
MOCK_RELATE_LOG=""

function assert_contains() {
    local description="${1}"
    local needle="${2}"
    local haystack="${3}"
    if echo "${haystack}" | grep -qF -- "${needle}"; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}"
        echo "        Expected to find: ${needle}"
        echo "        In output: ${haystack}"
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
}

function assert_file_exists() {
    local description="${1}"
    local file_path="${2}"
    if [ -f "${file_path}" ]; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}"
        echo "        Missing file: ${file_path}"
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
}

function assert_file_not_exists() {
    local description="${1}"
    local file_path="${2}"
    if [ ! -f "${file_path}" ]; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}"
        echo "        Unexpected file: ${file_path}"
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
}

function assert_file_empty() {
    local description="${1}"
    local file_path="${2}"
    if [ ! -s "${file_path}" ]; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}"
        echo "        Expected empty file but found content: ${file_path}"
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
}

function setup() {
    TEMP_DIR=$(mktemp -d)
    MOCK_SCRIPTS_DIR="${TEMP_DIR}/mock-scripts"
    MOCK_RELATE_LOG="${TEMP_DIR}/mock-relate.log"
    MOCK_RELATE_BIN="${TEMP_DIR}/mock-relate.sh"

    mkdir -p "${MOCK_SCRIPTS_DIR}"
    : > "${MOCK_RELATE_LOG}"

    cat > "${MOCK_SCRIPTS_DIR}/executeQueryFunctions.sh" << 'EOF'
#!/usr/bin/env bash
execute_cypher_summarized() {
    :
}
execute_cypher() {
    :
}
EOF

    cat > "${MOCK_SCRIPTS_DIR}/parseCsvFunctions.sh" << 'EOF'
#!/usr/bin/env bash
:
EOF

    chmod +x "${MOCK_SCRIPTS_DIR}/executeQueryFunctions.sh" "${MOCK_SCRIPTS_DIR}/parseCsvFunctions.sh"

    cat > "${MOCK_RELATE_BIN}" << 'EOF'
#!/usr/bin/env bash
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

if [ -z "${MOCK_RELATE_LOG:-}" ]; then
    echo "mock-relate: MOCK_RELATE_LOG not set." >&2
    exit 1
fi

printf '%s\n' "$*" >> "${MOCK_RELATE_LOG}"

if [ "${1:-}" = "import" ]; then
    database_path=""
    shift
    while [ "$#" -gt 0 ]; do
        if [ "${1}" = "--database" ]; then
            database_path="${2:-}"
            shift 2
            continue
        fi
        shift
    done
    if [ -z "${database_path}" ]; then
        echo "mock-relate: Missing --database argument." >&2
        exit 1
    fi
    mkdir -p "${database_path}"
    exit 0
fi

echo "mock-relate: Unexpected command '${1:-}'." >&2
exit 1
EOF

    chmod +x "${MOCK_RELATE_BIN}"
}

function cleanup() {
    if [ -n "${TEMP_DIR}" ] && [ -d "${TEMP_DIR}" ]; then
        rm -rf "${TEMP_DIR}"
    fi
}

function create_required_csv_files() {
    local csv_directory="${1}"
    mkdir -p "${csv_directory}"

    cat > "${csv_directory}/scip_symbol_nodes_admin.csv" << 'EOF'
id:ID,label:LABEL
symbol-1,SemanticCodeIndexInternalSymbol
EOF

    cat > "${csv_directory}/scip_symbol_edges_admin.csv" << 'EOF'
:START_ID,:END_ID,:TYPE,referenceCount:int,edgeType
symbol-1,symbol-1,DEPENDS_ON,1,Use
EOF
}

function run_import() {
    local csv_directory="${1}"
    local data_directory="${2}"
    local relate_database="${3}"
    local rebuild_if_exists="${4}"
    (
        # shellcheck disable=SC2034
        CSV_DIRECTORY="${csv_directory}"
        # shellcheck disable=SC2034
        DATA_DIRECTORY="${data_directory}"
        # shellcheck disable=SC2034
        RELATE_DATABASE="${relate_database}"
        # shellcheck disable=SC2034
        RELATE_BIN="${MOCK_RELATE_BIN}"
        export MOCK_RELATE_LOG
        # shellcheck disable=SC2034
        SCRIPTS_DIR="${MOCK_SCRIPTS_DIR}"
        # shellcheck disable=SC2034
        SCIP_RELATE_REBUILD_IF_EXISTS="${rebuild_if_exists}"
        # shellcheck disable=SC1090
        source "${SCRIPT}"
    ) 2>&1 || true
}

function test_skip_when_database_exists_without_rebuild() {
    echo "--- Test: skip existing database when rebuild flag is false ---"

    local case_dir="${TEMP_DIR}/case-skip"
    local csv_directory="${case_dir}/csv"
    local data_directory="${case_dir}/data"
    local relate_database="${data_directory}/relate-scip.db"
    local marker_file="${relate_database}/existing.marker"

    create_required_csv_files "${csv_directory}"
    mkdir -p "${relate_database}"
    mkdir -p "${data_directory}"
    touch "${marker_file}"
    : > "${MOCK_RELATE_LOG}"

    local output
    output=$(run_import "${csv_directory}" "${data_directory}" "${relate_database}" "false")

    assert_contains "skip message is printed" "skipping import" "${output}"
    assert_file_exists "existing marker file remains after skip" "${marker_file}"
    assert_file_empty "relate import command is not executed during skip" "${MOCK_RELATE_LOG}"
}

function test_rebuild_when_database_exists_with_rebuild_flag() {
    echo "--- Test: rebuild existing database when rebuild flag is true ---"

    local case_dir="${TEMP_DIR}/case-rebuild"
    local csv_directory="${case_dir}/csv"
    local data_directory="${case_dir}/data"
    local relate_database="${data_directory}/relate-scip.db"
    local marker_file="${relate_database}/existing.marker"

    create_required_csv_files "${csv_directory}"
    mkdir -p "${relate_database}"
    mkdir -p "${data_directory}"
    touch "${marker_file}"
    : > "${MOCK_RELATE_LOG}"

    local output
    output=$(run_import "${csv_directory}" "${data_directory}" "${relate_database}" "true")
    local relate_log_contents
    relate_log_contents=$(cat "${MOCK_RELATE_LOG}")

    assert_contains "rebuild message is printed" "Rebuild requested. Removing existing database" "${output}"
    assert_contains "relate import is executed after rebuild" "import" "${relate_log_contents}"
    assert_contains "relate import receives --database argument" "--database" "${relate_log_contents}"
    assert_contains "relate import receives expected database path" "${relate_database}" "${relate_log_contents}"
    assert_file_not_exists "existing marker file is removed by rebuild" "${marker_file}"
}

function summary() {
    echo ""
    if [ "${FAIL_COUNT}" -gt 0 ]; then
        echo "Results: ${PASS_COUNT} passed, ${FAIL_COUNT} FAILED."
        return 1
    fi
    echo "Results: ${PASS_COUNT} passed, ${FAIL_COUNT} failed."
}

function run_all_tests() {
    setup
    trap cleanup EXIT

    test_skip_when_database_exists_without_rebuild
    echo ""
    test_rebuild_when_database_exists_with_rebuild_flag
}

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    run_all_tests
    summary
fi
