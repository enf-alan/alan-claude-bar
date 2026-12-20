#!/bin/bash
# Build Alan's Claude Bar as a universal (Apple silicon + Intel) app, signed ad hoc,
# and package it for a release:
#   build/AlanClaudeBar.app
#   dist/AlanClaudeBar.zip   (used by install.sh)
#   dist/AlanClaudeBar.dmg   (drag to Applications)
#
# Usage: scripts/package.sh [version] [--install]
#   version    defaults to "0.0.0-dev"
#   --install  also copy the app to /Applications and relaunch it
set -euo pipefail
cd "$(dirname "$0")/.."

version="0.0.0-dev"
install=0
for arg in "$@"; do
  case "$arg" in
    --install) install=1 ;;
    *) version="$arg" ;;
  esac
done

name=AlanClaudeBar
app="build/$name.app"

rm -rf build dist
mkdir -p build/bin "$app/Contents/MacOS" "$app/Contents/Resources" dist

# Build each architecture and copy its binary out at once: both builds may use
# the same output folder.
for arch in arm64 x86_64; do
  triple="$arch-apple-macosx13.0"
  swift build -c release --triple "$triple"
  cp "$(swift build -c release --triple "$triple" --show-bin-path)/$name" "build/bin/$name-$arch"
done
lipo -create build/bin/$name-arm64 build/bin/$name-x86_64 -output "$app/Contents/MacOS/$name"
sed "s/__VERSION__/$version/g" Resources/Info.plist > "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
codesign --force --deep --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app ($version, $(lipo -archs "$app/Contents/MacOS/$name"))"

ditto -c -k --keepParent "$app" "dist/$name.zip"

stage="build/dmg"
mkdir -p "$stage"
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname "Alan's Claude Bar" -srcfolder "$stage" -ov -format UDZO "dist/$name.dmg"
rm -rf "$stage"
echo "Packaged dist/$name.zip and dist/$name.dmg"

if (( install )); then
  pkill -x "$name" 2>/dev/null && sleep 1 || true
  rm -rf "/Applications/$name.app"
  cp -R "$app" "/Applications/"
  open "/Applications/$name.app"
  echo "Installed /Applications/$name.app"
fi
