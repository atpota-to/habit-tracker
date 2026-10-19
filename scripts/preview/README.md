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
```

Writes `scripts/preview/out/<name>-<size>-<theme>.png` and exits 1 if anything
on the page went wrong (see "Failure checks").

## Files

| File | What it is |
|---|---|
| `shoot.mjs` | Starts the dev server, fakes the BFF and the PDS, seeds storage, pins the clock, drives Chromium, checks the DOM contract, writes PNGs. |
| `fixture.mjs` | `buildFixture(did, now, { theme, variant })` → `{ records, snapshot, storage, device }`: a whole fake repo dated **relative to `now`**, plus the device-local check-in settings to seed. `buildSpaceFixture(did, now)` is the permissioned side for `--spaces`. Deterministic: same `did`, `now` and `variant` give identical output. |

Nothing under `src/`, `backend/` or `lexicons/` is touched: the harness works
entirely from outside the app. It imports one app module, the framework-free
`src/app/theme.js`, for the theme key it seeds. The type is self-hosted
(`src/ui/fonts.css`, `@fontsource`), so shots show the real Gabarito and
Rethink Sans with no font cache to fetch.

## How it works

1. **Dev server.** Spawns vite itself (`node node_modules/vite/bin/vite.js`,
   in its own process group, which it kills on exit, Ctrl-C included, unless
   `--keep`; going through `npm run dev` left vite orphaned) on a free port
   with `VITE_BACKEND_URL=http://127.0.0.1:<port>/__bff`: the fake BFF lives on
   the app's *own* origin, so there is no CORS and no preflight to satisfy.
   Set `PREVIEW_URL` to reuse a server you started yourself (it must have
   been started with that same `VITE_BACKEND_URL`).
2. **Fake BFF.** A Playwright route on `**/__bff/**`:
   - `/oauth/session` → `{authenticated: true, user: {did, handle, displayName}}`
     (`{authenticated: false}` under `--logged-out`; held open under `--booting`)
   - `/oauth/proxy` → a tiny in-memory PDS reading the `X-XRPC-Method` header:
     `com.atproto.repo.listRecords` (paged), `getRecord`, `describeRepo`,
     `putRecord`, `createRecord`, `deleteRecord`, `uploadBlob`,
     `app.bsky.actor.getProfile`. **Writes are accepted, stored and echoed**,
     so anything you log during a session reads back consistently; the
     fixture reuses the app's `deterministicEntryRkey`, so re-logging a day
     upserts the fixture's own entry. A new collection needs no harness
     change: add its rows to `fixture.records`.
   - `/spaces/read`, `/oauth/upload-blob`, `/oauth/logout`, Stripe and
     moderation stubs; anything else under `/__bff/` → an empty success.
   Every request to another host (Supabase, `public.api.bsky.app`,
   `plc.directory`, …) gets a harmless empty answer of the right type
   (images a 1×1 GIF, other DIDs resolve to nothing).
3. **Seeded storage.** Before any page script runs, an init script writes
   `tracker-had-session`, `tracker-backend-did`,
   `tracker-backend-session-<did>`, the `tracker-cache-v2-<did>` store
   snapshot, `tracker-notif-seen-<did>`, the theme choice `ui-theme`, and
   `fixture.storage` (this device's check-in times,
   `tracker-checkin-device-<did>`, and Later, `tracker-checkin-later-<did>`,
   when it holds something). The app therefore boots **signed in and already
   painted**, then confirms itself against the fake PDS. Signed out, only
   the theme (and `--no-shortcuts`) land.
4. **The clock.** The fixture is built at a moment and the browser clock is
   pinned to it (`context.clock.setFixedTime`: `Date` stands still, timers
   still fire). The default moment is the artboards' own, **Sunday 18 October
   2026, 20:20** local, so the week, the check-in times and every figure read
   as `docs/design/artboards/` draw them, on any day you run it. `--now`
   moves both, `--clock` the browser only, `--tz` the zone.
5. **Readiness.** For each target: wait for `<html data-app>` to reach the
   phase the scenario expects (`ready`; `signed-out` with `--logged-out`;
   `onboarding` for the `first-run` variant; `booting` with `--booting`),
   then for `main#main[data-screen]` to be the route's screen rather than the
   lazy-load fallback (`data-screen="loading"`) or the boot screen, then for
   the fake BFF to go quiet (no request in flight for 350 ms), so the store's
   load against the fake PDS has landed. Then the steps, `--wait`, the checks
   and the shot.
6. **Contexts.** One browser context per scenario × size × theme (the seeds
   and the fake PDS are per context, so a click path that writes on one pass
   never leaks into the next), up to `--jobs` (4) at a time.

## Failure checks

A run exits 1, listing every problem with its size, theme and path, when:

- the page logs a `console.error` (React's StrictMode warnings print there,
  so the UI must be warning-free), throws a `pageerror`, shows the Vite error
  overlay, or leaves `#root` empty;
