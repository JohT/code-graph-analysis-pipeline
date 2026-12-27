#!/usr/bin/env bash

# Pre-start bulk SCIP import via "neo4j-admin database import full" before Neo4j starts.
# Sourced from analyze.sh before startNeo4j.sh when SCIP index files exist.
# On success, exports SCIP_ADMIN_IMPORT_DONE=true so importScipIndexData.sh skips LOAD CSV.
# Falls back silently to LOAD CSV on any failure or when conditions are not met:
#   - SCIP indices unchanged since last import
#   - Neo4j v4 (not supported)
#   - neo4j-admin binary absent or not executable
#   - CSV conversion or admin import command fails
# Exception: Fails fast (non-zero exit, no fallback) if Neo4j cannot be stopped. Importing into a running
# database produces silently incorrect results, so this is a hard requirement. User must stop Neo4j manually
# and retry. If fallback occurs from other conditions, Neo4j is started by analyze.sh's startNeo4j.sh step,
# and LOAD CSV runs post-start.
# Requires convertScipIndexToCsvForNeo4jAdminImport.sh, detectChangedFiles.sh, operatingSystemFunctions.sh.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

## Get this "domains/scip-index-import" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution.
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
SCIP_ADMIN_IMPORT_SCRIPT_DIR=${SCIP_ADMIN_IMPORT_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}

# Get the "scripts" directory by navigating two levels up from this domain directory.
SCRIPTS_DIR=${SCRIPTS_DIR:-"${SCIP_ADMIN_IMPORT_SCRIPT_DIR}/../../scripts"}

# Variable defaults — settings profile is already sourced at this point in analyze.sh;
# these defaults handle edge cases and direct invocation.
NEO4J_EDITION=${NEO4J_EDITION:-"community"}
NEO4J_VERSION=${NEO4J_VERSION:-"2026.07.0"}
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"}
DATA_DIRECTORY=${DATA_DIRECTORY:-"$( pwd -P )/data"}
RUNTIME_DIRECTORY=${RUNTIME_DIRECTORY:-"$( pwd -P )/runtime"}
IMPORT_DIRECTORY=${IMPORT_DIRECTORY:-"$( pwd -P )/import"}
INDICES_DIRECTORY=${INDICES_DIRECTORY:-"$( pwd -P )/indices"}

NEO4J_INSTALLATION_NAME="neo4j-${NEO4J_EDITION}-${NEO4J_VERSION}"
NEO4J_INSTALLATION_DIRECTORY="${TOOLS_DIRECTORY}/${NEO4J_INSTALLATION_NAME}"

# Hash file for change detection — same path as used by importScipIndexData.sh
SCIP_INDEX_CHANGE_DETECTION_HASH_FILE="${INDICES_DIRECTORY}/scipIndexChangeDetection.sha"

# Controls which SCIP extraction strategy to use — must match importScipIndexData.sh.
# cross-file: uses occurrence-based cross-file admin CSV format (default, recommended).
# kind-level: legacy mode; uses kind-level admin CSV format.
SCIP_IMPORT_MODE=${SCIP_IMPORT_MODE:-"cross-file"}

# Warn if kind-level mode is used (deprecated in v6, to be removed in v7)
if [ "${SCIP_IMPORT_MODE}" = "kind-level" ]; then
    echo -e "\033[0;33mimportScipIndexDataWithAdminImport: Deprecation Warning: SCIP_IMPORT_MODE=kind-level is deprecated as of v6 and will be removed in v7. Switch to SCIP_IMPORT_MODE=cross-file (the new default) for more complete and accurate symbol analysis. See SCIP.md for details.\033[0m" >&2
fi

# Source operatingSystemFunctions.sh for ifWindows(); compute scriptExtension after sourcing
# shellcheck disable=SC1091
source "${SCRIPTS_DIR}/operatingSystemFunctions.sh"
scriptExtension=$(ifWindows ".bat" "")

# Extract major version number for v4 guard and version-specific flags
NEO4J_MAJOR_VERSION_NUMBER=$(echo "${NEO4J_VERSION}" | cut -d'.' -f1)

# ---------------------------------------------------------------------------
# Attempt the admin import. Any guard failure returns 0 (LOAD CSV fallback).
# Called with "try_admin_import || true" to suppress any unhandled error.
# ---------------------------------------------------------------------------

