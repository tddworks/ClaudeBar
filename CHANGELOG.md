# Changelog

All notable changes to ClaudeBar will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **AI API balance**: a new AI API (aiapi.network) provider shows your prepaid credit in dollars, from an API key pasted in Settings → Providers → AI API or from `AIAPI_NETWORK_API_KEY`. Off by default. ([#805](https://github.com/tddworks/ClaudeBar/pull/805)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/aiapi-network/README.md)

---

## [0.5.44] - 2026-12-31

### Changed

- CodeBuddy now shows its own cat logo and purple-to-teal colors instead of a placeholder mark. [#803](https://github.com/tddworks/ClaudeBar/pull/803) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/codebuddy/README.md)

### Fixed
- **The newest Claude models are estimated at their own prices**: Opus 5.6 was priced as Opus 5, Sonnet 5.6 as Sonnet 5, and Fable 5.2 and Mythos 5.2 as version 5. A newer version now costs what the newest listed of its family does. ([#801](https://github.com/tddworks/ClaudeBar/pull/801))

### Added
- **Anubis Router balance**: a new Anubis Router provider shows what is left in your wallet, from an API key pasted in Settings → Providers → Anubis Router or from `ANUBIS_API_KEY`. Off by default. ([#802](https://github.com/tddworks/ClaudeBar/pull/802)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/anubis-router/README.md)

---

## [0.5.43] - 2026-12-27

### Fixed
- **The chosen chip on the usage chart and the Leaderboard is readable**: in Light, Dark, CLI and Christmas its words were nearly the colour of the chip behind them. They now use the theme's main text colour on a light accent tint. ([#791](https://github.com/tddworks/ClaudeBar/issues/791))
- **A $0 spending limit reads EMPTY, not HEALTHY**: with $0 left of a $0 limit, a quota counted as full, so its status, the menu bar and alerts treated it as having room. ([#798](https://github.com/tddworks/ClaudeBar/pull/798))

### Added
- **Flatkey balance**: a new Flatkey provider shows what is left of your Flatkey credits, in dollars, from an API key pasted in Settings → Providers → Flatkey or from `FLATKEY_API_KEY`. Off by default. ([#797](https://github.com/tddworks/ClaudeBar/pull/797)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/flatkey/README.md)
- **Kunavo** shows the wallet after holds and the remaining monthly limits for the key, group and account. ([#798](https://github.com/tddworks/ClaudeBar/pull/798)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/kunavo/README.md)

---

## [0.5.42] - 2026-12-26

### Fixed
- **Claude reads your login when `CLAUDE_CONFIG_DIR` is set**: Claude Code stores credentials in a folder-hashed Keychain item whenever `CLAUDE_CONFIG_DIR` is exported, even to `~/.claude`. ClaudeBar now reads that item and runs CLI mode with the same login. ([#784](https://github.com/tddworks/ClaudeBar/issues/784))
- **Account switching no longer picks a login with no quota percentage**: when the active login went over 100% used, ClaudeBar could suggest or auto-switch to an unfetched or balance-only login, and pick a balance-only login as best. ([#793](https://github.com/tddworks/ClaudeBar/pull/793))
- **OpenAI API spend displays zero correctly** when the costs response sends zero with an unusually large exponent. ([#794](https://github.com/tddworks/ClaudeBar/issues/794))
- **The All tab shows usage counts for providers with no quota limit**: a provider that reports a count without a ceiling (such as Copilot Business's monthly AI credits used) showed `--` and *Healthy* on **All**. Both Rings and Bars now show its count and reset countdown instead.
- **Codex shows your monthly credit limit in a ChatGPT Business workspace**: a member limited by credits saw *No rate limits available yet*. The card now shows what's left of the monthly limit, when it resets, and the credits used. ([#783](https://github.com/tddworks/ClaudeBar/issues/783))

---

## [0.5.41] - 2026-12-24

### Fixed
- **Claude's Fable limit no longer disappears in CLI mode**: Claude Code can show older numbers without Fable while it refreshes. ClaudeBar now waits for the new ones, and keeps your last usage if they don't arrive. ([#788](https://github.com/tddworks/ClaudeBar/pull/788))
- **Copilot Business seats with no limit show the AI credits used**: a seat your organization pays for by usage said *No usage data*. It now shows the credits used this month and when they reset. ([#785](https://github.com/tddworks/ClaudeBar/issues/785))
- **The ⚠ on the account card means a missed update, and says so**: it appeared 5 minutes after every refresh, even with a 15-minute Refresh Interval. It now waits until two refreshes are overdue, and hovering it says how old the numbers are and why. ([#787](https://github.com/tddworks/ClaudeBar/pull/787))

### Added
- **CodeBuddy credits in the menu bar**: see the credits left on your plan, read from the CLI sign-in already on this Mac — nothing to copy. ([#782](https://github.com/tddworks/ClaudeBar/pull/782)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/codebuddy/README.md)
- **Webhooks can target a Lark (Feishu) group**: pick **Lark** as the channel and paste the bot's URL; with 签名校验 on, paste its sign key and every send is signed. A signature Lark refuses shows as *Failed — lark 19021*. ([#780](https://github.com/tddworks/ClaudeBar/pull/780)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/alerting/webhooks/README.md)

---

## [0.5.40] - 2026-12-16

### Removed
- **Breaking:** Z.ai's `Zhipu dev (dev.bigmodel.cn)` platform and settings-file match were removed (it is an unreachable private host). Pick **Z.ai** (`api.z.ai`) or **Zhipu** (`open.bigmodel.cn`) in Settings and update `~/.claude/settings.json` if it points there. ([#775](https://github.com/tddworks/ClaudeBar/pull/775))

### Fixed
- **A rank of 100 or more reads whole**: from 100th place, *Your rank* broke the number over two lines ("#12" over "2") and the board showed the place as "1…". The rank now stays on one line, and the board shows the whole place. ([#778](https://github.com/tddworks/ClaudeBar/pull/778))
- **Z.ai shows account usage on every platform**: account usage previously read only when Platform was set to Zhipu, leaving Z.ai (`api.z.ai`) and Claude Code settings blank. It now reads from whichever Z.ai or Zhipu host your key uses, on the same Shanghai clock. ([#774](https://github.com/tddworks/ClaudeBar/pull/774))
- **The single-line menu bar readout gives each window its own colour**: with two quota windows on one line, a healthy window was painted in the worse window's colour; only the stacked form tinted per window. Both forms do now. ([#773](https://github.com/tddworks/ClaudeBar/pull/773))
- **OpenCode Go shows your real usage with OpenCode 2**: it keeps your sign-in in its database, where ClaudeBar didn't look, so every quota read 100% left. ClaudeBar now uses that sign-in, and still reads OpenCode 1's `auth.json`. ([#768](https://github.com/tddworks/ClaudeBar/issues/768))

---

## [0.5.39] - 2026-12-14

### Fixed
- **Claude's weekly card shows its pace marker again**: newer Claude Code CLIs print how far into each window you are after the reset time, so ClaudeBar lost the weekly reset and read the session's time used as its time left. Both now count down to the real reset. ([#771](https://github.com/tddworks/ClaudeBar/pull/771))
- **A key-only product's Default account goes away when you remove it**: Remove… beside other logins now deletes the row — the first added login becomes the Default account, its key the product's own. Removed alone, the empty slot stays. ([#763](https://github.com/tddworks/ClaudeBar/issues/763))
- **Kimi shows your quotas again**: ClaudeBar opened from Finder or at login couldn't find `kimi` where its installer puts it, and showed no data. With Kimi Code 2.10 it also showed the 5-hour limit as the monthly one; each now has its own numbers. ([#767](https://github.com/tddworks/ClaudeBar/issues/767))

---

## [0.5.38] - 2026-12-12

### Fixed
- **Opening Z.ai no longer crashes ClaudeBar**: the account usage chart trapped on days the vendor reported nothing; it now draws only the kinds the account counts.

### Added
- **The recap's money line**: when one provider prices nothing and the card reads in tokens, it says what the priced side spent under the total — *$186.42 via Claude — OpenCode Go unpriced* — with its own change when both ranges count the same providers. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/recap/README.md)

---

## [0.5.37] - 2026-12-11

### Fixed
- **Z.ai's default account can be removed**: for a provider with no CLI, the key typed in Settings was stuck because every default login counted as a CLI's. **Remove…** now forgets it (a key in your environment or settings file stays). ([#763](https://github.com/tddworks/ClaudeBar/issues/763))
- **One Claude email in two organizations can be two accounts**: a Team seat and a personal Max plan are no longer refused as "already listed". Each shows its own limits, and the new one is named after its organization. ([#722](https://github.com/tddworks/ClaudeBar/issues/722))

### Added
- **Z.ai shows your account's usage**: an *Account usage* section reads Z.ai's own usage monitor (Zhipu platform) with your key — what the account used everywhere, by day, hour and model — beside *This Mac*, never added to it. ([#761](https://github.com/tddworks/ClaudeBar/pull/761)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/account-usage/README.md)

---

## [0.5.36] - 2026-12-10

### Fixed
- **Grok usage works after `grok` updates to 2.x**: its sign-in now goes through Cursor, which xAI's billing refused. ClaudeBar asks `grok usage` instead and shows your plan and its limit; Test Connection works too. ([#748](https://github.com/tddworks/ClaudeBar/issues/748))

---

## [0.5.35] - 2026-12-09

### Changed
- Claude now reads your limits through the usage API by default, one small web request instead of starting Claude Code on every refresh; CLI mode stays a choice and the fallback, and now runs at most every 15 minutes. A mode you already picked is kept. [#754](https://github.com/tddworks/ClaudeBar/issues/754) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/claude/README.md#data-sources)
- **Recap compares at the same point, for every figure**: This week and This month now compare with the same days of the period before, so a Monday no longer shows a big fall. Each provider, sessions, time worked, averages and cache hit rate show their own change. ([#755](https://github.com/tddworks/ClaudeBar/pull/755)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/recap/README.md)

---

## [0.5.34] - 2026-12-08

### Fixed
- **Claude and Codex limit checks work when Headroom is installed**: a lookup treated Headroom's shell function as the CLI path, so the check failed to start. It now uses the real executable and ignores a function body. ([#752](https://github.com/tddworks/ClaudeBar/issues/752))
- **Kimi quotas work with current Kimi Code**: ClaudeBar now finds the current CLI's default sign-in and answers its project-trust prompt instead of showing no data. ([#750](https://github.com/tddworks/ClaudeBar/issues/750))
- **Settings can be found again after switching apps**: a click on another app hid the Settings window behind it, and ClaudeBar was in neither ⌘Tab nor the Dock. While Settings is open ClaudeBar now shows in both; closing Settings puts it back in the menu bar only. ([#747](https://github.com/tddworks/ClaudeBar/pull/747))

### Added
- **Impact Relay balance**: a new Impact Relay provider shows the balance your new requests can still use, in dollars, from an API key pasted in Settings → Providers → Impact Relay or from `IMPACT_API_KEY`. Off by default. ([#749](https://github.com/tddworks/ClaudeBar/pull/749)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/impact-relay/README.md)

---

## [0.5.33] - 2026-12-04

### Changed
- Bug fixes and improvements.

---

## [0.5.32] - 2026-12-04

### Changed
- **The usage chart's Hit rate is a line on a zoomed axis**: 0–100% bars all looked full for a working cache. The rate is now a line from your lowest rate (rounded down to 5%) to 100%, a day without input is a gap, and hovering shows what was read, written and fresh. ([#743](https://github.com/tddworks/ClaudeBar/pull/743)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md)

### Fixed
- **A click outside the popover closes it**: only a second click on the menu bar item closed it when the popover did not take keyboard focus. A click on the desktop or another app now closes it too, as Esc already does. ([#745](https://github.com/tddworks/ClaudeBar/issues/745))
- **Usage chart chips stay on one line each**: with Hit rate added, the chart's chips broke their own words in two ("Toke / ns"). They now keep whole and wrap onto a second row when the card is too narrow, and the colour legend sits on its own line under them. ([#741](https://github.com/tddworks/ClaudeBar/pull/741))
- **The cache hit rate counts cache writes as misses**: it read about 100% every day for Claude Code, because input written to the cache was left out. It is now cache reads over all the input, writes included. ([#742](https://github.com/tddworks/ClaudeBar/pull/742))
- **Usage chart days stay on their date after a time zone change**: days kept before it were drawn a column early, so yesterday looked empty. Days now follow the Mac's current zone. ([#740](https://github.com/tddworks/ClaudeBar/pull/740))

---

## [0.5.31] - 2026-12-03

### Changed
- Breaking: Antigravity's App no longer falls back to Cloud. Select Cloud or CLI in Settings if you relied on it. App stays the default. Cloud works with 2.36+; CLI runs `agy usage --json`. You can set a custom `agy` path. ClaudeBar uses the official icon. ([#726](https://github.com/tddworks/ClaudeBar/pull/726)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/antigravity/README.md)

### Fixed
- **The menu bar item is ClaudeBar's own and never goes blank**: ClaudeBar now creates its menu bar item instead of borrowing SwiftUI's, so nothing replaces the label, nothing can loop redrawing it, and it keeps updating after sleep. ([#727](https://github.com/tddworks/ClaudeBar/issues/727))
- **Token bars for logs that count only a total**: a tool whose log keeps tokens as one total, not input and output, drew empty bars in the usage chart's Tokens view; they now show as one Tokens part. The 24h total also says when it counts only the known hours. ([#736](https://github.com/tddworks/ClaudeBar/pull/736))
- **A `CLAUDE_CONFIG_DIR` or `CODEX_HOME` you already set is left alone**: the in-use lines overwrote it on every `claude` and `codex` run. They now set it only when it's empty, and a block an earlier ClaudeBar wrote is updated in place at launch, where the file can be written. ([#725](https://github.com/tddworks/ClaudeBar/issues/725)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/in-use/README.md)

### Added
- **See your cache hit rate**: the daily usage chart has a Hit rate chip that shows, per day or hour, how much of the input came from the cache. It appears when the log counts cache reads, as Claude Code's does. ([#738](https://github.com/tddworks/ClaudeBar/pull/738)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md)
- **Liquid Glass theme**: the whole popover is clear macOS glass over your desktop; cards, tabs and buttons are glass too. Frosted before macOS 26, solid with Reduce Transparency. ([#733](https://github.com/tddworks/ClaudeBar/pull/733)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/app/themes/README.md)
- **See which hours used your quota**: the daily usage chart has a 24h range with a bar per hour, the current five-hour window shaded (Claude, OpenCode Go). ([#732](https://github.com/tddworks/ClaudeBar/pull/732)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md)

---

## [0.5.30] - 2026-11-28

### Changed
- Bug fixes and improvements.

---

## [0.5.29] - 2026-11-20

### Changed
- **The recap's HTML report says more, and answers back**: each provider's, model's and project's change, every day's own figures, tokens by kind. Switch cost, tokens or cache, stack the bars by provider, model or project, click a day to read it alone, sort a list. ([#719](https://github.com/tddworks/ClaudeBar/pull/719)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/recap/README.md)

### Added
- **Claude's limit resets**: in API mode, Claude shows how many Fable resets and limit resets your account holds, for accounts Claude gives them to. Use one with `/limit-reset` in Claude Code. ([#720](https://github.com/tddworks/ClaudeBar/pull/720)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/claude/README.md)
- **The recap's HTML report shows when in the day you work**: an *Hour by hour* heatmap, a row a day and a cell an hour, shaded by what the hour spent. Point at a cell for its cost and tokens. Days from before this version whose logs are gone keep their totals without hours. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/recap/README.md) ([#721](https://github.com/tddworks/ClaudeBar/pull/721))

---

## [0.5.28] - 2026-11-17

### Fixed
- **Command Code shows your monthly Credits card again**: Command Code moved `planId` and the billing period from `/alpha/billing/credits` to `/alpha/billing/subscriptions`, so the monthly Credits bar vanished when 5-hour or weekly limits were present. ([#714](https://github.com/tddworks/ClaudeBar/issues/714)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/commandcode/README.md)
- **A permission prompt no longer leaves a session on Needs you**: after you answered, the session could show **Needs you** for the rest of its turn. A permission prompt shows **Working** again, as before 0.5.27; a question Claude asks still shows **Needs you**. ([#713](https://github.com/tddworks/ClaudeBar/pull/713)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/activity/session-hooks/README.md)
- **Daily usage's per-model list is no longer cut off**: on **by model**, hovering a bar added that day's models below the chart, where the popover's bottom bar could hide them. Each model's 30-day part now always sits under the chart, and hovering shows that day's in the same rows. ([#718](https://github.com/tddworks/ClaudeBar/pull/718))
- **A session reads 5h only when its provider says it lasts 5 hours**: the menu bar, notch, Touch Bar and Notify! printed *5h* for every session. A session whose length the provider doesn't state now reads **Session**. ([#715](https://github.com/tddworks/ClaudeBar/pull/715))

### Added
- **Muse Code allowances**: see your session and weekly allowance left, reset times and tier using your stored Meta login. Runs `muse usage --json`; no API key needed. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/meta-muse/README.md) ([#715](https://github.com/tddworks/ClaudeBar/pull/715))

---

## [0.5.27] - 2026-11-13

### Changed
- **A Claude Code session with work left running isn't Done**: when Claude ends its turn with a shell or agent still running in the background, the session shows **In background** with what runs (*1 shell*) and counts as working, like iTerm2's tab, until that work finishes. ([#712](https://github.com/tddworks/ClaudeBar/pull/712)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/activity/session-hooks/README.md)
- **Breaking: with "Warn when a quota will run out before it resets" on, a low quota that lasts is no longer red**, here or on the notch. Critical now means it runs out within a tenth of the window. Turn the option off to keep the fixed thresholds. ([#707](https://github.com/tddworks/ClaudeBar/issues/707)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/quota/status-colors/README.md)

### Fixed
- **Needs you shows when Claude waits on you**: a permission prompt, or a question Claude asks you, now shows the session as **Needs you** with what it asks, as iTerm2's tab does. Before, ClaudeBar never installed the hooks that say so and showed **Working**. ([#712](https://github.com/tddworks/ClaudeBar/pull/712)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/activity/session-hooks/README.md)
- **A status alert comes once per window**: with "Warn when a quota will run out before it resets" on, pausing and resuming could flip a login between low and critical and tell you each time. Each status is now told once until its quota resets. ([#709](https://github.com/tddworks/ClaudeBar/pull/709)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/alerting/status-alerts/README.md)
- **The log loses no line to a race**: on Windows a new log's first line could vanish while a program started, and when two ClaudeBar processes wrote the log at once (the Windows app and its upload), one could overwrite or throw away the other's lines. ([#696](https://github.com/tddworks/ClaudeBar/issues/696))
- **A program that ends right after logging keeps its last lines**: the log writes each line on a queue of its own, which `exit` ended with the lines still on it, so ClaudeBar for Windows' hourly upload never logged its outcome. `AppLog.flush()` waits for them. ([#701](https://github.com/tddworks/ClaudeBar/issues/701))
- **On Windows, usage history no longer takes minutes to read a big log folder**: listing it opened every file to read it, and the antivirus scanned each one, so omp's 15,000 session files took 1–3 minutes once unread for 20 minutes. No file is opened now. ([#704](https://github.com/tddworks/ClaudeBar/issues/704))
- **A day that appears or grows after an upload now reaches the Leaderboard**: a provider shared later, a login added later or a session past midnight left those days off the board, or short on it. Such a day now goes again with its whole total; one that reads smaller isn't sent. ([#680](https://github.com/tddworks/ClaudeBar/issues/680))

### Added
- **Jump to a Claude Code session's terminal**: click a session in the popover's Claude Code card or the notch, or press its number (1–9), and its iTerm2 tab (and tmux pane) or Ghostty terminal comes to the front; Terminal, Warp and WezTerm come forward as they are. ([#708](https://github.com/tddworks/ClaudeBar/pull/708)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/activity/session-hooks/README.md)
- **UberLLM prepaid balance**: a new UberLLM provider shows the credit your new requests can still use, in dollars, from an API key pasted in Settings → Providers → UberLLM or from `UBERLLM_API_KEY`. Off by default. ([#706](https://github.com/tddworks/ClaudeBar/pull/706)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/uberllm/README.md)

---

## [0.5.26] - 2026-11-09

### Fixed
- **DeepSeek no longer flips to "$0.00" and "quota depleted" when your account holds several currencies**: DeepSeek lists them in a changing order and ClaudeBar read the first, so an empty USD entry could replace your CNY balance. It now shows the currency that has money. ([#684](https://github.com/tddworks/ClaudeBar/issues/684)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/deepseek/README.md)
- **Linux finds a CLI installed with nvm, Volta, fnm, mise or asdf without a shell**: a service or `wsl.exe -e` didn't read the shell setup that puts their folders on `PATH`. nvm's default version comes first, and the CLI runs on its manager's Node, not an older one in `/usr/bin`. ([#682](https://github.com/tddworks/ClaudeBar/issues/682))
- **In WSL, Claude and Codex are read instead of timing out**: WSL takes back an idle distro's memory, so their CLIs started from the disk, 18–24 s for Claude and 11–19 s for Codex, past their 20 s and 15 s. They now get time to start there; one that answers at once is read as before. ([#685](https://github.com/tddworks/ClaudeBar/issues/685))
- **On Windows, a renewed login is no longer lost when a program starts**: a save made while the app started a program, such as the hourly upload's `schtasks.exe`, could fail and leave Claude or Codex signed out; usage history's kept days and scans were lost the same way. ([#692](https://github.com/tddworks/ClaudeBar/issues/692))
- **The log keeps its errors for what went wrong**: a CLI that isn't installed and a Keychain item that isn't there were errors at every refresh, all 864 a day on one Windows PC. A missing CLI is now noted once, and on the Mac a Keychain that refuses a read says so again. ([#693](https://github.com/tddworks/ClaudeBar/issues/693))

### Added
- **Runcrate credit balance**: a new Runcrate provider shows your remaining credits in dollars, from an API key pasted in Settings → Providers → Runcrate or from `RUNCRATE_API_KEY`. Off by default. ([#688](https://github.com/tddworks/ClaudeBar/pull/688)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/runcrate/README.md)

---

## [0.5.25] - 2026-11-03

### Changed
- **Usage history no longer re-reads today's logs after a relaunch**: what a scan read is kept in `~/.claudebar/usage-history/scans/`, so a new process reads only what was added since. On Windows the hourly upload's read went from 117 s to 3 s. ([#659](https://github.com/tddworks/ClaudeBar/pull/659)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md)
- **Copilot measures your AI credits against your plan**: Billing reads GitHub's AI credit report and asks for your Copilot plan (Pro 1,500 credits, Pro+ 7,000, Max 20,000, Business 1,900, Enterprise 3,900) instead of a number that defaulted to 50. ([#662](https://github.com/tddworks/ClaudeBar/pull/662)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/copilot/README.md)

### Fixed
- **Claude shows its limits when only the per-model breakdown is rate limited**: Claude Code 2.1.316's `/usage` can say "Per-model breakdown unavailable (rate limited …)" below bars that have their numbers, and ClaudeBar failed the whole read as "Rate limited - too many requests". ([#677](https://github.com/tddworks/ClaudeBar/issues/677)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/claude/README.md)
- **Claude Haiku 5.5's long prompts cost what Anthropic charges**: a message whose prompt, cache included, tops 100,000 tokens pays higher prices, not up to 5× less. An unlisted Opus or Sonnet costs as Opus 5.5 or Sonnet 5.5; Bedrock prices all current Claude models (was $0). ([#676](https://github.com/tddworks/ClaudeBar/pull/676)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md)
- **Codex shows your credit balance in credits, with no made-up limit**: it read "$0 spent of $1,000" in API mode. A **Credits** card now shows the balance as Codex's `/status` does, "62,500 credits" or "Unlimited", in RPC mode too. ([#675](https://github.com/tddworks/ClaudeBar/pull/675)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/codex/README.md)
- **Cursor team seats with a spend cap show their usage**: an Enterprise seat that Cursor gives a dollar cap instead of a plan read "No usage data found in Cursor response". It now shows Monthly as dollars left of the cap, and Team Pool when the team shares one. ([#614](https://github.com/tddworks/ClaudeBar/issues/614)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/cursor/README.md)
- **Kiro gives each bonus grant its own card, and a reset on the 31st no longer shortens the month**: two grants shared one card, and a March 31 reset made a 28-day month. ([#673](https://github.com/tddworks/ClaudeBar/pull/673)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/kiro/README.md)
- **Kiro shows its credits again with kiro-cli 2.37**: its new engine took `/usage` as a chat message. ClaudeBar now asks the engine directly, and reads `/usage` when the engine gives no usage. ([#671](https://github.com/tddworks/ClaudeBar/issues/671)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/kiro/README.md)
- **Oh My Pi no longer drops what omp reports**: an account omp signed out reads "Signed out" and why, a balance with no limit shows what's left, saved resets show with their expiry, and Kimi's weekly quota is listed once. ([#663](https://github.com/tddworks/ClaudeBar/pull/663)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/omp/README.md)
- **Codex Pro's weekly limit is called Weekly, not Session**: Pro has no 5-hour limit. RPC mode now shows your plan too, and a card shows how many usage limit resets you have. ([#664](https://github.com/tddworks/ClaudeBar/pull/664)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/codex/README.md)
- **OpenRouter says when a key can't read credits**: OpenRouter now shows the balance only to a Management key, and ClaudeBar showed the 403 a regular API key gets as "Authentication required". The card now says to create a Management key. ([#665](https://github.com/tddworks/ClaudeBar/pull/665)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/openrouter/README.md)
- **Bedrock prices Claude through `global.` profiles, and Claude 5 and 5.5**: they cost $0 before, and Opus 4.5 was priced at $15/$75 instead of $5/$25. ([#665](https://github.com/tddworks/ClaudeBar/pull/665)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/bedrock/README.md)
- **Windsurf reads Devin Desktop's plan**: since Windsurf became Devin Desktop, the plan is saved in a `Devin` folder and under a new name; the card showed the old Windsurf copy or nothing. ([#665](https://github.com/tddworks/ClaudeBar/pull/665)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/windsurf/README.md)
- **Gemini says Google retired its login for individual tiers**: since 2026-06-18 Google refuses the Gemini CLI's Login with Google for Code Assist for individuals, AI Pro and Ultra. The card now says so and points to a Code Assist Standard/Enterprise license or Antigravity. ([#665](https://github.com/tddworks/ClaudeBar/pull/665)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/gemini/README.md)
- **Antigravity restores Gemini Weekly and Argon quota pools**: uses the official CLI User-Agent to retrieve Gemini rolling pools and the dedicated Argon Weekly bucket. ([#646](https://github.com/tddworks/ClaudeBar/issues/646)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/antigravity/README.md)
- **Grok shows full remaining for periods without usage, and Kiro parses ISO dates**: an unmetered Grok period displays 100% remaining with countdown, Kiro parses YYYY-MM-DD dates, and empty snapshots show a fallback message. ([#667](https://github.com/tddworks/ClaudeBar/issues/667)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/grok/README.md)
- **Claude badges Ultra, the plan that was Max 20x**: Max 5x stays MAX, team seats read TEAM, Share stays on Ultra, and a verified Ultra account, with no 5-hour limit, shows its weekly and Fable limits, not an error. Sonnet 5.5 cache reads and Haiku 5.5 cost what Anthropic lists. ([#666](https://github.com/tddworks/ClaudeBar/pull/666)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/claude/README.md)

---

## [0.5.24] - 2026-10-29

### Fixed
- **Cursor shows usage again after its October update**: newer Cursor seals its sign-in, and cursor.com said "Session expired". ClaudeBar opens it with Cursor's own key: the Keychain item “Cursor Safe Storage” on the Mac (macOS asks to allow it), `Local State` on Windows. ([#655](https://github.com/tddworks/ClaudeBar/issues/655)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/cursor/README.md)
- **A mapping script that never ends no longer stalls its provider**: a script gets 5 seconds and 256 MB; past either, that refresh fails with the error instead of hanging or filling memory. ([#651](https://github.com/tddworks/ClaudeBar/pull/651)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/ENGINE_DESIGN.md)

### Added
- **Refresh faster while a quota moves**: an opt-in switch under Sync & Alerts. While a quota rises, the background wait halves each time, down to a minute; once it stops, it grows back to your interval. ([#642](https://github.com/tddworks/ClaudeBar/issues/642)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/monitoring/adaptive-refresh/README.md)

---

## [0.5.23] - 2026-10-26

### Added
- **Windows reads a login from Credential Manager**: a provider that finds its login in the Keychain on the Mac, as Copilot finds the GitHub CLI's, finds it in Credential Manager on Windows; a login ClaudeBar renews is saved back to its item. Mac logins are unchanged. ([#641](https://github.com/tddworks/ClaudeBar/pull/641)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#10--one-package-three-platforms)

---

## [0.5.22] - 2026-10-25

### Fixed
- **Hidden-window updates**: animations and live labels stop while their window is closed and resume on reopening, including a remaining status-dot loop after the 0.5.21 fix. Sync animations respect Reduce Motion. ([#643](https://github.com/tddworks/ClaudeBar/issues/643))
- **The recap's report saves**: the card's share button now opens the save panel — before, on a Mac where the popover was the app's only window, nothing happened. ([#637](https://github.com/tddworks/ClaudeBar/pull/637))

---

## [0.5.21] - 2026-10-24

### Fixed
- **The popover no longer pins a CPU core**: with the popover open during a refresh, it could redraw nonstop and take over half a core. The header's pulsing dot no longer does that. ([#643](https://github.com/tddworks/ClaudeBar/issues/643))

---

## [0.5.20] - 2026-10-23

### Changed
- **An app's own server on Windows**: a provider reading an app's server on this machine, as Antigravity's `local` source does, now reads it on Windows, running no program to find it. Mac quotas are unchanged. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#10--one-package-three-platforms) ([#590](https://github.com/tddworks/ClaudeBar/pull/590))
- **A quota turns low when it will run out before it resets**: with the warning on, colours and alerts follow the forecast, so a quota on pace is never marked low and the threshold setting is gone. ([#613](https://github.com/tddworks/ClaudeBar/pull/613)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/quota/status-colors/README.md)

### Fixed
- **No pool line for a single login**: when only one of your logins has a percent left (the other shows just a balance), the popover no longer says "62% left across 1 login"; that login's card already says it. A balance-only login is no longer counted as 100% left either. ([#630](https://github.com/tddworks/ClaudeBar/pull/630))
- **Alibaba shows the Alibaba Cloud logo**: the provider's card, popover and menu bar carried a question-mark placeholder; now the official mark sits on the brand-orange tile, in light and dark. ([#622](https://github.com/tddworks/ClaudeBar/pull/622))

### Added
- **Told when a login signs out**: when a refresh finds a sign-in has ended, one notification says so with what to run, *Claude · work signed out*, and again only after you sign back in. Webhooks can send it too, with a new "Signed-out alerts" tick. ([#621](https://github.com/tddworks/ClaudeBar/pull/621)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/alerting/signed-out/README.md)
- **Hide the notch when nothing's happening**: Settings → General → *When Nothing's Happening* can now hide the notch instead of showing the quota, so it appears only while a session works, waits for you or just finished, or a quota runs low. ([#627](https://github.com/tddworks/ClaudeBar/issues/627)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/activity/notch/README.md)
- **Linux runs a CLI fetch on a pseudo-terminal**: Claude's and Kimi's CLI sources and Codex's tty fallback read their screen there as the Mac does — the Mac's interactive session became one copy, and Linux answers it with a pty of its own. ([#615](https://github.com/tddworks/ClaudeBar/pull/615)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#10--one-package-three-platforms)
- **A product's logins sum to one pool**: from two logins, the popover adds what its logins have left — "340% left across 3 logins". ([#617](https://github.com/tddworks/ClaudeBar/pull/617)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/providers/quota-pools/README.md)
- **An empty product can rest**: turn on *Rest when empty* per product and, while every login has run out, its pill and menu-bar readout dim with a RESTING label until a refresh shows room. Its switch stays yours. ([#619](https://github.com/tddworks/ClaudeBar/pull/619)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/monitoring/rest-when-empty/README.md)
- **Recap by webhook**: at the first refresh after your week turns, the weekly recap travels to your webhooks — a one-line Slack message or a full JSON body, next to your quota alerts. Same Webhooks settings, a new "Weekly recap" tick. ([#620](https://github.com/tddworks/ClaudeBar/pull/620)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/alerting/recap-alerts/README.md)
- **Windows reads a CLI's screen**: Claude's and Kimi's CLI sources and Codex's tty fallback run in a pseudo console there, typed into and rendered as on the Mac. ([#625](https://github.com/tddworks/ClaudeBar/pull/625)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#terminal-a-clis-screen)
- **Usage by project**: the year's card splits usage by folder — *marron 41%, api 33%* — from each line's working directory. ([#616](https://github.com/tddworks/ClaudeBar/pull/616)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/quota-by-project/README.md)
- **A local API and MCP server for agents**: Settings → Local API serves your quotas read-only on 127.0.0.1:19848, so an agent can ask before a big task: will I run out, which login should I use? `claude mcp add --transport http claudebar http://127.0.0.1:19848/mcp` ([#618](https://github.com/tddworks/ClaudeBar/pull/618)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/alerting/local-api/README.md)
- **The recap covers months and exports as an HTML report**: pick *This month* or *Last month*, and the card's share button saves the recap on screen — total, change, a bar per day, the models — as one file, light or dark in any browser. ([#624](https://github.com/tddworks/ClaudeBar/pull/624)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/recap/README.md)

---

## [0.5.19] - 2026-10-22

### Changed
- **Choose the popover's usage sections**: Settings → General now has a switch per section — Today, Last 30 days, Last year, Model mix, Weekly recap. Last year and Model mix start off, so the popover stays short. ([#609](https://github.com/tddworks/ClaudeBar/pull/609)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/settings.md)
- **The popover stops at a comfortable height**: a provider's page shows up to 560 points of cards, then scrolls, so turning on every usage section never makes it as tall as the screen; the action bar stays in view. ([#608](https://github.com/tddworks/ClaudeBar/pull/608)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/insights/README.md)
- **Pace waits for the window to get going**: in a window's first 3% (nine minutes of a 5-hour session) a quota reads no pace instead of guessing *Running hot* from a minute of use. ([#596](https://github.com/tddworks/ClaudeBar/pull/596)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/monitoring/forecast/README.md)
- **The daily chart's chip decides all it shows** — the 30-day total, the hovered day and each model; a login that prices nothing (OpenCode Go) drops Cost for tokens. ([#566](https://github.com/tddworks/ClaudeBar/issues/566)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md)

### Fixed
- **An extension's API key field shows in Settings**: a `"type": "secret"` config field was left out of the form, so its key could never be saved and the script failed. ([#602](https://github.com/tddworks/ClaudeBar/issues/602))
- **OpenCode daily usage showed no output and a 30-day total of 0**: reasoning tokens now count as output, and the Tokens chip totals tokens rather than the (zero) cost. ([#566](https://github.com/tddworks/ClaudeBar/issues/566))
- **Claude's token refresh no longer narrows your login**: a renewed token asks for the scopes your login already has, not a fixed three, so it keeps every capability the old one had (e.g. `user:mcp_servers`). ([#593](https://github.com/tddworks/ClaudeBar/issues/593)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/claude/design.md)
- **Antigravity's quota shows while `agy` is open in a terminal**: ClaudeBar asks the running app, instead of failing with "Authentication required" when the `agy` session had started first. ([#594](https://github.com/tddworks/ClaudeBar/pull/594))

### Added
- **Quota cards forecast the run-out**: a line under *Resets in…* says whether the window lasts until it refills at the pace it has been spent — *Runs out in 38m — 34m before it resets*, or *Lasts until it resets*. ([#596](https://github.com/tddworks/ClaudeBar/pull/596)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/monitoring/forecast/README.md)
- **Linux builds**: ClaudeBar's modules build and pass their tests on Linux, so a client there can reuse them. ([#600](https://github.com/tddworks/ClaudeBar/pull/600)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#10--one-package-three-platforms)
- **The popover shows the shape of a login's year**: below the 30-day chart, *Usage — last year* shades a cell a day by how full it was, and *Model Mix — last year* shows which models you lean on, largest first. ([#598](https://github.com/tddworks/ClaudeBar/pull/598)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/insights/README.md)
- **A weekly recap on the All page**: the week across every provider — total, split by provider, top model, biggest day, cache saved — against the week before, in dollars or in tokens when a provider prices nothing. ([#597](https://github.com/tddworks/ClaudeBar/pull/597)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/recap/README.md)
- **Webhooks: send your quota alerts to Slack or a URL you own**: the same alerts this Mac shows (a quota below your percent, and if you choose, a status that got worse) are POSTed as a Slack message or a JSON body. Settings → Sync & Alerts → Webhooks. ([#599](https://github.com/tddworks/ClaudeBar/pull/599)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/alerting/webhooks/README.md)

---

## [0.5.18] - 2026-10-21

### Fixed
- **Antigravity's Claude pool says which window it is**: its quotas read "Claude 5h" and "Claude 7d" instead of "Claude" and "Claude Weekly", so two of them side by side can be told apart. ([#589](https://github.com/tddworks/ClaudeBar/issues/589))

### Added
- **The Notify! tile's quota windows can stay where they are**: Settings → Notify! → Tile Order → Fixed positions keeps each provider's windows together and in the same place, instead of reordering the row as the percentages change. The lowest quota still colours the tile. ([#589](https://github.com/tddworks/ClaudeBar/issues/589)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/alerting/notify/README.md)
- **Antigravity, Gemini 4 Argon**: shows the separate weekly quota pool for Gemini 4 Argon (`ARGON WEEKLY`) when reported by Antigravity. ([#591](https://github.com/tddworks/ClaudeBar/pull/591)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/antigravity/README.md)

---

## [0.5.17] - 2026-10-19

### Changed
- **Each added account shows only its own sign-in**: a second account never reads this Mac's keys, logs or database, and an added Codex account now falls back to its own terminal too. ([#577](https://github.com/tddworks/ClaudeBar/issues/577)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/providers/multi-account/design.md#what-an-accounts-sign-in-reaches)
- **One script engine and SQLite everywhere**: provider scripts run in a bundled QuickJS instead of JavaScriptCore, and app databases through a bundled SQLite, so Windows runs them too. Mac quotas are unchanged. ([#571](https://github.com/tddworks/ClaudeBar/pull/571), [#570](https://github.com/tddworks/ClaudeBar/issues/570)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#10-one-package-three-platforms)
- **Commands and scripts on Windows**: providers that run a command, a script or a JSON-RPC CLI now run on Windows, on the Mac's pipe runner. An extension's script must be a `.cmd`, `.bat` or `.exe` there. ([#580](https://github.com/tddworks/ClaudeBar/pull/580), [#579](https://github.com/tddworks/ClaudeBar/issues/579)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#10-one-package-three-platforms)

### Fixed
- **A provider's API key can no longer be sent anywhere but its own site**: a redirect to another address is not followed, and a key can no longer reach the log file through a failed request either — registered keys are scrubbed from every log line. ([#585](https://github.com/tddworks/ClaudeBar/pull/585))
- **An added Mistral account showed this Mac's Vibe sessions as its own**: it now shows only its own web usage. ([#578](https://github.com/tddworks/ClaudeBar/issues/578), [#577](https://github.com/tddworks/ClaudeBar/issues/577))
- **Claude's default account honours `CLAUDE_CONFIG_DIR` for its credentials file**, as it already did for its account file. ([#577](https://github.com/tddworks/ClaudeBar/issues/577))
- **OpenCode Go on OpenCode 2**: without an API key, the estimate and daily cards read opencode's database directly, so OpenCode 1 and 2 both work and spend from before an upgrade still counts. ([#566](https://github.com/tddworks/ClaudeBar/issues/566), [#572](https://github.com/tddworks/ClaudeBar/pull/572))
- **Leaderboard provider filter**: a long provider name no longer wraps inside its chip ("OpenCo / de Go"); chips stay on one line and the row scrolls, so every filter stays reachable. ([#576](https://github.com/tddworks/ClaudeBar/pull/576))

### Added
- **Bars on the All page**: Settings → General → All Page Style prints each provider as a row with a bar per quota, ordered by the windows a provider states — most state none and read tightest first. Rings stay the default. ([#575](https://github.com/tddworks/ClaudeBar/issues/575)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/monitoring/all-providers/README.md)

---

## [0.5.16] - 2026-10-16

### Changed
- **One empty account no longer turns its provider DEPLETED**: a provider's accounts are interchangeable, so its header, its All card and Settings read its healthiest account. Each account still shows its own status and reset. ([#568](https://github.com/tddworks/ClaudeBar/pull/568), [#564](https://github.com/tddworks/ClaudeBar/pull/564)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/providers/multi-account/README.md)

### Fixed
- **Windows Leaderboard days**: a day of usage is counted in your own time zone, as Windows has it, instead of GMT, so in Korea a day no longer ends at 09:00. The Mac app is unchanged. ([#567](https://github.com/tddworks/ClaudeBar/pull/567), [#565](https://github.com/tddworks/ClaudeBar/issues/565)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#10-one-package-three-platforms)
- **Oh My Pi, Antigravity**: each card says which models it counts, Gemini or Claude & GPT, instead of "Antigravity Weekly (2)", and the pool Claude and GPT share shows once, not twice. A menu-bar pick of an Antigravity quota needs choosing again. ([#562](https://github.com/tddworks/ClaudeBar/pull/562)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/omp/design.md)
- **Stuck on Syncing... again**: stopping a CLI at its deadline no longer waits forever when the CLI is still running after being killed. ClaudeBar gives it 2 seconds, then logs a warning naming it and its process id, and moves on to the fallback. ([#561](https://github.com/tddworks/ClaudeBar/pull/561), [#550](https://github.com/tddworks/ClaudeBar/issues/550)) -> [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/codex/design.md)
- **OpenCode daily usage**: the 30 days a query kept for itself now come from the range you asked for, so an older day is counted on its own day instead of read as empty and kept that way. ([#559](https://github.com/tddworks/ClaudeBar/pull/559)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/opencode-go/README.md)

### Added
- **Pause an account from the popover**: right-click it and choose **Pause**. It stops refreshing, leaves the menu bar, and can no longer raise an alert, but stays on the provider's page under **PAUSED** with its last numbers and a **Resume**. ([#560](https://github.com/tddworks/ClaudeBar/pull/560)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/providers/multi-account/README.md)
- **OpenCode on the Leaderboard**: tick OpenCode when you join and your daily token totals — every provider opencode drove, Zen included — are ranked, read from opencode's own database through one read-only query. Its tokens and cost also show in the daily usage cards. ([#559](https://github.com/tddworks/ClaudeBar/pull/559)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md)
- **Windows file paths**: shared provider definitions find app-data files on Windows as well as Mac, including redirected `APPDATA` and the newest IDE quota file. Windows execution and quota display remain phase 5. ([#556](https://github.com/tddworks/ClaudeBar/pull/556), [#555](https://github.com/tddworks/ClaudeBar/issues/555)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/ENGINE_DESIGN.md)

---

## [0.5.15] - 2026-10-13

### Fixed
- **Stuck on Syncing…**: a login shell that never finished, asked where a CLI is before a refresh starts it, no longer holds that refresh and every later one on *Syncing…*. It has 10 seconds, then ClaudeBar looks in the usual folders and logs a warning naming the shell. ([#554](https://github.com/tddworks/ClaudeBar/pull/554), [#550](https://github.com/tddworks/ClaudeBar/issues/550))
- **Oh My Pi, Qwen Cloud**: a Qwen Cloud Token Plan signed into omp shows as Qwen Cloud, not Alibaba Token Plan, and points at omp's console cookie, the step its quota needs, instead of just "No usage reported"; Grok no longer shows as "Xai Oauth". ([#553](https://github.com/tddworks/ClaudeBar/pull/553)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/omp/README.md)
- **Leaderboard joining**: when the leaderboard key can't be stored, joining now stops and says so, instead of joining anyway and dropping out at the next launch with the username taken. ([#548](https://github.com/tddworks/ClaudeBar/pull/548))

### Added
- **Leaderboard, several Macs**: Settings → Leaderboard → Devices lists each Mac on your name, adds one by the code it shows (**Already a member? Add this Mac**) and removes one; a Mac with a copied key asks what it is. ([#552](https://github.com/tddworks/ClaudeBar/pull/552)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md)
- **Leaderboard, a copied key**: a Mac whose leaderboard key came from another Mac (Migration Assistant, a restore) now notices and uploads nothing under it, so the two stop overwriting each other's days; the popover says why. The answer comes with the next Settings. ([#549](https://github.com/tddworks/ClaudeBar/pull/549)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md)

---

## [0.5.14] - 2026-10-11

### Fixed
- **Leaderboard export**: *Export my data* in Settings → Leaderboard saves everything the server holds about you, every day you ever uploaded and which Mac sent it, as the server sent it. Before, it saved only the last 31 days, without which Mac sent each one. ([#544](https://github.com/tddworks/ClaudeBar/pull/544)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md)

### Added
- **Cloudflare AI**: a new provider, off by default. With a read-only API token it shows today's Workers AI neurons against the free 10k, the month's Workers AI and AI Gateway tokens, the Workers Paid overage estimate and your last invoice. ([#545](https://github.com/tddworks/ClaudeBar/pull/545)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/cloudflare-ai/README.md)

---

## [0.5.13] - 2026-10-11

### Removed
- **Overview Mode**: the switch in Settings → General is gone; the new **All** pill does its job in one tap. If you had it on, the popover opens on All. ([#539](https://github.com/tddworks/ClaudeBar/pull/539)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/monitoring/all-providers/README.md)

### Added
- **All providers**: an **All** pill, first in the popover, shows every provider on one page, a card each with the quota that runs out first. Click a card to open that provider; ⌘0 comes back. Settings → General → Open On makes it the first page you see. ([#539](https://github.com/tddworks/ClaudeBar/pull/539)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/monitoring/all-providers/README.md)

---

## [0.5.12] - 2026-10-10

### Changed
- **Claude Code card**: finished sessions no longer take a row each. The card shows a count (*1 needs you · 2 working · 5 done*) and rows only for sessions still going; ▾ shows the Done ones, one row per repo. *Needs you* is now red and *Done* grey, in the menu bar and notch too. ([#534](https://github.com/tddworks/ClaudeBar/pull/534)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/activity/session-hooks/README.md)

### Fixed
- **Antigravity with the app closed**: when the saved sign-in has expired, ClaudeBar runs `agy` once to renew it and shows your quota, instead of *Session expired* whenever Antigravity hadn't run for an hour. ([#541](https://github.com/tddworks/ClaudeBar/issues/541))
- **The 30-day chart**: the *Daily usage — last 30 days* card draws as soon as the popover opens, the way the cards above it do — before, it stayed invisible for a second and never appeared at all in a screenshot. ([#536](https://github.com/tddworks/ClaudeBar/pull/536))

### Added
- **Session titles**: each Claude Code session shows its title under the repo, in the popover card, the notch and notifications: the name you gave it with `/rename`, else Claude Code's own. Two terminals in one repo are told apart at a glance. ([#538](https://github.com/tddworks/ClaudeBar/pull/538)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/activity/session-hooks/README.md)
- **Your own popover title**: name the popover header your own way, such as your team's name, in place of *ClaudeBar* (Settings → Appearance → Popover Title). Leave it blank to go back. ([#532](https://github.com/tddworks/ClaudeBar/pull/532)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/app/popover-title/README.md)

---

## [0.5.11] - 2026-10-09

### Fixed
- **Codex with its login in the Keychain**: when the Codex CLI keeps its login in the macOS Keychain instead of `~/.codex/auth.json`, RPC mode now reads your usage instead of asking you to log in. ([#525](https://github.com/tddworks/ClaudeBar/issues/525))
- **Leaderboard tab on refresh**: opening the popover, Refresh or a new upload keeps your rank and the board on screen until the new ones arrive, instead of going back to *Loading…*; if updating fails, the last board stays with a note. ([#524](https://github.com/tddworks/ClaudeBar/pull/524))

### Added
- **Daily usage by model**: the 30-day chart splits by model — choose what is counted (cost, tokens, cache) and split the bars by the models the log names; hover a day to see each model's part, the unnamed line included. ([#511](https://github.com/tddworks/ClaudeBar/pull/511)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md)

---

## [0.5.10] - 2026-10-08

### Changed
- **Leaderboard uploads**: a day the server refuses on its own, such as one over the daily cap, no longer holds back the rest: the other days go through, and that day is sent again with each upload until it's taken or 30 days old. ([#522](https://github.com/tddworks/ClaudeBar/pull/522)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md#gotchas)
- **"Rate limited" message**: the wait until the retry is rounded to the nearest minute, hour or day, so 29 min 59 s reads "Retrying in 30 minutes", not "in 29 minutes". ([#523](https://github.com/tddworks/ClaudeBar/pull/523)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/architecture/MODULAR_DESIGN.md#10--one-package-three-platforms)

### Fixed
- **Codex stuck on *Syncing…***: when `codex app-server` stops answering, ClaudeBar gives up after 15 seconds, tries the terminal instead and keeps refreshing, so usage no longer freezes until you relaunch. ([#517](https://github.com/tddworks/ClaudeBar/issues/517))
- **Leaderboard tab while loading**: it says *Loading…* until your rank and the board come back, instead of showing 0 tokens and an empty board. ([#521](https://github.com/tddworks/ClaudeBar/pull/521))
- **Daily usage cards**: cost, tokens and working time show one number on one line again, and Oh My Pi's get their own *TODAY'S USAGE* title instead of reading as the last account's. ([#514](https://github.com/tddworks/ClaudeBar/pull/514))

### Added
- **Mistral Vibe plan usage**: paste your chat.mistral.ai cookie and Mistral shows how much of the plan is left and when it resets, beside today's Vibe spend. ([#496](https://github.com/tddworks/ClaudeBar/issues/496)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/mistral/README.md)

---

## [0.5.9] - 2026-10-07

### Fixed
- **"Support for apps for Intel processors" warning**: ClaudeBar now runs a tool's native Apple-silicon copy when one exists and asks the system shell, not an Intel-only one, for PATHs — so macOS stops naming ClaudeBar for a tool it ran. ([#251](https://github.com/tddworks/ClaudeBar/issues/251))

### Added
- **Turn the Leaderboard off**: hide its tab and stop uploads from Settings → Leaderboard, from the join form, or once joined from the tab's **Turn off ▾**, which also takes you off the globe or lets you leave. A joined member's name and days stay. ([#510](https://github.com/tddworks/ClaudeBar/pull/510)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md#turning-it-off)
- Settings → Appearance → Popover Text Size scales the popover's text up to 1.4× and widens the window to fit. ([#364](https://github.com/tddworks/ClaudeBar/issues/364)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/settings.md)

---

## [0.5.8] - 2026-10-06

### Changed
- **Leaderboard web board**: the board scrolls inside its card so the globe is close by, the globe shows the tokens its countries total, and country names in its list are no longer cut in half. ([#503](https://github.com/tddworks/ClaudeBar/pull/503)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md)

### Fixed
- The popover opens scrolled to the top every time, instead of where you left it last time.
- Every running Claude Code session is tracked, including ones started before ClaudeBar; before, only the newest one changed the status. The popover card lists each with its state, most pressing first; the menu bar follows the one that most needs you.
- The session card names states the way the notch does — Working, Agents working, Needs you, Done — instead of Active, Needs You and Stopped.
- A Claude Code session that has just opened, or been resumed, shows Done until you send it a prompt instead of Working; and the durations in the session card now tick while the popover is open.
- A session no longer flips back to Working when Claude Code reports a subagent stopping a moment after the turn ended; it stays Done until your next prompt.
- A session whose turn ended in an error (the connection dropped while the Mac slept, say) now shows Done instead of staying on Working: ClaudeBar listens to Claude Code's `StopFailure` hook.
- A Claude Code session that was killed without ending cleanly (a crash, a closed terminal) is dropped within 30 seconds instead of staying until ClaudeBar restarts.

### Added
- **Share your rank**: Share on the Leaderboard's *Your rank* makes an image of your place, square or wide, with your name shown or masked, to copy, save or share. Drawn on your Mac; nothing is uploaded. ([#504](https://github.com/tddworks/ClaudeBar/pull/504)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md#share-your-rank)
- **Oh My Pi daily usage**: today's cost and tokens, the 30-day chart and Leaderboard sharing for Oh My Pi, read from omp's own session logs — subagents and the model calls it makes outside the chat included, a forked session's copies counted once. ([#502](https://github.com/tddworks/ClaudeBar/pull/502)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/omp/README.md#daily-usage)
- **Platformer's runner**: a small pixel runner walks the brick floor. It strolls when your quota is healthy, runs when it's low, falls into a pit when it's empty, and jumps for a coin after each refresh. Turn it off in Settings → Appearance → Runner. ([#505](https://github.com/tddworks/ClaudeBar/pull/505)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/app/themes/README.md)

---

## [0.5.7] - 2026-10-06

### Changed
- **Leaderboard** is the first tab in the popover's row, so it's always in reach; the popover still opens on your first provider. ([#501](https://github.com/tddworks/ClaudeBar/pull/501)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md)

### Fixed
- Pop theme: a dollar balance or spend now prints in the same outlined style as a percentage, with its caption beside it, so a card's big numbers no longer look like two different fonts ([#499](https://github.com/tddworks/ClaudeBar/issues/499))

### Added
- **Platformer theme**: a Super Mario–style 8-bit level with a score line, a ? block to refresh, blocks for bars and Pixel or Classic text. ([#501](https://github.com/tddworks/ClaudeBar/pull/501)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/app/themes/README.md)

---

## [0.5.6] - 2026-10-05

### Changed
- **Leaderboard globe**: the globe on the web board opens facing where members are, marks each country with a labelled glowing dot, and shows a country's details on a tap as well as a hover, so phones get them too. ([#493](https://github.com/tddworks/ClaudeBar/pull/493)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md)
- **License**: ClaudeBar is now licensed under Apache 2.0 instead of MIT. It stays free and open source, and the license now also grants patent rights. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/LICENSE)
- **Claude**: each refresh in CLI mode runs Claude Code once, not twice, under one ClaudeBar session that keeps its id across restarts — about 2 seconds faster, and your session hooks fire once per refresh. ([#491](https://github.com/tddworks/ClaudeBar/pull/491)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/claude/design.md)

### Fixed
- **Claude**: in CLI mode, your limits are read from Claude Code again instead of switching to the API after the first refresh. ClaudeBar misread Claude Code 2.1.289's usage screen and its "no conversation found" answer. ([#490](https://github.com/tddworks/ClaudeBar/pull/490))
- **Claude**: your email stays on the account card after a refresh answered by the API. It used to show at first and vanish when the API stood in for the CLI, leaving only "Updated · via API". ([#489](https://github.com/tddworks/ClaudeBar/pull/489))

### Added
- **Grok** shows your plan (SuperGrok, SuperGrok Heavy, …) and your prepaid balance, and a reset time when xAI names only the billing period. ([#485](https://github.com/tddworks/ClaudeBar/pull/485)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/providers/grok/README.md)
- **Six new providers**, off until you turn them on: Cline and Warp limits and credits, Devin's quota from your browser sign-in, Windsurf and JetBrains AI from their apps on your Mac, and OpenAI API spend over 30 days. ([#485](https://github.com/tddworks/ClaudeBar/pull/485)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/README.md)

---

## [0.5.5] - 2026-10-05

### Changed
- **Leaderboard globe**: your country shows on the globe from the first member there who shares it, so the globe is no longer empty while members are spread out. Members and tokens for a country still show only once three members there share it, so no number is one person's own. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/leaderboard/README.md) ([#480](https://github.com/tddworks/ClaudeBar/pull/480))

### Fixed
- **Updating** works while a debug or test copy of ClaudeBar is running: debug builds now have their own bundle ID. Update failures are logged again, without counting "no update found" as one. ([#450](https://github.com/tddworks/ClaudeBar/issues/450))
- **Leaderboard**: your row no longer shows twice. The copy under the board appears only while your place is scrolled out of sight. ([#477](https://github.com/tddworks/ClaudeBar/pull/477))
- **Codex** works with only the Codex desktop app installed: ClaudeBar runs the `codex` inside it, and a `codex` on your PATH still comes first. ([#476](https://github.com/tddworks/ClaudeBar/pull/476))
- **Gemini, Kiro, Grok and Kimi**: an added account can't reuse your usual login's folder, and a folder typed with `~` now reaches the CLI. ([#476](https://github.com/tddworks/ClaudeBar/pull/476))
- **Bedrock** reads a named AWS profile with static keys, a role or a credential process, not only SSO; **Alibaba**'s monthly window and **Claude**'s cost panel read correctly. ([#476](https://github.com/tddworks/ClaudeBar/pull/476))
- **Settings → Updates** now says which version is ready ("Version 0.5.4 is ready to install") and its button reads Install Update; the sidebar footer names the new version too, instead of only "update available". ([#473](https://github.com/tddworks/ClaudeBar/pull/473))

### Added
- **Quota alerts**: pick your own percentages in Settings → Sync & Alerts, and get a notification when a login's quota falls below one, once per crossing, by the account's name. ([#479](https://github.com/tddworks/ClaudeBar/pull/479)) → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/alerting/quota-alerts/README.md)

---

## [0.5.4] - 2026-10-04

### Removed
- **Breaking:** extensions' `dailyUsage`, `metricsRow` and `statusBanner` sections are no longer read; their quotas, cost and health check still show. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/providers/extensions/README.md) ([#471](https://github.com/tddworks/ClaudeBar/pull/471))

### Changed
- **Settings → Providers, one row per provider:** with two Claude accounts, Claude is one row showing each account's usage, its page is titled Claude, and its switch turns the whole provider on or off. Each account keeps its own Pause, and your current setup carries over. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/providers/multi-account/README.md) ([#471](https://github.com/tddworks/ClaudeBar/pull/471))
- A provider whose CLI isn't installed, or that you never signed in to, now reads Not set up instead of Unavailable, and shows any daily usage it can still read. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md) ([#198](https://github.com/tddworks/ClaudeBar/issues/198))
- Extensions now show like any provider: their settings sit on the provider's page in Settings and their secret fields move to the Keychain. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/providers/extensions/README.md) ([#471](https://github.com/tddworks/ClaudeBar/pull/471))

### Fixed
- **Leaderboard:** your upload stays hourly after your Mac sleeps, instead of falling hours behind, and Refresh now uploads it too. ([#468](https://github.com/tddworks/ClaudeBar/pull/468))
- In overview mode, and with several accounts, a provider with no usage no longer reads Healthy: it says Unavailable, Not set up or Syncing, like the header does. ([#259](https://github.com/tddworks/ClaudeBar/issues/259))

### Added
- **In use:** with more than one Claude or Codex login, choose which one your next `claude` / `codex` starts with, from the popover, Settings or `claudebar://use`. ClaudeBar suggests a switch when the login in use runs low, or switches for you if you turn that on. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/in-use/README.md) ([#465](https://github.com/tddworks/ClaudeBar/pull/465))
- Claude Desktop's tokens today now show as their own card under Claude, even without Claude Code. Without it, Claude says what your limits need, with a button to set that up, instead of an error. Thanks @jsvisa. → [docs](https://github.com/tddworks/ClaudeBar/blob/main/docs/features/usage-history/daily-usage/README.md) ([#198](https://github.com/tddworks/ClaudeBar/issues/198))

---

## [0.5.3] - 2026-10-04

### Added
- Leaderboard profile links: add your X, Instagram or GitHub handle when you join or in Settings → Leaderboard, and it shows as an icon after your name on the board that opens your profile. Handles aren't verified, and the board says so. ([#462](https://github.com/tddworks/ClaudeBar/pull/462))
- Leaderboard globe: opt in to put your country on the web board's globe of where ClaudeBar is used. Only your country is kept, never your city or IP; it shows once three members there opt in. An eye hides it in the popover, and Turn off removes it. ([#460](https://github.com/tddworks/ClaudeBar/pull/460))
- New OpenRouter provider: shows your OpenRouter credit balance (total credits minus usage, USD) in the menu bar. Paste an API key in Settings → Providers → OpenRouter, or point it at `OPENROUTER_API_KEY`. Off by default. ([#89](https://github.com/tddworks/ClaudeBar/issues/89))

### Fixed
- With Show Provider Logo on, the menu bar no longer shows the logo and a chart icon side by side at launch; the logo shows alone until the first reading arrives. ([#462](https://github.com/tddworks/ClaudeBar/pull/462))

---

## [0.5.2] - 2026-10-04

### Added
- Leaderboard: join with a username from the new Leaderboard tab, share daily token totals from Claude, Codex or Mistral, and see your rank today, this week or this month. Only token counts leave your Mac; leaving deletes them. ([#459](https://github.com/tddworks/ClaudeBar/pull/459))
- Codex daily usage: today's and the last 30 days' Codex tokens now show beside Claude's, read from Codex's session logs. ([#459](https://github.com/tddworks/ClaudeBar/pull/459))

### Fixed
- Codex in API mode no longer shows a made-up "$1000 of $1000" API cost when your ChatGPT account has no Codex credits; the card now appears only when you have credits. ([#444](https://github.com/tddworks/ClaudeBar/issues/444))

### Changed
- Breaking: the CLI theme's menu bar icon is now an outline terminal that fills in while Claude Code works, in your quota's status colour. It replaces the two terminals shown side by side; nothing to change on your side. Applies with the readout off. ([#445](https://github.com/tddworks/ClaudeBar/pull/445))
- The Pop theme's cards now match its design: outlined percentages with "left" beside them, striped bars on every card, the reset time in bold beside a pace sticker, a lavender extra-usage card with its budget, and a one-piece Cost / Tokens / Cache picker. ([#452](https://github.com/tddworks/ClaudeBar/pull/452))

---

## [0.5.0] - 2026-10-03

### Added
- Show Provider Logo (Settings → Menu Bar) starts the menu bar readout with the provider's logo even when it's the only one. Off by default. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Pop theme: cream dotted paper, thick ink outlines, hard shadows, candy-coloured status and chunky numbers, with each menu-bar quota as a candy chip. Pick it in Settings → Appearance. ([#435](https://github.com/tddworks/ClaudeBar/pull/435))
- Hide account emails: the eye beside the account in the popover, or Settings → Menu Bar → Hide Account Emails, masks emails as s•••@g•••.com in the popover and menu bar, and remembers it. ([#375](https://github.com/tddworks/ClaudeBar/issues/375))
- Each added Claude account now shows its own today's usage and 30-day chart, read from its own config folder's logs, instead of none. ([#358](https://github.com/tddworks/ClaudeBar/issues/358))
- A Daily usage — last 30 days chart below today's usage cards shows each day's cost, tokens or cache use, with the 30-day total; hover a bar for its day. Past days are kept, so only today's logs are read. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Settings → Appearance → Native menu bar icons gives every provider account a monochrome mark that follows light and dark menu bars, while keeping quota colors. Off by default. ([#380](https://github.com/tddworks/ClaudeBar/pull/380))

### Changed
- Menu bar: Show Names for Multiple Accounts now explains that names appear only when the same provider has multiple enabled accounts, and no longer promises account details on hover. ([#390](https://github.com/tddworks/ClaudeBar/pull/390))
- Claude's daily usage cost now prices cache writes kept for an hour at the 1-hour rate instead of the 5-minute one. Claude Code writes most of its cache that way, so estimates were about 10% low. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Claude's daily usage cost uses current list prices for the newest models (Opus 5.5, Sonnet 5.5, Fable 5.1, Opus 4.5–4.7, Sonnet 4.5), and Claude's prices now live in a data file. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Mistral's today and yesterday totals now come from the same Usage History as Claude's; nothing changes on screen. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Oh My Pi shows a capped dollar limit as money left of its cap, and its cards use their full labels in the menu bar. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- AWS Bedrock shows today's spend as one cost card with a line per model, judged by your daily budget instead of a "Daily Budget" quota. Profile changes apply without a restart, and AWS errors show instead of hiding Bedrock. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Antigravity's 5-hour quotas show a 5-hour window, where some showed a week. With the app closed, a stale sign-in now says so instead of "not running". ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Gemini supports separate accounts, each signed in under its own `GEMINI_CLI_HOME` folder, and no longer shows a guessed 7-day window on its quotas. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Alibaba supports separate accounts, each with its own API key or console cookie and region. A pasted cookie is tried before the browser's, and the monthly window is the real billing month. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Copilot supports separate accounts, each with its own token, and works with just the GitHub CLI signed in (`gh auth login`). An unlimited plan shows its plan instead of a made-up 100% card, and an organization seat's entered usage is used only while GitHub reports none. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Kimi supports separate accounts: a session token and region on the API, or a separate signed-in folder on the CLI. A signed-out CLI now asks you to sign in, and a plan with no stated period or limit no longer shows a made-up weekly 100%. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Z.ai supports separate accounts, each with its own key and platform, and a saved key can go to Zhipu as well as Z.ai. Claude Code no longer needs to be installed, and a key in Claude Code's settings is only used when it points at Z.ai. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- OpenCode Go supports separate accounts, each with its own API key. Without a key, its local estimate shows dollars left of each cap and waits out rate limits. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Grok supports separate accounts, each signed in under its own folder, and no longer shows a made-up 100% or weekly card when xAI reports no usage or no period. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Cursor supports separate accounts, each with its own access token. An unlimited plan shows its plan rather than a 100% card. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Kiro supports separate accounts, each signed in under its own home folder. Bonus credits show as their own card with no made-up weekly window, and the monthly window is the real month. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Amp supports separate accounts, each with its own access token, and shows the Free allowance as dollars of its ceiling. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Command Code supports separate accounts, each with its own API key, and waits out Command Code's rate limits instead of retrying at once. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Vercel Gateway supports separate accounts, each with its own API key. Your saved key and environment variable name carry over. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- A provider's Settings form now says when a key is already saved in your Keychain, and Clear removes a saved key or puts a setting back to its default. ([#402](https://github.com/tddworks/ClaudeBar/pull/402))
- MiniMax supports separate accounts, each with its own API key and region. Your saved region, key and environment variable name carry over; the key moves to your Keychain. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Settings → Providers shows the same Data source, Settings and Accounts sections for every provider built from a definition. A CLI provider you add runs your command directly and reports when it fails. ([#399](https://github.com/tddworks/ClaudeBar/pull/399))
- DeepSeek supports separate accounts with their own API keys, names and menu-bar pins, preserves existing sign-ins, and shows balances in their billing currency. ([#331](https://github.com/tddworks/ClaudeBar/issues/331))
- Claude's daily cost and token cards load much faster when you open the popover: ClaudeBar reads only the session log lines written since the last open, instead of re-reading every log from today and yesterday. ([#378](https://github.com/tddworks/ClaudeBar/pull/378))

## Older releases

[0.4](docs/changelog/0.4.md) · [0.3](docs/changelog/0.3.md) · [0.2](docs/changelog/0.2.md) · [0.1](docs/changelog/0.1.md)

[Unreleased]: https://github.com/tddworks/ClaudeBar/compare/v0.5.44...HEAD
[0.5.44]: https://github.com/tddworks/ClaudeBar/compare/v0.5.43...v0.5.44
[0.5.43]: https://github.com/tddworks/ClaudeBar/compare/v0.5.42...v0.5.43
[0.5.42]: https://github.com/tddworks/ClaudeBar/compare/v0.5.41...v0.5.42
[0.5.41]: https://github.com/tddworks/ClaudeBar/compare/v0.5.40...v0.5.41
[0.5.40]: https://github.com/tddworks/ClaudeBar/compare/v0.5.39...v0.5.40
[0.5.39]: https://github.com/tddworks/ClaudeBar/compare/v0.5.38...v0.5.39
[0.5.38]: https://github.com/tddworks/ClaudeBar/compare/v0.5.37...v0.5.38
[0.5.37]: https://github.com/tddworks/ClaudeBar/compare/v0.5.36...v0.5.37
[0.5.36]: https://github.com/tddworks/ClaudeBar/compare/v0.5.35...v0.5.36
[0.5.35]: https://github.com/tddworks/ClaudeBar/compare/v0.5.34...v0.5.35
[0.5.34]: https://github.com/tddworks/ClaudeBar/compare/v0.5.33...v0.5.34
[0.5.33]: https://github.com/tddworks/ClaudeBar/compare/v0.5.32...v0.5.33
[0.5.32]: https://github.com/tddworks/ClaudeBar/compare/v0.5.31...v0.5.32
[0.5.31]: https://github.com/tddworks/ClaudeBar/compare/v0.5.30...v0.5.31
[0.5.30]: https://github.com/tddworks/ClaudeBar/compare/v0.5.29...v0.5.30
[0.5.29]: https://github.com/tddworks/ClaudeBar/compare/v0.5.28...v0.5.29
[0.5.28]: https://github.com/tddworks/ClaudeBar/compare/v0.5.27...v0.5.28
[0.5.27]: https://github.com/tddworks/ClaudeBar/compare/v0.5.26...v0.5.27
[0.5.26]: https://github.com/tddworks/ClaudeBar/compare/v0.5.25...v0.5.26
[0.5.25]: https://github.com/tddworks/ClaudeBar/compare/v0.5.24...v0.5.25
[0.5.24]: https://github.com/tddworks/ClaudeBar/compare/v0.5.23...v0.5.24
[0.5.23]: https://github.com/tddworks/ClaudeBar/compare/v0.5.22...v0.5.23
[0.5.22]: https://github.com/tddworks/ClaudeBar/compare/v0.5.21...v0.5.22
[0.5.21]: https://github.com/tddworks/ClaudeBar/compare/v0.5.20...v0.5.21
[0.5.20]: https://github.com/tddworks/ClaudeBar/compare/v0.5.19...v0.5.20
[0.5.19]: https://github.com/tddworks/ClaudeBar/compare/v0.5.18...v0.5.19
[0.5.18]: https://github.com/tddworks/ClaudeBar/compare/v0.5.17...v0.5.18
[0.5.17]: https://github.com/tddworks/ClaudeBar/compare/v0.5.16...v0.5.17
[0.5.16]: https://github.com/tddworks/ClaudeBar/compare/v0.5.15...v0.5.16
[0.5.15]: https://github.com/tddworks/ClaudeBar/compare/v0.5.14...v0.5.15
[0.5.14]: https://github.com/tddworks/ClaudeBar/compare/v0.5.13...v0.5.14
[0.5.13]: https://github.com/tddworks/ClaudeBar/compare/v0.5.12...v0.5.13
[0.5.12]: https://github.com/tddworks/ClaudeBar/compare/v0.5.11...v0.5.12
[0.5.11]: https://github.com/tddworks/ClaudeBar/compare/v0.5.10...v0.5.11
[0.5.10]: https://github.com/tddworks/ClaudeBar/compare/v0.5.9...v0.5.10
[0.5.9]: https://github.com/tddworks/ClaudeBar/compare/v0.5.8...v0.5.9
[0.5.8]: https://github.com/tddworks/ClaudeBar/compare/v0.5.7...v0.5.8
[0.5.7]: https://github.com/tddworks/ClaudeBar/compare/v0.5.6...v0.5.7
[0.5.6]: https://github.com/tddworks/ClaudeBar/compare/v0.5.5...v0.5.6
[0.5.5]: https://github.com/tddworks/ClaudeBar/compare/v0.5.4...v0.5.5
[0.5.4]: https://github.com/tddworks/ClaudeBar/compare/v0.5.3...v0.5.4
[0.5.3]: https://github.com/tddworks/ClaudeBar/compare/v0.5.2...v0.5.3
[0.5.2]: https://github.com/tddworks/ClaudeBar/compare/v0.5.0...v0.5.2
[0.5.0]: https://github.com/tddworks/ClaudeBar/compare/v0.4.95...v0.5.0
