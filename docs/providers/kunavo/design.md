---
description: How the Kunavo definition reads one key's wallet, holds and independent monthly limits.
---

# Kunavo balance mapping

`Modules/Providers/Resources/Providers/kunavo.json` uses the existing [provider engine](../../architecture/ENGINE_DESIGN.md). The default login checks its configured environment variable first, then its Keychain secret. The account-scoped setting supplies the only credential available to an added account.

## Source

One `GET https://api.kunavo.com/v1/balance` with bearer authentication and `Accept: application/json`, with a 30-second timeout. The [balance reference](https://kunavo.com/docs/usage#balance) describes the returned fields.

| Row | Field or object | Meaning |
| --- | --- | --- |
| Available | `available_usd` | Wallet after holds for running image, video and music tasks, with no percentage or reset. Subtracting `reserved_usd` again would count holds twice. |
| Key monthly | `api_key.monthly_limit` | Spend on the selected key. |
| Group monthly | `api_key.group_monthly_limit` | Spend shared by keys in the group. |
| Account monthly | `account.monthly_cap` | Spend across the account. |

Each optional object supplies `remaining_usd`, `limit_usd` and an ISO 8601 `resets_at`. A null object omits that row. The local mapping script validates the wallet before emitting any rows. Independent JSON rules could accept a budget when the wallet is missing. A zero ceiling is passed on like any other: nothing left of it is 0% left, so it reads depleted under both policies ([`Quota.left`](../../architecture/CANONICAL_MODEL.md)). The ceilings overlap, so adding them would overstate remaining funds. None of these reads authorizes a future request.

## Fixtures and errors

Captured with the Kunavo balance route and a disposable PostgreSQL database using test accounts. The tests retain only relevant fields. One response returned $8.50 gross, $1.25 held, $7.25 available and $5, $2 and $18 remaining across the three limits. Others covered an overdrawn wallet, a paused key and an account partway through its month.

The route returned 401 for absent or revoked credentials, 403 for a test IP outside the key's allowlist and 500 when storage was unavailable. A 403 gives an allowlist hint. An unreadable wallet or a malformed monthly amount fails the whole mapping. A gross balance alone cannot stand in for available funds.

[Setup and interpretation](README.md)
