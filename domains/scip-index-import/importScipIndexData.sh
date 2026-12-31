#!/usr/bin/env bash

# Imports SCIP CSV data into Neo4j and enriches it for projection compatibility.
# Supports two import modes controlled by SCIP_IMPORT_MODE:
#   cross-file (default): imports scip_symbol_nodes.csv (all cross-file internal symbols),
#     scip_external_symbol_nodes.csv, and scip_symbol_edges.csv.
#     Filters by occurrence-based cross-file reference detection, not by kind numbers.
#   kind-level: legacy mode; imports scip_type_nodes.csv, scip_function_nodes.csv, scip_variable_nodes.csv,
#     scip_field_nodes.csv and their corresponding edge CSVs. Filters by SCIP kind numbers.
# Both modes create SemanticCodeIndexArtifact and SemanticCodeIndexModule nodes and structural CONTAINS links.
# Skips import and enrichment if indices/ hasn't changed since last successful import (change detection via hash file).
# Requires executeQueryFunctions.sh, detectChangedFiles.sh

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

## Get this "domains/scip-index-import" directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution.
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
SCIP_INDEX_IMPORT_SCRIPT_DIR=${SCIP_INDEX_IMPORT_SCRIPT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}
echo "importScipIndexData: SCIP_INDEX_IMPORT_SCRIPT_DIR=${SCIP_INDEX_IMPORT_SCRIPT_DIR}"

# Get the "scripts" directory by navigating two levels up from this domain directory.
SCRIPTS_DIR=${SCRIPTS_DIR:-"${SCIP_INDEX_IMPORT_SCRIPT_DIR}/../../scripts"}

# Cypher query directory within this domain
QUERIES_DIR="${SCIP_INDEX_IMPORT_SCRIPT_DIR}/queries"

# Cypher query subdirectories organized by function
IMPORT_QUERIES_DIR="${QUERIES_DIR}/import"
ENRICHMENT_QUERIES_DIR="${QUERIES_DIR}/enrichment"
STRUCTURE_QUERIES_DIR="${QUERIES_DIR}/structure"

# Change detection for SCIP indices (stored in indices directory alongside source files)
SCIP_INDEX_CHANGE_DETECTION_HASH_FILE="${INDICES_DIRECTORY}/scipIndexChangeDetection.sha"

# Relate keeps its data in a separate database. Its change detection state is stored next to that database,
# so that switching between Neo4j and Relate in the same workspace doesn't skip a needed import and
# so that a deleted or rebuilt database is never considered up to date.
if [ "${GRAPH_DATABASE:-Neo4j}" = "Relate" ]; then
    RELATE_DATABASE=${RELATE_DATABASE:-"${DATA_DIRECTORY:-$(pwd -P)/data}/relate-scip.db"}
    SCIP_INDEX_CHANGE_DETECTION_HASH_FILE="${RELATE_DATABASE}.scipIndexChangeDetection.sha"
fi

# Directory for Neo4j CSV import files (defaults to ./import in working directory)
IMPORT_DIRECTORY=${IMPORT_DIRECTORY:-"./import"}

# Controls which SCIP extraction strategy to use.
# cross-file: filters by occurrence-based cross-file reference detection (default, recommended).
# kind-level: legacy mode; filters symbols by SCIP kind numbers (use for compatibility with existing analyses).
SCIP_IMPORT_MODE=${SCIP_IMPORT_MODE:-"cross-file"}

# Define functions to execute a cypher query from within a given file like "execute_cypher"
source "${SCRIPTS_DIR}/executeQueryFunctions.sh"

# Define functions to parse CSV format strings from Cypher query results
source "${SCRIPTS_DIR}/parseCsvFunctions.sh"

# Shared structure creation and enrichment (also used by the Relate import) and verification functions like "logWarning"
source "${SCIP_INDEX_IMPORT_SCRIPT_DIR}/enrichScipIndexData.sh"


# Check if indices have changed since last import
is_scip_index_change_detected() {
    # A missing Relate database always needs the import, even if the indices didn't change.
    if [ "${GRAPH_DATABASE:-Neo4j}" = "Relate" ] && [ ! -d "${RELATE_DATABASE}" ]; then
        return 0
    fi

    local change_detection_return_code
    change_detection_return_code=$( source "${SCRIPTS_DIR}/detectChangedFiles.sh" --readonly --hashfile "${SCIP_INDEX_CHANGE_DETECTION_HASH_FILE}" --paths "${INDICES_DIRECTORY}" )
    
    if [ "${change_detection_return_code}" == "0" ] ; then
        false # No change detected (hash matches)
    else
        true # Change detected or first run (hash mismatch or file missing)
    fi
}

# Write the change detection hash file after successful import
write_scip_index_change_detection_file() {
    local change_detection_return_code
    change_detection_return_code=$( source "${SCRIPTS_DIR}/detectChangedFiles.sh" --hashfile "${SCIP_INDEX_CHANGE_DETECTION_HASH_FILE}" --paths "${INDICES_DIRECTORY}" ) || true
}

# Check if indices have changed before proceeding
if ! is_scip_index_change_detected; then
    echo "importScipIndexData: SCIP indices unchanged. Import and enrichment skipped."
    unset SCIP_ADMIN_IMPORT_DONE
    return 0
fi

