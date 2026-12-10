# Daily usage — design

> Applies [the design](../../../architecture/ARCHITECTURE.md) to Usage History:
> the words and laws are the model's ([CANONICAL §1, §5](../../../architecture/CANONICAL_MODEL.md#5--the-laws-on-the-node-that-owns-them));
> this says how it runs. Users: [README.md](README.md). How duplicates are
> found: [dedup.md](dedup.md). Claude Desktop beside a login:
> [other-apps-design.md](other-apps-design.md). A vendor's own usage series: §9.

## 1 · What a person asks, and what is true

A person asks **"how much did I use, day by day?"** *TODAY'S USAGE* (today
against yesterday) and a *Daily token usage — last 30 days* chart (input,
output, cache read and cache write per day, two axes) are **two views of that
one answer**: the last two days, and the last thirty. So the model is a
**series of days**, and a view is a range the page asks for:

```swift
account.usageHistory?.days(in: .last(2))    // TODAY'S USAGE
account.usageHistory?.days(in: .last(30))   // the chart; every date present, empty days included
```

A `Day` is **the sum of its lines**: one line per model, a line holding
what the day holds — tokens by kind and cost (ESTIMATED unless the log
states it) — so a chart can stack by model and still add up to the day.
Records with no model form one unnamed line. Sessions, working time and
cache savings stay the day's own. Nothing about "today and yesterday" is a
type; a range of days is one answer, `Days`, and every view is a question
asked of it — which models, in order; a day's lines, largest first; each
model's part of the range, and of one day in the range's rows; its
total in a unit; which units it offers.

