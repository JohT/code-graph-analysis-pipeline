#!/usr/bin/env bash

# Enriches raw SCIP data in a Relate database with derived structural relationships and properties.
# Creates File, Module, and Artifact nodes and establishes CONTAINS/DEPENDS_ON relationships.
# Applies kind-specific labels and enriches nodes with metadata (project names, test markers, dependency counts).
# Requires a Relate database with raw SCIP CSV data already imported.
# Requires RELATE_BIN and RELATE_DATABASE environment variables to be set.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

# Get this "domains/relate-scip-import" directory if not already set
RELATE_SCIP_IMPORT_SCRIPT_DIR=${RELATE_SCIP_IMPORT_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}

# Get the "domains/relate-management" directory
RELATE_MANAGEMENT_SCRIPT_DIR=${RELATE_MANAGEMENT_SCRIPT_DIR:-"${RELATE_SCIP_IMPORT_SCRIPT_DIR}/../relate-management"}

# Source the multi-database query execution layer
source "${RELATE_MANAGEMENT_SCRIPT_DIR}/executeQueryFunctions.sh"

# Reference directory for enrichment queries from scip-index-import domain
SCIP_INDEX_QUERIES_DIR=${SCIP_INDEX_QUERIES_DIR:-"${RELATE_SCIP_IMPORT_SCRIPT_DIR}/../scip-index-import/queries"}

# Relate-specific enrichment queries (cross-file variants)
RELATE_ENRICHMENT_QUERIES_DIR=${RELATE_ENRICHMENT_QUERIES_DIR:-"${RELATE_SCIP_IMPORT_SCRIPT_DIR}/queries/enrichment"}

# Set graph database to Relate (required by executeQueryFunctions.sh)
export GRAPH_DATABASE=Relate

# RELATE_BIN and RELATE_DATABASE must be set by the caller or environment
# They are validated by executeQueryFunctions.sh

# Logging helper
log_step() {
    local step_number="${1}"
    local step_description="${2}"
    local timestamp=$(date +'%Y-%m-%dT%H:%M:%S%z')
    echo "enrichScipDataInRelate: Step ${step_number} — ${step_description} (${timestamp})"
}

# Validation: Check if RELATE_BIN is set and executable
if [ -z "${RELATE_BIN}" ] || [ ! -x "${RELATE_BIN}" ]; then
    echo "enrichScipDataInRelate: ERROR: RELATE_BIN is not set or not executable" >&2
    echo "enrichScipDataInRelate: Hint: Set RELATE_BIN environment variable or run setupRelate.sh" >&2
    exit 1
fi

# Validation: Check if RELATE_DATABASE is set
if [ -z "${RELATE_DATABASE}" ] || [ ! -d "${RELATE_DATABASE}" ]; then
    echo "enrichScipDataInRelate: ERROR: RELATE_DATABASE is not set or does not exist" >&2
    echo "enrichScipDataInRelate: Hint: Set RELATE_DATABASE environment variable or run importScipIndexToRelate.sh first" >&2
    exit 1
fi

# Step 0: Add base semantic code index label to imported symbol nodes
log_step "0" "Adding semantic code index labels to imported nodes..."
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Add_SCIP_Internal_Symbol_Label.cypher"
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Add_SCIP_Label_To_External_And_Project_Nodes.cypher"

# Step 1: Apply kind-specific labels (before structural link creation)
log_step "1" "Applying kind-specific labels to symbols..."
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Add_SCIP_Cross_File_Symbol_Type_Label.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Add_SCIP_Cross_File_Internal_Type_Label.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Add_SCIP_Cross_File_Internal_Executable_Label.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Add_SCIP_Cross_File_External_Type_Label.cypher"

# Step 2: Create structural nodes (File, Module, Artifact)
log_step "2" "Creating structural nodes (File, Module, Artifact)..."
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Create_SCIP_File_Nodes.cypher"
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Create_SCIP_Module_Nodes.cypher"
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Create_SCIP_Artifact_Nodes.cypher"

# Step 3: Create structural relationships (CONTAINS, SOURCE_FILE)
log_step "3" "Creating structural relationships..."
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Symbol_SOURCE_FILE_SCIP_File.cypher"
# Relate variants: match by module name property instead of extracting from paths
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Link_SCIP_Module_CONTAINS_SCIP_InternalSymbol.cypher"
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Link_SCIP_Module_CONTAINS_SCIP_File.cypher"
# Relate variant: match artifacts by packageId + packageManager instead of fqn
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Link_SCIP_Artifact_CONTAINS_SCIP_Module.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Artifact_CONTAINS_SCIP_ExternalType.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Artifact_CONTAINS_SCIP_InternalSymbol.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Project_CONTAINS_SCIP_Artifact.cypher"

# Step 4: Create dependency relationships (DEPENDS_ON)
log_step "4" "Creating dependency relationships..."
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_File_DEPENDS_ON_SCIP_File.cypher"
# Relate variant: uses .name property instead of .fqn (Relate modules have no .fqn property)
execute_cypher_summarized "${RELATE_ENRICHMENT_QUERIES_DIR}/Link_SCIP_Module_DEPENDS_ON_SCIP_Module.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/structure/Link_SCIP_Artifact_DEPENDS_ON_SCIP_Artifact.cypher"

# Step 5: Enrich nodes with computed properties (test markers, project names, dependency counts)
log_step "5" "Enriching nodes with computed properties..."
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Module_Is_Test_And_Marker_Integer.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Artifact_Is_Test_And_Marker_Integer.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_File_Is_Test_And_Marker_Integer.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Artifact_Is_External.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Artifact_Project_Name.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_Module_Project_Name.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_SCIP_File_Project_Name.cypher"

# Step 6: Enrich edges with dependency statistics
log_step "6" "Computing dependency statistics..."
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Incoming_SCIP_Module_Dependencies.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Outgoing_SCIP_Module_Dependencies.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Incoming_SCIP_Artifact_Dependencies.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Outgoing_SCIP_Artifact_Dependencies.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Incoming_SCIP_File_Dependencies.cypher"
execute_cypher_summarized "${SCIP_INDEX_QUERIES_DIR}/enrichment/Set_Outgoing_SCIP_File_Dependencies.cypher"

echo ""
echo "enrichScipDataInRelate: $(date +'%Y-%m-%dT%H:%M:%S%z') SCIP enrichment complete."
echo "enrichScipDataInRelate: Relate database ready for analysis at ${RELATE_DATABASE}"
