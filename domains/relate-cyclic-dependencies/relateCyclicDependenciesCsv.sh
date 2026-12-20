#!/usr/bin/env bash

# Runs SCIP cyclic dependency analysis Cypher queries against a Relate database.
# Reuses existing cyclic-dependencies domain queries. Skips SCC (GDS not supported by Relate).
# Requires a Relate database with enriched SCIP data from domains/relate-scip-import.
# Requires domains/relate-management/executeQueryFunctions.sh, scripts/cleanupAfterReportGeneration.sh.
#
# Environment variables (optional):
#   REPORTS_DIRECTORY    Output directory for CSV files. Default: reports
#   RELATE_BIN           Path to Relate binary. Auto-detected from tools/ if not set.
#   RELATE_DATABASE      Path to Relate database. Auto-detected from data/*.db if not set.

set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

SCRIPT_DIR=$(CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
REPOSITORY_ROOT=$(cd -- "${SCRIPT_DIR}/../../" && pwd -P)

REPORTS_DIRECTORY=${REPORTS_DIRECTORY:-"reports"}
CYCLIC_DEPENDENCIES_QUERIES_DIR="${REPOSITORY_ROOT}/domains/cyclic-dependencies/queries"

# Source Relate query execution functions (auto-detects SCRIPTS_DIR = relate-management).
# Note: SCRIPTS_DIR is intentionally not set before sourcing so it auto-detects correctly.
# shellcheck disable=SC1091
source "${REPOSITORY_ROOT}/domains/relate-management/executeQueryFunctions.sh"

REPORT_NAME="cyclic-dependencies"
FULL_REPORT_DIRECTORY="${REPORTS_DIRECTORY}/${REPORT_NAME}"
mkdir -p "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Module"
mkdir -p "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Directory"
mkdir -p "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Artifact"

echo "relateCyclicDependenciesCsv: $(date +'%Y-%m-%dT%H:%M:%S%z') Processing cyclic dependencies for SCIP..."

# ── SCIP Module cyclic dependencies ──────────────────────────────────────────

execute_cypher "${CYCLIC_DEPENDENCIES_QUERIES_DIR}/Cyclic_Dependencies_for_SCIP_Module.cypher" \
    > "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Module/Cyclic_Dependencies_for_SCIP_Module.csv"
execute_cypher "${CYCLIC_DEPENDENCIES_QUERIES_DIR}/Cyclic_Dependencies_Breakdown_for_SCIP_Module.cypher" \
    > "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Module/Cyclic_Dependencies_Breakdown_for_SCIP_Module.csv"
execute_cypher "${CYCLIC_DEPENDENCIES_QUERIES_DIR}/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Module.cypher" \
    > "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Module/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Module.csv"

# ── SCIP Directory cyclic dependencies ───────────────────────────────────────

execute_cypher "${CYCLIC_DEPENDENCIES_QUERIES_DIR}/Cyclic_Dependencies_for_SCIP_Directory.cypher" \
    > "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Directory/Cyclic_Dependencies_for_SCIP_Directory.csv"
execute_cypher "${CYCLIC_DEPENDENCIES_QUERIES_DIR}/Cyclic_Dependencies_Breakdown_for_SCIP_Directory.cypher" \
    > "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Directory/Cyclic_Dependencies_Breakdown_for_SCIP_Directory.csv"
execute_cypher "${CYCLIC_DEPENDENCIES_QUERIES_DIR}/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Directory.cypher" \
    > "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Directory/Cyclic_Dependencies_Breakdown_Backward_Only_for_SCIP_Directory.csv"

# ── SCIP Artifact cyclic dependencies ────────────────────────────────────────

execute_cypher "${CYCLIC_DEPENDENCIES_QUERIES_DIR}/Cyclic_Dependencies_between_SCIP_Artifacts_as_unwinded_List.cypher" \
    > "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Artifact/Cyclic_Dependencies_between_SCIP_Artifacts_as_unwinded_List.csv"

# Note: SCC (Strongly Connected Components) is skipped — GDS is not available in Relate.

# ── Cleanup ───────────────────────────────────────────────────────────────────

# shellcheck disable=SC1091
source "${REPOSITORY_ROOT}/scripts/cleanupAfterReportGeneration.sh" "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Module"
# shellcheck disable=SC1091
source "${REPOSITORY_ROOT}/scripts/cleanupAfterReportGeneration.sh" "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Directory"
# shellcheck disable=SC1091
source "${REPOSITORY_ROOT}/scripts/cleanupAfterReportGeneration.sh" "${FULL_REPORT_DIRECTORY}/SCIP_Semantic_Index_Artifact"

echo "relateCyclicDependenciesCsv: $(date +'%Y-%m-%dT%H:%M:%S%z') Successfully finished."
