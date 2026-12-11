---
description: The event storm of Usage with a vendor's own count added (#761) — what the screens print, the events, refusals and policies, who decided, and the hot spots that set the bounded contexts.
---

# Usage, with the vendor's count: the storm

> Step 1 of the domain flow, stormed 2026-12-11 from the journeys (17), the
> wall (`EVENT_STORM.md` §1.11, §1.12, §3, §4 — a local draft, not yet on main),
> the users' pages ([daily usage](../daily-usage/README.md),
> [recap](../recap/README.md), [leaderboard](../../leaderboard/README.md),
> [Z.ai](../../../providers/zai/README.md)) and #761's mockup
> ([design-concept/vendor-usage](../../../../design-concept/vendor-usage/index.html)).
> No code and no type names. The design it leads to is [design.md](design.md).

## What the screens print, outside in

| Where | Printed | Source |
|---|---|---|
| a login's page, under its quota | *TODAY'S USAGE* · *Cost Usage* · *Token Usage* · *Working Time* · *Vs* yesterday | journey 17 |
| the same page | *Daily usage — last 30 days* · *Hourly usage — last 24 hours* · *Usage — last year* · *Model Mix — last year* · *Projects — last year* | journey 17 · (docs) |
| the same page, the default Claude login | *Claude Desktop · Token Usage* | daily usage README |
| the *All* page | *RECAP* · *This week · Last week · This month · Last month* · *Sessions*, *time worked* | recap README |
| a webhook | *Weekly recap* | wall §1.9 |
| the Leaderboard tab | *daily token totals* · *Exactly what gets uploaded* · *Add this Mac* · *Today · 7 days · 30 days* | leaderboard README |
| a Z.ai login's page (mockup) | *TODAY'S USAGE* · *Token Usage* · *Usage not updated · Couldn't connect* · *Last read 17:50* | #761 mockup |
| the words #761 gives the person | *your account's usage everywhere, not just this Mac's logs* · *Z.ai's day ends at Shanghai midnight* | #761 CHANGELOG, READMEs |
| the quota card, beside all of it | *Fetching usage data…* · *Updated 2m ago* | wall §1.2 |

## Process

Actors: **the person** · **the clock** · **a tool on this Mac** (Claude Code,
Codex, OpenCode) · **the vendor**.

| Command | Read before it | Event | Refusal / policy | External |
|---|---|---|---|---|
| — (a tool works) | | **a request was logged** on this Mac | | a tool's own logs |
| — (the person uses the plan anywhere: a phone, the web chat, another Mac) | | **the vendor counted the account's usage** | | the vendor |
| open the popover | | **today's logs were read** | | a tool's own logs |
| open the popover, a Z.ai login | | **the account's usage was read** — *Last read 17:50* | *Couldn't read your key* · *Couldn't connect* · *Couldn't find the numbers* | the vendor's usage page, with the login's key |
| — | | **the account's usage was not updated** — *Usage not updated · Couldn't connect* | | |
| the clock, an hour after a day ends | | **a day was summed and kept** | | |
| the clock, after the vendor's day ends | | **a vendor's day was kept** [unconfirmed: whether a vendor still changes a day after it ends — a probe can confirm] | | |
| turn on *Last year*, *Model mix* or *Projects* | | **a year of logs was read**, once | | |
| hover a bar or a cell | *Daily usage — last 30 days* | — (a read) | | |
| the week or the month turned | | **the recap was read again** | ✋ *Nothing this week* | |
| export, on *RECAP* | *This week · Last week · …* | **the recap was exported** | ✋ a report that can't be written: the card says why | a file |
| the first refresh after the week turns | | **the weekly recap was sent** | | Slack or a URL |
| the clock, every hour | *Exactly what gets uploaded* | **daily token totals were uploaded** | ✋ a day over its cap, too old or in the future is left out | the board's server |

> **Policy:** the same usage written several times is counted once. (wall)

> **Policy:** cost is what the same work would cost at API list prices — *Cost is an estimate*. (daily usage README)

> **Policy:** a card reads in dollars only when everything in it can be priced; otherwise in tokens. (wall)

> **Policy:** usage is read when the popover opens, never in the background. (wall)

> **Policy:** a second login of one provider is added in, not shown apart — in the recap, and on the leaderboard (*their tokens are added together*). (wall, leaderboard README)

