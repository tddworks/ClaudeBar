---
description: Send ClaudeBar's quota alerts, status alerts and signed-out alerts to a Slack channel, a Lark (Feishu) group or a URL you own. Use when wiring quota into Slack, Lark, a script or a service, or when a webhook says Failed.
---

# Webhooks

[Quota alerts](../quota-alerts/README.md) and the [status alerts](../status-alerts/README.md) tell *you*, on this Mac. A webhook sends the same alerts somewhere else: a Slack channel your team watches, a Lark (Feishu) group, a script on a home server, a monitoring service. It can also send the [weekly recap](../recap-alerts/README.md) — the week across every provider, once a week.

A webhook has no percent of its own. It sends the percents you already chose under Quota alerts and, if you tick it, every status that got worse (low, critical, empty), the week that closed, and every login that [signed out](../signed-out/README.md).

## Set up

**Settings → Sync & Alerts → Webhooks → Add Webhook**:

1. Paste the **URL**. It must be `https://`, except for a host on this Mac or your network (`localhost`, `192.168.…`, `*.local`). A Lark URL looks like `https://open.feishu.cn/open-apis/bot/v2/hook/…` (`open.larksuite.com` outside China).
2. Pick the **channel**: **Slack** for a Slack incoming webhook, **Lark** for a Lark (Feishu) custom bot, **JSON** for anything else.
3. **Lark only**: if the bot has 签名校验 (signature verification) on, paste its **Sign key**. Leave it empty when the bot doesn't verify signatures. The key is a secret like the URL.
4. Pick **For**: **Every login**, or one provider.
5. Tick what it **sends**: **Quota alerts**, **Status alerts**, the **Weekly recap**, **Signed-out alerts**, or any mix. The recap sends the week that closed each time your calendar's week turns — see [recap webhooks](../recap-alerts/README.md).
6. Press **Add**, then **Send a test**.

Each webhook shows its name (the URL's host until you type one), its channel and scope, an on/off switch, and its last delivery: *Sent 2m ago*, *Failed — 404*, or *Nothing sent yet*.

**Edit** changes the name, channel, scope and what it sends. The URL is never shown again: leave the field empty to keep it, or paste a new one to replace it. **Remove** deletes the webhook and its URL. Turning a webhook off keeps it, its URL and its last delivery.

## What it sends

**Slack** gets one line, the words of the Mac's notification:

```json
{ "text": "Claude · work is below 35% — 34% left" }
```

**Lark** gets the same line, wrapped the way a Lark custom bot takes it — signed when a sign key is kept:

```json
{ "timestamp": "1792662060", "sign": "…",
  "msg_type": "text", "content": { "text": "Claude · work is below 35% — 34% left" } }
```

**JSON** gets every field on every send, `null` where there is no value:

```json
{ "type": "quota", "provider": "claude", "login": "Claude · work",
  "below": 35, "left": 34, "status": null, "was": null,
  "sentAt": "2026-10-22T09:41:00Z" }
```

`type` is `quota`, `status`, `signedOut` or `test`. A status alert fills `status` and `was` (`warning`, `critical`, `depleted`) instead of `below` and `left`. A signed-out alert fills `hint`, what to run to sign in again, or `null` when the provider gives none. A webhook that also sends the **Weekly recap** gets its own message, `"type": "recap"`, with the week's total, change, split by provider, top model, biggest day and cache savings — [recap webhooks](../recap-alerts/README.md) has the fields and the timing.

**Send a test** sends a message that says it is a test (`"type": "test"`), never a made-up alert.

## Privacy

The URL is a **secret**: a Slack or Lark URL carries a token, and so does a Lark sign key. Both are kept in the Keychain, never in `settings.json` and never in a log. On a build the Keychain refuses (one you compiled yourself), they are kept in the app credential store instead and the card says so → [settings.md](../../../settings.md#where-secrets-live).

What leaves your Mac: the provider, the login's name as the menu shows it, the percent, the status and the provider's sign-in hint. No email, prompt, path or session.

## Gotchas

- **Failed — 404 / 403**: the URL is wrong or was revoked. Slack revokes a webhook when its app is removed.
- **Failed — lark 19021**: the Lark bot refused the signature — the sign key doesn't match the bot's 签名校验 secret, or was pasted into a bot that turned verification off. Paste the bot's current key, or empty the key and turn 签名校验 off in the bot.
- **Lark and 签名校验**: a bot without signature verification takes an unsigned send — leave the sign key empty. Turning verification on later? Paste the key it shows under Edit.
- **One attempt, no retry.** A URL that is down misses that alert; the next alert is sent as usual.
- **Told again after a restart**: a login still below your percent is told once more after a relaunch, as on the Mac.
- A **paused** login is never refreshed, so it is never sent.

## See also

[design.md](design.md) · [Quota alerts](../quota-alerts/README.md) · [Status alerts](../status-alerts/README.md) · [Recap webhooks](../recap-alerts/README.md) · [settings.md](../../../settings.md)
