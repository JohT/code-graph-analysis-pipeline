#!/usr/bin/env bash

# Experimental end-to-end SCIP analysis workflow with Relate (file-based graph database).
# Automates setup, SCIP CSV conversion, import, git history import, analysis reports, and starts an interactive Relate server.
#
# Requires: SCIP *.json indices in the indices/ subdirectory of the analysis workspace.
# Optionally imports git history when a source/ directory with git repositories is present.
# Run from: the analysis workspace directory (e.g., temp/MyProject).
#
# Usage:
#   cd temp/MyProject
#   ../../domains/relate-management/analyzeWithRelateExperimental.sh
#
# Optional flags:
#   --keep-running     Keep Relate server running after script completes (manual exploration)
#   --help             Print this usage information and exit
#
# Environment variables (optional):
#   INDICES_DIRECTORY                        Directory containing *.scip.json files. Default: indices
#   IMPORT_DIRECTORY                         Temporary directory for SCIP CSV files. Default: import
#   TOOLS_DIRECTORY                          Directory where Relate is installed. Default: tools
#   DATA_DIRECTORY                           Directory for database and state files. Default: data
#   RUNTIME_DIRECTORY                        Directory for logs and runtime data. Default: runtime
#   REPORTS_DIRECTORY                        Directory for analysis CSV and chart output. Default: reports
#   RELATE_VERSION                           Relate version to use. Default: 1.7.0
#   SOURCE_DIRECTORY                         Directory containing git repositories. Default: source
#   IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT Set to none to skip git history import. Default: full

# Fail on any error
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

# Script directory (absolute path)
SCRIPT_DIR=$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )
REPOSITORY_ROOT=$( cd -- "${SCRIPT_DIR}/../../" && pwd -P )

# Overrideable variables
INDICES_DIRECTORY=${INDICES_DIRECTORY:-"indices"}
IMPORT_DIRECTORY=${IMPORT_DIRECTORY:-"import"}
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"}
DATA_DIRECTORY=${DATA_DIRECTORY:-"data"}
RUNTIME_DIRECTORY=${RUNTIME_DIRECTORY:-"runtime"}
REPORTS_DIRECTORY=${REPORTS_DIRECTORY:-"reports"}
RELATE_VERSION=${RELATE_VERSION:-"1.7.0"}
RELATE_DATABASE=${RELATE_DATABASE:-"${DATA_DIRECTORY}/relate-scip.db"}

# Local state
keep_running=false

# Function to display usage
usage() {
    local exit_code="${1:-0}"
    cat << EOF
Usage: $0 [OPTIONS]

Experimental end-to-end SCIP analysis workflow with Relate.
Automates setup, SCIP CSV conversion, import, git history import, analysis reports, and starts an interactive Relate server.

Options:
  --keep-running     Keep Relate server running after script completes (manual exploration)
  --help             Print this usage information and exit

Prerequisites:
  - Run from the analysis workspace directory (e.g., temp/MyProject)
  - Create an 'indices' subdirectory containing one or more *.scip.json files
  - Optionally create a 'source' subdirectory containing git repositories for git history import

Environment variables (optional):
  INDICES_DIRECTORY                        Directory containing *.scip.json files. Default: indices
  IMPORT_DIRECTORY                         Temporary directory for SCIP CSV files. Default: import
  TOOLS_DIRECTORY                          Directory where Relate is installed. Default: tools
  DATA_DIRECTORY                           Directory for database and state files. Default: data
  RUNTIME_DIRECTORY                        Directory for logs and runtime data. Default: runtime
  REPORTS_DIRECTORY                        Directory for analysis CSV and chart output. Default: reports
  RELATE_VERSION                           Relate version to use. Default: 1.7.0
  RELATE_DATABASE                          Path to Relate database. Default: ${DATA_DIRECTORY}/relate-scip.db
  SOURCE_DIRECTORY                         Directory containing git repositories. Default: source
  IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT Set to none to skip git history import. Default: full

Example:
  cd temp/MyProject
  ../../domains/relate-management/analyzeWithRelateExperimental.sh

EOF
    exit "${exit_code}"
}

# Parse arguments
while [ $# -gt 0 ]; do
    case "$1" in
        --keep-running)
            keep_running=true
            shift
            ;;
        --help)
            usage 0
            ;;
        *)
            echo "analyzeWithRelateExperimental: Unknown option: $1" >&2
            usage 1
            ;;
    esac
