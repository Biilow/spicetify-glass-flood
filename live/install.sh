#!/bin/bash
# Builds Glass Flood Live and starts it at login. Run again to update it.
# Needs macOS 14.4 or later and Apple's command line tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"
APP="$HOME/Library/Application Support/Glass Flood Live/Glass Flood Live.app"
AGENT="$HOME/Library/LaunchAgents/com.biilow.glass-flood-live.plist"
LABEL="com.biilow.glass-flood-live"

command -v swiftc >/dev/null || { echo "swiftc not found. Run: xcode-select --install" >&2; exit 1; }
mkdir -p "$APP/Contents/MacOS" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
swiftc -O flood-live.swift -o "$APP/Contents/MacOS/flood-live"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.biilow.glass-flood-live</string>
  <key>CFBundleName</key><string>Glass Flood Live</string>
  <key>CFBundleExecutable</key><string>flood-live</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAudioCaptureUsageDescription</key><string>Glass Flood Live listens to Spotify's sound so the theme's visualizer can flash on the beat. It keeps nothing.</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/flood-live</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ThrottleInterval</key><integer>30</integer>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/GlassFloodLive.log</string>
</dict></plist>
PLIST
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "Glass Flood Live is running. Restart Spotify, play a song with the visualizer on,"
echo "and allow audio recording when macOS asks. Log: ~/Library/Logs/GlassFloodLive.log"
