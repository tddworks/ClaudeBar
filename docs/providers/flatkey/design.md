---
description: Flatkey's definition, balance mapping, settings and account key isolation. Use when changing its connection.
---

# Flatkey: design

`Modules/Providers/Resources/Providers/flatkey.json` runs on the generic [engine](../../architecture/ENGINE_DESIGN.md); no Swift names Flatkey.

## Source

`GET https://router.flatkey.ai/v1/credits` with `Authorization: Bearer <key>`, `Accept: application/json` and a 30-second timeout. The answer, as the [API guide](https://docs.flatkey.ai/guides/api-access) documents it (US dollars):

```json
{ "remaining": 34.18, "used": 185.13 }
```

- `remaining`: what the account can still spend.
- `used`: what it has spent so far, since it was opened.

An account with a monthly plan gets two more fields, the parts that `remaining` is the sum of:

```json
{ "remaining": 44.18, "used": 185.13, "wallet": 34.18, "plan": { "remaining": 10, "total": 30 } }
```

A bad or missing key answers 401 with `{"message": "Invalid token", "success": false}` and a switched-off account 403; both are *Authentication required*. A 429 is a rate limit with its `Retry-After`; any other non-2xx is "HTTP error: N".

## Mapping

`remaining` maps to `left: { money }` with **no ceiling**, so the card shows dollars and no percentage. Any balance above zero counts as healthy; at ≤ 0 the quota reads *depleted*. A number and a numeric string (`"7.50"`) are both read exactly, never through a `Double`; text that isn't a decimal amount (`"0x10"`, `"abc"`) is no balance, and a response with no `remaining` fails at the mapping step. `used`, `wallet` and `plan` are not read: `used` has no period to show it for, and `remaining` already holds the other two.

## As data

| Setting | Kind · scope | Kept at | Used as |
|---|---|---|---|
| `apiKey` | secret · account | vault `provider.flatkey.apiKey` | `{"setting": "apiKey"}` |
| `authEnvVar` | text, default `FLATKEY_API_KEY` · provider | `flatkey.authEnvVar` | `{"environment": "{{setting.authEnvVar}}"}` |

The default login looks in the environment variable first, then its saved key. An added account's patch drops the environment variable, so it only ever uses its own key.
