# CodeBuddy: design

Contributor research for the CodeBuddy provider (`codebuddy`). User-facing setup is in [README.md](README.md). Added 2026-12-20.

## As data

CodeBuddy is `Modules/Providers/Resources/Providers/codebuddy.json` and `codebuddy-credits.js`, run by the generic [engine](../../architecture/ENGINE_DESIGN.md); no Swift names it.

- **Key** — the JWT the CodeBuddy CLI/IDE wrote at `auth.accessToken` in its login-state file; a `CODEBUDDY_AUTH_TOKEN` environment variable; or a token pasted into ClaudeBar (`apiKey`, account scope). The login-state file also names the site in `auth.domain`, so the token is only ever sent to the site that issued it.
- **Fetch** — one `POST https://{{domain}}/billing/meter/get-user-resource-summary` with `Authorization: Bearer {{token}}`. The body is a fixed JSON object. `domain` comes from the same file as the token; for an environment or pasted token it comes from the `site` setting (China / International).
- **Mapping** — `codebuddy-credits.js` sums the `CycleRemainCapacity` / `CycleTotalCapacity` of every package and reads `TotalCredits`. Every amount is a decimal **string**; the script converts and validates them and keeps the decimal text for Swift.
- **Money** — the `Credits` meter is `left: { money, of }` when the packages state a total; without a total it is a balance with no percentage (the `Left` law). `currency` is `credits`, which the app spells as `CREDITS 598.15`. There is no reset or window in the response, so neither is invented.

## Sources

The CLI has no public "balance" command: `/cost` and `stream-json`'s `usage_update` only report what a session **spent**. The remaining balance is read by the website's own "Packages & credits" page through this private endpoint. It is not documented by CodeBuddy and may change; the path and field names below were verified against the live service on 2026-12-20 with a CLI login.

| Site | `auth.domain` in the login file | Request |
|---|---|---|
| China (default for this CLI) | `www.codebuddy.cn` | `POST https://www.codebuddy.cn/billing/meter/get-user-resource-summary` |
| International | `www.workbuddy.ai` | `POST https://www.workbuddy.ai/billing/meter/get-user-resource-summary` |

A `/v2/` prefix on the summary path answers `404` on the China site; the non-`/v2` path is the one used. The equivalent resource-detail endpoint is `/v2/billing/meter/get-user-resource` (China) and `/billing/meter/get-user-resource` (International) — the summary endpoint is the same on both.

The request needs a non-default `User-Agent`: the site answers `403` (`code 10085`) to a request without one (including the default Python/URLSession agent). The definition sends `User-Agent: ClaudeBar`, which the site accepts.

Request body (fixed):

```json
{ "PageNumber": 1, "PageSize": 100, "ProductCode": "p_tcaca", "Status": [0, 3],
  "PackageEndTimeRangeBegin": "2026-01-01 00:00:00", "PackageEndTimeRangeEnd": "2027-12-31 23:59:59",
  "OnlyValidPeriod": true }
```

`ProductCode` is fixed at `p_tcaca`. The date range filters packages by expiry; the summary endpoint returns the current cycle regardless, so a wide range is used.

## Login-state file

macOS: `~/Library/Application Support/CodeBuddyExtension/Data/Public/auth/Tencent-Cloud.coding-copilot.info`
Linux: `~/.local/share/CodeBuddyExtension/Data/Public/auth/Tencent-Cloud.coding-copilot.info` (or `$XDG_DATA_HOME`)
Windows: `%LOCALAPPDATA%\CodeBuddyExtension\Data\Public\auth\Tencent-Cloud.coding-copilot.info`

The CLI and the desktop IDE share this directory. The file is a JSON object; the two fields used are:

```jsonc
{
  "auth": {
    "accessToken": "eyJhbGciOiJS…",       // bearer token, ~30 days
    "domain": "www.codebuddy.cn",          // site that issued it
    "tokenType": "Bearer"
  },
  "account": { "uid": "…", "nickname": "…" }
}
```

- `CODEBUDDY_CLI_AUTH_FILE` may point at a different file; the definition reads that path first when set.
- Newer desktop builds can encrypt the token (`{"$wbEncrypted":1,...}`); its key is only in the running process. In that case the environment variable or a pasted token is the fallback.
- `match` on `domain` limits the site to the two official hosts, so a token can never be sent to a host named by an arbitrary file.

## Response and mapping

```json
{
  "code": 0,
  "msg": "OK",
  "data": {
    "Packages": [
      { "PackageCode": "TCACA_code_007_nzdH5h4Nl0", "CycleTotalCapacity": "100",
        "CycleRemainCapacity": "100", "CycleUsedCapacity": "0", "CapacityUnit": "credits" },
      { "PackageCode": "TCACA_code_008_cfWoLwvjU4", "CycleTotalCapacity": "500",
        "CycleRemainCapacity": "498.15", "CycleUsedCapacity": "1.85", "CapacityUnit": "credits" }
    ],
    "TotalCredits": "598.15",
    "SubscriptionPackageName": "体验版",
    "IsPaidUser": false,
    "CreditGroups": [
      { "Kind": "plan_base", "CycleTotalCapacity": "500", "CycleRemainCapacity": "498.15",
        "CycleUsedCapacity": "1.85", "CapacityUnit": "credits" }
    ]
  }
}
```

- All `Capacity*` / `TotalCredits` values are strings with long decimals (`461.50000017`). Convert with `Number()`, keep the original text for the meter, and round only for display.
- Remaining = sum of `Packages[].CycleRemainCapacity`; total = sum of `Packages[].CycleTotalCapacity`. `TotalCredits` is used as a fallback for remaining when no package answers. A package with a non-finite or negative capacity is rejected, not treated as zero.
- `SubscriptionPackageName` is put in `resetText` next to the counts so the card says what plan the credits belong to. It is not a reset time.
- No `resetsAt`, no `windowSeconds`: the response says nothing about when credits refill, so neither is guessed.
- `code != 0` → `parseFailed` with the response's `msg`; a non-object response → `parseFailed`. `code == 0` with no packages and no `TotalCredits` → no quotas; `TotalCredits: "0"` is a depleted balance, not an error.

## Errors and gotchas

- `401` / `403` → `sessionExpired` with a "Run `codebuddy login`" hint. A token from the International site sent to the China site is `401`: the `site` setting must match the account for an environment/pasted token. The login-state file avoids this by carrying its own `domain`.
- `429` → rate limited (the engine always reads a 429 that way).
- The CLI is not run and no prompt is sent. Only a read-only billing query is made, to the host that issued the token.
- `CODEBUDDY_INTERNET_ENVIRONMENT=internal` selects the China site for the CLI; the definition does not need it because the login file names the site.
