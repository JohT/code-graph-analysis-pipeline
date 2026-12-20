#!/usr/bin/env bash

# Generates git history charts as SVG files using Python against Relate database CSV data.
# Calls relateGitHistoryCsv.sh first if the primary CSV file is missing.
# Delegates to existing gitHistoryCharts.py from the git-history domain.
# Requires relateGitHistoryCsv.sh, domains/git-history/gitHistoryCharts.py.
#
# Environment variables (optional):
#   REPORTS_DIRECTORY    Directory containing CSV files. Default: reports
#   RELATE_BIN           Path to Relate binary. Auto-detected if not set.
#   RELATE_DATABASE      Path to Relate database. Auto-detected if not set.

set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

SCRIPT_DIR=$(CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
REPOSITORY_ROOT=$(cd -- "${SCRIPT_DIR}/../../" && pwd -P)

REPORTS_DIRECTORY=${REPORTS_DIRECTORY:-"reports"}

REPORT_NAME="git-history"
FULL_REPORT_DIRECTORY="${REPORTS_DIRECTORY}/${REPORT_NAME}"
mkdir -p "${FULL_REPORT_DIRECTORY}"

echo "relateGitHistoryPython: $(date +'%Y-%m-%dT%H:%M:%S%z') Starting git history chart generation..."

# Generate CSV data files if the primary output is not yet present.
# When running after relateGitHistoryCsv.sh has already run, this is a no-op.
PRIMARY_CSV="${FULL_REPORT_DIRECTORY}/List_git_files_with_commit_statistics_by_author.csv"
if [ ! -f "${PRIMARY_CSV}" ]; then
    echo "relateGitHistoryPython: Primary CSV not found — running relateGitHistoryCsv.sh first."
    bash "${SCRIPT_DIR}/relateGitHistoryCsv.sh"
fi

time python "${REPOSITORY_ROOT}/domains/git-history/gitHistoryCharts.py" \
    --report_directory "${FULL_REPORT_DIRECTORY}"

# shellcheck disable=SC1091
source "${REPOSITORY_ROOT}/scripts/cleanupAfterReportGeneration.sh" "${FULL_REPORT_DIRECTORY}"

echo "relateGitHistoryPython: $(date +'%Y-%m-%dT%H:%M:%S%z') Successfully finished."
