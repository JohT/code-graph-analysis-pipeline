#!/usr/bin/env bash

# Enriches raw SCIP data in a Relate database with derived structural relationships and properties.
# Creates File, Module, and Artifact nodes and establishes CONTAINS/DEPENDS_ON relationships.
# Applies kind-specific labels and enriches nodes with metadata (project names, test markers, dependency counts).
# Requires a Relate database with raw SCIP CSV data already imported.
# Uses Relate CLI to execute queries since the HTTP API is incompatible with Neo4j's format.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

## Get this "domains/relate-scip-import" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution.
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
RELATE_SCIP_IMPORT_SCRIPT_DIR=${RELATE_SCIP_IMPORT_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}

# Get the "domains/relate-management" directory
RELATE_MANAGEMENT_SCRIPT_DIR=${RELATE_MANAGEMENT_SCRIPT_DIR:-"${RELATE_SCIP_IMPORT_SCRIPT_DIR}/../relate-management"}

# Reference directory for enrichment queries from scip-index-import domain
SCIP_INDEX_QUERIES_DIR=${SCIP_INDEX_QUERIES_DIR:-"${RELATE_SCIP_IMPORT_SCRIPT_DIR}/../scip-index-import/queries"}

# Relate-specific enrichment queries (cross-file variants)
RELATE_ENRICHMENT_QUERIES_DIR=${RELATE_ENRICHMENT_QUERIES_DIR:-"${RELATE_SCIP_IMPORT_SCRIPT_DIR}/queries/enrichment"}

# Relate database directory (defaults to data/relate-scip.db in analysis workspace)
DATA_DIRECTORY=${DATA_DIRECTORY:-"./data"}
RELATE_DATABASE_PATH="${DATA_DIRECTORY}/relate-scip.db"

# Relate tools directory
RELATE_TOOLS_DIR=${RELATE_TOOLS_DIR:-"./tools"}
RELATE_VERSION=${RELATE_VERSION:-"1.6.0"}
RELATE_BIN="${RELATE_TOOLS_DIR}/relate-${RELATE_VERSION}/relate"

# Logging helper
log_step() {
    local step_number="${1}"
    local step_description="${2}"
    local timestamp=$(date +'%Y-%m-%dT%H:%M:%S%z')
    echo "enrichScipDataInRelate: Step ${step_number} — ${step_description} (${timestamp})"
}

log_query_result() {
    local query_name="${1}"
    local result="${2}"
    echo "enrichScipDataInRelate: ${query_name}: ${result}"
}

# Validation: Check if Relate binary exists
if [ ! -f "${RELATE_BIN}" ]; then
    echo "enrichScipDataInRelate: ERROR: Relate binary not found at ${RELATE_BIN}" >&2
    echo "enrichScipDataInRelate: Hint: Install Relate first using domains/relate-management/setupRelate.sh" >&2
    exit 1
fi

# Validation: Check if database directory exists
if [ ! -d "${RELATE_DATABASE_PATH}" ]; then
    echo "enrichScipDataInRelate: ERROR: Relate database not found at ${RELATE_DATABASE_PATH}" >&2
    echo "enrichScipDataInRelate: Hint: Import SCIP CSV files first using domains/relate-scip-import/importScipIndexToRelate.sh" >&2
    exit 1
fi

# Helper: Execute a Cypher query file against the Relate database
# Returns the query result as printed by Relate CLI
execute_relate_query_file() {
    local query_file="${1}"
    local query_name=$(basename -- "${query_file}" .cypher)
    
    if [ ! -f "${query_file}" ]; then
        echo "enrichScipDataInRelate: ERROR: Query file not found: ${query_file}" >&2
        return 1
    fi
    
    # Read query file content
    local query_content=$(<"${query_file}")
    
    # Execute query and capture result
    local result
    result=$("${RELATE_BIN}" query --database "${RELATE_DATABASE_PATH}" "${query_content}" 2>&1 | tail -1)
    
    log_query_result "${query_name}" "${result}"
}

# Step 1: Apply kind-specific labels (before structural link creation)
log_step "1" "Applying kind-specific labels to symbols..."
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Add_SCIP_Cross_File_Symbol_Type_Label.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Add_SCIP_Cross_File_Internal_Type_Label.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Add_SCIP_Cross_File_Internal_Executable_Label.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Add_SCIP_Cross_File_External_Type_Label.cypher"

# Step 2: Create structural nodes (File, Module, Artifact)
log_step "2" "Creating structural nodes (File, Module, Artifact)..."
execute_relate_query_file "${RELATE_ENRICHMENT_QUERIES_DIR}/Create_SCIP_File_Nodes.cypher"
execute_relate_query_file "${RELATE_ENRICHMENT_QUERIES_DIR}/Create_SCIP_Module_Nodes.cypher"
execute_relate_query_file "${RELATE_ENRICHMENT_QUERIES_DIR}/Create_SCIP_Artifact_Nodes.cypher"

# Step 3: Create structural relationships (CONTAINS, SOURCE_FILE)
log_step "3" "Creating structural relationships..."
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Symbol_SOURCE_FILE_SCIP_File.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Module_CONTAINS_SCIP_InternalSymbol.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Module_CONTAINS_SCIP_File.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Artifact_CONTAINS_SCIP_Module.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Artifact_CONTAINS_SCIP_ExternalType.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Artifact_CONTAINS_SCIP_InternalSymbol.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Project_CONTAINS_SCIP_Artifact.cypher"

# Step 4: Create dependency relationships (DEPENDS_ON)
log_step "4" "Creating dependency relationships..."
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_File_DEPENDS_ON_SCIP_File.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Module_DEPENDS_ON_SCIP_Module.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Artifact_DEPENDS_ON_SCIP_Artifact.cypher"

# Step 5: Enrich nodes with computed properties (test markers, project names, dependency counts)
log_step "5" "Enriching nodes with computed properties..."
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Module_Is_Test_And_Marker_Integer.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Artifact_Is_Test_And_Marker_Integer.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_File_Is_Test_And_Marker_Integer.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Artifact_Is_External.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Artifact_Project_Name.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Module_Project_Name.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_File_Project_Name.cypher"

# Step 6: Enrich edges with dependency statistics
log_step "6" "Computing dependency statistics..."
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Incoming_SCIP_Module_Dependencies.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Outgoing_SCIP_Module_Dependencies.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Incoming_SCIP_Artifact_Dependencies.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Outgoing_SCIP_Artifact_Dependencies.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Incoming_SCIP_File_Dependencies.cypher"
execute_relate_query_file "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Outgoing_SCIP_File_Dependencies.cypher"

echo ""
echo "enrichScipDataInRelate: $(date +'%Y-%m-%dT%H:%M:%S%z') SCIP enrichment complete."
echo "enrichScipDataInRelate: Relate database ready for analysis at ${RELATE_DATABASE_PATH}"
