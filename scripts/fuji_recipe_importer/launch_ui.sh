#!/usr/bin/env bash
# Open the Fuji Recipe Importer window.
#
#   ./launch_ui.sh
#
# The first run creates a private .venv next to this script and installs the
# importer into it. Later runs skip the setup and open the window straight away.
# Setup runs again automatically whenever pyproject.toml changes.
#
# Set PYTHON=/path/to/python3 to choose a specific interpreter (3.10 or newer,
# built with Tk support).

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV="$HERE/.venv"
STAMP="$VENV/.installed"
PYTHON_BIN="${PYTHON:-python3}"

if ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
  echo "Python 3 was not found. Install Python 3.10 or newer, then run this script again." >&2
  exit 1
fi

if ! "$PYTHON_BIN" -c 'import sys, tkinter; sys.exit(0 if sys.version_info >= (3, 10) else 1)' >/dev/null 2>&1; then
  cat >&2 <<'MSG'
This Python cannot open windows: Tkinter is missing, or Python is older than 3.10.
  macOS (Homebrew):  brew install python-tk
  macOS or Windows:  install Python from python.org (the macOS installer includes Tk)
  Ubuntu / Debian:   sudo apt install python3-tk
MSG
  exit 1
fi

if [ ! -x "$VENV/bin/python" ]; then
  echo "Setting up the importer (first run only)..."
  "$PYTHON_BIN" -m venv "$VENV"
fi

if [ ! -f "$STAMP" ] || [ "$HERE/pyproject.toml" -nt "$STAMP" ]; then
  echo "Installing the importer into $VENV ..."
  "$VENV/bin/python" -m pip install --quiet --upgrade pip
  "$VENV/bin/python" -m pip install --quiet -e "$HERE"
  touch "$STAMP"
fi

exec "$VENV/bin/fuji-recipe-importer-gui" "$@"