done

# Verify working directory
current_dir="$( pwd -P )"
echo "analyzeWithRelateExperimental: Starting from: ${current_dir}"
echo ""

# Check if indices directory exists and contains SCIP files
if [ ! -d "${INDICES_DIRECTORY}" ]; then
    echo "analyzeWithRelateExperimental: ERROR: Indices directory not found at ${INDICES_DIRECTORY}" >&2
    echo "analyzeWithRelateExperimental: Expected to find one or more *.scip.json files here" >&2
    exit 2
fi

scip_count=$( find "${INDICES_DIRECTORY}" -maxdepth 1 -name "*.scip.json" -type f | wc -l )
if [ "${scip_count}" -eq 0 ]; then
    echo "analyzeWithRelateExperimental: ERROR: No *.scip.json files found in ${INDICES_DIRECTORY}" >&2
    exit 2
fi

echo "analyzeWithRelateExperimental: Found ${scip_count} SCIP index file(s)"
echo ""

# Step 1: Setup Relate (install if needed)
echo "analyzeWithRelateExperimental: Step 1 — Installing Relate..."
TOOLS_DIRECTORY="${TOOLS_DIRECTORY}" \
    source "${REPOSITORY_ROOT}/domains/relate-management/setupRelate.sh"
echo ""

# Step 2: Convert SCIP indices to CSV (using admin format for Relate compatibility)
# Skip if admin CSV files already exist
symbol_nodes_admin="${IMPORT_DIRECTORY}/scip_symbol_nodes_admin.csv"
symbol_edges_admin="${IMPORT_DIRECTORY}/scip_symbol_edges_admin.csv"
if [ -f "${symbol_nodes_admin}" ] && [ -f "${symbol_edges_admin}" ]; then
    echo "analyzeWithRelateExperimental: Step 2 — SCIP CSV files already exist, skipping conversion"
else
    echo "analyzeWithRelateExperimental: Step 2 — Converting SCIP indices to CSV..."
    INDICES_DIRECTORY="${INDICES_DIRECTORY}" \
    IMPORT_DIRECTORY="${IMPORT_DIRECTORY}" \
        source "${REPOSITORY_ROOT}/domains/scip-index-import/convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh"
fi
echo ""

# Step 3: Import CSV into Relate
# Skip if database already exists
if [ -d "${DATA_DIRECTORY}/relate-scip.db" ] || [ -f "${DATA_DIRECTORY}/relate-scip.db" ]; then
    echo "analyzeWithRelateExperimental: Step 3 — Relate database already exists, skipping import"
else
    echo "analyzeWithRelateExperimental: Step 3 — Importing CSV into Relate..."
    IMPORT_DIRECTORY="${IMPORT_DIRECTORY}" \
    DATA_DIRECTORY="${DATA_DIRECTORY}" \
    RELATE_DATABASE="${RELATE_DATABASE}" \
    TOOLS_DIRECTORY="${TOOLS_DIRECTORY}" \
    RELATE_VERSION="${RELATE_VERSION}" \
        source "${REPOSITORY_ROOT}/domains/relate-scip-import/importScipIndexToRelate.sh"
fi
echo ""

# Step 3.5: Enrich Relate database with structural relationships
echo "analyzeWithRelateExperimental: Step 3.5 — Enriching SCIP data in Relate..."
RELATE_BIN="${RELATE_BIN}" \
RELATE_DATABASE="${RELATE_DATABASE}" \
    bash "${REPOSITORY_ROOT}/domains/relate-scip-import/enrichScipDataInRelate.sh"
echo ""

# Step 3.7: Import git history when source/ exists and import is not disabled.
# git-to-graph is idempotent: re-running the same repository does not duplicate data.
if [ -d "${SOURCE_DIRECTORY:-source}" ] && [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-full}" != "none" ]; then
    echo "analyzeWithRelateExperimental: Step 3.7 — Importing git history from ${SOURCE_DIRECTORY:-source}..."
    RELATE_BIN="${RELATE_BIN}" \
    RELATE_DATABASE="${RELATE_DATABASE}" \
    SOURCE_DIRECTORY="${SOURCE_DIRECTORY:-source}" \
    IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT="${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-full}" \
        bash "${REPOSITORY_ROOT}/domains/relate-git-import/importGitToRelate.sh"
