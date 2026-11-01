# 02 · The store (`src/state/`) port spec

Scope: everything under `src/state/`:

| JS file | Lines | What it is |
|---|---|---|
| `src/state/trackerStore.js` | 5970 | The optimistic, offline-first store: all records of the signed-in account, every mutation, load/flush lifecycle (the head-gated resync, the bounded snapshot), refused writes, the two-lane drain (public and space, held ops, closed groups, per-lane retry), connected-tracker sync, auto-share (and posts kept for later), the running clock (the singleton read-compare), singletons, check-ins and occurrences, Delete what I wrote |
| `src/state/outbox.js` | 284 | Durable write queue (IndexedDB `tracker-outbox-v2`, a memory fallback when IndexedDB won't open), keyed `did::collection::rkey` (+ space); `discardSpace` |
| `src/state/syncStore.js` | 120 | `{ online, pending, held, heldClosed, heldWhy, syncing, waited }` for the sync words, and `heldWords`; owns the online flag, signed in or out |
| `src/state/spaceStore.js` | 1394 | atproto Spaces on the October 29 alpha: the spaces check, your own listings (three types), the group rows (both kinds: app-made and Open Social), refusals and closed groups, members, labels, the group host lookup, Join, Delete what I wrote, group links (one-directional, trackerStore imports it) |
| `src/state/checkinDevice.js` | 338 | Device-local check-in settings (times, window, remind), Later, Let go, keyboard-shortcut flag |
| `src/state/shareStore.js` | 63 | Device-local auto-share bookkeeping (cadence counters, first-post flag, milestone latches) |
| `src/state/toastStore.js` | 83 | Toast queue; per-toast clocks that hold while focused or pointed at |
| `src/state/celebrationStore.js` | 93 | One pending celebration + nested holds + retraction |
| `src/state/loadErrorStore.js` | 41 | Counts the screens drawing their own "didn’t load" card, so the app-wide toast stands aside |
| `src/state/notificationStore.js` | 83 | AppView notifications + last-seen read state |
| `src/state/onboardingStore.js` | 32 | Manual replay flag for first run |
| `src/state/uiStore.js` | 50 | Bluesky composer hand-off registry (queue of 5) |
| `src/state/router.js` | 21 | navigate()/location bridge (app-target only in Swift) |

Everything here was read in full on this branch (cd47124). Pure helpers the
store calls that live in other scopes (utils/services) are named with their JS
path; their own port specs own them. A few that are welded to store semantics
(`utils/checkinFlowMerge.js`, `utils/tid.js` deterministic rkeys,
`utils/spaceUri.js`, `constants/spaces.js`, `analytics.findSessionConflicts`,
`utils/checkin.js#withoutDeviceFields`, `utils/connection.js#datedByKey` and
`#partialReadFloor`, `spaceService#loadSpaceBundle`'s answer) are restated
here where the store's behaviour depends on their exact output.

**One process on iOS.** Several web rules exist only because two tabs (or an
installed app beside a browser tab) share one outbox: the Web Lock around the
drain (`tracker-outbox-<did>`) and around posts kept for later
(`tracker-share-<did>`), the journal's `stored` mark read against a whole
outbox read (`complete`), and a tab's handling of another tab's still-queued
clock (`foreignQueuedClock`, `foreignQueuedStop`). The iOS app is one process
and the only writer of its outbox (00 §7 C-16), so the port leaves those out
(iOS-only decision; each is named where it sits). Everything else ports.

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
   (cold-paint cache), written 400 ms after the changes stop (at once when the
   page is hidden, and at once for a clock on a space tracker), held to 2.5
   million characters by keeping newer days only (`trimmedBefore`), (c)
   enqueue one durable op per PDS record into the outbox, (d) a debounced
   (200 ms) background `flush()` drains the outbox to the PDS while online.
   Nothing is ever rolled back on a transient failure. At launch the queued
   ops are laid over the painted snapshot, so an offline launch shows them.
3. **Outbox ops coalesce by key** `did::collection::rkey` (or
   `did::space::collection::rkey` for a permissioned-space record): a newer op on
   the same record replaces the older one (last write wins). Each op has a
   unique `id` so the drain only deletes the exact op it wrote (`deleteOpIf`).
4. **Drain rules**: ops are written oldest `ts` first, one at a time, each
   re-read from the outbox just before it goes (a newer edit replaced it: the
   later pass writes that one). Two lanes, public and space: a server's
   failure for now (5xx, 429, 408, a timeout with a status) stops only its own
   lane, and that lane is tried again on its own clock (5 s doubling to
   5 min); offline, no status at all, or a lapsed session stops the whole
   pass. A space op the session can't write is **held** (kept, never dropped,
   not sent again) for one of three reasons: the sign-in doesn't cover it
   (`caps`), the group is closed to you (`closed`, puts only), or this
   session's read of the space was refused for the sign-in or the host
   (`read`). A space op into a group someone else runs that nothing has read
   yet this session waits while the spaces store reads it. Any other error is
   *permanent*: the op is dropped; the puts a pass drops are said once, with
   their count ("A change couldn’t be saved and was reverted." / "2 changes
   couldn’t be saved and were reverted."), a dropped tracker put is
   remembered as *refused* (`state.refused`), and the pass triggers a reload.
   A public `put` whose record names a space URI anywhere is dropped unsent
   (the leak backstop). The running clock's singleton is read before a timer
   op is written (point 7).
5. **`resync()` = `await flush()` then `await load()`** (order matters).
   `load()` first asks the repo's head (`getLatestCommit`, 3 s): when it is
   where the last whole public read left it and nothing was written from
   here since, the public reads are skipped and the store's own copy stands.
   Otherwise every collection is read in parallel; a failed read keeps what
   the store had for that collection (a *partial* load); a failed entries
   read fails the whole load. Spaces are read every time and merged; a space
   read that fails, for now or for good, never drops your own private records
   while the space is yours (point 11). Local writes that were still queued,
   or flushed after the load began, are laid back over the result (journal +
   overlay) so a load can never erase a write made while it was in flight.
6. **Singletons** (`preferences`, `progress`, `referral`, `profile`, `checkins`,
   rkey `self`) are merge-written; a merge over a value that was never confirmed
   would wipe the PDS record, so writers refuse (or read first) unless the
   singleton is *known* (`state[slice] != null || known.has(slice)`).
7. **The running clock** is the `to.atpota.tracker.timer/self` singleton (public
   tracker) or device-local only (tracker in a space). One global clock; stop
   commits a time-session entry. `load()` resolves the clock against the outbox
   (`resolveClock`) so a stale PDS read can never stop/resurrect a clock. The
   singleton is never written blind: each timer op names the clocks this
   device knew it could replace, and the drain reads the singleton first; a
   clock it never saw is never overwritten or deleted (the later start wins,
   the earlier is committed as a session), and a clock that another device
   stopped is never put back up by a category or note change.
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
11. **Closed groups and held records.** A group closed to you
    (`spaceStore#isSpaceClosed`: not a member any more, deleted, switched off,
    …) takes no new write: every action that would put a record there
    refuses before its optimistic change, with one toast, resolving
    `CLOSED_REFUSAL` (`{ ok: false, refused: 'closed' }`, or `null` for the
    creates). Deletions still go, a stopped clock's session is still kept.
    Your records in a space the store can't read or write right now stay in
    the store, each marked `held: <code>` (01 §1.4), so a screen locks or
    marks them and never takes them for a fresh read. Delete what I wrote
    clears your records in a closed group on the PDS, then drops what the
    store holds and has queued there (§2.10).
12. **A day the store hasn't read** (a snapshot cut to fit, or a space whose
    entries listing stopped at its cap): a write that builds on a day's value
    there (a counter step, a set, an add, an edit, a clear) is refused with
    `{ ok: false, refused: 'not-loaded' }` and "That day hasn’t loaded yet.
    Try again in a moment." until a load reads those entries whole.
13. **Waiting on the session's word.** A device signed in before paints its
    snapshot before the backend says the session still stands; until it
    answers, no load and no drain runs (`holdLoadsUntil`), and a no signs
    out and resets the store.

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
| `_lastSpaceKey` | `null` | Last space key `subscribeSpaces` saw (`spaceKey()`, §2.10) |
| `_pendingSpaceKey` / `_appliedSpaceKey` | `null` / `null` | A space key change left to a load already on its way to its merge; the key the last applied load merged (`loadPendingSpaces`) |
| `_spaceMergeAhead` | `0` | Loads (a resync's included, from before its flush) that have yet to reach their space merge; while above 0 a space set change needs no load of its own |
| `_spaceTrackerReads` | `Map<spaceUri, Set<nsid>>` | Tracker collections the last applied load read whole per space |
| `_spaceFailStreak` | `Map<spaceUri, n>` | Consecutive loads in which a space refused one of its collections for good (`'definite'`) |
| `SPACE_FAIL_LIMIT` | `3` | After 3 such loads the refusal is an answer: it no longer marks the load partial (the records stay) |
| `_spaceUnread` | `Map<spaceUri, Set<nsid>>` | Collections the last applied load didn't read whole per space; their kept records carry `held: 'unreachable'` when nothing says more |
| `_closedAsked` | `Map<spaceUri, {}>` | A group whose own-records read was refused for good with no closed code named: this run's `confirmSpace` ask (`askClosedCode`) |
| `_clearedSeen` / `_clearedAt` | `Map<uri, at>` | `spaceStore.cleared` times already handled; when each space was cleared this session |
| `_clearingSeen` / `_putsDuringClear` | `Map<uri, at>` / `Map<uri, [{collection, rkey}]>` | Clears out now as last seen; space puts the PDS answered while one was out (deleted again once it returns) |
| `_heldSpaceOps` | `Map<opKey, { id, why: 'caps'\|'closed'\|'read', space, code }>` | Space ops held this session (§2.4) |
| `_waitingSpaces` | `Set<spaceUri>` | Spaces with ops waiting on their first read this session |
| `_lastSpaceCaps` | `null` | `JSON.stringify(spaceState.capabilities.spaceTypes)` last seen; a change releases held ops |
| `_retry` | `{ public: { delay, timer }, space: { delay, timer } }` | Each lane's retry wait and timer (§2.4) |
| `_closedToastAt` | `0` | ms of the last closed-group toast (one per 2 s burst) |
| `_persistTimer` / `_snapHorizon` | `null` / `null` | The 400 ms snapshot timer; the days the last snapshot kept (`null`: all) |
| `_trimmed` | `null` or `{ before: 'YYYY-MM-DD', scopes: Set<'public'\|spaceUri> }` | A cut snapshot painted the store: the days before `before` in each scope aren't in the store until a load reads that scope's entries |
| `_truncatedScopes` | `Set<spaceUri>` | Spaces whose entries the last load that read them listed only in part (in the snapshot as `cutScopes`) |
| `_orphans` | `[{ uri, space }]` | Trackers deleted while their scope was cut; KV `tracker-orphans-v1-<did>` (§2.15) |
| `_repoPds` / `_repoPdsAsking` | `undefined` / `false` | The account's PDS origin from `describeRepo` (`null` when it couldn't be found); an ask in flight |
| `_cleanRev` / `_writeGen` | `null` / `0` | The repo rev the last whole public read was taken at; bumped by every enqueue and every dropped write (`repoMoved`) |
| `_lastPublicPartial` / `_publicTrackerFails` | `false` / `Set<substrate>` | The last applied load's public read was partial; which substrates' public tracker listings failed (`trackerReadWhole`) |
| `_connSyncedAt` | `Map<trackerUri, string>` | `${rev}\|${JSON.stringify(connection)}` of each connected tracker's last forward sync that finished ok |
| `_timerSeen` | `null` or `{ tracker, startedAt }` | The clock the timer singleton held as this device last saw it (a load, or its own write) |
| `_timerWaits` / `_timerWantsLoad` | `Map<opId, { seq, at }>` / `false` | Timer ops waiting for their clock's tracker to load (§2.8) |
| `_authHold` | `null` | The session's answer the loads and drains wait on (`holdLoadsUntil`) |
| `_saidNotDurable` | `false` | The "won’t keep changes offline" toast was said this session |
| `_sendingShares` | `null` | The pending-share send in flight |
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
const PERSIST_DELAY_MS = 400
const SNAPSHOT_BUDGET = 2500000                    // characters (JSON string length)
const SNAPSHOT_HORIZONS = [730, 365, 180, 90, 30]  // days kept, as the snapshot is cut
const REPO_HEAD_TIMEOUT_MS = 3000
const RETRY_MIN_MS = 5 * 1000
const RETRY_MAX_MS = 5 * 60 * 1000
const LOCKED_RETRY_MS = 3 * 1000                   // web only: another tab holds the drain lock
const TIMER_WAIT_MS = 60 * 1000
const SYNC_CONCURRENCY = 3
const FORWARD_READ_MARGIN_MS = 2 * 24 * 60 * 60 * 1000
const HELD_SPACE_CODES = new Set(['ScopeMissingError', 'InsufficientScope', 'MethodNotImplemented', 'XRPCNotSupported', 'NotImplemented'])
const PARTICIPANT_NAME_GRAPHEMES = 64, PARTICIPANT_NAME_BYTES = 100
const COMMENT_GRAPHEMES = 1500, COMMENT_BYTES = 3000
export const CLOSED_REFUSAL = Object.freeze({ ok: false, refused: 'closed' })
const orphansKey = (d) => `tracker-orphans-v1-${d}`
const pendingSharesKey = (d) => `tracker-share-pending-${d}`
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

`LEAK_REFUSED` (verbatim, curly apostrophes), worded by where the private
record is (`leakWords(kind, uris)`; a group is never called a space):

```js
// uris → the spaces they name (a URI that names none is left out), in utils/groups.js#placesWords's words with
// me = this store's did: your own space 'your private space', someone else's 'a private space', a group this app
// made 'a private group', an Open Social group 'a group'; a space and a group together joined with ' or '
// ('your private space or a private group'); groups of both kinds 'a group'; none named → 'a private space'.
// noun: 'space' (no group among them), 'group' (all groups), 'space or group' (a mix).
function privatePlace(uris) {
  const spaces = …map(spaceOfUri).filter(Boolean); const groups = spaces.filter((sp) => groupKindOf(sp)).length
  const place = placesWords(spaces, { me: did }) || 'a private space'
  return { place, noun: !groups ? 'space' : groups === spaces.length ? 'group' : 'space or group' }
}
const LEAK_REFUSED = {
  folder:    ({ place, noun }) => `A tracker in ${place} can only be in a folder in the same ${noun}.`,
  widget:    ({ place }) => `Trackers in ${place} can’t be added to a dashboard yet.`,
  milestone: ({ noun }) => `A project can only link to a private tracker kept in the same ${noun}.`,
  challenge: () => 'Only a tracker kept in the same place as the challenge can join it.',
  like:      ({ place }) => `Likes aren’t available in ${place} yet.`,
  comment:   ({ place }) => `Replies aren’t available in ${place} yet.`,
  checkin:   ({ place }) => `Trackers in ${place} can’t be in a check-in.`,
  drained:   ({ place }) => `A change that would have made something in ${place} public wasn’t saved.`,
}
const leakWords = (kind, uris = []) => LEAK_REFUSED[kind](privatePlace(uris))
```

The URIs each refusal words by: `folder` the members it dropped; `widget` the
widget's `tracker`; `milestone` the project's own space, or the link for a
public project (`spaceOf(project) || trackerUri`); `like` and `comment` the subject;
`checkin` the space trackers in the list; `drained` every space URI the
dropped public puts of a pass named (`spaceUrisIn`, the same walk as
`namesSpace`, depth 16). So `widget` for a tracker in your private space reads
"Trackers in your private space can’t be added to a dashboard yet.", for one
in a group this app made "Trackers in a private group can’t be added to a
dashboard yet." and for one in an Open Social group "Trackers in a group
can’t be added to a dashboard yet." (Groups worded apart from spaces landed
in 1781e0f; the last code round words each kind of group and your own space
apart, through `utils/groups.js#placesWords`.)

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
referral, profile, timer, checkins (setup singleton), checkin (one occurrence),
membership` (01 §2.9: written only by `spaceStore#joinGroup`, never held here).
The two check-in NSIDs differ by one letter: always go through the constants.

### 1.2 The state shape (`INITIAL_STATE`, verbatim)

```js
{ status: 'idle', trackers: [], entriesByTracker: {}, folders: [], challenges: [],
  participations: [], follows: [], likes: [], blocks: [], dashboards: [], widgets: [],
  preferences: null, progress: null, referral: null, profile: null,
  runningTimer: null, timerConflicts: [], pendingReferrer: null,
  checkins: null, checkinRecords: [], loadedAt: null, settledAt: null,
  spacesBehind: null, error: null, retrying: false, refused: [], connectionNotes: {} }
```

| Key | Type | Notes |
|---|---|---|
| `status` | `'idle'\|'loading'\|'ready'\|'error'` | `ready` from a snapshot paint OR a landed load. A load that starts from `'error'` keeps `'error'` until it lands (`retrying` says it is running), so the gate never swaps the app back to the boot screen (§2.5) |
| `trackers` | `TrackerRow[]` | `{ substrate, uri, cid, rkey, space?, held?, value }`, sorted newest first (`byNewest`); `held` on a space record the store keeps but this session can't treat as read or can't write (01 §1.4, §2.10) |
| `entriesByTracker` | `{ [trackerUri]: EntryRow[] }` | Each list sorted `byEntryTime`. After a load a tracker with no entries has NO key (the overlay also deletes a key its deletes empty, and `deleteTracker` deletes the key), but the optimistic deletes (`clearDay`, `deleteTimeEntry`, `deleteListEntry`, `deleteRow`, `deleteGameSession`, a connected sync that removes every auto day) leave an empty array `[]` under the key until the next load. Readers must treat a missing key and `[]` alike. Optimistic rows are `{ rkey, value }` (no `uri`, no `cid`); loaded rows `{ uri, cid, rkey, value }` |
| `folders`, `challenges`, `participations` | `Row[]` | `{ uri, cid, rkey, space?, held?, value }`, newest first |
| `follows`, `likes`, `blocks`, `dashboards`, `widgets` | `Row[]` | `{ uri, cid, rkey, value }`, newest first (public repo only) |
| `preferences`, `progress`, `referral`, `profile`, `checkins` | `Row \| null` | rkey `'self'`; `null` = absent OR not read (see `known`) |
| `runningTimer` | `{ trackerUri, startedAt, category, note } \| null` | `category`/`note` are `string \| null` |
| `timerConflicts` | `[{ trackerUri, startedAt, sessions: [{ rkey, endedAt, seconds }] }]` | from `findSessionConflicts` |
| `pendingReferrer` | `{ did, ref } \| null` | resolved `?ref=` code awaiting the user's yes/no |
| `checkinRecords` | `Row[]` | occurrence records, sorted `byOccurrence` |
| `loadedAt` | `ms \| null` | last load this session whose EVERY read came back (never from the snapshot) |
| `settledAt` | `ms \| null` | last load this session that came back at all (complete, partial or failed) |
| `spacesBehind` | `null \| 'wait' \| 'failed'` | after a whole load (`loadedAt` set), the spaces store named a set of spaces (your groups' first listing, a group joined or left) that no load applied since has merged: `'wait'` until a load whose merge covers it lands with every challenge and participation listing in it read (then `null`; mergeSpaceData's `listsUnsure`), `'failed'` once every load settled without merging it (Try again loads). Status stays `'ready'` with the old `loadedAt` meanwhile, so `utils/ownRecords.js#ownRecordsState`'s `{ spaces }` answer reads it (final sweep S6, rule 9). Reset on `initTrackers` and sign-out; never in the snapshot |
| `error` | `string \| null` | message of a failed first load |
| `retrying` | `bool` | true while any load that started from `'error'` is in flight (Try again, the reconnect and foreground resyncs); false otherwise |
| `refused` | `string[]` | at:// URIs of trackers whose put the server refused for good this session (§2.4); a new array whenever it changes; cleared on reset |
| `connectionNotes` | `{ [trackerUri]: 'uncounted' \| 'undated' }` | What a connected tracker's last forward sync couldn't do (§2.11); cleared by a sync that counted, by a disconnect and by a delete; never in the snapshot (this launch only) |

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
(`useClaimRefused`). Many screens treat `settledAt` as "the PDS has answered"
(`useLoadSettled()` is that bit alone, for `hooks/useReminders.js`); the
tracker page and its settings, the Trackers row, the board tile and the
settings preview read `useConnectionNote(uri)` (§1.6); spaces screens and
tracker rows read `held` through `utils/spacesView.js#heldKind` (06).

### 1.3 Lifecycle and sync

