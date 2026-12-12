# Recap — design

> Applies [the design](../../../architecture/ARCHITECTURE.md) to Usage History:
> the words and laws are the model's ([CANONICAL §5](../../../architecture/CANONICAL_MODEL.md#5--the-laws-on-the-node-that-owns-them));
> this says how it runs. Users: [README.md](README.md). The days it reads:
> [daily-usage](../daily-usage/design.md). The values it reuses — `ModelMix`,
> `DayActivity`: [insights](../insights/design.md).

> **Status: BUILT**, including **§1a — the same point before, and every figure's
> change**, and **the money line.** Mockups: [design-concept/recap](../../../../design-concept/recap/index.html),
> [the comparison](../../../../design-concept/recap/comparison.html),
> [the money line](../../../../design-concept/recap/money.html).

## 1 · What a person asks, and what is true

Once a week, or a month, a person stops and asks: **what did all of it add up
to?** Not one login's day — *TODAY'S USAGE* and the chart answer that — but the
week or the month across every provider: what it came to, which tools it was spent on, which model did
the most, which day was the heaviest, what caching saved, and whether it was
more or less than the week or month before.

And when the week is done, a person asks one more thing: **can I keep this, or
send it?** The card lives in a popover — closed, it is gone. A **report** is
the recap written out: one self-contained HTML file, saved where the person
says, opened anywhere. It holds what the card says — the total, the change, the
split, the highlights — and the shape behind them: the day by day, the model by
model, the project by project, each provider's, model's and project's change,
every day's own figures, and the range **hour by hour** — a row a day,
twenty-four cells, shaded by what each hour spent — each read from its own
owner. A month is thirty
bars, and a page that only prints cannot say them all, so the report answers
what its reader asks of it: *in tokens?*, *which model was that day?*, *what
happened on the 7th?* — it shows another unit, stacks the bars by a split,
reads the lists for one day, and reorders a list, with a script of its own that
only shows what the recap already said. The person drives it: a button on the
card, a save panel, one file. The card only tells; saving is `ReportSaver`'s,
and a save that fails is shown, not only logged. The app never reads the file back — the days stay
the record.

A recap is **a read of a range, across providers**. It adds no source, no store
and no fetch: each login's days are `account.usageHistory.days(in:)`, and the
questions it asks of them already have owners — the unit is `Days`', the top
model `ModelMix`'s, the busiest day `DayActivity`'s. What the recap adds is
the **period** — a week or a month — as a span, and the **one law that reads
several providers in one unit**.

```swift
let week   = RecapPeriod.week.range(containing: now, calendar: calendar)   // the calendar's week
let this   = [providerId: account.usageHistory.days(in: week)]              // per provider
let before = [providerId: account.usageHistory.days(in: RecapPeriod.week.before(week, calendar: calendar))]

let recap = Recap(range: week, this: this, before: before)
recap.range         // the days it sums — the report's header, the sender's check
recap.unit          // cost only if every provider that used anything offers cost
recap.total         // Σ days.total(in: unit)
recap.change        // against before; nil when nothing was used before
recap.providers     // one part per provider: value, share — largest first
recap.topModel      // ModelMix(of: merged, in: unit).top
recap.biggestDay    // DayActivity(of: merged, in: unit).busiest
recap.projects      // ByProject(of: merged, in: unit).parts
recap.units         // its own unit, then the others every provider offers — never cost beside a token recap
recap.cost          // what the priced providers spent, beside a tokens total — nil when the unit is
                    //   cost or nothing priced; `.pricedBy` and `.unpricedBy` name the caption's
                    //   people, `.change` moves only when both sides name the same providers
recap.read(in: .tokens)   // the same range in another unit it offers: every figure follows
```

## 1a · Against the same point before, every figure

Two things a person reads wrong today:

- **An open range against a closed one.** On a Wednesday, *This week* holds
  three days and *last week* seven, so the change reads about −55% every
  Wednesday, whatever was really spent. The honest question for a range still
  running is *am I ahead of where I was at this point last week?* So an open
  range — *This week*, *This month* — is read against **the same point
  before**: the period before, cut to as many days as this one has run,
  through today. Day 3 of the week against days 1–3 of last week; the 31st of
  March against the whole of February, which has no 31st. A closed range —
  *Last week*, *Last month* — is whole against whole, as it is now.
