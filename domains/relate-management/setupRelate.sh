#!/usr/bin/env bash

# Installs (download, extract) a local Relate Graph Database (https://relatedb.ai/).

# Requires download.sh, operatingSystemFunctions.sh

# Fail on any error ("-e" = exit on first error, "-o pipefail" exist on errors within piped commands)
set -o errexit -o pipefail

RELATE_VERSION=${RELATE_VERSION:-"1.6.0"}

TOOLS_DIRECTORY=${TOOLS_DIRECTORY:-"tools"} # Get the tools directory (defaults to "tools")
SHARED_DOWNLOADS_DIRECTORY="${SHARED_DOWNLOADS_DIRECTORY:-$(dirname "$( pwd )")/downloads}"

# Internal constants
RELATE_INSTALLATION_NAME="relate-${RELATE_VERSION}"
RELATE_INSTALLATION_DIRECTORY="${TOOLS_DIRECTORY}/${RELATE_INSTALLATION_NAME}"

## Get this domain directory if not already set
# Even if $BASH_SOURCE is made for Bourne-like shells it is also supported by others and therefore here the preferred solution.
# CDPATH reduces the scope of the cd command to potentially prevent unintended directory changes.
# This way non-standard tools like readlink aren't needed.
RELATE_MANAGEMENT_DIR=${RELATE_MANAGEMENT_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd -P )} # Domain directory containing the relate management scripts
SCRIPTS_DIR=${SCRIPTS_DIR:-"${RELATE_MANAGEMENT_DIR}/../../scripts"} # Repository directory containing the shared shell scripts
echo "setupRelate: SCRIPTS_DIR=$SCRIPTS_DIR"

# Check if TOOLS_DIRECTORY variable is set
if [ -z "${TOOLS_DIRECTORY}" ]; then
    echo "setupRelate: Error: Requires variable TOOLS_DIRECTORY to be set. If it is the current directory, then use a dot to reflect that."
    exit 1
else
    # Create tools directory if it doesn't exists
    echo "setupRelate: Creating tools directory <${TOOLS_DIRECTORY}> if necessary"
    mkdir -p "${TOOLS_DIRECTORY}"
fi

# Check if SHARED_DOWNLOADS_DIRECTORY variable is set
if [ -z "${SHARED_DOWNLOADS_DIRECTORY}" ]; then
    echo "setupRelate: Error: Requires variable SHARED_DOWNLOADS_DIRECTORY to be set. If it is the current directory, then use a dot to reflect that."
    exit 1
else
    # Create shared downloads directory if it doesn't exists
    echo "setupRelate: Creating shared downloads directory <${SHARED_DOWNLOADS_DIRECTORY}> if necessary"
    mkdir -p "${SHARED_DOWNLOADS_DIRECTORY}"
fi

# Include operation system function to for example detect Windows.
source "${SCRIPTS_DIR}/operatingSystemFunctions.sh"

# Detect system binary to download
detect_relate_binary() {
    local arch

    # Detect architecture
    if [[ $(uname -m) == "arm64" ]] || [[ $(uname -m) == "aarch64" ]]; then
        arch="arm64"
    elif [[ $(uname -m) == "x86_64" ]] || [[ $(uname -m) == "amd64" ]]; then
        arch="amd64"
    else
        echo "setupRelate: Error: Unsupported architecture $(uname -m)" >&2
        return 1
    fi

    # Detect OS and select binary
    if isWindows; then
        echo "relate-${RELATE_VERSION}-windows-x86_64.exe"
    elif [[ $(uname -s) == "Darwin" ]]; then
        echo "relate-darwin-${arch}"
    else
        echo "relate-linux-${arch}"
    fi
}

# Download and extract Relate
if [ ! -d "${RELATE_INSTALLATION_DIRECTORY}" ] ; then

    relateDownloadFileName=$(detect_relate_binary) || exit 1
    echo "setupRelate: Downloading Relate binary ${relateDownloadFileName}"

    source "${SCRIPTS_DIR}/download.sh" --url "https://github.com/relatedb/relate/releases/download/v${RELATE_VERSION}/${relateDownloadFileName}" || exit 1

    # Create installation directory and move binary into it
    mkdir -p "${RELATE_INSTALLATION_DIRECTORY}"

    if isWindows; then
        # For Windows, copy the executable directly
        cp "${SHARED_DOWNLOADS_DIRECTORY}/${relateDownloadFileName}" "${RELATE_INSTALLATION_DIRECTORY}/relate.exe"
        chmod +x "${RELATE_INSTALLATION_DIRECTORY}/relate.exe" || true
    else
        # For Unix-like systems, copy and make executable
        cp "${SHARED_DOWNLOADS_DIRECTORY}/${relateDownloadFileName}" "${RELATE_INSTALLATION_DIRECTORY}/relate"
        chmod +x "${RELATE_INSTALLATION_DIRECTORY}/relate"
    fi

    # Fail if Relate hadn't been installed successfully
    if isWindows; then
        if [ ! -f "${RELATE_INSTALLATION_DIRECTORY}/relate.exe" ] ; then
            echo "setupRelate: Error: Failed to install relate.exe into ${RELATE_INSTALLATION_DIRECTORY}"
            exit 1
        fi
    else
        if [ ! -f "${RELATE_INSTALLATION_DIRECTORY}/relate" ] ; then
            echo "setupRelate: Error: Failed to install Relate into ${RELATE_INSTALLATION_DIRECTORY}"
            exit 1
        fi
    fi

    echo "setupRelate: Installed successfully"
else
    echo "setupRelate: ${RELATE_INSTALLATION_NAME} already installed"
fi

# Export RELATE_BIN for use by downstream scripts (e.g., enrichScipDataInRelate.sh)
if isWindows; then
    export RELATE_BIN="${RELATE_INSTALLATION_DIRECTORY}/relate.exe"
else
    export RELATE_BIN="${RELATE_INSTALLATION_DIRECTORY}/relate"
fi

echo "setupRelate: RELATE_BIN=${RELATE_BIN}"
