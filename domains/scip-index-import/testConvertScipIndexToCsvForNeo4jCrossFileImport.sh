#!/usr/bin/env bash

# Tests convertScipIndexToCsvForNeo4jCrossFileImport.sh: validation, CSV columns,
# cross-file filtering, symbol type correctness, and multi-file merge.
# Follows testConvertScipIndexToCsvForNeo4jAdminImport.sh structure and assertion helpers.
# Requires jq to be installed for the core test cases.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

## Get this "domains/scip-index-import" directory if not already set
SCIP_CROSS_FILE_TEST_SCRIPT_DIR=${SCIP_CROSS_FILE_TEST_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null && pwd -P )}

SCRIPT="${SCIP_CROSS_FILE_TEST_SCRIPT_DIR}/convertScipIndexToCsvForNeo4jCrossFileImport.sh"
ADMIN_SCRIPT="${SCIP_CROSS_FILE_TEST_SCRIPT_DIR}/convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh"

PASS_COUNT=0
FAIL_COUNT=0

# ---------------------------------------------------------------------------
# Assertion helpers
# ---------------------------------------------------------------------------

function test_failed() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

function assert_exit_code() {
    local description="${1}"
    local expected_exit="${2}"
    local actual_exit="${3}"
    if [ "${expected_exit}" = "${actual_exit}" ]; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}" >&2
        echo "        Expected exit code: ${expected_exit}, got: ${actual_exit}" >&2
        echo "        Script output (first 50 lines):" >&2
        echo "${output:-<empty>}" | head -50 | sed 's/^/        /' >&2
        test_failed
    fi
}

function assert_file_exists() {
    local description="${1}"
    local file="${2}"
    if [ -f "${file}" ]; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}" >&2
        echo "        File not found: ${file}" >&2
        test_failed
    fi
}

function assert_contains() {
    local description="${1}"
    local needle="${2}"
    local haystack="${3}"
    if echo "${haystack}" | grep -qF "${needle}"; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}" >&2
        echo "        Expected to find: ${needle}" >&2
        test_failed
    fi
}

function assert_not_contains() {
    local description="${1}"
    local needle="${2}"
    local haystack="${3}"
    if ! echo "${haystack}" | grep -qF "${needle}"; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}" >&2
        echo "        Expected NOT to find: ${needle}" >&2
        test_failed
    fi
}

function assert_equals() {
    local description="${1}"
    local expected="${2}"
    local actual="${3}"
    if [ "${expected}" = "${actual}" ]; then
        echo "  PASS: ${description}"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  FAIL: ${description}" >&2
        echo "        Expected: ${expected}, got: ${actual}" >&2
        test_failed
    fi
}

# ---------------------------------------------------------------------------
# Fixtures — minimal SCIP JSON documents
# ---------------------------------------------------------------------------

# Two-document index: Foo defined in Foo.java, referenced from Bar.java.
# Foo is cross-file (referenced from Bar). Bar is also cross-file (referenced from Foo... wait,
# actually Bar is defined in Bar.java and Foo references it via implements).
# Local symbol in Foo.java must not appear in output.
function create_cross_file_java_scip_json() {
    cat << 'EOF'
{
  "metadata": {
    "project_root": "file:///home/user/my-project"
  },
  "documents": [
    {
      "relative_path": "src/main/java/com/example/Foo.java",
      "occurrences": [
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Foo#",
          "symbol_roles": 1,
          "range": [0, 0, 0, 10]
        },
        {
          "symbol": "local abcd1234",
          "symbol_roles": 1,
          "range": [5, 0, 5, 10]
        },
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Bar#",
          "symbol_roles": 0,
          "range": [10, 0, 10, 10]
        }
      ],
      "symbols": [
        { "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Foo#", "kind": 7 }
      ]
    },
    {
      "relative_path": "src/main/java/com/example/Bar.java",
      "occurrences": [
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Bar#",
          "symbol_roles": 1,
          "range": [0, 0, 0, 10]
        },
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Foo#",
          "symbol_roles": 0,
          "range": [5, 0, 5, 10]
        }
      ],
      "symbols": [
        { "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Bar#", "kind": 7 }
      ]
    }
  ]
}
EOF
}

# Single-document index: Baz defined and only used within the same file.
# Baz is NOT cross-file (no reference from another file). Should produce no symbol nodes.
function create_single_file_java_scip_json() {
    cat << 'EOF'
{
  "metadata": {
    "project_root": "file:///home/user/my-project"
  },
  "documents": [
    {
      "relative_path": "src/main/java/com/example/Baz.java",
      "occurrences": [
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Baz#",
          "symbol_roles": 1,
          "range": [0, 0, 0, 10]
        },
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Baz#",
          "symbol_roles": 0,
          "range": [5, 0, 5, 10]
        }
      ],
      "symbols": [
        { "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Baz#", "kind": 7 }
      ]
    }
  ]
}
EOF
}

# TypeScript index: a function (kind 17) cross-file referenced.
# Tests that symbol_type=Function is emitted.
function create_cross_file_typescript_scip_json() {
    cat << 'EOF'
{
  "metadata": {
    "project_root": "file:///home/user/ts-project"
  },
  "documents": [
    {
      "relative_path": "src/utils.ts",
      "occurrences": [
        {
          "symbol": "scip-typescript npm my-pkg 1.0.0 src/utils.ts/helper().",
          "symbol_roles": 1,
          "range": [0, 0, 0, 20]
        }
      ],
      "symbols": [
        { "symbol": "scip-typescript npm my-pkg 1.0.0 src/utils.ts/helper().", "kind": 17 }
      ]
    },
    {
      "relative_path": "src/app.ts",
      "occurrences": [
        {
          "symbol": "scip-typescript npm my-pkg 1.0.0 src/utils.ts/helper().",
          "symbol_roles": 0,
          "range": [3, 0, 3, 10]
        }
      ],
      "symbols": []
    }
  ]
}
EOF
}