- **One change for many figures.** The card and the report say the total's
  change, and the report each provider's, model's and project's; the time
  worked, the sessions, the active days, the average per active day and per
  session, what caching saved and its hit rate have none. Each gets its own,
  read from the same two ranges by the same rule — never counted by a view.

```swift
let range  = RecapRange.this(.week)
range.rangeBefore(containing: wednesday, calendar: calendar)   // last Mon…Wed, not last Mon…Sun
range.isOpen                                                    // true — the words say "vs same point last week"

recap.figures                  // Recap.Figures of this range
recap.figuresBefore            // Recap.Figures of the range before, in the same unit
recap.change(of: .sessions)    // .relative(0.12)
recap.change(of: .cacheHitRate) // .points(0.04) — a rate moves in points, never in percent of itself
```

A rate (the cache hit rate) changes in **percentage points**: *61% → 65%* is
*+4 pts*, never *+7%*. Every other figure changes as a fraction of its value
before, and has no change when it was nothing before. The top model and the
biggest day are names and dates, not amounts: they have no change.

Which way is *good* is the App's: spending more (the total, per active day,
per session) is the warning colour, a higher hit rate the healthy one, and the
rest (sessions, time worked, active days, cache saved) neutral — always beside
the signed text, so colour is never the only signal.

## 2 · The words

| Word | Means | Not |
|---|---|---|
| a **recap** | one range across every provider, against the range before it: the total, the change, each provider's part, the top model, the biggest day, what caching saved, the time worked and the sessions | a kept report; a new source of days; a quota |
| a **period** | the span a recap adds up: a week or a month (`RecapPeriod`) | a flag on a range; a day count |
| a **week** | the calendar's week holding a day, from the calendar's own first weekday, seven days (`RecapPeriod.week`, `DateRange.week`) | a fixed Monday; the last seven days |
| a **month** | the calendar's month holding a day, however long it runs (`RecapPeriod.month`, `DateRange.month`) | a fixed 30 days; the last thirty days |
| **the period before** | the period holding the day before this one starts — one rule for a week and a month, so a month steps a month, never a day-count back (`RecapPeriod.before`) | a stored history; a second recap; a day-count back |
| an **open** range | one that holds today: *This week*, *This month* (`RecapRange.isOpen`) | a range with future days left empty |
| **the same point before** | what an open range is read against: the period before, cut to as many days as this one has run through today, never past its own end (`RecapRange.rangeBefore`) | the whole period before; the last N days |
| a **figure** | one amount the recap says of a range: the total, the sessions, the time worked, the active days, the average per active day and per session, what caching saved, the cache hit rate (`Recap.Figure`, `Recap.Figures`) | a name or a date (top model, biggest day) |
| a figure's **change** | the figure against its own before: a fraction for an amount, percentage points for a rate (`Recap.Change`); none when there was nothing before | one rule for both; a rate's percent of itself |
| a **range** (`RecapRange`) | *this* or *last* of a period: *This week*, *Last week*, *This month*, *Last month* | the dates themselves (a `DateRange`) |
| the **unit** | what the whole recap is read in: cost or tokens, the one every provider offers | a unit per provider |
| a **part** | one provider's total in the unit, and its share of the range | a login: two logins of one provider are one part |
| the **change** | the range against the period before it, as a fraction | a change against a range with nothing in it |
| **tokens** | what `Days` and the chart count: input and output, never the cache | `totalTokensWithCache` |
| a **read in another unit** | the same recap in a unit it offers besides its own: tokens beside dollars, the cache when the range holds any (`Recap.units`, `read(in:)`) | dollars beside a token recap; a unit per provider |
| the **money line** | what the providers whose days price it spent, said beside a tokens total and naming its people — *via Claude — OpenCode Go unpriced* — with its own change when both sides count the same providers (`Recap.cost`) | a total in dollars; a unit switch; $0.00 for an unpriced provider; a change over unlike sums |
| a part's **change** | one provider's, model's or project's value against its own in the period before | a change for a part that used nothing before |
| a **day's part** | a provider's, model's or project's value on one day, and its share of that day — the range's rows, each with its part | a list rebuilt per day in another order |
| a day's **hours** | the day split by the hour of the day its records were written in, 0…23 in the log's own calendar: an hour line each, adding up to the day's tokens and cost (`DailyUsageStat.hours`, `HourUsageLine`) | sessions or working time by hour — they span hours and stay the day's |
| what a day knows of its **hours** | one of three things, each named (`DayHours`): **not read** — summed before hours were kept, the logs not asked since; **not kept** — asked, and the logs no longer hold the day; **known** — its hour lines. A day that used nothing knows its hours: none | a list that is `nil`, empty or full, each meaning something only beside whether the day was idle |
| the **hour by hour** | every day of the range with its twenty-four hours, each against the range's busiest hour; and the hours of the day added up over the range (`HourActivity`) | a clock of sessions; an average per weekday |
| a **report** | the recap written out as one HTML file: what the card says, plus the day-by-day, model-by-model and project-by-project shape and each day's own figures, in every unit the recap offers; saved only when the person saves it | a stored report the app reads back; an automatic share; a second source of days |
| the report's **page** | what the report shows, already read and already in words, once per unit (`RecapReportPage`) | the days themselves; numbers for a script to add up |

