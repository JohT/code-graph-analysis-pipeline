#!/usr/bin/env bash

# Coordinates the end-to-end analysis process, encompassing tool installation, graph generation, and report generation.
# - Download and setup Neo4j and JQAssistant
# - Scan and analyze the contents of the artifacts and source directory to create the graph 
# - Trigger all requested reports

# Note: Everything is done in the current (=working) directory and one directory above (shared downloads). 
#       It is recommended to create an empty directory (preferable "temp") and
#       within that another one for the analysis (e.g. "MyCodebaseName-Version")
#       and change into it prior to starting this script.

# Note: The argument "--report" is optional. The default value is "All". 
#       It selects the report compilation, a named group of reports. Besides the default "All" there are e.g. "Csv" and "Markdown".
#       This makes it possible to run only a subset of the reports. For example "Csv" won't need python to be set up and runs therefore much faster.
#       Implemented is this as a script in "scripts/reports/compilations" that starts with the report compilation name followed by "Reports.sh".

# Note: The argument "--profile" is optional. The default value is "Default". 
#       It selects a settings profile that sets all suitable variables for the analysis.
#       This makes it possible to run an analysis with e.g. Neo4j v4 or v5. Further profiles might come in future.
#       Implemented is this as a script in "scripts/profiles" that starts with the settings profile name followed by ".sh".

# Note: The argument "--skip-jqassistant" is optional. It is a switch that is deactivated by default.
#       When activated, jQAssistant download, setup, and scan are skipped entirely.
#       RECOMMENDED for SCIP index analysis (already jQA-free). Combine with CSV git history from the source/ directory.
#       Use only when you have *.scip.json files in indices/ and do not need Java/TypeScript artifact scanning.
#       Also automatically sets IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT="full" (unless explicitly overridden),
#       since the jQAssistant plugin is unavailable when jQAssistant is skipped.

# Note: The argument "--graph-database" is optional. The default value is "Neo4j".
#       Selects the graph database backend. Supported values: "Neo4j" (default), "Relate".
#       When set to "Relate", jQAssistant is skipped (Relate does not support it), Neo4j setup and
#       start/stop are replaced by Relate setup, and IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT is
#       automatically set to "relate-git-to-graph" unless explicitly overridden.
#       Relate requires SCIP index files (*.scip.json in indices/) — analysis fails if none are present.
#       Domains that require Neo4j Graph Data Science (anomaly-detection, archetypes, graph-algorithms,
#       node-embeddings) and the java domain (requires jQAssistant) are automatically excluded.
#       Selecting one of them explicitly with "--domain" fails with an error.
#       Exports the environment variable GRAPH_DATABASE for downstream scripts.

# Note: The argument "--explore" is optional. It is a switch that is deactivated by default.
#       It activates "explore" mode where no reports are executed and Neo4j keeps running (skip stop step).
#       When GRAPH_DATABASE=Relate, the Relate HTTP/Bolt server is started and kept running instead.
#       This makes it easy to just set everything up but then use the running server to explore the data manually.

# Note: The argument "--domain" is optional. The default value is "" (empty = all domains run unchanged).
#       It selects a single analysis domain (a subdirectory of "domains/") to run reports for, following a vertical-slice approach.
#       When set, only that domain's report scripts run; core reports from "scripts/reports/" and other domains are skipped.
#       The domain option can be combined with "--report" e.g. "--domain anomaly-detection --report Csv".
#       Only a single domain can be selected. The domain name must match a subdirectory of the "domains" directory.

# Note: The argument "--exclude-domain" is optional.
#       It accepts a comma-separated list of domain names (subdirectories of "domains/") to skip during report generation.
#       When not set and no --domain is specified, the default skipped domains are: anomaly-detection,node-embeddings,graph-algorithms.
#       When not set and --domain is specified, no domains are skipped by default.
#       Pass an empty string "" to disable all exclusions. Domain names must match subdirectories under "domains/".
#       Results in the exported environment variable ANALYSIS_DOMAINS_TO_SKIP (comma-separated).

# Note: The script and its sub scripts are designed to be as efficient as possible 
#       when it comes to subsequent executions.
#       Existing downloads, installations, scans and processes will be detected.

# Note: The argument "--skip-jqassistant" is optional.
#       When provided, it skips the setupJQAssistant.sh and resetAndScanChanged.sh scripts.
#       Exports the environment variable SKIP_JQASSISTANT=true.

