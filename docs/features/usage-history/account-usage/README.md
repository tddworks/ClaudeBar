---
description: Account usage shows what your whole account used, day by day, as the vendor reports it (Z.ai, with your key), beside This Mac's usage from local logs. Use when it is missing, says it couldn't connect, or differs from This Mac.
---

# Account usage

Some vendors count everything your account used — from this Mac, another
computer, the web chat or a phone — and answer it to your key. ClaudeBar shows
that count under the login's quota cards, in its own section:

**ACCOUNT USAGE · reported by Z.ai · days in CST** — a **Token Usage** card
against yesterday, **Daily usage — last 30 days** and **Hourly usage — last 24
hours**, by model.

| Provider | Reads |
|---|---|
| Z.ai | Z.ai's usage monitor on the **Zhipu** platform (`open.bigmodel.cn`), with the key the quota uses. Other platforms aren't supported yet. See [Z.ai](../../../providers/zai/README.md#account-usage) |

## Account usage and This Mac

[This Mac](../daily-usage/README.md) is what your tools wrote to this Mac's
logs. Account usage is what the vendor counted for the account. Each answers
its own question, and each is the truth for it:

- **Account usage covers everywhere**, not just this Mac.
- **It is tokens by model**, with no cost, cache, sessions, working time or projects — the vendor doesn't report them.
- **Its days are the vendor's.** Z.ai's day ends at midnight in China (CST), and the section says so.
- **The two are never added together** — not on the page, in the weekly recap or on the leaderboard. Claude Code pointed at Z.ai is in both, so adding them would count it twice.

## When it can't be read

The section keeps its last numbers, dimmed, and says why under its title —
*Couldn't read your key*, *Couldn't connect* or *Couldn't find the numbers* —
with when it was last read. It never shows This Mac's numbers instead. The
next time the popover opens, it asks again.

## What is sent

Two usage questions to the vendor when the popover opens, at most once a
minute, with the key the quota already uses, to the host the quota already
calls. Nothing is kept on this Mac: the vendor keeps the history.
