# Headless preview harness

Screenshot any route of the app, with the fixture account's data, without an
AT Protocol sign-in. This is how a screen is checked: shoot it at phone and
desktop sizes in light and dark, read the PNG, compare it with its artboard in
`docs/design/artboards/png/` (spec §3.3a for dark, which has no artboard).

```
node scripts/preview/shoot.mjs / /trackers detail:Run
node scripts/preview/shoot.mjs --size both --theme both /friends
node scripts/preview/shoot.mjs --all --out /tmp/shots
node scripts/preview/shoot.mjs / --logged-out --theme both
node scripts/preview/shoot.mjs --logged-out person:Mira detail:Mira/Run --size both --theme both
node scripts/preview/shoot.mjs --social /friends person:Mira --size both --theme both
node scripts/preview/shoot.mjs --axe --aria --focus-walk 80 / /friends --size both --theme both --out /tmp/a11y
node scripts/preview/a11y-report.mjs /tmp/a11y
```

Writes `scripts/preview/out/<name>-<size>-<theme>.png` and exits 1 if anything
on the page went wrong (see "Failure checks"). With the accessibility flags
(`--axe`, `--aria`, `--focus-walk`; see "Accessibility") it also writes
`<name>-<size>-<theme>.axe.json`, `.aria.txt` and `.focus.json` beside each
PNG.

## Files

