# Z.ai: design

Research notes for Z.ai (GLM Coding Plan), from the code, [#22](https://github.com/tddworks/ClaudeBar/pull/22), [#181](https://github.com/tddworks/ClaudeBar/pull/181) and [#240](https://github.com/tddworks/ClaudeBar/pull/240).

## Source

`GET <platform>/api/monitor/usage/quota/limit` with `Authorization: Bearer <key>`, `Accept-Language: en-US,en`. HTTP 401/403 → *Key needed*.

| Base URL seen in Claude's config contains | Platform queried |
|---|---|
| `api.z.ai` | `https://api.z.ai` |
| `open.bigmodel.cn` | `https://open.bigmodel.cn` (Zhipu) |
| `dev.bigmodel.cn` | `https://dev.bigmodel.cn` |

## As data

Z.ai is `Modules/Providers/Resources/Providers/zai.json` and `zai-usage.js`, run by the generic [engine](../../architecture/ENGINE_DESIGN.md); no Swift names it. Ported from #392.

- **The key and its host travel together.** The credential is a `firstOf`: the saved `apiKey` setting, Claude Code's settings file, then an environment variable. Each one yields a `token` and a `baseURL`, and the request goes to `https://{{baseURL#host}}/api/monitor/usage/quota/limit`. A saved key or an environment key gets its `baseURL` from the `platform` choice setting (`with`); the file gives its own.
- **A file key is used only for a Z.ai host.** `jsonFile` reads `env.ANTHROPIC_AUTH_TOKEN`/`env.ANTHROPIC_BASE_URL`, then `providers[0].api_key`/`base_url`, then top-level `api_key`; `match` refuses the record unless `baseURL` is on `api.z.ai`, `open.bigmodel.cn` or `dev.bigmodel.cn` (anchored, so `api.z.ai.example.com` is not one). The old probe also searched the whole file for a host, which could pair one entry's key with another's URL; that's gone, as is the `claude`-on-PATH check, which the quota API never needed.
- **Environment.** `glmAuthEnvVar` defaults to `ZAI_API_KEY`. The lookup says `"loginShell": true`, so the engine's login-shell port reads it: the app's environment first, then the login shell through `ShellEnvironment` and `LoginShellEnvironment`, whose name check and markers are unchanged (#170). Only this lookup asks the shell — availability checks run the same lookup, and no other provider's lookup waits for a shell.
- **Errors.** 401 and 403 are *Key needed*; no key anywhere is *Key needed*.
- **Accounts.** An added account is a key and a platform; the file and the environment are this Mac's, so it never reads them (#577).
- **Compatibility.** The saved key moves from its old Keychain name through `ProviderVault.legacyKeys`; `zai.configPath` and `zai.glmAuthEnvVar` are already `<id>.<setting>`. A leading `~` in the path is now expanded.

## Response

```json
{
  "code": 200,
  "data": {
    "limits": [
      { "type": "CREDIT_LIMIT", "unit": 3, "number": 5, "usage": 2000,
        "currentValue": 0, "remaining": 2000, "percentage": 0 },
      { "type": "CREDIT_LIMIT", "unit": 6, "number": 1, "usage": 10000,
        "currentValue": 2004, "remaining": 7995, "percentage": 20,
        "nextResetTime": 1786112351998 }
    ],
    "level": "lite"
  },
  "success": true
}
```

(A `lite` account, from #240, values redacted.) Only `type`, `unit`, `percentage` (percent **used**, clamped to 0–100) and `nextResetTime` are read. `nextResetTime` is epoch milliseconds as a number; ISO 8601 strings and epoch-seconds strings are accepted too.

### `unit` decides the window

Several entries share one `type` and differ only by `unit`. Mapping observed on the GLM Coding Plan, May 2026:

| `type` | `unit` | Shown as |
|---|---|---|
| `TIME_LIMIT` | any (seen: 5) | MCP (tools) |
| `TOKENS_LIMIT` / `CREDIT_LIMIT` | 3 | 5-hour session (window 5 h) |
| `TOKENS_LIMIT` / `CREDIT_LIMIT` | 6 | Weekly (window 7 d) |
| `TOKENS_LIMIT` / `CREDIT_LIMIT` | 7 | Monthly (plan-dependent, rare) |
| `TOKENS_LIMIT` / `CREDIT_LIMIT` | missing | 5-hour session (responses before `unit` existed) |
| `TOKENS_LIMIT` / `CREDIT_LIMIT` | other | "Tokens (unit N)" / "Credits (unit N)", kept rather than dropped |

Only units 3 and 6 state a window; the rest have none rather than a guessed one (the Window law). Other types are skipped. If nothing is left → "No recognized quota types found".

History:

- Before #181 (0.4.61) every `TOKENS_LIMIT` became the session quota, so the weekly entry, the cap GLM users care about most, overwrote or was overwritten by the 5-hour one.
- Credit-based tiers report `CREDIT_LIMIT` with the same `unit` meanings. Before #240 (0.4.75) every entry fell through to "skip", and the probe failed on a valid HTTP 200.

## Usage history: the monitor's usage series (research)

Probed on 2026-12-10, read-only, on `open.bigmodel.cn` with the key of a credit-based `pro` plan (values redacted). It is the same key and host as the quota, and both `Authorization: Bearer <key>` and the bare key are accepted. ZCode's [quota doc](https://github.com/zai-org/ZCode/blob/main/docs/bigmodel-coding-plan-usage-quota.md) and [provider](https://github.com/zai-org/ZCode/blob/main/packages/services/src/usage-stats/providers/bigmodelUsageQuotaProvider.ts) confirm that `api.z.ai` and `open.bigmodel.cn` share the same monitor service, paths and payload (and `zai-org/zai-coding-plugins`'s `query-usage.mjs` queries `/api/monitor/usage/model-usage` identically on both hosts), so `accountUsage` sets `zone: "Asia/Shanghai"` directly instead of gating on `platform`. Not probed live: a Team plan (`type=2`) and token-based plans. None of this is in Z.ai's API reference; ZCode, Z.ai's own client, reads it for its *Coding Plan* usage page.

`GET <host>/api/monitor/usage/model-usage?startTime=…&endTime=…` answers what the account used, per model, as a series.

| | Observed |
|---|---|
| `startTime`, `endTime` | `yyyy-MM-dd HH:mm:ss` on the vendor's clock. A date alone, ISO 8601 or a missing bound is refused |
| The largest range | 32 days; 33 is refused |
| Grain | hourly up to 8 days, daily from 9; the answer names it in `granularity` |
| The clock | Asia/Shanghai on this host: at 17:50 CST the last bucket of the day was `17:00`. A day's hourly buckets add up to its daily one |
| The end of a range | the whole of its last day: a range ending at `01:59:59` is answered through the current hour |
| Empty buckets | present. An idle day is `0`, never missing |
| Several logins | two accounts' keys answer two different series |
| How far back | a window of up to 32 days, as far back as the account has usage. The account probed has none before late August 2026; whether that is the plan's first day or the vendor's retention was not told apart |
| A bad range | HTTP 200 with `code: 500` and `success: false`, never an HTTP error |
| Rate | none of about fifty calls in five minutes was refused, which says nothing about the limit |

The daily answer, on an invented account:

```json
{
  "code": 200, "msg": "Operation successful", "success": true,
  "data": {
    "x_time": ["2026-12-08", "2026-12-09", "2026-12-10"],
    "modelCallCount": [0, 400, 120],
    "tokensUsage": [0, 12000000, 3000000],
    "totalUsage": {
      "totalModelCallCount": 520, "totalTokensUsage": 15000000,
      "modelSummaryList": [
        { "modelName": "GLM-5.4", "totalTokens": 5000000, "sortOrder": 1 },
        { "modelName": "GLM-5.3-Flash", "totalTokens": 10000000, "sortOrder": 2 }
      ]
    },
    "modelDataList": [
      { "modelName": "GLM-5.4", "sortOrder": 1, "totalTokens": 5000000, "tokensUsage": [0, 4000000, 1000000] },
      { "modelName": "GLM-5.3-Flash", "sortOrder": 2, "totalTokens": 10000000, "tokensUsage": [0, 8000000, 2000000] }
    ],
    "modelSummaryList": [
      { "modelName": "GLM-5.4", "totalTokens": 5000000, "sortOrder": 1 },
      { "modelName": "GLM-5.3-Flash", "totalTokens": 10000000, "sortOrder": 2 }
    ],
    "granularity": "daily"
  }
}
```

- `x_time` lines up with every series: `tokensUsage`, `modelCallCount` and each `modelDataList[].tokensUsage`. The per-model series add up to the day's total — every one of thirty days checked.
- Hourly, `x_time` reads `2026-12-10 17:00`, with all 24 hours of a past day.
- `GET /api/monitor/usage/tool-usage` takes the same parameters and answers MCP calls the same way (`networkSearchCount[]`, `webReadMcpCount[]`, `zreadMcpCount[]`).
- `credit-usage/activity` and `credit-usage/usage-detail`, which ZCode reads as well, answer 404 on this host, so nothing splits a bucket's tokens into cached, uncached and output.

Where the field names come from, ZCode's own reading: its [mapper](https://github.com/zai-org/ZCode/blob/main/packages/services/src/usage-stats/providers/bigmodelUsageMonitorMapper.ts) and its [ranges](https://github.com/zai-org/ZCode/blob/main/packages/services/src/usage-stats/providers/bigmodelUsageMonitorRange.ts).
