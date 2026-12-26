# iOS port spec 08: utils-privacy-areas (private form columns and their parts, Areas and theirs)

Scope of this file, at web `ddecb23`, carried to web `2ac5180` on
2026-12-17 with what the TrackerKit build found (none of these files
changed; `trackerStore.js` did, for P9.1: what "this session" means
after an account change, fact 9), to `42a9fe7` (main at its merge into
this branch, the same day: none of them changed, and #177's renamed
preset "Read 24 books in a year" is in 2.5 and 5.4.12, the merge log),
and to `7ad3c23` (main after #176, the same day: #176 changed none of
these files, their benches, the part lexicons or the store functions
cited below, and `trackerStore.js` only for Books and films, 02's and
14's; of the rest of the context this spec reads, only `FirstRun.jsx`
changed: its foot is 10's `ScrollFoot`, placed with
`.scrollFoot(hint: step)`, 10 §6.5 and 11 §9). This spec follows the
web at `7ad3c23`:

- Private form columns (P8.3, D-26) and a workout's private route (P8.6,
  D-28), each file read in full: `src/utils/fieldPrivacy.js`,
  `src/utils/rowLocks.js`, `src/hooks/usePrivateInputLocks.js` (sections
  1.1 to 1.3, 2.1 to 2.3, 3.2 to 3.4, 5.1 to 5.3).
- Areas (P8.4, D-27; the templates of P8.7), each file read in full:
  `src/utils/areas.js`, `src/constants/areaTemplates.js` (sections 0.2, 1.4
  to 1.5, 2.4 to 2.5, 3.5 to 3.6, 5.4 to 5.5, written in a second pass).
- Read for context, ported by other specs: in `src/state/trackerStore.js`,
  `privatePartSpace`, `partsUnreachable`, `getPartsState`, `goalHeld` and
  `routeWriteState` (02); the lexicons `to.atpota.tracker.entryPart`,
  `to.atpota.tracker.personal` and the dataset's `#field.visibility` and
  `#routeSettings` (01); `docs/SPACES.md` "Private fields";
  `docs/design/decisions.md` D-26. Cited, not read in full: the store's
  `unsavedPrivateWords`, row writers, `enqueueBatch`, `drainOrder` and
  `partDecision` (02). For areas: the store's area selectors and writers
  (`getAreaPartsState`, `folderPartOf`, `areaGateFor`, `areaMembersOf`,
  `areasContaining`, `createFolder`, `createArea`, `seedArea`, `writeArea`,
  `setAreaMembers`, read at `HEAD`; `deleteFolder`, `restoreArea`,
  `dropFromAreas` and the load's sweep cited, all 02's);
  `lexicons/to.atpota.tracker.folderPart.json` (01); `docs/SPACES.md`
  "Areas"; D-27; first run's `areaWrites` (05) and `FirstRun.jsx` (11).