| JS | Signature | Behaviour |
|---|---|---|
| `initTrackers` | `(agent, did, handle)` | No-op without agent/did. If `loadedFor` is another DID → `resetTrackers()`. Sets agent/did/handle (handle only if truthy). If `loadedFor === did` → return. `loadedFor = did`; `initCheckinDevice(did)`. `_trimmed = null`, `_truncatedScopes = ∅`, `_orphans = readOrphans(did)`. Snapshot: if `cached && cached.trackers` (an empty array is truthy) → `_truncatedScopes` = the snapshot's `cutScopes` (strings that are space URIs); `known` = cached `known` filtered to the five singleton slice names; when `cached.trimmedBefore` is a non-empty string, `_trimmed = { before, scopes: {'public'} ∪ every space of a key of `cached.entriesByTracker` ∪ every space of a cached tracker }` (a space tracker whose every entry was cut still has its space cut); set `status: 'ready'`, every cached slice (missing arrays → `[]`, missing singletons/clock → `null`), with `markHeld` over trackers, folders, challenges and participations (§2.10: the spaces store is still `'idle'` here, so only a closed code a record already carries stands), `timerConflicts = conflictsOf(cached.entriesByTracker or {})`, `loadedAt: null, settledAt: null, error: null`. No snapshot → `set({ ...INITIAL_STATE, status: 'loading' })`. Attach the listeners once. `outbox.countOps(did).then(n => setSync({ pending: pendingCount(n), online: isOnline() }))`. With a snapshot: `layQueueOverSnapshot()`. `resync()` (not awaited, errors swallowed) |
| `layQueueOverSnapshot` | private | `gen`, `seq = appliedLoadSeq`; `outbox.getOps(did)`; session changed, a load applied meanwhile (`seq !== appliedLoadSeq`) or no ops → nothing; else every op as `{ op, queued: true }` through `overlayLocalWrites` over trackers, entries, every `LIST_SLICE` and `SINGLETON_SLICE` slice; a queued `timer/self` op sets `runningTimer` (`clockFrom(record)` for a put, `null` for a delete) unless the clock running now is device-local; `set({ ...slices, timerConflicts: conflictsOf(...) })`. So an offline launch over an older snapshot shows what is queued, and a tap builds on it (00 C-43) |
| `resetTrackers` | `({ forgetSnapshot = false } = {})` | A snapshot still waiting is written first (`flushPersist`), unless it is about to be forgotten (then its timer is cancelled). `_snapHorizon = null`, `_trimmed = null`, `_truncatedScopes = ∅`, `_orphans = []`. If `forgetSnapshot && did`: remove the snapshot and `tracker-orphans-v1-<did>`, `forgetCheckinDeviceAccount(did)`. `sessionGen++`; clear agent/did/handle/loadedFor/stopping; clear flush timer + `_flushP`; `clearRetries()`; clear `_counterState`, `_syncing`, `journal`, `activeLoads`; `_lastSpaceKey=null`; `_lastResyncAt=0`; `known=new Set()`; `_occSeen.clear()`; `_timerSeen = null`; `_confirming.clear()`; `_saidNotDurable = false`; `_repoPds = undefined`; `_cleanRev = null`; `_sendingShares = null`; `_spaceTrackerReads`, `_spaceFailStreak`, `_spaceUnread` new Maps; `_spaceMergeAhead = 0`; `_pendingSpaceKey = _appliedSpaceKey = null`; clear `_clearedSeen`, `_clearedAt`, `_clearingSeen`, `_putsDuringClear`, `_closedAsked`, `_connSyncedAt`, `_timerWaits`, `_heldSpaceOps`, `_waitingSpaces`; `_timerWantsLoad = false`; `_lastPublicPartial = false`; `_publicTrackerFails = ∅`; `_lastSpaceCaps = null`; `_refused.clear()`; `_claimed.clear()`; `_deletedTrackers.clear()`; `_dropped = { id: 0, count: 0, uris: [] }` (a dropped-write toast still up is not dismissed); `retries = 0`; `initCheckinDevice(null)`; `set({...INITIAL_STATE})` (so `retrying: false, refused: [], connectionNotes: {}`); `setSync({ pending: 0, held: 0, heldClosed: 0, heldWhy: {}, syncing: false })` (which also clears `waited`). The outbox is KEPT (keyed by DID; drains next sign-in) |
| `attachConnectivityListeners` | private | `online` → `if (agent && did) resync()`; `pagehide` → `flushPersist()`; `visibilitychange` to hidden → `flushPersist()`. Nothing on `offline`. `syncStore` flips `online` itself from module load, signed in or out, and its listener was added first, so the flag is already true when this runs (§1.17) |
| `resync` | `async ()` (private; exported as `refresh`) | `_lastResyncAt = Date.now()`; `ahead = holdSpaceMerge()` (the load this resync runs is on its way from now, so a space set change meanwhile needs no load of its own); `try { await flush() } catch {}` (a drain that throws never keeps the load from running); `await load({ ahead })`; finally `ahead.release()`, `loadPendingSpaces()` |
| `startForegroundResync` | `({ minIntervalMs = 30000 } = {}) → stop()` | On `visibilitychange` to visible (or `pageshow` with `persisted`): if agent && did && online && `Date.now() - _lastResyncAt >= minIntervalMs` → `resync()` |
| `useForegroundResync` | hook | mounts the above once |
| `holdLoadsUntil` | `(answered: Promise<bool>)` | `_authHold` = `answered` mapped to `ok !== false` (a rejection is false); cleared when it settles (if still the same). The spaces store waits on the same answer (`holdSpacesUntil`). `hooks/useAuth.js#signInEarly` calls it for a device that was signed in before (§3.9) |
| `load` | `async ({ ahead = null } = {})` | §2.5 |
| `flush` | `() → Promise` | No agent/did → resolved. `_authHold` → wait for it, then `flush()` again if it said yes. Re-entrant: returns the in-flight `_flushP` (callers awaiting it really wait). Else, where the browser has Web Locks: `navigator.locks.request('tracker-outbox-<did>', { ifAvailable: true }, lock => lock ? _drainOutbox() : scheduleRetry(LOCKED_RETRY_MS))` (a tab that finds another draining doesn't wait on it); without them `_drainOutbox()`. `_flushP` = that promise, cleared when it settles if still the same. **iOS: no lock** (one process); the re-entrancy is the whole single-drain rule |
| `scheduleFlush` | private | If a timer is pending, nothing; else `setTimeout(flush, 200)` |
| `scheduleRetry` / `resetRetry` / `clearRetries` | private `(ms = null, lane = 'public')` / `(lane)` / `()` | §2.4 "Retries" |
| `_drainOutbox` | private async | §2.4 |
| `bumpPending` | private | `setSync({ pending: pendingCount(await countOps(did)) })`, on error `setSync({ pending: getSync().pending })` |
| `pendingCount` | private `(n) → n` | `max(0, n - _heldSpaceOps.size)`: what will sync by itself; held ops are said apart (`syncStore.held`) |
| `newOpId` | private | `${Date.now().toString(36)}-${(++_opSeq).toString(36)}-${Math.random().toString(36).slice(2, 8)}` |
| `noAccount` | private `() → bool` | `!did`: no account bound (signed out, or `initTrackers` never ran). See "No account" below |
| `repoMoved` | private | `_writeGen++; _cleanRev = null` (every enqueue, every dropped write: the next load reads the repo) |
| `enqueue` | `async (op)` | No `op.did` → return (signed out; a backstop behind `noAccount`). Assign id. `repoMoved()`. `journalWrite(op)` BEFORE the first await. `await outbox.addOp(op)`; on failure `journalForget(op)`, toast `'Couldn’t queue an offline change.'` (`'error'`), return (the outbox's memory fallback means this almost never fires, §1.17). `journalStored(op)`; `sayIfNotDurable()`; `await bumpPending(); scheduleFlush()` |
| `enqueuePut` | `(collection, rkey, record, space = null, { evenIfClosed = false } = {})` | `dest = space \|\| inferSpace(collection, record)`; the closed-group backstop: `!evenIfClosed && refuseClosedGroup(dest)` → `load()`, resolve (nothing queued; every writer asked first, §1.5); `dest` → `noteSpaceWrite(dest)` (your PDS lists a space once you've written there, so the spaces store counts it among yours now); op `{ key: opKey(did, collection, rkey, dest), did, type:'put', collection, rkey, record, space: dest, ts: Date.now() }` |
| `enqueueDelete` | `(collection, rkey, space = null)` | op `{ key: opKey(did, collection, rkey, space), did, type:'delete', collection, rkey, space, ts }` (no inference, no closed check) |
| `enqueueOps` | `async (list)` | `list` = `[{ type, collection, rkey, record?, space? }]`; empty or no did → return. One `ts` for all; a put with a space → `noteSpaceWrite`; ops built with fresh ids; `repoMoved()`; journal all; ONE `outbox.addOps(ops)`; failure → forget all + the queue toast; `journalStored` each; `sayIfNotDurable()`; `bumpPending`, `scheduleFlush`. Used by the delete cascade, a connection sync and the orphan sweep |
| `enqueueDeletes` | `(collection, rkeys, space = null)` | `enqueueOps(rkeys.map(rkey => ({ type: 'delete', collection, rkey, space })))` |
| `sayIfNotDurable` | private | once a session, when `outbox.isDurable()` is false: toast `'This browser won’t let the app keep changes offline. Keep it open until they’ve synced.'` (`'info'`, 8000). iOS words: §3.5 |
| `persist` | private | No did, or a timer already set → nothing; else a `PERSIST_DELAY_MS` (400 ms) timer that calls `writeSnapshot()`. So a burst of changes writes the snapshot once |
| `flushPersist` | private | A timer set → clear it and `writeSnapshot()` now (pagehide, hidden, reset) |
| `persistNow` | private | `persist(); flushPersist()`: written at once. For what only the snapshot holds: a clock on a space tracker (`putRunningTimer`, `clearRunningTimer`), and the store after Delete what I wrote |
| `writeSnapshot` | private | §2.5 "The snapshot" |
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
| `journalStored(op)` | | the journal entry is this op → `stored = true` (it is in the outbox now). **Web only** (two tabs, §2.6) |
| `journalFlushed(op, dropped=false)` | | If the journal entry is not this op (`j.op.id !== op.id`) → return. If `dropped` or no load active → delete; else `j.done = ++writeClock` |
| `journalForget(op)` | | delete if the journal holds this exact op id |
| `beginLoad()` | `→ token` | `activeLoads.set(++_loadToken, writeClock)` |
| `endLoad(token)` | | delete token; `floor = activeLoads.size ? min(marks) : writeClock`; delete every journal entry with `done <= floor` |
| `localWritesFor(token, queuedOps)` | `→ Map<key, {op, queued}>` | §2.6 |
| `overlayLocalWrites(slices, local)` | `→ slices` | §2.6 |
| `byNewest(a, b)` | | `String(b.value?.updatedAt \|\| b.value?.createdAt \|\| '').localeCompare(String(a.value?.updatedAt \|\| a.value?.createdAt \|\| ''))` |
| `conflictsOf(entriesByTracker)` | `→ conflicts` | `findSessionConflicts(...)`, or `state.timerConflicts` itself when the two JSON-encode the same (so its readers don't redraw). Every place that set `timerConflicts` goes through it |
| `clockFrom(v)` | | `v?.tracker ? { trackerUri: v.tracker, startedAt: v.startedAt, category: v.category \|\| null, note: v.note \|\| null } : null` |
| `sameClock(a, b)` | | same `trackerUri` and same `startedAt` |
| `resolveClock(timerRec, timerLocal, epochAtStart)` | `→ { running, handoff?, dropSingleton? }` | §2.8; `dropSingleton` is now the clock the public record holds (or null), not a flag |
| `settleClock({handoff, dropSingleton})` | | `dropSingleton` → `enqueueTimerDelete(dropSingleton)`; `handoff` → `commitClockAt(handoff.running, handoff.endedAt)` (both fire-and-forget) |
| `commitClockAt(running, endedAt, { fromFields = false })` | async | under 1000 ms → return; tracker = current(running.trackerUri); none → `fromFields && !_deletedTrackers.has(uri)` → `commitClockFromFields`, else return; a session from the same `startedAt` already on the tracker → return; else `addTimeEntry(tracker, {startedAt, endedAt, category, note}, { evenIfClosed: true, evenIfArchived: true })` (an archived tracker takes it too: the time was spent, and no clock is left to unarchive and stop) |
| `commitClockFromFields(running, endedAt)` | async | a session for a clock whose tracker this store can't see, from the singleton's own fields: `{ $type: entry, tracker, trackerKind: 'time', date: todayLocalDate(start), value: round((end - start)/1000), startedAt, endedAt, visibility: 'unlisted', createdAt: now, choice?, note? }` at a fresh TID, `enqueuePut(…, null, { evenIfClosed: true })`. Visibility isn't known here, so it is off your profile, the narrower |
| `mergeSpaceData(base, read, early, startedAt)` | async `→ { trackers, entriesByTracker, folders, challenges, participations, partial, listsUnsure, entriesRead, entriesCut, unread, spaceKey }` | §2.10 |
| `withHeldSpaceRecords(base)` | | base + every space record already in state (trackers re-sorted byNewest; entries for space-URI trackers copied over) |
| `markHeld(list, slice)` / `withHeldMarks(slices)` / `refreshHeldMarks()` / `heldCodeFor(space)` | | §2.10 "Held marks" |
| `holdSpaceMerge()` | `→ { release() }` | `_spaceMergeAhead++`; `release` (idempotent) decrements, floor 0 |
| `startSpaceBundles()` | `→ Map<space, Promise<bundle>>` | the spaces store `'ready'` and supported: `loadSpaceBundle` for every space in `allSpaceUris()` whose type this sign-in covers, started beside the public reads; else empty |
| `loadPendingSpaces()` | | a pending space key, no load still on its way to its merge, signed in → clear it; `load()` when it isn't the key the last applied load merged |
| `spaceKey(st)` | `→ string` | `` `${st.supported}:${st.dataEpoch \|\| 0}:${allSpaceUris().map(u => typeCovered(u) ? u : `!${u}`).join('\|')}` `` (a space whose type this sign-in doesn't cover is marked, so a sign-in that comes to cover it changes the key) |
| `dropClearedSince(slices, since)` | | removes from `trackers`, `folders`, `challenges`, `participations` and `entriesByTracker` every record of a space `_clearedAt` says was cleared after `since` |
| `trimmedDay(tracker, date)` / `refuseTrimmedDay(tracker, date)` | `→ bool` | §2.9 "Days the store hasn't read" |
| `entriesReadFor(scopes)` | | a load read these scopes' entries whole: drop them from `_truncatedScopes` and `_trimmed.scopes` (`_trimmed = null` once empty) |
| `scopeCut(scope)` | `→ bool` | `_trimmed?.scopes.has(scope) \|\| _truncatedScopes.has(scope)` |
| `sweepOrphans(read)` | | §2.15 |
| `lookUpRepoPds()` / `repoHead(pds)` | private | §2.5 "The head gate" |

### 1.5 Spaces and the leak rule

| JS | Signature | Purpose |
|---|---|---|
| `namesSpace(v, depth=0)` | `→ bool` | string → `isSpaceUri(v)`; non-object/null or `depth > 16` → false; else any value (object values or array items) recursively |
| `canReference(dest, uri)` | exported `→ bool` | `target = spaceOfUri(uri)`; `!target \|\| target === (dest \|\| null)` |
| `spaceOf(record)` | exported | `record?.space \|\| spaceOfUri(record?.uri) \|\| null` |
| `inferSpace(collection, record)` | private | For field in `['tracker','challenge','subject']` in that order: if the field is a string with a space: return that space iff `spaceAcceptsCollection(parseSpaceUri(space).type, collection)`, else return `null` (the FIRST space-naming parent decides; it does not keep looking). No parent names a space → `null` |

| `CLOSED_REFUSAL` | exported `{ ok: false, refused: 'closed' }` (frozen) | What an action resolves when it would put a record into a group closed to you |
| `closedWords(code)` | private | `` `${groupRefusedWords(code) \|\| 'This group isn’t open to you right now.'} That change wasn’t saved.` `` (`utils/spacesView.js#groupRefusedWords`, §2.21) |
| `refuseClosedGroup(space)` | private `→ bool` | `code = space ? isSpaceClosed(space) : null`; none → false; toast `closedWords(code)` (`'error'`) unless one went in the last 2 s (a burst says it once); `_closedToastAt = now`; true |
| `spaceOfTarget(target)` | private | a string → `spaceOfUri`, else `spaceOf(record)`; `\|\| null` |
| `closedRefusal(target)` | private `→ CLOSED_REFUSAL \| null` | `refuseClosedGroup(spaceOfTarget(target)) ? CLOSED_REFUSAL : null` |
| `refuseUnofferedGroup(space)` | private `→ bool` | a new tracker (`createTracker`, so `copyTracker` and `joinChallengeByClone` too) into a group on a group host (`groupKindOf(space) === 'hosted'`) that `spaceStore#writableGroups` doesn't offer (it offers one only once the host's row says the app is added and the group kept private, not switched off, not closed to you and covered by this sign-in, `spaceStore.js:506-514`): toast `newTrackerGroupWords(groupRowFor(space), groupOfferWhy(space))` (`'error'`; `spaceStore#groupOfferWhy` gives `{ gate: spaceGate(state), covered: spaceTypeCovered(type) }`, so a group left out only because private spaces don't work here or the sign-in doesn't cover `hostedGroup` says that, final sweep S3), true; any other space, or a hosted group it offers, false. What you already keep there stays writable (a member may write, E9) |
| `askClosedCode(space)` / `noteClosedCode(space, code)` | private | §2.10 |
| `forgetSpaceRecords(space, before = now)` | exported async `→ n` | §2.10 "Delete what I wrote" |

`spaceAcceptsCollection(type, collection)` (constants/spaces.js, 01 §3.15):
personal accepts `number, time, list, dataset, game, project, entry, folder`;
group accepts `challenge, challengeParticipant, number, time, list, dataset,
game, project, entry, folder, comment, membership`; hostedGroup the same less
`membership`. Space URIs: `at://{authority}/space/{type}/{skey}` and records
`…/{skey}/{authorDid}/{collection}/{rkey}`; `isSpaceUri(u)` is
`u.startsWith('at://') && u.slice(5).split('/')[1] === 'space'`; a group's
kind is `groupKindOf` (01 §3.4). The store never writes `membership` (the
spaces store's `joinGroup` does, over the network).

### 1.6 Connected trackers (auto-tracking)

| JS | Signature | Returns |
|---|---|---|
| `syncConnectedTracker` | `async (tracker, { history = false } = {})` | `{ ok, capped?, changed?, uncounted?, undated?, refused? }` (§2.11) |
| `syncAllConnections` | private `async (trackers, { head, unchanged })` | forward-syncs every `hasConnection` tracker, three at a time; skips one whose last ok sync was at this head with this connection when the head hadn't moved (§2.11) |
| `refreshConnection` | `(tracker)` | `syncConnectedTracker(tracker, { history: false })` |
| `backfillConnectedTracker` | `async (tracker)` | history sync; `cur = currentTracker(uri)`; only when `res.ok && !res.uncounted && cur && trackerStands(cur.uri)` → `updateTracker(cur, { connection: { ...cur.value.connection, backfilledAt: nowIso() } })` (deleted meanwhile, a put would bring it back) |
| `noteConnection(uri, note)` | private | sets or clears `state.connectionNotes[uri]` (a new object; no change → nothing) |
| `useConnectionNote(trackerUri)` | hook `→ 'uncounted' \| 'undated' \| null` | `state.connectionNotes[trackerUri] \|\| null`, selecting only that |
| `trackerStands(uri)` | private | `!!currentTracker(uri) && !_deletedTrackers.has(uri)` |
| `backfillWithFeedback` | `async (tracker)` | toasts the result (§2.11) |
| `previewConnection` | `(connection, scale = 0)` | no agent/did/collection → `null`; else `connSvc.previewConnection(agent, did, connection, scale)` → `{ records, entries, capped }` |
| `fetchRepoCollections` | `()` | no agent or no did → `[]`; else `connSvc.listRepoCollections` (null when the read failed) |
| `fetchSampleFields` | `(collection)` | no agent, did or collection → `{ sample: null, fields: [] }`; else `connSvc.fetchSampleFields(agent, did, collection)` |
| `connectTracker` | `async (tracker, connection)` | §2.11; resolves the `updateTracker` refusal (`CLOSED_REFUSAL`) without syncing |
| `disconnectTracker` | `async (tracker)` | `res = updateTracker(tracker, { connection: undefined })` (entries kept); not refused → `noteConnection(uri, null)`; resolves `res` |

### 1.7 Auto-share (Bluesky accountability)

| JS | Signature | Purpose |
|---|---|---|
| `logShareContent` | private `(tracker, { note, event='log', valueScaled, share })` | `accountabilityPost({ name, substrate, event, figure: logShareFigure(cur, entries, { valueScaled: valueScaled ?? null }), note, share: share \|\| v.share \|\| null, handle: myHandle, ref: myHandle \|\| did })` → `{ message, embed, link, ogImageUrl }` |
| `maybeAutoShare` | private async `(tracker, { isNew, note, valueScaled, prevMaxScaled })` | §2.12 |
| `maybeAutoShareMilestone` | private async `(tracker)` | §2.12 |
| `sendAutoPost(trackerUri, content, latch, { quiet })` | private async `→ 'sent' \| 'waiting' \| 'failed'` | §2.12 "Posts kept for later" |
| `sendPendingShares()` | private | after every landed load; §2.12 |
| `milestoneTaken(uri, latch)` | private | `hasFiredMilestone(did, uri, latch) \|\| a pending post for uri carries that latch` |
| `readPendingShares` / `writePendingShares` | private | KV `tracker-share-pending-<did>`: `[{ trackerUri, message, embed, ogImageUrl, latch, at }]` (entries without `trackerUri` or `message` are dropped on read; an empty list removes the key) |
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

**Closed groups and unread days.** Every writer here that would put an entry
asks `closedRefusal(tracker)` right after its `noAccount()` (and the
substrate or rkey check of its first line) and resolves `CLOSED_REFUSAL`,
writing nothing, when the tracker's group is closed to you (§1.5). The
deletes (`clearDay`, `deleteTimeEntry`, `deleteListEntry`, `deleteRow`,
`deleteGameSession`) never ask: a delete into a closed group still goes.
`tapToggle` asks only when it would complete (it clears otherwise).
`addTimeEntry` takes `{ evenIfClosed, evenIfArchived }` as a third argument,
both false by default; only a stopped or replaced clock's commit passes them
(§2.8). The day writers of a number tracker then ask `refuseTrimmedDay` and
resolve `{ ok: false, refused: 'not-loaded' }` for a day the store hasn't
read (§2.9). The order, exactly:

| Writer | Guards in order |
|---|---|
| `logNumber` | noAccount → `!usesDayRkey` → closed → archived → connected (toast) → not-loaded (on `opts.date \|\| today`) → guardrail |
| `editDay` | noAccount → `!usesDayRkey` → closed → not-loaded → connected (toast) → guardrail |
| `clearDay` | noAccount → `!usesDayRkey` → connected (silent) → not-loaded (returns `{ ok: false, refused: 'not-loaded' }`, the one time `clearDay` returns a value) |
| `tapToggle` | noAccount → closed (only when `today < 1`) → haptic → `clearDay` or `logNumber` |
| `stepCounter` | noAccount → `!usesDayRkey` → closed → archived → connected (toast) → not-loaded → haptic `'light'` (after the guards now, so a refused tap buzzes nothing) |
| `addTimeEntry` | noAccount → substrate → closed (unless `evenIfClosed`) → archived (unless `evenIfArchived`) → dates |
| `editTimeEntry`, `editListEntry`, `editRow` | noAccount → no rkey → closed |
| `addListEntry` | noAccount → blank → closed → archived |
| `addRow`, `startGameSession`, `logGameSession` | noAccount → closed → archived |
| `addGameRound`, `editGameRound`, `deleteGameRound`, `endGameSession`, `setGameResult`, `setGameOpponent` | closed → session not in state |
| `restoreEntry` | noAccount → no rkey/value → closed (resolves `CLOSED_REFUSAL`; otherwise nothing) |
| `setEntryVisibility` | noAccount → no rkey/value → closed |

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

`startClock` and `restoreClock` refuse with no account (§1.3), and with
`CLOSED_REFUSAL` when the clock's tracker is in a group closed to you (before
the clock running now is stopped); the other clock actions do nothing without
a running clock.

| Export | Signature | Behaviour |
|---|---|---|
| `isLocalClock` | `(running = state.runningTimer) → bool` | `isSpaceUri(running?.trackerUri)` |
| `localClockOrphaned` | private `(running) → bool` | §2.8 |
| `settleLocalClock` | `async () → bool` | not local → true; `await stopClock()`; `return !isLocalClock()` |
| `putRunningTimer` | private `async (running, replaces = null)` | §2.8 "Timer ops never write the singleton blind". `bumpTimerEpoch()`; local clock → `persistNow()` (no write); no did → return; else build the record, then (web only) the other-tab checks, then `clocks = timerClocks(replaces)`, `seenUp`, and enqueue the put |
| `clearRunningTimer` | private `async ()` | `was = state.runningTimer`; `local = isLocalClock(was)`; `bumpTimerEpoch()`; `set({runningTimer:null})`; local → `persistNow()`, else `persist()`; `!local` → `enqueueTimerDelete(was)` |
| `enqueueTimerDelete` | private `async (...also)` | §2.8 |
| `timerClocks(...also)` | private `async → [{ tracker, startedAt }]` | §2.8 |
| `timerPlan(op)` / `timerCommitReady(op, plan)` / `timerFlushed(op, plan, own)` / `trackerReadWhole(uri)` | private | §2.8 "The drain reads the singleton first" |
| `foreignQueuedClock` / `foreignQueuedStop` | private | **web only** (another tab's still-queued clock, §2.8) |
| `startClock` | `async (tracker, { category, note } = {}) → priorResult` | no account or no `tracker.uri` → `null`; closed → `CLOSED_REFUSAL`. `prior = state.runningTimer ? await stopClock() : null`; if a clock still runs (prior couldn't commit) → return `prior`. `running = { trackerUri, startedAt: nowIso(), category: category ?? null, note: note ?? null }`; set; persist; `putRunningTimer(running)`; return `prior` |
| `stopClock` | `() → Promise<result \| null>` | single-flight (§2.8) |
| `cancelClock` | `async ()` | no clock → return; `clearRunningTimer()` |
| `restoreClock` | `async (running) → {ok}` | no account → `{ok:false}`; refuse when a clock runs, or no trackerUri, or `startedAt` doesn't parse; closed → `CLOSED_REFUSAL`; set `{trackerUri, startedAt, category ?? null, note ?? null}`; persist; `putRunningTimer` |
| `setClockCategory` / `setClockNote` | `(value)` | no clock → return; set field (`?? null`); persist; `putRunningTimer` (fire-and-forget). No closed check (the singleton is public) |
| `resolveTimerConflict` | `async (trackerUri, dropRkeys = [], { keep } = {}) → {ok}` | tracker missing → `{ok:false}`; `keep` given but not among entries → recompute conflicts, `{ok:false}` (deletes nothing); else `deleteTimeEntry` each found drop rkey, recompute, `{ok:true}` |
| `useClock` / `useTimerConflicts` | hooks | `{ running }` / `timerConflicts`, each selecting only its slice (a write elsewhere doesn't redraw them) |

### 1.10 Projects

`toggleMilestone` and `putProject` refuse with no account (§1.3), and with
`CLOSED_REFUSAL` for a project in a group closed to you (right after the
account check), so every milestone write does.

| Export | Signature | Behaviour |
|---|---|---|
| `stripLinkedDone` | private | rows with `trackerUri` lose `done`/`doneAt` |
| `keepReachableLinks` | private `(milestones, space)` | a row whose `trackerUri` can't be referenced from `space` → `{ ...rowWithoutTrackerUri, done: false }` |
| `putProject` | private `(tracker, milestones)` | no account → `{ok:false}`; closed → `CLOSED_REFUSAL`; `record = { ...tracker.value, milestones: stripLinkedDone(keepReachableLinks(ms, spaceOf(tracker))), $type: project, updatedAt: nowIso() }`; replace tracker value in state; persist; `enqueuePut(project, tracker.rkey, record, spaceOf(tracker))` |
| `refuseLink` | private `(project, trackerUri)` | can't reference → toast `leakWords('milestone', spaceOf(project) \|\| trackerUri)` (`'error'`: the project's own place when it is private, a public project's the tracker's), true |
| `toggleMilestone` | `(tracker, milestoneId) → Promise` | `cur = currentTracker(uri) \|\| tracker`; closed (on `cur`) → `CLOSED_REFUSAL`; archived (`refuseArchived`, so it toasts `This tracker is archived. Unarchive it to log.`) → `{ok:false}`; an id that matches no row still rewrites the record unchanged (fresh `updatedAt`, haptic `'light'`); linked target → toast 'This milestone completes automatically from its linked tracker.' `{ok:false}`; `haptic(becomingDone ? 'medium' : 'light')`; flip `done`, `doneAt = !m.done ? nowIso() : undefined`; putProject; if becoming done → `maybeAutoShareMilestone(cur)` |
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
account (§1.3); every other row here writes through one of them. In a group
closed to you `createTracker` (and so `copyTracker`) resolves `null` with the
toast, and `updateTracker` (and every row writing through it) resolves
`CLOSED_REFUSAL`; `deleteTracker` still goes. `createTracker` also resolves
`null`, with its own toast, for a new tracker in a group host's group that
`writableGroups` doesn't offer (`refuseUnofferedGroup`, §1.5).

| Export | Signature | Behaviour |
|---|---|---|
| `createTracker` | `async (substrate, fields, opts = { space? }) → tracker \| null` (null: no account) | §2.15 |
| `copyTracker` | `async (substrate, record, source, opts = { visibility?, space? }) → tracker \| null` | §2.15 |
| `updateTracker` | `async (tracker, fields) → CLOSED_REFUSAL \| undefined` | §2.15 |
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
| `reachableMembers` | private `(members, space)` | keep string members `canReference(space, u)`; any dropped → toast `leakWords('folder', <the dropped>)` (`'error'`) |
| `createFolder` | `async (fields = {}) → folder \| null` | public repo always. `record = { $type: folder, visibility: 'unlisted', members: [], ...fields, createdAt: t0, updatedAt: t0 }`; `members = reachableMembers(record.members, null)`; row `{ uri: at://did/folder/rkey, cid: null, rkey, value }` prepended; put |
| `updateFolder` | `async (folder, fields = {}) → CLOSED_REFUSAL \| undefined` | closed (on the current folder) → `CLOSED_REFUSAL`; `record = { ...cur.value, ...fields, $type, updatedAt }`; if `'members' in fields` → reachableMembers(space of cur); replace; put with `spaceOf(cur)` |
| `toggleFolderMember` | `(folder, memberUri)` | add or remove; `updateFolder(cur, { members })` |
| `deleteFolder` | `async (folder)` | filter; delete with `spaceOf(folder)` |
| `createChallenge` | `async (fields = {}, opts = { space? }) → challenge \| null` | a group closed to you → toast, `null`; `record = reachableTemplate({ $type, visibility: 'public', ...fields, createdAt, updatedAt }, space)`; space → `visibility = 'unlisted'`; uri space-form or public; prepend; put with space |
| `updateChallenge` | `async (challenge, fields = {}) → CLOSED_REFUSAL \| undefined` | closed (on the current challenge) → `CLOSED_REFUSAL`; merge, reachableTemplate(spaceOf(cur)), replace, put with spaceOf(cur) |
| `deleteChallenge` | `async (challenge)` | filter; delete with spaceOf(challenge) |
| `joinChallenge` | `async ({ challengeUri, trackerUri, substrate, joinedVia, displayName }) → participation \| null` | §2.16 |
| `joinChallengeByClone` | `async (challenge, displayName) → tracker \| null` | §2.16 |
| `leaveChallenge` | `async (challengeUri)` | find participation by `value.challenge`; none → return; filter; delete with spaceOf(mine) |
| `postComment` | `async ({ subjectUri, subjectDid, subjectCollection, text, visibility = 'public' }) → comment \| null` | §2.17 (a group closed to you → toast, `null`; `text` clamped to 1500 graphemes / 3000 bytes). NOT kept in state |
| `followUser` | `async (subjectDid)` | refuse if falsy, self, already following, or blocked. rkey `` deterministicRkey(`${did}\|${subjectDid}`) ``; record `{ $type, subject, createdAt }`; prepend (replacing any for that subject); put |
| `unfollowUser` | `async (subjectDid)` | rkey = existing row's or recomputed; filter; delete (no space) |
| `likeSubject` | `async ({ subjectUri, subjectDid, subjectCollection }) → { ok, reason? }` | no uri → `{ok:false}`; space uri → toast `leakWords('like', subjectUri)` (`'error'`), `{ ok:false, reason:'space' }`; already liked → `{ok:true}`; `haptic('light')`; rkey `` deterministicRkey(`${did}\|${subjectUri}`) ``; record `{ $type, subject, createdAt, subjectDid?, subjectCollection? }`; prepend; put; `{ok:true}` |
| `unlikeSubject` | `async (subjectUri)` | rkey existing or recomputed; filter; delete |
| `blockUser` | `async (subjectDid)` | refuse falsy/self/already blocked; rkey `` deterministicRkey(`${did}\|${subjectDid}`) `` (same input as follow, different collection); prepend; put; if following → `unfollowUser` (fire-and-forget) |
| `unblockUser` | `async (subjectDid)` | mirror of unfollow |
| `setDefaultEngagement` | `(mode)` | `savePreferences({ defaultEngagement: mode \|\| 'everyone' })` |
| `setDefaultVisibility` | `(visibility)` | `savePreferences({ defaultVisibility: visibility === 'public' ? 'public' : 'unlisted' })` |
| `setShowStreak` | `(on)` | `savePreferences({ showStreak: !!on })` |
| `createDashboard` | `async (fields = {}) → dashboard \| null` | `{ $type, visibility: 'unlisted', widgets: [], ...fields, createdAt, updatedAt }`; prepend; put |
| `updateDashboard` | `async (dashboard, fields = {})` | merge; replace; put |
| `deleteDashboard` | `async (dashboard)` | owned widgets = those whose uri is in `cur.value.widgets` OR whose `value.dashboard === dashboard.uri`; remove dashboard + owned from state in one set; delete dashboard; then delete each owned widget sequentially (not bulk) |
| `createWidget` | `async (dashboardUri, fields = {}) → widget \| null` | `fields.tracker` a space URI → toast `leakWords('widget', fields.tracker)`, `null`. record `{ $type, dashboard: dashboardUri, ...fields, createdAt, updatedAt }`; prepend; put; if the dashboard is in state → `updateDashboard(dash, { widgets: [...dash.value.widgets, widget.uri] })` |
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
| `refuseSpaceTrackers(list)` | private | any space URI → toast `leakWords('checkin', <those URIs>)` ('Trackers in your private space can’t be in a check-in.', 'a private group' for trackers in a group this app made, 'a group' for an Open Social group's; `'error'`) and true |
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
| `ownBlockRead()` (`hooks/useOwnRecords.js`, beside `ownRecordsNow()`) | `{ blockedDids: blockedDids(), localOutgoing: ownRecordsNow() === 'known' }`, where `ownRecordsNow({ spaces = false } = {})` = `ownRecordsState(getTrackerState(), getSync().online, { spaces })` (05 §2.5.8; blocks are never in a space, so this asks without `spaces`): what every AppView read that leaves blocked accounts out takes (03 §2.8.7, blocks fail closed). Until the store's list is the whole of your blocks, the AppView's rows of who you blocked count too |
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
| `useLoadSettled()` | `!!state.settledAt`, selecting only that (a screen or effect that needs only "has a load come back" doesn't redraw on every write) |
| `useConnectionNote(uri)` | `state.connectionNotes[uri] \|\| null` (§1.6) |
| `foldersContaining(uri)` | folders whose members include uri |
| `participationForChallenge(uri)` | my participation or null |
| `challengeSelfProgress(challenge)` | no uri/value, not joined, or bound tracker missing → null; else `challengeProgressFor(v, tracker, entriesFor(tracker.uri), { substrateOf, deriveGoalStatus })` |
| `entriesFor(uri)` | entries or `[]` |
| `trackerByUri(uri)` | current tracker or undefined |
| `trackersReady()` | `status === 'ready'` |
| `wasRefused(uri)` | `!!uri && state.refused.includes(uri)` (§1.3) |
| `canReference`, `spaceOf`, `isLocalClock`, `PROMPT_MAX`, `CLOSED_REFUSAL`, `forgetSpaceRecords`, `holdLoadsUntil` | see above |

### 1.17 The other stores

**`outbox.js`** (IndexedDB `tracker-outbox-v2`, store `ops`, keyPath `key`, version 1):

Constants: `REOPEN_MS = 30 000` (a failed open is believed that long before
the next call tries again), `OPEN_TIMEOUT_MS = 5 000` (an open that hasn't
answered by then counts as failed; one that answers late is closed, and the
next call opens afresh). Private: `_dbp` (the open promise), `_failedAt`,
`_mem` (`Map<key, op>`: ops kept in memory while IndexedDB won't take them; a
key there shadows IndexedDB's copy, it was written later). A connection the
browser closes, or that a newer version asks for, is let go and reopened on
next use; a transaction that can't be started drops the connection too.
`rangeFor(did)` = `IDBKeyRange.bound("<did>::", "<did>::\uFFFF")` (every key
starts with its DID).

| Export | Signature | Behaviour |
|---|---|---|
| `opKey` | `(did, collection, rkey, space = null) → string` | `` space ? `${did}::${space}::${collection}::${rkey}` : `${did}::${collection}::${rkey}` `` |
| `isDurable` | `() → bool` | `_mem.size === 0`: every queued op is in IndexedDB |
| `addOp` | `async (op)` | `addOps([op])` |
| `addOps` | `async (ops)` | empty → return; all puts in ONE transaction, then drop those keys from `_mem`; on any failure put every op in `_mem` instead. **Never throws**: ops still go out, but a reload loses what hasn't synced (`isDurable` false, and the store says so once, §1.3 `sayIfNotDurable`) |
| `deleteOp` | `async (key)` | drop from `_mem`; delete in IndexedDB (errors ignored) |
| `deleteOpIf` | `async (key, op)` | `sameOp(cur, op) = (op?.id != null \|\| cur.id != null) ? cur.id === op?.id : cur.ts === op?.ts`. The `_mem` copy is that op → drop it (`wasMem`). In one readwrite transaction: get; none → nothing; `sameOp(cur, op)` → delete; also delete when `wasMem` and the IndexedDB copy is older (`cur.ts < op.ts`: the memory op replaced it). Errors ignored |
| `discardSpace` | `async (did, space, { before = Infinity } = {}) → n` | drop every op of `did` whose `space === space` and `ts <= before`, from `_mem` and (one transaction over `rangeFor(did)`) IndexedDB; resolves how many keys went. Delete what I wrote's tidy-up (§2.10) |
| `getOps` | `async (did) → op[]` | read IndexedDB over `rangeFor(did)` (`stored`, or null when it failed); IndexedDB answering again with `_mem` non-empty → write every memory op into it (one transaction) and move them out of `_mem` (an op replaced meanwhile stays); then this DID's ops by key, memory copies winning, sorted `a.ts - b.ts` (stable over the key order, so ties are key-ascending). The list carries a non-enumerable `complete: true` when IndexedDB was read (an op missing from it isn't queued) |
| `getOp` | `async (key) → op \| undefined` | `_mem` first, else IndexedDB (errors → undefined) |
| `countOps` | `async (did) → n` | memory ops for `did` (or no range support) → `(await getOps(did)).length`; else `count(rangeFor(did))`, errors → the memory count |

The DB name `-v2` abandons ops queued before the substrate recut (they'd put
to retired NSIDs). iOS: §3.5 (the log file stands in for IndexedDB, and its
append failing is the memory fallback).

**`syncStore.js`**: state `{ online: navigator.onLine (true when unknown), pending: 0, held: 0, heldClosed: 0, heldWhy: {}, syncing: false, waited: false }`; `export const WAIT_MS = 3000`; `getSync()`; `useSync()`; `heldWords(held, why = state.heldWhy)`. `setSync(patch)`: `next = { ...state, ...patch }`; `busy = (Number(next.pending) || 0) > 0 || !!next.syncing`; not busy → clear the wait timer and `next.waited = false`; busy, not yet `waited` and no timer → start one that after `WAIT_MS` clears itself and calls `setSync({ waited: true })`; then `state = next` and notify. So `waited` is true once changes have waited (or a flush has run) for 3 s without a break, and clears the moment nothing is pending; the sync words read it (`app/SyncStatus.jsx`, 11) so a write that lands in a moment draws nothing. At module load (with a `window`) it adds its own `online` → `setSync({ online: true })` and `offline` → `setSync({ online: false })` listeners, signed in or out (a public page has no tracker store), ahead of the tracker store's resync listener (§1.3).

`held` is the private changes (writes into a space) the outbox keeps but this
session can't save; they are not in `pending`, which counts what will sync
by itself. `heldWhy` is the counts by reason, set by the tracker store
(`heldSync`, §2.4): `not-granted`, `scope`, `caps` (a new sign-in can release
them), `closed` (their group is closed to you), `env-off`, `refused`, `pds`,
`unsupported`, `unreachable`. `heldClosed` is the `closed` count, kept for
callers that read it. `heldWords(held, why)` (verbatim words, `{n}` the
count; 1 → the first form):

```js
const WAITING_WORDS = {
  'env-off':   ['1 private change is waiting: this app’s server hasn’t turned private spaces on.', '{n} private changes are waiting: this app’s server hasn’t turned private spaces on.'],
  refused:     ['1 private change is waiting: your account’s sign-in server doesn’t allow private spaces yet.', '{n} private changes are waiting: your account’s sign-in server doesn’t allow private spaces yet.'],
  pds:         ['1 private change is waiting: your account’s server doesn’t offer private spaces yet.', '{n} private changes are waiting: your account’s server doesn’t offer private spaces yet.'],
  unsupported: ['1 private change is waiting: the server it’s kept on can’t take it yet.', '{n} private changes are waiting: the server they’re kept on can’t take them yet.'],
  unreachable: ['1 private change is waiting: its server isn’t answering.', '{n} private changes are waiting: their server isn’t answering.'],
}
const OTHER_WORDS = ['1 private change is waiting to be saved.', '{n} private changes are waiting to be saved.']
const SIGN_IN_CODES = new Set(['not-granted', 'scope', 'caps'])
heldWords(held, why):
  n = Number(held) || 0; n <= 0 → ''
  counts = typeof why === 'number' ? { closed: why } : (why object ? why : {})      // a number is the older form
  left = n; take(c) = k = min(left, max(0, trunc(Number(c) || 0))); left -= k; k
  closed = take(counts.closed)
  waiting = for each WAITING_WORDS code in that order: k = take(counts[code]); k → say(words, k)
  other = Σ take(c) over codes neither 'closed', in WAITING_WORDS nor in SIGN_IN_CODES; other → say(OTHER_WORDS, other)
  signIn = left                                                                      // what no reason accounts for, and the sign-in codes
  out = []
  signIn → '1 private change is waiting. Sign in again to save it.' | '{n} private changes are waiting. Sign in again to save them.'
  then every waiting line
  closed → '1 change can’t be saved: its group isn’t open to you.' | '{n} changes can’t be saved: their groups aren’t open to you.'
  return out.join(' ')
```

**`spaceStore.js`** (one-directional: reads `services/spaceService.js`,
`oauth-client-backend.js#normalizeCapabilities` and constants, never the
tracker store). State:

| Key | Type | Meaning |
|---|---|---|
| `status` | `'idle'\|'checking'\|'ready'\|'unsupported'` | the spaces check |
| `supported` | bool | |
| `reason` | `null\|'env-off'\|'not-granted'\|'refused'\|'pds'\|'scope'` | why not (`spaceService#probeSupport`); `null` = no answer (offline, a 5xx, or nothing known) |
| `capabilities` | object | this session's sign-in as `normalizeCapabilities` gives it: `{ spaces, spaceTypes: { personal, group, hostedGroup }, spacesEnv, spacesRefused, groups, spacesWildcard, groupHosts, scopeUnknown? }`; `NO_CAPS` (all false, `groupHosts: []`) before a session |
| `personal` | uri \| null | your private space once listed or made |
| `groups` | group row[] | both kinds (below) |
| `membersBySpace` | `{ uri: [{ did, joined, owner?, handle?, name?, roles? }] }` | `joined`: `true` (in the writer set), `false` (the whole writer set was read and they aren't in it: added, hasn't joined), `null` (not known: the writer set couldn't be read, or was cut before them, `writersTruncated`; the read is then partial) |
| `membersStateBySpace` | `{ uri: 'loading'\|'ready'\|'error' }` | a failed read keeps the last list |
| `membersPartialBySpace` | `{ uri: true }` | the last members read came back in part |
| `labelsBySpace` | `{ uri: name }` | found names only |
| `refusedBySpace` | `{ uri: code }` | the last read's refusal (cached on the device, so a cold launch knows a group was closed) |
| `spaceReads` | `{ uri: 'open' \| code }` | how reads went THIS session (never from the cache) |
| `ownListing` | `'idle'\|'loading'\|'ready'\|'error'` | your own group listings: `ready` once both group listings came back whole at any point this session (a later failure doesn't take it back); an empty `groups` reads as none only then |
| `hosted` | `{ status: 'off'\|'idle'\|'loading'\|'ready'\|'error', truncated }` | the group host read |
| `lookup` | bool | this device looks your groups up on the group host for this account |
| `visits` | `{ uri: { status, refused? } }` | group links opened that aren't in your list |
| `dataEpoch` | n | bumped when your own records in a space were deleted here, so the tracker store reads it again |
| `cleared` | `{ uri: ms }` | Delete what I wrote's clear came back (this session) |
| `clearing` | `{ uri: ms }` | a clear is out |
| `opened` | `{ uri: true }` | group links you said to open this session |
| `busy`, `error`, `errorStatus` | | `errorStatus`: the HTTP status of the last failed probe or listing |

Private: `agent`, `did`, `oauthClient`, `loadedFor`, `gen` (bumped on reset;
every async path drops its result after one); `listed = { personal: [],
group: [], hostedGroup: [] }` (what your own PDS listed per type: the source
of `allSpaceUris`, never the group host); `hostedByDid` (the host's word per
group DID); `stuck` (hosted spaces whose add didn't finish); `visits`;
`confirmed` (links you said to open); `labelTried`, `labelInflight`;
`writtenAt` (spaces a write named, by when: a listing already on its way
keeps them); `hostedNow` (group DIDs the host answered for this session);
`confirming`, `membersInflight`, `hostedInflight` (single-flight reads);
`_hold` (the session's answer, `holdSpacesUntil`).

Keys: `tracker-spaces-<did>` holds `{ v: 2, supported, personal, listed,
hostedByDid, stuck: [...], labelsBySpace, refusedBySpace }` (refusals only for
spaces you hold records in, `REFUSAL_CODES` only; a v1 cache's `groups` is
read as the app-made listing); `tracker-hosted-lookup-<did>` is `'on'` when
the lookup is on. `LABEL_RETRY_MS = 60 000`, `CONFIRM_CONCURRENCY = 2`.

The group row (one shape for both kinds):

```
{ uri, kind: 'own' | 'hosted', authority, skey,
  mine,     own: authority === you; hosted: false
  joined,   own: true when listed (you made it, or your PDS lists it); false on a visit; hosted: you hold data in it
  name,     own: labelsBySpace[uri] || ''; hosted: host name || label || handle || ''
  // hosted only, from hostedByDid[authority] (spaceService#hostedPartFrom):
  did, handle, url, host, canAdd, added, stuck (stuck && !added), private, open, access,
  memberCount, deactivated, vouched (true | false | null), known (detail 'ready'), hostRefused }
```

`groups` = the app-made group listing (own rows), then the hosted listing
(rows with `joined: true`), then a hosted row with `joined: false` for every
group the host lists you in (`h.listed`) where you hold nothing yet.

| Export | Signature | Behaviour |
|---|---|---|
| `subscribeSpaces(l)` / `getSpaceState()` / `useSpaces()` | | |
| `noteSpaceRead` | `(space, code = null)` | §2.23; also called for every read `spaceService#readAcrossMembers` makes (`spaces.onSpaceRead`) |
| `allSpaceUris` | `→ string[]` | `uniq([personal, ...listed.group (own kind), ...listed.hostedGroup (hosted kind)])`, personal first. Never depends on the group host |
| `spaceTypeCovered` | `(type) → bool` | does this sign-in cover the type: no DID, `status 'idle'`, `scopeUnknown`, or no `spaceTypes` → true (unknown: the PDS says); personal/group `!== false`; hostedGroup `=== true`; any other type false |
| `groupRowFor` | `(uri, s = state) → row \| null` | a listed row, else a visit's row (`invitee` or `ready`): an own row with `joined: false`, or a hosted row |
| `isSpaceClosed` / `isGroupClosed` | `(uri) → code \| null` / `bool` | §2.23 `closedCodeOf` |
| `spaceHeldCode` | `(uri) → code \| null` | closed code, else this session's read `'scope'` or `'unsupported'`, else null |
| `spaceWriteState` | `(uri) → 'open'\|'closed'\|'held'\|'unread'` | closed → `'closed'`; not a group, or your own group → `'open'`; `spaceReads` `'open'` → open; `'scope'`/`'unsupported'` → `'held'`; else `'unread'` |
| `confirmSpace` | `(uri) → Promise<'open' \| code \| null>` | §2.23 |
| `writableGroups` / `useWritableGroups` | `(s = state) → row[]` | the places you can put data: unsupported → []; never a closed group; own rows that are `mine \|\| joined` (and the group type covered); hosted rows `added && private && !deactivated && vouched !== false` (and the hosted type covered) |
| `groupOfferWhy` | `(uri, s = state) → { gate, covered }` | what, beyond its own row, keeps a group out of `writableGroups`: `gate` = `spacesView#spaceGate(s)`, `covered` = `spaceTypeCovered(parseSpaceUri(uri)?.type)` (`spaceStore.js:524-526`). The tracker store's `refuseUnofferedGroup` toast, the join sheet's `joinCopyLockOf` and More's `duplicateLockOf` all pass it to `groups.js#newTrackerGroupWords` / `newTrackerGroupCode`, so the three say the same (final sweep S3) |
| `holdSpacesUntil` | `(answered)` | the boot hold (§1.3 `holdLoadsUntil` passes it on) |
| `initSpaces` | `async (client, did)` | needs `client.agent` and did; sets oauthClient/agent/did; same DID → return; `loadedFor = did`; cache → `listed`, `hostedByDid`, `stuck`, `set({ supported, capabilities, personal, labelsBySpace (strings only), refusedBySpace (group URIs and REFUSAL_CODES only), lookup, status: supported ? 'ready' : 'unsupported' })`, rows; no cache → `set({ status: 'checking', capabilities, lookup })`; `await refreshSpaces()` |
| `resetSpaces` | `({ forgetCache = false })` | forget the cache when asked; `gen++`; clear every private field and in-flight map; `spaces.resetSupportCache(was)`; state back to the idle defaults (all of the table above) |
| `refreshSpaces` | `async ({ force = false }) → { answered, listed }` | §2.23 |
| `refreshHosted` | `({ force }) → Promise<hosted>` | §2.23 "The group host" |
| `refreshHostedGroup` | `async (uri) → part \| null` | one hosted group read again (its page opened), only where the host may be asked |
| `lookUpHostedGroups` / `setHostedLookup(on)` | | §2.23 |
| `addAppToGroup` | `async (groupDid) → { ok, uri?, stuck?, refused?, offline? }` | §2.23 |
| `ensurePersonalSpace` | `async () → uri \| null` | needs supported; existing → it; `busy`; `spaces.ensurePersonalSpace(agent, did)` (`SpaceAlreadyExists` is success); success → `listed.personal`, `personal`, cache; failure → `busy:false, error`, toast 'Couldn’t create your private space.' (`'error'`), null |
| `noteSpaceWrite` | `(space)` | the tracker store queued a write into it: a group not listed yet joins `listed` at once (your PDS lists a space once you've written there), its visit goes, cache; `writtenAt[space] = now` |
| `createGroupSteps` | `async ({ name, description, members = [] }, resume = null) → { uri, failed, pending, named, error, unsupported?, stale? }` | §2.23 |
| `nameGroup` | `async (space, { name, description }) → bool` | trimmed name required and your own group; `writeSpaceDescriptor`; label = trimmed; failure → toast 'Couldn’t name the group.' false |
| `loadSpaceLabel` | `async (space) → name \| null` | §2.23 |
| `loadMembers` | `(space) → Promise<members>` | one read in flight per space (several callers share it); §2.23 |
| `addMember` | `async (space, memberDid) → bool` | not your group → toast 'Only the person who made this group can add people.' false; `spaces.putMember`; append `{ did, joined: false, owner: false }` (the owner row first when the list was empty); failure → toast 'Couldn’t add them. Try again.' |
| `removeMember` | `async (space, memberDid) → bool` | your group and not yourself; `spaces.removeMember`; filter; failure → toast 'Couldn’t take them out. Try again.' |
| `deleteGroup` | `async (space) → bool` | your group only; busy; `deleteSpace`; drop it from `listed.group` and its members; cache; failure → toast 'Couldn’t delete the group.' |
| `deleteMyData` | `async (space) → bool` | §2.23 "Delete what I wrote" |
| `joinGroup` | `async (space) → { ok, offline?, error? }` | an app-made group only; offline → toast 'Joining needs a connection.' `{ ok: false, offline: true }`; `spaces.putSpaceRecord(agent, space, did, membership, 'self', { $type: membership, createdAt: now })` (network, never the outbox); `noteSpaceWrite(space)`; `{ ok: true }`; failure → toast 'Couldn’t join the group. Try again.' |
| `groupConfirmed` / `spaceLinkState` / `confirmSpaceLink` / `whenSpacesKnown` | | §2.23 "Group links" |
| `openGroup` / `visitOf` | `async (uri) → visit` / `(uri) → visit \| undefined` | §2.23 "Group links" |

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
{ key, id, did, type: 'put', collection, rkey, record, space /* string|null */, ts /* Date.now() */,
  base? /* occurrence puts only */, clocks? /* timer ops only */, seenUp? /* timer puts only */ }
// delete
{ key, id, did, type: 'delete', collection, rkey, space, ts, clocks? /* timer ops only */ }
```

- `clocks` (`timer/self` ops only): `[{ tracker, startedAt }]`, every clock this
  device knew the singleton could hold when it queued the op (§2.8). Its
  presence (`Array.isArray(op.clocks)`) is what makes the drain read the
  singleton first; a timer op queued before it existed is written blind.
- `seenUp: true` (timer puts only): this very clock was up on the PDS as this
  device last saw it (a category or note change to a running clock).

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
live = Map(op.key → op.id)
for each held (key, h): if live.get(key) != h.id || heldNoLonger(h): release it    // a newer edit is tried once
_waitingSpaces.clear()
setSync({ pending: pendingCount(ops.length), ...heldSync(), syncing: ops.length > held count, online: true })
reload = false; leaked = []                      // the space URIs the dropped public puts named
dropped = []                                     // one per dropped put: its refused tracker uri, else null
settle():                                        // what this pass threw away, then the reload
  said = dropped.filter(uri => !uri || !_claimed.has(uri))      // less what a screen claimed meanwhile
  sayDropped(said.length, said.filter(Boolean))
  if leaked.length: pushToast(leakWords('drained', leaked), 'error')
  if reload: load()                              // not resync
publicStopped = spaceStopped = false; waiting = 0; clearSkipped = 0
hold(op, why, code): _heldSpaceOps.set(op.key, { id: op.id, why, space: op.space, code }); setSync(heldSync())
for op in ops:
  if gen changed: return
  if (op.space ? spaceStopped : publicStopped): continue           // its lane stopped this pass
  if op.space && isHeld(op): continue
  fresh = await outbox.getOp(op.key); if gen changed: return
  if !fresh || fresh.id != op.id: continue                        // replaced, or another drain wrote it: a later pass
  if op.space && (clearedOver(op) || spaceState.clearing[op.space]): clearSkipped++; continue   // §2.10 Delete what I wrote
  if op.space && !spaceTypeCovered(type of op.space): hold(op, 'caps', capsHoldCode()); continue
  if op.space:
    ws = spaceWriteState(op.space)
    if ws == 'closed' && op.type == 'put': hold(op, 'closed', 'closed'); continue          // a delete goes
    if ws == 'held': hold(op, 'read', spaceHeldCode(op.space) == 'scope' ? 'scope' : 'unsupported'); continue
    if ws == 'unread': _waitingSpaces.add(op.space); waiting++; continue                   // read below, then again
  // leak backstop
  if op.type == 'put' && !op.space && namesSpace(op.record):
     await outbox.deleteOpIf(op.key, op) (errors ignored); journalFlushed(op, true); repoMoved()
     reload = true; leaked.push(...spaceUrisIn(op.record)); continue
  sentAt = 0
  try:
    occurrence = isOccurrencePut(op)
    record = occurrence ? await mergedOccurrence(op) : op.record   // may throw (retryable)
    timer = isTimerOp(op) ? await timerPlan(op) : null             // §2.8; may throw (retryable, or the tracker-not-loaded wait)
    if gen changed: return
    if timer && !timer.write:  nothing is written                  // the singleton holds another device's clock
    put + space   → sentAt = now; agent.com.atproto.space.putRecord({ space, repo: did, collection, rkey, record: op.record }); afterSpacePut(op, sentAt)
    put           → agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
    delete + space→ agent.com.atproto.space.deleteRecord({ space, repo: did, collection, rkey })
    delete        → agent.com.atproto.repo.deleteRecord({ repo: did, collection, rkey })
    await outbox.deleteOpIf(op.key, op)
    own = journal.get(op.key)?.op.id == op.id                      // this tab's own op (web: another tab's can drain here)
    journalFlushed(op)
    if op.type == 'put': clearRefused(op)
    if occurrence: occurrenceFlushed(op, record)
    if timer: timerFlushed(op, timer, own)
    setSync({ pending: pendingCount(await outbox.countOps(did)) })
  catch e:
    if gen changed: return
    if op.space && holdsSpaceOp(e): hold(op, 'caps', errorHoldCode(e)); continue
    if sentAt && retryable(e): afterSpacePut(op, sentAt)          // its answer was lost: it may have landed
    if retryable(e):
      whole = !isOnline() || e.status == null || e.code in (FRONTEND_SESSION_INVALID, OAUTH_SESSION_MISSING, VALIDATION_TRANSIENT_ERROR)
      if !whole: (op.space ? spaceStopped : publicStopped) = true; continue          // a server's failure for now: its lane only
      setSync({ online: isOnline(), syncing: false }); settle()
      if isOnline() && e.code not in (FRONTEND_SESSION_INVALID, OAUTH_SESSION_MISSING): scheduleRetry()
      return                                                        // this op and the rest stay
    await outbox.deleteOpIf(op.key, op)          // permanent: drop
    journalFlushed(op, true); repoMoved()
    if op.type == 'put': reload = true; dropped.push(noteRefused(op))
left = await outbox.countOps(did)
if gen changed: return
setSync({ pending: pendingCount(left), ...heldSync(), syncing: false, online: true })
settle()
for sp in _waitingSpaces: confirmSpace(sp).then(r => { if gen == sessionGen: r ? scheduleFlush() : scheduleRetry(null, 'space') })
if _timerWantsLoad: _timerWantsLoad = false; setTimeout(() => { if gen == sessionGen && !activeLoads.size: load() }, 0)
publicStopped ? scheduleRetry(null, 'public') : resetRetry('public')
if spaceStopped: scheduleRetry(null, 'space')
if publicStopped || spaceStopped: return
if !waiting: resetRetry('space')                 // while ops wait on a read, the wait before asking again keeps growing
if pendingCount(left) - waiting - clearSkipped > 0: scheduleFlush()     // queued (or replaced) while this pass ran
```

The space lane's helpers (verbatim logic):

```js
const HELD_SPACE_CODES = new Set(['ScopeMissingError', 'InsufficientScope', 'MethodNotImplemented', 'XRPCNotSupported', 'NotImplemented'])
holdsSpaceOp(e)   = !!e && (HELD_SPACE_CODES.has(e.code) || e.status === 501 || (e.status === 403 && /missing required scope/i.test(String(e.message || ''))))
errorHoldCode(e)  = e?.code === 'ScopeMissingError' || e?.code === 'InsufficientScope' || e?.status === 403 ? 'scope' : 'pds'
capsHoldCode()    = !st.supported && st.reason ? st.reason : st.capabilities.spacesEnv === false ? 'env-off' : st.capabilities.spacesRefused ? 'refused' : 'not-granted'
isHeld(op)        = _heldSpaceOps.get(op.key)?.id === op.id
heldNoLonger(h)   = (h.why === 'closed' && !isSpaceClosed(h.space)) || (h.why === 'read' && spaceWriteState(h.space) !== 'held')
heldSync()        = { held: _heldSpaceOps.size, heldClosed: count(why === 'closed'),
                      heldWhy: counts by (why === 'closed' ? 'closed' : code || 'not-granted') }
releaseHeld(which): drop every hold `which` picks; any dropped → bumpPending(), setSync(heldSync()), scheduleFlush()
```

So a hold has three reasons: `caps` (a space type this sign-in doesn't cover,
or an answer of ScopeMissing/InsufficientScope/MethodNotImplemented/501),
released by a new sign-in (a change in `capabilities.spaceTypes`, §2.10);
`read` (this session's read of the space was refused `scope` or
`unsupported`), released by a new sign-in or once a later read says
otherwise; `closed` (puts into a group closed to you), released once the
group isn't closed. A held op stays in the outbox and in `syncStore.held`,
never in `pending`, and is not sent again this session unless released or
replaced by a newer edit under its key.

**Retries** (each lane its own wait and timer):

```js
_retry = { public: { delay: 0, timer: null }, space: { delay: 0, timer: null } }
scheduleRetry(ms = null, lane = 'public'):
  r = _retry[lane]; if r.timer || !agent || !did: return
  delay = ms ?? (r.delay = min(RETRY_MAX_MS, r.delay ? r.delay * 2 : RETRY_MIN_MS))   // 5 s, 10 s, 20 s … 5 min
  r.timer = setTimeout(() => { r.timer = null; if isOnline(): flush() }, delay)
resetRetry(lane): _retry[lane].delay = 0
clearRetries():   both timers cleared, both delays 0 (reset)
```

Whichever timer fires drains both lanes. A space read that keeps getting no
answer grows the space lane's wait, never the public one's.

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
whole stop `settle()` runs too, so what the pass already dropped is said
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
409, 413, …) is permanent and dropped, except that a space op answered
ScopeMissing/InsufficientScope/MethodNotImplemented, 501 or a 403 "missing
required scope" is held instead (above). A dropped DELETE is silent and does
not reload. A lane stopped by a server's failure for now is tried again on its
own wait (Retries, above); a pass stopped whole is tried again on the public
wait unless the device is offline (the `online` event drains it) or the
session lapsed (the sign-in does); and the next `online` event, foreground
resync, enqueue (debounced flush) or pull to refresh drains too. The BFF
client raises its own `needsSignIn` flag on the session 401s (outside the
store). Errors carry `status` and `code` (`oauth-client-backend.js#_failure`:
`code = data.code`, a 401 with `authenticated: false` is tagged
`FRONTEND_SESSION_INVALID`). A transport error (no response) has no status,
and so has a call through the backend that ran out of time (`code:
'TIMEOUT'`: proxy 30 s, clearRecords 120 s), which stops the whole pass. The
tracker-not-loaded wait (§2.8) is `{ status: 503, code:
'TIMER_TRACKER_UNLOADED' }`, so it stops the public lane only.

`flush()` returns the in-flight drain to re-entrant callers. This is
load-bearing: `resync()` awaits `flush()` so that a just-started clock's put is on
the PDS before `load()` reads the timer back.

### 2.5 `load()`, step by step

```
load({ ahead = null }):
if !agent || !did: return
if _authHold: if !(await _authHold): return; return load({ ahead })      // the boot hold (§0 point 13)
if !isOnline(): return            // nothing to read; status stays what it is (snapshot 'ready', 'loading' or 'error')
retry = status == 'error'         // the first load failed: the app is up, empty
if retry: retries += 1; if !retrying: set({ retrying: true })      // status STAYS 'error'
else if status != 'ready': set({ status: 'loading', error: null })
gen = sessionGen; seq = ++loadSeq; startedAt = now; token = beginLoad()
spaceHold = ahead || holdSpaceMerge()          // a space set change meanwhile needs no load of its own
earlyBundles = startSpaceBundles()             // the bundles it can name now go out beside the public reads
epoch0 = timerEpoch
try:
  partial = false; trackerReadFails = Set(); confirmed = Set(); occurrencesRead = false
  keep(p, fallback, singleton) = p.then(v => { if singleton: confirmed.add(singleton); v }, () => { partial = true; fallback })
  publicOnly(list) = list.filter(r => !spaceOf(r))
  // the head gate
  writesAtStart = _writeGen
  head = status == 'ready' && _repoPds ? await repoHead(_repoPds) : null
  if _repoPds === undefined: lookUpRepoPds()                        // in the background, for the next load
  if gen changed: return
  unchanged = !!head && head == _cleanRev && _writeGen == writesAtStart
  preferencesRead = unchanged ? null : loadPreferences(agent, did)  // one read, used twice
  if preferencesRead && status == 'loading':                        // nothing painted yet
    preferencesRead.then(p => { if p && gen == sessionGen && status == 'loading': set({ preferences: p }) }, () => {})
  [trackers, entriesByTracker, folders, challenges, participations, follows, likes, blocks,
   dashboards, widgets, preferences, progress, referral, profile, timerRec, checkins, checkinRecords] =
   unchanged ? publicSlices() : await all(
    loadAllTrackers(agent, did, { onError: s => { partial = true; trackerReadFails.add(s); publicOnly(state.trackers).filter(t => t.substrate === s) } }),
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
    keep(loadRunningTimer, undefined),                 // undefined = read failed (or not read)
    keep(loadCheckins, undefined, 'checkins'),
    keep(loadCheckinRecords.then(l => { occurrencesRead = true; l }), state.checkinRecords || []))
  // publicSlices(): what the store holds of the public repo (trackers, entries of public trackers, folders,
  // challenges, participations, follows, likes, blocks, dashboards, widgets), the six singletons and the timer
  // as undefined (not read: each keeps what the store holds), checkinRecords as held. Nothing is confirmed.
  if gen changed: return
  publicWhole = !partial
  spaceReads = Map()
  spaceHold.release()                            // from here the merge reads the space state as it is now
  { partial: spacePartial, listsUnsure, entriesRead, entriesCut, unread, spaceKey, ...merged } =
     await mergeSpaceData({ trackers, entriesByTracker, folders, challenges, participations }, spaceReads, earlyBundles, startedAt)
  if spacePartial: partial = true
  queuedOps = await outbox.getOps(did) (errors → [])
  if gen changed || seq < appliedLoadSeq: return         // a newer load already landed
  dropClearedSince(merged, startedAt)                     // a clear that landed after this load began (§2.10)
  appliedLoadSeq = seq; _appliedSpaceKey = spaceKey
  _lastPublicPartial = !publicWhole; _publicTrackerFails = trackerReadFails
  if unread: _spaceUnread = unread
  _truncatedScopes ∪= entriesCut
  if spaceState.status == 'ready': drop from _truncatedScopes every space no longer in allSpaceUris()
  local = localWritesFor(token, queuedOps)
  if occurrencesRead: noteOccurrencesSeen(checkinRecords, local)
  held(slice, v) = confirmed.has(slice) ? v : (state[slice] || null)   // read when the load LANDS
  singletons = { preferences: held(...), progress, referral, profile, checkins }
  slices = withHeldMarks(overlayLocalWrites({ ...merged, follows, likes, blocks, dashboards, widgets, ...singletons, checkinRecords }, local))
  timerLocal = local.get(opKey(did, timer, 'self'))
  clock = resolveClock(timerRec, timerLocal, epoch0)
  if timerRec !== undefined && !timerLocal && timerEpoch == epoch0: _timerSeen = clockRef(clockFrom(timerRec?.value))
  timerConflicts = conflictsOf(slices.entriesByTracker)
  known ∪= confirmed
  _spaceTrackerReads = spaceReads
  spacesBehind = state.spacesBehind && spaceKey == _lastSpaceKey && !listsUnsure ? null : state.spacesBehind   // it merged the set the spaces store names now, its challenge and participation listings read (S6)
  set({ status: 'ready', ...slices, runningTimer: clock.running, timerConflicts,
        loadedAt: partial ? state.loadedAt : Date.now(), settledAt: Date.now(), spacesBehind, error: null })
  _snapHorizon = null
  read = ['public', ...entriesRead]                        // public entries always read whole here (a failure fails the load)
  entriesReadFor(read); sweepOrphans(read)
  overlaid = local has an op with no space                 // a public change laid over (another tab's, still queued)
  if !unchanged || overlaid: _cleanRev = (!unchanged && head && publicWhole && !overlaid && _writeGen == writesAtStart) ? head : null
  persist()
  settleClock(clock)
  resolvePendingReferrer()                         (fire-and-forget)
  syncAllConnections(slices.trackers, { head, unchanged })   (fire-and-forget)
  sendPendingShares()                              (fire-and-forget)
  if _timerWaits.size: scheduleFlush()             // a timer op waiting for a tracker is planned again
catch e:
  if gen changed: return
  status != 'ready' ? set({ status: 'error', error: e.message, settledAt: Date.now() }) : set({ settledAt: Date.now() })
finally:
  if !ahead: spaceHold.release()
  endLoad(token)
  if retry && gen == sessionGen:
    retries = max(0, retries - 1); if retries == 0 && retrying: set({ retrying: false })
  if gen == sessionGen: loadPendingSpaces()
  if gen == sessionGen && state.spacesBehind == 'wait' && !activeLoads.size: set({ spacesBehind: 'failed' })   // no load left to merge it
```

**The head gate** (`repoHead`, `lookUpRepoPds`). The repo's head
(`com.atproto.sync.getLatestCommit?did=<did>`, public, asked of the account's
own host, never through the BFF) changes with every commit to the repo, by
this app or any other. `_repoPds` is found once a session from
`agent.com.atproto.repo.describeRepo({ repo: did })`'s DID document
(`extractPdsEndpoint`; an `http(s)://` origin, trailing slashes cut, else
`null`); a describeRepo that fails leaves it unknown, so the next load asks
again (Swift: `repoPds(did:)` throws). `repoHead(pds)` fetches with a 3 s abort and answers `data.rev` (a
non-empty string) or `null` on any failure. The head is asked only for a load
from `'ready'` (a painted store) and before the reads start, so a commit that
lands while they run moves it past what is kept. A load whose public read
came back whole, with no public op of another tab laid over it, keeps that rev
(`_cleanRev`) until anything is written or a write is dropped from here
(`repoMoved`); the next load that finds the head still there reads nothing
from the public repo (the store's own copy, with the queue still laid over
it, is that read). Without an answer every load reads as before. Spaces are
read every time (no head for them). The skip also skips the connected sources
(§2.11): they are collections of your own public repo, which the head covers.

**The snapshot** (`writeSnapshot`):

```
base = { trackers, folders, challenges, participations, follows, likes, blocks, dashboards, widgets,
         preferences, progress, referral, profile, runningTimer, checkins, known: [...known] }
horizon = _snapHorizon                                   // the days the last snapshot kept; null = all
loop:
  cut = horizon == null ? null : todayLocalDate(now - horizon days)
  entries = cut ? every list's entries with no date or date >= cut (empty lists dropped) : state.entriesByTracker
  occurrences = cut ? checkinRecords with no date or date >= cut : checkinRecords
  before = the later of cut and _trimmed?.before (a store still painted from a cut snapshot is no whole copy either)
  json = JSON.stringify({ ...base, entriesByTracker: entries, checkinRecords: occurrences,
                          ...(before ? { trimmedBefore: before } : {}), ...(_truncatedScopes.size ? { cutScopes: [..._truncatedScopes] } : {}) })
  if json.length <= SNAPSHOT_BUDGET (2 500 000): try localStorage.setItem(key, json); _snapHorizon = horizon; return
                                                 catch: over the browser's quota, keep fewer days
  next horizon in SNAPSHOT_HORIZONS (730, 365, 180, 90, 30 days); none left → remove the snapshot; return
```

So an account too big keeps its newer days only (`trimmedBefore`, never read
as a whole load: `loadedAt` comes only from a load), and when even 30 days
won't fit there is no snapshot, rather than an old one painted as current.
A landed load resets `_snapHorizon` (try whole again). `retrying`, `refused`,
`connectionNotes` and `status` are never stored; `held` marks are (they are
on the rows). At launch the queued ops are laid over the painted snapshot
(§1.3 `layQueueOverSnapshot`).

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
- `entriesByTracker` from the PDS is filed by `entryTrackerUri` (a string
  `tracker`, or a strongRef's `uri`) with `value.tracker` normalised to that
  string, and skips entries naming none (`trackerService#entryForStore`, 01
  §1.3); each list sorted `byEntryTime`.
- A change in the space set while a load (or a resync's flush) is still on its
  way to its space merge needs no load of its own: that load merges the set as
  it is when its public reads land (`holdSpaceMerge`). If that load is thrown
  away as stale, `loadPendingSpaces` runs one for the set no applied load
  merged. So a cold start with spaces makes one load, not two. Otherwise
  `subscribeSpaces` can still start a second `load()` while one is in flight;
  the sequence numbers make the newest win.

### 2.6 The journal and the overlay

Problem solved: a load's reads leave before a local write reaches the PDS, so
the read result would erase the write until the next load.

`localWritesFor(token, queuedOps)`:

```js
const mark = activeLoads.get(token) ?? writeClock
const out = new Map()
// an op into a space cleared after it was queued is going (forgetSpaceRecords discards it): an outbox
// read taken before the discard still holds it, and it must not lay a deleted record back
for (const op of queuedOps || []) if (!clearedOver(op)) out.set(op.key, { op, queued: true })
const queuedIds = queuedOps?.complete ? new Map(queuedOps.map((op) => [op.key, op.id])) : null   // web only
for (const [key, j] of journal) {
  if (clearedOver(j.op)) continue
  // web only: stored, and gone from a whole read of the outbox: another tab's drain wrote (or dropped) it
  if (queuedIds && j.done === Infinity && j.stored && queuedIds.get(key) !== j.op.id) j.done = ++writeClock
  if (j.done <= mark) continue                  // was on the PDS before this load began
  const cur = out.get(key)
  if (!cur || (j.op.ts || 0) >= (cur.op.ts || 0)) out.set(key, { op: j.op, queued: !!cur || j.done === Infinity })
}
return out
```

`clearedOver(op) = !!op?.space && (_clearedAt.get(op.space) || 0) >= (Number(op.ts) || 0)`.
The `stored`/`complete` line exists because another tab's drain can write
this tab's op; on iOS only this process drains, so it is left out (an op is
marked flushed by `journalFlushed` alone).

`overlayLocalWrites(slices, local)`: process ops sorted by `ts` asc. If none,
return `slices` untouched (no re-sort). Otherwise copy `trackers`,
`entriesByTracker` and every `LIST_SLICE` array, then for each `{ op, queued }`:

```
space = op.space || null; put = op.type == 'put'
uri   = space ? buildSpaceRecordUri(space, did, op.collection, op.rkey) : at://did/collection/rkey
isIt(r)   = r && r.rkey == op.rkey && (spaceOf(r) || null) == space
yields(r) = !queued && r && String(r.value?.updatedAt || '') > String(op.record?.updatedAt || '')
rec(prev) = { uri, cid: prev?.cid ?? null, rkey: op.rkey, ...(space ? { space } : {}), ...(space && prev?.held ? { held: prev.held } : {}), value: op.record }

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
lives only in `state.runningTimer` and the snapshot, so the snapshot is
written at once (`persistNow`) when it starts, changes or stops.

**Epoch**: `bumpTimerEpoch()` runs in `putRunningTimer` and `clearRunningTimer`,
i.e. on start, restore, category/note edits, stop, cancel, and when another
device's clock is shown here or a clock is taken down as stopped elsewhere. A
load that saw the epoch change while reading keeps the local clock.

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
result = await addTimeEntry(tracker, { startedAt: running.startedAt, endedAt: nowIso(), category, note }, { evenIfClosed: true })
if result?.ok: await clearRunningTimer()
return result
```

A clock already running when its group closed to you still stops: its session
is kept in the outbox (held there while the group is closed), so it never
blocks every other clock and is never thrown away.

`localClockOrphaned(running)`:

```
p = parseSpaceUri(running.trackerUri); space = p?.spaceUri; st = getSpaceState()
if !space || st.status in ('idle', 'checking'): false
if !st.supported: return st.reason != null           // definitely unsupported → orphaned
if !allSpaceUris().includes(space): return st.status == 'ready'
return !!p.collection && _spaceTrackerReads.get(space)?.has(p.collection)   // its collection read whole and it wasn't there
```

**`startClock`**: refuses `CLOSED_REFUSAL` for a tracker in a group closed to
you (before anything stops); stops (and commits) any running clock first; if a
clock is still running after that (archived, not loaded) it returns the prior
result without starting. Returns the prior stop result (or null), which the
check-in Undo uses with `restoreClock`.

**`resolveClock(timerRec, timerLocal, epochAtStart)`** (verbatim):

```js
if (timerEpoch !== epochAtStart || timerRec === undefined) return { running: state.runningTimer }
const read = clockFrom(timerRec?.value)
const op = timerLocal?.op || null
const opClock = op?.type === 'put' ? clockFrom(op.record) : null
const opAt = opClock ? Date.parse(opClock.startedAt) : op?.ts || 0
const local = op && (timerLocal.queued || !read || sameClock(read, opClock) || !(Date.parse(read.startedAt) > opAt)) ? op : null
const remote = local ? opClock : read
const leaked = !local && isLocalClock(remote) ? remote : null
const mine = isLocalClock(state.runningTimer) ? state.runningTimer : null
if (!mine) return { running: remote, dropSingleton: leaked }
if (!remote || sameClock(remote, mine)) return { running: mine, dropSingleton: leaked }
if (Date.parse(remote.startedAt) >= Date.parse(mine.startedAt)) {
  return { running: remote, handoff: { running: mine, endedAt: remote.startedAt }, dropSingleton: leaked }
}
return { running: mine, handoff: { running: remote, endedAt: mine.startedAt }, dropSingleton: remote }
```

Meaning: the local op wins while queued, or when the read shows no clock, the
same clock, or one started no later than the op. A flushed op loses only to a
DIFFERENT clock started strictly after it (another device's newer start). Two
clocks (a device-local space clock and a PDS clock): the later start runs, the
earlier is committed as a session ending where the later began
(`commitClockAt`, needs ≥ 1000 ms and a tracker this store holds, archived or
not, without a session from that start already). A PDS singleton naming a
space tracker (`leaked`) moves to this device and the public record is
deleted. `dropSingleton` is the clock the public record holds (or null), and
`settleClock` takes it down through `enqueueTimerDelete(dropSingleton)`, so
that delete names the clock it knowingly removes.

**Timer ops never write the singleton blind.** Another device may have
started a clock this one never saw. Each timer op names `clocks`: every clock
this device knew the singleton could hold when it queued the op.

```
clockRef(c)   = c?.trackerUri && c?.startedAt ? { tracker: c.trackerUri, startedAt: c.startedAt } : null
refIs(ref, c) = ref && c && ref.tracker == c.trackerUri && ref.startedAt == c.startedAt
timerClocks(...also):                       // async
  queued = await outbox.getOp(timerOpKey)   (errors → null)
  refs = [_timerSeen, ...(queued.clocks if an array), queued is a put ? clockRef(clockFrom(queued.record)) : null, ...also.map(clockRef)]
  → refs without nulls, de-duplicated by (tracker, startedAt), in that order
enqueueTimerDelete(...also):
  (web only: another tab's put still queued → re-put it with these clocks instead, foreignQueuedClock)
  enqueue({ key: timerOpKey, did, type: 'delete', collection: timer, rkey: 'self', space: null, ts: now, clocks: await timerClocks(...also) })
putRunningTimer(running, replaces = null):
  bumpTimerEpoch(); isLocalClock(running) → persistNow(); return; !did → return
  record = { $type: timer, tracker, startedAt, createdAt: startedAt, category?, note? }
  (web only: foreignQueuedStop(running) → another tab stopped this clock and its delete is queued: show it stopped,
   toast 'This clock was stopped in another tab.' (info, 4000), return;
   foreignQueuedClock(running, replaces) → commit the earlier of the two, or yield to the later one)
  clocks = await timerClocks(replaces)
  ownStop = journal.get(timerOpKey); undoing = ownStop.done == Infinity && ownStop is a delete whose clocks name `running`
  seenUp = refIs(_timerSeen, running) && !undoing        // this very clock is up as this device last saw it
  enqueue({ key: timerOpKey, did, type: 'put', collection: timer, rkey: 'self', record, space: null, ts: now, clocks, seenUp? })
```

**The drain reads the singleton first** (`isTimerOp(op)`: public, `timer/self`,
`clocks` an array):

```
timerPlan(op):
  try cur = clockFrom((await loadRunningTimer(agent, did))?.value)
  catch e: retryable(e) → throw e (the lane stops); else → { write: true }   // refused for good: write as before
  known = !cur || op.clocks.some(r => refIs(r, cur))
  if op is a delete: known ? { write: !!cur, seen: null } : { write: false, seen: cur, other: cur }
  mine = clockFrom(op.record)
  if op.seenUp && !sameClock(cur, mine):          // another device stopped it, or put a clock over it, and settled it
     cur ? { write: false, seen: cur, other: cur } : { write: false, seen: null, stopped: mine }
  if known || sameClock(cur, mine): { write: true, seen: mine }
  if cur started strictly later: timerCommitReady(op, { write: false, seen: cur, other: cur, commit: { running: mine, endedAt: cur.startedAt } })
  else:                          timerCommitReady(op, { write: true, seen: mine, commit: { running: cur, endedAt: mine.startedAt } })
timerCommitReady(op, plan):       // the losing clock may be on a tracker this store hasn't loaded
  uri = plan.commit.running.trackerUri
  !uri or currentTracker(uri) → forget the wait; plan
  w = _timerWaits.get(op.id)
  !w or (appliedLoadSeq <= w.seq and now - w.at < TIMER_WAIT_MS):
     !w → _timerWaits.set(op.id, { seq: loadSeq, at: now }); _timerWantsLoad = true
     throw { status: 503, code: 'TIMER_TRACKER_UNLOADED', message: 'The clock’s tracker hasn’t loaded here yet.' }   // the lane waits
  forget the wait; loaded = appliedLoadSeq > w.seq
  { ...plan, commit: { ...plan.commit, fromFields: !loaded || !trackerReadWhole(uri) } }
trackerReadWhole(uri):            // did the last applied load read whole the collection this tracker would be in?
  public uri: substrate of its collection segment → !_publicTrackerFails.has(substrate); no tracker collection → !_lastPublicPartial
  space uri:  !!collection && _spaceTrackerReads.get(spaceUri)?.has(collection)
timerFlushed(op, plan, own):      // after the write (or the decision not to)
  if 'seen' in plan && own: _timerSeen = clockRef(plan.seen)     // only this session's own op says what the singleton holds
  if plan.commit: commitClockAt(plan.commit.running, plan.commit.endedAt, { fromFields }) (fire-and-forget)
  if !plan.other && !plan.stopped: return
  a newer timer op queued (journal holds another id), or a clock of this device's own running that isn't the op's → return
  plan.stopped: running → bumpTimerEpoch(); runningTimer = null; persist(); toast 'This clock was stopped on another device.' (info, 4000)
  else:         bumpTimerEpoch(); runningTimer = plan.other; persist()                    // another device's clock shows here
```

So a clock this device never saw is never overwritten or deleted: the later
start wins, and the earlier clock is committed as a session ending where the
later began, by the device that finds the conflict. A category or note change
never puts back up a clock another device stopped (it shows stopped). A clock
replaced on a tracker this store hasn't loaded yet waits for a load (the
public lane stops and is retried; the drain asks for a load), then commits
normally; after a load that didn't read the tracker's own place whole, or
60 s with no load landing, the session is written from the singleton's own
fields, off your profile (`commitClockFromFields`); after a whole read that
lacks the tracker it is dropped (the tracker is gone). An Undo of a Stop or a
Discard puts the clock back even when the stop's delete is still on its way:
only a clock this device last saw up and did not itself stop is taken for one
stopped elsewhere (`seenUp`, `undoing`).

**iOS**: `foreignQueuedClock`, `foreignQueuedStop` and the "stopped in another
tab" toast are left out (one process; an intent runs in the app, 00 C-16).
Ops replayed from an earlier launch are not "own" (the journal is this
launch's), exactly as in the JS after a reload.

**Conflicts** (`timerConflicts`): `findSessionConflicts(entriesByTracker)`
groups completed sessions (both `startedAt` and `endedAt`) per tracker by exact
`startedAt` string; a group of 2+ is a conflict `{ trackerUri, startedAt,
sessions: [{ rkey, endedAt, seconds: Number(value) || 0 }] sorted by endedAt }`.
Recomputed through `conflictsOf` (the same array when nothing changed): on
snapshot paint, every load, the launch overlay, `editTimeEntry`,
`deleteTimeEntry`, `resolveTimerConflict`, `restoreEntry` of a time entry and
`forgetSpaceRecords`. NOT on `addTimeEntry` (a fresh session cannot collide
unless two stops share a startedAt, which a load will surface).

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
// dataset (TID rkey): NO value key, ever (R15)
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

**Days the store hasn't read** (`trimmedDay(tracker, date)`): a write that
builds on a day's value is refused there, because the store would build on
nothing and could write over what the PDS holds.

```
if !date: false
scope = spaceOf(tracker) || 'public'
if _truncatedScopes.has(scope) && no entry of this tracker in state has value.date == date: true   // a cut listing, any day
if !_trimmed || date >= _trimmed.before: false
return _trimmed.scopes.has(scope)                                                                   // a cut snapshot, older days
refuseTrimmedDay(tracker, date): trimmedDay → toast 'That day hasn’t loaded yet. Try again in a moment.' ('info'); true
```

`logNumber`, `editDay`, `clearDay` and `stepCounter` ask it (§1.8) and resolve
`{ ok: false, refused: 'not-loaded' }`. The cut goes scope by scope as loads
read each scope's entries whole (`entriesReadFor`): `'public'` with every
landed load, a space when its read listed `entry` whole. A connected sync
(§2.11) and a tracker's delete (§2.15) wait on it too (`scopeCut`).

### 2.10 Spaces in the store

- **Destination inference** (`enqueuePut`): explicit `space` argument, else
  `inferSpace(collection, record)`. Explicit destinations: trackers
  (`createTracker`/`updateTracker`/`putProject` pass `spaceOf(tracker)`),
  folders (`updateFolder` passes `spaceOf(cur)`; `createFolder` is always
  public), challenges (`create`/`update` pass the space), participations
  (`joinChallenge` passes `spaceOfUri(challengeUri)`), comments (pass the
  subject's space). Deletes ALWAYS pass `spaceOf(...)` of the parent/record
  (entries: `spaceOf(tracker)`), or nothing for public-only collections
  (follows, likes, blocks, dashboards, widgets, timer). A put into a space
  tells the spaces store (`noteSpaceWrite`), so that space joins
  `allSpaceUris()` at once.
- Records that never go into a space: preferences, progress, referral, profile,
  checkins, checkin occurrences, timer, follows, likes, blocks, dashboards,
  widgets. `membership` goes only through `spaceStore#joinGroup`.
- **Visibility in a space** is always `'unlisted'`: `createTracker` (after the
  default), `createChallenge`, `joinChallengeByClone`, `postComment`.

**Closed groups** (`CLOSED_REFUSAL`). A put into a group closed to you
(`spaceStore#isSpaceClosed`: one of `CLOSED_SPACE_CODES`, from a read this
session, the refusal this device cached, or the group host's word) is refused
before anything changes: your PDS would take it, but nobody else would ever
read it. Every action that would put a record into a space asks first and
resolves `CLOSED_REFUSAL`, writing nothing, with one toast
(`closedWords(code)`, at most one per 2 s): e.g. "This group was deleted.
That change wasn’t saved." The ones whose success is the new record
(`createTracker`, `copyTracker`, `createChallenge`, `joinChallenge`,
`joinChallengeByClone`, `postComment`) resolve `null`. The exceptions:

- deletions still go (tidying up what you wrote there): every entry delete,
  `deleteTracker`, `deleteFolder`, `deleteChallenge`, `leaveChallenge`, and
  `tapToggle` when it clears;
- a stopped clock's session is still queued (`evenIfClosed`: `doStopClock`,
  `commitClockAt`, `commitClockFromFields`), and the drain holds it while the
  group is closed;
- `setClockCategory`/`setClockNote` write the public singleton (no check);
- `deleteTracker` leaves alone the folders in a closed group that list it;
- a connected tracker's background sync into a closed group writes nothing
  and says nothing (`{ ok: false, refused: 'closed' }`, §2.11).

`enqueuePut` is the backstop: a put that reaches it for a closed group (a
writer that forgot to ask) is not queued, toasts, and starts a `load()`.

**What the merge reads** (`mergeSpaceData(base, read, early, startedAt)`):

```
st = getSpaceState(); key = spaceKey(st)
unknown = st.status in ('idle','checking') || (!st.supported && st.reason == null)
if unknown:      return { ...withHeldSpaceRecords(base), entriesRead: [], unread: null, spaceKey: key }   // keep; partial NOT set
if !st.supported: return { ...withHeldSpaceRecords(base), entriesRead: [], unread: Map(), spaceKey: key } // a definite no: kept, marked held
uris = allSpaceUris(); none → { ...base, entriesRead: [], unread: Map(), spaceKey: key }
bundles = await all(uris.map(u => !typeCovered(u) ? uncoveredBundle(u) : early.get(u) || loadSpaceBundle(agent, did, u)))
   (a throw, which loadSpaceBundle never does: everything kept, partial, listsUnsure, every collection unread)
for b in bundles:
  if _clearedAt[b.space] > startedAt: continue                  // cleared here after this load began
  failed = Set(b.failed); why = b.failedWhy; cut = Set(b.truncated)
  definite = failed collections whose why is 'definite'
  streak = definite.length ? streak + 1 : (!failed.size ? 0 : streak)   (stored per space; 0 deletes)
  settled = streak >= SPACE_FAIL_LIMIT                           // a refusal for good, three loads running: an answer
  named = the first CLOSED_SPACE_CODE among b.failedCode[c] for c in definite
  named → noteClosedCode(b.space, named); else definite → askClosedCode(b.space); else _closedAsked.delete(b.space)
  holding = cut ∪ failed                                         // not read whole: keep what the store holds
  unsureOf(c) = !b.uncovered && holding.has(c) && (cut.has(c) || why[c] != 'definite' || !settled)
  unsure = some c in holding: unsureOf(c)
  listUnsure(c) = !b.uncovered && holding.has(c) && (cut.has(c) || why[c] != 'definite')   // a refusal for good is an answer here
  if listUnsure(challenge) || listUnsure(challengeParticipant): listsUnsure = true   // a list of yours there isn't whole (spacesBehind, S6)
  held(list, collectionOf, readList) = list.filter(r => spaceOf(r) == b.space && holding.has(collectionOf(r)) && r.uri ∉ readList uris)
  read?.set(b.space, SPACE_TRACKER_COLLECTIONS − failed − cut)
  if holding.size: if unsure: partial = true; unread.set(b.space, holding)
  trackers += b.trackers + held(state.trackers, t => C[t.substrate], b.trackers)
  folders, challenges, participations likewise
  if holding.has(entry):
    copy every state entry list of a tracker in b.space; then each b.entriesByTracker list merged in by rkey (read wins)
    if cut.has(entry): entriesCut.push(b.space)
    continue
  if !failed.has(entry): entriesRead.push(b.space)
  copy every b.entriesByTracker list (overwrites)
trackers.sort(byNewest)
return { trackers, entriesByTracker, folders, challenges, participations, partial, listsUnsure, entriesRead, entriesCut, unread, spaceKey: key }
```

The rules this encodes:

- **A failure for now** (`failedWhy` `'transient'`: a 5xx, a timeout, the
  network, a sign-in that doesn't cover it, a host not serving spaces right
  now, a code this build doesn't know) never drops your private records,
  however long it lasts: those collections are kept as the store holds them,
  the load stays partial (so `loadedAt` doesn't move) and the records carry
  `held: 'unreachable'`.
- **A refusal for good** (`'definite'`: a closed code, or the alpha's
  SpaceNotFound) never empties that space while it is in your list either.
  The records stay, held: in a group with the group's closed code (taken from
  the read's own `failedCode` when it named one, the alpha's SpaceDeleted →
  `deleted`, AppNotAuthorized/InvalidClientAttestation → `app-refused`; else
  asked of the backend once, below), so the lock line and Delete what I wrote
  still count them; in your private space, `unreachable`. The load is partial
  for the first two such loads, then takes the refusal as its answer
  (`settled`). Only a space that leaves your list (`allSpaceUris`) takes your
  records with it.
- **A listing cut at its page cap** (`truncated`) is a read in part: its
  records merge with the store's (by URI for trackers and the other slices,
  by rkey for entries), the load is partial, and a cut entries listing cuts
  that space's days (`_truncatedScopes`, §2.9; kept in the snapshot as
  `cutScopes`).
- **A space type this sign-in doesn't cover** is never read
  (`uncoveredBundle`: everything `failed`, `failedWhy` empty, `uncovered:
  true`): no refused calls, the records stay held `not-granted`, and the load
  is not partial for it (it is an answer, as spaces turned off are). A sign-in
  that comes to cover the type changes the space key, so it is read then.
- **Spaces turned off or refused as a whole** (`!supported` with a reason)
  keep every space record the store holds, marked with the reason.

`spaceService.loadSpaceBundle` itself never rejects (03): each collection's
read is caught and named in `failed` with `failedWhy[c]` `'definite'` or
`'transient'`, a definite failure that named its closed code in
`failedCode[c]`, and a listing that stopped before its end (250 pages, or a
host repeating a cursor) in `truncated`. A personal space reads no
challenges or participants. Your own records are listed 1000 at a time; a
page too big for the backend is asked again at half the size, down to 100.

**The closed code of a group's own-records refusal.** `noteClosedCode(space,
code)` (a group, a closed code, not already that code) → `noteSpaceRead(space,
code)`, as a read of the group would. `askClosedCode(space)` (a group not
closed yet and not asked this run) → `confirmSpace(space)` through the
backend, which names the code; an ask that got no answer (`null`, or it
threw) is let go, so the next such load asks again: at most one ask per
load, and nothing here starts a load. Never for your private space: only a
group is ever closed.

**Held marks** (`markHeld`, `heldCodeFor`; 01 §1.4):

```
heldCodeFor(space):
  st status 'idle' or 'checking' → null
  !st.supported → st.reason || null
  this sign-in doesn't cover its type → 'not-granted'
  else spaceStore#spaceHeldCode(space)                         // closed code, or this session's read 'scope' | 'unsupported'
markHeld(list, slice):              // trackers, folders, challenges, participations
  idle = spaceState.status == 'idle'          // the spaces store hasn't painted its cache yet
  for each record in a space:
    code = idle ? (r.held if it is a closed code, else null)
                : heldCodeFor(space) || ('unreachable' when _spaceUnread[space] has one of the record's collections)
    // a tracker's collections are its own and entry's; the others their own
    set or remove r.held (a new object only when it changed; the same array when nothing did)
withHeldMarks(slices): markHeld over the four slices
refreshHeldMarks(): markHeld over the four slices of state; any changed → set, persist
```

`load()` marks what it merged; `subscribeSpaces` re-marks on every spaces
store change (a read, a host's answer, a new sign-in), without a load. A
cold launch paints the snapshot before the spaces store has its cache: a
closed mark the snapshot carries stands, anything else waits. Once the
spaces store paints, a group closed by its cached refusal is marked at once
(`spaceHeldCode` counts the cache); a mark only this session's reads can give
(`unreachable`, `scope`, `unsupported`) waits for a read.

**Delete what I wrote** (`spaceStore#deleteMyData` clears your own records in
a group no longer open to you on the PDS; this store then forgets them):

```
subscribeSpaces sees spaceStore.cleared[space] = at (not handled yet) → forgetSpaceRecords(space, at)
forgetSpaceRecords(space, before = now):        // exported; resolves how many queued ops were dropped
  _clearedAt[space] = max(_clearedAt[space], before)
  drop from trackers, folders, challenges, participations and entriesByTracker every record of the space; recompute conflicts
  the running clock's tracker in it → bumpTimerEpoch(); runningTimer = null
  set; persistNow()
  drop from the journal every op into it with ts <= before; its held ops; its waiting mark; its counter accumulators
  _spaceUnread, _truncatedScopes and _trimmed.scopes forget it; orphans in it go (KV rewritten)
  late = _putsDuringClear[space]; forget them
  n = await outbox.discardSpace(did, space, { before })
  session changed → return n
  for each late put: undoSpacePut(space, collection, rkey)       // a delete op queued after the clear
  setSync(heldSync()); bumpPending(); return n
```

While the clear is out (`spaceStore.clearing[space]`) the drain sends nothing
into that space (`clearSkipped`); a put the PDS answered meanwhile is noted
(`afterSpacePut` → `_putsDuringClear`) and deleted again once the clear comes
back; a put sent before the clear and answered after it (`_clearedAt >=
sentAt`) is deleted again too, and so is one whose answer was lost (a
timeout, a 5xx, the network: it may have landed). `undoSpacePut` queues a
delete with `ts = max(now, clearedAt + 1)`, so neither the discard nor
`clearedOver` takes it for one of the voided ops (and the drain sends
deletes into a closed group). A load that began before the clear drops that
space from what it merged, even when its read finished first
(`dropClearedSince`, and `mergeSpaceData` skips the space), and an outbox
read taken before the discard never lays a cleared record back
(`clearedOver` in `localWritesFor`). A clear that ends either way (`clearing`
loses the space) drains again: one that failed sends its ops after all.

**`subscribeSpaces` handler** (registered at module load, always on):

```
if !agent || !did: return
st = getSpaceState()
for (space, at) in st.cleared: if _clearedSeen[space] != at: _clearedSeen[space] = at; forgetSpaceRecords(space, Number(at) || now)
clearEnded = a space in _clearingSeen is no longer in st.clearing (forget it and its late puts); _clearingSeen = st.clearing
if clearEnded: scheduleFlush()
caps = JSON.stringify(st.capabilities?.spaceTypes || null)
if _lastSpaceCaps !== null && caps != _lastSpaceCaps && holds exist: releaseHeld(h => h.why != 'closed')   // a new sign-in
_lastSpaceCaps = caps
releaseHeld(heldNoLonger)                     // a group that reads open again, a read that came back
if _waitingSpaces has a space whose spaceWriteState is no longer 'unread': clear them; scheduleFlush()
refreshHeldMarks()
if st.status == 'checking': return
key = spaceKey(st); if key == _lastSpaceKey: return
first = _lastSpaceKey === null; _lastSpaceKey = key
if first && !allSpaceUris().length: return     // the running load covers it
if state.loadedAt && key != _appliedSpaceKey && online: set({ spacesBehind: 'wait' })   // the lists stand for the old set (S6)
if _spaceMergeAhead > 0: _pendingSpaceKey = key; return     // a load on its way folds it in (§2.5)
load()
```

`spacesBehind` (final sweep S6, architecture rule 9): after a whole load, a
new space set (your groups' first listing, a group joined) is merged by the
load it starts, which runs with `status 'ready'` and the old `loadedAt`. Until
it lands, the store's challenges and participations stand for the old set, so
`OwnRecords.state(_:online:spaces: true)` (05 §2.5.8) waits rather than read
a challenge of yours in that group as none. Offline no load runs and the
snapshot stands, so nothing is marked. A load that merged the current key
clears it, unless a challenge or participation listing in some space came
back cut short or failed for now (mergeSpaceData's `listsUnsure`: such a
group holds none of yours yet; a refusal for good, a group closed to you, is
an answer and doesn't hold it); one that settles with no load left in flight and the key still
unmerged turns it `'failed'` (Try again loads, and a load that merges it
clears it).

- **Leak-rule refusals** (toasts, `'error'`, words by place, §1.1
  `LEAK_REFUSED`): `reachableMembers` (folder), widget create/update, linked
  milestone (`refuseLink`), `joinChallenge` (tracker and challenge in
  different places), `likeSubject` (any space subject), `postComment` (space
  type without `comment`), check-in trackers (`refuseSpaceTrackers`). Silent
  sanitizers: `createTracker` drops an unreachable `source`,
  `keepReachableLinks` turns unreachable linked steps into plain not-done
  steps, `saveQuickLog` drops space items, `cleanCheckinTrackers` drops space
  URIs, `answerOccurrence`/`skipOccurrence` refuse a space tracker
  (`{ok:false}`) and never list a space entry URI, `mergedOccurrence` falls
  back to the local copy if the merge names a space, and the drain's backstop
  drops any public put that names a space.
- **Auto-share is a hard stop for space trackers** (both share paths return
  before any bookkeeping, and a post kept for later is let go once its
  tracker is in a space).

### 2.11 Connected-tracker sync (forward and history)

`syncConnectedTracker(tracker, { history = false })`:

```
if !agent || !did: { ok: false }
cur = currentTracker(tracker.uri) || tracker
if !isConnectable(cur) (substrate != 'number'): { ok: false }
conn = cur.value.connection; if !conn?.collection || _syncing.has(cur.uri): { ok: false }
if scopeCut(spaceOf(cur) || 'public'): { ok: false }   // its entries are a cut snapshot's: a manual day it can't see would look empty
_syncing.add(cur.uri)
try:
  scale = cur.value.scale || 0
  connectedDate = localDateOf(conn.connectedAt) || todayLocalDate()
  since = history ? null : connectedDate
  distinct = conn.metric === 'distinct'
  keyDated = datedByKey(conn)                     // the day is the record's own write time (createdAt, or the source's usual date field)
  stopBefore = history || distinct || !keyDated ? null : startOfLocalDay(connectedDate) - FORWARD_READ_MARGIN_MS
  { records, capped, oldest } = await listForeignRecords(agent, did, conn.collection, { stopBefore })   // newest key first, up to 40 pages
  if !trackerStands(cur.uri): { ok: false }        // deleted meanwhile (its entry deletes are queued)
  if capped && distinct:  if !history: noteConnection(uri, 'uncounted'); return { ok: true, capped, changed: 0, uncounted: true }
  if capped && !keyDated: if !history: noteConnection(uri, 'undated');   return { ok: true, capped, changed: 0, uncounted: true, undated: true }
  noteConnection(uri, null)                        // it counted
  floor = capped ? partialReadFloor(oldest, conn) : null
  whole(date) = !floor || date > floor             // days on or before the last one reached may be missing records
  derived = deriveEntries(records, conn, scale, { since })   // [{ value: { date, value } }]
  derivedByDate = Map(date → value)
  existing = state.entriesByTracker[cur.uri] || []
  manual = existing.filter(e => !e.value?.auto); manualDates = Set(manual dates)
  autoByDate = Map(existing auto entries by date)
  puts = []; deletes = []
  for (date, value) in derivedByDate:
    if manualDates.has(date) || !whole(date): continue        // never overwrite a manual log (same rkey); never a partial day
    prev = autoByDate.get(date)
    if !prev || Number(prev.value.value) !== Number(value): puts.push({ date, value, backfill: date < connectedDate })
  for date in autoByDate.keys():
    if !history && date < connectedDate: continue   // forward never prunes pre-connect history
    if !whole(date): continue
    if !derivedByDate.has(date): deletes.push(date)
  if no puts and no deletes: { ok: true, capped, changed: 0 }
  space = spaceOf(cur); ops = []; nextAuto = Map(autoByDate)
  for d in deletes: nextAuto.delete(d); ops.push({ type: 'delete', collection: entry, rkey: dayRkey(cur.uri, d), space })
  for p in puts: record (connected shape, §2.9); nextAuto.set(date, { rkey, value: record }); ops.push({ type: 'put', collection: entry, rkey, record, space: inferSpace(entry, record) })
  if !trackerStands(cur.uri): { ok: false }        // deleted while the keys were worked out; nothing awaits from here to the set
  if space && isSpaceClosed(space): { ok: false, refused: 'closed' }   // a background sync says nothing
  set({ entriesByTracker: { ...state.entriesByTracker, [cur.uri]: [...manual, ...nextAuto.values()].sort(byEntryTime) } })
  persist()
  await enqueueOps(ops)                            // one batch
  { ok: true, capped, changed: puts.length + deletes.length }
catch: { ok: false }          // transient; next resync retries
finally: _syncing.delete(cur.uri)
```

`listForeignRecords(agent, did, collection, { maxPages = 40, stopBefore })`
(03) pages `listRecords` 100 at a time, newest record key first, and stops
once a page ends on a TID key made before `stopBefore`; `capped` is true only
when the page cap stopped it with records left that it needed; `oldest` =
`{ at: the last record's key time or null, value }`. `partialReadFloor(oldest,
conn)` (05): the later of that key's local day and the record's own date;
`'9999-12-31'` (no day whole) when the key isn't a TID or the day comes from
another field. `datedByKey(conn)`: `dateField` (default `createdAt`) is
`createdAt` or the source's usual date field.

- **Notes** (`state.connectionNotes`, this launch only): `uncounted` when a
  distinct count's read was cut (a value first seen in it may have been seen
  before, so nothing can be counted), `undated` when the day comes from
  another field and the read was cut (an unread record can fall on any day).
  Either way nothing is put, rewritten or deleted. A forward sync sets it, a
  sync that counted clears it, as do a disconnect and a delete. The screens
  word it (`screens/tracker/settings/connectionNote.js`, 05/12).
- Forward mode runs after EVERY landed load (`syncAllConnections(trackers, {
  head, unchanged })`): three at a time; a load that found the head unmoved
  skips each public tracker whose last ok forward sync was at that head with
  the connection as it is now (`_connSyncedAt` = `` `${rev}|${JSON.stringify(connection)}` ``);
  a failed sync forgets its stamp (tried again next time); a tracker in a
  space syncs every time (its entries live in the space, which the head
  doesn't cover).
- History (backfill) mode reads the whole collection; a cut read writes
  nothing for the days it may have seen in part, and deletes only on days it
  saw whole.
- `backfillWithFeedback` toasts (verbatim):
  - failure online: `'Couldn’t bring in past history. Try again.'` (`'error'`)
  - failure offline: `'Bringing in past history needs a connection. Try again when you’re back online.'` (`'error'`)
  - uncounted, undated: `'There are too many records to read them all, so nothing was brought in.'` (`'info'`)
  - uncounted, distinct: `'There are too many records to tell which ones are new, so nothing was brought in.'` (`'info'`)
  - success: `` res.changed ? `Brought in ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ', from your latest records only' : ''}.` : 'Nothing new to bring in.' `` (`'success'`)
- `connectTracker(tracker, connection)`: `prev` = current connection; `same =
  prev?.collection === connection?.collection`; `connectedAt = same &&
  prev?.connectedAt ? prev.connectedAt : nowIso()`; `conn = { ...connection,
  connectedAt }`; if same and `prev.backfilledAt` and the new one has none, keep
  it; `res = await updateTracker(tracker, { connection: conn })`; refused
  (`CLOSED_REFUSAL`) → return it; `await refreshConnection(tracker)`.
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
trigger = triggerFor(cur)          // the trigger in effect (utils/shareTriggers.js): one the tracker can no longer offer reads as cadence
fire = false; event = 'log'; latch = null; contentOpts = { note }
cadence: every = Math.max(1, Math.floor(share.every) || 1); fire = bumpAndShouldShare(did, uri, every).fire
goal:    reached = substrate == 'time' ? deriveGoalStatus(cur, entries).met === true : goalReached(cur, entries)
         if reached && !milestoneTaken(uri, 'goal'): fire; event = 'goal'; latch = 'goal'
record:  if valueScaled != null && prevMaxScaled > 0 && valueScaled > prevMaxScaled: fire; event = 'record'; contentOpts = { note, valueScaled }
streak:  series = substrate == 'time' ? dailyItemCounts(entries) : entries
         m = streakMilestone(habitStreak(series, habitPeriod(cur), habitTarget(cur)))
         if m && !milestoneTaken(uri, `streak-${m}`): fire; event = 'streak'; latch = `streak-${m}`
if !fire: return
content = logShareContent(cur, { ...contentOpts, event })
if !hasSharedBefore(did, uri):
  if latch: markMilestone(did, uri, latch)        // the composer has it now (Not now skips that one post)
  openBskyCompose({ kind: 'log', trackerUri: uri, firstRun: true, message, embed, link, ogImageUrl }); return
await sendAutoPost(uri, content, latch)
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
  Math.round(done / total * 100)`. Trigger (`triggerFor`) `goal`: `done >=
  total && total > 0` and `!milestoneTaken(uri, 'goal')` → event `'goal'`,
  latch `'goal'`. Anything else → cadence (every N completions). Content:
  ``accountabilityPost({ name: cur.value.name || 'My project', substrate:
  'project', event, figure: { valueText: `${pct}% complete` }, share, handle,
  ref })``. Then the same preview/post branch (the preview latches;
  `sendAutoPost` otherwise). Note it counts STORED `done` (linked rows never
  store it).
- **A milestone latches when its post is sent or its preview opens**, never
  before; while a post for it waits (below), `milestoneTaken` counts it as
  taken, so it isn't posted twice.

**Posts kept for later.** An auto-post goes over the network only (never the
outbox). `sendAutoPost(uri, { message, embed, ogImageUrl }, latch, { quiet })`:

```
try: offline → throw; await sendComposedPost(agent, did, { message, embed, ogImageUrl })
     latch → markMilestone(did, uri, latch); drop uri's pending post; toast 'Shared to Bluesky' ('success', 2500); 'sent'
catch e:
  shareRetryable(e) = !isOnline() || e.status == null || e.status >= 500 || e.status == 429 || e.status == 408
  retryable → keep it: pending list less uri's, plus { trackerUri, message, embed || null, ogImageUrl || null, latch, at: now }
              !quiet → toast online ? 'Couldn’t post to Bluesky. It will go out later.' : 'You’re offline, so the post to Bluesky will go out when you’re back online.' ('info', 4000)
              'waiting'
  else → drop uri's pending post; toast 'Couldn’t post to Bluesky.' ('error'); 'failed'
```

One post waits per tracker (the latest), in KV `tracker-share-pending-<did>`.
`sendPendingShares()` runs after every landed load (signed in, online, not
already running): for each kept post, in order, with the session unchanged
and online, skip one another tab sent meanwhile (not in the list any more);
drop it when its tracker no longer posts (gone, sharing off, posting paused,
archived, connected, in a space) or its latch fired meanwhile; else
`sendAutoPost(…, { quiet: true })`, stopping at the first that still waits.
On the web one tab sends at a time (`navigator.locks` `tracker-share-<did>`,
`ifAvailable`); **iOS** keeps only the `_sendingShares` single-flight (one
process).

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
collection = TRACKER_COLLECTIONS[substrate]; space = opts.space || null
if refuseClosedGroup(space): return null            // a group closed to you: toast, nothing made
if refuseUnofferedGroup(space): return null         // a group host's group writableGroups doesn't offer: toast, nothing made
rkey = TID; t0 = nowIso()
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
if _deletedTrackers.has(tracker.uri): return                // deleted this session: a put would bring it back
if closedRefusal(tracker): return CLOSED_REFUSAL            // the passed tracker's space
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
if scopeCut(space || 'public') && uri not in _orphans: _orphans.push({ uri, space }); writeOrphans()   // the cut days' entries: swept later
noteConnection(uri, null)
set({ trackers without it, entriesByTracker without its key }); persist()
forgetRefused(uri)                // a refusal of it no longer stands; a later refused put of it is ignored
if runningTimer?.trackerUri == uri: await clearRunningTimer()
await enqueueDelete(collection, tracker.rkey, space)
await enqueueDeletes(entry, entries.map(e => e.rkey).filter(Boolean), space)     // one bulk transaction
for f in folders whose members include uri and whose space isn't closed: await updateFolder(f, { members: without uri })
list = (await confirmSingleton('checkins')) ? checkinList() : []
if any check-in lists uri: await putCheckins({ checkins: list.map(c => ({ ...c, trackers: c.trackers without uri })) })
```

Past occurrences keep the URI (history). Dashboards/widgets/linked milestones/
participations pointing at the tracker are NOT cleaned (widgets resolve
missing trackers; linked milestones show "broken").

**The orphan sweep.** A tracker deleted while its scope's entries are still a
cut snapshot's (or a cut listing's) leaves its entries on the days the store
never saw on the PDS (world-readable, and back on every load). Its URI is kept
in KV `tracker-orphans-v1-<did>` (`[{ uri, space }]`, an empty list removes
the key; a closed app keeps it too), and after a landed load
`sweepOrphans(read)` (`read` = `'public'` plus each space whose entries that
load read whole) handles each orphan: its scope still cut, or not in `read` →
kept for a later load (a launch after the delete may not know its space was
cut, and a failed read shows none of its entries); a tracker with that URI
exists again → forgotten; else every entry the load filed under it is
dropped from the store and deleted in one batch (`enqueueOps`), and the
orphan is forgotten.

### 2.16 Challenges

`joinChallenge({ challengeUri, trackerUri, substrate, joinedVia, displayName })`:
no account → `null` (§1.3); `space = spaceOfUri(challengeUri)`; a group closed
to you → toast, `null`; if `(spaceOfUri(trackerUri) || null) !== (space ||
null)` → toast `leakWords('challenge')` ('Only a tracker kept in the same place
as the challenge can join it.'), return `null`. rkey =
`` deterministicRkey(`${did}|${challengeUri}`) `` (re-joining upserts). Record `{
$type: challengeParticipant, challenge, tracker, trackerKind: substrate,
createdAt, joinedVia?, displayName? }`, `displayName` =
`clampToLexicon(String(displayName || '').trim(), 64, 100)` (whole graphemes
within 64 graphemes and 100 bytes, `utils/trackerDraft.js#clampText`), left
out when empty. State: `[participation, ...others without that challenge]`.
Put with `space`.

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
if !tracker: return null                                             // refused (a group closed to you, a group host's group
                                                                     // not offered for new data, signed out): nothing made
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
  `comment` → toast `leakWords('comment', subjectUri)`, `null`; a group closed
  to you → toast, `null`. Record `{ $type: comment, subject: subjectUri, text:
  clampToLexicon(String(text || '').trim(), 1500, 3000), visibility: space ?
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
| drain leak backstop (after the dropped toast) | `leakWords('drained', <the space URIs the dropped puts named>)`: `A change that would have made something in your private space public wasn’t saved.` (or `a private group`, `a group`, `your private space or a private group`, …: §1.1's place words) | error |
| outbox write failed | `Couldn’t queue an offline change.` | error |
| outbox not durable, once a session | `This browser won’t let the app keep changes offline. Keep it open until they’ve synced.` (iOS words: §3.5) | info, 8000 |
| a write into a group closed to you (`closedWords(code)`, at most once per 2 s) | `This group isn’t open to you. That change wasn’t saved.` (`not-member`); `[App name] isn’t open to this group’s members right now. That change wasn’t saved.` (`closed-to-members`); `This group was deleted. That change wasn’t saved.` (`deleted`); `This group is switched off. That change wasn’t saved.` (`deactivated`); `This group is on a server [App name] doesn’t know. That change wasn’t saved.` (`unknown-host`); `This group isn’t open to you right now. That change wasn’t saved.` (`app-refused`, `version`: `groupRefusedWords` has none) | error |
| a new tracker in a group host's group not offered for new data (`refuseUnofferedGroup`: `utils/groups.js#newTrackerGroupWords(row, groupOfferWhy(space))`, by `newTrackerGroupCode`, first match) | `This group is open to anyone, so a new tracker can’t go in it.` (`row.open`); `This group hasn’t added [App name] yet, so a new tracker can’t go in it.` (`row.known && !row.added`); where private spaces don't work here (`gate` off): `Your sign-in doesn’t cover groups yet, so a new tracker can’t go in this one. Sign out and back in to use them.` (`not-granted`, `scope`), `Couldn’t check whether groups work here, so a new tracker can’t go in this one.` (the check had no answer), `Groups aren’t available here yet, so a new tracker can’t go in this one.` (any other reason); `Your sign-in doesn’t cover groups on other servers, so a new tracker can’t go in this one.` (this sign-in doesn't cover `hostedGroup`); `This group hasn’t loaded, so a new tracker can’t go in it.` (otherwise) | error |
| a day the store hasn't read | `That day hasn’t loaded yet. Try again in a moment.` | info |
| clock: another device stopped it (`timerFlushed`) | `This clock was stopped on another device.` | info, 4000 |
| clock: another tab stopped it (web only) | `This clock was stopped in another tab.` | info, 4000 |
| auto-post kept for later, online / offline | `Couldn’t post to Bluesky. It will go out later.` / `You’re offline, so the post to Bluesky will go out when you’re back online.` | info, 4000 |
| auto-post refused for good | `Couldn’t post to Bluesky.` | error |
| archived tracker | `This tracker is archived. Unarchive it to log.` | info |
| auto-share posted | `Shared to Bluesky` | success, 2500 |
| connected tracker | `It logs itself from another app, so there’s nothing to log by hand.` | info |
| guardrail | `checkGuardrail(...).message` (e.g. `Below the minimum of 2 km`) | info |
| stop, local clock orphaned | `This clock’s tracker is gone, so its session wasn’t saved.` | info, 4000 |
| stop, local clock not loaded | `This clock’s tracker hasn’t loaded yet. Try again in a moment.` | info, 4000 |
| stop, archived | `Unarchive this tracker to save the running session` (no period) | info, 4000 |
| linked milestone toggle | `This milestone completes automatically from its linked tracker.` | info |
| leak refusals | `leakWords(kind, uris)` (§1.1 `LEAK_REFUSED`) | error |
| singleton not loaded | `NOT_LOADED.*` | info, 4000 |
| check-in space tracker | `leakWords('checkin', …)`: `Trackers in your private space can’t be in a check-in.` / `Trackers in a private group can’t be in a check-in.` / `Trackers in a group can’t be in a check-in.` | error |
| check-in cap | `You can have up to 32 check-ins.` | info |
| backfill | §2.11 | error / info / success |
| spaceStore | `Couldn’t create your private space.`, `Couldn’t name the group.`, `Only the person who made this group can add people.`, `Couldn’t add them. Try again.`, `Couldn’t take them out. Try again.`, `Couldn’t delete the group.`, `Deleting it needs a connection.`, `Couldn’t delete it. Try again.`, `Joining needs a connection.`, `Couldn’t join the group. Try again.`, and adding the app to a group: `addAppRefusedWords(code)` (§2.23) | error |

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

**The tracker store's own device keys**: `tracker-share-pending-<did>` (posts
kept for later, §2.12) and `tracker-orphans-v1-<did>` (the sweep, §2.15). The
spaces store's: `tracker-spaces-<did>` and `tracker-hosted-lookup-<did>`
(§1.17). `services/spaceService.js` keeps the spaces check's answer in
`tracker-spaces-support-<did>` (03). Reads that fail fall back to empty; every
write swallows its errors.

### 2.23 `spaceStore` rules

Every async path captures `gen` and drops its result after a reset; every
call that reaches the account's PDS, the backend's space reads or a group
host first waits for the session's answer (`sessionAnswered()`: the boot
hold, resolving true at once without one; false stops it). Reads through the
backend are `oauthClient.readSpace` and `oauthClient.groupHost` (03).

**What a read found** (`noteSpaceRead(space, code = null)`; no space or no DID
→ nothing): `read = code || 'open'`; `spaceReads[space] = read`;
`refusedBySpace[space] = code` (removed for `null`); the cache is written
when `refusedBySpace` changed. Every `spaceService#readAcrossMembers` call
reports here (`spaces.onSpaceRead`), so a refusal on any group read closes the
group for every write, and a read that comes back opens it.

**Closed** (`closedCodeOf(uri)`, `isSpaceClosed`):

```
kind = groupKindOf(uri); none → null                      // your private space is never closed
code = refusedBySpace[uri] || null                        // this session's read, else the one this device cached
if kind == 'hosted':
  h = (hostedNow.has(groupDid) || spaceReads[uri] != 'open') ? hostedByDid[groupDid] : null
      // a read this session that came back open outweighs what the cache last had from the host, not what the host said this session
  if h: code ||= h.refused; if !code && h.vouched === false: code = 'not-member'
        if code == 'not-member' && h.vouched === true: code = 'closed-to-members'    // the host lists you, the read refused you
        if h.deactivated: code = 'deactivated'
return code in CLOSED_SPACE_CODES ? code : null
```

**`confirmSpace(uri)`** (a group, signed in, the client can `readSpace`; else
resolves null): single-flight per space. One small read through the backend
of your own records there (`readAcrossMembers(client, uri, [folder], { dids:
[me] })`): it came back → `noteSpaceRead(uri, null)`, `'open'`; refused
(`code: 'SpaceRefused'`) with a code in `REFUSAL_CODES` → note it, resolve the
code; a refusal code this build doesn't know, or any other failure → `null`
(no answer: the write waits and it is asked again later, on the drain's
growing wait, never at once). After each listing, `confirmListedGroups()`
reads every group someone else runs that is listed, unread this session, and
of a type this sign-in covers, two at a time, so a closed one is known before
anything is written into it (a group closed by the cache's last refusal
included: it may have opened again).

**`refreshSpaces({ force })`**:

```
if !agent || !did: { answered: false, listed: false }
wait for the session's answer (no → { false, false })
wasReady = ownListing == 'ready'; set({ capabilities: normalize(client.capabilities), ownListing: wasReady ? 'ready' : 'loading' })
probe = await spaces.probeSupport(oauthClient, { force, did }); if gen changed: { false, false }
if !probe.supported:
  if probe.reason == null && state.supported:            // no answer, but known to work: keep saying so
     set({ error, errorStatus, ownListing: wasReady || ready now ? 'ready' : 'error' }); return { false, false }
  set({ status: 'unsupported', supported: false, reason: probe.reason,
        error/errorStatus only when reason == null, hosted: { status: 'off', truncated: false },
        ownListing: probe.reason != null ? 'idle' : 'error' }); writeCache()
  return { answered: probe.reason != null, listed: false }
results = for each [key, type, byMe] of [['personal', personal, true], ['group', group, false], ['hostedGroup', hostedGroup, false]] (in parallel):
  !spaceTypeCovered(type) → { ok: true, uncovered: true }       // the last listing of that type stays: your records there are held, not gone
  try uris = spaces.listSpaces(agent, { spaceType: type, did: byMe ? me : null })   // never an unfiltered listSpaces
  catch → { ok: false, error }
if gen changed: { false, false }
for each ok, covered result: listed[key] = uniq([...uris of that type (personal: authority == me), ...listed[key] written since this refresh began])
personal = ok.personal ? the listed personal uri with skey 'self' || null : state.personal
set({ status: 'ready', supported: true, reason: null, personal, error: first failure?.message || null, errorStatus,
      ownListing: (ok.group && ok.hostedGroup) || wasReady || ready now ? 'ready' : 'error' })
setGroups({ hosted: { ...hosted, status: hostedStatus() } }); writeCache()
refreshHosted() (background); confirmListedGroups()
return { answered: true, listed: !!ok.group }
```

`probeSupport` (03) → `{ supported, reason }`: the capability gate first
(`refused` when this session came from the sign-in fallback, `env-off`, or
`not-granted` when the backend has spaces on but this grant predates it;
nothing when the backend couldn't read the granted scope), then one
`listSpaces` for a type the grant covers (personal with `did` = you, else a
group type, `limit: 1`): `pds` for 404/501/MethodNotImplemented (cached a
day), `scope` for ScopeMissing (this session only), `null` for anything else
(never cached). `hostedStatus()`: `'off'` unless supported, the sign-in's
`capabilities.groups`, and the client can call the group host; else the hosted
status (`'idle'` for `'off'`).

**The group host** (`refreshHosted({ force })`): off → `hosted: 'off'`; the
lookup off and no hosted space listed → `hosted: 'idle'` (the host is never
asked "which groups am I in" unless you said so); one read in flight unless
`force`. `hosted: 'loading'`; `spaces.loadHostedGroups(client, { also: <the
group DIDs of your listed hosted spaces>, all: lookup })` → `{ rows,
truncated, partial }`; for each row: a fresh detail (`'ready'`) or no earlier
word replaces what was known (names, handle and site kept when the host
leaves them out, `keepNames`), else the earlier word stays with the new
`listed`, `detail`, `refused`; `listed` = the host lists you (or the lookup is
off and it did before and you hold data there); an added row leaves `stuck`;
a ready row's roster goes into `membersBySpace` (state `ready`, not partial)
and its name into `labelsBySpace`, and the group counts as answered this
session (`hostedNow`). A group the host didn't mention keeps its old word when
the read was partial or truncated, or its link was opened. Then `hosted: {
status: 'ready', truncated }`, rows, cache. A throw → `hosted: 'error'`
(nothing known is dropped). `refreshHostedGroup(uri)` reads one group again
(a page opened) only when the lookup is on, its space is listed, or its link
was opened. `setHostedLookup(on)` writes `tracker-hosted-lookup-<did>`; off
forgets the host's word on groups you hold nothing in and reads again; on
reads at once (`force`). `lookUpHostedGroups()` = `setHostedLookup(true)`.

**`addAppToGroup(groupDid)`** (network): offline → toast
`addAppRefusedWords('offline')` ('Adding it needs a connection.'), `{ ok:
false, offline: true }`. `spaces.addAppToGroup` (the host's `createSpace`):
ok → `stuck` forgets it, the row becomes `added`, `private`, not `open`, with
`access: { readableBy: ['member'], writableBy: null, credentialScopes: null }`,
cache, the host's own word read in the background; `{ ok: true, uri }`.
Refused (`GroupRefused`): `stuck` → remembered, `{ ok: false, stuck: true }`
(no toast); `forbidden` → `canAdd: false`, toast `addAppRefusedWords('forbidden')`
('An admin of the group can add [App name].'); `deactivated` →
`deactivated: true`, toast 'This group is switched off.'; anything else →
toast `addAppRefusedWords(code || 'error')` ('This group isn’t open to
you.' / 'This group is on a server [App name] doesn’t know.' for
`not-member` / `unknown-host`, 'Couldn’t add it to the group. Try again.' for
no answer, else 'Couldn’t add it to the group.').

**`createGroupSteps(draft, resume)`**: unsupported → `{ uri: resume?.uri ||
null, failed: 'space', pending: resume?.pending || [], named: !!resume?.named,
error: null, unsupported: true }`. Else `busy`; `runGroupSteps({ owner: did,
members, name }, resume, ops)` (`utils/spacesCreate.js`, order **space →
name → people**: create the space if there is no `uri`; write the name once
when not `named` and the trimmed name isn't empty (`failed: 'name'`); add
each `pending` person one by one, stopping at the first failure (`failed:
'members'`, that DID first in `pending`); you are never added), with
`createSpace = spaces.createGroupSpace(agent, did, { skey: generateTid() })`
(`com.atproto.space.createSpace` with `POLICY.group`), `writeName(uri) =
writeSpaceDescriptor(agent, did, uri, { name, description })`, `putMember(uri,
m) = spaces.putMember(agent, uri, m, { me: did })`
(`com.atproto.memberspace.putMember`). After: session changed → `{ ...r,
stale: true }`; a made space joins `listed.group` at once (finished or not);
its label only when `named && name`; its members `[you (owner, joined), each
added person (joined: false)]`; `busy: false`; `error: r.error?.message ||
null`; cache. Never toasts (the caller says what happened).

**`loadSpaceLabel(space)`**: no space or client → null; a found label → it.
Hosted → the host's name (no call of its own). App-made: one read in flight; a
miss is asked again only after `LABEL_RETRY_MS` (60 s); `spaces.loadSpaceLabel`
reads the authority's records only (its named folder, else one of its
challenges' names); a found name is cached, a miss (or a failure) is never
cached as "no name".

**`loadMembers(space)`**: one read in flight per space; `'loading'`; app-made
→ `spaces.loadGroupMembers(client, space, { me })` (the authority first: the
owner reads its member list, anyone else the published member records; each
person `joined` from the writer set, the owner seeing who was added and
hasn't joined, everyone else only who joined), `partial` from the read;
hosted → only where the host may be asked (else it fails), the host's roster.
Done → `membersBySpace`, `'ready'`, `membersPartialBySpace` set or cleared; a
failure → `'error'`, the last list kept, never an empty one.

**Delete what I wrote** (`deleteMyData(space)`; a group, signed in): offline →
toast 'Deleting it needs a connection.', false. `clearing[space] = now`;
`spaces.clearMySpaceRecords(agent, space, did)`
(`com.atproto.space.clearRecords` on your own repo there, 120 s): ok →
`cleared[space] = now`, `clearing` without it, `dataEpoch + 1` (the tracker
store reads it again), true; failure → `clearing` without it, toast 'Couldn’t
delete it. Try again.', false. The caller says how much goes first, from the
tracker store's own records there. Your PDS still lists the group afterwards.

**Join** (`joinGroup(space)`): §1.17's row. The membership record's only job
is to be a write (01 §2.9).

**Group links** (a group that isn't one of yours: reading it tells whoever
runs it who you are):

```
spaceLinkState(uri):           // may a record in this space be read now?
  not a group → 'open'
  no DID, or status not 'ready'/'unsupported' → 'wait'          // the account's groups aren't known yet
  your own group, a link you said to open, a space in allSpaceUris(), or a listed row → 'open'
  else → 'confirm'                                             // ask first (SPACE_COPY.openUnknown)
confirmSpaceLink(uri): a group, signed in, not yet → confirmed.add(uri); opened[uri] = true (reads nothing)
groupConfirmed(uri): confirmed.has(uri)
whenSpacesKnown(ms = 10000): resolves true once status is 'ready'/'unsupported', else after ms with whether it is
openGroup(uri):                // a group page opened from a link you confirmed
  confirmed.add(uri); opened[uri] = true; visit { status: 'loading' }
  own:    spaces.loadSpaceLabel → label when found; visit { status: mine ? 'ready' : 'invitee' }
          refused (SpaceRefused) → { status: 'refused', refused: code || 'not-member' }; else { status: 'error' }
  hosted: no group host this session → { status: 'refused', refused: 'unsupported' }
          spaces.loadHostedGroup → merged as the host's word; deactivated → refused 'deactivated';
          vouched === false → refused 'not-member'; else { status: 'ready' }
          GroupRefused → refused (code || 'unknown-host'); else { status: 'error' }
visitOf(uri): the visit
```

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
8. `clearDay` resolves nothing, except `{ ok: false, refused: 'not-loaded' }`
   for a day the store hasn't read (§2.9).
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
    removing the key (§1.2); only a load, the overlay, `deleteTracker`, the
    orphan sweep and `forgetSpaceRecords` remove keys.
18. `startClock` resolves the prior stop result or `null`, but
    `CLOSED_REFUSAL` (an object) for a tracker in a closed group;
    `updateTracker`, `updateFolder`, `updateChallenge` and `restoreEntry`
    resolve nothing on success and `CLOSED_REFUSAL` when refused.
19. The closed-group toast is said at most once per 2 s, so the second of two
    refused writes in a burst is silent (both still refuse).
20. `stepCounter`'s haptic now fires after every guard (a refused tap is
    silent); `tapToggle`'s still fires before `logNumber`'s own guards, so a
    toggle refused for an archived tracker or an unread day still buzzes.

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
    LeakRule.swift                namesSpace, spaceUrisIn, canReference, spaceOf, inferSpace, LeakPlace + place(of:)
                                  (privatePlace), words(_:_:) (leakWords: the LEAK_REFUSED strings by place)
    LoadJournal.swift             writeClock/journal/activeLoads + localWrites(for:queued:)
    LocalOverlay.swift            overlayLocalWrites(...)
    ClockResolution.swift         resolveClock(...) as a pure function of its inputs
    Retryable.swift               retryable(_ error:, online:)
    MilestoneOps.swift            stripLinkedDone, keepReachableLinks, move/moveTo/reorder (pure)
    CheckinSetupNormalize.swift   clampText, jsTrim use, cleanPauses, endPausesAt, normalizeSchedule,
                                  normalizeCheckin, cleanCheckinTrackers, newCheckinId, reorderBy, dropUndefined
    GameScoring.swift             scoringScale, normalizeRound, withGameTotal, resultMode, stampResult, withRounds
    SpaceMerge.swift              mergeSpaceData core (pure over inputs + fail-streak struct; held, unsure, settled)
    HeldMarks.swift               heldCodeFor inputs → markHeld over a slice (pure)
    SnapshotTrim.swift            the horizon loop of writeSnapshot, trimmedDay (pure over the encoded size)
    TimerPlan.swift               clockRef, timerClocks merge, timerPlan's decision, trackerReadWhole (pure)
    ConnectionDiff.swift          the puts/deletes diff of syncConnectedTracker (pure; whole(date), notes)
  TrackerStore.swift              the @Observable class: state, init, reset, set/persist helpers
  TrackerStore+Lifecycle.swift    initialize(...), reset(...), resync, refresh, foregroundResync, connectivityChanged
  TrackerStore+Load.swift         load(), the head gate, settleClock, commitClockAt, commitClockFromFields, the orphan sweep
  TrackerStore+Drain.swift        flush(), scheduleFlush, the two-lane drain, retries, enqueue*, bumpPending, the
                                  dropped-write toast, refused writes (noteRefused, clearRefused, forgetRefused,
                                  wasRefused, claimRefused)
  TrackerStore+Spaces.swift       the spaces observer, mergeSpaceData glue, held ops (holds, release, heldSync),
                                  closed groups (closedRefusal), held marks, forgetSpaceRecords, afterSpacePut
  TrackerStore+Connections.swift  syncConnectedTracker, backfill*, preview/fetch passthroughs, connect/disconnect
  TrackerStore+AutoShare.swift    logShareContent, autoShare decision + post, milestone share, posts kept for later, share settings
  TrackerStore+Number.swift       logNumber, applyPreset, clearDay, editDay, tapToggle, untapToggle, stepCounter
  TrackerStore+Time.swift         add/edit/deleteTimeEntry, clock actions, timer ops (clocks, seenUp), timerFlushed, resolveTimerConflict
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
  public var held: String?           // 01 §1.4's hold code (JSON key "held"), space records only; never in `value`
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
public struct OkResult: Sendable, Equatable { public var ok: Bool; public var rkey: String? = nil; public var refusal: StoreRefusal? = nil }
// 00 §3.16 owns StoreRefusal and holds these two cases (2026-11-01):
//   .closedGroup(String)  the closed code; message = closedWords(code) (§2.21); JS { ok: false, refused: 'closed' }
//   .dayNotLoaded         message "That day hasn’t loaded yet. Try again in a moment."; JS { ok: false, refused: 'not-loaded' }
public extension OkResult {                                   // CLOSED_REFUSAL and the unread-day refusal
  static func closedGroup(_ code: String) -> OkResult { OkResult(ok: false, refusal: .closedGroup(code)) }
  static let dayNotLoaded = OkResult(ok: false, refusal: .dayNotLoaded)
  var refusedClosed: Bool { if case .closedGroup? = refusal { true } else { false } }   // JS res?.refused === 'closed'
}
public struct CounterResult: Sendable, Equatable { public var ok: Bool; public var value: Int64?; public var refusal: StoreRefusal? = nil }
public enum ConnectionNote: String, Codable, Sendable { case uncounted, undated }
public struct ConnectionSyncResult: Sendable, Equatable { public var ok: Bool; public var capped: Bool? = nil; public var changed: Int? = nil
  public var uncounted: Bool = false; public var undated: Bool = false; public var refusal: StoreRefusal? = nil }   // refusal: .closedGroup
public struct ClockRef: Codable, Sendable, Hashable { public var tracker: String; public var startedAt: String }   // a timer op's `clocks` item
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
/// Errors: XRPCError { status: Int?, code: String?, message: String }; status nil for transport failures.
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
  // the head gate (§2.5): describeRepo's DID document → the PDS origin; getLatestCommit on it, public, 3 s
  func repoPds(did: String) async throws -> String?                                        // throws: ask on the next load; nil: none named
  func latestCommitRev(pds: String, did: String) async -> String?                          // nil on any failure or after 3 s
  // services/connectionService.js
  func listForeignRecords(did: String, collection: String, maxPages: Int, stopBefore: Date?) async throws
       -> (records: [JSONValue], capped: Bool, oldest: (at: Date?, value: JSONValue)?)
  func previewConnection(did: String, connection: JSONObject, scale: Int) async throws -> ConnectionPreview
  func listRepoCollections(did: String) async -> [String]?
  func fetchSampleFields(did: String, collection: String) async -> (sample: JSONObject?, fields: [String])
  // services/spaceService.js (never throws)
  func loadSpaceBundle(did: String, space: String) async -> SpaceBundle
  // SpaceBundle { space, trackers, entriesByTracker, folders, challenges, participations,
  //               failed: [String] (ordered, de-duplicated), failedWhy: [String: SpaceReadFailureKind] (.definite | .transient),
  //               failedCode: [String: String] (a definite failure's closed code), truncated: [String] }
  // services/postService.js
  func sendComposedPost(did: String, post: ComposedPost) async throws
  // utils/didResolver.js
  func resolveHandleToDid(_ handle: String) async throws -> String?
}
```

00 §3.7 holds the binding signature of `StoreServices` and `SpaceBundle`
(owner 02 for the shape), the members new in this pass included
(`repoPds`, `latestCommitRev`, `listForeignRecords`' `stopBefore` and
`oldest` as 03's `ForeignRecordsPage`, `SpaceBundle`'s `failedWhy`,
`failedCode`, `truncated`); where the sketch above differs (the tuple, the
older `JSONValue`, `RepoRecord` and clock shapes), 00 wins.
The timer read-compare reads the singleton through `loadSingleton(did:,
collection: .timer)`. The spaces store needs its own services
(`SpaceStoreServices`, §3.8), and the tracker store asks the spaces store
(not a service) whether a group is closed, covered or read.

Pure utilities from other specs that the store calls (Swift names to be
matched to those specs): `todayLocalDate`, `localDateOf`, `deterministicEntryRkey`
(SHA-256 in pure Swift, synchronous), `deterministicRkey`, `buildAtUri`,
`buildSpaceRecordUri`, `spaceOfUri`, `parseSpaceUri`, `isSpaceUri`,
`spaceAcceptsCollection`, `substrateOf`, `usesDayRkey`, `usesTidRkey`,
`isConnectable`, `hasConnection`, `deriveEntries`, `datedByKey`,
`partialReadFloor`, `startOfLocalDay`, `triggerFor`, `groupRefusedWords`,
`entryTrackerUri`/`entryForStore` (01 `RecordBuilders`), `checkGuardrail`,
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
  public enum SpacesBehind: String, Sendable { case wait, failed }
  public private(set) var spacesBehind: SpacesBehind? = nil      // §1.2, §2.10's subscribeSpaces handler (final sweep S6); never in the snapshot
  public private(set) var error: String?
  public private(set) var retrying = false                     // a load from .error is running (§2.5)
  public private(set) var refused: [String] = []               // tracker URIs whose put was refused for good (§2.4)
  public private(set) var connectionNotes: [String: ConnectionNote] = [:]   // §2.11; never in the snapshot
  public private(set) var known: Set<SingletonSlice> = []      // observed: checkinsKnown depends on it
  public var loadSettled: Bool { settledAt != nil }            // useLoadSettled: observing it tracks settledAt alone
  public func connectionNote(for trackerUri: String?) -> ConnectionNote?   // useConnectionNote
  public private(set) var levelingRevisions = LevelingRevisions(trackers: [:], entries: [:], folders: 0, challenges: 0,
      participations: 0, follows: 0, likes: 0, dashboards: 0)   // iOS-only (04 §2.14.5's cache key, standing in for
      // the JS `===` on each list): `folders`, `challenges`, `participations`, `follows`, `likes`, `dashboards` each count
      // up whenever that slice is assigned; `trackers[uri]` whenever that tracker's record changes, `entries[uri]` whenever
      // its entry list does (a removed tracker drops both keys). Memory only, never in the snapshot; a reset starts again.

  // ---- dependencies (ObservationIgnored) ----
  public init(services: any StoreServices, outbox: Outbox, snapshots: SnapshotCache, kv: any KeyValueStore,
              sync: SyncStatus, toasts: ToastCenter, spaces: SpaceStore, device: CheckinDeviceStore,
              shares: ShareLedger, compose: ComposeRequests, clock: any StoreClock, ids: any IDSource,
              connectivity: any ConnectivityProvider, haptic: @escaping @MainActor (HapticKind) -> Void)

  // ---- lifecycle ----
  public func initialize(did: String, handle: String?)            // initTrackers (the agent lives in `services`)
  public func holdLoads(until answered: Task<Bool, Never>)         // holdLoadsUntil: loads and drains wait; false → nothing runs
  public func reset(forgetSnapshot: Bool = false)                  // resetTrackers
  public func refresh() async                                       // resync (pull to refresh)
  public func load() async
  public func flush() async
  public func connectivityChanged(online: Bool)                     // the tracker store's online listener: online && did != nil → refresh()
  public func foregroundResync(minInterval: TimeInterval = 30)     // scenePhase .active
  public func persistNow()                                          // flushPersist: scenePhase .inactive/.background, sign-out, a space clock

  // ---- connections ----
  @discardableResult public func syncConnectedTracker(_ t: RepoRecord, history: Bool = false) async -> ConnectionSyncResult
  @discardableResult public func refreshConnection(_ t: RepoRecord) async -> ConnectionSyncResult
  @discardableResult public func backfillConnectedTracker(_ t: RepoRecord) async -> ConnectionSyncResult
  @discardableResult public func backfillWithFeedback(_ t: RepoRecord) async -> ConnectionSyncResult
  public func previewConnection(_ connection: JSONObject, scale: Int = 0) async -> ConnectionPreview?
  public func fetchRepoCollections() async -> [String]?
  public func fetchSampleFields(_ collection: String) async -> (sample: JSONObject?, fields: [String])
  @discardableResult public func connectTracker(_ t: RepoRecord, connection: JSONObject) async -> OkResult      // refusal: .closedGroup
  @discardableResult public func disconnectTracker(_ t: RepoRecord) -> OkResult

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
  @discardableResult public func clearDay(_ t: RepoRecord, date: String? = nil) -> OkResult   // ok unless .dayNotLoaded (JS: nothing, or { refused: 'not-loaded' })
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
  @discardableResult public func restoreEntry(_ t: RepoRecord, entry: RepoRecord) -> OkResult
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
  @discardableResult public func updateTracker(_ t: RepoRecord, _ patch: RecordPatch) -> OkResult   // ok, or .closedGroup (JS undefined / CLOSED_REFUSAL)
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
  @discardableResult public func updateFolder(_ f: RepoRecord, _ patch: RecordPatch) -> OkResult
  public func toggleFolderMember(_ f: RepoRecord, memberUri: String)
  public func deleteFolder(_ f: RepoRecord)
  @discardableResult public func createChallenge(_ fields: JSONObject = [:], space: String? = nil) -> RepoRecord?   // nil: no account
  @discardableResult public func updateChallenge(_ c: RepoRecord, _ patch: RecordPatch) -> OkResult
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
  public var ownSpaceRecordsState: OwnRecordsState { get }        // ownRecordsNow({ spaces: true }): your challenges and participations, waiting on spacesBehind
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

  // ---- spaces (§2.10) ----
  @discardableResult public func forgetSpaceRecords(_ space: String, before: Date? = nil) async -> Int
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
reason as data too (`OkResult.refusal: StoreRefusal?`, 00 §3.16, whose
`message` is the toast text), so an intent can speak the same words. A write
into a group closed to you returns `.closedGroup(code)` (the toast is said
once per 2 s; the result always carries it), an unread day `.dayNotLoaded`.
The creates that resolve `null` in the JS (`createTracker`, `copyTracker`,
`createChallenge`, `joinChallenge`, `joinChallengeByClone`, `postComment`)
return nil in Swift with the toast, as for every refusal; `startClock`
returns `OkResult.closedGroup(code)` where the JS resolves `CLOSED_REFUSAL`.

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
  public var clocks: [ClockRef]?      // timer ops only (§2.3); nil = an old op, written blind
  public var seenUp: Bool?            // timer puts only; encoded only when true
  public static func key(did: String, collection: String, rkey: String, space: String? = nil) -> String {
    if let space { return "\(did)::\(space)::\(collection)::\(rkey)" }
    return "\(did)::\(collection)::\(rkey)"
  }
}

@MainActor public final class Outbox {
  public init(log: OutboxLog)                  // replays the log into `ops`; a log that can't be read starts empty, memory-only
  private var ops: [String: OutboxOp]
  private var memoryOnly: Set<String> = []     // keys the log didn't take (outbox.js `_mem`)
  private var failedAt: ContinuousClock.Instant? = nil
  public var isDurable: Bool { memoryOnly.isEmpty }
  public func add(_ op: OutboxOp)              // replace by key, then log.append(.put(op)); an append that throws keeps the op
                                               // (memoryOnly), never fails the add (JS addOps never throws)
  public func add(_ ops: [OutboxOp])           // one append batch, same rule
  public func delete(key: String)
  public func deleteIf(key: String, matching op: OutboxOp)   // id rule, else ts (§2.3); log errors ignored
  public func discardSpace(did: String, space: String, before: Int64 = .max) -> Int   // §1.17 discardSpace; one {"del"} line per op
  public func ops(for did: String) -> [OutboxOp]    // filter did; stable sort ts asc, ties by key asc; retries memoryOnly first (below)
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
cascade is one batch append. A test double (`MemoryOutboxLog`) backs unit tests
(it can be told to throw, for the fallback below).

**The memory fallback** (the web's IndexedDB that won't open: a 5 s open
timeout, a failed open believed for 30 s, a closed connection reopened). The
iOS outbox's truth is already the in-memory map, so only the log can fail: an
append that throws (the App Group container missing, the disk full) leaves
the op in `ops` and its key in `memoryOnly`, and `isDurable` turns false.
The ops still drain. At most every 30 s (`REOPEN_MS`), the next `add` or
`ops(for:)` appends every `memoryOnly` op again and clears the keys that went
in. A log that can't be opened at launch starts empty and memory-only.
`sayIfNotDurable` toasts once a session while `isDurable` is false; the web
words are about a browser, so iOS says **"[App name] can’t keep changes on
this device right now. Keep it open until they’ve synced."** (`'info'`, 8 s;
iOS-only copy, for the owner's sign-off). The web's cross-tab journal rule
(`stored`/`complete`) has no iOS counterpart (one process).

The drain reads `outbox.ops(for: did)` once (the snapshot), re-reads each op
with `op(forKey:)` just before it goes (skipped when its id changed), awaits
the network write, then `deleteIf`. A newer op enqueued under the same key
during the await replaced the map entry, so `deleteIf` leaves it (different
id): the exact JS behaviour.

`journal` (§2.6) stores the same `OutboxOp` values; `localWrites(for:queued:)`
uses `op.ts` comparisons exactly as the JS.

### 3.6 Persistence

| JS storage | Swift | Key / path |
|---|---|---|
| `localStorage['tracker-cache-v2-<did>']` (whole-state snapshot) | `SnapshotCache` JSON file | `<root>/snapshots/<percent-encoded did>.json` |
| IndexedDB `tracker-outbox-v2` | `OutboxLog` | `<root>/outbox/outbox.jsonl` |
| `tracker-spaces-<did>` (v2), `tracker-hosted-lookup-<did>` | KV | same keys |
| `tracker-orphans-v1-<did>`, `tracker-share-pending-<did>` | KV | same keys (JSON arrays; an empty list removes the key) |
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
  var trimmedBefore: String?       // YYYY-MM-DD: the entries and occurrences before it were cut to fit
  var cutScopes: [String]?         // spaces whose entries listing stopped at its cap (space URIs only)
}
```

Paint rule: `trackers != nil` (an empty array paints `ready`). `known` is
filtered to `SingletonSlice` raw values. `cutScopes` keeps only space URIs;
`trimmedBefore` makes `_trimmed` (§1.3). Each row's `held` (01 §1.4) is
decoded as is, then `markHeld` keeps only a closed code until the spaces
store has painted its cache. `timerConflicts` is recomputed, never stored;
`status`, `loadedAt`, `settledAt`, `spacesBehind`, `pendingReferrer`,
`retrying`, `refused` and `connectionNotes` are never stored (a refusal is
this session's only).

Write policy (§2.5 "The snapshot"): `persist()` arms a 400 ms timer; the write
(`writeSnapshot`) encodes on the main actor and stores on a background `actor
SnapshotWriter` with version stamps (an older version never overwrites a newer
file). `persistNow()` writes at once: `scenePhase` `.inactive` or
`.background` (the web's `pagehide` and hidden), sign-out (unless the snapshot
is being forgotten), a clock on a space tracker starting, changing or
stopping (it lives nowhere else), and Delete what I wrote. The budget: iOS
measures the encoded JSON in UTF-8 bytes (`data.count`), not UTF-16 code
units (the web's `json.length`), against 2 500 000 (iOS-only decision: no
conversion, and a UTF-8 count is never below the UTF-16 one, so iOS trims no
later than the web would). A file system has no quota exception, so a write
that throws is treated as the web's quota error (try the next horizon); none
fits → delete the file. The outbox, not the snapshot, is the durability
boundary; a lost snapshot write only costs a stale cold paint, which the next
load fixes, and on `initialize` the queued ops are laid over the painted
snapshot (`layQueueOverSnapshot`, 00 C-43), so an offline cold start never
shows a pre-edit snapshot.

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
  if it is still the same task (compare an id). This single-flight is the
  whole of the web's Web Lock on iOS: one process drains (00 C-16).
- The lane retries (§2.4) are two `Task`s (`Task.sleep(for:)`), one per lane,
  each cancelled by `reset` and replaced only when none is pending; the
  delays are kept beside them. The 400 ms snapshot timer, the 200 ms flush
  debounce and the timer-op load nudge are `Task`s the same way.
- `holdLoads(until:)` stores the session's answer as a `Task<Bool, Never>`;
  `load()` and `flush()` `await` its value first and stop on `false`. The
  spaces store takes the same task.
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
  public private(set) var held = 0                              // private changes kept but not saved this session
  public private(set) var heldClosed = 0                        // the `closed` part of `held`
  public private(set) var heldWhy: [String: Int] = [:]          // counts by reason (§1.17)
  // Merges, then runs the wait rule of §1.17: not busy → cancel the wait Task, waited = false;
  // busy, !waited and no Task → start one (Task.sleep(for: waitDelay), then set waited = true).
  // `held` is not "busy". The Task handle is @ObservationIgnored.
  public func set(online: Bool? = nil, pending: Int? = nil, syncing: Bool? = nil,
                  held: Int? = nil, heldClosed: Int? = nil, heldWhy: [String: Int]? = nil)
  public var heldLine: String { Self.heldWords(held, why: heldWhy) }       // what 11's SyncStatusView says for held changes
  public static func heldWords(_ held: Int, why: [String: Int]) -> String  // §1.17 verbatim; "" when held <= 0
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

/// What the spaces store calls (03's LiveSpaceStoreServices over SpaceService and the BFF client; a fake backs
/// the tests). The value types are 03's (Services/SpaceService.swift, Net/BFF/BFFModels.swift).
public protocol SpaceStoreServices: Sendable {
  var capabilities: BFFCapabilities? { get async }                                   // normalizeCapabilities
  func probeSupport(capabilities: BFFCapabilities, did: String, force: Bool) async -> SpaceProbe   // 03: { supported, reason: SpaceProbeReason?, error }
  func listenToReads(_ fn: (@Sendable (_ space: String, _ refused: String?) -> Void)?) async   // SpaceReadNotes.listen (spaces.onSpaceRead)
  func listSpaces(spaceType: String, did: String?) async throws -> [String]          // never unfiltered
  func ensurePersonalSpace(did: String) async throws -> String
  func createGroupSpace(did: String, skey: String) async throws -> String?
  @discardableResult
  func writeSpaceDescriptor(did: String, space: String, name: String?, description: String?) async throws -> (rkey: String, value: JSONObject)
  func putMember(space: String, did: String, me: String) async throws
  func removeMember(space: String, did: String, me: String) async throws
  func deleteSpace(_ space: String) async throws
  func clearMySpaceRecords(space: String, did: String) async throws                  // clearRecords, 120 s
  func putSpaceRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws
  func loadSpaceLabel(_ space: String, group: HostedGroupPart?) async throws -> String?
  func loadGroupMembers(_ space: String, me: String) async throws -> GroupMembersRead
  func loadHostedRoster(groupDid: String) async throws -> [GroupMember]
  func loadHostedGroups(also: [String], all: Bool) async throws -> HostedGroupsRead
  func loadHostedGroup(groupDid: String) async throws -> HostedGroupPart
  func addAppToGroup(groupDid: String) async throws -> String                         // throws GroupRefused(code)
  func confirmRead(space: String, did: String) async throws                          // readAcrossMembers(space, [folder], dids: [did]); throws SpaceRefused(code)
  var canReadSpaces: Bool { get }                                                    // the client can readSpace
  var canAskGroupHost: Bool { get }                                                  // the client can groupHost
}

@MainActor @Observable public final class SpaceStore {
  public enum Status: String, Sendable { case idle, checking, ready, unsupported }
  public typealias Reason = SpaceProbeReason                                       // 03: env-off, not-granted, refused, pds, scope
  public enum OwnListing: String, Sendable { case idle, loading, ready, error }
  public enum HostedStatus: String, Sendable { case off, idle, loading, ready, error }
  public enum WriteState: String, Sendable { case open, closed, held, unread }
  public enum LinkState: String, Sendable { case open, confirm, wait }
  public enum MembersState: String, Sendable { case loading, ready, error }
  public typealias Member = GroupMember                                            // 03: did, joined: Bool? (nil = not known), owner,
                                                                                   // handle?, name?, roles ([] for an app-made group)
  public struct GroupRow: Sendable, Hashable, Identifiable {                         // §1.17's row
    public var uri: String; public var kind: GroupKind; public var authority: String; public var skey: String
    public var mine: Bool; public var joined: Bool; public var name: String
    public var hosted: HostedPart?                                                   // nil for kind .own
    public var id: String { uri }
  }
  public struct Visit: Sendable, Hashable { public enum Status: String, Sendable { case loading, invitee, ready, refused, error }
    public var status: Status; public var refused: SpaceRefusal? }
  public private(set) var status: Status = .idle
  public private(set) var supported = false
  public private(set) var reason: Reason? = nil
  public private(set) var capabilities = BFFCapabilities()              // NO_CAPS (03 §3.4: all false, no hosts)
  public private(set) var personal: String? = nil
  public private(set) var groups: [GroupRow] = []
  public private(set) var membersBySpace: [String: [Member]] = [:]
  public private(set) var membersStateBySpace: [String: MembersState] = [:]
  public private(set) var membersPartialBySpace: Set<String> = []
  public private(set) var labelsBySpace: [String: String] = [:]
  public private(set) var refusedBySpace: [String: SpaceRefusal] = [:]
  public private(set) var spaceReads: [String: String] = [:]                        // "open" or a refusal's raw value
  public private(set) var ownListing: OwnListing = .idle
  public struct HostedState: Sendable, Hashable { public var status: HostedStatus; public var truncated: Bool }
  public private(set) var hosted = HostedState(status: .off, truncated: false)
  public private(set) var lookup = false
  public private(set) var visits: [String: Visit] = [:]
  public private(set) var dataEpoch = 0
  public private(set) var cleared: [String: Date] = [:]
  public private(set) var clearing: [String: Date] = [:]
  public private(set) var opened: Set<String> = []
  public private(set) var busy = false
  public private(set) var error: String? = nil
  public private(set) var errorStatus: Int? = nil

  public init(services: any SpaceStoreServices, kv: any KeyValueStore, sync: SyncStatus, toasts: ToastCenter, ids: any IDSource, clock: any StoreClock)
  public var allSpaceUris: [String] { get }
  public var gateInput: SpaceGateInput { get }                                      // 00 §5: what 06's SpacesView.spaceGate reads (06 owns its fields)
  public func onChange(_ fn: @escaping @MainActor () -> Void)                       // subscribeSpaces (TrackerStore registers once)
  public func initialize(did: String) async
  public func reset(forgetCache: Bool = false)
  public func hold(until answered: Task<Bool, Never>)                               // holdSpacesUntil
  @discardableResult public func refresh(force: Bool = false) async -> (answered: Bool, listed: Bool)
  public func noteRead(_ space: String, refused: SpaceRefusal?)                     // noteSpaceRead
  public func noteWrite(_ space: String)                                            // noteSpaceWrite
  public func typeCovered(_ type: String?) -> Bool                                  // spaceTypeCovered
  public func groupRow(for uri: String) -> GroupRow?
  public func closedCode(_ uri: String) -> SpaceRefusal?                            // isSpaceClosed
  public func heldCode(_ uri: String) -> String?                                    // spaceHeldCode (closed code, or "scope" / "unsupported")
  public func writeState(_ uri: String) -> WriteState                               // spaceWriteState
  public func confirm(_ uri: String) async -> String?                               // confirmSpace: "open", a code, nil = no answer
  public var writableGroups: [GroupRow] { get }
  /// groupOfferWhy: what beyond its own row keeps a group out of writableGroups, for 06's
  /// Groups.newTrackerGroupWords: the gate (SpacesView.spaceGate over gateInput) and whether
  /// this sign-in covers its space type. The store's refusal, the join sheet and Duplicate ask it.
  public func groupOfferWhy(_ uri: String) -> (gate: SpaceGate, covered: Bool)
  @discardableResult public func refreshHosted(force: Bool = false) async -> HostedState
  @discardableResult public func refreshHostedGroup(_ uri: String) async -> HostedGroupPart?   // mergeHostedView's part, roster left out
  public func setHostedLookup(_ on: Bool) async                                     // lookUpHostedGroups = setHostedLookup(true)
  public func addAppToGroup(_ groupDid: String) async -> AddAppResult               // { ok, uri?, stuck, refused?, offline }
  public func ensurePersonalSpace() async -> String?
  public func createGroupSteps(name: String, description: String?, members: [String], resume: GroupStepsResult?) async -> GroupStepsResult
  public func nameGroup(_ space: String, name: String, description: String?) async -> Bool
  public func loadLabel(_ space: String) async -> String?
  @discardableResult public func loadMembers(_ space: String) async -> [Member]
  public func addMember(_ space: String, did: String) async -> Bool
  public func removeMember(_ space: String, did: String) async -> Bool
  public func deleteGroup(_ space: String) async -> Bool
  public func deleteMyData(_ space: String) async -> Bool
  public func joinGroup(_ space: String) async -> (ok: Bool, offline: Bool)
  public func linkState(_ uri: String) -> LinkState                                 // spaceLinkState
  public func confirmLink(_ uri: String)                                            // confirmSpaceLink
  public func linkConfirmed(_ uri: String) -> Bool                                  // groupConfirmed
  public func whenKnown(timeout: Duration = .seconds(10)) async -> Bool             // whenSpacesKnown
  @discardableResult public func openGroup(_ uri: String) async -> Visit?
  public func visit(_ uri: String) -> Visit?
}
public struct HostedPart: Sendable, Hashable {                                      // a hosted row's own fields (spaceStore#hostedRow)
  public var did: String; public var handle: String?; public var url: String?; public var host: String?
  public var canAdd: Bool; public var added: Bool; public var stuck: Bool
  public var isPrivate: Bool; public var isOpen: Bool                               // JS `private`, `open` (00 §5)
  public var access: HostedAccess?; public var memberCount: Int?; public var deactivated: Bool; public var vouched: Bool?
  public var known: Bool                                                            // the host has answered for it (detail == .ready)
  public var hostRefused: String?                                                   // the host's refusal code (h.refused, spaceStore.js:298, as unknown-host); nil when none, as 06's GroupRowView
}
// The cache (`hostedByDid`, kv) keeps 03's HostedGroupPart per group DID, with its `listed` and `detail`;
// hostedRow builds HostedPart from that part, `stuck` and this session's word. 06's GroupRowView (the flattened
// row its words read, 06 §3.8) is built from a GroupRow and its `hosted`; the store doesn't vend it (00 §4.1).
```

`SpaceStoreServices` is a new protocol (iOS-only shape over 03's
`SpaceService` and `BFFClient`, implemented by 03's
`LiveSpaceStoreServices`): it lets the spaces store be tested with a fake,
as `StoreServices` does for the tracker store, and names exactly the calls
of §2.23. Its value types are 03's: `SpaceProbe` with `SpaceProbeReason`
(the five capability reasons; 03 owns the probe's caching), `GroupMember`,
`GroupMembersRead`, `HostedGroupPart`, `HostedGroupsRead`. `HostedPart` is
the store's own: the hosted fields of a group row, which the cache's
`HostedGroupPart` doesn't carry (`stuck`, `known`, `hostRefused`). The tracker store reads the
spaces store directly (`closedCode`, `heldCode`, `writeState`,
`typeCovered`, `confirm`, `noteWrite`, `noteRead`, `allSpaceUris`,
`cleared`, `clearing`, `capabilities`, `dataEpoch`), never through services.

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
  once a minute (useBoot). `.inactive` and `.background` → `store.persistNow()`
  (the web's `pagehide` and hidden); the `to.atpota.tracker.refresh` task
  flushes the outbox (00 C-44; an iOS addition).
- **Boot** (`useBoot`): once a session (DID) is known: `store.initialize(did:
  handle:)`, `notifications.initialize(did:)`, `spaces.initialize(did:)` (not
  awaited). A session is known only from the BFF's `/oauth/session` or from
  the completion of the authentication session the app itself started (03
  §2.2, §2.5), never from session or DID parameters in a URL the app was
  opened with. Signed out the store is never initialized: a visitor's public
  page (I-3) reads the owner's PDS and the AppView through services, and every
  store mutation refuses (§1.3 "No account").
- **Early sign-in** (`hooks/useAuth.js#signInEarly`): a device signed in
  before (a saved session and the profile it last confirmed, online, not a
  sign-in coming back) is taken as signed in at once, on that profile and its
  capabilities, so the app and its snapshot paint while `/oauth/session`
  answers. Before `initialize`, the glue calls `store.holdLoads(until:)` with
  that answer (which also holds the spaces store): nothing is read or written
  until it says yes; a no signs out and resets both stores. 03 owns the
  session side; the store side is only the hold, which `StoreSignOut` (00
  C-47) serves to `AuthSession`: `holdLoadsUntilAnswered()` and
  `resetAfterEarlySignIn()` (`reset()` of both stores, caches kept).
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
3. **Outbox**: `OutboxOp` (+ `clocks`, `seenUp`), `OutboxLog`, `Outbox` + tests
   (coalescing, deleteIf, ordering, replay, torn line, compaction, the memory
   fallback, `discardSpace`).
4. **Snapshot**: `StoreSnapshot` (+ `trimmedBefore`, `cutScopes`, `held`),
   `SnapshotCache` (the 400 ms timer, `persistNow`, the horizon loop) +
   decode the fixture snapshot.
5. **Pure store logic** with the vectors in §5: `Retryable`, `LeakRule`
   (+ `leakWords`), `LoadJournal`, `LocalOverlay`, `ClockResolution`,
   `TimerPlan`, `MilestoneOps`, `CheckinSetupNormalize`, `GameScoring` (needs
   analytics/cricket utils), `ConnectionDiff`, `SpaceMerge`, `HeldMarks`,
   `SnapshotTrim`, `checkinFlowMerge`.
6. **TrackerStore core**: state, `initialize`/`reset` (+ the launch overlay),
   `persist`, `enqueue*`, `flush`/drain (two lanes, retries, the dropped-write
   toast, refused writes), `load` (the head gate; spaces stubbed as
   "unsupported"; the retry from `.error`), `refresh`, connectivity,
   foreground resync, the boot hold, the no-account guard. Integration tests
   with a fake `StoreServices`.
7. **Entry actions**: number + counter, list, dataset, time + clock (+ conflict
   resolution), game, restore/visibility.
8. **Trackers, projects, folders, challenges, social, dashboards**.
9. **Singletons**: `confirmSingleton`, preferences, quick log (needs
   `utils/quicklog`), profile, progress, referral, onboarding seed.
10. **Check-in setup and occurrences**, incl. the drain's occurrence merge.
11. **SpaceStore** (+ `SpaceStoreServices` and its fake) + `mergeSpaceData`,
    held marks, held ops and the space lane, closed groups, Delete what I
    wrote, device-local clocks, leak backstops.
12. **Connections** (needs `utils/connection.deriveEntries`, `datedByKey`,
    `partialReadFloor`, connectionService) and **auto-share** (needs metrics,
    goals, shareLog, shareText, `shareTriggers.triggerFor`, postService; the
    posts kept for later).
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
| C | nil | `null` | none | same | `{ running: null, dropSingleton: null }` |
| D | nil | rec(READ, 09:00, category "Deep") | none | same | `{ running: READ@09:00 category "Deep" note null, dropSingleton: null }` |
| E | nil | rec(READ, 11:00) | put(RUN, 10:00) queued | same | running RUN@10:00 |
| F | nil | rec(READ, 11:00) | delete (ts 10:30) queued | same | running null |
| G | nil | rec(READ, 11:00) | put(RUN, 10:00) flushed | same | running READ@11:00 (newer other clock) |
| H | nil | rec(READ, 09:00) | put(RUN, 10:00) flushed | same | running RUN@10:00 |
| I | nil | rec(READ, 11:00) | delete ts 10:30 flushed | same | running READ@11:00 |
| J | nil | rec(READ, 10:00) | delete ts 10:30 flushed | same | running null |
| K | nil | rec(SP, 09:00) | none | same | running SP@09:00, `dropSingleton: SP@09:00` (leaked: the clock the public record holds) |
| L | SP@10:00 | `null` | none | same | running SP@10:00, `dropSingleton: null` |
| M | SP@10:00 | rec(READ, 11:00) | none | same | running READ@11:00, `handoff { running: SP@10:00, endedAt: 11:00 }`, `dropSingleton: null` |
| N | SP@10:00 | rec(READ, 09:00) | none | same | running SP@10:00, `handoff { running: READ@09:00, endedAt: 10:00 }`, `dropSingleton: READ@09:00` |
| O | SP@10:00 | rec(SP, 10:00) | none | same | running SP@10:00, `dropSingleton: SP@10:00` (the leaked copy) |

Cases E to J leave `dropSingleton` null. `dropSingleton` is a clock value
(`RunningClock?`), and `settleClock` passes it to `enqueueTimerDelete`, so the
queued delete's `clocks` names it.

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
| `inferSpace(comment, { subject: <record in hosted group H> })` | H (`at://did:plc:grp/space/to.atpota.tracker.hostedGroup/self`) |
| `inferSpace(membership, { tracker: <record in group g> })` | the group space (the group type declares `membership`; the store never writes one) |
| `inferSpace(membership, { tracker: <record in H> })` | nil |
| `leakWords('widget', SP)` (the store's did `ME`) | `Trackers in your private space can’t be added to a dashboard yet.` |
| `leakWords('widget', <record in did:plc:other's personal space>)` | `Trackers in a private space can’t be added to a dashboard yet.` |
| `leakWords('widget', <record in group g>)` | `Trackers in a private group can’t be added to a dashboard yet.` |
| `leakWords('widget', <record in H>)` | `Trackers in a group can’t be added to a dashboard yet.` |
| `leakWords('folder', [SP, <record in g>])` | `A tracker in your private space or a private group can only be in a folder in the same space or group.` |
| `leakWords('folder', [SP, <record in H>])` | `A tracker in your private space or a group can only be in a folder in the same space or group.` |
| `leakWords('folder', [<record in g>, <record in H>])` | `A tracker in a group can only be in a folder in the same group.` |
| `leakWords('drained', [<g uri>])` | `A change that would have made something in a private group public wasn’t saved.` |
| `leakWords('drained', [])` | `A change that would have made something in a private space public wasn’t saved.` |
| `leakWords('challenge')` | `Only a tracker kept in the same place as the challenge can join it.` |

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

### 5.13 SpaceStore (`check-spaces.mjs`, "the store against a fake agent and group host", "the space store: uncovered types, Delete what I wrote, members read in part, links into a group")

A fake `SpaceStoreServices` over a fake PDS (`listSpaces` refusing an
unfiltered call; `createSpace` returning `at://<ME>/space/<type>/<skey>`;
`putMember` failing for a named DID) and a fake group host (groups
`did:plc:grpa` added and private, 7 members, handle `grpa.opensocial.fyi`;
`grpb` not added, you may add; `grpc` open to anyone). Capabilities with all
three space types.

- After `initialize`: `supported == true`. The listings are, in order: the
  probe (`personal`, `did` = ME), then `personal` (ME), `group`,
  `hostedGroup`; every one carries a `spaceType`. `allSpaceUris` = `[personal,
  the listed app-made group, the listed hosted space]`.
- With a hosted space listed and the lookup off, only `getGroup` for that one
  group is asked; its row is `joined: true, added: true`, hosted `ready`.
- `createGroupSteps(name "Crew", members [a, b])`: `createSpace` with the
  group type and `{ $type: com.atproto.memberspace.policy, publishMembers:
  true }`, then the name (a folder), then `member a`, `member b`, in that
  order. With b failing → `failed == "members"`, `pending == [b]`, `named ==
  true`; the group IS listed with its label `Crew`. Carry on with that result
  as `resume` → `failed == nil`, same uri; the fake holds exactly `[a, b]`
  (you are never added).
- `refresh()` → `(answered: true, listed: true)`; with the group listing
  failing → `(answered: true, listed: false)` and the lists kept.
- `joinGroup(invited)` offline → `ok == false`, nothing written; online →
  `ok == true`, one write `{ space: invited, collection: membership, rkey:
  "self", repo: ME, $type: membership }`, and the group is listed.
- A read refused `not-member` → `refusedBySpace` notes it, `closedCode ==
  .notMember`, the group is not among `writableGroups`; a later read that
  comes back clears it. Another app's space type is never read.
- The lookup on: one `getActorGroups`, three `getGroup`. Rows: grpa `added,
  private, !open, handle grpa.opensocial.fyi, memberCount 7, joined`; grpb
  `!added, canAdd, !joined`; grpc `open, !private`. `labelsBySpace[grpa]` =
  `Group a`.
- `writableGroups` holds your groups (made or joined) and grpa; not grpb (not
  added) and not grpc (open to anyone). Host-only rows never join
  `allSpaceUris` (only grpa's listed space is there).
- `addAppToGroup` answered `stuck` → `(ok: false, stuck: true)`, the row
  `stuck, !added`; `forbidden` → `refused: forbidden`, `canAdd == false`, a
  toast `An admin of the group can add [App name].`.
- The host down → `hosted.status == .error`, and grpa's space is still in
  `allSpaceUris`. The lookup off → only grpa's row stays. A lookup the host
  answered in part keeps grpa, grpb and grpc.
- `openGroup(<grpv's hosted space>)` → visit `ready`; its row `kind hosted,
  handle grpv.opensocial.fyi, !added, !joined, host opensocial.fyi`, one
  `getGroup`; a later lookup keeps it.
- A space a write named while a listing was out stays among yours.
- `closedCode`, `heldCode`, `writeState` (D1): a read refused `deleted` →
  `(deleted, deleted, .closed)`; refused `scope` → `(nil, "scope", .held)`;
  a read that came back → `(nil, nil, .open)`; a joined group never read
  this session → `(nil, nil, .unread)`; your private space and a group you
  made → `.open`. A hosted group that lists you (`vouched`) but refused the
  read → `.closedToMembers`. A host answering `deactivated` alone → the row
  keeps `Group a` / `grpa.opensocial.fyi`, `deactivated`, closed; the cache
  keeps the names.
- Cold launch from a cache whose refusal was `deleted` → `(deleted, deleted,
  .closed)` at once; this session's read saying it again keeps it; a read this
  session that comes back open → `(nil, nil, .open)`.
- `ownListing`: `.ready` after `initialize`; a refresh whose group listing
  fails, from a fresh store → `.error`; then a whole one → `.ready`, and a
  later failing one leaves it `.ready`; `reset()` → `.idle`.
- Before any account: `typeCovered` true for all three types.
- `loadGroupMembers` (`check-spaces.mjs` "who is in a group"): the owner sees
  `[owner (joined), joined (joined), added (joined false), did:web:localhost%3A2583
  (joined, from rkey did:web:localhost:2583)]`; a member sees only the joined
  ones; a member record in someone else's repo is ignored. A writer list cut
  short (`writersTruncated`) → a person past the cut reads `joined == nil`
  (not "hasn't joined"), and the read is partial (wave 6b item E1, landed in
  1781e0f, `spaceService.js:411`).
- The fifth group: a sign-in that doesn't cover hosted groups keeps the
  hosted space last listed (`allSpaceUris` still has it, `ownListing`
  `.ready`) and reads nothing from it. `deleteMyData` → true, `cleared[space]`
  set once the clear came back, one `clearRecords` for (space, ME); a failing
  clear → false and no `cleared`; `clearing[space]` is set while the clear is
  out and gone once it came back or failed. A members read in part →
  `.ready`, `membersPartialBySpace` has it, the people found are listed; a
  whole read clears it. Three `loadMembers` at once → one read, all three get
  the same list; a later call reads again. Links: `.wait` before the store
  knows the account's groups (a read asked then waits, and goes once the group
  is listed); `.open` for your private space, a group you made and a listed
  one, `.confirm` for another group; a challenge link reads nothing before
  `confirmLink`, then `.open` and it reads; `reset()` forgets it (`.wait`).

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
3. **503** on a public put → op kept, the rest of the public lane not
   attempted this pass (space ops still go), a retry scheduled on the public
   wait (5 s, then 10 s …); `sync.syncing == false` at the end. A transport
   error (no status) → the whole pass stops, nothing else attempted.
4. **Session 401** (`FRONTEND_SESSION_INVALID`) → op kept.
5. **Leak backstop**: a public put whose record contains `SP` anywhere → never
   sent, dropped, toast `A change that would have made something in a private
   space public wasn’t saved.` (a group's URI: `… in a private group …`),
   load triggered. In a pass that also drops a put for a 400, the
   dropped-write toast comes first, then the leak toast, then the load; the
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

### 5.18b Store hardening and spaces (`scripts/check-store.mjs`, 278 checks)

`check-store.mjs` runs the real store and outbox against a fake PDS, fake
IndexedDB and fake spaces store (`TZ=Europe/London`); its groups are this
section's vectors, by name. The ones a single process can't reach on iOS
(two tabs) are marked web only; port the rest as `TrackerStore` integration
tests over `FakeStoreServices` and `MemoryOutboxLog`.

| Group | What the Swift test asserts |
|---|---|
| conn-1 | a forward sync whose read the page cap cut deletes no auto day on or before `partialReadFloor`; the forward read stops near `connectedAt` (≤ 6 pages); a window read whole is reconciled whole; a distinct count over a cut read writes nothing, notes `uncounted` (never in the snapshot); a sync that counted leaves no note |
| conn-2 | deleting a connected tracker while its history comes in: the tracker stays deleted and no entry of it is left, here or on the PDS |
| conn-4 | a capped read whose day comes from another field (`dateField` not the usual one) rewrites and deletes nothing, forward or back; note `undated`; backfill toast `There are too many records to read them all, so nothing was brought in.` |
| clock-1 | every timer op carries `clocks`; a delete when the singleton holds a clock not in them writes nothing and shows that clock; a put over a clock not in them commits the earlier as a session ending where the later began |
| clock-2 | web only: two tabs offline never lose a queued clock without a session |
| clock-3 | a clock this device replaces on a tracker it hasn't loaded waits (`TIMER_TRACKER_UNLOADED`), then commits once a load brings the tracker; after a partial load or 60 s, from the clock's fields (`visibility: "unlisted"`) |
| clock-4 | a category change on a clock another device stopped (`seenUp`, the singleton empty) writes nothing, shows it stopped, toasts `This clock was stopped on another device.` |
| clock-5 | web only: another tab's queued stop isn't undone by a category change here |
| clock-6 | an Undo while this device's stop is on its way puts the clock back (no `seenUp`) |
| clock-7, clock-8 | a public tracker missing after its own collection's public listing read whole is gone (its waiting session is dropped), whatever a space read or another public listing did |
| idb-1 | the outbox log failing: loads land, writes go out, `isDurable == false`, the not-durable toast once |
| snap-1, persist-1 | 30 changes write the snapshot at most twice; a big account's snapshot is ≤ 2 500 000 and carries `trimmedBefore` and the latest change; an offline launch over an older snapshot shows what is queued (5) and the next tap queues 6; past the budget no stale snapshot is left; a space clock is in the snapshot the moment it starts and gone the moment it stops |
| load-1 | a resync with the head unmoved reads nothing of the public repo and is still a whole load (`loadedAt` moves); another device's write, a write here, or a refused write here makes it read again (the refused value is put back by a real read) |
| load-2 | the head unmoved: no connected source is paged; after a write it is |
| outbox-1 | web only (two tabs): an older edit never overwrites a newer one |
| outbox-2 | a delete cascade reads the outbox a bounded number of times (one batch) |
| outbox-3, retry-2 | a write failing for now is tried again on its own (5 s); a public write's retry runs on the public wait, not the space lane's grown one |
| share-1, share-2 | a post fires on the trigger in effect; an offline milestone post waits (`tracker-share-pending-<did>`), then posts once after a load, and latches only then |
| lex-3 | a reply's text and a participant's name are cut to their lexicon limits |
| derive-1 | the clock and the conflicts are observed on their own (iOS: assigning an equal `timerConflicts` doesn't happen, `conflictsOf`) |
| held (sign-in) | a sign-in without the space grant keeps this device's space records, each marked `held` |
| boot-1 | the snapshot paints before the session's answer; nothing is read or written until it says yes; a no resets |
| closed-1 | a listed group nothing has read this session is offered; a tap before the read stays queued, unsent; the read says `deleted` → still nothing sent, the op held, the tracker `held: "deleted"`, not offered; a new write refused `CLOSED_REFUSAL`, nothing queued, one toast `This group was deleted. That change wasn’t saved.`; an open group's write goes; a read that comes back open lets the held change go |
| trim-1 | on a day before the cut: a step, a set, an edit and a clear → `.dayNotLoaded`, toast `That day hasn’t loaded yet. Try again in a moment.`; today's step goes; a snapshot written before the load still carries `trimmedBefore`; a tracker deleted then is remembered and its older entries deleted after the load |
| trim-2, trim-3 | a space tracker the cut snapshot kept no entries of is still under the cut; a sweep inherited by the next launch waits for a whole read of its space |
| proxy-1 | a call that never answers times out (`TIMEOUT`) and its write stays queued |
| slice-1 | `loadSettled` changes only when a load settles |
| entry-1 | a strongRef entry is filed under its `uri` with `tracker` the string (01 §6.15) |
| wait-1, wait-2 | a read refused with an unknown code: the write waits, with no read loop; a read that keeps failing for now is asked again on a growing wait |
| held-1, held-2, held-3 | the held words by reason (`heldWords`): a closed group isn't told to sign in again; a hold for a read refused for the host goes once a later read comes back; only `not-granted`/`scope` say sign in again |
| listing-1 | `ownListing` stays `.ready` though an older refresh fails after a whole one |
| spacefail-1 | a space host failing for now, load after load, never drops your private records; they carry `held: "unreachable"`; `loadedAt` doesn't move |
| spacecut-1 | a cut listing keeps what the store held and cuts its days; a refusal for good keeps them too |
| clear-1, clear-2, clear-3 | after Delete what I wrote nothing queued for that group goes out, and its records leave the store; a load that read the queue or the group before the clear lays nothing back; a put on its way, answered or lost, is deleted again |
| coldmark-1 | a cold launch keeps a closed group's mark, drops this-session-only marks, and agrees with the spaces store |
| space-ahead-1 | a group the space set gains while a load ahead is thrown away still reaches the store |
| closedhold-1 | a group refusing your own records for good keeps them, locked with its closed code, until it leaves your list |
| uncovered-1 | a group this sign-in doesn't cover is never asked for your records; they stay, held `not-granted`; a sign-in that covers it reads them |
| closedask-1 | a refusal that named no code is asked of the backend again on a later load, once a load |
| closedcode-1 | a listing that names its closed code (`SpaceDeleted`) marks the group with it, asking the backend nothing |
| spacewords-1 | the store's refusals call a group a group and a space a space (`leakWords` by place, §1.1): a like, a reply, a chart, a folder and a check-in on a tracker in a group this app made say `a private group` (`Trackers in a private group can’t be added to a dashboard yet.`), in an Open Social group `a group`, in your own space `your private space` |
| spacewords-2 | a link refusal is worded by the project's own place: a project in a group says `A project can only link to a private tracker kept in the same group.` whatever it tried to link, one in your own space `… in the same space.` |
| newgroup-1 | `writableGroups` offers a group host's private group only; a new tracker, a Duplicate and a challenge's clone into one opened to anyone, one that hasn't added the app or one whose row isn't known resolve `nil` with `newTrackerGroupWords`' toast (`This group is open to anyone, so a new tracker can’t go in it.`, …) and nothing new shows there |
| spaces-behind-1 | after a whole load, a group the space set gains is merged by a slow load: meanwhile `status` is `ready` with the old `loadedAt` and `spacesBehind` `'wait'`; `ownRecordsState(…, { spaces: true })` is `wait` (never "No challenges yet"), `known` without `spaces`, `offline` offline; once the load lands, `known` with the group's challenge in the store; a merge load that fails with no load left → `'failed'`, and Try again (`refresh`) brings `known`; signed out, nothing behind (final sweep S6) |
| spaces-behind-2 | after a whole load, a group the space set gains whose listings fail for now (502): the merge load lands without its challenge, `listsUnsure` keeps `spacesBehind`, and with no load left it is `'failed'`, so `ownRecordsState(…, { spaces: true })` is `failed` (never "No challenges yet", never Join again on a challenge you joined there), `known` without `spaces`; a `refresh` that reads the group brings `known` with its challenge; a new group refused for good (`SpaceNotFound`) leaves it `known` (final sweep verify, S6) |
| copy | no store string contains an em dash |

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
3. **Overlay on cold start**: settled. 00 C-43 chose it, and the web now does
   the same (`layQueueOverSnapshot`, §1.3).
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
6. **Background drain**: 00 C-44 adds the `to.atpota.tracker.refresh` task. The
   in-process retry backoff is the web's own now (per lane, 5 s doubling to
   5 min, §2.4), so the port has it; C-44's "no timer-based retry loop beyond
   the JS triggers" should say the JS triggers include it.
7. **Notification `markAllRead` with an unparsable date**: port the NaN
   behaviour or skip such items?
8. **Keyboard shortcuts flag** on iOS: keep it (hardware keyboards,
   `UIKeyCommand`) or drop?
9. **Push reminders**: the web drops a push subscription on sign-out; on iOS the
   equivalent is removing pending local notifications (and any APNs token on
   the backend). Which does the reminders spec own?
10. **The not-durable toast on iOS** (§3.5): the web's words name a browser;
    the port proposes "[App name] can’t keep changes on this device right now.
    Keep it open until they’ve synced." Owner to confirm.
11. **The web-only cross-tab rules** (the drain and share Web Locks, the
    journal's `stored`/`complete`, another tab's queued clock or stop) are left
    out on iOS because the app is the outbox's only writer (00 C-16). If a
    second writer ever appears (an intent running outside the app, a Share
    extension that logs), they come back.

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
`buildSpaceRecordUri`; that form follows the spaces rework. (Done in pass 2,
below; the URI form is unchanged on the alpha.)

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

### 2026-11-01: pass 2, spaces on the October 29 alpha and the store hardening

Re-read on this branch (cd47124), in full: `src/state/trackerStore.js`
(through `git diff efc5032 HEAD`, every hunk, then the current file for the
guard orders and call sites), `outbox.js`, `syncStore.js`, `spaceStore.js`;
and the parts the store depends on: `services/spaceService.js`
(`loadSpaceBundle`, `listSpaceRecords`, `spaceReadClosedCode`,
`spaceReadFailureKind`, `probeSupport`, `listSpaces`, `loadGroupMembers`,
`hostedPartFrom`, `loadHostedGroups`, `addAppToGroup`, `loadSpaceLabel`,
`writeSpaceDescriptor`), `services/connectionService.js#listForeignRecords`,
`services/trackerService.js#entryForStore`, `utils/connection.js`
(`datedByKey`, `partialReadFloor`, `startOfLocalDay`), `utils/spacesCreate.js`,
`utils/spacesView.js#groupRefusedWords`/`#addAppRefusedWords`,
`constants/spaces.js`, `oauth-client-backend.js`'s timeouts, `hooks/useAuth.js`
(`signInEarly`) and `app/effects/useBoot.js`. Wave 6b was in flight: its
`trackerStore.js` change (E2, the leak toasts worded by place) and its
`spaceService.js` change (E1, `joined: null` past a cut writer list) were read
from the working tree and are described as they stand there.
`node scripts/check-store.mjs` ran here: 227 passed, 0 failed (§5.18b cites
its groups). No Swift was compiled.

Changed:

1. Scope table, §0 (points 2, 4, 5, 7, 11 to 13), the one-process note: the
   bounded, delayed snapshot and the launch overlay; the two-lane drain,
   holds, the closed groups, per-lane retries, the singleton read-compare;
   the head gate; the boot hold; which web rules exist only for two tabs.
2. §1.1 private state and constants (snapshot, cut scopes, orphans, head
   gate, held ops, retries, clears, the timer waits, pending shares);
   `CLOSED_REFUSAL`; `LEAK_REFUSED` worded by place (E2); `membership` in the
   registry.
3. §1.2 `connectionNotes`, `held` on rows; §1.3 `initTrackers` (cut scopes,
   `trimmedBefore`, orphans, `markHeld`, `layQueueOverSnapshot`),
   `resetTrackers`, the listeners, `resync` (`holdSpaceMerge`), `flush` (the
   Web Lock), `holdLoadsUntil`, `enqueue*` (`repoMoved`, `journalStored`,
   `sayIfNotDurable`, the closed backstop, `noteSpaceWrite`, `enqueueOps`),
   `persist`/`flushPersist`/`persistNow`/`writeSnapshot`.
4. §1.4 and §2.6: `journalStored`, `localWritesFor`'s `clearedOver` and the
   cross-tab rule, the overlay keeping `held`, `conflictsOf`,
   `commitClockAt`/`commitClockFromFields`, the space-merge helpers.
5. §1.5, §1.8 to §1.12, §2.15 to §2.17: the closed-group refusals and their
   exact guard order per writer, the unread-day refusal, the deleted-tracker
   guard on `updateTracker`, the clamps on a participant's name and a
   comment's text, the orphan sweep.
6. §1.6, §2.11: the forward read's `stopBefore`, the `uncounted` and
   `undated` notes, `partialReadFloor`, three syncs at a time, the head skip,
   the closed-group silence, the backfill toasts.
7. §1.7, §2.12: the trigger in effect, latches when sent, posts kept for later.
8. §1.9, §2.8, §5.6: timer ops with `clocks` and `seenUp`, `timerPlan`, the
   unloaded-tracker wait, `trackerReadWhole`, `timerFlushed`;
   `dropSingleton` is a clock now.
9. §1.17: the outbox (memory fallback, open timeout, `discardSpace`,
   `complete`), `syncStore` (`held`, `heldClosed`, `heldWhy`, `heldWords`
   verbatim), the spaces store rewritten for the alpha (state, the group row,
   every export).
10. §2.3, §2.4: the op fields, the drain rewritten (lanes, re-read, holds,
    waits, clears, the timer plan, retries), the retryable notes.
11. §2.5: `load()` rewritten (the boot hold, the head gate, early bundles,
    `dropClearedSince`, marks, cut scopes, the sweep, the clean rev, pending
    shares, timer waits), the snapshot loop.
12. §2.9 days the store hasn't read; §2.10 rewritten (closed groups and their
    exceptions, `mergeSpaceData`'s rules, held marks, Delete what I wrote,
    the spaces observer); §2.21 the new toasts; §2.22 the device keys; §2.23
    rewritten (the spaces store's rules); §2.25 quirks 8, 17 to 20.
13. §3: files (`TrackerStore+Spaces`, `HeldMarks`, `SnapshotTrim`,
    `TimerPlan`), types (`ConnectionNote`, `ClockRef`, `OkResult.refusal`
    with `.closedGroup` and `.dayNotLoaded`), `StoreServices` (`repoPds`,
    `latestCommitRev`, `listForeignRecords`' `stopBefore`/`oldest`,
    `SpaceBundle`'s `failedWhy`/`failedCode`/`truncated`), the API
    (`connectionNotes`, `loadSettled`, `holdLoads`, `forgetSpaceRecords`,
    the update calls returning `OkResult`), the outbox's fallback and words,
    persistence (budget, timer, `persistNow` triggers, new keys), concurrency,
    `SyncStatus`'s held counts, `SpaceStore` and `SpaceStoreServices`, the
    early sign-in glue.
14. §4 port order; §5.7, §5.13 rewritten, §5.18 #3 and #5, §5.18b new;
    §6 Q3 settled, Q6 reworded, Q10 and Q11 new.

### 2026-11-01: final cross-check against 00, 01 and 03, and the last code round

Against `ce418d1` and the last code round's working tree (wave 6e, since
committed as `a1a2ca3`; the `trackerStore.js` line numbers below are
`a1a2ca3`'s), which changed `trackerStore.js` in two places this file
quotes. Changed:

1. §1.1 `privatePlace` and the leak words: places now come from
   `utils/groups.js#placesWords` with the store's DID ("your private space",
   "a private space" for someone else's, "a private group" for one this app
   made, "a group" for an Open Social group), and the examples, §1.14's
   check-in row, §2.21's rows, §5.7's vectors (recomputed in node over
   `groups.js` and `spaceUri.js`) and §5.18b's `spacewords-1` follow them.
   The `milestone` refusal words by the project's own place
   (`refuseLink`, `trackerStore.js:4186`), as `spacewords-2` asserts.
2. `refuseUnofferedGroup` (`trackerStore.js:2594`): §1.5's row, §1.11,
   §2.15's `createTracker`, §2.16's clone, §2.21's toast
   (`newTrackerGroupWords`) and §5.18b's `newgroup-1`.
3. §3.2 and §3.3 point at 00 for what 00 now holds (`StoreRefusal`'s two
   cases, `StoreServices`' new members); `failedWhy` is
   `[String: SpaceReadFailureKind]` (03's name; `SpaceReadFailure` is the
   `/spaces/read` failure struct); `repoPds(did:)` throws when
   `describeRepo` fails, so the next load asks again, as `lookUpRepoPds`
   leaves `_repoPds` unknown then (`trackerStore.js:768`).
4. §3.4 gains `levelingRevisions` (iOS-only: 04 §2.14.5's cache key).
5. §3.8: `SpaceStoreServices` uses 03's value types (`SpaceProbe` with
   `SpaceProbeReason`, `GroupMember`, `GroupMembersRead`, `HostedGroupPart`,
   `HostedGroupsRead`), takes `probeSupport(capabilities:did:force:)`,
   `loadSpaceLabel(_:group:)` and `listenToReads(_:)` (`SpaceReadNotes`),
   and `createGroupSpace` answers `String?` as 03's does; `SpaceStore.Reason`
   and `.Member` alias 03's types; `HostedPart` keeps only a hosted row's own
   fields, with `isPrivate`/`isOpen` (00 §5). 03's `LiveSpaceStoreServices`
   implements it.
6. §3.9's early sign-in names `StoreSignOut` (00 C-47).
7. §5.18b: `check-store.mjs` now runs 261 checks, 261 passed (run here);
   wave 6b's E1 and E2 are described as landed (1781e0f).

### 2026-11-01: final sweep (working tree over `a1a2ca3`)

Against the final code sweep's working tree over `a1a2ca3` (S1 to S8, uncommitted when read on 2026-11-01; its line numbers are cited as that tree has them). Changed:

1. §1.2, §2.5's load, §2.10's `subscribeSpaces` handler and §3.4: the new
   `spacesBehind` (`'wait'` while a load merges a space set the last whole
   load didn't, `'failed'` once none is left to; never in the snapshot) and
   `ownSpaceRecordsState` (S6).
2. §1.5, §1.17's export table, §2.21 and §3.8: `spaceStore#groupOfferWhy`
   and `refuseUnofferedGroup`'s toast over it, with the four new lines (S3).
3. §3.8: `HostedPart.hostRefused` already was `String?`, as 06's
   `GroupRowView`; its comment now says what it carries.
4. §5.18b: `check-store.mjs` runs 278 checks, 278 passed (run here,
   `TZ=UTC`), with the new `spaces-behind-1` and `spaces-behind-2`.
5. §1.2, §2.5's load, §2.10's merge and §5.18b (the final sweep's
   verifier): `spacesBehind` clears only once the merge read every
   challenge and participation listing in the set, or had one refused for
   good (mergeSpaceData's `listsUnsure`); a group whose listing failed for
   now, or was cut short, keeps it waiting, then `'failed'`.
