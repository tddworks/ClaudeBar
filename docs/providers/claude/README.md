---
description: Track Claude 5-hour session, weekly and per-model (Opus, Sonnet, Fable) limits plus Extra Usage spend, via `claude /usage` or the OAuth usage API. Use when setting up Claude or when it shows an error.
---

# Claude

Shows your Claude Code 5-hour session and weekly limits, any model-specific weekly limits (Opus, Sonnet, Fable), Extra Usage spend when it's turned on, how many **Fable resets** and **Limit resets** you hold (API mode), and today's cost and tokens from your local session logs. Pay-as-you-go API accounts get a cost card instead of quota bars. The badge names your plan: PRO, MAX, ULTRA (the plan that used to be Max 20x), TEAM or ENTERPRISE.

## Setup

1. Install [Claude Code](https://claude.ai/code) and run `claude` once in a terminal to sign in (`claude login`).
2. Settings → Providers → Claude: turn it on (it is on by default).
3. Optional: in the same pane, **Claude Configuration → Data fetching method** picks CLI or API.

## Data sources

| Mode | Needs | Pick it when |
|---|---|---|
| API (default) | OAuth credentials from `claude login` (Keychain or `~/.claude/.credentials.json`) | Almost always: one small web request per refresh, and it shows your limit resets |
| CLI | `claude` on your login shell's `PATH` | You sign in some other way (an API key, `claude setup-token`); it starts Claude Code on every refresh, which costs far more disk and CPU |

Each mode falls back to the other when it fails. In API mode, **CLI fallback** (on by default) controls whether `claude /usage` runs when the API can't answer; turn it off if running the CLI causes prompts (e.g. SSH key prompts) and you'd rather see the error. A rate-limit error never triggers the fallback, because the CLI hits the same backend.

## CLI location

If ClaudeBar can't find the `claude` program, or finds a different one than you use, set **Settings → Providers → Claude → Configuration → CLI location**. Use **Choose…** to pick the program, or type its full path and press Return. The change takes effect immediately, for every account and for Add Account's sign-in. **Reset** goes back to finding `claude` on its own.

A shell alias or function (`alias c=…`) can't be used: ClaudeBar starts a program, not a shell. Run `which c` (or `type c`) in a terminal to see what the alias runs, and choose that. An alias that only points `claude` at another config folder is a second account, not a different program: add that folder in **Accounts → Add Account**.

## Permissions

- **Keychain.** On macOS, `claude login` stores its token only in the Keychain item `Claude Code-credentials`, or `Claude Code-credentials-<hash of the folder>` when `CLAUDE_CONFIG_DIR` is set. API mode reads it through Apple's `/usr/bin/security` tool, so it normally doesn't show a Keychain prompt. When ClaudeBar refreshes an expired token it writes the new one back to the same place.
- **Folder trust.** CLI mode runs `claude` in `~/Library/Application Support/ClaudeBar/Probe`. If Claude Code asks whether you trust that folder, ClaudeBar answers the prompt, and if that fails it marks the folder as trusted in `~/.claude.json` (or `$CLAUDE_CONFIG_DIR/.claude.json`) and tries again.

## Gotchas

- **One session named "ClaudeBar Probe".** The CLI data source reuses a single Claude session instead of creating a new empty one on every refresh, so `~/.claude/projects` and the `/resume` picker stay clean. If you delete that session, the next refresh simply recreates it.
- **`claude setup-token` alone isn't enough.** The `CLAUDE_CODE_OAUTH_TOKEN` it creates can only be used for inference and can't read quota. ClaudeBar uses a full `claude login` credential when one exists, and removes that variable when it runs the CLI.
- **Slow SessionStart hooks can make Claude look unavailable.** ClaudeBar runs `claude /usage` and waits up to 20 seconds for the Usage screen. It opens only after Claude Code has finished its own startup, so hooks that take longer than that (or a very busy machine) make the CLI time out even though you're working in Claude fine. ClaudeBar then falls back to the usage API, so you only see "Claude Unavailable" if that fails too. Run `claude` in a terminal and watch for `(running SessionStart hooks… N/M)`; if that counter is still climbing after ~15 seconds, that is the cause. Speeding up or trimming those hooks fixes it, and API mode, the default, skips the CLI entirely.
- **Claude refreshes at most every 15 minutes, in either mode.** Anthropic throttles its usage endpoint hard (after a 429 it can refuse requests for up to an hour), so results are cached for 15 minutes and background refresh can't go faster than that. CLI mode keeps the same pace because each read starts Claude Code. After a 429, ClaudeBar waits for the `Retry-After` time (5 minutes if none is given) and shows "Rate limited. Retrying …".
- **"Claude usage data did not finish loading".** `/usage` shows a loading placeholder before its quota bars arrive. If it never gets past that, the usage endpoint is probably rate limited. Wait a moment, or switch modes.
- **"Usage was still refreshing".** In CLI mode, Claude Code first shows older numbers without Fable while it refreshes them. If that doesn't finish within 20 seconds, ClaudeBar keeps your last usage, Fable included, and tries again at the next refresh.
- **"Per-model breakdown unavailable (rate limited …)" on `/usage`** throttles only the breakdown under the contributing-usage heading ("What's contributing to your usage?" in Claude Code 2.1.316, "What's contributing to your limits usage?" in 2.1.289). ClaudeBar still shows the bars above it. "Rate limited - too many requests" from the CLI means the bars themselves didn't load, or the CLI reported a rate limit outside that section; ClaudeBar then tries the usage API.
- **Max or Pro billed through Apple showing "The Claude CLI did not see this account's subscription".** On some subscriptions `/usage` reports API billing instead of a plan — either the cost panel on its own, or "only available for subscription plans". ClaudeBar sees from `~/.claude.json` that you have a subscription, so it tries the API rather than showing $0.00. If the API also fails, run `claude login` again or switch to API mode.
- **"Authentication required" when you're already signed in** usually means the Keychain read failed. The log records the `security` exit status. See [troubleshooting](../../troubleshooting.md).
- **Account email and organization come from `~/.claude.json`**, because Claude CLI v2.1.79+ no longer shows them on the Usage tab.
- **More than one Claude login?** Use **Accounts → Add Account** in the provider settings to sign in with your browser or choose a `CLAUDE_CONFIG_DIR` folder. See [multiple accounts](../../features/providers/multi-account/README.md). Each account shows its own today's cost and 30-day chart, read from its own folder's logs; guest passes stay with your usual login.
- **Daily cost and token cards** read `~/.claude/projects/*/*.jsonl`. They're only calculated when the popover is open, not during background refreshes.
- **Claude Desktop's tokens** appear as their own **Claude Desktop · Token Usage** card on your usual login, read from Desktop's app-data folder: `~/Library/Application Support/Claude/buddy-tokens.json` on macOS, `%APPDATA%\Claude\buddy-tokens.json` on Windows (or `~/AppData/Roaming/Claude/buddy-tokens.json` if `APPDATA` is empty or unset). It counts Desktop on this computer only, shows no cost, and doesn't change your limits or the menu bar. Your session and weekly limits still need Claude Code: without it, Claude says so in a card with a *Set up Claude Code* button, with the Desktop card below it.
- **No session bar on Ultra.** A verified Ultra account has no 5-hour limit, so Claude shows only the weekly and model limits, and so does ClaudeBar. An Ultra account Anthropic hasn't verified yet still has a temporary session limit, and ClaudeBar shows it.
- **Fable resets and Limit resets** count the one-time limit resets Claude has given your account: Fable resets refill only Fable; Limit resets refill your session or weekly limits. Use one with `/limit-reset` in Claude Code; ClaudeBar only counts them. They show in API mode only (`claude /usage` doesn't print them), and only for accounts Claude offers resets to.
- **Share Claude Code** (guest passes) only appears for Max and Ultra accounts.
- **Claude API Budget** in the same pane only applies to pay-as-you-go API accounts, not to Max or Pro Extra Usage.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [Notch](../../features/activity/notch/README.md)
