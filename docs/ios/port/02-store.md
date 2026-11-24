# 02 · The store (`src/state/`) port spec

Scope: everything under `src/state/`:

| JS file | Lines | What it is |
|---|---|---|
| `src/state/trackerStore.js` | 4261 | The optimistic, offline-first store: all records of the signed-in account, every mutation, load/flush lifecycle, connected-tracker sync, auto-share, the running clock, singletons, check-ins and occurrences |
| `src/state/outbox.js` | 107 | Durable write queue (IndexedDB `tracker-outbox-v2`), keyed `did::collection::rkey` (+ space) |
| `src/state/syncStore.js` | 55 | `{ online, pending, syncing, waited }` for the sync words; owns the online flag, signed in or out |
| `src/state/spaceStore.js` | 390 | atproto Spaces capability + membership (one-directional, trackerStore imports it) |
| `src/state/checkinDevice.js` | 338 | Device-local check-in settings (times, window, remind), Later, Let go, keyboard-shortcut flag |
| `src/state/shareStore.js` | 63 | Device-local auto-share bookkeeping (cadence counters, first-post flag, milestone latches) |
| `src/state/toastStore.js` | 83 | Toast queue; per-toast timers that hold while focused or pointed at; a toast with an action lives at least 8 s |
| `src/state/celebrationStore.js` | 93 | One pending celebration + nested holds + retraction |
| `src/state/loadErrorStore.js` | 41 | Counts the screens drawing their own failed-load card. Owned by 11 (`LoadErrorCenter`); this spec says only where the store meets it (§1.2) |
| `src/state/notificationStore.js` | 83 | AppView notifications + last-seen read state |
| `src/state/onboardingStore.js` | 32 | Manual replay flag for first run |
| `src/state/uiStore.js` | 50 | Bluesky composer hand-off registry (queue of 5) |
| `src/state/router.js` | 21 | navigate()/location bridge (app-target only in Swift) |

Everything here was read in full. Pure helpers the store calls that live in other
scopes (utils/services) are named with their JS path; their own port specs own
them. A few that are welded to store semantics (`utils/checkinFlowMerge.js`,
`utils/tid.js` deterministic rkeys, `utils/spaceUri.js`, `constants/spaces.js`,
`analytics.findSessionConflicts`, `utils/checkin.js#withoutDeviceFields`) are
restated here where the store's behaviour depends on their exact output.

**Note on substrates:** the code has SIX tracker substrates, not five:
`TRACKER_SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']`
(CLAUDE.md predates `game`). Every per-substrate loop in the store uses this list.

---

## 0. The design in one page (read first)

1. **One mutable state object, replaced on every `set(patch)`**, plus a set of
   module-level private variables (agent, did, handle, generations, journals,
   caches). In Swift: one `@MainActor @Observable final class TrackerStore`;
   the observed properties are the state keys; the private variables are
   `@ObservationIgnored` stored properties.
2. **Every mutation is optimistic and offline-first**: (a) update in-memory state
   synchronously, (b) `persist()` a whole-state JSON snapshot keyed by DID
   (cold-paint cache), (c) enqueue one durable op per PDS record into the outbox,
   (d) a debounced (200 ms) background `flush()` drains the outbox to the PDS
   while online. Nothing is ever rolled back on a transient failure.
3. **Outbox ops coalesce by key** `did::collection::rkey` (or
   `did::space::collection::rkey` for a permissioned-space record): a newer op on
   the same record replaces the older one (last write wins). Each op has a
   unique `id` so the drain only deletes the exact op it wrote (`deleteOpIf`).
4. **Drain rules**: ops are written oldest `ts` first, one at a time. A
   *retryable* error (offline, no status, 5xx, 408, 429, the two session-401
   codes, `VALIDATION_TRANSIENT_ERROR`) stops the drain with that op and the rest
   still queued. Any other error is *permanent*: the op is dropped. The puts a
   pass drops are said in ONE toast ("A change couldn’t be saved and was
   reverted." or "{n} changes couldn’t be saved and were reverted.", its count
   running on while that toast is up), a dropped put of a tracker record is
   remembered as *refused* (`state.refused`, §1.18), and the pass reloads, also
   when a later op stops it to retry. A public `put` whose record names a space
   URI anywhere is dropped unsent (the leak backstop).
5. **`resync()` = `await flush()` then `await load()`** (order matters). `load()`
   reads every collection in parallel; a failed read keeps what the store had for
   that collection (a *partial* load); a failed entries read fails the whole load.
   Local writes that were still queued, or flushed after the load began, are laid
   back over the result (journal + overlay) so a load can never erase a write
   made while it was in flight; a dropped write is not laid back (the drop
   forgets its journal entry, and the reload it triggers reads the PDS copy
   back). After a
   failed first load (`status: 'error'`), a load keeps `'error'` and says
   `retrying` while it runs, so the app stays up instead of going back to the
   boot screen. With nothing painted (`'loading'`) the preferences record is
   published as soon as its own read lands.
6. **Singletons** (`preferences`, `progress`, `referral`, `profile`, `checkins`,
   rkey `self`) are merge-written; a merge over a value that was never confirmed
   would wipe the PDS record, so writers refuse (or read first) unless the
   singleton is *known* (`state[slice] != null || known.has(slice)`).
7. **The running clock** is the `to.atpota.tracker.timer/self` singleton (public
   tracker) or device-local only (tracker in a space). One global clock; stop
   commits a time-session entry. `load()` resolves the clock against the outbox
   (`resolveClock`) so a stale PDS read can never stop/resurrect a clock.
8. **The leak rule** (atproto Spaces): a record kept in the public repo must never
   store a space URI. Destination of a child record is inferred from the parent
   URI it names (`tracker`, `challenge`, `subject`), and only into a space whose
   type declares that collection.
9. **Swift concurrency maps 1:1 onto the JS model**: JS runs single-threaded and
   interleaves only at `await`. A `@MainActor` class with `async` methods has the
   same property (code between suspension points is atomic; reentrancy happens
   only at `await`). Every generation/sequence/epoch guard in the JS exists to
   handle that reentrancy and must be ported as is.
10. **No account, no mutation** (D-22, the signed-out public pages): with no
    signed-in DID every mutation a page can reach returns its failure value
    BEFORE any optimistic change (`noAccount`, §1.19), so a visitor never sees
    a follow, like, reply or log that never happened. Nothing is queued,
    toasted or persisted.

---

## 1. Inventory

### 1.1 `trackerStore.js` module-level private state

| JS name | Type / initial | Purpose |
|---|---|---|
| `agent` | `null` | The XRPC agent (`oauthClient.agent`, BFF-proxied) |
| `did` | `null` | Signed-in DID |
| `myHandle` | `null` | Signed-in handle (share text, referral `ref`) |
| `loadedFor` | `null` | DID the store was initialised for (idempotence) |
| `_listenersAttached` | `false` | window online/offline listeners attached once per page |
| `sessionGen` | `0` | Bumped by `resetTrackers` (and by binding another account via reset); every async path captures it and drops its result if it changed |
| `INITIAL_STATE` / `state` | see 1.2 | The observed state |
| `known` | `new Set()` | Singleton slices whose value the PDS confirmed (record or absent) this session, or as of the snapshot |
| `_occSeen` | `new Map()` | Check-in occurrence rkey → value as this device last saw it on the PDS (merge base) |
| `stopping` | `null` | Single-flight promise for `stopClock` |
| `timerEpoch` | `0` | Bumped on every LOCAL running-clock change; `load()` compares |
| `listeners` | `Set` | Subscribers (React `useSyncExternalStore`) |
| `_lastResyncAt` | `0` | ms of the last `resync()` start (foreground throttle) |
| `writeClock` | `0` | Ticks on each journaled flush while a load is active |
| `journal` | `Map<opKey, {op, done}>` | Every op as queued; `done` = writeClock at flush, `Infinity` while queued |
| `activeLoads` | `Map<token, mark>` | Loads in flight → writeClock at their start |
| `_loadToken` | `0` | Load token counter |
| `loadSeq` / `appliedLoadSeq` | `0` / `0` | Newest load to land wins |
| `_lastSpaceKey` | `null` | Last seen `${supported}:${spaceUris.join('\|')}` |
| `_spaceTrackerReads` | `Map<spaceUri, Set<nsid>>` | Tracker collections the last applied load read per space |
| `_spaceFailStreak` | `Map<spaceUri or '*', n>` | Consecutive failed loads per space (`'*'` = whole space fetch) |
| `SPACE_FAIL_LIMIT` | `3` | After 3 failing loads a space's read is accepted as is |
| `_syncing` | `Set<trackerUri>` | Connected-tracker syncs in flight (de-dupe) |
| `_flushP` | `null` | In-flight drain promise (re-entrant callers get it) |
| `_flushTimer` | `null` | 200 ms debounce timer |
| `_opSeq` | `0` | op id counter |
| `_counterState` | `Map<"uri::date", {value, chain}>` | Counter tap accumulators |
| `_confirming` | `Map<slice, Promise<bool>>` | In-flight singleton confirm reads |
| `retries` | `0` | Loads in flight that started from `status: 'error'`; `state.retrying` is true while it is above 0 (§2.5) |
| `_dropped` | `{ id: 0, count: 0, uris: [] }` | The dropped-write toast on screen: its toast id, the count it says, the refused tracker URIs it counts (§1.18) |
| `_refused` | `Map<opKey, trackerUri>` | Tracker puts the server refused for good this session (§1.18) |
| `_deletedTrackers` | `Set<trackerUri>` | Trackers deleted this session; a late refusal of one stands for nothing (§1.18) |
| `_claimed` | `Set<trackerUri>` | Refusals a screen has claimed; the drain leaves them out of the dropped-write toast (§1.18) |
| `TRACKER_RECORD_COLLECTIONS` | `Set` of the six tracker NSIDs | Which dropped puts count as a refused tracker |
| `noAccount` | `() => !did` | The no-account guard (§1.19) |

Constants (verbatim):

```js
const FOREGROUND_RESYNC_MIN_MS = 30 * 1000
const SPACE_FAIL_LIMIT = 3
const MAX_CHECKINS = 32
const MAX_CHECKIN_TRACKERS = 64
const MAX_OCCURRENCE_ENTRIES = 128
const MAX_PAUSES = 64
const CHECKIN_NAME_MAX = 64 // graphemes, clamped by code point
export const PROMPT_MAX = 120 // graphemes, clamped by code point (lexicon `prompt`)
const CHECKIN_ID_RE = /^[a-z0-9][a-z0-9-]{0,31}$/
const ISO_DATE_RE = /^\d{4}-\d{2}-\d{2}$/
const KNOWN_SCHEDULE_KINDS = ['anytime', 'times', 'random', 'count']
const PARENT_URI_FIELDS = ['tracker', 'challenge', 'subject']
const cacheKey = (d) => `tracker-cache-v2-${d}`
// flush debounce: setTimeout(..., 200)
const droppedWords = (count) => (count === 1 ? 'A change couldn’t be saved and was reverted.' : `${count} changes couldn’t be saved and were reverted.`)
```

`LEAK_REFUSED` (verbatim, curly apostrophes):

```js
const LEAK_REFUSED = {
  folder: 'A tracker in a private space can only be in a folder in the same space.',
  widget: 'Trackers in a private space can’t be added to a dashboard yet.',
  milestone: 'A project can only link to a private tracker kept in the same space.',
  challenge: 'Only a tracker kept in the same place as the challenge can join it.',
  like: 'Likes aren’t available in a private space yet.',
  comment: 'Replies aren’t available in a private space yet.',
}
```

`NOT_LOADED` (verbatim):

```js
const NOT_LOADED = {
  preferences: 'Your settings haven’t loaded yet. Try again in a moment.',
  profile: 'Your profile hasn’t loaded yet. Try again in a moment.',
  checkins: 'Your check-ins haven’t loaded yet. Try again in a moment.',
}
```

Collection → slice maps (verbatim):

```js
const C_ = svc.TRACKER_COLLECTIONS
const SUBSTRATE_OF = Object.fromEntries(svc.TRACKER_SUBSTRATES.map((s) => [C_[s], s]))
const LIST_SLICE = {
  [C_.folder]: 'folders',
  [C_.challenge]: 'challenges',
  [C_.challengeParticipant]: 'participations',
  [C_.follow]: 'follows',
  [C_.like]: 'likes',
  [C_.block]: 'blocks',
  [C_.dashboard]: 'dashboards',
  [C_.dashboardWidget]: 'widgets',
  [C_.checkin]: 'checkinRecords',
}
const SINGLETON_SLICE = {
  [C_.preferences]: 'preferences',
  [C_.progress]: 'progress',
  [C_.referral]: 'referral',
  [C_.profile]: 'profile',
  [C_.checkins]: 'checkins',
}
const SINGLETON_LOADERS = { preferences, progress, referral, profile, checkins } // svc.load*
```

`TRACKER_COLLECTIONS` (from `services/trackerService.js`, NS = `to.atpota.tracker`):
`number, time, list, dataset, game, project, entry, folder, challenge,
challengeParticipant, comment, follow, like, block, dashboard,
dashboardWidget = to.atpota.tracker.dashboard.widget, preferences, progress,
referral, profile, timer, checkins (setup singleton), checkin (one occurrence)`.
The two check-in NSIDs differ by one letter: always go through the constants.

### 1.2 The state shape (`INITIAL_STATE`, verbatim)

```js
{ status: 'idle', trackers: [], entriesByTracker: {}, folders: [], challenges: [],
  participations: [], follows: [], likes: [], blocks: [], dashboards: [], widgets: [],
  preferences: null, progress: null, referral: null, profile: null,
  runningTimer: null, timerConflicts: [], pendingReferrer: null,
  checkins: null, checkinRecords: [], loadedAt: null, settledAt: null, error: null,
  retrying: false, refused: [] }
```

| Key | Type | Notes |
|---|---|---|
| `status` | `'idle'\|'loading'\|'ready'\|'error'` | `ready` from a snapshot paint OR a landed load. `error` only from a failed load with nothing painted (no snapshot); it stays `error` through every retry until one lands |
| `trackers` | `TrackerRow[]` | `{ substrate, uri, cid, rkey, space?, value }`, sorted newest first (`byNewest`) |
| `entriesByTracker` | `{ [trackerUri]: EntryRow[] }` | Each list sorted `byEntryTime`. After a load a tracker with no entries has NO key (the overlay also deletes a key its deletes empty, and `deleteTracker` deletes the key), but the optimistic deletes (`clearDay`, `deleteTimeEntry`, `deleteListEntry`, `deleteRow`, `deleteGameSession`, a connected sync that removes every auto day) leave an empty array `[]` under the key until the next load. Readers must treat a missing key and `[]` alike. Optimistic rows are `{ rkey, value }` (no `uri`, no `cid`); loaded rows `{ uri, cid, rkey, value }` |
| `folders`, `challenges`, `participations` | `Row[]` | `{ uri, cid, rkey, space?, value }`, newest first |
| `follows`, `likes`, `blocks`, `dashboards`, `widgets` | `Row[]` | `{ uri, cid, rkey, value }`, newest first (public repo only) |
| `preferences`, `progress`, `referral`, `profile`, `checkins` | `Row \| null` | rkey `'self'`; `null` = absent OR not read (see `known`) |
| `runningTimer` | `{ trackerUri, startedAt, category, note } \| null` | `category`/`note` are `string \| null` |
| `timerConflicts` | `[{ trackerUri, startedAt, sessions: [{ rkey, endedAt, seconds }] }]` | from `findSessionConflicts` |
| `pendingReferrer` | `{ did, ref } \| null` | resolved `?ref=` code awaiting the user's yes/no |
| `checkinRecords` | `Row[]` | occurrence records, sorted `byOccurrence` |
| `loadedAt` | `ms \| null` | last load this session whose EVERY read came back (never from the snapshot) |
| `settledAt` | `ms \| null` | last load this session that came back at all (complete, partial or failed) |
| `error` | `string \| null` | message of a failed first load; a retry that fails again replaces it with its own message |
| `retrying` | `bool` | true while a load that started from `status: 'error'` runs (any number at once; false when the last ends) |
| `refused` | `string[]` | at:// URIs (space form for a tracker in a space) of trackers whose put the server refused for good this session: `[...new Set(_refused.values())]`, so de-duplicated, in the order their outbox keys were noted; a new array on every change (§1.18) |

Consumers: `utils/onboarding.js#needsOnboarding` requires `status==='ready' &&
loadedAt && online`; `app/gate.js#awaitingFirstLoad` holds an empty snapshot until
`loadedAt || settledAt`. Many screens treat `settledAt` as "the PDS has answered".
`app/gate.js#gatePhase` boots only on `'idle'`/`'loading'`, so `'error'` (with or
without `retrying`) keeps the app up and an open flow keeps its draft
(check-shell: `{ status: 'error', retrying: true }` → `'ready'`).
`app/gate.js#bootChrome` reads `preferences.value.onboardedAt` while the
status is `'loading'` (11; the store publishes that record early, §2.5).
The failed-first-load toast (`app/effects/LoadErrorPrompt.jsx`, 11) shows on
`status === 'error' && !retrying` while no screen draws its own card
(`loadErrorStore.js`, 11's `LoadErrorCenter.cardShown`); its Try again calls
`refresh()`. Every Try again over a store load (`hooks/useLoadRetry.js`,
`screens/shared/MissingRecord.jsx#TryAgainButton`, `screens/groups/OwnUnknown.jsx`)
is busy while its own press runs OR `retrying` is true. A tracker's page and
its settings read `refused` to say "This tracker wasn’t saved" instead of
"gone" (12; `screens/tracker/Tracker.jsx`, `TrackerSettings.jsx`).

### 1.3 Lifecycle and sync

| JS | Signature | Behaviour |
|---|---|---|
| `initTrackers` | `(agent, did, handle)` | No-op without agent/did. If `loadedFor` is another DID → `resetTrackers()`. Sets agent/did/handle (handle only if truthy). If `loadedFor === did` → return. `loadedFor = did`; `initCheckinDevice(did)`. Snapshot: if `cached && cached.trackers` (an empty array is truthy) → `known` = cached `known` filtered to the five singleton slice names; set `status: 'ready'`, every cached slice (missing arrays → `[]`, missing singletons/clock → `null`), `timerConflicts = findSessionConflicts(cached.entriesByTracker or {})`, `loadedAt: null, settledAt: null, error: null`. No snapshot → `set({ ...INITIAL_STATE, status: 'loading' })`. Attach connectivity listeners once. `outbox.countOps(did).then(n => setSync({ pending: n, online: isOnline() }))`. `resync()` (not awaited) |
| `resetTrackers` | `({ forgetSnapshot = false } = {})` | If `forgetSnapshot && did`: remove the snapshot, `forgetCheckinDeviceAccount(did)`. `sessionGen++`; clear agent/did/handle/loadedFor/stopping; clear flush timer + `_flushP`; clear `_counterState`, `_syncing`, `journal`, `activeLoads`; `_lastSpaceKey=null`; `_lastResyncAt=0`; `known=new Set()`; `_occSeen.clear()`; `_confirming.clear()`; `_spaceTrackerReads=new Map()`; `_spaceFailStreak=new Map()`; `_refused.clear()`; `_claimed.clear()`; `_deletedTrackers.clear()`; `_dropped = { id: 0, count: 0, uris: [] }`; `retries = 0`; `initCheckinDevice(null)`; `set({...INITIAL_STATE})` (so `retrying: false`, `refused: []`); `setSync({pending:0, syncing:false})`. The outbox is KEPT (keyed by DID; drains next sign-in) |
| `attachConnectivityListeners` | private | `online` → `if (agent && did) resync()`. Nothing else: the online flag itself is `syncStore.js`'s, whose own `online`/`offline` listeners attach at module load (signed in or out) and run first, so the flag is already true when the resync starts (§1.17) |
| `resync` | `async ()` (private; exported as `refresh`) | `_lastResyncAt = Date.now(); await flush(); await load()` |
| `startForegroundResync` | `({ minIntervalMs = 30000 } = {}) → stop()` | On `visibilitychange` to visible (or `pageshow` with `persisted`): if agent && did && online && `Date.now() - _lastResyncAt >= minIntervalMs` → `resync()` |
| `useForegroundResync` | hook | mounts the above once |
| `load` | `async ()` | §2.5 |
| `flush` | `() → Promise` | No agent/did → resolved. Re-entrant: returns the in-flight `_flushP` (callers awaiting it really wait). Else `_flushP = _drainOutbox().finally(clear if same)` |
| `scheduleFlush` | private | If a timer is pending, nothing; else `setTimeout(flush, 200)` |
| `_drainOutbox` | private async | §2.4 |
| `bumpPending` | private | `setSync({pending: await countOps(did)})`, on error `setSync({pending: getSync().pending})` |
| `newOpId` | private | `${Date.now().toString(36)}-${(++_opSeq).toString(36)}-${Math.random().toString(36).slice(2, 8)}` |
| `enqueue` | `async (op)` | No `op.did` → return (signed out). Assign id. `journalWrite(op)` BEFORE the first await. `await outbox.addOp(op)`; on failure `journalForget(op)`, toast `'Couldn’t queue an offline change.'` (`'error'`), return. `await bumpPending(); scheduleFlush()` |
| `enqueuePut` | `(collection, rkey, record, space = null)` | `dest = space \|\| inferSpace(collection, record)`; op `{ key: opKey(did, collection, rkey, dest), did, type:'put', collection, rkey, record, space: dest, ts: Date.now() }` |
| `enqueueDelete` | `(collection, rkey, space = null)` | op `{ key: opKey(did, collection, rkey, space), did, type:'delete', collection, rkey, space, ts }` (no inference) |
| `enqueueDeletes` | `async (collection, rkeys, space = null)` | Empty or no did → return. Builds all ops (ids now), journals all, ONE `outbox.addOps(ops)`; failure → forget all + same toast. Then `bumpPending`, `scheduleFlush` |
| `persist` | private | No did → nothing. `localStorage[tracker-cache-v2-<did>] = JSON.stringify({trackers, entriesByTracker, folders, challenges, participations, follows, likes, blocks, dashboards, widgets, preferences, progress, referral, profile, runningTimer, checkins, checkinRecords, known: [...known]})`; errors swallowed |
| `readCache` | private | parse or null |

### 1.4 Load internals

| JS | Signature | Purpose |
|---|---|---|
| `journalWrite(op)` | | `journal.set(op.key, { op, done: Infinity })` |
| `journalFlushed(op, dropped=false)` | | If the journal entry is not this op (`j.op.id !== op.id`) → return. If `dropped` or no load active → delete; else `j.done = ++writeClock` |
| `journalForget(op)` | | delete if the journal holds this exact op id |
| `beginLoad()` | `→ token` | `activeLoads.set(++_loadToken, writeClock)` |
| `endLoad(token)` | | delete token; `floor = activeLoads.size ? min(marks) : writeClock`; delete every journal entry with `done <= floor` |
| `localWritesFor(token, queuedOps)` | `→ Map<key, {op, queued}>` | §2.6 |
| `overlayLocalWrites(slices, local)` | `→ slices` | §2.6 |
| `byNewest(a, b)` | | `String(b.value?.updatedAt \|\| b.value?.createdAt \|\| '').localeCompare(String(a.value?.updatedAt \|\| a.value?.createdAt \|\| ''))` |
| `clockFrom(v)` | | `v?.tracker ? { trackerUri: v.tracker, startedAt: v.startedAt, category: v.category \|\| null, note: v.note \|\| null } : null` |
| `sameClock(a, b)` | | same `trackerUri` and same `startedAt` |
| `resolveClock(timerRec, timerLocal, epochAtStart)` | `→ { running, handoff?, dropSingleton? }` | §2.8 |
| `settleClock({handoff, dropSingleton})` | | `dropSingleton` → `enqueueDelete(timer,'self')`; `handoff` → `commitClockAt(handoff.running, handoff.endedAt)` (both fire-and-forget) |
| `commitClockAt(running, endedAt)` | async | tracker = current(running.trackerUri); none or archived → return; `Date.parse(endedAt) - Date.parse(startedAt) >= 1000` else return; `addTimeEntry(tracker, {startedAt, endedAt, category, note})` |
| `mergeSpaceData(base, read)` | async `→ {trackers, entriesByTracker, folders, challenges, participations, partial}` | §2.10 |
| `withHeldSpaceRecords(base)` | | base + every space record already in state (trackers re-sorted byNewest; entries for space-URI trackers copied over) |
| `subscribeSpaces(...)` handler | module top level | §2.10 |

### 1.5 Spaces and the leak rule

| JS | Signature | Purpose |
|---|---|---|
| `namesSpace(v, depth=0)` | `→ bool` | string → `isSpaceUri(v)`; non-object/null or `depth > 16` → false; else any value (object values or array items) recursively |
| `canReference(dest, uri)` | exported `→ bool` | `target = spaceOfUri(uri)`; `!target \|\| target === (dest \|\| null)` |
| `spaceOf(record)` | exported | `record?.space \|\| spaceOfUri(record?.uri) \|\| null` |
| `inferSpace(collection, record)` | private | For field in `['tracker','challenge','subject']` in that order: if the field is a string with a space: return that space iff `spaceAcceptsCollection(parseSpaceUri(space).type, collection)`, else return `null` (the FIRST space-naming parent decides; it does not keep looking). No parent names a space → `null` |

`spaceAcceptsCollection(type, collection)` (constants/spaces.js):
personal (`to.atpota.tracker.personal`) accepts `number, time, list, dataset,
game, project, entry, folder`; group (`to.atpota.tracker.group`) accepts
`challenge, challengeParticipant, number, time, list, dataset, game, project,
entry, folder, comment`. Space URIs: `at://{authority}/space/{type}/{skey}` and
records `…/{skey}/{authorDid}/{collection}/{rkey}`; `isSpaceUri(u)` is
`u.startsWith('at://') && u.slice(5).split('/')[1] === 'space'`.

### 1.6 Connected trackers (auto-tracking)

| JS | Signature | Returns |
|---|---|---|
| `syncConnectedTracker` | `async (tracker, { history = false } = {})` | `{ ok, capped?, changed? }` (§2.11) |
| `syncAllConnections` | private `async (trackers)` | sequentially forward-syncs every `hasConnection` tracker |
| `refreshConnection` | `(tracker)` | `syncConnectedTracker(tracker, { history: false })` |
| `backfillConnectedTracker` | `async (tracker)` | history sync; if ok → `updateTracker(tracker, { connection: { ...(current connection \|\| tracker.value.connection), backfilledAt: nowIso() } })` |
| `backfillWithFeedback` | `async (tracker)` | toasts the result (§2.11) |
| `previewConnection` | `(connection, scale = 0)` | no agent/did/collection → `null`; else `connSvc.previewConnection(agent, did, connection, scale)` → `{ records, entries, capped }` |
| `fetchRepoCollections` | `()` | no agent or no did → `[]`; else `connSvc.listRepoCollections` (null when the read failed) |
| `fetchSampleFields` | `(collection)` | no agent, did or collection → `{ sample: null, fields: [] }`; else `connSvc.fetchSampleFields(agent, did, collection)` |
| `connectTracker` | `async (tracker, connection)` | §2.11 |
| `disconnectTracker` | `async (tracker)` | `updateTracker(tracker, { connection: undefined })` (entries kept) |

### 1.7 Auto-share (Bluesky accountability)

| JS | Signature | Purpose |
|---|---|---|
| `logShareContent` | private `(tracker, { note, event='log', valueScaled, share })` | `accountabilityPost({ name, substrate, event, figure: logShareFigure(cur, entries, { valueScaled: valueScaled ?? null }), note, share: share \|\| v.share \|\| null, handle: myHandle, ref: myHandle \|\| did })` → `{ message, embed, link, ogImageUrl }` |
| `maybeAutoShare` | private async `(tracker, { isNew, note, valueScaled, prevMaxScaled })` | §2.12 |
| `maybeAutoShareMilestone` | private async `(tracker)` | §2.12 |
| `saveShareConfig` | `(tracker, cfg)` | `updateTracker(tracker, { share: cfg && cfg.enabled ? cfg : { ...(cfg \|\| {}), enabled: false } })` |
| `markTrackerShared` | `(trackerUri)` | `shareStore.markSharedBefore(did, trackerUri)` |
| `setAutoShareEnabled` | `(enabled)` | `savePreferences({ autoShareEnabled: !!enabled })` |
| `isAutoShareEnabled` | `()` | `preferences.value.autoShareEnabled !== false` |
| `setHaptics` | `(enabled)` | `savePreferences({ haptics: !!enabled })` |
| `previewTrackerShare` | `(tracker, { share, visibility } = {})` | `content = logShareContent(tracker, { share })`; payload `{ kind:'log', subject: tracker?.uri, trackerUri: tracker?.uri, message, embed, link, ogImageUrl }`; `if (visibility === 'public' \|\| visibility === 'unlisted') payload.visibility = visibility`; `openBskyCompose(payload)`. No cadence/first-run bookkeeping |

### 1.8 Entry actions (one row per export)

Common record skeleton for every entry: `{ $type: 'to.atpota.tracker.entry',
tracker: tracker.uri, trackerKind: <substrate>, date, …, visibility:
tracker.value?.visibility || 'unlisted', createdAt: nowIso() }`. Every put goes
through `enqueuePut(entry, rkey, record)` and so infers its space from
`record.tracker`. Every delete passes `spaceOf(tracker)` explicitly.

The no-account guard (§1.19) comes before every guard in this table and in
§1.9 to §1.13: a mutation it lists returns its failure value first, and the
rest refuse signed out through a listed callee or their own guards. The Guards
columns below list what follows it.

| Export | Signature | Guards | Optimistic set | Outbox | After |
|---|---|---|---|---|---|
| `logNumber` | `async (tracker, value, opts = { op?, date?, note? }) → {ok}` | `!usesDayRkey` → `{ok:false}` silently; `refuseArchived`; connected → toast "It logs itself…"; then (after computing the `op: 'add'` sum) `checkGuardrail` on the final value → toast its message, `{ok:false}`, nothing written | upsert by date (`upsertEntryByDate`) of `{rkey, value: record}` | put `entry/<deterministicEntryRkey(uri,date)>` | `maybeAutoShare(tracker, {isNew: no prior entry that date, note, valueScaled: next, prevMaxScaled: allTimeMaxScaled(priorList)})` |
| `applyPreset` | `(tracker, preset, note) → Promise` | `!preset \|\| preset.value == null` → resolved | via `logNumber(tracker, preset.value, { op: preset.op === 'add' ? 'add' : 'set', note: trimmed note if non-blank else preset.note })` | | |
| `clearDay` | `async (tracker, date?)` | `!usesDayRkey` → return; connected → return (silent) | remove the date's entry; `_counterState.delete(uri::d)` | delete `entry/<dayRkey>` (space = `spaceOf(tracker)`) | |
| `editDay` | `async (tracker, date, value, opts = { note? }) → {ok}` | `!usesDayRkey` → `{ok:false}`; connected → toast + `{ok:false}`; guardrail. NO archived check | upsert | put day rkey | no auto-share |
| `tapToggle` | `(tracker, entries, opts = { note? })` | | `today = todayValueScaled(entries) \|\| 0`; `haptic(today >= 1 ? 'light' : 'medium')`; `today >= 1 ? clearDay(tracker) : logNumber(tracker, 1, { note })` | | |
| `untapToggle` | `(tracker, entries)` | | `clearDay(tracker)` | | |
| `stepCounter` | `(tracker, delta = 1, opts = { date?, note? }) → Promise<{ok, value?}>` | `!usesDayRkey`, archived, connected (toast) → `{ok:false}` | §2.13 | put day rkey (coalesced) | auto-share on a new day only |
| `addTimeEntry` | `async (tracker, { startedAt, endedAt, category, note, durationSeconds }) → {ok, rkey}` | substrate !== 'time' → `{ok:false}`; archived; invalid dates → `{ok:false}` | append + sort | put `entry/<TID>` | `maybeAutoShare(tracker, { isNew: true, note: body, valueScaled: value })`. Does NOT recompute `timerConflicts` |
| `editTimeEntry` | `async (tracker, entry, { startedAt, endedAt, category, note }) → {ok}` | no `entry.rkey` → `{ok:false}`; invalid dates → `{ok:false}`. NO archived check | replace by rkey; recompute `timerConflicts` | put same rkey | |
| `deleteTimeEntry` | `async (tracker, entry)` | no rkey → return | filter by rkey; recompute `timerConflicts` | delete rkey (space of tracker) | |
| `addListEntry` | `async (tracker, { text, title, choice, date, images }) → {ok, rkey}` | trimmed text and choice both empty → `{ok:false}`; archived | append + sort | put TID | `maybeAutoShare(tracker, { isNew: true, note: body })` |
| `editListEntry` | `async (tracker, entry, { text, title, choice, images }) → {ok}` | no rkey; resulting body and pick both empty → `{ok:false}` | replace by rkey | put same rkey | |
| `deleteListEntry` | `async (tracker, entry)` | no rkey → return | filter | delete rkey | |
| `addRow` | `async (tracker, { fields, date, note, images }) → {ok, rkey}` | archived; no field with `key != null` → `{ok:false}` | append + sort | put TID | `maybeAutoShare(tracker, { isNew: true, note: body })` |
| `editRow` | `async (tracker, entry, { fields, note }) → {ok}` | no rkey | replace | put same rkey | |
| `deleteRow` | `async (tracker, entry)` | no rkey | filter | delete | |
| `startGameSession` | `async (tracker, { opponent, date }) → {ok, rkey}` | archived | upsert by rkey (`putGameSession`) | put TID | |
| `addGameRound` | `async (tracker, session, round) → {ok}` | session not in state → `{ok:false}` | rounds + total | put same rkey | |
| `editGameRound` | `async (tracker, session, index, round) → {ok}` | idem | | | |
| `deleteGameRound` | `async (tracker, session, index) → {ok}` | idem | re-index | | |
| `endGameSession` | `async (tracker, session, { result }) → {ok}` | idem | endedAt + result | | `maybeAutoShare(tracker, { isNew: true })` |
| `setGameResult` | `async (tracker, session, result) → {ok}` | idem | result only | | |
| `setGameOpponent` | `async (tracker, session, opponent) → {ok}` | idem | opponent only | | |
| `deleteGameSession` / `cancelGameSession` | `async (tracker, session)` | no rkey → return | filter | delete | |
| `logGameSession` | `async (tracker, { rounds, opponent, result, date }) → {ok, rkey}` | archived | upsert | put TID | `maybeAutoShare(tracker, { isNew: true })` |
| `restoreEntry` | `async (tracker, entry)` | no rkey/value, or rkey already present → return | append, sort by `createdAt \|\| rkey` (NOT byEntryTime); recompute conflicts only when `entry.value.trackerKind === 'time'` | put `entry.rkey` with `entry.value` | |
| `setEntryVisibility` | `async (tracker, entry, visibility) → {ok}` | no rkey/value → `{ok:false}`; already that visibility → `{ok:true}` no write | `vis = visibility === 'public' ? 'public' : 'unlisted'` | put same rkey | |

### 1.9 Running clock

| Export | Signature | Behaviour |
|---|---|---|
| `isLocalClock` | `(running = state.runningTimer) → bool` | `isSpaceUri(running?.trackerUri)` |
| `localClockOrphaned` | private `(running) → bool` | §2.8 |
| `settleLocalClock` | `async () → bool` | not local → true; `await stopClock()`; `return !isLocalClock()` |
| `putRunningTimer` | private `async (running)` | `bumpTimerEpoch()`; local clock → return (no write); else put `timer/self` `{ $type, tracker, startedAt, createdAt: startedAt, category?, note? }` |
| `clearRunningTimer` | private `async ()` | `local = isLocalClock(state.runningTimer)`; `bumpTimerEpoch()`; `set({runningTimer:null})`; persist; `!local` → delete `timer/self` |
| `startClock` | `async (tracker, { category, note } = {}) → priorResult` | no `tracker.uri` → `null`. `prior = state.runningTimer ? await stopClock() : null`; if a clock still runs (prior couldn't commit) → return `prior`. `running = { trackerUri, startedAt: nowIso(), category: category ?? null, note: note ?? null }`; set; persist; `putRunningTimer`; return `prior` |
| `stopClock` | `() → Promise<result \| null>` | single-flight (§2.8) |
| `cancelClock` | `async ()` | no clock → return; `clearRunningTimer()` |
| `restoreClock` | `async (running) → {ok}` | refuse when a clock runs, or no trackerUri, or `startedAt` doesn't parse; set `{trackerUri, startedAt, category ?? null, note ?? null}`; persist; `putRunningTimer` |
| `setClockCategory` / `setClockNote` | `(value)` | no clock → return; set field (`?? null`); persist; `putRunningTimer` (fire-and-forget) |
| `resolveTimerConflict` | `async (trackerUri, dropRkeys = [], { keep } = {}) → {ok}` | tracker missing → `{ok:false}`; `keep` given but not among entries → recompute conflicts, `{ok:false}` (deletes nothing); else `deleteTimeEntry` each found drop rkey, recompute, `{ok:true}` |
| `useClock` / `useTimerConflicts` | hooks | `{ running }` / `timerConflicts` |

### 1.10 Projects

| Export | Signature | Behaviour |
|---|---|---|
| `stripLinkedDone` | private | rows with `trackerUri` lose `done`/`doneAt` |
| `keepReachableLinks` | private `(milestones, space)` | a row whose `trackerUri` can't be referenced from `space` → `{ ...rowWithoutTrackerUri, done: false }` |
| `putProject` | private `(tracker, milestones)` | `record = { ...tracker.value, milestones: stripLinkedDone(keepReachableLinks(ms, spaceOf(tracker))), $type: project, updatedAt: nowIso() }`; replace tracker value in state; persist; `enqueuePut(project, tracker.rkey, record, spaceOf(tracker))` |
| `refuseLink` | private `(project, trackerUri)` | can't reference → toast `LEAK_REFUSED.milestone` (`'error'`), true |
| `toggleMilestone` | `(tracker, milestoneId) → Promise` | archived (`refuseArchived`, so it toasts `This tracker is archived. Unarchive it to log.`) → `{ok:false}`; an id that matches no row still rewrites the record unchanged (fresh `updatedAt`, haptic `'light'`); linked target → toast 'This milestone completes automatically from its linked tracker.' `{ok:false}`; `haptic(becomingDone ? 'medium' : 'light')`; flip `done`, `doneAt = !m.done ? nowIso() : undefined`; putProject; if becoming done → `maybeAutoShareMilestone(cur)` |
| `addMilestone` | `(tracker, title)` | append `{ id: generateRkey(), title, done: false, order: ms.length }` (no trim, no archived check) |
| `addLinkedMilestone` | `(tracker, { trackerUri, title })` | no trackerUri → `{ok:false}`; refuseLink → `{ok:false}`; append `{ id, title, trackerUri, order: ms.length }` |
| `relinkMilestone` | `(tracker, milestoneId, trackerUri)` | trackerUri truthy and refused → `{ok:false}`; truthy → drop done/doneAt, set trackerUri; falsy → drop trackerUri, `done: false, doneAt: undefined` |
| `removeMilestone` | `(tracker, milestoneId)` | filter |
| `renameMilestone` | `(tracker, milestoneId, title)` | trimmed empty → resolved; set title |
| `moveMilestone` | `(tracker, milestoneId, dir)` | on `stepsInOrder(ms)`: swap i and i+dir if in range; rewrite `order = index` |
| `moveMilestoneTo` | `(tracker, milestoneId, toIndex)` | on `stepsInOrder`: not found or non-finite → resolved; `to = clamp(trunc(toIndex), 0, len-1)`; equal → resolved; splice move; rewrite order |
| `reorderMilestones` | `(tracker, orderedIds)` | ordered by ids (first occurrence), then the rest in `stepsInOrder` order; length mismatch → resolved; rewrite order |
| `projectMilestoneStatus` | `(project) → rows` | §2.14 |
| `projectPercent` | `(project) → { percent, indeterminate, done, total }` | §2.14 |

### 1.11 Trackers

| Export | Signature | Behaviour |
|---|---|---|
| `createTracker` | `async (substrate, fields, opts = { space? }) → tracker` | §2.15 |
| `copyTracker` | `async (substrate, record, source, opts = { visibility?, space? }) → tracker` | §2.15 |
| `updateTracker` | `async (tracker, fields)` | §2.15 |
| `cleanPrompt` | private `(record)` | `text = record.prompt == null ? '' : clampText(record.prompt, 120)`; set or delete |
| `setGoal` | `(tracker, goal)` | `updateTracker(tracker, { goal })` |
| `clearGoal` | `(tracker)` | `updateTracker(tracker, { goal: undefined })` (key removed) |
| `toggleArchive` | `(tracker)` | `updateTracker(tracker, { archivedAt: tracker.value?.archivedAt ? undefined : nowIso() })` (reads the passed object, not current) |
| `setVisibility` | `(tracker, visibility)` | `updateTracker(tracker, { visibility })` (no normalisation) |
| `deleteTracker` | `async (tracker)` | §2.15 |
| `setTrackerPrompt` | `(tracker, prompt)` | `updateTracker(tracker, { prompt: clampText(prompt, 120) \|\| undefined })` |
| `setTrackerEngagement` | `(tracker, mode)` | `updateTracker(tracker, { engagement: mode \|\| undefined })` |
| `applyEngagementToAll` | `async (mode, { include } = {}) → count` | `m = mode \|\| 'everyone'`; list = trackers filtered by `include` (when a function); sequentially `updateTracker(t, { engagement: m })` unless already `m`; returns `list.length` (including unchanged) |

### 1.12 Folders, challenges, comments, social graph, dashboards

| Export | Signature | Behaviour |
|---|---|---|
| `reachableMembers` | private `(members, space)` | keep string members `canReference(space, u)`; any dropped → toast `LEAK_REFUSED.folder` (`'error'`) |
| `createFolder` | `async (fields = {}) → folder` | public repo always. `record = { $type: folder, visibility: 'unlisted', members: [], ...fields, createdAt: t0, updatedAt: t0 }`; `members = reachableMembers(record.members, null)`; row `{ uri: at://did/folder/rkey, cid: null, rkey, value }` prepended; put |
| `updateFolder` | `async (folder, fields = {})` | `record = { ...cur.value, ...fields, $type, updatedAt }`; if `'members' in fields` → reachableMembers(space of cur); replace; put with `spaceOf(cur)` |
| `toggleFolderMember` | `(folder, memberUri)` | add or remove; `updateFolder(cur, { members })` |
| `deleteFolder` | `async (folder)` | filter; delete with `spaceOf(folder)` |
| `createChallenge` | `async (fields = {}, opts = { space? }) → challenge` | `record = reachableTemplate({ $type, visibility: 'public', ...fields, createdAt, updatedAt }, space)`; space → `visibility = 'unlisted'`; uri space-form or public; prepend; put with space |
| `updateChallenge` | `async (challenge, fields = {})` | merge, reachableTemplate(spaceOf(cur)), replace, put with spaceOf(cur) |
| `deleteChallenge` | `async (challenge)` | filter; delete with spaceOf(challenge) |
| `joinChallenge` | `async ({ challengeUri, trackerUri, substrate, joinedVia, displayName }) → participation \| null` | §2.16 |
| `joinChallengeByClone` | `async (challenge, displayName) → tracker \| null` | §2.16 |
| `leaveChallenge` | `async (challengeUri)` | find participation by `value.challenge`; none → return; filter; delete with spaceOf(mine) |
| `postComment` | `async ({ subjectUri, subjectDid, subjectCollection, text, visibility = 'public' }) → comment \| null` | §2.17. NOT kept in state |
| `followUser` | `async (subjectDid)` | refuse if falsy, self, already following, or blocked. rkey `` deterministicRkey(`${did}\|${subjectDid}`) ``; record `{ $type, subject, createdAt }`; prepend (replacing any for that subject); put |
| `unfollowUser` | `async (subjectDid)` | rkey = existing row's or recomputed; filter; delete (no space) |
| `likeSubject` | `async ({ subjectUri, subjectDid, subjectCollection }) → { ok, reason? }` | no uri → `{ok:false}`; space uri → toast `LEAK_REFUSED.like` (`'error'`), `{ ok:false, reason:'space' }`; already liked → `{ok:true}`; `haptic('light')`; rkey `` deterministicRkey(`${did}\|${subjectUri}`) ``; record `{ $type, subject, createdAt, subjectDid?, subjectCollection? }`; prepend; put; `{ok:true}` |
| `unlikeSubject` | `async (subjectUri)` | rkey existing or recomputed; filter; delete |
| `blockUser` | `async (subjectDid)` | refuse falsy/self/already blocked; rkey `` deterministicRkey(`${did}\|${subjectDid}`) `` (same input as follow, different collection); prepend; put; if following → `unfollowUser` (fire-and-forget) |
| `unblockUser` | `async (subjectDid)` | mirror of unfollow |
| `setDefaultEngagement` | `(mode)` | `savePreferences({ defaultEngagement: mode \|\| 'everyone' })` |
| `setDefaultVisibility` | `(visibility)` | `savePreferences({ defaultVisibility: visibility === 'public' ? 'public' : 'unlisted' })` |
| `setShowStreak` | `(on)` | `savePreferences({ showStreak: !!on })` |
| `createDashboard` | `async (fields = {}) → dashboard` | `{ $type, visibility: 'unlisted', widgets: [], ...fields, createdAt, updatedAt }`; prepend; put |
| `updateDashboard` | `async (dashboard, fields = {})` | merge; replace; put |
| `deleteDashboard` | `async (dashboard)` | owned widgets = those whose uri is in `cur.value.widgets` OR whose `value.dashboard === dashboard.uri`; remove dashboard + owned from state in one set; delete dashboard; then delete each owned widget sequentially (not bulk) |
| `createWidget` | `async (dashboardUri, fields = {}) → widget \| null` | `fields.tracker` a space URI → toast `LEAK_REFUSED.widget`, `null`. record `{ $type, dashboard: dashboardUri, ...fields, createdAt, updatedAt }`; prepend; put; if the dashboard is in state → `updateDashboard(dash, { widgets: [...dash.value.widgets, widget.uri] })` |
| `updateWidget` | `async (widget, fields = {}) → null \| undefined` | `fields.tracker` space → toast, `null`; merge; put |
| `deleteWidget` | `async (widget)` | filter; delete; parent dashboard (from `cur.value.dashboard`) in state → updateDashboard without the uri |
| `reorderWidgets` | `(dashboard, orderedUris)` | `updateDashboard(dashboard, { widgets: orderedUris })` |
| `widgetsForDashboard` | `(dashboardUri) → widget[]` | resolve `dash.value.widgets` uris in order, dropping missing |
| `dashboardByUri` | `(uri) → dashboard \| null` | |

### 1.13 Singletons, preferences, profile, progress, referral, onboarding, quick log

| Export / private | Signature | Behaviour |
|---|---|---|
| `singletonKnown(slice)` | private | `state[slice] != null \|\| known.has(slice)` |
| `confirmSingleton(slice)` | private `→ Promise<bool>` | §2.7 |
| `singletonReady(slice)` | private `→ Promise<bool>` | `confirmSingleton`; false → toast `NOT_LOADED[slice]` (`'info'`, 4000) when defined |
| `savePreferences` | `async (fields = {})` | no did → return; not known and not ready → return; `record = { ...cur, ...fields, $type, createdAt: cur.createdAt \|\| now, updatedAt: now }`; `set({ preferences: { uri, cid: state.preferences?.cid \|\| null, rkey:'self', value } })`; persist; put `preferences/self` |
| `saveProfile` | `async (fields = {}) → {ok}` | no did → `{ok:false}`; not known/ready → `{ok:false}`; `record = { ...cur, ...fields }`; every key of `fields` whose value `== null` is DELETED; `$type`, `createdAt = cur.createdAt \|\| now`, `updatedAt`; set; persist; put; `{ok:true}` |
| `getBskyProfileRecord` | `async () → value \| null` | `svc.loadBskyProfileRecord(agent, did)` (`app.bsky.actor.profile/self`), errors → null |
| `importBskyProfile` | `async () → { ok, empty?, refused? }` | none → `{ ok:false, empty:true }`; copy truthy `displayName`, `description`, `avatar`, `banner` (blob refs as is); `saveProfile`; `{ ok: res?.ok !== false, refused: res?.ok === false }` |
| `saveProgress` | `async (fields = {})` | no did → return; not known and `confirmSingleton` false → return QUIETLY (no toast); merge like preferences |
| `equipBadge` | `(badgeId)` | `saveProgress({ equippedBadge: badgeId \|\| '' })` |
| `markLevelClaimed` | `(level)` | `saveProgress({ claimedLevel: Math.max(0, Math.floor(level) \|\| 0) })` |
| `recordReferral` | `async (referrerDid, via = 'link') → { ok, reason? }` | §2.20 |
| `resolvePendingReferrer` | private async | §2.20 |
| `acceptReferral` | `async () → { ok, reason }` | §2.20 |
| `declineReferral` | `()` | `clearPendingRef(); set({ pendingReferrer: null })` |
| `completeOnboarding` | `async ()` | `savePreferences({ onboardedAt: nowIso() })` |
| `seedOnboarding` | `async (items = [], groups = []) → tracker[]` | §2.20 |
| `getQuickLog` | `()` | `normalizeQuickLog(state.preferences?.value?.quickLog)` |
| `saveQuickLog` | `(next) → Promise` | not known → fire `singletonReady('preferences')` (toast) and resolve WITHOUT writing; else normalize, keep folder items and items whose uri is public, folder children likewise, `removed` filtered to public; `savePreferences({ quickLog: { items, removed } })` |
| `quickLogMode` | `(uri)` | `modeFor(getQuickLog(), uri)` |
| `setQuickLogMode` | `async (uri, mode)` | not known and not ready → return; `saveQuickLog(applyMode(getQuickLog(), uri, mode))` |

### 1.14 Check-in setup (`to.atpota.tracker.checkins/self`)

| Export / private | Signature | Behaviour |
|---|---|---|
| `clampText(s, max)` | private | `Array.from(String(s ?? '').trim()).slice(0, max).join('')` (code points) |
| `dropUndefined(obj)` | private | shallow: remove keys whose value is `undefined` |
| `occRkey(id, date, n)` | private | `` `${checkinId}-${date}-${n}` `` |
| `checkinList()` | private | `state.checkins?.value?.checkins` filtered to objects with a string `id`, else `[]` |
| `checkinsReady()` | private | known → true, else `singletonReady('checkins')` |
| `timeOf(x)` | private | string → `Date.parse(x)`, else NaN |
| `cleanPauses(list)` | private | §2.18 |
| `endPausesAt(pauses, at)` | private | §2.18 |
| `cleanCheckinTrackers(list)` | private | strings starting `at://`, not space, de-duplicated in order, at most 64 |
| `refuseSpaceTrackers(list)` | private | any space URI → toast 'Trackers in a private space can’t be in a check-in.' (`'error'`) and true |
| `normalizeSchedule(schedule)` | private | §2.18 |
| `normalizeCheckin(c)` | private | §2.18 |
| `newCheckinId(wanted)` | private | §2.18 |
| `putCheckins(value = {})` | private | §2.18 (the one write chokepoint) |
| `saveCheckins` | `async (fields = {})` | ready? → `putCheckins(fields)` |
| `createCheckin` | `async ({ id, name, trackers = [], schedule, paused } = {}) → checkin \| null` | no did → null; `label = clampText(name, 64)` empty → null; not ready → null; already 32 → toast `You can have up to 32 check-ins.` → null; `refuseSpaceTrackers(trackers)` (toast only); `normalizeCheckin({ id: newCheckinId(id), name: label, trackers, schedule, paused, pauses: paused ? [{ start: nowIso() }] : undefined })`; `putCheckins({ checkins: [...list, checkin] })` |
| `updateCheckin` | `async (id, fields = {}) → checkin \| null` | §2.18 |
| `deleteCheckin` | `async (id)` | not ready or id absent → return; `forgetCheckinDevice(id)`; `putCheckins({ checkins: list without id })` (occurrences stay) |
| `reorderBy(items, orderedKeys, keyOf)` | private | items in `orderedKeys` order (unknown keys and repeats skipped), then the rest in old order |
| `reorderCheckins` | `async (orderedIds)` | ready? → `putCheckins({ checkins: reorderBy(list, ids, c => c.id) })` |
| `reorderCheckinTrackers` | `async (id, orderedUris) → checkin \| null` | `updateCheckin(id, { trackers: reorderBy(cur.trackers, uris, u => u) })` |
| `moveCheckinTracker` | `async (id, trackerUri, toIndex) → checkin \| null` | from index; not found / non-finite → null; clamp; equal → returns `cur` unchanged; splice; `updateCheckin` |
| `toggleCheckinTracker` | `async (id, trackerUri) → checkin \| null` | no cur/uri → null; space uri → toast + null; add (last) or remove |
| `setCheckinPaused` | `(id, paused)` | `updateCheckin(id, { paused: !!paused })` |
| `pauseCheckins` | `async (until) → { ok }` | §2.18 |
| `resumeCheckins` | `async ()` | §2.18 |

### 1.15 Check-in occurrences (`to.atpota.tracker.checkin/<id>-<date>-<n>`)

| Export / private | Signature | Behaviour |
|---|---|---|
| `occurrenceRkeyOf(occ)` | private | string → itself; else `occ?.rkey \|\| null` |
| `currentOccurrence(rkey)` | private | find in `checkinRecords` by rkey (undefined for falsy rkey) |
| `putOccurrence(rkey, value)` | private async `→ Row` | §2.19 |
| `enqueueOccurrence(rkey, record)` | private async | §2.19 |
| `noteOccurrencesSeen(records, local)` | private | §2.19 |
| `isOccurrencePut(op)` | private | `op.type === 'put' && !op.space && op.collection === checkin` |
| `isRecordNotFound(e)` | private | `e?.code === 'RecordNotFound' \|\| e?.status === 404 \|\| /could not locate record/i.test(String(e?.message \|\| ''))` |
| `mergedOccurrence(op)` | private async | §2.19 |
| `occurrenceFlushed(op, written)` | private | §2.19 |
| `entriesWithout(entries, trackerUri, also = [])` | private | remove every URI that belongs to `trackerUri` (each current entry's `uri`, and `at://did/entry/<rkey>` for each rkey) or is in `also` |
| `entryUriOf({ entryRkey, entryUri })` | private | `entryUri \|\| (entryRkey ? at://did/entry/<rkey> : null)` |
| `startOccurrence` | `async (checkinId, date = today, n = 1) → Row \| null` | §2.19 |
| `answerOccurrence` (= `answerInOccurrence`) | `async (occ, trackerUri, { entryRkey, entryUri }) → {ok}` | §2.19 |
| `skipOccurrence` (= `skipInOccurrence`) | `async (occ, trackerUri, { entryRkey, entryUri }) → {ok}` | §2.19 |
| `unanswerOccurrence` (= `unanswer`) | `async (occ, trackerUri, { entryRkey, entryUri, reopen = false }) → {ok}` | §2.19 |
| `finishOccurrence` | `async (occ) → {ok}` | §2.19 |

### 1.16 Selectors and hooks (all non-mutating)

| Export | Returns |
|---|---|
| `isFollowing(did)` / `isLiked(uri)` / `isBlocked(did)` | membership by `value.subject` |
| `blockedDids()` | `blocks.map(b => b.value?.subject).filter(Boolean)` |
| `getDefaultEngagement()` | `preferences.value.defaultEngagement \|\| 'everyone'` |
| `getDefaultVisibility()` | `preferences.value.defaultVisibility === 'public' ? 'public' : 'unlisted'` |
| `getShowStreak()` | `preferences.value.showStreak === true` |
| `getCheckins()` | `checkinList()` |
| `checkinById(id)` | check-in or null |
| `checkinsPaused(now = new Date())` | `until = Date.parse(pausedUntil \|\| '')`; finite and `> now` |
| `occurrenceByRkey(rkey)` | row or null |
| `occurrencesFor(checkinId, date?)` | records with that checkin (and date when given), in state order |
| `useCheckinConfig()` | `state.checkins` |
| `useCheckinsKnown()` | `singletonKnown('checkins')` |
| `useCheckinOccurrences()` | `state.checkinRecords` |
| `useTrackers()` / `getTrackerState()` | whole state |
| `foldersContaining(uri)` | folders whose members include uri |
| `participationForChallenge(uri)` | my participation or null |
| `challengeSelfProgress(challenge)` | no uri/value, not joined, or bound tracker missing → null; else `challengeProgressFor(v, tracker, entriesFor(tracker.uri), { substrateOf, deriveGoalStatus })` |
| `entriesFor(uri)` | entries or `[]` |
| `trackerByUri(uri)` | current tracker or undefined |
| `trackersReady()` | `status === 'ready'` |
| `canReference`, `spaceOf`, `isLocalClock`, `PROMPT_MAX` | see above |

### 1.17 The other stores

**`outbox.js`** (IndexedDB `tracker-outbox-v2`, store `ops`, keyPath `key`, version 1):

| Export | Signature | Behaviour |
|---|---|---|
| `opKey` | `(did, collection, rkey, space = null) → string` | `` space ? `${did}::${space}::${collection}::${rkey}` : `${did}::${collection}::${rkey}` `` |
| `addOp` | `async (op)` | `put` (replace by key) |
| `addOps` | `async (ops)` | empty → return; all puts in ONE transaction |
| `deleteOp` | `async (key)` | delete |
| `deleteOpIf` | `async (key, op)` | in one readwrite transaction: get; none → nothing; `same = (op?.id != null \|\| cur.id != null) ? cur.id === op?.id : cur.ts === op?.ts`; same → delete |
| `getOps` | `async (did) → op[]` | all ops, filtered `o.did === did`, sorted `a.ts - b.ts` (stable over IndexedDB's key order, so ties are key-ascending) |
| `getOp` | `async (key) → op \| undefined` | |
| `countOps` | `async (did) → n` | `(await getOps(did)).length` |

**`syncStore.js`**: state `{ online: navigator.onLine (true when unknown), pending: 0, syncing: false, waited: false }`; `export const WAIT_MS = 3000`; `setSync(patch)` merges + notifies; `getSync()`; `useSync()`.

- `waited`: changes have been waiting to sync (or a flush running) for
  `WAIT_MS` without a break. In `setSync`, `busy = Number(next.pending) > 0 ||
  next.syncing`. Not busy → cancel the wait timer, `waited = false`. Busy, not
  `waited` and no timer running → start one that, after `WAIT_MS`, calls
  `setSync({ waited: true })`. Busy with a timer already running (or `waited`
  already true) → nothing, so a busy spell is timed from its first busy
  `setSync`. A page's sync pill draws the online words only once `waited`
  (`app/syncWords.js#syncShown`, 11), so a write that lands in a moment draws
  nothing.
- The online flag follows the browser from module load, signed in or out:
  `window` `online` → `setSync({ online: true })`, `offline` →
  `setSync({ online: false })`. Signed out (a public page) nothing else
  listens; signed in, the tracker store's own `online` listener adds the
  resync (§1.3).

**`spaceStore.js`**: state `{ status: 'idle'|'checking'|'ready'|'unsupported', supported: false, reason: null|'backend'|'pds', personal: null, groups: [{ uri, authority, skey, mine }], membersBySpace: { uri: [{ did, read, write }] }, labelsBySpace: { uri: name|null }, busy: false, error: null, errorStatus: null }`. Private: `agent`, `did`, `oauthClient`, `loadedFor`, `gen`. Cache key `tracker-spaces-<did>` holding `{ supported, personal, groups, labelsBySpace }`.

| Export | Signature | Behaviour |
|---|---|---|
| `subscribeSpaces(l)` / `getSpaceState()` / `useSpaces()` | | |
| `allSpaceUris()` | `→ string[]` | `[personal, ...groups.map(g => g.uri)].filter(Boolean)` (personal first) |
| `initSpaces` | `async (client, did)` | needs `client.agent` and did; sets oauthClient/agent/did; same DID → return; `loadedFor = did`; cache → `set({ supported: !!c.supported, personal, groups, labelsBySpace, status: c.supported ? 'ready' : 'unsupported' })`, else `set({ status: 'checking' })`; `await refreshSpaces()` |
| `resetSpaces` | `({ forgetCache = false })` | forget cache when asked; `gen++`; clear agent/did/client/loadedFor; `spaces.resetSupportCache()`; reset state to idle defaults |
| `refreshSpaces` | `async ({ force = false }) → { answered, listed }` | §2.23 |
| `ensurePersonalSpace` | `async () → uri \| null` | needs supported; existing → it; `busy`; `spaces.ensurePersonalSpace(agent, did)`; success → `personal`, cache; failure → `busy:false, error`, toast 'Couldn’t create your private space.' (`'error'`), null |
| `createGroup` | `async ({ name, description, members = [] }) → uri \| null` | supported; busy; `spaces.createGroupSpace`; prepend `{ uri, authority, skey, mine: true }`; label when name; failure → toast 'Couldn’t create the group space.' |
| `createGroupSteps` | `async ({ name, description, members = [] }, resume = null) → { uri, failed, pending, named, error, unsupported?, stale? }` | §2.23 |
| `nameGroup` | `async (space, { name, description }) → bool` | trimmed name required; `writeSpaceDescriptor`; label = trimmed; failure → toast 'Couldn’t name the group.' false |
| `loadSpaceLabel` | `async (space) → name \| null` | no `space`, no `oauthClient` (not initialised), or cached (`!== undefined`) → cached `\|\| null`; mark `null` in flight; read; set `name \|\| null`; cache; errors → null (the null marker stays) |
| `loadMembers` | `async (space) → members` | read → `membersBySpace[space]`; failure → `[]` stored, no toast |
| `addMember` | `async (space, memberDid, access = { read: true, write: true }) → bool` | `putMember`; merge into list; failure → toast `e.message \|\| 'Couldn’t add that member.'` |
| `removeMember` | `async (space, memberDid) → bool` | failure → toast `e.message \|\| 'Couldn’t remove that member.'` |
| `deleteGroup` | `async (space) → bool` | busy; `deleteSpace`; remove group + its members entry; cache; failure → toast 'Couldn’t delete the space.' |

**`checkinDevice.js`**: keys (verbatim):

```js
export const CHECKIN_DEVICE_KEYS = {
  settings: (did) => `tracker-checkin-device-${did}`,
  later: (did) => `tracker-checkin-later-${did}`,
  letGo: (did) => `tracker-home-letgo-${did}`,
  shortcuts: 'tracker-keyboard-shortcuts',
}
const LATER_KEEP_DAYS = 14
const LET_GO_KEEP_DAYS = 3
const TIME_RE = /^([01]?\d|2[0-3]):([0-5]\d)$/
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/
const LET_GO_RE = /^[^|]+\|\d{4}-\d{2}-\d{2}\|\d+$/
```

Snapshot `{ did, checkins: { [id]: { times?, window?, remind? } }, later: { '<id>|<date>': uri[] }, letGo: '<id>|<date>|<n>'[], keyboardShortcuts }`.

| Export | Signature | Behaviour |
|---|---|---|
| `initCheckinDevice` | `(did)` | same → no-op; else rebind + fresh snapshot (null DID → empty) |
| `forgetCheckinDeviceAccount` | `(did)` | remove the three keys; `forgetPushAccount(did)`; start `dropDeviceSubscription()` (tracked in `_dropping`); refresh snapshot if bound to that DID |
| `settleDeviceSignOut` | `(ms = 2000) → Promise` | race the drop with a timeout; never rejects |
| `subscribeCheckinDevice` / `getCheckinDevice` / `useCheckinDevice` | | |
| `deviceSettingsFor` | `(id) → { times: string[], window: {from,to} \| null, remind: bool }` | cleaned reads; `remind === true` |
| `setCheckinDevice` | `(id, { times, window, remind }) → bool` | §2.22 |
| `forgetCheckinDevice` | `(id)` | drop settings, Later keys starting `${id}\|`, letGo keys starting `${id}\|` |
| `laterFor` | `(id, date) → uri[]` | |
| `setLater` | `(id, date, uri, on = true) → bool` | §2.22 |
| `clearLater` | `(id, date)` | |
| `letGoSet` | `(device = snap) → Set` | one Set per letGo array (WeakMap memo) |
| `setLetGo` | `(key, on = true) → bool` | §2.22 |
| `keyboardShortcutsEnabled` / `setKeyboardShortcuts` | | stored `'1'`/`'0'`; default on (anything but `'0'`) |
| `window 'storage'` listener | | another tab wrote a key → fresh snapshot |

**`shareStore.js`**: key `tracker-share-<did>`, value `{ counts: { uri: n }, posted: { uri: true }, milestones: { 'uri::event': true } }`; read failure → `{ counts: {}, posted: {} }`.

| Export | Signature | Behaviour |
|---|---|---|
| `bumpAndShouldShare` | `(did, uri, every = 1) → { count, fire }` | missing did/uri → `{ count: 0, fire: false }`; `n = (counts[uri] \|\| 0) + 1`; write; `step = Math.max(1, Math.floor(every) \|\| 1)`; `fire: n % step === 0` |
| `hasSharedBefore` / `markSharedBefore` | `(did, uri)` | `posted[uri]` |
| `hasFiredMilestone` / `markMilestone` | `(did, uri, event)` | `milestones['uri::event']` |

**`toastStore.js`**: `pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {}) → id` (ids from 1); `dismissToast(id)`; `holdToast(id, held)`; `toastShowing(id) → bool`; `export const ACTION_TTL = 8000`; `useToasts()`. `type`: `'info' | 'success' | 'error'`; `action`: `{ label, onAction }`.

- A toast's life is `ttl && action ? Math.max(ttl, ACTION_TTL) : ttl`: a toast
  with an action (Undo, See it) and a timer lives at least 8 s, so there is
  time to reach it; a falsy `ttl` (0, null) means no timer at all, action or
  not (a toast that stands for a state goes when it is dismissed).
- Each timed toast has a clock `{ left, since, timer, held }` (`clocks`, keyed
  by id). `holdToast(id, held)`: no clock (no timer, or already gone) or the
  same held state → nothing. Holding stops the timer and keeps
  `left = max(0, left - (now - since))`; letting go starts it again for
  `left` (WCAG 2.2.1). The app holds a toast while focus or the pointer is
  inside it (`app/effects/Toaster.jsx`, 11).
- `dismissToast(id)` clears the clock's timer and the clock, then removes the
  toast. `toastShowing(id)`: the toast is still in the list (not timed out, not
  closed). The store uses both for the one dropped-write toast (§1.18).

**`celebrationStore.js`**: state `{ pending: null | { ...payload, id }, held: false, retracted: null }`; `celebrate(payload) → id` (id = ++seq; while held → stored in `deferred`, replacing any earlier deferred; the id is returned either way); `retractCelebration(id)`; `clearCelebration()`; `holdCelebrations() → release` (nested counter; first hold sets `held`; release idempotent; last release → `held: false, pending: deferred || state.pending`, deferred cleared); `getCelebration()` (the state outside React); `useCelebration()`, `useCelebrationsHeld()`.

- `retractCelebration(id)` takes back a completion (an undo, a write the
  server refused and the store reverted): `id == null` → nothing; the
  deferred one → `deferred = null`, no notify; the pending one →
  `pending: null`; else (already said) → `retracted: id`, which tells the
  celebration toast to come down if it is the one showing
  (`app/effects/Celebration.jsx`). `retracted` is never cleared; it holds the
  last id taken back. Called by `app/effects/GoalWatcher.jsx` (11).

**`notificationStore.js`**: state `{ items: [], lastSeen: 0, loading: false, failed: false }`; key `tracker-notif-seen-<did>` (stringified ms).

| Export | Behaviour |
|---|---|
| `tsOf(n)` | `new Date(n?.indexed_at \|\| n?.created_at \|\| 0).getTime()` |
| `initNotifications(did)` | falsy or same → no-op; set `_did`, `lastSeen = readSeen(did)`; `refreshNotifications()` |
| `refreshNotifications()` | no did → return; offline → `failed: true`, return (items kept); `loading: true`; `res = await loadNotificationsResult(did, 50, blockedDids())`; DID changed → drop; ok → `{ items, loading: false, failed: false }`, else `{ loading: false, failed: true }` (items kept) |
| `markAllRead()` | no DID bound → no-op; `newest = items.reduce((m, n) => Math.max(m, tsOf(n)), lastSeen)`; write; set |
| `unreadCount(items, lastSeen)` | count `tsOf(n) > lastSeen` |
| `useNotifications()` | hook: the whole `{ items, lastSeen, loading, failed }` state (Swift: the observed properties) |

**`onboardingStore.js`**: `{ open: false }`; `openOnboarding()`, `closeOnboarding()`, `useOnboarding()`.

**`uiStore.js`**: `openBskyCompose(payload = {})` → handler present: call it; else queue (cap `MAX_QUEUED = 5`, oldest dropped). `setBskyComposeHandler(fn)` → set (non-function → null); when set, drain the queue in order. `pendingBskyCompose()` → queue length. Payload: `{ kind: 'log' | 'challenge' | 'invite', message, mentions?: [{ did, handle }], embed?, link?, ogImageUrl?, trackerUri?, firstRun?, subject?, visibility? }`.

**`router.js`**: `setNavigator(fn)`, `getNavigator()`, `setLocation(loc)`, `getLocation()`. Swift: not ported into TrackerKit (app-target router, §3.9).

**`loadErrorStore.js`** (11's `LoadErrorCenter`): `useLoadErrorCard(active)`
counts a screen's own failed-load card while it is up; `useLoadErrorCardShown()`
is true while any is. The tracker store does not import it; the two meet only
in `LoadErrorPrompt` (§1.2 consumers).

### 1.18 Refused writes (`state.refused`) and the dropped-write toast

A tracker put the server refuses for good is dropped by the drain and then
taken away by the reload (a new tracker is simply gone). The store remembers
it, so the tracker's page and its settings can say it wasn't saved instead of
that it may have been deleted, and can claim the toast for it so it isn't
said twice.

| JS | Signature | Behaviour |
|---|---|---|
| `opUri(op)` | private | `op.space ? buildSpaceRecordUri(op.space, op.did, op.collection, op.rkey) : buildAtUri(op.did, op.collection, op.rkey)` |
| `noteRefused(op)` | private `→ uri \| null` | The drain dropped `op` for good. Not a put, or its collection not one of the six tracker NSIDs → `null`. `uri = opUri(op)`; falsy or in `_deletedTrackers` → `null` (stands for nothing). Else `_refused.set(op.key, uri)`, `_claimed.delete(uri)` (a new refusal needs a new claim), `set({ refused: [...new Set(_refused.values())] })`, return `uri` |
| `clearRefused(op)` | private | The drain WROTE a put: `uri = _refused.get(op.key)`; none → return; delete the key, `_claimed.delete(uri)`, `set({ refused })` |
| `forgetRefused(uri)` | private | `deleteTracker` (§2.15): `_deletedTrackers.add(uri)` (when truthy); delete every `_refused` key whose value is `uri`; none → return; `_claimed.delete(uri)`, `set({ refused })`. Tracker rkeys are TIDs, never reused, so a deleted URI cannot come back |
| `sayDropped(n, uris = [])` | private | `n` falsy → return. `up = !!_dropped.id && toastShowing(_dropped.id)`; `count = (up ? _dropped.count : 0) + n`; `up` → `dismissToast(_dropped.id)`; `_dropped = { id: pushToast(droppedWords(count), 'error'), count, uris: [...(up ? _dropped.uris : []), ...uris] }` (3500 ms) |
| `wasRefused` | `(uri) → bool` | `!!uri && state.refused.includes(uri)` |
| `claimRefused` | `(uri) → bool` | `!wasRefused(uri)` → `false`. `_claimed.add(uri)`. `i = _dropped.uris.indexOf(uri)`; `i < 0` → `true`. Else `uris` = `_dropped.uris` without index `i`, `count = _dropped.count - 1`; the toast no longer showing → `_dropped = { id: 0, count: 0, uris: [] }`, `true`; else `dismissToast(_dropped.id)` and `_dropped = count > 0 ? { id: pushToast(droppedWords(count), 'error'), count, uris } : { id: 0, count: 0, uris: [] }`, `true` |
| `useClaimRefused` | hook `(uri, active = true)` | subscribes to `state.refused`; an effect on `[uri, active, refused]` calls `claimRefused(uri)` while `active`, so each new refusal of `uri` is claimed again while the screen says so |

Rules that follow (check-shell "trackerStore · refused writes", re-run in §5.23):

- Only puts to the six tracker collections are noted; a refused folder,
  entry, singleton or any other put still counts in the toast (as an
  anonymous drop) but is never in `refused`. A refused delete is neither.
- A transient failure (retryable) is no refusal: the op stays queued.
- A later put of the same record that lands clears it; deleting the tracker
  forgets it; `resetTrackers` forgets them all.
- A put still in flight when its tracker is deleted, refused after, is not
  noted (`_deletedTrackers`), but the pass still counts it in the toast.
- The claim is how "one fact, one place" works: a screen that draws "This
  tracker wasn’t saved" claims the refusal (12's `useRefusedCard` in
  `screens/shared/MissingRecord.jsx`, which also dismisses the toast that said
  the tracker was made). A claim made while the pass still runs (after the
  refusal was noted) leaves it out of that pass's toast; a claim after the
  toast is up takes one off its count, or takes the toast down when it was
  the only one.

### 1.19 The no-account guard (`noAccount`)

`const noAccount = () => !did`: no account is bound (signed out:
`initTrackers` never ran, or a reset cleared it). Without it `enqueue` would
drop the op (no DID) after the optimistic `set()`, and a public page would
show a follow, like, reply or log that never happened under an `at://null/…`
URI. The public pages' controls are gone too (D-22); this is the backstop.

Each of these 49 mutations returns before any `set()`, `persist()`,
`enqueue`, haptic or toast, with what its callers already take for a refusal:

| Returns | Mutations |
|---|---|
| `{ ok: false }` | `logNumber`, `editDay`, `addTimeEntry`, `editTimeEntry`, `restoreClock`, `addListEntry`, `editListEntry`, `addRow`, `editRow`, `startGameSession`, `logGameSession`, `setEntryVisibility`, `likeSubject` |
| `Promise.resolve({ ok: false })` (the synchronous ones) | `tapToggle`, `stepCounter`, `toggleMilestone`, private `putProject` |
| `null` | `startClock`, `createTracker`, `createFolder`, `createChallenge`, `joinChallenge`, `joinChallengeByClone`, `postComment`, `createDashboard`, `createWidget`, `updateWidget` |
| `[]` | `seedOnboarding` |
| `undefined` | `clearDay`, `deleteTimeEntry`, `deleteListEntry`, `deleteRow`, `deleteGameSession` (= `cancelGameSession`), `restoreEntry`, `updateTracker`, `deleteTracker`, `updateFolder`, `deleteFolder`, `updateChallenge`, `deleteChallenge`, `leaveChallenge`, `followUser`, `unfollowUser`, `unlikeSubject`, `blockUser`, `unblockUser`, `updateDashboard`, `deleteDashboard`, `deleteWidget` |

The rest refuse signed out without a guard of their own:

- **Through a guarded callee**: `applyPreset` (`logNumber`); `untapToggle`
  (`clearDay`); `copyTracker` (`createTracker`, `null`); `setGoal`,
  `clearGoal`, `toggleArchive`, `setVisibility`, `setTrackerPrompt`,
  `setTrackerEngagement`, `saveShareConfig`, `connectTracker`,
  `disconnectTracker` (`updateTracker`); `toggleFolderMember` (`updateFolder`);
  `reorderWidgets` (`updateDashboard`); every milestone edit (`addMilestone`,
  `addLinkedMilestone`, `relinkMilestone`, `removeMilestone`,
  `renameMilestone`, the moves, `reorderMilestones`) through `putProject`
  (`{ ok: false }`) once its own early returns have passed.
- **Empty state**: `stopClock` (`null`), `cancelClock`, `setClockCategory`,
  `setClockNote` (no clock runs); `resolveTimerConflict` (`{ ok: false }`, no
  tracker); the game round edits, `endGameSession`, `setGameResult`,
  `setGameOpponent` (`{ ok: false }`, no session); `answerOccurrence`,
  `skipOccurrence`, `unanswerOccurrence`, `finishOccurrence` (`{ ok: false }`,
  no occurrence); `applyEngagementToAll` (`0`, no trackers).
- **Their own no-DID checks, kept from before**: `savePreferences` and
  everything over it (`completeOnboarding`, `setAutoShareEnabled`,
  `setHaptics`, `setDefaultEngagement`, `setDefaultVisibility`,
  `setShowStreak`), `saveProgress` (`equipBadge`, `markLevelClaimed`),
  `saveProfile` (`{ ok: false }`), `recordReferral`
  (`{ ok: false, reason: 'signedOut' }`), `createCheckin` (`null`),
  `startOccurrence` (`null`), `syncConnectedTracker` (`{ ok: false }`),
  `markTrackerShared` (`shareStore.markSharedBefore` ignores a missing DID).
- **Not silent** (none of these is on a public page): the check-in setup
  actions behind `checkinsReady()` (`saveCheckins`, `updateCheckin`,
  `deleteCheckin`, the reorders and moves, `toggleCheckinTracker`,
  `setCheckinPaused`, `pauseCheckins`, `resumeCheckins`) and `saveQuickLog` /
  `setQuickLogMode` refuse through `singletonReady`, which toasts
  `NOT_LOADED.checkins` / `NOT_LOADED.preferences`; `backfillWithFeedback`
  toasts `Couldn’t bring in past history. Try again.`; `declineReferral` still
  sets `pendingReferrer: null` (a new state object, no write). §2.25 #18.

check-shell's "trackerStore · signed out, every mutation refuses (P6.19)"
calls 62 of them against the bundled store with no account and asserts each
return value, that the state object is unchanged, that the outbox is empty and
that nothing was toasted (§5.25).

---

## 2. Semantics and gotchas the port must preserve

### 2.1 JSON, time and string conventions

- **`nowIso()` = `new Date().toISOString()`**: always UTC, always exactly three
  fractional digits, always `Z`: `2026-10-18T19:20:00.000Z`. Several rules
  compare these strings lexicographically (`byNewest`, the overlay's `yields`,
  `byOccurrence`), so Swift must produce byte-identical strings. Use one shared
  formatter (`Util/ISOTime.swift`, `Date → "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"` in
  UTC with the POSIX locale and Gregorian calendar).
- **`Date.parse`** must accept every ISO form JS accepts in practice: the
  above, no fractional seconds, `+00:00` offsets, and the 6-digit fractional
  seconds Postgres returns (`notificationStore.tsOf`). An unparsable string is
  `NaN`: every comparison with it is false (`Number.isFinite` guards). Two JS
  traps the Swift parser must copy: a date-time WITHOUT an offset
  (`2026-10-18T10:00:00`) is LOCAL time (in London BST that is
  `2026-10-18T09:00:00.000Z`), while a date-only string (`2026-10-18`) is UTC
  midnight. `new Date(x)` (addTimeEntry, editTimeEntry, pauseCheckins) and
  `Date.parse(x)` follow the same rules. Use 01-model's `JSDate.parse`.
- **Local day** `svc.todayLocalDate(d = new Date())` = local `YYYY-MM-DD` from
  `getFullYear/getMonth+1/getDate` (zero-padded). `connection.localDateOf(iso)`
  is the same for an ISO string (null for falsy/invalid). Swift: inject the
  `TimeZone`/`Calendar` (tests pin `Europe/London`, as the check scripts do).
- **`undefined` vs `null`**: `{ ...rec, goal: undefined }` keeps the key in
  memory but `JSON.stringify` drops it, so on the PDS and in the snapshot the key
  is gone. Treat "set to undefined" as **remove the key**. `null` is a real JSON
  null EXCEPT in `saveProfile` (`fields[k] == null` removes) and in a few
  `|| null` reads. Swift: a patch type with `.remove` distinct from `.set(.null)`.
- **Integers**: scaled numbers, durations (seconds), counts, `n`, `order`,
  `claimedLevel` are JSON integers and must never encode as `1.0` (the PDS
  validates lexicon `integer`). The JSON value type must keep ints as ints.
- **Comparisons** use `String.prototype.localeCompare` (ICU root collation) for
  sorting. The strings so sorted are ISO dates/times, TIDs, deterministic rkeys
  and `id-date-n` rkeys; for those (same format, lowercase, digits, `-:.TZ`)
  ICU order and plain code-unit order agree, so plain `<` on `.utf8` is
  correct in practice. They are NOT the same order in general: ICU compares
  letters case-insensitively first (`'a'.localeCompare('B') === -1`, while
  `"a" < "B"` is false in code units), and an rkey written by another client
  may be mixed case (`byOccurrence`'s and `restoreEntry`'s rkey tie-breaks).
  For exact parity use 01-model's `jsLocaleCompare` in the shared comparators;
  never `localizedCompare` (locale dependent). `String(x || '')` coerces
  missing to `''`, which sorts first.
- **`clampText(s, max)`** clamps by Unicode code points after `trim()`. JS
  `trim()` removes ECMAScript WhiteSpace + LineTerminator (incl. U+FEFF, U+00A0,
  U+2028/9) but NOT U+0085 or U+200B. Swift `.whitespacesAndNewlines` differs
  on U+FEFF (JS strips it, Swift does not), U+0085 and U+200B (Swift strips
  them, JS does not; checked against swift-corelibs-foundation): write a
  `jsTrim` in Util (shared with the utils spec, 06-utils-social owns it). Clamp with
  `String(String.UnicodeScalarView(s.unicodeScalars.prefix(max)))`.
- **`String(note || '').trim()`** is the universal "blank means absent" test in
  entry writers. `opts.note` in `logNumber`/counter is NOT trimmed (only
  truthiness); in `editDay`/`addTimeEntry`/list/dataset it is trimmed.
- **`Math.round`** is round-half-up toward +∞ (`Math.round(-2.5) === -2`). Every
  use here is on durations then clamped with `Math.max(0, …)` (or compared with
  `< 1`), so negative inputs end at 0 or "discard" either way. Use
  `x.rounded(.toNearestOrAwayFromZero)`: it equals `Math.round` for every
  non-negative `x`. Do NOT use `floor(x + 0.5)`: it is off by one for
  `0.49999999999999994` (`Math.round` gives 0, the floor form gives 1).
- Several actions call `nowIso()` more than once (e.g. `logGameSession` stamps
  `startedAt`, `endedAt`, `createdAt` separately; they can differ by 1 ms). Swift
  may take one `now` per action; nothing depends on the difference.

### 2.2 Sort orders (exact)

| Name | Order | Used by |
|---|---|---|
| `svc.byEntryTime(a, b)` | `value.date` asc, then `value.createdAt` asc (both `String(x \|\| '')`) | every entry list; loads; optimistic appends; overlay |
| `byNewest(a, b)` | `updatedAt \|\| createdAt` DESC | trackers (after union), loads of folders/challenges/participations/follows/likes/blocks/dashboards/widgets |
| `svc.byOccurrence(a, b)` | `value.date` asc, `value.startedAt` asc, `rkey` asc | `checkinRecords` |
| `restoreEntry` | `String(a.value?.createdAt \|\| a.rkey).localeCompare(...)` asc | only there (differs from byEntryTime: no date key) |
| `findSessionConflicts` | conflicts in `entriesByTracker` key order, then first-seen startedAt; sessions within a conflict by `endedAt` asc | `timerConflicts` |
| `stepsInOrder(ms)` | numeric `order` (finite, not null/''), else array index; ties by array index | milestone moves |
| outbox `getOps` | `ts` asc; ties keep IndexedDB primary-key (string) order | drain, `localWritesFor` |

`findSessionConflicts` iterates `entriesByTracker` in JS object insertion order
(the order trackers first appeared in the entries listing, then overlay/optimistic
additions). A Swift `Dictionary` has no stable order, so the Swift port must make
the conflict order deterministic: keep an insertion-ordered key list beside the
dictionary, or sort conflicts by `(trackerUri, startedAt)` and document the
change (the reconcile card shows the first conflict). 04-utils-core's Swift
`Analytics.findSessionConflicts` already returns trackers in sorted-URI order;
the store uses that function and inherits its order. It also does not filter by
`trackerKind`: any entry carrying both `startedAt` and `endedAt` counts, so two
game sessions (or a game and a time session on one tracker) with the same exact
`startedAt` string would be reported too; keep that (it cannot happen in
practice: game `startedAt` is a fresh `nowIso()`).

JS `Array.prototype.sort` is stable; Swift's `sort` is NOT guaranteed stable.
Use a stable sort (`enumerated()` + index tiebreak) everywhere the JS relies on
it: `byEntryTime` ties (same date and createdAt), `byNewest` ties, outbox ties.

New rows are **prepended** (`[row, ...list]`) for trackers, folders, challenges,
participations (after filtering the same challenge), follows, likes, blocks,
dashboards, widgets. Entries are appended then sorted. Occurrences are inserted
then sorted `byOccurrence` (an update keeps its position).

### 2.3 Outbox op shape, keying, coalescing

```js
// put
{ key, id, did, type: 'put', collection, rkey, record, space /* string|null */, ts /* Date.now() */, base? /* occurrence puts only */ }
// delete
{ key, id, did, type: 'delete', collection, rkey, space, ts }
```

- `key = opKey(did, collection, rkey, space)`: `did::collection::rkey`, or
  `did::space::collection::rkey` when `space` is set. Public and space copies of
  the same collection/rkey are different records with different keys.
- `addOp` replaces by key: a later op (put or delete) on the same record wins
  whole, including its new `ts`, so a re-edited record moves to the back of the
  drain order. Put→delete on `timer/self` nets to a delete (start+stop offline).
  Delete→put (undo of a delete, `restoreEntry`) nets to the put.
- `id` lets `deleteOpIf` remove only the op the drain wrote; ops queued before
  ids existed match on `ts`. Rule: if either side has an id, compare ids; else
  compare ts.
- The outbox is shared by every account on the device and filtered by `did`.
  It survives sign-out and is drained the next time that DID signs in.
- **Ordering hazard in Swift**: enqueue order must equal call order, or a stale
  op could overwrite a newer one under the same key. Two `Task { await
  actor.add(op) }` calls are NOT ordered. The Swift design (§3.5) keeps the
  in-memory queue on the main actor and updates it synchronously.

### 2.4 The drain (`_drainOutbox`), exactly

```
if !isOnline(): setSync({online:false}); return
gen = sessionGen
ops = await outbox.getOps(did)                  // a snapshot; later ops wait
if gen changed: return
setSync({ pending: ops.length, syncing: ops.length > 0, online: true })
reload = false; leaked = false
dropped = []                                    // per dropped put: a refused tracker's uri, else null
settle = () =>                                  // what this pass threw away, then the reload
  said = dropped.filter(uri => !uri || !_claimed.has(uri))     // less what a screen claimed meanwhile
  sayDropped(said.length, said.filter(Boolean))                // ONE toast (§1.18)
  if leaked: pushToast('A change that would have made private space data public wasn’t saved.', 'error')
  if reload: load()                             // not resync
for op in ops:
  if gen changed: return
  // leak backstop
  if op.type == 'put' && !op.space && namesSpace(op.record):
     await outbox.deleteOpIf(op.key, op) (errors ignored); journalFlushed(op, true)
     reload = leaked = true; continue
  try:
    occurrence = isOccurrencePut(op)
    record = occurrence ? await mergedOccurrence(op) : op.record   // may throw (retryable)
    if gen changed: return
    put + space   → agent.com.atproto.space.putRecord({ space, repo: did, collection, rkey, record: op.record })
    put           → agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
    delete + space→ agent.com.atproto.space.deleteRecord({ space, repo: did, collection, rkey })
    delete        → agent.com.atproto.repo.deleteRecord({ repo: did, collection, rkey })
    await outbox.deleteOpIf(op.key, op)
    journalFlushed(op)
    if op.type == 'put': clearRefused(op)        // a refusal noted for this record no longer stands
    if occurrence: occurrenceFlushed(op, record)
    setSync({ pending: await outbox.countOps(did) })
  catch e:
    if gen changed: return
    if retryable(e): setSync({ online: isOnline(), syncing: false }); settle(); return   // this op and the rest stay
    await outbox.deleteOpIf(op.key, op)          // permanent: drop
    journalFlushed(op, true)
    if op.type == 'put': reload = true; dropped.push(noteRefused(op))
left = await outbox.countOps(did)
if gen changed: return
setSync({ pending: left, syncing: false, online: true })
settle()
if left > 0: scheduleFlush()
```

Since `80b1978` the drop toast is said once per pass (it used to be one toast
per dropped put), a pass that a retryable error stops still says what it
dropped, says the leak toast and reloads (it used to return with neither),
and the leak toast now comes after `setSync` on a full pass. A pass whose
session changed (`gen`) still returns without settling. `sayDropped` folds a
second pass's drops into the toast still up from the first (§1.18).

`retryable(e)` (verbatim logic):

```js
function retryable(e) {
  if (!isOnline()) return true
  if (!e) return true
  if (e.code === 'FRONTEND_SESSION_INVALID' || e.code === 'OAUTH_SESSION_MISSING' || e.code === 'VALIDATION_TRANSIENT_ERROR') return true
  if (e.status == null) return true // fetch threw (offline / network)
  if (e.status >= 500 || e.status === 429 || e.status === 408) return true
  return false
}
```

So every 4xx other than 408/429 (400, 401 without a session code, 403, 404,
409, 413, …) is permanent and dropped. A dropped DELETE is silent and does not
reload. There is no retry timer or backoff: a stopped drain resumes on the next
`online` event, foreground resync, enqueue (debounced flush) or pull to refresh.
The BFF client raises its own `needsSignIn` flag on the session 401s (outside the
store). Errors carry `status` and `code` (`oauth-client-backend.js#_failure`:
`code = data.code`, a 401 with `authenticated: false` is tagged
`FRONTEND_SESSION_INVALID`). A transport error (no response) has no status.

`flush()` returns the in-flight drain to re-entrant callers. This is
load-bearing: `resync()` awaits `flush()` so that a just-started clock's put is on
the PDS before `load()` reads the timer back. The permanent drop's
`await outbox.deleteOpIf` is not caught: when the outbox cannot take the op out,
the drain, `flush()` and every resync awaiting it reject, so that resync does
not load (Swift: `drainOutbox` answers false, and `resync` returns).

### 2.5 `load()`, step by step

```
if !agent || !did: return
if !isOnline(): return            // nothing to read; status stays what it is (snapshot 'ready', 'loading' or 'error')
retry = status == 'error'         // the first load failed: the app is up, empty
if retry: retries += 1; if !retrying: set({ retrying: true })      // keep 'error'; 'loading' would boot the gate
else if status != 'ready': set({ status: 'loading', error: null })
gen = sessionGen; seq = ++loadSeq; token = beginLoad(); epoch0 = timerEpoch
try:
  partial = false; confirmed = Set(); occurrencesRead = false
  keep(p, fallback, singleton) = p.then(v => { if singleton: confirmed.add(singleton); v }, () => { partial = true; fallback })
  publicOnly(list) = list.filter(r => !spaceOf(r))
  preferencesRead = loadPreferences(agent, did)      // ONE read, used twice
  if status == 'loading':                          // nothing painted: publish it the moment it lands
    preferencesRead.then(p => { if p && gen == sessionGen && status == 'loading': set({ preferences: p }) }, () => {})
  [trackers, entriesByTracker, folders, challenges, participations, follows, likes, blocks,
   dashboards, widgets, preferences, progress, referral, profile, timerRec, checkins, checkinRecords] = await all(
    loadAllTrackers(agent, did, { onError: s => { partial = true; publicOnly(state.trackers).filter(t => t.substrate === s) } }),
    loadEntriesByTracker(agent, did),                  // NO fallback: a failure throws → whole load fails
    keep(loadFolders, publicOnly(state.folders)),
    keep(loadChallenges, publicOnly(state.challenges)),
    keep(loadParticipations, publicOnly(state.participations)),
    keep(loadFollows, state.follows || []),
    keep(loadLikes, state.likes || []),
    keep(loadBlocks, state.blocks || []),
    keep(loadDashboards, state.dashboards || []),
    keep(loadDashboardWidgets, state.widgets || []),
    keep(preferencesRead, undefined, 'preferences'),
    keep(loadProgress, undefined, 'progress'),
    keep(loadReferral, undefined, 'referral'),
    keep(loadProfile, undefined, 'profile'),
    keep(loadRunningTimer, undefined),                 // undefined = read failed
    keep(loadCheckins, undefined, 'checkins'),
    keep(loadCheckinRecords.then(l => { occurrencesRead = true; l }), state.checkinRecords || []))
  if gen changed: return
  spaceReads = Map()
  { partial: spacePartial, ...merged } = await mergeSpaceData({ trackers, entriesByTracker, folders, challenges, participations }, spaceReads)
  if spacePartial: partial = true
  queuedOps = await outbox.getOps(did) (errors → [])
  if gen changed || seq < appliedLoadSeq: return         // a newer load already landed
  appliedLoadSeq = seq
  local = localWritesFor(token, queuedOps)
  if occurrencesRead: noteOccurrencesSeen(checkinRecords, local)
  held(slice, v) = confirmed.has(slice) ? v : (state[slice] || null)   // read when the load LANDS
  singletons = { preferences: held(...), progress, referral, profile, checkins }
  slices = overlayLocalWrites({ ...merged, follows, likes, blocks, dashboards, widgets, ...singletons, checkinRecords }, local)
  clock = resolveClock(timerRec, local.get(opKey(did, timer, 'self')), epoch0)
  timerConflicts = findSessionConflicts(slices.entriesByTracker)
  known ∪= confirmed
  _spaceTrackerReads = spaceReads
  set({ status: 'ready', ...slices, runningTimer: clock.running, timerConflicts,
        loadedAt: partial ? state.loadedAt : Date.now(), settledAt: Date.now(), error: null })
  persist()
  settleClock(clock)
  resolvePendingReferrer()   (fire-and-forget)
  syncAllConnections(slices.trackers)   (fire-and-forget)
catch e:
  if gen changed: return
  status != 'ready' ? set({ status: 'error', error: e.message, settledAt: Date.now() }) : set({ settledAt: Date.now() })
finally:
  endLoad(token)
  if retry && gen == sessionGen:
    retries = max(0, retries - 1)
    if retries == 0 && retrying: set({ retrying: false })
```

`retrying` (since `80b1978`, P6.18): a load that starts from `'error'` (Try
again, the reconnect and foreground resyncs) no longer sets `'loading'`,
which the gate reads as booting (it would swap the app for the boot screen
and lose an open flow's draft). It counts itself in `retries`; `retrying` is
true from its start until the last such load ends, landed, failed or
superseded (the `finally` runs for a `seq < appliedLoadSeq` return too). A
retry that lands sets `'ready'` and its own `loadedAt`/`settledAt` in the
main `set`, then `retrying: false` in the `finally`; one that fails keeps
`'error'` with the new `error` message. A load that starts from `'ready'` is
never a retry. A reset mid-retry zeroes `retries` and puts `retrying: false`
back with `INITIAL_STATE`; the dropped load's `finally` then changes nothing
(`gen` moved). Vectors: §5.24.

Early preferences (since `80b1978`, #161): with nothing painted
(`'loading'`: no snapshot, and not a retry, which keeps `'error'`) the
preferences record is published the moment its one read lands, long before
the rest, because an `onboardedAt` there tells the gate first run will not
open, so it draws the app's chrome around the loading screen
(`app/gate.js#bootChrome`, 11) and the account's theme applies then too
(`app/effects/PreferencesSync.jsx`). Only a present record (`p` truthy) is
published; an absent one (`null`) or a failed read changes nothing until the
load lands. `known` is not touched early: `confirmed` still gains
`preferences` only through `keep` when the whole load lands. If the load then
fails (`'error'`), the early row stays in `state.preferences` (it is a real
read, and `singletonKnown('preferences')` is then true through `state[slice]
!= null`). Vectors: §5.26.

Gotchas:

- The singleton loaders return `null` for an ABSENT record (`RecordNotFound`,
  404 or message `/could not locate record/i`) and THROW on any other failure.
  A throw keeps the held value (never "absent"). A present record becomes the
  row `{ uri: res.data.uri, cid: res.data.cid || null, rkey: 'self', value:
  res.data.value || {} }` (a record with no value reads as `{}`).
- The list loaders sort in the service, not the store: `loadAllTrackers`,
  `loadFolders`, challenges, participations, follows, likes, blocks,
  dashboards and widgets by `byNewest`; occurrences by `byOccurrence`; entry
  lists by `byEntryTime`. The store relies on that order: the overlay replaces
  a row in place or prepends a new one, and re-sorts only `trackers` (when an
  op moved one) and `checkinRecords` (always). 03-services' Swift
  `loadOwnCollection` is documented "unsorted", so the Swift store (or the
  `StoreServices` adapter) must apply these sorts.
- `loadAllTrackers` sorts the union `byNewest`; the space merge re-sorts it.
- A load that is superseded (`seq < appliedLoadSeq`) returns WITHOUT touching
  `settledAt`; the newer one sets it.
- The tracker-substrate fallback reads `state.trackers` at failure time. A Swift
  port that composes fallbacks when the load lands is equivalent (the overlay
  re-applies anything queued).
- `entriesByTracker` from the PDS groups by `value.tracker` and skips entries
  without one; each list sorted `byEntryTime`.
- `subscribeSpaces` can trigger a second `load()` while one is in flight; the
  sequence numbers make the newest win.

### 2.6 The journal and the overlay

Problem solved: a load's reads leave before a local write reaches the PDS, so
the read result would erase the write until the next load.

`localWritesFor(token, queuedOps)`:

```js
const mark = activeLoads.get(token) ?? writeClock
const out = new Map()
for (const op of queuedOps || []) out.set(op.key, { op, queued: true })
for (const [key, j] of journal) {
  if (j.done <= mark) continue                  // was on the PDS before this load began
  const cur = out.get(key)
  if (!cur || (j.op.ts || 0) >= (cur.op.ts || 0)) out.set(key, { op: j.op, queued: !!cur || j.done === Infinity })
}
return out
```

`overlayLocalWrites(slices, local)`: process ops sorted by `ts` asc. If none,
return `slices` untouched (no re-sort). Otherwise copy `trackers`,
`entriesByTracker` and every `LIST_SLICE` array, then for each `{ op, queued }`:

```
space = op.space || null; put = op.type == 'put'
uri   = space ? buildSpaceRecordUri(space, did, op.collection, op.rkey) : at://did/collection/rkey
isIt(r)   = r && r.rkey == op.rkey && (spaceOf(r) || null) == space
yields(r) = !queued && r && String(r.value?.updatedAt || '') > String(op.record?.updatedAt || '')
rec(prev) = { uri, cid: prev?.cid ?? null, rkey: op.rkey, ...(space ? { space } : {}), value: op.record }

tracker collection (SUBSTRATE_OF):
  i = trackers.findIndex(isIt); prev = trackers[i]
  if put && yields(prev): skip
  remove i (if found); if put: push { substrate, ...rec(prev) }; trackersMoved = true
entry:
  put: tracker = op.record?.tracker (none → skip); list = entries[tracker] || []
       prev = list.find(isIt); if yields(prev): skip
       entries[tracker] = [...list without isIt, rec(prev)].sort(byEntryTime)
  delete: for every tracker list containing isIt: remove it; empty list → delete the key
LIST_SLICE collection:
  i = list.findIndex(isIt); if put && yields(list[i]): skip
  put: i >= 0 ? list[i] = rec(list[i]) : list.unshift(rec(null))
  delete: i >= 0 → splice
SINGLETON_SLICE collection, only when rkey == 'self' && !space:
  prev = slices[key]; if put && yields(prev): skip
  slices[key] = put ? { uri, cid: prev?.cid || null, rkey: 'self', value: op.record } : null
anything else (timer, comment, …): ignored
after: if trackersMoved: trackers.sort(byNewest); checkinRecords.sort(byOccurrence)
```

A queued op always wins (the drain will write it anyway). An op that already
reached the PDS after the load began yields only to a strictly newer
`updatedAt` on the PDS copy (another device edited later). Records without
`updatedAt` (entries, follows, likes, referral) never yield.

`journalFlushed` keeps the entry (stamped `done = ++writeClock`) only while a
load is active; `endLoad` prunes entries every remaining load has seen
(`done <= min(marks)`); queued entries (`done = Infinity`) are never pruned.

### 2.7 Singletons and `known`

- A singleton slice is **known** when `state[slice] != null` or the slice is in
  `known` (a load confirmed the record absent, or the snapshot said so).
- `known` is restored from the snapshot filtered to the five slice names, merged
  with `confirmed` after each landed load, cleared on reset.
- `confirmSingleton(slice)`:
  1. known → `true`.
  2. no agent/did, offline, or no loader → `false`.
  3. in flight → the same promise.
  4. read the record (`SINGLETON_LOADERS[slice]`) and the outbox op at
     `opKey(did, collection, 'self')` (errors → null). Session changed → false.
     Known meanwhile → true. Value = the queued op (put → row `{ uri, cid: null,
     rkey: 'self', value: op.record }`, delete → `null`) if any, else the read.
     `known.add(slice)`, `set({ [slice]: value })`, persist, `true`.
  5. a throw → `false`. Always clears `_confirming`.
- `singletonReady(slice)` = confirm, else toast `NOT_LOADED[slice]` (`'info'`,
  4000 ms) when that slice has a message (preferences, profile, checkins).
- Writers: `savePreferences`, `saveProfile`, check-in actions → `singletonReady`
  (toast); `saveProgress`, `recordReferral`, `deleteTracker`'s check-in cleanup →
  `confirmSingleton` (quiet). `saveQuickLog` refuses synchronously when unknown
  and fires `singletonReady` for the toast.
- Merge-writes always rebuild from `state[slice]?.value || {}` and stamp
  `createdAt: cur.createdAt || now`, `updatedAt: now`, `$type`. The `cid` is
  carried from the held row (`state[slice]?.cid || null`). `referral` is the
  exception: never merged, written once, no `updatedAt`.

### 2.8 The running clock

**Record**: `to.atpota.tracker.timer/self` = `{ $type, tracker, startedAt,
createdAt: startedAt, category?, note? }`. In memory: `{ trackerUri, startedAt,
category: string|null, note: string|null }`.

**Local (device-only) clock**: a clock whose `trackerUri` is a space URI never
writes or deletes the singleton (`putRunningTimer` returns after bumping the
epoch; `clearRunningTimer` deletes only when the clock it clears was public). It
lives only in `state.runningTimer` and the snapshot.

**Epoch**: `bumpTimerEpoch()` runs in `putRunningTimer` and `clearRunningTimer`,
i.e. on start, restore, category/note edits, stop, cancel. A load that saw the
epoch change while reading keeps the local clock.

**`stopClock()` single-flight**: if `stopping` → return it; no clock → resolved
`null`; else `stopping = doStopClock().finally(() => stopping = null)`.

`doStopClock()`:

```
running = state.runningTimer; none → null
seconds = Math.round((Date.now() - Date.parse(running.startedAt)) / 1000)
if seconds < 1: await clearRunningTimer(); return null            // sub-second blip (499 ms discards, 500 ms commits)
tracker = currentTracker(running.trackerUri)
if !tracker:
  if isLocalClock(running):
    if status == 'ready' && localClockOrphaned(running):
       await clearRunningTimer(); toast('This clock’s tracker is gone, so its session wasn’t saved.', 'info', 4000); return null
    toast('This clock’s tracker hasn’t loaded yet. Try again in a moment.', 'info', 4000); return null   // clock kept
  if status == 'ready': await clearRunningTimer()      // genuinely gone; before hydration keep it
  return null
if tracker.value?.archivedAt: toast('Unarchive this tracker to save the running session', 'info', 4000); return null  // kept running
result = await addTimeEntry(tracker, { startedAt: running.startedAt, endedAt: nowIso(), category, note })
if result?.ok: await clearRunningTimer()
return result
```

`localClockOrphaned(running)`:

```
p = parseSpaceUri(running.trackerUri); space = p?.spaceUri; st = getSpaceState()
if !space || st.status in ('idle', 'checking'): false
if !st.supported: return st.reason != null           // definitely unsupported → orphaned
if !allSpaceUris().includes(space): return st.status == 'ready'
return !!p.collection && _spaceTrackerReads.get(space)?.has(p.collection)   // its collection read and it wasn't there
```

**`startClock`**: stops (and commits) any running clock first; if a clock is
still running after that (archived, not loaded) it returns the prior result
without starting. Returns the prior stop result (or null), which the check-in
Undo uses with `restoreClock`.

**Swift's `at`** (00 §3.17, not in the JS): `stopClock(at:)` with a given `at`
before the running clock's start (both dates) keeps that clock and answers nil,
with nothing committed, queued or said: the replayed stop was for an earlier
clock, and a later one (another device's, which a load brought in) runs. So
`startClock(_:at:)` then starts nothing, as the later start wins in
`resolveClock`. With no `at` the blip rule above stands, a clock started after
now included.

**`resolveClock(timerRec, timerLocal, epochAtStart)`** (verbatim):

```js
if (timerEpoch !== epochAtStart || timerRec === undefined) return { running: state.runningTimer }
const read = clockFrom(timerRec?.value)
const op = timerLocal?.op || null
const opClock = op?.type === 'put' ? clockFrom(op.record) : null
const opAt = opClock ? Date.parse(opClock.startedAt) : op?.ts || 0
const local = op && (timerLocal.queued || !read || sameClock(read, opClock) || !(Date.parse(read.startedAt) > opAt)) ? op : null
const remote = local ? opClock : read
const leaked = !local && isLocalClock(remote)
const mine = isLocalClock(state.runningTimer) ? state.runningTimer : null
if (!mine) return { running: remote, dropSingleton: leaked }
if (!remote || sameClock(remote, mine)) return { running: mine, dropSingleton: leaked }
if (Date.parse(remote.startedAt) >= Date.parse(mine.startedAt)) {
  return { running: remote, handoff: { running: mine, endedAt: remote.startedAt }, dropSingleton: leaked }
}
return { running: mine, handoff: { running: remote, endedAt: mine.startedAt }, dropSingleton: true }
```

Meaning: the local op wins while queued, or when the read shows no clock, the
same clock, or one started no later than the op. A flushed op loses only to a
DIFFERENT clock started strictly after it (another device's newer start). Two
clocks (a device-local space clock and a PDS clock): the later start runs, the
earlier is committed as a session ending where the later began
(`commitClockAt`, needs ≥ 1000 ms and a live, unarchived tracker). A PDS
singleton naming a space tracker (`leaked`) moves to this device and the public
record is deleted.

**Conflicts** (`timerConflicts`): `findSessionConflicts(entriesByTracker)`
groups completed sessions (both `startedAt` and `endedAt`) per tracker by exact
`startedAt` string; a group of 2+ is a conflict `{ trackerUri, startedAt,
sessions: [{ rkey, endedAt, seconds: Number(value) || 0 }] sorted by endedAt }`.
Recomputed: on snapshot paint, every load, `editTimeEntry`, `deleteTimeEntry`,
`resolveTimerConflict`, and `restoreEntry` of a time entry. NOT on
`addTimeEntry` (a fresh session cannot collide unless two stops share a
startedAt, which a load will surface).

### 2.9 Entry record shapes (exact)

```js
// number (deterministic day rkey = deterministicEntryRkey(trackerUri, date))
{ $type: 'to.atpota.tracker.entry', tracker, trackerKind: 'number', date, value /* scaled int */, visibility, createdAt, note? /* opts.note truthy */ }
// editDay: + createdAt kept from the existing entry, visibility from existing || tracker || 'unlisted', note (opts.note !== undefined ? trimmed : existing.note) if truthy, backfill: true kept; auto dropped
// connected (sync): { $type, tracker, trackerKind: 'number', date, value, visibility: cur.value.visibility || 'unlisted', auto: true, createdAt: `${date}T12:00:00.000Z`, backfill?: true }
// time (TID rkey)
{ $type, tracker, trackerKind: 'time', date: todayLocalDate(startDate), value /* whole seconds */, startedAt: start.toISOString(), endedAt: end.toISOString(), visibility, createdAt, choice? /* trimmed category */, note? /* trimmed */ }
// list (TID rkey)
{ $type, tracker, trackerKind: 'list', date: date || today, value: 1, visibility, createdAt, note? , choice?, title?, images? /* slice(0, 4) */ }
// dataset (TID rkey) — NO value key, ever (R15)
{ $type, tracker, trackerKind: 'dataset', date: date || today, fields /* [{key, value?|text?|choice?}] with key != null */, visibility, createdAt, note?, images? }
// game (TID rkey)
{ $type, tracker, trackerKind: 'game', date: date || today, rounds: [{ index, fields, oppFields? }], startedAt, endedAt?, result? /* win|loss|draw */, opponent?, value? /* my scored total, scaled */, visibility, createdAt }
```

Rules:

- **Number**: `value` for `op: 'add'` = `(Number(existing?.value?.value) || 0) +
  value`. The guardrail runs on the final value: `checkGuardrail(tracker.value?.entry,
  next, tracker.value?.scale || 0, tracker.value?.unit)` → `{ ok, message }`;
  refused → toast `message` (info). `logNumber` stamps a fresh `createdAt` each
  re-log (the counter keeps the day's original). The visibility/scale/entry
  bounds are read from the PASSED `tracker.value`, not the current one.
- **Time**: `value = Number.isFinite(durationSeconds) ? Math.max(0,
  Math.round(durationSeconds)) : Math.max(0, Math.round((end - start) / 1000))`.
  A session crossing midnight belongs wholly to `startedAt`'s local day.
  `editTimeEntry`: when either time is passed, `start = new Date(startedAt ??
  record.startedAt || record.createdAt)`, `end = new Date(endedAt ??
  record.endedAt || record.startedAt || record.createdAt)`; both re-normalised
  to ISO; `value` and `date` recomputed from them. `category`/`note`:
  `undefined` = keep, blank = delete key.
- **List**: `addListEntry` needs trimmed text or choice; `editListEntry` keeps
  the original date/createdAt/visibility; `text`/`choice` `undefined` = keep the
  stored (trimmed) value; resulting both empty → refuse; `title !== undefined`
  → `String(title).trim()` else stored; empty → delete; `images`: array → set
  (`slice(0, 4)`) or delete when empty; `undefined` → keep.
- **Dataset**: `editRow` `fields !== undefined` → array filtered to `key != null`
  (non-array → `[]`); never introduces `value`.
- **Game** (helpers):
  - `scoringOf(t) = t?.value?.scoring || null`;
    `scoringScale(t)`: no `sc.key` or `sc.aggregation === 'count'` → 0; else the
    `roundFields` entry with that key's `scale || 0`.
  - `normalizeRound(round)`: `{ fields: clean(round.fields) }` plus `oppFields`
    only when its cleaned list is non-empty (`clean` keeps objects with
    `key != null`).
  - `isCricket(t) = t?.value?.entryMode === 'cricket'`.
  - `withGameTotal(t, record)`: cricket → `value = cricketState({ value: record
    }).mine.points`; else when `sc?.key`: `real = gameSessionTotal({ value:
    record }, sc, { side: 'mine', scale })`; `real != null` → `value =
    toStored(real, scale)`, else delete `value`. No scoring → `value` untouched.
  - `resultModeOf(t) = t.value?.resultMode || (t.value?.format === 'solo' ? 'none' : 'derived')`.
  - `scoredResult(t, record)`: cricket → `deriveCricketResult`, else
    `deriveGameResult({ value: record }, scoringOf(t), { scale: scoringScale(t) })`.
  - `stampResult(t, record, explicit)`: `res = explicit`; if null and mode is
    `derived` → `scoredResult`; set `record.result` only for `win|loss|draw`.
  - `withRounds(t, cur, rounds)`: `record = withGameTotal(t, { ...cur.value,
    rounds })`; if the match is finished (`endedAt || result`) and mode is
    `derived` and the stored result equals what the OLD scores gave (or is
    absent): delete result and re-stamp from the new scores. A hand-set result
    (differs from the old scores) is kept.
  - `addGameRound` pushes `{ index: rounds.length, ...normalizeRound(round) }`;
    `editGameRound` replaces index `i` with `{ index: i, ...normalizeRound }`;
    `deleteGameRound` filters and re-indexes `index: i`.
  - `endGameSession`: `stampResult(t, withGameTotal(t, { ...cur.value, endedAt:
    nowIso() }), result)`, then auto-share. `logGameSession`: rounds indexed
    `0..`, `startedAt = endedAt = createdAt = now`, opponent trimmed, total +
    result, then auto-share. `setGameResult` sets/deletes only `result` (no
    auto-share, keeps endedAt). `setGameOpponent` sets/deletes trimmed opponent.
  - `putGameSession(t, rkey, record)` upserts by rkey (replacing the row with
    `{ rkey, value }`, dropping any loaded `uri`/`cid`), sorts, persists, puts.
  - Reads use `currentSession(uri, rkey)` (the CURRENT state row), so
    sequential edits build on each other.
- **All edits by rkey** (`editTimeEntry`, `editListEntry`, `editRow`,
  `setEntryVisibility`) start from the PASSED `entry.value` (`{ ...entry.value }`),
  not the current state copy, and replace the state row as `{ ...e, value }`
  (keeping its uri/cid).

### 2.10 Spaces in the store

- **Destination inference** (`enqueuePut`): explicit `space` argument, else
  `inferSpace(collection, record)`. Explicit destinations: trackers
  (`createTracker`/`updateTracker`/`putProject` pass `spaceOf(tracker)`),
  folders (`updateFolder` passes `spaceOf(cur)`; `createFolder` is always
  public), challenges (`create`/`update` pass the space), participations
  (`joinChallenge` passes `spaceOfUri(challengeUri)`), comments (pass the
  subject's space). Deletes ALWAYS pass `spaceOf(...)` of the parent/record
  (entries: `spaceOf(tracker)`), or nothing for public-only collections
  (follows, likes, blocks, dashboards, widgets, timer).
- Records that never go into a space: preferences, progress, referral, profile,
  checkins, checkin occurrences, timer, follows, likes, blocks, dashboards,
  widgets.
- **Visibility in a space** is always `'unlisted'`: `createTracker` (after the
  default), `createChallenge`, `joinChallengeByClone`, `postComment`.
- **`mergeSpaceData(base, read)`**:

```
st = getSpaceState()
unknown = st.status in ('idle','checking') || (!st.supported && st.reason == null)
if unknown: return withHeldSpaceRecords(base)           // keep what we have; partial NOT set
if !st.supported: return base                           // definitely no spaces: drop space records
uris = allSpaceUris(); if none: return base
try bundles = await all(uris.map(u => loadSpaceBundle(agent, did, u))); streak['*'] = 0 (delete)
catch: s = streak['*'] + 1; if s >= 3: return { ...base, partial: false }
       return { ...withHeldSpaceRecords(base), partial: true }
for b in bundles:
  failed = Set(b.failed)            // NSIDs whose read failed in that space
  s = failed.size ? streak[b.space] + 1 : 0 (0 → delete)
  accepted = s >= 3; holding = accepted ? ∅ : failed
  held(list, collectionOf) = list.filter(r => spaceOf(r) == b.space && holding.has(collectionOf(r)))
  read?.set(b.space, Set(SPACE_TRACKER_COLLECTIONS − failed))
  if !accepted && (failed has folder || any tracker collection): partial = true
  trackers += b.trackers + held(state.trackers, t => C[t.substrate])
  folders += b.folders + held(state.folders, folder)
  challenges += b.challenges + held(state.challenges, challenge)
  participations += b.participations + held(state.participations, challengeParticipant)
  if holding.has(entry): copy every state entry list whose tracker URI is in b.space
  copy every b.entriesByTracker list (overwrites)
trackers.sort(byNewest)
return { trackers, entriesByTracker, folders, challenges, participations, partial }
```

A failing challenge/participant/entry read does not mark the load partial (only
folder and tracker collections do), but still holds the old records.
`SPACE_TRACKER_COLLECTIONS` = the six substrate NSIDs.

`spaceService.loadSpaceBundle` itself never rejects: each of its reads is
caught and named in `failed` (a failed tracker listing names all six substrate
NSIDs; the list is de-duplicated, in order of failure). So the `'*'` streak only
covers an unexpected throw. 03-services declares the Swift method non-throwing
with `failed: [String]`; §3.3 below keeps `async throws` and a `Set`. Either
works: with a non-throwing method the `'*'` branch is dead code, and the store
only tests membership in `failed`.

- **`subscribeSpaces` handler** (registered at module load, always on):

```
if !agent || !did: return
st = getSpaceState(); if st.status == 'checking': return
key = `${st.supported}:${allSpaceUris().join('|')}`
if key == _lastSpaceKey: return
first = _lastSpaceKey === null; _lastSpaceKey = key
if first && !allSpaceUris().length: return        // the running load covers it
load()
```

- **Leak-rule refusals** (toasts, `'error'`): `reachableMembers` (folder),
  widget create/update, linked milestone (`refuseLink`), `joinChallenge` (tracker
  and challenge in different places), `likeSubject` (any space subject),
  `postComment` (space type without `comment`), check-in trackers ('Trackers in
  a private space can’t be in a check-in.'). Silent sanitizers: `createTracker`
  drops an unreachable `source`, `keepReachableLinks` turns unreachable linked
  steps into plain not-done steps, `saveQuickLog` drops space items,
  `cleanCheckinTrackers` drops space URIs, `answerOccurrence`/`skipOccurrence`
  refuse a space tracker (`{ok:false}`) and never list a space entry URI,
  `mergedOccurrence` falls back to the local copy if the merge names a space,
  and the drain's backstop drops any public put that names a space.
- **Auto-share is a hard stop for space trackers** (both share paths return
  before any bookkeeping).

### 2.11 Connected-tracker sync (forward and history)

`syncConnectedTracker(tracker, { history = false })`:

```
if !agent || !did: { ok: false }
cur = currentTracker(tracker.uri) || tracker
if !isConnectable(cur) (substrate != 'number'): { ok: false }
conn = cur.value.connection; if !conn?.collection || _syncing.has(cur.uri): { ok: false }
_syncing.add(cur.uri)
try:
  scale = cur.value.scale || 0
  connectedDate = localDateOf(conn.connectedAt) || todayLocalDate()
  since = history ? null : connectedDate
  { records, capped } = await listForeignRecords(agent, did, conn.collection)   // values only, up to maxPages
  if !currentTracker(cur.uri): { ok: false }       // deleted meanwhile (its entry deletes are queued)
  derived = deriveEntries(records, conn, scale, { since })   // [{ value: { date, value } }]
  derivedByDate = Map(date → value)
  existing = state.entriesByTracker[cur.uri] || []
  manual = existing.filter(e => !e.value?.auto); manualDates = Set(manual dates)
  autoByDate = Map(existing auto entries by date)
  puts = []; deletes = []
  for (date, value) in derivedByDate:
    if manualDates.has(date): continue             // never overwrite a manual log (same rkey)
    prev = autoByDate.get(date)
    if !prev || Number(prev.value.value) !== Number(value): puts.push({ date, value, backfill: date < connectedDate })
  if !history || !capped:
    for date in autoByDate.keys():
      if !history && date < connectedDate: continue   // forward never prunes pre-connect history
      if !derivedByDate.has(date): deletes.push(date)
  if no puts and no deletes: { ok: true, capped, changed: 0 }
  if !currentTracker(cur.uri): { ok: false }
  nextAuto = Map(autoByDate)
  for d in deletes: nextAuto.delete(d); enqueueDelete(entry, deterministicEntryRkey(cur.uri, d), spaceOf(cur))
  for p in puts: record (connected shape, §2.9); nextAuto.set(date, { rkey, value: record }); enqueuePut(entry, rkey, record)
  set({ entriesByTracker: { ...state.entriesByTracker, [cur.uri]: [...manual, ...nextAuto.values()].sort(byEntryTime) } })
  persist()
  { ok: true, capped, changed: puts.length + deletes.length }
catch: { ok: false }          // transient; next resync retries
finally: _syncing.delete(cur.uri)
```

- Forward mode runs after EVERY landed load for every connected tracker,
  sequentially (`syncAllConnections`).
- History (backfill) mode is additive when `capped` (a paging cap); when the
  whole collection was read it also deletes auto days that no longer count.
- `backfillWithFeedback` toasts (verbatim):
  - failure online: `'Couldn’t bring in past history. Try again.'` (`'error'`)
  - failure offline: `'Bringing in past history needs a connection. Try again when you’re back online.'` (`'error'`)
  - success: `` res.changed ? `Brought in ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ', from your latest records only' : ''}.` : 'Nothing new to bring in.' `` (`'success'`)
- `connectTracker(tracker, connection)`: `prev` = current connection; `same =
  prev?.collection === connection?.collection`; `connectedAt = same &&
  prev?.connectedAt ? prev.connectedAt : nowIso()`; `conn = { ...connection,
  connectedAt }`; if same and `prev.backfilledAt` and the new one has none, keep
  it; `await updateTracker(tracker, { connection: conn })`; `await
  refreshConnection(tracker)`.
- Manual writers refuse connected trackers (`hasConnection(current || passed)`
  = `!!tracker?.value?.connection?.collection`): `logNumber`, `editDay`,
  `stepCounter` toast 'It logs itself from another app, so there’s nothing to
  log by hand.'; `clearDay` returns silently.
- `copyTracker` re-stamps `connection.connectedAt = nowIso()` and deletes
  `backfilledAt` (a copy starts tracking now).
- `seedOnboarding` fires `refreshConnection` for each created connected tracker.

### 2.12 Auto-share hooks

`maybeAutoShare(tracker, { isNew, note, valueScaled, prevMaxScaled })`,
wrapped in try/catch that swallows everything:

```
if !isNew || !agent || !did: return
cur = currentTracker(tracker.uri) || tracker; share = cur.value.share
if !share?.enabled: return
if preferences.value.autoShareEnabled === false: return           // global pause
if hasConnection(cur) || cur.value.archivedAt: return
if spaceOf(cur): return                                           // hard stop
entries = state.entriesByTracker[tracker.uri] || []
trigger = share.trigger || 'cadence'; fire = false; event = 'log'; contentOpts = { note }
cadence: every = Math.max(1, Math.floor(share.every) || 1); fire = bumpAndShouldShare(did, uri, every).fire
goal:    reached = substrate == 'time' ? deriveGoalStatus(cur, entries).met === true : goalReached(cur, entries)
         if reached && !hasFiredMilestone(did, uri, 'goal'): markMilestone(.., 'goal'); fire; event = 'goal'
record:  if valueScaled != null && prevMaxScaled > 0 && valueScaled > prevMaxScaled: fire; event = 'record'; contentOpts = { note, valueScaled }
streak:  series = substrate == 'time' ? dailyItemCounts(entries) : entries
         m = streakMilestone(habitStreak(series, habitPeriod(cur), habitTarget(cur)))
         if m && !hasFiredMilestone(did, uri, `streak-${m}`): markMilestone; fire; event = 'streak'
if !fire: return
content = logShareContent(cur, { ...contentOpts, event })
if !hasSharedBefore(did, uri): openBskyCompose({ kind: 'log', trackerUri: uri, firstRun: true, message, embed, link, ogImageUrl }); return
await sendComposedPost(agent, did, { message, embed, ogImageUrl }); pushToast('Shared to Bluesky', 'success', 2500)
```

- The cadence counter bumps on every new datapoint even when the window fires
  a preview. The first post is a preview; the composer calls
  `markTrackerShared(uri)` only when the user actually posts.
- `isNew` per writer: `logNumber` = no entry that date before; counter = first
  write of the day; time/list/dataset/game end/log = always true; `editDay`,
  edits, restores never share. `prevMaxScaled` is only passed by number writers
  (`logNumber`: `allTimeMaxScaled(priorList)`; counter: max excluding today), so
  `'record'` can only fire for number trackers.
- `maybeAutoShareMilestone(tracker)` (called from `toggleMilestone` when a
  manual step becomes done): same guards minus connection/isNew; `ms =
  milestones`, `done = count(m.done)`, `total = ms.length || 1`, `pct =
  Math.round(done / total * 100)`. Trigger `goal`: `done >= total && total > 0`
  and not latched → latch `'goal'`, event `'goal'`. Anything else → cadence
  (every N completions). Content: ``accountabilityPost({ name: cur.value.name ||
  'My project', substrate: 'project', event, figure: { valueText: `${pct}%
  complete` }, share, handle, ref })``. Then the same preview/post branch. Note
  it counts STORED `done` (linked rows never store it).
- Swift: run the decision part synchronously on the main actor right after the
  write (the JS prefix up to the first `await` runs synchronously), and only the
  network post in a `Task`.

### 2.13 Counter serialisation (`stepCounter`)

```
key = `${tracker.uri}::${date}`
prior = _counterState.get(key)
base = prior ? prior.value : Number(entries.find(e => e.value.date === date)?.value?.value) || 0
next = Math.max(0, base + delta)
entry = { value: next, chain: null }; _counterState.set(key, entry)
entry.chain = (prior?.chain || resolved).then(() => _writeCounter(tracker, date, next, opts))
                .catch(() => ({ ok: false, value: next }))
                .finally(() => { if (_counterState.get(key) === entry) _counterState.delete(key) })
return entry.chain
```

Swift: `base + delta` saturates at `Int`'s ends (`addingReportingOverflow`):
the day's stored value and the step are record data (05's `OneTapAction.step`
is `Int.max` for a step past `Int`), and a plain `+` traps where the JS's
doubles add.

`_writeCounter`: record with `createdAt = existing?.value?.createdAt ||
nowIso()` (the day's first write stamps it), `visibility` from the CURRENT
tracker, `note` if `opts.note` truthy; upsert by date; persist; put; if it was a
new day → `maybeAutoShare(…, { isNew: true, valueScaled: value, prevMaxScaled:
allTimeMaxScaled(priorList without that date) })`. Returns `{ ok: true, value }`.
`clearDay` deletes the accumulator so a later tap after a clear starts from 0.
Invariant (the store's own smoke test): ten rapid taps offline → value 10 in
state AND exactly one coalesced outbox op whose record has `value: 10`.

### 2.14 Projects

- **Invariant**: a persisted milestone with `trackerUri` never carries `done`
  or `doneAt` (`putProject` and `updateTracker` with `'milestones' in fields` and
  `copyTracker` all strip). Manual rows keep `done`/`doneAt`.
- Milestone row: `{ id /* TID */, title, done?, doneAt?, order, trackerUri?, weight? }`.
- `projectMilestoneStatus(project)` builds FRESH objects:
  - manual: `{ ...m, done: !!m.done, linked: false, goalStatus: null, broken: false, indeterminate: false }`
  - linked, tracker missing: `{ ...m, done: false, linked: true, goalStatus: null, broken: true, indeterminate: false }`
  - linked: `goalStatus = deriveGoalStatus(linked, state.entriesByTracker[m.trackerUri])`
    (entries may be `undefined`); `indeterminate = !!goalStatus?.indeterminate`;
    `done = goalStatus?.met === true`; `broken = !indeterminate && goalStatus?.met == null`.
- `projectPercent(project)`: no rows → `{ percent: 0, indeterminate: false, done:
  0, total: 0 }`; weight `w = Number(r.weight) > 0 ? Number(r.weight) : 1`;
  every row adds `w` to the denominator; indeterminate rows add nothing to the
  numerator and set `indeterminate`; done rows add `w`. `percent = den ? num /
  den : 0` (0..1).

### 2.15 Trackers: create, copy, update, delete

`createTracker(substrate, fields, opts)`:

```
collection = TRACKER_COLLECTIONS[substrate]; space = opts.space || null; rkey = TID; t0 = nowIso()
record = { $type: collection, ...fields, createdAt: t0, updatedAt: t0 }
if record.visibility === undefined: record.visibility = getDefaultVisibility()      // 'public' only if preferences say so
cleanPrompt(record)
if space: record.visibility = 'unlisted'
if record.source?.uri && !canReference(space, record.source.uri): delete record.source
if Array.isArray(record.milestones): record.milestones = keepReachableLinks(record.milestones, space)   // NOT stripLinkedDone
if record.engagement === undefined: def = preferences.value.defaultEngagement; if def && def != 'everyone': record.engagement = def
tracker = { substrate, uri: space ? buildSpaceRecordUri(space, did, collection, rkey) : at://did/collection/rkey, cid: null, rkey, ...(space ? { space } : {}), value: record }
set({ trackers: [tracker, ...trackers] }); persist(); enqueuePut(collection, rkey, record, space)
return tracker
```

`copyTracker(substrate, record, source, opts)`: drop `$type, createdAt,
updatedAt, archivedAt, visibility` from the source; `opts.visibility` → set
`'public'` or `'unlisted'`; milestones: linked rows lose `done`/`doneAt`, manual
rows get `done: false, doneAt: undefined`; connection re-stamped (§2.11);
`source?.uri` → `fields.source = { uri, did?, handle? }`; `createTracker(substrate,
fields, { space: opts.space })`.

`updateTracker(tracker, fields)`:

```
collection = TRACKER_COLLECTIONS[substrateOf(tracker)]      // substrateOf = t.substrate ?? t.kind
cur = currentTracker(tracker.uri) || tracker
record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
if 'prompt' in fields: cleanPrompt(record)
space = spaceOf(cur)
if record.source?.uri && !canReference(space, record.source.uri): delete record.source
if 'milestones' in fields && Array.isArray(record.milestones): record.milestones = stripLinkedDone(keepReachableLinks(record.milestones, space))
replace the value of the tracker with that uri (keeping substrate/uri/cid/rkey/space); persist
enqueuePut(collection, tracker.rkey, record, space)
```

`deleteTracker(tracker)` (order matters):

```
if noAccount(): return
collection = by substrate; space = spaceOf(tracker); entries = state.entriesByTracker[uri] || []
set({ trackers without it, entriesByTracker without its key }); persist()
forgetRefused(uri)                                  // its page then says it is gone, not unsaved (§1.18)
if runningTimer?.trackerUri == uri: await clearRunningTimer()
await enqueueDelete(collection, tracker.rkey, space)
await enqueueDeletes(entry, entries.map(e => e.rkey).filter(Boolean), space)     // one bulk transaction
for f in folders whose members include uri: await updateFolder(f, { members: without uri })
list = (await confirmSingleton('checkins')) ? checkinList() : []
if any check-in lists uri: await putCheckins({ checkins: list.map(c => ({ ...c, trackers: c.trackers without uri })) })
```

Past occurrences keep the URI (history). Dashboards/widgets/linked milestones/
participations pointing at the tracker are NOT cleaned (widgets resolve
missing trackers; linked milestones show "broken").

### 2.16 Challenges

`joinChallenge({ challengeUri, trackerUri, substrate, joinedVia, displayName })`:
`space = spaceOfUri(challengeUri)`; if `(spaceOfUri(trackerUri) || null) !==
(space || null)` → toast `LEAK_REFUSED.challenge`, return `null`. rkey =
`` deterministicRkey(`${did}|${challengeUri}`) `` (re-joining upserts). Record `{
$type: challengeParticipant, challenge, tracker, trackerKind: substrate,
createdAt, joinedVia?, displayName? }`. State: `[participation, ...others
without that challenge]`. Put with `space`.

`joinChallengeByClone(challenge, displayName)`:

```
v = challenge.value || {}; substrate = v.substrate; none → null
tpl = v.template || {}
record = { name: v.name || 'Challenge', visibility: 'public' }
if v.icon || tpl.icon: record.icon = v.icon || tpl.icon
if substrate != 'project': record.inputMethod = tpl.inputMethod || (dataset ? 'form' : time ? 'clock' : 'value')
for k in ['unit','scale','rating','vocabulary','categories','fields','rollups']: if tpl[k] !== undefined: record[k] = tpl[k]
if project: record.milestones = (tpl.milestones || []).map(({ done, doneAt, ...m }) => ({ ...m, done: false })); record.startDate = nowIso()
if v.goal && v.goal.type: record.goal = v.goal
space = spaceOf(challenge); if space: record.visibility = 'unlisted'
tracker = await createTracker(substrate, record, { space })
await updateTracker(tracker, { source: { uri: challenge.uri } })     // a second put on the same key (coalesces)
await joinChallenge({ challengeUri: challenge.uri, trackerUri: tracker.uri, substrate, joinedVia: 'clone', displayName })
return tracker
```

Quirks to keep: a `list` challenge without a template input method clones with
`inputMethod: 'value'`; a project clone's linked milestones keep `trackerUri`
and get `done: false` (then `createTracker` only runs `keepReachableLinks`, so
the stored linked row carries `done: false` until the next `putProject`).

`reachableTemplate(record, space)`: when `record.template.milestones` is an
array → `template = { ...template, milestones: keepReachableLinks(ms, space) }`.

### 2.17 Comments and the social graph

- `postComment`: `space = spaceOfUri(subjectUri)`; space whose type lacks
  `comment` → toast `LEAK_REFUSED.comment`, `null`. Record `{ $type: comment,
  subject: subjectUri, text: String(text || '').trim(), visibility: space ?
  'unlisted' : visibility, createdAt, subjectDid?, subjectCollection? }`; put
  with `space`; returns `{ uri (space-form or public), rkey, space?, value }`.
  Not added to state.
- Deterministic rkeys: follow and block `` deterministicRkey(`${did}|${subjectDid}`) ``;
  like `` deterministicRkey(`${did}|${subjectUri}`) ``; participation
  `` deterministicRkey(`${did}|${challengeUri}`) ``. Un-actions use the stored row's
  rkey if present, else recompute.
- `followUser` refuses a blocked account; `blockUser` drops a follow.

### 2.18 Check-in setup normalisation

`cleanPauses(list)`:

```js
for (const p of Array.isArray(list) ? list : []) {
  const a = timeOf(p?.start)
  if (!Number.isFinite(a)) continue
  if (p.end == null) out.push({ start: p.start })
  else if (timeOf(p.end) > a) out.push({ start: p.start, end: p.end })   // end must be strictly after start
}
return out.sort((x, y) => timeOf(x.start) - timeOf(y.start)).slice(-MAX_PAUSES)   // newest 64
```

`endPausesAt(pauses, at)`: for every pause with `end == null || end > at` set
`end = at` (mutates the fresh objects), then `cleanPauses` (a pause starting
after `at` now ends before it starts and is dropped).

`normalizeSchedule(schedule)`:

```js
const src = withoutDeviceFields(schedule && typeof schedule === 'object' ? schedule : {})   // drops times, window, remind, reminders, later
const kind = typeof src.kind === 'string' && src.kind ? src.kind : 'anytime'
if (!KNOWN_SCHEDULE_KINDS.includes(kind)) return { ...src, kind }          // unknown kind: pass through untouched
const { count, period, days, ...rest } = src
const out = { ...rest, kind }
if (kind === 'anytime') return out                                          // count/period/days dropped
const c = Math.trunc(Number(count))
out.count = Number.isFinite(c) ? Math.max(1, Math.min(24, c)) : 1
if (kind === 'count') out.period = period === 'week' ? 'week' : 'day'
if (kind === 'times' || kind === 'random') {
  const weekdays = [...new Set((Array.isArray(days) ? days : []).map((d) => Math.trunc(Number(d))))].filter((d) => d >= 1 && d <= 7).sort((a, b) => a - b)
  if (weekdays.length) out.days = weekdays
}
return out
```

(`Number('3')` is 3; `Number('x')` is NaN → count 1; `Math.trunc(2.7)` = 2.)
`withoutDeviceFields(obj)`: non-object or array → `{}`; shallow copy minus
`DEVICE_ONLY_KEYS = ['times', 'window', 'remind', 'reminders', 'later']`.

`normalizeCheckin(c)`:

```js
if (!c || typeof c !== 'object' || typeof c.id !== 'string' || !c.id) return null
const out = { ...withoutDeviceFields(c), name: clampText(c.name, 64), trackers: cleanCheckinTrackers(c.trackers), schedule: normalizeSchedule(c.schedule) }
if (c.paused) out.paused = true
else delete out.paused
const pauses = out.paused ? cleanPauses(c.pauses) : endPausesAt(cleanPauses(c.pauses), nowIso())   // resuming ends any open stretch now
if (pauses.length) out.pauses = pauses
else delete out.pauses
return out
```

Unknown fields from newer clients are kept. Because `putCheckins` normalises
EVERY check-in on every write, an unpaused check-in with an open pause gets it
closed at "now" on any edit.

`newCheckinId(wanted)`:

```js
const used = new Set([...checkinList().map((c) => c.id), ...state.checkinRecords.map((r) => r.value?.checkin)])
const base = String(wanted || '').toLowerCase().replace(/[^a-z0-9-]+/g, '-').replace(/-+/g, '-').slice(0, 28).replace(/^-+|-+$/g, '')
if (!base) return generateRkey()
if (!used.has(base)) return base
for (let i = 2; i < 1000; i++) if (!used.has(`${base}-${i}`)) return `${base}-${i}`
return generateRkey()
```

A deleted check-in's id stays used while any of its occurrence records exist.

`putCheckins(value = {})` (the setup chokepoint):

```
if !did || !singletonKnown('checkins'): return resolved       // callers await checkinsReady first
cur = state.checkins?.value || {}
checkins = []
for c in (Array.isArray(value.checkins) ? value.checkins : checkinList()):
  n = normalizeCheckin(c); if n && no existing with n.id: checkins.push(n)   // first id wins
record = dropUndefined({ ...cur, ...value, checkins: checkins.slice(0, 32), $type, createdAt: cur.createdAt || now, updatedAt: now })
pauses = cleanPauses(record.pauses); set or delete record.pauses
set({ checkins: { uri, cid: state.checkins?.cid || null, rkey: 'self', value: record } }); persist()
enqueuePut(checkins, 'self', record)
```

`updateCheckin(id, fields)`:

```
not ready → null; cur = list.find(id); none → null
merged = dropUndefined({ ...cur, ...fields, id: cur.id })
if fields.paused !== undefined && !!fields.paused !== !!cur.paused && fields.paused:
   merged.pauses = [...cleanPauses(fields.pauses !== undefined ? fields.pauses : cur.pauses), { start: nowIso() }]
if !clampText(merged.name, 64): merged.name = cur.name
if !merged.trackers: merged.trackers = cur.trackers
if !merged.schedule: merged.schedule = cur.schedule
if fields.trackers !== undefined: refuseSpaceTrackers(fields.trackers)      // toast; normalize drops them
next = normalizeCheckin(merged)
await putCheckins({ checkins: list.map(c => c.id == id ? next : c) })
return next
```

`pauseCheckins(until)`: `d = until instanceof Date ? until : new Date(until ??
NaN)`; invalid or `<= now` → `{ ok: false }`; not ready → `{ ok: false }`; `t =
now ISO`, `end = d.toISOString()`; `pauses = cleanPauses(setup.pauses)`; `last`
= final pause; if `last.start <= t && (last.end == null || last.end > t)` →
`last.end = end` (extend the running stretch), else push `{ start: t, end }`;
`putCheckins({ pausedUntil: end, pauses })`; `{ ok: true }`.

`resumeCheckins()`: `putCheckins({ pausedUntil: undefined, pauses:
endPausesAt(cleanPauses(setup.pauses), now) })` (the `undefined` key is removed
by `dropUndefined`).

Setup record shape: `{ $type: 'to.atpota.tracker.checkins', checkins: [{ id,
name, trackers: [uri], schedule: { kind, count?, period?, days? }, paused?,
pauses?: [{ start, end? }], …unknown }], pausedUntil?, pauses?, createdAt,
updatedAt }`. Clock times, random windows, reminders and Later NEVER reach it.

### 2.19 Check-in occurrences

Record `to.atpota.tracker.checkin/<checkinId>-<YYYY-MM-DD>-<n>`:
`{ $type, checkin, date, n, answered: [trackerUri], skipped: [trackerUri],
entries?: [entryUri], startedAt, finishedAt?, createdAt, updatedAt }`.

- `startOccurrence(checkinId, date = today, n = 1)`: no did → null; `num =
  Math.trunc(Number(n))`; refuse unless `CHECKIN_ID_RE.test(String(checkinId ||
  ''))`, `ISO_DATE_RE.test(String(date || ''))`, `1 <= num <= 99` → null. rkey =
  `${checkinId}-${date}-${num}`. Existing in state → returned untouched
  (idempotent: keeps answers and startedAt). Else `putOccurrence(rkey, {
  checkin, date, n: num, answered: [], skipped: [], startedAt: t0, createdAt: t0 })`.
- `putOccurrence(rkey, value)`: `record = dropUndefined({ ...value, $type,
  updatedAt: now })`; row `{ uri: at://did/checkin/rkey, cid: prev?.cid ||
  null, rkey, value }`; existing → replaced in place, new → appended then sorted
  `byOccurrence`; persist; `enqueueOccurrence`. Returns the row.
- `enqueueOccurrence(rkey, record)`: op `{ key: opKey(did, checkin, rkey), id,
  did, type: 'put', collection, rkey, record, space: null, ts }`. Its `base`:
  `_occSeen.get(rkey)` if present; else the queued journal op's `base` if it has
  one; else journal the op first, then read the outbox op for this key and take
  its `base` if it has one (absent stays absent). Then `enqueue(op)`.
- `noteOccurrencesSeen(records, local)` (only when the occurrence read
  succeeded): for each loaded record whose key has no local write, `_occSeen[rkey]
  = value`; forget every `_occSeen` rkey not in the load and not pending.
- `mergedOccurrence(op)` (in the drain, before the put):

```
try server = (await agent.com.atproto.repo.getRecord({ repo: did, collection, rkey })).data.value || null
catch e: if !isRecordNotFound(e): { if retryable(e) throw e; return op.record }   // permanent read failure: write ours
if !server: return op.record
base = _occSeen.has(rkey) ? _occSeen.get(rkey) : (op.base ?? null)
merged = mergeOccurrenceValues(op.record, server, base)
return namesSpace(merged) ? op.record : merged
```

- `occurrenceFlushed(op, written)`: `j = journal.get(op.key)`; `newer = !!j &&
  j.op.id !== op.id`; `_occSeen[rkey] = newer ? op.record : written`; if newer,
  or `written === op.record`, or `sameOccurrence(written, op.record)` → done.
  Else: if `j` (this op kept for an active load) → `j.op = { ...j.op, record:
  written }`; replace the state row's value with `written`; persist.
- `mergeOccurrenceValues(local, server, base)` (utils/checkinFlowMerge.js, pure):
  no server → local; no local → server; `answered`, `skipped`, `entries` are
  three-way set merges (`threeWay(local, server, base)`: local minus what the
  server removed since base, plus what the server added since base, capped at
  64); a tracker in both answered and skipped keeps this device's own choice
  (local answered → answer; local skipped → skip; else the server's);
  `entries` empty → key deleted; `startedAt`/`createdAt` → earliest parseable;
  `finishedAt`: if the server's differs from base's (`(server.finishedAt ||
  null) !== (base.finishedAt || null)`) → earliest of the two (or deleted when
  neither), else local's (deleted when local has none). Everything else is
  local's. Lists are de-duplicated strings (non-empty) before merging.
  `sameOccurrence(a, b)`: lists equal as sorted sets and equal
  `startedAt`/`finishedAt` (`|| null`).
- `answerOccurrence(occ, trackerUri, { entryRkey, entryUri })`: occurrence
  missing, no uri, or a space uri → `{ ok: false }`. `answered` += uri (if
  absent); `skipped` −= uri; entry uri (from `entryUriOf`) appended iff it's not
  a space uri, the tracker is unknown or `usesTidRkey` (time/list/dataset/game),
  not already listed, and the list has < 128; `entries: length ? entries :
  undefined`; `setLater(checkin, date, uri, false)`.
- `skipOccurrence`: same guards; `skipped` += uri; `answered` −= uri; entries =
  `entriesWithout(v.entries, uri, [entryUriOf(opts)])`; `setLater(…, false)`.
- `unanswerOccurrence(occ, uri, { entryRkey, entryUri, reopen = false })`:
  occurrence/uri missing → `{ ok: false }` (space uri allowed here); removes from
  both lists; entries as skip; `finishedAt: reopen ? undefined : v.finishedAt`.
  Does NOT touch Later.
- `finishOccurrence(occ)`: missing → `{ ok: false }`; already finished → `{ ok:
  true }` unchanged (first finish stands); else put `finishedAt: now`.
- Answers are ordinary entries written by the logging actions; a skip is never
  an entry (D-2).

### 2.20 Profile, progress, referral, onboarding, quick log

- `recordReferral(referrerDid, via = 'link')` (reasons verbatim):

```
if !did || !referrerDid: { ok: false, reason: 'signedOut' }
if referrerDid === did:   { ok: false, reason: 'self' }
if !singletonKnown('referral') && !(await confirmSingleton('referral')): { ok: false, reason: 'unconfirmed' }
if state.referral?.value?.referrer: { ok: false, reason: 'attributed' }
record = { $type: referral, referrer: referrerDid, via, createdAt: nowIso() }
set({ referral: { uri, cid: null, rkey: 'self', value: record } }); persist(); put referral/self
{ ok: true }
```

- `resolvePendingReferrer()` (after every landed load): no did → return; already
  attributed → `clearPendingRef()`, clear `pendingReferrer` if set, return; `ref
  = getPendingRef()` (KV `tracker-pending-ref`); none → return; `referrerDid =
  ref.startsWith('did:') ? ref : await resolveHandleToDid(ref) (errors → null)`;
  none or self → `clearPendingRef()` silently; else `set({ pendingReferrer: {
  did: referrerDid, ref } })`. Never writes the record.
- `acceptReferral()`: no pending did → `{ ok: false, reason: 'none' }`; `res =
  await recordReferral(pending.did, 'link')`; clear the code and the offer
  (only if `pendingReferrer.did` is still that DID) when `res.ok || reason ===
  'attributed' || reason === 'self'`; return `res` (`unconfirmed`/`signedOut`
  keep the offer).
- `seedOnboarding(items, groups)`: for each item with a substrate and an unseen
  `id` (no id is allowed and never de-duplicated): `createTracker(it.substrate,
  it.fields)`, remember `id → uri`; for each group: members = ids mapped to
  uris (missing dropped); none → skip; `createFolder({ name, members, icon? })`;
  then `refreshConnection` for every created connected tracker
  (fire-and-forget). Returns created trackers in order.
- `saveQuickLog(next)`: `normalizeQuickLog(next)` (utils/quicklog.js) → `{ items,
  removed }`; keep `it.type === 'folder' || canReference(null, it.uri)`;
  folders keep only public children; `removed` filtered to public uris.

### 2.21 Toast strings (complete, verbatim)

| Where | Message | Type, ttl |
|---|---|---|
| drain drop of puts (one toast per pass, `droppedWords(count)`) | `A change couldn’t be saved and was reverted.` (count 1); `` `${count} changes couldn’t be saved and were reverted.` `` (count 2 or more; the count runs on across passes while the toast is up, and a claim takes one off, §1.18) | error |
| drain leak backstop (once per pass, after the drop toast) | `A change that would have made private space data public wasn’t saved.` | error |
| outbox write failed | `Couldn’t queue an offline change.` | error |
| archived tracker | `This tracker is archived. Unarchive it to log.` | info |
| auto-share posted | `Shared to Bluesky` | success, 2500 |
| connected tracker | `It logs itself from another app, so there’s nothing to log by hand.` | info |
| guardrail | `checkGuardrail(...).message` (e.g. `Below the minimum of 2 km`) | info |
| stop, local clock orphaned | `This clock’s tracker is gone, so its session wasn’t saved.` | info, 4000 |
| stop, local clock not loaded | `This clock’s tracker hasn’t loaded yet. Try again in a moment.` | info, 4000 |
| stop, archived | `Unarchive this tracker to save the running session` (no period) | info, 4000 |
| linked milestone toggle | `This milestone completes automatically from its linked tracker.` | info |
| leak refusals | `LEAK_REFUSED.*` | error |
| singleton not loaded | `NOT_LOADED.*` | info, 4000 |
| check-in space tracker | `Trackers in a private space can’t be in a check-in.` | error |
| check-in cap | `You can have up to 32 check-ins.` | info |
| backfill | §2.11 | error / success |
| spaceStore | `Couldn’t create your private space.`, `Couldn’t create the group space.`, `Couldn’t name the group.`, `e.message \|\| 'Couldn’t add that member.'`, `e.message \|\| 'Couldn’t remove that member.'`, `Couldn’t delete the space.` | error |

Haptics fired by the store: `tapToggle` (`'light'` when un-completing,
`'medium'` when completing), `stepCounter` (`'light'`), `toggleMilestone`
(`'medium'` becoming done, else `'light'`), `likeSubject` (`'light'`). The app
gates them on `preferences.haptics !== false` and reduced motion.

### 2.22 Device-local stores

**`checkinDevice`**:

- `cleanTime(t)`: `TIME_RE` on the trimmed string → `HH:MM` with the hour
  padded (`'7:00'` → `'07:00'`), else null. `cleanTimes(list)`: map, drop
  nulls, de-duplicate, sort (string sort), at most 24.
- `cleanWindow(w)`: `from = cleanTime(w.from ?? w.start)`, `to = cleanTime(w.to
  ?? w.end)`; both valid and different → `{ from, to }` (from > to allowed: a
  window past midnight), else null.
- `setCheckinDevice(id, { times, window, remind })`: needs did and id (else
  `false`). Field `undefined` = keep; `times: null` → clear; a times list that
  cleans to empty → key removed; `window: null` or invalid → key removed;
  `remind` truthy → `true`, falsy → removed. An entry with no keys is removed.
  Writes the whole settings map and returns `true` (even when the window was
  refused).
- `setLater(id, date, uri, on = true)`: needs did, id, `DATE_RE` date, uri
  (else `false`); already in the wanted state → `true`; add (appended) or remove;
  then prune: drop keys with empty lists or whose date (after the last `|`) is
  older than 14 local days (`date >= cutoff` keeps); write; `true`.
- `setLetGo(key, on = true)`: needs did and `LET_GO_RE` (else `false`); already
  so → `true`; prune keys whose date (`split('|')[1]`) is before 3 local days
  ago; add or remove; write; `true`.
- `dateDaysAgo(days)`: local date `days` calendar days before today
  (`setDate(getDate() - days)`, DST-safe).
- Read failures fall back to `{}`/`[]`; the letGo list is filtered to valid keys
  and de-duplicated on read. Keyboard shortcuts: `localStorage[key] !== '0'`.

**`shareStore`**: see §1.17. Device-local on purpose (never a PDS record): each
device paces its own cadence; the counters are per DID.

### 2.23 `spaceStore` rules

- `refreshSpaces({ force })`:

```
if !agent || !did: { answered: false, listed: false }
g = gen; probe = await spaces.probeSupport(oauthClient, { force }); if g != gen: { false, false }
if !probe.supported:
  errorStatus = probe.error?.status ?? null
  if probe.reason == null && state.supported:            // no answer, but known to work: keep saying so
     set({ error: probe.error?.message || null, errorStatus }); return { answered: false, listed: false }
  set({ status: 'unsupported', supported: false, reason: probe.reason,
        error: probe.reason == null ? probe.error?.message || null : null,
        errorStatus: probe.reason == null ? errorStatus : null }); writeCache()
  return { answered: probe.reason != null, listed: false }
try uris = await spaces.listSpaces(agent)
    if g != gen: return undefined         // JS quirk: Swift returns { answered: false, listed: false }
    personal = the uri with type personal and authority == did; groups = type group → { uri, authority, skey, mine: authority == did }
    set({ status: 'ready', supported: true, reason: null, personal, groups, error: null, errorStatus: null }); writeCache()
    { answered: true, listed: true }
catch e: if g != gen: { false, false }
    set({ status: 'ready', supported: true, error: e.message, errorStatus: e?.status ?? null })   // keep the lists
    { answered: true, listed: false }
```

  `probeSupport` → `{ supported, reason: null|'backend'|'pds', error? }`
  (backend without the spaces capability → `'backend'`; a definite "not
  supported" from the PDS → `'pds'`, cached; anything else → `reason: null`).
- `createGroupSteps(draft, resume)`: unsupported → `{ uri: resume?.uri || null,
  failed: 'space', pending: resume?.pending || [], named: !!resume?.named, error:
  null, unsupported: true }`. Else `runGroupSteps({ owner: did, members, name },
  resume, ops)` with `createSpace = (await spaces.createSpace(agent, group, {
  skey: TID })) || buildSpaceUri(did, group, skey)`, `putMember(uri, m) =
  spaces.putMember(agent, uri, m, { read: true, write: true })`, `writeName(uri)
  = writeSpaceDescriptor(agent, did, uri, { name, description })`. `runGroupSteps`:
  members to add = `[owner, ...members]` de-duplicated in order; create the space
  if no `uri`; add `pending` one by one (stop at the first failure: `failed:
  'members'`, that DID first in `pending`); write the name once if not `named`
  and the trimmed name is non-empty (`failed: 'name'`). After: session changed →
  `{ ...r, stale: true }`; a made space is put in `groups` at once (if not
  already listed); label only when `named && name`; `busy: false`; `error:
  r.error?.message || null`; cache. Never toasts.
- Every async path captures `gen` and drops results after a reset.

### 2.24 Other small stores

- **Toasts**: ids increase from 1 per process; a toast with a falsy `ttl`
  stays until dismissed. `dismissible: false` draws no close button. A timed
  toast with an action lives at least `ACTION_TTL` (8000 ms); a held toast
  (focus or the pointer inside) does not time out and runs on with what it
  had left when let go (§1.17).
- **Celebration**: see §1.17. A `celebrate` during a hold replaces any earlier
  deferred payload (only the last one is shown on release). `celebrate`
  returns its id; `retractCelebration(id)` drops one not yet said, or marks
  `retracted` so the toast already up comes down.
- **Sync**: `waited` turns true only after `WAIT_MS` (3000 ms) of unbroken
  busy (`pending > 0 || syncing`) and false the moment it is not busy.
- **Notifications**: `markAllRead` with an item whose date doesn't parse makes
  `Math.max` NaN and stores `'NaN'` (read back as 0). Port faithfully or skip
  unparsable items (document the choice).
- **Compose registry**: queue capped at 5, oldest dropped; drained in order on
  registration; a registered handler receives payloads synchronously.

### 2.25 Faithful-port quirks (keep, but know they are there)

1. `MAX_OCCURRENCE_ENTRIES = 128` matches the lexicon (`to.atpota.tracker.checkin`
   `entries` has `maxLength: 128`; `answered`/`skipped` are 64), but the drain's
   merge (`utils/checkinFlowMerge.js`, `MAX_LIST = 64`, whose comment wrongly
   says the lexicon caps each list at 64) caps ALL three lists at 64. So when an
   occurrence put finds a PDS copy to merge with, an `entries` list longer than
   64 is silently cut to its first 64 in the written record (and then shown,
   via `occurrenceFlushed`). With no PDS copy (first write) all 128 are written.
2. `restoreEntry` sorts by `createdAt || rkey`, not `byEntryTime`.
3. `addTimeEntry` does not recompute `timerConflicts`.
4. `editDay`, `clearDay`, every rkey-addressed edit/delete (including the game
   round edits, `endGameSession`, `setGameResult`, `setGameOpponent`),
   `restoreEntry`, `setEntryVisibility`, `addMilestone`, `addLinkedMilestone`,
   `relinkMilestone`, `removeMilestone`, `renameMilestone` and the moves do NOT
   refuse an archived tracker (only new datapoints, `startGameSession`,
   `logGameSession` and `toggleMilestone` do).
5. `logNumber`/`editDay` read guardrail/scale/visibility from the passed
   tracker object, `stepCounter`'s write reads visibility from the current one.
6. `saveShareConfig`'s comment says it seeds the first-run flag; it doesn't.
7. `joinChallengeByClone` gives a template-less list challenge
   `inputMethod: 'value'`.
8. `refreshSpaces` returns `undefined` when reset mid-listing.
9. `updateWidget` returns `null` on refusal and `undefined` otherwise.
10. `toggleArchive` reads `archivedAt` from the passed object.
11. `applyEngagementToAll` returns the number of trackers in the set, including
    those already at that mode.
12. `addListEntry`/`addRow` with a past `date` still stamp `createdAt = now`.
13. `stopClock` returns `null` (resolved) when nothing runs; `cancelClock` and
    `clearRunningTimer` with a device-local clock delete nothing on the PDS.
14. `stepCounter` does NOT run `checkGuardrail` (only `logNumber` and `editDay`
    do, despite guardrails.js saying every path is covered). Messages there:
    `` `Below the minimum of ${formatNum(fromStored(min, scale))}${unit ? ' ' + unit : ''}` ``
    and `` `Over the daily cap of ${formatNum(fromStored(max, scale))}${…}` ``.
15. `deleteTracker` leaves dashboard widgets, linked milestones, participations
    and past occurrences that name the tracker.
16. `toggleMilestone` with an id that matches no row still writes the project
    (unchanged milestones, fresh `updatedAt`) and fires haptic `'light'`;
    `relinkMilestone`, `removeMilestone` and `renameMilestone` with an unknown
    id likewise rewrite the record unchanged.
17. Optimistic entry deletes leave `entriesByTracker[uri] = []` rather than
    removing the key (§1.2); only a load, the overlay and `deleteTracker`
    remove keys.
18. Signed out, the mutations outside the 49 guarded ones refuse through
    their callees or their own early returns, and a few of them toast
    (§1.19: the check-in setup actions and the quick log say `NOT_LOADED.*`,
    `backfillWithFeedback` says it couldn't bring in past history);
    `declineReferral` sets `pendingReferrer: null` anyway. None is reachable
    from a public page.
19. A put in flight when its tracker is deleted, refused after, is not noted
    as refused, but the drop toast still counts it (an anonymous drop that no
    screen can claim).
20. `claimRefused` when the drop toast has already gone forgets every URI the
    toast counted, not only the claimed one (`_dropped` is reset whole).
21. A failed first load can leave the early-published preferences row in
    state (§2.5).
22. `editDay`'s `opts.note` and `editListEntry`'s `title` are read with
    `String(x).trim()`, so a `null` would be written as the text `null`;
    no JS caller hands either a `null` (a string, or the key left out).
    The Swift `String??` parameters read `.some(nil)`, which an ordinary
    `String?` that is nil becomes, as empty (clear), as every other text
    argument reads `String(x || '')`.

---

## 3. Swift mapping

### 3.1 File layout

TrackerKit (Linux-compilable: Foundation, FoundationNetworking, Observation;
no SwiftUI/UIKit/HealthKit/CryptoKit/Network):

```
ios/Packages/TrackerKit/Sources/TrackerKit/Store/
  Core/
    StoreTypes.swift              LoadStatus, SingletonSlice, ListSlice, RunningClock, SessionConflict,
                                  PendingReferrer, ToastKind, HapticKind, result structs, RecordPatch/PatchValue
    StoreEnvironment.swift        StoreClock, IDSource, ConnectivityProvider, StoreServices (protocols), StoreFiles
    StoreCollections.swift        LIST_SLICE / SINGLETON_SLICE / SUBSTRATE_OF maps, constants (§1.1)
  Outbox/
    OutboxOp.swift                OutboxOp (+ key(did:collection:rkey:space:))
    Outbox.swift                  @MainActor in-memory queue over OutboxLog
    OutboxLog.swift               append-only JSONL file + replay + compaction
  Persistence/
    StoreSnapshot.swift           Codable mirror of persist()'s JSON
    SnapshotCache.swift           per-DID snapshot file, debounced writes, flushNow()
    KeyValueStore.swift           protocol + UserDefaultsKeyValueStore + MemoryKeyValueStore
  Pure/                           (no store state; unit-test these first)
    LeakRule.swift                namesSpace, canReference, spaceOf, inferSpace (the words: LeakRefusal, StoreTypes.swift)
    LoadJournal.swift             writeClock/journal/activeLoads + localWrites(for:queued:)
    LocalOverlay.swift            overlayLocalWrites(...)
    ClockResolution.swift         resolveClock(...) as a pure function of its inputs
    Retryable.swift               retryable(_ error:, online:)
    MilestoneOps.swift            stripLinkedDone, keepReachableLinks, move/moveTo/reorder (pure)
    CheckinSetupNormalize.swift   clampText, jsTrim use, cleanPauses, endPausesAt, normalizeSchedule,
                                  normalizeCheckin, cleanCheckinTrackers, namesSpaceTracker, newCheckinId, reorderBy
    GameScoring.swift             scoringScale, normalizeRound, withGameTotal, resultMode, stampResult, withRounds
    SpaceMerge.swift              mergeSpaceData core (pure over inputs + fail-streak struct)
    AutoEntryDiff.swift           the puts/deletes diff of syncConnectedTracker (pure; 00 C-9, also Health's)
  TrackerStore.swift              the @Observable class: state, init, reset, set/persist helpers
  TrackerStore+Lifecycle.swift    initialize(...), reset(...), resync, refresh, foregroundResync, connectivityChanged
  TrackerStore+Load.swift         load(), settleClock, commitClockAt, spaces observer
  TrackerStore+Drain.swift        flush(), scheduleFlush, drain, enqueue*, bumpPending, sayDropped,
                                  the refused bookkeeping + wasRefused/claimRefused (§1.18)
  TrackerStore+Connections.swift  syncConnectedTracker, backfill*, preview/fetch passthroughs, connect/disconnect
  TrackerStore+AutoShare.swift    logShareContent, autoShare decision + post, milestone share, share settings
  TrackerStore+Number.swift       logNumber, applyPreset, clearDay, editDay, tapToggle, untapToggle, stepCounter
  TrackerStore+Time.swift         add/edit/deleteTimeEntry, clock actions, resolveTimerConflict
  TrackerStore+List.swift         list entries
  TrackerStore+Dataset.swift      rows
  TrackerStore+Game.swift         game sessions
  TrackerStore+Entries.swift      restoreEntry, setEntryVisibility
  TrackerStore+Projects.swift     milestone actions, projectMilestoneStatus, projectPercent
  TrackerStore+Trackers.swift     create/copy/update/delete, goal, archive, visibility, prompt, engagement
  TrackerStore+Folders.swift
  TrackerStore+Challenges.swift
  TrackerStore+Social.swift       comments, follows, likes, blocks, default engagement/visibility/streak
  TrackerStore+Dashboards.swift
  TrackerStore+Singletons.swift   confirmSingleton, singletonReady, savePreferences, quick log
  TrackerStore+Checkins.swift     setup actions
  TrackerStore+Occurrences.swift  occurrence actions + drain merge hooks
  TrackerStore+Identity.swift     profile, progress, referral, onboarding (complete + seed)
  TrackerStore+Selectors.swift    every selector in §1.16
  SyncStatus.swift                syncStore
  SpaceStore.swift                spaceStore
  CheckinDeviceStore.swift        checkinDevice
  ShareLedger.swift               shareStore
  ToastCenter.swift               toastStore
  CelebrationCenter.swift         celebrationStore
  NotificationStore.swift         notificationStore
  OnboardingState.swift           onboardingStore
  ComposeRequests.swift           uiStore
```

App target (Apple-only):

```
ios/Tracker/App/StoreBootstrap.swift      builds the stores, wires connectivity, scenePhase, compose handler, haptics
ios/Tracker/App/Router.swift              router.js replacement (@Observable NavigationPath owner)
ios/Tracker/Platform/NetworkMonitor.swift NWPathMonitor → store.connectivityChanged(online:)
ios/Tracker/Platform/Haptics.swift        UIImpactFeedbackGenerator; gated on preferences.haptics and Reduce Motion
ios/Tracker/Platform/ReminderCenter.swift UNUserNotificationCenter; CheckinDeviceStore's "forget account" hook
```

### 3.2 Core value types

The store's records must round-trip unknown fields (newer clients' keys, kept by
every merge-write and by `normalizeCheckin`/`normalizeSchedule`) and must
distinguish "remove key" from JSON null. So the store holds record values as a
JSON object, and typed lexicon models (Model/, other spec) are views over it.

```swift
// Model/JSONValue.swift (shared; owned by the models spec, requirements here)
public enum JSONValue: Sendable, Hashable, Codable {
  case null, bool(Bool), int(Int64), double(Double), string(String), array([JSONValue]), object(JSONObject)
}
public typealias JSONObject = [String: JSONValue]   // key order is irrelevant (PDS canonicalises)
// Must encode .int as an integer literal, decode integral numbers as .int.

// Model/RepoRecord.swift
public struct RepoRecord: Sendable, Hashable, Codable, Identifiable {
  public var uri: String?        // nil only for optimistic entries ({ rkey, value } in JS)
  public var cid: String?
  public var rkey: String
  public var substrate: Substrate?   // trackers only (JSON key "substrate")
  public var space: String?          // records created in a space (JSON key "space")
  public var value: JSONObject
  public var id: String { uri ?? rkey }
}
public enum Substrate: String, Codable, Sendable, CaseIterable { case number, time, list, dataset, game, project }

// Store/Core/StoreTypes.swift
public enum LoadStatus: String, Codable, Sendable { case idle, loading, ready, error }
public enum SingletonSlice: String, Codable, Sendable, CaseIterable { case preferences, progress, referral, profile, checkins }
public struct RunningClock: Codable, Sendable, Hashable {     // keys: trackerUri, startedAt, category, note; all four are written, a nil as null; `json: JSONObject` is the same object
  public var trackerUri: String; public var startedAt: String; public var category: String?; public var note: String?
}
public struct SessionConflict: Codable, Sendable, Hashable {
  public struct Session: Codable, Sendable, Hashable { public var rkey: String; public var endedAt: String; public var seconds: Double }
  public var trackerUri: String; public var startedAt: String; public var sessions: [Session]
}
public struct PendingReferrer: Codable, Sendable, Hashable { public var did: String; public var ref: String }
public enum PatchValue: Sendable { case set(JSONValue), remove }       // .remove == JS `undefined`
public typealias RecordPatch = [String: PatchValue]
public enum ToastKind: String, Sendable { case info, success, error }
public enum HapticKind: String, Sendable { case light, medium }
public struct OkResult: Sendable, Hashable { public var ok: Bool; public var rkey: String? = nil; public var refusal: StoreRefusal? = nil }
public struct CounterResult: Sendable, Hashable { public var ok: Bool; public var value: Int? }
public struct ConnectionSyncResult: Sendable, Equatable { public var ok: Bool; public var capped: Bool? = nil; public var changed: Int? = nil }
// `none` is NOT a case name: inside `ReferralReason?` the expression `.none` means nil
// (swiftc only warns), so `res.reason == .none` would silently test for "no reason".
public enum ReferralReason: String, Sendable { case attributed, `self`, unconfirmed, signedOut, noPending = "none" }
public struct ReferralResult: Sendable, Equatable { public var ok: Bool; public var reason: ReferralReason? }
public struct ProfileImportResult: Sendable, Equatable { public var ok: Bool; public var empty: Bool = false; public var refused: Bool = false }
public struct LikeResult: Sendable, Equatable { public var ok: Bool; public var reason: String? }   // "space"
public enum CounterOp: String, Sendable { case set, add }
public struct MilestoneStatus: Sendable { public var milestone: JSONObject; public var done: Bool; public var linked: Bool
  public var goalStatus: GoalStatus?; public var broken: Bool; public var indeterminate: Bool }
public struct ProjectPercent: Sendable, Equatable { public var percent: Double; public var indeterminate: Bool; public var done: Double; public var total: Double }
```

Patches from the UI: every JS `fields` object becomes a `RecordPatch`
(`["goal": .remove]`, `["name": .set(.string("Run"))]`). Typed convenience
overloads (`updateTracker(_:mutate:)` taking `(inout TrackerDraft) -> Void`) are
fine as long as they reduce to the same patch, and the `'prompt' in fields` /
`'milestones' in fields` / `'members' in fields` checks look at the patch keys.

### 3.3 Dependencies the store needs (protocols)

```swift
public protocol StoreClock: Sendable {
  func now() -> Date
  var cal: JSCalendar { get }               // the device zone at the time of the call; local days and dateDaysAgo (00 §3.8)
  var locale: Locale { get }                // formatting only (00 §3.8)
}
public protocol IDSource: Sendable {
  func tid() -> String                      // utils/tid.js#generateTid (monotonic)
  func opId() -> String                     // newOpId shape (§1.3); only uniqueness matters
}
@MainActor public protocol ConnectivityProvider: AnyObject { var isOnline: Bool { get } }   // true until known otherwise

// As built: 00 §3.7's StoreServices (C-6), which replaces this first draft.
/// Everything the store calls on the network. Implemented in Services/ over Net/ (BFF XRPC).
/// Errors: XRPCError { status: Int?, code: String?, message: String } — status nil for transport failures.
public protocol StoreServices: Sendable {
  // services/trackerService.js
  func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord]        // paged listRecords, substrate stamped
  func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]]           // grouped by value.tracker, byEntryTime
  func loadOwnCollection(did: String, collection: String) async throws -> [RepoRecord]    // paged list, sorted like the JS loader (byNewest; checkin occurrences byOccurrence)
  func loadSingleton(did: String, collection: String) async throws -> RepoRecord?         // nil = absent (RecordNotFound/404/"could not locate record")
  func loadBskyProfileRecord(did: String) async -> JSONObject?
  // raw repo writes/reads (oauth-client-backend.js → /oauth/proxy)
  func getRecord(did: String, collection: String, rkey: String) async throws -> JSONObject?
  func putRecord(did: String, collection: String, rkey: String, record: JSONObject) async throws
  func deleteRecord(did: String, collection: String, rkey: String) async throws
  func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws
  func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws
  // services/connectionService.js
  func listForeignRecords(did: String, collection: String) async throws -> (records: [JSONObject], capped: Bool)
  func previewConnection(did: String, connection: JSONObject, scale: Int) async throws -> ConnectionPreview
  func listRepoCollections(did: String) async -> [String]?
  func fetchSampleFields(did: String, collection: String) async -> (sample: JSONObject?, fields: [String])
  // services/spaceService.js
  func loadSpaceBundle(did: String, space: String) async throws -> SpaceBundle   // { space, trackers, entriesByTracker, folders, challenges, participations, failed: Set<String> }
  // services/postService.js
  func sendComposedPost(did: String, post: ComposedPost) async throws
  // utils/didResolver.js
  func resolveHandleToDid(_ handle: String) async throws -> String?
}
```

Pure utilities from other specs that the store calls (Swift names to be
matched to those specs): `todayLocalDate`, `localDateOf`, `deterministicEntryRkey`
(SHA-256 in pure Swift, synchronous), `deterministicRkey`, `buildAtUri`,
`buildSpaceRecordUri`, `spaceOfUri`, `parseSpaceUri`, `isSpaceUri`,
`spaceAcceptsCollection`, `substrateOf`, `usesDayRkey`, `usesTidRkey`,
`isConnectable`, `hasConnection`, `deriveEntries`, `checkGuardrail`,
`todayValueScaled`, `habitStreak`, `habitPeriod`, `habitTarget`, `goalReached`,
`allTimeMaxScaled`, `streakMilestone`, `deriveGoalStatus`, `stepsInOrder`,
`dailyItemCounts`, `findSessionConflicts`, `gameSessionTotal`,
`deriveGameResult`, `cricketState`, `deriveCricketResult`, `toStored`,
`normalizeQuickLog`, `quickLogApplyMode`, `quickLogModeFor`,
`withoutDeviceFields`, `mergeOccurrenceValues`, `sameOccurrence`,
`logShareFigure`, `accountabilityPost`, `challengeProgressFor`,
`byEntryTime`, `byOccurrence`, `byNewest`. Since `deterministicEntryRkey` is
synchronous in Swift, the JS `await` before many optimistic `set()` calls
disappears; that only removes interleaving points.

### 3.4 `TrackerStore` API

```swift
@MainActor @Observable
public final class TrackerStore {
  // ---- observed state (§1.2); as built each is `public internal(set)`: the action files are extensions in other files ----
  public private(set) var status: LoadStatus = .idle
  public private(set) var trackers: [RepoRecord] = []
  public private(set) var entriesByTracker: [String: [RepoRecord]] = [:]
  public private(set) var folders: [RepoRecord] = []
  public private(set) var challenges: [RepoRecord] = []
  public private(set) var participations: [RepoRecord] = []
  public private(set) var follows: [RepoRecord] = []
  public private(set) var likes: [RepoRecord] = []
  public private(set) var blocks: [RepoRecord] = []
  public private(set) var dashboards: [RepoRecord] = []
  public private(set) var widgets: [RepoRecord] = []
  public private(set) var preferences: RepoRecord?
  public private(set) var progress: RepoRecord?
  public private(set) var referral: RepoRecord?
  public private(set) var profile: RepoRecord?
  public private(set) var runningTimer: RunningClock?
  public private(set) var timerConflicts: [SessionConflict] = []
  public private(set) var pendingReferrer: PendingReferrer?
  public private(set) var checkins: RepoRecord?
  public private(set) var checkinRecords: [RepoRecord] = []
  public private(set) var loadedAt: Date?
  public private(set) var settledAt: Date?
  public private(set) var error: String?
  public private(set) var retrying = false                      // a load from .error is running (§2.5); never stored
  public private(set) var refused: [String] = []                // tracker at:// URIs refused for good (§1.18); never stored
  public private(set) var known: Set<SingletonSlice> = []      // observed: checkinsKnown depends on it

  // ---- dependencies (ObservationIgnored) ----
  public init(services: any StoreServices, outbox: Outbox, snapshots: SnapshotCache, kv: any KeyValueStore,
              sync: SyncStatus, toasts: ToastCenter, spaces: SpaceStore, device: CheckinDeviceStore,
              shares: ShareLedger, compose: ComposeRequests, clock: any StoreClock, ids: any IDSource,
              connectivity: any ConnectivityProvider, log: LogSink = .silent, haptic: @escaping @MainActor (HapticIntent) -> Void)

  // ---- lifecycle ----
  public func initialize(did: String, handle: String?)            // initTrackers (the agent lives in `services`)
  public func reset(forgetSnapshot: Bool = false)                  // resetTrackers
  public func refresh() async                                       // resync (pull to refresh)
  public func load() async
  public func flush() async
  public func connectivityChanged(online: Bool)                     // the tracker store's `online` listener (§3.9)

  // ---- refused writes (§1.18) ----
  public func wasRefused(_ uri: String?) -> Bool
  @discardableResult public func claimRefused(_ uri: String?) -> Bool
  // useClaimRefused(uri, active) has no store counterpart: the view that says "This tracker
  // wasn’t saved" calls claimRefused(uri) from .onChange(of: store.refused, initial: true)

  // ---- own records (hooks/useOwnRecords.js; added by 00 C-99, 2026-11-22) ----
  public var loadFacts: LoadFacts { get }        // LoadFacts(status:, loadedAt:, settledAt:) (05 §2.5.8)
  public var ownRecords: OwnRecordsState { get } // OwnRecords.ownRecordsState(loadFacts, online: sync.online)
                                                 //   (ownRecordsNow / useOwnRecords: observed through status,
                                                 //   loadedAt, settledAt and SyncStatus.online)
  public func ownBlockRead() -> (blockedDids: [String], localOutgoing: Bool)
      // ownBlockRead(): blockedDids() from the store, and localOutgoing only while ownRecords == .known,
      // so until a load came back whole the AppView's rows of who you blocked count too (03 §2.8.7)
  // while it says so (12's MissingRecord/LoadNotice port).
  public func foregroundResync(minInterval: TimeInterval = 30)     // scenePhase .active
  public func persistNow()                                          // scenePhase .background: write the snapshot synchronously

  // ---- connections ----
  @discardableResult public func syncConnectedTracker(_ t: RepoRecord, history: Bool = false) async -> ConnectionSyncResult
  @discardableResult public func refreshConnection(_ t: RepoRecord) async -> ConnectionSyncResult
  @discardableResult public func backfillConnectedTracker(_ t: RepoRecord) async -> ConnectionSyncResult
  @discardableResult public func backfillWithFeedback(_ t: RepoRecord) async -> ConnectionSyncResult
  public func previewConnection(_ connection: JSONObject, scale: Int = 0) async -> ConnectionPreview?
  public func fetchRepoCollections() async -> [String]?
  public func fetchSampleFields(_ collection: String) async -> (sample: JSONObject?, fields: [String])
  public func connectTracker(_ t: RepoRecord, connection: JSONObject) async
  public func disconnectTracker(_ t: RepoRecord)

  // ---- auto-share ----
  public func saveShareConfig(_ t: RepoRecord, _ cfg: JSONObject?)
  public func markTrackerShared(_ trackerUri: String)
  public func setAutoShareEnabled(_ on: Bool) async
  public var isAutoShareEnabled: Bool { get }
  public func setHaptics(_ on: Bool) async
  public func previewTrackerShare(_ t: RepoRecord, share: JSONObject? = nil, visibility: String? = nil)

  // ---- number ----
  @discardableResult public func logNumber(_ t: RepoRecord, value: Int64, op: CounterOp = .set, date: String? = nil, note: String? = nil) -> OkResult
  @discardableResult public func applyPreset(_ t: RepoRecord, preset: Preset?, note: String? = nil) -> OkResult?
  public func clearDay(_ t: RepoRecord, date: String? = nil)
  @discardableResult public func editDay(_ t: RepoRecord, date: String, value: Int64, note: String?? = .none) -> OkResult   // .none = leave, .some(nil) or .some("") = clear (§2.25 #22)
  @discardableResult public func tapToggle(_ t: RepoRecord, entries: [RepoRecord], note: String? = nil, date: String? = nil, at: Date? = nil) -> OkResult?   // date, at: 00 §3.17
  public func untapToggle(_ t: RepoRecord, entries: [RepoRecord], date: String? = nil)
  @discardableResult public func stepCounter(_ t: RepoRecord, delta: Int64 = 1, date: String? = nil, note: String? = nil) -> CounterResult

  // ---- time + clock ----
  @discardableResult public func addTimeEntry(_ t: RepoRecord, startedAt: String, endedAt: String, category: String? = nil, note: String? = nil, durationSeconds: Double? = nil) -> OkResult
  @discardableResult public func editTimeEntry(_ t: RepoRecord, entry: RepoRecord, startedAt: String? = nil, endedAt: String? = nil, category: String?? = .none, note: String?? = .none) -> OkResult
  public func deleteTimeEntry(_ t: RepoRecord, entry: RepoRecord)
  public func isLocalClock(_ running: RunningClock?) -> Bool          // isSpaceUri(running?.trackerUri)
  public func isLocalClock() -> Bool                                  // = isLocalClock(runningTimer); a default argument cannot read self
  public func settleLocalClock() -> Bool
  @discardableResult public func startClock(_ t: RepoRecord, category: String? = nil, note: String? = nil, at: Date? = nil) -> OkResult?   // returns the prior stop result; at (00 §3.17): nil = clock.now()
  @discardableResult public func stopClock(at: Date? = nil) -> OkResult?   // an `at` before the running clock's start keeps it (§2.8)
  public func cancelClock()
  @discardableResult public func restoreClock(_ running: RunningClock) -> OkResult
  public func setClockCategory(_ category: String?)
  public func setClockNote(_ note: String?)
  @discardableResult public func resolveTimerConflict(trackerUri: String, drop rkeys: [String], keep: String? = nil) -> OkResult

  // ---- list / dataset / game / entries ----
  @discardableResult public func addListEntry(_ t: RepoRecord, text: String? = nil, title: String? = nil, choice: String? = nil, date: String? = nil, images: [EntryImage]? = nil, at: Date? = nil) -> OkResult
  @discardableResult public func editListEntry(_ t: RepoRecord, entry: RepoRecord, text: String?? = .none, title: String?? = .none, choice: String?? = .none, images: [EntryImage]? = nil) -> OkResult
  public func deleteListEntry(_ t: RepoRecord, entry: RepoRecord)
  @discardableResult public func addRow(_ t: RepoRecord, fields: [FieldValue], date: String? = nil, note: String? = nil, images: [EntryImage]? = nil) -> OkResult
  @discardableResult public func editRow(_ t: RepoRecord, entry: RepoRecord, fields: [FieldValue]? = nil, note: String?? = .none) -> OkResult
  public func deleteRow(_ t: RepoRecord, entry: RepoRecord)
  @discardableResult public func startGameSession(_ t: RepoRecord, opponent: String? = nil, date: String? = nil) -> OkResult
  @discardableResult public func addGameRound(_ t: RepoRecord, session: RepoRecord, round: GameRound) -> OkResult
  @discardableResult public func editGameRound(_ t: RepoRecord, session: RepoRecord, index: Int, round: GameRound) -> OkResult
  @discardableResult public func deleteGameRound(_ t: RepoRecord, session: RepoRecord, index: Int) -> OkResult
  @discardableResult public func endGameSession(_ t: RepoRecord, session: RepoRecord, result: GameResult? = nil) -> OkResult
  @discardableResult public func setGameResult(_ t: RepoRecord, session: RepoRecord, result: GameResult?) -> OkResult
  @discardableResult public func setGameOpponent(_ t: RepoRecord, session: RepoRecord, opponent: String?) -> OkResult
  public func deleteGameSession(_ t: RepoRecord, session: RepoRecord)
  public func cancelGameSession(_ t: RepoRecord, session: RepoRecord)       // = deleteGameSession
  @discardableResult public func logGameSession(_ t: RepoRecord, rounds: [GameRound], opponent: String? = nil, result: GameResult? = nil, date: String? = nil) -> OkResult
  public func restoreEntry(_ t: RepoRecord, entry: RepoRecord)
  @discardableResult public func setEntryVisibility(_ t: RepoRecord, entry: RepoRecord, visibility: TrackerVisibility) -> OkResult

  // ---- projects ----
  @discardableResult public func toggleMilestone(_ t: RepoRecord, id: String) -> OkResult
  public func addMilestone(_ t: RepoRecord, title: String)
  @discardableResult public func addLinkedMilestone(_ t: RepoRecord, trackerUri: String, title: String) -> OkResult
  @discardableResult public func relinkMilestone(_ t: RepoRecord, id: String, trackerUri: String?) -> OkResult
  public func removeMilestone(_ t: RepoRecord, id: String)
  public func renameMilestone(_ t: RepoRecord, id: String, title: String)
  public func moveMilestone(_ t: RepoRecord, id: String, by dir: Int)
  public func moveMilestone(_ t: RepoRecord, id: String, to index: Int)
  public func reorderMilestones(_ t: RepoRecord, orderedIds: [String])
  public func projectMilestoneStatus(_ project: RepoRecord) -> [MilestoneStatus]
  public func projectPercent(_ project: RepoRecord) -> ProjectPercent

  // ---- trackers ----
  @discardableResult public func createTracker(_ substrate: Substrate, fields: JSONObject, space: String? = nil) -> RepoRecord?   // nil: no account (§1.19)
  @discardableResult public func copyTracker(_ substrate: Substrate, record: JSONObject, source: TrackerSource?, visibility: String? = nil, space: String? = nil) -> RepoRecord?   // nil: no account
  public func updateTracker(_ t: RepoRecord, _ patch: RecordPatch)
  public func setGoal(_ t: RepoRecord, _ goal: JSONObject)
  public func clearGoal(_ t: RepoRecord)
  public func toggleArchive(_ t: RepoRecord)
  public func setVisibility(_ t: RepoRecord, _ visibility: String)
  public func deleteTracker(_ t: RepoRecord) async               // async: confirmSingleton(.checkins)
  public func setTrackerPrompt(_ t: RepoRecord, _ prompt: String)
  public func setTrackerEngagement(_ t: RepoRecord, _ mode: String?)
  @discardableResult public func applyEngagementToAll(_ mode: String?, include: ((RepoRecord) -> Bool)? = nil) -> Int

  // ---- folders / challenges / social / dashboards ----
  @discardableResult public func createFolder(_ fields: JSONObject = [:]) -> RepoRecord?          // nil: no account
  public func updateFolder(_ f: RepoRecord, _ patch: RecordPatch)
  public func toggleFolderMember(_ f: RepoRecord, memberUri: String)
  public func deleteFolder(_ f: RepoRecord)
  @discardableResult public func createChallenge(_ fields: JSONObject = [:], space: String? = nil) -> RepoRecord?   // nil: no account
  public func updateChallenge(_ c: RepoRecord, _ patch: RecordPatch)
  public func deleteChallenge(_ c: RepoRecord)
  @discardableResult public func joinChallenge(challengeUri: String, trackerUri: String, substrate: String, joinedVia: String? = nil, displayName: String? = nil) -> RepoRecord?
  @discardableResult public func joinChallengeByClone(_ c: RepoRecord, displayName: String? = nil) -> RepoRecord?
  public func leaveChallenge(_ challengeUri: String)
  @discardableResult public func postComment(subjectUri: String, subjectDid: String?, subjectCollection: String?, text: String, visibility: String = "public") -> RepoRecord?
  public func followUser(_ did: String)
  public func unfollowUser(_ did: String)
  @discardableResult public func likeSubject(subjectUri: String, subjectDid: String? = nil, subjectCollection: String? = nil) -> LikeResult
  public func unlikeSubject(_ subjectUri: String)
  public func blockUser(_ did: String)
  public func unblockUser(_ did: String)
  public func setDefaultEngagement(_ mode: String?) async
  public func setDefaultVisibility(_ visibility: String) async
  public func setShowStreak(_ on: Bool) async
  @discardableResult public func createDashboard(_ fields: JSONObject = [:]) -> RepoRecord?       // nil: no account
  public func updateDashboard(_ d: RepoRecord, _ patch: RecordPatch)
  public func deleteDashboard(_ d: RepoRecord)
  @discardableResult public func createWidget(dashboardUri: String, fields: JSONObject = [:]) -> RepoRecord?
  public func updateWidget(_ w: RepoRecord, _ patch: RecordPatch)
  public func deleteWidget(_ w: RepoRecord)
  public func reorderWidgets(_ d: RepoRecord, orderedUris: [String])
  public func widgetsForDashboard(_ uri: String) -> [RepoRecord]
  public func dashboardByUri(_ uri: String) -> RepoRecord?

  // ---- singletons ----
  public func savePreferences(_ patch: RecordPatch) async
  @discardableResult public func saveProfile(_ patch: RecordPatch) async -> OkResult      // .remove (or .set(.null)) deletes the key
  public func getBskyProfileRecord() async -> JSONObject?
  @discardableResult public func importBskyProfile() async -> ProfileImportResult
  public func saveProgress(_ patch: RecordPatch) async
  public func equipBadge(_ id: String?) async
  public func markLevelClaimed(_ level: Double) async
  @discardableResult public func recordReferral(_ referrerDid: String, via: String = "link") async -> ReferralResult
  @discardableResult public func acceptReferral() async -> ReferralResult
  public func declineReferral()
  public func completeOnboarding() async
  @discardableResult public func seedOnboarding(items: [SeedItem], groups: [SeedGroup]) -> [RepoRecord]
  public func quickLog() -> QuickLogLayout
  public func saveQuickLog(_ next: QuickLogLayout) async
  public func quickLogMode(_ uri: String) -> QuickLogMode
  public func setQuickLogMode(_ uri: String, _ mode: QuickLogMode) async

  // ---- check-ins ----
  public func saveCheckins(_ patch: RecordPatch) async
  @discardableResult public func createCheckin(id: String? = nil, name: String, trackers: [String] = [], schedule: JSONObject? = nil, paused: Bool = false) async -> JSONObject?
  @discardableResult public func updateCheckin(_ id: String, _ patch: RecordPatch) async -> JSONObject?
  public func deleteCheckin(_ id: String) async
  public func reorderCheckins(_ orderedIds: [String]) async
  @discardableResult public func reorderCheckinTrackers(_ id: String, orderedUris: [String]) async -> JSONObject?
  @discardableResult public func moveCheckinTracker(_ id: String, trackerUri: String, to index: Int) async -> JSONObject?
  @discardableResult public func toggleCheckinTracker(_ id: String, trackerUri: String) async -> JSONObject?
  @discardableResult public func setCheckinPaused(_ id: String, _ paused: Bool) async -> JSONObject?
  @discardableResult public func pauseCheckins(until: Date) async -> OkResult
  public func resumeCheckins() async
  @discardableResult public func startOccurrence(_ checkinId: String, date: String? = nil, n: Int = 1) -> RepoRecord?
  @discardableResult public func answerOccurrence(_ rkey: String, trackerUri: String, entryRkey: String? = nil, entryUri: String? = nil) -> OkResult
  @discardableResult public func skipOccurrence(_ rkey: String, trackerUri: String, entryRkey: String? = nil, entryUri: String? = nil) -> OkResult
  @discardableResult public func unanswerOccurrence(_ rkey: String, trackerUri: String, entryRkey: String? = nil, entryUri: String? = nil, reopen: Bool = false) -> OkResult
  @discardableResult public func finishOccurrence(_ rkey: String) -> OkResult

  // ---- selectors ----
  public func isFollowing(_ did: String) -> Bool
  public func isLiked(_ uri: String) -> Bool
  public func isBlocked(_ did: String) -> Bool
  public var blockedDids: [String] { get }                        // string subjects only (no DID equals another value)
  public var defaultEngagement: String { get }
  public var defaultVisibility: String { get }
  public var showStreak: Bool { get }
  public var checkinList: [CheckinDef] { get }                     // getCheckins (00 §5: the lens)
  public func checkin(byId id: String) -> CheckinDef?
  public func checkinsPaused(now: Date) -> Bool
  public func checkinsPaused() -> Bool                             // now = clock.now()
  public func occurrence(byRkey rkey: String) -> RepoRecord?
  public func occurrences(for checkinId: String, date: String? = nil) -> [RepoRecord]
  public var checkinsKnown: Bool { get }                           // useCheckinsKnown
  public func foldersContaining(_ uri: String) -> [RepoRecord]
  public func participation(forChallenge uri: String) -> RepoRecord?
  public func challengeSelfProgress(_ c: RepoRecord) -> GoalStatus?   // 06's Challenge.progress at clock.now()
  public func entries(for uri: String) -> [RepoRecord]
  public func tracker(byUri uri: String) -> RepoRecord?
  public var trackersReady: Bool { get }
  public func canReference(dest: String?, uri: String) -> Bool     // static in LeakRule too
  public func spaceOf(_ r: RepoRecord?) -> String?
}
```

Sync vs async: everything whose JS awaits only local work (the IndexedDB write)
is synchronous in Swift, because the Swift outbox add is synchronous (§3.5).
That keeps taps instant and makes App Intents simple. Actions that may wait on
the network are `async`: `load`, `flush`, `refresh`, connection sync/backfill,
everything gated by `confirmSingleton`/`singletonReady` (preferences, profile,
progress, referral, check-in setup, `deleteTracker`), profile import. The
async ones still do their state + outbox work atomically after their last
suspension point, as the JS does.

The stop single-flight (`stopping`) becomes unnecessary when `stopClock` is
synchronous; keep a re-entrancy flag anyway because `addTimeEntry` triggers a
fire-and-forget share `Task`.

`stepCounter` in Swift can apply each tap synchronously against current state
(the accumulator exists only because the JS write path awaits); the observable
contract is identical: N rapid taps → value `max(0, base + Σdelta)` clamped per
step, one coalesced op. Keep `clearDay`'s accumulator reset semantics if an
accumulator is kept.

Refusal reasons: many JS refusals only toast. For Siri/App Intents, return the
reason as data too (`OkResult` gains `refusal: StoreRefusal?`, an enum whose
raw value is the toast text), so an intent can speak the same words.

The no-account guard: `var noAccount: Bool { did == nil }` (internal: the action files are other files). Each
mutation of §1.19's table opens with it and returns its failure value before
anything else: `OkResult(ok: false)` (refusal `nil`: the JS says nothing),
`nil`, `[]` for `seedOnboarding`, or a plain `return`. The async ones return
before their first `await`, so a signed-out call never suspends. The
unguarded rest keep their JS paths (§1.19), so their Swift ports need no
guard of their own.

`retrying`, `refused` and the refusal bookkeeping (`retries`; `_refused` as
an insertion-ordered list of `(key, uri)` pairs, because `refused` is built
from it in the JS `Map`'s order and a Swift `Dictionary` has none; a re-set
key keeps its place, as `Map.set` does; `_deletedTrackers`, `_claimed`;
`_dropped` as `(id: Int, count: Int, uris: [String])`) are instance state,
cleared by `reset`. `sayDropped` and `claimRefused` use `ToastCenter.push`,
`dismiss` and `isShowing` (§3.8).

### 3.5 The outbox in Swift

Why not a plain `actor Outbox`: the coalescing contract is "the op stored last
under a key is the newest edit". Calls into an actor from separate `Task`s are
not ordered, so two quick edits could be stored in the wrong order and the older
one would win durably. The JS gets ordering for free (single thread, IndexedDB
transactions queue in call order). The Swift design keeps the queue's truth on
the main actor, mutated synchronously, and persists durably before returning:

```swift
public struct OutboxOp: Codable, Sendable, Hashable {
  public enum Kind: String, Codable, Sendable { case put, delete }
  public var key: String
  public var id: String?             // nil: an op from before ids (deleteIf matches it on ts)
  public var did: String
  public var type: Kind
  public var collection: String
  public var rkey: String
  public var record: JSONObject?      // put only
  public var space: String?           // encoded as null when absent (JS writes null)
  public var ts: Int                  // ms since epoch
  public var base: JSONObject?        // occurrence puts only; absent ≠ present (encodeIfPresent)
  public static func key(did: String, collection: String, rkey: String, space: String? = nil) -> String {
    if let space, !space.isEmpty { return "\(did)::\(space)::\(collection)::\(rkey)" }   // JS `space ? … : …`
    return "\(did)::\(collection)::\(rkey)"
  }
}

@MainActor public final class Outbox {
  public init(log: OutboxLog) throws          // replays the log into `ops`
  private var ops: [String: OutboxOp]
  public func add(_ op: OutboxOp) throws       // log.write(.put(op)) first (fsync-free append; durable on return), then replace by key; a throw changes nothing
  public func add(_ ops: [OutboxOp]) throws    // one append, one line (`{"batch": [...]}` for two or more): whole or none, a relaunch included
  public func delete(key: String) throws
  public func deleteIf(key: String, matching op: OutboxOp) throws   // id rule, else ts (§2.3)
  public func ops(for did: String) -> [OutboxOp]    // filter did; stable sort ts asc, ties by key asc
  public func op(forKey key: String) -> OutboxOp?
  public func count(for did: String) -> Int
}

public protocol OutboxLogStorage: AnyObject { func read() throws -> Data?; func append(_ bytes: Data) throws; func replace(with bytes: Data) throws }
public final class OutboxLogFile: OutboxLogStorage, Sendable { public init(url: URL) }   // the file; tests: MemoryOutboxLog
public final class OutboxLog: @unchecked Sendable {   // only touched from the main actor
  public init(storage: any OutboxLogStorage); public convenience init(file url: URL)
  // File: <root>/outbox/outbox.jsonl. One JSON object per line, one line per write:
  //   {"put": <OutboxOp>}   |   {"del": "<key>"}   |   {"batch": [<put or del>, ...]}  (two or more, made in order)
  // Replay in order; an unparsable line (torn write) is ignored, a batch whole.
  // Compaction: when changes (a batch's each) > 2 * live + 64, write live ops to outbox.jsonl.tmp and rename over.
}
```

`FileHandle` append works on Linux Foundation. Each `add`/`deleteIf` is one
small append, cheap enough for the main thread; a 2000-entry tracker delete
cascade is one batch append. A test double (`MemoryOutboxLog`) backs unit tests.

The drain reads `outbox.ops(for: did)` once (the snapshot), awaits each network
write, then `deleteIf`. A newer op enqueued under the same key during the await
replaced the map entry, so `deleteIf` leaves it (different id): the exact JS
behaviour.

`journal` (§2.6) stores the same `OutboxOp` values; `localWrites(for:queued:)`
uses `op.ts` comparisons exactly as the JS.

### 3.6 Persistence

| JS storage | Swift | Key / path |
|---|---|---|
| `localStorage['tracker-cache-v2-<did>']` (whole-state snapshot) | `SnapshotCache` JSON file | `<root>/snapshots/<percent-encoded did>.json` (capitals escaped too; past 255 bytes `sha256=<hex>.json`: `StoreFiles.snapshot(did:)`) |
| IndexedDB `tracker-outbox-v2` | `OutboxLog` | `<root>/outbox/outbox.jsonl` |
| `tracker-spaces-<did>` | KV | same key |
| `tracker-checkin-device-<did>`, `tracker-checkin-later-<did>`, `tracker-home-letgo-<did>`, `tracker-keyboard-shortcuts` | KV | same keys (JSON strings) |
| `tracker-share-<did>` | KV | same key |
| `tracker-notif-seen-<did>` | KV | same key (stringified ms) |
| `tracker-pending-ref` (referralService) | KV | same key; filled from a universal link `?ref=` |

`<root>` = the App Group container (`group.<bundle id>`) so a widget can read the
snapshot read-only; only the app process writes (App Intents defined in the app
target run in the app's process). `KeyValueStore` = `UserDefaults(suiteName:)` on
Apple platforms (also available in swift-corelibs-foundation) or an in-memory
store for tests.

`StoreSnapshot` (Codable) uses EXACTLY the JS `persist()` keys, so the preview
fixture's snapshot (`scripts/preview/fixture.mjs#buildFixture().snapshot`)
decodes as a test resource:

```swift
struct StoreSnapshot: Codable {
  var trackers: [RepoRecord]?; var entriesByTracker: [String: [RepoRecord]]?
  var folders: [RepoRecord]?; var challenges: [RepoRecord]?; var participations: [RepoRecord]?
  var follows: [RepoRecord]?; var likes: [RepoRecord]?; var blocks: [RepoRecord]?
  var dashboards: [RepoRecord]?; var widgets: [RepoRecord]?
  var preferences: RepoRecord?; var progress: RepoRecord?; var referral: RepoRecord?; var profile: RepoRecord?
  var runningTimer: RunningClock?; var checkins: RepoRecord?; var checkinRecords: [RepoRecord]?
  var known: [String]?
}
```

Paint rule: `trackers != nil` (an empty array paints `ready`). `known` is
filtered to `SingletonSlice` raw values. `timerConflicts` is recomputed, never
stored; `status`, `loadedAt`, `settledAt`, `pendingReferrer`, `retrying` and
`refused` are never stored (a refusal is a fact of this session only).

Write policy: JS writes the snapshot synchronously after every mutation. Swift
hands the snapshot, a value, to `SnapshotCache.write(_:did:)`, which encodes and
writes it on a background `actor SnapshotWriter` with version stamps (an older
version never overwrites a newer file), debounced to at most one write per
250 ms, plus `persistNow()` (`write`, then `flushNow()`, synchronous) from
`scenePhase == .background`. The outbox, not the snapshot, is the durability
boundary; a lost snapshot write only costs a stale cold paint, which the next
load fixes. As built (00 C-43, open question 3): on `initialize`, the
queued outbox ops are laid over the painted snapshot with the same overlay function, so
an offline cold start can never show a pre-edit snapshot. The overlay leaves the
running clock out, as the load does; a queued `timer/self` op settles it as
`resolveClock` would with no read (`ClockResolution.resolve(current: painted,
read: .absent, local: the queued op, epochMoved: false).running`: a put is the
clock, a delete none, a clock kept on this device stands), with no handoff or
singleton delete.

`reset(forgetSnapshot: true)` deletes the DID's snapshot file
(`SnapshotCache.forget(did:)`) and calls
`CheckinDeviceStore.forgetAccount(did)`; the outbox file is kept.

### 3.7 Concurrency model

- `TrackerStore`, `Outbox`, `SyncStatus`, `ToastCenter`, `SpaceStore`,
  `CheckinDeviceStore`, `ShareLedger`, `CelebrationCenter`, `NotificationStore`,
  `OnboardingState`, `ComposeRequests` are all `@MainActor` (Observation for the
  observed ones).
- `StoreServices` is `Sendable`; its methods run off the main actor (URLSession)
  and return `Sendable` values (`RepoRecord`, `JSONObject`).
- JS fire-and-forget (`x().catch(() => {})`) → `Task { await x() }` with errors
  swallowed. JS `setTimeout(fn, ms)` → `Task { try? await Task.sleep(for:
  .milliseconds(ms)); fn() }` (keep the handle to cancel on reset). A timer
  whose time a person can see (a toast's life, the sync words' wait), and the
  flush's debounce, go through `StoreTimers` instead (`StoreEnvironment.swift`, Build
  corrections): a sleeping task is late by however long Swift's shared
  threads are busy.
- Re-entrant `flush()`: `private var drainTask: Task<Void, Never>?`; a caller
  awaits the existing task's value. Clear it in the task's own completion only
  if it is still the same task (compare an id).
- Every async path captures `sessionGen` (and `loadSeq`, `timerEpoch` where the
  JS does) before each `await` and re-checks after.
- Swift 6 strict concurrency: closures stored on the main actor are
  `@MainActor`; `StoreServices` closures `@Sendable`; no global mutable state
  (the JS module globals become instance properties).

### 3.8 The other stores in Swift

```swift
// @Observable rule: ONE stored property per `var` declaration. A multi-binding
// declaration (`var a = 1, b = 2`) does not compile under the Observation macro
// (swiftc 6.4: "declaration name '_b' is not covered by macro 'ObservationTracked'").
@MainActor @Observable public final class SyncStatus {
  public static let waitInterval: Duration = .milliseconds(3000)   // WAIT_MS
  public private(set) var online = true
  public private(set) var pending = 0
  public private(set) var syncing = false
  public private(set) var waited = false                           // busy for waitInterval without a break (§1.17)
  public func set(online: Bool? = nil, pending: Int? = nil, syncing: Bool? = nil)
  // set(...): busy = pending > 0 || syncing. Not busy → cancel the wait Task, waited = false.
  // Busy, !waited and no wait Task → start one: sleep waitInterval, then waited = true
  // (cancelled by the next not-busy set). Owner of `online` signed in or out (§3.9).
}

@MainActor @Observable public final class ToastCenter {
  public static let actionTTL: Duration = .milliseconds(8000)      // ACTION_TTL
  public struct Toast: Identifiable, Sendable { public let id: Int; public let message: String; public let kind: ToastKind
    public let action: ToastAction?; public let dismissible: Bool }
  // ToastKind and ToastAction are top-level types of the same file (00 §3.12)
  public private(set) var toasts: [Toast] = []
  @discardableResult public func push(_ message: String, _ kind: ToastKind = .info, ttl: Duration? = .milliseconds(3500),
                                      action: ToastAction? = nil, dismissible: Bool = true) -> Int
      // nil/zero ttl: no timer, stays (with or without an action); with an action: life = max(ttl, actionTTL)
  public func dismiss(_ id: Int)                                    // cancels its timer too
  public func hold(_ id: Int, _ held: Bool)                         // holdToast: pause / resume with what was left
  public func isShowing(_ id: Int) -> Bool                          // toastShowing
}

@MainActor @Observable public final class CelebrationCenter {
  public struct Pending: Sendable, Equatable { public let id: Int; public let payload: [String: String] }
  public private(set) var pending: Pending?
  public private(set) var held = false
  public private(set) var retracted: Int?                          // the last id taken back once said
  @discardableResult public func celebrate(_ payload: [String: String]) -> Int
  public func retract(_ id: Int?)                                   // retractCelebration (§1.17)
  public func clear()
  public func hold() -> @MainActor () -> Void        // idempotent release
}

@MainActor @Observable public final class NotificationStore {
  public private(set) var items: [JSONObject] = []
  public private(set) var lastSeen: Double = 0
  public private(set) var loading = false
  public private(set) var failed = false
  public func initialize(did: String); public func refresh() async; public func markAllRead()
  public static func ts(of n: JSONObject) -> Double; public static func unreadCount(_ items: [JSONObject], lastSeen: Double) -> Int
}

@MainActor @Observable public final class OnboardingState { public private(set) var open = false; public func show(); public func close() }

@MainActor public final class ComposeRequests {          // uiStore
  public static let maxQueued = 5
  public func open(_ payload: SharePayload)             // queue when no handler
  public func setHandler(_ fn: (@MainActor (SharePayload) -> Void)?)   // drains in order
  public var pendingCount: Int { get }
}

@MainActor public protocol ReminderSink: AnyObject, Sendable { func forget(did: String) async }   // C-47; the app's ReminderCenter

@MainActor @Observable public final class CheckinDeviceStore {   // values: 04's CheckinDevice, CheckinWindow (C-37)
  public convenience init(kv: any KeyValueStore, clock: any StoreClock, reminders: (any ReminderSink)?)
  public private(set) var did: String?
  public private(set) var checkins: [String: JSONObject] = [:]  // raw stored map (times?, window?, remind?)
  public private(set) var later: [String: [String]] = [:]
  public private(set) var letGo: [String] = []
  public private(set) var keyboardShortcuts = true
  public func bind(did: String?)                                 // initCheckinDevice
  public func forgetAccount(_ did: String)                       // + ReminderSink.forget(did)
  public func settleSignOut(timeout: Duration = .seconds(2)) async
  public func settings(for id: String) -> CheckinDevice          // deviceSettingsFor: times [] for none, remind never nil
  @discardableResult public func setSettings(_ id: String, times: [String]?? = .none, window: CheckinWindow?? = .none, remind: Bool? = nil) -> Bool
  @discardableResult public func setSettings(_ id: String, json fields: JSONObject) -> Bool   // the JS's argument: { from, to } or { start, end }
  public func forgetCheckin(_ id: String)
  public func later(for id: String, date: String) -> [String]
  @discardableResult public func setLater(_ id: String, date: String, trackerUri: String, on: Bool = true) -> Bool
  public func clearLater(_ id: String, date: String)
  public var letGoSet: Set<String> { get }
  @discardableResult public func setLetGo(_ key: String, on: Bool = true) -> Bool
  public func setKeyboardShortcuts(_ on: Bool)
}
// setSettings: `.none` = leave; `.some(nil)` = clear (the JS `null`); windows given as {start,end} are accepted by `setSettings(_:json:)`.

@MainActor public final class ShareLedger {
  public init(kv: any KeyValueStore)
  public func bumpAndShouldShare(did: String, trackerUri: String, every: Double = 1) -> (count: Int, fire: Bool)
  public func hasSharedBefore(did: String, trackerUri: String) -> Bool
  public func markSharedBefore(did: String, trackerUri: String)
  public func hasFiredMilestone(did: String, trackerUri: String, event: String) -> Bool
  public func markMilestone(did: String, trackerUri: String, event: String)
}

@MainActor @Observable public final class SpaceStore {
  public enum Status: String, Sendable { case idle, checking, ready, unsupported }
  public enum Reason: String, Sendable { case backend, pds }
  public struct Group: Codable, Sendable, Hashable { public var uri, authority, skey: String; public var mine: Bool }
  public struct Member: Codable, Sendable, Hashable { public var did: String; public var read, write: Bool }
  public private(set) var status: Status = .idle
  public private(set) var supported = false
  public private(set) var reason: Reason? = nil
  public private(set) var personal: String? = nil
  public private(set) var groups: [Group] = []
  public private(set) var membersBySpace: [String: [Member]] = [:]
  public private(set) var labelsBySpace: [String: String?] = [:]   // nil value = in flight / no name (JS null), absent key = unknown
  public private(set) var busy = false
  public private(set) var error: String? = nil
  public private(set) var errorStatus: Int? = nil
  public init(kv: any KeyValueStore)                                // the state half (unit 3h); K3.6 adds the space service
  public var allSpaceUris: [String] { get }
  public func onChange(_ fn: @escaping @MainActor () -> Void)       // subscribeSpaces (TrackerStore registers once)
  public func initialize(did: String) async; public func reset(forgetCache: Bool = false)
  @discardableResult public func refresh(force: Bool = false) async -> (answered: Bool, listed: Bool)
  public func ensurePersonalSpace() async -> String?
  public func createGroup(name: String, description: String?, members: [String]) async -> String?
  public func createGroupSteps(name: String, description: String?, members: [String], resume: GroupStepsResult?) async -> GroupStepsResult
  public func nameGroup(_ space: String, name: String, description: String?) async -> Bool
  public func loadLabel(_ space: String) async -> String?
  public func loadMembers(_ space: String) async -> [Member]
  public func addMember(_ space: String, did: String, read: Bool = true, write: Bool = true) async -> Bool
  public func removeMember(_ space: String, did: String) async -> Bool
  public func deleteGroup(_ space: String) async -> Bool
}
```

`SpaceStore` must notify `TrackerStore` synchronously after each state change
(an explicit observer list; `withObservationTracking` is one-shot and awkward
for this). `TrackerStore` registers in `init` (the JS registers at module load).

### 3.9 App-target glue

- **Connectivity**: `NWPathMonitor` → on the main actor, first
  `sync.set(online: path.status == .satisfied)` (always, signed in or out:
  the web's `syncStore.js` listeners, so a signed-out public page's offline
  words clear and its own retries fire), then
  `store.connectivityChanged(online:)`, which on `online == true` calls
  `refresh()` only when an account is bound (`did != nil`) and otherwise does
  nothing. `isOnline` before the first path update reads `true` (JS
  `navigator.onLine`). The order matters as on the web: the flag is already
  true when the resync's drain reads it.
- **Foreground**: `scenePhase == .active` → `store.foregroundResync()` (30 s
  floor shared with every other resync), plus `notifications.refresh()` at most
  once a minute (useBoot). `.background` → `store.persistNow()`; optionally
  request a `BGAppRefreshTask` that calls `flush()` (an iOS addition; the JS
  has no background drain).
- **Boot** (`useBoot`): once a session (DID) is known: `store.initialize(did:
  handle:)`, `notifications.initialize(did:)`, `spaces.initialize(did:)` (not
  awaited).
- **Signed in again** (03 §3.4 `SignOutCoordinator.signedInAgain()`): a
  sign-in that leaves the same account signed in (Sign in once `needsSignIn`
  is up, or while offline) comes back on the web to a new page, whose boot
  resyncs and probes spaces afresh; the boot above runs once per DID, so
  `StoreSignOut.signedInAgain()` starts `store.refresh()` and
  `spaces.refresh()` (neither awaited): the writes the ended session held
  drain, and spaces are asked about through the new grant.
- **Sign-out** (`useAuth.signOutEverywhere`): `settleLocalClock()`; if false and
  not confirmed within 60 s → toast 'The running clock is only on this device
  and can’t be saved yet. Sign out again to discard it.' (`info`, 6000) and stop;
  else BFF sign-out, `store.reset(forgetSnapshot: true)`, `spaces.reset(forgetCache:
  true)`, `await device.settleSignOut()` (remove pending local notifications).
  `AuthSession.logout` shows the session signed out before it calls
  `StoreSignOut.resetAfterSignOut()`, whose two resets run before its first
  suspension, so both land in one main-actor turn as the web's do.
- **Haptics**: the store's `haptic` closure → `UIImpactFeedbackGenerator`
  (`.light` / `.medium`), skipped when `preferences.haptics == false` or Reduce
  Motion is on (haptics.js).
- **Composer**: the root view registers `compose.setHandler` to present the
  Bluesky composer sheet; payloads queued before that are drained in order.
- **Signed out** (D-22, 00 I-3): no `initialize` has run, so the store is
  `idle` and every mutation refuses (§1.19); the public screens also drop
  their controls on `\.isSignedOut` (11). Nothing in the app glue needs to
  special-case the store.
- **The failed first load**: the gate keeps the app up for `.error`
  (`retrying` or not); 11's `LoadErrorPrompt` port shows its toast on
  `status == .error && !retrying && !LoadErrorCenter.cardShown`, and every
  Try again over a store load is busy while `retrying` (§1.2).
- **Toasts**: 11's `ToastHost` calls `toasts.hold(id, true)` while a toast
  holds focus (the web: focus or the pointer inside it; 11 names the native
  trigger) and `hold(id, false)` after, so a toast never times out under the
  reader (§1.17).
- **Router** (`router.js`): an `@Observable Router` owning the `NavigationPath`
  and the selected tab; non-view code (toasts' "See it" action, deep links)
  calls it. Not in TrackerKit.
- **Referral capture**: a universal link / `onOpenURL` carrying `ref=` writes
  KV `tracker-pending-ref` before sign-in (`captureRefFromUrl`).
- **HealthKit, App Intents, Foundation Models**: they write through the same
  store actions (`logNumber`, `addTimeEntry`, `addListEntry`, `startClock`,
  `stopClock`, `answerOccurrence`, …) so every write is optimistic, coalesced
  and leak-checked. An intent should `await store.flush()` with a short timeout
  only if it must report "synced"; enqueueing is already durable.

---

## 4. Port order and dependencies

1. **Foundations from other specs** (blockers): `JSONValue`/`RepoRecord`,
   ISO time formatting/parsing, `todayLocalDate`/`localDateOf` with an injected
   calendar, `jsTrim`, TID + pure-Swift SHA-256 (`deterministicEntryRkey`,
   `deterministicRkey`), `spaceUri`, `constants/spaces`, kinds predicates,
   comparators (`byEntryTime`, `byNewest`, `byOccurrence`), `XRPCError`.
2. **Leaf stores**: `KeyValueStore`, `ToastCenter`, `SyncStatus`,
   `ComposeRequests`, `OnboardingState`, `CelebrationCenter`, `ShareLedger`,
   `CheckinDeviceStore` (needs local-date arithmetic).
3. **Outbox**: `OutboxOp`, `OutboxLog`, `Outbox` + tests (coalescing, deleteIf,
   ordering, replay, torn line, compaction).
4. **Snapshot**: `StoreSnapshot`, `SnapshotCache` + decode the fixture snapshot.
5. **Pure store logic** with the vectors in §5: `Retryable`, `LeakRule`,
   `LoadJournal`, `LocalOverlay`, `ClockResolution`, `MilestoneOps`,
   `CheckinSetupNormalize`, `GameScoring` (needs analytics/cricket utils),
   `AutoEntryDiff`, `SpaceMerge`, `checkinFlowMerge`.
6. **TrackerStore core**: state, `initialize`/`reset`, `persist`, `enqueue*`,
   `flush`/drain (with the one dropped-write toast and `refused`, §1.18),
   `load` (spaces taken as "not known yet", which keeps the space records
   the store holds, until step 11's space merge; `retrying` and the early
   preferences, §2.5), `refresh`, connectivity, foreground resync, and the
   no-account guard on each mutation as it is written (§1.19). Integration
   tests with a fake `StoreServices`.
7. **Entry actions**: number + counter, list, dataset, time + clock (+ conflict
   resolution), game, restore/visibility.
8. **Trackers, projects, folders, challenges, social, dashboards**.
9. **Singletons**: `confirmSingleton`, preferences, quick log (needs
   `utils/quicklog`), profile, progress, referral, onboarding seed.
10. **Check-in setup and occurrences**, incl. the drain's occurrence merge.
11. **SpaceStore** + `mergeSpaceData` + device-local clocks + leak backstops.
12. **Connections** (needs `utils/connection.deriveEntries`, connectionService)
    and **auto-share** (needs metrics, goals, shareLog, shareText, postService).
13. **NotificationStore** (needs the Supabase notification service).
14. **App glue** (§3.9).

---

## 5. Test vectors (XCTest)

All vectors run with `TimeZone(identifier: "Europe/London")` (the check scripts
pin `TZ=Europe/London`; BST until 2026-10-25) and a fixed clock where stated.
Values marked "computed" were produced by running the JS functions in Node.
`ME = "did:plc:me"`, `NS = "to.atpota.tracker"`.

### 5.1 Keys and deterministic rkeys

| Input | Expected |
|---|---|
| `opKey("did:plc:me", "to.atpota.tracker.entry", "abc")` | `did:plc:me::to.atpota.tracker.entry::abc` |
| `opKey(ME, entry, "abc", "at://did:plc:me/space/to.atpota.tracker.personal/self")` | `did:plc:me::at://did:plc:me/space/to.atpota.tracker.personal/self::to.atpota.tracker.entry::abc` |
| `deterministicEntryRkey("at://did:plc:me/to.atpota.tracker.number/run1", "2026-10-18")` | `kgmfbjgx5aguv` (computed) |
| `deterministicEntryRkey("at://did:plc:me/to.atpota.tracker.number/run1", "2026-10-19")` | `mdhxsybtwxgzp` (computed) |
| `deterministicEntryRkey("at://did:plc:x/to.atpota.tracker.number/ü", "2028-02-29")` | `vdtsmhirn5bgq` (computed; UTF-8 input) |
| `deterministicEntryRkey("at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/r2", "2026-01-01")` | `s6rwcftgrefxj` (computed) |
| `deterministicRkey("did:plc:me\|did:plc:mira")` (follow/block rkey) | `pwa34owuukxuk` (computed) |
| `deterministicRkey("did:plc:me\|at://did:plc:jonas/to.atpota.tracker.challenge/c1")` (participation) | `245u6jk25m7de` (computed) |
| `deterministicRkey("did:plc:me\|at://did:plc:mira/to.atpota.tracker.entry/e1")` (like) | `xxysqsnacpkyu` (computed) |
| `deterministicRkey("")` | `4oymiquy7qobj` (computed) |
| occurrence rkey `("evening", "2026-10-18", 1)` | `evening-2026-10-18-1` |
| every deterministic rkey | length 13, alphabet `abcdefghijklmnopqrstuvwxyz234567` |

### 5.2 `retryable` (online)

| Error | Retryable |
|---|---|
| `nil` | true |
| status nil (transport) | true |
| 500, 503 | true |
| 429, 408 | true |
| 400, 401, 403, 404, 409 | false |
| 401 + code `FRONTEND_SESSION_INVALID` | true |
| 401 + code `OAUTH_SESSION_MISSING` | true |
| 400 + code `VALIDATION_TRANSIENT_ERROR` | true |
| anything while offline | true |

### 5.3 Outbox

1. add `{key K, id "A", ts 1}` then `{key K, id "B", ts 2}` → `ops(for:)` has one
   op, id `B`.
2. `deleteIf(K, matching: opA)` after B replaced A → B remains.
   `deleteIf(K, matching: opB)` → empty.
3. Legacy ops with no id: stored `{ts: 5}`; `deleteIf(K, {ts: 5})` deletes;
   `{ts: 6}` doesn't. If either side has an id, ids are compared.
4. `ops(for: ME)` with ops of `did:plc:other` → only ME's, sorted ts asc; equal
   ts → key ascending.
5. put `timer/self` then delete `timer/self` → one op, type `delete`.
6. Log replay: lines `put K1`, `put K2`, `del K1`, then a torn half line → live
   `[K2]`. Compaction keeps exactly the live ops.

### 5.4 Journal and `localWritesFor` (computed)

```
tok = beginLoad()            // mark 0
journalWrite(opA)            // key entry::e1, id A, ts 100
journalFlushed(opA)          // a load is active → done = 1
journal                      → [["did:plc:me::to.atpota.tracker.entry::e1", 1]]
localWritesFor(tok, [])      → [["A", queued: false]]     // flushed after this load began: kept
endLoad(tok)                 → journal empty               // floor = writeClock = 1, done 1 <= 1
tok2 = beginLoad(); localWritesFor(tok2, []) → empty
```

Also: an op still queued is returned with `queued: true` even when the journal
copy is older; a journal op with a ts newer than the queued one replaces it,
`queued: true`; `journalFlushed(op, dropped: true)` deletes even during a load.

### 5.5 `overlayLocalWrites` (computed)

Base slices: trackers `t1` (number, cid `c1`, name `Run`, updatedAt 08:00) and
`t2` (list, cid `c2`); entries of `T1 = at://did:plc:me/to.atpota.tracker.number/t1`:
`[old (2026-10-17)]`; folders `[f1 "Remote newer" updatedAt 12:00, uri "f"]`;
preferences `{uri "p", cid "cp", value {theme dark, updatedAt 06:00}}`.

Local ops (ts order): 1 put number/t1 `{name "Run 2", updatedAt 09:00}` queued;
2 put entry/e1 `{tracker T1, date 2026-10-18, value 3}` queued; 3 delete
entry/old queued; 4 put folder/f1 `{name "Mine older", updatedAt 10:00}` NOT
queued; 5 put folder/f2 `{name "New folder", updatedAt 10:00}` queued; 6 put
preferences/self `{theme light, updatedAt 09:30}` queued; 7 delete list/t2 queued.

Expected:

```
trackers    → [["t1", "Run 2", "c1"]]                                   (t2 deleted; cid kept)
entries     → { T1: [["e1", "at://did:plc:me/to.atpota.tracker.entry/e1", null]] }   (old deleted)
folders     → [["f2", "New folder", "at://did:plc:me/to.atpota.tracker.folder/f2"], ["f1", "Remote newer", "f"]]
              (f2 unshifted; f1's flushed op yields to the newer PDS copy)
preferences → { uri: "at://did:plc:me/to.atpota.tracker.preferences/self", cid: "cp", rkey: "self", value: { theme: "light", updatedAt: "…09:30…" } }
```

An entry delete that empties a tracker's list removes the key. A space op
(`space` set) only matches rows whose `spaceOf` equals it. A singleton op with a
space, or with an rkey other than `self`, is ignored. Timer and comment ops are
ignored.

### 5.6 `resolveClock` (computed)

`RUN = at://did:plc:me/to.atpota.tracker.time/t1`, `READ = …/time/t2`,
`SP = at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.time/s1`,
`T(hh:mm) = 2026-10-18Thh:mm:00.000Z`. `rec(t, s)` = a timer record value
`{ tracker: t, startedAt: s }`. Ops: `put(t, s)` record `{ tracker, startedAt }`.

| Case | state.runningTimer | timerRec | timerLocal | epoch | Expected |
|---|---|---|---|---|---|
| A | RUN@10:00 | rec(READ, 09:00) | none | changed | `{ running: RUN@10:00 }` (no drop key) |
| B | RUN@10:00 | `undefined` (read failed) | none | same | `{ running: RUN@10:00 }` |
| C | nil | `null` | none | same | `{ running: null, dropSingleton: false }` |
| D | nil | rec(READ, 09:00, category "Deep") | none | same | `{ running: READ@09:00 category "Deep" note null, dropSingleton: false }` |
| E | nil | rec(READ, 11:00) | put(RUN, 10:00) queued | same | running RUN@10:00 |
| F | nil | rec(READ, 11:00) | delete (ts 10:30) queued | same | running null |
| G | nil | rec(READ, 11:00) | put(RUN, 10:00) flushed | same | running READ@11:00 (newer other clock) |
| H | nil | rec(READ, 09:00) | put(RUN, 10:00) flushed | same | running RUN@10:00 |
| I | nil | rec(READ, 11:00) | delete ts 10:30 flushed | same | running READ@11:00 |
| J | nil | rec(READ, 10:00) | delete ts 10:30 flushed | same | running null |
| K | nil | rec(SP, 09:00) | none | same | running SP@09:00, `dropSingleton: true` (leaked) |
| L | SP@10:00 | `null` | none | same | running SP@10:00, `dropSingleton: false` |
| M | SP@10:00 | rec(READ, 11:00) | none | same | running READ@11:00, `handoff { running: SP@10:00, endedAt: 11:00 }`, `dropSingleton: false` |
| N | SP@10:00 | rec(READ, 09:00) | none | same | running SP@10:00, `handoff { running: READ@09:00, endedAt: 10:00 }`, `dropSingleton: true` |
| O | SP@10:00 | rec(SP, 10:00) | none | same | running SP@10:00, `dropSingleton: true` |

### 5.7 Leak rule

| Call | Expected |
|---|---|
| `canReference(nil, RUN)` | true |
| `canReference(nil, SP)` | false |
| `canReference("at://did:plc:me/space/to.atpota.tracker.personal/self", SP)` | true |
| `canReference("at://did:plc:me/space/to.atpota.tracker.group/x", SP)` | false |
| `canReference(group x, RUN)` | true |
| `namesSpace({ a: [{ b: SP }] })` | true |
| `namesSpace({ a: RUN })` | false |
| `namesSpace("at://did:plc:me/space/x/y")` | true |
| `inferSpace(entry, { tracker: SP })` | `at://did:plc:me/space/to.atpota.tracker.personal/self` |
| `inferSpace(dashboard.widget, { tracker: SP })` | nil (personal space doesn't declare widgets) |
| `inferSpace(comment, { subject: <record in personal space> })` | nil |
| `inferSpace(comment, { subject: <record in group g> })` | the group space URI |
| `inferSpace(entry, { tracker: RUN })` | nil |

### 5.8 Milestones (computed + check-timeprojgame.mjs)

- `stripLinkedDone([{id a, done true, doneAt x, trackerUri N}, {id b, done true, doneAt y}])`
  → `[{id a, trackerUri N}, {id b, done true, doneAt y}]`.
- `keepReachableLinks([{id a, trackerUri SP, title S, done true}, {id b, trackerUri RUN}], nil)`
  → `[{id a, title S, done false}, {id b, trackerUri RUN}]`.
- `keepReachableLinks([{id a, trackerUri SP, title S}], personalSpace)` → unchanged.
- Project milestones `[A order 2, B order 0, C order 1]` (array A,B,C):
  `stepsInOrder` → `B C A`; `moveMilestone(C, -1)` writes steps whose
  `stepsInOrder` is `C B A` with `order` `[0, 1, 2]`; then (on the original)
  `moveMilestoneTo(A, 0)` writes array `A B C`; `moveMilestone(B, -1)` writes
  nothing (first step); `reorderMilestones(["A"])` writes `A B C`.
- `stepsInOrder([x, y order 0, z])` → `x y z`; `[x 5, y, z null]` → `y z x`;
  `[x 1, y 1, z 0]` → `z x y`.
- `projectPercent` with rows weights `[1 done, 2 not, 1 indeterminate]` →
  `{ percent: 0.25, indeterminate: true, done: 1, total: 4 }`; no rows →
  `{ 0, false, 0, 0 }`.

### 5.9 Check-in setup normalisation (computed, now = `2026-10-18T19:20:00.000Z`)

`cleanPauses`:
- `[{s 10-10, e 10-12}, {s "bad"}, {s 10-05}, {s 10-14, e 10-13}, {s 10-15, e 10-15}, null]`
  → `[{start 10-05}, {start 10-10, end 10-12}]` (bad start, end ≤ start and null dropped; sorted).
- `"nope"` → `[]`.
- 70 open pauses starting 2026-01-01 … → 64 kept, the first is `2026-01-07`.

`endPausesAt([{s 10-10}, {s 10-01, e 10-30}, {s 10-01, e 10-02}, {s 10-19}], now)`
→ `[{s 10-01, e now}, {s 10-01, e 10-02}, {s 10-10, e now}]` (the 10-19 pause
would end before it starts: dropped).

`normalizeSchedule`:

| Input | Output |
|---|---|
| `undefined`, `null`, `{}` | `{ kind: "anytime" }` |
| `{ kind: "anytime", count: 3 }` | `{ kind: "anytime" }` |
| `{ kind: "times", count: "30", days: [7,1,1,9,"3",0], times: ["07:00"] }` | `{ kind: "times", count: 24, days: [1,3,7] }` |
| `{ kind: "count", count: 0, period: "month" }` | `{ kind: "count", count: 1, period: "day" }` |
| `{ kind: "count", count: 2.7, period: "week" }` | `{ kind: "count", count: 2, period: "week" }` |
| `{ kind: "random", count: "x", days: [], window: {...} }` | `{ kind: "random", count: 1 }` |
| `{ kind: "lunar", phase: "full", times: ["x"] }` | `{ kind: "lunar", phase: "full" }` (unknown kind: passthrough minus device keys) |
| `{ kind: "", count: 5 }` | `{ kind: "anytime" }` |
| `{ kind: "times", count: -4, extra: "kept" }` | `{ kind: "times", extra: "kept", count: 1 }` |

`normalizeCheckin`:
- `{ id "evening", name "  Evening  ", trackers [A], schedule { kind times, count 1, times ["20:30"] }, remind true, later [], paused false, pauses [{ start 10-10 }], futureField 1 }`
  → `{ id "evening", name "Evening", trackers [A], schedule { kind times, count 1 }, pauses [{ start 10-10, end now }], futureField 1 }`
  (device keys gone, `paused` removed, the open pause ended now, unknown kept).
- `{ id "m", name "M", paused true, pauses [{ start 10-10 }] }` →
  `{ id "m", name "M", paused true, pauses [{ start 10-10 }], trackers [], schedule { kind anytime } }`.
- `{ id "", name "x" }` → `nil`.
- name of 70 × "😀" → 64 code points (128 UTF-16 units).

`cleanCheckinTrackers([A, "x", 5, A, SPACE_NUMBER, L])` → `[A, L]`.

`newCheckinId` with check-ins `morning, evening, evening-2` and an occurrence
record of check-in `night`, TID stub `3ktidtidtidaa`:

| wanted | id |
|---|---|
| `nil`, `""`, `"---"` | `3ktidtidtidaa` (TID) |
| `"Morning"` | `morning-2` |
| `"evening"` | `evening-3` |
| `"Night"` | `night-2` (an occurrence keeps it used) |
| `"  Lunch Break! "` | `lunch-break` |
| `"Café au lait"` | `caf-au-lait` |
| 40 × `"A"` | 28 × `"a"` |
| `"x--y__z"` | `x-y-z` |
| `"-lead"` / `"trail-"` | `lead` / `trail` |

`reorderBy(["a","b","c","d"], ["c","x","a","c"])` → `["c","a","b","d"]`.

`createCheckin` with 32 existing → toast `You can have up to 32 check-ins.`,
`nil`. `startOccurrence("Evening", …)`, `("evening", "2026-1-1")`,
`("evening", d, 0)`, `(…, 100)` → `nil`; `("evening", "2026-10-18", 1.9)` →
rkey `evening-2026-10-18-1` (`Math.trunc`). The §3.4 Swift signature takes
`n: Int`, so this last vector applies only if an `n: Double` overload (or a
caller-side `Int(n.rounded(.towardZero))`) is kept; with `Int` alone, test
`n: 1` and `n: 99` (accepted) instead.

### 5.10 Occurrence merge (`check-checkin-flow.mjs`, group "two devices, one occurrence")

`T(k) = at://did:example/to.atpota.tracker.number/<k>`, `E(k) = at://did:example/to.atpota.tracker.entry/<k>`.
`desktop = { checkin evening, date 2026-10-18, n 1, answered [T(water), T(run), T(strength)], skipped [T(mood)], entries [E(s1), E(s2)], startedAt 19:30Z, finishedAt 19:34Z, createdAt 19:30Z }`;
`phone = { same checkin/date/n, answered [], skipped [], startedAt 20:20Z, createdAt 20:20Z }`.

1. `merge(phone, desktop, nil)` → answered/skipped/entries equal desktop's;
   `startedAt` = desktop's, `finishedAt` = desktop's.
2. `phone2 = phone + answered [T(garden)], entries [E(g1)]`: `merge(phone2,
   desktop, nil)` → answered `[T(garden), T(water), T(run), T(strength)]`,
   entries `[E(g1), E(s1), E(s2)]`.
3. `base = desktop`; `undone = desktop with answered [T(water), T(run)], entries [], updatedAt "x"`:
   `merge(undone, desktop, base)` → answered `[T(water), T(run)]`, entries key absent.
   `sameOccurrence(merge(undone, base, base), undone)` → true.
4. `remote = desktop with answered [T(water), T(run)], entries [E(s1)]`:
   `merge(desktop + T(garden) answered, remote, base)` → answered
   `[T(water), T(run), T(garden)]`, entries `[E(s1)]`.
5. `merge(phone with skipped [T(run)], desktop, nil)` → `T(run)` skipped, not answered.
6. `reopened = desktop without finishedAt`: `merge(reopened, desktop, desktop).finishedAt` → absent.
7. `merge(desktop, nil, nil)` → `desktop`.
8. 70 entries `E(e0)…E(e69)`: `merge(phone + entries[0..<40], desktop + entries[30...], nil).entries.count` → 64.

### 5.11 Check-in device store (`check-checkin.mjs` device group, `check-home.mjs`)

With an in-memory KV and `bind(did: DID)`:
- `setSettings("mood-sample", window: {start "09:00", end "20:00"})` → true;
  `settings(for: "mood-sample").window` → `{ from "09:00", to "20:00" }`.
- `setSettings("evening", times: ["7:00", "20:30", "07:00"])` →
  `settings.times == ["07:00", "20:30"]`.
- `setSettings("evening", window: {from "nope", to "20:00"})` → returns true,
  window → nil.
- After `remind: true`, the keys of the stored settings ⊆
  `["times","window","remind","reminders","later"]`.
- `forgetAccount(DID)` → `settings("evening").times` empty and no KV key
  contains DID.
- Let go: `setLetGo("evening|2026-10-18|1", on: true)` → true;
  `letGoSet.contains(key)`; KV `tracker-home-letgo-<DID>` = `["evening|2026-10-18|1"]`;
  `setLetGo("not a key")` → false; `setLetGo(key, on: false)` removes;
  `forgetAccount` removes the KV key.
- Keyboard shortcuts: default true; `setKeyboardShortcuts(false)` stores `"0"`;
  any stored value other than `"0"` reads true.
- Later: `setLater("evening", date: "2026-10-18", trackerUri: A)` → `later(for:)
  == [A]`; a second identical call → true, unchanged; a Later key 15 local days
  old is pruned on the next write; a bad date `"2026-1-8"` → false.

### 5.12 Compose registry (`check-shell.mjs`, "uiStore · the composer registry")

- No handler; open payloads n = 0…6 → `pendingCount == 5`.
- Register a handler → it receives `[2, 3, 4, 5, 6]` in order; pending 0.
- `open(n: 9)` with the handler → delivered immediately (`[…, 9]`).
- Handler cleared; `open()` with an empty payload → pending 1.

### 5.13 SpaceStore (`check-spaces.mjs`, "the store’s group steps and listing")

Fake agent: `listSpaces` returns created spaces (or throws 502 when told to);
`createSpace` returns `at://<ME>/space/<type>/<skey>`; `putMember` throws 400 for
a named DID; `space.putRecord` records descriptor writes. Client capability
`spaces: true`.

- After `initialize`: `supported == true`.
- `createGroupSteps(name "Crew", members [a, b])` with b failing →
  `failed == "members"`, `pending == [b]`; the group IS in `groups`; no label.
- Carry on with the previous result as `resume` (b now succeeds) → `failed ==
  nil`, same uri; `a` added exactly once; label `Crew`; exactly one space.
- `refresh()` → `(answered: true, listed: true)`; with listing failing →
  `(answered: true, listed: false)` (lists kept).
- `nameGroup(uri, name: "  Crew two ")` → true; label `Crew two`.

### 5.14 Referral (`check-referrals.mjs`)

- `recordReferral` returns each of the reasons `signedOut` (no did / no
  referrer), `self` (own DID), `unconfirmed` (referral unknown and offline),
  `attributed` (already has `referrer`), and `{ ok: true }` writing
  `referral/self = { $type, referrer, via: "link", createdAt }`.
- `acceptReferral` clears `tracker-pending-ref` and `pendingReferrer` only after
  the write is decided and only when `ok || attributed || self`; `unconfirmed`
  keeps both.
- `resolvePendingReferrer`: pending `"did:plc:mira"` → `pendingReferrer {did:
  "did:plc:mira", ref: "did:plc:mira"}`; pending `"me.test"` resolving to ME →
  pending code cleared, no offer; already attributed → code cleared.

### 5.15 Sharing

- `previewTrackerShare(t, share: draft, visibility: "unlisted")` → compose
  payload has `kind "log"`, `subject` and `trackerUri` = t.uri, `visibility
  "unlisted"`, no `firstRun` (`check-sharing.mjs`). `visibility: "friends"` →
  no `visibility` key.
- `ShareLedger.bumpAndShouldShare(did, uri, every: 3)` ×3 → `(1,false)`,
  `(2,false)`, `(3,true)`; `every: 0` → fires every time; `every: 2.9` → every 2.
- Auto-share cadence integration: tracker `share { enabled true, every 3 }`;
  three new days logged → the third opens the composer with `firstRun: true`
  and posts nothing; after `markTrackerShared`, the sixth new day calls
  `sendComposedPost` and toasts `Shared to Bluesky` (success, 2500). With
  `preferences.autoShareEnabled == false`, a tracker in a space, a connected
  tracker or an archived tracker → no bump at all.
- `trigger: "record"`: prior max 5, log 6 → fires with event `record`; first
  ever log (prior max 0) → no fire.

### 5.16 Entry writers (store integration with a fake `StoreServices`)

1. **Number upsert**: `logNumber(run, 5)` on 2026-10-18 → state entry
   `{ rkey: kgmfbjgx5aguv-style day rkey, value: { $type entry, tracker,
   trackerKind "number", date "2026-10-18", value 5, visibility "unlisted",
   createdAt now } }`; one put op `did::to.atpota.tracker.entry::<rkey>`.
   `logNumber(run, 3, op: .add)` → value 8, still one op. `clearDay(run)` → no
   entry; the op is now a delete.
2. **Guardrail**: `entry: { max: 10 }`, scale 0, unit `km`, `logNumber(t, 11)`
   → `{ ok: false }`, toast `Over the daily cap of 10 km`, no op.
3. **Archived**: `logNumber(archived, 1)` → toast `This tracker is archived.
   Unarchive it to log.`, `{ ok: false }`.
4. **Connected**: `logNumber(connected, 1)` → toast `It logs itself from another
   app, so there’s nothing to log by hand.`; `clearDay(connected)` → nothing, no
   toast.
5. **Counter**: base 3; ten `stepCounter(+1)` → state value 13 and exactly one
   op whose record value is 13; then `stepCounter(-20)` → 0 (clamped). The
   day's `createdAt` stays the first write's.
6. **Toggle**: no entry today → `tapToggle` logs 1 (haptic medium); again →
   clears the day (haptic light).
7. **Time**: `addTimeEntry(t, startedAt "2026-10-18T23:30:00.000Z", endedAt
   "2026-10-19T00:15:30.400Z")` → `date "2026-10-19"` (London BST: 00:30 local),
   `value 2730` (2730.4 s rounded), `trackerKind "time"`; category `"  Deep "` →
   `choice "Deep"`; `durationSeconds: 59.5` → `value 60`.
8. **Time edit**: `editTimeEntry(…, startedAt: "2026-10-18T10:00:00Z")` keeps the
   end, recomputes `value` and `date`, renormalises to
   `2026-10-18T10:00:00.000Z`; `category: ""` deletes `choice`.
9. **List**: `addListEntry(t, text: "  ", choice: "")` → `{ ok: false }`;
   `text: " Planted garlic "` → `note "Planted garlic"`, `value 1`; 6 images →
   4 kept.
10. **Dataset**: `addRow(t, fields: [{key "reps", value 5}, {value 3}])` →
    `fields [{key "reps", value 5}]`, NO `value` key.
11. **Restore**: delete then `restoreEntry` with the same rkey before a flush →
    the outbox holds a put for that rkey.
12. **Conflicts**: two sessions on T with `startedAt` A (ends X2 value 60, X1
    value 30) and one with B → `timerConflicts == [{ trackerUri T, startedAt A,
    sessions [{ rkey s2, endedAt X1, seconds 30 }, { rkey s1, endedAt X2,
    seconds 60 }] }]`; `resolveTimerConflict(T, drop: ["s1"], keep: "s2")` →
    `{ ok: true }`, conflicts `[]`; `keep: "gone"` → `{ ok: false }`, nothing deleted.

### 5.17 Clock (integration)

1. `startClock(A)` → `runningTimer { A, now, nil, nil }`, op put
   `timer/self { $type timer, tracker A, startedAt now, createdAt now }`.
2. 10 minutes later `startClock(B, category: "Deep")` → a time entry on A with
   `value 600`, then `runningTimer` = B; the outbox's `timer/self` op is the put
   for B (coalesced).
3. `stopClock()` 0.4 s after a start → no entry, `runningTimer nil`, `timer/self`
   op is a delete.
4. Clock on an archived tracker: `stopClock()` → toast `Unarchive this tracker to
   save the running session` (info, 4000), clock still running, returns nil;
   `startClock(other)` then returns the prior (nil) without starting.
5. Clock on a space tracker: no `timer/self` op is ever enqueued (start, stop,
   cancel, category edit); `isLocalClock() == true`.
6. Before hydration (`status != ready`) with the tracker missing: `stopClock()`
   keeps the clock; after a load that lacks the tracker: clears it.
7. `restoreClock` while a clock runs → `{ ok: false }`; with an unparsable
   `startedAt` → `{ ok: false }`.

### 5.18 Drain and load (integration)

1. **Offline then online**: online false; `logNumber` → state updated, op
   queued, `flush()` makes no network call and sets `sync.online = false`;
   `sync.set(online: true)` then `connectivityChanged(online: true)` →
   `putRecord` called once with the record, outbox empty, then a load runs.
   With no account bound, the same two calls set `sync.online == true` and
   make no network call.
2. **Permanent 400 on a put** (a folder) → op removed, ONE toast `A change
   couldn’t be saved and was reverted.` (error), a load is triggered,
   `refused == []` (not a tracker). On a delete → removed, no toast, no load.
   (Re-run at `71efad6`, §5.23 for trackers.)
3. **503** → op kept, the drain stops (later ops not attempted), `sync.syncing
   == false`.
4. **Session 401** (`FRONTEND_SESSION_INVALID`) → op kept.
5. **Leak backstop**: a public put whose record contains `SP` anywhere → never
   sent, dropped, toast `A change that would have made private space data public
   wasn’t saved.`, load triggered (re-run at `71efad6`).
6. **Edit during write**: while `putRecord` for op A is suspended, enqueue B on
   the same key → after the drain B is still queued and a new flush is
   scheduled (`left > 0`).
7. **Re-entrant flush**: two concurrent `flush()` calls → one drain; both return
   after it.
8. **Load overlay**: an op queued (not yet flushed) for a new folder → after a
   load whose `listRecords` lacks it, the folder is in `state.folders`.
9. **Partial load**: folder read throws → `loadedAt` unchanged, `settledAt` set,
   folders keep the old public ones. Entries read throws → `status` stays
   `ready` (from snapshot) or becomes `error` with `error` = message;
   `settledAt` set.
10. **Singleton read failure**: preferences read throws (not 404) → the held
    preferences row is kept and `known` unchanged; 404 → `preferences == nil`
    and `known.contains(.preferences)`.
11. **Superseded load**: start load L1, start load L2, L2 lands, then L1 → L1's
    results are dropped.
12. **Reset mid-load**: `reset()` while a load is suspended → the load's result
    is dropped (state stays INITIAL).

### 5.19 Singletons

1. Not known, offline: `savePreferences(["theme": "dark"])` → toast `Your settings
   haven’t loaded yet. Try again in a moment.` (info, 4000), no op.
2. Not known, online, PDS has `{ handedness: "left", createdAt X }` →
   `savePreferences(["theme": "dark"])` reads first, then writes `{ handedness
   left, theme dark, createdAt X, updatedAt now, $type }`.
3. Not known, online, the outbox already holds a put for `preferences/self` from
   an earlier session → that op's record is the merge base (not the PDS read).
4. `saveProfile(["avatar": .remove, "displayName": "Al"])` → avatar key gone,
   displayName set, createdAt kept.
5. `saveProgress` refused quietly (no toast) when unconfirmed.
6. `markLevelClaimed(7.9)` → `claimedLevel: 7`; `-3` → 0.

### 5.20 Connected-tracker sync (integration, `AutoEntryDiff`)

Tracker `connection { collection "app.bsky.feed.post", connectedAt
"2026-10-15T10:00:00.000Z" }` (local day 2026-10-15). Existing entries: manual
10-16 value 5; auto 10-15 value 2; auto 10-14 value 1 (pre-connect); auto 10-17
value 3.

- Forward, derived `{10-15: 2, 10-16: 4, 10-17: 7, 10-18: 1}` → puts 10-17 (7)
  and 10-18 (1), both without `backfill`, `createdAt "<date>T12:00:00.000Z"`,
  `auto: true`; no deletes (10-14 is before connect); 10-16 untouched (manual);
  `changed: 2`.
- History, not capped, derived `{10-13: 1, 10-15: 2, 10-17: 7}` → puts 10-13
  (`backfill: true`) and 10-17 (7); 10-15 unchanged; deletes `[10-14]` (an auto
  day the whole-collection read no longer derives); `changed: 3`.
- History, capped, same derived → no deletes, `changed: 2`.
- Tracker deleted while the source was being read → `{ ok: false }`, no ops.
- Non-number tracker → `{ ok: false }`.

The first three rows are pure diffs (`AutoEntryDiffTests`); the last two are
the store's checks around the diff, cases of `TrackerStore+Connections`' tests
(unit 3o).

### 5.21 Snapshot

- Decode `buildFixture().snapshot` (export it from `scripts/preview/fixture.mjs`
  as JSON once, as a test resource) into `StoreSnapshot`; `initialize` paints
  `status ready` with the fixture's trackers, `loadedAt == nil`.
- A snapshot with `trackers: []` paints `ready` (not `loading`).
- `known: ["preferences", "bogus"]` restores `[.preferences]`.
- Re-encoding the painted state produces the same keys as `persist()`.

### 5.22 Small stores

- Toast ids 1, 2, 3…; `push(ttl: nil)` stays; dismiss removes.
- Toast holds (check-shell "toastStore · a toast waits while held, and an
  action buys time", run at `71efad6`): a 40 ms toast held at once is still
  showing after 90 ms; let go, it is gone 90 ms later. A 40 ms toast with an
  action is still showing after 90 ms (`actionTTL >= 8000`). A dismissed
  toast is gone at once, and holding or releasing it afterwards does
  nothing. A `ttl: 0` toast held and released stays (it has no timer).
- Sync `waited` (check-shell "syncStore · waited"): `set(pending: 0, syncing:
  false)` → false; `set(pending: 1)` → still false; `set(pending: 0)` → false
  (never said); `set(pending: 1)`, `set(syncing: true)`, `set(online: false)`,
  then 3050 ms → true; `set(online: true, pending: 0, syncing: false)` →
  false at once.
- Celebration: `hold()`, `celebrate(a)`, `celebrate(b)`, release → `pending ==
  b` (id 2), `held == false`; releasing twice is a no-op; nested holds release
  only on the last.
- Celebration retract (check-shell "celebrationStore · retractCelebration"):
  `a = celebrate(goal)` returns an `Int`; `retract(a)` → `pending == nil`.
  `b = celebrate(…)`, `clear()`, `retract(b)` → `retracted == b`. `release =
  hold()`, `c = celebrate(…)`, `retract(c)`, `release()` → `pending == nil`,
  `held == false`.
- Notifications: `unreadCount([t 100, t 200, t 300], lastSeen: 200)` → 1;
  `markAllRead` sets `lastSeen` to the newest ts; offline `refresh()` keeps
  items and sets `failed`.

The four groups below were computed at `71efad6` by driving the real
`trackerStore.js`, bundled with esbuild exactly as
`scripts/check-shell.mjs#bundleStore` does (its outbox and toast stubs: the
outbox in memory, toasts recorded with their ids, `toastShowing` true while a
toast is in the list), against an in-memory fake agent whose every read
answers empty unless a case says otherwise, `navigator.onLine = true`,
`TZ=Europe/London`. `T1`, `T2`, … are the fresh tracker URIs
(`at://did:plc:me/to.atpota.tracker.number/<TID>`; `T3` is a list tracker).
"Toasts" lists the messages up at that moment, all `error`.

### 5.23 Refused writes (`refused`, `wasRefused`, `claimRefused`) (computed)

Signed in as ME; puts answer `400` unless a step says otherwise.

| Step | Expected |
|---|---|
| 1. `createTracker(.number, name "Run")`; flush | `refused == [T1]`; `wasRefused(T1)` true, `wasRefused(nil)` false; toasts `[A change couldn’t be saved and was reverted.]`; after the reload `trackers == []` |
| 2. `claimRefused(T1)` | `true`; toasts `[]` (it counted only T1) |
| 3. `claimRefused(T1)` again; `claimRefused(at://did:plc:me/to.atpota.tracker.number/nope)` | `true`, toasts `[]`; `false` |
| 4. `createTracker(T2)` and `createFolder("Mornings")`; flush | toasts `[2 changes couldn’t be saved and were reverted.]`; the folder is not in `refused` |
| 5. `createTracker(.list, T3)`; flush while step 4's toast is up | toasts `[3 changes couldn’t be saved and were reverted.]` (step 4's dismissed, one new); `refused == [T1, T2, T3]` |
| 6. `claimRefused(T2)`, then `claimRefused(T3)` | `true`, toasts `[2 changes couldn’t be saved and were reverted.]`; `true`, toasts `[A change couldn’t be saved and was reverted.]` (the folder) |
| 7. `createTracker(T4)`; flush; that toast is closed; `claimRefused(T4)` | `true`; nothing pushed |
| 8. puts answer `200`; `updateTracker(T4, name)`; flush | `wasRefused(T4)` false; `refused == [T1, T2, T3]` |
| 9. `createTracker(A)`, then `createTracker(B)`; A's put `400`, B's `503`; flush | two writes tried; toasts `[A change couldn’t be saved and was reverted.]`; `wasRefused(A)` true; B still queued; a load ran (the pass was stopped to retry) |
| 10. A put held in flight; `deleteTracker(Gone)`; the put then answers `400` | `wasRefused(Gone)` false; toasts `[A change couldn’t be saved and was reverted.]` (counted, unclaimable) |
| 11. `createTracker(T5)` refused; `deleteTracker(T5)` | `wasRefused(T5)` true, then false; T5 not in `refused` |
| 12. `reset()` | `refused == []`, `retrying == false` |

Also (check-shell "trackerStore · refused writes", run at `71efad6`): a
number put refused and, in the same pass, the screen claims it before the next
op (a folder) is refused → toasts `[A change couldn’t be saved and was
reverted.]` (only the folder is said); a `503` on a new tracker → not refused,
no toast.

### 5.24 `retrying` (computed)

Entries reads fail with the given status (the whole load fails, §2.5);
`loadedAt` and `settledAt` shown as set or nil.

| Moment | `status` | `retrying` | `error` | `loadedAt` | `settledAt` |
|---|---|---|---|---|---|
| `INITIAL_STATE` | `idle` | false | nil | nil | nil |
| `initialize` with no snapshot | `loading` | false | nil | nil | nil |
| first load failed (`502 "Upstream failure"`) | `error` | false | `Upstream failure` | nil | set |
| `load()` in flight | `error` | **true** | `Upstream failure` | nil | set |
| that load failed (`503 "Still failing"`) | `error` | false | `Still failing` | nil | set |
| two `load()`s in flight | `error` | true | `Still failing` | nil | set |
| the first of the two failed (`"Down"`) | `error` | **true** | `Down` | nil | set |
| the second failed too | `error` | false | `Down` | nil | set |
| `load()` in flight, reads now answer | `error` | true | `Down` | nil | set |
| that load landed | `ready` | false | nil | set | set |
| `load()` from `ready` in flight | `ready` | false | nil | set | set |
| it failed (`500`) | `ready` | false | nil | set | set |
| (new session: signed out with the snapshot forgotten, signed in, the first load failed) a retry in flight, then `reset()` | `idle` | false | nil | nil | nil |
| the reset-dropped retry lands | `idle` | false | nil | nil | nil |

### 5.25 No account (computed; check-shell "trackerStore · signed out, every mutation refuses (P6.19)")

`reset()` with no `initialize`; each call against the state just before it.
Every call leaves the state object identical, nothing reaches the outbox,
nothing is toasted, and `status` stays `idle`.

| Call | Returns |
|---|---|
| `logNumber(run, 5)`, `stepCounter(run, 1)`, `tapToggle(run, [])`, `addListEntry(garden, text: "Planted garlic")`, `toggleMilestone(reno, "m1")`, `addMilestone(reno, "Tile")`, `likeSubject(…)`, `saveProfile(displayName)` | `{ ok: false }` |
| `startClock(reading)`, `stopClock()`, `createTracker(.number, …)`, `copyTracker(.number, …)`, `postComment(…)`, `joinChallenge(…)`, `createWidget(…)`, `updateWidget(…)`, `createCheckin(name: "Evening")`, `startOccurrence("evening")` | `nil` |
| `seedOnboarding([water])` | `[]` |
| `clearDay(run)`, `updateTracker(run, name)`, `followUser("did:plc:mira")`, `savePreferences(theme)` | nothing (`Void`) |
| `recordReferral("did:plc:mira")` | `{ ok: false, reason: .signedOut }` |

check-shell asserts the same for all 62 calls of its list (§1.19), including
every logging path, the clock, games, the social graph, folders, dashboards,
challenges and the singletons.

### 5.26 Early preferences (computed)

`P` = `{ uri at://did:plc:me/to.atpota.tracker.preferences/self, cid "cp",
rkey "self", value { $type preferences, onboardedAt "2026-10-01T08:00:00.000Z",
theme "dark" } }`.

| Case | Expected |
|---|---|
| no snapshot; the preferences read returns `P`; the entries read held | `status == .loading`, `preferences == P` (before the load lands) |
| then the entries read answers | `status == .ready`, `preferences == P` |
| no snapshot; preferences absent (`RecordNotFound`); entries held | `status == .loading`, `preferences == nil` |
| no snapshot; preferences `P`, entries fail | `status == .error`, `preferences == P` (the early row stays) |
| then a retry in flight | `status == .error`, `retrying == true`, `preferences == P` (from the first load; a retry publishes nothing early) |
| that retry lands | `status == .ready`, `preferences.value.theme == "dark"` |

---

## 6. Open questions for the coordinator

1. **Record storage type**: this spec assumes the store keeps `value` as a raw
   `JSONObject` (lossless round-trip of unknown fields, exact merge/delete
   semantics) with typed lexicon models as views. If the models spec chooses
   typed `Codable` structs instead, each needs a catch-all for unknown keys and
   a way to express "remove key"; reconcile before building the store.
2. **Sync vs async API**: proposed synchronous local actions (instant, simpler
   for App Intents) and async only where the network is awaited. Confirm, since
   it changes how screens call the store.
3. **Overlay on cold start**: should `initialize` also lay queued outbox ops over
   the painted snapshot (a small improvement over JS, harmless) to cover a lost
   debounced snapshot write?
4. **Merge cap mismatch**: the store and the lexicon allow 128 entry URIs on an
   occurrence, but `checkinFlowMerge.js` caps every merged list (entries
   included) at 64, so a merged write can drop entries 65 to 128 (§2.25 #1).
   Keep parity (port `MAX_LIST = 64` for all three lists) or raise the merge's
   `entries` cap to 128 in both apps?
5. **HealthKit writes**: should Health-sourced data materialise like connected
   trackers (`auto: true`, deterministic day rkey, never overwriting manual days,
   additive history import) through a generalised `ConnectionDiff`, and how is
   the source recorded on the tracker record? `connection.collection` must stay
   an NSID the web app can read, so Health needs its own field (a lexicon
   decision).
6. **Background drain**: add `BGAppRefreshTask` + retry backoff for a stopped
   drain? The JS only retries on reconnect/foreground/next enqueue.
7. **Notification `markAllRead` with an unparsable date**: port the NaN
   behaviour or skip such items?
8. **Keyboard shortcuts flag** on iOS: keep it (hardware keyboards,
   `UIKeyCommand`) or drop?
9. **Push reminders**: the web drops a push subscription on sign-out; on iOS the
   equivalent is removing pending local notifications (and any APNs token on
   the backend). Which does the reminders spec own?
10. **A signed-out refusal for intents** (added 2026-11-22): the no-account
    guard returns `OkResult(ok: false)` with `refusal: nil`, because the web
    says nothing (§1.19). An App Intent that reaches the store with no account
    therefore has no words to speak. Either 21 checks the session before it
    calls the store (default), or 00 §3.16's `StoreRefusal` gains a
    `signedOut` case with words of its own (no web string exists to quote).

---

## Verification log

Adversarial pass against `src/state/*.js` (all 12 files read in full, 5272
lines), plus the helpers the spec restates (`services/trackerService.js`
loaders and comparators, `services/connectionService.js#listForeignRecords`,
`services/spaceService.js#loadSpaceBundle`, `utils/tid.js`,
`utils/checkinFlowMerge.js`, `utils/spacesCreate.js`, `utils/project.js#stepsInOrder`,
`utils/guardrails.js`, `utils/analytics.js#findSessionConflicts`,
`constants/spaces.js`, `constants/kinds.js`, `oauth-client-backend.js#_failure`,
`hooks/useAuth.js`, `app/effects/useBoot.js`, `app/gate.js`, `utils/onboarding.js`,
`lexicons/to.atpota.tracker.checkin{,s}.json`).

**How vectors were re-run.** `trackerStore.js` was bundled with esbuild (installed
in the scratchpad, not the repo) with its private functions re-exported, React,
Supabase, push, post, referral, DID-resolver, haptics and connection services
stubbed, `fake-indexeddb` under the real `outbox.js`, an in-memory
`localStorage`, a fixed clock where needed and `TZ=Europe/London`. Integration
vectors drove the real store against an in-memory fake PDS agent (listRecords,
getRecord, putRecord, deleteRecord with injectable failures). Repo check scripts
run here: `check-sharing` (26 ok), `check-timeprojgame` (139 ok),
`check-checkin-flow` (210 ok); `check-spaces`, `check-checkin`, `check-shell`,
`check-referrals` need the repo's `node_modules` (absent), so their groups that
§5 cites were read and matched by hand.

**Checked, by category (≈ 470 claims):**

| Category | Count | Result |
|---|---|---|
| Constants, enums, keys, regexes (§1.1, §1.17, NSIDs, space collections, checkinDevice keys) | 45 | all correct |
| Verbatim user-visible strings (every `pushToast` in `src/state/`, LEAK_REFUSED, NOT_LOADED, backfill, sign-out) | 40 | all correct |
| Export / action table rows (§1.3 to §1.17) against source | 175 | 6 wrong or incomplete (below) |
| Algorithms and conventions vs source (drain, retryable, load, journal, overlay, resolveClock, mergeSpaceData, subscribeSpaces, connected sync, auto-share, counter, check-in normalisation, occurrence merge/flush, confirmSingleton, referral, refreshSpaces, runGroupSteps, device-store setters, §2.1 conventions, §2.25 quirks) | 30 | 5 wrong or incomplete (merge cap, trim set, rounding, collation, archived-refusal list) |
| Test vectors re-run against the real JS (§5.1, 5.4 to 5.10, 5.16 to 5.20) | 140 | all reproduce |
| Test vectors checked by reading the cited check script or code (§5.2, 5.3, 5.11 to 5.15, 5.21, 5.22) | 40 | all match |
| Swift snippets type-checked with `swiftc` 6.4.1 `-swift-version 6` on Linux (core types, OutboxOp, Observable stores, clamp, ToastAction, ConnectivityProvider) | 5 files | 3 problems (below) |

**Corrections made (old → new):**

1. §1.2 `entriesByTracker`: "A tracker with no entries has NO key" → true after
   a load (and the overlay/`deleteTracker` delete keys), but optimistic deletes
   leave `[]` under the key (verified: `clearDay` left `[]`). Added §2.25 #17.
2. §1.6 `fetchRepoCollections` "no agent → []" → "no agent or no did";
   `fetchSampleFields` "no agent/collection" → "no agent, did or collection".
3. §1.8 `logNumber` guards: the guardrail refusal (toast, `{ok:false}`, nothing
   written) was missing from the row → added.
4. §1.10 `toggleMilestone`: "archived → {ok:false}" → also toasts the archived
   message (`refuseArchived`); an unknown id still rewrites the record (§2.25 #16).
5. §2.1 trim: "Swift `.whitespacesAndNewlines` differs on U+FEFF and U+0085" →
   also U+200B (swift-corelibs-foundation strips it, JS `trim` does not; both
   tested).
6. §2.1 rounding: "use `floor(x + 0.5)` to be exact" → wrong for
   `0.49999999999999994` (JS 0, floor form 1); now
   `x.rounded(.toNearestOrAwayFromZero)` (exact for every non-negative x).
7. §2.1 comparisons: "ICU collation and plain code-unit order agree; use `<`" →
   agree only for the fixed lowercase formats; ICU is case-insensitive first
   (`'a'.localeCompare('B') === -1`), and foreign rkeys can be mixed case; use
   01-model's `jsLocaleCompare` for exact parity.
8. §2.25 #1: "the lexicon and the merge cap `entries` at 64, so 65+ fails PDS
   validation" → the lexicon allows 128 (`maxLength: 128`); the merge's
   `MAX_LIST = 64` silently truncates `entries` on a merged write. §6 Q4
   reworded to match.
9. §2.25 #4: archived-refusal list completed (`addLinkedMilestone`, game round
   edits, `endGameSession`, `setGameResult`, `setGameOpponent`, `restoreEntry`,
   `setEntryVisibility` don't refuse; `startGameSession`/`logGameSession` do).
10. §3.2 `ReferralReason.none` → `noPending = "none"` (`.none` on an Optional
    means nil; swiftc only warns, so `reason == .none` would test for nil).
11. §3.4 `isLocalClock(_:)` "default: runningTimer" → an explicit
    `isLocalClock()` overload (a default argument cannot read `self`).
12. §3.8 multi-binding `var a = …, b = …` in `@Observable` classes
    (`SyncStatus`, `NotificationStore`, `SpaceStore`; `CelebrationCenter`'s
    one-line pair) → one property per declaration (swiftc: "declaration name
    '_pending' is not covered by macro 'ObservationTracked'"); `hold()` now
    returns `@MainActor () -> Void`. The corrected declarations type-check.
13. §5.9 `startOccurrence(…, 1.9)` vector: noted it needs a `Double` overload
    since §3.4 takes `n: Int`.

**Added (missing from the spec):**

- §1.17 `useNotifications()` (the only export not named anywhere);
  `markAllRead` is a no-op without a DID; `loadSpaceLabel` also returns early
  without `oauthClient`/`space`.
- §2.1 the `Date.parse`/`new Date` traps: a date-time without an offset is
  LOCAL time, a date-only string is UTC midnight (re-run in Node).
- §2.2 `findSessionConflicts` order depends on JS object key order (Swift
  `Dictionary` has none; 04-utils-core sorts by URI) and it does not filter by
  `trackerKind`.
- §2.5 the singleton row shape (`value: res.data.value || {}`, `cid || null`)
  and that the list sorts happen in the service loaders (03-services' Swift
  `loadOwnCollection` is unsorted, so the store/adapter must sort).
- §2.10 `loadSpaceBundle` never rejects, so the `'*'` fail streak only covers an
  unexpected throw.
- §2.25 #16 (unknown milestone id still writes) and #17 (empty arrays).

**Cross-spec conflicts noted (not resolved here):**

1. `JSONValue.int`: `Int` in 01-model §4.2, `Int64` here (§3.2).
2. `RecordPatch`: a struct (`values`, `removed`, `touches(_:)`) in 01-model §4.3;
   `typealias RecordPatch = [String: PatchValue]` here.
3. Record envelope: 01-model §4.4 `RecordRef<Value>` / `TrackerRef` (non-optional
   `uri`, typed lens `value`) vs `RepoRecord` here (optional `uri`, optional
   `substrate`, raw `JSONObject` value); 03-services' `TrackerService` and
   `StoreServices` return `RepoRecord`.
4. `RunningClock` is defined in both 01-model §4.4 and §3.2 here.
5. `SessionConflict`: nested `Stop` (04-utils-core) vs `Session` (here), and
   only this spec makes it `Codable`.
6. File paths: `Model/JSONValue.swift`, `Model/RepoRecord.swift`,
   `Util/ISOTime.swift` here vs 01-model's `Model/JSON/JSONValue.swift`,
   `Model/Lens/RecordRef.swift` and `ISOTime` inside `Util/LocalDay.swift`;
   `jsTrim` lives in 06-utils-social's `Util/Core/JSText.swift`.
7. Error type: 01-model `XRPCErrorInfo` (`errorName`) vs 03-services
   `XRPCError` (`status`, `code`, `message`), which this spec's `retryable`
   needs.
8. `StoreServices`: `loadSpaceBundle` `async throws` with `failed: Set<String>`
   here vs non-throwing with ordered `[String]` in 03-services;
   `loadOwnCollection` "sorted like the JS loader" here vs "unsorted" there;
   `sendComposedPost(did:post: ComposedPost)` here vs
   `sendComposedPost(did:message:mentions:embed:ogImageUrl:langs:) -> PostResult`
   there.
9. Store API names in screen specs: 11-screens-home-checkin calls
   `store.initTrackers(agent:did:handle:)` (here: `initialize(did:handle:)`, the
   agent lives in `services`); 13-screens-social-you calls
   `store.getDefaultVisibility()` (here: the `defaultVisibility` property).
10. 06-utils-social says `CharacterSet.whitespacesAndNewlines` differs from JS
    only on U+0085/U+FEFF; on swift-corelibs-foundation it also contains U+200B.
11. Sorting: 01-model §4.14 comparators use `jsLocaleCompare`; this spec used to
    say plain `<` (now it recommends `jsLocaleCompare` for parity).

**Residual concerns:**

- The space paths of `load()` (`mergeSpaceData` with live bundles, fail
  streaks, `localClockOrphaned` after a real space read) were verified by
  reading only; the harness ran with the space store idle.
- The Swift outbox is "durable on return" by an un-fsynced append: it survives
  an app kill, not necessarily power loss (the JS IndexedDB guarantee is
  similar but not identical).
- Making local actions synchronous (§3.4) removes the JS `await` points before
  many `set()`s (`deterministicEntryRkey`, the IndexedDB write). Every JS
  guard re-reads state after those awaits, so behaviour should be the same, but
  any screen spec that relied on the old interleaving (none found) would differ.
- The merge cap (§2.25 #1) is a live data-loss quirk in both apps once an
  occurrence lists more than 64 entries; flagged as §6 Q4.
- `notificationStore.markAllRead` with an unparsable date leaves `lastSeen`
  NaN in memory (0 after reload); §6 Q7 still open.

## Update log (2026-11-22: web 80b1978 → 71efad6)

Read against `git diff 80b1978 HEAD -- src/state` and the code at HEAD. Of the
twelve files this spec covers, four changed (`trackerStore.js` +229 lines,
`toastStore.js`, `syncStore.js`, `celebrationStore.js`) and one is new
(`loadErrorStore.js`, owned by 11 as `LoadErrorCenter`, named here only where
the store meets it). `outbox.js`, `spaceStore.js`, `checkinDevice.js`,
`shareStore.js`, `notificationStore.js`, `onboardingStore.js`, `uiStore.js`
and `router.js` are byte-identical, so their rows and vectors stand as
verified on 2026-10-20. The PRs behind the changes: #158 (P6.18: `refused`,
`retrying`, one dropped-write toast and `toastShowing`, the sync words'
wait, celebration retraction), #159 (P6.19 and P7.3: the 49 `noAccount()`
guards, the online flag signed out, toast holds and `ACTION_TTL`) and #161
(the early preferences publish).

| Section | Change | Web source at HEAD |
|---|---|---|
| Scope table | Line counts (4052 → 4261, 24 → 55, 39 → 83, 73 → 93); `loadErrorStore.js` row. | `src/state/*.js` |
| 0 | Item 4: one dropped-write toast per pass, refused trackers, the reload also when a retry stops the pass. Item 5: a dropped write is not laid back; `retrying`; early preferences. Item 10 (new): no account, no mutation. | `trackerStore.js#_drainOutbox`, `#load`, `#noAccount` |
| 1.1 | Adds `retries`, `_dropped`, `_refused`, `_deletedTrackers`, `_claimed`, `TRACKER_RECORD_COLLECTIONS`, `noAccount`, and the `droppedWords` constant. | `trackerStore.js` |
| 1.2 | `INITIAL_STATE` gains `retrying: false, refused: []`; rows for both; `status`/`error` notes for retries; consumers: `gatePhase` keeps `'error'` up, `bootChrome`, `LoadErrorPrompt` + `loadErrorStore`, Try again busy through `retrying`, the "wasn’t saved" pages. | `trackerStore.js`, `app/gate.js`, `app/effects/LoadErrorPrompt.jsx`, `hooks/useLoadRetry.js`, `screens/shared/MissingRecord.jsx`, `screens/tracker/Tracker.jsx`, `TrackerSettings.jsx` |
| 1.3 | `resetTrackers` clears the new bookkeeping; `attachConnectivityListeners` only resyncs, signed in (the flag moved to `syncStore.js`). | `trackerStore.js#resetTrackers`, `#attachConnectivityListeners` |
| 1.8 | A note that the no-account guard precedes every listed guard. | `trackerStore.js` |
| 1.17 | `syncStore` (`waited`, `WAIT_MS`, module-level listeners), `toastStore` (`ACTION_TTL`, clocks, `holdToast`, `toastShowing`), `celebrationStore` (`celebrate` returns its id, `retractCelebration`, `retracted`, `getCelebration`), `loadErrorStore` (pointer to 11). | the four files |
| 1.18 (new) | Refused writes: `noteRefused`, `clearRefused`, `forgetRefused`, `sayDropped`, `wasRefused`, `claimRefused`, `useClaimRefused`, and the rules. | `trackerStore.js` |
| 1.19 (new) | The no-account guard: the 49 guarded mutations by return value, and how every other mutation refuses signed out. | `trackerStore.js`; `scripts/check-shell.mjs` |
| 2.4 | Drain pseudo-code: `dropped`, `settle()`, `noteRefused`, `clearRefused`, settle on the retry stop; what changed. | `trackerStore.js#_drainOutbox` |
| 2.5 | Load pseudo-code: the retry branch, the shared `preferencesRead` and its early publish, the `finally`; two paragraphs on `retrying` and early preferences. | `trackerStore.js#load` |
| 2.15 | `deleteTracker`: `noAccount`, then `forgetRefused(uri)` after `persist()`. | `trackerStore.js#deleteTracker` |
| 2.21 | The drop toast's two forms and when the leak toast is said. | `trackerStore.js#droppedWords`, `#_drainOutbox` (its `settle`) |
| 2.24 | Toasts (action life, holds), celebration retraction, sync `waited`. | `toastStore.js`, `celebrationStore.js`, `syncStore.js` |
| 2.25 | Quirks 18 to 21 (signed-out refusals outside the 49; the deleted tracker's late refusal; a claim after the toast has gone; the early row after a failed first load). | `trackerStore.js` |
| 3.1 | `TrackerStore+Drain.swift` also holds `sayDropped` and the refusal bookkeeping (no new file). | |
| 3.4 | `retrying`, `refused`; `wasRefused(_:)`, `claimRefused(_:)`; `createTracker`, `copyTracker`, `createFolder`, `createChallenge`, `createDashboard` now return `RepoRecord?` (nil with no account, as the JS's `null`); the Swift no-account guard and the ordered `_refused`. | `trackerStore.js` |
| 3.6 | `retrying` and `refused` are never stored. | `trackerStore.js#persist` (unchanged) |
| 3.8 | `SyncStatus.waited` + `waitInterval`; `ToastCenter.actionTTL`, `hold(_:_:)`, `isShowing(_:)`; `CelebrationCenter.retracted`, `celebrate(_:) -> Int`, `retract(_:)`. | the three stores |
| 3.9 | Connectivity: the flag first, always; the resync only with an account. Signed out, the failed first load and toast holds. | `syncStore.js`, `trackerStore.js#attachConnectivityListeners` |
| 4 | Step 6 names the new pieces. | |
| 5.18 | #1: the flag then `connectivityChanged`, and the signed-out case. #2 and #5 re-run at HEAD (one toast, the load, `refused == []` for a folder; the leak toast and load). | bundled store, fake agent |
| 5.22 | Toast holds, sync `waited`, celebration retraction (check-shell groups run at HEAD, 708 checks passed). | `scripts/check-shell.mjs` |
| 5.23 to 5.26 (new) | Refused writes, `retrying`, no account, early preferences: computed by driving the bundled store. | bundled store, fake agent |
| 6 | Q10 (new): a signed-out refusal has no words for intents. | |

**How the new vectors were computed.** A scratch script (outside the repo)
bundled `src/state/trackerStore.js` at HEAD with esbuild exactly as
`scripts/check-shell.mjs#bundleStore` does (its outbox and toast stubs) and
drove it against an in-memory fake agent with injectable reads, writes,
statuses and held promises, `navigator.onLine = true`, `TZ=Europe/London`
(node 22.23.5). `scripts/check-shell.mjs` itself ran at HEAD: 708 checks
passed, including its "signed out, every mutation refuses", "refused
writes", "toastStore", "syncStore" and "celebrationStore" groups that 5.22,
5.23 and 5.25 cite.

**Checked and unchanged.** Every toast string in `trackerStore.js` other than
the drop toast is as 2.21 lists it (the `pushToast(` calls diffed between the
two commits: only the drop toast changed). The drain's other rules
(`retryable`, the leak backstop, `deleteOpIf`, `scheduleFlush` when ops are
left), the journal and overlay (2.6), `resolveClock` (2.8), the singletons
(2.7), connections (2.11), auto-share (2.12), the counter (2.13), projects
(2.14), challenges (2.16), comments and the social graph (2.17), check-in
setup and occurrences (2.18, 2.19), and the profile, progress, referral and
onboarding writers (2.20) changed only by the guard at their top. Vectors
5.1 to 5.17, 5.19 to 5.21: the code behind them changed only by that guard,
which an account bypasses, so they stand.

**Not verified.** No Swift toolchain was available, so the 3.4 and 3.8
additions were not type-checked. The `syncStore` timer and the toast clocks
were checked through check-shell's timed groups, not re-derived at other
durations. The early-preferences "a retry publishes nothing early" row of
5.26 follows from the code's `status === 'loading'` test; the vector cannot
tell an early row from the first load's.

## Build corrections

- 2026-11-23, §3.2, §3.6, §3.8 (unit 2w): the value types Phase 2's utils take and return are declared ahead of the rest of their files, each in the file 00 §4.1 gives it, because 04, 05 and 06 name them in signatures and nothing of Phase 3 exists yet: `LoadStatus`, `RunningClock` and `CounterOp` (`Store/Core/StoreTypes.swift`), `KeyValueStore` with `MemoryKeyValueStore` (`Store/Persistence/KeyValueStore.swift`, as 00 §3.9 has them), `ToastKind` and `ToastAction` (`Store/ToastCenter.swift`, as 00 §3.12 has them), and `StoreSnapshot` (`Store/Persistence/StoreSnapshot.swift`), which 05's `ExportData.exportDocument` takes. Each file's header says what K3.3 adds. `StoreSnapshot` is §3.6's fields as a `public`, `Sendable`, `Hashable` struct with an initializer whose slices default to nil; it is not `Codable` yet, since its coding is the snapshot reader of 00 §3.3, which is K3.3's.
- 2026-11-23, §3.2 `RunningClock` (unit 2w fixer round 1): a clock is written with all four keys, `category` and `note` as `null` when nil, through an `encode(to:)` of its own; the synthesized one left a nil's key out. Every clock trackerStore.js makes has the four (`startClock`, `restoreClock`, `setClockCategory` and `setClockNote` write `?? null`, and `clockFrom` reads a timer record with `|| null`), `persist()` writes the clock as it is held, and so does exportData.js#exportDocument. `RunningClock.json` is added: the same object as a `JSONObject`, for a document that is built as JSON and not through `Codable` (K3.3's snapshot, and 05's `ExportData.exportDocument`, which returns a `JSONObject`: 05 §2.23). Reading is as before: a clock with either key missing is read, with nil. Compared with the 20 clocks the store leaves in its snapshot, one for each way it makes or changes one (`js-value-types.json`'s `clocks`): each is read to the JS's four values and written back key for key, by both coders and as `json`.
- 2026-11-23, §3.6 `KeyValueStore` (unit 2w fixer round 1): `MemoryKeyValueStore` tells keys apart by their code units, as localStorage does, and no longer as Swift's `String` does (00 §3.9 and its Build corrections; `js-value-types.json`'s `keys`).
- 2026-11-23, §3.8 `ToastKind`, `ToastAction` (unit 2w fixer round 1): unit 2e was built before the re-cut that made 2w, and holds stand-ins of both in `Util/Trackers/EntryActions.swift` under `MOVE(K3.3)` markers (the same cases, the same `label` and `perform`). Two public declarations of one name do not build, so when 2e and 2w are first in one tree the stand-ins and their markers are deleted and the two in `Store/ToastCenter.swift` are kept; no caller changes.
- 2026-11-23, §3.3 (unit 3h): `StoreClock` is 00 §3.8's: `cal: JSCalendar` and `locale: Locale`, not `calendar: Calendar`. A `Calendar` carries the device's calendar system and first weekday, which no local day of the store may follow (01 §3.6), and 00 is binding. `StoreEnvironment.swift` holds the clock, the ids, connectivity and `StoreFiles` from this unit; `StoreServices` is declared there by unit 3k, once the types it names exist. `StoreFiles`, which no spec gives a shape: `init(root:)`, `inContainer(_:)` (the root under `Library/Application Support/TrackerStore`, 00 C-18), `snapshotsDirectory`, `snapshot(did:)` (`snapshots/<encodeURIComponent(did)>.json`), `outboxDirectory`, `outboxLog`; it touches no disk. `SystemIDSource.opId()` is `newOpId`'s three parts in base 36, the random one always six characters (the JS's can be shorter).
- 2026-11-23, §3.7, §3.8 (unit 3h): the small stores' timers go through `StoreTimers`, an internal protocol in `StoreEnvironment.swift` (`now`, `after(_:_:)`, a `StoreTimer` with `cancel()`), which `ToastCenter` and `SyncStatus` take through an internal initializer; their `public init()` makes a `SystemStoreTimers`. Two reasons. (1) The stores can then be run on a clock a test moves, beside toastStore.js and syncStore.js on a clock the exporter moves: `js-store-leaf-toasts.json` and `js-store-leaf-sync.json`, every step compared. (2) Measured on Linux under the package's own test run (4 cores, every one busy): as a `Task` on the main actor that sleeps and then runs the body, a 20 ms timer had not run 40 ms later, because the task counts its sleep from when it first gets the main actor; as a detached task that sleeps until a time fixed when it is set, timers were up to 8 s late, waiting for one of Swift's shared threads, and two that were overdue together ran in the order they were set, not the order of their times. `SystemStoreTimers` is the main queue's own timer (`DispatchQueue.main.asyncAfter` with a `DispatchWorkItem`, the body inside `MainActor.assumeIsolated`; a strict timer source since the fixer round's line below): its time is fixed when it is set, it is queued for the main actor at that time, and a cancel on the main actor before it starts always holds. `MainActor.assumeIsolated` inside a main-queue block holds on Linux 6.4.1 (checked) as on Apple platforms. Later timers a person can see (and any a test must drive) should take the same seam.
- 2026-11-23, §3.8 (unit 3h): as built. Each store has an explicit `public init` (00 §3 preamble): `ToastCenter()`, `SyncStatus()`, `CelebrationCenter()`, `OnboardingState()`, `ShareLedger(kv:)`, `SpaceStore(kv:)`. `ToastCenter.actionTTL` and `SyncStatus.waitInterval` are `nonisolated` (a constant read off the main actor), `ToastCenter.Toast` and `CelebrationCenter.Pending` have public initializers, and `ToastAction` is the top-level type of 00 §3.12, not nested as this section had it. A store writes an observed property only when its value changes (`SyncStatus.set` is called after every write).
- 2026-11-23, §1.17, §2.22 `shareStore` (unit 3h): where shareStore.js throws on a stored text, or adds 1 to a count that is no number, `ShareLedger` reads the text as empty: a value that is not an object, a `counts`, `posted` or `milestones` that is not an object, a count that is not a whole number (read as 0). Only the ledger writes the key. Everything else is the JS's, compared over 4,410 sequences of calls (39,765 steps) from `store-leaf.mjs`: `every` as NaN, the infinities, -0, fractions and negatives; counts at and below zero (a stored -1 makes the next count 0, which fires); flags that are not `true`; keys of the text the store does not know, which are kept.
- 2026-11-23, §1.17, §2.23, §3.8 `spaceStore` (unit 3h): the state half is built: the state, `allSpaceUris` (`filter(Boolean)` drops an empty URI too), `onChange`, `reset(forgetCache:)`, the cache, `gen`. Internal until K3.6: `bind(did:) -> Bool` (`initSpaces` up to its `await refreshSpaces()`; false with no DID or the DID already bound), `writeCache()`, `did`, `gen`. Private, for K3.6's network half to call once for each `set({ … })` of the JS: `set(status:supported:reason:personal:groups:membersBySpace:labelsBySpace:busy:error:errorStatus:)`, the JS's `set(patch)` (an argument left out is a key the patch does not have, `.some(nil)` is the JS's `null`; the observers are called once after the patch, changed or not, as the JS calls its listeners). One field stands for the JS's `agent`, `did`, `oauthClient` and `loadedFor`: the services are handed in once. Left for K3.6: `initialize(did:)` (`bind`, then `refresh`), every call to `writeCache`, `reset`'s `spaces.resetSupportCache()`, and `gateInput`. Two things of the JS that the port keeps: a cached text of any truthy JSON paints (`{}`, `true` and `5` paint `unsupported` with nothing), and a second account bound with no reset between keeps whatever its own cache does not paint (with no cache: status `checking` over the first account's spaces). Where the JS paints a value a Swift property cannot hold, the cache is read loosely, since only the store writes it: a `personal` that is no text is none, `groups` that is no list is none, an entry that is no object or has no `uri` text is left out, a missing `authority`, `skey` or `mine` is empty or false, and a label that is no text is a key with no name. Compared with spaceStore.js over 4,276 cached texts and pairs of them (`js-store-leaf-spaces.json`, 142 committed).
- 2026-11-23, §5.22, §5.15 (unit 3h): the toast and sync cases are run twice: in real time through the public initializers, with check-shell's own waits (`SmallStoresTests.RealTime`, serialized), and step by step on a clock moved by hand beside the JS (`SmallStoresStepTests.swift`). The celebration cases and §5.15's ledger case are among the first sequences of `js-store-leaf-celebration.json` and `js-store-leaf-share.json`, and are hand-written cases of `SmallStoresTests` and `SharingStoreTests` too. A larger run from other seeds, not committed: 4,416 toast sequences (39,652 steps), 4,409 sync (35,100), 4,408 celebration (39,346): no difference.
- 2026-11-23, §3.6 (unit 3h fixer round 1): `StoreFiles.snapshot(did:)` names the file so that no two DIDs share one on any volume. A localStorage key can be any text and a file name cannot, so `encodeURIComponent(did)` alone fell short twice: (1) on a volume that ignores case (macOS's default APFS, which the Simulator and `swift test` on a Mac run on) `did:web:A.com` and `did:web:a.com` were one file; capitals are now escaped too (`A` is `%41`, so the only capitals left are an escape's hex, and `URIComponent.decode` still gives the DID back). (2) A name is at most 255 bytes, on APFS as on Linux, and a did:web host past 238 characters made a longer one, so its write failed (`File name too long`, measured); such a name is now `sha256=<hex of the SHA-256 of the DID's UTF-8>.json`, which an escaped name, never holding `=`, cannot be. A DID with no capital is named as before. The table row says so; `StoreEnvironmentTests` writes every case to one real folder and reads each back.
- 2026-11-23, §3.7 (unit 3h fixer round 1): `SystemStoreTimers` sets a strict main-queue timer with no leeway (`DispatchSource.makeTimerSource(flags: .strict, queue: .main)`, `leeway: .nanoseconds(0)`) in place of `asyncAfter`. libdispatch gives an `asyncAfter` a leeway of a tenth of its delay (1 ms to 60 s); Linux ignores it, which is why the Linux runs looked exact, and an Apple device may use it to group wake-ups, so a 3.5 s toast could stay up to 3.85 s and the sync words' 3 s wait end 300 ms late. Everything else is as before (the main queue, a time fixed when it is set, a cancel on the main actor that holds). The source and its handle keep each other until it runs or is cancelled, so a timer runs whether or not its caller keeps the handle (on Linux a source let go before its time never ran, measured); a delay too long to count, or one past any moment dispatch can name, sets nothing. No Linux test can see a leeway; `SmallStoresTests.RealTime` runs the new timer through the old cases and one more (`aRealTimerKeepsItselfUntilItHasRunOrIsCancelled`).
- 2026-11-23, §3.5 `OutboxOp` (unit 3i): as built. `id` is `String?`: nil is an op from before ids existed, which `deleteIf` matches on `ts` (§2.3's rule and §5.3 case 3 need such an op); every op the store queues has one. `ts` is an `Int`, as `JSONValue.int` holds a number (00 §3.1). `key(did:collection:rkey:space:)` takes an empty space as none, as the JS's `space ? … : …` does (the snippet's `if let space` gave the space form). Added: `put(did:collection:rkey:record:space:ts:id:base:)` and `delete(did:collection:rkey:space:ts:id:)`, which key the op by its own fields (`enqueuePut`'s and `enqueueDelete`'s ops), and `json` / `init(json:)`, the object the JS holds and the log stores (`space` null in the public repo; `id`, `record` and `base` only when there), which `Codable` goes through as one value.
- 2026-11-23, §3.5 `Outbox`, `OutboxLog` (unit 3i): `OutboxLog` is a final class over `OutboxLogStorage` (`read() -> Data?`, `append(_:)`, `replace(with:)`, all or nothing), the smallest shape that lets the tests' `MemoryOutboxLog` stand in for the file with the line format, replay and compaction unchanged; `OutboxLogFile` is the file (`StoreFiles.outboxLog`): it makes its folder on its first write and marks that folder excluded from backup on Apple platforms (behind `#if !os(Linux)`), keeps the container's default file protection, and replaces the file by writing `outbox.jsonl.tmp` and renaming it over. Each change is written to the log first and made in memory only after (the snippet had memory first), so a write that throws leaves the outbox as it was, as an aborted IndexedDB transaction does. Because a crash or a failed append can leave a half line that the next append would join, the log keeps the file on line boundaries: replay skips every line that is not a put or a delete (not only a torn last one), and when it skipped one or the file did not end with a line break it rewrites the live ops at once (or, if that fails, before the next write); an append that throws is taken back the same way, from what the outbox held before. Compaction (past `2 * live + 64` lines) writes one put per live op, oldest `ts` first, ties by key; one that fails is tried again on a later write. Keys are told apart and ordered by code unit, as IndexedDB's. `Outbox.removeQueued(where:)` (00 §4.1) is unit 3p's (K3.7), as the build plan gives it, and is not built here.
- 2026-11-23, §2.6, §3.1 `LoadJournal` (unit 3i): a value type the store holds, with the JS's functions as `write(_:)` (`journalWrite`), `flushed(_:dropped:)`, `forget(_:)`, `beginLoad()`, `endLoad(_:)` and `localWrites(for:queued:)`, which returns the writes in the JS `Map`'s order (an array of `LocalWrite { op, queued }`): the overlay applies ops of one `ts` in that order (its sort is stable), so a Swift dictionary would not do. The journal keeps the `Map`'s order too (a key journaled again keeps its place; one forgotten and journaled again goes to the end). An entry's `done` is nil while queued (the JS `Infinity`). Also: `entries`, `entry(forKey:)` (`journal.get`, for `enqueueOccurrence`), `loadsInFlight`, `setRecord(_:forKey:)` (`occurrenceFlushed`'s `j.op = { ...j.op, record }`) and `reset()`, which is what `resetTrackers` does to it (the journal and the loads in flight are cleared; `writeClock` and the token count go on).
- 2026-11-23, §3.2 (unit 3i): `StoreTypes.swift` as built: `SingletonSlice`, `PendingReferrer`, `OkResult` (with 00 §3.16's `refusal`), `CounterResult` (`value: Int?`, as `JSONValue` holds an integer), `ConnectionSyncResult`, `ReferralReason`, `ReferralResult`, `ProfileImportResult`, `LikeResult`, `ProjectPercent` and `SpaceBundle` (00 §3.7's shape, each list defaulting to empty), every one with a public initializer and `Hashable` where the snippet had `Equatable`; `StoreRefusal` with `LeakRefusal` and `NotLoadedRefusal` beside it (`LEAK_REFUSED` and `NOT_LOADED` are their `message`s, so `LeakRule` names them and keeps no strings of its own). `RecordPatch`, `SessionConflict`, `ToastKind` and `HapticKind` are where 00 puts them; `MilestoneStatus` holds 04's `GoalStatus` and is added with the project actions (unit 3n, K3.5). The words were compared with the JS's own: `LEAK_REFUSED`, `NOT_LOADED`, `droppedWords` and every toast the store words itself (`js-store-outbox-store.json`).
- 2026-11-23, §1.1, §3.1 `StoreCollections.swift` (unit 3i): `ListSlice` (`LIST_SLICE`'s values, in its order, with `collection` and `init?(collection:)` / `init?(nsid:)`) is here, not in `StoreTypes.swift`; `SingletonSlice` gains the same three; `SUBSTRATE_OF` is `TrackerCollection.substrate` (01). `StoreConstants` holds the numbers of §1.1 and `droppedWords`, internal but for `promptMax` (`PROMPT_MAX`, which the JS exports for the setup screen); `CHECKIN_ID_RE`, `ISO_DATE_RE`, `KNOWN_SCHEDULE_KINDS` and `PARENT_URI_FIELDS` are left to the code that reads them (`CheckinSetupNormalize`, `LeakRule`), and the snapshot's key is a file (`StoreFiles.snapshot(did:)`).
- 2026-11-23, §2.4 `retryable` (unit 3i): `retryable(_:online:)` takes `(any Error)?`. An `XRPCError` gives its `code` and `status`, an `HTTPStatusError` its `status`, and any other error (a cancellation, a transport error that is no `XRPCError`) has neither and stays queued, as a JS error with no `status` does; the codes are compared by code unit, as `===` compares them.
- 2026-11-23, §5.1 to §5.4 (unit 3i): ported in `OutboxTests` (§5.1's two key rows, §5.3 cases 1 to 5), `OutboxLogTests` (case 6, with the file in a real folder), `RetryableTests` (§5.2, and 03 §5.3's table) and `LoadJournalTests` (§5.4 and its three "Also" lines). Beside them, the web's own code step by step (`ios/Tools/trackerkit-data/store-outbox.mjs`): outbox.js over an IndexedDB of the exporter's, 99 sequences (each also read back from the log it left); the journal's source run as it is, 98 sequences, compared after every step; `retryable` over 618 rows. A larger run from other seeds, not committed: 2,709 outbox sequences (27,098 steps) and 2,708 journal sequences (30,749 steps), no difference.
- 2026-11-23, §3.6 `StoreSnapshot` (unit 3i, the snapshot): the coding as built. `init(json:did:)` is the reader (`readCache` as `initTrackers` reads it), `json` the writer (all 18 of `persist()`'s keys, a nil slice as `null` as the JS writes a singleton it does not hold; each record `RepoRecord.persisted`, the clock `RunningClock.json` with its four keys), and `Codable` goes through the two as one `JSONValue` (the DID from `decoder.userInfo[.trackerDid]`). `paints` is `trackers != nil`, `knownSlices` the confirmed slices, and `painted` what `initTrackers` paints (an absent list empty, `known` the slice names once each); `timerConflicts` is the store's to work out. The reader keeps what a Swift value can hold of what the JS paints, since only the store writes the file: `trackers` is there whenever the JS's is truthy, so it paints exactly when the JS does (one that is truthy but no list is an empty list); any other slice that is no list (an object for `entriesByTracker`, a list under each key) is nil, and a singleton or the clock that is no object is none; a row that is no object or no record (no rkey and no URI to take one from; no URI and no DID) is left out, and so is a tracker that names no collection (no `substrate` or `kind`, `$type` or URI); an entry with no `uri` and no `space` (a JS optimistic entry) is built in the space of the tracker it is listed under (`inferSpace`); a clock needs `trackerUri` and `startedAt` as text. Written back, a row is the envelope 00 §3.3 gives (`collection` added, `kind` as `substrate`, `cid: null` and keys outside the envelope left out). Three deliberate differences from the JS, each only reachable by a file the store did not write: where the JS's paint throws (`findSessionConflicts` over an entry list that is no list, or a null entry: nothing paints and the error reaches the caller) the port paints what it can read; `known` drops what the JS's `SINGLETON_LOADERS[k]` filter lets through but is no slice (`Object.prototype`'s names such as `toString`, a list holding a slice name); and a slice the JS would hold as it is but no Swift type can (`trackers: {}`) is read as above. Compared with the JS's own paint and `persist()` (`js-store-snapshot.json`, `store-snapshot.mjs`): 211 cached texts (151 awkward, 60 drawn) and the preview account's six snapshots, each written back key for key with only `collection` added; a larger run from other seeds, not committed, of 3,151 texts (2,700 painting, 190 where the JS threw): no difference.
- 2026-11-23, §3.1, §3.6 `SnapshotCache` (unit 3i, the snapshot): as built. `public final class SnapshotCache: Sendable` over `StoreFiles`: `init(files:log:)`, `read(did:)` (nil for no file or one that is not JSON, logged; a snapshot still waiting to be written is the one read, through the same reader, as localStorage gives back what was set), `write(_:did:)` (the first write of a quiet moment asks the writer to write after `writeInterval`, 250 ms; writes meanwhile replace the waiting snapshot, so a burst is one write of the latest, at most one write per interval), `flushNow()` (writes what is waiting on the caller's thread: `persistNow()` is `write` then `flushNow()`) and `forget(did:)` (`resetTrackers({ forgetSnapshot: true })`'s `removeItem`; a waiting write is dropped). Every write and forget takes a stamp from one counter, and an account's file only takes a stamp above the one it holds (under a lock held across the write), so neither a write the writer took before a newer one went to disk nor one taken before a forget lands over it. `actor SnapshotWriter` (internal) is where the debounced writes run; the snapshot is encoded there (`TrackerJSON.encode(.object(json))`), not on the main actor as this section had it, since the value is `Sendable` and the main actor need not pay for it. A file is replaced whole: `snapshots/.writing.tmp` is written and renamed over it (a short name, so it fits beside a snapshot name of 255 bytes; one cache owns a folder). `snapshots/` is made on the first write and excluded from backup on Apple platforms (`#if !os(Linux)`), files take the container's default protection, and no file date or attribute is read (00 §2's privacy row). A write that fails leaves the file as it was and is logged, as the JS ignores a `setItem` that throws; the next write tries again, the folder included. Internal for the tests: `init(files:log:interval:)`, `takeWaiting()` and `write(_:)` (the writer's two halves), `filesWritten`.
- 2026-11-23, §5.21 (unit 3i, the snapshot): ported in `SnapshotTests` (`SnapshotTests+Coding.swift`: the four rows, against the preview fixture and the JS's answers; `SnapshotTests+Cache.swift`: the file, in real time over a folder of each test's own). The first row's `initialize` half (`status ready`, `loadedAt == nil` on the store) is the store's, unit 3k; here the preview snapshot decodes and paints with its ten trackers in order and nothing of a load in it.
- 2026-11-24, §3.5 `Outbox`, `OutboxLog` (unit 3i fixer round 1): a write of two or more changes (`add(_ ops:)`, outbox.js#addOps, one IndexedDB transaction) is one line, `{"batch":[{"put":…},{"del":"…"},…]}`, which replay makes in order, all of it or (when any change in it is not a put or a delete, or it is empty) none. Before, a batch was one line per op in one append, and an append the storage cut short after some whole lines (a full disk), whose undo rewrite also failed, came back in part after a relaunch: a write the store had been told failed (journal forgotten, "Couldn't queue an offline change.") drained later, only part of it (a 3-put batch torn after its first line replayed to one op; the JS gives none). A torn batch is now one unparsable line, skipped whole. A one-change write is still the bare `put` or `del` line, so logs written before read as they did, and compaction still writes one put line per live op. The compaction threshold counts changes, each of a batch's, so a log is compacted when it was before. `OutboxLogTests` tears a batch at every byte (only the batch whole but its line break is read) and after its first op with the undo failing (nothing after a relaunch).
- 2026-11-24, §3.5 `OutboxLogFile`, §3.6 `SnapshotCache` (unit 3i fixer round 1): making a folder and marking it excluded from backup (00 §2's App Group files row, C-18) are two steps (`StoreFolder` in `SnapshotCache.swift`). Before, each folder was marked only by the write that made it, so a folder made before (by an earlier launch or anything else), or one whose mark failed, was never marked; and `SnapshotCache` failed (lost) the write when its mark threw. Now the folder is made when missing and marked whether it was made then or not: by `SnapshotCache` on the first write of a launch (and after a write that failed), by `OutboxLogFile` on its first write and whenever a write makes the folder. A mark that throws is let go (setting it again is harmless) and the next launch sets it again. Both take the mark through an internal initializer, so Linux tests see it called (`exclude:`); the platform's is `StoreFolder.excludeFromBackup`, which marks nothing on Linux. `OutboxLogFile` declares `Sendable` (00 §3 preamble, §6.2): its state is its URL, the mark and a `Mutex`.
- 2026-11-24, §3.6 `SnapshotCache` (unit 3i fixer round 1): the waiting snapshots and the stamps on disk are keyed by the DID's UTF-8, as `StoreFiles.snapshot(did:)` names its file (00 §3.9), not by a Swift `String`, which made `did:web:caf\u{E9}.example` and `did:web:cafe\u{301}.example` one account: one read the other's waiting snapshot, and one's write went into the other's file. `SnapshotTests.Cache` writes both.
- 2026-11-24, §2.13 (2i fixer round 1): `stepCounter`'s `base + delta` saturates at `Int`'s ends. Both are record data (a stored day value, and 05's `OneTapAction.step`, which is `Int.max` for a scaled step past `Int`), and the section's arithmetic ported with `+` would trap where the JS adds doubles.
- 2026-11-24, §1.5, §2.10 `LeakRule` (unit 3j): as built, an enum of the JS's functions: `parentURIFields`, `namesSpace(_:depth:)` over a `JSONValue?` (and `namesSpace(_:)` of a record's value), `canReference(dest:uri:)` with `uri: String?` (the JS takes any value; a nil URI names no space, so it may be stored), `spaceOf(_:)` (`RepoRecord.spaceURI`) and `inferSpace(collection:record:)`. `namesSpace` reads a string held by a container at depth 16 and looks into no container past it (`depth > 16`), as the JS's string test comes before its depth test. The refusal words stay `LeakRefusal.message`, returned as `StoreRefusal.leak(_:)`; the file keeps no copy.
- 2026-11-24, §2.6 `LocalOverlay` (unit 3j): as built: `LocalOverlay.Slices` (the sixteen slices a load sets, each list non-optional, with `subscript(list:)` over `ListSlice` and `subscript(singleton:)` over `SingletonSlice`) and `overlayLocalWrites(_:local:did:)`, which takes `LoadJournal.localWrites(for:queued:)`'s array in the JS `Map`'s order and sorts it by `ts`, stably. One difference: where the JS's URI of a write in a space is null (`buildSpaceRecordUri` refuses an empty part; only an empty `rkey` can be one), the record's URI is the public form, as a `RepoRecord` always has one; its `space` is kept. Compared with the JS over 934 drawn cases (`js-store-pure-overlay.json` holds 65).
- 2026-11-24, §2.8 `resolveClock` (unit 3j): `ClockResolution.resolve(current:read:local:epochMoved:cal:)`, a pure function of `state.runningTimer`, the read (`Read.failed` for `undefined`, `.absent` for `null`, `.found(TimerRef)`), the load's write of `timer/self` and whether the epoch moved, answering `Result { running, handoff: Handoff?, dropSingleton: Bool? }` (nil where the JS answer has no key; `dropsSingleton` reads it as the store's `if`). `cal` is the zone `Date.parse` reads a start with no offset in. `clockFrom` reads a `tracker` that is not a non-empty string as no clock, a `startedAt` that is not a string as `""` (the JS keeps `undefined`; both parse to no date), and a `category` or `note` that is not a non-empty string as none. `sameClock` compares by code unit and calls two missing clocks the same, as the JS does. `settleClock` and `commitClockAt` are the store's (unit 3k).
- 2026-11-24, §2.10 `mergeSpaceData` (unit 3j): `SpaceMerge` holds its pure steps, and the store (unit 3o) does the reading between them: `plan(_ SpaceState)` (`keepHeld` while unknown, `publicOnly`, `read(uris)`), `withHeldSpaceRecords(_:store:)`, `merge(base:bundles:store:streaks:)` and `readsThrew(base:store:streaks:)` (the JS's `catch`, which 00 §3.7's non-throwing `loadSpaceBundle` reaches only if the read is cut short as a whole). `_spaceFailStreak` is `SpaceMerge.FailStreaks { whole, bySpace }`, a value the store keeps for the session and hands in; `Result { slices, partial, reads }`, `partial` false where the JS has no key. `SpaceState` takes `SpaceStore.Status` and `.Reason` and the URIs as plain inputs. Compared with the JS over 271 drawn sequences (`js-store-pure-spaces.json` holds 19). 00 §4.6 names no suite for it: `SpaceMergeTests` is in `LocalOverlayTests.swift`.
- 2026-11-24, §2.11, §3.1 `AutoEntryDiff` (unit 3j; 00 C-9 renamed `ConnectionDiff`, and §3.1, §4 step 5 and §5.20's heading now say so): no spec gave `Derived` and `Op`. As built: `Derived { rkey, date, fields: JSONObject }` (`fields` the keys the source decides: `value` for a connection's day, also `startedAt`, `endedAt`, `choice` for a Health session; the store builds the rest of the record); `Op` is `.delete(rkey:date:)` or `.put(Derived)`; `Mode` is C-9's three. `diff(derived:existing:mode:compareKeys:dayKeyed:)` takes `dayKeyed` (`usesDayRkey`), which C-9's signature lacked and the rule "for day-rkey substrates" needs: then entries are matched by `date`, as the JS's maps are, else by `rkey`. A key whose derived value is a number compares by JS `Number()` (JS parity for `["value"]`), any other as JSON with text by code unit. Beyond the JS: a derived entry whose rkey is a hand-logged entry's is skipped on every substrate (C-9's "only `auto` entries are ever put over"), and a vanished `auto` entry is deleted under its own rkey where the JS deletes the date's deterministic one (the same key for every entry this app writes). `connectionDerived(_:trackerUri:)`, `connectionCompareKeys` and `connectionRecord(_:tracker:connectedDay:)` (§2.9's connected shape, `backfill` before the connected day) are here for unit 3o. §5.20's three diff rows are pure cases in `AutoEntryDiffTests`; its last two (a tracker deleted mid-read, a tracker that is not a number tracker) are the store's checks, unit 3o's. Compared with the JS's queued ops over 1,053 drawn rows (`js-store-pure-connection.json` holds 73).
- 2026-11-24, §3.8 `CheckinDeviceStore` (unit 3j): 00's rename table replaces `Settings` and `Window` with 04's `CheckinDevice` and `CheckinWindow` (C-37), and the block now says so: `settings(for:)` returns a `CheckinDevice` whose `times` is `[]` for none and whose `remind` is never nil, and `setSettings` takes a `CheckinWindow??`. "A separate overload" for `{ start, end }` is `setSettings(_:json:)`, which takes the JS's own argument (a key left out is `undefined`, `null` clears, `remind` read for truthiness, `w.from ?? w.start` per side); the typed one is built on it. No spec declared the reminder sink C-47 and this block name: it is `@MainActor public protocol ReminderSink: AnyObject, Sendable { func forget(did: String) async }` in `CheckinDeviceStore.swift`, standing for pushService.js's `forgetPushAccount` and `dropDeviceSubscription` (the app's `ReminderCenter` removes its pending reminders). `forgetAccount` starts it and `settleSignOut` waits for the latest one through `StoreTimers` (00 §6.4 pitfall 47), never a sleeping `Task`; with no sink there is nothing to wait for. The block gains `init(kv:clock:reminders:)`: the prunes' "local days ago" are `clock.cal.addingDays(-n, to: clock.now())` (`setDate`). Only this store writes its keys, so a settings entry that is not an object and a Later entry that is not a list of strings read as none (the JS carries them along). Compared with the JS over 9,097 steps in London and 3,808 in Santiago (`js-store-device-settings*.json` hold 521 and 222).
- 2026-11-24, §3.8 `ComposeRequests` (unit 3j): `ComposePayload` is 06's `SharePayload` (00's rename table). The handler is read again before each queued payload, so one cleared while the queue is handed over leaves the rest waiting, where the JS calls the `null` it was cleared to and throws. Compared with the JS over 6,646 steps (`js-store-device-compose.json` holds 327).
- 2026-11-24, §2.18, §3.1 `CheckinSetupNormalize` (unit 3j): the file holds `clampText` (over a `JSONValue?` or a `String?`; trim, then code points), `cleanPauses(_:cal:)`, `endPausesAt(_:at:cal:)` (`at` a `Date`, written as `toISOString()`), `normalizeSchedule(_:)` (a `JSONObject`, not 04's `NormalizedSchedule`: a kind this app does not know passes through), `normalizeCheckin(_:now:cal:)`, `cleanCheckinTrackers(_:)`, `namesSpaceTracker(_:)` (`refuseSpaceTrackers`' test; the store toasts `StoreRefusal.checkinSpaceTracker`), `newCheckinId(_:checkins:occurrences:ids:)` (ids compared by code unit, the TID from the `IDSource`) and `reorderBy` twice: check-ins by `id` (the later of two with one id placed, as the JS's `Map` keeps the last) and tracker URIs (`""` passed over, as the JS's falsy key). `dropUndefined` is `RecordPatch.applied(to:)`, so §3.1's line names `namesSpaceTracker` in its place. A timestamp is read as `JSDate.parse` reads it, narrower than V8's. Compared with the JS over 8,612 rows (`js-store-device-setup.json` holds 822).
- 2026-11-24, §3.9 (unit 3b fixer round 1): added **Signed in again** (03 §3.4's new `SignOutCoordinator.signedInAgain()`, which `StoreSignOut` implements as `store.refresh()` and `spaces.refresh()`): a sign-in over the same account is a new page on the web, whose boot resyncs the store and probes spaces again, and the boot here is idempotent per DID, so after a re-sign-in from the prompt nothing drained the outbox the 401s had stopped and spaces not yet known to work stayed `unsupported` from the probe that ran on the dead grant. **Sign-out** says that the session is cleared before `resetAfterSignOut()` and that its store and spaces resets run before its first suspension, which keeps the web's order (resets and `setState` in one turn, then `await settleDeviceSignOut()`).
- 2026-11-24, §3.1 (unit 3j fixer round 1): the `LeakRule.swift` line no longer says it holds the `LEAK_REFUSED` strings; they are `LeakRefusal.message` in `Core/StoreTypes.swift` (00 §3.16, §4.1).
- 2026-11-24, §3.8 `CheckinDeviceStore` (unit 3j fixer round 1): a check-in id is a Swift `String` as a key of `checkins` and `later` and as a member of `letGoSet`, so two ids that differ only in Unicode normalisation (a composed and a decomposed é) are one id here and two in the JS, which keys its maps by code unit. Kept on purpose: the stored settings and Later are JSON objects, and two keys of a `JSONObject` that are canonically equivalent are one key (00 §3.1, 01 §3.12), so maps keyed by code unit would join them again at the next read; and the app mints only `[a-z0-9-]` slugs or TIDs (`newCheckinId`), so only a setup record another client wrote with two such ids can meet it. Everything else the store compares (a Later's tracker URIs, a let-go key, the prefix `forgetCheckin` drops, the DID) goes by code unit.
- 2026-11-24, §2.11 `AutoEntryDiff` (unit 3j fixer round 1): `.health(deletableDays:)` is read as a set of the days' UTF-8 once per diff, so a vanished entry's day is found at once; the diff had looked through every day for each entry (O(entries × days): 3,285 entries over three years took 113 ms in a release build, against 14 ms for the same deletes in `.history`; now 14 ms). The answer is the same.
- 2026-11-24, §2.6 `LocalOverlay` (unit 3j fixer round 1): an entry write no longer filters and sorts its whole list. Each list a write touches is indexed once by `(rkey, space)` (by code unit), a put replaces its key's records and goes after the rest, a delete takes its key out of every list that holds it, and each list a put touched is sorted once at the end. Because the JS's sort is stable and `byEntryTime` a strict weak order, that is the JS's list: the stable sort of what is left, in the order it came in. The record a put replaces is still the first of its key in the list's order at that write (a list can hold one rkey twice): the earlier in the list while no put has sorted it, the first by `byEntryTime` (a tie to the earlier) once one has. A thousand queued puts over a thousand entries took 763 ms in a release build (4.3 s in a debug one), and two thousand over two thousand 3.3 s; now 9 ms and 13 ms. `js-store-pure-overlay-entries.json` (36 drawn cases of entry writes alone, with lists that hold one rkey twice) joins the comparison; 1,244 and 720 drawn cases (20 times each committed set) gave no difference.
- 2026-11-24, §5.20 (unit 3j fixer round 1): the section says where its rows are tested: the first three in `AutoEntryDiffTests`, the last two (a tracker deleted mid-read, a tracker that is not a number tracker) in `TrackerStore+Connections`' tests, unit 3o's, so they are not lost between the units.
- 2026-11-24, §3.4 (unit 3k): as built, the observed state is `public internal(set)` and `noAccount` internal, since the action files are extensions in other files; `init` takes `log: LogSink = .silent` before `haptic`, whose argument is 00 §3.13's `HapticIntent`, and an internal `init(…, timers:)` takes the timers of the flush's debounce (a test's `ManualStoreTimers`). The state every file of the store needs is declared in `TrackerStore.swift`, as an extension cannot hold a stored property: unit 3k declares the core's and the load's (`journal`, `loadSeq`, `appliedLoadSeq`, `retries`, `timerEpoch`, `lastSpaceKey`, `spaceTrackerReads`, `spaceFailStreak`, `lastResyncAt`), and a later unit adds its own there with its line in `reset`, where a `HOOK(<unit>)` comment marks each (`stopping`, `_counterState`, `_syncing`, `_occSeen`, `_confirming`).
- 2026-11-24, §2.4 (unit 3k): one difference from the JS, on §3.7's rule: after a write lands the drain takes the op out of the outbox and then, when the session changed while the write was out (a sign-out), returns; the JS goes on to its journal, its refusals and `setSync({ pending })`, which after a sign-out puts the old account's count on the sync words. A permanent failure whose op the outbox then cannot take out returns with nothing more done, as the JS's drain rejects there.
- 2026-11-24, §3.3, §3.6, §3.7 (unit 3k): `StoreServices` is 00 §3.7's (C-6), declared in `Store/Core/StoreEnvironment.swift`; §3.3's block was the first draft and now says so. The store will read the six substrates through `loadTrackers(did:substrate:)` and put them together as `loadAllTrackers` does, so no requirement takes 03's synchronous `onError`. `initialize` lays the queued ops over the painted snapshot (00 C-43 decided open question 3), with `timerConflicts` worked out from the entries so laid. The flush's 200 ms debounce runs on `StoreTimers`, as the toasts' and the sync words' timers do, and the work the JS starts without waiting (`x().catch(() => {})`: the resync of `initialize` and of a reconnect) is a task the store keeps until it ends, which the tests wait for (`backgroundWork()`, internal).
- 2026-11-24, §5.18, §5.21, §5.23, §5.25 (unit 3k, the core): ported in `DrainLoadTests`: §5.18 rows 1 to 7, §5.21's `initialize` half (with C-43's overlay), §5.23's twelve steps and check-shell's two other cases through the internal `enqueuePut` (unit 3m runs the table again through `createTracker`, `createFolder`, `updateTracker` and `deleteTracker`), and §5.25's core part (no account: nothing queued, written, toasted or stored). Where §5.18 rows 1, 2 and 5 and §5.23 rows 1 and 9 say a load runs, that part is checked with the load (`TrackerStore+Load.swift`, the unit's second half). Beside them, `js-store-core-drain.json` runs trackerStore.js's queue and drain over 47 sequences (427 steps) and the Swift agrees at every step.
- 2026-11-24, §2.5 (unit 3k, the load): the Swift `load()` starts its seventeen reads together, each a task on the main actor, and waits for the entries read first: it is the only read that can fail the load, so a failure ends the load at once, as `Promise.all` rejects at once, and the reads still out run on unused. A failed list read falls back to the store's public records of it as the load began (the JS takes `keep`'s fallback then); a failed tracker substrate to the public trackers of that substrate the store holds when that read fails (the JS `onError`); a failed singleton to the record the store holds when the load lands. The early preferences publish is in the preferences read's own task, before the load takes the same read. `Promise.all`'s other awaits (the space merge, `outbox.getOps`) are synchronous here, so the session and sequence checks after them run with nothing in between.
- 2026-11-24, §4 step 6, §2.10 (unit 3k): the load takes `mergeSpaceData`'s "not known yet" path (`SpaceMerge.withHeldSpaceRecords`), not "unsupported": no probe has answered until the space store's network half lands (unit 3o), and "unsupported" would drop every space record a snapshot painted. `spaceTrackerReads` stays empty, so a clock kept on this device whose tracker is missing is "not loaded yet" unless the space store says its space is gone. Unit 3o adds `SpaceMerge.plan`, the bundles and `SpaceMerge.merge` where `TrackerStore+Load.swift` has a HOOK(3o).
- 2026-11-24, §2.6 (unit 3k): one difference from the JS, from 00 §3.3's rule that every record has its URI. The JS's optimistic entry (`{ rkey, value }`) names no space, so when a load holds a space tracker's entries (`withHeldSpaceRecords`, or a failed entry read in a space) and lays a queued op over them, the overlay's `isIt` does not take the row for the op's record: a queued put of it lists it twice (a double stop with itself, which persists), and a public delete of the same key takes it out. The Swift row (`TrackerStore.entryRow`) has its space-form URI and its `space`, so the put replaces it and a public delete leaves it. `js-store-load-steps.json`'s run drains before a load in that case (a `tick` step of its own), and every other step agrees.
- 2026-11-24, §1.9, §2.8, §3.4 (unit 3k, the clock): `startClock(_:category:note:at:)` and `stopClock(at:)` take 00 §3.17's `at: Date? = nil` (nil is `clock.now()`); `startClock` stops a running clock at the same `at`. Both are synchronous, as `addTimeEntry` is; `stopClock` keeps a `stopping` flag (cleared by `reset`) that refuses a stop made from inside one, which nothing synchronous can do. A stop that keeps the clock (archived, a space tracker not loaded) or lets it go uncommitted (gone, or under a second) answers nil with its toast (`info`, 4 s), as §5.17 row 4 has it; `StoreRefusal`'s three clock cases are its words. `addTimeEntry` on an archived tracker answers `OkResult(ok: false, refusal: .archived)` after its toast. `currentTracker` and `refuseArchived` are internal helpers in `TrackerStore+Time.swift` under `MOVE(3l)` comments (`+Selectors`, `+Entries`). `editTimeEntry` reads a missing end as `new Date(a || b)` does: `null` is 1970, a missing value no date.
- 2026-11-24, §5.24 (unit 3k): the "(new session)" row starts signed out with the account's snapshot forgotten (`reset(forgetSnapshot: true)`): after a load has landed, the account's snapshot paints `ready` at the next sign-in, and a load from `ready` is no retry.
- 2026-11-24, §5.16, §5.17, §5.18, §5.24, §5.25, §5.26 (unit 3k, the load and the clock): ported in `RunningClockStoreTests` (§5.16 #7, #8, #12, §5.17 rows 1 to 7, the clock and time rows of §5.25, and what a load makes of the clock: a queued start, two clocks, a leaked singleton, a handoff of exactly a second, a clock changed mid-load) and `DrainLoadTests+Load.swift` (§5.18 rows 8 to 12, §5.24, §5.26, a late preferences read, the spaces observer, a whole account read). The load parts of §5.18 rows 1, 2 and 5 and §5.23 rows 1 and 9 are checked in `DrainLoadTests`, and `js-store-core-drain.json`'s `loads` at every step. `js-store-load-steps.json` runs trackerStore.js's load, sessions and clock over a PDS in memory (34 sequences, 554 steps; 1,930 sequences and 31,301 steps in a scratch run) and the Swift agrees at every step.
- 2026-11-24, §2.8, §3.4 (unit 3k fixer round 1): `stopClock(at:)` with a given `at` before the running clock's start keeps that clock and answers nil, with nothing committed, queued or said, so `startClock(_:at:)` starts nothing then. The JS has no `at` and always stops now; without the check a replayed stop (00 §3.17) read the negative length as a blip, let a clock another device started later go and deleted the singleton. With no `at` the JS's blip rule stands, a clock started after now included (`RunningClockStoreTests`: `aReplayFromBeforeTheClockStartedKeepsIt`, `withNoMomentAClockAheadOfNowIsABlip`).
- 2026-11-24, §3.6 (unit 3k fixer round 1): C-43's paint covers the clock too. The JS writes its snapshot before it queues an op; the Swift snapshot write waits (250 ms) while the op does not, so a lost write after a stop painted the clock running beside its queued session (a second stop committed it twice), and after a start painted no clock (the next start replaced the queued put, losing the session). A queued `timer/self` op now settles the painted clock through `ClockResolution` with no read, taking only `.running` (`DrainLoadTests.initializeSettlesTheClockAgainstTheQueuedTimerOp`).
- 2026-11-24, §1.3, §3.9 (unit 3k fixer round 1): a resync not waited for (`initialize`, `connectivityChanged`, `foregroundResync`) is the internal `startResync()`, which takes `lastResyncAt` before it starts the task, as the JS's `resync()` sets `_lastResyncAt` before its first `await`; set inside the task, a foreground resync in the same turn as the launch's passed the 30 s floor and started a second load (`DrainLoadTests.aResyncCountsFromTheMomentItStarts`).
- 2026-11-24, §2.4, §1.3 (unit 3k fixer round 1): the drain's rejection reaches the resync, as the JS's does. When a permanent failure's op cannot be taken out of the outbox, `drainOutbox` answers false (the JS's `_drainOutbox`, `flush()` and `resync()` reject at that uncaught `deleteOpIf`), `flush()`'s waiters see it through the internal `drained()`, and `resync` (`refresh` included) returns before its load. The earlier §2.4 line (unit 3k) said only that the drain returns; the Swift resync then still loaded, and at launch put the store `ready` where the JS stays `loading` (`DrainLoadTests`: `aResyncStopsWhenItsDrainCannotTakeOutARefusedWrite`, `aRefreshStopsWhenItsDrainCannotTakeOutARefusedWrite`, from the differential tester's A13 and A1, whose JS answers they hold).
- 2026-11-24, §3.4 (unit 3l, the entry actions): 00 §3.17's time parameters are in the block: `tapToggle(_:entries:note:date:at:)`, `untapToggle(_:entries:date:)` and `addListEntry(…, images:, at:)`, nil being `clock.now()`. A toggle's `at` picks its day (when `date` is nil) and stamps the logged entry's `createdAt` (through the internal `writeNumber`, as `logNumber` with that moment); `logNumber` itself keeps only `date:`, as 00 lists it. `cancelGameSession` has its own line (it is `deleteGameSession`). Record numbers are `Int` (00 §5's rename table): `logNumber(value:)`, `editDay(value:)`, `stepCounter(delta:)`.
- 2026-11-24, §2.13, §3.4 (unit 3l): the Swift store keeps no counter accumulator. Every entry action is synchronous, so each tap of `stepCounter` reads the day from the state, which already holds the tap before, and `max(0, base + delta)` (saturating at `Int`'s ends) is written at once in the one coalesced op; nothing outlives the call, so `clearDay` and `reset` have no accumulator to clear. `logNumber`'s `op: .add` sums in `Int` the same way: a stored day value that is not a whole number (none the lexicon allows) is cut to one first, where the JS adds the double.
- 2026-11-24, §2.25 (unit 3l): added #22, `String(null)` in `editDay`'s note and `editListEntry`'s title. The JS reads both with `String(x).trim()`, so a `null` is written as the text `null`; the port keeps it (`.some(nil)` of the `String??` parameter is that `null`) and the differential fixture checks it.
- 2026-11-24, §3.1 `GameScoring` (unit 3l): as built, a public enum of trackerStore.js's helpers: `scoringScale`, `isCricket`, `resultMode`, `normalizeRound`, `withGameTotal`, `scoredResult`, `stampResult(_:_:explicit:)` and `withRounds(_:current:rounds:)`. `scoringScale` and `resultMode` are 04's `GameModel.scoreScale` and `GameModel.resultModeOf` (game.js's copies read the same keys the same way). The game actions read the match through `currentSession` and write it through `putGameSession`, whose row is built by `entryRow(rkey:record:)` (the space-form URI where the tracker is in a space, no CID), as the JS's `{ rkey, value }` drops the loaded URI and CID.
- 2026-11-24, §5.16, §5.25 (unit 3l): ported in `EntryWriterTests` (#1 to #6 and #9 to #11, the entry rows of §5.25 with check-shell's signed-out calls for every logging, counter, toggle, list, dataset, game, restore and visibility action, 01 correction 10, 00 §3.17's `date:` and `at:`, and `GameScoring`'s cases) and step by step beside the JS (`EntryWriterTests+JS.swift`, `js-store-entries-steps.json` from `store-entries.mjs`: 36 sequences, 361 steps; a scratch run of 612 sequences and 6,208 steps also matched). The connected refusals call `Connections.logsItself(_:device: nil)` (00 C-8) until unit 3p hands the store this device's Health state.
- 2026-11-24, §3.4 selectors (unit 3l, builder 2): `challengeSelfProgress(_:)` answers `GoalStatus?` (06's `Challenge.progress`, read at `clock.now()` with a `GoalEngine` in the clock's calendar); no `ChallengeProgress` type exists. `checkinList` and `checkin(byId:)` give `CheckinDef` (00 §5's rule: the lens where one exists). `checkinsPaused()` reads the store's clock, beside `checkinsPaused(now:)`, as `isLocalClock()` does. `blockedDids` keeps string subjects only: the JS keeps every truthy one, but every reader of the list (`loadBlockExclusion`, `useChallengeBlocks`, the notifications read) puts it in a set compared with DIDs, which no other value equals. `foldersContaining` reads a `members` that is a string as `String.includes` does, and one that is truthy and neither a list nor a string (the JS throws) as holding nothing. `currentTracker` moved here from `TrackerStore+Time.swift`.
- 2026-11-24, §3.1 `MilestoneOps` (unit 3l, builder 2): as built, a public enum over a project's raw `milestones` list: `stripLinkedDone(_:)` (the same mapper as `RecordBuilders.stripLinkedDone`), `keepReachableLinks(_:space:)`, and the steps each move hands `putProject`: `move(_:id:by:)`, `move(_:id:to:)` and `reorder(_:orderedIds:)`, nil when the JS writes nothing. A step that is no object is written as the JS spread makes it (`{ ...m, order: k }`), and a `null` the JS reads `id` of (where it throws) makes the move answer nil. A move by 0 still writes the steps with `order` rewritten, as the JS does. The store's milestone actions that call these are unit 3n's.
- 2026-11-24, §5.8 (unit 3l, builder 2): ported in `MilestoneOpsTests` (the two filters, the moves on `[A order 2, B order 0, C order 1]`, the three `stepsInOrder` rows, and check-timeprojgame.mjs's "the store moves the steps the page draws"), and beside the JS over `js-store-entries-milestones.json` (`store-entries.mjs` lifts `stripLinkedDone`, `keepReachableLinks`, `canReference` and the three moves out of trackerStore.js's text: 253 cases). The `projectPercent` row is the store's `projectPercent` over `projectMilestoneStatus`, unit 3n's, and is ported there.
- 2026-11-24, §3.4, §3.1 `GameScoring` (unit 3l fixer round 1): 00 §5's enum and lens rows and C-7 applied to the entry writers, which had kept the JS's strings and raw objects: `setEntryVisibility(visibility: TrackerVisibility)`; `endGameSession`, `setGameResult` and `logGameSession` take `result: GameResult?`, and `GameScoring.stampResult(explicit: GameResult?)`; `addGameRound`/`editGameRound(round: GameRound)`, `logGameSession(rounds: [GameRound])` and `GameScoring.normalizeRound(GameRound?) -> GameRound`; `addRow(fields: [FieldValue])`, `editRow(fields: [FieldValue]?)`; `images: [EntryImage]?` on `addListEntry`, `editListEntry` and `addRow`; `applyPreset(preset: Preset?)`. Each is written as the object it holds, read with the JS's filters (a cell or a step whose `key` is missing or `null` is still dropped). The JS's other words become inputs no caller can pass: a visibility word that is not `public` (the JS's `unlisted`; a caller with a word maps it so) and a result word that is none of the three (the JS's `endGameSession` then stamps nothing, and its callers pass `result || undefined` from the three); `setGameResult`'s nil clears, as the JS does for any other word.
- 2026-11-24, §2.25 #22 (unit 3l fixer round 1): reversed. `editDay(note:)` and `editListEntry(title:)` read `.some(nil)` as empty (clear), as `editTimeEntry`, `editRow` and `editListEntry(text:choice:)` do: an ordinary `String?` that is nil is promoted to `.some(nil)`, and the port wrote the text `null` on the PDS for it. No JS caller passes `null` to either (`useCheckinFlow.js`'s `pendingNote` gives a string or `undefined`; LogSheet and `trackerPageLog.js` pass `typed`, `typed || undefined` or the title's text). `store-entries.mjs` runs the JS with `''` where a step says `null` for those two.
- 2026-11-24, §1.8 `tapToggle` (unit 3l fixer round 1): the day's value is the raw `value` of the last entry on the day in `entries` (`valuesByDate`, the date read as an object key: `String(date)`), and `(v || 0) >= 1` is the JS's comparison (`jsOrder`), so a value no writer stores (`"1"`, `true`, `[1]`) reads as done and the tap clears the day, even on an archived tracker (clearDay has no archived check); it had read the value as a number only (04 §6 question 6, accepted for the metric readers, not for this write), and logged 1 there. 04's readers still show such a day as not done.
- 2026-11-24, §1.16 `foldersContaining`, §2.9 `deleteGameRound` (unit 3l fixer round 1): a folder whose `members` is `""` holds nothing (`"" || []`), even `""`; `deleteGameRound`'s `{ ...r, index: i }` spreads a round that is a string or a list as the JS does (`PostService.spread`, as `MilestoneOps` does for `{ ...m, order: k }`), where it had written `{ index }` alone. `store-entries.mjs` gains a step spelling of a whole entry for `restoreEntry` (a record no writer makes) and two sequences over such records.