## 3 · The model

```
DateRange.week(containing:calendar:)       the calendar's week — a plain run of days    Quotas
DateRange.month(containing:calendar:)      the calendar's month — a plain run of days   Quotas

RecapPeriod  .week | .month                                                       Domain
 ├ range(containing:calendar:)             the period holding a day
 └ before(_:calendar:)                     the period holding the day before it starts — one rule for both
RecapRange   .this(RecapPeriod) | .last(RecapPeriod)                              Domain
 ├ period                                  the span it adds up — the report's words and chart rhythm
 ├ range(containing:calendar:)             this: period.range · last: period.before(period.range)
 ├ isOpen                                  this: true · last: false
 └ rangeBefore(containing:calendar:)       last: period.before(range) · this: the same point before —
                                           period.before(range), cut to the days this one has run through now

per provider id:  usageHistory.days(in: range), usageHistory.days(in: rangeBefore)
                  (two logins of one provider: Days.merged; each distinct range asked once)

Recap(range: DateRange, this: [String: Days], before: [String: Days])             Quotas
 ├ range       the days it sums — one owner of "which dates does this recap cover"
 ├ unit        cost when every range that used anything offers cost, else tokens   ← one owner
 ├ total       Σ days.total(in: unit)
 ├ change      (total − before) / before; nil when before is 0
 ├ providers   [Part]  provider · value · share — largest first, ties by id; a provider that used nothing is left out
 ├ topModel    ModelMix(of: merged, in: unit).top                                  (ModelMix)
 ├ models      ModelMix(of: merged, in: unit).parts — every model, largest first   (ModelMix)
 ├ biggestDay  DayActivity(of: merged, in: unit).busiest                           (DayActivity)
 ├ days        DayActivity(of: merged, in: unit).days — every day, oldest first    (DayActivity)
 ├ hours       HourActivity(of: merged, in: unit) — a row a day, the hours of the day summed, the busiest hour   (HourActivity)
 ├ projects    ByProject(of: merged, in: unit).parts — none when no log names one   (ByProject)
 ├ units       its own, then tokens and cache when the range holds any — never cost beside a token recap
 ├ read(in:)   the same range in a unit it offers; a unit it doesn't offer reads as it is
 ├ Part.change · change(of: a model's or project's part)   against its own value before; nil when none
 ├ providers(on:) · parts(of:on:)   the range's rows, each with its part of one day
 ├ whole       every provider's days as one — a day's own figures are read here
 ├ activeDays · dailyAverage · perSession    the days that held anything; the total over them, and over the sessions
 ├ cacheSavings · workingTime · sessions      plain sums of merged
 ├ tokens      the week in tokens beside a total in another unit; nil when the unit is tokens
 ├ cost        what the priced providers spent, beside a tokens total — nil when the unit is cost
 │             or nothing priced; `pricedBy` · `unpricedBy` the caption's people, in the split's
 │             order; `change` moves only when both sides name the same providers
 ├ figures · figuresBefore   Figures(of: days, in: unit) — this range's and the range before's, one unit
 ├ change(of: Figure) → Change?   .relative(fraction) for an amount · .points(Δ) for a rate; nil when none before
 └ isEmpty     no provider used anything

DailyUsageStat.hours        DayHours: .notRead | .notKept | .known([HourUsageLine]) — a missing key reads as not read; an idle day is known, none
DailyUsageStat.knowsHours · needsHoursRead   known ⇔ it has its lines; still to read ⇔ not read — the one place that says so
HourActivity(of:in:)        days: [Day(date · hours ×24 · isKnown)] · ofDay ×24 · busiest: Peak(date, hour)
Days.merged([Days])         several ranges as one: each date once, its days added (DailyUsageStat +)
DailyUsageStat +            two days of one date as one: every count, cost, time, savings; one line per model and per named project (UsageLine +)
```

