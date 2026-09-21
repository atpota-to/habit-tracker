# Headless preview harness

Screenshot any screen of the app, with realistic data, without an AT Protocol
login. Built so that a later agent rewriting a screen can see what it looks like.

```
node scripts/preview/shoot.mjs / /feed /profile
```

Writes `scripts/preview/out/<name>-<size>.png` and exits non-zero if the page
threw.

## Files

| File | What it is |
|---|---|
| `fixture.mjs` | `buildFixture(did, now)` → `{ records, snapshot }`. A whole fake repo, dated **relative to `now`**, so screenshots always look like "this week". Deterministic: same `did` + same `now` ⇒ identical output. |
| `shoot.mjs` | Starts the dev server, fakes the BFF, seeds storage, drives Chromium, writes PNGs. |

Nothing under `src/`, `backend/` or `lexicons/` is touched — the harness works
entirely from outside the app.

## How it works

1. **Dev server.** Spawns `npm run dev` on a free port with
   `VITE_BACKEND_URL=http://127.0.0.1:<port>/__bff` — the fake BFF lives on the
   app's *own* origin, so there is no CORS and no preflight to satisfy.
   Set `PREVIEW_URL` to reuse a server you started yourself (it must have been
   started with that same `VITE_BACKEND_URL`).
2. **Fake BFF.** A Playwright route on `**/__bff/**`:
   - `/oauth/session` → `{authenticated: true, user: {did, handle, displayName}}`
   - `/oauth/proxy` → a tiny in-memory PDS reading the `X-XRPC-Method` header:
     `com.atproto.repo.listRecords` (paged), `getRecord`, `describeRepo`,
     `putRecord`, `createRecord`, `deleteRecord`, `uploadBlob`,
     `app.bsky.actor.getProfile`. **Writes are accepted, stored and echoed**, so
     anything you log during a preview session reads back consistently — the
     fixture even reuses the app's `deterministicEntryRkey`, so re-logging a day
     upserts the fixture's own entry.
   - anything else under `/__bff/` → an empty success.
   Every request to a host that is not this dev server (Supabase, Google Fonts,
   `public.api.bsky.app`, `plc.directory`, …) is answered with a harmless empty
   result of the right content type.
3. **Seeded storage.** Before any page script runs, `addInitScript` writes
   `tracker-had-session`, `tracker-backend-did`,
   `tracker-backend-session-<did>`, the `tracker-cache-v2-<did>` store snapshot,
   and the pre-paint theme/hand keys. The app therefore boots **authenticated
   and already painted**, then confirms itself against the fake PDS.
4. **Readiness.** Waits for the authenticated shell (`.mt-dock` / `.mt-desk-nav`
   — the logged-out landing page is `.mt-landing` and the pre-auth splash is an
   empty `.mt-app`), then for the boot skeleton to be gone, then for a fixture
   tracker name. It fails loudly if the landing page renders. Under
   `--logged-out` it waits for `.mt-landing` and its sample week instead.
5. **Failure detection.** Any `console.error`, `pageerror`, a
   `vite-error-overlay`, or an empty `#root` fails the run; the messages are
   printed and the exit code is 1.

## Flags

```
--size phone|desktop|both   default phone. phone = 390x844 @2x, touch, isMobile
                            desktop = 1280x800 @1x
--wait <ms>                 extra settle time before the shot
--full                      full-page screenshot instead of the viewport
--theme light|dark          default light
--out <dir>                 default scripts/preview/out (use your own dir when several people shoot at once)
--click <text>              after load, click the button/link with that accessible name (else the first
                            visible text match); repeatable, applied in order to every target.
                            `sel:<css>` clicks a selector; `nth:<n>:<text>` the n-th match (0-based)
--type <text>               type into the focused element (after a --click on an input)
--press <key>               press a key (Enter, Escape, ArrowRight, t)
--tag <suffix>              appended to the file name: <name>-<suffix>-<size>.png (keep shots of
                            different click paths apart)
--safe-area [top,bottom]    stand in for a notch phone: sets --safe-top/--safe-bottom (default 59,34,
                            an iPhone 15 Pro) and tints the two bands iOS would cover, so a top bar
                            or a foot that hides under the status bar or the home indicator shows
--spaces                    serve atproto Spaces (off by default — see below)
--logged-out                no session: the landing page (see below)
--keep                      leave the dev server running and print its URL
--verbose                   echo every console message, page error, failed request
-h, --help                  usage
```

## `--logged-out` (the landing page)

The page a stranger sees. The fake BFF answers `/oauth/session` with
`{authenticated: false}` and nothing is seeded (no session hint, no token, no
cache), so `Layout` renders the landing page: the sample week
(`src/utils/landingSample.js`, dated relative to now like the fixture), its
Log, the data rows and the sign-in. Only `/` makes sense as a target.

