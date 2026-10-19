# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project overview

A social habit / goal / general-data tracker on the **AT Protocol** (working
title — no final name/theme yet). Users track data saved to their own PDS as
custom `to.atpota.tracker.*` lexicon records; an AppView (Supabase + a firehose
consumer) will power social features (follow, challenges, public accountability).

Tech: React 18 + Vite PWA frontend (this repo root), a confidential-OAuth **BFF
backend** (`backend/`), a **Jetstream consumer** (`jetstream-consumer/`), and
Supabase. Patterns are adapted from the sibling apps `anisota` (frontend) and
`anisota-cocoon` (BFF backend).

## Redesign in progress (read first)

The UI is being replaced. The new design, **Concept D** (a working name: a
daily check-in, four places: Home · Trackers · Friends · You), is specified in
`docs/design/`:

- `docs/design/spec.md`: the binding contract for all new UI (tokens,
  components, layout, screens, copy, accessibility).
- `docs/design/plan.md`: the phased build plan with checkboxes. Pick the next
  unchecked item, tick it and log the session in the same PR.
- `docs/design/decisions.md`: open product questions; ask the owner rather
  than guessing an open one.
- `docs/design/artboards/*.dc.html` and `png/`: the reference artboards.

**Multitrack is now legacy.** Everything below that describes Multitrack
(`docs/multitrack.md`, `src/components/mt/`, `src/styles/main/`,
`public/theme.css`, the dock, the timeline engine, the "MULTITRACK" parts of
Status) describes the UI being replaced. There are no users yet, so it is a
hard swap (decision D-7): the new shell replaces the old root and the legacy UI
is deleted in the same PR (plan P2.11), with no switch and no parallel tree.
Until then, don't extend Multitrack and never import it into the new UI. The
data layer (lexicons, `src/state/`, `src/services/`, the pure `src/utils/`,
backend, consumer, SQL) carries over and stays authoritative.

## Repository layout

- `lexicons/` — `to.atpota.tracker.*` record schemas (the data model; source of truth),
  plus the two `"type": "space"` declarations (`…personal`, `…group`) for atproto Spaces.
- `src/` — React app: `components/` (incl. `components/mt/` — the Multitrack primitive library every screen is built from, with the timeline engine in `mt/timeline/` and the Log engine in `mt/log/`; nothing in `mt/` imports from state or services), `components/landing/` (the logged-out page's pieces), `hooks/useAuth.js`, `hooks/useChrome.js`, `services/`, `utils/` (incl. the pure `utils/timeline.js`, `utils/labels.js` and `utils/landingSample.js`, the landing page's sample week), `state/` (incl. `chromeStore.js` and `timelineStore.js`), `styles/main/*.css` (the 12 Multitrack partials, one owner each — see `docs/multitrack.md` §K).
- `oauth-client-backend.js` — frontend BFF OAuth client (routes XRPC through `backend/`).
- `backend/` — confidential OAuth client (`@atproto/oauth-client-node`): `api/oauth/*`, `lib/`. Its own Vercel project.
- `jetstream-consumer/` — firehose → Supabase worker (registry-driven). Not Vercel; long-running host. Deploy in the social phase.
- `sql/` — Supabase migrations: `001`/`002` (BFF session tables, required for auth), `010` (AppView tables). All objects live in a dedicated **`trackerapp` Postgres schema** (see Conventions).
- `scripts/` — `build-main-css.js` (concat `src/styles/main/*.css` → `public/main.css`), `validate-lexicons.js`, `check-timeline.mjs` (asserts the timeline/log engine's pure functions and the landing page's sample week), `preview/` (the headless preview harness: `shoot.mjs` boots the app against a fake BFF with fixture data and screenshots any route or sheet at phone and desktop sizes, or the logged-out landing page with `--logged-out`; `fixture.mjs` is the sample account; `fetch-fonts.mjs` caches the web fonts so shots show the real type; `README.md` has the targets and flags).
- `docs/design/` — the new design (Concept D): `spec.md` (binding for new UI), `plan.md` (build plan, checkboxes), `decisions.md` (open questions), `artboards/` (reference `.dc.html` + `png/` renders). `scripts/design/shoot-artboards.mjs` renders the artboards to PNG.
- `public/theme.css` — LEGACY (Multitrack, until cutover). The Multitrack tokens: paper/ink/dim/rule/grid (`--pa`/`--tx`/`--dim`/`--hr`/`--grid`), the press wash, the scrim, the record dot (`--rec`), `--neg`, the seven tape labels (`--label-brick` … `--label-grey`), two type families (`--font-sans` Archivo, `--font-narrow` Archivo Narrow) and the type, size and motion scales; nothing else lives there. `docs/multitrack.md` — the legacy design contract (binding only for fixes to the shipped Multitrack UI); `docs/multitrack/artboards/*.dc.html` — its reference artboards; `docs/grain.md`, `docs/grain-rig.html` and `docs/observatory.md` — RETIRED, historical only. `docs/SETUP.md` — deploy/config; `docs/SPACES.md` — atproto Spaces (private data).

## Commands

- `npm run dev` — build CSS then start Vite (:3000).
- `npm run build` — build CSS then `vite build`.
- `npm run lint:lexicons` — sanity-check the lexicon JSON (record lexicons and the two space declarations).
- `node scripts/check-timeline.mjs` — a few hundred assertions over `utils/timeline.js` (windows, marks per substrate, the Log, the ledger). Run it after touching the engine.
- `node scripts/preview/shoot.mjs / /log /feed --size both` — screenshot screens with fixture data (`scripts/preview/README.md`: targets like `detail:Run`, `--click`/`--type`/`--press` steps, `--tag`, `--theme dark`, `--out`; `/ --logged-out` shoots the landing page). Run `node scripts/preview/fetch-fonts.mjs` once first so the type is real.
- Backend: `cd backend && npm install`; deploy as a separate Vercel project (Root Directory = `backend/`).

- `node scripts/design/shoot-artboards.mjs [regex] [--out dir]` — render the Concept D reference artboards (`docs/design/artboards/`) to PNG (default `scripts/design/out/`; needs network for the web fonts).

There is no test suite or linter configured beyond those scripts; a screen is checked by shooting it and reading the PNG against its artboard.

## AT Protocol model (read before touching auth/data code)

handle → DID (`com.atproto.identity.resolveHandle`) → DID doc (did:plc via the
PLC directory; did:web via `.well-known/did.json`) → PDS endpoint (`#atproto_pds`).
Writes go to the user's PDS via `com.atproto.repo.*`. Personal reads come from the
PDS; aggregated social reads will come from the Supabase AppView.

- **Auth = BFF.** The browser never holds OAuth tokens. `oauth-client-backend.js`
  talks to `backend/` (`/oauth/login`, `/oauth/callback`, `/oauth/session`,
  `/oauth/proxy` with `X-XRPC-Method`, `/oauth/upload-blob`). All feature code uses
  `oauthClient.agent.com.atproto.repo.*` so the auth backend is swappable.
- **Identity** is user-configurable — never hardcode `plc.directory` or the AppView;
  go through `src/utils/plcDirectoryService.js` / `appViewService.js`.

## Tracker data model (substrate × input method × goal)

Trackers were recut from five "kinds" (habit/target/average/project/logbook) into a
**two-axis model**. Read `docs/tracker-framework.md` (design rationale) and
`docs/tracker-framework-build-spec.md` (the definitive implementation contract —
resolved decisions R1–R16, final API, file ownership) before touching any
tracker/entry/goal code.

- **Substrate** — what an entry fundamentally *is*; the tracker "type", each with its
  own collection. Five: **`number`** (`to.atpota.tracker.number`, absorbs the old
  habit/target/average), **`time`** (`to.atpota.tracker.time`, start/stop-clock
  sessions bucketed by category), **`list`** (`to.atpota.tracker.list`, absorbs
  logbook + adds a Choice/vocabulary mode), **`dataset`** (`to.atpota.tracker.dataset`,
  NEW — typed multi-field rows via `#field`/`#rollup`), and **`project`** (unchanged,
  now with optional linked milestones).
- **Input method** — a UX affordance *over* a substrate, never a separate type:
  number = toggle/counter/value/rating; time = clock; list = note/composer/choice;
  dataset = form. Count-vs-measure is just an input method. `src/constants/kinds.js`
  (filename kept by design) exports `SUBSTRATE_META`/`SUBSTRATE_ORDER`/`INPUT_METHODS`/
  `GOALS_FOR_INPUT` and the predicates (`substrateOf`/`inputMethodOf`/`goalOf`/
  `usesDayRkey`/`usesTidRkey`/`isConnectable`/`isChallengeEligible`). The in-memory
  field is **`tracker.substrate`** (was `tracker.kind`); the `entry` lexicon field is
  still named `trackerKind` but its value is now the substrate string
  (`number`/`time`/`list`/`dataset`).