- Benches: `scripts/check-private-fields.mjs` (28 groups, 2938 checks), the
  `rowLocks` and workout-lock groups of `scripts/check-checkin-flow.mjs`, and
  the part groups of `scripts/check-spaces.mjs` (the space declarations, the
  bundle's part reads, and the store's split writes; the store groups are
  02's suites, quoted in 5.3.2 as cross-checks). For areas:
  `scripts/check-areas.mjs` (18 groups, 322 checks), the twelve area groups
  of `check-spaces.mjs` (02's suites, quoted in 5.4.13), and the area checks
  of `check-welcome.mjs` (first run's areas and line), `check-trackers.mjs`
  (`areaPrivateWords`) and `check-workouts.mjs` (the Running and Cycling
  templates).

Target: `ios/Packages/TrackerKit`. **Everything in sections 1 to 3 belongs in
TrackerKit** and builds on Linux (Foundation only). The one hook becomes a
pure model here plus three store selectors beside 02's `goalHeld`; a view
reads them in `body` and Observation re-renders it, so the app adds no file
for it (2.3).

This spec builds on `01-model.md` (`JSONValue`, `JSONObject`, `RepoRecord`
and its `*Ref` aliases, `JoinedPart` and `RepoRecord.part`, `FieldDef` with
`visibility` and `ownVisibility`, `RollupDef`, `MetricDef`, `RouteValue`,
`RouteSettings`, `Goal`, `Substrate`, `FieldVisibility`, `RouteVisibility`,
`SpaceURI`, `SpaceType.personal`, the personal skey `self`, `buildAtUri`,
`TrackerCollection.entryPart`, `ISOTime`, `JSDate`,
`Array.stableSorted(by:)`), `04-utils-core.md` (`Rollup.parse`,
`Rollup.vars` = `dataset.astVars`, `DatasetSchema.rollupAsts`,
`DatasetSchema.fieldScales`, `RowDraft`), 06 (`JSText.trim`), 07
(`trackerMetrics.metricProblem`, `trackerMetrics.suggestedLabel`; Swift
`TrackerMetrics.metricProblem`, `.suggestedLabel`), 09
(`workout.routesOf`, `route.isRouteShape`, `route.isPublicRoute`; Swift
`Workout.routesOf`, `WorkoutRoute.isRouteShape`, `.isPublicRoute`) and
`02-store.md` (the store that routes the two records, and its
`privatePartSpace`, `partsAt`, `partsState`). Other specs cite this one as
"08 `fieldPrivacy.splitRow`" and so on.

The areas sections add: 01 (`FolderPartValue` and `RepoRecord.folderPart`,
`FolderRef`, `ChallengeRef`, `FolderPartRef`, `TrackerCollection.folder`,
`.folderPart` and `.challenge`, `SpaceURI.isSpace`, `parse`, `spaceOf`,
`rkeyOf`, `buildRecord`, `TrackerRef.substrate`, `jsTruthy`), 04
(`JSFormat.namesWords`), 05 (`TrackerList.isSpaceDescriptor`,
`TrackerList.matchesQuery`, `FolderMembers.isChallengeUri`,
`OnboardingPresets.personas`, `.essentials`, `.preset(_:)`,
`OnboardingPreset`, `Drafts.presetFields`), 06 (`Permalinks.splitAtUri`,
`Permalinks.recordPath(forUri:)`, `JSText.collapseWS`) and 01's
`UnitSystem` (07 extends it). Other specs cite them as "08
`areas.splitMembers`" and "08 `areaTemplates.getAreaTemplate`".

Every expected value quoted in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22 (default locale `en-US`); nothing here reads
the clock, the zone or the locale except `partFor`'s and `folderPartFor`'s
`now` and `templateSeedItems`' `now` and units system, which the caller
passes (in the JS an absent `system` falls to 07 `units.viewerSystem()`,
which reads the device's region; 2.4.9).

---

## 0. The facts a builder must not get wrong

### 0.1 Private columns and their parts (`fieldPrivacy.js`, `rowLocks.js`, `usePrivateInputLocks.js`)

1. **Absent means public for a column, unlisted for a tracker.**
   `ownFieldVisibility` reads only the strings `unlisted` and `private`;
   anything else (absent, `public`, `secret`, `null`, a non-string) is
   `public`. `trackerVisibility` is `public` only when the record says
   `public`, otherwise `unlisted`; a tracker in a space (its `space` set, or a
   space-form `uri`) and a draft whose `visibility` is the UI's `space` read
   `private`.
2. **A column is never more visible than its tracker.** `fieldVisibility` is
   the one copy of the rule: the more private of the column's own and the
   tracker's, ranked `public < unlisted < private`. Every column of a tracker
   in a space is `private`, and the control is not offered there.
3. **Only forms have column visibility.** A holder whose substrate is set to
   anything but `dataset` has no columns here (`[]`, every column question
   answers as for an unknown key); a holder with no substrate (a draft, 05's
   one-column holder in the settings editor) is read by its `fields`.
4. **Off your profile is not private.** An unlisted column's value stays in
   the public entry, on the firehose. Only the broadcast surfaces drop it
   (`broadcastFields`, by the column's OWN visibility); someone opening the
   tracker reads it (`viewerFields`); the settings say so
   (`FIELD_PRIVACY_NOTES.unlisted`).
5. **A private value never enters a public record.** A row with private
   values is two records: the public `…entry` and its part, a
   `to.atpota.tracker.entryPart` in the owner's personal space (skey `self`)
   with the SAME rkey. The part names its entry and tracker, never the
   reverse (the leak rule); `partFor` returns nil rather than build a part
   that names a space record.
6. **Splits go by the CURRENT visibility; rows already written stay where
   they are until edited.** `splitRow` splits a new row; `resplitRow` an
   edit. A key the row's existing part holds whose column is gone from the
   schema stays in the part (`partKeys`), so a deleted private column's value
   never moves public.
7. **Where the part can't be written, nothing private moves.**
   `resplitRow(writable: false)` keeps every private column's value and every
   key the part holds exactly where it was (an old public value stays in the
   entry, the part is kept); `privateInputLocks` locks those inputs with
   their reason; a new row logs nothing of a locked column
   (`RowLocks.withoutLocked`).
8. **The joined row.** The owner's store joins each part to its entry by
   tracker and rkey after the outbox overlay; the joined row's
   `value["fields"]` holds private values. Every write that re-puts a row,
   and every broadcast surface, starts from `publicValue(of:)` /
   `unjoinRow`, never from `row.value`. A row without a part has no `part`
   at all, and every function returns it unchanged (rule 1: a tracker with
   no private or unlisted column writes and draws exactly what it did).
9. **Read whole is a session fact.** The store's `partsAt` (02) is never
   persisted. Snapshot rows keep their `part`, so they paint joined at a cold
   start, and an edit of such a row counts as loaded (`row.part != nil`),
   while an edit of a row with no part waits for this session's read. A
   session is the store bound to one account (P9.1). On an account change
   the web reloads, and the next account's `initTrackers` starts `partsAt`
   and `folderPartsAt` at nil; iOS rebinds in process (03 §2.2a, 02
   C-127), and 02's `reset()` (`resetTrackers`) sets them nil with
   the parts' bookkeeping and the space reads behind `privateRead`. The
   next account paints from its own snapshot (keyed by DID), so every hold
   and gate here (facts 10, 19, 21, 23) reads as at a cold start of that
   account until its personal space is read whole. Signing out of an
   account forgets its snapshot and the parts it held with it (02; one
   you're not in through `forgetAccountOnDevice`).
10. **A hold, never "none".** `privatePartsHold` (columns) and `routeHold`
    (routes) answer `loading` or `unavailable` until the parts are read whole
    this session or some row already carries its part (architecture rule 9).
    `privatePartsHold` never waits on a route; `routeHold` never on a column.
11. **Metrics, totals and goals are as private as their most private input**
    (each input's effective visibility); with no input (a count, the value)
    they read as the tracker. Someone else's view shows a metric only when no
    input's OWN visibility is private; a broadcast surface only when every
    input's own visibility is public, and never in a space.
12. **A challenge can't count a private column** or a total that reads one
    (`challengeCountProblem`); an off-your-profile column counts (I-68).
    A challenge's template never carries column visibility
    (`stripForTemplate`). `cleanFieldPrivacy` only ever deletes.
13. **Routes go where the tracker's routes say, in effect.**
    `routeVisibility` is 09 `workout.routesOf`, except nil for a tracker in a
    space or a draft headed for one. Public: a trimmed route, in the entry
    only (`entryRoute`). Private: the whole simplified line, in the part only
    (`partRoute`). Otherwise the route is dropped with its reason
    (`invalid`, `space`, `untrimmed`, `unavailable`, `off`). Joining never
    copies the part's route into `value`; the owner reads `routeOf(row)` (the
    part's first), everyone else `broadcastRoute` / `viewerRoute` (Public and
    trimmed only). An edit never moves or deletes a route.
14. **The words are quoted verbatim in 2.1.1** (curly U+2019). None says
    encrypted. A private space is offered only with `SPACE_COPY.notEncrypted`
    beside it, which is the screens' job (12), not this file's.
15. **Identity becomes equality.** The JS returns "the same array" or "the
    same object" when nothing changes, and its callers memo on identity.
    Swift returns an equal value; tests assert `==`; a caller that must know
    whether anything changed compares (C-171).

### 0.2 Areas and their parts (`areas.js`, `areaTemplates.js`)

16. **An area is a public folder in your own repo, never a group's
    descriptor.** `isAreaFolder`: a `…folder` record whose URI is a public
    one (`at://did/to.atpota.tracker.folder/rkey`, no space form), whose
    `space` is empty, and (when a DID is given) whose DID is that one. A
    folder with `space` or a space-form `uri` is a group's descriptor
    (05 `TrackerList.isSpaceDescriptor`): never listed, opened, offered or
    given a page (`areaPath` is nil for it). The UI says Area; the record,
    the collection and every code name keep `folder`.
17. **The folder never names its part (the leak rule).** An area holding
    trackers from the owner's personal space keeps its WHOLE ordered member
    list in a `to.atpota.tracker.folderPart` in that space (skey `self`),
    with the folder's rkey, `{ $type, folder, members, createdAt,
    updatedAt }`. The part names the folder. The public folder lists only
    the public members (`splitMembers`); a URI in any space is never in it.
18. **The join: the part's order wins.** `joinedOrder`: the part's members
    first, in its order, where a PUBLIC URI counts only while the folder
    still lists it (a public member removed on a device that couldn't read
    the part stays removed) and a personal-space URI counts while it is
    listed at all; then the folder's other members in the folder's order.
    A URI in any other space (a group's, someone else's personal space) is
    never a member. With no part, or a part for another folder, the folder's
    own order. A legacy folder (from before the leak rule) listing a
    personal-space URI is read as if its part listed it.
19. **Unavailable is not missing (architecture rule 9).** `areaMembers`
    draws what is held; a personal-space tracker not held while the
    personal space hasn't been read whole (`privateRead` false) keeps its
    slot in `order` and goes in `unavailable`, never in `missing`; once
    read whole it is `missing` like any tracker that's gone. A public
    challenge keeps its slot whether held or not (the store holds only your own; one
    you joined is read on its own), drawn with `record` nil.
20. **An edit's order is cut by where the part can go.** `splitMembers`
    with a part space (the account's personal space): the folder gets the
    public subsequence; the part gets the whole order when any member is
    private (`put`), else the part held is deleted (`delete`); a URI in any
    other space is `dropped`. With no part space only the folder is written
    and the part is kept (`keep`); every space URI is dropped from the
    write. It never answers `PartAction.noPart`.
21. **The gate on writing a part.** `areaPartGate`: `unavailable` with no
    part space (spaces don't work here, or the personal space isn't made);
    otherwise `ready` once a part is held for the folder or the parts were
    read whole this session, else `loading`. `held` also says yes for a part
    this device took away itself (02 `areaPartsTaken`), so an area emptied of
    its private trackers takes one again. No part write until `ready`,
    except a new area's, put with its folder (02's).
22. **No part without a private member.** `folderPartFor` returns nil when
    the order holds no personal-space URI of the folder's owner; it keeps
    the prior part's `createdAt` and stamps `updatedAt` = `now` every time.
23. **The sweep runs only after a whole load** (`partsOfGoneFolders`, a
    part whose folder is gone); 02 keeps a part whose folder's delete is
    queued, or that this session's Undo may need (`_areasDeletedHere`).
24. **What Add offers and who may join.** `canJoinArea`: any tracker
    outside a space; a tracker in a space only when that space is the
    account's personal space and a part can be written there. A group
    space's tracker never joins. `areaCandidates` lists live trackers then
    your public challenges, never a member already in the order.
25. **The words are quoted verbatim in 2.4.1 and 2.4.7 to 2.4.10** (curly
    U+2019).
    None says encrypted. The lock line (`privateMembersLine`) is drawn with
    `SPACE_COPY.notEncrypted` beside it, which is the screen's job (12).
26. **Templates: one per persona, in the personas' order, then Running and
    Cycling.** Each persona template keeps its persona's presets in order
    (the area's member order); Essentials makes none. First run makes an
    area only from a persona template two of whose OWN (non-`gen-`) presets
    were kept, so it never makes Running or Cycling.
27. **08 rules, 02 routes, 05 writes first run's.** Everything here is pure.
    The members write (`setAreaMembers`), area creation (`createFolder`,
    `createArea`, `seedArea`), delete and Undo, the sweep, the outbox's part
    ordering and the gate's inputs (`getAreaPartsState`) are 02's; first
    run's `areaWrites` is 05's; the screens are 11's and 12's.

---

## 1. Inventory

One line per export: `name(signature)`: purpose. "Out-of-scope dep" names a
function this module calls that another spec ports.

### 1.1 `fieldPrivacy.js` (who sees each column, and the two records)

Constants (verbatim in 2.1.1): `FIELD_VISIBILITIES`,
`FIELD_VISIBILITY_WORDS`, `FIELD_VISIBILITY_READING`, `FIELD_PRIVACY_NOTES`,
`PRIVATE_LOCK_WORDS`, `ROUTE_HOLD_WORDS`, `PART_COLLECTION`.

| Export | Signature | Purpose |
|---|---|---|
| `trackerVisibility` | `(tracker) → 'public' \| 'unlisted' \| 'private'` | the tracker in a column's terms (fact 1) |
| `ownFieldVisibility` | `(field) → vis` | a column's own visibility as stored (fact 1) |
| `fieldVisibility` | `(tracker, field \| key) → vis` | a column's EFFECTIVE visibility (fact 2) |
| `hasFieldVisibility` | `(tracker) → bool` | any column with a visibility of its own, outside a space |
| `privateFieldKeys` | `(tracker) → key[]` | the columns whose values go in the part, schema order; `[]` in a space |
| `hasPrivateColumns` | `(tracker) → bool` | `privateFieldKeys` non-empty |
| `routeVisibility` | `(tracker) → 'public' \| 'private' \| null` | where a workout's routes go in effect (fact 13) |
| `hasPrivateRoutes` | `(tracker) → bool` | `routeVisibility == 'private'` |
| `writesParts` | `(tracker) → bool` | may a row have a part: private columns or private routes |
| `visibilityChoicesFor` | `(tracker, { spacesWork=false, field=null }) → [{ id, word, unavailable? }]` | the column's Who can see it choices |
| `fieldShownToOthers` | `(tracker, field \| key) → bool` | does someone else opening the tracker read this column |
| `fieldOnBroadcast` | `(tracker, field \| key) → bool` | may a broadcast surface print this column |
| `splitRow` | `(tracker, fields, { partKeys=null, route, partWritable=true }) → { entryFields, partFields, entryRoute?, partRoute?, routeDropped? }` | a new row's split (and its route's place) |
| `partKeysOf` | `(row) → key[]` | the keys a joined row's part holds |
| `resplitRow` | `(tracker, fields \| undefined, row, { writable=false }) → { entryFields, partFields, part }` | an edit's split; `part` ∈ put, delete, keep, none |
| `isPersonalSpaceUri` | `(uri, did=null) → bool` | is `uri` (a space or a record in one) `did`'s personal space |
| `partRecordUri` | `(personal, did, rkey) → uri \| null` | a part's own URI |
| `partFor` | `(entry, partFields, { did, trackerUri, now, prior, route }) → record \| null` | the part record |
| `isPartRow` | `(part, { did=null }) → bool` | a well-formed part of `did`'s |
| `publicValueOf` | `(row) → value` | the exact stored public record |
| `publicRow` | `(row) → row` | the row as its public entry alone |
| `unjoinRow` | `(row) → { entry, part }` | the row's two records |
| `joinPart` | `(entry, part, tracker=null) → row` | one entry joined with its part |
| `joinEntryParts` | `(entriesByTracker, parts, { did, trackers }) → entriesByTracker` | the owner's whole join |
| `broadcastFields` | `(tracker, fields) → fields` | only public columns' values; nothing in a space |
| `broadcastValue` | `(tracker, row) → value` | a row's record for a broadcast surface |
| `broadcastRows` | `(tracker, rows) → rows` | `broadcastValue` over rows, parts dropped |
| `viewerFields` | `(tracker, fields, { owner=false }) → fields` | someone else's read: never a private column |
| `viewerRows` | `(tracker, rows, { owner=false }) → rows` | `viewerFields` over rows (and the route rule) |
| `routeOf` | `(row) → route \| null` | the owner's route: the part's first |
| `routeIsPrivate` | `(row) → bool` | the owner's route is the part's |
| `broadcastRoute` | `(tracker, row) → route \| null` | the public entry's route, Public and trimmed only |
| `viewerRoute` | `(tracker, row, { owner=false }) → route \| null` | owner: `routeOf`; else `broadcastRoute` |
| `refusesEntryRoute` | `(tracker, record, { prior=null }) → bool` | the store's enqueue backstop for a public entry's route |
| `rollupInputs` | `(tracker, rollup \| key) → column[]` | the columns a total reads, expression order |
| `metricInputs` | `(tracker, metric) → column[]` | the columns a metric reads, schema order |
| `goalInputs` | `(tracker, goal = tracker's) → column[]` | the columns a goal reads, schema order |
| `rollupVisibility` | `(tracker, rollup \| key) → { visibility, inputs }` | a total's visibility |
| `metricVisibility` | `(tracker, metric) → { visibility, inputs }` | a metric's visibility |
| `goalVisibility` | `(tracker, goal = tracker's) → { visibility, inputs }` | a goal's visibility |
| `metricReadsPrivate` | `(tracker, metric) → bool` | reads a value kept in the part |
| `goalReadsPrivate` | `(tracker, goal = tracker's) → bool` | the same for a goal |
| `metricShownToOthers` | `(tracker, metric) → bool` | `!metricReadsPrivate` |
| `metricOnBroadcast` | `(tracker, metric) → bool` | every input's own visibility public, never in a space |
| `goalOnBroadcast` | `(tracker, goal = tracker's) → bool` | the same for a goal (its figure, its share triggers) |
| `metricVisibilityWords` | `(tracker, metric, name=null) → string` | the metric editor's reading line |
| `challengeCountProblem` | `(tracker, goal) → { code: 'private', key, label } \| null` | why this tracker can't count for that challenge |
| `canCountForChallenge` | `(tracker, goal) → bool` | `challengeCountProblem` is null |
| `stripForTemplate` | `(fields) → fields` | columns without `visibility`, for a challenge's template |
| `cleanFieldPrivacy` | `(substrate, record, { inSpace=false }) → record` | the store's create/update backstop (deletes only) |
| `privateInputLocks` | `(tracker, { writable=false, loaded=true, row=null }) → { [key]: words }` | the locked inputs and their reason |
| `privatePartsHold` | `(tracker, entries, { read=false, reachable=true }) → null \| 'loading' \| 'unavailable'` | may figures over private columns be worked out yet |
| `routeHold` | `(tracker, entries, { read=false, reachable=true }) → null \| 'loading' \| 'unavailable'` | the same for private routes |

Private but load-bearing: `RANK` (`public 0, unlisted 1, private 2`),
`NO_KEYS`, `NO_LOCKS` (the one frozen `[]` and `{}`), `isObj`, `hasText`
(a string with a non-whitespace character), `valueOf` (`t.value` when an
object, else `{}`), `mostOf` (the most private of a list, starting from
`public`), `joinWords` (`"a"`, `"a and b"`, `"a, b and c"`), `labelOf`
(`String(label || key || '').trim()`), `inSpace`, `columnsOf`, `columnOf`,
`rollupOf`, `routeCopy`, `routeSplit`, `splitFields`, `bySchema`,
`inputsFor`, `readingOf`, `readsOwnPrivate`, `readsOnlyPublic`,
`routeOnBroadcast`.

Out-of-scope deps: `trackerService.TRACKER_COLLECTIONS.entryPart`,
`trackerService.buildAtUri`, `constants/spaces.SPACE_TYPES`,
`constants/spaces.PERSONAL_SKEY`, `spaceUri.buildSpaceRecordUri`,
`isSpaceUri`, `parseSpaceUri`, `rkeyOfUri`, `spaceOfUri`,
`kinds.substrateOf` (01); `dataset.astVars`, `fieldScalesOf`,
`rollupAstsFor` (04); `trackerMetrics.metricProblem`, `suggestedLabel` (07);
`workout.routesOf`, `route.isPublicRoute`, `route.isRouteShape` (09).

Who calls it at `ddecb23` (so the port order in section 4 is right):

| Owner spec | JS caller | Names |
|---|---|---|
| 02 | `state/trackerStore.js` | `cleanFieldPrivacy`, `hasPrivateColumns`, `isPartRow`, `isPersonalSpaceUri`, `joinEntryParts`, `joinPart`, `partFor`, `partKeysOf`, `partRecordUri`, `privateFieldKeys`, `publicRow`, `publicValueOf`, `refusesEntryRoute`, `resplitRow`, `routeVisibility`, `splitRow`, `stripForTemplate`, `unjoinRow`, `writesParts` |
| 03 | `services/feedService.js` | `broadcastRoute` |
| 04 | `utils/checkinFlow.js`; `utils/project.js` | `fieldVisibility`, `hasFieldVisibility`, `trackerVisibility`; `goalReadsPrivate`, `privatePartsHold` |
| 05 | `utils/trackerForm.js`; `trackerPage.js`; `trackerPageLog.js`; `homeModel.js`; `boardTiles.js`; `dashboard.js`; `exportData.js`; `agentInstructions.js` | `FIELD_PRIVACY_NOTES`, `FIELD_VISIBILITY_WORDS`, `fieldVisibility`, `isPersonalSpaceUri`, `ownFieldVisibility`, `visibilityChoicesFor`; `PRIVATE_LOCK_WORDS`, `privateFieldKeys`, `privatePartsHold`, `routeIsPrivate`, `routeOf`, `stripForTemplate`; `fieldVisibility`, `hasFieldVisibility`, `trackerVisibility`; `broadcastFields`, `privateFieldKeys`, `privatePartsHold`; `routeOf`; `fieldVisibility`, `goalReadsPrivate`, `rollupVisibility`; `privateFieldKeys`, `privatePartsHold`, `publicRow`, `publicValueOf`, `routeHold`, `unjoinRow`; `privateFieldKeys` |
| 06 | `utils/feedItem.js`; `friendsFeed.js`; `friendsProfile.js`; `shareBoard.js`; `shareText.js`; `challenge.js`; `spacesView.js` | `broadcastFields`, `broadcastRoute`, `broadcastValue`; `broadcastFields`, `fieldOnBroadcast`; `fieldOnBroadcast`; `broadcastRows`, `fieldOnBroadcast`, `goalInputs`, `goalOnBroadcast`, `partKeysOf`, `rollupInputs`, `rollupVisibility`; `broadcastValue`, `fieldOnBroadcast`, `routeVisibility`; `challengeCountProblem`, `stripForTemplate`; `hasPrivateRoutes`, `privateFieldKeys` |
| 07 | `utils/metricForm.js` | `hasFieldVisibility`, `metricInputs`, `metricReadsPrivate`, `metricVisibilityWords`, `partKeysOf` |
| 08 | `utils/areas.js` (1.4) | `isPersonalSpaceUri` |
| 09 | `utils/workoutImport.js`; `hooks/useWorkoutImport.js` | `routeVisibility` |
| 11 | `hooks/useCheckinFlow.js`; `screens/checkin/CheckinDone.jsx` | `privateInputLocks`; `broadcastRoute`, `routeOf` |
| 12 | `hooks/useTrackerSettings.js`, `useTrackerSettingsPreview.js`; `screens/tracker/*`, `trackers/TrackerListRow.jsx`, `boards/WidgetTile.jsx`, `tracker/settings/FieldsEditor.jsx`, `MoreSection.jsx` | `ownFieldVisibility`, `routeOf`; `metricReadsPrivate`; `metricShownToOthers`, `viewerRows` (RemoteTracker); `privateInputLocks` (TrackerFoot); `PRIVATE_LOCK_WORDS` (WidgetTile); `privateFieldKeys` (MoreSection) |

Exported but read at `ddecb23` only by the bench: `FIELD_VISIBILITIES`,
`FIELD_VISIBILITY_READING` (used inside), `ROUTE_HOLD_WORDS`,
`goalVisibility`, `viewerRoute`, `fieldShownToOthers`,
`canCountForChallenge`, `viewerFields` (used inside `viewerRows`). Port them:
they are part of the asserted contract.

### 1.2 `rowLocks.js` (applying a row's locks)

| Export | Signature | Purpose |
|---|---|---|
| `lockedKeys` | `(locks) → key[]` | the keys whose words are a non-empty string, in the locks' order; one frozen `[]` when none |
| `unlockedDefs` | `(defs, locks) → defs` | column defs without the locked ones (the required check, "anything to save") |
| `withoutLocked` | `(fields, locks) → fields` | a NEW row's `#fieldValue[]` without locked columns' values |
| `heldDraft` | `(draft, from, locks, keys=[]) → draft` | each locked key (and each of `keys`) set as `from` holds it |
| `seedWith` | `(seed, row, keys) → row` | the measured seed with `keys`' values taken from `row` |
| `lockedOnce` | `(rows, locks) → rows` | rows logged together: locked values stay only in the first row holding any |

Private: `NO_KEYS`, `isObj`, `lockedSet`. No out-of-scope deps; the locks
come from `fieldPrivacy.privateInputLocks`.

Callers: 11 (`screens/log/LogSheet.jsx`: `heldDraft`, `lockedKeys`,
`seedWith`, `unlockedDefs`, `withoutLocked`; `screens/checkin/WorkoutForm.jsx`:
`heldDraft`, `lockedKeys`, `unlockedDefs`; `hooks/useCheckinFlow.js`:
`lockedOnce`), 12 (`screens/tracker/TrackerFoot.jsx`: `lockedOnce`).

### 1.3 `usePrivateInputLocks.js` (the hooks)

| Export | Signature | Purpose |
|---|---|---|
| `usePrivateInputLocks` (also the default export) | `(tracker, row=null) → { [key]: words }` | `privateInputLocks` with `writable = !!privatePartSpace()` and `loaded = store.partsAt != null \|\| !!row?.part` |
| `usePrivatePartsHold` | `(tracker, entries) → null \| 'loading' \| 'unavailable'` | `privatePartsHold(tracker, entries, usePartsState())` |
| `useRouteHold` | `(tracker, entries) → null \| 'loading' \| 'unavailable'` | `routeHold(tracker, entries, usePartsState())` |

Store reads (02): `privatePartSpace()`, `usePartsState()` (`getPartsState()`
`{ read: partsAt != null, reachable }`), `useTrackers().partsAt`,
`useSpaces()` (re-render on the space state). Callers: 11 (`LogSheet`,
`WorkoutForm`), 12 (`TrackerBody`, `TrackerListRow`, `History`,
`settings/MoreSection`, `boards/WidgetTile`, `useTrackerSettingsPreview`).

### 1.4 `areas.js` (an area's members, its part, its words, templates and first run)

Constants (verbatim in 2.4.1): `AREA_WORDS`, `AREA_PRIVATE_WORDS`.

| Export | Signature | Purpose |
|---|---|---|
| `isAreaFolder` | `(folder, { did=null }) → bool` | a public folder (of `did`'s, when given), never a descriptor (fact 16) |
| `areaFolders` | `(folders, { did=null }) → folders` | the folders that are areas, order kept |
| `areaPath` | `(folder \| uri) → path \| null` | an area's page (its permalink); nil for anything but a public folder |
| `isFolderPartRow` | `(part, { did=null }) → bool` | a well-formed part: in its folder owner's personal space, naming that folder, with its rkey |
| `folderPartOf` | `(parts, folder \| uri) → part \| null` | the well-formed part a list holds for a folder |
| `folderPartUri` | `(partSpace, folder \| uri) → uri \| null` | a part's own URI in the personal space |
| `joinedOrder` | `(folder, part=null) → uri[]` | the area's order (fact 18) |
| `areaMembers` | `(folder, part=null, { trackers=[], challenges=[], privateRead=false }) → { members, order, missing, unavailable, partUnavailable, hasPart }` | the join, each member drawn or set aside (fact 19) |
| `areasWith` | `(uri, folders, parts=[]) → folders` | the areas whose joined order holds `uri` |
| `canJoinArea` | `(tracker, { partSpace=null }) → bool` | may a tracker be a member (fact 24) |
| `areaCandidates` | `(order, { trackers=[], challenges=[], partSpace=null, query='' }) → [{ uri, kind, record, private }]` | what Add offers |
| `splitMembers` | `(order, { partSpace=null }) → { folderMembers, partMembers, part, dropped }` | an edit's order cut in two (fact 20); `part` ∈ put, delete, keep |
| `areaPartGate` | `({ partSpace=null, held=false, read=false }) → 'ready' \| 'loading' \| 'unavailable'` | may a part be written now (fact 21) |
| `folderPartFor` | `(folder \| uri, members, { now=new Date(), prior=null }) → record \| null` | the part record for an order (fact 22) |
| `partsOfGoneFolders` | `(parts, folders, { did=null }) → parts` | the parts whose folder is gone (the whole load's sweep) |
| `areaReading` | `(model) → string` | the head's count, `5 trackers and 1 challenge` |
| `areaPrivateWords` | `(count, reason='unavailable') → string` | `1 private tracker isn’t available here.` and its kin |
| `privateMembersLine` | `(names, { description=false }) → string` | the lock line under the members |
| `privateUnsavedWords` | `(names, reason='unavailable') → string` | a private member refused, in words |
| `existingForPreset` | `(preset, trackers) → tracker \| null` | the live public tracker of the preset's kind and name |
| `templateDraft` | `(template \| id, { trackers=[] }) → rows` | a template's checklist |
| `templateSeedItems` | `(draft, { now=new Date(), system }) → [{ id, substrate, fields }]` | the checked new trackers to make (02's `seedOnboarding` items) |
| `templateFolderMembers` | `(draft, created={}) → uri[]` | the made area's order, the template's |
| `presetIdOfIdea` | `(idea \| id) → presetId \| null` | the catalogue preset a first-run idea stands for |
| `firstRunAreas` | `(kept) → [{ templateId, name, presetIds, ideaIds }]` | the areas first run makes (fact 26) |
| `firstRunAreasLine` | `(areas, { kept=null }) → string` | first run's one line about them |

Private but load-bearing: `isObj`, `hasText` (a string with a
non-whitespace character), `uriOf` (a string, or an object's `uri`), `norm`
(trim, lower-case, collapse whitespace runs to one space), `live` (not
archived), `inSpace` (`space` set or a space-form `uri`), `NUMBER_WORDS`
and `numberWord`, `cap`, `plural`, `listWords`, `dedupe`, `isoOf`,
`publicFolder` (the split of a public folder URI, else null), `ownerOf`,
`inPersonalOf(uri, did)`, `templateOf`, `IDEA_PRESETS`, `isShared` (a
`gen-` preset).

Out-of-scope deps: `trackerService.TRACKER_COLLECTIONS` (`folder`,
`folderPart`), `spaceUri.buildSpaceRecordUri`, `isSpaceUri`,
`parseSpaceUri`, `rkeyOfUri`, `spaceOfUri`, `kinds.substrateOf` (01);
`format.namesWords` (04); `trackers.isSpaceDescriptor`,
`trackers.matchesQuery`, `folders.isChallengeUri`,
`trackerDraft.presetFields`, `onboardingPresets.getPreset` (05);
`permalinks.recordPathForUri`, `permalinks.splitAtUri` (06);
`fieldPrivacy.isPersonalSpaceUri` (this file, 1.1); `areaTemplates`
(1.5).

Who calls it at `ddecb23`:

| Owner spec | JS caller | Names |
|---|---|---|
| 02 | `state/trackerStore.js` | `areaMembers`, `areaPartGate`, `areasWith`, `canJoinArea`, `folderPartFor`, `folderPartOf`, `folderPartUri`, `isAreaFolder`, `joinedOrder`, `partsOfGoneFolders`, `privateUnsavedWords`, `splitMembers`, `templateFolderMembers`, `templateSeedItems` |
| 05 | `utils/boardGroups.js`; `firstRun.js`; `trackerForm.js` | `AREA_WORDS`, `areaMembers`, `areaPrivateWords`, `folderPartOf`, `isAreaFolder`; `areaFolders`, `canJoinArea`; `areaFolders`, `canJoinArea` |
| 11 | `app/nav.js`; `screens/onboarding/FirstRun.jsx` | `areaPath`; `firstRunAreas`, `firstRunAreasLine` |
| 12 | `hooks/useArea.js`; `useCreateTracker.js`; `useTrackerSettings.js`; `screens/area/Area.jsx`; `trackers/FolderTools.jsx`; `trackers/NewArea.jsx`; `trackers/Trackers.jsx` | `AREA_WORDS`, `areaCandidates`, `areaMembers`, `isAreaFolder`, `joinedOrder`; `canJoinArea`; `areasWith`, `canJoinArea`; `AREA_WORDS`, `areaPrivateWords`, `areaReading`, `isAreaFolder`, `privateMembersLine`; `AREA_WORDS`; `AREA_WORDS`, `areaFolders`, `templateDraft` (and `AREA_TEMPLATES`, `getAreaTemplate`); `areaPath` |

`utils/trackers.js` names areas in a comment only. Exported but read at
`ddecb23` only by the bench: `AREA_PRIVATE_WORDS` (its words are the ones
`areaPrivateWords` and the store's refusals print). Read only inside the
file: `existingForPreset` (by `templateDraft`), `presetIdOfIdea` (by
`firstRunAreas`), `isFolderPartRow` (by every part reader). Port them all:
the bench asserts them.

### 1.5 `areaTemplates.js` (the templates)

| Export | Signature | Purpose |
|---|---|---|
| `AREA_TEMPLATES` | `[{ id, name, blurb, presetIds, persona }]`, frozen | 15 persona templates in the personas' order, then the 2 of `EXTRA` (2.5) |
| `getAreaTemplate` | `(id) → template \| null` | a template by id (exact match) |

Private: `AREAS` (each persona id's area `name` and `blurb`), `EXTRA` (the
templates from no persona, P8.7), `freeze`. Out-of-scope dep:
`onboardingPresets.PERSONAS` (05). Callers: 08 (`areas.js`), 12
(`trackers/NewArea.jsx`), and the benches (`check-areas`,
`check-workouts`).

---

## 2. Semantics and gotchas the port must preserve

### 2.1 `fieldPrivacy.js`

#### 2.1.1 The words (verbatim)

| Constant | Value |
|---|---|
| `FIELD_VISIBILITIES` | `['public', 'unlisted', 'private']` (least private first; the lexicon's knownValues, in that order) |
| `FIELD_VISIBILITY_WORDS` | `public` → `Public`; `unlisted` → `Off your profile`; `private` → `A private space` |
| `FIELD_VISIBILITY_READING` | `public` → `public`; `unlisted` → `off your profile`; `private` → `private` |
| `FIELD_PRIVACY_NOTES.private` | `Its name and goal stay in the public record.` |
| `FIELD_PRIVACY_NOTES.unlisted` | `Its values are still in the public record.` |
| `PRIVATE_LOCK_WORDS.unavailable` | `Kept in your private space, which isn’t available here.` |
| `PRIVATE_LOCK_WORDS.loading` | `Kept in your private space, which hasn’t loaded yet.` |
| `ROUTE_HOLD_WORDS.unavailable` | `Routes are kept in your private space, which isn’t available here, so no route is saved.` |
| `ROUTE_HOLD_WORDS.loading` | `Routes are kept in your private space, which hasn’t loaded yet.` |
| `PART_COLLECTION` | `to.atpota.tracker.entryPart` (= `TRACKER_COLLECTIONS.entryPart`) |

The bench asserts every one of the words, notes and lock words carries no em
dash and never says "encrypt". `FIELD_PRIVACY_NOTES.private` is shown beside
a private column together with `SPACE_COPY.notEncrypted` wherever A private
space is offered (05 `trackerForm.js` builds the description
`Kept in your private space. ${FIELD_PRIVACY_NOTES.private}`; 12 draws it).

`metricVisibilityWords`' templates (2.1.11) and nothing else compose these
into sentences here. The store's toast for a private value it could not keep
is 02's (`trackerStore.unsavedPrivateWords`), quoted in 2.1.13 only so the
two specs agree.

#### 2.1.2 A tracker and a column

- `inSpace(t)`: `!!t?.space || isSpaceUri(t?.uri)`. A draft's `space` set to
  anything non-empty counts (05's one-column holder passes `'x'`).
- `trackerVisibility(t)`: `private` in a space; `private` when
  `t.value.visibility === 'space'` (a New tracker draft's UI value); `public`
  only for `'public'`; everything else, absent included, `unlisted`.
- `ownFieldVisibility(f)`: `f?.visibility` when it is exactly `'unlisted'` or
  `'private'`, else `'public'`.
- `columnsOf(t)`: `substrateOf(t)` is `t.substrate ?? t.kind`; when that is
  set and not `'dataset'` → `[]`; else `t.value.fields` filtered to objects
  (`[]` when not an array). So a holder with neither `substrate` nor `kind`
  is read by its fields.
- `columnOf(t, field)`: an object is used AS GIVEN (an editor row that may not
  be in the schema yet); a string with text is looked up by `key` in
  `columnsOf`; anything else → null.
- `fieldVisibility(t, field)`: `private` in a space; else
  `max(ownFieldVisibility(columnOf(t, field)), trackerVisibility(t))` by
  `RANK`. A key with no column reads as the tracker (`ownFieldVisibility(null)`
  is `public`).
- `hasFieldVisibility(t)`: false in a space; any column whose own visibility
  is not `public`.
- `privateFieldKeys(t)`: `[]` in a space; the keys (with text) of columns
  whose own visibility is `private`, in schema order.
- `routeVisibility(t)`: nil when `trackerVisibility(t) == 'private'` (a space,
  or a draft headed for one); else 09 `workout.routesOf(t)` (`'public'`,
  `'private'` or nil: routes off, an unknown setting such as `'friends'`, or
  not a workout; a plain form carrying `routes` reads nil).
- `writesParts(t)`: `hasPrivateColumns(t) || hasPrivateRoutes(t)`. This is
  what a blind part delete and a cascade key on (02); `hasPrivateColumns`
  stays the columns' alone (History, metric tiles and exports read it).

#### 2.1.3 The column control (`visibilityChoicesFor`)

In order, each `{ id, word: FIELD_VISIBILITY_WORDS[id] }`:

1. `t = trackerVisibility(tracker)`; `private` → `[]` (a space or a draft
   headed for one: the control is not offered).
2. `public` only when `t == 'public'`.
3. `unlisted` always.
4. `private` when `spacesWork`; otherwise, when `field` is given and that
   column's OWN visibility is `private`, `private` with `unavailable: true`
   (so a column already private never silently reads public where spaces
   don't work). `field` may be a column or a key.
5. Fewer than two choices → `[]` (an unlisted tracker where spaces don't work
   and the column isn't private).

The value the control shows is `fieldVisibility(tracker, field)`, not the
column's own. `spacesWork` is the caller's (05/12: the space store's
`supported`, as New tracker's Who can see it decides).

#### 2.1.4 Who reads a column

- `fieldShownToOthers(t, f)`: true in a space (a group space has no
  per-column privacy: its members read every column); else own visibility
  is not `private`. An unknown key is shown.
- `fieldOnBroadcast(t, f)`: false in a space; else own visibility is
  `public`. Note OWN, not effective: an unlisted tracker's public column is
  `true` here, because whether the entry reaches a broadcast surface at all
  is the surface's own visibility filter (06).

#### 2.1.5 Splitting a new row (`splitRow`)

`splitFields(t, fields, partKeys)`:

- `list` = `fields` when an array, else `[]`.
- `priv` = `privateFieldKeys(t)`; `held` = `partKeys` (`[]` in a space).
- Both empty → `{ entryFields: list, partFields: [] }` (the same array).
- Else each item, in order: to the part when its `key` is in `priv`, or when
  its `key` is NOT a column of the schema and IS in `held`; otherwise to the
  entry. Non-objects and items without a key go to the entry. Order is kept
  within each side; duplicate keys stay duplicated.

`route` option: when the option is nil (`route == null`: absent or null)
the result has no route keys at all. Otherwise `routeSplit` adds exactly
one of:

| Condition, in order | Result |
|---|---|
| not 09 `route.isRouteShape(route)` (a full track's extra keys included) | `routeDropped: 'invalid'` |
| `trackerVisibility(t) == 'private'` | `routeDropped: 'space'` |
| `routeVisibility(t) == 'public'` and 09 `route.isPublicRoute(route)` | `entryRoute: copy` |
| `routeVisibility(t) == 'public'`, not trimmed | `routeDropped: 'untrimmed'` (never written public) |
| `routeVisibility(t) == 'private'` and `partWritable` | `partRoute: copy` |
| `routeVisibility(t) == 'private'`, not `partWritable` | `routeDropped: 'unavailable'` (no route anywhere; `ROUTE_HOLD_WORDS.unavailable` says so) |
| otherwise (off, not a workout) | `routeDropped: 'off'` |

`copy` is exactly `{ polyline }` or `{ polyline, trimmed }` (`trimmed` kept
when present, even on a part: a trimmed route given to a private tracker
keeps `trimmed: 500` in the part; 09's producer never does that).
`partWritable` is the caller's: the personal space is known on this device
(02 `routeWriteState`).

#### 2.1.6 An edit (`resplitRow`)

Inputs: the tracker, the edited `fields` (undefined when only the note or
the title changed), the row as the store holds it (joined or not),
`writable` (the personal space is known on this device AND the parts were
read whole this session; the store decides).

1. `prior = unjoinRow(row)`; `priorEntry` = `prior.entry.fields` when an
   array, else null; `priorPart` = `prior.part.fields` when an array, else
   null; `holdsRoute` = the part record has a `route` key (any value);
   `keep` = `priorPart ? 'keep' : 'none'`.
2. `fields === undefined` → `{ entryFields: priorEntry ?? undefined,
   partFields: priorPart || [], part: keep }`.
3. `held = partKeysOf(row)`.
4. `writable` → `split = splitRow(t, fields, { partKeys: held })`;
   `part` =
   - `'put'` when `split.partFields` is non-empty;
   - else `'none'` when there was no part;
   - else `'delete'` when the part holds no route;
   - else `'put'` when the part held values (it is re-put with `fields: []`,
     `partFor` keeping its route);
   - else `'keep'` (a part holding only a route already).
   Result `{ split.entryFields, split.partFields, part }`.
5. Not writable → `frozen` = `privateFieldKeys(t)` ∪ `held`. Empty →
   `{ entryFields: list, partFields: priorPart || [], part: keep }`. Else
   `entryFields = bySchema(t, [...list without frozen keys, ...priorEntry's
   items WITH frozen keys])`: a typed value for a frozen key is dropped and the
   stored public value (an old public one) stays; `partFields = priorPart ||
   []`, `part = keep`.

`bySchema(t, fields)`: a stable sort by each item's column index; keys the
schema doesn't name (and non-objects) sort after every column, keeping their
order; no columns → the list as given.

#### 2.1.7 The part record and its URI

- `isPersonalSpaceUri(uri, did)`: `parseSpaceUri(uri)` gives a space (or a
  record in one) of type `to.atpota.tracker.personal` and skey `self`; with
  `did`, its authority must be `did`; without, any authority.
- `partRecordUri(personal, did, rkey)`: null unless
  `isPersonalSpaceUri(personal, did)` and `rkey` has text; else
  `buildSpaceRecordUri(spaceOfUri(personal) || personal, did,
  'to.atpota.tracker.entryPart', rkey)`. A record URI inside the personal
  space works as `personal` (its space is taken).
- `partFor(entry, partFields, { did, trackerUri, now, prior, route })`:
  1. `fields` = `partFields` filtered to objects whose `key` has text (blank
     and missing keys dropped, non-objects dropped).
  2. `r` = when `route` is undefined: `prior.route` if it is a route shape,
     else null; otherwise `route` if it is a route shape, else null. So
     omitted keeps the prior's route, null (or anything invalid) drops it.
  3. No `fields` and no `r` → null (nothing private to keep).
  4. `rkey` = `entry.rkey || rkeyOfUri(entry.uri)`; `entryUri` =
     `entry.uri` when it has text, else `buildAtUri(did, entry, rkey)` when
     both are set, else null; `tracker` = `trackerUri || entry.value.tracker`.
  5. Null when either URI is missing or is a space URI (a part only ever
     names public records).
  6. The record, keys in this order: `$type` (`to.atpota.tracker.entryPart`),
     `entry`, `tracker`, `fields`, `route` (exactly `{ polyline, trimmed? }`,
     only when `r`), `createdAt` (`prior.createdAt`, else `now` as
     `toISOString()`), `updatedAt` (`now`, only when `prior` is given).
  `now` may be a `Date` or an ISO string (`new Date(now)`); a part holding
  only a route has `fields: []` (the lexicon requires the key).
- `isPartRow(part, { did })`, every condition must hold:
  1. `part.value` is an object with a `fields` array;
  2. `value.tracker` and `value.entry` have text and neither is a space URI;
  3. `rkey` = `part.rkey || rkeyOfUri(part.uri)` has text and equals
     `rkeyOfUri(value.entry)`;
  4. with `did`: `value.entry === buildAtUri(did, entry collection, rkey)`;
  5. when `part.uri` parses as a space record, its collection is
     `to.atpota.tracker.entryPart`;
  6. `isPersonalSpaceUri(part.space || parsed(part.uri).spaceUri, did)`.
  A part naming another tracker, or an orphan (no entry with that rkey), is
  well formed: it is simply never joined (2.1.8).

#### 2.1.8 Joining

A joined row is `{ ...entry, value: { ...entry.value, fields: merged },
part: { ...partRow, entryFields } }`, where `partRow` is the part's row as
the store holds it (`{ uri?, cid?, rkey, space, value }`, any stale
`entryFields` removed) and `entryFields` is the entry's own `fields` exactly
as stored, or null when the entry had no `fields` array. The record carries
no marker.

- `publicValueOf(row)`: no `part`, or `value` not an object → `row.value`.
  Else `entryFields` an array → `{ ...value, fields: entryFields }`; else
  `value` without its `fields` key.
- `publicRow(row)`: no `part` → the row itself; else the row without `part`
  and with `value = publicValueOf(row)`.
- `unjoinRow(row)`: `{ entry: publicValueOf(row), part: row.part.value when
  an object, else null }`. `unjoinRow(null)` is `{ entry: undefined, part:
  null }`.
- `partKeysOf(row)`: the `key`s of `row.part.value.fields` items that are
  objects with a STRING key (the empty string included), in order; `[]` when
  there is no such array.
- `joinPart(entry, part, tracker)`:
  1. `base = publicRow(entry)` (so joining a joined row starts again from its
     public value); null `base` → null.
  2. `part.value` not an object, or its `fields` not an array → `base` (a
     malformed part gives back the public row).
  3. `partVals` = the part's `fields` items that are objects with a string
     key.
  4. No `partVals` (a part holding only a route) → `{ ...base, part: {
     ...partRow, entryFields: own } }`: the value is the entry's as it is.
  5. Else `merged` = the entry's items whose key the part doesn't hold
     (non-objects kept), then `partVals`; with `tracker`, `bySchema`
     ordering; without, part values at the end. The part's value wins for a
     key both hold; `publicValueOf` still gives back the entry's own.
  6. NOTHING of the part's `route` goes into `value`.
- `joinEntryParts(entriesByTracker, parts, { did, trackers })`:
  1. Index `parts` that pass `isPartRow(p, { did })` by `value.tracker`, then
     by `rkey || rkeyOfUri(uri)`; a later part for the same tracker and rkey
     replaces an earlier one.
  2. For each tracker URI in the map: no join for a space URI, or for a
     tracker `trackers` lists as in a space. With no part for it and no row
     carrying a `part`, the list is kept as it is.
  3. Else each row: a part with its rkey → `joinPart(row, part, tracker)`;
     no part but the row carries one (stale: `parts` no longer holds it) →
     `publicRow(row)`; else the row.
  4. `parts` is the WHOLE list the owner holds (02 passes the last good list
     when a read held or failed, never `[]`). `trackers` only orders merged
     fields and names trackers in a space.

#### 2.1.9 What each audience reads

- `broadcastFields(t, fields)`: in a space → `[]` (the given array when it
  was already empty); else drop items whose key is a column with OWN
  visibility other than `public`. Keys the schema doesn't name stay (absent
  means public). Non-array → `[]`.
- `broadcastValue(t, row)`: `v = publicValueOf(row)` (never the joined
  value); not an object → `v` as it is (nil for a nil row). `fields` (when an
  array) through `broadcastFields`; `route` deleted when present and not
  `routeOnBroadcast` (`routeVisibility(t) == 'public'` and
  `isPublicRoute(route)`). An old public route stays off the surfaces after
  routes went private or off, as a column made private does.
- `broadcastRows(t, rows)`: each row: no `part` and an unchanged value → the
  row; else the row without `part`, with the broadcast value.
- `viewerFields(t, fields, { owner })`: owner, or a tracker in a space → the
  list; else drop items whose key is a column with OWN visibility `private`
  (an unlisted column is read: it is in the public record).
- `viewerRows(t, rows, { owner })`: owner → the rows. Else per row: `v =
  publicValueOf(row)`; `fields` through `viewerFields` when an array; the
  route dropped unless `routeOnBroadcast`; the row without `part`. A row with
  no part and nothing to drop is returned as it is.

#### 2.1.10 Routes: who reads one

- `routeOf(row)`: the part's `value.route` when it is a route shape; else
  `row.value.route` when a route shape (on a joined row that is the PUBLIC
  entry's own, since joining never copies the part's); else null.
- `routeIsPrivate(row)`: the part's route is a route shape.
- `broadcastRoute(t, row)`: `publicValueOf(row).route` when
  `routeOnBroadcast`, else null. A joined row's private route never reaches
  it.
- `viewerRoute(t, row, { owner })`: owner → `routeOf(row)`; else
  `broadcastRoute`. Someone else's tracker page draws none at all (12); this
  is the rule if one ever does.
- `refusesEntryRoute(t, record, { prior })`: false when `record` is not an
  object or has no `route` key (JS `undefined`); false when `prior` is
  non-null and `JSON.stringify(prior) === JSON.stringify(record.route)` (the
  stored entry's own route, kept by an edit); else `!routeOnBroadcast(t,
  record.route)`. So a public entry gaining a route is refused on private
  routes, routes off, not a workout, a tracker in a space, an unknown
  tracker, an untrimmed route, or `route: null`. Swift compares `prior` and
  the route by `JSONValue` equality (C-172).

#### 2.1.11 Totals, metrics and goals

- `rollupOf(t, r)`: an object is used as given; a key is looked up in
  `t.value.rollups` (objects only).
- `rollupInputs(t, r)`: no rollup → `[]`; parse its `expr` with the allowed
  keys = every column key (`Object.keys(fieldScalesOf(columns))`); a parse
  error, a missing `expr` or an unknown variable → `[]`; else the AST's
  variables in first-appearance order (04 `Rollup.vars`) mapped to their
  columns.
- `inputsFor(t, basis, key, over)`: `field` → `[columnOf(key)]`; `rollup` →
  `rollupInputs(t, key)`; `ratio` → `[columnOf(key), columnOf(over)]`;
  anything else (`count`, `value`, absent) → `[]`. Nulls dropped, each key
  once (first kept), then a stable sort into schema order.
- `metricInputs(t, m)`: `inputsFor(t, m.basis, m.field, m.over)`; not an
  object → `[]`.
- `goalInputs(t, goal)`: `inputsFor(t, goal.basis, goal.key)` (no ratio); the
  default is the tracker's own `value.goal`. An explicit `null` goal is no
  goal (`[]`), not the default.
- `readingOf(t, inputs)`: `inputs` as `{ key, label: labelOf(f), visibility:
  fieldVisibility(t, f) }` (effective); `visibility` = the most private of
  them, or `trackerVisibility(t)` when there are none.
- `rollupVisibility`, `metricVisibility`, `goalVisibility` = `readingOf`
  over the respective inputs.
- `readsOwnPrivate(t, inputs)` = not in a space and some input's OWN
  visibility is `private`. `readsOnlyPublic(t, inputs)` = not in a space and
  every input's own visibility is `public` (true for no inputs).
- `metricReadsPrivate`, `goalReadsPrivate` = `readsOwnPrivate`;
  `metricShownToOthers = !metricReadsPrivate`; `metricOnBroadcast`,
  `goalOnBroadcast` = `readsOnlyPublic`. So a count metric is on broadcast
  for a tracker outside a space, and nothing is on broadcast in a space.

`metricVisibilityWords(t, metric, name)`, in order:

1. `''` when `metric` is not an object, the tracker is in a space, or
   `substrateOf(t) !== 'dataset'` (strict: a holder with no substrate gives
   `''`).
2. `''` when 07 `trackerMetrics.metricProblem(t, metric)` names a problem (a
   broken metric).
3. `who` = `String(name || metric.label || suggestedLabel(t, metric) ||
   '').trim()` (07 `trackerMetrics.suggestedLabel`); empty → `''`.
4. `{ visibility, inputs } = metricVisibility(t, metric)`; `R` =
   `FIELD_VISIBILITY_READING[visibility]`; `names` = `joinWords` of the
   inputs' labels.
5. No inputs: `` `${who} counts rows, which are ${R}` ``.
6. One input: `` `${who} uses ${names}, which is ${R}` ``.
7. Every input at `visibility`: `` `${who} uses ${names}, and ${all} are
   ${R}` `` with `all` = `both` (2), `all three` (3), `all` (4 or more).
8. Otherwise `most` = the labels of the inputs AT `visibility`:
   `` `${who} uses ${names}, and ${joinWords(most)} ${is|are} ${R}, so it is too` ``,
   `is` for one, `are` for more.

The line only describes; nothing here changes a metric.

#### 2.1.12 Challenges and records

- `challengeCountProblem(t, goal)`: null when `goal` is not an object, the
  tracker is in a space (a group challenge reads its members' space), the
  basis is not `field` or `rollup`, or `readsOwnPrivate(t, goalInputs(t,
  goal))` is false. Else `{ code: 'private', key: goal.key, label }` with
  `label` = `labelOf(column)` for a field, `String(rollup.label || key ||
  '').trim()` for a rollup, falling back to `String(key || '')`. An
  off-your-profile column counts (the bench calls it "the owner's open
  question": I-68).
- `canCountForChallenge = !challengeCountProblem`.
- `stripForTemplate(fields)`: not an array, or no object item with a
  `visibility` key (any value, `null` included) → the input as it is; else
  each such item without its `visibility` key, the rest unchanged.
- `cleanFieldPrivacy(substrate, record, { inSpace })`: not an object → as
  given. `keepsOwn = substrate === 'dataset' && !inSpace`. For `fields` and
  then `roundFields`, an object item with a `visibility` key is cleaned
  (the key removed) unless `keepsOwn` and the value is `unlisted` or
  `private`. So a form outside a space keeps `unlisted` and `private` and
  loses `public`, unknown values and `null`; a form in a space, and every
  other substrate, loses the key entirely. It never adds. Unchanged lists,
  and an unchanged record, are returned as given.

#### 2.1.13 Locks and holds, and what the store does with them

- `privateInputLocks(t, { writable, loaded, row })`:
  1. In a space → `{}`.
  2. `keys` = `privateFieldKeys(t)` then `partKeysOf(row)`, each once, in
     that order. None → `{}`.
  3. `words` = `PRIVATE_LOCK_WORDS.unavailable` when not `writable`; else
     `PRIVATE_LOCK_WORDS.loading` when a `row` is given and not `loaded`;
     else `{}`.
  4. `{ [key]: words }` for every key.
  A new row (no `row`) needs only `writable`. A column made public after rows
  were written is still locked on an edit of a row whose part holds it. A
  part holding only a route adds no key, so locks nothing.
- `privatePartsHold(t, entries, { read, reachable })`: null in a space or
  without private columns; null when `read`, or when any entry carries a
  `part` (the snapshot's joined rows); else `'loading'` when `reachable`,
  `'unavailable'` when not. `entries` nil counts as none.
- `routeHold(t, entries, { read, reachable })`: null unless
  `hasPrivateRoutes(t)`; then the same as above.

What the store (02) does with these, cited so the two specs agree (02 owns
every line of it): `addRow`, `editRow`, `deleteRow`, `restoreEntry`,
`setEntryVisibility` and `importWorkouts` route both records through the
outbox; each row write queues the entry op and the part op in one outbox
transaction (`enqueueBatch`), the part keyed to `privatePartSpace()`; the
drain sends a part only after its entry's and its tracker's writes
(`drainOrder`) and a refused entry write decides the live part op
(`partDecision`); enqueue refuses a part bound anywhere but the personal
space, an entry gaining a private value, and a public entry with a route
`refusesEntryRoute` refuses, with the leak words
`A change that would have made private space data public wasn’t saved.`; a
private value the store could not keep is said once as
`` `${names} wasn’t saved: it’s kept in your private space, which hasn’t loaded yet.` ``
or `… which isn’t available here.` (`were`/`they’re` for more than one name);
deleting a row deletes its part only when the store holds it (never blind);
a part whose entry alone is gone is kept, never joined and never deleted,
while deleting a tracker, or a whole load that finds its tracker gone,
deletes the parts naming it; `partsAt` is never persisted.

### 2.2 `rowLocks.js`

`locks` is `privateInputLocks`' answer: `{ [key]: words }`. Every helper
returns its input unchanged when nothing is locked, so a form with no locked
column reads exactly as it did.

- `lockedKeys(locks)`: not a plain object (null, an array, a string) → `[]`;
  else the keys whose value is a non-empty string, in the object's key
  order; none → `[]`.
- `unlockedDefs(defs, locks)`: non-array → `[]`; no locked key, or no def
  with a locked key → `defs`; else `defs` without those. 04's
  `missingRequired` and "is there anything to save" run over the result, so a
  required private column never blocks a row where it can't be written.
- `withoutLocked(fields, locks)`: the same over `#fieldValue[]` by `key`.
- `heldDraft(draft, from, locks, keys = [])`: `d` = `draft` when an object,
  else `{}`; `src` = `from` when an object, else `{}`. For each key in
  `lockedKeys(locks)` ∪ `keys`: when `src` has the key (`k in src`) and
  `d[k] !== src[k]`, set it. Nothing differs → `draft` as given (a non-object
  draft comes back as it was). `from` is the row being edited as a draft
  (read whole), or a blank draft for a new row, so a repeat of the last
  session on a NEW row leaves a locked column empty. `keys` names columns
  that were locked a moment ago and just unlocked, so an edit never saves
  them blank.
- `seedWith(seed, row, keys)`: no `keys` → `seed`; no `seed` → `row ||
  seed`; else a copy of `seed` whose `value.fields` is the seed's items
  whose key is NOT in `keys`, then `row`'s items whose key IS in `keys` (in
  `row`'s order). The cells that just unlocked then read the row as the store
  holds it, so a figure left as it reads keeps its exact stored value (04
  `draftToFields`' `seed`).
- `lockedOnce(rows, locks)`: no locked key → `rows`. Else the first row
  (a `#fieldValue[]`) holding any locked key is kept as it is; every later
  one holding a locked key goes through `withoutLocked`; rows holding none
  are kept. The store, which never writes the locked values to the public
  entry and says so in one toast, then says it once, not once a row. No row
  changed → `rows`.

### 2.3 `usePrivateInputLocks.js`: the two halves

The hooks bind the pure rules to two stores: the space store (is the part
writable here: `privatePartSpace()`) and the tracker store (were the parts
read: `partsAt`, `getPartsState()`). In SwiftUI the binding is Observation
itself: a view that reads an `@Observable` property inside `body` re-renders
when it changes. So:

- **Pure half (TrackerKit, `Util/Privacy/PrivateInputs.swift`, owner 08):**
  `PrivateInputs.locks(_:row:partSpace:partsRead:)` = `privateInputLocks(t,
  writable: partSpace != nil, loaded: partsRead || row?.part != nil, row:
  row)`; `PrivateInputs.partsHold` and `routeHold` = the FieldPrivacy
  functions over a `PartsState`. No store, no clock; asserted by
  `PrivateInputsTests`. The file also declares `PartsState`, `PartsHold`
  and `InputLocks` (C-169).
- **Observing half (TrackerKit, `TrackerStore+Selectors`, owner 02):**
  three selectors beside 02's `goalHeld`, as 00 §3.18's `ownRecords` is a
  store property over 05's pure `OwnRecords.ownRecordsState`:
  `store.privateInputLocks(for:row:)`, `store.privatePartsHold(for:entries:)`
  and `store.routeHold(for:entries:)` (3.4, C-170). Each reads 02's
  `privatePartSpace`, `partsAt` and `partsState`, which observe the space
  store too, and calls the pure half.
- **App side: no file.** The views that called the hooks (11: the log sheet,
  the check-in's workout card; 12: the tracker page body and foot, History,
  a Trackers row, More in settings, a board tile, the settings preview) call
  the selectors from `body`, so Observation re-renders them when the space
  state or `partsAt` changes. A view model that caches the answer must
  recompute it inside `withObservationTracking` on the same properties.
  11's `CheckinFlowEngine` calls `FieldPrivacy.privateInputLocks(t,
  writable: store.privatePartSpace != nil)` directly, as `useCheckinFlow`
  does, then `RowLocks.lockedOnce`.

02's store values the halves read, quoted for completeness (02 owns them):
`privatePartSpace()` is this account's personal space URI, or null without a
DID, where spaces are unsupported, or when the space state's `personal` is
not a bare personal space of this DID. `partsUnreachable(sp)`: status
`unsupported` with a reason, or status `ready`, supported, no `personal` and
no error (a probe still out, or one with no answer, is not a "no").
`getPartsState()` = `{ read: partsAt != null, reachable:
!!privatePartSpace() || !partsUnreachable(spaceState) }`, one frozen object
until either changes.
`routeWriteState(t)`: nil when `routeVisibility(t)` is nil; `public`;
`private` when the part space is known; else `unavailable` when unreachable,
`loading` otherwise.

### 2.4 `areas.js`

#### 2.4.1 The words (verbatim)

`AREA_WORDS` (each a string; the comment is where it lands):

| Key | Words | Where |
|---|---|---|
| `one` | `Area` | a heading, a legend's single, a name's fallback |
| `many` | `Areas` | a legend, a section, the XP line's title |
| `an` | `an area` | in a sentence ("Put it in an area") |
| `noun` | `area` | "the Training area" |
| `nouns` | `areas` | "two areas" |
| `none` | `In no area` | the trackers no area holds, on Trackers grouped by area |
| `newArea` | `New area` | the button that makes one |

`AREA_PRIVATE_WORDS`: `unavailable` → `Its private trackers aren’t available here.`;
`loading` → `Its private trackers haven’t loaded yet.`

The counted and named forms are in 2.4.8. Every apostrophe is U+2019.

#### 2.4.2 Which folders are areas

- `uriOf(x)`: `x` when a string, else `x?.uri`. Every "folder or uri"
  parameter goes through it.
- `publicFolder(uri)`: not `hasText`, or a space URI (01
  `SpaceURI.isSpace`) → null; `p = splitAtUri(uri)` (06: exactly
  `at://<did>/<collection>/<rkey>`, three segments); `p && !p.space &&
  p.collection === 'to.atpota.tracker.folder'` → `p` (`{ did, collection,
  rkey }`), else null. `ownerOf(folder) = publicFolder(uriOf(folder))?.did ||
  null`.
- `isAreaFolder(folder, { did })`: not an object, or
  `isSpaceDescriptor(folder)` (05: `!!folder.space ||
  isSpaceUri(folder.uri)`; `space: ""` is falsy, so it doesn't count) →
  false; `p = publicFolder(folder.uri)`; no `p` → false; `!did || p.did ===
  did`. A folder with no `value` is still an area; a tracker record is not
  (wrong collection).
- `areaFolders(folders, { did })` = `(folders || []).filter(f =>
  isAreaFolder(f, { did }))`, order kept. Without a DID someone else's
  public folder passes too (the store passes its own folders only).
- `areaPath(folder)`: `uri = uriOf(folder)`; `!publicFolder(uri)` → null;
  an object that `isSpaceDescriptor` → null; else 06
  `recordPathForUri(uri)` = `/profile/<did>/to.atpota.tracker.folder/<rkey>`.
  It does not check the owner: someone else's folder has a path too (the
  route opens their profile: 11 and 12).

#### 2.4.3 The part

- `inPersonalOf(uri, did)` = `!!did && isSpaceUri(uri) &&
  isPersonalSpaceUri(spaceOfUri(uri), did)` (1.1's `isPersonalSpaceUri`).
- `isFolderPartRow(part, { did })`, in order, each failing step false:
  1. `v = part?.value` is an object and `Array.isArray(v.members)`;
  2. `f = publicFolder(v.folder)` exists, and `!did || f.did === did`;
  3. `rkey = part.rkey || rkeyOfUri(part.uri)` has text and equals `f.rkey`;
  4. `own = parseSpaceUri(part.uri)`; a `part.uri` that is set but not a
     space URI fails;
  5. `own?.collection`, when set, is `to.atpota.tracker.folderPart`;
  6. `own?.did`, when set, is `f.did` (a part of the folder's owner);
  7. `isPersonalSpaceUri(part.space || own?.spaceUri, f.did)`: the part
     lives in the folder owner's personal space.

  So a part in a group space, in someone else's personal space, under
  another rkey, in the public repo, of another collection, naming a
  descriptor, or whose `members` is not an array, is never a part. A row
  with no `uri` but `rkey` and `space` passes; one whose `uri` is the bare
  personal space URI and whose `rkey` matches passes too (step 4 parses it,
  `own.collection` and `own.did` are null).
- `folderPartOf(parts, folder)`: `uri = uriOf(folder)`; not a public folder
  URI → null; else the FIRST of `parts || []` whose `value.folder === uri`
  and that `isFolderPartRow` (no DID: step 2 checks only the folder), or
  null. A malformed part ahead of a good one is skipped.
- `folderPartUri(partSpace, folder)`: `f = publicFolder(uriOf(folder))`;
  none, or `!isPersonalSpaceUri(partSpace, f.did)` → null; else
  `buildSpaceRecordUri(spaceOfUri(partSpace) || partSpace, f.did,
  'to.atpota.tracker.folderPart', f.rkey)`. A record URI inside the
  personal space works as `partSpace` (its space is taken).
- `folderPartFor(folder, members, { now = new Date(), prior = null })`:
  1. `uri = uriOf(folder)`; `did = publicFolder(uri)?.did`; none → null;
  2. `list = dedupe(members).filter(u => !isSpaceUri(u) ||
     inPersonalOf(u, did))` (public URIs and the owner's personal-space
     ones, first occurrence kept);
  3. no space URI left in `list` → null (fact 22);
  4. `at = isoOf(now)` (`toISOString()`; `now` a Date or anything `new
     Date()` takes);
  5. `{ $type: 'to.atpota.tracker.folderPart', folder: uri, members: list,
     createdAt: hasText(prior?.createdAt) ? prior.createdAt : at, updatedAt:
     at }`, keys in that order. `prior.createdAt` is kept as given (not
     parsed: `"yesterday"` stays).

#### 2.4.4 The join

- `dedupe(list)`: for each item of `list || []`, `u = uriOf(item)`; skip it
  unless `hasText(u)`; first occurrence kept. Items may be URIs or objects
  with a `uri`; `null`, `""` and `"  "` drop.
- `joinedOrder(folder, part = null)`:
  1. `did = ownerOf(folder)`; `listed = dedupe(folder?.value?.members)`;
     `inFolder = new Set(listed)`;
  2. `ok(u) = !isSpaceUri(u) || inPersonalOf(u, did)`;
  3. `p = part` only when `isFolderPartRow(part)` and `part.value.folder ===
     uriOf(folder)`, else null (another folder's part is ignored);
  4. with `p`: for `u` of `dedupe(p.value.members)`, add it when
     `isSpaceUri(u) ? inPersonalOf(u, did) : inFolder.has(u)`;
  5. then for `u` of `listed`, add it when `ok(u)`;
  6. "add" skips a URI already added. Returns the list.

  Folder `[run, water, CH, plan]` with part `[pulse, water, run, CH]` →
  `[pulse, water, run, CH, plan]`. The folder passed as a bare URI has no
  members, so a part's public URIs all drop. A JS gotcha: `members` given
  as a string is iterated character by character (`"x"` → `["x"]`); the
  Swift port reads a non-array as none (C-173).
- `areaMembers(folder, part = null, { trackers = [], challenges = [],
  privateRead = false })`:
  1. `byUri = new Map(trackers with a text uri → [uri, t])`, so of a
     repeated URI the LAST wins (no store list repeats one; Swift builds
     the dictionary with `uniquingKeysWith: { _, last in last }`); `chals`
     the same for challenges;
  2. `hasPart = !!(part && isFolderPartRow(part) && part.value.folder ===
     uriOf(folder))`;
  3. for `uri` of `joinedOrder(folder, hasPart ? part : null)`, with `priv =
     inPersonalOf(uri, did)`:
     - `isChallengeUri(uri) && !priv` → member `{ uri, kind: 'challenge',
       record: chals.get(uri) || null, private: false }`, and `order` takes
       it;
     - else a held tracker `t` → `{ uri, kind: substrateOf(t) === 'project'
       ? 'project' : 'tracker', record: t, private: priv }`, `order` takes
       it;
     - else `priv && !privateRead` → `unavailable` and `order` take it;
     - else `missing` takes it (not in `order`).
  4. returns `{ members, order, missing, unavailable, partUnavailable:
     unavailable.length > 0, hasPart }`.

  Archived trackers are members (the screen folds them). A personal-space
  challenge goes through the tracker branch (not held → `unavailable` or
  `missing`). A legacy folder listing a held personal tracker draws it
  `private: true` with `hasPart` false.
- `areasWith(uri, folders, parts = [])`: not `hasText(uri)` → `[]`; else
  `areaFolders(folders)` (no DID) filtered to those whose
  `joinedOrder(f, folderPartOf(parts, f))` includes `uri`. A
  personal-space tracker is found only through a part.

#### 2.4.5 Adding

- `canJoinArea(tracker, { partSpace = null })`: no text `uri` → false; not
  `inSpace(tracker)` → true; `space = tracker.space || spaceOfUri(tracker.uri)`;
  true only when `partSpace` is set, `isPersonalSpaceUri(partSpace)` (any
  account's: the store passes its own) and `space === (spaceOfUri(partSpace)
  || partSpace)`. A bare `{ uri }` works.
- `areaCandidates(order, { trackers = [], challenges = [], partSpace =
  null, query = '' })`: `inArea = new Set(dedupe(order))`;
  1. each tracker `t`, skipped unless `live(t)` (no truthy
     `value.archivedAt`), not in `inArea`, `canJoinArea(t, { partSpace })`
     and 05 `matchesQuery(t, query)` (every word of the query in the name
     and description, case aside), and skipped when its URI was already
     added: `{ uri, kind: 'project' | 'tracker', record: t, private:
     inSpace(t) }`;
  2. then each challenge `c` with a text `uri`, not a space URI,
     `isChallengeUri`, not in `inArea`, matching the query (its name and
     description), not already added: `{ uri, kind: 'challenge', record: c,
     private: false }`.

  Trackers first in the caller's order, then challenges; the record is the
  caller's object.

#### 2.4.6 Writing

- `splitMembers(order, { partSpace = null })`:
  1. `list = dedupe(order)`;
  2. `space = partSpace && isPersonalSpaceUri(partSpace) ?
     (spaceOfUri(partSpace) || partSpace) : null`;
  3. `folderMembers = list.filter(u => !isSpaceUri(u))`;
  4. `kept = space ? list.filter(u => !isSpaceUri(u) || spaceOfUri(u) ===
     space) : folderMembers`; `dropped = list` minus `kept`, in order;
  5. no `space` → `{ folderMembers, partMembers: null, part: 'keep',
     dropped }`;
  6. else `anyPrivate = kept.length > folderMembers.length` →
     `{ folderMembers, partMembers: anyPrivate ? kept : null, part:
     anyPrivate ? 'put' : 'delete', dropped }`.

  Step 4 compares spaces, not DIDs: a record URI of someone else in THIS
  personal space would be kept (no caller hands one over). Another
  personal space's URIs drop, a group's drop. A bare space URI in the order
  counts as private (`spaceOfUri` of it is itself); no caller hands one
  over.
- `areaPartGate({ partSpace = null, held = false, read = false })`: no
  `partSpace`, or not a personal space URI → `unavailable`; `held || read`
  → `ready`; else `loading`. It does not check the DID (02 passes
  `privatePartSpace()`, always the account's own).
- `partsOfGoneFolders(parts, folders, { did = null })`: `have = new
  Set(folders' text uris)`; `(parts || []).filter(p => isFolderPartRow(p,
  { did }) && !have.has(p.value.folder))`. A malformed part is never swept
  (it is no part).

The store's use, cited for 02 (not this file's to port):
`areaGateFor(folder)` = `areaPartGate({ partSpace: privatePartSpace(),
held: !!folderPartOf(folder), read: folderPartsAt != null })`;
`areaMembersOf(folder, { challenges })` = `areaMembers(current folder,
folderPartOf, { trackers, challenges ?? the store's, privateRead })`;
`areasContaining(uri)` = `areasWith(uri, folders, folderParts)`;
`writeArea` (under `setAreaMembers`, `updateFolder`, `toggleFolderMember`,
`dropFromAreas`) refuses a stranded legacy personal member while the gate
isn't `ready` (`privateUnsavedWords(names, gate)`, `{ ok: false, refused }`),
leaves out (and says) a personal member added while not `ready`, writes the
folder with `splitMembers(...).folderMembers` when they or the details
changed, puts `folderPartFor(cur, partMembers, { prior })` when `put` and
`ready`, deletes a held part on `delete`, and on `keep` updates only the
copy this device holds. `createFolder` and `createArea` filter members with
`canJoinArea` and put a new area's part with its folder; `seedArea` runs
`templateSeedItems` then `createArea` with `templateFolderMembers`; a whole
load sweeps `partsOfGoneFolders` less the parts named in
`_areasDeletedHere`.

#### 2.4.7 The head's reading

`areaReading(model)`: `trackers` = members whose `kind` is `tracker` or
`project`; `challenges` = members of kind `challenge`; `parts` =
`plural(trackers, 'tracker')` when non-zero and `plural(challenges,
'challenge')` when non-zero, joined with ` and `; non-empty → that string;
else `(model?.unavailable || []).length ? '' : 'No trackers yet'`.
`plural(n, one)` = `` `${n} ${n === 1 ? one : one + 's'}` ``. A member of
any other kind counts for nothing. An area whose only members are
unavailable reads `''` (the private words say the rest).

#### 2.4.8 The counted and named words

- `areaPrivateWords(count, reason = 'unavailable')`: `n = max(0,
  floor(Number(count) || 0))`; `n === 0` → `''`; `what = plural(n,
  'private tracker')`; `reason === 'loading'` → `` `${what} ${n === 1 ?
  'hasn’t' : 'haven’t'} loaded yet.` ``; any other reason →
  `` `${what} ${n === 1 ? 'isn’t' : 'aren’t'} available here.` ``.
- `privateMembersLine(names, { description = false })`: `list = (names ||
  []).map(n => String(n || '').trim()).filter(Boolean)`; empty → `''`;
  `` `${namesWords(list)} ${list.length === 1 ? 'is' : 'are'} kept in your
  private space. The area’s ${description ? 'name and description are' :
  'name is'} in the public record.` `` (04 `namesWords`: `A`, `A and B`,
  `A, B and C`, `A, B, C and 2 more`). The screen draws
  `SPACE_COPY.notEncrypted` beside it (12).
- `privateUnsavedWords(names, reason = 'unavailable')`: `list` as above;
  `one = list.length <= 1`; `who = list.length ? namesWords(list) : 'A
  private tracker'`; `why = reason === 'loading' ? 'hasn’t loaded yet' :
  'isn’t available here'`; `` `${who} ${one ? 'wasn’t' : 'weren’t'} saved in
  the area: ${one ? 'it’s' : 'they’re'} kept in your private space, which
  ${why}.` `` (`why` is "the private space", always singular).

#### 2.4.9 Templates

- `templateOf(t)`: a string → `getAreaTemplate(t)`; an object → itself;
  else null.
- `existingForPreset(preset, trackers)`: `name = norm(preset?.name)`,
  `substrate = preset?.substrate || null`; either missing → null; else the
  first tracker that is `live`, not `inSpace`, of that `substrateOf` and
  whose `norm(value.name) === name`, or null. `norm` = `String(s ||
  '').trim().toLowerCase().replace(/\s+/g, ' ')`, so case and spacing
  aside. An archived or space tracker never matches; a list "Harvest 500
  kg" never matches the number preset of that name.
- `templateDraft(template, { trackers = [] })`: for `presetId` of
  `templateOf(template)?.presetIds || []`, skipping an unknown preset
  (05 `getPreset` null) and a repeated id: `existing =
  existingForPreset(preset, trackers)`; the row `{ presetId, name:
  preset.name, substrate: preset.substrate, existing, checked: true,
  description: existing ? `You have ${have}: it joins the area.` : null }`
  where `have = String(existing.value?.name || '').trim() || preset.name`
  (your own name for it, as typed: `You have water: it joins the area.`).
  The `|| preset.name` fallback is unreachable (a tracker with a blank name
  never matches). Rows in the template's order; every row starts checked.
- `templateSeedItems(draft, { now = new Date(), system })`: for each row of
  `draft || []` that is `checked`, has no `existing` and whose `presetId`
  wasn't seen: `preset = getPreset(presetId)`; `fields = preset ?
  presetFields(preset, system ? { now, system } : { now }) : null` (05: the
  fields New tracker and first run write, in the viewer's units system);
  push `{ id: presetId, substrate: preset.substrate, fields }` when
  `fields`. An unchecked row, a row you already have, an unknown preset are
  left out. With `system` absent (New area's `seedArea({ name, draft })`
  passes none at `ddecb23`) `presetFields` takes its own default, 07
  `units.viewerSystem()` (the registry's system, else the device's). The
  Swift signature takes `system` explicitly, and 02's `seedArea` passes
  `unitsViewer.system` when given nil (02's C-126), the same system.
- `templateFolderMembers(draft, created = {})`: `made(id)` reads `created`
  as a `Map` (`get`) or a plain object (`[id]`); for each checked row, `uri
  = row.existing?.uri || made(row.presetId)`; push it when it has text and
  isn't already in. The made area's order is the template's, a tracker you
  had in its preset's place; a row with nothing made is left out.

#### 2.4.10 First run

- `IDEA_PRESETS` (first run's chips that stand for a catalogue preset):
  `idea:water` → `gen-water`, `idea:sleep` → `gen-sleep`, `idea:mood` →
  `gen-mood`, `idea:meditation` → `gen-meditate`, `idea:steps` →
  `gen-steps`, `idea:coffee` → `coffee-cups`. Every other chip
  (`idea:running`, `idea:reading`, …) stands for none.
- `presetIdOfIdea(idea)`: `id` = the string, or `idea?.id`; no text → null;
  `IDEA_PRESETS[id]` when listed; `preset:<pid>` → `pid` when
  `getPreset(pid)`, else null; anything else (`custom:…`, a bare preset id)
  → null.
- `firstRunAreas(kept)`:
  1. `byPreset`: for each kept idea (strings or `{ id }`), `pid =
     presetIdOfIdea(idea)`; the FIRST idea per preset id wins;
  2. for `t` of `AREA_TEMPLATES`: skip one with no `persona` (Running,
     Cycling); `own = t.presetIds.filter(p => !isShared(p) &&
     byPreset.has(p))` (`isShared` = starts with `gen-`); `own.length < 2`
     → skip;
  3. `presetIds = t.presetIds.filter(p => byPreset.has(p))` (shared ones
     join, template order); push `{ templateId: t.id, name: t.name,
     presetIds, ideaIds: presetIds.map(p => byPreset.get(p)) }`.

  A kept shared preset (Sleep) joins every area whose template lists it,
  but never counts toward the two; Essentials alone make no area; one idea
  twice is one.
- `firstRunAreasLine(areas, { kept = null })`:
  1. `list = (areas || []).filter(a => hasText(a?.name))`; empty → `''`;
  2. `inAreas` = the number of distinct ids over `a.ideaIds || a.presetIds
     || []` of every listed area;
  3. `total` = kept as an array → the number of distinct ids (a string, or
     an object's `id`); else `Number(kept) || 0`;
  4. `who = total > inAreas && inAreas > 0 ?
     `${cap(numberWord(inAreas))} of them` : 'They'`;
  5. `` `${who} go in ${numberWord(n)} ${n === 1 ? 'area' : 'areas'}:
     ${listWords(names)}.` `` with `n = list.length` and `names` the trimmed
     names.

  `numberWord(n)` = `['no', 'one', 'two', …, 'ten'][n] || String(n)` (so
  11 and up are digits, and `cap` of a digit is the digit); `listWords` =
  `a`, `a and b`, `a, b and c` (never truncated, unlike `namesWords`).

### 2.5 `areaTemplates.js` (verbatim)

`AREA_TEMPLATES` is built, not listed: `PERSONAS.filter(p =>
AREAS[p.id]).map(p => ({ id: p.id, name: AREAS[p.id].name, blurb:
AREAS[p.id].blurb, presetIds: p.presetIds, persona: p.id }))`, then
`EXTRA.map(t => ({ ...t, persona: null }))`, every object and every
`presetIds` frozen. The 17 rows at `ddecb23` (`presetIds` in order; the
preset names are 05's catalogue, quoted so a test can name them):

| # | `id` | `name` | `blurb` | `persona` | `presetIds` |
|---|---|---|---|---|---|
| 1 | `athlete` | `Training` | `Workouts, runs and recovery` | `athlete` | `athlete-workout`, `athlete-timer`, `athlete-run`, `athlete-strength`, `athlete-rhr`, `gen-sleep`, `athlete-race` |
| 2 | `writer` | `Writing` | `Daily words and drafts` | `writer` | `writer-daily`, `writer-log`, `writer-wpd`, `writer-words`, `writer-draft` |
| 3 | `artist` | `Art` | `Practice and finished work` | `artist` | `artist-sketch`, `artist-hours`, `artist-sketchbook`, `artist-series`, `gen-mood` |
| 4 | `engineer` | `Engineering` | `Shipping and deep work` | `engineer` | `engineer-ship`, `engineer-log`, `engineer-focus-timer`, `engineer-problems`, `engineer-side` |
| 5 | `parent` | `Family` | `Bedtime stories, dinners and outings` | `parent` | `parent-read`, `parent-dinner`, `parent-outings`, `gen-sleep`, `parent-party` |
| 6 | `student` | `Study` | `Sessions, books and a term paper` | `student` | `student-study`, `student-hours`, `student-books`, `student-paper`, `gen-sleep` |
| 7 | `gardener` | `Garden` | `Beds, seedlings and harvest` | `gardener` | `gardener-log`, `gardener-water`, `gardener-seedlings`, `gardener-harvest`, `gardener-beds` |
| 8 | `farmer` | `Farm` | `Land, animals and seasons` | `farmer` | `farmer-chores`, `farmer-harvest`, `farmer-rain`, `farmer-planting`, `gen-water` |
| 9 | `cook` | `Kitchen` | `Home cooking and putting food up` | `cook` | `cook-home`, `cook-recipes`, `cook-grocery`, `cook-preserve`, `gen-water` |
| 10 | `musician` | `Music` | `Practice and recording` | `musician` | `musician-practice`, `musician-timer`, `musician-songs`, `musician-ep` |
| 11 | `reader` | `Reading` | `Books, pages and progress` | `reader` | `reader-daily`, `reader-shelf`, `reader-progress`, `reader-books`, `reader-timer`, `reader-pages` |
| 12 | `cinephile` | `Film and TV` | `Watch logs, ratings and a yearly goal` | `cinephile` | `film-log`, `film-count`, `tv-log`, `gen-mood` |
| 13 | `musiclover` | `Listening` | `Songs, new artists and albums` | `musiclover` | `music-scrobbles`, `music-artists`, `music-albums`, `gen-mood` |
| 14 | `taster` | `Tasting` | `Wine and coffee notes` | `taster` | `wine-journal`, `coffee-cups`, `coffee-log` |
| 15 | `gamer` | `Games` | `Play, scores and backlog` | `gamer` | `games-backlog`, `games-score`, `games-playtime` |
| 16 | `running` | `Running` | `Distance, recovery and race day` | null | `workout-run`, `athlete-rhr`, `gen-sleep`, `athlete-race` |
| 17 | `cycling` | `Cycling` | `Rides, recovery and bike upkeep` | null | `workout-ride`, `athlete-rhr`, `gen-sleep`, `cycling-maintenance` |

Rows 1 to 15 are `AREAS` (name and blurb per persona id) over the
personas' own `presetIds` (05 `OnboardingPresets.personas`, so a persona's
preset change moves its template with it); rows 16 and 17 are `EXTRA`
(P8.7) verbatim. Essentials (`essentials`: `gen-water`, `gen-sleep`,
`gen-mood`, `gen-meditate`, `gen-steps`) is no template. The rules the
bench holds every row to: names unique; every preset exists; a blurb is a
non-empty string with no `&` and no em dash, and repeats no word of its
name longer than two letters other than `and` (spec §7, never restate the
row); no two presets of a template share a kind and a lower-cased name.
`getAreaTemplate(id)` = the first with `t.id === id`, else null (exact:
`Reader`, `essentials`, nil → null).

The preset each id stands for (05's catalogue at `ddecb23`,
`substrate:name`): `athlete-workout` number:Workout, `athlete-timer`
time:Workout timer, `athlete-run` number:Run 100 km this month,
`athlete-strength` dataset:Strength log, `athlete-rhr` number:Resting
heart rate, `gen-sleep` number:Sleep, `athlete-race` project:Race training
plan, `gen-mood` number:Mood, `gen-water` number:Water, `farmer-chores`
number:Morning livestock check, `farmer-harvest` number:Harvest 500 kg,
`farmer-rain` number:Rainfall, `farmer-planting` project:Spring planting,
`reader-daily` number:Read 20 minutes, `reader-shelf` dataset:Bookshelf,
`reader-progress` dataset:Reading progress, `reader-books` number:Read 24
books in a year, `reader-timer` time:Reading time, `reader-pages`
number:Pages per day, `wine-journal` dataset:Wine journal, `coffee-cups`
number:Coffee, `coffee-log` dataset:Coffee log, `workout-run`
dataset:Running (a workout, sport `run`), `workout-ride` dataset:Cycling
(a workout, sport `ride`), `cycling-maintenance` list:Bike maintenance
(input method `composer`). The rest are in 05's catalogue.

---

## 3. Swift mapping

**As built (2026-12-25).** The code blocks below were written before the
files. Where a name, a type or a parameter differs from the Swift file, the
file is right; the differences the build noted are in this spec's log
("As built", at the end). The behaviour in §1 and §2, as corrected there, is
binding on both.

### 3.1 Files

All under `ios/Packages/TrackerKit/Sources/TrackerKit/`. Foundation only.

| Path | Ports | Main types |
|---|---|---|
| `Util/Privacy/FieldPrivacy.swift` | `fieldPrivacy.js` | `FieldPrivacy`, `ColumnRef`, `RollupRef`, `VisibilityChoice`, `RowSplit`, `RouteDropped`, `Resplit`, `PartAction`, `PartRouteChoice`, `UnjoinedRow`, `Reading`, `ReadingInput`, `ChallengeCountProblem` |
| `Util/Privacy/RowLocks.swift` | `rowLocks.js` | `RowLocks` |
| `Util/Privacy/PrivateInputs.swift` | `usePrivateInputLocks.js` (the pure half, 2.3) | `PartsState`, `PartsHold`, `InputLock`, `InputLocks`, `PrivateInputs` |
| `Util/Trackers/Areas.swift` | `areas.js` | `Areas`, `AreaWords`, `AreaMember`, `AreaMemberKind`, `AreaMembers`, `MembersSplit`, `AreaPartGate`, `AreaTemplateRow`, `TemplateSeedItem`, `FirstRunArea` |
| `Model/AreaTemplates.swift` | `constants/areaTemplates.js` | `AreaTemplate`, `AreaTemplates` |

`Areas.swift` sits beside 05's `BoardGroups.swift` and `FolderMembers.swift`
(the folder rules it builds on); `AreaTemplates.swift` beside 05's
`Model/OnboardingPresets.swift`, which it reads. Both basenames are new in
the target.

Types this spec needs from others, all declared by 01's update in this
pass: `RepoRecord.part: JoinedPart?` and `JoinedPart` (C-168 asks 00
§3.3 to list it); `FieldVisibility`, `RouteVisibility`; `FieldDef.visibility`
and `ownVisibility`; `MetricDef`; `RouteValue`; `TrackerCollection.entryPart`.
From 02: `privatePartSpace`, `partsAt`, `partsState`, and the three
selectors of 3.4 (C-170). For areas: 01's `FolderPartValue`,
`RepoRecord.folderPart`, `FolderPartRef`, `TrackerCollection.folderPart`;
05's `TrackerList`, `FolderMembers`, `OnboardingPresets`, `OnboardingPreset`,
`Persona`, `Drafts.presetFields`; 06's `Permalinks`; 04's `JSFormat`; 01's
`UnitSystem` (07 extends it). 02 keeps `AreaPartsState`
(`getAreaPartsState`'s `{ partSpace, read, reachable, privateRead }`) in
its store types and fills `AreaPartGate` from it.

Tests: `Tests/TrackerKitTests/Util/Privacy/` with `FieldPrivacyTests`,
`RowLocksTests`, `PrivateInputsTests` (5.1 to 5.3);
`Tests/TrackerKitTests/Util/Trackers/AreasTests` (5.4) and
`Tests/TrackerKitTests/Model/AreaTemplatesTests` (5.5).

### 3.2 `FieldPrivacy`

Every function takes the tracker as `TrackerRef?` (= `RepoRecord?`). A draft
or a holder that isn't a stored record (05's one-column holder, a New
tracker draft) is a `RepoRecord` with `uri: ""`, `rkey: ""`, the dataset
collection when its substrate is known (else `collection: ""`, which reads
by its fields, fact 3), `space` set to the destination (any non-empty
string counts) and the draft's `value`. `#fieldValue[]` lists are
`[JSONValue]` exactly as stored or typed, so malformed items travel exactly
as in the JS; 04's `draftToFields` returns `[FieldValue]`, which a caller
passes as `.map(\.json)`.

```swift
// Util/Privacy/FieldPrivacy.swift
public enum ColumnRef: Sendable, Hashable, ExpressibleByStringLiteral {
    case key(String)          // looked up in the form's columns
    case column(FieldDef)     // used as given (an editor row)
}
public enum RollupRef: Sendable, Hashable, ExpressibleByStringLiteral {
    case key(String)          // looked up in value["rollups"]
    case rollup(RollupDef)    // used as given
}
public struct VisibilityChoice: Sendable, Hashable {
    public let id: FieldVisibility
    public let word: String
    public let unavailable: Bool              // JS `unavailable: true`, else absent
}
public enum RouteDropped: String, Sendable, Hashable, CaseIterable { case invalid, space, untrimmed, unavailable, off }
public struct RowSplit: Sendable, Hashable {
    public var entryFields: [JSONValue]
    public var partFields: [JSONValue]
    public var entryRoute: RouteValue?        // 01's #route lens over exactly { polyline, trimmed? }
    public var partRoute: RouteValue?
    public var routeDropped: RouteDropped?    // all three nil when no route was given
}
public enum PartAction: String, Sendable, Hashable { case put, delete, keep, noPart = "none" }   // not `none` (Optional clash)
public struct Resplit: Sendable, Hashable {
    public var entryFields: [JSONValue]?      // nil only when `fields` is nil and the entry had none
    public var partFields: [JSONValue]
    public var part: PartAction
}
public enum PartRouteChoice: Sendable, Hashable {
    case keepPrior                // JS `route` omitted: the prior part's route, if any
    case drop                     // JS `route: null`
    case put(JSONValue)           // a route; one that isn't a route shape drops
}
public struct UnjoinedRow: Sendable, Hashable { public var entry: JSONObject?; public var part: JSONObject? }
public struct ReadingInput: Sendable, Hashable { public var key: String; public var label: String; public var visibility: FieldVisibility }
public struct Reading: Sendable, Hashable { public var visibility: FieldVisibility; public var inputs: [ReadingInput] }
public struct ChallengeCountProblem: Sendable, Hashable {
    public var code: String { "private" }
    public let key: String
    public let label: String
}

public enum FieldPrivacy {
    // 2.1.1
    public static let visibilities: [FieldVisibility]                 // [.public, .unlisted, .private]
    public static let visibilityWords: [FieldVisibility: String]
    public static let visibilityReading: [FieldVisibility: String]
    public static let privacyNotes: [FieldVisibility: String]         // .private and .unlisted only
    public static let lockWords: [PartsHold: String]                  // PRIVATE_LOCK_WORDS
    public static let routeHoldWords: [PartsHold: String]             // ROUTE_HOLD_WORDS
    public static let partCollection: String                          // "to.atpota.tracker.entryPart"

    // 2.1.2 to 2.1.4
    public static func inSpace(_ t: TrackerRef?) -> Bool
    public static func trackerVisibility(_ t: TrackerRef?) -> FieldVisibility
    public static func ownFieldVisibility(_ field: FieldDef?) -> FieldVisibility
    public static func fieldVisibility(_ t: TrackerRef?, _ field: ColumnRef?) -> FieldVisibility
    public static func hasFieldVisibility(_ t: TrackerRef?) -> Bool
    public static func privateFieldKeys(_ t: TrackerRef?) -> [String]
    public static func hasPrivateColumns(_ t: TrackerRef?) -> Bool
    public static func routeVisibility(_ t: TrackerRef?) -> RouteVisibility?
    public static func hasPrivateRoutes(_ t: TrackerRef?) -> Bool
    public static func writesParts(_ t: TrackerRef?) -> Bool
    public static func visibilityChoices(_ t: TrackerRef?, spacesWork: Bool = false, field: ColumnRef? = nil) -> [VisibilityChoice]
    public static func fieldShownToOthers(_ t: TrackerRef?, _ field: ColumnRef?) -> Bool
    public static func fieldOnBroadcast(_ t: TrackerRef?, _ field: ColumnRef?) -> Bool

    // 2.1.5 to 2.1.8
    public static func splitRow(_ t: TrackerRef?, _ fields: [JSONValue]?, partKeys: [String]? = nil,
                                route: JSONValue? = nil, partWritable: Bool = true) -> RowSplit   // nil or .null: no route keys
    public static func partKeys(of row: EntryRef?) -> [String]
    public static func resplitRow(_ t: TrackerRef?, _ fields: [JSONValue]?, row: EntryRef?, writable: Bool = false) -> Resplit
    public static func isPersonalSpaceURI(_ uri: String?, did: String? = nil) -> Bool
    public static func partRecordURI(personal: String?, did: String?, rkey: String?) -> String?
    public static func partFor(entry: EntryRef?, partFields: [JSONValue]?, did: String? = nil, trackerURI: String? = nil,
                               now: Date, prior: JSONObject? = nil, route: PartRouteChoice = .keepPrior) -> JSONObject?
    public static func isPartRow(_ part: RepoRecord?, did: String? = nil) -> Bool
    public static func publicValue(of row: EntryRef?) -> JSONObject?
    public static func publicRow(_ row: EntryRef?) -> EntryRef?
    public static func unjoinRow(_ row: EntryRef?) -> UnjoinedRow
    public static func joinPart(_ entry: EntryRef?, _ part: RepoRecord?, tracker: TrackerRef? = nil) -> EntryRef?
    public static func joinEntryParts(_ entriesByTracker: [String: [EntryRef]], parts: [RepoRecord],
                                      did: String? = nil, trackers: [TrackerRef] = []) -> [String: [EntryRef]]

    // 2.1.9, 2.1.10
    public static func broadcastFields(_ t: TrackerRef?, _ fields: [JSONValue]?) -> [JSONValue]
    public static func broadcastValue(_ t: TrackerRef?, _ row: EntryRef?) -> JSONObject?
    public static func broadcastRows(_ t: TrackerRef?, _ rows: [EntryRef]) -> [EntryRef]
    public static func viewerFields(_ t: TrackerRef?, _ fields: [JSONValue]?, owner: Bool = false) -> [JSONValue]
    public static func viewerRows(_ t: TrackerRef?, _ rows: [EntryRef], owner: Bool = false) -> [EntryRef]
    public static func routeOf(_ row: EntryRef?) -> RouteValue?
    public static func routeIsPrivate(_ row: EntryRef?) -> Bool
    public static func broadcastRoute(_ t: TrackerRef?, _ row: EntryRef?) -> RouteValue?
    public static func viewerRoute(_ t: TrackerRef?, _ row: EntryRef?, owner: Bool = false) -> RouteValue?
    public static func refusesEntryRoute(_ t: TrackerRef?, record: JSONObject?, prior: JSONValue? = nil) -> Bool

    // 2.1.11 (a metric is 01's #metric lens; only basis, field, over and label are read, raw)
    public static func rollupInputs(_ t: TrackerRef?, _ rollup: RollupRef?) -> [FieldDef]
    public static func metricInputs(_ t: TrackerRef?, _ metric: MetricDef?) -> [FieldDef]
    public static func goalInputs(_ t: TrackerRef?) -> [FieldDef]                   // the tracker's own goal
    public static func goalInputs(_ t: TrackerRef?, goal: Goal?) -> [FieldDef]      // nil: no goal
    public static func rollupVisibility(_ t: TrackerRef?, _ rollup: RollupRef?) -> Reading
    public static func metricVisibility(_ t: TrackerRef?, _ metric: MetricDef?) -> Reading
    public static func goalVisibility(_ t: TrackerRef?) -> Reading
    public static func goalVisibility(_ t: TrackerRef?, goal: Goal?) -> Reading
    public static func metricReadsPrivate(_ t: TrackerRef?, _ metric: MetricDef?) -> Bool
    public static func goalReadsPrivate(_ t: TrackerRef?) -> Bool
    public static func goalReadsPrivate(_ t: TrackerRef?, goal: Goal?) -> Bool
    public static func metricShownToOthers(_ t: TrackerRef?, _ metric: MetricDef?) -> Bool
    public static func metricOnBroadcast(_ t: TrackerRef?, _ metric: MetricDef?) -> Bool
    public static func goalOnBroadcast(_ t: TrackerRef?) -> Bool
    public static func goalOnBroadcast(_ t: TrackerRef?, goal: Goal?) -> Bool
    public static func metricVisibilityWords(_ t: TrackerRef?, _ metric: MetricDef?, name: String? = nil) -> String

    // 2.1.12, 2.1.13
    public static func challengeCountProblem(_ t: TrackerRef?, goal: Goal?) -> ChallengeCountProblem?
    public static func canCountForChallenge(_ t: TrackerRef?, goal: Goal?) -> Bool
    public static func stripForTemplate(_ fields: [JSONValue]?) -> [JSONValue]?
    public static func cleanFieldPrivacy(substrate: Substrate?, record: JSONObject?, inSpace: Bool = false) -> JSONObject?
    public static func privateInputLocks(_ t: TrackerRef?, writable: Bool = false, loaded: Bool = true, row: EntryRef? = nil) -> InputLocks
    public static func privatePartsHold(_ t: TrackerRef?, entries: [EntryRef]?, state: PartsState = PartsState()) -> PartsHold?
    public static func routeHold(_ t: TrackerRef?, entries: [EntryRef]?, state: PartsState = PartsState()) -> PartsHold?
}
```

Porting notes:

1. **Presence and type tests read `raw`.** Where the JS tests `typeof
   fv.key === 'string'` read `fv.objectValue?["key"]?.stringValue` (the empty
   string counts); where it uses `hasText`, require a string that is not
   empty after 06 `JSText.trim` (JS `String#trim`'s whitespace set, not
   Foundation's); where it tests `x !== undefined` (a `visibility` key, a
   part's `route`, a record's `route`), test the key's presence, so `.null`
   counts. `ownFieldVisibility` is 01's `FieldDef.ownVisibility`
   (`visibility ?? .public`: the open lens enum reads an unknown string as
   nil, so `secret` is public, as in the JS); `nil` field → `.public`.
2. **`trackerVisibility` reads `value["visibility"]` raw** (the UI value
   `space` is not a lexicon value).
3. **Substrate.** `columnsOf` uses `t.substrate` (01's, from the
   collection). A record from an unknown collection has nil and would be
   read by its fields, where the JS (`substrate` set to an unknown string)
   reads no columns; no stored record hits this (every tracker collection is
   known) and a draft with `collection: ""` is the intended holder.
4. **Order.** `JSONObject` is unordered, so the part record's key order
   (2.1.7 step 6) is not observable in Swift (the PDS stores DAG-CBOR with
   sorted keys anyway); tests compare `JSONObject`s by value. Array order is
   kept everywhere: `bySchema` is a stable sort (Swift's `sort` is not
   guaranteed stable: use 01's `Array.stableSorted(by:)`,
   `Model/RecordOrder.swift`).
5. **`InputLocks` is ordered** (3.4) so `lockedKeys` keeps the JS key order
   (private columns in schema order, then the part's keys).
6. **Routes.** What goes in is any `JSONValue` (a writer may hand over a
   full track by mistake: `splitRow` must say `invalid`), validated with 09
   `route.isRouteShape` and `route.isPublicRoute` on the raw value (09 §3.2
   declares them on its `WorkoutRoute`: `isRouteShape(_: JSONValue?)`, with
   a `RouteValue?` overload, and `isPublicRoute(_: RouteValue?)`; pass the
   raw value to the first and 01's lens over the raw object to the second,
   whose `raw` keeps the extra keys); what
   comes out is 01's `RouteValue` lens over a fresh `{ polyline, trimmed? }`
   object (`routeCopy`), never the caller's object with its extra keys.
   A metric is 01's `MetricDef`; this file reads its `basis`, `field`,
   `over` and `label` raw (`basisRaw` and `read`), so an unknown basis has
   no inputs, as in the JS.
7. **`partFor`'s `now`** is formatted as JS `toISOString()` (milliseconds,
   `Z`) through 01's `ISOTime`; a caller holding an ISO string parses it
   with 01's `JSDate.parse(_:cal:)` first, as `new Date(now)` does.
8. **`joinEntryParts` returns an equal dictionary when nothing changed**
   (fact 15); 02 compares before assigning to an `@Observable` property so
   an unchanged join publishes nothing.

### 3.3 `RowLocks`

```swift
// Util/Privacy/RowLocks.swift
public enum RowLocks {
    public static func lockedKeys(_ locks: InputLocks?) -> [String]                 // non-empty words only, in order
    public static func unlockedDefs(_ defs: [FieldDef]?, _ locks: InputLocks?) -> [FieldDef]
    public static func withoutLocked(_ fields: [JSONValue]?, _ locks: InputLocks?) -> [JSONValue]
    public static func heldDraft(_ draft: RowDraft, from: RowDraft?, _ locks: InputLocks?, keys: [String] = []) -> RowDraft
    public static func seedWith(_ seed: EntryRef?, row: EntryRef?, keys: [String]) -> EntryRef?
    public static func lockedOnce(_ rows: [[JSONValue]], _ locks: InputLocks?) -> [[JSONValue]]
}
```

`RowDraft` is 04's `[String: RowDraftValue]` (`.text`, `.flag`), so
`heldDraft`'s "`k in src` and differs" is `src[k] != nil && d[k] !=
src[k]`; the JS's non-object draft case (it returns the draft as given)
has no Swift form. `unlockedDefs` matches `FieldDef.key` (a def with no key
is never locked). `seedWith` writes `value["fields"]` of a copy of `seed`.

### 3.4 `PrivateInputs`

```swift
// Util/Privacy/PrivateInputs.swift
public struct PartsState: Sendable, Hashable {        // 02 getPartsState(); 04/05 goal readers take it too
    public var read: Bool                              // the parts were read whole this session (partsAt != nil)
    public var reachable: Bool                         // they can be read on this device
    public init(read: Bool = false, reachable: Bool = true)
}
public enum PartsHold: String, Sendable, Hashable, CaseIterable { case loading, unavailable }

public struct InputLock: Sendable, Hashable { public var key: String; public var words: String }
public struct InputLocks: Sendable, Hashable {        // JS { [key]: words }, key order kept
    public static let empty: InputLocks
    public private(set) var locks: [InputLock]
    public init(_ locks: [InputLock] = [])             // a repeated key keeps its first place and its last words (Object.fromEntries)
    public subscript(key: String) -> String? { get }
    public var keys: [String] { get }                  // every key, words empty or not
    public var isEmpty: Bool { get }
}

public enum PrivateInputs {
    // Pure half (usePrivateInputLocks's rule over values the caller read)
    public static func locks(_ t: TrackerRef?, row: EntryRef?, partSpace: String?, partsRead: Bool) -> InputLocks
    public static func partsHold(_ t: TrackerRef?, entries: [EntryRef]?, state: PartsState) -> PartsHold?
    public static func routeHold(_ t: TrackerRef?, entries: [EntryRef]?, state: PartsState) -> PartsHold?
}

// TrackerStore+Selectors (owner 02; proposed here, C-170): the observing half (2.3)
public extension TrackerStore {
    func privateInputLocks(for tracker: TrackerRef?, row: EntryRef? = nil) -> InputLocks
        // PrivateInputs.locks(tracker, row: row, partSpace: privatePartSpace, partsRead: partsAt != nil)
    func privatePartsHold(for tracker: TrackerRef?, entries: [EntryRef]?) -> PartsHold?
        // PrivateInputs.partsHold(tracker, entries: entries, state: partsState)
    func routeHold(for tracker: TrackerRef?, entries: [EntryRef]?) -> PartsHold?
        // PrivateInputs.routeHold(tracker, entries: entries, state: partsState)
}
```

`entries` is the caller's list, as the hooks take it (a page passes the
tracker's rows, Your data every tracker's); 02's `goalHeld` defaults it to
`readEntries(for:)`, these do not.

The words for a hold are `FieldPrivacy.lockWords[hold]` (a figure or an
input over private columns) and `FieldPrivacy.routeHoldWords[hold]` (a
route). Where each lands on screen is 11's and 12's.

### 3.5 `Areas`

Folders, parts, trackers and challenges are 00's `RepoRecord` (`FolderRef`,
`FolderPartRef`, `TrackerRef`, `ChallengeRef`). Every member list a
function READS from a record (`value["members"]`) is read raw as
`[JSONValue]`; every list a caller HANDS in (an order, a split, a write) is
`[String]`.

```swift
// Util/Trackers/Areas.swift
public enum AreaWords {                                   // AREA_WORDS (2.4.1)
    public static let one = "Area", many = "Areas", an = "an area", noun = "area",
                      nouns = "areas", none = "In no area", newArea = "New area"
}
public enum AreaMemberKind: String, Sendable, Hashable, CaseIterable { case tracker, project, challenge }
public struct AreaMember: Sendable, Hashable {            // a member drawn, or an Add candidate
    public let uri: String
    public let kind: AreaMemberKind
    public let record: RepoRecord?                         // nil only for a challenge not held here
    public let isPrivate: Bool                             // JS `private`: kept in the owner's personal space
}
public struct AreaMembers: Sendable, Hashable {
    public var members: [AreaMember]
    public var order: [String]                             // members and unavailable slots, in the joined order
    public var missing: [String]
    public var unavailable: [String]
    public var hasPart: Bool
    public var partUnavailable: Bool { !unavailable.isEmpty }
    public static let empty: AreaMembers
}
public struct MembersSplit: Sendable, Hashable {
    public var folderMembers: [String]
    public var partMembers: [String]?                      // nil unless `part == .put`
    public var part: PartAction                            // 08's .put, .delete or .keep; never .noPart
    public var dropped: [String]
}
public enum AreaPartGate: String, Sendable, Hashable, CaseIterable {
    case ready, loading, unavailable
    public var hold: PartsHold? { get }                    // nil for .ready; else the PartsHold of the same name
}
public struct AreaTemplateRow: Sendable, Hashable, Identifiable {   // templateDraft's row
    public var id: String { presetId }
    public let presetId: String
    public let name: String                                // the preset's name
    public let substrate: Substrate
    public let existing: TrackerRef?                       // your tracker that joins in its place
    public var checked: Bool                               // the checklist's one editable field; starts true
    public let description: String?                       // "You have {name}: it joins the area." when existing
}
public struct TemplateSeedItem: Sendable, Hashable {       // 02's seedOnboarding item
    public let id: String                                  // the preset id
    public let substrate: Substrate
    public let fields: JSONObject                          // 05 Drafts.presetFields
}
public struct FirstRunArea: Sendable, Hashable {           // firstRunAreas' row; 05's areaWrites reads it
    public let templateId: String
    public let name: String
    public let presetIds: [String]
    public let ideaIds: [String]
    public init(templateId: String, name: String, presetIds: [String], ideaIds: [String])
}

public enum Areas {
    public static let privateWords: [PartsHold: String]    // AREA_PRIVATE_WORDS

    // 2.4.2 which folders are areas
    public static func isAreaFolder(_ folder: FolderRef?, did: String? = nil) -> Bool
    public static func areaFolders(_ folders: [FolderRef]?, did: String? = nil) -> [FolderRef]
    public static func areaPath(_ folder: FolderRef?) -> String?
    public static func areaPath(uri: String?) -> String?

    // 2.4.3 the part
    public static func isFolderPartRow(_ part: FolderPartRef?, did: String? = nil) -> Bool
    public static func folderPartOf(_ parts: [FolderPartRef]?, _ folder: FolderRef?) -> FolderPartRef?
    public static func folderPartOf(_ parts: [FolderPartRef]?, folderURI: String?) -> FolderPartRef?
    public static func folderPartURI(partSpace: String?, folderURI: String?) -> String?
    public static func folderPartFor(folderURI: String?, members: [String]?, now: Date,
                                     prior: JSONObject? = nil) -> JSONObject?          // prior: the held part's value

    // 2.4.4 the join
    public static func joinedOrder(_ folder: FolderRef?, part: FolderPartRef? = nil) -> [String]
    public static func areaMembers(_ folder: FolderRef?, part: FolderPartRef? = nil, trackers: [TrackerRef] = [],
                                   challenges: [ChallengeRef] = [], privateRead: Bool = false) -> AreaMembers
    public static func areasWith(_ uri: String?, folders: [FolderRef]?, parts: [FolderPartRef] = []) -> [FolderRef]

    // 2.4.5 adding
    public static func canJoinArea(_ tracker: TrackerRef?, partSpace: String? = nil) -> Bool
    public static func canJoinArea(uri: String?, partSpace: String? = nil) -> Bool     // JS canJoinArea({ uri })
    public static func areaCandidates(order: [String], trackers: [TrackerRef] = [], challenges: [ChallengeRef] = [],
                                      partSpace: String? = nil, query: String = "") -> [AreaMember]

    // 2.4.6 writing
    public static func splitMembers(_ order: [String], partSpace: String? = nil) -> MembersSplit
    public static func areaPartGate(partSpace: String?, held: Bool = false, read: Bool = false) -> AreaPartGate
    public static func partsOfGoneFolders(_ parts: [FolderPartRef]?, folders: [FolderRef]?, did: String? = nil) -> [FolderPartRef]

    // 2.4.7, 2.4.8 words
    public static func areaReading(_ model: AreaMembers?) -> String
    public static func areaPrivateWords(_ count: Int, _ hold: PartsHold = .unavailable) -> String
    public static func privateMembersLine(_ names: [String?], description: Bool = false) -> String
    public static func privateUnsavedWords(_ names: [String?], _ hold: PartsHold = .unavailable) -> String

    // 2.4.9 templates
    public static func existingForPreset(name: String?, substrate: Substrate?, trackers: [TrackerRef]) -> TrackerRef?
    public static func existingForPreset(_ preset: OnboardingPreset?, trackers: [TrackerRef]) -> TrackerRef?
    public static func templateDraft(_ template: AreaTemplate?, trackers: [TrackerRef] = []) -> [AreaTemplateRow]
    public static func templateDraft(id: String?, trackers: [TrackerRef] = []) -> [AreaTemplateRow]
    public static func templateSeedItems(_ draft: [AreaTemplateRow], now: Date, system: UnitSystem, cal: JSCalendar) -> [TemplateSeedItem]
    public static func templateFolderMembers(_ draft: [AreaTemplateRow], created: [String: String] = [:]) -> [String]

    // 2.4.10 first run (ideas by id: a caller holding 05's ideas passes `.map(\.id)`)
    public static func presetIdOfIdea(_ ideaID: String?) -> String?
    public static func firstRunAreas(_ keptIdeaIDs: [String]) -> [FirstRunArea]
    public static func firstRunAreasLine(_ areas: [FirstRunArea], kept: [String]? = nil) -> String
    public static func firstRunAreasLine(_ areas: [FirstRunArea], keptCount: Int) -> String
}
```

Porting notes:

1. **Raw reads.** `value["members"]` (a folder's or a part's) is an array
   of `.string` items or `.object`s with a `uri` string (`uriOf`); every
   other item drops, as does a string that is empty after 06
   `JSText.trim`. A `members` that is not an array reads as none
   (C-173; the JS iterates a string's characters).
   `value["folder"]`, a prior part's `createdAt` and a tracker's
   `value["name"]` are read raw as strings. `isFolderPartRow` step 1 still
   requires `members` to be an array (`.array`), so a part with a string
   `members` is no part in both.
2. **Text tests.** `hasText` is non-empty after `JSText.trim`; `space: ""`
   is no space (01's `TrackerRef.spaceURI` already reads `""` as absent;
   05 `TrackerList.isSpaceDescriptor` the same). `live` is
   `!jsTruthy(value["archivedAt"])`. `norm(s)` =
   `JSText.collapseWS(JSText.trim(s).lowercased())` (JS's `\s` is
   JSText's whitespace set; `jsLowerCase` (00 §6.4 pitfall 81: the other side is a name a person typed) matches JS
   `toLowerCase` for every name a preset carries).
3. **The bare-URI forms.** Where the JS takes a folder or its URI
   (`areaPath`, `folderPartOf`, `folderPartUri`, `folderPartFor`), Swift
   has a URI form (a caller holding the record passes `folder.uri`), and
   `areaPath` and `folderPartOf` also a record form, which for `areaPath`
   adds the descriptor test on the record's `space`. `joinedOrder` and
   `areaMembers` take the
   record only: the JS's bare-URI call is the record with an empty value
   (no folder members), which a test builds as `RepoRecord(uri:
   FOLDER_URI, …, value: [:])`.
4. **Order and keys.** Every list keeps the JS order. `folderPartFor`'s
   key order (`$type, folder, members, createdAt, updatedAt`) is not
   observable in a `JSONObject` (2.1's note 4); `now` is formatted with
   01's `ISOTime.string(_:)` (milliseconds, `Z`) and is required (no clock
   read in a util). `areaMembers` builds `byUri` keeping the LAST of a
   repeated URI, `areaCandidates` lists the FIRST, as the JS does.
5. **`PartAction` and holds.** `MembersSplit.part` reuses 3.2's
   `PartAction` (never `.noPart`). The words take 08's `PartsHold`: the
   JS's `'loading'` → `.loading`, any other reason (`'unavailable'`,
   `'ready'`, anything) → `.unavailable`; the store passes
   `gate.hold ?? .unavailable`, 12 passes `partsLoading ? .loading :
   .unavailable`.
6. **JS coercions with no Swift form.** `areaPrivateWords("3")`, `(2.7)`,
   `(NaN)` (the count is an `Int`: `max(0, count)`); `firstRunAreasLine`'s
   `kept` as a numeric string (`keptCount` is an `Int`) or a list of `{ id
   }` objects (pass the ids); an area row with no `ideaIds` (the JS falls
   back to `presetIds`; `FirstRunArea` always has both, so the fallback has
   no Swift form); `created` as a `Map` (a `[String: String]` from preset id
   to the created URI); a template as a hand-made object (an
   `AreaTemplate` value; its init is public for tests). These vectors in
   5.4 are marked "JS only".
7. **Identity becomes equality** (C-171): `areaFolders`,
   `areaMembers` and friends return fresh values; tests assert `==`;
   12's view models compare before publishing.
8. **Words.** `numberWord` (`no`, `one` … `ten`, then digits), `cap` (the
   first character upper-cased: `prefix(1).uppercased() + dropFirst()`),
   `plural`, `listWords` (`a`, `a and b`, `a, b and c`, never truncated)
   are private; `namesWords` is 04's (truncates at three names plus `and N
   more`). Every string is quoted in 2.4.1, 2.4.7, 2.4.8 and 2.4.9 with
   U+2019.
9. **`firstRunAreas` reads `AreaTemplates.all`** (3.6) and 05's
   `OnboardingPresets.preset(_:)`; the `IDEA_PRESETS` table (2.4.10) is a
   private `static let`. 05's `FirstRun.areaWrites` takes
   `[FirstRunArea]` (C-175).

### 3.6 `AreaTemplates`

```swift
// Model/AreaTemplates.swift
public struct AreaTemplate: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let blurb: String
    public let presetIds: [String]
    public let persona: String?                            // the persona's id; nil for Running and Cycling (P8.7)
    public init(id: String, name: String, blurb: String, presetIds: [String], persona: String?)
}
public enum AreaTemplates {
    public static let all: [AreaTemplate]                  // AREA_TEMPLATES: 17 (2.5), personas' order then EXTRA
    public static func template(_ id: String?) -> AreaTemplate?   // getAreaTemplate: exact id, else nil
    static let areas: [String: (name: String, blurb: String)]     // AREAS, internal
    static let extra: [AreaTemplate]                               // EXTRA, internal (persona nil)
}
```

`all` is computed once (a `static let`, so initialisation is lazy and
thread-safe) as `OnboardingPresets.personas.compactMap { p in areas[p.id].map
{ AreaTemplate(id: p.id, name: $0.name, blurb: $0.blurb, presetIds:
p.presetIds, persona: p.id) } } + extra`, so a persona's preset list moves
its template with it, as in the JS. `areas` and `extra` hold 2.5's strings
verbatim. A `let` of value types is the JS's `Object.freeze`. Nothing here
reads a clock, a store or the network.

---

## 4. Port order and dependencies

| Step | Swift files | Depends on (this spec) | Depends on (other specs) |
|---|---|---|---|
| P1 | `FieldPrivacy` vocabulary, 2.1.2 to 2.1.4 | | 01 `FieldVisibility`, `RepoRecord`, `FieldDef`, `SpaceURI`, `Substrate`; 09 `Workout.routesOf` (`workout.routesOf`) |
| P2 | `PrivateInputs` types (`PartsState`, `PartsHold`, `InputLocks`) | | |
| P3 | `FieldPrivacy` split, edit, part record, join (2.1.5 to 2.1.8) | P1 | 01 `RepoRecord.part` / `JoinedPart`, `buildAtUri`, `SpaceURI.buildRecord`, `TrackerCollection.entryPart`, ISO helpers; 09 `WorkoutRoute.isRouteShape`, `WorkoutRoute.isPublicRoute` (`route.js`'s) |
| P4 | `FieldPrivacy` audiences and routes (2.1.9, 2.1.10) | P1, P3 | 09 as P3 |
| P5 | `FieldPrivacy` totals, metrics, goals, words (2.1.11) | P1 | 04 `Rollup.parse`, `Rollup.vars`, `DatasetSchema.rollupAsts`, `DatasetSchema.fieldScales`; 07 `TrackerMetrics.metricProblem`, `.suggestedLabel` (`trackerMetrics.js`'s); 01 `Goal` |
| P6 | `FieldPrivacy` challenges, records, locks, holds (2.1.12, 2.1.13) | P1 to P5 | |
| P7 | `RowLocks` | P2 | 04 `RowDraft` |
| P8 | `PrivateInputs` (the pure half) | P2, P6 | |
| (02) | the three selectors in `TrackerStore+Selectors` | P8 | 02 `privatePartSpace`, `partsAt`, `partsState` |
| P9 | `AreaTemplates` (3.6) | | 05 `OnboardingPresets.personas` |
| P10 | `Areas` vocabulary, folders, part, join, adding, writing (2.4.1 to 2.4.6; `AreaWords`, `AreaMember`, `AreaMembers`, `MembersSplit`, `AreaPartGate`) | P1 (`isPersonalSpaceURI`), P2 (`PartsHold`), P3 (`PartAction`) | 01 `RepoRecord`, `FolderPartValue`, `SpaceURI`, `TrackerCollection.folder` / `.folderPart`, `ISOTime`, `jsTruthy`; 05 `TrackerList.isSpaceDescriptor`, `TrackerList.matchesQuery`, `FolderMembers.isChallengeUri`; 06 `Permalinks.splitAtUri`, `Permalinks.recordPath(forUri:)`, `JSText` |
| P11 | `Areas` words (2.4.7, 2.4.8) | P10 | 04 `JSFormat.namesWords` |
| P12 | `Areas` templates and first run (2.4.9, 2.4.10; `AreaTemplateRow`, `TemplateSeedItem`, `FirstRunArea`) | P9, P10 | 05 `OnboardingPresets.preset(_:)`, `Drafts.presetFields`; 01 `UnitSystem` (07 extends it) |
| (02) | the area selectors and writers (`areaGateFor`, `areaMembersOf`, `areasContaining`, `setAreaMembers`, `createArea`, `seedArea`, the sweep) | P10 to P12 | 02's part store and outbox |

Only `metricVisibilityWords` (in P5) needs 07 (`metricProblem`,
`suggestedLabel`); if 07 lands later, port it last. Readers that need this spec first:
04 (`CheckinFlow`'s privacy sentence, `Project`'s goal hold), 05
(`TrackerForm`, `TrackerPage`, `TrackerPageLog`, `HomeModel`, `BoardTiles`,
`Dashboard`, `ExportData`, `AgentInstructions`), 06 (`FeedItem`,
`FriendsFeed`, `FriendsProfile`, `ShareBoard`, `ShareText`, `Challenge`,
`SpacesView`), 07 (`MetricForm`), 09 (`WorkoutImport`), and 02's row
writers. The selectors come with 02's spaces step.

The areas steps P9 to P12 need 05's `OnboardingPresets`, `TrackerList`,
`FolderMembers` and `Drafts.presetFields` and 06's `Permalinks` first, so
they land after those, not with P1 to P8. Their readers: 02's area
selectors and writers (its spaces step), 05 (`BoardGroups.folderGroups`,
`FirstRun.areaWrites`, `TrackerForm.folderChoices`), 11 (`nav`'s
`openArea`, first run's setup line), 12 (the area page, New area, Trackers
grouped by area, a tracker's area choice) and 21 (an area's members for
App Intents).

---

## 5. Test vectors

All from running the JS (Node 22, `TZ=Europe/London`), with throwaway
scripts that import the repo's modules at `ddecb23` and build fixtures that
mirror `check-private-fields.mjs`'s. The benches themselves were run too:
`check-private-fields` 2938 passed, 0 failed; `check-checkin-flow` 374
passed; `check-spaces` 357 passed (in a scratch copy with `react` and
`esbuild` installed, as its store groups need them).

Fixtures (port as Swift builders in `FieldPrivacyTests`):

- `ME = "did:plc:me"`, `THEM = "did:plc:them"`;
  `PERSONAL = "at://did:plc:me/space/to.atpota.tracker.personal/self"`;
  `GROUP = "at://did:plc:me/space/to.atpota.tracker.group/3kgroup"`.
- `COLS`: `distance` (`Distance`, number, unit `m`, scale 3, dimension
  `distance`), `moving` (`Moving time`, duration, unit `min`, scale 0), `hr`
  (`Heart rate`, number, `bpm`, 0, visibility `private`), `kcal`
  (`Calories`, number, `kcal`, 0, visibility `unlisted`), `note` (`Note`,
  text).
- `ROLLUPS`: `beats` `Beats` `hr * moving`; `pacepart` `Moving per km`
  `moving / distance`; `burn` `Burn` `kcal * 1`.
- `ride`: substrate dataset, uri `at://did:plc:me/to.atpota.tracker.dataset/3kride`,
  value `{ $type: to.atpota.tracker.dataset, name: Ride, inputMethod: form,
  visibility: public, fields: COLS, rollups: ROLLUPS, createdAt:
  2026-10-01T08:00:00Z }`. `unlistedRide`: visibility `unlisted`. `bareRide`:
  no visibility. `spaceRide`: uri
  `at://did:plc:me/space/to.atpota.tracker.group/3kgroup/did:plc:me/to.atpota.tracker.dataset/3ksride`,
  space `GROUP`. `strength`: uri `…/to.atpota.tracker.dataset/3kstr`, name
  `Strength`, fields `exercise` (text), `reps` (number), `weight` (number,
  `g`, scale 1, dimension `mass`), rollup `volume` `reps * weight`. `run`:
  substrate number, uri `…/to.atpota.tracker.number/3krun`, value `{ name:
  Run, visibility: public, inputMethod: value, unit: km, scale: 1 }`.
- `rideFields(n)`: `[{distance, 20000n}, {moving, 60n}, {hr, 140+n},
  {kcal, 500n}, {note, text "Ride n"}]` (`{k, v}` is `{ key, value }`,
  `{k, text t}` is `{ key, text }`).
- `entryRow(t, rkey, fields, extra)`: uri `at://did:plc:me/to.atpota.tracker.entry/<rkey>`,
  cid `cid-<rkey>`, value `{ $type: to.atpota.tracker.entry, tracker: t.uri,
  trackerKind: dataset, date: 2026-11-02, fields, visibility: (t's or
  unlisted), createdAt: 2026-11-02T18:00:00.000Z, ...extra }`.
- `partRow(t, rkey, fields)`: uri `PERSONAL + "/did:plc:me/to.atpota.tracker.entryPart/<rkey>"`,
  cid `pcid-<rkey>`, space `PERSONAL`, value `{ $type:
  to.atpota.tracker.entryPart, entry: at://did:plc:me/to.atpota.tracker.entry/<rkey>,
  tracker: t.uri, fields, createdAt: 2026-11-02T18:00:00.000Z }`.
- `written(t, rkey, fields)`: `entry = entryRow(t, rkey,
  splitRow(t, fields).entryFields)`, `part = partRow(t, rkey, partFields)`
  when there are any. `joined1 = joinPart(written(ride, "3kaaa",
  rideFields(1)))` with `ride`.
- `NOW = 2026-11-03T09:30:00Z`, `LATER = 2026-11-04T18:00:00Z`.
- Workouts: `WCOLS` = `distance` (number, dimension distance, `m`, 3),
  `moving` (`Moving time`, duration, `s`, 0), `hr` (`Average heart rate`,
  number, `bpm`, 0); `HR_PRIVATE` = the same with `hr` private.
  `workout(routes, uri)`: dataset `{ name: Running, inputMethod: form,
  entryMode: workout, sport: run, routes: { visibility: routes } (omitted
  when nil), visibility: public, fields: WCOLS }`. `pubRun` (`3kwpub`,
  public), `privRun` (`3kwrun`, private), `offRun` (`3kwoff`, none),
  `unknownRun` (`3kwunk`, routes `{ visibility: friends }`), `privHrRun`
  (`3kwhr`, private, `HR_PRIVATE`), `pubHrRun` (`3kwph`, public,
  `HR_PRIVATE`), `spaceRun` (a `GROUP` record `3kswrun`, public),
  `routedRide` (`ride` plus `routes: { visibility: public }`, not a workout).
- `LINE = "_p~iF~ps|U_ulLnnqC_mqNvxq`@"` (Google's example, 3 points),
  `LINE2 = "_p~iF~ps|U_ulLnnqC"` (2 points); `PUB = { polyline: LINE,
  trimmed: 500 }` (a public route shape), `PRIV = { polyline: LINE2 }` (a
  route shape, not public). `runFields(n)` = `[{distance, 8541000+n},
  {moving, 2700+n}, {hr, 150+n}]`; `publicRunFields(n)` without `hr`.
  `routePart(t, rkey, fields, route)` = a part row whose value is
  `partFor({rkey}, fields, did: ME, trackerURI: t.uri, now:
  2026-11-02T18:00:00.000Z, route)`.

### 5.1 `FieldPrivacyTests` (from `check-private-fields.mjs` and the scratch harness)

#### 5.1.1 Vocabulary

| Input | Expected |
|---|---|
| `visibilities` | `[public, unlisted, private]` |
| `visibilityWords` | `Public`, `Off your profile`, `A private space` |
| `visibilityReading` | `public`, `off your profile`, `private` |
| `privacyNotes` | 2.1.1 verbatim |
| `lockWords[.unavailable]`, `[.loading]` | 2.1.1 verbatim |
| `routeHoldWords[.unavailable]`, `[.loading]` | 2.1.1 verbatim |
| `partCollection` | `to.atpota.tracker.entryPart` |
| every word, note and lock word | no `—`; no case-insensitive `encrypt` |
| lexicons (with 01's `LexiconFixtureTests`) | dataset `#field.visibility.knownValues` = `visibilities`, no `default`; entryPart `key` = entry `key`; entryPart `fields.items.ref` = `to.atpota.tracker.entry#fieldValue`; the personal declaration's collections include entryPart, the group's don't; challenge's and game's `#field` copies carry no `visibility` |

#### 5.1.2 A tracker and a column

| Input | Expected |
|---|---|
| `trackerVisibility`: `ride`, `unlistedRide`, `bareRide`, `spaceRide` | `public`, `unlisted`, `unlisted`, `private` |
| `trackerVisibility`: draft `{ collection: dataset, value: { visibility: space } }`; draft with `space: PERSONAL`, visibility public; nil | `private`; `private`; `unlisted` |
| `ownFieldVisibility`: no visibility; `public`; `unlisted`; `private`; `secret`; nil | `public`, `public`, `unlisted`, `private`, `public`, `public` |
| `fieldVisibility(ride, k)` for distance, moving, hr, kcal, note | `public`, `public`, `private`, `unlisted`, `public` |
| the same on `unlistedRide` and on `bareRide` | `unlisted`, `unlisted`, `private`, `unlisted`, `unlisted` |
| the same on `spaceRide` | all `private` |
| `fieldVisibility(ride, "gone")`; `(unlistedRide, "gone")`; `(ride, .column({key: draft, visibility: unlisted}))`; `(ride, "")`; `(run, "x")` | `public`; `unlisted`; `unlisted`; `public`; `public` |
| 05's holder (no substrate, one column): public tracker, private column; unlisted tracker, plain column; `space: "x"`, public tracker | `private`; `unlisted`; `private` |
| `hasFieldVisibility`, `privateFieldKeys`, `hasPrivateColumns`: `ride` | `true`, `[hr]`, `true` |
| the same: `strength`, `spaceRide`, `run` | `false`, `[]`, `false` each |
| `{ substrate: game, fields: [{x, private}] }` | `false`, `[]` |
| a holder with no substrate, public, fields `[{a, private}]` | `true`, `[a]` |

#### 5.1.3 The column control

`id` lists; `!` marks `unavailable`.

| Input | Expected |
|---|---|
| `ride`, `spacesWork: true` | `[{public, "Public"}, {unlisted, "Off your profile"}, {private, "A private space"}]`, none unavailable |
| `ride`, `spacesWork: false` (and the default) | `[public, unlisted]` |
| `unlistedRide`, `spacesWork: true` | `[unlisted, private]` |
| `unlistedRide`, `spacesWork: false` | `[]` |
| `spaceRide`, `spacesWork: true`; draft `visibility: space`; holder with `space: "x"` | `[]`; `[]`; `[]` |
| `ride`, `spacesWork: false`, `field: .column(hr)` | `[public, unlisted, private!]` |
| `unlistedRide`, `spacesWork: false`, `field: "hr"` | `[unlisted, private!]` |

#### 5.1.4 Who reads a column

| Input | Expected |
|---|---|
| `fieldShownToOthers`: (ride, kcal), (ride, hr), (spaceRide, hr), (ride, gone) | `true`, `false`, `true`, `true` |
| `fieldOnBroadcast`: (ride, distance), (ride, kcal), (ride, hr), (spaceRide, distance), (unlistedRide, distance) | `true`, `false`, `false`, `false`, `true` |

#### 5.1.5 Splitting a new row

| Input | Expected `entryFields` / `partFields` |
|---|---|
| `splitRow(ride, rideFields(1))` | `[{distance, 20000}, {moving, 60}, {kcal, 500}, {note, text "Ride 1"}]` / `[{hr, 141}]` |
| `splitRow(unlistedRide, rideFields(1))` | the same |
| `splitRow(strength, rideFields(1))`; `splitRow(spaceRide, rideFields(1))` | all five as given / `[]`, each |
| `splitRow(ride, nil)` | `[]` / `[]` |
| `gone` = `ride` without the `hr` column: `splitRow(gone, [{hr, 150}, {distance, 1}], partKeys: [hr])` | `[{distance, 1}]` / `[{hr, 150}]` |
| `splitRow(gone, [{hr, 150}])` | `[{hr, 150}]` / `[]` |
| `splitRow(ride, [{note, text "n"}, {hr, 1}, {distance, 2}, {hr, 3}])` | `[{note, text "n"}, {distance, 2}]` / `[{hr, 1}, {hr, 3}]` |
| `splitRow(spaceRide, [{hr, 1}], partKeys: [hr])` | `[{hr, 1}]` / `[]` |
| `splitRow(ride, [null, {hr, 1}])` | `[null]` / `[{hr, 1}]` |
| any of the above | `entryRoute`, `partRoute`, `routeDropped` all nil (no route given) |

#### 5.1.6 The part record and its URI

`partFor` rows pass `now: NOW` unless stated; `row3kaaa = entryRow(ride,
"3kaaa", [])`.

| Input | Expected |
|---|---|
| `partFor(entry: row3kaaa, partFields: [{hr, 141}])` | `{ $type: to.atpota.tracker.entryPart, entry: at://did:plc:me/to.atpota.tracker.entry/3kaaa, tracker: at://did:plc:me/to.atpota.tracker.dataset/3kride, fields: [{hr, 141}], createdAt: 2026-11-03T09:30:00.000Z }` (the tracker from the entry's value) |
| entry `{ uri: "", rkey: 3kbbb, value: { tracker: ride.uri } }`, `[{hr, 1}]`, `did: ME` | entry `at://did:plc:me/to.atpota.tracker.entry/3kbbb`, fields `[{hr, 1}]`, createdAt `2026-11-03T09:30:00.000Z` |
| the same without `did` | nil |
| `partFields: []`; `[{value: 3}]` (no key) | nil; nil |
| `trackerURI: spaceRide.uri` | nil |
| entry uri `at://did:plc:me/space/to.atpota.tracker.group/3kgroup/did:plc:me/to.atpota.tracker.entry/3kaaa` | nil |
| edit: `[{hr, 150}]`, `now: LATER`, `prior:` the first row's record | `createdAt: 2026-11-03T09:30:00.000Z`, `updatedAt: 2026-11-04T18:00:00.000Z`, fields `[{hr, 150}]` |
| entry with `rkey: ""` and uri `…/to.atpota.tracker.entry/3kccc`, `trackerURI: ride.uri` | entry `at://did:plc:me/to.atpota.tracker.entry/3kccc` |
| `[{hr, 1}, null, "x", {key: "  ", value: 2}, {kcal, 3}]` | fields `[{hr, 1}, {kcal, 3}]` |
| `partRecordURI(personal: PERSONAL, did: ME, rkey: "3kaaa")` | `at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.entryPart/3kaaa` |
| `personal: GROUP`; THEM's personal space; `rkey: ""` | nil each |
| `personal: PERSONAL + "/did:plc:me/to.atpota.tracker.entry/x"` | the same URI as the first row |
| `isPersonalSpaceURI`: (PERSONAL, ME), (PERSONAL), (the part's record URI, ME), (GROUP), (`at://did:plc:me/to.atpota.tracker.entry/x`), (PERSONAL, THEM), (ME's personal type with skey `other`), (nil) | `true, true, true, false, false, false, false, false` |

#### 5.1.7 Joining

`w3 = written(ride, "3kaaa", rideFields(3))`: entry fields `[{distance,
60000}, {moving, 180}, {kcal, 1500}, {note, text "Ride 3"}]`, part fields
`[{hr, 143}]`.

| Input | Expected |
|---|---|
| `joinPart(w3.entry, w3.part, tracker: ride)` | the entry with `value.fields = [{distance, 60000}, {moving, 180}, {hr, 143}, {kcal, 1500}, {note, text "Ride 3"}]`, `part = { uri: w3.part.uri, cid: pcid-3kaaa, rkey: 3kaaa, space: PERSONAL, value: w3.part.value, entryFields: w3.entry's fields }` |
| `publicValue(of: joined)`; `unjoinRow(joined)`; `publicRow(joined)` | exactly `w3.entry.value`; `{ entry: w3.entry.value, part: w3.part.value }`; exactly `w3.entry` |
| `partKeys(of: joined)`; `partKeys(of: w3.entry)` | `[hr]`; `[]` |
| `joinPart(w3.entry, w3.part)` (no tracker): field keys | `[distance, moving, kcal, note, hr]` |
| entry `3kbbb` fields `[{distance, 1}, {hr, 120}]` joined with part `[{hr, 150}]` | fields `[{distance, 1}, {hr, 150}]`; `publicValue` fields `[{distance, 1}, {hr, 120}]` |
| entry `3kccc` with no `fields` key, part `[{hr, 99}]` | fields `[{hr, 99}]`, `part.entryFields` nil; `publicValue` has no `fields` key |
| entry `3kodd` fields `[null, {distance, 1}]`, part `[{hr, 9}]`, `tracker: ride` | fields `[{distance, 1}, {hr, 9}, null]` (the null after the columns) |
| the same, no tracker | fields `[null, {distance, 1}, {hr, 9}]` (the entry's fields less the part's keys, in their order, then the part's) |
| `joinPart(w3.entry, part with fields "nope")` | `w3.entry` |
| `unjoinRow(w3.entry)`; `unjoinRow(nil)` | `{ entry: w3.entry.value, part: nil }`; `{ entry: nil, part: nil }` |
| `joinPart(joined, w3.part, tracker: ride)` | equal to `joined` |
| `partKeys(of:)` a part `[{key: hr}, {key: 5}, null, {key: ""}]` | `[hr, ""]` |

#### 5.1.8 The owner's join and well-formed parts

`a = written(ride, "3kaaa", rideFields(1))`, `b = written(ride, "3kbbb",
rideFields(2))`, `s = written(strength, "3ksss", [{exercise, text Squat},
{reps, 5}])`, `ebt = [ride.uri: [a.entry, b.entry], strength.uri:
[s.entry]]`.

| Input | Expected |
|---|---|
| `joinEntryParts(ebt, parts: [a.part, b.part], did: ME, trackers: [ride, strength])` | ride's rows' fields `[{distance, 20000}, {moving, 60}, {hr, 141}, {kcal, 500}, {note, "Ride 1"}]` and `[{distance, 40000}, {moving, 120}, {hr, 142}, {kcal, 1000}, {note, "Ride 2"}]`; strength's list equal to `ebt`'s |
| `joinEntryParts(ebt, parts: [], did: ME)` | equal to `ebt` |
| the joined map again with `parts: [b.part]` | ride's first row equal to `a.entry` (its stale part dropped) |
| `[ride.uri: [a.entry]]`, `[a.part]`, no trackers: field keys | `[distance, moving, kcal, note, hr]` |
| two parts for `3kaaa` with `hr` 1 then 2 | the row's `hr` is 2 |
| a `spaceRide` list with a part naming `spaceRide.uri` | unchanged |
| `[ride.uri: [a.entry]]`, `[a.part]`, `trackers: [ride with space GROUP]` | unchanged |
| `isPartRow(p, did: ME)` / `isPartRow(p)` for: orphan (`3kzzz`, no entry); a part naming another public tracker | `true/true`; `true/true` |
| entry rkey `3kbbb` on a part keyed `3kaaa`; entry in THEM's repo | `false/false`; `false/true` |
| part in `GROUP`; part in the public repo (`at://did:plc:me/to.atpota.tracker.entryPart/3kaaa`, no space); part URI in PERSONAL but collection `to.atpota.tracker.entry` | `false/false` each |
| `fields: "x"`; `tracker: spaceRide.uri` | `false/false` each |
| `a.part`; `a.part` with `rkey: ""`; `a.part` with `space` nil | `true/true`; `true` (with ME); `true` (with ME) |

#### 5.1.9 An edit

`edited = rideFields(1)` with `hr` 160 and `distance` 21000; `edited2 =
rideFields(1)` with `hr` 190 and `kcal` 1; `madePublic` = `ride` with no
visibility on `hr`; `madePrivate` = `ride` with `distance` private too;
`old = entryRow(ride, "3kold", rideFields(4))` (its `hr` 144 public, written
before the column turned private).

| Input | Expected `entryFields` / `partFields` / `part` |
|---|---|
| `resplitRow(ride, edited, row: joined1, writable: true)` | `[{distance, 21000}, {moving, 60}, {kcal, 500}, {note, "Ride 1"}]` / `[{hr, 160}]` / `put` |
| `edited` without `hr`, writable | the same entry / `[]` / `delete` |
| `rideFields(1)` without `hr` on `a.entry` (no part), writable | `[{distance, 20000}, {moving, 60}, {kcal, 500}, {note, "Ride 1"}]` / `[]` / `none` |
| `fields: nil` on `joined1`, writable | the stored entry fields / `[{hr, 141}]` / `keep` |
| `fields: nil` on `a.entry`; on an entry with no `fields` | the stored fields / `[]` / `none`; nil / `[]` / `none` |
| `madePublic`, `joined1.value.fields`, writable | `[{distance, 20000}, {moving, 60}, {hr, 141}, {kcal, 500}, {note, "Ride 1"}]` / `[]` / `delete` |
| `madePrivate`, `joined1.value.fields`, writable | `[{moving, 60}, {kcal, 500}, {note, "Ride 1"}]` / `[{distance, 20000}, {hr, 141}]` / `put` |
| `edited2` on `joined1`, not writable (and the default) | `[{distance, 20000}, {moving, 60}, {kcal, 1}, {note, "Ride 1"}]` / `[{hr, 141}]` / `keep` |
| `old`, `rideFields(4)` with `hr` 1, not writable | `[{distance, 80000}, {moving, 240}, {hr, 144}, {kcal, 2000}, {note, "Ride 4"}]` / `[]` / `none` |
| `old`, `rideFields(4)` without `hr`, not writable | the same |
| `madePublic`, `edited2`, `joined1`, not writable | `[{distance, 20000}, {moving, 60}, {kcal, 1}, {note, "Ride 1"}]` / `[{hr, 141}]` / `keep` |

#### 5.1.10 What each audience reads

| Input | Expected |
|---|---|
| `broadcastFields(ride, rideFields(1))` | `[{distance, 20000}, {moving, 60}, {note, "Ride 1"}]` |
| `broadcastFields(unlistedRide, rideFields(1))` keys | `[distance, moving, note]` |
| `broadcastFields(spaceRide, rideFields(1))`; `(spaceRide, [])`; `(ride, [{gone, 1}])`; `(ride, nil)` | `[]`; `[]`; `[{gone, 1}]`; `[]` |
| `broadcastValue(ride, joined1)` | `joined1`'s public value with fields `[{distance, 20000}, {moving, 60}, {note, "Ride 1"}]` |
| `broadcastValue(madePublic, joined1)` keys | `[distance, moving, note]` (from the stored public value) |
| `broadcastValue(ride, entryRow(ride, "3kold", rideFields(1)))` keys | `[distance, moving, note]` |
| `broadcastValue(ride, nil)` | nil |
| `broadcastRows(ride, [joined1, entryRow 3kbbb with splitRow(ride, rideFields(2)).entryFields])` | two rows, no `part`, fields `[{distance, 20000}, {moving, 60}, {note, "Ride 1"}]` and `[{distance, 40000}, {moving, 120}, {note, "Ride 2"}]` |
| `viewerFields(ride, rideFields(1))` keys; `owner: true`; `(spaceRide, …)` | `[distance, moving, kcal, note]`; all five; all five |
| `viewerRows(ride, [joined1, entryRow(ride, "3kold", rideFields(1))])` | both without `part`, fields `[{distance, 20000}, {moving, 60}, {kcal, 500}, {note, "Ride 1"}]` |

#### 5.1.11 Totals, metrics and goals

`m(over)` = `{ key: m, label: "", basis: field, field: distance,
aggregation: sum, period: week }` merged with `over`, and every metric below
is an `m(…)`, so it keeps `m`'s keys it doesn't override (`ahr` reads
`basis: field`, `kcalWeek` `aggregation: sum` and `period: week`): `pace` =
`m({ key: pace, label: Pace, basis: ratio, field: moving, over: distance })`;
`ahr` = `m({ key: ahr, label: Average heart rate, field: hr, aggregation:
mean })`; `kcalWeek` = `m({ key: kcal, label: Calories this week, field:
kcal })`; `rides` = `m({ key: rows, label: Rides, basis: count, aggregation:
count })`.

| Input | Expected |
|---|---|
| `rollupInputs(ride, "beats")` keys | `[hr, moving]` (expression order) |
| `rollupInputs(ride, "gone")`; `.rollup({bad, "hr +"})`; `.rollup({u, "hr * zzz"})` | `[]` each |
| `rollupVisibility(ride, "beats")` | `{ private, [{hr, "Heart rate", private}, {moving, "Moving time", public}] }` |
| `rollupVisibility`: (ride, pacepart), (ride, burn), (unlistedRide, pacepart), (spaceRide, pacepart) | `public`, `unlisted`, `unlisted`, `private` |
| `metricInputs` keys: `pace`, `ahr`, `m(basis rollup, field beats)`, `rides`, `m(ratio moving over moving)`, nil | `[distance, moving]`, `[hr]`, `[moving, hr]`, `[]`, `[moving]`, `[]` |
| `metricVisibility(ride, pace)` | `{ public, [{distance, "Distance", public}, {moving, "Moving time", public}] }` |
| `metricVisibility(...).visibility`: (ride, ahr), (ride, ratio kcal over distance), (ride, ratio hr over kcal), (unlistedRide, rides), (unlistedRide, pace) | `private`, `unlisted`, `private`, `unlisted`, `unlisted` |
| `metricVisibility(ride, rides)` | `{ public, [] }` |
| `metricReadsPrivate`: (ride, ahr), (ride, pace), (ride, kcalWeek), (spaceRide, ahr) | `true`, `false`, `false`, `false` |
| `metricShownToOthers`: (ride, pace), (ride, kcalWeek), (ride, ahr), (spaceRide, ahr) | `true`, `true`, `false`, `true` |
| `metricOnBroadcast`: (ride, pace), (ride, kcalWeek), (ride, ahr), (ride, rides), (spaceRide, pace) | `true`, `false`, `false`, `true`, `false` |
| `goalInputs` keys: `{reach, field, hr}`, `{reach, rollup, beats}`, `{streak, count}`, a tracker whose own goal is `{reach, field, kcal}` (default) | `[hr]`, `[moving, hr]`, `[]`, `[kcal]` |
| `goalVisibility(ride, goal: {reach, field, distance})` | `{ public, [{distance, "Distance", public}] }` |
| `goalReadsPrivate`: `{rollup, beats}`, `{field, kcal}` | `true`, `false` |
| `goalOnBroadcast`: (ride, `{field, distance}`), (ride, `{field, kcal}`), (ride, `{count}`), (strength, default), (ride, `goal: nil`), (spaceRide, `{count}`) | `true`, `false`, `true`, `true`, `true`, `false` |

#### 5.1.12 The metric editor's reading line

| Input | Expected |
|---|---|
| (ride, pace) | `Pace uses Distance and Moving time, and both are public` |
| (ride, ahr) | `Average heart rate uses Heart rate, which is private` |
| (ride, kcalWeek) | `Calories this week uses Calories, which is off your profile` |
| (ride, `m(label Beats, basis rollup, field beats)`) | `Beats uses Moving time and Heart rate, and Heart rate is private, so it is too` |
| (ride, `m(label Mix, ratio hr over kcal)`) | `Mix uses Heart rate and Calories, and Heart rate is private, so it is too` |
| (ride, rides) | `Rides counts rows, which are public` |
| (unlistedRide, pace); (unlistedRide, rides) | `Pace uses Distance and Moving time, and both are off your profile`; `Rides counts rows, which are off your profile` |
| ride plus `note2` (`Cadence`, number), rollup `all3` = `distance + moving + note2`, metric `All` on it | `All uses Distance, Moving time and Cadence, and all three are public` |
| plus `c4` (`Power`, number), rollup `all4` = `distance + moving + note2 + c4`, metric `All4` | `All4 uses Distance, Moving time, Cadence and Power, and all are public` |
| ride plus `c4` (`Power`, private), rollup `m3` = `hr + kcal + c4`, metric `M3` | `M3 uses Heart rate, Calories and Power, and Heart rate and Power are private, so it is too` |
| (ride, pace, name: "My pace") | `My pace uses Distance and Moving time, and both are public` |
| (ride, `m()`: no label) | `This week’s distance uses Distance, which is public` (07's suggested label) |
| (ride, `m(field gone)`); (spaceRide, pace); (run, a value metric); (ride, nil); a holder with no substrate | `""` each |

#### 5.1.13 Challenges and records

| Input | Expected |
|---|---|
| `challengeCountProblem(ride, {reach, field, hr})` | `{ private, key: hr, label: "Heart rate" }` |
| `(ride, {reach, rollup, beats})` | `{ private, key: beats, label: "Beats" }` |
| `{field, distance}`, `{field, kcal}`, `{rollup, pacepart}`, `{streak, count}`, (spaceRide, `{field, hr}`), nil goal | nil each |
| a tracker whose `hr` label is `""` and rollup `bb` = `hr * 2` has no label: `{field, hr}`; `{rollup, bb}` | label `hr`; label `bb` |
| `canCountForChallenge`: `{field, hr}`; `{field, distance}` | `false`; `true` |
| `stripForTemplate(COLS)` | `COLS` with no `visibility` key on `hr` and `kcal`, every other key kept |
| `stripForTemplate(nil)`; `([{a, visibility: null}, {b}])` | nil; `[{key: a}, {key: b}]` |
| `cleanFieldPrivacy(substrate: .dataset, record: { name: Ride, fields: COLS + [{x, visibility public}, {y, visibility secret}] })` visibilities | `[–, –, private, unlisted, –, –, –]` (`–`: no key) |
| the same with `inSpace: true` | no column keeps the key |
| `(.game, { roundFields: [{pts, label Points, visibility private}] })` | `{ roundFields: [{ key: pts, label: Points }] }` |
| `(.number, { fields: [{a, visibility unlisted}] })`; `(.dataset, nil)`; `(.dataset, { fields: [{a, visibility: null}] })` | `{ fields: [{key: a}] }`; nil; `{ fields: [{key: a}] }` |

#### 5.1.14 Locks and holds

`U` = `Kept in your private space, which isn’t available here.`, `L` =
`Kept in your private space, which hasn’t loaded yet.` Locks are listed in
order.

| Input | Expected |
|---|---|
| `privateInputLocks(ride, writable: false)` (and the default) | `[hr: U]` |
| `(ride, writable: true)`; `(ride, writable: true, loaded: false)` (no row) | empty; empty |
| `(ride, writable: true, loaded: false, row: a.entry)` | `[hr: L]` |
| `(ride, writable: true, loaded: true, row: joined1)` | empty |
| `(madePublic, writable: false, row: joined1)`; `(madePublic, writable: true, loaded: false, row: joined1)` | `[hr: U]`; `[hr: L]` |
| `(strength, writable: false)`; `(spaceRide, writable: false)` | empty; empty |
| `ride` with `distance` private too, `writable: false`, row joined with a part `[{zz, 1}, {hr, 2}]` | `[distance: U, hr: U, zz: U]` |
| `privatePartsHold(ride, entries: [a.entry])`; `entries: nil` | `loading`; `loading` |
| `(ride, [a.entry], read: true)`; `(ride, [a.entry, joined1])` | nil; nil |
| `(ride, [a.entry], reachable: false)`; `(read: true, reachable: false)` | `unavailable`; nil |
| `strength`, `spaceRide`, nil tracker, each `reachable: false` | nil each |

#### 5.1.15 Routes

| Input | Expected |
|---|---|
| `routeVisibility` / `hasPrivateRoutes` / `writesParts`: `pubRun` | `public` / `false` / `false` |
| `privRun`; `privHrRun` | `private` / `true` / `true`, each |
| `pubHrRun` | `public` / `false` / `true` |
| `offRun`; `unknownRun`; `spaceRun`; `run`; nil | nil / `false` / `false`, each |
| `routedRide`; `ride` | nil / `false` / `true`, each |
| a `pubRun` draft with `visibility: space` | nil |
| `splitRow(pubRun, runFields(1), route: PUB)` | entry all three fields, part `[]`, `entryRoute: PUB` |
| `(pubRun, …, route: PRIV)` | `routeDropped: untrimmed` |
| `(privRun, …, route: PRIV)`; `(privRun, …, route: PUB)` | `partRoute: { polyline: LINE2 }`; `partRoute: { polyline: LINE, trimmed: 500 }` |
| `(privRun, …, route: PRIV, partWritable: false)` | `routeDropped: unavailable` |
| `(offRun, …, PUB)`; `(unknownRun, …, PUB)`; `(run, [], PUB)` | `routeDropped: off` each |
| `(spaceRun, …, PUB)` | `routeDropped: space` |
| `(privHrRun, runFields(1), PRIV)` | entry `[{distance, 8541001}, {moving, 2701}]`, part `[{hr, 151}]`, `partRoute: { polyline: LINE2 }` |
| `(pubHrRun, runFields(1), PUB)` | the same fields, `entryRoute: PUB` |
| `(pubRun, [], route:)` `{ ...PUB, points: [[1, 2]] }`; `{ polyline: "x", trimmed: 500 }`; `"abc"`; `{ ...PUB, start: 1 }` | `routeDropped: invalid` each |
| `(pubRun, [], route: .null)` | no route keys |
| `partFor(entry: {rkey 3kr1}, partFields: [], did: ME, trackerURI: privRun.uri, now: 2026-11-03T09:30:00.000Z, route: .put(PRIV))` | `{ $type, entry: at://did:plc:me/to.atpota.tracker.entry/3kr1, tracker: privRun.uri, fields: [], route: { polyline: LINE2 }, createdAt: 2026-11-03T09:30:00.000Z }` |
| the same with `[{hr, 151}]` and `privHrRun` | fields `[{hr, 151}]`, the route |
| `prior` = that record at 2026-11-02T18:00:00.000Z; edit `[{hr, 160}]`, `now` 2026-11-04T18:00:00.000Z, `.keepPrior` | fields `[{hr, 160}]`, route kept, `createdAt: 2026-11-02T18:00:00.000Z`, `updatedAt: 2026-11-04T18:00:00.000Z` |
| the same with `.drop` | no `route` key |
| the same with `[]` and `.keepPrior` | `fields: []`, route kept |
| `[]` and no prior, `.keepPrior`; `[]`, `.put({ polyline: "x" })` | nil; nil |
| `j1 = joinPart(entryRow(privRun, "3kr1", runFields(1)), routePart(privRun, "3kr1", [], PRIV), tracker: privRun)` | `value` has no `route`, `value.fields` equal to the entry's, `part.entryFields` 3 items, `part.value.route` `{ polyline: LINE2 }` |
| `routeOf(j1)`, `routeIsPrivate(j1)` | `{ polyline: LINE2 }`, `true` |
| `e2 = entryRow(pubRun, "3kp1", publicRunFields(1), extra: { route: PUB })`: `routeOf`, `routeIsPrivate` | `PUB`, `false` |
| an entry with `route: PUB` joined with a part holding `PRIV`: `routeOf` | `{ polyline: LINE2 }` |
| `routeOf(nil)`; `routeOf` a row whose `value.route` is `{ polyline: "x" }` | nil; nil |
| `jh` = `privHrRun` entry `3kh1` with `publicRunFields(1)` joined with a part `[{hr, 151}]` + `PRIV`: `resplitRow(privHrRun, runFields(1) with hr 160, row: jh, writable: true)` | `[{distance, 8541001}, {moving, 2701}]` / `[{hr, 160}]` / `put` |
| `resplitRow(privHrRun, publicRunFields(1), row: jh, writable: true)` | the same entry / `[]` / `put` (the part keeps its route with `fields: []`) |
| `resplitRow(privRun, runFields(2), row: j1, writable: true)`; `writable: false` | `[{distance, 8541002}, {moving, 2702}, {hr, 152}]` / `[]` / `keep`, each |
| `privHrRun` made public on `hr` (`workout(private)` with `WCOLS`), `runFields(1)`, `jh`, writable | `[{distance, 8541001}, {moving, 2701}, {hr, 151}]` / `[]` / `put` |
| `broadcastRoute(pubRun, e2)` | `PUB` |
| `broadcastRoute`: `privRun` entry with `route: PUB` (an old public route); `offRun` the same; `pubRun` entry with `route: PRIV`; `(privRun, j1)`; `spaceRun` entry with `PUB` | nil each |
| `viewerRoute(privRun, j1, owner: true)`; `owner: false` | `{ polyline: LINE2 }`; nil |
| `broadcastValue(privRun, entry with publicRunFields and route PUB)` has `route` | `false` |
| `broadcastValue(pubRun, e2).route` | `PUB` |
| `broadcastRows(offRun, [entry with route PUB])` row has `route` | `false` |
| `broadcastRows(pubRun, [e2])` | `[e2]` (equal), route `PUB` |
| `viewerRows(privHrRun, [jh])` | one row, no `part`, field keys `[distance, moving]`, no `route` |
| `refusesEntryRoute`: (pubRun, `{route: PUB}`), (pubRun, `{route: PRIV}`), (privRun, `{route: PUB}`) | `false`, `true`, `true` |
| (privRun, `{route: PUB}`, prior: PUB) | `false` |
| (privRun, `{route: PUB}`, prior: `{ trimmed: 500, polyline: LINE }`) | JS `true` (stringify order); **Swift `false`** (C-172) |
| (offRun, `{route: PUB}`), (spaceRun, …), (ride, …), (nil tracker, …) | `true` each |
| (privRun, `{fields: []}`), (privRun, nil record), (pubRun, `{route: null}`) | `false`, `false`, `true` |
| `routeHold(privRun, [entry 3kr1])`; `read: true`; `reachable: false`; `[j1]` | `loading`; nil; `unavailable`; nil |
| `routeHold`: `pubRun`, `offRun`, `spaceRun` (`reachable: false`) | nil each |
| `privatePartsHold(privRun, [entry], reachable: false)`; `privatePartsHold(privHrRun, [], reachable: false)` | nil (no private column); `unavailable` |
| `privateInputLocks(privRun, writable: false, row: j1)`; no row; `partKeys(of: j1)` | empty; empty; `[]` |

### 5.2 `RowLocksTests` (from `check-checkin-flow.mjs`'s rowLocks group and the scratch harness)

`U` as in 5.1.14; `off = [hr: U]`; `defs = [distance, moving, hr, kcal]`
(keys only).

| Input | Expected |
|---|---|
| `lockedKeys(off)`; `[hr: U, kcal: ""]`; `[moving: U, hr: U]`; empty; nil | `[hr]`; `[hr]`; `[moving, hr]`; `[]`; `[]` |
| `unlockedDefs(defs, off)` keys | `[distance, moving, kcal]` |
| `unlockedDefs(defs, [gone: U])`; `(defs, .empty)`; `(nil, off)` | `defs`; `defs`; `[]` |
| `withoutLocked([{distance, 24100}, {moving, 61}, {hr, 151}, {kcal, 540}], off)` | `[{distance, 24100}, {moving, 61}, {kcal, 540}]` |
| `withoutLocked(x, .empty)`; `(nil, off)` | `x`; `[]` |
| `held = [distance: "24.1", moving: "61", hr: "148", kcal: "512"]`, `blank` all `""`: `heldDraft(held, from: blank, off)` | `[distance: "24.1", moving: "61", hr: "", kcal: "512"]` (Same again on a new row) |
| `heldDraft(held with hr "99", from: held, off)` | `hr` `"148"` (a locked input shows what is held) |
| `heldDraft(held, from: held, off)` | `held` |
| `heldDraft(held with hr "", from: held, .empty, keys: [hr])` | `hr` `"148"` (a column that just unlocked) |
| `heldDraft(held, from: [distance: "1"], off)` | `held` (the source doesn't name `hr`) |
| `heldDraft([rest: .flag(true)], from: [rest: .flag(false)], [rest: U])` | `[rest: .flag(false)]` |
| `heldDraft([:], from: [hr: "1"], off)` | `[hr: "1"]` |
| `seed` = row `a` fields `[{distance, 1}, {moving, 2}]`; `row` = the same plus `{hr, 148}` and a part: `seedWith(seed, row: row, keys: [hr])` | `seed` with fields `[{distance, 1}, {moving, 2}, {hr, 148}]` (rkey and tracker kept; `seed` untouched) |
| `seedWith(seed, row: row, keys: [])`; `(nil, row: row, keys: [hr])`; `(nil, row: nil, keys: [hr])` | `seed`; `row`; nil |
| `seedWith(seed, row: fields [{hr, 9}, {moving, 99}], keys: [moving, hr])` | fields `[{distance, 1}, {hr, 9}, {moving, 99}]` (the row's order) |
| `lockedOnce([[{distance, 1}, {hr, 140}], [{distance, 2}], [{distance, 3}, {hr, 150}, {kcal, 400}]], off)` | `[[{distance, 1}, {hr, 140}], [{distance, 2}], [{distance, 3}, {kcal, 400}]]` |
| `lockedOnce([[{distance, 1}], [{kcal, 4}]], off)`; `([[{hr, 1}], [{distance, 2}]], off)`; `([], off)` | unchanged; unchanged; `[]` |
| bench, with 04's dataset helpers: `missingRequired(defs, draft)` with a required private `hr` and a blank `hr` | `[hr]`; over `unlockedDefs(defs, off)`: `[]` |
| bench: `draftToFields(unlockedDefs(defs, off), draft with hr "151")` keys | `[distance, moving, kcal]`; a draft whose only value is the locked one gives `[]` |
| bench, a workout with `moving` and `hr` private, `writable: false` | locks `[moving: U, hr: U]`; `unlockedDefs` keys `[distance, elevation]`; 04/09 `movingError` over them with `moving: "5:75"` is `""`; a new run logs `[{distance, 10200000}]` only; Same again on a new run leaves `moving` `""` |

### 5.3 `PrivateInputsTests`

#### 5.3.1 The pure half (scratch harness)

`PrivateInputs.locks(t, row:, partSpace:, partsRead:)`:

| Input | Expected |
|---|---|
| `ride`, row nil, `partSpace: PERSONAL`, `partsRead: false` | empty (a new row needs only the space) |
| `ride`, `a.entry` (no part), PERSONAL, `false` | `[hr: L]` |
| `ride`, `joined1` (from the snapshot), PERSONAL, `false` | empty (`row.part` counts as loaded) |
| `ride`, `a.entry`, PERSONAL, `true` | empty |
| `ride`, row nil, `partSpace: nil`, `true` | `[hr: U]` |
| `strength`, nil, nil, `false`; `spaceRide`, nil, nil, `false` | empty; empty |
| `PartsState()` | `read: false, reachable: true` |
| `partsHold` / `routeHold` | 5.1.14 and 5.1.15's rows through a `PartsState` |

#### 5.3.2 Store cross-checks (02's suites; from `check-spaces.mjs`)

Not this spec's tests: the outcomes 02's `EntryWriterTests`, `DrainLoadTests`
and `SpaceStoreTests` must reproduce with this spec's functions underneath.
`RIDE` there has `km` (public), `hr` (private), `kcal` (unlisted).

- The space declarations: the personal space's collections include
  `to.atpota.tracker.entryPart` and, right after it,
  `to.atpota.tracker.folderPart`; a group space's include neither.
- A space bundle reads `entryPart` once, from the personal space only, as
  rows `[uri, rkey, space, value.fields]` =
  `[PERSONAL/did/to.atpota.tracker.entryPart/r1, r1, PERSONAL, [{hr, 150}]]`;
  never from a group space; a failed read is named in `failed` and gives no
  parts, never read as none.
- A load joins each part by rkey: `r1`'s fields `[{km, 100}, {hr, 150},
  {kcal, 300}]`, `part.entryFields` `[{km, 100}, {kcal, 300}]`; a row with no
  part has no `part` key; an orphan part (its entry gone) joins nothing and
  is kept; the snapshot keeps the parts and the joined rows, never
  `partsAt`; a cold start paints the joined rows with `partsAt` nil.
- `addRow`: two ops, the entry (fields `[km, kcal]`, public) then the part
  in PERSONAL with the same rkey and the record `{ $type, entry, tracker:
  RIDE, fields: [{hr, 160}], createdAt: <the entry's createdAt> }`; sent in
  that order; returns `{ ok, rkey }`. A form with no private column: one op,
  record keys exactly `$type, tracker, trackerKind, date, fields,
  visibility, createdAt`.
- A note-only edit of a joined row: one op (the entry, fields `[km, kcal]`,
  the note), the part kept. A changed private value: the entry and the part
  again (`createdAt` kept, `updatedAt` stamped). An edit keeping the private
  values: the entry only. An edit leaving no private value: the entry put
  and the part deleted. A row gaining a private value gets a part without
  `updatedAt`. A row written before its column turned private: the edit
  moves the value to the part.
- `setEntryVisibility`: the stored public record, the part untouched.
  `deleteRow`: the entry and its part deleted. `restoreEntry`: the entry,
  then the part. Deleting a tracker deletes its parts (an orphan's too).
- A part put anywhere but the personal space, and a part op with no space at
  drain: refused, `A change that would have made private space data public wasn’t saved.`
- A tracker in a space never splits: one entry in the space, `hr` in it.
- Parts not read this session: an edit moves nothing private; a typed
  private value is said once, `Heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet.`;
  a delete leaves the part (an Undo, then a whole load, joins it).
- Spaces off: the entry without `hr`, no part,
  `Heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.`;
  a row whose only value is private: `{ ok: false }`, nothing queued.
- An import where the part can't be written: both rows without a route and
  without the private column, `routes: 'unavailable'`, said once:
  `Average heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.`
- The route backstop at enqueue (`refusesEntryRoute`): a public entry with a
  route is refused on private routes, routes off, an unknown tracker, an
  untrimmed route, one trimmed by less than 500 m, or a private route; a
  trimmed one passes; the stored entry's own route passes, another does not.
- `getPartsState`: parts unread `{ read: false, reachable: true }`; spaces
  off `{ read: false, reachable: false }`; one object until it changes.

### 5.4 `AreasTests` (from `check-areas.mjs` and the scratch harness)

All from `check-areas.mjs` (322 passed, 0 failed) and two throwaway scripts
(`v1` folders to the sweep, `v2` words, templates and first run) whose
fixtures mirror the bench's. Fixtures (port as Swift builders in
`AreasTests`):

- `ME`, `THEM`, `PERSONAL`, `GROUP` as in 5's fixtures;
  `THEIR_PERSONAL = "at://did:plc:them/space/to.atpota.tracker.personal/self"`.
  `NOW = 2026-11-03T09:30:00Z`, `LATER = 2026-11-04T18:00:00Z`.
- `pub(c, rkey, did = ME) = "at://<did>/<c>/<rkey>"`.
  `tracker(substrate, rkey, name, extra)`: uri `pub(<collection>, rkey)`,
  `space` nil, value `{ name, ...extra }`. `spaced(space, substrate, rkey,
  name)`: uri `<space>/did:plc:me/<collection>/<rkey>`, `space` set.
- `run` = tracker(number, `3krun`, `Run`, description `Morning miles`);
  `water` (number, `3kwater`, `Water`); `plan` (project, `3kplan`, `Race
  plan`); `old` (number, `3kold`, `Old shoes`, `archivedAt:
  2026-10-01T00:00:00Z`); `gone` = `pub(number, 3kgone)` (no record);
  `pulse` = spaced(PERSONAL, number, `3kpulse`, `Resting pulse`), uri
  `at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/3kpulse`;
  `vo2` = spaced(PERSONAL, number, `3kvo2`, `VO2 max`); `crew` =
  spaced(GROUP, number, `3kcrew`, `Crew km`). `TRACKERS = [run, water,
  plan, old, pulse, vo2, crew]`.
- `CH = pub(challenge, 3kch)` (record `{ name: Easy rides }`, the one in
  `CHALLENGES`); `JOINED = pub(challenge, 3kx, THEM)` (not held);
  `GROUP_CH = <GROUP>/did:plc:me/to.atpota.tracker.challenge/3kgch`.
- `FOLDER_URI = at://did:plc:me/to.atpota.tracker.folder/3kfold`;
  `folder(members)`: uri `FOLDER_URI`, rkey `3kfold`, value `{ $type:
  to.atpota.tracker.folder, name: Running, visibility: unlisted, members,
  createdAt: NOW }`. `partRow(members, folderUri = FOLDER_URI, rkey =
  3kfold, space = PERSONAL, did = ME)`: uri `<space>/<did>/to.atpota.tracker.folderPart/<rkey>`,
  `space`, value `{ $type: to.atpota.tracker.folderPart, folder: folderUri,
  members, createdAt: NOW, updatedAt: NOW }`. `descriptor`: uri
  `<GROUP>/did:plc:me/to.atpota.tracker.folder/3kdesc`, `space: GROUP`,
  value `{ name: Crew, members: [] }`. `f` below is `folder([run])` unless
  given; `p` is `partRow(...)` of the case.
- In the tables a fixture's name stands for its URI where a URI is meant.

#### 5.4.1 Vocabulary

| Input | Expected |
|---|---|
| `AreaWords` | `one` `Area`, `many` `Areas`, `an` `an area`, `noun` `area`, `nouns` `areas`, `none` `In no area`, `newArea` `New area` |
| `Areas.privateWords` | `.unavailable` `Its private trackers aren’t available here.`; `.loading` `Its private trackers haven’t loaded yet.` |

#### 5.4.2 Which folders are areas

| Input | Expected |
|---|---|
| `isAreaFolder(f)`; `(f, did: ME)`; `(f, did: THEM)` | true; true; false |
| `isAreaFolder(descriptor)`; `f` with `space: GROUP`; a folder record in PERSONAL; `run` | false each |
| nil (JS `null`, `{}`, a string, an array: false) | false |
| `f` with `space: ""` | true |
| uri `FOLDER_URI + "/x"` (an extra segment) | false |
| a record with `uri: FOLDER_URI` and an empty value | true |
| `areaFolders([f, descriptor, THEM's folder 3kt], did: ME)` | `[FOLDER_URI]` |
| the same without a DID | `[FOLDER_URI, at://did:plc:them/to.atpota.tracker.folder/3kt]` |
| `areaFolders(nil)` | `[]` |
| `areaPath(f)`; `areaPath(uri: FOLDER_URI)` | `/profile/did:plc:me/to.atpota.tracker.folder/3kfold` (both) |
| `areaPath(descriptor)`; `(uri: descriptor.uri)`; `f` with `space: GROUP`; `(uri: run)`; `(uri: nil)` | nil each |
| `areaPath(uri: THEM's folder 3kt)` | `/profile/did:plc:them/to.atpota.tracker.folder/3kt` |

#### 5.4.3 The part row, its lookup and its URI

`p = partRow([])` (uri `at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.folderPart/3kfold`):

| Input | Expected |
|---|---|
| `isFolderPartRow(p)`; `(p, did: ME)`; `(p, did: THEM)` | true; true; false |
| `p` built in GROUP; in THEIR_PERSONAL (uri by ME); in THEIR_PERSONAL with `did: THEM` | false each |
| rkey `3kother`; uri `pub(folderPart, 3kfold)` with `space` nil or PERSONAL; uri of collection `entryPart` | false each |
| naming `descriptor.uri`; `members: "x"` | false; false |
| no uri, `rkey 3kfold`, `space PERSONAL` | true |
| no uri, no rkey, `space PERSONAL` | false |
| the uri alone (no rkey, no space) | true |
| uri `<PERSONAL>/did:plc:them/…folderPart/3kfold` | false |
| `uri: PERSONAL` (the bare space), rkey `3kfold` | true (an edge, 2.4.3) |
| a PERSONAL record uri with `space: GROUP` | false |
| THEM's folder `3kfold` with its part in THEIR_PERSONAL by THEM | true |
| value nil; nil | false; false |
| `folderPartOf([another folder's part, p], f)` | `p` |
| `folderPartOf([another folder's part], f)`; `([p], descriptor)`; `(nil, f)` | nil each |
| `folderPartOf([p], folderURI: FOLDER_URI)` | `p` |
| `folderPartOf([p with space GROUP, p], f)` | `p` (the malformed one skipped) |
| `folderPartURI(partSpace: PERSONAL, folderURI: FOLDER_URI)` | `at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.folderPart/3kfold` |
| the same with `partSpace` a record URI inside PERSONAL | the same URI |
| `partSpace` GROUP; THEIR_PERSONAL; nil; folder `descriptor.uri`; folder `run` | nil each |

#### 5.4.4 The join's order

`f = folder([run, water, CH, plan])`, `p = partRow([pulse, water, run, CH])`:

| Input | Expected |
|---|---|
| `joinedOrder(f, part: p)` | `[pulse, water, run, CH, plan]` |
| `joinedOrder(f)`; with another folder's part | `[run, water, CH, plan]` (both) |
| `folder([water])`, `partRow([run, pulse, water])` | `[pulse, water]` (run left the folder, so it stays out) |
| `folder([run])`, `partRow([crew, pulse, GROUP_CH, run])` | `[pulse, run]` |
| `folder([run, run])`, `partRow([pulse, pulse])` | `[pulse, run]` |
| `folder([run, <THEIR_PERSONAL record>])` | `[run]` |
| legacy `folder([run, pulse])`, no part | `[run, pulse]` |
| legacy `folder([run, pulse, water])`, `partRow([water, run])` | `[water, run, pulse]` |
| `folder([run, crew, GROUP_CH])` | `[run]` |
| `folder([run, "", null, "  ", { uri: water }])` | `[run, water]` |
| `members: "x"` | Swift `[]` (C-173); JS `["x"]` |
| `descriptor` listing `[run]`, with `p` | `[run]` |
| a record with `uri: FOLDER_URI` and no value, with `partRow([pulse])` | `[pulse]` |
| nil, nil | `[]` |
| `folder([run])` with `partRow([pulse, run])` re-built in GROUP | `[run]` |

#### 5.4.5 The join's members

Bench case: `f = folder([run, gone, JOINED, old, CH, plan, water])`,
`p = partRow([vo2, run, pulse, gone, JOINED])`, `trackers: TRACKERS`,
`challenges: [CH's record]`:

| Input | Expected |
|---|---|
| `privateRead: true`: `members` as `[uri, kind, isPrivate, record name]` | `[vo2, tracker, true, VO2 max]`, `[run, tracker, false, Run]`, `[pulse, tracker, true, Resting pulse]`, `[JOINED, challenge, false, nil]`, `[old, tracker, false, Old shoes]`, `[CH, challenge, false, Easy rides]`, `[plan, project, false, Race plan]`, `[water, tracker, false, Water]` |
| its `order` | `[vo2, run, pulse, JOINED, old, CH, plan, water]` |
| `missing`; `unavailable`; `partUnavailable`; `hasPart` | `[gone]`; `[]`; false; true |
| the same with `privateRead: false` | the same (every private member is held) |
| `folder([run])`, `partRow([<PERSONAL>/…number/3kdel, run])`, `privateRead: true` | `missing` `[3kdel's uri]` |
| `folder([run])`, `partRow([pulse, run, vo2])`, `trackers: [run]` (blind) | `members` `[run]`; `unavailable` `[pulse, vo2]`; `order` `[pulse, run, vo2]`; `partUnavailable` true; `missing` `[]` |
| `folder([run])`, `partRow([pulse, run])`, `trackers: [run, pulse]`, not read | `[[pulse, true], [run, false]]` |
| `folder([water, run])`, no part | members `[water, run]`; `hasPart` false; `partUnavailable` false |
| `folder([])`; a nil folder | `AreaMembers.empty` (all lists empty, both flags false) |
| `folder([run, pub(dashboard, 3kdash)])`, `partRow([<PERSONAL>/…challenge/3kpch, run])`, not read | members `[[run, tracker]]`; `order` `[3kpch, run]`; `missing` `[3kdash]`; `unavailable` `[3kpch]` |
| the same, `privateRead: true` | `missing` `[3kpch, 3kdash]`; `unavailable` `[]` |
| legacy `folder([run, pulse])`, no part, `trackers: [run]` | members `[[run, false]]`; `order` `[run, pulse]`; `unavailable` `[pulse]`; `hasPart` false; `partUnavailable` true |
| `trackers` holding one with `uri: ""` and `run`, `folder([run])` | members `[run]` |
| `folder([crew, run])` | `order` `[run]` |

#### 5.4.6 Which areas hold a tracker

`a = folder([run])`, `b` = `folder([water])` at `pub(folder, 3kb)`,
`parts = [partRow([pulse, run])]`:

| Input | Expected |
|---|---|
| `areasWith(run, folders: [a, b, descriptor], parts:)` | `[a]` |
| `areasWith(pulse, [a, b], parts)`; with `parts: []` | `[a]`; `[]` |
| `areasWith(crew, [a, b, descriptor], parts)` | `[]` |
| `areasWith(water, [a, b])` | `[b]` |
| `areasWith("", [a])` | `[]` |
| `areasWith(run, [THEM's folder 3kt listing run])` | `[THEM's folder]` (no DID filter) |

#### 5.4.7 Joining and what Add offers

| Input | Expected |
|---|---|
| `canJoinArea(run)`; with `partSpace: PERSONAL` | true; true |
| `canJoinArea(pulse)`; with PERSONAL | false; true |
| `canJoinArea(crew, partSpace: PERSONAL)`; with GROUP | false; false |
| `canJoinArea(uri: pulse, partSpace: PERSONAL)`; `(uri: crew, …)` | true; false |
| `canJoinArea(pulse, partSpace: THEIR_PERSONAL)` | false |
| `canJoinArea(pulse, partSpace: <a record URI in PERSONAL>)` | true |
| `canJoinArea(uri: <THEIR_PERSONAL>/did:plc:them/…number/z, partSpace: THEIR_PERSONAL)` | true (the store passes only its own) |
| `canJoinArea(uri: "")`; nil | false; false |
| `run` with `space: PERSONAL`, `partSpace: PERSONAL`; `run` with `space: GROUP` | true; false |

`opts` = `trackers: TRACKERS`, `challenges: [CH's record, { uri: GROUP_CH,
name: Crew ride }, { uri: JOINED, name: Hill month }]`; rows are `[uri,
kind, isPrivate]`:

| Input | Expected |
|---|---|
| `areaCandidates(order: [water], opts)` | `[run, tracker, false]`, `[plan, project, false]`, `[CH, challenge, false]`, `[JOINED, challenge, false]` |
| the same with `partSpace: PERSONAL` | `[run…]`, `[plan…]`, `[pulse, tracker, true]`, `[vo2, tracker, true]`, `[CH…]`, `[JOINED…]` |
| with `partSpace: GROUP` | as with none |
| `order: []`, `query: "miles"` | `[run, tracker, false]` (its description) |
| `query: "rides"` | `[CH, challenge, false]` |
| PERSONAL, `query: "pulse"` | `[pulse, tracker, true]` |
| PERSONAL, `query: "RACE PLAN"`; `"plan race"` | `[plan, project, false]` (both) |
| no trackers, no challenges | `[]` |
| `trackers: [run, run, water]` | `[run]`, `[water]` (listed once) |
| a "challenge" whose URI is not a challenge collection | `[]` |
| `areaCandidates(order: [], trackers: [run])[0].record` | `== run` |

#### 5.4.8 The split

`order = [pulse, run, CH, vo2, water]`:

| Input | Expected `folderMembers`; `partMembers`; `part`; `dropped` |
|---|---|
| `splitMembers(order, partSpace: PERSONAL)` | `[run, CH, water]`; `[pulse, run, CH, vo2, water]`; `.put`; `[]` |
| `splitMembers([run, CH], partSpace: PERSONAL)` | `[run, CH]`; nil; `.delete`; `[]` |
| `splitMembers(order)` (no part space) | `[run, CH, water]`; nil; `.keep`; `[pulse, vo2]` |
| `splitMembers(order, partSpace: GROUP)` | as with none |
| `[crew, run, GROUP_CH]`, PERSONAL | `[run]`; nil; `.delete`; `[crew, GROUP_CH]` |
| `[run, run, "", pulse]` (JS also `null`), PERSONAL | `partMembers` `[run, pulse]` |
| `[]`, PERSONAL; `[]`, none | `[]`; nil; `.delete`; `[]` / `[]`; nil; `.keep`; `[]` |
| `[run, <THEIR_PERSONAL>/…/z, pulse]`, PERSONAL | `[run]`; `[run, pulse]`; `.put`; `[their record]` |
| `[run, pulse]`, `partSpace` a record URI in PERSONAL | `partMembers` `[run, pulse]`; `.put` |
| `[run, pulse]`, `partSpace: THEIR_PERSONAL` | `[run]`; nil; `.delete`; `[pulse]` (no DID check: the store passes its own) |
| `[run, PERSONAL]` (the bare space URI), PERSONAL | `[run]`; `[run, PERSONAL]`; `.put`; `[]` (an edge no caller hits) |

#### 5.4.9 The gate

| Input | Expected |
|---|---|
| `areaPartGate(partSpace: PERSONAL, held: true)`; `(PERSONAL, read: true)` | `.ready`; `.ready` |
| `(PERSONAL)` | `.loading` |
| `(nil, held: true, read: true)`; `(GROUP, read: true)` | `.unavailable`; `.unavailable` |
| `(THEIR_PERSONAL, read: true)` | `.ready` (no DID check) |
| `.ready.hold`; `.loading.hold`; `.unavailable.hold` | nil; `.loading`; `.unavailable` |

#### 5.4.10 The part record and the sweep

| Input | Expected |
|---|---|
| `folderPartFor(folderURI: FOLDER_URI, members: [pulse, run, crew, CH, pulse], now: NOW)` | `{ $type: to.atpota.tracker.folderPart, folder: FOLDER_URI, members: [pulse, run, CH], createdAt: 2026-11-03T09:30:00.000Z, updatedAt: 2026-11-03T09:30:00.000Z }` |
| then `members: [run, pulse], now: LATER, prior:` that record | `members [run, pulse]`, `createdAt 2026-11-03T09:30:00.000Z`, `updatedAt 2026-11-04T18:00:00.000Z` |
| `members: [run, CH]` | nil (no private member) |
| folder `descriptor.uri`, `[pulse]` | nil |
| `[<THEIR_PERSONAL>/did:plc:them/…number/3kz]` | nil |
| `now` parsed from the string `2026-11-03T09:30:00Z` (JS takes the string) | `createdAt 2026-11-03T09:30:00.000Z` |
| `[pulse]`, `prior` `{ createdAt: "" }`, `now: LATER` | both stamps `2026-11-04T18:00:00.000Z` |
| `[pulse]`, `prior` `{ createdAt: "yesterday" }`, `now: LATER` | `createdAt "yesterday"`, `updatedAt 2026-11-04T18:00:00.000Z` |
| `[pulse, "", run]` (JS also `null`) | `members [pulse, run]` |
| `[crew]`; THEM's folder with `[pulse]` | nil; nil |

Sweep: `a = folder([])`, `b` at `3kb`, `parts = [partRow([pulse]), partRow([vo2], folder 3kb), partRow([vo2], folder 3kgonef)]`:

| Input | Expected (rkeys) |
|---|---|
| `partsOfGoneFolders(parts, folders: [a, b], did: ME)` | `[3kgonef]` |
| `folders: [a]` | `[3kb, 3kgonef]` |
| `folders: [a, b]`, `did: THEM` | `[]` |
| `folders: []` | `[3kfold, 3kb, 3kgonef]` |
| a malformed part (in GROUP), `folders: [a]` | `[]` |
| nil, nil | `[]` |

#### 5.4.11 Words

`m(kinds…)` is an `AreaMembers` whose members have those kinds:

| Input | Expected |
|---|---|
| `areaReading(m(tracker, tracker, project, tracker, tracker, challenge))` | `5 trackers and 1 challenge` |
| `m(tracker)`; `m(project)`; `m(tracker, tracker)` | `1 tracker`; `1 tracker`; `2 trackers` |
| `m(challenge, challenge)`; `m(tracker, challenge, challenge)` | `2 challenges`; `1 tracker and 2 challenges` |
| `m()`; nil | `No trackers yet` (both) |
| no members, `unavailable: [x]`; `m(tracker)` with `unavailable: [x]` | `""`; `1 tracker` |
| `areaPrivateWords(0)`; `(1)`; `(2)` | `""`; `1 private tracker isn’t available here.`; `2 private trackers aren’t available here.` |
| `(1, .loading)`; `(3, .loading)`; `(11, .loading)` | `1 private tracker hasn’t loaded yet.`; `3 private trackers haven’t loaded yet.`; `11 private trackers haven’t loaded yet.` |
| `(-1)` | `""` |
| JS only: `(2.7)` → 2; `("3")` → 3; `(null)`, `(NaN)` → `""`; reason `'ready'` or `'whatever'` → the unavailable words | (no Swift form; 3.5 note 6) |
| `privateMembersLine(["Resting pulse"])` | `Resting pulse is kept in your private space. The area’s name is in the public record.` |
| `(["Resting pulse", "VO2 max"])` | `Resting pulse and VO2 max are kept in your private space. The area’s name is in the public record.` |
| `(["A", "B", "C", "D", "E"])`; four names | `A, B, C and 2 more are kept in your private space. The area’s name is in the public record.`; `A, B, C and 1 more are kept …` |
| `(["Resting pulse"], description: true)` | `Resting pulse is kept in your private space. The area’s name and description are in the public record.` |
| `(["A", "B"], description: true)` | `A and B are kept in your private space. The area’s name and description are in the public record.` |
| `([])`; `(["", nil])` | `""` (both) |
| `([" A ", "", nil, "B"])` | `A and B are kept in your private space. The area’s name is in the public record.` |
| `privateUnsavedWords(["Resting pulse"], .loading)` | `Resting pulse wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.` |
| `(["Resting pulse"])` | `Resting pulse wasn’t saved in the area: it’s kept in your private space, which isn’t available here.` |
| `(["A", "B"])` | `A and B weren’t saved in the area: they’re kept in your private space, which isn’t available here.` |
| `([], .loading)` | `A private tracker wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.` |
| `([])`; `([""])` | `A private tracker wasn’t saved in the area: it’s kept in your private space, which isn’t available here.` (both) |
| `(["A", "B", "C", "D", "E"], .loading)` | `A, B, C and 2 more weren’t saved in the area: they’re kept in your private space, which hasn’t loaded yet.` |
| `([" A ", " "], .loading)` | `A wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.` |

#### 5.4.12 Templates and first run

`mine` = `[tracker(number, 3kw, "water"), tracker(list, 3kh, "Harvest 500
kg"), tracker(number, 3kc, "Morning livestock check", archivedAt
2026-10-01T00:00:00Z), spaced(PERSONAL, number, 3kr, "Rainfall")]`:

| Input | Expected |
|---|---|
| `templateDraft(id: "farmer", trackers: mine)` as `[presetId, name, substrate, existing rkey, checked, description]` | `[farmer-chores, Morning livestock check, number, nil, true, nil]`, `[farmer-harvest, Harvest 500 kg, number, nil, true, nil]`, `[farmer-rain, Rainfall, number, nil, true, nil]`, `[farmer-planting, Spring planting, project, nil, true, nil]`, `[gen-water, Water, number, 3kw, true, "You have water: it joins the area."]` |
| `templateDraft(AreaTemplates.template("farmer"), trackers: mine)` | the same rows |
| `templateDraft(id: nil)`; `(id: "nope")` | `[]` (both) |
| an `AreaTemplate` with `presetIds: [gen-water, gen-water, nope, gen-sleep]` | rows `[gen-water, gen-sleep]` |
| `templateDraft(id: "reader")` | `[reader-daily, Read 20 minutes, number]`, `[reader-shelf, Bookshelf, dataset]`, `[reader-progress, Reading progress, dataset]`, `[reader-books, Read 24 books in a year, number]`, `[reader-timer, Reading time, time]`, `[reader-pages, Pages per day, number]`, none existing |
| `existingForPreset(name: "  WATER ", substrate: .number, trackers: mine)` | `3kw` |
| `name: "Water", substrate: .time` | nil |
| no name; no substrate | nil; nil |
| `name: "Morning   livestock\tcheck", .number` over `mine` | nil (only the archived one matches) |
| `name: "Rainfall", .number` over `mine` | nil (in a space) |
| `name: "Morning  livestock   check"` over `[tracker(number, 3kz, " morning livestock\tCHECK ")]` | `3kz` |
| `name: "Water"` over `[tracker(number, a, "Water"), tracker(number, b, "water")]` | `a` (the first) |
| an `AreaTemplate` `[gen-water]` over `[tracker(number, b, "  ")]` | `existing` nil, `description` nil |
| `templateDraft(id: "running", trackers: [tracker(dataset, 3krun, "Running"), tracker(number, 3kr2, "Run")])` | `[workout-run, 3krun, "You have Running: it joins the area."]`, then `athlete-rhr`, `gen-sleep`, `athlete-race` with nil |

Seeding (`draft` = the farm rows with `farmer-planting` unchecked; `system:
.metric`, `now: NOW`):

| Input | Expected |
|---|---|
| `templateSeedItems(draft, …)` as `[id, substrate]` | `[farmer-chores, number]`, `[farmer-harvest, number]`, `[farmer-rain, number]` |
| each item's `fields` | `== Drafts.presetFields(preset, now: NOW, system: .metric)` |
| `farmer-rain`'s fields, metric | `{ name: Rainfall, icon: 🌧️, color: mustard, inputMethod: value, dimension: length, unit: m, scale: 4, unitOverride: mm }` |
| the same, imperial | the same without `unitOverride` |
| rows `gen-water` checked twice, `nope` checked, `gen-sleep` unchecked | `[gen-water]` |
| `[]` | `[]` |
| `templateSeedItems(templateDraft(id: "cycling"), …)` | `[workout-ride, dataset]`, `[athlete-rhr, number]`, `[gen-sleep, number]`, `[cycling-maintenance, list]`; the ride's fields `entryMode workout`, `sport ride`, `inputMethod form`, 4 `metrics`, `name Cycling` |
| `templateFolderMembers(draft, created: [farmer-chores: pub(number, 3kfarmer-chores), farmer-harvest: …3kfarmer-harvest, farmer-rain: …3kfarmer-rain])` | `[…3kfarmer-chores, …3kfarmer-harvest, …3kfarmer-rain, pub(number, 3kw)]` (the template's order, your water in gen-water's place) |
| `created: [:]` | `[pub(number, 3kw)]` |
| `[]` | `[]` |
| rows `a`, `b`, `c` checked and `d` unchecked, `created [a: at://x/c/1, b: at://x/c/1, c: "  ", d: at://x/c/2]` | `[at://x/c/1]` |

First run (`presetIdOfIdea` and `firstRunAreas` take idea ids):

| Input | Expected |
|---|---|
| `presetIdOfIdea`: `idea:water`, `idea:sleep`, `idea:mood`, `idea:meditation`, `idea:steps`, `idea:coffee` | `gen-water`, `gen-sleep`, `gen-mood`, `gen-meditate`, `gen-steps`, `coffee-cups` |
| `idea:running`; `idea:reading`; and every other 05 `FirstRunIdeas.ideas` id but those six | nil |
| `preset:athlete-run`; `preset:workout-run` | `athlete-run`; `workout-run` |
| `preset:nope`; `preset:`; `custom:knitting`; `""`; nil; `gen-water` | nil each |
| `firstRunAreas([])`; `([preset:athlete-run])` | `[]`; `[]` |
| `([preset:athlete-run, idea:water, preset:athlete-rhr])` | `[{ templateId: athlete, name: Training, presetIds: [athlete-run, athlete-rhr], ideaIds: [preset:athlete-run, preset:athlete-rhr] }]` |
| `([idea:sleep, preset:parent-read, preset:athlete-rhr, preset:parent-dinner, preset:athlete-run, idea:running, custom:knitting])` | Training `[athlete-run, athlete-rhr, gen-sleep]` with ideaIds `[preset:athlete-run, preset:athlete-rhr, idea:sleep]`; then Family `[parent-read, parent-dinner, gen-sleep]` with `[preset:parent-read, preset:parent-dinner, idea:sleep]` |
| `([preset:student-study, idea:sleep, idea:water])` | `[]` (a shared preset never counts toward two) |
| Essentials' five chips | `[]` |
| `([idea:coffee, preset:wine-journal])` | Tasting `[wine-journal, coffee-cups]`, ideaIds `[preset:wine-journal, idea:coffee]` |
| `([preset:athlete-run, preset:athlete-run])` | `[]` |
| `([preset:reader-daily, preset:reader-pages, idea:mood])` | Reading `[reader-daily, reader-pages]` |
| `([preset:artist-sketch, preset:artist-hours, idea:mood])` | Art `[artist-sketch, artist-hours, gen-mood]`, ideaIds `[…, idea:mood]` |
| `([preset:gen-sleep, idea:sleep, preset:athlete-run, preset:athlete-rhr])` | Training ideaIds `[preset:athlete-run, preset:athlete-rhr, preset:gen-sleep]` (the first idea per preset) |
| `([preset:workout-run, preset:athlete-rhr, idea:sleep, preset:athlete-race])` | Training `[athlete-rhr, gen-sleep, athlete-race]` |
| every catalogue preset as `preset:<id>` | the 15 persona ids in order; never `running` or `cycling` |

`training = FirstRunArea(name: Training, ideaIds: [a, b])`, `reading` with
`[c, d]` (template and preset ids as any):

| Input | Expected |
|---|---|
| `firstRunAreasLine([])` | `""` |
| `([training, reading])`; with `kept: [a, b, c, d]` | `They go in two areas: Training and Reading.` (both) |
| `([training])` | `They go in one area: Training.` |
| `([training], kept: [a, b, x, y])`; `([training], keptCount: 5)` | `Two of them go in one area: Training.` (both) |
| Training `[a, s]` and Family `[b, c, s]`, `keptCount: 4` | `They go in two areas: Training and Family.` |
| three areas, Training, Family, Study | `They go in three areas: Training, Family and Study.` |
| names `" Training "` and `"  "` | `They go in one area: Training.` |
| `([training], keptCount: 2)`; `(keptCount: 1)`; `(kept: [a, a, b])` | `They go in one area: Training.` each |
| `([training], kept: [a, b, z])` (JS: `{ id }` objects or `"3"`) | `Two of them go in one area: Training.` |
| an area with `ideaIds: []`, `keptCount: 3` | `They go in one area: Training.` |
| twelve areas `A0` to `A11`, one id each, `keptCount: 13` | `12 of them go in 12 areas: A0, A1, A2, A3, A4, A5, A6, A7, A8, A9, A10 and A11.` |
| one area `T` with 11 ids, `keptCount: 12`; with 10 ids | `11 of them go in one area: T.`; `Ten of them go in one area: T.` |
| JS only: an area with `presetIds` and no `ideaIds`, kept 3 | `Two of them go in one area: Training.` (3.5 note 6) |

#### 5.4.13 Store cross-checks (02's suites; from `check-spaces.mjs`)

Not this spec's tests: the outcomes 02's area suites must reproduce with
this spec's functions underneath (check-spaces 357/357, its twelve area
groups). Fixture: public numbers `RUN`, `WALK`, `SWIM`; `RESTING` and
`PULSE` in the personal space `PERS`; `CREW` and the descriptor `d1` in a
group space; area `BODY` (folder `[RUN, WALK]`, part `[RUN, RESTING,
WALK, PULSE]`), `HOME` (`[SWIM]`), a `LEGACY` folder `[RUN, RESTING]`;
`T0 = 2026-10-01T08:00:00.000Z`.

- A space bundle reads `to.atpota.tracker.folderPart` once, from the
  personal space only; a group space's never.
- After a load: `areaMembersOf(BODY).order` = `[RUN, RESTING, WALK,
  PULSE]`; both gates `ready`; `getAreaPartsState()` = `{ partSpace: PERS,
  read: true, reachable: true, privateRead: true }`; the snapshot keeps
  `folderParts`, never `folderPartsAt`; Your data's JSON lists
  `folderParts` after `entryParts`; the sweep deletes only the orphan
  part.
- `createFolder` with `RESTING` among its members: the folder `[RUN]`, then
  the part `[RUN, RESTING]`, queued together.
- `setAreaMembers(BODY, [WALK, RESTING, RUN, PULSE])`: the folder `[WALK,
  RUN]` and the part with the whole order; a move among private members
  only writes the part alone; removing the last private member deletes the
  part. `deleteFolder` deletes the part too; `restoreArea` puts both back.
- `seedArea('taster')` with Coffee already tracked: `wine-journal` made,
  `coffee-cups` your existing tracker, `coffee-log` made, in that order.
- Parts not read yet (gate `loading`, a failed part read never marks the
  load partial): `setAreaMembers(HOME, [SWIM, RESTING])` returns `{ ok:
  true, refused: [RESTING] }`, queues nothing and says
  `Resting wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.`
  A NEW area never waits: `createFolder` with `RESTING` queues the folder
  and its part.
- Spaces off: `unavailable` `[RESTING, PULSE]`; the same add refuses
  `RESTING`, queues nothing and says
  `A private tracker wasn’t saved in the area: it’s kept in your private space, which isn’t available here.`
  No personal space made: `read: true`, gate `unavailable`.
- A tracker in a group space never joins: `A tracker in a group’s space can’t be in an area.`
- The `LEGACY` folder (`[RUN, RESTING]`, from before the leak rule): gate
  `ready`, a rename puts the folder `[RUN]` named `Older` and the part
  `[RUN, RESTING]`, no space URI in a public write; gate `loading` or
  `unavailable`, `toggleFolderMember(LEGACY, SWIM)` returns `{ ok: false,
  refused: [RESTING] }`, queues nothing, and says the `loading` or the
  `A private tracker …` words above.
- A challenge deleted or left goes from every area through
  `dropFromAreas` (its part too).
- The backstops: a folder naming a space URI, or a part bound anywhere but
  the personal space, is refused at enqueue:
  `A change that would have made private space data public wasn’t saved.`
- Signed out, every area action refuses and writes nothing.

### 5.5 `AreaTemplatesTests` (from `check-areas.mjs`, `check-workouts.mjs` and the scratch harness)

| Input | Expected |
|---|---|
| `AreaTemplates.all.count` | 17 |
| each row | 2.5's table exactly: `id`, `name`, `blurb`, `persona` and `presetIds` in order |
| `all.filter { $0.persona != nil }.map(\.id)` | `OnboardingPresets.personas.map(\.id)` (15, in order) |
| each persona row's `presetIds` | its persona's `presetIds`; `persona == id` |
| `all.filter { $0.persona == nil }.map(\.id)` | `[running, cycling]`, starting at index 15 (after every persona row) |
| `template("running")?.presetIds` | `[workout-run, athlete-rhr, gen-sleep, athlete-race]` |
| `template("cycling")?.presetIds` | `[workout-ride, athlete-rhr, gen-sleep, cycling-maintenance]` |
| `template("reader")?.name` | `Reading` |
| `template("essentials")`; `("nope")`; `(nil)`; `("Reader")` | nil each |
| no persona id is `running` or `cycling`; Essentials is no template | true; true |
| names | unique (17 distinct) |
| every `presetIds` entry | `OnboardingPresets.preset(_:) != nil` |
| each blurb | non-empty, no `&`, no em dash (U+2014), and no word of its name longer than two letters (but `and`) among its words (lower-cased, split on non-letters) |
| within a template | no two presets share `substrate` and lower-cased `name` |
| `preset("workout-run")` `entryMode`, `sport`; `preset("workout-ride")` `sport` | `workout`, `run`; `ride` |
| `preset("cycling-maintenance")` substrate, input method, name | `list`, `composer`, `Bike maintenance` |
| `Areas.firstRunAreas` of every preset | never `running` or `cycling` (5.4.12) |

---

## Verification log

### First pass (2026-12-16: web `ddecb23`)

New spec. Read in full at `HEAD` (`git show HEAD:<path>`):
`src/utils/fieldPrivacy.js`, `src/utils/rowLocks.js`,
`src/hooks/usePrivateInputLocks.js`, the parts of `src/state/trackerStore.js`
they bind to (`privatePartSpace`, `partsUnreachable`, `getPartsState`,
`usePartsState`, `goalHeld`, `routeWriteState`),
`lexicons/to.atpota.tracker.entryPart.json`, the dataset `#field.visibility`
and `#routeSettings`, `docs/SPACES.md` "Private fields" ("A column's
visibility" to "Deploy"), `docs/design/decisions.md` D-26, `src/constants/kinds.js#substrateOf`, and
every importer of the three files (`git grep` at `HEAD`) for the caller
table in 1.1. Benches run with Node 22 and `TZ=Europe/London`:
`check-private-fields` 2938/2938, `check-checkin-flow` 374/374 (its rowLocks
and workout-lock groups are this spec's), `check-spaces` 357/357 in a scratch
copy of `HEAD` with `react`, `react-dom` and `esbuild` installed (the repo has
no `node_modules`). Every vector in section 5 not quoted from a bench was
produced by five throwaway scripts in the scratch directory importing the
repo's modules (`v1` vocabulary to joins, `v2` edits to holds, `v3` routes,
`v4` rowLocks, `v5` the hook's composition and edge cases).

| Section | Change | Web source at HEAD |
|---|---|---|
| Header, 0.1 | new: scope, dependencies, 15 facts | `fieldPrivacy.js` header comment, `docs/SPACES.md` "Private fields" |
| 1.1 to 1.3 | new: every export, private helpers, out-of-scope deps, callers by owner spec | the three files; importers at `HEAD` |
| 2.1 | new: words verbatim, every rule in evaluation order, the store's use cited to 02 | `fieldPrivacy.js`; `trackerStore.js` (cited only) |
| 2.2 | new | `rowLocks.js` |
| 2.3 | new: the hook split into a pure half (08) and three store selectors (02), no app file | `usePrivateInputLocks.js`; `trackerStore.js` `privatePartSpace`, `getPartsState`, `routeWriteState` |
| 3.1 to 3.4 | new: three TrackerKit files, their types and API, porting notes | |
| 4 | new: steps P1 to P8 | |
| 5.1 to 5.3 | new: about 330 vectors | `check-private-fields.mjs`, `check-checkin-flow.mjs`, `check-spaces.mjs`, scratch scripts |

**Checked and unchanged.** `src/utils/areas.js` imports only
`isPersonalSpaceUri` from this file (its own sections came in the second
pass, below). `src/utils/workout.js` mentions `fieldPrivacy.js` only in
comments (no import). `ROUTE_HOLD_WORDS`, `goalVisibility`, `viewerRoute`,
`fieldShownToOthers`, `canCountForChallenge` are exported but read only by
the bench at `HEAD`; they are specified because the bench asserts them.
`docs/SPACES.md` "Private fields" (its subsections "A column's visibility"
to "Deploy", read at `HEAD`) agrees with every fact in 0.1; its whole-load
sweep of parts whose TRACKER is gone is 02's (`partsOfGoneTrackers`), and
does not touch an orphan whose entry alone is gone. The names this spec
takes from 01 (`JoinedPart`, `RepoRecord.part`, `FieldVisibility`,
`RouteVisibility`, `FieldDef.visibility` and `ownVisibility`, `MetricDef`,
`RouteValue`, `RouteSettings`, `TrackerCollection.entryPart`) and from 02
(`privatePartSpace`, `partsAt`, `partsState`, `entryParts`, `goalHeld`) are
as 01's and 02's updates in this pass declare them; 04's update already
names `PartsState` and `PartsHold` as 08's (`Util/Privacy/PrivateInputs.swift`).

**Not verified.** No Swift was compiled for this spec; the API in 3.2 to 3.4
is a sketch to be type-checked when K-phase work reaches it. No screen was
shot. The store cross-checks in 5.3.2 were run only through the JS bench,
not against a Swift store. 07 and 09 did not exist when this was written,
so `trackerMetrics.metricProblem`, `suggestedLabel`, `workout.routesOf`,
`route.isRouteShape` and `route.isPublicRoute` are cited by JS name only.

### Second pass (2026-12-16: web `ddecb23`, areas)

Areas added to this spec. Read in full at `HEAD`: `src/utils/areas.js`
(606 lines), `src/constants/areaTemplates.js`, `scripts/check-areas.mjs`;
read for context: `docs/SPACES.md` "Areas", `docs/design/decisions.md`
D-27, `lexicons/to.atpota.tracker.folderPart.json`, the store's area
selectors and `createFolder`, `createArea`, `seedArea`, `writeArea` in
`src/state/trackerStore.js`, the twelve area groups of
`scripts/check-spaces.mjs` and its `runAreaCases` fixture, and every
importer of the two files (`git grep` at `HEAD`) for 1.4's caller table.
Benches run with Node 22 and `TZ=Europe/London` in a scratch copy of
`HEAD` (with `react`, `react-dom` and `esbuild` linked): `check-areas`
322/322, `check-spaces` 357/357 (all twelve area groups),
`check-welcome` 501/501, `check-trackers` 810/810, `check-workouts`
672/672. Every vector in 5.4 and 5.5 not quoted from a bench was produced
by three throwaway scripts in the scratch directory importing the repo's
modules (`t1` the templates and their presets, `v1` folders to the sweep,
`v2` words, templates and first run), with fixtures mirroring
`check-areas.mjs`'s.

| Section | Change | Web source at HEAD |
|---|---|---|
| Header | areas in scope; their context, benches and dependencies | |
| 0.2 | new: facts 16 to 27 | `areas.js` header comment, `docs/SPACES.md` "Areas", D-27 |
| 1.4, 1.5 | new: every export, private helpers, out-of-scope deps, callers by owner spec | the two files; importers at `HEAD` |
| 2.4 | new: words verbatim, every rule in evaluation order, the store's use cited to 02 | `areas.js`; `trackerStore.js` (cited only) |
| 2.5 | new: the 17 templates verbatim, the bench's rules, the presets they name | `areaTemplates.js`; 05's catalogue (`onboardingPresets.js`) |
| 3.1 | two files, their tests and the types they need | |
| 3.5, 3.6 | new: `Areas` and `AreaTemplates`, their types and API, porting notes | |
| 4 | new: steps P9 to P12 and 02's area step | |
| 5.4, 5.5 | new: 214 table rows of vectors (many rows hold several cases), and 02's area store outcomes as cross-checks | `check-areas.mjs`, `check-spaces.mjs`, `check-workouts.mjs`, scratch scripts |
| For 00 and the README | the two files, renames, C-173 to C-175, the build plan's areas step | |

**Checked and unchanged.** `docs/SPACES.md` "Areas" agrees with 0.2 (the
join rule, the split, the gate, the sweep after a whole load, the part's
shape and rkey). 05's `FirstRun.areaWrites` assumed a row type
`FirstRunArea { templateId, name, ideaIds }` from this spec; 3.5 declares
it with `presetIds` too (the JS row carries all four), so 05's use stands
(C-175). 12 calls `areaPrivateWords(n, partsLoading ? "loading" :
"unavailable")`; with 3.5's `PartsHold` parameter that is `partsLoading ?
.loading : .unavailable`. 21's `FolderSnapshot` reads `isAreaFolder` and
`areaMembers(…).order` as 08's, which 3.5 provides. The store passes
`privatePartSpace()` (always the account's own personal space) to
`areaPartGate`, `canJoinArea`, `splitMembers` and `folderPartURI`, so
their missing DID check (5.4.7 to 5.4.9's `THEIR_PERSONAL` rows) is never
reached; recorded, not a question.

**Not verified.** No Swift was compiled for 3.5 and 3.6; the API is a
sketch. The store cross-checks in 5.4.13 ran only through the JS bench.
02's part 2 (its area selectors and writers in Swift) was being written in
parallel, so the names 08 gives `AreaPartGate` and `FirstRunArea` are
proposed for its reconcile (C-174, C-175). 05's
`OnboardingPresets.personas` and `Drafts.presetFields` are taken as 05
declares them; `AreaTemplates.all`'s parity with the JS rests on 05's
`Resources/onboarding-presets.json` carrying each persona's `presetIds` in
order.

### Adversarial pass (2026-12-16: web `ddecb23`, checked at `HEAD` `1ddb399`)

**Verification (adversarial), 2026-12-16.** The whole spec was re-read
against the five in-scope files, `scripts/check-private-fields.mjs`,
`scripts/check-areas.mjs`, `scripts/check-spaces.mjs` and `docs/SPACES.md`
("Private fields" with its "Writes", and "Areas"); `git diff ddecb23 HEAD`
is empty for all of them, so every vector still stands. Completeness: every
export has a row in 1.1 or 1.4 and its rule in section 2
(`fieldPrivacy.js` 60: 7 constants and 53 functions; `areas.js` 28: 2
constants and 26 functions; `rowLocks.js` 6; `usePrivateInputLocks.js` 3
and its default; `areaTemplates.js` 2). Correctness: 345 concrete claims
re-run by nine throwaway scripts in the scratch directory with Node
22.23.5 and `TZ=Europe/London` (5.1.2 to 5.1.15, 5.2, 5.3.1, 5.4.2 to
5.4.12, the 17 templates of 2.5 and the presets they name, every word
string of 2.1 and 2.4 verbatim), 0 mismatches after the corrections below;
the benches again: `check-private-fields` 2938, `check-areas` 322,
`check-checkin-flow` 374, `check-spaces` 357, `check-welcome` 501,
`check-trackers` 810, `check-workouts` 672, none failing. Consistency with
00: the five Swift basenames and the 31 types 3.2 to 3.6 declare are
declared by no other spec; `Util/Privacy/`, `Util/Trackers/Areas.swift`
and `Model/AreaTemplates.swift` are new to 00 §4.1 (owner 08); the README's
K1.2, K2.2, K2.3 and K3.6 exist as the build plan below cites them; 07 and
09 are cited by JS name; 02's `PartsState` and `PartsHold` note, its three
selectors and its `seedArea(system:)` agree with this spec. Corrections:

- 5.1.11: `pace`, `ahr`, `kcalWeek` and `rides` were bare objects; they are
  `m(…)` merges, as the bench's `metric(…)` (a bare `ahr` has no `basis`,
  so `metricInputs` reads `[]`, not `[hr]`).
- 5.1.7: the `3kodd` row's order holds only with `tracker: ride`; the
  condition is added, with the no-tracker result `[null, {distance, 1},
  {hr, 9}]`.
- 2.4.9 and the header's clock note: `templateSeedItems` with `system`
  absent (New area's `seedArea({ name, draft })` passes none) falls to 07
  `units.viewerSystem()`, so `farmer-rain` gets `unitOverride: mm` under
  `en-GB` and none under `en-US`; stated, with Swift's explicit `system`
  and 02's nil default (C-126).
- C-169: its rationale said 02 still listed `PartsState` and
  `PartsHold` in `StoreTypes.swift`; 02 now names them 08's, so the ruling
  asks only 00 §3 to list them.
- I-68: the bench's words quoted with its U+2019 apostrophe, and
  D-26's scope (a private field only) named.
- 3.2's porting note 6: 09's first pass declares `isRouteShape` and
  `isPublicRoute` on `WorkoutRoute`, the second taking a `RouteValue`; the
  note now says to pass 01's lens over the raw object.

Still unverified: no Swift was compiled, so the API in section 3 is a
sketch to be type-checked at K2; the store cross-checks (5.3.2, 5.4.13)
ran only through the JS benches; 07's `trackerMetrics` half and 09's
`routesOf` (its second pass) are not written yet, so `metricProblem`,
`suggestedLabel` and `routesOf` stay cited by JS name with no Swift name
to match.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read against `git diff ddecb23 2ac5180`: none of the five files in scope
changed (`fieldPrivacy.js`, `rowLocks.js`, `usePrivateInputLocks.js`,
`areas.js`, `areaTemplates.js`), nor the part lexicons, `workout.js`,
`route.js` or `trackerMetrics.js`. `trackerStore.js` changed for P9.1
only (`resetTrackers`' `keepDeviceSubscription`, `forgetAccountOnDevice`,
`deviceClockOf`); `resetTrackers` still clears `partsAt`,
`folderPartsAt` and the parts' bookkeeping (`_areasDeletedHere` among
it). `constants/spaces.js` changed `SPACE_COPY.alpha` ("across the
Atmosphere"), which this spec does not quote; `notEncrypted` is
unchanged. The benches ran green at HEAD (Node 22, `TZ=Europe/London`):
`check-private-fields` 2938, `check-areas` 322. No correction in the
build's reports is addressed to 08.

| Section | Change | Rests on |
|---|---|---|
| Header | carried to `2ac5180`; 07's and 09's functions named in Swift too; `UnitSystem` is 01's (07 extends it) | 07 §3.6; 09 §3.2, §3.6; C-157 |
| 0.1 fact 9 | a session is the store bound to one account: the web reloads and `initTrackers` starts `partsAt` and `folderPartsAt` at nil, iOS's `reset()` (`resetTrackers`) clears them, the parts' bookkeeping and the space reads behind `privateRead`, so facts 10, 19, 21 and 23's holds and gates read as at that account's cold start until its personal space is read whole; signing out forgets the snapshot's parts | `trackerStore.js#initTrackers`, `#resetTrackers`, `forgetAccountOnDevice`, `useAuth.js#switchAccount` at `2ac5180`; 02 §1.3, §3.10, C-127; 03 §2.2a |
| 3.1 | `UnitSystem` is 01's | C-157 |
| 3.2 note 6 | 09's declarations as written: `isRouteShape(_: JSONValue?)` with a `RouteValue?` overload, `isPublicRoute(_: RouteValue?)` | 09 §3.2 |
| 4 P1, P3, P5, P12 | the Swift names (`Workout.routesOf`, `WorkoutRoute.isRouteShape`, `.isPublicRoute`, `TrackerMetrics.metricProblem`, `.suggestedLabel`; 01's `UnitSystem`) | 07 §3.6; 09 §3.2, §3.6 |

The second pass's "cited by JS name only" (07's and 09's second halves
not yet written) no longer holds: 07 declares
`TrackerMetrics.metricProblem(_: TrackerRef?, _: MetricDef?) ->
MetricProblem?` and `suggestedLabel(_: TrackerRef?, _: MetricDef?) ->
String`, and 09 `Workout.routesOf(_: WorkoutSubject?) ->
RouteVisibility?` with its `TrackerRef?` overload.

Checked, unchanged: K1.2 builds what 08 names. `JoinedPart` has `uri`,
`cid`, `rkey`, `space`, `value`, `entryFields` (nil = the entry had no
`fields` key), `lens` and `record` (C-111, which C-168 asked
for); `RepoRecord.part`, `.entryPart`, `.folderPart`; `EntryPartValue`
(`entry`, `tracker`, `fields`, `route`, `createdAt`, `updatedAt`) and
`FolderPartValue` (`folder`, `members`, `createdAt`, `updatedAt`);
`FieldDef.visibility`, `.visibilityRaw` and `.ownVisibility` (absent or
unknown is public, as `ownFieldVisibility`); `FieldVisibility`,
`RouteVisibility`, `RouteSettings`; `TrackerCollection.entryPart` and
`.folderPart`; `FolderRef`, `ChallengeRef`, `EntryPartRef`,
`FolderPartRef`; `SpaceURI` (`build`, `buildRecord`, `isSpace`, `parse`,
`spaceOf`, `rkeyOf`, `sameRepo`), `buildAtUri`, `SpaceType.personal`;
`jsTruthy`; `FieldValue.json`. The typed lenses read lists with
`compactMap` (`FolderPartValue.members: [String]?` drops a `{ uri }`
item, `EntryPartValue.fields: [FieldValue]?` a non-object), so 08 keeps
reading `value["members"]` and `value["fields"]` raw, as 3.2 and 3.5
say. 11 calls `Areas.firstRunAreas(ideas.map(\.id))` (C-175) and
12 `areaPrivateWords(n, .loading or .unavailable)` (C-174) as
declared. Still not verified: no Swift of 08's own API (its K2 items are
not built).

### Merge (2026-12-17: main `42a9fe7`, #177's preset names)

Main moved from `2ac5180` to `42a9fe7` with #177 (P9.2, P9.3, D-30) and
#175. None of the five files in scope changed, nor the part lexicons
(`git diff 2ac5180 42a9fe7`). #177 renamed three presets in
`constants/onboardingPresets.js` ("this year" became "in a year"), and
one of them is in an area template this spec quotes: `reader-books` is
now "Read 24 books in a year" (05 §2.33 has the table). Checked with
Node 22 on the merged tree: `templateDraft("reader")` gives the new
name; `check-areas` 322, `check-private-fields` 2938.

| Section | Change | Rests on |
|---|---|---|
| Header, 2.5, 5.4.12 | Merge (2026-12-17): the files at `42a9fe7`; `reader-books` is "Read 24 books in a year" in the presets list and in `templateDraft(id: "reader")`'s vector | `onboardingPresets.js` at `42a9fe7`; Node 22 (`merge177/fix/probe08.mjs`) |

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

`git diff 42a9fe7a 7ad3c23e` over the five files in scope, the presets
(`constants/onboardingPresets.js`), the part lexicons and the benches
(`check-private-fields`, `check-areas`, `check-spaces`,
`check-checkin-flow`, `check-welcome`, `check-trackers`,
`check-workouts`) is empty. #176 changed `trackerStore.js` only in what
14 reads (`syncConnectedTracker`'s `records`, `syncLibraryCount`,
`networkAccount`), and `FirstRun.jsx` only in its foot (11). Checked
with Node 22 at `7ad3c23`: `check-private-fields` 2938, `check-areas`
322, as at `42a9fe7`. Nothing for 00 or the README.

| Section | Change | Rests on |
|---|---|---|
| Header | Critic (2026-12-18): the spec follows `7ad3c23`; #176 changed none of its files, benches, part lexicons or the store functions it cites | `git diff 42a9fe7a 7ad3c23e`; Node 22 |
| Header | Critic (2026-12-18): first run's foot is 10's `ScrollFoot` (10 §6.5), placed with `.scrollFoot(hint: step)` (11 §9); `trackerStore.js` changed only for Books and films (`syncConnectedTracker`'s `records`, `syncLibraryCount`, `networkAccount`: 02, 14), outside the functions this spec cites; of the rest of its context only `FirstRun.jsx` changed | 00 §4.1 (`Tracker/DesignSystem/Layout/`); 10 §6.5; 11 §9; `git diff 42a9fe7a 7ad3c23e -- src/state/trackerStore.js src/screens/onboarding/FirstRun.jsx docs/design/decisions.md` (D-31 added; D-26, D-27 unchanged) |

### For 00 and the README

**New Swift files for 00 §4.1 (TrackerKit, owner 08):**

| Canonical path | Contents | Suite |
|---|---|---|
| `Util/Privacy/FieldPrivacy.swift` | `FieldPrivacy`, `ColumnRef`, `RollupRef`, `VisibilityChoice`, `RowSplit`, `RouteDropped`, `Resplit`, `PartAction`, `PartRouteChoice`, `UnjoinedRow`, `Reading`, `ReadingInput`, `ChallengeCountProblem` (`fieldPrivacy.js`) | `Tests/TrackerKitTests/Util/Privacy/FieldPrivacyTests` |
| `Util/Privacy/RowLocks.swift` | `RowLocks` (`rowLocks.js`) | `RowLocksTests` |
| `Util/Privacy/PrivateInputs.swift` | `PartsState`, `PartsHold`, `InputLock`, `InputLocks`, `PrivateInputs` (`usePrivateInputLocks.js`: the pure half; the observing half is 02's selectors, C-170) | `PrivateInputsTests` |
| `Util/Trackers/Areas.swift` | `Areas`, `AreaWords`, `AreaMember`, `AreaMemberKind`, `AreaMembers`, `MembersSplit`, `AreaPartGate`, `AreaTemplateRow`, `TemplateSeedItem`, `FirstRunArea` (`utils/areas.js`) | `Tests/TrackerKitTests/Util/Trackers/AreasTests` |
| `Model/AreaTemplates.swift` | `AreaTemplate`, `AreaTemplates` (`constants/areaTemplates.js`) | `Tests/TrackerKitTests/Model/AreaTemplatesTests` |

00 §4.6: add `FieldPrivacyTests`, `RowLocksTests`, `PrivateInputsTests`
(owner 08) to the `Tests/TrackerKitTests/Util/` row, `AreasTests` (owner
08) beside 05's tracker suites, and `AreaTemplatesTests` (owner 08) to the
`Tests/TrackerKitTests/Model/` row. No app-target file (2.3: the hook has
no app half; the area screens are 12's).

**Renames for 00 §5:** none from an existing spec. JS → Swift names this
spec introduces: `visibilityChoicesFor` → `FieldPrivacy.visibilityChoices`;
`partKeysOf` → `partKeys(of:)`; `publicValueOf` → `publicValue(of:)`;
`isPersonalSpaceUri` → `isPersonalSpaceURI`; `partRecordUri` →
`partRecordURI`; `FIELD_VISIBILITY_WORDS` → `visibilityWords`,
`FIELD_VISIBILITY_READING` → `visibilityReading`, `FIELD_PRIVACY_NOTES` →
`privacyNotes`, `PRIVATE_LOCK_WORDS` → `lockWords`, `ROUTE_HOLD_WORDS` →
`routeHoldWords`, `PART_COLLECTION` → `partCollection`; resplit's `'none'`
→ `PartAction.noPart`; the hooks `usePrivateInputLocks`,
`usePrivatePartsHold`, `useRouteHold` → `store.privateInputLocks(for:row:)`,
`store.privatePartsHold(for:entries:)`, `store.routeHold(for:entries:)`
(over the pure `PrivateInputs.locks`, `.partsHold`, `.routeHold`).
Areas: `AREA_WORDS` → `AreaWords`; `AREA_PRIVATE_WORDS` →
`Areas.privateWords` (keyed by `PartsHold`); `folderPartUri` →
`Areas.folderPartURI(partSpace:folderURI:)`; `areaPartGate`'s string →
`AreaPartGate`; a member's `private` → `AreaMember.isPrivate`;
`splitMembers`' `part` → 3.2's `PartAction`; `AREA_TEMPLATES` →
`AreaTemplates.all`; `getAreaTemplate` → `AreaTemplates.template(_:)`; the
reason strings of `areaPrivateWords` and `privateUnsavedWords` →
`PartsHold`; `canJoinArea({ uri })` → `canJoinArea(uri:partSpace:)`.

**Proposed cross-spec rulings:**

- **C-168 `RepoRecord.part` in 00 §3.3.** 01's update in this pass
  declares `JoinedPart` (`uri: String`, `cid: String?`, `rkey: String`,
  `space: String?`, `value: JSONObject`, `entryFields: [JSONValue]?`,
  `lens`, `record`) and the stored property `RepoRecord.part: JoinedPart?`
  (JSON key `part`, omitted when nil; `entryFields` written as `null` when
  nil). 00 §3.3's envelope listing should show `part` and its init
  parameter, since every reader of rows must see whether a row is joined
  (fact 8) and the snapshot persists joined rows (fact 9). Two rows are
  equal only when their parts are.
- **C-169 One owner for `PartsState` and `PartsHold`.** 08's
  `Util/Privacy/PrivateInputs.swift` declares both (`PartsState(read:
  false, reachable: true)` is the default every 04, 05 and 08 parameter
  takes; `PartsHold` is `String, Sendable, Hashable, CaseIterable`). 02
  agrees: its types section names them 08's, in this file, not
  `Store/Core/StoreTypes.swift`, since 04's `Project`, 05's `ExportData`
  and this file are pure `Util/` code that must not depend on a `Store/`
  file. 02 fills the state. 00 §3.16 and §4.1 list them.
- **C-170 Three store selectors.** `TrackerStore+Selectors` (owner 02)
  gains `privateInputLocks(for:row:) -> InputLocks`,
  `privatePartsHold(for:entries:) -> PartsHold?` and
  `routeHold(for:entries:) -> PartsHold?` beside `goalHeld` (3.4), each
  calling 08's pure `PrivateInputs` with 02's `privatePartSpace`, `partsAt`
  and `partsState`. They replace the web's three hooks; the app adds no
  file. Precedent: 00 §3.18's `ownRecords` over 05's
  `OwnRecords.ownRecordsState`.
- **C-171 Identity becomes equality.** Wherever a JS util of 07, 08 or
  09 returns "the same array" or "the same object" when nothing changes,
  Swift returns an equal value and tests assert `==`; a store that must not
  publish an unchanged value compares before assigning.
- **C-172 `refusesEntryRoute`'s prior route.** Swift compares the
  stored route and the record's by `JSONValue` equality (order-insensitive)
  where the JS compares `JSON.stringify` strings. The only difference: a
  route equal by value but serialised with its keys in another order passes
  in Swift and is refused in the JS. It is the same stored route, so nothing
  can leak; `JSONObject` has no key order to compare. 02's update rules the
  same way for its `sameRecord`.
- **C-173 A `members` that is not an array reads as none.** Where
  `areas.js` reads a folder's `members` (`joinedOrder`, `areaMembers`,
  `areasWith`) the JS iterates whatever is there, so a string `"x"` reads
  as the member `"x"` (each character, deduplicated). Swift reads a
  non-array `members` as `[]`. No writer stores a non-array (the folder
  lexicon requires `members` and types it as an array; 02's writers always
  write one), and a part with a
  non-array `members` is no part in both (`isFolderPartRow`). 5.4.4 marks
  the row.
- **C-174 `AreaPartGate` is 08's; `AreaPartsState` stays 02's.**
  `Util/Trackers/Areas.swift` declares `AreaPartGate` (`ready`, `loading`,
  `unavailable`, with `hold: PartsHold?`), since `areaPartGate` is 08's
  pure rule and 12's view models switch on it. 02's
  `getAreaPartsState()` value (`{ partSpace, read, reachable, privateRead
  }`) stays a store type, and 02's `areaGateFor(folder)` returns
  `AreaPartGate`. `areaPrivateWords` and `privateUnsavedWords` take 08's
  `PartsHold` (C-169), not a string: the JS's reason `'loading'` is
  `.loading` and every other reason `.unavailable`, so the store passes
  `gate.hold ?? .unavailable`.
- **C-175 `FirstRunArea` is declared by 08.** 05's
  `FirstRun.areaWrites(_ areas: [FirstRunArea]?, …)` assumed the name for
  the rows of `areas.firstRunAreas`; 3.5 declares it in
  `Util/Trackers/Areas.swift` as `{ templateId, name, presetIds, ideaIds
  }` (the JS row's four keys; 05 reads `templateId`, `name` and `ideaIds`).
  `Areas.firstRunAreas` takes the kept idea IDS (`[String]`); 11's first
  run passes `ideas.map(\.id)`, avoiding a dependency on whichever type
  ends up named `TrackerIdea` (05's first-run idea or 22's `@Generable`).

**Owner questions:**

- **I-68 Can a challenge count an off-your-profile column?** The web
  counts it (its values are in the public record anyway; the bench calls it
  "the owner’s open question"; D-26 says only that a challenge can't count a
  private field). Options: (a) count it, as the web does; (b)
  refuse it as a private one is refused, with its own words. **Default: (a),
  the web's behaviour.**

Areas add no owner question: D-27 decides them, and every rule above is
the web's at `ddecb23`.

**Build plan (README):**

- New Phase 2 item after K2.2 and before K2.3 (its readers in 04, 05, 06,
  07 and 09 need it): **"08's private fields: `FieldPrivacy`, `RowLocks`,
  `PrivateInputs` (pure half), with `FieldPrivacyTests`, `RowLocksTests`,
  `PrivateInputsTests` (08 §5)."** It needs K1.2 to carry 01's
  `JoinedPart`, `RepoRecord.part`, `FieldVisibility`, `RouteVisibility`,
  `MetricDef` and `RouteValue`, 04's rollup parser (K2.2), 09's `routesOf`, `isRouteShape` and
  `isPublicRoute`, and 07's `TrackerMetrics` for `metricVisibilityWords`
  only (port that one function last if 07 lands later).
- K3.6 (spaces): add "the store's private parts: 02's row writers over 08's
  `FieldPrivacy`, and the three selectors of C-170"; it comes after the
  Phase 2 item above.
- A second Phase 2 item, after 05's `OnboardingPresets`, `TrackerList`,
  `FolderMembers` and `Drafts.presetFields` and 06's `Permalinks` have
  landed (so after the item above, not beside it): **"08's areas:
  `AreaTemplates` and `Areas`, with `AreaTemplatesTests` and `AreasTests`
  (08 §5.4, §5.5)."** It needs K1.2 to carry 01's `FolderPartValue`,
  `RepoRecord.folderPart` and `TrackerCollection.folderPart`, 04's
  `JSFormat.namesWords` and 07's `UnitSystem`. 05's `BoardGroups`,
  `FirstRun.areaWrites` and `TrackerForm.folderChoices` read it, so it
  lands before those are finished.
- K3.6 (spaces): also "an area's private part: 02's area selectors and
  writers (`areaGateFor`, `areaMembersOf`, `areasContaining`,
  `setAreaMembers`, `createArea`, `seedArea`, `deleteFolder` and
  `restoreArea`, `dropFromAreas`, the whole load's sweep) over 08's
  `Areas`, checked against 08 §5.4.13".

**Added by the reconcile:**

- **New files for 00 §4:** none. **Renames for 00 §5:** none.
- **Pitfall for 00 §6.4:** K1.2's typed list lenses read with
  `compactMap` (`FolderPartValue.members: [String]?` drops an item that
  is a `{ uri }` object, `EntryPartValue.fields: [FieldValue]?` a
  non-object), so a rule that must see what the JS iterates reads
  `value["members"]` or `value["fields"]` raw, as 08 does (3.2, 3.5).
- **C-new / I-new:** none new or changed (the next stay C-176 and
  I-69). C-168 is built (01's C-111, K1.2); 11 uses
  C-175 and 12 C-174 as written.
- **P9.1 for 02 (no ruling):** fact 9's "this session" is the store's
  binding to one account. 02's rebind (C-127) must leave `partsAt`
  and `folderPartsAt` nil and the parts' bookkeeping and space reads
  cleared, as the web's reload does, so no hold or gate of one account
  reads "read whole" for the next. 02 already says so: §3.10's
  `switchStores(to:)` calls `store.reset()` (1.3's `resetTrackers` row)
  and then `initialize(did:handle:)` (`initTrackers`, both stamps nil).
- **Build plan (README):** the two Phase 2 items above stand. Their 09
  names are `Workout.routesOf`, `WorkoutRoute.isRouteShape` and
  `.isPublicRoute`, the 07 ones `TrackerMetrics.metricProblem` and
  `.suggestedLabel`, and "07's `UnitSystem`" is 01's (in K1.2 already).

## Update log (2026-12-25: as built)

Built (README K2.4a, K2.7a, K2.9). Corrected in place: §3.5's `templateSeedItems`,
which takes the calendar a dated goal's days need (C-31), and its note 2. The
helpers its note 8 has as private are the package's own (`FirstRun.numberWord`,
`GoalPace.cap`, `JSFormat.pluralize`, `FriendsFeed.listWords`). A goal on a
private column posts nothing to Bluesky (§2, C-243).

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: fact 21 (a part this device took away), and a goal
on a private column posts nothing to Bluesky on the web either (C-243).