| Type | Answers | Where |
|---|---|---|
| `DateRange.week`, `DateRange.month` | the calendar's week or month holding a day, as a plain run of days | `Modules/Quotas/Sources/DateRange.swift` |
| `RecapPeriod` | the span a recap adds up, and the period before it | `Modules/Monitoring/Sources/RecapPeriod.swift` |
| `RecapRange` | this or last of a period, and the range it is read against | `Modules/Monitoring/Sources/RecapRange.swift` |
| `HourUsageLine`, `DayHours`, `DailyUsageStat.hours` | when in the day it was spent: a line per hour, summed by the hour itself; and the three things a day can know of its hours, with their own Codable | `Modules/Quotas/Sources/` |
| `HourActivity` | the range hour by hour in a unit: each hour against the busiest, the hours of the day added up, which days know theirs | `Modules/Quotas/Sources/HourActivity.swift` |
| `Recap` | the range across providers, in one unit, against the range before; it carries its dates | `Modules/Quotas/Sources/Recap.swift` |
| `Recap.Figure`, `Recap.Figures`, `Recap.Change` | the amounts a range says, read once from its days in the recap's unit, and how one moved | `Modules/Quotas/Sources/Recap.swift` |
| `Days.merged`, `isEmpty`, `workingTime`, `sessions`, `activeDays`, `spend` | several ranges as one; whether it holds anything; plain sums; the days that held anything; the tokens by kind | `Modules/Quotas/Sources/Days.swift` |
| `DailyUsageStat` `+` | two days of one date as one | `Modules/Quotas/Sources/DailyUsageStat.swift` |

**One unit for the whole recap.** A sum across providers is only honest in a
unit every one of them can say: a provider that prices nothing would count as
$0 in dollars, and the total, the split and the change would quietly drop it.
So the recap reads in cost only when **every provider that used anything** —
this week or the week before — offers cost (`Days.units`), and in tokens
otherwise. A priced provider that sat idle has nothing to say and takes no
vote. The week and the week before are read in the same unit, so the change
compares like with like.

**The money line says what the priced side spent.** When the recap reads in
tokens because one provider prices nothing, the priced providers' dollars are
still known — they are just not a total. `Recap.cost` says them beside the
tokens total and names its people: who was counted (*via Claude*), and who the
card can't count (*OpenCode Go unpriced*) — never a bare dollar figure, and
never a $0.00 for the unpriced. It moves only when both sides count the same
providers: a change over unlike sums is said as no change. It is absent when
the recap reads in cost (the total is dollars already) and when nothing priced
(the line would be empty) — the mirror of `tokens`, which stands beside a
dollar total and is gone beside a token one.

**The merged days answer the cross-provider questions.** The top model and the
biggest day are about the week, not a provider, so the recap merges every
provider's days by date and asks `ModelMix` and `DayActivity` — never a second
count. A day owns its sum (`DailyUsageStat +`), as a line does.

**The words are the App's.** The kernel holds numbers and a unit; the card
writes them: `UsageFormat.value(_:in:)`, `change`, `duration`, a share, and the
biggest day in the person's locale. The spans are `RecapPeriod`'s and the
ranges `RecapRange`'s (Domain); the chip names, *vs last week* and the period's
word (*week*, *month*) are the App's words for them.

## 4 · The laws, each with one owner

