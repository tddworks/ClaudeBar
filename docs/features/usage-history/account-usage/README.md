---
description: Account usage shows what a whole account used, day by day, as the vendor counts it — Z.ai's own usage monitor, read with your key — beside a login's quota. Use when the section is missing, says "Usage not updated", or differs from this Mac's logs.
---

# Account usage

Some vendors keep a count of everything your account used — from this Mac,
another computer, the web chat or a phone — and answer it to your key.
ClaudeBar shows that count below the login's quota cards: a **Token Usage**
card against yesterday, **Daily usage — last 30 days**, **Hourly usage — last
24 hours**, and the year once its sections are on.

| Provider | Reads |
|---|---|
| Z.ai | Z.ai's usage monitor on the **Zhipu** platform (`open.bigmodel.cn`), with the key the quota uses. Other platforms aren't supported yet. See [Z.ai](../../../providers/zai/README.md#account-usage) |

## How it differs from daily usage

[Daily usage](../daily-usage/README.md) is what your tools wrote to this Mac's
logs. Account usage is what the vendor counted for the account.

- **It covers everywhere**, not just this Mac.
- **It is tokens by model**, with no cost, cache, sessions, working time or projects. The vendor doesn't report them.
- **Its days are the vendor's.** Z.ai's day ends at midnight in Shanghai. Today and yesterday are shown on your own clock.
- **It is never added up with other logins**, in the weekly recap or on the leaderboard. If Claude Code is pointed at Z.ai, the same tokens may be in both, so adding them would count them twice.

## When it can't be read

The section keeps its last numbers, dimmed, and a line under its title says
what went wrong: *Couldn't read your key*, *Couldn't connect* or *Couldn't find
the numbers*. The next time the popover opens, it asks again.

## What is sent

One usage question to the vendor, at most once a minute, with the key the
quota already uses, to the host the quota already calls. Closed days are kept
in `~/.claudebar/usage-history/`, so after the first read only the last two
days are asked.
