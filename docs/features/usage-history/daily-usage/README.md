---
description: Daily usage cards in the popover show today's estimated cost, tokens and working time against yesterday, read from local Claude Code (and Mistral Vibe, Oh My Pi or OpenCode) session logs. Use when the cards are missing or the numbers look off.
---

# Daily Usage

Below a provider's quota cards, the popover can show what you've used **today**, compared with **yesterday**:

| Card | Shows | Sub-line |
|---|---|---|
| **Cost Usage** | Estimated spend at API list prices, in USD; shown only when a day holds a cost | "Saved $X (N%)" that prompt caching saved |
| **Token Usage** | Input + output + cache tokens | "N% from cache" |
| **Working Time** | Time you were active, shown only when there is some | — |

Each card ends with a line like "Vs Sep 23 +$5.00 (12.5%)": green when today is lower, orange when it's higher.

Below them, **Daily usage — last 30 days** charts the same login's last thirty days, one bar a day: **Cost**, **Tokens** (input and output), **Cache** (writes and reads) or **Models** (the bar stacked by the models the tool's log names, with each model's thirty-day part listed under the chart — hover a day and the same list shows that day's parts; only when the log names models), with the thirty-day total in the corner. Hover a bar to see that day. The chip you pick is the unit everything speaks: the corner total, the hovered day's value and each model's part are all in it. **Cost** is offered only when the log prices its records and a day holds a cost — a log that writes a cost of zero everywhere (a free plan) counts tokens instead.

The chart's **24h** chip switches it to **Hourly usage — last 24 hours**: one bar per clock hour, the last one being the hour you're in, counted in the same Cost, Tokens or Cache. When the provider's limits include a window of 24 hours or less with a known length and reset time (Claude's five-hour *Session*, OpenCode Go's *$12 per 5 hours*), its current window is a tinted band behind its hours, with its length (`5h window`) in the legend, so you can see which hours used it up. Hover an hour to see its value. An hour from a day whose hours were never kept (summed before ClaudeBar kept hours, and the tool has since cleared its logs) is a faint slot reading *hours not kept*, never a zero, and the corner total then says it counts only the *known hours*. The hours don't split by model. A tool whose log counts tokens only as a total, not as input and output, shows them as one **Tokens** part of the bar.

When the log counts cache reads (Claude Code does), a fourth chip, **Hit rate**, shows how much of the input came from the cache: cache reads over all the input (cache reads, cache writes and fresh input — a cache write is a miss), drawn as a line with a point per day or hour. The axis zooms to where your rates are: the top is 100% and the bottom is your lowest rate rounded down to 5% (e.g. 90–100%), so a few points' difference shows. The corner shows the whole range's rate (from its summed tokens, not an average of the points); hover a point for its rate and the parts it is read from (`12.1M read · 1.2M written · 220K fresh`). A day or hour that read no input is a gap in the line rather than a 0%. The hit rate doesn't split by model.

## Quick start

The cards and the chart are **on by default**. Turn each off or on in Settings → **General** → **Usage in the popover**: **Today** is the cards, **Last 30 days** the chart.

They appear for providers that keep local session logs:

