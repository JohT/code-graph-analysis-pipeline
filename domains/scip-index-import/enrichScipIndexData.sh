#!/usr/bin/env bash

# Creates the SCIP structure (files, modules, artifacts and their relationships) and enriches the imported SCIP nodes and edges.
# Shared by the Neo4j import (importScipIndexData.sh) and the Relate import (importScipIndexToRelate.sh)
# so that both graph databases end up with the same schema.
# Meant to be sourced. It only defines functions; call "enrich_scip_index_data" after nodes, edges and kind-specific labels were imported.
# Requires executeQueryFunctions.sh and parseCsvFunctions.sh to be sourced beforehand.
# Requires SCIP_INDEX_IMPORT_SCRIPT_DIR and SCRIPTS_DIR. SCIP_IMPORT_MODE defaults to "cross-file".

SCIP_INDEX_IMPORT_SCRIPT_DIR=${SCIP_INDEX_IMPORT_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}
SCRIPTS_DIR=${SCRIPTS_DIR:-"${SCIP_INDEX_IMPORT_SCRIPT_DIR}/../../scripts"}
SCIP_IMPORT_MODE=${SCIP_IMPORT_MODE:-"cross-file"}

SCIP_IMPORT_QUERIES_DIR="${SCIP_INDEX_IMPORT_SCRIPT_DIR}/queries/import"
SCIP_ENRICHMENT_QUERIES_DIR="${SCIP_INDEX_IMPORT_SCRIPT_DIR}/queries/enrichment"
SCIP_STRUCTURE_QUERIES_DIR="${SCIP_INDEX_IMPORT_SCRIPT_DIR}/queries/structure"

# Dependency enrichment queries in the shared cypher directory
DEPENDENCY_ENRICHMENT_CYPHER_DIR="${SCRIPTS_DIR}/../cypher/Dependency_Enrichment"

# Logging functions for import status and warnings
logWarning() {
    local warningMessage="${1}"
    local COLOR_WARNING='\033[0;33m' # yellow
    local COLOR_DEFAULT='\033[0m'
    echo -e "${COLOR_WARNING}enrichScipIndexData: Warning: ${warningMessage}${COLOR_DEFAULT}" >&2
}

# Verifies that SCIP type symbols don't contain unresolved placeholders like ${...}. These indicate version mismatches between defining and consuming modules during multi-module SCIP merges. Logs a non-fatal warning if found.
verify_scip_placeholder_symbols() {
    echo "enrichScipIndexData: Verifying SCIP type symbols for unresolved placeholders..."

    local dataVerificationResult
    dataVerificationResult=$( execute_cypher "${SCIP_IMPORT_QUERIES_DIR}/Verify_SCIP_Placeholder_Symbols.cypher")

    if is_csv_column_greater_zero "${dataVerificationResult}" "nodeCount"; then
        # Warning: Unresolved placeholders indicate multi-module SCIP merges with version mismatches.
        #          Does not affect analysis. Logged as informational only.
        local nodeCount
        nodeCount=$(get_csv_column_value "${dataVerificationResult}" "nodeCount")
        logWarning "SCIP type symbols with unresolved build placeholders (e.g., \${revision}, \${project.version}) detected in ${nodeCount} nodes. This indicates version mismatches in multi-module SCIP merges. Analysis is not affected. To resolve, verify your SCIP merge configuration and module version consistency."
    fi
}