| File | What it is |
|---|---|
| `shoot.mjs` | Starts the dev server, fakes the BFF and the PDS, seeds storage, pins the clock, drives Chromium, checks the DOM contract, writes PNGs. |
| `fixture.mjs` | `buildFixture(did, now, { theme, variant, units, spaces, spacesMode })` → `{ records, snapshot, storage, device }`: a whole fake repo dated **relative to `now`**, plus the device-local check-in settings to seed (`spaces: false` is `--spaces off`: the `private-fields` snapshot without its parts; `spacesMode` is the run's `--spaces` word, `'on'` or `'off'`, absent without the flag: with the `areas` variant either puts Body's part in the snapshot). `buildSpaceFixture(did, now, { variant })` is the permissioned side for `--spaces`. `toMeasured` and `MEASURED` are the `measured` variant's conversion (km and kg into base units, metric targets with them), shared with the social and space fixtures. `variantFlags(variant)` is what a variant turns on, with what it brings (`private-fields` brings `metrics`); `rideUri` and `rideParts` are Ride's URI and its private parts, and `pulseUri` and `areaParts` Resting pulse's space URI and Body's area part (`areas`), shared by the two builders so the public records and their parts never drift; `cyclingUri` and `cyclingRouteParts` are Cycling's URI and its private routes' parts (`routes`). The `routes` variant's tracks come from here too: `routeLoop(seed, metres, { lat, lon, startMs, movingS })` (a deterministic closed loop, a point every 5 to 10 m, from `ROUTE_HOME`, a made-up door in the North Atlantic), `gpxText` (the GPX writer the sample files share), `trackImport` (a track as Import from a file writes it) and `ROUTE_TRIM` (500); `RUN_ROUTES` and `RIDE_ROUTES` are the rows they replace. Its app imports are pure: `src/utils/workout.js` (the `workouts` variant's columns and metrics are the sport's own, as New tracker writes them), and `src/utils/route.js` and `src/utils/routeParse.js` (the `routes` variant's tracks are read by routeParse.js's `parseGpx` and `sourceIdOf`, then keyed, dated and trimmed by route.js's `importRkey`, `importTimes` and `storedRoute` themselves, so a routed row is what Import from a file writes). Deterministic: same `did`, `now` and `variant` give identical output. |
| `socialFixture.mjs` | `--social` and `--logged-out`: `buildSocialFixture(base, now, { stripe, bskyBio })` → the people around Alex (`directory`), each one's public repo (`repos`, Alex's is the base fixture's plus `own`), what `--social` adds to Alex's live repo (`own`) and cold paint (`snapshot`), the like the levels view leaves out (`levelsExempt`), the supporters, the Notifications read mark. Nothing is dated after `now`. `buildDirectory(base)` is the people alone (`--referral`); `socialPath` and `socialNames` serve the targets. |
| `appview.mjs` | `--social`: `buildAppView(social, { log, warn, mode })` indexes every repo with the consumer's own registry and row mapper (`jetstream-consumer/src/collections.js`, `mapper.js`), works out the four views the way the SQL does, and answers PostgREST (`handle({ method, url, headers })`, which never throws), as strict about columns as PostgREST (`sqlColumns()` reads them from `sql/*.sql`), and the other way round: a column the consumer writes that no migration adds is reported (`missingColumns`: production's upserts would fail), and without `sql/026_routes.sql`'s `route` on `trackerapp_entry_records` (a public route's polyline, null on every other entry) it refuses to start (`assertRouteColumn`). `mode` is `--appview`'s. |
| `pictures.mjs` | The picture servers: the catalogue's covers, and with `--pictures` Bluesky's picture host and each host's `getBlob`. A flat colour at every address the real one knows, and a problem at any other |
| `socialNet.mjs` | `--social` and `--logged-out` (identity alone for `--referral`): the public Bluesky AppView (profiles, at most 25 a call; Bluesky follows), the PLC directory and the people's PDS (`getRecord`, `listRecords` paged on its cursor and limit, `describeRepo`; Alex's repo the live one), answered from the same fixture; under `--pds` that PDS fails or holds its reads, every read or one method. On every run, the account's own host (`OWN_PDS`, `ownHostAnswer`). |
| `cards.mjs` | `/api/og?path=…` on every run: a link's card drawn as the edge function draws it (`og/read.js`, `og/board.js`), over the run's own fakes (D-78's Invite sheet shows one). |
| `feedback.mjs` | `--feedback` (D-61): `buildFeedbackFixture(base, now, mode)` → the board's records in its owner's, the moderators' and five people's repos, and the account's own (each built by `src/utils/feedback.js`, as the app writes them); `makeFeedbackNet({ fb, liveRepo, did, under })` answers the link index, the record cache, those people's PDS and identity, and hands anything else to the social net; `feedbackGrants` is what the fake sign-in may write. `scripts/check-feedback.mjs` runs the app's own store over the same fakes. |
| `news.mjs` | `--news` (D-68): `buildNewsFixture({ me, mira, now, mode })` → the app's own account with its publication and five updates (built by `src/utils/newsEdit.js`, as the app writes them); `makeNewsNet` answers that account's host and identity and hands anything else on. Every run has it, with a publication and nothing in it, since the app asks about updates a few seconds after a launch. |
| `community.mjs` | `--community` (D-81): `buildCommunityFixture({ now, mode, owner })` → the app's own account's five challenges (two on now, one to come, two over), as New challenge writes them; `COMMUNITY_PEOPLE` who of the social fixture is in each and how many the index counts; `communityPath` serves the targets. The reads are `news.mjs#makeNewsNet`'s, the same account on the same host. Every run has that account with no challenge in it. |
| `links.mjs` | On every run: a made-up answer for the public index of which records link to which (D-69): `sampleLinks(now)`, who follows and mentions Alex over the last months, and `makeLinkNet({ rows, did, mode, under })`, which answers `/links` and `/links/all` about Alex and hands anything else on (to `--feedback`'s fake, whose index is the same host). `--links error` and `--links none` are its modes (`LINK_MODES`). |
| `fixtures/` | The sample workout files for `--upload` (P8.6), built by `fixtures/build.mjs` (`node scripts/preview/fixtures/build.mjs` writes them; `--check` exits 1 if a committed one differs; deterministic): `run-morning.gpx` (one run, about 36 hours before the moment: no backfill), `run-archive.gpx` (two runs, three and four weeks before: backfill), `rides.fit` (one FIT activity, two sessions: a ride, then a run) and `broken.gpx` (cut off inside a point). Every track is synthetic (`routeLoop`, from the same made-up door); the GPX by `fixture.mjs#gpxText`, the FIT bytes by `routeParse.js#encodeFitForTest`. Their times are UTC, built for the artboards' moment read as UTC (2026-10-18T20:20Z, the default here), so they read as recent only at that moment: `--upload fixture:<name>` builds them for the run's own `--now` and `--tz` instead. |
| `a11y.mjs` | `--axe`, `--aria`, `--focus-walk`: finds axe-core (`loadAxe`), runs it on the page (`runAxe`) and shapes `<shot>.axe.json` (`axeReport`, `axeLines`); the accessibility tree with inert subtrees left out (`ariaText`); the Tab walk (`focusWalk`, `focusLines`), its ring found by comparing computed styles with the page unfocused. |
| `a11y-report.mjs` | `node scripts/preview/a11y-report.mjs <dir> [--out <file>\|-]`: every `*.axe.json` and `*.focus.json` under `<dir>` in one markdown report (`collectA11yFiles`, `buildA11yReport`), by rule and by screen. |
| `deletion.mjs` | Delete account's states for `--variant deleting:<state>` and `deleted:<left>`: what the device holds, what the fake host and backend answer, what the page is made to do, and the words each is there on; and the fake's own answers to `com.atproto.repo.applyWrites` and `POST /account/delete`. |
| `moderation.mjs` | `--moderator` and `--moderated` (D-66): `buildModeration(social, { marks, moderator, me, now, feedback })` → what moderators have done and the queue of reports, as one state per context: the fake `/moderation/review` (`review`), `rpc trackerapp_moderated` (`probe`) and the lists the fake index filters its rows by (`lists`, `moderatedRows`); `MODERATED_COLUMNS`, `MODERATED_VIEWS` and `MODERATED_CLOSED` (the board the app's key can no longer read) are sql/038's read rules, held to the SQL by `scripts/check-moderation.mjs`. |
| `flags.mjs` | The run-wide flags' file-name suffix, the BFF answers they own (Stripe, blob uploads, `--fail-writes`, `--report`, `--first-load`), `--pds`'s modes, `--spaces [off]` and `--variant private-fields`'s need for one of them, the `--verbose` write log (a route's length and trim among its key fields, `route=<n> chars/trimmed=<m>`) and `--writes`'s whole one, the `choose:`, `--absent`, `--goto` and `--upload` steps (`parseUpload`, `resolveUploads`, `uploadFiles`) and the settle after each step, `--preload`'s lazy modules, the `PREVIEW_URL` server check, and signed out (`--logged-out`): the shot names, the screen key and address a page must land on (`--expect-path` compares it decoded), the BFF's 401s, and the fake `/oauth/login` with the sign-in's nonce; and the refusal your own PDS gives for someone else's repo (`foreignRepo`). |
| `serve-built.mjs` | A static server for a production build, answering as the hosting does, that can fail files under `/assets/` (gone for good, or a 404 the browser kept): for a run with `PREVIEW_URL` against what a deploy does to a page (How it works, 1). |

Nothing under `src/`, `backend/` or `lexicons/` is touched: the harness
works entirely from outside the app. It imports seven framework-free app
modules (and, for `--feedback`, `src/constants/feedback.js` and
`src/utils/feedback.js`, so the board's records are the ones the app
builds). Four keep its seeding and checks in step with the app:
`src/app/theme.js` for the theme key it seeds,
`src/app/gate.js#signedOutView` and `src/app/nav.js#publicPageOf`, which say
what a signed-out address draws, and
`oauth-client-backend.js#CALLBACK_PARAMS` and `readCallbackQuery`, the OAuth
trip's params as the app takes them off the address, so its names and checks
follow the gate. Three are for the fixture's records: `src/utils/workout.js`
(the `workouts` variant's columns and metrics, in `fixture.mjs` and
`socialFixture.mjs`), and `src/utils/route.js` and `src/utils/routeParse.js`
(the `routes` variant's imports in `fixture.mjs`, and the FIT bytes
`fixtures/build.mjs` writes), so the fixture's records are the ones the app
itself writes. For `--social` it also imports the consumer's registry and
mapper, so the fake AppView's rows are the real consumer's.
`scripts/check-preview-social.mjs` checks the social side. The type is
self-hosted (`src/ui/fonts.css`, `@fontsource`), so shots show the real
Gabarito and Rethink Sans with no font cache to fetch.

## How it works

1. **Dev server.** Spawns vite itself (`node node_modules/vite/bin/vite.js`,
   in its own process group, which it kills on exit, Ctrl-C included, unless
   `--keep`; going through `npm run dev` left vite orphaned) on a free port
   with `VITE_BACKEND_URL=http://127.0.0.1:<port>/__bff`: the fake BFF lives on
   the app's *own* origin, so there is no CORS and no preflight to satisfy.
   Set `PREVIEW_URL` to reuse a server you started yourself (it must have
   been started with that same `VITE_BACKEND_URL`, and with
   `VITE_SUPABASE_URL=<origin>/__appview` exactly when you pass `--social`).
   The run reads the settings back off the module Vite serves
   (`/src/services/supabase.js`) and refuses a server that doesn't fit;
   without `--social`, a request that still reaches `/__appview` fails the
   run.
   **A production build.** The dev server has no hashed chunks and loads no
   stylesheet beside a screen's module, so what a deploy does to a page
   can't be seen on it. `serve-built.mjs` serves a build as the hosting
   does (a missing file under `/assets/` a 404 with the file's own
   `max-age`, every other address the app's page) and can fail files:
   `--fail <regex>` with `--mode gone` (the server no longer has it) or
   `--mode kept` (it has it, and the browser kept a 404 for it until a
   `fetch()` asks past that; the harness intercepts requests, which turns
   the browser's own cache off, so the kept answer is played by the
   server), `--times <n>` for only the first n. `--page <older build>` answers
   with that build's page under this one's code, as a worker taking over
   between the two does. Build with the harness's
   settings, then point the run at it; `GET /__fault` lists what was asked
   for among the failing files. The VITE settings can't be read back off a
   build, so the run notes that they weren't checked.

   ```bash
   VITE_USE_BACKEND_OAUTH=true VITE_BACKEND_URL=http://127.0.0.1:4317/__bff \
     VITE_APP_URL=http://127.0.0.1:4317 npx vite build --outDir /tmp/built
   node scripts/preview/serve-built.mjs /tmp/built --fail 'NewArea-.*\.css$' --mode kept &
   PREVIEW_URL=http://127.0.0.1:4317 node scripts/preview/shoot.mjs /trackers/board   # the board, with its styles
   PREVIEW_URL=http://127.0.0.1:4317 node scripts/preview/shoot.mjs / --ahead --clock live \
     --press Shift --press Shift --press Shift --press Shift --click Trackers         # loaded ahead, then opened
   ```
2. **Fake BFF.** A Playwright route on `**/__bff/**`:
   - `/oauth/session` → `{authenticated: true, user: {did, handle, displayName}}`
     (under `--logged-out`, the real backend's 401 unless the request carries
     the token the fake `/oauth/login` handed back; held open under `--booting`)
   - `/oauth/login` → 302 straight back to its `redirect_uri`, its query
     kept (the sign-in's `signin` nonce, `oauth-client-backend.js#signIn`),
     with `session=<token>&did=<the fixture DID>` added, as the backend's
     callback redirects (the account's host is left out; any handle signs in
     as the fixture account), so a sign-in from a step comes back signed in.
     A `redirect_uri` on another origin, one with no nonce (the app would
     refuse the token), or one carrying `ref` or the trip's other params, is
     a failure (see "`--logged-out`")
   - `/oauth/proxy` → a tiny in-memory PDS reading the `X-XRPC-Method` header:
     `com.atproto.repo.listRecords` (paged), `getRecord`, `describeRepo`,
     `putRecord`, `createRecord`, `deleteRecord`, `uploadBlob`,
     `app.bsky.actor.getProfile`. **Writes are accepted, stored and echoed**,
     so anything you log during a session reads back consistently; the
     fixture reuses the app's `deterministicEntryRkey`, so re-logging a day
     upserts the fixture's own entry. A new collection needs no harness
     change: add its rows to `fixture.records`.
   - `/spaces/read`, `/oauth/upload-blob` (a blob ref with a CID of its own
     per upload), `/oauth/logout`, `/moderation/report` (accepted, with a
     report id, unless `--report` says otherwise), the Stripe hand-offs (`/api/stripe/create-checkout-session`
     and `create-portal-session` answer 204, so the form POST leaves the page
     where it is; `--verbose` prints the dummy Stripe URL it would have gone
     to), `/api/stripe/status` with `--stripe`; anything else under
     `/__bff/` → an empty success. With `--verbose` every write the app makes
     (create, put, delete, an upload, a report, a Stripe hand-off) is printed;
     a write to a space names the space before the collection
     (`com.atproto.space.putRecord at:space/<did>/app.ethogram.personal/self
     app.ethogram.entryPart/<rkey> {…}`: a row's private part, P8.3), so
     a public write (`com.atproto.repo.*`) and a private one read apart.
   - `/oauth/session`'s `pds`, `https://home.preview.test`, is the account's
     own host, and it holds the same in-memory repo: the app reads its public
     records straight from there (`src/services/ownRepo.js`, plain
     `getRecord` and `listRecords`, a cursor after every page with a record
     in it, `socialNet.mjs#ownHostAnswer`), and through `/oauth/proxy` only
     what that host didn't answer, and everything else (writes, spaces). It is
     counted, held and failed as the fake BFF's reads are, and it isn't the
     people's PDS, which `--pds` reaches.
   Every request to another host (Supabase, `public.api.bsky.app`,
   `plc.directory`, …) gets a harmless empty answer of the right type
   (images a 1×1 GIF, other DIDs resolve to nothing), unless `--social` or
   `--logged-out` answers it (below).
3. **Seeded storage.** Before any page script runs, an init script writes
   `tracker-had-session`, `tracker-backend-did`,
   `tracker-backend-session-<did>`, the `tracker-cache-v2-<did>` store
   snapshot, `tracker-notif-seen-<did>`, the theme choice `ui-theme`, and
   `fixture.storage` (this device's check-in times,
   `tracker-checkin-device-<did>`, and Later, `tracker-checkin-later-<did>`,
   when it holds something). The snapshot's value is the one from before it
   was kept in IndexedDB (`src/state/deviceCopy.js`): the app paints it, and
   moves it with its first save. The app therefore boots **signed in and already
   painted**, then confirms itself against the fake PDS. Signed out, only
   the theme (and `--no-shortcuts`, `--referral`'s pending invite) land, and
   what an earlier target's sign-in round trip or `?ref=` left (the token,
   the session hint, the snapshot, a started sign-in's nonce, the pending
   invite) is cleared, so every target starts as a stranger's browser; only
   the sign-in's own return (`?signin=…&session=…`) keeps what it is about to
   claim. With `--cold` (and `--first-load`)
   the snapshot is not seeded, and one an earlier target's load left behind
   is removed, so every target starts as a new device.
4. **The clock.** The fixture is built at a moment and the browser clock is
   pinned to it (`context.clock.setFixedTime`: `Date` stands still, timers
   still fire). The default moment is the artboards' own, **Sunday 18 October
   2026, 20:20** local, so the week, the check-in times and every figure read
   as `docs/design/artboards/` draw them, on any day you run it. `--now`
   moves both, `--clock` the browser only, `--tz` the zone.
5. **Readiness.** For each target: wait for `<html data-app>` to reach the
   phase the scenario expects (`ready`; `signed-out` with `--logged-out`;
   `onboarding` for the `first-run` variant; `booting` with `--booting`;
   `booting` or `ready` with `--first-load hold` on a cold device),
   then for `main#main[data-screen]` to be the route's screen rather than the
   lazy-load fallback (`data-screen="loading"`) or the boot screen, then for
   the fake BFF to go quiet (no request in flight for 350 ms), so the store's
   load against the fake PDS has landed. With `--social` the fake AppView and
   the other hosts count as well (a read `--appview hold` holds does not), and
   `/notifications` gets another second (and quiet again), because it marks
   itself read 800 ms after its read; the reads `--first-load hold` holds
   don't count either. Then `--preload`, `--offline`, the steps, `--wait`,
   the checks and the shot. In a run with steps the app doesn't load the
   other screens' code in the background, as it does a few at a time once
   the first is drawn (`src/app/screens.jsx#preloadScreens`;
   `flags.mjs#holdPreloading`): a step waits for every script in flight, so
   one would wait for all of that, and a toast it raised, or the launch did,
   would be gone by the next. With `--motion` the app loads them, and the
   steps start once it has. A step that leaves the document (a sign-in
   through the fake `/oauth/login`, a reload) waits for all of this again on
   the new page, for `ready` when it came back signed in. Every step but
   `--absent` and `--type` then lets its screen settle
   (`flags.mjs#settleScreen`): the router keeps the old `<main>` up while a
   lazy screen's chunk loads (`v7_startTransition`), so it waits until no
   script the dev server serves is in flight, `main[data-screen]` isn't
   `loading`, and the address and the screen key have held still for 300 ms
   (one still moving after 15 s is a note). After the last step the fake
   BFF goes quiet again and the busy regions get their wait, as on load. On
   a public page signed out the `aria-busy` wait is 6 s, not 3.
6. **Contexts.** One browser context per scenario × size × theme (the seeds
   and the fake PDS are per context, so a click path that writes on one pass
   never leaks into the next), up to `--jobs` (4) at a time.

## Failure checks

A run exits 1, listing every problem with its size, theme and path, when:

- the page logs a `console.error` (React's StrictMode warnings print there,
  so the UI must be warning-free), throws a `pageerror`, shows the Vite error
  overlay, or leaves `#root` empty;
- a `--click`/`--type`/`--press`/`--goto`/`--upload` step fails (an
  upload finding no file input, or a dialog still busy after 15 s), or an
  `--absent` control shows;
- the **DOM contract** breaks: `html[data-app]` is not the phase expected;
  there is not exactly one `<main>`, it is not `main#main`, it has no
  `data-screen` or its `tabindex` is not `-1`; the route error screen
  (`data-screen="error"`) rendered; there is not exactly one `h1` on the
  page, inside `main`; `html[data-theme]` is not the theme asked for; the
  sign-in page shows while signed in;
- the page scrolls sideways (`scrollWidth` wider than the viewport);
- neither web font loaded (the page fell back to the system sans);
- with `--expect <key>` or under `--all`: the target did not land on
  `main[data-screen="<key>"]`, or a redirect ended at the wrong address;
  with `--expect-path`, the target ended anywhere else (the path compared
  segment by segment decoded, so `did%3Aplc%3A…` is `did:plc:…`; the query
  as it is);
- without `--social`, a request reached the fake AppView's path (a reused
  server pointing `VITE_SUPABASE_URL` there; a reused server that doesn't fit
  the run is refused before anything is shot);
- **signed out** (`--logged-out`, and `--all`'s signed-out rows), until a
  step signs in:
  - on a public page (`app/gate.js#signedOutView` says `public`: a profile,
    a tracker, a challenge, a check-in): there is not exactly one
    `[data-shell="public"]`, a `[data-shell="signin"]` shows, the bar outside
    `main` doesn't show exactly one link named "Sign in" (to `/sign-in`) and
    one named "Create an account" (to `/create-account`), the screen key is
    not the page's own (`app/nav.js#publicPageOf`: `profile`, `tracker`,
    `challenge`, `activity`), or a region is still `aria-busy` at the shot
    (a failure here, not a note: a visitor's page has nothing to wait for,
    unless `--appview hold` or `--pds hold` holds it on purpose);
  - on any other address: the public layout shows, or the sign-in's (or the
    landing's) `[data-shell="signin"]` doesn't, or the screen key is not
    `landing` (`/`), `create-account` or `sign-in`;
  - with no steps, the page moved: it must stay at its address, less the
    `ref`, `session`, `did`, `signin` and `error` the app takes off at boot;
  - the page called a BFF route that needs a session (`/oauth/proxy`,
    `/oauth/upload-blob`, `/moderation/report`, `/spaces/read`,
    `/api/stripe/*`, `/push/*` but `GET /push/config`): it is answered 401,
    as the real backend answers, and listed;
  - anything but a GET, HEAD or OPTIONS went to the fake AppView or to another
    host: a public page writes nothing;
- with `--axe` (unless `--axe notes`): axe-core finds a WCAG 2.0, 2.1 or 2.2
  A or AA violation on the page; and always, when `color-contrast` did not
  run (the shot's colours were never checked) or axe itself failed;
- with `--focus-walk` (unless `--focus-walk <n> notes`): a Tab stop draws no
  visible focus indicator, a fixed or sticky element covers its centre, or it
  is still off-screen after the browser scrolled to it, or Tab can't leave
  it (a keyboard trap); or the walk failed;
- `--aria` couldn't read the tree;
- **back from signing in** (a step went through the fake `/oauth/login`):
  `html[data-app]` is not `ready` (the scenario's signed-in phase), the
  address is not where the steps started (or `--expect-path`'s), or it still
  carries `session`, `did`, `signin`, `ref` or `error`; the fake
  `/oauth/login` was asked to return to another origin, to an address with
  no `signin` nonce, or to one carrying the others.

Before anything is shot, a run is refused when two different addresses would
be written to the same file (`/profile/<Mira's did>` and
`/profile/miraokafor.bsky.social` are both `profile-mira`): shoot them in
separate runs.

A failed target is still shot, so the PNG shows what went wrong. A region left
`aria-busy="true"` at the shot (but on a public page signed out), and a module
`--preload` couldn't import, are printed as notes, not failures; so are axe's
best-practice findings and what it couldn't decide (needs review), and the
focus walk's softer findings (a stop marked only by a colour change, partly
covered, a ring an overflow ancestor cuts, a stop left out of the
accessibility tree).

## Flags

```
--all                every route in the route table, checked against its screen key (below);
                     both sizes and both themes unless --size / --theme say otherwise
--size <s>           phone (390x844 @2x, touch, isMobile) | desktop (1280x800 @1x) |
                     wide or 1440 (1440x960 @1x, full page: the DD artboard renders) |
                     both (phone, desktop) | all | a width <w> or <w>x<h> (320 to 2560;
                     1x, no touch, 800 tall unless given: the layouts between 1000 and
                     1280, e.g. --size 1000,1100,1180); comma lists work. Default phone.
                     The file name carries the width: profile-1100-light.png
--theme <t>          light | dark | system | both (light, dark) | all; comma lists work.
                     Default light. Seeds 'ui-theme' and the fixture's preferences.theme (so
                     PreferencesSync agrees once the store loads); the file name carries it
--os light|dark      the device's prefers-color-scheme for --theme system (default light).
                     The file name says system-light or system-dark
--variant <v>        a fixture variant (below); comma-separate to combine
--now <iso>          the fixture's moment and the browser clock, local time
                     (default 2026-10-18T20:20; `now` is the real time; a bare date is noon)
--clock <iso|live>   the browser clock only (default: pinned to --now); `live` lets it run
--tz <IANA>          the time zone for the fixture and the browser (default this machine's)
--locale <tag>       the browser's language, for its figures and dates (default en-GB; de-DE, ar-EG)
--expect <key>       fail unless every target lands on main[data-screen="<key>"]
--expect-path <p>    fail unless every target ends at that address (pathname + query as the
                     app leaves it, so no ref; a path or a shortcut: person:Mira), the path
                     compared segment by segment decoded (did%3Aplc%3A… is did:plc:…). Back
                     from signing in, the default is where the steps started
--click <text>       after load, click the control with that accessible name: button, link,
                     tab, radio, checkbox, switch, option, menuitem(radio|checkbox); exact name
                     first, then substring, then any visible text. Repeatable, in order.
                     sel:<css> clicks a selector, nth:<n>:<text> the n-th match (0-based),
                     choose:<label>=<option> picks an option (its text, else its value) in
                     the native <select> with that label. A control marked aria-disabled
                     (the report sheet's Send offline) is pressed anyway, as a person can.
                     A choice card's radio (New tracker's kinds and sports, New area's
                     templates) is hidden under its label, so a press by the card's own name
                     ("A workout", "Run") waits out the 4 seconds and then presses the label.
                     twice:<text> is a double click, 120 ms apart: its second half falls
                     where the control was, on a sheet that came up over it (--verbose
                     says on what). A sheet's data-final button (ui/Sheet.jsx) is read
                     for 600 ms before it is pressed, as the app asks
--type <text>        type into the focused element
--press <key>        press a key (Enter, Escape, Space, n, /)
--absent <text>      a step: fail if a control (a button, link, tab, … as --click finds them,
                     or a text field) named exactly <text> shows; ~<text> for a name containing
                     it, any case (~More: finds "More: report or block Sam"); re:<pattern> (or
                     re:/<pattern>/<flags>) for a name matching that regular expression. The
                     controls' names carry more than the word: Follow is "Follow Mira Okafor"
                     or "Following Mira Okafor. Unfollow", a like "Like, 4 likes", so the bare
                     word as an exact name proves nothing, and ~Follow also finds
                     "212 followers".
                     Signed out: --logged-out person:Mira --absent "re:^Follow\b"
                     --absent "~Unfollow" --absent "~Like" --absent ~More:
--goto <path>        move the loaded app to <path> (or a shortcut: checkin:evening, detail:Run)
                     without a reload, through the app's router (app/nav.js#go; a pushState and
                     a popstate event if that can't be had), then wait for its screen. A step,
                     in order with --click, --type and --press (below)
--upload <file>[,<file>…]  a step: put the files on a file input (P8.6: the import sheet's),
                     the one in the last open [role=dialog] that has one, else the page's;
                     with several, the one whose accept lists the files' extensions. Then
                     it waits while a dialog is aria-busy (the sheet reading them), up to
                     15 s: the sheet is portalled outside <main>. A path from the cwd,
                     refused before the run if it isn't a file ("--upload <p>: no such
                     file"), or fixture:<name>, a sample from fixtures/ built for this
                     run's --now and --tz (fixture:run-morning.gpx, fixture:run-archive.gpx,
                     fixture:rides.fit, fixture:broken.gpx). A buffer is capped at 50 MB
                     (pass a bigger file by its path). Not a --motion frame; not with --all
--swipe "<css>=<dx>,<dy>"  a step: a touch drag from the middle of the element the selector
                     finds, by dx and dy px (a real touch sequence, so pointer events fire
                     as a finger's do): --swipe "[data-toast-region] > div=0,90" swipes a
                     toast away. A few px on a control is a finger's press, which is
                     never still (--click is a mouse's, which is): --swipe
                     "[data-toast-region] button:has-text('Open')=7,6" presses a toast's
                     Open as a thumb does. Takes --motion frames; not with --all
--drag "<css>=<dx>,<dy>[,hold]"  a step: the element held for half a second, carried by
                     dx and dy px in about half a second, then let go: a finger's (real
                     touch events) with --size phone, a mouse's elsewhere. On the board,
                     --click Edit --drag "li:has-text('Run')=0,260" takes a tile to another
                     place (D-80). With ,hold it isn't let go of, so the shot has it in the
                     air. Takes --motion frames; not with --all
--tag <suffix>       appended to the name: <name>-<tag>-<size>-<theme>.png
--wait <ms>          extra settle time before the shot
--motion <ms,...>    let motion run (no reduced motion: page transitions, sheets, a flow's
                     steps) and shoot frames that many ms after each --click, --press and
                     --goto starts: <name>-step<n>-<ms>ms-<size>-<theme>.png, then the shot
--motion-rate <r>    play the app's motion at r times its speed (0.25: four times slower),
                     so the frames land mid-move: every --dur-* token over r (default 1)
--full               full-page screenshot instead of the viewport
--safe-area [t,b]    stand in for a notch phone: sets --safe-top/--safe-bottom (default 59,34,
                     an iPhone 15 Pro; src/ui/tokens.css feeds both from env()) and tints the
                     two bands iOS would cover
--logged-out         nobody signed in: the landing, the public pages, the sign-in (below)
--accounts           more accounts on this device: Mira signed in, Jonas signed out (below)
--booting            the boot screen (below)
--updating [reload]  a new build installing behind the boot screen; `reload`: it takes over
                     and the boot screen gives way to the app (below)
--spaces [off]       serve atproto Spaces (below); `--spaces off` serves none, as a plain
                     run does, and says so: where spaces don't work, for --variant
                     private-fields and --variant areas (below); `early`: a sign-in that may
                     not keep check-ins, settings, clocks or boards there yet (D-50)
--social             light the AppView up with the social fixture (below)
--appview <mode>     the AppView misbehaving, implies --social (below): hold | error | empty | quiet
--pds <mode>[:who]   the people's PDS misbehaving, with --social or --logged-out (below):
                     error (every read 502) | hold (no answer before the shot); :<who> narrows
                     it to one repo (a key, name, handle or DID; alex for the account's own),
                     :<method> to one read (listRecords, getRecord, describeRepo), and
                     :<who>/<method> to both (hold:alex/listRecords)
--unread             with --social, every path opens with five new notifications (below)
--fail-writes <k>    PDS writes fail (below): 5xx (transient) | 4xx (permanent), optionally
                     :<collection> (4xx:app.bsky.feed.post fails the composer's post alone)
--referral <who>     a pending referral from one of the fixture people: a key (mira), a
                     name, a handle or a DID; as if the app was opened with ?ref=<handle>.
                     With :app, :challenge or :group after it, as if an invite's own address
                     was opened (D-78); nobody is a handle that leads nowhere
--referrals <n>      n people (1 to 100) joined through the account's own link: rows in
                     trackerapp_referrals (implies --social), so the invites page's count
                     and the ladder's reached steps can be shot (below)
--invites <n>[/<j>]  what bringing friends earns, in the fake BFF's status (D-78, below): n
                     friends count, out of j who joined (1/2, 3, 10)
--share <T>[:trig]   tracker T posts to Bluesky as you log (its share config on, every log)
                     and preferences.autoShareEnabled is true, so logging it opens the first
                     post's preview; trig is cadence (default) | goal | record | streak (below)
--units <s>          the system figures are read in (below): metric | imperial (the account's
                     preferences.units in the fixture; signed out, where no account is read,
                     the device's language instead) | device:metric | device:imperial (only
                     the device's language, en-GB or en-US, the account's left unset). The
                     file name ends -units-<s> (-units-imperial, -units-device-imperial)
--time-format <f>    how times of day are written: 12h | 24h (timeFormat in the account's
                     preferences, D-64). Without it there is no key and the app writes them
                     12-hour. The file name ends -<f>
--stripe <mode>      what the fake BFF's /api/stripe/status says: off (not configured),
                     configured (no subscription), supporter (an active one), appstore
                     (an active one through the App Store only), appstore-ending (that one
                     cancelled, not over yet), patreon or ended (over ten days ago); and who
                     doesn't pay (D-55): anisota (an Anisota member), granted (given by an
                     admin) or anisota-ended (a membership over ten days ago)
--access <mode>      an admin's list of people with full access (D-55): list, alone (the only
                     admin, and nobody through Anisota), denied or fail; brings --stripe granted
--hosted-groups <mode>  the groups on our own group host (D-70): list, crowd, stale, unset,
                     nocount, none, denied or fail; brings --groups, and --access list unless
                     --moderator is given
--usage <mode>       how much the app is used (D-71, below): year | new | off | denied |
                     fail; brings --access list
--feedback [mode]    the feedback board over fake hosts (D-61, below): open (the bare flag) |
                     moderator | owner | setup | closed | empty | ask | partial | error
--news [mode]        the updates about the app over a fake host (D-68, below): open (the bare flag) |
                     writer | switch | owner | setup | ask | empty | error
--community [mode]   community challenges over a fake host (D-81, below): open (the bare flag) |
                     switch | host | empty | error
--links <mode>       what the public index of links answers about Alex (D-69): without the
                     flag, followers, mentions and a few other records; error (it fails)
                     or none (nothing names Alex)
--limits <t>[/<b>]   what the app allows without supporting it (D-43): so many active trackers
                     and custom boards (5/1, 5, -/1); brings --stripe configured
--prices <set>       what the plans cost in that answer (D-47): usd ($5, $50; the default with
                     --stripe), cents ($4.50, $45.99), jpy (¥600, ¥6,000, tax included),
                     monthly (one plan), failed (Stripe didn't answer: null for each) or none
--report <mode>      what the fake BFF's /moderation/report answers (below): sent (default) |
                     not-set-up | signed-out | rate-limited | error | hold
--moderator          the account is a moderator (D-66, below; brings --social)
--moderated <marks>  what a moderator did before the page opened (below; brings --social):
                     stop:<person> | limit:<person> | hide:detail:<person>/<tracker> |
                     hide:activity:<person>[/<tracker>] | hide:challenge:<Name>, comma separated
--terms <mode>       what the fake BFF says about the terms (D-40, below): accepted | due |
                     fail. Without it the backend keeps no acceptances and nobody is asked
--email <mode>       a fake BFF that keeps addresses (D-41, below): kept | news | unconfirmed |
                     none | fail
--bsky-profile       an app.bsky.actor.profile record in the account's own repo
--pictures           people and covers have pictures (below)
--offline            the browser goes offline once the app has booted and loaded (and the lazy
                     screens are preloaded: --preload)
--preload            once the app has loaded, import every lazy screen module the route table
                     uses (src/app/screens.jsx, plus the log and report sheets and the landing),
                     as the PWA's precache has them in production; on with --offline
--no-preload         don't (--offline then shows the route error for a screen not yet loaded)
--ahead              with steps: the app loads its other screens ahead in the background, as a
                     launch does (src/app/screens.jsx#preloadScreens). A run with steps holds
                     that back, so a step waits only for what it opened; this is for what
                     happens to a screen loaded ahead (a file of its that didn't come)
--cold               a device with no store snapshot (tracker-cache-v2-<did> is seeded empty), so
                     the app waits for its first load (below)
--first-load <mode>  the account's first load goes wrong (below): fail (each of its collections'
                     first read answers 503; Try again then loads) | hold (every read of its
                     collections held until the shot). Implies --cold
--no-cold            keep the snapshot under --first-load (a returning device whose load fails:
                     the shots match the default ones, except a link to a record the snapshot
                     lacks, which says it didn't load rather than gone)
--no-shortcuts       turn this device's keyboard shortcuts off (tracker-keyboard-shortcuts = 0)
--axe [notes]        run axe-core on each shot, after its steps and just before the PNG: the
                     WCAG 2.0/2.1/2.2 A and AA rules (a violation is a problem; `--axe notes`
                     makes them notes) and best practice (notes), colour contrast in the theme
                     shot; writes <shot>.axe.json (below). Needs axe-core (below)
--aria               write <shot>.aria.txt: the accessibility tree a screen reader is given
                     (Playwright's ariaSnapshot of <body>, inert subtrees left out)
--focus-walk [n] [notes]
                     after the PNG, Tab from the top of the page through up to n stops
                     (default 60, at most 500): each stop's role, name, tag, box, whether it
                     is in the viewport, its focus ring and whether a fixed or sticky element
                     covers it; writes <shot>.focus.json (below). No visible ring, covered,
                     off-screen or a keyboard trap is a problem (`notes`: a note)
--jobs <n>           browser contexts in parallel (default 4, max 8)
--list               print each target's file name, path and expected screen key, and exit
                     (no server, no browser): what a run would shoot
--out <dir>          default scripts/preview/out (use your own when several people shoot at once)
--keep               leave the dev server running and print its URL
--writes             write <out>/writes.jsonl: every PDS write the app made, whole, one JSON
                     line each ({ shot, status, xrpc, public, space?, collection, rkey,
                     record }; `public` false for a write into a space, a private part's;
                     `group` the DID on a write made as an Atmosphere Group),
                     so a privacy check greps the public writes and posts:
                     `jq -c 'select(.public)' writes.jsonl | grep -E '"key":"hr"|/space/'`
--verbose            echo every console message, page error and failed request, every write
                     the app makes (a record's visibility, engagement, source, space, subject
                     and subjectDid first and whole, the rest clipped at 600 characters; a
                     write --fail-writes refused says so), where each --goto landed, each page
                     a listRecords on the people's PDS answered, and what
                     the fake AppView couldn't answer (a 400 or 500 from it is printed, and
                     noted, without --verbose too)
-h, --help           usage
```

`AXE_CORE=<path>` (axe.min.js, or the axe-core folder) points `--axe` at an
axe-core outside `node_modules`.

## Targets

Any number of targets can follow the flags. A target is a **path**; the file
is named from it: `/` → `home`, `/trackers/board` → `trackers-board`,
`/check-in/evening` → `check-in-evening`, a tracker permalink →
`tracker-run`, `…/history` → `tracker-run-history`, `…/edit/goal` →
`tracker-run-edit-goal`, `/profile/<Mira's did>/people` →
`profile-mira-people` (by handle too: `/profile/miraokafor.bsky.social`),
the account's own profile → `profile-alex` (You is `/profile`, `profile`),
`/activity/<did>/<rkey>` → `activity-run-2026-10-17`, a record permalink of a
challenge or an entry → `permalink-challenge-…`, `permalink-mira-activity-…`,
a record in a space → `space-tracker-resting-pulse`. A permalink naming a
collection the record under that rkey isn't in (Run's rkey under the
challenge nsid) is named by its nsid and rkey (`challenge-3mqbrvmol22k2`),
so it never takes the record's file.

```
/  /check-ins  /check-ins/<id>  /check-ins/new  /check-in/<id>  /check-in/<id>/done
/trackers  /trackers/board  /trackers/insights  /trackers/new  /friends  /friends/groups
/challenge/<did>/<rkey>  /activity/<did>/<rkey>  /profile  /profile/edit
/profile/<actor>  /profile/<actor>/<tab>  /settings  /settings/blocked
/notifications  /achievements  /leaderboard  /feedback  /feedback/<did>/<rkey>
/profile/<did>/<nsid>/<rkey>[/history | /log | /edit[/<section>]]
/space/<authority>/<type>/<skey>/<did>/<nsid>/<rkey>[/…]
```

The fixture's rkeys are generated, so these shortcuts look the path up:

```
detail:Run                   the tracker's page        (also tracker:Run)
history:Run  log:Run         …/history, …/log
settings:Run  settings:Run/goal   …/edit, …/edit/goal (a section: details, input, goal,
                             metrics, checkins, sharing, connection, more)
activity:Run                 /activity/<did>/<rkey> of its latest entry
activity-link:Run            the same entry at its record permalink, /profile/<did>/<entry nsid>/<rkey>
checkin:evening  done:morning  checkins:evening  checkins:new
challenge:"Autumn kilometres"     /challenge/<did>/<rkey>
challenge-link:"Autumn kilometres"   its record permalink, /profile/<did>/<challenge nsid>/<rkey>:
                             the address its share links named until 2027-01-01
person:Mira  person:Mira/people   /profile/<Mira's did>[/people]
person:Alex  person:me[/<tab>]    the account's own, /profile/alexrivera.bsky.social (by handle,
                             as its share link names it)
area:Body (folder:Body too): the area page (the folder permalink, P8.4: folder-body)
space:"Resting pulse"        the record in the personal space (with --spaces; detail:, history:,
                             log: and settings: find your own space trackers too)
space:Rowan/"Crew km"        a group member's own record in the group space (with --spaces;
                             Rowan or Imani), the page RemoteTracker reads through
                             /spaces/read: space-rowan-tracker-crew-km
board:"Weekly review"        /trackers/board?board=<rkey> (with --variant dashboards)
feedback:clock               one piece of feedback, /feedback/<did>/<rkey> (with --feedback): an id
                             (sunday, clock, photo, zones, picture, watch, project, schedule,
                             spam) or its title
news:files                   one update, /updates/<rkey> (with --news; edit-news:files is its
                             editor): an id (challenges, insights, files, colours, welcome)
community:outside            one community challenge, /challenge/<did>/<rkey> (with --community): an id
                             (outside, together, pages, stretch, pushups, notes)
"/trackers/insights?scope=private&period=week"
                             Insights (D-51): ?scope= is area:<rkey>, checkin:<id> or private
                             (with --spaces), ?period= week, month or year, ?at= a period gone by
                             (its first day)
challenge:"Easy rides"       the challenge Ride stopped counting for (with --variant private-fields:
                             challenge-easy-rides-private-fields-with-spaces)
detail:Running  "detail:Pool swims"  log:Running  settings:Running/input
                             the workouts (with --variant workouts: tracker-running-workouts …)
```

These look names up in the fixture the targets are shot against, so
`--variant journal detail:Sky` and `--variant connected settings:Posts` work
(a record only a variant has keeps its rkey in the file name, as before:
`list-<rkey>-journal`; a tracker the metrics variant adds is named like any
other: `tracker-ride-metrics`, and so are the challenge private-fields adds,
`challenge-easy-rides-…`, and the workouts variant's three,
`tracker-running-workouts`, `tracker-cycling-workouts` and
`tracker-pool-swims-workouts`). A name is found whole, so `detail:Run` is
always Run, never Running.

Trends and Insights (D-51) need no flag of their own. A tracker's trends are
on its page (`detail:Run` bars against a weekly goal, `detail:Mood` a
rating's line, `detail:Reading` time; `--click "4 weeks"` changes the range),
someone else's with `--social` (`detail:Mira/Run`), and a challenge's How
it’s going on `challenge:"Autumn kilometres"` (with `--social` the leaders'
lines come from the fake AppView; `--variant pace` gives it a 100 km target,
so the pace line and the standings' pace notes draw; `--appview error`
leaves your line alone and says so). A private group's challenge has no
shortcut: `/friends/groups --spaces --click "Morning run crew" --click "Crew
400 km"`. A chart draws in over about half a second: `--preload --motion
60,200,420` shoots it on the way.

With `--social` or `--logged-out` (the people's repos are served under
both), a shortcut can name someone else:

```
activity:Mira                the lead (Run, where the likes hang) of her newest public card,
                             opened on its own as a shared link would: one entry ("Run · 20:06"),
                             not D11's four-chip card. For D11's and DD5's thread on the full
                             card, open it from the feed: /friends --click "Replies, 1"
activity:Mira/Reading        her newest entry on that tracker (an unlisted one too: Mira/Mood)
activity-link:Mira[/<T>]     the same at the entry's record permalink
detail:Mira/Run              her tracker's page (read off her PDS)
detail:Mira/Swim             her form, with --variant private-fields: a private and an
                             off-her-profile column (mira-tracker-swim-…)
detail:Mira/Running          her workout, with --variant routes: three imported runs, each
                             with a public route, trimmed (mira-tracker-running-…)
history:Mira/Run  log:Mira/Run  settings:Mira/Run[/<section>]   its sub-pages (signed out, /history
                             is the tracker's page, /log and /edit the sign-in)
person:Rowan[/<tab>]         anyone named in the social fixture, the group members too
                             (and blocked-one, blocked-two: the profile with the blocked banner,
                             shot as profile-blocked-one, profile-blocked-two)
person:Greta                 someone on Bluesky who has never used the app (D-56): her repo
                             holds nothing of it, so her profile says she isn't here yet
                             (profile-greta; signed out too, with --logged-out)
challenge:"100 km in November"   a challenge someone else made (Alex's resolve as above)
challenge-link:"100 km in November"   its record permalink
```

Without either flag, `detail:Mira/Run` and the rest say they need one.

The legacy `sheet:` targets are gone: every flow is a path (`/trackers/new`,
`/check-in/evening`), and the app-wide overlays (the log sheet, the composer)
are opened with `--click` from the screen that owns them.

A non-default scenario renames the file, so shots never overwrite each
other: `--logged-out` gives `landing` (`/`; `landing-<query>` with one),
`sign-in` (`/sign-in`), `create-account`, `public-<name>` on a public page
(`public-profile-mira`, `public-mira-tracker-run`) and `sign-in-<name>` on
any other path, which draws the sign-in (`sign-in-friends`); a name an
`--all` row gives itself is kept; `--booting` gives `booting`; a variant is appended
(`home-evening-2`) unless the name already says it (`check-in-evening-done`
under `evening:done`), but a settings section of the same word doesn't count
(`settings:Run/metrics --variant metrics` is `tracker-run-edit-metrics-metrics`,
apart from the plain run's `tracker-run-edit-metrics`), and `--spaces` adds `-with-spaces` (`settings-with-spaces`;
`/settings/spaces` is `settings-spaces` without the flag and
`settings-spaces-with-spaces` with it; a space record's own name already
starts `space-`), and `--spaces off` adds `-spaces-off`
(`tracker-ride-private-fields-spaces-off`). Signed out, a public page's name carries no variant
(`--logged-out --variant metrics detail:Run` is `public-tracker-run`, as
without it), so a signed-out run with a variant needs its own `--out`. The
run-wide flags add theirs, in this
order: `-social`, `-appview-<mode>`, `-pds-<mode>[-<who>]`, `-unread`, `-referral`, `-referrals-<n>`,
`-stripe-<mode>`, `-access-<mode>`, `-hosted-groups-<mode>`,
`-usage-<mode>`, `-bsky-profile`, `-pictures`, `-offline`, `-cold` (alone) or
`-first-load-<mode>[-warm]` (`-warm` with `--no-cold`), `-fail-writes-<kind>[-<collection>]`,
`-report-<mode>`, `-share-<tracker>[-<trigger>]` (`friends-social-phone-light.png`, `settings-stripe-supporter-phone-light.png`,
`friends-social-fail-writes-4xx-app-bsky-feed-post-phone-light.png`, `home-first-load-fail-phone-light.png`).
`--preload` and the steps (`--goto` among them) add nothing: use `--tag`.

## `--all`

Every row of the route table (`src/app/routes.jsx`, spec §6), at phone and
desktop in light and dark (304 shots in about six minutes). Each target is
checked against the screen key it must land on, and each redirect against the
address it must end at:

| What | Paths | Screen |
|---|---|---|
| the places and sub-pages | `/`, `/check-ins`, `/check-ins/evening`, `/check-ins/new`, `/trackers`, `/trackers/board` (both grouped by area, D-53), `/trackers?group=checkin` and `/trackers/board?group=checkin` (by check-in), `/trackers/insights`, `/friends`, `/friends/groups`, `/challenge/…`, `/activity/…`, `/profile`, `/profile?tab=check-ins` and `?tab=badges` (You's tabs), `/profile/edit`, `/profile/<mira>`, `/profile/<mira>/people`, `/settings`, `/settings/blocked`, `/notifications`, `/achievements`, `/leaderboard` | their own keys |
| the flows (FocusLayout) | `/check-in/evening`, `/check-in/morning/done`, `/trackers/new`, `/friends/groups/new`, `/friends/groups/new-group` | `checkin`, `checkin-done`, `create`, `new-challenge`, `new-group` |
| record permalinks | Run, `/log`, `/history`, `/edit`, `/edit/goal`, `/edit/metrics` (P8.2; Run carries none in the default fixture, `--variant metrics` gives it two); the challenge and entry permalinks; the folder permalink, Body's area page (P8.4), and again with `--variant areas` and the space fakes on (its private part lists Resting pulse: `folder-body-areas-with-spaces`); someone else's folder permalink (Mira's, `mira-folder`: her profile, at `/profile/<mira>`); the group space's descriptor folder at its `/space/…` permalink (`space-folder-group-descriptor`: never an area); an unknown suffix and an unknown nsid; Resting pulse and its `/edit` in the personal space (with the space fakes on) | `tracker`, `tracker-history`, `tracker-settings`, `challenge`, `activity`, `area`, `profile`, `not-found` |
| legacy addresses | `/feed`, `/challenges`, `/challenges/new` (to `/friends/groups/new`), `/insights`, `/folder/new`, `/log`, `/quick-log`, `/record`, `/sign-in` and `/create-account` while signed in | the redirect targets |
| not found | `/timer/reconcile`, `/compose` | `not-found` |
| the gate | `/` signed out (the landing), `/trackers/board` signed out (the sign-in at a deep link), `/create-account` signed out, `/` on the `first-run` variant, `/` with the session held | `landing`, `sign-in`, `create-account`, `first-run`, `booting` |
| signed out: the public pages (P6.19), with the people's repos served and the AppView dark (as `--logged-out`) | Mira's profile and her `/followers`, Alex's own profile by handle (just a profile signed out); Mira's Run and its `/history`; `/challenge/…` (Autumn kilometres) and its record permalink; `/activity/…` (Mira's lead) and the entry permalink | `profile`, `tracker`, `challenge`, `activity`, each in the public layout with its bar (`public-…` files) |
| signed out: the sign-in next to them | Mira's Run `/edit` and `/log`, the folder permalink, Resting pulse in the personal space (the space form needs a session), an unknown nsid, `/profile`, `/profile/edit`, `/friends` | `sign-in` (`sign-in-…` files) |

`--all` takes `--size`, `--theme`, `--os`, `--now`, `--clock`, `--tz`, `--locale`,
`--out`, `--wait`, `--full`, `--jobs`, `--safe-area`, `--no-shortcuts`,
`--tag` and the run-wide flags (`--social`, `--referral`, `--referrals`,
`--stripe`, `--bsky-profile`, `--pictures`, `--offline`, `--preload`, `--cold`, `--share`, which then apply to every
row; `--share` leaves the first-run row, which has no trackers, as it is; `--pds` reaches the
rows that read the people's PDS, the signed-out ones and, with `--social`, the rest); it refuses
targets, steps (`--goto` and `--upload` too), `--first-load` (its rows couldn't land), `--expect`,
`--expect-path` and the scenario flags (`--logged-out` among them: its signed-out rows
are its own), which it sets per row itself. When a screen lands, add its route here if
it has a new address. `--all --list` prints the rows without shooting them.

`--all --spaces` and `--all --spaces off` (P8.6) shoot every row with the
space fakes on (`-with-spaces`), or said off (`-spaces-off`); a row of the
space's own (Resting pulse and its `/edit`, the group's descriptor, Body's
area with its part) keeps them on either way, the first-run row stays as it
is (its first step draws the same with them on; `--variant first-run
--spaces` with steps, below, shows its last step's A private space), and
the signed-out rows keep their names (spaces need a session). So `--all --variant routes --spaces`
checks every route with Cycling's private routes read from the personal
space, and `--all --variant routes --spaces off` every route where they
can't be.

`--all --variant <v>` shoots every row with the variant too: with a row's
own (the areas row is then `areas,<v>`), the `first-run` row as it is (a
new account, nothing to add to), and the file names say it as any target's
do (`home-workouts`, `tracker-run-workouts`; the signed-out rows keep their
`public-…` and `sign-in-…` names). It refuses a variant that takes away
what the rows open (`first-run`, `no-trackers`, `no-checkins`,
`only:<names>`), and
`private-fields` without `--spaces` or `--spaces off` (below). So
`--variant workouts --all` checks that every route still lands with three
workouts in the account.

## `--logged-out` (a visitor: the landing, the public pages, the sign-in)

The browser of someone who isn't signed in. Only the theme is seeded (no
session hint, no token, no cache) and the fake BFF knows no session, so the
gate settles on `data-app="signed-out"` and the address decides what draws
(`app/gate.js#signedOutView`):

- `/` is the landing (`data-screen="landing"`) and `/create-account` Create an
  account (`create-account`), both in `[data-shell="signin"]`;
- a **public page** (P6.19, D-22; `app/nav.js#publicPageOf`) reads read-only
  in the public layout (`[data-shell="public"]`): a profile and its tabs
  (`/profile/<actor>[/<tab>]`, by DID or handle, the account's own too), a
  tracker and its `/history` (`tracker`), a challenge (`/challenge/<did>/<rkey>`
  and its record permalink) and a check-in (`/activity/<did>/<rkey>` and the
  entry permalink). Its bar holds the way in, Create an account and Sign in:
  a banner above the page on desktop, the foot on a phone. Files are named
  `public-<name>`;
- any other address draws the sign-in there (`sign-in`, and returns there
  after OAuth): `/friends`, `/profile`, a tracker's `/edit` and `/log`, a
  folder, the space form. Files are named `sign-in-<name>`.

**What a visitor reads.** As in production, the PLC directory, the people's
PDS and the public Bluesky API answer (`socialNet.mjs`, over the social
fixture): their profiles, DID documents and public repos; Alex's repo there is
the harness's live one, without the three records `--social` adds. The AppView
stays dark (`VITE_SUPABASE_URL` unset), so a page shows what it read off the
owner's PDS and says the rest is coming online. `--social` lights the AppView
too (`--appview hold|error|empty` misbehaves as it does signed in). The
social shortcuts work without `--social`: `person:Mira`, `detail:Mira/Run`,
`history:Mira/Run`, `activity:Mira`, `"challenge:100 km in November"`,
`challenge-link:…`, `person:Alex`. With no viewer nobody's blocks apply, so
under `--social` Mira's lead reads 4 likes and 2 replies (blocked-one's among
them), not the 3 and 1 Alex sees (`check-preview-social`'s stranger group).

**Nothing writes.** Until a step signs in, a call to a BFF route that needs a
session is answered 401, as the real backend answers it, and is a failure, and
so is any write to the AppView or to another host ("Failure checks"): a public
page reads the owner's PDS and the AppView directly, and has nothing to send.

**The sign-in round trip.** Signing in from a step comes straight back. The
bar's Sign in leads to `/sign-in` carrying the page (router state `from`); a
handle typed there and Enter look the account up (the public AppView's
`getProfile` and the PDS's `/.well-known/oauth-protected-resource`, which
`socialNet.mjs` answers with `bsky.social`), then "Is this you?"'s Continue at
bsky.social calls `login()` (by the account's DID), whose `signIn()` keeps a
one-time nonce on the device and sends the browser to the fake
`/oauth/login` with a `redirect_uri` carrying it (`?signin=<nonce>`); that
answers 302 to the `redirect_uri`, its query kept, with
`session=<token>&did=<the fixture DID>` added, as the backend's callback does
(any handle signs in as the fixture account; Create an account's host does
too). The app takes the token because the nonce is one it started (a link
carrying `?session=&did=` alone signs nobody in: shot with `--logged-out` it
stays `signed-out`, the params taken off). `/oauth/session` accepts the
token, the account loads
as on a new device (no snapshot, no check-in times, every notification new),
and the run waits for the app again on the new document. Then it must be
`ready` at the address the steps started from (or `--expect-path`'s), with no
`session`, `did`, `signin`, `ref` or `error` left on it. The file keeps the target's
name (`public-profile-mira-signin` with `--tag signin`), and the next target
starts signed out again. The handle field needs a click first: a route change
puts the focus on `<main>`.

`--absent <name>` checks a control is not there, so "nothing that writes" can
be asserted as well as read off the PNG. Name it as the control is named:
`--absent "re:^Follow\b"` (Follow is "Follow Mira Okafor"; `~Follow` would
also find the "212 followers" link), `--absent "~Unfollow"` (the Following
state), `--absent "~Like"` ("Like, 4 likes"; the read-only figure "4 likes" is
not a control), `--absent ~More:` for a report or block menu. A run signed
in with the same checks fails, which is how to see one bite.

```
node scripts/preview/shoot.mjs / /sign-in /create-account --logged-out --size both --theme both
node scripts/preview/shoot.mjs / --logged-out --click "Create an account" --tag hosts
node scripts/preview/shoot.mjs --logged-out person:Mira detail:Mira/Run activity:Mira "challenge:100 km in November" --size both --theme both
node scripts/preview/shoot.mjs --logged-out --social person:Mira person:Mira/check-ins "challenge-link:Autumn kilometres" --size both --theme both
node scripts/preview/shoot.mjs --logged-out person:Alex "/profile/miraokafor.bsky.social?ref=miraokafor.bsky.social" history:Mira/Run
node scripts/preview/shoot.mjs --logged-out /friends settings:Mira/Run folder:Body          # still the sign-in
node scripts/preview/shoot.mjs --logged-out --social person:Mira activity:Mira --absent "re:^Follow\b" --absent "~Unfollow" \
  --absent "~Like" --absent "~Reply to" --absent ~More:                                   # nothing that writes
node scripts/preview/shoot.mjs --logged-out detail:Mira/Run activity:Mira --pds error --size both   # her server didn't answer
node scripts/preview/shoot.mjs --logged-out --social person:Mira --click "Sign in" --click "Your handle" \
  --type alexrivera.bsky.social --press Enter --click "Continue at bsky.social" --expect profile --tag signin   # the round trip
node scripts/preview/shoot.mjs --logged-out --accounts --social person:Mira --click "Sign in" --click "Alex Rivera" \
  --expect profile --tag welcome-back                                                      # back in from Welcome back
```

## `--accounts` (more accounts on this device)

The accounts this browser has signed in with (P9.1, `tracker-accounts`,
`src/utils/accounts.js`), seeded after the signed-out wipe so a stranger's
browser keeps none from an earlier target: Alex (the fixture account, used
now), Mira Okafor (yesterday, still signed in here: her own token,
`preview-account-mira`, which the fake `/oauth/session` answers as her) and
Jonas Berg (nine days ago, signed out). Signed in, Settings' and You's
Accounts row reads "2 signed in" and opens the sheet; signed out, the sign-in
page opens on Welcome back with all three. The file name says `-accounts`.

A press on Mira switches: the app moves the pointer to her token and reloads,
and that document is hers (the init script leaves a pointer it didn't set).
Her session reads and writes her own repo, the one `--social` gives her;
without it that repo is empty, so the switch opens first run. A switch with
changes still queued (`--fail-writes 5xx` and a write first) asks first.

```bash
node scripts/preview/shoot.mjs /settings --accounts --social --click "Accounts 2 signed in" --size both --theme both
node scripts/preview/shoot.mjs /settings --accounts --social --click "Accounts 2 signed in" --click "Add an account" \
  --type samlee.bsky.social --press Enter --tag found                                     # Is this you?
node scripts/preview/shoot.mjs /trackers --accounts --social --fail-writes 5xx --click "Stretch done today" \
  --goto /settings --click "Accounts 2 signed in" --click Mira --tag pending               # one change left behind
node scripts/preview/shoot.mjs /settings --accounts --social --click "Accounts 2 signed in" --click Mira \
  --expect-path / --tag switched                                                           # the switch
node scripts/preview/shoot.mjs /sign-in --logged-out --accounts --size both --theme both   # Welcome back
```

## `--variant deleting:<state>` and `deleted:<left>` (Delete account)

Delete account's own pages (`docs/design/account-deletion.md` §13.3 to §13.5;
`deletion.mjs` has every state). They are drawn at any address but the legal
pages', so the shot is named after the state: `deleting-refused-phone-light.png`.
The word goes with the fixture's variants (`deleting:records,routes`), with
`--accounts`, and with steps.

- `deleting:<state>`: a deletion this device began, its flag in the storage.
  `question` ("Go on deleting?") stays there; any other state presses **Go on
  deleting** and waits for its own words, the fake host, server or device doing
  what brings it on: `records`, `records-past`, `spaces`, `server`, `device`,
  `elsewhere` (another tab), `offline`, `limit`, `limit-tomorrow`, `silent`,
  `refused`, `refused-1`, `deactivated`, `barred`, `scope`, `signin`, `busy`,
  `spaces-unread`, `server-silent`, `device-stuck`. A held call stays held
  until the shot. The waits between tries run forty times as fast where a
  state is only reached after them.
- `deleted:<left>`: the done page with that left behind: `nothing`, `refused`,
  `refused-1`, `deactivated`, `barred`, `silent`, `signin`, `busy`, `spaces`,
  `spaces-perhaps`, `other`, `stripe`, `stripe-pending`, `billing`,
  `spaces-off`. Nobody is signed in; with `--accounts`, Mira is, and it says so.
  `deleted:heard` is the other device: signed in, it hears from the fake
  backend that the data was deleted elsewhere, and is cleared.

Without the variant the fake host and backend still delete, so the real thing
runs from its page to its end. After it this tab's storage is left as the app
left it: nothing is seeded again.

```
node scripts/preview/shoot.mjs / --variant deleting:refused --size both --theme both
node scripts/preview/shoot.mjs / --variant deleting:silent --click "Try again" --click "Try again" --tag thrice
node scripts/preview/shoot.mjs / --variant deleting:records --accounts --click Accounts --tag accounts
node scripts/preview/shoot.mjs /settings/delete-account --click "Delete my data" --click "Delete it all" --tag run
node scripts/preview/shoot.mjs / --variant deleted:heard --size both --focus-walk   # its toast covers nothing on the landing
```

`--all` shoots the page, the question (at `/trackers`), the privacy policy
while a deletion waits, and the done page.

## `--booting` (the boot screen)

The fake BFF holds `/oauth/session` open until the shot is taken, so the gate
stays on `data-app="booting"`: for a returning user (the session hint is
seeded) that is the shell's chrome around the loading screen
(`data-screen="booting"`). It doesn't go with `--logged-out`; the splash a
visitor's loading screen is, is shot with `--updating --logged-out`, below.

```
node scripts/preview/shoot.mjs / --booting --size both --theme both
```

## `--updating` (a new build installing at launch)

An init script gives the page a fake service worker that controls it and
whose update starts installing and never finishes, so the real launch update
gate (`src/utils/updateGate.js`) holds the boot screen; the shot waits until
it says "Updating the app" (after 1.5s; the gate's install budget, 10s, is
the window). The gate's loop guard is cleared per document, so every target
holds. Signed in, the shell's chrome around the page's loading shape, the
words where its sync words go; with `--logged-out`, the splash (the mark,
the app's name, the words under it; still, since a run without `--motion`
is under reduced motion). It doesn't go with `--all`.

`--updating reload` goes on from there: once the words show, the fake
worker's new build takes control (`controllerchange`), the gate reloads
behind the boot screen, and the reloaded page's worker finds nothing new, so
its gate stands down. The build it loads reads the reload's mark
(`tracker-update-reveal`), says "Updating the app" from its first frame and
gives way to the app (`src/app/useBootReveal.js`: the words fade as their
line closes, then the boot screen crossfades into the page). The shot is the
app on the scenario's phase, and the run fails if it still says the words.
Without `--motion` it also tries `<name>-carried-…`, the reloaded boot
screen, which a fast boot can be past before the harness catches it (a note
says so). With `--motion`, the frames are timed from the reveal's start
(`html[data-reveal]`) and named `<name>-reveal-<ms>ms-…`; slow it down with
`--motion-rate` and shoot one job at a time so the frames land where they
say. Without `--motion` the run shoots under reduced motion, as every run
does, so there is no reveal and the app is drawn at once.

With `--logged-out` the boot screen is the splash, and the harness can't
show all of its hand-off: it runs the dev server, where the styles arrive
with the app's code, so the splash `index.html` carries isn't drawn before
that code as it is in a build (whose stylesheet is a `<link>`). The carried
splash of the reloaded page and the splash before the app's code were
checked against `vite build` served by `vite preview` (the plan's log for
2027-01-01 says how).

```
node scripts/preview/shoot.mjs / /profile detail:Run --updating --size both --theme both
node scripts/preview/shoot.mjs / --updating --logged-out
node scripts/preview/shoot.mjs / --updating reload --motion 0,300,600,900,1300,1700 --motion-rate 0.25 --jobs 1
```

## `--spaces` (atproto Spaces)

Spaces are opt-in because no PDS the app meets today serves them, so the run
*without* the flag is the common case. With `--spaces` the harness answers
both gates from `docs/SPACES.md`:

- **The backend grant.** `/oauth/session` returns `capabilities: {spaces:true}`,
  which is the first thing `spaceService.probeSupport` reads.
- **The PDS.** `com.atproto.space.*` and `com.atproto.memberspace.*` (the
  Spaces beta) are served from an in-memory permissioned repo (space → member
  did → collection): `listSpaces`, `listRecords`, `getRecord`, `putRecord`,
  `deleteRecord`, `createSpace` (which needs a `policy`), `getSpace`,
  `updateSpace`, `deleteSpace`, `listMembers`, `putMembers`, `removeMembers`.
  Writes land and read back, as on the public side. A memberspace that
  publishes its members (`publishMembers`) has them as
  `com.atproto.memberspace.member` records in the authority's repo, the way a
  member who isn't the authority reads the roster.
- **The credentialed read.** `POST /spaces/read` assembles every member repo in
  a space, which is how a group's descriptor record (its name) is resolved.
- **Atmosphere Groups** (`--groups`, which implies `--spaces`;
  `scripts/preview/groups.mjs`). `/oauth/session` adds `capabilities.groups`
  and a group host (`groups.test`), and `/groups/*` is answered as
  `backend/api/groups/[action].js` would: two groups, Saturday Long Run
  (`longrun.groups.test`: you're an admin, ask to join, roles admin / Pace
  setter / member, Rowan and Imani confirmed, Sam let in but not confirmed,
  Jo waiting to join, a tracker space with "Long runs this month") and
  Riverside Walkers (`walkers.groups.test`: open, its invite in your inbox).
  Three more have no tie to you: Lido Early Swimmers and Members Only Rowing,
  found by their declarations with `--social`, and Tuesday Track Club, which
  asks people in and is on no list (open `track.groups.test` by its handle).
  Their meta, members, inbox and tracker spaces sit in the `--spaces` store,
  and a group's members space refuses a reader who isn't a member, as a real
  host does. Sign in as the group round-trips at once (the fake host
  approves); `--group-session` starts signed in as Long Run. `requestJoin`,
  `leaveGroup`, `createGroup` and the writes as a group land in the store,
  and so do Run the group's sheets: roles, rules, both spaces' policies (Who
  can see it, Who takes part in tracking), the declaration (Who can find it:
  Long Run starts unlisted), Invites waiting (Long Run's invite to Kai) and
  Delete. Two more groups exist only to be found: Lido Early Swimmers
  (`swim.groups.test`, open, public profile) and Members Only Rowing
  (`closed.groups.test`, whose meta space refuses strangers). A fifth, Tuesday
  Track Club (`track.groups.test`, ask to join), is there to be asked: nothing
  lists it, so open it by its handle (`/friends/groups?group=track.groups.test`).
  With `--social` too, the fake AppView indexes the declarations of Swimmers,
  Walkers and Rowing (sql/030), so Groups and challenges shows Find a group
  with Swimmers alone (Walkers invited you; Rowing's profile can't be read).
  The Notifications page lists the Walkers invite and, with `--group-session`,
  Jo waiting to join Long Run. Shortcuts: `group:longrun`, `group:walkers`.
  `--group-room <mode>` (brings `--groups`) is whether you may start a group on
  the app's own host (D-73): how many of its seven days you have logged on
  (`0` to `7`), `full` (the one you may have), `supporter-full` (all five),
  `stopped` or `fail`: `"/friends/groups/new-group?kind=own" --group-room 4`.
  Without it you may.
  A new group's address and name are held to the backend's own rules
  (`backend/lib/group-names.js`), and the field says so as they are typed (D-83):
  `"/friends/groups/new-group?kind=own" --groups --click 'sel:input[maxlength="63"]'
  --type longrun` is taken, `support` can't be used, and with `--access list` the
  account is an admin, who may use it.
  `--group-members <n>` (3 to 1000; brings `--groups`) gives Long Run and the
  private group Morning run crew that many members, made-up people with an
  admin and two pace setters among them and some with no name: the page's five
  and See all (`group:longrun --group-members 168 --click "See all, Members"
  --expect group-members`), and the whole list by its address,
  `"/friends/groups/members?group=longrun.groups.test"`.
  `--group-requests <n>` (0 to 400; brings `--group-session`) leaves n people
  waiting to join Long Run, Jo first, some with a message and every fifth a
  long one: the page's three and See all (`group:longrun --group-requests 24
  --click "See all 24, Waiting to join" --expect group-requests`), and the
  whole list by its address,
  `"/friends/groups/requests?group=longrun.groups.test"`.
- **Profiles.** `app.bsky.actor.getProfiles` answers for the fixture account and
  the two group members, so the member list reads as people, not DIDs.

`fixture.mjs#buildSpaceFixture` supplies two spaces, both anchored on the
preview account:

| Space | Contents |
|---|---|
| `…/space/app.ethogram.personal/self` | **Resting pulse** (number · value, bpm, plum) with four days of entries. Not "Weight": the public account has one. With `--variant private-fields` Ride's entry parts, with `--variant areas` Body's area part, and with `--variant routes` Cycling's private routes, three entry parts each holding only a route (below). |
| `…/space/app.ethogram.group/<tid>` | A `folder` DESCRIPTOR named **Morning run crew** (that is how a group gets a name); a **Crew km** track in each member's own repo; and the league **Crew 400 km** with one participant record per member. Members: you + Rowan + Imani. |

The group's league is the one cross-user board that works without the
consumer, because its field is assembled from the three member repos through
`POST /spaces/read` rather than from an index. The two tracks fold into the
ordinary load (`trackerStore.mergeSpaceData`).

With `--variant measured` the three **Crew km** tracks and the league's
template measure distance (metres at scale 3: the goal 400 km is 400000000,
Rowan's 14.0 km 14000000), so the group board reads in each viewer's units;
Resting pulse (bpm) stays as it is.

With `--variant metrics` (P8.2) Alex's Crew km carries **Longest run** (the
most in a day, all time: 12.1 km), the tiles of a tracker in a space on its
own page (`space:"Crew km"`; not "This month", which would print the head's
"So far" again, every run of Alex's being this month), and Rowan's carries
**This month** (48.6 km), read through `RemoteTracker` and `/spaces/read`
(`space:Rowan/"Crew km"`); Imani's carries none (`space:Imani/"Crew km"`, a
member's tracker without tiles).

With `--variant private-fields` (P8.3) the personal space also holds the
**private parts** of Ride's rows: one `app.ethogram.entryPart` per Ride
entry, in Alex's own repo there, with the entry's rkey, `{ entry: <the public
entry's at:// URI>, tracker: <Ride's>, fields: [{ key: 'hr', value }],
createdAt }` (`fixture.mjs#rideParts`, from the same rows `buildFixture`
writes). A part names its public entry, never the reverse: the public repo
holds no part and no space URI, the group space holds no part (its type
doesn't declare the collection). The store reads them with the other space
data and joins each to its entry by rkey, and the seeded snapshot already
holds them joined (`entryParts`, and Ride's rows in the store's own shape,
`utils/fieldPrivacy.js#joinEntryParts`), so the warm paint is the loaded one.
Without the variant the personal space answers its `listRecords` of
`…entryPart` with none.

With `--variant areas` (P8.4, D-27) the personal space also holds **Body's
private part**: one `app.ethogram.folderPart` in Alex's own repo there,
with Body's rkey, `{ folder: <Body's public at:// URI>, members: <Body's
members with Resting pulse's space URI after Weight's>, createdAt, updatedAt
}` (`fixture.mjs#areaParts`, reading Body from `buildFixture`). A part names
its public folder, never the reverse: Body's record is unchanged, holding no
space URI, and the group space holds no part (its type doesn't declare the
collection). The seeded snapshot holds it too (`folderParts`, in the store's
shape), so the warm paint is the loaded one; with `--spaces off` only the
snapshot holds it. Without the variant the personal space answers its
`listRecords` of `…folderPart` with none, so no `--spaces` shot turns
partial, and a part the app writes lands in the space (with `--writes`,
`public: false`).

With `--variant routes` (P8.6, D-28) the personal space also holds
**Cycling's private routes**: one `app.ethogram.entryPart` per routed
ride (its three newest), after Ride's, in Alex's own repo there, with the
entry's rkey, `{ entry, tracker: <Cycling's>, fields: [], route: {
polyline }, createdAt }` (a part holding only a route: `fields` stays,
empty; the route is `route.js#storedRoute`'s private one, the whole track
simplified, never the points; `fixture.mjs#cyclingRouteParts`). The public
entries carry no route at all, and the seeded snapshot holds the parts and
the rows joined (`entryParts`; a route-only part leaves the row's value as
it is, the route on `part`) only with `--spaces`. With `--spaces off`, or
without either flag, the rides are imports with no route anywhere (where
spaces don't work a private route is never written, public or private).

**`--variant first-run --spaces`** is a new account on a host that serves
spaces: the gates answer, and the account has no space yet (none of the
sample's spaces, members or space trackers, which would make it not empty
and first run would never open). So first run's last step offers A private
space under Who can see each one, and Finish makes the personal space
(`createSpace`) before the tracker that goes in it; `--writes` shows that
tracker with `public: false` and the check-ins naming only the public ones.
Each check-in the step makes has a row of its own there (`Evening check-in:
who can see it`), and one chosen A private space is written only into the
space. Since D-50 the launch itself makes the personal space (the settings'
move), and `--offline` loads online first, so by Finish the space is there:
the writes queue and the run lands on Home, and the step's own offline words
are no longer shot. `--fail-writes` doesn't reach `createSpace`, so a space
that can't be made isn't shot. With `--spaces early` the sign-in can't keep a
private check-in yet, so the check-ins have no row. The emptying is the run's own (`shoot.mjs`), not
`buildSpaceFixture`'s, whose answer per variant `ios/Tools` reads too.

**`--spaces off`** serves no spaces, exactly as a run without the flag does
(`capabilities: {spaces:false}`, no space XRPC), and says so: it is the only
way to shoot `--variant private-fields` where spaces don't work (another
device, `ENABLE_SPACES` off). Ride's record still names its private column,
no part is served and the snapshot holds none (`buildFixture(…, { spaces:
false })`), so a private column's input is locked with its reason and its
tiles have no figures. The file name says `-spaces-off`. `--variant
private-fields` with neither `--spaces` nor `--spaces off` is refused before
anything starts.

```
node scripts/preview/shoot.mjs --spaces --size both "space:Resting pulse" /settings
node scripts/preview/shoot.mjs --spaces --variant measured --units imperial /friends/groups
node scripts/preview/shoot.mjs --spaces --variant metrics "space:Crew km" "space:Rowan/Crew km" "space:Imani/Crew km"
node scripts/preview/shoot.mjs --spaces --variant private-fields detail:Ride settings:Ride/input log:Ride --verbose   # the parts read, and any part written
node scripts/preview/shoot.mjs --spaces off --variant private-fields detail:Ride log:Ride                          # where spaces don't work
node scripts/preview/shoot.mjs area:Body --spaces --variant areas --size both --theme both --out <dir>                # Body's page, Resting pulse through its part
node scripts/preview/shoot.mjs area:Body --spaces off --variant areas                                               # the part held, not readable here
node scripts/preview/shoot.mjs / --spaces --variant first-run --click Mood --click Running --click Next --click Next --click "choose:Mood: who can see it=A private space" --click "Not now" --writes   # first run: Mood into the personal space, made at Finish
node scripts/preview/shoot.mjs / --spaces --variant first-run --click Mood --click Running --click Next --click Next --click "choose:Evening check-in: who can see it=A private space" --click "Not now" --writes   # first run: the check-in itself private, its trackers public
node scripts/preview/shoot.mjs / --spaces --variant first-run,other-apps --click Books --click Next --click Next   # Books alone: no check-in, no line about check-ins, and why Books has no private space
```

## `--social` (the AppView lit up)

The default run keeps the AppView dark on purpose (`VITE_SUPABASE_URL` unset:
every social surface says it is coming online), because that is the app's
real state until the consumer deploys. `--social` lights it up:

- **The dev server** is started with `VITE_SUPABASE_URL=<origin>/__appview`
  (same origin, so no CORS) and a dummy anon key, so `src/services/supabase.js`
  builds a real client. With `PREVIEW_URL`, start your server that way yourself
  (the run checks).
- **The fake AppView** (`appview.mjs`) answers `<origin>/__appview/rest/v1/…`
  from tables indexed out of every repo in the social fixture by the
  consumer's own registry and row mapper: `trackerapp_tracker_records`,
  `_entry_records` (with `record` jsonb), `_follow_records`, `_like_records`,
  `_comment_records`, `_block_records`, `_challenge_records`,
  `_challenge_participant_records`, `_folder_records`, `_progress_records`,
  `_referral_records`, `trackerapp_notifications` (derived by the consumer's
  notify() hooks), `trackerapp_supporters`, and the views worked out as the SQL
  defines them: `trackerapp_levels` (sql/035's sum; the named people carry
  their artboard level, Alex's is the sum over Alex's own indexed rows, which
  is exactly `deriveLeveling`, 2870, less the one like below),
  `trackerapp_challenge_leaderboard` (sql/022 as sql/025 re-creates it:
  number, time and list, allowlists enforced, entries counted whatever their
  visibility, and a participant whose tracker's `dimension` differs from the
  challenge's left out, `IS NOT DISTINCT FROM` over the consumer's promoted
  columns: a free-text run on a measured challenge, a measured one on a
  free-text challenge, and a tracker not indexed yet on a measured one),
  `trackerapp_tracker_discovery` (public, not archived,
  `save_count` from the copies' `source_uri`) and `trackerapp_referrals`.
  Someone else's row the consumer wouldn't have indexed by `now` (its time
  plus the few seconds' lag) isn't there; Alex's own rows are indexed as the
  store holds them. It reads what the client sends: `select` (columns,
  `alias:col`, casts, json arrows; an embedded resource answers null), `eq neq
  gt gte lt lte like ilike match imatch is in cs cd ov` with `not.`,
  `or=(…)`/`and=(…)` trees, `order` (several keys, nulls first/last),
  `limit`, `offset`, a `Range` header, `Prefer: count=exact` (a
  `Content-Range` total, `HEAD` for a count alone) and the single-object
  `Accept`. **It is as strict as PostgREST about columns**: a table's columns
  are the SQL's (`sql/*.sql`: CREATE TABLE, ADD COLUMN, DROP COLUMN; so
  `unit` and `scale` answer null, as in production) plus what the consumer
  writes, a view's its SELECT list; a select, filter or order naming any
  other column answers 400 `42703 column … does not exist`. That, and a 500
  for anything it can't answer (a bad `imatch` pattern), is printed and listed
  as a note at the end of every run, `--verbose` or not; the page always gets
  an answer. An unknown table or view, an rpc, a write: `[]`, printed once
  with `--verbose`. The tables are a snapshot: what the app writes during a
  shot goes to the fake PDS, not here (the consumer hasn't indexed it yet,
  which is the app's honest situation too).
- **The other hosts** (`socialNet.mjs`): `typeahead.waow.tech`, which a
  search for people asks first, answers `searchActorsTypeahead` with the same
  people as Bluesky's; the public Bluesky AppView answers
  `getProfiles` (400 for more than 25 actors, as Bluesky does), `getProfile`,
  `searchActorsTypeahead`, `resolveHandle` and `app.bsky.graph.getFollows`
  for everyone in the fixture (initials avatars, as the artboards draw them);
  the PLC directory gives each of them a DID document pointing at the fake
  PDS `https://pds.preview.test`, which serves their repos (`getRecord`,
  `listRecords` newest first with a cursor, `describeRepo`). Alex's own repo
  there is the harness's live one, so a write in a click path reads back.
  `--logged-out` serves these hosts too, with the AppView left dark unless
  `--social` is on as well (see "`--logged-out`").
- **Alex's own repo** gains three records, under `--social` only: the like on
  Mira's Run (D11 and DD5 draw her heart filled) and `app.bsky.graph.follow`
  records for Priya and Ben, which `getFollows` answers from (DD5's "You follow
  them on Bluesky" card, which Friends draws from them; the connection
  picker now lists Bluesky follows in Alex's repo too). The like is in the
  store's cold paint as well. **The trade-off:** a like is 2 XP. The levels
  view leaves that one like out, so with the AppView answering (every
  `--social` shot) You reads Level 8, 280 XP to 9; the local
  derivation counts it (2872, 278 to 9), which only shows offline before the
  AppView has ever answered. Nothing else of Alex's changes.
- **Notifications**: on `/notifications` the read mark
  (`tracker-notif-seen-<did>`) is yesterday 21:00, so last night's and
  today's five are new there; on every other path it is `now`, so the tab
  bar carries no badge and You reads a plain "Notifications", as D11 to D16
  draw them. DD1 draws the other state, the unread dot on Home's bell: shoot
  it with `--unread`, which opens every path with the five new (the dot, the
  tab badge, You's "Notifications · 5 new").
- **Nothing after `now`.** The fixture holds no record of anyone else's dated
  later than `now` (a write, a session's stop, an occurrence's finish), nor
  the likes, replies and joins that would hang off one, so `--now
  2026-10-18T12:00` shows Jonas's morning, Tomas's 09:15 follow and nothing of
  the evening. (Alex's own day is the base fixture's, which keeps the
  artboard day whole at any `--now`.)

The people and their week (`socialFixture.mjs`, dated relative to `now`; the
names fit the artboard moment). "Renders" is what the app shows today, where
that differs from the artboard (see "Known gaps" below):

| Who | What the screens show |
|---|---|
| **Mira Okafor** `miraokafor.bsky.social` | today's evening check-in, 20:05 to 20:12 (D11, DD5 "Evening check-in · 20:12"): Run 8.4 km ("Canal loop, finally dry."), Water 8 of 8, Meditate, Reading 40m; her check-ins singleton (Evening: Run, Water, Meditate, Garden log, Reading) and an occurrence for every evening she logged since off 15, on her PDS (in progress, with no finish or skips, when `--now` falls inside it); 3 likes (Jonas, Sam and Alex: the filled heart) and Sam's reply "Dry at last. Same loop tomorrow?" on her Run; this week Run 32.1 km, Reading 5h 05m, the garden note "Picked chard. Last of the tomatoes are on the sill."; five nights of Sleep averaging 7h 20m under a mean goal (D15's tile, "7h 20m · average this week"); her own profile record ("Runner, slow gardener, reads on the bus."); Level 14 Dedicated, 212 followers, 180 following, the head on one line (no supporter chip, as D15 draws it); referred 5; an **unlisted** Mood she rates at 20:11, inside her card's window, which must never show |
| **Sam Lee** `samlee.bsky.social` | today's evening check-in at 19:15 (DD5): Reading 1h 10m (18:00 to 19:10), Water 6 of 8, with his check-ins (Evening: Reading, Water) and occurrences on his PDS; an **unlisted** Run, 22.4 km in October, that still counts on Autumn kilometres (and so stays off Discover and his profile); replies on Alex's Thursday run |
| **Jonas Berg** `jonasberg.bsky.social` | today's morning check-in 07:40: Run 12.0 km, Sleep 6h 50m, Stretch; Run 58.3 km in October; shows his check-in streak (22 days; preferences, check-ins and their occurrences on his PDS); Level 16; his invite-only, unlisted **Sunday long runs** (Alex, Mira and Sam on the list) |
| **Ana Ruiz** | Run 31.0 km in October, push-ups (only people she follows can reply, and she follows Alex, so Alex may); made **100 km in November** (starts on the 1st, 214 in, Jonas among them, and his note on it: "Canal loop on the 1st, anyone?"); follows Alex since Thursday |
| **Tomas Kral** | Couch to 5k, Run 9.8 km in October, steps (only his followers can reply, so Alex reads "Only followers can respond here."); followed Alex this morning |
| **Priya Nair** | Climbing rows (a dataset: route, grade, attempts, sent), sleep; made **8 glasses, 30 days** (running to 31 December, 1,204 in: "1.2k"; D12's "Start any day" is a gap); the one supporter (the badge on the leaderboard and her cards) |
| **Ben Ortiz** | guitar practice sessions (Scales, Songs); only people he follows can reply, and he doesn't follow Alex: "Only people the owner follows can respond here." (`activity:Ben`) |
| **Rowan**, **Imani** | the group members from `--spaces`: a public tracker each, a level |
| **blocked-one** | one of the two accounts Alex blocked (D16): Cold plunges in public tonight at 19:45, a like and a reply on Mira's Run, a follow of Alex last night at 22:00. None of it may reach Alex: All skips them, Mira's Run reads 3 likes and 1 reply, the follow isn't a notification |
| the crowd | 1,300 generated accounts behind the big counts (Mira's followers, the challenge fields, Track this too copies); neighbours never share a surname, and on Mira's Followers and Following the named people come first. They log nothing, except `tarajensen.bsky.social` (crowd 1299), **who blocked Alex** and walks in public tonight at 19:50: hidden from Alex just the same, Discover included (neither Night walks nor Cold plunges is there) |

Alex follows Mira, Jonas and Sam (the base fixture); Mira, Jonas, Sam, Ana,
Tomas and blocked-one follow back. **Autumn kilometres** ranks Jonas 58.3,
Mira 52.0, Alex 47.6, Ana 31.0, Sam 22.4, Tomas 9.8 (D13); Mira and Sam joined
**Read every day** (the longest streak: Mira 14, Sam 4, Alex 2). Alex's notifications: likes and replies on the
Thursday and Saturday runs, the Thursday garden note and today's reading,
follows, the invite, the joins. The leaderboard: Jonas, Mira, Priya, Ana, then
Alex (2,870). Discovery: everyone's public trackers, most saved first (Jonas's
Run, 31). Alex has no referrals and is no supporter, so the level card reads
Level 8, 280 XP to 9 (D16 draws Level 9, 340 to 10, from before D-46's
scoring; its other figures and rows differ too, see "Known gaps"); `--stripe supporter` (or `appstore`) adds Alex to the supporters too.
`scripts/check-preview-social.mjs` drives the app's own feed and notification
services over this fixture, so a regression in any of the read rules above
(visibility, blocks both ways, the reply gates, enrolment counting) fails
there, not only in a shot.

```
node scripts/preview/shoot.mjs --social / /friends /friends/groups /notifications /leaderboard --size both --theme both
node scripts/preview/shoot.mjs --social /friends --click All --tag all
node scripts/preview/shoot.mjs --social /friends --click Discover --click "choose:Kind=Time spent" --tag discover
node scripts/preview/shoot.mjs --social /friends --click "Replies, 1" --tag thread --size both   # D11/DD5's thread on the full card
node scripts/preview/shoot.mjs --social /friends --size wide                                    # DD5 at 1440
node scripts/preview/shoot.mjs --social person:Mira person:Mira/check-ins person:Mira/followers person:Jonas
node scripts/preview/shoot.mjs --social activity:Mira activity:Ben "challenge:Autumn kilometres" "challenge:100 km in November" detail:Mira/Run
node scripts/preview/shoot.mjs --social --now 2026-10-18T12:00 /friends /notifications --tag noon
node scripts/preview/shoot.mjs --social --verbose /friends --click Like   # Sam's card: no figure yet, so plain "Like"
```

The Friends cards read the people's check-ins as the app does: their
check-ins singleton and occurrences straight off their PDS
(`hooks/useFriendsOccurrences.js`, through `socialNet.mjs`; the AppView
doesn't index occurrences, D-2), so Mira's card heads "Evening check-in ·
20:12", Sam's "Evening check-in · 19:15" and Jonas's "Morning check-in ·
07:40", as D11 and DD5 draw them.

### Known gaps against the artboards

What the `--social` shots show today that an artboard draws differently.
`check-preview-social` sets what the app works out (its own pure code, over
the queries its hooks send to the fake AppView and the people's PDS) beside
what the artboard draws for D15's Sleep tile, the Autumn kilometres rank on
Friends and Home (D11, DD5, DD1), D14's head count, DD5's featured card and
the Friends cards' check-in heads (D11, DD5), which now agree (`ok`), and for
D12's "Start any day", which prints a `gap` line. Fixed and gone from the
table: the Friends cards' check-in names (the fixture gives Mira and Sam
their evening occurrences), DD5's "You follow them on Bluesky" (Friends
builds it from `getFollows`), and Notifications, which names people
("Mira Okafor replied", "MO") as every other screen does.

| Artboard | Draws | Renders | Where |
|---|---|---|---|
| D12 | 8 glasses, 30 days "Start any day · 1.2k joined" | "74 days left · 1.2k joined" | the lexicon: a challenge requires `startDate` and `endDate`, so a rolling "start any day" window has no record to say it; the fixture runs it 1 October to 31 December |
| D12, DD5 | Read every day "17 of 18 days" | "2 days in a row" | the longest streak is what wins (D-67), and the base fixture has Alex reading on 10 of October's 18 days, two in a row at most (`READING_DAYS_BEFORE` skips about a third of the days before this week; more reading days would move the 2870 XP that D16 and the checks pin) |
| D16 | "23 days checked in · only you see this" | "24 days checked in" | `utils/youSettings.js`: the longest current streak across your check-ins (the morning's 24, where D16 drew the evening's 23); "only you see this" left out on purpose (the Show my streak row says who sees it, and its sheet that check-in records stay public) |
| D16 | "12 badges" | "11 badges" | the badges this fixture earns (`BADGES` tested against the derived stats) |
| D16 | "Check-in times · 07:00 · 20:30" | "Check-ins · 3" | `utils/youSettings.js`: the row counts the check-ins (spec §10.9) |
| D16 | "Show my check-in streak · Only me" | "Show my streak on my profile · Off" | `utils/youSettings.js` (D-10's words; one line, as every settings row: spec §10.49) |
| D16 | You's settings list, ending at Your data | You is your profile (D15's shape), and every settings row is on Settings | `screens/you/You.jsx`, `screens/settings/SettingsRows.jsx` (D-63, spec §10.73) |

`--social` combines with everything else (`--spaces`, `--variant`, `--all`).
With `--variant measured` every person's km is measured too (their runs,
Rowan's Cycling, Night walks, the crowd's clones and saves, with their
entries, and the km challenges: 100 km in November, Sunday long runs), so
Autumn kilometres keeps all six runners, its totals in metres (Jonas
58300000, read 58.30 km or 36.23 mi); see "`--units`".
With `--variant metrics` Mira's Run carries **Longest run** (the most in a
day, all time, at least 10 km: 9.7 km, the bar nearly full) and **This
month** (52.0 km), read off her record and her entries on her PDS
(`hooks/useRemoteEntries.js`, a public `listRecords` of her `…entry`
collection, paged on its cursor) in each viewer's units; with `measured`
too the target is 10000000 (metres at scale 3). The crowd's Track this too
copies of her Run keep both, as a copy does. `detail:Mira/Run`, signed in
(`--social`) or out (`--logged-out`):

With `--variant private-fields` (P8.3) Mira has a form of her own,
**Swim** (`detail:Mira/Swim`): Distance (metres at scale 3) and Time
(minutes) public, Heart rate private, Calories off her profile, with three
metrics (This week’s distance, Average heart rate, Calories this week), and
three swims before work (Tuesday, Thursday, this morning at 07:46, so the
Friends feed has a card for it). Her entries, on her PDS and in the fake
AppView alike, carry Distance, Time and Calories and never a heart rate:
hers would be parts in her own personal space, which nobody but her reads,
so the fixture holds none and nothing the harness serves has one. The
AppView's tracker row carries her whole `#field[]`, visibility included, so
a broadcast surface (her card, her profile and its tiles) can leave Calories
out, while her tracker's page may show it and must leave Average heart rate
out. Alex's own Ride and Strength rows reach the AppView the same way (their
public entries: Calories and RPE in them, a heart rate never).

With `--variant routes` (P8.6) Mira has a workout of her own, **Running**
(`detail:Mira/Running`: sport run, kraft, routes Public, the run's default
columns and metrics), made 21 days back on a lane of its own (so every
other record of hers keeps its rkey), with three runs she imported from her
watch (Tuesday 18:10, Thursday 07:20 and today 17:30, an hour clear of her
20:12 card, so the Friends feed has a card of its own for it), each written
key for key as the store's import writes one (`auto: true`, `startedAt` and
`endedAt`, no backfill) with its route Public and trimmed
(`fixture.mjs#trackImport` over a loop of her own from a made-up door of
her own: no point within 500 m of her start or her end). The fake AppView's
entry rows carry each polyline in `route` (sql/026), as the consumer
promotes it; every other entry row's `route` is null, and no row anywhere
holds Cycling's private routes (Alex's), which are never in an entry.

```
node scripts/preview/shoot.mjs --social --variant routes /friends detail:Mira/Running --full --size both --theme both   # a friend's public route (her Running card under the evening check-in cards)
node scripts/preview/shoot.mjs --social detail:Mira/Run --variant metrics --size both --theme both
node scripts/preview/shoot.mjs --social detail:Mira/Run --variant metrics,measured --units imperial
node scripts/preview/shoot.mjs --logged-out detail:Mira/Run detail:Run --variant metrics --verbose   # the public listRecords pages
node scripts/preview/shoot.mjs --social --spaces --variant private-fields /friends detail:Mira/Swim person:Mira   # no private value, nothing off her profile on a broadcast surface
```

## `--referral <who>` (an invite)

Seeds `tracker-pending-ref` with that person's handle (a DID stays a DID),
which is what `?ref=<handle>` leaves behind, signed in or out, and answers who
they are (profiles and `resolveHandle`) even without `--social`. The store
resolves it after the load, so first run asks "Did Mira Okafor invite you?"
and Settings shows "You were invited".

```
node scripts/preview/shoot.mjs --referral mira --variant first-run / --click Running --click Next --tag invite
node scripts/preview/shoot.mjs --referral miraokafor.bsky.social /settings --full
```

`--referral mira:app`, `mira:challenge` and `mira:group` seed what an invite's own
address leaves (D-78, `utils/inviteLink.js`): the public pages, the landing and
the sign-in then say who asked and to what, and first run's first step is the
question. `--referral nobody` is an address anyone could type, whose handle
leads nowhere: nobody is named, and the question is dropped.

```
node scripts/preview/shoot.mjs --referral mira:challenge --logged-out / "challenge:Easy rides" --size both
node scripts/preview/shoot.mjs --referral mira:app --variant first-run / --social
```

## `--invites <counted>[/<joined>]` (what bringing friends earns)

The supporter status answers as `backend/lib/invites.js` does (D-78): the steps, the
days, how many friends count, how many joined, and with three or ten what that
earned (`until`, and an active supporter through `invites`). With `--social` the
friends are the fixture's people. Without the flag the status has no `invites`,
as a backend without `sql/042`, and nothing on any screen mentions earning.
The pictures in the Invite sheet are the real cards, drawn by `cards.mjs` over the
run's fakes (`/api/og?path=…`), the same code the edge function runs.

```
node scripts/preview/shoot.mjs --social --invites 1/2 /friends /profile /settings/invites --size both
node scripts/preview/shoot.mjs --social --invites 1/2 /friends --click "Invite friends" --tag sheet
```

## `--referrals <n>` (people who joined through your link)

Puts an `app.ethogram.referral` record naming the fixture account in `n`
crowd accounts' repos (1 to 100, dated days back), which the fake AppView
indexes with the consumer's own mapper, so `trackerapp_referrals` counts `n`
for Alex. It implies `--social` (only the fake AppView answers the count). The
invites page then reads "4 people" and marks the ladder's steps Reached up to
where you are; the levels view adds 100 XP per person, as `sql/018` does, so
You's level moves with it. The file name gains `-referrals-<n>`.

```
node scripts/preview/shoot.mjs --referrals 4 /settings/invites --size both --theme both
node scripts/preview/shoot.mjs --referrals 10 /settings/invites --tag ambassador
```

## `--share <Tracker>[:trigger]` (posting to Bluesky as you log)

Turns that tracker's auto-share on (`share: { enabled: true, every: 1,
includeStreak: true }`, plus `trigger` for goal, record or streak) and sets
`preferences.autoShareEnabled` to true, in the fake PDS and the cold paint
alike, so a log through any path reaches `state/trackerStore.js#maybeAutoShare`.
The first post per tracker on a device opens the composer as a preview (Post
or Not now) instead of posting. Logging is a step: the Trackers list's one-tap
action is named for it ("Mark Stretch done today", "Log Run"). The file name
gains `-share-<tracker>[-<trigger>]`; a name the fixture doesn't have fails
before anything is shot. The composer is a lazy chunk: a step that opens it
(`done:evening --click "Share to Bluesky"`) needs `--wait 3000` or more
(up to 9000 on a cold cache), or the shot lands before it opens.

```
node scripts/preview/shoot.mjs --share Stretch /trackers --click "Mark Stretch done today" --wait 1200 --size both --theme both
node scripts/preview/shoot.mjs --share Run:goal log:Run --click "Log 5.9 km" --tag goal
```

## `--units <metric|imperial|device:metric|device:imperial>` (P8.1)

Which system the figures are read in (D-24, D-25), for the units screens and
for every measured figure. The app reads the account's `preferences.units`,
else the device's region (`src/utils/units.js#systemFromPreference`, over
`navigator.language`):

- **`metric`, `imperial`**: the account's choice, written to the fixture's
  `preferences.units` (the fake PDS and the cold paint alike). Signed out
  (`--logged-out`) a visitor has no account to read, so the device's
  language says it instead (`en-GB`, `en-US`).
- **`device:metric`, `device:imperial`**: only the device's language
  (`navigator.language` and `languages`, set before the app runs), the
  account's `preferences.units` left unset: the Units row shows the device's
  default chosen, and nothing is written until a choice is made.

The browser context's own locale stays `en-GB` either way, so dates format as
they always do. Without `--units` there is no `units` key and the en-GB
browser reads metric. The file name ends `-units-<s>` (`-units-imperial`,
`-units-device-imperial`), after every other suffix.

The default fixture is all free text (km and kg as words), so `--units` alone
moves only the Units row. Pair it with `--variant measured` (Run, Weight,
Strength's weight and Autumn kilometres in base units; see "Variants"): on
metric it reads as the default does, allowing for each unit's own places
(km at two: "14.10 of 20 km"; kg at one: "80.0 kg") and thousands grouping on
measured figures; on imperial it reads miles and pounds.

```
node scripts/preview/shoot.mjs --variant measured --units metric / /trackers detail:Run detail:Strength --size both   # as the default, km at two places
node scripts/preview/shoot.mjs --variant measured --units imperial / /trackers detail:Run detail:Weight --size both  # miles and pounds
node scripts/preview/shoot.mjs --units imperial /settings                                  # the Units row, Imperial chosen
node scripts/preview/shoot.mjs --units device:imperial /settings                           # the device's default chosen, nothing written
node scripts/preview/shoot.mjs --variant measured settings:Run/input                       # Measures: Distance (locked: Run has entries)
node scripts/preview/shoot.mjs --variant measured --social --units imperial /friends "challenge:Autumn kilometres"
node scripts/preview/shoot.mjs --logged-out --units imperial --variant measured person:me  # a visitor on an en-US device
node scripts/preview/shoot.mjs /trackers/new --click "Km run, kg, money" --click Next --click Unit --type km   # the "Measure as distance" offer
node scripts/preview/shoot.mjs /trackers/new --click "Km run, kg, money" --click Next --click "choose:Measures=Distance"  # measured: the Unit select, no precision
node scripts/preview/shoot.mjs /trackers/new --click "Lifts, meals" --click Next             # a form's columns, each with Measures
node scripts/preview/shoot.mjs /trackers/new --click "A workout" --click Run --click Next     # a workout's columns: the run's on, the rest offered
```

New tracker's amount kind is reached quickest by its description ("Km run,
kg, money"): `--click "An amount"` finds the card's hidden radio, waits out
its 4 seconds and then presses the card's label, as `--click "A workout"`
and `--click Run` do. After a `--type` the harness waits two frames, so what
the typing shows (the offer) is in the shot.

## `--stripe <off|configured|supporter|appstore|appstore-ending|patreon|ended|anisota|granted|anisota-ended>`

What `/api/stripe/status` says (without the flag it answers an empty success,
which the app reads as "unknown", as before): `off` (Stripe isn't set up: the
Support row goes), `configured` (no subscription: a button for each plan),
`supporter` (an active monthly one: "Supporter", Manage), `appstore` (an
active yearly one bought in the iOS app and none through Stripe: no Manage,
the line that says it is changed in the Apple Account's settings),
`appstore-ending` (that one cancelled, with weeks left), `patreon` and
`ended` (a monthly one over ten days ago, inside the 30 days). `anisota`,
`granted` and `anisota-ended` are the people who don't pay (D-55). Each
answers `billing` as the server does, which Delete account's page reads
(without the flag that page says what it says when it can't tell). Checkout and the
billing portal are form POSTs; the fake BFF answers them 204, so the page
stays put, and `--verbose` prints the Stripe URL it would have opened.

```
node scripts/preview/shoot.mjs --stripe supporter /settings --full
node scripts/preview/shoot.mjs --stripe appstore /settings --click "Support the app" --tag sheet
node scripts/preview/shoot.mjs --stripe configured --verbose /settings --click "Support the app" --click 'Support for $50 a year 2 months free' --tag checkout
```

## `--access <list|alone|denied|fail>`

The account is an admin of People with full access (D-55): Settings has the
Admin row with the page behind it (D-71), and `/settings/access` answers a list (`list`: two admins, two people and
one whose profile can't be found), only Alex with nobody through Anisota
(`alone`), not an admin after all (`denied`) or nothing (`fail`). A change is
kept for the run, by the server's rules.

```
node scripts/preview/shoot.mjs --social --access list /settings/access --click "Jonas Berg" --tag person
node scripts/preview/shoot.mjs --social --access list /settings/access --click "Add people" --click "Who to add" --type row --press Enter --click "Add" --tag added
node scripts/preview/shoot.mjs --social --access alone /settings/access --click "re:Alex Rivera" --tag last-admin
```

## `--hosted-groups <list|crowd|stale|unset|nocount|none|denied|fail>`

The groups on the group host we run (D-70), for an admin (or, with
`--moderator`, a moderator): Admin has the row (D-71), and `/settings/groups`
answers nine groups with how many people are in each, one each switched off,
taken down and moving here (`list`), 150 more (`crowd`), a count that stopped
five hours ago (`stale`), the list with no counts (`unset`, no key yet;
`nocount`, the count didn't come), no groups (`none`), a refusal (`denied`) or
nothing (`fail`). The fake host's own five open, and say their names where
anyone may read them.

```
node scripts/preview/shoot.mjs --hosted-groups list /settings/groups --full --size both --theme both
node scripts/preview/shoot.mjs --hosted-groups list /settings/groups --click "Largest" --tag largest
node scripts/preview/shoot.mjs --moderator --hosted-groups list /settings/admin --full
```

## `--feedback [open|moderator|owner|setup|closed|empty|ask|partial|error]` (D-61)

The feedback board, over fakes of everything it reads: the board's record
and the moderators' in the owner's repo, five people's feedback, replies and
votes in theirs (Tove, Kofi, Ines, Omar, and Lena, whom the owner named a
moderator), Alex's own in the fake PDS, the link index
(`constellation.microcosm.blue`) and the record cache
(`slingshot.microcosm.blue`). Nine pieces of feedback: one pinned and
planned, one under review with two replies, one of Alex's in progress, two
with no status, one in the backlog, one closed with its replies closed, one
declined, one hidden.

| Mode | What it shows |
|---|---|
| `open` (the bare flag) | the board as one of the people: vote, reply, send |
| `moderator` | Alex is named a moderator: a status select on each row, the tools in an item's More, the hidden one listed |
| `owner` | Alex owns the board (the dev server is started with `VITE_FEEDBACK_OWNER_DID`): also More → Moderators |
| `setup` | Alex owns it and it isn't made yet: "Set up the feedback board" |
| `closed` | nobody has made it: "Feedback isn’t open yet" |
| `empty` | made, with nothing sent |
| `ask` | the sign-in may not write feedback yet: a vote, a reply or Send opens the Allow sheet, and a write before it is answered `SCOPE_MISSING` as the real backend does |
| `partial` | the cache fails for one person's records: "Some feedback didn’t load." |
| `error` | the owner's host doesn't answer: "Feedback didn’t load" |

The file name ends `-feedback` or `-feedback-<mode>`. `--all` lights it
(`open`) for its own rows: `/feedback`, one piece of feedback, and signed
out the sign-in. A write lands in the fake PDS as any does (`--writes`
shows each whole), and the fakes answer it back: a vote is counted, a new
piece of feedback is on the board at the next read.

```
node scripts/preview/shoot.mjs /feedback feedback:clock --feedback --size both --theme both
node scripts/preview/shoot.mjs /feedback --feedback moderator --click "sel:[aria-label^='Status: An Apple Watch app']"
node scripts/preview/shoot.mjs /feedback --feedback --click "Send feedback" --click "Bug" --click "sel:[role=dialog] input[type=text]" --type "The week starts on the wrong day" --click "Send" --writes
node scripts/preview/shoot.mjs feedback:clock --feedback ask --click "sel:main button[aria-pressed]" --tag allow
node scripts/preview/shoot.mjs /feedback --feedback owner --click "More" --click "Moderators" --tag moderators
node scripts/preview/shoot.mjs /feedback --feedback setup
```

## `--usage <year|new|off|denied|fail>` (D-71)

The account is an admin, and `/api/admin/usage` answers made-up figures, the same
ones at every run for a `--now`: most of a year of an app that grew (`year`), a week
of one that has just begun counting who opens it (`new`), a database without
`sql/040` (`off`), not an admin after all (`denied`) or nothing (`fail`). Add
`--moderator` for both rows, or `--moderator` alone for someone who only moderates.

```
node scripts/preview/shoot.mjs /settings/admin --usage year --moderator --size both --theme both
node scripts/preview/shoot.mjs "/settings/admin?by=month" /settings/admin/usage/opened --usage year
```

## `--news [open|writer|switch|owner|setup|ask|empty|error]` (D-68)

The updates about the app, over a fake of the one thing they are read from:
the host of the app's own account, `ethogram.app`, with a standard.site
publication and five updates (one with a picture, signed by Mira; one signed by
Alex; three from the app). Add `--social` for a signer's name and face.

| Mode | What it shows |
|---|---|
| `open` (the bare flag) | them as anyone reads them, a visitor too (`--logged-out`) |
| `writer` | `@ethogram.app` is signed in on this device beside Alex: Write an update, From, Edit, Delete |
| `switch` | the same, but its server hasn't been asked yet: publishing offers the switch to it |
| `owner` | Alex is the account that publishes (the dev server is started with `VITE_NEWS_OWNER_DID`) |
| `setup` | the same, before the publication is made: "Set up updates" |
| `ask` | `setup`, and the sign-in may not write them yet: the Allow sheet, then a fake trip that grants it |
| `empty` | `writer`, with nothing published |
| `error` | the host doesn't answer: "The updates didn’t load" |

The file name ends `-news` or `-news-<mode>`. `--all` lights it for its own
rows: the page, one update and the editor, and signed out the first two and the
sign-in. A write lands in the fake host and reads back (`--writes` shows it).

```
node scripts/preview/shoot.mjs /updates news:challenges --news --social --size both --theme both
node scripts/preview/shoot.mjs /updates/new --news writer --size both
node scripts/preview/shoot.mjs /notifications --news --social
node scripts/preview/shoot.mjs /updates --news ask --click "Set up updates" --tag allow
node scripts/preview/shoot.mjs news:files --news writer --click "sel:main [aria-haspopup=menu]" --click "Delete" --tag delete
```

## `--community [open|switch|host|empty|error]` (D-81)

The challenges the app itself hosts, over a fake of the one thing they are read
from: the host of the app's own account, `ethogram.app`, with six challenges, one
of them (`together`) a target everyone reaches together (D-81 §14).
Add `--social` for the boards, how many are in, who, and what they have added up.

| Mode | What it shows |
|---|---|
| `open` (the bare flag) | them as anyone reads them, a visitor too (`--logged-out`) |
| `switch` | `@ethogram.app` is signed in on this device beside Alex: Start a community challenge, which switches to it |
| `host` | Alex is the account that hosts them (the dev server is started with `VITE_COMMUNITY_OWNER_DID`): starting one, New challenge's words in that account |
| `empty` | none yet |
| `error` | the host doesn't answer: "The community challenges didn’t load" |

The file name ends `-community` or `-community-<mode>`. `--all` lights it for its
own rows: the page and one challenge, and the page signed out.

```
node scripts/preview/shoot.mjs /community /friends/groups /friends --community --social --size both --theme both
node scripts/preview/shoot.mjs community:outside --community --social --click "Join"
node scripts/preview/shoot.mjs community:together --community --social --size both --theme both
node scripts/preview/shoot.mjs /community --community host --click "Start a community challenge"
node scripts/preview/shoot.mjs /notifications --community --social
```

## `--limits <trackers>[/<boards>]`

The free limits the same answer carries (D-43): `5/1` leaves the sample
account's five oldest active trackers in use and the rest read only, and the
older of the `dashboards` variant's boards editable. A supporter
(`--stripe supporter`) or `--stripe ended` lifts them. What a run says of them
is `check-limits`' to assert; this is for looking.

```
node scripts/preview/shoot.mjs --limits 5/1 --variant dashboards detail:Run /trackers/board /trackers/new
node scripts/preview/shoot.mjs --limits 5/1 --stripe ended /settings --click "Support the app" --tag sheet
```

## `--prices <usd|cents|jpy|monthly|failed|none>`

What the plans cost in the same answer (D-47; `flags.mjs#PRICE_SETS`), which
the Support card and sheet print. The figures are made up: the real ones are
read from Stripe by the backend. `usd` ($5 a month, $50 a year, so "2 months
free") is what `--stripe` brings; `cents` has odd amounts and a yearly price
that saves under a month, `jpy` a currency with no minor unit and tax
included, `monthly` one plan, `failed` a null for each plan (Stripe didn't
answer: the plans by name, as before D-47) and `none` no prices at all.
`--social` has supporters to look at: Priya is one, and `--stripe supporter`
makes the sample account one, so a press on the mark after a name opens its
sheet. What a run says is `check-support`'s to assert; this is for looking.

```
node scripts/preview/shoot.mjs --stripe configured --limits 12/2 /profile /settings
node scripts/preview/shoot.mjs --stripe configured --limits 12/2 --prices jpy /profile --click "Support the app" --tag sheet
node scripts/preview/shoot.mjs --stripe configured --limits 12/2 /profile --click "Support the app" --size 375x600,440x720 --tag short   # a short phone: both plans' buttons stay in view
node scripts/preview/shoot.mjs --social --stripe configured person:Priya --click "Supporter" --tag badge
```

## `--report <sent|not-set-up|signed-out|rate-limited|error|hold>`

What the fake BFF's `/moderation/report` answers, so every state of the one
report sheet (`screens/moderation/ReportSheet.jsx`) can be shot. Each answer
is the one `backend/api/moderation/report.js` sends in that state: `sent` (the
default: a stored report, then the thanks and Block), `not-set-up` (`503 {
code: 'not_configured' }`: nowhere to keep reports, so the sheet says
reporting isn't available and still offers Block), `signed-out` (401: the
lapsed line and Sign in), `rate-limited` (`429 { code: 'rate_limited' }`),
`error` (500: "Couldn't send the report"), `hold` (no answer before the shot,
so Send stays busy). Offline needs no flag: `--offline` (Send is marked
aria-disabled and says it needs a connection; `--click "Send report"` still
presses it).

```
node scripts/preview/shoot.mjs --social --report signed-out /friends --click "More: report or block" --click "Report Run 8.4 km" --click Spam --click "Send report" --size both --theme both
node scripts/preview/shoot.mjs --social --report hold /friends --click "More: report or block" --click "Report Run 8.4 km" --click Spam --click "Send report" --tag busy
node scripts/preview/shoot.mjs --social "challenge:100 km in November" --click "More: Jonas Berg" --click "Report this note" --tag note   # someone else's note
```

Share (P19.7) is the first row of the same menus, where the tracker or the log is
public. Chromium has no share sheet here, so it reads "Copy link":

```
node scripts/preview/shoot.mjs --social /friends --click "More: report or block" --click "Copy a link"   # a card of several asks which
node scripts/preview/shoot.mjs detail:Run --click "More: share"          # your own; detail:Mood, off your profile, has no three dots
node scripts/preview/shoot.mjs detail:Run --click "Change or share the entry"
```

## `--moderator` and `--moderated <marks>` (D-66)

Moderators' controls (`docs/MODERATION.md` §4). Both bring `--social`: the
index is where a hide is enforced, so the fake one has to be lit.

`--moderator` makes Alex a moderator: `/oauth/session` says
`capabilities.moderator`, every menu that carries Report gains the
moderator's items (the menu's name becomes "More: report, block or moderate
Mira Okafor"), and `/settings/moderation` has a queue: two reports about one
of Tomas's check-ins, one about a reply and one about Ben's account, and with
`--feedback` one about a piece of feedback on the fake board, which the fake
endpoint won't hide (400 `not_indexed`, as the real one). The fake
`/moderation/review` acts as `sql/038` does (a stop replaces a limit, a limit
asked for where a stop stands answers the stop as `already`, an action closes
the reports it answers, an undo reopens them), and from that moment the fake
index leaves the rows out, as production's read rules would: a stopped
account's, a hidden record's, and what points at either (a hidden tracker's
check-ins, the replies under them, everyone's place in a stopped account's
challenge). With either flag the fake index is one with `sql/038` in: it
refuses `trackerapp_challenge_leaderboard` by name (401, `42501`), so a board
draws only if the app reads `trackerapp_challenge_standings`. Without
`--moderator` the endpoint answers 403 `not_moderator` and nothing is drawn.

`--moderated` is what stood before the page opened, by another moderator:
`stop:Jonas` (nothing of his is shown), `limit:Sam` (off All, Following,
Discover, Starting soon and the leaderboard; her profile still opens), and
`hide:` with one of the harness's own shortcuts for a record
(`hide:detail:Mira/Run` a tracker, `hide:activity:Mira` her newest check-in,
`hide:challenge:100 km in November`). Alone, the viewer is anyone else: the
page says it isn't available and offers nothing. With `--moderator` the same
page has the button that undoes it, and Hidden lists all of it. A hidden
challenge the account joined keeps a row on Groups and challenges ("A
challenge that isn’t shown") and its page offers Remove it from your list:
join one and hide it as steps, as the last line below does.

```
node scripts/preview/shoot.mjs --moderator /settings/moderation --size both --theme both
node scripts/preview/shoot.mjs --moderator /settings/moderation --click "Check-in by Tomas Kral"     # a group of reports
node scripts/preview/shoot.mjs --moderator --feedback /settings/moderation --click "Feedback by"    # a report about feedback: no Hide, Open it
node scripts/preview/shoot.mjs --moderator /friends --click "nth:0:More: report, block or moderate Mira Okafor" --click "Keep Mira Okafor off feeds"   # the confirm
node scripts/preview/shoot.mjs --moderator /friends --click "nth:0:More: report, block or moderate Mira Okafor" --click "Hide Run 8.4 km for everyone" --click Undo
node scripts/preview/shoot.mjs --moderated "stop:Jonas,hide:detail:Mira/Run" person:Jonas detail:Mira/Run activity:Mira    # as anyone else
node scripts/preview/shoot.mjs --moderator --moderated "stop:Jonas,limit:Sam,hide:detail:Mira/Run" /settings/moderation --click Hidden
node scripts/preview/shoot.mjs --logged-out --moderated stop:Jonas person:Jonas                                            # a visitor
node scripts/preview/shoot.mjs --moderator challenge:"100 km in November" --click Join --click "nth:1:Join" --click More --click "Hide for everyone" --goto /friends/groups   # one you joined, taken down
```

## `--terms <accepted|due|fail>` and `--email <kept|news|unconfirmed|none|fail>` (D-40, D-41)

`--terms` is what `/oauth/session` says about the terms. Without it the fake
backend keeps no acceptances (`capabilities.terms` absent), as one from before
`sql/034`, so nobody is asked and every other shot is as it was. `accepted`:
this version is kept, the app as ever. `due`: none is kept, so the gate draws
the step that asks (`data-app="terms"`, `main[data-screen="accept-terms"]`) at
every address but the legal pages; Agree and continue is kept, and the gate
goes on to first run or the app. `fail`: due, and the acceptance isn't kept
(503), so the page says so and stays.

`--email` is a backend that keeps addresses (`capabilities.email`) and what
`/account/email` answers: `kept` (alex@example.com, confirmed, both choices
off), `news` (kept, the newsletter on), `unconfirmed`, `none` (no address is
kept: the host gave none, or the sign-in is from before), `fail` (503). With
an address Settings gets its Email newsletter and Email notifications rows,
each a sheet of On and Off, and with `--terms due` the terms page its email
line and the newsletter's tick (the line alone with `none` or `fail`). The
choices are remembered for the run. Without the flag `/account/email` answers
503 and Settings draws no email row.

```
node scripts/preview/shoot.mjs / --terms due --email kept --size both --theme both --axe --focus-walk
node scripts/preview/shoot.mjs / --terms due --click "Agree and continue" --expect home
node scripts/preview/shoot.mjs / --terms due --variant first-run --click "Agree and continue" --expect first-run
node scripts/preview/shoot.mjs / --terms due --click "Terms of use" --expect terms
node scripts/preview/shoot.mjs / --terms fail --click "Agree and continue"
node scripts/preview/shoot.mjs / --terms due --email none
node scripts/preview/shoot.mjs /settings --terms accepted --email kept --click "Email newsletter Off" --size both --theme both
node scripts/preview/shoot.mjs /settings --terms accepted --email news --click "Email notifications Off" --click "On"
```

## `--bsky-profile`

Puts an `app.bsky.actor.profile` record (rkey `self`: "Alex Rivera", a bio,
no pictures) in the account's own repo, so first run's profile step offers
Use Bluesky and Import and edit; with `--social` the public profile carries
the same bio.

```
node scripts/preview/shoot.mjs --bsky-profile --variant first-run / --click Running --click Next --tag profile
```

## `--pictures`

Without it nobody has a picture and no book a cover, as the artboards have
initials. With it (`pictures.mjs`) everyone has a Bluesky picture, which the
session and the public AppView name as Bluesky does; Alex's profile here has the
same one (imported), and with `--social` Mira's has one of her own; the
`library` variant's books and films have their covers, all but Infinite Jest's.
Alex's host is then one of Bluesky's (`https://home.us-east.host.bsky.network`),
the people's isn't, since the app asks Bluesky's picture host for a small copy
only of what is on Bluesky's own hosts.

Each picture is one flat colour, the same at any size, so a shot is the same
whichever address drew it. An address the real server wouldn't know (a size it
hasn't, a blob no record of that person names, another person's host) is
answered 400 and is a problem.

```
node scripts/preview/shoot.mjs --pictures --variant library detail:Books detail:Films
node scripts/preview/shoot.mjs --pictures --social /profile /friends /notifications person:Mira
```

## `--offline`

The app boots and loads online (the dev server can't serve it offline: there
is no service worker in dev), then the browser context goes offline before
the steps and the shot (`navigator.onLine` false, every request fails), so the
offline words and queued writes can be shot. Each target goes back online to
load.

**`--preload`**, which `--offline` turns on: in production the PWA precaches
every screen's chunk, but the dev server only serves a lazy screen when it is
first asked for, so a step that moves offline to a screen not yet loaded would
meet the route error ("This page didn't load"). Before going offline the run
imports every lazy module the route table uses (`src/app/screens.jsx`'s
`LOADERS`, the landing among them, plus `OverlayHost.jsx`'s sheets;
`flags.mjs#lazyModuleUrls` reads them off the source), into the page's own
module map, so the app's `React.lazy()` finds them there. Nothing renders
differently for it. `--no-preload` shoots the route error on purpose;
`--preload` alone works online too. A module that won't import is a note.

```
node scripts/preview/shoot.mjs --offline / /friends --social
node scripts/preview/shoot.mjs --offline --social /friends --click Like --tag queued   # "Offline · 1 change to sync"
node scripts/preview/shoot.mjs --offline /trackers --click "New tracker" --size desktop --tag new   # New tracker, offline
node scripts/preview/shoot.mjs --offline /trackers --click "Log or start something" --click "New tracker" --tag new   # the same on a phone, from the plus
node scripts/preview/shoot.mjs --offline --no-preload /trackers --click "New tracker" --size desktop --tag new-nopreload   # the route error
```

## `--cold` and `--first-load <fail|hold>` (P6.18)

A new device and its first load. `--cold` seeds no store snapshot
(`tracker-cache-v2-<did>` empty, which says that one an earlier target's load
saved in the database is none either), so the gate holds the boot screen until the first load against the fake
PDS lands (`app/gate.js`), then the app paints from what it read. On its own
the shots end as the default ones do (the file name gains `-cold`).

`--first-load` makes that first load go wrong, so the loading and the
failed-first-load states can be shot. It implies `--cold` (`--no-cold` keeps
the snapshot: a returning device whose load fails, `-warm` in the name; see
the paragraph on `-warm` below for what that shows):

- `fail`: the first `com.atproto.repo.listRecords` of each of the account's
  own collections answers 503, from the account's host (a page of HTML, as
  from what stands in front of it) and then through the BFF, where the app
  asks it again (`{ success: false, code: 'UpstreamFailure' }`, as it relays
  a PDS that didn't answer), so the store's first load fails
  (`status: 'error'`, its entries read throws) and the gate opens on an
  empty account. A screen that draws its own card for it says it there, with
  Try again, and LoadErrorPrompt's toast stands aside while the card is up
  (`state/loadErrorStore.js#useLoadErrorCard`, through `hooks/useLoadRetry`
  on most): Home's card ("Your trackers didn't load"), the check-in's, the
  summary's, the check-ins list's and setup's, the log sheet's picker, the
  Trackers list's and board's error, the card in the level card's place on
  You and Achievements ("Your level and badges come from them":
  `screens/you/LoadFailed.jsx`), and Friends' and Groups' "Couldn't load your
  challenges." (`screens/groups/OwnUnknown.jsx`). The toast (Try again)
  shows where no screen says it (Settings, for one). Every later read goes
  through, so `--click "Try again"` (the store's refresh) loads the account and
  the recovery can be shot. Reads of other repos and `getRecord` are left alone.
- `hold`: every `listRecords` of the account's collections is held open until
  the shot (and answered after it), so the first load never lands. The app
  gives the account's host ten seconds and then asks through the BFF, which
  holds it too. The gate
  holds the boot screen (`data-app="booting"`, `data-screen="booting"`); the
  run accepts `ready` too, should the app draw its own loading shapes instead.
  The held reads don't count for the quiet wait. The preferences `getRecord`
  isn't held, so the fixture account's `onboardedAt` lands and the boot
  screen sits in the shell (`gate.js#bootChrome`); with `--variant first-run`
  (no preferences) it has the sidebar on desktop and no tab bar on a phone
  (`bootChrome`'s `'side'`), though that run then reports that first run
  never opened.

**What no mode reaches.** You's and Achievements' loading shapes (the level
and badge skeletons) draw while the store's status is `idle` or `loading`,
and the gate holds the boot screen for exactly those statuses
(`app/gate.js#gatePhase`), so `hold` shoots the boot screen on `/profile` and
`/achievements` too, and a Try again doesn't reach them while it runs either.

**`-warm` shows only where a screen reads an absence.** A device with a
snapshot keeps painting it when the load fails (`state/trackerStore.js#load`
leaves `status: 'ready'` and only stamps `settledAt`), and LoadErrorPrompt
speaks only for `status: 'error'`, so a screen drawn from what the snapshot
holds shoots the same PNG as the default run (Home, Trackers, You, Friends
and a challenge you are in do). A screen that reads an absence is the
exception: with no whole load behind it, an absence proves nothing
(`utils/trackerPage.js#missingState`). A link to one of your records that the
snapshot doesn't hold: where the default run reads it as gone (the tracker
page and its settings say so; a board in `?board=` falls back to the default
board), `fail --no-cold` says it didn't load, with Try again, and
`hold --no-cold` draws the loading shapes. Not being in a challenge or not
following someone (`utils/ownRecords.js#ownRecordsState`, through
`hooks/useOwnRecords`): with `--social`, a challenge you haven't joined
(`challenge:"100 km in November"`) says your challenges couldn't be loaded,
with Try again in Join's place; Groups (`/friends/groups`) leaves Starting
soon out; and on someone you don't follow (`person:Rowan`) Follow and Track
this too are held (aria-disabled; a press says why). `hold --no-cold` makes
them wait (busy, or a row's shape).

`--verbose` prints each read `fail` refused. `--first-load` doesn't go with
`--logged-out`, `--booting` or `--all`.

```
node scripts/preview/shoot.mjs --first-load fail / /trackers /profile /achievements --size both --theme both
node scripts/preview/shoot.mjs --first-load fail / --click "Try again" --tag retry   # the recovery: the account loads
node scripts/preview/shoot.mjs --first-load fail / --size desktop --click "Log something" --tag log   # the log sheet's picker
node scripts/preview/shoot.mjs --first-load hold / /profile --size both              # the boot screen, held
node scripts/preview/shoot.mjs --first-load fail --no-cold "/trackers/board?board=gone" \
  /profile/did:plc:preview7harness7fixturez/app.ethogram.number/gone        # a link the snapshot lacks: didn't load, not gone
node scripts/preview/shoot.mjs --cold / --size both                                   # a new device, once it has loaded
```

## `--goto <path>` (moving without a reload)

A step, run in order with `--click`, `--type` and `--press`: it moves the
loaded app to another path the way a link in the app does, through
`app/nav.js#go` (the `navigate()` that `app/effects/RouterBridge.jsx`
registers in `state/router.js`), falling back to `history.pushState` and a
`popstate` event (which `createBrowserRouter` listens for) if that module
can't be had, then waits for the new screen. Nothing reloads, so this
device's state from the earlier steps (a let-go catch-up, a toast, an open
draft, the offline store) carries over. The argument is a path or a shortcut
(`checkin:evening`, `detail:Run`). Offline it needs the screen's module
loaded, which `--preload` (on with `--offline`) sees to.

The wait is more than a selector, because the router runs with
`v7_startTransition` (`src/main.jsx`): while the next screen's chunk loads,
React keeps the old screen up rather than the loading fallback, and the old
`<main>` would pass at once. So it waits for the address to move (to the
path, or anywhere else should the route redirect: `/feed` lands on
`/friends`), then for every script the move asked the dev server for to load
or fail, then for a new `<main>` (or a different `data-screen`) that isn't the
fallback. A route that renders the screen already up keeps its `<main>`
(`/check-ins/morning` to `/check-ins/evening`); with nothing left to load,
that is taken as landed after 1.2 s. `--verbose` says how it went and where
it landed (`--goto /check-in/evening: through the router, / (home) ->
/check-in/evening (checkin)`).

```
node scripts/preview/shoot.mjs / --variant evening:2 --now 2026-10-18T20:40 --clock 2026-10-19T07:30 --click "Let it go" --goto /check-in/evening --tag letgo
node scripts/preview/shoot.mjs --offline /trackers --goto checkin:evening --tag checkin   # opening it offline queues its occurrence: "1 change to sync"
```

## `--appview <hold|error|empty|quiet>` and `--fail-writes <5xx|4xx>[:<collection>]` (P6.18)

The loading, error and syncing states, which a well-behaved fake never
reaches:

- `--appview hold` (implies `--social`): no AppView read is answered before
  the shot (they are let go after it, and the quiet wait doesn't count them),
  so the skeletons and `aria-busy` regions show.
- `--appview error`: every AppView read answers 500 in PostgREST's shape, so a
  screen's failed-read path shows (Notifications: "Couldn't load your
  notifications", Try again; a screen that keeps what it shows keeps it).
- `--appview empty`: every read answers `[]` (counts 0), a freshly deployed
  AppView with nothing indexed ("Nothing here yet").
- `--appview quiet`: as ever, but whoever the account follows has logged
  nothing in the last five days, so Friends opens on All and says why (D-65);
  `--click Following` shows their older check-ins.
- `--fail-writes 5xx`: every PDS write through the fake BFF (`createRecord`,
  `putRecord`, `deleteRecord`, `applyWrites`, the space writes) answers 503
  `{ success: false, … }`, which the outbox treats as transient: the change
  stays queued and the sync words say "1 change to sync".
- `--fail-writes 4xx`: 400 instead, which is permanent: the outbox drops the
  op, says "A change couldn't be saved and was reverted." and reloads.
- `:<collection>` narrows either to writes to that collection.
  `app.bsky.feed.post` is the composer's post (postService writes it straight
  through the proxy, not the outbox), so `--fail-writes 4xx:app.bsky.feed.post`
  shoots the composer's failed post while every other write lands.

`--verbose` marks each write the flag refused. Reads always go through.

```
node scripts/preview/shoot.mjs --appview hold /friends /notifications
node scripts/preview/shoot.mjs --appview error /notifications /friends --size both
node scripts/preview/shoot.mjs --appview empty /friends
node scripts/preview/shoot.mjs --appview quiet /friends --size both --theme both   # All stands in for a quiet Following (D-65)
node scripts/preview/shoot.mjs --social --fail-writes 5xx /friends --click Like --wait 1500   # "1 change to sync"
node scripts/preview/shoot.mjs --social --fail-writes 4xx:app.ethogram.like /friends --click Like --wait 1500
```

## `--pds <error|hold>[:<who>]` (someone's server not answering)

The people's PDS (`socialNet.mjs`, the one host every repo a page reads
directly lives on) goes wrong, so the failed and loading states of a page
that reads someone else's records off their server can be shot: a tracker,
a check-in, a challenge, the Friends cards' check-in heads (a profile falls
back to its Bluesky profile). It needs the people's repos served, so `--social` or `--logged-out`
(and `--all`'s signed-out rows); the account's own reads, off its own host
or through the fake BFF, are untouched, and so are the PLC directory, the public Bluesky API and
the fake AppView.

- `--pds error`: every read answers 502, as a server that isn't answering
  behind its proxy. The app reads that as failed, not gone
  (`utils/trackerPage.js#remoteReadFailure`): "This tracker didn't load",
  "This check-in didn't load", "This challenge can't be reached", each with
  Try again (which fails again: the server stays down for the run).
- `--pds hold`: no read is answered before the shot (they are let go after
  it, uncounted by the quiet wait, as `--appview hold`'s), so the loading
  shapes show; on a public page signed out a region still `aria-busy` is
  then not a failure.
- `:<who>` narrows either to one repo: a key (`mira`), a name, a handle or a
  DID, `alex` for the account's own public repo. Without it the whole host is
  down, an unknown repo too.
- `:<method>` narrows it to one read, `listRecords`, `getRecord` or
  `describeRepo` (the `com.atproto.repo.` prefix optional), and
  `:<who>/<method>` to both. A tracker's page reads its record with
  getRecord and its entries with listRecords (`hooks/useRemoteEntries.js`,
  for the metric tiles, P8.2), so `hold:alex/listRecords` shoots the record
  with its tiles still loading and `error:listRecords` with them failed
  ("These figures didn't load", Try again), where a bare `hold` or `error`
  holds or fails the record itself.

The file name gains `-pds-<mode>[-<who>]` after `-appview-<mode>` (with a
method, `-pds-hold-alex-listrecords`, `-pds-error-listrecords`);
`--verbose` prints each read it failed or held, and every page a
`listRecords` on the people's PDS answered (the repo, the collection, the
cursor it was asked after, how many records and whether more follow).

```
node scripts/preview/shoot.mjs --logged-out detail:Mira/Run activity:Mira "challenge:100 km in November" --pds error --size both
node scripts/preview/shoot.mjs --logged-out detail:Mira/Run activity:Mira --pds hold                      # the loading shapes
node scripts/preview/shoot.mjs --social detail:Mira/Run /friends --pds error:mira                        # her server only; Ben's and yours load
node scripts/preview/shoot.mjs --logged-out detail:Run --variant metrics --pds hold:alex/listRecords     # the record, its metric tiles loading
node scripts/preview/shoot.mjs --logged-out detail:Run --variant metrics --pds error:listRecords         # the record, "These figures didn't load"
node scripts/preview/shoot.mjs --social detail:Mira/Run --variant metrics --pds error:mira/listRecords   # the same on Mira's, signed in
```

## Accessibility: `--axe [notes]`, `--aria`, `--focus-walk [n] [notes]` (P7.3)

What `scripts/design/check-controls.mjs` proves of the gallery (keyboard,
focus rings, 44px targets) and `check-tokens.mjs` of the tokens (contrast in
both themes), checked on real screens: the screen as the harness draws it,
with the fixture's data, at its size and in its theme. Each flag writes a file
beside the PNG, under the same name (`<out>/<name>-<size>-<theme>.<ext>`), and
the PNG itself is the same with or without them (axe is evaluated rather than
added as a `<script>` and puts back any scroll it moved; `--aria` and the walk
run after the shot). Shoot into a fresh `--out`: the report gathers every file
it finds there, an older run's too.

```
node scripts/preview/shoot.mjs / detail:Run /friends --size both --theme both --axe --aria --focus-walk 80 --out /tmp/a11y
node scripts/preview/shoot.mjs --logged-out person:Mira --size both --theme both --axe --aria --focus-walk 80 --out /tmp/a11y
node scripts/preview/shoot.mjs / --click "Log or start something" --tag plus --theme both --aria --focus-walk 40   # a sheet: its trap, the inert page behind
node scripts/preview/shoot.mjs --all --axe notes --focus-walk 80 notes --out /tmp/a11y-all   # the whole pass, findings as notes (exit 0)
node scripts/preview/a11y-report.mjs /tmp/a11y                                                # -> /tmp/a11y/a11y-report.md
```

**axe-core is optional**, like playwright, and not in `package.json`. `--axe`
looks for `axe.min.js` at `$AXE_CORE` (the file, or a folder holding it or the
package), in the repo's `node_modules/axe-core`, then in the global
`node_modules`, and stops the run before anything starts, with the install
line, when there is none. Install it for a checkout without touching
`package.json` or `package-lock.json`:

```
npm i --no-save --no-package-lock axe-core        # check git status after: both files unchanged
# or, if npm insists on writing them: install anywhere and point at it
npm i --prefix /tmp/a11y-tool axe-core && AXE_CORE=/tmp/a11y-tool/node_modules/axe-core/axe.min.js node scripts/preview/shoot.mjs --axe /
```

### `--axe [notes]` → `<shot>.axe.json`

After the target is ready and its steps ran, just before the PNG, axe-core
runs on the whole document (`a11y.mjs#runAxe`): `runOnly` the tags
`wcag2a wcag2aa wcag21a wcag21aa wcag22a wcag22aa` and `best-practice`, the
harness's own overlays (`[data-preview-overlay]`, the safe-area tint) left
out. Colour contrast is axe's `color-contrast`, from the computed colours, so
it runs in whatever theme the shot is in: shoot `--theme both`. A rule tagged
WCAG A or AA that fails is a **problem** (the run exits 1; one line per shot
naming the rules, their impact and node counts) unless `--axe notes`;
best-practice findings and axe's `incomplete` (it couldn't decide: a
background it can't see through, a table it can't read) are notes. A shot on
which `color-contrast` didn't run at all is a problem: its colours were never
checked. The file:

| Key | What it holds |
|---|---|
| `tool`, `shot`, `name`, `png`, `path`, `at`, `screen`, `app`, `size`, `theme`, `scenario`, `url`, `mode` | the axe-core version; which shot (`name` is the target, `at` the address it ended at, `screen` its `data-screen`); `mode` is `problems` or `notes` |
| `violations` | the WCAG A/AA rules that fail, most severe first: `id`, `impact`, `help`, `helpUrl`, `wcag` (the success criteria, `1.4.3`), `tags`, `nodeCount`, and `nodes` (the first 50): each node's `target` (axe's selectors), `html` (the failing node's markup, 400 characters at most), `summary` (axe's failure summary: the contrast ratio and colours, what is missing) and `impact` |
| `bestPractice`, `incomplete` | the same shape: best-practice rules that fail, and what needs a person to review |
| `runOnly`, `missing`, `passes`, `inapplicable` | the tags asked for, a required rule that didn't run, and the rule ids that passed or had nothing to check |

### `--aria` → `<shot>.aria.txt`

What a screen reader is given, for spot checks: the landmarks, headings and
their levels, every control's role and accessible name, states (`[checked]`,
`[expanded]`, `[level=2]`), lists and their items, link targets. It is
Playwright's `locator('body').ariaSnapshot()` (YAML), with one difference: an
open sheet makes the rest of `<body>` `inert`, which the browser's
accessibility tree leaves out but `ariaSnapshot` would still list, so inert
subtrees are hidden for the read (and unhidden after) and a comment line on
top says which (`# left out, as the accessibility tree leaves it out: 1 inert
subtree(s) (div#root)`). Read it against spec §8: one `h1`, a `main`, labelled
`nav`s, lists as lists, names that say what a control does and read in a
sensible order.

### `--focus-walk [n] [notes]` → `<shot>.focus.json`

After the PNG (so the shot is the page untouched), the walk
(`a11y.mjs#focusWalk`) puts a throwaway start point before everything else in
`<body>`, so it starts at the top of the page whatever the steps focused (with
a sheet open, at the sheet: the page behind is inert), moves the pointer off
the page (no hover state to move as it scrolls), and presses Tab through up
to `n` stops (default 60). At each stop it records:

| Key | What it holds |
|---|---|
| `i`, `role`, `name` | the stop (0-based; the report and the run's lines count from 1), and its role and accessible name as the browser's accessibility tree has them (CDP `Accessibility.getPartialAXTree`); a focusable element left out of the tree is a note |
| `tag`, `type`, `selector`, `html` | the element, a three-level selector and its markup |
| `box`, `scroll`, `viewport` | its box after the browser scrolled to it (viewport coordinates; for the 1px hidden input a label rings, the label's), the page's scroll, and `in`, `partly` or `out` of the viewport: `out` is a problem |
| `focusVisible`, `ring` | whether it matches `:focus-visible`; `ring.drawn`: `yes`, `weak` (a note) or `no` (a problem), `ring.on` and `ring.how` (what drew it: `outline 3px solid rgb(23, 22, 29) offset 2px`, `ancestor 1 outline …`, `::after border …`, `box-shadow … inset`) |
| `clipped` | an overflow ancestor cuts the ring (a note, as `check-controls` asks of the gallery) |
| `covered` | `{ by, position }` when a fixed or sticky element that doesn't hold it is drawn at its centre (`document.elementFromPoint`): a problem; four points a quarter in from its edges are probed too, and any under one is a note (partly covered) |
| `problems`, `notes` | the stop's own |

The ring is found the way a person sees one: before the first Tab the walk
reads every element's outline, box-shadow, border, background, colour,
underline and opacity, and its `::before` and `::after`; at each stop it
reads them again on the element, what it holds, its ancestors five up and
their children (the `:has(:focus-visible)` pattern: a chip's label rings its
hidden radio, a select's face rings for its native control). While it reads,
a style of its own turns CSS transitions and animations off (a field a step
left focused would still be fading its ring out as the first reading is
taken, and so seem to have none of its own); it goes when the walk ends, and
the PNG, taken before, never has it. An outline, shadow or border that
changed on something visible is a ring; a change of background, colour or
underline alone is `weak` (spec §3.5 asks for the ring); nothing is `no`. An
element drawn after the walk began has no baseline: what it draws now is
taken (`ring.noBaseline`). The walk ends at the limit (`n` stops: a date or
time field takes a Tab per part, and those presses are one stop), when focus
comes back to the first stop (a sheet's trap) or to any stop again, or when
it leaves the document. A stop that keeps focus for 8 Tabs in a row is a
keyboard trap (WCAG 2.1.2): a problem, and the end of the walk. Problems are
one line per shot, by kind, naming the stops (`covered by a fixed element:
12 button "Vibrate on a tap Off", 19 button "Replay first run"`);
`--focus-walk <n> notes` makes them notes.

### `a11y-report.mjs <dir>` → `<dir>/a11y-report.md`

```
node scripts/preview/a11y-report.mjs /tmp/a11y                  # writes /tmp/a11y/a11y-report.md
node scripts/preview/a11y-report.mjs /tmp/a11y --out - | less   # to stdout
```

Every `*.axe.json` and `*.focus.json` under `<dir>` (any depth) in one
markdown file: a summary (rules, nodes and shots for the WCAG violations,
best practice and needs-review; the walk's stops and problems by kind); the
WCAG violations by rule, most severe first (impact, nodes, shots and screens,
the commonest targets and in how many shots, a sample target with its html
and axe's summary, every shot with its node count); best practice the same,
shorter; needs-review as a table; the walk's problems by kind (shot, stop,
role, name, selector or what covers it) and its notes; then every screen (the
target shot) with a row per shot. The same files give the same report. It
exits 0 once written (the findings are the report's to say) and 1 when there
is nothing to gather. `scripts/check-preview-social.mjs` checks it on
synthetic files, and the walk and axe on bare pages.

## `--motion` (frames of a transition)

Every other run shoots with `prefers-reduced-motion: reduce`, so nothing is
caught mid-move. `--motion` turns that off and, for each `--click`, `--press`
or `--goto`, shoots frames that many milliseconds after the step starts
(`<name>-step<n>-<ms>ms-…`), then the usual shot once everything settles.
`--motion-rate 0.25` divides every `--dur-*` token by 4 (the app's motion all
goes through them, view transitions included, which Chromium's DevTools
playback rate doesn't reach), so a 380ms push lasts about 1.5s and the frames
land inside it. A click resolves its control first, so frames start a little
before the press; leave room. `--preload` first, so the screens' code is in
and the page transitions run (a screen whose code isn't loaded changes at
once, `app/viewTransitions.js`).

```sh
node scripts/preview/shoot.mjs /trackers --preload --motion 150,450,900 --motion-rate 0.25 --goto detail:Run --click Back   # a push, then Back
node scripts/preview/shoot.mjs /trackers --preload --motion 400,800,1300 --motion-rate 0.25 --click "Log or start something" --click "New tracker" --click "sel:label:has-text('A count')" --click Next   # into a flow, a step
node scripts/preview/shoot.mjs / --variant first-run --preload --motion 250,600 --motion-rate 0.25 --click Water --click Next   # a step kept in state
```

## The fixture

Alex Rivera's week from the Concept D artboards (`docs/design/artboards/`, and
the table in `docs/design/data-map.md` §10.4). Their "now" is **Sunday 18
October, 20:20**, ten minutes before the evening check-in asks
(`fixture.mjs#ARTBOARD_NOW`, the harness default); every figure is a
whole-day offset back from the `now` you pass, with the artboard week reading
Mon(−6) … Sun(0). The account is `@alexrivera.bsky.social`, "Alex Rivera".

| Tracker | Substrate · input | Colour | Goal | This week (Mon … today) |
|---|---|---|---|---|
| Water | number · counter, glasses | `slate` | reach 8 a day (`latest`) | 8, 7, 8, 6, 8, 8, then 5 so far today, logged outside the check-in: "5 of 8" |
| Stretch | number · yes/no | `moss` | daily streak | a recorded miss (0) Monday, done Tue … Sat: "5-day streak" |
| Mood | number · rating 1-5, Awful … Great | `plum` | none | 3, 4, 2, 3, 4, 4, not rated today; Saturday's note "Long day, good dinner with Sam."; **unlisted** (off your profile) |
| Run | number · amount, km, scale 1, picks 5 km and 10 km | `brick` | reach 20 km a week (`sum`, `period: week`, `scope: current`) | 8.0 Thu ("Hill repeats. Legs gone."), 6.1 Sat: "14.1 of 20 km"; October is D6's calendar, 47.6 km over 7 runs |
| Strength | dataset · form: exercise / sets / reps / weight, + a `volume` rollup | `kraft` | weekly streak, 3 days with rows | Mon, and Thu's Squat 5×5 80 kg, Bench 5×5 55 kg: "2 of 3" |
| Garden log | list · note | `mustard` | none | Tue, and Thu's "Garlic in, bed three. Mulched with the last of the straw." |
| Meditate | number · yes/no | `moss` | daily streak | every morning, today at 07:12: "13-day streak" |
| Weight | number · amount, kg, scale 1 | none (grey) | none | 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.4 (today 07:05); 72.0 on the 1st |
| Reading | time · clock, Fiction / Non-fiction | `mustard` | none | 40m, none, 55m, 30m, none, 1h 20m, 1h 06m: "4h 31m", 58% fiction |
| Kitchen reno | project | `kraft` | (project) | 9 milestones, 5 done, next Splashback |

Each tracker carries its check-in question in `prompt` ("How far did you
run?", "How was today, overall?", "Did you train today?" from the artboards;
the rest invented). None sets its own `engagement`, so every one is open to
everyone (a viewer applies a tracker's own field, and one without it is
open); the account default, `defaultEngagement: 'following'`, is only what a
new tracker is stamped with.

**Check-ins.** The `app.ethogram.checkins` singleton holds three:
`morning` (Meditate, Weight) and `evening` (Water, Stretch, Mood, Run,
Strength, Garden log, in that order), both `times` once a day, and
`mood-sample` (Mood, `random` three a day), **paused**, so it never asks for
Mood by day (D4's "Not rated yet"); Mood stays in the evening too. The
occurrence records (`app.ethogram.checkin`, rkey
`<id>-<YYYY-MM-DD>-<n>`) are generated from the entries: a tracker with an
entry that day is `answered`, one without is `skipped` (a real "No run
today"), and list and dataset answers list their entry URIs in `entries`.

- **Evening**: every evening from off 1 back to off 57 except three days away
  (off 24 to 26), so the streak is **23 days** (D1), and **24** once tonight is
  done (D3); the run before the trip is the **longest, 31**. Tonight has no
  occurrence yet: **6 to go**, about 2 minutes, asking at 20:30.
- **Morning**: set up during the trip, so off 23 … 0, finished at 07:12 today
  (D1, D4 "Done 07:12 · 2"); off 13 answered Weight and skipped Meditate. That is
  a **24-day streak** on Monday morning (D1b).

**This device** (`storage`, the keys `src/state/checkinDevice.js` reads, all
seeded by the harness): `tracker-checkin-device-<did>` is
`{ morning: { times: ['07:00'], remind: true }, evening: { times: ['20:30'], remind: true }, 'mood-sample': { window: { from: '10:00', to: '20:00' } } }`
(every `remind` false with `--variant reminders-off`);
`tracker-checkin-later-<did>` is only written when Later holds something. The
clock times never go on a PDS record (decision D-1), which is why they are
seeded here and not in `records`. The device-wide shortcuts setting
(`tracker-keyboard-shortcuts`) is left absent, which means on.

**The rest.** Folders **Body** (Run, Strength, Stretch, Water, Meditate,
Weight, Mood) and **Home** (Garden log, Kitchen reno, Reading). Two October
challenges Alex created and joined: **Autumn kilometres** (most km, with Run;
ends in 13 days) and **Read every day** (with Reading). Follow records for
Mira Okafor, Jonas Berg and Sam Lee, and two blocks (D16 "Blocked accounts
2"); `FRIENDS` exports everyone the artboards name, with fake DIDs. The
`preferences` singleton has `theme` (whatever `--theme` asked for),
`defaultVisibility: 'unlisted'`, `defaultEngagement: 'following'` and
`showStreak: false` (D16), plus `autoShareEnabled: false` and
`haptics: false`; no `units` unless `--units metric|imperial` puts one there,
so the app reads in the device's system (the harness browser is en-GB:
metric); `progress.claimedLevel` is 99 so no level-up toast lands on
a shot; `profile` names Alex. No running clock. The whole account derives
**2870 XP**: Level 8, Committed, 280 XP to 9 (D16 draws 9, from before D-46). Adding or removing a
record moves that, so check `deriveLeveling(snapshot).xp` after a change
(`READING_DAYS_BEFORE` is the knob).

### Variants

`--variant <name>` (`buildFixture(did, now, { variant })`) builds the other
states the artboards draw; comma-separate to combine.

| Variant | What changes | For |
|---|---|---|
| `artboard` | the default, as above | D1, DD1, D4, D5, DD3, D6, D16 |
| `evening:<k>` | tonight's evening started 20:31 with the first k (0 to 6) answered, not finished: Water to 8, Stretch done, Mood Good, Run 5.9 km, Strength as Thursday, a garden note | DD2 (k = 2), D2b (3), D2c (4) |
| `evening:done` | five answered, finished 21:14, Garden log in Later (`storage` gains the Later key): streak 24, Run 20.0 of 20, October 53.5 km | D3; with `--clock 2026-10-19T07:30`, D1b |
| `no-checkins` | no check-ins record, no occurrences, no device keys | Home without check-ins (P3.2) |
| `random-due` | the Mood check-in is not paused | P3.2 |
| `count` | plus "Weigh in", twice a week, done once this week | P3.2 |
| `first-run` | only `preferences` (no `onboardedAt`, no `defaultVisibility`: new trackers start Public, health ones on nothing, D-35) and `progress`; the gate settles on `onboarding` | D0a, D0b |
| `legacy-extra` | plus the Cribbage scorecard and a running clock on Reading (Fiction, 42 minutes) | P6.4, P6.6 |
| `depth` | plus **Game night** (points, against Sam, a match in play) and **Darts** (cricket, against Jonas, a match in play), and three linked steps on Kitchen reno (to Run, to Meditate, and one whose tracker is gone). Combine with `legacy-extra` for the running clock | P6.5, P6.6 |
| `double-stop` | plus a double stop on today's Reading (one clock from 19:05, stopped on two devices at 19:40 and 19:52): the card on its page and the "stopped on two devices" toast | P6.4 |
| `journal` | Garden log's Tuesday entry gets a title ("Bean rows") and two photos, the 9th one photo (blob refs with alt text; the harness serves no bytes, so the journal shows the words in their place), the newest Strength row one photo (so History's delete asks first), plus **Sky**, a pick-a-word list (Clear, Cloudy, Rain, Fog, Frost) with a week of picks. Reach Sky with `--variant journal detail:Sky` | P6.7 |
| `dashboards` | two custom boards: **Weekly review** (Run weekly bars with the goal, Mood line, Water calendar, Reading time figure, Strength volume bars) and **Garden** (a Garden log calendar). Open one with `--variant dashboards "board:Weekly review"` (or `/trackers/board?board=<rkey>`) | P6.8 |
| `connected` | records from other apps in the repo (Bluesky posts, some with a link card, likes and follows; teal.fm plays in `fm.teal.feed.play`, the collection it writes now, shaped as real ones: their artists a list (`artists.artistName`), dated by `playedTime`, no `createdAt`; the Bluesky profile, which the picker hides; and `xyz.statusphere.status`, an app it can't name), plus **Posts**, a number tracker counting the posts since it was connected 12 days ago, with the entries the sync writes, and **Links shared**, a count with nothing logged yet (its settings can connect it). Reach them with `--variant connected detail:Posts` and `detail:"Links shared"` | P6.9 |
| `other-apps` | other apps' records in the repo with no tracker counting them (D-45), as those apps write them: a month of teal.fm plays in `fm.teal.feed.play` (the current format: `artists[]`, `playedTime`, no `createdAt`), six Bookhive books (four finished this year), eight Popfeed logs (films and TV episodes), six Semble cards (links and a note), and one standard.site document from long ago, which suggests nothing. Listed newest first, as a host lists them | first run's From your other apps (`--variant first-run,other-apps /`), New tracker's rows (`--variant other-apps "/trackers/new/details?kind=auto"`), and a suggested tracker's first 30 days (`--writes`) |
| `followers` | plus **New followers** (D-69), a tracker that counts the records naming Alex: Bluesky follows from the run's fake index (`links.mjs`), connected 40 days ago with the 30 days before brought in, a goal of 100 by New Year's Eve counted from the start: 67 and on pace. Its entries are what the count writes, so the sync after load changes nothing. `detail:New followers`, `"settings:New followers"`, `--links error` | P43.2 |
| `publications` | plus **Articles published** (D-79), a tracker that counts standard.site's articles in one of Alex's publications, Field notes, since it was connected 40 days ago, with the entries the count writes. The repo has 18 articles in Field notes, Slow kitchen, The allotment (Jonas's: its name is in his repo, so it needs `--social`, and is "Unnamed publication" without) and zine.example.org (a web address with no record, written two ways), and a third publication of Alex's, Long runs, with none. `"detail:Articles published"`, `"settings:Articles published/connection"`, `--pds hold` and `--pds error` | P53.1 |
| `no-trackers` | onboarded (`onboardedAt` set, so first run doesn't open) with nothing to track: no trackers, entries, folders, boards, challenges, joins, occurrences or clock. Deleting a tracker takes it out of every check-in, so the check-ins record stays with Morning, Evening and Mood each naming none (the check-in route reads "Nothing to ask in this check-in", Check-ins "No trackers"), and this device keeps its times. Follows, blocks, the profile and the singletons stay; with `connected`, so do the other apps' records | P6.18: Home's "Nothing to track yet", the log sheet's empty picker, Trackers' "No trackers yet" list and board |
| `all-archived` | every tracker archived (`archivedAt`, and `updatedAt` with it) a minute apart from 10 minutes before `now`, after their last entry at the default `--now` (the base fixture dates today's entries at set times whatever `--now` says, so at a morning `--now` some trackers are archived before entries later that day); the check-ins still name them, so none has anything to ask | P6.18: Home's "Every tracker is archived", the log sheet's empty picker, Trackers' archived section |
| `only:<names>` | the account keeps only the trackers named, joined by `+` (`only:Books`, `only:Posts+Kitchen reno`), with their entries. Everything else that hangs off a tracker goes, as under `no-trackers` (folders, boards, challenges, joins, occurrences, the clock), and each check-in keeps only the ones left, so one that asked only the others is there and asks nothing. The name is the tracker's, as another variant may add it (`library,only:Books`, `connected,only:Posts`); one the account doesn't have is refused, with the names it has | Home with trackers and none to log day by day (spec §10.57): Your trackers over "Nothing to log each day yet" |
| `reminders-off` | this device's check-in settings say `remind: false` for every check-in (the app reads it as it reads the key absent); the records are the default ones | P6.18: no "This device will remind you" (the setup's privacy line is the same either way) |
| `metrics` | metrics on three trackers (P8.2, D-26), each a `#metric` in the record after its `goal`: **Run** "This month" (the amount, total, this month: 47.6 km) and "Longest day" (the amount, most, all time, at least 10 km: `targetValue` 100 at Run's scale 1; 10.0 km, met); **Strength** "This week’s volume" (its volume total, this week: 6,625 kg) and "Heaviest" (the weight column, most, all time: 107.5 kg); **Reading** "Fiction this week" (time in the Fiction category, this week: 2h 37m). Plus **Ride**, a dataset (`slate`, 🚴, in no check-in, folder, board or challenge) written in base units: a Distance column measuring distance (metres at scale 3) and a Moving time duration column in whole minutes, 2 to 4 rides a week on different days over the five weeks to today (16 rows, 12 to 48 km at 18 to 27 km/h, none after `now`), with four metrics: "This week’s distance" (at least 60 km, `targetValue` 60000000: 57.50 km, the bar nearly full), "Longest ride" (44.30 km), "Speed" (a ratio, distance over moving time, all time, at least 25 km/h: 6944444, m/s × 10^6; 22.5 km/h) and "Pace" (moving time over distance, this month, at most 2:30 /km: 150000, s/m × 10^6; 2:35 /km, an at-most draws no bar). Four makes Ride's list row fold "and 1 more". Reach it with `--variant metrics detail:Ride` and `settings:Ride/metrics` (named `tracker-ride-metrics`, `tracker-ride-edit-metrics-metrics`). With `measured` too the metric targets convert as the goal does (Longest day 100 → 10000000; a column's target by that column's factor, a total's by the unit's size alone, a count never; Ride is already in base) and with `--units imperial` read in miles, mph and /mi; with `legacy-extra` the running clock on Reading counts toward Fiction this week. With `--social` Mira's Run carries two (see `--social`), with `--spaces` Alex's and Rowan's Crew km one each (see `--spaces`). XP 2890 (Ride adds 20) | P8.2 |
| `bluesky` | the account counts its Bluesky follows and blocks here (`preferences.bskyGraph`, D-36). Needs `--social` to have any: Priya and Ben, whom it follows on Bluesky, are in Following; it blocks Tomas on Bluesky; and one of each isn't here (the follow is of Greta, `person:Greta`). With `first-run` it is not on yet, and the profile step offers it. `--appview empty` is a server that can't count them, which is offered nowhere | P13.2 |
| `no-follows` | the account follows nobody here (no `app.ethogram.follow`), and with `--social` nobody on Bluesky but Greta, who isn't here. Friends opens on All and says why (D-65); its Following feed (`--click Following`) has nobody in it. Both say "The account you follow on Bluesky isn’t here yet." and offers Follow them as they join; with `bluesky` too the setting is already on | P29.1: Friends with nobody followed (D-56) |
| `areas` | Body, an area (P8.4, D-27), also holds **Resting pulse**, the personal space's tracker, after Weight. The public folder can't name it (the leak rule), so Body's whole order is its **private part**, an `app.ethogram.folderPart` with Body's rkey in the personal space (`fixture.mjs#areaParts`; see `--spaces`). No public record changes. With `--spaces` the part is served and the snapshot holds it (`folderParts`, the owner's cold paint); with `--spaces off` only the snapshot holds it (read on an earlier session) and no space is served, so the area page shows Body's public members and says its private trackers aren't available here; with neither the variant changes nothing. A no-op where there is no Body (`first-run`, `no-trackers`). Reach it with `--spaces --variant areas area:Body` (`folder-body-areas-with-spaces`). Combines with the rest (`areas,private-fields`) | P8.4 |
| `private-fields` | brings `metrics` (P8.3, D-26), and needs `--spaces` (or `--spaces off`). **Ride** gains **Heart rate** (number, bpm, `visibility: 'private'`: its values never in a public entry, each row's private part a `…entryPart` in the personal space with the entry's rkey; see `--spaces`) and **Calories** (number, kcal, `'unlisted'`: in the entries, off the broadcast surfaces), and two metrics after its four: "Average heart rate" (Heart rate, the mean, this week: reads a private column) and "Calories this week" (Calories, total, this week: reads an off-your-profile one). Nothing is logged on Ride today, and it joins the **evening** check-in last (seven to ask; `evening:6` leaves its workout card to do, `evening:done` answers it at 21:14: 18.40 km, 47 min, Heart rate 136 in its part, Calories 410). **Strength** gains **RPE** (number, `'unlisted'`) with a value on every row (Squat 8, Bench 7, Row 7, Deadlift 9, Press 8, Chin-up 8). **Easy rides** (`challenge:"Easy rides"`), a public challenge of Alex's that Ride joined, reads Heart rate (`goal`: reach, `basis` field `hr`, the mean at most 140; its template Ride's columns without their visibility), so Ride has stopped counting there. The snapshot holds the parts (`entryParts`) and Ride's rows joined with them in the store's shape; `--spaces off` holds none. With `--social` Mira has **Swim** (see `--social`) | P8.3 |
| `measured` | Run and Weight measure (`dimension` distance, metres at scale 3; mass, grams at scale 1), Strength's weight column and its volume rollup measure mass, and Autumn kilometres' template distance (no `unitOverride` anywhere), with every figure converted to base units: entries (Saturday's 6.1 km is 6100000, today's 71.4 kg 714000, Thursday's 80 kg squat 800000), picks (5000000, 10000000), the goal (20000000). Names, descriptions, notes and pick labels ("5 km") stay as written. After every other variant's builder, so `evening:*`, `depth` and the rest convert too. With `--social` the people's runs, Cycling, Night walks, the crowd's copies and the km challenges too; with `--spaces` Crew km. XP stays 4160 | P8.1, with `--units` |
| `workouts` | three workouts (P8.5, D-28), each a public dataset with `entryMode: 'workout'` and a `sport`, its columns and metrics the sport's defaults straight from `src/utils/workout.js` (`workoutColumns`, `defaultMetrics`: distance in metres at scale 3, moving time in whole seconds, elevation gain in metres at scale 3, heart rate and cadence whole numbers), with no `unitOverride` and no `prompt` (so the sport's question asks), in no folder, board or challenge. Each row is a form row (`fields[]`, no `value`, no `startedAt` or `endedAt`: a manual log) keyed and dated when the workout ended. **Running** (`run`, `brick`, 🏃: Distance, Moving time, Elevation gain, Average heart rate): twelve runs over the last month, 5 to 21.1 km at 4:45 to 6:10 /km, 20 to 250 m up, 141 to 168 bpm, two on Thursday, none today: this week "27.5 km" and "4 runs", Pace this month 5:30 /km, Longest run 21.1 km, a row "10.2 km · 52:10 · 5:07 /km". **Cycling** (`ride`, `mustard`, 🚴, Cadence in rpm too): eight rides of 20 to 80 km at 22 to 30 km/h: 83.6 km and 2 rides this week, Speed this month 26.3 km/h, Longest ride 80.2 km. **Pool swims** (`swim`, `slate`, 🏊: Distance and Moving time): six swims of 1,000 to 2,500 m at 1:45 to 2:10 /100 m: 2,200 m and 1 swim this week, Pace this month 1:54 /100 m, Longest swim 2,500 m. Running joins the **evening** check-in last (after Ride with `private-fields`; seven to ask, "Did you run today?" with "No run today"): `evening:6` leaves its card to do, `evening:done` answers it with today's only run at 21:14 (5 km in 26:15). Reach them with `detail:Running`, `detail:Cycling`, `"detail:Pool swims"`, `log:Running`, `history:Running` and `settings:Running/<section>` (named `tracker-running-workouts`, `tracker-pool-swims-workouts`…; `detail:Run` is still Run). With `--units imperial` Running reads mi and /mi (17.09 mi, 8:52 /mi), Pool swims yd and /100 yd (2,406 yd, 1:44 /100 yd) and Cycling mph (16.4 mph). New area's Running template finds Running ("You have Running: it joins the area.") and its Cycling template Cycling. XP 2900 (the three add 30: the first five trackers and most days' first four are taken already) | P8.5, P8.7 |
| `routes` | brings `workouts` (P8.6, D-28). **Running**'s routes are Public (`routes: { visibility: 'public' }`) and **Cycling**'s in A private space (`'private'`); Pool swims keeps none (`updatedAt` unchanged on both). Their newest rows before today become **imports** (`fixture.mjs#RUN_ROUTES`: Running's five, Saturday's, Thursday's two, Tuesday's and the Saturday before; `RIDE_ROUTES`: Cycling's three, Friday's, Monday's and the Friday before), each from a synthetic GPX track (`routeLoop`, a closed loop from a made-up door in the North Atlantic, the row's distance within 0.1 %) read back by the app's own readers (`routeParse.js`, `route.js`): rkey `importRkey(sourceIdOf(parseGpx(…)), startedAt)`, a TID from the start and the source's hash, and the store's own keys in its order, `{ $type, tracker, trackerKind, date, startedAt, endedAt, fields, route (Running only), visibility, auto: true, createdAt }`, `createdAt` the start, imported minutes after each ended (no `backfill`). The same columns and figures, so this week still reads "27.5 km", "4 runs" and 83.6 km. A Running import's entry carries its route trimmed (`storedRoute(…, 'public')`: `{ polyline, trimmed: 500 }`, no point within 500 m of the start or the end, along the path or as the crow flies); a Cycling import's entry carries none: its route is its private part in the personal space with `--spaces` (see `--spaces`), and with `--spaces off` or neither flag there is no route anywhere. History reads the imports "Imported"; every other row, `evening:done`'s 21:14 run too, is the workouts variant's own. Yesterday's evening check-in also answers Running with that day's routed run, so `done:evening` draws the route on its summary and its post's card carries the coarse line; it is the one occurrence that names an import. XP 2900, as `workouts`: its imported runs fall on days whose four trackers were logged by hand, so scoring them as half changes nothing. Reach them with `detail:Running`, `history:Running`, `settings:Running/input` (named `tracker-running-routes`…) and `--spaces --variant routes detail:Cycling`; Import from a file with `--upload` (below). With `--social` Mira has a public **Running** of her own with three imported runs (see `--social`) | P8.6 |
| `pace` | goals with a date to reach them by (P9.2 and P9.3, D-30), each with `startDate` and `checkpoints`. **Books** (number · value, `books`, scale 0, `mustard`, public): 24 in all by 70 days from `--now` (27 Dec at the artboards' moment), started 120 days back; checkpoints 8 (60 days ago), 12 "Halfway" (20 days ago) and 18 (30 days ahead); 15 books, one every eight days from 115 days ago, so its head reads "9 books to go, on pace for 27 Dec." with the bar's mark, Pace (To get there; At this rate left out, as its 23 would disagree) and Checkpoints (Reached, Reached, "3 books to go"). **Sketchbook** (list · note, `plum`, off your profile): 40 notes by 40 days from `--now`, started 30 days back; checkpoints 10 (15 days ago) and 20 "Half the book" (10 days ahead); 8 notes, so Pace's meta reads "8 of 40 notes", its line "4 notes behind the pace for 27 Nov." (the line bent through the 6 it had on the missed checkpoint's day) and the first checkpoint "Missed by 6 notes". Both are asked last in the evening check-in (Books' card: "15 of 24 books, on pace"), and Trackers' rows say their pace ("15 of 24 books · on pace"). **Films** (number · value, `films`, `slate`, public): 12 counting from its start (`countFrom: 'start'`) 100 days back, by 10 days ago, a checkpoint 6 (55 days ago); 9 since the start and 4 before it, so its head reads "Since 10 Jul", "9 of 12 films", "3 films to go, past 8 Oct.", and Pace offers Start again ("Started again, it would run from 9 Oct to 7 Jan 2027."). **Autumn kilometres** counts up to a target (1000 at scale 1, 100 km), so the challenge's page says its pace under your figure ("… gets you there.") and Home's card "Behind the pace, 3.7 km a day reaches 100 km.". Books and Films carry `reached` for the checkpoints they passed (D-46), so Achievements counts them. None is in a folder or a board. Reach them with `detail:Books`, `detail:Sketchbook`, `detail:Films`, `settings:Books/goal` (named `tracker-books-pace`…) and `checkin:evening` | P9.2, P9.3 |
| `library` | Books and Films (P10, D-31), their records in Alex's repo as Bookhive and Popfeed write them. A Bookhive shelf (`buzz.bookhive.book`, `hiveId`s `bk_preview0001` on): Reading Piranesi (page 120 of 272) and The Left Hand of Darkness (started 3 days ago), three Want to read, six Finished (five this year, the newest 11 days back, with stars and one review) and Infinite Jest, Didn’t finish. A Popfeed diary: nine films over three months (`social.popfeed.feed.log` with `experiencedOn`), eight with stars and a review record (two in words), three rewatches, the Watched Movies list and an item for each, and a Movie Watchlist of three (Tokyo Story, Stalker, Close-Up). **Books** (kraft) and **Films** (plum), public, count them by the library's own connection with history brought in, and their entries are what the sync writes (so a read changes nothing): "This year", "5 books", "1 this month." and "9 films", "3 this month." at the harness's default `--now`. Reach them with `detail:Books`, `detail:Films`, `settings:Books` (named `tracker-books-library`, `tracker-films-library`…); the sheets with `--click "Add a book"` or `--click "Log a film"` (`sel:input[type=search]`, then `--type`), a row by its title (`sel:[role=dialog] button:has-text("Tokyo Story")` inside the sheet, since the page's own rows share the name). Bookhive's search (`/xrpc/buzz.bookhive.searchBooks`) and Wikidata's SPARQL are answered by fakes in `shoot.mjs` (`FAKE_BOOKS`, `FAKE_FILMS`), covers by `pictures.mjs` at the addresses the catalogue's own have (any other is a problem); `--writes` shows what a save sends. Not with `pace`, whose Books and Films share the names | P10 |
| `coffee` | Coffee (P56, D-82), its records in Alex's repo as Arabica writes them (`social.arabica.alpha.*`): three roasters, two bags open (Chelbesa, House Espresso) and two finished (Red Brick, Sweetshop), a V60, an AeroPress and a Gaggia Classic, two grinders, the recipe One cup V60, and five weeks of brews, most mornings with an espresso some afternoons, the newest today. **Coffee** (kraft, ☕), public, counts them by the library's own connection with history brought in, and its entries are what the sync writes. Reach it with `detail:Coffee` (named `tracker-coffee-coffee`), `settings:Coffee`; the sheets with `--click "Log a brew"`, `--click "Add a bag"` or a row by its title; `--writes` shows what a save sends. Goes with `library` and `pace` | P56 |
| `coffee-new` | Coffee on its first day: nothing in Arabica, and a sign-in that may not write there. `detail:Coffee` is the empty page; `--click "Log a brew"` asks once, `--click "Let Ethogram save to Arabica"` is answered in place as a trip already made, and the sheet under it asks for the first beans and brewer by name | P56 |
| `streaks` | challenges won on days (D-67), beside the two October ones: **Move three days a week** (the most weeks with three days done, 21 September to 1 November, a yes or no counted with Run: 2 of 6 weeks, and 2 of 3 days of the one running) and **Three weeks of stretching** (the longest streak, 14 September to 4 October, so it has ended; counted with Stretch: 4 days). With `--social` Mira, Jonas, Sam and Ana are in the first and Jonas in the second, whose board he won, and Sam's **Ten days a month** (the longest run of 10-day months) is there to join from Groups. With `--spaces` Morning run crew has **Crew out the door** (the longest run of 2-day weeks) and **Crew September** (the most days, ended). The windows are `fixture.mjs#streakWindows(now)`, whole weeks around the moment |
| `sittings` | With `--social`, what Jonas logged outside his check-in (D-59): a yes on Book at 13:43 and the same one again at 14:01 by another app, one card at 13:43; and two goes at Guitar ending at 19:40 and 19:52, one card with a line for each. `/friends`, `person:Jonas/checkins`, `activity:Jonas` | D-59 |
| `colours` | Seven of the artboards' trackers in a colour of Alex's own (D-37), a hex in `color`: Water `#12A594`, Run `#C2267A` and Reading `#3E63DD` (drawn as picked, white words on them), Stretch `#FF66AA` (drawn a little lighter, ink words), Mood `#F7E36B` (pale: it wears a ring), Strength `#15161A` (near black) and Garden log `#EAF4EC` (near white), the two whose tint is held off the page. Kitchen reno has no emoji of its own, so it wears a project's. Nothing else changes: the trackers keep their rkeys, so its shots pair with the default's (`trackers-colours-…`, `tracker-mood-colours-…`). Shoot it in both themes: the roles are derived per theme (`src/utils/customColor.js`) | D-37 |
| `tiles` | The board’s tiles as Alex has picked them (D-58), the tracker’s own `tile` field: Run and Stretch `calendar`, Water, Reading and Garden log `week`, Mood, Strength and Weight `year`, Meditate `figure`, Kitchen reno `progress`; with `pace` its Books `year`, Films `week` and Sketchbook `progress` too. Every picture at least once, on a tracker that doesn’t start with it. Nothing else changes, so its shots pair with the default’s (`trackers-board-tiles-…`) | D-58 |
| `times` | yes or nos to do so many times a week or a month (D-74), all public, their days worked out from the week and the month of `--now`: **Out without my phone** (`slate`, 4 a month, none yet and one last month, so no streak; asked last in the evening check-in), **Call Mum** (`plum`, once a week, done on the week’s Wednesday, six weeks in a row), **Long walk** (`moss`, 3 a week, two done, four whole weeks behind it), **Cook something new** (`brick`, 3 a month, done for the month, three months in a row) and **Read before bed** (`kraft`, 15 a month, nine done: two rows of slots). `/trackers/board`, `/trackers/list`, `"detail:Out without my phone"`, `"settings:Out without my phone/goal"` | D-74 |

`no-trackers` refuses `first-run`, `all-archived`, `evening:*`, `count`,
`legacy-extra`, `depth`, `double-stop`, `journal`, `dashboards`, `metrics`,
`private-fields`, `workouts`, `routes`, `pace`, `library` and `coffee` (which add or answer
trackers); `all-archived` refuses `first-run`, `no-trackers`, `metrics`,
`private-fields`, `workouts`, `routes`, `pace`, `library`, `coffee` and `evening:*`;
`library` refuses `pace`; `only:<names>` refuses `first-run`, `no-trackers`
and `evening:*` (none to keep, or tonight's answers gone). `coffee-new` goes as `coffee` does. Everything else combines
(`no-trackers,no-checkins`, `all-archived,depth`, `reminders-off,evening:2`,
`metrics,measured`, `metrics,legacy-extra`, `metrics,private-fields`, which
is `private-fields`, `private-fields,evening:done`, `areas,private-fields`,
`workouts,evening:done`, `workouts,measured`, which measures nothing more,
the workouts being in base units already, and `workouts,private-fields`,
the evening asking Ride, then Running, `routes,private-fields`, the
personal space holding Ride's parts and then Cycling's, and
`routes,measured`, which measures nothing more; `areas` with `first-run` or
`no-trackers` changes nothing, there being no Body).

"This device will remind you" also needs reminders live on the device (web
push supported, the server set up, notifications allowed:
`hooks/useRemindersLive.js`), so the default shots don't print it. Add
`?push=granted` to the path for it: in dev, `src/services/pushService.js`
answers as a device with all three (`?push=default`, `denied`, `ios` and
`unsupported` stand in for the others), so `"/?push=granted" --now
2026-10-18T17:00` shoots the hero's "This device will remind you, or start
it early". `reminders-off` is for the copy that reads the device flag alone.

```
node scripts/preview/shoot.mjs / --variant evening:2 --size both
node scripts/preview/shoot.mjs / --variant evening:done --now 2026-10-18T21:14 --clock 2026-10-19T07:30
node scripts/preview/shoot.mjs / --variant first-run --theme both
node scripts/preview/shoot.mjs --social --variant first-run,bluesky / --click Running --click Next   # Bluesky's follows and blocks offered
node scripts/preview/shoot.mjs --social --variant bluesky /settings --click "Bluesky follows and blocks" --tag sheet
node scripts/preview/shoot.mjs --social --variant connected /friends --size both --theme both   # D-56: four you follow on Bluesky are here; See all 4, Follow all
node scripts/preview/shoot.mjs --social --variant connected /friends --size phone --click "You follow them on Bluesky" --tag sheet
node scripts/preview/shoot.mjs --social --variant connected /friends --size desktop --click "Follow all" --writes --tag on   # one write: preferences
node scripts/preview/shoot.mjs --social --variant no-follows /friends --size both --theme both   # nobody followed, and nobody you follow on Bluesky here: All, and its line (add --click Following for the empty feed)
node scripts/preview/shoot.mjs --social person:Greta --size both --theme both   # a profile that isn't here yet (add --logged-out for a visitor's)
node scripts/preview/shoot.mjs --variant first-run,other-apps / --size both --theme both   # From your other apps, above the ideas
node scripts/preview/shoot.mjs --variant first-run,other-apps / --click "Songs played" --click Books --click Next --click Next --click Done --writes   # the trackers and their past days
node scripts/preview/shoot.mjs "/trackers/new/details?kind=auto" --click "Bluesky followers"   # a tracker that counts who follows you (D-69)
node scripts/preview/shoot.mjs "/trackers/new/details?kind=auto" --click "See what else names you" --tag others
node scripts/preview/shoot.mjs --variant followers "detail:New followers" --size both --theme both
node scripts/preview/shoot.mjs --social --variant publications "settings:Articles published/connection" --click "Change it" --click "Slow kitchen" --size both --theme both   # which publications count (D-79)
node scripts/preview/shoot.mjs --variant other-apps "/trackers/new/details?kind=auto" --click "Show 2 more" --click "Links saved"   # New tracker's rows, one pressed
node scripts/preview/shoot.mjs --variant no-trackers / /trackers /trackers/board /check-in/evening --size both --theme both
node scripts/preview/shoot.mjs --variant no-trackers / --size desktop --click "Log something" --tag log   # the log sheet's empty picker
node scripts/preview/shoot.mjs --variant no-trackers / --click "Log or start something" --tag plus   # the plus with nothing to log
node scripts/preview/shoot.mjs --variant all-archived / /trackers --size both --theme both
node scripts/preview/shoot.mjs --variant library,only:Books / --size both --theme both               # one tracker, Books: Your trackers, Nothing to log each day yet
node scripts/preview/shoot.mjs --variant "connected,only:Posts+Kitchen reno" / --size both --theme both   # one that counts itself and a project
node scripts/preview/shoot.mjs --variant reminders-off /check-ins/evening --full
node scripts/preview/shoot.mjs --variant metrics detail:Ride detail:Run detail:Strength detail:Reading /trackers --size both --theme both
node scripts/preview/shoot.mjs --variant metrics,measured --units imperial detail:Ride detail:Run /trackers   # miles, mph, /mi
node scripts/preview/shoot.mjs --variant metrics,legacy-extra detail:Reading                                 # the running clock in Fiction this week
node scripts/preview/shoot.mjs --variant metrics settings:Ride/metrics settings:Run/metrics settings:Reading/metrics
node scripts/preview/shoot.mjs --logged-out --variant metrics detail:Run detail:Ride                         # read only, off the PDS
node scripts/preview/shoot.mjs --spaces --variant private-fields detail:Ride settings:Ride/input log:Ride checkin:evening --size both --theme both
node scripts/preview/shoot.mjs --spaces --variant private-fields,evening:6 checkin:evening                   # Ride's workout card
node scripts/preview/shoot.mjs --spaces --variant private-fields,evening:done done:evening --now 2026-10-18T21:14
node scripts/preview/shoot.mjs --spaces --variant private-fields "challenge:Easy rides" detail:Strength settings:Strength/input
node scripts/preview/shoot.mjs --spaces off --variant private-fields detail:Ride log:Ride settings:Ride/input   # spaces off: locked, no parts
node scripts/preview/shoot.mjs --logged-out --spaces --variant private-fields detail:Ride                      # a visitor: no heart rate
node scripts/preview/shoot.mjs --variant workouts detail:Running detail:Cycling "detail:Pool swims" / /trackers --size both --theme both
node scripts/preview/shoot.mjs --variant workouts --units imperial detail:Running "detail:Pool swims" detail:Cycling   # mi and /mi, yd and /100 yd, mph
node scripts/preview/shoot.mjs --variant workouts log:Running history:Running settings:Running/input settings:Running/metrics
node scripts/preview/shoot.mjs --variant workouts,evening:6 checkin:evening                                  # Running's card: "Did you run today?"
node scripts/preview/shoot.mjs --variant workouts,evening:done done:evening --now 2026-10-18T21:14
node scripts/preview/shoot.mjs --variant workouts "/trackers?group=folder" --click "New area" --click "Distance, recovery and race day" --click Next   # "You have Running: it joins the area."
node scripts/preview/shoot.mjs --variant routes detail:Running history:Running settings:Running/input /trackers/board --size both --theme both
node scripts/preview/shoot.mjs --spaces --variant routes detail:Cycling                                       # the private routes, read from the parts
node scripts/preview/shoot.mjs --spaces off --variant routes detail:Cycling                                   # where spaces don't work: no route anywhere
node scripts/preview/shoot.mjs --variant routes detail:Running --click "Import runs from a file" \
  --upload scripts/preview/fixtures/run-morning.gpx,scripts/preview/fixtures/rides.fit,scripts/preview/fixtures/broken.gpx --tag sheet   # the sheet: a ride unchecked, broken.gpx named
node scripts/preview/shoot.mjs --variant routes detail:Running --click "Import runs from a file" \
  --upload scripts/preview/fixtures/run-morning.gpx,scripts/preview/fixtures/run-archive.gpx --click "Import 3 runs" --writes --tag import   # writes.jsonl: three public entries, each route trimmed, the archive's backfill
node scripts/preview/shoot.mjs --variant routes detail:Running --click "Import runs from a file" --upload scripts/preview/fixtures/run-morning.gpx \
  --click "Import 1 run" --click "Import runs from a file" --upload scripts/preview/fixtures/run-morning.gpx --tag again   # the two-pass: "Already here."
node scripts/preview/shoot.mjs --spaces --variant routes detail:Cycling --click "Import rides from a file" --upload fixture:rides.fit --click "Import 1 ride" --writes   # the route only in the part (public: false)
node scripts/preview/shoot.mjs --social --variant routes /friends --full --size both --theme both            # Mira's public route on her card (her third card: --full)
node scripts/preview/shoot.mjs --variant routes done:evening                                                 # yesterday's summary: Running's route under its reading
node scripts/preview/shoot.mjs --spaces --variant routes settings:Running/input \
  --click 'sel:fieldset:has(> legend:text-is("Routes")) label:has(input[value="private"])'   # Routes: A private space (by its group: a column card's radio has the same name)
```

On a workout's How you log it, a column card's Who can see it has its own
"A private space", found first by `--click "A private space"` with
`--spaces`; target the Routes group by its legend with `sel:` (above;
`value="off"`, `"public"` or `"private"`).

Import from a file reads its files in memory (in a Web Worker; where
there is none, on the page, a file over `MAIN_THREAD_MAX_BYTES` refused
with a line naming it), so an `--upload` step waits for the sheet to say
it is done (no `[role=dialog] [aria-busy=true]` left) before the next step. The sample
files are built for 2026-10-18T20:20 read as UTC: at another `--now` or
`--tz`, `--upload fixture:run-morning.gpx` builds the same files for that
run's moment (run-morning about 36 hours before it, the archive weeks
before, the FIT about 30 hours before).

New area's templates (P8.4, P8.7) are a scrolling list in a sheet: its
persona templates first, then Running and Cycling. Press a template by its
blurb ("Distance, recovery and race day", "Rides, recovery and bike
upkeep"): the tracker list behind the sheet names Running too.

The `color` values (`brick` / `slate` / `mustard` / `moss` / `plum` / `kraft`)
are the label ids every tracker's `color` field stores, resolved through
`utils/labels.js#labelOf`; Weight has none, so it reads grey.

## Known limits

- **The AppView is dark by default, on purpose.** `VITE_SUPABASE_URL` is left
  unset, so `src/services/supabase.js` exports `null` and every social read
  degrades to empty: friends' activity, standings, cross-user notifications
  and follower counts are blank. That is the app's genuine state until the
  jetstream consumer is deployed. `--social` lights it up with the social
  fixture (above). Set `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY` yourself
  if you want the client built against nothing; requests to `*.supabase.co`
  are stubbed to `[]` either way.
- **The fake AppView is a snapshot.** It is indexed when the browser context
  starts; likes, replies and follows made in a click path land in the fake
  PDS (and read back from it) but not in the AppView's tables.
- **Other agents' edits can split a module.** The dev server serves `src/`
  live; a file saved elsewhere while a run is under way can leave a lazily
  loaded screen with its own copy of a store (seen once: Notifications read
  "Nothing yet" while the tab badge said 5). A shot that contradicts itself
  like that is worth shooting again before reading anything into it.
- **A cold page has no opener hint.** A screen handed a payload through
  `location.state.hint` (a profile header, a feed row) shows its plain state
  when loaded by URL. Reach those with `--click` steps from the opener.
- **The clock stands still.** With the clock pinned, a timer started and
  stopped in one click path lasts no time; use `--clock live` for that.
- **Time zone.** The fixture's moment is local time in the harness's zone
  and the browser gets the same one, so the figures always match; `--tz`
  pins a zone when that matters (a DST week, a shot to compare across
  machines).
- **No photos.** An entry's image blobs are refs alone: `getBlob` answers a
  1px image, so the journal shows the words in their place. Pictures of people
  and covers come with `--pictures`; a banner never does.
- **A sign-in succeeds, or is refused.** The fake `/oauth/login` sends every
  handle straight back signed in as the fixture account; with `--sign-in fail`
  (which implies `--logged-out`) it comes back refused, as when it is cancelled
  at the account's host, to the page it was started from. For the landing's
  words alone shoot `--logged-out "/?error=access_denied"`. A share
  link's `/s` (a Vercel function) can't be shot either: shoot the path it
  redirects to.
- **Some failures can't be shot.** A failed older page (Show older on the
  feeds, a profile's activity or Notifications: `--appview error` fails the
  first page too), a failing people search (`searchActorsTypeahead`, on
  `typeahead.waow.tech` and the public Bluesky AppView, which no flag fails), a Bluesky post held in
  flight (`--fail-writes` refuses one; nothing holds it), and a server that
  comes back: `--pds error` keeps the people's PDS down for the run, so Try
  again's recovery can't be shot. Check those by reading the code.
- **Dev server, not a production build.** Screens are rendered by `vite` in
  dev mode (no service worker, no minification). Layout is identical.
- `scripts/preview/out/` is git-ignored.
