#!/usr/bin/env bash

# Stops the local Neo4j Graph Database. 

# Note: Does nothing if the database is already stopped.

# Requires waitForNeo4jHttp.sh,operatingSystemFunctions.sh

# Fail on any error ("-e" = exit on first error, "-o pipefail" exist on errors within piped commands)
set -o errexit -o pipefail

# Overrideable Defaults
NEO4J_EDITION=${NEO4J_EDITION:-"community"} # Choose "community" or "enterprise"
NEO4J_VERSION=${NEO4J_VERSION:-"2026.10.2"}
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"} # Get the tools directory (defaults to "tools")
NEO4J_HTTP_PORT=${NEO4J_HTTP_PORT:-"7474"}

## Get this domain directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution. 
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
NEO4J_MANAGEMENT_DIR=${NEO4J_MANAGEMENT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )} # Domain directory containing the neo4j management scripts
SCRIPTS_DIR=${SCRIPTS_DIR:-"${NEO4J_MANAGEMENT_DIR}/../../scripts"} # Repository directory containing the shared shell scripts
echo "stopNeo4j: SCRIPTS_DIR=$SCRIPTS_DIR"

# Check if TOOLS_DIRECTORY variable is set
if [ -z "${TOOLS_DIRECTORY}" ]; then
    echo "stopNeo4j: Requires variable TOOLS_DIRECTORY to be set. If it is the current directory, then use a dot to reflect that."
    exit 1
fi

# Detect Neo4j directory within the "tools" directory
# If the version had been updated and a local project still uses the 
neo4j_directory="neo4j-${NEO4J_EDITION}-${NEO4J_VERSION}" # Default directory using environment variables
if [ ! -d "${TOOLS_DIRECTORY}/${neo4j_directory}" ] ; then
    # Default directory doesn't exist. Try to find one with another version.
    # This usually happens when Neo4j had been updated while a local project is still using an older version.
    neo4j_directories=$(find "./${TOOLS_DIRECTORY}" -type d -name "neo4j-${NEO4J_EDITION}-*" | sort -r | head -n 1) 
    neo4j_directory=$(basename -- "$neo4j_directories")
    echo "stopNeo4j: Auto detected Neo4j directory within the tools directory: ${neo4j_directory}"
fi

# Internal Constants
NEO4J_DIR="${TOOLS_DIRECTORY}/${neo4j_directory}"
NEO4J_BIN="${NEO4J_DIR}/bin"

# Check if Neo4j is installed
if [ -d "${NEO4J_BIN}" ] ; then
    echo "stopNeo4j: Using Neo4j binary directory ${NEO4J_BIN}"
else
    echo "stopNeo4j: Directory ${NEO4J_BIN} doesn't exist. Please run setupNeo4j.sh first."
    exit 1
fi

# Include operation system function to for example detect Windows like isWindows.
source "${SCRIPTS_DIR}/operatingSystemFunctions.sh"

# Include functions to check or wait for the database to be ready like isDatabaseQueryable.
source "${NEO4J_MANAGEMENT_DIR}/waitForNeo4jHttpFunctions.sh"

# Prints the process IDs listening to the Neo4j HTTP port (one per line). Prints nothing on Windows.
getPortListenerProcessIds() {
    if isWindows; then
        return 0
    fi
    lsof -t -i:"${NEO4J_HTTP_PORT}" -sTCP:LISTEN 2>/dev/null || true
}

# Returns success if any process is listening to the Neo4j HTTP port.
isPortListenedTo() {
    [ -n "$(getPortListenerProcessIds)" ]
}

# Check if Neo4j is stopped (not running) using a temporary NEO4J_HOME environment variable that points to the current installation
# A failing query (e.g. wrong password) doesn't prove that nothing is running. Also check for a listening process.
isDatabaseReady=$(isDatabaseQueryable)
if [ "${isDatabaseReady}" = "false" ] && ! isPortListenedTo; then
    echo "stopNeo4j: ${neo4j_directory} already stopped"
    exit 0
elif [ "${isDatabaseReady}" = "false" ]; then
    echo "stopNeo4j: Database not queryable, but a process is listening to port ${NEO4J_HTTP_PORT}. Trying to stop it."
else
    if isWindows; then
        echo "stopNeo4j: IMPORTANT on Windows: Please close the console window or stop the service manually where ${neo4j_directory} is running."
    else
        # Stop Neo4j using a temporary NEO4J_HOME environment variable that points to the current installation
        NEO4J_HOME=${NEO4J_DIR} ${NEO4J_BIN}/neo4j stop
    fi
fi

#Check if Neo4j is still not running using a temporary NEO4J_HOME environment variable that points to the current installation
isDatabaseReady=$(isDatabaseQueryable)
if [ "${isDatabaseReady}" = "false" ]; then
    echo "stopNeo4j: Successfully stopped ${neo4j_directory}"
else
    if ! isWindows; then
        echo "stopNeo4j: ${neo4j_directory} still running. Something went wrong. Details see 'NEO4J_HOME=${NEO4J_DIR} ${NEO4J_BIN}/neo4j status'."
        exit 1
    fi
fi

# Check if there are still processes running that listen to the Neo4j HTTP port
if isWindows; then
    echo "stopNeo4j: Skipping detection of processes listening to port ${NEO4J_HTTP_PORT} on Windows"
else
    port_listener_process_ids=$( lsof -t -i:"${NEO4J_HTTP_PORT}" -sTCP:LISTEN 2>/dev/null || true )
    if [ -n "${port_listener_process_ids}" ]; then
        echo "stopNeo4j: Gracefully terminating process(es) listening to port ${NEO4J_HTTP_PORT}"
        # Display process info
        echo "${port_listener_process_ids}" | tr '\n' ',' | sed 's/,$//' | xargs -I {} ps -p {} || true
        # Try graceful shutdown first with SIGTERM on each PID
        echo "${port_listener_process_ids}" | while read -r pid; do
            [ -n "${pid}" ] && kill -TERM "${pid}" 2>/dev/null || true
        done
        sleep 20
        # Check if process(es) are still alive and force kill if necessary
        echo "${port_listener_process_ids}" | while read -r pid; do
            [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null && {
                echo "stopNeo4j: Process ${pid} still alive after SIGTERM — sending SIGKILL"
                kill -KILL "${pid}" 2>/dev/null || true
            } || true
        done
        if isPortListenedTo; then
            echo "stopNeo4j: Error: A process is still listening on port ${NEO4J_HTTP_PORT} after all attempts to stop it."
            exit 1
        fi
    else
        echo "stopNeo4j: No processes listening to port ${NEO4J_HTTP_PORT} detected. Assuming Neo4j is stopped."
    fi
fi