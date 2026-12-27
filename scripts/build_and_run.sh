#!/bin/bash
# Builds Fuji Recipe Studio and opens the built app for testing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CONFIGURATION="Debug"
USE_STUB=0
VERBOSE=0

usage() {
    cat <<EOF
Usage: $0 [--stub] [--release] [--verbose] [--help]

Builds Fuji Recipe Studio with xcodebuild and opens the resulting app.
Any already-running FujiRecipeStudio instance is closed first.

Options:
  --stub       Use the in-memory demo camera transport
               (FUJI_RECIPE_STUDIO_TRANSPORT=stub). The connection pill shows
               an X-T4 as connected without needing a real camera.
  --release    Build the Release configuration instead of Debug.
  --verbose    Show full xcodebuild output instead of quiet output.
  -h, --help   Show this help.

If the Fujifilm SDK runtime is not installed, this script starts
scripts/setup_fujifilm_sdk.sh so you can download and install it first.
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --stub) USE_STUB=1 ;;
        --release) CONFIGURATION="Release" ;;
        --verbose) VERBOSE=1 ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
    shift
done

sdk_is_valid() {
    local dir="$1"
    [ -n "$dir" ] &&
        [ -d "$dir/XAPI.bundle" ] &&
        [ -f "$dir/FTLPTP.dylib" ] &&
        [ -f "$dir/FTLPTPIP.dylib" ] &&
        [ -f "$dir/XSDK.DAT" ] &&
        [ -n "$(find "$dir" -maxdepth 1 -type d -name 'FF*API.bundle' -print -quit)" ]
}

SDK_READY=0
SDK_ROOT="$ROOT/FujifilmSDK/REDISTRIBUTABLES/macOS"
if [ -d "$SDK_ROOT" ]; then
    while IFS= read -r candidate; do
        if sdk_is_valid "$candidate"; then
            SDK_READY=1
        fi
    done < <(find "$SDK_ROOT" -maxdepth 1 -mindepth 1 -type d -name 'SDK_*' 2>/dev/null | sort -V)
fi

if [ "$SDK_READY" -ne 1 ]; then
    echo "Fujifilm Camera Control SDK runtime is not installed."
    echo "Starting SDK setup..."
    "$SCRIPT_DIR/setup_fujifilm_sdk.sh"
fi

DESTINATION="platform=macOS,arch=$(uname -m)"
echo "Building FujiRecipeStudio ($CONFIGURATION)..."
if [ "$VERBOSE" -eq 1 ]; then
    xcodebuild build \
        -project "$ROOT/FujiRecipeStudio.xcodeproj" \
        -scheme FujiRecipeStudio \
        -configuration "$CONFIGURATION" \
        -destination "$DESTINATION" \
        -derivedDataPath "$ROOT/build/DerivedData"
else
    xcodebuild build -quiet \
        -project "$ROOT/FujiRecipeStudio.xcodeproj" \
        -scheme FujiRecipeStudio \
        -configuration "$CONFIGURATION" \
        -destination "$DESTINATION" \
        -derivedDataPath "$ROOT/build/DerivedData"
fi

APP_PATH="$ROOT/build/DerivedData/Build/Products/$CONFIGURATION/FujiRecipeStudio.app"
if [ ! -d "$APP_PATH" ]; then
    echo "error: Build succeeded but app was not found at: $APP_PATH" >&2
    exit 1
fi

if pgrep -x FujiRecipeStudio >/dev/null 2>&1; then
    echo "Closing running FujiRecipeStudio..."
    pkill -x FujiRecipeStudio 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if ! pgrep -x FujiRecipeStudio >/dev/null 2>&1; then
            break
        fi
        sleep 0.2
    done
fi

if [ "$USE_STUB" -eq 1 ]; then
    echo "Opening $APP_PATH with demo stub transport..."
    open -n --env FUJI_RECIPE_STUDIO_TRANSPORT=stub "$APP_PATH" --args -ApplePersistenceIgnoreState YES
else
    echo "Opening $APP_PATH..."
    open -n "$APP_PATH" --args -ApplePersistenceIgnoreState YES
fi
