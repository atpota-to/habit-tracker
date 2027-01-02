# Moderation & safety

Moderation and safety for the app and its AppView. Four features:
**private reports**, **who can like and reply** (engagement gates) on trackers,
**account blocks**, and **what a moderator can do** about a report (§4, D-66).
Plan item P6.12 rebuilt the surfaces for the Concept D UI; this file says where
each part lives now.

Guiding stance (adapted from anisota's `MODERATION_GUIDE.md`): be gentle and
honest. Tell the user what a control does and, just as important, what it does
**not** do. Everything a user logs is a world-readable AT Protocol record on the
firehose; our surfaces control **discoverability and response**, never access.
There is one deliberate exception (reports), called out below.

A group on our own host is the other thing we do control: its address is under
`ethogram.app`, and what it may not be called is `docs/GROUPS.md`, "Names under
our domain".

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
  through the backend, in the app (§4); until that is turned on, in the
  Supabase dashboard. Columns: `reporter_did`, `subject_type`
  (`account|tracker|entry|comment|challenge`; the column has no CHECK, so
  `comment` needed no migration), `subject_uri`, `subject_did`,
  `subject_collection`, `reason`, `details`, `status` (`open` by default).
- **A report goes with whoever sent it.** When someone deletes their data
  (`sql/028`, `docs/design/account-deletion.md` §3.2), or their host says the
  account is gone, the reports they sent are deleted, open or not; the ones
  about them stay. So copy out what you need of a report before you act on it.
  Whether that is right is the owner's to say (§19 there).

The queue is in the app since D-66: §4.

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
  narrower mode is chosen.
- **Settings stamp a real mode.** A tracker's Sharing section
  (`screens/tracker/settings/SharingSection.jsx`) and New tracker use the one
  control, `WhoFields#EngagementChoice`: the five modes with the account default
  marked ("Followers · your default"), shown and named as "Who can like and
  reply" (the visible words are its accessible name). Save writes the mode
  chosen (`engagementToSave`), never "inherit"; before P6.12 "Your default"
  saved `undefined`, which left a tracker open to everyone whatever the default
  said. A tracker in a space can't be liked or replied to and says so instead of
  the control.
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
  account-wide, though the default only reaches new trackers. The row kept
  D16's words with a line under it, "For new trackers", and the sheet behind
  it said the rest ("New trackers start with this…").
- **Changed (owner, 2027-01-01).** A settings row is one line, so the line
  under the row is gone (spec §10.49). The sheet is where the scope is said,
  before its choices: "New trackers start with this. Each tracker can change
  it in its own settings."

## 3. Account blocks

An **app-scoped** block. Like Bluesky's block, the record is public, but it is
NOT the network-wide Bluesky block and confers no protocol-level protection; it
hides each account's content from the other **on this app's surfaces only**.

- Lexicon: `app.ethogram.block` (mirrors `follow`: `subject` = a DID,
  deterministic rkey per (blocker, subject), so re-block upserts and unblock
  deletes).
- Store: `trackerStore.blockUser/unblockUser/isBlocked/blockedDids`
  (offline-first, optimistic, clones of follow). Blocking someone you follow
  also drops the follow; the toast's Undo
  (`screens/moderation/block.js#blockWithUndo`) unblocks and puts the follow
  back. A `blocks` array rides the cache/outbox like `follows`.
- Consumer: indexes `app.ethogram.block` into `trackerapp_block_records`
  (`subject` to `subject_did`). **No notify()**: a block never notifies the
  blockee.
- **Bluesky blocks** count too for an account that says so (D-36,
  `sql/032`): the ones in its own repo, read live, never copied, and hidden in
  both directions like the rest. `trackerapp_block_edges` is both sources, one
  row a pair, and is what the reads ask. Unblocking such a person here keeps
  an exception in the public preferences record and leaves Bluesky's block
  alone; the toast says so. Blocks through a moderation list and mutes don't
  count, and neither does someone's Bluesky block while they haven't turned
  this on.
- Enforcement lives at the **read surfaces**, in **both directions** (the
  consumer can't cross-reference blocks at ingest, and RLS is permissive by
  design). `feedService.loadBlockExclusion(viewer, extra, { localOutgoing })`
  is the one rule: the viewer's own blocks come from the store
  (`blockedDids()`), which is authoritative for them (a block tapped a moment
  ago counts, and so does an Unblock, before the AppView indexes either; an
  AppView row you wrote can be stale after an Unblock), and only the incoming
  half (`subject_did = viewer`) is read from the AppView, and kept in memory
  for two minutes, so someone who blocks you while you are in the app can show
  here for that long (`feedService.blocks`, `utils/blockMemory.js`; a pull or a
  Try again asks at once). Nothing in a feed, a thread or a list of people
  from the index (Home's friends, a public board, Starting soon, the
  leaderboard, Discover, "You follow them on Bluesky", your followers), nor on
  a page about one person, shows while the answer is out or after one that
  failed. What names nobody (a count) and Bluesky's own people search go by
  the last answer. Every surface passes the store's list, with
  `localOutgoing` once the store's blocks are known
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
  everyone, and so do a public board, the leaderboard, Discover and your own
  followers; Starting soon and "You follow them on Bluesky" stay hidden.
  Someone else's profile (with its followers and following lists),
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

## 4. What a moderator can do (D-66)

Moderators read the reports in the app and act on them there, on the web and
in the iOS app. It runs on our own server and index, not a labeller: nothing
is published about anyone, and no other app sees what was done.

**Who is a moderator.** The accounts the backend's `MODERATOR_DIDS` names (DIDs,
separated by commas or spaces: `backend/lib/moderators.js`). The session check
says so (`/oauth/session`'s `capabilities.moderator`, `useAuth().moderator`),
which only decides what is drawn; `/moderation/review` looks the caller up in
the list on every call. A changed list goes live with a Redeploy of the
backend. A moderator can't be acted on (400 `protected`), and nobody acts on
their own.

**Three things, each undone the same way**, and a report can be dismissed:

| | What it does | What it leaves |
|---|---|---|
| **Hide for everyone** | One record (a check-in, a reply or a note, a tracker, a challenge) isn't shown to anyone else, and neither is what points at it: a hidden check-in's likes and replies, a hidden tracker's check-ins (and theirs) and the place of anyone counting a challenge with it, a hidden challenge's board, notes and participants. | The record itself, in its owner's repo and on the network. |
| **Keep off feeds** | An account's check-ins, trackers and challenges leave All, Following, Discover, Starting soon and the leaderboard. | Its profile, its trackers' pages and any link to them still open; its likes and replies show; it still counts on a challenge's board. |
| **Stop showing this account** | Nothing of the account is shown to anyone else, its pages say they aren't available, and neither is anything that points at a record of theirs, whoever wrote it: replies under their check-ins, likes on them, everyone's place in a challenge they made. | The account: they can still use the app, and their records are where they were. |
| **Dismiss** | Closes the reports about something, whatever it is (a record in a space, or another app's as feedback is, can be reported and can't be hidden: its reports are dismissed, and its account can still be acted on). | Everything. |

An account has one level at a time: a stop replaces a limit, and lifting it
doesn't bring the limit back. **A limit never lowers a stop**: asked for where
a stop stands, it does nothing and answers the stop (`already`), so two
moderators acting at once can't undo the stronger one by accident. Acting on
something closes the open reports about it (a hide closes that record's; a
limit or a stop closes the account's and its records'), and an undo made from
the toast opens them again. A press the server says was done already (by
another moderator, from another tab) says what stands and offers no Undo,
which would lift their action (`moderator.js#alreadyWords`).

**The person isn't told**, in this first pass: no notification, no line on
their own pages, and their own app reads their own records from their own
host, so it looks the same to them. `useModerated` never asks about the
viewer's own account nor a record of theirs (`moderator.js#probeKeys`), and a
list never drops the viewer's own items. **It is not undetectable**, and a
moderator should act knowing that: signed out, or from another account, they
would see their page say it isn't available; their follower count from the
index reads 0 while they are stopped, and they are missing from boards; and
the likes and replies other people left under something hidden stop showing
for them too, since those are read from the index. Every confirm ends "They
aren’t told." so a moderator knows.

**Where the controls are.** Every More menu that carries Report
(`screens/moderation/items.jsx#moderatorItems`, over
`utils/moderator.js#moderatorChoices`): Hide for everyone on a check-in (one
item per entry on a card of several, "Hide Run 8.4 km for everyone"), a reply,
a note, a tracker and a challenge; Keep off feeds and Stop showing this
account on a person, named on a menu that isn't their own page ("Keep Mira off
feeds"). A hide happens at once with Undo in its toast; the two account
actions ask first (`ModerateSheet.jsx`, an app overlay, `openModerate`). What
stands offers its undo in the same place (Show again, Put back in feeds, Show
this account again). A moderator's own action leaves their lists at once
(`moderator.js#itemsShown`, `trackersShown`).

**The Moderation page** (`/settings/moderation`, `screens/settings/Moderation.jsx`;
a row on Admin (D-71), drawn only for a moderator, its value the
count of open reports): **Reports**, the open ones grouped by what they are
about (a record by its address, an account by its DID), newest first, each
opening a sheet with every report's reason, sender and note, then Open, the
actions and Dismiss; **Hidden**, what stands now, accounts then records, each
with its undo; **Log**, every moderator's actions, newest first. Its one note:
"Only moderators see this page. Nobody is told they were reported, hidden or
kept off feeds." The model and every word are `utils/moderator.js` (pure;
`scripts/check-moderation.mjs`), the state `state/moderationStore.js` over
`services/moderationService.js`, in memory only, asking `mayWrite` before and
after each call.

