#!/usr/bin/env bash

# Imports git history from source/ into a Relate database using the git-to-graph first-party extension.
# Adds compatibility labels and properties so existing git-history analysis Cypher queries can be partially reused.
# Requires RELATE_BIN and RELATE_DATABASE to be set. Skips when IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=none.
# Requires domains/relate-management/executeQueryFunctions.sh. Requires git.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

# Get this domain directory if not already set.
# CDPATH reduces the scope of cd to prevent unintended directory changes.
RELATE_GIT_IMPORT_DIR=${RELATE_GIT_IMPORT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}

# Get the relate-management domain directory
RELATE_MANAGEMENT_DIR=${RELATE_MANAGEMENT_DIR:-"${RELATE_GIT_IMPORT_DIR}/../relate-management"}

# Directory containing the enrichment Cypher queries for this domain
GIT_ENRICHMENT_QUERIES_DIR="${RELATE_GIT_IMPORT_DIR}/queries/enrichment"

# Overrideable defaults
SOURCE_DIRECTORY=${SOURCE_DIRECTORY:-"source"}
IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-"full"}

# RELATE_BIN and RELATE_DATABASE must be provided by the caller or environment
RELATE_BIN=${RELATE_BIN:-}
RELATE_DATABASE=${RELATE_DATABASE:-}

log_step() {
    local step_number="${1}"
    local step_description="${2}"
    echo "importGitToRelate: Step ${step_number} — ${step_description} ($(date +'%Y-%m-%dT%H:%M:%S%z'))"
}

# Skip when git import is disabled
if [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}" = "none" ]; then
    echo "importGitToRelate: Skipped (IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=none)."
    exit 0
fi

# Skip when source directory does not exist
if [ ! -d "${SOURCE_DIRECTORY}" ]; then
    echo "importGitToRelate: Source directory '${SOURCE_DIRECTORY}' not found. Skipped."
    exit 0
fi

# Validate RELATE_BIN
if [ -z "${RELATE_BIN}" ]; then
    echo "importGitToRelate: Error: RELATE_BIN is not set." >&2
    echo "importGitToRelate: Hint: Set RELATE_BIN or run domains/relate-management/setupRelate.sh first." >&2
    exit 1
fi
if [ ! -x "${RELATE_BIN}" ]; then
    echo "importGitToRelate: Error: RELATE_BIN <${RELATE_BIN}> is not executable." >&2
    exit 1
fi

# Validate RELATE_DATABASE
if [ -z "${RELATE_DATABASE}" ]; then
    echo "importGitToRelate: Error: RELATE_DATABASE is not set." >&2
    exit 1
fi
if [ ! -d "${RELATE_DATABASE}" ]; then
    echo "importGitToRelate: Error: RELATE_DATABASE <${RELATE_DATABASE}> does not exist." >&2
    echo "importGitToRelate: Hint: Run domains/relate-scip-import/importScipIndexToRelate.sh first." >&2
    exit 1
fi

echo "importGitToRelate: Starting git history import"
echo "importGitToRelate:   Source directory: ${SOURCE_DIRECTORY}"
echo "importGitToRelate:   Database: ${RELATE_DATABASE}"
echo "importGitToRelate:   Import mode: ${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}"
echo "importGitToRelate:   Relate: ${RELATE_BIN}"

# Step 1: Install git-to-graph extension if not already installed.
# Extensions are installed globally in ~/.config/relate/extensions/.
log_step "1" "Ensuring git-to-graph extension is installed..."
if "${RELATE_BIN}" extension list 2>/dev/null | grep -q "^git-to-graph"; then
    echo "importGitToRelate: git-to-graph extension already installed."
else
    echo "importGitToRelate: Installing git-to-graph extension (requires network)..."
    "${RELATE_BIN}" extension install git-to-graph
fi

# Step 2: Import each git repository found under source/.
# git-to-graph is idempotent: re-running does not duplicate data (uses MERGE).
# Note: Only IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=full is fully supported.
# The import always reads the full HEAD history regardless of the mode value.
log_step "2" "Importing git repositories from ${SOURCE_DIRECTORY}..."

repository_count=0
while IFS= read -r -d '' git_dir; do
    repository=$(dirname "${git_dir}")
    full_repository_path=$(cd "${repository}" && pwd -P)
    echo "importGitToRelate:   Importing repository: ${full_repository_path}"
    "${RELATE_BIN}" run git-to-graph "${full_repository_path}" -d "${RELATE_DATABASE}"
    repository_count=$(( repository_count + 1 ))
done < <(find -L "${SOURCE_DIRECTORY}" -type d -name ".git" -print0)

if [ "${repository_count}" -eq 0 ]; then
    echo "importGitToRelate: No git repositories found under '${SOURCE_DIRECTORY}'. Skipped."
    exit 0
fi

echo "importGitToRelate: Imported ${repository_count} git repository/repositories."

# Step 3: Add compatibility labels and properties so existing git-history analysis
# Cypher queries can be partially reused with the native git-to-graph schema.
# Sets GRAPH_DATABASE=Relate so executeQueryFunctions.sh routes to the Relate CLI.
log_step "3" "Adding compatibility labels and properties..."

export GRAPH_DATABASE=Relate
source "${RELATE_MANAGEMENT_DIR}/executeQueryFunctions.sh"

execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Add_Git_Log_Commit_Labels.cypher"
execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Add_Git_Log_Author_Labels.cypher"
execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Add_Git_Log_File_Labels.cypher"

# Step 4: Create CHANGED_TOGETHER_WITH from pre-computed CO_CHANGED.
# CO_CHANGED is computed by git-to-graph from commit-level data (no APOC needed).
log_step "4" "Creating CHANGED_TOGETHER_WITH from CO_CHANGED..."
execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Add_CHANGED_TOGETHER_WITH_Relationships.cypher"

echo ""
echo "importGitToRelate: $(date +'%Y-%m-%dT%H:%M:%S%z') Git history import complete."
echo ""
echo "importGitToRelate: Schema bridging notes:"
echo "importGitToRelate:   :Commit nodes have :Git:Log:Commit label added, sha copied to hash"
echo "importGitToRelate:   :Person nodes have :Git:Log:Author label added"
echo "importGitToRelate:   :File nodes have :Git:Log:File label added, path copied to fileName"
echo "importGitToRelate:   CO_CHANGED relationships bridged to CHANGED_TOGETHER_WITH (updateCommitCount only)"
echo ""
echo "importGitToRelate: Properties NOT available from git-to-graph (stumbling stones for full query reuse):"
echo "importGitToRelate:   Commit: parent, message, timestamp_unix, isManualCommit, isMergeCommit"
echo "importGitToRelate:   File: repositoryPath, deletedAt, createdAtEpoch, updateCommitCount"
echo "importGitToRelate:   Relationship: changeType (A/M/D/R/C) on TOUCHED/CONTAINS_CHANGED"
echo "importGitToRelate:   CHANGED_TOGETHER_WITH: confidence, support, lift, Jaccard metrics not bridged"
