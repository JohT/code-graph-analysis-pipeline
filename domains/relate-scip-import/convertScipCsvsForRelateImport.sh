#!/usr/bin/env bash

# Converts standard SCIP import CSVs to Relate-compatible admin import format.
# Relate's CLI import command requires proper :START_ID/:END_ID/:TYPE columns for relationships.
# Standard CSVs use 'from'/'to' columns which may not be recognized by Relate's import.
#
# Input CSVs (standard format from scip-index-import domain):
#   - scip_symbol_nodes.csv (columns: symbol, name, scheme, language, kind, symbolType, file, packageId, packageManager, version, module, isAbstract, isTest, project_root, descriptor)
#   - scip_symbol_edges.csv (columns: from, to, edgeType, referenceCount)
#   - scip_external_symbol_nodes.csv (columns: symbol, name, scheme, language, kind, symbolType, packageId, packageManager, version, module, descriptor)
#   - scip_projects.csv (columns: fqn, name, language)
#
# Output CSVs (Relate-compatible admin format):
#   - scip_symbol_nodes_relate.csv (with :ID and :LABEL columns)
#   - scip_symbol_edges_relate.csv (with :START_ID and :END_ID columns)
#   - scip_external_symbol_nodes_relate.csv (with :ID and :LABEL columns)
#   - scip_projects_relate.csv (with :ID and :LABEL columns)

# Fail on any error
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

IMPORT_DIRECTORY=${IMPORT_DIRECTORY:-"./import"}
OUTPUT_DIRECTORY=${OUTPUT_DIRECTORY:-"${IMPORT_DIRECTORY}"}

# Detect miller binary (auto-install if needed)
MILLER_BIN="${MILLER_BIN:-}"
TOOLS_DIR=${TOOLS_DIR:-"./tools"}
if [ -z "${MILLER_BIN}" ]; then
    # Try to find miller in tools directory or system PATH
    if [ -f "${TOOLS_DIR}/miller/mlr" ]; then
        MILLER_BIN="${TOOLS_DIR}/miller/mlr"
    elif command -v mlr >/dev/null 2>&1; then
        MILLER_BIN="mlr"
    else
        echo "convertScipCsvsForRelateImport: Error: Miller is required but not found in PATH" >&2
        echo "convertScipCsvsForRelateImport: Install miller (mlr) or set MILLER_BIN environment variable" >&2
        exit 1
    fi
fi

readonly MILLER_BIN

# Validate jq is available
if ! command -v jq >/dev/null 2>&1; then
    echo "convertScipCsvsForRelateImport: Error: jq is required but not found in PATH" >&2
    exit 1
fi

# Validate input directory
if [ ! -d "${IMPORT_DIRECTORY}" ]; then
    echo "convertScipCsvsForRelateImport: Error: IMPORT_DIRECTORY '${IMPORT_DIRECTORY}' does not exist" >&2
    exit 1
fi

# Validate required files exist
if [ ! -f "${IMPORT_DIRECTORY}/scip_symbol_nodes.csv" ]; then
    echo "convertScipCsvsForRelateImport: Error: Missing required file: ${IMPORT_DIRECTORY}/scip_symbol_nodes.csv" >&2
    exit 1
fi

if [ ! -f "${IMPORT_DIRECTORY}/scip_symbol_edges.csv" ]; then
    echo "convertScipCsvsForRelateImport: Error: Missing required file: ${IMPORT_DIRECTORY}/scip_symbol_edges.csv" >&2
    exit 1
fi

echo "convertScipCsvsForRelateImport: Converting standard CSVs to Relate-compatible admin format..."
echo "convertScipCsvsForRelateImport: Input directory: ${IMPORT_DIRECTORY}"
echo "convertScipCsvsForRelateImport: Output directory: ${OUTPUT_DIRECTORY}"
echo "convertScipCsvsForRelateImport: Miller: ${MILLER_BIN}"