```
node scripts/preview/shoot.mjs / --logged-out --size both
node scripts/preview/shoot.mjs / --logged-out --click "Sign in" --tag signin
node scripts/preview/shoot.mjs / --logged-out --click "Create an account" --tag hosts
node scripts/preview/shoot.mjs / --logged-out --full --tag full
```

## `--spaces` (atproto Spaces)

Spaces are opt-in because no PDS the app meets today serves them, so the run
*without* the flag is the common case and stays byte-identical. With
`--spaces` the harness answers both gates from `docs/SPACES.md`:

- **The backend grant.** `/oauth/session` returns `capabilities: {spaces:true}`,
  which is the first thing `spaceService.probeSupport` reads.
- **The PDS.** `com.atproto.space.*` and `com.atproto.simplespace.*` are served
  from an in-memory permissioned repo (space → member did → collection):
  `listSpaces`, `listRecords`, `getRecord`, `putRecord`, `deleteRecord`,
  `createSpace`, `getSpace`, `updateSpace`, `deleteSpace`, `listMembers`,
  `putMember`, `removeMember`. Writes land and read back, as on the public side.
- **The credentialed read.** `POST /spaces/read` assembles every member repo in
  a space, which is how a group's descriptor record (its name) is resolved.
- **Profiles.** `app.bsky.actor.getProfiles` answers for the fixture account and
  the two group members, so the member list reads as people, not DIDs.

`fixture.mjs#buildSpaceFixture` supplies two spaces, both anchored on the
preview account:

| Space | Contents |
|---|---|
| `…/space/to.atpota.tracker.personal/self` | **Weight** (number · value, kg, plum) with four days of entries. |
| `…/space/to.atpota.tracker.group/<tid>` | A `folder` DESCRIPTOR named **Morning run crew** (that is how a group gets a name); a **Crew km** track in each member's own repo; and the league **Crew 400 km** with one participant record per member. Members: you + Rowan + Imani. |

The group's league is what makes `SpaceLeaderboard` shootable: it is the one
cross-user board that works without the consumer, because the field is
assembled from the three member repos through `POST /spaces/read` rather than
from an index. `--spaces --click 'Crew 400 km' /challenges` opens it. The
group's NAME comes from the folder descriptor, not the league — a group that
runs a league does not rename itself after it (`spaceService.loadSpaceLabel`).

Those two tracks fold into the ordinary load (`trackerStore.mergeSpaceData`), so
they also appear on the multitrack — and, correctly, *not* in a public folder's
member list or a dashboard widget's track picker.

```
node scripts/preview/shoot.mjs --spaces --size both /settings
node scripts/preview/shoot.mjs --spaces --click 'New group' /settings
node scripts/preview/shoot.mjs --spaces --click 'Members of Morning run crew' /settings
node scripts/preview/shoot.mjs --spaces --click Measure --click 'Next: tune it' \
  --click 'Save it to Private space' /trackers/new
```

## Targets

Any number of targets can follow the flags.

**Plain routes** render as pages:

```
/  /feed  /insights  /challenges  /profile  /settings  /leaderboard
/profile/<did>/<nsid>/<rkey>          (a record permalink: the solo)
```

**Every flow is a page with an address** (docs/multitrack.md §C.3, §H), so it
is shot by its path, no extra syntax:

```
/trackers/new   /quick-log   /quick-log/edit   /notifications   /record   /log/past
/settings/blocked   /settings/groups/new   /settings/spaces/members   /folder/new
/challenges/new   /achievements   /profile/edit   /insights/report   /insights/chart
/activity/<did>/<rkey>   /compose   /moderate   /report   /timer/reconcile
/sign-in   /create-account            (with --logged-out)
```

A page opened cold differs from an in-app open in two ways only: the bar's
back word falls back to the page's parent instead of popping history, and any
hint the opener would have handed it (a composer's rkey, a compose payload, a
feed row) is absent — those pages show their honest "nothing to show" state
cold, and the way to shoot them filled is a `--click` step from the screen
that opens them.

Since the fixture's rkeys are generated, there are name shortcuts that look the
URL up for you:

```
detail:Run                 the solo
detail:"Reading time"
settings:Run               …/edit  (add /goal, /fields or /categories for an editor page)
history:Run                …/history
log:"Garden log"           …/log  (composer / form / time-entry / scorecard,
                                   picked by collection, as RecordLog does)
folder:Body                the folder page
```

Example:

```
node scripts/preview/shoot.mjs --size both --wait 500 \
  / /feed detail:Run "detail:Kitchen reno" "log:Garden log" /trackers/new
```

