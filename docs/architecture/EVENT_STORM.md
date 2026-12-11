---
description: The event storm of ClaudeBar — what becomes true, in the words the screen prints, clustered into twelve candidate contexts, with the hot spots left open; the evidence between the journeys and the model. Read when checking whether the contexts and modules are the ones the product has.
---

# ClaudeBar — the event storm

> **Status:** DRAFT, stormed 2026-11-11, levels 1 and 2, waiting for the
> person to confirm the words. **Sources:** [USER_JOURNEYS.md](USER_JOURNEYS.md),
> every feature's `README.md` under `docs/features/`, and
> [troubleshooting.md](../troubleshooting.md). **Not walked:** the running app,
> and the thirty provider pages beyond the errors troubleshooting quotes; every
> row is therefore *(docs)*. Nothing here comes from the code, a `design.md`,
> the modular design or the pieces. Two leaks to weigh the clusters against:
> the feature pages already sit in folders named for contexts, and the model's
> context table had been read earlier in the session that drafted this.
>
> Level 3 (who decided, and which crossings earn a type) is not run. Nothing
> here is a decision: the hot spots in §4 are the person's.

| Sticky | Is |
|---|---|
| **Command** | what was asked for, in the button's words |
| **Event** | what became true, past tense, in bold |
| ✋ **Refusal** | what was said no to, quoted |
| **Policy** | whenever X, then Y: nobody asked |
| ⚡ | a hot spot |

Actors: **the person** · **the clock** · **Claude Code's hook** · **an agent or
script** on this Mac. Outside systems: a vendor's CLI, API, local app or files ·
the Keychain · the shell · macOS notifications · Slack or a URL · Notify! · the
leaderboard's server.

## 1 · The storm, by context

### 1.1 · Providers — *what do I watch, and under which accounts?*

| Command | Read before it | Event | External |
|---|---|---|---|
| turn a provider on, in Settings → Providers | the list | **a provider was turned on** | |
| turn it off | | **a provider was turned off**, its tab gone with it | |
| *Add Provider…* → *Start from: API · CLI · File · Copy a provider* → *Save* | the *Response*, a live card | **a provider was added**; it reads *CUSTOM* | |
| *Import…* → *Add* | which host gets the key, which commands it runs, *Key needed* | **a provider was imported** | a file |
| *Export…* | *no keys — they stay in your Keychain* | **a provider was exported**, without its key | a file |
| reopen ClaudeBar with a folder in `~/.claudebar/extensions/` | | **an extension was loaded** | its script |
| *Add Account* → *Sign in with browser* · *Choose Signed-in Folder* · *API key* | *Found a login* · *Signed in as …* · *Fetched usage* | **an account was added** | the vendor's own sign-in · the Keychain |
| *Add anyway* | only *Fetched usage* failed | **an account was added, showing *Re-auth*** | |
| rename, under **⋯** | | **an account was renamed** | |
| drag to reorder | | **the accounts were reordered** | |
| *Pause* | | **an account was paused** | |
| *Resume* | *last seen* | **an account was resumed** | |
| *Remove* | | **an account was removed** | the Keychain · its folder |
| *Re-auth* | | **an account was signed in again** | the vendor's own sign-in |
| hide a quota, in Settings → Providers | | **a quota was hidden** | |

- ✋ *A login that's already listed, or that is your usual login, is refused.*
- ✋ *Your usual login can't be removed.*
- ✋ *Key needed*: an account without a key of its own never borrows another's.
- ✋ *If a different person signs in to that folder, ClaudeBar refuses to show their usage under the old account.*
- ✋ *Import says it can't read the file*; the message says what is wrong.
- ✋ *An invalid manifest is skipped silently*; the log says `Skipping extension <folder>`.

> **Policy:** whenever a provider file is imported, what it would do is shown before anything is saved or run.

> **Policy:** whenever a provider is exported, it carries no key.

> **Policy:** whenever an imported id is a built-in's, Import gives it a new one.

> **Policy:** whenever an account ClaudeBar signed in is removed, its folder is deleted; a folder the person chose stays.

> **Policy:** whenever a provider has one account it is called by its name; with several, each shows the name given, or its email.