> **Policy:** whenever the account's usage can't be read, what was last read stays, dimmed, and the section says why. (mockup)

> **Policy:** the account's usage is never added to the recap or the leaderboard: a tool on this Mac pointed at the vendor is already in both. (#761 READMEs)

> **Policy:** the account's usage has tokens by model only — *no Cost card, no Working Time card: a vendor keeps totals, not requests*. (mockup)

## Who decided

- **A login's usage, this Mac's** accepts *open the popover* and *a day was
  summed and kept*. It decides counting once, pricing, cost-or-tokens. It
  refuses nothing that's quoted: a missing log is an empty day.
- **A login's usage, the account's** accepts *open the popover* and refuses with
  the data source's three words. The words are the **Data source**'s
  (*which step failed?*). Keeping the last read and dimming it is this
  usage's decision.
- **The recap** decides what it adds up: logins of one provider together, and
  never the account's count. Its refusals are its own (*Nothing this week*).
- **The leaderboard** decides what it uploads (*Exactly what gets uploaded*).
  It counts this Mac's days, as one device among the member's Macs.

## Crossings: events in code?

| Event | From → to | Test # (or none) | Who must hear it |
|---|---|---|---|
| a day was summed and kept | Usage → Recap, Leaderboard | none: they read days when they need them | nobody waits for it |
| the account's usage was not updated | Data source → Usage | none: the read returns its step | the person, on the section |

## Hot spots

| ⚡ | Meaning A | Meaning B | Who can decide |
|---|---|---|---|
| **Usage** (now three) | what is left: *Fetching usage data…*, *Updated 2m ago* (the quota card) | what was spent: *TODAY'S USAGE* (this Mac's logs) — and, from #761, what the account used everywhere, under the same *TODAY'S USAGE* and *Token Usage* titles | the person |
| **Whose usage** | *this Mac's logs* (daily usage README: providers that keep local session logs; the leaderboard's *Add this Mac*) | *your account's usage everywhere* (#761). Nothing printed yet tells the two apart on the page | the person |
| **Day** | ends at the Mac's midnight (*Days are calendar days in your time zone*) | *Z.ai's day ends at Shanghai midnight* (#761) | the person |
| **Usage not updated** | the quota's *Updated 2m ago* / *Last seen 3h ago* | the account's usage's *Usage not updated* / *Last read 17:50* — two wordings for "the last read stands" | the person |
| **Recap's scope** | *across every provider* (recap README) | every provider except an account's own count (#761) — the card doesn't say which are left out | the person |

## What the wall says about the contexts

Named by the question and by the word the screen prints. Read from the
clusters above:

| Candidate context | Its question | Printed as | Holds |
|---|---|---|---|
| **Usage** | *what did I use, day by day?* — one login | *TODAY'S USAGE*, *Daily usage*, *Usage — last year* | this Mac's usage, and the account's usage: one question, two counts that differ by **whose** (this Mac · the account) and **how sure** (*an estimate* · the vendor's own count) |
| **Recap** | *what did it all add up to?* — every provider, a range | *RECAP*, *Weekly recap* | what it adds up, and what it leaves out |
| **Leaderboard** | *how do my days compare with everyone else's?* | *Leaderboard*, *daily token totals* | what this Mac uploads |
| **Data source** (neighbour) | *how do we find out, and which step failed?* | *DATA SOURCE*, *Couldn't connect* | both counts' reads, and their refusals |
| **Quota** (neighbour) | *how much is left?* | *% left*, *Fetching usage data…* | — |

---

## Decided (2026-12-11)

| ⚡ | Decided |
|---|---|
| **Whose usage** | scope first: *Account usage* · 账号用量 (the vendor's count) and *This Mac* · 本机用量 (the tools' logs), each section titled by its scope |
| **Usage** (three) | the quota keeps *Fetching usage data…*; the two counts are named by scope |
| **Day** | the account's days are the vendor's, labelled: *days in CST* |
| **Usage not updated** | the step's words (*Couldn't connect*) and *last read 17:50*, never this Mac's numbers |
| **Recap's scope** | the recap adds this Mac's usage; the account's is never added |

Contexts: one — Usage History, two scopes — beside Recap and Leaderboard, unchanged.

3 contexts · 12 events · 6 refusals · 8 policies · 0 hot spots open · 1 unconfirmed
