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
| `fixture.mjs` | `buildFixture(did, now, { theme, variant })` → `{ records, snapshot, storage, device }`: a whole fake repo dated **relative to `now`**, plus the device-local check-in settings to seed. `buildSpaceFixture(did, now, { variant })` is the permissioned side for `--spaces` (its words in `variant`): your private space, the groups and the group host. Deterministic: same `did`, `now` and `variant` give identical output. |
| `spaces.mjs` | `--spaces`: the October 29 alpha's space methods on the account's PDS, `/spaces/read`, `/groups/host` and a fake Open Social group host, over `buildSpaceFixture`; it calls the backend's own pure functions (the proxy's allow-list, the read request's check, the session's capabilities, the whole group host client) rather than copying them. `makeSpacesWorld`, `sessionCapabilities`, `spacesDeviceStorage`, `returningDeviceCache`, `returningDeviceRecords`, `spacesSnapshot`, `parseSpacesArg`, `parseGroups`, `groupsDelayMs`, `readsHostedGroup`, `readsOthersGroup`. |
| `socialFixture.mjs` | `--social` and `--logged-out`: `buildSocialFixture(base, now, { stripe, bskyBio })` → the people around Alex (`directory`), each one's public repo (`repos`, Alex's is the base fixture's plus `own`), what `--social` adds to Alex's live repo (`own`) and cold paint (`snapshot`), the like the levels view leaves out (`levelsExempt`), the supporters, the Notifications read mark. Nothing is dated after `now`. `buildDirectory(base)` is the people alone (`--referral`); `socialPath` and `socialNames` serve the targets. |
| `appview.mjs` | `--social`: `buildAppView(social, { log, warn, mode })` indexes every repo with the consumer's own registry and row mapper (`jetstream-consumer/src/collections.js`, `mapper.js`), works out the four views the way the SQL does, and answers PostgREST (`handle({ method, url, headers })`, which never throws), as strict about columns as PostgREST (`sqlColumns()` reads them from `sql/*.sql`). `mode` is `--appview`'s. |
| `socialNet.mjs` | `--social` and `--logged-out` (identity alone for `--referral`): the public Bluesky AppView (profiles, at most 25 a call; Bluesky follows), the PLC directory and the people's PDS, answered from the same fixture; under `--pds` that PDS fails or holds its reads. |
| `a11y.mjs` | `--axe`, `--aria`, `--focus-walk`: finds axe-core (`loadAxe`), runs it on the page (`runAxe`) and shapes `<shot>.axe.json` (`axeReport`, `axeLines`); the accessibility tree with inert subtrees left out (`ariaText`); the Tab walk (`focusWalk`, `focusLines`), its ring found by comparing computed styles with the page unfocused. |
| `a11y-report.mjs` | `node scripts/preview/a11y-report.mjs <dir> [--out <file>\|-]`: every `*.axe.json` and `*.focus.json` under `<dir>` in one markdown report (`collectA11yFiles`, `buildA11yReport`), by rule and by screen. |
| `flags.mjs` | The run-wide flags' file-name suffix, the BFF answers they own (Stripe, blob uploads, `--fail-writes`, `--report`, `--first-load`), `--pds`'s modes, the `--verbose` write log, the `choose:`, `--absent` and `--goto` steps and the settle after each step, `--preload`'s lazy modules, the `PREVIEW_URL` server check, and signed out (`--logged-out`): the shot names, the screen key and address a page must land on (`--expect-path` compares it decoded), the BFF's 401s, and the fake `/oauth/login` with the sign-in's nonce. |

