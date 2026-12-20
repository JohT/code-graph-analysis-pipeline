#!/usr/bin/env bash

# Runs git history Cypher statistics queries against a Relate database.
# Reuses existing git-history domain queries enabled by enrichments in domains/relate-git-import.
# Skips queries requiring APOC (directory stats) or RESOLVES_TO (ambiguous/unresolved files).
# Requires a Relate database with enriched git-to-graph data (see importGitToRelate.sh).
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
STATISTICS_CYPHER_DIR_GIT_HISTORY="${REPOSITORY_ROOT}/domains/git-history/queries/statistics"
STATISTICS_CYPHER_DIR_RELATE_GIT_HISTORY="${REPOSITORY_ROOT}/domains/relate-git-history/queries/statistics"

# Source Relate query execution functions (auto-detects SCRIPTS_DIR = relate-management).
# Note: SCRIPTS_DIR is intentionally not set before sourcing so it auto-detects correctly.
# shellcheck disable=SC1091
source "${REPOSITORY_ROOT}/domains/relate-management/executeQueryFunctions.sh"

REPORT_NAME="git-history"
FULL_REPORT_DIRECTORY="${REPORTS_DIRECTORY}/${REPORT_NAME}"
mkdir -p "${FULL_REPORT_DIRECTORY}"

echo "relateGitHistoryCsv: $(date +'%Y-%m-%dT%H:%M:%S%z') Processing git history..."

# ── Detailed file commit statistics ──────────────────────────────────────────
# Use Relate-adapted query (no percentile/epoch timestamps available in git-to-graph)

execute_cypher "${STATISTICS_CYPHER_DIR_RELATE_GIT_HISTORY}/List_git_files_with_commit_statistics_by_author_csv.cypher" \
    > "${FULL_REPORT_DIRECTORY}/List_git_files_with_commit_statistics_by_author.csv"

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_git_files_that_were_changed_together_with_another_file_csv.cypher" \
    > "${FULL_REPORT_DIRECTORY}/List_git_files_that_were_changed_together_with_another_file.csv"

# ── Files per commit distribution ────────────────────────────────────────────

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_git_files_per_commit_distribution_csv.cypher" \
    > "${FULL_REPORT_DIRECTORY}/List_git_files_per_commit_distribution.csv"

# ── Pairwise changed files ────────────────────────────────────────────────────

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_pairwise_changed_files.cypher" \
    > "${FULL_REPORT_DIRECTORY}/List_pairwise_changed_files.csv"

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_pairwise_changed_files_with_dependencies.cypher" \
    > "${FULL_REPORT_DIRECTORY}/List_pairwise_changed_files_with_dependencies.csv"

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_pairwise_changed_files_top_selected_metric.cypher" \
    "selected_pair_metric=updateCommitCount" \
    > "${FULL_REPORT_DIRECTORY}/List_pairwise_changed_files_top_count.csv"

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_pairwise_changed_files_top_selected_metric.cypher" \
    "selected_pair_metric=updateCommitMinConfidence" \
    > "${FULL_REPORT_DIRECTORY}/List_pairwise_changed_files_top_min_confidence.csv"

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_pairwise_changed_files_top_selected_metric.cypher" \
    "selected_pair_metric=updateCommitJaccardSimilarity" \
    > "${FULL_REPORT_DIRECTORY}/List_pairwise_changed_files_top_jaccard.csv"

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_pairwise_changed_files_top_selected_metric.cypher" \
    "selected_pair_metric=updateCommitLift" \
    > "${FULL_REPORT_DIRECTORY}/List_pairwise_changed_files_top_lift.csv"

# ── Data quality ──────────────────────────────────────────────────────────────

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/List_git_files_by_resolved_label_and_extension.cypher" \
    > "${FULL_REPORT_DIRECTORY}/List_git_files_by_resolved_label_and_extension.csv"

# ── Wordcloud data ────────────────────────────────────────────────────────────

execute_cypher "${STATISTICS_CYPHER_DIR_GIT_HISTORY}/Words_for_git_author_Wordcloud_with_frequency_csv.cypher" \
    > "${FULL_REPORT_DIRECTORY}/Words_for_git_author_Wordcloud_with_frequency.csv"

# Note: Skipped queries (not compatible with Relate):
#   List_git_file_directories_with_commit_statistics_csv.cypher — uses APOC (apoc.coll.toSet, apoc.text.join)
#   List_ambiguous_git_files.cypher — requires RESOLVES_TO relationships (not bridged in PoC)
#   List_unresolved_git_files.cypher — requires RESOLVES_TO relationships (not bridged in PoC)

# ── Cleanup ───────────────────────────────────────────────────────────────────

# shellcheck disable=SC1091
source "${REPOSITORY_ROOT}/scripts/cleanupAfterReportGeneration.sh" "${FULL_REPORT_DIRECTORY}"

echo "relateGitHistoryCsv: $(date +'%Y-%m-%dT%H:%M:%S%z') Successfully finished."
