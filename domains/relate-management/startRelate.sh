#!/usr/bin/env bash

# Starts the Relate Graph Database server (HTTP and Bolt protocols) in the background.
# Writes the server PID to data/.relate.pid for use by stopRelate.sh.
# Logs are written to runtime/logs/relate.log.
# Telemetry is disabled via DO_NOT_TRACK=1 (https://relatedb.ai/docs/reference/privacy-and-telemetry).
# Requires a Relate binary (via RELATE_BIN or auto-detected in TOOLS_DIRECTORY) and an existing database.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

# Overrideable defaults
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"}
DATA_DIRECTORY=${DATA_DIRECTORY:-"$(pwd -P)/data"}
RUNTIME_DIRECTORY=${RUNTIME_DIRECTORY:-"$(pwd -P)/runtime"}
RELATE_VERSION=${RELATE_VERSION:-"1.7.0"}
RELATE_DATABASE=${RELATE_DATABASE:-"${DATA_DIRECTORY}/relate-scip.db"}
RELATE_HTTP_HOST=${RELATE_HTTP_HOST:-"127.0.0.1"}
RELATE_HTTP_PORT=${RELATE_HTTP_PORT:-"7687"}
RELATE_BOLT_PORT=${RELATE_BOLT_PORT:-"7688"}

# Detect Relate binary: prefer RELATE_BIN env var, fall back to TOOLS_DIRECTORY
relate_binary="${RELATE_BIN:-${TOOLS_DIRECTORY}/relate-${RELATE_VERSION}/relate}"

if [ ! -f "${relate_binary}" ]; then
    echo "startRelate: Error: Relate binary not found at ${relate_binary}" >&2
    echo "startRelate: Run domains/relate-management/setupRelate.sh to install it." >&2
    exit 1
fi

if [ ! -d "${RELATE_DATABASE}" ]; then
    echo "startRelate: Error: Database not found at ${RELATE_DATABASE}" >&2
    echo "startRelate: Import SCIP data first using domains/scip-index-import/importScipIndexToRelate.sh" >&2
    exit 1
fi

# Create runtime logs directory
logs_directory="${RUNTIME_DIRECTORY}/logs"
mkdir -p "${logs_directory}"
relate_log_file="${logs_directory}/relate.log"

echo "startRelate: Starting Relate server in background"
echo "startRelate:   Database: ${RELATE_DATABASE}"
echo "startRelate:   HTTP:     http://${RELATE_HTTP_HOST}:${RELATE_HTTP_PORT}"
echo "startRelate:   Bolt:     bolt://${RELATE_HTTP_HOST}:${RELATE_BOLT_PORT}"
echo "startRelate:   Logs:     ${relate_log_file}"

# DO_NOT_TRACK=1 disables telemetry as documented at https://relatedb.ai/docs/reference/privacy-and-telemetry
DO_NOT_TRACK=1 "${relate_binary}" serve \
    --database "${RELATE_DATABASE}" \
    --host "${RELATE_HTTP_HOST}" \
    --http "${RELATE_HTTP_PORT}" \
    --bolt "${RELATE_BOLT_PORT}" >> "${relate_log_file}" 2>&1 &

relate_pid=$!
mkdir -p "${DATA_DIRECTORY}"
relate_pid_file="${DATA_DIRECTORY}/.relate.pid"
echo "${relate_pid}" > "${relate_pid_file}"

echo "startRelate: Server started (PID: ${relate_pid})"
echo "startRelate: To stop: source domains/relate-management/stopRelate.sh"
echo "startRelate: To monitor: tail -f ${relate_log_file}"