# Requires domains/neo4j-management/setupNeo4j.sh,setupJQAssistant.sh,domains/neo4j-management/startNeo4j.sh,resetAndScanChanged.sh,prepareAnalysis.sh,domains/neo4j-management/stopNeo4j.sh,compilations/*.sh,profiles/*.sh,domains/git-history/import/importGitIfChanged.sh,domains/relate-management/setupRelate.sh,domains/relate-management/startRelate.sh,domains/relate-management/stopRelate.sh

# Fail on any error ("-e" = exit on first error, "-o pipefail" exist on errors within piped commands)
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

# Overrideable variables with directory names
REPORTS_SCRIPTS_DIRECTORY=${REPORTS_SCRIPTS_DIRECTORY:-"reports"} # Working directory containing the generated reports
REPORT_COMPILATIONS_SCRIPTS_DIRECTORY=${REPORT_COMPILATIONS_SCRIPTS_DIRECTORY:-"compilations"} # Repository directory that contains scripts that execute selected report generation scripts
SETTINGS_PROFILE_SCRIPTS_DIRECTORY=${SETTINGS_PROFILE_SCRIPTS_DIRECTORY:-"profiles"} # Repository directory that contains scripts containing settings
ARTIFACTS_DIRECTORY=${ARTIFACTS_DIRECTORY:-"artifacts"} # Working directory containing the artifacts to be analyzed
SOURCE_DIRECTORY=${SOURCE_DIRECTORY:-"source"}
INDICES_DIRECTORY=${INDICES_DIRECTORY:-"indices"} # Working directory containing *.scip.json index files for SCIP-based analysis
TEMPORARY_REPORTS_DIRECTORY=${TEMPORARY_REPORTS_DIRECTORY:-"temp"} # Working directory for temporary report files (e.g., unlimited _all.csv files) that are not persisted after analysis
LOG_GROUP_START=${LOG_GROUP_START:-"::group::"} # Prefix to start a log group. Defaults to GitHub Actions log group start command.
LOG_GROUP_END=${LOG_GROUP_END:-"::endgroup::"} # Prefix to end a log group. Defaults to GitHub Actions log group end command.

# Function to display script usage
usage() {
  local exitCode="${1:-1}"
  echo "Usage: $0 [--report <type>] [--profile <name>] [--domain <name>] [--exclude-domain <list>] [--graph-database <name>] [--explore] [--keep-running] [--help]"
  echo ""
  echo "Options:"
  echo "  --report <type>           Report compilation to run. Default: All"
  echo "                            Available types: All, Csv, Python, Visualization, Markdown, ..."
  echo "                            Implemented as scripts/reports/compilations/<type>Reports.sh"
  echo "  --profile <name>          Settings profile to use. Default: Default"
  echo "                            Available profiles: Default, Neo4jv5, Neo4jv4, ..."
  echo "                            Implemented as scripts/profiles/<name>.sh"
  echo "  --domain <name>           Run only this domain's reports (vertical-slice). Default: all domains"
  echo "                            Must match a subdirectory of the domains/ directory."
  echo "  --exclude-domain <list>   Comma-separated list of domain names to skip. Default (no --domain): anomaly-detection,node-embeddings,graph-algorithms"
  echo "                            Default (with --domain): empty (no exclusions). Pass \"\" to skip nothing."
  echo "                            Exported as ANALYSIS_DOMAINS_TO_SKIP."
  echo "  --graph-database <name>   Graph database to use. Default: Neo4j. Supported: Neo4j, Relate."
  echo "                            Relate: skips jQAssistant and Neo4j, requires *.scip.json in indices/."
  echo "                            Exported as GRAPH_DATABASE for downstream scripts."
  echo "  --skip-jqassistant        (RECOMMENDED for SCIP) Skip jQAssistant download, setup, and scan."
  echo "                            Use for SCIP index analysis (*.scip.json in indices/) without Java/TypeScript artifacts."
  echo "                            Exports SKIP_JQASSISTANT=true for downstream scripts."
  echo "                            Also sets IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=full unless explicitly overridden."
  echo "                            When no --domain is specified, 'java' domain is disabled (requires jQAssistant)."
  echo "                            Override with --domain java to run java analysis anyway."
  echo "  --explore                 Skip report generation and keep Neo4j (or Relate) running for manual exploration."
  echo "  --keep-running            Keep Neo4j (or Relate) running after the analysis completes."
  echo "  --help                    Print this usage information and exit."
  echo ""
  echo "Environment variables (optional, overrideable):"
  echo "  REPORTS_SCRIPTS_DIRECTORY, REPORT_COMPILATIONS_SCRIPTS_DIRECTORY, SETTINGS_PROFILE_SCRIPTS_DIRECTORY"
  echo "  ARTIFACTS_DIRECTORY, SOURCE_DIRECTORY, INDICES_DIRECTORY (default: indices — must contain only *.scip.json files)"
  echo "  TEMPORARY_REPORTS_DIRECTORY (default: temp — working directory for temporary report files, cleaned up after analysis)"
  echo "  LOG_GROUP_START, LOG_GROUP_END"
  echo ""
  echo "Examples:"
  echo "  $0"
  echo "    # Full analysis with all defaults (ANALYSIS_DOMAINS_TO_SKIP=anomaly-detection,node-embeddings,graph-algorithms)"
  echo "  $0 --domain git-history --report Csv --keep-running"
  echo "    # Run only CSV reports for git-history domain, keep Neo4j running"
  echo "  $0 --exclude-domain \"anomaly-detection,node-embeddings\""
  echo "    # Run all domains except anomaly-detection and node-embeddings"
  echo "  $0 --exclude-domain \"scip-index-import\""
  echo "    # Skip SCIP index import even when indices/ contains .scip.json files"
  echo "  $0 --exclude-domain \"\""
  echo "    # Run all domains (override default exclusions)"
  echo "  $0 --skip-jqassistant --report Csv"
  echo "    # SCIP index or git-only analysis without jQAssistant"
  echo "  $0 --graph-database Relate --report Csv"
  echo "    # SCIP index analysis with Relate (requires indices/*.scip.json)"
  echo "  $0 --graph-database Relate --domain cyclic-dependencies --report Csv --keep-running"
  echo "    # Cyclic dependency CSV reports with Relate"
  echo "  $0 --help"
  echo "    # Print this help and exit 0"
  exit "${exitCode}"
}

