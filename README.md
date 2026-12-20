# Claude Usage Bar

A small macOS menu bar app that shows how much of your Claude 7-day quota you
have used, next to how much you *should* have used by today if you spread the
quota evenly over the days you work.

```
20% • 33%
```

- **First number**: 7-day quota used so far. It is green while at or below
  the allowance, orange when up to 10 points over, and red beyond that.
- **Second number** (always green): allowed by today. With the default use days (Monday to
  Saturday) each use day adds 100 / 6 ≈ 16.7%. Unused budget carries over: if
  you use nothing on Monday, you may use 33% by the end of Tuesday. A rest day
  may already use the next use day's share, so Sunday shows Monday's 16.7%.
  Pick Monday to Friday instead and each day adds 20%.

The dropdown shows the 7-day and 5-hour usage with reset countdowns, today's
allowance, a **Use days** picker, Refresh, and Launch at login.

## How the allowance is counted

```
window start = 7-day reset time − 7 days
N            = number of use days picked
started      = calendar days from the window start's day through today
               that are use days (today counts as soon as it begins)
               + 1 if today is a rest day (it may use the next use day's share)
allowance    = min(100%, started × 100% / N)
```

## Requirements

- macOS 13 or later
- Swift 6 (Xcode or just the Command Line Tools)
- [Claude Code](https://claude.com/claude-code), signed in with a Claude
  subscription. The app reuses that login.

## Build and install

```sh
scripts/build-app.sh            # builds, signs ad hoc, installs ~/Applications/ClaudeUsageBar.app
open ~/Applications/ClaudeUsageBar.app
```

`scripts/build-app.sh --no-install` only builds `build/ClaudeUsageBar.app`.

To check the numbers from a terminal:

```sh
swift run ClaudeUsageBar --print
```

Run the tests with `swift test`.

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

## License

MIT
