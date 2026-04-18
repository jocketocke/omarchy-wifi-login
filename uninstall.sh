#!/bin/bash
set -e

echo "Uninstalling WiFi Login..."

BIN="$HOME/.local/bin/omarchy-captive-portal"
LIB_DIR="$HOME/.local/lib/omarchy-captive-portal"
DESKTOP="$HOME/.local/share/applications/wifi-login.desktop"

rm -f "$BIN" && echo "  Removed: $BIN"
rm -rf "$LIB_DIR" && echo "  Removed: $LIB_DIR"
rm -f "$DESKTOP" && echo "  Removed: $DESKTOP"

update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

echo ""
echo "Done. All files removed."
echo "Your system DNS and network config were never modified by this tool."
