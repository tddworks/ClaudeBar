---
description: Track Antigravity's Gemini and Claude-and-others quota pools (5-hour and weekly) from the running app or `agy` CLI, or from your stored sign-in when the app is closed. Use when setting up Antigravity or when it shows an error.
---

# Antigravity

Shows Google Antigravity's shared quota pools: **Gemini**, **Claude & others** (every model that isn't Gemini), and **Gemini 4 Argon** when Antigravity reports it as a separate weekly pool. The Gemini and Claude pools each have a 5-hour and a weekly window; Argon has a weekly window (`Argon Weekly`). The Claude pool's windows are named "Claude 5h" and "Claude 7d", so you can tell which is which when several quotas sit side by side. Older Antigravity builds that don't report pools show a quota for each model instead.

## Setup

1. Install [Antigravity](https://antigravity.google) (the desktop app or the `agy` CLI) and sign in.
2. Settings → Providers → Antigravity: turn it on (it is on by default).

## CLI location

If ClaudeBar can't find the `agy` program (or finds a different one than you use), set **Settings → Providers → Antigravity → Configuration → CLI location**. Use **Choose…** to pick the program, or type its full path and press Return. By default, ClaudeBar checks your `PATH` and `~/.local/bin/agy`. **Reset** goes back to finding `agy` on its own.

## How it reads your quota

Pick a source in **Settings → Providers → Antigravity → Configuration**:

| Source | Used when | Needs |
|---|---|---|
| **App** (default) | An Antigravity desktop app exposes a local CSRF token | The Antigravity desktop app running on this Mac |
| **Cloud** | Antigravity 2.36+ (open or closed) | The sign-in Antigravity or `agy` saved in your Keychain, renewed with `agy models` when expired |
| **CLI** | You use the `agy` CLI (with or without the desktop app) | The `agy` CLI installed and signed in (`agy -p /usage --output-format json`) |

## Permissions

- **Keychain.** When Antigravity isn't running, ClaudeBar reads its saved Google sign-in (Keychain item `gemini`, account `antigravity`) through `/usr/bin/security`. It never writes this item itself; when the saved sign-in has expired, it runs `agy models` once so `agy` renews it. If macOS asks whether to allow access, allow it, or the quota won't show while the app is closed.

## Gotchas

- **"Session expired. Sign in to Antigravity or run `agy` again."** The saved sign-in lasts about an hour. When it has expired, ClaudeBar runs `agy models` once to renew it; this message means Google refused the renewed one too, so sign in again. Before this fix, it showed whenever nothing had run Antigravity for an hour, though you were signed in ([#541](https://github.com/tddworks/ClaudeBar/issues/541)).
- **"Authentication required" with the app closed** means the saved sign-in expired and `agy` isn't on your login shell's `PATH` to renew it. Open Antigravity or run `agy` once, then refresh.
- **"Command did not complete within the timeout" with the app closed** was a bug in 0.4.92 and earlier ([#301](https://github.com/tddworks/ClaudeBar/issues/301)): ClaudeBar treated "no Antigravity process" as a failure and never tried the Cloud Code fallback.
- **The Claude pool shows as "Claude 5h" and "Claude 7d" cards, and the Gemini pool as Session and Weekly.** The cards are no longer grouped under "Gemini" / "Claude & others".
- **"Authentication required" on App mode while Antigravity is running** means the Antigravity language server started without `--csrf_token` (Antigravity 2.36+ passes its bridge token over stdin). Switch to **Cloud** or **CLI** in Settings.
- **"Could not connect to Antigravity API"** means the process was found but none of its local ports answered. This usually happens while the app is still starting. Try again shortly.
- **Gemini CLI quota is separate.** The [Gemini](../gemini/README.md) provider tracks Gemini Code Assist quota from the `gemini` CLI's sign-in.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [Gemini](../gemini/README.md)
