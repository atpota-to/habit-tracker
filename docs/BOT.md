# Bluesky notification bot

A companion **Bluesky account** that delivers a user's tracker notifications to
their **own Bluesky identity**, so people can keep living in Bluesky and still
hear about their trackers and activity. Two opt-in channels:

- **Direct message** — a private `chat.bsky.convo` message from the bot.
- **Public mention** — a public `app.bsky.feed.post` that `@`-mentions the user.

It's purely additive: the in-app header bell keeps working exactly as before. The
bot is a **second delivery surface** over the notifications the app already
produces.

## Why it's cheap to build

The consumer's `notify()` hooks already write `trackerapp_notifications` rows,
keyed by `recipient_did` — and that DID **is** the user's AT Proto / Bluesky
identity. So the bot needs **no handle-mapping table**: it DMs / mentions the
recipient DID directly. The only new data is a per-user **opt-in** and a delivery
**ledger**.

## Pieces

| Piece | Where | What |
|---|---|---|
| Opt-in record | `lexicons/to.atpota.tracker.notify.json` | Singleton `self` PDS record: `enabled` (master) + `dm` / `mention` channels. Offline-first via `trackerStore.saveNotifyPrefs`. |
| Opt-in index | `jetstream-consumer/src/collections.js` | Consumer indexes the `notify` record → `trackerapp_notify_prefs` (conflictKey `did`). The ONE personal-settings record the consumer indexes (unlike `preferences`). |
| Tables | `sql/024_notify_prefs.sql` | `trackerapp_notify_prefs` (public, opt-in) + `trackerapp_notification_deliveries` (private, exactly-once ledger). |
| Settings UI | `src/components/NotificationBotSection.jsx` | Master + per-channel toggles in Settings, with the follow-the-bot instruction. |
| Delivery worker | `bot/` | Always-on poller that reads opted-in users + their notifications and sends via the bot account. |

## Delivery model

Every poll (default 60s), the worker:

1. Reads opted-in users (`notify_prefs.enabled = true`).
2. Reads their recent notifications (a lookback window bounds the scan).
3. Delivers each notification × enabled channel that is **newer than the user's
   opt-in floor** and **not already in the ledger**, then records the attempt.

Guarantees:

- **No backlog dump** — the opt-in floor is `notify_prefs.updated_at`, so enabling
  the bot (or re-enabling it) never back-delivers old notifications.
- **Exactly-once** — `trackerapp_notification_deliveries(notification_key,
  channel)` is the idempotency key; it survives restarts and overlapping polls.
- **No retry storm** — a DM the recipient's chat settings won't allow is recorded
  `failed` and not retried.
- **Fleet controls** — `CHANNEL_DM` / `CHANNEL_MENTION` kill a whole channel
  without touching anyone's record; `MAX_SENDS_PER_POLL` + `SEND_DELAY_MS` keep it
  under Bluesky rate limits; `DRY_RUN` previews against live data.

## The DM permission caveat (important)

Bluesky only lets the bot **initiate** a DM when the recipient's chat settings
permit it — by default (`chat.bsky.actor.declaration.allowIncoming = 'following'`)
that means the recipient must **follow the bot**. The DM setting is a single global
enum (`all` / `following` / `none`) with **no per-sender allowlist**, so there's no
way to allow "just the bot" — and silently flipping it to `all` would let *anyone*
DM the user, a broad privacy change we deliberately don't make.

Instead, the Settings UI offers a **one-tap “Follow @bot”** (`NotificationBotSection`
→ `trackerStore.followBluesky`) that writes a real `app.bsky.graph.follow` into the
user's own repo. That's covered by the existing **`transition:generic`** scope — no
`transition:chat.bsky`, no re-consent, no global privacy change — and under the
default `following` setting it's exactly what unlocks the bot's DMs. The section
shows a “✓ You follow @bot” state once done (`isFollowingBluesky` reads
`viewer.following`). Public mentions need none of this, so **mention is the
lower-friction default channel**; DM is the richer one after the one-tap follow.

The bot's **app password must be created with “Allow access to your direct
messages” enabled**, or DMs fail with `Bad token scope`.

## Auth

The bot signs in with `AtpAgent.login({ identifier, appPassword })` — the same
app-password pattern as `mcp/src/atproto.js`. No OAuth, no backend change: mentions
use `app.bsky.feed.post` (already permitted by the app's `transition:generic`
scope for regular users; the bot uses its own credentials regardless) and DMs use
the chat service proxy header `did:web:api.bsky.chat#bsky_chat`.

## Deploy checklist

1. **Apply `sql/024_notify_prefs.sql`** to the Supabase project (both tables).
2. **Redeploy the jetstream consumer** so it indexes `to.atpota.tracker.notify`.
   (Deploy order matters: the consumer treats a missing table as a real error.)
3. **Create the bot account** on Bluesky and an app password **with DM access**.
4. **Set `VITE_BOT_HANDLE`** on the frontend so the Settings copy/link name the
   bot (optional but recommended).
5. **Run `bot/`** on the long-running host (see `bot/README.md` — systemd unit
   provided; runs alongside `tracker-jetstream.service`).

Until the consumer is deployed, the opt-in toggles still write the user's record
(offline-first) — nothing is delivered yet, which matches how the rest of the
social surfaces stay dark until the consumer runs.