# Default values
analysisReportCompilation="All"
settingsProfile="Default"
selectedAnalysisDomain=""
graphDatabase="Neo4j"
exploreMode=false
keepRunning=false
skipJQAssistant=false
excludeDomainsExplicitlySet=false
selectedExcludedDomains=""

# Function to check if a parameter value is missing (either empty or another option starting with --)
is_missing_value_parameter() {
  case "${2:-}" in
    ''|--*) return 0 ;; # missing value
    *) return 1 ;; # value is present
  esac
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
  key="$1"
  case $key in
    --report)
      if is_missing_value_parameter "$1" "$2"; then
        echo "analyze: Error: --report requires a value."
        usage
      fi
      analysisReportCompilation="$2"
      shift
      ;;
    --profile)
      if is_missing_value_parameter "$1" "$2"; then
        echo "analyze: Error: --profile requires a value."
        usage
      fi
      settingsProfile="$2"
      shift
      ;;
    --skip-jqassistant)
      skipJQAssistant=true
      ;;
    --graph-database)
      if is_missing_value_parameter "$1" "$2"; then
        echo "analyze: Error: --graph-database requires a value (Neo4j or Relate)."
        usage
      fi
      graphDatabase="$2"
      shift
      ;;
    --explore)
      exploreMode=true
      ;;
    --keep-running)
      keepRunning=true
      ;;
    --domain)
      if is_missing_value_parameter "$1" "$2"; then
        echo "analyze: Error: --domain requires a value."
        usage
      fi
      selectedAnalysisDomain="$2"
      shift
      ;;
    --exclude-domain)
      if [ $# -lt 2 ] || [[ "${2:-}" == --* ]]; then
        echo "analyze: Error: --exclude-domain requires a value (use \"\" for none)."
        usage
      fi
      excludeDomainsExplicitlySet=true
      selectedExcludedDomains="${2}"
      shift
      ;;
    --help)
      usage 0
      ;;
    *)
      echo "analyze: Error: Unknown option: ${key}"
      usage
      ;;
  esac
  shift || true # ignore error when there are no more arguments
done

# Domains that cannot run with Relate: they require Neo4j Graph Data Science (GDS) or jQAssistant.
relateIncompatibleDomains=(java anomaly-detection archetypes graph-algorithms node-embeddings)