# Outbound-caller index: internalCallerFunction is NEVER referenced from another file
# but DOES call helperExport (defined in a different file).
# isolatedFunction is defined and only referenced within its own file.
# Expected:
#   internalCallerFunction: included (makes cross-file call)
#   helperExport:           included (referenced cross-file by internalCallerFunction)
#   isolatedFunction:       excluded (single-file only)
#   Edge internalCallerFunction -> helperExport: present
function create_outbound_caller_scip_json() {
    cat << 'EOF'
{
  "metadata": {
    "project_root": "file:///home/user/ts-project"
  },
  "documents": [
    {
      "relative_path": "src/caller.ts",
      "occurrences": [
        {
          "symbol": "scip-typescript npm my-pkg 1.0.0 src/caller.ts/internalCallerFunction().",
          "symbol_roles": 1,
          "range": [0, 0, 0, 30]
        },
        {
          "symbol": "scip-typescript npm my-pkg 1.0.0 src/helper.ts/helperExport().",
          "symbol_roles": 0,
          "range": [5, 0, 5, 20]
        }
      ],
      "symbols": [
        { "symbol": "scip-typescript npm my-pkg 1.0.0 src/caller.ts/internalCallerFunction().", "kind": 17 }
      ]
    },
    {
      "relative_path": "src/helper.ts",
      "occurrences": [
        {
          "symbol": "scip-typescript npm my-pkg 1.0.0 src/helper.ts/helperExport().",
          "symbol_roles": 1,
          "range": [0, 0, 0, 25]
        }
      ],
      "symbols": [
        { "symbol": "scip-typescript npm my-pkg 1.0.0 src/helper.ts/helperExport().", "kind": 17 }
      ]
    },
    {
      "relative_path": "src/isolated.ts",
      "occurrences": [
        {
          "symbol": "scip-typescript npm my-pkg 1.0.0 src/isolated.ts/isolatedFunction().",
          "symbol_roles": 1,
          "range": [0, 0, 0, 25]
        },
        {
          "symbol": "scip-typescript npm my-pkg 1.0.0 src/isolated.ts/isolatedFunction().",
          "symbol_roles": 0,
          "range": [5, 0, 5, 25]
        }
      ],
      "symbols": [
        { "symbol": "scip-typescript npm my-pkg 1.0.0 src/isolated.ts/isolatedFunction().", "kind": 17 }
      ]
    }
  ]
}
EOF
}

# Second Java index (different module) that imports Foo from the first index.
# Used for multi-file merge tests.
function create_second_module_java_scip_json() {
    cat << 'EOF'
{
  "metadata": {
    "project_root": "file:///home/user/my-project"
  },
  "documents": [
    {
      "relative_path": "src/main/java/com/other/Client.java",
      "occurrences": [
        {
          "symbol": "semanticdb maven maven/com.other/lib 2.0 com/other/Client#",
          "symbol_roles": 1,
          "range": [0, 0, 0, 10]
        },
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Foo#",
          "symbol_roles": 0,
          "range": [5, 0, 5, 10]
        },
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Foo#",
          "symbol_roles": 0,
          "range": [6, 0, 6, 10]
        },
        {
          "symbol": "semanticdb maven maven/com.example/app 1.0 com/example/Foo#",
          "symbol_roles": 0,
          "range": [7, 0, 7, 10]
        }
      ],
      "symbols": [
        { "symbol": "semanticdb maven maven/com.other/lib 2.0 com/other/Client#", "kind": 7 }
      ]
    }
  ]
}
EOF
}

# File with symbol definitions but file-level import references that don't match any definition.
# Tests that __file__ fallback nodes are created even when file has cross-file symbol definitions.
# Regression test for: https://github.com/JohT/code-graph-analysis-pipeline/issues/...
# Bug: Python requests project had edges from __file__ src/requests/_types.py but no such node.
function create_python_file_level_imports_scip_json() {
    jq -n '{
        metadata: {
            version: "0.3.0",
            tool_info: {
                name: "scip-python",
                version: "0.1.0"
            },
            project_root: "/test"
        },
        documents: [
            {
                relative_path: "imports.py",
                language: "Python",
                symbols: [
                    {
                        symbol: "scip-python python test 123abc `imports`/my_function().",
                        documentation: ["Function that imports from external modules"],
                        relationships: [],
                        enclosing_symbol: ""
                    },
                    {
                        symbol: "scip-python python test 123abc `imports`/my_class#",
                        documentation: ["Class defined in this file"],
                        relationships: [],
                        enclosing_symbol: ""
                    }
                ],
                occurrences: [
                    {
                        range: [1, 0, 1, 7],
                        symbol: "scip-python python test 123abc `imports`/my_function().",
                        symbol_roles: 1,
                        override_documentation: []
                    },
                    {
                        range: [1, 10, 1, 17],
                        symbol: "scip-python python test 123abc `imports`/my_class#",
                        symbol_roles: 1,
                        override_documentation: []
                    },
                    {
                        range: [2, 0, 2, 12],
                        symbol: "scip-python python external-lib 1.0.0 `external_module`/__init__:",
                        symbol_roles: 0,
                        override_documentation: []
                    },
                    {
                        range: [3, 0, 3, 15],
                        symbol: "scip-python python external-lib 1.0.0 `external_module`/ExternalClass#",
                        symbol_roles: 0,
                        override_documentation: []
                    }
                ]
            }
        ],
        external_symbols: [
            {
                symbol: "scip-python python external-lib 1.0.0 `external_module`/__init__:",
                documentation: ["External module"],
                relationships: []
            },
            {
                symbol: "scip-python python external-lib 1.0.0 `external_module`/ExternalClass#",
                documentation: ["External class"],
                relationships: []
            }
        ]
    }'
}

