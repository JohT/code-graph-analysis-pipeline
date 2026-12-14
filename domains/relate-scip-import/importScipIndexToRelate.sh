#!/usr/bin/env bash

# Imports SCIP-generated CSV files into a Relate database.
# Creates a new Relate database from SCIP symbol nodes, external nodes, and edges.

# Requires Relate to be installed via domains/relate-management/setupRelate.sh

# Fail on any error
set -o errexit -o pipefail

# Default values
CSV_DIRECTORY=${CSV_DIRECTORY:-"./import"}
DATA_DIRECTORY=${DATA_DIRECTORY:-"$( pwd -P )/data"}
RELATE_DATABASE=${RELATE_DATABASE:-"${DATA_DIRECTORY}/relate-scip.db"}
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"}
RELATE_VERSION=${RELATE_VERSION:-"1.6.0"}

# Get this domain directory
RELATE_SCIP_IMPORT_DIR=${RELATE_SCIP_IMPORT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd -P )}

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
            echo "Creates a Relate database from SCIP-generated CSV files."
            echo ""
            echo "Options:"
            echo "  --csv-directory PATH       Directory containing scip_*.csv files (default: ./import)"
            echo "  --database PATH            Output Relate database path (default: data/relate-scip.db)"
            echo "  --relate-binary PATH       Path to Relate binary (auto-detected if not provided)"
            echo "  --tools-directory PATH     Directory where Relate is installed (default: tools)"
            echo "  --help                     Show this help message"
            echo ""
            echo "Environment Variables:"
            echo "  DATA_DIRECTORY             Base directory for database files (default: ./data)"
            echo "  RELATE_DATABASE            Output database path (default: \${DATA_DIRECTORY}/relate-scip.db)"
            echo ""
            echo "Examples:"
            echo "  # Import from workspace (uses data/relate-scip.db):"
            echo "  ./domains/relate-scip-import/importScipIndexToRelate.sh"
            echo ""
            echo "  # Import with explicit paths:"
            echo "  CSV_DIRECTORY=temp/MyProject/import DATA_DIRECTORY=./mydata \\"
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

# Check for required CSV files (standard format from scip-index-import)
standard_symbol_nodes_csv="${CSV_DIRECTORY}/scip_symbol_nodes.csv"
standard_symbol_edges_csv="${CSV_DIRECTORY}/scip_symbol_edges.csv"
standard_external_nodes_csv="${CSV_DIRECTORY}/scip_external_symbol_nodes.csv"
standard_projects_csv="${CSV_DIRECTORY}/scip_projects.csv"

# Check if we need to convert CSVs to Relate-compatible format
# Use Relate-specific CSVs if available, otherwise convert from standard format
relate_symbol_nodes_csv="${CSV_DIRECTORY}/scip_symbol_nodes_relate.csv"
relate_symbol_edges_csv="${CSV_DIRECTORY}/scip_symbol_edges_relate.csv"
relate_external_nodes_csv="${CSV_DIRECTORY}/scip_external_symbol_nodes_relate.csv"
relate_projects_csv="${CSV_DIRECTORY}/scip_projects_relate.csv"

# If Relate-specific CSVs don't exist, convert from standard format
if [ ! -f "${relate_symbol_nodes_csv}" ]; then
    echo "importScipIndexToRelate: Converting standard CSVs to Relate-compatible format..."
    IMPORT_DIRECTORY="${CSV_DIRECTORY}" bash "${RELATE_SCIP_IMPORT_DIR}/convertScipCsvsForRelateImport.sh" || {
        echo "importScipIndexToRelate: Error: Failed to convert CSVs" >&2
        exit 1
    }
fi

# Use Relate-specific CSVs
symbol_nodes_csv="${relate_symbol_nodes_csv}"
symbol_edges_csv="${relate_symbol_edges_csv}"
external_nodes_csv="${relate_external_nodes_csv}"
projects_csv="${relate_projects_csv}"

# Validate required files exist
if [ ! -f "${symbol_nodes_csv}" ]; then
    echo "importScipIndexToRelate: Error: Missing required file: ${symbol_nodes_csv}" >&2
    exit 1
fi

if [ ! -f "${symbol_edges_csv}" ]; then
    echo "importScipIndexToRelate: Error: Missing required file: ${symbol_edges_csv}" >&2
    exit 1
fi

echo "importScipIndexToRelate: CSV files found (Relate format):"
echo "importScipIndexToRelate:   - scip_symbol_nodes_relate.csv (required)"
echo "importScipIndexToRelate:   - scip_symbol_edges_relate.csv (required)"

# Check for optional files
if [ -f "${external_nodes_csv}" ]; then
    echo "importScipIndexToRelate:   - scip_external_symbol_nodes_relate.csv (optional)"
    have_external_nodes="yes"
else
    have_external_nodes="no"
fi

if [ -f "${projects_csv}" ]; then
    echo "importScipIndexToRelate:   - scip_projects_relate.csv (optional)"
    have_projects="yes"
else
    have_projects="no"
fi

# Check if database already exists
if [ -d "${RELATE_DATABASE}" ] || [ -f "${RELATE_DATABASE}" ]; then
    echo "importScipIndexToRelate: Error: Database already exists: ${RELATE_DATABASE}" >&2
    echo "importScipIndexToRelate: Remove it first to re-import." >&2
    exit 1
fi

# Build Relate import command
echo "importScipIndexToRelate: Building import command..."

# Node imports: Symbol nodes + optionally External nodes + optionally Projects
# Note: Relate-specific CSVs have :ID and :LABEL columns that specify node IDs and labels
declare -a relate_args
relate_args=("import" "--database" "${RELATE_DATABASE}")
relate_args+=("--nodes" "${symbol_nodes_csv}")

if [ "${have_external_nodes}" = "yes" ]; then
    relate_args+=("--nodes" "${external_nodes_csv}")
fi

if [ "${have_projects}" = "yes" ]; then
    relate_args+=("--nodes" "${projects_csv}")
fi

# Edge imports: Symbol edges (using :START_ID and :END_ID columns from Relate-specific CSV)
relate_args+=("--relationships" "${symbol_edges_csv}")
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