# Verifies that every SemanticCodeIndexInternalSymbol has all required properties.
# Required properties: name, fqn, file, module, kind, symbolType, descriptor, projectName, isTest, isAbstract, packageId, scheme, language.
# Fails fast with clear error message if any incomplete symbols are found.
verify_scip_internal_symbol_completeness() {
    echo "enrichScipIndexData: Verifying that all SemanticCodeIndexInternalSymbol nodes have required properties..."

    local dataVerificationResult
    dataVerificationResult=$( execute_cypher "${SCIP_IMPORT_QUERIES_DIR}/Verify_SCIP_Internal_Symbol_Completeness.cypher")

    # Parse the verification result which returns: propertyName, coverage (percentage), symbolExamples
    # If coverage < 100 for any property, report it as an error
    local missingPropertiesFound
    missingPropertiesFound=$( echo "${dataVerificationResult}" | tail -n +2 | wc -l )

    if [ "${missingPropertiesFound}" -gt 0 ]; then
        echo "enrichScipIndexData: ERROR: Found properties with < 100% coverage:" >&2
        echo "${dataVerificationResult}" | tail -n +2 | while IFS=',' read -r propertyName coverage symbolExamples; do
            propertyName="${propertyName#\"}"
            propertyName="${propertyName%\"}"
            coverage="${coverage#\"}"
            coverage="${coverage%\"}"
            echo "  - $propertyName: ${coverage}% coverage" >&2
            echo "    Example symbols missing this property: ${symbolExamples}" >&2
        done >&2
        echo "" >&2
        echo "This typically indicates:" >&2
        echo "  1. Import CSV was not generated correctly (missing columns)" >&2
        echo "  2. Admin CSV transformation dropped required properties" >&2
        echo "  3. Enrichment queries did not run or failed silently" >&2
        return 1
    fi

    echo "enrichScipIndexData: ✓ All SemanticCodeIndexInternalSymbol nodes have required properties"
}

# Verifies that DEPENDS_ON edges between SCIP symbols have correct property names and complete data.
# Checks for:
#   - referenceCount property (NOT reference_count with underscore) with 100% coverage
#   - edgeType property (NOT edge_type with underscore) with 100% coverage
# This verification ensures consistency between canonical CSV import (LOAD CSV) and admin import formats.
# Both should create edges with identical property names (referenceCount, edgeType).
verify_scip_symbol_edge_properties() {
    echo "enrichScipIndexData: Verifying that all SCIP symbol DEPENDS_ON edges have required properties..."

    local dataVerificationResult
    dataVerificationResult=$( execute_cypher "${SCIP_IMPORT_QUERIES_DIR}/Verify_SCIP_Cross_File_Symbol_Edge_Properties.cypher")

    # Parse the verification result which returns: status, total_edges, edges_with_referenceCount, 
    # referenceCount_coverage_percent, edges_with_edgeType, edgeType_coverage_percent
    local status
    status=$( echo "${dataVerificationResult}" | grep -v '^status,' | head -1 | awk -F',' '{print $1}' | tr -d '"' )
    
    if [[ "${status}" == *"ERROR"* ]]; then
        echo "enrichScipIndexData: ERROR: ${status}" >&2
        echo "This typically indicates:" >&2
        echo "  1. CSV column headers missing property name mappings (=camelCase syntax)" >&2
        echo "  2. Admin CSV transformation did not rename columns correctly" >&2
        return 1
    elif [[ "${status}" == "No DEPENDS_ON edges found" ]]; then
        echo "enrichScipIndexData: ⚠ No DEPENDS_ON edges found. This is expected only for single-file analyses."
    else
        # Parse and validate coverage percentages
        local ref_count_coverage edge_type_coverage total_edges
        ref_count_coverage=$( echo "${dataVerificationResult}" | grep -v '^status,' | head -1 | awk -F',' '{print $4}' | tr -d '"' )
        edge_type_coverage=$( echo "${dataVerificationResult}" | grep -v '^status,' | head -1 | awk -F',' '{print $6}' | tr -d '"' )
        total_edges=$( echo "${dataVerificationResult}" | grep -v '^status,' | head -1 | awk -F',' '{print $2}' | tr -d '"' )
        
        if (( $(echo "${ref_count_coverage} < 100" | bc -l) )); then
            echo "enrichScipIndexData: ERROR: referenceCount property coverage is ${ref_count_coverage}% (expected 100%)" >&2
            return 1
        fi
        
        if (( $(echo "${edge_type_coverage} < 100" | bc -l) )); then
            echo "enrichScipIndexData: ERROR: edgeType property coverage is ${edge_type_coverage}% (expected 100%)" >&2
            return 1
        fi
        
        echo "enrichScipIndexData: ✓ All SCIP symbol DEPENDS_ON edges (${total_edges}) have required properties (referenceCount, edgeType)"
    fi
}

