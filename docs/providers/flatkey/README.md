---
description: Show your Flatkey balance in dollars, using a Flatkey API key stored in the Keychain or an environment variable. Use when setting up Flatkey or when the connection test fails.
---

# Flatkey

Shows what is left of your [Flatkey](https://flatkey.ai) credits as a dollar balance ("Credits"). There is no quota window or reset time, only the balance.

## Setup

1. Create an API key on the [Flatkey keys page](https://console.flatkey.ai/keys).
2. Settings → Providers → Flatkey → turn it on. It is **off by default**.
3. In **Settings**, paste the key into **API key** and press **Save**. Check it with **Test Connection** in **Flatkey Configuration**.
4. A second Flatkey account: **Accounts → Add Account** asks for that account's own API key.

**Environment variable:** instead of pasting a key, name an environment variable that holds it (the default is `FLATKEY_API_KEY`). The variable is checked first; the saved key is used only when the variable isn't set. An added account uses only its own saved key.

## Permissions

- The pasted key is stored in the macOS **Keychain**, not in `~/.claudebar/settings.json`. **Clear** deletes it from the Keychain.
- The key is sent only to `router.flatkey.ai`.

## Gotchas

- **The number is the account's, not the key's.** A key can have a spending limit of its own. When that limit is used up the key stops working, and the card still shows what the account has left.
- **The number can dip and come back.** Flatkey can hold credit while a request runs and returns what it didn't use. A video takes minutes, so the card can be a little low for that long.
- **The balance can go slightly below zero**, when a request cost more than what was left. ClaudeBar shows the negative amount as it is.
- **A monthly plan is part of the number.** On an account with a plan, the card shows the plan's credits and the wallet together.
- **Nothing warns you while the balance runs down.** There is no total to measure it against, so any balance above zero counts as healthy. At zero or below the card reads *depleted*. Keep an eye on the number itself.
- **"Authentication required"** means Flatkey answered 401 or 403. Keys start with `sk-`; check you pasted the whole key and that it wasn't deleted.
- **The environment variable must be in ClaudeBar's environment**, not only your shell profile. ClaudeBar reads its own process environment, so a variable exported in `~/.zshrc` isn't seen when the app starts from Finder or at login. Paste the key instead.
- **"Authentication required" right after pasting a key** can mean neither the variable nor a saved key was found. On a ClaudeBar you built yourself a locally built copy is ad-hoc signed and the Keychain can refuse it. Use the environment variable, or the released app.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [Flatkey wallet](https://console.flatkey.ai/wallet)
