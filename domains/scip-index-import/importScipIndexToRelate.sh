#!/usr/bin/env bash

# Imports SCIP admin-format CSV files into a Relate database using 'relate import'.
# Creates a new Relate database from SCIP symbol nodes, external nodes, edges, and project links.
# Exports RELATE_DATABASE for use by downstream scripts (enrichment, analysis).
# Only supports SCIP_IMPORT_MODE=cross-file — fails fast if another mode is configured.
# Skips import if the database already exists (idempotent second runs), unless
# SCIP_RELATE_REBUILD_IF_EXISTS=true is set to rebuild from changed SCIP input.
# Requires cross-file admin CSV files from convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh.
# Requires RELATE_BIN to be set (via setupRelate.sh or the RELATE_BIN environment variable).

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

## Get this "domains/scip-index-import" directory if not already set
# CDPATH reduces the scope of cd to prevent unintended directory changes.
SCIP_INDEX_IMPORT_SCRIPT_DIR=${SCIP_INDEX_IMPORT_SCRIPT_DIR:-$(CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)}
echo "importScipIndexToRelate: SCIP_INDEX_IMPORT_SCRIPT_DIR=${SCIP_INDEX_IMPORT_SCRIPT_DIR}"

SCRIPTS_DIR=${SCRIPTS_DIR:-"${SCIP_INDEX_IMPORT_SCRIPT_DIR}/../../scripts"}

# Overrideable defaults
SCIP_IMPORT_MODE=${SCIP_IMPORT_MODE:-"cross-file"}
IMPORT_DIRECTORY=${IMPORT_DIRECTORY:-"./import"}
CSV_DIRECTORY=${CSV_DIRECTORY:-"${IMPORT_DIRECTORY}"}
DATA_DIRECTORY=${DATA_DIRECTORY:-"$(pwd -P)/data"}
RELATE_DATABASE=${RELATE_DATABASE:-"${DATA_DIRECTORY}/relate-scip.db"}
SCIP_RELATE_REBUILD_IF_EXISTS=${SCIP_RELATE_REBUILD_IF_EXISTS:-"false"}

# Cypher query subdirectories
SCIP_ENRICHMENT_QUERIES_DIR="${SCIP_INDEX_IMPORT_SCRIPT_DIR}/queries/enrichment"

# RELATE_BIN must be provided via environment (set by setupRelate.sh)
RELATE_BIN=${RELATE_BIN:-}

# Guard: only cross-file mode supported for Relate
if [ "${SCIP_IMPORT_MODE}" != "cross-file" ]; then
    echo "importScipIndexToRelate: Error: Relate only supports SCIP_IMPORT_MODE=cross-file." >&2
    echo "importScipIndexToRelate: The deprecated kind-based mode (kind-level) is not available for Relate." >&2
    echo "importScipIndexToRelate: Set SCIP_IMPORT_MODE=cross-file or leave it unset (cross-file is the default)." >&2
    exit 1
fi

# Validate RELATE_BIN
if [ -z "${RELATE_BIN}" ]; then
    echo "importScipIndexToRelate: Error: RELATE_BIN is not set. Run domains/relate-management/setupRelate.sh first." >&2
    exit 1
fi
if [ ! -x "${RELATE_BIN}" ]; then
    echo "importScipIndexToRelate: Error: RELATE_BIN <${RELATE_BIN}> is not executable." >&2
    exit 1
fi

echo "importScipIndexToRelate: RELATE_BIN=${RELATE_BIN}"
echo "importScipIndexToRelate: RELATE_DATABASE=${RELATE_DATABASE}"
echo "importScipIndexToRelate: CSV_DIRECTORY=${CSV_DIRECTORY}"

# Validate CSV directory
if [ ! -d "${CSV_DIRECTORY}" ]; then
    echo "importScipIndexToRelate: Error: CSV directory not found: ${CSV_DIRECTORY}" >&2
    echo "importScipIndexToRelate: Run convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh first." >&2
    exit 1
fi

# Locate required CSV files (cross-file format)
symbol_nodes_csv="${CSV_DIRECTORY}/scip_symbol_nodes_admin.csv"
symbol_edges_csv="${CSV_DIRECTORY}/scip_symbol_edges_admin.csv"

if [ ! -f "${symbol_nodes_csv}" ]; then
    echo "importScipIndexToRelate: Error: Missing required file: ${symbol_nodes_csv}" >&2
    exit 1
