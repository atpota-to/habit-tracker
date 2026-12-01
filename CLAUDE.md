# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project overview

A social habit / goal / general-data tracker on the **AT Protocol**. It has no
final name yet (decision D-14): the UI says `[App name]`, which is `APP_NAME` in
`src/constants/app.js`, the one constant the manifest, `index.html`, the share
card, the share page and every screen read, so naming the app is an edit there.
Users track data saved to their own PDS as custom `to.atpota.tracker.*` lexicon
records; an AppView (Supabase + a firehose consumer, authored but not yet
deployed) powers the social features (follows, the feed, challenges, levels).
Private data and groups ride atproto Spaces (beta) and Atmosphere Groups
(beta): `docs/SPACES.md`, `docs/GROUPS.md`.

Tech: React 18 + Vite PWA frontend (this repo root), a confidential-OAuth **BFF
backend** (`backend/`), a **Jetstream consumer** (`jetstream-consumer/`), and
Supabase. Patterns are adapted from the sibling apps `anisota` (frontend) and
`anisota-cocoon` (BFF backend).

## The UI: Concept D (read first)

The UI is **Concept D** (a working name: a daily check-in, four places: Home ·
Trackers · Friends · You), specified in `docs/design/`:

- `docs/design/spec.md`: the binding contract for all UI (tokens in light and
  dark, components, layout, screens, copy, accessibility).
- `docs/design/architecture.md`: where code lives and the rules every file
  follows; `docs/design/data-map.md`: the store, service and util calls each
  screen makes, and the feature inventory.