**A taken-down page.** Someone else's tracker, check-in, challenge or profile
that is hidden or stopped says it isn't available, "It was hidden by a
moderator." (`screens/moderation/TakenDown.jsx`; a stopped profile shows no
name, face or handle). A moderator sees the same page with the button that
undoes it. A profile kept off feeds carries a "Kept off feeds" line for
moderators only.

**A challenge you joined that was taken down** is the one thing of someone
else's a person keeps a record about. Its row in Groups and challenges reads
"A challenge that isn’t shown", with nothing of the challenge drawn (its name
may be what was reported); Home's rail, the check-in summary and Friends'
strip leave it out; and its page gives whoever joined it Remove it from your
list (`hooks/useModerated.js#useTakenDown`, `Challenge.jsx#OffYourList`).

### The server

- `backend/api/moderation/review.js` (`/moderation/review`, a `vercel.json`
  rewrite). GET answers `{ reports, standing, log, excerpts }`: the open
  reports (up to 500), what stands, the newest 200 actions, and a line of each
  record the queue names, read from the index with the service key (so hidden
  ones too). POST takes `{ action: 'hide' | 'limit' | 'stop' | 'dismiss',
  subject: { type, did, uri? }, note? }` or `{ action: 'lift', id, reopen? }`
  and answers `{ action, already }`. 401 signed out, 403 `not_moderator`, 400
  `invalid` or `protected`, 404 `not_found` (already undone), 503
  `not_configured` (no Supabase, or `sql/038` not applied). With no
  `MODERATOR_DIDS` everyone gets the 403. The actor is the session's DID,
  never the body's.
