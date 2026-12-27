---
description: Show your Impact Relay balance in dollars, using an Impact Relay API key stored in the Keychain or an environment variable. Use when setting up Impact Relay or when the connection test fails.
---

# Impact Relay

Shows the part of your [Impact Relay](https://impact-relay.com) balance that new requests can still use, as a dollar balance ("Credits"). There is no quota window or reset time, only the balance.

## Setup

1. Create an API key on the [Impact Relay API keys page](https://impact-relay.com/api-keys).
2. Settings → Providers → Impact Relay → turn it on. It is **off by default**.
3. In **Settings**, paste the key into **API key** and press **Save**. Check it with **Test Connection** in **Impact Relay Configuration**.
4. A second Impact Relay account: **Accounts → Add Account** asks for that account's own API key.

**Environment variable:** instead of pasting a key, name an environment variable that holds it (the default is `IMPACT_API_KEY`). The variable is checked first; the saved key is used only when the variable isn't set. An added account uses only its own saved key.

## Permissions

- The pasted key is stored in the macOS **Keychain**, not in `~/.claudebar/settings.json`. **Clear** deletes it from the Keychain.
- The key is sent only to `api.impact-relay.com`.

## Gotchas

- **The number can dip and come back.** Impact Relay holds an estimate of a request's cost while it runs and settles the actual cost when it finishes ([API keys and billing](https://impact-relay.com/docs/authentication)). ClaudeBar shows what is left after those holds, so it can be a little below your credits for a while.
- **The balance can go slightly below zero**, when a request cost more than its estimate. ClaudeBar shows the negative amount as it is.
- **Nothing warns you while the balance runs down.** There is no total to measure it against, so any balance above zero counts as healthy. At zero or below the card reads *depleted*, and that is when the status alert comes. Keep an eye on the number itself.
- **A key's monthly limit is not shown.** The card shows the account's balance, not what one key may still spend this month.
- **"Authentication required"** means Impact Relay answered 401 or 403. Keys start with `sk-imp-`; check you pasted the whole key and that it wasn't revoked.
- **The environment variable must be in ClaudeBar's environment**, not only your shell profile. ClaudeBar reads its own process environment, so a variable exported in `~/.zshrc` isn't seen when the app starts from Finder or at login. Paste the key instead.
- **"Authentication required" right after pasting a key** can mean neither the variable nor a saved key was found. On a ClaudeBar you built yourself a locally built copy is ad-hoc signed and the Keychain can refuse it. Use the environment variable, or the released app.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [Impact Relay billing](https://impact-relay.com/billing)
