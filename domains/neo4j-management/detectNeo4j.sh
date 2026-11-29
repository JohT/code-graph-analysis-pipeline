#!/usr/bin/env bash

# Detects if Neo4j is running and reports its status.
#
# Usage: detectNeo4j.sh [--structured]
#
# Output modes:
#   Default (human-readable):
#     "Neo4j not running"
#     "Neo4j running in this workspace (...) at <full_path> - continuing"
#     "Neo4j running in different workspace (..., current: ...) at <full_path>"
#     "Neo4j running at <full_path>"
#
#   --structured: Machine-readable status codes:
#     "NOT_RUNNING"
#     "SAME_WORKSPACE:<workspace_name>:<full_neo4j_path>"
#     "DIFFERENT_WORKSPACE:<running_workspace_or_path>:<current_workspace>:<full_neo4j_path>"
#
# Compatible with Linux and macOS. Requires only standard POSIX commands.

# Fail on any error
set -o errexit

# Overrideable Defaults
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"} # Tools directory name used to detect the analysis workspace
NEO4J_MANAGEMENT_DIR=${NEO4J_MANAGEMENT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}

# Parse command-line arguments
_output_mode="human"  # Default to human-readable output
while [ $# -gt 0 ]; do
    case "$1" in
        --structured)
            _output_mode="structured"
            ;;
        *)
            echo "detectNeo4j.sh: Unknown option: $1" >&2
            exit 1
            ;;
    esac
    shift
done


# Detect Neo4j status (core logic)
_detect_neo4j_status() {
    # Find any process that contains "neo4j" in its command arguments, excluding bash and grep processes.
    # The bracket pattern '[n]eo4j' prevents grep from matching its own process entry.
    # We also filter out bash to avoid matching the invocation of this script itself.
    local _neo4j_cmd
    _neo4j_cmd=$(ps -eo command 2>/dev/null | grep -i '[n]eo4j' | grep -v bash | grep -v grep | head -1)

    if [ -z "${_neo4j_cmd}" ]; then
        echo "NOT_RUNNING"
        return 0
    fi

    # Extract home from '--home-dir=<path>' command-line argument (Neo4j 5+ / 2025+).
    local _neo4j_home
    _neo4j_home=$(printf '%s' "${_neo4j_cmd}" \
        | grep -oE -- "--home-dir=[^[:space:]]+" \
        | head -1 \
        | cut -d= -f2-)

    # Fallback: extract home from '-Dneo4j.home=<path>' JVM system property (Neo4j 4 and older).
    if [ -z "${_neo4j_home}" ]; then
        _neo4j_home=$(printf '%s' "${_neo4j_cmd}" \
            | grep -oE -- "-Dneo4j\.home=[^[:space:]]+" \
            | head -1 \
            | cut -d= -f2-)
    fi

    # Fallback: derive path from the lib directory in the Java classpath (-cp / -classpath).
    # The classpath typically contains an entry like '<neo4j-home>/lib/*'.
    if [ -z "${_neo4j_home}" ]; then
        _neo4j_home=$(printf '%s' "${_neo4j_cmd}" \
            | grep -oE '[^[:space:]]+/lib/\*' \
            | head -1 \
            | sed 's|/lib/\*||')
    fi

    if [ -z "${_neo4j_home}" ]; then
        # Cannot determine Neo4j home path - treat as conflict for safety
        # Extract current workspace for the error message
        local _current_workspace
        _current_workspace=$(pwd -P | sed -n "s|.*/temp/\([^/]*\).*|\1|p")
        echo "DIFFERENT_WORKSPACE:undetermined:${_current_workspace:-undetermined}:"
        return 0
    fi

    # Try to extract the running workspace name from the path.
    # Pattern: .../temp/<workspace>/tools/... (workspace followed by tools directory)
    # This is more specific than just .*/temp/<workspace>/... to avoid matching
    # unrelated /temp/ directories elsewhere in the path.
    local _running_workspace
    _running_workspace=$(printf '%s' "${_neo4j_home}" \
        | sed -n "s|.*/temp/\([^/]*\)/tools/.*|\1|p")

    # If that fails, try the fallback pattern for non-standard layouts
    if [ -z "${_running_workspace}" ]; then
        _running_workspace=$(printf '%s' "${_neo4j_home}" \
            | sed -n "s|.*/temp/\([^/]*\)/.*|\1|p")
    fi

    # Extract the current workspace name from PWD.
    # Pattern: .../temp/<workspace>/tools/... (workspace followed by tools directory)
    local _current_workspace
    _current_workspace=$(pwd -P | sed -n "s|.*/temp/\([^/]*\)/tools/.*|\1|p")

    # If that fails, try the fallback pattern for non-standard layouts
    if [ -z "${_current_workspace}" ]; then
        _current_workspace=$(pwd -P | sed -n "s|.*/temp/\([^/]*\).*|\1|p")
    fi

    if [ -z "${_running_workspace}" ]; then
        # Could not determine workspace from path - treat as different for safety
        # Include full path so user knows where Neo4j is running
        echo "DIFFERENT_WORKSPACE:${_neo4j_home}:${_current_workspace:-undetermined}:${_neo4j_home}"
        return 0
    fi

    if [ -n "${_current_workspace}" ] && [ "${_current_workspace}" = "${_running_workspace}" ]; then
        # Same workspace - safe to continue
        # Include full path for transparency
        echo "SAME_WORKSPACE:${_running_workspace}:${_neo4j_home}"
    elif [ -n "${_current_workspace}" ]; then
        # Different workspace - conflict detected
        # Include full path for reference
        echo "DIFFERENT_WORKSPACE:${_running_workspace}:${_current_workspace}:${_neo4j_home}"
    else
        # Current workspace could not be determined - treat as different for safety
        # Include full path for reference
        echo "DIFFERENT_WORKSPACE:${_running_workspace}:undetermined:${_neo4j_home}"
    fi
}

