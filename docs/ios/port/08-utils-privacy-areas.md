# iOS port spec 08: utils-privacy-areas (private form columns and their parts, Areas and theirs)

Scope of this file, at web `ddecb23`:

- Private form columns (P8.3, D-26) and a workout's private route (P8.6,
  D-28), each file read in full: `src/utils/fieldPrivacy.js`,
  `src/utils/rowLocks.js`, `src/hooks/usePrivateInputLocks.js` (sections
  1.1 to 1.3, 2.1 to 2.3, 3.2 to 3.4, 5.1 to 5.3).
- Areas (P8.4, D-27): `src/utils/areas.js`, `src/constants/areaTemplates.js`
  (sections 1.4 to 1.5, 2.4 to 2.5, 3.5 to 3.6, 5.4 to 5.5, written in their
  own pass).
- Read for context, ported by other specs: in `src/state/trackerStore.js`,
  `privatePartSpace`, `partsUnreachable`, `getPartsState`, `goalHeld` and
  `routeWriteState` (02); the lexicons `to.atpota.tracker.entryPart`,
  `to.atpota.tracker.personal` and the dataset's `#field.visibility` and
  `#routeSettings` (01); `docs/SPACES.md` "Private fields";
  `docs/design/decisions.md` D-26. Cited, not read in full: the store's
  `unsavedPrivateWords`, row writers, `enqueueBatch`, `drainOrder` and
  `partDecision` (02).