- a `--click`/`--type`/`--press` step fails;
- the **DOM contract** breaks: `html[data-app]` is not the phase expected;
  there is not exactly one `<main>`, it is not `main#main`, it has no
  `data-screen` or its `tabindex` is not `-1`; the route error screen
  (`data-screen="error"`) rendered; there is not exactly one `h1` on the
  page, inside `main`; `html[data-theme]` is not the theme asked for; the
  sign-in page shows while signed in;
- the page scrolls sideways (`scrollWidth` wider than the viewport);
- neither web font loaded (the page fell back to the system sans);
- with `--expect <key>` or under `--all`: the target did not land on
  `main[data-screen="<key>"]`, or a redirect ended at the wrong address.

A failed target is still shot, so the PNG shows what went wrong. A region left
`aria-busy="true"` at the shot is printed as a note, not a failure.

## Flags

```
--all                every route in the route table, checked against its screen key (below);
                     both sizes and both themes unless --size / --theme say otherwise
--size <s>           phone (390x844 @2x, touch, isMobile) | desktop (1280x800 @1x) |
                     wide or 1440 (1440x960 @1x, full page: the DD artboard renders) |
                     both (phone, desktop) | all; comma lists work. Default phone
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
--click <text>       after load, click the control with that accessible name: button, link,
                     tab, radio, checkbox, switch, option, menuitem(radio|checkbox); exact name
                     first, then substring, then any visible text. Repeatable, in order.
                     sel:<css> clicks a selector, nth:<n>:<text> the n-th match (0-based)
--type <text>        type into the focused element
--press <key>        press a key (Enter, Escape, Space, n, /)
--tag <suffix>       appended to the name: <name>-<tag>-<size>-<theme>.png
--wait <ms>          extra settle time before the shot
--full               full-page screenshot instead of the viewport
--safe-area [t,b]    stand in for a notch phone: sets --safe-top/--safe-bottom (default 59,34,
                     an iPhone 15 Pro; src/ui/tokens.css feeds both from env()) and tints the
                     two bands iOS would cover
--logged-out         nobody signed in (below)
--booting            the boot screen (below)
--spaces             serve atproto Spaces (below)
--no-shortcuts       turn this device's keyboard shortcuts off (tracker-keyboard-shortcuts = 0)
--jobs <n>           browser contexts in parallel (default 4, max 8)
--out <dir>          default scripts/preview/out (use your own when several people shoot at once)
--keep               leave the dev server running and print its URL
--verbose            echo every console message, page error and failed request
-h, --help           usage
```

## Targets

Any number of targets can follow the flags. A target is a **path**; the file
is named from it: `/` → `home`, `/trackers/board` → `trackers-board`,
`/check-in/evening` → `check-in-evening`, a tracker permalink →
`tracker-run`, `…/history` → `tracker-run-history`, `…/edit/goal` →
`tracker-run-edit-goal`, `/profile/<Mira's did>/people` →
`profile-mira-people`, `/activity/<did>/<rkey>` → `activity-run-2026-10-17`,
a record in a space → `space-tracker-resting-pulse`.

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
checkin:evening  done:morning  checkins:evening  checkins:new
challenge:"Autumn kilometres"     /challenge/<did>/<rkey>
person:Mira  person:Mira/people   /profile/<Mira's did>[/people]
folder:Body                  the folder permalink (redirects to /trackers?group=folder)
space:"Resting pulse"        the record in the personal space (with --spaces)
```

The legacy `sheet:` targets are gone: every flow is a path (`/trackers/new`,
`/check-in/evening`), and the app-wide overlays (the log sheet, the composer)
are opened with `--click` from the screen that owns them.

A non-default scenario renames the file, so shots never overwrite each
other: `--logged-out` gives `sign-in` (`/`), `sign-in-<name>` (any other
path) and `create-account`; `--booting` gives `booting`; a variant is appended
(`home-evening-2`), and so is `spaces`.

## `--all`

Every row of the route table (`src/app/routes.jsx`, spec §6), at phone and
desktop in light and dark (204 shots in about three minutes). Each target is
checked against the screen key it must land on, and each redirect against the
address it must end at:

| What | Paths | Screen |
|---|---|---|
| the places and sub-pages | `/`, `/check-ins`, `/check-ins/evening`, `/check-ins/new`, `/trackers`, `/trackers/board`, `/friends`, `/friends/groups`, `/challenge/…`, `/activity/…`, `/profile`, `/profile/edit`, `/profile/<mira>`, `/profile/<mira>/people`, `/settings`, `/settings/blocked`, `/notifications`, `/achievements`, `/leaderboard` | their own keys |
| the flows (FocusLayout) | `/check-in/evening`, `/check-in/morning/done`, `/trackers/new` | `checkin`, `checkin-done`, `create` |
| record permalinks | Run, `/log`, `/history`, `/edit`, `/edit/goal`; the challenge and entry permalinks; the folder permalink; an unknown suffix and an unknown nsid; Resting pulse and its `/edit` in the personal space (with the space fakes on) | `tracker`, `tracker-history`, `tracker-settings`, `challenge`, `activity`, `trackers` (at `/trackers?group=folder`), `not-found` |
| legacy addresses | `/feed`, `/challenges`, `/challenges/new`, `/insights`, `/folder/new`, `/log`, `/quick-log`, `/record`, `/sign-in` and `/create-account` while signed in | the redirect targets |
| not found | `/timer/reconcile`, `/compose` | `not-found` |
| the gate | `/` and `/trackers/board` signed out, `/create-account` signed out, `/` on the `first-run` variant, `/` with the session held | `sign-in`, `create-account`, `first-run`, `booting` |

`--all` takes `--size`, `--theme`, `--os`, `--now`, `--clock`, `--tz`,
`--out`, `--wait`, `--full`, `--jobs`, `--safe-area`, `--no-shortcuts` and
`--tag`; it refuses targets, steps and the scenario flags, which it sets per
row itself. When a screen lands, add its route here if it has a new address.

## `--logged-out` (the sign-in)

The page a stranger sees. The fake BFF answers `/oauth/session` with
`{authenticated: false}` and only the theme is seeded (no session hint, no
token, no cache), so the gate settles on `data-app="signed-out"`: any path
renders the sign-in (`data-screen="sign-in"`, inside `[data-shell="signin"]`)
and returns there after OAuth; `/create-account` renders Create an account.

```
node scripts/preview/shoot.mjs / /create-account --logged-out --size both --theme both
node scripts/preview/shoot.mjs / --logged-out --click "Create an account" --tag hosts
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
*without* the flag is the common case. With `--spaces` the harness answers
both gates from `docs/SPACES.md`:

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

