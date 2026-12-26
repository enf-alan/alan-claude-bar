#!/bin/bash
# Install or update EvenUsage, the menu bar app for Claude usage.
#
#   curl -fsSL https://raw.githubusercontent.com/enf-alan/even-usage/main/install.sh | bash
#
# Uninstall:
#
#   curl -fsSL https://raw.githubusercontent.com/enf-alan/even-usage/main/install.sh | bash -s -- --uninstall
#
# EVENUSAGE_URL overrides where the app zip is downloaded from (for testing).
set -euo pipefail

name="EvenUsage"
bundle="io.github.enf-alan.even-usage"
url="${EVENUSAGE_URL:-https://github.com/enf-alan/even-usage/releases/latest/download/$name.zip}"

# What the app was called before 0.6.0. An install replaces it.
old_name="AlanClaudeBar"
old_display="Alan's Claude Bar"
old_bundle="io.github.enf-alan.alan-claude-bar"

say() { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# quit_app <process name> <bundle id>
quit_app() {
  if pgrep -x "$1" >/dev/null 2>&1; then
    osascript -e "tell application id \"$2\" to quit" >/dev/null 2>&1 || true
    sleep 1
    pkill -x "$1" 2>/dev/null || true
  fi
}

# remove_app <app name>: remove it from both Applications folders; sets found=1 if it was there.
remove_app() {
  local dir
  for dir in /Applications "$HOME/Applications"; do
    if [[ -d "$dir/$1.app" ]]; then
      found=1
      if rm -rf "$dir/$1.app"; then
        say "Removed $dir/$1.app"
      else
        say "Could not remove $dir/$1.app. Move it to the Bin yourself."
      fi
    fi
  done
}

found=0

[[ "$(uname -s)" == "Darwin" ]] || fail "$name runs on macOS only."

if [[ "${1:-}" == "--uninstall" ]]; then
  quit_app "$name" "$bundle"
  quit_app "$old_name" "$old_bundle"
  remove_app "$name"
  remove_app "$old_name"
  (( found )) || say "$name is not installed."
  exit 0
fi

major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 13 )) || fail "$name needs macOS 13 or later (this Mac runs $(sw_vers -productVersion))."

if ! security find-generic-password -s "Claude Code-credentials" >/dev/null 2>&1; then
  say "Note: no Claude Code login found in the Keychain."
  say "      $name reads your usage with Claude Code's login, so install Claude Code"
  say "      and sign in (run 'claude'), and the bar will pick it up."
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

say "Downloading $name..."
curl -fsSL "$url" -o "$tmp/$name.zip" || fail "Download failed: $url"
ditto -x -k "$tmp/$name.zip" "$tmp" || fail "Could not unpack the download."
[[ -d "$tmp/$name.app" ]] || fail "The download does not contain $name.app."

dest="/Applications"
if [[ ! -w "$dest" ]]; then
  dest="$HOME/Applications"
  mkdir -p "$dest"
fi

quit_app "$name" "$bundle"
rm -rf "$dest/$name.app"
ditto "$tmp/$name.app" "$dest/$name.app"
xattr -dr com.apple.quarantine "$dest/$name.app" 2>/dev/null || true

# The new app is in place: take the old one away, so there are never two in the menu bar.
quit_app "$old_name" "$old_bundle"
remove_app "$old_name"

version="$(defaults read "$dest/$name.app/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo "?")"
open "$dest/$name.app"
say "Installed $name $version in $dest. Look for it in the menu bar."
if (( found )); then
  say "$old_display is now called $name. Your settings carry over, but sign in to Claude.ai"
  say "again in its menu, and turn on \"Launch at login\" again."
else
  say "Tip: open its menu and turn on \"Launch at login\"."
fi
