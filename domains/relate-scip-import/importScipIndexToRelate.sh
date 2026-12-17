#!/usr/bin/env bash

# Imports SCIP admin-format CSV files into a Relate database.
# Creates a new Relate database from SCIP symbol nodes, external nodes, edges, and project links.
# Requires admin CSV files from convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh.
# Requires Relate to be installed via domains/relate-management/setupRelate.sh.

# Fail on any error
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

# Default values
CSV_DIRECTORY=${CSV_DIRECTORY:-${IMPORT_DIRECTORY:-"./import"}}
DATA_DIRECTORY=${DATA_DIRECTORY:-"$( pwd -P )/data"}
RELATE_DATABASE=${RELATE_DATABASE:-"${DATA_DIRECTORY}/relate-scip.db"}
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"}
RELATE_VERSION=${RELATE_VERSION:-"1.7.0"}

# Detect Relate binary
detect_relate_binary() {
    # Check if explicitly provided
    if [ -n "${RELATE_BINARY:-}" ]; then
        if [ -f "${RELATE_BINARY}" ]; then
            echo "${RELATE_BINARY}"
            return 0
        else
            echo "importScipIndexToRelate: Error: RELATE_BINARY provided but not found: ${RELATE_BINARY}" >&2
            return 1
        fi
    fi

    # Check in tools directory (local installation)
    local relate_in_tools="${TOOLS_DIRECTORY}/relate-${RELATE_VERSION}/relate"
    if [ -f "${relate_in_tools}" ]; then
        echo "${relate_in_tools}"
        return 0
    fi

    # Check in PATH (global installation)
    if command -v relate >/dev/null 2>&1; then
        echo "relate"
        return 0
    fi

    echo "importScipIndexToRelate: Error: Relate binary not found. Install via: domains/relate-management/setupRelate.sh" >&2
    return 1
}

# Parse command-line arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --csv-directory)
            CSV_DIRECTORY="$2"
            shift 2
            ;;
        --database)
            RELATE_DATABASE="$2"
            shift 2
            ;;
        --relate-binary)
            RELATE_BINARY="$2"
            shift 2
            ;;
        --tools-directory)
            TOOLS_DIRECTORY="$2"
            shift 2
            ;;
        --help)
            echo "Usage: $(basename "$0") [OPTIONS]"
            echo ""
            echo "Creates a Relate database from SCIP admin-format CSV files."
            echo ""
            echo "Options:"
            echo "  --csv-directory PATH       Directory containing scip_*_admin.csv files (default: ./import)"
            echo "  --database PATH            Output Relate database path (default: data/relate-scip.db)"
            echo "  --relate-binary PATH       Path to Relate binary (auto-detected if not provided)"
            echo "  --tools-directory PATH     Directory where Relate is installed (default: tools)"
            echo "  --help                     Show this help message"
            echo ""
            echo "Environment Variables:"
            echo "  CSV_DIRECTORY              Directory containing admin CSV files (default: \${IMPORT_DIRECTORY:-./import})"
            echo "  IMPORT_DIRECTORY           Alternative to CSV_DIRECTORY (default: ./import)"
            echo "  DATA_DIRECTORY             Base directory for database files (default: ./data)"
            echo "  RELATE_DATABASE            Output database path (default: \${DATA_DIRECTORY}/relate-scip.db)"
            echo ""
            echo "Examples:"
            echo "  # Import from workspace (uses data/relate-scip.db):"
            echo "  ./domains/relate-scip-import/importScipIndexToRelate.sh"
            echo ""
            echo "  # Import with explicit paths:"
            echo "  IMPORT_DIRECTORY=temp/MyProject/import DATA_DIRECTORY=./mydata \\"
            echo "    ./domains/relate-scip-import/importScipIndexToRelate.sh"
            exit 0
            ;;
        *)
            echo "importScipIndexToRelate: Error: Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

echo "importScipIndexToRelate: Starting import"
echo "importScipIndexToRelate:   CSV Directory: ${CSV_DIRECTORY}"
echo "importScipIndexToRelate:   Data Directory: ${DATA_DIRECTORY}"
echo "importScipIndexToRelate:   Database: ${RELATE_DATABASE}"

# Detect Relate binary
RELATE_BINARY=$(detect_relate_binary) || exit 1
echo "importScipIndexToRelate:   Relate: ${RELATE_BINARY}"