Output file names are slugified from the target (`/` → `home-phone.png`,
`detail:Reading time` → `detail-reading-time-phone.png`).

## The fixture

Mirrors `docs/multitrack/artboards/{Week,Log,Solo-Time,Solo-Project,Solo-Dataset}.dc.html`,
whose "now" is Sat 19 Sep 14:32 — every figure is re-expressed as a whole-day
offset back from the `now` you pass, with the artboard week reading Mon(−5) …
Sat(0).

| Tracker | Substrate · input | Colour | Data |
|---|---|---|---|
| Reading time | time · clock, categories Fiction / Papers / With kid | `slate` | The Solo-Time session table for the last 7 days + ~7 weeks of depth. Goal: reach 30 min a day (`aggregation: mean`, seconds). |
| Run | number · value, km, scale 1 | `brick` | 8.0 km on Wed, 6.1 on Fri, 61.1 km over the trailing month. Goal: reach 20 km a week. |
| Water | number · counter, glasses | `mustard` | 7-8 most days, 3 today. Goal: reach 8 a day. |
| Garden log | list · note | `moss` | 3 notes this week ("Mulched the beds", "Staked tomatoes", …) + older. |
| Strength log | dataset · form — exercise / sets / reps / weight + a `volume` rollup | `plum` | 3 sessions this week (Mon / Wed / Fri) from Solo-Dataset, + 6 older. |
| Mood | number · rating 1-5 (awful…great) | none | Mon-Fri; nothing today, matching Log.dc.html's "Not yet today". |
| Kitchen reno | project | `kraft` | 9 milestones, 5 done, Solo-Project's dates as offsets. |

Plus folders **Body** (Reading / Run / Water / Mood) and **Home** (Garden /
Strength / Kitchen), a `preferences` singleton, a `profile` singleton, a
`progress` singleton, and a **running clock** on Reading time (category
Papers) started 42 minutes before `now` — the `to.atpota.tracker.timer`
singleton, which drives the running-clock chip and the live band on the home
screen.

The `color` values (`brick` / `slate` / `mustard` / `moss` / `plum` / `kraft`)
are written to each tracker record's `color` field — the six Multitrack tape
labels (docs/multitrack.md §A.2).

## Known limits

- **A cold page has no opener hint.** `/compose`, `/moderate`, `/report`,
  `/log/entry`, `/insights/chart` and `/settings/spaces/members` are handed
  their payload by the screen that opens them (`location.state.hint`); loaded
  by URL they show their empty state. Reach them with `--click` steps.
- **Page transitions are not in a screenshot.** The slide between pages is a
  view transition (docs/multitrack.md §A.5); a shot is the settled page.
- **The AppView is dark, on purpose.** `VITE_SUPABASE_URL` is left unset, so
  `src/services/supabase.js` exports `null` and every social read degrades to
  empty — the feed shows its real "not switched on yet" copy, leaderboards and
  cross-user notifications are blank. That is the app's genuine state until the
  jetstream consumer is deployed. Set `VITE_SUPABASE_URL` /
  `VITE_SUPABASE_ANON_KEY` in the environment if you want the client
  constructed; requests to `*.supabase.co` are stubbed to `[]` either way.
- **Run's weekly goal reads as an all-time sum.** `utils/goals.js#deriveReach`
  only applies `goal.scope`/`period` for `aggregation: 'mean'`, so a
  `reach`+`sum` goal totals every entry ever. The fixture works around it by
  giving Run exactly one month of history, so the label ("61.1 / 20 km")
  happens to be the month figure. This is an app behaviour, not a harness bug.
- **Strength log's latest row is a bodyweight chin-up**, exactly as
  Solo-Dataset.dc.html has it, so the `volume` rollup headline (`sets * reps *
  weight`) reads **0** for that row. That is the app computing a rollup over an
  absent field, not a broken rollup — the per-row series behind it is fine.
- **No images.** Entry image blobs are not in the fixture; `getBlob` would have
  to be stubbed with real bytes. Avatar/banner are omitted from the profile
  record for the same reason.
- **Dev server, not a production build.** Screens are rendered by `vite` in dev
  mode (no service worker, no minification). Layout is identical; a production
  build would only differ in the PWA shell.
- **Time zone / weekday.** Everything is relative to the machine's local `now`,
  so the artboards' Saturday layout only lines up when you run it on a Saturday.
  The *figures* always match; the weekday labels move.
- `scripts/preview/out/` and `scripts/preview/fonts/` are git-ignored.
- **Fonts.** Run `node scripts/preview/fetch-fonts.mjs` once (curl, through the proxy) to cache
  Archivo + Archivo Narrow; the harness then serves them from that cache so screenshots show
  the real type. Without the cache, fonts are stubbed and the system sans stands in.