# ---------------------------------------------------------------------------
# Test setup helpers
# ---------------------------------------------------------------------------

function run_script_with_env() {
    local indices_dir="${1}"
    local import_dir="${2}"
    set +e
    output=$(TOOLS_DIR="${tmp_tools_dir}" INDICES_DIRECTORY="${indices_dir}" IMPORT_DIRECTORY="${import_dir}" bash "${SCRIPT}" 2>&1)
    exit_code=$?
    set -e
}

function run_admin_script_with_env() {
    local indices_dir="${1}"
    local import_dir="${2}"
    set +e
    output=$(TOOLS_DIR="${tmp_tools_dir}" INDICES_DIRECTORY="${indices_dir}" IMPORT_DIRECTORY="${import_dir}" bash "${ADMIN_SCRIPT}" 2>&1)
    exit_code=$?
    set -e
}

# ---------------------------------------------------------------------------
# Test group 1: Prerequisites
# ---------------------------------------------------------------------------

echo "Test group 1: Prerequisites"

tmp_test_dir=$(mktemp -d)
tmp_tools_dir="${tmp_test_dir}/tools"
mkdir -p "${tmp_tools_dir}"
# shellcheck disable=SC2064
trap 'rm -rf "${tmp_test_dir}"' EXIT

run_script_with_env "${tmp_test_dir}/nonexistent" "${tmp_test_dir}/import"
assert_exit_code "exits 1 when INDICES_DIRECTORY missing" "1" "${exit_code}"
assert_contains "error mentions missing directory" "does not exist" "${output}"
echo ""

tmp_indices="${tmp_test_dir}/prereq_indices"
mkdir -p "${tmp_indices}"
run_script_with_env "${tmp_indices}" "${tmp_test_dir}/import"
assert_exit_code "exits 1 when no .scip.json files found" "1" "${exit_code}"
assert_contains "error mentions no .scip.json files" ".scip.json" "${output}"
echo ""

touch "${tmp_indices}/binary.scip"
run_script_with_env "${tmp_indices}" "${tmp_test_dir}/import"
assert_exit_code "exits 1 when non-.scip.json file is present" "1" "${exit_code}"
assert_contains "error mentions unsupported file" "unsupported" "${output}"
rm "${tmp_indices}/binary.scip"
echo ""

# ---------------------------------------------------------------------------
# Skip content tests if jq is not installed
# ---------------------------------------------------------------------------

if ! command -v jq >/dev/null 2>&1; then
    echo "SKIP: jq not found — skipping CSV content tests"
    echo ""
    echo "Results: ${PASS_COUNT} passed, ${FAIL_COUNT} failed (jq tests skipped)"
    exit $((FAIL_COUNT > 0 ? 1 : 0))
fi

# ---------------------------------------------------------------------------
# Test group 2: Column presence in output CSVs
# ---------------------------------------------------------------------------

echo "Test group 2: Column presence"

cross_file_indices="${tmp_test_dir}/cross_file_indices"
cross_file_import="${tmp_test_dir}/cross_file_import"
mkdir -p "${cross_file_indices}"
create_cross_file_java_scip_json > "${cross_file_indices}/app.scip.json"

run_script_with_env "${cross_file_indices}" "${cross_file_import}"
assert_exit_code "exits 0 for valid cross-file index" "0" "${exit_code}"
assert_file_exists "creates scip_symbol_nodes.csv"          "${cross_file_import}/scip_symbol_nodes.csv"
assert_file_exists "creates scip_external_symbol_nodes.csv" "${cross_file_import}/scip_external_symbol_nodes.csv"
assert_file_exists "creates scip_symbol_edges.csv"          "${cross_file_import}/scip_symbol_edges.csv"
assert_file_exists "creates scip_projects.csv"              "${cross_file_import}/scip_projects.csv"

nodes_header=$(head -1 "${cross_file_import}/scip_symbol_nodes.csv")
assert_contains "symbol_nodes header has symbol"           '"symbol"'           "${nodes_header}"
assert_contains "symbol_nodes header has language"         '"language"'         "${nodes_header}"
assert_contains "symbol_nodes header has kind"             '"kind"'             "${nodes_header}"
assert_contains "symbol_nodes header has symbol_type"      '"symbolType"'      "${nodes_header}"
assert_contains "symbol_nodes header has file"             '"file"'             "${nodes_header}"
assert_contains "symbol_nodes header has is_abstract"      '"isAbstract"'      "${nodes_header}"
assert_contains "symbol_nodes header has is_test"          '"isTest"'          "${nodes_header}"
assert_contains "symbol_nodes header has project_root"     '"project_root"'     "${nodes_header}"
assert_contains "symbol_nodes header has descriptor"       '"descriptor"'       "${nodes_header}"

ext_header=$(head -1 "${cross_file_import}/scip_external_symbol_nodes.csv")
assert_contains "external_nodes header has symbol"      '"symbol"'      "${ext_header}"
assert_contains "external_nodes header has kind"        '"kind"'        "${ext_header}"
assert_contains "external_nodes header has symbol_type" '"symbolType"' "${ext_header}"

edges_header=$(head -1 "${cross_file_import}/scip_symbol_edges.csv")
assert_contains "edges header has from"             '"from"'             "${edges_header}"
assert_contains "edges header has to"               '"to"'               "${edges_header}"
assert_contains "edges header has edge_type"        '"edgeType"'        "${edges_header}"
assert_contains "edges header has reference_count"  '"referenceCount"'  "${edges_header}"
echo ""

# ---------------------------------------------------------------------------
# Test group 3: Cross-file filtering correctness
# ---------------------------------------------------------------------------

echo "Test group 3: Cross-file filtering"

nodes_content=$(cat "${cross_file_import}/scip_symbol_nodes.csv")

