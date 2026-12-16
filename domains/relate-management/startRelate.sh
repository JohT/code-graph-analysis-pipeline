#!/usr/bin/env bash

# Starts the local Relate Graph Database server (HTTP and Bolt protocols) in the background.

# Note: Starts HTTP and Bolt servers for the specified Relate database as a background process.
# Note: Defaults to relate-scip.db in the data directory.
# Note: Logs are written to runtime/logs/relate.log.
# Note: Requires Relate to be installed in the TOOLS_DIRECTORY.
# Note: Disables telemetry via DO_NOT_TRACK=1 (see https://relatedb.ai/docs/reference/privacy-and-telemetry).

# Fail on any error
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

# Overrideable Defaults
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"}
DATA_DIRECTORY=${DATA_DIRECTORY:-"$( pwd -P )/data"}
RUNTIME_DIRECTORY=${RUNTIME_DIRECTORY:-"$( pwd -P )/runtime"}
RELATE_VERSION=${RELATE_VERSION:-"1.7.0"}
RELATE_DATABASE=${RELATE_DATABASE:-"${DATA_DIRECTORY}/relate-scip.db"}
RELATE_HTTP_HOST=${RELATE_HTTP_HOST:-"127.0.0.1"}
RELATE_HTTP_PORT=${RELATE_HTTP_PORT:-"7687"}
RELATE_BOLT_PORT=${RELATE_BOLT_PORT:-"7688"}

# Get this domain directory
RELATE_MANAGEMENT_DIR=${RELATE_MANAGEMENT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P )}

# Check if TOOLS_DIRECTORY is set
if [ -z "${TOOLS_DIRECTORY}" ]; then
    echo "startRelate: Requires variable TOOLS_DIRECTORY to be set. If it is the current directory, then use a dot to reflect that." >&2
    exit 1
fi

# Detect Relate binary in tools directory
relate_binary="${TOOLS_DIRECTORY}/relate-${RELATE_VERSION}/relate"
if [ ! -f "${relate_binary}" ]; then
    echo "startRelate: Relate binary not found at ${relate_binary}" >&2
    echo "startRelate: Please run ${RELATE_MANAGEMENT_DIR}/setupRelate.sh first." >&2
    exit 1
fi

# Check if the database directory exists (Relate creates a directory, not a single file)
if [ ! -d "${RELATE_DATABASE}" ]; then
    echo "startRelate: Database directory not found at ${RELATE_DATABASE}" >&2
    echo "startRelate: Hint: First import SCIP CSV files using domains/relate-scip-import/importScipIndexToRelate.sh" >&2
    exit 1
fi

# Create runtime logs directory
logs_directory="${RUNTIME_DIRECTORY}/logs"
mkdir -p "${logs_directory}"
relate_log_file="${logs_directory}/relate.log"

# Start Relate server in background
echo "startRelate: Starting Relate server in background"
echo "startRelate: Database: ${RELATE_DATABASE}"
echo "startRelate: HTTP: http://${RELATE_HTTP_HOST}:${RELATE_HTTP_PORT}"
echo "startRelate: Bolt: bolt://${RELATE_HTTP_HOST}:${RELATE_BOLT_PORT}"
echo "startRelate: Logs: ${relate_log_file}"

# Disable telemetry and start server in background
# DO_NOT_TRACK=1 is the standard way to disable telemetry
# See: https://relatedb.ai/docs/reference/privacy-and-telemetry
DO_NOT_TRACK=1 "${relate_binary}" serve \
    --database "${RELATE_DATABASE}" \
    --host "${RELATE_HTTP_HOST}" \
    --http "${RELATE_HTTP_PORT}" \
    --bolt "${RELATE_BOLT_PORT}" >> "${relate_log_file}" 2>&1 &

# Store PID for stop script
relate_pid=$!
relate_pid_file="${DATA_DIRECTORY}/.relate.pid"
mkdir -p "${DATA_DIRECTORY}"
echo "${relate_pid}" > "${relate_pid_file}"

echo "startRelate: Server started (PID: ${relate_pid})"
echo "startRelate: To stop: ./stopRelate.sh or kill ${relate_pid}"
echo "startRelate: Logs: Monitor the process with 'ps -p ${relate_pid}' or 'tail -f ${relate_log_file}'"
