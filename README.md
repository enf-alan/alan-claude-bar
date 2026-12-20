# Alan's Claude Bar

A small macOS menu bar app that shows how much of your Claude 7-day quota you
have used, next to how much you *should* have used by today if you spread the
quota evenly over the days you work.

```
20% • 33%
```

- **First number** (orange): 7-day quota used so far.
- **Second number** (green): allowed by today. With the default use days
  (Monday to Saturday) each use day adds 100 / 6 ≈ 16.7%. Unused budget carries
  over: if you use nothing on Monday, you may use 33% by the end of Tuesday. A
  rest day may already use the next use day's share, so Sunday shows Monday's
  16.7%. Pick Monday to Friday instead and each day adds 20%.

The dropdown shows the 7-day and 5-hour usage with reset countdowns, today's
allowance, a **Use days** picker, Refresh, and Launch at login.

## Install

You need macOS 13 or later and [Claude Code](https://claude.com/claude-code),
signed in with a Claude subscription. The app reads your usage with Claude
Code's login.

Paste this in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/enf-alan/alan-claude-bar/main/install.sh | bash
```

It downloads the latest release, puts **AlanClaudeBar.app** in
`/Applications` and starts it. Then open its menu and turn on
**Launch at login**. Run the same line again to update.

### Or: download the DMG

1. Download **AlanClaudeBar.dmg** from the
   [latest release](https://github.com/enf-alan/alan-claude-bar/releases/latest).
2. Open it and drag **AlanClaudeBar** to **Applications**.
3. Open it from Applications. The first time, macOS says it can't verify the
   developer, because the app isn't notarized by Apple. Click **Done**, then go to
   **System Settings › Privacy & Security**, scroll down to the message about
   AlanClaudeBar and click **Open Anyway**. You only do this once.

The Terminal installer skips that step because files downloaded with `curl`
aren't flagged by Gatekeeper.

### Uninstall

```sh
curl -fsSL https://raw.githubusercontent.com/enf-alan/alan-claude-bar/main/install.sh | bash -s -- --uninstall
```

Or quit it from its menu and drag it from Applications to the Bin.

## How the allowance is counted

```
window start = 7-day reset time − 7 days
N            = number of use days picked
started      = calendar days from the window start's day through today
               that are use days (today counts as soon as it begins)
               + 1 if today is a rest day (it may use the next use day's share)
allowance    = min(100%, started × 100% / N)
```

## How it gets the data

Every 2 minutes (and on wake from sleep) the app:

1. reads Claude Code's OAuth login from the macOS Keychain with
   `/usr/bin/security find-generic-password -s "Claude Code-credentials" -w`;
2. calls `GET https://api.anthropic.com/api/oauth/usage` with it.

The token is read fresh each time, kept only in memory, and never refreshed by
this app (a refresh would rotate Claude Code's refresh token and sign it out).
When the login has expired, the bar shows `–`; open Claude Code to renew it.

**Note:** `/api/oauth/usage` is not a documented Anthropic API. It may change
or stop working at any time.

## Build from source

Needs Swift 6 (Xcode, or just the Command Line Tools).

```sh
swift test                              # run the tests
swift run AlanClaudeBar --print         # print the numbers once, in Terminal
scripts/package.sh 0.2.0 --install      # universal app, zip and DMG; install to /Applications
```

Releases are built by GitHub Actions when a `v*` tag is pushed
(`.github/workflows/release.yml`).

The icon is drawn by `scripts/make-icon.swift`:

```sh
swift scripts/make-icon.swift /tmp/AppIcon.iconset && iconutil -c icns /tmp/AppIcon.iconset -o Resources/AppIcon.icns
```

## License

MIT