# Validate --graph-database value
case "${graphDatabase}" in
  Neo4j|Relate) ;;
  *)
    echo "analyze: Error: --graph-database value '${graphDatabase}' is not supported. Supported values: Neo4j, Relate."
    usage
    ;;
esac

# Assure that the analysis report compilation only consists of letters and numbers
if ! [[ ${analysisReportCompilation} =~ ^[-[:alnum:]]+$ ]]; then
  echo "analyze: Report can only contain letters and numbers."
  exit 1
fi

# Assure that the settings profile only consists of letters and numbers
if ! [[ ${settingsProfile} =~ ^[-[:alnum:]]+$ ]]; then
  echo "analyze: Error: Settings profile can only contain letters and numbers."
  exit 1
fi

# Assure that the selected analysis domain only consists of letters, numbers, and hyphens (if specified).
if [ -n "${selectedAnalysisDomain}" ]; then
  case "${selectedAnalysisDomain}" in
    *[!A-Za-z0-9-]*)
      echo "analyze: Error: Domain '${selectedAnalysisDomain}' can only contain letters, numbers, and hyphens."
      exit 1
      ;;
  esac
fi

# Validate --exclude-domain format: each segment must match ^[A-Za-z0-9-]+$ (empty string is allowed)
if [ -n "${selectedExcludedDomains}" ]; then
  # Detect empty segments from leading/trailing commas or double commas before splitting
  case "${selectedExcludedDomains}" in
    ,*|*,|*,,*)
      echo "analyze: Error: --exclude-domain contains an empty segment (check for leading/trailing commas or double commas)."
      exit 1
      ;;
  esac
  IFS=',' read -ra excludedDomainSegments <<< "${selectedExcludedDomains}"
  for excludedDomainSegment in "${excludedDomainSegments[@]}"; do
    case "${excludedDomainSegment}" in
      *[!A-Za-z0-9-]*)
        echo "analyze: Error: Excluded domain segment '${excludedDomainSegment}' can only contain letters, numbers, and hyphens (no spaces or special characters)."
        exit 1
        ;;
    esac
  done
fi

# Fail fast if INDICES_DIRECTORY exists but contains unsupported files (only *.scip.json and *.sha allowed)
if [ -d "${INDICES_DIRECTORY}" ]; then
    non_scip_json_files=$(find "${INDICES_DIRECTORY}" -maxdepth 1 -type f ! -name '*.scip.json' ! -name '*.sha' 2>/dev/null | sort || true)
    if [ -n "${non_scip_json_files}" ]; then
        echo "analyze: Error: INDICES_DIRECTORY '${INDICES_DIRECTORY}' contains unsupported files (only *.scip.json and *.sha allowed):" >&2
        while IFS= read -r bad_file; do
            echo "analyze:   - ${bad_file}" >&2
        done <<< "${non_scip_json_files}"
        echo "analyze: Convert binary .scip files using: scip print --json index.scip > index.scip.json" >&2
        exit 1
    fi
fi

# Check if there is something to scan and analyze
has_scip_indices=$(find "${INDICES_DIRECTORY}" -maxdepth 1 -name '*.scip.json' -type f 2>/dev/null | head -1 || true)
if [ ! -d "${ARTIFACTS_DIRECTORY}" ] && [ ! -d "${SOURCE_DIRECTORY}" ] && [ -z "${has_scip_indices}" ]; then
    echo "analyze: Nothing to analyze: no ${ARTIFACTS_DIRECTORY}/, no ${SOURCE_DIRECTORY}/, and no *.scip.json in ${INDICES_DIRECTORY}/. Please provide input first."
    exit 1
fi

# Relate requires SCIP indices — it creates the database via admin import, not from Java artifacts
if [ "${graphDatabase}" = "Relate" ] && [ -z "${has_scip_indices}" ]; then
    echo "analyze: Error: --graph-database Relate requires SCIP index files (*.scip.json) in ${INDICES_DIRECTORY}/." >&2
    echo "analyze: Relate does not support Java artifact scanning (jQAssistant). Provide SCIP indices first." >&2
    exit 1
fi

echo "${LOG_GROUP_START}Start Analysis"
echo "analyze: analysisReportCompilation=${analysisReportCompilation}"
echo "analyze: settingsProfile=${settingsProfile}"
echo "analyze: selectedAnalysisDomain=${selectedAnalysisDomain}"
echo "analyze: graphDatabase=${graphDatabase}"
echo "analyze: exploreMode=${exploreMode}"
echo "analyze: keepRunning=${keepRunning}"
echo "analyze: skipJQAssistant=${skipJQAssistant}"