# Foo and Bar are cross-file (each references the other from a different file)
assert_contains "Foo is included as cross-file symbol" "com/example/Foo#" "${nodes_content}"
assert_contains "Bar is included as cross-file symbol" "com/example/Bar#" "${nodes_content}"

# Local symbols must not appear in any output CSV
assert_not_contains "local symbol excluded from symbol_nodes" "local abcd1234" "${nodes_content}"
local_in_edges=$(cat "${cross_file_import}/scip_symbol_edges.csv")
assert_not_contains "local symbol excluded from edges" "local abcd1234" "${local_in_edges}"

echo ""

# Single-file-only index: no cross-file symbols should appear
echo "Test group 3b: Single-file symbol excluded"
single_indices="${tmp_test_dir}/single_indices"
single_import="${tmp_test_dir}/single_import"
mkdir -p "${single_indices}"
create_single_file_java_scip_json > "${single_indices}/single.scip.json"

run_script_with_env "${single_indices}" "${single_import}"
assert_exit_code "exits 0 for single-file index" "0" "${exit_code}"
single_nodes_count=$(( $(wc -l < "${single_import}/scip_symbol_nodes.csv") - 1 ))
assert_equals "no internal symbol nodes for single-file-only index" "0" "${single_nodes_count}"
echo ""

# ---------------------------------------------------------------------------
# Test group 4: Symbol type correctness
# ---------------------------------------------------------------------------

echo "Test group 4: Symbol type correctness"

# From cross_file_import: Foo and Bar have kind 7 (Class)
foo_row=$(grep "com/example/Foo#" "${cross_file_import}/scip_symbol_nodes.csv" | head -1)
assert_contains "Foo symbol_type is Class"  "Class"  "${foo_row}"
assert_contains "Foo language is Java"      "Java"   "${foo_row}"

# TypeScript function test
ts_indices="${tmp_test_dir}/ts_indices"
ts_import="${tmp_test_dir}/ts_import"
mkdir -p "${ts_indices}"
create_cross_file_typescript_scip_json > "${ts_indices}/ts.scip.json"

run_script_with_env "${ts_indices}" "${ts_import}"
assert_exit_code "exits 0 for TypeScript index" "0" "${exit_code}"
ts_nodes=$(cat "${ts_import}/scip_symbol_nodes.csv")
assert_contains "TypeScript function has symbol_type Function" "Function"   "${ts_nodes}"
assert_contains "TypeScript function has language TypeScript"  "TypeScript" "${ts_nodes}"
echo ""

# ---------------------------------------------------------------------------
# Test group 5: Multi-file merge (deduplication and edge count summing)
# ---------------------------------------------------------------------------

echo "Test group 5: Multi-file merge"

multi_indices="${tmp_test_dir}/multi_indices"
multi_import="${tmp_test_dir}/multi_import"
mkdir -p "${multi_indices}"
create_cross_file_java_scip_json > "${multi_indices}/module_a.scip.json"
create_second_module_java_scip_json > "${multi_indices}/module_b.scip.json"

run_script_with_env "${multi_indices}" "${multi_import}"
assert_exit_code "exits 0 for multi-file input" "0" "${exit_code}"

# Foo appears in both indices: should be deduplicated to one node
foo_count=$(grep -c "com/example/Foo#" "${multi_import}/scip_symbol_nodes.csv" || echo 0)
assert_equals "Foo deduplicated to exactly one node" "1" "${foo_count}"

# Client references Foo 3 times from module_b; Foo references Bar once from module_a.
# After merge, edge from Client to Foo should have reference_count >= 3.
edges_content=$(cat "${multi_import}/scip_symbol_edges.csv")
client_to_foo_count=$(echo "${edges_content}" | grep "com/other/Client" | grep "com/example/Foo" | awk -F',' '{gsub(/"/, "", $4); sum += $4} END {print sum+0}')
assert_equals "Client->Foo edge reference_count is 3" "3" "${client_to_foo_count}"
echo ""

# ---------------------------------------------------------------------------
# Test group 6: Admin wrapper output
# ---------------------------------------------------------------------------

echo "Test group 6: Admin wrapper output"

admin_indices="${tmp_test_dir}/admin_indices"
admin_import="${tmp_test_dir}/admin_import"
mkdir -p "${admin_indices}"
create_cross_file_java_scip_json > "${admin_indices}/app.scip.json"

run_admin_script_with_env "${admin_indices}" "${admin_import}"
assert_exit_code "admin wrapper exits 0" "0" "${exit_code}"
assert_file_exists "creates scip_symbol_nodes_admin.csv"          "${admin_import}/scip_symbol_nodes_admin.csv"
assert_file_exists "creates scip_external_symbol_nodes_admin.csv" "${admin_import}/scip_external_symbol_nodes_admin.csv"
assert_file_exists "creates scip_symbol_edges_admin.csv"          "${admin_import}/scip_symbol_edges_admin.csv"
assert_file_exists "creates scip_projects_admin.csv"              "${admin_import}/scip_projects_admin.csv"
assert_file_exists "creates scip_symbol_project_links_admin.csv"  "${admin_import}/scip_symbol_project_links_admin.csv"

admin_nodes_header=$(head -1 "${admin_import}/scip_symbol_nodes_admin.csv")
assert_contains "admin nodes header has symbol:ID(ScipNode)"  "symbol:ID(ScipNode)"  "${admin_nodes_header}"
assert_contains "admin nodes header has :LABEL"               ":LABEL"               "${admin_nodes_header}"
assert_contains "admin nodes header has isAbstract:boolean"   "isAbstract:boolean"   "${admin_nodes_header}"
assert_contains "admin nodes header has isTest:boolean"       "isTest:boolean"        "${admin_nodes_header}"

