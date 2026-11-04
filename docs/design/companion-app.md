# The companion app (planned, not built)

D-28 decision 4: a native companion app (HealthKit on iOS, Health Connect on
Android) is planned for later and is **not built**. Workouts come in today
through GPX and FIT import in the browser (P8.6, being built: a workout's
page, Import). This file is the app's design, so that when it is built it
writes exactly what the import writes and never a second copy of a workout.
Nothing in the repo implements it; `docs/design/plan.md` lists the app itself
under "Not scheduled".

What it is for: a watch or phone already records every run and ride into the
platform's health store. The companion app reads finished workouts from there
and writes them to the user's chosen workout tracker in their own repo, in the
background, so nothing has to be exported by hand. It is a writer only. The
web app stays the place a workout is read, edited, shared and set up.

## Signing in

**Recommended: through the BFF** (`backend/`), as the web app does.

The backend is already a confidential atproto OAuth client
(`backend/lib/config.js`: `token_endpoint_auth_method: private_key_jwt` with
its own signing keys, `dpop_bound_access_tokens: true`). The access and
refresh tokens, and the DPoP keys they are bound to, stay on the server
(`backend/lib/oauth-storage.js`); the browser holds only the BFF's own
session token. The companion app would do the same: sign in through
`/oauth/login`, return to the app, and keep only that session token, in the
iOS Keychain or the Android Keystore. Its calls are the web app's:
`/oauth/proxy` with `X-XRPC-Method` (`com.atproto.repo.putRecord`,
`listRecords`, `getRecord`, `deleteRecord`, and the `com.atproto.space.*`
methods for the personal space), and `/spaces/read` if it ever needs another
member's space records (it doesn't for workouts).

Why the BFF:

- **No tokens on the device.** A lost or rooted phone leaks a session token
  the user can end by signing out; it never holds a refresh token or a DPoP
  key the PDS would honour directly.
- **The same grants.** The backend asks for the scope the web app has
  (`atproto transition:generic`, plus the two `space:` grants when
  `ENABLE_SPACES` is on), so a private route or a private column's part goes
  to the personal space the same way, behind the same gate. A native client
  would have to repeat that scope, and that gate, in its own metadata.
- **Longer sessions suit background sync.** The atproto OAuth profile lets
  an authorization server give a public client a much shorter session, and
  shorter-lived refresh tokens, than a confidential one. A public client's
  session running out while the phone syncs in the background means a
  workout that waits until the user opens the app and signs in again. Check
  the spec's current numbers before relying on any.
- **One client to keep right.** The proxy already restores the session,
  refreshes it under a lock across instances and routes space methods raw
  (`backend/api/oauth/proxy.js`). A second client would duplicate all of it.

The alternative, **a native public client with DPoP** (its own
`client_metadata`, `application_type: native`, a custom-scheme or claimed
https redirect, tokens and the DPoP key in the Keychain or Keystore): it
works without our server, which is its one real advantage, and the user's
PDS is reached directly. Against it: the shorter public-client sessions
above, the scope and the spaces gate kept twice, and other members' space
reads still needing the backend (a space credential is DPoP-bound to the
client that asked for it, `docs/SPACES.md`).

What the BFF route costs:

- **The return address.** `backend/api/oauth/login.js` accepts a
  `redirect_uri` only on an allowed frontend origin
  (`config.isAllowedFrontend`, today the one `FRONTEND_URL`). The app's return
  is a universal link (iOS) or an app link (Android) on that origin, for
  example `https://<app origin>/companion/return`, which the OS hands to the
  app; the backend needs no new origin, and the page at that address, opened
  in a browser without the app, says to open the app. The one-time sign-in
  nonce (`?signin=`) works as the web app's does.
- **Dependence on the backend.** While the backend is down the app can't
  write. It keeps what it found and tries again later; nothing is lost,
  since the health store still holds every workout.

## Which records it writes

Only workout entries, on the tracker the user picked for each sport (a
`to.atpota.tracker.dataset` with `entryMode: 'workout'`, `utils/workout.js#isWorkout`;
never an archived one). Its settings list the user's workout trackers by
sport and map each platform workout type to one (as `routeParse.js#sportFromFit`
maps FIT's codes: running to run, cycling to ride, swimming to swim, walking
to walk, hiking to hike, rowing to row; anything else is left for the user to
place or skip).

Each workout is one entry, exactly as `trackerStore#importWorkouts` writes an
imported one, key for key:

```
{ $type: 'to.atpota.tracker.entry', tracker, trackerKind: 'dataset', date,
  startedAt, endedAt?, fields, route?, visibility, auto: true, backfill?,
  createdAt }
```

- **`fields`** in base units by `workout.js#importFields`' rules: only the
  columns the tracker has on, each in its fixed unit (`distance` and
  `elevation` metres at scale 3, `moving` whole seconds, `hr` and `hrMax`
  bpm, `cadence` the sport's spm or a ride's rpm, `calories` kcal), a figure
  the platform doesn't give left out, and never a `value`.
