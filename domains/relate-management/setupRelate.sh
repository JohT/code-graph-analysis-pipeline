#!/usr/bin/env bash

# Installs (downloads, extracts) a local Relate Graph Database (https://relatedb.ai).
# Exports RELATE_BIN pointing to the installed binary for use by downstream scripts.
# Skips download when the installation directory already exists.
# The downloaded binary is verified against a pinned SHA-256 checksum (override with RELATE_SHA256).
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

# Prints the expected SHA-256 checksum of the given release asset for RELATE_VERSION, or nothing if unknown.
# The values come from the SHA256SUMS file of the release. Renovate updates tag and checksum together.
pinned_relate_sha256() {
    case "v${RELATE_VERSION}:${1}" in
        "v1.7.0:relate-linux-amd64") echo "9568b11f59f7755b77d0d4cb631d221cddedec65c47a3e3d287fa5d2dd5ca1e1" ;;
        "v1.7.0:relate-linux-arm64") echo "92b8f4236cc878a214eee591e9c483e9b78ca74d15d32ebbe9e27c11af8c7024" ;;
        "v1.7.0:relate-darwin-amd64") echo "fa01412d6524acc169e27fb84218f34cb5949743160132ba0377b6453f7d93e9" ;;
        "v1.7.0:relate-darwin-arm64") echo "6b2b679be2b312a7fa4dfc46235c16465b40defa73092891baffd0e6e921f378" ;;
        "v1.7.0:relate-windows-amd64.exe") echo "a40512a473d43cd35ca2cc39ee54ab28f95a3a7037e2be53c1b9dd6875bfd7f1" ;;
    esac
}

# Fails (and removes the file) if the SHA-256 checksum of the given file doesn't match the expected one.
# Parameters: <file> <expected-sha256>
verify_relate_checksum() {
    local file_path="${1}"
    local expected_sha256="${2}"
    local actual_sha256

    if command -v shasum >/dev/null 2>&1; then
        actual_sha256=$(shasum -a 256 "${file_path}" | awk '{print $1}')
    elif command -v sha256sum >/dev/null 2>&1; then
        actual_sha256=$(sha256sum "${file_path}" | awk '{print $1}')
    else
        echo "setupRelate: Error: Neither shasum nor sha256sum found. Cannot verify ${file_path}." >&2
        return 1
    fi

    if [ "${actual_sha256}" != "${expected_sha256}" ]; then
        echo "setupRelate: Error: SHA-256 mismatch for ${file_path}. Expected ${expected_sha256}, got ${actual_sha256}. Removing it." >&2
        rm -f "${file_path}"
        return 1
    fi
    echo "setupRelate: SHA-256 checksum verified"
}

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
        echo "relate-windows-amd64.exe"
    elif [ "$(uname -s)" = "Darwin" ]; then
        echo "relate-darwin-${arch}"
    else
        echo "relate-linux-${arch}"
    fi
}

# Download and install Relate binary
if [ ! -d "${RELATE_INSTALLATION_DIRECTORY}" ]; then
    local_binary_filename=$(detect_relate_binary_filename)

    expected_sha256="${RELATE_SHA256:-$(pinned_relate_sha256 "${local_binary_filename}")}"
    if [ -z "${expected_sha256}" ]; then
        echo "setupRelate: Error: No pinned SHA-256 checksum for Relate ${RELATE_VERSION} (${local_binary_filename})." >&2
        echo "setupRelate: Set RELATE_SHA256 to the value listed in the SHA256SUMS file of that release." >&2
        exit 1
    fi

    echo "setupRelate: Downloading Relate ${RELATE_VERSION} (${local_binary_filename})..."

    # The release asset names contain no version. It is added to the cached file name so that
    # a version change never reuses an older download.
    downloaded_binary_filename="relate-${RELATE_VERSION}-${local_binary_filename#relate-}"

    # shellcheck disable=SC1091
    source "${SCRIPTS_DIR}/download.sh" --url "https://github.com/relatedb/relate/releases/download/v${RELATE_VERSION}/${local_binary_filename}" --filename "${downloaded_binary_filename}"

    verify_relate_checksum "${SHARED_DOWNLOADS_DIRECTORY}/${downloaded_binary_filename}" "${expected_sha256}"

    mkdir -p "${RELATE_INSTALLATION_DIRECTORY}"

    if isWindows; then
        cp "${SHARED_DOWNLOADS_DIRECTORY}/${downloaded_binary_filename}" "${RELATE_INSTALLATION_DIRECTORY}/relate.exe"
        chmod +x "${RELATE_INSTALLATION_DIRECTORY}/relate.exe" || true
        installed_binary="${RELATE_INSTALLATION_DIRECTORY}/relate.exe"
    else
        cp "${SHARED_DOWNLOADS_DIRECTORY}/${downloaded_binary_filename}" "${RELATE_INSTALLATION_DIRECTORY}/relate"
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
