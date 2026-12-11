# Account usage — design

> Applies [the design](../../../architecture/ARCHITECTURE.md) to Usage History:
> the words and laws are the model's ([CANONICAL §2.1, §5](../../../architecture/CANONICAL_MODEL.md#5--the-laws-on-the-node-that-owns-them));
> this says how it runs. Users: [README.md](README.md). How it was found:
> [storm.md](storm.md). This Mac's usage: [daily-usage](../daily-usage/design.md).
> The vendor's facts: [Z.ai's monitor](../../../providers/zai/design.md#usage-history-the-monitors-usage-series-research).

> **Status: BUILT** 2026-12-11, reshaping
> [#761](https://github.com/tddworks/ClaudeBar/pull/761). Mockup (mock data):
> [design-concept/vendor-usage](../../../../design-concept/vendor-usage/index.html).

## 1 · What a person asks, and what is true

A Z.ai subscriber asks **how much did my account use, day by day?** Most of it
happened somewhere else — the web chat, a phone, another computer — so no log
on this Mac holds it. The vendor does, and answers it to the account's key.

ClaudeBar already answers **how much did my tools on this Mac use?** from their
logs ([daily-usage](../daily-usage/design.md)). Both are *Usage* — one
question, *what was used, day by day?* — asked of two **scopes**:

| Scope | The screen | The source that is the truth for it |
|---|---|---|
| **this Mac** | *This Mac* · 本机用量 | the tools' logs here: they record what this Mac did |
| **the account** | *Account usage* · 账号用量 · *reported by Z.ai* | the vendor's count: it covers every device; no log here can fill it in |

**Scope first, then the source.** Neither local nor remote wins in general:
the scope asked decides which source is the truth. And since one request can
be in both counts — Claude Code on this Mac pointed at Z.ai — the two are
shown side by side, each named by its scope, and never added.

## 2 · The structure

```text
ProviderDefinition  (data)
├── dataSources: [DataSourceDefinition]          HOW MUCH IS LEFT → Usage                     unchanged
├── usageHistory: UsageLog.Definition?           THIS MAC — what its tools logged             unchanged
└── accountUsage: AccountUsage.Definition?       THE ACCOUNT — what its vendor reports
    ├── zone                                     the vendor's clock; a setting fills it
    └── dataSource: DataSourceDefinition         an ordinary one, without `fallback`
        ├── credential: { "same": "<kind>" }     the quota's key, found as this login finds it
        ├── fetch                                any kind the engine runs · {{range.start}} {{range.end}}
        └── mapping → [PeriodUsage]              a mapping answers Usage OR a series

Account  (a login)
├── usage · sync                                 the quota                                     unchanged
├── usageHistory: UsageHistory?            ◆     this Mac's usage                              unchanged
└── accountUsage: AccountUsage?            ◆     CAPABILITY — nil when not declared; no zone filled, nothing read
    ├── calendar                           ◇     the vendor's: days are its days, labelled with its zone
    ├── report · lastThirtyDays · lastTwentyFourHours  ◇   what the page draws, as last read
    ├── sync                               ◇     .notRead · .read(at) · .failed(DataSourceError)
    └── read()                                   two asks — the last 30 days, the last 2 — at most once a minute

Quotas  (kernel)
├── PeriodUsage                            ◇     period (start ..< end) · model? · spend — what one model used in one period
└── Days(periods:calendar:)                      the one rule from periods to days and hours
```

No new context: Usage History answers *what was used, day by day?*, for two
scopes. Recap and the Leaderboard read `usageHistory`, as they always have.

## 3 · A series is a data source's answer

The engine already knows how to find a key, ask with it, and read the answer —
`DataSource`: credential, fetch, mapping, the three steps a failure names
(*Couldn't read your key · Couldn't connect · Couldn't find the numbers*),
every fetch kind. Its mapping answers one question today, *how much is left?*.
The account's usage is the same pipeline answering a second one:

- **A mapping may answer a series.** A script returns period usage instead of
  quotas; the rest of the data source is unchanged.
- **`{{range.start}}` and `{{range.end}}`** are filled with the range asked,
  `yyyy-MM-dd HH:mm:ss` on the series' `zone`, wherever a fetch fills the
  key's values — `{{token}}` — today an HTTP request's URL, headers and body.
  A fetch that takes no key values (a JSON-RPC call's `params`, a command's
  arguments) can't carry a range yet: it gets one with the first series that
  needs it.
- **`credential: { "same": "<kind>" }`** reads with the lookup of the
  provider's data source of that kind, as this login resolves it: an added
  login asks about its own account with its own key. The series' host is
  among the key's destinations (`keyDestinations`), so an import names it
  before it asks for a key — Z.ai's is the quota's own host.
- **No `fallback`.** A data source of the quota may fall back to another; an
  account's series may not, so its number is never quietly replaced by one of
  another scope. A definition that declares one is refused.

```jsonc
// zai.json
"accountUsage": {
  "zone": "{{setting.platform.zone}}",
  "dataSource": {
    "kind": "accountUsage",
    "credential": { "same": "api" },
    "fetch": { "http": {
      "url": "https://{{baseURL#host}}/api/monitor/usage/model-usage?startTime={{range.start}}&endTime={{range.end}}",
      "headers": { "Authorization": "Bearer {{token}}", "Accept-Language": "en-US,en" } } },
    "mapping": { "script": { "file": "zai-account-usage.js" } }
  }
}
```

The `platform` setting gains `zone` on the platform that was probed
(`zhipu`: `Asia/Shanghai`). A platform with none leaves `{{setting.platform.zone}}`
unfilled, and the login's account usage reads nothing — asked again at each
read, so a platform changed in Settings is followed without a restart.

## 4 · Periods, days and hours

A script returns what the vendor counted, one period usage per period and model — the
*hour* of *Hourly usage*, the *day* of *Daily usage*:

```js
// zai-account-usage.js — read(answer) → { periods: [...] }
// { start: "2026-12-10 17:00", end: "2026-12-10 18:00", model: "GLM-5.4", tokens: { total: 4000000 } }
```

- `start` and `end` are read on the series' clock; a refused answer is
  thrown, never returned empty; a period of zero tokens is left out. `end` may be left out when `start`
  says the length: a date is a day, a date and hour an hour.
- `Days(periods:calendar:)` puts a period on the day of the **vendor's**
  calendar it starts in, by model. Periods shorter than a day give the day's
  hours; a day made of day-long periods says its hours were not kept. Days are
  the vendor's, and the page says so: *days in CST*. On the page each day is
  drawn on the date it names, on the person's calendar, so a chart in the
  person's zone never moves it to the day before.
- What a period doesn't say is not on the page: no cost, cache or projects
  unless a period states them; no sessions or working time — a vendor counts
  totals, not requests. `Days.units` offers what the days hold.

## 5 · Reading

`AccountUsage.read()` runs when the page does, never in the background:

1. **The last 30 days** — one ask; the vendor answers days.
2. **The last 2 days** — one ask; the vendor answers hours: today
   against yesterday, and the last twenty-four hours.

At most once a minute, whether the vendor answered or not: a page opened again
within it draws what was read, and two pages opening at once share one read.
The vendor keeps the history, so nothing is kept here — no ledger, no windows.
A platform that names no clock has nothing to read, and nothing another
platform answered stays on screen.

**A read that fails** keeps nothing from it. `sync` becomes
`.failed(error)`, and the section says *Couldn't connect* (the step's words)
under its title, with *last read 17:50*, and draws the last read dimmed. It is
never filled with this Mac's numbers.

## 6 · The page

```text
Z.ai · Zhipu
  quota cards
  ACCOUNT USAGE · reported by Z.ai · days in CST
    Token Usage vs yesterday · Daily usage — 30 days · Hourly — 24 h
    ⚠ Couldn't connect · last read 17:50        (dimmed; never this Mac's numbers)

Claude
  quota cards
  THIS MAC · from Claude Code's logs
    Cost · Token Usage · Working Time · Daily usage …
```

Each section is titled by its scope — the *This Mac* title is new on every
login's usage section — and draws the same cards and charts from `Days`. The
words are the App's; the views only render what each handle publishes.

## 7 · The pieces

| Piece | Job |
|---|---|
| `Mapping` answers a series (`DataSources`) | a script's `periods`, read on the series' clock |
| `{{range.start}}` · `{{range.end}}` (`DataSources`) | the range asked, filled in the fetch |
| `CredentialLookup.same(kind)` (`DataSources`, resolved in `Providers`) | the quota's key for the series |
| `PeriodUsage` · `Days(periods:calendar:)` (`Quotas`) | what one model used in one period; days and hours from periods |
| `AccountUsage` + `AccountUsage.Definition` (`Providers`) | the capability: two asks, `sync`, what the page draws; refuses a `fallback` |
| `Account.accountUsage` · `keyDestinations` (`Providers`) | the handle; where the key goes |
| the usage sections (`App`) | titled by scope; the failure line |
| `zai.json` · `zai-account-usage.js` | the data |

Not edited: `UsageLog`, `DayAggregator`, `DailyUsageStat`, `Recap`, `Recaps`,
the leaderboard, the webhook, the local API.

## 8 · Not done, and why

| Instead | Why not |
|---|---|
| the vendor's series as a fourth `usageHistory` log (#761) | another scope pushed into this Mac's days: every reader had to ask which it held |
| this Mac's numbers when the vendor can't answer | the scope would change without the person knowing |
| adding the two counts in a recap or on the leaderboard | one request can be in both |
| a ledger, window planning, a lookback | the vendor keeps the history; two asks cover 30 days |
| a year heatmap for the account | twelve asks and a ledger, and nobody has asked |
| Z.ai on `api.z.ai`, `dev.bigmodel.cn` | not probed: no known clock, no account usage |
| DeepSeek, OpenAI, Anthropic | DeepSeek takes the web sign-in's token; the others an admin key |
