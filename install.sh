#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

BIN_SRC="$SCRIPT_DIR/bin/omarchy-captive-portal"
BIN_DST="$HOME/.local/bin/omarchy-captive-portal"

LIB_SRC="$SCRIPT_DIR/lib/captive-proxy.py"
LIB_DIR="$HOME/.local/lib/omarchy-captive-portal"
LIB_DST="$LIB_DIR/captive-proxy.py"

DESKTOP_SRC="$SCRIPT_DIR/wifi-login.desktop"
DESKTOP_DST="$HOME/.local/share/applications/wifi-login.desktop"

echo "Installing WiFi Login..."

mkdir -p "$HOME/.local/bin"
mkdir -p "$LIB_DIR"
mkdir -p "$HOME/.local/share/applications"

cp "$BIN_SRC" "$BIN_DST"
chmod +x "$BIN_DST"
echo "  Installed: $BIN_DST"

cp "$LIB_SRC" "$LIB_DST"
chmod +x "$LIB_DST"
echo "  Installed: $LIB_DST"

cp "$DESKTOP_SRC" "$DESKTOP_DST"
echo "  Installed: $DESKTOP_DST"

update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

echo ""
echo "Done! Open your app launcher and search for 'WiFi Login'."
echo ""
echo "CLI usage:"
echo "  omarchy-captive-portal on    Start proxy + open browser"
echo "  omarchy-captive-portal off   Stop proxy manually"
echo "  omarchy-captive-portal status"
echo "  omarchy-captive-portal debug"