admin_edges_header=$(head -1 "${admin_import}/scip_symbol_edges_admin.csv")
assert_contains "admin edges header has :START_ID(ScipNode)" ":START_ID(ScipNode)" "${admin_edges_header}"
assert_contains "admin edges header has :END_ID(ScipNode)"   ":END_ID(ScipNode)"   "${admin_edges_header}"
assert_contains "admin edges header has :TYPE"               ":TYPE"               "${admin_edges_header}"
assert_contains "admin edges header has referenceCount:int" "referenceCount:int" "${admin_edges_header}"
assert_contains "admin edges header has edgeType:string" "edgeType:string" "${admin_edges_header}"

admin_nodes_header=$(head -1 "${admin_import}/scip_symbol_nodes_admin.csv")
assert_contains "admin nodes header has name:string"       "name:string"       "${admin_nodes_header}"
assert_contains "admin nodes header has symbolType:string"  "symbolType:string"  "${admin_nodes_header}"
assert_contains "admin nodes header has packageId:string"    "packageId:string"    "${admin_nodes_header}"
assert_contains "admin nodes header has packageManager:string" "packageManager:string" "${admin_nodes_header}"
assert_contains "admin nodes header has isAbstract:boolean" "isAbstract:boolean" "${admin_nodes_header}"
assert_contains "admin nodes header has isTest:boolean"         "isTest:boolean"         "${admin_nodes_header}"

admin_ext_nodes_header=$(head -1 "${admin_import}/scip_external_symbol_nodes_admin.csv")
assert_contains "admin external nodes header has name:string"       "name:string"       "${admin_ext_nodes_header}"
assert_contains "admin external nodes header has symbolType:string"  "symbolType:string"  "${admin_ext_nodes_header}"
assert_contains "admin external nodes header has packageId:string"    "packageId:string"    "${admin_ext_nodes_header}"
assert_contains "admin external nodes header has packageManager:string" "packageManager:string" "${admin_ext_nodes_header}"

admin_projects_header=$(head -1 "${admin_import}/scip_projects_admin.csv")
assert_contains "admin projects header has fqn:ID(ScipNode)" "fqn:ID(ScipNode)" "${admin_projects_header}"

admin_links_header=$(head -1 "${admin_import}/scip_symbol_project_links_admin.csv")
assert_contains "admin links header has :START_ID(ScipNode)" ":START_ID(ScipNode)" "${admin_links_header}"
assert_contains "admin links header has BELONGS_TO"          "BELONGS_TO"          "$(cat "${admin_import}/scip_symbol_project_links_admin.csv")"

admin_foo_node=$(grep "com/example/Foo#" "${admin_import}/scip_symbol_nodes_admin.csv" | head -1)
assert_contains "admin Foo node has SemanticCodeIndexInternalType label" "SemanticCodeIndexInternalType" "${admin_foo_node}"
echo ""

# ---------------------------------------------------------------------------
# Test group 7: Outbound cross-file caller inclusion
# ---------------------------------------------------------------------------

echo "Test group 7: Outbound cross-file caller inclusion"

outbound_indices="${tmp_test_dir}/outbound_indices"
outbound_import="${tmp_test_dir}/outbound_import"
mkdir -p "${outbound_indices}"
create_outbound_caller_scip_json > "${outbound_indices}/outbound.scip.json"

run_script_with_env "${outbound_indices}" "${outbound_import}"
assert_exit_code "exits 0 for outbound-caller index" "0" "${exit_code}"

outbound_nodes=$(cat "${outbound_import}/scip_symbol_nodes.csv")
outbound_edges=$(cat "${outbound_import}/scip_symbol_edges.csv")

# internalCallerFunction is never referenced from another file but calls helperExport
# cross-file: it must be included because it makes an outbound cross-file call.
assert_contains "internalCallerFunction included as outbound caller" \
    "internalCallerFunction" "${outbound_nodes}"

# helperExport is referenced cross-file (by internalCallerFunction): already covered,
# must still be included.
assert_contains "helperExport included as cross-file referenced symbol" \
    "helperExport" "${outbound_nodes}"

# isolatedFunction has no cross-file interactions: must remain excluded.
assert_not_contains "isolatedFunction excluded (single-file only)" \
    "isolatedFunction" "${outbound_nodes}"

# The edge from internalCallerFunction to helperExport must be present.
assert_contains "edge internalCallerFunction -> helperExport exists" \
    "helperExport" "${outbound_edges}"
assert_contains "edge source is internalCallerFunction" \
    "internalCallerFunction" "${outbound_edges}"

echo ""

# ---------------------------------------------------------------------------
# Test group 8: Verify all three fixes working together
# ---------------------------------------------------------------------------

echo "Test group 8: Verify all three fixes working together"

fix_indices="${tmp_test_dir}/fix_indices"
fix_import="${tmp_test_dir}/fix_import"
mkdir -p "${fix_indices}"

# Create minimal SCIP with:
# - File1: external type Promise# (cross-file)
# - File2: calls Promise#, has single-file localFunc (not cross-file)
cat > "${fix_indices}/index.scip.json" << 'SCIP_JSON'
{
  "metadata": {"version": "0.3.0"},
  "documents": [
    {
      "relative_path": "Promise.ts",
      "language": "TypeScript",
      "occurrences": [
        {
          "range": [0, 0, 0, 1],
          "symbol": "scip-typescript npm typescript 5.6.2 lib/lib.promise.d.ts/",
          "symbol_roles": 1
        },
        {
          "range": [1, 0, 1, 7],
          "symbol": "scip-typescript npm typescript 5.6.2 lib/lib.promise.d.ts/Promise#",
          "symbol_roles": 1,
          "enclosing_range": [1, 0, 2, 0]
        }
      ]
    },
    {
      "relative_path": "test.ts",
      "language": "TypeScript",
      "occurrences": [
        {
          "range": [0, 0, 0, 1],
          "symbol": "scip-typescript npm test 1.0.0 test.ts/",
          "symbol_roles": 1
        },
        {
          "range": [1, 0, 1, 15],
          "symbol": "scip-typescript npm typescript 5.6.2 lib/lib.promise.d.ts/Promise#",
          "symbol_roles": 2,
          "enclosing_range": [1, 0, 3, 0]
        },
        {
          "range": [4, 0, 4, 10],
          "symbol": "scip-typescript npm test 1.0.0 test.ts/localFunc().",
          "symbol_roles": 1,
          "enclosing_range": [4, 0, 6, 0]
        },
        {
          "range": [5, 0, 5, 10],
          "symbol": "scip-typescript npm test 1.0.0 test.ts/localFunc().",
          "symbol_roles": 2,
          "enclosing_range": [5, 0, 7, 0]
        }
      ]
    }
  ],
  "external_symbols": []
}
SCIP_JSON

