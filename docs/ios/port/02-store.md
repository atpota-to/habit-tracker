# 02 · The store (`src/state/`) port spec

Scope: everything under `src/state/`:

| JS file | Lines | What it is |
|---|---|---|
| `src/state/trackerStore.js` | 4261 | The optimistic, offline-first store: all records of the signed-in account, every mutation, load/flush lifecycle, refused writes, connected-tracker sync, auto-share, the running clock, singletons, check-ins and occurrences |
| `src/state/outbox.js` | 107 | Durable write queue (IndexedDB `tracker-outbox-v2`), keyed `did::collection::rkey` (+ space) |
| `src/state/syncStore.js` | 55 | `{ online, pending, syncing, waited }` for the sync words; owns the online flag, signed in or out |
| `src/state/spaceStore.js` | 390 | atproto Spaces capability + membership (one-directional, trackerStore imports it) |
| `src/state/checkinDevice.js` | 338 | Device-local check-in settings (times, window, remind), Later, Let go, keyboard-shortcut flag |
| `src/state/shareStore.js` | 63 | Device-local auto-share bookkeeping (cadence counters, first-post flag, milestone latches) |
| `src/state/toastStore.js` | 83 | Toast queue; per-toast clocks that hold while focused or pointed at |
| `src/state/celebrationStore.js` | 93 | One pending celebration + nested holds + retraction |
| `src/state/loadErrorStore.js` | 41 | Counts the screens drawing their own "didn’t load" card, so the app-wide toast stands aside |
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
   still queued. Any other error is *permanent*: the op is dropped; the puts a
   pass drops are said once, with their count ("A change couldn’t be saved and
   was reverted." / "2 changes couldn’t be saved and were reverted."), a
   dropped tracker put is remembered as *refused* (`state.refused`) so its page
   can say it wasn't saved, and the pass triggers a reload. A public `put` whose
   record names a space URI anywhere is dropped unsent (the leak backstop).
5. **`resync()` = `await flush()` then `await load()`** (order matters). `load()`
   reads every collection in parallel; a failed read keeps what the store had for
   that collection (a *partial* load); a failed entries read fails the whole load.
   Local writes that were still queued, or flushed after the load began, are laid
   back over the result (journal + overlay) so a load can never erase a write
   made while it was in flight.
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
10. **No account, no write**: with no DID bound (signed out, a visitor on a
    public page; I-3) every mutation a screen can reach refuses before its
    optimistic change: no state change, no outbox op, no toast (§1.3
    `noAccount`). The page hides its controls too; this is the backstop.

---

## 1. Inventory

### 1.1 `trackerStore.js` module-level private state

| JS name | Type / initial | Purpose |
|---|---|---|
| `agent` | `null` | The XRPC agent (`oauthClient.agent`, BFF-proxied) |
| `did` | `null` | Signed-in DID |
| `myHandle` | `null` | Signed-in handle (share text, referral `ref`) |
| `loadedFor` | `null` | DID the store was initialised for (idempotence) |
| `_listenersAttached` | `false` | the window `online` listener (resync, signed in only) attached once per page; the online flag itself is `syncStore`'s (§1.17) |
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
| `retries` | `0` | Loads in flight that started from `status: 'error'`; `state.retrying` is true while it is above 0 (§2.5) |
| `_dropped` | `{ id: 0, count: 0, uris: [] }` | The dropped-write toast now up: its toast id, the count it says, the refused tracker URIs it counts (§2.4) |
| `_refused` | `Map<opKey, trackerUri>` | Tracker puts the drain dropped for good this session; `state.refused` is its de-duplicated values |
| `_deletedTrackers` | `Set<trackerUri>` | Trackers deleted this session: a refusal of one stands for nothing (tracker rkeys are TIDs, never reused) |
| `_claimed` | `Set<trackerUri>` | Refusals a screen has claimed: the drain leaves them out of the dropped-write toast |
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
const TRACKER_RECORD_COLLECTIONS = new Set(svc.TRACKER_SUBSTRATES.map((s) => svc.TRACKER_COLLECTIONS[s]))  // the six tracker NSIDs
const noAccount = () => !did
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
| `status` | `'idle'\|'loading'\|'ready'\|'error'` | `ready` from a snapshot paint OR a landed load. A load that starts from `'error'` keeps `'error'` until it lands (`retrying` says it is running), so the gate never swaps the app back to the boot screen (§2.5) |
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
| `error` | `string \| null` | message of a failed first load |
| `retrying` | `bool` | true while any load that started from `'error'` is in flight (Try again, the reconnect and foreground resyncs); false otherwise |
| `refused` | `string[]` | at:// URIs of trackers whose put the server refused for good this session (§2.4); a new array whenever it changes; cleared on reset |

Consumers: `utils/onboarding.js#needsOnboarding` requires `status==='ready' &&
loadedAt && online`; `app/gate.js#awaitingFirstLoad` holds an empty snapshot until
`loadedAt || settledAt`; `app/gate.js#bootChrome` draws the shell around the boot
screen once `preferences.value.onboardedAt` is set, which a load from `'loading'`
publishes as soon as its preferences read lands (§2.5);
`app/effects/LoadErrorPrompt.jsx` toasts the failed first load only while
`status === 'error' && !retrying` and no screen draws its own card (§1.17
`loadErrorStore`); `hooks/useLoadRetry.js` shows Try again busy while
`retrying`; `screens/shared/MissingRecord.jsx` and the tracker page and its
settings say "This tracker wasn’t saved" for a URI in `refused` and claim it
(`useClaimRefused`). Many screens treat `settledAt` as "the PDS has answered".

### 1.3 Lifecycle and sync

| JS | Signature | Behaviour |
|---|---|---|
| `initTrackers` | `(agent, did, handle)` | No-op without agent/did. If `loadedFor` is another DID → `resetTrackers()`. Sets agent/did/handle (handle only if truthy). If `loadedFor === did` → return. `loadedFor = did`; `initCheckinDevice(did)`. Snapshot: if `cached && cached.trackers` (an empty array is truthy) → `known` = cached `known` filtered to the five singleton slice names; set `status: 'ready'`, every cached slice (missing arrays → `[]`, missing singletons/clock → `null`), `timerConflicts = findSessionConflicts(cached.entriesByTracker or {})`, `loadedAt: null, settledAt: null, error: null`. No snapshot → `set({ ...INITIAL_STATE, status: 'loading' })`. Attach connectivity listeners once. `outbox.countOps(did).then(n => setSync({ pending: n, online: isOnline() }))`. `resync()` (not awaited) |
| `resetTrackers` | `({ forgetSnapshot = false } = {})` | If `forgetSnapshot && did`: remove the snapshot, `forgetCheckinDeviceAccount(did)`. `sessionGen++`; clear agent/did/handle/loadedFor/stopping; clear flush timer + `_flushP`; clear `_counterState`, `_syncing`, `journal`, `activeLoads`; `_lastSpaceKey=null`; `_lastResyncAt=0`; `known=new Set()`; `_occSeen.clear()`; `_confirming.clear()`; `_spaceTrackerReads=new Map()`; `_spaceFailStreak=new Map()`; `_refused.clear()`; `_claimed.clear()`; `_deletedTrackers.clear()`; `_dropped = { id: 0, count: 0, uris: [] }` (a dropped-write toast still up is not dismissed); `retries = 0`; `initCheckinDevice(null)`; `set({...INITIAL_STATE})` (so `retrying: false, refused: []`); `setSync({pending:0, syncing:false})` (which also clears `waited`). The outbox is KEPT (keyed by DID; drains next sign-in) |
| `attachConnectivityListeners` | private | `online` → `if (agent && did) resync()`. Nothing on `offline`. `syncStore` flips `online` itself from module load, signed in or out, and its listener was added first, so the flag is already true when this runs (§1.17) |
| `resync` | `async ()` (private; exported as `refresh`) | `_lastResyncAt = Date.now(); await flush(); await load()` |
| `startForegroundResync` | `({ minIntervalMs = 30000 } = {}) → stop()` | On `visibilitychange` to visible (or `pageshow` with `persisted`): if agent && did && online && `Date.now() - _lastResyncAt >= minIntervalMs` → `resync()` |
| `useForegroundResync` | hook | mounts the above once |
| `load` | `async ()` | §2.5 |
| `flush` | `() → Promise` | No agent/did → resolved. Re-entrant: returns the in-flight `_flushP` (callers awaiting it really wait). Else `_flushP = _drainOutbox().finally(clear if same)` |
| `scheduleFlush` | private | If a timer is pending, nothing; else `setTimeout(flush, 200)` |
| `_drainOutbox` | private async | §2.4 |
| `bumpPending` | private | `setSync({pending: await countOps(did)})`, on error `setSync({pending: getSync().pending})` |
| `newOpId` | private | `${Date.now().toString(36)}-${(++_opSeq).toString(36)}-${Math.random().toString(36).slice(2, 8)}` |
| `noAccount` | private `() → bool` | `!did`: no account bound (signed out, or `initTrackers` never ran). See "No account" below |
| `enqueue` | `async (op)` | No `op.did` → return (signed out; a backstop behind `noAccount`). Assign id. `journalWrite(op)` BEFORE the first await. `await outbox.addOp(op)`; on failure `journalForget(op)`, toast `'Couldn’t queue an offline change.'` (`'error'`), return. `await bumpPending(); scheduleFlush()` |
| `enqueuePut` | `(collection, rkey, record, space = null)` | `dest = space \|\| inferSpace(collection, record)`; op `{ key: opKey(did, collection, rkey, dest), did, type:'put', collection, rkey, record, space: dest, ts: Date.now() }` |
| `enqueueDelete` | `(collection, rkey, space = null)` | op `{ key: opKey(did, collection, rkey, space), did, type:'delete', collection, rkey, space, ts }` (no inference) |
| `enqueueDeletes` | `async (collection, rkeys, space = null)` | Empty or no did → return. Builds all ops (ids now), journals all, ONE `outbox.addOps(ops)`; failure → forget all + same toast. Then `bumpPending`, `scheduleFlush` |
| `persist` | private | No did → nothing. `localStorage[tracker-cache-v2-<did>] = JSON.stringify({trackers, entriesByTracker, folders, challenges, participations, follows, likes, blocks, dashboards, widgets, preferences, progress, referral, profile, runningTimer, checkins, checkinRecords, known: [...known]})`; errors swallowed (`retrying` and `refused` are never stored) |
| `readCache` | private | parse or null |
| `sayDropped` | private `(n, uris = [])` | §2.4: `n == 0` → nothing; else one dropped-write toast for the running count |
| `opUri` | private `(op) → uri` | `op.space ? buildSpaceRecordUri(op.space, op.did, op.collection, op.rkey) : buildAtUri(op.did, op.collection, op.rkey)` |
| `noteRefused` | private `(op) → uri \| null` | not a put, or not to a `TRACKER_RECORD_COLLECTIONS` NSID → `null`; `uri = opUri(op)`; none, or `_deletedTrackers.has(uri)` → `null`; `_refused.set(op.key, uri)`; `_claimed.delete(uri)`; `set({ refused: [...new Set(_refused.values())] })`; return `uri` |
| `clearRefused` | private `(op)` | the drain wrote a put: `uri = _refused.get(op.key)`; none → return; delete the key; `_claimed.delete(uri)`; set `refused` as above |
| `forgetRefused` | private `(uri)` | `deleteTracker` ran: `_deletedTrackers.add(uri)`; drop every `_refused` key whose value is `uri`; none → return; `_claimed.delete(uri)`; set `refused` |
| `wasRefused` | `(uri) → bool` | `!!uri && state.refused.includes(uri)` |
| `claimRefused` | `(uri) → bool` | A screen that says itself this tracker wasn't saved. Not refused → `false`. `_claimed.add(uri)`. `uri` not among `_dropped.uris` → `true`. Else remove that one URI from `_dropped.uris`, `count = _dropped.count - 1`; the toast no longer up (`!toastShowing(_dropped.id)`) → `_dropped = { id: 0, count: 0, uris: [] }`, `true`; else `dismissToast(_dropped.id)` and, if `count > 0`, push a fresh `droppedWords(count)` toast (`'error'`, a new id and full ttl) with the remaining uris, else reset `_dropped`; `true` |
| `useClaimRefused` | hook `(uri, active = true)` | re-runs `claimRefused(uri)` whenever `active`, `uri` or `state.refused` changes, while `active` (a new refusal of the same uri needs a new claim) |

**No account (`noAccount`).** Every mutation a page can reach asks `noAccount()`
first, BEFORE its optimistic `set()`, and returns what its callers already take
for a refusal: no state change, no `persist`, no outbox op, no haptic, no toast.
`enqueue` alone would drop the op (no DID) but leave a follow, a like, a reply
or a log on screen under an `at://null/…` uri. The 49 guards (48 exports and the
private `putProject`), by return value:

| Returns | Mutations |
|---|---|
| `{ ok: false }` | `logNumber`, `editDay`, `addTimeEntry`, `editTimeEntry`, `restoreClock`, `addListEntry`, `editListEntry`, `addRow`, `editRow`, `startGameSession`, `logGameSession`, `setEntryVisibility`, `likeSubject`; resolved `{ ok: false }` from `tapToggle`, `stepCounter`, `toggleMilestone` and `putProject` (every other milestone action writes through it, after its own early returns: `addLinkedMilestone` and `relinkMilestone` check the link first) |
| `null` | `startClock`, `createTracker`, `createFolder`, `createChallenge`, `joinChallenge`, `joinChallengeByClone`, `postComment`, `createDashboard`, `createWidget`, `updateWidget` |
| `[]` | `seedOnboarding` |
| nothing (`undefined`) | `clearDay`, `deleteTimeEntry`, `deleteListEntry`, `deleteRow`, `deleteGameSession` (= `cancelGameSession`), `restoreEntry`, `updateTracker`, `deleteTracker`, `updateFolder`, `deleteFolder`, `updateChallenge`, `deleteChallenge`, `leaveChallenge`, `followUser`, `unfollowUser`, `unlikeSubject`, `blockUser`, `unblockUser`, `updateDashboard`, `deleteDashboard`, `deleteWidget` |

The rest refuse without their own guard: they delegate to a guarded writer
(`applyPreset` → `logNumber`, `untapToggle` → `clearDay`, `copyTracker` →
`createTracker`, `setGoal`/`clearGoal`/`toggleArchive`/`setVisibility`/
`setTrackerPrompt`/`setTrackerEngagement`/`saveShareConfig`/connections →
`updateTracker`, `toggleFolderMember` → `updateFolder`, `reorderWidgets` →
`updateDashboard`), already return on `!did` (`savePreferences`, `saveProfile`
→ `{ ok: false }`, `saveProgress`, `createCheckin` → `null`, `startOccurrence`
→ `null`, `recordReferral` → `{ ok: false, reason: 'signedOut' }`), or need a
record only a signed-in store holds (`stopClock` → `null` and `cancelClock` with
no clock running; the game round edits, `endGameSession`, `setGameResult`,
`setGameOpponent` with no session in state, and the other occurrence actions
with no occurrence in state → `{ ok: false }`). The check-in setup writers other than
`createCheckin` (`saveCheckins`, `updateCheckin`, `deleteCheckin`, the reorders
and moves, `toggleCheckinTracker`, `setCheckinPaused`, `pauseCheckins`,
`resumeCheckins`) and `saveQuickLog`/`setQuickLogMode` refuse through
`singletonReady`, which with no account toasts `NOT_LOADED.checkins` /
`NOT_LOADED.preferences`; no public page reaches them (Swift: §3.4).
`check-shell.mjs` group "trackerStore · signed out, every mutation refuses
(P6.19)" asserts the guarded ones a page can reach against an untouched store:
the exact return, the state object unchanged, no outbox op, no toast, the store
still `idle`.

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
`record.tracker`. Every delete passes `spaceOf(tracker)` explicitly. Every
writer below refuses with no account (§1.3 "No account"): most ask
`noAccount()` first, before the guards in their row; `applyPreset` and
`untapToggle` refuse through the writer they call, and the game round edits,
`endGameSession`, `setGameResult` and `setGameOpponent` find no session in
state.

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

`startClock` and `restoreClock` refuse with no account (§1.3); the other clock
actions do nothing without a running clock.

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

`toggleMilestone` and `putProject` refuse with no account (§1.3), so every
milestone write does.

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

`createTracker` (→ `null`), `updateTracker` and `deleteTracker` refuse with no
account (§1.3); every other row here writes through one of them.

| Export | Signature | Behaviour |
|---|---|---|
| `createTracker` | `async (substrate, fields, opts = { space? }) → tracker \| null` (null: no account) | §2.15 |
| `copyTracker` | `async (substrate, record, source, opts = { visibility?, space? }) → tracker \| null` | §2.15 |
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

Every create, update, delete, join, leave, comment, follow, like and block
here refuses with no account (§1.3) before its other guards; the `setDefault*`
and `setShowStreak` rows refuse through `savePreferences`.

| Export | Signature | Behaviour |
|---|---|---|
| `reachableMembers` | private `(members, space)` | keep string members `canReference(space, u)`; any dropped → toast `LEAK_REFUSED.folder` (`'error'`) |
| `createFolder` | `async (fields = {}) → folder \| null` | public repo always. `record = { $type: folder, visibility: 'unlisted', members: [], ...fields, createdAt: t0, updatedAt: t0 }`; `members = reachableMembers(record.members, null)`; row `{ uri: at://did/folder/rkey, cid: null, rkey, value }` prepended; put |
| `updateFolder` | `async (folder, fields = {})` | `record = { ...cur.value, ...fields, $type, updatedAt }`; if `'members' in fields` → reachableMembers(space of cur); replace; put with `spaceOf(cur)` |
| `toggleFolderMember` | `(folder, memberUri)` | add or remove; `updateFolder(cur, { members })` |
| `deleteFolder` | `async (folder)` | filter; delete with `spaceOf(folder)` |
| `createChallenge` | `async (fields = {}, opts = { space? }) → challenge \| null` | `record = reachableTemplate({ $type, visibility: 'public', ...fields, createdAt, updatedAt }, space)`; space → `visibility = 'unlisted'`; uri space-form or public; prepend; put with space |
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
| `createDashboard` | `async (fields = {}) → dashboard \| null` | `{ $type, visibility: 'unlisted', widgets: [], ...fields, createdAt, updatedAt }`; prepend; put |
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
| `seedOnboarding` | `async (items = [], groups = []) → tracker[]` | no account → `[]` (§1.3); §2.20 |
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
| `ownBlockRead()` (`hooks/useOwnRecords.js`, beside `ownRecordsNow()`) | `{ blockedDids: blockedDids(), localOutgoing: ownRecordsNow() === 'known' }`, where `ownRecordsNow()` = `ownRecordsState(getTrackerState(), getSync().online)` (05 §2.5.8): what every AppView read that leaves blocked accounts out takes (03 §2.8.7, blocks fail closed). Until the store's list is the whole of your blocks, the AppView's rows of who you blocked count too |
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
| `wasRefused(uri)` | `!!uri && state.refused.includes(uri)` (§1.3) |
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

**`syncStore.js`**: state `{ online: navigator.onLine (true when unknown), pending: 0, syncing: false, waited: false }`; `export const WAIT_MS = 3000`; `getSync()`; `useSync()`. `setSync(patch)`: `next = { ...state, ...patch }`; `busy = (Number(next.pending) || 0) > 0 || !!next.syncing`; not busy → clear the wait timer and `next.waited = false`; busy, not yet `waited` and no timer → start one that after `WAIT_MS` clears itself and calls `setSync({ waited: true })`; then `state = next` and notify. So `waited` is true once changes have waited (or a flush has run) for 3 s without a break, and clears the moment nothing is pending; the sync words read it (`app/SyncStatus.jsx`, 11) so a write that lands in a moment draws nothing. At module load (with a `window`) it adds its own `online` → `setSync({ online: true })` and `offline` → `setSync({ online: false })` listeners, signed in or out (a public page has no tracker store), ahead of the tracker store's resync listener (§1.3).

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

**`toastStore.js`**: `pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {}) → id` (ids from 1); `dismissToast(id)`; `holdToast(id, held)`; `toastShowing(id) → bool`; `useToasts()`; `export const ACTION_TTL = 8000`. `type`: `'info' | 'success' | 'error'`; `action`: `{ label, onAction }`. A toast's life is `ttl && action ? Math.max(ttl, ACTION_TTL) : ttl`: one with an action (Undo, See it) is up at least 8 s, and a falsy `ttl` (0) has no timer and stays until dismissed (a toast that stands for a state). Each timed toast has a clock `{ left, since, timer, held }` in a private `Map`: `run(id)` (no clock, a timer already set, or held → nothing) stamps `since = Date.now()` and sets `setTimeout(dismissToast(id), left)`. `holdToast(id, held)`: no clock, or `held` unchanged → nothing; held with a timer → clear it, `left = max(0, left - (now - since))`; let go → `run(id)`, so it runs on with what it had left (focus or the pointer inside the toast holds it, `app/effects/Toaster.jsx`; WCAG 2.2.1). `dismissToast` clears the clock and removes the toast. `toastShowing(id)`: the toast is still in the list. The view side (10 §9.7) draws them in one region named "Messages" (the bell and the Notifications page already say "Notifications"), holds a toast while VoiceOver or keyboard focus is inside it, and gives a timed toast with an action the 8 s floor.

**`celebrationStore.js`**: state `{ pending: null | { ...payload, id }, held: false, retracted: null }`; `celebrate(payload) → id` (id = ++seq; while held → stored in `deferred`, replacing any earlier deferred); `retractCelebration(id)`: `id == null` → nothing; the deferred one → `deferred = null` (no emit); the pending one → `pending: null`; else (already said and cleared) → `retracted: id`, which tells `app/effects/Celebration.jsx` to take that toast down if it is the one it showed; `clearCelebration()`; `holdCelebrations() → release` (nested counter; first hold sets `held`; release idempotent; last release → `held: false, pending: deferred || state.pending`, deferred cleared); `getCelebration()` (the state outside React); `useCelebration()`, `useCelebrationsHeld()`. A completion taken back while its toast is up (an undo, or a write the server refused and the store reverted: `app/effects/GoalWatcher.jsx`) retracts it.

**`loadErrorStore.js`** (new): a module counter `cards`. `useLoadErrorCard(active = true)`: while `active`, `cards += 1` (on effect) and `cards = max(0, cards - 1)` (on cleanup), each notifying. `useLoadErrorCardShown() → cards > 0`. A screen that draws its own "didn’t load" card for the failed first load (through `hooks/useLoadRetry.js`, which counts while the card is up or its read runs again (`shown || busy`): Home, the check-in and its summary, the check-ins and a check-in's setup, the log sheet, You, Settings' rows, Blocked, Achievements, Agent access; directly: Trackers, the board, a tracker's page and settings, a challenge, Groups' own-records state) counts itself while the card is up, and `app/effects/LoadErrorPrompt.jsx` holds its app-wide toast back meanwhile (one fact, one place); the card then announces itself.

**`notificationStore.js`**: state `{ items: [], lastSeen: 0, loading: false, failed: false }`; key `tracker-notif-seen-<did>` (stringified ms).

| Export | Behaviour |
|---|---|
| `tsOf(n)` | `new Date(n?.indexed_at \|\| n?.created_at \|\| 0).getTime()` |
| `initNotifications(did)` | falsy or same → no-op; set `_did`, `lastSeen = readSeen(did)`; `refreshNotifications()` |
| `refreshNotifications()` | no did → return; offline → `failed: true`, return (items kept); `loading: true`; `res = await loadNotificationsResult(did, 50, blockedDids())` (the service's own default adds `localOutgoing: ownRecordsNow() === 'known'`, so the read is `ownBlockRead()`); DID changed → drop; ok → `{ items, loading: false, failed: false }`, else `{ loading: false, failed: true }` (items kept) |
| `markAllRead()` | no DID bound → no-op; `newest = items.reduce((m, n) => Math.max(m, tsOf(n)), lastSeen)`; write; set |
| `unreadCount(items, lastSeen)` | count `tsOf(n) > lastSeen` |
| `useNotifications()` | hook: the whole `{ items, lastSeen, loading, failed }` state (Swift: the observed properties) |

**`onboardingStore.js`**: `{ open: false }`; `openOnboarding()`, `closeOnboarding()`, `useOnboarding()`.

**`uiStore.js`**: `openBskyCompose(payload = {})` → handler present: call it; else queue (cap `MAX_QUEUED = 5`, oldest dropped). `setBskyComposeHandler(fn)` → set (non-function → null); when set, drain the queue in order. `pendingBskyCompose()` → queue length. Payload: `{ kind: 'log' | 'challenge' | 'invite', message, mentions?: [{ did, handle }], embed?, link?, ogImageUrl?, trackerUri?, firstRun?, subject?, visibility? }`.

**`router.js`**: `setNavigator(fn)`, `getNavigator()`, `setLocation(loc)`, `getLocation()`. Swift: not ported into TrackerKit (app-target router, §3.9).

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
dropped = []                                     // one per dropped put: its refused tracker uri, else null
settle():                                        // what this pass threw away, then the reload
  said = dropped.filter(uri => !uri || !_claimed.has(uri))      // less what a screen claimed meanwhile
  sayDropped(said.length, said.filter(Boolean))
  if leaked: pushToast('A change that would have made private space data public wasn’t saved.', 'error')
  if reload: load()                              // not resync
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
    if op.type == 'put': clearRefused(op)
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

The dropped-write toast (`sayDropped(n, uris)`, said once however many ops it
was):

```
if n == 0: return
up = _dropped.id != 0 && toastShowing(_dropped.id)
count = (up ? _dropped.count : 0) + n
if up: dismissToast(_dropped.id)
_dropped = { id: pushToast(droppedWords(count), 'error'), count, uris: [...(up ? _dropped.uris : []), ...uris] }
```

So a pass that drops more while the last pass's toast is still up replaces it
with the running sum (a new toast id, a fresh 3.5 s). Order on the way out:
`setSync` first, then the dropped toast, the leak toast, then `load()`; on a
retryable stop `settle()` runs too, so what the pass already dropped is said
and reloaded even though the rest stays queued.

Refused writes: a dropped put to one of the six tracker collections is noted
(`noteRefused`: `state.refused` gains the tracker's URI), since the reload then
takes a new tracker away and its page should say it wasn't saved rather than
that it may be gone. A later put of that record that the drain writes clears it
(`clearRefused`), deleting the tracker forgets it (`deleteTracker` →
`forgetRefused`, §2.15), and a put of a tracker deleted this session that is
refused after is not noted (`_deletedTrackers`; it still counts in the toast). A dropped put of any
other collection counts in the toast with a `null` uri and is never refused. A
screen saying "This tracker wasn’t saved" claims the refusal (`claimRefused`,
§1.3): the toast already up counts one fewer (and goes when that was its only
one), and a pass still running leaves it out of `said`. A retryable failure
(5xx, offline) is never a refusal.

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
the PDS before `load()` reads the timer back.

### 2.5 `load()`, step by step

```
if !agent || !did: return
if !isOnline(): return            // nothing to read; status stays what it is (snapshot 'ready', 'loading' or 'error')
retry = status == 'error'         // the first load failed: the app is up, empty
if retry: retries += 1; if !retrying: set({ retrying: true })      // status STAYS 'error'
else if status != 'ready': set({ status: 'loading', error: null })
gen = sessionGen; seq = ++loadSeq; token = beginLoad(); epoch0 = timerEpoch
try:
  partial = false; confirmed = Set(); occurrencesRead = false
  keep(p, fallback, singleton) = p.then(v => { if singleton: confirmed.add(singleton); v }, () => { partial = true; fallback })
  publicOnly(list) = list.filter(r => !spaceOf(r))
  preferencesRead = loadPreferences(agent, did)       // one read, used twice
  if status == 'loading':                             // nothing painted yet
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
    retries = max(0, retries - 1); if retries == 0 && retrying: set({ retrying: false })
```

Gotchas:

- **A load after a failed first load** (Try again, the reconnect and foreground
  resyncs) keeps `status: 'error'` while it runs and sets `retrying`, because
  `'loading'` is the gate's booting phase, which would swap the app for the
  boot screen and lose an open flow's draft. It lands as `'ready'`, or fails
  again as `'error'` with the new message. `retrying` is a count, so two
  overlapping retries clear it only when the last ends (a superseded one too:
  the decrement is in `finally`). A reset meanwhile zeroes the count.
- **Preferences go up early** only for a load that starts from `'loading'` (no
  snapshot): the moment the one preferences read lands with a record, and only
  while the store is still `'loading'` for the same session, `preferences` is
  set alone, so the gate can draw the shell around the boot screen when
  `onboardedAt` says first run won't open (`app/gate.js#bootChrome`), and the
  account's theme applies. The load's own `set` later takes the same read
  through `keep`. A failed or absent read publishes nothing early.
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
if noAccount(): return null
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
if noAccount(): return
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
forgetRefused(uri)                // a refusal of it no longer stands; a later refused put of it is ignored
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
no account → `null` (§1.3); `space = spaceOfUri(challengeUri)`; if `(spaceOfUri(trackerUri) || null) !==
(space || null)` → toast `LEAK_REFUSED.challenge`, return `null`. rkey =
`` deterministicRkey(`${did}|${challengeUri}`) `` (re-joining upserts). Record `{
$type: challengeParticipant, challenge, tracker, trackerKind: substrate,
createdAt, joinedVia?, displayName? }`. State: `[participation, ...others
without that challenge]`. Put with `space`.

`joinChallengeByClone(challenge, displayName)`:

```
if noAccount(): return null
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

- `postComment`: no account → `null` (§1.3); `space = spaceOfUri(subjectUri)`; space whose type lacks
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
| drain drop of puts, one per pass (`droppedWords(count)`, §2.4) | `A change couldn’t be saved and was reverted.` (count 1); `` `${count} changes couldn’t be saved and were reverted.` `` (count 2 or more, e.g. `2 changes couldn’t be saved and were reverted.`) | error |
| drain leak backstop (after the dropped toast) | `A change that would have made private space data public wasn’t saved.` | error |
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
  stays until dismissed and holding it does nothing. `dismissible: false` draws
  no close button. A toast with an action lives at least `ACTION_TTL` (8 s)
  whatever `ttl` asks; a held toast outlives its ttl and, let go, runs on with
  what it had left; holding a toast already gone does nothing.
- **Celebration**: see §1.17. A `celebrate` during a hold replaces any earlier
  deferred payload (only the last one is shown on release). A retraction of
  the deferred one means nothing is shown on release; `retracted` is never
  cleared by the store (Celebration compares it with the id it showed).
- **Sync**: `waited` follows `setSync` alone (§1.17), so a reset's
  `setSync({ pending: 0, syncing: false })` clears it; the wait timer survives
  an `online` flip while still busy.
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
    LeakRule.swift                namesSpace, canReference, spaceOf, inferSpace, LeakRefused strings
    LoadJournal.swift             writeClock/journal/activeLoads + localWrites(for:queued:)
    LocalOverlay.swift            overlayLocalWrites(...)
    ClockResolution.swift         resolveClock(...) as a pure function of its inputs
    Retryable.swift               retryable(_ error:, online:)
    MilestoneOps.swift            stripLinkedDone, keepReachableLinks, move/moveTo/reorder (pure)
    CheckinSetupNormalize.swift   clampText, jsTrim use, cleanPauses, endPausesAt, normalizeSchedule,
                                  normalizeCheckin, cleanCheckinTrackers, newCheckinId, reorderBy, dropUndefined
    GameScoring.swift             scoringScale, normalizeRound, withGameTotal, resultMode, stampResult, withRounds
    SpaceMerge.swift              mergeSpaceData core (pure over inputs + fail-streak struct)
    ConnectionDiff.swift          the puts/deletes diff of syncConnectedTracker (pure)
  TrackerStore.swift              the @Observable class: state, init, reset, set/persist helpers
  TrackerStore+Lifecycle.swift    initialize(...), reset(...), resync, refresh, foregroundResync, connectivityChanged
  TrackerStore+Load.swift         load(), settleClock, commitClockAt, spaces observer
  TrackerStore+Drain.swift        flush(), scheduleFlush, drain, enqueue*, bumpPending, the dropped-write toast,
                                  refused writes (noteRefused, clearRefused, forgetRefused, wasRefused, claimRefused)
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
  LoadErrorCards.swift            loadErrorStore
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
public struct RunningClock: Codable, Sendable, Hashable {     // keys: trackerUri, startedAt, category, note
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
public struct OkResult: Sendable, Equatable { public var ok: Bool; public var rkey: String? = nil }
public struct CounterResult: Sendable, Equatable { public var ok: Bool; public var value: Int64? }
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
  var calendar: Calendar { get }            // timeZone = local; used for local days and dateDaysAgo
}
public protocol IDSource: Sendable {
  func tid() -> String                      // utils/tid.js#generateTid (monotonic)
  func opId() -> String                     // newOpId shape (§1.3); only uniqueness matters
}
@MainActor public protocol ConnectivityProvider: AnyObject { var isOnline: Bool { get } }   // true until known otherwise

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
  // ---- observed state (§1.2) ----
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
  public private(set) var retrying = false                     // a load from .error is running (§2.5)
  public private(set) var refused: [String] = []               // tracker URIs whose put was refused for good (§2.4)
  public private(set) var known: Set<SingletonSlice> = []      // observed: checkinsKnown depends on it

  // ---- dependencies (ObservationIgnored) ----
  public init(services: any StoreServices, outbox: Outbox, snapshots: SnapshotCache, kv: any KeyValueStore,
              sync: SyncStatus, toasts: ToastCenter, spaces: SpaceStore, device: CheckinDeviceStore,
              shares: ShareLedger, compose: ComposeRequests, clock: any StoreClock, ids: any IDSource,
              connectivity: any ConnectivityProvider, haptic: @escaping @MainActor (HapticKind) -> Void)

  // ---- lifecycle ----
  public func initialize(did: String, handle: String?)            // initTrackers (the agent lives in `services`)
  public func reset(forgetSnapshot: Bool = false)                  // resetTrackers
  public func refresh() async                                       // resync (pull to refresh)
  public func load() async
  public func flush() async
  public func connectivityChanged(online: Bool)                     // the tracker store's online listener: online && did != nil → refresh()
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
  @discardableResult public func applyPreset(_ t: RepoRecord, preset: JSONObject?, note: String? = nil) -> OkResult?
  public func clearDay(_ t: RepoRecord, date: String? = nil)
  @discardableResult public func editDay(_ t: RepoRecord, date: String, value: Int64, note: String?? = .none) -> OkResult   // .none = leave, .some("") = clear
  @discardableResult public func tapToggle(_ t: RepoRecord, entries: [RepoRecord], note: String? = nil) -> OkResult?
  public func untapToggle(_ t: RepoRecord, entries: [RepoRecord])
  @discardableResult public func stepCounter(_ t: RepoRecord, delta: Int64 = 1, date: String? = nil, note: String? = nil) -> CounterResult

  // ---- time + clock ----
  @discardableResult public func addTimeEntry(_ t: RepoRecord, startedAt: String, endedAt: String, category: String? = nil, note: String? = nil, durationSeconds: Double? = nil) -> OkResult
  @discardableResult public func editTimeEntry(_ t: RepoRecord, entry: RepoRecord, startedAt: String? = nil, endedAt: String? = nil, category: String?? = .none, note: String?? = .none) -> OkResult
  public func deleteTimeEntry(_ t: RepoRecord, entry: RepoRecord)
  public func isLocalClock(_ running: RunningClock?) -> Bool          // isSpaceUri(running?.trackerUri)
  public func isLocalClock() -> Bool                                  // = isLocalClock(runningTimer); a default argument cannot read self
  public func settleLocalClock() -> Bool
  @discardableResult public func startClock(_ t: RepoRecord, category: String? = nil, note: String? = nil) -> OkResult?   // returns the prior stop result
  @discardableResult public func stopClock() -> OkResult?
  public func cancelClock()
  @discardableResult public func restoreClock(_ running: RunningClock) -> OkResult
  public func setClockCategory(_ category: String?)
  public func setClockNote(_ note: String?)
  @discardableResult public func resolveTimerConflict(trackerUri: String, drop rkeys: [String], keep: String? = nil) -> OkResult

  // ---- list / dataset / game / entries ----
  @discardableResult public func addListEntry(_ t: RepoRecord, text: String? = nil, title: String? = nil, choice: String? = nil, date: String? = nil, images: [JSONValue]? = nil) -> OkResult
  @discardableResult public func editListEntry(_ t: RepoRecord, entry: RepoRecord, text: String?? = .none, title: String?? = .none, choice: String?? = .none, images: [JSONValue]? = nil) -> OkResult
  public func deleteListEntry(_ t: RepoRecord, entry: RepoRecord)
  @discardableResult public func addRow(_ t: RepoRecord, fields: [JSONObject], date: String? = nil, note: String? = nil, images: [JSONValue]? = nil) -> OkResult
  @discardableResult public func editRow(_ t: RepoRecord, entry: RepoRecord, fields: [JSONObject]? = nil, note: String?? = .none) -> OkResult
  public func deleteRow(_ t: RepoRecord, entry: RepoRecord)
  @discardableResult public func startGameSession(_ t: RepoRecord, opponent: String? = nil, date: String? = nil) -> OkResult
  @discardableResult public func addGameRound(_ t: RepoRecord, session: RepoRecord, round: JSONObject) -> OkResult
  @discardableResult public func editGameRound(_ t: RepoRecord, session: RepoRecord, index: Int, round: JSONObject) -> OkResult
  @discardableResult public func deleteGameRound(_ t: RepoRecord, session: RepoRecord, index: Int) -> OkResult
  @discardableResult public func endGameSession(_ t: RepoRecord, session: RepoRecord, result: String? = nil) -> OkResult
  @discardableResult public func setGameResult(_ t: RepoRecord, session: RepoRecord, result: String?) -> OkResult
  @discardableResult public func setGameOpponent(_ t: RepoRecord, session: RepoRecord, opponent: String?) -> OkResult
  public func deleteGameSession(_ t: RepoRecord, session: RepoRecord)       // also cancelGameSession
  @discardableResult public func logGameSession(_ t: RepoRecord, rounds: [JSONObject], opponent: String? = nil, result: String? = nil, date: String? = nil) -> OkResult
  public func restoreEntry(_ t: RepoRecord, entry: RepoRecord)
  @discardableResult public func setEntryVisibility(_ t: RepoRecord, entry: RepoRecord, visibility: String) -> OkResult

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
  @discardableResult public func createTracker(_ substrate: Substrate, fields: JSONObject, space: String? = nil) -> RepoRecord?   // nil: no account
  @discardableResult public func copyTracker(_ substrate: Substrate, record: JSONObject, source: TrackerSource?, visibility: String? = nil, space: String? = nil) -> RepoRecord?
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
  public var blockedDids: [String] { get }
  public var ownRecordsState: OwnRecordsState { get }             // ownRecordsNow(): OwnRecords.state(self, online: sync.online) (05 §2.5.8)
  public var ownBlockRead: (blockedDids: [String], localOutgoing: Bool) { get }   // ownBlockRead(): localOutgoing = ownRecordsState == .known
  public var hasAccount: Bool { get }                              // !noAccount(): a DID is bound (§1.3)
  public var defaultEngagement: String { get }
  public var defaultVisibility: String { get }
  public var showStreak: Bool { get }
  public var checkinList: [JSONObject] { get }                     // getCheckins
  public func checkin(byId id: String) -> JSONObject?
  public func checkinsPaused(now: Date) -> Bool
  public func occurrence(byRkey rkey: String) -> RepoRecord?
  public func occurrences(for checkinId: String, date: String? = nil) -> [RepoRecord]
  public var checkinsKnown: Bool { get }                           // useCheckinsKnown
  public func foldersContaining(_ uri: String) -> [RepoRecord]
  public func participation(forChallenge uri: String) -> RepoRecord?
  public func challengeSelfProgress(_ c: RepoRecord) -> ChallengeProgress?
  public func entries(for uri: String) -> [RepoRecord]
  public func tracker(byUri uri: String) -> RepoRecord?
  public var trackersReady: Bool { get }
  public func canReference(dest: String?, uri: String) -> Bool     // static in LeakRule too
  public func spaceOf(_ r: RepoRecord?) -> String?

  // ---- refused writes (§1.3, §2.4) ----
  public func wasRefused(_ uri: String?) -> Bool
  @discardableResult public func claimRefused(_ uri: String?) -> Bool
}
```

No account: every mutation above starts with `guard did != nil else { return
<its refusal> }` before any state change, `persist`, outbox add, haptic or
toast (§1.3 "No account": `OkResult(ok: false)`, `nil`, `[]`, or nothing). Swift
guards the check-in setup writers and the quick-log writers the same way,
silently, instead of reaching `singletonReady`'s "haven’t loaded yet" toast:
no web page reaches them signed out, and on iOS an App Intent could. The
no-account refusal carries no `refusal` reason and no toast, so an intent
checks `hasAccount` before it calls a mutation and speaks its own words (21
§7: `IntentFailure.signedOut`). Every `FeedService` and `NotificationService`
read that leaves blocked accounts out takes `ownBlockRead` (both fields;
03 §2.8.7, §2.8.11).

`useClaimRefused(uri, active)` is app-side: a view modifier
`.claimRefused(uri, active:)` that calls `store.claimRefused(uri)` on appear
and whenever `uri`, `active` or `store.refused` changes, while `active` is true
(a new refusal of the same URI needs a new claim).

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
  public var id: String
  public var did: String
  public var type: Kind
  public var collection: String
  public var rkey: String
  public var record: JSONObject?      // put only
  public var space: String?           // encoded as null when absent (JS writes null)
  public var ts: Int64                // ms since epoch
  public var base: JSONObject?        // occurrence puts only; absent ≠ present (encodeIfPresent)
  public static func key(did: String, collection: String, rkey: String, space: String? = nil) -> String {
    if let space { return "\(did)::\(space)::\(collection)::\(rkey)" }
    return "\(did)::\(collection)::\(rkey)"
  }
}

@MainActor public final class Outbox {
  public init(log: OutboxLog) throws          // replays the log into `ops`
  private var ops: [String: OutboxOp]
  public func add(_ op: OutboxOp) throws       // replace by key, then log.append(.put(op)) (fsync-free append; durable on return)
  public func add(_ ops: [OutboxOp]) throws    // one append batch
  public func delete(key: String) throws
  public func deleteIf(key: String, matching op: OutboxOp) throws   // id rule, else ts (§2.3)
  public func ops(for did: String) -> [OutboxOp]    // filter did; stable sort ts asc, ties by key asc
  public func op(forKey key: String) -> OutboxOp?
  public func count(for did: String) -> Int
}

public final class OutboxLog: @unchecked Sendable {   // only touched from the main actor
  // File: <root>/outbox/outbox.jsonl. One JSON object per line:
  //   {"put": <OutboxOp>}   |   {"del": "<key>"}
  // Replay in order; an unparsable trailing line (torn write) is ignored.
  // Compaction: when lineCount > 2 * live + 64, write live ops to outbox.jsonl.tmp and rename over.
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
| `localStorage['tracker-cache-v2-<did>']` (whole-state snapshot) | `SnapshotCache` JSON file | `<root>/snapshots/<percent-encoded did>.json` |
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
`refused` are never stored (a refusal is this session's only).

Write policy: JS writes the snapshot synchronously after every mutation. Swift
encodes on the main actor and writes on a background `actor SnapshotWriter`
with version stamps (an older version never overwrites a newer file), debounced
to at most one write per 250 ms, plus `persistNow()` (synchronous) from
`scenePhase == .background`. The outbox, not the snapshot, is the durability
boundary; a lost snapshot write only costs a stale cold paint, which the next
load fixes. Optional improvement (open question 3): on `initialize`, lay the
queued outbox ops over the painted snapshot with the same overlay function, so
an offline cold start can never show a pre-edit snapshot.

`reset(forgetSnapshot: true)` deletes the DID's snapshot file and calls
`CheckinDeviceStore.forgetAccount(did)`; the outbox file is kept.

### 3.7 Concurrency model

- `TrackerStore`, `Outbox`, `SyncStatus`, `ToastCenter`, `SpaceStore`,
  `CheckinDeviceStore`, `ShareLedger`, `CelebrationCenter`, `LoadErrorCards`,
  `NotificationStore`, `OnboardingState`, `ComposeRequests` are all
  `@MainActor` (Observation for the observed ones).
- `StoreServices` is `Sendable`; its methods run off the main actor (URLSession)
  and return `Sendable` values (`RepoRecord`, `JSONObject`).
- JS fire-and-forget (`x().catch(() => {})`) → `Task { await x() }` with errors
  swallowed. JS `setTimeout(fn, ms)` → `Task { try? await Task.sleep(for:
  .milliseconds(ms)); fn() }` (keep the handle to cancel on reset).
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
  public static let waitDelay: Duration = .milliseconds(3000)   // WAIT_MS
  public private(set) var online = true
  public private(set) var pending = 0
  public private(set) var syncing = false
  public private(set) var waited = false                        // busy for waitDelay without a break; false once idle
  // Merges, then runs the wait rule of §1.17: not busy → cancel the wait Task, waited = false;
  // busy, !waited and no Task → start one (Task.sleep(for: waitDelay), then set waited = true).
  // The Task handle is @ObservationIgnored.
  public func set(online: Bool? = nil, pending: Int? = nil, syncing: Bool? = nil)
}

public struct ToastAction: Sendable { public let label: String; public let perform: @MainActor @Sendable () -> Void
                                      public init(label: String, perform: @escaping @MainActor @Sendable () -> Void) }
@MainActor @Observable public final class ToastCenter {
  public static let actionTTL: Duration = .milliseconds(8000)  // ACTION_TTL
  public struct Toast: Identifiable, Sendable { public let id: Int; public let message: String; public let kind: ToastKind
    public let action: ToastAction?; public let dismissible: Bool }
  public private(set) var toasts: [Toast] = []
  public init()
  // nil or .zero ttl: no clock, stays. With an action: life = max(ttl, actionTTL).
  @discardableResult public func push(_ message: String, _ kind: ToastKind = .info, ttl: Duration? = .milliseconds(3500),
                                      action: ToastAction? = nil, dismissible: Bool = true) -> Int
  public func dismiss(_ id: Int)                     // cancels its clock
  public func hold(_ id: Int, _ held: Bool)          // holdToast: held → cancel the timer, keep what is left; let go → run on
  public func isShowing(_ id: Int) -> Bool           // toastShowing
}
// Each timed toast keeps an @ObservationIgnored clock { left: Duration, since: ContinuousClock.Instant,
// timer: Task<Void, Never>?, held: Bool }, the JS `clocks` map.

@MainActor @Observable public final class CelebrationCenter {
  public struct Pending: Sendable, Equatable { public let id: Int; public let payload: [String: String] }
  public private(set) var pending: Pending?
  public private(set) var held = false
  public private(set) var retracted: Int? = nil      // an id already said, then taken back
  @discardableResult public func celebrate(_ payload: [String: String]) -> Int
  public func retract(_ id: Int?)                    // retractCelebration (§1.17)
  public func clear()
  public func hold() -> @MainActor () -> Void        // idempotent release
}

@MainActor @Observable public final class LoadErrorCards {     // loadErrorStore
  public private(set) var count = 0
  public var shown: Bool { count > 0 }               // useLoadErrorCardShown
  public func show() -> @MainActor () -> Void        // useLoadErrorCard: count += 1; the idempotent release counts down, floor 0
}
// App side: `.loadErrorCard(active:)` holds a release while `active` is true (released on false and on disappear);
// LoadErrorPrompt (11) reads `shown`.

@MainActor @Observable public final class NotificationStore {
  public private(set) var items: [JSONObject] = []
  public private(set) var lastSeen: Double = 0
  public private(set) var loading = false
  public private(set) var failed = false
  public func initialize(did: String); public func refresh() async; public func markAllRead()
  // refresh(): read = store.ownBlockRead; NotificationService.loadNotificationsResult(did:, limit: 50,
  //   blockedDids: read.blockedDids, localOutgoing: read.localOutgoing). The Swift service has no store to
  //   default from (03 §2.8.11), so the store passes both.
  public static func ts(of n: JSONObject) -> Double; public static func unreadCount(_ items: [JSONObject], lastSeen: Double) -> Int
}

@MainActor @Observable public final class OnboardingState { public private(set) var open = false; public func show(); public func close() }

@MainActor public final class ComposeRequests {          // uiStore
  public static let maxQueued = 5
  public func open(_ payload: ComposePayload)           // queue when no handler
  public func setHandler(_ fn: (@MainActor (ComposePayload) -> Void)?)   // drains in order
  public var pendingCount: Int { get }
}

@MainActor @Observable public final class CheckinDeviceStore {
  public struct Settings: Codable, Sendable, Equatable { public var times: [String]; public var window: Window?; public var remind: Bool }
  public struct Window: Codable, Sendable, Equatable { public var from: String; public var to: String }
  public private(set) var did: String?
  public private(set) var checkins: [String: JSONObject] = [:]  // raw stored map (times?, window?, remind?)
  public private(set) var later: [String: [String]] = [:]
  public private(set) var letGo: [String] = []
  public private(set) var keyboardShortcuts = true
  public func bind(did: String?)                                 // initCheckinDevice
  public func forgetAccount(_ did: String)                       // + ReminderSink.forget(did)
  public func settleSignOut(timeout: Duration = .seconds(2)) async
  public func settings(for id: String) -> Settings               // deviceSettingsFor
  @discardableResult public func setSettings(_ id: String, times: [String]?? = .none, window: Window?? = .none, remind: Bool? = nil) -> Bool
  public func forgetCheckin(_ id: String)
  public func later(for id: String, date: String) -> [String]
  @discardableResult public func setLater(_ id: String, date: String, trackerUri: String, on: Bool = true) -> Bool
  public func clearLater(_ id: String, date: String)
  public var letGoSet: Set<String> { get }
  @discardableResult public func setLetGo(_ key: String, on: Bool = true) -> Bool
  public func setKeyboardShortcuts(_ on: Bool)
}
// setSettings: `.none` = leave; `.some(nil)` = clear (the JS `null`); windows given as {start,end} are accepted by a separate overload.

@MainActor public final class ShareLedger {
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

- **Connectivity**: `NWPathMonitor` starts at launch, signed in or out. On
  each path update, on the main actor and in this order:
  `sync.set(online: path.status == .satisfied)` (always: a signed-out public
  page needs its offline words to clear, and a reconnect retry to fire), then
  `store.connectivityChanged(online:)`, which calls `refresh()` only when
  coming online with an account bound (`did != nil`); offline it does nothing.
  The flag is set first so the drain's `isOnline` check already reads true.
  `isOnline` before the first path update reads `true` (JS `navigator.onLine`).
- **Foreground**: `scenePhase == .active` → `store.foregroundResync()` (30 s
  floor shared with every other resync), plus `notifications.refresh()` at most
  once a minute (useBoot). `.background` → `store.persistNow()`; optionally
  request a `BGAppRefreshTask` that calls `flush()` (an iOS addition; the JS
  has no background drain).
- **Boot** (`useBoot`): once a session (DID) is known: `store.initialize(did:
  handle:)`, `notifications.initialize(did:)`, `spaces.initialize(did:)` (not
  awaited). A session is known only from the BFF's `/oauth/session` or from
  the completion of the authentication session the app itself started (03
  §2.2, §2.5), never from session or DID parameters in a URL the app was
  opened with. Signed out the store is never initialized: a visitor's public
  page (I-3) reads the owner's PDS and the AppView through services, and every
  store mutation refuses (§1.3 "No account").
- **Sign-out** (`useAuth.signOutEverywhere`): `settleLocalClock()`; if false and
  not confirmed within 60 s → toast 'The running clock is only on this device
  and can’t be saved yet. Sign out again to discard it.' (`info`, 6000) and stop;
  else BFF sign-out, `store.reset(forgetSnapshot: true)`, `spaces.reset(forgetCache:
  true)`, `await device.settleSignOut()` (remove pending local notifications).
- **Haptics**: the store's `haptic` closure → `UIImpactFeedbackGenerator`
  (`.light` / `.medium`), skipped when `preferences.haptics == false` or Reduce
  Motion is on (haptics.js).
- **Composer**: the root view registers `compose.setHandler` to present the
  Bluesky composer sheet; payloads queued before that are drained in order.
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
   `ComposeRequests`, `OnboardingState`, `CelebrationCenter`, `LoadErrorCards`,
   `ShareLedger`, `CheckinDeviceStore` (needs local-date arithmetic).
3. **Outbox**: `OutboxOp`, `OutboxLog`, `Outbox` + tests (coalescing, deleteIf,
   ordering, replay, torn line, compaction).
4. **Snapshot**: `StoreSnapshot`, `SnapshotCache` + decode the fixture snapshot.
5. **Pure store logic** with the vectors in §5: `Retryable`, `LeakRule`,
   `LoadJournal`, `LocalOverlay`, `ClockResolution`, `MilestoneOps`,
   `CheckinSetupNormalize`, `GameScoring` (needs analytics/cricket utils),
   `ConnectionDiff`, `SpaceMerge`, `checkinFlowMerge`.
6. **TrackerStore core**: state, `initialize`/`reset`, `persist`, `enqueue*`,
   `flush`/drain (the dropped-write toast, refused writes), `load` (spaces
   stubbed as "unsupported"; the retry from `.error`), `refresh`,
   connectivity, foreground resync, the no-account guard. Integration tests
   with a fake `StoreServices`.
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
13. **No account** (`check-shell.mjs` "trackerStore · signed out, every
    mutation refuses (P6.19)"): a store that was never initialized (or after
    `reset()`), with trackers owned by `did:plc:mira` passed in. Each call
    below returns exactly the refusal named for it (the check-shell group's
    62 calls, `postComment` twice) and leaves every observed property
    unchanged:
    - `ok == false` (`OkResult`, `LikeResult`): `likeSubject`, `logNumber`,
      `applyPreset`, `editDay`, `tapToggle`, `stepCounter`, `addListEntry`,
      `editListEntry`, `addRow`, `editRow`, `addTimeEntry`, `editTimeEntry`,
      `restoreClock`, `startGameSession`, `logGameSession`,
      `setEntryVisibility`, `toggleMilestone`, `saveProfile`; and
      `addMilestone` (the JS resolves `{ ok: false }`; Swift's returns
      nothing, so the test checks state, outbox and toasts only);
    - `ok == false, reason == .signedOut`: `recordReferral`;
    - `nil`: `postComment` (a reply, and a challenge note), `joinChallenge`,
      `joinChallengeByClone`, `copyTracker`, `createTracker`,
      `createChallenge`, `createFolder`, `createDashboard`, `createWidget`,
      `startClock`, `stopClock`, `createCheckin`, `startOccurrence`; and
      `updateWidget` (the JS returns `null`; Swift's returns nothing);
    - `[]`: `seedOnboarding`;
    - nothing: `followUser`, `unfollowUser`, `unlikeSubject`, `blockUser`,
      `unblockUser`, `leaveChallenge`, `updateTracker`, `setGoal`,
      `toggleArchive`, `deleteTracker`, `updateChallenge`,
      `deleteChallenge`, `updateFolder`, `deleteFolder`, `updateDashboard`,
      `deleteDashboard`, `deleteWidget`, `clearDay`, `untapToggle`,
      `deleteListEntry`, `deleteRow`, `deleteTimeEntry`, `cancelClock`,
      `deleteGameSession`, `restoreEntry`, `savePreferences`.

    In total: no outbox op, no toast, `isFollowing`/`isLiked`/`isBlocked`
    false, `status == .idle`, `trackers == []`.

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
   With no account bound, `connectivityChanged(online: true)` makes no call at
   all (and `sync.online` is whatever the glue set).
2. **Permanent 400 on a put** → op removed, toast `A change couldn’t be saved and
   was reverted.` (error), a load is triggered. On a delete → removed, no toast,
   no load. Two puts dropped in one pass (a new tracker and a new folder) →
   ONE toast `2 changes couldn’t be saved and were reverted.`; `refused`
   holds the tracker's URI only (a folder is never refused). A pass that drops
   one more while that toast is up → that toast dismissed, one toast
   `3 changes couldn’t be saved and were reverted.`. After it has gone, a new
   drop says `A change couldn’t be saved and was reverted.` again.
3. **503** → op kept, the drain stops (later ops not attempted), `sync.syncing
   == false`.
4. **Session 401** (`FRONTEND_SESSION_INVALID`) → op kept.
5. **Leak backstop**: a public put whose record contains `SP` anywhere → never
   sent, dropped, toast `A change that would have made private space data public
   wasn’t saved.`, load triggered. In a pass that also drops a put for a 400,
   the dropped-write toast comes first, then the leak toast, then the load; the
   leaked op is not counted in the dropped toast.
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
13. **Refused writes** (`check-shell.mjs` "trackerStore · refused writes"):
    `createTracker(.number, …)` refused with 400 → after the flush
    `refused.contains(uri)`, `wasRefused(uri) == true`, `wasRefused(nil) ==
    false`, one toast `A change couldn’t be saved and was reverted.`, and the
    reload took the tracker away. `claimRefused(uri) == true` and that toast is
    gone; `claimRefused(<never refused>) == false`. A tracker and a folder
    dropped in one pass (toast `2 changes couldn’t be saved and were
    reverted.`), then `claimRefused(tracker)` → one toast `A change couldn’t be
    saved and was reverted.`. A claim made while the pass still runs (before
    `settle`) → that tracker is left out of the pass's toast. A later put of the
    refused record that the drain writes → `wasRefused == false`, others stand.
    A 503 → queued, not refused, no toast. A put in flight when `deleteTracker`
    runs, refused after → not refused. `reset()` → `refused == []`.
14. **Load from `.error`**: first load's entries read throws → `status ==
    .error`, `error` = message. `load()` again with the entries read suspended →
    `status` still `.error`, `retrying == true`; it lands → `.ready`,
    `retrying == false`; or it throws → `.error` with the new message,
    `retrying == false`. Two overlapping retries → `retrying` stays true until
    both have ended.
15. **Preferences early**: no snapshot (`.loading`), preferences read resolves
    with `{ onboardedAt: X }` while the entries read is suspended →
    `preferences.value.onboardedAt == X` and `status == .loading`; with a
    snapshot (`.ready`) nothing is published early; a reset before the read
    lands → nothing published.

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

### 5.20 Connected-tracker sync (integration, `ConnectionDiff`)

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

### 5.21 Snapshot

- Decode `buildFixture().snapshot` (export it from `scripts/preview/fixture.mjs`
  as JSON once, as a test resource) into `StoreSnapshot`; `initialize` paints
  `status ready` with the fixture's trackers, `loadedAt == nil`.
- A snapshot with `trackers: []` paints `ready` (not `loading`).
- `known: ["preferences", "bogus"]` restores `[.preferences]`.
- Re-encoding the painted state produces the same keys as `persist()`.

### 5.22 Small stores

- Toast ids 1, 2, 3…; `push(ttl: nil)` stays; dismiss removes.
- Toast clocks (`check-shell.mjs` "toastStore · a toast waits while held, and
  an action buys time"): `push(ttl: 40 ms)`, `hold(id, true)`, after 90 ms
  `isShowing == true`; `hold(id, false)`, after 90 ms `isShowing == false`.
  `push(ttl: 40 ms, action: Undo)` → still showing after 90 ms (life ≥
  `actionTTL`, 8 s); `dismiss` → gone at once; `hold` on a gone toast does
  nothing. `push(ttl: .zero)` held and let go → still showing (no clock).
- Celebration: `hold()`, `celebrate(a)`, `celebrate(b)`, release → `pending ==
  b` (id 2), `held == false`; releasing twice is a no-op; nested holds release
  only on the last.
- Celebration retraction (`check-shell.mjs` "celebrationStore ·
  retractCelebration"): `a = celebrate(…)` returns an `Int`; `retract(a)` →
  `pending == nil`. `b = celebrate(…)`, `clear()`, `retract(b)` → `retracted
  == b`. `release = hold()`, `c = celebrate(…)`, `retract(c)`, `release()` →
  `pending == nil`, `held == false`.
- Sync wait (`check-shell.mjs` "syncStore · waited"): `set(pending: 1)` →
  `waited == false`; `set(pending: 0)` → still false (synced in a moment, never
  said). `set(pending: 1)`, `set(syncing: true)`, `set(online: false)`, then
  after `waitDelay` + 50 ms → `waited == true`; `set(online: true, pending: 0,
  syncing: false)` → `waited == false`.
- Load-error cards: two `show()` → `shown`; one release → still `shown`; the
  second → not; a release called twice counts once; `count` never below 0.
- Notifications: `unreadCount([t 100, t 200, t 300], lastSeen: 200)` → 1;
  `markAllRead` sets `lastSeen` to the newest ts; offline `refresh()` keeps
  items and sets `failed`.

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

### 2026-10-31: refresh against `origin/main` (efc5032)

The sections above were written from the web app at 80b1978 (2026-10-19). This
pass re-read `src/state/` on `origin/main` (efc5032) with `git show`
(`trackerStore.js`, `syncStore.js`, `toastStore.js`, `celebrationStore.js` and
the new `loadErrorStore.js` in full; `git diff 80b1978 origin/main -- src/state`
for the rest, which did not change), plus their consumers (`app/gate.js`,
`app/effects/LoadErrorPrompt.jsx`, `Celebration.jsx`, `GoalWatcher.jsx`,
`Toaster.jsx`, `hooks/useLoadRetry.js`, `screens/shared/MissingRecord.jsx`,
`screens/tracker/Tracker.jsx`, `TrackerSettings.jsx`) and the store groups of
`scripts/check-shell.mjs` ("trackerStore · signed out, every mutation refuses
(P6.19)", "trackerStore · refused writes", "syncStore · waited", "syncStore ·
the online flag follows the browser", "toastStore · a toast waits while held",
"celebrationStore · retractCelebration"). No lexicon or SQL changed. Nothing
was run; the new vectors in §5.16 #13, §5.18 #13 to #15 and §5.22 are taken
from those check-script groups and the code, not re-run.

Changed:

1. §1.2 `INITIAL_STATE` gains `retrying: false, refused: []` (rows, consumers:
   `bootChrome`, `LoadErrorPrompt`, `useLoadRetry`, `MissingRecord`); §3.4
   gains the two observed properties; §3.6 says neither is stored.
2. §1.1 new private state (`retries`, `_dropped`, `_refused`,
   `_deletedTrackers`, `_claimed`, `TRACKER_RECORD_COLLECTIONS`,
   `noAccount`, `droppedWords`); §1.3 `resetTrackers` clears them.
3. Connectivity: `syncStore` owns the online flag from module load, signed in
   or out; the store's listener only resyncs, and only with an account (§1.1,
   §1.3, §1.17). §3.9 rewired: the path monitor always sets `SyncStatus`,
   then the store refreshes only when signed in; §5.18 #1.
4. §2.4 drain: one dropped-write toast per pass with a running count
   (`sayDropped`, singular and plural words), refused tracker puts
   (`noteRefused`/`clearRefused`/`forgetRefused`), claims, `settle()` on the
   way out and on a retryable stop, the leak toast after the dropped toast.
   §0 point 4, §2.21 and §5.18 #2 and #5 follow; §5.18 #13 added.
5. §1.3 refused-writes API (`wasRefused`, `claimRefused`, `useClaimRefused`;
   §1.16, §3.4, the app-side `.claimRefused` modifier); §2.15 `deleteTracker`
   calls `forgetRefused`.
6. §2.5 `load()`: a load from `'error'` keeps `'error'` and counts `retrying`;
   a load from `'loading'` publishes the preferences read early for the gate.
   §5.18 #14 and #15 added.
7. No-account guards (new, I-3 now follows the web's signed-out public pages):
   §0 point 10, §1.3 "No account" with the 49 guards and their returns, notes
   in §1.8 to §1.13, §2.15 to §2.17 pseudo-code, §3.4 (the Swift rule, and
   silent guards where the JS would toast `NOT_LOADED`), §3.9 Boot (the store
   is never initialized signed out), §5.16 #13. `createTracker`,
   `copyTracker`, `createFolder`, `createChallenge` and `createDashboard`
   return `RepoRecord?` in Swift (§3.4) and `… | null` in the JS tables.
8. §1.17 and §3.8 small stores: `SyncStatus.waited`/`waitDelay`;
   `ToastCenter` clocks (`hold`, `isShowing`, `actionTTL`, ToastAction
   top-level with an init as in 00 §3.12); `CelebrationCenter.celebrate`
   returns the id, `retract`, `retracted`; new `LoadErrorCards`
   (loadErrorStore). §2.24, §3.1, §3.7, §4 and §5.22 follow.
9. §3.9 Boot: a session is taken only from `/oauth/session` or the completion
   of the authentication session the app started (03 §2.2, §2.5), never from
   URL parameters (the sign-in nonce fix, 03-1).
10. Scope table: line counts on efc5032 and the `loadErrorStore.js` row.
11. Cross-file pass (same day), from the other specs' editors, each checked
    against `origin/main` (`hooks/useOwnRecords.js`,
    `state/notificationStore.js`, `ui/Toast.jsx`): §1.16 gains
    `ownBlockRead()`, and §3.4 the selectors `ownRecordsState`,
    `ownBlockRead` and `hasAccount`; every feed and notification read that
    leaves blocked accounts out takes `ownBlockRead`, and §3.8's
    `NotificationStore.refresh()` passes `localOutgoing` itself, since 03's
    Swift `loadNotificationsResult` has no store to default from. §3.4's
    no-account note says an intent checks `hasAccount` and speaks its own
    words (21 §7). §1.17's toast row points at 10 §9.7 for the "Messages"
    region and the hold. Already here, unchanged: §3.8's `ToastCenter`
    matches 00 §3.12; I-3 requires the no-account guards (item 7);
    `LoadErrorCards` is now in 00 §4.1 and §6.1; no `StoreRefusal` case was
    added, so 00 §3.16 needs nothing.

Left alone (the spaces layer is being re-specified separately): §1.1 space
read state, §1.5, the `spaceStore` row of §1.17, §2.3's space keys, the
drain's space put/delete branches, §2.10, §2.23, §3.5, §3.8 `SpaceStore`,
§5.7, §5.13. `opUri` (§1.3) builds a space op's URI with today's
`buildSpaceRecordUri`; that form follows the spaces rework.

Verified the same day, hunk by hunk, against `origin/main` (efc5032): the
49 `noAccount()` guards and their returns (listed from `trackerStore.js`
with a script), the unguarded writers' paths (`singletonReady`,
`checkinsReady`, `currentSession`, the occurrence actions), the drain,
`sayDropped`, the refused-writes functions, `load()`'s retry and early
preferences, `syncStore.js`, `toastStore.js`, `celebrationStore.js`,
`loadErrorStore.js`, `hooks/useOwnRecords.js`, `hooks/useLoadRetry.js`,
`state/notificationStore.js`, `app/gate.js#bootChrome` and the
`check-shell.mjs` groups §5.16 #13, §5.18 #13 and §5.22 are taken from.
Every copy string matches. Corrected:

- §5.16 #13 restated by return value, as the check-shell group asserts it.
  The run-on list could be read as `savePreferences` returning
  `{ ok: false }` (it returns nothing); and `addMilestone` and
  `updateWidget` return nothing in Swift (§3.4), so the vector says what
  the JS returns and what the Swift test checks.
- §1.17 `loadErrorStore`: `useLoadRetry` counts the card while it is up OR
  its read runs again (`shown || busy`), and its callers also include the
  check-in summary, a check-in's setup and Agent access.

Names used here and in 00, 03, 11, 12, 13 and 21 agree (`hasAccount`,
`ownBlockRead`, `OwnRecords.state(_:online:)`, `LoadErrorCards` and
`.loadErrorCard(active:)`, `.claimRefused(uri, active:)`, `ToastAction`
top-level as in 00 §3.12, `connectivityChanged(online:)` refreshing only
with an account, `IntentFailure.signedOut`). No spaces-layer text changed;
the space parameters in the edited signatures are as they were.