The group's league is the one cross-user board that works without the
consumer, because its field is assembled from the three member repos through
`POST /spaces/read` rather than from an index. The two tracks fold into the
ordinary load (`trackerStore.mergeSpaceData`).

```
node scripts/preview/shoot.mjs --spaces --size both "space:Resting pulse" /settings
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

**This device** (`storage`, the keys `src/state/checkinDevice.js` reads, all
seeded by the harness): `tracker-checkin-device-<did>` is
`{ morning: { times: ['07:00'], remind: true }, evening: { times: ['20:30'], remind: true }, 'mood-sample': { window: { from: '10:00', to: '20:00' } } }`;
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
| `journal` | Garden log's Tuesday entry gets a title ("Bean rows") and two photos, the 9th one photo (blob refs with alt text; the harness serves no bytes, so the journal shows the words in their place), the newest Strength row one photo (so History's delete asks first), plus **Sky**, a pick-a-word list (Clear, Cloudy, Rain, Fog, Frost) with a week of picks. Shortcuts look names up in the default fixture, so reach Sky by its path | P6.7 |
| `dashboards` | two custom boards: **Weekly review** (Run weekly bars with the goal, Mood line, Water calendar, Reading time figure, Strength volume bars) and **Garden** (a Garden log calendar). Open one with `/trackers/board?board=<rkey>` (the rkeys follow `--now`; at the default moment `3mwm7gqbxpwk2` and `3mxfe3wvhpwk2`) | P6.8 |
| `connected` | records from other apps in the repo (Bluesky posts, some with a link card, likes and follows; teal.fm plays with `artistName` and `playedTime`; the Bluesky profile, which the picker hides; and `xyz.statusphere.status`, an app it can't name), plus **Posts**, a number tracker counting the posts since it was connected 12 days ago, with the entries the sync writes, and **Links shared**, a count with nothing logged yet (its settings can connect it). Shortcuts look names up in the default fixture, so reach them by path (at the default moment Posts is `/profile/did:plc:preview7harness7fixturez/to.atpota.tracker.number/3mx72wnal22k2`, Links shared `…/3mxqo73ht22k2`) | P6.9 |

```
node scripts/preview/shoot.mjs / --variant evening:2 --size both
node scripts/preview/shoot.mjs / --variant evening:done --now 2026-10-18T21:14 --clock 2026-10-19T07:30
node scripts/preview/shoot.mjs / --variant first-run --theme both
```

The `color` values (`brick` / `slate` / `mustard` / `moss` / `plum` / `kraft`)
are the label ids every tracker's `color` field stores, resolved through
`utils/labels.js#labelOf`; Weight has none, so it reads grey.

## Known limits

- **The AppView is dark, on purpose.** `VITE_SUPABASE_URL` is left unset, so
  `src/services/supabase.js` exports `null` and every social read degrades to
  empty: friends' activity, standings, cross-user notifications and follower
  counts are blank. That is the app's genuine state until the jetstream
  consumer is deployed. A `--social` flag (a fake PostgREST plus friends'
  profiles and records, data-map §10.3) is not built yet. Set
  `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY` if you want the client
  constructed; requests to `*.supabase.co` are stubbed to `[]` either way.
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
- **Dev server, not a production build.** Screens are rendered by `vite` in
  dev mode (no service worker, no minification). Layout is identical.
- `scripts/preview/out/` is git-ignored.
