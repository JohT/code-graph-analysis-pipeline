#!/usr/bin/env bash

# Coordinates the import of git data from the given --source directory where one ore more git repositories are located and the value of the environment variable IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT.

# Requires executeQueryFunctions.sh, createGitLogData.sh, createAggregatedGitLogData

# Note: This script needs the path to source directory that contains one or more git repositories. It defaults to SOURCE_DIRECTORY ("source"). 
# Note: Import will be skipped without an error if the source directory doesn't any git repositories.
# Note: This script needs git to be installed.
# Note: IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT="plugin" is default and recommended (uses jQAssistant git plugin).
# Options "aggregated" and "full" will become important in future for SCIP index-based analysis without jQAssistant.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exist on errors within piped commands)
set -o errexit -o pipefail

# Overrideable Defaults
SOURCE_DIRECTORY=${SOURCE_DIRECTORY:-"source"} # Get the source repository directory (defaults to "source")
IMPORT_DIRECTORY=${IMPORT_DIRECTORY:-"import"}
IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-"plugin"} # Select how to import git log data. Options: "none", "aggregated", "full" and "plugin". Default="plugin" or "full" if `--skip-jqassistant` is used.

# Default and initial values for command line options
source="${SOURCE_DIRECTORY}"

logInfo() {
    local infoMessage="${1}"
    local COLOR_INFO='\033[0;30m' # dark grey
    local COLOR_DEFAULT='\033[0m'
    echo -e "${COLOR_INFO}importGit: Info: ${infoMessage}${COLOR_DEFAULT}"
}

logWarning() {
    local warningMessage="${1}"
    local COLOR_WARNING='\033[0;33m' # yellow
    local COLOR_DEFAULT='\033[0m'
    echo -e "${COLOR_WARNING}importGit: Warning: ${warningMessage}${COLOR_DEFAULT}" >&2
}

logError() {
    local errorMessage="${1}"
    local COLOR_ERROR='\033[0;31m' # red
    local COLOR_DEFAULT='\033[0m'
    echo -e "${COLOR_ERROR}importGit: Error: ${errorMessage}${COLOR_DEFAULT}" >&2
}

# Read  command line options
USAGE="importGit: Usage: $0 [--source <directory containing git repositories>(default=source)]"
while [ "$#" -gt "0" ]; do
  key="$1"
  case $key in
    --source)
      source="$2"
      # Check if the explicitly given source is a valid directory
      if [ ! -d "${source}" ] ; then
        logError "The given source <${source}> is not a directory"
        echo "${USAGE}" >&2
        exit 1
      fi
      shift
      ;;
    *)
      logError "Unknown option: ${key}"
      echo "${USAGE}" >&2
      exit 1
  esac
  shift
done

# Validate IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT to have a supported value (none, plugin, full, aggregated)
if [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-}" = "relate-git-to-graph" ]; then
    logError "relate-git-to-graph requires GRAPH_DATABASE=Relate. Use --graph-database Relate with analyze.sh instead of importing via importGit.sh."
    exit 1
fi
if [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-}" != "none" ] && \
   [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-}" != "plugin" ] && \
   [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-}" != "full" ] && \
   [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-}" != "aggregated" ]; then
    logError "IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT has an unsupported value: ${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}. Pick one of: none, plugin, full, aggregated."
    exit 1
fi

logInfo "source directory to look for git repositories=${source}"

## Get this "scripts" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution. 
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
GIT_HISTORY_IMPORT_DIR=${GIT_HISTORY_IMPORT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )} # This "import" directory
logInfo "GIT_HISTORY_IMPORT_DIR=${GIT_HISTORY_IMPORT_DIR}"

# Get the central "scripts" directory by navigating three levels up from this domain's import directory.
SCRIPTS_DIR=${SCRIPTS_DIR:-"${GIT_HISTORY_IMPORT_DIR}/../../../scripts"}
logInfo "SCRIPTS_DIR=${SCRIPTS_DIR}"

# Cypher enrichment queries are in this domain's queries/enrichment directory.
GIT_LOG_CYPHER_DIR="${GIT_HISTORY_IMPORT_DIR}/../queries/enrichment"
logInfo "GIT_LOG_CYPHER_DIR=${GIT_LOG_CYPHER_DIR}"

# Cypher validation queries are in this domain's queries/validation directory.
GIT_LOG_VALIDATION_CYPHER_DIR="${GIT_HISTORY_IMPORT_DIR}/../queries/validation"
logInfo "GIT_LOG_VALIDATION_CYPHER_DIR=${GIT_LOG_VALIDATION_CYPHER_DIR}"