> **Policy:** an added account shows only what its own sign-in reaches, never anything of this Mac.

### 1.2 · Data source — *how do we find out, and if we can't, which step failed?*

| Command | Read before it | Event | External |
|---|---|---|---|
| choose *DATA SOURCE: RPC · API · CLI* | | **the data source was chosen**, for every account of the provider | |
| *Test Connection* · *Save & Test Connection* | *URL*, *Key lookup order*, *Sent as* | **the connection was tested**: *200 OK*, the *Response* | the vendor's API |
| *Map fields*: click a number | the *Response* | **a field was mapped**: *Used · Remaining · Limit · Resets* | |
| a refresh asks | | **usage was fetched**: *via RPC* | a CLI · an API · a local app · a file · the Keychain · the browser |
| a refresh asks, and the first way fails | | **another data source answered**: *via Terminal* | |
| a refresh asks, and the token was refused | | **the login was renewed** | the vendor's CLI or token endpoint |

- ✋ *Couldn't read your key*
- ✋ *Couldn't connect*
- ✋ *Couldn't find the numbers*
- ✋ *NOT SET UP* — *CLI not found: \<name\>*
- ✋ *Authentication required. Please log in.*
- ✋ *Session expired. Run `codex` in terminal to log in again.*
- ✋ *Please trust this folder in Claude CLI*
- ✋ *CLI update required*
- ✋ *Subscription required for usage data*
- ✋ *No usage data available*
- ✋ *Failed to parse output: …*
- ✋ *Request timed out*
- ✋ *Rate limited. Retrying in …*

> **Policy:** whenever one data source fails or finds no key, the next is tried, and the popover says which answered.

> **Policy:** whenever a fetch fails, the last usage stays on screen, dimmed: *Last seen 3h ago*.

> **Policy:** whenever the vendor answers 429, it isn't called again until then.

> **Policy:** an added account's failure never falls back to the usual login's session.

> **Policy:** *Test Connection* stops before the mapping, so the response shows with nothing mapped yet.

> **Policy:** an expired key is not a red quota.

### 1.3 · Sync — *what is true right now, and when do we look again?*

| Command | Read before it | Event | External |
|---|---|---|---|
| open the popover · *Refresh* (⌘R) · `claudebar://refresh` | | **every enabled provider was refreshed** | |
| *Refresh quotas*, on the notch's panel | | **the selected provider was refreshed** | |
| the clock, at the *Refresh Interval* | | **the menu bar's providers and the selected one were refreshed** | |
| a refresh finished | | **usage was updated**: *Updated 2m ago* | |
| a refresh was refused | | **a refresh failed**: the badge reads *Unavailable* | |
| set the *Refresh Interval*: Off · 1 · 5 · 10 · 15 minutes | | **the interval was set** | |
| the clock, with *Refresh faster while a quota moves* on | the quotas against the last refresh | **the next wait was halved** | |
| the same, when nothing rose | | **the next wait was doubled** | |
| click a provider's pill | | **a provider was selected** | |

- ✋ *Refresh faster while a quota moves* needs a Refresh Interval other than Off.

> **Policy:** whenever the interval is Off, the numbers update only when the popover opens.

> **Policy:** whenever a quota rose by at least one point, the next wait is half the last, never less than a minute; when nothing rose it doubles, never more than the interval.

> **Policy:** a quota that resets and starts again is not movement.

> **Policy:** whenever the Mac is on battery the wait is doubled, and nothing refreshes while the display sleeps.

> **Policy:** a provider's own floor wins: Claude in API mode is never refreshed in the background more often than every 15 minutes.

> **Policy:** a paused account is never refreshed.

### 1.4 · Quota — *how much is left, when does it refill, and is that OK?*

| Command | Read before it | Event | External |
|---|---|---|---|
| a refresh brought new numbers | *% left*, *Resets in 1h 12m* | **a quota's status got worse**: healthy → warning → critical → depleted | |
| a refresh brought new numbers | | **a quota recovered** | |
| the window passed | | **a quota reset** | |
| turn on *Warn when a quota will run out before it resets* | *Running hot · On track · Room to spare* | **the warning was set to follow the pace** | |

