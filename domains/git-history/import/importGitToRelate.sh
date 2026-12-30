#!/usr/bin/env bash

# Imports git history from source/ into a Relate database using the git-to-graph first-party extension.
# Adds compatibility labels and properties so existing git-history analysis Cypher queries can be partially reused.
# Skips when IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=none or source/ does not exist.
# Skips import silently if no git repositories are found under source/.
# Requires RELATE_BIN and RELATE_DATABASE to be set (via setupRelate.sh and importScipIndexToRelate.sh).
# Requires git.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

## Get this "domains/git-history/import" directory if not already set
# CDPATH reduces the scope of cd to prevent unintended directory changes.
GIT_HISTORY_IMPORT_DIR=${GIT_HISTORY_IMPORT_DIR:-$(CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)}
echo "importGitToRelate: GIT_HISTORY_IMPORT_DIR=${GIT_HISTORY_IMPORT_DIR}"

SCRIPTS_DIR=${SCRIPTS_DIR:-"${GIT_HISTORY_IMPORT_DIR}/../../../scripts"}
GIT_ENRICHMENT_QUERIES_DIR="${GIT_HISTORY_IMPORT_DIR}/../queries/enrichment"
GIT_RELATE_ENRICHMENT_QUERIES_DIR="${GIT_ENRICHMENT_QUERIES_DIR}/relate"
GIT_INDEXING_QUERIES_DIR="${GIT_HISTORY_IMPORT_DIR}/../queries/indexing"
GIT_VALIDATION_QUERIES_DIR="${GIT_HISTORY_IMPORT_DIR}/../queries/validation"

# Overrideable defaults
SOURCE_DIRECTORY=${SOURCE_DIRECTORY:-"source"}
IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-"relate-git-to-graph"}
GIT_TO_GRAPH_EXTENSION_VERSION=${GIT_TO_GRAPH_EXTENSION_VERSION:-"0.14.0"} # Pinned version of the git-to-graph Relate extension. Updated by Renovate.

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
    return 0 2>/dev/null || exit 0
fi

# Skip when source directory does not exist
if [ ! -d "${SOURCE_DIRECTORY}" ]; then
    echo "importGitToRelate: Source directory '${SOURCE_DIRECTORY}' not found. Skipped."
    return 0 2>/dev/null || exit 0
fi

# Validate RELATE_BIN
if [ -z "${RELATE_BIN}" ]; then
    echo "importGitToRelate: Error: RELATE_BIN is not set. Run domains/relate-management/setupRelate.sh first." >&2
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
    echo "importGitToRelate: Import SCIP data first using domains/scip-index-import/importScipIndexToRelate.sh." >&2
    exit 1
fi

echo "importGitToRelate: Starting git history import"
echo "importGitToRelate:   Source directory: ${SOURCE_DIRECTORY}"
echo "importGitToRelate:   Database: ${RELATE_DATABASE}"
echo "importGitToRelate:   Import mode: ${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}"
echo "importGitToRelate:   Relate: ${RELATE_BIN}"

# Step 1: Install the pinned git-to-graph extension version if it is not already installed.
# Extensions are installed globally in ~/.config/relate/extensions/.
# Pinning keeps the imported schema stable. Installing a different version replaces the installed one.
log_step "1" "Ensuring git-to-graph extension ${GIT_TO_GRAPH_EXTENSION_VERSION} is installed..."
if "${RELATE_BIN}" extension list 2>/dev/null | grep "^git-to-graph" | grep -qF "${GIT_TO_GRAPH_EXTENSION_VERSION}"; then
    echo "importGitToRelate: git-to-graph extension ${GIT_TO_GRAPH_EXTENSION_VERSION} already installed."
else
    echo "importGitToRelate: Installing git-to-graph extension ${GIT_TO_GRAPH_EXTENSION_VERSION} (requires network)..."
    "${RELATE_BIN}" extension install git-to-graph --version "${GIT_TO_GRAPH_EXTENSION_VERSION}"
fi

# Step 2: Import each git repository found under source/.
# git-to-graph is idempotent: re-running does not duplicate data (uses MERGE).
log_step "2" "Importing git repositories from ${SOURCE_DIRECTORY}..."

repository_count=0
repo_paths=()
repo_names=()
while IFS= read -r -d '' git_dir; do
    repository=$(dirname "${git_dir}")
    full_repository_path=$(cd "${repository}" && pwd -P)
    repo_name=$(basename "${full_repository_path}")
    echo "importGitToRelate:   Importing repository: ${full_repository_path}"
    "${RELATE_BIN}" run git-to-graph "${full_repository_path}" -d "${RELATE_DATABASE}"
    repo_paths+=("${full_repository_path}")
    repo_names+=("${repo_name}")
    repository_count=$((repository_count + 1))