- `docs/design/plan.md`: the phased build plan with checkboxes. Read its
  "Next session: start here" section first (what's left and in what order),
  then pick the next unchecked item, tick it and log the session in the same PR.
- `docs/design/decisions.md`: product decisions D-1 to D-23; all are decided
  except D-14 (the app name), which is deferred. Ask the owner rather than
  guessing an undecided one.
- `docs/design/artboards/*.dc.html` and `png/`: the reference artboards.

The Multitrack UI (and before it GRAIN and the Observatory) was deleted in the
swap (plan P2.11, a hard swap with no users yet, D-7), and its design docs were
removed at P7.1; nothing in the code follows them. The shell lives under
`src/app/`, the screens under `src/screens/<area>/`, the primitives under
`src/ui/`.

## Repository layout

- `lexicons/`: the `to.atpota.tracker.*` record schemas (the data model; source of
  truth), plus the two `"type": "space"` declarations (`…personal`, `…group`) for
  atproto Spaces.
- `src/`: the React app (the full layout and its rules: `docs/design/architecture.md`).
  - `main.jsx`: boot (`?ref=` capture, the theme, the data router).
  - `app/`: the shell and app-wide behaviour. `AppRoot.jsx` (the global effects,
    then the gate, written on `<html data-app>`; `gate.js`), `routes.jsx` (the one
    route table) and `screens.jsx` (every screen lazy), `Shell.jsx`,
    `FocusLayout.jsx` and `PublicLayout.jsx` (a public page signed out),
    `Screen.jsx` (`<main>`, the header), `RecordRoute.jsx` (the record
    permalinks), `overlays.js` + `OverlayHost.jsx` (app-wide sheets),
    `Composer.jsx` (the Bluesky composer), `BootScreen.jsx` + `BootPlaces.jsx` (the
    loading screen in each page's own shape), `RunningClock.jsx`, `SyncStatus.jsx`,
    `nav.js` (paths and the `open*` movers), `pageTransition.js` +
    `viewTransitions.js` (page and step transitions), `keyboard.js`, `theme.js`,
    `effects/` (one global effect per file).
  - `ui/`: presentational primitives (`tokens.css` light and dark, `base.css`,
    `README.md`; `shell/` the TabBar, Sidebar and FocusBar; `charts/`; `gallery/`
    behind `ui-gallery.html`). Nothing in `ui/` imports from state, services or app
    (the dev-only gallery may import `app/theme.js`).
  - `screens/<area>/`: one folder per place or flow (Status says which), and
    `shared/` for what several draw (`TrackerGlyph`, `MissingRecord`, `LoadNotice`).
  - `hooks/` (view hooks over the store), `services/` (PDS, AppView, Bluesky and
    BFF calls), `utils/` (pure models, most asserted by a check script), `state/`
    (`trackerStore.js`, `outbox.js`, `checkinDevice.js`, `spaceStore.js` and small
    stores), `constants/` (`app.js` the name, `kinds.js`, `spaces.js`, the
    presets, `emojis.js`), `config/pdsHosts.js` (Create an account's hosts).
- `oauth-client-backend.js`: the frontend's BFF OAuth client (routes XRPC through `backend/`).
- `api/`: the frontend project's own Vercel functions: `og.js` (the share card,
  Edge) and `share.js` (served at `/s` by `vercel.json`); `docs/OG.md`.
- `public/`: the PWA PNGs (icons, maskable, apple-touch, the notification badge;
  rendered from `scripts/icons/*.svg` by `render-icons.mjs`), `favicon.svg` (the
  mark, an SVG of its own) and `sw-push.js` (reminder pushes, imported by the
  Workbox worker).
- `backend/`: the confidential OAuth client (`@atproto/oauth-client-node`), its own
  Vercel project: `api/oauth/*`, `api/client-metadata.js`, `api/jwks.js`,
  `api/spaces/read.js` (another member's space records), `api/groups/[action].js`
  (Atmosphere Groups: signing in as a group, acting as it, a person's calls to
  a group's host), `api/push/*` (check-in reminders), `api/moderation/report.js`
  (private reports), `api/stripe/*` (supporters), `api/space-notify.js` (at `/xrpc/*`: what a
  PDS calls once registered for someone's inbox: group invites by push);
  `lib/` (`spaces.js` the space credential flow, `group-oauth.js` the
  per-person group sessions, `space-notify.js` the inbox registration);
  `scripts/`
  (the OAuth and VAPID key generators, `check-push.mjs`, `check-spaces.mjs`,
  `check-groups.mjs`).
- `jetstream-consumer/`: the firehose → Supabase worker (registry-driven,
  `src/collections.js`). Not Vercel: a long-running host, deployed in the social phase.
- `mcp/`: an MCP server that reads and logs to your own repo directly (`whoami`,
  `list_trackers`, `get_entries`, `log`, `log_session`, `log_note`, `log_row`,
  `clear_day`; number, time, list and dataset trackers).
- `sql/`: Supabase migrations `001` to `026`: `001`/`002` the BFF session tables
  (required for auth), `010` onwards the AppView's tables and views (`016`
  supporters, `021` moderation, `022` time, `023` game, `026` group
  declarations) and the private tables only the backend touches (`021`'s
  reports, `024`'s push reminders, `025`'s inbox registrations). All objects
  live in a dedicated **`trackerapp` Postgres schema** (see Conventions); what is
  applied where: `docs/SETUP.md`.
- `scripts/`: `validate-lexicons.js`; the check scripts (`check-*.mjs`, under
  Commands); `build-emojis.js`; `icons/` (the SVG masters, `render-icons.mjs`);
  `design/` (`check-tokens.mjs`, `check-controls.mjs`, `shoot-gallery.mjs`,
  `shoot-artboards.mjs`); `preview/`, the headless harness (`shoot.mjs` boots the
  app against a fake BFF and PDS with the artboards' sample account, `fixture.mjs`;
  `socialFixture.mjs`, `appview.mjs` and `socialNet.mjs` fake the AppView, Bluesky
  and other people's repos for `--social`; its `README.md` has the rest).
- `docs/design/`: the design (Concept D): `spec.md` (binding), `architecture.md`,
  `data-map.md`, `plan.md` (build plan, checkboxes), `decisions.md`,
  `reminders.md` (web push), `artboards/` (reference `.dc.html` + `png/` renders).
- `docs/`: `SETUP.md` deploy and config; `SPACES.md` atproto Spaces (private data);
  `GROUPS.md` Atmosphere Groups (groups that are accounts of their own);
  `MODERATION.md` reports, who can like and reply, blocks; `SUPPORTERS.md`;
  `OG.md` share cards; `tracker-framework*.md` the data model.
- `docs/ios/`: the native iOS app (SwiftUI, iOS 27), specs only so far; the
  code will live in `ios/`. `README.md` (start here: Mac setup, the build plan,
  owner decisions), `port/00-conventions.md` (binding over the other specs) and
  `port/01` to `25` (the data layer, design system, screens, HealthKit, App
  Intents and Siri, Foundation Models, Xcode, StoreKit supporters, the Health
  opt-in). It reuses the BFF, lexicons and AppView except two server changes
  (the native sign-in redirect, App Store supporters). A web change that
  alters behaviour or copy a spec quotes should be carried into that spec.

## Commands

- `npm run dev`: the Vite dev server (:3000); `/ui-gallery.html` shows every
  primitive. `npm run build`: the production build (the gallery is not
  included); `npm run preview` serves it.
- `npm run lint:lexicons`: sanity-check the lexicon JSON (record lexicons and the
  two space declarations). `npm run build:emojis` regenerates
  `src/constants/emojis.js` after bumping its data packages.
- Check scripts, `node scripts/<name>.mjs`, each asserting pure models (run the
  ones covering what you touched): check-ins `check-checkin`, `check-checkin-flow`,
  `check-checkin-setup`, `check-reminders`, `check-home`; trackers
  `check-trackers`, `check-tracker-form`, `check-tracker-models`,
  `check-timeprojgame` (time, projects, games), `check-journalboard` (journals,
  boards), `check-connection`, `check-glyphs`; people `check-friends`,
  `check-groups`, `check-spaces`, `check-atgroups` (Atmosphere Groups),
  `check-moderation`, `check-sharing`,
  `check-referrals` (and supporters), `check-you` (You, settings, achievements),
  `check-social-models`; the shell `check-shell` (nav, gate, overlays, keyboard, the update gate),
  `check-welcome` (landing, first run); the harness's fakes `check-preview-social`.
  Plus `scripts/design/check-tokens.mjs` (contrast in both themes, no hex outside
  `src/ui/tokens.css`, no legacy imports), `scripts/design/check-controls.mjs`
  (keyboard, focus and targets in the gallery) and `cd backend && npm run check`
  (the reminder schedule, the space credential flow against `@atproto/space`'s
  verifier, the groups endpoint's guards and scopes).
- `node scripts/preview/shoot.mjs / /friends --size both --theme both`: screenshot
  routes with fixture data. `--all` shoots every route and checks each lands on
  its screen key. Shortcuts look records up (`detail:Run`, `settings:Run/goal`,
  `checkin:evening`, `person:Mira`, `board:<title>`); steps run in order
  (`--click`, `--type`, `--press`, `--goto <path>` without a reload, `--absent`).
  States: `--now <iso>`, `--variant` (`evening:<k>`, `first-run`, `no-checkins`,
  `no-trackers`, `double-stop`, `journal`, `dashboards`, `connected`, …),
  `--logged-out` (the landing, the sign-in, and the public pages read only as a
  visitor: `public-<name>` shots, any write a failure; Sign in, a handle and
  Enter as steps make the round trip), `--booting`, `--updating` (a new build
  installing behind the boot screen), `--spaces`, `--groups` (a fake group host
  with two groups and an invite; `--group-session`, `group:longrun`,
  `group:walkers`), `--social` (a
  fake AppView; `--appview hold|error|empty`, `--unread`, `--referrals <n>`),
  `--pds error|hold[:<who>]` (someone's PDS failing), `--referral`, `--share`,
  `--stripe`, `--report`, `--offline` (implies `--preload`), `--cold`,
  `--first-load fail|hold`, `--fail-writes 5xx|4xx[:<collection>]`. Motion:
  `--motion <ms,...>` shoots frames mid-transition after each step
  (`--motion-rate 0.25` slows the `--dur-*` tokens; `--preload` first). Checks:
  `--expect <key>`, `--expect-path <path>`, `--absent <name|~part|re:…>`;
  `--list` prints what a run would shoot. Everything: `--help` and
  `scripts/preview/README.md`.
- Accessibility (spec §8): add `--axe` (axe-core's WCAG A and AA rules; a
  violation fails the run, `--axe notes` makes it a note), `--aria` (the
  accessibility tree) and `--focus-walk [n]` (a Tab walk; a stop with no ring,
  covered or off-screen, or a trap fails it) to a harness run, then `node
  scripts/preview/a11y-report.mjs <out>` gathers one report. axe-core is not in
  `package.json`: `npm i --no-save --no-package-lock axe-core`.
- `node scripts/design/shoot-gallery.mjs [section]`: shoot the primitive gallery;
  `node scripts/design/shoot-artboards.mjs [regex]`: render the reference
  artboards; `node scripts/icons/render-icons.mjs`: the PWA PNGs. These and the
  harness need Playwright, which is not in `package.json` (a global `playwright`
  or a local `playwright-core`).
- Backend: `cd backend && npm install`; `npm run keys` (OAuth keys), `npm run vapid`
  (VAPID keys); deploy as a separate Vercel project (Root Directory = `backend/`).

There is no test suite beyond those scripts; a screen is checked by shooting it in both themes and sizes and reading the PNGs against its artboard.

## AT Protocol model (read before touching auth/data code)

handle → DID (`com.atproto.identity.resolveHandle`) → DID doc (did:plc via the
PLC directory; did:web via `.well-known/did.json`) → PDS endpoint (`#atproto_pds`).
Writes go to the user's PDS via `com.atproto.repo.*`. Personal reads come from the
PDS; aggregated social reads come from the Supabase AppView.

- **Auth = BFF.** The browser never holds OAuth tokens. `oauth-client-backend.js`
  talks to `backend/` (`/oauth/login`, `/oauth/callback`, `/oauth/session`,
  `/oauth/proxy` with `X-XRPC-Method`, `/oauth/upload-blob`, `/oauth/logout`). All
  feature code uses `oauthClient.agent.com.atproto.repo.*` so the auth backend is
  swappable. The sign-in's return address carries a one-time nonce
  (`?signin=`) the browser kept, and `initialize()` takes the `?session=&did=`
  only with it, so a shared link carrying someone's session signs nobody in.
- **Identity** is user-configurable: never hardcode `plc.directory` or the AppView;
  go through `src/utils/plcDirectoryService.js` / `appViewService.js`.

## Tracker data model (substrate × input method × goal)

Trackers were recut from five "kinds" (habit/target/average/project/logbook) into a
**two-axis model**. Read `docs/tracker-framework.md` (design rationale) and
`docs/tracker-framework-build-spec.md` (the definitive implementation contract:
resolved decisions R1–R16, final API, file ownership) before touching any
tracker/entry/goal code.

- **Substrate**: what an entry fundamentally *is*; the tracker "type", each with its
  own collection. Six (`SUBSTRATE_ORDER`): **`number`** (`to.atpota.tracker.number`,
  absorbs the old habit/target/average), **`time`** (`to.atpota.tracker.time`,
  start/stop-clock sessions bucketed by category), **`list`**
  (`to.atpota.tracker.list`, absorbs logbook + adds a Choice/vocabulary mode),
  **`dataset`** (`to.atpota.tracker.dataset`, typed multi-field rows via
  `#field`/`#rollup`), **`game`** (`to.atpota.tracker.game`, scorecard matches of
  rounds, solo or against an opponent, `sql/023`), and **`project`** (milestones,
  optionally linked to other trackers).
- **Input method**: a UX affordance *over* a substrate, never a separate type:
  number = toggle/counter/value/rating; time = clock; list = note/composer/choice;
  dataset = form; game = scorecard; project has none (milestones only).
  Count-vs-measure is just an input method. `src/constants/kinds.js` (filename kept
  by design) exports `SUBSTRATE_META`/`SUBSTRATE_ORDER`/`INPUT_METHODS`/
  `GOALS_FOR_INPUT` and the predicates (`substrateOf`/`inputMethodOf`/`goalOf`/
  `usesDayRkey`/`usesTidRkey`/`isConnectable`/`isChallengeEligible`). The in-memory
  field is **`tracker.substrate`** (was `tracker.kind`); the `entry` lexicon field is
  still named `trackerKind` but its value is now the substrate string
  (`number`/`time`/`list`/`dataset`/`game`).
- **Goal**: an *optional* embedded `goal` object (shared `#goal`/`#cadence` def,
  byte-identical across number/time/list/dataset/game), editable anytime. Types:
  **none** (absent) / **streak** / **reach** / **range** / **limit**. Target, Total,
  and Average are all `reach` with a different `aggregation` (latest/sum/mean). Goal
  status is **derived, never stored** via the pure `src/utils/goals.js#deriveGoalStatus`;
  the no-goal sentinel returns `met:null` (never `true`), so open and linked trackers
  never read as complete.

The old habit/target/average/logbook lexicons are **deleted** (`sql/019_substrate_recut.sql`).
The consumer registry indexes all six tracker collections. The MCP server (`log`,
`log_session`→time, `log_note`→list, `log_row`→dataset) and Settings' Agent access
cover number, time, list and dataset, not game or project.

## Conventions

- **Design:** read `docs/design/spec.md`, `architecture.md` and `src/ui/README.md`
  before writing any JSX or CSS, and the artboard for the screen you are on.
  Build screens from the `src/ui/` primitives. Never hardcode a hex: tokens
  live in `src/ui/tokens.css` (light and dark). A tracker's colour is its
  `color` field (label ids brick/slate/mustard/moss/plum/kraft, else grey), read
  through `utils/trackerGlyph.js#colorIdOf` (over `utils/labels.js#labelOf`) and set
  as `data-label` so the `--l-*` roles pick it up; its glyph is
  `utils/trackerGlyph.js#glyphNameFor`, drawn by `screens/shared/TrackerGlyph.jsx`,
  the same on every screen. Status is never a colour. Verify a screen with the
  preview harness in both themes, not by eye.
- **Lexicon namespace** is centralized in `TRACKER_COLLECTIONS`
  (`src/services/trackerService.js`: the six substrates, `entry`, `folder`, the
  social collections, the boards, and the singletons; `checkins` and `checkin`
  differ by one letter, so always go through the keys) and `SPACE_TYPES`
  (`src/constants/spaces.js`), the consumer registry
  (`jetstream-consumer/src/collections.js`), the MCP server (`mcp/src/rkey.js`), and
  the SQL `collection` filters. Literal copies also sit in `backend/lib/config.js`
  (the `space:` scopes), `backend/lib/push.js`, `src/utils/notifications.js`,
  `src/utils/landingSample.js`, the preview fixtures and the check scripts, so
  renaming `to.atpota.tracker.*` touches those too. (The base OAuth scope is the blanket
  `atproto transition:generic`; with `ENABLE_SPACES` the backend adds two `space:`
  grants naming the space types, and with `ENABLE_GROUPS` the member-side
  `space:org.atgrp.*` and `rpc:org.atgrp.*` grants; granular `repo:<nsid>`
  scopes are for later. See `backend/lib/config.js`.)
- **Supabase schema:** all tracker DB objects live in a dedicated **`trackerapp`
  Postgres schema** (object names keep the `trackerapp_` prefix; the project is
  shared with Anisota in `public` and the aturi app in `aturi`). Every Supabase
  client sets `db: { schema: 'trackerapp' }` (backend `lib/supabase.js`, consumer
  `src/db.js`, frontend `src/services/supabase.js`), so `.from('trackerapp_*')` /
  `.rpc('trackerapp_*')` resolve there. The schema must be added to the project's
  API "Exposed schemas" for PostgREST to serve it (a dashboard step, not SQL).
- **Numbers** are scaled integers (`utils/scale.js`); ATProto has no float type.
- **Entries.** `number` entries upsert one datapoint/day via the deterministic per-day
  rkey (`utils/tid.js#deterministicEntryRkey`). **`time`, `list`, `dataset` and
  `game` are the exception:** they append with fresh TID rkeys (many per day). A
  `time` session carries `value` = duration in whole seconds (scale 0, a REAL value
  that sums cleanly) plus `startedAt`/`endedAt` and its category in `choice`; a
  `list` entry carries `value:1`; a `dataset` entry OMITS `value` and carries
  `fields[]` (a phantom `value:1` would corrupt `SUM(value)` leaderboard/leveling
  math); a `game` match carries its `rounds[]`, an optional `opponent` and `result`
  (win/loss/draw), `startedAt`/`endedAt` (no `endedAt` = still in play) and an
  optional denormalized total in `value` (game stays out of the SUM leaderboard).
  The `entry` lexicon gained optional `choice` (Choice mode + time categories),
  `fields[]` (dataset rows), `startedAt`/`endedAt` (time sessions, game matches) and
  `rounds`/`opponent`/`result` (game matches).
- **Project milestone edits** are whole-record puts through the store's `putProject`
  (optimistic, through the outbox, so edits coalesce last-write-wins; a project in a
  space is written back into that space). A milestone may carry a `trackerUri`
  linking a goal-carrying tracker; linked completion is **derived, never stored**
  (the `stripLinkedDone` chokepoint keeps `done` off linked rows, and
  `keepReachableLinks` drops a link the leak rule forbids) and auto-completes when
  the linked goal is met, with a broken-link state when the target is
  missing/goalless.

## Privacy

All PDS records are world-readable and on the firehose. `visibility:'unlisted'` only
keeps a tracker off this app's **broadcast surfaces** (the global activity feed and
public profiles); it is **not** encryption. The consumer ingests **all** records
into the AppView; `visibility` is a *discoverability* flag applied at the surface
(feed/profile queries filter `visibility='public'`), while social contexts a user
opts into (challenges, shared trackers) and their own views read regardless. AppView
reads are permissive (the data is already public on the firehose). Some contexts
(joining a challenge, sharing a tracker) imply sharing, so those flows shouldn't
offer 'unlisted'. Surface this honestly in user-facing copy. The UI's three words
are **Public**, **Off your profile** (`unlisted`) and **A private space** (spec §7).

The check-in setup and each occurrence are public records too; a check-in's clock
times, random window and Later stay on the device (D-1, D-2), unless a reminder is
turned on, which sends that check-in's times to the app's server
(`docs/design/reminders.md`). Follows, likes, blocks and referrals are public
records; a report is deliberately not a record (see Moderation).

**The one exception is a space** (atproto Spaces / permissioned data: see below
and `docs/SPACES.md`): a record written to a permissioned repo is genuinely off
the firehose, so no relay, AppView or other app crawls it. It is still **access
control, not encryption** (the PDS and every app a member signs in to read it in
clear), so the honesty rule gets *stricter* there, not looser. Never call a space
encrypted or private-from-your-host; `SPACE_COPY.notEncrypted` is the one
sentence every surface offering a space must show. An Atmosphere Group keeps
what's in it in spaces too, under the same rule (its page shows the sentence).

## Frontend state & offline

- `src/state/trackerStore.js` is the optimistic, **offline-first** store: mutations
  update local state instantly, persist a localStorage snapshot (instant cold
  paint), and enqueue a durable op in the IndexedDB **outbox** (`src/state/outbox.js`).
  A background flush drains the outbox to the PDS when online; offline changes
  sync on reconnect (`resync` = flush then load). Only permanent (4xx) writes are
  dropped (then we reload to reconcile); transient/offline failures stay queued. A
  tracker write refused for good is remembered (`state.refused`, `wasRefused`,
  `claimRefused`), so its page says it wasn't saved rather than that it is gone;
  `state.retrying` is true while a load runs again after a failed first load.
- Outbox ops are keyed `did::collection::rkey` (`did::space::collection::rkey` in a
  space), so repeated edits to one record coalesce (last-write-wins).
  `src/state/syncStore.js` drives the offline/syncing words (`app/SyncStatus.jsx`:
  on a phone a line under the page title or in a flow's top bar, on desktop under
  the account in the sidebar; nothing when synced).
- **A failed load is never read as none** (architecture rule 9). An absence (no
  challenges, no blocks, a missing tracker) is said only once a whole load this
  session came back (`hooks/useOwnRecords.js`, `utils/ownRecords.js`,
  `utils/trackerPage.js#missingState`); until then a screen waits, or says it
  didn't load with Try again (`hooks/useLoadRetry.js`, `state/loadErrorStore.js`,
  `screens/shared/LoadNotice.jsx`).
- **Installable PWA:** `vite-plugin-pwa` (the manifest's name and description from
  `src/constants/app.js`, its theme and background the check-in ink `#17161D`, icons
  in `public/`; a Workbox SW with `navigateFallback` for offline launch, importing
  `public/sw-push.js`; `/s` and `/api/` never fall back to the shell). The app shell
  is precached; data comes from the IndexedDB/localStorage caches offline. At
  launch the update gate (`utils/updateGate.js`, anisota's splash update gate)
  asks for a new build beside the session check and, when one is installing,
  holds the boot screen and reloads behind it, so a stale cache never draws the
  old build first (a hold past 1.5s reads "Updating the app" where the sync
  words go); it fails open (offline, a first visit, the OAuth return, a
  budget run out) and is sealed once the app is drawn. After that a new
  version waits while a flow or an editor (a check-in's setup, Edit profile, a
  tracker's settings), first run or an overlay holding a draft is open
  (`hooks/useAppUpdater.js`, `utils/permalinks.js#isFlowPath`). On an
  iPhone's home screen (iOS 26, WebKit 301108) the viewport launches short by
  the status bar while the page is shorter than the screen, floating the tab
  bar; `ui/base.css` keeps `html` at least the screen's height in
  `display-mode: standalone`.
- **Layout:** spec §4. Under 1000px a four-tab bar; from 1000px a sidebar.
  Flows (a check-in and its summary, New tracker, New challenge, New group, and
  first run, which the gate draws rather than a route) use `FocusLayout` with a way
  out (`Esc`). Signed out, a public page uses `PublicLayout` (no tabs, no
  sidebar, one bar with the way in). Every screen's root is `<main id="main"
  data-screen="…">` with one `h1`; `<html data-app>` holds the gate phase.
- **Copy earns its place** (spec §7): a note under a row, a
  section note or a lede stays only when it changes what you do: a lock and
  its reason, a consequence the control cannot show (an irreversible count,
  the honest public-record sentence once per screen, `notEncrypted` beside a
  space), or a reading (a count, a scope, a handle). Never explain the design
  to the user ("every setting is a row", "colour names the track"), restate
  the row, reassure about internals, or cross-reference another screen. And
  **one fact, one place**: a figure the head carries is never repeated by a
  row, a note, the spec line or a percentage elsewhere on the screen.

## Status

Where the build stands is in `docs/design/plan.md` ("Next session: start here"):
Phases 1 to 6 of Concept D are built (P6.19, the signed-out public pages,
last), and Phase 7 is the docs, the installed app and an accessibility pass.
Underneath: the lexicons, BFF auth, the Supabase AppView schema, the Jetstream consumer
(authored, not deployed) and the optimistic offline-first data layer. Each
paragraph below gives the data-layer facts, then where the UI lives;
`docs/design/data-map.md` lists every screen's store, service and util calls.

**Shell.** Four places, Home · Trackers · Friends · You (`ui/shell/navIcons.jsx#DESTINATIONS`):
a TabBar under 1000px, a Sidebar from 1000px (`app/Shell.jsx`: the places, New
tracker with `N`, the next check-in on pages other than Home, your account, the
sync words). The app-wide effects mount in `AppRoot`, above the gate
(`app/effects/`, `app/OverlayHost.jsx` and a few hooks): the router bridge,
preferences, toasts, the overlay host, the level, goal and double-stop watchers,
the celebration, the sign-in and failed-load prompts, the foreground resync,
reminders, the updater and the keyboard layer (`N`, `/` search, `Space` on Home,
the check-in's keys; single-character keys only
while this device's Keyboard shortcuts setting is on, D-17). App-wide sheets open
through `app/overlays.js`: the log sheet (`openLogSheet`), the report sheet
(`openReport`) and the Bluesky composer (held while a check-in's cards are up).
Route changes move by what they are (spec §3.5): `app/pageTransition.js`
names the kind (a page further in slides over the last, Back reverses it,
another place crossfades, a flow rises and falls, New tracker's steps slide,
the same screen never moves) and `app/viewTransitions.js` draws it with the
View Transitions API through the router's `navigate` (the tab bar, sidebar,
running clock and toasts hold still; a screen whose code isn't loaded yet
changes at once; nothing under reduced motion); first run's and Start
something together's steps use its `stepTransition`. Routes
(`app/routes.jsx`): `/`; `/check-ins`, `/check-ins/:id`; `/trackers`,
`/trackers/board`; `/friends`, `/friends/groups`; `/challenge/:did/:rkey`;
`/activity/:did/:rkey`; `/profile` (You), `/profile/edit`, `/profile/:actor[/:tab]`;
the record permalink `/profile/:actor/:nsid/:rkey[/history|/log|/edit[/:section]]`
and its `/space/…` form (`app/RecordRoute.jsx`: a tracker, a challenge or an entry);
`/settings` with `/blocked`, `/spaces` and `/invites`; `/notifications`,
`/achievements`, `/leaderboard`; the flows `/check-in/:id[/done]`, `/trackers/new/*`,
`/friends/groups/new`, `/friends/groups/new-group`; `/sign-in` and
`/create-account`, which go to `/` once signed in. The legacy paths redirect
(`/feed`, `/insights`, `/challenges`, `/folder/*`, `/log`, `/quick-log`, `/record`).
Signed out (`app/gate.js#signedOutView`) a profile and its tabs, a tracker and its
`/history`, a challenge and a check-in are public pages (`app/nav.js#publicPageOf`):
the route renders as signed in and `Shell` draws it in `app/PublicLayout.jsx`, no
places, no account, no shortcuts, under one bar (`app/PublicBar.jsx`: Create an
account and Sign in, the foot on a phone, a banner with the brand on desktop).
`/` is the landing, `/create-account` Create an account, and every other address
shows the sign-in there.

**Check-ins** (D-1, D-2, D-11, D-15). `to.atpota.tracker.checkins` is a singleton
(rkey `self`): each check-in's id, name, ordered trackers and the *shape* of its
schedule (`anytime`, `times`, `random`, `count`: `utils/checkin.js#SCHEDULE_KINDS`),
plus `pausedUntil`/`pauses`. `to.atpota.tracker.checkin` is one record per
occurrence (rkey `<id>-<YYYY-MM-DD>-<n>`: `answered`, `skipped`, `entries`,
`startedAt`/`finishedAt`); streaks and "done" read these. The answers are ordinary
`…entry` records and a "No run today" skip is never an entry. Clock times, random
windows, reminder choices, Later and Let go stay on the device
(`state/checkinDevice.js`, keyed by DID). A tracker's check-in question is its
optional `prompt`. A check-in never asks about a space, connected or archived
tracker (`utils/checkin.js#queueFor`). The consumer ignores both collections.
Check-ins are optional (D-15): everything can be done from Trackers. UI: Home
(`screens/home/`, `utils/homeModel.js`: the hero for the next one, the rest as rows,
today and the week, the bell and `+ Log`), the check-in `/check-in/:id` and its
summary (`screens/checkin/`, `hooks/useCheckinFlow.js`, `utils/checkinFlow.js`),
the list `/check-ins` and a setup `/check-ins/:id` (`screens/checkins/`,
`utils/checkinSetup.js`). **Reminders** are web push, per check-in and per device
(`screens/checkins/Reminders.jsx`, `hooks/useReminders.js`, `services/pushService.js`,
`backend/api/push/*`, private tables in `sql/024`, `public/sw-push.js`; off until
the backend has its VAPID keys, `CRON_SECRET` and Supabase;
`docs/design/reminders.md`).

**Trackers.** The list `/trackers` (`screens/trackers/Trackers.jsx`) groups every
tracker by the check-in that asks for it, or by folder (`?group=folder`, D-13);
each row reads its figure and takes its one-tap action; search covers name and
description; archived trackers wait, folded, at the foot. The board
`/trackers/board` (`Board.jsx`) draws a tile per tracker, with the inspector beside
it from 1000px, and holds the custom boards (see Boards). A tracker's page is its
public permalink (`screens/tracker/Tracker.jsx`, `TrackerBody.jsx`, `TrackerFoot.jsx`;
the whole history at `…/history`, `History.jsx`; someone else's tracker is read
only with Track this too, `RemoteTracker.jsx`). Settings at `…/edit[/:section]`
(`TrackerSettings.jsx`, `settings/Sections.jsx`: Details · How you log it · Goal ·
Check-ins · Sharing · From another app · More) wait for one Save, which writes only
what changed (`hooks/useTrackerSettings.js`, `utils/trackerForm.js`); `inputMethod`,
the rating range, `scale` and a dataset's or game's stored column keys lock once
entries exist (changing them would re-read stored values;
`utils/trackerForm.js#locksFor`). More holds Duplicate (`copyTracker`), Archive or Unarchive,
Export CSV/JSON (`utils/exportData.js`) and Delete, which also deletes the
tracker's entries from the PDS and says how many. New tracker is a flow at
`/trackers/new` (`screens/create/`): What kind (nine kinds plus From another app,
`utils/trackerForm.js#KINDS`) · Details · Goal · When and who, or every setting on
one page at `/trackers/new/all`. **Folders** (`…folder`, embedded member AT-URIs,
same repo only) have no screen of their own: they are made and edited on the list
grouped by folder (`FolderTools.jsx`), and a folder's link opens Trackers. A
tracker's optional emoji (`icon`, offered as suggestions from its
name, `utils/emojiSearch.js`) is never drawn: it and the name only pick the line
glyph (`utils/trackerGlyph.js`).

**Logging outside a check-in** is the log sheet (`screens/log/LogSheet.jsx`,
`LogBodies.jsx`, `JournalBody.jsx`; `openLogSheet(trackerUri, { date })`), opened
from Home's `+ Log` (a tracker picker first), a tracker's foot, a challenge's
page, a time tracker's Add past, a game's Log a past one and History's Edit. It picks the day (Today, Yesterday or a date), so it logs
past days too. A number tracker writes through `logNumber`, `tapToggle`,
`stepCounter`, `clearDay` and `editDay` (one entry per day); the other substrates
through their rkey-addressed actions below, which the per-day paths refuse.

**Projects** (`…project`, no entries): its `milestones[]` (see Conventions), each
optionally linked to a goal-carrying tracker. On its page: the steps as
checkboxes, a linked step ticking itself (read only, with Relink when the link is
broken), the pace against the finish-by date, and Edit steps (rename, Move up and
Move down, link, unlink, remove with Undo) (`screens/tracker/project/`,
`hooks/useProjectSteps.js`, `utils/projectSteps.js`). Project has no goal of its own.

**Auto-tracking (connections).** A **`number`** tracker (Number-only,
`isConnectable`) can pull its data from another collection in the user's own PDS
instead of manual logs, e.g. `app.bsky.feed.post` for "Social posts" or
`fm.teal.alpha.feed.play` for "listen to 100 artists". Config is an embedded
`connection` (`collection` NSID + `metric` count/distinct/sum + optional `field`
dot-path, `dateField`, AND-ed `filters`, plus `connectedAt`/`backfilledAt`); the
`number` lexicon carries `#connection`/`#connectionFilter`, a filter being
`{ path, op, equals }` with `op` ∈ `eq`/`neq`/`contains`/`exists`/`absent` (string
comparison, arrays element-wise; e.g. count a post only when `embed.$type` is
`app.bsky.embed.external`). `services/connectionService.js` reads the source
with `com.atproto.repo.listRecords` (world-readable, through the BFF proxy), lists
the repo's collections with `describeRepo` and suggests field paths from a sample
page (`fetchSampleFields` + `utils/connection.js#flattenPaths`); the pure
`utils/connection.js` maps records → one `{date,value}` per **local** day, with an
optional `since` window. `metric:distinct` counts newly seen values per day, so
with a Sum goal it is a cumulative unique total. Connected trackers
**materialize real `…entry` records** (`auto: true`; `backfill: true` for imported
days before `connectedAt`): `trackerStore.syncConnectedTracker` reconciles,
enqueuing only the diffs on the deterministic day rkey through the outbox and
touching only entries it owns (`value.auto`), so manual logs are safe.
**Forward** mode (`since = connectedAt`, deletes allowed in the recent window)
runs after every `load()` (`syncAllConnections`); **history** mode (the whole
collection, additive only, since a paging cap must not prune old days) is opt-in
and stamps `backfilledAt`, so a new connection never imports the past until asked
(`backfillWithFeedback`). The store's actions are `connectTracker`,
`disconnectTracker`, `refreshConnection` and `backfillConnectedTracker`. Manual
logs are refused while connected (a toast), and disconnecting keeps what was
counted; an entry edited by hand afterwards drops `auto` but keeps `backfill`.
Duplicate re-stamps `connectedAt`; an edit that keeps the same collection keeps
it. UI: From another app in New tracker
(`?kind=auto`) and in a tracker's settings (`settings/ConnectionFields.jsx`,
`ConnectionSection.jsx`, `hooks/useConnectionForm.js`, `utils/connectionForm.js`),
with a live preview over the whole collection and Bring in past history (off by
default). The consumer indexes `auto`/`backfill` into `trackerapp_entry_records`
(`sql/015`), and the feed queries and your own items in Friends' All exclude
`backfill=true` (`utils/feedItem.js`).

**Time** (`to.atpota.tracker.time`, `sql/022`): Toggl-style sessions on a
start/stop clock, bucketed into per-tracker categories; one input method (`clock`;
the old number-substrate `timer` input is gone). Sessions reuse `…entry` (TID rkey,
`trackerKind:'time'`, `value` in whole seconds, the category in `choice`,
`startedAt`/`endedAt`; a session crossing midnight belongs to `startedAt`'s local
day). The running clock is a PDS singleton, `to.atpota.tracker.timer` (rkey `self`,
consumer-ignored), so it syncs across devices: `state.runningTimer` (loaded in
`load()`, in the snapshot); `startClock` writes the singleton through the outbox,
`stopClock` (single-flight) turns it into the session and deletes it,
`cancelClock` deletes without committing; a start and stop before a sync coalesce
on the `…timer/self` key. **One global clock:** starting any clock stops and logs
the one running. A clock on a tracker in a space never writes the singleton: it
stays on this device (`isLocalClock`, "Only on this device"). **Double stops:** two
devices stopping the same clock write two sessions sharing its `startedAt`;
`analytics.findSessionConflicts` finds them, `state.timerConflicts` drives a
one-time toast (`ReconcileTimerWatcher`), and `resolveTimerConflict` deletes the
losers. Goals evaluate on summed seconds per local day (`goals.js#resolveSeries` →
`analytics.dailyDurationTotals`): streak, reach (sum or mean), limit; no range.
`utils/duration.js#formatDuration` formats seconds. Challenge-eligible, not
connectable, no photos; XP per active day. The consumer promotes
`started_at`/`ended_at`/`categories`; the MCP server has `log_session`. UI:
`app/RunningClock.jsx` shows the running clock anywhere (above the tab bar on a
phone, sticky at the top on desktop, hidden on its own tracker's page: the name
opens the tracker, a category select, Stop); the tracker page's
`screens/tracker/time/` (`TimeTop`: the clock running here or a double stop to
resolve, `ReconcileCard`; `TimeParts`: this week by category, today's sessions;
`TimeFoot`: the category, Start or Stop, Add past through the log sheet);
categories are edited in `settings/CategoryEditor.jsx`, shared with New tracker.

**List** (`to.atpota.tracker.list`, absorbs the old logbook): a timestamped journal
about one subject, input methods note, composer and choice (a fixed `vocabulary`).
Entries reuse `…entry` with a TID rkey, `trackerKind:'list'`, `value: 1` always (so
count/streak/leaderboard math stays uniform), the text in `note` + an optional
`title` (30000 bytes/3000 graphemes) and an optional `choice`. List and dataset
entries take up to 4 images (`#image`: blob ≤1MB + alt; `utils/images.js`
downscales to ≤2048px JPEG and uploads through the BFF, so photo entries need a
connection while text-only ones ride the outbox), shown through public
`com.atproto.sync.getBlob` URLs on the owner's PDS (`resolveImageUrl`, PDS cached
per DID). Store: `addListEntry`/`editListEntry`/`deleteListEntry`. Analytics:
`analytics.dailyItemCounts` and `distributionByChoice`. The consumer indexes
`title`/`choice`/`fields` into entry rows; the MCP server's `log_note` targets
list. UI: the journal on the tracker page (`screens/tracker/journal/`: by day, the
photo viewer, Edit through the log sheet, Delete with Undo, or a confirm without
Undo for an entry with photos), and the composer in the log sheet
(`screens/log/JournalBody.jsx`, `hooks/useImageDrafts.js`). No photos in a space
(`utils/journal.js#SPACE_PHOTOS`).

**Dataset** (`to.atpota.tracker.dataset`): a typed multi-field tracker, each entry
a row of defined columns (a workout: exercise/sets/reps/weight). The record holds
an ordered `fields[]` (`#field`: `key`/`label`/`type` ∈ number|text|choice|rating|
duration|toggle, + unit/scale/vocabulary) and optional computed `rollups[]`
(`#rollup` `{key,label,expr}`, e.g. `reps * weight`, evaluated by a whitelisted
shunting-yard parser in `analytics.js`: no `eval`/`new Function`). Entries share
List's plumbing (TID rkey, many per day) but **omit `value`** and carry `fields[]`
(`#fieldValue`: `{key, value?/text?/choice?}`); `addRow`/`editRow`/`deleteRow`. A
goal binds to a numeric field, a rollup or the row count via `goal.basis` + `key`.
UI: the form in the log sheet (`screens/log/LogBodies.jsx`) and the check-in's
workout card (`screens/checkin/WorkoutForm.jsx`); the columns and totals in
`settings/FieldsEditor.jsx`, the goal's binding in `settings/GoalFields.jsx`.

**Games** (`to.atpota.tracker.game`, `sql/023`): a scorecard: `roundFields` (the
per-round columns), `scoring` (which column totals a match and who wins), `format`
(`solo`|`versus`), `resultMode` (`derived`|`manual`|`none`) and `entryMode`
(`generic`|`cricket`, darts Cricket). Matches are entries (see Conventions). Store:
`startGameSession`, `addGameRound`/`editGameRound`/`deleteGameRound`,
`endGameSession`, `setGameResult`, `setGameOpponent`, `cancelGameSession`,
`deleteGameSession`, `logGameSession` (a past match). Goals: streak, or reach on a
count of matches. XP per active day; challenges on-device only. UI: the tracker
page's `screens/tracker/game/` (`GameTop`: the match in play and its scorecard;
`GameParts`: the record and head to head; `GameFoot`: Start a match, Log a past
one, or End;
`MatchSheet`), and the scorecard editor shared by New tracker and settings
(`settings/GameEditor.jsx`, templates in `constants/gamePresets.js`; the format and a
cricket scorecard fix once matches exist, `utils/gameScorecard.js#gameLocks`);
`utils/game.js`, `utils/cricket.js`.

**Boards (custom dashboards).** A `to.atpota.tracker.dashboard` record holds a
title and an **ordered array of widget AT-URIs** (the folder pattern); each
`to.atpota.tracker.dashboard.widget` backlinks to its `dashboard` and the
`tracker` it charts, with a `type` (heatmap/line/area/bar/stat) and an embedded
`config` (rangeDays, period, aggregation, stat, showGoal, color). Both are
personal report records the consumer ignores, kept in the offline-first store
(`createDashboard`/`createWidget`/`reorderWidgets`/…). No chart may name a space
tracker (`sameRepo`). The pure `utils/analytics.js` maps entries → real (unscaled)
series, period buckets and calendar cells, `utils/metrics.js` gives streak/rate
stats, and `utils/charts.js` + `utils/dashboard.js` pick each tile's words and
drawing. UI: the Board Select on `/trackers/board` (`?board=<rkey>`, D-4): New
board, Rename, Delete, Add a chart, Arrange, a chart's sheet (`screens/boards/`),
drawn with `ui/Tile` and `ui/charts` (`TrendLine`, `MiniBars`, `HBar`, the
calendar), with Share to Bluesky in a board's More and a chart's sheet.

**Friends and the social graph** (`sql/014`). **Follows** (`…follow`, subject = a
DID) and **likes** (`…like`, subject = a durable AT-URI + denormalized
`subjectDid`/`subjectCollection`) are written to your own repo with a
deterministic rkey (one per target, so they toggle cleanly) and kept optimistic in
the store; **replies reuse `…comment`** with `subjectCollection = …entry`. The
consumer indexes them into `trackerapp_follow_records`/`trackerapp_like_records`
and derives `follow` + `like` notifications. The feeds read the AppView
(`services/feedService.js`, `enrichEntries`; paged on an `indexed_at` cursor),
public entries only, `backfill` excluded, blocks dropped both ways. UI: Friends at
`/friends` (`screens/friends/`): Following | All | Discover, one card per person
per check-in session with likes and replies (`FriendCard`, `FeedThread`, the
thread inline on desktop; `utils/friendsFeed.js`, `hooks/useFriendsFeed.js`), Find
people, Invite, the groups strip and "You follow them on Bluesky" (`BlueskyCard`).
All also carries your own public check-ins from the store (never a space
tracker's). Discover lists other people's public trackers, each a Track this too
away (`trackToo.js` → `copyTracker`). One entry and its thread is
`/activity/:did/:rkey` (`Activity.jsx`, `hooks/useActivityItem.js`).

**Challenges and groups.** `…challenge` + `…challengeParticipant` are
**goal-driven and all-substrate** (`isChallengeEligible`: all six): a challenge
embeds a `substrate`, the shared `#goal` and a cloneable `template` (the old
challenge-level `metric`/`rule`/`targetValue` fields are gone), and standings
rank progress toward that goal through the same `deriveGoalStatus` trackers use
(number reach/streak/…, list, dataset field/rollup, project milestone
completion). Joining (D-3) counts it with a compatible tracker of yours by default
(`utils/challenge.js#compatibleTrackers`, `joinChallenge`), else a fresh public
tracker cloned from the template (`joinChallengeByClone`); `challengeSelfProgress`
derives your own standing on-device. Invites search Bluesky
(`app.bsky.actor.searchActorsTypeahead` on the public AppView) and build an
advisory `allowlist` of DIDs. Public standings read the
`trackerapp_challenge_leaderboard` matview (`services/challengeService.js`;
number/list in `sql/020`, time added in `sql/022`); dataset, game, project and
range/limit ordering are on-device self-progress, and the public board stays dark
until the consumer deploys. A private group's board is assembled from its members'
repos and works today (see Spaces). Notes on a challenge are `…comment` with
`subjectCollection = …challenge`. UI: Groups and challenges at `/friends/groups`
(`screens/groups/Groups.jsx`; a group's page at `?group=<space uri>`,
`GroupPage.jsx`), Start something together at `/friends/groups/new`
(`NewChallenge.jsx`: what it counts, the rules, who it is for, then invite), and a
challenge at `/challenge/:did/:rkey` (`screens/challenge/`: `JoinSheet`,
`InviteSheet`, `Notes`; the owner's edit and its locks in `utils/challengeEdit.js`).

**Notifications.** The consumer's `notify()` hooks derive `trackerapp_notifications`
rows: `challenge_invite`, `challenge_join`, `comment`, `follow`, `like` and
`referral` (never for a block). Atmosphere Groups add rows of their own that need
no AppView (`utils/atgroups.js#groupNotifications`, merged in the store): an
invite, being let in, people waiting to join a group you run; each opens the
group. UI: `/notifications`
(`screens/notifications/Notifications.jsx`: by day, each line opening its subject,
`utils/notifications.js#targetFor`), reached from Home's bell and the You rows;
read state is per device (`state/notificationStore.js`), and the unread count
badges the You tab.

**Public profiles.** `/profile/:actor[/:tab]` (`screens/profile/Profile.jsx`; a DID
or a handle; your own goes to You): the head (avatar, name, handle and bio with
the custom profile winning field by field, the level chip, the streak only when
they show it, D-10, followers and following as their own lists
`/profile/:actor/followers|following`, Follow, Share, and More with report, block,
invite to a challenge, open on Bluesky), then Trackers | Check-ins | Badges
(`utils/friendsProfile.js`). Everything shown is public: from the AppView
(`feedService.loadUserFeed`, `loadPublicTrackers`, the follow lists from
`trackerapp_follow_records` resolved through `getProfiles`) or straight off their
PDS, and each part says it is coming online while the AppView is dark. The
**supporter badge** reads the public `trackerapp_supporters` table
(`feedService.loadSupporterSet`, `hooks/useSupporters.js`) and shows beside names
on feed cards, replies, the leaderboard, You and the profile head
(`screens/you/SupporterBadge.jsx`).

**Custom profile (own your identity).** A singleton **`to.atpota.tracker.profile`**
record (rkey `self`, consumer-ignored) mirroring `app.bsky.actor.profile`
(`displayName`, `description`, `avatar` + `banner` blobs ≤1MB, downscaled via
`utils/images.js#uploadBlobImage`), so users without a Bluesky profile still get a
real identity. Display is **per-field fallback** (`utils/profile.js#effectiveProfile`):
the custom record wins field by field, else the Bluesky profile (the session for
your own, `getProfiles` or a public `getRecordFromPds` read for others); blob refs
resolve through `hooks/useAvatarUrl.js`. Offline-first like every singleton:
`trackerService.loadProfile`, `trackerStore.saveProfile` (merge-write; a `null`
field clears it; the blob is uploaded first, then the record rides the outbox),
`importBskyProfile` (copies the Bluesky record, re-referencing its blob CIDs) and
`getBskyProfileRecord`. UI: `/profile/edit` (`screens/you/EditProfile.jsx`,
`hooks/useProfileDraft.js`: avatar, banner, name, bio, Import from Bluesky),
others' profiles through `hooks/useUserProfile.js`, and first run's profile step.

**Settings and preferences.** A singleton `…preferences` record (rkey `self`,
consumer-ignored) holds `theme`, `haptics`, `defaultVisibility`,
`defaultEngagement`, `showStreak`, `onboardedAt` and `autoShareEnabled` (the
store writes it; the lexicon doesn't declare it yet), written through
`trackerStore.savePreferences` (merge, outbox). Local storage is only the
pre-paint copy of the theme (`index.html`'s inline script, `app/theme.js`); the
record is the source of truth, applied by `app/effects/PreferencesSync.jsx`
(theme, haptics). `hand`, `scheme`, `uiStyle`, `quickLog` and `navOrder` stay in
the lexicon, but nothing in the UI reads or sets them (D-12): there is no
handedness, tab-order or colour-scheme setting. Keyboard shortcuts are per device
(D-17). UI: You (`/profile`, `screens/you/You.jsx`: the head, followers and
following, the level card and badges, then the settings rows) and `/settings`
share `screens/settings/SettingsRows.jsx` (Check-ins, Pause check-ins, New
trackers start as, Who can like and reply, Show my streak on my profile, Private
spaces, Theme, Keyboard shortcuts, Notifications, Blocked accounts, Your data,
Support the app, You were invited, Invite friends, Sign out; a row with nothing
behind it is left out, and You shows Private spaces only where spaces work);
Settings adds Post to Bluesky as you log, Vibrate on a tap (where the device can),
Agent access, Replay first run and the version. Your data downloads the whole account as JSON (`utils/exportData.js`).

**First run and signing in.** `preferences.onboardedAt` gates first run
(`trackerStore.completeOnboarding`, set on finish and on skip, so a second device
never shows it); `utils/onboarding.js#needsOnboarding` opens it only after a
complete online load this session (`state.loadedAt`) of an empty account, never
from the snapshot; `state/onboardingStore.js#openOnboarding` replays it (Settings,
the empty Trackers list). The preset catalogue is `constants/onboardingPresets.js`
(`PERSONAS`, `PRESETS`, `buildPresetFields`, shared with New tracker); seeding is
`trackerStore.seedOnboarding`. UI: the gate draws `screens/onboarding/FirstRun.jsx`
in `FocusLayout` (not a route): ideas (D0a's chips, typed ideas, More ideas:
`utils/firstRunIdeas.js`), you (`ProfileStep`: Use Bluesky, Import and edit or
Start fresh, and a pending invite), setup (the Morning and Evening `times`
check-ins and who sees each: `SetupStep`, `utils/firstRun.js`). Finish writes the
profile, the trackers (one at a time, no folders), the check-ins and this device's
times, then `completeOnboarding`; Skip only completes it. Signed out, `/` is the
landing (`screens/landing/`: the headline and a sample week's tiles as one
board, then how your data works in `DataLevels.jsx`), `/create-account` is Create an account
(`screens/auth/CreateAccount.jsx`: a host from `config/pdsHosts.js`, signed up
through the same `login()`, since a PDS URL is a valid sign-in identifier), and
the sign-in (`screens/auth/SignIn.jsx`) returns to the deep link it was opened on,
through first run (P6.18). A shared link to a profile, a tracker, a challenge or
a check-in opens read only for a visitor (P6.19, D-22: spec §6 "Signed-out public
pages", data-map §5.7): the owner's PDS and the public AppView, nothing that
writes (each screen drops its controls on `hooks/useSignedOut.js`, and
`trackerStore`'s `noAccount()` refuses every mutation behind them), likes and
replies as figures, Back by `app/nav.js#usePublicBack` (a tracker or a check-in to
its owner's profile; a profile or a challenge opened cold, "What is [App name]?" to
the landing on a phone), and the bar's Sign in returning to the page.

**Leveling.** XP is **derived, never stored**: `utils/leveling.js` (pure) maps the
store's own records to XP with the `XP` weight table (manual and auto entries,
active days, completed milestones, trackers, folders, challenges made and joined,
follows, likes, referrals), then to a level on `cumulativeXpForLevel = 50·L·(L-1)`
(each level costs 100 XP more than the last). Backfilled entries score nothing;
time, list, dataset and game score **per active day** (de-duped
`(tracker,date)`, so rows can't be farmed); linked-milestone completions earn
nothing. Habit streaks and dashboards feed `BADGES` only, never XP, which keeps the
SQL and JS totals identical. `deriveLeveling(state)` is the entry point;
`hooks/useLeveling.js` prefers the AppView's **`trackerapp_levels`** view
(`sql/017`, re-cut in `018` for referrals, `019` for the substrate recut, then
`022` and `023`; its weights mirror `XP`, a documented
parity contract like `TRACKER_COLLECTIONS`) through `services/levelingService.js`
(`loadLevel`/`loadLevels`/`loadLeaderboard`), and falls back to the local
derivation offline or before the consumer deploys. Referral XP is the one
AppView-authoritative source (the records are other people's), injected by
`useLeveling`. The singleton **`to.atpota.tracker.progress`** (rkey `self`) holds
only `equippedBadge` and `claimedLevel` (`saveProgress`/`equipBadge`/
`markLevelClaimed`); the consumer indexes it into `trackerapp_progress_records`,
which the view joins. Rank titles go by level (Sprout to Legendary). The premium
scheme ids (`constants/schemes.js`) are kept for the lexicon; nothing shows them.
UI: `ui/LevelCard` on You (level, title, the XP bar, the check-in streak) and the
badges, both opening `/achievements` (`screens/achievements/`: equip a badge, the
ones to earn, how XP was earned), `/leaderboard` from Achievements
(`hooks/useLeaderboard.js`; blocked accounts left out), a level chip on profiles
and beside the people a challenge invited (`hooks/useUserLevel.js`), and
`app/effects/LevelWatcher.jsx`, which toasts a rise ("Level 7 · Sapling", See it)
and silently adopts the current level the first time. Feed cards draw no level.

**Sharing to Bluesky and OG cards.** A per-tracker, opt-in `share` config
(`{ enabled, every, includeStreak, message, trigger }`, the trigger
`cadence`|`goal`|`record`|`streak`, `utils/shareTriggers.js`) auto-publishes an
`app.bsky.feed.post` to the user's *own* Bluesky, framed as public
accountability. The lexicons lag here: `share` is declared only on time, game and
project, and `trigger` nowhere, though settings write the whole config for every
tracker. `trackerStore.maybeAutoShare` runs from `logNumber`, the counter write,
`addTimeEntry`, `addListEntry`, `addRow`, `endGameSession` and `logGameSession`,
only for a genuinely new entry, never for connected or archived trackers and never
for anything in a space (a hard stop); event triggers latch once per milestone
(`shareStore.hasFiredMilestone`; `metrics.goalReached`, `allTimeMaxScaled`,
`streakMilestone`), the cadence counter is per device (`state/shareStore.js`), and
completed project steps share through `maybeAutoShareMilestone`. The first post
per tracker opens a preview in the composer (`app/Composer.jsx`, asked for through
`state/uiStore.js#openBskyCompose` and `app/overlays.js#composeHandler`, held during
a check-in); Not now skips that one post. `preferences.autoShareEnabled` pauses all
of it (Settings' Post to Bluesky as you log). Posts go through
`services/postService.js#sendComposedPost` (a fresh TID rkey + `putRecord`, network
only, never the outbox) with rich-text facets and an `app.bsky.embed.external` card
from `utils/richtext.js`, words from `utils/shareText.js`, and the OG PNG uploaded
as the card's thumb (best effort, ≤1 MB). Also shared from: the check-in summary
(public, non-space answers only), a board and a chart, a challenge's invite (with
mentions), the invites page, and a tracker's Sharing section (Preview a post,
`settings/SharingSection.jsx`). **OG** (`docs/OG.md`): `api/og.js` (Edge,
`@vercel/og`) renders a 1200×630 card and `api/share.js` (at `/s`) emits
route-specific `og:*`/`twitter:*` meta, then redirects into the app keeping
`?ref=` (never off-site); `utils/og.js` builds both URLs. No backend change: the
`transition:generic` scope already permits `app.bsky.*`.

**Referrals** (`sql/018`). Every shared link carries `?ref=<handle>`; `main.jsx`
captures it before the OAuth redirect (`referralService.captureRefFromUrl`), and
after sign-in `resolvePendingReferrer` sets `state.pendingReferrer` but writes
nothing. Attribution is a choice: only on accept does `trackerStore.acceptReferral`
write the singleton **`to.atpota.tracker.referral`** (rkey `self`, `referrer` DID;
once only); `declineReferral` drops it. The consumer indexes
`trackerapp_referral_records` (and notifies the referrer), and the
`trackerapp_referrals` view counts per referrer. Rewards show only what exists
(D-23): `XP.referral = 100` (in the levels view), the recruiter, evangelist and
ambassador badges and a rank tier (`utils/referrals.js#invitesModel`, over
`referralService.referralPerks`, which also still computes the old scheme and
supporter unlocks that nothing shows). Accepting can also follow the inviter
(Also follow them). UI: `/settings/invites` (`screens/settings/Invites.jsx`: share or copy the
link, post the invite on Bluesky, the count and the ladder) and the invite prompt
(`settings/ReferralSheet.jsx#ReferralPrompt` over `hooks/useReferralInvite.js`) in
first run's profile step and the You were invited row.

**Supporters** (`docs/SUPPORTERS.md`). A recurring **Stripe** subscription
(monthly/yearly, run through the BFF: `backend/api/stripe/{create-checkout-session,create-portal-session,webhooks,status}.js`;
the price ids live only on the backend as `STRIPE_PRICE_MONTHLY`/`_YEARLY`, and the
user's DID/handle ride Stripe metadata) and a **Patreon** link (`VITE_PATREON_URL`).
The webhook upserts `trackerapp_supporters` (`sql/016`, public-readable since it is
a badge), read back through the authenticated `status` endpoint. UI: the Support
the app row on You and Settings opens a sheet (Monthly, Yearly, Patreon, Manage
once you are one; hidden when none is set up and you aren't one); Stripe returns to
`/settings?support=…` (`hooks/useSupportReturn.js`); the badge is under Public
profiles.

**Moderation** (`sql/021`, `docs/MODERATION.md`), three parts. **(1) Private
reports**: the one sensitive artifact that is deliberately NOT a PDS record.
`services/reportService.js` posts to the BFF (`backend/api/moderation/report.js`,
authenticated, service-role insert; 503 `not_configured` when there is nowhere to
keep it, at most 20 an hour per account) into the private `trackerapp_reports`
(RLS on, no select policy, revoked from anon/authenticated; moderators read it in
the Supabase dashboard). One sheet (`screens/moderation/ReportSheet.jsx`,
`app/overlays.js#openReport`) from every More menu (`screens/moderation/items.jsx`).
**(2) Who can like and reply**: an advisory `engagement` mode
(`everyone`/`followers`/`following`/`mutuals`/`nobody`) on all six tracker
lexicons, like `visibility` a discoverability flag, not access control. A viewer
applies the tracker's own field, and a tracker **without one is open to
everyone** (`utils/engagement.js#effectiveEngagement`), since no viewer can read
the owner's preferences. So `preferences.defaultEngagement` reaches viewers only
by being stamped: onto a new tracker at create when it is stricter than everyone,
onto every non-space tracker by Use it for all (`applyEngagementToAll`), and a
tracker's settings save a real mode, never "inherit" (`engagementToSave`;
`docs/MODERATION.md` §2). `canEngage` decides (the owner always; followers from the
local follow store; following/mutuals need the AppView's owner→viewer edge through
`feedService.loadRelationship`, unknown denies); the consumer promotes
`engagement` to `trackerapp_tracker_records`, `enrichEntries` carries it,
and `utils/friendsFeed.js#cardGate` and `hooks/useThread.js` hide or refuse like
and reply with the reason. Set per tracker in Sharing and New tracker's who step
(`settings/WhoFields.jsx#EngagementChoice`), the default in the Who can like and
reply row ("For new trackers"). **(3) Blocks**: `to.atpota.tracker.block` (mirrors
`follow`: subject DID, deterministic rkey, `blockUser`/`unblockUser`/`isBlocked`;
blocking drops a follow; no notify; Block with Undo in
`screens/moderation/block.js`). The consumer indexes `trackerapp_block_records`;
enforcement lives at the read surfaces in both directions
(`feedService.loadBlockExclusion`, seeded with local optimistic blocks): feeds,
counts, threads, notifications and the leaderboard drop the pair, a blocked
profile shows only that it is blocked, and a failed block read fails closed.
Managed at `/settings/blocked`. Deploy `sql/021` BEFORE the consumer (a missing
column or table is a real upsert error).

**atproto Spaces (private data)**: support for the permissioned-data extension
([proposal 0016](https://github.com/bluesky-social/proposals/tree/main/0016-permissioned-data),
**beta**; moved from the alpha in December 2026). Read `docs/SPACES.md` before
touching anything space-related. The default is unchanged: trackers go to the
public repo and onto the firehose. Two space type declarations (`"type": "space"`
lexicons with `key`, `title` and `collections`, which `validate-lexicons.js` also
checks): **`…personal`** (skey `self`, one private space per account,
`com.atproto.personalspace.policy`) and **`…group`** (skey TID, a shared space: a
friends group under a person's DID with `com.atproto.memberspace.policy`, which
publishes its member list into the space, or an Atmosphere Group's tracker space
under the group's DID); `constants/spaces.js` mirrors them and holds `POLICY` and
`SPACE_COPY`. `src/utils/spaceUri.js` owns the
`at:space/{authority}/{type}/{skey}[/{did}/{coll}/{rkey}]` form (`isAtUri` for
either form): parse with it, never by hand. `services/spaceService.js` wraps
`com.atproto.space.*` (records, and the spaces: `createSpace`/`updateSpace`/
`deleteSpace`/`getSpace` with a policy) and `com.atproto.memberspace.*` (a friends
group's members) through the existing BFF agent; `state/spaceStore.js` holds
capability + membership and is one-directional so `trackerStore` can import it.
**Writes ride the existing outbox:** a record's destination is *inferred from the
parent it already names* (`trackerStore.inferSpace`: a tracker in a space has a
space-form `uri`, entries carry `tracker`, participants carry `challenge`), the op
has a `space` field the drain switches on, and `space` is part of the coalescing
key. A record only follows its parent into a space whose type **declares** that
collection. A tracker's destination is **fixed at create** (moving one would
rewrite its URI and every URI referencing it). Reading your own repo in a space is
an OAuth-only call; reading *another writer's* needs a space credential
(`authorizeSpaceSync` with a P-256 `did:key`, every request signed with an RFC 9421
HTTP message signature), so that runs in the backend (`backend/lib/spaces.js` →
`POST /spaces/read`: one credential, `listWriters`, `listRecords` per writer, the
authority's `!takedown` labels honoured). There is **no firehose for permissioned
data**, so the consumer/AppView can never index any of it, which is also why the
**private group challenge board works today** while the public one waits on the
consumer. The backend doesn't move to the spaces SDK snapshot: space NSIDs pass
through raw via the OAuth session's `fetchHandler`, and `@atproto/space` is only
a dev dependency of its checks. The `space:` OAuth grant is **env-gated**
(`ENABLE_SPACES`, default off: an AS that doesn't know the scope syntax can reject
the whole authorize request), and PDS support is probed and cached. **The leak
rule:** a public record storing a private record's URI publishes that space
and its contents, so `utils/spaceUri.js#sameRepo` (the store's `canReference`) gates
every cross-reference (folders, board charts, linked milestones, a copy's
`source`), `copyTracker`/`updateFolder`/`deleteFolder` keep a duplicate or a folder
in the repo it came from, Friends' All feed never carries a space tracker, and
auto-share to Bluesky is a **hard stop** for anything in a space. A space tracker
also gets no check-in (check-ins are public records), no photos (shown through
public blob URLs), no likes or replies, no Agent access, and a clock that stays on
this device. UI: "A private space" is the third choice under Who can see it
(`settings/WhoFields.jsx#VisibilityChoice`, with Which space and
`SPACE_COPY.notEncrypted` in its description) in New tracker and settings; Start
something together asks Who it is for (a public challenge or a private group);
`/settings/spaces` (`screens/settings/Spaces.jsx`: whether spaces work here and why
not, Just you, Groups); New group at `/friends/groups/new-group`
(`screens/groups/NewGroup.jsx`, made over the network, not queued; with a group
host set it first asks which kind of group); a friends group's page at
`/friends/groups?group=<space uri>` (its challenges' standings through
`hooks/useGroups.js#useGroupBoard`, members, delete); a member's tracker in a space
through `RemoteTracker`; a space tracker's Sharing section prints the hard stop in
place of the controls. `scripts/preview/shoot.mjs --spaces` serves both gates and a
two-space fixture. Deferred (`docs/SPACES.md`): charts of private trackers (needs
boards in the space; `createWidget` refuses), photos on private entries (space
blobs exist now; showing them needs the backend), XP from space activity (would
break the SQL⇄JS parity contract), incremental `listRepoOps` sync and MAC
verification, moving a tracker between repos, leaving a friends group (a
memberspace's list is the authority's).

**Atmosphere Groups** (`docs/GROUPS.md`, the `org.atgrp.*` spec, beta; owner
decision D-24): a group that is an **account of its own** on a group host, with
its name, members and roles the same in every app that supports the spec, kept
beside the friends groups above. As the **person** (their own sign-in, the
`authParticipate` grants spelled out in `backend/lib/config.js`): their inbox
(`at:space/<them>/org.atgrp.inbox/self`, a `publicWrite` memberspace made at
sign-in, where groups write invites), their `org.atgrp.confirmation` in a group's
members space, reads of a group's meta and members spaces through `/spaces/read`,
and `requestJoin`/`cancelJoinRequest`/`leaveGroup` sent through their PDS
(`atproto-proxy: <host DID>#atgrp`, `POST /groups/rpc`). As the **group**: a
per-person OAuth session for the group account at its host
(`backend/lib/group-oauth.js`: one client per person, sessions keyed
`group:<person>::<group>`, and the callback refuses a session someone else
approved), asked for `include:org.atgrp.authManageAdmin`, the tracker space's
`manage=`, `repo:org.atgrp.declaration` and `blob:image/*`; the host narrows it
to the person's roles. Through it (`POST /groups/act`, a fixed list of methods and
only the group's own spaces, an invite in an inbox, or the group's declaration in
its public repo): about and picture, join policy, requests (let in by writing the
membership), invites, giving roles (only those in the person's `canAssign`;
`member` always stays), removing someone, making, changing and removing roles
(`org.atgrp.role`, `utils/atgroups.js#ROLE_CAPABILITIES` names what the editor
offers, other permissions kept), rules, who can see it (the meta space's
`publicRead`), who takes part in tracking (the tracker space's policy), who can
find it (the declaration), and making the group's tracker space
(`to.atpota.tracker.group` with an `org.atgrp.policy` giving `member` read and
write), where its challenges run exactly as a friends group's. New groups start
on `GROUP_HOST_URL` through group-host's own `org.atgrp.internal.createGroup`
(group-host doesn't take the spec's `prompt=create`); group-host's own
`getGroup`, `listInvites`, `declineInvite`, `deleteGroup` and `getActorInvites`
back what you may give, Invites waiting, Turn down, Delete the group and invites
sent before your inbox existed. **Notifications**: the in-app rows above, and
invites by web push (`backend/lib/space-notify.js`: at sign-in the backend
registers for your inbox with `authorizeSpaceSync`'s `notify`, the PDS calls
`/xrpc/com.atproto.space.notifySpaceUpdate` when a group writes there, `sql/025`;
reaches browsers with a reminder subscription; untested against a real PDS).
**Finding groups**: the consumer indexes `org.atgrp.declaration` into
`trackerapp_group_declarations` (`sql/026`), and Groups and challenges shows Find
a group (`utils/atgroups.js#findGroupRows`: a readable profile, not yours, not
inviting you, not blocked; only once the list came back with groups in it).
`utils/atgroups.js` is the
pure model (roster, `abilitiesOf`, `joinState`, invites, records;
`scripts/check-atgroups.mjs`), `services/groupService.js`, `state/groupStore.js`
(waits for the Spaces probe; off unless the backend says `capabilities.groups`),
`hooks/useAtGroups.js`. UI: Groups and challenges' Groups section
(`screens/groups/AtGroupsSection.jsx`: your groups, invites, Join a group by
handle, New group with `?kind=own`), a group's page at
`/friends/groups?group=<handle or DID>` (`AtGroupPage.jsx`: the head and how you
stand (Join, Ask to join, Withdraw, Confirm, Turn down an invite, invite only), its
challenges, members and roles, rules, Waiting to join, Run the group with Sign in
as the group and its rows, each a sheet in `GroupAdminSheets.jsx`, Leave), New
group's `NewAtGroupForm.jsx`, and Start something together offering your groups'
tracker spaces. Env-gated (`ENABLE_GROUPS`, needs `ENABLE_SPACES`). Not in the app
(D-24): moderation (reports to a group, a queue, labels; a role can still hold
`authModerate` for the host's tools), labelers, searching groups by name.

**Agent access.** Settings → Agent access (`screens/settings/AgentSheet.jsx`,
`utils/agentInstructions.js`) copies the instructions an AI agent needs, or
downloads them as a Claude Code `SKILL.md`, naming your handle, DID, host and the
trackers you log by hand (number, time, list and dataset; never archived,
connected or in a space), so the agent writes to your repo with this app not in
between. The `mcp/` server is the other route.

**Dark until the consumer deploys.** The AppView-dependent surfaces (public
challenge standings, cross-user notifications, others' replies, the Following and
All feeds and their counts, follower counts, levels from the view and the
leaderboard, Discover, referral counts) are authored but dark until the consumer
is deployed and indexing; each says it is coming online (an empty answer from an
AppView not yet seen answering proves nothing, so counts hedge rather than print
0), and the app keeps working. Writes (log, follow, like, reply, block) and
personal reads work now against the PDS. What SQL is applied where:
`docs/SETUP.md`.

**UI history.** Multitrack (and before it GRAIN and the Observatory) drew these
features until the Concept D swap (P2.11). Its five-tab dock, transport, Mark page
and `src/components/` (the legacy `*Sheet.jsx` screens, `FeedView`,
`InsightsView`) are gone, code and docs; its salvaged logic lives on in `utils/`
and `hooks/`. The
theme is System, Light or Dark (`app/theme.js`, `preferences.theme`).

**Deferred.** The deploy steps nothing in the code can do (`plan.md`): apply the
SQL through `sql/026`, the VAPID keys + `CRON_SECRET` + a scheduler for
reminders, `ENABLE_SPACES` for spaces, `ENABLE_GROUPS` and `GROUP_HOST_URL` for
Atmosphere Groups, and the consumer (now covering
`…follow`/`…like`/`…progress`/`…referral`/`…block`/`…time`/`…game`/
`org.atgrp.declaration` and the
`trackerapp_levels`/`trackerapp_referrals` views). Also: an in-app owner
report queue (the Supabase dashboard for now); charts, photos and XP on space
trackers, incremental `listRepoOps`, moving a tracker between repos; the known gaps
in `plan.md` (folder order, a rolling challenge window); the name (D-14). Put
planning docs in `docs/`, not the repo root.