- **Goal** — an *optional* embedded `goal` object (shared `#goal`/`#cadence` def,
  byte-identical across number/time/list/dataset), editable anytime. Types: **none** (absent)
  / **streak** / **reach** / **range** / **limit**. Target, Total, and Average are all
  `reach` with a different `aggregation` (latest/sum/mean). Goal status is **derived,
  never stored** via the pure `src/utils/goals.js#deriveGoalStatus`; the no-goal
  sentinel returns `met:null` (never `true`), so open and linked trackers never read as
  complete.

The old habit/target/average/logbook lexicons are **deleted**. New migration is
`sql/019_substrate_recut.sql`; the consumer registry and MCP server
(`log_note`→list, new `log_row`→dataset) move to the four substrate collections.

## Conventions

- **Design (new UI):** read `docs/design/spec.md` and `docs/design/plan.md`
  before writing any new-UI JSX or CSS, and the artboard for the screen you are
  on. Never hardcode a hex: tokens per spec §3. A tracker's colour is still its
  `color` field (the same label ids), resolved through `utils/labels.js#labelOf`.
- **Design (legacy UI, until cutover):** the shipped visual identity is
  **MULTITRACK**. For fixes to it, read `docs/multitrack.md`
  (the binding contract: tokens, the closed `mt-*` class vocabulary, the
  primitive signatures, the screens, what is banned) BEFORE touching any
  stylesheet or writing any JSX, and the governing artboard in
  `docs/multitrack/artboards/` for the screen you are on. Never hardcode a hex:
  the tokens live in `public/theme.css`; a track's colour is one of six tape
  labels stored in its existing `color` field and resolved through
  `utils/labels.js` (`labelOf`/`labelVar`/`tintFor`), applied as `data-label` on
  a swatch, a mark or a clip — never on text, never on chrome. There is no
  accent, no success green and no failure red; the only red is the record dot
  on a running clock. Verify a screen with the preview harness, not by eye.
- **Lexicon namespace** is centralized in `TRACKER_COLLECTIONS` (`src/services/trackerService.js`
  — now `number`/`time`/`list`/`dataset`/`project`/`entry` + the social/UI collections),
  the consumer registry (`jetstream-consumer/src/collections.js`), the MCP server
  (`mcp/src/rkey.js`), and the SQL `collection` filters. Renaming `to.atpota.tracker.*`
  later touches only those places. (The backend OAuth scope is currently the blanket
  `atproto transition:generic` — nothing to touch there until granular `repo:<nsid>`
  scopes are adopted; see `backend/lib/config.js`.)
- **Supabase schema:** all tracker DB objects live in a dedicated **`trackerapp`
  Postgres schema** (object names keep the `trackerapp_` prefix; the project is
  shared with Anisota in `public` and the aturi app in `aturi`). Every Supabase
  client sets `db: { schema: 'trackerapp' }` (backend `lib/supabase.js`, consumer
  `src/db.js`, frontend `src/services/supabase.js`), so `.from('trackerapp_*')` /
  `.rpc('trackerapp_*')` resolve there. The schema must be added to the project's
  API "Exposed schemas" for PostgREST to serve it (a dashboard step, not SQL).
- **Numbers** are scaled integers (`utils/scale.js`); ATProto has no float type.
- **Entries.** `number` entries upsert one datapoint/day via the deterministic per-day
  rkey (`utils/tid.js#deterministicEntryRkey`). **`time`, `list`, and `dataset` are the
  exception:** they append with fresh TID rkeys (many per day) — a `time` session carries
  `value` = duration in whole seconds (scale 0, a REAL value that sums cleanly) plus
  `startedAt`/`endedAt` and its category in `choice`, a `list` entry carries
  `value:1`, a `dataset` entry OMITS `value` and carries `fields[]` (a phantom `value:1`
  would corrupt `SUM(value)` leaderboard/leveling math). The `entry` lexicon gained
  optional `choice` (Choice mode + time categories), `fields[]` (dataset rows), and
  `startedAt`/`endedAt` (time sessions).
- **Project milestone edits** go through the serialized write-chain in
  `trackerService.mutateProject` (read-merge-write `putRecord`). A milestone may carry a
  `trackerUri` linking a goal-carrying tracker; linked completion is **derived, never
  stored** (the `stripLinkedDone` chokepoint keeps `done` off linked rows) and
  auto-completes when the linked goal is met, with a broken-link state when the target is
  missing/goalless.

## Privacy

All PDS records are world-readable and on the firehose. `visibility:'unlisted'` only
keeps a tracker off this app's **broadcast surfaces** (the global activity feed and
public profiles) — it is **not** encryption. The consumer ingests **all** records
into the AppView; `visibility` is a *discoverability* flag applied at the surface
(feed/profile queries filter `visibility='public'`), while social contexts a user
opts into (challenges, shared trackers) and their own views read regardless. AppView
reads are permissive (the data is already public on the firehose). Some contexts
(joining a challenge, sharing a tracker) imply sharing, so those flows shouldn't
offer 'unlisted'. Surface this honestly in user-facing copy.

**The one exception is a space** (atproto Spaces / permissioned data — see below
and `docs/SPACES.md`): a record written to a permissioned repo is genuinely off
the firehose, so no relay, AppView or other app crawls it. It is still **access
control, not encryption** — the PDS and every app a member signs in to read it in
clear — so the honesty rule gets *stricter* there, not looser. Never call a space
encrypted or private-from-your-host; `SPACE_COPY.notEncrypted` is the one
sentence every surface offering a space must show.

## Frontend state & offline

- `src/state/trackerStore.js` is the optimistic, **offline-first** store: mutations
  update local state instantly, persist a localStorage snapshot (instant cold
  paint), and enqueue a durable op in the IndexedDB **outbox** (`src/state/outbox.js`).
  A background flush drains the outbox to the PDS when online; offline changes
  sync on reconnect (`resync` = flush then load). Only permanent (4xx) writes are
  dropped (then we reload to reconcile) — transient/offline failures stay queued.
- Outbox ops are keyed `did::collection::rkey`, so repeated edits to one record
  coalesce (last-write-wins). `src/state/syncStore.js` drives the offline/syncing
  words the shell puts in the top bar's right slot (`mt/Status`, which renders
  nothing when synced).
- **Installable PWA:** `vite-plugin-pwa` (manifest + icons in `public/pwa-*.png`,
  Workbox SW with `navigateFallback` for offline launch). The app shell is
  precached; data comes from the IndexedDB/localStorage caches offline.