- `sql/038_moderation_actions.sql`. `trackerapp_moderation_actions` is one row
  per action, private as the reports are (RLS on, no policy, revoked from
  `anon` and `authenticated`); what stands is a row whose `lifted_at` is null.
  `trackerapp_moderate` and `trackerapp_moderation_lift` are the only writers
  (service role; each takes a lock per subject, so two moderators acting at
  once make one row). `trackerapp_reports` gains `action_id`.

### Where it is enforced

In the index, so every client honours it with no change, a build from before
this work included:

- **A hide and a stop** are in the read rules of the index's own tables (the
  "Public read access" policy on sixteen tables, `sql/038` §4, one rule for
  all of them): a row isn't served to anyone but the server when it is a
  stopped account's, when it is a hidden record, or when it **points at** a
  hidden record or at any record of a stopped account (its tracker, its
  challenge, its subject). A hidden tracker's check-ins count as hidden
  themselves, so what points at them goes too. The tables are the records
  (trackers, entries, challenges, participants, folders, replies, likes,
  follows, blocks, referrals, progress, group declarations), Bluesky's
  follows and blocks and the setting that counts them, and notifications. The
  rules see the list through three functions in **`trackerapp_private`**, a
  schema the API doesn't expose, so nobody can ask for the whole list. **Never
  add `trackerapp_private` to the project's "Exposed schemas".** Every view
  over those tables runs as its caller (`security_invoker`; 038 sets it on
  `trackerapp_referrals`, the last that didn't), so the views honour the
  rules too.
- **A challenge's board** is a materialized view, which no read rule reaches,
  so 038 **closes it to the app's key** and the board is read only through
  `trackerapp_challenge_standings`: the one view that runs as its owner
  (Supabase's advisor will flag it; it is meant), which filters every row by
  the same rules and adds none. It shows the board's columns as they were
  when it was made, `sql/036`'s `measure` among them (D-57: a challenge of
  any kind asks for that column, through this view). `check-moderation-sql` fails if anything else
  the app's key can read is neither under a rule nor a view that runs as its
  caller.
- **Kept off feeds** can't be a read rule (the rows must still open by a
  link), so it is in the views the feeds read: `trackerapp_feed_entries`,
  `trackerapp_tracker_discovery`, `trackerapp_challenge_discovery` and
  `trackerapp_xp_leaderboard` leave those accounts out; a profile reads
  `trackerapp_profile_entries` and `trackerapp_profile_trackers`, which keep
  them, and a challenge's board reads `trackerapp_challenge_standings`. The
  apps ask the new view first and the older name where the index has no
  `sql/038` yet (`services/views.js#onView`; a view found missing is asked
  for again five minutes on, and at once where the older name starts refusing
  the app's key, so an app left open picks the migration up without a
  reload). A build from before this work reads a profile's tabs from the
  feeds' views, so there a limited account's tabs are empty until the build
  is replaced; and it reads the board by its older name, which 038 closes, so
  there a challenge's board says it didn't load until the build is replaced
  (Deploy order, below).