# Get status and format output based on mode
_status=$(_detect_neo4j_status)
_status_code="${_status%%:*}"
# Extract everything after first colon (may contain additional colons from path)
_status_data="${_status#*:}"

if [ "${_output_mode}" = "structured" ]; then
    # Output structured status code for programmatic use
    echo "${_status}"
else
    # Output human-readable status (default)
    case "${_status_code}" in
        NOT_RUNNING)
            echo "Neo4j not running"
            ;;
        SAME_WORKSPACE)
            # Parse: workspace_name:full_path
            _workspace=$(echo "${_status_data}" | cut -d: -f1)
            _path=$(echo "${_status_data}" | cut -d: -f2-)
            if [ -n "${_path}" ]; then
                echo "Neo4j running in this workspace (${_workspace}) at ${_path} - continuing"
            else
                echo "Neo4j running in this workspace (${_workspace}) - continuing"
            fi
            ;;
        DIFFERENT_WORKSPACE)
            # Parse: running:current:full_path
            # Need to handle path which may contain colons (though unlikely on Unix)
            # Count colons to find where path starts
            _first_field=$(echo "${_status_data}" | cut -d: -f1)
            _second_field=$(echo "${_status_data}" | cut -d: -f2)
            _path=$(echo "${_status_data}" | cut -d: -f3-)
            
            # Check if _first_field looks like a full path (contains / or is a known path)
            if echo "${_first_field}" | grep -q '/'; then
                # Full path provided - include it in output
                echo "Neo4j running at ${_first_field}"
            else
                # Workspace name provided - show both with path
                if [ -n "${_path}" ]; then
                    echo "Neo4j running in different workspace (${_first_field}, current: ${_second_field}) at ${_path}"
                else
                    echo "Neo4j running in different workspace (${_first_field}, current: ${_second_field})"
                fi
            fi
            ;;
    esac
fi