function try_admin_import() {
    # Guard 1: skip if SCIP indices haven't changed since last successful import
    # Uses same source-in-subshell + stdout-capture pattern as importScipIndexData.sh
    local change_detection_output
    # shellcheck disable=SC1091
    change_detection_output=$( source "${SCRIPTS_DIR}/detectChangedFiles.sh" --readonly --hashfile "${SCIP_INDEX_CHANGE_DETECTION_HASH_FILE}" --paths "${INDICES_DIRECTORY}" )
    if [ "${change_detection_output}" == "0" ]; then
        echo "importScipIndexDataWithAdminImport: SCIP indices unchanged. Skipping admin import."
        return 0
    fi

    # Guard 2: neo4j-admin database import full requires Neo4j v5 or higher
    if [[ "${NEO4J_MAJOR_VERSION_NUMBER}" -lt 5 ]]; then
        echo "importScipIndexDataWithAdminImport: Neo4j v4 not supported by admin import. Falling back to LOAD CSV."
        return 0
    fi

    # Guard 3: neo4j-admin binary must be present and executable
    local neo4j_admin_bin="${NEO4J_INSTALLATION_DIRECTORY}/bin/neo4j-admin${scriptExtension}"
    if [ ! -x "${neo4j_admin_bin}" ]; then
        echo "importScipIndexDataWithAdminImport: neo4j-admin not found or not executable at '${neo4j_admin_bin}'. Falling back to LOAD CSV."
        return 0
    fi

    # Guard 4: Stop Neo4j if it's running (admin import requires stopped database)
    # Source the stop script which handles graceful shutdown
    local neo4j_stop_script="${SCIP_ADMIN_IMPORT_SCRIPT_DIR}/../../neo4j-management/stopNeo4j.sh"
    if [ -f "${neo4j_stop_script}" ]; then
        echo "importScipIndexDataWithAdminImport: Checking if Neo4j is running..."
        # Fail fast: importing into the database of a still running Neo4j instance leads to silently wrong results.
        if ! NEO4J_EDITION="${NEO4J_EDITION}" NEO4J_VERSION="${NEO4J_VERSION}" TOOLS_DIRECTORY="${TOOLS_DIRECTORY}" bash "${neo4j_stop_script}" >&2; then
            echo "importScipIndexDataWithAdminImport: Error: Could not stop Neo4j. Admin import requires a stopped database. Stop Neo4j manually and retry." >&2
            return 1
        fi
    fi

    # Note: neo4j-admin database import full will fail if the database already exists,
    # but this is acceptable — the failure triggers fallback to LOAD CSV. The LOAD CSV path
    # will clean existing data via Cypher (Cleanup_All_SCIP_Nodes.cypher) before re-importing.
    # We do not pre-delete database files here as that would manipulate Neo4j's internal state.

    # Ensure miller is installed (required for CSV processing with quoted fields)
    echo "importScipIndexDataWithAdminImport: $(date +'%Y-%m-%dT%H:%M:%S%z') Ensuring miller is installed..."
    if ! TOOLS_DIR="${TOOLS_DIRECTORY}" bash "${SCIP_ADMIN_IMPORT_SCRIPT_DIR}/installMiller.sh"; then
        echo "importScipIndexDataWithAdminImport: Failed to install miller. Falling back to LOAD CSV." >&2
        return 0
    fi

    # Convert SCIP index files to neo4j-admin import CSVs
    echo "importScipIndexDataWithAdminImport: $(date +'%Y-%m-%dT%H:%M:%S%z') Converting SCIP index files to admin import CSV..."
    if [ "${SCIP_IMPORT_MODE}" = "cross-file" ]; then
        if ! ( INDICES_DIRECTORY="${INDICES_DIRECTORY}" IMPORT_DIRECTORY="${IMPORT_DIRECTORY}" bash "${SCIP_ADMIN_IMPORT_SCRIPT_DIR}/convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh" ); then
            echo "importScipIndexDataWithAdminImport: CSV conversion failed. Falling back to LOAD CSV." >&2
            return 0
        fi
    else
        if ! ( INDICES_DIRECTORY="${INDICES_DIRECTORY}" IMPORT_DIRECTORY="${IMPORT_DIRECTORY}" bash "${SCIP_ADMIN_IMPORT_SCRIPT_DIR}/convertScipIndexToCsvForNeo4jAdminImport.sh" ); then
            echo "importScipIndexDataWithAdminImport: CSV conversion failed. Falling back to LOAD CSV." >&2
            return 0
        fi
    fi

    # Resolve IMPORT_DIRECTORY to absolute path (neo4j-admin requires absolute file paths)
    local absolute_import_dir
    absolute_import_dir=$( CDPATH=. cd -- "${IMPORT_DIRECTORY}" && pwd -P )

    # Ensure logs directory exists before neo4j-admin writes its report
    mkdir -p "${RUNTIME_DIRECTORY}/logs"

    # Build neo4j-admin command with absolute file paths using array.
    # Arrays preserve argument boundaries and prevent word splitting issues.
    local -a neo4j_admin_cmd_args
    if [ "${SCIP_IMPORT_MODE}" = "cross-file" ]; then
        neo4j_admin_cmd_args=(
            "database"
            "import"
            "full"
            "--nodes=${absolute_import_dir}/scip_symbol_nodes_admin.csv"
            "--nodes=${absolute_import_dir}/scip_external_symbol_nodes_admin.csv"
            "--nodes=${absolute_import_dir}/scip_projects_admin.csv"
            "--relationships=${absolute_import_dir}/scip_symbol_edges_admin.csv"
            "--relationships=${absolute_import_dir}/scip_symbol_project_links_admin.csv"
            "--report-file=${RUNTIME_DIRECTORY}/logs/scip_admin_import.report"
            "neo4j"
        )
    else
        neo4j_admin_cmd_args=(
            "database"
            "import"
            "full"
            "--nodes=${absolute_import_dir}/scip_type_nodes_admin.csv"
            "--nodes=${absolute_import_dir}/scip_projects_admin.csv"
            "--nodes=${absolute_import_dir}/scip_function_nodes_admin.csv"
            "--relationships=${absolute_import_dir}/scip_type_edges_admin.csv"
            "--relationships=${absolute_import_dir}/scip_type_project_links_admin.csv"
            "--relationships=${absolute_import_dir}/scip_function_edges_admin.csv"
            "--report-file=${RUNTIME_DIRECTORY}/logs/scip_admin_import.report"
            "neo4j"
        )
    fi

    # Run neo4j-admin database import full
    # TODO: Challenge neo4j admin done here instead of in neo4j-management scripts
    echo "importScipIndexDataWithAdminImport: $(date +'%Y-%m-%dT%H:%M:%S%z') Running neo4j-admin database import full..."
    if ! NEO4J_HOME="${NEO4J_INSTALLATION_DIRECTORY}" "${neo4j_admin_bin}" "${neo4j_admin_cmd_args[@]}"; then
        echo "importScipIndexDataWithAdminImport: neo4j-admin import failed. Falling back to LOAD CSV." >&2
        return 0
    fi

    echo "importScipIndexDataWithAdminImport: $(date +'%Y-%m-%dT%H:%M:%S%z') Admin import completed. Initializing Neo4j password..."
    
    # Set Neo4j initial password and clear expiration flag after admin import creates the database
    # TODO: Challenge coupling to neo4j-management scripts: consider decoupling password setup from this import script
    local neo4j_setup_password_script="${SCIP_ADMIN_IMPORT_SCRIPT_DIR}/../../domains/neo4j-management/setupNeo4jInitialPassword.sh"
    if ! NEO4J_EDITION="${NEO4J_EDITION}" NEO4J_VERSION="${NEO4J_VERSION}" TOOLS_DIRECTORY="${TOOLS_DIRECTORY}" NEO4J_HTTP_PORT="${NEO4J_HTTP_PORT:-"7474"}" CLEAR_PASSWORD_EXPIRATION=1 bash "${neo4j_setup_password_script}"; then
        echo "importScipIndexDataWithAdminImport: Failed to initialize Neo4j password. Falling back to LOAD CSV." >&2
        return 0
    fi
    
    echo "importScipIndexDataWithAdminImport: $(date +'%Y-%m-%dT%H:%M:%S%z') Neo4j password initialized. Constraints and enrichment will run post-start."
    
    # Signal to importScipIndexData.sh that admin import succeeded and CSV loading should be skipped
    export SCIP_ADMIN_IMPORT_DONE=true
    return 0
}

# Wrap in || true: any unhandled failure falls back to LOAD CSV rather than aborting analyze.sh
try_admin_import || true
