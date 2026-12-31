#!/usr/bin/env bash

# Runs all Visualization reports.
# It only consideres scripts in the "reports" directory (overridable with REPORTS_SCRIPT_DIR) one directory above this one.
# These require node.js.
# Therefore these reports will take longer and require more resources than just plain database queries/procedures.

# Requires reports/*.sh
# Needs to run after reports/TopologySortCsv.sh that provides the property "topologicalSortIndex" to be queried.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exist on errors within piped commands)
set -o errexit -o pipefail

# Overrideable Constants (defaults also defined in sub scripts)
LOG_GROUP_START=${LOG_GROUP_START:-"::group::"} # Prefix to start a log group. Defaults to GitHub Actions log group start command.
LOG_GROUP_END=${LOG_GROUP_END:-"::endgroup::"} # Prefix to end a log group. Defaults to GitHub Actions log group end command.

# Local constants
SCRIPT_NAME=$(basename "${0}")

## Get this "scripts/reports/compilations" directory if not already set.
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution. 
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
REPORT_COMPILATIONS_SCRIPT_DIR=${REPORT_COMPILATIONS_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}
REPORTS_SCRIPT_DIR=${REPORTS_SCRIPT_DIR:-$(dirname -- "${REPORT_COMPILATIONS_SCRIPT_DIR}")}
DOMAINS_DIRECTORY=${DOMAINS_DIRECTORY:-"${REPORTS_SCRIPT_DIR}/../../domains"}

echo "${LOG_GROUP_START}$(date +'%Y-%m-%dT%H:%M:%S') Initialize Visualization Reports";
echo "${SCRIPT_NAME}: REPORT_COMPILATIONS_SCRIPT_DIR=${REPORT_COMPILATIONS_SCRIPT_DIR}"
echo "${SCRIPT_NAME}: REPORTS_SCRIPT_DIR=${REPORTS_SCRIPT_DIR}"
echo "${SCRIPT_NAME}: DOMAINS_DIRECTORY=${DOMAINS_DIRECTORY}"
echo "${SCRIPT_NAME}: ANALYSIS_DOMAIN=${ANALYSIS_DOMAIN:-}"
echo "${SCRIPT_NAME}: ANALYSIS_DOMAINS_TO_SKIP=${ANALYSIS_DOMAINS_TO_SKIP:-}"
echo "${LOG_GROUP_END}";

# Run all visualization scripts (filename ending with Visualization.sh) in the REPORTS_SCRIPT_DIR and DOMAINS_DIRECTORY directories.
# When a specific analysis domain is selected, only run reports for that domain's directory.
# Otherwise, run reports from both the general reports directory and all domains.
if [ -n "${ANALYSIS_DOMAIN}" ]; then
    # Skip if the selected domain is also in the exclusion list
    if [[ ",${ANALYSIS_DOMAINS_TO_SKIP:-}," == *",${ANALYSIS_DOMAIN},"* ]]; then
        echo "${SCRIPT_NAME}: Skipping domain '${ANALYSIS_DOMAIN}' (listed in ANALYSIS_DOMAINS_TO_SKIP)."
        analysisReportScriptDirectories=()
    else
        analysisReportScriptDirectories=( "${DOMAINS_DIRECTORY}/${ANALYSIS_DOMAIN}" )
    fi
else
    analysisReportScriptDirectories=( "${REPORTS_SCRIPT_DIR}" "${DOMAINS_DIRECTORY}" )
fi

for directory in "${analysisReportScriptDirectories[@]}"; do
    if [ ! -d "${directory}" ]; then
        echo "${SCRIPT_NAME}: Error: Directory ${directory} does not exist. Please check your REPORTS_SCRIPT_DIR and DOMAINS_DIRECTORY settings."
        exit 1
    fi

    # Run all visualization scripts for the selected directory using process substitution to avoid piping.
    # Piping (find | while) creates a subshell which breaks variable inheritance.
    while IFS= read -r visualization_script_file; do
        visualization_script_filename=$(basename -- "${visualization_script_file}")
        visualization_script_filename="${visualization_script_filename%.*}" # Remove file extension

        # Skip scripts belonging to an excluded domain
        if [ -n "${ANALYSIS_DOMAINS_TO_SKIP:-}" ]; then
            IFS=',' read -ra domainsToSkip <<< "${ANALYSIS_DOMAINS_TO_SKIP}"
            skipThisScript=false
            for domainToSkip in "${domainsToSkip[@]}"; do
                if [[ "${visualization_script_file}" == *"/${domainToSkip}/"* ]]; then
                    echo "${SCRIPT_NAME}: Skipping ${visualization_script_filename} (domain '${domainToSkip}' is in ANALYSIS_DOMAINS_TO_SKIP)."
                    skipThisScript=true
                    break
                fi
            done
            if ${skipThisScript}; then
                continue
            fi
        fi

        echo "${LOG_GROUP_START}$(date +'%Y-%m-%dT%H:%M:%S') Create Visualization Report ${visualization_script_filename}";
        echo "${SCRIPT_NAME}: $(date +'%Y-%m-%dT%H:%M:%S') Starting ${visualization_script_filename}...";

        source "${visualization_script_file}"

        echo "${SCRIPT_NAME}: $(date +'%Y-%m-%dT%H:%M:%S') Finished ${visualization_script_filename}";
        echo "${LOG_GROUP_END}";
    done < <(find "${directory}" -type f -name "*Visualization.sh" | sort)
done
