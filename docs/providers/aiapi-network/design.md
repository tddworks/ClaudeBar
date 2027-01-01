---
description: AI API's definition, balance mapping, settings and account key isolation. Use when changing its connection.
---

# AI API: design

`Modules/Providers/Resources/Providers/aiapi-network.json` runs on the generic [engine](../../architecture/ENGINE_DESIGN.md); no Swift names AI API.

## Source

`GET https://api.aiapi.network/v1/credits` with `Authorization: Bearer <key>`, `Accept: application/json` and a 30-second timeout. The answer, as the [API reference](https://docs.aiapi.network/api-reference/credits) documents it (US dollars):

```json
{ "balance_usd": 158.53, "spent_this_month_usd": 787.53, "auto_topup": true }
```

- `balance_usd`: the account's prepaid credit. What is set aside for requests still running is not taken off yet.
- `spent_this_month_usd`: what the account spent since 00:00 UTC on the 1st.
- `auto_topup`: whether a saved card is charged when the balance runs low.

A bad or missing key answers 401, *Authentication required*. A 403 means the key is known but may not read the balance, for example because it is a sub-key or paused; it has its own message, since pasting the same key again wouldn't help. A 429 is a rate limit with its `Retry-After`; any other non-2xx is "HTTP error: N".

## Mapping

`balance_usd` maps to `left: { money }` with **no ceiling**, so the card shows dollars and no percentage. Any balance above zero counts as healthy; at ≤ 0 the quota reads *depleted*. A response with no readable `balance_usd` fails at the mapping step, so a changed shape never reads as zero. `spent_this_month_usd` is not read: there is no limit to show it against.

## As data

| Setting | Kind · scope | Kept at | Used as |
|---|---|---|---|
| `apiKey` | secret · account | vault `provider.aiapi-network.apiKey` | `{"setting": "apiKey"}` |
| `authEnvVar` | text, default `AIAPI_NETWORK_API_KEY` · provider | `aiapi-network.authEnvVar` | `{"environment": "{{setting.authEnvVar}}"}` |

The default login looks in the environment variable first, then its saved key. An added account leaves the environment variable out, so it only ever uses its own key.