The reads this context answers: *% left* · *remaining* · *Resets in 2h 5m* ·
*HEALTHY · WARNING · CRITICAL · DEPLETED* · *Running hot · On track · Room to
spare* · *Runs out in 38m — 34m before it resets* · *Lasts until it resets* ·
*340% left across 3 logins* · *Work is at 18% Session — causing Warning*.

> **Policy:** healthy is 50% or more left, warning 20% to under 50%, critical above 0% and under 20%, depleted 0%; the cutoffs are fixed.

> **Policy:** a provider's status is its worst window; with several accounts it reads its healthiest account.

> **Policy:** *Running hot* is more than 5 points more of the quota used than of the window gone; within 5 points it is *On track*.

> **Policy:** under 3% of a window gone there is no pace and no forecast.

> **Policy:** with the pace warning on, critical and depleted stay absolute.

> **Policy:** a balance with no ceiling has no percentage, no forecast, and never sets a status.

> **Policy:** a pool counts watched accounts only, two or more, one product at a time.

> **Policy:** a paused account and a hidden quota are out of every judgement.

### 1.5 · Menu Bar and All — *what do I see without opening anything, and across everything I watch?*

| Command | Read before it | Event | External |
|---|---|---|---|
| pick a provider, in Settings → Menu Bar | *n / 3 selected* | **a provider was put in the menu bar** | |
| pick its *Quota* · *Secondary Quota* | | **a quota was chosen for the readout** | |
| click an account's pin | | **an account was pinned to the menu bar** | |
| choose the *Quota Display*: remaining · used · pace | | **the display was chosen** | |

- ✋ The last provider can't be deselected, and a fourth can't be added until one is removed.
- ✋ *The saved quota is unavailable. Choose another quota below.*
- ✋ *Enable this provider in Providers to show its usage.*

> **Policy:** *All* shows only when two or more providers are on.

> **Policy:** *All* leads with the quota that runs out first, each product read by its account with the most room.

> **Policy:** the readout takes the worse of its two windows' statuses.

> **Policy:** an account counts toward the three-entry limit.

> **Policy:** whenever a provider leaves the menu bar, its quota choices are kept for when it returns.

### 1.6 · Rest when empty — *should an empty product keep my attention?*

| Command | Read before it | Event | External |
|---|---|---|---|
| turn on *Rest when empty*, for one product | | **rest when empty was turned on** | |
| a refresh showed every counted account depleted | | **a product rested**: *Claude is resting*, *RESTING · since 2:14 PM* | a notification |
| a refresh showed room again | | **a product came back**: *Claude is back* | a notification |
| *Show anyway* · `claudebar://show-anyway` | | **a resting product was shown anyway** | |

> **Policy:** the return is observed at a refresh, never predicted from a reset time.

> **Policy:** a product shown anyway doesn't rest again until it has had room and emptied again; that survives a relaunch.

> **Policy:** a paused account doesn't count, and an account with no data is never counted as empty.

> **Policy:** the product's own switch is never touched.

### 1.7 · Alerts — *who needs to hear it, and when?*

| Command | Read before it | Event | External |
|---|---|---|---|
| type a percent, *Add* | | **a quota alert was added** | |
| **×** on its chip | | **a quota alert was removed** | |
| a refresh, a quota below one of the percents | | **the person was told an account is below their percent**: *Claude · work is below 35% — 34% left* | a notification |
| a refresh, a status got worse | | **the person was told a quota got worse**: *running low · critically low · depleted* | a notification |
| a refresh refused because the sign-in ended | | **the person was told an account signed out**: *Claude · work signed out* | a notification |
| *Add Webhook* → *Add* | *Slack · JSON*, *Every login*, what it *SENDS* | **a webhook was added** | the Keychain |
| *Edit* | | **a webhook was edited** | |
| *Remove* | | **a webhook was removed**, its URL with it | the Keychain |
| *Send a test* | | **a test was sent** | Slack or a URL |
| an alert it sends | | **a webhook was sent**: *Sent 2m ago* | Slack or a URL |
| the first refresh after the calendar's week turns | | **the weekly recap was sent** | Slack or a URL |

