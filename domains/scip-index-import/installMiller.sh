#!/usr/bin/env bash

# Installs miller (mlr) command-line tool for RFC 4180 CSV/JSON/TSV processing. Downloads pre-built binary from GitHub releases into TOOLS_DIR/miller.

MILLER_VERSION=${MILLER_VERSION:-"6.24.0"} # Miller release version for RFC 4180 CSV processing
TOOLS_DIR=${TOOLS_DIR:-"./tools"} # Parent directory for miller installation

set -o errexit -o pipefail -o nounset
IFS=$'\n\t'

usage() {
    cat << 'EOF'
Usage: installMiller.sh [--help]

Installs miller (mlr) for RFC 4180 CSV/JSON/TSV processing into TOOLS_DIR/miller.
If miller is already installed and working, exits successfully without re-downloading.

Environment variables:
  MILLER_VERSION    Miller release version (default: 6.23.1)
  TOOLS_DIR         Parent directory for miller installation (default: ./tools)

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

# Download miller tarball
echo "installMiller: Downloading miller from GitHub..."
tar_path="/tmp/${TARBALL}"

if ! curl -fsSL "${DOWNLOAD_URL}" -o "${tar_path}"; then
    echo "installMiller: Failed to download ${TARBALL}" >&2
    exit 1
fi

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
