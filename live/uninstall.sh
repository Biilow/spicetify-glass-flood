#!/bin/bash
# Stops Glass Flood Live and removes everything install.sh put in place.
set -euo pipefail
LABEL="com.biilow.glass-flood-live"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist" "$HOME/Library/Logs/GlassFloodLive.log"
rm -rf "$HOME/Library/Application Support/Glass Flood Live"
echo "Glass Flood Live removed. The visualizer goes back to Spotify's song analysis."