- **A page read straight from an account's host** (a tracker's page, a
  check-in's, a challenge's, a profile) asks `trackerapp_moderated(p_dids,
  p_uris)` first (`hooks/useModerated.js`): which of the accounts named aren't
  shown, which of the records named are hidden. It answers only what it is
  asked, never the list, never "kept off feeds", at most 200 of each. A failed
  read is never read as "nothing is hidden": the page waits, or says it didn't
  load with Try again. Answers are kept ten minutes; a moderator's own action
  is laid over them at once, and anything of that account is asked about
  again. The index knows an account by its DID and a record by
  `at://<did>/…`, so a page must ask by those: the two short addresses
  (`/challenge/…`, `/activity/…`) resolve a handle before the screen reads
  (`app/RecordRoute.jsx#ShortRecordRoute`), and a page given a handle holds
  rather than ask a question whose answer is always "not hidden"
  (`moderator.js#probeKeys`). The lists of challenges you joined ask too
  (`useTakenDown`); there alone an answer that didn't come keeps the row,
  since its page asks again before it draws. An index from before 038 has no
  probe, and is asked again five minutes on.
- **The email digest** (`backend/lib/email-runs.js#moderatedFor`) reads
  notifications with the server's key, which the rules don't bind, so it asks
  the same probe about each one's actor and records and leaves out what was
  taken down; a probe that fails fails the run, which is tried again.
- **Link previews** ask the same question (`og/read.js#standing`), and a page
  that is taken down gets the app's own card, byte for byte, as a private one
  does. An index that doesn't answer gets the app's own card too, asked again
  in a minute (`docs/OG.md`).

### When an account is deleted

