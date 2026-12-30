---
description: Show your Anubis Router balance, using an Anubis Router API key stored in the Keychain or an environment variable. Use when setting up Anubis Router or when the connection test fails.
---

# Anubis Router

Shows what is left in your [Anubis Router](https://anubisrouter.com) wallet as a balance ("Credits"). There is no quota window or reset time, only the balance.

## Setup

1. Create an API key on the [Anubis Router keys page](https://anubisrouter.com/console/keys).
2. Settings → Providers → Anubis Router → turn it on. It is **off by default**.
3. In **Settings**, paste the key into **API key** and press **Save**. Check it with **Test Connection** in **Anubis Router Configuration**.
4. A second Anubis Router account: **Accounts → Add Account** asks for that account's own API key.

**Environment variable:** instead of pasting a key, name an environment variable that holds it (the default is `ANUBIS_API_KEY`). The variable is checked first; the saved key is used only when the variable isn't set. An added account uses only its own saved key.

## Permissions

- The pasted key is stored in the macOS **Keychain**, not in `~/.claudebar/settings.json`. **Clear** deletes it from the Keychain.
- The key is sent only to `api.anubisrouter.com`. Reading the balance sends no prompt and spends nothing.

## Gotchas

- **The number is the account's, not the key's.** All the keys of an account share one wallet.
- **"No usage data available"** means the account has no wallet: it never added credit, or it is on a monthly plan, which has request or token quotas instead of a balance. ClaudeBar shows only the wallet.
- **The balance can go slightly below zero**, when the last request cost more than what was left. ClaudeBar shows the negative amount as it is.
- **Nothing warns you while the balance runs down.** There is no total to measure it against, so any balance above zero counts as healthy. At zero or below the card reads *depleted*. Keep an eye on the number itself.
- **"Authentication required"** means Anubis Router answered 401 or 403. Keys start with `anubis_`; check you pasted the whole key and that it wasn't revoked.
- **The environment variable must be in ClaudeBar's environment**, not only your shell profile. ClaudeBar reads its own process environment, so a variable exported in `~/.zshrc` isn't seen when the app starts from Finder or at login. Paste the key instead.
- **"Authentication required" right after pasting a key** can mean neither the variable nor a saved key was found. On a ClaudeBar you built yourself a locally built copy is ad-hoc signed and the Keychain can refuse it. Use the environment variable, or the released app.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [Anubis Router console](https://anubisrouter.com/console)