# Define functions (like execute_cypher and execute_cypher_summarized) to execute cypher queries from within a given file
source "${SCRIPTS_DIR}/executeQueryFunctions.sh"

# Define functions (like get_csv_column_value and is_csv_column_greater_zero) to parse CSV format strings from Cypher query results.
source "${SCRIPTS_DIR}/parseCsvFunctions.sh"

deleteExistingGitData() {
  echo "importGit: Deleting already imported git data..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Delete_git_log_data.cypher"
}

# Verifies that all commits from Pass 1 were successfully imported by comparing expected count vs database delta.
# Parameters: 1) expected number of commits from Pass 1 import result, 2) baseline commit count before import (default: 0)
# Uses delta (actual - baseline) to support multi-repo imports where the global count accumulates across repos.
# Exits with error code 1 if delta doesn't match expected (fail-fast on partial import)
verify_pass1_commit_count() {
  local expected_commits="${1:-}"
  local baseline_commits="${2:-0}"
  if [ -z "${expected_commits}" ]; then
    logError "verify_pass1_commit_count() requires expected commit count argument"
    return 1
  fi

  echo "importGit: Verifying Pass 1 imported ${expected_commits} commits..."

  local actual_result
  actual_result=$(execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Query_count_git_log_commits.cypher")

  local actual_commits
  actual_commits=$(get_csv_column_value "${actual_result}" "commitCount")
  local imported_commits=$(( actual_commits - baseline_commits ))

  if [ "${imported_commits}" -ne "${expected_commits}" ]; then
    logError "Pass 1 incomplete. Expected ${expected_commits} commits, found ${imported_commits} newly imported (global: ${actual_commits}, baseline: ${baseline_commits}). Aborting."
    return 1
  fi
}

verify_pass2a_file_count() {
  echo "importGit: Checking that Git:Log:File nodes were created..."

  local actual_result
  actual_result=$(execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Query_count_git_log_files.cypher")

  local actual_files
  actual_files=$(get_csv_column_value "${actual_result}" "fileCount")

  if [ "${actual_files}" -le 0 ]; then
    logError "Pass 2a failed to create any file nodes. Found ${actual_files} files in database. Aborting."
    return 1
  fi
  
  echo "importGit: Pass 2a verified - ${actual_files} Git:Log:File nodes in database."
}

# Parameters: 1) expected relationship count from Pass 2b import result, 2) baseline relationship count before import (default: 0)
# Uses delta (actual - baseline) to support multi-repo imports where the global count accumulates across repos.
verify_pass2b_relationships() {
  local expected_relationships="${1:-}"
  local baseline_relationships="${2:-0}"
  if [ -z "${expected_relationships}" ]; then
    logError "verify_pass2b_relationships() requires expected relationship count argument"
    return 1
  fi

  echo "importGit: Verifying Pass 2b created ${expected_relationships} CONTAINS_CHANGED relationships..."

  local actual_result
  actual_result=$(execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Query_count_git_log_relationships.cypher")

  local actual_relationships
  actual_relationships=$(get_csv_column_value "${actual_result}" "relationshipCount")
  local created_relationships=$(( actual_relationships - baseline_relationships ))

  if [ "${created_relationships}" -ne "${expected_relationships}" ]; then
    logError "Pass 2b incomplete. Expected ${expected_relationships} relationships, found ${created_relationships} newly created (global: ${actual_relationships}, baseline: ${baseline_relationships}). Aborting."
    return 1
  fi
}

# Verifies that Git:File nodes have createdAtEpoch property set. Logs a non-fatal warning if missing.
# Optional parameter: context message (defaults to generic message)
verify_git_file_creation_dates() {
  local context_message="${1:-}"
  
  echo "importGit: Verifying git file creation dates...${context_message:+ ($context_message)}"
  
  local dataVerificationResult
  dataVerificationResult=$( execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Verify_git_missing_create_date.cypher")
  
  if is_csv_column_greater_zero "${dataVerificationResult}" "numberOfMissingCreateDateEntries"; then
      # Warning: The git file creation date must not be missing. However, this is not important enough to stop the analysis.
      #          Therefore, it will only be a warning and subsequent queries will use a default date in these cases.
      logWarning "Git:File nodes with missing createdAtEpoch property detected! Affected number of nodes: $(get_csv_column_value "${dataVerificationResult}" "numberOfMissingCreateDateEntries")"
      # Since this is now only a warning, execution will be continued.
  fi
}

# Creates one (Git:Repository) node with information about the repository.  
# The first and only parameter is the absolute/full repository directory path.
create_git_repository_node() {
    local full_local_repository_path="${1:-}"
    if [ -z "${full_local_repository_path}" ]; then
        logError "create_git_repository_node() requires a repository path argument"
        return 1
    fi
    if [ ! -d "${full_local_repository_path}" ]; then
        logError "Repository directory does not exist: ${full_local_repository_path}"
        return 1
    fi
    echo "importGit:   - full_local_repository_path=${full_local_repository_path}"

    local_repository=$(basename "${full_local_repository_path}")
    echo "importGit:   - local_repository=    ${local_repository}"

    remote_origin=$(cd "${full_local_repository_path}" ;git config --get remote.origin.url || true)
    remote_origin=$(basename -s .git "${remote_origin}" || true)
    echo "importGit:   - remote_origin=       ${remote_origin}"

    current_tags=$(cd "${full_local_repository_path}" ;git tag --points-at HEAD | paste -sd "," - || true)
    echo "importGit:   - current_tags=        ${current_tags}"
    
    current_branch=$(cd "${full_local_repository_path}" ;git rev-parse --abbrev-ref HEAD 2>/dev/null || true)
    echo "importGit:   - current_branch=      ${current_branch}"

    current_commit=$(cd "${full_local_repository_path}" ;git rev-parse HEAD || true)
    echo "importGit:   - current_commit=      ${current_commit}"

    execute_cypher "${GIT_LOG_CYPHER_DIR}/Create_git_repository_node.cypher" \
      "git_repository_origin=${remote_origin}" \
      "git_repository_current_tags=${current_tags}" \
      "git_repository_current_branch=${current_branch}" \
      "git_repository_current_commit=${current_commit}" \
      "git_repository_directory_name=${local_repository}" \
      "git_repository_absolute_directory_name=${full_local_repository_path}"
}

importGitLog() {
  echo "importGit: Preparing import by creating indexes for the full git log..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_author_name.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_commit_hash.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_commit_parent.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_file_name.cypher"

  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Pass 1: Importing git commit and author nodes from gitLogCommits.csv..."
  local baseline_commit_result
  baseline_commit_result=$(execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Query_count_git_log_commits.cypher")
  local baseline_commits
  baseline_commits=$(get_csv_column_value "${baseline_commit_result}" "commitCount")
  local pass1_result
  pass1_result=$(time execute_cypher "${GIT_LOG_CYPHER_DIR}/Import_git_log_nodes_csv_data.cypher")

  local expected_commits
  expected_commits=$(get_csv_column_value "${pass1_result}" "numberOfCommits")

  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Verifying Pass 1 imported ${expected_commits} commits..."
  if ! verify_pass1_commit_count "${expected_commits}" "${baseline_commits}"; then
      exit 1
  fi

  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Pass 2a: Creating git file nodes from gitLog.csv..."
  time execute_cypher "${GIT_LOG_CYPHER_DIR}/Import_git_log_files_csv_data.cypher" "${@}"

  # Verify Pass 2a by checking database count (simpler than calculating from CSV)
  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Verifying Pass 2a created file nodes..."
  if ! verify_pass2a_file_count; then
      exit 1
  fi

  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Pass 2b: Creating commit-file relationships from gitLog.csv..."
  local baseline_relationship_result
  baseline_relationship_result=$(execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Query_count_git_log_relationships.cypher")
  local baseline_relationships
  baseline_relationships=$(get_csv_column_value "${baseline_relationship_result}" "relationshipCount")
  local pass2b_result
  pass2b_result=$(time execute_cypher "${GIT_LOG_CYPHER_DIR}/Import_git_log_relationships_csv_data_pass2b.cypher" "${@}")

  local expected_relationships
  expected_relationships=$(get_csv_column_value "${pass2b_result}" "relationshipsCreated")

  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Verifying Pass 2b created ${expected_relationships} relationships..."
  if ! verify_pass2b_relationships "${expected_relationships}" "${baseline_relationships}"; then
      exit 1
  fi

  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Pass 3: Creating repository-level relationships..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Create_git_log_repo_commit_relationships.cypher" "${@}"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Create_git_log_repo_author_relationships.cypher" "${@}"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Create_git_log_repo_file_relationships.cypher" "${@}"

  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating relationships for parent commits..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_HAS_PARENT_relationships_to_commits.cypher"
}

verify_aggregated_import_authors() {
  echo "importGit: Checking that Git:Log:Author nodes were created..."

  local actual_result
  actual_result=$(execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Query_count_aggregated_git_log_authors.cypher")

  local actual_authors
  actual_authors=$(get_csv_column_value "${actual_result}" "authorCount")

  if [ "${actual_authors}" -le 0 ]; then
    logError "Aggregated import created no author nodes. Found ${actual_authors} authors in database. Aborting."
    return 1
  fi

  echo "importGit: Aggregated import verified - ${actual_authors} Git:Log:Author nodes in database."
}

verify_aggregated_import_change_spans() {
  echo "importGit: Checking that Git:Log:ChangeSpan nodes were created..."

  local actual_result
  actual_result=$(execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Query_count_aggregated_git_log_change_spans.cypher")

  local actual_spans
  actual_spans=$(get_csv_column_value "${actual_result}" "changeSpanCount")

  if [ "${actual_spans}" -le 0 ]; then
    logError "Aggregated import created no change span nodes. Found ${actual_spans} change spans in database. Aborting."
    return 1
  fi

  echo "importGit: Aggregated import verified - ${actual_spans} Git:Log:ChangeSpan nodes in database."
}

importAggregatedGitLog() {
  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Preparing import by creating indexes for the aggregated git log..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_author_name.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_author_email.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_change_span_year.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_change_span_month.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_file_name.cypher"

  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing aggregated git log data into the Graph..."
  time execute_cypher "${GIT_LOG_CYPHER_DIR}/Import_aggregated_git_log_csv_data.cypher" "${@}"
  echo "importGit: $(date +'%Y-%m-%dT%H:%M:%S%z') Aggregated import complete."
}

commonPostGitImport() {
  echo "importGit: Creating relationships to nodes with matching file names..."
  # The "name" and "extension" properties of git files are required to match them with code files.
  # On the first run, "prepareAnalysis.sh" adds them only after this import.
  execute_cypher "${SCRIPTS_DIR}/../cypher/General_Enrichment/Add_file_name_and_extension.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_RESOLVES_TO_relationships_to_git_files_for_Java.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_RESOLVES_TO_relationships_to_git_files_for_Typescript.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_RESOLVES_TO_relationships_to_git_files_for_SCIP.cypher"

  echo "importGit: Creating relationships to file nodes that where changed together..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_CHANGED_TOGETHER_WITH_relationships_to_git_files.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_CHANGED_TOGETHER_WITH_relationships_to_code_files.cypher"

  # Since it's currently not possible to rule out ambiguity in git<->code file matching,
  # the following verifications are only an additional info in the log rather than an error.
  echo "importGit: Running verification queries for troubleshooting (non failing)..."
  execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Verify_git_to_code_file_unambiguous.cypher"
  execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Verify_code_to_git_file_unambiguous.cypher"
  execute_cypher "${GIT_LOG_VALIDATION_CYPHER_DIR}/Verify_git_missing_CHANGED_TOGETHER_WITH_properties.cypher"
}

postGitLogImport() {
  # Classify commits first: isManualCommit must be set before commonPostGitImport runs CHANGED_TOGETHER_WITH.
  echo "importGit: Classify git commits (e.g. isMergeCommit, isAutomatedCommit)..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_commit_classification_properties.cypher"

  # RESOLVES_TO relationships must be created before the number-of-commits and update-count queries.
  commonPostGitImport
  
  echo "importGit: Add numberOfGitCommits property to nodes with matching file names..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_number_of_git_log_commits.cypher"

  echo "importGit: Add updateCommitCount property to file nodes and code nodes with matching file names..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_number_of_git_log_file_update_commits.cypher"

  echo "importGit: Setting file creation and last modification dates for CSV log files..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_git_log_file_dates.cypher"

  echo "importGit: Creating relationships to file nodes that were changed together (CSV log schema)..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_CHANGED_TOGETHER_WITH_relationships_to_git_log_files.cypher"

  # Verify file creation dates are now set (runs after date enrichment query)
  verify_git_file_creation_dates "after date enrichment"
}

postGitPluginImport() {
  echo "importGit: Creating indexes for plugin-provided git data..."

  # TODO: The deletion of all plain files in the "/.git" directory is needed
  #       until there is a way to exclude all files inside a directory
  #       while still being able to get them analyzed by the git plugin.
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Delete_plain_git_directory_file_nodes.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_commit_sha.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_file_name.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_file_relative_path.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Index_absolute_file_name.cypher"

  # Classify commits first: isManualCommit must be set before commonPostGitImport runs CHANGED_TOGETHER_WITH.
  echo "importGit: Classify git commits (e.g. isMergeCommit, isAutomatedCommit)..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_commit_classification_properties.cypher"

  # Set updateCommitCount on git files before CHANGED_TOGETHER_WITH computation needs it
  echo "importGit: Add updateCommitCount property to git file nodes..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_number_of_git_plugin_update_commits.cypher"

  # RESOLVES_TO relationships must be created before the number-of-commits and update-count queries.
  commonPostGitImport

  echo "importGit: Add numberOfGitCommits property to nodes with matching file names..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_number_of_git_plugin_commits.cypher"
  # Runs a second time: first run (before commonPostGitImport) set updateCommitCount on Git:File nodes so
  # CHANGED_TOGETHER_WITH could read it. This run propagates updateCommitCount to code files via RESOLVES_TO.
  echo "importGit: Propagate updateCommitCount to code file nodes via RESOLVES_TO..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_number_of_git_plugin_update_commits.cypher"

  # Verify file creation dates after all plugin-provided data and enrichment
  verify_git_file_creation_dates "plugin import"
}

postAggregatedGitLogImport() {
  # RESOLVES_TO relationships must be created before the number-of-commits and update-count queries
  commonPostGitImport

  # updateCommitCount (change span count per file) must be set before CHANGED_TOGETHER_WITH reads it
  echo "importGit: Add updateCommitCount property to aggregated git file nodes and code files..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_number_of_aggregated_git_log_file_update_commits.cypher"

  echo "importGit: Add numberOfGitCommits property to nodes with matching file names..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Set_number_of_aggregated_git_commits.cypher"

  echo "importGit: Creating CHANGED_TOGETHER_WITH relationships for aggregated git files..."
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_CHANGED_TOGETHER_WITH_relationships_to_aggregated_git_files.cypher"
  execute_cypher "${GIT_LOG_CYPHER_DIR}/Add_CHANGED_TOGETHER_WITH_relationships_to_code_files.cypher"

  # Verify file creation dates after all aggregated data and enrichment
  verify_git_file_creation_dates "aggregated import"
}

# Create import directory in case it doesn't exist.
mkdir -p "${IMPORT_DIRECTORY}"

# Internal constants
NEO4J_FULL_IMPORT_DIRECTORY=$(cd "${IMPORT_DIRECTORY}"; pwd)

# Skip import if it is switched off ("none") or if it already taken care of by a plugin ("plugin"), which is the default.
if [ ! "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}" = "none" ] && [ ! "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}" = "plugin" ]; then

  existing_data_has_been_deleted=false

  for repository in $(find -L "${source}" -type d -name ".git" -print0 | xargs -0 -r -I {} dirname {}); do
    # Prepare import by cleaning existing data first
    if [ "${existing_data_has_been_deleted}" = false ] ; then
      deleteExistingGitData
      existing_data_has_been_deleted=true
    fi
    
    echo "importGit: Importing git repository ${repository}"
    full_repository_path=$(cd "${repository}"; pwd)
    
    create_git_repository_node "${full_repository_path}"

    if [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}" = "aggregated" ]; then
    # Import pre-aggregated git log data (no single commits) when IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT = "aggregated"
        (cd "${repository}" && source "${GIT_HISTORY_IMPORT_DIR}/createAggregatedGitLogData.sh" "${NEO4J_FULL_IMPORT_DIRECTORY}/aggregatedGitLog.csv")
        importAggregatedGitLog "git_repository_absolute_directory_name=${full_repository_path}"
        if ! verify_pass2a_file_count; then
          exit 1
        fi
        if ! verify_aggregated_import_authors; then
          exit 1
        fi
        if ! verify_aggregated_import_change_spans; then
          exit 1
        fi
    else
    # Import git log data with every commit when IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT = "full"
        (cd "${repository}" && source "${GIT_HISTORY_IMPORT_DIR}/createGitLogData.sh" "${NEO4J_FULL_IMPORT_DIRECTORY}/gitLog.csv" "${NEO4J_FULL_IMPORT_DIRECTORY}/gitLogCommits.csv")
        importGitLog "git_repository_absolute_directory_name=${full_repository_path}"
    fi
  done
  # Post-import enrichment runs once after all repositories are imported.
  # Running per-repository would create cross-repository co-change artifacts and would be O(n*N) instead of O(N).
  if [ "${existing_data_has_been_deleted}" = true ]; then
    if [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}" = "aggregated" ]; then
      postAggregatedGitLogImport
    else
      postGitLogImport
    fi
  fi
else
  echo "importGit: Skipped git import because of IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}"
fi

# Even if the data had already been imported by a plugin, the post data enrichment still needs to be done.
if [ "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT}" = "plugin" ]; then
  postGitPluginImport
fi