| Law | Owner |
|---|---|
| a week is the calendar's week holding a day, from its own first weekday; a month is the calendar's month holding a day, however long it runs | `DateRange` (`week`, `month`) |
| the period before is the one holding the day before this one starts — one rule for a week and a month; this or last of a period names its range | `RecapPeriod` · `RecapRange` |
| a recap carries the days it sums; a header, a report and a sender read them there, never a second answer | `Recap.range` |
| a recap across providers reads in the unit every range offers: cost only when every provider that used anything, this week or the week before, offers cost; tokens otherwise | `Recap.unit` |
| the change is the range against the period before it, in the same unit; no change when nothing was used before | `Recap.change` |
| an open range is read against the same point before — the period before cut to as many days as it has run through today, never past that period's end; a closed range is whole against whole | `RecapRange` (`isOpen`, `rangeBefore`) |
| every figure is read once from each range's merged days in the recap's unit; an amount changes as a fraction of its value before, a rate in percentage points; none when there was nothing before. A name or a date has no change | `Recap` (`figures`, `figuresBefore`, `change(of:)`) |
| which way of a change is good is the App's, beside the signed text, never colour alone | `RecapCardView` · `RecapReportPage` (App) |
| a recap sums across logins for the person's total and names the providers it spans; two logins of one provider are one part. A login's own chart stays its own | `Recap.providers` |
| the top model is the mix's, the unnamed line never | `ModelMix` |
| the biggest day is the busiest of the merged days | `DayActivity` |
| two days of one date add up to one: every count, the cost, the time, the savings, one line per model | `DailyUsageStat` (`+`) |
| a recap is a read, never stored; a range with nothing is said, never shown as zeros | `Recap.isEmpty` · the card |
| the recap is read again only when a range or the range it is read against moved (the same point before moves every day), the lineup changed, or a login's days were read again since the last read that finished; otherwise the last read stands, and a cancelled read is read again next time | `Recaps` |
| a range that read nothing has no say in whether the merged range is priced | `Days.merged` |
| a value is written once per unit | `UsageFormat` (App) |
| a record counts in the hour of the day it was written in, in the log's own calendar, as it counts in the day; a day's hours add up to its tokens and cost | `DayAggregator` (DataSources) |
| a day knows one of three things of its hours — not read, not kept, known — and a day that used nothing knows them: none. Two days added up know their hours only when both do — half a day's hours never read as the whole day's — and stay to read while either is | `DayHours` (`+`) · `DailyUsageStat` (`knowsHours`, `needsHoursRead`) |
| an hour's share is its value against the range's busiest hour; the hours of the day are summed over the days that know theirs, each against the busiest of the twenty-four; a day that doesn't know its hours is said, never drawn empty | `HourActivity` |
| an hour is the calendar's hour of the day, so a daylight-saving day still has twenty-four cells: on the autumn change the hour that comes twice shares one cell, and on the spring change the hour that is skipped stays empty | `DayAggregator` (DataSources) |
| a day whose hours are still to read starts a re-read of the logs from that day on. **No kept day is replaced by a read that says less**, whatever it knows of its hours: when a tool has cleared its logs the kept day stays, and one whose hours were to read is marked not kept and never asked again. A re-read never loses a day | `UsageHistory` (`settled`) · `DailyUsageStat.needsHoursRead` |
| an hour's shading band is the heatmap's: five bands by its share, the App's beside its legend | `UsageHeatmap` (App) |
| a recap can be read in the units every provider offers and the range holds something in: its own, tokens, the cache — never cost when it reads in tokens. Another unit is the same recap read again, so the total, the change, the order and every part follow | `Recap.units` · `Recap.read(in:)` |
| the money line is the priced side's cost: said beside a tokens total, naming who was counted and who the card can't count; it moves only when both sides name the same providers; absent when the recap reads in cost or nothing priced — never a $0.00 for an unpriced provider | `Recap` (`cost`) · `RecapCardView` · `RecapReportPage` |
| a part's change is its value against its own in the period before, by the recap's one rule; none when it used nothing before | `Recap` (`Part.change`, `change(of:)`) |
| a day's parts are the range's rows, each with its part of the day — nothing for one the day didn't hold — so a day's part always names a row of the range and keeps its colour | `Recap` (`providers(on:)`, `parts(of:on:)`) |
| a picked day lists only what that day held, largest first; the page writes a day's parts only for the rows it used, so a range that names two hundred projects stays a small file | `RecapReportPage` · `RecapReportScript` (App) |
| the report holds what the card holds, in the card's words, plus the day-by-day, model-by-model and project-by-project shape and each day's figures read from their own owners — never a second count; its peak is the recap's biggest day, its dates the recap's range | `Recap` · `RecapReportPage` (App) |
| what the report shows is read once into a page, per unit, already in words; its markup and its script both show that page. The script picks what is shown — a unit, a stacking, a day, an order — and never counts usage or formats a number | `RecapReportPage` · `RecapReportScript` (App) |
| the report says the whole recap in plain markup, in the recap's own unit; a reader whose browser runs no script loses the choices, never the recap | `RecapHTMLReport` (App) |
| a name read from a log is text to the page and to its script — escaped in the markup, written as an escape in the data, set as text by the script — never markup | `RecapHTMLReport` · `RecapReportScript` (App) |
| one list of hues in the App: a model's colour is its place among the range's models in name order, in the chart, the mix and the report alike; a recap's providers take the same hues by their place; the report writes them as hex for light and dark | `ModelColors` (App) |
| a report is saved only when the person saves it, where they say; a write that fails is shown to them; the app never reads it back | `ReportSaver` (App) |
| the report travels alone: its own stylesheet and its own script, nothing fetched, the system's light or dark — not the app's theme | `RecapHTMLReport` (App) |