# Creates structural nodes and relationships and enriches them with computed properties.
# Expects SCIP symbol nodes, external symbol nodes, symbol edges and project nodes to be imported
# and kind-specific labels to be added.
enrich_scip_index_data() {
    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Redirecting SCIP shadow type edges to internal types..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Redirect_SCIP_Shadow_Type_Edges_To_Internal.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Deleting SCIP shadow external types..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Delete_SCIP_Shadow_External_Types.cypher"

    verify_scip_placeholder_symbols

    # Add executable labels for kind-level imports (only needed in legacy kind-level mode)
    if [ "${SCIP_IMPORT_MODE}" = "kind-level" ]; then
        echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Adding internal executable label to kind-level function symbols..."
        execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Add_SCIP_Kind_Level_Internal_Executable_Label.cypher"
    fi

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP project short name..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Project_Short_Name.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP external type project name..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_External_Type_Project_Name.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP external type test marker integers..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_External_Type_Test_Marker_Integer.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting incoming SCIP symbol dependencies..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_Incoming_SCIP_Symbol_Dependencies.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting outgoing SCIP symbol dependencies..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_Outgoing_SCIP_Symbol_Dependencies.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP symbol test marker integers..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Symbol_Test_Marker_Integer.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP symbol project name..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Symbol_Project_Name.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP file nodes..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Create_SCIP_File_Nodes.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Linking SCIP types to their source files..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Symbol_SOURCE_FILE_SCIP_File.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating file-level dependencies from symbol dependencies..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_File_DEPENDS_ON_SCIP_File.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP module nodes..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Create_SCIP_Module_Nodes_For_Internal_Symbols.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP artifact nodes..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Create_SCIP_Artifact_Nodes.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Linking SCIP modules to all of their contained internal symbols..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Module_CONTAINS_SCIP_InternalSymbol.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Linking SCIP modules to their contained files..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Module_CONTAINS_SCIP_File.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Linking SCIP artifacts to their contained modules..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Artifact_CONTAINS_SCIP_Module.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Linking SCIP artifacts to their contained external types..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Artifact_CONTAINS_SCIP_ExternalType.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Linking SCIP artifacts directly to their contained internal types..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Artifact_CONTAINS_SCIP_InternalSymbol.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Linking SCIP projects to their contained artifacts..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Project_CONTAINS_SCIP_Artifact.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating module-level dependencies from type dependencies..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Module_DEPENDS_ON_SCIP_Module.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating artifact-level dependencies from module dependencies..."
    execute_cypher_summarized "${SCIP_STRUCTURE_QUERIES_DIR}/Link_SCIP_Artifact_DEPENDS_ON_SCIP_Artifact.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP module test markers..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Module_Is_Test_And_Marker_Integer.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP artifact test markers..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Artifact_Is_Test_And_Marker_Integer.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP file test markers..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_File_Is_Test_And_Marker_Integer.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP artifact external marker..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Artifact_Is_External.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP artifact project name..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Artifact_Project_Name.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP module project name..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Module_Project_Name.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting SCIP file project name..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_File_Project_Name.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting incoming SCIP module dependencies..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_Incoming_SCIP_Module_Dependencies.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting outgoing SCIP module dependencies..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_Outgoing_SCIP_Module_Dependencies.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting incoming SCIP artifact dependencies..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_Incoming_SCIP_Artifact_Dependencies.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting outgoing SCIP artifact dependencies..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_Outgoing_SCIP_Artifact_Dependencies.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting incoming SCIP file dependencies..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_Incoming_SCIP_File_Dependencies.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting outgoing SCIP file dependencies..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_Outgoing_SCIP_File_Dependencies.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting dependency degree..."
    execute_cypher_summarized "${DEPENDENCY_ENRICHMENT_CYPHER_DIR}/Set_Dependency_Degree.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting dependency degree rank..."
    execute_cypher_summarized "${DEPENDENCY_ENRICHMENT_CYPHER_DIR}/Set_Dependency_Degree_Rank.cypher"

    echo "enrichScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Setting missing SCIP symbol descriptors..."
    execute_cypher_summarized "${SCIP_ENRICHMENT_QUERIES_DIR}/Set_SCIP_Symbol_Missing_Descriptor.cypher"

    verify_scip_internal_symbol_completeness
    verify_scip_symbol_edge_properties
}