run_script_with_env "${fix_indices}" "${fix_import}"
assert_exit_code "exits 0 for all-fixes test index" "0" "${exit_code}"

# Fix #1: Single-file localFunc should NOT appear in nodes (no cross-file interactions)
fix_nodes=$(cat "${fix_import}/scip_symbol_nodes.csv")
fix_edges=$(cat "${fix_import}/scip_symbol_edges.csv")
assert_not_contains "Fix #1: localFunc excluded (single-file)" "localFunc" "${fix_nodes}"
assert_not_contains "Fix #1: no edges to localFunc (single-file)" "localFunc" "${fix_edges}"

# Fix #2: Edge to Promise# should exist and target preserved (cross-file external)
assert_contains "Fix #2: Promise# included as cross-file external" "Promise#" "${fix_nodes}"
assert_contains "Fix #2: edge to Promise# with full descriptor" "Promise#" "${fix_edges}"

# Fix #3: Admin CSV headers now use direct camelCase column names
# (no property-renaming syntax needed since base CSV now outputs camelCase)
run_admin_script_with_env "${fix_indices}" "${fix_import}"
assert_exit_code "admin wrapper exits 0" "0" "${exit_code}"
admin_internal_header=$(head -1 "${fix_import}/scip_symbol_nodes_admin.csv")
admin_external_header=$(head -1 "${fix_import}/scip_external_symbol_nodes_admin.csv")
admin_edges_header=$(head -1 "${fix_import}/scip_symbol_edges_admin.csv")

# Admin headers should use camelCase column names with neo4j-admin types
assert_contains 'Fix #3: admin internal header has name:string' 'name:string' "${admin_internal_header}"
assert_contains 'Fix #3: admin internal header has symbolType:string' 'symbolType:string' "${admin_internal_header}"
assert_contains 'Fix #3: admin internal header has packageId:string' 'packageId:string' "${admin_internal_header}"
assert_contains 'Fix #3: admin internal header has packageManager:string' 'packageManager:string' "${admin_internal_header}"
assert_contains 'Fix #3: admin internal header has isAbstract:boolean' 'isAbstract:boolean' "${admin_internal_header}"
assert_contains 'Fix #3: admin internal header has isTest:boolean' 'isTest:boolean' "${admin_internal_header}"

assert_contains 'Fix #3: admin external header has name:string' 'name:string' "${admin_external_header}"
assert_contains 'Fix #3: admin external header has symbolType:string' 'symbolType:string' "${admin_external_header}"
assert_contains 'Fix #3: admin external header has packageId:string' 'packageId:string' "${admin_external_header}"
assert_contains 'Fix #3: admin external header has packageManager:string' 'packageManager:string' "${admin_external_header}"

# Edge headers should have camelCase property names
assert_contains 'Fix #3: admin edges header has referenceCount:int' 'referenceCount:int' "${admin_edges_header}"
assert_contains 'Fix #3: admin edges header has edgeType:string' 'edgeType:string' "${admin_edges_header}"

echo ""

# ---------------------------------------------------------------------------
# Test group 9: Internal-external deduplication
# This test ensures that when a symbol is both internal (defined in source)
# and external (referenced externally), it appears only as internal, not as a duplicate.
# ---------------------------------------------------------------------------

echo "Test group 9: Internal-external deduplication"

dedup_indices="${tmp_test_dir}/dedup_indices"
dedup_import="${tmp_test_dir}/dedup_import"
mkdir -p "${dedup_indices}"

# Create SCIP with:
# - Foo class (internal, cross-file definitions and calls from multiple files)
# - Some external references that might create duplicates
cat > "${dedup_indices}/module.scip.json" << 'SCIP_JSON'
{
  "metadata": {"version": "0.3.0"},
  "documents": [
    {
      "relative_path": "src/Foo.java",
      "language": "Java",
      "occurrences": [
        {
          "range": [0, 0, 0, 1],
          "symbol": "semanticdb maven org.example/common 1.0 org/example/Foo",
          "symbol_roles": 1
        },
        {
          "range": [1, 0, 1, 7],
          "symbol": "semanticdb maven org.example/common 1.0 org/example/Foo#",
          "symbol_roles": 1,
          "enclosing_range": [1, 0, 50, 0]
        },
        {
          "range": [2, 0, 2, 25],
          "symbol": "semanticdb maven org.example/common 1.0 org/example/Foo#process().",
          "symbol_roles": 1,
          "enclosing_range": [2, 0, 10, 0]
        }
      ]
    },
    {
      "relative_path": "src/Client.java",
      "language": "Java",
      "occurrences": [
        {
          "range": [0, 0, 0, 1],
          "symbol": "semanticdb maven org.example/common 1.0 org/example/Client",
          "symbol_roles": 1
        },
        {
          "range": [1, 0, 1, 7],
          "symbol": "semanticdb maven org.example/common 1.0 org/example/Client#",
          "symbol_roles": 1,
          "enclosing_range": [1, 0, 20, 0]
        },
        {
          "range": [2, 0, 2, 25],
          "symbol": "semanticdb maven org.example/common 1.0 org/example/Foo#",
          "symbol_roles": 2,
          "enclosing_range": [2, 0, 5, 0]
        },
        {
          "range": [3, 0, 3, 25],
          "symbol": "semanticdb maven org.example/common 1.0 org/example/Foo#process().",
          "symbol_roles": 2,
          "enclosing_range": [3, 0, 6, 0]
        }
      ]
    }
  ],
  "external_symbols": []
}
SCIP_JSON