## 5 · The pieces

| Piece | Job | Where |
|---|---|---|
| `Recap`, `DateRange.week`, `DateRange.month`, `Days.merged`, `DailyUsageStat +` | the values | `Modules/Quotas/Sources/` |
| `Recaps` | the lineup's recaps: asks each login for `usageHistory.days(in:)` for every distinct range — up to eight distinct ranges, each asked once — by provider (`Days.merged`), and builds a `Recap` per range, carrying its range. Owns when it is read again (`readIfStale`): the ranges it was read for against now, and each login's last read. It cuts no days and picks no unit. Built in `ClaudeBarApp.init()` over the `QuotaMonitor`'s lineup; tests hand it `RecapLogin`s, a clock and a calendar | `Modules/Monitoring/Sources/` |
| `RecapPeriod` | *week* / *month*: the period holding a day, and the period before it | `Modules/Monitoring/Sources/` |
| `RecapRange` | `.this(period)` / `.last(period)`: the range it names, the one it is read against, and its `period` | `Modules/Monitoring/Sources/` |
| `RecapRange` words | the chip's name, what it is compared with (*vs same point last week* for an open range), its empty note, the period's word | `Sources/App/UsageHistory/RecapRange+Words.swift` |
| `RecapCardView` | renders a recap and tells: the range chips, the total in `recap.unit`, the change and what it is against, the money line when the recap is partly priced, each provider's part and its change, the highlights and each figure's change — and offers the report when the chosen recap holds something, telling `ReportSaver` to save it and showing a save that failed | `Sources/App/UsageHistory/` |
| `ModelColors` | the App's one list of hues: a model's by its place among the range's models, a provider's by its place in the split, and each as hex for the report | `Sources/App/UsageHistory/` |
| the All page (`MenuContentView`) | shows the card while the person shows the **Recap** section (`UsageSection.weeklyRecap`, a key kept from when it held weeks only; on by default, through `AppSettingsRepository.isShown`), and tells `Recaps` to read if stale when the card appears and after the logins' usage is read | `Sources/App/Views/` |
| `UsageFormat` | a value in a unit, a share, a change, a duration | `Sources/App/UsageHistory/` |
| `RecapReportPage` | what the report shows, read once from the recap for every unit it offers and written in the card's words (`UsageFormat`, `RecapRange`'s): the total and change, the money line when the view reads in another unit, each split's rows with their change, every day's value, its part of every split and its own figures, the highlights, the tokens by kind. It is the page's data; it counts nothing the recap doesn't say | `Sources/App/UsageHistory/` |
| `DayAggregator` | sums a day's records by hour beside its models and projects | `Modules/DataSources/Sources/Internal/Logs/` |
| `UsageHistory.days(in:)` | reads a day kept without hours again, once, and settles it against the kept one | `Modules/Providers/Sources/` |
| `RecapHTMLReport` | the page as one self-contained HTML file: the plain markup in the recap's unit, the page's data, the stylesheet and the script, the system's light or dark, everything escaped. Mocked up at [design-concept/recap/report.html](../../../../design-concept/recap/report.html) | `Sources/App/UsageHistory/` |
| `RecapReportScript` | the report's own script: shows another unit, the bars stacked by provider, model or project, a day's figures beside its bar, the lists for one picked day, a list in another order or in full. It reads the page's data and nothing else | `Sources/App/UsageHistory/` |
| `ReportSaver` | where a report leaves the app: the save panel (named for the range), the atomic write, the file opened when saved; a failed write is its `failure`, which the card shows. The App's edge, kept thin | `Sources/App/UsageHistory/` |