fi
if [ ! -f "${symbol_edges_csv}" ]; then
    echo "importScipIndexToRelate: Error: Missing required file: ${symbol_edges_csv}" >&2
    exit 1
fi

# Check optional files
have_external_nodes="no"
external_nodes_csv="${CSV_DIRECTORY}/scip_external_symbol_nodes_admin.csv"
[ -f "${external_nodes_csv}" ] && have_external_nodes="yes"

have_projects="no"
projects_csv="${CSV_DIRECTORY}/scip_projects_admin.csv"
[ -f "${projects_csv}" ] && have_projects="yes"

have_project_links="no"
project_links_csv="${CSV_DIRECTORY}/scip_symbol_project_links_admin.csv"
[ -f "${project_links_csv}" ] && have_project_links="yes"

# Skip if database already exists (idempotent), unless explicit rebuild was requested.
if [ -d "${RELATE_DATABASE}" ]; then
    if [ "${SCIP_RELATE_REBUILD_IF_EXISTS}" = "true" ]; then
        if [ "${RELATE_DATABASE}" = "/" ] || [ "${RELATE_DATABASE}" = "." ] || [ "${RELATE_DATABASE}" = ".." ]; then
            echo "importScipIndexToRelate: Error: Refusing to remove unsafe RELATE_DATABASE path '${RELATE_DATABASE}'." >&2
            exit 1
        fi
        echo "importScipIndexToRelate: Rebuild requested. Removing existing database at ${RELATE_DATABASE}..."
        rm -rf "${RELATE_DATABASE}"
    else
        echo "importScipIndexToRelate: Database already exists at ${RELATE_DATABASE} — skipping import."
        export RELATE_DATABASE
        return 0 2>/dev/null || exit 0
    fi
fi

# Change detection state of other imports into this database (e.g. git history, named "<database>.<name>.sha")
# is outdated as soon as the database is created from scratch.
if [ -n "${RELATE_DATABASE}" ]; then
    rm -f "${RELATE_DATABASE}".*.sha
fi

mkdir -p "${DATA_DIRECTORY}"

# Build relate import command
declare -a relate_args
relate_args=("import" "--database" "${RELATE_DATABASE}")
relate_args+=("--nodes" "${symbol_nodes_csv}")

[ "${have_external_nodes}" = "yes" ] && relate_args+=("--nodes" "${external_nodes_csv}")
[ "${have_projects}" = "yes" ]       && relate_args+=("--nodes" "${projects_csv}")

relate_args+=("--relationships" "${symbol_edges_csv}")

[ "${have_project_links}" = "yes" ] && relate_args+=("--relationships" "${project_links_csv}")

relate_args+=("--on-error" "fail")

echo "importScipIndexToRelate: Running relate import..."
if ! "${RELATE_BIN}" "${relate_args[@]}"; then
    echo "importScipIndexToRelate: Error: Relate import failed." >&2
    exit 1
fi
echo "importScipIndexToRelate: Import completed. Database: ${RELATE_DATABASE}"

# Export RELATE_DATABASE for downstream enrichment and analysis scripts
export RELATE_DATABASE

# Source executeQueryFunctions.sh (which routes to Relate via GRAPH_DATABASE=Relate)
export GRAPH_DATABASE="Relate"
# SC1091: sourced file resolved at runtime via a variable path
# shellcheck disable=SC1091
source "${SCRIPTS_DIR}/executeQueryFunctions.sh"

# Source parseCsvFunctions.sh for result inspection
# shellcheck disable=SC1091
source "${SCRIPTS_DIR}/parseCsvFunctions.sh"

# Source the structure creation and enrichment shared with the Neo4j import
# shellcheck disable=SC1091
source "${SCIP_INDEX_IMPORT_SCRIPT_DIR}/enrichScipIndexData.sh"

# Step 1: Apply kind-specific labels (shared with Neo4j cross-file path).
# Must run before the shared enrichment, which redirects shadow types.
echo "importScipIndexToRelate: Step 1 — Applying kind-specific labels..."
execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Symbol_Type_Label.cypher"
execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Internal_Type_Label.cypher"
execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Internal_Executable_Label.cypher"
execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_External_Type_Label.cypher"

# Step 2: Create structure, dependencies and enrichments.
# Shared with the Neo4j import so that both graph databases end up with the same schema.
echo "importScipIndexToRelate: Step 2 — Creating structure and enriching (shared with Neo4j)..."
enrich_scip_index_data

echo "importScipIndexToRelate: SCIP import and enrichment complete."