- ✋ 20% and empty can't be added: ClaudeBar already alerts there.
- ✋ A percent is a whole number from 1 to 99.
- ✋ Up to five percents are kept.
- ✋ A webhook's URL must be `https://`, except for a host on this Mac or network.
- ✋ *Failed — 404*

> **Policy:** an alert is told once; again only after the quota climbs back at least a point above the percent.

> **Policy:** an alert is told per account, by the name the menu shows.

> **Policy:** nothing is told when a status recovers.

> **Policy:** a signed-out account is told once per sign-out, and again only after a refresh succeeded.

> **Policy:** a login that was never signed in is setup, not a sign-out, and is never told.

> **Policy:** a hidden quota is left out, and a paused account is never told.

> **Policy:** what was told lives while ClaudeBar runs, so it is told once more after a relaunch.

> **Policy:** a webhook gets one attempt, no retry.

> **Policy:** a webhook's URL is never shown again.

> **Policy:** a test says it is a test, never a made-up alert.

> **Policy:** the recap is sent once per week, never a backlog, and not at all when the week added up to nothing.

### 1.8 · On other screens and tools — *where else can I, or a tool, read it?*

Notify! · the Touch Bar · `status.json` · the Local API.

| Command | Read before it | Event | External |
|---|---|---|---|
| *Save Link* | *Device ID*, *Token* | **a device was linked** | the Keychain |
| *Verify Device* | | **the device was verified**, by its name | Notify! |
| *Publish to Notify!* · *Send Now* · a refresh | | **the quota was published to Notify!** | Notify! |
| the state changed, with the Touch Bar switch on | | **`status.json` was rewritten** | a file other tools read |
| turn on *Serve quota data on this Mac* | the port, the two lines to copy | **the local API was turned on** | |
| an agent calls `quota_status` | | **an agent was answered**: *62% left · healthy* | an agent or script |

- ✋ *This device cannot show a Live Activity yet*
- ✋ *Notify! is waiting N minutes before another Live Activity*
- ✋ A group's ID has no screen of its own; a Mac's or a browser's can't show a Live Activity.
- ✋ The local API refuses any peer that is not this Mac.
- ✋ The local API serves only `GET` and `POST`, and changes nothing.

> **Policy:** the worst quota leads.

> **Policy:** a Live Activity is pushed at most once a minute, a widget no more often than iOS redraws it, and everything again at least every 90 minutes.

> **Policy:** whenever Notify! hasn't switched on Home Screen widgets, that surface alone is paused for six hours.

> **Policy:** ClaudeBar never takes over a Live Activity or widget another script made.

> **Policy:** whenever the port is taken, the next free one is used and written down.

> **Policy:** the local API reads what the last refresh found; it never refreshes.

### 1.9 · Sessions — *what is Claude Code doing right now, and does it need me?*

| Command | Read before it | Event | External |
|---|---|---|---|
| turn on *Claude Code Hooks* | | **the hooks were installed**: *Hooks installed in ~/.claude/settings.json* | Claude Code's settings |
| the hook, when a session opens | | **a session started**: *Claude Code Started* | Claude Code |
| the hook, at a prompt | | **a session went *Working*** | Claude Code |
| the hook, when subagents start | | **agents started working** | Claude Code |
| the hook, at a permission or a question | | **a session needed you** | Claude Code |
| the hook, when a task completes | | **a task was completed** | Claude Code |
| the hook, when a turn ends | | **a turn was *Done*** | Claude Code |
| the hook, when a session closes | | **a session ended**: *Claude Code Finished: project — Completed 3 tasks in 12m* | Claude Code · a notification |
| the clock, every 30 seconds | | **a session whose process died was ended** | |
| *Snooze 30m* | | **the notch was snoozed** | |

- ✋ The switch flips back off with an error: a `settings.json` that isn't valid JSON is never overwritten.
- ✋ *Hook HTTP server failed*: the port is in use.

> **Policy:** whenever several states apply, the one that needs the person most wins: *Needs you*, *Done*, quota low, *Agents working*, *Working*.

> **Policy:** *Needs you* never times out, and still appears while snoozed.

> **Policy:** *Done* clears after 4 seconds.

> **Policy:** a session ClaudeBar started itself to read a quota is never a session.