```
 card appears · usage read (monitor.readToday)
   └─ Recaps.readIfStale()            nothing when the ranges and each login's lastThirtyDays are the ones it read for
        for .this(.week), .last(.week), .this(.month), .last(.month):
          this   = each provider's days(in: range)          ← UsageHistory.days(in:), each distinct range once
          before = each provider's days(in: rangeBefore)
          Recap(range:, this:, before:)
   └─ RecapCardView(recaps:, name:) → the chosen range's recap, its RecapRange's words; an empty range says so, the chips stay
         └─ export button → ReportSaver.save(RecapHTMLReport(recap:, range:, name:)) → save panel → file, opened
                                         a failed write → saver.failure → the card's alert
```

Both ranges of a period are read together, so the chips are there whichever holds
usage, and switching reads nothing. Last week is no longer this week's
before — this week's is the same point last week — so up to eight distinct
ranges are asked, each once; closed days come from the ledger. The change's label comes from the same
`RecapRange` the recap was read for, so it always names the range before the
one on screen. The days come from the ledger for closed days and from the logs
only for the open ones (daily-usage), so reading four ranges costs little.

The card is shown while the **Recap** usage section is: `UsageSection`
owns its default (shown), the person's switch in Settings → General overrides
it, and the settings repository keeps the choice. It needs the All page,
which is offered from two providers.

## 6 · Is it easy to change?

| A person or a contributor wants… | They change |
|---|---|
| a quarter recap | `RecapPeriod`: a case and the range it names; *before* and every `RecapRange` follow |
| another highlight (a median day, cost per session) | a value built from `Days`, read in `recap.unit` — never a count in the card |
| another tool in the recap | its definition's `usageHistory`; the recap reads whatever days a login has |
| the week to start on Sunday | the person's calendar — no code |
| provider colours from the provider's look | the App: `ModelColors`' hues, or the provider's own; nothing in the kernel |
| the report to look different | its stylesheet — one place, the report's own; the words stay `UsageFormat`'s |
| another section in the report | a value built from `Days` in `recap.unit` (`Recap.days`, `Recap.models`, `Recap.projects`), then a line in `RecapReportPage` — never a count in the report or its script |
| another split in the report (by login, by tool) | a `UsageLine` and its mix; `RecapReportPage` adds one `Split`, and the chart's choice, the day's list and the sorting follow |
| hours by weekday, or an hour split by model | a value built from `DailyUsageStat.hours` beside `HourActivity`; a model per hour is an hour line per model, kept by the day |
| another thing to pick in the report | `RecapReportScript`: one more piece of what is shown, over the same page |

## 7 · Considered and rejected

