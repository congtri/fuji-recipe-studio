#!/bin/bash
# Installs the proprietary Fujifilm Camera Control SDK runtime needed to build
# Fuji Recipe Studio. The SDK is not committed to this repository; the user
# downloads it from Fujifilm under Fujifilm's End User License Agreement.
set -euo pipefail

SDK_PAGE_URL="https://www.fujifilm-x.com/vi-vn/camera-control-sdk/"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_ROOT="$REPO_ROOT/FujifilmSDK"
MACOS_SDK_ROOT="$INSTALL_ROOT/REDISTRIBUTABLES/macOS"

usage() {
    cat <<EOF
Usage: $0 [path/to/SDK.zip | path/to/extracted/SDK/folder]

The Fujifilm Camera Control SDK is proprietary and is not included in this
repository. Download it from:
  $SDK_PAGE_URL

On that page choose "For Individuals", read and accept the End User License
Agreement, then download the SDK zip.

Then run this script again, passing the downloaded zip or the folder where
you extracted it. With no argument, the script opens the Fujifilm page, waits
for you to download the SDK, and looks for it in ~/Downloads.

Examples:
  $0 ~/Downloads/SDK13410.zip
  $0 ~/Downloads/SDK13410
EOF
}

remove_tree() {
    local path="$1"
    if [ -e "$path" ]; then
        # SDK bundles may be read-only; restore write permission before removal.
        chmod -R u+w "$path" 2>/dev/null || true
        rm -rf "$path"
    fi
}

is_valid_runtime() {
    local dir="$1"
    [ -n "$dir" ] &&
        [ -d "$dir/XAPI.bundle" ] &&
        [ -f "$dir/FTLPTP.dylib" ] &&
        [ -f "$dir/FTLPTPIP.dylib" ] &&
        [ -f "$dir/XSDK.DAT" ] &&
        [ -n "$(find "$dir" -maxdepth 1 -type d -name 'FF*API.bundle' -print -quit)" ]
}

find_sdk_runtime_in() {
    local base="$1"
    find "$base" -type d -path '*/REDISTRIBUTABLES/macOS/SDK_*' -prune -print 2>/dev/null | sort -V | tail -1
}

installed_sdk_dir() {
    local dir=""
    if [ -d "$MACOS_SDK_ROOT" ]; then
        while IFS= read -r candidate; do
            [ -n "$candidate" ] || continue
            dir="$candidate"
        done < <(find "$MACOS_SDK_ROOT" -maxdepth 1 -mindepth 1 -type d -name 'SDK_*' 2>/dev/null | sort -V)
    fi
    [ -n "$dir" ] || return 1
    printf '%s\n' "$dir"
}

find_latest_download() {
    local downloads="$HOME/Downloads"
    [ -d "$downloads" ] || return 1

    local zip=""
    zip="$(find "$downloads" -maxdepth 2 -type f \
        \( -iname 'SDK*.zip' -o -iname '*camera*control*sdk*.zip' -o -iname '*fujifilm*sdk*.zip' \) \
        -exec stat -f '%m %N' {} \; 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2- || true)"
    if [ -n "$zip" ]; then
        printf '%s\n' "$zip"
        return 0
    fi

    find "$downloads" -maxdepth 5 -type d -path '*/REDISTRIBUTABLES/macOS/SDK_*' -prune -print 2>/dev/null | sort | tail -1
}

expand_path() {
    local path="$1"
    if [ "${path#\~}" != "$path" ]; then
        path="$HOME${path#\~}"
    fi
    printf '%s\n' "$path"
}

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    usage
    exit 0
fi

EXISTING="$(installed_sdk_dir || true)"
HAD_EXISTING=0
if is_valid_runtime "$EXISTING"; then
    HAD_EXISTING=1
fi
if [ "$#" -eq 0 ] && [ "$HAD_EXISTING" -eq 1 ]; then
    echo "Fujifilm SDK runtime is already installed at:"
    echo "  ${EXISTING#"$REPO_ROOT"/}"
    echo "Pass a newer zip/folder to replace it, then clean the Xcode build folder."
    exit 0
fi

INPUT="${1:-}"
if [ -z "$INPUT" ]; then
    if [ ! -t 0 ]; then
        echo "error: Fujifilm Camera Control SDK is not installed." >&2
        echo "Download it from $SDK_PAGE_URL and pass the zip/folder to this script." >&2
        usage >&2
        exit 1
    fi

    cat <<EOF
Fujifilm Camera Control SDK is required to build Fuji Recipe Studio.
It is not stored in this repository because it is governed by Fujifilm's
End User License Agreement.

1. On the Fujifilm page that will open, choose "For Individuals".
2. Read and accept the End User License Agreement, then download the SDK zip.
3. Come back here when the download has finished.

If your browser does not open automatically, visit:
  $SDK_PAGE_URL

EOF
    if command -v open >/dev/null 2>&1; then
        open "$SDK_PAGE_URL" >/dev/null 2>&1 || true
    fi
    read -r -p "Path to the downloaded zip or extracted folder (leave empty to search ~/Downloads): " INPUT
    INPUT="$(expand_path "$INPUT")"
    if [ -z "$INPUT" ]; then
        INPUT="$(find_latest_download || true)"
        if [ -z "$INPUT" ]; then
            echo "error: Could not find a downloaded SDK zip or extracted folder in ~/Downloads." >&2
            echo "Download it from $SDK_PAGE_URL and pass its path to this script." >&2
            exit 1
        fi
        echo "Found: $INPUT"
    fi
