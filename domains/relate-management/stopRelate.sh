#!/usr/bin/env bash

# Stops the background Relate Graph Database server started by startRelate.sh.
# Reads the PID from data/.relate.pid, sends SIGTERM, and waits up to 5 seconds.
# Force-kills with SIGKILL if the process does not stop gracefully.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

# Overrideable defaults
DATA_DIRECTORY=${DATA_DIRECTORY:-"$(pwd -P)/data"}

relate_pid_file="${DATA_DIRECTORY}/.relate.pid"

# Queries use the CLI again when no server is running
export RELATE_QUERY_INTERFACE="CLI"
unset RELATE_BOLT_URI

if [ ! -f "${relate_pid_file}" ]; then
    echo "stopRelate: No running Relate server found (PID file not found at ${relate_pid_file})"
    return 0 2>/dev/null || exit 0
fi

relate_pid=$(cat "${relate_pid_file}" 2>/dev/null || true)

if [ -z "${relate_pid}" ]; then
    echo "stopRelate: PID file exists but is empty: ${relate_pid_file}" >&2
    rm -f "${relate_pid_file}"
    return 0 2>/dev/null || exit 0
fi

if ! kill -0 "${relate_pid}" 2>/dev/null; then
    echo "stopRelate: Process ${relate_pid} is not running (stale PID file)"
    rm -f "${relate_pid_file}"
    return 0 2>/dev/null || exit 0
fi

echo "stopRelate: Stopping Relate server (PID: ${relate_pid})..."
kill -TERM "${relate_pid}" 2>/dev/null || true

# Wait up to 5 seconds for graceful shutdown
count=0
while kill -0 "${relate_pid}" 2>/dev/null && [ "${count}" -lt 50 ]; do
    sleep 0.1
    count=$((count + 1))
done

if kill -0 "${relate_pid}" 2>/dev/null; then
    echo "stopRelate: Process did not stop — force-killing (PID: ${relate_pid})"
    kill -KILL "${relate_pid}" 2>/dev/null || true
fi

rm -f "${relate_pid_file}"
echo "stopRelate: Relate server stopped"
