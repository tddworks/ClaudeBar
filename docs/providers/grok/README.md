---
description: Track Grok (xAI Grok Build) credit usage for the current billing period, per-product limits and on-demand spend, using the grok CLI's sign-in. Use when setting up Grok or when it shows "Session expired".
---

# Grok

Shows how much of your xAI credit allowance is left in the current billing period (weekly on most plans), how much each product has used (Build, Imagine, Voice), and on-demand overflow once you've set an on-demand cap. All share the period's reset countdown. It also shows your plan (SuperGrok, SuperGrok Heavy, …) and any prepaid balance.

## Setup

1. Install xAI's `grok` CLI and run `grok login`. This writes `~/.grok/auth.json`, which ClaudeBar reads.
2. Settings → Providers → Grok → make sure the switch is on (it is on by default).
3. A second Grok account: sign in to it in a separate folder, then **Accounts → Add Account** and choose the folder holding its `auth.json`. ClaudeBar reads and refreshes that file only; removing the account leaves the folder where it is.

There are no Grok-specific settings. How ClaudeBar reads usage depends on the version of `grok` you signed in with:

| You signed in with | ClaudeBar | Shows |
|---|---|---|
| `grok` 2.x (the sign-in goes through Cursor) | runs `grok usage --json`, so `grok` must be installed | your plan and its weekly or monthly limit |
| `grok` 1.x | asks xAI with the sign-in file; `grok` itself isn't needed | all of the above, plus products, on-demand and prepaid |

## Gotchas

- **Build, Imagine, Voice, On-Demand and Prepaid are gone after updating to `grok` 2.x:** `grok usage` doesn't report them.
- **"`grok usage` failed":** run `grok usage` in a terminal to see why. If you went back to `grok` 1.x, a `cursor::session` entry left in `auth.json` still counts as the 2.x sign-in; remove that entry.
- **ClaudeBar refreshes a 1.x sign-in and writes it back** (a 2.x one is renewed by `grok`) to `~/.grok/auth.json` when the token is within 5 minutes of expiring or is rejected. The file is shared with the `grok` CLI; other entries in it are kept.
- **"Session expired. Run `grok login`…"** means the refresh token was rejected too. Run `grok login` again, then refresh.
- **Several sign-ins in `auth.json`:** ClaudeBar uses one that can be refreshed, and among those the one that expires last.
- **100% at the start of a period** is expected: when xAI reports a billing period but no usage figures yet, ClaudeBar shows the whole period as remaining rather than an empty card.
- **The On-Demand card only appears once you've set an on-demand cap** on your xAI account.
- **The Prepaid card only appears while your prepaid balance is above zero.**
- **Nothing shows and there's no error:** `~/.grok/auth.json` is missing or holds no token, so ClaudeBar skips the provider.
- **An added login needs a folder of its own.** The default login's folder and another listed login's are refused, `~` included. A path you type with `~` is saved as the full folder, because the CLI can't expand it.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [status.x.ai](https://status.x.ai)
