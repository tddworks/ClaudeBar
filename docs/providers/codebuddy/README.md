---
description: Track CodeBuddy's remaining credits from the local CLI login, with no token to copy. Use when setting up CodeBuddy or when it shows "Session expired".
---

# CodeBuddy

Shows a **Credits** card with the credits left on your CodeBuddy plan, out of the cycle's total. It reads the same balance the website shows under "Packages & credits", using the sign-in the CodeBuddy CLI or IDE already saved on this Mac.

## Setup

1. Sign in with `codebuddy` (or the CodeBuddy IDE) once. That writes a login-state file that ClaudeBar reads; there is nothing to paste.
2. Settings → Providers → CodeBuddy → make sure the switch is on (it is on by default).

If you don't use the CLI/IDE login, set `CODEBUDDY_AUTH_TOKEN` in ClaudeBar's own environment, or paste the token into Settings → Providers → CodeBuddy → API token. When you use one of those, pick the **Site** that matches the account: **China** (`www.codebuddy.cn`) or **International** (`www.workbuddy.ai`). The login-state file picks the site by itself.

## Gotchas

- **"Session expired. Run `codebuddy login`."** means the token was rejected (HTTP 401/403). Log in again; if you pasted a token or set the environment variable, check the Site setting too — an International token sent to the China site is rejected.
- **The environment variable must be in ClaudeBar's environment**, not only your shell profile. ClaudeBar reads its own process environment, so a variable exported in `~/.zshrc` isn't seen when the app starts from Finder or at login. The CLI login-state file always works.
- **Encrypted login file:** some newer IDE builds encrypt the saved token. ClaudeBar then cannot read it; use `CODEBUDDY_AUTH_TOKEN` or paste the token instead.
- **Nothing shows and there's no error:** no CodeBuddy login was found, so ClaudeBar skips the provider.
- This reads CodeBuddy's **website** balance, not a documented public API. If CodeBuddy changes that endpoint, the card may stop updating until the definition is updated.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [codebuddy.ai](https://www.codebuddy.ai)