else
    echo "analyzeWithRelateExperimental: Step 3.7 — Skipping git history import (no source/ or IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=none)."
fi
echo ""

# Step 4: Run cyclic dependency analysis (SCIP only; SCC skipped — GDS not available in Relate)
echo "analyzeWithRelateExperimental: Step 4 — Running cyclic dependency analysis..."
RELATE_BIN="${RELATE_BIN}" \
RELATE_DATABASE="${RELATE_DATABASE}" \
REPORTS_DIRECTORY="${REPORTS_DIRECTORY}" \
    bash "${REPOSITORY_ROOT}/domains/relate-cyclic-dependencies/relateCyclicDependenciesCsv.sh"
echo ""

# Step 5: Run git history analysis (requires Step 3.7 to have imported git data)
if [ -d "${SOURCE_DIRECTORY:-source}" ] && [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-full}" != "none" ]; then
    echo "analyzeWithRelateExperimental: Step 5 — Running git history analysis..."
    RELATE_BIN="${RELATE_BIN}" \
    RELATE_DATABASE="${RELATE_DATABASE}" \
    REPORTS_DIRECTORY="${REPORTS_DIRECTORY}" \
        bash "${REPOSITORY_ROOT}/domains/relate-git-history/relateGitHistoryCsv.sh"
    echo ""

    # Step 6: Generate git history Python charts from the CSV files
    echo "analyzeWithRelateExperimental: Step 6 — Generating git history charts..."
    REPORTS_DIRECTORY="${REPORTS_DIRECTORY}" \
        bash "${REPOSITORY_ROOT}/domains/relate-git-history/relateGitHistoryPython.sh"
else
    echo "analyzeWithRelateExperimental: Step 5 — Skipping git history analysis (no git data imported)."
    echo "analyzeWithRelateExperimental: Step 6 — Skipping git history charts (no git data)."
fi
echo ""

# Step 7: Start Relate server
echo "analyzeWithRelateExperimental: Step 7 — Starting Relate server..."
TOOLS_DIRECTORY="${TOOLS_DIRECTORY}" \
DATA_DIRECTORY="${DATA_DIRECTORY}" \
RUNTIME_DIRECTORY="${RUNTIME_DIRECTORY}" \
RELATE_VERSION="${RELATE_VERSION}" \
    source "${SCRIPT_DIR}/startRelate.sh"
echo ""

# Display connection information
auth_token_file="${DATA_DIRECTORY}/relate-scip.db.auth-token"
if [ -f "${auth_token_file}" ]; then
    auth_credentials=$( cat "${auth_token_file}" )
    username=$( echo "${auth_credentials}" | cut -d: -f1 )
    password=$( echo "${auth_credentials}" | cut -d: -f2- )
    echo "analyzeWithRelateExperimental: =========================================="
    echo "analyzeWithRelateExperimental: Relate is now running!"
    echo "analyzeWithRelateExperimental: =========================================="
    echo ""
    echo "Connect via Neo4j Browser:"
    echo "  1. Navigate to https://browser.neo4j.io"
    echo "  2. Protocol: bolt://127.0.0.1:7688"
    echo "  3. Username: ${username}"
    echo "  4. Password: ${password}"
    echo ""
    echo "Or connect locally:"
    echo "  HTTP:  http://127.0.0.1:7687"
    echo "  Bolt:  bolt://127.0.0.1:7688"
    echo ""
    echo "Logs: tail -f ${RUNTIME_DIRECTORY}/logs/relate.log"
    echo "Stop: ./stopRelate.sh"
    echo ""
fi

# Keep running or stop based on flag
if [ "${keep_running}" = false ]; then
    echo "analyzeWithRelateExperimental: Analysis complete. Stopping Relate server..."
    source "${SCRIPT_DIR}/stopRelate.sh"
    echo "analyzeWithRelateExperimental: Done."
else
    echo "analyzeWithRelateExperimental: Keeping Relate server running. Press Ctrl+C to stop, then run:"
    echo "analyzeWithRelateExperimental:   ./stopRelate.sh"
    echo ""
    sleep infinity
fi

exit 0
