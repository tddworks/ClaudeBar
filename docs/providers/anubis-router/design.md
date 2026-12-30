---
description: Anubis Router's definition, balance mapping, settings and account key isolation. Use when changing its connection.
---

# Anubis Router: design

`Modules/Providers/Resources/Providers/anubis-router.json` runs on the generic [engine](../../architecture/ENGINE_DESIGN.md); no Swift names Anubis Router.

## Source

`GET https://api.anubisrouter.com/me/credits` with `Authorization: Bearer <key>`, `Accept: application/json` and a 30-second timeout. It is one of the account endpoints in the [docs](https://anubisrouter.com/docs). The part that is read, with example amounts:

```json
{ "wallet": { "currency": "USD", "balance": "25.50", "credits": "50.00", "consumed": "24.50", "reserved": "0", "requests": 312 } }
```

- `balance`: the wallet's balance, as a decimal string, shown as it is sent. Anubis Router also holds the most a call in progress can cost (`reserved`). Its docs don't say whether `balance` already leaves the holds out, so nothing is subtracted.
- `currency`: the wallet's currency.
- `credits`, `consumed`: what was added and what was spent since the account was opened.

`wallet` is `null` until the first top-up. Monthly plans use request or token quotas instead of a balance; those are in `/me/summary`, which ClaudeBar doesn't read. The answer also lists the latest requests and the spend by model, which ClaudeBar doesn't read.

A bad or missing key answers 401; 401 and 403 are both *Authentication required*. A 429 is a rate limit with its `Retry-After`; any other non-2xx is "HTTP error: N".

## Mapping

`anubis-router-credits.js` maps `balance` to `left: { money }` with **no ceiling**, so the card shows money and no percentage. Any balance above zero counts as healthy; at ≤ 0 the quota reads *depleted*. A `null` wallet is `noData`, never a balance of zero: there is nothing to measure, and zero would read *depleted* and alert someone whose plan still works. It is a script because the currency comes in the answer and a `null` wallet is told apart from an unreadable one.

The amount arrives as text and stays text until it becomes a `Decimal`, so nothing is rounded. A plain JSON number is read too. Text that isn't a decimal amount (`"0x10"`, `"abc"`), a wallet with no balance or no currency, and an answer with no `wallet` at all fail at the mapping step, so a changed shape never reads as zero. `credits` and `consumed` are not read: they have no period to show them for.

## As data

| Setting | Kind · scope | Kept at | Used as |
|---|---|---|---|
| `apiKey` | secret · account | vault `provider.anubis-router.apiKey` | `{"setting": "apiKey"}` |
| `authEnvVar` | text, default `ANUBIS_API_KEY` · provider | `anubis-router.authEnvVar` | `{"environment": "{{setting.authEnvVar}}"}` |

The default login looks in the environment variable first, then its saved key. An added account leaves the environment variable out, so it only ever uses its own key.
