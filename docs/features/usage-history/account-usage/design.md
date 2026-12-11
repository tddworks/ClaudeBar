# Account usage — design

> Applies [the design](../../../architecture/ARCHITECTURE.md) to Usage History:
> the words and laws are the model's ([CANONICAL §2.1, §5](../../../architecture/CANONICAL_MODEL.md#5--the-laws-on-the-node-that-owns-them));
> this says how it runs. Users: [README.md](README.md). What a login's tools
> on this Mac used: [daily-usage](../daily-usage/design.md). The facts it
> rests on were probed: [Z.ai's monitor](../../../providers/zai/design.md#usage-history-the-monitors-usage-series-research).

> **Status: PROPOSED** 2026-12-11. It reshapes
> [#761](https://github.com/tddworks/ClaudeBar/pull/761), which read the
> vendor's series as a fourth kind of `usageHistory` log; §2 says why it is a
> capability of its own. Mockup (mock data):
> [design-concept/vendor-usage](../../../../design-concept/vendor-usage/index.html).

## 1 · What a person asks, and what is true

A Z.ai subscriber asks **how much did my account use, day by day?** Most of
it happened somewhere else — a phone, the web chat, another computer — so no
log on this Mac holds it. One party knows: the vendor, whose own usage page
charts it, and whose API answers it to the account's key.

ClaudeBar already answers a neighbouring question, *what did my tools on this
Mac use?* ([daily-usage](../daily-usage/design.md)). The two look alike on
screen — tokens by day, by model, by hour — and differ in every fact:

| | What my tools on this Mac used (`usageHistory`) | What my account used, as the vendor counts it (`accountUsage`) |
|---|---|---|
| Where it is | files and databases on this Mac | the vendor's API, asked with the login's key |
| One record | one request | a total: an hour's or a day's, per model |
| Sessions, working time, projects, cache, cost | when the log says them | none — the vendor says none of them |
| Can a read fail? | hardly: a file that isn't there is an empty day | yes: offline, a key refused, an answer that changed |
| Whose clock cut the day | the Mac's | the vendor's |
| Added up across logins (recap, leaderboard) | yes | **never**: a tool on this Mac pointed at the vendor is in both |
| How it is read | a log | **a fetch** — credential, request, mapping — as a quota is |

So it is its own capability: **account usage**, declared `accountUsage` in the
definition, reached as `account.accountUsage`, `nil` when not declared.

## 2 · Why not a fourth kind of log

Read as a `usageHistory` log, the vendor's series could stand in for the
other logs in none of the ways that matter (Liskov): it throws where they
don't, knows no sessions, cuts days on another clock, and must not be summed.
Every reader of `usageHistory` then had to ask which kind it held — a
`countsAnAccount` flag in `Recaps` and the leaderboard, `grain` in the
aggregator, `sessionCount: Int?` through `Days`, `Recap`, the webhook and the
local API, a throwing `LogReader` and a `summingVersion` that re-read every
person's year of logs. One vendor edited fifteen types.

As a capability of its own, none of that exists: what sums logins reads
`usageHistory`, which never holds an account's count, so *shown, never
summed* holds by construction. `UsageLog`, `LogRecord`, `DayAggregator`,
`Days`, `Recap`, `Recaps`, the leaderboard, the webhook and the local API are
not edited.

## 3 · The tree

```text
Account
├── usageHistory: UsageHistory?          what this login's tools on this Mac used — unchanged
└── accountUsage: AccountUsage?  ◆       CAPABILITY — WHAT THE ACCOUNT USED, AS THE VENDOR COUNTS IT.
    │                                    `nil` when the definition declares no `accountUsage`
    ├── report · lastThirtyDays ·        what the page draws, as `usageHistory` publishes them
    │   lastTwentyFourHours · lastYear   (`DailyUsage`, §8); each stays as last read
    ├── state: ReadState  ◇              .notRead · .read · .failed(DataSourceError) — the step
    │                                    names the trouble (lookup · fetch · mapping), as a quota's does
    ├── read() · readYear()              the page's reads, when it is on screen — never in the background
    ├── ledger: DayLedger  ◇             REUSED — closed days kept; after the first read, one request
    └── series: AccountSeries  ◆         HOW TO ASK — DataSources, from the definition's `accountUsage`
        │                                filled with this login's values; days(in:) throws
        ├── credential                   the `with` data source's lookup, as this login resolves it
        ├── request · script             REUSED workers: HTTPFetcher, the mapping's QuickJS rules
        ├── windows: VendorWindows  ◇    what to ask: the vendor's days and hours, never overlapping (§5)
        └── Bucket  ◇                    .hour(at, model, tokens) · .day(date, model, tokens) (§4)
```

## 4 · Buckets, and the day each falls on

A vendor answers **buckets**: so many tokens of one model in one hour, or in
one day. The case carries what it knows:

```swift
enum Bucket { case hour(at: Date, model: String, tokens: Int)
              case day(date: DateComponents, model: String, tokens: Int) }
```

- **A day bucket falls on the date it names.** The vendor cut it on its
  clock, and it cannot be cut again — as Claude Desktop's daily total
  ([other-apps](../daily-usage/other-apps-design.md)) falls on its date.
- **An hour bucket falls on the local day and hour its moment is in**, as any
  request does.
- **Every moment the vendor counted is counted once.** The windows (§5) never
  ask one vendor hour as both a day and an hour, so no day ever adds a day
  bucket to the hours inside it.
- A day built from buckets has its tokens per model and — when every bucket
  of it is an hour — its hours. It has no cost, no cache split, no project,
  and no sessions or working time: the card offers what a day knows
  (`Days.units`, `hasModels`, `report.hasWorkingTime`), and nothing that
  shows sessions reads account usage (§7).

`Bucket.days(in: range, calendar:)` turns buckets into `DailyUsageStat`s.
It is its own code and never `DayAggregator`'s, which sums requests.

## 5 · What to ask: `VendorWindows`

The vendor takes `yyyy-MM-dd HH:mm:ss` on its own clock, answers hours for a
window of up to `hours` days and day totals beyond, refuses more than `days`
days, and answers **the whole of a window's last day**. `VendorWindows` is a
value, planned on the **vendor's calendar**, from `since` to now:

```text
vendor days ─┬──────── day windows (≤ `days` each, oldest first) ───────┬── hours ──► now
             since's vendor day                                         start of the vendor day
                                                                        holding local yesterday's start
```

- **Hours** from the start of the vendor day that holds the start of the
  Mac's yesterday, to now. Local yesterday and today are then built from hours
  alone, so the last twenty-four hours always know their hours. That is two
  to three vendor days, inside the `hours` limit wherever the Mac is.
- **Days** for every whole vendor day before that, in windows of at most
  `days`, each ending on the last whole vendor day before the next begins —
  so no window's "whole last day" is also another's first or the hours'.
- **Once a minute**: the cards, the chart and a year read in one popover ask
  the same open hours; the series answers them from one request, by window.

A Mac on the vendor's clock gets exactly the vendor's days. A Mac sixteen
hours away gets the vendor's dates for its closed days, local days for
yesterday and today, and every token once. The test is written for a far
zone, not a neighbouring one.

## 6 · The definition

```jsonc
// zai.json — beside dataSources
"accountUsage": {
  "with": "api",                                   // the data source whose key and host it reads with
  "request": {
    "url": "https://{{baseURL#host}}/api/monitor/usage/model-usage",
    "headers": { "Authorization": "Bearer {{token}}", "Accept-Language": "en-US,en" },
    "query": { "startTime": "{{since}}", "endTime": "{{until}}" }
  },
  "zone": "{{setting.platform.zone}}",             // the vendor's clock; none → no account usage
  "hours": 8,                                      // the longest window still answered in hours
  "days": 32,                                      // the longest window one request may ask
  "script": "zai-account-usage.js"                 // read(answer) → [bucket]
}
```

- **The key is the data source's own.** `with` names a data source by its
  `kind`; the series reads with that source's credential as this login
  resolves it (the definition answers `credential(forAccount:)`). An added
  login asks about its own account with its own key. The request's host joins
  `keyDestinations`, so an import says where the key goes.
- **`zone`** comes from the `platform` choice. A platform with no probed clock
  fills none, and the login has no `accountUsage` — `nil`, never a series that
  reads empty. Today: `open.bigmodel.cn`, `Asia/Shanghai`.
- `hours` and `days` are required: they are the vendor's facts, not the
  reader's defaults.
- **The script** is a mapping script by every rule (QuickJS, no file, network
  or process, never sees the key). It returns buckets —
  `{ "hour": "2026-12-10 17:00" | "day": "2026-12-10", "model": "GLM-5.4", "tokens": 4000000 }` —
  and **throws** on a refused answer: a read that failed is not an empty day.
  A bucket of zero tokens is no bucket.

## 7 · A read that fails, and who reads it

- `AccountSeries.days(in:)` throws the `DataSourceError` a quota fetch raises
  for the same trouble: *Couldn't read your key · Couldn't connect · Couldn't
  find the numbers*.
- `AccountUsage.read()` and `readYear()` catch it: `state` becomes
  `.failed(error)`, nothing is published or kept from that read, and what was
  last read stays. Only the page's reads set `state`.
- **Who reads it:** the login's own section of the popover, and nobody else.
  `Recaps`, the leaderboard's token logs, the webhook and the local API read
  `usageHistory`, as before. Showing account usage in the local API is its own
  change, with its own payload (no sessions).

## 8 · The page

Both capabilities publish what the usage section draws through one narrow,
read-only protocol in `Providers`:

```swift
@MainActor protocol DailyUsage: AnyObject {
    var report: DailyUsageReport? { get }
    var lastThirtyDays: Days? { get }
    var lastTwentyFourHours: RecentHours? { get }
    var lastYear: Days? { get }
    var hasCost: Bool { get }
    var failure: DataSourceError? { get }   // UsageHistory: always nil — a log here doesn't fail
    func read() async
    func readYear() async
}
```

The section view takes a `DailyUsage` and a title. A login with
`usageHistory` shows it, a login with `accountUsage` shows it, and a login
with both shows two sections under their own titles. The view never compares
the two or asks which kind it holds. On a failure the section says *Usage not
updated · Couldn't connect* under its title, with the detail, and dims what it
last read. The words are the App's (`RefreshReport.headline(for:)`).

`QuotaMonitor` reads `accountUsage` when it reads `usageHistory` — with a page,
never in the background.

## 9 · The pieces

| Piece | Job | From today's |
|---|---|---|
| `AccountSeries` + `AccountSeries.Definition` (`DataSources`) | the definition's `accountUsage`; `days(in:)` asks the windows, maps the answers, sums the buckets; throws | — (new; #761's `HTTPLogReader`, reshaped) |
| `VendorWindows` (`DataSources/Internal`) | the requests, on the vendor's calendar, never overlapping | — (new) |
| `Bucket` (`DataSources/Internal`) | an hour's or a day's total; the day it falls on; `days(in:calendar:)` | — (new) |
| `AccountUsage` (`Providers`) | the login's capability: `state`, ledger, `read()`, `readYear()`; `DailyUsage` | — (new) |
| `DailyUsage` (`Providers`) | what the usage section draws; `UsageHistory` conforms | a protocol over what it publishes |
| `ProviderDefinition.accountUsage` · `credential(forAccount:)` · `keyDestinations` | the declaration, the key it reads with, where the key goes | one more block |
| `Accounts` | hands each login its `accountUsage`, as it does `usageHistory` | one more handle |
| `zai.json` `accountUsage` + `zai-account-usage.js` | the data | — (new) |
| the usage section (`App`) | drawn per `DailyUsage`, titled; the failure line | takes a `DailyUsage` |

Not edited: `UsageLog`, `LogReader`, `LogRecord`, `DayAggregator`,
`DailyUsageStat`, `Days`, `Recap`, `Recaps`, `MonitorTokenLogs`, the webhook,
the local API.

## 10 · Not done, and why

| Instead | Why not |
|---|---|
| a fourth `usageHistory` log (#761) | §2: it can stand in for a log in none of the ways that matter, so every reader had to ask which it held |
| every day cut on the Mac's clock, from hours | about four requests for thirty days and forty-six for a year, for Macs off the vendor's clock; a day the vendor names is that date |
| account usage in a recap or on the leaderboard | it counts a tool's tokens twice wherever the tool is pointed at the vendor. It takes a rule for whose a model's tokens are |
| account usage in the local API | nothing asks yet; it would need a payload without sessions |
| Z.ai on `api.z.ai` or `dev.bigmodel.cn`, a Team plan | not probed: a platform without a known clock has no account usage |
| DeepSeek's usage per key | it takes the web sign-in's token, which no definition can look up ([DeepSeek](../../../providers/deepseek/design.md#usage-history-an-api-key-reads-none-research)) |
| MCP calls (`tool-usage`) | they are the `TIME_LIMIT` quota's own count, not tokens |
