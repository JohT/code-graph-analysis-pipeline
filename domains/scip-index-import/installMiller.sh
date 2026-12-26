#!/usr/bin/env bash

# Installs miller (mlr) command-line tool for RFC 4180 CSV/JSON/TSV processing. Downloads pre-built binary from GitHub releases into TOOLS_DIR/miller. Caches the downloaded tarball in SHARED_DOWNLOADS_DIRECTORY (default: ../downloads relative to cwd).

MILLER_VERSION=${MILLER_VERSION:-"6.24.0"} # Miller release version for RFC 4180 CSV processing
TOOLS_DIR=${TOOLS_DIR:-"./tools"} # Parent directory for miller installation
# Derive scripts directory from this script's location (domains/scip-index-import/ → repo root → scripts/)
SCRIPTS_DIR=${SCRIPTS_DIR:-$( CDPATH=. cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." >/dev/null && pwd -P )/scripts}
SHARED_DOWNLOADS_DIRECTORY=${SHARED_DOWNLOADS_DIRECTORY:-"$(dirname "$(pwd)")/downloads"}
export SHARED_DOWNLOADS_DIRECTORY

set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

usage() {
    cat << 'EOF'
Usage: installMiller.sh [--help]

Installs miller (mlr) for RFC 4180 CSV/JSON/TSV processing into TOOLS_DIR/miller.
If miller is already installed and working, exits successfully without re-downloading.

Environment variables:
  MILLER_VERSION              Miller release version (default: 6.23.1)
  TOOLS_DIR                   Parent directory for miller installation (default: ./tools)
  SHARED_DOWNLOADS_DIRECTORY  Shared download cache directory (default: ../downloads relative to cwd)

Examples:
  $ installMiller.sh
  $ MILLER_VERSION=6.22.0 TOOLS_DIR=/opt installMiller.sh
  $ installMiller.sh --help

Returns 0 on success, 1 if download/extraction/verification fails.
EOF
}

if [ "${1:-}" = "--help" ]; then
    usage
    exit 0
fi

MILLER_DIR="${TOOLS_DIR}/miller"
MILLER_BIN="${MILLER_DIR}/mlr"

# Detect operating system and CPU architecture
detect_platform() {
    local os arch
    case "$(uname -s)" in
        Linux)
            os="linux"
            ;;
        Darwin)
            os="darwin"
            ;;
        MINGW* | MSYS*)
            os="windows"
            ;;
        *)
            echo "installMiller: Unsupported OS: $(uname -s)" >&2
            return 1
            ;;
    esac

    case "$(uname -m)" in
        x86_64 | amd64)
            arch="amd64"
            ;;
        aarch64 | arm64)
            arch="arm64"
            ;;
        *)
            echo "installMiller: Unsupported architecture: $(uname -m)" >&2
            return 1
            ;;
    esac

    echo "${os}-${arch}"
}

# Downloads Miller's combined checksums file to a temp directory, extracts the hash for TARBALL,
# and verifies it against the downloaded tarball. Soft-fails on network/tool errors; hard-fails on mismatch.
verify_sha256_checksum() {
    local tarball_path="${1}"
    local checksums_url="https://github.com/johnkerl/miller/releases/download/v${MILLER_VERSION}/miller-${MILLER_VERSION}-checksums.txt"
    local verify_tmp_dir
    verify_tmp_dir=$(mktemp -d)
    # shellcheck disable=SC2064
    # Note: SC2064 is disabled intentionally. Variable expansion in trap must occur at trap set time,
    # not at trap execution time. This ensures the correct verify_tmp_dir is cleaned up.
    trap "rm -rf '${verify_tmp_dir}'" EXIT

    if ! curl -fsSL "${checksums_url}" -o "${verify_tmp_dir}/checksums.txt" 2>/dev/null; then
        echo "installMiller: Warning: Could not download checksums file. Skipping SHA256 verification." >&2
        return 0
    fi

    local expected_sha256
    expected_sha256=$(grep -F "${TARBALL}" "${verify_tmp_dir}/checksums.txt" | awk '{print $1}' || true)
    if [ -z "${expected_sha256}" ]; then
        echo "installMiller: Warning: SHA256 not found for ${TARBALL}. Skipping verification." >&2
        return 0
    fi

    local actual_sha256=""
    if command -v shasum >/dev/null 2>&1; then
        actual_sha256=$(shasum -a 256 "${tarball_path}" | awk '{print $1}')
    elif command -v sha256sum >/dev/null 2>&1; then
        actual_sha256=$(sha256sum "${tarball_path}" | awk '{print $1}')
    fi
    if [ -z "${actual_sha256}" ]; then
        echo "installMiller: Warning: No SHA256 tool found (shasum/sha256sum). Skipping verification." >&2
        return 0
    fi
    if [ "${actual_sha256}" != "${expected_sha256}" ]; then
        rm -f "${tarball_path}"
        echo "installMiller: Error: SHA256 mismatch for ${TARBALL}. Removing cached file." >&2
        return 1
    fi
    echo "installMiller: SHA256 verified."
}

# Check if miller is already installed and working
if [ -f "${MILLER_BIN}" ] && "${MILLER_BIN}" --version >/dev/null 2>&1; then
    echo "installMiller: Miller already installed at ${MILLER_BIN}"
    exit 0
fi

# Detect platform
platform=$(detect_platform)
echo "installMiller: Detected platform: ${platform}"

# Construct download URL for GitHub release
TARBALL="miller-${MILLER_VERSION}-${platform}.tar.gz"
DOWNLOAD_URL="https://github.com/johnkerl/miller/releases/download/v${MILLER_VERSION}/${TARBALL}"

# Create miller directory
mkdir -p "${MILLER_DIR}"

# Download miller tarball (cached in SHARED_DOWNLOADS_DIRECTORY)
echo "installMiller: Downloading miller..."
"${SCRIPTS_DIR}/download.sh" --url "${DOWNLOAD_URL}"
tar_path="${SHARED_DOWNLOADS_DIRECTORY}/${TARBALL}"
verify_sha256_checksum "${tar_path}"

# Extract binary from tarball
# Miller releases package the binary at the root level of the archive
echo "installMiller: Extracting miller binary..."
if ! tar -xzf "${tar_path}" -C "${MILLER_DIR}" "mlr" 2>/dev/null; then
    # Fallback: extract everything to temp dir and find mlr
    extract_dir=$(mktemp -d)
    tar -xzf "${tar_path}" -C "${extract_dir}"
    if ! find "${extract_dir}" -maxdepth 2 -name "mlr" -type f -print -quit | xargs -I {} cp {} "${MILLER_BIN}"; then
        rm -rf "${extract_dir}"
        echo "installMiller: Could not locate mlr binary in tarball" >&2
        exit 1
    fi
    rm -rf "${extract_dir}"
fi

# Make binary executable
chmod +x "${MILLER_BIN}"

# Verify successful installation
if ! "${MILLER_BIN}" --version >/dev/null 2>&1; then
    echo "installMiller: Failed to verify miller installation" >&2
    exit 1
fi

echo "installMiller: Successfully installed miller at ${MILLER_BIN}"
"${MILLER_BIN}" --version
