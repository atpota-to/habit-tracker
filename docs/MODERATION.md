# Moderation & safety

A first pass of moderation/safety for the app and its AppView. Three features:
**private reports**, **engagement gates** on trackers, and **account blocks**.

Guiding stance (adapted from anisota's `MODERATION_GUIDE.md`): be gentle and
honest. Tell the user what a control does and — just as important — what it does
**not** do. Everything a user logs is a world-readable AT Protocol record on the
firehose; our surfaces control **discoverability and response**, never access.
There is one deliberate exception (reports), called out below.

## 1. Reports (private → the app owner)

**Reports are the one sensitive artifact that is NOT a PDS record.** A PDS record
would be public on the firehose, exposing who reported whom and why — including to
the reported user. So a report is POSTed to the BFF backend and stored in a
**private** Supabase table that only the service role can read.

- Lexicon: none (intentionally — reports never touch the user's repo).
- Frontend: `services/reportService.js` → `POST {VITE_BACKEND_URL}/moderation/report`
  with the BFF session Bearer token. `components/ReportSheet.jsx` is the reason
  picker (`spam | harassment | inappropriate | misleading | other`) + an optional
  note (≤ 1000 chars). Opened via `uiStore.openReport(target)`.
- Backend: `backend/api/moderation/report.js` authenticates the session
  (`frontendSessionStore.validateWithDetails`), resolves the reporter DID, and
  inserts into `trackerapp_reports` with the **service-role** key. Routed via a
  `vercel.json` rewrite (`/moderation/report`).
- Storage: `sql/020_moderation.sql` — `trackerapp_reports` has RLS **enabled with
  no permissive policy** and privileges revoked from `anon`/`authenticated`, so
  PostgREST never serves a row to a client. Moderators read the queue out-of-band
  (Supabase dashboard). Columns: `reporter_did`, `subject_type`
  (`account|tracker|entry|challenge`), `subject_uri`, `subject_did`,
  `subject_collection`, `reason`, `details`, `status` (`open` by default).
- Surfaces: a `⋯` `ModerationMenu` on the profile sheet, the activity thread, a
  discover/profile tracker card, and the challenge sheet → `ModerationSheet`
  (Report / Block) → `ReportSheet`.

An in-app owner review queue is deferred — building it means inventing an admin
gate (an `ADMIN_DIDS` env allowlist) that no existing backend endpoint needs.
Model it on `backend/api/stripe/status.js` if/when wanted.

## 2. Engagement gates (who can like/comment on a tracker)

An **advisory** gate on each tracker, mirroring the `visibility` flag: it governs
who may like/comment on the tracker and its entries on this app's social surfaces.
It is **not encryption** — the records stay world-readable.

- Modes: `everyone` (default) · `followers` (accounts that follow you) ·
  `following` (accounts you follow) · `mutuals` (both) · `nobody`.
- Storage: an `engagement` enum on the four tracker lexicons
  (`number`/`list`/`dataset`/`project`). Absent = inherit the account default. A
  singleton `preferences.defaultEngagement` (personal UI record, consumer-ignored)
  is the **account-wide default**, applied to new trackers at create time
  (`trackerStore.createTracker` stamps it) and bulk-appliable to all existing
  trackers ("Apply to all my trackers" in Settings → Safety & moderation). This is
  the "apply across all trackers or just individual ones" control.
- Enforcement (pure `utils/engagement.js#canEngage`): the owner can always engage
  with their own tracker; `everyone`→allow, `nobody`→deny; `followers` uses the
  viewer→owner edge (known from the local follow store); `following`/`mutuals`
  need the owner→viewer edge, fetched from the AppView
  (`feedService.loadRelationship`) — **unknown ⇒ deny** (fail-safe for a gate).
  The consumer promotes `engagement` to `trackerapp_tracker_records.engagement`;
  `feedService.enrichEntries` exposes it on feed items. The client hides/disables
  like+reply for gated viewers (`FeedActivityCard`, `ActivityDetailSheet`) with a
  gentle note; the AppView is the authoritative surface once the consumer deploys.
- UI: `EngagementSettings.jsx` (per tracker, in the detail sheet) and
  `ModerationSection.jsx` (the account default, in Settings).

## 3. Account blocks

An **app-scoped** block. Like Bluesky's block, the record is public — but it is
NOT the network-wide Bluesky block and confers no protocol-level protection; it
hides each account's content from the other **on this app's surfaces only**.

- Lexicon: `to.atpota.tracker.block` (mirrors `follow`: `subject` = a DID,
  deterministic rkey per (blocker, subject) → re-block upserts, unblock deletes).
- Store: `trackerStore.blockUser/unblockUser/isBlocked` (offline-first, optimistic,
  clones of follow). Blocking someone you follow also drops the follow. A `blocks`
  array rides the cache/outbox like `follows`.
- Consumer: indexes `to.atpota.tracker.block` → `trackerapp_block_records`
  (`subject → subject_did`). **No notify()** — a block never notifies the blockee.
- Enforcement lives at the **read surfaces**, in **both directions** (the consumer
  can't cross-reference blocks at ingest, and RLS is permissive by design):
  `feedService.loadBlockExclusion(viewer)` unions the viewer's outgoing blocks
  (`did = viewer`) and incoming blocks (`subject_did = viewer`) — seeded with the
  viewer's local optimistic blocks so a just-tapped Block hides content instantly —
  and the global/following/user feeds, engagement counts, activity threads, and
  notifications all drop that set. A blocked pair never sees each other.
- UI: `ModerationMenu` → `ModerationSheet` (Block/Unblock anywhere an actor
  appears); a blocked-state banner on the profile sheet; and Settings → Safety &
  moderation → **Manage blocked accounts** (`BlockedAccountsSheet`).

## Honest limits

- Blocks and gates are **discoverability walls on this app's surfaces**, not
  encryption or network-wide moderation. A determined party can still read the
  raw, world-readable records off the firehose / the permissive AppView tables.
- Cross-user enforcement (incoming blocks, following/mutuals gates, engagement
  counts) is **authoritative only once the Jetstream consumer is deployed**; until
  then it degrades gracefully and the viewer's own outgoing blocks + local follow
  graph still work client-side.
- Reports are the sole off-firehose path and stay private in a service-role-only
  table.

## Deploy order

Apply `sql/020_moderation.sql` (all tables/columns) **before** redeploying the
consumer — `db.js` treats a missing table/column as a real error, so a block
upsert or the `engagement` promotion would fail otherwise.