A unit is **cost, tokens or cache**, and it is the unit the *view* chose:
the same range read as cost, as tokens or as cache answers a total, a
day's value and each model's value in that one unit, so a chart's chosen
count drives everything it shows. Cost is offered only when the log prices
its records **and a day holds a cost** — a log that writes a cost of zero
everywhere (free models, OpenCode's `cost: 0`) has nothing to say in
dollars, so the page counts tokens instead. Cache, by the same rule, is offered
only when a day of the range read or wrote the cache (§9) — a log that counts
only totals has nothing to say in cache. The *Cost* card asks the same
question of the same days — `UsageHistory.hasCost` is the last thirty days'
`hasCost` — so an idle day or two never hides a priced login's Cost card,
and the card and the chart never disagree.

Today two vendor-named analyzers answer only the last two days, and each one
hard-codes the same five jobs:

| Job | Claude (`ClaudeDailyUsageAnalyzer` + 5 helpers) | Mistral (`VibeSessionLogAnalyzer`) | What it really is |
|---|---|---|---|
| where the records are | `~/.claude/projects/**/*.jsonl`, changed since yesterday | `~/.vibe/logs/session/session_*/meta.json` | a glob |
| how to read one | an assistant line: `message.model`, `message.usage.*`, `timestamp` | `stats.session_total_llm_tokens`, `stats.session_cost`; the time from the folder name, in UTC | a format and field paths |
| which copy counts | `message.id` + `requestId`, the last wins | each file once | an identity |
| what it cost | `ModelPricing` — a Swift table; a local model, or a base URL on this Mac, is free | the log says | a price catalog, or the record's own cost |
| the day | local midnight; a 30-minute pause starts a session | local midnight; a file is a session | one aggregator |

None of these is a vendor's behaviour; each is a value. So, as for usage
(§2), **a tool's usage history is a definition and one engine runs it**: a new
tool's logs, a new model's price or a new view never edit a vendor's Swift
(OCP).

## 2 · The definition: `usageHistory` beside `dataSources`

Record fields use **the mapping's path language** (§3: `$.a.b`, `where`), so
there is one way to point into JSON. Each field names one path; a log that
writes a record more than one way lists its `shapes` (below).

```jsonc
// claude.json
"usageHistory": {
  "records": {
    "files": "${CLAUDE_CONFIG_DIR:-~/.claude}/projects/**/*.jsonl",
    "format": "jsonLines",                       // jsonLines (append-only, read incrementally) · json (one record per file)
    "where": { "path": "$.type", "equals": "assistant" },
    "at": "$.timestamp",                          // ISO 8601
    "id": ["$.message.id", "$.requestId"],        // together its identity: written twice, it counts once — the last wins
    "model": "$.message.model",
    "tokens": {
      "input": "$.message.usage.input_tokens",
      "output": "$.message.usage.output_tokens",
      "cacheWrite": "$.message.usage.cache_creation_input_tokens",
      "cacheWrite1h": "$.message.usage.cache_creation.ephemeral_1h_input_tokens",   // the part kept an hour, priced apart
      "cacheRead": "$.message.usage.cache_read_input_tokens"
    }
  },
  "prices": { "file": "claude-prices.json" },    // a PriceList — or { "service": "AmazonBedrock" }, through PriceCatalog
  "freeWhen": { "localEndpoint": { "file": ["{{account.folder}}/.claude.json", "${CLAUDE_CONFIG_DIR:-~}/.claude.json"],
                                   // the first entry that answers decides; a list is one entry
                                   "url": ["$.env.ANTHROPIC_BASE_URL",
                                           ["$.providers[*].base_url", "$.providers[*].env.ANTHROPIC_BASE_URL"]] } },
  "sessionGap": 1800
}
// "records": { "files": "{{account.folder}}/projects/**/*.jsonl" } — written once,
// for any account: the default fills {{account.folder}} with ${CLAUDE_CONFIG_DIR:-~/.claude}
```

```jsonc
// mistral.json
"usageHistory": {
  "records": {
    "files": "~/.vibe/logs/session/session_*/meta.json",
    "format": "json",
    "at": { "fromPath": "session_(\\d{8}_\\d{6})", "format": "yyyyMMdd_HHmmss", "timeZone": "UTC" },
    "tokens": { "total": "$.stats.session_total_llm_tokens" },
    "cost": "$.stats.session_cost"               // the log's own cost wins over any price
  }
}
```

```jsonc
// claude-prices.json — beside the definition; a price change edits this, never Swift
{
  "currency": "USD", "per": 1000000,
  "models": [                                     // exact id first, then the longest prefix
    { "id": "claude-opus-5-5", "name": "Claude Opus 5.5", "input": "4", "output": "20", "cacheWrite": "5", "cacheWrite1h": "8", "cacheRead": "0.20" },
    { "id": "claude-haiku-5-5", "name": "Claude Haiku 5.5", "input": "0.10", "output": "0.50", "cacheWrite": "0.125", "cacheWrite1h": "0.20", "cacheRead": "0.01",
      "above": { "prompt": 100000, "input": "0.50", "output": "2.50", "cacheWrite": "0.625", "cacheWrite1h": "1", "cacheRead": "0.05" } }   // a longer prompt's prices
  ],
  "families": [ { "contains": "opus", "as": "claude-opus-5-5" }, { "contains": "haiku", "as": "claude-haiku-5-5" } ],   // the newest of each
  "free": [ "qwen", "llama", "gemma", "mistral", "gpt-oss", "ollama" ],   // a model of a local family costs nothing
  "otherwise": { "input": "3", "output": "15", "cacheWrite": "3.75", "cacheRead": "0.30" }
}
```

- **One price shape, two origins.** A price file is data, decoded into a
  `PriceList` that holds the rules: exact id → the longest prefix (either
  way round) → a family → a free family → `freeWhen` → `otherwise`. A cloud's
  price list (`{ "service": … }`) is fetched through the `PriceCatalog` port
  Bedrock uses (#417) into the same `PriceList`. A tool that writes its own
  cost needs neither.
- **A price can depend on the prompt's length.** A model's `above` gives the
  prices a record pays when its prompt — input, cache writes and cache reads
  together — is over `above.prompt` tokens. Each record is priced on its own,
  as Anthropic bills each request (Claude Haiku 5.5 over 100,000 tokens), so
  a day of short prompts and a few long ones costs what each one did. A model
  priced through a family pays the long-prompt prices too.
- **Per login, like data sources.** `usageHistory` is written once, for any
  login (#577): the default login fills `{{account.folder}}` from
  `folder.default`; an added login reads it with its own folder, so an added
  Claude login has its own usage history. A log at a fixed place (OpenCode's
  database, `~/.vibe`) is this Mac's: an added login has none. A definition
  without `usageHistory` has none.
- **Money stays exact.** Prices are decimal texts; cost is
  tokens × price ÷ `per` in `Decimal`, shown as an estimate unless the record
  gave its own `cost`.
- **`freeWhen.localEndpoint`** replaces `ClaudeLocalInferenceDetector`: a
  base URL in that file on a loopback host (`localhost`, `127.0.0.1`, `::1`,
  `0.0.0.0`, `*.localhost`) makes an unpriced model free. It describes the
  route **now**, so it prices only the day that holds now; an earlier day
  keeps its estimate — over-reporting is the safe direction.

#### When logs differ: one record, three tiers

Tools write their logs differently. The difference stays at the edge: every
reader turns its file into the same **`LogRecord`** — `at`, `id`, `model`,
`tokens` (input · output · cache write · cache read, or a `total`), `cost` —
and everything after it (dedupe, days, sessions, prices, the ledger, the
screens) never learns which tool wrote it. A log that counts the model's
**reasoning output** apart from its output (OpenCode's `reasoning`, Codex's
`reasoning_output_tokens`) names `tokens.reasoningOutput`: the model
generated both, so they are added into `output`.

| How a tool's logs differ | What a contributor changes | Swift? |
|---|---|---|
| where the files are, what a field is called (Claude's `message.usage.input_tokens`, Vibe's `stats.session_total_llm_tokens`) | `files` and the field paths | no |
| the same idea, said another way: the time in a folder's name, the log's own cost, a session per file, a running total, reasoning counted apart from output | an option: `at.fromPath`, `cost`, no `sessionGap`, `"cumulative": true`, `tokens.reasoningOutput` | no |
| one log that writes a record more than one way (Oh My Pi's turns under `message.usage`, the side calls it logs under `usage`) | `records.shapes`: one entry per shape, each read whole — its own `where`, `at`, `id` and paths | no |
| a record no path can say (a field to compute, a list to add up) | `"script": "x-log.js"` — the escape hatch a mapping already has, built where a log first needs it: a vendor's answer, in columns (§9) | no |
| a file of another kind (SQLite, binary) | a new `format` case and its reader, named for the format, with a test that names no tool | once |

**A script, by example.** Say a tool logs one line per turn, in an
OpenAI-style shape no path can turn into a record: the time in epoch
milliseconds, cached tokens *included* in the input count, and one usage
entry per model in a list.

```jsonc
// a line of ~/.example/history/2026-10-03.jsonl
{"kind":"turn","ts":1759500000123,"turn":"t_81","usage":[
  {"model":"gpt-5","prompt_tokens":12000,"cached_tokens":9000,"completion_tokens":800},
  {"model":"gpt-5-mini","prompt_tokens":3000,"cached_tokens":0,"completion_tokens":200}]}
```

The definition keeps what paths can say — the files, the format, the
filter — and hands each record to a script instead of naming its fields:

```jsonc
// example.json
"usageHistory": {
  "records": {
    "files": "~/.example/history/*.jsonl",
    "format": "jsonLines",
    "where": { "path": "$.kind", "equals": "turn" },   // still the byte prefilter: the script sees only these
    "script": "example-log.js"                         // in place of at · id · model · tokens · cost
  },
  "prices": { "file": "example-prices.json" },
  "sessionGap": 1800
}
```

```js
// example-log.js — read(record, context) → a LogRecord, a list of them, or null to skip
function read(record, context) {
  if (!Array.isArray(record.usage)) return null;
  return record.usage.map(function (u, i) {
    return {
      at: record.ts / 1000,                          // epoch seconds
      id: record.turn + "#" + i,                     // one record per model in the turn
      model: u.model,
      tokens: {
        input: u.prompt_tokens - u.cached_tokens,    // the log counts cached tokens as input
        cacheRead: u.cached_tokens,
        output: u.completion_tokens
      }
      // cost: "0.0123" — when the log states it; a decimal text stays exact
    };
  });
}
```

That line becomes two records — `gpt-5` with 3,000 input, 9,000 cache read
and 800 output tokens, `gpt-5-mini` with 3,000 and 200 — priced, deduped and
summed into days exactly like Claude's. The rules are a mapping script's
(§2): it runs in QuickJS with no file, network or process access;
`context` holds `now`, `timeZone`, the file's `path` and the definition's
`values`; money helpers (`jsonDecimal`, `decimalAdd`) keep a stated cost
exact; and it turns one record into records, nothing else. A script is
slower than paths, so `where` filters first, and a tool whose fields paths
*can* reach never needs one.

**Neither Claude nor Mistral uses a script**, and a file's lines are still
read by paths alone. Claude's logs are paths plus options (`where`, a
composite `id`, `sessionGap`, `freeWhen`), and they run to gigabytes: a script
engine call per line would undo the incremental reader and the byte prefilter.
The script tier is built once, for a vendor's answer (§9).
Mistral's one tool-shaped fact — the time in the folder's name — is a
common one (logs rotated by date), so it is an option, `at.fromPath`, that
any tool can use. The rule for choosing: **an idea several tools share is
an option; an idea only one tool has is a script.**

`format` is a closed sum like `Fetch`: the engine stays closed, a new tool is
data. The reading rules every format shares:

- **`files`** is a glob: `**` any depth, `*` within one name; hidden files
  are skipped, and only files changed since the range's first day are read.
- **`where`** keeps the records that match. Its text is also a byte
  prefilter: a line holding no shape's `where` text is never decoded. A shape
  without a `where`, or with one that isn't text, turns the prefilter off.
- A record without `at`, or without a declared `model`, is skipped; so is
  one where no token field and no `cost` answers — it says nothing about
  usage (Claude's assistant line without `usage`, a Vibe `meta.json`
  without `stats`). Otherwise a missing token field counts 0.
- **`id`**'s paths together are a record's identity; a record missing any of
  them is never merged with another.
- **`records` is the log**: its **source** — files (`files` glob and `format`),
  one `command`, one `sqlite` call on an app's own database, or one `http`
  request a vendor's API answers (§9); exactly one of
  them — then the record's shape —
  `where`, `at`, `id`, `model`, `tokens`, `cost` — and, to attribute the
  record to a project, its `project`: the field of the working directory
  ([quota-by-project](../quota-by-project/design.md)) — or, when the log
  writes a record more than one way, a list of **`shapes`**; never both.
  Each file is
  read once, and a line is read whole by the first shape whose `where`
  holds: one shape's paths never answer for another's record. Every shape in
  a list has a `where`, so none silently takes another's lines. `id` dedupe
  runs over all of the log's records, whatever their shape. Without `shapes`
  a definition is written back exactly as before, so its fingerprint and its
  kept days stay put.

**One method, every reader answers.** A reader is told what to read, never
asked what it holds: `records(since:)` is one method on the closed list, and
each reader serves its own source — a file reader finds its own files (the
glob is behind the reader, not beside it), the command reader runs its
command through the same `CommandFetcher` every other command fetch uses, so
"locate it, run it, check the exit, notice it could not start" is written
once, and the database reader runs the same `SQLiteCall` every `sqlite`
fetch does — the first of its queries whose tables the store has — through
the same `ReadOnlyQuery`, for every row: a log's records go to the
aggregator, never to a script, so a fetch's 1 000-row cap is not theirs. A
store none of its queries fits reads empty, as a missing file does; a query
that fails on a store it fits is logged as a failed query, never as a
missing database. A column that is a number reads as one, so a shape reads
a row exactly as it reads a command's JSON. Nothing above the reader branches on which kind of log it has, and no
reader answers `[]` for a kind it isn't. The scan summary belongs to the
reader that keeps files between scans, and says nothing for the others.

**The range is the caller's cut.** `days(in:)` says from when, and the range
it was asked for is cut by the aggregator — never by the log. So a command's
query must not bound itself to a window of its own: `now − 30 days` knows
neither the range asked for nor local midnight, and a closed day it left out
would be read as empty and kept that way for good, which is exactly the
failure the `DayLedger` makes permanent. A query may narrow (it is the log's
own SQL), but never below the widest range the app asks for; the honest
default is to answer everything and let `days(in:)` cut.

**One log, kept in more than one place.** An app can move where it keeps its
records: OpenCode 2 writes messages to `session_message`, and an install
upgraded from 1 keeps 1's in `message` (#566). To the person it is one
history. The `sqlite` call's first query, for a store with both tables,
reads both; `id` dedupe counts a message both places hold once. The log
stays one source: which tables a store has is chosen inside the call (see
ENGINE_DESIGN, `fetch.sqlite`), not by a second source beside it.

**One record, written two ways.** Oh My Pi writes a turn's usage under the
message, and a model call it makes outside the conversation (memory,
judgment, an advisor) as a `model_usage` entry with `usage` at the top. To
the person both are the same thing — a model call that spent tokens and
money — so it is one record in two shapes:

```jsonc
// omp.json
"records": {
  "files": "${PI_CODING_AGENT_DIR:-~/.omp/agent}/sessions/**/*.jsonl",
  "format": "jsonLines",
  "shapes": [
    { "where": { "path": "$.message.role", "equals": "assistant" },
      "at": "$.timestamp", "id": ["$.id", "$.timestamp"],
      "tokens": { "input": "$.message.usage.input", "output": "$.message.usage.output",
                  "cacheWrite": "$.message.usage.cacheWrite", "cacheRead": "$.message.usage.cacheRead" },
      "cost": "$.message.usage.cost.total" },
    { "where": { "path": "$.type", "equals": "model_usage" },
      "at": "$.timestamp", "id": ["$.id", "$.timestamp"],
      "tokens": { "input": "$.usage.input", "output": "$.usage.output",
                  "cacheWrite": "$.usage.cacheWrite", "cacheRead": "$.usage.cacheRead" },
      "cost": "$.usage.cost.total" }
  ]
}
```

Files and format describe the log; paths and filters describe a shape. So a
log written under `{{account.folder}}` moves with the login and keeps its
shapes. Left out on purpose: shapes in different
files are different logs, not another shape (a list of logs, added when a
tool needs one), and shapes don't inherit shared fields — omp repeats `at`
and `id`, and each shape reads on its own.

**Other apps.** `usageHistory.otherApps` lists apps on this Mac that use
the same plan and keep their own count, each `{label, records, prices?}`:
Claude Desktop's `buddy-tokens.json` is `format: json`, `tokens.total`, and
`at: {"field": "$.tokens-today.date", "format": "yyyy-MM-dd"}` — a field read
with a format, local unless it names a `timeZone`. Each is its own
`UsageHistory` with its own ledger key (`<login>/<label>`), shown as its own
card, never summed with the login's days; without prices it has tokens and
no cost. The other apps are this Mac's, so an added login has none. A token count that
is negative or not whole drops the record. Design:
[other-apps-design.md](other-apps-design.md).

## 3 · Thirty days without re-reading thirty days: the ledger

Claude's logs run to gigabytes; re-reading thirty days on every popover open
is not an option, and today's in-memory cache only covers two. The day is the
natural unit to keep:

- **A day closes** a fixed while after its midnight (late lines from a
  session that ran past midnight still land). A closed day is summed once
  and kept in a **`DayLedger`** — per login, one small JSON file under
  `~/.claudebar/usage-history/`, a few hundred bytes a day.
- **Open days** (today, and yesterday until it closes) are read from the logs
  every time — incrementally, as today, so a popover open reads only what
  was appended.
- **What a scan read outlives the process.** `JSONLinesReader` keeps each
  file's records, where it stopped and a SHA-256 of the read prefix's edges
  in `~/.claudebar/usage-history/scans/`, one file a log, named by its
  fingerprint and the person's zone. A new process (the app relaunched, the
  Windows client's hourly uploader) starts from it, so today's files are read
  only from where the last process stopped: on a PC with 3 GB of sessions
  that was each process reading every session file touched today from its
  first byte ([ClaudeBar-Windows#11](https://github.com/tddworks/ClaudeBar-Windows/issues/11)).
  The file holds what the last scan kept, nothing older, and is checked as
  memory is; one that can't be read is read past. A file no scan wrote for 7
  days is deleted, the one a changed fingerprint or zone left behind among
  them. A `Hasher` value can't be kept: its seed is the process's.
- **Dedupe stays exact**: a record's identity only has to be remembered
  while its day is open.
- **A re-read never replaces a kept day with less.** A day is also split
  by the hour of the day its records were written in
  ([recap §3](../recap/design.md#3--the-model)). A day the ledger holds
  whose hours are still to read (`DailyUsageStat.needsHoursRead`) starts the
  read of the logs at that day, as a missing day does, and every day from
  there on is read again. Each is settled against the kept one
  (`UsageHistory.settled`): the logs' answer stands when it holds at least
  what was kept; when the logs have since been cleared the kept day stays —
  marked *not kept* if its hours were to read, so it is asked only once — and
  a day already marked, or one that knows its hours, stays as it is. The
  split costs no bump of the summing version and never a kept day.
- **A kept day is its name.** The ledger keys a day by its local date
  (`yyyy-MM-dd`), and that name is the day: on the way out, `DayLedger`
  dates each kept day at its name's midnight in the calendar reading it,
  never at the instant stored beside it. That instant is the midnight of the
  zone the day was summed in; after the person changes zone (a trip, or the
  Mac set back to its home zone) it lands on the evening before, and the
  chart, which places a day by its date, drew every kept day one column to
  the left, an empty column before today reading as "yesterday is missing".
  A kept day's hours stay as they were summed.
- **Days are counted in the zone the Mac is in now.** A `UsageLog` asks its
  zone for each read, never once when it is made: the app runs for days, and
  a log that kept the zone it started in went on cutting days, and keeping
  them, in a zone the Mac had left.
- **A ledger is a cache, not a record**: deleting it re-reads the logs; a
  change to the definition (`usageHistory` or the prices), or to how days
  are summed — both carried in the log's fingerprint — invalidates it.

## 4 · Where it lives: the login owns it, `DataSources` extracts it

**No new module.** A module earns its place with its own SDK, a second
consumer, or a boundary the build must enforce; usage history has none —
`Providers` is its only consumer, and the work it needs (find files, read
JSON with the path language, expand `~`, price tokens) is what `DataSources`
already does behind `internal`. So it splits along the line every provider
already has:

- **The login owns it.** `Account` holds `usageHistory: UsageHistory?` —
  `nil` when the definition has no `usageHistory` — and `UsageHistory`
  (in `Providers`) answers `days(in:)` from its `DayLedger` of closed days,
  asking its log for the open ones. A page reads
  `account.usageHistory?.days(in:)` (CANONICAL §2.1), never a dictionary
  keyed by provider ids, and there is no app-wide registry.
- **`DataSources` extracts it** — the only part that differs per provider.
  The definition's `usageHistory` decodes as a `UsageLog.Definition` (as
  `dataSources` decode as `DataSourceDefinition`); `DataSources.makeUsageLog`
  fills it with the login's values and returns a `UsageLog` whose
  `days(from:to:)` reads and prices the records. Its readers and aggregator
  are `internal` workers beside `FileFetcher` and `JSONMapper`.
- **`Day` is a kernel value** in `Quotas`, beside `Cost` and `CostLine`,
  replacing `DailyUsageReport`/`Stat`, which already live there.

Not in `Provider`'s refresh: usage history is not a meter and is read on its
own cadence (popover open, never the background poll). The Monitor reads today
and the thirty days (`read()`); the year (`readYear()`) is read only while a
year section is shown ([insights](../insights/design.md)).

**What shows is the person's.** The popover's usage area is five usage
sections — *Today* (the cards, and other apps' cards), *Last 30 days* (the
chart), *Last year*, *Model mix* and *Recap*. `UsageSection` owns each
one's default (the year's two hidden, the rest shown); the person's switch in
Settings → General overrides it, kept by `AppSettingsRepository.isShown(_:)` as
`app.usageSections.<section>` ([settings](../../../settings.md)). The view
renders a section only when shown, and heads them *TODAY'S USAGE* when any has
something to show.

| Piece | Job | From today's |
|---|---|---|
| `UsageLog.Definition` (`DataSources`) | the JSON, `Codable`, no behaviour | the constants in both analyzers |
| `UsageLog` (`DataSources`) | `days(from:to:)`: the readers, prices and aggregator for one login | both analyzers' entry points |
| `JSONLinesReader` (`DataSources/Internal`) | one record per line a shape picks out; reads only what was appended since the last scan, in this process or the last one (`usage-history/scans/`), re-reads a file that changed under it; a byte prefilter from the shapes' `where` texts | `SessionJSONLParser` + `SessionLogCache`, generalised |
| `RecordShape` (`DataSources/Internal`) | one per shape: whether its `where` holds, and the record read whole from its paths; the first shape whose `where` holds reads a line | — (new) |
| `LogRecord` (`DataSources/Internal`) | the one form every reader produces | `TokenUsageRecord`, `ParsedSession` |
| `PriceList` (`DataSources/Internal`) | the record's own cost, else the list (exact → longest prefix → family → free → `freeWhen` → otherwise), at the longer prompt's prices when the record's prompt is over the model's `above`; cache savings | `ModelPricing` |
| `LocalEndpoint` (`DataSources/Internal`) | `freeWhen.localEndpoint`: is the route in that file on this Mac? | `ClaudeLocalInferenceDetector` |
| `JSONLogReader` (`DataSources/Internal`) | one record per file, by the same first-matching-shape rule; `at.fromPath` reads the time from the path; finds its own files | `VibeSessionLogAnalyzer.loadSessions` |
| `CommandLogReader` (`DataSources/Internal`) | one command's JSON array, by the same first-matching-shape rule; the answer arrives through `CommandFetcher` | — (new) |
| `SQLiteLogReader` (`DataSources/Internal`) | one `sqlite` call's rows, every row, through `ReadOnlyQuery`, by the same first-matching-shape rule; a store none of its queries fits reads empty | — (new, #566) |
| `HTTPLogReader` (`DataSources/Internal`) | a vendor's usage series (§9): asked in the windows the vendor takes, read with a data source's own credential through the `HTTPFetcher` and `NetworkClient` a quota fetch uses, each answer handed to the log's script; throws where the vendor fails it | — (new) |
| `LogFileFinder` (`DataSources/Internal`) | `files`' glob, changed since a date — behind the file readers | `findRecentJSONLFiles` |
| `DayAggregator` (`DataSources/Internal`) | dedupe by `id` (last wins), split by local day, sessions by `sessionGap` (a record is a session without one), working time, cache savings, a cost line per model | both analyzers' `aggregate` |
| `DayLedger` (`Providers/Internal`) | closed days kept per login; open days asked of the `UsageLog` | — (new) |
| `UsageHistory` (`Providers`, @Observable, one per login) | `days(in:)`, every date present | `Domain/UsageHistory` (one object for all logins, two days only) |
| `Day` (`Quotas`) | the answer — the sum of its lines, one per model; records with no model, one unnamed line; `DailyUsageStat` until the words land | `Quotas` |
| `Days` (`Quotas`) | a range of days: which models in order, a day's lines largest first, each model's part of the range and of a day in the same rows, its total in a unit, the units it offers | — (new; the chart's arithmetic moves here) |

A model's display name is a mechanical rule, no vendor named: drop a
leading segment when at least two remain (`claude-opus-4-6` reads
*opus-4-6*), a trailing `-YYYYMMDD` date, and a trailing `:<size>`
(`qwen3-coder:30b` reads *qwen3-coder*). It lives on the line, beside the
other formatted strings.

Ports: the ledger's store (a `@Mockable` `LedgerStore`) in `Providers`, and
`PriceCatalog` for a cloud's prices. **The log files are not a port**: the
readers' whole job is bytes on disk (offsets, inodes, half-written lines), so
they are tested on files in a temporary folder, as credential files already
are; a mock would test nothing they do. No module names
a vendor; the readers are named for formats. The page owns the views:
*TODAY'S USAGE* cards read `days(in: .last(2))`, a chart reads
`days(in: .last(30))` and makes two choices — what is counted (cost,
tokens, cache) and how the bars split (by kind, or by model) — and
renders what `Days` answers: the same range in the chosen unit, and only
the units `Days` offers (no cost when no day holds one).

## 5 · Is it easy to change? The checks

| A person or a contributor wants… | They change |
|---|---|
| a *Last 30 days* chart, a week view, a month total | the page only: another range of `days` |
| a new model's price, a price cut, or a model priced by prompt length | `claude-prices.json` (`above` for a longer prompt's prices) |
| *TODAY'S USAGE* for another tool that logs JSON | that tool's definition: a `usageHistory` block |
| *TODAY'S USAGE* for a login whose vendor answers its usage to the key | that provider's definition: an `http` source and a script in `usageHistory` (§9) — no Swift |
| Codex's usage history (`~/.codex/sessions/**/rollout-*.jsonl`, whose `token_count` events carry a session's **running total**) | `codex.json`'s `usageHistory`, plus one reader option, `"cumulative": true` (the last record per session counts), with a neutral test |
| Oh My Pi's usage history (turns, subagents and side calls in `~/.omp/agent/sessions/**/*.jsonl`, copied whole into forked sessions) | `omp.json`'s `usageHistory`: one log, two `shapes`, and `id: [$.id, $.timestamp]` — the identity omp's own stats use for fork copies |
| a binary log format | one new reader, named for the format |
| an added login's own usage history | nothing: its log path names `{{account.folder}}` |

## 6 · Guest passes stay Swift

**Guest passes** (`ClaudeGuestPassSource`: `claude /passes` in a terminal,
the referral link from the screen or the clipboard, an optional count) are
**not** a definition block. Only one product has them: a `guestPasses` key
in the shared definition, with a `clipboard` option on every `cli` fetch,
would put one vendor's feature into the format every provider uses —
speculative generality, the opposite of OCP. The rule that decides it is the
one for log shapes (§2): *an idea several providers share is data; an
idea only one product has stays at the edge.*

So the capability is generic and its one source is Claude's: `GuestPasses`
and the `@Mockable` `GuestPassSource` port live in `Providers`;
`ClaudeGuestPassSource` is handed in by the App for Claude and reached as
`account.guestPasses` (the default login's). It is the one file in
`Infrastructure/Providers`, and moves to the App when `Infrastructure` is
carved — the composition root is where a vendor may be named. If a second
product ever offers passes or referrals, that is the moment to make it data.

## 7 · The last 24 hours

A person on a plan with a **five-hour limit** (Claude's *Session*, OpenCode
Go's *$12 per 5 hours*) sees "72% used" on the quota card and asks **"which
hours spent it?"**. Thirty bars a day can't say: a day's total hides
whether it was spread over eight hours or burned in one. So the chart card
offers a second range beside the thirty days: **the last twenty-four hours,
a bar an hour**, with the quota's current window marked on it.

It is **another range of the same answer**, not a new read. A day already
keeps its hours (`DailyUsageStat.hours`, [recap design §3](../recap/design.md));
the last twenty-four hours are yesterday's and today's hour lines laid end to
end, so no log is read for them and every login with a usage history gets it
— Claude, OpenCode, and the others alike, with no line of Swift naming one.

```
RecentHours(of: lastThirtyDays, endingAt: now, calendar: log.calendar)
 ├ hours      24 × Hour(start, end, spend?) — oldest first, the last one holds now
 │            spend nil: the day doesn't know its hours (not read, not kept)
 ├ interval   the first hour's start … the last hour's end
 ├ hour(at:)  the hour holding a moment — the hovered one
 ├ spend      the known hours summed; nil when no hour is known
 ├ value(of:in:) · total(in:)   in the unit the chart chose (Days.Unit); total nil when none known
 ├ hasUnknownHours              the total is the known hours', partial
 ├ isEmpty    no known hour held anything
 └ window(of: quotas)  the shortest quota window running now (Window.running(at:))
                       no longer than the hours shown
```

The laws are CANONICAL's: the hours and their window ([§5, `RecentHours`](../../../architecture/CANONICAL_MODEL.md#5--the-laws-on-the-node-that-owns-them)),
when a window is running (`Window.running(at:)`), and a spend's parts in a
unit (`Spend.parts(in:)`). What is this feature's own:

| Decision | Owner |
|---|---|
| on the autumn change the hour that comes twice is one bar, running until the next hour, so the last bar still holds now; on the spring change the skipped hour is not a bar | `RecentHours` |
| the hours are built once a read, beside the thirty days, from the same days; a login without thirty days has no hours either | `UsageHistory.lastTwentyFourHours` |
| the unit offered is the thirty days' (cost only when they hold one), so switching the range keeps the unit; there is no model split by the hour — the hour says how much, the day says which model | the chart (App), asking `Days.units` |
| a bar's parts and the legend's are the spend's own (`Spend.parts(in:)`): the day's or hour's spend for a bar, the range's (`Days.spend`, `RecentHours.spend`) for the legend | the chart (App), asking `Spend` |

On the page: the card's range chips read **30d · 24h**, *Daily usage — last
30 days* and *Hourly usage — last 24 hours* in its title; the headline is the
range's total, or the hovered bar's value with its hour (`14:00`) under it.
When some hours aren't known the total reads *known hours* under it, and
*—* when none is. An unknown hour is a faint slot the chart's full height,
never a bar of zero, and its hover says *hours not kept*; the
window is a tinted band behind its hours with its length (`5h window`) in
the legend. The view renders and tells: `RecentHours` answers every number,
`Days` every unit. Mockup: [design-concept/hourly-usage](../../../../design-concept/hourly-usage/index.html).

Not done, and why:

| Instead | Why not |
|---|---|
| a delta per hour against yesterday's same hour | an hour swings too much for a comparison to mean anything; the day cards keep *vs yesterday* |
| a split by model per hour | the ledger keeps no model per hour (recap design, *an hour line per model*); the day's model split stays the thirty-day chart's |
| finer slots (15 or 5 minutes) | a day keeps hour lines only; finer slots would mean a live read of the logs, and a cache that a summing change starts over |
| the window's share of the quota as a sum of these hours | the cost here is the API list price, not what the plan counts; the band shows *when*, the quota card *how much* |

## 8 · The cache hit rate

A Claude Code user sees *Cache* as millions of tokens a day and asks **"is
the cache working?"** — a share, not a count: of the input the model was
asked to read, how much came from the cache. The *Cache* bars can't say it
(a big cache-read bar on a big day is still a big day), and the Token card's
*N% from cache* is the cache's share of every token, output included. So
the chart card offers a fourth reading beside Cost, Tokens and Cache:
**Hit rate**, a line with a point a day (30d) or an hour (24h).

It is **another question of the same answer**, not a new read or a new
unit. A rate doesn't add up, so it is not a `Days.Unit` (no total to sum,
no model to stack, nothing for a recap or a mix to share out): the range's
rate is the rate of the range's summed spend, never an average of days.

The input asked is **every input token**: cache reads, cache writes and
fresh input. A cache write is a miss, not a neutral: the prefix was not in
the cache, so the model computed it fresh and the API billed it above the
input price (1.25× for a 5-minute write, 2× for a 1-hour one). Leaving writes
out reads almost 100% on Claude Code's logs, whose `input_tokens` is only the
few tokens after the last cache breakpoint while nearly every miss is
recorded as a cache write. LiteLLM and Langfuse count the same way: cache
reads over all prompt tokens, writes included.

```
Spend.cacheHitRateIfAsked     cache read ÷ (cache read + cache write + input), nil when none was counted
Days.offersCacheHitRate       a day of the range read from the cache
Days.cacheHitRate(of: day)    the day's rate, nil when it asked nothing
Days.cacheHitRate             the range's, from its summed spend
RecentHours.cacheHitRate(of:) the hour's, nil when unknown or it asked nothing
RecentHours.cacheHitRate      the known hours', from their summed spend
```

| Law | Owner |
|---|---|
| the cache hit rate is cache reads over all the input asked — cache reads, cache writes and fresh input — 0…1; a cache write is a miss; nothing asked is no rate, never 0% | `Spend` |
| a range's rate is the rate of its summed spend, never an average of its days' or hours' rates; the hit rate is offered only when a day of the range read from the cache, so a log without cache fields never shows an empty chip | `Days` · `RecentHours` |
| the hit rate is read whole: no split by model, no stacked parts; a day or hour with no rate is a gap in the line, never a zero and never bridged | the chart (App) |
| the hit rate's axis runs from the lowest rate on show rounded down to 5% (never below 0%; 0% when nothing has a rate; 95% when every rate is 100%) to 100%, labelled at its floor, its top and round steps between | `HitRateScale` (App) |

On the page: the chips read **Cost · Tokens · Cache · Hit rate**; the rate is
a line with a point a day or an hour, and the y-axis zooms to where the rates
are: its top is 100%, its floor the lowest rate on show rounded down to 5%
(a range whose worst day is 93.7% reads 90–100%, labelled `90% · 95% ·
100%`). A cache that works sits in the high nineties, so on 0–100% every day
looks the same; a line, not bars, because a bar's length from a raised floor
would lie and a point's height does not. The headline is the range's rate
(`94%`, caption *30-day rate* or *24-hour rate*), or the hovered point's with
its date or hour and the parts the rate is read from (`Nov 18 · 12.1M read ·
1.2M written · 220K fresh`: cache reads, cache writes, fresh input). Mockup:
[design-concept/cache-hit-rate](../../../../design-concept/cache-hit-rate/index.html).

Not done, and why:

| Instead | Why not |
|---|---|
| a line over the *Cache* bars on a second axis | two scales on a 110-pt chart read as one; the chip keeps one unit on show |
| bars on a 0–100% axis | a working cache sits at 93–99% every day, so every bar looks full: the best and the worst day differ by a few points on a 96-pt plot |
| bars on an axis from 90% | a bar's length then no longer says the rate: a 95% day draws half as tall as a 100% day |
| miss-rate bars (100% − rate) on an axis from 0 | the lengths are honest, but a tall bar is a bad day under a chip that says *Hit rate*: the reading is inverted |
| a hit rate per model | a model's rate is real, but the bars can't stack rates; the day's rate is the question asked |

## 9 · A vendor keeps the series: a log its API answers

> Proposed 2026-12-10, not built. The facts it rests on were probed:
> [Z.ai's monitor](../../../providers/zai/design.md#usage-history-the-monitors-usage-series-research).

Claude Code, Vibe and OpenCode write every request to this Mac, and §2 reads
them. A login that other tools use too — a phone, a web chat, another
computer — leaves no such log here: what the account used exists in one place,
the vendor's own usage page, and some vendors answer it to the account's key.
So the same question, *how much did I use, day by day?*, gets a fourth source,
**a log a vendor's API answers**. The first is Z.ai's monitor; another
vendor's series is data on the same reader.

Such a log differs from a tool's in kind, and every rule below follows from
the first difference:

- **Totals, not requests.** The vendor keeps so many tokens in an hour, in a
  day, per model. There is no request, so there is no session, no working
  time, no project and no cache split.
- **Days the vendor cut.** A day arrives as a date. It cannot be cut again, so
  **a day a vendor names is that date**, as Claude Desktop's daily total is
  (§2: a field read as a date, in the person's own zone). An hour arrives as a
  moment on the vendor's clock, and falls on the local day and in the local
  hour any other record does.
- **It can fail.** A file that isn't there is an empty day. A vendor's API can
  be unreachable, refuse the key or change its answer, and none of that says
  the account used nothing.
- **It keeps a window.** Asked for more days than it takes, a vendor refuses;
  asked for a day it has let go, it answers nothing.

### What one record stands for

```text
NOW                                        PROPOSED
LogRecord                                  LogRecord
  at · id · model · project                  at · id · model · project
  input · output · cacheWrite                input · output · cacheWrite
  cacheRead · total · cost                   cacheRead · total · cost
                                             grain: .request | .hour | .day
```

A record is one request — every record every reader yields today — an hour's
total or a day's total. `DayAggregator`, which never learns which tool wrote a
log, asks each record its grain instead:

| A record… | counts toward its day | says when in the day | makes sessions and working time |
|---|---|---|---|
| `.request` | yes | yes | yes, split by `sessionGap`, as today |
| `.hour` | yes | yes | no |
| `.day` | yes | no | no |

So a day summed from day totals keeps no hours (`DayHours.notKept`: asked, and
the log holds none) and **knows no sessions**: `sessionCount` is `nil`, never
`0`, since a count of its rows would be a count of its models. Two days added
up know their sessions only when both do (`+`), `Days.sessions` follows, and a
recap leaves *Sessions* and *Per session* out rather than show part of them
read as the whole — as it leaves cost out when a provider cannot price its
records. Every log whose records are requests reads exactly as before.

A unit follows the same rule (§1): **cache is offered only when a day of the
range read or wrote the cache**, so a chart of totals has a *Tokens* reading
and a *Models* split, never an empty *Cache* one.

### The definition

```jsonc
// zai.json — beside dataSources
"usageHistory": {
  "records": {
    "http": {
      "with": "api",                          // the data source whose key and host this reads with
      "url": "https://{{baseURL#host}}/api/monitor/usage/model-usage",
      "headers": { "Authorization": "Bearer {{token}}", "Accept-Language": "en-US,en" },
      "query": { "startTime": "{{since}}", "endTime": "{{until}}" },
      "zone": "{{setting.platform.zone}}",    // the clock the vendor buckets in
      "hours": 8,                             // a window this long, in days, still answers hours
      "days": 32                              // the longest window, in days, one request may ask
    },
    "script": "zai-usage-log.js"               // the answer's columns → records
  }
}
```

- **The key is the data source's own.** `with` names a data source by its
  `kind`, and the log reads with that source's credential, resolved as the same
  login resolves it for the quota (`ProviderDefinition.usageHistory(forAccount:)`).
  An added login, whose Z.ai source keeps only its own saved key, asks about
  its own account with it; the settings file and the environment stay the
  default login's. The key goes to the host it already went to, and
  `keyDestinations` counts that host, so an import says so before it asks for
  a key (CANONICAL §5).
- **`zone` is the vendor's clock**, filled from a setting like any value: the
  `platform` choice gains `zone` on the platforms that were probed. A platform
  without one has no remote log — the login's card shows its quota alone, as
  before. Today that is `open.bigmodel.cn` (Asia/Shanghai); `api.z.ai` and
  `dev.bigmodel.cn` wait for a probe.
- **`{{since}}` and `{{until}}`** are the reader's: `yyyy-MM-dd HH:mm:ss` on
  that clock.
- No `prices` and no `sessionGap`: a subscription states no cost, and there is
  no request to space.

An answer in rows would be read as a `command`'s is — each element of a JSON
array one record, by `shapes` — with no script; that form is built with the
first vendor that answers rows.

### The script

A vendor's answer is columns: `x_time` beside `tokensUsage`, and a row a
model. No path can line them up, so the log's script tier (§2) reads it —
with the one difference its input asks for: a file's script turns one record
into records, this one takes the whole answer and returns its records:

```js
// zai-usage-log.js — read(answer) → one record per bucket and model
function read(answer) {
    const data = answer && answer.data;
    if (!data || answer.success === false || !Array.isArray(data.x_time)) throw new Error("Invalid usage answer");
    const records = [];
    for (const row of data.modelDataList || []) {
        (row.tokensUsage || []).forEach(function (tokens, i) {
            const label = data.x_time[i];
            if (!label || !tokens) return;                 // an empty bucket is no record
            const hourly = label.indexOf(":") > 0;
            const record = { id: label + "#" + row.modelName, model: row.modelName, tokens: { total: tokens } };
            if (hourly) { record.at = label; record.grain = "hour"; } else { record.day = label; record.grain = "day"; }
            records.push(record);
        });
    }
    return records;
}
```

- `at` is the vendor's own text, read `yyyy-MM-dd HH:mm` in the call's `zone`;
  `day` is that date. The grain comes from what the vendor wrote, not from
  what was asked for.
- A refused answer is **thrown**, never returned as an empty list: *a read
  that failed is not an empty day*. A bucket with no tokens is no record, so
  idle hours and days add nothing, and the series still has every date
  (`UsageHistory.days(in:)`).
- A mapping script's rules are its rules: QuickJS, no file, network or
  process, and it never sees the key.

### How it is read

```text
                   zai.json
      ┌───────────────────────────────────────────────┐
      │ dataSources[api]             usageHistory     │
      │  credential · fetch           records.http    │
      │  mapping: zai-usage.js         · script       │
      └──────────────┬──────────────────────┬─────────┘
                     │ the key and its host │ the request, clock, windows
                     ▼                      ▼
          ┌──────────────────┐   ┌───────────────────────┐
          │ ProviderFactory  │──▶│ HTTPLogReader (actor) │ hours while a day is open,
          │ fills the log    │   │  credential → fetch   │ whole days once it has closed,
          │ for the login    │   │  → zai-usage-log.js   │ once a minute for the open days
          └──────────────────┘   └───────────┬───────────┘ throws where the vendor fails
                                             │ LogRecord, grain .hour | .day
                                             ▼
                              ┌──────────────────────────┐
                              │ DayAggregator → DayLedger│ as for any log; no hours from
                              └───────────┬──────────────┘ a day total, no sessions from either
                                          ▼
                            account.usageHistory → the login's cards, chart and year
```

`records(since:)` — the one method — plans its requests from `since` to now:
which days are open in the Mac's calendar, the text it sends on the vendor's
clock.

```text
since ─────────────────────────────────────────┬───────────────────────────────► now
       whole days: one request per window of   │ hours: one request, from the later
       at most `days`, oldest first             │ of `since` and the start of yesterday
```

- **Hours while a day is open.** The last twenty-four hours (§7) need
  yesterday's and today's, and an open day is read again anyway: one request of
  a day or two serves both, where a thirty-day one would ask for the month
  again.
- **Days once it has closed.** A closed day needs no hour — yesterday's are
  kept with it when it closes. Windows of whole days, never more than `days`
  each, cover `since` up to the hour window: about one request for the thirty
  days and twelve for the year, once. After that the ledger holds every closed
  day, and a read is one request.
- **Once a minute.** `read()` asks for two days and for thirty, a recap for the
  week and the month, and each open range wants the same hours: the reader
  answers them from one request, made again when a minute has passed. Reads
  that overlap queue on the actor, as a file reader's do.
- **As far back as the vendor keeps.** A window answered with nothing is a
  range before the account's first day, summed as empty days and kept so. The
  ledger is still a cache, not a record: deleted, it reads the vendor again —
  as far back as the vendor still holds, and no further.

### A read that fails

`records(since:)` **throws** for an `http` log, with the `DataSourceError` the
quota fetch raises for the same trouble — lookup, fetch or mapping, the words
the popover already has (*Couldn't read your key · Couldn't connect · Couldn't
find the numbers*). No other reader throws, and nothing changes for them.

`UsageHistory.days(in:)` catches it, keeps nothing of that read and sets
`lastError`. `read()` and `readYear()` publish nothing from a read that failed
anywhere: the cards, the chart and the year stay as they were last read. On
the page the usage section says so under its title — *Usage not updated ·
Couldn't connect*, and the detail — and what it last read is drawn dimmed, as
a login's last-seen quota is (`RefreshReport`). With nothing read yet there is
nothing to dim, and the line stands alone.

The local API, which answers for one login, reads its days as ever: those the
ledger holds, and an empty one for the rest. A recap and the leaderboard never
ask a vendor's log (next). Mockup (mock data):
[design-concept/vendor-usage](../../../../design-concept/vendor-usage/index.html).

### Shown, never summed

A tool's log counts what the tool drove, whatever vendor served it; a vendor's
log counts what the account used, whatever tool drove it. Where they meet —
Claude Code pointed at Z.ai — the same tokens are on two cards. Each card is
right: it answers its own question. A sum of the two is not. So **a vendor's
series is shown and never summed across logins**: `Recaps` and the
leaderboard's `TokenLogs` read only logins whose history counts a tool's
requests, as Claude Desktop's count is shown under its own name and never
added to a login's days. A recap names the providers it spans, so a Z.ai login
left out of it is seen, not guessed — and it is left out whether or not a tool
is pointed at Z.ai, since nothing can tell. The login's own card, chart and
year, and the local API's answer for that login, are untouched.

### The pieces

| Piece | Job | From today's |
|---|---|---|
| `UsageLog.Records.Source.http(HTTPCall)` (`DataSources`) | the fourth case: `with`, `url`, `headers`, `query`, `zone`, `hours`, `days` | — (new) |
| `UsageLog.Records.script` (`DataSources`) | the log's script tier: an answer's JSON handed to a QuickJS script, each record read with its `at` or `day` and its grain | — (new; §2) |
| `HTTPLogReader` (`DataSources/Internal/Logs`) | the windows, the clock, the minute; the credential and the `HTTPFetcher` a quota fetch uses; throws where the vendor fails | — (new) |
| `LogReader.records(since:)` (`DataSources/Internal`) | one method every reader answers, now `throws`; a file, a command and a database never do | `throws` |
| `LogRecord.grain` (`DataSources/Internal`) | what one record stands for; `.request` unless a script says else | — (new) |
| `DayAggregator` (`DataSources/Internal`) | hours from `.request` and `.hour`; sessions and time from `.request` alone | two questions to a record |
| `DailyUsageStat.sessionCount` (`Quotas`) | `Int?` — known, or not; `+` and `Days.sessions` follow; a day kept before decodes as known | `Int` → `Int?` |
| `Recap.Figures` (`Quotas`) | `sessions` and `perSession` are `nil` when a day of the range knows no sessions | follow `Days.sessions` |
| `Days.units` (`Quotas`) | cache offered only when a day of the range read or wrote the cache | one more question |
| `UsageHistory.lastError` (`Providers`) | why the last read failed; a failed read keeps and publishes nothing | — (new) |
| `UsageHistory.countsAnAccount` (`Providers`) | true of a history whose log is a vendor's; read by whoever sums across logins | — (new) |
| `ProviderDefinition.usageHistory(forAccount:)` · `keyDestinations` (`Providers`) | the log's request filled with the login's data source credential; its host among the key's destinations | both read `usageHistory` too |
| `ProviderFactory.history` (`Providers`) | hands the log the login's scoped secrets, the network and both clocks | one more set of dependencies |
| `zai.json` `usageHistory` + `zai-usage-log.js` | the data | — (new) |
| `todaySection` (`App`) | the failure line, and what was last read dimmed | a line |
| `Recaps` (`Monitoring`) · the leaderboard's `MonitorTokenLogs` (`App`) | leave out a login whose history counts an account | one filter |

The build-truth rows — `ENGINE_DESIGN` §1, `MODULAR_DESIGN`'s `Logs/` line —
and the users' pages ([README](README.md), [Z.ai](../../../providers/zai/README.md))
ship with the code.

### What a person sees, and does not

For a Z.ai login: the **Token Usage** card against yesterday, **Daily usage —
last 30 days** with **Tokens** and **Models**, the bars stacked by `GLM-*`,
**Hourly usage — last 24 hours** with the running five-hour window on it, and
— from the days the ledger keeps — the year's heatmap and model mix. Not
shown, because the log cannot say them: Cost, Working Time, the *Cache* and
*Hit rate* readings, projects. No card or chip is new: `Days.units`, `hasModels`
and `report.hasWorkingTime` already offer what a log knows. Its tokens are not
added to a recap or uploaded to the leaderboard — shown, never summed.

### Not done, and why

| Instead | Why not |
|---|---|
| tokens split into cached, uncached and output, or what it cost | the monitor answers neither on this host, and a subscription states no cost |
| sessions or working time from the buckets | `modelCallCount` is calls and a day's rows are its models; neither is a session |
| time worked known or not, as sessions are | the same question for every log without a `sessionGap`, which reads `0` today; its own change |
| DeepSeek's usage, which its Platform answers per API key and model | it takes the web sign-in's token, a credential no definition can look up ([DeepSeek](../../../providers/deepseek/design.md#usage-history-an-api-key-reads-none-research)) — its own change |
| Z.ai on `api.z.ai` or `dev.bigmodel.cn`, and a Team plan's series | not probed: a platform without a known clock has no log |
| MCP calls (`tool-usage`) | they are the `TIME_LIMIT` quota's own count, not tokens; a log of their own when a view asks |
| every day cut in the Mac's zone, from hourly buckets | four requests for thirty days and about forty-six for the year, for Macs outside the vendor's clock. A day the vendor names is that date; only the open days are cut here |
| a range that says which of its days it could not read | a new state of `Days`, and nothing on screen asks yet: the login's section says the read failed |
| adding a vendor's series to a recap and to the leaderboard | it would count a tool's tokens twice wherever the tool is pointed at that vendor. It takes a rule for whose a model's tokens are — the account's figure for a model being the whole of it — and model names that match between a tool's log and the vendor's, which no probe has checked |
| narrowing a tool's log by model name, so the two never meet | a name alone cannot say who served a model: `glm-4` is a paid gateway's and an open-weight one a local runner serves ([dedup §11](dedup.md#11-locally-served-models-cost-nothing-190)) — and it would drop local models, and every vendor without a series, from the only card they have |
| changing the Token card's *N% from cache* | it answers a different question (how much of the day's tokens were cache) and has its own readers |