# Convert symbol nodes CSV: add :ID and :LABEL columns
# Use Miller to convert CSV to JSON, then jq to add fields and convert back to CSV
echo "convertScipCsvsForRelateImport: Converting scip_symbol_nodes.csv..."
{
    echo '"symbol:ID(ScipNode)","name:string","scheme:string","language:string","kind:int","symbolType:string","file:string","packageId:string","packageManager:string","version:string","module:string","isAbstract:boolean","isTest:boolean","project_root:string","descriptor:string",":LABEL"'
    "${MILLER_BIN}" --csv --rs lf --icsv --ojsonl cat "${IMPORT_DIRECTORY}/scip_symbol_nodes.csv" | \
        jq -r '[.symbol, .name, .scheme, .language, (if .kind == "" then 0 else (.kind|tonumber) end), .symbolType, .file, .packageId, .packageManager, .version, .module, .isAbstract, .isTest, .project_root, .descriptor, "ScipNode"] | @csv'
} > "${OUTPUT_DIRECTORY}/scip_symbol_nodes_relate.csv"

# Convert symbol edges CSV: replace 'from'/'to' with :START_ID/:END_ID, add :TYPE
echo "convertScipCsvsForRelateImport: Converting scip_symbol_edges.csv..."
{
    echo '":START_ID(ScipNode)",":END_ID(ScipNode)","edgeType:string","referenceCount:int",":TYPE"'
    "${MILLER_BIN}" --csv --rs lf --icsv --ojsonl cat "${IMPORT_DIRECTORY}/scip_symbol_edges.csv" | \
        jq -r '[.from, .to, .edgeType, (if .referenceCount == "" then 1 else (.referenceCount|tonumber) end), "DEPENDS_ON"] | @csv'
} > "${OUTPUT_DIRECTORY}/scip_symbol_edges_relate.csv"

# Convert external symbol nodes CSV if it exists
if [ -f "${IMPORT_DIRECTORY}/scip_external_symbol_nodes.csv" ]; then
    echo "convertScipCsvsForRelateImport: Converting scip_external_symbol_nodes.csv..."
    {
        echo '"symbol:ID(External)","name:string","scheme:string","language:string","kind:int","symbolType:string","packageId:string","packageManager:string","version:string","module:string","descriptor:string",":LABEL"'
        "${MILLER_BIN}" --csv --rs lf --icsv --ojsonl cat "${IMPORT_DIRECTORY}/scip_external_symbol_nodes.csv" | \
            jq -r '[.symbol, .name, .scheme, .language, (if .kind == "" then 0 else (.kind|tonumber) end), .symbolType, .packageId, .packageManager, .version, .module, .descriptor, "External"] | @csv'
    } > "${OUTPUT_DIRECTORY}/scip_external_symbol_nodes_relate.csv"
fi

# Convert projects CSV if it exists
if [ -f "${IMPORT_DIRECTORY}/scip_projects.csv" ]; then
    echo "convertScipCsvsForRelateImport: Converting scip_projects.csv..."
    {
        echo '"fqn:ID(Project)","name:string","language:string",":LABEL"'
        "${MILLER_BIN}" --csv --rs lf --icsv --ojsonl cat "${IMPORT_DIRECTORY}/scip_projects.csv" | \
            jq -r '[.fqn, .name, .language, "Project"] | @csv'
    } > "${OUTPUT_DIRECTORY}/scip_projects_relate.csv"
fi

echo "convertScipCsvsForRelateImport: Done. Conversion completed successfully."
echo "convertScipCsvsForRelateImport: Output files:"
echo "convertScipCsvsForRelateImport:   - scip_symbol_nodes_relate.csv"
echo "convertScipCsvsForRelateImport:   - scip_symbol_edges_relate.csv"
if [ -f "${OUTPUT_DIRECTORY}/scip_external_symbol_nodes_relate.csv" ]; then
    echo "convertScipCsvsForRelateImport:   - scip_external_symbol_nodes_relate.csv"
fi
if [ -f "${OUTPUT_DIRECTORY}/scip_projects_relate.csv" ]; then
    echo "convertScipCsvsForRelateImport:   - scip_projects_relate.csv"
fi
