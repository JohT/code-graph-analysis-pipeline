#!/usr/bin/env bash

# Stops the background Relate Graph Database server.

# Note: Finds and stops the Relate server started by startRelate.sh.
# Note: Defaults to relate-scip.db in the data directory.

# Fail on any error
set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

# Overrideable Defaults
DATA_DIRECTORY=${DATA_DIRECTORY:-"$( pwd -P )/data"}

# PID file location
relate_pid_file="${DATA_DIRECTORY}/.relate.pid"

# Check if PID file exists
if [ ! -f "${relate_pid_file}" ]; then
    echo "stopRelate: No running Relate server found (PID file not found at ${relate_pid_file})" >&2
    exit 1
fi

# Read PID from file
relate_pid=$(cat "${relate_pid_file}" 2>/dev/null || true)

# Validate PID
if [ -z "${relate_pid}" ]; then
    echo "stopRelate: PID file exists but is empty: ${relate_pid_file}" >&2
    rm -f "${relate_pid_file}"
    exit 1
fi

# Check if process is running
if ! kill -0 "${relate_pid}" 2>/dev/null; then
    echo "stopRelate: Process ${relate_pid} is not running" >&2
    echo "stopRelate: Cleaning up stale PID file: ${relate_pid_file}"
    rm -f "${relate_pid_file}"
    exit 1
fi

# Stop the process gracefully with SIGTERM
echo "stopRelate: Stopping Relate server (PID: ${relate_pid})"
kill -TERM "${relate_pid}" 2>/dev/null || true

# Wait for process to exit (up to 5 seconds)
count=0
while kill -0 "${relate_pid}" 2>/dev/null && [ ${count} -lt 50 ]; do
    sleep 0.1
    count=$((count + 1))
done

# Force kill if still running
if kill -0 "${relate_pid}" 2>/dev/null; then
    echo "stopRelate: Process did not stop, force killing with SIGKILL (PID: ${relate_pid})"
    kill -KILL "${relate_pid}" 2>/dev/null || true
fi

# Clean up PID file
rm -f "${relate_pid_file}"

echo "stopRelate: Relate server stopped successfully"