> **Policy:** hooks from other tools are kept; ClaudeBar's own are reinstalled at launch.

> **Policy:** the notch follows the provider selected in the popover, and the session started most recently.

### 1.10 · In use — *which login does my next `claude` start with?*

| Command | Read before it | Event | External |
|---|---|---|---|
| *Use* · *Use for New Terminal Sessions* · `claudebar://use` | the *IN USE* badge | **a login was put in use** | a file the shell reads |
| *Add to ~/.zshrc* · *Copy — I'll Add It* | the lines it will add | **the shell was set up** | the shell |
| *Remove*, next to *Shell set up* | | **the shell setup was removed** | the shell |
| turn on *Switch when low* | the percent, the ticked logins | **switch when low was turned on** | |
| a refresh, the login in use below 20% and another with more | | **the person was nudged**: *Use for New Sessions* | a notification |
| a refresh, below the percent, with *Switch when low* on | | **new sessions were switched** | a notification |
| *Undo* | | **the switch was undone** | |

- ✋ Only a login that is a folder can be in use.

> **Policy:** sessions already running keep their login.

> **Policy:** the shell's lines are shown, and asked for, before they are added.

> **Policy:** the nudge is told once.

> **Policy:** *Switch when low* moves new sessions to the ticked login with the most left.

> **Policy:** the file the shell reads holds a folder, never a key.

### 1.11 · Usage — *what did I use, day by day, and what did it add up to?*

*TODAY'S USAGE* · *Daily usage — last 30 days* · *Usage — last year* · *Model
Mix* · *Projects* · *RECAP*.

| Command | Read before it | Event | External |
|---|---|---|---|
| open the popover | | **today's logs were read** | a tool's own logs |
| the clock, an hour after a day ends | | **a day was summed and kept** | |
| turn on *Last year*, *Model mix* or *Projects* | | **a year of logs was read**, once | a tool's own logs |
| the week or the month turned | | **the recap was read again** | |
| export, on the *RECAP* card | the range: *This week · Last week · This month · Last month* | **the recap was exported**, as one HTML file | a file |

- ✋ *Nothing this week*
- ✋ A report that can't be written: the card says why.

> **Policy:** the same usage written several times is counted once.

> **Policy:** cost is what the same work would cost at API list prices; a local model costs nothing, and its tokens still count.

> **Policy:** an unknown model is priced as the newest of its family.

> **Policy:** a card reads in dollars only when everything in it can be priced; otherwise the whole card reads in tokens.

> **Policy:** every date gets a cell; a day with nothing used is an empty cell, never a gap.

> **Policy:** the parts add up: records with no model, or no folder, form one unnamed part.

> **Policy:** what is kept holds a project's name, never its path.

> **Policy:** the logs are read when the popover opens, never in the background.

> **Policy:** a second login of one provider is added in, not shown apart.

### 1.12 · Leaderboard — *how do my days compare with everyone else's?*

| Command | Read before it | Event | External |
|---|---|---|---|
| *Join leaderboard* | *Exactly what gets uploaded* | **the person joined**, and their last 30 days were uploaded | the board's server · the Keychain |
| the clock, every hour | | **the shared days were uploaded** | the board's server |
| tick a provider, under *Shared providers* | | **a provider was shared**, its last 30 days sent | the board's server |
| *Rename* | | **the username was renamed** | the board's server |
| *Already a member? Add this Mac* | | **a device asked to be added**, showing its code | the board's server |
| *Approve* | the code, the name it asked with | **a device was approved** | the board's server |
| *Remove…* · *That's not me* | | **a device was removed** | the board's server |
| *Delete its days…* | | **a removed device's days were deleted** | the board's server |
| *Make this Mac its own device* | | **this Mac was made its own device** | the Keychain |
| *Keep the key here* | | **the copied key was kept here** | |
| *Share* → *Copy image* · *Save…* · *Share…* | *Your rank* | **the rank was shared**, as an image | |
| turn on *Show my country on the globe* | | **the country was put on the globe** | the board's server |
| *Export my data* | | **the data was exported** | the board's server |
| *Leaderboard: pause & hide* | | **the leaderboard was paused and hidden** | |
| *Leave and delete my data* | | **the person left**, their days deleted | the board's server · the Keychain |

