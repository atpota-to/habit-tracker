# What CLAUDE.md should say once this is merged

For the owner. CLAUDE.md is yours to change, so none of this is in it. The words
for the app itself and for Delete account are in [README.md](README.md), "Words
for CLAUDE.md"; here are the rest.

- [The bugs mended in both apps](#the-bugs-mended-in-both-apps)
- [Apple Health's past](#apple-healths-past)

## The bugs mended in both apps

For the owner, or whoever edits CLAUDE.md with the owner's word. Nothing here is in CLAUDE.md yet. "Now" is quoted from CLAUDE.md as it is on `main` (a39f2b7d) and on the build branch, where it is the same file. The words hold once `claude/web-faults` is on `main`. The words for Delete account are in `README.md`, "Words for CLAUDE.md".

By place, in the file's own order as far as the numbers allow: each item says where. Items 1 to 10 are the first round's, 11 to 20 the second's, 21 to 27 the last one's (all by 26 December). Items 2, 3, 5, 13, 14, 16, 17, 19, 20 and rule B have been written again since; take them as they are here. Checked against CLAUDE.md on 26 December: the file is still the one on `main`. Only 20 needs the build branch (the index); the rest is on `claude/web-faults` too.

The first is out of date already, whatever is merged.

### Sentences that no longer hold, and what is new

**1. "Repository layout", the `docs/ios/` and `ios/` bullets.** Both are older than the app ("the native app's code, begun … no app target or Xcode project yet"). The words to put in their place are in `docs/ios/README.md`, "Words for CLAUDE.md", with `web-faults.md` named there.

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
Its first words, "each asserting pure models", are true of the others only: "most asserting pure models".

**3. "Commands", `check-tracker-form`, `check-shell` and `check-social-models`.** Not wrong, but short of what they hold now. After the script's name:
- `check-tracker-form` (also what a Save writes over a record that changed while the form was open)
- `check-shell` (…, the boot screen's shape for each address)
- `check-social-models` (also the limits a stranger's record is held to, `utils/foreign.js`)
- `check-units` (also what every screen prints in English, German and Arabic, a process each: no figure by `toFixed`, a post the same from everywhere)

**4. "Tracker data model" / List, pictures.**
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

**5. "Frontend state & offline", first bullet** (untrue since the second round).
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
Either takes a counted day away only when the read reached the end of its
window; one that stopped at the paging cap leaves the day it stopped in
(`connection.js#reachedDay`) and the days before alone, and takes a later day away only when the owner has
just changed what is counted.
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
`streakMilestone`), once its post is up or refused; the cadence counter is per
device (`state/shareStore.js`), and completed project steps share through
`maybeAutoShareMilestone`. A post that couldn't go waits in the same store
under one rkey (`holdShare`) and goes at the next chance that day
(`sendWaitingShares`, after a log and every resync); the next day a log's
post is let go, and a milestone stays due for the next log that finds it met.
```

**8. "Books and films".**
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
(more accounts on this device: Mira signed in with a repo of her own, Jonas
  signed out; the Accounts sheet, Welcome back signed out, a switch)
```

**10. "atproto Spaces (private data)".**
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
  https, a public address looked at as it connects, no redirect, a limit on
  size and time; `PRIVATE_HOST_ORIGINS`, unset by default, lets a PDS on your
  own machine past, never on a deployed backend);
  `scripts/` (the OAuth and VAPID key generators, `check-hosts.mjs`,
  `check-push.mjs`, `check-native-auth.mjs`, `check-appstore.mjs`).
```
(with item 2 of README's words for Delete account, which adds account deletion's own.)

**13. "Commands", the backend's checks.**
Now: `(the reminder schedule, the native app's sign-in redirect and App Store
  supporters: `check-push`, `check-native-auth`, `check-appstore`).`
In its place:
```md
(which hosts the server asks, the reminder schedule, the native app's sign-in
  redirect and App Store supporters: `check-hosts`, `check-push`,
  `check-native-auth`, which needs `npm install` there, `check-appstore`).
```

**14. "Repository layout", `mcp/`.** After "convert it to the base, and `get_entries` reads base units, …":
```md
`log` reads the day first, keeps its note unless one is given, writes over
  the version it read or not at all (`swapRecord`, tried again up to three
  times), and logs nothing when the day can't be read; `list_trackers`, and a
  log by a tracker's name, fail rather than leave out a kind that didn't load
  (a log by AT-URI reads that kind alone);
```

**15. "Conventions", Numbers.**
Now: `- **Numbers** are scaled integers (`utils/scale.js`); ATProto has no float type.`
In its place:
```md
- **Numbers** are scaled integers (`utils/scale.js`); ATProto has no float type.
  A typed one goes through `scale.js#typedNumber(raw, { locale: viewerLocale(),
  places })`, never `Number()` or a comma swapped by hand (`check-units` fails
  otherwise): it reads "1,500", "7,5" and the viewer's own digits as they write
  them. What can't be read holds the save and is named; it is never left out.
```

**16. "Conventions", Design, or the paragraph on sheets.** A rule new in the web app:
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

**18. "Status", Shell.** Where toasts are named: "on a phone they sit above the tab bar, and at the top while a sheet is open, during a check-in and on the landing".

**19. "Status", the network and writes that move on.** A write that goes over the network and then opens a page (New group, deleting a group) moves on only from the page it was pressed on: `const here = pageHere()` at the press, `here()` after the wait (`app/nav.js`). A page whose record was deleted goes back as its Back link would, `useGoBack(fallback)`; a tracker's or an area's, which has pages of its own, goes back past all of them, `useLeaveRecord(uri, fallback)`.

**20. "Repository layout", `jetstream-consumer/`** (on the build branch only: these commits, "Index: …", are not on `claude/web-faults`). After what item 3 of README's words for Delete account puts there:
```md
A handle is stored only once it leads back to its account
  (`src/resolver.js`, `src/hosts.js#askHandle`), else `unknown`; one an event
  names and the directory hasn't got yet is asked for again.
```

**21. "Conventions", Numbers**, after item 15's words:
```md
  One is printed by `utils/format.js` (`formatNum`; `formatPlaces` at set
  places, grouped; `formatFixed`, not grouped), in the signs of the viewer's
  locale, never by `toFixed`. A field is filled with a plain figure (a point,
  no grouping). A clock (a time of day, a duration, a moving time, a pace) is
  in 0 to 9 everywhere.
```

**22. "Status", Units.**
Now: `text
composed once (posts, OG cards, invites) is in the composer's units.`
In its place:
```md
text composed once (posts, OG cards, invites) is in the composer's units, and
its figures in American English wherever it is written (`format.js#forOthers`).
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

**26. "Status", Friends or Public profiles, where people are named.** "A handle of `unknown`, the index's word for one it can't confirm, is none (`utils/foreign.js`): the name falls to the profile's handle or the DID."

**27. "Repository layout", `app/`, `screens/`.** `nav.js` (paths, the `open*` movers, and the ways out: `useBack`, `useGoBack`, `useLeaveRecord`). `screens/accounts/` also has `LeaveSheet.jsx`, the question before a trip off the app.

### Rules worth a sentence (nothing there is wrong without them)

**A.** After "Outbox ops are keyed …": how two devices meet.
```md
  A check-in's occurrence is merged with the host's copy at the drain and put
  with `swapRecord` (`trackerStore#mergedOccurrence`, `utils/checkinFlowMerge.js`),
  so two devices answering one check-in keep both; a start or a stop of the
  clock sent late is settled with what another device did since, and both
  times are kept (`settleClock`).
```

**B.** In "A failed load is never read as none": what counts as "not there".
```md
  A record is missing only when its host says so: in words
  (`utils/recordNotFound.js#isRecordNotFound`,
  `backend/lib/record-not-found.js`), or, after a 404 that doesn't say, by one
  page of the collection that is whole and without it (`#isRecordMissing`). A
  bare 404, a page in place of an answer or an answer with no record in it is
  otherwise a failed read, and so is a listing whose cursors go in a circle
  (`utils/eachCursor.js`).
```

**C.** In "Entries": a number logged again the same day keeps the day's note unless a new one comes with it, in the app and by an agent (14).

**D.** Wherever other people's records are read (Friends, challenges, public pages): they are held to the lexicon's own limits first (`utils/foreign.js`; C-240 in the iOS specs).

### Looked at and still true

`src/constants/legal.js` was not touched by the faults: what the app and the server keep, and where data goes, are as those pages say, so `POLICY_DATE` needn't move for them (the delete-account work changed the pages itself). The second and the last round touched neither, and changed no lexicon and no SQL.

The paragraphs on double stops, the outbox's parts, areas, private fields, routes, leveling, units, metrics and Challenges hold as they are.

## Apple Health's past

For whoever edits CLAUDE.md with the owner's word; nothing here is in it yet. "Now" is quoted from CLAUDE.md on the build branch at `aeb3dbfd`. The words hold once the build branch is on `main`. The feature is in the iPhone and iPad app alone, so this is short: no lexicon, web, backend, SQL or consumer sentence changes.

**1. "Repository layout", the `docs/ios/` bullet.** The whole bullet, and the `ios/` one after it, are older than the app; the words for both are in `docs/ios/README.md`, "Words for CLAUDE.md", which says `port/01` to `26` now. Until those go in, only this in the bullet that is there:
Now: `` `port/01` to `25` (the data layer, with Phase 8's units and metrics, … StoreKit supporters, the Health opt-in).``
In its place: `` `port/01` to `26` (… StoreKit supporters, the Health opt-in, and how far back Apple Health fills a tracker in).``

**2. "Privacy", one paragraph more, if Apple Health is to be named there** (CLAUDE.md says nothing of it today, though the app has had it since 25 December). After "**A workout's route**":
```md
**Apple Health** (iPhone and iPad alone; `docs/ios/port/25` and `26`): what the
app reads from it stays on the device unless its owner copies a tracker's
figures in, and then they are ordinary public entries, off their profile, or
entries in a private space. Reproductive health, state of mind, heart and blood
pressure and alcohol never leave the device. How far back a tracker is filled
in, and which past workouts were ticked, is kept on that device alone. Earlier
days or workouts are copied only through a box of their own, off, as
`auto`, `backfill` and `unlisted` entries the web already reads: they earn no
XP and reach no feed.
```

**3. "Status", Workouts and Routes: nothing.** "The native companion app (HealthKit, Health Connect) is planned, not built" still means `docs/design/companion-app.md`; whether the iOS app has taken its place is the owner's to say.

### What doesn't change

- **The lexicons.** A copy of the past is written as today's copies are (`auto`, `backfill`, `visibility: 'unlisted'`, the same rkeys), so nothing in "Tracker data model", "Conventions" or "Leveling" moves.
- **`docs/SPACES.md`, `src/constants/legal.js` and `POLICY_DATE`.** They name no period, and nothing new is kept off the device or sent anywhere.
- **The web's outbox.** That copies of the past wait outside a flush is the iOS app's own (`docs/ios/port/02-store.md` §2.4); `trackerStore.js` has no such writes.
- **The AppView.** Thousands of copies of one tracker are thousands of entries to it, as a long past import from another app is. I-130 asks the owner whether to allow so many.
