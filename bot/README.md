# tracker-notify-bot

A companion **Bluesky bot account** that delivers a user's tracker notifications
to their **own Bluesky identity** — so people can keep using Bluesky and still
hear about challenge invites, replies, likes, follows and referrals without
opening the app.

Two opt-in channels (chosen per user, in the app's **Settings → Bluesky
notifications**):

- **Direct message** — a private `chat.bsky.convo` message from the bot.
- **Public mention** — a public `app.bsky.feed.post` that `@`-mentions the user.

It reuses the notifications the app already produces — the consumer's `notify()`
hooks write `trackerapp_notifications`, keyed by `recipient_did`, and that DID is
the user's real AT Proto / Bluesky identity — so **no handle-mapping table is
needed**. The bot just DMs / mentions that DID.

## How it works

Every poll (default 60s):

1. Read everyone opted in — `trackerapp_notify_prefs` where `enabled = true`
   (indexed by the consumer from each user's `to.atpota.tracker.notify` record).
2. Read their recent notifications from `trackerapp_notifications` (within a
   lookback window).
3. For each notification × enabled channel that is **newer than the user's opt-in
   floor** (`notify_prefs.updated_at`) and **not already in the delivery ledger**,
   send it and record the attempt in `trackerapp_notification_deliveries`.

Safety properties:

- **No backlog dumps** — the per-user opt-in floor means enabling the bot never
  delivers old notifications.
- **Exactly-once** — the `(notification_key, channel)` ledger survives restarts
  and overlapping poll windows.
- **No retry storms** — a DM the recipient's chat settings won't allow is recorded
  `failed` and not retried.

## The DM permission caveat

Bluesky only lets the bot **start** a DM if the recipient's chat settings permit
it. By default that means the recipient must **follow the bot**. The app's Settings
offers a **one-tap “Follow @bot”** (a real `app.bsky.graph.follow`, no chat scope
or global privacy change) that unlocks this under the default setting. Public
mentions have no such restriction.

The bot's app password **must be created with “Allow access to your direct
messages” enabled**, or DMs fail with `Bad token scope`.

## Configure & run

```bash
cd bot
cp env.example .env      # fill in Supabase + bot creds (see comments)
npm ci
npm run dry-run          # simulate against live data, sends nothing
npm start                # long-running poll loop
npm run once             # one cycle then exit (cron-style)
```

Required env: `SUPABASE_URL`, `SUPABASE_KEY` (service role), `BOT_IDENTIFIER`,
`BOT_APP_PASSWORD`. See `env.example` for the full list (cadence, limits, app
link, per-channel kill switches).

## Deploy

A **long-running host** like the jetstream consumer (not Vercel — it's a
persistent poller). A systemd unit is provided:

```bash
sudo cp -r bot /root/tracker-notify-bot
cd /root/tracker-notify-bot && npm ci --omit=dev
cp env.example .env && $EDITOR .env
sudo cp tracker-notify-bot.service /etc/systemd/system/
sudo systemctl enable --now tracker-notify-bot
journalctl -u tracker-notify-bot -f
```

Runs happily alongside `tracker-jetstream.service`.

## Prerequisites

- Apply `sql/024_notify_prefs.sql` (creates `trackerapp_notify_prefs` +
  `trackerapp_notification_deliveries`).
- Redeploy the jetstream consumer so it indexes the new
  `to.atpota.tracker.notify` collection (it maps the record → `notify_prefs`).
- Create the bot's Bluesky account and an app password **with DM access**.

See `docs/BOT.md` for the full picture.