- ✋ *That username is taken.*
- ✋ *This Mac's clock is more than five minutes off.*
- ✋ A day over its daily cap, too old or in the future is left out; the other days are kept.
- ✋ A new Mac, in its first week, can't add or remove Macs, rename or leave.
- ✋ A code works for 10 minutes.
- ✋ Up to five Macs can be in use.

> **Policy:** whenever a key was copied from another Mac, this Mac stops uploading and asks.

> **Policy:** a day the board left out is sent again with each upload until it is taken or 30 days old.

> **Policy:** a day that grows after it was uploaded goes again with its new total.

> **Policy:** several accounts of one provider are added together.

> **Policy:** turned back on, it catches up on the days missed, up to 30.

> **Policy:** a country's tokens show once three members there opt in.

### Outside every context

- **How it looks.** The theme, an imported terminal theme, the popover's
  title, the colour of each status, High Contrast, *Open On*, *All Page Style*,
  the stacked readout, *Native menu bar icons*, the notch's *When Nothing's
  Happening*. They change how a fact is drawn, never the fact.
- **The doors.** `claudebar://open`, `refresh`, `settings`, `use` and
  `show-anyway` carry a command from outside to the context that owns it;
  anything else is logged as *Received unhandled URL*.
- **The log** and the app's own updates.

## 2 · The contexts, gathered

| Context | The question | Sources | Says no to |
|---|---|---|---|
| Providers | what do I watch, and under which accounts? | journeys 2a, 2b, 5, 8–11 · providers pages | a login listed twice, removing the usual login, a borrowed key, an unreadable file |
| Data source | how do we find out, and which step failed? | journeys 3, 3a, 4, 6, 7 · troubleshooting | a missing key, no connection, no numbers, a missing CLI |
| Sync | what is true now, and when do we look again? | adaptive refresh · menu bar · URL schemes | faster refresh with the interval Off |
| Quota | how much is left, when does it refill, is that OK? | journeys 1, 2 · status colors · forecast · quota pools | nothing quoted |
| Menu Bar and All | what do I see at a glance, across everything? | menu bar · all providers | a fourth provider, a quota that is gone |
| Rest when empty | should an empty product keep my attention? | journey 20 · rest when empty | nothing quoted |
| Alerts | who needs to hear it, and when? | journeys 3b, 19, 19a · quota, status, signed-out and recap alerts · webhooks | 20% and empty, a sixth percent, a plain-http URL |
| On other screens and tools | where else can I, or a tool, read it? | journeys 18, 21 · Notify! · Touch Bar · local API | a device with no screen, a peer that isn't this Mac, a write |
| Sessions | what is Claude Code doing, and does it need me? | journeys 15, 16 · session hooks · notch | an invalid settings file, a taken port |
| In use | which login does my next `claude` start with? | journeys 12–14 · in use | a login that isn't a folder |
| Usage | what did I use, and what did it add up to? | journey 17 · daily usage · insights · quota by project · recap | an empty range, a report that can't be written |
| Leaderboard | how do my days compare with everyone else's? | leaderboard | a taken name, a wrong clock, a day over the cap, a new Mac's first week |

## 3 · Hot spots