| Considered | Rejected because |
|---|---|
| cost whenever any provider prices its days | an unpriced provider counts as $0: the total mixes units and the split drops it |
| a cost-and-tokens pair per highlight (totals, share, top model, biggest day), each with its own value in the unit | one rule written four times; the unit is `Days`' and the reads are `ModelMix`'s and `DayActivity`'s |
| tokens with the cache in them | the chart counts input and output; one person would see two totals for one week |
| formatting in the kernel | words, dates and locales are the App's; the kernel holds numbers |
| the card cutting each week out of `lastThirtyDays` | cutting a range is `UsageHistory.days(in:)`'s job |
| a stored weekly report | the days are the record; a kept recap is a second truth |
| the report in the person's app theme | the file travels alone: its own stylesheet keeps it self-contained and follows the system's light or dark, not a theme the reader doesn't have |
| starting every ledger over to gain the hours (a bump of the summing version) | a tool that clears its logs after thirty days would take every older kept day with it; a day kept without hours starts a re-read from that day on, and no kept day in it is replaced by less, and kept when its logs are gone |
| an hour line per model (and per project) | the day's file grows by a line per hour per model for one more row in a tooltip; the hour says how much, the day says which model |
| sessions and working time by hour | a session spans hours, and where to cut it is a second rule; an hour holds what was written in it — tokens and cost |
| the hours as an optional list (`nil` not read, empty not kept, full known) | three states hidden in one type, each true only beside whether the day was idle, and *needs a read* written wherever it was asked; `DayHours` names them and the day says `needsHoursRead` once |
| an hour line as a `UsageLine`, its name the hour in two digits | a sum by name round-trips the hour through text, and a name that doesn't parse becomes midnight; hours are summed by the hour |
| hours for the sum of two days when only one knows its own | the row would shade half the day's spend and read as all of it |
| a report with no script at all | it was the first build: a month's thirty bars could say one value, a second unit and a day's detail had nowhere to go, and each new figure made the page longer instead of deeper |
| the script adding up raw days it is handed | a second count, in a second language, with its own rounding and its own idea of a unit; the page hands it figures already read and already in words |
| an open range against the whole period before | a Wednesday's three days against last week's seven read as a fall every week; the change says when in the week it is, not what was spent |
| the same point before cut by the hour too (today's hours against the same hours last week) | hours are not known for every day (`DayHours`), so the rule would hold only sometimes; a day is the unit every figure already counts in |
| a rate's change as a fraction of itself (61% → 65% as +7%) | reads as if the rate rose seven points; points are what a person means |
| a change for the top model or the biggest day | a name and a date have no amount; *it was Sonnet before* is an insight for later, not a change |
| a charting library, from a CDN or inlined | the file travels alone and must open offline; a bar is a `div` with a height |
| every choice written out as markup the script only reveals | one page per unit, stacking and day: megabytes for a month, and the same markup written twice |
| the report rebuilding the day-by-day from `lastThirtyDays` | the shape is `DayActivity`'s and `ModelMix`'s read of the merged range; a second cut is a second truth |
| four flat cases (*thisWeek* … *lastMonth*) and a *isMonth* flag | the period hides as a Bool; *before* switches on case pairs, and a quarter is an edit to every switch |
| a parallel map of each range's dates beside the recaps | two answers to *which dates*; the recap carries its own range |
| the card opening the save panel and writing the file | saving is an OS fact at the App's edge; the view renders and tells |
| a card that reads only the chosen week | the chips would vanish on an empty week, and the change label could name a week the recap wasn't read for |

## 8 · Deferred, and open

- **The shareable image** and **the Mac's Monday notification** are not
  built. The image is the one place repo or model names could leave the Mac
  *without the person driving*, so it goes through the Leaderboard's *exactly
  what gets shared* step; the notification is a destination beside Notify!,
  never a Monitor edit. What **is** built of the Monday idea is the webhook
  send — [recap alerts](../../alerting/recap-alerts/design.md), whose
  `RecapAlerts` tells the recap destinations at the week's turn; the Mac's
  notification is a second destination when it comes. The **HTML report** is
  built too, and needs no gate: like a clipboard copy, it leaves the Mac only
  through the person's own save.
- **A one-provider Mac** has no All page, so no recap. Whether it belongs under
  *TODAY'S USAGE* there is open.
- **This week is partial.** Its change is now against the same point before
  (§1a); whether the card also says *so far* is a wording question.
- **Insights beyond the changes** — movers, new and gone models or projects, a
  pace for the open range, when in the day the work falls — are left for a
  later change; each is a value read from `Days`, never a count in a view.
- **Cost per row** — each split row naming its own cost, mocked beside the
  money line at [design-concept/recap/money.html](../../../../design-concept/recap/money.html)
  — is deferred. A login's own chart, mix and heatmap already answer
  per-provider money (their `defaultUnit` is cost when the days have it); a
  mixed lineup would render the row's cost column mostly dashes, and money
  can't be summed or compared across rows. The recap adds only the money
  line: the covered sum, with its people named.