# Print warning if --explore and --keep-running are used together
if ${exploreMode} && ${keepRunning}; then
  echo "analyze: Warning: --explore implies --keep-running. The --keep-running option is redundant."
fi

## Get this "scripts/analysis" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution. 
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
ANALYSIS_SCRIPT_DIR=${ANALYSIS_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}
echo "analyze: ANALYSIS_SCRIPT_DIR=${ANALYSIS_SCRIPT_DIR}"

# Get the "scripts" directory by taking the path of this script and going one directory up.
SCRIPTS_DIR=${SCRIPTS_DIR:-$(dirname -- "${ANALYSIS_SCRIPT_DIR}")} # Repository directory containing the shell scripts
echo "analyze: SCRIPTS_DIR=${SCRIPTS_DIR}"

# Resolve the analysis domains directory. Can be overridden by the environment variable DOMAINS_DIRECTORY.
DOMAINS_DIRECTORY=${DOMAINS_DIRECTORY:-"${SCRIPTS_DIR}/../domains"}
echo "analyze: DOMAINS_DIRECTORY=${DOMAINS_DIRECTORY}"

# When a specific analysis domain is selected, validate that it matches an existing subdirectory of the domains directory.
# ANALYSIS_DOMAIN is empty when no domain is selected, causing all domains to run unchanged.
ANALYSIS_DOMAIN=""
if [ -n "${selectedAnalysisDomain}" ]; then
  if [ ! -d "${DOMAINS_DIRECTORY}/${selectedAnalysisDomain}" ]; then
    availableAnalysisDomains=$(find "${DOMAINS_DIRECTORY}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; 2>/dev/null | sort | tr '\n' ' ')
    echo "analyze: Error: Selected domain '${selectedAnalysisDomain}' does not match any subdirectory in ${DOMAINS_DIRECTORY}."
    echo "analyze: Available domains: ${availableAnalysisDomains}"
    exit 1
  fi
  if [ "${graphDatabase}" = "Relate" ]; then
    for relate_incompatible_domain in "${relateIncompatibleDomains[@]}"; do
      if [ "${selectedAnalysisDomain}" = "${relate_incompatible_domain}" ]; then
        echo "analyze: Error: Domain '${selectedAnalysisDomain}' is not supported with --graph-database Relate (requires Neo4j Graph Data Science or jQAssistant)." >&2
        echo "analyze: Unsupported domains for Relate: ${relateIncompatibleDomains[*]}" >&2
        exit 1
      fi
    done
  fi
  ANALYSIS_DOMAIN="${selectedAnalysisDomain}"
  echo "analyze: ANALYSIS_DOMAIN=${ANALYSIS_DOMAIN}"
fi

# Resolve the effective domain exclusion list.
# Priority:
# 1. --exclude-domain was explicitly set (even if empty) → use as-is
# 2. --domain was set → no default skipping (empty)
# 3. Otherwise → apply default slow/optional domains to skip
if ${excludeDomainsExplicitlySet}; then
  resolvedExcludedDomains="${selectedExcludedDomains}"
elif [ -n "${ANALYSIS_DOMAIN}" ]; then
  resolvedExcludedDomains=""
else
  resolvedExcludedDomains="anomaly-detection,node-embeddings,graph-algorithms"
fi

# When --skip-jqassistant is set without a specific domain, disable java domain by default.
# Rationale: java domain currently has no SCIP-based reports, so it's not useful without jQAssistant.
if ${skipJQAssistant} && [ -z "${ANALYSIS_DOMAIN}" ]; then
  # Guard against duplicate 'java' entry (e.g., when combined with --exclude-domain java)
  if [[ ",${resolvedExcludedDomains}," != *",java,"* ]]; then
    if [ -z "${resolvedExcludedDomains}" ]; then
      resolvedExcludedDomains="java"
    else
      resolvedExcludedDomains="${resolvedExcludedDomains},java"
    fi
    echo "analyze: Automatically disabled 'java' domain (--skip-jqassistant is set and no specific domain is selected)"
  fi
fi

# When GRAPH_DATABASE=Relate, auto-exclude domains that require Neo4j GDS or jQAssistant.
# These domains cannot function with Relate and would error or produce misleading results.
if [ "${graphDatabase}" = "Relate" ] && [ -z "${ANALYSIS_DOMAIN}" ]; then
  for relate_incompatible_domain in "${relateIncompatibleDomains[@]}"; do
    if [[ ",${resolvedExcludedDomains}," != *",${relate_incompatible_domain},"* ]]; then
      if [ -z "${resolvedExcludedDomains}" ]; then
        resolvedExcludedDomains="${relate_incompatible_domain}"
      else
        resolvedExcludedDomains="${resolvedExcludedDomains},${relate_incompatible_domain}"
      fi
    fi
  done
  echo "analyze: Automatically excluded GDS/jQAssistant domains for Relate: ${relateIncompatibleDomains[*]}"
fi

# Validate excluded domain names (explicit --exclude-domain only). Fail-fast like --domain does.
if ${excludeDomainsExplicitlySet} && [ -n "${resolvedExcludedDomains}" ]; then
  IFS=',' read -ra excludedDomainNamesToCheck <<< "${resolvedExcludedDomains}"
  for excludedDomainNameToCheck in "${excludedDomainNamesToCheck[@]}"; do
    if [ ! -d "${DOMAINS_DIRECTORY}/${excludedDomainNameToCheck}" ]; then
      availableAnalysisDomains=$(find "${DOMAINS_DIRECTORY}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; 2>/dev/null | sort | tr '\n' ' ')
      echo "analyze: Error: Excluded domain '${excludedDomainNameToCheck}' does not match any subdirectory in ${DOMAINS_DIRECTORY}."
      echo "analyze: Available domains: ${availableAnalysisDomains}"
      exit 1
    fi
  done
fi

# Warn if --domain and --exclude-domain both reference the same domain (exclude wins)
if [ -n "${ANALYSIS_DOMAIN}" ] && [ -n "${resolvedExcludedDomains}" ]; then
  if [[ ",${resolvedExcludedDomains}," == *",${ANALYSIS_DOMAIN},"* ]]; then
    echo "analyze: Warning: Selected domain '${ANALYSIS_DOMAIN}' is also in the exclude list. The domain will be skipped."
  fi
fi

# Export GRAPH_DATABASE and resolved exclusion list so compilation scripts can filter domains
export GRAPH_DATABASE="${graphDatabase}"
export ANALYSIS_DOMAINS_TO_SKIP="${resolvedExcludedDomains}"
export ANALYSIS_DOMAIN
export INDICES_DIRECTORY
export TEMPORARY_REPORTS_DIRECTORY
echo "analyze: GRAPH_DATABASE=${GRAPH_DATABASE}"
echo "analyze: ANALYSIS_DOMAINS_TO_SKIP=${ANALYSIS_DOMAINS_TO_SKIP}"
echo "analyze: INDICES_DIRECTORY=${INDICES_DIRECTORY}"
echo "analyze: TEMPORARY_REPORTS_DIRECTORY=${TEMPORARY_REPORTS_DIRECTORY}"

# Assure that there is a report compilation script for the given report argument.
REPORT_COMPILATION_SCRIPT="${SCRIPTS_DIR}/${REPORTS_SCRIPTS_DIRECTORY}/${REPORT_COMPILATIONS_SCRIPTS_DIRECTORY}/${analysisReportCompilation}Reports.sh"
if [ ! -f "${REPORT_COMPILATION_SCRIPT}" ] ; then
  echo "analyze: Error: No ${analysisReportCompilation}Reports.sh script in the directory ${SCRIPTS_DIR}/${REPORTS_SCRIPTS_DIRECTORY}/${REPORT_COMPILATIONS_SCRIPTS_DIRECTORY} for report name ${analysisReportCompilation}."
  exit 1
fi

# Assure that there is a script file for the given settings profile name.
SETTINGS_PROFILE_SCRIPT="${SCRIPTS_DIR}/${SETTINGS_PROFILE_SCRIPTS_DIRECTORY}/${settingsProfile}.sh"
if [ ! -f "${SETTINGS_PROFILE_SCRIPT}" ] ; then
  echo "analyze: Error: No ${settingsProfile}.sh script in the directory ${SCRIPTS_DIR}/${SETTINGS_PROFILE_SCRIPTS_DIRECTORY} for settings profile ${settingsProfile}."
  exit 1
fi

# Execute the settings profile script that sets all the necessary settings variables (overrideable by environment variables).
echo "analyze: Using analysis settings profile script ${SETTINGS_PROFILE_SCRIPT}"
source "${SETTINGS_PROFILE_SCRIPT}"
echo "${LOG_GROUP_END}"

# Export skip flag for downstream scripts
export SKIP_JQASSISTANT="${skipJQAssistant}"
echo "analyze: SKIP_JQASSISTANT=${SKIP_JQASSISTANT}"

# When GRAPH_DATABASE=Relate, force jQAssistant skip (Relate does not support jQAssistant).
if [ "${GRAPH_DATABASE}" = "Relate" ] && ! ${skipJQAssistant}; then
  skipJQAssistant=true
  export SKIP_JQASSISTANT=true
  echo "analyze: Warning: jQAssistant is not supported with Relate. Skipping jQAssistant setup and scan."
fi

# When --skip-jqassistant is set, default git import method to "full" (not "plugin").
# The "plugin" method requires jQAssistant, which is unavailable when jQAssistant is skipped.
# This is only applied if IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT is not already explicitly set in the environment.
if ${skipJQAssistant} && [ "${GRAPH_DATABASE}" != "Relate" ]; then
  if [ -z "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-}" ]; then
    export IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT="full"
    echo "analyze: IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=full (automatically set because --skip-jqassistant is used)"
  fi
fi

# When GRAPH_DATABASE=Relate, default git import method to relate-git-to-graph.
if [ "${GRAPH_DATABASE}" = "Relate" ]; then
  if [ -z "${IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT:-}" ]; then
    export IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT="relate-git-to-graph"
    echo "analyze: IMPORT_GIT_LOG_DATA_IF_SOURCE_IS_PRESENT=relate-git-to-graph (automatically set for Relate)"
  fi
fi

# Setup Tools
echo "${LOG_GROUP_START}Setup Tools"
if [ "${GRAPH_DATABASE}" = "Relate" ]; then
  source "${DOMAINS_DIRECTORY}/relate-management/setupRelate.sh"
  # Derive RELATE_DATABASE so it's available on subsequent runs when SCIP import is
  # skipped (unchanged indices). Uses the same path as importScipIndexToRelate.sh.
  DATA_DIRECTORY="${DATA_DIRECTORY:-$(pwd -P)/data}"
  export RELATE_DATABASE="${RELATE_DATABASE:-${DATA_DIRECTORY}/relate-scip.db}"
  echo "analyze: RELATE_DATABASE=${RELATE_DATABASE}"
  echo "analyze: Skipping Neo4j setup (GRAPH_DATABASE=Relate)."
  # The imports below write through the Relate CLI, which needs exclusive access to the database.
  # Stop a server that is still running from a previous run (--keep-running, --explore or a failed analysis).
  source "${DOMAINS_DIRECTORY}/relate-management/stopRelate.sh"
else
  source "${DOMAINS_DIRECTORY}/neo4j-management/setupNeo4j.sh"
fi
if ! ${skipJQAssistant}; then
  source "${SCRIPTS_DIR}/setupJQAssistant.sh"
else
  echo "analyze: Skipping jQAssistant setup (--skip-jqassistant is set)."
fi

# Pre-start bulk SCIP import (fast path when DB is empty and neo4j-admin is available).
# Only for Neo4j — Relate's admin import runs in the SCIP import step (after setup).
# Only attempt when --skip-jqassistant is set, since resetAndScanChanged.sh would invalidate the import
# by deleting the SCIP change detection hash. Also requires SCIP index files and domain not skipped.
scip_index_file_prestart=$(find "${INDICES_DIRECTORY}" -maxdepth 1 -name '*.scip.json' -type f 2>/dev/null | head -1 || true)
if [ -n "${scip_index_file_prestart}" ] && [[ ",${ANALYSIS_DOMAINS_TO_SKIP}," != *",scip-index-import,"* ]] && ${skipJQAssistant} && [ "${GRAPH_DATABASE}" != "Relate" ]; then
    source "${DOMAINS_DIRECTORY}/scip-index-import/importScipIndexDataWithAdminImport.sh"
fi

if [ "${GRAPH_DATABASE}" = "Relate" ]; then
  echo "analyze: Skipping Neo4j start (GRAPH_DATABASE=Relate). Relate is started after the data import."
else
  source "${DOMAINS_DIRECTORY}/neo4j-management/startNeo4j.sh"
fi
echo "${LOG_GROUP_END}"

# Scan and analyze artifacts when they were changed
echo "${LOG_GROUP_START}Scan and Analyze Changed Artifacts"
if ! ${skipJQAssistant}; then
  source "${SCRIPTS_DIR}/resetAndScanChanged.sh"
else
  echo "analyze: Skipping jQAssistant scan (--skip-jqassistant is set)."
fi
echo "${LOG_GROUP_END}"

# Import SCIP index data when indices/ contains *.scip.json files and the domain is not excluded.
# Note: scip-index-import is a cross-cutting concern that runs automatically when SCIP files exist,
# unless explicitly excluded via ANALYSIS_DOMAINS_TO_SKIP. It is independent of --domain selection.
scip_index_file=$(find "${INDICES_DIRECTORY}" -maxdepth 1 -name '*.scip.json' -type f 2>/dev/null | head -1 || true)
if [ -n "${scip_index_file}" ]; then
    if [[ ",${ANALYSIS_DOMAINS_TO_SKIP}," == *",scip-index-import,"* ]]; then
        echo "analyze: Skipping scip-index-import (excluded via ANALYSIS_DOMAINS_TO_SKIP)."
    else
        echo "${LOG_GROUP_START}Import SCIP Index Data"
        source "${DOMAINS_DIRECTORY}/scip-index-import/importScipIndexData.sh"
        echo "${LOG_GROUP_END}"
    fi
fi

# Import git history data when source/ exists.
# Note: git-history import is a cross-cutting concern that runs automatically when source/ exists,
# unless explicitly excluded via ANALYSIS_DOMAINS_TO_SKIP. It is independent of --domain selection.
if [ -d "${SOURCE_DIRECTORY}" ]; then
    if [[ ",${ANALYSIS_DOMAINS_TO_SKIP}," == *",git-history,"* ]]; then
        echo "analyze: Skipping git history import (excluded via ANALYSIS_DOMAINS_TO_SKIP)."
    else
        echo "${LOG_GROUP_START}Import Git History"
        source "${DOMAINS_DIRECTORY}/git-history/import/importGitIfChanged.sh"
        echo "${LOG_GROUP_END}"
    fi
fi

# Start the Relate server after all imports. Analysis and reports query it via HTTP and Bolt.
if [ "${GRAPH_DATABASE}" = "Relate" ]; then
  echo "${LOG_GROUP_START}Start Relate"
  source "${DOMAINS_DIRECTORY}/relate-management/startRelate.sh"
  echo "${LOG_GROUP_END}"
fi

# Prepare and validate graph database before analyzing and creating reports 
echo "${LOG_GROUP_START}Prepare Analysis"
source "${SCRIPTS_DIR}/prepareAnalysis.sh"
echo "${LOG_GROUP_END}"

if ${exploreMode}; then
  echo "analyze: Explore mode activated. Report generation will be skipped. ${GRAPH_DATABASE} keeps running."
  exit 0
fi

#########################
# Create Reports
#########################
source "${REPORT_COMPILATION_SCRIPT}"

# Cleanup temporary report files
echo "${LOG_GROUP_START}Cleanup Temporary Reports"
if [ -d "${TEMPORARY_REPORTS_DIRECTORY}" ]; then
    echo "analyze: Removing temporary reports directory: ${TEMPORARY_REPORTS_DIRECTORY}"
    rm -rf "${TEMPORARY_REPORTS_DIRECTORY}"
else
    echo "analyze: Temporary reports directory not found (no temporary files were created)."
fi
echo "${LOG_GROUP_END}"

# Stop graph database at the end (unless --keep-running is set)
echo "${LOG_GROUP_START}Finishing Analysis"
if ${keepRunning}; then
  if [ "${GRAPH_DATABASE}" = "Relate" ]; then
    echo "analyze: Relate will keep running (--keep-running is set)."
  else
    echo "analyze: Neo4j will keep running (--keep-running is set)."
  fi
else
  if [ "${GRAPH_DATABASE}" = "Relate" ]; then
    source "${DOMAINS_DIRECTORY}/relate-management/stopRelate.sh"
  else
    source "${DOMAINS_DIRECTORY}/neo4j-management/stopNeo4j.sh"
  fi
fi
echo "${LOG_GROUP_END}"