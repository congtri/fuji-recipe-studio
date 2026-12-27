#!/bin/bash
# Validates the local Fujifilm Camera Control SDK download and copies its
# macOS runtime into the app bundle. The SDK is proprietary and is not tracked
# in git; see README.md and scripts/setup_fujifilm_sdk.sh.
set -euo pipefail

SDK_DOWNLOAD_URL="https://www.fujifilm-x.com/vi-vn/camera-control-sdk/"
REPO_ROOT="${SRCROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
MACOS_SDK_ROOT="$REPO_ROOT/FujifilmSDK/REDISTRIBUTABLES/macOS"

remove_tree() {
    local path="$1"
    if [ -e "$path" ]; then
        # Some SDK bundles are shipped read-only; restore write permission so
        # stale copies in the build products can be replaced.
        chmod -R u+w "$path" 2>/dev/null || true
        rm -rf "$path"
    fi
}

sdk_is_valid() {
    local dir="$1"
    [ -n "$dir" ] &&
        [ -d "$dir/XAPI.bundle" ] &&
        [ -f "$dir/FTLPTP.dylib" ] &&
        [ -f "$dir/FTLPTPIP.dylib" ] &&
        [ -f "$dir/XSDK.DAT" ] &&
        [ -n "$(find "$dir" -maxdepth 1 -type d -name 'FF*API.bundle' -print -quit)" ]
}

SDK_DIR=""
if [ -d "$MACOS_SDK_ROOT" ]; then
    while IFS= read -r candidate; do
        [ -n "$candidate" ] || continue
        SDK_DIR="$candidate"
    done < <(find "$MACOS_SDK_ROOT" -maxdepth 1 -mindepth 1 -type d -name 'SDK_*' 2>/dev/null | sort -V)
fi

if ! sdk_is_valid "$SDK_DIR"; then
    {
        echo "error: Fujifilm Camera Control SDK runtime is missing. Download the SDK from $SDK_DOWNLOAD_URL (accept the EULA), then run ./scripts/setup_fujifilm_sdk.sh from the repository root."
        echo "note: Expected XAPI.bundle, FTLPTP.dylib, FTLPTPIP.dylib, XSDK.DAT and FF*API.bundle in FujifilmSDK/REDISTRIBUTABLES/macOS/SDK_<version>/."
    } >&2
    exit 1
fi

if [ -z "${TARGET_BUILD_DIR:-}" ] || [ -z "${UNLOCALIZED_RESOURCES_FOLDER_PATH:-}" ]; then
    echo "error: TARGET_BUILD_DIR and UNLOCALIZED_RESOURCES_FOLDER_PATH must be set; run this script from the Xcode build phase." >&2
    exit 1
fi

DEST="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
mkdir -p "$DEST"

# Replace any runtime copied from a previous SDK version.
for name in XAPI.bundle FTLPTP.dylib FTLPTPIP.dylib XSDK.DAT; do
    remove_tree "$DEST/$name"
done
for old in "$DEST"/FF*API.bundle; do
    remove_tree "$old"
done

for item in "$SDK_DIR"/*; do
    [ -e "$item" ] || continue
    name="$(basename "$item")"
    case "$name" in
        .DS_Store|*.zip) continue ;;
    esac
    remove_tree "$DEST/$name"
    ditto "$item" "$DEST/$name"
done

echo "note: Copied Fujifilm SDK runtime from $(basename "$SDK_DIR") into app resources."
