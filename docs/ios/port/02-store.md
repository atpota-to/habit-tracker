# 02 · The store (`src/state/`) port spec

Scope: everything under `src/state/`:

| JS file | Lines | What it is |
|---|---|---|
| `src/state/trackerStore.js` | 6199 | The optimistic, offline-first store: all records of the signed-in account, every mutation, load/flush lifecycle, connected-tracker sync (with a Books or Films tracker's count, P10: §2.11), auto-share, the running clock, singletons, check-ins and occurrences, the private parts of form rows and areas (P8.3, P8.4: §1.20, §2.26), the area writers (§1.21, §2.28), imported workouts (§1.22, §2.29), the units viewer (§2.27) and what another account signed in here leaves on the device (P9.1: §2.30) |
| `src/state/outbox.js` | 111 | Durable write queue (IndexedDB `tracker-outbox-v2`), keyed `did::collection::rkey` (+ space); stores whole ops, so the store's `since` and `versions` stamps ride in it |
| `src/state/syncStore.js` | 55 | `{ online, pending, syncing, waited }` for the sync words; owns the online flag, signed in or out |
| `src/state/spaceStore.js` | 398 | atproto Spaces capability + membership (one-directional, trackerStore imports it); forgets another account's cache (P9.1) |
| `src/state/groupStore.js` | 926 | D-34: the Atmosphere Groups the account is in, its invites and what it does in them; all over the network, never the outbox (§1.17, §2.23a) |
| `src/state/checkinDevice.js` | 345 | Device-local check-in settings (times, window, remind), Later, Let go, keyboard-shortcut flag; forgetting an account may keep the browser's push subscription (P9.1) |
| `src/state/shareStore.js` | 63 | Device-local auto-share bookkeeping (cadence counters, first-post flag, milestone latches) |
| `src/state/toastStore.js` | 101 | Toast queue; per-toast timers that hold while focused or pointed at; a toast with an action lives at least 8 s; a dismissed toast is `leaving` for 160 ms (it fades out) before it is removed |
| `src/state/celebrationStore.js` | 93 | One pending celebration + nested holds + retraction |
| `src/state/loadErrorStore.js` | 41 | Counts the screens drawing their own failed-load card. Owned by 11 (`LoadErrorCenter`); this spec says only where the store meets it (§1.2) |
| `src/state/notificationStore.js` | 83 | AppView notifications + last-seen read state |
| `src/state/onboardingStore.js` | 32 | Manual replay flag for first run |
| `src/state/uiStore.js` | 50 | Bluesky composer hand-off registry (queue of 5) |
| `src/state/router.js` | 21 | navigate()/location bridge (app-target only in Swift) |
| `src/state/libraryStore.js` | 125 | P10, D-31: Bookhive's and Popfeed's records read for a Books or Films page or sheet, keyed `did::id`, never persisted; its save runs the library service's ops over the network. Owned by 14 (`LibraryStore`, 14 §2.10, §3.9); this spec says where the store meets it (§1.17, §2.11, §3.10) |

Everything here was read in full. Pure helpers the store calls that live in other
scopes (utils/services) are named with their JS path; their own port specs own
them. A few that are welded to store semantics (`utils/checkinFlowMerge.js`,
`utils/tid.js` deterministic rkeys, `utils/spaceUri.js`, `constants/spaces.js`,
`analytics.findSessionConflicts`, `utils/checkin.js#withoutDeviceFields`) are
restated here where the store's behaviour depends on their exact output.

**Web baseline.** This spec follows the web at `7ad3c23` (main after #176,
Books and films, and #177's pace toward a goal, P9.2 and P9.3). The update
at the end (2026-12-17: web 7ad3c23) lists what changed from `2ac5180`.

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
4. **Drain rules**: ops are written oldest `ts` first, one at a time, except
   that a private part never goes ahead of the public write it follows
   (`drainOrder`, §2.4). A
   *retryable* error (offline, no status, 5xx, 408, 429, the two session-401
   codes, `VALIDATION_TRANSIENT_ERROR`, a `SCOPE_MISSING` with `base: true`)
   stops the drain with that op and the rest
   still queued, except a space write answered 501 (`MethodNotImplemented`),
   which is dropped like a 4xx. An *unclear* answer (`isUnclear`, §2.4: a bare
   404, or any other 4xx with no name that isn't about the request itself) isn't
   the host's: that op and the parts that follow it wait, and the rest goes on,
   until three such answers in a row end the pass. Any other error is *permanent*: the op is
   dropped. The puts a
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
7. **The running clock** is the `app.ethogram.timer/self` singleton (public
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
11. **Private parts** (P8.3 D-26, P8.4 D-27; §1.20, §2.26): a form row with
    a private value is two records, the public `…entry` and its
    `…entryPart` in the account's personal space with the same rkey; an
    area holding personal-space trackers is the public `…folder` and its
    `…folderPart` there. The part names its public record, never the
    reverse. Both records of one write are queued in ONE outbox
    transaction (`enqueueBatch`), the part's op stamped a millisecond
    later; the drain never sends a part before the public write it follows,
    and a public write refused for good *decides* its live part op from the
    `versions` it carries (each tagged with the `since` of the public op it
    was queued with) so a private value is never lost. One outbox lock per
    tab makes an enqueue's read-stamp-write, a pass's snapshot and a
    refusal's decision each whole. `entryParts` and `folderParts` are kept
    in the snapshot on the owner's device; `partsAt` and `folderPartsAt`
    (read whole this session) never are, so nothing moves a private value
    until a whole read. The split rules are 08's (`fieldPrivacy.splitRow`,
    `fieldPrivacy.resplitRow`, `fieldPrivacy.joinEntryParts`,
    `areas.splitMembers`); the store only routes.
12. **Units, areas, imports** (P8.1, P8.4, P8.6): `set()` points the units
    viewer at `preferences.units` and the DID before any listener runs
    (Swift: the computed `unitsViewer`, §2.27); every write of an area's
    members goes through one split, the folder and its part queued
    together (`setAreaMembers`, §2.28); an import of workouts from files is
    one state change, one snapshot and one batch, never a post, a haptic
    or a toast per row (§2.29).
13. **Several accounts on one device** (P9.1, D-29): everything the store
    keeps is keyed by DID (the snapshot, the outbox's ops, the check-in
    device keys, the spaces cache), so an account you leave keeps its
    queued work, which drains the next time it is the one bound. The web
    reloads to switch; the app rebinds the same stores in process
    (`StoreSignOut.switchStores(to:)`, §3.10, C-127), and a write is
    only ever sent as the account that queued it (C-128). Signing
    out of another account forgets its snapshot, its check-in device keys
    and its spaces cache, and asks first when its snapshot holds a clock
    running only on this device (§2.30).
14. **Books and films** (P10, D-31): a Books or Films tracker is a
    connected `number` tracker whose records live in Bookhive or Popfeed.
    Those records are written over the network, never the outbox, by 14's
    library service, and read by 14's small `LibraryStore`, which hands
    this store what it read: `syncLibraryCount` runs the ordinary
    connected sync over those records rather than reading them again
    (§2.11). The library store is never persisted, and `StoreSignOut`
    resets it on every sign-out and switch (§3.10).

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
| `_occSeen` | `new Map()` | Check-in occurrence rkey → value as this device last saw it on the PDS, or held it in the snapshot (merge base) |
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
| `TRACKER_RECORD_COLLECTIONS` | `Set` of the six tracker NSIDs | Which dropped puts count as a refused tracker; also which collections a row part's `tracker` may name for `partFollows` (§2.4) |
| `noAccount` | `() => !did` | The no-account guard (§1.19) |
| `_partsSwept` | `Set<opKey>` | Row parts of gone trackers this session already queued for deletion (`deleteParts`, once a session each) |
| `_folderPartsSwept` | `Set<opKey>` | The same for area parts of gone folders (`deleteFolderParts`) |
| `_areasDeletedHere` | `Set<rkey>` | Areas deleted this session: the load's area-part sweep never deletes their part (an Undo may still come) |
| `_partsDecidedAway` | `Set<"partCollection::rkey">` | Parts whose live op a refusal dropped or rewrote: until a load reads the parts again, an edit that leaves that part as it is still queues it (§2.26) |
| `_partsDropped` | `Set<rkey>` | Rows whose part op a refusal dropped, no part op queued since: a load that couldn't read the parts leaves the held part out (§2.5) |
| `_sent` | `Map<opKey, opId>` | Entry and folder ops (by collection, in any repo or space: `SENT_MARKED`) the last drain pass took for each key, marked in its snapshot; unmarked for the ops after a retry stop. Only a public one is ever read (`sinceFor`) |
| `_tried` | `Map<opKey, opId>` | Entry and folder ops (any repo or space, as `_sent`) whose request has left (kept until sign-out) |
| `_queuedHere` | `Set<opId>` | Public entry and folder ops this page queued (`stampOps`; a space op is never added; a relaunch or a sign-out empties it) |
| `_ambiguous` | `Set<opId>` | Entry and folder ops (any repo or space, as `_sent`) whose request left and got a retryable failure (no answer that can be trusted) |
| `_landed` | `Set<tagKey>` | `"<entry or folder opKey>#<since>"` of public writes this tab saw land |
| `_refusedSince` | `Set<tagKey>` | The same for writes this tab saw refused for good (and that cannot have landed) |
| `_lastSince` | `0` | The last `since` this page stamped, or found on an op already queued as it stamps (strictly increasing; never reset, not even by `resetTrackers`) |
| `_outboxLock` | `Promise.resolve()` | The one outbox lock per tab (`underOutboxLock`, §2.26) |
| `_deletedRows` | `Map<"trackerUri::rkey", row>`, at most `DELETED_ROWS_MAX = 50` (oldest out first) | Form rows deleted this session as the store held them (joined), so an Undo puts back exactly what was stored, its part too |
| `_partsState` | frozen `{ read: false, reachable: true }` | `getPartsState()`'s cached object (same object until a field changes) |
| `_areaPartsState` | frozen `{ partSpace: null, read: false, reachable: true, privateRead: false }` | `getAreaPartsState()`'s cached object (§1.21) |
| `_unsavedToast` | `{ id: null, words: '' }` | The unsaved-private toast on screen, said once while it shows (`sayUnsavedPrivate`) |
| `unitsViewerSig` | `null` | `` `${preferences.value.units \|\| ''}\|${did \|\| ''}` `` as last handed to 07 `units.setUnitsViewer` (`syncUnitsViewer`, §2.27); never reset |
| `_heldRkeys` | `{ source: null, map: new Map() }` | `heldEntryRkeys()`'s cache, keyed on the `entriesByTracker` object it was built from (§1.22) |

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
const PRIVATE_LEAK_WORDS = 'A change that would have made private space data public wasn’t saved.'
const PARENT_OF_PART = { [C_.entryPart]: C_.entry, [C_.folderPart]: C_.folder }
const PARENT_COLLECTIONS = new Set([C_.entry, C_.folder])
const SENT_MARKED = PARENT_COLLECTIONS
const AT_URI_RE = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/
const DELETED_ROWS_MAX = 50
// P8.6: what an import rkey is (a TID: 13 base32-sortable chars, the top bit clear)
const TID_RE = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/
// P8.4: an area's name and description held to the folder lexicon
const AREA_NAME_MAX = 100 // graphemes
const AREA_NAME_BYTES = 200
const AREA_DESCRIPTION_MAX = 1000 // graphemes
const AREA_DESCRIPTION_BYTES = 2000
```

`PRIVATE_LEAK_WORDS` is the drain's leak toast (§2.4) and, since P8.3,
also said at once by every enqueue backstop that refuses a private value
or a part outside the personal space (§2.26).

`LEAK_REFUSED` (verbatim, curly apostrophes; `folder` changed at P8.4):

```js
const LEAK_REFUSED = {
  folder: 'A tracker in a group’s space can’t be in an area.',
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
  [C_.entryPart]: 'entryParts',      // P8.3: a queued part put or delete survives a load, so the join after the overlay sees it
  [C_.folderPart]: 'folderParts',    // P8.4: every part write stamps updatedAt, so another device's newer copy wins once this one's op landed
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

`TRACKER_COLLECTIONS` (from `services/trackerService.js`, NS = `app.ethogram`):
`number, time, list, dataset, game, project, entry, folder, challenge,
challengeParticipant, comment, follow, like, block, dashboard,
dashboardWidget = app.ethogram.dashboard.widget, preferences, progress,
referral, profile, timer, checkins (setup singleton), checkin (one occurrence),
entryPart, folderPart` (the last two only ever in the personal space).
The two check-in NSIDs differ by one letter: always go through the constants.

### 1.2 The state shape (`INITIAL_STATE`, verbatim)

```js
{ status: 'idle', trackers: [], entriesByTracker: {}, entryParts: [], partsAt: null,
  folderParts: [], folderPartsAt: null, folders: [], challenges: [],
  participations: [], follows: [], likes: [], blocks: [], dashboards: [], widgets: [],
  preferences: null, progress: null, referral: null, profile: null,
  runningTimer: null, timerConflicts: [], pendingReferrer: null,
  checkins: null, checkinRecords: [], loadedAt: null, settledAt: null, error: null,
  retrying: false, refused: [] }
```

(The JS writes it on one line; the key order above is the source's.)

| Key | Type | Notes |
|---|---|---|
| `status` | `'idle'\|'loading'\|'ready'\|'error'` | `ready` from a snapshot paint OR a landed load. `error` only from a failed load with nothing painted (no snapshot); it stays `error` through every retry until one lands |
| `trackers` | `TrackerRow[]` | `{ substrate, uri, cid, rkey, space?, value }`, sorted newest first (`byNewest`) |
| `entriesByTracker` | `{ [trackerUri]: EntryRow[] }` | Each list sorted `byEntryTime`. After a load a tracker with no entries has NO key (the overlay also deletes a key its deletes empty, and `deleteTracker` deletes the key), but the optimistic deletes (`clearDay`, `deleteTimeEntry`, `deleteListEntry`, `deleteRow`, `deleteGameSession`, a connected sync that removes every auto day) leave an empty array `[]` under the key until the next load. Readers must treat a missing key and `[]` alike. Optimistic rows are `{ rkey, value }` (no `uri`, no `cid`); loaded rows `{ uri, cid, rkey, value }` |
| `entryParts` | `PartRow[]` | P8.3. The private parts of this account's form rows, read from its personal space: `{ uri, cid, rkey, space, value }`, `value` a `app.ethogram.entryPart` (§2.9). Joined into `entriesByTracker` by rkey on every load (08 `fieldPrivacy.joinEntryParts`); a joined row carries `part` (below). Includes orphans (a part whose entry is gone: kept, never joined, never deleted). Persisted in the snapshot on this device; dropped by a load where spaces are known not to work here (§2.10). Order: a part written here goes first (`withPartRow`), a load's are in bundle order |
| `partsAt` | `ms \| null` | When this session last read the personal space's row parts whole. Never from the snapshot (`initTrackers` sets `null`), and cleared by a refused public entry write (§2.4), so a cold start or a refusal never takes the held parts for the whole list |
| `folderParts` | `PartRow[]` | P8.4. The private parts of this account's areas (`value` a `app.ethogram.folderPart`: `{ $type, folder, members, createdAt, updatedAt? }`, the area's whole order). Never joined into `folders` (leveling, the gate and the export read those); 08 `areas.areaMembers` joins on demand (`areaMembersOf`). Persisted on this device; held (not dropped) where spaces are known not to work |
| `folderPartsAt` | `ms \| null` | When this session last read the area parts whole (or learned there can be none: spaces work and no personal space). Never from the snapshot; cleared by a refused public folder write |
| `folders`, `challenges`, `participations` | `Row[]` | `{ uri, cid, rkey, space?, value }`, newest first |
| `follows`, `likes`, `blocks`, `dashboards`, `widgets` | `Row[]` | `{ uri, cid, rkey, value }`, newest first (public repo only) |
| `preferences`, `progress`, `referral`, `profile`, `checkins` | `Row \| null` | rkey `'self'`; `null` = absent OR not read (see `known`) |
| `runningTimer` | `{ trackerUri, startedAt, category, note } \| null` | `category`/`note` are `string \| null` |
| `timerConflicts` | `[{ trackerUri, startedAt, sessions: [{ rkey, endedAt, seconds }] }]` | from `findSessionConflicts` |
| `pendingReferrer` | `{ did, ref } \| null` | resolved `?ref=` code awaiting the user's yes/no |
| `checkinRecords` | `Row[]` | occurrence records, sorted `byOccurrence` |
| `levelSaid` | `Int \| null` | the highest level this device has said, yours whole (11 §2.11); in the snapshot, never a record |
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

A **joined row** (P8.3) is an `entriesByTracker` row of a form whose part
the store holds: `value` is the whole row (public and private fields
merged, 08 `fieldPrivacy.joinPart`) and `part` is `{ uri, cid, rkey, space,
value, entryFields }` (the part row plus the public entry's own `fields`,
so `fieldPrivacy.publicValueOf(row)` and `fieldPrivacy.unjoinRow(row)` give
the two stored records back). A row with no part has no `part` key. Every
writer that re-puts a row starts from `publicValueOf`, never the joined
`value`, and the enqueue backstop refuses a public entry that gains a
private value (§2.26). `PartRow` is `{ uri, cid, rkey, space, value }` with
`uri` the space-record form `partRecordUri(space, did, rkey)`
(`at:space/<did>/app.ethogram.personal/self/<did>/app.ethogram.entryPart/<rkey>`)
or, for an area, `folderPartUri(space, folderUri)`.

### 1.3 Lifecycle and sync

| JS | Signature | Behaviour |
|---|---|---|
| `set` | private `(patch)` | `state = { ...state, ...patch }`; `syncUnitsViewer()`; then every listener. The units viewer is current BEFORE any screen re-renders (§2.27) |
| `syncUnitsViewer` | private `()` | P8.1. `pref = state.preferences?.value?.units`; `` sig = `${pref \|\| ''}\|${did \|\| ''}` ``; same as `unitsViewerSig` → nothing; else remember it and `setUnitsViewer({ system: systemFromPreference(pref), did: did \|\| null })` (07 `units`) |
| `initTrackers` | `(agent, did, handle)` | No-op without agent/did. If `loadedFor` is another DID → `resetTrackers()`. Sets agent/did, then `syncUnitsViewer()`, then the handle (only if truthy). If `loadedFor === did` → return. `loadedFor = did`; `initCheckinDevice(did)`. Snapshot: if `cached && cached.trackers` (an empty array is truthy) → `known` = cached `known` filtered to the five singleton slice names; set `status: 'ready'`, every cached slice (missing arrays → `[]`, missing singletons/clock → `null`), `timerConflicts = findSessionConflicts(cached.entriesByTracker or {})`, `loadedAt: null, settledAt: null, error: null`; `entryParts` and `folderParts` from the snapshot when arrays (else `[]`), `partsAt: null` and `folderPartsAt: null` always (the joined rows paint as saved; the parts wait for this session's own read). No snapshot → `set({ ...INITIAL_STATE, status: 'loading' })`. Attach connectivity listeners once. `outbox.countOps(did).then(n => setSync({ pending: n, online: isOnline() }))`. `resync()` (not awaited) |
| `resetTrackers` | `({ forgetSnapshot = false, keepDeviceSubscription = false } = {})` | If `forgetSnapshot && did`: remove the snapshot, `forgetCheckinDeviceAccount(did, { keepSubscription: keepDeviceSubscription })` (P9.1: `useAuth` passes `keepDeviceSubscription: true` when the sign-out carries on as another account, §2.30). `sessionGen++`; clear agent and did, `syncUnitsViewer()` (the viewer's DID null), then clear handle/loadedFor/stopping; clear flush timer + `_flushP`; clear `_counterState`, `_syncing`, `journal`, `activeLoads`; `_lastSpaceKey=null`; `_lastResyncAt=0`; `known=new Set()`; `_occSeen.clear()`; `_confirming.clear()`; `_spaceTrackerReads=new Map()`; `_spaceFailStreak=new Map()`; `_refused.clear()`; `_claimed.clear()`; `_deletedTrackers.clear()`; then the parts' bookkeeping `_deletedRows`, `_partsSwept`, `_folderPartsSwept`, `_areasDeletedHere`, `_partsDecidedAway`, `_partsDropped`, `_sent`, `_tried`, `_queuedHere`, `_ambiguous`, `_landed`, `_refusedSince` (all cleared; `_lastSince`, `_outboxLock` and `_unsavedToast` are NOT reset); `_dropped = { id: 0, count: 0, uris: [] }`; `retries = 0`; `initCheckinDevice(null)`; `set({...INITIAL_STATE})` (so `retrying: false`, `refused: []`); `setSync({pending:0, syncing:false})`. The outbox is KEPT (keyed by DID; drains next sign-in) |
| `forgetAccountOnDevice` | `(did, { keepDeviceSubscription = true } = {})` | P9.1. Another account signed in here (never the bound one: empty or the bound DID → nothing): remove its snapshot `tracker-cache-v2-<did>`, `forgetCheckinDeviceAccount(did, { keepSubscription: keepDeviceSubscription })`. Its outbox ops stay, keyed by its DID (§2.30) |
| `deviceClockOf` | `(did) → bool` | P9.1. Falsy → false; the bound DID → `isLocalClock(state.runningTimer)` (the state, not the file); another → its snapshot's `runningTimer` through `isLocalClock`; no snapshot, unparsable JSON or no clock → false |
| `attachConnectivityListeners` | private | `online` → `if (agent && did) resync()`. Nothing else: the online flag itself is `syncStore.js`'s, whose own `online`/`offline` listeners attach at module load (signed in or out) and run first, so the flag is already true when the resync starts (§1.17) |
| `resync` | `async ()` (private; exported as `refresh`) | `_lastResyncAt = Date.now(); await flush(); await load()`, then `sendWaitingShares()` (§2.12), not waited for |
| `startForegroundResync` | `({ minIntervalMs = 30000 } = {}) → stop()` | On `visibilitychange` to visible (or `pageshow` with `persisted`): if agent && did && online && `Date.now() - _lastResyncAt >= minIntervalMs` → `resync()` |
| | Swift (C-330) | `refresh()` is the web's `resync`; the numbers of the resyncs are `Resyncs` (`Store/Core/Resyncs.swift`). Its load is followed by another where the set of spaces moved on meanwhile (§2.10), and `foregroundResync` begins none while one is out: that one's answer is as new. When it brings nothing, one begins as it ends. One out for two minutes (`StoreLimits.resyncStands`) holds nothing up |
| `useForegroundResync` | hook | mounts the above once |
| `load` | `async ()` | §2.5 |
| `flush` | `() → Promise` | No agent/did → resolved. Re-entrant: returns the in-flight `_flushP` (callers awaiting it really wait). Else `_flushP = _drainOutbox().finally(clear if same)` |
| `scheduleFlush` | private | If a timer is pending, nothing; else `setTimeout(flush, 200)` |
| `_drainOutbox` | private async | §2.4 |
| `bumpPending` | private | `setSync({pending: await countOps(did)})`, on error `setSync({pending: getSync().pending})` |
| `newOpId` | private | `${Date.now().toString(36)}-${(++_opSeq).toString(36)}-${Math.random().toString(36).slice(2, 8)}` |
| `enqueue` | `async (op)` | No `op.did` → return (signed out). Assign id. `journalWrite(op)` BEFORE the first await. `await addStamped([op])` (§2.26: under the outbox lock when the op is a part op or a public entry/folder op, which it stamps); it never fails: what the browser won't store the outbox holds in memory (§1.17). Offline and not stored → toast `'Couldn’t queue an offline change.'` (`'error'`); then always `await bumpPending(); scheduleFlush()` |
| `enqueuePut` | `(collection, rkey, record, space = null, { prior, priorRoute, after = false } = {})` | `dest = space \|\| inferSpace(collection, record)`; `refusePrivateLeak(collection, record, space, dest, prior, rkey, priorRoute)` → refused: its toast, resolved, NOTHING queued (§2.26); else op `{ key: opKey(did, collection, rkey, dest), did, type:'put', collection, rkey, record, space: dest, ts: Date.now() + (after ? 1 : 0) }` |
| `enqueueBatch` | `async (items)` | P8.3. One write's ops in ONE outbox transaction (a row and its part, an area and its part, an import's rows, a tracker's entry and part deletes). §2.26 has the exact steps |
| `addStamped` | private `(list) → Promise` | No op in `list` is stamped (`isPartOp`, or an entry/folder op with no space) → plain `addOp`/`addOps`. Else under the outbox lock: read what is queued (one `getOp(key)` for a single op, else `getOps(did)` by key), `stampOps(list, queued)`, then `addOp`/`addOps`. A read that fails queues nothing |
| `enqueueDelete` | `(collection, rkey, space = null)` | op `{ key: opKey(did, collection, rkey, space), did, type:'delete', collection, rkey, space, ts }` (no inference) |
| `enqueueDeletes` | `async (collection, rkeys, space = null)` | Empty or no did → return. Builds all ops (ids now), journals all, ONE `addStamped(ops)` (one transaction); failure → forget all + same toast. Then `bumpPending`, `scheduleFlush` |
| `persist` | private | No did → nothing. `localStorage[tracker-cache-v2-<did>] = JSON.stringify({trackers, entriesByTracker, entryParts, folderParts, folders, challenges, participations, follows, likes, blocks, dashboards, widgets, preferences, progress, referral, profile, runningTimer, checkins, checkinRecords, levelSaid, known: [...known]})`, then `persistHere()`: what only this device knows, `{ recount, clock }`, the trackers to count again and a clock on a space tracker, in `tracker-only-here-<did>`, writing only what this tab changed over what is there by then, since two tabs save the snapshot over each other (iOS has one page: `recount` and the clock stay in `StoreSnapshot`); errors swallowed (a quota overflow keeps the LAST snapshot that fit: never strip parts or routes to make it fit, an edit from a cold paint re-puts the row it holds). `partsAt`/`folderPartsAt` are never written |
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
| `resolveClock(timerRec, timerLocal, epochAtStart, rows)` | `→ { running, handoff?, drop? }` | §2.8 |
| `settleClock({handoff, drop})` | async | `handoff` → tracker = `clockTracker(handoff.running)` (it throws → return, both clocks as they were; the session or `timerEpoch` changed since → return), then `endUnlessLogged(tracker, handoff.running, handoff.endedAt)`; `drop` → the timer's delete, knowing `drop` (fire-and-forget) |
| `clockTracker(running)` | async | the tracker held here; else, when the URI is this account's own public `…time`, its record off the host; `null` when it's gone or not one; throws when that can't be told yet |
| `endUnlessLogged(tracker, running, endedAt)` | async | none or archived → return; a session with `running.startedAt` there already → return; `Date.parse(endedAt) - Date.parse(startedAt) >= 1000` else return; `addTimeEntry(tracker, {startedAt, endedAt, category, note})` |
| `mergeSpaceData(base, read)` | async `→ {trackers, entriesByTracker, folders, challenges, participations, entryParts, folderParts, partial, partsRead?, folderPartsRead?}` | §2.10 |
| `withHeldSpaceRecords(base)` | | base + every space record already in state (trackers re-sorted byNewest; entries for space-URI trackers copied over; `entryParts` and `folderParts` the held ones in a space) |
| `heldInSpaces(list)` | | `list.filter(r => spaceOf(r))` |
| `partsOfGoneTrackers(parts, trackers)` | `→ PartRow[]` | Well-formed parts of this account (08 `fieldPrivacy.isPartRow`) in its personal space whose `value.tracker` is `at://did/app.ethogram.dataset/<rkey>` and not among `trackers`' URIs. A part whose tracker stands but whose entry is gone is NOT one (kept) |
| `deleteParts(parts)` | async | Row parts of gone trackers: grouped by space, each `opKey(did, entryPart, rkey, space)` once a session (`_partsSwept`), one `enqueueDeletes(entryPart, rkeys, space)` per space |
| `deleteFolderParts(parts)` | async | Area parts of gone folders: each once a session (`_folderPartsSwept`), `enqueueDelete(folderPart, rkey, space)` one by one |
| `partRkey(p)` | | `p?.rkey \|\| rkeyOfUri(p?.uri)` |
| `subscribeSpaces(...)` handler | module top level | §2.10 |

### 1.5 Spaces and the leak rule

| JS | Signature | Purpose |
|---|---|---|
| `namesSpace(v, depth=0)` | `→ bool` | string → `isSpaceUri(v)`; non-object/null or `depth > 16` → false; else any value (object values or array items) recursively |
| `canReference(dest, uri)` | exported `→ bool` | `target = spaceOfUri(uri)`; `!target \|\| target === (dest \|\| null)` |
| `spaceOf(record)` | exported | `record?.space \|\| spaceOfUri(record?.uri) \|\| null` |
| `inferSpace(collection, record)` | private | For field in `['tracker','challenge','subject']` in that order: if the field is a string with a space: return that space iff `spaceAcceptsCollection(parseSpaceUri(space).type, collection)`, else return `null` (the FIRST space-naming parent decides; it does not keep looking). No parent names a space → `null` |

`spaceAcceptsCollection(type, collection)` (constants/spaces.js):
personal (`app.ethogram.personal`) accepts `number, time, list, dataset,
game, project, entry, folder, entryPart, folderPart` (the last two since P8.3
and P8.4, personal only; `inferSpace` never routes them: their writers pass
`privatePartSpace()` explicitly); group (`app.ethogram.group`) accepts
`challenge, challengeParticipant, number, time, list, dataset, game, project,
entry, folder, comment`. Space URIs: `at:space/{authority}/{type}/{skey}` and
records `…/{skey}/{authorDid}/{collection}/{rkey}`; `isSpaceUri(u)` is
`u.startsWith('at:space/')` (01 §3.4).

### 1.6 Connected trackers (auto-tracking)

| JS | Signature | Returns |
|---|---|---|
| `syncConnectedTracker` | `async (tracker, { history = false, records = null, capped = false } = {})` | `{ ok, capped?, changed? }` (§2.11). P10: `records`, an array of record values already read, is used in place of the read, with `!!capped` as its cap; anything not an array reads the collection as before. Since `c8fe5884` also `was`, the records as a save here found them, and when their read began (Swift: `before:`, `began:`) |
| `syncAllConnections` | private `async (trackers)` | forward-syncs every `hasConnection` tracker that isn't archived, a source at a time: each source is read once, however many trackers count it (§2.11) |
| `syncOver` | private `(tracker)` | a tracker's count has ended: what was asked of it meanwhile is counted now (§2.11) |
| `refreshConnection` | `(tracker)` | `syncConnectedTracker(tracker, { history: false })` |
| `backfillConnectedTracker` | `async (tracker)` | history sync; if ok, and the tracker is still connected as it was when asked (the same definition and `connectedAt`) → `updateTracker(tracker, { connection: { ...current connection, backfilledAt: nowIso() } })` |
| `backfillWithFeedback` | `async (tracker)` | archived → its toast, `{ ok: false }`; else toasts the result (§2.11) |
| `previewConnection` | `(connection, scale = 0)` | no agent/did/collection → `null`; else `connSvc.previewConnection(agent, did, connection, scale)` → `{ records, entries, capped }` |
| `fetchRepoCollections` | `()` | no agent or no did → `[]`; else `connSvc.listRepoCollections` (null when the read failed) |
| `fetchSampleFields` | `(collection)` | no agent, did or collection → `{ sample: null, fields: [] }`; else `connSvc.fetchSampleFields(agent, did, collection)` |
| `connectTracker` | `async (tracker, connection)` | §2.11 |
| `disconnectTracker` | `async (tracker)` | `updateTracker(tracker, { connection: undefined })` (entries kept) |
| `syncLibraryCount` | `(tracker, records, { capped = false } = {})` | P10, D-31 (§2.11): syncs a Books or Films tracker's count from records the library store just read. `cur = currentTracker(tracker?.uri) \|\| tracker`; no `cur`, `cur.value.archivedAt` set, or `records` not an array → `{ ok: false }`, nothing read; else `syncConnectedTracker(cur, { history: !!cur.value.connection?.backfilledAt, records: <each item's value when it has both value and uri, else the item; falsy dropped>, capped })` |
| `networkAccount` | `()` | P10: `agent && did ? { agent, did } : null`, the signed-in account for the writes and reads that go over the network, never the outbox (14 §3.8, §3.9). Swift: the store's `did` (§3.4) |

### 1.7 Auto-share (Bluesky accountability)

| JS | Signature | Purpose |
|---|---|---|
| `logShareContent` | private `(tracker, { note, event='log', valueScaled, share })` | `accountabilityPost({ name, substrate, event, figure: logShareFigure(cur, entries, { valueScaled: valueScaled ?? null }), note, share: share \|\| v.share \|\| null, handle: myHandle, ref: myHandle \|\| did })` → `{ message, embed, link, ogImageUrl }` |
| `maybeAutoShare` | private async `(tracker, { isNew, rkey, valueScaled, prevMaxScaled })` | §2.12. Swift: `(tracker, entry: rkey)` |
| `maybeAutoShareMilestone` | private async `(tracker, step)` | §2.12 |
| `sendWaitingShares` | private async `()` | §2.12: sends the posts that are due |
| `saveShareConfig` | `(tracker, cfg)` | `updateTracker(tracker, { share: cfg && cfg.enabled ? cfg : { ...(cfg \|\| {}), enabled: false } })` |
| `markTrackerShared` | `(trackerUri)` | `shareStore.markSharedBefore(did, trackerUri)` |
| `setAutoShareEnabled` | `(enabled)` | `savePreferences({ autoShareEnabled: !!enabled })` |
| `isAutoShareEnabled` | `()` | `preferences.value.autoShareEnabled !== false` |
| `setHaptics` | `(enabled)` | `savePreferences({ haptics: !!enabled })` |
| `setUnits` | `(system) → Promise` | P8.1, D-24. `system` not in 07 `SYSTEMS` (`'metric'`, `'imperial'`) → `Promise.resolve()`, nothing written; else `savePreferences({ units: system })`, whose `set()` re-points the units viewer (§2.27) |
| `previewTrackerShare` | `(tracker, { share, visibility } = {})` | `content = logShareContent(tracker, { share })`; payload `{ kind:'log', subject: tracker?.uri, trackerUri: tracker?.uri, message, embed, link, ogImageUrl }`; `if (visibility === 'public' \|\| visibility === 'unlisted') payload.visibility = visibility`; `openBskyCompose(payload)`. No cadence/first-run bookkeeping |

### 1.8 Entry actions (one row per export)

Common record skeleton for every entry: `{ $type: 'app.ethogram.entry',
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
| `logNumber` | `async (tracker, value, opts = { op?, date?, note?, presetNote? }) → {ok}` | `!usesDayRkey` → `{ok:false}` silently; `refuseArchived`; connected → toast "It logs itself…"; then (after computing the `op: 'add'` sum) `checkGuardrail` on the final value (the passed tracker as its fifth argument since P8.1, §2.9) → toast its message, `{ok:false}`, nothing written. The record's note: `note`, else the day's own, else `presetNote` (00 C-257) | upsert by date (`upsertEntryByDate`) of `{rkey, value: record}` | put `entry/<deterministicEntryRkey(uri,date)>` | `maybeAutoShare(tracker, {isNew: no prior entry that date, rkey, valueScaled: next, prevMaxScaled: allTimeMaxScaled(priorList)})` |
| `applyPreset` | `(tracker, preset, note) → Promise` | `!preset \|\| preset.value == null` → resolved | via `logNumber(tracker, preset.value, { op: preset.op === 'add' ? 'add' : 'set', note: the trimmed note, presetNote: preset.note })` | | |
| `clearDay` | `async (tracker, date?, { own? }) → the entries deleted` (web D-59) | `!usesDayRkey` → `[]`; connected → `[]` (silent) | remove every entry of the date, those a log of this day replaced in view since the load included; `_counterState.delete(uri::d)` | delete `entry/<dayRkey>` and each other's rkey (space = `spaceOf(tracker)`) | `own: true`: only `entry/<dayRkey>`, and the others are back in view |
| `editDay` | `async (tracker, date, value, opts = { note? }) → {ok}` | `!usesDayRkey` → `{ok:false}`; connected → toast + `{ok:false}`; guardrail (with the tracker, as `logNumber`'s). NO archived check on a day that has an entry; a day with none is a log, refused as `logNumber` refuses it (00 C-304) | upsert | put day rkey | no auto-share |
| `tapToggle` | `(tracker, entries, opts = { note? })` | | `today = todayValueScaled(entries) \|\| 0`; `haptic(today >= 1 ? 'light' : 'medium')`; `today >= 1 ? clearDay(tracker) : logNumber(tracker, 1, { note })` | | |
| `untapToggle` | `(tracker, entries)` | | `clearDay(tracker)` | | |
| `stepCounter` | `(tracker, delta = 1, opts = { date?, note? }) → Promise<{ok, value?}>` | `!usesDayRkey`, archived, connected (toast) → `{ok:false}` | §2.13 (the day keeps its note unless one is given) | put day rkey (coalesced) | auto-share on a new day only |
| `addTimeEntry` | `async (tracker, { startedAt, endedAt, category, note, durationSeconds }) → {ok, rkey}` | substrate !== 'time' → `{ok:false}`; archived; invalid dates → `{ok:false}` | append + sort | put `entry/<TID>` | `maybeAutoShare(tracker, { isNew: true, rkey })`. Does NOT recompute `timerConflicts` |
| `editTimeEntry` | `async (tracker, entry, { startedAt, endedAt, category, note }) → {ok}` | no `entry.rkey` → `{ok:false}`; invalid dates → `{ok:false}`. NO archived check | replace by rkey; recompute `timerConflicts` | put same rkey | |
| `deleteTimeEntry` | `async (tracker, entry)` | no rkey → return | filter by rkey; recompute `timerConflicts` | delete rkey (space of tracker) | |
| `addListEntry` | `async (tracker, { text, title, choice, date, images }) → {ok, rkey}` | trimmed text and choice both empty → `{ok:false}`; archived | append + sort | put TID | `maybeAutoShare(tracker, { isNew: true, rkey })` |
| `editListEntry` | `async (tracker, entry, { text, title, choice, images }) → {ok}` | no rkey; resulting body and pick both empty → `{ok:false}` | replace by rkey | put same rkey | |
| `deleteListEntry` | `async (tracker, entry)` | no rkey → return | filter | delete rkey | |
| `addRow` | `async (tracker, { fields, date, note, images }) → {ok, rkey}` | archived; no field with `key != null` → `{ok:false}`; 08 `fieldPrivacy.splitRow(cur, rows)` → `{ entryFields, partFields }`; private values with no part space (or `partFor` null) → `sayUnsavedPrivate(unsavedPrivateWords(cur, keys))` and, with no public field left, `{ok:false}`; `refusesPublicRow(record, undefined)` → `{ok:false}` | append the row (joined with its part row when there is one) + sort; `entryParts = withPartRow(...)` | ONE `enqueueBatch`: put `entry/<TID>` (`fields: entryFields`), then (with a part) put `entryPart/<same TID>` in `privatePartSpace()`, `after: true`, `base: null` | `maybeAutoShare(tracker, { isNew: true, rkey })`. Returns `{ ok, rkey }`, never the part |
| `editRow` | `async (tracker, entry, { fields, note }) → {ok}` | no rkey. A row with a part (`splitBaseRow(stored, entry).part`) or a form with a private column → `editSplitRow` (§2.26). Else as before, plus: a record carrying `route` asks `refusesPublicRow(record, undefined, priorRoute)` first | replace | put same rkey (`priorRoute` passed) | |
| `deleteRow` | `async (tracker, entry)` | no rkey | filter; `part = knownPart(...)` (from the stored row, else the passed one); a held row with a part, a private column, private routes or a public route is remembered (`rememberDeletedRow`, joined with its part); with a part, `entryParts = withoutPartRow(...)` | ONE `enqueueBatch`: delete `entry` (space of tracker), then, ONLY when the store holds the part in the personal space, delete `entryPart` (`after: true`, `base: part.value ?? null`). Never a blind part delete | |
| `startGameSession` | `async (tracker, { opponent, date }) → {ok, rkey}` | archived | upsert by rkey (`putGameSession`) | put TID | |
| `addGameRound` | `async (tracker, session, round) → {ok}` | session not in state → `{ok:false}` | rounds + total | put same rkey | |
| `editGameRound` | `async (tracker, session, index, round) → {ok}` | idem | | | |
| `deleteGameRound` | `async (tracker, session, index) → {ok}` | idem | re-index | | |
| `endGameSession` | `async (tracker, session, { result }) → {ok}` | idem | endedAt + result | | `maybeAutoShare(tracker, { isNew: true, rkey: session.rkey })` |
| `setGameResult` | `async (tracker, session, result) → {ok}` | idem | result only | | |
| `setGameOpponent` | `async (tracker, session, opponent) → {ok}` | idem | opponent only | | |
| `deleteGameSession` / `cancelGameSession` | `async (tracker, session)` | no rkey → return | filter | delete | |
| `logGameSession` | `async (tracker, { rounds, opponent, result, date }) → {ok, rkey}` | archived | upsert | put TID | `maybeAutoShare(tracker, { isNew: true, rkey })` |
| `restoreEntry` | `async (tracker, entry)` → `undefined`, or `restoreSplitRow`'s `{ ok }` on the split path (no caller reads it; Swift returns `Void`) | no rkey/value, or rkey already present → return. `entry.part`, a remembered row with a part, or a dataset entry of a form with a private column → `return restoreSplitRow(...)` (§2.26). Else a record with `route` asks `refusesPublicRow(entry.value, undefined, priorRoute)` → return | append, sort by `byEntryTime`; recompute conflicts only when `entry.value.trackerKind === 'time'` | put `entry.rkey` with `entry.value` (`priorRoute`) | |
| `setEntryVisibility` | `async (tracker, entry, visibility) → {ok}` | no rkey/value → `{ok:false}`; already that visibility → `{ok:true}` no write. A row with a part or a form with a private column: compares and puts the STORED public record (`publicValueOf(splitBaseRow(...))`) with the new visibility, after `refusesPublicRow(record, prior, priorRoute)` → `{ok:false}`; the part is untouched and the store keeps the joined row with the new visibility. Any other row: already that visibility → `{ok:true}`; a record with `route` asks `refusesPublicRow(record, undefined, priorRoute)` → `{ok:false}` (asked before anything changes) | `vis = visibility === 'public' ? 'public' : 'unlisted'` | put same rkey (`prior`, `priorRoute` on a split row; `priorRoute` alone on any other); never a part op | |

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
| `toggleMilestone` | `(tracker, milestoneId) → Promise` | archived (`refuseArchived`, so it toasts `This tracker is archived. Unarchive it to log.`) → `{ok:false}`; an id that matches no row still rewrites the record unchanged (fresh `updatedAt`, haptic `'light'`); linked target → toast 'This milestone completes automatically from its linked tracker.' `{ok:false}`; `haptic(becomingDone ? 'medium' : 'light')`; flip `done`, `doneAt = !m.done ? nowIso() : undefined`; putProject; if becoming done → `maybeAutoShareMilestone(cur, milestoneId)` |
| `addMilestone` | `(tracker, title)` | append `{ id: generateRkey(), title, done: false, order: nextStepOrder(ms) }`, one past the greatest `order` drawn (05; no trim, no archived check) |
| `addLinkedMilestone` | `(tracker, { trackerUri, title })` | no trackerUri → `{ok:false}`; refuseLink → `{ok:false}`; append `{ id, title, trackerUri, order: nextStepOrder(ms) }` |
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
| `createTracker` | `async (substrate, fields, opts = { space? }) → tracker` | §2.15 (P8.1, P8.3, P8.6: the record passes `cleanMeasure`, `cleanFieldPrivacy` and `cleanRoutes` first) |
| `copyTracker` | `async (substrate, record, source, opts = { visibility?, space? }) → tracker` | §2.15 (P8.6: a copy of someone else's tracker, Track this too, drops `routes`; P9.3: a goal with a plan restarts, its dates moved from its `startDate` (else the source's `createdAt`) to start today, and any other goal's `startDate` moves to today; a connection, a Books or Films tracker's too, is re-stamped, §2.11) |
| `updateTracker` | `async (tracker, fields)` | §2.15 (the same three backstops; a form's `entryMode` stays as created) |
| `cleanPrompt` | private `(record)` | `text = record.prompt == null ? '' : clampText(record.prompt, 120)`; set or delete |
| `recordReached` | `async (uri, reached)` | the current record with `reached` replaced (no key when the list is empty), state, snapshot and one put; `updatedAt` as it was, since the trackers load in its order and reaching a goal isn't an edit (web P21.3; §2.24) |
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
| `createFolder` | `async (fields = {}) → folder \| null` | public repo always. `record = { $type: folder, visibility: 'unlisted', members: [], ...fields, createdAt: t0, updatedAt: t0 }`. Members naming no space URI → `members = reachableMembers(record.members, null)`, as before. Else (P8.4) 08 `areas.splitMembers(uriList(members), { partSpace: privatePartSpace() })`: `members = folderMembers`, the ones it dropped said (`sayAreaLeftOut(group ones, personal ones, 'unavailable')`), and with `part === 'put'` a part row `{ uri: folderPartUri(partSpace, uri), cid: null, rkey, space: partSpace, value: folderPartFor(uri, partMembers, { now: t0 }) }`. `refusesPublicFolder(record, rkey)` → `null`, nothing changed. Row `{ uri: at://did/folder/rkey, cid: null, rkey, value }` prepended (and the part row into `folderParts`); persist; ONE `enqueueBatch`: put folder, then (with a part) put folderPart (`after: true`, `base: null`) |
| `createArea` | `async ({ name, description, members = [] } = {}, { quiet = false } = {}) → folder \| null` | §2.28 |
| `seedArea` | `async ({ name, description, draft, system } = {}) → { folder, created }` | §2.28 |
| `setAreaMembers` | `async (folder, order) → { ok, refused }` | §2.28 (the ONE write of an area's whole ordered member list) |
| `updateFolder` | `async (folder, fields = {}) → { ok, refused } \| undefined` | Not an area (a group's descriptor folder) → as before: `writeFolderRaw(cur, fields)`. An area: §2.28 |
| `toggleFolderMember` | `(folder, memberUri) → Promise<{ ok, refused } \| undefined>` | §2.28 (an area's joined order, or a plain folder's raw members as before) |
| `deleteFolder` | `async (folder) → { folder, part } \| undefined` | Not an area → as before (filter; delete with `spaceOf(folder)`; `undefined`). An area: §2.28 |
| `restoreArea` | `async ({ folder, part } = {}) → folder \| null` | §2.28 (Undo of an area's delete) |
| `createChallenge` | `async (fields = {}, opts = { space? }) → challenge` | `record = reachableTemplate({ $type, visibility: 'public', ...fields, createdAt, updatedAt }, space)`; space → `visibility = 'unlisted'`; uri space-form or public; prepend; put with space |
| `updateChallenge` | `async (challenge, fields = {})` | merge, reachableTemplate(spaceOf(cur)), replace, put with spaceOf(cur) |
| `deleteChallenge` | `async (challenge)` | filter; delete with spaceOf(challenge); then `dropFromAreas(challenge.uri)` (P8.4, §1.21) |
| `joinChallenge` | `async ({ challengeUri, trackerUri, substrate, joinedVia, displayName }) → participation \| null` | §2.16 |
| `joinChallengeByClone` | `async (challenge, displayName) → tracker \| null` | §2.16 |
| `leaveChallenge` | `async (challengeUri)` | find participation by `value.challenge`; none → return; filter; delete with spaceOf(mine); then, when `state.challenges` doesn't hold that challenge (someone else's), `dropFromAreas(challengeUri)` (P8.4: one of your own stays in your areas) |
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
| `getBskyProfileRecord` | `async () → value \| null` | `svc.loadBskyProfileRecord(agent, did)` (`app.bsky.actor.profile/self`); null: there is none; a failed read throws |
| `importBskyProfile` | `async () → { ok, empty?, refused? }` | a failed read throws, nothing written; none → `{ ok:false, empty:true }`; copy truthy `displayName`, `description`, `avatar`, `banner` (blob refs as is); `saveProfile`; `{ ok: res?.ok !== false, refused: res?.ok === false }` |
| `saveProgress` | `async (fields = {})` | no did → return; not known and `confirmSingleton` false → return QUIETLY (no toast); merge like preferences |
| `equipBadge` | `(badgeId)` | `saveProgress({ equippedBadge: badgeId \|\| '' })` |
| `markLevelClaimed` | `(level)` | `saveProgress({ claimedLevel: Math.max(0, Math.floor(level) \|\| 0) })` (never above the level other people see: 11 §2.11) |
| `markLevelSaid` | `(level)` | no did → nothing; `set({ levelSaid: Math.max(0, Math.floor(level) \|\| 0) })`; persist: this device's own mark, in the snapshot and never a record |
| `recordReferral` | `async (referrerDid, via = 'link') → { ok, reason? }` | §2.20 |
| `resolvePendingReferrer` | private async | §2.20 |
| `acceptReferral` | `async () → { ok, reason }` | §2.20 |
| `declineReferral` | `()` | `clearPendingRef(); set({ pendingReferrer: null })` |
| `completeOnboarding` | `async ()` | `savePreferences({ onboardedAt: nowIso() })` |
| `seedOnboarding` | `async (items = [], groups = []) → tracker[]` | §2.20 (each group an area since P8.4: `createArea`, quiet, no icon) |
| `getQuickLog` | `()` | `normalizeQuickLog(state.preferences?.value?.quickLog)` |
| `saveQuickLog` | `(next) → Promise` | not known → fire `singletonReady('preferences')` (toast) and resolve WITHOUT writing; else normalize, keep folder items and items whose uri is public, folder children likewise, `removed` filtered to public; `savePreferences({ quickLog: { items, removed } })` |
| `quickLogMode` | `(uri)` | `modeFor(getQuickLog(), uri)` |
| `setQuickLogMode` | `async (uri, mode)` | not known and not ready → return; `saveQuickLog(applyMode(getQuickLog(), uri, mode))` |

### 1.14 Check-in setup (`app.ethogram.checkins/self`)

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

### 1.15 Check-in occurrences (`app.ethogram.checkin/<id>-<date>-<n>`)

| Export / private | Signature | Behaviour |
|---|---|---|
| `occurrenceRkeyOf(occ)` | private | string → itself; else `occ?.rkey \|\| null` |
| `currentOccurrence(rkey)` | private | find in `checkinRecords` by rkey (undefined for falsy rkey) |
| `putOccurrence(rkey, value)` | private async `→ Row` | §2.19 |
| `enqueueOccurrence(rkey, record)` | private async | §2.19 |
| `noteOccurrencesSeen(records, local)` | private | §2.19 |
| `isOccurrencePut(op)` | private | `op.type === 'put' && !op.space && op.collection === checkin` |
| `isRecordNotFound(e)` | `utils/recordNotFound.js` | `code` or `error` is `'RecordNotFound'`, or the message matches `/could not locate record\|record not found/i`; never the status alone (00 C-250); `isRecordMissing(e, rkey, list)` asks the collection's list about a 404 that doesn't say (00 C-263) |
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
| `getDefaultVisibility()` | `healthData.startsAs(preferences?.value, { known })` (D-35): Public when never set; `unlisted` until a whole load has said whether there is a preferences record |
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
| `foldersContaining(uri)` | folders whose raw `members` include uri (nothing outside the store reads it at `ddecb23`: the screens use `areasContaining`) |
| `participationForChallenge(uri)` | my participation or null |
| `challengeSelfProgress(challenge)` | no uri/value, not joined, or bound tracker missing → null; else `challengeProgressFor(v, tracker, entriesFor(tracker.uri), { substrateOf, deriveGoalStatus })` |
| `entriesFor(uri)` | entries or `[]` |
| `trackerByUri(uri)` | current tracker or undefined |
| `trackersReady()` | `status === 'ready'` |
| `canReference`, `spaceOf`, `isLocalClock`, `PROMPT_MAX` | see above |
| `privatePartSpace()`, `getPartsState()`, `usePartsState()`, `goalHeld(tracker, entries?)` | §1.20 (P8.3) |
| `getAreaPartsState()`, `useAreaPartsState()`, `folderPartOf(folder)`, `areaGateFor(folder)`, `areaMembersOf(folder, { challenges })`, `areasContaining(uri)` | §1.21 (P8.4) |
| `routeWriteState(tracker)`, `useRouteWriteState(tracker)`, `heldEntryRkeys()` | §1.22 (P8.6) |

### 1.17 The other stores

**`outbox.js`** (IndexedDB `tracker-outbox-v2`, store `ops`, keyPath `key`, version 1):

The store stamps `since` and `versions` on its ops before `addOp`/`addOps`,
and one write's ops go in one `addOps` transaction. It stores whole op
objects, so every field the store adds rides in it opaquely. What the browser
won't store (a full disk, no IndexedDB, a lost connection) is held in memory,
all of one `addOps` or none, and laid over what is stored by every read, so it
is sent like the rest (iOS: C-241).

| Export | Signature | Behaviour |
|---|---|---|
| `opKey` | `(did, collection, rkey, space = null) → string` | `` space ? `${did}::${space}::${collection}::${rkey}` : `${did}::${collection}::${rkey}` `` |
| `addOp` | `async (op)` | `put` (replace by key) |
| `addOps` | `async (ops)` | empty → return; all puts in ONE transaction |
| `isStored` / `store` | `() → bool` / `async () → bool` | is everything queued stored; `store` tries again |
| `deleteOpIf` | `async (key, op)` | in one readwrite transaction: get; none → nothing; `same = (op?.id != null \|\| cur.id != null) ? cur.id === op?.id : cur.ts === op?.ts`; same → delete |
| `getOps` | `async (did) → op[]` | all ops, filtered `o.did === did`, sorted `a.ts - b.ts` (stable over IndexedDB's key order, so ties are key-ascending) |
| `getOp` | `async (key) → op \| undefined` | |
| `countOps` | `async (did) → n` | how many `getOps(did)` would give (the web asks the database for the number, and reads the queue only while this page holds something it wouldn't store) |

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

**`spaceStore.js`**: state `{ status: 'idle'|'checking'|'ready'|'unsupported', supported: false, reason: null|'backend'|'pds', personal: null, groups: [{ uri, authority, skey, mine }], membersBySpace: { uri: [{ did, read, write }] }, membersRead: { uri: bool }, labelsBySpace: { uri: name|null }, busy: false, error: null, errorStatus: null }`. Private: `agent`, `did`, `oauthClient`, `loadedFor`, `gen`, `nameReads` (space → the read of its name under way). Cache key `tracker-spaces-<did>` holding `{ supported, personal, groups, labelsBySpace }`, the names only of the groups that have one.

| Export | Signature | Behaviour |
|---|---|---|
| `subscribeSpaces(l)` / `getSpaceState()` / `useSpaces()` | | |
| `allSpaceUris()` | `→ string[]` | `[personal, ...groups.map(g => g.uri)].filter(Boolean)` (personal first) |
| `initSpaces` | `async (client, did)` | needs `client.agent` and did; sets oauthClient/agent/did; same DID → return; `loadedFor = did`; cache → `set({ supported: !!c.supported, personal, groups, labelsBySpace, status: c.supported ? 'ready' : 'checking' })` (a kept no is asked about again at each launch, so until then nothing is known: `c8fe5884`, C-332), else `set({ status: 'checking' })`; `await refreshSpaces()`. An address or a name in the cache that isn't `isSpaceUri` is left out: an earlier build kept it in the alpha's form (C-290) |
| `resetSpaces` | `({ forgetCache = false })` | forget cache when asked; `gen++`; clear agent/did/client/loadedFor and `nameReads`; `spaces.resetSupportCache(did)`; reset state to idle defaults. Swift forgets the support only with `forgetCache`: nothing on the web calls it without, and here a switch does, which there only opens the page anew |
| `forgetSpacesCacheOf` | `(did)` | P9.1. Falsy or the bound DID → nothing; else remove `tracker-spaces-<did>` and `spaces.resetSupportCache(did)` (signing out of another account, §2.30) |
| `refreshSpaces` | `async ({ force = false }) → { answered, listed }` | §2.23 |
| `ensurePersonalSpace` | `async () → uri \| null` | needs supported; existing → it; `busy`; `spaces.ensurePersonalSpace(agent, did)`; success → `personal`, cache; failure → `busy:false, error`, toast 'Couldn’t create your private space.' (`'error'`), null |
| `createGroup` | `async ({ name, description, members = [] }) → uri \| null` | gone from both since 25 December 2026: `createGroupSteps` makes every group (update log). It was: supported; busy; `spaces.createGroupSpace`; prepend `{ uri, authority, skey, mine: true }`; label when name; failure → toast 'Couldn’t create the group space.' |
| `createGroupSteps` | `async ({ name, description, members = [] }, resume = null) → { uri, failed, pending, named, error, unsupported?, stale? }` | §2.23 |
| `nameGroup` | `async (space, { name, description }) → bool` | trimmed name required; `writeSpaceDescriptor`; label = trimmed; failure → toast 'Couldn’t name the group.' false |
| `loadSpaceLabel` | `async (space) → name \| null` | no `space`, no `oauthClient` (not initialised), or cached (`!== undefined`) → cached `\|\| null`; a read under way → that one; read; set `name \|\| null`; cache. No name stands until the next launch; an error → null and nothing set, so whoever shows the group next asks again |
| `loadMembers` | `async (space) → members` | your own space → `spaces.listMembers(agent, space)`, else `spaces.readPublishedMembers(client, space)` (03 §2.8.2); → `membersBySpace[space]` and `membersRead[space] = true`; none published, or a failure → `[]` and `false`, no toast |
| `addMember` | `async (space, memberDid, access = { read: true, write: true }) → bool` | `spaces.putMember`; merge into list; failure → toast `e.message \|\| 'Couldn’t add that member.'` |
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
| `forgetCheckinDeviceAccount` | `(did, { keepSubscription = false } = {})` | falsy → nothing; remove the three keys; `forgetPushAccount(did)`; `keepSubscription` (P9.1: another account signed in here may be the one this browser's subscription reminds) → refresh the snapshot if bound to that DID, and stop; else start `dropDeviceSubscription()` (tracked in `_dropping`) and refresh the snapshot if bound to that DID |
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

**`shareStore.js`**: key `tracker-share-<did>`, value `{ counts: { uri: n }, posted: { uri: true }, milestones: { 'uri::event': true }, waiting: { 'uri::event': { uri, event, entry?, step?, day, post } } }`; anything that isn't a ledger, or a map that isn't one, reads as empty. `holdShare(did, uri, event, share)` holds a post that is due (one held already keeps its `post`, the Bluesky rkey), `waitingShares(did)` lists them, `dropShare(did, uri, event)` lets one go (Swift: `ShareLedger.Waiting`, `hold`, `waiting(did:)`, `drop`).

| Export | Signature | Behaviour |
|---|---|---|
| `bumpAndShouldShare` | `(did, uri, every = 1) → { count, fire }` | missing did/uri → `{ count: 0, fire: false }`; `n = (counts[uri] \|\| 0) + 1`; write; `step = Math.max(1, Math.floor(every) \|\| 1)`; `fire: n % step === 0` |
| `hasSharedBefore` / `markSharedBefore` | `(did, uri)` | `posted[uri]` |
| `hasFiredMilestone` / `markMilestone` | `(did, uri, event)` | `milestones['uri::event']` |

**`toastStore.js`**: `pushToast(message, type = 'info', ttl = 3500, action = null, { dismissible = true } = {}) → id` (ids from 1); `dismissToast(id)`; `holdToast(id, held)`; `toastShowing(id) → bool`; `export const ACTION_TTL = 8000`; `export const LEAVE_MS = 160`; `useToasts()`. `type`: `'info' | 'success' | 'error'`; `action`: `{ label, onAction }`. A toast in the list is `{ id, message, type, action, dismissible }`, plus `leaving: true` once dismissed (PR #167).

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
- `dismissToast(id)` (the close button, the timer, the store) clears the
  clock's timer and the clock. Then, when the id is already leaving
  (`leaving`, a `Map<id, timer>`) or not in the list → nothing more (never
  dismissed twice). Else the toast is replaced by `{ ...t, leaving: true }`
  (a new list, listeners told) and a `LEAVE_MS` (160 ms) timer removes it
  (a new list again). The timer, not the fade-out animation's end, takes
  it out, so a tab in the background or reduced motion never leaves one
  behind.
- `toastShowing(id)`: the toast is in the list and not `leaving` (gone the
  moment it is dismissed, timed out or closed). The store uses both for the
  one dropped-write toast (§1.18): a toast on its way out counts as gone, so
  the next drop starts a new count.
- The app (11's Toaster) draws a leaving toast fading out (`toastOut` over
  10's `--dur-fade`), inert and hidden from assistive tech, and leaves it
  out of the band and the hold height.

**`celebrationStore.js`**: state `{ pending: null | { ...payload, id }, held: false, retracted: null }`; `celebrate(payload) → id` (id = ++seq; while held → stored in `deferred`, replacing any earlier deferred; the id is returned either way); `retractCelebration(id)`; `clearCelebration()`; `holdCelebrations() → release` (nested counter; first hold sets `held`; release idempotent; last release → `held: false, pending: deferred || state.pending`, deferred cleared); `getCelebration()` (the state outside React); `useCelebration()`, `useCelebrationsHeld()`.

- `retractCelebration(id)` takes back a completion (an undo, a write the
  server refused and the store reverted): `id == null` → nothing; the
  deferred one → `deferred = null`, no notify; the pending one →
  `pending: null`; else (already said) → `retracted: id`, which tells the
  celebration toast to come down if it is the one showing
  (`app/effects/Celebration.jsx`). `retracted` is never cleared; it holds the
  last id taken back. Called by `app/effects/GoalWatcher.jsx` (11).

**`groupStore.js`** (D-34; `docs/GROUPS.md`): state `{ status: 'idle'|'off'|'waiting'|'loading'|'ready'|'error', reason: null|'backend'|'pds', grant, mine: [did], invites, invitesState, groups: { did: GroupEntry }, asked: { did: when }, events: [{ type: 'group_admitted', group, at }], declined: { did: when }, host: undefined|null|{…}, handles, discover: { state, list } }`. Private: `client`, `agent`, `did`, `loadedFor`, `gen`, `inboxMade`. Cache key `tracker-groups-<did>` holding `{ mine, groups: { did: { did, handle, profile, trackerSpace, lastCount } }, asked, events, declined }`: only the groups in `mine`, the newest 20 events, and never a roster, a session, a request or an invite.

| Exports | In Swift (`AtGroupStore`, §3.8) |
|---|---|
| `useGroupStore`, `getGroupState`, `subscribeGroups(l)`, `knownGroupDids()` | the observed properties, `onChange(_:)`, `isKnown(_:)` |
| `initGroups`, `resetGroups`, `forgetGroupsCacheOf`, `refreshGroups` | `initialize(did:)` and `start(did:)`, `reset(forgetCache:)`, `forgetCache(of:)`, `refresh()`; `recheck()` and `cameToFront()` have no web counterpart |
| `resolveGroupRef`, `loadProfile`, `loadRoster`, `loadMembers`, `loadSession`, `loadRequests`, `loadPolicy`, `loadDeclared`, `loadInvitesSent`, `loadHost`, `loadGroup`, `loadDetail`, `loadDiscover` | `resolve(_:)`, `loadListed(_:)` for `loadDeclared`, `loadOwnRoster(_:)` for the web's `loadRoster` and `loadRoster(_:)` for it and `loadMembers` in one; `loadMemberCounts()`; the rest by the same names |
| `joinGroup`, `withdrawRequest`, `confirmGroup`, `leaveGroup`, `declineGroupInvite`, `startGroup`, `deleteWholeGroup`, `dismissEvent` | `join`, `withdrawRequest`, `confirm`, `leave`, `declineInvite`, `startGroup`, `deleteGroup`, `dismiss` |
| `signInAsGroup`, `signOutOfGroup`, `saveGroupProfile`, `setJoinPolicy`, `admit`, `deny`, `setRoles`, `removeFromGroup`, `invitePeople`, `revokeInviteSent`, `setUpTracking`, `saveRole`, `removeRole`, `saveRule`, `removeRule`, `setRuleOrder`, `setProfilePublic`, `setTrackingRoles`, `setListed` | `signIn(asGroup:)`, `signOut(ofGroup:)`, `saveProfile`, `remove(_:_:)`, `invite`, `revokeInvite`, the rest by the same names |

**`notificationStore.js`**: state `{ items: [], appItems: [], groupItems: [], lastSeen: 0, loading: false, failed: false }`; key `tracker-notif-seen-<did>` (stringified ms).

| Export | Behaviour |
|---|---|
| `tsOf(n)` | `new Date(n?.indexed_at \|\| n?.created_at \|\| 0).getTime()` |
| `initNotifications(did)` | falsy or same → no-op; set `_did`, `lastSeen = readSeen(did)`; `refreshNotifications()` |
| `refreshNotifications()` | no did, or no AppView → return, saying nothing; offline → `failed: true`, return (items kept); `loading: true`; `res = await loadNotificationsResult(did, 50, blockedDids())`; DID changed → drop; ok → `appItems`, `{ loading: false, failed: false }`, else `{ loading: false, failed: true }` (items kept) |
| (`subscribeGroups`) | `groupNotifications(getGroupState())` → `groupItems`, unless every row's `key` and `group_name` are as they were. `items` is `appItems` with no group rows, else both, newest first (Swift: `setGroupRows(_:)`) |
| `markAllRead()` | no DID bound → no-op; `newest = items.reduce((m, n) => Math.max(m, tsOf(n)), lastSeen)`; write; set |
| `unreadCount(items, lastSeen)` | count `tsOf(n) > lastSeen` |
| `useNotifications()` | hook: the whole state (Swift: the observed properties) |

**`onboardingStore.js`**: `{ open: false }`; `openOnboarding()`, `closeOnboarding()`, `useOnboarding()`.

**`uiStore.js`**: `openBskyCompose(payload = {})` → handler present: call it; else queue (cap `MAX_QUEUED = 5`, oldest dropped). `setBskyComposeHandler(fn)` → set (non-function → null); when set, drain the queue in order. `pendingBskyCompose()` → queue length. Payload: `{ kind: 'log' | 'challenge' | 'invite', message, mentions?: [{ did, handle }], embed?, link?, ogImageUrl?, trackerUri?, firstRun?, subject?, visibility? }`.

**`router.js`**: `setNavigator(fn)`, `getNavigator()`, `setLocation(loc)`, `getLocation()`. Swift: not ported into TrackerKit (app-target router, §3.9).

**`loadErrorStore.js`** (11's `LoadErrorCenter`): `useLoadErrorCard(active)`
counts a screen's own failed-load card while it is up; `useLoadErrorCardShown()`
is true while any is. The tracker store does not import it; the two meet only
in `LoadErrorPrompt` (§1.2 consumers).

**`libraryStore.js`** (P10, D-31; 14's `LibraryStore`, 14 §2.10 and §3.9 own
its behaviour). Bookhive's and Popfeed's records, read whole from your repo
for a Books or Films page and its sheet: network only, never persisted,
kept for the session. State is one entry per `` `${did}::${id}` `` (`id`
`'books'` or `'films'`), `{ status: 'idle', records: null, capped: false,
error: null, loadedAt: null }` until read (a read adds `refreshing`, true
while it runs), `status` one of `idle`, `loading`, `ready`, `error`,
`offline`; in-flight reads are shared by key.
Where it meets this store:

| It calls | For |
|---|---|
| `networkAccount()` (§1.6) | the account it reads and writes as; `null` → `useLibrary` reads the empty entry, `loadLibrary` resolves `null`, `saveLibrary` answers `{ ok: false, error: 'Signed out' (code OAUTH_SESSION_MISSING) }` |
| `getTrackerState().trackers` | after each read, the trackers to count: not in a space, not archived, `libraryOf(t) === id` |
| `syncLibraryCount(t, records[lib.collection], { capped })` (§1.6, §2.11) | each of those trackers, from the whole records of the counted collection (Bookhive's books; Popfeed's diary) |

`resetLibraries()` sets the state to `{}`, clears the in-flight map and
notifies. The web calls it from `useAuth`'s sign-out (`signOutEverywhere`,
after `resetSpaces({ forgetCache: true })`); a switch reloads the page, so
the web never needs it there. Swift: §3.10 resets it on sign-out and on a
switch (`StoreSignOut`).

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
- A transient failure (retryable) is no refusal, nor is an unclear answer
  (§2.4): the op stays queued.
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

Each of these 55 mutations (49 at `71efad6`; the six areas and import
ones are P8.4 and P8.6) returns before any `set()`, `persist()`,
`enqueue`, haptic or toast, with what its callers already take for a refusal:

| Returns | Mutations |
|---|---|
| `{ ok: false }` | `logNumber`, `editDay`, `addTimeEntry`, `editTimeEntry`, `restoreClock`, `addListEntry`, `editListEntry`, `addRow`, `editRow`, `startGameSession`, `logGameSession`, `setEntryVisibility`, `likeSubject` |
| `Promise.resolve({ ok: false })` (the synchronous ones) | `tapToggle`, `stepCounter`, `toggleMilestone`, private `putProject` |
| `{ ok: false, refused: [] }` | `setAreaMembers` |
| `Promise.resolve({ ok: false, refused: [] })` (synchronous) | `toggleFolderMember` |
| `{ folder: null, created: [] }` | `seedArea` |
| `{ ok: false, written: [], skipped: [], routes: 'none' }` | `importWorkouts` |
| `null` | `startClock`, `createTracker`, `createFolder`, `createArea`, `restoreArea`, `createChallenge`, `joinChallenge`, `joinChallengeByClone`, `postComment`, `createDashboard`, `createWidget`, `updateWidget` |
| `[]` | `seedOnboarding`, `clearDay` (web D-59) |
| `undefined` | `deleteTimeEntry`, `deleteListEntry`, `deleteRow`, `deleteGameSession` (= `cancelGameSession`), `restoreEntry`, `updateTracker`, `deleteTracker`, `updateFolder`, `deleteFolder`, `updateChallenge`, `deleteChallenge`, `leaveChallenge`, `followUser`, `unfollowUser`, `unlikeSubject`, `blockUser`, `unblockUser`, `updateDashboard`, `deleteDashboard`, `deleteWidget` |

The rest refuse signed out without a guard of their own:

- **Through a guarded callee**: `applyPreset` (`logNumber`); `untapToggle`
  (`clearDay`); `copyTracker` (`createTracker`, `null`); `setGoal`,
  `clearGoal`, `toggleArchive`, `setVisibility`, `setTrackerPrompt`,
  `setTrackerEngagement`, `saveShareConfig`, `connectTracker`,
  `disconnectTracker` (`updateTracker`); `reorderWidgets` (`updateDashboard`); every milestone edit (`addMilestone`,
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
  `setHaptics`, `setUnits` (after its own system check), `setDefaultEngagement`,
  `setDefaultVisibility`, `setShowStreak`), `saveProgress` (`equipBadge`, `markLevelClaimed`),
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
calls 67 of them (62 at `71efad6`, plus `setAreaMembers`, `createArea`,
`seedArea`, `restoreArea` and `setUnits`; `toggleFolderMember` and
`importWorkouts` are not in its list) against the bundled store with no account and asserts each
return value, that the state object is unchanged, that the outbox is empty and
that nothing was toasted (§5.25).

### 1.20 Private parts: the store's plumbing (P8.3, P8.4)

The rules of what is private live in 08 (`fieldPrivacy`, `areas`); this is
every store function that routes, stamps, orders, decides or holds a part.
Areas' own writers and selectors (§1.21, §2.28) and the import (§1.22,
§2.29) call the functions below.

**Where a part goes, and what the screens may assume**

| JS | Signature | Behaviour |
|---|---|---|
| `privatePartSpace()` | exported `→ spaceUri \| null` | No account → null. `sp = getSpaceState()`; `!sp.supported` → null; `p = parseSpaceUri(sp.personal)`; null unless `p.type === app.ethogram.personal`, `p.authority === did` and `!p.collection`; then `isPersonalSpaceUri(p.spaceUri, did) ? p.spaceUri : null`. The store never makes the space (settings' Save and New tracker call `ensurePersonalSpace`) |
| `partsUnreachable(sp)` | private `→ bool` | `!sp` → false; `status === 'unsupported'` → `reason != null` (a probe with no answer is not a "no"); else `status === 'ready' && supported && !personal && !error` |
| `getPartsState()` | exported `→ frozen { read, reachable }` | `read = partsAt != null`; `reachable = !!privatePartSpace() \|\| !partsUnreachable(getSpaceState())`; the same frozen object until a field changes (`_partsState`). The options of 08 `fieldPrivacy.privatePartsHold` and of 04 `project.goalPartsHold` |
| `usePartsState()` | hook | `useSyncExternalStore` over the store AND the space store (`subscribePartsState`) |
| `goalHeld(tracker, entries = entriesByTracker[uri])` | exported `→ null \| 'loading' \| 'unavailable'` | 04 `project.goalPartsHold(tracker, entries, getPartsState())` |
| `projectMilestoneStatus` (changed) | | a linked step: `held = goalHeld(linked, entries)`; `goalStatus = deriveGoalStatus(linked, held ? null : entries)`; the row gains `held` when non-null (so it reads indeterminate, never done, while the parts wait) |

**Part rows the store holds**

| JS | Behaviour |
|---|---|
| `isPartOf(p, rkey, space)` | `partRkey(p) === rkey && (spaceOf(p) \|\| null) === (space \|\| null)` |
| `withPartRow(list, row)` | `[row, ...list without isPartOf(row.rkey, row.space)]` (the new one first) |
| `withoutPartRow(list, rkey, space)` | list without that part |
| `partRowFor(space, rkey, value, cid = null)` | `{ uri: partRecordUri(space, did, rkey), cid, rkey, space, value }` |
| `knownPart(trackerUri, row)` | `row.part`, else the `entryParts` row with `value.tracker === trackerUri` and that rkey, else null |
| `storedPublicFields(stored, row = null)` | the backstop's `prior`: from `stored`, else from `row` when it carries `part`; `publicValueOf(from).fields` (`[]` when not an array); `undefined` when neither (a bare row the store doesn't hold proves nothing) |
| `storedPublicRoute(stored, row = null)` | the twin for a workout's route: `publicValueOf(from)?.route ?? null`, `undefined` when neither (an edit's and the import's `priorRoute`, §2.29) |
| `splitBaseRow(stored, entry)` | the row an edit starts from: `stored` when it carries `part`, else `entry` when it does, else `stored \|\| entry` |
| `isRememberedVersion(remembered, entry)` | `entry.value` JSON-equal to `remembered.value` or to `publicValueOf(remembered)` |
| `rememberDeletedRow(trackerUri, row)` | `_deletedRows` set (re-inserted at the end), oldest dropped past 50 |
| `holdSentPart(live, record)` | a refusal rewrote a part op to `record`: entryPart → `row = partRowFor(live.space, live.rkey, record)`, every `entriesByTracker` row with that rkey rejoined (`joinPart(e, row, currentTracker(uri))`), `entryParts = withPartRow(...)`; folderPart → when a folder with that rkey is held, `folderParts = withPartRow(..., { uri: folderPartUri(space, folder.uri), cid: null, rkey, space, value: record })`; `persist()` |
| `unholdDroppedPart(live)` | a refusal dropped a row's part op: entryPart only; `_partsDropped.add(rkey)`; when a held part matches, `entryParts = withoutPartRow(...)` and `persist()`. The painted row keeps its joined part until the reload (an edit before it sends both, `_partsDecidedAway`). An area's part stays held |

**Stamps, versions and the decision** (§2.26 has the semantics)

| JS | Behaviour |
|---|---|
| `isPartOp(op)` | `collection` is entryPart or folderPart |
| `stamped(op)` | `isPartOp(op) \|\| (PARENT_COLLECTIONS.has(op.collection) && !op.space)` |
| `partCollectionOf(op)` | `op.space` → null; entry → entryPart; folder → folderPart; else null |
| `personalSpaceOf(d)` | `buildSpaceUri(d, 'app.ethogram.personal', 'self')` |
| `partOpsOf(op, ops)` | the ops of `ops` that are `op`'s part op: collection `partCollectionOf(op)`, same did and rkey, `isPersonalSpaceUri(o.space, o.did)` |
| `sinceOf(op)` | `op.since ?? op.ts ?? 0` |
| `tagKey(parentKey, tag)` | `` `${parentKey}#${tag}` `` |
| `mayHaveLanded(op)` | `_ambiguous.has(op.id) \|\| !_queuedHere.has(op.id)` |
| `ownSince(op)` | `_lastSince = max(op.ts \|\| 0, _lastSince + 1)`; returns it |
| `sinceFor(op, prev)` | no `prev` or another did → `ownSince(op)`; `_sent.get(op.key) === prev.id \|\| _tried.get(op.key) === prev.id \|\| !_queuedHere.has(prev.id)` → `ownSince(op)`; else `sinceOf(prev)` |
| `versionOf(tag, { type, record }, extra = {})` | `{ tag, type, ...(type === 'put' ? { record } : {}), ...extra }` |
| `hostVersion(base)` | `base` → `versionOf(0, put base, { host: true })`; else `versionOf(0, delete, { host: true })` |
| `versionsOf(op)` | `op.versions` when a non-empty array; else `[versionOf(op.since ?? op.ts ?? 0, op)]` (an op from before versions) |
| `tagStatus(parentKey, tag)` | `!tag` → `'known'`; `_landed` has the tagKey → `'known'`; `_refusedSince` has it → `'refused'`; else `'unsure'` |
| `pruneVersions(versions, parentKey)` | drop `'refused'`; keep from the LAST `'known'` one on; then of each non-zero tag keep only its newest (tag 0 entries all kept), order kept |
| `mergePart(collection, older, newer)` | either missing → the other. folderPart: `{ ...older, ...newer, members: [...newer.members, ...older.members not in newer] }`. entryPart: `{ ...older, ...newer, fields: [...newer.fields, ...older.fields whose key newer doesn't name] }`, and `route` taken from `older` when `newer.route === undefined` and `older.route !== undefined` (an explicit `null` in newer stays null) |
| `sameRecord(a, b)` | `JSON.stringify(a ?? null) === JSON.stringify(b ?? null)` (key order matters) |
| `partDecision(versions, since, status, collection = entryPart)` | §2.26 (verbatim code) |
| `refusedPartOp(live, op)` | §2.26 (verbatim code) |
| `stampOps(list, queued)` | §2.26 (verbatim code) |
| `decideRefused(op, gen)` | async, under the lock: §2.4 |
| `underOutboxLock(fn)` | `run = _outboxLock.then(() => fn()); _outboxLock = run.then(noop, noop); return run` (a FIFO promise chain; a throwing `fn` rejects `run` only) |
| `partFollows(op)`, `drainOrder(ops)` | §2.4 (verbatim code) |

**The enqueue backstops** (each pushes `PRIVATE_LEAK_WORDS`, `'error'`, when it refuses)

| JS | Refuses |
|---|---|
| `refusePrivateLeak(collection, record, space, dest, prior, rkey = null, priorRoute = null)` | entryPart: `!isPersonalSpaceUri(space, did)` (the EXPLICIT space, not the inferred one). folderPart: `!isFolderPartRecordFor(record, space, rkey)`. folder: `!dest && namesSpace(record)`. entry: `!dest && (carriesPrivateValue(record, prior) \|\| carriesRefusedRoute(record, priorRoute))`. Anything else: never |
| `isFolderPartRecordFor(record, space, rkey)` | passes only when `did && rkey && isPersonalSpaceUri(space, did)`, `record.folder === at://did/app.ethogram.folder/<rkey>`, `record.members` is an array, and every member is a string that is not a space URI or is in that same space |
| `carriesPrivateValue(record, prior)` | `record.trackerKind === 'dataset'` with a `fields` array, its tracker in the store (`currentTracker(record.tracker)`), `privateFieldKeys(tracker)` non-empty, and some field with a private key that is not JSON-equal to a field of `prior` (`prior` not an array → `[]`). An unknown tracker never refuses |
| `carriesRefusedRoute(record, priorRoute)` | `record.route === undefined` → false; else `refusesEntryRoute(currentTracker(record.tracker), record, { prior: priorRoute ?? null })` (08 `fieldPrivacy.refusesEntryRoute`: a route only on a workout whose routes are Public, unless it is the prior one) |
| `refusesPublicRow(record, prior, priorRoute = null)` | `refusePrivateLeak(entry, record, null, inferSpace(entry, record), prior, null, priorRoute)`: asked by every form-row writer BEFORE it changes state, so a refused write leaves the row and the snapshot as they were |
| `refusesPublicFolder(record, rkey)` | the folder twin, `refusePrivateLeak(folder, record, null, null, undefined, rkey)`: asked by `createFolder`, `writeFolderRaw` (a public folder only), `writeArea` and `restoreArea` before they change state (§1.21) |

**Saying what wasn't saved**

| JS | Behaviour |
|---|---|
| `unsavedPrivateWords(tracker, keys, reason = 'unavailable')` | labels = each distinct key's column `label` (trimmed; the key when no column); `` `${joinNames(labels)} ${one ? 'wasn’t' : 'weren’t'} saved: ${one ? 'it’s' : 'they’re'} kept in your private space, which ${reason === 'loading' ? 'hasn’t loaded yet' : 'isn’t available here'}.` ``; `joinNames` is `a`, `a and b`, `a, b and c` |
| `sayUnsavedPrivate(words)` | nothing when the same words are still showing (`_unsavedToast`); else `pushToast(words, 'error')` and remember its id |
| `unsavedPrivateKeys(tracker, edited, record, part, row)` | the keys of the edited cells of a private column (or one `row`'s part holds) that neither `record.fields` nor `part.fields` holds with the same `cellOf` (`JSON.stringify([value ?? null, text ?? null, choice ?? null])`) |

### 1.21 Areas: the store's writers and selectors (P8.4, D-27)

The rules (which folder is an area, the join, the split, the gate, the
words, the templates) are 08's `areas.js`; the store routes them. The public
writers are §1.12's rows (`createFolder`, `createArea`, `seedArea`,
`setAreaMembers`, `updateFolder`, `toggleFolderMember`, `deleteFolder`,
`restoreArea`); their semantics are §2.28. These are the helpers and
selectors they share.

**Selectors (exported)**

| JS | Behaviour |
|---|---|
| `privateTrackersRead()` (private) | with a part space: every `SPACE_TRACKER_COLLECTIONS` read whole in it this session (`_spaceTrackerReads.get(personal)`); without one: `state.folderPartsAt != null` and the space state `ready`, `supported`, no `personal`, no `error` (spaces work, there is no personal space, so none to read) |
| `getAreaPartsState()` | `{ partSpace: privatePartSpace(), read: state.folderPartsAt != null, reachable: !!partSpace \|\| !partsUnreachable(getSpaceState()), privateRead: privateTrackersRead() }`, frozen; the SAME object until a field changes (`_areaPartsState`) |
| `useAreaPartsState()` | `useSyncExternalStore(subscribePartsState, getAreaPartsState, getAreaPartsState)` |
| `folderPartOf(folder)` | `partOfFolder(state.folderParts, folder)` (08 `areas.folderPartOf`, imported under that alias): the part row `{ uri, cid, rkey, space, value }`, or null |
| `areaGateFor(folder)` | `areaPartGate({ partSpace: privatePartSpace(), held: !!folderPartOf(folder) \|\| _areaPartsTaken.has(rkey), read: state.folderPartsAt != null })` (08), so an Undo works before the parts were read when this device deleted the part itself (`areaPartsTaken`): `'ready'`, `'loading'` or `'unavailable'` |
| `areaMembersOf(folder, { challenges } = {})` | `areaMembers(cur, folderPartOf(cur), { trackers: state.trackers, challenges: challenges ?? state.challenges, privateRead: privateTrackersRead() })` (08), `cur` = the store's copy of the folder, else the one given |
| `areasContaining(uri)` | `areasWith(uri, state.folders, state.folderParts)` (08): a personal-space tracker is found through its area's part |

**Helpers (module-private)**

| JS | Behaviour |
|---|---|
| `isArea(folder)` | `!!folder && !spaceOf(folder) && isAreaFolder(folder, { did })` (08): never a group's descriptor or a folder in a space |
| `folderRkeyOf(f)` | `f.rkey`, else the uri's rkey |
| `uriList(list)` | the non-empty strings of an array, de-duplicated in first-seen order (`[]` for a non-array) |
| `sameList(a, b)` | same length, `===` element by element |
| `inPersonalSpace(uri)` | a space URI whose space is this account's personal space |
| `trackerNamesOf(uris)` | each URI's tracker name from the store, trimmed (`''` when not held) |
| `areaDetails(fields)` | a copy of `fields`; `name` (when present): trimmed, `clampToLexicon(…, 100, 200)` (05 `trackerDraft.clampText`, imported under that alias), trimmed again; kept when non-empty, else the key is DELETED (an edit keeps the folder's name); `description` (when present): the same at `(1000, 2000)`, `undefined` when empty (so the write drops it) |
| `withoutUndefined(record)` | deletes every key whose value is `undefined`, in place |
| `editableOrder(folder)` | before a whole load this session (`state.loadedAt == null`): `joinedOrder(folder, folderPartOf(folder))` (08; nothing dropped, rule 9); after: `areaMembersOf(folder).order` |
| `rawMembersOf(f)` | `f.value.members` when an array, else `[]` |
| `isPlainArea(f)` | no part held and the folder's raw members name no space URI: the store's own edits take the raw path, so it is written exactly as a folder always was |
| `currentFolder(uri)` | the store's folder row with that uri |
| `writeFolderRaw(cur, fields, { clean = false })` | `record = { ...cur.value, ...fields, $type, updatedAt: now }`; `'members' in fields` → `reachableMembers(record.members, spaceOf(cur))` (a refused member toasts `LEAK_REFUSED.folder`); `clean` → `withoutUndefined`; a public folder asks `refusesPublicFolder` first (refused → return, nothing changed); set, persist, `enqueuePut(folder, rkey, record, spaceOf(cur))`. Returns undefined |
| `writeArea(cur, order, extra = {})` | the split write (§2.28, close to verbatim). → `{ ok, refused }` |
| `sayAreaLeftOut(group = [], personal = [], reason = 'unavailable')` | `group` non-empty → `pushToast(LEAK_REFUSED.folder, 'error')`; `personal` non-empty → `pushToast(privateUnsavedWords(trackerNamesOf(personal), reason), 'error')` (08's words, §2.21). Never deduplicated |
| `dropFromAreas(uri)` (async) | for each `areasContaining(uri)`, the store's copy: plain → `writeFolderRaw(cur, { members: raw minus uri })`; else `setAreaMembers(cur, editableOrder(cur) minus uri)`. Called by `deleteTracker`, `deleteChallenge` and `leaveChallenge` |

### 1.22 Imported workouts and routes (P8.6, D-28)

| JS | Behaviour |
|---|---|
| `TID_RE` | `/^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/`: what an import rkey must be |
| `routeWriteState(tracker)` | `cur` = the tracker as given when it carries `value` (a settings draft too), else the store's by uri, else as given; `routeVisibility(cur)` (08) null → null; `'public'` → `'public'`; a part space → `'private'`; else `partsUnreachable(getSpaceState()) ? 'unavailable' : 'loading'` |
| `useRouteWriteState(tracker)` | `useSyncExternalStore(subscribePartsState, get, get)` over `routeWriteState(tracker)` |
| `heldEntryRkeys()` | `Map<rkey, trackerUri>` over `Object.entries(state.entriesByTracker)` in insertion order, the FIRST tracker holding an rkey kept; cached on the identity of `entriesByTracker` (the same Map until the entries change) |
| `importCell(fv, keys)` (private) | `{ key, value }` when `fv.key` is a string in `keys` (the tracker's ordered workout columns) and `Number.isSafeInteger(fv.value)`; else null (text, choice, a float, a column the tracker doesn't have) |
| `importWorkouts(tracker, workouts, { now = new Date() })` (async) | §2.29. → `{ ok, written: [rkey], skipped: [{ rkey, reason: 'elsewhere' \| 'invalid', trackerUri? }], routes: 'kept' \| 'none' \| 'unavailable' \| 'loading' }` |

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
| `restoreEntry` | `svc.byEntryTime` (until 25 December 2026, `createdAt \|\| rkey`) | an Undo's list; `inEntryOrder()` in the port |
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
the store uses that function and inherits its order (C-19, C-20). It counts
time sessions only: an entry whose `trackerKind` is set to anything but `time`
(a game match), or whose `fields` is an array (an imported workout row, P8.6),
is skipped, so a GPX and a FIT of one run sharing a start are no double stop;
an entry with no `trackerKind` and no `fields` that carries both `startedAt`
and `endedAt` still counts (04 §2.8.1).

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
{ key, id, did, type: 'put', collection, rkey, record, space /* string|null */, ts /* Date.now() (+1 for an `after` op) */,
  base? /* occurrence puts only: the merge base */,
  since? /* public entry and folder ops (P8.3): a ms stamp, §2.26 */,
  versions? /* entryPart and folderPart ops (P8.3, P8.4): [{ tag, type, record?, host? }], oldest first */ }
// delete
{ key, id, did, type: 'delete', collection, rkey, space, ts, since?, versions? }
```

- `since` is set by `stampOps` on every op of collection `entry` or
  `folder` with no `space` (a space entry or folder is never stamped).
  `versions` is set on every `entryPart`/`folderPart` op. Both are written
  to the outbox with the op, so they outlive a reload; ops queued before
  P8.3 have neither (`sinceOf` falls back to `ts`, `versionsOf` to one
  version tagged `since ?? ts`).
- A part ITEM handed to `enqueueBatch` may carry `base` (the part the host
  has: a record, or `null` for none); it is copied onto the op and
  `stampOps` turns it into the first version and DELETES it before the op
  is stored. So a stored op's `base` is only ever an occurrence's merge base
  (§2.19); the two never meet (an occurrence is never a part). Swift keeps
  them apart: `OutboxOp.base` stays the occurrence's, and the part's start
  is a separate transient argument (§3.5).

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
// the snapshot, under the outbox lock (§2.26): drainOrder, and the public
// entry/folder ops it takes marked in _sent
ops = await underOutboxLock(async () => {
  list = drainOrder(await outbox.getOps(did))
  if gen == sessionGen: for op in list: if op.collection in {entry, folder}: _sent.set(op.key, op.id)
  return list })                                 // a snapshot; later ops wait
if gen changed: return
setSync({ pending: ops.length, syncing: ops.length > 0, online: true })
reload = false; leaked = false
unclear = 0                                     // answers in a row that said nothing (isUnclear)
dropped = []                                    // per dropped put: a refused tracker's uri, else null
settle = () =>                                  // what this pass threw away, then the reload
  said = dropped.filter(uri => !uri || !_claimed.has(uri))     // less what a screen claimed meanwhile
  sayDropped(said.length, said.filter(Boolean))                // ONE toast (§1.18)
  if leaked: pushToast(PRIVATE_LEAK_WORDS, 'error')
  if reload: load()                             // not resync
skip = Set()                                    // part ops this pass won't send (decided, or held behind a newer write)
for i in 0..<ops.length:
  op = ops[i]                                   // may have been replaced in place by a decision (below)
  if gen changed: return
  if skip.has(op): continue
  // leak backstop
  if op.type == 'put' && !op.space && namesSpace(op.record):
     await outbox.deleteOpIf(op.key, op) (errors ignored); journalFlushed(op, true)
     reload = leaked = true; continue
  // a part outside the personal space: dropped, never sent (P8.3, P8.4)
  if op.collection in {entryPart, folderPart} && !isPersonalSpaceUri(op.space, op.did):
     await outbox.deleteOpIf(op.key, op) (errors ignored); journalFlushed(op, true)
     reload = true; if op.type == 'put': leaked = true
     continue
  if op.collection in {entry, folder}: _tried.set(op.key, op.id)   // its request leaves: may land whatever the answer
  try:
    // the clock's (§2.8): over the one it was chosen for only, else as another device's would have it
    clock = settleClock(op)                      // may throw: the op waits
    if clock == waits: continue                  // left queued
    if clock == yielded: deleteOpIf(op); journalFlushed(op, true); reload = true; continue
    if clock == written: the put below is done already
    occurrence = isOccurrencePut(op)
    record = occurrence ? await putMergedOccurrence(op) : op.record   // reads, merges and puts (§2.19); may throw (retryable); nil after 5 tries: stays queued, `continue`
    if gen changed: return
    put + space   → agent.com.atproto.space.putRecord({ space, repo: did, collection, rkey, record: op.record })
    put           → agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
    delete + space→ agent.com.atproto.space.deleteRecord({ space, repo: did, collection, rkey })
    delete        → agent.com.atproto.repo.deleteRecord({ repo: did, collection, rkey })
    if partCollectionOf(op): _landed.add(tagKey(op.key, sinceOf(op)))   // public entry/folder only
    await outbox.deleteOpIf(op.key, op)
    journalFlushed(op)
    if op.type == 'put': clearRefused(op)        // a refusal noted for this record no longer stands
    if occurrence: occurrenceFlushed(op, record)
    setSync({ pending: await outbox.countOps(did) })
  catch e:
    if gen changed: return
    stop(from) =                                 // the pass stops; ops from `from` on were not sent by it
      for o in ops[from...]: if _sent.get(o.key) == o.id: _sent.delete(o.key)
      setSync({ online: isOnline(), syncing: false }); settle()
    never = op.space && (notImplemented(e) || code == 'XRPCNotSupported')   // no SDK reads a space's answer: the name is the host's
    if !never && isOnline() && isUnclear(e):     // nobody refused it: it waits, with the parts that follow it
      if op.collection in {entry, folder}: _ambiguous.add(op.id)
      _unclear.delete(op.id); _unclear.add(op.id)   // later passes send it after the rest, the last asked last
      skip every later op whose partFollows includes op.key
      if ++unclear < UNCLEAR_LIMIT (3): continue
      stop(i + 1); return                        // the host is away
    if !never && retryable(e):
      if op.collection in {entry, folder}: _ambiguous.add(op.id)
      stop(i + 1); return                        // this op (still taken) and the rest stay queued
    // permanent (a 4xx, or a space write a host without spaces answers 501)
    if partCollectionOf(op) && !mayHaveLanded(op): _refusedSince.add(tagKey(op.key, sinceOf(op)))
    if partCollectionOf(op): set(op.collection == folder ? { folderPartsAt: null } : { partsAt: null })
    decided = try await underOutboxLock(() => decideRefused(op, gen))
              catch: if gen changed: return; stop(i); return      // the outbox can't be read or written
    if !decided || gen changed: return
    parts = partOpsOf(op, ops).filter(p => !skip.has(p))
    if decided.superseded: parts.forEach(p => skip.add(p))      // left for the pass after the newer write
    else if decided.live && decided.next !== undefined:
      reload = true
      _partsDecidedAway.add(`${decided.live.collection}::${decided.live.rkey}`)
      if decided.next?.type == 'put': holdSentPart(decided.live, decided.next.record)
      else if decided.next === null: unholdDroppedPart(decided.live)
      if decided.next === null:
        parts.forEach(p => skip.add(p)); journalFlushed(decided.live, true)
      else:                                      // the decision goes in this pass, in the part op's place
        journalWrite(decided.next)
        for j in i+1..<ops.length: if ops[j].key == decided.next.key && !skip.has(ops[j]): ops[j] = decided.next
    journalFlushed(op, true)
    if op.type == 'put': reload = true; dropped.push(noteRefused(op))
left = await outbox.countOps(did)
if gen changed: return
setSync({ pending: left, syncing: false, online: true })
settle()
if left > 0: scheduleFlush()
```

**Trying again** (`retryLater`, `stopRetrying`, `writeLanded`; data-map §2.1;
00 C-317; Swift `TrackerStore+Retry`). A pass that ends with writes left sets
one timer, and all the timer does is `flush()`. It waits as long as a 429 asked
(an hour at most), else three seconds, twice that after each try that ends the
same way and two minutes at most (`StoreLimits.retryFirst`, `retryMost`,
`retryAskedMost`), and up to a quarter longer, never the same, so phones turned
away together don't come back together. A write that lands starts the wait over.

- Only on screen and online. `setOnScreen(_:)`, told by `AppEffects` as the
  scene goes to the background and comes back, stops the timer's work and, back
  in view, sends what waits at once.
- Never after a refusal that only signing in again mends (`asksToSignIn`: the
  session is over, or its grant lacks the app's own records).
- Never for a past copy from Apple Health, which has its own pause (below), nor
  once nothing else waits.
- The timer and its spread come from `StoreTimers`, so a test turns them by hand
  (`RetryTests`).

**A launch that opened ahead** (03 §2.2 "Opening ahead"; 00 C-332). `initialize`
binds, paints and starts its resync as ever, and each thing that sends or reads
asks `services.sessionStands(did:)` first, which waits while the launch's check is
out and answers at once otherwise: `flush()` before it takes the queue, `load()`
before its first read, `refresh()` before either, `sendWaitingShares()` before a
post is looked at. So the order at a launch is the check, then the queue, then the
load, as before. Where the answer is that the session is over:

- `flush()` takes nothing: no op is marked sent or tried, and the retry waits for
  a sign-in (`retryLater(.sessionEnded)`);
- `refresh()` ends as a load that failed (`loadFailed(.sessionEnded)`: `settledAt`
  set, `loadedAt` nil), so the page stays with its load line, and nothing is asked;
- the posts stay waiting.

The next sign-in's resync sends and reads it all (`LaunchAheadOnADeviceTests`).

`decideRefused(op, gen)` (runs under the outbox lock; `op` is the refused
public entry or folder op, or any other refused op, for which it only deletes):

```
coll = partCollectionOf(op)
live = coll ? await outbox.getOp(opKey(op.did, coll, op.rkey, personalSpaceOf(op.did))) : null
if gen != sessionGen: return null
decided = { live: null, next: undefined }
if live && isPersonalSpaceUri(live.space, live.did):
  cur = await outbox.getOp(op.key)
  if gen != sessionGen: return null
  if cur && cur.id != op.id: return { superseded: true }     // a newer write of the record is queued: op itself stays (the newer one replaced it)
  next = refusedPartOp(live, op)                              // §2.26
  if next === null: await outbox.deleteOpIf(live.key, live)
  else if next: await outbox.addOp(next)                      // a NEW id, so a pass holding `live` won't delete it
  decided = { live, next }
await outbox.deleteOpIf(op.key, op)                           // only now is the refused op deleted
return decided
```

Nothing returns between the decision and the refused op's delete, so a run
stopped part-way (a sign-out, a closed tab) leaves `op` queued: it is sent
again, refused again and decided again, which changes nothing already
decided (check-spaces' "a sign-out inside the refusal" and "a sign-out
while the parts are dropped": the parts go first, the refused op after them,
§5.31).

`partFollows` and `drainOrder` (verbatim):

```js
const AT_URI_RE = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/
function partFollows(op) {
  if (op.collection === C_.folderPart) return [outbox.opKey(op.did, C_.folder, op.rkey)]
  if (op.collection !== C_.entryPart) return []
  const keys = [outbox.opKey(op.did, C_.entry, op.rkey)]
  const t = op.type === 'put' && typeof op.record?.tracker === 'string' ? AT_URI_RE.exec(op.record.tracker) : null
  if (t && t[1] === op.did && TRACKER_RECORD_COLLECTIONS.has(t[2])) keys.push(outbox.opKey(op.did, t[2], t[3]))
  return keys
}
function drainOrder(ops) {
  const at = new Map(ops.map((op, i) => [op.key, i]))
  const waiting = new Map() // index of the last op a part follows -> the parts held for it
  const out = []
  ops.forEach((op, i) => {
    const last = Math.max(-1, ...partFollows(op).map((k) => at.get(k) ?? -1))
    if (last > i) {
      if (!waiting.has(last)) waiting.set(last, [])
      waiting.get(last).push(op)
      return
    }
    out.push(op)
    if (waiting.has(i)) out.push(...waiting.get(i))
  })
  return out
}
```

A row's part (put or delete) follows every queued op on its public entry
(same did and rkey, no space) and, for a put, on the tracker record its
`tracker` names (same repo, one of the six tracker collections); an area's
part follows its folder. Everything else keeps its `ts` place (a stable
reorder: a part waiting on a later op goes right after it, several parts
waiting on one op in their own order). `at` maps a key to its index in the
`ts`-sorted list, and keys are unique there. The drain stops at a retried
failure, so a part is never sent while the write it follows is unsent
(§5.27 has the vectors).

Since `80b1978` the drop toast is said once per pass (it used to be one toast
per dropped put), a pass that a retryable error stops still says what it
dropped, says the leak toast and reloads (it used to return with neither),
and the leak toast now comes after `setSync` on a full pass. A pass whose
session changed (`gen`) still returns without settling. `sayDropped` folds a
second pass's drops into the toast still up from the first (§1.18).

A pass starts with the ops no earlier one left for want of a clear answer
(`_unclear`, by op id; Swift `unclearOps`, an array), then takes those, the one
asked longest ago first, so that however many never get through, they hold up
none; a landing or a
refusal sets the count of such answers back and forgets the op. One that waits
alone schedules no pass: the next one goes with the next enqueue, `online`,
resync or pull. Nothing is said of it beyond the count of changes to sync, and
on a full disk the pass says `Couldn’t queue an offline change.` as a stopped
one does.

Since `71efad6` (P8.3, P8.4): the snapshot is taken under the outbox lock
in `drainOrder`'s order with `_sent` marked; a part outside the personal
space is dropped unsent; `_tried`, `_ambiguous`, `_landed` and
`_refusedSince` are kept for public entry and folder ops; a retry stop
unmarks `_sent` for the ops after the failed one; a permanent refusal of a
public entry or folder op clears `partsAt`/`folderPartsAt` and decides its
part op before the op is deleted; a space write answered 501 is dropped;
`SCOPE_MISSING` with `base` is retried.

`retryable(e)` (verbatim logic):

```js
const errorName = (e) => e?.code || e?.error || ''
const notImplemented = (e) => e?.status === 501 || errorName(e) === 'MethodNotImplemented'
const HOST_SAYS_404 = new Set(['RepoNotFound', 'SpaceNotFound', 'AccountNotFound', 'RepoTakendown', 'RepoSuspended', 'RepoDeactivated', 'AccountTakedown', 'AccountDeactivated', 'InvalidRequest', 'InvalidSwap'])
function isUnclear(e) {
  if (e?.code === 'HOST_UNCLEAR') return true
  if (e?.status === 404) return !HOST_SAYS_404.has(errorName(e)) && !isRecordNotFound(e)
  return isNameless(e)
}
// utils/unclearAnswer.js
const TAKEN_AT_THEIR_WORD = new Set([400, 408, 413, 414, 415, 422, 429, 431])
export const isNameless = (e) => e?.status >= 400 && e.status < 500 && !TAKEN_AT_THEIR_WORD.has(e.status) && !(e.code || e.error)
function retryable(e) {
  if (!isOnline()) return true
  if (!e) return true
  if (isUnclear(e)) return true
  if (e.code === 'FRONTEND_SESSION_INVALID' || e.code === 'OAUTH_SESSION_MISSING' || e.code === 'VALIDATION_TRANSIENT_ERROR') return true
  // The session's grant doesn't cover one of the app's own collections (it was
  // granted before a scope change): signing in again fixes it, so keep the op.
  if (e.code === 'SCOPE_MISSING' && e.base) return true
  if (e.status == null) return true // fetch threw (offline / network)
  if (e.status >= 500 || e.status === 429 || e.status === 408) return true
  return false
}
const worthReading = (e) => retryable(e) && !isUnclear(e)
```

**An answer that isn't the host's (the web's entry 4, 2026-12-26; 00 C-259).** A server
in front of a host, or of the backend, says 404 (or 401 for a sign-in of its
own, 402 for a deployment switched off, 403, 405, 410) while what is behind it
is away. A 404 is the host's word only by a name a host gives one
(above) or in words (`isRecordNotFound`); `XRPCNotSupported` isn't one, since
the backend's SDK calls a bare 404 that. Any other refusal is its word by any
name: `backend/lib/unclear-answer.js` gives those that came without one the
name `HOST_UNCLEAR`, whatever the SDK numbered them. One about the request
itself (400, 413, 414, 415, 422, 431) is taken at its word whoever answers, and
408 and 429 stop the pass as a 5xx does. `mergedOccurrence`'s read
before its write waits only on an error `worthReading` keeps: on an unclear one
the write, which never goes over what the read didn't show, goes and waits on
its own answer. A clock's read waits on that one too (§2.8). Swift: `isUnclear`, `worthReading` in `Retryable.swift`,
`UnclearAnswerTests`.

`retryable` still says 501 is retryable (it is a 5xx); only the drain's
`never` turns a 501, or a method the host says it doesn't have, on a SPACE
write into a drop. A
public write answered 501 is retried. A `SCOPE_MISSING` without `base` (a
collection that isn't the app's) and `SCOPE_PENDING` are permanent.

So every other 4xx than 408/429 (400, 413 and the like by any name or none, and
any other the host itself gave) is permanent and dropped. A dropped
DELETE is silent and does not
reload, unless its refusal decided a live part op (then it reloads, still with
no toast). A stopped drain resumes on its own timer ("Trying again", above), or
sooner on the next `online` event, foreground resync, enqueue (debounced flush) or
pull to refresh.
The BFF client raises its own `needsSignIn` flag on the session 401s (outside the
store). Errors carry `status` and `code` (`oauth-client-backend.js#_failure`:
`code = data.code`, a 401 with `authenticated: false` is tagged
`FRONTEND_SESSION_INVALID`). A transport error (no response) has no status.

`flush()` returns the in-flight drain to re-entrant callers. This is
load-bearing: `resync()` awaits `flush()` so that a just-started clock's put is on
the PDS before `load()` reads the timer back.

**What `flush()` leaves out (iOS alone: 26 §5.4, C-278).** A copy of a day or a
workout from Apple Health's past (`OutboxOp.isPastCopy`: a put of an entry with
`origin` `health` and `backfill`) stays in the outbox with its private part:
`DrainOrder.split` takes them out of the pass's snapshot. The Health job sends them
(`TrackerStore+HealthPast`), only while the app is in front, one entry and its part at
a time, each through a pass of its own with every check above (`sendPastCopy` →
`drainOutbox(…, only:)`). It waits for a pass under way, and a `flush()` that comes
meanwhile waits for that one entry and then makes its own pass. So a log, a refresh or
a sign-out waits for one entry at most, however many copies there are.

- **The pause.** Every put gives back where the account's limit at its host stands
  (`RateLimit?`, §3.3). After any write that leaves under a tenth of it
  (`AccountDeletion.roomWait`), and after a 429 to a past copy, no past copy goes
  until the host has room again; a person's own writes go on.
- **`pending` counts everything but them** (`Outbox.pending(for:)`): the sync words,
  `changesLeft` and the questions before a sign-out or a switch. At a sign-out they
  leave the outbox; at a switch they stay for their account.
- **Only as new entries.** A past copy, and any copy of a session or a workout, is put
  with `SwapRecord.absent`, or in a space only where `spaceGetRecord` finds nothing.
  `InvalidSwap` drops the copy without a word and reads the account again: the entry
  that is there stays. A copy of a day's total from the consent's day on may
  replace the copy the host has, by its version, and never a person's entry (25 §9.5
  step 4).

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
  // the parts live only in the personal space: they start empty here and the merge brings them (or holds the store's)
  { partial: spacePartial, partsRead, folderPartsRead, ...merged } =
      await mergeSpaceData({ trackers, entriesByTracker, folders, challenges, participations, entryParts: [], folderParts: [] }, spaceReads)
  if spacePartial: partial = true
  queuedOps = await outbox.getOps(did) (errors → [])
  if gen changed || seq < appliedLoadSeq: return         // a newer load already landed
  appliedLoadSeq = seq
  local = localWritesFor(token, queuedOps)
  if occurrencesRead: noteOccurrencesSeen(checkinRecords, local)
  held(slice, v) = confirmed.has(slice) ? v : (state[slice] || null)   // read when the load LANDS
  singletons = { preferences: held(...), progress, referral, profile, checkins }
  // a row part a refusal dropped stays out of a load that couldn't read the parts (R6)
  if !partsRead && _partsDropped.size: merged.entryParts = merged.entryParts.filter(p => !_partsDropped.has(partRkey(p)))
  slices = overlayLocalWrites({ ...merged, follows, likes, blocks, dashboards, widgets, ...singletons, checkinRecords }, local)
  // parts of gone trackers: only after a load that read everything whole (the parts AND every tracker)
  strayParts = partsRead && !partial ? partsOfGoneTrackers(slices.entryParts, [...slices.trackers, ...merged.trackers]) : []
  if strayParts.length: slices.entryParts = slices.entryParts without strayParts
  goneParts = partsRead && !partial ? stillGone(_strayParts, strayParts, seq) : []   // left out now, deleted by the next that finds them so
  // the join, AFTER the overlay (the overlay rebuilds a queued row from its public record alone)
  slices.entriesByTracker = joinEntryParts(slices.entriesByTracker, slices.entryParts, { did, trackers: slices.trackers })   // 08 fieldPrivacy
  // area parts of gone folders, the same way, never one this session deleted (its Undo may come)
  strayFolderParts = folderPartsRead && !partial
      ? partsOfGoneFolders(slices.folderParts, [...slices.folders, ...merged.folders], { did }).filter(p => !_areasDeletedHere.has(partRkey(p)))   // 08 areas
      : []
  if strayFolderParts.length: slices.folderParts = slices.folderParts without strayFolderParts
  goneFolderParts = folderPartsRead && !partial ? stillGone(_strayFolderParts, strayFolderParts, seq) : []
  clock = resolveClock(timerRec, local.get(opKey(did, timer, 'self')), epoch0, slices.entriesByTracker)
  timerConflicts = findSessionConflicts(slices.entriesByTracker)
  known ∪= confirmed
  _spaceTrackerReads = spaceReads
  if partsRead: remove every "entryPart::…" key from _partsDecidedAway; _partsDropped.clear()
  if folderPartsRead: remove every "folderPart::…" key from _partsDecidedAway
  set({ status: 'ready', ...slices, runningTimer: clock.running, timerConflicts,
        partsAt: partsRead ? Date.now() : state.partsAt,
        folderPartsAt: folderPartsRead ? Date.now() : state.folderPartsAt,
        loadedAt: partial ? state.loadedAt : Date.now(), settledAt: Date.now(), error: null })
  persist()
  if goneParts.length: deleteParts(goneParts)                 (fire-and-forget)
  if goneFolderParts.length: deleteFolderParts(goneFolderParts) (fire-and-forget)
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
  or a message that says it, never a bare 404: 00 C-250) and THROW on any other failure.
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
- `subscribeSpaces` can trigger a second `load()` while one is in flight, when
  no resync is out; the sequence numbers make the newest win. While one is out
  it only notes that the spaces moved (§2.10).
- **The session beside a load** (web `c8fe5884`, C-330). The public records may
  come straight from the account's host (03 §3.5a), which asks nobody whether
  the session still stands. So every load but the launch's, whose session was
  asked about a moment before, asks the backend once beside its reads
  (`OneLoad.stands`) and applies nothing until it is answered. Refused, the load
  failed: what is held stays, and with nothing painted it is the failed first
  load, never an account with nothing in it. No answer is no refusal. The early
  preferences wait for it too.
- Both long lists go by `OwnReadCuts` (03 §2.8.1); the check-ins' record is read
  once for the setup and for where the occurrences are cut.
- **Parts (P8.3, P8.4).** The sweeps of gone trackers' and gone folders'
  parts pass BOTH the overlaid list and the host's (`merged.trackers`,
  `merged.folders`) as present, so a tracker or folder whose delete is only
  queued still counts as present: its parts are not swept by the load (the
  delete's own writer deletes them). Only a load with `partsRead` (the
  personal space's part read came back whole) and no partial read sweeps;
  each part is queued for deletion once a session.
  **The first load to find one alone only leaves it out** (`stillGone`; Swift
  `StrayParts`; web-faults AY, 2027-01-01). A load reads the parts a little
  after the trackers and folders they name, so one that stands alone may have
  been made with its tracker, on another device, in between, and deleting it
  would lose the private value for good. It is deleted when a load begun after
  the one that found it so finds it so again, by load number: two loads at once
  saw the same moment. One found with its tracker in between starts again, and
  a sign-out forgets what was seen. A part whose tracker
  stands but whose entry is gone is never swept, never joined and never
  deleted (another device's entry or Undo may still be on its way).
- `partsAt`/`folderPartsAt` move only with a whole part read; a load that
  couldn't read the parts keeps the old stamp (which a refusal may have
  cleared to `null`).
- `_partsDropped` filters the merged parts BEFORE the overlay, so a part op
  queued for that rkey since (which deletes it from `_partsDropped` anyway)
  is still laid over. R6 (§5.32): a load whose reads came back before a
  refusal's decision, holding the refused write's part, lands with no part
  joined for that row.
- The join runs after the overlay: an entry put still queued is rebuilt
  from its public record alone and joined again with the part the overlay
  left (a queued part put, or the host's).

### 2.6 The journal and the overlay

Problem solved: a load's reads leave before a local write reaches the PDS, so
the read result would erase the write until the next load.

The queue read at `initialize` is journaled too (as built, 2026-12-25): the
ops a last run left are marked as written before the first load's token, so
that load's answer is laid under them and never over them.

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
  (the web's row logged on this device has no uri yet: there a row that names no
  space is taken to be in its tracker's. The app's rows have one from the start)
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

Since P8.3 and P8.4 `LIST_SLICE` also maps `entryPart` → `entryParts` and
`folderPart` → `folderParts`, so a part put or delete still queued (or
flushed after the load began) is laid over the merged parts like any list
record: a put replaces the part of that rkey and space in place or
prepends `{ uri: at:space/<did>/…/self/<did>/<collection>/<rkey>, cid, rkey,
space, value }`; a delete removes it. A part edited again carries
`updatedAt` (08 `fieldPrivacy.partFor` stamps it whenever it has a prior;
every area part write stamps it), so a flushed one yields to a newer copy
from another device. The overlay does not join; `load()` joins after it.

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

**Record**: `app.ethogram.timer/self` = `{ $type, tracker, startedAt,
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

**`resolveClock(timerRec, timerLocal, epochAtStart, rows)`** (verbatim; as
mended on 26 December 2026, C-273; `rows` is the load's `entriesByTracker`):

```js
if (timerEpoch !== epochAtStart || timerRec === undefined) return { running: state.runningTimer }
const read = clockFrom(timerRec?.value)
const op = timerLocal?.op || null
const opClock = op?.type === 'put' ? clockFrom(op.record) : null
const opAt = opClock ? Date.parse(opClock.startedAt) : op?.ts || 0
const local = op && (timerLocal.queued || !read || sameClock(read, opClock) || !(Date.parse(read.startedAt) > opAt)) ? op : null
const latest = local ? opClock : read
const stopped = !!latest && isLogged(rows[latest.trackerUri], latest)   // an entry with its startedAt
const remote = stopped ? null : latest
const drop = stopped || (!local && isLocalClock(remote)) ? latest : null
const mine = isLocalClock(state.runningTimer) ? state.runningTimer : null
if (!mine) return { running: remote, drop }
if (!remote || sameClock(remote, mine)) return { running: mine, drop }
if (Date.parse(remote.startedAt) >= Date.parse(mine.startedAt)) {
  return { running: remote, handoff: { running: mine, endedAt: remote.startedAt }, drop }
}
return { running: mine, handoff: { running: remote, endedAt: mine.startedAt }, drop: remote }
```

Meaning: the local op wins while queued, or when the read shows no clock, the
same clock, or one started no later than the op. A flushed op loses only to a
DIFFERENT clock started strictly after it (another device's newer start). Two
clocks (a device-local space clock and a PDS clock): the later start runs, the
earlier is committed as a session ending where the later began
(`endUnlessLogged`, needs ≥ 1000 ms and a live, unarchived tracker; one not
loaded here is read off the host first, `clockTracker`). `drop` is the clock
whose public record goes: one naming a space tracker (it moves to this
device), the earlier of the two, or one that has been stopped. A clock is
known to have been stopped by its session being among the entries read: its
start's answer was lost, another device stopped it, and sending the start
again would run it again (C-273).

**Two devices (C-242, the web too, 2026-12-25).** There is one `…timer/self`
for every device. A clock is let go for want of a tracker only when the last
load read that tracker's collection; until then Stop keeps it and says `This
clock’s tracker hasn’t loaded yet. Try again in a moment.` And each write of
the timer carries the clocks this device knew of (iOS the op's `base`,
`{"clocks": [startedAt…]}`; the web's `op.clocks`), reads the record before
writing it, and settles a clock it never knew as a load does: the later start
runs, the earlier ends where that began, on a tracker this device hasn't read
too (while its record can't be read, the write waits). One `getRecord` more a
start or a stop (`TrackerStore+ClockWrites.swift`, `ClockTwoDevicesTests`;
`trackerStore.js#yieldsToAnotherClock`, `check-sync`).

**A category or a note (the web's entry 6, 2026-12-26; 00 C-260).** It is a put of the
whole clock, for the clock it was chosen for only. The op says so (iOS
`base["change"]`; the web's `op.over`), unless that clock's start is still
queued: then it goes as that start. One chosen while the start is on its way is
told by when the clock last put on the host started (`clockSent`; the web's
`_clockSent`). The drain reads the record and puts over the version read
(`swapRecord`), again up to five times while it changes in between; then the op
waits for the next pass, as it does when the read fails, whatever the answer.
When the host has no such clock any more (stopped elsewhere, or another
started), nothing is written: the op goes, this device's running clock becomes
the host's, or none, as a load that read that would have it, and the pass
reloads, which brings its logged session. Nothing is said
(`TrackerStore+ClockWrites.swift#settleClock`; `trackerStore.js#putClockChange`).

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
{ $type: 'app.ethogram.entry', tracker, trackerKind: 'number', date, value /* scaled int */, visibility, createdAt, note? /* opts.note truthy */ }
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
  next, tracker.value?.scale || 0, tracker.value?.unit, tracker)` → `{ ok, message }`
  (the fifth argument since P8.1: a measured tracker's bound is printed in the
  reader's unit, 05 `guardrails.checkGuardrail`); refused → toast `message` (info). `logNumber` stamps a fresh `createdAt` each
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
  (keeping its uri/cid). Exception since P8.3: a form row with a part, or of
  a form with a private column, starts from the STORED public record
  (`publicValueOf(splitBaseRow(stored, entry))`: the store's row when it
  carries its part, else the passed one when it does, else the store's),
  never the joined value, so a screen's stale copy never decides what a
  private column holds.
- **A row's private part** (P8.3; `app.ethogram.entryPart`, in the
  personal space, rkey = the entry's), as 08 `fieldPrivacy.partFor` builds
  it:

  ```js
  { $type: 'app.ethogram.entryPart',
    entry: 'at://<did>/app.ethogram.entry/<rkey>',   // the public entry (never a space URI)
    tracker: '<the public tracker uri>',
    fields: [ { key, value? | text? | choice? } ],         // only the private columns' values
    route?: { polyline },                                  // a workout's private route (P8.6, only an import writes one: §2.29)
    createdAt,                                             // the prior part's when there is one
    updatedAt? }                                           // stamped only when re-written over a prior
  ```

  The public entry is the row as always, its `fields` only the public and
  off-your-profile values (08 `fieldPrivacy.splitRow` by each column's
  CURRENT visibility; rows already written keep where their values are
  until edited, `fieldPrivacy.resplitRow`). `partFor` returns null (no part)
  when there are no private values and no route, or when the entry or
  tracker URI is missing or a space URI. A tracker in a space never splits:
  its one entry is already in its space with every value.
- **An imported workout row** (P8.6, §2.29), key for key in this order (the
  harness fixture's order; `importWorkouts` is the only writer of `route`,
  `startedAt` and `endedAt` on a form row):

  ```js
  { $type: 'app.ethogram.entry',
    tracker: '<the workout tracker uri>',
    trackerKind: 'dataset',
    date: 'YYYY-MM-DD',             // startedAt's LOCAL day (09 route.importTimes)
    startedAt: '<ISO>',
    endedAt?: '<ISO>',              // only when finite and >= startedAt
    fields: [ { key, value } ],     // the public cells: whole numbers, only columns the tracker has on
    route?: { polyline, trimmed: 500 },   // a Public route, or the one the held row stored
    visibility: cur.value.visibility || 'unlisted',
    auto: true,
    backfill?: true,                // started more than 48 h before `now` (a held row: its own flag)
    createdAt: '<= startedAt>',
    note?, title?, images? }        // only a held row's, kept as it had them (never from the file)
  ```

  An edit of an imported row (`editRow`, History's Edit) keeps `route`,
  `auto`, `startedAt` and `endedAt` as stored (`{ ...stored }` over the
  public record); only an import places a route.

### 2.10 Spaces in the store

- **Destination inference** (`enqueuePut`): explicit `space` argument, else
  `inferSpace(collection, record)`. Explicit destinations: trackers
  (`createTracker`/`updateTracker`/`putProject` pass `spaceOf(tracker)`),
  folders (`writeFolderRaw`, behind `updateFolder`, `setAreaMembers` and
  `dropFromAreas`, passes `spaceOf(cur)`; `createFolder`, `writeArea` and
  `restoreArea` write the public repo only), area parts (`writeArea`,
  `createFolder` and `restoreArea` pass `privatePartSpace()`, a restore the
  space its delete was queued in; `deleteFolder` the held part's space or
  `privatePartSpace()`), challenges (`create`/`update` pass the space), participations
  (`joinChallenge` passes `spaceOfUri(challengeUri)`), comments (pass the
  subject's space). Deletes ALWAYS pass `spaceOf(...)` of the parent/record
  (entries: `spaceOf(tracker)`), or nothing for public-only collections
  (follows, likes, blocks, dashboards, widgets, timer).
- Records that never go into a space: preferences, progress, referral, profile,
  checkins, checkin occurrences, timer, follows, likes, blocks, dashboards,
  widgets.
- **Visibility in a space** is always `'unlisted'`: `createTracker` (after the
  default), `createChallenge`, `joinChallengeByClone`, `postComment`.
- **`mergeSpaceData(base, read)`** (`base` now carries `entryParts: []` and
  `folderParts: []`; P8.3, P8.4):

```
st = getSpaceState()
unknown = st.status in ('idle','checking') || (!st.supported && st.reason == null)
if unknown: return withHeldSpaceRecords(base)           // keep what we have (parts too); partial NOT set
heldFolderParts() = [...base.folderParts, ...heldInSpaces(state.folderParts)]
if !st.supported: return { ...base, folderParts: heldFolderParts() }   // definitely no spaces: drop space records
                                                        // AND the row parts (base's []), but HOLD the area parts
uris = allSpaceUris()
noPersonal = !uris.some(u => isPersonalSpaceUri(u, did))
if !uris.length: return st.error ? { ...base, folderParts: heldFolderParts() }   // a failed listing proves nothing
                                 : { ...base, folderPartsRead: true }            // spaces work, none: no area part can exist
try bundles = await all(uris.map(u => loadSpaceBundle(agent, did, u))); streak['*'] = 0 (delete)
catch: s = streak['*'] + 1; if s >= 3: return { ...base, folderParts: heldFolderParts(), partial: false }
       return { ...withHeldSpaceRecords(base), partial: true }
partsRead = false; folderPartsRead = false
for b in bundles:
  failed = Set(b.failed)                                // NSIDs whose read failed in that space
  partCols = [entryPart, folderPart].filter(c => failed.has(c))
  counted = failed.size - partCols.length               // a part read failing never counts toward the streak
  s = counted ? streak[b.space] + 1 : 0 (0 → delete)
  accepted = s >= 3
  holding = accepted ? Set(partCols) : failed           // accepted: still hold the PARTS whose read failed
  held(list, collectionOf) = list.filter(r => spaceOf(r) == b.space && holding.has(collectionOf(r)))
  read?.set(b.space, Set(SPACE_TRACKER_COLLECTIONS − failed))
  if !accepted && (failed has folder || any tracker collection): partial = true
  trackers += b.trackers + held(state.trackers, t => C[t.substrate])
  folders += b.folders + held(state.folders, folder)
  challenges += b.challenges + held(state.challenges, challenge)
  participations += b.participations + held(state.participations, challengeParticipant)
  entryParts += (b.parts || []) + held(state.entryParts, entryPart)
  if !failed.has(entryPart) && isPersonalSpaceUri(b.space, did): partsRead = true
  folderParts += (b.folderParts || []) + held(state.folderParts, folderPart)
  if !failed.has(folderPart) && isPersonalSpaceUri(b.space, did): folderPartsRead = true
  if failed.has(entry): copy every state entry list whose tracker URI is in b.space
                        (accepted: only those of a tracker that read or is held)
  copy every b.entriesByTracker list (overwrites)
trackers.sort(byNewest)
if noPersonal: st.error ? folderParts += heldInSpaces(state.folderParts) : folderPartsRead = true
return { trackers, entriesByTracker, folders, challenges, participations, entryParts, folderParts,
         partial, partsRead, folderPartsRead }
```

A part read never marks the load partial and never stamps `partsAt`/
`folderPartsAt` when it fails; it holds the parts the store has until one
succeeds, and it never turns a one-off tracker, entry or folder failure into
an accepted absence (check-spaces "a part read that keeps failing never
accepts a tracker failure": four loads whose parts failed, then one failed
space tracker read, still hold the tracker and `loadedAt` doesn't move).
`spaceService.loadSpaceBundle` (03) now returns `{ space, trackers,
entriesByTracker, folders, challenges, participations, parts, folderParts,
failed }`, `parts`/`folderParts` read only from a space whose type declares
them (the personal one), rows `{ uri, cid, rkey, space, value }`.
`partsRead`/`folderPartsRead` are absent (falsy) on the early returns except
the "spaces work, none" one (`folderPartsRead: true`).

A failing challenge/participant/entry read does not mark the load partial (only
folder and tracker collections do), but still holds the old records.
`SPACE_TRACKER_COLLECTIONS` = the six substrate NSIDs.

Once a space is `accepted`, the entries of a tracker that is there stay for as
long as they can't be read, in both apps (`Store/Pure/SpaceMerge.swift`,
`merge`): taken as none, the next tap on a counter would write 1 over the
figure the host has.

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
if a resync is out: _spacesMoved = true           // it reads them, or reads again (below)
else load()
```

A launch hears which spaces there are at the same moment as it reads, so the
news used to read the whole account twice. The resync that is out answers it: a
merge that begins after the news reads those spaces itself (`_spacesRead`, the
set a load's merge began with), and where it began before, or the load failed,
the resync loads once more before it ends. A merge that began before the spaces
were known at all counts as none (Swift: `spacesRead` nil). A resync taken for
lost (C-330) holds nothing up: the news loads, as it does with none out.
Where nothing of the account has begun to be read (a start for Apple Health,
§3.9), the key is only noted: the first read takes the spaces with it.

- **Leak-rule refusals** (toasts, `'error'`): `reachableMembers` (folder),
  `sayAreaLeftOut` (an area member in a group's space: the same
  `LEAK_REFUSED.folder`; one in the personal space where no part can be
  written: 08 `areas.privateUnsavedWords`), widget create/update, linked milestone (`refuseLink`), `joinChallenge` (tracker
  and challenge in different places), `likeSubject` (any space subject),
  `postComment` (space type without `comment`), check-in trackers ('Trackers in
  a private space can’t be in a check-in.'). Silent sanitizers: `createTracker`
  drops an unreachable `source`, `keepReachableLinks` turns unreachable linked
  steps into plain not-done steps, `saveQuickLog` drops space items,
  `cleanCheckinTrackers` drops space URIs, `answerOccurrence`/`skipOccurrence`
  refuse a space tracker (`{ok:false}`) and never list a space entry URI,
  `mergedOccurrence` falls back to the local copy if the merge names a space,
  and the drain's backstop drops any public put that names a space.
- **The private-part backstops** (P8.3, P8.4; §1.20): `enqueuePut` and
  `enqueueBatch` refuse, with `PRIVATE_LEAK_WORDS` and nothing queued, a
  part put anywhere but this account's personal space, an area part not
  shaped as its folder's (`isFolderPartRecordFor`), a public folder naming
  a space URI, and a public entry that gains a private column's value (or
  a route it may not carry). The form-row writers ask the same question
  first (`refusesPublicRow`) so a refusal changes nothing on the device.
  The drain drops a part op found outside the personal space unsent.
  A part's destination is never inferred: its writer passes
  `privatePartSpace()` (or the held part's own space for a delete).
- **Auto-share is a hard stop for space trackers** (both share paths return
  before any bookkeeping).

### 2.11 Connected-tracker sync (forward and history)

`syncConnectedTracker(tracker, { history = false, records: given = null, capped: givenCapped = false })`:

```
if !agent || !did: { ok: false }
cur = currentTracker(tracker.uri) || tracker
if !isConnectable(cur) (substrate != 'number'): { ok: false }
conn = cur.value.connection; if !conn?.collection || cur.value.archivedAt || _syncing.has(cur.uri): { ok: false }
_syncing.add(cur.uri); changedMeanwhile = false
try:
  scale = cur.value.scale || 0
  connectedDate = localDateOf(conn.connectedAt) || todayLocalDate()
  since = history ? null : connectedDate
  { records, capped } = Array.isArray(given) ? { records: given, capped: !!givenCapped }   // P10: read already
                       : await listForeignRecords(agent, did, conn.collection)   // values only, up to maxPages
  now = currentTracker(cur.uri); if !now || now.value.archivedAt: { ok: false }   // deleted meanwhile (its entry deletes are queued), or archived
  live = now.value.connection
  if live?.collection && its definition or connectedAt isn't conn's: changedMeanwhile = true; { ok: false }
  edge = capped ? reachedDay(records, conn) : null    // the day the read stopped in: read in part
  recount = _recount.has(cur.uri)                     // the owner changed what is counted (connectTracker); kept on the device until then
  derived = deriveEntries(records, conn, scale, { since })   // [{ value: { date, value } }]
  derivedByDate = Map(date → value)
  existing = state.entriesByTracker[cur.uri] || []
  manual = existing.filter(e => !e.value?.auto); manualDates = Set(manual dates)
  autoByDate = Map(existing auto entries by date)
  puts = []; deletes = []
  for (date, value) in derivedByDate:
    if manualDates.has(date): continue             // never overwrite a manual log (same rkey)
    prev = autoByDate.get(date)
    if isLeft(date, value, prev): continue         // a capped read only (below)
    if !prev || Number(prev.value.value) !== Number(value): puts.push({ date, value, backfill: date < connectedDate })
  if live?.collection && (!capped || (recount && edge)):   // disconnected meanwhile: nothing is taken away
    for date in autoByDate.keys():
      if !history && date < connectedDate: continue   // forward never prunes pre-connect history
      if edge && date <= edge: continue
      if !derivedByDate.has(date): deletes.push(date)
  recounted = _recount.delete(cur.uri)
  if no puts and no deletes: if recounted: persist(); { ok: true, capped, changed: 0 }
  nextAuto = Map(autoByDate)
  for d in deletes: nextAuto.delete(d); items.push(a delete of deterministicEntryRkey(cur.uri, d) in spaceOf(now))
  for p in puts: record (connected shape, §2.9, of `now`); nextAuto.set(date, { rkey, value: record }); items.push(its put)
  set({ entriesByTracker: { ...state.entriesByTracker, [cur.uri]: [...manual, ...nextAuto.values()].sort(byEntryTime) } })
  persist()
  enqueueBatch(items)                                // from the read on, one step: no log by hand or delete lands in between
  { ok: true, capped, changed: puts.length + deletes.length }
catch: { ok: false }          // transient; next resync retries
finally: _syncing.delete(cur.uri); if changedMeanwhile: syncConnectedTracker(cur)   // not waited for
```

- **A read cut short** (`capped`) proves nothing about the day it stopped in
  (`reachedDay`: the latest day among the last 10 records read, as any one may
  be dated back) or the days before. `isLeft`: no such day known → every day;
  that day itself → left; a day before it → left, but for one an import finds
  that isn't held yet; a `distinct` count that isn't a recount → up to the last
  day counted a day may only come down, since a value first seen before what
  was read looks new on the next day it comes up. No counted day is taken away,
  except one read whole when the owner has just changed what is counted
  (settings say "Saving counts the days since … again, the new way.").
  Swift: `AutoEntryDiff.Cut` and `Mode.leaves`, `store.recounts`. What is to
  be counted again is kept in the snapshot (`recount`, §3.6; the web's
  `tracker-only-here-<did>`), so a launch after
  one that ended first, or that couldn't read the source, still does it; it
  goes with Disconnect, with the tracker, and with the snapshot at sign-out. A
  snapshot without it has nothing to count again.

- Forward mode runs after EVERY landed load for every connected tracker, a
  source at a time (`syncAllConnections`, web `c8fe5884`): what three trackers
  count of one collection is read once, and each counts it, in the order of the
  sources' first trackers. A tracker that is being counted already, or has come
  to count something else by the time its source's turn comes, is left out of
  that read. A source that can't be read stops no other, and its trackers are
  counted after the next load; the session or the account changing stops them
  all. While the source was out: a tracker disconnected is left alone, one told
  to count something else is counted again the new way, one deleted or archived
  is not written for. An archived one is left out: it catches up
  with the first sync after it is unarchived. An archived tracker isn't synced
  by any other way either, and an import into one is refused with the archived
  toast.
- History (backfill) mode only adds when `capped` (a paging cap); when the
  whole collection was read it also deletes auto days that no longer count.
- **From a day on** (D-45, C-314; `importPastFrom(tracker, day)`, a history sync
  with `from`): only the days from that one on are brought in, earlier ones left
  alone, counted or not. It isn't the whole past, so `backfilledAt` is not
  stamped and Bring in past history can still bring in the rest. Anything but
  a day answers `{ ok: false }` and reads nothing.
- **`readOtherApps()`** (D-45; 11 §9.1, 12 §10.4): the newest records of each
  collection `AppSuggestions.reads` names and the account's repo has
  (`describeRepo` first, so an account with no such app costs one request), at
  most three pages each, side by side. One that can't be read is left out. nil
  when the collections can't be listed or the account changed meanwhile, which
  is never read as having none. It asks `mayWrite(did)` before and after.
  `AppSuggestionsModel` holds it for the two screens: in memory, five minutes,
  one account (`OtherAppsKept`), asked again once the connection is back.
- Disconnected while an import reads, the days it counted are kept (they are
  the owner's logs now), none is taken away, and nothing is stamped: writing
  `backfilledAt` would connect the tracker again.
- Given records (P10, D-31). `given` is the source's record VALUES, already
  read by the caller (a Books or Films page reads the whole collection, so
  it isn't read twice); anything not an array reads the collection as
  before. Every other step is the same: the same guards, the same
  `_syncing` de-dupe (a second sync of the same tracker while one runs
  answers `{ ok: false }`), the same derive and diff. `givenCapped` stands
  for the read's cap, so a capped history sync takes no day away.
- **Given while another runs** (`_countNext`, `syncOver`; Swift:
  `SourceCounts`). It still answers `{ ok: false }` at once, but the records
  given are kept and counted as that one ends, of what the tracker counts by
  then: the one running may have read its source before the book was there. The
  newest given stand; those of a read begun before the one running are
  older than what it counts, so they are let go.
- **Given by a save** (`before`, the web's `was`). The records a page holds may
  have been read hours before, and a load have counted since what the other app
  added. So a save's count changes only the days the save changed, and of those
  only the ones whose entry still says what the records came to before it
  (`AutoEntryDiff.changed`); the whole of it is the read's after the save. It
  isn't the recount that is owed after what is counted was changed.
- `syncLibraryCount(tracker, records, { capped = false })` (P10; `before` and
  `began` passed on as they come): the count
  sync for a Books or Films tracker (14 §2.10 calls it, from the library
  store's read). `cur = currentTracker(tracker?.uri) || tracker`; no `cur`,
  `cur.value.archivedAt` set, or `records` not an array → `{ ok: false }`.
  Else each item is read as its `value` when its `value` and `uri` are both
  truthy (a whole record `{ uri, cid, value }`), else as itself (a value
  already), then the falsy items are dropped, and the result is
  `syncConnectedTracker(cur, {
  history: !!cur.value.connection?.backfilledAt, records: values, capped })`:
  the whole collection once its history was brought in, else from the day
  it was connected, as every load's forward sync counts. A tracker the store
  doesn't hold, signed out, or one not a connected `number` tracker still
  answers `{ ok: false }` from `syncConnectedTracker`'s own guards; the
  library store skips space and archived trackers before it calls (14
  §2.10). The derive is 05's `deriveEntries` over the library's connection
  (`library.js#libraryConnection`: a book on the local day its
  `finishedAt` names, a film on its `experiencedOn`, a bare date read as
  that local day, `connection.js#recordLocalDate`).
- `networkAccount()` (P10): `agent && did ? { agent, did } : null`. The
  library service's writes go over the network, never the outbox (the web's
  architecture rule 16), so they take the account from here; signed out it
  is `null` and the library store answers its own "Signed out" (14 §3.9).
  Its callers are the library store's reads and saves, the book sheet (the
  agent a cover is uploaded through) and the film sheet (the DID its list
  items name) (14 §2.11).
- `backfillWithFeedback` toasts (verbatim):
  - failure online: `'Couldn’t bring in past history. Try again.'` (`'error'`)
  - failure offline: `'Bringing in past history needs a connection. Try again when you’re back online.'` (`'error'`)
  - success: `` res.changed ? `Brought in ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ', from your latest records only' : ''}.` : 'Nothing new to bring in.' `` (`'success'`)
- `connectTracker(tracker, connection)`: `prev` = current connection; `same =
  prev?.collection === connection?.collection`; `connectedAt = same &&
  prev?.connectedAt ? prev.connectedAt : nowIso()`; `conn = { ...connection,
  connectedAt }`; if same and `prev.backfilledAt` and the new one has none, keep
  it; if `prev` counted something else (another definition), `_recount.add(uri)`;
  `await updateTracker(tracker, { connection: conn })`; `await
  refreshConnection(tracker)`.
- Manual writers refuse connected trackers (`hasConnection(current || passed)`
  = `!!tracker?.value?.connection?.collection`): `logNumber`, `editDay`,
  `stepCounter` toast 'It logs itself from another app, so there’s nothing to
  log by hand.'; `clearDay` returns silently.
- `copyTracker` re-stamps `connection.connectedAt = nowIso()` and deletes
  `backfilledAt` (a copy starts tracking now). A Books or Films tracker's
  copy too, Duplicate and Track this too alike: its connection keeps its
  collection, metric, date field and filters, so 14's `libraryOf` reads
  the copy as the same library, and the copy counts its own account's
  records from now, its past only once asked (`backfillWithFeedback`; 12
  §9.3).
- `seedOnboarding` fires `refreshConnection` for each created connected tracker,
  or, for an item with a `past` (`SeedPast`, D-45), `backfillConnectedTracker`
  (`.all`, Books and Films) or `importPastFrom` (`.from(day)`, the last 30 days)
  with nothing said. Each waits out a count already reading that tracker, ten
  seconds at most (`startConnections`, `onceFree`).

### 2.12 Auto-share hooks

`maybeAutoShare(tracker, { isNew, rkey, valueScaled, prevMaxScaled })`,
wrapped in try/catch that swallows everything, and `sendWaitingShares()`
(below) after it whatever it decided:

```
if !isNew || !agent || !did: return
cur = currentTracker(tracker.uri) || tracker; share = cur.value.share
if !share?.enabled: return
if preferences.value.autoShareEnabled === false: return           // global pause
if hasConnection(cur) || cur.value.archivedAt: return
if spaceOf(cur): return                                           // hard stop
entries = state.entriesByTracker[tracker.uri] || []
trigger = share.trigger || 'cadence'; due = null
cadence: every = Math.max(1, Math.floor(share.every) || 1); if bumpAndShouldShare(did, uri, every).fire: due = `log:${rkey}`
goal:    g = goalOf(cur); fromStart = g?.countFrom === 'start'                    // P9.3
         reached = substrate == 'time' || fromStart ? deriveGoalStatus(cur, entries).met === true : goalReached(cur, entries)
         latch = fromStart && g.startDate ? `goal:${stampDay(g.startDate)}` : 'goal'
         if goalOnBroadcast(cur) (08 §2, C-243) && reached && !hasFiredMilestone(did, uri, latch): due = latch
record:  if valueScaled != null && prevMaxScaled > 0 && valueScaled > prevMaxScaled: due = `record:${rkey}`
streak:  series = substrate == 'time' ? dailyItemCounts(entries) : entries
         m = streakMilestone(habitStreak(series, habitPeriod(cur), habitTarget(cur)))
         if m && !hasFiredMilestone(did, uri, `streak-${m}`): due = `streak-${m}`
if !due: return
if !hasSharedBefore(did, uri):                                    // the first is only ever offered
  if due is a milestone's: markMilestone(did, uri, due)
  openBskyCompose({ kind: 'log', trackerUri: uri, firstRun: true, ...dueShareContent }); return
holdShare(did, uri, due, { entry: rkey, day: todayLocalDate(), post: generateRkey() })
```

- **Sending what is due** (`sendWaitingShares`; Swift the same): after every
  new log and at the end of every resync (a launch, back online, on screen
  again), one pass at a time, online only. Each waiting post, the first due
  first: its tracker gone for good → dropped, not loaded → left. `day` isn't
  today, the tracker no longer posts by itself (the guards above), what it
  says isn't so any more, or this pass has posted the same words for the
  tracker → a log's own (`log:`, `record:`) is dropped, a milestone's is left,
  unmarked, for the next log that finds it met. Else `sendComposedPost` with
  the words as they are now (`dueShareContent`: the entry's note and value
  read then) at the held `post` rkey, so it can never be there twice.
  - Posted → a milestone is marked, the post dropped, and `Shared to Bluesky`
    (`'success'`, 2500) said once a pass.
  - A failure worth trying again (§2.4's `retryable`) → everything stays and
    the pass ends, without a word.
  - The host turns it down → marked and dropped as if posted, and
    `` `Couldn’t share ${name || 'your log'} to Bluesky.` `` (`'error'`).
  - It goes by itself only on the local day it became due: its words are about
    that day ("1:30 of Focus today", "this week"), and would read as news the
    next morning.

- The goal trigger and counting from a start (P9.3, D-30). A goal with
  `countFrom: 'start'` is read by `deriveGoalStatus` (04), which leaves out
  the entries before the start day (`goals.js#countFromDay`: the goal's
  `startDate`, else the tracker's `createdAt`); `metrics.goalReached` counts
  every entry, so it is used only for a goal counting everything on a
  tracker other than `time`. Its latch
  names the start day, `goal:YYYY-MM-DD` (`stampDay` of the stored noon
  stamp), so the same goal begun again (Start again, a new `startDate`) can
  post once more, and a goal reached before it moved never posts again for
  the old start. A goal counting from a start with no `startDate` (the
  tracker's `createdAt` is its start) and every goal counting everything keep
  the one `'goal'` latch: met once, never posted again, whatever its dates
  become. The latch strings are `shareStore`'s milestone keys (§1.17,
  §2.22), per device and per account like the others. Swift: `reached` is
  04's `GoalEngine.deriveGoalStatus(cur, entries:, now: clock.now()).met ==
  true` (the JS lets `now` default to the real clock; C-31), and the latch
  `"goal:"` followed by 04's `Dates.stampDay(g.startDate)` over `clock.cal`.
- The cadence counter bumps on every new datapoint even when the window fires
  a preview. The first post is a preview; the composer calls
  `markTrackerShared(uri)` only when the user actually posts.
- `isNew` per writer: `logNumber` = no entry that date before; counter = first
  write of the day; time/list/dataset/game end/log = always true; `editDay`,
  edits, restores never share; nor does `importWorkouts` (P8.6: no
  `maybeAutoShare`, no haptic and no toast per row, whatever the batch; its
  rows are `auto`, so a connected-style guard would refuse them anyway, and a
  backfilled row never counts). `prevMaxScaled` is only passed by number writers
  (`logNumber`: `allTimeMaxScaled(priorList)`; counter: max excluding today), so
  `'record'` can only fire for number trackers.
- `maybeAutoShareMilestone(tracker, step)` (called from `toggleMilestone` when a
  manual step becomes done): same guards minus connection/isNew; `ms =
  milestones`, `done = count(m.done)`, `total = ms.length || 1`, `pct =
  Math.round(done / total * 100)`. Trigger `goal`: `done >= total && total > 0`
  and not latched → due as `'goal'`. Anything else → cadence (every N
  completions), due as `` `log:${step}` ``, and only while that step is ticked.
  Content: ``accountabilityPost({ name: cur.value.name ||
  'My project', substrate: 'project', event, figure: { valueText: `${pct}%
  complete` }, share, handle, ref })``. Then the same: offered the first time,
  held and sent after. Note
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
tracker, `note` if `opts.note` truthy, else the day's own; upsert by date; persist; put; if it was a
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
- `reorderMilestones` writes nothing when the ids given aren't the steps' own
  one for one, so two steps sharing an id can't be reordered (the count check
  fails).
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
record = cleanRoutes(substrate,                                     // 09 workout.cleanRoutes (deletes only)
           { $type: collection,
             ...cleanFieldPrivacy(substrate, cleanMeasure(substrate, fields), { inSpace: !!space }),   // 08, 07
             createdAt: t0, updatedAt: t0 },
           { inSpace: !!space })
if record.visibility === undefined: record.visibility = getDefaultVisibility()      // Public unless the account says otherwise (D-35); a health tracker's is always passed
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
updatedAt, archivedAt, reached, visibility` from the source (what the original reached
is its own, web P21.3); `opts.visibility` → set
`'public'` or `'unlisted'`; milestones: linked rows lose `done`/`doneAt`, manual
rows get `done: false, doneAt: undefined`; connection re-stamped (§2.11);
then (P9.2, P9.3, D-30) the goal's plan starts when the copy does, since the
copy has none of the original's entries:

```
if fields.goal && hasPlan({ substrate, value: fields }, fields.goal):            // 04 GoalPace.hasPlan
  fields.goal = restartedGoal({ substrate, value: { ...fields, createdAt } }, { now: new Date() })
else if fields.goal?.startDate:
  fields.goal = { ...fields.goal, startDate: dayStamp(todayLocalDate(new Date())) }
```

`createdAt` there is the SOURCE record's (the one dropped from `fields`
above), so a plan with no `startDate` moves from the day the original was
made; a source with no `createdAt` moves from today, so its dates stay where
they were. `restartedGoal` (04 §2.21) moves the plan to start today (or the
day after a By when that went by within the last 31 days and after the old
start, unless the moved By when would still be before today), whole months
kept as months and anything else by days, and stamps `startDate`; it passes no `countFrom`, so
the copy keeps the original's (a copy counting from its start counts from
its new start). A goal with no plan keeps its dates; only a `startDate` it carries
moves to today. A goal has no plan when it doesn't build over time (anything
but a reach; an average; a total or count per period; a per-day reading going
up, such as a counter's or a daily cadence's; a workout's moving time; a
project's) or has no By when and no checkpoint. A reading going down with a
By when or a checkpoint has one. Swift: 04's `GoalPace.hasPlan(_:_:cal:)`
(the JS passes the goal it reads; the overload without one reads the same
`value.goal`, `goalOf`) and `GoalPace.restartedGoal(_:now:countFrom:cal:)`
with `countFrom` left nil, each over a `TrackerRef` of the substrate's
collection whose value is `fields` (the restart's with the source's
`createdAt` set; neither reads its `uri`), `clock.cal` and `now:
clock.now()` (the JS reads `new Date()`; C-31). The restart is read as
`?? fields.goal`, since 04 answers nil where the JS returns the goal
itself; the moved `startDate` is
`Dates.dayStamp(clock.cal.dayKey(clock.now()))`. Both run before
`source` and routes, for Duplicate and Track this too alike. Then
`source?.uri` → `fields.source = { uri, did?, handle? }`; then (P8.6) `if
(source?.did && source.did !== did && 'routes' in fields) delete fields.routes`
(Track this too starts with routes off; Duplicate, your own, keeps them; a
copy with no `source.did` keeps them too), and by the same test `delete
fields.tile` (web D-58: how a tile is drawn is its owner's); and whoever's it
was, `delete fields.position` (web D-80: a copy goes where a new tracker does); `createTracker(substrate, fields,
{ space: opts.space })`. A measure, a column's visibility and routes are then
cleaned by `createTracker`, whoever built the fields (a copy, a clone, a
seed, an import of a template).

`updateTracker(tracker, fields)`:

```
if noAccount(): return
collection = TRACKER_COLLECTIONS[substrateOf(tracker)]      // substrateOf = t.substrate ?? t.kind
cur = currentTracker(tracker.uri) || tracker
substrate = substrateOf(cur) || substrateOf(tracker); space = spaceOf(cur)
record = cleanFieldPrivacy(substrate,
           cleanMeasure(substrate, { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }),
           { inSpace: !!space })                            // connecting, or a counter/toggle/rating, drops the measure
if 'prompt' in fields: cleanPrompt(record)
if substrate == 'dataset' && 'entryMode' in fields:         // fixed at create (D-28)
  if cur.value.entryMode === undefined: delete record.entryMode   // a plain form never becomes a workout
  else record.entryMode = cur.value.entryMode                     // a workout stays one (its sport is editable)
record = cleanRoutes(substrate, record, { inSpace: !!space })     // after the lock; `routes: undefined` leaves no key
if record.source?.uri && !canReference(space, record.source.uri): delete record.source
if 'milestones' in fields && Array.isArray(record.milestones): record.milestones = stripLinkedDone(keepReachableLinks(record.milestones, space))
replace the value of the tracker with that uri (keeping substrate/uri/cid/rkey/space); persist
enqueuePut(collection, tracker.rkey, record, space)
```

`deleteTracker(tracker)` (order matters):

```
if noAccount(): return
collection = by substrate; space = spaceOf(tracker); entries = state.entriesByTracker[uri] || []
cur = currentTracker(uri) || tracker
// its rows' private parts (P8.3), orphans included: personal-space rkeys by space
parts = Map<space, Set<rkey>>; addPart(sp, rkey) only when rkey && isPersonalSpaceUri(sp, did)
ownParts = state.entryParts.filter(p => p.value?.tracker == uri);  for p: addPart(spaceOf(p), partRkey(p))
for e in entries with e.part: addPart(spaceOf(e.part), e.rkey)
blind = !space && writesParts(cur) && partsAt == null ? privatePartSpace() : null   // 08 fieldPrivacy.writesParts
if blind: for e in entries without e.part: addPart(blind, e.rkey)                    // a part that isn't there is no failure
set({ trackers without it, entriesByTracker without its key, (ownParts.length ? entryParts without ownParts) }); persist()
forgetRefused(uri)                                  // its page then says it is gone, not unsaved (§1.18)
if runningTimer?.trackerUri == uri: await clearRunningTimer()
await enqueueDelete(collection, tracker.rkey, space)
heldPart = "space::rkey" → part value, from ownParts and from each e.part
items = entries' rkeys → { type: 'delete', collection: entry, rkey, space }
for (sp, rkeys) in parts: for rkey: items += { type: 'delete', collection: entryPart, rkey, space: sp, after: true, base?: heldPart[sp::rkey] }
await enqueueBatch(items)                            // ONE transaction: entry deletes, then their parts' (§2.26)
for f in folders IN A SPACE whose members include uri: await updateFolder(f, { members: without uri })
await dropFromAreas(uri)                             // every area whose joined order holds it, its part too (§2.28)
list = (await confirmSingleton('checkins')) ? checkinList() : []
if any check-in lists uri: await putCheckins({ checkins: list.map(c => ({ ...c, trackers: c.trackers without uri })) })
```

`writesParts(tracker)` (08) is true for a form that has, or may have,
parts (a private column, or private routes). The blind deletes are the one
place a part is deleted without the store holding it: deleting the tracker
means every row goes, so a part the host has for one of its rows can only be
an orphan. A tracker whose routes are Public writes no part, so it gets none
(check-spaces "deleteTracker's blind deletes, never for Public routes").
`deleteRow` and an import are never blind (§2.26).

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
if noAccount(): return null
v = challenge.value || {}; substrate = v.substrate; none → null
tpl = v.template || {}
record = { name: v.name || 'Challenge', visibility: 'public' }
if v.icon || tpl.icon: record.icon = v.icon || tpl.icon
if substrate != 'project': record.inputMethod = tpl.inputMethod || (dataset ? 'form' : time ? 'clock' : 'value')
workout = substrate == 'dataset' && tpl.entryMode == 'workout'              // P8.5
if workout: record.entryMode = 'workout'; if SPORT_IDS.includes(tpl.sport): record.sport = tpl.sport   // 09 Workout.sportIds
for k in ['unit','scale','dimension','rating','vocabulary','categories','fields','rollups']: if tpl[k] !== undefined: record[k] = tpl[k]
if workout:                                                                 // no totals; its sport's default tiles
  delete record.rollups
  record.metrics = defaultMetrics(record.sport ?? null)                     // 09: Workout.defaultMetrics(Workout.sportEntry(record.sport)) (C-183)
                     .filter(m => !isBrokenMetric({ substrate: 'dataset', value: record }, m))   // 07: none over a column it has off
if record.fields !== undefined: record.fields = stripForTemplate(record.fields)    // 08: columns start public (D-26); then a workout's heart rate is unlisted unless the challenge counts it (D-35, HealthData.withHeartVisibility)
if substrate == 'number' && record.inputMethod == 'value' && isDimension(tpl.dimension):   // P8.1
  record.unit = DIMENSIONS[tpl.dimension].base; record.scale = DIMENSIONS[tpl.dimension].scale
else: delete record.dimension
if record.fields is an array with any f.unitOverride !== undefined: each such field loses `unitOverride`, and its `precision` (web D-54: `unpinned`, 06); others kept by identity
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
array → `template = { ...template, milestones: keepReachableLinks(ms, space) }`;
then `bare = stripForTemplate(template.fields)` (08: no column's visibility in
a template), and `template = { ...template, fields: bare }` only when `bare`
is a different object (nothing to strip leaves the record as it was).

A challenge clone's metrics are the only metric logic in the store (P8.2):
a template never carries `metrics`, Duplicate and Track this too keep them
through `copyTracker` as any field, and a connection's re-targeting lives in
the connection editor (`hooks/useConnectionEditor.js`), not here. `connectTracker` and
`disconnectTracker` are unchanged.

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

Setup record shape: `{ $type: 'app.ethogram.checkins', checkins: [{ id,
name, trackers: [uri], schedule: { kind, count?, period?, days? }, paused?,
pauses?: [{ start, end? }], …unknown }], pausedUntil?, pauses?, createdAt,
updatedAt }`. Clock times, random windows, reminders and Later NEVER reach it.

### 2.19 Check-in occurrences

Record `app.ethogram.checkin/<checkinId>-<YYYY-MM-DD>-<n>`:
`{ $type, checkin, date, n, answered: [trackerUri], skipped: [trackerUri],
entries?: [entryUri], startedAt, finishedAt?, createdAt, updatedAt }`.

- `startOccurrence(checkinId, date = today, n = 1)`: no did → null; `num =
  Math.trunc(Number(n))`; refuse unless `CHECKIN_ID_RE.test(String(checkinId ||
  ''))`, `ISO_DATE_RE.test(String(date || ''))`, `1 <= num <= 99` → null. rkey =
  `${checkinId}-${date}-${num}`, built inline: only the shape is checked,
  so an impossible day (`2026-02-30`, `2026-13-45`) passes and is written.
  The port builds it inline too (it may call `isValidCheckinId(_:)` in
  `Util/RecordKeys.swift`, the same ASCII pattern), never through that
  file's `occurrenceRkey(checkinId:date:n:)`, which also wants a real day
  and answers nil for those (§5.9). Existing in state → returned untouched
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
- `noteOccurrencesHeld(records)` (at init, with the snapshot's records): the
  same for each with no op queued, so an edit made before the first load has
  landed doesn't undo what another device changed since.
- `putMergedOccurrence(op)` (the drain's put of an occurrence; I-122, settled)
  reads, merges and writes, at most `OCCURRENCE_TRIES` = 5 times:

```
held = (await agent.com.atproto.repo.getRecord({ repo: did, collection, rkey })).data
   catch e: if !isRecordNotFound(e) && worthReading(e): throw e       // else none held (§2.4)
if !held.value: record = op.record; swap = null                       // Swift `.absent`: only if there is still none
else: base = _occSeen.has(rkey) ? _occSeen.get(rkey) : (op.base ?? null)
      merged = mergeOccurrenceValues(op.record, held.value, base)
      record = namesSpace(merged) ? op.record : merged; swap = held.cid || undefined   // `.version(cid)`; no cid: a plain put
putRecord({ …, record, swapRecord: swap })
   catch e: if isSwapRefused(e): again, from the read; else throw e
```

  Refused five times, the op stays queued for the next flush and the rest of
  the pass goes on. No other write names a version.

- `occurrenceFlushed(op, written)`: `j = journal.get(op.key)`; `newer = !!j &&
  j.op.id !== op.id`; `_occSeen[rkey] = newer ? op.record : written`; if newer,
  or `written === op.record`, or `sameOccurrence(written, op.record)` → done.
  Else: if `j` (this op kept for an active load) → `j.op = { ...j.op, record:
  written }`; replace the state row's value with `written`; persist.
- `mergeOccurrenceValues(local, server, base)` (utils/checkinFlowMerge.js, pure):
  no server → local; no local → server; `answered`, `skipped`, `entries` are
  three-way set merges (`threeWay(local, server, base)`: local minus what the
  server removed since base, plus what the server added since base, capped at
  64 for `answered` and `skipped` and 128 for `entries`); a tracker in both answered and skipped keeps this device's own choice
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
  uris (missing dropped); none → skip; `createArea({ name: g.name, members },
  { quiet: true })` (P8.4: each group is an area, no icon, no description,
  nothing said about a member left out; §2.28); then `refreshConnection` for every created connected tracker, or
  its past (§2.11)
  (fire-and-forget). An item with a `space` (a pick kept in a private space, C-315)
  is made there, `createTracker`'s destination. Returns created trackers in order.
- `saveQuickLog(next)`: `normalizeQuickLog(next)` (utils/quicklog.js) → `{ items,
  removed }`; keep `it.type === 'folder' || canReference(null, it.uri)`;
  folders keep only public children; `removed` filtered to public uris.

### 2.21 Toast strings (complete, verbatim)

| Where | Message | Type, ttl |
|---|---|---|
| drain drop of puts (one toast per pass, `droppedWords(count)`) | `A change couldn’t be saved and was reverted.` (count 1); `` `${count} changes couldn’t be saved and were reverted.` `` (count 2 or more; the count runs on across passes while the toast is up, and a claim takes one off, §1.18) | error |
| drain leak backstop (once per pass, after the drop toast) | `A change that would have made private space data public wasn’t saved.` | error |
| enqueue's private-part backstops (P8.3, P8.4; said at once by `refusePrivateLeak`, nothing queued) | `A change that would have made private space data public wasn’t saved.` (`PRIVATE_LEAK_WORDS`) | error |
| a private value that couldn't be saved (`addRow`, `editSplitRow`, `importWorkouts`; once while it shows) | `` `${names} wasn’t saved: it’s kept in your private space, which isn’t available here.` `` (one column) / `` `${names} weren’t saved: they’re kept in your private space, which isn’t available here.` `` (several, `a, b and c`); `which hasn’t loaded yet.` in place of `which isn’t available here.` for an edit before the parts are read (e.g. `Heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet.`) | error |
| an area's private member that couldn't be saved (`sayAreaLeftOut`, `writeArea`'s stranded refusal; 08 `areas.privateUnsavedWords(names, reason)`, never deduplicated) | `` `${who} ${one ? 'wasn’t' : 'weren’t'} saved in the area: ${one ? 'it’s' : 'they’re'} kept in your private space, which ${reason === 'loading' ? 'hasn’t loaded yet' : 'isn’t available here'}.` ``; `who` the trimmed non-empty names joined `a`, `a and b`, `a, b and c`, else `A private tracker` (e.g. `Resting wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.`; `A private tracker wasn’t saved in the area: it’s kept in your private space, which isn’t available here.`) | error |
| an import's private values with nowhere to go | the row words above, `which hasn’t loaded yet.` where a part can be written (a held row's part not read yet), else `which isn’t available here.` (e.g. `Average heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.`) | error |
| outbox write failed | `Couldn’t queue an offline change.` (C-241, the web too: only for a change neither stored nor on its way, and not when a sign-out's or a switch's question has just said it: `unstoredAnswered`, set by `changesLeft`, cleared by `enqueue`) | error |
| archived tracker | `This tracker is archived. Unarchive it to log.` | info |
| auto-share posted (once a pass) | `Shared to Bluesky` | success, 2500 |
| auto-share turned down by the host | `` `Couldn’t share ${name \|\| 'your log'} to Bluesky.` `` | error |
| connected tracker | `It logs itself from another app, so there’s nothing to log by hand.` | info |
| guardrail | `checkGuardrail(...).message` (e.g. `Below the minimum of 2 km`) | info |
| stop, local clock orphaned | `This clock’s tracker is gone, so its session wasn’t saved.` | info, 4000 |
| stop, local clock not loaded | `This clock’s tracker hasn’t loaded yet. Try again in a moment.` | info, 4000 |
| stop, archived | `Unarchive this tracker to save the running session` (no period) | info, 4000 |
| linked milestone toggle | `This milestone completes automatically from its linked tracker.` | info |
| leak refusals | `LEAK_REFUSED.*` (`folder` is now `A tracker in a group’s space can’t be in an area.`; also said by `sayAreaLeftOut` for an area member in a group's space) | error |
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
device paces its own cadence; the counters are per DID. A post that is due
waits in it until it has gone (§2.12).

### 2.23 `spaceStore` rules

- `status` is `checking` from the bind until the host has answered, but for spaces
  this device kept as working (`ready` meanwhile). With no answer at all it ends
  `unsupported` with no reason.
- `refreshSpaces({ force })`:

```
if !agent || !did: { answered: false, listed: false }
g = gen; probe = await spaces.probeSupport(oauthClient, did, { force }); if g != gen: { false, false }
if !probe.supported:
  errorStatus = probe.error?.status ?? null
  if probe.reason == null && (state.supported || state.reason == 'pds'):   // no answer: what was known stands, a no too
     set({ error: probe.error?.message || null, errorStatus }); return { answered: false, listed: false }
  set({ status: 'unsupported', supported: false, reason: probe.reason,
        error: probe.reason == null ? probe.error?.message || null : null,
        errorStatus: probe.reason == null ? errorStatus : null }); writeCache()
  return { answered: probe.reason != null, listed: false }
try uris = both of: spaces.listSpaces(agent, { type: personal, authority: did }), spaces.listSpaces(agent, { type: group })
    if g != gen: { false, false }         // one listing that fails fails both; Swift: SpaceService.ownSpaces(did:)
    personal = the uri with type personal and authority == did; groups = type group → { uri, authority, skey, mine: authority == did }
    set({ status: 'ready', supported: true, reason: null, personal, groups, error: null, errorStatus: null }); writeCache()
    { answered: true, listed: true }
catch e: if g != gen: { false, false }
    set({ status: 'ready', supported: true, error: e.message, errorStatus: e?.status ?? null })   // keep the lists
    { answered: true, listed: false }
```

  `probeSupport` → `{ supported, reason: null|'backend'|'pds', error? }`
  (backend without the spaces capability → `'backend'`; a definite "not
  supported" from the PDS → `'pds'`, cached for that account; anything else →
  `reason: null`).
- `createGroupSteps(draft, resume)`: unsupported → `{ uri: resume?.uri || null,
  failed: 'space', pending: resume?.pending || [], named: !!resume?.named, error:
  null, unsupported: true }`. Else `runGroupSteps({ owner: did, members, name },
  resume, ops)` with `createSpace = (await spaces.createSpace(agent, group, {
  skey: TID })) || buildSpaceUri(did, group, skey)` (with `POLICY.member()`: it
  publishes its members to those in it), `putMember(uri, m) =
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

### 2.23a `groupStore` rules (D-34, 00 C-292, C-296, C-297)

**When it starts.** `initialize(did:)` paints what this device kept, then asks
the server's `capabilities()` (03 §2.8.17). No `spaces` and `groups` there →
`off`, `backend`, and what was painted goes from the screen but not from the
device. Else `waiting`, until the spaces are heard of: `ready`, or
`unsupported` with a reason or an error. A kept `unsupported` alone is not
heard yet: its probe is still out. The host's own no → `off`, `pds`. No answer
→ `error` (`ready` over kept groups), never `off`, and it begins again by
itself once the spaces work.

**`refresh()`**, one at a time, whoever asks meanwhile sharing its answer: the
inbox made (best effort, once a session); `myGroups`, the inbox's invites and
the group host's own list, together; then the profiles and rosters not read
yet (all of them again where the app is back in front), the requests sent from
here (`asked`: a roster with this account in it means it was let in, so its side
is written and `events` says so), and who is waiting at the groups it runs, five
at most, where it is signed in as the group. Profiles and rosters are read eight
groups at a time (`readsAtOnce`; the web asks for all of them at once), each
shown as it comes, and kept together at the end.

**Who is in a group** (web `c8fe5884`; 00 C-331). Who confirmed is in each
member's own repo, so a whole roster asks as many hosts as the group has members.
A launch asks two for each group (`loadOwnRoster`): the group's own, for its roles
and who was let in, and this account's, for whether it confirmed itself. That is
all its roles, a request it waits on and the people waiting go by. Everyone's is
read by what shows them (`loadRoster`): a group's page when it opens, and, for how
many there are, Groups and Friends' strip (`loadMemberCounts`, two groups at a
time, those not read yet). Reading again in front reads everyone only where a
screen had them. Until then a member's `isConfirmed` is nil, **not known**, and
nothing says of anyone not known that they haven't confirmed
(`AtGroupEntry`'s `hasAskedAll` is the web's `membersRead`); a member whose host
didn't answer stays as last heard, else not known, and so is one let in here
before everyone was asked. How many there are
(`memberCount`) goes by who is known to have confirmed and by the count last read,
which is kept on the device with the group (`lastCount`), and is nothing before
that. A smaller read that was out while everyone was read is older and isn't held.

- A list that didn't come keeps what was there. `error` is only for "no list,
  and nothing known". An inbox read cut short keeps the invites it had too, and
  the host's own list, where it didn't answer, the ones only it has.
- One invite for each group, newest first, none from a group you are in or
  whose invite you turned down here.
- A group joined or left while the lists were out stays as the action left it.
- Groups switched off by the server while they are being read stay off, and what
  was kept is left as it was.
- Being let in is said once, however many reads find it.

**`loadGroup`** asks the host about a request sent from here once the roster is
in, or closed to this account, and doesn't show it: no request any more means it
was turned down, or let in since the roster was read, which is read once more
to tell. Let in, its side is written and said as `refresh()` does. A roster that
couldn't be read says nothing of it.

**What is a group.** `isKnown(_:)`: one of yours, or a DID something of a group
was read under (its details or its settings, a role, a member, a tracker space).
Having looked is not enough: a person's handle may be typed too, and the private
groups on their account must stay where they are.

**When it is asked again**: the server says something else than before of what
it can do, heard at a sign-in or any check of the session, or the app is back
online (`recheck()`, which reads only where the last read got no answer); a page
or a sheet's own reads; and the app back in front
(`cameToFront()`), at most once in 15 minutes by the store's clock and never
while a read is out (C-296: the web's page is loaded again far oftener than an
app is). That last one reads the profiles and rosters again too, and its quarter
of an hour runs from when all of them were last read: a page's own `refresh()`
doesn't put it off.

**After every wait** it asks whether this is still the account that asked and
may still be written for (`holds`). If not: no state, no toast, nothing kept,
no further write. One exception: an account's own side of a membership, where
its other half has been sent. Being let in, starting a group and leaving one
each end in a write to the account's own repo (its confirmation, or that
gone), and `myGroups` lists by that record, so it still goes when the app is
in another account by then. It never goes once the account's data is being
deleted.

**A read of one group** is shared by whoever asks meanwhile, and is asked again
when something was changed there while it was out, if this is still the account
that asked, as before each further page of the requests. It ends `ready`, `closed`
(its members only), `refused` (this account's roles, or a host without the
method) or `error`; the last three keep what was there, but for a roster that is
`closed`: this account was put out, or never in, so the members and the address of
the tracker space go, from the cache too. The group's own host silent is an
`error`, never an empty group (`../web-faults.md` AB).

**An action** that fails says the host's words where it gave a code the app
knows (`AtGroups.errorWords`), else its own:

| Action | Words |
|---|---|
| `join`, `withdrawRequest`, `confirm`, `leave` | Couldn’t ask to join. · Couldn’t withdraw the request. · Couldn’t confirm it. · Couldn’t leave the group. |
| `declineInvite`, `deleteGroup` | Couldn’t turn the invite down. · Couldn’t delete the group. |
| `startGroup` (returned, never toasted) | Couldn’t start the group. · The host didn’t say what it made. |
| `signIn(asGroup:)`, `signOut(ofGroup:)` | Couldn’t reach the group’s host. · Couldn’t sign out of the group. |
| `saveProfile`, `setJoinPolicy` | Couldn’t save the group’s details. · Couldn’t change who can join. |
| `admit`, `deny`, `setRoles`, `remove` | Couldn’t let them in. · Couldn’t turn the request down. · Couldn’t change their roles. · Couldn’t remove them. |
| `invite`, `revokeInvite` | Couldn’t send an invite. · Couldn’t take the invite back. |
| `setUpTracking`, `setTrackingRoles` | Couldn’t set up tracking in the group. · Couldn’t change who takes part. |
| `saveRole`, `removeRole` | Couldn’t save the role. · Couldn’t remove the role. |
| `saveRule`, `removeRule`, `setRuleOrder` | Couldn’t save the rule. · Couldn’t remove the rule. · Couldn’t save the order. |
| `loadPolicy` (unless `quiet`), `setProfilePublic`, `setListed` | Couldn’t read the space’s settings. · Couldn’t change who can see the group. · Couldn’t change whether the group can be found. |
| what was to be written over is gone, or there already (nothing is sent; the app's own words) | They aren’t in the group any more. · That role is gone. · That rule is gone. · That request is gone. · The group’s details are gone. Save again to write them anew. · There’s a role with that name already. |
| what would leave it wrong (the same) | the words of `roleDeleteProblem`, for a role someone was given meanwhile · Pick at least one role, or nobody can take part. |

**A record is written whole, and several people may run a group (C-297).** So
the one about to be written is read again first, and only what was changed here
goes over it: each such action takes what was shown (`from:`) beside what it is
to be.

Only the group's own repo is read for it (`ownRoster`, 00 C-299), so a member
whose host is slow holds nobody up: who has confirmed stays as last read, and the
whole roster is read after where someone new is in it. Nothing slow stands
between that read and the write, a picture's upload least of all. What another app
put in the record goes back as it was.

- `admit`, `setRoles`: the roles put on and taken off, over the ones they have
  now, with the day they came in. `setRoles` writes nothing for someone who left,
  `admit` nothing for someone whose request has gone.
- `saveRole`: the fields changed, the permissions and roles to give ticked or
  unticked; its unnamed permissions as they are now. A role with no name of its
  own doesn't get its id for one. A new role goes over none made meanwhile.
  `removeRole` leaves one that someone has by now.
- `saveProfile`: a new picture goes up, then the record is read; the patch holds
  only the fields typed in, the picture and the rest are the record's. Details
  someone deleted meanwhile aren't made again from half a patch: the press after
  that writes all the sheet shows.
- `saveRule`: the title or the text, where the rule is now; a new one goes after
  the highest place there is. `setRuleOrder`: the rules in the order asked for,
  one made meanwhile after them, each written with its words of now, read again
  before it is; one that has gone isn't put back, and nothing is written where they
  stand in that order already (`AtGroups.stand(_:in:)`: with no two of one number,
  which a save stopped half way can leave). Stopped half way, the roster is read
  again.
- `setProfilePublic`, `setTrackingRoles`: the space's policy. Of the roles only
  the ones ticked or unticked are changed: one another app lets only read stays so.
  Where that would leave no role there is taking part, nothing is written.
- `setUpTracking` makes no space where the roster has one by now, and pressed
  twice makes one.

Read and then written, there is still a moment between: two admins saving the
same record within it, the last one stands.

`GROUP_SESSION_MISSING` is an `info` toast instead, "Sign in as the group
first.", and the entry's session reads signed out, its requests gone. It never
sets `needsSignIn` (C-291).

**What a success changes** follows the web's function of the same name.
`join` answers `admitted`, `pending` (kept in `asked`), `unknown` (the host
said neither, which is toasted too) or `failed`. That it asked is kept on the
device before the request goes, though no page shows it yet: an app ended before
the answer looks for it at its next start, and writes its side where it was let
in. Being in a group, or a space for its trackers
made or gone, refreshes `SpaceStore`: the group's space may now be one this
account reads.

Where Swift differs on purpose: let in and then no confirmation written →
"Couldn’t confirm it.", `.failed`, and the request stays in `asked`, so the
next `refresh()` confirms it; what is written whole is read again first (C-297);
a host that couldn't be read is `.unread`, not `.absent`.

### 2.24 Other small stores

- **Toasts**: ids increase from 1 per process; a toast with a falsy `ttl`
  stays until dismissed. `dismissible: false` draws no close button. A timed
  toast with an action lives at least `ACTION_TTL` (8000 ms); a held toast
  (focus or the pointer inside) does not time out and runs on with what it
  had left when let go (§1.17). Since PR #167 a dismissed toast (by its ttl,
  its close button or a caller) is first marked `leaving: true` and removed
  `LEAVE_MS` (160 ms) later, so the Toaster can fade it out; a second
  dismiss of a leaving toast, or of an unknown id, changes nothing (the same
  list); `toastShowing(id)` is false from the moment it starts leaving, so
  a caller that waits on "is it still up" (the unsaved-words dedupe, the
  dropped-write count) sees it gone at once. **One confirmation at a time**
  (web `574c75f2`): a toast is `brief` when it is timed, has no action, can be
  closed and is no error; a new toast, brief or not, dismisses the brief ones
  before it. The app's own: a toast that is the only word on something gone
  (`push(tellsOfLoss: true)`) takes no other's place and gives up its own to
  none: an account whose data was deleted elsewhere and a queue emptied for one
  (`heard`, `emptied`, 8 s as on the web), and what was taken out of Apple Health
  (25 §5.3).
- **Celebration**: see §1.17. A `celebrate` during a hold replaces any earlier
  deferred payload (only the last one is shown on release). `celebrate`
  returns its id; `retractCelebration(id)` drops one not yet said, or marks
  `retracted` so the toast already up comes down.
- **What was reached** (web P21.3, D-46; `GoalWatcher.jsx`, 04 §2.22):
  `ReachedRecorder(store)`, `follow()`ed by the app container for as long as the app
  runs, looks at the store on every change of its trackers, entries, private parts,
  units or account while it is ready, takes a `Completions.snapshot` with the one
  before as `prev`, and writes what `Reached.changes` gives through
  `TrackerStore.recordReached`. Its first look at an account writes nothing. The web
  does this in the watcher that celebrates; that one waits for a window here, and a
  goal can be reached by a log Siri or a widget makes with none, so it is a class of
  its own (C-305). Unlike the watcher it doesn't take a load's changes as its
  baseline: a goal reached by a log from elsewhere is written unless whoever logged it
  has. It reads `store.entriesByTracker`, never `effectiveEntriesByTracker`: the list
  is public and Apple Health's own figures stay on the device (C-305). Suite:
  `ReachedRecorderTests`.
- **Sync**: `waited` turns true only after `WAIT_MS` (3000 ms) of unbroken
  busy (`pending > 0 || syncing`) and false the moment it is not busy.
- **Notifications**: `markAllRead` with an item whose date doesn't parse makes
  `Math.max` NaN and stores `'NaN'` (read back as 0). Port faithfully or skip
  unparsable items (document the choice).
  A group's row is dated by whoever wrote the invite, so one from years ahead
  marks nothing past now, which would hide every row until then (C-292; the
  web's does). The AppView's rows are dated by its server.
- **Compose registry**: queue capped at 5, oldest dropped; drained in order on
  registration; a registered handler receives payloads synchronously.
- **Library** (P10; 14 §2.10, §3.9 own it): never persisted, so a cold start
  reads nothing from disk; the count it syncs is the store's own entries
  (§2.11), persisted as every connected tracker's are. Its reset is §3.10's.
  A forced read never joins one in flight, and a read that lands after a
  reset, after a newer one or for another account writes nothing (14 §2.10;
  the web's too since 25 December 2026).

### 2.25 Faithful-port quirks (keep, but know they are there)

1. `MAX_OCCURRENCE_ENTRIES = 128` matches the lexicon (`app.ethogram.checkin`
   `entries` has `maxLength: 128`; `answered`/`skipped` are 64), and so does the
   drain's merge (`utils/checkinFlowMerge.js`, `MAX_LIST`). Until 25 December
   2026 the web's merge cut `entries` to 64 (I-41 (a)); the port never did.
2. Gone: `restoreEntry` sorts by `byEntryTime`, as every list does.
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
18. Signed out, the mutations outside the 55 guarded ones refuse through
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
22. `_lastSince` is never reset (not by `resetTrackers` either), so a
    `since` stamped after a sign-in in the same tab is still later than any
    stamped before it. The JS module state dies with the page; a relaunch
    starts it at 0, and the ops it reads were not queued here
    (`mayHaveLanded`), which is what keeps that safe.
23. `_outboxLock` and `_unsavedToast` survive `resetTrackers`. A decision
    still running under the lock for the old account returns null when
    `sessionGen` moved and writes nothing more.
24. `retryable` says 501 is retryable; only a SPACE write answered 501 (or
    `MethodNotImplemented`, or `XRPCNotSupported`) is dropped. A public write
    answered 501 waits, and so does one answered a bare 404 (§2.4).
25. A part op's own put refused for good is counted by the dropped-write
    toast like any dropped put (it is not a tracker, so `refused` never
    names it). Its delete refused is silent.
26. `withPartRow` puts the new part first; a load's parts are in bundle
    order. Nothing reads `entryParts` by position.
27. Where spaces are known not to work, a load drops the row parts but holds
    the area parts (`mergeSpaceData`'s `!supported` branch): the asymmetry is
    deliberate (an area's page says its private trackers aren't available
    here and an edit there never touches its part; a row's private values
    simply aren't shown).
28. An area's `heldCopy` (no part space here: the copy this device holds
    takes the edit's order) is never queued and keeps its stamps; the next
    load that reads the part replaces it, and there the part's own order
    wins (§2.28).
29. A plain area (no part held, no space named in its folder) is edited by
    the store's own cascades (`dropFromAreas`, a tracker's areas through
    `toggleFolderMember` with a public member) on the raw path, so a member
    the store doesn't hold, or one that is neither a tracker nor a
    challenge, keeps its place byte for byte (check-spaces "a plain area's
    edit keeps GONE and DASH").
30. `toggleFolderMember` is not `async`: it returns `setAreaMembers`' or
    `updateFolder`'s promise, and signed out `Promise.resolve({ ok: false,
    refused: [] })`. `updateFolder` and `setAreaMembers`' raw path resolve
    `undefined` (`writeFolderRaw` returns nothing) while `writeArea` returns
    `{ ok, refused }`; `deleteFolder` returns `undefined` for a folder that
    is not an area and `{ folder, part }` for one that is.
31. `areaDetails` deletes a `name` that trims to nothing (an edit keeps the
    folder's name), but `createArea` passes `details.name || ''`, so an
    area made with a blank name is written with `name: ''`.
32. `privateUnsavedWords` names only the non-empty trimmed names, but counts
    those for `wasn’t`/`weren’t`: two private trackers whose names are not
    held (`trackerNamesOf` gives `''`) read `A private tracker wasn’t saved
    in the area: …`.
33. An import that started exactly 48 h before `now` is not `backfill`
    (`now - start > 48 h`); a millisecond more is. A `now` that isn't a
    finite time makes every row `backfill`.
34. `heldEntryRkeys` keeps the FIRST tracker (in `entriesByTracker`'s key
    order) holding an rkey. Two trackers can hold one rkey only across the
    public repo and a space (rkeys are unique per repo).
35. An import row whose cells are all private where no part can be written,
    and with no route, is skipped as `'invalid'` (nothing left to write),
    and nothing is said: the skip comes before the unsaved values are
    gathered, so the words name only rows that are written (a row with
    one public cell is written and its private cells said). A row is
    never written empty.
36. The JS units viewer resolves the device's system once per change of
    `preferences.units|did` (`systemFromPreference` returns a concrete
    system, cached in `unitsViewerSig`), so a device-region change in a
    running page is read only at the next sign-in or Units change. Swift
    re-reads it on the locale notification (07 C-156; §2.27).
37. P9.1: an account signed out of, or forgotten, on this device keeps
    its queued ops in the outbox (keyed by its DID) with nothing to
    drain them until it signs in here again; its share ledger
    (`tracker-share-<did>`) and notifications' last-seen
    (`tracker-notif-seen-<did>`) stay too. Only its snapshot, its three
    check-in device keys, `pushService`'s `tracker-push-sent-<did>`
    (`forgetPushAccount`; nothing on iOS) and (through `useAuth`) its
    spaces cache go (§2.30). Since 26 December 2026 this is a sign-out's
    alone: **Forget takes everything**, the queued ops too, after saying
    how many there are (`eraseAccountOnDevice`, 00 C-258).
38. P9.1: `deviceClockOf` for the bound DID reads the state, never the
    file, and for another DID any parse failure, a missing clock or a
    `trackerUri` that isn't a space URI reads false: an unreadable
    snapshot never blocks signing out of that account.

### 2.26 Private parts end to end (P8.3, P8.4)

The rule is never to lose a private value. A stale part (an old value kept
beside the entry the host has), a merged one and an orphan (a part whose
entry never landed, or whose entry is gone) are the accepted costs. The
split itself is 08's (`fieldPrivacy.splitRow`, `fieldPrivacy.resplitRow`,
`fieldPrivacy.partFor`, `fieldPrivacy.joinEntryParts`,
`areas.splitMembers`); everything here is the store routing it.

**1. What each writer queues.** Every write of a row (or an area) queues its
public op and its part op in ONE `enqueueBatch`, the part item last with
`after: true` (its op `ts` one millisecond later) and a `base` (the part the
host has as the store holds it: `null` for none):

| Writer | Items (in order) | Part `base` |
|---|---|---|
| `addRow` | put `entry` (public fields); with private values and a part space, put `entryPart` | `null` (a new rkey has no part on the host) |
| `editRow` → `editSplitRow` | put `entry` (the stored public record re-split, `prior`, `priorRoute`); then put `entryPart` when its values changed (or the rkey is in `_partsDecidedAway`), or delete it when the edit leaves none, or nothing | the part the row carried (`row.part.value`, or null) |
| `deleteRow` | delete `entry`; delete `entryPart` only when the store holds the part in the personal space | `part.value ?? null` |
| `restoreEntry` → `restoreSplitRow` | put `entry` (the stored public record), then put `entryPart` (the stored part) when there is one | `null` (with the delete still queued the part op's versions go on from that op; else the host has none) |
| `setEntryVisibility` (split row) | put `entry` only (`enqueuePut`, the part untouched) | |
| `deleteTracker` | delete every `entry`, then delete every `entryPart` (held, orphans, and blind ones while `partsAt == null`) | the held part, when held |
| `deleteParts` (load sweep) | `enqueueDeletes(entryPart, rkeys, space)` | none (no item `base`: the op rides alone, tag 0) |
| `importWorkouts` (§2.29) | per row, in batch order: put `entry` (with `prior`, `priorRoute`); then put `entryPart` (a new part, or the known one re-put) or delete the known part it no longer needs; one `enqueueBatch` for the whole import | the known part (`kp.value`, or null) |
| `createFolder` / `createArea` | put `folder` (public members); with a private member and a part space, put `folderPart` (the whole order) | `null` (a new rkey) |
| `writeArea` (behind `setAreaMembers`, `updateFolder`, `toggleFolderMember`, `dropFromAreas`) | put `folder` when its public members changed or name/description given; then put `folderPart` when the whole order changed (or the rkey is in `_partsDecidedAway`) and the gate is `ready`, or delete it when no member is private; a part write with no folder write rides alone | the held part (`held.value`, or null) |
| `deleteFolder` (an area) | delete `folder`; delete `folderPart` only when the gate is `ready` (the held one, or blind when the parts were read and none is held) | the held part, or null |
| `restoreArea` | put `folder`; put `folderPart` (the deleted one's members) when a part was held and a part space exists | `null` (with the delete still queued the part op's versions go on from it) |
| `deleteFolderParts` (load sweep) | `enqueueDelete(folderPart, rkey, space)` one by one, each once a session | none (rides alone, tag 0) |

`editSplitRow(tracker, cur, entry, stored, row, { fields, note })` (the
row `row = splitBaseRow(stored, entry)`):

```
edited = fields === undefined ? undefined : fields with key != null
space = privatePartSpace()
writable = !!space && (row.part != null || partsAt != null)
priorPart = row.part?.value || null
split = resplitRow(cur, edited, row, { writable })                    // 08
nextPart = split.part in ('delete', 'none') ? null : row.part || null
put = null
decidedAway = _partsDecidedAway.delete(`entryPart::${rkey}`)          // consumed by this edit
if split.part == 'put' && (decidedAway || !(priorPart && sameFieldValue(priorPart.fields, split.partFields))):
  put = partFor({ rkey, uri: row.uri, value: publicValueOf(row) }, split.partFields, { did, trackerUri, prior: priorPart })
  if put: nextPart = partRowFor(space, rkey, put, row.part?.cid ?? null)
  else: split = resplitRow(cur, edited, row, { writable: false }); nextPart = row.part || null   // nothing private moves
record = { ...publicValueOf(row) }; if edited !== undefined: record.fields = split.entryFields; note as usual
prior = storedPublicFields(stored, row); priorRoute = storedPublicRoute(stored, row)
if refusesPublicRow(record, prior, priorRoute): return { ok: false }  // nothing changed on the device
lost = unsavedPrivateKeys(cur, edited, record, nextPart?.value, row)
if lost.length: sayUnsavedPrivate(unsavedPrivateWords(cur, lost, space ? 'loading' : 'unavailable'))
dropSpace = split.part == 'delete' ? spaceOf(row.part) : null
rows with rkey → { ...publicRow(e), value: record } joined with nextPart when there is one
entryParts: put → withPartRow(nextPart); dropSpace → withoutPartRow(rkey, dropSpace); else unchanged
set(...); persist()
partItem = put ? put entryPart (space, after, base: priorPart)
         : dropSpace && isPersonalSpaceUri(dropSpace, did) ? delete entryPart (dropSpace, after, base: priorPart)
         : null
await enqueueBatch([put entry (record, prior, priorRoute), ...(partItem ? [partItem] : [])])
return { ok: true }
```

An edit that leaves the part as it was queues no part op: a part put still
queued from before stays as it is, and the drain sends it after this entry
put however old it is (`drainOrder`). The words are `'loading'` when a part
space exists (the parts aren't read yet), `'unavailable'` when it doesn't.

`restoreSplitRow(tracker, entry, remembered, list)`:

```
row = entry.part ? entry : isRememberedVersion(remembered, entry) ? remembered : entry
prior = storedPublicFields(row.part ? row : remembered, row); priorRoute likewise
if refusesPublicRow(publicValueOf(row), prior, priorRoute):
  if !remembered || row === remembered: return { ok: false }
  row = remembered; prior/priorRoute from remembered          // the row as last stored comes back instead
{ entry: publicRecord, part } = unjoinRow(row)                // 08
partSpace = part ? spaceOf(row.part) : null
partRow = part && isPersonalSpaceUri(partSpace, did) ? partRowFor(partSpace, rkey, part, row.part.cid ?? null) : null
append row, sort by byEntryTime; entryParts = withPartRow(partRow) when there is one; persist()
await enqueueBatch([put entry publicRecord (prior, priorRoute),
                    ...(part ? [put entryPart part (space partSpace, after, base: null)] : [])])
return { ok: true }
```

The part goes back exactly where it was stored, never re-split. A
check-in's revert (deleteRow then restoreEntry of the version before an
edit) puts the earlier fields back and leaves the part the edit added
deleted (check-spaces "a check-in’s revert").

**2. `enqueueBatch(items)`** (verbatim):

```js
async function enqueueBatch(items) {
  if (!did || !items?.length) return
  const t = Date.now()
  const ops = []
  const refused = new Set()
  for (const it of items) {
    const ts = t + (it.after ? 1 : 0)
    const parent = PARENT_OF_PART[it.collection]
    if (parent && refused.has(`${parent}::${it.rkey}`)) continue
    const extra = parent && it.base !== undefined ? { base: it.base } : {}
    if (it.type === 'delete') {
      const space = it.space || null
      ops.push({ key: outbox.opKey(did, it.collection, it.rkey, space), id: newOpId(), did, type: 'delete', collection: it.collection, rkey: it.rkey, space, ts, ...extra })
      continue
    }
    const dest = it.space || inferSpace(it.collection, it.record)
    if (refusePrivateLeak(it.collection, it.record, it.space || null, dest, it.prior, it.rkey, it.priorRoute)) {
      refused.add(`${it.collection}::${it.rkey}`)
      continue
    }
    ops.push({ key: outbox.opKey(did, it.collection, it.rkey, dest), id: newOpId(), did, type: 'put', collection: it.collection, rkey: it.rkey, record: it.record, space: dest, ts, ...extra })
  }
  if (!ops.length) return
  await enqueueOps(ops)   // journal, addStamped, the toast when offline and not stored, bumpPending, scheduleFlush
}
```

A part whose entry (or folder) put the backstop refuses is left out with
it. Deletes pass no backstop. One pending-count refresh for the batch.

**3. `since` and `stampOps`** (verbatim):

```js
function sinceFor(op, prev) {
  if (!prev || prev.did !== op.did) return ownSince(op)
  if (_sent.get(op.key) === prev.id || _tried.get(op.key) === prev.id || !_queuedHere.has(prev.id)) return ownSince(op)
  return sinceOf(prev)
}
function stampOps(list, queued) {
  const parents = new Map()
  for (const op of list) {
    if (!PARENT_COLLECTIONS.has(op.collection) || op.space) continue
    op.since = sinceFor(op, queued.get(op.key) || null)
    _queuedHere.add(op.id)
    queued.set(op.key, op)
    parents.set(op.key, op)
  }
  for (const op of list) {
    if (!isPartOp(op)) continue
    if (op.collection === C_.entryPart) _partsDropped.delete(op.rkey)
    const parentKey = outbox.opKey(op.did, PARENT_OF_PART[op.collection], op.rkey)
    const parent = parents.get(parentKey) || null
    const prev = queued.get(op.key)
    const older = prev && prev.did === op.did ? versionsOf(prev) : op.base !== undefined ? [hostVersion(op.base)] : []
    op.versions = pruneVersions([...older, versionOf(parent ? sinceOf(parent) : 0, op)], parentKey)
    delete op.base
    queued.set(op.key, op)
  }
}
```

A public entry or folder op stands for the oldest write no pass has sent:
its own `since` (its `ts`, made strictly later than the last stamped here,
since an entry and the next edit can share a millisecond), or the `since`
of the op it replaces when that op is still queued, was queued by this
page, and no pass in this tab has taken it (`_sent`) or sent it (`_tried`).
A part op's versions are the ones of the part op it replaces (or, for the
first, the host's part from `base`), plus its own, tagged with the `since`
of the public op of its rkey IN THE SAME BATCH (0 when there is none: it
rides alone), pruned.

**4. The decision.** `partDecision` and `refusedPartOp` (verbatim):

```js
function partDecision(versions, since, status, collection = C_.entryPart) {
  const left = (versions || []).filter((v) => (v.tag || 0) < since && status(v.tag || 0) !== 'refused')
  let k = -1
  for (let i = left.length - 1; i >= 0; i--) {
    if (status(left[i].tag || 0) === 'known') {
      k = i
      break
    }
  }
  const known = k >= 0 ? left[k] : null
  let record = known?.type === 'put' ? known.record : null
  let merged = false
  for (const v of left.slice(k + 1)) {
    if (v.type !== 'put' || !v.record) continue
    record = mergePart(collection, record, v.record)
    merged = true
  }
  if (!merged) return known && !known.host ? { type: known.type, ...(known.type === 'put' ? { record: known.record } : {}) } : null
  if (known?.host && known.type === 'put' && sameRecord(record, known.record)) return null
  return { type: 'put', record }
}
function refusedPartOp(live, op) {
  const versions = versionsOf(live)
  const status = (tag) => tagStatus(op.key, tag)
  const since = sinceOf(op) + (mayHaveLanded(op) ? 1 : 0)
  const target = partDecision(versions, since, status, live.collection)
  const removed = versions.some((v) => (v.tag || 0) >= since || status(v.tag || 0) === 'refused')
  if (!target) return null
  if (!removed && target.type === live.type && (target.type === 'delete' || sameRecord(target.record, live.record))) return undefined
  const next = { ...live, id: newOpId(), type: target.type, versions: [versionOf(0, target)] }
  if (target.type === 'put') next.record = target.record
  else delete next.record
  return next
}
```

In words: the versions tagged at or after the refused op's `since` rode
with refused writes and go (unless the op may have landed, `+1`: then its
own tag stays, as unsure); so do those of a write this tab saw refused.
Of the rest, the newest *known* one (tagged 0, or of a write this tab saw
land) is what the host's part should be; later puts (writes whose answer
never came) are merged over it column by column (an area's members the
same), later deletes skipped. `null` = nothing to send (the host's part
stays as it is, the live op is deleted); `undefined` = leave the live op as
it is; else a NEW op (new id, one version tagged 0) replaces it. While a
newer write of the record is queued (`decideRefused` sees another id at
`op.key`), nothing is decided: the next pass sends the part after that
write.

**5. The lock.** `underOutboxLock` (a promise chain per tab) runs three
critical sections whole, never interleaved: an enqueue's read of what is
queued + its stamping + its write (`addStamped`), a pass's snapshot + its
`_sent` marks, and a refusal's decision (`decideRefused`). So no pass takes
an op between the read that stamped a write and the write (check-spaces
"b3 direct", "v8", "the snapshot lock"), and no edit lands between a
decision's read and its write. Another tab draining the same outbox is not
covered.

**6. After a refusal.** A refused public entry op clears `partsAt` (a
folder op `folderPartsAt`): until a whole read, a row that doesn't carry its
part can't move a private value and an area whose part isn't held can't
write one. A decision that rewrites the part op to a put holds that record
as the store's part (`holdSentPart`); one that drops or rewrites it marks
the rkey in `_partsDecidedAway` (so an edit leaving the part as the store
holds it still queues it, until a load reads the parts); one that drops a
row's part op lets go of the held part (`unholdDroppedPart`, `_partsDropped`)
so the reload never joins the refused write's part to the host's entry.

**7. What can still lose a value, and the accepted costs** (docs/SPACES.md
"Private fields" → "Writes", verbatim):

> The accepted costs: a stale
> part (a value moved public or cleared by a write whose answer never
> came, kept in the part too); a merged one, column by column (a value
> from a write that may not have landed can stand in the part beside the
> host's entry); an orphan (a part whose entry never landed); and no hard
> cap on a part op's `versions` (one more for each round whose answer
> never came: a write sent with no answer, then an edit over it; and one
> more for each relaunch or sign-in followed by an edit while the part op
> is still queued, since the op that edit replaces wasn't queued by this
> page). Three things can still lose a value: a second tab on the same
> outbox whose pass took an op this page queued, whenever that pass ran
> (its sends aren't in this page's `_sent`, `_tried` or `_ambiguous`, nor
> under this page's lock, so this page reads that op as never sent: an
> edit here over it carries its `since`, and its refusal here takes the
> versions that rode with it); the part's own write refused for good (a
> 4xx on the space write, dropped as any 4xx is, and a put said by the
> dropped-write toast); and an outbox the browser evicts (IndexedDB
> cleared, storage pressure), which loses every write not yet sent,
> private or not.

On iOS the first does not arise (one process owns the outbox; App Intents
run in the app's process, 00 §3.17), the third becomes "the outbox file is
lost" (it lives in the App Group container, excluded from backup, 00 C-18),
and the second is unchanged. A part op's own put refused for good is said
by the dropped-write toast as any dropped put; it is not a tracker, so it
is never noted in `refused`.

**8. Reads.** §2.5 (the join after the overlay, the sweeps) and §2.10
(`mergeSpaceData`). Where spaces are known not to work here a load drops
`entryParts` (the base's `[]`) but holds `folderParts`; `partsAt` stays as
it was (null from the snapshot), so every private input locks and a write
never moves a private value (08 `fieldPrivacy.privateInputLocks`).

### 2.27 Units and metrics in the store (P8.1, P8.2)

**The units viewer.** Who reads the figures, and in which system (D-24,
D-25). The JS keeps a module registry in `units.js` (07 `setUnitsViewer`),
filled by the store:

```
set(patch): state = { ...state, ...patch }; syncUnitsViewer(); listeners.forEach(l => l())   // BEFORE listeners
syncUnitsViewer():
  pref = state.preferences?.value?.units
  sig = `${pref || ''}|${did || ''}`
  if sig == unitsViewerSig: return                    // unitsViewerSig starts null, never reset
  unitsViewerSig = sig
  setUnitsViewer({ system: systemFromPreference(pref), did: did || null })   // 07: the device's region when pref is absent
```

`initTrackers` calls it after setting the DID (so the owner's pin reads from
the first paint), `resetTrackers` after clearing it (signed out the DID is
null and the system is the device's). A screen re-rendering on a change of
the Units setting already reads the new system.

`setUnits(system)`: `!SYSTEMS.includes(system)` → `Promise.resolve()`
(resolves `undefined`, nothing queued); else `savePreferences({ units:
system })`, the ordinary merge-write (§2.7), whose `set()` re-points the
viewer. Not in the no-account list: `savePreferences` refuses for it
(§1.19).

Swift (07 C-156): no registry. `TrackerStore.unitsViewer` is a
computed, observation-tracked property: `UnitsViewer(system:
Units.systemFromPreference(preferences?.value["units"]?.stringValue, locale:
clock.locale), did: did, locale: clock.locale)` (the locale is what a figure
is printed in, 00 C-274). A view that reads it re-renders when the Units
setting or the account changes. A device-region change is picked up by
`localeChanged()`, which the app calls on
`NSLocale.currentLocaleDidChangeNotification` and `NSSystemTimeZoneDidChange`
(§3.9): it bumps an observed counter that `unitsViewer` and `viewsClock`
read, so the views re-read. That re-read is a
difference from the JS (§2.25 quirk 36), which 07 accepts. `setUnits(_
system: UnitSystem)` takes the enum, so the invalid case cannot be called;
a raw string from an App Intent goes through `UnitSystem(rawValue:)` first
and does nothing when it is nil.

**The measure backstop.** Every create and update passes 07
`MeasureRecord.cleanMeasure(substrate, value)` (§2.15): a `dimension` and a
`unitOverride` are kept only where they measure (a number amount not
connected, a dataset number column), with the dimension's base unit and
scale forced. So connecting a tracker, or making an amount a counter,
toggle or rating, drops its measure; a free-text record comes back as it
was. A challenge clone takes the template's dimension's base unit and
scale and never a pin (§2.16).

**The guardrail** (`logNumber`, `editDay`) passes the tracker as
`checkGuardrail`'s fifth argument, so a measured bound is said in the
reader's unit (`Below the minimum of 2 km`), 05 `guardrails.checkGuardrail`.

**Metrics** (P8.2) are derived, never stored by the store: a tracker's
`metrics[]` is an ordinary field, written through `updateTracker` from
settings, kept by `copyTracker` (Duplicate and Track this too), never on a
challenge's template. The one place the store builds metrics is a workout
clone in `joinChallengeByClone` (§2.16): its sport's default metrics (09
`workout.defaultMetrics`), less any that would start broken over a column
the template has off (07 `trackerMetrics.isBrokenMetric`).

**Workouts** (P8.5). A form's `entryMode` is fixed at create:
`updateTracker` keeps the stored one whatever `fields` says (a plain form
never becomes a workout, a workout stays one); `sport` is an ordinary
field. `cleanRoutes` (09) keeps `routes` only on a workout outside a space,
as exactly `{ visibility }`, on create and update (after the entryMode
lock), and `copyTracker` drops it for someone else's tracker.

### 2.28 Areas end to end (P8.4, D-27)

An area is a public folder of this account's (08 `areas.isAreaFolder`;
never a group's descriptor or a folder in a space). Its members are the
trackers and challenges in order; one kept in the personal space can't be
named by the public folder (the leak rule), so an area holding one keeps its
WHOLE order in a `app.ethogram.folderPart` in the personal space, rkey
= the folder's (08 `areas.folderPartFor`). The rules are 08's; the store:

1. **The gate.** `areaGateFor(folder)`: `'ready'` when a part space exists
   and the part is held or the parts were read whole this session;
   `'loading'` when a part space exists but neither; `'unavailable'` with
   no part space (08 `areas.areaPartGate`). No part is written until
   `'ready'`, except a new area's (`createFolder`: a new rkey has no part
   anywhere).
2. **The split.** 08 `areas.splitMembers(order, { partSpace })` → `{
   folderMembers, partMembers, part: 'put' | 'delete' | 'keep', dropped }`:
   the folder takes the public subsequence; with a private member and a
   part space the part takes the whole order (`'put'`); with none, a held
   part is deleted (`'delete'`); with no part space only the folder is
   written and the part is kept (`'keep'`). `dropped` holds members no
   record may name here (a group's space tracker; a personal one where no
   part can be written).
3. **One writer of members.** `setAreaMembers(folder, order)`: signed out,
   no uri, or not an area → `{ ok: false, refused: [] }`; a folder in a
   space (a group's descriptor) → `writeFolderRaw(cur, { members: order or
   [] })`, `{ ok: true, refused: [] }`; an area → `writeArea(cur, order)`.
4. **`writeArea(cur, order, extra = {})`**, close to verbatim:

```
rkey = folderRkeyOf(cur); partSpace = privatePartSpace(); held = folderPartOf(cur); gate = areaGateFor(cur)
list = uriList(order); curMembers = rawMembersOf(cur)
if gate != 'ready':
  inPart = Set(held ? uriList(held.value.members) : [])
  stranded = curMembers.filter(u => inPersonalSpace(u) && list.includes(u) && !inPart.has(u))
  if stranded.length:                                 // a pre-leak-rule folder naming a personal tracker: nowhere to keep it
    pushToast(privateUnsavedWords(trackerNamesOf(stranded), gate), 'error'); return { ok: false, refused: stranded }
before = gate == 'ready' ? null : editableOrder(cur)
refused = before ? list.filter(u => inPersonalSpace(u) && !before.includes(u)) : []    // added while the part can't be written
kept = refused.length ? list without refused : list
split = splitMembers(kept, { partSpace })                                             // 08
group = split.dropped.filter(u => !inPersonalSpace(u))
record = (extra has keys || !sameList(split.folderMembers, curMembers))
  ? withoutUndefined({ ...cur.value, ...extra, members: split.folderMembers, $type: folder, updatedAt: now })
  : null
if record && refusesPublicFolder(record, rkey): return { ok: false, refused: [] }       // nothing changed
partRow = dropPart = heldCopy = null
if split.part == 'put' && gate == 'ready':
  if _partsDecidedAway.delete(`${folderPart}::${rkey}`) || !held || !sameList(uriList(held.value.members), split.partMembers):
    value = folderPartFor(cur, split.partMembers, { prior: held?.value })           // 08: createdAt from prior, updatedAt now
    if value: partRow = { uri: folderPartUri(partSpace, cur), cid: held?.cid ?? null, rkey, space: partSpace, value }
elif split.part == 'delete' && held: dropPart = held
elif split.part == 'keep' && held:                    // no part space: the host's part is never written, but the copy
  members = kept.filter(u => !isSpaceUri(u) || inPersonalSpace(u))   // held here follows the edit (never queued, stamps kept)
  if members.some(inPersonalSpace) && !sameList(uriList(held.value.members), members):
    heldCopy = { ...held, rkey: partRkey(held), space: spaceOf(held), value: { ...held.value, members } }
patch = {}
if record: patch.folders = folders with cur's value = record
if partRow: patch.folderParts = withPartRow(folderParts, partRow)
elif dropPart: patch.folderParts = withoutPartRow(folderParts, partRkey(dropPart), spaceOf(dropPart))
elif heldCopy: patch.folderParts = withPartRow(folderParts, heldCopy)
if patch has keys: set(patch); persist()
sayAreaLeftOut(group, refused, gate)
items = record ? [{ put folder rkey record }] : []
if partRow: items += { put folderPart rkey partRow.value, space: partRow.space, after: true, base: held?.value ?? null }
elif dropPart: items += { delete folderPart rkey, space: spaceOf(dropPart), after: true, base: dropPart.value ?? null }
if items.length: await enqueueBatch(items)
return { ok: true, refused }
```

5. **`updateFolder(folder, fields = {})`**: signed out → nothing; not an
   area → `writeFolderRaw(cur, fields)`. Else `extra = areaDetails(fields
   without members)`; with `members` in `fields`: a plain area given no
   space URI → `writeFolderRaw(cur, { ...extra, members }, { clean: true
   })`, else `writeArea(cur, members, extra)`; without: a folder whose raw
   members name a space (written before the leak rule) →
   `writeArea(cur, editableOrder(cur), extra)` (the edit moves the private
   tracker to the part, or is refused and said); else
   `writeFolderRaw(cur, extra, { clean: true })` (the part left as it is).
6. **`toggleFolderMember(folder, memberUri)`** (not async): signed out →
   `Promise.resolve({ ok: false, refused: [] })`; an area (`isArea(cur)`)
   that is not plain or is given a space `memberUri` (`isArea(cur) &&
   (!isPlainArea(cur) || isSpaceUri(memberUri))`) → toggle in
   `editableOrder(cur)` (a new one appended) → `setAreaMembers`; else (a
   plain area given a public member, or a folder that is not an area) the
   raw toggle of `cur.value.members` → `updateFolder(cur, { members })`.
7. **`createFolder(fields = {})`**: `record = { $type, visibility:
   'unlisted', members: [], ...fields, createdAt, updatedAt }`; members
   naming no space URI → `reachableMembers(members, null)` (as always);
   else `split = splitMembers(uriList(members), { partSpace })`, the folder
   takes `folderMembers`, `sayAreaLeftOut(dropped non-personal, dropped
   personal, 'unavailable')`, and `'put'` builds the part row (`now` = the
   folder's `createdAt`). `refusesPublicFolder` → null, nothing changed.
   Then the folder first in `folders`, the part with `withPartRow`, persist,
   one `enqueueBatch` (put folder; put folderPart `after: true, base:
   null`). → the folder row.
8. **`createArea({ name, description, members = [] }, { quiet = false })`**:
   signed out → null. Each of `uriList(members)` is kept when it is not a
   space URI or 08 `areas.canJoinArea(currentTracker(u) || { uri: u }, {
   partSpace })`; else it goes to `personal` or `group`, said by
   `sayAreaLeftOut(group, personal, 'unavailable')` unless `quiet`. `details
   = areaDetails({ name: String(name ?? ''), description })`;
   `createFolder({ name: details.name || '', ...(details.description ? {
   description: details.description } : {}), members: kept })` (the
   trimmed, clamped description, never the one passed). No icon.
9. **`seedArea({ name, description, draft, system })`**: signed out → `{
   folder: null, created: [] }`; `items = templateSeedItems(draft, { now:
   new Date(), system })` (08); `createTracker(it.substrate, it.fields)`
   one at a time (a null result skipped), `made.set(it.id, uri)`; `folder =
   createArea({ name, description, members: templateFolderMembers(draft,
   made) })` (not quiet); then `refreshConnection` for each created
   connected tracker, fire-and-forget. → `{ folder, created }`.
10. **`deleteFolder(folder)`**: signed out → nothing; not an area → the old
    path (filter, persist, `enqueueDelete(folder, rkey, spaceOf(folder))`,
    returns `undefined`). An area: `partSpace = gate == 'ready' ?
    (held?.space || privatePartSpace()) : null`; no `partSpace` →
    `_areasDeletedHere.add(rkey)` (the load's sweep leaves its part for an
    Undo); set without the folder and the held part, persist; one
    `enqueueBatch` (delete folder in the public repo; delete folderPart in
    `partSpace`, `after: true, base: held?.value ?? null`, when there is
    one: blind when the parts were read and none is held). → `{ folder:
    cur, part: held }` (held may be null).
11. **`restoreArea({ folder, part })`** (Undo): signed out, no uri or value,
    or not an area → null. The folder's members less any space URI,
    `updatedAt` now (`createdAt` kept). A held `part` and a part space →
    a part row in the space its delete was queued in (`part`'s own when it
    is the personal space, else `partSpace`) via `folderPartFor(folder,
    part.value.members, { prior: part.value })`, cid null; a `part` but no
    part space → its copy back as it was (`partOfFolder([part], folder)`),
    never queued. `refusesPublicFolder` → null. The folder row `{ uri, cid:
    folder.cid ?? null, rkey, value }` first in `folders`, the part with
    `withPartRow`; one `enqueueBatch` (put folder; put folderPart `after:
    true, base: null`). → the folder row.
12. **Cascades.** `deleteTracker` (after its entries and parts) updates the
    folders IN A SPACE that list it through `updateFolder`, then
    `dropFromAreas(uri)`; `deleteChallenge` and `leaveChallenge` (someone
    else's challenge) call `dropFromAreas` too. `dropFromAreas` writes a
    plain area raw and any other through `setAreaMembers(editableOrder
    minus uri)`, so a personal tracker's removal rewrites only the part.
13. **Reads** are §2.5 and §2.10 (the area parts held where spaces don't
    work, the sweep of parts whose folder is gone, never one this session
    deleted). XP counts folders, never a part (`utils/leveling.js`).

The JS area writers are `async` only because the IndexedDB add is; none
awaits the network. In Swift they are synchronous (§3.4), as is every
writer that awaits only local work: `seedArea` too (`createTracker` and
`createArea` are synchronous, and its `refreshConnection` calls are
fire-and-forget `Task`s).

### 2.29 Imported workouts (P8.6, D-28)

`importWorkouts(tracker, workouts, { now = new Date() })`. `workouts`:
`[{ rkey, startedAt, endedAt?, fields, route? }]` as 09
`workoutImport`/`routeParse.previewWorkouts` gives them (`rkey` from 09
`route.importRkey`, `fields` from 09 `workout.importFields`, `route` from
09 `route.storedRoute`; never points). The whole of it:

```
refused(routes = 'none') = { ok: false, written: [], skipped: [], routes }
if noAccount(): return refused()
if !tracker?.uri || refuseArchived(tracker): return refused()        // archived: the usual info toast
cur = currentTracker(tracker.uri) || tracker
if !isWorkout(cur): return refused()                                 // 09
rv = routeVisibility(cur)                                            // 08
if rv == 'private' && routeWriteState(cur) == 'loading': return refused('loading')   // nothing written
partSpace = privatePartSpace(); partWritable = !!partSpace
keys = Set(orderedColumns(cur).map(f => f?.key).filter(Boolean))     // 09: the columns it has on
holders = heldEntryRkeys(); own = entriesByTracker[cur.uri] || []
writes = []; skipped = []; seen = Set(); lost = Set(); given = 0; kept = 0
for w in (Array.isArray(workouts) ? workouts : []):
  rkey = w?.rkey
  if typeof rkey != 'string' || !TID_RE.test(rkey): skipped += { rkey: string ? rkey : null, reason: 'invalid' }; continue
  if seen.has(rkey): continue                                        // the same workout twice in one batch: once
  holder = holders.get(rkey)
  if holder && holder != cur.uri: skipped += { rkey, reason: 'elsewhere', trackerUri: holder }; continue
  times = importTimes({ startedAt: w.startedAt, endedAt: w.endedAt }, { now })   // 09 WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)
  fields = the importCell(fv, keys) of each w.fields item, first per key
  if !times || !fields.length: skipped += { rkey, reason: 'invalid' }; continue
  held = own row with that rkey or null; heldValue = held ? (publicValueOf(held) || {}) : null
  kp = knownPart(cur.uri, held || { rkey })
  heldPublicRoute = held ? storedPublicRoute(held) : null
  heldPartRoute = kp && isRouteShape(kp.value?.route) ? kp.value.route : null      // 09 WorkoutRoute.isRouteShape
  partUnknown = !!held && !kp && partsAt == null && !partsUnreachable(spaceState)
  route = heldPublicRoute || heldPartRoute || partUnknown ? null : (w.route ?? null)   // routes already written stay
  split = splitRow(cur, fields, { route, partWritable })             // 08
  record = { $type: entry, tracker: cur.uri, trackerKind: 'dataset', date: times.date, startedAt: times.startedAt }
  if times.endedAt: record.endedAt = times.endedAt
  record.fields = split.entryFields
  if (heldPublicRoute || split.entryRoute): record.route = that
  record.visibility = cur.value?.visibility || 'unlisted'
  record.auto = true
  if (held ? heldValue.backfill === true : times.backfill): record.backfill = true
  record.createdAt = times.createdAt
  if heldValue?.note: record.note = it; if heldValue?.title: record.title = it
  if heldValue?.images is a non-empty array: record.images = it
  part = null
  if partWritable && !partUnknown && (split.partFields.length || split.partRoute || heldPartRoute):
    routeOpt = heldPartRoute ? {} : { route: split.partRoute ?? null }      // a part holding a route keeps it
    part = partFor({ rkey, value: record }, split.partFields,
                   { did, trackerUri: cur.uri, now: kp ? now : record.createdAt, ...routeOpt, prior: kp?.value })
  partRow = part ? partRowFor(partSpace, rkey, part, kp && spaceOf(kp) == partSpace ? kp.cid ?? null : null) : null
  kpSpace = kp ? spaceOf(kp) : null
  dropPart = partWritable && kp && (!partRow || kpSpace != partSpace) && isPersonalSpaceUri(kpSpace, did)
             && !(heldPartRoute && !partRow?.value?.route) ? kpSpace : null
  keepPart = !partRow && !dropPart && kp ? kp : null
  if !record.fields.length && !partRow && !record.route && !keepPart: skipped += { rkey, reason: 'invalid' }; continue
  prior = storedPublicFields(held); priorRoute = storedPublicRoute(held)
  if refusesPublicRow(record, prior, priorRoute): skipped += { rkey, reason: 'invalid' }; continue
  if !partRow: for fv in split.partFields: if keepPart doesn't hold fv.key with the same cellOf: lost.add(fv.key)
  base = held ? { ...publicRow(held), value: record } : { rkey, value: record }
  row = partRow ? joinPart(base, partRow, cur) : keepPart ? joinPart(base, keepPart, cur) : base
  if w.route != null: given++; if record.route || part?.route: kept++
  seen.add(rkey)
  writes += { rkey, record, row, partRow, dropPart, prior, priorRoute, base: kp?.value ?? null }
routes = rv == null ? 'none' : rv == 'private' && !partWritable ? 'unavailable' : given && kept == given ? 'kept' : 'none'
if lost.size: sayUnsavedPrivate(unsavedPrivateWords(cur, [...lost], partWritable ? 'loading' : 'unavailable'))
if !writes.length: return { ok: false, written: [], skipped, routes }
list = [...own without the written rkeys, ...written rows].sort(byEntryTime)
entryParts: for each write, without its dropPart's row, then withPartRow(partRow)
set({ entriesByTracker: { ...entriesByTracker, [cur.uri]: list }, (entryParts changed ? entryParts) }); persist()
items = for each write: { put entry rkey record, prior, priorRoute }
                        then { put entryPart rkey partRow.value, space, after: true, base } or
                             { delete entryPart rkey, space: dropPart, after: true, base }
await enqueueBatch(items)                                            // ONE transaction for the whole import
return { ok: true, written: writes.map(x => x.rkey), skipped, routes }
```

What the screen may assume (09 `workoutImport`, `useWorkoutImport`):

- **Idempotent.** The rkey is the start and the source's hash, so the same
  file again upserts the same rows (`createdAt = startedAt`, the same
  record), never duplicates. A row this tracker holds keeps its hand-added
  `note`, `title` and `images`, its own `backfill` flag, and the route it
  has stored, where it is.
- **Routes already written stay.** A stored route (the public entry's, or
  the known part's) is never moved or deleted by a re-import, whatever the
  routes setting says now; the file's route is placed by the setting only
  for a row with none stored. A held row whose part may be on the host
  unread (`partUnknown`) gets no route placed, and its part is neither put
  nor deleted (its private values wait, said as not loaded yet).
- **Never blind.** Only a part the store holds is ever deleted, as
  `deleteRow`'s.
- **One change.** One `set`, one snapshot and one outbox transaction for
  the batch; no `maybeAutoShare`, no haptic, no toast per row (only the
  unsaved-values words once, and the archived toast).
- **`routes`**: `'kept'` when every route given was written (in the entry
  or the part); `'none'` when none was given, routes are off, or a route
  given was not written (`given && kept < given`: a route of the wrong
  shape, or a held row whose part may be unread, `partUnknown`; the JS
  doc comment names only "none given" and "routes off");
  `'unavailable'` when routes are private and no part can be written here
  (no route anywhere, never a public one); `'loading'` when that isn't
  known yet (the early refusal, nothing written).
- **`routeWriteState(tracker)`** (§1.22) is what the import sheet reads
  before it offers Import; `heldEntryRkeys()` is what it reads to say
  "Already in Cycling."
- **Swift.** `importWorkouts(_:_:now:)` is synchronous (it awaits only the
  outbox add in the JS); `now: Date? = nil` reads `clock.now()` (a default
  argument cannot read `self`). The one JS caller, `useWorkoutImport`,
  passes `new Date()`. 09's import works in epoch milliseconds (C-181),
  so the store converts `now` once, `Double(JSEpoch.ms(now))` (04's
  `Util/Core/JSCalendar.swift`, built, internal to TrackerKit: the JS `getTime()`,
  a `Date` within float noise of a whole millisecond read as it), never
  `(now.timeIntervalSince1970 * 1000).rounded(.towardZero)`, which is one
  short for about 4 % of whole-millisecond `Date`s from 1970 to 2100 (09
  §3.2), and
  calls `WorkoutRoute.importTimes(startedAt: w.startedAt, endedAt:
  w.endedAt, nowMs:, cal: clock.cal)`. The rows come from 09's
  `WorkoutImport.importRows(_:_:cal:)`, which returns 02's `ImportWorkout`
  (I-58, settled at (a)); `fields` is `[JSONValue]` as
  `Workout.importFields` gives them (C-184). 20's HealthKit import
  passes three more arguments (C-211): a per-workout `backfill:
  Bool?` (true forces it, nil keeps the 48 h rule, a held row still keeps
  its own), a batch `visibility: String?` (nil is the tracker's, as here)
  and an `origin: String?` stamped on every op it queues (C-210).
  Called without them it behaves as the web.

### 2.30 Several accounts on one device (P9.1, D-29)

The web signs in to several accounts per browser (03 §2.2a: a token per
DID, one active pointer, the list of accounts). The store's part is that
everything it keeps is keyed by DID, plus three helpers for the account
you are NOT in. Per DID: the snapshot `tracker-cache-v2-<did>`, the outbox
ops (`did::…` keys), `tracker-checkin-device-<did>`,
`tracker-checkin-later-<did>`, `tracker-home-letgo-<did>`,
`tracker-spaces-<did>`, `tracker-spaces-support-<did>`, `tracker-groups-<did>`,
`tracker-bsky-graph-<did>`, `tracker-share-<did>` and
`tracker-notif-seen-<did>`. Device-wide: `tracker-keyboard-shortcuts`,
`tracker-pending-ref`.

What `useAuth` (03 §2.2a) does with the store, in order:

- **`changesLeft()`** → `{ pending, unkept }`: `from = client.userDid`; none,
  or one being deleted → both 0. `await
  Promise.race([flush().catch(() => {}), wait(4000)])` (`SWITCH_FLUSH_MS`:
  the race does not stop the flush), then the outbox is given another try at
  storing what it holds, then `pending = countOps(from)` (a failed count
  → 0) and `unkept = countUnstored(from)`: how many of those the device's
  storage wouldn't take, so only memory has them. **`unkeptChanges()`** is
  that `unkept`, 0 at once while everything is stored.
- **`switchAccount(did, { leavePending, to })`**: empty or the active DID
  → `{ ok: true, same: true }`. Unless `leavePending`, `changesLeft()`;
  `pending` more than 0 → `{ ok: false, reason: 'pending',
  pending, unkept }` and nothing moves (the sheet asks, then calls again with
  `leavePending`). Then `client.switchTo(did)` (the pointer only); not ok
  → its answer; else a reload to `to` when it matches `/^\/(?!\/)/`, else
  `/`. No reset first: the account left keeps its snapshot, outbox and
  device keys, and the reload paints the next from its own snapshot.
- **Sign-out of the account you're in** (`signOutEverywhere`, §3.9 for the
  clock): after it, `unkeptChanges()` more than the `unkept` the call accepts
  (none by default) → `{ ok: false, reason: 'unkept', unkept }`, nothing
  touched (13 §12.10 asks). Then `carryOn = !!client.nextAccount()` read
  first; `{ next } =
  await client.signOut()` (the pointer moves to `next`);
  `resetTrackers({ forgetSnapshot: true, keepDeviceSubscription: carryOn
  })`; `resetSpaces({ forgetCache: true })`; `resetGroups({ forgetCache: true
  })`; `resetLibraries()` (P10,
  §1.17); `settleDeviceSignOut()`; a reload to `/`, which is the next
  account's Home when `next` is set; → `{ ok: true, next }`.
- **`signOutAccount(did, { discardClock })`** (another account): empty or
  the active DID → `{ ok: false }`. `!discardClock && deviceClockOf(did)`
  → `{ ok: false, reason: 'clock' }`, nothing sent (the Accounts sheet
  says `{@handle} has a clock running only on this device. Sign out again
  to discard it.`, and a second press within 60 s passes
  `discardClock`; 11 §11.3). Else `await client.signOutAccount(did)`,
  `forgetAccountOnDevice(did, { keepDeviceSubscription: true })`,
  `forgetSpacesCacheOf(did)` → `{ ok: true }`.
- **`forgetAccount(did)`** (a signed-out row): `client.forgetAccount(did)`
  false (a token still held, or the active one) → false; else the same two
  forgets → true.

So forgetting another account removes its snapshot, its three check-in
device keys and its spaces cache, and keeps its outbox ops, its share
ledger and its notifications' last-seen (quirk 37); `forgetPushAccount`
runs for it (its `tracker-push-sent-<did>`) and the browser's
subscription stays. `keepDeviceSubscription`
exists because a browser has ONE push subscription, owned on the backend
by one account: when another account is still signed in here it may be
the one being reminded, so it stays (the backend's logout deleted the
signed-out account's own rows). `deviceClockOf` (§1.3, quirk 38) is the
one question asked before a sign-out of another account: its snapshot
holds a clock on a space tracker, which lives only in that snapshot
(§2.8), so forgetting the snapshot loses it.

**Swift.** The behaviour above, with three differences.

1. **The switch is in process** (C-127, §3.10): no reload, so
   `StoreSignOut.switchStores(to:)` rebinds the same stores to the next
   DID, after `reset()` writes the snapshot of the account left
   (`persistNow()`, §3.6), and the shell starts over (11 §2.1). A sign-out
   that carries on does `resetAfterSignOut(carryOn: true)`, then the same
   `switchStores(to: next)`.
2. **No push subscription.** Reminders are local notifications planned
   only for the active account (03 §2.9, 11 C-197), so
   `reset(forgetSnapshot:)` and `forgetAccountOnDevice` take no
   `keepDeviceSubscription`: signing out of the account you're in removes
   every `checkin.*` request (`settleSignOut`) and the account change plans
   the next account's; forgetting another account removes only its keys.
3. **A write or a read goes out as its own account** (C-128, §3.3): the 4 s
   race leaves the drain running across the swap, which the web's reload
   never does.

What the storage wouldn't take is in the app's memory, which a switch or a
sign-out leaves alone where the web's reload empties it, but iOS ending the app
does too, and nobody is told when: so the same is asked, in the same words.
Nothing else ends the app: an update waits for the system, and the web's hold
on its own has no counterpart.

`changesLeft(limit: .seconds(4))` on `TrackerStore`: no bound DID →
`ChangesLeft()`; the DID is captured first; a task group races `await flush()` against
`Task.sleep(for: limit)`, the first to end wins and `cancelAll()` stops
only the waiting (the drain is its own `Task`, §3.7, and is never
cancelled); then `outbox.store()`, and `outbox.pending(for:)` and
`outbox.unstored(for:)` of the captured DID, neither with a past copy of Apple
Health's (§2.4). `unstored(for:)` counts the live
ops of that DID among the lines the log hasn't taken (`OutboxLog.unwritten`); a
removal it hasn't taken counts as nothing, since nothing would be lost.
`deviceClock(of:)`: empty → false; the bound DID →
`isLocalClock(runningTimer)`; another → `snapshots.json(did:)`'s
`runningTimer.trackerUri` (a string) through `SpaceURI.isSpace(_:)` (01), nil anywhere
→ false. It reads that one field of the JSON, not a decoded
`StoreSnapshot`, because the web's does: a clock with only `trackerUri`,
or a file whose other fields a typed decode would refuse, still answers
true (§5.37). `forgetAccountOnDevice(_:)`: empty or the bound DID →
nothing; else `snapshots.remove(did:)` and `device.forgetAccount(did)`
(keys only). The spaces cache is `StoreSignOut`'s
(`spaces.forgetCache(of:)`), a separate call as on the web.

---

## 3. Swift mapping

**As built (2026-12-25).** The code blocks below were written before the
files. Where a name, a type or a parameter differs from the Swift file, the
file is right; the differences the build noted are in this spec's log
("As built", at the end). The behaviour in §1 and §2, as corrected there, is
binding on both.

### 3.1 File layout

TrackerKit (Linux-compilable: Foundation, FoundationNetworking, Observation;
no SwiftUI/UIKit/HealthKit/CryptoKit/Network):

```
ios/Packages/TrackerKit/Sources/TrackerKit/Store/
  Core/
    StoreTypes.swift              LoadStatus, SingletonSlice, ListSlice, RunningClock, PendingReferrer,
                                  result structs, the import's types
                                  (ImportWorkout, ImportResult, ImportSkip, ImportRoutes, RouteWriteState);
                                  RecordPatch/PatchValue are 01's (Model/Lens/RecordPatch.swift);
                                  SessionConflict (+ Stop) is 04's (Util/Analytics/Analytics.swift, C-20);
                                  ToastKind is ToastCenter.swift's (00 §3.12); HapticKind is 05's
                                  HapticIntent (Util/Platform/HapticIntent.swift, 00 §3.13, §5)
    StoreEnvironment.swift        StoreClock, IDSource, ConnectivityProvider, StoreServices (protocols), StoreFiles
    StoreCollections.swift        LIST_SLICE / SINGLETON_SLICE / SUBSTRATE_OF maps, constants (§1.1)
  Outbox/
    OutboxOp.swift                OutboxOp (+ key(did:collection:rkey:space:))
    Outbox.swift                  @MainActor in-memory queue over OutboxLog
    OutboxLog.swift               append-only JSONL file + replay + compaction
    WriteLedger.swift             P8.3: the session's write bookkeeping (§2.26): sent, tried, queuedHere, ambiguous,
                                  landed, refusedSince, lastSince; tagStatus, mayHaveLanded, sinceFor, stamp,
                                  refusedPartOp (a value type; tested without a store)
  Persistence/
    StoreSnapshot.swift           Codable mirror of persist()'s JSON
    SnapshotCache.swift           per-DID snapshot file, debounced writes, flushNow(); json(did:) and
                                  remove(did:) for another account's file (P9.1)
    KeyValueStore.swift           protocol + UserDefaultsKeyValueStore + MemoryKeyValueStore
  Pure/                           (no store state; unit-test these first)
    LeakRule.swift                namesSpace, canReference, spaceOf, inferSpace, LeakRefused strings
                                  (the leak-rule helpers, C-28; K3.3, not K1.3's SpaceURI)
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
    DrainOrder.swift              P8.3: partFollows, drainOrder (a pure reorder of a pass's snapshot)
    PartVersions.swift            P8.3: PartVersion, TagStatus, versionsOf, hostVersion, versionOf, pruneVersions,
                                  mergePart, partDecision, sameRecord
    PartBackstop.swift            P8.3: isFolderPartRecordFor, carriesPrivateValue (over the tracker passed in),
                                  unsavedPrivateWords, unsavedPrivateKeys, joinNames
  TrackerStore.swift              the @Observable class: state, init, reset, set/persist helpers
  TrackerStore+Lifecycle.swift    initialize(...), reset(...), resync, refresh, foregroundResync, connectivityChanged
  TrackerStore+Load.swift         load(), settleClock, commitClock, spaces observer
  TrackerStore+Drain.swift        flush(), scheduleFlush, drain, enqueue*, enqueueBatch, addStamped, decideRefused,
                                  bumpPending, sayDropped, the refused bookkeeping + wasRefused/claimRefused (§1.18)
  TrackerStore+Parts.swift        P8.3: privatePartSpace, partsUnreachable, partsState, goalHeld, the part rows
                                  (withPartRow, withoutPartRow, partRowFor, knownPart, storedPublicFields,
                                  storedPublicRoute, splitBaseRow, rememberDeletedRow), holdSentPart,
                                  unholdDroppedPart, refusePrivateLeak, refusesPublicRow, sayUnsavedPrivate,
                                  partsOfGoneTrackers, deleteParts, deleteFolderParts, editSplitRow, restoreSplitRow
                                  (§1.20, §2.26)
  TrackerStore+Connections.swift  syncConnectedTracker (with given records, P10), syncLibraryCount, backfill*,
                                  preview/fetch passthroughs, connect/disconnect (no networkAccount: `did`, §3.4)
  TrackerStore+AutoShare.swift    logShareContent, autoShare decision + post, milestone share, share settings
  TrackerStore+Number.swift       logNumber, applyPreset, clearDay, editDay, tapToggle, untapToggle, stepCounter
  TrackerStore+Time.swift         add/edit/deleteTimeEntry, clock actions, resolveTimerConflict
  TrackerStore+List.swift         list entries
  TrackerStore+Dataset.swift      rows
  TrackerStore+Game.swift         game sessions
  TrackerStore+Entries.swift      restoreEntry, setEntryVisibility
  TrackerStore+Projects.swift     milestone actions, projectMilestoneStatus, projectPercent
  TrackerStore+Trackers.swift     create/copy/update/delete, goal, archive, visibility, prompt, engagement
  TrackerStore+Folders.swift      reachableMembers, writeFolderRaw, the raw path of updateFolder/deleteFolder for a folder
                                  that is not an area (a group's descriptor)
  TrackerStore+Areas.swift        P8.4: areaPartsState, folderPart(of:), areaGate(for:), areaMembers(of:), areas(containing:),
                                  createFolder, createArea, seedArea, setAreaMembers, writeArea, updateFolder,
                                  toggleFolderMember, deleteFolder (an area), restoreArea, dropFromAreas, sayAreaLeftOut,
                                  refusesPublicFolder and the helpers of §1.21 (§2.28)
  TrackerStore+Import.swift       P8.6: routeWriteState, heldEntryRkeys (cached), importCell, importWorkouts (§1.22, §2.29)
  TrackerStore+Challenges.swift
  TrackerStore+Social.swift       comments, follows, likes, blocks, default engagement/visibility/streak
  TrackerStore+Dashboards.swift
  TrackerStore+Singletons.swift   confirmSingleton, singletonReady, savePreferences, setUnits, unitsViewer,
                                  localeChanged (§2.27), quick log
  TrackerStore+Checkins.swift     setup actions
  TrackerStore+Occurrences.swift  occurrence actions + drain merge hooks
  TrackerStore+Identity.swift     profile, progress, referral, onboarding (complete + seed)
  TrackerStore+Selectors.swift    every selector in §1.16
  SyncStatus.swift                syncStore
  SpaceStore.swift                spaceStore
  AtGroupStore.swift              groupStore (D-34; §2.23a): the account, the start, refresh, the cache
  AtGroupStore+Reads.swift        one group's reads, the host, Find a group
  AtGroupStore+Joining.swift      what a person does: join, confirm, leave, decline, start, delete
  AtGroupStore+Running.swift      what they do as the group
  AtGroupEntry.swift              AtGroupEntry, and what of it is kept (AtGroupStore.Kept)
  CheckinDeviceStore.swift        checkinDevice
  ShareLedger.swift               shareStore
  ToastCenter.swift               toastStore (+ ToastKind, ToastAction, 00 §3.12)
  CelebrationCenter.swift         celebrationStore
  NotificationStore.swift         notificationStore
  OnboardingState.swift           onboardingStore
  ComposeRequests.swift           uiStore
  LibraryStore.swift              libraryStore (P10; 14 owns it: 14 §2.10, §3.9; its reset is §3.10's)
  StoreSignOut.swift              03's SignOutCoordinator: sign-out, the account switch and forgetting another
                                  account on the device (00 C-47, C-103; P9.1; §3.10)
```

App target (Apple-only):

```
ios/Tracker/App/AppContainer.swift        builds the stores, wires connectivity, scenePhase, compose handler, haptics
ios/Tracker/App/AppRouter.swift           router.js replacement (13's AppRouter, 00 §3.14; 00 §5's rename)
ios/Tracker/Platform/NetworkMonitor.swift NWPathMonitor → store.connectivityChanged(online:)
ios/Tracker/Platform/Haptics.swift        UIImpactFeedbackGenerator; gated on preferences.haptics and Reduce Motion
ios/Tracker/Platform/Notifications/ReminderCenter.swift  03's UNUserNotificationCenter scheduler (00 §5); a row of the account-change hub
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
// SessionConflict { trackerUri, startedAt, sessions: [Stop] }, Stop { rkey, endedAt, seconds }, is 04's
// (Util/Analytics/Analytics.swift, 00 §3.16, C-20): not declared here; timerConflicts (§3.4) holds it.
public struct PendingReferrer: Codable, Sendable, Hashable { public var did: String; public var ref: String }
// RecordPatch and PatchValue are 01's (Model/Lens/RecordPatch.swift, 00 §3.4): no typealias here.
// ToastKind { info, success, error } is Store/ToastCenter.swift's (00 §3.12). HapticKind is 05's HapticIntent
// (Util/Platform/HapticIntent.swift, 00 §3.13, §5), whose .light and .medium the haptic closure (§3.4) fires.
// Neither is declared here.
public struct OkResult: Sendable, Equatable { public var ok: Bool; public var rkey: String? = nil; public var refusal: StoreRefusal? = nil }  // 00 §3.16, C-74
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

Patches from the UI: every JS `fields` object becomes 01's `RecordPatch`
(a struct over `changes: [String: PatchValue]`, `PatchValue` `.set(JSONValue)`
or `.remove`, the JS `undefined`): `["goal": .remove]` and
`["name": .set(.string("Run"))]` as dictionary literals, or
`RecordPatch(["name": .string("Run")], removing: ["goal"])` (its `init(_
values: JSONObject = [:], removing: Set<String> = [])`, a key in both
removed). Typed convenience
overloads (`updateTracker(_:mutate:)` taking `(inout TrackerDraft) -> Void`) are
fine as long as they reduce to the same patch, and the `'prompt' in fields` /
`'milestones' in fields` / `'members' in fields` checks look at the patch keys
(`patch["prompt"] != nil`).

**Private parts (P8.3, P8.4).** The records are 00 §3.3's `RepoRecord`
with 01's additions: a joined row (§1.2) carries `part: JoinedPart?` (01's,
in `Model/RepoRecord.swift`; JSON
key `part`, omitted when nil; `entryFields` written as `null` when the
entry had no `fields` key), and the `entryParts` and `folderParts` slices
hold plain `RepoRecord`s whose `collection` is the part's NSID and whose
`space` is the personal space URI. The store adds these value types:

```swift
// Store/Pure/PartVersions.swift
public enum TagStatus: String, Sendable { case known, unsure, refused }
public struct PartVersion: Codable, Sendable, Hashable {     // one element of an outbox op's `versions`
  public var tag: Int64           // 0 = the host's part, or a part op that rode alone; else the `since` of the
                                  // public entry or folder op it was queued with. Decode: missing → 0 (JS `v.tag || 0`)
  public var type: OutboxOp.Kind
  public var record: JSONObject?  // put only; omitted for a delete
  public var host: Bool?          // true only on the version built from the writer's start (hostVersion); omitted otherwise
}
public enum PartTarget: Sendable, Hashable { case put(JSONObject), delete }   // partDecision's non-null answer
public enum RefusedPartOutcome: Sendable, Hashable {                         // refusedPartOp's three answers
  case dropLive            // JS null: nothing to send; delete the live part op (deleteIf by id)
  case leave               // JS undefined: leave the live part op as it is
  case replace(OutboxOp)   // a NEW op (new id) with one version tagged 0
}
/// The writer's `base` on a part item (§2.3): what the host's part is when this write is queued.
/// Absent (`nil` where it is an Optional) = the writer gave none; the JS tells `undefined` from `null` here.
public enum PartStart: Sendable, Hashable { case hostHas(JSONObject), hostHasNone }

```

`PartsState` (`getPartsState()`'s `{ read, reachable }`) and `PartsHold`
(`goalHeld`'s non-null answer, `.loading` / `.unavailable`) are 08's, in
`Util/Privacy/PrivateInputs.swift` (08's C-169), not StoreTypes: the
store, 04's and 05's goal readers and 08's selectors all take the one
declaration.

**Areas, imports and units (P8.1, P8.4, P8.6).** 08's `Areas` types
(`AreaMembers`, `MembersSplit`, `AreaPartGate`, `TemplateSeedItem`,
`AreaTemplateRow`) and 07's `UnitSystem`/`UnitsViewer` are used as they
are; the store adds:

```swift
// Store/Core/StoreTypes.swift
public struct AreaPartsState: Sendable, Hashable {            // getAreaPartsState(); 08 fills AreaPartGate from it
  public var partSpace: String?   // privatePartSpace: where a part goes (nil where it can't)
  public var read: Bool           // folderPartsAt != nil: the parts were read whole this session
  public var reachable: Bool      // partSpace != nil || !partsUnreachable(spaces)
  public var privateRead: Bool    // the personal space's trackers were read whole (areaMembers' privateRead)
}
public struct AreaWriteResult: Sendable, Equatable {          // setAreaMembers / writeArea: { ok, refused }
  public var ok: Bool
  public var refused: [String]    // the personal-space trackers it couldn't save, already said
}
public struct AreaDeletion: Sendable, Hashable {              // deleteFolder's answer for an area; restoreArea's input
  public var folder: RepoRecord
  public var part: RepoRecord?    // the part held when it was deleted
}
public struct AreaSeedResult: Sendable, Equatable {           // seedArea: { folder, created }
  public var folder: RepoRecord?
  public var created: [RepoRecord]
}
public enum RouteWriteState: String, Sendable, Hashable, CaseIterable { case `public`, `private`, unavailable, loading }
public struct ImportWorkout: Sendable, Hashable {             // one workout the import sheet hands in (09)
  public var rkey: String?        // 09 route.importRkey; a non-TID or nil is skipped as .invalid
  public var startedAt: String?
  public var endedAt: String?
  public var fields: [JSONValue]  // 09 Workout.importFields (C-184), read raw as `{ key, value }` items
  public var route: JSONObject?   // 09 route.storedRoute: { polyline, trimmed? }; never points
  public var backfill: Bool? = nil // C-211 (Health): true forces `backfill`; nil keeps the 48 h rule; a held row keeps its own
}                                 // 09's WorkoutImport.importRows returns these (I-58, settled at (a))
public enum ImportSkipReason: String, Sendable, Hashable { case elsewhere, invalid }
public struct ImportSkip: Sendable, Hashable { public var rkey: String?; public var reason: ImportSkipReason; public var trackerUri: String? }
// `none` is NOT a case name (as ReferralReason): inside `ImportRoutes?` `.none` means nil.
public enum ImportRoutes: String, Sendable, Hashable { case kept, notKept = "none", unavailable, loading }
public struct ImportResult: Sendable, Equatable {
  public var ok: Bool
  public var written: [String]    // rkeys, in batch order
  public var skipped: [ImportSkip]
  public var routes: ImportRoutes
}
```

`AreaPartsState` is a value: `areaPartsState` (§3.4) is computed from
observed state, so the JS's "the same frozen object until a field changes"
becomes `==` (08's C-171). `RouteWriteState`'s `public` and `private`
are back-quoted keywords; a caller compares `.public`. `seedOnboarding`'s
`SeedItem` stays 02's (its `id` is optional and never de-duplicated when
absent); `seedArea` reads 08's `TemplateSeedItem` directly.

`sameRecord` is value equality of `JSONValue` (`==`). The JS compares
`JSON.stringify` texts, so two records with the same keys and values in a
different key order are "different" in JS and "the same" in Swift; a
`JSONObject` has no key order (01). Where they differ, the JS re-sends a
record the host already has, or replaces a live op with an equal one;
Swift sends nothing more and leaves the op. What the host ends with is the
same (ruling C-120 in the 2026-12-16 update log).

### 3.3 Dependencies the store needs (protocols)

```swift
public protocol StoreClock: Sendable {     // as 00 §3.8 declares it
  func now() -> Date
  var cal: JSCalendar { get }               // the device zone at the time of the call: local days, dateDaysAgo
  var locale: Locale { get }                // the device locale: the units viewer's region (§2.27), formatting
}
// SystemStoreClock (Date(), TimeZone.current, Locale.current) and FixedStoreClock(now:timeZone:locale:) (00 §3.8)
public protocol IDSource: Sendable {
  func tid() -> String                      // utils/tid.js#generateTid (monotonic)
  func opId() -> String                     // newOpId shape (§1.3); only uniqueness matters
}
@MainActor public protocol ConnectivityProvider: AnyObject { var isOnline: Bool { get } }   // true until known otherwise

/// Everything the store calls on the network. Implemented in Services/ over Net/ (BFF XRPC).
/// Errors: XRPCError { status: Int?, code: String?, message: String } — status nil for transport failures.
/// 00 §3.7's reconciled shape (C-6), copied here; 00 wins where they ever differ.
public protocol StoreServices: Sendable {
  // services/trackerService.js
  func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord]            // paged; byNewest
  func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]]               // byEntryTime per tracker
  func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord]
      // sorted exactly as the JS loader of THAT collection sorts (byNewest; `checkin` byOccurrence)
  func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord?   // nil = absent (isRecordMissing, C-263)
  func loadBskyProfileRecord(did: String) async throws -> JSONObject?   // nil = there is none; a failed read throws
  // raw repo I/O for the drain and confirmSingleton (oauth-client-backend.js → /oauth/proxy)
  func getRecord(did: String, collection: String, rkey: String) async throws -> RepoRecord?    // nil = not found; its cid is the version a put names
  // both puts give back where the account's limit at its host stands after them, nil when nobody says
  // (docs/design/account-deletion.md §9.2; §2.4's pause)
  @discardableResult func putRecord(did: String, collection: String, rkey: String, record: JSONObject, swap: SwapRecord?) async throws -> RateLimit?   // swap: §2.19's occurrence put, a running clock's (C-260) and a new Health copy's (§2.4); a default without it for the rest
  func deleteRecord(did: String, collection: String, rkey: String) async throws
  func spaceGetRecord(space: String, did: String, collection: String, rkey: String) async throws -> RepoRecord?   // as getRecord, of the account's own record in a space (§2.4)
  @discardableResult func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> RateLimit?
  func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws
  // services/connectionService.js
  func listForeignRecords(did: String, collection: String, maxPages: Int) async throws -> (records: [JSONValue], capped: Bool)
  func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview
  func listRepoCollections(did: String) async -> [String]?
  func fetchSampleFields(did: String, collection: String) async -> SampleFields
  // services/spaceService.js (never throws; failed = ordered, de-duplicated collections)
  func loadSpaceBundle(did: String, space: String) async -> SpaceBundle
  // services/postService.js
  func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult
  // utils/didResolver.js
  func resolveHandleToDid(_ handle: String) async throws -> String?
}
// Store/Core/StoreTypes.swift: 00 §3.7's SpaceBundle plus P8.3/P8.4's parts (03 C-131; 00 §3.7 to take them)
public struct SpaceBundle: Sendable, Hashable { public var space: String; public var trackers: [RepoRecord]
  public var entriesByTracker: [String: [RepoRecord]]; public var folders: [RepoRecord]; public var challenges: [RepoRecord]
  public var participations: [RepoRecord]; public var parts: [RepoRecord]; public var folderParts: [RepoRecord]
  public var failed: [String] }
```

This block was 02's first draft, with `collection: String`, no
`maxPages`, `JSONObject` connection and sample types, a throwing
`loadSpaceBundle` with `failed: Set<String>` and a `sendComposedPost` with
no result; it now follows 00 §3.7 (C-6), as the fold ruled. The one
addition is `SpaceBundle`'s `parts` and `folderParts`, which 00 §3.7 lacks.

**A write or a read goes out as its own account** (P9.1, C-128; reads since
26 December 2026: at a switch the client points at the next account before
the store lets go of the last one, whose load may still be going). Every read,
and every write the store hands the services (`putRecord`, `deleteRecord`,
`spacePutRecord`, `spaceDeleteRecord`, `sendComposedPost`) is sent as the
`did` it names, with that account's own token (03's `SessionTokenStore`,
one per DID), never whichever account is active by then. With no token
held for `did` (signed out since), it throws `XRPCError(status: nil,
code: "ACCOUNT_CHANGED", message: "Signed out of that account.")` without
a request, which `retryable` keeps queued (§5.2: status nil). Why: the
switch waits at most 4 s for the drain (§2.30) and the app re-points its
client in process, so a pass of the account left can still be sending;
the web's reload aborts that page's requests, and the next page drains
only its own DID. A write sent under the next account's token would land
in the wrong repo or come back 4xx, which drops the op for good.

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
`byEntryTime`, `byOccurrence`, `byNewest`; since P8.1 to P8.6, 07
`Units.systemFromPreference(_:locale:)`, `Units.systems`,
`MeasureDimension` (`isDimension`, `DIMENSIONS[d].base`/`.scale`),
`MeasureRecord.cleanMeasure` and `TrackerMetrics.isBrokenMetric` (07's
metrics half, the name 07 declares); 08 `FieldPrivacy.*` (§1.20) and every
`Areas.*` function the store imports (`areaMembers`, `areaPartGate`,
`areasWith`, `canJoinArea`, `folderPartFor`, `folderPartOf`,
`folderPartURI`, `isAreaFolder`, `joinedOrder`, `partsOfGoneFolders`,
`privateUnsavedWords`, `splitMembers`, `templateFolderMembers`,
`templateSeedItems`: 08's `Areas` Swift names); 09's `Workout.sportIds`,
`Workout.cleanRoutes(substrate:_:inSpace:)`, `Workout.isWorkout`,
`Workout.orderedColumns` (each over 09's `WorkoutSubject`, with a
`TrackerRef?` overload, C-183), `Workout.defaultMetrics(_:)` (a
resolved `Workout.Sport`: the JS `defaultMetrics(record.sport ?? null)` is
`Workout.defaultMetrics(Workout.sportEntry(record.sport))`),
`WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)` (epoch
milliseconds, C-181; §2.29) and `WorkoutRoute.isRouteShape`, as 09
declares them; 05 `Drafts.clampText` (`clampToLexicon`); since P9.2
and P9.3, 04's `GoalPace.hasPlan(_:_:cal:)`,
`GoalPace.restartedGoal(_:now:countFrom:cal:)` (nil where the JS returns
the goal itself, so the copy reads `?? goal`), `Dates.dayStamp(_:)` and
`Dates.stampDay(_:)` (§2.12, §2.15). 08's `Areas.folderPartFor`
takes `now` with no default, so the store passes `clock.now()` where the JS
let it default. Since `deterministicEntryRkey` is
synchronous in Swift, the JS `await` before many optimistic `set()` calls
disappears; that only removes interleaving points.

### 3.4 `TrackerStore` API

```swift
@MainActor @Observable
public final class TrackerStore {
  // ---- observed state (§1.2) ----
  public private(set) var status: LoadStatus = .idle
  public private(set) var trackers: [RepoRecord] = []
  public private(set) var entriesByTracker: [String: [RepoRecord]] = [:]   // a form's rows joined with their parts (§1.2)
  public private(set) var entryParts: [RepoRecord] = []         // P8.3; in the snapshot
  public private(set) var partsAt: Date?                        // P8.3; never stored: this session read the parts whole
  public private(set) var folderParts: [RepoRecord] = []        // P8.4; in the snapshot
  public private(set) var folderPartsAt: Date?                  // P8.4; never stored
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
              connectivity: any ConnectivityProvider, haptic: @escaping @MainActor (HapticKind) -> Void)

  // ---- lifecycle ----
  public func initialize(did: String, handle: String?, reading: Bool = true)   // initTrackers (the agent lives in `services`);
                                                                    // reading: false paints and doesn't resync (§3.9, C-333)
  public func readIfUnread()                                       // the resync `reading: false` left out, once
  public func reset(forgetSnapshot: Bool = false)                  // resetTrackers; without forgetSnapshot it first writes
                                                                    // the DID's snapshot now (persistNow, §3.6); keepDeviceSubscription not ported (§2.30)
  public private(set) var did: String?                             // the bound DID (the JS module `did`); observed, since
                                                                    // `unitsViewer` reads it (07 2.1.4); StoreSignOut reads it
  // ---- several accounts (P9.1, §2.30) ----
  public func changesLeft(limit: Duration = .seconds(4)) async -> ChangesLeft   // useAuth.changesLeft's store half
  public func unkeptChanges() async -> Int                         // its `unkept`; 0 at once while the outbox is stored
  public func deviceClock(of did: String) -> Bool                  // deviceClockOf
  public func forgetAccountOnDevice(_ did: String)                 // forgetAccountOnDevice (keys only for device settings)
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
  @discardableResult public func syncConnectedTracker(_ t: RepoRecord, history: Bool = false,
                                                      records: [JSONValue]? = nil, capped: Bool = false,
                                                      before: [JSONValue]? = nil, began: Date? = nil) async -> ConnectionSyncResult
      // P10: `records`, the source's values already read, in place of listForeignRecords, `capped` its cap;
      // nil reads the collection as before (§2.11). `before`: as a save here found them; `began`: when their read did
  @discardableResult public func syncLibraryCount(_ t: RepoRecord, records: [JSONValue]?, capped: Bool = false,
                                                  before: [JSONValue]? = nil, began: Date? = nil) async -> ConnectionSyncResult
      // P10, D-31 (§2.11; 14 §2.10 calls it): current tracker or `t`; archived or records nil → ok: false, nothing read;
      // an item whose `value` and `uri` are both JS-truthy reads as its value, anything else as itself; then the
      // falsy ones (null, false, 0, "") are dropped (the JS map, then filter(Boolean));
      // then syncConnectedTracker(cur, history: cur's connection has backfilledAt, records: values, capped: capped)
  // networkAccount(): no function of its own in Swift. `did` (above) is it: nil signed out, and a network-only
  // write goes as `client.agent(as: did)` (03 §3.4, C-128), as LiveStoreServices' do (14 §3.8, §3.9).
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
  @discardableResult public func logNumber(_ t: RepoRecord, value: Int64, op: CounterOp = .set, date: String? = nil, note: String? = nil, presetNote: String? = nil, at: Date? = nil) -> OkResult
  @discardableResult public func applyPreset(_ t: RepoRecord, preset: JSONObject?, note: String? = nil) -> OkResult?
  @discardableResult public func clearDay(_ t: RepoRecord, date: String? = nil, own: Bool = false) -> [RepoRecord]   // what it deleted (web D-59)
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

  // ---- folders and areas (P8.4; §1.21, §2.28) ----
  @discardableResult public func createFolder(_ fields: JSONObject = [:]) -> RepoRecord?          // nil: no account
  @discardableResult public func createArea(name: String?, description: String? = nil, members: [String] = [],
                                            quiet: Bool = false) -> RepoRecord?                    // nil: no account
  @discardableResult public func seedArea(name: String?, description: String? = nil, draft: [AreaTemplateRow],
                                          system: UnitSystem? = nil) -> AreaSeedResult           // system nil: unitsViewer.system
  @discardableResult public func setAreaMembers(_ f: RepoRecord, _ order: [String]) -> AreaWriteResult
  @discardableResult public func updateFolder(_ f: RepoRecord, _ patch: RecordPatch) -> AreaWriteResult?   // nil: the raw path (JS undefined)
  @discardableResult public func toggleFolderMember(_ f: RepoRecord, memberUri: String) -> AreaWriteResult?
  @discardableResult public func deleteFolder(_ f: RepoRecord) -> AreaDeletion?                   // nil: not an area, or no account
  @discardableResult public func restoreArea(_ deletion: AreaDeletion) -> RepoRecord?             // Undo; nil: refused
  public var areaPartsState: AreaPartsState { get }                // getAreaPartsState / useAreaPartsState (observed)
  public func folderPart(of f: RepoRecord?) -> RepoRecord?         // folderPartOf
  public func areaGate(for f: RepoRecord?) -> AreaPartGate         // areaGateFor (08's enum)
  public func areaMembers(of f: RepoRecord?, challenges: [RepoRecord]? = nil) -> AreaMembers   // areaMembersOf (08's struct)
  public func areas(containing uri: String) -> [RepoRecord]        // areasContaining

  // ---- imported workouts (P8.6; §1.22, §2.29) ----
  public func routeWriteState(_ t: RepoRecord?) -> RouteWriteState?   // nil: not a workout, routes off, or in a space
  public func routeWriteState(uri: String) -> RouteWriteState?        // JS routeWriteState({ uri }): the store's copy
  public var heldEntryRkeys: [String: String] { get }                // rkey → tracker uri; first holder in `trackers` order
  @discardableResult public func importWorkouts(_ t: RepoRecord, _ workouts: [ImportWorkout], now: Date? = nil,
                                                visibility: String? = nil, origin: String? = nil) -> ImportResult
      // visibility, origin and ImportWorkout.backfill are 20's HealthKit import (C-211); nil: the web's behaviour

  // ---- units (P8.1; §2.27) ----
  public var unitsViewer: UnitsViewer { get }                        // observed: preferences.units, did, the locale counter
  public func setUnits(_ system: UnitSystem) async                   // savePreferences(["units": .set(.string(system.rawValue))])
  public func localeChanged()                                         // the phone's locale or time zone changed (§3.9)
  public var viewsClock: any StoreClock { get }                       // observed: `clock`, given again after localeChanged(); what the views read
  public var locale: Locale { get }                                   // viewsClock's
  public var timeZone: TimeZone { get }                               // viewsClock's

  // ---- challenges / social / dashboards ----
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
  public func getBskyProfileRecord() async throws -> JSONObject?                          // nil = there is none
  @discardableResult public func importBskyProfile() async throws -> ProfileImportResult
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

  // ---- private parts (P8.3; §1.20, §2.26) ----
  public var privatePartSpace: String? { get }                     // privatePartSpace(); observes SpaceStore too
  public var partsState: PartsState { get }                        // getPartsState() / usePartsState(): read through
                                                                   //   partsAt and SpaceStore, so a view re-renders on either
  public func goalHeld(_ tracker: RepoRecord, entries: [RepoRecord]? = nil) -> PartsHold?   // nil = not held
  // 08's three selectors (C-170), in TrackerStore+Selectors; PartsState, PartsHold and InputLocks are 08's:
  public func privateInputLocks(for tracker: RepoRecord?, row: RepoRecord? = nil) -> InputLocks
      // PrivateInputs.locks(tracker, row: row, partSpace: privatePartSpace, partsRead: partsAt != nil)
  public func privatePartsHold(for tracker: RepoRecord?, entries: [RepoRecord]?) -> PartsHold?
      // PrivateInputs.partsHold(tracker, entries: entries, state: partsState)
  public func routeHold(for tracker: RepoRecord?, entries: [RepoRecord]?) -> PartsHold?
      // PrivateInputs.routeHold(tracker, entries: entries, state: partsState)
  // internal (TrackerStore+Drain / +Parts):
  //   func enqueueBatch(_ items: [BatchItem])                     // one outbox add, stamped; synchronous
  //   func refusesPublicRow(_ record: JSONObject, prior: [JSONValue]?, priorRoute: JSONValue? = nil) -> Bool
  //   func holdSentPart(_ live: OutboxOp, record: JSONObject), func unholdDroppedPart(_ live: OutboxOp)
  // addRow / editRow / deleteRow / restoreEntry / setEntryVisibility keep their signatures above;
  // their part routing is §1.8 and §2.26. A refused write returns OkResult(ok: false, refusal: .privateLeak)
  // or .unsavedPrivate(words) (C-121).

  // ---- selectors ----
  public func isFollowing(_ did: String) -> Bool
  public func isLiked(_ uri: String) -> Bool
  public func isBlocked(_ did: String) -> Bool
  public var blockedDids: [String] { get }
  public var defaultEngagement: String { get }
  public var defaultVisibility: TrackerVisibility { get }          // HealthData.startsAs (D-35)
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
}
```

Sync vs async: everything whose JS awaits only local work (the IndexedDB write)
is synchronous in Swift, because the Swift outbox add is synchronous (§3.5).
That keeps taps instant and makes App Intents simple. Actions that may wait on
the network are `async`: `load`, `flush`, `refresh`, connection sync/backfill,
everything gated by `confirmSingleton`/`singletonReady` (preferences, profile,
progress, referral, check-in setup, `deleteTracker`, `setUnits`), profile
import. The area writers, `seedArea` and `importWorkouts` are synchronous
(P8.4, P8.6). The async ones still do their state + outbox work atomically
after their last suspension point, as the JS does.

`heldEntryRkeys` has no JS key order to follow (`entriesByTracker` is a
`Dictionary`): it walks `trackers` in order, then any other key of
`entriesByTracker` in sorted order, and keeps the first holder of each rkey
(C-123). It is cached on a revision counter that every write of
`entriesByTracker` bumps (the JS caches on the object's identity).

The stop single-flight (`stopping`) becomes unnecessary when `stopClock` is
synchronous; keep a re-entrancy flag anyway because `addTimeEntry` triggers a
fire-and-forget share `Task`.

`stepCounter` in Swift can apply each tap synchronously against current state
(the accumulator exists only because the JS write path awaits); the observable
contract is identical: N rapid taps → value `max(0, base + Σdelta)` clamped per
step, one coalesced op. Keep `clearDay`'s accumulator reset semantics if an
accumulator is kept.

Refusal reasons: many JS refusals only toast. For Siri/App Intents, return the
reason as data too (`OkResult` gains `refusal: StoreRefusal?`, 00 §3.16's enum
whose `message` is the toast text, C-74), so an intent can speak the same words.

The no-account guard: `private var noAccount: Bool { did == nil }`. Each
mutation of §1.19's table opens with it and returns its failure value before
anything else: `OkResult(ok: false)` (refusal `nil`: the JS says nothing),
`nil`, `[]` for `seedOnboarding`, `AreaWriteResult(ok: false, refused: [])`
for `setAreaMembers` and `toggleFolderMember`, `AreaSeedResult(folder: nil,
created: [])` for `seedArea`, `ImportResult(ok: false, written: [],
skipped: [], routes: .notKept)` for `importWorkouts`, or a plain `return`. The async ones return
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

**00 §3.17's halves.** 00 §3.17 gives the store its widget, intent and
Health parts, which this spec does not restate: the `health:` and
`healthDevice:` init parameters, the `effectiveEntriesByTracker`,
`glanceEntriesByTracker` and `readEntries(for:)` views, and
`Store/IntentInbox.swift` and `Store/HealthOverlay.swift` (K3.7). Their
rules are 20's and 25's: in a workout tracker's view a stored row is never
replaced, it gains only the `hr` and `hrMax` cells it lacks, and the
overlay rows that match no stored row are added (C-209), the heart
rate display only (C-231); the Health pass's ops carry `origin`
(C-210, §3.5) and its import its own arguments (C-211, §2.29). How far back
they reach, and the job that reads, copies and sends the past, are 26's
(C-276 to C-279).
P9.1 adds to both 02 files: `HealthOverlay.removeAll(did:)`, matching
each tracker URI's record DID through `SpaceURI`, which Health's handler
on the account-change hub (§3.10, C-129) calls at `leaving` for the
DID left on `.signedOut` and `.forgotten`, never
`removeAll()` (20 C-216); and `InboxRequest.did`, stamped when an
intent queues it, with `IntentInbox.drain()` run at `leaving` (the hub's
row 1; `.switched`, `.signedOut`) into the store still bound, a request drained
later for another DID dropped and logged without its contents (21
C-223, §3.10).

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
  public var base: JSONObject?        // occurrence puts, the clock's, and a Health pass's deletes (25 §9.5 step 4); absent ≠ present (encodeIfPresent)
  public var since: Int64?            // P8.3: public entry and folder ops (§2.3, §2.26); encodeIfPresent
  public var versions: [PartVersion]? // P8.3, P8.4: entryPart and folderPart ops, oldest first; encodeIfPresent
  public var origin: String?          // C-210: "health" on the Health pass's ops only (25's re-check and purge); encodeIfPresent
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
  public func pending(for did: String) -> Int      // count less the past copies of Apple Health's and their parts (§2.4)
}

@MainActor public final class OutboxLog {   // over a small file protocol, OutboxLogFile; nothing is unchecked
  // File: <root>/outbox/outbox.jsonl. One JSON object per line:
  //   {"put": <OutboxOp>}   |   {"puts": [<OutboxOp>, ...]}   |   {"del": "<key>"}
  // `puts` is add(_ ops:): one line, so a batch is replayed whole or (torn) not at all, as
  // IndexedDB's one transaction (P8.3: a row's entry and its part, a folder and its part).
  // Replay in order; an unparsable trailing line (torn write) is ignored. An op for a space in the
  // alpha's form, from an earlier build, is dropped alone, whatever batch it is in (C-290).
  // Compaction: when lineCount > 2 * live + 64, write live ops to outbox.jsonl.tmp and rename over.
}
```

`FileHandle` append works on Linux Foundation. Each `add`/`deleteIf` is one
small append, cheap enough for the main thread; a 2000-entry tracker delete
cascade is one batch append. A test double (`MemoryOutboxLog`) backs unit tests.

**A file that can't be written (C-241, 2026-12-25).** The queue goes on in
memory and sends as before; the log takes the lines it is owed, in order, when
it can. A full volume refuses an append, a new file and even a cut, but takes
bytes written over a file's own, so at the end of a pass the live ops are
written over the lines there (`OutboxLogFile.overwrite(with:)`). A full disk
and then a kill still loses what was never stored. An outbox that can't be
read is set aside as `outbox.unread-<time>.jsonl` and kept; nothing reads it
back, since its ops may be older than what was sent since, but the deletion of
an account, which takes its changes out (`StoreFiles.eraseSetAside`,
account-deletion §8.2; C-280). At a sign-out the
file is rewritten to hold only what was never sent, for its own account.

The drain reads `outbox.ops(for: did)` once (the snapshot), awaits each network
write, then `deleteIf`. A newer op enqueued under the same key during the await
replaced the map entry, so `deleteIf` leaves it (different id): the exact JS
behaviour.

`origin` (C-210) is the one op field the web has no counterpart for.
Only what copies from Apple Health sets it, on any tracker (`"health"`; a
workout's through `importWorkouts`' `origin:`); 25's drain re-check and purge on stop (25 §9.5 steps 4 and 5)
act only on ops that carry it, and dropping or purging such an entry put
also removes the part op queued with it (the same rkey, the personal
space). Every other writer leaves it nil, so their ops encode as the web's.

Several accounts (P9.1): the one log holds every account's ops, each with
its `did`; the drain, `count(for:)` and `pending(for:)` read only the bound DID's, so an
account left (switched away from, signed out, or forgotten here) keeps
its ops until it is bound again, as the web's IndexedDB keeps them. Past copies of
Apple Health's are the exception: a sign-out takes them out (§2.4).

`journal` (§2.6) stores the same `OutboxOp` values; `localWrites(for:queued:)`
uses `op.ts` comparisons exactly as the JS.

**Since P8.3: the batch, the stamps and the lock.** `outbox.js` is
unchanged (it stores whole ops, so `since` and `versions` ride opaquely);
the store's side changes, and the Swift mapping is:

- `Outbox.add(_ ops: [OutboxOp])` is `addOps`: every op replaces its key,
  then ONE log append holds them all, so a crash or a pass sees all of a
  batch or none (a row's entry and its part, a folder and its part). An
  op whose `since` or `versions` is set keeps them through replay and
  compaction (they are ordinary `Codable` fields). An op queued by an
  older build has neither (`sinceOf` falls back to `ts`, `versionsOf` to
  one version tagged `since ?? ts`).
- A part item's start (the JS `base`, §2.3) is a transient argument:
  `BatchItem.start: PartStart?` goes to `WriteLedger.stamp`, which turns it
  into the first version, and is never stored on the op. `OutboxOp.base`
  stays the occurrence's merge base (§2.19); the two never meet (ruling
  C-119).

```swift
// Store/TrackerStore+Drain.swift (internal)
struct BatchItem: Sendable {
  var type: OutboxOp.Kind
  var collection: String
  var rkey: String
  var record: JSONObject? = nil       // put only
  var space: String? = nil            // explicit; a put with nil infers (LeakRule.inferSpace); a part names the personal space
  var prior: [JSONValue]? = nil       // the backstop's `prior` (JS undefined and non-arrays read as [])
  var priorRoute: JSONValue? = nil    // the route backstop's prior (JS undefined = null)
  var after: Bool = false             // ts + 1 ms (the part after its entry)
  var start: PartStart? = nil         // part items only: the JS `base`; nil = not given
}

// Store/Outbox/WriteLedger.swift: the JS module sets of §1.1, as one value the store owns
public struct WriteLedger: Sendable {
  public var sent: [String: String] = [:]      // _sent: op key → id of the op a pass took (entry, folder)
  public var tried: [String: String] = [:]     // _tried: op key → id of the op whose request last left
  public var queuedHere: Set<String> = []      // _queuedHere: ids of PUBLIC entry and folder ops this session queued
  public var ambiguous: Set<String> = []       // _ambiguous: ids whose request left and got no answer
  public var landed: Set<String> = []          // _landed: tagKeys of writes this session saw land
  public var refusedSince: Set<String> = []    // _refusedSince: tagKeys of writes this session saw refused for good
  public private(set) var lastSince: Int64 = 0 // _lastSince: NEVER reset (§2.25 quirk 22)
  public static func tagKey(_ parentKey: String, _ tag: Int64) -> String     // "\(parentKey)#\(tag)"
  public func tagStatus(parentKey: String, tag: Int64) -> TagStatus
  public func mayHaveLanded(_ op: OutboxOp) -> Bool                          // ambiguous ∋ id || queuedHere ∌ id
  public mutating func ownSince(_ op: OutboxOp) -> Int64                     // lastSince = max(ts, lastSince + 1)
  public mutating func sinceFor(_ op: OutboxOp, prev: OutboxOp?) -> Int64
  /// stampOps: stamps `list` in place from `queued` (the ops queued now, by key; copied and updated as
  /// the JS map is) and `starts` (by op id). Returns the rkeys of the entryPart ops it stamped, which the
  /// store removes from `partsDropped` in the same synchronous section.
  public mutating func stamp(_ list: inout [OutboxOp], queued: [String: OutboxOp], starts: [String: PartStart]) -> Set<String>
  public func refusedPartOp(live: OutboxOp, refused op: OutboxOp, newId: String) -> RefusedPartOutcome
  public mutating func resetForSignOut()                                     // clears every set; keeps lastSince
}
```

**The lock.** The JS needs `underOutboxLock` because every outbox call
awaits IndexedDB, so an enqueue's read, stamp and write, a pass's snapshot
and `_sent` marks, and a refusal's decision could interleave. In Swift the
`Outbox` is `@MainActor` and synchronous (above), and the three critical
sections contain no `await`, so each runs whole on the main actor with no
lock object (ruling C-118):

1. `addStamped(_ list:)`: `queued` = `outbox.op(forKey:)` for a single op,
   else `outbox.ops(for: did)` by key; `ledger.stamp(&list, ...)`;
   `try outbox.add(list)`. A list with no stamped op skips the stamp (the
   JS skips the lock).
2. The pass's snapshot: `let ops = DrainOrder.order(outbox.ops(for: did))`,
   then `ledger.sent[op.key] = op.id` for every entry and folder op
   (`SENT_MARKED`), before the first `await`.
3. `decideRefused(_ op:)` is synchronous: it reads the live part op (in
   the personal space of `op.did`) and `op.key`'s op; a newer op there
   (another id) → superseded, nothing decided or deleted; else
   `ledger.refusedPartOp` → `deleteIf` the live op (`.dropLive`), `add`
   the new one (`.replace`) or nothing (`.leave`), then `deleteIf(op.key,
   op)`. No live part op → only that last delete. The drain checks
   `sessionGen` after the write's `await` and before calling it; nothing
   inside can change the account.

Never put an `await` inside one of these three (a `Task.yield()`, a
network call or an async log write would reopen the races check-spaces
names "b3 direct", "v8" and "the snapshot lock"; §5.32). `OutboxLog`'s
append stays synchronous for this reason too.

### 3.6 Persistence

| JS storage | Swift | Key / path |
|---|---|---|
| `localStorage['tracker-cache-v2-<did>']` (whole-state snapshot; since 2027-01-01 the web keeps it in IndexedDB rows, and an op leaves the queue only once they hold it: data-map §2.1 "The snapshot", not carried here) | `SnapshotCache` JSON file | `<root>/snapshots/<percent-encoded did>.json` |
| IndexedDB `tracker-outbox-v2` | `OutboxLog` | `<root>/outbox/outbox.jsonl` |
| `tracker-spaces-<did>`, `tracker-spaces-support-<did>` | KV | same keys |
| `tracker-groups-<did>` | KV | same key, the web's shape (§1.17), read leniently |
| `tracker-bsky-graph-<did>` | KV | same key (27 §2) |
| `tracker-checkin-device-<did>`, `tracker-checkin-later-<did>`, `tracker-home-letgo-<did>`, `tracker-keyboard-shortcuts` | KV | same keys (JSON strings) |
| `tracker-share-<did>` | KV | same key |
| `tracker-notif-seen-<did>` | KV | same key (stringified ms) |
| `tracker-pending-ref` (referralService) | KV | same key; filled from a universal link `?ref=` |

`<root>` = the App Group container (`group.<bundle id>`) so a widget can read the
snapshot read-only; only the app process writes (App Intents defined in the app
target run in the app's process). `KeyValueStore` = `UserDefaults(suiteName:)` on
Apple platforms (also available in swift-corelibs-foundation) or an in-memory
store for tests.

The snapshot is encoded in the writer, off the main actor, by
`TrackerJSON.encode`, which goes round a deep record and not down it
(10 ms at three years of entries, where a text made on the way took 73;
01 §4.2); `persistNow()` encodes and writes where it is called.

**After a load** (`persistLoaded`, `SnapshotCache.saveLoaded`) it is written only
where the file doesn't say all of it already. Most loads bring nothing new, one
ends every launch and every return to the front, and the file is megabytes for
an account of a few years. What the file says is the snapshot this launch read
or last wrote whole, held beside the state it mostly shares. Of the long lists
(the entries, the rows' private parts, the check-ins' occurrences) only one in
the very storage the file's has counts as the same, which a load that brought
the same records keeps (`RecordSlices.sharing`); of the rest, the same bytes.
Anything else is written: a write waiting or on its way, one that failed, a
file that has gone, another account's. A change made here always asks for a
write (`persist()`), so nothing but a load can go unwritten.

`StoreSnapshot` (Codable) uses EXACTLY the JS `persist()` keys, so the preview
fixture's snapshot (`scripts/preview/fixture.mjs#buildFixture().snapshot`)
decodes as a test resource:

```swift
struct StoreSnapshot: Codable {
  var trackers: [RepoRecord]?; var entriesByTracker: [String: [RepoRecord]]?   // rows as held: joined rows keep `part`
  var entryParts: [RepoRecord]?; var folderParts: [RepoRecord]?                   // P8.3, P8.4
  var folders: [RepoRecord]?; var challenges: [RepoRecord]?; var participations: [RepoRecord]?
  var follows: [RepoRecord]?; var likes: [RepoRecord]?; var blocks: [RepoRecord]?
  var dashboards: [RepoRecord]?; var widgets: [RepoRecord]?
  var preferences: RepoRecord?; var progress: RepoRecord?; var referral: RepoRecord?; var profile: RepoRecord?
  var runningTimer: RunningClock?; var checkins: RepoRecord?; var checkinRecords: [RepoRecord]?
  var known: [String]?; var recount: [String]?            // the connected trackers to be counted again (§2.11)
}
```

Paint rule: `trackers != nil` (an empty array paints `ready`). `known` is
filtered to `SingletonSlice` raw values. `recount` of any other shape, or
none, reads as nothing to do. `timerConflicts` is recomputed, never
stored; `status`, `loadedAt`, `settledAt`, `pendingReferrer`, `retrying` and
`refused` are never stored (a refusal is a fact of this session only).
`entryParts` and `folderParts` decode to `[]` when missing or not arrays;
`partsAt` and `folderPartsAt` are never stored and start `nil` on every
launch (a joined row paints as saved; a private input stays locked until
this session reads the parts, §1.3 `initTrackers`). Private values sit in
this file in clear twice over (the joined rows and `entryParts`), as they do
in the web's `localStorage`: the file is the account's own copy on its own
device, in the App Group container, excluded from backup (00 C-18). The
JS `persist()` swallows a quota error; the Swift write has no quota, and a
failed write keeps the previous file (the outbox is the durability
boundary). The `WriteLedger`, `partsDropped`, `partsDecidedAway`, the sweep
sets and `deletedRows` are never stored (§3.7).

Write policy: JS writes the snapshot synchronously after every mutation. Swift
encodes on the main actor and writes on a background `actor SnapshotWriter`
with version stamps (an older version never overwrites a newer file), debounced
to at most one write per 250 ms, plus `persistNow()` (synchronous) from
`scenePhase == .background`. The outbox, not the snapshot, is the durability
boundary; a lost snapshot write only costs a stale cold paint, which the next
load fixes. On `initialize`, lay the queued outbox ops over the painted
snapshot with the same overlay function, so an offline cold start can never
show a pre-edit snapshot (open question 3, decided by 00 C-43).

`reset(forgetSnapshot: true)` deletes the DID's snapshot file and calls
`CheckinDeviceStore.forgetAccount(did)`; the outbox file is kept.

Several accounts (P9.1, §2.30). Every per-account file and key is keyed
by DID, so accounts never share one: a snapshot file per DID, the outbox's
ops each tagged with theirs (one log), the check-in device keys, the
spaces and groups caches, the share ledger and the notifications' last-seen. A plain
`reset()` (a switch, or `initialize` with another DID) first writes the
snapshot of the DID it leaves with `persistNow()`: the JS writes it
synchronously on every change, so its file is always current when the
page reloads, and with the 250 ms debounce the last change (a clock
running only on this device among them) could otherwise miss the file.
`reset(forgetSnapshot: true)` cancels the pending write and deletes the
file through the same `SnapshotWriter`, after any write it already holds,
so no late write brings the file back. The writer's version stamps are
per file. `SnapshotCache.json(did:)` reads another account's file as
plain JSON (`JSONObject?`: nil when missing, unparsable or not an object;
never through `StoreSnapshot`, since the web reads one field of whatever
parses, §2.30) for `deviceClock(of:)`, and `remove(did:)` deletes it
(`forgetAccountOnDevice`); neither touches the bound account's state.
What a sign-out of another account removes and keeps: §2.30.

### 3.7 Concurrency model

- `TrackerStore`, `Outbox`, `SyncStatus`, `ToastCenter`, `SpaceStore`,
  `AtGroupStore`, `CheckinDeviceStore`, `ShareLedger`, `CelebrationCenter`, `NotificationStore`,
  `OnboardingState`, `ComposeRequests` are all `@MainActor` (Observation for the
  observed ones), as is 14's `LibraryStore` (P10, §3.8).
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
- P8.3: the outbox lock is the main actor (§3.5): `addStamped`, the pass's
  snapshot and `decideRefused` are synchronous `@MainActor` code with no
  `await` inside. The JS module state of §1.1 for parts becomes instance
  state of `TrackerStore`: `ledger: WriteLedger`, `partsDropped`,
  `partsDecidedAway`, `partsSwept`, `folderPartsSwept`, `areasDeletedHere`
  (§2.28: `deleteFolder` adds, the load's area-part sweep skips),
  `deletedRows` (an insertion-ordered list, at most 50, as the JS
  `Map`), `unsavedToast: Int?`, and the cached `PartsState`. `reset`
  clears the sets and `deletedRows` and calls `ledger.resetForSignOut()`,
  which keeps `lastSince` (quirk 22); `unsavedToast` survives a reset as
  the JS `_unsavedToast` does (quirk 23: a toast still showing is not said
  twice), and Swift has no lock object to keep.
- `deleteParts` and `deleteFolderParts` are fire-and-forget from `load`
  (`Task { await ... }` in the JS shape), but each is an `enqueueDeletes`,
  which is synchronous in Swift: call them inline after the `set`.
- P8.1, P8.4, P8.6: `unitsViewerSig` has no Swift counterpart
  (`unitsViewer` is computed, §2.27); a `localeRevision: Int` (observed)
  is bumped by `localeChanged()` and read by `unitsViewer` and
  `viewsClock`, so the views re-read when the region or the time zone
  changes. The cached `AreaPartsState` of the JS
  (`_areaPartsState`) needs none (a value compared with `==`).
  `heldEntryRkeys` keeps its cache (`(revision: Int, map: [String:
  String])`, `@ObservationIgnored`) keyed on an `entriesRevision` counter
  that every assignment of `entriesByTracker` bumps; `reset` clears the
  cache. None of these survives a relaunch, as the JS module state.
- P9.1: a switch is `reset()` then `initialize(did:handle:)` on the same
  instance (§3.10). Every async path's `sessionGen` check is what stops
  the account left: a drain, a load, a connection sync or a space read
  that resumes after the swap sees another generation and writes nothing
  into the new account's state (the web's reload kills them instead).
  A request already sent completes as its own account (C-128).
  One check the JS lacks: after a write's `await` SUCCEEDS the drain goes
  on with no generation check (`_landed`, `deleteOpIf`, `journalFlushed`,
  `clearRefused`, `occurrenceFlushed`, the pending count), which only its
  reload makes safe. The port, when the generation moved during that
  await, only `deleteIf`s the op (it landed; its key names its own DID)
  and returns, so the account left never writes into the next one's
  journal, refusals or occurrence bases (an occurrence rkey such as
  `evening-2026-12-17-1` can exist in both accounts). Signed out with no
  swap this changes nothing the web would show.
  `lastSince` and `unsavedToast` survive a switch as they survive a
  sign-out (quirks 22, 23).
- A pass waits for the one a `reset` left behind for the same DID (as built):
  signing out and in again within a request would else have two passes over
  one queue.

### 3.8 The other stores in Swift

```swift
// @Observable rule: ONE stored property per `var` declaration. A multi-binding
// declaration (`var a = 1, b = 2`) does not compile under the Observation macro
// (swiftc 6.4: "declaration name '_b' is not covered by macro 'ObservationTracked'").
// Each class below has an explicit `public init` (00 §3's preamble lists them: a class's implicit
// init() is internal); ToastCenter's is 00 §3.12's `init()`.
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

// Store/ToastCenter.swift: ToastKind and ToastAction at file level, declared as 00 §3.12 declares them
public enum ToastKind: String, Sendable { case info, success, error }
public struct ToastAction: Sendable { public let label: String; public let perform: @MainActor @Sendable () -> Void
                                      public init(label: String, perform: @escaping @MainActor @Sendable () -> Void) }
@MainActor @Observable public final class ToastCenter {
  public static let actionTTL: Duration = .milliseconds(8000)      // ACTION_TTL
  public static let leaveInterval: Duration = .milliseconds(160)   // LEAVE_MS (PR #167)
  public struct Toast: Identifiable, Sendable { public let id: Int; public let message: String; public let kind: ToastKind
    public let action: ToastAction?; public let dismissible: Bool
    public var leaving = false }                                    // dismissed: drawn fading out for leaveInterval, then removed
  public private(set) var toasts: [Toast] = []
  public init()                                                     // the app constructs it (00 §3 preamble, §3.12)
  @discardableResult public func push(_ message: String, _ kind: ToastKind = .info, ttl: Duration? = .milliseconds(3500),
                                      action: ToastAction? = nil, dismissible: Bool = true) -> Int
      // nil/zero ttl: no timer, stays (with or without an action); with an action: life = max(ttl, actionTTL)
  public func dismiss(_ id: Int)
      // cancels its timer; an unknown id, or one already leaving, changes nothing (the same array, no
      // second removal). Else marks it `leaving` and starts a leave Task (sleep leaveInterval, then remove
      // it). The Task, not the fade's end, removes it, so a background scene or Reduce Motion never leaves one.
  public func hold(_ id: Int, _ held: Bool)                         // holdToast: pause / resume with what was left
  public func isShowing(_ id: Int) -> Bool                          // toastShowing: present AND not leaving
  public func clear()                                               // P9.1, no JS: cancels every timer and empties the list at
                                                                    // once (no leave); an account change, so no Undo acts on the next
}

@MainActor @Observable public final class CelebrationCenter {
  public struct Pending: Sendable, Equatable { public let id: Int; public let payload: [String: String] }
  public private(set) var pending: Pending?
  public private(set) var held = false
  public private(set) var retracted: Int?                          // the last id taken back once said
  @discardableResult public func celebrate(_ payload: [String: String]) -> Int
  public func retract(_ id: Int?)                                   // retractCelebration (§1.17)
  public func clear()                                               // clearCelebration: the pending payload only
  public func reset()                                               // P9.1, no JS: pending, the deferred payload and
                                                                    // retracted dropped, holds kept (an account change, §3.10)
  public func hold() -> @MainActor () -> Void        // idempotent release
}

@MainActor @Observable public final class NotificationStore {
  public private(set) var items: [JSONObject] = []
  public private(set) var lastSeen: Double = 0
  public private(set) var loading = false
  public private(set) var failed = false
  // isConfigured: this build has an AppView. Without one a refresh asks nothing and says nothing.
  public init(kv:connectivity:clock: = SystemStoreClock(), isConfigured: Bool = true, load: @escaping Load)
  public func initialize(did: String); public func refresh() async; public func markAllRead()
  public func setGroupRows(_ rows: [JSONObject])                    // AtGroupStore.noticeRows, at its every change (C-292)
  public func reset()                                               // P9.1, no JS: the DID nil, items [], lastSeen 0, flags false
  // initialize(did:) with ANOTHER DID than the bound one also sets items = [], loading = false, failed = false
  // before the refresh (13 §1.3: the web keeps the items, which only its reload makes safe); a refresh that
  // answers for the DID left is dropped (the JS `forDid !== _did` check). The same DID is still a no-op.
  public static func ts(of n: JSONObject) -> Double; public static func unreadCount(_ items: [JSONObject], lastSeen: Double) -> Int
}

@MainActor @Observable public final class OnboardingState { public private(set) var open = false; public func show(); public func close() }

@MainActor public final class ComposeRequests {          // uiStore
  public static let maxQueued = 5
  public func open(_ payload: ComposePayload)           // queue when no handler
  public func setHandler(_ fn: (@MainActor (ComposePayload) -> Void)?)   // drains in order
  public var pendingCount: Int { get }
  public func clear()                                    // P9.1, no JS: drops the queue (an account change), handler kept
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
  public func forgetAccount(_ did: String)                       // the three keys; the bound DID also starts the reminders'
                                                                 // removal (settleSignOut awaits it); another DID: keys only (P9.1)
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
  // the posts still due (§2.12, 00 C-248)
  public struct Waiting: Sendable, Hashable { public var uri, event, day, post: String; public var entry: String?; public var step: String? }
  public func hold(_ share: Waiting, did: String)
  public func waiting(did: String) -> [Waiting]
  public func drop(_ share: Waiting, did: String)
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
  public private(set) var membersUnread: Set<String> = []          // the web's membersRead, turned round: none published, or a read that failed
  public private(set) var membersFailed: Set<String> = []          // those of them whose read failed: the web can't tell them apart
  public private(set) var labelsBySpace: [String: String?] = [:]   // nil value = no name (JS null), absent key = unknown
  public private(set) var busy = false
  public private(set) var error: String? = nil
  public private(set) var errorStatus: Int? = nil
  public var allSpaceUris: [String] { get }
  public var gateInput: SpaceGateInput { get }   // 06's spaceGate input (00 §5): status/reason raw values, error, errorStatus, groups.count
  public func onChange(_ fn: @escaping @MainActor () -> Void)       // subscribeSpaces (TrackerStore registers once)
  public func initialize(did: String) async; public func reset(forgetCache: Bool = false)
  public func forgetCache(of did: String)                         // forgetSpacesCacheOf (P9.1): empty or the bound DID → nothing
  @discardableResult public func refresh(force: Bool = false) async -> (answered: Bool, listed: Bool)
  public func ensurePersonalSpace() async -> String?
  public func createGroupSteps(name: String, description: String?, members: [String], resume: GroupStepsResult?) async -> GroupStepsResult?
  public func nameGroup(_ space: String, name: String, description: String?) async -> Bool
  public func loadLabel(_ space: String) async -> String?
  public func loadMembers(_ space: String) async -> [Member]
  public func addMember(_ space: String, did: String, read: Bool = true, write: Bool = true) async -> Bool
  public func removeMember(_ space: String, did: String) async -> Bool
  public func deleteGroup(_ space: String) async -> Bool
}
```

```swift
/// D-34 (§2.23a). `closed`: its members only. `refused`: this account's roles, or a host without the method.
@MainActor @Observable public final class AtGroupStore {
  public enum Status: String, Sendable { case idle, off, waiting, loading, ready, error }
  public enum Reason: String, Sendable { case backend, pds }
  public enum ReadState: String, Sendable, Hashable { case idle, loading, ready, closed, refused, error }
  public enum HostRead: Sendable, Hashable { case unread, absent, at(AtGroupHost) }
  public struct Discover: Sendable, Hashable { public enum State: String, Sendable { case idle, loading, ready, error, off }
    public internal(set) var state: State; public internal(set) var list: [String] }
  public internal(set) var status: Status, reason: Reason?, hasGrant: Bool, mine: [String]
  public internal(set) var invites: [AtGroupInvite], invitesState: ReadState, groups: [String: AtGroupEntry]
  public internal(set) var asked: [String: String], events: [AtGroupEvent], declined: [String: String]
  public internal(set) var host: HostRead, discover: Discover
  public var signIn: (@MainActor (_ group: String, _ did: String) async -> AtGroupSignIn)?   // AuthSession.signInAsGroup
  public init()                                                     // no network behind it: tests
  public init(kv:toasts:clock:spaces:mayWrite:service:)             // both closures take the DID
  public func onChange(_ fn: @escaping @MainActor () -> Void); public func isKnown(_ did: String) -> Bool
  public var noticeRows: [JSONObject] { get }
  public func initialize(did: String) async; public func start(did: String)     // start: nobody waits for the network
  public func refresh() async; public func recheck() async; public func cameToFront() async
  public func reset(forgetCache: Bool = false); public func forgetCache(of did: String)
  public nonisolated static func cacheKey(_ did: String) -> String

  // +Reads: nil where there is no answer; the entry's own state says why
  public func resolve(_ ref: String) async throws -> String?        // nil: no such group; throws when nobody could say
  public func loadProfile(_:) async -> AtGroupProfile?; loadRoster(_:) -> AtGroupRoster?; loadSession(_:) -> AtGroupSession?
  func loadOwnRoster(_:) async -> AtGroupRoster?; public func loadMemberCounts() async   // C-331
  public func loadRequests(_:) async -> [AtGroupRequest]?; loadInvitesSent(_:) -> [AtGroupSentInvite]?; loadListed(_:) -> Bool?
  public func loadPolicy(_:space:quiet: Bool = false) async -> AtGroupPolicy?; loadHost() -> AtGroupHost?
  public func loadGroup(_:force: Bool = false) async; loadDetail(_:); loadDiscover()

  // +Joining: a failure is toasted, startGroup's returned
  public enum JoinResult: Sendable, Hashable { case admitted, pending, unknown, failed }
  public enum StartResult: Sendable, Hashable { case made(String), failed(words: String, code: String?) }   // words "": the account went
  public func join(_:message: String? = nil, invite: String? = nil) async -> JoinResult
  public func withdrawRequest(_:) async -> Bool; confirm(_:); leave(_:); declineInvite(_:); deleteGroup(_:)
  public func startGroup(address:domain:name:description:joinPolicy:isProfilePublic:) async -> StartResult
  public func dismiss(_ event: AtGroupEvent)

  // +Running: as the group, all async -> Bool but these
  public func signIn(asGroup:) async -> AtGroupSignIn               // `.refused` is the page's to say; `.failed` is toasted
  public func invite(_:_ people: [String], message: String?) async -> Int; setUpTracking(_:) -> String?
  public func signOut(ofGroup:); saveProfile(_:_:picture:); setJoinPolicy(_:_:); setProfilePublic(_:_:); setListed(_:_:)
  public func admit(_:_:roles:); deny(_:_:); setRoles(_:_:_:from:); remove(_:_:); revokeInvite(_:uri:); setTrackingRoles(_:space:_:from:)
  public func saveRole(_:id:_:from: AtGroupRoleDraft?)              // from nil: a new one
  public func removeRole(_:id:); saveRule(_:_:rkey:from:); removeRule(_:rkey:); setRuleOrder(_:_ rkeys: [String])
}
```

`AtGroupStore` stands beside `SpaceStore`, which it listens to, and knows
nothing of `TrackerStore`: `mayWrite` is its `mayWrite(_:)` (C-258), and what
the app keeps in a group reaches it as any space's does. `AppContainer` hands
its `noticeRows` to `NotificationStore.setGroupRows` at every change. The
groups' pictures are 03's `AtGroupPictures` (C-293), reached as
`SocialServices.groupPictures`; `SocialAccountHandler` (§3.10's row 8) clears
an account's for every reason it leaves.

`SpaceStore` must notify `TrackerStore` synchronously after each state change
(an explicit observer list; `withObservationTracking` is one-shot and awkward
for this). `TrackerStore` registers in `init` (the JS registers at module load).

`LibraryStore` (P10, `Store/LibraryStore.swift`) is declared in 14 §3.9 with
its tests (14 §5.4); its API, listed here with the other small stores:

```swift
// Owner 14 (14 §3.9): libraryStore.js. Listed, not declared, here.
@MainActor @Observable public final class LibraryStore {
  public private(set) var entries: [String: LibraryEntry]   // "did::id"; never persisted
  public init(environment: LibraryStoreEnvironment)
  public func entry(_ id: LibraryID) -> LibraryEntry        // the bound account's; .empty signed out
  @discardableResult public func load(_ id: LibraryID, force: Bool = false) async -> LibraryEntry?   // nil signed out
  public func save(_ id: LibraryID, ops: [LibraryOp]) async -> LibraryRunResult
  public func reset()                                       // §3.10's sign-out and switch
}
```

What this spec needs of it: it reads the account from the store's `did`
(nil → the empty entry, no read, a save answering "Signed out"), counts
each tracker of the library after a read through `syncLibraryCount`
(§3.4), handing each record as 14's `LibraryRecord.json` (an object of
`uri`, `cid` or null, and `value`, read as its `value`, §2.11), never
persists, and has a `reset()` that drops every entry and every read in
flight so a read landing after it writes nothing (§3.10 calls it). It is
`@MainActor`, as the store and `StoreSignOut` are, so §3.10's steps call
`reset()` without a suspension.

The count is awaited (14 §3.9: a port choice; the web's `countAll` doesn't
wait), and `syncLibraryCount` holds nothing open for it: given its
records, its `syncConnectedTracker` reads nothing over the network (no
`listForeignRecords`), its rkeys and enqueue are synchronous (§3.3, §3.5),
its snapshot write is the debounced `persist()` (§3.6), and the drain the
enqueue asks for runs on `scheduleFlush`'s timer in its own task. So the
await returns once the diff is in state and in the outbox, with no
suspension of its own (§5.20's last row), and a sync of the same tracker
already running (`_syncing`) answers `{ ok: false }` at once, and counts what it
was given as that one ends (§2.11).

### 3.9 App-target glue

- **Connectivity**: `NWPathMonitor` → on the main actor, first
  `sync.set(online: path.status == .satisfied)` (always, signed in or out:
  the web's `syncStore.js` listeners, so a signed-out public page's offline
  words clear and its own retries fire), then
  `store.connectivityChanged(online:)`, which on `online == true` calls
  `refresh()` only when an account is bound (`did != nil`) and was begun to be
  read (not one Apple Health's wake left painted, below), and otherwise does
  nothing. `isOnline` before the first path update reads `true` (JS
  `navigator.onLine`). The order matters as on the web: the flag is already
  true when the resync's drain reads it.
- **Foreground**: `scenePhase == .active` → `store.foregroundResync()` (30 s
  floor shared with every other resync), plus `notifications.refresh()` at most
  once a minute (useBoot), and `groups.cameToFront()` (§2.23a, C-296). `.background` → `store.persistNow()`; optionally
  request a `BGAppRefreshTask` that calls `flush()` (an iOS addition; the JS
  has no background drain).
- **Boot** (`useBoot`): once a session (DID) is known, which a launch opened ahead says before
  the server has answered (C-332): `store.initialize(did:
  handle:)`, `notifications.initialize(did:)`, `spaces.start(did:)`,
  `groups.start(did:)` (neither awaited). Back online, `groups.recheck()`. Each is a no-op for the DID already bound (the store still
  takes a handle it lacked), so the boot glue may run again for the same
  DID. P9.1: it initializes another DID only while nothing is bound (the
  first boot); with an account bound, a change of DID goes only through
  `StoreSignOut.switchStores(to:)` (§3.10), or the account left would miss
  its `leaving` call and the clears (`initialize` with another DID resets
  on its own, as `initTrackers` does).
- **Started by Apple Health** (C-333, 20 §5.4; the web has nothing like it):
  `AppContainer.start(reading: false)`, and a scene made while the app is in the
  background starts it the same way. `store.initialize(did:handle:reading: false)`
  binds and paints, and begins no resync, unless nothing was saved here to paint; nor
  does the spaces' answer (§2.10), which is there for any account with a private space.
  `cameIntoView` (any scene phase but `.background`), a widget's or an intent's
  `start()`, the background refreshes and a change that is copied each ask for it
  (`readIfUnread()`), and the first of them begins it, once. `foregroundResync` does too,
  since nothing has been read in the last 30 s.
- **Sign-out** (`useAuth.signOutEverywhere`): `settleLocalClock()`; if false and
  not confirmed within 60 s → toast 'The running clock is only on this device
  and can’t be saved yet. Sign out again to discard it.' (`info`, 6000) and stop;
  else BFF sign-out, `store.reset(forgetSnapshot: true)`, `spaces.reset(forgetCache:
  true)`, `groups.reset(forgetCache: true)`, `libraries.reset()` (P10: the web's
  `resetLibraries()`), `await device.settleSignOut()` (remove pending local notifications):
  `StoreSignOut.resetAfterSignOut(carryOn:)` (§3.10). P9.1: when another
  account is signed in here the web reloads into it (`carryOn`); the app
  then swaps the stores to it in process (`switchStores(to: next)`).
- **Accounts** (P9.1, 03 §2.2a): a switch, an added account and a sign-out
  that carries on all end in `StoreSignOut.switchStores(to:)`; signing out
  of another account or forgetting one ends in
  `forgetAccountOnDevice(_:)`; the questions before them
  (`changesLeft`, `unkeptChanges`, `deviceClock(of:)`) are §2.30's. The views keep the
  same `AppContainer` instances throughout (C-127), and every other
  module hears of the change only through the account-change hub
  (`AccountChangeHub`, §3.10, C-129), which `AppContainer.live()`
  builds over the container's objects and sets as `StoreSignOut`'s
  `leaving` and `arrived`.
- **Library store** (P10): `AppContainer.live()` builds 14's
  `LibraryStore` with the other leaf stores, over its live environment
  (14 §3.9) wired from this store: `account` is `store.did` with
  `client.agent(as: did)` (C-128; nil signed out), `online` the
  `ConnectivityProvider`'s `isOnline`, `list` and `run` 14's
  `LibraryService.listCollections` and `run`, `trackers` `store.trackers`,
  `count` `await store.syncLibraryCount(t, records:, capped:, before:, began:)` with its
  result dropped (§3.8), `now` the `StoreClock` the store was built with
  (`clock.now()`). The same instance goes
  to `StoreSignOut(…, libraries:)` (§3.10) and to the views through the
  environment.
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
  reader (§1.17). A toast with `leaving == true` is drawn fading out (10's
  `--dur-fade`, none under Reduce Motion), takes no focus or touches
  (`.allowsHitTesting(false)`, hidden from VoiceOver) and is never held.
- **Locale and time zone** (P8.1): `AppContainer` observes
  `NSLocale.currentLocaleDidChangeNotification` and
  `NSSystemTimeZoneDidChange` (and the scene becoming active) and calls
  `store.localeChanged()` on the main actor, so `unitsViewer` re-reads the
  device's region when Units follows it (07 C-156), and `viewsClock`, which
  `AppRootView` hands down as `\.storeClock`, `\.locale` and `\.timeZone`,
  gives every view the new ones (00 C-122). `SystemStoreClock.locale`
  reads `Locale.current` on each call.
- **Router** (`router.js`): 13's `@Observable AppRouter` (00 §3.14,
  `App/AppRouter.swift`) owning the paths and the selected tab; non-view
  code (toasts' "See it" action, deep links) calls it. Not in TrackerKit.
- **Referral capture**: a universal link / `onOpenURL` carrying `ref=` writes
  KV `tracker-pending-ref` before sign-in (`captureRefFromUrl`).
- **HealthKit, App Intents, Foundation Models**: they write through the same
  store actions (`logNumber`, `addTimeEntry`, `addListEntry`, `startClock`,
  `stopClock`, `answerOccurrence`, …) so every write is optimistic, coalesced
  and leak-checked. An intent should `await store.flush()` with a short timeout
  only if it must report "synced"; enqueueing is already durable.

### 3.10 `StoreSignOut`: sign-out, the switch, another account (00 C-47, C-103; P9.1)

TrackerKit `Store/StoreSignOut.swift` (00 §3.16) implements 03's
`SignOutCoordinator` (03 §3.4). `AppContainer.live()` builds it before
`AuthSession`, whose `init` takes it.

```swift
@MainActor public final class StoreSignOut: SignOutCoordinator {
  public enum Leaving: Sendable, Hashable { case signedOut, switched, forgotten, erased(inUse: Bool) }   // erased: 00 C-258
  public init(store: TrackerStore, spaces: SpaceStore, groups: AtGroupStore, device: CheckinDeviceStore, notifications: NotificationStore,
              toasts: ToastCenter, compose: ComposeRequests, celebrations: CelebrationCenter, onboarding: OnboardingState,
              libraries: LibraryStore)                 // P10: 14 §3.9's store
  /// The account-change hub's two calls (C-129, below), set by AppContainer.live() to its AccountChangeHub
  /// (nil in tests). `leaving`: the DID left, before anything of it is reset, so a handler can still read it (for
  /// `.switched` and `.signedOut` the store is still bound to it; `.forgotten` is another account, never the bound
  /// one). C-47's Health clean-up and C-103's Spotlight items, clock mirror, Live Activity and widget snapshot are
  /// handlers here. `arrived`: the next DID, once `switchStores(to:)` has bound and initialized the stores (step 9).
  public var leaving: (@MainActor (_ did: String, _ why: Leaving) async -> Void)?
  public var arrived: (@MainActor (_ did: String) async -> Void)?
  public func settleLocalClock() -> Bool                 // store.settleLocalClock()
  public func resetAfterSignOut(carryOn: Bool) async
  public func spacesNeedRefresh()                        // Task { await spaces.refresh(); await groups.recheck() }
  public func flushPending() async -> ChangesLeft        // await store.changesLeft()
  public func unkeptChanges() async -> Int               // await store.unkeptChanges()
  public func switchStores(to did: String) async
  public func deviceClock(of did: String) -> Bool        // store.deviceClock(of:)
  public func forgetAccountOnDevice(_ did: String) async
}

/// One module's part in an account change (C-129). Both default to doing nothing; each module's spec
/// states its own (the hub's table below).
@MainActor public protocol AccountChangeHandler: AnyObject {
  func leaving(_ did: String, _ why: StoreSignOut.Leaving) async
  func arrived(_ did: String) async
}
```

`clearShared()` (private): `toasts.clear()`, `compose.clear()`,
`celebrations.reset()`, `onboarding.close()`. A toast's Undo, a queued
composer payload or a celebration of the account left would otherwise act
on, post as or speak for the next one; the web's reload drops them.
`CelebrationCenter.reset()` (P9.1, no JS) drops the pending payload, a
deferred one and `retracted`, and keeps the holds, so a hold's release
(the check-in's cards, closed with the cover) finds nothing to say; the
web's `clearCelebration()`, which `clear()` ports, drops only the pending
one. 11 §2.1 and §2.11 clear the shell's own state at the same moment,
through its handler on the hub (below).

**`resetAfterSignOut(carryOn:)`** (the account you're in; 03's `logout`
has signed out at the BFF and moved the pointer):

1. `left = store.did`; with one, `await leaving?(left, .signedOut)`.
2. `clearShared()`; `notifications.reset()`.
3. `store.reset(forgetSnapshot: true)`: its snapshot file deleted,
   `device.forgetAccount(left)` (its keys, and the reminders' removal
   started), the store unbound; its outbox ops kept.
4. `groups.reset(forgetCache: true)`, `spaces.reset(forgetCache: true)`, then `libraries.reset()` (P10; the
   web's `useAuth` calls `resetLibraries()` right after `resetSpaces({
   forgetCache: true })`).
5. `await device.settleSignOut()` (at most 2 s).

`carryOn` changes nothing here (§2.30, Swift difference 2). With a
`next`, 03's `logout` then calls `switchStores(to: next)`, which finds
nothing bound and only initializes.

**`switchStores(to:)`** (a switch, an account added at sign-in, a sign-out
that carries on):

1. `did` empty, or the bound DID → nothing.
2. `left = store.did`; with one, `await leaving?(left, .switched)`.
3. `clearShared()`.
4. `store.reset()`: the left account's snapshot written first
   (`persistNow()`, §3.6) and kept, with its outbox ops and its device
   keys; `sessionGen` moves, so its drain, loads and syncs stop at their
   next check (§3.7); the device store unbound.
5. `groups.reset()` and `spaces.reset()` (their caches kept), then `libraries.reset()` (P10). The
   web needs no such call, since its switch reloads the page; here a read
   of the left account's books or films still in flight would otherwise
   land after step 6 and count the next account's Books or Films trackers
   from the left account's records (its `syncLibraryCount` runs over
   whatever trackers the store then holds). So 14's `reset()` must drop
   the reads in flight as well as the entries, and a read landing after it
   must neither write its entry nor count (14 §3.9, §2.24).
6. `store.initialize(did: did, handle: nil)`: the device store bound to
   `did`, its snapshot painted (or `.loading`), its queued ops laid over
   it (C-43), its ops counted, a resync started. The boot glue passes the
   handle when the session has it (§3.9).
7. `notifications.initialize(did: did)` (another DID: the items dropped,
   §3.8).
8. `spaces.start(did: did)`, then `groups.start(did: did)`, not awaited, as at
   boot.
9. `await arrived?(did)`.

The shell has started over at step 2 (11 §2.1, the hub's row 2), and the
reminders, the glance surfaces, the Health pass and support follow the
account at step 9 (the hub's rows 3, 4, 5 and 7; 11 C-197).

**`forgetAccountOnDevice(_:)`** (another account signed out of; a
signed-out one forgotten goes through `eraseAccountOnDevice` since 26
December 2026, below): empty or the bound DID → nothing; `await
leaving?(did, .forgotten)`; `store.forgetAccountOnDevice(did)`;
`groups.forgetCache(of: did)`; `spaces.forgetCache(of: did)`. The library store needs nothing here: it
holds only the bound account's reads, dropped at every switch and
sign-out, and never persists.

**`eraseAccountOnDevice(_:inUse:) -> Bool`** (00 C-258;
`docs/design/account-deletion.md` §8): nothing of the account may stay.
`leaving?(did, .erased(inUse:))`, which every row of the hub below answers
as it does `.signedOut` (the account in use) or `.forgotten` (another), and
drops what those keep (the inbox drops what waits there, never writing it);
then the groups' and the spaces' caches, the store's own files, its queued ops and its
values; then each part reads back (`stillHolds`), and true means all of it is
gone. `mayWrite(did)` (`TrackerStore+Deletion.swift`, over `DeletionFlags`) is
asked first by `enqueue`, `enqueueBatch`, `flush`, a load, a persist, a clock
write and a Health pass.

**The account-change hub** (C-129). One hub carries every account
change to every module that keeps anything per account: the app's
`AccountChangeHub` (`App/AccountChangeHub.swift`; owner 02 for the list
and its order, each row's cases its owner's), built by
`AppContainer.live()` over the container's objects and set as `leaving`
and `arrived`. It awaits each handler in turn, in this order; a case a row
doesn't name does nothing:

| # | Handler (`AccountChangeHandler`) | `leaving(did, why)` | `arrived(did)` | Stated in |
|---|---|---|---|---|
| 1 | `IntentInbox` | `.switched`, `.signedOut`: `drain()` into the store still bound to `did`, so a tap made as the account left is written as it | nothing | 21 §3.5, C-223 |
| 2 | the shell (`AppRouter`, `OverlayCenter`, `AppEffects`) | `.switched`, `.signedOut`: the start-over: every overlay closed, held ones too (22's generation and proposals, 13's report sheet and its kept draft, 12's import sheet go with them), the cover dismissed, every tab's path emptied, Home selected, `RouteHints` and `RouteFocus` cleared, the effects' per-account state dropped, 12's `TrackersViewState` (its scene storage too) and `BoardUndo` started over | nothing (03's `switchAccount` hands the router its `to:` once the swap returns) | 11 §2.1, §2.11, C-197; 12 §1.6 |
| 3 | the glance surfaces (`WidgetSnapshotWriter`, the Spotlight index, donations, `TimerActivityController`) | `.switched`, `.signedOut`: 21 §3.5's steps 2 to 5 (the Spotlight items and donations of `did` removed, its Live Activity ended, the clock mirror cleared, the widget snapshot rewritten with `did: nil`, every timeline and control reloaded); `.forgotten`: `end(accountDID: did)` only | the snapshot written for `did`, every timeline and control reloaded, the clock mirror set, `reconcile(with:accountDID:)`, its trackers indexed, `updateAppShortcutParameters()` | 21 §3.5, C-222 |
| 4 | `ReminderCenter` | `.switched`: `removeAll()`, pending and delivered (`.signedOut` reaches it through C-47's device-store path, `resetAfterSignOut` step 3; `.forgotten` has none planned) | the next account's plan, `apply` | 03 §2.9, §3.9; 11 §7.4 |
| 5 | Health (`HealthSync` with `HealthDeviceStore`, `HealthOverlay`, `HealthWorkoutLedger`) | `.signedOut`, `.forgotten`: C-216's clean-up for `did` (its device entries, overlay rows, ledger entries and queued past copies, §2.4; the observers re-registered for what other accounts here link; anchors and hashes only when none does); `.switched`: nothing | the next account's pass (`reconcileRecentDays()`) | 20 §7.3, 25 §7, C-216, C-236 |
| 6 | Foundation Models' caches | `.signedOut`, `.forgotten`: `did`'s cached text | nothing | 22 §11.0 rule 9, C-226 |
| 7 | `SupportModel` | `.signedOut`, `.forgotten`: `forgetToken(of: did)` | `accountChanged(to: did)`, then `appStore.refresh()` | 24 §6.7, C-229 |
| 8 | `SocialCaches`, `AppViewTrust`, `AtGroupPictures` | `.switched`, `.signedOut`: cleared, reset; the pictures `did` read, whatever the reason | nothing | 13 §1.3; C-293 |

`leaving` runs first on every path, before `clearShared()` and the
resets; `arrived` runs only at the end of `switchStores(to:)` (a switch,
an account added at sign-in, a sign-out that carries on), never at
launch or at a sign-in with nothing bound, where each module's launch
path runs, as the web's reload runs it. A handler never throws, and
starts work that waits on the network or on Apple Health (a status read,
a Health pass) in a `Task` rather than awaiting it, since the swap holds
the Accounts sheet's `Switching`. Between the calls a module reads the
account from `store.did` (observed, §3.4). A new module that keeps
anything per account joins this table; nothing else may carry an account
change.

**What the swap means for the composition** (C-127). 00 §3.15's
`AppContainer` keeps every `let`: a switch rebinds the same
`TrackerStore`, `SpaceStore`, `AtGroupStore`, `CheckinDeviceStore` and `NotificationStore`
to the next DID rather than building new ones. The views hold those
instances through the environment, so nothing is left drawing a store
that is gone, and since every per-account cache is keyed by DID a rebind
reaches what the web's reload reaches. `SyncStatus` and `ShareLedger`
need nothing (the store's reset and initialize set `pending` and
`syncing`; the ledger takes a DID on every call). The other per-account
objects in the container start over by their owners' rules, through
their rows of the hub (above): 13's `SocialCaches` and `AppViewTrust`,
24's `SupportModel`, 20's and 25's Health halves, 21's widgets and
intents, 22's caches and 11's shell. 00 §3.16's `init(store:spaces:device:)` gains
`notifications:`, `toasts:`, `compose:`, `celebrations:` and
`onboarding:`, all built before `auth` already, and (P10) `libraries:`,
14's `LibraryStore`, built with them; it is rebound the same way (its
`reset()` at both paths above), not a row of the hub.

---

## 4. Port order and dependencies

1. **Foundations from other specs** (blockers): `JSONValue`/`RepoRecord`,
   ISO time formatting/parsing, `todayLocalDate`/`localDateOf` with an injected
   calendar, `jsTrim`, TID + pure-Swift SHA-256 (`deterministicEntryRkey`,
   `deterministicRkey`), `spaceUri`, `constants/spaces`, kinds predicates,
   comparators (`byEntryTime`, `byNewest`, `byOccurrence`), `XRPCError`.
2. **Leaf stores**: `KeyValueStore`, `ToastCenter` (with `leaving`, §5.22),
   `SyncStatus`,
   `ComposeRequests`, `OnboardingState`, `CelebrationCenter`, `ShareLedger`,
   `CheckinDeviceStore` (needs local-date arithmetic); P9.1's `clear()` on
   `ToastCenter` and `ComposeRequests`. With them, `Store/Core/StoreTypes.swift`'s
   plain types (§3.2), the import's included (`ImportWorkout`, `ImportResult`,
   `ImportSkip`, `ImportSkipReason`, `ImportRoutes`, `RouteWriteState`):
   they need only 01's `JSONValue` and `RepoRecord`, and 09's import model
   returns `ImportWorkout` (I-58), so it can follow this step.
3. **Outbox**: `OutboxOp`, `OutboxLog`, `Outbox` + tests (coalescing, deleteIf,
   ordering, replay, torn line, compaction, the one-append batch, `since`
   and `versions` round-tripping and absent on an old op).
4. **Snapshot**: `StoreSnapshot`, `SnapshotCache` + decode the fixture snapshot.
5. **Pure store logic** with the vectors in §5: `Retryable`, `LeakRule`,
   `LoadJournal`, `LocalOverlay`, `ClockResolution`, `MilestoneOps`,
   `CheckinSetupNormalize`, `GameScoring` (needs analytics/cricket utils),
   `ConnectionDiff`, `SpaceMerge`, `checkinFlowMerge`; P8.3: `DrainOrder`,
   `PartVersions`, `WriteLedger` (§5.27 to §5.30; no store needed).
6. **TrackerStore core**: state, `initialize`/`reset`, `persist`, `enqueue*`,
   `flush`/drain (with the one dropped-write toast and `refused`, §1.18),
   `load` (spaces stubbed as "unsupported"; `retrying` and the early
   preferences, §2.5), `refresh`, connectivity, foreground resync, and the
   no-account guard on each mutation as it is written (§1.19), and
   `unitsViewer`/`localeChanged` (P8.1, needs 07's `Units`; §5.34).
   Integration tests with a fake `StoreServices`.
7. **Entry actions**: number + counter, list, dataset, time + clock (+ conflict
   resolution), game, restore/visibility.
8. **Trackers, projects, folders, challenges, social, dashboards**:
   `createTracker`/`updateTracker` with 07's `cleanMeasure`, 08's
   `cleanFieldPrivacy` and 09's `cleanRoutes`, the `entryMode` lock and
   `copyTracker`'s routes; `joinChallengeByClone`'s workout and units
   (§5.33; needs 07's metrics half and 09 for the workout clone, else port
   the rest and leave that branch for 11c). P9.3: `copyTracker`'s goal
   restart needs 04's `GoalPace.hasPlan` and `restartedGoal` and
   `Dates.dayStamp` (K2.2's wave 3; until then the copy keeps the goal as
   it is and its rows in §5.33 wait).
9. **Singletons**: `confirmSingleton`, preferences and `setUnits`, quick
   log (needs `utils/quicklog`), profile, progress, referral, onboarding
   seed (its groups through `createArea`, so after 11b, or with a plain
   `createFolder` until then).
10. **Check-in setup and occurrences**, incl. the drain's occurrence merge.
11. **SpaceStore** + `mergeSpaceData` + device-local clocks + leak backstops.
11a. **Private parts** (P8.3; needs 08's `FieldPrivacy` port and 03's
    `loadSpaceBundle` parts): `TrackerStore+Parts`, `enqueueBatch` and
    `addStamped`, the drain's part handling (`drainOrder`, the 501 space
    drop, `decideRefused`, `holdSentPart`, `unholdDroppedPart`, clearing
    `partsAt`/`folderPartsAt`), the load's parts (the `partsDropped`
    filter, the sweeps, the join after the overlay, `partsDecidedAway`),
    then the row writers (`addRow`, `editRow` → `editSplitRow`, `deleteRow`,
    `restoreEntry` → `restoreSplitRow`, `setEntryVisibility`) and
    `deleteTracker`'s parts. Tests: §5.31 and §5.32 (its rows over rows).
11b. **Areas** (P8.4; needs 08's `Areas` and `AreaTemplates`):
    `TrackerStore+Areas` (§1.21, §2.28): the selectors and
    `areaPartsState`, `writeFolderRaw`, `writeArea`, `setAreaMembers`,
    `createFolder`'s split, `createArea`, `seedArea`, `updateFolder`,
    `toggleFolderMember`, `deleteFolder`, `restoreArea`, `dropFromAreas`
    and the three cascades (`deleteTracker`, `deleteChallenge`,
    `leaveChallenge`). Tests: §5.35, and §5.32's area rows.
11c. **Imported workouts** (P8.6; needs 09's `workout` and `route` and
    08's `splitRow` with routes): `TrackerStore+Import` (§1.22, §2.29):
    `routeWriteState`, `heldEntryRkeys`, `importWorkouts`. Tests: §5.36,
    and §5.32's import rows.
12. **Connections** (needs `utils/connection.deriveEntries`, connectionService),
    with P10's given records and `syncLibraryCount` (§5.20; no other
    dependency: 14's library store calls it, not the reverse), and
    **auto-share** (needs metrics, goals, shareLog, shareText, postService;
    P9.3's goal trigger needs 04's `GoalEngine` with `countFromDay` and
    `Dates.stampDay`, §5.15).
13. **NotificationStore** (needs the Supabase notification service), with
    P9.1's `reset()` and its `initialize` dropping another DID's items.
14. **App glue** (§3.9).
14a. **Several accounts** (P9.1; needs 03's `AuthSession` accounts and
    `SignOutCoordinator`, and per-DID tokens for C-128 in
    `LiveStoreServices`): `changesLeft`, `deviceClock(of:)`,
    `forgetAccountOnDevice`, `reset()`'s `persistNow()`,
    `SnapshotCache.json(did:)`/`remove(did:)`, `SpaceStore.forgetCache(of:)`,
    `CelebrationCenter.reset()`, then `StoreSignOut` (§3.10) over them,
    with `AccountChangeHandler` and the app's `AccountChangeHub` (its rows
    join as their modules are built). Tests: §5.37.
14b. **Books and films' store half** (P10; needs 14's `LibraryStore`):
    `StoreSignOut`'s `libraries:` and its two resets (§3.10). Tests: §5.37's
    library rows; the library store's own are 14 §5.4.

---

## 5. Test vectors (XCTest)

All vectors run with `TimeZone(identifier: "Europe/London")` (the check scripts
pin `TZ=Europe/London`; BST until 2026-10-25) and a fixed clock where stated.
Values marked "computed" were produced by running the JS functions in Node.
`ME = "did:plc:me"`, `NS = "app.ethogram"`.

### 5.1 Keys and deterministic rkeys

| Input | Expected |
|---|---|
| `opKey("did:plc:me", "app.ethogram.entry", "abc")` | `did:plc:me::app.ethogram.entry::abc` |
| `opKey(ME, entry, "abc", "at:space/did:plc:me/app.ethogram.personal/self")` | `did:plc:me::at:space/did:plc:me/app.ethogram.personal/self::app.ethogram.entry::abc` |
| `deterministicEntryRkey("at://did:plc:me/app.ethogram.number/run1", "2026-10-18")` | `bqfqltwm5aply` (computed) |
| `deterministicEntryRkey("at://did:plc:me/app.ethogram.number/run1", "2026-10-19")` | `b3ta4rcz5z2cx` (computed) |
| `deterministicEntryRkey("at://did:plc:x/app.ethogram.number/ü", "2028-02-29")` | `3fxk7igiikzfk` (computed; UTF-8 input) |
| `deterministicEntryRkey("at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/r2", "2026-01-01")` | `56oyrna3bxg2z` (computed) |
| `deterministicRkey("did:plc:me\|did:plc:mira")` (follow/block rkey) | `pwa34owuukxuk` (computed) |
| `deterministicRkey("did:plc:me\|at://did:plc:jonas/app.ethogram.challenge/c1")` (participation) | `ard2voyeoiwis` (computed) |
| `deterministicRkey("did:plc:me\|at://did:plc:mira/app.ethogram.entry/e1")` (like) | `wak4pyv6kmmti` (computed) |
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
| 400, 413, 414, 415, 422, 431 | false |
| 401, 402, 403, 404, 405, 409, 410, 421 (any other 4xx) with no name; 404 + `XRPCNotSupported`, or any name a host doesn't give one; any status + `HOST_UNCLEAR` | true: unclear (§2.4) |
| 404 + `RepoNotFound`, `RecordNotFound`, `InvalidRequest`, `InvalidSwap`, …; 401, 403, 405, 409, 410 + any other name | false |
| 401 + code `FRONTEND_SESSION_INVALID` | true |
| 401 + code `OAUTH_SESSION_MISSING` | true |
| 400 + code `VALIDATION_TRANSIENT_ERROR` | true |
| 501 | true (the drain drops a SPACE write answered 501 or `MethodNotImplemented`, §2.4; a public one waits) |
| 403 + code `SCOPE_MISSING` + `base: true` (03 `XRPCError.base`) | true (since 71efad6) |
| 403 + code `SCOPE_MISSING`, no `base` | false |
| 403 + code `SCOPE_PENDING` | false |
| anything while offline | true |

The rows from 501 down were computed at `ddecb23` from the bundled store's
`retryable`, when a bare 403 was still final (Node v22.23.5, online): `{"none":true,"noStatus":true,
"s500":true,"s501":true,"s400":false,"s403":false,"s408":true,"s429":true,
"scopeMissingBase":true,"scopeMissing":false,"scopePending":false,
"session":true}`.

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
7. P8.3: `add([e, p])` (an entry op and its part op) is ONE log line
   `{"puts": [e, p]}`: a replay of a log whose last line is that batch cut
   short holds neither op (a torn trailing line is ignored), and a whole
   one holds both. Never only the part. Assert by truncating the file
   mid-line.
8. P8.3: an op with `since: 1000` and `versions: [{tag: 0, type: put,
   record: {...}, host: true}, {tag: 1000, type: put, record: {...}}]`
   round-trips through the log and compaction byte for byte in its fields;
   an op without them decodes with both `nil` and encodes without the keys.

### 5.4 Journal and `localWritesFor` (computed)

```
tok = beginLoad()            // mark 0
journalWrite(opA)            // key entry::e1, id A, ts 100
journalFlushed(opA)          // a load is active → done = 1
journal                      → [["did:plc:me::app.ethogram.entry::e1", 1]]
localWritesFor(tok, [])      → [["A", queued: false]]     // flushed after this load began: kept
endLoad(tok)                 → journal empty               // floor = writeClock = 1, done 1 <= 1
tok2 = beginLoad(); localWritesFor(tok2, []) → empty
```

Also: an op still queued is returned with `queued: true` even when the journal
copy is older; a journal op with a ts newer than the queued one replaces it,
`queued: true`; `journalFlushed(op, dropped: true)` deletes even during a load.

### 5.5 `overlayLocalWrites` (computed)

Base slices: trackers `t1` (number, cid `c1`, name `Run`, updatedAt 08:00) and
`t2` (list, cid `c2`); entries of `T1 = at://did:plc:me/app.ethogram.number/t1`:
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
entries     → { T1: [["e1", "at://did:plc:me/app.ethogram.entry/e1", null]] }   (old deleted)
folders     → [["f2", "New folder", "at://did:plc:me/app.ethogram.folder/f2"], ["f1", "Remote newer", "f"]]
              (f2 unshifted; f1's flushed op yields to the newer PDS copy)
preferences → { uri: "at://did:plc:me/app.ethogram.preferences/self", cid: "cp", rkey: "self", value: { theme: "light", updatedAt: "…09:30…" } }
```

An entry delete that empties a tracker's list removes the key. A space op
(`space` set) only matches rows whose `spaceOf` equals it. A singleton op with a
space, or with an rkey other than `self`, is ignored. Timer and comment ops are
ignored.

### 5.6 `resolveClock` (computed)

`drop` is the clock whose public record goes, or null (Swift
`ClockResolution.drop: RunningClock?`). No session is among the rows unless a
case says so.

`RUN = at://did:plc:me/app.ethogram.time/t1`, `READ = …/time/t2`,
`SP = at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.time/s1`,
`T(hh:mm) = 2026-10-18Thh:mm:00.000Z`. `rec(t, s)` = a timer record value
`{ tracker: t, startedAt: s }`. Ops: `put(t, s)` record `{ tracker, startedAt }`.

| Case | state.runningTimer | timerRec | timerLocal | epoch | Expected |
|---|---|---|---|---|---|
| A | RUN@10:00 | rec(READ, 09:00) | none | changed | `{ running: RUN@10:00 }` (no drop key) |
| B | RUN@10:00 | `undefined` (read failed) | none | same | `{ running: RUN@10:00 }` |
| C | nil | `null` | none | same | `{ running: null, drop: null }` |
| D | nil | rec(READ, 09:00, category "Deep") | none | same | `{ running: READ@09:00 category "Deep" note null, drop: null }` |
| E | nil | rec(READ, 11:00) | put(RUN, 10:00) queued | same | running RUN@10:00 |
| F | nil | rec(READ, 11:00) | delete (ts 10:30) queued | same | running null |
| G | nil | rec(READ, 11:00) | put(RUN, 10:00) flushed | same | running READ@11:00 (newer other clock) |
| H | nil | rec(READ, 09:00) | put(RUN, 10:00) flushed | same | running RUN@10:00 |
| I | nil | rec(READ, 11:00) | delete ts 10:30 flushed | same | running READ@11:00 |
| J | nil | rec(READ, 10:00) | delete ts 10:30 flushed | same | running null |
| K | nil | rec(SP, 09:00) | none | same | running SP@09:00, `drop: SP@09:00` (it publishes the space's URI) |
| L | SP@10:00 | `null` | none | same | running SP@10:00, `drop: null` |
| M | SP@10:00 | rec(READ, 11:00) | none | same | running READ@11:00, `handoff { running: SP@10:00, endedAt: 11:00 }`, `drop: null` |
| N | SP@10:00 | rec(READ, 09:00) | none | same | running SP@10:00, `handoff { running: READ@09:00, endedAt: 10:00 }`, `drop: READ@09:00` |
| O | SP@10:00 | rec(SP, 10:00) | none | same | running SP@10:00, `drop: SP@10:00` |
| P | nil | rec(RUN, 10:00), its session among the rows | none | same | running null, `drop: RUN@10:00` (C-273) |
| Q | RUN@10:00 | as P | put(RUN, 10:00) flushed | same | running null, `drop: RUN@10:00` |
| R | SP@09:30 | as P | none | same | running SP@09:30, no handoff, `drop: RUN@10:00` |

### 5.7 Leak rule

| Call | Expected |
|---|---|
| `canReference(nil, RUN)` | true |
| `canReference(nil, SP)` | false |
| `canReference("at:space/did:plc:me/app.ethogram.personal/self", SP)` | true |
| `canReference("at:space/did:plc:me/app.ethogram.group/x", SP)` | false |
| `canReference(group x, RUN)` | true |
| `namesSpace({ a: [{ b: SP }] })` | true |
| `namesSpace({ a: RUN })` | false |
| `namesSpace("at:space/did:plc:me/x/y")` | true |
| `inferSpace(entry, { tracker: SP })` | `at:space/did:plc:me/app.ethogram.personal/self` |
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
`n: 1` and `n: 99` (accepted) instead. Only the shape is checked (computed
at `2ac5180`): `("evening", "2026-02-30")`, `("evening", "2026-13-45")`
and `("evening", "0050-01-01")` → rkeys `evening-2026-02-30-1`,
`evening-2026-13-45-1`, `evening-0050-01-01-1`, where
`checkin.js#occurrenceRkey` (Swift `occurrenceRkey(checkinId:date:n:)`,
`Util/RecordKeys.swift`) answers nil; `("evening", "2026-10-18")` → `evening-2026-10-18-1` from both.

### 5.10 Occurrence merge (`check-checkin-flow.mjs`, group "two devices, one occurrence")

`T(k) = at://did:example/app.ethogram.number/<k>`, `E(k) = at://did:example/app.ethogram.entry/<k>`.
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

Fake agent: `listSpaces` returns created spaces of the `spaceType` asked for
(or throws 502 when told to; 403 with no type, or for the personal space
without this account's `spaceDid`); `createSpace` needs `policy.$type` and
returns `{ space: at:space/<ME>/<type>/<skey> }`; `putMembers` throws 400 for a
named DID; `space.putRecord` records descriptor writes. Client capability
`spaces: true`.

- After `initialize`: `supported == true`.
- `createGroupSteps(name "Crew", members [a, b])` with b failing →
  `failed == "members"`, `pending == [b]`; the group IS in `groups`; no label.
- Carry on with the previous result as `resume` (b now succeeds) → `failed ==
  nil`, same uri; `a` added exactly once; label `Crew`; exactly one space.
- `refresh()` → `(answered: true, listed: true)`; with listing failing →
  `(answered: true, listed: false)` (lists kept).
- `nameGroup(uri, name: "  Crew two ")` → true; label `Crew two`.
- The group's policy is `POLICY.member()`: `publicRead` false, `publishPolicy`
  and `publishMembers` true.

From `check-services.mjs`, by the same names (`eachAccountsHost`,
`offOnlyWhenTheHostSaysSo`, `aGroupsName`):

- One account's host serving spaces says nothing of the next one's: ME (yes),
  B (no), ME again, each at a launch → true, false, true. ME signed out with a
  check still out → no `tracker-spaces*` key of ME's after its answer;
  `forgetCache(of: B)` → none at all.
- Spaces are off only when the host says it doesn't know them (501
  `MethodNotImplemented`, 404 `XRPCNotSupported`, 400 `No service configured
  for …`, 400 `Unknown XRPC method: …`) → `unsupported`, `pds`, kept as `v:
  false`. Any other answer (502, none, 400 `Invalid limit`, 403
  `ScopeMissingError`, a 501 page, 415): at first → `unsupported` with no
  reason and nothing kept; after a yes or a no → all as before, `answered:
  false`.
- Two rows ask for a name together → one read; none written → it stands while
  the app is open and is asked again at the next launch, a kept `null` too; a
  read that failed → asked again.

Swift's own (`SpaceStoreTests`):

- Someone else's group: `loadMembers` reads `/spaces/read`, never
  `listMembers`; a list → its members; none published → `[]` with the space in
  `membersUnread`; a 502, or an answer its maker's host was missing from
  (`partial`) → the list there was, `[]` before any, with the space in
  `membersUnread` and `membersFailed`. Your own group's failed read the same.
- A group's name from an answer some host was missing from: a folder's name
  stands; without one nothing is kept, and it is asked again.
- A cache with alpha addresses → `kept(of:)` and `initialize` leave them out,
  and the next listing writes the cache without them.

### 5.13a AtGroupStore (D-34; no web suite drives `groupStore.js`)

Over `Support/GroupBackend.swift` (the server, a group host and the accounts'
hosts in memory, 03 §5.6a); `GroupStoreRig` is one account at it, `AtGroupDeed`
every read and write there is.

- `AtGroupStoreTests`: off, waiting and error, and each way out of them; a kept
  no of the spaces' is not an answer; what is painted and what is kept, key by
  key; `refresh()` with each list missing; let in, and the event; five groups'
  requests at most; `cameToFront()` at 14:59 and 15:00; each read's `closed`,
  `refused` and `error`; a read overtaken by a change is asked again.
- `AtGroupLeavingTests`: every deed, the account switched, signed out or being
  deleted at each of its waits → no state, no toast, nothing kept, no further
  write but an account's own side of a membership (§2.23a), and that not in a
  deletion. A sign-in as a group that comes back to another account says
  nothing.
- `AtGroupMeanwhileTests`: what goes on around a write (C-299): a member's host
  that never answers, another admin at the same moment, what the app doesn't know
  in each record, a picture still going up, details, a role, a request and a rule
  that went.
- `AtGroupActionsTests`: every action's words, a host's own over them,
  `GROUP_SESSION_MISSING`, what each success changes and what it keeps.
- `AtGroupAccountsTests`: a switch, a sign-out, another account forgotten, the
  session ended, an account deleted; a launch with no signal that then gets one.

`NotificationStoreTests`: the groups' rows among the AppView's, the same rows
again changing nothing, another account's gone, no AppView, an invite dated
2090.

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
  `sendComposedPost` and toasts `Shared to Bluesky` (success, 2500); offline,
  or answered 5xx, it waits and goes with the next resync or log that day,
  under the same rkey (`SharingStoreTests`, `scripts/check-sync.mjs`). With
  `preferences.autoShareEnabled == false`, a tracker in a space, a connected
  tracker or an archived tracker → no bump at all.
- `trigger: "record"`: prior max 5, log 6 → fires with event `record`; first
  ever log (prior max 0) → no fire.

**The goal trigger with counting from a start** (P9.3, D-30; §2.12). No
bench runs `maybeAutoShare`: computed with Node 22 from `trackerStore.js`
at `7ad3c23`, bundled with the outbox, toasts and composer hand-off
stubbed and the post's agent faked, `TZ=Europe/London`, en-US, the clock
pinned to `2026-12-17T12:00:00Z`. Each tracker is `number`, `inputMethod:
'value'`, `scale: 0` (D: `time`, `clock`), `share: { enabled: true,
trigger: 'goal' }`; each step is a `logNumber(t, value, date:)` (D:
`addTimeEntry`). "Latches" are `ShareLedger`'s milestone keys for the
tracker after the step. The messages are 06's words (`logShareFigure`,
06 §2.19; `accountabilityPost`, 06 §2.16); the store only passes them
through. 06 §5.17 holds the same four posts (Pages since Dec 1 and since
Dec 5, Steps with no period, Laps since Dec 17), computed.

| Tracker, step | Composer (`firstRun: true`) / post | Latches |
|---|---|---|
| A "Pages": reach `sum` 3, `countFrom: 'start'`, `startDate 2026-12-01T12:00:00.000Z`; log 20 Nov = 5 (before the start) | nothing | none |
| A: log 2 Dec = 1 | nothing | none |
| A: log 3 Dec = 2 | composer: `Hit my goal on Pages since Dec 1: 3 of 3.` | `goal:2026-12-01` |
| A: `markTrackerShared`, log 4 Dec = 1 | nothing | `goal:2026-12-01` |
| A: `updateTracker(goal: startDate 2026-12-05T12:00:00.000Z)` (Start again) | nothing (an edit never shares) | `goal:2026-12-01` |
| A: log 6 Dec = 1 | nothing (1 since 5 Dec) | `goal:2026-12-01` |
| A: log 7 Dec = 2 | posted: `Hit my goal on Pages since Dec 5: 3 of 3.`; toast `Shared to Bluesky` (`success`, 2500) | `goal:2026-12-01`, `goal:2026-12-05` |
| A: log 8 Dec = 1 | nothing | the same two |
| B "Steps": reach `sum` 3, `startDate 2026-12-01T12:00:00.000Z`, `deadline 2026-12-31T12:00:00.000Z`, no `countFrom`; log 20 Nov = 5 | composer: `Hit my goal on Steps: 5 of 3.` (`goalReached` counts every entry) | `goal` |
| B: `startDate` → `2026-12-05T12:00:00.000Z`, then log 6 Dec = 1 | nothing (a start on a goal counting everything never keys the latch) | `goal` |
| C "Laps": reach `sum` 3, `countFrom: 'start'`, no `startDate` (made on 17 Dec); log 16 Dec = 5 | nothing (before `createdAt`'s day) | none |
| C: log 17 Dec = 3 | composer: `Hit my goal on Laps since Dec 17: 3 of 3.` | `goal` (no `startDate`) |
| D "Practice", `time`: reach `sum` 3600, `countFrom: 'start'`, `startDate 2026-12-03T12:00:00.000Z`; session 2 Dec 09:00–09:50Z | nothing | none |
| D: session 3 Dec 09:00–09:30Z | nothing (1800 s since the start) | none |
| D: session 4 Dec 09:00–09:40Z | composer: `Hit my goal on Practice.` | `goal:2026-12-03` |

### 5.16 Entry writers (store integration with a fake `StoreServices`)

1. **Number upsert**: `logNumber(run, 5)` on 2026-10-18 → state entry
   `{ rkey: bqfqltwm5aply-style day rkey, value: { $type entry, tracker,
   trackerKind "number", date "2026-10-18", value 5, visibility "unlisted",
   createdAt now } }`; one put op `did::app.ethogram.entry::<rkey>`.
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
   keeps the clock; after a load that lacks the tracker: clears it. After a
   load that could not read the tracker's collection it is kept as well
   (C-242).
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
   (Re-run at `71efad6`, §5.23 for trackers.) Since P8.3 a refused public
   folder op also sets `folderPartsAt = nil`, and a refused public entry op
   of any substrate `partsAt = nil` (§2.4; the decision itself is §5.31).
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
10. **Singleton read failure**: preferences read throws (a bare 404 too) → the
    held preferences row is kept and `known` unchanged; `RecordNotFound` →
    `preferences == nil`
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

### 5.20 Connected-tracker sync (integration, `ConnectionDiff`; `ConnectedSyncTests`)

Suite: `ConnectedSyncTests` in `Tests/TrackerKitTests/Store/` (00 §4.6):
`syncConnectedTracker` and `syncLibraryCount` over the store with a fake
`StoreServices`, every row of this section. The pure diff's own cases
are `AutoEntryDiffTests` (00 C-9).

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
- History, capped, same derived (the read stopped in an earlier day) → no
  deletes, `changed: 2`.
- Forward, capped, stopped in 10-15 with 10 records there, 10-18: 1 and
  nothing on 10-17 → puts 10-18 only: 10-15 keeps its 2, 10-17 stays.
- Tracker deleted while the source was being read → `{ ok: false }`, no ops.
- Non-number tracker → `{ ok: false }`.

**Books and films' count** (P10, D-31; `syncLibraryCount`, §2.11). No
bench runs the store's half: computed with Node 22 from `trackerStore.js`
at `7ad3c23`, bundled with the outbox and toasts stubbed,
`TZ=Europe/London`, the clock pinned to
`2026-12-17T12:00:00Z`. A Books tracker, `number`, `inputMethod: 'value'`,
`scale: 0`, `connection: { ...libraryConnection('books'), connectedAt:
"2026-12-01T10:00:00.000Z" }` (forward from 1 Dec). Bookhive rows, whole
`{ uri: at://did:plc:me/buzz.bookhive.book/<k>, cid, value }`: `a`
finished `2026-12-03T19:00:00.000Z`; `b` reading (`startedAt`
`2026-12-01T19:00:00.000Z`); `c` finished `2026-11-20T08:00:00.000Z`; `d`
finished `2026-12-03T22:30:00.000Z`. "Puts" are the entry ops queued.

| Call | Result |
|---|---|
| signed out: `networkAccount()`; `syncLibraryCount(any, [])` | `null`; `{ ok: false }` |
| signed in as `did:plc:me`: `networkAccount()` | `{ did: did:plc:me, agent }` (the store's agent) |
| `syncLibraryCount(books, [a, b, c, d])` | `{ ok: true, capped: false, changed: 1 }`; one put: `date 2026-12-03`, `value 2`, `auto: true`, no `backfill`, `createdAt 2026-12-03T12:00:00.000Z` (`c`, before 1 Dec, is not counted forward) |
| the same again | `{ ok: true, capped: false, changed: 0 }` |
| then `[b, c, d]` (`a` gone) | `changed: 1`; the 3 Dec put now `value 1` |
| the same rows' values (`[a, b, c, d].map(value)`) on a fresh Books tracker | as the whole rows: `changed: 1`, 3 Dec `value 2` |
| `[null, { value: <a book finished 5 Dec> } (no uri), a]` on a fresh one | `changed: 1`, 3 Dec `value 1` (the null dropped; the item with no `uri` is read as a value, has no `status` of its own and counts nothing) |
| a Books tracker with `backfilledAt "2026-12-02T10:00:00.000Z"` (history), `[a, b, c, d]`, `capped: true` | `{ ok: true, capped: true, changed: 2 }`: 20 Nov `value 1`, `backfill: true`, `createdAt 2026-11-20T12:00:00.000Z`; 3 Dec `value 2` |
| then `[a, b]`, `capped: true` | `changed: 1` (3 Dec → 1; 20 Nov kept: a capped history sync only adds) |
| then `[a, b]`, `capped: false` | `changed: 1`: 20 Nov deleted; the entries are `[3 Dec, 1]` |
| an archived Books tracker; `records: nil`; records a JSON object, not an array (JS only: Swift's `[JSONValue]?` can't carry one) | `{ ok: false }`, nothing read or queued |
| a tracker the store doesn't hold (passed whole) | `{ ok: false }` |
| a `list` tracker carrying the same connection | `{ ok: false }` (not connectable) |
| two calls for one tracker, the second made while the first is suspended (the JS's first suspension is the rkey hash) | the first `{ ok: true, capped: false, changed: 1 }`, the second `{ ok: false }` (`_syncing`). In Swift the rkey and the enqueue are synchronous (§3.3, §3.4), so a sync given its records has no suspension of its own: there the second call comes after the first returns and answers as the row "the same again", and `_syncing` guards a sync that reads its source. What is given while one reads is counted after it (§2.11; `SharedSourceTests`, with one read for several trackers and a save over records grown old) |

`check-library.mjs` L345 ("the count after a read: record values, never
whole rows"; it pins `America/Los_Angeles`; the same under London):
`deriveEntries` over the values of `[{ finished 2026-10-07T19:00:00.000Z },
{ reading }]` with `libraryConnection('books')` at scale 0 →
`[{ date: "2026-10-07", value: 1 }]`; over the whole rows → `[]` (which
is why the store maps the rows to their values: whole rows would take
every counted day away).

### 5.21 Snapshot

- Decode `buildFixture().snapshot` (export it from `scripts/preview/fixture.mjs`
  as JSON once, as a test resource) into `StoreSnapshot`; `initialize` paints
  `status ready` with the fixture's trackers, `loadedAt == nil`.
- A snapshot with `trackers: []` paints `ready` (not `loading`).
- `known: ["preferences", "bogus"]` restores `[.preferences]`.
- `recount: ["at://…"]` restores the trackers to count again; none, `null`, a
  number or `[3, null]` restores none.
- Re-encoding the painted state produces the same keys as `persist()`
  (since P8.3 `entryParts` and `folderParts` among them, never `partsAt`;
  §5.31 world P "snapshot" and "cold start").

### 5.22 Small stores

- Toast ids 1, 2, 3…; `push(ttl: nil)` stays; dismiss marks it leaving,
  then removes it.
- Toast leaving (PR #167; computed at `ddecb23` by driving the real
  `toastStore.js`, fake timers): `leaveInterval == 160 ms`. `a = push("a")`,
  `b = push("b", action: Undo)` → ids `[1, 2]`. `dismiss(a)` → `[1 leaving,
  2]`, `isShowing(a) == false`, `isShowing(b) == true`. `dismiss(a)` again,
  or `dismiss(999)` → the same array (`===` in the JS; no change published
  in Swift). 120 ms after the dismiss → still `[1 leaving, 2]`; 200 ms after
  → `[2]`. A 40 ms toast (`c`) 60 ms after its push → `[2, 3 leaving]`,
  `isShowing(c) == false`; gone 180 ms after that. The next id after three
  pushes is 4.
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
- Library (P10): `LibraryStoreTests` is 14's (14 §5.4); the count it
  hands this store is §5.20's, and its resets §5.37's.

The four groups below were computed at `71efad6` by driving the real
`trackerStore.js`, bundled with esbuild exactly as
`scripts/check-shell.mjs#bundleStore` does (its outbox and toast stubs: the
outbox in memory, toasts recorded with their ids, `toastShowing` true while a
toast is in the list), against an in-memory fake agent whose every read
answers empty unless a case says otherwise, `navigator.onLine = true`,
`TZ=Europe/London`. `T1`, `T2`, … are the fresh tracker URIs
(`at://did:plc:me/app.ethogram.number/<TID>`; `T3` is a list tracker).
"Toasts" lists the messages up at that moment, all `error`.

### 5.23 Refused writes (`refused`, `wasRefused`, `claimRefused`) (computed)

Signed in as ME; puts answer `400` unless a step says otherwise.

| Step | Expected |
|---|---|
| 1. `createTracker(.number, name "Run")`; flush | `refused == [T1]`; `wasRefused(T1)` true, `wasRefused(nil)` false; toasts `[A change couldn’t be saved and was reverted.]`; after the reload `trackers == []` |
| 2. `claimRefused(T1)` | `true`; toasts `[]` (it counted only T1) |
| 3. `claimRefused(T1)` again; `claimRefused(at://did:plc:me/app.ethogram.number/nope)` | `true`, toasts `[]`; `false` |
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
| (new session) a retry in flight, then `reset()` | `idle` | false | nil | nil | nil |
| the reset-dropped retry lands | `idle` | false | nil | nil | nil |

### 5.25 No account (computed; check-shell "trackerStore · signed out, every mutation refuses (P6.19)")

`reset()` with no `initialize`; each call against the state just before it.
Every call leaves the state object identical, nothing reaches the outbox,
nothing is toasted, and `status` stays `idle`.

| Call | Returns |
|---|---|
| `logNumber(run, 5)`, `stepCounter(run, 1)`, `tapToggle(run, [])`, `addListEntry(garden, text: "Planted garlic")`, `toggleMilestone(reno, "m1")`, `addMilestone(reno, "Tile")`, `likeSubject(…)`, `saveProfile(displayName)` | `{ ok: false }` |
| `startClock(reading)`, `stopClock()`, `createTracker(.number, …)`, `copyTracker(.number, …)`, `postComment(…)`, `joinChallenge(…)`, `createWidget(…)`, `updateWidget(…)`, `createCheckin(name: "Evening")`, `startOccurrence("evening")` | `nil` |
| `seedOnboarding([water])`, `clearDay(run)` | `[]` |
| `updateTracker(run, name)`, `followUser("did:plc:mira")`, `savePreferences(theme)` | nothing (`Void`) |
| `recordReferral("did:plc:mira")` | `{ ok: false, reason: .signedOut }` |
| `setAreaMembers(body, [])`, `toggleFolderMember(body, x)` (P8.4) | `{ ok: false, refused: [] }` |
| `createArea(name: "X")`, `restoreArea({ folder: body, part: nil })` | `nil` |
| `seedArea(name: "X", draft: [])` | `{ folder: nil, created: [] }` |
| `updateFolder(body, name)`, `deleteFolder(body)`, `setUnits(.imperial)` | nothing (`nil` / `Void`) |
| `importWorkouts(running, [one workout])` (P8.6) | `{ ok: false, written: [], skipped: [], routes: .notKept }` |

Signed out with the spaces said unsupported, the selectors read:
`routeWriteState(running)` (no `routes`) `nil`; `heldEntryRkeys` `[:]`;
`areaGate(for: body)` `.unavailable`; `areaPartsState` `{ partSpace: nil,
read: false, reachable: false, privateRead: false }` (computed at
`ddecb23`, the bundled store).

check-shell asserts the same for all 67 calls of its list (§1.19; 62 at
`71efad6`, plus `setAreaMembers`, `createArea`, `seedArea`, `restoreArea`
and `setUnits`), including every logging path, the clock, games, the social
graph, folders, dashboards, challenges and the singletons;
`toggleFolderMember` and `importWorkouts` are not in its list, and the rows
above for them come from the bundled store.

### 5.26 Early preferences (computed)

`P` = `{ uri at://did:plc:me/app.ethogram.preferences/self, cid "cp",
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

### 5.27 `DrainOrder` (computed; `DrainOrderTests`)

Computed at `ddecb23` from the bundled store ("How the new vectors were
computed" in the 2026-12-16 update log). `ME = did:plc:me`, `PERS =
at:space/did:plc:me/app.ethogram.personal/self`, `RIDE =
at://did:plc:me/app.ethogram.dataset/ride`; collections are written
without the `app.ethogram.` prefix; every op is a put unless said.

The pass's raw order (by `ts`): `entryPart q1` (ts 1000, space PERS,
record `{ entry: at://ME/…entry/q1, tracker: RIDE, fields: [] }`),
`folderPart home` (1001, PERS), `entry q1` (1002, `{ tracker: RIDE }`),
`dataset ride` (1003), `folder home` (1004), `entry q2` (1005).

| Test | Expected |
|---|---|
| `drainOrder(raw)` | `entry q1`, `dataset ride`, `entryPart q1`, `folder home`, `folderPart home`, `entry q2` |
| `partFollows(entryPart q1)` | `["did:plc:me::app.ethogram.entry::q1", "did:plc:me::app.ethogram.dataset::ride"]` (its entry, then its tracker) |
| `partFollows(folderPart home)` | `["did:plc:me::app.ethogram.folder::home"]` |
| `partFollows(delete entryPart q1)` (no record) | `["did:plc:me::app.ethogram.entry::q1"]` |
| `partFollows(entry q1)` | `[]` (not a part op) |
| `partFollows(entryPart c)` whose record names `at://did:plc:other/…dataset/x` | `["did:plc:me::app.ethogram.entry::c"]` (a tracker in another repo is not followed) |
| `drainOrder([entryPart q1, entry q2])` | unchanged: a part with nothing of its own queued keeps its place |
| `drainOrder([entryPart a (ts 10), entryPart b (11), dataset ride (12), entry a (13)])`, both parts naming RIDE | `dataset ride`, `entryPart b`, `entry a`, `entryPart a` (each part right after the last write it follows; two parts waiting on one op keep their order) |

### 5.28 `PartVersions` (computed; `PartVersionsTests`)

`P(n)` = `{ $type: app.ethogram.entryPart, fields: [{ key: "hr", value: n }] }`.
A version is written `tag type record [host]`. The status function of the
`partDecision` rows is: tag 0 → `known`; the tags listed → as listed;
any other → `unsure`. `since` = 5 and `collection` = entryPart unless said.

| `partDecision` versions | Expected |
|---|---|
| `0 put P(150) host`, `5 put P(160)` | `nil` (the refused write's own version goes; the host's part stays as it is) |
| `0 delete host`, `5 put P(160)` | `nil` (a new row: the host has no part, and none is written) |
| `0 delete host`, `3 put P(177)` (3 known), `5 put P(188)` | `.put(P(177))` (as it rode with the write that landed) |
| `0 put P(150) host`, `3 put P(199)`, `5 delete` | `.put(P(199))` (a write whose answer never came may have landed: its put is kept) |
| `0 put {fields [hr 150, wt 70]} host`, `3 put P(160)`, `5 delete` | `.put({ $type: entryPart, fields: [{hr, 160}, {wt, 70}] })` (merged column by column over the host's) |
| `0 put P(150) host`, `3 put P(160)` (3 refused), `5 put P(170)` | `nil` |
| collection folderPart: `0 put {members [a]}` (not host), `5 put {members [b]}` | `.put({ $type: folderPart, members: ["a"] })` (a part written alone is sent) |
| `0 put P(150) host`, `3 put P(150)` | `nil` (the merge equals the host's part) |
| `0 put P(150) host`, `3 delete` | `nil` (an unsure delete is skipped) |
| `3 put P(160)` alone | `.put(P(160))` (no known version) |
| `[]` | `nil` |

| `mergePart` | Expected |
|---|---|
| entryPart, older `{ fields [hr 150, wt 70], route { polyline "abc" }, createdAt "T0" }`, newer `{ fields [hr 160], createdAt "T0", updatedAt "T1" }` | `{ fields [hr 160, wt 70], route { polyline "abc" }, createdAt "T0", updatedAt "T1" }` (newer's columns first, then older's it doesn't name; a route newer doesn't carry is kept) |
| folderPart, older `{ members [a, b, c], createdAt "T0" }`, newer `{ members [c, d], createdAt "T0", updatedAt "T1" }` | `{ members [c, d, a, b], createdAt "T0", updatedAt "T1" }` |
| newer `nil` | older |
| entryPart, older `{ fields [], route { polyline "abc" } }`, newer `{ fields [], route: null }` | `{ fields [], route: null }` (an explicit null stays) |

`pruneVersions`, parent key `did:plc:me::app.ethogram.entry::h`,
`refusedSince` ∋ `…entry::h#7`: input `0 put P(150) host`, `7 put P(160)`,
`8 put P(170)`, `8 put P(171)`, `9 delete` → `0 put P(150) host`, `8 put
P(171)`, `9 delete` (the version is kept whole, its `host` flag with
it). Then `landed` ∋ `…entry::h#8`, the same input →
`8 put P(171)`, `9 delete`.

### 5.29 `WriteLedger` stamping (computed; `WriteLedgerTests`)

One rkey `r1`. `e(id, ts)` = put entry r1; `p(id, ts, type, record,
start)` = an entryPart r1 op in PERS. `queued` is the outbox after the
previous steps (the JS test keeps one map that `stampOps` updates).

| Step | Stamp | Expected |
|---|---|---|
| 1 | `[e1 ts 1000, p1 ts 1001 put P(160) start .hostHas(P(150))]`, nothing queued | `e1.since 1000`; `p1.versions`: `0 put P(150) host`, `1000 put P(160)` |
| 2 | `[e2 ts 1000, p2 ts 1001 put P(170) start .hostHas(P(160))]` | `e2.since 1000` (carried: e1 queued here, never taken); `p2.versions`: `0 put P(150) host`, `1000 put P(170)` (the start ignored: a part op is queued; tag 1000 kept once, newest) |
| 3 | `ledger.sent[entry key] = "e2"`; `[e3 ts 1000, p3 ts 1001 delete start .hostHas(P(170))]` | `e3.since 1001` (own: strictly after `lastSince`); `p3.versions`: `0 put P(150) host`, `1000 put P(170)`, `1001 delete` |
| 4 | `ledger.landed` ∋ `…entry::r1#1000`; `[e4 ts 1002, p4 ts 1003 put P(180) start .hostHasNone]` | `e4.since 1001` (carried from e3); `p4.versions`: `1000 put P(170)`, `1001 put P(180)` (pruned before the newest known) |
| 5 | queued holds entry r2 (id `old`, ts 500, since 400, NOT queued here); `[e5 ts 2000 on r2]` | `e5.since 2000` |
| 6 | nothing queued; a folderPart op `fp1` alone, record `{ members [x] }`, start `.hostHas({ members [] })` | `fp1.versions`: `0 put {members [x]}` (not host: written alone) |

Also: `versionsOf({ type put, record P(150), ts 900 })` → `900 put`;
`versionsOf({ type delete, since 850, ts 900 })` → `850 delete`;
`hostVersion(nil)` → `{ tag 0, type delete, host true }`;
`mayHaveLanded` of an op whose id is not in `queuedHere` → true, of `e4`
(queued here, not ambiguous) → false.

### 5.30 `refusedPartOp` (computed; `WriteLedgerTests`)

`live(rkey, type, record, versions)` = the entryPart op of that rkey in
PERS (id `live-<rkey>`, ts 5); the refused op is a put of entry `<rkey>`
with the id and `since` given (`ts` = `since`).

| Case | Ledger | Live versions | Refused op | Expected |
|---|---|---|---|---|
| A new row refused | `queuedHere` ∋ eA | `0 delete host`, `1000 put P(160)` | eA, since 1000 | `.dropLive` |
| B edit refused, host 150 | `queuedHere` ∋ eB | `0 put P(150) host`, `1000 put P(160)` | eB, 1000 | `.dropLive` |
| C landed then refused | `queuedHere` ∋ eC, `landed` ∋ `…entry::c#1000` | live delete: `1000 put P(150)`, `1001 delete` | eC, 1001 | `.replace`: a put of `P(150)`, versions `0 put P(150)` (not host), a new id |
| D may have landed | (eD not queued here) | `0 put P(150) host`, `1000 put P(160)` | `notHere`, 1000 | `.leave` |
| E ambiguous | `queuedHere` and `ambiguous` ∋ eE | as D | eE, 1000 | `.leave` |
| F older part only | `queuedHere` ∋ eF | live put P(165): `0 put P(165)` | eF, 2000 | `.leave` |
| G older delete | `queuedHere` ∋ eG | live delete: `0 put P(165) host`, `900 delete` | eG, 1000 | `.dropLive` (the host's part stays) |

### 5.31 Private parts in the store (`check-spaces.mjs`; `PartsStoreTests`)

Integration tests over a fake `StoreServices` that holds a public repo and
the personal space, as `check-spaces.mjs`'s worlds do. Each row is a
`check` of that script (passing at `ddecb23`: 357 passed, 0 failed);
the Swift test asserts the same values. `SpaceStore` is ready: `{ status
ready, supported true, reason nil, personal PERS, groups [] }` unless
said.

**World P** ("a load joins each part to its entry by rkey", "writing a
row splits it", "deleting a tracker deletes its parts", "where the part
can’t be written"). Ride (`RIDE`): columns `km` Distance, `hr` Heart rate
(private), `kcal` Calories (unlisted); Lift: `reps`. Host entries: r1
`{km 100, kcal 300}`, r2 `{km 50}`, r3 `{km 70, hr 120}` (written before
Heart rate turned private), l1 (Lift) `{reps 5}`. Parts in PERS: r1 `{hr
150}`, r9 `{hr 99}` (an orphan). A space tracker `secret` in PERS.

| Test | Expected (JS) |
|---|---|
| load: r1 joined | `value.fields` `[km 100, hr 150, kcal 300]`; `part.entryFields` `[km 100, kcal 300]`; `part.space` PERS, `part.rkey` r1 |
| load: no part | r2 and l1 have no `part` |
| load: the orphan | r9 is no row; `entryParts` rkeys `[r1, r9]`; nothing swept |
| load: read whole | `partsAt` set |
| snapshot | `entryParts` `[r1, r9]`; r1's row in `entriesByTracker` reads `[km, hr, kcal]`; no `partsAt` key |
| a failed part read | the parts `[r1, r9]` and the join held; `partsAt` unchanged; the load lands (`loadedAt` moves) |
| cold start | joined rows `[km, hr, kcal]`, 2 parts, `partsAt` nil |
| `addRow(ride, [km 120, hr 160, kcal 410])` | queued: put entry (no space) with fields `[km, kcal]`, then put entryPart, same rkey, space PERS, record `{ $type: entryPart, entry: at://ME/…entry/<rkey>, tracker: RIDE, fields: [{hr, 160}], createdAt: <the entry's> }`; two ops; sent in that order; returns `{ ok, rkey }` only; the row kept is joined `[km, hr, kcal]` |
| a form with no private column (Lift) | one op, record keys `$type tracker trackerKind date fields visibility createdAt`, the row `{ rkey, value }` only |
| note-only edit of r1 | one op: fields `[km, kcal]`, note "Windy"; the row still `[km, hr, kcal]` |
| changed private value (hr 155) | entry `[km, kcal]`, then put entryPart PERS `[hr 155]`, `createdAt` T0 kept, `updatedAt` set |
| private values unchanged | entry only |
| a copy of the row without its `part` key | entry only, `[km, kcal]` |
| no private value left | put entry, delete entryPart PERS; the row has no `part`; not in `entryParts` |
| a row gaining a private value | entry `[km]`, put entryPart `[hr 140]` with no `updatedAt` |
| r3 (written before private) edited | entry `[km]`, part `[hr 121]` |
| `setEntryVisibility(r1, "unlisted")` | one op: `[km, kcal]`, visibility unlisted; the row still whole, visibility unlisted |
| `deleteRow(r1)` | delete entry, delete entryPart PERS |
| `restoreEntry` | put entry `[km, kcal]` (visibility unlisted), then put entryPart PERS `[hr 160]`; the row whole again |
| a part put outside the personal space | only the entry queued; said `A change that would have made private space data public wasn’t saved.` |
| a tracker in a space | one entry op in PERS with `[hr]` |
| the drain meets a part op with no space | nothing sent, nothing left, the leak words said |
| `deleteTracker(ride)` | part deletes r1 and r9 in PERS (the orphan too), entry deletes r1 r2 r3; no `entryParts` row names RIDE after |
| parts not read (`partsAt` nil) | nothing joined; an edit queues the entry alone `[km]`; a delete queues the entry delete alone; its Undo the entry put alone, and a whole load joins the host's part (hr 140) |
| parts not read, typed hr over a public value | entry `[km 72, hr 120]` as stored; said `Heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet.` |
| spaces off | no part space; `addRow` queues the entry `[km, kcal]` only; said `Heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.`; with only a private value `{ ok: false }`, nothing queued |
| someone else's personal space | never a destination (`privatePartSpace` nil) |

**World Q** (the second world's groups). Outcomes:

| Group / test | Expected (JS) |
|---|---|
| sweep: a partial load, or a failed part read | no part delete |
| sweep: a whole load | g1 (its tracker gone) left out, nothing deleted, held `[r1, r2, r9]` with g1 still on the host; the next whole load: delete g1 in PERS, never r9; held and host parts `[r1, r2, r9]` |
| sweep: made elsewhere while this one read | a part and an area's part read before their form and folder are there: left out, nothing deleted; the next load joins both |
| queued after its entry | the part op's `ts` > the entry's; sent entry, then part; an edit or a visibility flip keeping the private values leaves the part op as it was (older); sent entry then part, the host's part still hr 142 |
| an edit that can't keep a typed private value | unread: the loading words, entry `[km 9, hr 120]`; a held value sent back as it was, or a locked input left out: nothing said; spaces off: the unavailable words, only `put entry r2`, `[km 13]`; parts read: the part takes `[hr 171]`, nothing said |
| `projectMilestoneStatus` | unread: `done false, indeterminate true, held loading`, `partsState { read false, reachable true }`; spaces off: `held unavailable`, `{ read false, reachable false }`; read: not indeterminate, no `held`, `goalStatus.current` 145.5; `partsState` is the same value until it changes |
| a part read that keeps failing | after four loads whose parts failed, one failed space tracker read still holds the tracker; `loadedAt` doesn't move |
| a refused write changes nothing | spaces off, an edit from a stale joined copy whose public fields held hr: the leak words, `{ ok: false }`, nothing queued, the row and snapshot as they were; `setEntryVisibility` the same; a stale bare copy: `{ ok: true }`, entry `[km 72]`, no leak words |
| a check-in's revert (`deleteRow`, then `restoreEntry`) | the fields before the edit, no `part`; queued `put entry r5`, `delete entryPart r5 PERS`; to a version whose hr was public after an edit moved it: the leak words, entry `[km 75]`, part `[hr 120]`, the row's part `[hr 120]` with `entryFields [km 75]`, hr in no public write |

**World SW** (every group below and §5.32). Ride: `km` Distance, `hr`
Heart rate (private); "with Weight" adds `wt` Weight (private). Cycling
(`cyc`): a ride workout with routes in A private space. Host entries r1
`{km 10}` (2026-10-01), r2 `{km 12}` (2026-10-02), c1 (Cycling); parts in
PERS: r1 `{hr 150}`, r2 `{hr 160}`, c1 a route only (`fields: []`). The
fake PDS can fail a public write by collection (502 retried, 400 refused
for good), fail every space write (502), run code while a put is in
flight (`onPut`), after the host applied it (`afterPut`, which may throw:
an answer lost), or while a space put is in flight, fail the part reads,
and hide entries from `listRecords`. In the outcomes: "sent" is every
write the fake PDS applied for that rkey during the pass under test (public
and space, `[kind, collection]`, in order); "host" the host's part fields
(nil when it has none); "hr" the store's row's Heart rate; "joined" whether
that row carries `part`; "left" the outbox after (a count, or the
collections left). A refusal case drains with the entry write answered 400,
then reloads, then reads the outcome. `kept150` = `{ sent [], host [hr
150], hr 150, joined true, left 0 }`.

| Group / test | Expected (JS) |
|---|---|
| no sweep: an entry not listed yet | nothing asked or written; part on the host and held, not joined |
| no sweep: entries gone on the host | `{ asked [], writes [], onHost [true, true], held [true, true], rows [false, false], partsAt true }`; the same after more loads, in the next session and on a cold sign-in |
| …the entry back (another device's Undo) | joined, hr 160 |
| a row deleted with the parts unread | `{ partsAt nil, joined false }`, then no part delete, the part on the host; its Undo: joined, hr 150 |
| `deleteRow` of a row whose part isn't held | queued `[delete entry r7]` only; host part `[hr 171]`; Undo `[put entry r7]`; a whole load: joined, hr 171 |
| a part held only in the parts list | `{ joined false, held true, fields [km] }`; delete entry r2 and entryPart r2 PERS; Undo puts both; joined hr 160 |
| the drain: a note-only edit | the part op as it was, older than the entry's |
| …the entry's put keeps failing | `{ sent [], tried true, left [entry, entryPart], onHost false }` |
| …then it lands | sent `put entry`, `put entryPart`; host hr 177, note "Windy", left 0 |
| ops queued in any order | as §5.27's `drainOrder(raw)` |
| an area's part while its folder's put fails, then lands | `{ sent [], left [folder, folderPart] }`, then `{ sent [folder home, folderPart home], left 0 }` |
| never half: a new row's entry put refused | `{ sent [], left 0, onHost [false, false], row false, held false }` |
| …an edit refused | `{ sent [], left 0, host [hr 150], hr 150 }` |
| …a delete refused | `{ sent [], left 0, onHost [true, true], joined true, hr 150 }` |
| …a part op queued before the refused entry put | `{ sent [put entryPart], host [hr 165] }` |
| …a refused folder put | `{ sent [], left 0, onHost false }` |
| …a part DELETE queued before the refused entry put | `{ sent [], left 0, host [hr 165] }` |
| write by write: two edits offline | `{ part delete, sameOp true, older true, since true }`; refused: `kept150`; the same through a 502, an edit, then a 400: `kept150` |
| …a part put riding with a 502'd write, the next edit refused | `{ sent [put entryPart], host [hr 199], hr 199, joined true, left 0 }` |
| …a new row's entry landed, its part retried | `{ entry true, part false, left [entryPart] }`; an edit coalescing into it, refused: `{ sent [put entryPart], host [hr 177], hr 177, joined true, left 0 }` |
| …the edit made while the entry put is in flight | `{ entry [km 43], part nil, left [entry, entryPart] }`; refused: as the row above |
| …superseded (edited again while the refused put is in flight) | that pass `{ sent [], left [entry, entryPart], host [hr 150] }`; the newer refused: `kept150`; or it lands: `{ sent [put entry, delete entryPart], host nil, hr 150, joined false, left 0, entry [km 10, hr 150], note "two" }` |
| …a sign-out inside the refusal, before its parts are decided | for both follow-ups: `{ left [entry, entryPart], host [hr 150], sent [] }`; signed in, refused again: `kept150` with entry `[km 10]`; or the entry put lands: `{ sent [put entry, delete entryPart], host nil, hr 150, joined false, left 0, entry [km 10, hr 150] }` |
| …a sign-out while the parts are dropped | `{ order [part, entry], left [], host [hr 150] }`; signed in: `kept150` |
| …an import with the parts unread, its entry gone, its part on the host | `{ partsAt nil, held false, row false }`; queued `[put entry]` only; once read: `{ host [hr 152], entry true, joined true, hr 152 }` (the import's own rows: §5.36) |

### 5.32 The probes that once lost a value (`check-spaces.mjs`; `PartsRefusalTests`)

Each is named as in `check-spaces.mjs` and was a lost private value before
its fix; each now keeps it. World SW (§5.31). `v150` = `{ host 150, row
150, joined true }`: the host holds Heart rate 150 (in its entry's fields
or its part's, whichever has the column), the store's row reads 150, and
the row carries `part`; `wt70` the same for Weight 70. A
"relaunch" is `reset` and `initialize` offline with the outbox file and
the snapshot kept (a new `WriteLedger`, as a reloaded page has new module
state).

| Swift test | Steps | Expected (JS) |
|---|---|---|
| `versionsLanded` | a new row offline; spaces fail (503); its entry lands, its part's put retried | `{ landed true, partOnHost false, left [entryPart] }` |
| `deleteOverPut` | then Heart rate turned Public and the row edited | the part op a delete, versions `[put (not host), delete (not host)]` (the host's none pruned: the write it rode with landed) |
| `b1Vis` | that edit refused | `v150` |
| `b1Clear` | the edit clears Heart rate instead, refused | `v150` |
| `b1Wt` | with Weight; Heart rate turned Public (a smaller put over the put), refused | `{ hr v150, wt wt70 }` |
| `cDel` | the row deleted, its entry's delete refused | `v150` and the entry on the host |
| `cChain3` | edit 2 (hr 160) lands with the part still failing (`{ note "two", partOnHost false }`); edit 3 (a delete) refused | `{ host 160, row 160, joined true }` |
| `cRelogin` | signed out and in between, the edit refused | `v150` |
| `cImport` | an imported workout's entry landed, its part failing (`{ landed true, partOnHost false, left [entryPart] }`); the same file again (a delete) refused | `{ host 139, row 139, joined true }` (runs once 11c's import is ported) |
| `b2Two` | with Weight; the edit made while the first part put is in flight, refused | `{ hr v150, wt wt70 }` |
| `b5Refuse2` | refused while a newer edit waits, then that one refused | `{ hr v150, wt wt70, partSent false }` |
| `b3Direct` | a pass started inside the edit's enqueue, the edit refused | `v150` (in Swift the pass cannot start inside: assert the same outcome with the pass run right after) |
| `v8` | a pass snapshotting the moment the entry op is in the outbox | that pass `{ left [], partOnHost true }`; refused: `v150` |
| `v9Note` | an entry put that landed with its answer lost (502): `{ landed true, partOnHost false, left [entry, entryPart] }`; a note edited and refused | `v150` |
| `kLost` | a new row's entry put landed with its answer lost | `{ landed true, partOnHost false, left [entry, entryPart] }` (also as the start of `k2Add`) |
| `k1Note` | relaunched offline, the note edited | the edit starts its own `since` (true); refused: `v150` |
| `k1Hr` | relaunched, Heart rate edited to 160, refused | `v150` |
| `k1bChecking`, `k1bNoAnswer` | relaunched while the spaces are still checked, or with no answer | `v150` each |
| `k2Add` | the same op sent again and refused, no edit between | `v150` |
| `k2Relaunch` | the retry refused from a launch that didn't queue it | `v150` |
| `k2Flip` | Heart rate Public in the entry (`{ entry [km 10, hr 150], partOnHost false }`), turned Private, a note edit moving it into the part, its entry put landed with the answer lost (`{ entry [km 10], note "moved", partOnHost false, left [entry, entryPart] }`); the retry refused | `v150` |
| `k2Import` | three workouts in one batch: the first's entry landed, the second's landed with its answer lost, no part sent (`[[true, false], [true, false], [false, false]]`); the retry refused | each `{ entry true, host 140/141/142, row the same, joined true }` (11c's import) |
| `k3Lost` | an area Body (Run public, Resting pulse in PERS): its folder put landed with the answer lost | `{ folder [Run], partOnHost false, left [folder, folderPart] }` (11b's area writers) |
| `k2Area` | the folder put's retry refused | `{ name Body, folder [Run], part [Run, Resting pulse], order [Run, Resting pulse] }` |
| `k1Area` | relaunched offline, the area renamed, the rename refused | as `k2Area` |
| `kSignOutLost` | a sign-out while a new row's entry put is out (it lands, its 502 after) | `{ landed true, partOnHost false, left [entry, entryPart] }` |
| `kSignOut` | signed in again in the same session, a note edited and refused | `v150` |
| `snapshotInside` | a pass started while an edit is being written | sends nothing until the write is done: `{ sent [] }` (Swift: by construction) |
| `snapshotLock` | so it reads the two edits as one op; refused | `{ sent [], host [hr 150], hr 150, joined true, left 0, entry [km 10], note nil }` |
| `r1Delete`, `r1Clear` | with Weight; a row's delete, or an edit clearing its private values, refused, the reload's part read failing | after: `{ partsAt nil, row true, joined false }`; Heart rate then typed: `{ hr v150, wt wt70 }` |
| `r2` | an area's delete refused, the reload's part read failing; Sleep then added | after: `{ back true, gate loading }`; then `{ name Body, folder [Run, Walk], part [Run, Resting pulse, Walk], order the same, partOnHost true }` (11b) |
| `r3` | a new row's entry put refused, its part op dropped (mid-pass `{ joined true, left [] }`); its note edited before the reload | `{ note "windy", hr v150, wt wt70 }` |
| `r4Checking`, `r4NoAnswer` | Heart rate cleared offline, relaunched (spaces checked, or no answer), the clear refused | the row reads 150; deleted and undone: `{ hr v150, wt wt70 }` |
| `r5Note`, `r5Flip`, `r5Relaunch` | Heart rate edited, Weight turned Public and the row edited (queued: entry `[km, wt]`, part `[hr]`); that entry put refused, the reload's part read failing | after: `{ partsAt nil, joined false, keys [km] }`; then a note edited (or Weight private again; or, relaunched, Heart rate typed): `{ note "windy", hr v150, wt wt70 }` |
| `r6` | the R5 refusal while a load is in flight (its reads back before the decision, holding hr 160) | it lands `{ during [hr], partsAt nil, joined false, keys [km] }`; a note edited: `{ note "windy", hr v150, wt wt70 }` |
| `u1Checking`, `u1NoAnswer` | signed out and in, spaces checked or no answer | Body's gate `unavailable`; Body deleted, then a whole load: `{ folder false, partOnHost true }` (not swept); Undo: as `r2`'s end (11b) |
| `u2Relaunch`, `u2Signin`, `u2Later` | Body deleted with the spaces checked (no part delete), the delete failing; a whole load | queued `[delete folder]` only; the delete refused for good: as `r2`'s end (11b) |

The area rows (`k3Lost`, `k2Area`, `k1Area`, `r2`, `u1*`, `u2*`) and the
import rows (`cImport`, `k2Import`) exercise the drain and load paths of
this part through the area writers (§2.28, step 11b) and the import (§2.29,
step 11c); port each with its writers.

### 5.33 Trackers: units, workouts and routes in create, copy, update and the clone (`check-you.mjs`, `check-tracker-models.mjs`; `TrackerWritesTests`)

The store bundled with esbuild against an empty fake PDS, ME signed in;
"sent" is the outbox op's record. Asserted at `ddecb23` by check-you's
"store · …" steps (62 passed) and check-tracker-models' "workouts · the
store keeps a workout a workout (D-28)" and "routes · the store keeps
routes only on a workout (D-28)" groups (1633 passed).

| Call | Expected |
|---|---|
| `createTracker(.number, { name: Run, inputMethod: value, dimension: distance, unit: km, scale: 2, unitOverride: yd, entry: { max: 50000000 } })` | sent `[dimension, unit, scale, unitOverride] == [distance, m, 3, yd]` (the base unit and scale; the owner's pin kept) |
| `createTracker(.number, { name: Cups, inputMethod: counter, unit: cups, dimension: volume })` | no `dimension` key |
| `createTracker(.number, { name: Water, inputMethod: value, unit: glasses, scale: 0 })` | sent keys (sorted) `[$type, createdAt, inputMethod, name, scale, unit, updatedAt, visibility]` |
| `logNumber(run, 60000000)` (the pin `yd`) | `{ ok: false }`, toast `Over the daily cap of 54,681 yd` |
| `updateTracker(run, { unitOverride: .remove })`, then `editDay(run, "2026-10-17", 60000000)` (the account Imperial) | toast `Over the daily cap of 31.07 mi` |
| `updateTracker(run, { name: Long run })` | `dimension` and `unitOverride` kept |
| `updateTracker(run, { connection: { collection: app.bsky.feed.post, metric: count } })` | sent has `connection`, no `dimension`, no `unitOverride` |
| `updateTracker(ride, { inputMethod: counter })` (a measured value) | no `dimension` |
| `updateTracker(water, { name: Water })` | the same record but `updatedAt` |
| clone of a number template `{ inputMethod: value, dimension: distance, unit: km, scale: 1, unitOverride: mi }`, goal target `100000000` | `[dimension, unit, scale, unitOverride, goal.targetValue] == [distance, m, 3, absent, 100000000]` |
| clone of `{ inputMethod: counter, dimension: distance, unit: laps, scale: 0 }` | `unit laps`, `scale 0`, no `dimension` |
| clone of `{ inputMethod: value, unit: km, scale: 1 }` | `unit km`, `scale 1`, no `dimension` |
| clone of a dataset template `{ inputMethod: form, dimension: mass, fields: [weight: number, mass, g, 1, unitOverride lb] }` | no top-level `dimension`; `fields[0].dimension == mass`, no `unitOverride` |
| clone of a number template carrying `metrics` | no `metrics` key |
| a run workout template (`buildTemplate` of a Running whose `distance` is pinned `mi` and `hr` private), challenge goal `reach field distance sum 100000000` | substrate dataset, `entryMode workout`, `sport run`, `metrics == defaultMetrics(run)`, `fields == workoutColumns(run)` (no pin, no visibility), no `rollups`; keys begin `[$type, name, visibility, icon, inputMethod, entryMode, sport, fields, metrics]`; `visibility public`, the challenge's goal, `source.uri` the challenge; joined with `joinedVia: clone` |
| an older swim template with a pin, a visibility and `rollups` | `sport swim`, `defaultMetrics(swim)`, no `rollups`, `fields == workoutColumns(swim)` |
| the same with `sport: kayak` | `entryMode workout`, no `sport`, `metrics == defaultMetrics(nil)` |
| swim templates with only `distance` on | metric labels `[This week’s distance, Longest swim, Swims this week]` (no pace) |
| a row template with `moving` and `hr`, no distance | `[Rows this week]` |
| a plain form template with `rollups` | no `entryMode`, `sport` or `metrics`; `rollups` as given |
| a number challenge whose template says `entryMode: workout, sport: run` | no `entryMode`, `sport` or `metrics` |
| `createTracker(.dataset, buildPresetFields(workout-<sport>))` for each of the six sports | `entryMode`, `sport`, `metrics` and `fields` kept; sent as built |
| `copyTracker(.dataset, { ...running, name: Running copy })` (Duplicate) | mode, sport, metrics and columns (the pin, the visibility) kept |
| `updateTracker(running, { entryMode: generic, name: Runs })` | `entryMode workout`, `name Runs` |
| `updateTracker(running, { entryMode: .remove })` | `entryMode workout`, also in the op |
| `updateTracker(running, { sport: ride, metrics: defaultMetrics(ride) })` | `sport ride`, those metrics, still a workout |
| `updateTracker(lifts, { entryMode: workout, sport: run })` (a plain form) | no `entryMode` in state or op |
| `createTracker(.dataset, workout(routes: { visibility: public }))` | `routes == { visibility: public }` in state and op, right after `visibility` in key order |
| `routes: { visibility: private }`; `{ visibility: public, trimmed: 900, points: [1, 2] }` | `{ visibility: private }`; `{ visibility: public }` |
| routes on a plain form, a number, a time tracker, a workout in `PERS`, `{ visibility: friends }`, `routes: "public"`, `routes: undefined` | no `routes` key in state or op |
| `createTracker(.dataset, { ...buildPresetFields(workout-run), visibility: public })` | the record exactly as built plus `$type`, `visibility`, `createdAt`, `updatedAt` |
| `copyTracker` of a Public-routes workout, no source; of a private one; with `source { did: ME }` | routes kept (`public`; `private`; `public`) |
| `copyTracker(…, source { uri: Mira's, did: did:plc:mira }, visibility: public)` (Track this too) | no `routes`, still a workout |
| `copyTracker(private one, nil source, space: PERS)` | no `routes` |
| a clone of a template built from a Public-routes workout; of one whose template says `routes: { visibility: public }` | no `routes` |
| `updateTracker(walks, routes public)`, then `{ visibility: private, extra: 1 }`, then `routes: .remove`, then `{ visibility: secret }` | `{ visibility: public }`; `{ visibility: private }`; no `routes` key in state or op; no `routes` |
| `updateTracker(walks, { name: Walking, entryMode: generic, routes: public })` | `entryMode workout`, `routes { visibility: public }` |
| `updateTracker(lifts, { entryMode: workout, routes: public })` | neither key |

**A copy's goal** (P9.2, P9.3, D-30; §2.15). No bench runs `copyTracker`'s
goal: computed with Node 22 from `trackerStore.js` at `7ad3c23`, bundled as
above, `TZ=Europe/London`, the clock pinned to `2026-12-17T12:00:00Z`.
`copyTracker(.number, record, nil)` unless said (the list row is `.list`);
`day(k)` is `dayStamp(k)`, noon UTC. The goal is the same in state and in
the outbox op in every row. Case 1's dates are `check-goal-pace.mjs` L507's
("Start again: restartedGoal moves the plan") "not gone by: from today,
whole months kept" row; L551 ("Start again: what it counts, and a goal with
no plan") and L791 ("Start again: the goal it writes and the words beside
it") hold `restartedGoal`'s other rules (04 §5).

| Source record (`createdAt`, goal) | The copy's goal |
|---|---|
| `2025-12-20T10:00:00.000Z`; reach `sum` 24, `startDate day(2026-01-01)`, `deadline day(2026-12-31)`, checkpoints `[{ 12, day(2026-06-30), Halfway }, { 20 }]`, `countFrom: start` | `startDate 2026-12-17T12:00:00.000Z`, `deadline 2027-12-16T12:00:00.000Z`, checkpoints `[{ 12, 2027-06-16T12:00:00.000Z, Halfway }, { 20 }]`, `countFrom: start` kept |
| `2026-10-01T09:00:00.000Z`; reach `sum` 24, `deadline day(2026-12-31)`, no `startDate` | `deadline 2027-03-16T12:00:00.000Z` (from 1 Oct, three whole months), `startDate 2026-12-17T12:00:00.000Z` |
| `2026-10-05T09:00:00.000Z`; the same goal | `deadline 2027-03-14T12:00:00.000Z` (no whole months: moved 73 days), `startDate 2026-12-17T12:00:00.000Z` |
| no `createdAt`; the same goal | `deadline 2026-12-31T12:00:00.000Z` (from today: not moved), `startDate 2026-12-17T12:00:00.000Z` |
| `2026-10-01T09:00:00.000Z`; reach `sum` 30, `startDate day(2026-11-01)`, `deadline day(2026-11-30)` (gone by 17 days) | `startDate 2026-12-01T12:00:00.000Z`, `deadline 2026-12-31T12:00:00.000Z` (from the day after, its month kept) |
| no `createdAt`; reach `sum` 30, `day(2026-01-01)` to `day(2026-06-30)` (gone by more than a month) | `startDate 2026-12-17T12:00:00.000Z`, `deadline 2027-06-16T12:00:00.000Z` |
| `2026-01-10T09:00:00.000Z`; reach `sum` 100, `countFrom: start`, `startDate day(2026-03-01)`, no date or checkpoint (no plan) | `startDate 2026-12-17T12:00:00.000Z`, the rest as it was |
| no `createdAt`; reach `mean` 80 (scale 1), `startDate day(2026-03-01)`, `deadline day(2027-03-01)` (an average never builds: no plan) | `startDate 2026-12-17T12:00:00.000Z`, `deadline 2027-03-01T12:00:00.000Z` kept |
| no `createdAt`; reach `latest` `decrease` 750 (scale 1), no dates | as it was |
| `.list`, `inputMethod: note`, `2026-11-01T09:00:00.000Z`; reach `basis: count` 30, `deadline day(2026-12-31)` | `deadline 2027-02-16T12:00:00.000Z` (from 1 Nov, two whole months), `startDate 2026-12-17T12:00:00.000Z` |
| case 1 as Track this too: `source { uri: at://did:plc:mira/app.ethogram.number/books, did: did:plc:mira, handle: mira.test }`, `visibility: public` | case 1's goal; `source` as given; `visibility public` |

**A Books or Films tracker's copy** (P10, D-31; §2.11). Computed with
Node 22 over the same bundle, `TZ=Europe/London` (scratch
`r0203/cplib.mjs`; `connectedAt` checked against the run's clock): a
`number` record, `inputMethod: 'value'`, `scale: 0`, `createdAt
2026-01-02T10:00:00.000Z`, `connection: { ...libraryConnection(id),
connectedAt: "2026-01-02T10:00:00.000Z", backfilledAt:
"2026-01-03T10:00:00.000Z" }`.

| Call | The copy's `connection` |
|---|---|
| Books: `copyTracker(.number, record, nil)` (Duplicate); with `source { uri: at://did:plc:mira/app.ethogram.number/books, did: did:plc:mira, handle: mira.test }`, `visibility: public` (Track this too) | keys `collection`, `metric`, `dateField`, `filters`, `connectedAt`; `connectedAt` the clock's now; no `backfilledAt`; 14's `libraryOf` reads `books` |
| Films: the same two | the same keys; `libraryOf` reads `films` |

### 5.34 The units viewer and `setUnits` (computed; `UnitsViewerTests`)

The bundled store against a fake agent (every singleton `RecordNotFound`,
spaces unsupported), `navigator.language` the device locale. `viewer` is
`{ system, did }`; "ops" the outbox after the call.

| Device | Signed out | After `initialize` | After the load | `setUnits("bogus")` | `setUnits(.imperial)` | then `setUnits(.metric)` | After `reset` |
|---|---|---|---|---|---|---|---|
| en-GB, no preferences | `{ metric, nil }` | `{ metric, did:plc:me }` | metric | resolves `undefined`, 0 ops | 1 op: put `app.ethogram.preferences/self`, record keys `[units, $type, createdAt, updatedAt]`; viewer imperial | viewer metric, still one op (coalesced), `units: metric` | `{ metric, nil }` |
| en-US, no preferences | imperial | imperial | imperial | as above | as above | as above | imperial |
| en-GB, preferences `units: imperial` | metric | metric | imperial (the record wins) | as above | record keys `[$type, units, createdAt, updatedAt]` (the loaded record's order) | as above | metric |

check-you "store · setUnits writes preferences.units, and only a system
it knows" asserts the same write. Swift: `setUnits` takes the enum, so the
`"bogus"` column is `UnitSystem(rawValue: "bogus") == nil` at the caller.
Add: `FixedStoreClock(locale: en_US)`, no preferences → `unitsViewer ==
UnitsViewer(system: .imperial, did: ME, locale: en_US)`; swap the clock's locale to
`en_GB` and call `localeChanged()` → `.metric` (Swift only; quirk 36).

### 5.35 Areas in the store (`check-spaces.mjs` area groups; computed; `AreasStoreTests`)

The world of check-spaces' area groups: ME's personal space `PERS`, a
group space `GRP`; Run, Walk and Swim public number trackers; Resting
(Resting pulse in some steps) and Pulse in `PERS`; a group tracker; Body
(`rkey body`) an area whose folder lists `[RUN, WALK]` and whose part, in
`PERS`, `[RUN, RESTING, WALK, PULSE]`, `createdAt T0`. `F` = the folder
collection, `FP` = `app.ethogram.folderPart`. Ops are `[type,
collection, rkey, space]`. All in check-spaces at `ddecb23` (357 passed).

| Step | Expected |
|---|---|
| `createFolder({ name, members: [RUN, RESTING] })` | ops `[put F <rkey> nil, put FP <rkey> PERS]`; folder members `[RUN]`; part `{ $type FP, folder at://ME/F/<rkey>, members [RUN, RESTING], createdAt = updatedAt = the folder's createdAt }`, its `ts` after the folder's; sent in that order |
| an all-public `createFolder({ name: Legs, members: [RUN, WALK] })` | one op; keys `[$type, visibility, members, name, createdAt, updatedAt]`, `visibility unlisted`, `createdAt == updatedAt` |
| `createFolder` with a group tracker | folder `[RUN]`, one op, said `A tracker in a group’s space can’t be in an area.` |
| `setAreaMembers(body, [WALK, RESTING, RUN, PULSE])` | `{ ok: true, refused: [] }`; ops `[put F body nil, put FP body PERS]`; folder `[WALK, RUN]`, part `[WALK, RESTING, RUN, PULSE]`, the part's `createdAt T0` kept, `updatedAt` later |
| only the private ones moved | ops `[put FP body PERS]`; part `[WALK, RUN, RESTING, PULSE]` |
| the same order again | `{ ok: true, refused: [] }`, no ops |
| `toggleFolderMember(body, SWIM)` | folder `[WALK, RUN, SWIM]`, part `[WALK, RUN, RESTING, PULSE, SWIM]` |
| `updateFolder(body, { name: "  Body and mind  " })` | ops `[put F body nil]`, name `Body and mind`, members as they were |
| `updateFolder(body, { name, members })` (New area's shape, nothing moved) | ops `[put F body nil]` |
| a group's tracker added | `{ ok: true, refused: [] }`, no ops, said `A tracker in a group’s space can’t be in an area.` |
| removing the last private tracker | ops `[delete FP body PERS]`; no part held |
| a group's descriptor folder (`d1` in `GRP`) edited | ops `[put F d1 GRP]` |
| `deleteFolder(body)` | ops `[delete F body nil, delete FP body PERS]`; returns `{ folder: body, part: (rkey body) }`; neither held after |
| `deleteFolder(home)` (no part held, the parts read) | ops `[delete F home nil, delete FP home PERS]` (blind); `part == nil` |
| `restoreArea` of body's deletion | ops `[put F body nil, put FP body PERS]` (the same keys as the deletes); folder members `[RUN, WALK]`, `createdAt T0`, name Body, `updatedAt` later; part `[RUN, RESTING, WALK, PULSE]`, `createdAt T0` |
| `deleteTracker(Resting)` | of the folder ops only `[put FP body PERS]`, part `[RUN, WALK, PULSE]` |
| `deleteTracker(Walk)` | `[put F body nil, put FP body PERS]`; folder `[RUN]`, part `[RUN, PULSE]` |
| `createArea({ name: "  Mind ", members: [RUN, RESTING, group] })` | keys `[$type, visibility, members, name, createdAt, updatedAt]`, name `Mind`, folder `[RUN]`, part `[RUN, RESTING]`, said the group words |
| the same, `quiet: true` | folder `[RUN]`, nothing said |
| with a description `"Lengths "` | `description Lengths`, one op |
| `seedArea` of a Tasting template draft whose Coffee cups you have | draft `[[wine-journal, nil], [coffee-cups, <yours>], [coffee-log, nil]]`; created names `[Wine journal, Coffee log]`; ops' collections `[dataset, dataset, F]`; folder members `[<wine>, <yours>, <coffee log>]`; folder name `Tasting` |
| the parts not read (gate `loading`), Resting added | `{ ok: true, refused: [RESTING] }`, no ops, said `Resting wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.` |
| spaces off (gate `unavailable`), an edit | the folder only |
| a folder from before the leak rule naming Resting, gate `loading` or `unavailable` | `{ ok: false, refused: [RESTING] }`, nothing changed, said |
| `deleteChallenge` of a challenge in two areas | delete the challenge; put F home `[SWIM, THEIRS]`; put F body `[RUN, WALK]`; put FP body `[RUN, RESTING, WALK, PULSE]` |
| leaving your own challenge; leaving theirs | only the participant's delete; plus put F home `[SWIM, MINE]` |
| a plain area's raw edit (68360fd) | members the store doesn't hold (`GONE`) and a non-tracker (`DASH`) kept in place byte for byte |
| signed out | every area action refuses (§5.25) |

Computed beside them (the bundled store, spaces unsupported, offline;
`vec/area.mjs`):

| Call | Expected |
|---|---|
| `createArea({ name: "  Body  ", description: "  " })` | keys `[$type, visibility, members, name, createdAt, updatedAt]`, `name Body`, no `description`, 1 op |
| `createArea({ name: "   " })` | `name ""` |
| a 130-`x` name, description `"Lengths "` | the name clamped to 100 graphemes; `description Lengths` |
| members `[a, a, "", 7, b]` | `[a, b]` |
| a `PERS` member, no part space | members `[]`, said `A private tracker wasn’t saved in the area: it’s kept in your private space, which isn’t available here.`; with `quiet` nothing said |
| `updateFolder(body, { name: "   ", description: "New" })` | returns nil, name stays `Body`, `description New`, 1 op |
| `updateFolder(body, { description: "" })` | the `description` key removed |
| `toggleFolderMember(body, z)` on a plain area | raw members `[z]`, returns nil |
| `deleteFolder(body)` (no part space) | `{ folder: body, part: nil }`, ops `[delete F body nil]` |
| `restoreArea` of that | name `Body`, `createdAt` kept, ops `[put F body nil]` |

`privateUnsavedWords` (08 `Areas.privateUnsavedWords`, through the store's
toast): `([Resting, Pulse], .loading)` → `Resting and Pulse weren’t saved in
the area: they’re kept in your private space, which hasn’t loaded yet.`;
three names, `.unavailable` → `Resting, Pulse and Sleep weren’t saved in the
area: they’re kept in your private space, which isn’t available here.`;
`["", " "]` or `[]` → `A private tracker wasn’t saved in the area: it’s kept
in your private space, which isn’t available here.`

### 5.36 Imported workouts (`check-spaces.mjs` route groups; computed; `ImportStoreTests`)

check-spaces' route world: Running (a run workout, routes Public), Cycling
(a ride, routes in A private space, Heart rate private), a plain form
(Lift); the parts read; `c1` a held Cycling row with a part holding
`C1_ROUTE`. `E` = the entry collection, `PT` = entryPart.

| Step | Expected |
|---|---|
| `routeWriteState` | `{ running: public, cycling: private, lift: nil, byUri (Cycling's uri): private, none (nil): nil }` |
| `heldEntryRkeys` | the same Map on a second read; `c1` held by Cycling; size 3; after an import a new Map, `r2` held by Running |
| a public import of `r2` (started 2 h before) | `{ ok: true, written: [r2], skipped: [], routes: kept }`; one op, the entry; keys `[$type, tracker, trackerKind, date, startedAt, endedAt, fields, route, visibility, auto, createdAt]`; `date 2026-10-10`, `startedAt 2026-10-10T07:00:00.000Z`, `endedAt 2026-10-10T08:00:00.000Z`, `visibility public`, `auto true`, `createdAt = startedAt`; no `backfill`, `value`, `note` or `images`; fields `[distance 10200000, moving 3130, hr 148]` (no cadence: Running hasn't it on); `route` exactly `{ polyline, trimmed: 500 }`, at most 500 points |
| a private import of `c2`, `c3` (more than 48 h before) | `routes: kept`; four ops; entries with no `route` and no `hr`, `backfill true`; `c3` (no end in the file) keys `[$type, tracker, trackerKind, date, startedAt, fields, visibility, auto, backfill, createdAt]`; part keys `[$type, entry, tracker, fields, route, createdAt]` in `PERS`, `c2`'s fields `[hr 139]`, `c3`'s `[]` (a route-only part); each part's `ts` after its entry's and sent after it; the joined row reads the route through its part, never in `value`; the snapshot holds the route only in a part |
| any import | no post, no composer, no haptic, no toast |
| skips: an rkey Running holds, `not-a-tid`, a bad day, bad fields | `ok: false`, `written: []`, skipped `[[elsewhere, RUNNING], [invalid, nil] ×3]`, the first's `rkey` the held one, the second's `not-a-tid`; nothing queued |
| a route of the wrong shape (a full track) | `{ ok: true, routes: none }`; no part; no `route` or `points` in the entry |
| re-import of `c2` | `{ ok: true, written: [c2], routes: kept }`; one row; the part put again, `createdAt 2026-10-12T07:00:00.000Z` kept, `updatedAt 2026-10-21T09:00:00.000Z` (the import's `now`); the entry's `backfill true` (the held row's own flag) |
| private to Public, `c1` with a hand note | `routes: kept`; keys `[$type, tracker, trackerKind, date, startedAt, fields, visibility, auto, backfill, createdAt, note]`, `note Felt strong`, `backfill true`, no `route`; fields `[distance, moving, hr]` (hr public now); no delete; the part put in `PERS` with `fields: []`, its route, `updatedAt 2026-10-05T08:00:00.000Z`; the private route in no public op; the file's route nowhere |
| private to Off, `c2` and `c3` again | `routes: none`; no deletes; each part put again with its route (`c2`'s `[hr 139]`), `updatedAt 2026-10-22T09:00:00.000Z` |
| Public to private, `r2` again | `routes: kept`; one op, the entry with its stored public route; nothing said; no part; the file's route nowhere |
| spaces off, a private column | said `Average heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.` |
| the space check not settled, private routes | `{ ok: false, written: [], skipped: [], routes: loading }` |

Computed beside them (the bundled store, spaces unsupported; RUN a public
run workout, columns distance and moving, routes off; LIFT a plain form
holding `3m2abcdefghij`; `vec/imp.mjs`):

| Call | Expected |
|---|---|
| `heldEntryRkeys` | `[3m2abcdefghij: LIFT]`; the same Map on a second read |
| `routeWriteState(RUN)`, `(LIFT)`, `(uri: RUN's)` | nil, nil, nil (routes off) |
| a workout started exactly 48 h before `now` | no `backfill`; keys `[$type, tracker, trackerKind, date, startedAt, endedAt, fields, visibility, auto, createdAt]`; `date 2026-10-10`, `createdAt == startedAt == 2026-10-10T07:00:00.000Z`; fields `[distance 5000000, moving 1500]` (its `hr` dropped: no column); `visibility public` |
| the same workout twice in one batch | written once |
| 48 h and 1 ms before | `backfill true` |
| `startedAt 2026-10-10T23:30:00.000Z` | `date 2026-10-11` (BST); an `endedAt` before the start dropped |
| the held rkey, rkey `42`, fields of other columns, a value `1.5`, `startedAt "nope"` | skipped `[elsewhere (LIFT), {rkey: nil, invalid}, invalid, invalid, invalid]`, `ok: false`, no ops |
| `importWorkouts(LIFT, …)` (not a workout) | `{ ok: false, written: [], skipped: [], routes: none }` |
| a route given, routes off | written, no `route`, `routes: none` |
| `heldEntryRkeys` after those imports | a new Map, size 5 |
| any of them | no toast |

### 5.37 Several accounts on one device (computed at `2ac5180`; `AccountsStoreTests`, `StoreSignOutTests`)

The bundled store, `checkinDevice.js` and `spaceStore.js` from the working
tree at `2ac5180` (esbuild; outbox, toasts and `pushService` stubbed, the
push stub counting drops and forgotten DIDs; offline; scratch `p91.mjs`,
`p91b.mjs`). `B = did:plc:b`, `C = did:plc:c`, `BP` = B's personal space.
A "space clock" is `{ trackerUri: BP/B/app.ethogram.time/x, startedAt,
category: null, note: null }`; a "public clock" the same at
`at://B/app.ethogram.time/x`.

`deviceClockOf` (Swift `deviceClock(of:)`), nothing bound unless said:

| B's `tracker-cache-v2-B` | Expected |
|---|---|
| (the argument `""` or null) | false |
| `{ trackers: [], entriesByTracker: {}, runningTimer: <space clock> }` | true |
| the same with a public clock | false |
| `runningTimer: null` | false |
| no file | false |
| `{not json` | false |
| `{ trackers: [] }` (no `runningTimer`) | false |
| a clock whose `trackerUri` is `not-a-uri` | false |
| `{ runningTimer: { trackerUri: <B's space URI> } }` (nothing else) | true |
| a space clock with `startedAt: 5` and `trackers: "nope"` | true (one field read; a typed decode would refuse the file) |
| a clock in a group space (`at:space/B/app.ethogram.group/3kabc/B/…`) | true |
| `null` | false |
| ME bound, painted from a snapshot holding a space clock (`runningTimer` = it) | true; the file then rewritten with a public clock → still true (the state is read) |

`forgetAccountOnDevice` with B's keys present (`tracker-cache-v2-B`, the
three check-in device keys, `tracker-spaces-B`, `tracker-spaces-support-B`, `tracker-share-B`,
`tracker-notif-seen-B`) and one op of B's queued, ME bound:

| Call | Expected |
|---|---|
| `forgetAccountOnDevice(B)` | B's keys left: `tracker-spaces-B`, `tracker-spaces-support-B`, `tracker-share-B`, `tracker-notif-seen-B`; the push stub: 0 dropped, B forgotten once; B's op still queued (1) |
| `forgetAccountOnDevice(C, { keepDeviceSubscription: false })` | C's keys left as B's; 1 dropped, C forgotten |
| `forgetAccountOnDevice(ME)` (bound), `forgetAccountOnDevice("")` | nothing removed |
| `forgetSpacesCacheOf(B)` (spaceStore unbound) | `tracker-spaces-B` and `tracker-spaces-support-B` gone |
| `forgetSpacesCacheOf("")` | nothing |
| `resetTrackers({ forgetSnapshot: true, keepDeviceSubscription: true })`, ME bound | ME's keys left: `tracker-spaces-ME`, `tracker-spaces-support-ME`, `tracker-share-ME`, `tracker-notif-seen-ME`; 0 dropped, ME forgotten; then `deviceClockOf(ME)` reads the file, now gone → false |
| the same without `keepDeviceSubscription` | 1 dropped, ME forgotten |
| `resetTrackers()`, nothing bound | nothing removed, nothing forgotten |
| `forgetCheckinDeviceAccount(B, { keepSubscription: true })` | 0 dropped, B forgotten |
| `forgetCheckinDeviceAccount(B)` | 1 dropped, B forgotten |

Swift reads the push rows as reminders (§2.30, Swift difference 2):
`forgetAccountOnDevice` and `device.forgetAccount` of an unbound DID
remove its keys and no reminder request; `reset(forgetSnapshot: true)`
removes the bound DID's keys and starts the removal of every `checkin.*`
request, which `settleSignOut` awaits.

Design rows (no JS counterpart), over a fake `StoreServices`, a
`MemoryOutboxLog`, a temporary snapshot directory and the leaf stores:

| Step | Expected |
|---|---|
| `changesLeft()` with nothing bound | none, no flush |
| the disk full and the host down, 1 op stored before and 2 since | `pending` 3, `unkept` 2; `unkept` 0 once there is room, with no request |
| ME bound, 2 ops queued, the fake answering every put at once | 0 |
| the fake holding every put, `limit: .milliseconds(50)` | 2 after about 50 ms; the drain still running, and its puts land later |
| `switchStores(to: "did:plc:b")` with ME bound, a space clock running and a toast with Undo up | `leaving(ME, .switched)` once, first; no toast; ME's snapshot file holds the space clock; `store.did == "did:plc:b"`, B's snapshot painted; `device.did == "did:plc:b"`; ME's ops still in the log, B's counted in `SyncStatus.pending`; `arrived("did:plc:b")` once, last, with B painted (C-129) |
| the same with a celebration deferred under a hold | after the swap `pending` nil; the hold's release leaves `pending` nil (`reset()`) |
| a put of ME's held across that swap, then answered | it was sent with ME's token; its op deleted from the log (it landed); nothing of it in B's journal, refusals, occurrence bases or pending count; ME's other ops stay queued (the pass returned) |
| a put of ME's started after ME's token is gone | `XRPCError(status: nil, code: "ACCOUNT_CHANGED")`, no request; the op stays |
| `switchStores(to: "did:plc:b")` again | nothing |
| `resetAfterSignOut(carryOn: true)` with B bound, then `switchStores(to: ME)` | `leaving(B, .signedOut)`; B's snapshot file and device keys gone, `tracker-spaces-B` gone, B's ops kept; ME painted from its file, the space clock back; no second `leaving` (nothing bound), then `arrived(ME)` |
| `forgetAccountOnDevice(B)` with ME bound | `leaving(B, .forgotten)`; B's file, device keys and spaces cache gone; ME untouched; no `arrived` |
| `deviceClock(of: B)` after it | false |

P10's library rows (design rows; the web reloads on a switch, so it has
no counterpart; 14's `LibraryStore` over a fake library service whose
reads are held until answered):

| Step | Expected |
|---|---|
| ME bound, Books read (`ready`); `resetAfterSignOut(carryOn: false)` | `libraries.reset()` after `spaces.reset(forgetCache: true)` and before `settleSignOut`; Books' entry for ME gone (`idle`, no records) |
| ME bound, ME's Books read held; `switchStores(to: "did:plc:b")`, B holding a Books tracker; then the held read answered with ME's records | `libraries.reset()` at step 5, before B is initialized; after the answer: no entry for ME or B written, `syncLibraryCount` never called, no entry op of B's queued |
| ME bound, Books read; `forgetAccountOnDevice(B)` | the library store untouched (ME's Books entry still `ready`) |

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
4. **Merge cap mismatch**: settled, both apps keep 128 entry URIs on an
   occurrence (§2.25 #1, I-41 (a)).
5. **HealthKit writes**: should Health-sourced data materialise like connected
   trackers (`auto: true`, deterministic day rkey, never overwriting manual days,
   additive history import) through a generalised `ConnectionDiff`, and how is
   the source recorded on the tracker record? `connection.collection` must stay
   an NSID the web app can read, so Health needs its own field (a lexicon
   decision).
6. **Background drain**: add `BGAppRefreshTask` for a stopped drain? On screen it
   tries again by itself (§2.3, "Trying again"); in the background nothing does.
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
11. **The write ledger across a relaunch** (added 2026-12-16, I-55):
    the JS keeps `_sent`, `_tried`, `_queuedHere`, `_ambiguous`, `_landed`
    and `_refusedSince` per page, so after a reload every queued op reads as
    "may have landed" and a refusal keeps more versions (the accepted cost
    of §2.26 point 7). Options: (a) keep the `WriteLedger` in memory only,
    as the JS (default; every probe of §5.32 then holds as computed); (b)
    persist it beside the outbox so a relaunch knows what this device sent.
    (b) would change outcomes the web never produces, and its file could
    outlive the outbox it describes.
12. **A part's own put refused for good** (I-56): docs/SPACES.md
    names it as one of the three ways a value can still be lost (the space
    write answered 4xx is dropped like any 4xx, said by the dropped-write
    toast). Options: (a) parity (default); (b) on iOS keep a refused part
    put in a local file and offer it again after the next whole read. (b)
    has no web counterpart and no copy.
13. **File protection for the store's files** (I-57): since P8.3 the
    snapshot (joined rows and `entryParts`) and the outbox (part ops'
    records and `versions`) hold private-space values in clear on the
    device, as the web's `localStorage` and IndexedDB do. Options: (a) set
    `.completeUntilFirstUserAuthentication` explicitly on both (the system
    default, stated so a later change is deliberate; a background drain
    can still read the outbox while the phone is locked) (default); (b)
    `.complete` for the snapshot only (it can't be read while the phone is
    locked, so a background refresh or an intent run then has no cold
    paint and no widget data). Either way no copy calls this encryption of
    the data (CLAUDE.md "Privacy").
14. **Who declares an import's input** (I-58): **settled at (a)**
    (2026-12-17, with 09's second pass). 02 declares `ImportWorkout` in
    `Store/Core/StoreTypes.swift` (`rkey`, `startedAt`, `endedAt`,
    `fields: [JSONValue]`, `route`, and 20's `backfill`), and 09's
    `WorkoutImport.importRows` returns it (C-184), so the full track
    never reaches a type the store holds. 09's names replaced the
    provisional ones (§3.3): `WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)`,
    `WorkoutRoute.isRouteShape`, `Workout.defaultMetrics(Workout.sportEntry(_:))`;
    `Workout.sportIds`, `cleanRoutes`, `isWorkout` and `orderedColumns`
    stand as named.
15. **The device's region in a running session** (I-59): the JS
    store resolves the viewer's system once per change of
    `preferences.units|did` (quirk 36), so with Units following the
    device a region change is read at the next Units change or sign-in;
    07's C-156 has Swift re-read it on
    `NSLocale.currentLocaleDidChangeNotification` (its note that "the JS
    reads the device locale on every call" holds for `units.js` alone, not
    for the store's cached viewer). Options: (a) keep 07's re-read
    (default: an iPhone's region changes in Settings while the app lives
    on, and a stale system would print wrong figures until a relaunch);
    (b) parity, resolving only on a Units or account change. Either way no
    stored figure changes: only printing and typing convert (D-24).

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
`lexicons/app.ethogram.checkin{,s}.json`).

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

## Update log (2026-12-16: web 71efad6 → ddecb23)

Read against `git diff 71efad6 HEAD -- src/state` and the code at
`ddecb23`. Three of the files this spec covers changed: `trackerStore.js`
(4261 → 6129 lines; two PRs, #163, Phase 8 with D-24 to D-28, and #166,
the narrowed sign-in scopes), `outbox.js` (its header comment only:
behaviour unchanged) and `toastStore.js` (83 → 101 lines). This update was made in two
parts. Part 1 (the table's first rows, up to `6`) covers the outbox and
the private parts of P8.3: the op's `since` and `versions`, `enqueueBatch`
and its stamping, the drain's order and refusal decisions, the lock, the
load's parts and sweeps, `mergeSpaceData`, the row writers and
`deleteTracker`'s parts, and `retryable`'s `SCOPE_MISSING`. Part 2 (the
rows after it, each marked "part 2") covers the rest of the diff: the
area writers, selectors and gate (P8.4), the import, routes,
`routeWriteState` and `heldEntryRkeys` (P8.6), units and the measure
backstop (P8.1), the workout lock and clone (P8.5), metrics' one store
path (P8.2), and `toastStore.js` (PR #167, toasts fade out). The split
rules themselves are 08's (`fieldPrivacy`, `areas`) and 04's
(`project.goalPartsHold`); this spec cites them by JS name, and by 08's
`Areas` Swift names. docs/SPACES.md "Private fields" → "Writes" was read at `ddecb23` for
the accepted costs (§2.26 quotes them verbatim).

| Section | Change | Web source at HEAD |
|---|---|---|
| Scope table | `trackerStore.js` 4261 → 6129 lines and its private-parts note; `outbox.js` 111 lines, ops stored whole (`since`, `versions` ride opaquely). | `src/state/trackerStore.js`, `src/state/outbox.js` |
| 0 | Item 4: `drainOrder` (a part after the write it follows), `SCOPE_MISSING` with `base: true` retryable, a space write answered 501 dropped. Item 11 (new): private parts in one paragraph. | `trackerStore.js#_drainOutbox`, `#retryable`, `#drainOrder` |
| 1.1 | Module state for parts (`_partsSwept`, `_folderPartsSwept`, `_areasDeletedHere`, `_partsDecidedAway`, `_partsDropped`, `_sent`, `_tried`, `_queuedHere`, `_ambiguous`, `_landed`, `_refusedSince`, `_lastSince`, `_outboxLock`, `_deletedRows`, `_partsState`, `_areaPartsState`, `_unsavedToast`); constants `PRIVATE_LEAK_WORDS`, `PARENT_OF_PART`, `PARENT_COLLECTIONS`, `SENT_MARKED`, `AT_URI_RE`, `DELETED_ROWS_MAX`; `LEAK_REFUSED.folder` now `A tracker in a group’s space can’t be in an area.`; `LIST_SLICE` and `TRACKER_COLLECTIONS` gain `entryPart` and `folderPart`. | `trackerStore.js`, `services/trackerService.js#TRACKER_COLLECTIONS` |
| 1.2 | `INITIAL_STATE` verbatim (`entryParts`, `partsAt`, `folderParts`, `folderPartsAt`); their rows; the joined row and `PartRow`. | `trackerStore.js#INITIAL_STATE` |
| 1.3 | `initTrackers` (parts from the snapshot, the two stamps null), `resetTrackers` (what it clears and what it keeps), `enqueue` (through `addStamped`), `enqueuePut`'s new options (`prior`, `priorRoute`, `after`), `enqueueBatch` and `addStamped` (new), `enqueueDeletes`, `persist` (two new keys). | `trackerStore.js` |
| 1.4 | `mergeSpaceData`'s return shape; `withHeldSpaceRecords` holds parts; `heldInSpaces`, `partsOfGoneTrackers`, `deleteParts`, `deleteFolderParts`, `partRkey`. | `trackerStore.js` |
| 1.5 | The personal space accepts `entryPart` and `folderPart`; part writers pass the space explicitly. | `trackerStore.js#inferSpace`, `constants/spaces.js` |
| 1.8 | `addRow`, `editRow`, `deleteRow`, `restoreEntry`, `setEntryVisibility` route the part. | `trackerStore.js` |
| 1.16 | `privatePartSpace`, `getPartsState`, `usePartsState`, `goalHeld`; the area selectors (§1.21). | `trackerStore.js` |
| 1.17 | `outbox.js`: the header comment only. | `src/state/outbox.js` |
| 1.20 (new) | The store's private-part plumbing: where a part goes, part rows, stamps, versions and the decision, the enqueue backstops, the unsaved words. | `trackerStore.js` |
| 2.3 | Op shape: `since`, `versions`; a part item's `base` turned into the first version and never stored. | `trackerStore.js#stampOps`, `#enqueueBatch` |
| 2.4 | The drain rewritten: the snapshot under the lock, `drainOrder`, the per-tab bookkeeping, the 501 space drop, clearing `partsAt`/`folderPartsAt`, `decideRefused`; `partFollows`, `drainOrder` and `retryable` verbatim. | `trackerStore.js#_drainOutbox`, `#decideRefused`, `#retryable` |
| 2.5 | The load from `mergeSpaceData` on: the parts, the `_partsDropped` filter, the sweeps, the join after the overlay, `_partsDecidedAway`, the two stamps. | `trackerStore.js#load` |
| 2.6 | Part ops are overlaid like any `LIST_SLICE` op. | `trackerStore.js#LIST_SLICE`, `#overlayLocalWrites` |
| 2.9 | Edits by rkey: split rows; the part record's shape. | `trackerStore.js#editSplitRow`, `utils/fieldPrivacy.js#partFor` |
| 2.10 | `mergeSpaceData` rewritten (row parts dropped and area parts held where spaces don't work, `partsRead`/`folderPartsRead`); `loadSpaceBundle` returns `parts` and `folderParts` (03); the private-part backstops. | `trackerStore.js#mergeSpaceData`, `services/spaceService.js#loadSpaceBundle` |
| 2.15 | `deleteTracker` deletes its parts (blind only where the parts weren't read and the form writes parts) in one batch. | `trackerStore.js#deleteTracker` |
| 2.21 | The backstop's leak words, the unsaved-private words in both forms, `LEAK_REFUSED.folder`'s new words. | `trackerStore.js#unsavedPrivateWords`, `#LEAK_REFUSED` |
| 2.25 | Quirks 22 to 27. | `trackerStore.js` |
| 2.26 (new) | Private parts end to end: the writers, `editSplitRow` and `restoreSplitRow`, `enqueueBatch`, the stamps, the decision, the lock, after a refusal, the accepted costs (docs/SPACES.md verbatim) and what iOS changes. | `trackerStore.js`, `docs/SPACES.md` "Writes" |
| 3.1 | New files: `WriteLedger`, `DrainOrder`, `PartVersions`, `PartBackstop`, `TrackerStore+Parts`; `+Drain` holds `enqueueBatch`, `addStamped`, `decideRefused`. | |
| 3.2 | The part value types (`TagStatus`, `PartVersion`, `PartTarget`, `RefusedPartOutcome`, `PartStart`, `PartsState`, `PartsHold`), 01's `RepoRecord.part`, `sameRecord` by value. | |
| 3.3 | `SpaceBundle` gains `parts` and `folderParts`. | `services/spaceService.js#loadSpaceBundle` |
| 3.4 | The observed part state; `privatePartSpace`, `partsState`, `goalHeld`; the internal batch and backstop calls. | |
| 3.5 | `OutboxOp.since`, `versions`; the `{"puts": [...]}` log line; `BatchItem`; `WriteLedger`; the lock as three synchronous main-actor sections. | |
| 3.6 | The snapshot's two new keys; the stamps and the ledger never stored; private values in the file. | `trackerStore.js#persist`, `#initTrackers` |
| 3.7 | The lock is the main actor; the part bookkeeping as instance state; what `reset` keeps. | |
| 4 | Steps 3 and 5 name the new pieces; step 11a (new): private parts. | |
| 5.2 | Rows for 501, `SCOPE_MISSING` with and without `base`, `SCOPE_PENDING`; computed. | bundled `retryable` |
| 5.3 | #7 the batch line, #8 `since` and `versions` round-trip. | |
| 5.18, 5.21 | A refusal clears `partsAt`/`folderPartsAt`; the snapshot's keys. | `trackerStore.js#_drainOutbox`, `#persist` |
| 5.27 to 5.30 (new) | `drainOrder`, `partDecision`, `mergePart`, `pruneVersions`, stamping and `refusedPartOp`: computed. | bundled store |
| 5.31, 5.32 (new) | `check-spaces.mjs`'s store probes as named Swift tests, each "probe that once lost a value" by name, with the JS outcomes. | `scripts/check-spaces.mjs` |
| 6 | Q11 to Q13 (new): the ledger across a relaunch, a part's own put refused, file protection. | |
| Scope table (part 2) | The trackerStore row names the area writers, imports and the units viewer; `toastStore.js` 101 lines, a dismissed toast `leaving` for 160 ms. | `src/state/toastStore.js` |
| 0 (part 2) | Item 12 (new): units, areas, imports in one paragraph. | |
| 1.1 (part 2) | `unitsViewerSig`, `_heldRkeys`; `TID_RE`, `AREA_NAME_MAX`/`_BYTES`, `AREA_DESCRIPTION_MAX`/`_BYTES`; `_areaPartsState` → §1.21. | `trackerStore.js` |
| 1.3 (part 2) | `set` calls `syncUnitsViewer` before listeners; `syncUnitsViewer` (new); `initTrackers` and `resetTrackers` call it. | `trackerStore.js#set`, `#syncUnitsViewer` |
| 1.7 (part 2) | `setUnits` (new). | `trackerStore.js#setUnits` |
| 1.8 (part 2) | `logNumber` and `editDay` pass the tracker to the guardrail. | `utils/guardrails.js#checkGuardrail` |
| 1.11 (part 2) | `createTracker`, `copyTracker`, `updateTracker`: the measure, privacy and routes backstops, the `entryMode` lock, Track this too drops routes. | `trackerStore.js` |
| 1.12 (part 2) | `createFolder`'s split; `createArea`, `seedArea`, `setAreaMembers`, `restoreArea` (new); `updateFolder`, `toggleFolderMember`, `deleteFolder` return what the area path returns; `deleteChallenge`, `leaveChallenge` call `dropFromAreas`. | `trackerStore.js` |
| 1.13 (part 2) | `seedOnboarding`'s groups through `createArea`, quietly. | `trackerStore.js#seedOnboarding` |
| 1.16 (part 2) | `foldersContaining` read by nothing outside the store; `routeWriteState`, `useRouteWriteState`, `heldEntryRkeys`. | `trackerStore.js` |
| 1.17 (part 2) | `toastStore.js`: `LEAVE_MS`, `leaving`, the idempotent dismiss, `toastShowing` false while leaving. | `src/state/toastStore.js` (PR #167) |
| 1.19 (part 2) | 55 guarded mutations (49 at `71efad6`); the new failure values; check-shell's list 67 (62). | `trackerStore.js#noAccount`, `scripts/check-shell.mjs` |
| 1.20 (part 2) | The part 2 pointers resolved; `refusesPublicFolder`'s callers. | `trackerStore.js` |
| 1.21, 1.22 (new) | Areas' selectors and helpers; the import's functions. | `trackerStore.js` |
| 2.9 (part 2) | The guardrail's fifth argument; an imported row's shape, key for key; an edit keeps a stored route. | `trackerStore.js#importWorkouts`, `#editRow` |
| 2.10 (part 2) | The area writers' destinations; `sayAreaLeftOut` among the leak refusals. | `trackerStore.js` |
| 2.12 (part 2) | An import never shares. | `trackerStore.js#importWorkouts` |
| 2.15 (part 2) | `createTracker` and `updateTracker` pseudocode with the backstops and the lock; `copyTracker`'s routes. | `trackerStore.js` |
| 2.16 (part 2) | `joinChallengeByClone`: the workout's mode, sport and default metrics, `dimension` and the base unit, no pins, `stripForTemplate`; `reachableTemplate` strips the template's columns; the store's only metric logic. | `trackerStore.js#joinChallengeByClone`, `#reachableTemplate` |
| 2.20 (part 2) | `seedOnboarding` through `createArea`. | |
| 2.21 (part 2) | The area's unsaved words (08 `areas.privateUnsavedWords`), the import's unsaved words, `LEAK_REFUSED.folder` from `sayAreaLeftOut`. | `utils/areas.js#privateUnsavedWords` |
| 2.24 (part 2) | Toasts: `leaving`. | `src/state/toastStore.js` |
| 2.25 (part 2) | Quirk 18's count; quirks 28 to 36 (new). | `trackerStore.js` |
| 2.26 (part 2) | The writer table's import and area rows. | `trackerStore.js` |
| 2.27, 2.28, 2.29 (new) | Units and metrics in the store; areas end to end with `writeArea` close to verbatim; the import, whole. | `trackerStore.js` |
| 3.1 (part 2) | `TrackerStore+Areas.swift`, `TrackerStore+Import.swift` (new); `+Folders`, `+Singletons` rows. | |
| 3.2 (part 2) | `PartsState` and `PartsHold` leave StoreTypes for 08's `PrivateInputs.swift` (08's C-169); `AreaPartsState`, `AreaWriteResult`, `AreaDeletion`, `AreaSeedResult`, `RouteWriteState`, `ImportWorkout`, `ImportSkip`, `ImportSkipReason`, `ImportRoutes`, `ImportResult` (new). | |
| 3.3 (part 2) | `StoreClock` as 00 §3.8 declares it (`cal: JSCalendar`, `locale`); the new utilities the store calls. | |
| 3.4 (part 2) | The area, import and units API; 08's three selectors (C-170); sync vs async; `heldEntryRkeys`' order; the new no-account values. | |
| 3.7, 3.8, 3.9 (part 2) | `localeRevision`, the `heldEntryRkeys` cache; `ToastCenter.leaveInterval`, `Toast.leaving`, the idempotent `dismiss`; the toast host and the locale glue. | |
| 4 (part 2) | Steps 2, 6, 8, 9 name the new pieces; steps 11b (areas) and 11c (imports) (new). | |
| 5.22, 5.25 (part 2) | Toast leaving (computed); the signed-out area, import and units rows (check-shell's 67, and computed). | bundled `toastStore.js`, bundled store |
| 5.31, 5.32 (part 2) | The part 2 pointers resolved to steps 11b and 11c. | |
| 5.33 to 5.36 (new) | Trackers' backstops, workouts and routes; the units viewer and `setUnits`; areas in the store; imported workouts. | `scripts/check-you.mjs`, `check-tracker-models.mjs`, `check-spaces.mjs`, bundled store |
| 6 (part 2) | Q14 and Q15 (new): who declares an import's input; the device's region in a running session. | |

**How the new vectors were computed.** In the scratchpad (outside the
repo): `git archive ddecb23` unpacked with its npm dependencies installed
there. A script bundled `src/state/trackerStore.js` with esbuild as
`scripts/check-shell.mjs#bundleStore` does (an in-memory outbox stub, the
toast stub, a space-state stub), plus an export block appended to the
bundled copy only (never to the repo) exposing `drainOrder`,
`partFollows`, `partDecision`, `mergePart`, `pruneVersions`, `versionsOf`,
`hostVersion`, `refusedPartOp`, `stampOps`, `retryable`, `mayHaveLanded`,
`tagKey` and setters for the per-tab sets. Three scripts drove it (Node
v22.23.5, `TZ=Europe/London`, `navigator.onLine = true`) for §5.2's new
rows and §5.27 to §5.30. `scripts/check-spaces.mjs` ran in the same copy
at `ddecb23`: 357 passed, 0 failed, every store group of §5.31 and §5.32
among them (re-run at the end of this update with the same result).

Part 2 used the same bundle (rebuilt from the absolute path of the copy,
so its outbox, toast and space stubs applied) and six more scripts: the
units viewer and `setUnits` under three devices (§5.34; the fake agent's
missing singleton answers `RecordNotFound`, and the space stub says
unsupported), the real `toastStore.js` bundled on its own with
`useSyncExternalStore` stubbed to read the state, under fake timers
(§5.22), the import (§5.36's computed table), the area writers (§5.35's
computed table), `privateUnsavedWords` (§5.35), and the signed-out calls
(§5.25's new rows). The check scripts ran in the same copy at `ddecb23`
(Node v22.23.5, `TZ=Europe/London`), every one passing:
`check-tracker-models` 1633 of 1633 (its "workouts · the store …" and
"routes · the store …" groups are §5.33), `check-you` 62 passed (its
"store · …" steps are §5.33's units rows and §5.34's write),
`check-spaces` 357 (its area and route groups are §5.35 and §5.36),
`check-shell` 763 (the signed-out list of 67), `check-areas` 322,
`check-workout-import` 168 of 168, `check-routes` 817, `check-workouts`
672 of 672, `check-units` 719 of 719 and `check-metrics` 1061.

**Checked and unchanged.** The clock and `resolveClock` (2.8), the counter
(2.13), comments and the social graph (2.17), check-in setup and
occurrences (2.18, 2.19), the singletons' confirm path (2.7), the journal
and `localWritesFor` (2.6, apart from the two `LIST_SLICE` rows): no hunk
of the diff touches them. `outbox.js`'s functions (`opKey`, `addOp`,
`addOps`, `deleteOp`, `deleteOpIf`, `getOps`, `getOp`, `countOps`) are
byte-identical. A form with no private column writes exactly the record
and the one op it wrote before (check-spaces "a form with no private
column: exactly today’s record and op, no part"), so §5.16's dataset rows
stand. The drain's other rules (the leak backstop on public puts,
`deleteOpIf`, the one dropped-write toast, `refused`, the occurrence merge,
the reload on a drop) are as 2.4 had them, with the part steps added
between. Vectors 5.1, 5.4 to 5.17, 5.19, 5.20, 5.22 to 5.26 stand.
Part 2: auto-share (`maybeAutoShare`, `maybeAutoShareMilestone`,
`logShareContent`, `previewTrackerShare`), the refused writes (§1.18:
`refused`, `wasRefused`, `claimRefused`, the dropped-write toast),
`connectTracker`, `disconnectTracker` and the connection sync (2.11) are
unchanged by the diff; a connection's metric targets are re-written by
`hooks/useConnectionEditor.js`, not the store. `toastStore.js`'s `push`,
`hold`, `ACTION_TTL` and the id counter are as they were; only `dismiss`
and `toastShowing` changed. Vectors 5.22's old rows (holds, ids) stand.

**Not verified.** No Swift toolchain was available, so the §3 Swift was
not type-checked. The `{"puts"}` log line and the synchronous lock are
design choices here, not ports of a JS line; their tests (§5.3 #7, §5.32
`b3Direct`, `v8`, `snapshotInside`, `snapshotLock`) describe the outcome
the JS gives, not a run in Swift. The area rows and the import rows of
§5.32, and §5.33 to §5.36, were confirmed only in JS. 08's split rules
were taken from their JS names at `ddecb23`; part 2 then took `Areas`'
Swift names and types from 08's `Areas` declaration as it stood while
this was written.
09 (workouts and routes) and 07's metrics half were not yet written, so
`Workout.sportIds`, `Workout.cleanRoutes`, `Workout.defaultMetrics`,
`Workout.isWorkout`, `Workout.orderedColumns`, `Route.importTimes`,
`Route.isRouteShape` and `TrackerMetrics.isBrokenMetric` are provisional
names (Q14). The units viewer's Swift form is 07's C-156 as written
there; `localeChanged()` and `localeRevision` are this spec's glue for
it.

**Verification (adversarial), 2026-12-16.** About 250 claims were checked
against `src/state/*.js` at `ddecb23` (byte-identical at this branch's
HEAD), 08's `areas.js`, 07's `units.js`, `docs/SPACES.md` "Writes" and 00.
In a separate scratch copy (`git archive ddecb23`, Node v22.23.5,
`TZ=Europe/London`), a separate esbuild bundle of the store (outbox,
toast and space stubs; the private helpers exported from the bundled copy
only) re-ran every new or recomputed vector: §5.2; §5.22's leaving rows
(the real `toastStore.js`, fake timers); §5.25's signed-out area, import
and units rows and its selectors; §5.27 to §5.30; §5.34 under three
devices; §5.35's computed table and `privateUnsavedWords`; §5.36's
computed table. All matched except one `pruneVersions` output (below).
The check scripts at `ddecb23` all pass as cited: check-spaces 357/0,
check-areas 322, check-workout-import 168/168, check-private-fields
2938/0, check-tracker-models 1633/1633, check-shell 763, check-you 62/0,
check-routes 817, check-workouts 672, check-units 719 and check-metrics
1061. Also confirmed: the 19 new exports, the 55 guarded mutations, the
line counts, every verbatim JS block from §2.4 on, and the docs/SPACES.md
quote in §2.26. Corrections:
- §1.1: `_sent`, `_tried` and `_ambiguous` mark entry and folder ops in
  any repo or space (`SENT_MARKED` matches by collection only). Only
  `_queuedHere` is public-only, and `WriteLedger.queuedHere`'s comment
  now says so.
- §1.8 `restoreEntry`: the split path returns `restoreSplitRow`'s `{ ok }`.
  No caller reads it, and Swift stays `Void`. §2.26's `restoreSplitRow`
  now ends `return { ok: true }`.
- §1.8 `setEntryVisibility`: the plain path's route backstop was missing.
  `refusesPublicRow(record, undefined, priorRoute)` gives `{ ok: false }`,
  and the put carries `priorRoute` alone.
- §2.25 quirk 35: an import row whose cells are all private, skipped as
  `'invalid'`, says nothing, because the skip comes before the unsaved
  values are gathered. The quirk had said the values were spoken.
- §2.28 item 6: `toggleFolderMember`'s condition is now written out in
  full. The old wording could be read as sending any folder with a space
  member down the area path.
- §2.28 item 8: `createArea` passes `description: details.description`
  (trimmed and clamped), not the raw `description` that the shorthand
  named.
- §2.29 `routes`: the value is also `'none'` when a route given was not
  written (`given && kept < given`), as §5.36's wrong-shape row shows.
- §5.28: `pruneVersions`' first output keeps its `host` flag.
- 08 was cited by § number in three places (§3.3, this log's intro, "Not
  verified"). All three now use 08's `Areas` Swift names. Q14's "09 is
  not written yet" now reads as a fact about when this was written.
- "For 00 and the README": it spoke of a 00 row naming `PartsState` and
  `PartsHold` that would move. 00 names neither, so the item now says to
  list them in 08's row.

Not verified: no Swift was compiled or run. §5.31 to §5.33 and the
check-spaces rows of §5.35 and §5.36 were confirmed only through their
passing scripts, not re-derived row by row, and §5.32's area and import
probes are JS only. The provisional 09 names (`Workout.*`, `Route.*`) and
07's `TrackerMetrics.isBrokenMetric` were not checked against 07 or 09.
08's `Areas` signatures were checked only against 08 as committed at
HEAD.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read against `git diff ddecb23 2ac5180 -- src/state` (three files:
`trackerStore.js` 6129 → 6159, `spaceStore.js` 390 → 398,
`checkinDevice.js` 338 → 345; #173, P9.1, D-29), with `useAuth.js` and
`oauth-client-backend.js` read for the calls they make, 03 §2.2a and 11
§11.1 for the app's design, and the build's reports: K1.2's types, 09's
second pass, the TrackerKit verify. #172 (the boot reveal) touches nothing
here. New vectors were computed in Node 22 (`TZ=Europe/London`) from an
esbuild bundle of the working tree at `2ac5180`.

| Section | Change | Rests on |
|---|---|---|
| Scope table | `trackerStore.js` 6159, `spaceStore.js` 398, `checkinDevice.js` 345 lines; their P9.1 notes. | `wc -l` at `2ac5180` |
| 0 | Item 13 (new): several accounts on one device. | `trackerStore.js`, `useAuth.js` |
| 1.3 | `resetTrackers`' `keepDeviceSubscription`; rows for `forgetAccountOnDevice` and `deviceClockOf`. | `trackerStore.js` |
| 1.17 | `forgetCheckinDeviceAccount`'s `keepSubscription`; a row for `forgetSpacesCacheOf`. | `checkinDevice.js`, `spaceStore.js` |
| 2.15 | The workout clone's calls named as 09 declares them (`Workout.defaultMetrics(Workout.sportEntry(_:))`, `Workout.sportIds`). | 09 C-183 |
| 2.19 | `startOccurrence` builds its rkey inline, so an impossible day passes; the port never calls `occurrenceRkey(checkinId:date:n:)`. | `trackerStore.js#startOccurrence`, `Util/RecordKeys.swift`, the TrackerKit verify |
| 2.25 | Quirks 37 (a forgotten account's ops, share ledger and last-seen stay; its push-sent key goes, `forgetPushAccount`) and 38 (what `deviceClockOf` reads). | §5.37; `useAuth.js`, `pushService.js` |
| 2.29 | 09's names; `now` passed as epoch ms through `JSEpoch.ms`, never the hand conversion; the rows come from `WorkoutImport.importRows`; 20's three extra arguments. | 09 C-181, C-184, 09 §3.2's porting note; 20 C-210, C-211; `Util/Core/JSCalendar.swift` as built |
| 2.30 (new) | Several accounts: what is kept per DID (the push-sent key of an account signed out of goes), `useAuth`'s calls in order, the three Swift differences, the Swift helpers. | the three files, `useAuth.js`, `pushService.js`; 03 §2.2a; 11 C-197 |
| 3.1 | StoreTypes' row (the import's types; `RecordPatch` and `PatchValue` are 01's); `LeakRule` is K3.3's (C-28); `SnapshotCache`'s `json(did:)` and `remove(did:)`; a `StoreSignOut.swift` row; the app target's `StoreBootstrap.swift` is `AppContainer.swift`. | K1.2 as built, 00 §3.15, §3.16, 00 §5's rename row |
| 3.2 | The `PatchValue` enum and the `RecordPatch` typealias removed for 01's struct (its `init(_:removing:)`); `JoinedPart` is 01's (`Model/RepoRecord.swift`); `ImportWorkout.backfill`; `OkResult.refusal`. | `Model/Lens/RecordPatch.swift`, `Model/RepoRecord.swift`; 20 C-211; 00 §3.16, C-74 |
| 3.3 | 07's and 09's names are no longer provisional; 00 §3.7's `StoreServices` wins where this one differs; a write goes out as its own account (C-128). | 07, 09; P9.1 |
| 3.4 | `did` (observed: `unitsViewer` reads it), `unsyncedChanges`, `deviceClock(of:)`, `forgetAccountOnDevice`; `reset` writes the snapshot first; `importWorkouts`' `visibility:` and `origin:`; a pointer to 00 §3.17's halves, with P9.1's `HealthOverlay.removeAll(did:)` and `InboxRequest.did`. | P9.1; 07 §2.1.4; 20 C-209 to C-211, C-216; 21 C-223; 25 C-231 |
| 3.5 | `OutboxOp.origin`; one log for every account. | 20 C-210; P9.1 |
| 3.6 | Per-DID files; `reset()` writes the snapshot first; a forget's delete after any held write; `json(did:)` and `remove(did:)`. | P9.1 |
| 3.7 | The switch and `sessionGen`; the drain's success path checks the generation (the JS doesn't; its reload does). | `trackerStore.js#_drainOutbox` |
| 3.8 | `ToastCenter.clear()`, `ComposeRequests.clear()`, `NotificationStore.reset()` and its `initialize` dropping another DID's items, `CheckinDeviceStore.forgetAccount`'s two cases, `SpaceStore.forgetCache(of:)`. | 13 §1.3; P9.1 |
| 3.9 | Boot may run again (idempotent per DID); sign-out through `StoreSignOut`, carrying on in process; an Accounts bullet; the Locale bullet's `AppContainer`. | `useAuth.js`; 03 §2.2a; 00 §5 |
| 3.10 (new) | `StoreSignOut`: the class, its `leaving` and `arrived` calls and the account-change hub they feed (each owner's handler a row, C-129), the three paths, and what the swap means for the composition (C-127), `SupportModel`'s two calls among it. | 00 C-47, C-103; 03 §3.4; 11 §2.1; 20 C-216; 21 C-222, C-223; 22 C-226; 24 C-229 |
| 4 | Step 2 adds StoreTypes' plain types, the import's included (09's import model can follow it); step 13 the notification reset; step 14a (new), several accounts. | 09's second pass |
| 5.9 | The impossible-day rows. | Node at `2ac5180` |
| 5.37 (new) | `deviceClockOf`, `forgetAccountOnDevice`, `forgetSpacesCacheOf`, `resetTrackers`' and `forgetCheckinDeviceAccount`'s flags, computed; the swap's design rows. | Node at `2ac5180` |
| 6 | Q14 (I-58) settled at (a). | 09's second pass |

Checked and unchanged: the drain, the load, the outbox's shape and the
snapshot's keys (#173 changed none of them); `retryable` (status nil
stays retryable, which C-128 relies on); C-205 (the store never
makes the personal space) and 03's `XRPCError.base` were already in.

Not verified: no Swift was compiled or run for this pass (no store code is
built yet); §5.37's design rows have no JS counterpart and were worked out
by reading; what 21's and 25's sinks do on `.switched` and `.forgotten` is
theirs and was not decided here.

Checked again after the reconcile, the same day, line by line against the
web at `2ac5180`, the built TrackerKit and Node. That pass corrected four
things: 2.29's conversion of `now` (the hand form is one short for 8,513
of 200,001 whole-millisecond `Date`s from 1970 to 2100 in a Swift probe;
09 §3.2 forbids it); §3.4's `did`, which was `@ObservationIgnored` though
`unitsViewer` reads it; quirk 37's and 2.30's "only" (an account signed
out of loses its push-sent key too); and the app target's
`StoreBootstrap.swift`. It also gave §3.2's `OkResult` the `refusal` that
§3.4's prose, C-121 and 00 C-74 already give it, and §3.4's prose
00 §3.16's `message` for the old "raw value". It also filled in the rulings other specs wrote
for 02 that day: 20 C-216, 21 C-222 and C-223, 22
C-226 and 24 C-229 (§3.4, §3.10). It re-ran §5.37 and §5.9's
impossible-day rows from a fresh bundle, and they match. `swift test` on
`RecordKeyTests`, `LensRoundTripTests` and `RecordBuilderTests` passes:
52 tests, covering `occurrenceRkey`'s nil for an impossible day and a
`RecordPatch` key both set and removed reading as removed.

### For 00 and the README

New Swift files for 00 §4.1 (`Store/`, owner 02) and §4.6:

| Path | Contents | Suite |
|---|---|---|
| `Store/Outbox/WriteLedger.swift` | `WriteLedger` (the per-session write bookkeeping: `sent`, `tried`, `queuedHere`, `ambiguous`, `landed`, `refusedSince`, `lastSince`; `tagStatus`, `mayHaveLanded`, `ownSince`, `sinceFor`, `stamp`, `refusedPartOp`, `resetForSignOut`) | `WriteLedgerTests` (02 §5.29, §5.30) |
| `Store/Pure/DrainOrder.swift` | `DrainOrder.partFollows(_:)`, `DrainOrder.order(_:)` | `DrainOrderTests` (02 §5.27) |
| `Store/Pure/PartVersions.swift` | `TagStatus`, `PartVersion`, `PartTarget`, `RefusedPartOutcome`, `PartStart`; `PartVersions.versionsOf`, `hostVersion`, `versionOf`, `prune`, `mergePart`, `decision`, `sameRecord` | `PartVersionsTests` (02 §5.28) |
| `Store/Pure/PartBackstop.swift` | `isFolderPartRecordFor`, `carriesPrivateValue`, `unsavedPrivateWords`, `unsavedPrivateKeys`, `joinNames` (the rules over 08's `FieldPrivacy`) | `PartsStoreTests` |
| `Store/TrackerStore+Parts.swift` | the store's part plumbing (02 §1.20, §2.26) | `PartsStoreTests`, `PartsRefusalTests` (02 §5.31, §5.32) |
| `Store/TrackerStore+Areas.swift` (part 2) | the area selectors (`areaPartsState`, `folderPart(of:)`, `areaGate(for:)`, `areaMembers(of:challenges:)`, `areas(containing:)`) and writers (`createFolder`'s split, `createArea`, `seedArea`, `setAreaMembers`, `writeArea`, `updateFolder`, `toggleFolderMember`, `deleteFolder`, `restoreArea`, `dropFromAreas`, `sayAreaLeftOut`, `refusesPublicFolder`) over 08's `Areas` (02 §1.21, §2.28) | `AreasStoreTests` (02 §5.35) |
| `Store/TrackerStore+Import.swift` (part 2) | `routeWriteState(_:)`, `routeWriteState(uri:)`, `heldEntryRkeys` (cached), `importCell`, `importWorkouts(_:_:now:)` (02 §1.22, §2.29) | `ImportStoreTests` (02 §5.36) |

Test suites without a file of their own (part 2), in §4.6's `Store/` list:
`TrackerWritesTests` (02 §5.33: create, copy, update and the clone with
the measure, privacy and routes backstops and the workout lock) and
`UnitsViewerTests` (02 §5.34: `unitsViewer`, `setUnits`,
`localeChanged`). Every basename above is new in the target (08's
`Areas.swift` and `AreasTests` are `Util/Trackers/`; these are
`TrackerStore+Areas.swift` and `AreasStoreTests`).

Changed rows: `Store/Core/StoreTypes.swift` adds `SpaceBundle`'s `parts`
and `folderParts` (with 03); part 2: `PartsState` and `PartsHold` are not
in StoreTypes but in 08's `Util/Privacy/PrivateInputs.swift` (08's
C-169; 00 names neither yet: list them in 08's row, not StoreTypes'), and
StoreTypes adds `AreaPartsState`, `AreaWriteResult`, `AreaDeletion`,
`AreaSeedResult`, `RouteWriteState`, `ImportWorkout`, `ImportSkip`,
`ImportSkipReason`, `ImportRoutes` and `ImportResult` (02 §3.2); 00 §3.12
`ToastCenter` adds `static let leaveInterval: Duration =
.milliseconds(160)`, `Toast.leaving: Bool` (default false), `dismiss`
marking a toast leaving and a Task removing it after `leaveInterval` (a
second dismiss, or an unknown id, changes nothing) and `isShowing` false
while it leaves (C-125); 00 §3.8's `StoreClock` (`cal`, `locale`)
already matches 02 §3.3; the `TrackerStore+Folders` row narrows to the
raw folder path and `+Singletons` adds `setUnits`, `unitsViewer`,
`localeChanged`;
`Store/Outbox/OutboxOp.swift` adds `since: Int64?` and `versions:
[PartVersion]?`; `OutboxLog` adds the `{"puts": [...]}` line (one line per
`add(_ ops:)`); the `+Drain` row adds `enqueueBatch`, `addStamped`,
`decideRefused`; §4.6's `Store/` list adds `DrainOrderTests`,
`PartVersionsTests`, `WriteLedgerTests`, `PartsStoreTests`,
`PartsRefusalTests`, and (part 2) `AreasStoreTests`, `ImportStoreTests`,
`TrackerWritesTests`, `UnitsViewerTests`. Renames for §5: none (part 2:
none either; 00's rename table already has 02's `StoreClock.calendar` →
`cal` + `locale`).

Rulings:

- **C-118** The outbox lock is the main actor. `addStamped`, the
  drain's snapshot with its `sent` marks, and `decideRefused` are
  synchronous `@MainActor` sections with no `await` inside; no lock type
  and no actor. Why: the JS lock (`underOutboxLock`) exists only because
  every IndexedDB call awaits; the Swift outbox is synchronous (02 §3.5),
  so a section with no suspension point runs whole. 00 §6.1's isolation
  table already has `TrackerStore` and `Outbox` on the main actor; add the
  rule "never `await` inside these three" to 00 §6.4's pitfalls.
- **C-119** A part item's start (the JS `base` on a part item) is a
  transient `BatchItem.start: PartStart?`, turned into the first version by
  `WriteLedger.stamp` and never stored. `OutboxOp.base` stays the
  occurrence's merge base only (02 §2.19). Why: the JS deletes `base` from
  a part op before storing it, and the two uses never meet; one field for
  both would invite a stored part `base`.
- **C-120** `sameRecord` compares `JSONValue`s by value. The JS
  compares `JSON.stringify` texts, so a different key order reads as
  "different" there; where that happens the JS re-sends a record the host
  already has (or replaces a live op with an equal one), Swift sends
  nothing more. The host ends with the same record. Why: a `JSONObject`
  has no key order (01).
- **C-121** `StoreRefusal` gains `privateLeak` (`message` =
  `A change that would have made private space data public wasn’t saved.`)
  and `unsavedPrivate(String)` (the words `unsavedPrivateWords` composes,
  02 §1.20), returned with `ok: false` by the row writers when the JS
  toasts them and refuses; and `LeakRefusal.folder`'s `message` becomes
  `A tracker in a group’s space can’t be in an area.` (was `A tracker in a
  private space can only be in a folder in the same space.`). A row write
  that saves its public values and toasts the unsaved words returns `ok:
  true` with no refusal, as the JS.
- **C-122** (part 2) The units viewer is a computed, observed
  property: `TrackerStore.unitsViewer = UnitsViewer(system:
  Units.systemFromPreference(preferences units, locale: clock.locale),
  did: did, locale: clock.locale)`, reading an observed `localeRevision` that `localeChanged()`
  bumps; `AppContainer` (00 §3.15; was `StoreBootstrap`) calls `localeChanged()` on
  `NSLocale.currentLocaleDidChangeNotification` and
  `NSSystemTimeZoneDidChange` (02 §2.27, §3.9). `viewsClock`, `locale` and
  `timeZone` read the same revision.
  `setUnits(_:)` takes `UnitSystem`. Why: 07's C-156 removes the JS
  registry; this is the store half of it, with no stored copy to go stale
  (the JS caches by `pref|did`, quirk 36, Q15).
- **C-123** (part 2) `heldEntryRkeys` walks `trackers` in order,
  then any other key of `entriesByTracker` sorted, keeping the first
  holder of each rkey, cached on an `entriesRevision` counter. Why: the
  JS follows `entriesByTracker`'s insertion order and caches on its
  identity; a Swift `Dictionary` has neither. The two can differ only when
  two trackers hold one rkey, which needs the public repo and a space.
- **C-124** (part 2) No result enum has a case spelled `none`:
  `ImportRoutes.notKept = "none"` (the JS `routes: 'none'`), as
  `ReferralReason.noPending`; `RouteWriteState` spells its cases
  `` `public` `` and `` `private` ``. Why: inside an Optional `.none` is
  nil, so `result.routes == .none` would compile and test the wrong
  thing.
- **C-125** (part 2) A dismissed toast leaves for
  `ToastCenter.leaveInterval` (160 ms) before it is removed, by a Task,
  never the fade's end; `isShowing` is false from the dismiss; a second
  dismiss changes nothing. Under Reduce Motion it still leaves for 160 ms,
  drawn without the fade. Why: parity with PR #167 (`LEAVE_MS`), and the
  store's callers that ask "is it still up" (the dropped-write count, the
  unsaved words) see it gone at once.
- **C-126** (part 2) The area writers, `seedArea` and
  `importWorkouts` are synchronous; `importWorkouts` takes `now: Date? =
  nil` (the store's clock), and every `Areas.folderPartFor` call passes
  `clock.now()` where the JS let it default. `seedArea`'s `system: nil`
  is `unitsViewer.system`. Why: they await only the outbox add in the JS
  (02 §3.4), and 08's `folderPartFor` reads no clock (00 C-31).

Owner questions (02 §6):

- **I-55** The write ledger across a relaunch: (a) in memory only, as
  the JS (default); (b) persisted beside the outbox.
- **I-56** A part's own put refused for good: (a) dropped as the web
  drops it (default); (b) kept in a local file and offered again after the
  next whole read.
- **I-57** File protection for the snapshot and the outbox, which now
  hold private-space values: (a) `.completeUntilFirstUserAuthentication`
  stated explicitly on both (default); (b) `.complete` for the snapshot.
- **I-58** (part 2) Who declares an import's input: (a) 02's
  `ImportWorkout` in StoreTypes, 09's preview mapping its rows to it
  (default); (b) 09's row type taken as is. 09's Swift names replace 02's
  provisional `Workout.*` and `Route.*` calls when it lands.
- **I-59** (part 2) The device's region in a running session: (a)
  re-read on the locale notification, as 07's C-156 says (default);
  (b) parity with the web store, resolved only on a Units or account
  change.

Build plan (README):

- **K3.3** also: `OutboxOp.since`/`versions`, the `{"puts"}` batch line,
  and the pure `DrainOrder`, `PartVersions` and `WriteLedger` with 02 §5.27
  to §5.30 (02 §4 steps 3 and 5).
- **K3.6** also, after 08's `FieldPrivacy` port and 03's `loadSpaceBundle`
  parts (K3.2): the private parts in the store (02 §4 step 11a) with 02
  §5.31 and §5.32; then, after 08's `Areas` (P8.4), the area writers and
  selectors (step 11b) with §5.35 and §5.32's area rows; then, after 09's
  `workout` and `route`, the import (step 11c) with §5.36 and §5.32's
  import rows.
- **K3.3** also (part 2): `ToastCenter`'s `leaving` and `leaveInterval`
  with 02 §5.22's leaving rows.
- **K3.4** also (part 2), after 07's `Units`: `unitsViewer`,
  `localeChanged` and the app's locale glue (02 §4 step 6, §3.9) with
  §5.34.
- **K3.5** also (part 2): the create, update, copy and clone backstops
  (07's `cleanMeasure`, 08's `cleanFieldPrivacy`, 09's `cleanRoutes`),
  the `entryMode` lock and the workout clone (02 §4 step 8) with §5.33;
  `setUnits` with the singletons (step 9).

Added by the reconcile:

New and changed rows for 00 §4.1 (`Store/`, owner 02) and §4.6:

| Path | Contents | Suite |
|---|---|---|
| `Store/StoreSignOut.swift` (00 §3.16's row) | `StoreSignOut` gains `init(store:spaces:device:notifications:toasts:compose:celebrations:onboarding:)`, `enum Leaving { signedOut, switched, forgotten }`, the app's `leaving` and `arrived` calls (the account-change hub's, C-129; the one sink C-47 and C-103 name), the `AccountChangeHandler` protocol, and 03's P9.1 methods `flushPending`, `switchStores(to:)`, `deviceClock(of:)`, `forgetAccountOnDevice(_:)` (02 §3.10) | `StoreSignOutTests` (02 §5.37's design rows) |
| `Store/TrackerStore+Lifecycle.swift` | adds `did`, `unsyncedChanges(limit:)`, `deviceClock(of:)`, `forgetAccountOnDevice(_:)`; `reset()` writes the snapshot first (02 §2.30, §3.6) | `AccountsStoreTests` (new; 02 §5.37) |
| `Store/Persistence/SnapshotCache.swift` | adds `json(did:)` and `remove(did:)` | `AccountsStoreTests` |
| `Store/Outbox/OutboxOp.swift` | adds `origin: String?` (C-210) | `OutboxTests` |
| `Store/Core/StoreTypes.swift` | `ImportWorkout.backfill` (C-211); no `PatchValue` or `RecordPatch` (01's) | |
| `Store/HealthOverlay.swift` | adds `removeAll(did:)`, matching each tracker URI's record DID through `SpaceURI` (20 C-216) | `HealthOverlayTests` |
| `Store/IntentInbox.swift` | `InboxRequest.did`, stamped when queued; `drain()` run at `leaving` (`.switched`, `.signedOut`), a request of another DID dropped and logged without its contents (21 C-223) | `IntentInboxTests` |

00 §4.3 gains `Tracker/App/AccountChangeHub.swift` (owner 02: the hub
over the container's objects, its handlers in 02 §3.10's order;
C-129). 00 §3.12's `ToastCenter` gains `clear()`, and the
`CelebrationCenter` line `reset()` (§3.8, §3.10). In 02 §3.8 (no 00 table):
`ComposeRequests.clear()`, `NotificationStore.reset()`, and
`NotificationStore.initialize(did:)` with another DID drops its items (13
§1.3); `CheckinDeviceStore.forgetAccount` of an unbound DID removes its
keys only; `SpaceStore.forgetCache(of:)`. §4.6's `Store/` list adds
`AccountsStoreTests`.

Renames for §5 (09 lists them too): 02's provisional `Route.importTimes`
→ `WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)`,
`Route.isRouteShape` → `WorkoutRoute.isRouteShape`, and
`defaultMetrics(record.sport ?? null)` →
`Workout.defaultMetrics(Workout.sportEntry(record.sport))`; 02's
`PatchValue` enum and `RecordPatch` typealias → 01's (the rename row
00 already has). 02's app-target `StoreBootstrap.swift` is now
`AppContainer.swift` in §3.1 and §3.9, as 00 §5's row says.

Pitfalls for 00 §6.4:

- A debounced snapshot must be written before a reset that keeps the
  file (`persistNow()`): the web writes on every change, so a switch that
  skips it can lose the last change, a clock running only on this device
  among them.
- A success path that resumes after an account swap must re-check the
  session generation before it touches state. The JS drain doesn't after
  a write lands; its reload makes that safe, an in-process swap doesn't.
- A queued write is sent with its own DID's token, never the active
  account's (C-128).
- A module that keeps anything per account and is not a row of the
  account-change hub keeps the account left's state after an in-process
  switch; the web's reload hides this (C-129).
- 09's `Date` pitfall (a `Date` becomes epoch ms or a string only
  through 01's `ISOTime.string(_:)` and `JSDate.parseMs`, or inside
  TrackerKit `JSEpoch.ms`, never `(t.timeIntervalSince1970 *
  1000).rounded(.towardZero)`) covers 02's `importWorkouts` `now`, which
  now follows it (§2.29); no second line.

Rulings:

- **C-127** An account switch rebinds the same stores in process.
  `AppContainer` (00 §3.15) keeps every `let`; `StoreSignOut.switchStores(to:)`
  calls the hub's `leaving` for the account left (C-129), clears the
  toasts, the composer queue, the celebration (a deferred one too,
  `CelebrationCenter.reset()`) and first run, `reset()`s the store
  (its snapshot written first and kept, with its outbox ops and device
  keys) and the space store (cache kept), then `initialize`s the store,
  the notification store and the space store for the next DID, then calls
  the hub's `arrived`. A sign-out that carries on resets as a sign-out,
  then switches. 00 §3.16's
  `StoreSignOut` init gains `notifications:`, `toasts:`, `compose:`,
  `celebrations:` and `onboarding:`. Why: the views hold the container's
  instances, and every per-account cache is keyed by DID, so a rebind
  reaches what the web's reload reaches without rebuilding the view tree.
  Owners 02, 03 (`AuthSession`'s calls), 11 (the shell's start-over), 23
  (the App).
- **C-128** A write or a read goes out as its own account.
  `LiveStoreServices` sends every read and each write (`putRecord`, `deleteRecord`, `spacePutRecord`,
  `spaceDeleteRecord`, `sendComposedPost`) with the token of the `did` it
  is given, never the active one; with no token for that DID it throws
  `XRPCError(status: nil, code: "ACCOUNT_CHANGED")` without a request, so
  the op stays queued. Why: the switch waits at most 4 s for the drain
  and the client re-points in process, so a pass of the account left can
  still be sending; under the next account's token it would land in the
  wrong repo or come back 4xx and be dropped. An answer to a call sent as
  another DID never touches the active account's sign-in state (03 §3.4,
  row 36). Owners 02, 03.
- **C-129** One hub carries every account change.
  `StoreSignOut.leaving(did, why)` runs first on every path (`.switched`,
  `.signedOut`, `.forgotten`), before anything of `did` is reset, and
  `arrived(did)` runs last in `switchStores(to:)` (a switch, an account
  added at sign-in, a sign-out that carries on), never at launch or at a
  sign-in with nothing bound. `AppContainer.live()` sets both to the app's
  `AccountChangeHub` (`App/AccountChangeHub.swift`), which awaits each
  `AccountChangeHandler` in a fixed order: the intent inbox, the shell,
  the glance surfaces (widget snapshot and timelines, Spotlight,
  donations, the Live Activity), `ReminderCenter`, Health, Foundation
  Models' caches, `SupportModel`, then `SocialCaches` and `AppViewTrust`
  (§3.10's table). Each owner's spec states its handler's cases; a
  handler never throws and puts network or Health work in a `Task`; no
  module learns of an account change any other way (no boot effect
  watching `store.did`, no second sink). Why: the web's reload reaches
  every module at once; in process, one ordered list is the only way to
  be sure the inbox drains as the account left before the shell starts
  over, and that nothing is missed. Owners 02 (the hub and its order),
  03 (`ReminderCenter`), 11 (the shell), 13 (`SocialCaches`,
  `AppViewTrust`), 20 and 25 (Health), 21 (the inbox and the glance
  surfaces), 22 (its caches), 24 (`SupportModel`).
- **I-58** is settled at (a): 02 declares `ImportWorkout` in
  `Store/Core/StoreTypes.swift` and 09's `importRows` returns it.
- Applied here, from rulings other specs wrote with 02 among their
  owners: 20 C-216 (`HealthOverlay.removeAll(did:)`, §3.4), 21
  C-222 (the widget snapshot rewritten at `leaving`) and C-223
  (`InboxRequest.did`, the inbox drained at `leaving`; §3.4, §3.10), 22
  C-226 (its caches removed at `leaving` on `.signedOut` and
  `.forgotten`) and 24 C-229 (`support.forgetToken(of:)` at
  `leaving`, never on `.switched`; `accountChanged(to:)` once
  `switchStores(to:)` has bound the stores; §3.10). Each is now a row of
  the hub (C-129): the hub lives in the app; what each case does is
  its owner's.

Build plan (README):

- **K3.3** also: `Store/Core/StoreTypes.swift`'s plain types, the import's
  included (`ImportWorkout`, `ImportResult`, `ImportSkip`,
  `ImportSkipReason`, `ImportRoutes`, `RouteWriteState`), and
  `ToastCenter.clear` and `ComposeRequests.clear` (02 §4 step 2). 09's
  "The import's model" item can follow K3.3.
- **K3.6** also, after K3.1's `AuthSession` accounts and K3.2's per-DID
  tokens in `LiveStoreServices` (C-128): several accounts (02 §4
  step 14a: `unsyncedChanges`, `deviceClock(of:)`,
  `forgetAccountOnDevice`, `SnapshotCache.json`/`remove`,
  `SpaceStore.forgetCache(of:)`, `NotificationStore.reset`, then
  `StoreSignOut`'s switch and forget, `CelebrationCenter.reset()`, the
  `AccountChangeHandler` protocol and the app's `AccountChangeHub`) with
  02 §5.37. 11's in-process swap item follows it; each module's handler
  (K3.7's Health clean-up among them) joins the hub with that module.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Read against `git diff 2ac5180 7ad3c23 -- src/state` (`trackerStore.js`
6159 → 6199; `libraryStore.js` new, 125 lines) and
`src/hooks/useAuth.js` (its `resetLibraries()`), for packet 02: #177's
rest (P9.2, P9.3, D-30: the goal trigger and a copy's goal) and #176
(P10, D-31: the library count and the small library store). Each item
was checked against main at `7ad3c23`; the whole `trackerStore.js` diff
is the five hunks carried here. No bench runs the store's halves, so the
new rows were computed with Node 22 (`/opt/node22/bin/node`,
`TZ=Europe/London`, en-US, the clock pinned to `2026-12-17T12:00:00Z`)
from an esbuild bundle of `trackerStore.js` at `7ad3c23`, the outbox,
toasts and the composer hand-off stubbed, the post's agent faked.

| Section | Change | Rests on |
|---|---|---|
| Front matter | Web baseline `7ad3c23`; `trackerStore.js` 6199 lines; `libraryStore.js`'s row (owner 14). | `wc -l` at `7ad3c23` |
| 0 | Item 14 (new): Books and films. | `trackerStore.js`, `libraryStore.js` |
| 1.6 | `syncConnectedTracker`'s `records` and `capped`; `syncLibraryCount` and `networkAccount` (new rows). | `trackerStore.js` |
| 1.11 | `copyTracker`'s row: a goal's plan restarts. | `trackerStore.js` |
| 1.17 | `libraryStore.js` (new; 14 owns it): its state, where it meets this store, `resetLibraries`. | `libraryStore.js`, `useAuth.js` |
| 2.11 | Given records; `syncLibraryCount`; `networkAccount` and its callers. | `trackerStore.js`, `library.js` |
| 2.12 | The goal trigger: `countFrom: 'start'` read by `deriveGoalStatus`, the latch `goal:<start day>` for a goal counting from a `startDate`; in Swift 04's `GoalEngine.deriveGoalStatus` with `clock.now()` and `Dates.stampDay`. | `trackerStore.js`, `goals.js`, `metrics.js` |
| 2.15 | `copyTracker`: a goal with a plan restarts from the source record's `createdAt` (`restartedGoal`); any other `startDate` moves to today; which goals have no plan; in Swift 04's `GoalPace.hasPlan`, `restartedGoal` read as `?? goal`, and `Dates.dayStamp`. | `trackerStore.js`, `goalPace.js` |
| 2.24 | The library bullet: never persisted; the web's three faults. | `libraryStore.js` |
| 2.30 | Sign-out: `resetLibraries()` after `resetSpaces`. | `useAuth.js` |
| 3.1 | `+Connections` holds `syncLibraryCount`; `Store/LibraryStore.swift` listed (owner 14). | names list |
| 3.3 | The pure utilities gain 04's `GoalPace.hasPlan`, `GoalPace.restartedGoal`, `Dates.dayStamp` and `Dates.stampDay`. | 04 §3 |
| 3.4 | `syncConnectedTracker(_:history:records:capped:)`, `syncLibraryCount(_:records:capped:)`; `networkAccount` is `did`. | `trackerStore.js` |
| 3.8 | `LibraryStore`'s place (14 §3.9) and what this spec needs of it, `@MainActor` among it. | `libraryStore.js` |
| 3.9 | Sign-out bullet: `libraries.reset()`. | `useAuth.js` |
| 3.10 | `StoreSignOut.init` gains `libraries:`; `libraries.reset()` at sign-out step 4 and switch step 5 (a switch's read in flight would count the next account's trackers from the left one's records); nothing at forget; the composition paragraph. | `useAuth.js`, `libraryStore.js`; Swift difference |
| 4 | Step 8 (the copy's goal needs 04's `GoalPace`), step 12 (given records; the goal trigger needs 04's `countFromDay`), step 14b (new). | — |
| 5.15 | The goal trigger with counting from a start: 15 rows, computed. | `trackerStore.js` at `7ad3c23`; Node 22 |
| 5.20 | Books and films' count: 14 rows, computed; `check-library.mjs` L345's two rows; the JS-only cases marked (a JSON object for `records`, the overlap of two calls). | `trackerStore.js` at `7ad3c23`; `check-library` L345 |
| 5.22 | The library store's tests are 14's. | — |
| 5.33 | A copy's goal: 11 rows, computed (row 1 is `check-goal-pace.mjs` L507's "not gone by" row). | `trackerStore.js` at `7ad3c23`; `check-goal-pace` L507 |
| 5.37 | Three design rows for the library store's resets. | design |
| 1.11 | Reconcile: `copyTracker`'s row says a plan's dates move from its `startDate`, else the source's `createdAt`, and that a connection, a library's too, is re-stamped. | `trackerStore.js#copyTracker`, `goalPace.js#restartedGoal` (`from`) |
| 2.11 | Reconcile: a Books or Films tracker's copy keeps its library (`libraryOf` reads no stamp) and counts from now (12 §9.3). | `trackerStore.js#copyTracker`, `library.js#libraryOfConnection`; Node 22 (`r0203/cplib.mjs`) |
| 2.15 | Reconcile: the Swift calls named as 04 §3.12 declares them, `hasPlan(_:_:cal:)` (the one-goal overload reads the same `value.goal`) and `restartedGoal(_:now:countFrom:cal:)` with `countFrom` nil, over a `TrackerRef` built from `fields`; the restart counts from the source record's `createdAt` when the goal has no `startDate` (confirmed against the JS and §5.33's rows 2 and 3). | 04 §3.12; `kinds.js#goalOf`, `trackerStore.js#copyTracker` |
| 3.7 | Reconcile: 14's `LibraryStore` is `@MainActor`. | 14 §3.9 |
| 3.8 | Reconcile: `LibraryStore`'s API listed as 14 §3.9 declares it; the records handed over as `LibraryRecord.json`; why awaiting `syncLibraryCount` holds nothing open (given records: no read, a synchronous enqueue, the drain on its own timer). | 14 §3.9; §3.3, §3.5, §3.6, §5.20 |
| 3.9 | Reconcile: the library store's live environment, wired from this store (`did` with `client.agent(as:)`, `ConnectivityProvider`, `trackers`, `syncLibraryCount`, the clock). | 14 §3.9; 03 §3.4 (`agent(as:)` nonisolated) |
| 5.33 | Reconcile: a Books or Films tracker's copy, 2 rows, computed. | `trackerStore.js` at `7ad3c23`; Node 22 (`r0203/cplib.mjs`) |
| 5.15 | Reconcile: the goal's posts cite 06 §2.19 (`logShareFigure`), §2.16 (`accountabilityPost`) and §5.17, which holds the same four posts; the four recomputed, the same. | 06 §2.16, §2.19, §5.17; `shareLog.js`, `shareText.js` at `7ad3c23`; Node 22 (`f02/js/posts.mjs`) |
| 5.20 | Reconcile: the suite is `ConnectedSyncTests` (`Tests/TrackerKitTests/Store/`), as 00 §4.6 lists it; `AutoEntryDiffTests` keeps the pure diff. | 00 §4.6, C-9 |
| 2.2 | Reconcile: `findSessionConflicts` counts time sessions only (a `trackerKind` other than `time`, or a `fields` array, is skipped), and its order is C-19's and C-20's; the paragraph said it did not filter by `trackerKind`. | `analytics.js#findSessionConflicts` lines 359 to 386 at `7ad3c23`; 04 §2.8.1, §3.4 |
| 3.1 | Critic (2026-12-18): the `+Connections` line no longer lists `networkAccount`, which Swift has none of; it says `did` stands in (§3.4). | §1.6, §3.4; 14 §3.8; 00 §4.1 |
| 3.1, 3.2 | Critic (2026-12-18): `StoreTypes.swift` declares no `SessionConflict`: the type, with its nested `Stop`, is 04's (`Util/Analytics/Analytics.swift`, built at K2.2 wave 1), and `timerConflicts` holds it; a second public type of the name would not compile in TrackerKit. | 00 §3.16, §4.1, §5, C-20; `Analytics.swift` at `cbf4c1d3` |
| 3.1, 3.2 | Critic (2026-12-18): `StoreTypes.swift` declares neither `ToastKind` nor `HapticKind`. `ToastKind` is `Store/ToastCenter.swift`'s (00 §3.12), and that file's line names it; `HapticKind` is 05's `HapticIntent` (`Util/Platform/HapticIntent.swift`), which the store's `haptic` closure (§3.4) takes. A copy here would put two public enums of one name in TrackerKit. | 00 §3.12, §3.13, §4.1 (the StoreTypes and `HapticIntent` rows), §5 (`HapticKind` → `HapticIntent`) |
| 3.1, 3.8 | Critic (2026-12-18): §3.8 declares `ToastKind` and `ToastAction` at file level in `Store/ToastCenter.swift`, beside `ToastCenter`, copied from 00 §3.12: `ToastAction` is not nested in the class and has `public init(label:perform:)`, so the app and 05's toast closures name it unqualified and another module can build one. §3.1's `ToastCenter.swift` line names both. Type-checked with `swiftc` 6.4.1 `-swift-version 6`: a second module builds a `ToastAction`, pushes it and runs it. | 00 §3.12, §3's preamble (a `public init` for what another module constructs); 05 §3.3 |
| 3.8 | Critic (2026-12-18): `ToastCenter` declares `public init()` as 00 §3.12 does, so the app can construct it; the block's first comment says each of its classes has an explicit `public init`, as 00 §3's preamble lists them (their parameters are not fixed here). Type-checked with `swiftc` 6.4.1 `-swift-version 6`: a second module builds `ToastCenter()` and pushes a toast; without the `init`, "'ToastCenter' initializer is inaccessible due to 'internal' protection level". | 00 §3.12, §3's preamble |

A second reading recomputed every added row with the same set-up
(§5.15's 15, §5.20's 14 and L345's two, §5.33's 11) and ran
`check-library.mjs` (119 pass, under `America/Los_Angeles` as it pins)
and `check-goal-pace.mjs`; none differed. It also put a latest reading
going down with a By when through the copy (its plan restarts: a By when
of 31 Dec moves to 16 Mar, `startDate` today) and a reading with a daily
cadence (no plan: only its `startDate` moves), which §2.15's sentence on
goals with no plan now follows.

What the packet had wrong or left out, followed from the code:

- 176-02-sync: `syncLibraryCount` also answers `{ ok: false }` through
  `syncConnectedTracker`'s own guards (a tracker the store doesn't hold,
  one not a connected `number` tracker, a sync of it already running);
  and it is the library store's `countAll`, not `syncLibraryCount`, that
  skips space trackers (§2.11).
- 176-02-small-store: the web resets the library store only at sign-out;
  the port must also reset it at a switch, or a read in flight lands on
  the next account (§3.10 step 5).

Reconcile items checked and left: `useJoinedChallenge` is a hook in
`src/hooks/`, outside this spec's `src/state/` scope; 11 §3.8 carries its
`Groups.phaseOf` (05 §2.10.9 names the wrong owner). `syncLibraryCount`
handing `deriveEntries` record values (check-library L349's source check)
is §2.11 and §5.20 already. `syncConnectedTracker`'s optional `records`
and `capped`, `syncLibraryCount` and `networkAccount` are §1.6, §2.11 and
§3.4 already, as 20 §7.3 and 21 §6.3 cite them; §5.37's library rows are
the ones 14 §5.4 cites.

### For 00 and the README

- 00 §3.16 and §4.1 (`Store/StoreSignOut.swift`):
  `init(store:spaces:device:notifications:toasts:compose:celebrations:onboarding:libraries:)`
  (P10; 14's `LibraryStore`, built with the other leaf stores in
  `AppContainer.live()`). C-127's text names the `init` too.
- 00 §4.1: `Store/LibraryStore.swift` is 14's (14 §3.9); 02 §3.1 lists
  it. `Store/TrackerStore+Connections.swift` gains `syncLibraryCount`
  and `syncConnectedTracker`'s `records:`/`capped:`. No new 02 file.
- 00 §4.6: the new rows go in `SharingStoreTests` (§5.15),
  `TrackerWritesTests` (§5.33) and `StoreSignOutTests` (§5.37). §5.20's
  rows (the old ones too) are `ConnectedSyncTests` in
  `Tests/TrackerKitTests/Store/`, which 00 §4.6 lists
  (`AutoEntryDiffTests` is the pure diff).
- No new ruling and no new owner question.
- Build plan: K3.5's copy (§4 step 8) restarts a goal's plan once
  K2.2's wave 3 has 04's `GoalPace.hasPlan`, `restartedGoal` and
  `Dates.dayStamp`. K3.6's connections (§4 step 12) take
  `syncLibraryCount` and the given records, and its auto-share's goal
  trigger waits on the same wave (`GoalEngine.countFromDay`,
  `Dates.stampDay`). K3.6's several-accounts item takes `StoreSignOut`'s
  `libraries:` once 14's `LibraryStore` exists (§4 step 14b).
- 00 §7 C-127 (what `switchStores(to:)` clears) and C-47 (what
  `StoreSignOut` runs over) gain the library store: `libraries.reset()`
  at a sign-out and at a switch, nothing at forget (§3.10).
- For 14: `LibraryStore.reset()` must drop the entries and every read in
  flight, and a read landing after it must neither write its entry nor
  call `syncLibraryCount` (§3.10 step 5, §2.24). It
  reads the account from `TrackerStore.did` (no `networkAccount` in
  Swift) and counts through `syncLibraryCount(_:records:capped:)`,
  passing whole rows as JSON objects `{ uri, cid, value }` or their
  values.
- For 06: the posts in §5.15 (`Hit my goal on Pages since Dec 1: 3 of
  3.`) are `logShareFigure`'s words for a goal counting from a start; 06
  owns them, and 06 §2.19 and §5.17 carry them.

## Update log (2026-12-25: as built)

The store is built (README K3.3 to K3.7b). Corrected in place: §2.6, §2.8,
§2.12, §2.14, §2.21, §3.5, §3.6, §3.7, §5.17. The rest, where §3 and the
files differ:

| Section | As built |
|---|---|
| §1.17, §3.8 | `createGroup` isn't built: it left a group on the host, unlisted, when a person or the name was refused. Start something together makes its group with `createGroupSteps`, as New group does (13 §8.5) |
| §2.10 | a space's entries stay while its tracker does, however many loads fail to read them (the web's too since 2026-12-25) |
| §2.24, §6 Q7 | `markAllRead` skips a NaN time (C-45), which both sections left open |
| §2.28, §2.29, §2.30 | §2.28 item 4 needs no gate check of its own: a held part makes the area's gate `ready`; `dropPart`'s branch for a part in another personal space isn't ported, there being one an account (skey `self`); a sign-out and a switch call `libraries.reset()`, a forget of another account doesn't |
| §1.19, §2.25 #18 | signed out, the check-in setup's actions and the quick log refuse without a word (C-97) |
| §3.2, §3.4, §3.5 | `ts`, `since`, `tag`, `lastSince` and every scaled value are `Int` (C-2); `ConnectionDiff` is `AutoEntryDiff` (C-9); `HapticKind` is `HapticIntent`; `SeedGroup` is `FolderDef` and `QuickLogLayout` is `QuickLogState` (00 §5) |
| §3.2, §3.3 | `MilestoneStatus` has `held`; `StoreFiles` and `StoreTimers` are in `Store/Core/`, `SamplePath` in `Util/Connections/` |
| §3.4 | the writers take typed lenses, not `JSONObject`: `[EntryImage]`, `[FieldValue]`, `GameRound`, `GameResult?`, `Preset?`, `TrackerVisibility`, `CheckinSchedule?`; they return `CheckinDef`, `OkResult` or `CounterResult` |
| §3.4 | the replay's times: `startClock(at:)`, `stopClock(at:)`, `addListEntry(at:)`, `tapToggle(date:at:)`, `untapToggle(date:)`, `logNumber(at:)` (00 §3.17) |
| §3.4 | `init` takes `links: AppLinks`; `challengeSelfProgress` returns `GoalStatus?`; `previewConnection` is nil signed out; `foregroundResync` is in `TrackerStore+Lifecycle.swift` |
| §3.8 | `createGroupSteps` is nil where spaces don't work; `SpaceStore.start(did:)`; `SpaceMember` is a struct |
| §3.10 | the sign-out ends at `sessionEnded()`; `StoreSignOut` takes `libraries:`; only what was never sent outlives a sign-out in the outbox's file |
| §5.9 | `n` is an `Int`, so the row with 1.9 has nothing to assert |
| §5.24 to §5.26 | the fake host answers an absent record with `code: 'RecordNotFound'`; `check-shell.mjs` sets `error:`, which the store doesn't read, so every load in that group is partial there |
| §5.32 | the area rows are `AreasRefusalTests` |

Found by random runs of two devices and two accounts against a failing host
(500, 502, 503, 408, 429, 401, 400, no answer, a write that landed and lost
its answer; kills, full and shut disks, clock jumps, four time zones), and
left: two devices answering one check-in at once (I-122, mended since, below);
a clock from a device whose time is ahead (I-127); a kill in the middle of a
pass on a full disk may send an older version again.

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: §2.11 (a read cut short, 00 C-249), §2.12
(a post that waits, C-248), §2.8 (the host's clock and its tracker), §2.10,
§2.19 (`swapRecord`, I-122; 128 entries, I-41 (a)), a day's note (C-257),
"no such record" (C-250), the order of an Undo, a new step's `order`,
`areaPartsTaken`, and no `createGroup` in either app. Suites:
`ConnectedSyncTests`, `SharingStoreTests`, `ClockTwoDevicesTests`,
`OccurrenceStoreTests`, over the vectors of the web's `check-sync.mjs`.

## Update log (2026-12-26: Delete account)

00 I-110 settled, C-258; the contract is `docs/design/account-deletion.md`.
Here: `Leaving.erased(inUse:)`, `eraseAccountOnDevice(_:inUse:)` and
`stillHolds` (§3.10), Forget taking the queued ops too (§5's quirk 37),
`mayWrite(_:)` before anything is written, queued, sent or read,
`closeForDeletion()` (10 s at most for the write that is out), `erase(_:)`,
`Outbox.removeQueued(where:)`, `OutboxLog.forgetSent(of:)` and
`ClockMemory.forget(did:)`. The first drain after a sign-in asks first whether
the account was emptied since (`tracker-first-drain-<did>`, the contract's
§4.6). Suite: `DeletionOnADeviceTests`.

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2. Here: §2.8 and §5.6 (a clock whose session is there has
been stopped, 00 C-273; `ClockResolution.drop` in place of `dropSingleton`),
§3.3 (a read goes out as its own account too, C-128), §2.27 (the viewer's
locale, C-274), "Couldn’t queue an offline change." not said beside a question
that has just said it (C-241), and the web's `tracker-only-here-<did>`. Suites:
`ClockResolutionTests`, `ClockTwoDevicesTests`, `LiveStoreServicesTests`.

## Update log (2026-12-26: Apple Health's past)

`26-health-history.md` is the spec (00 C-276 to C-279). Here: what `flush()` leaves
out and who sends it, the pause, what `pending` counts, and copies that go only as new
entries (§2.4); `changesLeft` over `pending(for:)` (§2.30); the two puts' `RateLimit?`
and `spaceGetRecord` (§3.3); `Outbox.pending(for:)` (§3.5); the hub's row 5 (§3.10).
New files: `TrackerStore+HealthPast`, `+HealthPastAsked`, `+HealthPicks` and
`+HealthRange`. Suites: `HealthPastDrainTests`, `HealthPastPassTests`,
`HealthPastPicksTests`, `HealthPastKeptTests`, `LiveStoreServicesTests`.

## Update log (2026-12-28: your Bluesky follows and blocks)

`27-bluesky-graph.md` is the spec (00 C-284). Here: `graph`, `graphSettings`,
`bsky` and what reads them (its §3); `isFollowing`, `isBlocked`, `blockedDids`
and `ownBlockRead()` answer from both sources; `follows` and `blocks` stay this app's
records; the four mutations go through the exceptions; the device's
`tracker-bsky-graph-<did>`, let go of where the snapshot is. Suites:
`BskyGraphStoreTests`, `BskyGraphModelTests`.

## Update log (2026-12-27: spaces in the live form, the space store)

00 C-290. §1.17, §2.23, §2.30, §3.10 and §5.13: `SpaceStore` lists by type
(`SpaceService.ownSpaces(did:)`), keeps what each account's host serves under
that account's own key, reads the members a group publishes where it isn't
yours, shares one read of a group's name between the rows that ask, and asks
again where that read failed. A switch of account keeps what its host was heard
to serve; a sign-out forgets it (§1.17's row says why the web's can't differ).
What an earlier build kept in the alpha's form is dropped where it is read: the
space cache, the queue (§3.5) and a deletion's flag
(`docs/design/account-deletion.md` §4). `spacesKnown(of:)`
also finds a space named only by an area or an entry. The preview's `-spaces
member` and `member-closed` (../README.md's table of arguments) are a group
somebody else made. Suites:
`SpaceStoreTests`, `StoreSignOutTests`, `AccountsStoreTests`, `OutboxLogTests`,
`GroupPageModelTests`, `PreviewStoreTests`.

## Update log (2026-12-28: Atmosphere Groups, the store)

D-34, 00 C-292 and C-296. New: §2.23a, §5.13a, §1.17's `groupStore.js`, and
`AtGroupStore` in §3.1 and §3.8. `tracker-groups-<did>` joins §2.30 and §3.6:
a switch keeps it, a sign-out, a forgotten account and a deletion remove it.
`NotificationStore` holds the groups' rows beside the AppView's (§1.17, §2.24,
§3.8), and a build with no AppView no longer calls its silence a failure.
`StoreSignOut`, `SocialContext` and `SocialServices` take the new parts (§3.8,
§3.10); the hub's row 8 clears the groups' pictures. `AtGroupService` changed
with it: `capabilities()`, a group's own host silent is an error, and
`leave(_:mayGoOn:)` (03 §2.8.17).

## Update log (2026-12-28: Atmosphere Groups, the data layer gone over again)

00 C-297 new, C-296 amended. §2.23a: what is written whole is read again first,
and `setRoles`, `saveRole`, `saveRule` and `setTrackingRoles` take what was shown
(`from:`, §3.8); the words for what is gone; the profiles and rosters read again
where the app is back in front; groups switched off during a read; the invites
only the host has; a request whose roster couldn't be read; one tracker space
however often it is asked for. 03 §3.4 tells the stores when what the server can
do changes. Suites: `AtGroupStoreTests`, `AtGroupActionsTests`, `AtGroupLeavingTests`,
`AtGroupAccountsTests`.

## Update log (2026-12-28: Atmosphere Groups, gone over by others)

00 C-299. §2.23a: only the group's own repo is read before a write, right before it,
and what the app doesn't know in a record goes back with it; what is refused with
nothing sent has more words; what counts as a group (`isKnown`); a closed roster is
let go of; groups read eight at a time and kept once; that you ask to join is kept
before the host is asked; the quarter of an hour of C-296 runs from the last whole
read. Suites: `AtGroupMeanwhileTests` new, `AtGroupStoreTests`, `AtGroupSpacesTests`,
`AtGroupActionsTests`, `AtGroupLeavingTests`.

## Update log (2026-12-29: a group's rules, and their order)

§2.23a: `setRuleOrder` for `moveRule`, one save for as many moves as were made (13
§6.10). What another admin does meanwhile it treats as `moveRule` did. Suites:
`AtGroupActionsTests`, `AtGroupMeanwhileTests`, `AtGroupLeavingTests`.

## Update log (2026-12-31: what a tracker reached)

Web D-46, P21.3; 00 C-305. §1.11 `recordReached`; §2.15 a copy drops `reached`; §2.24
`ReachedRecorder`. Suite: `ReachedRecorderTests`.

## Update log (2027-01-01: the faults noted and left, and your other apps)

§2.3 a pass that left something behind is tried again by itself (C-317, `RetryTests`).
§2.5 a part found alone is left out first and deleted by the next load that finds it so
(web-faults AY; `LoadSettlesTests`, `PartsStoreTests`, `AreasStoreTests`). §2.11
`importPastFrom`, `readOtherApps`, and a seeded tracker's past (D-45, C-314;
`OtherAppsTests`, `SeedOnboardingTests`); §2.20 a seeded tracker in a private space
(C-315). The week's reflection (22 §11.3) is kept beside the snapshot: `WeekStoreTests`.

## Update log (2027-01-01: the account read once, straight from its host)

00 C-330. §1.3, §2.5, §2.10: one whole read a launch with a space or without
one, none beside another as the app comes back to the front, and nothing of a
load applied once its session was refused. §2.5, and 03 §3.5a: where the public
records come from. (`ResyncTests`, `OwnReadsOnADeviceTests`)

## Update log (2027-01-01: a launch's other reads)

§1.6, §2.11, §3.4, §5.20: a source read once for every tracker that counts it, what
is asked for while a count runs made after it, and a save's count changing only the
days the save changed (web `c8fe5884`; `SharedSourceTests`, `LibraryStoreTests`).
§1.17, §2.23a: 00 C-331, who is in a group read by what shows them
(`AtGroupMembersTests`).