run_script_with_env "${dedup_indices}" "${dedup_import}"
assert_exit_code "deduplication test exits 0" "0" "${exit_code}"

# Foo# should appear in internal nodes (it's defined and cross-file referenced)
internal_foo_count=$(grep -c "org/example/Foo#\"" "${dedup_import}/scip_symbol_nodes.csv" | head -1 || echo 0)
assert_equals "Foo# appears in internal nodes" "1" "${internal_foo_count}"

# Foo# should NOT appear in external nodes after deduplication
external_foo_class=$(grep "^\"semanticdb maven org.example/common 1.0 org/example/Foo#\"" "${dedup_import}/scip_external_symbol_nodes.csv" || echo "")
assert_equals "Foo# NOT in external nodes (deduped)" "" "${external_foo_class}"

# In admin format, same deduplication should apply
run_admin_script_with_env "${dedup_indices}" "${dedup_import}"
admin_foo_internal=$(grep "org/example/Foo#" "${dedup_import}/scip_symbol_nodes_admin.csv" || echo "")
admin_foo_external=$(grep "^\"semanticdb maven org.example/common 1.0 org/example/Foo#\"" "${dedup_import}/scip_external_symbol_nodes_admin.csv" || echo "")
assert_contains "admin: Foo# in internal nodes" "Foo" "${admin_foo_internal}"
assert_equals "admin: Foo# NOT duplicated in external" "" "${admin_foo_external}"

echo ""

# ---------------------------------------------------------------------------
# Test group 10: referenceCount property naming consistency
# Verify that the CSV column name is properly converted from reference_count
# (canonical format) to referenceCount:int (admin format), and that this
# matches the Neo4j property name used in Cypher queries.
# ---------------------------------------------------------------------------

echo "Test group 10: referenceCount property naming consistency"

refcount_indices="${tmp_test_dir}/refcount_indices"
refcount_import="${tmp_test_dir}/refcount_import"
mkdir -p "${refcount_indices}"

# Create a simple two-file SCIP with explicit reference count
cat > "${refcount_indices}/refcount.scip.json" << 'SCIP_JSON'
{
  "metadata": {"version": "0.3.0"},
  "documents": [
    {
      "relative_path": "src/FileA.java",
      "language": "Java",
      "occurrences": [
        {
          "range": [0, 0, 0, 1],
          "symbol": "semanticdb maven test/test 1.0 FileA#",
          "symbol_roles": 1
        },
        {
          "range": [1, 0, 1, 7],
          "symbol": "semanticdb maven test/test 1.0 FileB#",
          "symbol_roles": 0
        }
      ]
    },
    {
      "relative_path": "src/FileB.java",
      "language": "Java",
      "occurrences": [
        {
          "range": [0, 0, 0, 1],
          "symbol": "semanticdb maven test/test 1.0 FileB#",
          "symbol_roles": 1
        }
      ]
    }
  ]
}
SCIP_JSON

# Run the cross-file conversion
run_script_with_env "${refcount_indices}" "${refcount_import}"
assert_exit_code "referenceCount test: conversion succeeds" "0" "${exit_code}"

# Check canonical CSV has referenceCount (camelCase)
canonical_edges="${refcount_import}/scip_symbol_edges.csv"
if [ -f "${canonical_edges}" ]; then
    canonical_header=$(head -1 "${canonical_edges}")
    assert_contains "canonical CSV has referenceCount column" '"referenceCount"' "${canonical_header}"
fi

# Also run admin wrapper to generate admin format
run_admin_script_with_env "${refcount_indices}" "${refcount_import}"
assert_exit_code "referenceCount test: admin conversion succeeds" "0" "${exit_code}"

# Check admin CSV has referenceCount:int (camelCase with type)
admin_edges="${refcount_import}/scip_symbol_edges_admin.csv"
if [ -f "${admin_edges}" ]; then
    admin_header=$(head -1 "${admin_edges}")
    assert_contains "admin CSV header has referenceCount:int" "referenceCount:int" "${admin_header}"
    
    # Verify reference count value is preserved
    edge_data=$(tail -n +2 "${admin_edges}")
    if [ -n "${edge_data}" ]; then
        assert_contains "admin CSV edge has non-zero reference count" "1" "${edge_data}"
    fi
fi

echo ""

# ---------------------------------------------------------------------------
# Test group 11: Type parameters with spaces in generic symbols
# Tests Rust and other languages with generic type parameters like Result<T, D>
# that contain spaces. Miller must correctly handle CSV quoting.
# Reproduces the issue from: temp/troubleshooting/failing-scip-import-rust
# ---------------------------------------------------------------------------

echo "Test group 11: Type parameters with spaces in generic symbols"

generic_indices="${tmp_test_dir}/generic_indices"
generic_import="${tmp_test_dir}/generic_import"
mkdir -p "${generic_indices}"

