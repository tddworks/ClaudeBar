# Antigravity: design

Contributor notes for the Antigravity provider. For setup, see the [README](README.md). The endpoints were reverse-engineered from the Antigravity app and can change without notice. The approach follows robinebers/openusage's Antigravity provider.

## As data

Antigravity is `Modules/Providers/Resources/Providers/antigravity.json` and `antigravity-usage.js`, run by the generic [engine](../../architecture/ENGINE_DESIGN.md); no Swift names it. Ported from #396. The sections below are the research; the requests are unchanged.

- **Three selectable data sources, no forced fallback**: **App** (`local`, default), **Cloud** (`cloud`), and **CLI** (`cli`). Pick the source you want in Settings → Providers → Antigravity → Configuration.
- **`local` (App, default) is a `localServer` fetch** for the Antigravity desktop app's `language_server` process (`language_server`, `language_server_macos`, `language_server_macos_arm`): `csrfToken` and `extensionPort` read from its arguments, its listening ports, then the three language-server paths on each port over HTTPS (self-signed accepted on 127.0.0.1 only), the extension port over plain HTTP last. Readiness reads running executables' paths from the kernel, without starting a process. The Mac reads command lines with `pgrep -a -lf` and ports with `lsof`; Windows reads both from the kernel, running no program (#588).
- **`cloud` (Cloud) is `http.steps`** over the daily and production Cloud Code hosts: the quota summary, then the per-model list unless a summary answered, then `loadCodeAssist` for the plan. Its key is the Keychain item `gemini` / `antigravity` (`encoding: goKeyringBase64`, `$.token.access_token`); a refused one is the `agy` hint.
- **`cli` (CLI) is a `command` fetch** that runs `agy usage --json` (observed with agy 1.5.22; shorthand per https://x.com/shengzheyao/status/2128026842334384137) in ClaudeBar's dedicated working directory (25 s timeout). It needs no running desktop app, no CSRF token, and no direct Keychain read from ClaudeBar: `agy` handles its own sign-in and prints `{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[...]}}}`.
- **The login is renewed by its CLI** (`refresh: {"cli": …}`), as Gemini's is: on a 401 in Cloud mode, `agy models` runs, renews the Keychain item, and ClaudeBar reads the item again. The refresher does not write back, so ClaudeBar never writes the item. Top-level `"cli": ["agy", "~/.local/bin/agy"]` lets you set a custom `agy` binary in **CLI location** (rewriting both `cli` quota fetches and `cloud` token renewal) and falls back to `~/.local/bin/agy` when `agy` is not on your login shell's `PATH`.
- **Window law.** The 5-hour buckets, `3p-5h` included, are 5 hours; the weekly ones a week; a per-model quota is the 5-hour window (the probe said 7 days).
- **Not taken:** the card and menu-bar titles and groups (`compactTitle`, `menuBarTitle`, `group`) — page fields, not usage; added accounts, until one can carry a refreshable login.

## Sources

1. **App (`local`, default)**: local language server of the running Antigravity desktop app.
2. **Cloud (`cloud`)**: Google Cloud Code with the OAuth token Antigravity / `agy` saved in the Keychain (#201). Works with Antigravity 2.36+ (where `language_server` reads tokens from stdin instead of `--csrf_token`) and when the app is closed.
3. **CLI (`cli`)**: runs `agy usage --json` over pipes. Works for CLI-only setups without the Antigravity desktop app and without ClaudeBar reading the Keychain directly.

`isAvailable()` checks the currently selected source. Switching between **App**, **Cloud**, and **CLI** in Settings changes the active source directly with no automatic fallback.

## Local language server

1. **Find the process**: on the Mac `/usr/bin/pgrep -a -lf 'language_server|language_server_macos|language_server_macos_arm'`; on Windows each process's command line, read from its process information. Keep lines that contain one of `language_server`, `language_server_macos`, or `language_server_macos_arm` and look like Antigravity: `--app_data_dir … antigravity`, or `/antigravity/` / `.antigravity/` in the path (a Windows path's `\` reads as `/`). The first matching process, by PID, that has `--csrf_token <t>` is asked. If no matching process has one (such as Antigravity 2.36+, which passes its host bridge token over stdin), detection throws `authenticationRequired`. `--extension_server_port <p>` is optional.
2. **Empty `pgrep` (#301, PR #304)**: when `pgrep` matches nothing it exits with empty output. The PTY runner reports that as `InteractiveRunner.RunError.timedOut`, not as empty output. Before the fix, that timeout escaped `detectProcess()`, `probe()` never saw `cliNotFound`, and the Cloud Code fallback was unreachable with the app closed. The user saw "Command did not complete within the timeout" on every refresh. A `pgrep` timeout now counts as "not running".
3. **Ports**: on the Mac `lsof -nP -iTCP -sTCP:LISTEN -a -p <pid>` → every `:<port> (LISTEN)`; on Windows the process's rows in the TCP listener table.
4. **Quota**: `POST https://127.0.0.1:<port>/exa.language_server_pb.LanguageServerService/<method>` on each port, in this order:
   - `RetrieveUserQuotaSummary`: the pooled summary.
   - `GetUserStatus`: legacy, one entry per model.
   - `GetCommandModelConfigs`: legacy fallback.

   Headers: `X-Codeium-Csrf-Token: <t>`, `Connect-Protocol-Version: 1`. Body: `{"metadata":{"ideName":"antigravity","extensionName":"antigravity","ideVersion":"unknown","locale":"en"}}`. The certificate is self-signed, so the request trusts whatever certificate the server on 127.0.0.1 presents, on that request only: `URLSession` on the Mac, WinHTTP on Windows. If no HTTPS port answers, the same three paths are tried over plain HTTP on `--extension_server_port`.

## Cloud Code

- **Token**: `security find-generic-password -s gemini -a antigravity -w`. The value is `go-keyring-base64:`-wrapped JSON `{ "token": { "access_token", "refresh_token", "expiry" } }`; `accessToken`/`expires_at`/`expiresAt` are also accepted. ClaudeBar only reads this item and never writes back to it.
- **On Windows** the same lookup asks Credential Manager for `gemini:antigravity`, the name go-keyring gives that item there. Antigravity 2.0.6 writes it once you sign in: the same JSON `{ "auth_method", "token": { "access_token", "refresh_token", "expiry", "token_type" } }`, stored as it is, without the Mac's `go-keyring-base64:` wrapping, which the reader takes either way. On a Windows 11 PC, `cloud` read Google's quota with it; that account's summary held only the "Claude and GPT models" group (`3p-5h`, `3p-weekly`), so the Gemini pools came from `local` alone. Build 1.13.3 kept no login there ([#640](https://github.com/tddworks/ClaudeBar/issues/640#issuecomment-6368841550)).
- **Renewed by `agy`, not by ClaudeBar.** The token is sent as it is; it lives about an hour. Refreshing it with OAuth would mean embedding Antigravity's client credentials, so ClaudeBar doesn't: on a 401 it runs `agy models` once (30 s timeout), which renews the item, reads it again and retries. Still rejected → `sessionExpired("Sign in to Antigravity or run `agy` again.")`; `agy` not installed → `authenticationRequired`.
- **Endpoints**: `POST` to `https://daily-cloudcode-pa.googleapis.com` first, then `https://cloudcode-pa.googleapis.com`, with the CLI `User-Agent` (`antigravity/cli/1.4.12...`) and full TLS validation:
  - `/v1internal:retrieveUserQuotaSummary`: the pooled summary.
  - `/v1internal:fetchAvailableModels`: legacy per-model quotas. Models with `isInternal` are dropped.
  - `/v1internal:loadCodeAssist`: plan name (`paidTier.name`, else `currentTier.name`), shown as the account tier.
- A 401/403 on any base URL means the token is bad, and the probe stops. Any other failure moves on to the next base URL or endpoint. If every attempt fails: "Could not reach the Antigravity quota API".
- The summary is asked first (daily, with production fallback), followed by the model list (daily, with production fallback) to recover any missing pools such as Argon 5h or Gemini 5h, followed by loadCodeAssist.

## Quota summary

`RetrieveUserQuotaSummary` is the only endpoint that reports both pools with both windows. `antigravity-usage.js` accepts the language-server envelope `{"response":{"groups":…}}`, the bare Cloud Code `{"groups":…}`, and the `agy usage --json` envelope `{"command":{"name":"usage","data":{"groups":…}}}`. Buckets are matched by exact `bucketId` (or `id`):

| bucketId | Quota type | Card title | Menu bar |
|---|---|---|---|
| `gemini-5h` | session | Session | 5h |
| `gemini-weekly` | weekly | Weekly | 7d |
| `3p-5h` | model "Claude 5h" | Claude 5h | Claude 5h |
| `3p-weekly` | model "Claude 7d" | Claude 7d | Claude 7d |
| `gemini-argon-wtu-weekly` | model "Argon Weekly" | Argon Weekly | Argon Weekly |

- Buckets marked `disabled: true` or missing a usable `remainingFraction` / `remaining_fraction` are dropped rather than reported as 0%. The legacy per-model parsers do the opposite: a missing `remainingFraction` there means the quota is used up.
- Epoch-zero reset timestamps (`1970-01-01T00:00:00Z`, Go's zero timestamp for unused 100% pools in `agy`) map to no reset time (`nil`).
- **The Gemini pool when the summary leaves it out.** A summary that states no `gemini-` bucket is not a summary without Gemini: the model list's `models` carry `quotaInfo`, and every Gemini model in it shares one 5-hour pool. One card, "Gemini 5h", is taken from the first Gemini model that states a `remainingFraction`; a model whose key or name says Argon gets "Argon 5h". Nothing is added when the summary already stated the pool.
- If the result isn't a summary at all, fall back to the legacy endpoints. A parsed summary, even an empty one, is final.
- **The third-party pool's names carry their window** — "Claude 5h" and "Claude 7d", not "Claude" and "Claude Weekly". A window's name is the only thing that says which window it is when several of them sit side by side, which is what the Notify! tile does (#589): "Antigravity Claude" beside "Antigravity 7d" is a name that cannot be told from the weekly one at a glance. The window is in the name because the name is what every surface shows.

## Appearance

`profile.look` carries the Google Antigravity blue palette, SF Symbol fallback (`wand.and.stars`), and `AntigravityIcon` asset name. The icon assets come from the official Google Antigravity press kit (https://antigravity.google/press):

- `Sources/App/Resources/Antigravity.svg`: `antigravity-icon__full-color.svg`.
- `Sources/App/Resources/Assets.xcassets/AntigravityIcon.imageset/`: `antigravity-icon__full-color.png` composited onto a white square at 64, 128, and 192 px.
- `Sources/App/Resources/Assets.xcassets/AntigravityIconMenuBar.imageset/mark.svg`: `antigravity-icon__white.svg`.

Google holds trademark rights in the Google Antigravity marks; this use is nominative to identify the provider.

## Known limits

- The local server is reached on `localhost` / `127.0.0.1` only, and a redirect must keep its scheme, host and port; anything else is refused before the server's token could leave the machine.
- On a nonzero `agy` exit, the command fetch reports the exit code and does not pass the output to the mapper. The `cli.nonzero` rule applies to every nonzero exit and cannot match the output or a specific code. The mapper can report `authenticationRequired` from a JSON error envelope only when `agy` exits zero.
- In Cloud mode, if the saved token has expired and `agy` isn't installed, nothing can renew it until the desktop app runs again. The user sees "Authentication required".
- If the Keychain item's service or account changes in a future Antigravity build, Cloud won't find the saved sign-in.
