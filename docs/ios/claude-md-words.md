# What CLAUDE.md should say once this is merged

For the owner. CLAUDE.md is yours to change; each part says what is in it already. The words
for the app itself and for Delete account are in [README.md](README.md), "Words
for CLAUDE.md"; here are the rest.

**2026-12-28.** At the owner's word, CLAUDE.md now describes the app as built:
its `ios/` and `docs/ios/` bullets (item 1 of the first list below, and item 1
of "Apple Health's past"), Supporters (item 29) and a paragraph in Status,
"The iOS app". Nothing else here was applied or checked again that day, and
some of it may have reached CLAUDE.md through `main` since it was written:
read each item against the file before using it.

- [The bugs mended in both apps](#the-bugs-mended-in-both-apps)
- [Apple Health's past](#apple-healths-past)
- [New trackers start Public](#new-trackers-start-public)
- [Private spaces and Atmosphere Groups on iOS](#private-spaces-and-atmosphere-groups-on-ios)

## The bugs mended in both apps

For the owner, or whoever edits CLAUDE.md with the owner's word. "Now" is quoted from CLAUDE.md at `a39f2b7d`, before #190 and #191 changed it on 27 December 2026: items 10, 12 and 13 have to be quoted again, and 28 is done, as it says. The rest isn't in it yet. The build branch, which has the same mends as `claude/web-faults`, is on `main` since #183 (27 December 2026): where an item says "the build branch", read `main`. The words for Delete account are in `README.md`, "Words for CLAUDE.md".

By place, in the file's own order as far as the numbers allow: each item says where. Checked against CLAUDE.md and the code on 26 December.

### Sentences that no longer hold, and what is new

**1. "Repository layout", the `docs/ios/` and `ios/` bullets.** Both are older than the app on the build branch ("the native app's code, begun … no app target or Xcode project yet"). The words to put in their place are in `docs/ios/README.md`, "Words for CLAUDE.md", with `web-faults.md` named there.

**2. "Commands", check scripts.**
Now: `  the harness's fakes `check-preview-social`.`
In its place:
```md
  the store and its outbox end to end `check-sync` (a fake host, a fake
  IndexedDB that can refuse, two devices and a clock the cases move:
  connections and imports, the outbox in memory, a late start or stop of the
  clock, posts that wait for a connection); a host's answers `check-services`
  (what a failed, paged, cut-short or missing answer may say, pictures, what
  signing out forgets and asks first, what a trip off the app asks, a second
  press on Sign out and Forget, spaces per account and never off by a
  bare status, a group's challenge, the backend's proxy and a group's read;
  its hooks run on `mini-react.mjs`); the harness's fakes `check-preview-social`.
```
Its first words, "each asserting pure models", become "most asserting pure models": these two don't, and `check-spaces`, `check-tracker-models` and `check-shell` run the store or the client as well.

**3. "Commands", `check-tracker-form`, `check-shell`, `check-social-models` and `check-units`.** Not wrong, but short of what they hold now. After the script's name:
- `check-tracker-form` (also what a Save writes over a record that changed while the form was open)
- `check-shell` (…, the boot screen's shape for each address)
- `check-social-models` (also the limits a stranger's record is held to, `utils/foreign.js`)
- `check-units` (also what tiles, rows, a tracker's page, History and Home print in English, German and Arabic, a process each: figures in the reader's signs, clocks in 0 to 9, and a post, a shared chart and a CSV the same from everywhere)

**4. "Status", List, pictures.**
Now: `(`#image`: blob ≤1MB + alt; `utils/images.js`
downscales to ≤2048px JPEG and uploads through the BFF, so photo entries need a
connection while text-only ones ride the outbox)`
In its place:
```md
(`#image`: blob ≤1MB + alt; `utils/images.js`
draws every picture again, a small one too, so nothing the camera wrote goes
up with it: at most 2048px, a JPEG, or a PNG or WebP where it is exact or
see-through; it uploads through the BFF, so photo entries need a
connection while text-only ones ride the outbox)
```

**5. "Frontend state & offline", first bullet.**
Now: `Only permanent (4xx) writes are
  dropped (then we reload to reconcile); transient/offline failures stay queued.`
In its place:
```md
Only a write the host itself refused is
  dropped (then we reload to reconcile). Offline and transient failures stay
  queued, and so does an answer that isn't the host's: a 404 that doesn't name
  a reason, or any other 4xx with no XRPC error name that isn't about the
  request itself (a page in front of the host or the backend; the backend
  names one `HOST_UNCLEAR`, `lib/unclear-answer.js`). Such an op waits with the
  parts that follow it while the rest goes on, those that wait are asked in
  turn, and three such answers in a row end the pass
  (`trackerStore.js#isUnclear`, `utils/unclearAnswer.js`). A browser that
  won't store the outbox (no room, IndexedDB shut) goes on queueing in memory
  (`isStored` false), so a change is still sent while the page is open, and
  signing out, switching accounts and an error page's Reload say how many such
  changes go with the page (`useAuth().changesLeft`, `unkeptChanges`). A trip
  to another site (signing in again, write access, Stripe) sends them first,
  or asks (`useAuth().mayLeave`, `screens/accounts/LeaveSheet.jsx`), and
  closing the tab gets the browser's own question while one is held.
```

**6. "Auto-tracking (connections)", Forward mode.**
Now: `**Forward** mode (`since = connectedAt`, deletes allowed in the recent window)
runs after every `load()` (`syncAllConnections`); **history** mode (the whole
collection, additive only, since a paging cap must not prune old days) is opt-in
and stamps `backfilledAt`,`
In its place:
```md
**Forward** mode (`since = connectedAt`) runs after every `load()`
(`syncAllConnections`, never for an archived tracker); **history** mode (the
whole collection) is opt-in and stamps `backfilledAt`,
```
and after that sentence:
```md
Either takes a counted day away only when it read the whole collection. One
that stopped at the paging cap leaves the day it stopped in
(`connection.js#reachedDay`) and every day counted before it as they are (an
import still adds those it has none of), and takes a later day away only when
the owner has just changed what is counted.
```

**7. "Sharing to Bluesky and OG cards".**
Now: `event triggers latch once per milestone
(`shareStore.hasFiredMilestone`; `metrics.goalReached`, `allTimeMaxScaled`,
`streakMilestone`), the cadence counter is per device (`state/shareStore.js`), and
completed project steps share through `maybeAutoShareMilestone`.`
In its place:
```md
event triggers latch once per milestone
(`shareStore.hasFiredMilestone`; `metrics.goalReached`, `allTimeMaxScaled`,
`streakMilestone`), once its post is up or refused (a tracker's first, as
soon as it is offered in the composer); the cadence counter is per
device (`state/shareStore.js`), and completed project steps share through
`maybeAutoShareMilestone`. A post that couldn't go waits in the same store
under one rkey (`holdShare`) and goes at the next chance that day
(`sendWaitingShares`, after a log or a project's step and every resync); the
next day a log's post is let go, and a milestone stays due for the next log
that finds it met.
```

**8. "Status", Books and films** (not Privacy's paragraph of that name).
Now: `The records are read each time a page or a sheet opens
(`state/libraryStore.js`:`
In its place:
```md
The records are read when a page or a sheet first asks for them, after
every save, and on reconnect while they haven't been
(`state/libraryStore.js`:
```

**9. "Commands", the harness's `--accounts`.**
Now: `(more accounts on this device: Mira signed in, Jonas signed out; the
  Accounts sheet, Welcome back signed out, a switch)`
In its place:
```md
(more accounts on this device: Mira signed in with a repo of her own, empty
  without `--social`, Jonas signed out; the Accounts sheet, Welcome back
  signed out, a switch)
```

**10. "Status", atproto Spaces (private data).**
Now: `and PDS support is probed and cached.`
In its place: `and PDS support is probed and cached for each account (a no only by a method-unknown name or words, never by a status: `spaceService.js#doesntKnowSpaces`).`

Now: `(`screens/groups/NewGroup.jsx`, made over the network, not queued)`
In its place:
```md
(`screens/groups/NewGroup.jsx`, made over the network, not queued; one that
stops part way is gone on with, never made twice, `utils/groupMaking.js`)
```

**11. "Status", First run and signing in, the switch.**
Now: `switch (`useAuth().switchAccount`, asking
first when changes couldn't sync, `unsyncedChanges`)`
In its place:
```md
switch (`useAuth().switchAccount`, asking
first when changes couldn't sync or this device can't keep them, `changesLeft`)
```

**12. "Repository layout", `backend/`.**
Now: `(supporters through Stripe and the App Store); `lib/`;
  `scripts/` (the OAuth and VAPID key generators, `check-push.mjs`,
  `check-native-auth.mjs`, `check-appstore.mjs`).`
In its place:
```md
(supporters through Stripe and the App Store); `lib/`
  (`hosts.js` is the one way to a host that an account's DID document names:
  https, a public address looked at as it connects, no redirect, 10 s to
  connect and 10 MB at most, the caller's own time for the whole;
  `PRIVATE_HOST_ORIGINS`, unset by default, lets a PDS on your own machine
  past: never set it on a deployed backend);
  `scripts/` (the OAuth and VAPID key generators, `check-hosts.mjs`,
  `check-push.mjs`, `check-native-auth.mjs`, `check-appstore.mjs`).
```
(CLAUDE.md now names the scripts as `check-*.mjs`, with `account-tables.mjs` after them.)

**13. "Commands", the backend's checks.**
Now: `(the reminder schedule, the native app's sign-in redirect and App Store
  supporters: `check-push`, `check-native-auth`, `check-appstore`).`
In its place:
```md
(which hosts the server asks, the reminder schedule, the native app's sign-in
  redirect and App Store supporters: `check-hosts`, `check-push`,
  `check-native-auth`, which needs `npm install` there, `check-appstore`).
```

**14. "Repository layout", `mcp/`.** After "`src/units.js` a copy of `src/utils/units.js`;":
```md
`log` given no note reads the day first and keeps the one it has, writing
  over the version it read or not at all (`swapRecord`, three tries), and logs
  nothing when the day can't be read; `list_trackers`, and any tool given a
  tracker's name, fail rather than leave out a kind that didn't load (an
  AT-URI has its own kind read alone);
```

**15. "Conventions", Numbers.**
Now: `- **Numbers** are scaled integers (`utils/scale.js`); ATProto has no float type.`
In its place:
```md
- **Numbers** are scaled integers (`utils/scale.js`); ATProto has no float type.
  A typed one goes through `scale.js#typedNumber(raw, { locale: viewerLocale(),
  places })`, never `Number()` or a comma swapped by hand (`check-units` finds
  the second): it reads "1,500", "7,5" and the viewer's own digits as they
  write them. In a form's row, a workout or a match one that can't be read
  holds the save and is named, never left out; a field with nudges (`Stepper`,
  `CountInput`, `AmountInput`) goes back to the figure it had.
```

**16. "Status", Shell**, after "and the Bluesky composer (held while a check-in's cards are up).". A rule new in the web app:
```md
An answer in a sheet that can't be undone (Delete, Discard, Sign out) is a
button with `data-final=""`: `ui/Sheet.jsx` counts a pointer's press on it
once the sheet has been up 0.6 s, so the double click that opened it never
answers it; a key's press and Cancel answer at once, and what has an Undo
isn't marked. Words that ask for a second press take the same rule from
`utils/readFirst.js#pressOnNotice`, and in Accounts' Edit, Sign out and
Forget share the moment a row last went (`screens/accounts/rowMoved.js`).
```
On the build branch, Delete account's "Delete it all" is such a button too, beside its own guard (`useBeginDeletion`).

**17. "Commands", the harness's `--click`.** After "through its label": `` `--click "twice:<text>"` is a double click``. And after "(keyboard, focus and targets in the gallery" of `check-controls`: `, a final answer that waits to be read`.

**18. "Status", Shell**, after item 16's words:
```md
On a phone toasts sit above the tab bar, and at the top while a sheet is
open, during a check-in and on the landing; on desktop at the bottom right,
and at the top right during a check-in (`ui/Toast.module.css`).
```

**19. "Status", Shell**, after the sentence on the legacy paths ("`/log`, `/quick-log`, `/record`)."):
```md
A write that goes over the network and then opens a page (New group, deleting
a group) moves on only from the page it was pressed on:
`const here = pageHere()` at the press, `here()` after the wait
(`app/nav.js`). A page whose record was deleted goes back as its Back link
would, `useGoBack(fallback)`; a tracker's or an area's, which may have pages of
its own, goes back past all of them, `useLeaveRecord(uri, fallback)`.
```

**20. "Repository layout", `jetstream-consumer/`** (the commits "Index: …"). After what item 3 of README's words for Delete account puts there:
```md
A handle is stored only once it leads back to its account
  (`src/resolver.js`, `src/hosts.js#askHandle`), else `unknown`; one an event
  names and the directory hasn't got yet is asked for again.
```

**21. "Conventions", Numbers**, after item 15's words:
```md
  One is printed in the signs of the viewer's locale, never by `toFixed`
  (`utils/format.js`: `formatNum`; `formatPlaces` at set places, grouped;
  `formatFixed`, not grouped). A field opened to type in holds a plain figure
  (a point, no grouping; `CountInput` keeps the viewer's decimal sign). A
  clock (a time of day, a duration, a moving time, a pace) is in 0 to 9.
```
On the build branch one time of day isn't yet: when a wait of Delete account's ends (`utils/accountDeletion.js#whenWords`) is in the viewer's digits.

**22. "Status", Units.**
Now: `text
composed once (posts, OG cards, invites) is in the composer's units.`
In its place:
```md
text composed once (posts, OG cards, invites) is in the composer's units, and
a post's figures (a log's, a check-in's, a shared chart's) are in American
English wherever it is written (`format.js#forOthers`).
```

**23. "Commands", the harness.** After `--units metric|imperial`: `` `--locale <tag>` (the browser's language, for its figures and dates: `de-DE`, `ar-EG`; default `en-GB`)``.

**24. "Frontend state & offline", first bullet**, after the sentence on the snapshot:
```md
What only this device knows (trackers to count again, a clock on a private
  tracker) is under a key of its own, `tracker-only-here-<did>`, where a tab
  writes only what it changed: two tabs save the snapshot over each other, and
  the rest of it is a copy of the host.
```

**25. "Status", Time**, after "a start and stop before a sync coalesce on the `…timer/self` key":
```md
A start still waiting whose session is among the entries just read was
  stopped on another device, and is let go (`trackerStore.js#resolveClock`).
```

**26. "Status", Public profiles**, after "then Trackers | Check-ins | Badges (`utils/friendsProfile.js`).":
```md
A handle of `unknown`, the index's word for one it can't confirm, is none
(`utils/foreign.js`): the name falls to the profile's handle or the DID.
```

**27. "Repository layout", `app/`.**
Now: `` `nav.js` (paths and the `open*` movers)``
In its place: `` `nav.js` (paths, the `open*` movers and the ways out: `useBack`, `useGoBack`, `useLeaveRecord`)``.

**28. The consumer has been running since 30 June 2026**, on a server of yours (`docs/ios/README.md`, "Yours to do, in order", 4); CLAUDE.md says in four places that it isn't deployed. None of this depends on a merge. We haven't looked at the server itself. **Done on 2026-12-27, but for the reminders' scheduler, in other words than these**: CLAUDE.md now says it runs and is due an update, since the public index held nothing under `app.ethogram.*`. Once it is updated and indexing, these are the words:
- "Project overview", `an AppView (Supabase + a firehose consumer, authored but not yet deployed)`: becomes `an AppView (Supabase + a firehose consumer, running on a server of its own)`.
- "Status", the line beginning "Underneath:", `the Jetstream consumer (authored, not deployed)`: becomes `the Jetstream consumer (deployed by hand, not from `main`)`.
- "Status", **Dark until the consumer deploys.**: the paragraph's rule stays true whenever the index can't be reached, so only its first words change, to `**Dark while the index can't be reached.**`, and `are authored but dark until the consumer is deployed and indexing` to `go dark when it doesn't answer`.
- "Status", **Deferred.**: `and the consumer (now covering …)` goes, and so does `a scheduler for reminders (…)`: a Supabase cron job, `trackerapp-push-send`, has called `/push/send` every five minutes since 14 December 2026.

**29. "Status", Supporters**, `(the app is planned, `docs/ios/port/24-supporters-storekit.md`; its backend is built: …`: `(the app and its backend are built, `docs/ios/port/24-supporters-storekit.md`; nothing is set up in App Store Connect: …`.

### Rules worth a sentence (nothing there is wrong without them)

**A.** "Frontend state & offline", after "so repeated edits to one record coalesce (last-write-wins).": how two devices meet.
```md
  A check-in's occurrence is merged with the host's copy at the drain and put
  with `swapRecord` (`trackerStore#mergedOccurrence`, `utils/checkinFlowMerge.js`),
  so two devices answering one check-in keep both. A stop of the clock sent
  late never ends one another device started since, and of two starts the later
  runs on and the earlier is logged up to it (`yieldsToAnotherClock` at the
  drain, `settleClock` after a load).
```

**B.** At the end of "A failed load is never read as none": what counts as "not there".
```md
  A record is missing only when its host says so: in words
  (`utils/recordNotFound.js#isRecordNotFound`,
  `backend/lib/record-not-found.js`), or, after a 404 that doesn't say, by one
  page of the collection that is whole and without it (`#isRecordMissing`). A
  bare 404, a page in place of an answer or a record of yours answered with
  nothing in it is otherwise a failed read, and so is a listing whose cursors
  go in a circle (`utils/eachCursor.js`). For someone else's record any other
  refusal of the request is a no too (`trackerPage.js#remoteReadFailure`).
```
Two readers still take an answer with no record in it for none, someone else's page and a check-in's merge, which then writes only where there is none (`docs/ios/web-faults.md`, L).

**C.** "Conventions", Entries, after "(`utils/tid.js#deterministicEntryRkey`).":
```md
  A day logged again keeps its note unless a new one is written with it (a
  quick pick's own only fills an empty one).
```

**D.** "Frontend state & offline", after B's bullet:
```md
- **What someone else wrote is held to what a record of the app's can say** as
  it is read (`utils/foreign.js`: another repo's records, a group's, the
  AppView's rows, Bluesky's profiles): 200 characters on a line, 3,000 in a
  text, 500 in a list, 32 levels. Never your own records, which are written
  back whole. iOS holds them to the same (C-240 in its specs): change both.
```

### Looked at and still true

`src/constants/legal.js` was not touched by the faults: what the app and the server keep, and where data goes, are as those pages say, so `POLICY_DATE` needn't move for them (the delete-account work changes the pages itself, on the build branch). The faults changed no SQL, and of the lexicons only a goal's descriptions (number, time, list, dataset and game).

The paragraphs on double stops, the outbox's parts, areas, private fields, routes, leveling, metrics and Challenges hold as they are, and Units but for item 22's sentence.

## Apple Health's past

For whoever edits CLAUDE.md with the owner's word; nothing here is in it yet. "Now" is quoted from CLAUDE.md on the build branch at `aeb3dbfd`. The words hold now: it is on `main` since #183. The feature is in the iPhone and iPad app alone, so this is short: no lexicon, web, backend, SQL or consumer sentence changes.

**1. "Repository layout", the `docs/ios/` bullet.** The whole bullet, and the `ios/` one after it, are older than the app; the words for both are in `docs/ios/README.md`, "Words for CLAUDE.md", which says `port/01` to `26` now. Until those go in, only this in the bullet that is there:
Now: `` `port/01` to `25` (the data layer, with Phase 8's units and metrics, … StoreKit supporters, the Health opt-in).``
In its place: `` `port/01` to `26` (… StoreKit supporters, the Health opt-in, and how far back Apple Health fills a tracker in).``

**2. "Privacy", one paragraph more, if Apple Health is to be named there** (CLAUDE.md never says Apple Health today: HealthKit is named for the specs and the planned companion app alone). After the paragraph "**A workout's route**":
```md
**Apple Health** (iPhone and iPad alone; `docs/ios/port/25` and `26`): what the
app reads from it stays on the device unless its owner copies a tracker's
figures in, and then they are ordinary public entries, off their profile, or
entries in a private space (a workout's private columns and private route in
its `…entryPart`). Reproductive health, state of mind, heart and blood pressure
readings (heart rate during a workout too) and alcohol never leave the device.
How far back a tracker is filled in, and which past workouts were ticked, is
kept on that device alone. Earlier days or workouts are copied only through a
box of their own, off, as `auto`, `backfill` and `unlisted` entries the web
already reads: they earn no XP and reach no feed.
```

**3. "Status", Workouts and Routes: nothing.** "The native companion app (HealthKit, Health Connect) is planned, not built" still means `docs/design/companion-app.md`; whether the iOS app has taken its place is the owner's to say.

### What doesn't change

- **The lexicons.** A copy of the past is written as the app's earlier copies were (`auto`, `backfill`, `visibility: 'unlisted'`, the same rkeys), so nothing in "Tracker data model", "Conventions" or "Leveling" moves.
- **`docs/SPACES.md`, `src/constants/legal.js` and `POLICY_DATE`.** They name no period, and nothing of a new kind is kept off the device or sent anywhere. (`legal.js` has its Apple Health section since 27 December 2026.)
- **The web's outbox.** That copies of the past wait outside a flush is the iOS app's own (`docs/ios/port/02-store.md` §2.4); `trackerStore.js` has no such writes.
- **The AppView.** Thousands of copies of one tracker are thousands of entries to it, as a long past import from another app is. I-130 asks the owner whether to allow so many.

## New trackers start Public

For whoever edits CLAUDE.md with the owner's word. Items 1, 2 and 8 are in it since #190, and 3 in short; the rest isn't. D-35, in both apps. "Now" is quoted from CLAUDE.md on `claude/keen-hawking-zpb19n`.

**1. "The UI: Concept D", `decisions.md`.** `D-1 to D-31` (or `D-32`, with Delete account's words) becomes `D-1 to D-35`.

**2. "Commands", check scripts.** After `check-library`'s part:
```md
  who can see a new tracker `check-health-data` (`utils/healthData.js`: which
  names, units and records are about health, a workout's heart rate, what a new
  tracker starts as, what a copy asks);
```

**3. "Privacy", a paragraph after the one that ends "**A private space** (spec §7).":**
```md
**A new tracker starts Public** (`preferences.defaultVisibility`, absent =
public; D-35), except one about health, which has no default: linked to Apple
Health, or named for weight, sleep, mood, heart rate, blood pressure, cycle,
symptoms, medication or alcohol, or in bpm or mmHg (`utils/healthData.js`,
copied in TrackerKit's `HealthData.swift`; change both). Whatever makes a
tracker asks who can see a health one first, and where nobody can be asked it
is Off your profile. The default is read through `healthData.js#startsAs`,
Off your profile until the preferences have been read. A stored record with no
`visibility` still reads as `unlisted`: never change those reads. The names are
matched in English, so some are missed and start Public.
```

**4. "Status", Shell.** In the app-wide sheets opened through `app/overlays.js`, after the report sheet: `who can see a health tracker about to be copied (askWhoCanSee, screens/shared/WhoCanSeeSheet.jsx, D-35)`.

**5. "Status", Trackers.** After "More holds Duplicate (`copyTracker`": `, asking first for a health tracker; any other copy is never more visible than its original`.

**6. "Status", Private fields.** After "knownValues, absent = public": `; a new workout's heart rate has no default and is picked, D-35`.

**7. "Status", Areas.** After what New area offers: "a new tracker about health, or a workout's heart rate, asks who can see it there (`areas.js#templatePicks`)."

**8. "Status", Workouts.** Now: `(heart rate starts Public, an open question in spec §10.30)`. In its place: `(heart rate has no default: its column asks, D-35)`.

**9. "Status", First run and signing in.** After "who sees each one", `: SetupStep`: "a health idea starts on Choose, and neither way to finish goes on until each is picked".

## Private spaces and Atmosphere Groups on iOS

**Applied on 29 December 2026**: items 1 to 5 are in CLAUDE.md, in the same change as
the work they describe, since CLAUDE.md asks to be changed with it. Kept here as
the record of what was replaced.

Written on 28 December 2026, against CLAUDE.md at `acf0bef2` with one change
already in it: "atproto Spaces" says the alpha's forms are gone from the iOS app
too. These go with it, or the file says both.

**1. "Status", "The iOS app", its last paragraph ("What has been checked").**
Now: from "and its last whole test run was on 27 December" to "whether it takes
part is the owner's to say)."
In its place:
```md
and its last whole test run was on 28 and 29 December 2026,
over the web's `acf0bef2` with private spaces in the live form (C-290) and
Atmosphere Groups (D-34, C-291 to C-302; `port/13-screens-social-you.md` §6.10)
on top: the package, `TrackerTests` and `TrackerUITests` on an iPhone and an iPad
simulator (`docs/ios/README.md`, "Status", has the counts). That was also the first
Xcode build and run of Bluesky follows and blocks (D-36) and of emoji and any colour
(D-37). An unsigned release archive passes `ios/Tools/check-release.mjs`; nothing
has been signed or uploaded. It has been seen only in simulators, never on a
device; nobody has signed in to a real account with it, nothing has been bought,
and its spaces and groups have met no real host.
```

**2. "Status", the phases.**
Now: "on the web; its
iOS port (P14.4) is written and not yet built with Xcode. The iOS app is
built too: "The iOS app", below."
In its place:
```md
in both apps (P14.4 is the iOS one). The iOS app is built too: "The iOS app",
below.
```

**3. "Status", the emoji and any colour paragraph.**
Now: "The iOS port (P14.4) is written, its
core tested on Linux and its app only parsed, never built
(`docs/ios/README.md`, "Next session: start here"); a build from before it
draws a hex as the nearest of the six named colours, and line glyphs. There
the colour sheet is the system's picker (iOS spec 00, C-287, I-135)."
In its place:
```md
In the iOS app (P14.4) the colour sheet is the system's picker (iOS spec 00,
C-287, I-135).
```

**4. The order of the SQL.** `sql/032` makes one view and one function of 031's
again, so it goes last.
- "Repository layout", `sql/`. Now: "after any re-run of `028`, run `031` again)".
  In its place: "after any re-run of `028`, run `031` again, then `032`)".
- "Atmosphere Groups". Now: "after any re-run of `028`, run it again, or the sweep
  takes every group session." In its place: "after any re-run of `028`, run it
  again, then `032`, or the sweep takes every group session."

**5. "Atmosphere Groups", after "a session someone other than the person who started
it approved".** Add: ", or whose host doesn't say who did".