| ⚡ | Meaning A (quoted, where) | Meaning B (quoted, where) | Who can decide |
|---|---|---|---|
| **Session** | a quota window: *Session · Weekly* (the popover) | a running Claude Code process: *a session started* (hooks); also *new terminal sessions* (In use) and *sessions: 34* (the recap) | the person |
| **Account · login** | *Accounts*, *Add Account*, *ACCOUNTS* (Settings, the popover) | *across 3 logins*, *Every login*, *your usual login*, *the plain login*, `default` (the same thing, in five places) | the person |
| **Provider · product** | *Providers*, *Add Provider* (everywhere) | *a product rests*, *one product at a time*, *`providers` counts products, not logins* | the person |
| **Sync · Refresh** | *Sync & Alerts*, *Background Sync*, *Syncing* | *Refresh*, *Refresh Interval*, *Refresh faster while a quota moves* | the person |
| **Low** | *running low* is under 50%, the warning status | *runs low* is under 20% (In use, the notch's *Quota low*); *Switch when low* is a percent from 5 to 30 | the person |
| **Quota alert** | *Quota alerts*: the percents the person adds | *Claude · work Quota Alert*: the title of a **status** alert | the person |
| **Live Activity** | *Notch Live Activity*: the Mac's notch | *Live Activity (Lock Screen)*: the iPhone, through Notify! | the person |
| **Worst · lowest · first** | *the worst quota*, *the lowest quota*, *the tightest window* | *the quota that runs out first*; and for accounts *healthiest*, *the most room*, *best* | the person |
| **Pause** | an account paused: it stops refreshing and leaves every judgement | *Leaderboard: pause & hide* stops uploads; a Notify! surface *paused* for six hours | the person |
| **Probe** | *DATA SOURCE* (Settings, the journeys) | `"probe"` in an extension's manifest, `probe.sh`, the log's `probes` category | the person |
| **Told, or read?** | Alerts tell once, when something changed | Notify!, the Touch Bar, `status.json` and the local API keep showing, or answer when asked. One context of *destinations*, or two? | the person |
| **Where does resting sit?** | it changes what the glance shows: dimmed, *RESTING* | it tells: *Claude is resting*, *Claude is back*, and it follows refreshes | the person |
| **Status and its colour** | the cutoffs and the pace warning: a judgement | the colour wells and High Contrast: a look. One page, *Status Colors*, holds both | the person |
| **The recap** | a card that reads a range (Usage) | a message sent when the week turns (Alerts) | the person |
| **Custom · Extension** | *Add Provider*: a JSON definition, *CUSTOM* | an extension: a folder with a script, loaded only at launch. Two ways to add one's own provider | the person |

## 4 · Language

| Word | Printed where | Means | Means across the border |
|---|---|---|---|
| *Session* | the popover's quota card | the 5-hour window (Quota) | a Claude Code run (Sessions); what starts next in a terminal (In use) |
| *Usage* | *Fetching usage data…*, *Updated 2m ago* | what the vendor last said is left (Data source) | *TODAY'S USAGE*: what the logs say was spent (Usage) |
| *Recap* | the *RECAP* card on *All* | a range added up (Usage) | *Weekly recap*, ticked on a webhook (Alerts) |
| *Days* | *Daily usage — last 30 days* | a login's days, read from its logs (Usage) | the days a member shares, as token totals (Leaderboard) |
| *Remove* | an account's **⋯** | forget a login here (Providers) | revoke a device's key, its days staying (Leaderboard) |
| *Hide* | Settings → Providers | a quota left out of every judgement (Providers) | *pause & hide*: the tab gone and uploads stopped (Leaderboard); the notch put away |

Unconfirmed:

- `[unconfirmed: what the screen prints when a refresh fails for a reason that is none of the three steps]`. The person, or a walk of the app.
- `[unconfirmed: whether the popover still prints the older messages in §5, or only the three steps]`. A walk of the app.
- `[unconfirmed: the events of the thirty provider pages' own Gotchas]`. Reading each provider's page.
- `[unconfirmed: a command for turning Notify!'s three surfaces on and off, and what each prints]`. A walk of Settings → Notify!.

## 5 · Where the journeys and the feature pages differ

| Moment | The journeys say | The feature pages say |
|---|---|---|
| a refresh fails | an error names its step: *Couldn't read your key · Couldn't connect · Couldn't find the numbers* | troubleshooting lists what a card shows as *Authentication required. Please log in.*, *Request timed out*, *Failed to parse output: …* |
| switching the login in use | *Use for New Sessions* | *Use for New Terminal Sessions* on the right-click, *Use for New Sessions* on the nudge |
| the people | nine journeys, none about ranking against others | the Leaderboard has a page, a tab and a context's worth of events, and no person in the journeys |
| looking back | Tom looks at his own days | the recap adds every provider up and can be sent to a team |
| an extension | not in any journey; Ken adds a provider *without writing a script* | a second way to add a provider, with a script |

---

12 contexts · 96 events · 44 refusals · 78 policies · 15 hot spots open · 4 unconfirmed