| Provider | Reads |
|---|---|
| Claude | Claude Code transcripts in `~/.claude/projects/**/*.jsonl`; an added account, its own folder's `projects/`. Your usual login also gets a **Claude Desktop · Token Usage** card from `Claude/buddy-tokens.json` under app-data (`~/Library/Application Support` on Mac, `%APPDATA%` on Windows), with tokens only and no cost |
| Mistral | Vibe session metadata in `~/.vibe/logs/session/` |
| Oh My Pi | omp's session logs in `~/.omp/agent/sessions/**/*.jsonl` (or `$PI_CODING_AGENT_DIR/sessions`), subagents included; every account omp drives adds up under Oh My Pi. See [Oh My Pi](../../../providers/omp/README.md#daily-usage) |
| OpenCode | opencode's own database (`~/.local/share/opencode/opencode.db`), read directly: every assistant message of the last 30 days, whatever provider opencode drove, as one total. OpenCode 1 and 2 both work. See [OpenCode Go](../../../providers/opencode-go/README.md#daily-usage) |
| Z.ai | Z.ai's own usage monitor (`open.bigmodel.cn`): the account's token buckets per hour and day, read with the same key as the quota — the account's usage everywhere, not this Mac's logs. See [Z.ai](../../../providers/zai/README.md#usage-history) |
| Extensions | Whatever the extension's `dailyUsage` section returns; see [extensions](../../providers/extensions/README.md) |

The rows above except Z.ai's read this Mac's files. Z.ai's row asks the vendor, and counts the **account**, not this Mac: a login other tools share shows its whole account's usage, and it never adds up with other logins' days — not in the weekly recap, not on the leaderboard. If the vendor's answer can't be read, the cards keep their last numbers and a line under the section title says what went wrong.

The cards read only these; nothing is sent anywhere except a usage question to the vendor a series is read from, with the key it already uses for the quota. If you join the [Leaderboard](../../leaderboard/README.md), the providers you tick there upload their daily token totals, and nothing else from these logs.

## How the numbers are worked out

- **Days** are calendar days in your time zone. A day is summed once, an hour after it ends, and kept in `~/.claudebar/usage-history/`; after that only today's logs are read, and of those only what was added since the last read, even after a relaunch. Delete that folder to have every day summed again. A vendor-fed series' days are the vendor's: Z.ai's day ends at Shanghai midnight.
- **Oh My Pi** cost is what omp recorded for each model call; its tokens are omp's own counts per call.
- **Mistral** cost and tokens are the totals Vibe itself records for each session. The rest of this section is about Claude.
- **Cost** is an estimate: each message's tokens times the model's list price per million tokens (input, output, cache write, cache read). A cache write Claude Code keeps for an hour costs the higher 1-hour price; Claude Code writes most of its cache that way. A Claude Haiku 5.5 message whose prompt is over 100,000 tokens, cache reads and writes included, costs Anthropic's higher long-prompt prices; each message is priced on its own. Unknown Anthropic models are priced as the newest of their family (Opus 5.5, Sonnet 5.5, Haiku 5.5), and anything else at Sonnet 4.6 rates. It won't match your subscription bill, which is flat; it shows what the same work would cost on the API.
- **Local models cost nothing.** A model ClaudeBar recognises as an open-weight one (Qwen, Llama, Gemma, Mistral, …), or any model at all when Claude Code is pointed at a loopback `ANTHROPIC_BASE_URL` (ollama, LM Studio, llama.cpp), is billed at $0. Its tokens are still counted. A hosted open-weight endpoint counts too — a `qwen3-max` or `*/llama-*` model served from someone else's cloud also shows $0, so don't read a zero here as proof nobody charged you upstream.
- **Duplicates are removed.** Claude Code writes the same usage several times while streaming, in parallel tool calls, and in resumed or branched sessions. ClaudeBar keeps one entry per message and request, so the totals line up with `claude /cost`. [design.md](design.md) has the details.
- **Working time** adds up the stretches between your first and last message, and starts a new stretch after a gap of more than 30 minutes.

## Gotchas

- **Claude's cards update when you open the popover**, not in the background, because scanning the logs costs more than a quota check. The menu bar never shows them.
- **No cards at all**: there were no sessions today or yesterday, the toggle is off, or the provider doesn't keep local logs (Codex, Gemini, Copilot and the others).
- **Cost looks high on a subscription**: that's expected. It's the API list-price value of your usage, not what you paid.
- **Cost is $0 while you're on a local model**: also expected. Nothing bills you per token for inference on your own machine, so ClaudeBar reports $0 rather than inventing a Sonnet-rate figure. Token Usage keeps counting.
- **Cost is $0 but an invoice still arrived**: ClaudeBar only sees the model name and the endpoint's host, so a hosted open-weight model and a local proxy in front of a paid API both read as free. When the two disagree, the invoice wins.
- **No Cost card, and the chart opens on Tokens**: that login's log prices nothing — a free plan (OpenCode Go), or a log that records a cost of zero for every message. Rather than a `$0.00` that means nothing, the Cost card is left out and the chart counts tokens; Cache is still offered.
- **Usage on another machine** isn't counted. Only this Mac's logs are read.
- **New models**: until a model is added to ClaudeBar's price list (`claude-prices.json`), it's priced by the fallback rules above — unless its name is one of the open-weight families, or it was served locally. Either way, free.
- **The chart's first appearance takes a moment**: the first time, thirty days of logs are read; after that the closed days are kept and only today is read.

## See also

[design.md](design.md) — how a login's logs become days · [dedup.md](dedup.md) — how duplicates are found and why totals used to be ~4× too high · [extensions](../../providers/extensions/README.md) · [Claude](../../../providers/claude/README.md)
