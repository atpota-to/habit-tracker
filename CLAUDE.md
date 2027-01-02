# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project overview

**Ethogram** ([ethogram.app](https://ethogram.app)), a social habit / goal /
general-data tracker on the **AT Protocol**. The name (decision D-14) is
`APP_NAME` in `src/constants/app.js`, the one constant the manifest,
`index.html`, the share card, the share page and every screen read; the
backend's `client_name` (`backend/lib/config.js`) and iOS's `AppInfo.swift`
keep copies. `APP_STAGE` beside it ("Beta"; empty takes it away) is the tag
next to the name and the line in Settings' About, on the web only and never
part of the name (spec §7). "tracker" was the working title, and the code's own identifiers
(`trackerapp`, package names, storage keys) still use it. The lexicons were
`to.atpota.tracker.*` until 2026-12-27, and so were the iOS app's identities:
its bundle id is `app.ethogram`, its App Group `group.app.ethogram`, its URL
scheme `app.ethogram` and its products `app.ethogram.supporter.*`
(`backend/lib/appstore.js`). They begin as the lexicons do but are not
lexicons, so never find and replace `app.ethogram` blindly.
Users track data saved to their own PDS as custom `app.ethogram.*` lexicon
records; an AppView (Supabase + a firehose consumer; Status, "The index")
powers the social features
(follows, the feed, challenges, levels).

Tech: React 18 + Vite PWA frontend (this repo root), a confidential-OAuth **BFF
backend** (`backend/`), a **Jetstream consumer** (`jetstream-consumer/`),
Supabase, and a native **iOS app** (`ios/`, SwiftUI; Status, "The iOS app"). Patterns are adapted from the sibling apps `anisota` (frontend) and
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
- `docs/design/decisions.md`: product decisions D-1 to D-84 (there is no D-75), all
  decided but D-43's group size (D-36's, D-43's, D-45's, D-47's, D-48's,
  D-49's, D-51's, D-52's, D-53's, D-54's, D-55's, D-56's, D-57's, D-58's, D-59's, D-60's, D-61's, D-62's, D-63's, D-64's, D-65's, D-66's, D-67's, D-68's, D-69's, D-70's, D-71's, D-72's, D-73's, D-74's, D-76's, D-77's, D-78's, D-79's, D-80's, D-81's, D-82's, D-83's and D-84's numbered details are defaults). Ask the owner rather than guessing
  an undecided one.
- `docs/design/artboards/*.dc.html` and `png/`: the reference artboards.

The Multitrack UI (and before it GRAIN and the Observatory) was deleted in the
swap (plan P2.11, a hard swap with no users yet, D-7), and its design docs were
removed at P7.1; nothing in the code follows them. The shell lives under
`src/app/`, the screens under `src/screens/<area>/`, the primitives under
`src/ui/`.

## Repository layout

- `lexicons/`: the `app.ethogram.*` record schemas (the data model; source of
  truth), plus the two `"type": "space"` declarations (`…personal`, `…group`) for
  atproto Spaces, and `…entryPart`, the private part of a public form row, and
  `…folderPart`, an area's private part, and `…privateSettings` (D-50), all kept
  only in the personal space (P8.3, P8.4). A push to `main` that changes one
  publishes it (`.github/workflows/lexicons.yml`; `docs/SETUP.md` §7).
- `src/`: the React app (the full layout and its rules: `docs/design/architecture.md`).
  - `main.jsx`: boot (an invite's address and `?ref=` kept, the theme, the data router).
  - `app/`: the shell and app-wide behaviour. `AppRoot.jsx` (the global effects,
    then the gate, written on `<html data-app>`; `gate.js`), `routes.jsx` (the one
    route table) and `screens.jsx` (every screen lazy, the landing too, the others
    loaded ahead a few at a time once the first is up: `gate.js#screensAhead`),
    `Shell.jsx`,
    `FocusLayout.jsx` and `PublicLayout.jsx` (a public page signed out),
    `Screen.jsx` (`<main>`, the header), `RecordRoute.jsx` (the record
    permalinks: a tracker, a challenge, an entry or an area), `overlays.js` + `OverlayHost.jsx` (app-wide sheets; `openImportSheet`, a workout's import, P8.6; `openAccounts`, the Accounts sheet, P9.1; `openSupporter`, the sheet behind a supporter badge, D-47; `openPalette` and `openShortcuts`, Search and commands and its list of keys, `openNewArea` and `openNewBoard`, D-49; `openFeedbackForm`, Send feedback, D-61; `openInvite`, Invite friends, and `openReferral`, who invited you, D-78; `openAddSheet`, the sheet behind the tab bar's plus, D-76),
    `commands.js` (what a row of Search and commands or a tracker page's key
    does; imported only by lazy chunks, never the shell),
    `Composer.jsx` (the Bluesky composer), `bluesky.js` (`openOnBluesky`: what opens on
    Bluesky, in the app picked or through the list, D-72), `BootScreen.jsx` + `BootPlaces.jsx` (the
    loading screen in each page's own shape; `earlyReads.js`, the script `index.html`
    carries that begins a public page's first reads before the app's code is here;
    `splash.js`, the switch of the
    splash it is where nobody is known; `useBootReveal.js` its hand-off
    to the app after an update, or out of a splash that is showing),
    `RunningClock.jsx`, `SyncStatus.jsx`,
    `nav.js` (paths and the `open*` movers), `pageTransition.js` +
    `viewTransitions.js` (page and step transitions), `keyboard.js` (single
    keys, a chord and a sequence), `theme.js`, `visits.js` (counting
    visits with Vercel Web Analytics, D-52: Privacy, "Visits are counted"),
    `effects/` (one global effect per file).
  - `ui/`: presentational primitives (`tokens.css` light and dark, `base.css`,
    `README.md`; `BrandMark` and `brandMark.js`, the app's mark and its one
    drawing, D-42; `splash.js` and `splash.css`, the splash: that mark drawn
    so its parts move, as a string `index.html` carries, P7.8; `shell/` the
    TabBar, Sidebar and FocusBar; `ScrollFoot` and
    `scrollEdges.js`, the scroll edges: a bar's fade and a flow's arrow, a
    box's faded edges, spec §5; `DotLine`, words joined by a middle dot that
    wrap between their parts; `Presence`, a list's row arriving and
    leaving in view, spec §3.5; `DashedOutline` and `dashes.js`, the outline
    of something still to come, never a CSS `dashed` border, §10.60; `charts/`, with
    `RouteLine`, a workout's route as a line, P8.6, and the charts with an
    axis, D-51: `SeriesChart`, `LinesChart`, `MonthHeat`, `WeekdayBars`,
    `SparkPair`, `WeekGrid`; `gallery/`
    behind `ui-gallery.html`). Nothing in `ui/` imports from state, services or app
    (the dev-only gallery may import `app/theme.js`).
  - `screens/<area>/`: one folder per place or flow (Status says which; `area/`
    is an area's page, P8.4; `tracker/workout/` a workout's Import from a
    file, P8.6; `accounts/` the accounts on this device, P9.1; `library/` the
    book, film and coffee sheets and a library tracker's page parts, P10, P56; `palette/`
    Search and commands and the Keyboard shortcuts sheet, P24; `feedback/` the
    feedback board, P35; `news/` Updates, the news about the app, P42; `community/` the challenges the app hosts, P55; `bluesky/` the list of
    Bluesky apps and its setting, P46; `invite/` Invite friends, its card, and who
    invited a visitor, P52; `add/` the sheet behind the tab bar's plus, P50), and
    `shared/` for what several draw
    (`TrackerGlyph`, `MissingRecord`, `LoadNotice`, `RouteFigure`, `TilePicture`, `OrderList`, a
    list while its order is changed, `rowAction`, a tracker's row button built
    once for Home and Trackers, and `EmojiSheet` and `ColourSheet`, a tracker's two pickers, D-37).
  - `hooks/` (view hooks over the store), `services/` (PDS, AppView, Bluesky and
    BFF calls; `ownRepo.js`, your own public records read straight from your
    host; `theirEntries.js`, someone else's entries read whole the same way; `routeFiles.js` and `routeParse.worker.js`, the one Web Worker,
    reading GPX and FIT files for an import, P8.6; `catalogService.js` and
    `libraryService.js`, Bookhive's and Wikidata's search and another app's
    records, P10; `feedbackService.js`, the feedback board's records,
    userinput.app's, P35; `newsService.js`, the updates', standard.site's, P42;
    `linkIndex.js`, the public index of which records link to which, for that
    board and for a tracker that counts records naming you, D-69), `utils/` (pure models,
    most asserted by a check script; `keptPictures.js`, the page's side of the worker's
    picture cache; `chunkFiles.js`, a lazy chunk's file asked for again when it
    didn't come; `bskyPictures.js`,
    the sizes Bluesky's picture host gives; `briefMemory.js`, `headStart.js` and
    `earlyFetch.js`, a public page's reads
    begun early and someone's host remembered for five minutes; `repoRange.js`, a repo's
    proofs read; `blockMemory.js`, who blocked whom, kept for two minutes), `state/`
    (`trackerStore.js`, `outbox.js`, `outboxBatch.js`, which queued
    writes may go in one request, `deviceCopy.js`, this device's snapshot,
    `countedSources.js`, what was last counted from a connected
    tracker's source,
    `checkinDevice.js`, `spaceStore.js`,
    `libraryStore.js`, `limitsStore.js`, `feedbackStore.js`, `newsStore.js` (the updates, read), `newsWriter.js` (written), `communityStore.js` and small stores), `constants/` (`app.js` the name, `kinds.js`, `spaces.js`, `feedback.js`, `news.js`, `community.js`, `links.js`, the
    presets, `areaTemplates.js`, `emojis.js`, `trackerWords.js`, what a tracker's name means as an emoji, and `emojiColours.js`, a colour for each, D-77), `config/pdsHosts.js` (Create an
    account's hosts).
- `oauth-client-backend.js`: the frontend's BFF OAuth client (routes XRPC through `backend/`;
  a session per DID and the accounts this device has signed in with, P9.1).
- `api/`: the frontend project's own Vercel functions, all Edge: `og.js` (a
  link preview's card: a page's, a share link's, the app's own), `page.js`
  (the app's shell with a page's tags, for link readers) and `share.js`
  (served at `/s` by `vercel.json`, kept at the edge for a day; only for links
  made before 2027-01-01); `docs/OG.md`.
- `og/`: what those functions are made of, outside `api/` so it isn't deployed
  as functions and outside `src/` because the app never runs it: `read.js`
  (an address to its card, from public reads), `board.js` (the card's look),
  `tags.js` (a page's tags). Status, "Link previews".
- `public/`: the PWA PNGs (icons, maskable, apple-touch, the notification badge)
  and `favicon.svg` and `favicon.ico`, all written by `scripts/icons/render-icons.mjs` from the
  mark's one drawing (`src/ui/brandMark.js`, D-42), never edited by hand
  (browsers keep a tab icon by its address, so `index.html`'s links carry the
  drawing's hash, `vite.config.js#iconMark`), the address that vouches for
  the updates' publication (`.well-known/site.standard.publication/updates`,
  D-68), and
  the app's own parts of the service worker, which the build puts into `sw.js` ahead
  of Workbox's code (`vite.config.js#oneWorker`): `sw-push.js` (reminder pushes, and
  the message that lets a waiting build in), `sw-install.js` (an update's files six at
  a time) and `sw-pictures.js` (the public pictures this device has shown).
- `brand/`: the brand kit for use outside the app (the mark as icons and
  profile pictures, five banners; `README.md` says which file goes where),
  written by `scripts/brand/render-brand.mjs` from the same drawing and
  `scripts/brand/banners.mjs`. Nothing in the app reads it.
- `backend/`: the confidential OAuth client (`@atproto/oauth-client-node`), its own
  Vercel project: `api/oauth/*`, `api/client-metadata.js`, `api/jwks.js`,
  `api/spaces/read.js` (another member's space records) and `blob.js` (a photo in
  a space, D-50), `api/push/*` (check-in
  reminders), `api/moderation/report.js` (private reports) and
  `api/moderation/review.js` (a moderator's queue and actions, D-66), `api/stripe/*`
  and `api/appstore/*` (supporters through Stripe and the App Store),
  `api/admin/access.js` (who has full access without paying, for an admin; D-55)
  and, beside it, `groups.js` (Groups we host, D-70) and `usage.js` (how much the app
  is used, for an admin; D-71),
  `api/account/delete.js` (Delete account), `api/account/terms.js` and
  `api/account/email.js` (accepting the terms, the account's email choices),
  `api/email/*` (sending through Resend), `api/groups/*` (Atmosphere
  Groups); `lib/`; `scripts/` (the OAuth and VAPID key generators, the
  `check-*.mjs` scripts, and `account-tables.mjs`, every table and what a
  deleted account's rows become). A push to `main` that changes nothing that runs
  there isn't built (`scripts/skip-build.sh`), nor is the web app (`scripts/`'s
  own),
  so a changed environment variable goes live only with a Redeploy
  (`docs/SETUP.md` §3). Browsers keep a preflight's answer for two hours, so a new
  request header must be allowed here two hours before the app sends it.
- `jetstream-consumer/`: the firehose → Supabase worker (registry-driven,
  `src/collections.js`). Not Vercel: a server of the owner's, as `tracker-jetstream`.
  A push to `main` that touches it deploys it (`.github/workflows/consumer.yml`,
  `droplet/`; its `README.md`, "Deploy"): apply new SQL first, and don't edit it
  on the server.
- `group-host/`: how to run an Atmosphere Groups host of our own (Bluesky's
  group-host, pinned, on a droplet of its own at `groups.ethogram.app`, a
  group's address `<name>.ethogram.app`): the settings, the proxy, and the
  setup, upgrade and backup scripts. Installed 2026-12-31 on the droplet
  `ethogram-groups`, and where New group starts groups since then. This folder is the
  source: change a file here and send it, never on the droplet. Its
  `README.md` says where it stands, and the one rule it puts on everything
  else: nothing of ours sets a cookie for `.ethogram.app`. `names.cjs` is what a
  group there may not be called and `gate.cjs` holds every app to it (D-48),
  asking our backend first who may start one (D-73; Status,
  "Atmosphere Groups"); `census.sql` counts the people in each group for Groups we host (D-70).
- `mcp/`: an MCP server that reads and logs to your own repo directly (`whoami`,
  `list_trackers`, `get_entries`, `log`, `log_session`, `log_note`, `log_row`,
  `clear_day`, which takes every record of the day; number, time, list and dataset trackers; `log` and `log_row` take
  a `unit` on a measured tracker or column and convert it to the base, and
  `get_entries` reads base units, `src/units.js` a copy of `src/utils/units.js`;
  `list_trackers` marks a private dataset column `visibility: private` with
  `loggable: false` (an off-your-profile one `visibility: unlisted`), `log_row`
  refuses a private column before writing anything, and `get_entries` returns
  only the public entry and names private columns in `privateFields`,
  `src/privacy.js`; `list_trackers` reports a workout's `entryMode` and
  `sport` (D-28) and its `moving` column as `unit: s`, and
  `log_row` takes a workout's `moving` time in whole seconds, its `distance`
  and `elevation` with a `unit`; `get_entries` returns a workout row's public
  route as `route`, its polyline as stored, never a route kept in the
  private space, P8.6).
- `sql/`: Supabase migrations `001` to `041`: `001`/`002` the BFF session tables
  (required for auth), `010` onwards the AppView's tables and views (`016`
  supporters, `021` moderation, `022` time, `023` game, `025` units, `026`
  routes, `027` App Store supporters: `trackerapp_supporters` becomes a view;
  `028` Delete account's functions and the daily session sweep, `030` the
  groups Find a group lists, `031` 028's functions again, knowing 029 and
  030: after any re-run of `028`, run `031` again, then `032`)
  and the private tables only the backend touches (`021`'s reports, `024`'s
  push reminders, `025_oauth_scopes`' connected collections, `027`'s supporter
  entitlements and App Store tables, `028`'s accounts that are away, `029`'s
  group invites by push, `027_account_email`'s and `028_email_sending`'s
  account emails (two files that share a number with unrelated ones, as the
  two 025s do), `034`'s terms acceptances and the `withheld` mark on an
  account's email row; 034 also makes 031's `trackerapp_forget_private` and
  032's `trackerapp_account_dids` again: after any re-run of `028`, `031` or
  `032`, run `034` again). `032` is Bluesky follows and blocks, `033` the view the
  feeds read (one that adds a column to the entry table makes it again), `035`
  the levels view under D-46's scoring, `036` the public challenge board for every
  kind of challenge (D-57), `037` full access without paying
  (D-55; it makes 027's `trackerapp_supporters` and 028's
  `trackerapp_delete_account` again: after any re-run of `027_supporters_apple` or
  `028`, run `037` again), `038` what moderators hid (D-66,
  Status "Moderation": a private table, the read rules of sixteen index tables
  and the feeds' views made again, five new views, the challenge leaderboard
  closed to the app's key, and the schema `trackerapp_private`, which must
  never be exposed; applied 2027-01-02, and elsewhere to be applied only AFTER the
  backend and web app that know it are deployed; after a re-run of any older file its
  header names, run `038` again), `039` the challenge board again, for one
  won by the longest streak or by the weeks that count (D-67; before or after
  `038`, whose view over the board it puts back; after any re-run of `036`, run
  `039` again; applied 2027-01-02), `040` how much the app is used (D-71: two
  private tables and the one function that answers the admins' Usage page; it
  makes `038`'s `trackerapp_account_dids` and `trackerapp_forget_private` again:
  after any re-run of `028`, `031`, `032`, `034` or `038`, run `040` again;
  applied 2027-01-02), `041` who started which group on our own host and the day each
  log first reached the index (D-73; `trackerapp_group_room`; it makes `040`'s two
  functions of Delete account again: after any re-run of `028`, `031`, `032`, `034`,
  `038` or `040`, run `041` again; applied 2027-01-02, and elsewhere to be applied
  BEFORE the backend that reads it is deployed), `042` supporter status earned by
  inviting friends (D-78: a private table, the `invites` provider, and `041`'s two
  functions again: after any re-run of `028`, `031`, `032`, `034`, `038`, `040` or
  `041`, run `042` again; applied 2027-01-02), `043` what everyone in a challenge has
  added up, for one target reached together (D-81 §14: one function over `038`'s
  `…_challenge_standings`, never to be run again after an older file; applied
  2027-01-02). All objects live in a dedicated **`trackerapp` Postgres schema**
  (see Conventions); what is applied where: `docs/SETUP.md`.
- `scripts/`: `validate-lexicons.js`; the check scripts (`check-*.mjs`, under
  Commands); `leveling/` (`simulate.mjs`, a year under the scoring before
  D-46 and today's); `build-emojis.js`; `build-emoji-colours.mjs` (D-77); `skip-build.sh` (`vercel.json`'s
  `ignoreCommand`: no deployment for a push that leaves the web app as it was);
  `keep-files.mjs` (after the build, on Vercel: the files of earlier builds a
  deployment carries);
  `icons/` (`render-icons.mjs`, and `lib.mjs`: the
  tokens read from `tokens.css`, an SVG drawn to a PNG); `brand/`
  (`render-brand.mjs`, `banners.mjs`);
  `design/` (`check-tokens.mjs`, `check-selectors.mjs`, `check-field-zoom.mjs`, `check-controls.mjs`,
  `shoot-gallery.mjs`,
  `shoot-artboards.mjs`); `preview/`, the headless harness (`shoot.mjs` boots the
  app against a fake BFF and PDS with the artboards' sample account, `fixture.mjs`;
  `socialFixture.mjs`, `appview.mjs` and `socialNet.mjs` fake the AppView, Bluesky
  and other people's repos for `--social`; `serve-built.mjs` serves a production
  build with a file failing; its `README.md` has the rest).
- `docs/design/`: the design (Concept D): `spec.md` (binding), `architecture.md`,
  `data-map.md`, `plan.md` (build plan, checkboxes), `decisions.md`,
  `reminders.md` (web push), `companion-app.md` (the native companion app's
  design, planned, not built: D-28), `artboards/` (reference `.dc.html` +
  `png/` renders).
- `docs/`: `SETUP.md` deploy and config; `EMAIL.md` the terms step and the
  account's email address (D-40, D-41); `SPACES.md` atproto Spaces (private data);
  `MODERATION.md` reports, who can like and reply, blocks; `SUPPORTERS.md`;
  `OG.md` link previews (the cards and the page tags);
  `performance.md` speed (what was measured and done, the ranked list of what is
  left, what was tried and left alone); `tracker-framework*.md` the data model;
  `books-and-films.md` the study behind Books and films (D-31, built as
  P10: writing Bookhive's and Popfeed's records from a tracker);
  `FEEDBACK.md` the feedback board: its records, setting it up, moderating
  it (D-61);
  `COMMUNITY.md` community challenges, for whoever runs them (D-81);
  `UPDATES.md` the news about the app: its records, setting it up, writing
  one, and what nobody has seen working yet (D-68).
- `ios/`: the native iOS app (SwiftUI, iOS 27, Swift 6), built (Status,
  "The iOS app"). `project.yml` is the source of `Tracker.xcodeproj` (`cd ios
  && xcodegen generate`, then commit what it writes). `Packages/TrackerKit`
  is the core: `Model/`, `Util/` (the web's pure utils, ported), `Net/`,
  `Services/`, `Store/`, `DesignTokens/`, with the `TrackerIntents` (App
  Intents) and `TrackerIntelligence` (Foundation Models) targets beside it.
  `Tracker/` is the app (`App/`, `DesignSystem/`, `Platform/`, `Screens/`,
  `Resources/`), `TrackerWidgets/` the widgets, three controls and the Live
  Activity, `TrackerGlance/` the widgets' views (in the app's Debug build
  too, so its tests can draw them), `TrackerTests/` and `TrackerUITests/`
  its tests, `Config/` the xcconfigs, Info.plists, entitlements and the
  StoreKit file, and `Tools/` the Node scripts that make its fixtures,
  tokens and icons from this repo's JS (`README.md` there; their outputs
  are committed) with `check-release.mjs`.
  Only TrackerKit builds on Linux, so a session with no Mac tests the core
  and can only parse the app (`swiftc -frontend -parse`): say so plainly in
  the report and the session log.
- `docs/ios/`: `README.md` (start here: the status, what to do first on a
  Mac, the owner's list, how to build, test and shoot it, the build plan,
  the session log), `port/00-conventions.md` (binding over the other specs:
  the rulings C-1 on, the owner's questions I-1 on) and `port/01` to `27`
  (the data layer `01` to `09`, the design system `10`, the screens `11` to
  `13`, Books and films `14`, HealthKit `20`, App Intents and Siri `21`,
  Foundation Models `22`, Xcode `23`, StoreKit supporters `24`, the Health
  opt-in `25`, how far back Apple Health fills a tracker in `26`, Bluesky
  follows and blocks `27`),
  `app-review.md` (review notes, the privacy label, the release build),
  `web-faults.md` (the web's faults found on the way: what is open, what
  was mended) and `claude-md-words.md` (words the iOS sessions proposed
  for this file; not all applied). The app reuses the BFF, lexicons and
  AppView except two server changes, both built (the native sign-in
  redirect, App Store supporters). The specs follow the web at `d56a583`
  with each later change carried in by name (00's Web baseline). A web
  change that alters behaviour or copy a spec quotes is carried into that
  spec, then the Swift, then the exporters are run again.

## Commands

- `npm run dev`: the Vite dev server (:3000); `/ui-gallery.html` shows every
  primitive. `npm run build`: the production build (the gallery is not
  included); `npm run preview` serves it.
- `npm run lint:lexicons`: sanity-check the lexicon JSON (record lexicons and the
  two space declarations; a field of a type atproto hasn't got, `float` above all, fails it). `npm run build:emojis` regenerates
  `src/constants/emojis.js` after bumping its data packages; then `node
  scripts/build-emoji-colours.mjs`, whose colours go by its order.
- Check scripts, `node scripts/<name>.mjs`, each asserting pure models (run the
  ones covering what you touched): check-ins `check-checkin`, `check-checkin-flow`,
  `check-checkin-setup`, `check-reminders`, `check-home` (also Home with
  trackers and none to log day by day); the sheet behind the plus
  `check-add-sheet` (`utils/addSheet.js`: which trackers are tiles and in what
  order, what a press on each does against `oneTap.js`, its mark and name, the
  words of a log, what Undo writes, what can be started); trackers
  `check-trackers`, `check-tracker-form`, `check-tracker-models` (also the
  store bundled for a workout's clone, Duplicate, create and its `entryMode`
  lock, and a workout's XP; a workout's routes setting through create,
  update, Duplicate, Track this too and a clone; picking how a tile is drawn),
  `check-tile-views` (`utils/tileViews.js`: which goals start as their
  progress, its figures against the page's head, what each kind of tracker
  offers and draws, a pick that can't be drawn, the lexicons' words; and
  `utils/timesGoal.js`, a yes or no to do so many times a week, a month or a
  year: its count, slots and words, the same on every screen that says it, D-74),
  `check-tile-order` (`utils/trackerOrder.js` and `tileDrag.js`, D-80: what a move
  on the board writes, which groups follow it, and where a tile held over the grid
  would land; what the store writes in each kind of group is in
  `check-tracker-models`),
  `check-goal-pace` (pace
  toward a goal: which goals take a date, the plan, behind and At this
  rate, the rate words, checkpoints (missed, undated goals, their marks),
  counting from the start, Start again, the head and the page's sections,
  the few words on other surfaces, the form's Counts, By when and
  checkpoints, their blockers, the goal words, the challenge's pace, the
  lexicon's `#checkpoint` and `countFrom`; Counts' This year: the goal one
  pick writes, what is read back and in which year, what leaving it puts
  back), `check-timeprojgame` (time, projects, games),
  `check-journalboard` (journals, boards), `check-links` (a tracker that counts
  records naming you, D-69, `utils/linkSources.js` and the reads over a fake index:
  a record's day from its key, what is left out and never offered, a short page, a
  read that stops, its words in the form, on a page and in a challenge),
  `check-connection` (also the proof that a source hasn't
  changed, a mark of the counting code that holds `COUNTED_AS`, a condition with more
  than one value, and which publications count, D-79, `utils/publications.js`), `check-glyphs` (a
  tracker's emoji and colour: its own emoji, the stand-in's
  order, a hex colour, a caller's kind never changing a tracker's mark, the
  pickers' words and rules in `utils/pickers.js`), `check-tracker-mark` (a new
  tracker's emoji and colour from its name, D-77: the word list, names as people
  write them, a colour for every emoji, whose pick wins, first run's typed ideas);
  people `check-friends` (a card per sitting, a line for each log and a yes said
  twice, an automatic figure at the time it was counted; also your own rows in the feed yielding to the
  store, what was deleted here, and a list's rows arriving and leaving,
  `utils/listPresence.js`; also when All stands in for Following, D-65),
  `check-group-names` (what a group may not be called under our domain, and what an
  admin of ours may, D-83; the gate's calls and limit, the backend's copy, the Caddyfile's and
  `env.example`'s lists; and the gate asking who may start one, D-73: every way
  onto the host, a forged token, a hang-up, several at once, a server that is down), `check-group-census` (Groups we host, D-70:
  `group-host/census.sql` over the tables of the release pinned
  (`scripts/fixtures/group-host/`, to be written again when
  `GROUP_HOST_VERSION` moves), nobody in its answer, the gate's key, the
  backend's list and endpoint, the page's words, who has its row, the settings
  that must agree, the policy's line), `check-groups` (its dates are en-GB's; a challenge's window inside one
  month runs again in processes started in en-US, ja-JP and fa-IR; one won on
  days or weeks, who won, and Do it again, D-67),
  `check-challenge-board` (the public board, `sql/036` and `sql/039` in PGlite,
  against the app's own figures for every kind of challenge; says when it is
  skipped),
  `check-spaces` (also the space declarations' parity with
  `SPACE_COLLECTIONS`, the bundle's part reads and the store's split writes end
  to end, a form row's part and an area's folder part both; also an import's
  route split, the route backstop, an import never deleting a part blind; a
  part whose entry is gone kept, deleteRow never blind, the drain's order,
  a part op's versions and a refused write's decision (one that may have
  landed too), no part written blind after a refusal, the area sweep, each
  probe that once lost a value by name),
  `check-private-space` (what else the private space keeps, D-50: settings and set
  times moved and joined, private check-ins, the clock, boards, photos, and nothing
  moved where the sign-in can't keep it),
  `check-moderation` (reports, who can like and reply, blocks; and the
  moderator's side, D-66: `utils/moderator.js`'s rules and words, parity with
  the report sheet and the backend's endpoint, what a page asks the index
  and never asks, the five-minute memory of an index without `sql/038`, the
  harness's fakes held to `sql/038`), `check-bsky-graph` (your Bluesky follows and blocks
  counted here, D-36: the model, the store and the feeds over fakes, parity
  with the consumer's `graphCols`, and that only XP, the export and Delete
  account read the store's own `follows` and `blocks`),
  `check-sharing`, `check-referrals` (and supporters; the invite a device keeps and
  where being invited is said), `check-invites` (`utils/invites.js`, `inviteTargets.js`,
  `inviteLink.js`, D-78: an invite's address, what one can be to, what bringing
  friends earns in every state and its words, the store's reading, who is asked and
  when), `check-you` (You,
  settings, achievements; Your data's routes and the MCP's `get_entries`
  route),
  `check-account-deletion` (Delete account: every collection, storage key and
  space type in the lists a deletion goes by, its words, and whole runs
  against a fake host stopped at every step), `check-health-data` (which
  trackers are about health, D-35), `check-presets` (the ideas, D-60: a goal
  for the year on a run of days, `utils/yearGoal.js` and `presetGoal.js`,
  every preset built on two days in both unit systems, a chip's second line,
  `utils/presetNotes.js`, the line under a pick and a kind's ideas,
  `trackerForm.js#ideaLine` and `ideasForKind`, each group's `starter`),
  `check-social-models`, `check-leveling` (levels and XP: every kind of
  streak and the longest there has been, your total against the server's,
  private spaces, the level toast, what was reached, the badges, what a
  check-in earned, and the device's count against the real
  SQL view over the made-up people in `scripts/leveling/people.mjs`; that
  last needs PGlite and says when it is skipped), `check-reached` (what is
  written down as a goal, a checkpoint or a project is reached, and what
  isn't); the shell `check-shell` (nav, gate, overlays, keyboard,
  the update gate and `index.html`'s copy of its check; a launch on the
  saved session with its check still out, and what waits for it; the splash: its markup
  from the mark's drawing,
  `index.html`'s copy of its pre-paint script and that script over fake
  storage, its switch; which screens load ahead and for whom; a failed chunk's
  reload; a lazy chunk's stylesheet that failed asked for again past what the
  browser kept, and no screen taken while one is missing, `utils/chunkFiles.js`; a sheet's fill under the iOS keyboard; a toast's press and
  swipe, `utils/toastSwipe.js`; the sign-in's
  identity lookup words, the accounts model and
  the client's several accounts against a fake backend; a chord and a
  sequence in the key layer, the palette's overlays, the places the keys go
  to), `check-palette` (Search and commands and the keys as data,
  `utils/palette.js` and `utils/shortcuts.js`: what is listed before a search
  and on a tracker's page, what a search finds and in which order, people
  only when asked, nothing destructive, every key listed once and each
  place's key going to a path), `check-welcome` (landing and its board pressed, `utils/landingPlay.js`, the landing's second line and What else it does, `utils/landingFeatures.js`, first run, its areas, an emoji for every idea, a pick kept in a private space, who can see each check-in it makes and Books’ reason); units `check-units`
  (units, figures, how precise a measured one is, and their MCP, consumer and SQL copies; also that a
  memo wording figures or times names `useReader()`); times of day `check-time-format`
  (`utils/timeOfDay.js`: the words both ways, the device's zone, every surface that prints one, the
  setting, a CSV still 24-hour, and no other file wording a time); metrics
  `check-metrics` (a tracker's metrics: windows, targets, pace and speed, the
  lexicon's `#metric`); private fields `check-private-fields` (a form
  column's visibility, the split into an entry and its private part, the
  owner's join, what each audience reads, a metric's and a total's most
  private input); areas `check-areas` (which folders are areas, the
  private part and its join, the split, what Add offers, the templates and
  first run's areas); workouts `check-workouts` (the sports and their words,
  the workout columns, moving time, a pace per sport, a row's figure, the
  default metrics, the lexicon's `entryMode` and `sport`, the workout
  presets and the Running and Cycling areas, a plain form untouched); routes
  `check-routes` (the encoded polyline, simplify, the trim measured on the
  decoded line against the original track, bad fixes at either end against
  the true door, the stored route, the OG card's coarse line, the
  drawing's projection, the GPX and FIT readers (`routeParse.js`, and the
  split from `route.js`) and a workout's summary, the import's source id
  and rkey, a workout's routes setting and its imported row); the import
  sheet `check-workout-import`
  (`utils/workoutImport.js`: what the sheet lists, newest first, Already
  here, Already in another tracker, Also in another file, the sport's
  line, the unreadable lines and a file too big for the page, what it writes,
  the route as the tracker's routes say; and `services/routeFiles.js` on its
  main-thread path, no point in what comes back); books and films
  `check-library` (`utils/library.js`: the records each save writes and the
  fields it keeps, a film's log, review and list items, the counts, the
  head's, row's and tile's words, the one tap, New tracker's two kinds);
  coffee `check-coffee` (`utils/coffee.js`, `coffeeEdit.js`, D-82: which trackers
  are Coffee, the page's rows, what a new brew starts from, what stops a save,
  every write against Arabica's fields and limits, and a field nobody changed kept
  as it was stored);
  the terms step and the account's email `check-terms` (`utils/terms.js`:
  when the terms are due, the words of the step, its newsletter tick only
  where an address is held; the two email sheets' words; the gate's order;
  the client's `acceptTerms` against a fake backend; no address ever in the
  cached profile; the email rows on Settings alone, asking `mayWrite`; the
  policy's lines); the free limits
  `check-limits` (`utils/limits.js`: what counts, what stays in use, the 30
  days, unknown answers, the words; and the store over a fake host: what it
  refuses, what it never does); Support the app `check-support`
  (`utils/supportPitch.js`, D-47: which plans are offered, a button for
  each and which is the primary, an amount in words, "$5" in every locale,
  the yearly saving, the line under the buttons, the plans never a list in
  the part of the sheet that scrolls, the trackers and boards in use, the card's
  line, who is shown the card and who the row, the words of a supporter
  badge's sheet, "no ads" never up front or among what support gives, the
  privacy policy still making the promise; the service and the hook keeping
  the prices through a failed read; the harness's `--prices`); people with full
  access `check-full-access` (`utils/fullAccess.js`, D-55: what an answer reads
  as, the order, the only admin, the words; what the Support sheet, its row, your
  badge and the limits say to someone who doesn't pay; the service and the hook
  over a fake backend, a failed read never an empty list; the row an admin's and
  the Admin page's alone); how much the app is used `check-usage` (`utils/usage.js`,
  D-71: the server's answer read, a period with nothing in it against one from
  before it was counted, the tiles, a measure's page and its chart, who logged the
  most, every word; the service and the hook over a fake backend; the one Admin row
  and who sees what behind it); trackers
  suggested from the account's
  other apps `check-app-suggestions` (`utils/appSuggestions.js`: the
  catalogue, a suggestion by the dates inside the records, teal.fm's two
  collections and Rocksky as one, what is already tracked, the words, how
  far back each starts, first run's index and seeding, New tracker's draft,
  the policy's line; the store's part import and `readOtherApps` are in
  `check-sync`); trends and Insights `check-insights` (`utils/trend.js`,
  `insights.js` and `challengeLines.js`, every expectation worked by hand,
  under Europe/London: what each kind of tracker's trend counts and what a
  viewer's never reads, a day's totals, the ranges, the chart's buckets,
  axis and goal line, the picked bar's words, the weekdays, the shaded
  month; Insights' period against the one before up to the same day, the
  scopes, the three figures, What changed and its words, Your week and no
  fullest day from under three weeks; a challenge's lines, a member's days
  from the device and from the
  index, the pace notes agreeing with the head's pace, a longest streak's
  lines, the grid of weeks or months, a group's week together);
  link previews `check-link-previews` (`utils/pagePreview.js`, `og/` and the
  two functions over the harness's fakes, in UTC and en-US: which address
  gets which card, the cards' words, every private or off-profile thing
  getting the app's own card byte for byte, the hosts that may be asked and
  the limits on a read, a failed read never read as none, the page tags and
  their escaping, `vercel.json`'s rule against real `User-Agent` strings, a missing
  `/assets/` file never answered with the app's page,
  `og/board.js`'s colours against `tokens.css`, a face asked for as a JPEG
  where Bluesky's picture host would answer a WebP, a drawn card with no
  ink past a box's edge when its words are handles and tags, the faces'
  widths against the font files; the feedback board's top and one piece of it
  over the harness's board: a stranger's hide counting for nothing, a
  moderator's host down);
  the harness's fakes `check-preview-social`; the store and its outbox end
  to end `check-sync` (the queue, sending again, a connected source read once or not at
  all, how the account is read, this
  device's snapshot with the page ended at every write, connections, the clock,
  posting; its cases shared between four processes, about 40 s); the build
  `check-build` (it makes real builds, about 50 s: which pushes make a
  deployment, an edit to one screen changing three files, one to the page's stylesheet
  too, no file with its name and other bytes, every precached file
  with a revision or a hash in its name, the files of a visitor's first screen asked
  for early, the words the built loader fails with when a stylesheet doesn't come,
  which `utils/chunkFiles.js` reads, the files of earlier builds a deployment carries
  and every way they can come back spoiled, and the built worker run over a pretend
  browser: an update's files, every bad answer, the pictures it keeps); a page opened by its address `check-page-reads`
  (what is asked beside the record and taken once, a remembered host never believed
  over the directory, `index.html`'s copy of the early reads' script and what it may
  ask for); what a counted visit sends `check-visits` (`utils/visits.js`
  over the real route table: an address as the kind of page, nothing of the
  address itself, no query, a query's change not a second visit, whatever
  can't be worked out not sent; `app/visits.js` only at the app's own
  address, the one file that touches Vercel's analytics; the pages' referrer
  rule; the policy's lines); numbers `check-whole-numbers` (no fraction, and nothing past 2^53, in what the app
  writes: `utils/scale.js#numberFault`, fractions typed into every form that builds a
  record, and the lexicon lint over altered copies); the feedback board `check-feedback`
  (`utils/feedback.js`: every record it builds against userinput.app's lexicons, copies
  in `scripts/fixtures/userinput/`; who moderates and whose status, pin, hide and lock
  count; the board's and a thread's views; the words; and the store over the harness's
  fake hosts: a stranger's status counting for nothing, a vote put back when it didn't
  save, what only a moderator or the owner may write, a failed read never an empty
  board, nothing read or written signed out or for an account being deleted; which
  files must not import any of it); the Bluesky apps `check-bsky-apps`
  (`utils/bskyApps.js` and `bskyLinks.js`, D-72: each app on the list against
  `@aturi.to/waypoints`, its name, mark and its three addresses; the pick and what reads as
  Ask each time; every word; a draft as another app gets it; which files may load the
  package, and no `bsky.app` page address written anywhere else); community challenges `check-community`
  (`utils/community.js`, `communityView.js`, D-81: which challenges are one, their rows in
  Notifications, the page and its words, what Friends and Groups offer, what makes one, the
  address and its card, the store over a fake host, what the app's first file may load); the updates about the app `check-news`
  (`utils/news.js`, `newsEdit.js`, `markdown.js`: every record they build against
  standard.site's lexicons, copies in `scripts/fixtures/standard/`; which records are
  updates and whose notifications they are; the Markdown, no HTML and no unsafe link out
  of it; every word of the screens used; the store and its writes over a fake host, always
  in the app's own account; `oauthClient.agentFor`; the address that vouches for them; which
  files may import what); and `check-names` (every name the
  app's code uses is declared, as written and as the build compiles it for its
  browsers: the dev server and the harness never show a missing one).
  Plus `scripts/design/check-tokens.mjs` (contrast in both themes, the same
  pairs over a sweep of 7,102 custom colours, a tint and a solid that show
  against the page, `customColor.js`'s copy of the neutrals, no hex outside
  `src/ui/tokens.css`, no legacy imports), `scripts/design/check-selectors.mjs`
  (no `:has()` rule whose last part names nothing, which restyles the whole page
  at nearly every tap: put the state on the element as a class),
  `scripts/design/check-field-zoom.mjs` (no field under 16px on a phone,
  where iOS Safari would zoom the page in when it takes focus, spec §8: every
  `<input>`, `<textarea>` and `<select>` and the rules that size it; run it
  after adding a field or changing one's size),
  `scripts/design/check-controls.mjs`
  (keyboard, focus and targets in the gallery; a sheet's fill under a
  simulated iOS keyboard) and `cd backend && npm run check`
  (`check-hosts`, the public hosts it may ask; `check-push`, the reminder
  schedule; `check-native-auth`, the native app's sign-in redirect;
  `check-refresh-lock`, when a token read takes the account's lock, over the real
  OAuth library; `check-session`, `/oauth/session`'s reads and the preflight's
  two hours; `check-skip-build`, when Vercel may skip a push;
  `check-appstore`, App Store supporters; `check-invites`, support earned by
  inviting friends, `sql/042` run for real; `check-access`, full access without
  paying, `sql/037` run for real; `check-usage`, `sql/040` run for real (what an open
  counts, every figure, who may ask) and its endpoint; `check-account-delete` and
  `check-account-sql`, Delete account; `check-account-terms`, accepting
  the terms, the `ENABLE_EMAIL` switch and its ladder, the address kept at
  sign-in and `withheld`; `check-moderation`, a moderator's endpoint over
  fakes, and `check-moderation-sql`, `sql/038` itself in PGlite: the read
  rules table by table, what points at what, the views, the probe, acting
  and undoing, and that everything the app's key can read is accounted for;
  `check-group-room`, who may start a group on our own host, `sql/041` run for
  real; `check-spaces` and `check-groups`).
  The sign-in's scopes, the email endpoints and the sending (the digest
  leaving out what moderators took down):
  `node scripts/check-oauth-scopes.mjs`.
- `node scripts/preview/shoot.mjs / /friends --size both --theme both`: screenshot
  routes with fixture data. `--all` shoots every route and checks each lands on
  its screen key (with a `--variant` that adds records, every row with it;
  `first-run`, `no-trackers` and `no-checkins` are refused). Shortcuts look
  records up (`detail:Run`, `detail:Ride`, `settings:Run/goal`,
  `checkin:evening`, `person:Mira`, `person:Greta` (on Bluesky, never here:
  D-56), `board:<title>`,
  `space:Rowan/Crew km`, `challenge:Easy rides`, `detail:Mira/Swim`,
  `area:<Name>` an area's page, as `area:Body`); steps run in order (`--click`,
  which presses a choice card such as `A workout` or `Run` by its own name
  through its label, `--type`, `--press`, `--goto <path>` without a reload,
  `--swipe "<css>=<dx>,<dy>"`, a touch drag (a toast swiped away),
  `--drag "<css>=<dx>,<dy>[,hold]"`, something held, carried and let go (a tile of the
  board after `--click Edit`; `hold` shoots it in the air),
  `--absent`, `--upload <file>[,<file>…]`, which puts files on a file input,
  the import sheet's, or `fixture:<name>`, a sample from
  `scripts/preview/fixtures/` built for the run's `--now`: `run-morning.gpx`,
  `run-archive.gpx`, `rides.fit`, `broken.gpx`). `--all` takes `--spaces`
  and `--spaces off` (every row with the space fakes on or said off, the
  space's own rows keeping them on, the first-run row as it is):
  `--all --variant routes --spaces` and `--all --variant routes --spaces off`.
  States: `--now <iso>`, `--variant` (`evening:<k>`, `first-run`, `no-checkins`,
  `no-trackers`, `only:<names>` (the account keeps only the trackers named,
  joined by `+`, and their entries, as `library,only:Books`: Home with none
  to log day by day; an unknown name fails the run, and `--all` refuses it),
  `double-stop`, `journal`, `dashboards`, `connected`, `sittings` (with
  `--social`: Jonas's Book ticked twice, the second by another app, and two
  Guitar sessions in one sitting; `person:Jonas/check-ins`),
  `measured`, `metrics`, `colours` (seven trackers in colours of their own,
  a near-white and a near-black among them, and one with no emoji; D-37),
  `tiles` (each picture of D-58 on a tracker that doesn't start with it; with
  `pace`, Books, Films and Sketchbook too),
  `times` (five yes or nos to do so many times a week or a month, D-74:
  `"detail:Out without my phone"`, none of 4 yet),
  `private-fields` (brings metrics; needs `--spaces` or
  `--spaces off`), `areas` (with `--spaces`, Body's private part also lists
  Resting pulse; `--spaces off`, only the snapshot holds it), `workouts`
  (Running, Cycling and Pool swims, three workouts; the evening check-in
  asks Running last; `detail:Running`), `routes` (brings workouts: Running's
  routes Public, five imported runs with their trimmed routes; Cycling's in
  A private space, three imported rides whose routes are only in their
  parts with `--spaces`, and nowhere with `--spaces off` or neither; with
  `--social` Mira's public Running route on the Friends feed), `pace`
  (Books and Sketchbook, goals with a date and checkpoints, `detail:Books`,
  `settings:Books/goal`; Autumn kilometres counting up to 100 km, its pace
  on the challenge and Home), `library` (Books and Films over a Bookhive
  shelf and a Popfeed diary, the catalogue searches faked; `detail:Books`,
  `detail:Films`; not with `pace`, whose Books and Films share the names),
  `coffee` (five weeks of brews, bags and gear in Arabica; `detail:Coffee`),
  `coffee-new` (its first day: nothing kept, and a sign-in that has to allow it),
  `bluesky` (with `--social`: the account counts its Bluesky follows and
  blocks here; with `first-run`, the profile step offers them),
  `no-follows` (with `--social`: it follows nobody here, and on Bluesky only
  someone who isn't here: Friends opens on All and says so, D-56, D-65),
  `other-apps` (teal.fm plays, a Bookhive shelf, a Popfeed diary and Semble
  cards in the repo with no tracker counting them: with `first-run`, From
  your other apps; `/trackers/new/details?kind=auto`), `followers` (New followers, counted from
  the fake index every run has, D-69; `"detail:New followers"`), `publications` (Articles
  published over five publications, one of them picked and one in Jonas's account, whose
  name needs `--social`; `"settings:Articles published/connection"`, D-79), `streaks` (with
  `--social`: Move three days a week, under way, and Three weeks of
  stretching, ended; Sam's Ten days a month to join; with `--spaces`, Morning
  run crew's two; D-67), …; `first-run` with
  `--spaces` is a new account with no space yet, whose last step offers A
  private space and whose Finish makes it),
  `--units metric|imperial` (the account's system; `device:<s>` for the device
  alone), `--time-format 12h|24h` (the account's pick; without it 12-hour, D-64),
  `--logged-out` (the landing, the sign-in, and the public pages read only as a
  visitor: `public-<name>` shots, any write a failure; Sign in, a handle,
  Enter and Continue at bsky.social as steps make the round trip), `--accounts`
  (more accounts on this device: Mira signed in, Jonas signed out; the
  Accounts sheet, Welcome back signed out, a switch), `--booting`, `--updating` (a new build
  installing behind the boot screen; `--updating reload` lets it take
  control: the reload and the boot screen giving way to the app, with
  `--motion` the reveal's frames), `--spaces` (`--spaces off`: a device
  where spaces don't work, no parts in the snapshot; `--spaces early`: a sign-in
  that may not keep D-50's collections yet), `--social` (a
  fake AppView; `--appview hold|error|empty|quiet`, the last with nothing from
  the people you follow in five days, `--unread`, `--referrals <n>`),
  `--pds error|hold[:<who>|:<method>|:<who>/<method>]` (someone's PDS failing,
  or one read: `hold:alex/listRecords` holds a page's entries while its record
  answers), `--referral <who>[:app|challenge|group]` (someone who came by an invite; `nobody`
  a handle that leads nowhere), `--invites <counted>[/<joined>]` (what bringing friends
  earns, D-78; brings `--social`), `--share`,
  `--stripe` (`anisota`, `granted` and `anisota-ended` for someone who doesn't
  pay), `--access list|alone|denied|fail` (an admin's list of people with full
  access, D-55), `--hosted-groups list|crowd|stale|unset|nocount|none|denied|fail`
  (Groups we host, D-70; brings `--groups`, and an admin unless `--moderator`),
  `--usage year|new|off|denied|fail` (how much the app is used, D-71;
  `/settings/admin`, `/settings/admin/usage/logs`; brings `--access list`), `--limits <trackers>[/<boards>]` (the free limits, D-43),
  `--prices usd|cents|jpy|monthly|failed|none` (what the plans cost in that
  answer, D-47: made-up figures, the real ones are Stripe's), `--pictures`
  (faces and covers as flat colours; an address the real servers wouldn't
  answer fails the run),
  `--links error|none` (the public index of links failing, or knowing of nothing,
  D-69; every run has the fake),
  `--feedback [open|moderator|owner|setup|closed|empty|ask|partial|error]`
  (the feedback board over fake hosts, D-61; `/feedback`, `feedback:clock`),
  `--community [open|switch|host|empty|error]` (the challenges the app hosts, over a fake host,
  D-81; `/community`, `community:outside`; `--social` for their boards),
  `--news [open|writer|switch|owner|setup|ask|empty|error]` (the updates about the
  app over a fake host, D-68; `/updates`, `news:files`, `edit-news:files`; `--social`
  for a signer's name),
  `--report`, `--moderator` (the account is a moderator, D-66: the menus'
  items, `/settings/moderation` with sample reports; brings `--social`) and
  `--moderated <marks>` (what a moderator did before the page opened:
  `stop:Jonas`, `limit:Sam`, `hide:detail:Mira/Run`, `hide:activity:Mira`,
  `hide:challenge:<Name>`, comma separated; alone, the viewer is anyone
  else), `--terms accepted|due|fail` (the step that asks
  an account to accept the terms; without it nobody is asked), `--email
  kept|news|unconfirmed|none|fail` (a backend that keeps addresses:
  Settings' two email rows, the terms step's newsletter tick), `--offline` (implies `--preload`), `--ahead`
  (with steps: the app loads its other screens ahead, as a launch does), `--cold`,
  `--first-load fail|hold`, `--fail-writes 5xx|4xx[:<collection>]`, `--writes`
  (`<out>/writes.jsonl`: every PDS write whole, `public: false` for a space
  write). Motion:
  `--motion <ms,...>` shoots frames mid-transition after each step
  (`--motion-rate 0.25` slows the `--dur-*` tokens; `--preload` first). Checks:
  `--expect <key>`, `--expect-path <path>`, `--absent <name|~part|re:…>`;
  `--list` prints what a run would shoot. Everything: `--help` and
  `scripts/preview/README.md`. Against a production build, which the dev server
  can't stand in for (hashed chunks, each with its stylesheets):
  `scripts/preview/serve-built.mjs <build> [--fail <regex> --mode gone|kept]`
  serves one as the hosting does, with files under `/assets/` failing, for a run
  with `PREVIEW_URL` (the README's "A production build").
- Accessibility (spec §8): add `--axe` (axe-core's WCAG A and AA rules; a
  violation fails the run, `--axe notes` makes it a note), `--aria` (the
  accessibility tree) and `--focus-walk [n]` (a Tab walk; a stop with no ring,
  covered or off-screen, or a trap fails it) to a harness run, then `node
  scripts/preview/a11y-report.mjs <out>` gathers one report. axe-core is not in
  `package.json`: `npm i --no-save --no-package-lock axe-core`.
- `node scripts/design/shoot-gallery.mjs [section]`: shoot the primitive gallery;
  `node scripts/design/shoot-artboards.mjs [regex]`: render the reference
  artboards; `node scripts/icons/render-icons.mjs`: the PWA PNGs and the
  favicon; `node scripts/brand/render-brand.mjs [mark|banners]`: the brand
  kit; `node ios/Tools/export-mark.mjs`: the iOS app's icon and its mark's
  image. Run all three after a change to the mark (`src/ui/brandMark.js`, the
  `--brand-*` tokens) and commit what they write. These and the
  harness need Playwright, which is not in `package.json` (a global `playwright`
  or a local `playwright-core`).
- Backend: `cd backend && npm install`; `npm run keys` (OAuth keys), `npm run vapid`
  (VAPID keys); deploy as a separate Vercel project (Root Directory = `backend/`).
- iOS (`docs/ios/README.md`, "How to build, test and shoot it"). The core,
  on Linux too (Swift 6.4.1; installing it: "TrackerKit on Linux"): `swift
  test --package-path ios/Packages/TrackerKit` (`--filter 'GoalPaceTests/'`
  for one suite; four `TypedNumberTests` checks fail on Linux only). The
  app, on a Mac with Xcode 27: `xcodebuild -project ios/Tracker.xcodeproj
  -scheme Tracker -destination 'platform=iOS Simulator,name=iPhone 17'
  test` (`-only-testing:TrackerTests`, `-only-testing:TrackerUITests/<class>`);
  a Debug build opens the sample account with the harness's flags under the
  same names, `-fixture <variant> -route <path> -now <iso>`. After a change
  to a JS module an exporter reads (`ios/Tools/README.md`), run it with
  Node 22 and commit what it writes: `node
  ios/Tools/export-trackerkit-data.mjs`, `export-tokens.mjs`,
  `export-collation.mjs`.

The web has no test suite beyond those scripts; a screen is checked by shooting it in both themes and sizes and reading the PNGs against its artboard.

## AT Protocol model (read before touching auth/data code)

handle → DID (`com.atproto.identity.resolveHandle`) → DID doc (did:plc via the
PLC directory; did:web via `.well-known/did.json`) → PDS endpoint (`#atproto_pds`).
Writes go to the user's PDS via `com.atproto.repo.*`. Personal reads come from the
PDS, your own public records straight from the browser with no sign-in
(`services/ownRepo.js`); aggregated social reads come from the Supabase AppView.

- **Auth = BFF.** The browser never holds OAuth tokens. `oauth-client-backend.js`
  talks to `backend/` (`/oauth/login`, `/oauth/callback`, `/oauth/session`,
  `/oauth/proxy` with `X-XRPC-Method`, `/oauth/upload-blob`, `/oauth/logout`).
  A picture goes to `/oauth/upload-blob` as the request's body, its type the
  Content-Type, private photos too; the JSON form with base64 is still taken, for older
  pages and the iOS app, and is what the app sends where the bytes can't be read. All
  feature code uses `oauthClient.agent.com.atproto.repo.*` so the auth backend
  is swappable.
  `/oauth/session` also says `pds`, the https origin the account's writes go to
  (null when it can't be read), never kept on the device. `ownReads(agent)` reads
  your own public repo there, and asks the backend for anything that isn't a plain
  answer, then for the rest of that load. Writes, spaces, parts and groups always
  go through the backend. A signed-in launch opens on the saved session and hears
  `/oauth/session` beside it (`hooks/useAuth.js#opensAhead`), only where no answer could
  have drawn another page: a saved token and profile not refused last time, terms accepted
  that are not older than `TERMS_VERSION`, no deletion held here, a snapshot that isn't
  first run, no sign-in on the address. Until it is answered nothing carrying the token is
  sent but a sign-out: the client holds its own calls, and whatever sends `sessionToken`
  itself, or reads `capabilities`, `grants` or `pds` once at a launch, awaits
  `oauthClient.settled()` first. A refused session keeps the page with the sign-in toast,
  and the next launch shows the sign-in (data-map §1.1). The iOS app opens the same way
  (`Util/Shell/LaunchAhead.swift`; `docs/ios/port/03-services.md` §2.2, "Opening ahead"): every
  call there gets its token from `BFFClient.token(for:)`, which waits from the moment the check is
  asked, whether or not the app is open yet, and whatever sends the token itself asks for
  `settledToken`. It reads your own public records straight from your host too
  (`Net/BFF/OwnRepoReader.swift`, 03 §3.5a). A load that isn't the launch's
  asks `/oauth/session`
  beside its reads and applies nothing when the session was refused, so an
  account deleted elsewhere is never read as an empty one.
  The server reads tokens with more than 45 s left without the account's lock and
  refreshes only under it (`backend/lib/refresh-lock.js`, which stands in for a
  part of `@atproto/oauth-client` outside its public types, so both packages are
  pinned: after raising either, run `check-refresh-lock`). Tokens the host refuses
  are refreshed once between all copies of the server, and only the ones refused,
  so a late refusal, or a copy still holding an older sign-in, leaves the new ones
  alone. The lock gives up after 6 s, so a host slower than that to refresh can
  still end a sign-in. Whatever ends a
  sign-in runs inside `afterAnyRefresh`: a sign-out, Delete account, and a new
  sign-in's callback, which gives back the one before. The sign-in's return
  address carries a one-time nonce
  (`?signin=`) the browser kept, and `initialize()` takes the `?session=&did=`
  only with it, so a shared link carrying someone's session signs nobody in.
  Several accounts (P9.1, D-29): a token per DID with one active pointer
  (`tracker-backend-did`), and the accounts this device has signed in with
  (`utils/accounts.js`, `tracker-accounts`, public fields only); a switch moves
  the pointer and reloads, since every per-account cache is keyed by DID.
  An answer about a session that another tab has signed out of or forgotten meanwhile is
  written down nowhere (`_leftHere`), and a tab that finds its account's token gone removes
  what its launch wrote before it reloads (`deletionStore.js#takeBack`; where the session
  ended by itself, `ended` in the accounts list, only the cached profile), since a browser
  tells each tab a moment late what another removed.
  The iOS app signs in through the same BFF: the callback may hand the
  session to an address listed exactly (`backend/lib/config.js`,
  `nativeRedirectKind`), a claimed https one (`NATIVE_HTTPS_REDIRECTS`, an
  associated domain of the app; the one to use) or a private-use scheme
  (`NATIVE_REDIRECT_URIS`, `app.ethogram://oauth/callback`, the
  fallback: any app can claim a scheme, so a scheme sign-in asks the
  account's server for its consent page, `prompt=consent`, and is refused,
  `NATIVE_CONSENT_UNSUPPORTED`, when its metadata's `prompt_values_supported`
  lacks `consent`). A native login passes nothing else on, and
  `isAllowedFrontend` never matches an opaque origin. Both unset, the web
  flow is unchanged (`backend/scripts/check-native-auth.mjs`).
- **Identity** is user-configurable: never hardcode `plc.directory` or the AppView;
  go through `src/utils/plcDirectoryService.js` / `appViewService.js`. Someone else's host is
  remembered in memory for five minutes; an account can move, so what a remembered host
  refuses, a missing record included, is believed only once the directory has been asked
  again (`utils/didResolver.js`).

## Tracker data model (substrate × input method × goal)

Trackers were recut from five "kinds" (habit/target/average/project/logbook) into a
**two-axis model**. Read `docs/tracker-framework.md` (design rationale) and
`docs/tracker-framework-build-spec.md` (the definitive implementation contract:
resolved decisions R1–R16, final API, file ownership) before touching any
tracker/entry/goal code.

- **Substrate**: what an entry fundamentally *is*; the tracker "type", each with its
  own collection. Six (`SUBSTRATE_ORDER`): **`number`** (`app.ethogram.number`,
  absorbs the old habit/target/average), **`time`** (`app.ethogram.time`,
  start/stop-clock sessions bucketed by category), **`list`**
  (`app.ethogram.list`, absorbs logbook + adds a Choice/vocabulary mode),
  **`dataset`** (`app.ethogram.dataset`, typed multi-field rows via
  `#field`/`#rollup`), **`game`** (`app.ethogram.game`, scorecard matches of
  rounds, solo or against an opponent, `sql/023`), and **`project`** (milestones,
  optionally linked to other trackers).
- **Input method**: a UX affordance *over* a substrate, never a separate type:
  number = toggle/counter/value/rating; time = clock; list = note/composer/choice;
  dataset = form (a workout is a mode of the form, `entryMode: 'workout'` and a
  `sport`, as cricket is a game's; D-28, Status "Workouts"); game = scorecard;
  project has none (milestones only).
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
  never read as complete. A reach goal that builds over time may carry a
  `deadline`, a `startDate`, up to 12 `checkpoints` and, on a total or a
  count, `countFrom: 'start'` (counting only from the start day) (P9.2 and
  P9.3, D-30: Status, "Pace toward a goal").

The old habit/target/average/logbook lexicons are **deleted** (`sql/019_substrate_recut.sql`).
The consumer registry indexes all six tracker collections. The MCP server (`log`,
`log_session`→time, `log_note`→list, `log_row`→dataset) and Settings' Agent access
cover number, time, list and dataset, not game or project.

## Conventions

- **Design:** read `docs/design/spec.md`, `architecture.md` and `src/ui/README.md`
  before writing any JSX or CSS, and the artboard for the screen you are on.
  Build screens from the `src/ui/` primitives. Never hardcode a hex: tokens
  live in `src/ui/tokens.css` (light and dark). A tracker's colour is its
  `color` field: a label id (brick/slate/mustard/moss/plum/kraft, else grey)
  or a hex of the owner's own (D-37; the one hex the app handles, as data),
  read through `utils/trackerGlyph.js#colorIdOf` (over
  `utils/labels.js#labelOf`) and set as `data-label={labelAttr(color)}` so the
  `--l-*` roles pick it up. A hex's roles are worked out by
  `utils/customColor.js` (to the labels' contrast rules; about a quarter of
  colours are drawn a shade darker or lighter than picked, and one too near
  the page to be a fill on it, a near white in light or a near black in dark,
  a shade off the page in that theme, the record keeping the pick) and
  written once per colour by `utils/labelStyles.js`: never set
  a `--l-*` role inline. `customColor.js` imports nothing (`api/og.js`
  bundles it) and copies the neutrals it measures against (`TOKEN_MIRROR`,
  which `check-tokens` holds to `tokens.css`). A tracker's mark is its emoji
  (`icon`), `utils/trackerGlyph.js#emojiFor`, drawn by
  `screens/shared/TrackerGlyph.jsx`, the same on every screen; the line
  glyphs are for what is not a tracker. Status is never a colour. Verify a
  screen with the preview harness in both themes, not by eye.
- **Lexicon namespace** is centralized in `TRACKER_COLLECTIONS`
  (`src/services/trackerService.js`: the six substrates, `entry`, `folder`, the
  social collections, the boards, and the singletons; `checkins` and `checkin`
  differ by one letter, so always go through the keys) and `SPACE_TYPES`
  (`src/constants/spaces.js`), the consumer registry
  (`jetstream-consumer/src/collections.js`), the MCP server (`mcp/src/rkey.js`), and
  the SQL `collection` filters. Literal copies also sit in `backend/lib/config.js`
  (the `space:` scopes), `backend/lib/scopes.js` (`APP_COLLECTIONS`, one OAuth
  scope per record lexicon, and `SPACE_ONLY_COLLECTIONS`;
  `check-oauth-scopes.mjs` fails when they drift from `lexicons/`), `backend/lib/push.js`, `src/utils/notifications.js`,
  `src/utils/landingSample.js`, the preview fixtures and the check scripts, so
  renaming `app.ethogram.*` touches those too. Two more parity contracts
  copy `src/utils/units.js` (Units, below): the dimension set in
  `jetstream-consumer/src/collections.js` and the factor table in
  `mcp/src/units.js`; change one, change all three.
- **OAuth scopes are granular** (`backend/lib/scopes.js`, atproto permissions).
  Sign-in (D-33) asks for `atproto`, the app's own records as one published
  permission set (`include:app.ethogram.authFull`, one line on the consent
  page), `blob:image/*`, `repo:app.bsky.feed.post?action=create&action=update`
  (sharing) and Bookhive's and Popfeed's records (`SIGN_IN_COLLECTIONS`). With
  `ENABLE_EMAIL` it also asks for `account:email` (`EMAIL_SCOPE`, read only,
  never `?action=manage`, an extra word beside the base, never in it: Status,
  "Accepting the terms and the account's email"); with
  `ENABLE_SPACES` two `space:` grants are added, with `ENABLE_GROUPS` the
  groups' (Status, "Atmosphere Groups"). A host that can't look the set up
  refuses the whole request, so the client metadata also declares every
  `repo:<nsid>` and `api/oauth/login.js` asks again with them spelled out. Hosts
  keep a set for up to a day: a new record lexicon goes into `APP_COLLECTIONS`
  and `lexicons/app.ethogram.authFull.json`, merged to `main`, which publishes
  them (`.github/workflows/lexicons.yml`), a day before the app writes it. Never a
  `repo:` grant for `…entryPart` or `…folderPart` (`SPACE_ONLY_COLLECTIONS`):
  they are written only into the personal space, under the `space:` grants. No
  `transition:generic`. Reading any repo needs no scope, so "From another app"
  trackers work on the base grant. Writing any other app's records is asked for
  when needed (as are Bookhive's and Popfeed's for a session from before D-33, and
  Arabica's for everyone, D-82): `useWriteAccess(nsid)` / `oauthClient.requestAccess([nsid])` call
  `POST /oauth/step-up`, which registers the NSID (`sql/025_oauth_scopes.sql`,
  `lib/scope-registry.js`) so the client metadata (`api/client-metadata.js`, now
  built per request) declares it, then sends the account back through OAuth with
  the wider scope. An authorization server only accepts scope words the metadata
  lists word for word, and the reference PDS caches the metadata ~10 minutes, so a
  brand-new NSID can answer `SCOPE_PENDING` (`retryAfter`) for that long.
  `/oauth/session` returns `grants`; the proxy answers a write the grant doesn't
  cover with 403 `SCOPE_MISSING` (`base: true` for one of our own collections:
  sign in again, the outbox keeps the op).
- **Supabase schema:** all tracker DB objects live in a dedicated **`trackerapp`
  Postgres schema** (object names keep the `trackerapp_` prefix; the project is
  shared with Anisota in `public` and the aturi app in `aturi`). Every
  client names it (backend `lib/supabase.js` and consumer `src/db.js` with
  `db: { schema: 'trackerapp' }`; the frontend's `src/services/supabase.js` is
  PostgREST's client alone, `@supabase/postgrest-js`, since it only reads), so
  `.from('trackerapp_*')` /
  `.rpc('trackerapp_*')` resolve there. The schema must be added to the project's
  API "Exposed schemas" for PostgREST to serve it (a dashboard step, not SQL).
- **Numbers** are scaled integers (`utils/scale.js`); ATProto has no float type, and a
  host refuses a fraction or a figure past 2^53. A store action given a figure asks
  `refuseFigures(record)` before it changes anything, and the queue takes none behind
  it (architecture rule 23).
  A measured tracker's are in its dimension's base unit (Units, below).
  A figure or a day is put into words through `utils/format.js` (`formatNum`,
  `dateInWords`), which keeps its formatters: `toLocaleString` and
  `toLocaleDateString` build one a call, which a long list feels.
- **Times of day** go through `utils/timeOfDay.js` (D-64, architecture rule 26):
  `clockTime(x)`, and `clockSpan(a, b)` for two said together. "4:47 PM" until the
  account picks 24-hour (`timeFormat`), always the device's own clock; what is stored,
  typed or exported stays `'HH:MM'` or ISO. Web only (iOS spec 00's I-163).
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
(the feeds and profiles read `trackerapp_feed_entries`, `sql/033`: an entry shows
only while it and its tracker are both public, D-38), while social contexts a user
opts into (challenges, shared trackers) and their own views read regardless. AppView
reads are permissive (the data is already public on the firehose). Some contexts
(joining a challenge, sharing a tracker) imply sharing, so those flows shouldn't
offer 'unlisted'. Surface this honestly in user-facing copy. The UI's three words
are **Public**, **Off your profile** (`unlisted`) and **A private space** (spec §7).

The check-in setup and each occurrence are public records too, unless the check-in
is private (D-50). A check-in's clock times and random window are never public: they
are on the device and, where the account can keep them there, in the private space;
a reminder turned on also sends them to the app's server
(`docs/design/reminders.md`). Later stays on the device. Follows, likes, blocks and referrals are public
records; a report is deliberately not a record (see Moderation).

**The one exception is a space** (atproto Spaces / permissioned data: see below
and `docs/SPACES.md`): a record written to a permissioned repo is genuinely off
the firehose, so no relay, AppView or other app crawls it. It is still **access
control, not encryption** (the PDS and every app a member signs in to read it in
clear), so the honesty rule gets *stricter* there, not looser. Never call a space
encrypted or private-from-your-host; `SPACE_COPY.notEncrypted` is the one
sentence every surface offering a space must show. Where a space is chosen,
made or written to it follows the words, in view; a screen that only shows
something from a space (Friends' groups strip, Home's challenge card, the
list of circles) may keep it a press away under its lead-in
(`ui/PrivacyNote`'s `fold`, spec §7), and nothing else folds it.

**A private form column is the second exception** (P8.3, D-26): its values are
kept in an `…entryPart` in the owner's personal space, off the firehose, while
its name, goal and metrics stay in the public tracker record.

**An area's private part is the third** (P8.4, D-27): an area holding trackers
from the personal space lists them, with its whole order, in a `…folderPart`
there, off the firehose, while its name, description and public members stay
in the public folder.

**A workout's route** (P8.6, D-28) is off until its owner turns
routes on. Public means the entry carries a simplified line with the first
and last 500 m cut off, on the firehose for good once written; A private
space keeps the whole line only in the row's `…entryPart`, as private
columns are kept. The full track is never stored anywhere.

**Books and films** (D-31) are records in Bookhive's and Popfeed's own
collections in your repo, public there whatever the tracker's Who can see
it says, so those trackers are never in a space and their sheets say where
a book or film is saved. Their searches go to Bookhive and Wikidata. Coffee
(D-82) is the same in Arabica's, and searches nothing.

**What else the private space keeps** (D-50): the theme, the time format, haptics, the Bluesky app things open in, what new trackers
start as, who can like and reply, Post to Bluesky as you log and the times set for
check-ins (`…privateSettings`), private check-ins, a private tracker's running clock,
boards, and photos on private entries. Moving one there deletes the public record;
what was public before was public.

**The legal pages** (`/privacy`, `/terms`, `/contact`) say all of this to
people. Their words are in `src/constants/legal.js`, and `POLICY_DATE` (the
effective date), `TERMS_VERSION` and the three addresses in
`constants/legalFacts.js`, which is what the shell reads, so the words stay out of
the app's first file (`check-terms`); they are drawn by `src/screens/legal/LegalPage.jsx`, public signed out
(`nav.js#publicPageOf: 'legal'`), linked from the landing's foot and Settings'
About section, and named in the OAuth client metadata as `policy_uri` and
`tos_uri` (`backend/lib/config.js#legalUris`). A change to what the app or the
server keeps, where data goes, or which services it uses should be carried
into those pages, with `POLICY_DATE` moved on. That includes the group host
(`group-host/`): how long it keeps logs and backups are periods the policy
names (`docs/design/account-deletion.md` §15.1). `TERMS_VERSION`, beside
`POLICY_DATE`, is the version every account is asked to accept (D-40): raise
it only for a change people must agree to again, since everyone is then asked
at their next launch.

**An account's email address** (D-41) is the one thing the server keeps about
a person that is not public anywhere: read from the account's host at sign-in
when `ENABLE_EMAIL` is on, kept in a private table, never stored on the
device (Settings holds it in memory to say where mail goes), never in a
record, in a log or in `/oauth/session`'s answer (`docs/EMAIL.md`). Mail goes
out only through Resend (`backend/lib/email-send.js`, `email-runs.js`), only
to accounts that turned the newsletter or email notifications on, only to a
confirmed address, always with an unsubscribe link; the policy says what
each is for, so change the two together.

**Visits are counted** (D-52), on the web only, by Vercel Web Analytics: no
cookie, and never an account. `app/visits.js` is the one file that touches
it (`@vercel/analytics`, asked for once the page has loaded and is idle),
and only at the app's own address (`APP_ORIGIN`, or a build's
`VITE_APP_URL`): a preview, the dev server and the harness load nothing and
send nothing. **An address is never sent.** Addresses here name people,
records and private spaces, and a sign-in comes back with the session in
the query, so every event passes `utils/visits.js#visitFilter`, which sends
the route the address matched as the route table writes it
(`/profile/[actor]`, and `/[...]` where none does), with no query and no
fragment. `index.html` and the share page (`api/share.js`) say
`referrer: strict-origin`, so a request from the app names only the site as
where it came from, to this site too. No custom event is sent (`track`):
one would carry words of our own to Vercel, so it goes into the privacy
policy first. The policy says what is counted (the short version, and
Vercel under Services we rely on); `check-visits` holds all of it. The iOS
app counts nothing.

## Frontend state & offline

- `src/state/trackerStore.js` is the optimistic, **offline-first** store: mutations
  update local state instantly, save this device's snapshot a moment later
  (`src/state/deviceCopy.js`: IndexedDB `tracker-snapshot-v1`, a row per tracker's
  entries and per other slice, only the changed ones written), and enqueue a
  durable op in the IndexedDB **outbox** (`src/state/outbox.js`). An op leaves the
  outbox only once the snapshot holds what it did, or has been given up
  (`copyHolds`; where it can be neither, the op waits and the rest goes on:
  `leaveQueue`), and a launch lays what is queued over the snapshot before
  anything is shown. A background flush drains the outbox to the PDS when online;
  offline changes sync on reconnect (`resync` = flush then load), and what a pass
  couldn't send is tried again by one timer (3 s doubling to 2 minutes, or as long
  as a 429 asks, only on screen and online). Ten or more plain writes in a row (a
  deleted tracker's public entries, an import's new days) go in one `applyWrites`, at most
  200 (`outboxBatch.js`, `trackerStore#sendTogether`), and anything but a plain yes sends
  each alone; never one a private part follows, nor anything in a space. `deleteTracker`
  queues the tracker's delete and its entries' in one write, so neither is ever queued
  without the other. Only permanent (4xx) writes are
  dropped (then we reload to reconcile); transient/offline failures stay queued. A
  tracker write refused for good is remembered (`state.refused`, `wasRefused`,
  `claimRefused`), so its page says it wasn't saved rather than that it is gone;
  `state.retrying` is true while a load runs again after a failed first load.
- **Two tabs share one outbox and one snapshot.** A pass looks each op up before
  sending it and leaves one another tab has sent or queued over; a newer op goes
  again when an older one lands on top of it (`newerGoesAgain`, asking the host
  first once the newer has left the queue); a load lets go of what another tab has
  sent (`letGoOfSent`), and after one every row is written where another tab has
  saved since (`deviceCopy.js#copyStamp`). One tab at a time sends one record's
  writes: the drain takes the record's turn (`utils/tabTurn.js`, the Web Locks
  API) from its look at the queue to the answer, and waits at most 35 s for it,
  since a tab the system froze may never end its own: that one is then taken with every
  other the tab kept. A request of many writes takes each record's turn first, in one order
  (`takeTurns`). So a newer write never
  overtakes an older one still on its way; only where a frozen tab's request
  lands after those 35 s, or the browser has no locks, can the older land last.
- **Nothing in the state is edited in place**: a record or a list is replaced.
  What changed is told by its reference: the snapshot saves only the slices that
  are new, and streaks, goal periods and check-in occurrences are kept by the
  object they were worked out from (`utils/metrics.js#periodData`,
  `utils/checkin.js#readOccurrence`; what they hand back is shared and frozen, so
  filter it, never sort it). A load is compared by value with what is held
  (`utils/keepHeld.js`), so one that brings nothing new changes no reference:
  a memo that says a day or a time names `useMinute()`'s Date in its dependencies
  (read again as the page is seen after a sleep or in another time zone), and one
  that words figures or times names `useReader()` (`hooks/useReader.js`: units, whose pins,
  locale, time format).
- A list that can be hundreds of rows long is drawn in steps (`hooks/useSteps.js`), its
  rows memoised; give the hook's `last` to the last row drawn and to no other.
- The snapshot's old localStorage value (`tracker-cache-v2-<did>`) is moved over
  once, and is still the snapshot where there is no IndexedDB or it doesn't
  answer; `status` is `idle`, the boot screen, until the snapshot has been read
  (data-map §2.1, "The snapshot"). If the app is ever taken back to a build from
  before the rows (2027-01-01), the build after that takes another `DB_NAME`
  (`deviceCopy.js`) and deletes `tracker-snapshot-v1`: the older build neither
  keeps those rows up nor clears them at a sign-out.
- A load reads the account once: a set of spaces that changes while it is out is
  read with it, or by one more load when it changed after the load had looked.
  Entries and check-in occurrences are read in ranges side by side where the
  host's cursors prove to be keys, else a page at a time, and a space is one
  listing of everything in it, a collection at a time for the session where that
  fails.
- Ask `useOnline()` for the connection alone; `useSync()` redraws with every
  change to the count waiting, several times on each log.
- Outbox ops are keyed `did::collection::rkey` (`did::space::collection::rkey` in a
  space), so repeated edits to one record coalesce (last-write-wins). A form
  row's private part (P8.3) is its own op keyed to the personal space
  (`privatePartSpace()`, its destination); the store keeps the parts as
  `state.entryParts` (persisted on the owner's device, joined into
  `entriesByTracker` by rkey) and `state.partsAt` (never persisted). An
  import (P8.6) is `importWorkouts(tracker, workouts, { now })`: one state
  change, one snapshot and `enqueueBatch` (all its ops in one outbox
  transaction, through the same backstop as a single put, each part
  stamped 1 ms after its entry). Every write of a row or an area queues
  its entry (or folder) op and its part op that way, under one outbox
  lock per tab with the drain's snapshot and its refusal decisions; an
  entry or folder op carries `since` (the oldest write it stands for that
  no pass has sent; one replacing an op a pass took, whose request left,
  `_tried`, or this page didn't queue, `_queuedHere`, starts its own), a
  part op `versions`, each tagged with the `since` of the entry op queued
  with it. Whatever the stamps, the drain sends a part (a row's or an
  area's) only after the public write it follows; a refusal of that write
  puts the part op back as the newest version tagged 0 (the host's part,
  or one written alone) or riding with a write that landed, merged with
  any later one whose write's answer never came, or deletes it; a refused
  op that may have landed (`mayHaveLanded`: not queued by this page, or
  unanswered) keeps the versions riding with its own write, and a
  refusal clears `partsAt` (`folderPartsAt`) so no part is written blind
  until a whole read; one that drops a row's part op lets go of the part
  held for it, so the reload never joins the refused write's part to the
  host's entry (`trackerStore#drainOrder`, `partDecision`,
  `holdSentPart`, `_partsDecidedAway`, `unholdDroppedPart`,
  `_partsDropped`; docs/SPACES.md "Writes" names the
  accepted costs and what can still lose a value: a second tab whose
  pass took an op this page queued, the part's own put refused for good,
  an evicted outbox);
  `routeWriteState`/`useRouteWriteState` say where a workout's routes go
  now and `heldEntryRkeys()` which tracker holds each entry rkey (rkeys are
  repo-wide). `copyTracker` drops `routes` when its source is someone
  else's (Track this too); Duplicate keeps them.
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
  in `public/`; a Workbox SW with `navigateFallback` for offline launch, one file with the app's own
  parts built in; `/s` and `/api/` never fall back to the shell). The app shell
  is precached; data
  comes from the snapshot and the outbox in IndexedDB offline. A deploy renames
  only what it changed, since the worker fetches each renamed file while the boot
  screen is up: the entry is always `/app.js`, at the root so that it gets a
  revision (never move it under `assets/`, where updates would stop reaching
  anyone), internal exports keep their names, and the commit and build time are in
  `index.html` alone (`vite.config.js`; `check-build`). A deployment also carries the
  files under `/assets/` of up to two days' builds, for the pages still open on them
  (`scripts/keep-files.mjs`, handed on in Vercel's build cache). A file's name there
  must say what is in it, since devices keep it by its name: nothing may write into a
  chunk after it has its name (`vite.config.js#namesHold`). A missing file under
  `/assets/` is a 404, never the app's page, and the others are kept ten minutes,
  no longer: Vercel sends a 404 with the same header, and a device that kept one
  can't install a build that has the file (`vercel.json`; data-map §5.5). The
  build's loader never asks twice for a file on one page, so every lazy chunk (a
  screen, an app-wide sheet) is loaded through `utils/chunkFiles.js#loadChunk`:
  a stylesheet or a named module that failed is fetched again with `cache:
  'reload'`, which replaces what the browser kept, and the import made once
  more, and no chunk is taken while a stylesheet is missing, so a screen is
  never drawn without its styles (spec §10.69). A new `lazy()` goes through it
  too. A page can be the build before's and `/app.js` the new one's, where a new
  worker took over between the two, and nothing reloads it: so the entry carries
  its own stylesheet's name (`vite.config.js#ownStyles`) and puts that one in the
  page before anything is drawn (`chunkFiles.js#pageStyles`, data-map §5.5). The
  precache names what `/app.js` holds (`vite.config.js#entryAsBuilt`), so a worker
  installing while another build goes out fails its install rather than keep that
  build's entry; a test server that rewrites `/app.js` must rewrite its hash in
  `sw.js` too: the one that reads `integrity:"sha384-…"`, not the first `integrity:`, which
  is Workbox's own (with the wrong one the worker never installs, and nothing says so). An
  update asks for its files six at a time and a first install one at a
  time (`public/sw-install.js`); any answer that isn't the build's own file fails the
  whole install, which goes on at the next launch from the files it has, so
  `/index.html` must never redirect.
  Public pictures (`com.atproto.sync.getBlob`: photos, covers, faces, banners) are kept
  by the worker in the cache `tracker-pictures-v1` for 30 days, at most about 200 or
  50 MB, only when their bytes hash to their CID (`public/sw-pictures.js`; data-map
  §5.5), never one from a space; the cache is emptied at every sign-out, Forget and
  Delete account and when anything else has no room (`utils/keptPictures.js`). Whatever
  the worker answers for another host keeps a new build waiting until its last byte is
  in, so with a build waiting a picture still coming two seconds later is cut short. A new worker left waiting after it installs is asked
  once more to
  take over, when the launch's requests have stopped for a quarter of a second or
  after three seconds (`utils/versionService.js#letIn`, heard in
  `public/sw-push.js`). At
  launch an inline script in `index.html`'s head asks for a new build
  (`utils/updateGate.js#UPDATE_CHECK_SCRIPT`, copied verbatim as the theme's is), and the
  update gate (anisota's splash update gate) goes on from what it heard and, when one is
  installing, holds the boot screen and reloads behind it, so a stale cache never draws the
  old build first (a hold past 1.5s reads "Updating the app" where the sync
  words go); it fails open (offline, a first visit, the OAuth return, a
  budget run out) and is sealed once the app is drawn. Its reload leaves a
  mark (`tracker-update-reveal`), so the new build's boot screen says the
  words from its first frame, then gives way to the app in two beats
  (`app/useBootReveal.js`: the words go and their line closes, then
  `viewTransitions.js#revealTransition` crossfades it into the app,
  `--dur-reveal`; none under reduced motion). Where nobody is known to be
  signed in (a visitor, a first launch) the loading screen is the splash
  (P7.8, spec §10.5): the mark in motion, the app's name and, under it, the
  update's words. It is one node outside React's root that `index.html`
  carries (`ui/splash.js`, written in by `vite.config.js#bootSplash`;
  `ui/splash.css`), shown by `html[data-splash]`, which a pre-paint script
  sets before the app's code arrives (`app/splash.js#SPLASH_PREPAINT_SCRIPT`,
  copied into `index.html` as the theme's is: never where this device holds
  the session hint, and `carried`, settled and saying the words, on the build
  an update reloaded into) and the boot screen then holds
  (`holdSplash`). It draws nothing for 600ms, and one that is showing when
  the app lands dissolves into it by the same reveal. Signed in, loading
  keeps its page's shape. After that a new
  version waits while a flow or an editor (a check-in's setup, Edit profile, a
  tracker's settings), first run or an overlay holding a draft is open
  (`hooks/useAppUpdater.js`, `utils/permalinks.js#isFlowPath`). On an
  iPhone's home screen (iOS 26, WebKit 301108) the viewport launches short by
  the status bar while the page is shorter than the screen, floating the tab
  bar; `ui/base.css` keeps `html` at least the screen's height in
  `display-mode: standalone`. With the keyboard up (iOS 26 on) WebKit clips
  every fixed layer at the layout viewport, which ends above the glass
  keyboard, and draws the page on under it, so a bottom sheet has a fill that
  is page content, not fixed, kept where its layer ends
  (`ui/useKeyboardFill.js`, `utils/keyboardFill.js`, `ui/Sheet.module.css`
  "under the keyboard"; iOS only): never try to cover that strip with
  anything fixed.
- **Layout:** spec §4. Under 1000px a tab bar, four places and the plus in the middle; from 1000px a sidebar.
  On a phone a page with its own foot has no tab bar (`<main
  data-tabbar="off">`, the foot measured by `app/usePageFoot.js`), and
  neither have the pages further in from one (a tracker's History and
  Settings, a group's page: `data-tabbar="none"`, `useNoTabBar()`), which
  end at the screen's edge (spec §10.66).
  A desktop sub-page of rows (Settings, Check-ins, Notifications) sits in
  `ui/SubColumn`, 680px at the page's left edge, and a title's size goes by
  how far in the page is (spec §3.4), not by which screen it is.
  On a touch device a sheet opens with the keyboard down, which would cover it (spec
  §8): pass its field as `initialFocus` and `ui/Sheet` decides, and where a step of a
  sheet moves focus go through `utils/mobileAutofocus.js#sheetFocus`. `data-tap-focus`
  is for a field a tap opens in the page, never one in a sheet (`check-shell` has the list).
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
- **The Atmosphere** (spec §7): the interface calls the network the
  Atmosphere and an account on it an Atmosphere account, never atproto or
  AT Protocol (the legal pages name the protocol once; Agent access's
  instructions, written for an agent, keep its words).
- **A group or a circle** (D-84, spec §7, §10.99): on screen a *group* is an
  Atmosphere Group and a *circle* is what the code, the records, the addresses
  (`/friends/groups`) and this file call a private group: a space on someone's own
  account with the people they added. Never print "private group". Which one a space
  is, and every word for it, is `utils/groupKind.js` (pure), which a screen asks
  through `hooks/useSpaceKind.js` (`useSpaceKind`, `useSpaceName`, `useCanStartGroup`);
  a space is a group only where its account is one the group store knows. iOS:
  `GroupKind`, `AtGroupStore.kind(ofSpace:)` (iOS spec 00, C-336).

## Status

Where the build stands is in `docs/design/plan.md` ("Next session: start here"):
Phases 1 to 6 of Concept D are built (P6.19, the signed-out public pages,
last), and Phase 7 is the docs, the installed app, an accessibility pass and
a consistency pass (P7.10: an audit's High and Medium findings, spec §10.56;
P7.11: its Low ones, spec §10.66), a card that leaves Friends' feed
(P7.13, spec §10.59), a screen's file that didn't come asked for again
(P7.17, P7.22, spec §10.69), a goal no longer typed as what each tap adds
(P7.23, spec §10.95), and no keyboard over a sheet that just opened (P7.24, spec §10.96).
Phase 8 (units, metrics on a tracker, Areas, and workouts with routes; D-24
to D-28) is built: units (P8.1), metrics on a tracker (P8.2), private
fields (P8.3), Areas (P8.4), workouts with their templates (P8.5 and P8.7),
routes with GPX and FIT import (P8.6), and how precise a measured tracker is
(P8.8, D-54; web only, iOS spec 00's I-155). Phase 9 is P9.1 (D-29): the
sign-in and several accounts on one device, anisota's pattern; and P9.2
(D-30) and P9.3, its follow-up: pace toward a goal, a date to reach it by,
checkpoints, counting from a date and Start again; and P9.4, This year, a
yearly goal with no date to pick (web only).
Phase 10 is Books and films (P10.1 to P10.4, D-31): trackers that keep
their records in Bookhive and Popfeed. Phase 11 is Delete account (D-32).
Phase 13 is your Bluesky follows and blocks here (P13.1, P13.2, D-36); `sql/032`
is in since 2026-12-28 and the consumer that fills it since 2026-12-29.
Phase 14 is emoji and any colour (P14.1 to P14.4, D-37), in both
apps. Phase 16 is Trackers opening on the board (D-39). Phase 18 is the
free limits (D-43): "Free limits", below; P18.8 (D-47) is where Support the
app is offered, its prices and its badge: "Supporters", below. Phase 20 is trackers suggested
from the account's other apps (D-45): "Suggested from your
other apps", below. Phase 17 is the terms
step and the account's email address (P17.1 to P17.3, D-40, D-41):
"Accepting the terms and the account's email", below. Phase 19 is link
previews (P19.1, D-44): "Link previews", below. Phase 21 is levels
(P21.1 to P21.4, D-46): "Leveling", below. Phase 22 is speed
(P22.1 to P22.12): `docs/performance.md` has what was measured, what was done
and what is left, in order; read it before any work on speed. Phase 24 is
Search and commands and a fuller set of keys (P24.1 to P24.4, D-49), on the
web only: "Search and commands", below.
Phase 25 is what else the private space keeps (P25.1 to P25.7, D-50): built on
the web and the server, its lexicons published on 2027-01-01, no real host met yet;
`docs/SPACES.md`, "Check-ins, boards, the clock and settings".
Phase 26 is Trends and Insights (P26.1 to P26.5, D-51), on the web only:
"Trends and Insights", below. Phase 27 is visits counted with Vercel Web
Analytics (P27.1, D-52), on the web only: Privacy, "Visits are counted".
Phase 31 is challenges of nearly any kind, counted with the trackers you have
(P31.1 to P31.3, D-57), on the web only: "More kinds, and Count it with", below.
Phase 28 is Trackers grouped by area until you choose (P28.1, P28.2, D-53),
in both apps, the iOS one written on Linux.
Phase 29 is the people you follow on Bluesky, from Friends, and a profile
that isn't here yet (P29.1 to P29.3, D-56), on the web only: "Bluesky
follows from Friends", below.
Phase 30 is full access without paying (P30.1 to P30.3, D-55), for a list admins
keep and for Anisota's members: under "Supporters", below; live since
2027-01-01.
Phase 32 is how a tracker's tile on the board is drawn (P32.1, P32.2, D-58), on the
web only: Trackers, below.
Phase 33 is a friend's card as one sitting (P33.1, P33.2, D-59), on the web, in
the MCP server and in the iOS app's core.
Phase 34 is the ideas (P34.1 to P34.4, D-60): a bigger catalogue, goals for
the year and a chip that says what it is, in both apps, the iOS one written
on Linux: "The ideas", below.
Phase 35 is the feedback board (P35.1 to P35.3, D-61), on the web only:
"Feedback", below.
Phase 36 is what a friend logged, opened as a sheet (P36.1, D-62), on the web
only: Friends and the social graph, below.
Phase 37 is You as your profile (P37.1, D-63), on the web only: "You", below.
Phase 38 is times of day, 12-hour until the account picks 24-hour (P38.1, D-64), on
the web only: Conventions, "Times of day", and the Time format row in Settings.
Phase 39 is Friends opening on All when Following has nothing new (P39.1, D-65), on
the web only: Friends and the social graph, below.
Phase 40 is moderators' controls (P40.1 to P40.3, D-66), on the server, the
web and the iOS app, on since 2027-01-02: "Moderation", below.
Phase 41 is challenges won by the longest streak or by the weeks that count,
who won, and doing one again (P41.1 to P41.4, D-67), on the web only: "Won on
days", below.
Phase 42 is Updates, the news about the app, written in it (P42.1 to P42.3, D-68),
on the web only: "Updates", below; the owner has still to set it up (P42.4).
Phase 43 is trackers that count records naming you, new Bluesky followers first
(P43.1, P43.2, D-69), on the web only: "Records that name you", below.
Phase 44 is Groups we host (P44.1 to P44.3, D-70), on the group host, the
server and the web: "Atmosphere Groups", below; counting since 2027-01-02, its page not yet
seen signed in (P44.4).
Phase 45 is Admin, one page for the app's own side, and how much the app is used
(P45.1 to P45.3, D-71), on the server and the web: "Admin and Usage", below.
Phase 46 is which Bluesky app things open in (P46.1, P46.2, D-72), on the web only:
"Which Bluesky app", below.
Phase 47 is who may start a group on our own host (P47.1 to P47.3, D-73), on the
server, in the host's gate and on the web: "Atmosphere Groups", below.
Phase 48 is a yes or no to do so many times a month showing this month (P48.1, D-74),
on the web only: Trackers, below.
Phase 50 is a plus in the middle of a phone's tab bar (P50.1, P50.2, D-76), in both
apps, the iOS one written on Linux: "The plus", below.
Phase 51 is a new tracker's emoji and colour following its name (P51.1 to P51.3,
D-77), on the web, and in the iOS app for first run alone: "Emoji and any colour", below.
Phase 52 is inviting friends (P52.1 to P52.4, D-78), on the server and the web:
"Inviting friends", below; `sql/042` is applied since 2027-01-02, and nobody has come by an invite yet.
Phase 53 is which publications an articles tracker counts (P53.1 to P53.3, D-79), on
the web, the iOS app counting by it with no picker: "Which publications", below.
Phase 54 is trackers dragged into your own order on the board (P54.1, P54.2, D-80),
on the web only: Trackers, below.
Phase 55 is community challenges (P55.1, P55.2, D-81) and a target everyone in a
challenge reaches together (P55.6), on the web only: "Community challenges", below; the
owner has still to start the first one (P55.3).
Phase 56 is Coffee, kept in Arabica (P56.1 to P56.3, D-82), on the web only:
"Coffee", below; no real account has used it yet.
Phase 57 is a check or a cross by a group's address as it is typed, and names kept
for us for admins (P57.1, P57.2, D-83), on the server and the web: "Atmosphere
Groups", below; not seen with a real account (P57.3).
Phase 58 is a group or a circle, two names for the two kinds of group (P58.1, P58.2,
D-84), in both apps, the iOS one written on Linux: Conventions, "A group or a circle".
The iOS app is built too: "The iOS app", below.
Underneath: the lexicons, BFF auth, the Supabase AppView schema, the Jetstream consumer
(on the owner's server) and the optimistic offline-first data layer. Each
paragraph below gives the data-layer facts, then where the UI lives;
`docs/design/data-map.md` lists every screen's store, service and util calls.

**Shell.** Four places, Home · Trackers · Friends · You (`ui/shell/navIcons.jsx#DESTINATIONS`):
a TabBar under 1000px, a Sidebar from 1000px (`app/Shell.jsx`: Search, which
opens Search and commands, the places, New
tracker with `N`, the next check-in on pages other than Home, your account, the
sync words). Trackers opens on the board (D-39: `app/nav.js#TRACKERS_PATH` is
`BOARD_PATH`; the list is `LIST_PATH`). While the app loads, the boot screen
sits in that chrome as far as the account is known (`app/gate.js#bootChrome`):
all of it once first run is known to be done, the sidebar alone (no tab bar)
for someone signed in or just back from signing in before that, and none for
a visitor or offline. The app-wide effects mount in `AppRoot`, above the gate
(`app/effects/`, `app/OverlayHost.jsx` and a few hooks): the router bridge,
preferences, toasts, the overlay host, the level, goal (and a checkpoint
reached) and double-stop watchers, the celebration, the sign-in and
failed-load prompts, the foreground resync,
reminders, the updater and the keyboard layer (`⌘K` or `Ctrl K`, `N`, `L`,
`/` search, `?`, `G` then a letter, `Space` on Home, a tracker page's and
the check-in's keys: "Search and commands", below; single-character keys only
while this device's Keyboard shortcuts setting is on, D-17). App-wide sheets open
through `app/overlays.js`: the log sheet (`openLogSheet`), the report sheet
(`openReport`) and the Bluesky composer (held while a check-in's cards are up).
Route changes move by what they are (spec §3.5): `app/pageTransition.js`
names the kind (a page further in slides over the last, Back reverses it,
another place crossfades, a flow rises and falls, New tracker's steps slide,
one screen's other view, as Trackers' list, board and Insights, crossfades in place, `swap`,
and the same path never moves) and `app/viewTransitions.js` draws it with the
View Transitions API through the router's `navigate` (the tab bar, sidebar,
running clock and toasts hold still; a screen whose code isn't loaded yet
changes at once; nothing under reduced motion); first run's and Start
something together's steps use its `stepTransition`. Routes
(`app/routes.jsx`): `/`; `/check-ins`, `/check-ins/:id`; `/trackers`,
`/trackers/board`, `/trackers/insights`; `/friends`, `/friends/groups`
(`/members?group=`, everyone in one, and `/requests?group=`, everyone waiting to join it); `/challenge/:did/:rkey`;
`/activity/:did/:rkey`; `/profile` (You), `/profile/edit`, `/profile/:actor[/:tab]`;
the record permalink `/profile/:actor/:nsid/:rkey[/history|/log|/edit[/:section]]`
and its `/space/…` form (`app/RecordRoute.jsx`: a tracker, a challenge or an entry,
and your own folder's permalink as its area's page, `screens/area/`; someone
else's opens their profile);
`/settings` with `/blocked`, `/spaces`, `/invites`, `/admin` and `/admin/usage/:measure`, `/moderation`, `/access` (an admin's), `/groups` (Groups we host) and `/delete-account`; `/notifications`,
`/achievements`, `/leaderboard`, `/feedback[/:did/:rkey]`, `/updates[/:rkey[/edit]]` and `/updates/new`, `/community`; the flows `/check-in/:id[/done]`, `/trackers/new/*`,
`/friends/groups/new`, `/friends/groups/new-group`; `/sign-in` and
`/create-account`, which go to `/` once signed in. The legacy paths redirect
(`/feed`, `/insights` (to Insights since D-51), `/challenges`, `/folder/*`, `/log`, `/quick-log`, `/record`).
Signed out (`app/gate.js#signedOutView`) a profile and its tabs, a tracker and its
`/history`, a challenge, a check-in, the updates and Community challenges are public pages (`app/nav.js#publicPageOf`):
the route renders as signed in and `Shell` draws it in `app/PublicLayout.jsx`, no
places, no account, no shortcuts, under one bar (`app/PublicBar.jsx`: Create an
account and Sign in, the foot on a phone, a banner with the brand on desktop).
`/` is the landing, `/create-account` Create an account, and every other address
shows the sign-in there.

**The plus** (P50, D-76; no artboard, spec §4.1, §6 "The plus", §10.88; in the iOS
app too, iOS spec 00's C-335, its screens only parsed). In the middle of a phone's tab
bar, between Trackers and Friends, sits an action and not a place (`ui/shell/TabBar`'s
`action`; quiet while the app loads), which opens one sheet over the page
(`app/overlays.js#openAddSheet`, `screens/add/AddSheet.jsx`): your trackers as tiles,
then New tracker, New challenge, New group or circle (only where spaces work; New circle
where no group can be started), Invite friends and Send feedback (the feedback board's
form; web only, iOS spec 00's I-191), a word each (`startItems`' `word`; its `label` is
the whole name, for screen readers), Tracker across the first row.
`utils/addSheet.js` (pure; `check-add-sheet`) says which trackers, in what order
(`homeModel.js#inCheckinOrder`; done for today last), what a press does, its corner mark
and every word. A press does what the tracker's row button does (`oneTap.js`), so a
count goes up by its step and a yes or no is done at once (`hooks/logNow.js`: the
sheet closes, a toast says it with Undo, which writes back only what the press did), with
one difference: a yes already given opens its sheet, never unticked from here. Anything
that needs typing opens the log sheet; More opens its picker, which is how a phone logs
another day. Home's + Log and Trackers' + New are on those pages from 1000px only. A
page with no tab bar has no plus. Preview: `/ --size phone --click "Log or start
something"`.

**A count's own plus** (P7.23, spec §10.95; web only, iOS spec 00's I-185), in a row, on
a tile or at its page's foot, goes through `hooks/logNow.js#stepNow`, never
`stepCounter` alone: a toast says "Added 1 to Water", with Undo. What each tap adds is a
sentence with Change in the details and in How you log it
(`settings/InputFields.jsx#CountStep` over `trackerForm.js#tapAddsWords`), never a figure
on its own there: someone typed their goal into it.

**Check-ins** (D-1, D-2, D-11, D-15). `app.ethogram.checkins` is a singleton
(rkey `self`): each check-in's id, name, ordered trackers and the *shape* of its
schedule (`anytime`, `times`, `random`, `count`: `utils/checkin.js#SCHEDULE_KINDS`),
plus `pausedUntil`/`pauses`. `app.ethogram.checkin` is one record per
occurrence (rkey `<id>-<YYYY-MM-DD>-<n>`: `answered`, `skipped`, `entries`,
`startedAt`/`finishedAt`); streaks and "done" read these. The answers are ordinary
`…entry` records and a "No run today" skip is never an entry. Reminder
choices, Later and Let go stay on the device (`state/checkinDevice.js`, keyed by
DID), which also holds the clock times and random windows, kept in step with the
private settings (`trackerStore#syncCheckinTimes`, D-50). A tracker's check-in question is its
optional `prompt`. A check-in never asks about a connected or archived
tracker, and a public one never about one in a space (`utils/checkin.js#queueFor`).
A **private check-in** (D-50, `utils/privateCheckins.js`) and its occurrences are in
the personal space and may ask about your trackers there; the screens read the two
setups as one (`state.checkins`, `private: true` on a private one), and what others
see is made of `publicOccurrences`. The consumer ignores both collections.
Check-ins are optional (D-15): everything can be done from Trackers. UI: Home
(`screens/home/`, `utils/homeModel.js`: the hero for the next one, the rest as rows,
today and the week, the bell and, from 1000px, Log something; where the account has trackers and none
is logged by hand day by day, each counting itself, Books or Films, a project or
past the free limit, which today's lists leave out, `nothingByHand` lists them as
Your trackers over a card that leads to New tracker, spec §10.57, web only, iOS
spec 00's I-152), the check-in `/check-in/:id` and its
summary (`screens/checkin/`, `hooks/useCheckinFlow.js`, `utils/checkinFlow.js`),
the list `/check-ins` and a setup `/check-ins/:id` (`screens/checkins/`,
`utils/checkinSetup.js`). **Reminders** are web push, per check-in and per device
(`screens/checkins/Reminders.jsx`, `hooks/useReminders.js`, `services/pushService.js`,
`backend/api/push/*`, private tables in `sql/024`, `public/sw-push.js`; off until
the backend has its VAPID keys, `CRON_SECRET` and Supabase;
`docs/design/reminders.md`).

**Trackers.** The place opens on the board (D-39), `/trackers/board`
(`screens/trackers/Board.jsx`): a tile per tracker, with the inspector beside
it from 1000px, and the custom boards (see Boards). The switch is List ·
Board · Insights; the third, `/trackers/insights`, is Trends and Insights',
below. The list `/trackers`
(`Trackers.jsx`), one press on the switch away, and the board group every
tracker by area (D-13, D-27: each area's heading links to its page) until you
choose by the check-in that asks for it (D-53): the Group by select, Area
first, and `?group=checkin` on the address, which the switch carries and
nothing else keeps. `utils/boardGroups.js#groupFrom` and `groupQuery` are the
one place that says which grouping an address names: only `checkin` is by
check-in, so a plain address and the older `?group=folder` (`AREAS_PATH`)
are by area. With no areas it is one group with no heading, and so are, by
check-in, the trackers no check-in asks where they are the only group
(`checkinGroups`, spec §10.68). **A tile's
picture** (D-58, spec §10.65; web only, iOS spec 00's I-159) is drawn to fit
(`utils/boardTiles.js#tileModel`), and a goal that adds up over longer than a
week (`outlastsWeek`) starts as its progress (`goalTile`), not the week's
bars. Its owner can pick another: Edit on the board (`Board.jsx`; not on a
custom board) makes every tile a button that opens its pictures
(`TileSheet.jsx`: Progress, This week, Last 12 weeks, This year, Just the
figure, each only where it can be drawn), kept at once as `tile` on the
tracker's record (`trackerStore.setTileView`, which leaves `updatedAt` alone;
absent = drawn to fit, and picking the default takes it away). Ask
`utils/tileViews.js#drawnTile` for a tile of your own tracker, never
`tileModel`, and draw it with `screens/shared/TilePicture.jsx` (architecture
rule 24). The figure is the tile's own whatever the picture, but Progress
brings the goal's. **A yes or no to do so many times a week, a month or a year** (D-74, spec
§10.86; web only, iOS spec 00's I-177) starts as a slot for each time, "1 of 4 this
month", never its streak of whole months: `utils/timesGoal.js#timesReading` is the one
place that says where the period stands, for the tile, the page's head, the rows, Home
and the check-in's card, and it is null for every other goal.
**With Edit on a tile can also be dragged to another place in its group** (D-80, spec
§10.92; web only, iOS spec 00's I-181): `hooks/useTileDrag.js` (a mouse's move, or a
finger held 200ms; the grid's nodes never re-ordered while one is up) over the pure
`utils/tileDrag.js`, and Move earlier and Move later in the tile's sheet for whoever
can't drag. `screens/trackers/moveTile.js` writes a move where that group keeps its
order (architecture rule 32): an area's members, the order a check-in asks in, or,
for the trackers in neither, `position` on the trackers themselves
(`trackerStore.arrangeTrackers`, `utils/trackerOrder.js`), which no copy carries.
Each row reads
its figure and takes its one-tap action; search covers name and
description; archived trackers wait, folded, at the foot, and only there, so
a link to them names the list (`LIST_PATH`). A tracker's page is its
public permalink (`screens/tracker/Tracker.jsx`, `TrackerBody.jsx`, `TrackerFoot.jsx`;
the whole history at `…/history`, `History.jsx`; someone else's tracker is read
only with Track this too, its head saying the figure its tile on their profile
says, from their public entries this week in the index, `RemoteTracker.jsx`
over `utils/friendsProfile.js#trackerHead`). Settings at `…/edit[/:section]`
(`TrackerSettings.jsx`, `settings/Sections.jsx`: Details · How you log it · Goal ·
Metrics · Check-ins · Sharing · From another app · More; Metrics in
`settings/MetricsSection.jsx` and `MetricsEditor.jsx`, D-26) wait for one Save, which writes only
what changed (`hooks/useTrackerSettings.js`, `utils/trackerForm.js`); `inputMethod`,
the rating range, `scale` and a dataset's or game's stored column keys lock once
entries exist (changing them would re-read stored values;
`utils/trackerForm.js#locksFor`). More holds Duplicate (`copyTracker`), Archive or Unarchive,
Export CSV/JSON (`utils/exportData.js`) and Delete, which also deletes the
tracker's entries from the PDS and says how many. New tracker is a flow at
`/trackers/new` (`screens/create/`): What kind (thirteen kinds, plus From another app,
`utils/trackerForm.js#KINDS`) · Details · Goal · When and who, or every setting on
one page at `/trackers/new/all`. **Folders** (`…folder`, embedded member AT-URIs)
are **Areas** in the UI and have a page of their own (see Areas): New area is
made on the list grouped by area (`FolderTools.jsx`, `NewArea.jsx`), a
folder's permalink is its area's page, and a tracker's settings and New tracker
choose its areas.

**The ideas** (P34.1 to P34.4, D-60; first run's chips are D0a, the rest has
no artboard: spec §6 "Ideas", §10.70; in the iOS app too, iOS spec 00's
C-324, its screens only parsed). The tracker ideas first run and New tracker
offer are one catalogue, `constants/onboardingPresets.js`: 169 presets in 24
groups (`PERSONAS`, Fitness to Cutting back, each with the `starter` few an
area template ticks) and Essentials, each a whole tracker, using every kind
there is (workouts, forms, clocks, journals, projects, games, connected
trackers, Books, Films and Coffee). A name never carries its target. **A goal for the
year** is a preset goal `{ perYear }` (35 of them), built when the tracker is
(`trackerDraft.js#presetFields` over `utils/presetGoal.js#presetGoal` and
`utils/yearGoal.js`, both pure; `check-presets`) into D-30's pace goal: a
total to reach by 31 December, planned from today, its target the year's
figure times the share of the year left, as a round figure in the maker's own
unit (`roundFigure`); the whole figure on 1 January; in December, the whole
figure by 31 December of next year; counting from the start day where the
preset reads another app's records (`fromStart`: Books, Films). So a preset's
built goal depends on the day and the unit system: a check or a fixture that
builds one passes `now` and a system. First run's fifteen chips each stand
for a catalogue preset (`utils/firstRunIdeas.js`' `presetId`,
`utils/areas.js#IDEA_PRESETS`, held by `check-areas`), so a chip and the same
idea under More ideas make the same tracker and count toward the same area.
A chip says what it is on a second line (`ui/ChipToggle`'s `sub`, from
`utils/presetNotes.js#presetNote`: "500 km a year", "8 a day", "counts
itself"; the year's rate, all year), More ideas is the groups as chips, one
open at a time (`onboarding/IdeasStep.jsx`), and the last step says under
each pick what will be made today (`trackerForm.js#ideaLine`: "A workout ·
250 km in all by 31 Dec"). New tracker lists the ideas of the kind picked
under the kinds (`ideasForKind`, `kindIdeasTitle`, five then "Show n more";
none for a workout, Books, Films or Coffee: `KINDS_WITHOUT_IDEAS`), and its search
covers `SEARCH_PRESETS` (162). Personal care (`care-*`) is the web's alone: the iOS
exporter leaves it out (iOS spec 00's I-190). Every detail is a default the owner hasn't
reviewed, the lists and their figures first. Preview: `--variant first-run`,
`/trackers/new`.

**Emoji and any colour** (P14.1 to P14.3, D-37; no artboard, spec §3.3 "A
colour of your own", §6 "Emoji and colour", §10.39). A tracker's mark is its
emoji (`icon`), drawn on every screen that draws a tracker
(`utils/trackerGlyph.js#emojiFor`, `screens/shared/TrackerGlyph.jsx`,
`ui/Emoji`): on the colour's tint in a row or a tile, on a white tile on a
solid. One without an emoji wears a stand-in (a word in its name, its sport,
how it is logged, its substrate: `GLYPH_EMOJI`, `SPORT_EMOJI`) and nothing is
written for it. **A new one takes both from its name** (P51, D-77; spec
§10.89): typing "Guitar" in New tracker puts 🎸 on the button and turns the
colour Plum, a third of a second after the last key, and nobody is asked for an
emoji. `utils/trackerMark.js` (pure; `check-tracker-mark`) holds every rule:
`wordMark(name)` reads our own word list (`constants/trackerWords.js`, one line
an emoji; a wrong guess is mended by moving a word there), never the emoji set's
keywords, which are for the sheet's search; `colourForEmoji` is one of the six
labels (`constants/emojiColours.js`, generated, under `PICKED_COLOURS`, set by
hand); `wornMark` says whose pick wins: a pick by hand (`draft.picked`, set
through `form.pickMark`), a workout's, Books' or Films' own, an idea's own while
it keeps its name (`draft.markName`), the name's, the kind's stand-in. Only
`hooks/useCreateTracker.js` asks it, so a tracker that exists never changes by
its name, and neither key reaches the record. It crossfades (`ui/Emoji`'s
`changes`). First run writes both for every idea (`firstRun.js#ideaMark`).
`trackerForm.js#createBlocker`'s `EMOJI_BLOCKER` is only met in the iOS app now
(iOS spec 00, I-179). The emoji sheet (`screens/shared/EmojiSheet.jsx`) searches
every emoji (`utils/emojiSearch.js#searchEmojis` over `constants/emojis.js`), in
nine groups, with suggestions from the tracker's name, and one press uses one and
closes it. The colour is six swatches
and Any colour (`ui/Swatches`' `more`), which opens the colour sheet
(`screens/shared/ColourSheet.jsx`: `ui/ColorField`, Hex, the seven): a hex,
upper case, in the `color` field, which the lexicons already allow, so there
is no lexicon, SQL or consumer change. A legacy hex draws as itself, no
longer as its nearest label. The share card draws a route in a custom
colour's mark (`og/board.js#rolesOf`). A form submitted in a sheet stays in
it (`ui/Sheet`), since both pickers open from inside a page's form. The
sheets' words and rules are `utils/pickers.js` (pure), which the iOS app's
`TrackerPickers.swift` is held to. In the iOS app (P14.4) the
colour sheet is the system's picker (iOS spec 00, C-287, I-135).
Preview: `--variant colours`.

**Logging outside a check-in** is the log sheet (`screens/log/LogSheet.jsx`,
`LogBodies.jsx`, `JournalBody.jsx`; `openLogSheet(trackerUri, { date })`), opened
from a tile behind the tab bar's plus or its More (a tracker picker first), Home's Log
something from 1000px, a tracker's foot, a challenge's
page, a time tracker's Add past, a game's Log a past one and History's Edit. It picks the day (Today, Yesterday or a date), so it logs
past days too. A number tracker writes through `logNumber`, `tapToggle`,
`stepCounter`, `clearDay` and `editDay` (one entry per day); the other substrates
through their rkey-addressed actions below, which the per-day paths refuse.
Another app can write a second record for a day under an rkey of its own, so
`clearDay` deletes every record of the day and resolves to what it deleted, for
Undo (D-59); `{ own: true }` takes only this app's, as a check-in's Undo does.

**Projects** (`…project`, no entries): its `milestones[]` (see Conventions), each
optionally linked to a goal-carrying tracker. On its page: the steps as
checkboxes, a linked step ticking itself (read only, with Relink when the link is
broken), the pace against the finish-by date, and Edit steps (rename, link, unlink,
remove with Undo; Change the order, `screens/shared/OrderList.jsx`) (`screens/tracker/project/`,
`hooks/useProjectSteps.js`, `utils/projectSteps.js`). Project has no goal of its own.

**Auto-tracking (connections).** A **`number`** tracker (Number-only,
`isConnectable`) can pull its data from another collection in the user's own PDS
instead of manual logs, e.g. `app.bsky.feed.post` for "Social posts" or
`fm.teal.feed.play` for "Songs played" (teal.fm's plays are known under two
collections, that one and the older `fm.teal.alpha.feed.play`, both dated by
`playedTime`, the only date a play carries: `utils/connection.js#KNOWN_SOURCES`,
whose iOS copy is `Connections.knownSources`). Config is an embedded
`connection` (`collection` NSID + `metric` count/distinct/sum + optional `field`
dot-path, `dateField`, AND-ed `filters`, plus `connectedAt`/`backfilledAt`; a
path reads through a list, `utils/connection.js#getByPath`, so
`artists.artistName` is each artist of a play, and a play's `artistName`,
which trackers made before 2026-12-31 stored, is read as that path:
`fieldPath`); the
`number` lexicon carries `#connection`/`#connectionFilter`, a filter being
`{ path, op, equals }` with `op` ∈ `eq`/`neq`/`contains`/`exists`/`absent` (string
comparison, arrays element-wise; e.g. count a post only when `embed.$type` is
`app.bsky.embed.external`). `services/connectionService.js` reads the source
with `com.atproto.repo.listRecords` (world-readable, straight from your host), lists
the repo's collections with `describeRepo` (through the backend) and suggests
field paths from a sample
page (`fetchSampleFields` + `utils/connection.js#flattenPaths`); the pure
`utils/connection.js` maps records → one `{date,value}` per **local** day, with an
optional `since` window. `metric:distinct` counts newly seen values per day, so
with a Sum goal it is a cumulative unique total. Connected trackers
**materialize real `…entry` records** (`auto: true`; `backfill: true` for imported
days before `connectedAt`): `trackerStore.syncConnectedTracker` reconciles,
enqueuing only the diffs on the deterministic day rkey through the outbox and
touching only entries it owns (`value.auto`), so manual logs are safe.
**Forward** mode (`since = connectedAt`, deletes allowed in the recent window)
runs after every `load()` (`syncAllConnections`), each source read once however many
trackers count it, and one of three pages or more not at all while the host's proofs for
its first and last key are what they were at the last whole read
(`ownRepo.js#rangeMark`, `state/countedSources.js`), for a day at most, any doubt
meaning read (raise `COUNTED_AS` there with any change to what the same records count
as); **history** mode (the whole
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

**Records that name you** (P43, D-69; web only, iOS spec 00's I-172; no artboard,
spec §6, §10.81). A connection may carry a **`linkPath`** (on `#connection`, the
number and challenge lexicons): it then counts the records in *anyone else's* repo
that name the tracker's owner at that place, asked of Constellation
(`services/linkIndex.js`, the one file that asks it; `constants/links.js`). New
followers is `{ collection: 'app.bsky.graph.follow', linkPath: '.subject', metric:
'distinct', field: 'did' }`. Who they name is never stored, so a copy or a
challenge's template counts its new owner's. `utils/linkSources.js` holds the rules
(pure; `check-links`): `LINK_SOURCES` (followers and mentions), and a record's day
from its key, a TID, so no record is read. **New followers and New follows share a
collection**: ask `isLinked(connection)`, pass whole connections to `knownSource`,
`sourceOf` and `sourceName`, and compare sources by `sourceKey` (architecture rule
28). Someone who unfollows comes off the day they followed; an index that suddenly
lists nothing is a failed read, not none. Likes, reposts and replies you get can't
be counted so: they name a post, not you. Nothing asks the index at a launch with no
such tracker; the privacy policy says when it is asked. Not seen with a signed-in
account over the real index. Preview: `--variant followers` (`"detail:New
followers"`), `--links error|none`.

**Which publications** (P53, D-79; no artboard, spec §6, §10.91; picked on the web
only, iOS spec 00's C-339 and I-182). A tracker of your articles counts every
publication or only the ones picked, one or several, where an article names its own:
standard.site's (`site`) and Leaflet's (`publication`). In the record the pick is an
ordinary condition, `{ path: 'site', op: 'eq', equals, orEquals }`; **`orEquals`** on
`#connectionFilter` (number, challenge; at most 100) is the other values, any of which
will do, read only through `connection.js#valuesOf` (architecture rule 31), so the
counting knows nothing of publications. `utils/publications.js` holds the rules and
words (pure; `check-connection`): one row for a publication its articles name both by
its record and by its web address, and `withoutPublications`, which Track this too and a
challenge's template go through (Duplicate keeps the pick). `hooks/usePublications.js`
reads the list once picking has begun; someone else's publication that you write in is
named from their host, five seconds at most, which the privacy policy says. Changing it
counts the days since `connectedAt` again, older ones only by Bring in past history. UI:
Which publications in `settings/ConnectionFields.jsx`, and a connected tracker's Only in
row. Not seen over a real account. Preview: `--variant publications`.

**Suggested from your other apps** (P20.1 to P20.4, D-45; in the iOS app too, iOS
spec 00's C-314; no artboard, spec §6 "From your other apps", §10.45). First run's
ideas step and New tracker's From another app look at the other apps' records
already in the account's repo and offer trackers that count them: Songs
played (teal.fm's `fm.teal.feed.play`, then `fm.teal.alpha.feed.play`, then
Rocksky's scrobbles: one suggestion for the three), Books and Films (D-31's
trackers), Coffee (D-82's), Episodes watched (Popfeed), Links saved (Semble's link cards) and
Articles published (standard.site), then **New artists** and **New albums**
(D-45 §11, 2027-01-01; web only, iOS spec 00's I-200): the same plays as
Songs played, counted as "How many new ones" (`metric: 'distinct'`) over
the artists' names (`artists.artistName` in a teal.fm play, `artist` in a
Rocksky scrobble) and the album's (`releaseName`, `album`), a name on the
first day it shows up; names and not MusicBrainz ids, which some plays
lack; the row's figure is the different names played in the window ("12
played in the last 7 days · teal.fm"). `utils/appSuggestions.js` holds the
rules and words (pure; `check-app-suggestions`): the catalogue
(`APP_SUGGESTIONS`; an entry's `metric` and each source's `field`),
`suggestionReads`, `suggestionsFrom(reads, { now })`,
`trackedSuggestion` (the same collections counted the same way),
`sameIdea` (the ideas leave out the catalogue's own `music-artists` while New
artists is suggested, by what it counts and not only by its name), `shownSuggestions`, `pastLine`, `pastFor`,
`draftWithSuggestion`. A suggestion goes by the dates INSIDE the records
(`playedTime`, `finishedAt`), never by a collection being in the repo or by
when a record was written, and one a live tracker already counts isn't
offered. Each is a first-run idea (`id: 'app:<key>'`, `asked: false`) whose
`preset.connection` is what the connection form would store, so the tracker
is an ordinary connected one. The read is `trackerStore#readOtherApps`
(`describeRepo`, then at most three pages of each collection the account
holds from the list; null on a failure, never read as none, rule 9; asks
`mayWrite`), behind `hooks/useAppSuggestions.js`, which keeps it in memory
for five minutes and nowhere else. A failed read or being offline shows
nothing. Never ticked for you; three rows, then "Show n more". A tracker
made from one in first run starts with some of its past, brought in quietly
after create (`seedItemsFor`'s `past` → `seedOnboarding`): everything for
Books, Films and Coffee (`backfillConnectedTracker`), the last 30 days for the
others (`importPastFrom(tracker, day)`: `syncConnectedTracker`'s `from`, a
history import of only the days from that one on, which never stamps
`backfilledAt`), so its settings read "The days before · From 1 Dec"
(`connectionForm.js#pastFromOf`, `summaryRows`) with Bring in past history
still offered. In New tracker a press fills the draft
(`settings/ConnectionFields.jsx#SuggestedSources`), and Books, Films and
Coffee turn it into that kind. The form's known sources (`connection.js#KNOWN_SOURCES`)
name Rocksky and Semble, and deliberately not `site.standard.document`,
which the landing's sample shows by its NSID (`check-welcome`). The privacy
policy says what is read. Not checked against a real account. Preview:
`--variant first-run,other-apps`, `--variant other-apps`.

**Time** (`app.ethogram.time`, `sql/022`): Toggl-style sessions on a
start/stop clock, bucketed into per-tracker categories; one input method (`clock`;
the old number-substrate `timer` input is gone). Sessions reuse `…entry` (TID rkey,
`trackerKind:'time'`, `value` in whole seconds, the category in `choice`,
`startedAt`/`endedAt`; a session crossing midnight belongs to `startedAt`'s local
day). The running clock is a PDS singleton, `app.ethogram.timer` (rkey `self`,
consumer-ignored), so it syncs across devices: `state.runningTimer` (loaded in
`load()`, in the snapshot); `startClock` writes the singleton through the outbox,
`stopClock` (single-flight) turns it into the session and deletes it,
`cancelClock` deletes without committing; a start and stop before a sync coalesce
on the `…timer/self` key. **One global clock:** starting any clock stops and logs
the one running. A figure that counts the running clock ticks where it is drawn
(`hooks/useTrackerClock.js#useLiveSeconds(uri)`), never at the root of a screen of
trackers; `useClock()` says which clock runs and doesn't tick. A clock on a
tracker in a space never writes the public singleton: one in your private space has
its own there (D-50), and any other stays on this device (`isLocalClock`, "Only on
this device"). **Double stops:** two
devices stopping the same clock write two sessions sharing its `startedAt`;
`analytics.findSessionConflicts` finds them, `state.timerConflicts` drives a
one-time toast (`ReconcileTimerWatcher`), and `resolveTimerConflict` deletes the
losers. Goals evaluate on summed seconds per local day (`goals.js#resolveSeries` →
`analytics.dailyDurationTotals`): streak, reach (sum or mean), limit; no range.
`utils/duration.js#formatDuration` formats seconds. Challenge-eligible, not
connectable, no photos; XP per active day. The consumer promotes
`started_at`/`ended_at`/`categories`; the MCP server has `log_session`. UI:
`app/RunningClock.jsx` shows the running clock anywhere (at the bottom on a
phone, on the tab bar, a page's own foot or the screen's edge where a page
has neither, `app/usePageFoot.js`; sticky at
the top on desktop, hidden on its own tracker's page: the name
opens the tracker, a category select, Stop); the tracker page's
`screens/tracker/time/` (`TimeTop`: the clock running here or a double stop to
resolve, `ReconcileCard`; `TimeParts`: this week by category, today's sessions;
`TimeFoot`: the category, Start or Stop, Add past through the log sheet);
categories are edited in `settings/CategoryEditor.jsx`, shared with New tracker.

**List** (`app.ethogram.list`, absorbs the old logbook): a timestamped journal
about one subject, input methods note, composer and choice (a fixed `vocabulary`).
Entries reuse `…entry` with a TID rkey, `trackerKind:'list'`, `value: 1` always (so
count/streak/leaderboard math stays uniform), the text in `note` + an optional
`title` (30000 bytes/3000 graphemes) and an optional `choice`. List and dataset
entries take up to 4 images (`#image`: blob ≤1MB + alt; `utils/images.js`
downscales to ≤2048px JPEG and uploads through the BFF, so photo entries need a
connection while text-only ones ride the outbox), shown through public
`com.atproto.sync.getBlob` URLs on the owner's PDS (`resolveImageUrl`, PDS cached
per DID), and offline from the worker's own copy where this device has shown them. Store:
`addListEntry`/`editListEntry`/`deleteListEntry`. Analytics:
`analytics.dailyItemCounts` and `distributionByChoice`. The consumer indexes
`title`/`choice`/`fields` into entry rows; the MCP server's `log_note` targets
list. UI: the journal on the tracker page (`screens/tracker/journal/`: by day, the
photo viewer, Edit through the log sheet, Delete with Undo, or a confirm without
Undo for an entry with photos), and the composer in the log sheet
(`screens/log/JournalBody.jsx`, `hooks/useImageDrafts.js`). Photos on an entry in your
private space (D-50) are read through the backend (`GET /spaces/blob`,
`services/privatePhotos.js`), since nothing public serves them; none in a group's.

**Dataset** (`app.ethogram.dataset`): a typed multi-field tracker, each entry
a row of defined columns (lifts: exercise/sets/reps/weight; a run or a ride is a
workout, a form mode: Workouts, below). The record holds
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

**Games** (`app.ethogram.game`, `sql/023`): a scorecard: `roundFields` (the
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

**Units** (P8.1, D-24, D-25). A number amount (`inputMethod: 'value'`, not
connected) or a dataset number column may name a `dimension` (distance,
elevation, length, mass, volume, temperature, speed: `utils/units.js`). Its
record then stores the base unit at a fixed scale (`unit`/`scale`: metres at 3
for a distance, grams at 1 for a mass…), so any reader gets a true figure, and
the owner may pin a display unit (`unitOverride`, display only, never a stored
figure). How precise it is read and typed is the owner's too (`precision: { unit,
places }`, D-54: whole fl oz; absent, the unit's own places), for whoever reads that
unit: print and step by `units.js#decimalsOf` and `stepOf`, never `decimalsFor`
alone, and round what is typed by `figureHelpers.js#typedPlaces`. Computation (goals,
sums, streaks, series, guardrails, standings) runs on the stored numbers; only printing
and typing convert, through `utils/figures.js` and `utils/figureHelpers.js`, and a
free-text tracker takes its old path untouched (`measuredFigure(...) ?? <the old code>`). Each viewer
reads their own system (`preferences.units`, else the device's region); the
store keeps the units viewer current (`setUnitsViewer` inside `set()`), and an
owner's pin reads only for the owner. Written text is never rewritten; text
composed once (posts, OG cards, invites) is in the composer's units. Every
create and update passes `utils/measureRecord.js#cleanMeasure`, so connecting a
tracker drops its measure. UI: the Units row (`trackerStore.setUnits`,
`utils/youSettings.js#unitsOf`); Measures, Unit and How precise in How you log it
and New tracker (`utils/trackerForm.js#draftMeasure`/`setMeasure`/`setColumnMeasure`/
`setPlaces`, which rounds the goal, targets and picks with it; "Measure as …" from
`units.recogniseUnit`, never applied silently), what it measures locked once logged
(`locksFor`'s `dimension`; the pin and how precise stay open); a form column's three, a total's dimension inferred (`utils/dataset.js#inferRollupDimension`).
Challenges match on the template's `dimension`, never a pin
(`utils/challenge.js#compatibleTrackers`, `joinChallengeByClone`); the AppView
carries `dimension`/`unit_override` and the leaderboard scores only matching
dimensions (`sql/025_units.sql`: deploy it BEFORE the consumer, as
Moderation says for `021`). The MCP server's `log` (and `log_row` on a measured column) takes a
`unit`; Track this too drops a pin, Duplicate keeps it; a CSV export is in the
exporter's units.

**Metrics** (P8.2, D-26). A number amount or counter (connected ones too), a
time tracker or a form may carry `metrics[]` (at most 8, the byte-identical
`#metric` on those three lexicons): each names what it reads (`basis`: the
value, a column, a total, a count of entries, or a ratio of two columns such
as pace and speed), an `aggregation` (sum, mean, max, min, latest) and a
`period` (today, the Monday-start week, the calendar month or year, all
time), with an optional reach target of its own (`goal`: at least or at
most). Derived, never stored: `utils/trackerMetrics.js` works them out
(frozen with `units.js` and `figures.js`; `check-metrics`), computing on
record numbers and printing in the viewer's units (a target stored at
`metricTargetScale`: the tracker's or the column's scale, 0 for counts,
totals and seconds, 6 for a ratio). A duration column reads as seconds only
when its unit is a time unit (min, h, s), so only then are Pace and Speed
offered. A metric naming a column, total or category that is gone is broken:
it computes nothing, screens leave it out, settings say why, and a save keeps
it. The main `goal` stays the only one Home, check-ins, challenges, linked
steps and auto-share read. UI: tiles under a tracker's head
(`screens/tracker/MetricTiles.jsx` over `utils/trackerPage.js#metricTiles`;
rows in the inspector; someone else's and the public page read the owner's
entries through `hooks/useRemoteEntries.js`, only when the record has
metrics or days to chart (D-51), all of them in ranges side by side and kept in
memory for that person's next tracker, `services/theirEntries.js`), lines under a row in Trackers (`utils/boardTiles.js#metricLines`,
`ui/TrackerRow`'s `details`), and the Metrics section after Goal in a
tracker's settings (`settings/MetricsSection.jsx`, `MetricsEditor.jsx`,
`utils/metricForm.js`, through `trackerDraft.js#buildFields`,
`trackerForm.js#settingsPatch` and the one Save). One fact, one place: a tile
or a line that repeats the head's or the row's figure is left out, and the
month heading's total and the week's rows a tile prints yield to it
(`trackerPage.js#figureSpec`, `metricYields`). Duplicate and Track this too
keep metrics, a challenge's template never carries them, and connecting
re-writes their targets on the amount. New tracker has no Metrics section;
a workout starts with its sport's default metrics (Workouts, below). Nothing
server side (the consumer, SQL, AppView and MCP are unchanged). Preview:
`--variant metrics` (Run, Strength, Reading, and a new form, Ride).

**Pace toward a goal** (P9.2 and P9.3, D-30). A reach goal that
builds over time (a total in all, a count of entries, rows or matches, a
latest reading; not an average, a total per period, a per-day reading
such as a counter's or a daily cadence's unless it comes down, nor a
workout's moving time: `utils/goalPace.js#buildsOverTime`) may carry By
when (`goal.deadline`) and checkpoints (`goal.checkpoints[]`, at most 12,
the `#checkpoint` def `{ value, date?, name? }`), and a total or a count
may count only from its start (`goal.countFrom: 'start'`, knownValues
`all`, `start`, absent = all), all three byte-identical on the five
`#goal` copies (the challenge's `#goal` carries none), with
`goal.startDate`, the plan's start, stamped when the first is set and
re-stamped by a copy or Start again. Days are stored as the day's noon UTC
(`dates.js#dayStamp`, read by `stampDay`). The goal engine reads
`countFrom` itself (`goals.js#countFromDay`: entries before the start
day's are left out of `deriveReach` and `goalSeriesDays`, the tracker's
`createdAt` when there is no `startDate`), so every reader of the goal's
status agrees. `utils/goalPace.js` holds every pace rule (pure;
`check-goal-pace`): the plan (`goalPlan`) runs from where the goal stood
on its start day (0 counting from it) through each dated checkpoint (one
missed bends the line through where the goal stood on its day) to the
target at the deadline, or with no deadline to the last dated checkpoint
(`plan.end`), a dated point at the end of its day; on pace or behind by
how much (a count in whole numbers), At this rate once a tenth of the
plan has gone (3 to 14 days) and only where it agrees with the pace,
To get there (`rateWords`), each checkpoint Reached, next, or Missed by,
Start again (`canStartAgain`, `restartedGoal`, `startAgainGoal`,
`startAgainWords`: the same plan from today or the day after a date gone
by within the month, whole months kept, counting from the new start), and
the words (`paceNote`, `paceLine`, `paceShort`, `paceRows`,
`checkpointRow`, `paceMark`, `challengePaceWords`); the figure formatter
is passed in (`trackerPage.js#goalFigureWords`), so it imports no page
words. The goal's figures move together (`mapGoalFigures`), and a
checkpoint at or past the target, dated after By when or before the
plan's start, or not past one dated before it, blocks Save
(`checkpointIssuesFor`, `checkpointProblem`,
`trackerForm.js#CHECKPOINT_BLOCKER`). The goal form keeps a reach's
cadence and a reading's period it doesn't show (`goalForm.js#keptShape`).
Derived, never stored; nothing server side (the consumer, SQL, AppView
and MCP are unchanged). UI (no artboard; spec §6 "Pace toward a goal"):
Counts (Everything, This year or From a date), By when and Checkpoints
under the goal's amount in a tracker's Goal section and New tracker's goal
step (`settings/GoalPlanFields.jsx` in `GoalFields.jsx`, over
`goalForm.js#formBuilds`, `formCanCountFrom`, `checkpointIssues`,
`nextCheckpoint`; `?add=checkpoint` opens it with one added). **This
year** (P9.4, D-30 §14; web only, iOS spec 00's I-151) is a yearly goal
with no date to pick: the same stored goal, counting from 1 January to
reach by 31 December of the year it is picked in, with From and By when
not shown. It is a choice of Counts and never a period beside a day, a
week and a month: the lexicon's `period` is a closed list with no year,
and it does not start again by itself (Start again does). Every rule is
`goalForm.js` (`countsPatch`, `formCounts`, `formIsYearly`, `yearDays`,
`yearGoal`): leaving This year puts back what the form held before it
(`yearPrev`), so a choice is the same however it was reached (Counts is a
radio group, and the arrow keys pass through the one between); a goal
whose two dates are this year's ends reads back as This year
(`goalFormFrom`'s `{ now }`), last year's as the dates it has. Books and
Films start their Reach on it, at 12 (`GoalFields.jsx#startGoal`, not
`trackerForm.js#defaultGoal`, which the iOS app ports); the goal's
words end "by 31 Dec" or "from 1 Jan to 31 Dec" (`goalText.js#goalSpan`,
`trackerForm.js#goalLineFor`); a number tracker's head says "Since 9 Oct"
for a goal counting from a date, the pace in its note and marks the bar
(`trackerPage.js#heroModel`, `ui/ProgressBar`'s `mark`); Pace and
Checkpoints after the metric tiles, with Start again (Undo) and Add
(`trackerPage.js#goalPlanSections`, `TrackerBody.jsx#GoalPlan`; a metric
tile repeating the plan's figure left out, `planFigureSpec`); the pace in
a few words (`goalPace.js#paceShort`, `trackerPage.js#paceClause`,
`paceReading`) on Trackers' rows and board tiles (`boardTiles.js`), Home's
rows (`homeModel.js#trackerSubtitle`), the check-in's card and summary
(`checkinFlow.js#cardMeta`, `answerReading`; "past 31 Dec" alone only
after a line printing "of 24 books", `paceReading`'s `line`); a
checkpoint reached toasts (`completions.js`' `checkpoint` events,
`app/effects/GoalWatcher.jsx`; an edit to the goal is never a completion,
`goalSignature`); a
challenge counting up to a target says your pace under your figure and on
Home's card (`challengeView.js#paceLine(v, status, lifecycle, now, {
withTarget })`, `groups.js#challengeFigure`, `Challenge.jsx`,
`HomeChallenge.jsx`). Someone else's tracker doesn't say it (spec
§10.33). Preview: `--variant pace` (`detail:Books`, `detail:Sketchbook`,
`detail:Films`, `settings:Books/goal`, `checkin:evening`).

**Private fields** (P8.3, D-26). A form (dataset) column's `#field` may carry
`visibility` (`public`, `unlisted`, `private`: knownValues, absent = public),
in the tracker's three words and never more visible than its tracker (on an
unlisted tracker a public column reads off your profile; in a space every
column is private and the control isn't offered). Number and time trackers
have none, and the challenge's and game's `#field` copies never carry it. Off
your profile keeps the value in the public entry but off the broadcast
surfaces (the Friends feeds and their cards, Activity, public profiles and
their tiles, Bluesky posts, OG cards). A private value never enters a public
record: a row with private values is two records, the public `…entry` and its
part, an **`app.ethogram.entryPart`** in the owner's personal space (skey
`self`) with the SAME rkey, `{ entry, tracker, fields, createdAt }` (and,
P8.6, a workout's private `route`: Routes, below); the part
names the entry, never the reverse (the leak rule). `utils/fieldPrivacy.js`
holds every rule (pure, frozen with `units.js`, `figures.js` and
`trackerMetrics.js`; `check-private-fields`): `splitRow` and `resplitRow`
(a write splits by the CURRENT visibility; rows already written keep where
their values are until edited), `partFor`, `joinEntryParts` (the owner's
load joins each part to its entry by rkey after the outbox overlay, so the
owner's screens, metrics, goals, exports and History read whole rows; a
joined row carries `part`, and `publicValueOf` and `unjoinRow` give the
stored records back), `broadcastFields`, `broadcastRows` and `viewerRows`
(what others read), `metricVisibility` and `metricVisibilityWords` (a metric
or a total is as private as its most private input), `challengeCountProblem`,
`privateInputLocks` and `cleanFieldPrivacy` (the store's backstop at create
and update). The store's `addRow`, `editRow` and `deleteRow` route both
records through the outbox, the part keyed to the personal space
(`privatePartSpace()`: null where spaces don't work or it isn't made; the
store never makes it, settings' Save and New tracker call
`ensurePersonalSpace`); `state.entryParts` is persisted on the owner's device
only, and `state.partsAt` (the parts read whole this session, never from the
snapshot) gates an edit that moves a private value. Deleting a row deletes
its part only when the store holds it (never blind; its Undo puts it back),
deleting a tracker deletes its parts, a part whose tracker is gone is left out
by a whole load and deleted by the next that finds it so
(`trackerStore#stillGone`: another device may make both while this one reads),
and a part whose entry is gone is kept, never joined and never deleted (an
orphaned part is private and read by nothing). Each row write queues its entry and its part
in one outbox transaction (`enqueueBatch`), the part op's `versions`
tagged with the entry op's `since`. The drain sends a part only after its
entry's and its tracker's queued writes, never while those keep failing,
and an entry write refused for good decides its live part op: the
versions that rode with refused writes go, the newest one tagged 0 (the
host's part, or one written alone) or riding with a write that landed is
sent, merged with any later one whose write's answer never came, and a
write that may have landed keeps its own (`drainOrder`, `partDecision`).
Enqueue refuses a part bound anywhere but the
personal space or an entry gaining a private value. Where spaces don't work,
a private column's input is locked with its reason and its value is never
written public. Names, units, goals and metrics stay in the public tracker
record. A challenge can't count a private column or total
(`compatibleTrackers`; a joined one stops counting, with
`utils/challenge.js#challengeStoppedWords`). Duplicate keeps a column's
visibility; Track this too and a challenge's template drop it. Nothing server
side: the consumer, SQL and AppView only ever see the entry. UI: Who can see
it ends each form column's card (`settings/WhoFields.jsx#ColumnVisibility` in
`FieldsEditor.jsx`, over `utils/trackerForm.js#COLUMN_VISIBILITY`,
`columnVisibilityChoice`, `pickColumnVisibility`, `columnChoiceWords` and
`columnMovedNote`), a metric's reading line
(`MetricsEditor.jsx`, `utils/metricForm.js#metricPrivacyLine`), the locked
inputs in the log sheet, History's edit and the workout card, locked with
their reason where the part can't be written (`hooks/usePrivateInputLocks.js`,
`utils/rowLocks.js`, asserted by `check-checkin-flow`), a private metric's
tile waiting for the parts, or saying they aren't available here
(`TrackerBody.jsx` and `TrackerListRow.jsx` over
`usePrivateInputLocks.js#usePrivatePartsHold` and
`fieldPrivacy.js#privatePartsHold`), the summary's privacy line naming a
form's columns (`checkinFlow.js#privacySentence`), someone else's view
(`RemoteTracker.jsx`), the broadcast surfaces
(`utils/feedItem.js#broadcastItemFields`, `friendsFeed.js`,
`shareText.js#datasetShareLine`, `shareBoard.js#chartHeldBack`), Settings →
Private spaces listing and counting the forms whose private columns it keeps
(`utils/spacesView.js#formsWithPrivateColumns`, `personalWords`), goals,
linked steps, Export and Your data waiting for the parts
(`trackerStore#getPartsState`, `usePartsState`, `utils/project.js#goalPartsHold`,
`completions.js#completionSnapshot`, `exportData.js#accountPartsHold`), the
tracker page's column line (`trackerPageLog.js#columnPrivacyNote`), Agent
access, Your data's `entryParts`
and the MCP server. `docs/SPACES.md` "Private fields" has the rest. Preview:
`--variant private-fields` (brings metrics; with `--spaces`, or `--spaces off`
for a device where spaces don't work).

**Areas** (P8.4, D-27; it supersedes D-13's "no folder screen"). The UI says
Area and Areas wherever it said folder; the record (`app.ethogram.folder`,
its `members` the trackers and challenges in order), the collection, the code
names, `?group=folder` and the `/folder/*` redirect keep "folder". An area is a
public folder in your repo (`utils/areas.js#isAreaFolder`); a group's
descriptor folder never is, and is never listed, opened or offered. A public
folder never names a space tracker (the leak rule), so an area holding trackers
from the personal space keeps its WHOLE ordered member list in a
**`app.ethogram.folderPart`** there (skey `self`) with the folder's rkey,
`{ folder, members, createdAt, updatedAt? }`: the part names the folder, never
the reverse. `utils/areas.js` holds every rule (pure, frozen with
`fieldPrivacy.js`, `trackerMetrics.js`, `units.js` and `figures.js`;
`check-areas`): the join (`joinedOrder`, `areaMembers`: the part's order, a
public URI in it only while the folder still lists it, then the folder's other
members; a personal-space tracker not loaded keeps its slot as `unavailable`
until the personal space's trackers are read whole), the split (`splitMembers`
by `privatePartSpace()`: the folder gets the public subsequence, the part the
whole order when any member is private; with none the part held is deleted;
with no part space only the folder is written and the part is kept), the gate
(`areaPartGate`: `ready`, or `loading` before this session has read the parts,
`unavailable` where they can't be: no part write until `ready`, except a new
area's, put with its folder), the words, the templates' checklist and first
run's areas. The store routes it:
`state.folderParts` (persisted on the owner's device only, kept where spaces
stop working) and `state.folderPartsAt` (never persisted), read from the
personal space with the other space data (`spaceService.loadSpaceBundle`,
`mergeSpaceData`); `setAreaMembers(folder, order)` is the one members write,
and `createFolder`, `createArea`, `seedArea`, `updateFolder`,
`toggleFolderMember`, `deleteTracker`, `deleteChallenge`, `leaveChallenge`
(someone else's; those three through `dropFromAreas`) and first run go through
its split; edits start from `areaMembersOf(folder).order`; `folderPartOf`,
`areaGateFor`, `areasContaining`, `useAreaPartsState`. Deleting an area deletes
its part where the gate is `ready` (Undo through `restoreArea`), a whole load
leaves out parts whose folder is gone and the next one that finds them so
deletes them (`stillGone`; not while the folder's delete is queued, nor one
this session's Undo may need), the folder and its part are queued in one
outbox transaction, the drain sends a part only after its folder's write (a
refused one decides it as a row's: `partDecision`), and enqueue refuses a folder naming a space URI or a part bound anywhere but the
personal space. XP counts folders, never a part. Nothing server side: the
consumer, SQL, AppView and MCP only ever see the folder. Templates:
`constants/areaTemplates.js` (`AREA_TEMPLATES`, one per first-run persona but
Essentials, 23 since D-60, named for what it holds, Training to Cutting back,
its checklist opening with the group's `starter` ticked, then its `EXTRA`
list, `persona: null`, so first run never makes them: Running, the Running
workout with Resting heart rate, Sleep and Race training plan, and Cycling,
the Cycling workout with Resting heart rate, Sleep and Bike maintenance, a
new journal preset, `cycling-maintenance`; P8.7;
`getAreaTemplate`).
UI: the area page at your own folder's permalink (`screens/area/Area.jsx`,
`AreaSheets.jsx`, `hooks/useArea.js`; through `app/RecordRoute.jsx`, a page
further in from Trackers grouped by area, `app/nav.js#openArea`): the head
(name, description, "5 trackers and 1 challenge"), the trackers as Trackers
draws them (`TrackerListRow.jsx`) and the challenges with their standings
(`Groups.jsx#ChallengeRow`), Edit (Move up, Move down, Remove with Undo, Add
trackers and challenges with Trackers' search), More (Edit details, Open on
Trackers, Delete area with Undo), the empty state ("Add trackers to this
area"), and the lock line for private members with `SPACE_COPY.notEncrypted`;
someone else's folder opens their profile, signed out it is the sign-in
(D-22), and a missing one uses `MissingRecord` (rule 9). Trackers grouped by
area links each heading to its page (`utils/boardGroups.js#folderGroups` joins
the parts); New area (`screens/trackers/FolderTools.jsx`, `NewArea.jsx`:
Start empty or a template, "You have Water: it joins the area.") opens the
new area's page; a tracker's settings and New tracker choose its areas
(`settings/WhoFields.jsx#FolderChoice`, `utils/trackerForm.js#folderChoices`);
first run makes one area per template two of its picks come from
(`utils/firstRun.js#areaWrites`, one line on its setup step). `docs/SPACES.md`
"Areas" has the rest. Preview: `--variant areas` with `--spaces` (Body holds
Resting pulse through its part; `area:Body`).

**Workouts** (P8.5 and P8.7, D-28). A
workout is a FORM, not a kind of its own: an `app.ethogram.dataset` with
`entryMode: 'workout'` (knownValues `generic`, `workout`; absent = generic)
and a `sport` (knownValues `run`, `ride`, `swim`, `walk`, `hike`, `row`), as
Cricket is a mode of games; the challenge's `#template` carries both. No new
collection, no SQL, no consumer change. `entryMode` is fixed at create
(`trackerForm.js#locksFor`; the store's `updateTracker` keeps the stored
one); the sport is editable and never changes a stored figure. Its columns
are the known workout fields, each optional, with FIXED keys, types and
units: `distance` (distance, metres at 3), `moving` (duration, whole
seconds), `elevation` (elevation, metres at 3), `hr` and `hrMax` (bpm),
`cadence` (the sport's spm, or a ride's rpm; none for a swim), `calories`
(kcal); turned on and off, never renamed or retyped, no columns of its own
and no totals (its figures are metrics). Its entries are form rows (no
`value`; an import, P8.6, carries `startedAt`/`endedAt`, a manual log
neither), so challenges are on-device self-progress, XP is per
active day and P8.3's column visibility applies (heart rate has no default:
it is picked where the workout is made, D-35). `utils/workout.js` holds the model (pure;
it imports only `scale.js`, `format.js`, `duration.js`, `figures.js` and
`units.js`; frozen with `units.js`, `figures.js`, `trackerMetrics.js`,
`fieldPrivacy.js` and `areas.js`; `check-workouts`): `SPORTS` (each a
`label`, `name` Running to Rowing, `noun`, `plural`, `past`, `question`
"Did you run today?", `none` "No run today", `figure` pace or speed,
`paceDistance` (per km or mi; a swim's 100 m or 100 yd; a row's 500 m),
`distanceDisplay`, `cadenceUnit`, `defaultColumns`, `weekly`),
`WORKOUT_FALLBACK` for a sport the app doesn't know ("workout"),
`WORKOUT_FIELDS`, `isWorkout`, `sportOf`, `workoutColumns`,
`orderedColumns`, `isMovingField`, `parseMoving` and `movingText` (a clock:
"52:10"), `paceOf`, `speedOf`, `rowFigure` ("10.2 km · 52:10 · 5:07 /km";
null for anything else, so a plain form keeps its line), `workoutBests`,
`defaultMetrics` (this week's distance, the pace or a ride's speed this
month, the longest, the count this week), `metricsForSport` and
`weeklyDistanceGoal`. A swim's and a row's distance reads in m or yd for
every viewer by their system (`units.js#SPORT_DISTANCE_UNITS`, not a pin;
the owner may pin Distance's unit in settings, read only by them, D-25),
and a workout's distance drops trailing zeros ("10 km"). UI
(no artboard; spec §6 "Workouts"): New tracker's tenth kind, A workout
("Runs, rides, swims", the run glyph; A form's line is "Lifts, meals"),
whose sport is asked inside step 1 (`screens/create/Steps.jsx#SportGrid`,
`trackerForm.js#pickSport`, seeding the `workout-<sport>` template's name,
columns and metrics; the typed idea search leaves the templates and Bike
maintenance out, `onboardingPresets.js#SEARCH_PRESETS`), so there are still four steps; the columns checklist
(`settings/WorkoutEditor.jsx`, `trackerForm.js#workoutColumnChoices`,
`setWorkoutColumn`) with each column's Who can see it; a Reach starting on
a weekly distance; Sport in a tracker's Details (`DetailsFields.jsx#SportField`,
`trackerForm.js#setSport`: it re-words only untouched default metrics and a
cadence not yet logged). The page (`screens/tracker/WorkoutParts.jsx`,
`utils/trackerPage.js#workoutWeek`, `workoutBestRows`): the head "This
week", "27.5 km", "4 runs.", the default tiles less what the head says,
Best's Fastest (and Longest when no tile shows it), no Last session,
History's one-line rows, "Log a run". The log sheet
(`screens/log/LogBodies.jsx#WorkoutBody`): the day, Distance, Moving time
(h:mm:ss, mm:ss or minutes, `dataset.js#movingError`), the other columns,
photos, the note, "Log the run". The check-in's card (`screens/checkin/WorkoutForm.jsx`,
`utils/checkinFlow.js`): "Did you run today?", "No run today", the rows as
lines, Same again, "Add another run", "Log 2 runs". Elsewhere it reads as a
form in its sport's words: Trackers' row, the board tile and Home "27.5 km
this week" (`trackerPage.js#workoutRowWords`), the Friends card and Activity
from public columns only, the summary's post "Ran 10.2 km in 52:10"
(`shareText.js#datasetShareLine`), a CSV's "moving (seconds)", and
Discover's A workout after A form (`friendsProfile.js#DISCOVER_KINDS`). A
challenge's template keeps `entryMode` and `sport`, its clone gets the
sport's default metrics (`challenge.js#templateFromTracker`,
`joinChallengeByClone`), joining with yours takes a workout of its sport
(`compatibleTrackers`), a count reads "Most runs" (`groups.js#metricOf`
carries the mode and sport to the rules step) and a goal on the moving
time reads and is typed as a time, "Reach 5h" (`groups.js`,
`challengeEdit.js`, `trackerForm.js#goalLineFor`, `GoalFields.jsx`);
Duplicate and Track this too keep both; it is never connected. The MCP
server's `list_trackers` reports a workout's `entryMode` and
`sport` and `log_row` takes `moving` in whole seconds; Agent access names
a workout's sport. Templates (P8.7): `workout-run` to `workout-row` in
`constants/onboardingPresets.js` (no goal; first run's Athlete persona is
unchanged) and the Running and Cycling areas (Areas, above).
`docs/tracker-framework-build-spec.md` §10 has the record. Preview:
`--variant workouts` (Running, Cycling and Pool swims; `detail:Running`).

**Routes** (P8.6, D-28 decisions 2 to 4). A workout keeps no
route until its owner turns routes on in How you log it (Routes: Off,
Public, A private space; `settings/WorkoutEditor.jsx`,
`WhoFields.jsx#RoutesChoice`, `trackerForm.js#routeChoice`, `setRoutes`,
`routePublicWords`, `ROUTE_PRIVATE_WORDS`, `ROUTES_UNAVAILABLE_NOTE`,
`routesMovedNote`): the dataset's `routes` (`#routeSettings`, `{
visibility: 'public' | 'private' }`, absent = off), never offered in New
tracker or on a tracker in a space (`workout.js#cleanRoutes` drops it
there), applying to workouts written from then on (routes already written
stay where they are, said in one line); Duplicate keeps it, Track this too
and a challenge's template drop it. A route is a simplified line, never the
full track: `route.js#storedRoute` is its only producer, Public `{
polyline, trimmed: 500 }` in the entry (`#route`: Google's encoded
polyline at precision 5, at most 500 points, maxLength 7200), the first and
last 500 m cut off along the path AND as the crow flies from the original
ends; A private space `{ polyline }`, whole, only in the row's
`…entryPart` (`fields: []` when that is all it holds; P8.3's split:
`fieldPrivacy.js#splitRow`'s `entryRoute`, `partRoute` or `routeDropped`),
never in the entry; where the part can't be written no route is saved
anywhere, never a public one (`trackerStore#routeWriteState`,
`useRouteWriteState`). The full track (every point, its time, its heart
rate) lives only in memory while a file is read: never the outbox, the
snapshot, localStorage, a URL or a post. `utils/route.js` (pure, its only
import `tid.js`; frozen with `routeParse.js`, `workout.js`,
`fieldPrivacy.js`, `units.js`, `figures.js` and `trackerMetrics.js`;
`check-routes`) holds `simplify`, `trimEnds`, `despike` (the bad fixes at
either end), `inTimeOrder`, `clearOfEnds`, the polyline codec,
`coarseRoute` (the OG card's), `projectRoute`, `importRkey` (a TID from the
start and the source's hash, `tid.js#tidFrom`), `importTimes`,
`sameWorkout` and `sameDistance`; the readers are `utils/routeParse.js`
(pure, its only import `route.js`, imported only by the import: its
worker, the worker's fallback in `services/routeFiles.js`, and
`workoutImport.js` for a file's line, `fileProblemLine`; so the app's first
chunk never carries them): the GPX
tokenizer and the FIT decoder (`parseGpx`, `parseFit`), `summarise` (a
row's figures in base units), `sourceIdOf`, `sportFromFit`,
`previewWorkouts` and `FILE_PROBLEMS`. The public trim drops the bad fixes
at either end, reads the points in time order and cuts until the line is
500 m as the crow flies from every point of the first and last 10 points
and 30 s (about 550 to 750 m in practice). Only
an import writes a route; the log sheet and a manual log never carry one,
and an edit keeps a stored route, `auto` and the times as they were.
Import from a file: Import beside Edit on your own workout's page
(`openImportSheet`, an app overlay `import` that holds an app update while
it has workouts; `screens/tracker/workout/ImportSheet.jsx`,
`hooks/useWorkoutImport.js`) reads GPX and FIT files, several at once, in
a Web Worker (`services/routeFiles.js#readWorkoutFiles`,
`services/routeParse.worker.js`; only previews come back), lists them
(`utils/workoutImport.js#importCandidates`: newest first, the day, the
row's line, its route, "This is a ride.", "Already here." (also a run
logged by hand that day within 2 %), "Already in Cycling.", "Also in
pauses.gpx." (the same workout from another file in the batch), a line
naming a file that can't be read, "…: it’s too big to read in this
browser." for one over `routeFiles.js#MAIN_THREAD_MAX_BYTES` where there is
no worker; `check-workout-import`) and writes the
picked through `trackerStore#importWorkouts(tracker, workouts, { now })`:
the deterministic rkey (re-importing upserts, never duplicates; an rkey
another tracker holds is skipped, `heldEntryRkeys`), `auto: true`,
`backfill: true` when it started more than 48 h before, `startedAt` and
`endedAt`, `createdAt` = `startedAt`, only the columns the tracker has on
(`workout.js#importFields`), the route as the tracker's routes say; a
held row keeps its hand-added note, title and photos, and its route where
it is (a re-import never moves or deletes a saved route). Drawing, no
basemap: `ui/charts/RouteLine.jsx` through `screens/shared/RouteFigure.jsx`
(an SVG line in the tracker's colour, a ring at the start and a dot at the
end, `role="img"` named "Route of the run on Saturday, 10.2 km"; no tiles,
nothing fetched) on the page under the head (`trackerPage.js#latestRoute`),
History's rows, the board tile (`boardTiles.js`' `chart.route`), the owner's
check-in summary, and for a PUBLIC route only the Friends card and Activity
(`fieldPrivacy.js#broadcastRoute`, `friendsFeed.js#cardRoute`, FeedCard's
`media`) and the summary's OG card (`og.js#ogRouteParam`, a coarse line in
the tracker's colour, `docs/OG.md` "The route"); someone else's tracker page
draws none. The AppView: `sql/026_routes.sql` (a nullable `route` text
column on `trackerapp_entry_records`, the polyline only; apply it BEFORE
the consumer), the consumer's entry mapping (`route:
record?.route?.polyline`), `feedService.enrichEntries` reading it from the
record. A route is no figure, so XP, challenges, metrics, goals, the CSV
and Agent access are unchanged by it; an import is `auto`, so it scores
half of what a hand-logged row does (`leveling.js#dayXp`) and nothing when it is `backfill` (spec §10.31);
Your data's JSON has the entries' public routes and the parts' private
ones. A workout imported from a file answers that day's check-in card
when the check-in is opened (D-19, `hooks/useCheckinFlow.js`: an `auto`
row, never a backfill; one import answers one check-in), so the summary
draws its route. The native companion app (HealthKit,
Health Connect) is planned, not built: `docs/design/companion-app.md`.
`docs/SPACES.md` "Private fields" and the build spec §10 "Routes" have the
rest. Preview: `--variant routes` (with `--spaces` or `--spaces off`;
`detail:Running`, `detail:Cycling`) and `--upload`.

**Books and films** (P10.1 to P10.4, D-31). A book's place is kept by
percent or by page (P10.4, D-31 §7, web only: the sheet's "Keep your place
by", `library.js#setBookMeasure`; a percent is Bookhive's own
`bookProgress.percent`, the pages kept, the page number gone only on a
switch from Page, nothing of ours added to the record), and your own Books
page shows the books in progress on its head: the figure stays the books
finished, `heroModel`'s `progress.partial` (from `ctx.underWay`,
`libraryStore.js#useBooksUnderWay`) is drawn by ProgressBar's `partial`,
and the note says "1 in progress, 35% read.". No log of each update yet
(plan P10.6), and not in the iOS app (P10.5). Two kinds that keep their
records in another app: **Books** in Bookhive (`buzz.bookhive.book`) and
**Films** in Popfeed (`social.popfeed.feed.log`, `…review`, `…list` and
`…listItem`: the diary, and the Watched Movies and Movie Watchlist lists).
Each is a connected `number` tracker whose connection is fixed at create
(`utils/library.js#libraryConnection`, read back by `libraryOf`): Books
counts a book on the local day its `finishedAt` names, Films a film on its
`experiencedOn` (a bare date read as that local day,
`connection.js#recordLocalDate`), so goals, streaks, metrics, challenges
and XP are any connected tracker's, and an edit made in Bookhive or Popfeed
comes back on the next load. No lexicon, collection, SQL or consumer
change. The partner's record is the truth: it is written over the network,
never the outbox, read-modify-write keeping every field this app doesn't
know, with `swapRecord` (architecture rule 16: built only in
`utils/library.js`, `bookRecord`, `planFilmSave`, `planFilmDelete`,
`planUnwatchlist`, `listRecord`; written only through
`services/libraryService.js#runOps`, a few ops in order, new records alone
in one `applyWrites`, the records it made undone when one fails), never an invented id (a
book's `hiveId` comes from Bookhive's
own search), one record per book and one list item per film per list. A save shows what the
host answered and counts only
the days it changed (`syncLibraryCount`'s `was`), then the library is read again behind it,
which counts the rest; given while that tracker's source is being asked about or read, it
is counted when that ends (`trackerStore#syncOver`); an edit names the version its form was
made from, so the host
refuses a save over what the other app changed meanwhile. A cover is kept at about 800 px,
and one in a list is Bluesky's small copy where the account is on one of Bluesky's hosts
(`utils/bskyPictures.js`), else the host's own file. Stars are half stars, 1 to 10 in the
record (`ui/StarRating`, `starText`). Sign-in asks for write access to both
(D-33); a session from before that gets it by the step-up
(`useWriteAccess([nsid…])`; both apps in `backend/lib/scopes.js#INTEGRATIONS`).
Never in a space (`trackerForm.js#createBlocker`): the records are public in
their app whatever Who can see it says, and the sheet says where it is
saved. Search: `services/catalogService.js` (Bookhive's
`buzz.bookhive.searchBooks`, Wikidata's SPARQL for films with a TMDB id; no
TMDB, so a film has no poster, spec §10.34), `hooks/useCatalogSearch.js`.
The records are read each time a page or a sheet opens
(`state/libraryStore.js`: `useLibrary`, `loadLibrary`, `saveLibrary`,
`resetLibraries` on sign-out; `listAll` pages up to `MAX_PAGES`, never
read as none on a failure, rule 9). UI (no artboard; spec §6 "Books and
films"): New tracker's two kinds after A game, Books ("Kept in Bookhive")
and Films ("Kept in Popfeed"), with "Count the books you’ve already
finished" on at the start (`trackerForm.js#KINDS`, `pickLibrary`,
`logsItself`); the page's head reads the year with no goal ("This year",
"5", "books", "1 this month.", `libraryHero`), the foot "Add a book" or
"Log a film", and the shelf or the diary and watchlist under it
(`screens/library/LibrarySection.jsx`, `LibraryParts.jsx`, `Cover.jsx`;
`bookShelf`, `filmDiary`, `filmWatchlist`) in place of the history; the
sheet (`openLibrarySheet`, an app overlay; `LibrarySheet.jsx`,
`BookSheet.jsx`, `FilmSheet.jsx`, `LibraryDraftFields.jsx`,
`hooks/useLibrarySheet.js`) finds the work and writes its shelf, dates,
pages, stars, review, owned, or a film's day, stars, review, spoilers,
rewatch and watchlist. Trackers' row, Home's row and the board's tile read
"5 books this year" (`libraryRowWords`, `libraryTile`), never "automatic",
and the one tap is Add or Log (`oneTap.js`' `library` action, opening the
sheet). `docs/books-and-films.md` is the study behind it. Preview:
`--variant library` (`detail:Books`, `detail:Films`; the searches faked,
`--writes` shows a save); `check-library`.

**Coffee** (P56, D-82; web only, iOS spec 00's I-184; no artboard, spec §6
"Coffee", §10.94). The third library, by every rule above: brews, beans, roasters,
brewers, grinders and recipes in Arabica's own collections
(`social.arabica.alpha.*`, `library.js#ARABICA`), its tracker counting every brew on
its `createdAt`. Four things are its own. **It is a count by the day**: whatever
reads Books and Films by the year asks `library.js#yearlyLibraryOf`, never
`libraryOf`, so its head, row, tile, trends and month are an ordinary count's.
**Its rules are two pure modules**, `utils/coffee.js` (what the page reads) and
`utils/coffeeEdit.js` (the sheets' drafts and every write), neither in the app's
first file; each planner returns a plain list of ops (`saveLibrary` takes anything
else for nothing to do), and a field nobody changed goes back as it was stored
(Arabica keeps whole grams for a dose, tenths for a yield and a recipe, a
temperature in either unit). **The permission is asked at the first save**
(`INTEGRATIONS.arabica`, never at sign-in), before anything is typed. **What a brew
names is made with it**: a new bag, brewer or grinder goes in the brew's commit, a
roaster is matched by name, and what brews use can't be deleted. A new brew starts
from the last one's setup, never its time, stars or notes. UI:
`screens/library/CoffeeParts.jsx` (Your brews, Beans, Gear), `BrewSheet.jsx`,
`BeanSheet.jsx`, `GearSheet.jsx` over `CoffeeFields.jsx#useCoffeeSheet`;
`openLibrarySheet(tracker, { uri, add: 'bean' })`. No real account has used it.
Preview: `--variant coffee` (`detail:Coffee`), `--variant coffee-new`;
`check-coffee`.

**Boards (custom dashboards).** An `app.ethogram.dashboard` record holds a
title and an **ordered array of widget AT-URIs** (the folder pattern); each
`app.ethogram.dashboard.widget` backlinks to its `dashboard` and the
`tracker` it charts, with a `type` (heatmap/line/area/bar/stat) and an embedded
`config` (rangeDays, period, aggregation, stat, showGoal, color). Both are
personal report records the consumer ignores, kept in the offline-first store
(`createDashboard`/`createWidget`/`reorderWidgets`/…). A new
board is kept in the personal space where this sign-in can (D-50); a public one moves
there whole when a private tracker is put on it (`boardTakes`, `moveBoard`), since no
public chart may name a space tracker. The pure `utils/analytics.js` maps entries → real (unscaled)
series, period buckets and calendar cells, `utils/metrics.js` gives streak/rate
stats, and `utils/charts.js` + `utils/dashboard.js` pick each tile's words and
drawing, worked out once a chart by `hooks/useChartModels.js`. UI: the Board Select on `/trackers/board` (`?board=<rkey>`, D-4): New
board, Rename, Delete, Add a chart, Arrange, a chart's sheet (`screens/boards/`),
drawn with `ui/Tile` and `ui/charts` (`TrendLine`, `MiniBars`, `HBar`, the
calendar), with Share to Bluesky in a board's More and a chart's sheet.

**Trends and Insights** (P26.1 to P26.5, D-51; no artboard, a mock-up the
owner picked from: spec §6 "Trends and Insights", §10.55; web only, iOS spec
00's I-149). Three places say how it has been going, all **derived on the
device and never stored**: no lexicon, collection, SQL, consumer or backend
change, and nothing new is sent anywhere. Three pure modules hold every rule
and word (`check-insights`; architecture rule 22). `utils/trend.js` is one
tracker over time: `trendBasis(tracker, { viewer })` says what its trend
counts (what adds up is bars and a total: a counter, an amount with a total
or a limit goal, a yes or no, time, a journal, a form's rows or the column
its goal reads, a game's matches; readings are a line and an average: a
rating, an amount with no such goal; a project has none), `trendModel` the
chart (`TREND_RANGES`: 4 weeks by day, 3 months by week, 1 year and All by
month, each offered once it shows more than the one before; the axis, the
one dashed line for the goal, a limit or the average, the figures, the
picked bar's words), `weekdayModel` and `monthShades`. `utils/insights.js` is
everything at once: `insightPeriod` (a week, month or year held against the
one before up to the same day), `insightScopes` (Everything, an area, a
check-in, Just you: the personal space's trackers), the three figures
(`daysLoggedTile`, `goalsTile`, `checkinsTile`), `whatChanged` and
`weekGrid`. (Seen together, one tracker on days with and without another,
was built and taken out at the owner's word, "for now": plan P26.8 says how
it comes back.) `utils/challengeLines.js` is a challenge's people:
`challengeLines` (running totals over its window against the even pace to a
target), `paceStandings` (each row against that pace, held where the pace
stood when today began, the rule the head's own line uses), `periodGrid` (the
weeks or months of one won on them, D-67) and
`togetherModel` (a private group's total and who logged each day this week).

**Whose figures.** Whatever draws someone else's passes `viewer: true`, which
never reads a private column (the rows are counted instead) and leaves out a
value kept off a profile; your own screens read the joined rows, and a trend
over a private column waits for the private parts (`trendReadsPrivate`).
Insights is yours alone and never a public page; its foot says so, with
`SPACE_COPY.notEncrypted` where private trackers are shown. A public
challenge's lines are you (from this device) and its seven leaders, whose
days come from the index (`challengeService.loadChallengeDays`, asked only
for the people the board shows); a private group's come with its board from
its members' repos (`useSpaceLeaderboard`'s rows carry `days`). A read that
failed is said, never drawn as a zero or a flat line (rule 9).

UI: on a tracker's page (`screens/tracker/Trends.jsx`, under the head and the
metric tiles) the range's figures, the range switch, the chart and the picked
bar in words, with Keep on a board (`KeepOnBoard.jsx`: the trend as a chart
on one of your boards, the one step that writes; never for a tracker in a
space); the month shaded by how much each day held
(`MonthSection.jsx`; a yes or no and the inspector keep the
ticked month); By day of the week. Someone else's tracker and the signed-out
page have the same three (`RemoteTracker.jsx`, which reads the entries of
any tracker with days to chart). Insights (`screens/trackers/Insights.jsx`,
`app/nav.js#INSIGHTS_PATH`, `insightsPath`; `?scope=`, `?period=`,
`?at=`): Show, Week | Month | Year with arrows, the three figures,
What changed (a row a tracker with two running lines, `ui/charts/SparkPair`)
and Your week (`WeekGrid`); reached from the switch, Home's
This week card ("Insights"), an area's More ("See insights") and Search and
commands (a Go to row a search finds: `palette.js`' `PLACES`,
`nav.js#PLACE_PATHS.insights`). A
challenge (`screens/challenge/HowItsGoing.jsx`,
`hooks/useChallengeLines.js`): How it’s going above the standings, each
standings row's pace note (`ui/Standings`' `note`, `groups.js#boardRows`'
`notes`), and Together on a group's. The charts are `ui/charts/SeriesChart`
and `LinesChart` (each one tab stop, a slider the arrow keys move, the
picked point read out under it, so no figure is behind a hover), `MonthHeat`,
`WeekdayBars`, `SparkPair` and `WeekGrid`; a chart draws in once and again
when it changes (`--dur-chart`, `--chart-stagger`, a `drawKey`), still under
reduced motion. Lines are drawn for a total and for a streak in days (one won
on weeks or months is a grid, D-67); an average, a limit, a range and a
project draw none. Not seen over
real index rows. Preview: `detail:Run`, `detail:Mood`, `detail:Mira/Run`
with `--social`, `/trackers/insights[?scope=private]`, `"challenge:Autumn
kilometres"` (with `--variant pace` it has a target), and a group's through
`/friends/groups --spaces --click "Morning run crew" --click "Crew 400 km"`;
the gallery's `25-Trends`.

**Friends and the social graph** (`sql/014`). **Follows** (`…follow`, subject = a
DID) and **likes** (`…like`, subject = a durable AT-URI + denormalized
`subjectDid`/`subjectCollection`) are written to your own repo with a
deterministic rkey (one per target, so they toggle cleanly) and kept optimistic in
the store; **replies reuse `…comment`** with `subjectCollection = …entry`. The
consumer indexes them into `trackerapp_follow_records`/`trackerapp_like_records`
and derives `follow` + `like` notifications. The feeds read the AppView
(`services/feedService.js`, `enrichEntries`; `backfill` equal to false, newest first
by `indexed_at` then `uri`, as the index `feed_page` is kept, each page going on from
both, and only the columns a card draws), public entries only, blocks dropped both
ways. Home's friends open with the last page of Following, kept in memory
(`feedService.keptFollowing`), while the last answer about who blocked you is two
minutes old at most, and read it again behind; past that they wait, as the first
time. UI: Friends at
`/friends` (`screens/friends/`): Following | All | Discover, one card per person
per check-in, and per sitting for what no check-in asked for (over after 15
quiet minutes, D-59: a line with its time for each log of a tracker logged more
than once in one, the same yes or no shown once; spec §10.67); what their trackers counted
by themselves in a day is a card of its own, at the time the index last heard of it
(`dates.js#countedAt`, never an entry's noon UTC stamp; §10.75), with likes and replies (`FriendCard`, `FeedThread`, the
thread inline on desktop; `utils/friendsFeed.js`, `hooks/useFriendsFeed.js`), Find
people, Invite (the Invite sheet, D-78), the groups strip and "You follow them on Bluesky" (Bluesky
follows from Friends, below). **It opens on All where Following has nothing new**
(D-65, spec §10.76; web only, iOS spec 00's I-167): nobody you follow logged anything
in `QUIET_DAYS` (3), or you follow nobody, and a line over the feed says which
(`hooks/useFriendsScope.js` over `friendsFeed.js#quietFollowing`). The stand-in is
never saved, is judged once a visit, never on a failed, offline or dark read, and a
press on Following is kept to until the app is closed. **A press on a chip, its note or its route opens
what was logged as a sheet** (D-62, spec §6 "What a friend logged", §10.72;
web only, iOS spec 00's I-162), wherever a `FriendCard` is drawn: the log in
full, the tracker, the like and replies, Track this too (`LoggedSheet.jsx` over
`friendsFeed.js#cardLog`, which says no more than the card may; a feed item
brings its tracker's record as `trackerRecord`). A card has one like and one
thread, its lead's, so every sheet over it shows the same ones.
All also carries your own public check-ins from the store (never a space
tracker's), and the index's rows of your own entries yield to the store
(`utils/feedItem.js#ownRowGone`): one this page deleted this session
(`state/deletedHere.js`, told by the store's one enqueue, in memory only), one
the store holds off your profile, or one whose tracker is gone or off it, leaves
the feed at once, whatever the index still answers, and Undo brings it back. Its
card closes up and the cards under it move up (`ui/Presence`, `usePresence`, over
the pure `utils/listPresence.js`; spec §3.5, §10.59; web only, iOS spec 00's
I-154): a list that keeps a row drawn while it leaves draws each row under its
`id`, never its key. Discover lists other people's public trackers, each a Track this too
away (`trackToo.js` → `copyTracker`). One entry and its thread is
`/activity/:did/:rkey` (`Activity.jsx`, `hooks/useActivityItem.js`).

**Bluesky follows and blocks** (P13, D-36). An account can count who it follows
and blocks on Bluesky here, read live from the `app.bsky.graph.follow` and
`…block` records in its own repo: nothing is copied and this app never writes
one. The setting is `preferences.bskyGraph` (`{ follows, blocks, unfollowed?,
unblocked? }`), and unfollowing or unblocking such a person here keeps an
exception there, saying so in the toast. `utils/bskyGraph.js` holds the rules
(pure; `check-bsky-graph`). **Screens read the store's `graph`**, never its
`follows` or `blocks`, which are this app's own records and only XP, the export
and Delete account count: `graph.follows` and `graph.blocks` are who is here
(a count, a list, a feed), `isFollowing` and `isBlocked` know everyone, a block
wins over a follow, and whether a list is whole is `useOwnGraph('follow' |
'block')`. Server: the consumer indexes the setting
(`trackerapp_graph_settings`) and, for the accounts that turned it on, their
two lists (`jetstream-consumer/src/graph.js`, a subscription by DID); the reads
ask the views `trackerapp_follow_edges` and `trackerapp_block_edges`
(`sql/032`), falling back to this app's tables. Offered only once
`trackerapp_accounts_here` answers (`services/bskyGraphService.js`). UI: first
run's profile step and Settings' Bluesky follows and blocks
(`screens/shared/BskyGraphChoice.jsx`, `settings/BskyGraphSheet.jsx`,
`hooks/useBskyGraph.js`), spec §10.38. Mutes and moderation lists aren't
read. iOS has the same (`docs/ios/port/27-bluesky-graph.md`). Preview:
`--social --variant bluesky`.

**Bluesky follows from Friends, and a profile that isn't here yet** (P29,
D-56; web only, iOS spec 00's I-157; spec §6 "Friends", "Someone who isn't
here yet", §10.63). Friends' "You follow them on Bluesky" lists the people
you follow on Bluesky who are here and whom you don't follow here yet, out
of your whole list (`hooks/useFriendsBluesky.js` over `useBskyGraph`, so the
list is your own repo's and who is here is `accountsHere`'s word; a public
tracker isn't needed, and nobody is listed on a guess): the rail card on
desktop (three, See all, Follow all), one row over the Following feed on a
phone, and the sheet both open (`screens/friends/BlueskyCard.jsx`:
`BlueskyCard`, `BlueskyRow`, `BlueskyNone`). **Follow all is D-36's
setting**, turned on for follows in one press
(`screens/friends/followAll.js` → `setBskyGraph`, blocks as they were): it
writes `…preferences` and never a follow, here or on Bluesky, so it stays
live. It is a switch drawn as a button (Following all). Whoever was offered
stays listed for the visit, buttons turned, so nothing moves under a press.
In a Following feed with nobody in it, and under the line where All stands in
for it (D-65), `BlueskyNone` says when none of the
accounts you follow there is here, with Follow them as they join.
`utils/friendsBluesky.js` holds the rules and every word (pure;
`check-friends`): `blueskyHere`, `blueskySuggestions`, `followAllWords`,
`notHere`, `notHereWords`. Counts were already only of people here (D-36).
**A profile that isn't here yet**: an account is not here only on its own
host's word, `services/friendsService.js#loadAccountHere(did)` (the
collections `com.atproto.repo.describeRepo` lists, with no sign-in; records
from before the rename count; null is no answer and says nothing, rule 9),
never on the index having nothing. `useUserProfile` carries it (`here`,
`hereAsked`), and `Profile.jsx` then drops the tabs, the level and the
counts for one state, "Greta isn’t on Ethogram yet", with Invite them (your
invite link); signed out, the sentence alone. Not seen over a real
account's follows or a real host. Preview: `--social --variant connected
/friends`, `--social --variant no-follows /friends`, `--social
person:Greta`.

**Challenges and groups.** `…challenge` + `…challengeParticipant` are
**goal-driven and all-substrate** (`isChallengeEligible`: all six): a challenge
embeds a `substrate`, the shared `#goal` and a cloneable `template` (the old
challenge-level `metric`/`rule`/`targetValue` fields are gone), and standings
rank progress toward that goal through the same `deriveGoalStatus` trackers use
(number reach/streak/…, list, dataset field/rollup, project milestone
completion). Joining (D-3) counts it with a compatible tracker of yours by default
(`utils/challenge.js#compatibleTrackers`, `joinChallenge`), else a fresh public
tracker cloned from the template (`joinChallengeByClone`); `challengeSelfProgress`
derives your own standing on-device. Invites, as every
search for people, ask `typeahead.waow.tech` and then Bluesky
(`bskyService.js#searchActorsTypeahead`, data-map §3.7) and build an
advisory `allowlist` of DIDs. Public standings read the
`trackerapp_challenge_leaderboard` matview (`services/challengeService.js`;
`sql/036` and `sql/039`: totals, averages, a form's rows or one column, a
project's steps, the longest streak, the weeks that count);
a rollup, a latest reading, and range/limit ordering are on-device
self-progress. The public board reads what the
consumer indexed. A private group's board is assembled from its members'
repos and works today (see Spaces). Notes on a challenge are `…comment` with
`subjectCollection = …challenge`. UI: Groups and challenges at `/friends/groups`
(`screens/groups/Groups.jsx`; a group's page at `?group=<space uri>`,
`GroupPage.jsx`), Start something together at `/friends/groups/new`
(`NewChallenge.jsx`: what it counts, the rules, who it is for, then invite), and a
challenge at `/challenge/:did/:rkey` (`screens/challenge/`: `JoinSheet`,
`InviteSheet`, `Notes`; the owner's edit and its locks in `utils/challengeEdit.js`).

**More kinds, and Count it with** (P31, D-57; web only, iOS spec 00's I-158; no
artboard, spec §10.64). A challenge says what is counted and each person says
which of their trackers counts it; nothing is converted or moved. Something new
offers every kind but a game (the lexicon's `substrate` is a closed list
without one): the first five with their one field, the other seven
(`groups.js#SCRATCH_KINDS`' `own`) through New tracker's editors over a New
tracker draft (`utils/challengeMake.js`; the editors take `form.shared`, which
hides what is a tracker's own). `groups.js#draftSource` is what it is built
from, `draftCount` what a form or workout is raced on (its rows or one public
column), `countModel` what the maker can count it with, `joinModel` a joiner.
Later, More's Count it with another tracker calls `joinChallenge` again, which
keeps the record's `createdAt`. A template on Books, Films or another app
carries a `connection`: it is a stranger's record, so read it only through
`utils/challenge.js#templateConnection`, and a clone of it is a connected
tracker (`joinWithLibrary`: Books and Films in your own repo, off your profile,
even for a group's challenge, D-31). In a group's challenge your public
trackers count too: the participant record in the space names the public
tracker, never the reverse, and the board reads that member's entries from the
index, else their host (`services/memberTrackers.js`, which never says who is
asking). A tracker off your profile is offered and never picked by itself.

**Won on days** (P41, D-67; web only, iOS spec 00's I-170; no artboard, spec
§10.79). A challenge whose goal is a streak is won by the longest run (`winBy`
`run`, or absent) or by how many count (`periods`), of days, weeks (Monday to
Sunday) or calendar months: a period counts with `cadence.timesPerPeriod` of
its days done. `utils/challengeStreaks.js` holds every rule (pure) and
`challengeProgressFor` goes by it, so your figure, a group's board, the lines
and the head agree; `sql/039` and the harness's `appview.mjs` have the same
rules, and the iOS preview's `PreviewAppView.swift`: change one, change all
(`check-challenge-board`). A run is the longest in the dates and never drops
back; a No or a 0 is no day done. An index from before `039` answers `days`,
which such a board reads as not online (`groups.js#boardSays`). Dates that hold
no week or month that could count are refused (`groups.js#tooShort`), in the
owner's edit too. A yes or no won on days takes any tracker of yours but a
project or a game (`challenge.js#dayTrackers`, `DayTrackers.jsx`), never picked
by itself. Once it has ended the page says who won (`groups.js#resultNotes`,
`resultLine`; a target reached is nobody's win alone) and whoever was in it or
made it can do it again (`AgainSheet.jsx` over `utils/challengeAgain.js`): a new
challenge of theirs, the same length, for the same people. Preview:
`--social --variant streaks`.

**Community challenges** (P55, D-81; web only, iOS spec 00's I-183; no artboard, spec
§6 "Community challenges", §10.93; `docs/COMMUNITY.md` is the how-to for whoever runs
them). The challenges the app itself hosts, for everyone on it. **One is a public,
listed challenge with nobody invited, in the app's own account's repo**
(`constants/community.js#COMMUNITY_OWNER_DID`, `ethogram.app`, the account of Updates;
a build's `VITE_COMMUNITY_OWNER_DID` names another): ask
`utils/community.js#isCommunity`, never anything in the record, which a stranger's
could say too. No table, consumer or server change: joining, the board, notes
and Do it again are any public challenge's. They are read straight from that account's
host with no session (`services/communityService.js`, `state/communityStore.js`, kept on
the device, the same for every account; a failed read is never none), beside the
updates an hour apart (`app/effects/NewsSync.jsx`), and how many are in each comes from
the index. Starting one is for whoever has that account signed in on the device
(`useCommunityHost`, a switch from any other). UI (`screens/community/`): `Community.jsx`
at `/community` (On now, Coming up, Ended; public signed out), `CommunitySection.jsx` on
Groups and challenges (the newest two you aren't in), `CommunityCard.jsx`; Friends'
featured card and strip (`friendsGroups.js#featuredFromCommunity`, `joinableCommunity`);
a row in everyone's Notifications worked out on the device (`communityRows`), none for
the app's own account nor for whoever blocked it. Every word is
`utils/communityView.js`'s `COMMUNITY_COPY`, which comes with the screens; `community.js`
alone is in the app's first file. New challenge asks what any challenge is about
(`description`), and its page shows it. There is none yet. Preview: `--community [mode]`; `check-community`.

**One target everyone reaches together** (P55.6, D-81 §14; web only, iOS spec 00's
I-183; spec §6, §10.93): "Reach 10,000 km together", for any challenge, a group's too, that
counts something that adds up. The record has an optional `sharedTarget` beside a goal
that stays a plain total with no target of its own, which is how a build that doesn't
know the field reads it: ask `groups.js#hasShared(v)`, never the field alone, and take
words about a target or a pace from `asOne(v)`. Nobody is ahead and nobody wins: the
page's head says the total (`sharedFigure`, `challengeView.js#sharedNote`), the
standings who added what. The total is `hooks/useSharedTotal.js`'s: a public one's from
the index (`sql/043` through `challengeService.loadChallengeTotal`, plus what this
device logged since), a group's its board's sum; not known is said, never 0
(`screens/shared/SharedTotal.jsx` draws it on cards). Preview: `community:together`.

**Notifications.** The consumer's `notify()` hooks derive `trackerapp_notifications`
rows: `challenge_invite`, `challenge_join`, `comment`, `follow`, `like` and
`referral` (never for a block). UI: `/notifications`
(`screens/notifications/Notifications.jsx`: by day, each line opening its subject,
`utils/notifications.js#targetFor`), reached from Home's bell, You's and Settings' row;
read state is per device (`state/notificationStore.js`), and the unread count
badges the You tab. A page under You (Notifications, Check-ins, Achievements,
Settings' pages) goes back to where it was opened and says where
(`hooks/useYouBack.js`: "Home", "You", "Settings", else "Back"; a link that
opens one says where it is, `FromHomeLink` on Home's bell, and code asks
`nav.js#fromHere`), and one that Home's page opened stays in Home, its tab
lit, until you go back: the shell and the transitions ask
`app/nav.js#placeOf(location, me)` for the place a page is shown in, never
`tabForPath` alone (spec §10.51; web only, iOS spec 00's I-145).

**Public profiles.** `/profile/:actor[/:tab]` (`screens/profile/Profile.jsx`; a DID
or a handle; your own goes to You, on the same tab, and You draws the same
pieces: `ProfileHead.jsx`, `CheckinList.jsx`, `PublicTiles.jsx`): the head (avatar, name, handle and bio with
the custom profile winning field by field, the level chip, the streak only when
they show it, D-10, followers and following as their own lists
`/profile/:actor/followers|following`, Follow, Share, and More with report, block,
invite to a challenge, open on Bluesky), then Trackers | Check-ins | Badges
(`utils/friendsProfile.js`). Everything shown is public: from the AppView
(`feedService.loadUserFeed`, `loadPublicTrackers`, the follow lists from
`trackerapp_follow_records` resolved through `getProfiles`) or straight off their
PDS, and each part says it is coming online while the AppView is dark. Each
part is read on its own and shows as it lands (`hooks/useUserProfile.js`,
`waiting`), and nothing of theirs but who they are is asked for until the block read
has answered. An account with nothing of this app's in its repo says it isn't here yet in
place of the tabs (D-56: Bluesky follows from Friends, above). The
**supporter badge** reads the public `trackerapp_supporters` view (`did` and
`status` only, `sql/027`; `feedService.loadSupporterSet`, `hooks/useSupporters.js`) and shows after names
on feed cards, replies, the leaderboard, You and the profile head
(`screens/you/SupporterBadge.jsx`): a mark with no word
(`ui/icons.jsx`'s `supporter`), in ink, a button named Supporter whose press
opens what it means (`app/overlays.js#openSupporter`,
`screens/you/SupporterSheet.jsx`, signed out too; D-47), and the mark alone
(`still`) inside a row that is itself a link.

**Custom profile (own your identity).** A singleton **`app.ethogram.profile`**
record (rkey `self`, consumer-ignored) mirroring `app.bsky.actor.profile`
(`displayName`, `description`, `avatar` + `banner` blobs ≤1MB, downscaled via
`utils/images.js#uploadBlobImage`, an avatar to 512 px), so users without a Bluesky profile
still get a
real identity. Display is **per-field fallback** (`utils/profile.js#effectiveProfile`):
the custom record wins field by field, else the Bluesky profile (the session for
your own, `getProfiles` or a public `getRecordFromPds` read for others); blob refs
resolve through `hooks/useAvatarUrl.js` (a picture imported from Bluesky from Bluesky's
own address, and from the account's host where that one doesn't draw). Offline-first like
every singleton:
`trackerService.loadProfile`, `trackerStore.saveProfile` (merge-write; a `null`
field clears it; the blob is uploaded first, then the record rides the outbox),
`importBskyProfile` (copies the Bluesky record, re-referencing its blob CIDs) and
`getBskyProfileRecord`. UI: `/profile/edit` (`screens/you/EditProfile.jsx`,
`hooks/useProfileDraft.js`: avatar, banner, name, bio, Import from Bluesky),
others' profiles through `hooks/useUserProfile.js`, and first run's profile step.
Your own name and picture for a row among other people's (a reply, a note) is
`hooks/useMyFace.js`; anyone else's in a list is `useProfiles`, and a face given a
name is given its picture too (`check-home` holds every `<Avatar>` to it, P7.25).

**Settings and preferences.** A singleton `…preferences` record (rkey `self`;
the consumer keeps only `bskyGraph` from it) holds `theme`, `timeFormat`, `haptics`, `bskyApp`, `units`, `defaultVisibility`,
`defaultEngagement`, `showStreak`, `onboardedAt` and `autoShareEnabled` (the
store writes it; the lexicon doesn't declare it yet), written through
`trackerStore.savePreferences` (merge, outbox). Local storage is only the
pre-paint copy of the theme (`index.html`'s inline script, `app/theme.js`); the
record is the source of truth, applied by `app/effects/PreferencesSync.jsx`
(theme, haptics). Seven of them (`utils/privateSettings.js#PRIVATE_KEYS`) move to
`…privateSettings` in the personal space (D-50), leaving `inPrivateSpace: true`: read
`state.settings`, never `state.preferences`, for one, and ask `settingsSettled()`
before taking an absence for the default. `hand`, `scheme`, `uiStyle`, `quickLog` and `navOrder` stay in
the lexicon, but nothing in the UI reads or sets them (D-12): there is no
handedness, tab-order or colour-scheme setting. Keyboard shortcuts are per device
(D-17). UI: `/settings` (`screens/settings/SettingsRows.jsx`, under headings:
Check-ins, Pause check-ins, New trackers start as, Who can like and reply, Show my
streak on my profile, Private spaces, Post to Bluesky as you log, Bluesky app, Theme, Units,
Time format, Keyboard shortcuts, Vibrate on a tap where the device can, Accounts, Notifications,
Blocked accounts, Your data, Agent access, Delete account, Support the app, You were
invited, Invite friends, Feedback, Updates, Admin (for whoever looks after the app, D-71), Replay first run, the version, Sign out; a row with nothing
behind it is left out; every row is one line, its title and its value, never a line
under them: what a choice reaches or leaves public is said in the sheet it opens,
spec §10.49). You has none of them, only the button that leads there (D-63, You,
below). Your data downloads the whole account as JSON (`utils/exportData.js`;
entries as their public records, the private parts in `entryParts`, the
areas' in `folderParts`). A new tracker starts as `defaultVisibility` says,
Public until it is changed, except one about health (`utils/healthData.js`),
which can't be made until who can see it is picked (D-35, architecture rule 18).

**You** (`/profile`, `screens/you/You.jsx`; D-63, spec §6 "You", §10.73; web only,
iOS spec 00's I-166) is your profile as others see it, drawn with a profile's own
pieces: the head (Settings and the bell beside the picture, Edit profile and Share
where a follow would be) and Trackers | Check-ins | Badges, the tab a query
(`nav.js#youPath`, `?tab=check-ins`), since `/profile/<word>` is somebody's. It is made
of what the device holds, so it is there at once and offline. Trackers is
`utils/friendsProfile.js#ownPublicTrackers` as a profile's tiles, never the board's
(`drawnTile` is how you like to see one, this is how others do), with one line for how
many aren't shown (`notShownWords`). Check-ins is `hooks/useYouFeed.js`: your own public
items from the store, the index adding likes, replies and what another device logged,
shown by count and never by age (`friendsFeed.js#ownWindow`, `OWN_PAGE`). Badges is the
level card and your badges, both opening Achievements. Anything new on it must be public
or be said to be yours alone.

**Delete account** (D-32; `docs/design/account-deletion.md` is the binding
contract, every word on screen included: read it first, and change it with the
code). `/settings/delete-account`, the last row of Your account in Settings,
never on You, has two parts. *Delete my Ethogram data* deletes every
`app.ethogram.*` record in the repo and the private spaces, then what the
server keeps, then this device's copies. *Delete my whole account* only opens
the host's own page: no permission lets an app do that. Records in other apps
(Bluesky posts, Bookhive's books, Popfeed's films) stay.

The app does it, with the person watching, and never begins or goes on by
itself: closed half way, it asks at the next launch. The order is fixed, since
the server's tokens are the only way to write to the account:
`services/accountDeletionRunner.js`, loaded with the pages that draw it, sends the records
(`utils/accountDeletion.js#DELETION_STEPS`' order, 200 at a time), then the
spaces (a group they made goes for everyone in it, and is named first), then
`POST /account/delete` (`backend/api/account/delete.js`: tokens revoked, Stripe
cancelled, `trackerapp_delete_account`), then `eraseAccountOnDevice`
(`accountDeletionService.js`, always in the first file). It says
"Your data is deleted" only when nothing is left, and names what is. Meanwhile
the gate holds the app (`app/gate.js`' `deleting` and `deleted`,
`DeletingAccount.jsx`), on a flag kept on the device (`state/deletionStore.js`).

Two rules reach everything else (architecture rule 17). Whatever writes,
queues, sends or reads something of an account asks
`deletionStore.js#mayWrite(did)` first, and again after an `await`; a store that keeps a
copy on the device (`spaceStore`, `groupStore`) asks it before each save too. And
whatever is added gets a place in the lists a deletion goes by, or the checks
fail: a collection in `DELETION_STEPS`, a storage key or a cache in `DEVICE_KEYS`, a space
type in `SPACE_RULES` (all in `utils/accountDeletion.js`), a table in
`backend/scripts/account-tables.mjs`, the contract's §3.2 and the newest
migration with the function that deletes it (`sql/034` now, for the private
tables; `sql/032` for the index). Another of the
person's devices learns of it from the server (`DATA_DELETED`) and clears
itself. The backend, web and SQL are live since 2026-12-27, the consumer's part
(an account the network says is gone) since 2026-12-29; no real account
has been deleted yet. Preview: `--variant deleting:<state>` and
`deleted:<left>`.

**Accepting the terms and the account's email** (P17, D-40, D-41;
`docs/EMAIL.md`; built 2026-12-31 on top of the email branch, #170, and live
that day: `sql/034` applied, `ENABLE_EMAIL` on in production; what was
checked there is in `docs/SETUP.md`'s status). Every account is
asked once for each `TERMS_VERSION` (`constants/legal.js`) to accept the
terms and the privacy policy: the gate's `terms` phase (`app/gate.js`, after
`deleting`, before the store's load is waited for and before first run),
drawn by `screens/terms/AcceptTerms.jsx` in `FocusLayout` at every address
but the legal pages, which open under it and lead back. It asks only on what the session
check a launch waited for said
(`useAuth().termsAccepted`, `utils/terms.js#termsDue`): a launch that opened on the
saved session and then hears they are due asks at the next one, and offline, a failed
read or a backend without `sql/034` is never due, so it is a record of agreement, not a
lock. Agreeing
is `useAuth().acceptTerms({ news })` → `POST /account/terms`
(`backend/api/account/terms.js`, `lib/account-terms.js`), kept in the private
`trackerapp_terms_acceptances` (the first acceptance of a version stands).

With `ENABLE_EMAIL` the sign-in also asks the account's host for
`account:email` (its own line on the host's page; a host that refuses it is
asked again without, `api/oauth/login.js#signInScopes`), and the callback
reads the address from the host (`lib/account-email.js#recordAccountEmail`,
four seconds at most, never from a request) into the private
`trackerapp_account_emails` (`sql/027_account_email.sql`,
`028_email_sending.sql`), with whether the host confirmed it and two opt-ins,
the newsletter and email notifications, each off until the person turns it
on. A row exists only while an address is kept (a sign-in with none deletes
it), except one marked `withheld` (`sql/034`), set by hand for someone who
asked us not to keep theirs: a trigger then clears the address and both
choices at every write. `/oauth/session` says `capabilities.terms`, `.email`,
`terms: { accepted }` and `email: { held }`, never the address.

The newsletter can be turned on by a tick on the terms step, drawn only where
an address is held (`contact.held`), and both choices are rows in Settings'
Your account (after Notifications, Settings only, only with an address kept):
`hooks/useEmailChoices.js` over `services/emailService.js` and `GET`/`POST
/account/email`, the address held in memory only, asking `mayWrite` before
and after each call. The step's words are `utils/terms.js` (pure), the
sheets' `utils/youSettings.js`. Sending is `backend/lib/email-send.js` and
`email-runs.js` through Resend (`/email/newsletter` by hand with the admin
secret, `/email/notify` daily by cron, `/email/unsubscribe` signed per
account); nothing sends until `RESEND_API_KEY` and `EMAIL_FROM` are set
(`docs/SETUP.md` §9a), and there is no sender for a notice to everyone and no
onboarding sequence yet (plan P17.5). Delete account takes both tables
(`account-tables.mjs`, the contract's §3.2, `sql/034`'s
`trackerapp_forget_private`). The iOS app has the step and the two rows too
(iOS spec 00's C-311), and its privacy manifest and App Store answers list
Email Address (`docs/ios/app-review.md`).
The words have had no legal review. Spec §6 "Terms and privacy", "Email",
§10.41. Preview: `--terms due`, `--email kept`.

**First run and signing in.** `preferences.onboardedAt` gates first run
(`trackerStore.completeOnboarding`, set on finish and on skip, so a second device
never shows it); `utils/onboarding.js#needsOnboarding` opens it only after a
complete online load this session (`state.loadedAt`) of an empty account, never
from the snapshot; `state/onboardingStore.js#openOnboarding` replays it (Settings,
the empty Trackers list). The preset catalogue is `constants/onboardingPresets.js`
(`PERSONAS`, `PRESETS`, `buildPresetFields`, shared with New tracker: The
ideas, above); seeding is
`trackerStore.seedOnboarding`. UI: the gate draws `screens/onboarding/FirstRun.jsx`
in `FocusLayout` (not a route): ideas (D0a's chips, typed ideas, More ideas:
`utils/firstRunIdeas.js`; From your other apps, D-45, above), you (`ProfileStep`: Use Bluesky, Import and edit or
Start fresh), and before the ideas, for someone who came by an invite, whether that person
invited them (Inviting friends, above), setup (the Morning and Evening `times`
check-ins and who sees each: `SetupStep`, `utils/firstRun.js`; where spaces
work a pick can be kept in A private space, never Books or Films,
`whoChoices`, with one lock line carrying `SPACE_COPY.notEncrypted`,
`SPACE_MEANS`; such a pick makes its check-in private, or joins none where that
can't be kept, and the step's sentence says which, `planCheckins`, `joinSentence`; on iOS
it always joins none, iOS spec 00's C-315;
spec §10.48). What others see of check-ins is said there only for the check-ins the
step really makes or adds to (`checkinsLine`: nothing with Books alone), and where a
private check-in can be kept each one it makes has a row of its own, first in the list,
Public or A private space (`checkinRows`, `planCheckins`' `chosen`; fixed with a lock when
a private pick decides it; web only, iOS spec 00's I-153); Books and Films say once why
they have no such choice (`libraryLockLine`). Finish makes the personal space first when a
pick or a check-in asks for it
(`ensurePersonalSpace`, over the network: offline, or when it can't be made,
the step stays and nothing is written, and such a pick is never made public
instead), then writes the
profile, the trackers (one at a time, `seedItemsFor`'s `space` →
`seedOnboarding` → `createTracker`'s destination), the areas (one per area template two of
the picks come from, `utils/areas.js#firstRunAreas`, through
`utils/firstRun.js#areaWrites`; a replay extends the area of the same name;
the setup step says so in one line, `firstRunAreasLine`), the check-ins and this
device's times, then `completeOnboarding`; Skip only completes it. Signed out, `/` is the
landing (`screens/landing/`: the headline and a sample week's tiles as one
board, then What else it does in `Features.jsx` (trackers that log
themselves, challenges, groups and four shorter items, every sample made up:
`utils/landingFeatures.js`, P7.7, iOS spec 00's C-313), how your
data works in `DataLevels.jsx` and that the iPhone and iPad app is coming in
`IosSoon.jsx`, both drawn by `WordRows.jsx`; six of the tiles take a
press, which logs into the sample and saves nothing, and Reading's clock is
running when the page opens: `utils/landingPlay.js`, `hooks/useLandingPlay.js`,
P7.6; in the iOS app too, iOS spec 00's C-310), `/create-account` is Create an account
(`screens/auth/CreateAccount.jsx`: a host from `config/pdsHosts.js`, signed up
through the same `login()`, since a PDS URL is a valid sign-in identifier), and
the sign-in (`screens/auth/SignIn.jsx`) returns to the deep link it was opened on,
through first run (P6.18). It is steps, anisota's pattern (P9.1, D-29): Welcome
back (the accounts this device has signed in with, `useAuth().accounts`, a
press signing back in at its host or switching), the handle, then Continue
looks the account up before the trip (`services/identityService.js`: the
public profile, the DID document's PDS and the authorization server it names;
`utils/signInIdentity.js`'s words) and asks "Is this you?" with its face,
"Continue at bsky.social", signing in by the DID. Signed in, the Accounts row
in Settings opens the Accounts sheet (`screens/accounts/`,
`app/overlays.js#openAccounts`): switch (`useAuth().switchAccount`, asking
first when changes couldn't sync, `unsyncedChanges`), Add an account through
the same lookup, sign out of another (`signOutAccount`) or forget a signed-out
one (`forgetAccount`); signing out of the account you're in carries on as the
next one signed in here. The backend is unchanged. What it leaves open is spec
§10.32 (reminders reach one account per browser). A shared link to a profile, a tracker, a challenge or
a check-in opens read only for a visitor (P6.19, D-22: spec §6 "Signed-out public
pages", data-map §5.7): the owner's PDS and the public AppView, nothing that
writes (each screen drops its controls on `hooks/useSignedOut.js`, and
`trackerStore`'s `noAccount()` refuses every mutation behind them), likes and
replies as figures, Back by `app/nav.js#usePublicBack` (a tracker or a check-in to
its owner's profile; a profile or a challenge opened cold, "What is Ethogram?" to
the landing on a phone), and the bar's Sign in returning to the page. Its first reads begin
before the app's
code is here, from a script in `index.html` (`app/earlyReads.js`) and the build's line
under it (`vite.config.js#screenAhead`), only on a device that has had no account;
the page reads again whatever isn't there (data-map §5.7).

**Leveling** (D-46, `docs/design/leveling.md`: the rules and why). XP is **derived, never stored**: `utils/leveling.js` (pure) maps the
store's own records to XP. A day's first four trackers earn 20, 10, 6 and 4
(`XP.day`, `dayXp`), however many rows each has, half where only an app logged
it (`auto`); a Monday-start week with four scored days 30; a project's step
ticked by hand 30, three a day by `doneAt`; and trackers, folders (areas, and the
group descriptors as "Circles you named"; never a part), challenges made and
joined, follows and likes up to a cap each (`XP_CAPS`); a referral 100; and what a
tracker reached (below), a goal or a finished project 100 and a checkpoint 25, the
best one a month on each tracker and three a month in all.
Backfilled entries, linked steps and a log written more than seven days after its
day (`LATE_DAYS`, by the entry's `createdAt`, which `logNumber` keeps when a past
day is logged again) score nothing; a late log still counts for badges. A level
costs 100 to 500 XP for the first five, then `LEVEL_RISE` (25) more each time
(`cumulativeXpForLevel`); the server keeps XP, never a level. Streaks (any
tracker with a streak goal, and check-ins: the longest there has been, so one
that ends takes no badge back; counted in days, a week as 7) and dashboards feed
`BADGES` only, never XP, which keeps the SQL and JS totals identical.

**What was reached is stored** (P21.3), the one part of a goal that is: a target
raised or a plan begun again would take it back. A tracker's own `reached` list
(`#reached`, the six tracker lexicons, at most 500: `kind` goal, checkpoint or
project, `at`, `value`, `startDate`, `name`) is written by `GoalWatcher` through
`trackerStore.recordReached` as it happens; `utils/reached.js` (pure;
`check-reached`) says what counts: never where things stood at the first look, by an
edit to the goal, by imported history or by a log over a week late, never a goal
over a private column (the record is public), and off again when it is undone the
same day. `copyTracker` drops it. The view reads it from the record the consumer
keeps whole. **Badges** (P21.4) are 38, most in families (`BADGES`' `family`, in
rising order): screens show the furthest earned and the next to earn, with how far
along it is (`youSettings.js#badgeGallery`). The check-in summary's "36 XP" is
`checkinXp`, your XP with its answers less without them (`earnedWords`).

`deriveLeveling(state)` is the entry point, and `ownLeveling` makes your own
total of it: the higher of this device's public count and the server's, so
a log counts at once, plus what private spaces earned, which only you see
(`publicLevel` is what others do). `hooks/useLeveling.js` asks the AppView's
**`trackerapp_levels`** view (`sql/035`, first made in `017`; its rules mirror
`leveling.js`, a documented parity contract like `TRACKER_COLLECTIONS`, which `check-leveling`
runs) through `services/levelingService.js`
(`loadLevel`/`loadLeaderboard`), and once more after 5 s where the
server's figure is the higher. Referral XP is the one
AppView-authoritative source (the records are other people's), injected by
`useLeveling`. The singleton **`app.ethogram.progress`** (rkey `self`) holds
only `equippedBadge` and `claimedLevel` (`saveProgress`/`equipBadge`/
`markLevelClaimed`), never a level private spaces lifted: the level this device
has said, yours whole, is the snapshot's `levelSaid` (`markLevelSaid`), and
`utils/levelClaim.js` decides between the two; the consumer indexes it into `trackerapp_progress_records`,
which the view joins. Rank titles go by level (Sprout to Legendary). The premium
scheme ids (`constants/schemes.js`) are kept for the lexicon; nothing shows them.
UI: `ui/LevelCard` on You's Badges (level, title, the XP bar, the check-in streak) and the
badges, both opening `/achievements` (`screens/achievements/`: equip a badge, the
ones to earn, how XP was earned), `/leaderboard` from Achievements
(`hooks/useLeaderboard.js`; blocked accounts left out), a level chip on profiles
and beside the people a challenge invited (`hooks/useUserLevel.js`), and
`app/effects/LevelWatcher.jsx`, which toasts a rise ("Level 7 · Sapling", See it)
and silently adopts the current level the first time. Feed cards draw no level.
The badge you wear ends your name's line of text in You's head, held to the
name's last word, so it never has a line to itself (`You.module.css`'
`.nameLine`, spec §10.49; web only, iOS spec 00's I-144).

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
`@vercel/og`) renders a 1200×630 card, which `utils/og.js#ogImageUrl` asks for
as a post's picture. The link in a post is a page's own address with `?ref=` and
nothing else (`utils/appLink.js#buildAppLink`; Link previews, below), or an invite's
(`#buildInviteLink`, D-78). Posting rides the base
scope's `repo:app.bsky.feed.post?action=create&action=update` (`backend/lib/scopes.js`).

**Which Bluesky app** (P46, D-72; web only, iOS spec 00's I-175; no artboard, spec §6
"Which Bluesky app", §10.84; architecture rule 29). What opens on Bluesky goes to the
app the account picked (`bskyApp`, one of the private settings; absent or `ask` = Ask
each time), or opens a list of the ones we offer. **The list is
`constants/bskyApps.js`, ours to curate**: Bluesky, Anisota, Blacksky, Deer, Mu,
Northsky, Witchsky, each an id in Aturi's `@aturi.to/waypoints`, which knows
their addresses (`utils/bskyLinks.js`) and marks (`screens/bluesky/marks.js`);
those two files alone import it, both lazily. `utils/bskyApps.js` (pure;
`check-bsky-apps`) has the pick and every word. A screen calls
`app/bluesky.js#openOnBluesky(target)` and takes its words from
`hooks/useBskyApp.js`, which loads the addresses ahead: a browser opens a window
only inside the press, so one that isn't ready opens the list. With an app picked
no list shows anywhere but in Settings. Three places ask: a profile's More, View on a post just
made, and the composer's Open in another app (never in a first auto-share's
preview), which takes the words, the mentions and the link. Posting is still this
app's own. UI: `screens/bluesky/AppSheet.jsx` (`overlays.js#openBskyApps`; with no target
it is the setting), signed out too, without Always use the one I pick. None of the
seven has been opened for real (P46.3).

**Link previews** (P19.1, D-44; `docs/OG.md`, read it before touching any of
this). A link pasted anywhere shows a card and a title, and there are three
kinds. A page a visitor can open signed out (a profile, a tracker, a
challenge, an entry, a group, the updates, the legal pages, Create an account), the
feedback board and each piece of feedback (P19.6) show their own, on their own address; a `/s?…` link
(the app made them until 2027-01-01, and `api/share.js` still answers them,
keeping `?ref=` and never leaving the site) shows its params'; every other address shows the app's own. One look
for all three, the Board: the light canvas, an ink panel saying who or what
it is, the record as the app's board tiles in the tracker's colour.

`src/utils/pagePreview.js` (pure) says which card an address gets
(`previewTarget`) and builds each as a model of words and figures.
`og/read.js#cardFor` reads what a page's card needs with no session (the
account's host, Bluesky's AppView, this app's index with the anon key) and
never throws; `og/board.js` lays a model out for Satori; `api/og.js` draws
the PNG (`?path=<address>`, a share link's params, or neither). A link
reader doesn't run the app, so `vercel.json` sends requests whose
`User-Agent` is a reader's, on those pages' addresses, to `api/page.js`,
which answers with the app's own shell wearing the page's tags
(`og/tags.js`); a person gets `index.html` as before, and nothing redirects.
`index.html` carries the default tags, its `og:image` at `APP_ORIGIN`
(`src/constants/app.js`; a build's `VITE_APP_URL` wins).

**A preview is a broadcast surface**, held to what the feeds and public
profiles are: a tracker Off your profile, an entry moved off it (D-38),
anything in a space, an undeclared group and an address that names nothing
all get the app's own card, byte for byte, so a preview never says whether
something private is there; a form's private and off-profile columns never
reach a card. Anything new a card says goes through the same filters
(`feedItem.js#broadcastItemFields`, `entryOnProfile`), and
`check-link-previews` fails when it doesn't. A group's card says its handle
only: a group's name, about and members are not public. Feedback's cards go by
the board's owner and the moderators they named alone (`og/read.js#boardOf`,
rule 25): hidden gets the app's card, and a board that couldn't be read says
what it is for, never that it is empty. A new public page gets its card in
`previewTarget`, `PAGES` and a rule in `vercel.json`, or it shows the app's own.

Every host `og/read.js` asks is named by a stranger, so it asks only https
to a name (no address, no port, no credentials), follows no redirect (one
hop for a picture), and stops at a size and a time. An edge function can't
look a name's addresses up before connecting, as `backend/lib/hosts.js`
does: `docs/OG.md` says what that leaves open. A read that failed is never
read as none (`settled: false`, the card kept a minute, not an hour). A
card is a snapshot: dates as dates, never time left; figures in the owner's
saved units, else metric; "this week" in UTC. Emoji are pictures Satori
fetches, and a card draws without them when they can't be had.

Two things about drawing a card. Satori (`@vercel/og` 0.6.8) never starts
a line with a word led by `@`, `#`, `-` and a few more marks, so a text
with one is laid out word by word (`og/board.js#flow`) and cut by the two
faces' real widths (`ADVANCES`, held to the font files by the check). And
it can't draw a WebP, which is what Bluesky's picture host answers with, so
a face at an address of that shape is asked for as its `@jpeg`
(`og/read.js#drawable`).

Deployed on 2026-12-31 and asked from outside with `curl`: the build, the
rule that tells a link reader from a browser, a group's address, the shell,
the emoji, the index at the edge, and cards for real profiles, trackers,
entries and a group all work (`docs/OG.md`, "What the first deploy
showed"). It also showed the two faults above, mended since and not yet
seen deployed. No real service has been given a link, and no challenge,
route or custom colour has been drawn from a real record: `docs/OG.md`,
"What only a deployment can show" (plan P19.2). Share on a profile gives the
profile's own address and nothing after it (`friends/share.js#profileLink`,
P19.4), an invite an address of its own (`/invite/…`, D-78), and every other link
the app gives is a page's own address with `?ref=`
alone (P19.5; `docs/OG.md`, "The links the app gives"): never build one with a
title or a figure in it. Not built (P19.3): a tracker's own post opening its page
rather than Home, a post's card in its tracker's colour.

**Sharing one tracker or one log** (P19.7; web only, iOS spec 00's I-188; spec §6
"Sharing a link", §10.98). A menu behind three dots begins with Share wherever that
tracker or log has a card of its own, and nowhere else: `utils/recordShare.js` (pure;
`check-sharing`) says which, so never one off a profile or in a space, and has the
words ("Copy link" where there is no share sheet). Build the item with
`screens/shared/shareItems.jsx` (`shareTrackerItem`, `shareEntryItem`) and the link
with `friends/share.js#trackerLink` or `entryLink`, by DID. A card of several logs
asks which (`friends/ShareSheet.jsx`). **What a share sheet is told goes to another
app**, so name a log with `entryShareName`, never with a row's own words, which your
private columns are joined into.

**Referrals** (`sql/018`; Inviting friends, below, is what stands on it). Every shared
link but a profile's carries `?ref=<handle>`, or is an invite's own address; `main.jsx`
captures it before the OAuth redirect (`referralService.captureRefFromUrl`), and
after sign-in `resolvePendingReferrer` sets `state.pendingReferrer` but writes
nothing. Attribution is a choice: only on accept does `trackerStore.acceptReferral`
write the singleton **`app.ethogram.referral`** (rkey `self`, `referrer` DID;
once only); `declineReferral` drops it. The consumer indexes
`trackerapp_referral_records` (and notifies the referrer), and the
`trackerapp_referrals` view counts per referrer. Rewards show only what exists
(D-23): `XP.referral = 100` (in the levels view), the recruiter, evangelist and
ambassador badges and a rank tier (`utils/referrals.js#invitesModel`, over
`referralService.referralPerks`, which also still computes the old scheme and
supporter unlocks that nothing shows). Accepting can also follow the inviter
(Also follow them, ticked). UI: `/settings/invites` (`screens/settings/Invites.jsx`: Invite
friends, copy the link, what it earns, who joined and the ladder), and the question
(`hooks/useReferralInvite.js`) in first run's first step
(`onboarding/InvitedStep.jsx`), once more in an account's first two weeks
(`app/effects/InviterPrompt.jsx`) and behind Settings' You were invited row
(`settings/ReferralSheet.jsx`).

**Inviting friends** (P52, D-78; `docs/SUPPORTERS.md`, "Earned by inviting
friends", `docs/OG.md`, "Invites"; web only, iOS spec 00's I-180; no artboard, spec
§6 "Invites", §10.90). Two things that don't need each other.

*An invite is to something.* `/invite/<handle>[/challenge/<did>/<rkey>|/group/<handle>]`
(`utils/inviteLink.js`, pure, no imports: the boot and the edge read it), each with a
card of its own. Nobody stays at it: `main.jsx` keeps the invite on the device
(`services/referralService.js`, `tracker-pending-ref`, which a plain `?ref=` never
overwrites) and goes on to the page. One sheet makes every one of them
(`app/overlays.js#openInvite(target)`, `screens/invite/InviteSheet.jsx`): Just the app,
your challenges, your Atmosphere Groups (`utils/inviteTargets.js`), never anything in a
space, with the real card shown. **A card, and a page, name who is asking only where it
is true to**: an account that was found, uses the app and isn't taken down, and beside a
challenge one that is in it; a group's card names nobody.

*Friends who use the app earn months as a supporter*: 3 for three friends, a year for ten,
each once. **Who counts and what it gives are the server's** (`sql/042`'s
`trackerapp_invites`, called by the supporter status; the numbers in
`backend/lib/invites.js`): new here, said you invited them within two weeks, made a
tracker, logged by hand on three days. It is a row of the supporter entitlements
(`provider` `invites`, always with an end), waits while other support counts, and is
support like any other. The status's `invites` is read by `utils/invites.js` (pure, every
word; `check-invites`) and `hooks/useInvites.js`, which asks nothing of its own. **Null
promises nothing**: no screen mentions earning unless the server said the steps, so a
read that failed, or a server without `sql/042` (applied 2027-01-02), says nothing of it.

UI: the Invite card (`screens/invite/InviteCard.jsx`: a place for each friend on the way)
on Friends and You, the sidebar's link (`ui/shell/Sidebar`'s `invite`), a public
challenge's Share and its Invite people, a group's page, after making a challenge, "Bring a
friend along" under a check-in's summary on some days of its streak, the Support sheet's
"Or bring 3 friends for 3 months free", and toasts as it moves
(`app/effects/LimitsWatcher.jsx`). Never on Home. For whoever was invited, one line says
who asked (`screens/invite/InvitedBy.jsx` over `hooks/useInviter.js`) on the landing, a
public page and the sign-in. Deleting your data deletes who you brought and what it earned;
a friend who deletes theirs still counts, as nobody. Preview: `--social --invites 1/2`,
`--referral mira:challenge`.

**Supporters** (`docs/SUPPORTERS.md`). Three ways to pay, two to be given it, and one to
earn it (Inviting friends, above); one badge. A recurring
**Stripe** subscription (monthly/yearly, run through the BFF:
`backend/api/stripe/{create-checkout-session,create-portal-session,webhooks,status}.js`;
the price ids live only on the backend as `STRIPE_PRICE_MONTHLY`/`_YEARLY`, and only
those prices count; checkout takes the session token and stamps the session's
DID into Stripe metadata, never a DID from the form; the webhook applies nothing
without `STRIPE_WEBHOOK_SECRET`; the Stripe account is shared with Anisota, whose
webhook acts on any subscription with a `user_did`, so ours are stamped
`ethogram_did`, never that); an **App Store** subscription from the
iOS app (the app and its backend are built,
`docs/ios/port/24-supporters-storekit.md`, and nothing is set up in App
Store Connect yet; the backend is
`backend/api/appstore/{account-token,verify,notifications}.js`
over `lib/appstore.js`, `lib/appstore-db.js` and Apple's root certificate
embedded in `lib/apple-roots.js`, through `@apple/app-store-server-library`; a
purchase belongs to the account whose app account token, a random UUID the
backend issues per DID, it carries; off, 503 `not_configured`, until
`APPSTORE_BUNDLE_ID` and `APPSTORE_APP_APPLE_ID` are set); and a **Patreon**
link (`VITE_PATREON_URL`). `sql/027` keeps every subscription as one private
row of `trackerapp_supporter_entitlements` (provider, its id, state, expiry;
written only through `trackerapp_apply_entitlement`, which never lets an older
event overwrite a newer one, nor a future-dated one hold a row, and
`trackerapp_claim_entitlement`, which only fills an unclaimed App Store
purchase's DID, so a stale verify still claims it and a second account gets
409) and makes
`trackerapp_supporters` a public view of `did` and `status` alone, listing only
the DIDs that support now, the union of every provider (`lib/supporters.js`:
`isActiveNow`, `mergeEntitlement` and `claimEntitlement` are the SQL's JS
twins, a parity contract;
016's table, with its Stripe ids, kept private as `trackerapp_supporters_016`).
The authenticated `status` endpoint answers `{ active, tier, source, sources }`,
`appStoreConfigured` and `prices`, what the two plans cost, read from Stripe
by the backend and kept ten minutes (`lib/stripe.js#planPrices`; never a
price id, and null for a plan it couldn't read). UI (P18.8, D-47; spec §6
"Free limits and Support the app", §10.52; web only, iOS spec 00's I-146):
someone who isn't a supporter has the Support card at the foot of You
and at the top of Settings (`screens/you/SupportCard.jsx`: the price, and how
much of what is free is in use, a slot per tracker,
`screens/shared/TrackerSlots.jsx`) and, from 1000px, a Support the app link
over the sidebar's account (`ui/shell/Sidebar`'s `support`); a supporter has
neither, only Settings' Support the app row. Each opens the Support sheet
(`screens/settings/SupportSheet.jsx`): how the app is paid for, what is free,
what support gives with a preview of your name wearing the badge, and in the
sheet's foot, always in view, a button for each plan with Stripe's price
(the monthly one the primary; never a list of plans to pick from, which a
phone hid under the fold, P18.9), Patreon as a quiet link; once you are one, Manage your support while a Stripe plan counts and
Stripe is offered, or Manage on Patreon for a Patreon supporter
(`useSupportInfo.js#supportSheetChoice`; one who supports only through the
App Store is told to change it in their Apple Account's settings). Nothing is
shown when none is set up and you aren't one. `utils/supportPitch.js` holds
the rules and every word (pure; `check-support`); `hooks/useSupportPitch.js`
has `useSupportPlaces()` (who is shown what, over `useSupportReading()`,
which asks the server nothing: what the shell draws must not add a request to
a launch) and `useSupportPitch()`. "No ads" is never the opening or among
what support gives: nobody is shown one. Stripe returns to
`/settings?support=…` (`hooks/useSupportReturn.js`); the badge is under Public
profiles. Preview: `--stripe configured --limits 12/2`, `--prices`.

**Full access without paying** (P30, D-55; `docs/SUPPORTERS.md`, "Full access
without paying"). Two more sources in that union, `sql/037`. **`grant`**: people
on a list admins keep, a row each of `trackerapp_supporter_entitlements`, its
`tier` the role (`admin` may change the list, `member`), written only by
`trackerapp_set_access`, which checks the asker and never takes the last admin
off; the first admin is made by hand in the SQL editor. **`anisota`**: every
current member of Anisota, read live through the private view
`trackerapp_anisota_members` over its `public.membership_tiers` (the same
Supabase project; nothing copied or written; a tier Anisota adds is added to the
view). The public badge view lists either only once the account has used this
app, so it is never a list of Anisota's members. The status's `source` names one
of them only where nothing paid for counts, and `utils/supportPitch.js#supportVia`
is how a screen asks: whoever doesn't pay is never thanked for paying nor told
their support ended (`limits.js#endedWords`, the reading's `via`). `admin` in the
status decides only what is drawn; `backend/lib/access.js` asks again on every
call. UI: `/settings/access` (`screens/settings/Access.jsx`,
`hooks/useFullAccess.js`, `services/accessService.js`, `utils/fullAccess.js`), a row
on Admin (D-71) for an admin; spec §6, §10.62. iOS has the words and not
the page (iOS spec 00, C-322, I-156). Preview: `--access list`, `--stripe anisota`.

**Admin and Usage** (P45, D-71; web and server, iOS spec 00's I-174; no artboard,
spec §6 "Admin", §10.83). Whatever is for whoever looks after the app is behind one
Settings row, **Admin** (`/settings/admin`, `screens/settings/Admin.jsx`), drawn for a
moderator (D-66) or an admin (D-55), two lists on purpose: a row there for each part
each may open, its page going back by `useYouBack('admin')`. A new part is a row in
`Admin.jsx`'s `rows`, never a second one in Settings (`check-you` fails on it).

Under the rows, for an admin, **Usage**: eight tiles drawn as the board draws a
tracker, by day, week or month (`?by=`), who logged the most, and a page for each
measure (`/settings/admin/usage/:measure`, `Usage.jsx`) drawn as a tracker's page is,
its chart `screens/tracker/Trends.jsx#TrendsSection` over a model of its own. They
only look like trackers: no record is written and nothing is kept on the device.
`utils/usage.js` (pure; `check-usage`) has the measures and every word, over
`hooks/useUsage.js` and `services/usageService.js`.

The figures are `sql/040`'s, one answer (`trackerapp_usage`) through `GET
/api/admin/usage` (`backend/lib/usage.js`), which asks the database who is an admin at
every call. Logs, trackers and the rest are counted from the index, backfill left
out. **Opening the app is counted apart**, since about half of the people who open it
on a day log nothing in public: `/oauth/session` calls `trackerapp_seen` beside its
reads, never waited for past its own answer, which keeps an account's first and last
day and a number for each day, week and month, so which days someone opened it can't
be read back. Three rules: people counted in a day are **never added up** into a week
(the server counts each period by itself); a period from before something was counted
says "Not counted then", never 0 (rule 9); and the page never says who only opened the
app, its one list being who logged the most in public. Days run in Eastern
time (`lib/usage.js#ZONE`, which `sql/040` starts its counts in too), or
`USAGE_TIME_ZONE`'s zone. What it keeps is in the privacy policy ("How many people
use") and goes with Delete account. Live since 2027-01-02, and not yet
seen signed in.
Preview: `--usage <mode>`.

**Free limits** (P18, D-43; `docs/SUPPORTERS.md`, "The free limits"). Without
supporting the app, so many active trackers and custom boards can be used at
once (10 and 2 as decided); no feature is paid. The numbers are the backend's
(`FREE_TRACKERS`, `FREE_BOARDS`; `backend/lib/limits.js`), sent by
`/api/stripe/status` as `limits`, and null, so nothing is limited, unless Stripe
can take a payment. `utils/limits.js` holds the rules and every word (pure;
`check-limits`): the oldest stay in use, a tracker made by joining someone
else's challenge isn't counted while it runs, and support that ended keeps its
effect for 30 days. `state/limitsStore.js` keeps the last answer on the device
(`tracker-support-<did>`; none known limits nothing), and the store marks what
is past a limit in `set()`: a tracker's `overLimit` is the limit it is past, a
board's is `true`, beside `value` and never in the record. Such a tracker is
read only, as an archived one: ask `isReadOnly(tracker)` where a screen means
"takes no log", and `archivedAt` only where it means archived (architecture
rule 19). **The app enforces it and the server refuses no write**, since the
outbox drops a refused write for good. `createTracker`, `createDashboard` and
`toggleArchive` can refuse (null, null, `{ ok: false }`); `useRoom()` says what
is left. UI: `screens/shared/LimitNote.jsx`, the Support sheet as an app overlay
(`openSupport`), spec §6 "Free limits and Support the app"; both Trackers
views say once, over their trackers, how many are read only and why
(`pastLimitWords`, `TrackersTop.jsx#PastLimitNote`). iOS has the same rules and words
(`Util/Limits/`, held to `utils/limits.js` by `Fixtures/limits.json`; iOS spec
00, C-304), and Siri, widgets and Apple Health go by them: change one, change
both. Group size on our own host is open (P18.6). Preview: `--limits 5/1`, `--stripe ended`.

**Search and commands** (P24, D-49; web only, iOS spec 00's C-318 and I-147;
no artboard, spec §6 "Search and commands", §8 "Keys", §10.53). One field
over one list, from anywhere in the signed-in app: `⌘K` on Apple's
keyboards and `Ctrl K` elsewhere, the sidebar's Search button, and `/` on a
page with no search of its own. Never signed out, in a flow or while the
gate holds the app. A dialog pinned near the top from 1000px, a bottom sheet
under it; **nothing on a phone's screen opens it yet** (§10.53).

`utils/palette.js` (pure; `check-palette`) says what it lists and every
word: before a search, On this page (your own tracker: log it, its clock,
its history, its settings), Suggested (the check-in that is due, the running
clock, Log something), Make something, then Go to; a search finds trackers
(each also as "Log …"), check-ins, areas, boards, challenges, groups, each
kind of tracker to make, pages and a few actions (the theme, the keys,
Switch account). A row is data, `{ group, title, glyph, keys?, run }`, and
`app/commands.js#runCommand` is the one place that turns `run` into a call
(a path through `nav.js#goPlace`, which tells a page under You where it was
opened from; an overlay; the clock; the theme). `hooks/usePalette.js` reads
only what the device holds, so it opens at once and works offline.

Three rules (architecture rule 20). **Nothing it lists deletes, archives
or signs out**: a command that can't be undone stays on its page. **People
are searched only when asked** (`isPeopleQuery`: a search that begins with
`@`, or the row "Find “x” on Bluesky"), so what is typed to find a tracker
never reaches Bluesky, and the privacy policy is unchanged; a failed people
search is said, never read as no one. **The shell imports neither
`palette.js` nor `commands.js`**: it opens the palette through
`app/overlays.js#openPalette` and takes the few words it draws from
`utils/shortcuts.js`, so the model, the runner and both sheets load with
the palette (`/app.js` grew 8 kB for all of it).

The keys are `utils/shortcuts.js` (pure): the one list the bindings
(`GO_KEYS` through `nav.js#goBindings`, `TRACKER_KEYS` through
`commands.js#trackerBindings`), the palette's hints and the Keyboard
shortcuts sheet (`screens/palette/ShortcutsSheet.jsx`, `?`) all read, so a
new key is added there first. `app/keyboard.js` takes three kinds of
binding: a single key (off with D-17's setting, never in a text field or
under a sheet), a chord (`'Mod+k'`: only the platform's own modifier, from a
text field too, never over a sheet) and a sequence (a map of next keys, as
`g: { h, t, … }`, within 1.5 s). `G` then `H`, `T`, `F`, `Y`, `C`, `G`,
`N`, `S` go to Home, Trackers (the board), Friends, You, Check-ins, Groups,
Notifications and Settings; `L` logs (this tracker on its page), `?` lists
the keys, and your own tracker's page adds `E` (settings) and `H`
(history). New area and New board are app overlays since (`openNewArea`,
`openNewBoard`), and New tracker takes `?kind=<id>` for every kind
(`nav.js#newTrackerKindPath`). A sheet's body that scrolls with nothing in
it to Tab to is a Tab stop (`ui/Sheet`). Every detail of D-49 is a default
the owner hasn't reviewed; not seen on a Mac, in Safari or Firefox, or with
a screen reader. Preview: `--press Control+k`, then `--type` and
`--press Enter`; `--press ?`.

**Feedback** (P35, D-61; `docs/FEEDBACK.md`, read it first; web only, iOS
spec 00's I-161; no artboard, spec §6 "Feedback", §10.71). A public board at
`/feedback` where people send a bug, a suggestion or a question, vote for
what others sent and reply, and the board's owner and moderators set a
status, pin, hide and close replies. Every record is one of userinput.app's
(`app.userinput.*`, the ones Anisota's board uses; `constants/feedback.js`'s
`USERINPUT`), in the repo of whoever made it: a `discussion`, a `reply`, an
`upvote` at the discussion's own key, and for moderators `status`, `pin`,
`hide` and `lock`; the board itself is one `space` at a key the app knows
(`FEEDBACK_SPACE_RKEY`, the record the owner made at userinput.app on
2027-01-01) in the repo of the app's own account (`FEEDBACK_OWNER_DID`,
`ethogram.app`; a build's `VITE_FEEDBACK_OWNER_DID` names another), and
`member` records there name the moderators. **No lexicon, table or server of ours**, and
nothing kept on the device.

Three rules (architecture rule 25). **Records are built only in
`utils/feedback.js`** (pure; every word of the screens too, `FEEDBACK_COPY`)
**and written only through `services/feedbackService.js`**, over the
network, never the outbox; `state/feedbackStore.js` holds one entry an
account in memory, and every read and write asks `mayWrite`. **A status, a
pin, a hide, a lock and a member record count only from the owner and the
moderators the owner named** (`moderationOf`, `moderatorsOf`), read from
those repos and never from an index, where anyone's would be found; the
store refuses such a write from anyone else before it is sent. **A failed
read is never an empty board** (rule 9): only the owner's host saying there
is no board is "Feedback isn’t open yet".

Reads: the board's record and the moderators' from their hosts, your own
feedback, votes and replies from your own host, and everyone else's through
Microcosm's Constellation (which records link to the board and to each
discussion) and Slingshot (each record), two public services the privacy
policy names. Votes and replies are shown at once and put back when the
write fails; a count this device moved is shown as moved for two minutes.
**Sign-in doesn't ask to write these**: the nine collections are an
integration (`backend/lib/scopes.js`' `INTEGRATIONS.userinput`), asked for
by step-up at the first write (`screens/feedback/parts.jsx#useAllowGate`
over `useWriteAccess(FEEDBACK_WRITES[…])`, the Allow sheet). Delete my
Ethogram data leaves feedback where it is, and its page says so
(`accountDeletion.js#staysLines`).

UI (`screens/feedback/`, a page under You in `ui/SubColumn`, reached from
Settings' Feedback row, Search and commands' "Feedback" and "Send
feedback", and a phone's plus, P50.5): `Feedback.jsx` the board (Top | New | Yours, Kind and Show on
the address; Active leaves out Done, Declined, Duplicate and Closed; a
moderator's status select on each row, with Undo), `FeedbackItem.jsx` one
piece of feedback at `/feedback/:did/:rkey` (its status and note, the vote,
the replies, More: Edit, Delete, Report, and a moderator's Set status, Pin,
Hide, Close replies), `FeedbackSheet.jsx` the form as an app overlay
(`openFeedbackForm({ uri })`; its "See what others sent" opens the board and
keeps what was typed, in memory), `ModeratorSheets.jsx` (Set status, the
owner's Moderators), over `hooks/useFeedback.js` (`useFeedback`,
`useFeedbackItem`, joined by `boardOf` and `threadOf`). Signed out it is the
sign-in. The board exists since 2027-01-01 (plan P35.4): the owner made it
and named a moderator at userinput.app, so the record has no tags and the
app offers its own three kinds (`kindsOf`). Its reads were run against the
real index and cache over Anisota's board and the real board's own records;
a pasted link to the board or to one piece shows a card of its own (P19.6, "Link
previews"); this app has written no real record yet (P35.5), and
every detail of D-61 is a default the owner hasn't reviewed. Preview:
`--feedback [mode]`; `check-feedback`.

**Updates** (P42, D-68; `docs/UPDATES.md`, read it first; web only, iOS spec
00's I-171; no artboard, spec §6 "Updates", §10.80). The news about the app: a
page at `/updates`, each update a public record written from inside the app,
and a row for it in everyone's Notifications. In the code it is **news**
(`constants/news.js`), since an update there is a new build. The records are
standard.site's, unchanged: one `site.standard.publication` at a key the app
knows (`NEWS_PUBLICATION_RKEY`) and a `site.standard.document` for each, its
text in Markdown, **all in the repo of the app's own account**
(`NEWS_OWNER_DID`, `ethogram.app`; a build's `VITE_NEWS_OWNER_DID` names
another). One signed by a person names them in `contributors`, and is in that
account all the same. **No lexicon, table or server of ours.**

Three rules (architecture rule 27). **Records are built only in
`utils/newsEdit.js`** (pure; every word of the screens too, `NEWS_COPY`) **and
written only through `state/newsWriter.js`**, over the network, never the
outbox. **Who may write is whoever has the app's account signed in on this
device**, from it or from another account there: the write goes with that
account's own token (`oauthClient.agentFor(did)`, null where it isn't signed
in here; for nothing else), so there is no list, and being a moderator (D-66) or
having full access (D-55) has nothing to do with it. **The shell loads only
`utils/news.js` and `state/newsStore.js`**: how one is written, its words and
the Markdown reader (`utils/markdown.js`, blocks as data, never HTML, a link
only by `safeHref`) come with the screens.

Notifications are worked out on the device, with nothing sent to anyone:
`app/effects/NewsSync.jsx` reads the newest ten from the account's host five
seconds after a launch and as the app comes back to the screen, once an hour at
most, keeps them on the device (`tracker-news-v1`, the same for every account
here), and `utils/news.js#newsRows` makes the rows: only what came out after
`preferences.onboardedAt`, none for the app's account nor for whoever signed it.
No push and no email. Permission isn't part of sign-in
(`backend/lib/scopes.js`' `INTEGRATIONS.standard`): `screens/news/parts.jsx#useNewsGate`
asks at the first write, in the app's account, or offers the switch to it.

UI (`screens/news/`, a page under You in `ui/SubColumn`, from Settings'
Updates row, the landing's foot and Search and commands): `News.jsx` the list and
Set up updates, `NewsItem.jsx` one at `/updates/:rkey`, `NewsEditor.jsx`
(`/updates/new`, `/updates/:rkey/edit`: From, Title, Summary, Text with Write |
Preview, Picture; a new one kept on the device as it is typed, an edit asking
before it is left), over `hooks/useNews.js`. The list and each update are public
signed out (`publicPageOf`: `updates`, `update`) with link cards of their own;
`vercel.json` has a second rule for them, for whatever sends no
`sec-fetch-dest`, so a program checking a page against its record gets the
`<link rel="site.standard.…">` tags. Built over fakes alone: the publication
isn't made, no real host has been asked, and the `rel` names come from other
people's write-ups. Every detail of D-68 is a default the owner hasn't reviewed.
Preview: `--news [mode]`; `check-news`.

**Moderation** (`sql/021`, `sql/038`, `docs/MODERATION.md`), four parts. **(1) Private
reports**: the one sensitive artifact that is deliberately NOT a PDS record.
`services/reportService.js` posts to the BFF (`backend/api/moderation/report.js`,
authenticated, service-role insert; 503 `not_configured` when there is nowhere to
keep it, at most 20 an hour per account) into the private `trackerapp_reports`
(RLS on, no select policy, revoked from anon/authenticated; moderators read it through
the backend, (4) below). One sheet (`screens/moderation/ReportSheet.jsx`,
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
reply row, whose sheet says it is for new trackers. **(3) Blocks**: `app.ethogram.block` (mirrors
`follow`: subject DID, deterministic rkey, `blockUser`/`unblockUser`/`isBlocked`;
blocking drops a follow; no notify; Block with Undo in
`screens/moderation/block.js`). The consumer indexes `trackerapp_block_records`;
enforcement lives at the read surfaces in both directions
(`feedService.loadBlockExclusion`, seeded with local optimistic blocks; who blocked
you is kept in memory for two minutes, `utils/blockMemory.js`, and asked for beside
the rows): feeds,
counts, threads, notifications and the leaderboard drop the pair, a blocked
profile shows only that it is blocked, and a failed block read
fails closed: nothing in a feed, a thread or a list of people from the index (a public
board, Starting soon, the leaderboard, Discover, your followers, "You follow them on
Bluesky"), nor on a page about one person, shows while that answer is out or after it
failed (`hooks/useChallengeBlocks.js`: a new list waits for its `known`). Counts and
Bluesky's own people search go by the last answer.
Managed at `/settings/blocked`. Deploy `sql/021` BEFORE the consumer (a missing
column or table is a real upsert error). **(4) What a moderator can do** (P40,
D-66; `docs/MODERATION.md` §4, read it before touching any of this). A
moderator is an account the backend's `MODERATOR_DIDS` names
(`backend/lib/moderators.js`): `/oauth/session` says `capabilities.moderator`
(`useAuth().moderator`, `hooks/useModerator.js`), which only decides what is
drawn, and `backend/api/moderation/review.js` (`/moderation/review`: GET the
queue, POST an action or a `lift`) checks the list on every call. Three
actions, each undone the same way, and Dismiss: **hide** one record for
everyone (a check-in, a reply or a note, a tracker, a challenge), **limit**
an account (Keep off feeds: off All, Following, Discover, Starting soon and
the leaderboard; its profile and links still open) and **stop** it (nothing
of theirs is shown to anyone else); one level per account. **The person
isn't told** in this first pass: no notification, nothing on their own
pages, and nothing asks the index about the viewer's own account.
**Enforced in the index** (`sql/038`), so every client honours it: a hide
and a stop in the "Public read access" rules of sixteen tables (one rule: a
row isn't served when it is a stopped account's, a hidden record, or points
at a hidden record or at any record of a stopped account, so other people's
replies and likes under it go too), which see the
private list (`trackerapp_moderation_actions`, service role only) through
three functions in `trackerapp_private`, a schema that must never be added
to the API's Exposed schemas; a limit in the views the feeds read
(`trackerapp_feed_entries`, `…_tracker_discovery`, `…_challenge_discovery`,
`…_xp_leaderboard`), while a profile reads `…_profile_entries` and
`…_profile_trackers` and a challenge's board `…_challenge_standings` (the
leaderboard itself is closed to the app's key; that view alone runs as its
owner), each asked first with the older name as a fallback, a missing one
asked for again five minutes on (`services/views.js#onView`). Anything new
the app's key can read must be under the rule or a `security_invoker` view,
or `check-moderation-sql` fails; a new read with the server's key (as the
email digest's) filters by the probe itself. A limit never lowers a stop.
Only one of this app's own records can be hidden: a report about feedback
(D-61: userinput.app's records, sent through the same sheet) is in the queue
as "Feedback by …" with the account's choices and Dismiss, and the endpoint
refuses a hide of any other app's record (`not_indexed`), which the index
never holds (`utils/moderator.js#canHide`, `feedbackSubject`).
A page read straight from someone's host asks `rpc trackerapp_moderated`
first (`services/moderationService.js#loadModerated`, `hooks/useModerated.js`;
a failed answer is never "not hidden", rule 9; asked by DID and
`at://<did>/…` only, `utils/moderator.js#probeKeys`, so the two short
addresses resolve a handle first, `app/RecordRoute.jsx#ShortRecordRoute`;
the lists of challenges you joined ask through `useTakenDown`) and draws
`screens/moderation/TakenDown.jsx`; link previews ask too and fail closed
(`og/read.js#standing`, `docs/OG.md`). UI: the moderator's items under Report
in every More menu that carries it (`screens/moderation/items.jsx#moderatorItems`
over `utils/moderator.js`, pure, every word; a hide at once with Undo, the
two account actions through `ModerateSheet.jsx`, `openModerate`), and
`/settings/moderation` from a Moderation row on Admin (D-71) drawn only for a
moderator (`screens/settings/Moderation.jsx`: Reports grouped by subject,
Hidden, Log; `state/moderationStore.js`, in memory only, asking `mayWrite`).
Deleting your data deletes what was undone or dismissed but keeps whatever
still stands (a hide, a limit or a stop) as one mark (`account-tables.mjs`'
`moderation` rule, the privacy policy's "What moderators do"). iOS has the
same (`docs/ios/README.md`). On since 2027-01-02, with two moderators
(`docs/SETUP.md` §9b); who moderates and who has full access (D-55) are two
lists on purpose. No moderator has used it signed in yet. Preview: `--moderator`, `--moderated`; spec §6 "Moderators", §10.78.

**atproto Spaces (private data)**: support for the permissioned-data
extension ([proposal 0016](https://github.com/bluesky-social/proposals/tree/main/0016-permissioned-data)),
in the form the live network launched in December 2026; the alpha's forms are
gone from the web, the backend and the iOS app ("From the alpha" in
`docs/SPACES.md`). Read `docs/SPACES.md` before touching anything
space-related. The default is unchanged: trackers go to the public repo and onto the firehose. Two space type
declarations (`"type": "space"` lexicons, which `validate-lexicons.js` also checks):
**`…personal`** (skey `self`, one private space per account, which also holds
the private parts of public form rows and of areas: Private fields, Areas; and
private check-ins, boards, settings and a clock, D-50) and
**`…group`** (skey
TID, a space several people share: a private group on its creator's account, or
an Atmosphere Group's tracker space, below); `constants/spaces.js` mirrors them
and holds `SPACE_COPY` and the policies: `personalspace` for the personal space,
`memberspace` (a member list, published into the space) for a private group. A
change to either declaration is published from `main`
(`.github/workflows/lexicons.yml`, over `scripts/publish-lexicons.mjs`):
a host looks both up at sign-in, and refuses the sign-in when it can't.
`src/utils/spaceUri.js` owns the
`at:space/{authority}/{type}/{skey}[/{did}/{coll}/{rkey}]` form (no `at://` form
of a space URI exists; `isAtUri` is true for either kind): parse with it, never
by hand. `services/spaceService.js` wraps `com.atproto.space.*` +
`com.atproto.memberspace.*` through the existing BFF agent; `state/spaceStore.js`
holds capability + membership and is one-directional so `trackerStore` can import
it. **Writes ride the existing outbox:** a record's destination is *inferred from
the parent it already names* (`trackerStore.inferSpace`: a tracker in a space has a
space-form `uri`, entries carry `tracker`, participants carry `challenge`), the op
has a `space` field the drain switches on, and `space` is part of the coalescing
key. A record only follows its parent into a space whose type **declares** that
collection. A tracker's destination is **fixed at create** (moving one would
rewrite its URI and every URI referencing it). Reading your own repo in a
space is an OAuth-only call, one paged `listRecords` with no collection; reading
*another member's* needs a space credential
(`authorizeSpaceSync` at the authority's host) bound to a key the caller holds,
each request signed with it (RFC 9421), so that runs in the backend
(`backend/lib/spaces.js` → `POST /spaces/read`: every writer `listWriters`
names, less what the authority took down; `partial` when a writer's host didn't
answer, which a caller must say rather than show a short list as whole; 28 things asked at
once, at most 6
of any one host). There is **no firehose for permissioned data**, so the
consumer/AppView can never index any of it, which is also why the **private group
challenge board** is worked out in the app, while the public one reads the index. The
backend's pinned SDK predates spaces: space NSIDs pass through raw via the
OAuth session's `fetchHandler`. The `space:` OAuth grant is **env-gated**
(`ENABLE_SPACES`, off by default, on in production since 2026-12-27; once on,
leave it on, or a deleted account's spaces can't be found). A host that refuses
those words is asked again without them (`api/oauth/login.js`), so the account
signs in with spaces off; a session from before the flag needs signing out and
in again. PDS support is probed and cached; a cached no is asked
about again at each launch, and the store is `checking` until the answer is in. **The leak
rule:** a public record storing a private record's at:// URI publishes that space
and its contents, so `utils/spaceUri.js#sameRepo` (the store's `canReference`) gates
every cross-reference (folders, whose personal-space members go in the area's
private part, board charts, linked milestones, a copy's `source`), `copyTracker`/`updateFolder`/`deleteFolder` keep a duplicate or a folder
in the repo it came from, Friends' All feed never carries a space tracker, and
auto-share to Bluesky is a **hard stop** for anything in a space. A space tracker
also gets no likes or replies and no Agent access; one in a group's space no
check-in, photos, board or synced clock either. **What a space keeps is asked for**
(`spaceStore.personalKeeps`, `hooks/usePersonalKeeps.js`): a host lists the type's
declared collections in the grant at each token refresh, from a copy of the lexicon up
to a day old, so after a change to the declaration a sign-in gains it by itself, and
until then the app does what it did (architecture rule 21). UI: "A
private space" is the third choice under Who can see it
(`settings/WhoFields.jsx#VisibilityChoice`, with Which space and
`SPACE_COPY.notEncrypted` in its description) in New tracker and settings, and
in each pick's menu on first run's last step (your own space only; First run,
above); Start
something together asks Who it is for (a public challenge, or a group or circle:
a circle, or an Atmosphere Group's tracker space);
`/settings/spaces` (`screens/settings/Spaces.jsx`: whether spaces work here and why
not, Just you, Circles); New group or circle at `/friends/groups/new-group`
(`screens/groups/NewGroup.jsx`, made over the network, not queued; it asks which
kind where Atmosphere Groups can be started); a circle's page
at `/friends/groups?group=<space uri>` (`GroupPage.jsx`: its challenges' standings through
`hooks/useGroups.js#useGroupBoard`, its first members, delete); a member's tracker in a space
through `RemoteTracker`; a space tracker's Sharing section prints the hard stop in
place of the controls. `scripts/preview/shoot.mjs --spaces` serves both gates and a
two-space fixture. Deferred (`docs/SPACES.md`): XP from space activity (would break the SQL⇄JS parity contract),
incremental `listRepoOps` sync, moving a tracker between repos, leaving a
private group (its list is its owner's).

**Atmosphere Groups** (D-34, `docs/GROUPS.md`; read it before touching any of
this). The kind the app calls a group, beside the private one, a circle (D-84): an **account of its own**
(a DID) on a group host, by the open `org.atgrp.*` spec
([atmospheregroups.org](https://www.atmospheregroups.org/), in beta), with
members, roles, rules and a join policy (open, ask, or invite only) that every
app supporting the spec shows. The app's own records in one (trackers, entries,
challenges) live in a space of the same type as a private group's,
`app.ethogram.group`, under the group's DID with an `org.atgrp.policy`, so
everything under Spaces holds there too. No lexicon of ours: the names are in
`constants/groups.js` (`ATGRP`, `GROUP_COPY`).

Everything done in a group is one of two sessions, never mixed. **As the
person**, with their ordinary sign-in: read a group's profile and roster
(`/spaces/read`), make their inbox, write their confirmation, and call the
group's host through their own PDS (`atproto-proxy: <host DID>#atgrp`). **As the
group**, a session of its own per person and group: the host is the group's
OAuth server, the person approves there, and the host narrows it to their roles
and decides every write. `backend/lib/group-oauth.js` keeps those apart from
sign-in, in the same table under `group:<person DID>::<group DID>`, and gives
back at once a session someone other than the person who started it approved,
or whose host doesn't say who did.
`backend/api/groups/[action].js` (`/groups/*`) allows only the methods it lists,
and, as the group, writes only in the group's spaces, an invite in someone's
inbox, and the group's own `org.atgrp.declaration`. `utils/atgroups.js#abilitiesOf`
only guesses what to offer; a refusal is said in the host's words
(`groupErrorWords`). Several
people may run a group and its records are written whole, so every write as the
group reads its record again first (the group's own repo only) and applies only
what was changed from what was shown (`groupStore.js`, "over what someone else
changed"); a new one must too. Whoever doesn't run a group can report it from
its page's More.

Gated on both `ENABLE_SPACES` and `ENABLE_GROUPS`, with `GROUP_HOST_URL` naming
the host New group starts groups on (`https://groups.ethogram.app` in production
since 2026-12-31, the host of our own in `group-host/`; `https://canopy.site`
before it, where groups started earlier stay; unset, groups can be joined and
run but not started). `/oauth/session`'s
`capabilities` says `groups`, `groupHost`, `groupGrant` (false for a sign-in
from before groups were on: sign out and in again) and `groupNotify`. Sign-in
adds the published set `include:org.atgrp.authParticipate`, a grant to list your
groups and the host's own `org.atgrp.internal.*` methods; a host that can't read
the set is asked for its parts instead (`backend/lib/config.js`). Starting a
group, a waiting request, invites sent and deleting a group are group-host's own
methods, not the spec's, so another host may not have them.

**Names under our domain** (D-48; `docs/GROUPS.md`, `group-host/README.md`
"Names nobody may take"). A group on our host may not have an address or a name
that is offensive or passes for us, a company or a sign-in page.
`group-host/names.cjs` holds every rule (pure, CommonJS, no imports), and
`backend/lib/group-names.js` is the same bytes: change one, copy it over the
other. It is read by the gate in front of the host (`group-host/gate.cjs`, a
container of its own, for every app and the host's console, with five new groups
a day for one person) and by `/groups/rpc` and `/groups/act`, which refuse with
`InvalidHandle` or `NameNotAllowed`. A host's new call that names a group goes
into `names.cjs#CALLS` and the Caddyfile's list. `check-group-names` holds all of
it together; given names, it prints what each gets. The gate is on the droplet
since 2027-01-02 (`docs/SETUP.md`'s status). **An admin** (D-55) may start a group
in our app with what is refused only as `official` (`{ ours: true }`, D-83), never
with what is offensive or one of `names.cjs`' `IN_USE`, and only where the host
lets them too: its gate goes by its own `GROUP_HOST_ADMINS`, and a refusal there is
`NotOperator`. Renaming is held to the rules whoever asks. **New group says as you
type whether an address can be had** (D-83; web only, iOS spec 00's I-187; spec §5
"Fields", §10.97): `hooks/useAddressCheck.js` asks `GET /groups/address` and
`atgroups.js#addressView` words it, over `ui/Field`'s `status` (an arc, a check, a
cross). No answer is never a cross.

**Who may start one on our own host** (D-73; `docs/GROUPS.md`, "Who may start a
group"): one, after logs of theirs first reached our index on 7 different days (by
`first_seen_at`, never a record's own date, nor XP, which a script can make up in a
minute); supporters, Anisota's members and full access included, 5 at a time with no
wait. `backend/lib/group-room.js` alone decides (`GROUP_DAYS`, `FREE_GROUPS`,
`SUPPORTER_GROUPS`), over the private `trackerapp_group_starts` and
`trackerapp_group_room` (`sql/041`); a read that failed starts no group. It is asked
by the gate (`POST /groups/gate`, a shared `GROUP_GATE_SECRET`) for every app and the
host's console, before each of `names.cjs`' five `STARTS`, once the host itself has
said who is calling; by `/groups/rpc`; and by New group as it opens (`GET
/groups/room`, `loadRoom`, `utils/groupRoom.js`), which shows "4 of 7 days" in place
of the form (`NoGroupRoom.jsx`). No answer there is never a no. Whatever else can put
a group on the host goes into `STARTS`. The host's own invite codes stay off: they
can't count. iOS says the server's words (`NoGroupRoom`; iOS spec 00's I-176).

**Groups we host** (D-70; web only, iOS spec 00's I-173; spec §6, §10.82).
`/settings/groups`, its row on Admin (D-71), for a moderator (D-66) or an admin
(D-55) where the host is ours (`capabilities.hostsGroups`): the groups on our
host and how many people are in each. **It never says who**, nor who runs a
group, what is in it or when it was last used, and it changes nothing. The
host counts for itself: `group-host/census.sql`, every 15 minutes by a timer,
into one file that `gate.cjs` answers at `/gate/census` to whoever holds
`GROUP_HOST_CENSUS_KEY` (the droplet's `.env` and the backend's environment).
`backend/lib/group-census.js` passes on only what it names, keeps nothing, and
without a count gives the host's public list with every figure null, never 0;
`api/admin/groups.js` checks who asks at every call. Words and rules are
`utils/hostedGroups.js` (pure; `check-group-census`); a name and a picture are
read from the group itself as the person looking, and only where it lets
anyone. Anything more it says goes into the privacy policy's "Groups we host"
first. The host counts since 2027-01-02; nobody has opened the page signed in yet
(`group-host/README.md`, "Counting the groups"). Preview: `--hosted-groups`.

State is `state/groupStore.js` over `services/groupService.js`, all over the
network, never the outbox; a failed read keeps what was there and says so. A launch
reads only each group's own repo and your own confirmation; everyone's are read by
Groups and a group's page, so a member's `confirmed` is true, false or null, and null is
never said as not confirmed (`utils/atgroups.js#membersRead`). Groups takes a
launch's read that is out or just in rather than ask again
(`groupStore.js#rereadGroups`). UI:
`/friends/groups` lists your groups, invites and Find a group
(`AtGroupsSection.jsx`); a group's page at `?group=<handle or DID>`
(`AtGroupPage.jsx`, `hooks/useAtGroups.js`) has Join, Ask to join, Confirm and
Leave, its challenges, members and rules, and Run the group
(`GroupAdminSheets.jsx`); New group's form is `NewAtGroupForm.jsx`. A group's page of
either kind shows five members, whoever runs it first, and See all opens everyone with a
search (`GroupMembers.jsx` at `/friends/groups/members?group=`, `members.jsx`'s rows, menu
and sheets, `utils/groupMembers.js`; spec §10.77; web only, iOS spec 00's I-169); Waiting to
join shows three, and See all everyone, for whoever lets people in (`GroupRequests.jsx` at
`/friends/groups/requests?group=`, `requests.jsx`; both pages are `PeoplePage.jsx`). Opening a
group reads every member's host, so a page further in passes `useAtGroup(ref, { held: true
})`. An invite,
being let in and people waiting are rows in Notifications
(`atgroups.js#groupNotifications`), read by the app, since nothing in a space
reaches the AppView. An invite can also come as a push
(`backend/lib/space-notify.js`, `sql/029`; no real PDS has called it yet). Find a
group reads the declarations the consumer indexes (`sql/030`) and stays hidden
until there are some. `sql/031` teaches account deletion and the daily session
sweep about groups: after any re-run of `028`, run it again, then `032`, or the sweep takes
every group session. Moderation (reports to a group, a queue, labels) is left to
the host's tools; a group's `!takedown` labels are honoured on read. Checks:
`check-atgroups`, `check-group-names`, and `check-groups` and `check-group-room` in the
backend's `npm run check`. Preview:
`--groups` (a fake host; brings `--spaces`), `--group-session` (signed in as the
group), `--group-members <n>` (a long list of people), `--group-requests <n>` (people waiting
to join), `--group-room <days|full|supporter-full|stopped|fail>` (whether you may start one on the
app's host), `group:longrun`, `group:walkers`.

**Agent access.** Settings → Agent access (`screens/settings/AgentSheet.jsx`,
`utils/agentInstructions.js`) copies the instructions an AI agent needs, or
downloads them as a Claude Code `SKILL.md`, naming your handle, DID, host and the
trackers you log by hand (number, time, list and dataset; never archived,
connected or in a space), so the agent writes to your repo with this app not in
between. A form's private column (P8.3) is named so the agent leaves it out
(its values live in the personal space, which an agent can't write); the
instructions never name the personal space or a part. A workout (P8.5) is named
with its sport, and its `moving` column as whole seconds. The `mcp/` server is the
other route.

**The iOS app** (`ios/`, `docs/ios/`; read `docs/ios/README.md` first, and
`port/00-conventions.md`, which is binding, before changing any Swift). A
native port of the whole web app to iPhone and iPad (SwiftUI, iOS 27), over
the same BFF, lexicons and AppView, written from the specs in
`docs/ios/port/`. Every item of its build plan is done but what only the
owner can do: the https sign-in callback on a real host, universal links,
and App Store Connect with its sandbox and TestFlight. Five things are its
own: Apple Health, synced both ways with trackers behind an opt-in (figures
stay on the device unless a tracker's are copied into the account, and
sensitive types never leave it; a change that starts the app in the
background is done with on the phone alone, and the account is read for it
only when a tracker is copied there; `port/20`, `25`, `26`); App Intents
(Shortcuts, Siri, Spotlight, three Control Center controls, five widgets and
a Live Activity for the running clock; `21`: Today, Next check-in and
Challenge, and since 2026-12-31 one tracker's own, set up per widget, saying
what its page's head says with a button to log it, and Log, a handful of
trackers each one tap from logged, §10.4 and §10.5); Apple Intelligence through the
on-device Foundation Models framework, always as suggestions to confirm
(shaping a typed idea into a tracker, suggesting a check-in question, logging
in your own words from the log sheet, and Your week on You, whose every figure
is checked against the app's own; `22`, `00`'s C-316); check-in reminders as local notifications, so the times never leave
the device; and supporting the app through StoreKit (`24`).
`docs/design/companion-app.md`, the companion app planned at D-28, is a
separate design; whether this app takes its place is the owner's to say.

A util in TrackerKit is a port of the web's JS, held to it by fixtures the
exporters write from that JS (`ios/Tools/`), so an expected value is worked
out from the web's code, never from what Swift printed. Where the app means
to differ from the web is a ruling in `00` §7 (C-1 on); a question only the
owner can answer is in §8 (I-1 on), with what the app does until then.

What has been checked: it was built between 21 and 26 December 2026 on a
Mac with Xcode 27.2, and its last whole test run was on 30 December, over the
web's `349a8a6d` with D-38 carried in: the package, `TrackerTests` and
`TrackerUITests` on an iPhone and an iPad simulator (`docs/ios/README.md`,
"Status", has the counts). An unsigned release archive passes
`ios/Tools/check-release.mjs`; nothing has been signed or uploaded. What came on
1 January 2027 (C-311 to C-317: the terms step, the splash, suggestions, first
run's private space, the Apple Intelligence extras; C-320: Trackers grouped by
area, D-53; C-323: no heading over "Not in a check-in" alone; C-330 to C-333: opening on the
saved session, your own records read from your host, who is in a group read where
it is shown, and a start by Apple Health), and on 2 January (C-335: the plus in the
tab bar), was written on Linux: its
core is tested there, and its screens have never been built. It has
been seen only in simulators, never on a device; nobody has signed in to a
real account with it, nothing has been bought, and its spaces and groups have
met no real host.

**The index.** The consumer has run on a server of the owner's since 30 June 2026
(`tracker-jetstream`) and indexes `app.ethogram.*` since 2026-12-29: until then it
ran July's code and knew only the old names. That day its backfill read what
everyone already here had made since the rename (two accounts, eight trackers).
What reads the index: public challenge standings, cross-user notifications,
others' replies, the Following and All feeds and their counts, follower counts,
levels from the view and the leaderboard, Discover, referral counts. They have
hardly been seen with real rows yet. While the index can't be reached, each says
it is coming online (an empty answer from an AppView not yet seen answering
proves nothing, so counts hedge rather than print 0), and the app keeps working:
writes (log, follow, like, reply, block) and personal reads go to the PDS. What
SQL is applied where: `docs/SETUP.md`.

**UI history.** Multitrack (and before it GRAIN and the Observatory) drew these
features until the Concept D swap (P2.11). Its five-tab dock, transport, Mark page
and `src/components/` (the legacy `*Sheet.jsx` screens, `FeedView`,
`InsightsView`) are gone, code and docs; its salvaged logic lives on in `utils/`
and `hooks/`. The
theme is System, Light or Dark (`app/theme.js`, `preferences.theme`).

**Deferred.** The deploy steps nothing in the code can do (`plan.md`; the SQL
through `sql/043` is applied; 034 and 035 on 2026-12-31, 036 on 2027-01-01,
038 to 043 on 2027-01-02;
the lexicons are published
from `main` since 2027-01-01, `docs/SETUP.md` §7; `sql/037` is applied and the first
admin made, the same day; `sql/038` is applied and `MODERATOR_DIDS` set since
2027-01-02, `docs/SETUP.md` §9b; `ENABLE_EMAIL` is on in
production since 2026-12-31, and connecting Resend is `docs/SETUP.md`'s
§9a; 027 went in
on 2026-12-17,
minutes after the backend that needs it, and a backend from before 027 must
never run again: its webhook would drop Stripe's events unretried,
`docs/SUPPORTERS.md`): the `APPSTORE_*` settings for App Store supporters, a
scheduler for reminders (the VAPID keys and `CRON_SECRET` are set on the
production backend, and `ENABLE_SPACES` and `ENABLE_GROUPS` are on there since
2026-12-27: leave `ENABLE_SPACES` on, `docs/SPACES.md`, `docs/GROUPS.md`;
`docs/SETUP.md`'s status). Also: telling a person what a moderator did, and
an appeal (D-66); XP on space trackers, check-ins,
boards and a synced clock on a group's trackers, incremental `listRepoOps`, moving a
tracker between repos; the known gaps
in `plan.md` (area order, a rolling challenge window). Put
planning docs in `docs/`, not the repo root.
