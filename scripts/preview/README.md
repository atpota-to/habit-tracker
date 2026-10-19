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
| `fixture.mjs` | `buildFixture(did, now, { theme, variant })` → `{ records, snapshot, storage, device }`. A whole fake repo, dated **relative to `now`**, so screenshots always look like "this week", plus the device-local check-in settings to seed. Deterministic: same `did` + same `now` + same `variant` ⇒ identical output. |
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
| `…/space/to.atpota.tracker.personal/self` | **Resting pulse** (number · value, bpm, plum) with four days of entries. Not "Weight": the public account has one. |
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
detail:"Garden log"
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
`detail:Garden log` → `detail-garden-log-phone.png`).

## The fixture

Alex Rivera's week from the Concept D artboards (`docs/design/artboards/`, and
the table in `docs/design/data-map.md` §10.4). Their "now" is **Sunday 18
October, 20:20**, ten minutes before the evening check-in asks; every figure is
a whole-day offset back from the `now` you pass, with the artboard week reading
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
the rest invented). None sets its own `engagement`, so they inherit the
account default.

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

**This device** (`storage`, the keys `src/state/checkinDevice.js` reads):
`tracker-checkin-device-<did>` is
`{ morning: { times: ['07:00'], remind: true }, evening: { times: ['20:30'], remind: true }, 'mood-sample': { window: { from: '10:00', to: '20:00' } } }`;
`tracker-checkin-later-<did>` is only written when Later holds something. The
clock times never go on a PDS record (decision D-1), which is why they are
seeded here and not in `records`.

**The rest.** Folders **Body** (Run, Strength, Stretch, Water, Meditate,
Weight, Mood) and **Home** (Garden log, Kitchen reno, Reading). Two October
challenges Alex created and joined: **Autumn kilometres** (most km, with Run;
ends in 13 days) and **Read every day** (with Reading). Follow records for
Mira Okafor, Jonas Berg and Sam Lee, and two blocks (D16 "Blocked accounts
2"); `FRIENDS` exports everyone the artboards name, with fake DIDs. The
`preferences` singleton has `defaultVisibility: 'unlisted'`,
`defaultEngagement: 'following'` and `showStreak: false` (D16), plus
`autoShareEnabled: false` and `haptics: false`; `progress.claimedLevel` is 99
so no level-up toast lands on a shot; `profile` names Alex. No running clock.
The whole account derives **4160 XP**: Level 9, Committed, 340 XP to 10 (D16).
Adding or removing a record moves that, so check
`deriveLeveling(snapshot).xp` after a change (`READING_DAYS_BEFORE` is the
knob).

### Variants

`buildFixture(did, now, { variant })` also builds the other states the
artboards draw (comma-separate to combine). `shoot.mjs` has no flag for them
yet, so the harness always shoots `artboard`.

| Variant | What changes | For |
|---|---|---|
| `artboard` | the default, as above | D1, DD1, D4, D5, DD3, D6, D16 |
| `evening:<k>` | tonight's evening started 20:31 with the first k (0 to 6) answered, not finished: Water to 8, Stretch done, Mood Good, Run 5.9 km, Strength as Thursday, a garden note | DD2 (k = 2), D2b (3), D2c (4) |
| `evening:done` | five answered, finished 21:14, Garden log in Later (`storage` gains the Later key): streak 24, Run 20.0 of 20, October 53.5 km | D3; with the browser clock at Monday 07:30, D1b |
| `no-checkins` | no check-ins record, no occurrences, no device keys | Home without check-ins (P3.2) |
| `random-due` | the Mood check-in is not paused | P3.2 |
| `count` | plus "Weigh in", twice a week, done once this week | P3.2 |
| `first-run` | only `preferences` (no `onboardedAt`) and `progress` | D0a, D0b |
| `legacy-extra` | plus the Cribbage scorecard and a running clock on Reading (Fiction, 42 minutes) | P6.4, P6.6 |

The `color` values (`brick` / `slate` / `mustard` / `moss` / `plum` / `kraft`)
are the label ids every tracker's `color` field stores, resolved through
`utils/labels.js#labelOf`; Weight has none, so it reads grey.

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
- **No images.** Entry image blobs are not in the fixture; `getBlob` would have
  to be stubbed with real bytes. Avatar/banner are omitted from the profile
  record for the same reason.
- **Dev server, not a production build.** Screens are rendered by `vite` in dev
  mode (no service worker, no minification). Layout is identical; a production
  build would only differ in the PWA shell.
- **Time zone / weekday.** Everything is relative to the machine's local `now`,
  so the artboards' week only lines up when you run it on a Sunday evening
  (before 20:30, when the evening check-in asks). The per-day figures always
  match; the weekday labels move, and so do the week and month totals (Run's
  "14.1 of 20" needs Thursday and Saturday in the current week). Times of day
  are the artboards' own, so on an earlier clock some of today's records sit
  in the future.
- **The device check-in keys need seeding.** `buildFixture` returns them as
  `storage`, but `shoot.mjs` does not write them to localStorage yet, so a shot
  sees check-ins with no clock times on this device.
- `scripts/preview/out/` and `scripts/preview/fonts/` are git-ignored.
- **Fonts.** Run `node scripts/preview/fetch-fonts.mjs` once (curl, through the proxy) to cache
  Archivo + Archivo Narrow; the harness then serves them from that cache so screenshots show
  the real type. Without the cache, fonts are stubbed and the system sans stands in.
