---
description: Impact Relay's definition, balance mapping, settings and account key isolation. Use when changing its connection.
---

# Impact Relay: design

`Modules/Providers/Resources/Providers/impact-relay.json` runs on the generic [engine](../../architecture/ENGINE_DESIGN.md); no Swift names Impact Relay.

## Source

`GET https://api.impact-relay.com/v1/usage` with `Authorization: Bearer <key>`, `Accept: application/json` and a 30-second timeout. The answer, as the API sent it on 2026-12-06 (amounts are strings; the account's id, email and name are left out here):

```json
{"currency": "USD", "account": {"id": "...", "email": "...", "name": "..."}, "plan_type": "unknown", "plan_credits": null,
 "credits": {"has_credits": true, "unlimited": false, "balance": "12.658417", "reserved": "0.428919", "total": "13.087336"},
 "rate_limit": {"allowed": true, "limit_reached": false,
                "primary_window": {"used_percent": 1, "limit_window_seconds": 2592000, "reset_at": 1798761600},
                "secondary_window": null},
 "rate_limit_name": "Impact USD"}
```

- `credits.total`: the account's credits.
- `credits.reserved`: held for requests still running.
- `credits.balance`: what new requests can use (`total` − `reserved`).

A bad or missing key answers 401 with `{"error": {"type": "authentication_error", "code": "invalid_api_key", ...}}`, which is *Authentication required*; a 429 is a rate limit with its `Retry-After`; any other non-2xx is "HTTP error: N".

The endpoint is not on Impact Relay's public API reference yet; the shape above is what the tests pin. What the reference does describe is the hold and settlement that make `balance` differ from `total` ([API keys and billing](https://impact-relay.com/docs/authentication)).

## Mapping

`credits.balance` maps to `left: { money }` with **no ceiling**, so the card shows dollars and no percentage, and the balance never sets a status colour. It is the number that answers "can I still make requests", which is why it is shown instead of `credits.total`. A numeric string (`"7.50"`) and a number are both read exactly, never through a `Double`; text that isn't a decimal amount (`"0x10"`, `"abc"`) is no balance, and a response with no `credits.balance` fails at the mapping step. `rate_limit` and the account's id, email and name are not read.

## As data

| Setting | Kind · scope | Kept at | Used as |
|---|---|---|---|
| `apiKey` | secret · account | vault `provider.impact-relay.apiKey` | `{"setting": "apiKey"}` |
| `authEnvVar` | text, default `IMPACT_API_KEY` · provider | `impact-relay.authEnvVar` | `{"environment": "{{setting.authEnvVar}}"}` |

The default login looks in the environment variable first, then its saved key. An added account's patch drops the environment variable, so it only ever uses its own key.
