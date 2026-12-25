#!/usr/bin/env bash

# Installs (downloads, extracts) a local Relate Graph Database (https://relatedb.ai).
# Exports RELATE_BIN pointing to the installed binary for use by downstream scripts.
# Skips download when the installation directory already exists.
# Requires download.sh, operatingSystemFunctions.sh.

# Fail on any error ("-e" = exit on first error, "-o pipefail" exit on errors within piped commands)
# Treat unbound variables as errors ("nounset")
set -o errexit -o pipefail -o nounset

# Set safe word-splitting
IFS=$'\n\t'

# Overrideable defaults
RELATE_VERSION=${RELATE_VERSION:-"1.7.0"}
TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"}
SHARED_DOWNLOADS_DIRECTORY="${SHARED_DOWNLOADS_DIRECTORY:-$(dirname "$(pwd)")/downloads}"

## Get this domain directory if not already set
# CDPATH reduces the scope of cd to prevent unintended directory changes.
# shellcheck disable=SC2164
RELATE_MANAGEMENT_DIR=${RELATE_MANAGEMENT_DIR:-$(CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd -P)}
SCRIPTS_DIR=${SCRIPTS_DIR:-"${RELATE_MANAGEMENT_DIR}/../../scripts"}
echo "setupRelate: SCRIPTS_DIR=${SCRIPTS_DIR}"

readonly RELATE_INSTALLATION_NAME="relate-${RELATE_VERSION}"
readonly RELATE_INSTALLATION_DIRECTORY="${TOOLS_DIRECTORY}/${RELATE_INSTALLATION_NAME}"

# Source operatingSystemFunctions.sh for isWindows() and related helpers
# shellcheck disable=SC1091
source "${SCRIPTS_DIR}/operatingSystemFunctions.sh"

# Validate and create required directories
if [ -z "${TOOLS_DIRECTORY}" ]; then
    echo "setupRelate: Error: TOOLS_DIRECTORY is not set." >&2
    exit 1
fi
mkdir -p "${TOOLS_DIRECTORY}"

if [ -z "${SHARED_DOWNLOADS_DIRECTORY}" ]; then
    echo "setupRelate: Error: SHARED_DOWNLOADS_DIRECTORY is not set." >&2
    exit 1
fi
mkdir -p "${SHARED_DOWNLOADS_DIRECTORY}"

# Returns the platform-specific binary filename to download
detect_relate_binary_filename() {
    local arch
    case "$(uname -m)" in
        arm64|aarch64) arch="arm64" ;;
        x86_64|amd64)  arch="amd64" ;;
        *)
            echo "setupRelate: Error: Unsupported architecture $(uname -m)" >&2
            return 1
            ;;
    esac

    if isWindows; then
        echo "relate-${RELATE_VERSION}-windows-x86_64.exe"
    elif [ "$(uname -s)" = "Darwin" ]; then
        echo "relate-darwin-${arch}"
    else
        echo "relate-linux-${arch}"
    fi
}

# Download and install Relate binary
if [ ! -d "${RELATE_INSTALLATION_DIRECTORY}" ]; then
    local_binary_filename=$(detect_relate_binary_filename)
    echo "setupRelate: Downloading Relate ${RELATE_VERSION} (${local_binary_filename})..."

    # shellcheck disable=SC1091
    source "${SCRIPTS_DIR}/download.sh" --url "https://github.com/relatedb/relate/releases/download/v${RELATE_VERSION}/${local_binary_filename}"

    mkdir -p "${RELATE_INSTALLATION_DIRECTORY}"

    if isWindows; then
        cp "${SHARED_DOWNLOADS_DIRECTORY}/${local_binary_filename}" "${RELATE_INSTALLATION_DIRECTORY}/relate.exe"
        chmod +x "${RELATE_INSTALLATION_DIRECTORY}/relate.exe" || true
        installed_binary="${RELATE_INSTALLATION_DIRECTORY}/relate.exe"
    else
        cp "${SHARED_DOWNLOADS_DIRECTORY}/${local_binary_filename}" "${RELATE_INSTALLATION_DIRECTORY}/relate"
        chmod +x "${RELATE_INSTALLATION_DIRECTORY}/relate"
        installed_binary="${RELATE_INSTALLATION_DIRECTORY}/relate"
    fi

    if [ ! -f "${installed_binary}" ]; then
        echo "setupRelate: Error: Installation failed — binary not found at ${installed_binary}" >&2
        exit 1
    fi
    echo "setupRelate: Installed ${RELATE_INSTALLATION_NAME} successfully"
else
    echo "setupRelate: ${RELATE_INSTALLATION_NAME} already installed — skipping download"
    if isWindows; then
        installed_binary="${RELATE_INSTALLATION_DIRECTORY}/relate.exe"
    else
        installed_binary="${RELATE_INSTALLATION_DIRECTORY}/relate"
    fi
fi

# Export RELATE_BIN for use by downstream scripts
export RELATE_BIN="${installed_binary}"
echo "setupRelate: RELATE_BIN=${RELATE_BIN}"
