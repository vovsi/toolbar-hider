#!/bin/bash
# Builds the app, installs it into /Applications (or ~/Applications) and launches it.
set -euo pipefail
cd "$(dirname "$0")"

# Set TH_SIGN_IDENTITY to a code signing identity to keep the Accessibility permission across updates.
./build.sh

DEST_DIR="/Applications"
[ -w "$DEST_DIR" ] || DEST_DIR="$HOME/Applications"
mkdir -p "$DEST_DIR"
DEST="$DEST_DIR/Toolbar Hider.app"

pkill -x ToolbarHider 2>/dev/null && sleep 0.5 || true
rm -rf "$DEST"
ditto "build/Toolbar Hider.app" "$DEST"
open "$DEST"
echo "Installed to $DEST"