done < <(find -L "${SOURCE_DIRECTORY}" -type d -name ".git" -print0)

if [ "${repository_count}" -eq 0 ]; then
    echo "importGitToRelate: No git repositories found under '${SOURCE_DIRECTORY}'. Skipped."
    return 0 2>/dev/null || exit 0
fi

echo "importGitToRelate: Imported ${repository_count} git repository/repositories."

# Steps 3-7: Add compatibility labels/properties so existing git-history queries can be reused.
# Sets GRAPH_DATABASE=Relate so executeQueryFunctions.sh routes to the Relate CLI.
export GRAPH_DATABASE=Relate
# SC1091: sourced file resolved at runtime via a variable path
# shellcheck disable=SC1091
source "${SCRIPTS_DIR}/executeQueryFunctions.sh"

log_step "3" "Adding compatibility labels..."
execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_Git_Log_Commit_Labels.cypher"
execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_Git_Log_Author_Labels.cypher"
execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_Git_Log_File_Labels.cypher"

log_step "4" "Adding compatibility properties for analysis queries..."
execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_Author_Property_to_Commits.cypher"
execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_Date_Property_to_Commits.cypher"
execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_Commit_Classification_Properties.cypher"
execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_Contains_Changed_Relationships.cypher"
# Shared with the CSV import: createdAtEpoch and lastModificationAtEpoch from the commit timestamps.
# Requires CONTAINS_CHANGED relationships and timestamp_unix on commits.
execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Set_git_log_file_dates.cypher"
log_step "5" "Adding Repository nodes and HAS_FILE relationships..."
for i in "${!repo_paths[@]}"; do
    echo "importGitToRelate:   Processing repository: ${repo_paths[$i]}"
    execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_Repository_And_Has_File_Relationships.cypher" \
        "repoPath=${repo_paths[$i]}" "repoName=${repo_names[$i]}"
done

log_step "6" "Linking git files to code files..."
# Shared with the CSV import. Requires relativePath and fileName on git files and CONTAINS_CHANGED relationships.
# The "name" and "extension" properties are required to match git files to code files.
execute_cypher_summarized "${SCRIPTS_DIR}/../cypher/General_Enrichment/Add_file_name_and_extension.cypher"
execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Add_RESOLVES_TO_relationships_to_git_files_for_SCIP.cypher"
execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Set_number_of_git_log_commits.cypher"
execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Set_number_of_git_log_file_update_commits.cypher"
# Requires updateCommitCount on git files. Code files get the relationship from their resolved git files.
execute_cypher_summarized "${GIT_RELATE_ENRICHMENT_QUERIES_DIR}/Add_CHANGED_TOGETHER_WITH_Relationships.cypher"
execute_cypher_summarized "${GIT_ENRICHMENT_QUERIES_DIR}/Add_CHANGED_TOGETHER_WITH_relationships_to_code_files.cypher"
execute_cypher_summarized "${GIT_VALIDATION_QUERIES_DIR}/Verify_git_to_code_file_unambiguous.cypher"
execute_cypher_summarized "${GIT_VALIDATION_QUERIES_DIR}/Verify_code_to_git_file_unambiguous.cypher"

log_step "7" "Creating performance indexes..."
execute_cypher_summarized "${GIT_INDEXING_QUERIES_DIR}/Create_Git_Index_Commit_Hash.cypher"
execute_cypher_summarized "${GIT_INDEXING_QUERIES_DIR}/Create_Git_Index_File_Name.cypher"
execute_cypher_summarized "${GIT_INDEXING_QUERIES_DIR}/Create_Git_Index_File_Relative_Path.cypher"
execute_cypher_summarized "${GIT_INDEXING_QUERIES_DIR}/Create_Git_Index_Commit_Author.cypher"

echo ""
echo "importGitToRelate: $(date +'%Y-%m-%dT%H:%M:%S%z') Git history import and enrichment complete."
echo ""
echo "importGitToRelate: Properties NOT bridged (gaps vs. full CSV import):"
echo "importGitToRelate:   Commit: parent (message is the subject only)"
echo "importGitToRelate:   File: deletedAt (deleted files are not marked); createdAtEpoch is the first imported commit"
echo "importGitToRelate:   CONTAINS_CHANGED/TOUCHED: changeType (A/M/D/R/C)"
echo "importGitToRelate:   git-to-graph excludes merge commits by design"