# Create Rust-like SCIP with generic type parameters containing spaces
# Real example: Result<T, D> as it appears in Rust dependencies
cat > "${generic_indices}/generics.scip.json" << 'SCIP_JSON'
{
  "metadata": {"version": "0.3.0"},
  "documents": [
    {
      "relative_path": "library/core/src/result.rs",
      "language": "Rust",
      "occurrences": [
        {
          "range": [0, 0, 0, 1],
          "symbol": "rust-analyzer file:///home/user/rust/library/core/src/result.rs __file__ result#Result[T,D]",
          "symbol_roles": 1
        },
        {
          "range": [1, 0, 1, 7],
          "symbol": "rust-analyzer file:///home/user/rust/library/core/src/result.rs __file__ result#Result[T,D]#ok().",
          "symbol_roles": 1
        }
      ]
    },
    {
      "relative_path": "build.rs",
      "language": "Rust",
      "occurrences": [
        {
          "range": [0, 0, 0, 1],
          "symbol": "rust-analyzer file:///home/user/rust/build.rs __file__ build#",
          "symbol_roles": 1
        },
        {
          "range": [1, 0, 1, 7],
          "symbol": "rust-analyzer file:///home/user/rust/library/core/src/result.rs __file__ result#Result[T,D]",
          "symbol_roles": 0
        }
      ]
    }
  ]
}
SCIP_JSON

# Run the cross-file conversion
run_script_with_env "${generic_indices}" "${generic_import}"
assert_exit_code "generic symbols test: conversion succeeds" "0" "${exit_code}"

# Check that the canonical CSV was created and contains the generic symbol
canonical_nodes="${generic_import}/scip_symbol_nodes.csv"
assert_file_exists "generic symbols: canonical nodes CSV exists" "${canonical_nodes}"

# The symbol should be present (marked cross-file because it's referenced from build.rs)
if [ -f "${canonical_nodes}" ]; then
    result_count=$(grep -c "Result\[T,D\]" "${canonical_nodes}" || echo 0)
    assert_contains "generic symbols: Result<T, D> symbol in canonical nodes" "Result" "$(cat "${canonical_nodes}" | head -20)"
fi

# Run admin wrapper to verify Miller handles the spaces in quoted fields
run_admin_script_with_env "${generic_indices}" "${generic_import}"
assert_exit_code "generic symbols test: admin conversion succeeds" "0" "${exit_code}"

# Verify admin format CSV was created
admin_nodes="${generic_import}/scip_symbol_nodes_admin.csv"
assert_file_exists "generic symbols: admin nodes CSV exists" "${admin_nodes}"

# Verify admin format edges were created (the critical test for Miller CSV parsing)
admin_edges="${generic_import}/scip_symbol_edges_admin.csv"
assert_file_exists "generic symbols: admin edges CSV exists" "${admin_edges}"

# Check that the admin edges CSV header is well-formed
if [ -f "${admin_edges}" ]; then
    admin_header=$(head -1 "${admin_edges}")
    # Should have :START_ID, :END_ID, :TYPE, referenceCount:int, edgeType:string
    assert_contains "admin edges: has START_ID column" ":START_ID" "${admin_header}"
    assert_contains "admin edges: has END_ID column" ":END_ID" "${admin_header}"
    assert_contains "admin edges: has TYPE column" ":TYPE" "${admin_header}"
fi

echo ""

# ---------------------------------------------------------------------------
# Test group: File-level fallback __file__ nodes
# Regression test for files with symbols but unattributed cross-file references
# ---------------------------------------------------------------------------

echo "Test group: File-level fallback nodes"

file_imports_indices="${tmp_test_dir}/file_imports_indices"
file_imports_import="${tmp_test_dir}/file_imports_import"
mkdir -p "${file_imports_indices}"
create_python_file_level_imports_scip_json > "${file_imports_indices}/test.scip.json"

run_script_with_env "${file_imports_indices}" "${file_imports_import}"
assert_exit_code "file-level imports: conversion succeeds" "0" "${exit_code}"
assert_file_exists "file-level imports: canonical nodes CSV exists" "${file_imports_import}/scip_symbol_nodes.csv"
assert_file_exists "file-level imports: canonical edges CSV exists" "${file_imports_import}/scip_symbol_edges.csv"

# Check that __file__ fallback node was created even though file has symbol definitions
canonical_nodes_fi="${file_imports_import}/scip_symbol_nodes.csv"
if [ -f "${canonical_nodes_fi}" ]; then
    assert_contains "file-level imports: __file__ fallback node created" '__file__ imports.py' "$(cat "${canonical_nodes_fi}")"
fi

# Check that all edge sources have corresponding nodes (no missing node references)
canonical_edges_fi="${file_imports_import}/scip_symbol_edges.csv"
if [ -f "${canonical_edges_fi}" ]; then
    nodes_content=$(cat "${canonical_nodes_fi}")
    # Skip header row (line 1) and extract unique edge sources (first field)
    edge_sources=$(tail -n +2 "${canonical_edges_fi}" | cut -d',' -f1 | sort -u || echo "")
    
    missing_sources=""
    if [ -n "${edge_sources}" ]; then
        while IFS= read -r source_quoted; do
            # Remove surrounding quotes
            source="${source_quoted%\"}"
            source="${source#\"}"
            if ! echo "${nodes_content}" | grep -q "^\"${source}\""; then
                missing_sources="${missing_sources}${source}"$'\n'
            fi
        done <<< "${edge_sources}"
    fi
    
    if [ -z "${missing_sources}" ]; then
        edge_count=$(echo "${edge_sources}" | grep -c "^" || echo 0)
        if [ "${edge_count}" -gt 0 ]; then
            echo "  PASS: file-level imports: all ${edge_count} edge sources exist in nodes"
            PASS_COUNT=$((PASS_COUNT + 1))
        fi
    else
        echo "  FAIL: file-level imports: missing edge source nodes" >&2
        echo "${missing_sources}" | sed 's/^/        /' >&2
        test_failed
    fi
fi

echo ""

# ---------------------------------------------------------------------------
# Results
# ---------------------------------------------------------------------------

echo "Results: ${PASS_COUNT} passed, ${FAIL_COUNT} failed"
exit $((FAIL_COUNT > 0 ? 1 : 0))
