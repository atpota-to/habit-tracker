# Moderation & safety

Moderation and safety for the app and its AppView. Three features:
**private reports**, **who can like and reply** (engagement gates) on trackers,
and **account blocks**; and what the AppView does with an account its host
takes down (§4). Plan item P6.12 rebuilt the surfaces for the Concept D UI;
this file says where each part lives now.

Guiding stance (adapted from anisota's `MODERATION_GUIDE.md`): be gentle and
honest. Tell the user what a control does and, just as important, what it does
**not** do. Everything a user logs is a world-readable AT Protocol record on the
firehose; our surfaces control **discoverability and response**, never access.
There is one deliberate exception (reports), called out below.

## 1. Reports (private, to the app's moderators)

**Reports are the one sensitive artifact that is NOT a PDS record.** A PDS record
would be public on the firehose, exposing who reported whom and why, including to
the reported user. So a report is POSTed to the BFF backend and stored in a
**private** Supabase table that only the service role can read.

- Lexicon: none (intentionally; reports never touch the user's repo).
- **One sheet.** `screens/moderation/ReportSheet.jsx` is the only place a report
  is written. Anything opens it with `app/overlays.js#openReport(target)`; it is
  the app-wide `report` overlay drawn by `app/OverlayHost.jsx` (a sheet on a
  phone, a dialog from 1000px). The target is
  `{ type: 'account' | 'tracker' | 'entry' | 'comment' | 'challenge', did, uri?,
  collection?, handle?, name?, label?, noun? }` (`label` is the thing in words:
  a tracker's or challenge's name, an entry's reading, a reply's text; `noun:
  'note'` for a note on a challenge). `utils/moderation.js` builds its title
  ("Report Mira Okafor", "Report “Morning run”", "Report this check-in",
  "Report this reply", "Report this note", "Report this challenge"), the line
  that says which one ("Run 8.4 km · Mira Okafor", an account's handle,
  "100 km in November · made by Ana Ruiz"), and the subject it sends. A person
  is named one way everywhere in moderation (`personWords`: their name, else
  their handle, else "this account").
- **The sheet:** a reason (`spam | harassment | inappropriate | misleading |
  other`, `services/reportService.js#REPORT_REASONS`, one ChoiceCard each), an
  optional note (at most 1000 characters, two lines tall), Send (busy while it
  goes), and the one privacy sentence, a PrivacyNote with the eye-slash:
  reports go to the app's moderators, not to a public record, and nobody is
  told who reported them. The sentence sits in the sheet's head, under the
  line that says which one, so it never scrolls or is cut. Send without a
  reason says so beside the reasons (the group is marked invalid and
  described by it). A failure says why in ink with the alert icon, at the top
  of the body, and keeps everything chosen; a lapsed sign-in turns Send into
  Sign in (the same button, so focus stays) and keeps the reason and the note
  for that report until you are back (sessionStorage). Offline, Send is marked
  aria-disabled and the line says it needs a connection. Every state fits a
  390x844 phone whole; where the body holds more than it shows (the 1280x800
  dialog with a state's line, a shorter window), a fade and a hairline sit at
  its foot until it is scrolled to the end. While it holds a draft the overlay
  is busy, so an app update waits. `scripts/preview/shoot.mjs --report <mode>`
  shoots each answer the backend can give. Sent, the sheet thanks
  you and offers to block whoever it was too: that Block doesn't ask again
  (the line beside it says what a block does, the same words the confirm uses)
  and its toast carries Undo, which takes focus. Where there is nowhere to
  send reports (no backend URL, or a backend answering
  `503 { code: 'not_configured' }`), the sheet says reporting isn't available
  and still offers Block.
- **Never your own.** `utils/moderation.js#canReportTarget` refuses a target
  whose DID is the viewer's, and `screens/moderation/items.jsx#reportItem` (the
  Report item every More menu uses) leaves the item out then, when there is
  no backend (`reportingEnabled`), and when there is no viewer: a report is
  sent as you, so signed out (the public pages, P6.19) nothing offers it, and
  `app/OverlayHost.jsx` refuses the `report` overlay too.
- **Where Report is offered** (each a `⋯` More menu, ui/Menu):
  - a person: their profile's head (`screens/profile/Profile.jsx`);
  - a check-in: every entry on someone else's feed card, the lead first
    ("Report Run 8.4 km"; a card of one says "Report this check-in"), on
    Friends, a profile's Check-ins and the activity page
    (`screens/friends/FriendCard.jsx`);
  - a reply: each reply someone else wrote in a thread
    (`screens/friends/FeedThread.jsx`), and each note someone else left on a
    challenge (`screens/challenge/Notes.jsx`); both are `comment` reports;
  - a tracker: someone else's tracker page (`screens/tracker/RemoteTracker.jsx`,
    the hero's More), a tile on a profile's Trackers tab, and a tile on
    Discover (`screens/friends/Discover.jsx`);
  - a challenge someone else made (`screens/challenge/Challenge.jsx`, More).
- Backend: `backend/api/moderation/report.js` first checks there is somewhere
  to keep reports (no Supabase answers `503 { code: 'not_configured' }`, before
  the session check, which needs Supabase too), authenticates the session
  (`frontendSessionStore.validateWithDetails`), takes the reporter from it alone
  (the body names no reporter; `reporter_handle` stays empty rather than hold a
  handle the client made up), checks the body with `validateReport` (strict:
  the five subject types, the five reasons, a DID that looks like one, an
  at-uri whose repo and collection agree with the DID and collection sent,
  details at most 1000 characters, no account self-report), answers a repeat
  (the same subject and reason, still open, within a day) with the open report
  instead of storing it twice, caps one account at 20 reports an hour
  (`429 { code: 'rate_limited' }`), and inserts into `trackerapp_reports` with
  the **service-role** key. A missing table (`sql/021` not applied: `42P01`,
  `PGRST205`) also answers `not_configured`, so the sheet says reporting isn't
  available instead of asking for a retry that can't work. Routed via a
  `vercel.json` rewrite (`/moderation/report`). `scripts/check-moderation.mjs`
  checks the validator, the handler's answers (with stand-ins for the session
  store and Supabase), the words and the frontend/backend parity.
- Storage: `sql/021_moderation.sql`: `trackerapp_reports` has RLS **enabled
  with no permissive policy** and privileges revoked from `anon`/`authenticated`,
  so PostgREST never serves a row to a client. Moderators read the queue
  out-of-band (Supabase dashboard). Columns: `reporter_did`, `subject_type`
  (`account|tracker|entry|comment|challenge`; the column has no CHECK, so
  `comment` needed no migration), `subject_uri`, `subject_did`,
  `subject_collection`, `reason`, `details`, `status` (`open` by default).

An in-app owner review queue is deferred: building it means inventing an admin
gate (an `ADMIN_DIDS` env allowlist) that no existing backend endpoint needs.
Model it on `backend/api/stripe/status.js` if/when wanted.

## 2. Who can like and reply (engagement gates)

An **advisory** gate on each tracker, mirroring the `visibility` flag: it governs
who may like and reply to the tracker and its entries on this app's social
surfaces. It is **not encryption**; the records stay world-readable.

- Modes: `everyone` · `followers` (accounts that follow you) · `following`
  (accounts you follow) · `mutuals` (both) · `nobody`. The words are
  `utils/engagement.js#ENGAGEMENT_OPTIONS` ("Everyone", "Followers", "People
  you follow", "Mutuals", "No one").
- **A tracker carries its mode.** Other people's clients can't read your
  preferences, so a viewer applies the tracker's own `engagement` field, and a
  tracker without one is open to everyone
  (`utils/engagement.js#effectiveEngagement`). The account default
  (`preferences.defaultEngagement`) never reaches a viewer by itself: it is
  what a new tracker is stamped with (`trackerStore.createTracker`), what a
  tracker's settings mark as "your default", and what "Use it for all N
  trackers" stamps onto every tracker (`trackerStore.applyEngagementToAll`;
  space trackers are left out). The Settings sheet says exactly that ("New
  trackers start with this. Each tracker can change it in its own
  settings.") and how many trackers use something else now. The lexicon
  descriptions and `sql/021` say absent is everyone.
- **A gate applies from when it is set.** Likes and replies a tracker already
  has stay (they are records in other people's repos, and threads still show
  them), so the words never promise they go: "No new likes or replies", and a
  tracker's settings say "Likes and replies it already has stay." when a
  narrower mode is chosen. Your own like stays yours to take back: when the
  gate has closed since you liked something (you unfollowed, the owner
  narrowed who can respond), its button stays on the card and in the thread,
  and pressing it to unlike is never refused (`screens/friends/FriendCard.jsx`,
  `hooks/useThread.js`).
- **Settings stamp a real mode.** A tracker's Sharing section
  (`screens/tracker/settings/SharingSection.jsx`) and New tracker use the one
  control, `WhoFields#EngagementChoice`: the five modes with the account default
  marked ("Followers · your default"), shown and named as "Who can like and
  reply" (the visible words are its accessible name). Save writes the mode
  chosen (`engagementToSave`), never "inherit"; before P6.12 "Your default"
  saved `undefined`, which left a tracker open to everyone whatever the default
  said. A tracker in a space can't be liked or replied to and says so instead of
  the control. On a card or in a thread the line names where the entry is
  (`utils/friendsFeed.js#spaceEngageWords`, over `utils/groups.js#spacePlace`):
  "Likes and replies aren’t available in a private group yet." for a group
  made in the app, "…in a group yet." for an Open Social group, "…in your
  private space yet." for your own space, and "…in a private space yet." for
  someone else's. The card (`cardGate`) and the thread (`useThread`) both
  pass the viewer, so they say the same.
- Enforcement (pure `utils/engagement.js#canEngage`): the owner can always
  respond to their own tracker; `everyone` allows, `nobody` denies; `followers`
  uses the viewer-to-owner edge (known from the local follow store);
  `following`/`mutuals` need the owner-to-viewer edge, fetched from the AppView
  (`feedService.loadRelationship`), and **unknown denies** (fail-safe for a
  gate). The consumer promotes `engagement` to
  `trackerapp_tracker_records.engagement`; `feedService.enrichEntries` exposes it
  on feed items. A card or thread a viewer can't respond to drops like and
  reply for one line saying who can (`utils/friendsFeed.js#cardGate`,
  `hooks/useThread.js`); the AppView is the authoritative surface once the
  consumer deploys. With no viewer (signed out, a public page) `canEngage` is
  false whatever the mode, since a like or a reply is a record in your own
  repo: the card shows its likes as a figure (its replies too where the
  thread is open, else Replies only opens it to read) and says nothing
  about who can respond (`cardGate` and `useThread` give no reason).
- UI: a tracker's settings, Sharing; New tracker's who step; and the account
  default in Settings ("Who can like and reply", with "Use it for all N
  trackers").
- **Decided (owner, 2026-10-20).** D16 draws the You and Settings row as "Who
  can like and reply · People you follow" (`screens/settings/SettingsRows.jsx`,
  `utils/youSettings.js#engagementWord`), which on its own reads as
  account-wide, though the default only reaches new trackers. The row keeps
  D16's words with a line under it, "For new trackers"; the sheet behind it
  says the rest ("New trackers start with this…").

## 3. Account blocks

An **app-scoped** block. Like Bluesky's block, the record is public, but it is
NOT the network-wide Bluesky block and confers no protocol-level protection; it
hides each account's content from the other **on this app's surfaces only**.

- Lexicon: `to.atpota.tracker.block` (mirrors `follow`: `subject` = a DID,
  deterministic rkey per (blocker, subject), so re-block upserts and unblock
  deletes).
- Store: `trackerStore.blockUser/unblockUser/isBlocked/blockedDids`
  (offline-first, optimistic, clones of follow). Blocking someone you follow
  also drops the follow; the toast's Undo
  (`screens/moderation/block.js#blockWithUndo`) unblocks and puts the follow
  back. A `blocks` array rides the cache/outbox like `follows`.
- Consumer: indexes `to.atpota.tracker.block` into `trackerapp_block_records`
  (`subject` to `subject_did`). **No notify()**: a block never notifies the
  blockee.
- Enforcement lives at the **read surfaces**, in **both directions** (the
  consumer can't cross-reference blocks at ingest, and RLS is permissive by
  design). `feedService.loadBlockExclusion(viewer, extra, { localOutgoing })`
  is the one rule: the viewer's own blocks come from the store
  (`blockedDids()`), which is authoritative for them (a block tapped a moment
  ago counts, and so does an Unblock, before the AppView indexes either; an
  AppView row you wrote can be stale after an Unblock), and only the incoming
  half (`subject_did = viewer`) is read from the AppView. Every surface passes
  the store's list, with `localOutgoing` once the store's blocks are known
  (`hooks/useOwnRecords#ownBlockRead`; until then, after a failed first load,
  the AppView's rows of who you blocked count too): the global, following
  and profile feeds, engagement counts and threads, notifications, and the
  challenge surfaces (`hooks/useChallengeBlocks`: the public board, Starting
  soon, the leaderboard, the people picker, and Discover). A thread and a
  challenge's notes also drop someone the moment you block them from a
  reply's or note's More menu. A blocked pair never sees each other. Signed
  out there is no viewer, so no block applies: a public page shows what
  anyone can read off the network, likes and replies from blocked accounts
  included, and offers no Block.
- **A block check that fails fails closed** (owner, 2026-10-20). A read that
  leaves blocked accounts out can't say whom to leave out when its block read
  fails, so it fails too (`feedService` hands the failure to `onError`): the
  feeds, threads and notifications say they couldn't load instead of showing
  everyone. Someone else's profile (with its followers and following lists),
  tracker and check-in show nothing of theirs until the block read has
  answered (`hooks/useChallengeBlocks#useBlockedBy`), and when it fails they
  say they didn't load, with Try again. So an AppView outage hides other
  people's profiles, trackers and check-ins until it answers; an
  unconfigured (dark) AppView counts as an answer, so nothing changes until
  one is configured.
- UI: Block from a profile, a feed card, a reply, a note and someone else's
  tracker asks first (`screens/profile/Moderation.jsx#useModeration`); the report
  sheet's Block, once a report is sent (or where reporting isn't available),
  doesn't, with its line beside it. Every one of them shows the same words
  (`utils/moderation.js#blockWords`): what a block does, "you'll stop following
  them" only when you do, and that they aren't told but blocks are public
  records, as on Bluesky. Its toast's Undo takes focus when the block takes
  the button you pressed with it, stays while it holds focus or the pointer,
  and hands focus to the screen when it goes (`screens/moderation/block.js`).
  The profile of someone you blocked shows only that, with Unblock (as do
  their check-in's page and their tracker's page; a profile or tracker whose
  owner blocked you says it isn't available); Settings, **Blocked accounts**
  (`/settings/blocked`) lists them with Unblock, each with Undo.

## 4. Accounts their host takes down

The app takes no account down itself. An account's host or the relay can
take one down or suspend it, and its owner can deactivate or delete it. Each
of these reaches the consumer as an account event, and it purges every
row the account wrote from the AppView (`sql/025`'s
`trackerapp_purge_accounts`, called from `jetstream-consumer/src/accounts.js`):
its trackers, entries, folders, challenges and participants, replies,
follows, likes, blocks, progress and referral, and the notifications it
caused. So a taken-down account drops off every feed, count, thread,
leaderboard and level, and a block it made stops applying while it is gone
(its own content is gone with it). A deleted account also loses the
notifications it received and its check-in reminders.

Every status but deleted is remembered (`trackerapp_inactive_accounts`, service
role only), and an account that comes back is read back from its PDS, its
rows at their own time. Only a deactivated account is checked on a schedule
(every 6 hours, at its own PDS): a takedown or a suspension can be another
service's, and its PDS answering "active" wouldn't lift it, so a taken-down or
suspended account comes back only with its own event (or `node
src/backfill.js <did>`). Reminders follow the same signal on their own: the
send run asks the account's PDS (`com.atproto.sync.getRepoStatus`) and sends
nothing to a deactivated, taken-down or suspended account
(`docs/design/reminders.md`).

All of this runs in the consumer, so it waits on the consumer's deploy, like
the rest of cross-user enforcement.

## Honest limits

- Blocks and gates are **discoverability walls on this app's surfaces**, not
  encryption or network-wide moderation. A determined party can still read the
  raw, world-readable records off the firehose or the permissive AppView tables.
- Cross-user enforcement (incoming blocks, following/mutuals gates, engagement
  counts) is **authoritative only once the Jetstream consumer is deployed**;
  until then it degrades gracefully and the viewer's own blocks and local
  follow graph still work client-side.
- Reports are the sole off-firehose path and stay private in a
  service-role-only table.

## Deploy order

Apply `sql/021_moderation.sql` (all tables and columns) and
`sql/025_review_fixes.sql` **before** deploying the consumer. Without
`trackerapp_block_records` the consumer drops every block it sees (it asks
about the table again every minute); without the `engagement` column the
tracker rows wait in its buffer, and the oldest are dropped past
`MAX_BUFFERED_ROWS`; without `025` it drops the account purges (§4). Redeploy
the backend for the `comment` subject type, the `not_configured` answers, the
repeat and rate answers, and the session-only reporter.
