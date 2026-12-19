#!/usr/bin/env bash

# Detects and auto-configures Relate setup based on available installations.
#
# Sets environment variables for Relate database configuration:
# - GRAPH_DATABASE: "Neo4j" (default) or "Relate" (if Relate installation found)
# - RELATE_BIN: Path to Relate binary (executable)
# - RELATE_DATABASE: Path to Relate database (auto-detected if unique; must be valid)
#
# Detection respects explicit environment variables—if already set, they are not overridden.
# RELATE_DATABASE is only set if the directory exists and is valid.
#
# Usage: source detectRelateConfiguration.sh
#
# Optional Environment Variables (before sourcing):
#   TOOLS_DIRECTORY      Directory containing database installations. Default: "tools"
#   GRAPH_DATABASE       Force a specific database type. Default: auto-detect
#   RELATE_BIN           Force a specific Relate binary path. Default: auto-detect
#   RELATE_DATABASE      Force a specific Relate database path. Default: auto-detect (if valid)

set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

# Overrideable default
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"}

# Auto-detect graph database type and RELATE_BIN
_detect_graph_database_and_relate_bin() {
    local detected_graph_database="Neo4j" # Default to Neo4j
    local detected_relate_bin=""
    
    # Check if tools directory exists and contains database installations
    if [ -d "${TOOLS_DIRECTORY}" ]; then
        # Look for Relate installation (prioritize if found)
        local relate_dir
        relate_dir=$(find "${TOOLS_DIRECTORY}" -maxdepth 1 -type d -name "relate-*" | sort -V -r | head -n 1)
        if [ -n "${relate_dir}" ]; then
            detected_graph_database="Relate"
            if [ -f "${relate_dir}/relate.exe" ]; then
                detected_relate_bin="${relate_dir}/relate.exe"
            elif [ -f "${relate_dir}/relate" ]; then
                detected_relate_bin="${relate_dir}/relate"
            fi
        fi
    fi
    
    # Set variables if not already set by explicit env var
    GRAPH_DATABASE=${GRAPH_DATABASE:-${detected_graph_database}}
    RELATE_BIN=${RELATE_BIN:-${detected_relate_bin}}
}

# Auto-detect RELATE_DATABASE from parent directory if not set and if it exists
_detect_relate_database() {
    if [ -z "${RELATE_DATABASE:-}" ]; then
        # Look for .db directories in current working directory (Relate database format)
        local db_dirs
        db_dirs=$(find . -maxdepth 1 -type d -name "*.db" 2>/dev/null | sort)
        
        # Count number of database directories found
        local db_count=0
        if [ -n "${db_dirs}" ]; then
            db_count=$(echo "${db_dirs}" | wc -l)
        fi
        
        if [ "${db_count}" -eq 1 ]; then
            # Exactly one database found; use it (strip leading ./ if present)
            local db_path="${db_dirs}"
            db_path="${db_path#./}"
            if [ -d "${db_path}" ]; then
                RELATE_DATABASE="${db_path}"
            fi
        fi
    fi
}

# Perform auto-detection
_detect_graph_database_and_relate_bin
_detect_relate_database