- Benches: `scripts/check-private-fields.mjs` (28 groups, 2938 checks), the
  `rowLocks` and workout-lock groups of `scripts/check-checkin-flow.mjs`, and
  the part groups of `scripts/check-spaces.mjs` (the space declarations, the
  bundle's part reads, and the store's split writes; the store groups are
  02's suites, quoted in 5.3.2 as cross-checks).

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
(`trackerMetrics.metricProblem`, `trackerMetrics.suggestedLabel`), 09
(`workout.routesOf`, `route.isRouteShape`, `route.isPublicRoute`) and
`02-store.md` (the store that routes the two records, and its
`privatePartSpace`, `partsAt`, `partsState`). Other specs cite this one as
"08 `fieldPrivacy.splitRow`" and so on.

Every expected value quoted in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22 (default locale `en-US`); nothing here reads
the clock, the zone or the locale except `partFor`'s `now`, which the caller
passes.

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
   while an edit of a row with no part waits for this session's read.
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
    (`challengeCountProblem`); an off-your-profile column counts (I-new-08-1).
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
    whether anything changed compares (C-new-08-4).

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
  the route by `JSONValue` equality (C-new-08-5).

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
  question": I-new-08-1).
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
  and `InputLocks` (C-new-08-2).
- **Observing half (TrackerKit, `TrackerStore+Selectors`, owner 02):**
  three selectors beside 02's `goalHeld`, as 00 §3.18's `ownRecords` is a
  store property over 05's pure `OwnRecords.ownRecordsState`:
  `store.privateInputLocks(for:row:)`, `store.privatePartsHold(for:entries:)`
  and `store.routeHold(for:entries:)` (3.4, C-new-08-3). Each reads 02's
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

---

## 3. Swift mapping

### 3.1 Files

All under `ios/Packages/TrackerKit/Sources/TrackerKit/`. Foundation only.

| Path | Ports | Main types |
|---|---|---|
| `Util/Privacy/FieldPrivacy.swift` | `fieldPrivacy.js` | `FieldPrivacy`, `ColumnRef`, `RollupRef`, `VisibilityChoice`, `RowSplit`, `RouteDropped`, `Resplit`, `PartAction`, `PartRouteChoice`, `UnjoinedRow`, `Reading`, `ReadingInput`, `ChallengeCountProblem` |
| `Util/Privacy/RowLocks.swift` | `rowLocks.js` | `RowLocks` |
| `Util/Privacy/PrivateInputs.swift` | `usePrivateInputLocks.js` (the pure half, 2.3) | `PartsState`, `PartsHold`, `InputLock`, `InputLocks`, `PrivateInputs` |

Types this spec needs from others, all declared by 01's update in this
pass: `RepoRecord.part: JoinedPart?` and `JoinedPart` (C-new-08-1 asks 00
§3.3 to list it); `FieldVisibility`, `RouteVisibility`; `FieldDef.visibility`
and `ownVisibility`; `MetricDef`; `RouteValue`; `TrackerCollection.entryPart`.
From 02: `privatePartSpace`, `partsAt`, `partsState`, and the three
selectors of 3.4 (C-new-08-3).

Tests: `Tests/TrackerKitTests/Util/Privacy/` with `FieldPrivacyTests`,
`RowLocksTests`, `PrivateInputsTests` (5.1 to 5.3).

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
   `route.isRouteShape` and `route.isPublicRoute` on the raw value; what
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

// TrackerStore+Selectors (owner 02; proposed here, C-new-08-3): the observing half (2.3)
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

---

## 4. Port order and dependencies

| Step | Swift files | Depends on (this spec) | Depends on (other specs) |
|---|---|---|---|
| P1 | `FieldPrivacy` vocabulary, 2.1.2 to 2.1.4 | | 01 `FieldVisibility`, `RepoRecord`, `FieldDef`, `SpaceURI`, `Substrate`; 09 `workout.routesOf` |
| P2 | `PrivateInputs` types (`PartsState`, `PartsHold`, `InputLocks`) | | |
| P3 | `FieldPrivacy` split, edit, part record, join (2.1.5 to 2.1.8) | P1 | 01 `RepoRecord.part` / `JoinedPart`, `buildAtUri`, `SpaceURI.buildRecord`, `TrackerCollection.entryPart`, ISO helpers; 09 `route.isRouteShape`, `route.isPublicRoute` |
| P4 | `FieldPrivacy` audiences and routes (2.1.9, 2.1.10) | P1, P3 | 09 as P3 |
| P5 | `FieldPrivacy` totals, metrics, goals, words (2.1.11) | P1 | 04 `Rollup.parse`, `Rollup.vars`, `DatasetSchema.rollupAsts`, `DatasetSchema.fieldScales`; 07 `trackerMetrics.metricProblem`, `suggestedLabel`; 01 `Goal` |
| P6 | `FieldPrivacy` challenges, records, locks, holds (2.1.12, 2.1.13) | P1 to P5 | |
| P7 | `RowLocks` | P2 | 04 `RowDraft` |
| P8 | `PrivateInputs` (the pure half) | P2, P6 | |
| (02) | the three selectors in `TrackerStore+Selectors` | P8 | 02 `privatePartSpace`, `partsAt`, `partsState` |

Only `metricVisibilityWords` (in P5) needs 07 (`metricProblem`,
`suggestedLabel`); if 07 lands later, port it last. Readers that need this spec first:
04 (`CheckinFlow`'s privacy sentence, `Project`'s goal hold), 05
(`TrackerForm`, `TrackerPage`, `TrackerPageLog`, `HomeModel`, `BoardTiles`,
`Dashboard`, `ExportData`, `AgentInstructions`), 06 (`FeedItem`,
`FriendsFeed`, `FriendsProfile`, `ShareBoard`, `ShareText`, `Challenge`,
`SpacesView`), 07 (`MetricForm`), 09 (`WorkoutImport`), and 02's row
writers. The selectors come with 02's spaces step.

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
| entry `3kodd` fields `[null, {distance, 1}]`, part `[{hr, 9}]` | fields `[{distance, 1}, {hr, 9}, null]` |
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
aggregation: sum, period: week }` merged with `over`. `pace` = `{ key: pace,
label: Pace, basis: ratio, field: moving, over: distance }`; `ahr` = `{ key:
ahr, label: Average heart rate, field: hr, aggregation: mean }`; `kcalWeek` =
`{ key: kcal, label: Calories this week, field: kcal }`; `rides` = `{ key:
rows, label: Rides, basis: count, aggregation: count }`.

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
| (privRun, `{route: PUB}`, prior: `{ trimmed: 500, polyline: LINE }`) | JS `true` (stringify order); **Swift `false`** (C-new-08-5) |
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
`isPersonalSpaceUri` from this file (its own sections are written
separately). `src/utils/workout.js` mentions `fieldPrivacy.js` only in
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

### For 00 and the README

**New Swift files for 00 §4.1 (TrackerKit, owner 08):**

| Canonical path | Contents | Suite |
|---|---|---|
| `Util/Privacy/FieldPrivacy.swift` | `FieldPrivacy`, `ColumnRef`, `RollupRef`, `VisibilityChoice`, `RowSplit`, `RouteDropped`, `Resplit`, `PartAction`, `PartRouteChoice`, `UnjoinedRow`, `Reading`, `ReadingInput`, `ChallengeCountProblem` (`fieldPrivacy.js`) | `Tests/TrackerKitTests/Util/Privacy/FieldPrivacyTests` |
| `Util/Privacy/RowLocks.swift` | `RowLocks` (`rowLocks.js`) | `RowLocksTests` |
| `Util/Privacy/PrivateInputs.swift` | `PartsState`, `PartsHold`, `InputLock`, `InputLocks`, `PrivateInputs` (`usePrivateInputLocks.js`: the pure half; the observing half is 02's selectors, C-new-08-3) | `PrivateInputsTests` |

00 §4.6: add `FieldPrivacyTests`, `RowLocksTests`, `PrivateInputsTests`
(owner 08) to the `Tests/TrackerKitTests/Util/` row. No app-target file
(2.3: the hook has no app half).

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

**Proposed cross-spec rulings:**

- **C-new-08-1 `RepoRecord.part` in 00 §3.3.** 01's update in this pass
  declares `JoinedPart` (`uri: String`, `cid: String?`, `rkey: String`,
  `space: String?`, `value: JSONObject`, `entryFields: [JSONValue]?`,
  `lens`, `record`) and the stored property `RepoRecord.part: JoinedPart?`
  (JSON key `part`, omitted when nil; `entryFields` written as `null` when
  nil). 00 §3.3's envelope listing should show `part` and its init
  parameter, since every reader of rows must see whether a row is joined
  (fact 8) and the snapshot persists joined rows (fact 9). Two rows are
  equal only when their parts are.
- **C-new-08-2 One owner for `PartsState` and `PartsHold`.** 08's
  `Util/Privacy/PrivateInputs.swift` declares both (`PartsState(read:
  false, reachable: true)` is the default every 04, 05 and 08 parameter
  takes; `PartsHold` is `String, Sendable, Hashable, CaseIterable`). 02's
  update also lists them in `Store/Core/StoreTypes.swift`; that copy goes,
  since 04's `Project`, 05's `ExportData` and this file are pure `Util/`
  code that must not depend on a `Store/` file. 02 fills the state.
- **C-new-08-3 Three store selectors.** `TrackerStore+Selectors` (owner 02)
  gains `privateInputLocks(for:row:) -> InputLocks`,
  `privatePartsHold(for:entries:) -> PartsHold?` and
  `routeHold(for:entries:) -> PartsHold?` beside `goalHeld` (3.4), each
  calling 08's pure `PrivateInputs` with 02's `privatePartSpace`, `partsAt`
  and `partsState`. They replace the web's three hooks; the app adds no
  file. Precedent: 00 §3.18's `ownRecords` over 05's
  `OwnRecords.ownRecordsState`.
- **C-new-08-4 Identity becomes equality.** Wherever a JS util of 07, 08 or
  09 returns "the same array" or "the same object" when nothing changes,
  Swift returns an equal value and tests assert `==`; a store that must not
  publish an unchanged value compares before assigning.
- **C-new-08-5 `refusesEntryRoute`'s prior route.** Swift compares the
  stored route and the record's by `JSONValue` equality (order-insensitive)
  where the JS compares `JSON.stringify` strings. The only difference: a
  route equal by value but serialised with its keys in another order passes
  in Swift and is refused in the JS. It is the same stored route, so nothing
  can leak; `JSONObject` has no key order to compare. 02's update rules the
  same way for its `sameRecord`.

**Owner questions:**

- **I-new-08-1 Can a challenge count an off-your-profile column?** The web
  counts it (its values are in the public record anyway; the bench calls it
  "the owner's open question"). Options: (a) count it, as the web does; (b)
  refuse it as a private one is refused, with its own words. **Default: (a),
  the web's behaviour.**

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
  `FieldPrivacy`, and the three selectors of C-new-08-3"; it comes after the
  Phase 2 item above.