Nothing under `src/`, `backend/` or `lexicons/` is touched: the harness works
entirely from outside the app. It imports a few framework-free app modules:
`src/app/theme.js` for the theme key it seeds, `src/app/gate.js#signedOutView`
and `src/app/nav.js#publicPageOf`, which say what a signed-out address draws,
`oauth-client-backend.js#CALLBACK_PARAMS` and `readCallbackQuery`, the OAuth
trip's params as the app takes them off the address, and
`src/constants/app.js#APP_NAME`, so its names and checks follow the gate. For
`--social` it imports the consumer's registry and mapper, so the fake
AppView's rows are the real consumer's. For `--spaces` it calls the backend's
own `lib/config.js`, `lib/spaces.js`, `lib/groupHost.js`, `api/oauth/proxy.js`
and `api/oauth/session.js` (`spaces.mjs#loadBackend`), and runs the app's
`spaceStore` and `spaceService` once in Node to seed a returning device
(`spaces.mjs#withSeedWorld`). `scripts/check-preview-social.mjs` checks the
social side. The type is self-hosted (`src/ui/fonts.css`, `@fontsource`), so shots show the
real Gabarito and Rethink Sans with no font cache to fetch.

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
   - `/oauth/proxy` → first the real BFF's allow-list
     (`backend/api/oauth/proxy.js#checkProxyCall`, through `spaces.mjs`): a
     call it refuses is answered as it would be and fails the run; the space
     methods are `spaces.mjs`'s (with `--spaces`; without, the 501
     `MethodNotImplemented` the real proxy gives when spaces are off). The
     rest goes to a tiny in-memory PDS reading the `X-XRPC-Method` header:
     `com.atproto.repo.listRecords` (paged), `getRecord`, `describeRepo`,
     `putRecord`, `createRecord`, `deleteRecord`, `uploadBlob`,
     `app.bsky.actor.getProfile`. **Writes are accepted, stored and echoed**,
     so anything you log during a session reads back consistently; the
     fixture reuses the app's `deterministicEntryRkey`, so re-logging a day
     upserts the fixture's own entry. A new collection needs no harness
     change: add its rows to `fixture.records`. `describeRepo`'s DID
     document names the account's PDS (`socialFixture.mjs#SOCIAL_PDS`), and
     that host answers `com.atproto.sync.getLatestCommit` for the account
     with a rev that moves on every write, so the store's head gate
     (`trackerStore#repoHead`: a load whose repo hasn't moved since the last
     whole read reads nothing from it) runs as it does against a real PDS.
   - `/spaces/read` and `/groups/host` (`spaces.mjs`; with spaces off, the
     real backend's 404 `not_configured`), `/oauth/upload-blob` (a blob ref with a CID of its own
     per upload), `/oauth/logout`, `/moderation/report` (accepted, with a
     report id, unless `--report` says otherwise), the Stripe hand-offs (`/api/stripe/create-checkout-session`
     and `create-portal-session` answer 204, so the form POST leaves the page
     where it is; `--verbose` prints the dummy Stripe URL it would have gone
     to), `/api/stripe/status` with `--stripe`; anything else under
     `/__bff/` → an empty success. With `--verbose` every write the app makes
     (create, put, delete, an upload, a report, a Stripe hand-off) is printed.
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
   when it holds something). The app therefore boots **signed in and already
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
   `booting` or `ready` with `--first-load hold` on a cold device; up to 60 s,
   since the first page of a context on a loaded machine can take half a
   minute to boot), then for `main#main[data-screen]` to be the route's
   screen rather than the lazy-load fallback (`data-screen="loading"`) or the
   boot screen (up to 45 s), then for the fake BFF to go quiet (no request in
   flight for 350 ms), so the store's load against the fake PDS has landed.
   If the dev server reloaded the page meanwhile (a source file changed under
   a shared tree: Vite's full reload), all of that is waited for again on the
   new page, and the run notes it. If the screen is still the lazy-load
   fallback then (a route that hands on to a lazy screen, `/log`, on a busy
   machine), it is let settle as a step's screen is (below) before the
   checks; one still moving after 15 s is a note, and the checks then fail
   it as they would. With `--social` the fake AppView and
   the other hosts count as well (a read `--appview hold` holds does not), and
   `/notifications` gets another second (and quiet again), because it marks
   itself read 800 ms after its read; the reads `--first-load hold` holds
   don't count either. Then `--preload`, `--offline`, the steps, `--wait`,
   the checks and the shot. A step that leaves the document (a sign-in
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
- a `--click`/`--type`/`--press`/`--goto` step fails, or an `--absent`
  control shows;
- the **DOM contract** breaks: `html[data-app]` is not the phase expected;
  there is not exactly one `<main>`, it is not `main#main`, it has no
  `data-screen` or its `tabindex` is not `-1`; the route error screen
  (`data-screen="error"`) rendered; there is not exactly one `h1` on the
  page, inside `main`; `html[data-theme]` is not the theme asked for; the
  sign-in page shows while signed in;
- the page scrolls sideways (`scrollWidth` wider than the viewport, or, on a
  phone, the layout viewport wider than the screen: there an overflow widens
  the layout viewport itself, so `innerWidth` grows with it);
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
    `/oauth/upload-blob`, `/moderation/report`, `/spaces/read`, `/groups/host`,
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
                     (the report sheet's Send offline) is pressed anyway, as a person can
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
--resync             a step: the browser's 'online' event, so the store flushes and loads again;
                     a note says how often the repo's head was asked and how many reads of your
                     public repo the load made (none when the head hadn't moved since the last
                     whole read)
--tag <suffix>       appended to the name: <name>-<tag>-<size>-<theme>.png
--wait <ms>          extra settle time before the shot
--motion <ms,...>    let motion run (no reduced motion: page transitions, sheets, a flow's
                     steps) and shoot frames that many ms after each --click, --press and
                     --goto starts: <name>-step<n>-<ms>ms-<size>-<theme>.png, then the shot
--motion-rate <r>    play the app's motion at r times its speed (0.25: four times slower),
                     so the frames land mid-move: every --dur-* token over r (default 1)
--full               full-page screenshot instead of the viewport (the viewport is made as
                     tall as the page at its own width for the shot, so no width query
                     moves mid-capture, then put back; at most 16384 device px:
                     shoot.mjs#fullShot)
--safe-area [t,b]    stand in for a notch phone: sets --safe-top/--safe-bottom (default 59,34,
                     an iPhone 15 Pro; src/ui/tokens.css feeds both from env()) and tints the
                     two bands iOS would cover
--logged-out         nobody signed in: the landing, the public pages, the sign-in (below)
--booting            the boot screen (below)
--spaces [words]     serve atproto Spaces as the October 29 alpha (below); optional
                     comma-separated words, read ahead as --clock is: invitee | refused |
                     lookup-off | partial | unheard | clock | empty | returning |
                     unreachable | unreachable-entries | capped | unconfirmed | queued |
                     timeout | budget | cut | gone | idle | opened | own-challenge |
                     unlisted | unopenable, and at most one gate: not-granted | signin-refused |
                     wildcard | pds-off | scope
--groups <mode>      the group host misbehaving, with --spaces (below): error (it answers
                     503 to everything) | hold (no /groups/host answer before the shot) |
                     truncated (more of your groups than the backend reads) | slow (every
                     answer 1.5 s late); comma-separate to combine (error,slow), hold alone
--social             light the AppView up with the social fixture (below)
--appview <mode>     the AppView misbehaving, implies --social (below): hold | error | empty
--pds <mode>[:who]   the people's PDS misbehaving, with --social or --logged-out (below):
                     error (every read 502) | hold (no answer before the shot); :<who> narrows
                     it to one repo (a key, name, handle or DID; alex for the account's own)
--unread             with --social, every path opens with five new notifications (below)
--fail-writes <k>    PDS writes fail (below): 5xx (transient) | 4xx (permanent), optionally
                     :<collection> (4xx:app.bsky.feed.post fails the composer's post alone)
--referral <who>     a pending referral from one of the fixture people: a key (mira), a
                     name, a handle or a DID; as if the app was opened with ?ref=<handle>
--referrals <n>      n people (1 to 100) joined through the account's own link: rows in
                     trackerapp_referrals (implies --social), so the invites page's count
                     and the ladder's reached steps can be shot (below)
--share <T>[:trig]   tracker T posts to Bluesky as you log (its share config on, every log)
                     and preferences.autoShareEnabled is true, so logging it opens the first
                     post's preview; trig is cadence (default) | goal | record | streak (below)
--stripe <mode>      what the fake BFF's /api/stripe/status says: off (not configured),
                     configured (no subscription), supporter (an active one), error (a 503)
                     or hold (no answer before the shot)
--report <mode>      what the fake BFF's /moderation/report answers (below): sent (default) |
                     not-set-up | signed-out | rate-limited | error | hold
--bsky-profile       an app.bsky.actor.profile record in the account's own repo
--offline            the browser goes offline once the app has booted and loaded (and the lazy
                     screens are preloaded: --preload)
--preload            once the app has loaded, import every lazy screen module the route table
                     uses (src/app/screens.jsx, plus the log and report sheets and the landing),
                     as the PWA's precache has them in production; on with --offline
--no-preload         don't (--offline then shows the route error for a screen not yet loaded)
--cold               a device with no store snapshot (tracker-cache-v2-<did> is not seeded), so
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
--verbose            echo every console message, page error and failed request, every write
                     the app makes (a record's visibility, engagement, source, space, subject
                     and subjectDid first and whole, the rest clipped at 600 characters; a
                     write --fail-writes refused says so), where each --goto landed, and what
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
a record in a space → `space-tracker-resting-pulse` (someone else's challenge
in a group: `space-permalink-wren-challenge-ridge-200-km`), a group's page
(`/friends/groups?group=<space uri>`) → `group-rainshadow-riders`. A permalink naming a
collection the record under that rkey isn't in (Run's rkey under the
challenge nsid) is named by its nsid and rkey (`challenge-3mqbrvmol22k2`),
so it never takes the record's file.

```
/  /check-ins  /check-ins/<id>  /check-ins/new  /check-in/<id>  /check-in/<id>/done
/trackers  /trackers/board  /trackers/new  /friends  /friends/groups
/challenge/<did>/<rkey>  /activity/<did>/<rkey>  /profile  /profile/edit
/profile/<actor>  /profile/<actor>/<tab>  /settings  /settings/blocked
/notifications  /achievements  /leaderboard
/profile/<did>/<nsid>/<rkey>[/history | /log | /edit[/<section>]]
/space/<authority>/<type>/<skey>/<did>/<nsid>/<rkey>[/…]
```

The fixture's rkeys are generated, so these shortcuts look the path up:

```
detail:Run                   the tracker's page        (also tracker:Run)
history:Run  log:Run         …/history, …/log
settings:Run  settings:Run/goal   …/edit, …/edit/goal
activity:Run                 /activity/<did>/<rkey> of its latest entry
activity-link:Run            the same entry at its record permalink, /profile/<did>/<entry nsid>/<rkey>
checkin:evening  done:morning  checkins:evening  checkins:new
challenge:"Autumn kilometres"     /challenge/<did>/<rkey>
challenge-link:"Autumn kilometres"   its record permalink, /profile/<did>/<challenge nsid>/<rkey>:
                             the address a challenge's share link opens
person:Mira  person:Mira/people   /profile/<Mira's did>[/people]
person:Alex  person:me[/<tab>]    the account's own, /profile/alexrivera.bsky.social (by handle,
                             as its share link names it)
folder:Body                  the folder permalink (redirects to /trackers?group=folder)
space:<Tracker|Challenge>    with --spaces: your tracker in any space (space:"Resting pulse",
                             space:Cycling), else a challenge in a group, anyone's
                             (space:"Crew 400 km", space:"Ridge 200 km")
group:<Name>                 with --spaces: a group's page, /friends/groups?group=<its space uri>
                             (group:"Rainshadow riders"; the key works too, group:rainshadow).
                             A group only a --spaces word has needs that word
space-entry:<Person>/<Tracker>  with --spaces: that person's latest entry on their tracker of
                             that name in a space, as its record permalink opens it (the
                             check-in page): space-entry:Rowan/"Crew km", space-entry:Dara/Cycling,
                             space-entry:Alex/"Crew km". With gone, Rowan's is the one he deleted
board:"Weekly review"        /trackers/board?board=<rkey> (with --variant dashboards)
```

These look names up in the fixture the targets are shot against, so
`--variant journal detail:Sky` and `--variant connected settings:Posts` work
(a record only a variant has keeps its rkey in the file name, as before).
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
history:Mira/Run  log:Mira/Run  settings:Mira/Run[/<section>]   its sub-pages (signed out, /history
                             is the tracker's page, /log and /edit the sign-in)
person:Rowan[/<tab>]         anyone named in the social fixture, the group members too
                             (and blocked-one, blocked-two: the profile with the blocked banner,
                             shot as profile-blocked-one, profile-blocked-two)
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
(`home-evening-2`), and `--spaces` adds `-with-spaces` (`settings-with-spaces`;
`/settings/spaces` is `settings-spaces` without the flag and
`settings-spaces-with-spaces` with it; a space record's own name already
starts `space-`), then its words (`friends-groups-with-spaces-refused-lookup-off`,
`space-tracker-rowing-refused`). The run-wide flags add theirs, in this
order: `-social`, `-appview-<mode>`, `-pds-<mode>[-<who>]`, `-unread`, `-referral`, `-referrals-<n>`,
`-stripe-<mode>`, `-groups-<mode>`, `-bsky-profile`, `-offline`, `-cold` (alone) or
`-first-load-<mode>[-warm]` (`-warm` with `--no-cold`), `-fail-writes-<kind>[-<collection>]`,
`-report-<mode>`, `-share-<tracker>[-<trigger>]` (`friends-social-phone-light.png`, `settings-stripe-supporter-phone-light.png`,
`friends-social-fail-writes-4xx-app-bsky-feed-post-phone-light.png`, `home-first-load-fail-phone-light.png`).
`--preload` and the steps (`--goto` among them) add nothing: use `--tag`.

## `--all`

Every row of the route table (`src/app/routes.jsx`, spec §6), at phone and
desktop in light and dark (316 shots in about six minutes). Each target is
checked against the screen key it must land on, and each redirect against the
address it must end at:

| What | Paths | Screen |
|---|---|---|
| the places and sub-pages | `/`, `/check-ins`, `/check-ins/evening`, `/check-ins/new`, `/trackers`, `/trackers/board`, `/friends`, `/friends/groups`, `/challenge/…`, `/activity/…`, `/profile`, `/profile/edit`, `/profile/<mira>`, `/profile/<mira>/people`, `/settings`, `/settings/blocked`, `/notifications`, `/achievements`, `/leaderboard` | their own keys |
| the flows (FocusLayout) | `/check-in/evening`, `/check-in/morning/done`, `/trackers/new`, `/friends/groups/new`, `/friends/groups/new-group` | `checkin`, `checkin-done`, `create`, `new-challenge`, `new-group` |
| record permalinks | Run, `/log`, `/history`, `/edit`, `/edit/goal`; the challenge and entry permalinks; the folder permalink; an unknown suffix and an unknown nsid; Resting pulse and its `/edit` in the personal space (with the space fakes on) | `tracker`, `tracker-history`, `tracker-settings`, `challenge`, `activity`, `trackers` (at `/trackers?group=folder`), `not-found` |
| legacy addresses | `/feed`, `/challenges`, `/challenges/new` (to `/friends/groups/new`), `/insights`, `/folder/new`, `/log`, `/quick-log`, `/record`, `/sign-in` and `/create-account` while signed in | the redirect targets |
| the groups, with the space fakes on | `/friends/groups`, Rainshadow riders' page and `/settings/spaces` (`--spaces`); `/friends/groups`, Track club's and Orchard walkers' pages and Morning run crew's (`--spaces refused,partial`: deleted, closed to members, a board missing Rowan) | `groups`, `spaces` |
| not found | `/timer/reconcile`, `/compose` | `not-found` |
| the gate | `/` signed out (the landing), `/trackers/board` signed out (the sign-in at a deep link), `/create-account` signed out, `/` on the `first-run` variant, `/` with the session held | `landing`, `sign-in`, `create-account`, `first-run`, `booting` |
| signed out: the public pages (P6.19), with the people's repos served and the AppView dark (as `--logged-out`) | Mira's profile and her `/followers`, Alex's own profile by handle (just a profile signed out); Mira's Run and its `/history`; `/challenge/…` (Autumn kilometres) and its record permalink; `/activity/…` (Mira's lead) and the entry permalink | `profile`, `tracker`, `challenge`, `activity`, each in the public layout with its bar (`public-…` files) |
| signed out: the sign-in next to them | Mira's Run `/edit` and `/log`, the folder permalink, Resting pulse in the personal space (the space form needs a session), an unknown nsid, `/profile`, `/profile/edit`, `/friends` | `sign-in` (`sign-in-…` files) |

`--all` takes `--size`, `--theme`, `--os`, `--now`, `--clock`, `--tz`,
`--out`, `--wait`, `--full`, `--jobs`, `--safe-area`, `--no-shortcuts`,
`--tag` and the run-wide flags (`--social`, `--referral`, `--referrals`,
`--stripe`, `--bsky-profile`, `--offline`, `--preload`, `--cold`, `--share`, which then apply to every
row; `--share` leaves the first-run row, which has no trackers, as it is; `--pds` reaches the
rows that read the people's PDS, the signed-out ones and, with `--social`, the rest); it refuses
targets, steps (`--goto` too), `--first-load` (its rows couldn't land), `--expect`,
`--expect-path` and the scenario flags (`--logged-out` among them: its signed-out rows
are its own), which it sets per row itself. When a screen lands, add its route here if
it has a new address. `--all --list` prints the rows without shooting them.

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
handle typed there and Enter call `login()`, whose `signIn()` keeps a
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
  --type alexrivera.bsky.social --press Enter --expect profile --tag signin              # the round trip
```

## `--booting` (the boot screen)

The fake BFF holds `/oauth/session` open until the shot is taken, so the gate
stays on `data-app="booting"`: for a returning user (the session hint is
seeded) that is the shell's chrome around the loading screen
(`data-screen="booting"`).

```
node scripts/preview/shoot.mjs / --booting --size both --theme both
```

## `--spaces` (atproto Spaces)

Spaces are opt-in because no PDS the app meets today serves them, so the run
*without* the flag is the common case: the session says spaces are off on the
server, every space method through the proxy answers 501
`MethodNotImplemented` and `/spaces/read` and `/groups/host` answer 404
`not_configured`, as the real backend does with `ENABLE_SPACES` unset. With
`--spaces`, `spaces.mjs` serves the October 29 2026 alpha and an Open Social
group host, as the backend and the data layer call them:

- **The session.** `/oauth/session` reports the capabilities
  `backend/api/oauth/session.js#buildCapabilities` works out from the scope a
  sign-in is granted: the typed `space:` grants (personal, group, and
  hostedGroup, since a group host is configured), each with its declaration's
  collections filled in as an authorization server issues them. So `spaces`,
  every `spaceTypes` entry, `spacesEnv` and `groups` are true,
  `spacesWildcard` and `spacesRefused` false, `groupHosts` `['opensocial.fyi']`.
- **The proxy.** Every call goes through the real proxy's allow-list
  (`checkProxyCall`) first. A call it refuses (a space type that isn't the
  app's, a collection the type doesn't declare, someone else's repo, a member
  call on a hosted group, `getDelegationToken` or `getSpaceCredential`) is
  answered with its 4xx and **fails the run**. **Every
  `com.atproto.simplespace.*` call fails the run** too (gone in the alpha; it
  gets what the real proxy says, 400 `MethodNotSupported`, or 501 with spaces
  off).
- **The PDS** (your own, by OAuth): `com.atproto.space.{createSpace,
  getSpace, updateSpace, deleteSpace, listSpaces, putRecord, createRecord,
  deleteRecord, getRecord, listRecords, clearRecords}` and
  `com.atproto.memberspace.{putMember, removeMember, listMembers}`. Each is
  checked against the session's `space:` grants as the alpha's handlers
  check them (`backend/lib/spaces.js#grantMatches`): without a grant that
  covers it, 403 `ScopeMissingError`. With no `space:` grant at all
  (`not-granted`, `signin-refused`) every space call gets that, and it isn't a
  failure (a held write may drain); with grants held, a call they don't cover
  fails the run.
  `createSpace` takes a `spaceType` and a `policy` (`SpaceAlreadyExists`
  for one that exists, the personal one included; a deleted one can be made
  again); `listSpaces` lists the
  spaces you made or hold a repo in (one you wrote into stays listed, even
  after `clearRecords`), filtered by `spaceType` and `did`. **An unfiltered
  `listSpaces` is refused** (by the proxy first, 400, since it names no space
  type; the PDS would say 403 `ScopeMissingError`, as typed grants do), and
  so is the personal type without `did` = you (403 `ScopeMissingError`);
  either fails the run.
  `listRecords` answers `{ collection, rkey, cid, value }` with no `uri`, as
  the alpha does, and reads only your own repo. Writing into your own space
  needs it made first; someone else's is written locally (a read or a delete
  of a record that isn't there makes you no writer). `getSpace`,
  `updateSpace`, `deleteSpace` and the member calls are the owner's alone
  (`NotSpaceOwner`, and a failure: the app offered an owner's action to
  someone else); `putMember` on a group with `publishMembers` writes a
  `com.atproto.memberspace.member` record (rkey = the member's DID) into the
  owner's repo there, `removeMember` deletes it, and a direct write of one is
  refused. Writes land and read back.
- **What the app must never do**, each a failure of the run, checked where
  the data goes: a public record (`com.atproto.repo.createRecord` or
  `putRecord`) naming a space, as a field, or in a post's link to a group's
  page or to a record in a space (the leak rule, `utils/spaceUri.js#sameRepo`); a record in one space naming one
  in another; making a tracker or a challenge in an Open Social group its
  admins opened to anyone (Commons gardeners), which is never offered as a
  place for new data (logging to, editing or deleting what you already keep
  there is no failure: the host lets a member write in their own name
  whoever may read, `writableBy` not `readableBy`, as the alpha does a
  memberspace with `publicRead`, and the tracker's page says anyone can read
  it); a Join (`to.atpota.tracker.membership`) into a group
  you made; a write into a group closed to you (one whose owner hasn't added
  you or took you off, deleted, switched off, left, or without the app
  added), which the alpha takes locally and its authority drops.
- **`/spaces/read`** (the backend's credentialed read), in the as-built shape:
  `{ space, records: [{ uri, did, collection, rkey, cid, value }], writers,
  partial, truncated, writersTruncated, failures: [{ did, code, collections
  }] }`, or a 200 `{ space, refused }`. The request
  is checked by `backend/lib/spaces.js#validateReadRequest` (a refusal there
  is a 400 and fails the run). In the backend's order: a hosted group's
  roster from its host first (with `--groups error`, 502 `host-unreachable`,
  since a roster that can't be read is never everyone; not on the host
  `unknown-host`, switched off `deactivated`, you aren't a member
  `not-member`); then the delegation token from your own PDS (`pds-off`
  `unsupported`; `scope`, or a session with no `space:` grant that reads it,
  `scope`); then who may read: an app-made group's owner and the people on
  its member list, else `not-member`, a deleted one `deleted`; a hosted
  group's space not in its index, or not readable by any role you hold,
  `not-member`. The writers are the repos in the space its policy lets write
  (the owner and the members with write; a hosted group's roster); `dids`
  narrows them, and an app-made group's owner is read when named even if it
  never wrote. A read that names `record` (`{ did, collection, rkey }`, the
  backend's one-record read: `getRecord` on that writer's host) answers that
  record alone in the same shape: it, none (`records: []`, `failures: []`:
  not there, or not a writer, a definite no), or that writer in `failures`
  (`collections: [collection]`); a writer list cut short before them can't
  say, so they are named `truncated`. A writer whose records a read
  couldn't bring is named with one of the backend's codes
  (`backend/lib/spaces.js#READ_FAILURE_CODES`; `fixture.mjs#READ_FAILURE_CODES`
  copies the list) and the collections asked for, their records left out:
  with `partial`, Rowan's and Dara's own servers don't answer
  (`unreachable`); with `unheard`, Imani's too; with `timeout`, Rowan's is
  too slow (`timeout`); with `budget`, the read's call budget has no room
  for Dara (`budget`). `partial` is true whenever a writer is named or the
  read was cut short; `truncated` when a code says the read ran out
  (`truncated`, `budget`) or the writer list was cut (`writersTruncated`,
  `cut`), as the backend sets them.
- **`/groups/host`** runs the backend's own client
  (`backend/lib/groupHost.js#createGroupHostClient`) against a fake
  `opensocial.fyi`: `getActorGroups` (the groups you're a member of, by DID),
  `getGroup` (the viewer's roles and actions; the roster, roles and space
  index only to members, and a space's `readableBy`, `writableBy` and
  `credentialScopes` only to whoever it lets read it, as the reference host
  does) and `createSpace` (for a holder of `space.create`:
  `forbidden` otherwise, `SpaceAlreadyExists` for a space the host already
  has, which the client turns into `stuck` when the index doesn't list it).
  The request is checked by `validateGroupHostRequest` (a 400 fails the run).
  `--groups error` makes the host answer 503 to every method (the backend
  says `host-unreachable`, and a hosted group's read fails with it);
  `--groups hold` holds every `/groups/host` call, and every read of a hosted
  group (the backend asks its host for the roster first), until the shot; `--groups truncated` has `getActorGroups` say
  `truncated: true` (with the cursor the backend gives then, which reads one
  more, empty, page), as when you're in more groups than the backend's page
  cap reads (Groups and Private spaces say so). `--groups slow` answers each
  of those 1.5 s late (`spaces.mjs#groupsDelayMs`, `GROUPS_SLOW_MS`), counted
  as in flight, so the load still waits for them; with `error` too
  (`--groups error,slow`) each answer is late and then fails, so the busy
  state of a Try again can be shot as a `--motion` frame mid-step. The modes
  combine with a comma, except `hold`, which goes alone.
- **Profiles.** `app.bsky.actor.getProfiles` answers for the account and
  everyone in the groups, so a member list reads as people, not DIDs, and
  `app.bsky.actor.searchActorsTypeahead` finds them by handle or a word of
  their name, so Add people can be shot (`--click "Add people" --type Wren
  --press Enter --click "Add them"`). Without `--spaces` (and `--social`)
  it finds nobody.
- **This device.** Before the app runs, the group host lookup is on for the
  account (`tracker-hosted-lookup-<did>`; off with `lookup-off`), and the
  spaces cache (`tracker-spaces-<did>`) holds what a returning device that
  last saw everything answer holds: the spaces its PDS lists, what the group
  host said of its groups, the groups' names, the last refusal of each group
  closed to you (`refusedBySpace`: with `refused`, a launch knows them before
  any read, `spaceStore#isSpaceClosed`), and that adding the app to Quarry
  climbers didn't finish. `spaces.mjs#returningDeviceCache` gets it by
  running the app's own `spaceStore` once in Node against a world of its own
  (it boots, asks the group host, reads each group's name and confirms each
  group someone else runs), so it is exactly what the store writes. The
  world it runs over is the fixture less the words for what this launch's
  reads meet (`unreachable`, `unreachable-entries`, `capped`, `unconfirmed`)
  and less a gate that shuts spaces (`fixture.mjs#seedWords`): the device
  last saw everything answer. So with `--groups hold` or `error` a returning
  device shows the groups it knew; with `--cold` (a new device, no cache) the
  hosted part shows its loading or failed state instead. Under a gate that
  shuts spaces there is no cache (they never worked here), unless the device
  is a returning one (`returning` and the words that need it, below).
- **The store snapshot**, for a returning device (`returning`, `clock`,
  `unreachable`, `unreachable-entries`, `capped`, `queued`:
  `fixture.mjs#SPACES_RETURNING`): `tracker-cache-v2-<did>` also holds your
  records in every space your PDS lists (trackers, entries, folders,
  challenges, joins), read by the app's own `spaceService#loadSpaceBundle`
  against that same gate-free world (`spaces.mjs#returningDeviceRecords`) and
  folded in as the store's merge folds them (`spaces.mjs#spacesSnapshot`:
  trackers newest first). With `clock`, its `runningTimer` is the clock this
  device has running on a space tracker (`{ trackerUri, startedAt, category,
  note }`, as `trackerStore#isLocalClock` keeps one; it replaces
  `legacy-extra`'s Reading clock: there is one clock). `--cold` seeds none.
- **The outbox**, with `queued`: before the app runs, the init script puts
  the ops this device still has queued (`device.outbox`, each `{ key, id,
  did, type, collection, rkey, record, space, ts }`, keyed as
  `state/outbox.js#opKey` keys an op into a space) into the outbox's own
  IndexedDB (`tracker-outbox-v2`, version 1, store `ops`, key path `key`).
  Its write transaction is made in that open's success, which IndexedDB
  answers before the app's own open of the same database, so the store's
  first read of the outbox waits on it. Seeded at every page load, as the
  other device keys are.

With `--verbose`, every space call and what it got is printed
(`[spaces] /groups/host getGroup did:plc:… -> 200 rainshadow-riders.opensocial.fyi member=true spaces=1`),
and every space write as `wrote …` (a Join reads `(joins the group)`).

### The groups

`fixture.mjs#buildSpaceFixture` (the people: `SPACE_PEOPLE`, Rowan, Imani,
Sol, Wren, Dara; none of them real). An Open Social group's admin holds the
roles `admin` and `member`, as the reference host gives a group's founder,
so a space readable by `member` is read by its admins too. `group:<Name>`
opens a group's page, `/friends/groups?group=<space uri>` (its file is
`group-<name>`):

| Group | Kind, space URI | State | Shortcut |
|---|---|---|---|
| **Morning run crew** | made in the app by you, `at://<you>/space/to.atpota.tracker.group/<tid>` | yours: Rowan and Imani joined, Sol added and hasn't joined (the owner's own list shows him); the league **Crew 400 km** (you, Rowan, Imani; a **Crew km** track each) | `group:"Morning run crew"`, `space:"Crew 400 km"` |
| **Rainshadow riders** | Open Social, `rainshadow-riders.opensocial.fyi`, `at://did:plc:preview7group7rainshadow/space/to.atpota.tracker.hostedGroup/self` | added, members only; Wren's (an admin) **Ridge 200 km** with Wren, you and Dara (a **Cycling** track each), so your PDS lists it | `group:"Rainshadow riders"`, `space:"Ridge 200 km"`, `space:Cycling` |
| **Tidepool swimmers** | Open Social, `tidepool.opensocial.fyi` (`…preview7group7tidepool`), its site `https://tidepool.example` | not added; you're an admin, so you may add it: `--click "Add [App name] to this group"` and the page turns to added. Its index lists another app's space, never taken for this one | `group:"Tidepool swimmers"` |
| **Lantern hikers** | Open Social, `lantern-hikers.opensocial.fyi` (`…preview7group7lantern`) | not added; you're a member without `space.create` (createSpace says `forbidden`) | `group:"Lantern hikers"` |
| **Quarry climbers** | Open Social, `quarry.opensocial.fyi` (`…preview7group7quarry`) | stuck: the host has the space, its index doesn't list it; this device remembers trying (adding again is `stuck` too) | `group:"Quarry climbers"` |
| **Commons gardeners** | Open Social, `commons-garden.opensocial.fyi` (`…preview7group7commons`) | added, open to anyone (`readableBy` has `public`): never offered as a place for new data | `group:"Commons gardeners"` |
| **Sunday swim** (`invitee`) | made in the app by Imani, `at://did:plc:preview7member7imani/space/to.atpota.tracker.group/<tid>` | lists you as a member (her published member records), you haven't joined, so your PDS doesn't list it: the page asks first (Open it), then reads as an invitee; Join writes your `to.atpota.tracker.membership` record and lists it; the challenge **Swim 20 km** (Imani, Rowan) | `group:"Sunday swim"` |
| **Hill repeats** (`refused`) | made in the app by Imani | she took you off: its read is refused `not-member`; your **Hill repeats** tracker and three days are still in your repo there (Delete what I wrote clears them) | `group:"Hill repeats"`, `space:"Hill repeats"` |
| **Harbour rowers** (`refused`) | Open Social, `harbour-rowers.opensocial.fyi` (`…preview7group7harbour`) | you left it on its site: the host doesn't list you or show you its roster, its read is refused `not-member`; your **Rowing** tracker and three days are still there | `group:"Harbour rowers"`, `space:Rowing` |
| **Track club** (`refused`) | made in the app by Rowan, `at://did:plc:preview7member7rowan/space/to.atpota.tracker.group/<tid>` | he deleted it: its read is refused `deleted`, and its name is gone with his repo there; your **Track laps** tracker and two days are still in yours | `group:"Track club"`, `space:"Track laps"` |
| **Dune runners** (`refused`) | Open Social, `dune-runners.opensocial.fyi` (`…preview7group7dune`) | switched off: the host leaves it out of your groups and answers `getGroup` with `deactivated` alone, its read is refused `deactivated`; your **Sand runs** tracker and two days are still there | `group:"Dune runners"`, `space:"Sand runs"` |
| **Orchard walkers** (`refused`) | Open Social, `orchard-walkers.opensocial.fyi` (`…preview7group7orchard`) | you're a member, the app is added, and its admins made the app's data readable by admins only: the host still vouches for you and shows you nothing of who reads it, its read is refused `not-member`, so the page says `closed-to-members`; your **Orchard walks** tracker and two days are still there | `group:"Orchard walkers"`, `space:"Orchard walks"` |
| **Ferry crew** (`unopenable`) | made in the app by Imani, `at://did:plc:preview7member7imani/space/to.atpota.tracker.group/<tid>` | on a server this app can't read yet: every read of it is refused `version`, so its name is never read here; your **Crossings** tracker and two days are still in your repo there | `group:"Ferry crew"`, `space:Crossings` |
| **Pier anglers** (`unopenable`) | Open Social, `at://did:plc:preview7group7pier/space/to.atpota.tracker.hostedGroup/self` | on no host this app knows: the group host answers `getGroup` `GroupNotFound` (the row's `hostRefused` `unknown-host`) and its read is refused `unknown-host`; your **Catches** tracker and two days are still there | `group:"Pier anglers"`, `space:Catches` |

The personal space, `at://<you>/space/to.atpota.tracker.personal/self`, holds
**Resting pulse** (number · value, bpm, plum) with four days of entries (not
"Weight": the public account has one): `space:"Resting pulse"`. The tracks
you hold in spaces fold into the ordinary load (`trackerStore.mergeSpaceData`),
and a group's board is assembled from its members' repos through
`/spaces/read`, which is why it works without the consumer.

The words (`--spaces <words>`, comma-separated, in any order; a bare
`--spaces` is the fixture above; the file names list them in this order):

- `invitee`: adds Sunday swim.
- `refused`: adds the five groups closed to you that still hold a tracker of
  yours (each page offers Delete what I wrote): Hill repeats (`not-member`),
  Track club (`deleted`), Harbour rowers (`not-member`, you left), Dune
  runners (`deactivated`) and Orchard walkers (`closed-to-members`).
- `partial`: Rowan's and Dara's own servers don't answer a group read, so
  Crew 400 km's board is missing Rowan and Ridge 200 km's is missing Dara,
  and each says so ("Not every member could be read, so someone may be
  missing. Places show once they can be.", `spacesView#partialBoardWords`),
  listing the members heard from with no place or total.
- `lookup-off`: this device doesn't look your groups up on the host: only
  the group you hold data in (Rainshadow riders) is asked about, and Groups
  offers Look them up (`--click "Look them up"` turns it on and lists the rest).
- `unheard`: as `partial`, and Imani's server doesn't answer either, and you
  hold no track in **Crew 400 km** (no tracker, join or days of yours there):
  nobody in it is heard from. Its board, on the challenge and on Morning run
  crew's page, must say it is partial, never that nobody joined.
- `clock`: a clock running on this device, 42 minutes in, on a time tracker
  in a space (a clock on a space tracker never writes the public timer
  singleton, so it lives in the snapshot): **Stretching** (Hips, Shoulders;
  two earlier sessions) in your private space, `space:Stretching`; with
  `refused`, **Lap clock** (Laps, Drills) in Track club, the group Rowan
  deleted, `space:"Lap clock"`, where the page's lock line sits beside a Stop
  that still commits the session. The running clock shows on every page (but
  its tracker's).
- `empty` (with `refused`): Track club also holds **Relay splits**, a number
  tracker with nothing logged, so its settings offer From another app
  (`space:"Relay splits" --click "Edit Relay splits" --click "Connect it"`).
- `returning`: this device's snapshot holds your records in your spaces (see
  "The store snapshot" above), and its spaces cache is kept under a gate too:
  a device that had spaces working before this sign-in, or this server, said
  no. With a gate (`returning,not-granted`, `returning,pds-off`) the records
  paint and stay, each held with the gate's code, and Trackers and Private
  spaces say they show as this device last had them.
- `unreachable`: your PDS answers 503 (`UpstreamFailure`, as the BFF relays a
  server that didn't answer) to every read of your own records in your
  private space (`com.atproto.space.listRecords`), so the store keeps
  Resting pulse and its days as the snapshot has them, held `unreachable`
  (a failure for now, never a deletion: interface I2). Your groups read as
  usual.
- `unreachable-entries`: the same for its entry collection only: Resting
  pulse reads, its days are kept.
- `capped`: your private space's entry listing never ends: every answer,
  past the records too (empty pages), hands back a fresh cursor, so the app
  reads to its own page cap (`spaceService#SPACE_LIST_MAX_PAGES`, 250 pages:
  a real listing would need 250,000 records to reach it) and says the read
  was cut short (`truncated`). The store keeps what it held there. It costs
  250 reads of the fake PDS at each load.
- `unconfirmed`: no `/spaces/read` of a group someone else runs (an Open
  Social group, or an app-made group whose owner isn't you:
  `spaces.mjs#readsOthersGroup`) is answered before the shot, neither the
  read that confirms whether it is open to you (`spaceStore#confirmSpace`)
  nor a board's. So a launch shows only what this device last knew: the cold
  window. With `refused`, each closed group's refusal is in the cache, so
  `space:"Hill repeats"` shows whether its page locks at once.
- `queued` (with `refused`): this device's outbox still holds two entries
  for **Hill repeats**, yesterday's 7 and today's 5, logged 40 and 25
  minutes ago before it knew Imani took you off (see "The outbox" above).
  They are held while the group is closed (writing one would be a failure of
  the run), and Hill repeats' page offers Delete what I wrote over them.
- `timeout`: Rowan's server doesn't answer a group read in time: every read
  across Morning run crew names him `timeout` and brings nothing of his, so
  Crew 400 km's board, on the challenge and on the group's page, is missing
  him and says so; one record of his (`space-entry:Rowan/"Crew km"`) fails
  the same way, so his check-in didn't load, with Try again.
- `budget`: the read's call budget has no room for Dara: every read across
  Rainshadow riders names her `budget` (cut short: `truncated: true`) and
  brings nothing of hers, so Ridge 200 km's board is missing her and says
  so; one record of hers (`space-entry:Dara/Cycling`) fails the same way.
- `cut`: Morning run crew's writer list stops before Rowan, as when a group
  lists more writers than the backend reads (`MAX_WRITERS`): every read
  there says `writersTruncated` (and `truncated`, `partial`) and leaves him
  out unnamed, since the backend can't name who it didn't list. So Crew 400
  km's board is missing him and says so, the members read comes back in part
  (Private spaces gives Morning run crew no count; its page says someone may
  be missing), and one record of his is named `truncated`: his check-in
  (`space-entry:Rowan/"Crew km"`) can't be opened here, Try again kept
  (`useActivityItem`'s `cut`).
- `gone`: Rowan deleted his latest Crew km day (yesterday's 9.6 km): it is
  out of his repo, so a read of that one record finds nothing (`records:
  []`, no failure, a definite no) and `space-entry:Rowan/"Crew km"`, which
  still names it, says the check-in is gone. His board figure drops by it.
- `idle`: Imani joined Crew 400 km and logged nothing (her Crew km track and
  her join are there, no days), so her sum is a real 0. And Morning run crew
  also holds **Steady 10**, an average (`aggregation: 'mean'`) of the km
  logged a day, which the three of you count your Crew km for: an average
  of nothing is no figure at all, so her row there has none and no bar
  (`space:"Steady 10"`).
- `opened`: Commons gardeners, which its admins opened to anyone, holds your
  **Seed swaps** (a count of packets) and two days, written while it was
  members only; your PDS lists the space, so the store reads it: its page
  and its Trackers row say open to anyone (`space:"Seed swaps"`,
  `/trackers`). Both offer a log, and a log lands (`--click "Add 1 to Seed
  swaps"`): a member with write is still a writer however the group reads
  (the host's `writableBy`; the alpha's `publicRead` changes who reads, not
  who writes), and the page says anyone can read it. Only making something
  new there (a tracker or a challenge, which the app never offers) is a
  failure of the run: More's Duplicate on Seed swaps stays in reach but makes
  no copy, saying why beside it ("Its group is open to anyone, so a copy
  can’t go in it.", `spacesView#copyLockOf`), and its How you log it lock
  note leaves out "Duplicate the tracker to start fresh."
- `own-challenge` (with `refused`): Track club also holds **Lap ladder**, a
  challenge you made there before Rowan deleted the group, running until
  three weeks after `now`, which you never joined. The store reads it from
  your own repo, so its page opens (`space:"Lap ladder"`) and says "This
  group was deleted." (`spacesView#closedGroupWords`). A group closed to you
  takes no one new, so the page offers no Join and no Invite, and has no
  foot; a join the store were asked for would be refused with its one toast,
  and nothing written.
- `unopenable`: adds two groups this app can't open, each still holding a
  tracker of yours (your PDS lists a space you wrote into): **Ferry crew**,
  Imani's, whose every read is refused `version` (a server on a version of
  the alpha this app can't read), and **Pier anglers**, an Open Social group
  on no host this app knows (the host's `getGroup` says `GroupNotFound`, so
  the row's `hostRefused` is `unknown-host`, and its read is refused the
  same). Both are closed codes: on Groups and Private spaces each row sorts
  with the closed ones and reads "Can’t be opened here"
  (`spacesView#groupClosedLine`), each page offers Delete what I wrote, and
  neither is offered as a place for new data.
- `unlisted`: your PDS answers 502 (`UpstreamFailure`) to
  `com.atproto.space.listSpaces` for both group types (your private space
  still lists), and this device has no spaces cache (`spacesDeviceStorage`
  removes it), so nothing says which groups are yours: spaceStore's
  `ownListing` is `error` and the store reads none of them. One of your
  trackers in a group (`space:"Crew km"`) says **This tracker didn't load**
  with Try again (it lists them again), never that it is gone. Groups
  (`/friends/groups`) shows the group host's groups as rows when the lookup
  is on, with **Couldn’t load all your groups, so some may be missing.** and
  Try again under them, and Your challenges says **A challenge in one of your
  groups may be missing.** (`spacesView#groupsListShort`,
  `challengesGroupsShort`); with `lookup-off` too there is no row, and
  Private groups says **Couldn’t load your groups.** with Try again. A read
  word: a returning device's seeds are made without it, and a returning
  device (`returning,unlisted`, or a word that needs `returning`) keeps its
  spaces cache, as under a gate: it knows your groups from before, and only
  this launch's listing fails.

And at most one gate, what the sign-in or the PDS says (the Private spaces
setting's reasons; with a gate that shuts spaces, no spaces cache is seeded):

- `not-granted`: spaces are on on the server, this session's grant has no
  `space:` grant (sign out and back in): reason `not-granted`.
- `signin-refused`: the account's sign-in server refused the space grants
  (the session came from the scope fallback, `spacesRefused`): reason `refused`.
- `wildcard`: the development grant, `space:*?authority=*` with the
  collections named (`spacesWildcard`): spaces work, and the setting says
  the sign-in lets the app manage every private space you own.
- `pds-off`: the PDS doesn't serve spaces (every space method 501
  `MethodNotImplemented`): reason `pds`.
- `scope`: the PDS says the grant doesn't cover the call (403
  `ScopeMissingError`): reason `scope`.

```
node scripts/preview/shoot.mjs --spaces --size both "space:Resting pulse" /settings /friends/groups /settings/spaces
node scripts/preview/shoot.mjs --spaces "group:Rainshadow riders" "group:Commons gardeners" "group:Quarry climbers"
node scripts/preview/shoot.mjs --spaces "group:Tidepool swimmers" --click "Add [App name] to this group" --tag added
node scripts/preview/shoot.mjs --spaces invitee "group:Sunday swim" --click "Open it" --click Join --tag joined
node scripts/preview/shoot.mjs --spaces refused "group:Hill repeats" "group:Harbour rowers" "group:Track club" "group:Dune runners" "group:Orchard walkers"
node scripts/preview/shoot.mjs --spaces partial "group:Morning run crew" "group:Rainshadow riders"
node scripts/preview/shoot.mjs --spaces pds-off "group:Morning run crew"
node scripts/preview/shoot.mjs --spaces lookup-off /friends/groups /settings/spaces
node scripts/preview/shoot.mjs --spaces --groups error /friends/groups
node scripts/preview/shoot.mjs --spaces --groups truncated /friends/groups /settings/spaces
node scripts/preview/shoot.mjs --spaces wildcard /settings/spaces
node scripts/preview/shoot.mjs --spaces pds-off /settings/spaces /friends/groups
node scripts/preview/shoot.mjs --spaces unheard "group:Morning run crew" "space:Crew 400 km"
node scripts/preview/shoot.mjs --spaces clock "space:Stretching" /trackers
node scripts/preview/shoot.mjs --spaces refused,clock "space:Lap clock"
node scripts/preview/shoot.mjs --spaces refused,empty "space:Relay splits" --click "Edit Relay splits"
node scripts/preview/shoot.mjs --spaces returning,not-granted /trackers /settings/spaces
node scripts/preview/shoot.mjs --spaces unreachable "space:Resting pulse" /trackers
node scripts/preview/shoot.mjs --spaces capped "space:Resting pulse"
node scripts/preview/shoot.mjs --spaces refused,unconfirmed "space:Hill repeats" "group:Hill repeats"
node scripts/preview/shoot.mjs --spaces refused,queued "group:Hill repeats" --click "Delete what I wrote" --click Delete --tag cleared
node scripts/preview/shoot.mjs --spaces --groups error,slow --cold "group:Rainshadow riders" --click "Try again" --motion 300 --tag retry
node scripts/preview/shoot.mjs --spaces timeout "group:Morning run crew" "space:Crew 400 km" "space-entry:Rowan/Crew km"
node scripts/preview/shoot.mjs --spaces budget "group:Rainshadow riders" "space:Ridge 200 km" "space-entry:Dara/Cycling"
node scripts/preview/shoot.mjs --spaces cut "space-entry:Rowan/Crew km" "group:Morning run crew" /settings/spaces --size phone,wide
node scripts/preview/shoot.mjs --spaces gone "space-entry:Rowan/Crew km"
node scripts/preview/shoot.mjs --spaces idle "space:Crew 400 km" "space:Steady 10" "group:Morning run crew"
node scripts/preview/shoot.mjs --spaces opened "space:Seed swaps" /trackers --full
node scripts/preview/shoot.mjs --spaces opened "space:Seed swaps" --click "Add 1 to Seed swaps" --tag logged
node scripts/preview/shoot.mjs --spaces unlisted "space:Crew km" /friends/groups
node scripts/preview/shoot.mjs --spaces unlisted,lookup-off /friends/groups /settings/spaces
node scripts/preview/shoot.mjs --spaces refused,own-challenge "space:Lap ladder" --absent Join --absent Invite
node scripts/preview/shoot.mjs --spaces unopenable /friends/groups /settings/spaces "group:Ferry crew" "group:Pier anglers"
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
  defines them: `trackerapp_levels` (as `sql/025` re-cuts it: entries once
  per tracker, day and `auto`, follows and likes once per subject, no
  self-referral; the named people carry their artboard level, Alex's is the
  sum over Alex's own indexed rows, which is exactly `deriveLeveling`, 4160,
  less the one like below), `trackerapp_challenge_leaderboard` (as `sql/025`
  rebuilds it: number, time and list, one participant record per challenge
  and DID, an allowlist only when it is an array, entries counted whatever
  their visibility, and `score`), `trackerapp_feed_entries` (`sql/025`: a
  public entry whose tracker is public or not indexed),
  `trackerapp_tracker_discovery` (public, not archived, `save_count` from the
  copies' `source_uri`) and `trackerapp_referrals` (`sql/025`: no
  self-referrals).
  Someone else's row the consumer wouldn't have indexed by `now` (its time
  plus the few seconds' lag) isn't there; Alex's own rows are indexed as the
  store holds them. It reads what supabase-js sends: `select` (columns,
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
- **The other hosts** (`socialNet.mjs`): the public Bluesky AppView answers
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
  view leaves that one like out (4,160, D16's figure, which the leaderboard
  reads), and this device's own count has it (4,162). You and Achievements
  show the higher of the two (`hooks/useLeveling.js#levelShown`), so every
  `--social` shot reads Level 9, 4,162 XP, 338 XP to 10, online as offline,
  where D16 draws 340 (see "Known gaps"). Without `--social` there is no like
  and You reads D16's 340. Nothing else of Alex's changes.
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
**Read every day** (a time board: its rows are in the view, which the app
doesn't read for time yet). Alex's notifications: likes and replies on the
Thursday and Saturday runs, the Thursday garden note and today's reading,
follows, the invite, the joins. The leaderboard: Jonas, Mira, Priya, Ana, then
Alex (4,160). Discovery: everyone's public trackers, most saved first (Jonas's
Run, 31). Alex has no referrals and is no supporter, so D16's level card reads as
drawn but for the like (Level 9, 338 XP to 10, the trade-off above; its other
figures and rows differ, see "Known gaps"); `--stripe supporter` adds Alex to
the supporters too.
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
| D12, DD5 | Read every day "17 of 18 days" | "10 of 18 days" | the base fixture: Alex reads on 10 of October's 18 days (`READING_DAYS_BEFORE` skips about a third of the days before this week; more reading days would move the 4160 XP that D16 and the checks pin) |
| D16 | Level 9, "340 XP to 10" | Level 9, "338 XP to 10" (4,162 XP), under `--social` | the fixture: Alex's like on Mira's Run is 2 XP that the levels view leaves out (4,160), and `hooks/useLeveling.js#levelShown` shows the higher of the view's total and this device's own count (4,162), online too. Without `--social`, 340 |
| D16 | "23 days checked in · only you see this" | "24 days checked in" | `utils/youSettings.js`: the longest current streak across your check-ins (the morning's 24, where D16 drew the evening's 23); "only you see this" left out on purpose (one privacy sentence per screen, the Show my streak row says it) |
| D16 | "12 badges" | "7 badges" | the badges this fixture earns (`BADGES` tested against the derived stats) |
| D16 | "Check-in times · 07:00 · 20:30" | "Check-ins · 3" | `utils/youSettings.js`: the row counts the check-ins (spec §10.9) |
| D16 | "Show my check-in streak · Only me" | "Show my streak on my profile · Off", with "Check-in records stay public." under it | `utils/youSettings.js` (D-10's words) |
| D16 | "Who can like and reply · People you follow" | the same, with "For new trackers" under it | `utils/youSettings.js#ENGAGEMENT_SCOPE`: the default only reaches new trackers (docs/MODERATION.md §2) |
| D16 | Settings ends at Your data | also Theme, Keyboard shortcuts, Notifications, All settings, Support the app, Invite friends, Sign out | `screens/you/You.jsx` (every settings row, data-map §6.12) |

`--social` combines with everything else (`--spaces`, `--variant`, `--all`).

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

## `--referrals <n>` (people who joined through your link)

Puts a `to.atpota.tracker.referral` record naming the fixture account in `n`
crowd accounts' repos (1 to 100, dated days back), which the fake AppView
indexes with the consumer's own mapper, so `trackerapp_referrals` counts `n`
for Alex. It implies `--social` (only the fake AppView answers the count). The
invites page then reads "4 people" and marks the ladder's steps Reached up to
where you are; the levels view adds 100 XP per person (`XP.referral`, the
weight `sql/025`'s levels view keeps), and the referral count reaches this
device's own count too (`useLeveling`), so You's level moves with it. The file name gains `-referrals-<n>`.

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
before anything is shot.

```
node scripts/preview/shoot.mjs --share Stretch /trackers --click "Mark Stretch done today" --wait 1200 --size both --theme both
node scripts/preview/shoot.mjs --share Run:goal log:Run --click "Log 5.9 km" --tag goal
```

## `--stripe <off|configured|supporter|error|hold>`

What `/api/stripe/status` says (without the flag it answers an empty success,
which the app reads as "unknown", as before): `off` (Stripe isn't set up: the
Support row goes), `configured` (no subscription: Monthly and Yearly),
`supporter` (an active monthly one: "Supporter", Manage), `error` (a 503: the
status didn't load, so the support sheet holds Monthly and Yearly back, reads
it again on opening and then says "Your supporter status didn’t load." with
Try again) or `hold` (no answer before the shot: the sheet says it is
checking). Checkout and the
billing portal are form POSTs; the fake BFF answers them 204, so the page
stays put, and `--verbose` prints the Stripe URL it would have opened.

```
node scripts/preview/shoot.mjs --stripe supporter /settings --full
node scripts/preview/shoot.mjs --stripe configured --verbose /settings --click "Support the app" --click Monthly --tag checkout
node scripts/preview/shoot.mjs --stripe error /settings --click "Support the app" --tag unknown
node scripts/preview/shoot.mjs --stripe hold /settings --click "Support the app" --tag checking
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

## `--bsky-profile`

Puts an `app.bsky.actor.profile` record (rkey `self`: "Alex Rivera", a bio,
no pictures) in the account's own repo, so first run's profile step offers
Use Bluesky and Import and edit; with `--social` the public profile carries
the same bio.

```
node scripts/preview/shoot.mjs --bsky-profile --variant first-run / --click Running --click Next --tag profile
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
`LOADERS`, plus `OverlayHost.jsx`'s log and report sheets and
`AppRoot.jsx`'s landing; `flags.mjs#lazyModuleUrls` reads them off the
source), into the page's own module map, so the app's `React.lazy()` finds
them there. Nothing renders differently for it. `--no-preload` shoots the
route error on purpose; `--preload` alone works online too. A module that
won't import is a note.

```
node scripts/preview/shoot.mjs --offline / /friends --social
node scripts/preview/shoot.mjs --offline --social /friends --click Like --tag queued   # "Offline · 1 change to sync"
node scripts/preview/shoot.mjs --offline /trackers --click "New tracker" --size desktop --tag new   # New tracker, offline
node scripts/preview/shoot.mjs --offline /trackers --click New --tag new                            # the same on a phone ("+ New")
node scripts/preview/shoot.mjs --offline --no-preload /trackers --click "New tracker" --size desktop --tag new-nopreload   # the route error
```

## `--cold` and `--first-load <fail|hold>` (P6.18)

A new device and its first load. `--cold` seeds no store snapshot
(`tracker-cache-v2-<did>`; one an earlier target's load wrote is removed
too), so the gate holds the boot screen until the first load against the fake
PDS lands (`app/gate.js`), then the app paints from what it read. On its own
the shots end as the default ones do (the file name gains `-cold`).

`--first-load` makes that first load go wrong, so the loading and the
failed-first-load states can be shot. It implies `--cold` (`--no-cold` keeps
the snapshot: a returning device whose load fails, `-warm` in the name; see
the paragraph on `-warm` below for what that shows):

- `fail`: the first `com.atproto.repo.listRecords` of each of the account's
  own collections answers 503 (`{ success: false, code: 'UpstreamFailure' }`,
  as the BFF relays a PDS that didn't answer), so the store's first load
  fails (`status: 'error'`, its entries read throws) and the gate opens on an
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
  the shot (and answered after it), so the first load never lands. The gate
  holds the boot screen (`data-app="booting"`, `data-screen="booting"`); the
  run accepts `ready` too, should the app draw its own loading shapes instead.
  The held reads don't count for the quiet wait. The preferences `getRecord`
  isn't held, so the fixture account's `onboardedAt` lands and the boot
  screen sits in the shell (`gate.js#bootChrome`); with `--variant first-run`
  (no preferences) it stays bare, though that run then reports that first run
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
`hooks/useOwnRecords`; your challenges also wait while a load folds in a set
of spaces the last whole load didn't merge, a window no flag holds open, so
`check-store` covers it): with `--social`, a challenge you haven't joined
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
node scripts/preview/shoot.mjs --first-load fail / --click Log --tag log            # the log sheet's picker
node scripts/preview/shoot.mjs --first-load hold / /profile --size both              # the boot screen, held
node scripts/preview/shoot.mjs --first-load fail --no-cold "/trackers/board?board=gone" \
  /profile/did:plc:preview7harness7fixturez/to.atpota.tracker.number/gone        # a link the snapshot lacks: didn't load, not gone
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

## `--resync` (a load with nothing moved reads nothing)

A step: it fires the browser's `online` event, which the tracker store
answers as it does a reconnect (flush, then load), and waits for the reads
to settle. Its note counts the times the account's repo head was asked for
(`com.atproto.sync.getLatestCommit` on the fake PDS) and the reads of the
public repo through the proxy. The first load at a launch has no head to
compare against, so the first `--resync` reads everything; a second one with
nothing written between reads nothing.

```
node scripts/preview/shoot.mjs / --resync --resync   # note: … 25 read(s); then … 0 read(s) of your public repo (its head hadn’t moved since the last whole read)
```

## `--appview <hold|error|empty>` and `--fail-writes <5xx|4xx>[:<collection>]` (P6.18)

The loading, error and syncing states, which a well-behaved fake never
reaches:

- `--appview hold` (implies `--social`): no AppView read is answered before
  the shot (they are let go after it, and the quiet wait doesn't count them),
  so the skeletons and `aria-busy` regions show. The app gives a read 15 s
  (`src/services/supabase.js#APPVIEW_TIMEOUT_MS`), then counts it failed: a
  shot whose steps hold one longer shows the failed state, not the loading
  one.
- `--appview error`: every AppView read answers 500 in PostgREST's shape, so a
  screen's failed-read path shows (Notifications: "Couldn't load your
  notifications", Try again; a screen that keeps what it shows keeps it).
- `--appview empty`: every read answers `[]` (counts 0), a freshly deployed
  AppView with nothing indexed ("Nothing here yet").
- `--fail-writes 5xx`: every PDS write through the fake BFF (`createRecord`,
  `putRecord`, `deleteRecord`, `applyWrites`, the space writes, and with
  `--spaces` `createSpace`, `updateSpace`, `deleteSpace`, `clearRecords`,
  `putMember` and `removeMember`: New group's steps, Add people, Delete what
  I wrote, Join; a `:<collection>` names only record writes) answers 503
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
node scripts/preview/shoot.mjs --social --fail-writes 5xx /friends --click Like --wait 1500   # "1 change to sync"
node scripts/preview/shoot.mjs --social --fail-writes 4xx:to.atpota.tracker.like /friends --click Like --wait 1500
```

## `--pds <error|hold>[:<who>]` (someone's server not answering)

The people's PDS (`socialNet.mjs`, the one host every repo a page reads
directly lives on) goes wrong, so the failed and loading states of a page
that reads someone else's records off their server can be shot: a tracker,
a check-in, a challenge, the Friends cards' check-in heads (a profile falls
back to its Bluesky profile). It needs the people's repos served, so `--social` or `--logged-out`
(and `--all`'s signed-out rows); the account's own reads through the fake
BFF are untouched, and so are the PLC directory, the public Bluesky API and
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

The file name gains `-pds-<mode>[-<who>]` after `-appview-<mode>`;
`--verbose` prints each read it failed or held.

```
node scripts/preview/shoot.mjs --logged-out detail:Mira/Run activity:Mira "challenge:100 km in November" --pds error --size both
node scripts/preview/shoot.mjs --logged-out detail:Mira/Run activity:Mira --pds hold                      # the loading shapes
node scripts/preview/shoot.mjs --social detail:Mira/Run /friends --pds error:mira                        # her server only; Ben's and yours load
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
node scripts/preview/shoot.mjs / --click Log --tag log --theme both --aria --focus-walk 40   # a sheet: its trap, the inert page behind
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
node scripts/preview/shoot.mjs /trackers --preload --motion 400,800,1300 --motion-rate 0.25 --click New --click "sel:label:has-text('A count')" --click Next   # into a flow, a step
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

**Check-ins.** The `to.atpota.tracker.checkins` singleton holds three:
`morning` (Meditate, Weight) and `evening` (Water, Stretch, Mood, Run,
Strength, Garden log, in that order), both `times` once a day, and
`mood-sample` (Mood, `random` three a day), **paused**, so it never asks for
Mood by day (D4's "Not rated yet"); Mood stays in the evening too. The
occurrence records (`to.atpota.tracker.checkin`, rkey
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
`haptics: false`; `progress.claimedLevel` is 99 so no level-up toast lands on
a shot; `profile` names Alex. No running clock. The whole account derives
**4160 XP**: Level 9, Committed, 340 XP to 10 (D16). Adding or removing a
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
| `first-run` | only `preferences` (no `onboardedAt`) and `progress`; the gate settles on `onboarding` | D0a, D0b |
| `legacy-extra` | plus the Cribbage scorecard and a running clock on Reading (Fiction, 42 minutes) | P6.4, P6.6 |
| `depth` | plus **Game night** (points, against Sam, a match in play) and **Darts** (cricket, against Jonas, a match in play), and three linked steps on Kitchen reno (to Run, to Meditate, and one whose tracker is gone). Combine with `legacy-extra` for the running clock | P6.5, P6.6 |
| `double-stop` | plus a double stop on today's Reading (one clock from 19:05, stopped on two devices at 19:40 and 19:52): the card on its page and the "stopped on two devices" toast | P6.4 |
| `journal` | Garden log's Tuesday entry gets a title ("Bean rows") and two photos, the 9th one photo (blob refs with alt text; the harness serves no bytes, so the journal shows the words in their place), the newest Strength row one photo (so History's delete asks first), plus **Sky**, a pick-a-word list (Clear, Cloudy, Rain, Fog, Frost) with a week of picks. Reach Sky with `--variant journal detail:Sky` | P6.7 |
| `dashboards` | two custom boards: **Weekly review** (Run weekly bars with the goal, Mood line, Water calendar, Reading time figure, Strength volume bars) and **Garden** (a Garden log calendar). Open one with `--variant dashboards "board:Weekly review"` (or `/trackers/board?board=<rkey>`) | P6.8 |
| `connected` | records from other apps in the repo (Bluesky posts, some with a link card, likes and follows; teal.fm plays with `artistName` and `playedTime`; the Bluesky profile, which the picker hides; and `xyz.statusphere.status`, an app it can't name), plus **Posts**, a number tracker counting the posts since it was connected 12 days ago, with the entries the sync writes, and **Links shared**, a count with nothing logged yet (its settings can connect it). Reach them with `--variant connected detail:Posts` and `detail:"Links shared"` | P6.9 |
| `no-trackers` | onboarded (`onboardedAt` set, so first run doesn't open) with nothing to track: no trackers, entries, folders, boards, challenges, joins, occurrences or clock. Deleting a tracker takes it out of every check-in, so the check-ins record stays with Morning, Evening and Mood each naming none (the check-in route reads "Nothing to ask in this check-in", Check-ins "No trackers"), and this device keeps its times. Follows, blocks, the profile and the singletons stay; with `connected`, so do the other apps' records | P6.18: Home's "Nothing to track yet", the log sheet's empty picker, Trackers' "No trackers yet" list and board |
| `all-archived` | every tracker archived (`archivedAt`, and `updatedAt` with it) a minute apart from 10 minutes before `now`, after their last entry at the default `--now` (the base fixture dates today's entries at set times whatever `--now` says, so at a morning `--now` some trackers are archived before entries later that day); the check-ins still name them, so none has anything to ask | P6.18: Home's "Every tracker is archived", the log sheet's empty picker, Trackers' archived section |
| `reminders-off` | this device's check-in settings say `remind: false` for every check-in (the app reads it as it reads the key absent); the records are the default ones | P6.18: no "This device will remind you" (the setup's privacy line reads "the times stay on this device") |
| `uncounted` | plus **Artists heard**, a number tracker connected 12 days ago to `fm.teal.alpha.feed.play`, counting the distinct `artistName`s, with nothing logged, and 4,100 teal.fm plays (ten a day over 410 days, twelve artists). A distinct count reads the whole collection, and a sync reads 40 pages of 100 (`connectionService#listForeignRecords`), so it stops with records left: the store can't tell which artists are new, writes nothing and notes `uncounted` (`useConnectionNote`). Reach it with `--variant uncounted "detail:Artists heard"` and `"settings:Artists heard/connection"`. It costs 41 reads of the fake PDS at each load | U8: the Counts row's "New ones aren't being counted", and its settings saying why |
| `undated` | plus **Night walks**, a number tracker connected 12 days ago to `run.strides.walk` (a walking app the picker can't name), counting each record on the day in its own `startedAt` ("The date it counts on"), with nothing logged, and 4,100 walks (one a night back over 4,100 nights, an old log the app imported, each written an hour after the walk began). A day from another field can't stop the read at the connected day, so the sync reads the whole collection, stops at 40 pages of 100 with records left, and, since a record not read could fall on any day, counts nothing and notes `undated` (`utils/connection.js#datedByKey`). Reach it with `--variant undated "detail:Night walks"` and `"settings:Night walks/connection"`; Home's ledger on a desktop (`/ --size desktop`) draws it too. It costs 41 reads of the fake PDS at each load | U8b: the row's "New ones aren't being counted", and its settings' "Leaving “The date it counts on” blank would work" |

`no-trackers` refuses `first-run`, `all-archived`, `evening:*`, `count`,
`legacy-extra`, `depth`, `double-stop`, `journal`, `dashboards`,
`uncounted` and `undated` (which add or answer trackers); `all-archived` refuses `first-run`, `no-trackers` and
`evening:*`. Everything else combines (`no-trackers,no-checkins`,
`all-archived,depth`, `reminders-off,evening:2`).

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
node scripts/preview/shoot.mjs --variant no-trackers / /trackers /trackers/board /check-in/evening --size both --theme both
node scripts/preview/shoot.mjs --variant no-trackers / --click Log --tag log          # the log sheet's empty picker
node scripts/preview/shoot.mjs --variant all-archived / /trackers --size both --theme both
node scripts/preview/shoot.mjs --variant reminders-off /check-ins/evening --full
```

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
- **No images.** Entry image blobs are not in the fixture; `getBlob` would
  have to be stubbed with real bytes. Avatar and banner are omitted from the
  profile record for the same reason.
- **A sign-in always succeeds.** The fake `/oauth/login` sends every handle
  straight back signed in as the fixture account, so a failed OAuth trip
  can't be driven; the backend sends one to the landing with `?error=<code>`,
  so shoot `--logged-out "/?error=access_denied"` for its words. A share
  link's `/s` (a Vercel function) can't be shot either: shoot the path it
  redirects to.
- **Some failures can't be shot.** A failed older page (Show older on the
  feeds, a profile's activity or Notifications: `--appview error` fails the
  first page too), a failing people search (the public Bluesky AppView's
  `searchActorsTypeahead`, which no flag fails), a Bluesky post held in
  flight (`--fail-writes` refuses one; nothing holds it), and a server that
  comes back: `--pds error` keeps the people's PDS down for the run, so Try
  again's recovery can't be shot. Check those by reading the code.
- **Dev server, not a production build.** Screens are rendered by `vite` in
  dev mode (no service worker, no minification). Layout is identical.
- `scripts/preview/out/` is git-ignored.