# Validate CSV directory exists
if [ ! -d "${CSV_DIRECTORY}" ]; then
    echo "importScipIndexToRelate: Error: CSV directory not found: ${CSV_DIRECTORY}" >&2
    exit 1
fi

# Check for required admin-format CSV files
symbol_nodes_csv="${CSV_DIRECTORY}/scip_symbol_nodes_admin.csv"
symbol_edges_csv="${CSV_DIRECTORY}/scip_symbol_edges_admin.csv"

if [ ! -f "${symbol_nodes_csv}" ]; then
    echo "importScipIndexToRelate: Error: Missing required file: ${symbol_nodes_csv}" >&2
    echo "importScipIndexToRelate: Run convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh first." >&2
    exit 1
fi

if [ ! -f "${symbol_edges_csv}" ]; then
    echo "importScipIndexToRelate: Error: Missing required file: ${symbol_edges_csv}" >&2
    echo "importScipIndexToRelate: Run convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh first." >&2
    exit 1
fi

echo "importScipIndexToRelate: CSV files found (admin format):"
echo "importScipIndexToRelate:   - scip_symbol_nodes_admin.csv (required)"
echo "importScipIndexToRelate:   - scip_symbol_edges_admin.csv (required)"

# Check for optional files
external_nodes_csv="${CSV_DIRECTORY}/scip_external_symbol_nodes_admin.csv"
if [ -f "${external_nodes_csv}" ]; then
    echo "importScipIndexToRelate:   - scip_external_symbol_nodes_admin.csv (optional)"
    have_external_nodes="yes"
else
    have_external_nodes="no"
fi

projects_csv="${CSV_DIRECTORY}/scip_projects_admin.csv"
if [ -f "${projects_csv}" ]; then
    echo "importScipIndexToRelate:   - scip_projects_admin.csv (optional)"
    have_projects="yes"
else
    have_projects="no"
fi

project_links_csv="${CSV_DIRECTORY}/scip_symbol_project_links_admin.csv"
if [ -f "${project_links_csv}" ]; then
    echo "importScipIndexToRelate:   - scip_symbol_project_links_admin.csv (optional)"
    have_project_links="yes"
else
    have_project_links="no"
fi

# Check if database already exists
if [ -d "${RELATE_DATABASE}" ] || [ -f "${RELATE_DATABASE}" ]; then
    echo "importScipIndexToRelate: Error: Database already exists: ${RELATE_DATABASE}" >&2
    echo "importScipIndexToRelate: Remove it first to re-import." >&2
    exit 1
fi

# Build Relate import command
echo "importScipIndexToRelate: Building import command..."

# Node imports: admin CSV format with :ID and :LABEL columns understood natively by Relate import.
# No label prefix needed; labels are assigned from the :LABEL column in each admin CSV.
declare -a relate_args
relate_args=("import" "--database" "${RELATE_DATABASE}")
relate_args+=("--nodes" "${symbol_nodes_csv}")

if [ "${have_external_nodes}" = "yes" ]; then
    relate_args+=("--nodes" "${external_nodes_csv}")
fi

if [ "${have_projects}" = "yes" ]; then
    relate_args+=("--nodes" "${projects_csv}")
fi

# Relationship imports: :TYPE column in admin CSV assigns the relationship type.
relate_args+=("--relationships" "${symbol_edges_csv}")

if [ "${have_project_links}" = "yes" ]; then
    relate_args+=("--relationships" "${project_links_csv}")
fi

relate_args+=("--on-error" "fail")

# Execute Relate import
echo "importScipIndexToRelate: Executing Relate import (this may take a moment)..."
echo ""

if "${RELATE_BINARY}" "${relate_args[@]}"; then
    
    echo ""
    echo "importScipIndexToRelate: ✓ Import completed successfully"
    echo ""
    echo "Database created: ${RELATE_DATABASE}"
    echo ""
    echo "Next steps:"
    echo "  # Query the database:"
    echo "  ${RELATE_BINARY} query --database ${RELATE_DATABASE} 'MATCH (n) RETURN count(n) AS node_count'"
    echo ""
    echo "  # Interactive shell:"
    echo "  ${RELATE_BINARY} --database ${RELATE_DATABASE}"
    echo ""
    echo "  # Start HTTP server (then browse http://localhost:7687):"
    echo "  ${RELATE_BINARY} serve --database ${RELATE_DATABASE} --http 127.0.0.1:7687"
    echo ""
else
    echo ""
    echo "importScipIndexToRelate: Error: Relate import failed" >&2
    exit 1
fi