- **`startedAt`, `endedAt`** from the workout; `date` is the start's local
  day and `createdAt` the start (`route.js#importTimes`), so writing the same
  workout again writes the same record.
- **`auto: true`**, as every import and every connected entry, so manual logs
  stay apart. **`backfill: true`** when the workout started more than 48
  hours before it is written (`IMPORT_BACKFILL_MS`), so a first sync of a
  long history never floods anyone's feed. A workout already in the repo
  keeps its own `backfill`, and its hand-added `note`, `title` and `images`.
- **`visibility`** the tracker's, as every entry copies it.
- **Private columns** (P8.3) are split as every form row is
  (`fieldPrivacy.js#splitRow`): their values go in the row's part, a
  `to.atpota.tracker.entryPart` with the same rkey in the personal space, never
  in the entry. Where the personal space can't be written, a private value is
  not written at all.
- **The route**, only as the tracker's routes say (`routes.visibility`, P8.6),
  through the same `route.js#storedRoute` the import uses, from the platform's
  route locations (HealthKit's `HKWorkoutRoute`, Health Connect's exercise
  route):
  - routes off (no `routes`): no route, anywhere;
  - **Public**: `{ polyline, trimmed: 500 }` in the entry, the first and last
    500 m cut off before it is written (along the path and as the crow flies);
    a track too short to keep anything gets none. The app follows
    `route.js#storedRoute`'s rule exactly, never a trim of its own: it drops
    the bad fixes at either end first (`despike`: a stale position, a fix
    before the GPS locked), reads the points in time order (`inTimeOrder`),
    takes a point at 0,0 as no position, and cuts until the line is 500 m
    as the crow flies from every point recorded in the first and last 10
    points and 30 s (the end marks), so no one fix stands for the door;
  - **A private space**: `{ polyline }`, whole, only in the row's part
    (`fields: []` when the part holds nothing else); where the personal space
    can't be written, no route at all, never a public one;
  - a tracker in a space: no route (routes aren't offered there).

## How it keys them

`route.js#importRkey(sourceId, startedAt)`: a TID from the start's
microseconds and a 10-bit clock id from the source id's hash. The source id
is the platform's own workout id, prefixed by the platform (HealthKit's
`HKWorkout.uuid`, Health Connect's record `metadata.id`), so the same workout
always gets the same rkey: syncing it twice upserts it (`putRecord`), never a
second entry. Entry rkeys are repo-wide, so an rkey another tracker already
holds is that tracker's workout: skipped, never moved.

## Not duplicating a GPX or FIT import

A FIT or GPX file of the same run has another source id, so another rkey.
Before writing, the app reads the tracker's entries and looks for one that
starts within 60 seconds of the workout and whose distance is within 2 % of
it (`route.js#sameWorkout`; the start alone when either has no distance),
or a row logged by hand (no `startedAt`) on the same local day whose
distance is within 2 % (`route.js#sameDistance`; a hand-logged row with no
distance never matches). If there is one, the workout is already there: it
writes nothing and remembers the pair, so it doesn't ask again. The web
import does the same the other way round: a file's workout that matches a
row the app wrote, or one logged by hand, reads "Already here." and starts
unchecked (`utils/workoutImport.js#importCandidates`), and a second source
of one workout chosen in the same batch (a GPX and its re-export, a GPX and
a FIT of one run) reads "Also in <file>." under the one above it, naming
that file, and starts unchecked, so what starts checked writes it once.

## Background sync and battery

- **iOS**: an `HKObserverQuery` on workouts with background delivery turned
  on wakes the app when one is saved; an anchored query reads only what is
  new since the last anchor, and the route's locations are read only for the
  workouts the app writes, and only when that tracker's routes are on.
- **Android**: Health Connect's changes token (`getChangesToken`, then
  `getChanges`) gives what changed since the last sync, read from periodic
  `WorkManager` work with the background read permission; the route needs
  its own permission and is asked for only when a tracker's routes are on.
- **Batching**: one pass writes every new workout, one record after
  another, then stops; a burst of edits on the platform side coalesces into
  one pass. A failed write (offline, the backend down) keeps its place for
  the next pass; a permanent refusal (4xx) is dropped and said in the app.
- **Preferences**: sync on Wi-Fi only, and only while charging, both off by
  default; a first sync of a long history asks first and runs while
  charging.
- **Nothing else wakes it.** No polling the PDS, no location of its own, no
  sensors: the platform recorded the workout.

## What it never does

- Store the full track: every point and its times stay in the health store.
  Only the stored route (simplified, trimmed when public) leaves the device,
  and nothing of the track is cached, logged or put in a queue.
- Write a route when the tracker's routes are off, or a private route
  anywhere but the row's part in the personal space.
- Write a private column's value into a public entry.
- Post to Bluesky, or write a like, a reply, a follow or anything but the
  workout's entry and its part.
- Write to a tracker that isn't a workout, or create, edit or delete a
  tracker.
