#!/bin/bash
# Install or update Alan's Claude Bar, the menu bar app for Claude usage.
#
#   curl -fsSL https://raw.githubusercontent.com/enf-alan/alan-claude-bar/main/install.sh | bash
#
# Uninstall:
#
#   curl -fsSL https://raw.githubusercontent.com/enf-alan/alan-claude-bar/main/install.sh | bash -s -- --uninstall
#
# ALAN_CLAUDE_BAR_URL overrides where the app zip is downloaded from (for testing).
set -euo pipefail

name="AlanClaudeBar"
display="Alan's Claude Bar"
url="${ALAN_CLAUDE_BAR_URL:-https://github.com/enf-alan/alan-claude-bar/releases/latest/download/$name.zip}"

say() { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

quit_running() {
  if pgrep -x "$name" >/dev/null 2>&1; then
    osascript -e "tell application id \"io.github.enf-alan.alan-claude-bar\" to quit" >/dev/null 2>&1 || true
    sleep 1
    pkill -x "$name" 2>/dev/null || true
  fi
}

[[ "$(uname -s)" == "Darwin" ]] || fail "$display runs on macOS only."

if [[ "${1:-}" == "--uninstall" ]]; then
  quit_running
  removed=0
  for dir in /Applications "$HOME/Applications"; do
    if [[ -d "$dir/$name.app" ]]; then
      rm -rf "$dir/$name.app"
      say "Removed $dir/$name.app"
      removed=1
    fi
  done
  (( removed )) || say "$display is not installed."
  exit 0
fi

major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 13 )) || fail "$display needs macOS 13 or later (this Mac runs $(sw_vers -productVersion))."

if ! security find-generic-password -s "Claude Code-credentials" >/dev/null 2>&1; then
  say "Note: no Claude Code login found in the Keychain."
  say "      $display reads your usage with Claude Code's login, so install Claude Code"
  say "      and sign in (run 'claude'), and the bar will pick it up."
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

say "Downloading $display..."
curl -fsSL "$url" -o "$tmp/$name.zip" || fail "Download failed: $url"
ditto -x -k "$tmp/$name.zip" "$tmp" || fail "Could not unpack the download."
[[ -d "$tmp/$name.app" ]] || fail "The download does not contain $name.app."

dest="/Applications"
if [[ ! -w "$dest" ]]; then
  dest="$HOME/Applications"
  mkdir -p "$dest"
fi

quit_running
rm -rf "$dest/$name.app"
ditto "$tmp/$name.app" "$dest/$name.app"
xattr -dr com.apple.quarantine "$dest/$name.app" 2>/dev/null || true

version="$(defaults read "$dest/$name.app/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo "?")"
open "$dest/$name.app"
say "Installed $display $version in $dest. Look for it in the menu bar."
say "Tip: open its menu and turn on \"Launch at login\"."