# When GRAPH_DATABASE=Relate, use the Relate import path (admin CSV → relate import → enrichment).
# Only cross-file mode is supported for Relate.
if [ "${GRAPH_DATABASE:-Neo4j}" = "Relate" ]; then
    if [ "${SCIP_IMPORT_MODE}" != "cross-file" ]; then
        echo "importScipIndexData: Error: Relate only supports SCIP_IMPORT_MODE=cross-file." >&2
        exit 1
    fi
    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Converting SCIP index files to admin CSV (cross-file mode)..."
    ( INDICES_DIRECTORY="${INDICES_DIRECTORY}" IMPORT_DIRECTORY="${IMPORT_DIRECTORY}" bash "${SCIP_INDEX_IMPORT_SCRIPT_DIR}/convertScipIndexToCsvForNeo4jAdminCrossFileImport.sh" )
    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing admin CSV into Relate..."
    # Rebuild existing Relate database when index changes are detected to avoid stale imports.
    # shellcheck disable=SC1091
    SCIP_RELATE_REBUILD_IF_EXISTS="true" source "${SCIP_INDEX_IMPORT_SCRIPT_DIR}/importScipIndexToRelate.sh"
    unset SCIP_RELATE_REBUILD_IF_EXISTS
    write_scip_index_change_detection_file
    echo "importScipIndexData: Relate SCIP import complete."
    return 0
fi

# Fast path: admin import already populated the database — skip CSV conversion and LOAD CSV.
# Constraints are still required before enrichment queries can run.
if [[ "${SCIP_ADMIN_IMPORT_DONE:-false}" == "true" ]]; then
    echo "importScipIndexData: Admin import completed. Running constraints and enrichment only."
    if [ "${SCIP_IMPORT_MODE}" = "cross-file" ]; then
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Cross_File_Internal_Symbol_Constraint.cypher"
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Cross_File_External_Symbol_Constraint.cypher"
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Project_Constraint.cypher"
        # Kind-specific labels must be applied before shadow-type handling runs below
        execute_cypher "${ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Symbol_Type_Label.cypher"
        execute_cypher "${ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Internal_Type_Label.cypher"
        execute_cypher "${ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Internal_Executable_Label.cypher"
        execute_cypher "${ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_External_Type_Label.cypher"
    else
        # kind-level mode
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Internal_Type_Constraint.cypher"
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_External_Type_Constraint.cypher"
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Project_Constraint.cypher"
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Function_Constraint.cypher"
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Variable_Constraint.cypher"
        execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Field_Constraint.cypher"
    fi
elif [ "${SCIP_IMPORT_MODE}" = "cross-file" ]; then
    # Cross-file LOAD CSV path: convert using occurrence-based filtering, then import
    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Converting SCIP index files to CSV (cross-file mode)..."
    ( INDICES_DIRECTORY="${INDICES_DIRECTORY}" IMPORT_DIRECTORY="${IMPORT_DIRECTORY}" bash "${SCIP_INDEX_IMPORT_SCRIPT_DIR}/convertScipIndexToCsvForNeo4jCrossFileImport.sh" )

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Cleaning up existing SCIP nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Cleanup_All_SCIP_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP cross-file symbol uniqueness constraints..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Cross_File_Internal_Symbol_Constraint.cypher"
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Cross_File_External_Symbol_Constraint.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP project uniqueness constraint..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Project_Constraint.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP project nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Project_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP cross-file internal symbol nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Cross_File_Internal_Symbol_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP cross-file external symbol nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Cross_File_External_Symbol_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP symbol index..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Symbol_Index.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP cross-file symbol edges..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Cross_File_Symbol_Edges.cypher"

    # Kind-specific labels must be applied before shadow-type handling runs below
    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Adding cross-file kind-specific labels..."
    execute_cypher "${ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Symbol_Type_Label.cypher"
    execute_cypher "${ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Internal_Type_Label.cypher"
    execute_cypher "${ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_Internal_Executable_Label.cypher"
    execute_cypher "${ENRICHMENT_QUERIES_DIR}/Add_SCIP_Cross_File_External_Type_Label.cypher"
else
    # Kind-level LOAD CSV path: convert, clean up, apply constraints, then import nodes and edges
    logWarning "SCIP_IMPORT_MODE=kind-level is deprecated as of v6 and will be removed in v7. Switch to SCIP_IMPORT_MODE=cross-file (the new default) for more complete and accurate symbol analysis. See SCIP.md for details."
    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Converting SCIP index files to CSV (kind-level mode)..."
    ( INDICES_DIRECTORY="${INDICES_DIRECTORY}" IMPORT_DIRECTORY="${IMPORT_DIRECTORY}" bash "${SCIP_INDEX_IMPORT_SCRIPT_DIR}/convertScipIndexToCsvForNeo4jImport.sh" )

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Cleaning up existing SCIP nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Cleanup_All_SCIP_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP type uniqueness constraints..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Internal_Type_Constraint.cypher"
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_External_Type_Constraint.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP project uniqueness constraint..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Project_Constraint.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP function uniqueness constraint..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Function_Constraint.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP variable uniqueness constraint..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Variable_Constraint.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Creating SCIP field uniqueness constraint..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Create_SCIP_Field_Constraint.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP project nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Project_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP internal type nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Type_Internal_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP external type nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Type_External_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP type dependency edges..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Type_Edges.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP function nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Function_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP function dependency edges..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Function_Edges.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP variable nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Variable_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP variable dependency edges..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Variable_Edges.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP field nodes..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Field_Nodes.cypher"

    echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') Importing SCIP field dependency edges..."
    execute_cypher "${IMPORT_QUERIES_DIR}/Import_SCIP_Field_Edges.cypher"
fi

enrich_scip_index_data

echo "importScipIndexData: $(date +'%Y-%m-%dT%H:%M:%S%z') SCIP index import complete."

# Write change detection hash file after successful import
write_scip_index_change_detection_file
unset SCIP_ADMIN_IMPORT_DONE
