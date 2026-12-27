---
description: Check the Kunavo wallet after holds and see which monthly limits still apply to your key.
---

# Kunavo

A key can reach a monthly limit while the wallet still has funds. The **Available** row shows US dollars left in the wallet after holds for running image, video and music tasks. Kunavo does not hold funds for a text request while it runs. Below it, **Key monthly**, **Group monthly** and **Account monthly** show what was spent of each configured limit and when it resets. An uncapped row is omitted.

For example, if your wallet has $8.50 and a running task holds $1.25, **Available** reads $7.25. If **Group monthly** reads $8.00 of $10, only $2 is left there, so a request that needs $3 can still fail. Check the smallest remaining amount across the rows. Other activity can change it before the next refresh.

## Setup

1. Open **Settings → Providers** and turn on **Kunavo**. It starts disabled.
2. Paste a [Kunavo API key](https://kunavo.com/app/keys) into **API key**, press **Save**, then choose **Test Connection**. For the default account, you can also set `KUNAVO_API_KEY` in the app's environment. A nonblank value takes precedence over the saved key. Change **Environment variable** to use another name.
3. For another key, choose **Accounts → Add Account**. Each added account uses its own saved key. Two keys for one wallet can show the same available balance and different monthly limits.

## Permissions

ClaudeBar keeps pasted keys in the macOS Keychain. Each refresh reads the [balance endpoint](https://kunavo.com/docs/usage#balance) at `api.kunavo.com`. It sends no prompt and makes no purchase. The key itself can authorize paid requests, so keep it private.

## Gotchas

- **No balance after entering a key** — confirm the key is active, check which environment variable is set, and check whether an IP allowlist excludes this Mac.
- **Zero remaining** — a row with a $0 limit means spending is paused. It reads $0.00 of $0 and *EMPTY*, even while the wallet has funds. When a limit is absent the corresponding row is omitted.
- **A task finished** — holds can change as tasks settle. Refresh to read the wallet again. Monthly totals can lag recent usage briefly.

## See also

[How the numbers are read](design.md) · [Troubleshooting](../../troubleshooting.md) · [Billing](https://kunavo.com/app/billing)