The subject's: what was lifted and what was dismissed goes. **What still
stands is kept** (a hide, a limit or a stop), as the DID, the action, the
record's address for a hide, who took it and when, with its note and its
count of reports cleared: Delete my data can be run keeping the records
(`recordsKept`, when the host can't be reached), and otherwise the account
can come back, so dropping it would let a person lift a moderator's action
themselves. The privacy policy says so. A moderator's: their name on the actions they took
becomes `deleted` and the actions stand. The reports an action answered are
kept only as counts by reason, never who sent them or what they wrote
(`docs/design/account-deletion.md` §3.2; `backend/scripts/account-tables.mjs`).

### Checked

`backend/scripts/check-moderation-sql.mjs` runs `sql/038` on a real Postgres
(PGlite) over `010` to `037`, as the roles and default grants Supabase has:
the read rules table by table, what points at what, the views, the board
closed to the app's key, the probe, both functions, a limit over a stop, a
deletion, and that everything the app's key can read is accounted for.
`backend/scripts/check-moderation.mjs` runs the endpoint over fakes, and
`scripts/check-oauth-scopes.mjs` the digest. `scripts/check-moderation.mjs`
holds the app's model, its words, what a page asks the index, the
five-minute memory and the harness's fakes to the SQL. Preview: `--moderator`,
`--moderated <marks>` (`scripts/preview/README.md`). An independent review of
the first build found ten faults (a board readable around the rules, handle
addresses that skipped the probe, the digest, a deletion that lifted hides,
what pointed at hidden things, four tables and a view missed, reports that
couldn't be dismissed, a limit lowering a stop); each is mended and held by a
check, but two findings are accepted and listed under Honest limits. It is on
in production since 2027-01-02, and each action was tried there in a
transaction that was rolled back (`docs/SETUP.md` §9b); no moderator has used
the controls on a real record yet.

### Feedback

The feedback board (D-61, `docs/FEEDBACK.md`) reports through the same
private sheet, so a report about a piece of feedback or a reply to one is in
this queue. Its record is userinput.app's (`app.userinput.discussion`,
`app.userinput.reply`), in its author's repo, and the index never holds
another app's record, so a hide in the index would be written down and do
nothing. So:

- **Only one of this app's own records can be hidden.** The app doesn't
  offer Hide for everyone for anything else (`utils/moderator.js#canHide`,
  `canModerateTarget`, by the address's own collection, never the report's
  word for it), and the endpoint refuses one with 400 `not_indexed`
  (`review.js#validateAct`, `lib/scopes.js#isAppCollection`).
- **Its reports can be dismissed and its account acted on**, as for a
  record in a space.
- **The queue says what it is** ("Feedback by …", "Feedback reply by …"),
  the sheet says "To hide it, use the feedback board’s own Hide." and opens
  the feedback (a reply opens the board: a reply doesn't say which feedback
  it is under).
- **Who hides feedback is the board's own list**: its owner and the
  moderators the owner named there, not `MODERATOR_DIDS`. Someone on both
  lists does it from the feedback's More.

### Not built

Telling the person, and an appeal. A note shown to other moderators beside an
action (the endpoint takes `note`; no screen writes one). Acting on a group or
anything in a space (the index holds none of it; a group's host has its own
tools). Labels other apps could read (that is a labeller, Ozone: a later
choice). A count on the You tab or a push for a new report. The Moderation
page in Search and commands (D-49, which reached `main` while this was
built): a moderator gets there from Settings.

## Honest limits

- Blocks and gates are **discoverability walls on this app's surfaces**, not
  encryption or network-wide moderation. A determined party can still read the
  raw, world-readable records off the firehose or the permissive AppView tables.
- Cross-user enforcement (incoming blocks, following/mutuals gates, engagement
  counts) is **authoritative only once the Jetstream consumer is deployed**;
  until then it degrades gracefully and the viewer's own blocks and local
  follow graph still work client-side.
- Reports are the sole off-firehose path and stay private in a
  service-role-only table, and so does what moderators did about them.
- A hide, a limit and a stop are **walls on this app's surfaces** too. The
  records stay in their owner's repo, on the network and in every other app
  that reads them. They hold on anything that reads our index with a public
  key; a hidden record's page in the app is also refused because the app asks
  first, which a different client reading the host directly would not.
- **"Kept off feeds" can be worked out** by anyone who reads the index
  directly: an account whose rows are in the profile's view and not in the
  feeds' view is limited. The probe never says it, and no screen does, but it
  is not a secret the index keeps. A stop and a hide are answered by the
  probe to whoever asks about that account or record, by design: a page has
  to know.
- **Other people's XP can read a little lower to others** while a hide or a
  stop stands. The levels view counts rows its caller can read, so a like or
  a follow that points at something taken down isn't counted for anyone but
  its author, whose own device counts their own records. It comes back when
  the action is lifted. The alternative, a levels view that runs as its
  owner, would put a second view outside the rules.
- **The moderated person can tell**, if they look (§4, "The person isn't
  told").

## Deploy order

Apply `sql/021_moderation.sql` (all tables/columns) **before** redeploying the
consumer: `db.js` treats a missing table/column as a real error, so a block
upsert or the `engagement` promotion would fail otherwise. `sql/032` goes in
before the consumer that indexes Bluesky's blocks (`docs/SETUP.md` §6). Redeploy the backend
for the `comment` subject type, the `not_configured` answers, the repeat and
rate answers, and the session-only reporter.

§4 is on since 2027-01-02. Its order is the other way round from `021`'s: **deploy the backend
and the web app that know `sql/038` first, then apply it**, then set
`MODERATOR_DIDS` on the backend and Redeploy it (`docs/SETUP.md` §9b). Until
the SQL is in, the endpoint answers `not_configured`, the apps read the older
views and nothing is hidden, so deploying first changes nothing for anyone.
Applied first, a build from before this work could no longer read a
challenge's board, which 038 closes to the app's key. After any re-run of an
older migration that `sql/038`'s header names, run `038` again. `020`,
`022`, `025` and `036` make the board again, readable around the rules: once
`038` is in their `DROP` is refused while `trackerapp_challenge_standings`
stands on the board, so nothing changes until that view is dropped, the
older file run, and `038` run again (`scripts/check-challenge-board.mjs`
does exactly that). After `038`, run `sql/041` again.