- **Thumb-first** (legacy Multitrack UI; the new UI's layout is spec §4): the dock's action row (`--act-h`, 72px) is the transport —
  `Record`/`Stop 0:42` and `+ Mark` — and every page's single primary action
  (a wizard's Next, a composer's Save, a solo's mechanic, the delete confirm)
  sits in that same row, under the thumb; `+ Track` is the last word of the
  dock's word row; on a phone a page's way out (`‹ Back`, `Cancel`) shares
  the action row with its primary (the page bar: `‹ Run … Done`) or, when
  the page has step words or bar words, sits in a page row under it, so the
  bar only names the page; a short page sits against the dock (the default,
  `align="bottom"`); the keyboard lifts the dock (`--kb`); the row you read
  is the row you touch (a `Scrub`, a `Tapper`, a `Hold`, a `Jot`, a row of
  `Words`), never a widget.
- **Copy earns its place** (`docs/multitrack.md` §I; the new UI's copy rules are spec §7 and keep this idea): a note under a row, a
  section note or a lede stays only when it changes what you do — a lock and
  its reason, a consequence the control cannot show (an irreversible count,
  the honest public-record sentence once per screen, `notEncrypted` beside a
  space), or a reading (a count, a scope, a handle). Never explain the design
  to the user ("every setting is a row", "colour names the track"), restate
  the row, reassure about internals, or cross-reference another screen. And
  **one fact, one place**: a figure the head carries is never repeated by a
  row, a note, the spec line or a percentage elsewhere on the screen.

## Status

Done: lexicons + scaffold + BFF auth + Supabase schema + Jetstream consumer
(authored) + a polished, optimistic, offline-first PWA UI rebuilt on
**Multitrack**. Tabs: **Tracks · Sessions · Charts · Leagues · You** (the keys
`trackers`/`feed`/`insights`/`challenges`/`profile` and their routes are
unchanged; only the words are). The shell renders one top bar and, on phone,
one dock; a screen declares its title, toggle words, action row and zoom row
through `hooks/useChrome.js` (`state/chromeStore.js`). Notifications, Settings
and the Day/Night paper choice are the first three rows of **You** — there is
no bell, cog or theme toggle in the chrome. The dock's action row is the
**transport** (`Record` arms the last-used time track and starts its clock;
`Stop 0:42` while one runs) plus **`+ Mark`**, which opens the Mark page (the
old Quick Log: one row per track with its mechanic inline); creating a track is
the `+ Track` word at the right end of the dock's word row on a phone (the
boxed word in the desk foot on desktop). Trackers can still carry an **emoji glyph**
(stored in `icon`, chosen with the dependency-free `EmojiPicker`), but it renders
only in a solo's head at 14px, never in a lane, a line or a tab; they can be
organized into **folders** (`to.atpota.tracker.folder`, embedded member
AT-URIs), drawn on the home multitrack as 24px caps dividers with a filter word
row. **Challenges**
(`…challenge` + `…challengeParticipant`) are **goal-driven and all-substrate**: a
challenge embeds a `substrate`, the shared `#goal` object, and a cloneable
`template` (metric config); the leaderboard ranks by progress toward that goal,
derived by the same `utils/goals.js#deriveGoalStatus` engine trackers use (number
reach/streak/…, list, dataset field/rollup, project = milestone completion). The
retired `metric`/`rule`/`targetValue` model is gone; `isChallengeEligible` now
allows number/list/dataset/project. `CreateChallengeSheet` is a two-entry-point
wizard — **from a tracker** (captures its substrate/config/goal as the template)
or **from scratch** (the preset grid + config fragments + `GoalPicker`). Joining
is **clone-first** (`joinChallengeByClone` clones the template into a fresh public
tracker carrying the challenge goal, so everyone competes on an identical metric)
with **bind-an-existing** as a fallback; `challengeSelfProgress` derives each
participant's own standing on-device. Invite people via a **Bluesky handle
typeahead** (`app.bsky.actor.searchActorsTypeahead` straight off the public
AppView) building an advisory `allowlist` of DIDs. The cross-user leaderboard SQL
(`sql/020`) is goal-driven for the SUM-feasible substrates (number/list); dataset/
project and range/limit ordering are on-device self-progress until a later
migration, and the whole board stays dark until the consumer deploys.
**Comments** (`…comment`) +
**notifications** are authored end-to-end: the consumer's `notify()` hooks derive
`trackerapp_notifications` rows (challenge invites/joins, comment replies) read by
the **You** screen's `Notifications · n ›` row + `NotificationsSheet` (lines grouped by day). **Settings** (handedness, theme, color scheme, bottom-tab order) sync across
devices via a singleton `to.atpota.tracker.preferences` record (rkey `self`):
local storage is the pre-paint cache, the record is the source of truth on sign-in
(`trackerStore.savePreferences` writes through the offline-first outbox;
`SettingsSync` applies the loaded record to the DOM). It's a personal UI record —
the consumer ignores it. The **Mark** rows honor the handedness setting too.
The **bottom tab bar** order (`preferences.navOrder`) is reorderable in Settings
(`NavOrderEditor`, a `Reorder` word then drag) and **adapts to
handedness**: the order is stored in a right-hand frame and mirrored for left
hand (`utils/navConfig.js` — `displayOrder`/`toCanonical`), and the dock's
transport row mirrors to the reachable side via `[data-hand]` CSS. Right-hand
default order: Charts · Leagues · Sessions · You · Tracks (home tab under the
right thumb).

**Social graph + Feed** (`sql/014`): the **Sessions** tab (`FeedView`, route `/feed`) shows a **Global**
timeline of everyone's public entries, a **Following** timeline scoped to
accounts you follow, read from the AppView (`services/feedService.js`), and a
**Discover** scope (`DiscoverView` — public trackers other people made,
saveable in one tap; it moved here from the home screen, which no longer has a
Mine/Discover switch). **Follows**
(`…follow`, subject = a DID) and **likes** (`…like`, subject = a durable AT-URI +
denormalized `subjectDid`/`subjectCollection`) are new custom lexicons written to
your own repo with a deterministic rkey (one per target → toggles cleanly);
**replies reuse the `…comment` lexicon** with `subjectCollection = …entry`. Activity
cards carry like/reply/follow; `ActivityDetailSheet` is the like+reply thread. The
consumer indexes both new collections into `trackerapp_follow_records` /
`trackerapp_like_records` and derives `follow` + `like` notifications. Your own
follows/likes live in the offline-first store for instant, optimistic state.

**Auto-tracking (connected lexicons)**: a **`number`** tracker (connections are
Number-substrate-only for v1) can pull its data
from **another AT Protocol collection in the user's own PDS** instead of manual
logs — e.g. connect `app.bsky.feed.post` to a "Social posts" tracker, or
`fm.teal.alpha.feed.play` to a "listen to 100 artists" goal. Config is an embedded
`connection` object on the tracker record (`collection` NSID + `metric`
count/distinct/sum + optional `field` dot-path, `dateField`, AND-ed `filters`
conditions, plus `connectedAt`/`backfilledAt` bookkeeping); the `number` lexicon
carries a `#connection` / `#connectionFilter` def. A `#connectionFilter`
is `{ path, op, equals }` where `op` is `eq`/`neq`/`contains`/`exists`/`absent`
(string comparison, arrays element-wise) — e.g. count a post only when
`embed.$type` **is** `app.bsky.embed.external`. The collection is chosen from a
searchable `LexiconPicker` (repo collections via `describeRepo`, with typed-NSID
fallback), and conditions are built with `ConnectionFilters`, which can **Suggest
fields** — reading a sample page of the collection and offering the dot-paths it
finds (`connectionService.fetchSampleFields` + `utils/connection.flattenPaths`).
`services/connectionService.js` reads the source collection via
`com.atproto.repo.listRecords` (world-readable; routed through the same BFF proxy —
no backend change beyond adding `describeRepo` to the agent for the collection
picker) and `utils/connection.js` (pure) maps
records → daily `{date,value}` datapoints, bucketed by **local** day, with an
optional `since` window. `metric:distinct` counts newly-seen field values per day,
so pairing it with a **Sum** target yields a cumulative unique total (the "100
artists" pattern).

Connected trackers **materialize real `…entry` records** (not a live overlay), so
their data persists and flows to the AppView/firehose like manual logs. The entry
lexicon gained `auto` (derived, not hand-logged) and `backfill` (imported history
predating the connection) booleans. `trackerStore.syncConnectedTracker` reconciles
rather than rewrites: read source → derive one value/day → enqueue only the diffs
(new/changed days as `putRecord`, vanished days as `deleteRecord`) through the
offline-first outbox, using the deterministic per-day entry rkey (idempotent); it
only ever touches entries it owns (`value.auto`), so manual logs are safe. Two
modes: **forward** (`since = connectedAt`, deletes allowed in the recent window)
runs automatically after every `load()` via `syncAllConnections` — this fills gaps
from days you didn't open the app; **history** (whole collection, additive only —
a paging cap must not prune old days) is **opt-in**, tagging pre-`connectedAt`
days `backfill:true` and stamping `backfilledAt`. A new connected tracker
therefore starts at connect time and does **not** import the past until you ask.
Asking is offered in three places, all off by default: an **Import past history**
toggle inside `ConnectionForm` (so it's answerable *while* you configure the
connection — the create sheet holds the intent in `draft.connectionBackfill` and
fires the import once the record lands; the settings editor fires it on Save,
after the new config is written, so a re-import uses the config you just
changed), and the **Backfill now** button on the connected summary in Settings.
`backfillWithFeedback` is the shared run-and-toast wrapper for all three. Manual
`logNumber`/`clearDay` are refused while connected and the entry bar is hidden;
disconnect keeps the already-logged data. Connect from the create sheet or
Settings (`ConnectionForm`, with a live Preview — which reads the *whole*
collection, so it also reports how many days predate the window and would only
arrive via an import); `connectTracker` / `disconnectTracker` /
`refreshConnection` / `backfillConnectedTracker` drive it.

The consumer indexes `auto`/`backfill` into `trackerapp_entry_records` (`sql/015`)
and the global/following feed queries + local `buildFeed` exclude `backfill=true`,
so imported history doesn't flood timelines (per-surface discoverability, like
`visibility`). Writes + personal reads work now against the PDS; the social
surfacing lights up once the consumer is deployed.

Social/AppView-dependent surfaces (challenge leaderboards, cross-user
notifications, others' comments, the global/following feed + engagement counts +
follower counts) are **authored but dark until the consumer is deployed** (`sql`
through `015` is applied to the shared project) — they degrade gracefully in the UI
(empty feed + "coming online" copy). Writes (log/follow/like/reply) and personal
reads all work now against the PDS; the feed lights up once the consumer indexes
the firehose.

**Analytics / Insights (custom report dashboards)**: the **Charts** tab
(`InsightsView`, route `/insights`) where users build **dashboards** — titled reports collecting
**widgets** (charts/stats) of their trackers. Two new lexicons: a
`to.atpota.tracker.dashboard` record holds an **ordered array of widget AT-URIs**
(the folder pattern — durable at-uris, edited via read-merge-write `putRecord`),
and each `to.atpota.tracker.dashboard.widget` record is a sub-record that
**backlinks** to its `dashboard` + the `tracker` it charts, with a `type`
(heatmap/line/area/bar/stat) and an embedded `config` (rangeDays, period,
aggregation, stat kind, showGoal, color). Both are personal report records — like
`preferences`, the **consumer ignores them** (no AppView table yet; public sharing
is a later phase). Charts are Multitrack marks: a `line`/`area` widget renders as a mini
`Timeline` (the track's own lane at week or year zoom; `utils/insightsView.js`
decides), everything else is flat bars in the Solo-Dataset grammar
(`components/charts/*`, redrawn in ink and dim with rules in `--hr`, the series
in the track's tape label — the only colour — and a dashed ink goal line; no
axis chrome, no gradients), and a `stat` is a Row pair; the `d3-scale`/
`d3-shape`/`d3-array`/`d3-time` submodules remain for the calendar and bucket
maths. Pure
`utils/analytics.js` maps entries → real (unscaled) series/period-buckets/calendar
cells, reusing `utils/metrics.js` for streak/rate stats. Dashboards + widgets
live in the offline-first `trackerStore` (`createDashboard`/`createWidget`/… →
optimistic + outbox), so authoring works offline like everything else. All state is
personal-PDS; nothing here depends on the AppView.

**List substrate** (`to.atpota.tracker.list`, absorbs the old logbook): a linear,
timestamped journal/collection about one subject (garden log, car maintenance,
words learned), with input methods **note** (inline one-liner), **composer**
(title + body + images), and **choice** (pick from a fixed `vocabulary`). Its
entries **reuse `to.atpota.tracker.entry`** with a **TID rkey** (time-sortable; many
per day — never the deterministic day rkey), `trackerKind: 'list'`, `value: 1`
always (so count/streak/leaderboard math stays uniform), text in `note` + an
optional `title` (limits raised to 30000 bytes/3000 graphemes) and an optional
`choice` label. Store mutations are rkey-addressed (`addListEntry` /
`editListEntry`/`deleteListEntry`); the number per-day paths (`logNumber`/
`clearDay`/`editDay`) refuse list/dataset. Detail = a day-grouped timeline
(`ListDetail`); the footer is a fake-input trigger that opens a **dedicated
composer sheet** (`LogComposerSheet`, `openLogComposer`) — an optional title, a
tall textarea, and **up to 4 attached images** (entry lexicon `#image`: blob ≤1MB
+ alt; `utils/images.js` downscales client-side to ≤2048px JPEG via canvas,
uploads through `agent.uploadBlob`/the BFF, and the record embeds the returned
refs — so image posts need a connection while text-only entries still ride the
outbox). `EntryImages` renders attachments (timeline pages, log detail, social
feed cards) via public `com.atproto.sync.getBlob` URLs on the owner's PDS
(`resolveImageUrl`, PDS cached per DID); the AppView feed gets them from the entry
row's `record` jsonb. Lines show the note text; Mark rows keep an
inline `Jot`; feed/profile cards render the text (no value chip;
feed item ids key by rkey since days repeat). Insights charts a list as
entries-per-day (`analytics.dailyItemCounts`) plus a **Choice distribution**
(`analytics.distributionByChoice` → `DistributionChart`). The consumer indexes the
substrate into `trackerapp_tracker_records` + `title`/`choice`/`fields` into entry
rows; the MCP server's `log_note` tool targets list. List (and dataset) are
excluded from connections and challenges (Number-only).

**Dataset substrate** (`to.atpota.tracker.dataset`, NEW): a typed **multi-field**
tracker — each entry is a row of defined columns (a workout: exercise/sets/reps/
weight; a meal: item/calories). The record defines the schema as an ordered
`fields[]` (`#field`: `key`/`label`/`type` ∈ number|text|choice|rating|duration|
toggle, + unit/scale/vocabulary) plus optional computed `rollups[]` (`#rollup`
`{key,label,expr}`, e.g. `reps * weight`, evaluated by a whitelisted shunting-yard
parser in `analytics.js` — no `eval`/`new Function`). Entries share List's plumbing
(**TID rkey**, many/day) but **OMIT `value`** and carry `fields[]` (`#fieldValue`:
`{key, value?/text?/choice?}`); the composer is a **form** (`FormComposerSheet`,
`addRow`/`editRow`/`deleteRow`). Analytics are per-field series + computed rollups;
a goal binds to a numeric field/rollup/row-count via `goal.basis` + `key`.

**Tracker settings overhaul**: everything settable at create is editable
afterwards, and under Multitrack rule 5 none of it is gated or hidden — the
settings are a screen of Sections of rows (`TrackerSettings.jsx`: Details ·
Input · Goal · Sharing · Social · Connection · Spec · More, reached from the
`Settings ›` row at the end of every solo or as a page at
`/profile/:did/:nsid/:rkey/edit`; a setting that locks prints LOCKED and the
reason; **More** holds Archive · Export · Delete as rows — there is no `⋯`
menu) — name + description + emoji + tape label, the **goal**
as an editable embedded object added/changed/removed anytime (`GoalSettings.jsx`
reusing `GoalPicker`/`GoalParamsForm`, + `GoalFieldBinding` for dataset; Project
has no goal of its own — it mounts a milestone builder instead), and per-substrate
config (the `Number`/`List`/`Structured` *ConfigSettings*: unit/presets/rating
labels, Choice vocabulary, dataset fields/rollups). `inputMethod`, rating
min/max, and `scale` **lock once entries exist** (changing them would re-interpret
stored scaled ints). The create sheet is a 3-step preset-forward flow (pick a
preset → tune the input → optional goal). Trackers are **searchable**
(name/description) and **archived trackers are reachable** again via a
collapsed TrackersView section (Unarchive lives in the detail sheet).
Per-tracker **CSV/JSON export** in Settings and a whole-account **Download my
data** button in app Settings (`utils/exportData.js`). Deleting a tracker now
also deletes its entry records from the PDS (the confirm button says how many).
Project milestones are editable in place (an "Edit list" mode in the solo:
inline rename, remove; a separate `Reorder` word turns the steps into drag
handles and rewrites `order` through `moveMilestoneTo`). The
Feed's Global/Following timelines paginate ("Show older activity") on an
`indexed_at` cursor. Related fixes: Duplicate re-stamps `connection.connectedAt` (no phantom history
import), editing a connection preserves `connectedAt`, connected-tracker sync
never overwrites manually-logged days, editing an entry preserves `backfill`,
a toast is ink on paper and only an error takes `--neg` (there is no success
green and no accent), sheets manage focus
(`aria-labelledby`, focus on open / restore on close), row buttons handle
Enter/Space, the toaster is `aria-live`, and HistorySheet can log a past day.

**Supporters (optional financial support)**: Settings opens with a **Support the
app** section (`components/SupporterSection.jsx` + `services/supporterService.js`)
offering a recurring **Stripe** subscription (monthly/yearly, run through the BFF
backend) and a **Patreon** link. Stripe price ids live only on the backend
(`STRIPE_PRICE_MONTHLY`/`_YEARLY`); the frontend posts a plan name and the user's
DID/handle ride Stripe metadata through checkout. The webhook
(`backend/api/stripe/{create-checkout-session,create-portal-session,webhooks,status}.js`)
upserts supporter status into `trackerapp_supporters` (`sql/016`, public-readable
since it's a badge), read back via the authenticated `status` endpoint. Copy
promises a supporter badge + feed prominence, in-app credit, and advanced
features (coming soon); the badge on public profiles/feeds is a follow-up. Whole
section degrades gracefully when Stripe/Patreon aren't configured. Setup:
`docs/SUPPORTERS.md`.

**Public profile pages + supporter badge**: tapping any actor (feed cards, the
activity thread, people search, your own follower counts) opens the profile
page (`ProfilePage` at `/profile/:actor[/:tab]`, body `UserProfileBody`) — a
public view of that DID with the bsky profile header, a
Follow button, follower/following counts, and three sections: Activity (their
public entries via `feedService.loadUserFeed`, paginated), Trackers (their
public trackers via the discovery view, saveable with `DiscoverTrackerCard`),
and People (Followers + Following lists from `trackerapp_follow_records`,
resolved through `getProfiles`, each row opening that person's profile).
Everything shown is public data; the page degrades to "coming online" copy
while the AppView is dark. The **supporter badge** (`SupporterBadge`, a small
heart pill) reads the public `trackerapp_supporters` table
(`feedService.loadSupporterSet`, batched into `enrichEntries` as
`actorSupporter`) and shows beside names on feed cards, the activity thread,
the profile page, and your own Profile page.

**Onboarding + create-account (first run)**: new users get a polished full-screen
onboarding wizard (`components/onboarding/Onboarding.jsx`) on first sign-in —
Welcome → **how the Atmosphere works** (data-ownership + an honest three-tier
public/unlisted/private-*coming-soon* privacy visual, `AtmosphereExplainer`) →
pick one or more **personas** (`PersonaGrid`: farmer, gardener, writer, artist,
engineer, parent, athlete, student, musician, cook/homesteader, reader, film buff,
music lover, food & drink, gamer) → **recommended trackers** (`PersonaTrackerList`)
added individually or as a folder
group → done. The preset catalog is `constants/onboardingPresets.js` (a shared
preset map + `buildPresetFields`, mirroring `CreateTrackerSheet.buildFields` —
now covering **all six substrates**: number (incl. auto-tracking `connection`
presets), time, list, dataset, game, project; shared essentials like Sleep/Water/
Mood **dedupe** across personas so overlapping picks yield one tracker). Preset
coverage spans the new tracker types — **time** timers (reading/workout/practice/
play time bucketed by category), **game** scorecards (game-night scores), and
**collector datasets** (Bookshelf, Reading progress w/ a %-complete rollup, Films
watched, TV shows, Wine journal, Coffee log, Games backlog) — plus **teal.fm
auto-scrobbling**: a Music-lover persona seeds connected `number` trackers off
`fm.teal.alpha.feed.play` (Songs played = count, Discover 100 new artists =
distinct-artist + sum goal). Seeding rides the offline-first store
(`trackerStore.seedOnboarding` → `createTracker`/`createFolder`). First-run is
gated by a new optional `onboardedAt` on the singleton `preferences` record
(`trackerStore.completeOnboarding` merge-writes it; `Layout` shows the wizard once
the store is `ready` and it's unset — no flash for returning users), and it's
**replayable** via `state/onboardingStore.js` (`openOnboarding()`) from Settings
and the empty Trackers state. It replaces the shell, so it draws the shell's chrome
itself to the phone rules (§C.3): the bar only names it, the foot is the action row
(the step's reading · `Next: …`) with a page row under it (`‹ Back` · `Skip`), and a
short step sits against the foot; on desktop Skip is in the bar beside the title and
Back in the foot. The **sign-in page** (`Login.jsx`) gains **Create an
account** — a `PdsHostChooser` (`config/pdsHosts.js`, adapted from anisota) that
OAuth-redirects to a chosen host's signup page through the existing `login()` (a
PDS/entryway URL is a valid `signIn` identifier) — plus an inline "How your data
works" disclosure reusing `AtmosphereExplainer`. `preferences` stays a personal UI
record the consumer ignores; nothing here depends on the AppView.

**Leveling / progression (XP + perks)**: a fun account-wide **level** that grows
as you use the app. XP is **derived, never stored** — `utils/leveling.js` (pure)
maps the offline-first store's own records (manual/auto entries, active days, habit
streaks, milestones, trackers/folders, challenges created/joined, dashboards,
follows, likes) to an XP total via a weight table, then to a level on a gentle
quadratic curve (`cumulativeXpForLevel = 50·L·(L-1)`; each level costs 100 XP more
than the last). Deriving from world-readable records means the number recomputes
identically on any device, works offline, and can't drift or be double-counted;
**backfilled** history is excluded so you can't import a level. Many-per-day
`list`/`dataset` entries score **per active-day** (de-duped `(tracker,date)`, so
rows can't be farmed) and linked-milestone completions earn no XP — both matching
`sql/018`. `deriveLeveling(state)`
is the single entry point; `hooks/useLeveling.js` memoizes it off the store. The
only persisted progression data is a singleton **`to.atpota.tracker.progress`**
record (rkey `self`, world-readable/social-ready, consumer-ignored) holding just the
non-derivable bits: the **equipped badge** flair id and a **`claimedLevel`**
bookkeeping value; it rides the offline-first outbox via `trackerStore.saveProgress`
/ `equipBadge` / `markLevelClaimed`. **Rewards:** a rank **title** by level
(Sprout→Legendary), achievement **badges** (`BADGES` catalog, condition-tested
against derived stats; earned ones are equippable as flair beside your name), and
**unlockable color schemes** — four premium schemes (sunset/nebula/aurora/gold, in
`schemes.js` with `unlockLevel`, added to the `preferences.scheme` enum) that
appear in the Settings picker only once your level qualifies (`isSchemeUnlocked`);
existing free schemes are never gated, and since Multitrack a scheme changes
nothing visible (the Settings row says so), so the reward is honorary and the
twelve ids are kept for the lexicon. **Surfaces:** a `LevelBadge` (the words
"Level 7", plus the equipped badge flair) and the level rows on the **You** tab
(the level is a derived figure in ink; XP toward the next level is a flat ink
progress line — no ring), and an `AchievementsSheet` (level summary, badge
gallery with equip, XP breakdown) reached from You and Settings. A `LevelWatcher` (mounted in `Layout`'s Shell)
compares the derived level to `claimedLevel` and, when it advances, says so in a
toast (`Level 7 · Sapling`, with `See it` opening `/achievements`) — never a
modal — silently adopting the current level the first time so existing accounts
aren't retro-celebrated.

**Leveling in the AppView (source of truth + cross-user).** The XP number is
**derived server-side** by the AppView so it's consistent across devices and
computable for *anyone*: `sql/017` adds a **`trackerapp_levels`** view that sums
each DID's already-indexed activity (entries excl. `backfill`, distinct active
days, project milestones, trackers, folders, challenges created/joined, follows,
likes) with a weight table that **mirrors `utils/leveling.js` `XP`** (a documented
parity contract, like `TRACKER_COLLECTIONS`). `sql/018` re-cuts this view for the
substrate recut: `list`/`dataset` entries score **per active-day** (de-duped
`(tracker,date)`) and **linked-milestone completions earn no XP**
(`(m->>'trackerUri') IS NULL`), preserving SQL⇄JS parity. Only AppView-visible quantities are
scored, so **habit streaks and dashboards feed BADGES only, never XP** — that's
what keeps the SQL and JS totals identical. The consumer indexes the singleton
**`progress`** record into **`trackerapp_progress_records`** (`conflictKey:'did'`),
and the view LEFT JOINs it so one read yields a DID's level **and** equipped-badge
flair. `services/levelingService.js` reads it (`loadLevel`/`loadLevels`/
`loadLeaderboard`), degrading to empty like `feedService`. The client treats the
AppView as **authoritative**: `hooks/useLeveling.js` shows the AppView XP when
online and falls back to the local derivation offline / before the consumer
deploys (they reconcile since same weights + all-visibility ingest). **Cross-user
surfaces:** a `LevelBadge` on every **feed** activity card (author level, batched
via `feedService` enrichment + a `useUserLevel` cache), a **Leaderboard** tab
(`LeaderboardView` at `/leaderboard`, linked from the Profile level card) ranking
accounts by XP, and a level chip on **challenge** actor chips. All authored dark
until the consumer is deployed (`sql` through `017` applied) — writes + your own
level work now via the local fallback.

**Growth loop — Bluesky sharing + referrals** (`sql/018`): three interlocking
surfaces that turn activity into reach. **(1) Auto cross-post logs to Bluesky**:
a per-tracker, opt-in `share` config (`{ enabled, every, includeStreak, message }`
embedded on all five tracker lexicons, edited from the detail sheet's
`ShareSettings`) auto-publishes an `app.bsky.feed.post` to the user's *own*
Bluesky every Nth new log, framed as public accountability. The hot path is
`trackerStore.maybeAutoShare` (called from `logValue`/`addLogbookEntry` on a
genuinely new day-entry / logbook page only, never re-logs, connected/auto, or
archived); a device-local counter (`state/shareStore.js`, keyed by DID) paces the
"every N" cadence, and the **first** post per tracker opens a preview
(`BskyComposeSheet`) so the user sees exactly what's published before it's silent
thereafter. A global kill switch (`preferences.autoShareEnabled`, `SharingSection`
in Settings) pauses all of it. Posts are written via `services/postService.js`
(a fresh TID rkey + `putRecord` so a retry is idempotent — NOT the outbox, which
coalesces/retries) with rich-text facets + an `app.bsky.embed.external` link card
built by pure `utils/richtext.js`; copy comes from `utils/shareText.js`. No
backend change (the `transition:generic` scope already permits `app.bsky.*`).
**(2) Challenge invites to Bluesky**: `ChallengeDetailSheet` + `CreateChallengeSheet`
open the composer with the allowlisted invitees **@-mentioned** (mention facets
resolved DID→handle) so people not yet on the app get notified, plus a challenge
link card. **(3) Referral program**: every shared link (accountability posts,
invites, and the Settings `ReferralSection` "copy link") is `?ref=<handle>` — the
app captures it before the OAuth redirect (`referralService.captureRefFromUrl` in
`main.jsx`) and, after sign-in, **resolves** the referrer (`resolvePendingReferrer`
→ `state.pendingReferrer`) but writes **nothing** automatically. Attribution is a
**choice**: a `ReferralInvitePrompt` (shown in the onboarding welcome step when a
referral is pending, and in the Settings referral card) lets the user
**accept/decline** (with an optional "also follow them"); only on accept does
`trackerStore.acceptReferral` write the singleton **`to.atpota.tracker.referral`**
record (rkey `self`, `referrer` DID; idempotent — you can only be referred once).
`declineReferral` discards the pending code. The consumer
indexes it into `trackerapp_referral_records` (`conflictKey:'did'`, notifies the
referrer) and a `trackerapp_referrals` view counts referrals per referrer.
**Rewards** are a parallel ladder: XP (`XP.referral = 100`, folded into the
`trackerapp_levels` view AND injected into the local `deriveLeveling` via
`useLeveling` since a referrer doesn't hold their referees' records — the one
AppView-authoritative XP source, documented parity in `sql/018`), referral
**badges** (`recruiter`/`evangelist`/`ambassador`), a referral **rank/tier**, and
**free premium unlocks** — all premium color schemes at 3 referrals
(`isSchemeUnlocked(…, referralPremium)`) and supporter-tier perks at 10
(`referralService.referralPerks`). All the cross-user counts light up once the
consumer is deployed; the link, the record write, and the local fallback work now.

**Growth-loop refinements.** Auto-share is trigger-driven, not just cadence: the
`share.trigger` enum (`cadence`|`goal`|`record`|`streak`, per-kind options in
`ShareSettings`) is evaluated in `trackerStore.maybeAutoShare` — **cadence**
(every N), **goal reached** (`metrics.goalReached`), **new personal record**
(beats the prior all-time max, `metrics.allTimeMaxScaled`), and **streak
milestone** (`metrics.streakMilestone`: 7/30/100…). Event triggers latch once per
milestone (`shareStore.hasFiredMilestone`); project milestone completions share
via `maybeAutoShareMilestone` (cadence / on-completion). **Insights sharing:**
per-widget and per-report **Share to Bluesky** buttons (`DashboardWidget` /
`InsightsView`) compose a post from the widget's headline stat. **Dynamic OG
images** (`docs/OG.md`): two frontend Vercel functions — `api/og.js` (Edge,
`@vercel/og`) renders a 1200×630 card, and `api/share.js` (served at `/s` via a
`vercel.json` rewrite) emits route-specific `og:*`/`twitter:*` meta then redirects
into the app preserving `?ref=`. `utils/og.js` builds both URLs; shared links go
through `/s` (unfurl anywhere + carry the referral code), and composed Bluesky
posts additionally fetch the OG PNG and upload it as the embed **thumb** blob
(`postService`, best-effort ≤1 MB). All OG surfaces degrade gracefully when the
functions aren't deployed.

**Custom profile lexicon (own your identity)**: a singleton
**`to.atpota.tracker.profile`** record (rkey `self`, consumer-ignored like
`preferences`/`progress`) mirroring `app.bsky.actor.profile` — `displayName`,
`description` (bio), `avatar` + `banner` blobs (≤1MB, downscaled via
`utils/images.js#uploadBlobImage`) — so users **without a Bluesky profile** still
get a real identity, and the app owns a profile independent of Bluesky. Display is
**per-field fallback** (`utils/profile.js#effectiveProfile`): the custom record
wins field-by-field, else the Bluesky profile (the session for your own view,
`getProfiles`/a public `getRecordFromPds` read for others). Avatar/banner blob refs
resolve to `getBlob` URLs via `hooks/useAvatarUrl.js`. It's offline-first like every
singleton: `trackerService.loadProfile`, `trackerStore.saveProfile` (merge-write; a
`null` field clears it — blob uploaded first, then the record write rides the
outbox), plus `importBskyProfile` (copies the bsky record's fields, re-referencing
its avatar/banner blob CIDs — no re-upload) and `getBskyProfileRecord` (detect).
The **Profile** tab gains an **Edit** button → `EditProfileSheet` (shared
`profile/ProfileFormFields` for avatar/banner/name/bio, plus an "Import from
Bluesky" shortcut), renders the effective avatar/banner/bio, and `UserProfileSheet`
prefers a viewed user's custom profile too. **Onboarding** gains a **profile step**
(`onboarding/ProfileStep.jsx`, after the Atmosphere explainer): if a Bluesky
profile exists it offers **Use Bluesky** (sync — writes nothing) / **Import & edit**
/ **Start fresh**; otherwise the fresh avatar+name+bio editor. All personal-PDS;
nothing here depends on the AppView.

**Moderation & safety** (`sql/021`, `docs/MODERATION.md`): a first pass of
moderation on the app + AppView, three parts. **(1) Private reports**: the ONE
sensitive artifact that is deliberately NOT a PDS record (those are world-readable
on the firehose) — `services/reportService.js` POSTs to a new BFF endpoint
(`backend/api/moderation/report.js`, authenticated → service-role insert) into the
PRIVATE `trackerapp_reports` table (RLS on, NO select policy, revoked from
anon/authenticated; moderators read via the Supabase dashboard). A `ReportSheet`
(reason taxonomy + note) is reached from a `⋯` `ModerationMenu` on profiles,
activity threads, tracker cards, and challenges. **(2) Engagement gates**: an
advisory `engagement` enum (`everyone`/`followers`/`following`/`mutuals`/`nobody`)
on the four tracker lexicons — who may like/comment on a tracker + its entries on
social surfaces (like `visibility`, NOT encryption). Absent = inherit
`preferences.defaultEngagement` (the account-wide default: stamped onto new
trackers at create, bulk-appliable to all in Settings). Pure `utils/engagement.js#
canEngage` decides (owner always allowed; followers uses the local follow store;
following/mutuals need the AppView owner→viewer edge via
`feedService.loadRelationship`, unknown⇒deny fail-safe); the consumer promotes
`engagement` to `trackerapp_tracker_records`, `enrichEntries` exposes it, and
`FeedActivityCard`/`ActivityDetailSheet` hide/disable like+reply with a gentle
note. Edited per-tracker (`EngagementSettings`) or globally (`ModerationSection`).
**(3) Blocks**: `to.atpota.tracker.block` (mirrors `follow` — subject=DID,
deterministic one-per-subject rkey, offline-first `blockUser`/`unblockUser`/
`isBlocked`; blocking drops any follow; no notify). The consumer indexes
`trackerapp_block_records`; enforcement lives at the READ surfaces in BOTH
directions (`feedService.loadBlockExclusion` unions outgoing `did=viewer` +
incoming `subject_did=viewer`, seeded with local optimistic blocks) — feeds,
engagement counts, threads, and notifications all drop the set, so a blocked pair
never sees each other. Managed via `BlockedAccountsSheet` (Settings) + a
blocked-state banner on the profile sheet. All cross-user enforcement is
authoritative once the consumer deploys; the local outgoing-block + follow-graph
paths work now. Deploy `sql/021` BEFORE the consumer (missing column/table = a
real upsert error).

**MULTITRACK (visual identity)**: the app-wide design system, replacing the
retired GRAIN. `docs/multitrack.md` is the **binding contract** and
`docs/multitrack/artboards/*.dc.html` are the reference artboards (plain HTML
mocks; their geometry, type, colour and copy are normative — read the source).
The idea: **time runs across the screen and every tracker is a track**; now is a
**playhead** with the empty future to its right; sessions are clips, numbers are
bars, counts are ticks, notes are flags, dataset rows are stacks, games are
blocks, projects are regions with milestone diamonds. The same records also read
as a **Log** (time down the page, today at the bottom, a running total per
track) and, on desktop, as a **Ledger** (days down, tracks across). Six rules.
**(1) THE PLAYHEAD** — every timeline places marks relative to now; the one live
thing is the clip touching the playhead, and the only red is the record dot
beside it. **(2) TWO READINGS OF ONE RECORD** — timeline and Log are both
first-class; the top bar's `Timeline | Log` toggle switches; neither hides data
the other shows. **(3) COLOUR NAMES THE TRACK** — a track wears one of six tape
labels (brick/slate/mustard/moss/plum/kraft, else grey) stored in its `color`
field; status is never a colour (kept is a mark, missed is empty paper, live is
the record dot); no success green, no failure red, no accent. **(4) WORDS, NOT
WIDGETS** — nav is words; choices are rows of words (`Words`, a radiogroup) with
an ink underline; icons only where a word cannot (record dot, stop square,
milestone diamond, `‹` back, `›` opens); no switches, steppers, pickers,
sliders, stars, rings, FABs, pills, chips or cards. **(5) EVERYTHING IS A ROW,
AND EVERY ROW IS REACHABLE** — settings are rows, a locked setting prints LOCKED
and why; nothing is gated by usage or hidden behind a menu except destructive
actions. **(6) ONE PAPER, TWO FACES, HAIRLINES** — paper and ink, a dim ink, a
1px rule and a grid line; structure is a rule or an ink line; no radius,
shadow, blur, gradient or panel. Type is two families only (Archivo; Archivo
Narrow for caps labels), `tabular-nums` globally. `preferences.scheme` keeps its
12 ids but changes nothing visible; `data-ui-style`/`data-color-scheme` are
still written for the enums but no CSS keys off them.

**MULTITRACK — the pieces**: everything on screen is composed from
`src/components/mt/*` (see its `README.md`): `Row`/`Group`/`Section`, `Words`,
`Swatches`/`Sw`, `Field` + inputs, `Btn` (ink · line · text · rec · stop),
`Inspector`, `Avatar`, `Empty`, `Skeleton`, `TopBar`/`Dock`/`Tabs`/
`Status`/`ClockStrip`, and the five mechanics — four on one shared pointer
engine (`mt/useScrub.js` — never reimplement pointer handling; a 4px intent
threshold, `touch-action: pan-y`, haptics, a keyboard path and a typed
fallback each) plus **Reorder** (`mt/Reorder.jsx` on `mt/useReorder.js`, the
one vertical drag: a `Reorder` word at a section head turns a run of rows
into handles, press and drag or ↑/↓; no per-row arrows, grips or Move words
anywhere, and `mt/AddRow.jsx` is every run's `+ Add a …` foot):
**Scrub** (drag-or-type a figure; scaled integers via `utils/scale.js`),
**Tapper** (tap to count; `onSettle` 2s after the last tap is when you write),
**Hold** (press-and-hold 330ms to start a clock, tap to stop; the caller owns
`startedAt`), **Jot** (timestamp gutter + line; Enter commits). The primitives
are presentational — nothing in `mt/` imports from `src/state` or
`src/services`. The **timeline engine** is the pure `utils/timeline.js`
(`windowFor`/`xOf`/`nowX`/`marksFor`/`runningTotal`/`logLines`/`ledgerRows`/
`keptSummary`/`formatReading`/`labelForWindow`; marks are `{kind,x0,x1,y0,y1,…}`
fractions — nothing there knows a pixel) rendered by `mt/timeline/*`
(`Timeline`, `Ruler`, `Track`, `Lane`, `Mark`, `Playhead`, `PaceLine`,
`DayRows`) and `mt/log/*` (`Log`, `LogDay`, `Line`, `Ledger`);
`state/timelineStore.js` holds zoom/anchor/selection (zoom persisted). Lane
input on the home board is a horizontal drag in the today column for values
and ratings (the shared engine is one axis; the page keeps scrolling), a tap on
today for counters and toggles, and the label opens the solo. **Chrome**: the
shell (`Layout.jsx`) renders the `TopBar` and the `Dock` once; a screen declares
`{ title, left, centre, right, act, zoom, page, clockStrip, tabs }` through
`useChrome(spec)`; on desktop (≥1000px) there is no dock — the nav words sit at
the right of the `.mt-desk-foot` with the screen's action row at its left, and
the page becomes a `1fr | 320px` grid with an `Inspector`. **PAGES, NOT
SHEETS** (docs/multitrack.md §C.3, §H): there is no bottom sheet and no
overlay. Everything a sheet used to hold (the wizard, Mark, the solo, its
settings and their goal/fields/categories editors, the composers, history,
notifications, profiles, leagues, compose, moderation, the choosers, the
landing's sign-in) is a route in `components/AppRoutes.jsx`; every `open*` in
`state/uiStore.js` navigates there (`utils/sheetRoutes.js#pathForSheet`,
passing what it knows as `location.state.hint`), and the page declares its
chrome through `components/PageFrame.jsx` — the bar names it (the caps
title; on desktop also `‹ back` left and the page's words right), its foot is
the dock's action row (`.mt-pagefoot`: text secondary left, ink primary
right; the desk foot on desktop), and on a phone the way out joins it in ONE
row, the PAGE BAR (`PageBar`, `.mt-pagefoot--bar`: `‹ Run … Done`); a page
with step words or bar words keeps the foot in the action row and gets a
PAGE ROW under it (`PageRow`, `.mt-pagerow`: `‹ back`/Cancel left, step words
centre, the page's words right); on desktop the step words sit in the bar's
centre. `tabs={false}` hides the tab row inside a flow with a draft,
`mt-page--narrow` keeps a 680px column on desktop, and a short page sits
against the dock on a phone by default (`align="top"` for a solo, a league, or any
`flush` table page). Back is
`hooks/useClosePage.js` (pop when the app pushed the page, else replace with
its parent). The router is the data router (`createBrowserRouter` in
`main.jsx`) so navigations run **view transitions**: a page slides in from the
right and Back slides it out (`00-base.css`, `--dur-page`, direction on
`<html data-nav>` from `RouterBridge`; a tab switch keeps the plain `mt-fade`;
reduced motion removes both). The Dock's action row is `min-height` and the
Dock measures itself for `--dock-h`, because a solo's mechanic lives there on
a phone; a picker or a confirm expands in place under its row; a level-up is a
toast. The `*Sheet.jsx` file names are history: the components are pages.
**SPEC TEXT** (`mt/spec.js`): a
tracker's entire configuration serializes to a dozen `key: value` lines
(`serializeSpec`/`specItems`/`parseSpec`, incl. `label:` for the tape colour) —
the Spec section of settings shows them and the wizard's "Paste a spec" rebuilds
a tracker from them. **Screens**: Tracks (`TrackersView`: the week/day/year
multitrack with folder dividers, transport and zoom words), Log (`LogView` at
`/log`; the Ledger on desktop), Mark (`QuickLogSheet` at `/quick-log`), the
solos (`RecordView` at the record permalink, per-substrate bodies under
`solo/`, the mechanic in the dock on a phone), `RecordEdit` + `TrackerSettings`
+ the editor pages (`RecordEditSection`), the wizard (`CreateTrackerSheet` at
`/trackers/new`: 3 steps + spec + connect, step words and Next in the dock),
the choosers (`ChooserPage` at `/record` and `/log/past`), Sessions (`FeedView`
as a per-person day timeline or a Log),
You (`ProfileView`/`UserProfileBody`), Leagues (`ChallengesView`), Settings
(`SettingsView`), Onboarding, Charts (`InsightsView`), and the **Landing**
(`Login.jsx` + `components/landing/*`, for anyone not signed in): the app is
the page — a sample week (`utils/landingSample.js`, seven tracks in the store's
own record shapes, dated relative to now, a clock running on Reading) drawn by
the real `Timeline` and `Log`, `Sign in` and `Create an account` as the
transport with the section words in the dock's word row, the handle field on
the `/sign-in` page (Sign in in its dock) on phone and in the inspector on
desktop. The **preview harness** (`scripts/preview/`) is how a screen is
checked: shoot it at both sizes (every page by its path), read the PNG,
compare with the artboard.

**The sky is retired.** `SkyBackdrop`/`SkyElements`/`SkyKicker` are unmounted and
`utils/skyElements.js` is dead, but **`src/utils/sky.js` still exists** — its
17-keyframe time-of-day interpolation is unused for rendering, and the only live
caller is `utils/theme.js`, which reads `skyAt(new Date()).mode` for the auto
light/dark decision (day = 08:00–18:30 local). Keep it if anyone ever wants the
time-of-day maths back; everything else about the old identity is history in
`docs/observatory.md`, which describes nothing in the current app.

**Time substrate (start/stop time tracking)** (`to.atpota.tracker.time`,
`sql/022`): a fifth substrate — Toggl-style **sessions** with a start/stop clock,
bucketed into per-tracker preset **categories**. One input method (`clock`); the
create preset is **Timer** (this IS the app's only "timer" — the old
number-substrate `timer` input method was removed to avoid two overlapping
concepts). Entries reuse `…entry` with a **TID rkey** (many
per day), `trackerKind:'time'`, **`value` = duration in whole seconds (scale 0,
a real value — sums cleanly into `SUM(value)` leaderboards)**, the category in
`choice`, and new optional `startedAt`/`endedAt` datetimes (a session crossing
midnight belongs wholly to `startedAt`'s local day). The **running clock is a
PDS singleton** — `to.atpota.tracker.timer` (rkey `self`, consumer-ignored like
`preferences`/`progress`) — so it **syncs across devices**: start on one device,
keep using the app while it runs, continue/stop on another. It's owned by
`trackerStore` (`state.runningTimer`, loaded in `load()`, in the offline
snapshot; `clockStore.js` is now a thin re-export shim); `startClock` writes the
singleton (capturing `startedAt`) via the offline-first outbox, `stopClock`
(single-flight) turns it into the completed `…entry` session and deletes the
singleton, `cancelClock` deletes without committing. **One global timer** —
starting anywhere auto-stops+logs the previous clock (cross-device via the
singleton). A device that stops a clock started elsewhere reads the singleton's
`startedAt`; the origin device clears its stale local timer on the next `load()`.
**Double-stop reconciliation:** if two devices each stop the same clock, both
write a session sharing the singleton's exact `startedAt` (distinct rkeys);
`analytics.findSessionConflicts` detects the `(tracker,startedAt)` collision,
`state.timerConflicts` drives a one-time toast (`ReconcileTimerWatcher`) + a card
in `TimeDetail`, and `ReconcileTimerSheet` lets the user pick the official stop
(`resolveTimerConflict` deletes the losers). Start/stop stay instant + offline
(local mirror + outbox; a start+stop before sync coalesces on the `…timer/self`
key). A global **`ClockStrip`** (rendered by `RunningClockChip` as the dock's
first row on a phone, at the thumb with Stop, and in flow under the top bar on
desktop — the record dot, `Name · Category`, the elapsed as `0:42`, a `Stop`
word; not drawn on Tracks or the Log, whose transport already carries Stop)
ticks the elapsed anywhere in the app, and the Mark sheet pins the
running clock as its first row for one-tap access. Detail = `TimeDetail` (an
hour ruler → seven `DayRows`, today last with the playhead → "This week by
category" bars in the label's tints via `durationByCategory` → today's sessions
as lines); the foot is the transport (`Stop`/`Start`, the category words, `Add
past` → `TimeEntrySheet` via `openTimeEntry`); categories are edited in create
(`TimeInputConfig`) or Settings (`TimeConfigSettings`). Goals
evaluate on **summed seconds per local day** (`goals.js#resolveSeries` `time`
branch → `analytics.dailyDurationTotals`): streak / reach(sum|mean) / limit — no
range; surfaces format seconds via `utils/duration.js#formatDuration`. Time is
challenge-eligible and NOT connectable; no images on sessions. XP parity: time
sessions score **per active-day** (de-duped `(tracker,date)`) in BOTH
`utils/leveling.js` and the `trackerapp_levels` rewrite in `sql/022` — sessions
can't be farmed. The consumer indexes the new collection + promotes
`started_at`/`ended_at`/`categories`; MCP gains `log_session`. Cross-user
surfaces stay dark until the consumer deploys, as usual.

**atproto Spaces (private data)** — initial support for the permissioned-data
extension ([proposal 0016](https://github.com/bluesky-social/proposals/tree/main/0016-permissioned-data),
alpha). Read `docs/SPACES.md` before touching anything space-related. The default
is unchanged: trackers go to the public repo and onto the firehose. Two space type
declarations (`"type": "space"` lexicons, which `validate-lexicons.js` now also
checks): **`…personal`** (skey `self`, one private space per account) and
**`…group`** (skey TID, a shared space per group/challenge). `src/utils/spaceUri.js`
owns the `at://{authority}/space/{type}/{skey}[/{did}/{coll}/{rkey}]` form — parse
with it, never by hand. `spaceService` wraps `com.atproto.space.*` +
`com.atproto.simplespace.*` through the existing BFF agent; `spaceStore` holds
capability + membership and is one-directional so `trackerStore` can import it.
**Writes ride the existing outbox:** a record's destination is *inferred from the
parent it already names* (`trackerStore.inferSpace` — a tracker in a space has a
space-form `uri`, entries carry `tracker`, participants carry `challenge`), the op
gained a `space` field the drain switches on, and `space` is part of the
coalescing key. A record only follows its parent into a space whose type
**declares** that collection. A tracker's destination is **fixed at create**
(moving one would rewrite its URI and every URI referencing it). Reading your own
repo in a space is an OAuth-only call; reading *another member's* needs a
DPoP-bound space credential, so that runs in the backend
(`backend/lib/spaces.js` → `POST /spaces/read`) — there is **no firehose for
permissioned data**, so the consumer/AppView can never index any of it, which is
also why the **private group challenge leaderboard works today** while the public
one still waits on the consumer. The backend doesn't upgrade to the alpha SDK:
space NSIDs pass through raw via the OAuth session's `fetchHandler`. The `space:`
OAuth grant is **env-gated** (`ENABLE_SPACES`, default off — an AS that doesn't
know the scope syntax can reject the whole authorize request), and PDS support is
probed and cached. **The leak rule:** a public record storing a private record's
at:// URI publishes that space and its contents, so `utils/spaceUri.js#sameRepo`
gates every cross-reference (folders, dashboard widgets, linked milestones), the
feed's public stand-in excludes space trackers, and auto-share to Bluesky is a
**hard stop** for anything in a space (ShareSettings prints the reason instead
of the controls, as EngagementSettings does for Visibility + who-can-reply, and
`copyTracker`/`updateFolder`/`deleteFolder` keep a duplicate or a descriptor
folder in the repo it came from). **The UI is Multitrack, rows and words:**
`SpaceDestination` (a run of rows, the chosen one `mt-row--on` + `Chosen`,
`SPACE_COPY.notEncrypted` verbatim under it) in the create wizard and
`CreateChallengeSheet`; `SpacesSection` (Private spaces · Groups) in app
Settings; `CreateGroupSheet` and `SpaceMembersSheet` as mt Sheets
(`openCreateGroup`/`openSpaceMembers`); `SpaceLeaderboard` drawing the group
league's field in the league-standing grammar. `scripts/preview/shoot.mjs
--spaces` serves both gates and a two-space fixture so any of it can be shot.
Deferred: Insights on private trackers
(needs in-space dashboards), XP from space activity (would break the SQL⇄JS
parity contract), incremental `listRepoOps` sync, moving a tracker between repos.

Deferred: consumer deploy (now covering `…follow`/`…like`/`…progress`/`…referral`/
`…block` + `…time` + the `trackerapp_levels`/`trackerapp_referrals` views), an
in-app owner report queue (read via Supabase dashboard for now), reminders/web-push
delivery, final name/brand. Put planning docs in `docs/`, not the repo root.
