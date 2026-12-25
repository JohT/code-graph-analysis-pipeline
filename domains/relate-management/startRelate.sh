#!/usr/bin/env bash

# Starts the Relate Graph Database server (HTTP and Bolt protocols) in the background.
# Writes the server PID to data/.relate.pid for use by stopRelate.sh.
# Returns when the server answers queries. An already running server is reused.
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
RELATE_HTTP_PORT=${RELATE_HTTP_PORT:-"7691"}
RELATE_BOLT_PORT=${RELATE_BOLT_PORT:-"7692"}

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

relate_pid_file="${DATA_DIRECTORY}/.relate.pid"

if [ -f "${relate_pid_file}" ] && kill -0 "$(cat "${relate_pid_file}")" 2>/dev/null; then
    relate_pid=$(cat "${relate_pid_file}")
    echo "startRelate: Server is already running (PID: ${relate_pid})"
else
    # Fail early if another process (e.g. Neo4j Bolt on 7687 or another Relate workspace) uses the ports
    for relate_port in "${RELATE_HTTP_PORT}" "${RELATE_BOLT_PORT}"; do
        if (echo >"/dev/tcp/${RELATE_HTTP_HOST}/${relate_port}") 2>/dev/null; then
            echo "startRelate: Error: Port ${relate_port} is already in use. Stop the process listening on it first." >&2
            exit 1
        fi
    done

    # Create runtime logs directory
    logs_directory="${RUNTIME_DIRECTORY}/logs"
    mkdir -p "${logs_directory}" "${DATA_DIRECTORY}"
    relate_log_file="${logs_directory}/relate.log"

    echo "startRelate: Starting Relate server in background"
    echo "startRelate:   Database: ${RELATE_DATABASE}"
    echo "startRelate:   HTTP:     http://${RELATE_HTTP_HOST}:${RELATE_HTTP_PORT}"
    echo "startRelate:   Bolt:     bolt://${RELATE_HTTP_HOST}:${RELATE_BOLT_PORT}"
    echo "startRelate:   Logs:     ${relate_log_file}"

    # DO_NOT_TRACK=1 disables telemetry as documented at https://relatedb.ai/docs/reference/privacy-and-telemetry
    # --query-timeout-secs 0 disables the default 30 seconds limit, which long running analysis queries may exceed.
    DO_NOT_TRACK=1 "${relate_binary}" serve \
        --database "${RELATE_DATABASE}" \
        --host "${RELATE_HTTP_HOST}" \
        --http "${RELATE_HTTP_PORT}" \
        --bolt "${RELATE_BOLT_PORT}" \
        --query-timeout-secs 0 >> "${relate_log_file}" 2>&1 &

    relate_pid=$!
    echo "${relate_pid}" > "${relate_pid_file}"

    # Wait until the server answers. The discovery document at "/" is public, so no credentials are needed here.
    # Credentials are not sent: the auth token file may not exist yet during the first start.
    relate_startup_attempts=0
    until curl --silent --fail --output /dev/null "http://${RELATE_HTTP_HOST}:${RELATE_HTTP_PORT}/"; do
        relate_startup_attempts=$((relate_startup_attempts + 1))
        if ! kill -0 "${relate_pid}" 2>/dev/null || [ "${relate_startup_attempts}" -ge 60 ]; then
            echo "startRelate: Error: Server did not become ready. Last log lines of ${relate_log_file}:" >&2
            tail -n 10 "${relate_log_file}" >&2
            kill "${relate_pid}" 2>/dev/null || true
            rm -f "${relate_pid_file}"
            exit 1
        fi
        sleep 0.5
    done
fi

# The running server locks the database, so queries need to use HTTP from now on
export RELATE_QUERY_INTERFACE="HTTP"

# Export bolt URI for downstream scripts (e.g. Python reports connecting via Neo4j driver)
export RELATE_BOLT_URI="bolt://${RELATE_HTTP_HOST}:${RELATE_BOLT_PORT}" # Bolt URI for the running Relate server
export RELATE_HTTP_HOST  # HTTP host for the running Relate server (used by executeQuery.sh in Relate mode)
export RELATE_HTTP_PORT  # HTTP port for the running Relate server (used by executeQuery.sh in Relate mode)

echo "startRelate: Server ready (PID: ${relate_pid})"
echo "startRelate:   RELATE_BOLT_URI=${RELATE_BOLT_URI}"
echo "startRelate:   RELATE_QUERY_INTERFACE=${RELATE_QUERY_INTERFACE}"
echo "startRelate: To stop: source domains/relate-management/stopRelate.sh"
echo "startRelate: To monitor: tail -f ${RUNTIME_DIRECTORY}/logs/relate.log"
