#!/bin/bash
# Build ClaudeUsageBar.app (release), sign it ad hoc and install it in ~/Applications.
# Usage: scripts/build-app.sh [--no-install]
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
bin="$(swift build -c release --show-bin-path)/ClaudeUsageBar"

app="build/ClaudeUsageBar.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/ClaudeUsageBar"
cp Resources/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "Built $app"

if [[ "${1:-}" != "--no-install" ]]; then
  dest="$HOME/Applications/ClaudeUsageBar.app"
  mkdir -p "$HOME/Applications"
  pkill -x ClaudeUsageBar 2>/dev/null || true
  rm -rf "$dest"
  cp -R "$app" "$dest"
  echo "Installed $dest"
fi
