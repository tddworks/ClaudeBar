---
description: Show your AI API (aiapi.network) balance in dollars, using an AI API key stored in the Keychain or an environment variable. Use when setting up AI API or when the connection test fails.
---

# AI API

Shows what is left of your prepaid credit on [AI API](https://aiapi.network) (aiapi.network) as a dollar balance ("Credits"). There is no quota window or reset time, only the balance.

## Setup

1. Create an API key on the [AI API keys page](https://aiapi.network/keys). It has to be a main key: a sub-key can't read the balance.
2. Settings → Providers → AI API → turn it on. It is **off by default**.
3. In **Settings**, paste the key into **API key** and press **Save**. Check it with **Test Connection** in **AI API Configuration**.
4. A second AI API account: **Accounts → Add Account** asks for that account's own API key.

**Environment variable:** instead of pasting a key, name an environment variable that holds it (the default is `AIAPI_NETWORK_API_KEY`). The variable is checked first; the saved key is used only when the variable isn't set. An added account uses only its own saved key.

## Permissions

- The pasted key is stored in the macOS **Keychain**, not in `~/.claudebar/settings.json`. **Clear** deletes it from the Keychain.
- The key is sent only to `api.aiapi.network`. Reading the balance sends no prompt and spends nothing.

## Gotchas

- **The number is the account's, not the key's.** A key can have a monthly limit of its own. When that limit is used up the key stops working, and the card still shows what the account has left.
- **A running request isn't in the number yet.** AI API sets aside the most a request could cost while it runs, and the balance goes down when it ends.
- **Nothing warns you while the balance runs down.** There is no total to measure it against, so any balance above zero counts as healthy. At zero or below the card reads *depleted*. Keep an eye on the number itself.
- **"Access denied"** means AI API answered 403: the key is a sub-key, belongs to a team member or is paused. Use an active main key of the account's owner.
- **"Authentication required"** means AI API answered 401. Keys start with `aiapi_`; check you pasted the whole key and that it wasn't deleted or replaced.
- **The environment variable must be in ClaudeBar's environment**, not only your shell profile. ClaudeBar reads its own process environment, so a variable exported in `~/.zshrc` isn't seen when the app starts from Finder or at login. Paste the key instead.
- **"Authentication required" right after pasting a key** can mean neither the variable nor a saved key was found. On a ClaudeBar you built yourself a locally built copy is ad-hoc signed and the Keychain can refuse it. Use the environment variable, or the released app.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [AI API billing](https://aiapi.network/billing)