else
    INPUT="$(expand_path "$INPUT")"
fi

if [ ! -e "$INPUT" ]; then
    echo "error: Path does not exist: $INPUT" >&2
    echo "Download the SDK from $SDK_PAGE_URL and pass the downloaded zip or extracted folder." >&2
    exit 1
fi

TMP_DIR=""
STAGE_DIR=""
cleanup() {
    if [ -n "$TMP_DIR" ] && [ -d "$TMP_DIR" ]; then
        remove_tree "$TMP_DIR"
    fi
    if [ -n "$STAGE_DIR" ] && [ -e "$STAGE_DIR" ]; then
        remove_tree "$STAGE_DIR"
    fi
}
trap cleanup EXIT

SDK_SOURCE=""
if [ -d "$INPUT" ]; then
    if is_valid_runtime "$INPUT" && [[ "$(basename "$INPUT")" == SDK_* ]]; then
        SDK_SOURCE="$INPUT"
    else
        SDK_SOURCE="$(find_sdk_runtime_in "$INPUT" || true)"
    fi
elif [ -f "$INPUT" ]; then
    if ! unzip -Z1 "$INPUT" >/dev/null 2>&1; then
        echo "error: $INPUT is not a readable zip archive." >&2
        echo "Pass the SDK zip downloaded from Fujifilm or the folder where you extracted it." >&2
        exit 1
    fi

    TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fuji-sdk.XXXXXX")"
    ENTRIES="$(unzip -Z1 "$INPUT")"

    EXTRACT_PREFIX="$(printf '%s\n' "$ENTRIES" \
        | grep -E '(^|/)REDISTRIBUTABLES/macOS/SDK_[^/]+/' \
        | head -1 \
        | sed -E 's#(^|.*/)(REDISTRIBUTABLES/macOS/SDK_[^/]+/).*#\1\2#' || true)"
    if [ -z "$EXTRACT_PREFIX" ]; then
        EXTRACT_PREFIX="$(printf '%s\n' "$ENTRIES" \
            | grep -E '(^|/)SDK_[^/]+/' \
            | head -1 \
            | sed -E 's#(^|.*/)(SDK_[^/]+/).*#\1\2#' || true)"
    fi

    if [ -n "$EXTRACT_PREFIX" ]; then
        unzip -q "$INPUT" "${EXTRACT_PREFIX}*" -d "$TMP_DIR"
    else
        unzip -q "$INPUT" -d "$TMP_DIR"
    fi
    SDK_SOURCE="$(find_sdk_runtime_in "$TMP_DIR" || true)"
    if ! is_valid_runtime "$SDK_SOURCE"; then
        # Standalone macOS runtime archives extract directly to SDK_<version>/.
        while IFS= read -r candidate; do
            if is_valid_runtime "$candidate"; then
                SDK_SOURCE="$candidate"
            fi
        done < <(find "$TMP_DIR" -maxdepth 3 -type d -name 'SDK_*' -prune 2>/dev/null | sort -V)
    fi
else
    echo "error: $INPUT is neither a zip file nor a folder." >&2
    exit 1
fi

if ! is_valid_runtime "$SDK_SOURCE"; then
    echo "error: Could not find a complete macOS SDK runtime in: $INPUT" >&2
    echo "Expected REDISTRIBUTABLES/macOS/SDK_<version>/ containing XAPI.bundle," >&2
    echo "FTLPTP.dylib, FTLPTPIP.dylib, XSDK.DAT and FF*API.bundle." >&2
    exit 1
fi

SDK_NAME="$(basename "$SDK_SOURCE")"
mkdir -p "$MACOS_SDK_ROOT"

# Keep only the runtime that is being installed so builds never pick a stale
# or partially extracted version.
for old in "$MACOS_SDK_ROOT"/SDK_*; do
    if [ -d "$old" ]; then
        remove_tree "$old"
    fi
done

STAGE_DIR="$MACOS_SDK_ROOT/.installing-$SDK_NAME-$$"
remove_tree "$STAGE_DIR"
mkdir -p "$STAGE_DIR"
ditto "$SDK_SOURCE" "$STAGE_DIR"
mv "$STAGE_DIR" "$MACOS_SDK_ROOT/$SDK_NAME"
STAGE_DIR=""

if ! is_valid_runtime "$MACOS_SDK_ROOT/$SDK_NAME"; then
    echo "error: SDK install verification failed for $MACOS_SDK_ROOT/$SDK_NAME" >&2
    exit 1
fi

echo "Installed Fujifilm Camera Control SDK runtime ($SDK_NAME):"
echo "  ${MACOS_SDK_ROOT#"$REPO_ROOT"/}/$SDK_NAME"
if [ "$HAD_EXISTING" -eq 1 ]; then
    echo
    echo "If you replaced an existing SDK, clean the Xcode build folder (Shift-Command-K)"
    echo "before rebuilding so the app bundle picks up the new runtime files."
fi
echo
echo "You can now build with Xcode or:"
echo "  xcodebuild build -project FujiRecipeStudio.xcodeproj -scheme FujiRecipeStudio -destination 'platform=macOS'"
