// Shared, optimistic, OFFLINE-FIRST tracker store.
//
// Every mutation: (1) updates local state instantly, (2) persists a localStorage
// snapshot for instant cold paint, (3) enqueues a durable op in the IndexedDB
// outbox. A background flush drains the outbox to the PDS whenever we're online;
// offline changes simply wait in the outbox and sync on reconnect. We never roll
// back on transient/offline failures — only a permanent (4xx) write is dropped,
// after which we reload from the PDS to reconcile.
import { useEffect, useSyncExternalStore } from 'react'
import * as svc from '../services/trackerService.js'
import * as connSvc from '../services/connectionService.js'
import { hasConnection, datedByKey, deriveEntries, localDateOf, partialReadFloor, startOfLocalDay } from '../utils/connection.js'
import { generateRkey, deterministicEntryRkey, deterministicRkey } from '../utils/tid.js'
import { checkGuardrail } from '../utils/guardrails.js'
import { todayValueScaled, habitStreak, habitPeriod, habitTarget, targetCurrentScaled, meanScaled, goalReached, allTimeMaxScaled, streakMilestone } from '../utils/metrics.js'
import { substrateOf, usesDayRkey, usesTidRkey, isConnectable, goalOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { stepsInOrder } from '../utils/project.js'
import { dailyDurationTotals, dailyItemCounts, findSessionConflicts, gameSessionTotal, deriveGameResult } from '../utils/analytics.js'
import { cricketState, deriveCricketResult } from '../utils/cricket.js'
import { formatDuration } from '../utils/duration.js'
import { normalizeQuickLog, applyMode as qlApplyMode, modeFor as qlModeFor } from '../utils/quicklog.js'
import { fromStored, toStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { dismissToast, pushToast, toastShowing } from './toastStore.js'
import * as outbox from './outbox.js'
import * as shareStore from './shareStore.js'
import { openBskyCompose } from './uiStore.js'
import { sendComposedPost } from '../services/postService.js'
import { accountabilityPost } from '../utils/shareText.js'
import { logShareFigure } from '../utils/shareLog.js'
import { triggerFor } from '../utils/shareTriggers.js'
import { clampText as clampToLexicon } from '../utils/trackerDraft.js'
import { getPendingRef, clearPendingRef } from '../services/referralService.js'
import { spaceOfUri, parseSpaceUri, buildSpaceRecordUri, isSpaceUri, groupKindOf } from '../utils/spaceUri.js'
import { challengeProgressFor } from '../utils/challenge.js'
import * as spaceSvc from '../services/spaceService.js'
import { getSpaceState, allSpaceUris, subscribeSpaces, noteSpaceWrite, noteSpaceRead, isSpaceClosed, spaceHeldCode, spaceWriteState, confirmSpace, spaceTypeCovered, holdSpacesUntil, groupRowFor, groupOfferWhy, writableGroups } from './spaceStore.js'
import { groupRefusedWords } from '../utils/spacesView.js'
import { newTrackerGroupWords, placesWords } from '../utils/groups.js'
import { CLOSED_SPACE_CODES, spaceAcceptsCollection } from '../constants/spaces.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { resolveHandleToDid, extractPdsEndpoint } from '../utils/didResolver.js'
import { setSync, getSync } from './syncStore.js'
import { haptic } from '../utils/haptics.js'
import { initCheckinDevice, forgetCheckinDevice, forgetCheckinDeviceAccount, setLater } from './checkinDevice.js'
import { withoutDeviceFields } from '../utils/checkin.js'
import { mergeOccurrenceValues, sameOccurrence } from '../utils/checkinFlowMerge.js'

let agent = null
let did = null
let myHandle = null
let loadedFor = null
let _listenersAttached = false
// Bumped by resetTrackers (sign-out) and by binding a different account, so a
// load or drain still in flight for the previous one drops its result.
let sessionGen = 0

// `loadedAt` is when the last load() in this session came back with every read
// intact (ms), or null: never from the snapshot, so "loaded" always means the
// PDS answered this session. The first-run gate waits on it
// (utils/onboarding.js#needsOnboarding). `settledAt` is when the last load()
// in this session came back at all (complete, partial or failed), or null:
// the gate holds an empty snapshot on the loading screen until it is set
// (app/gate.js), so a partial or failed load can't hold it there forever.
// `retrying` is true while a load runs again after the first one failed
// (status 'error', which it keeps meanwhile: see load()). `refused` is the
// at:// URIs of trackers whose write the server turned down for good this
// session (see the outbox flush): a new array whenever it changes.
// `connectionNotes` is, per connected tracker's URI, what its last forward
// sync couldn't do ('uncounted': a distinct count over more records than one
// read takes, so nothing was counted), cleared by a sync that counted; never
// in the snapshot (useConnectionNote). `spacesBehind` is 'wait' once the
// spaces store names a set of spaces (your groups' first listing, a group
// joined or left) that no load applied since has merged, after a whole load
// came back (`loadedAt`): until a load folds it in with every challenge and
// participation listing read, the store's challenges and participations
// stand for the old set, so
// utils/ownRecords.js's `{ spaces }` answer waits. 'failed' once every load
// settled without merging it (Try again loads), else null. Never in the
// snapshot.
const INITIAL_STATE = { status: 'idle', trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [], follows: [], likes: [], blocks: [], dashboards: [], widgets: [], preferences: null, progress: null, referral: null, profile: null, runningTimer: null, timerConflicts: [], pendingReferrer: null, checkins: null, checkinRecords: [], loadedAt: null, settledAt: null, spacesBehind: null, error: null, retrying: false, refused: [], connectionNotes: {} }
let state = { ...INITIAL_STATE }
// The 'self' singletons whose value the PDS confirmed (a record, or null for
// absent): by a load this session, or by the one the snapshot was saved after.
// A merge-write rebuilds its record from the value the store holds, so over a
// null that is only "the read failed" or "never read on this device" it would
// replace the record on the PDS with one built from {}. Those writes read the
// record first, or refuse (confirmSingleton).
let known = new Set()
// Check-in occurrences as this device last saw them on the PDS (rkey → value),
// from a load with no local write pending for that rkey, or from a drain that
// wrote one. An occurrence's rkey is deterministic (D-2), so another device
// may have written the same record since: the drain reads the PDS copy and
// merges against this one (utils/checkinFlowMerge.js) instead of overwriting.
const _occSeen = new Map()
// Single-flight guard for stopping the clock (see stopClock): concurrent
// stop/switch/double-tap callers share one in-flight promise so a running
// session commits exactly once.
let stopping = null
// Monotonic counter bumped on every LOCAL running-clock change (start/stop/
// cancel/edit). load() captures it before its network reads and, if it changed by
// the time the reads resolve, treats the PDS snapshot as stale for the clock and
// keeps the local value — so an in-flight load can't clobber a clock the user
// just started (or stopped) while it was running.
let timerEpoch = 0
const bumpTimerEpoch = () => {
  timerEpoch++
}
const listeners = new Set()

// The double stops in `entriesByTracker`, as the array the store already
// holds when they are the same (useTimerConflicts then doesn't re-render).
function conflictsOf(entriesByTracker) {
  const next = findSessionConflicts(entriesByTracker)
  return JSON.stringify(next) === JSON.stringify(state.timerConflicts) ? state.timerConflicts : next
}

function set(patch) {
  state = { ...state, ...patch }
  listeners.forEach((l) => l())
}
// No account bound: signed out (initTrackers never ran, or sign-out reset
// it). Every mutation a page can reach asks this BEFORE its optimistic set():
// enqueue would drop the op (no DID), so the page would show a follow, a like,
// a reply or a log that never happened, under an at://null/… uri (P6.19, the
// public pages; their controls are gone too, this is the backstop). Each
// refuses with what its callers already take for a refusal.
const noAccount = () => !did
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
const nowIso = () => new Date().toISOString()
const isOnline = () => (typeof navigator === 'undefined' ? true : navigator.onLine)

// ---- cache ----
// Substrate-recut cutover: the cache key is bumped to `-v2`. Old snapshots
// reference retired kind NSIDs (habit/target/average/logbook), so we abandon them
// and repaint from the PDS (the `-v2` key starts empty until the first persist()).
const cacheKey = (d) => `tracker-cache-v2-${d}`
function readCache(d) {
  try {
    const s = localStorage.getItem(cacheKey(d))
    return s ? JSON.parse(s) : null
  } catch {
    return null
  }
}
// The snapshot is for an instant cold paint, never the record of what's
// queued (the outbox is, and initTrackers lays it over the snapshot). So it
// is written a moment after the changes stop rather than on every one, and
// at once when the page is hidden or closed. It is held to a size the
// browser keeps: an account too big for it keeps its newer days only
// (`trimmedBefore`, never read as a whole load: `loadedAt` comes only from
// a load), and when even that won't fit there is no snapshot, rather than
// an old one painted as if current.
const PERSIST_DELAY_MS = 400
const SNAPSHOT_BUDGET = 2500000 // characters, well inside every browser's quota
const SNAPSHOT_HORIZONS = [730, 365, 180, 90, 30] // days kept, as the snapshot is cut
let _persistTimer = null
let _snapHorizon = null // the days the last snapshot kept (null: all)
// A snapshot cut to fit painted the store (its `trimmedBefore`): the days
// before it aren't in the store until a load reads the entries again, so a
// write that builds on a day's value there (stepCounter, tapToggle,
// editDay, clearDay, a +add) would build on nothing and could write over
// what the PDS holds. `_trimmed` is that day and the scopes whose entries
// are still the snapshot's ('public', and each space the snapshot held
// entries in); each goes as a load reads its entries, and it is null once
// none is left. See refuseTrimmedDay and the orphan sweep (deleteTracker).
let _trimmed = null // { before: 'YYYY-MM-DD', scopes: Set<'public' | space uri> }
// A space whose entries the last load that read them listed only in part
// (the listing stopped at its page cap, spaceService#loadSpaceBundle's
// `truncated`) is cut the same way, on any day: the read's entries are
// merged with what the store held, and a day the store holds no entry for
// may have one it never saw. A write that builds on such a day is refused
// there (trimmedDay) until a load lists the space's entries whole. Kept in
// the snapshot (`cutScopes`), so a launch from it knows too.
let _truncatedScopes = new Set()
// Is a scope's copy of its entries not whole here (a cut snapshot's, or a
// listing cut at its cap)? A connected sync, a sweep and a tracker's delete
// wait on it.
const scopeCut = (scope) => !!_trimmed?.scopes.has(scope) || _truncatedScopes.has(scope)
function persist() {
  if (!did || _persistTimer) return
  _persistTimer = setTimeout(() => {
    _persistTimer = null
    writeSnapshot()
  }, PERSIST_DELAY_MS)
}
function flushPersist() {
  if (!_persistTimer) return
  clearTimeout(_persistTimer)
  _persistTimer = null
  writeSnapshot()
}
// Written at once: what only the snapshot holds (a clock on a space tracker
// never reaches the outbox), so an app closed before the delay keeps it.
function persistNow() {
  persist()
  flushPersist()
}
// A write that builds on a day's value, on a day the store hasn't read
// since a cut snapshot painted it (see `_trimmed`): refused, with a toast,
// until a load reads that tracker's entries. → true when refused.
function trimmedDay(tracker, date) {
  if (!date) return false
  const scope = spaceOf(tracker) || 'public'
  if (_truncatedScopes.has(scope) && !(state.entriesByTracker[tracker?.uri] || []).some((e) => e.value?.date === date)) return true
  if (!_trimmed || date >= _trimmed.before) return false
  return _trimmed.scopes.has(scope)
}
function refuseTrimmedDay(tracker, date) {
  if (!trimmedDay(tracker, date)) return false
  pushToast('That day hasn’t loaded yet. Try again in a moment.', 'info')
  return true
}
// A load read these scopes' entries whole: the snapshot's cut no longer
// stands for them.
function entriesReadFor(scopes) {
  for (const sc of scopes) _truncatedScopes.delete(sc)
  if (!_trimmed) return
  for (const sc of scopes) _trimmed.scopes.delete(sc)
  if (!_trimmed.scopes.size) _trimmed = null
}

// ---- the orphan sweep ----
// A tracker deleted while its scope's entries are still the cut snapshot's
// leaves the entries on the days before the cut, which the store never saw,
// on the PDS: they'd orphan there (world-readable, and back on every load).
// Its URI is kept (in this device's storage, so a closed app keeps it too)
// and the first load that reads its scope's entries deletes what it finds
// under it (sweepOrphans).
const orphansKey = (d) => `tracker-orphans-v1-${d}`
let _orphans = [] // [{ uri, space }]
function readOrphans(d) {
  try {
    const list = JSON.parse(localStorage.getItem(orphansKey(d)) || '[]')
    return Array.isArray(list) ? list.filter((o) => o && typeof o.uri === 'string') : []
  } catch {
    return []
  }
}
function writeOrphans() {
  if (!did) return
  try {
    if (_orphans.length) localStorage.setItem(orphansKey(did), JSON.stringify(_orphans))
    else localStorage.removeItem(orphansKey(did))
  } catch {}
}
// After a load landed: the entries still filed under a deleted tracker
// whose scope that load read are deleted (the queued deletes already took
// the ones the store knew of off the slices). `read` is the scopes this load
// read the entries of whole ('public', and each space whose read came back):
// an orphan in any other scope waits for a load that reads it (a launch
// after the delete may not know its space was cut, and a failed read of it
// shows none of its entries).
function sweepOrphans(read = []) {
  if (!_orphans.length || !did) return
  const left = []
  const ops = []
  let entriesByTracker = null
  for (const o of _orphans) {
    const scope = o.space || 'public'
    if (scopeCut(scope) || !read.includes(scope)) {
      left.push(o)
      continue
    }
    if (state.trackers.some((t) => t.uri === o.uri)) continue
    const list = (entriesByTracker || state.entriesByTracker)[o.uri] || []
    if (!list.length) continue
    entriesByTracker = { ...(entriesByTracker || state.entriesByTracker) }
    delete entriesByTracker[o.uri]
    for (const e of list) if (e.rkey) ops.push({ type: 'delete', collection: svc.TRACKER_COLLECTIONS.entry, rkey: e.rkey, space: o.space || null })
  }
  _orphans = left
  writeOrphans()
  if (entriesByTracker) {
    set({ entriesByTracker })
    persist()
  }
  if (ops.length) enqueueOps(ops).catch(() => {})
}

const daysAgo = (n) => svc.todayLocalDate(new Date(Date.now() - n * 86400000))
const recentOnly = (list, cut) => (list || []).filter((r) => !r?.value?.date || r.value.date >= cut)
function writeSnapshot() {
  if (!did) return
  const key = cacheKey(did)
  const base = {
    trackers: state.trackers,
    folders: state.folders,
    challenges: state.challenges,
    participations: state.participations,
    follows: state.follows,
    likes: state.likes,
    blocks: state.blocks,
    dashboards: state.dashboards,
    widgets: state.widgets,
    preferences: state.preferences,
    progress: state.progress,
    referral: state.referral,
    profile: state.profile,
    runningTimer: state.runningTimer,
    checkins: state.checkins,
    known: [...known],
  }
  let horizon = _snapHorizon
  for (;;) {
    const cut = horizon == null ? null : daysAgo(horizon)
    let entriesByTracker = state.entriesByTracker
    if (cut) {
      entriesByTracker = {}
      for (const [uri, list] of Object.entries(state.entriesByTracker)) {
        const kept = recentOnly(list, cut)
        if (kept.length) entriesByTracker[uri] = kept
      }
    }
    // A store still painted from a cut snapshot is no whole copy either:
    // the later of the two days is what this one holds from.
    const before = [cut, _trimmed?.before].filter(Boolean).sort().pop() || null
    const json = JSON.stringify({ ...base, entriesByTracker, checkinRecords: cut ? recentOnly(state.checkinRecords, cut) : state.checkinRecords, ...(before ? { trimmedBefore: before } : {}), ...(_truncatedScopes.size ? { cutScopes: [..._truncatedScopes] } : {}) })
    if (json.length <= SNAPSHOT_BUDGET) {
      try {
        localStorage.setItem(key, json)
        _snapHorizon = horizon
        return
      } catch {
        // Over the browser's quota: keep fewer days.
      }
    }
    const i = horizon == null ? 0 : SNAPSHOT_HORIZONS.indexOf(horizon) + 1
    if (i >= SNAPSHOT_HORIZONS.length) {
      try {
        localStorage.removeItem(key)
      } catch {}
      return
    }
    horizon = SNAPSHOT_HORIZONS[i]
  }
}

// ---- lifecycle ----
export function initTrackers(agentArg, didArg, handleArg) {
  if (!agentArg || !didArg) return
  // Another account in the same tab (sign-out normally reloads first): nothing
  // of the previous one may carry over.
  if (loadedFor && loadedFor !== didArg) resetTrackers()
  agent = agentArg
  did = didArg
  if (handleArg) myHandle = handleArg
  if (loadedFor === did) return
  loadedFor = did
  initCheckinDevice(did)

  const cached = readCache(did)
  _trimmed = null
  _truncatedScopes = new Set()
  _orphans = readOrphans(did)
  if (cached && cached.trackers) {
    if (Array.isArray(cached.cutScopes)) _truncatedScopes = new Set(cached.cutScopes.filter((sp) => typeof sp === 'string' && isSpaceUri(sp)))
    known = new Set(Array.isArray(cached.known) ? cached.known.filter((k) => SINGLETON_LOADERS[k]) : [])
    if (typeof cached.trimmedBefore === 'string' && cached.trimmedBefore) {
      const scopes = new Set(['public'])
      for (const uri of Object.keys(cached.entriesByTracker || {})) {
        const sp = spaceOfUri(uri)
        if (sp) scopes.add(sp)
      }
      // A space tracker whose every entry is older than the cut has none in
      // the snapshot, but its space was cut all the same.
      for (const t of cached.trackers) {
        const sp = spaceOf(t)
        if (sp) scopes.add(sp)
      }
      _trimmed = { before: cached.trimmedBefore, scopes }
    }
    // `held` marks follow what the spaces store knows (withHeldMarks): a
    // group closed to you by its cached refusal is marked at once
    // (spaceStore#spaceHeldCode), and a mark only this session's reads can
    // give ('unreachable', a read refused for the sign-in) waits for one.
    // Painted before the spaces store has its cache (it paints next, in
    // the same boot effect), a snapshot's closed marks stand till then.
    set({
      status: 'ready',
      trackers: markHeld(cached.trackers, 'trackers'),
      entriesByTracker: cached.entriesByTracker || {},
      folders: markHeld(cached.folders || [], 'folders'),
      challenges: markHeld(cached.challenges || [], 'challenges'),
      participations: markHeld(cached.participations || [], 'participations'),
      follows: cached.follows || [],
      likes: cached.likes || [],
      blocks: cached.blocks || [],
      dashboards: cached.dashboards || [],
      widgets: cached.widgets || [],
      preferences: cached.preferences || null,
      progress: cached.progress || null,
      referral: cached.referral || null,
      profile: cached.profile || null,
      runningTimer: cached.runningTimer || null,
      timerConflicts: conflictsOf(cached.entriesByTracker || {}),
      checkins: cached.checkins || null,
      checkinRecords: cached.checkinRecords || [],
      loadedAt: null,
      settledAt: null,
      spacesBehind: null,
      error: null,
    })
  } else {
    set({ ...INITIAL_STATE, status: 'loading' })
  }

  attachConnectivityListeners()
  outbox.countOps(did).then((n) => setSync({ pending: pendingCount(n), online: isOnline() })).catch(() => {})
  if (cached && cached.trackers) layQueueOverSnapshot()
  resync().catch(() => {})
}

// The snapshot is only as new as its last write (a moment behind, cut to
// fit, or older than a second tab's), while the outbox holds every change
// still to sync. Laid over the painted snapshot at once, so an offline
// launch shows them and a tap builds on them, not on an older value. A load
// that lands first lays them over its own read instead.
function layQueueOverSnapshot() {
  const gen = sessionGen
  const seq = appliedLoadSeq
  outbox
    .getOps(did)
    .then((ops) => {
      if (gen !== sessionGen || seq !== appliedLoadSeq || !ops.length) return
      const local = new Map(ops.map((op) => [op.key, { op, queued: true }]))
      const pick = (keys) => Object.fromEntries(keys.map((k) => [k, state[k]]))
      const slices = overlayLocalWrites(pick(['trackers', 'entriesByTracker', ...Object.values(LIST_SLICE), ...Object.values(SINGLETON_SLICE)]), local)
      const timer = local.get(outbox.opKey(did, svc.TRACKER_COLLECTIONS.timer, 'self'))?.op
      if (timer && !isLocalClock(state.runningTimer)) slices.runningTimer = timer.type === 'put' ? clockFrom(timer.record) : null
      set({ ...slices, timerConflicts: conflictsOf(slices.entriesByTracker) })
    })
    .catch(() => {})
}

/**
 * Forget the signed-in account: memory back to empty, no agent, and anything
 * still in flight for it (a load, a drain, a counter burst) drops its result
 * when it lands. `forgetSnapshot: true` also deletes this device's snapshot of
 * the account (sign-out: it can hold space records, which are not public) and
 * its check-in times and Later (state/checkinDevice.js; they show a routine).
 * The outbox is kept, space ops included: its ops are keyed by DID and are the
 * user's unsynced work, so they drain the next time this account signs in.
 */
export function resetTrackers({ forgetSnapshot = false } = {}) {
  // A snapshot still waiting is this account's latest: written now, unless
  // it is about to be forgotten.
  if (forgetSnapshot) {
    if (_persistTimer) clearTimeout(_persistTimer)
    _persistTimer = null
  } else flushPersist()
  _snapHorizon = null
  _trimmed = null
  _truncatedScopes = new Set()
  _orphans = []
  if (forgetSnapshot && did) {
    try {
      localStorage.removeItem(cacheKey(did))
      localStorage.removeItem(orphansKey(did))
    } catch {}
    forgetCheckinDeviceAccount(did)
  }
  sessionGen++
  agent = null
  did = null
  myHandle = null
  loadedFor = null
  stopping = null
  if (_flushTimer) clearTimeout(_flushTimer)
  _flushTimer = null
  _flushP = null
  clearRetries()
  _counterState.clear()
  _syncing.clear()
  journal.clear()
  activeLoads.clear()
  _lastSpaceKey = null
  _lastResyncAt = 0
  known = new Set()
  _occSeen.clear()
  _timerSeen = null
  _confirming.clear()
  _saidNotDurable = false
  _repoPds = undefined
  _cleanRev = null
  _sendingShares = null
  _spaceTrackerReads = new Map()
  _spaceFailStreak = new Map()
  _spaceUnread = new Map()
  _spaceMergeAhead = 0
  _pendingSpaceKey = null
  _appliedSpaceKey = null
  _clearedSeen.clear()
  _clearedAt.clear()
  _clearingSeen.clear()
  _putsDuringClear.clear()
  _closedAsked.clear()
  _connSyncedAt.clear()
  _timerWaits.clear()
  _timerWantsLoad = false
  _lastPublicPartial = false
  _publicTrackerFails = new Set()
  _heldSpaceOps.clear()
  _waitingSpaces.clear()
  _lastSpaceCaps = null
  _refused.clear()
  _claimed.clear()
  _deletedTrackers.clear()
  _dropped = { id: 0, count: 0, uris: [] }
  retries = 0
  initCheckinDevice(null)
  set({ ...INITIAL_STATE })
  setSync({ pending: 0, held: 0, heldClosed: 0, heldWhy: {}, syncing: false })
}

// Back online, a signed-in account flushes and reloads. syncStore flips the
// online flag itself (it listens from load, signed in or out), and its
// listener was added first, so the flag is already true when this runs;
// signed out (no agent) there is nothing to resync.
function attachConnectivityListeners() {
  if (_listenersAttached || typeof window === 'undefined') return
  _listenersAttached = true
  window.addEventListener('online', () => {
    if (agent && did) resync().catch(() => {})
  })
  // A snapshot still waiting to be written goes now: the page may not come back.
  window.addEventListener('pagehide', flushPersist)
  if (typeof document !== 'undefined' && document.addEventListener) {
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'hidden') flushPersist()
    })
  }
}

// Push pending writes, then pull fresh truth (order matters so a refresh can't
// clobber not-yet-synced local changes).
let _lastResyncAt = 0
async function resync() {
  _lastResyncAt = Date.now()
  // The load this resync runs is on its way from now (it waits on the flush
  // first), so a change in the space set meanwhile needs no load of its own.
  const ahead = holdSpaceMerge()
  try {
    // A drain that throws (its queue couldn't be read) never keeps the load
    // from running: the PDS is read either way.
    try {
      await flush()
    } catch {}
    await load({ ahead })
  } finally {
    ahead.release()
    loadPendingSpaces()
  }
}

// ---- foreground resync ----
// An installed PWA can sit in the background for hours and come back showing
// what it last loaded, with another device's logs missing. The shell mounts
// this once: when the page becomes visible again (or is restored from the
// back-forward cache) it runs refresh(), at most once per `minIntervalMs`
// counting every other resync (launch, reconnect, pull to refresh). Returns a
// stop function; useForegroundResync is the hook form.
const FOREGROUND_RESYNC_MIN_MS = 30 * 1000
export function startForegroundResync({ minIntervalMs = FOREGROUND_RESYNC_MIN_MS } = {}) {
  if (typeof document === 'undefined' || typeof window === 'undefined') return () => {}
  const onVisible = () => {
    if (document.visibilityState !== 'visible') return
    if (!agent || !did || !isOnline()) return
    if (Date.now() - _lastResyncAt < minIntervalMs) return
    resync().catch(() => {})
  }
  const onPageShow = (e) => {
    if (e.persisted) onVisible()
  }
  document.addEventListener('visibilitychange', onVisible)
  window.addEventListener('pageshow', onPageShow)
  return () => {
    document.removeEventListener('visibilitychange', onVisible)
    window.removeEventListener('pageshow', onPageShow)
  }
}
export function useForegroundResync(options) {
  const minIntervalMs = options?.minIntervalMs
  useEffect(() => startForegroundResync(minIntervalMs != null ? { minIntervalMs } : undefined), [minIntervalMs])
}

// ---- local writes vs. a load in flight ----
// load() replaces the store's slices with what the PDS returned, and its reads
// take a while: a record written locally in that window could vanish until the
// next load, because the read for its collection may have left before the
// write reached the PDS. So every op is journaled when it's queued, and when
// the reads land, every op still in the outbox (from any session: an offline
// queue that hasn't drained) plus every journaled op that was still unflushed
// at some point after the load began is laid back over the result, a put
// replacing its record and a delete removing it. `writeClock` ticks on every
// flush, so an op with `done <= mark` was on the PDS before the load began and
// its reads already saw it.
let writeClock = 0
const journal = new Map() // op key -> { op, done } (done: writeClock at flush; Infinity while queued)
const activeLoads = new Map() // load token -> mark (writeClock at its start)
let _loadToken = 0

function journalWrite(op) {
  journal.set(op.key, { op, done: Infinity })
}
// The op is in the outbox now. From here, an outbox read that no longer
// holds it means a drain wrote it or dropped it, another tab's included.
function journalStored(op) {
  const j = journal.get(op.key)
  if (j && j.op.id === op.id) j.stored = true
}
// The drain wrote `op`, or (`dropped`) refused it for good.
function journalFlushed(op, dropped = false) {
  const j = journal.get(op.key)
  if (!j || j.op.id !== op.id) return // a newer edit replaced it: still queued
  // A refused write is never laid back over a load: the reload after the
  // drain shows what the PDS kept.
  if (dropped || !activeLoads.size) journal.delete(op.key)
  else j.done = ++writeClock
}
// An op that never made it into the outbox will never sync, so a load must
// not keep laying it over what the PDS says.
function journalForget(op) {
  if (journal.get(op.key)?.op.id === op.id) journal.delete(op.key)
}
function beginLoad() {
  const token = ++_loadToken
  activeLoads.set(token, writeClock)
  return token
}
function endLoad(token) {
  activeLoads.delete(token)
  const floor = activeLoads.size ? Math.min(...activeLoads.values()) : writeClock
  for (const [key, j] of journal) if (j.done <= floor) journal.delete(key)
}
// The local writes a load must keep, by op key: `queued` is true while the op
// hasn't reached the PDS. Synchronous on purpose (the outbox read is passed
// in), so load() can take it and set() with no await between.
function localWritesFor(token, queuedOps) {
  const mark = activeLoads.get(token) ?? writeClock
  const out = new Map()
  // An op into a space cleared after it was queued is going (forgetSpaceRecords
  // discards it): an outbox read taken before the discard landed still holds
  // it, and it must not lay a deleted record back (item 8).
  for (const op of queuedOps || []) if (!clearedOver(op)) out.set(op.key, { op, queued: true })
  const queuedIds = queuedOps?.complete ? new Map(queuedOps.map((op) => [op.key, op.id])) : null
  for (const [key, j] of journal) {
    if (clearedOver(j.op)) continue
    // Stored, and gone from a whole read of the outbox: another tab's drain
    // wrote it (this tab's waits while one runs), or dropped it. It is
    // flushed now, as journalFlushed would mark it, so it no longer wins over
    // every later read of the record.
    if (queuedIds && j.done === Infinity && j.stored && queuedIds.get(key) !== j.op.id) j.done = ++writeClock
    if (j.done <= mark) continue
    const cur = out.get(key)
    if (!cur || (j.op.ts || 0) >= (cur.op.ts || 0)) out.set(key, { op: j.op, queued: !!cur || j.done === Infinity })
  }
  return out
}

// Where each collection's records live in the store. The timer is resolved on
// its own (resolveClock) and comments aren't kept.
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
const byNewest = (a, b) =>
  String(b.value?.updatedAt || b.value?.createdAt || '').localeCompare(String(a.value?.updatedAt || a.value?.createdAt || ''))

// Lay the local writes over a load's slices, oldest op first. An op that
// already reached the PDS yields to a newer copy there (another device edited
// the record after it); one still queued always wins, since the drain will
// write it over the PDS anyway.
function overlayLocalWrites(slices, local) {
  const ops = [...local.values()].sort((a, b) => (a.op.ts || 0) - (b.op.ts || 0))
  if (!ops.length) return slices
  slices.trackers = [...slices.trackers]
  slices.entriesByTracker = { ...slices.entriesByTracker }
  for (const key of Object.values(LIST_SLICE)) slices[key] = [...(slices[key] || [])]
  let trackersMoved = false
  for (const { op, queued } of ops) {
    const space = op.space || null
    const put = op.type === 'put'
    const uri = space ? buildSpaceRecordUri(space, did, op.collection, op.rkey) : svc.buildAtUri(did, op.collection, op.rkey)
    const isIt = (r) => !!r && r.rkey === op.rkey && (spaceOf(r) || null) === space
    const yields = (r) => !queued && !!r && String(r.value?.updatedAt || '') > String(op.record?.updatedAt || '')
    const rec = (prev) => ({ uri, cid: prev?.cid ?? null, rkey: op.rkey, ...(space ? { space } : {}), ...(space && prev?.held ? { held: prev.held } : {}), value: op.record })
    const substrate = SUBSTRATE_OF[op.collection]
    if (substrate) {
      const i = slices.trackers.findIndex(isIt)
      const prev = slices.trackers[i]
      if (put && yields(prev)) continue
      if (i >= 0) slices.trackers.splice(i, 1)
      if (put) slices.trackers.push({ substrate, ...rec(prev) })
      trackersMoved = true
    } else if (op.collection === C_.entry) {
      if (put) {
        const tracker = op.record?.tracker
        if (!tracker) continue
        const list = slices.entriesByTracker[tracker] || []
        const prev = list.find(isIt)
        if (yields(prev)) continue
        slices.entriesByTracker[tracker] = [...list.filter((e) => !isIt(e)), rec(prev)].sort(byEntryTime)
      } else {
        // `entriesByTracker[uri]` is absent for a tracker with no entries.
        for (const [t, list] of Object.entries(slices.entriesByTracker)) {
          if (!list.some(isIt)) continue
          const next = list.filter((e) => !isIt(e))
          if (next.length) slices.entriesByTracker[t] = next
          else delete slices.entriesByTracker[t]
        }
      }
    } else if (LIST_SLICE[op.collection]) {
      const list = slices[LIST_SLICE[op.collection]]
      const i = list.findIndex(isIt)
      if (put && yields(list[i])) continue
      if (put) {
        if (i >= 0) list[i] = rec(list[i])
        else list.unshift(rec(null))
      } else if (i >= 0) {
        list.splice(i, 1)
      }
    } else if (SINGLETON_SLICE[op.collection] && op.rkey === 'self' && !space) {
      const key = SINGLETON_SLICE[op.collection]
      const prev = slices[key]
      if (put && yields(prev)) continue
      slices[key] = put ? { uri, cid: prev?.cid || null, rkey: 'self', value: op.record } : null
    }
  }
  if (trackersMoved) slices.trackers.sort(byNewest)
  slices.checkinRecords.sort(svc.byOccurrence)
  return slices
}

// Every load() takes a number, and the newest one to land wins: a slow load
// that started earlier can't replace a later one's result with an older read.
let loadSeq = 0
let appliedLoadSeq = 0
// Loads in flight that started from 'error' (`state.retrying` while any is).
let retries = 0

// ---- reading the public repo only when it moved ----
// The repo's head (com.atproto.sync.getLatestCommit, public, asked of the
// account's own host: its address comes from describeRepo's DID document)
// changes with every commit to it, by this app or any other. It is read
// before the reads start, so a commit that lands while they run moves it
// past what is kept. A load whose read came back whole keeps that rev
// (`_cleanRev`) until anything is written or a write is refused from here;
// the next load that finds the head still there reads nothing from the
// public repo. Without an answer (no address, a failure, a timeout) every
// load reads as before. Spaces are read every time (no head for them).
const REPO_HEAD_TIMEOUT_MS = 3000
let _repoPds = undefined // the account's host origin; null when it couldn't be found, undefined before asking
let _repoPdsAsking = false
let _cleanRev = null
let _writeGen = 0
function lookUpRepoPds() {
  if (_repoPdsAsking || !agent || !did) return
  _repoPdsAsking = true
  const gen = sessionGen
  Promise.resolve()
    .then(() => agent.com.atproto.repo.describeRepo({ repo: did }))
    .then(
      (res) => {
        const pds = extractPdsEndpoint(res?.data?.didDoc)
        if (gen === sessionGen) _repoPds = typeof pds === 'string' && /^https?:\/\//.test(pds) ? pds.replace(/\/+$/, '') : null
      },
      () => {},
    )
    .finally(() => {
      _repoPdsAsking = false
    })
}
async function repoHead(pds) {
  if (typeof fetch !== 'function') return null
  const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
  const timer = ctrl ? setTimeout(() => ctrl.abort(), REPO_HEAD_TIMEOUT_MS) : null
  try {
    const res = await fetch(`${pds}/xrpc/com.atproto.sync.getLatestCommit?did=${encodeURIComponent(did)}`, ctrl ? { signal: ctrl.signal } : {})
    if (!res.ok) return null
    const data = await res.json()
    return typeof data?.rev === 'string' && data.rev ? data.rev : null
  } catch {
    return null
  } finally {
    if (timer) clearTimeout(timer)
  }
}
// Anything written (or refused) from here: the next load reads the repo.
function repoMoved() {
  _writeGen++
  _cleanRev = null
}

// ---- waiting on the session's word (boot) ----
// A device that was signed in paints its snapshot before the backend has
// said the session still stands (hooks/useAuth.js): the snapshot is this
// device's own. Until it answers, nothing is read or written: loads and
// drains wait, then go on (`answered` resolves true) or stop (false: the
// session is over, and useAuth resets the store).
let _authHold = null
export function holdLoadsUntil(answered) {
  const hold = Promise.resolve(answered).then(
    (ok) => ok !== false,
    () => false,
  )
  _authHold = hold
  hold.then(() => {
    if (_authHold === hold) _authHold = null
  })
  // The spaces store waits on the same answer (app/effects/useBoot.js
  // starts it beside this one): its probe, listings and reads go out after.
  holdSpacesUntil(hold)
}

export async function load({ ahead = null } = {}) {
  if (!agent || !did) return
  if (_authHold) {
    if (!(await _authHold)) return
    return load({ ahead })
  }
  // Offline there's nothing to read. A painted snapshot is already 'ready';
  // without one the store stays 'loading' rather than calling an account it
  // has never read empty and 'ready' (the first-run wizard would open over an
  // existing account). The reconnect resync loads it.
  if (!isOnline()) return
  // Once the first load has failed the app is up, empty, so a load after it
  // (Try again, the reconnect and foreground resyncs) keeps 'error' and says
  // `retrying`: 'loading' is the gate's booting, which would swap the app for
  // the boot screen and lose an open flow's draft.
  const retry = state.status === 'error'
  if (retry) {
    retries += 1
    if (!state.retrying) set({ retrying: true })
  } else if (state.status !== 'ready') set({ status: 'loading', error: null })
  const gen = sessionGen
  const seq = ++loadSeq
  const startedAt = Date.now()
  const token = beginLoad()
  // This load merges the space set as it is when its public reads land
  // (spaces, space-1): until then a change in the set needs no load of its
  // own. The space bundles it can already name start now, beside the public
  // reads, rather than after them.
  const spaceHold = ahead || holdSpaceMerge()
  const earlyBundles = startSpaceBundles()
  // Snapshot the running-clock epoch: if the user starts/stops the clock while
  // these reads are in flight, the PDS snapshot below is stale for the clock.
  const timerEpochAtStart = timerEpoch
  try {
    // A failed read keeps what the store already holds for that collection
    // and marks the load partial (so `loadedAt` doesn't move). The fallbacks
    // are public-repo records only: the space merge below adds the space ones,
    // and keeping them here too would list them twice. A failed entries read
    // fails the whole load and the store keeps everything.
    let partial = false
    // The substrates whose public tracker listing failed (trackerReadWhole).
    const trackerReadFails = new Set()
    const confirmed = new Set() // the singletons whose read came back
    const keep = (p, fallback, singleton) =>
      p.then(
        (v) => {
          if (singleton) confirmed.add(singleton)
          return v
        },
        () => {
          partial = true
          return fallback
        },
      )
    const publicOnly = (list) => (list || []).filter((r) => !spaceOf(r))
    // Nothing in the public repo moved since the last whole read, and
    // nothing was written from here since: what the store holds is that read
    // (with the queue still laid over it), so the reads are skipped (repoHead).
    const writesAtStart = _writeGen
    const head = state.status === 'ready' && _repoPds ? await repoHead(_repoPds) : null
    if (_repoPds === undefined) lookUpRepoPds()
    if (gen !== sessionGen) return
    const unchanged = !!head && head === _cleanRev && _writeGen === writesAtStart
    const publicSlices = () => [
      publicOnly(state.trackers),
      Object.fromEntries(Object.entries(state.entriesByTracker).filter(([uri]) => !isSpaceUri(uri))),
      publicOnly(state.folders),
      publicOnly(state.challenges),
      publicOnly(state.participations),
      state.follows || [],
      state.likes || [],
      state.blocks || [],
      state.dashboards || [],
      state.widgets || [],
      // Undefined: not read, so each keeps what the store holds.
      undefined,
      undefined,
      undefined,
      undefined,
      undefined,
      undefined,
      state.checkinRecords || [],
    ]
    // With nothing painted yet ('loading': no snapshot), the preferences
    // record goes up the moment its one read lands, long before the rest: an
    // `onboardedAt` there tells the gate first run won't open, so it draws
    // the app's chrome around the loading screen (app/gate.js#bootChrome),
    // and the account's theme applies then too. The load's own set below
    // takes the same read.
    const preferencesRead = unchanged ? null : svc.loadPreferences(agent, did)
    if (preferencesRead && state.status === 'loading') {
      preferencesRead.then(
        (p) => {
          if (p && gen === sessionGen && state.status === 'loading') set({ preferences: p })
        },
        () => {},
      )
    }
    let occurrencesRead = false
    const [trackers, entriesByTracker, folders, challenges, participations, follows, likes, blocks, dashboards, widgets, preferences, progress, referral, profile, timerRec, checkins, checkinRecords] = unchanged ? publicSlices() : await Promise.all([
      svc.loadAllTrackers(agent, did, {
        onError: (substrate) => {
          partial = true
          trackerReadFails.add(substrate)
          return publicOnly(state.trackers).filter((t) => t.substrate === substrate)
        },
      }),
      svc.loadEntriesByTracker(agent, did),
      keep(svc.loadFolders(agent, did), publicOnly(state.folders)),
      keep(svc.loadChallenges(agent, did), publicOnly(state.challenges)),
      keep(svc.loadParticipations(agent, did), publicOnly(state.participations)),
      keep(svc.loadFollows(agent, did), state.follows || []),
      keep(svc.loadLikes(agent, did), state.likes || []),
      keep(svc.loadBlocks(agent, did), state.blocks || []),
      keep(svc.loadDashboards(agent, did), state.dashboards || []),
      keep(svc.loadDashboardWidgets(agent, did), state.widgets || []),
      // The singleton loaders throw on a failed read (null only when the
      // record is absent), so a blip keeps the record we had instead of
      // erasing it, and the next merge-write can't rebuild it from {}. What
      // "we had" is read when the load lands (`held` below), not now: a
      // confirmSingleton read may fill it in meanwhile.
      keep(preferencesRead, undefined, 'preferences'),
      keep(svc.loadProgress(agent, did), undefined, 'progress'),
      keep(svc.loadReferral(agent, did), undefined, 'referral'),
      keep(svc.loadProfile(agent, did), undefined, 'profile'),
      // undefined: the read failed, so whatever clock we have stands.
      keep(svc.loadRunningTimer(agent, did), undefined),
      keep(svc.loadCheckins(agent, did), undefined, 'checkins'),
      keep(
        svc.loadCheckinRecords(agent, did).then((list) => {
          occurrencesRead = true
          return list
        }),
        state.checkinRecords || [],
      ),
    ])
    if (gen !== sessionGen) return
    const publicWhole = !partial
    // atproto Spaces: anything the user keeps in a permissioned repo is invisible
    // to the reads above (different namespace, no firehose), so it's loaded
    // separately and merged. The merge is additive and total-failure-tolerant —
    // if the PDS stopped serving spaces, or a group was deleted out from under
    // us, the public-repo load still lands intact.
    const spaceReads = new Map()
    // From here the merge reads the space state as it is now.
    spaceHold.release()
    const { partial: spacePartial, listsUnsure: spaceListsUnsure, entriesRead: spaceEntriesRead, entriesCut: spaceEntriesCut, unread: spaceUnread, spaceKey: mergedSpaceKey, ...merged } = await mergeSpaceData({ trackers, entriesByTracker, folders, challenges, participations }, spaceReads, earlyBundles, startedAt)
    if (spacePartial) partial = true
    const queuedOps = await outbox.getOps(did).catch(() => [])
    // Checked after the last await, so nothing local can slip in before set().
    if (gen !== sessionGen || seq < appliedLoadSeq) return
    // A clear that landed after this load began: what the merge holds of
    // that space predates it, even when the merge ran before the clear did.
    dropClearedSince(merged, startedAt)
    appliedLoadSeq = seq
    _appliedSpaceKey = mergedSpaceKey
    _lastPublicPartial = !publicWhole
    _publicTrackerFails = trackerReadFails
    // What this load couldn't read in each space marks the records kept
    // for it (markHeld), and a space whose entries it listed only in part
    // is cut (trimmedDay). Before the marks below are worked out.
    if (spaceUnread) _spaceUnread = spaceUnread
    for (const sp of spaceEntriesCut || []) _truncatedScopes.add(sp)
    // A space no longer yours has nothing left to cut (once the spaces
    // store knows the set: a cold launch's first load may not).
    if (getSpaceState().status === 'ready') for (const sp of [..._truncatedScopes]) if (!allSpaceUris().includes(sp)) _truncatedScopes.delete(sp)
    const local = localWritesFor(token, queuedOps)
    if (occurrencesRead) noteOccurrencesSeen(checkinRecords, local)
    const held = (slice, v) => (confirmed.has(slice) ? v : state[slice] || null)
    const singletons = { preferences: held('preferences', preferences), progress: held('progress', progress), referral: held('referral', referral), profile: held('profile', profile), checkins: held('checkins', checkins) }
    const slices = withHeldMarks(overlayLocalWrites({ ...merged, follows, likes, blocks, dashboards, widgets, ...singletons, checkinRecords }, local))
    const timerLocal = local.get(outbox.opKey(did, svc.TRACKER_COLLECTIONS.timer, 'self'))
    const clock = resolveClock(timerRec, timerLocal, timerEpochAtStart)
    // What the singleton holds, as this device now knows it (timerClocks),
    // when nothing of this device's own is still to land over it.
    if (timerRec !== undefined && !timerLocal && timerEpoch === timerEpochAtStart) _timerSeen = clockRef(clockFrom(timerRec?.value))
    const timerConflicts = conflictsOf(slices.entriesByTracker)
    for (const k of confirmed) known.add(k)
    _spaceTrackerReads = spaceReads
    // The space set it merged is the one the spaces store names now, and
    // every challenge and participation listing in it came back (or was
    // refused for good): the lists stand for it again (final sweep S6, rule
    // 9). A group whose listing failed for now holds none of yours yet, so
    // they still wait.
    const spacesBehind = state.spacesBehind && mergedSpaceKey === _lastSpaceKey && !spaceListsUnsure ? null : state.spacesBehind
    set({ status: 'ready', ...slices, runningTimer: clock.running, timerConflicts, loadedAt: partial ? state.loadedAt : Date.now(), settledAt: Date.now(), spacesBehind, error: null })
    _snapHorizon = null
    // The public entries always read whole here (a failed read fails the
    // load), and so did each space's whose read came back.
    const entriesRead = ['public', ...(spaceEntriesRead || [])]
    entriesReadFor(entriesRead)
    sweepOrphans(entriesRead)
    // The rev this whole public read was taken at, kept while nothing is
    // written from here (enqueue and a dropped write clear it). Only for a
    // read with no public change laid over it (another tab's still queued,
    // say): a resync that skips the reads reuses what the store holds, and
    // a change refused later moves no head, so it would stay shown.
    const overlaid = [...local.values()].some(({ op }) => !op.space)
    if (!unchanged || overlaid) _cleanRev = !unchanged && head && publicWhole && !overlaid && _writeGen === writesAtStart ? head : null
    persist()
    settleClock(clock)
    // If we arrived through someone's invite link, resolve who invited us so the
    // UI can OFFER to accept the referral — but don't write anything yet. The
    // record is only created when the user explicitly accepts (onboarding or the
    // Settings referral card). No auto-attribution.
    resolvePendingReferrer().catch(() => {})
    // Then, in the background, sync every connected tracker forward: read its
    // source collection and materialize real …entry records for any days since it
    // was connected that we don't already have (fills gaps from time away). Writes
    // go through the offline-first outbox; failures just wait for the next resync.
    syncAllConnections(slices.trackers, { head, unchanged }).catch(() => {})
    // Accountability posts that couldn't go out before.
    sendPendingShares().catch(() => {})
    // A timer op waiting for a tracker to load (timerPlan) is planned again.
    if (_timerWaits.size) scheduleFlush()
  } catch (e) {
    if (gen !== sessionGen) return
    if (state.status !== 'ready') set({ status: 'error', error: e.message, settledAt: Date.now() })
    else set({ settledAt: Date.now() })
  } finally {
    if (!ahead) spaceHold.release()
    endLoad(token)
    if (retry && gen === sessionGen) {
      retries = Math.max(0, retries - 1)
      if (!retries && state.retrying) set({ retrying: false })
    }
    if (gen === sessionGen) loadPendingSpaces()
    // No load is left on its way to merge the set the spaces store names:
    // the lists that hold space records didn't come back for it (S6).
    if (gen === sessionGen && state.spacesBehind === 'wait' && !activeLoads.size) set({ spacesBehind: 'failed' })
  }
}

// The running clock after a load. The PDS singleton is the source of truth
// across devices, BUT an in-flight load can resolve while a just-started (or
// just-stopped) clock's write is still sitting in the outbox — the PDS read is
// then stale and would wrongly stop a running clock (or resurrect a stopped
// one). The outbox is the local source of truth, so a not-yet-flushed op wins:
// a pending put keeps/rebuilds the clock, a pending delete clears it, and we
// fall back to the PDS record only when nothing is queued for this device.
//
// A clock on a space tracker lives only on this device (putRunningTimer), so
// the PDS never mentions it. If the PDS shows another device's clock, there
// are two clocks for one account: the later start wins, and the earlier one
// stops where the later one began, which is what startClock does on one
// device. `handoff` is the session to commit and `dropSingleton` deletes the
// public record; settleClock does both once the load has landed.
const clockFrom = (v) => (v?.tracker ? { trackerUri: v.tracker, startedAt: v.startedAt, category: v.category || null, note: v.note || null } : null)
const sameClock = (a, b) => a?.trackerUri === b?.trackerUri && a?.startedAt === b?.startedAt
function resolveClock(timerRec, timerLocal, epochAtStart) {
  // The clock changed locally mid-load, or the read failed: keep whatever the
  // local mutators have set (their outbox writes are authoritative).
  if (timerEpoch !== epochAtStart || timerRec === undefined) return { running: state.runningTimer }
  // This device's write wins over the read while it's queued, and also once
  // it reached the PDS after this load began (the read may predate it), unless
  // the read shows a clock started after it: another device's, which is newer.
  const read = clockFrom(timerRec?.value)
  const op = timerLocal?.op || null
  const opClock = op?.type === 'put' ? clockFrom(op.record) : null
  const opAt = opClock ? Date.parse(opClock.startedAt) : op?.ts || 0
  const local = op && (timerLocal.queued || !read || sameClock(read, opClock) || !(Date.parse(read.startedAt) > opAt)) ? op : null
  const remote = local ? opClock : read
  // A singleton naming a space tracker was written before space clocks went
  // device-local, and it publishes the space's URI: the clock moves to this
  // device and the public copy goes.
  const leaked = !local && isLocalClock(remote) ? remote : null
  const mine = isLocalClock(state.runningTimer) ? state.runningTimer : null
  if (!mine) return { running: remote, dropSingleton: leaked }
  if (!remote || sameClock(remote, mine)) return { running: mine, dropSingleton: leaked }
  if (Date.parse(remote.startedAt) >= Date.parse(mine.startedAt)) {
    return { running: remote, handoff: { running: mine, endedAt: remote.startedAt }, dropSingleton: leaked }
  }
  return { running: mine, handoff: { running: remote, endedAt: mine.startedAt }, dropSingleton: remote }
}
function settleClock({ handoff, dropSingleton } = {}) {
  // `dropSingleton` is the clock the public record holds, which this device
  // knowingly takes down.
  if (dropSingleton) enqueueTimerDelete(dropSingleton).catch(() => {})
  if (handoff) commitClockAt(handoff.running, handoff.endedAt).catch(() => {})
}
// Commit a clock that another one replaced as a session ending at `endedAt`.
// Nothing to commit under a second, or for a clock already committed (a
// session from the same start is on the tracker). An archived tracker takes
// it too: the time was spent, and no clock is left running to unarchive
// and stop. A tracker this store doesn't hold gets none, unless
// `fromFields` (the drain waited for a load and still can't see it, and
// that load wasn't whole): then the session is written from the clock's own
// fields (commitClockFromFields), so it isn't lost.
async function commitClockAt(running, endedAt, { fromFields = false } = {}) {
  if (!(Date.parse(endedAt) - Date.parse(running?.startedAt) >= 1000)) return
  const tracker = currentTracker(running?.trackerUri)
  if (!tracker) {
    if (fromFields && !_deletedTrackers.has(running.trackerUri)) await commitClockFromFields(running, endedAt)
    return
  }
  if ((state.entriesByTracker[tracker.uri] || []).some((e) => e.value?.startedAt === running.startedAt)) return
  await addTimeEntry(tracker, { startedAt: running.startedAt, endedAt, category: running.category, note: running.note }, { evenIfClosed: true, evenIfArchived: true })
}
// A session for a clock whose tracker this store can't see, from what the
// singleton said of it. Its tracker's visibility isn't known here, so it is
// written off your profile ('unlisted'), the narrower of the two.
async function commitClockFromFields(running, endedAt) {
  if (!did || !running?.trackerUri) return
  const startDate = new Date(running.startedAt)
  const endDate = new Date(endedAt)
  if (Number.isNaN(startDate.getTime()) || !(endDate - startDate >= 1000)) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  const record = {
    $type: collection,
    tracker: running.trackerUri,
    trackerKind: 'time',
    date: svc.todayLocalDate(startDate),
    value: Math.round((endDate - startDate) / 1000),
    startedAt: startDate.toISOString(),
    endedAt: endDate.toISOString(),
    visibility: 'unlisted',
    createdAt: nowIso(),
  }
  if (running.category) record.choice = running.category
  if (running.note) record.note = running.note
  await enqueuePut(collection, generateRkey(), record, null, { evenIfClosed: true })
}

/**
 * Fold every reachable space's trackers/entries/folders into a public-repo load.
 *
 * Records from a space look identical to public ones downstream — same object
 * shape, same sort — they just carry a `space` field and a space-form `uri`.
 * That's what lets the rest of the app stay unaware of where data lives, and
 * why every write path can infer its destination from a parent URI.
 *
 * Spaces are read sequentially-ish (one bundle per space, in parallel) and each
 * bundle swallows its own failures and names them: a collection that didn't
 * read keeps what the store already holds for it in that space, and never
 * costs the load.
 */
// The space probe runs in parallel with the first tracker load, so that load
// usually lands before we know which spaces exist. Re-run it whenever the set
// changes — which also covers creating a private space or joining a group
// mid-session, without every one of those call sites remembering to refresh.
let _lastSpaceKey = null
// The space set as a load's merge reads it, and as subscribeSpaces compares
// it: whether spaces work, `dataEpoch` (your own records in a space were
// deleted here), and every space URI, marked when this sign-in doesn't
// cover its type (that space isn't read: typeCovered), so a sign-in that
// comes to cover it loads it.
const typeCovered = (uri) => spaceTypeCovered(parseSpaceUri(uri)?.type)
function spaceKey(st = getSpaceState()) {
  return `${st.supported}:${st.dataEpoch || 0}:${allSpaceUris().map((u) => (typeCovered(u) ? u : `!${u}`)).join('|')}`
}
// F1-5: a change in the space set that subscribeSpaces left to a load
// already on its way to its merge (`_pendingSpaceKey`), and the set the
// last applied load merged (`_appliedSpaceKey`). That load may be thrown
// away as stale (a newer one applied first), so once none is still on its
// way, a set no applied load merged gets a load of its own.
let _pendingSpaceKey = null
let _appliedSpaceKey = null
function loadPendingSpaces() {
  if (_pendingSpaceKey == null || _spaceMergeAhead > 0 || !agent || !did) return
  const want = _pendingSpaceKey
  _pendingSpaceKey = null
  if (want !== _appliedSpaceKey) load()
}
// Per space, the tracker collections the last applied load read successfully
// (space URI -> Set of NSIDs), so a missing space tracker can be told apart
// from one whose space, or whose collection, just didn't read (stopClock).
let _spaceTrackerReads = new Map()
// Per space, how many loads in a row had a collection's read refused for
// good ('definite' in the bundle's `failedWhy`: a refusal that closes the
// group to you, or the space not found, which the alpha also tells a reader
// it refuses). After SPACE_FAIL_LIMIT of them the refusal is taken as the
// answer it is: it no longer marks the load partial. The store's records
// for those collections stay all the same, for as long as the space is
// yours (in allSpaceUris; one that leaves the set takes its records with
// it): a group closed to you still shows what you wrote there, locked, so
// Delete what I wrote can count it (design.md goal 6, rule 9). They carry
// the group's closed code (heldCodeFor: the spaces store's word, noted
// from the read itself when it named one, noteClosedCode, else asked for
// when it has none, askClosedCode), else 'unreachable'. A failure for
// now (a 5xx, a timeout, the network: 'transient') never counts toward it:
// those collections are held, the load stays partial, and the records kept
// carry held 'unreachable', however long it lasts. A load with no failure
// in the space resets its count. A failed read never counts as an absence
// for the running clock (`_spaceTrackerReads` only names collections that
// read).
const SPACE_FAIL_LIMIT = 3
let _spaceFailStreak = new Map()
// A group whose own-records read was refused for good, where neither the
// read named the code (the bundle's `failedCode`: the alpha's SpaceDeleted
// or AppNotAuthorized, noted at once, noteClosedCode) nor the spaces store
// has one yet (the alpha's SpaceNotFound doesn't say which): its read
// through the backend, which does (confirmSpace, noting 'not-member',
// 'deleted', …), asked once per run of such loads while it answers. One
// that got no answer (offline, a server error, a refusal this build
// doesn't know: confirmSpace's null) is let go, so the next such load asks
// again: at most one ask per load, and nothing here starts a load, so it
// never loops. Never for your private space: only a group is ever closed.
const _closedAsked = new Map() // space uri -> this run's ask
function askClosedCode(space) {
  if (!groupKindOf(space) || isSpaceClosed(space) || _closedAsked.has(space)) return
  const ask = {}
  _closedAsked.set(space, ask)
  const letGo = () => {
    if (_closedAsked.get(space) === ask) _closedAsked.delete(space)
  }
  confirmSpace(space).then((code) => {
    if (code == null) letGo()
  }, letGo)
}
// The closed code a group's own-records read named (D6): noted as a read
// of the group would note it, so its records take the code and writes into
// it are refused, with no read through the backend to learn it.
function noteClosedCode(space, code) {
  if (!groupKindOf(space) || !CLOSED_SPACE_CODES.has(code) || isSpaceClosed(space) === code) return
  noteSpaceRead(space, code)
}
// Per space, the collections the last applied load didn't read whole (a
// failure for now, a listing cut at its page cap, a refusal for good, a
// type this sign-in doesn't cover): the records the store kept for them
// carry held 'unreachable' (markHeld) when nothing says more (a closed
// group's code, the sign-in's), and so do the trackers whose entries those
// were.
let _spaceUnread = new Map() // space uri -> Set of NSIDs

// space-1: how many loads (a resync's included, from before its flush) have
// yet to reach their space merge. While one has, a change in the space set
// needs no load of its own: that load merges the set as it is then. On a
// cold start the boot's resync is on its way when the cached space set
// settles, so the launch makes one load, not two.
let _spaceMergeAhead = 0
function holdSpaceMerge() {
  let held = true
  _spaceMergeAhead++
  return {
    release() {
      if (!held) return
      held = false
      _spaceMergeAhead = Math.max(0, _spaceMergeAhead - 1)
    },
  }
}
// The space bundles a load can name at its start (the space state already
// known and supported), read beside the public reads. The merge uses these
// for the spaces still in the set then and reads any new one itself.
function startSpaceBundles() {
  const st = getSpaceState()
  if (st.status !== 'ready' || !st.supported) return new Map()
  return new Map(allSpaceUris().filter(typeCovered).map((uri) => [uri, spaceSvc.loadSpaceBundle(agent, did, uri)]))
}

// ---- Delete what I wrote (interface item 3) ----
// spaceStore#deleteMyData cleared your own records in a space
// (com.atproto.space.clearRecords) and says so in `cleared` ({ uri: when }).
// What this device still holds for that space goes too: every op queued
// into it before then (outbox.discardSpace), so no drain puts a record
// back, and your records there in the store and the snapshot. A load that
// began before the clear and merges after it takes that space as empty.
const _clearedSeen = new Map() // uri -> the `cleared` time already handled
const _clearedAt = new Map() // uri -> when it was cleared (this session)
// item 8: an op into a space whose clear came after it was queued: it goes
// with the clear (discarded), never out and never laid over a load.
function clearedOver(op) {
  return !!op?.space && (_clearedAt.get(op.space) || 0) >= (Number(op.ts) || 0)
}
// The spaces with a clear out now (spaceStore `clearing`: uri -> when it
// began), as this store last saw them, and the puts into each that the PDS
// answered while it was out: one may have landed after the clear's own
// delete, and is deleted once the clear comes back (forgetSpaceRecords).
const _clearingSeen = new Map()
const _putsDuringClear = new Map() // uri -> [{ collection, rkey }]
// A put into a space just written (the drain, `sentAt` when it went out):
// if a clear of that space is out, or came back after this put went out,
// the put may have landed after the clear, putting back a record it
// deleted. So what it wrote is deleted (a delete op: the drain sends those
// into a group closed to you).
function afterSpacePut(op, sentAt) {
  if (!op?.space) return
  if (getSpaceState().clearing?.[op.space]) {
    const list = _putsDuringClear.get(op.space) || []
    list.push({ collection: op.collection, rkey: op.rkey })
    _putsDuringClear.set(op.space, list)
    return
  }
  if ((_clearedAt.get(op.space) || 0) >= sentAt) undoSpacePut(op.space, op.collection, op.rkey)
}
// A load's merged slices less every space cleared here after `since` (when
// the load began): its read of that space, or the records the store held
// there when it merged, predate the clear (forgetSpaceRecords).
function dropClearedSince(slices, since) {
  const gone = new Set([..._clearedAt].filter(([, at]) => at > since).map(([sp]) => sp))
  if (!gone.size) return
  const keep = (r) => !gone.has(spaceOf(r))
  for (const k of ['trackers', 'folders', 'challenges', 'participations']) if (Array.isArray(slices[k])) slices[k] = slices[k].filter(keep)
  if (slices.entriesByTracker) slices.entriesByTracker = Object.fromEntries(Object.entries(slices.entriesByTracker).filter(([uri]) => !gone.has(spaceOfUri(uri))))
}
// Queued after the clear (its `ts` past the clear's time), so neither the
// discard nor clearedOver takes it for one of the ops the clear voided.
function undoSpacePut(space, collection, rkey) {
  if (!did) return
  const ts = Math.max(Date.now(), (_clearedAt.get(space) || 0) + 1)
  enqueue({ key: outbox.opKey(did, collection, rkey, space), did, type: 'delete', collection, rkey, space, ts }).catch(() => {})
}
/**
 * Forget everything of yours in a space this device holds: the ops queued
 * into it up to `before` (ms; every one by default) and your records there
 * in the store and the snapshot. The store does it itself once spaceStore
 * says it cleared the space (`cleared`); exported for the checks.
 * Resolves how many queued ops were dropped.
 */
export async function forgetSpaceRecords(space, before = Date.now()) {
  if (!did || !space) return 0
  const gen = sessionGen
  _clearedAt.set(space, Math.max(_clearedAt.get(space) || 0, before))
  const out = (r) => spaceOf(r) !== space
  const entriesByTracker = Object.fromEntries(Object.entries(state.entriesByTracker).filter(([uri]) => spaceOfUri(uri) !== space))
  const patch = {
    trackers: state.trackers.filter(out),
    folders: state.folders.filter(out),
    challenges: state.challenges.filter(out),
    participations: state.participations.filter(out),
    entriesByTracker,
    timerConflicts: conflictsOf(entriesByTracker),
  }
  if (spaceOfUri(state.runningTimer?.trackerUri) === space) {
    bumpTimerEpoch()
    patch.runningTimer = null
  }
  set(patch)
  persistNow()
  // Nothing of it is laid over a load still on its way, held, or waited on.
  for (const [key, j] of journal) if (j.op.space === space && (j.op.ts || 0) <= before) journal.delete(key)
  for (const [key, h] of _heldSpaceOps) if (h.space === space) _heldSpaceOps.delete(key)
  _waitingSpaces.delete(space)
  for (const key of [..._counterState.keys()]) if (spaceOfUri(key.split('::')[0]) === space) _counterState.delete(key)
  _spaceUnread.delete(space)
  _truncatedScopes.delete(space)
  _trimmed?.scopes.delete(space)
  if (_trimmed && !_trimmed.scopes.size) _trimmed = null
  if (_orphans.some((o) => o.space === space)) {
    _orphans = _orphans.filter((o) => o.space !== space)
    writeOrphans()
  }
  // The puts the PDS answered while the clear was out may have landed after
  // it (afterSpacePut): what they wrote goes too, once the discard is done.
  const late = _putsDuringClear.get(space) || []
  _putsDuringClear.delete(space)
  let n = 0
  try {
    n = await outbox.discardSpace(did, space, { before })
  } catch {}
  if (gen !== sessionGen) return n
  for (const p of late) undoSpacePut(space, p.collection, p.rkey)
  setSync(heldSync())
  await bumpPending()
  return n
}

// What the session's sign-in covers, as the held space ops last saw it: a
// change (a new sign-in's capabilities) lets them try again.
let _lastSpaceCaps = null
subscribeSpaces(() => {
  if (!agent || !did) return
  const st = getSpaceState()
  // Your records in a space were cleared here: what this device holds of
  // them goes (forgetSpaceRecords).
  for (const [space, at] of Object.entries(st.cleared || {})) {
    if (_clearedSeen.get(space) === at) continue
    _clearedSeen.set(space, at)
    forgetSpaceRecords(space, Number(at) || Date.now()).catch(() => {})
  }
  // A clear that began or ended (item 8): while one is out, the drain sends
  // nothing into that space; once it is over, what it left is drained (a
  // clear that failed sends its ops after all; one that went discarded them,
  // and its late puts were handled above).
  const clearing = st.clearing || {}
  let clearEnded = false
  for (const space of [..._clearingSeen.keys()]) {
    if (clearing[space]) continue
    _clearingSeen.delete(space)
    _putsDuringClear.delete(space)
    clearEnded = true
  }
  for (const [space, at] of Object.entries(clearing)) _clearingSeen.set(space, at)
  if (clearEnded) scheduleFlush()
  const caps = JSON.stringify(st.capabilities?.spaceTypes || null)
  if (_lastSpaceCaps !== null && caps !== _lastSpaceCaps && _heldSpaceOps.size) {
    // A new sign-in: everything held for what the sign-in covered is tried
    // again (a group closed to you stays held: that's the group's word).
    releaseHeld((h) => h.why !== 'closed')
  }
  _lastSpaceCaps = caps
  // A group that read open again lets its held writes go (those held for a
  // closed group, or for a read refused for the sign-in or the host), and
  // writes that waited for a space's first read go once it has an answer.
  releaseHeld(heldNoLonger)
  if (_waitingSpaces.size && [..._waitingSpaces].some((sp) => spaceWriteState(sp) !== 'unread')) {
    _waitingSpaces.clear()
    scheduleFlush()
  }
  refreshHeldMarks()
  if (st.status === 'checking') return
  const key = spaceKey(st)
  if (key === _lastSpaceKey) return
  const first = _lastSpaceKey === null
  _lastSpaceKey = key
  // Nothing to fold in on the first settle if there are no spaces: the load
  // already running covers it.
  if (first && !allSpaceUris().length) return
  // After a whole load, the lists of your challenges and participations
  // stand for the space set it merged, not this one, until a load merges it
  // (`spacesBehind`, ownRecords.js#ownRecordsState's `spaces`): status stays
  // 'ready' with that load's `loadedAt` meanwhile (final sweep S6, rule 9).
  // Offline no load runs, and the snapshot stands (offline first).
  if (state.loadedAt && key !== _appliedSpaceKey && isOnline()) set({ spacesBehind: 'wait' })
  // A load still on its way to its merge folds the new set in; if it is
  // thrown away as stale, loadPendingSpaces loads again.
  if (_spaceMergeAhead > 0) {
    _pendingSpaceKey = key
    return
  }
  load()
})

// `read` collects, per space, the tracker collections this load read (for
// stopClock). A collection that wasn't read whole keeps the records the
// store already holds for it in that space (with any the read did bring
// laid over them), whatever the reason, for as long as the space is in the
// set, and marks the result `partial` (the first-run gate must not see an
// account whose space trackers didn't read as empty). How a collection
// failed says how long the load stays partial: a failure for now
// ('transient', or no word on it) for as long as it lasts; a refusal
// ('definite') until the space has had SPACE_FAIL_LIMIT such loads in a row
// (`_spaceFailStreak`). A listing cut at its page cap (`truncated`) counts
// as not read, and cuts its space's entries (trimmedDay). A space whose type
// this sign-in doesn't cover isn't read at all (uncoveredBundle). `startedAt`:
// when the load began, so a space cleared since (forgetSpaceRecords) reads as
// empty.
const SPACE_TRACKER_COLLECTIONS = svc.TRACKER_SUBSTRATES.map((s) => svc.TRACKER_COLLECTIONS[s])
const SPACE_COLLECTIONS_READ = [...SPACE_TRACKER_COLLECTIONS, svc.TRACKER_COLLECTIONS.entry, svc.TRACKER_COLLECTIONS.folder, svc.TRACKER_COLLECTIONS.challenge, svc.TRACKER_COLLECTIONS.challengeParticipant]
// item 7: a space whose type this sign-in doesn't cover (spaceStore
// #spaceTypeCovered) would refuse each of its reads (a 403 apiece, up to ten
// per space per load), so none is made. Nothing of it is read: what the
// store holds there stays, held ('not-granted': heldCodeFor), as under a
// definite no for spaces as a whole, and like that no it doesn't make the
// load partial (it is an answer, not a read that failed). A sign-in that
// comes to cover it changes the space key (spaceKey), so it is read then.
const uncoveredBundle = (space) => ({ space, trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [], failed: [...SPACE_COLLECTIONS_READ], failedWhy: {}, truncated: [], uncovered: true })
// A tracker's entries, the store's with the read's laid over them by rkey.
function mergeEntriesByRkey(kept = [], read = []) {
  const byRkey = new Map()
  for (const e of kept) byRkey.set(e.rkey || e.uri, e)
  for (const e of read) byRkey.set(e.rkey || e.uri, e)
  return [...byRkey.values()].sort(byEntryTime)
}
async function mergeSpaceData(base, read = null, early = new Map(), startedAt = 0) {
  const spaceState = getSpaceState()
  const mergedKey = spaceKey(spaceState)
  // Not known yet whether spaces work (the probe is still out, or got no
  // answer): keep the space records the store already holds. Dropping them
  // would empty every space tracker from the screen and the snapshot until
  // the probe settles and reloads.
  const unknown = spaceState.status === 'idle' || spaceState.status === 'checking' || (!spaceState.supported && spaceState.reason == null)
  if (unknown) return { ...withHeldSpaceRecords(base), entriesRead: [], unread: null, spaceKey: mergedKey }
  // A definite no (this sign-in doesn't cover spaces, the sign-in server or
  // the account's host refused them, this app's server has them off) says
  // nothing about the records themselves: they weren't read, not found
  // gone. So this device keeps what it had, as the held lane keeps writes
  // into a space it can't reach, and marks each one `held` (the reason) so
  // no screen takes it for a fresh read. A sign-in that covers spaces reads
  // them afresh and the mark goes.
  if (!spaceState.supported) return { ...withHeldSpaceRecords(base), entriesRead: [], unread: new Map(), spaceKey: mergedKey }
  const uris = allSpaceUris()
  if (!uris.length) return { ...base, entriesRead: [], unread: new Map(), spaceKey: mergedKey }

  let bundles = []
  try {
    bundles = await Promise.all(uris.map((uri) => (!typeCovered(uri) ? uncoveredBundle(uri) : early.get(uri) || spaceSvc.loadSpaceBundle(agent, did, uri))))
  } catch {
    // loadSpaceBundle never throws; if it did, nothing was read: every
    // space keeps what the store holds, for as long as it lasts.
    return { ...withHeldSpaceRecords(base), partial: true, listsUnsure: true, entriesRead: [], unread: new Map(uris.map((uri) => [uri, new Set(SPACE_COLLECTIONS_READ)])), spaceKey: mergedKey }
  }

  const trackers = [...base.trackers]
  const folders = [...base.folders]
  const challenges = [...base.challenges]
  const participations = [...base.participations]
  const entriesByTracker = { ...base.entriesByTracker }
  const C = svc.TRACKER_COLLECTIONS
  let partial = false
  // A challenge or participation listing in some space cut short or failed
  // for now (load's `spacesBehind`: the lists of yours aren't whole).
  let listsUnsure = false
  // The spaces whose entries this load read whole (the trimmed snapshot's
  // cut), and those it listed only in part.
  const entriesRead = []
  const entriesCut = []
  const unread = new Map()
  for (const b of bundles) {
    // Cleared here after this load began: its read predates the clear.
    const clearedAt = _clearedAt.get(b.space)
    if (clearedAt && clearedAt > startedAt) continue
    const failed = new Set(b.failed || [])
    const why = b.failedWhy || {}
    const cut = new Set(b.truncated || [])
    const definite = [...failed].filter((c) => why[c] === 'definite')
    let streak = _spaceFailStreak.get(b.space) || 0
    if (definite.length) streak += 1
    else if (!failed.size) streak = 0
    if (streak) _spaceFailStreak.set(b.space, streak)
    else _spaceFailStreak.delete(b.space)
    // Refused for SPACE_FAIL_LIMIT loads in a row: an answer, so the load no
    // longer waits on those collections (it isn't partial for them).
    const settled = streak >= SPACE_FAIL_LIMIT
    // Which code closed the group: the read's own when it named one
    // (failedCode), else the spaces store's, asked for when it has none.
    const named = definite.map((c) => b.failedCode?.[c]).find((code) => CLOSED_SPACE_CODES.has(code)) || null
    if (named) noteClosedCode(b.space, named)
    else if (definite.length) askClosedCode(b.space)
    else _closedAsked.delete(b.space)
    // Not read whole: kept as the store holds them, a refusal for good too
    // (item 6: never taken as empty while the space is yours).
    const holding = new Set([...cut, ...failed])
    const unsureOf = (c) => !b.uncovered && holding.has(c) && (cut.has(c) || why[c] !== 'definite' || !settled)
    const unsure = [...holding].some(unsureOf)
    // Your challenges and places there: a listing cut short or failed for
    // now (a refusal for good, a group closed to you, is an answer here: its
    // page says so).
    const listUnsure = (c) => !b.uncovered && holding.has(c) && (cut.has(c) || why[c] !== 'definite')
    if (listUnsure(C.challenge) || listUnsure(C.challengeParticipant)) listsUnsure = true
    // What the store holds in this space for a collection not read whole,
    // less what the read brought (a cut listing's records are fresh).
    const held = (list, collectionOf, readList) => {
      const fresh = new Set((readList || []).map((r) => r.uri))
      return (list || []).filter((r) => spaceOf(r) === b.space && holding.has(collectionOf(r)) && !fresh.has(r.uri))
    }
    read?.set(b.space, new Set(SPACE_TRACKER_COLLECTIONS.filter((c) => !failed.has(c) && !cut.has(c))))
    if (holding.size) {
      if (unsure) partial = true
      unread.set(b.space, holding)
    }
    trackers.push(...b.trackers, ...held(state.trackers, (t) => C[t.substrate], b.trackers))
    folders.push(...b.folders, ...held(state.folders, () => C.folder, b.folders))
    challenges.push(...b.challenges, ...held(state.challenges, () => C.challenge, b.challenges))
    participations.push(...b.participations, ...held(state.participations, () => C.challengeParticipant, b.participations))
    if (holding.has(C.entry)) {
      for (const [uri, entries] of Object.entries(state.entriesByTracker)) {
        if (spaceOfUri(uri) === b.space) entriesByTracker[uri] = entries
      }
      for (const [uri, entries] of Object.entries(b.entriesByTracker || {})) entriesByTracker[uri] = mergeEntriesByRkey(entriesByTracker[uri], entries)
      if (cut.has(C.entry)) entriesCut.push(b.space)
      continue
    }
    if (!failed.has(C.entry)) entriesRead.push(b.space)
    for (const [uri, entries] of Object.entries(b.entriesByTracker || {})) {
      entriesByTracker[uri] = entries
    }
  }
  // Same ordering rule as loadAllTrackers, applied to the union.
  trackers.sort(byNewest)
  return { trackers, entriesByTracker, folders, challenges, participations, partial, listsUnsure, entriesRead, entriesCut, unread, spaceKey: mergedKey }
}

// A public-repo load plus the space records already in the store (see
// mergeSpaceData); load() marks them held (withHeldMarks).
function withHeldSpaceRecords(base) {
  const held = (list) => (list || []).filter((r) => spaceOf(r))
  const entriesByTracker = { ...base.entriesByTracker }
  for (const [uri, entries] of Object.entries(state.entriesByTracker)) {
    if (isSpaceUri(uri)) entriesByTracker[uri] = entries
  }
  return {
    trackers: [...base.trackers, ...held(state.trackers)].sort(byNewest),
    entriesByTracker,
    folders: [...base.folders, ...held(state.folders)],
    challenges: [...base.challenges, ...held(state.challenges)],
    participations: [...base.participations, ...held(state.participations)],
  }
}

// ---- held: what this session can't write ----
// A record in a space this session can't write carries `held: <code>`, so
// no screen offers a write there as if it would land (interface item 1):
//   - the capability codes, under a definite no for spaces as a whole: the
//     probe's reason ('env-off' | 'not-granted' | 'refused' | 'pds' |
//     'scope'), and 'not-granted' for a space type this sign-in doesn't
//     cover;
//   - per space, what spaceStore#spaceHeldCode says: a group closed to you
//     ('not-member' | 'closed-to-members' | 'deleted' | 'deactivated' |
//     'unknown-host' | 'app-refused' | 'version'), from a read this session
//     or the refusal this device cached (so a cold launch marks it at
//     once), or 'scope' | 'unsupported' (this session's read was refused
//     for the sign-in or the host);
//   - 'unreachable', for a record this store kept because the last load
//     couldn't read its collection in that space whole (a failure for now,
//     a listing cut at its cap, a refusal for good with no closed code
//     known, as in your private space: `_spaceUnread`); a tracker also takes it
//     when its entries weren't read. It shows as this device last had it,
//     and what you change still goes (utils/spacesView.js#heldKind 'stale').
// A space nothing has read yet this session carries no other mark.
// Trackers, folders, challenges and participations are marked; entries go
// by their tracker's.
function heldCodeFor(space) {
  if (!space) return null
  const st = getSpaceState()
  if (st.status === 'idle' || st.status === 'checking') return null
  if (!st.supported) return st.reason || null
  if (!spaceTypeCovered(parseSpaceUri(space)?.type)) return 'not-granted'
  return spaceHeldCode(space)
}
// The collections a record of each slice was read from (a tracker's own
// collection, and its entries').
const C_HELD = svc.TRACKER_COLLECTIONS
const HELD_COLLECTIONS = {
  trackers: (r) => [C_HELD[r.substrate], C_HELD.entry],
  folders: () => [C_HELD.folder],
  challenges: () => [C_HELD.challenge],
  participations: () => [C_HELD.challengeParticipant],
}
function markHeld(list, slice) {
  if (!Array.isArray(list)) return list
  // The spaces store hasn't painted its cache yet (the boot effect paints it
  // next): a closed group's mark stands meanwhile, nothing else is known.
  const idle = getSpaceState().status === 'idle'
  const collectionsOf = HELD_COLLECTIONS[slice] || (() => [])
  const codes = new Map()
  let changed = false
  const out = list.map((r) => {
    const sp = spaceOf(r)
    if (!sp) return r
    let code
    if (idle) code = CLOSED_SPACE_CODES.has(r.held) ? r.held : null
    else {
      if (!codes.has(sp)) codes.set(sp, heldCodeFor(sp))
      code = codes.get(sp)
      const unread = _spaceUnread.get(sp)
      if (!code && unread && collectionsOf(r).some((c) => unread.has(c))) code = 'unreachable'
    }
    if ((r.held || null) === code) return r
    changed = true
    if (code) return { ...r, held: code }
    const { held: _held, ...rest } = r
    return rest
  })
  return changed ? out : list
}
const HELD_SLICES = ['trackers', 'folders', 'challenges', 'participations']
function withHeldMarks(slices) {
  for (const k of HELD_SLICES) if (slices[k]) slices[k] = markHeld(slices[k], k)
  return slices
}
// The spaces store learnt something (a read, a host's answer, a new
// sign-in): the marks follow at once, without a load.
function refreshHeldMarks() {
  const patch = {}
  for (const k of HELD_SLICES) {
    const next = markHeld(state[k], k)
    if (next !== state[k]) patch[k] = next
  }
  if (Object.keys(patch).length) {
    set(patch)
    persist()
  }
}

export const refresh = resync

// ---- auto-tracking sync (materialize connected sources into real entries) ----
//
// A connected tracker's datapoints are REAL to.atpota.tracker.entry records so
// they persist and flow to the AppView/firehose like manual logs. We reconcile
// rather than blindly rewrite: read the source collection, derive one value per
// day, and enqueue only the diffs (new/changed days as puts, vanished days as
// deletes). Deterministic per-day rkeys make it idempotent; only entries we own
// (value.auto === true) are ever overwritten or removed — manual logs are safe.

const _syncing = new Set() // tracker URIs with an in-flight sync (de-dupe)
// What a connected tracker's last forward sync couldn't do (state
// .connectionNotes, useConnectionNote): 'uncounted', or null to clear it.
function noteConnection(uri, note) {
  if (!uri || (state.connectionNotes[uri] || null) === (note || null)) return
  const next = { ...state.connectionNotes }
  if (note) next[uri] = note
  else delete next[uri]
  set({ connectionNotes: next })
}
/**
 * The note on a connected tracker's last forward sync, for its page and its
 * settings: 'uncounted' when it counts distinct values over more records
 * than one read takes, so it couldn't tell which are new and counted
 * nothing; 'undated' when its day comes from another field ("Day from") and
 * there are more records than one read takes, so no day's count is known
 * whole and nothing was counted; null otherwise. Kept for this launch only.
 */
export function useConnectionNote(trackerUri) {
  return useSyncExternalStore(subscribe, () => (trackerUri && state.connectionNotes[trackerUri]) || null)
}
// A tracker that exists and wasn't deleted this session: a sync that finds it
// gone stops before it writes, or its entry puts would land over the deletes
// deleteTracker queued under the same keys and bring the entries back.
const trackerStands = (uri) => !!currentTracker(uri) && !_deletedTrackers.has(uri)
// A forward read pages back to a little before the connected day began (a
// record's own date can trail its key's time), and no further.
const FORWARD_READ_MARGIN_MS = 2 * 24 * 60 * 60 * 1000

// history=false → forward window from connection.connectedAt (default open sync).
// history=true  → whole collection (the opt-in "Backfill history" button); days
//                 before connectedAt are tagged backfill:true so feeds can hide them.
export async function syncConnectedTracker(tracker, { history = false } = {}) {
  if (!agent || !did) return { ok: false }
  const cur = currentTracker(tracker.uri) || tracker
  // Connections are Number-only (List/Dataset are TID-many-per-day; a day-rkey
  // reconcile would corrupt them). Belt-and-suspenders — create/settings gate the
  // ConnectionForm on isConnectable, so a non-Number tracker never reaches here.
  if (!isConnectable(cur)) return { ok: false }
  const conn = cur.value?.connection
  if (!conn?.collection || _syncing.has(cur.uri)) return { ok: false }
  // Its entries are still a cut snapshot's: a manual log on a day the store
  // can't see would look like a day to fill. The load that reads them syncs.
  if (scopeCut(spaceOf(cur) || 'public')) return { ok: false }
  _syncing.add(cur.uri)
  try {
    const scale = cur.value?.scale || 0
    const connectedDate = localDateOf(conn.connectedAt) || svc.todayLocalDate()
    const since = history ? null : connectedDate
    // A distinct count needs every record, to know what was seen before;
    // anything else going forward needs only the records since connecting,
    // when a record's day comes from when it was written (its key's time).
    // A day from another field ("Day from": an event's own date, say) can
    // fall after connecting on a record written long before: read them all.
    const distinct = conn.metric === 'distinct'
    const keyDated = datedByKey(conn)
    const stopBefore = history || distinct || !keyDated ? null : startOfLocalDay(connectedDate) - FORWARD_READ_MARGIN_MS
    const { records, capped, oldest } = await connSvc.listForeignRecords(agent, did, conn.collection, { stopBefore })
    // The tracker may have been deleted while we were reading the source — its
    // entry deletes are already queued, and writing now would resurrect orphaned
    // entries (our puts share the deterministic rkeys of the queued deletes).
    if (!trackerStands(cur.uri)) return { ok: false }
    // A read the page cap cut short saw only the newest records. A value
    // first seen in it may well have been seen before, so a distinct count
    // can't be worked out from it at all: nothing is written.
    if (capped && distinct) {
      if (!history) noteConnection(cur.uri, 'uncounted')
      return { ok: true, capped, changed: 0, uncounted: true }
    }
    // Nor can any day's count be when a record's day comes from another
    // field: a record the read didn't reach (an older key) can fall on any
    // day (F1-1). Nothing is rewritten or deleted, nor any day put up.
    if (capped && !keyDated) {
      if (!history) noteConnection(cur.uri, 'undated')
      return { ok: true, capped, changed: 0, uncounted: true, undated: true }
    }
    // It counted: a note from an earlier sync no longer stands.
    noteConnection(cur.uri, null)
    // Otherwise the days on or before the last one it reached may be missing
    // records: they are neither rewritten (a partial count) nor deleted.
    const floor = capped ? partialReadFloor(oldest, conn) : null
    const whole = (date) => !floor || date > floor
    const derived = deriveEntries(records, conn, scale, { since }) // [{ value:{date,value} }]
    const derivedByDate = new Map(derived.map((e) => [e.value.date, e.value.value]))

    // Existing entries for this tracker, split into manual (never touched) + auto.
    const existing = state.entriesByTracker[cur.uri] || []
    const manual = existing.filter((e) => !e.value?.auto)
    const manualDates = new Set(manual.map((e) => e.value?.date))
    const autoByDate = new Map(existing.filter((e) => e.value?.auto).map((e) => [e.value.date, e]))

    const puts = [] // { date, value, backfill }
    const deletes = [] // date
    for (const [date, value] of derivedByDate) {
      // A manually-logged day shares the deterministic rkey — writing the derived
      // value would silently overwrite the user's own log, so leave it alone.
      if (manualDates.has(date) || !whole(date)) continue
      const prev = autoByDate.get(date)
      if (!prev || Number(prev.value?.value) !== Number(value)) {
        puts.push({ date, value, backfill: date < connectedDate })
      }
    }
    // Deletions reconcile source removals, only for days the read saw whole.
    // Going forward that is the window since connecting (the read pages back
    // to it, and the days before are left alone). A backfill that read the
    // WHOLE collection has seen every day, so it recounts the past: an auto
    // day that no longer counts (the conditions or what it counts changed
    // since it was brought in) goes, as it would now.
    for (const [date] of autoByDate) {
      if (!history && date < connectedDate) continue // pre-connect history: leave alone
      if (!whole(date)) continue
      if (!derivedByDate.has(date)) deletes.push(date)
    }

    if (!puts.length && !deletes.length) return { ok: true, capped, changed: 0 }

    // Build the new local entry list (optimistic) + the durable ops, queued in
    // one go below.
    const collection = svc.TRACKER_COLLECTIONS.entry
    const space = spaceOf(cur)
    const nextAuto = new Map(autoByDate)
    const ops = []
    for (const d of deletes) {
      nextAuto.delete(d)
      ops.push({ type: 'delete', collection, rkey: await deterministicEntryRkey(cur.uri, d), space })
    }
    for (const { date, value, backfill } of puts) {
      const rkey = await deterministicEntryRkey(cur.uri, date)
      const record = {
        $type: collection,
        tracker: cur.uri,
        // Connections are Number-only, so the substrate is a constant here — hardcode
        // it rather than read a renamed field (offline-minor: no dependence on cur.substrate).
        trackerKind: 'number',
        date,
        value,
        visibility: cur.value?.visibility || 'unlisted',
        auto: true,
        // Truthful createdAt so timelines order by the datapoint's day, not sync time.
        createdAt: `${date}T12:00:00.000Z`,
      }
      if (backfill) record.backfill = true
      nextAuto.set(date, { rkey, value: record })
      ops.push({ type: 'put', collection, rkey, record, space: inferSpace(collection, record) })
    }
    // Deleted while the keys were worked out: stop before anything is written.
    // From here to the state change nothing awaits, so a delete can't slip in.
    if (!trackerStands(cur.uri)) return { ok: false }
    // A background sync into a group closed to you writes nothing, and says
    // nothing (it runs after every load).
    if (space && isSpaceClosed(space)) return { ok: false, refused: 'closed' }
    const merged = [...manual, ...nextAuto.values()].sort(byEntryTime)
    set({ entriesByTracker: { ...state.entriesByTracker, [cur.uri]: merged } })
    persist()
    await enqueueOps(ops)
    return { ok: true, capped, changed: puts.length + deletes.length }
  } catch {
    return { ok: false } // transient — next resync retries
  } finally {
    _syncing.delete(cur.uri)
  }
}

// Forward-sync every connected tracker (called after each load), a few at a time.
//
// F1-6: a source is a collection of your own public repo (listForeignRecords
// reads `repo: did`; nothing reads another account's or a space's), so the
// repo head covers it. A load that found the head where its last whole read
// left it (`unchanged`) skips the sync of each tracker whose last forward
// sync finished ok at that head, with the connection as it is now
// (`_connSyncedAt`); any other sync runs, a failed one included (it is
// tried again on the next resync). A tracker in a space keeps syncing every
// time: its entries live in the space, which the head doesn't cover.
const SYNC_CONCURRENCY = 3
const _connSyncedAt = new Map() // tracker uri -> `${rev}|${connection}`
const connStamp = (rev, tracker) => `${rev}|${JSON.stringify(tracker?.value?.connection || null)}`
async function syncAllConnections(trackers, { head = null, unchanged = false } = {}) {
  const queue = (trackers || []).filter(hasConnection).filter((t) => !(unchanged && head && !spaceOf(t) && _connSyncedAt.get(t.uri) === connStamp(head, t)))
  const gen = sessionGen
  const worker = async () => {
    while (queue.length) {
      const t = queue.shift()
      const res = await syncConnectedTracker(t, { history: false })
      if (gen !== sessionGen) return
      if (head && res?.ok) _connSyncedAt.set(t.uri, connStamp(head, t))
      else _connSyncedAt.delete(t.uri)
    }
  }
  await Promise.all(Array.from({ length: Math.min(SYNC_CONCURRENCY, queue.length) }, worker))
}

// Recompute one connected tracker after connecting/editing (forward window).
export function refreshConnection(tracker) {
  return syncConnectedTracker(tracker, { history: false })
}

// The opt-in "Backfill history" action: pull the whole source collection,
// materialize pre-connection days (tagged backfill), and stamp backfilledAt.
export async function backfillConnectedTracker(tracker) {
  const res = await syncConnectedTracker(tracker, { history: true })
  // Stamped only when the past was counted, and only on a tracker still
  // here: deleted meanwhile, a put of it would bring it back.
  const cur = currentTracker(tracker.uri)
  if (res?.ok && !res.uncounted && cur && trackerStands(cur.uri)) await updateTracker(cur, { connection: { ...cur.value?.connection, backfilledAt: nowIso() } })
  return res
}

// Backfill + say what happened. Shared by the create flow's "import past
// history", the connection editor's same toggle, and the Backfill now button,
// so all three report one result in one wording.
export async function backfillWithFeedback(tracker) {
  const res = await backfillConnectedTracker(tracker)
  if (!res?.ok) {
    // Unlike a log, an import can't ride the outbox — it has to READ the source
    // collection first, so offline it simply hasn't happened yet.
    pushToast(
      isOnline() ? 'Couldn’t bring in past history. Try again.' : 'Bringing in past history needs a connection. Try again when you’re back online.',
      'error',
    )
    return res
  }
  if (res.uncounted) {
    pushToast(res.undated ? 'There are too many records to read them all, so nothing was brought in.' : 'There are too many records to tell which ones are new, so nothing was brought in.', 'info')
    return res
  }
  pushToast(
    res.changed
      ? `Brought in ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ', from your latest records only' : ''}.`
      : 'Nothing new to bring in.',
    'success',
  )
  return res
}

// One-off preview for the connection editor (no store mutation).
export function previewConnection(connection, scale = 0) {
  if (!agent || !did || !connection?.collection) return Promise.resolve(null)
  return connSvc.previewConnection(agent, did, connection, scale)
}
// Collections present in the user's repo, for the connection picker (null when the read failed).
export function fetchRepoCollections() {
  if (!agent || !did) return Promise.resolve([])
  return connSvc.listRepoCollections(agent, did)
}
// Sample fields from a collection, for the condition builder's field suggestions.
export function fetchSampleFields(collection) {
  if (!agent || !did || !collection) return Promise.resolve({ sample: null, fields: [] })
  return connSvc.fetchSampleFields(agent, did, collection)
}

// ---- outbox flush ----
// A 401 that's about the session: an expired app session
// (FRONTEND_SESSION_INVALID) or a dead PDS grant (OAUTH_SESSION_MISSING) stops
// the drain with every op still queued, and the auth client raises its
// `needsSignIn` flag for the shell (oauth-client-backend.js tags both codes).
// Signing in again as the same account drains the queue. Dropping on those
// would throw away every change made since the session lapsed. Any other 401
// is about the record (a space write the PDS refuses a removed member, say),
// like a 403: retrying it would hold every op queued behind it forever.
function retryable(e) {
  if (!isOnline()) return true
  if (!e) return true
  if (e.code === 'FRONTEND_SESSION_INVALID' || e.code === 'OAUTH_SESSION_MISSING' || e.code === 'VALIDATION_TRANSIENT_ERROR') return true
  if (e.status == null) return true // fetch threw (offline / network)
  if (e.status >= 500 || e.status === 429 || e.status === 408) return true
  return false
}

// The dropped-write toast, said once however many ops it was (spec §7: one
// fact, one place): a pass counts its dropped puts, and a pass that drops
// more while that toast is still up replaces it with the running count.
// `uris` is the refused trackers it counts (claimRefused takes one back out).
let _dropped = { id: 0, count: 0, uris: [] }
const droppedWords = (count) => (count === 1 ? 'A change couldn’t be saved and was reverted.' : `${count} changes couldn’t be saved and were reverted.`)
function sayDropped(n, uris = []) {
  if (!n) return
  const up = !!_dropped.id && toastShowing(_dropped.id)
  const count = (up ? _dropped.count : 0) + n
  if (up) dismissToast(_dropped.id)
  _dropped = { id: pushToast(droppedWords(count), 'error'), count, uris: [...(up ? _dropped.uris : []), ...uris] }
}

// ---- refused writes ----
// A put to one of the tracker collections that the server turned down for
// good (a 4xx: the drain dropped it, then the reload put the server's copy
// back), by outbox key → the tracker's at:// URI. A new tracker refused that
// way is simply gone after the reload, so its page and its settings can say
// it wasn't saved (state.refused, wasRefused) instead of that it may have
// been deleted, and claim the toast for it so it isn't said twice
// (claimRefused, useClaimRefused). Cleared on sign-out; a later put to the
// same record that lands takes it off, and so does deleting the tracker
// (forgetRefused: its page then says it's gone).
const TRACKER_RECORD_COLLECTIONS = new Set(svc.TRACKER_SUBSTRATES.map((s) => svc.TRACKER_COLLECTIONS[s]))
const _refused = new Map() // op key -> uri
// Trackers deleted this session (uri). A put of one still in flight when it
// was deleted, and refused after, stands for nothing: the tracker is gone
// either way. Tracker rkeys are TIDs, never reused, so a uri can't come back.
const _deletedTrackers = new Set()
// The refusals a screen has claimed (uri): the drain leaves them out of the
// dropped-write toast. A new refusal of the same uri needs a new claim.
const _claimed = new Set()
const opUri = (op) => (op.space ? buildSpaceRecordUri(op.space, op.did, op.collection, op.rkey) : svc.buildAtUri(op.did, op.collection, op.rkey))

// The drain dropped `op` for good: note it if it was a tracker put. → its uri, or null.
function noteRefused(op) {
  if (op.type !== 'put' || !TRACKER_RECORD_COLLECTIONS.has(op.collection)) return null
  const uri = opUri(op)
  if (!uri || _deletedTrackers.has(uri)) return null
  _refused.set(op.key, uri)
  _claimed.delete(uri)
  set({ refused: [...new Set(_refused.values())] })
  return uri
}
// The drain wrote a put: a refusal noted for that record no longer stands.
function clearRefused(op) {
  const uri = _refused.get(op.key)
  if (!uri) return
  _refused.delete(op.key)
  _claimed.delete(uri)
  set({ refused: [...new Set(_refused.values())] })
}

// The tracker was deleted: a refusal noted for it no longer stands.
function forgetRefused(uri) {
  if (uri) _deletedTrackers.add(uri)
  const keys = [..._refused].filter(([, u]) => u === uri).map(([key]) => key)
  if (!keys.length) return
  for (const key of keys) _refused.delete(key)
  _claimed.delete(uri)
  set({ refused: [...new Set(_refused.values())] })
}

/** Did the server turn down a write of this tracker for good this session? */
export function wasRefused(uri) {
  return !!uri && state.refused.includes(uri)
}

/**
 * A screen that says itself that this tracker wasn't saved claims its
 * refusal, so the dropped-write toast doesn't say it again: a toast already
 * up counts one change fewer (and goes when that was the only one), and a
 * pass still running leaves it out. Claim only while the screen says so.
 * → true when `uri` stands refused.
 */
export function claimRefused(uri) {
  if (!wasRefused(uri)) return false
  _claimed.add(uri)
  const i = _dropped.uris.indexOf(uri)
  if (i < 0) return true
  const uris = _dropped.uris.filter((_, j) => j !== i)
  const count = _dropped.count - 1
  if (!toastShowing(_dropped.id)) {
    _dropped = { id: 0, count: 0, uris: [] }
    return true
  }
  dismissToast(_dropped.id)
  _dropped = count > 0 ? { id: pushToast(droppedWords(count), 'error'), count, uris } : { id: 0, count: 0, uris: [] }
  return true
}

/** While `active` (the screen is saying this tracker wasn't saved), claim each refusal of `uri`. */
export function useClaimRefused(uri, active = true) {
  const refused = useSyncExternalStore(subscribe, () => state.refused)
  useEffect(() => {
    if (active) claimRefused(uri)
  }, [uri, active, refused])
}

let _flushP = null
let _flushTimer = null
function scheduleFlush() {
  if (_flushTimer) return
  _flushTimer = setTimeout(() => {
    _flushTimer = null
    flush()
  }, 200)
}

// Drain the outbox. RE-ENTRANT CALLERS GET THE IN-FLIGHT PROMISE, not a no-op:
// resync() does `await flush()` before load() precisely so a just-started clock's
// write lands on the PDS before load() reads it back. A boolean guard made that
// awaited flush return immediately whenever a background flush was mid-write, so
// load() ran concurrently, read a stale timer-less repo, and stopped the running
// clock. Returning the live promise makes `await flush()` actually wait. (Ops
// enqueued after this flush's snapshot are covered by load()'s outbox
// reconciliation and the next scheduled flush.)
//
// One drain at a time across tabs and windows (an installed app beside a
// browser tab share the outbox): the Web Locks API, where the browser has
// it. A tab that finds another draining doesn't wait on it (a write stuck in
// flight there would hold this tab's load too): that drain picks up what is
// queued, and this tab tries again shortly in case it stops.
export function flush() {
  if (!agent || !did) return Promise.resolve()
  if (_authHold) return _authHold.then((ok) => (ok ? flush() : undefined))
  if (_flushP) return _flushP
  const locks = typeof navigator !== 'undefined' && navigator.locks && typeof navigator.locks.request === 'function' ? navigator.locks : null
  const run = locks
    ? locks.request(`tracker-outbox-${did}`, { ifAvailable: true }, (lock) => {
        if (lock) return _drainOutbox()
        scheduleRetry(LOCKED_RETRY_MS)
        return undefined
      })
    : _drainOutbox()
  const p = Promise.resolve(run).finally(() => {
    if (_flushP === p) _flushP = null
  })
  _flushP = p
  return p
}

// ---- trying again after a failure for now ----
// A 5xx, 429 or 408, a network error while the device says it's online, or
// a transient validation error leaves its lane queued. Nothing else would
// drain it while the app stays open and online (no 'online' event comes,
// and the foreground resync needs a visibility change), so a retry is
// scheduled: 5 seconds, doubling to 5 minutes, and back to 5 seconds after
// a pass that stops on nothing. Each lane keeps its own wait and timer
// ('public', 'space'): a space read that keeps getting no answer grows the
// space lane's wait, never the public lane's, so a public write that fails
// for now is tried again on its own clock, not when the space's long wait
// runs out. Whichever fires drains both lanes.
const RETRY_MIN_MS = 5 * 1000
const RETRY_MAX_MS = 5 * 60 * 1000
const LOCKED_RETRY_MS = 3 * 1000
const _retry = { public: { delay: 0, timer: null }, space: { delay: 0, timer: null } }
function scheduleRetry(ms = null, lane = 'public') {
  const r = _retry[lane] || _retry.public
  if (r.timer || !agent || !did) return
  const delay = ms ?? (r.delay = Math.min(RETRY_MAX_MS, r.delay ? r.delay * 2 : RETRY_MIN_MS))
  r.timer = setTimeout(() => {
    r.timer = null
    if (isOnline()) flush().catch(() => {})
  }, delay)
}
// Signed in again (a lapsed session), the network back, or nothing stopped
// in that lane: its next failure starts from the shortest wait.
function resetRetry(lane) {
  if (_retry[lane]) _retry[lane].delay = 0
}
function clearRetries() {
  for (const r of Object.values(_retry)) {
    if (r.timer) clearTimeout(r.timer)
    r.timer = null
    r.delay = 0
  }
}

// ---- the space lane (atproto Spaces) ----
// Space ops drain in a lane of their own: a space op that fails for now (a
// 5xx, a host that's down) stops only the space ops queued behind it, never
// the public ones, and the other way round. A space op the session can't
// write at all (its sign-in doesn't cover that space type, or the host
// answers that it doesn't serve spaces) is HELD: kept in the outbox, not
// dropped, and not sent again this session (a held op would fail the same
// way each pass), until a new sign-in's capabilities change. While any are
// held, the sync words say so (syncStore `held`, app/SyncStatus.jsx): a new
// sign-in drains them.
//
// Two more reasons a space op waits (D1), both kept in the outbox, never
// dropped: a put into a group that is closed to you (spaceStore
// #isSpaceClosed: not a member any more, deleted, switched off, …) is held
// ('closed') until a read says the group is open again, and every op into a
// group someone else runs that nothing has read yet this session waits
// (unsent, still counted as to sync) while spaceStore#confirmSpace reads it:
// a cold device never writes into a group it hasn't confirmed. A deletion
// into a closed group still goes (it tidies your own copy there).
const _heldSpaceOps = new Map() // op key -> { id, why: 'caps' | 'closed' | 'read', space, code }
// The spaces with ops waiting on their first read this session.
const _waitingSpaces = new Set()
// A sign-in that doesn't cover the write, or a host (or this app's server)
// that doesn't serve spaces: the same write fails the same way until that
// changes, and dropping it would lose data that exists nowhere else.
const HELD_SPACE_CODES = new Set(['ScopeMissingError', 'InsufficientScope', 'MethodNotImplemented', 'XRPCNotSupported', 'NotImplemented'])
function holdsSpaceOp(e) {
  if (!e) return false
  return HELD_SPACE_CODES.has(e.code) || e.status === 501 || (e.status === 403 && /missing required scope/i.test(String(e.message || '')))
}
// I6: why each held op waits, as syncStore#heldWords words it (`code`):
// 'not-granted' or 'scope' (a new sign-in can cover it), 'closed' (its
// group is closed to you), 'env-off' (this app's server has spaces off),
// 'refused' (the sign-in server doesn't allow them), 'pds' (the account's
// host doesn't serve them), 'unsupported' (the host refused this space's
// read). A space type this sign-in doesn't cover: the spaces check's own
// reason when it has one, else what the sign-in's capabilities say.
function capsHoldCode() {
  const st = getSpaceState()
  if (!st.supported && st.reason) return st.reason
  const caps = st.capabilities || {}
  if (caps.spacesEnv === false) return 'env-off'
  if (caps.spacesRefused) return 'refused'
  return 'not-granted'
}
// A write the host answered it can't take: the sign-in doesn't cover it
// ('scope'), or the host doesn't serve spaces ('pds').
const errorHoldCode = (e) => (e?.code === 'ScopeMissingError' || e?.code === 'InsufficientScope' || e?.status === 403 ? 'scope' : 'pds')
const isHeld = (op) => _heldSpaceOps.get(op.key)?.id === op.id
// A hold whose reason a later read took away: 'closed' once the group isn't
// closed to you, 'read' (this session's read of the space was refused for
// the sign-in or the host) once a read of it says otherwise.
const heldNoLonger = (h) => (h.why === 'closed' && !isSpaceClosed(h.space)) || (h.why === 'read' && spaceWriteState(h.space) !== 'held')
// The ops waiting to sync, less the held ones (they're said apart).
const pendingCount = (n) => Math.max(0, (Number(n) || 0) - _heldSpaceOps.size)
// The held counts as syncStore takes them: `held` all of them (heldWords),
// `heldClosed` the ones held because their group is closed to you, which
// signing in again won't save.
function heldSync() {
  let closed = 0
  const heldWhy = {}
  for (const h of _heldSpaceOps.values()) {
    const code = h.why === 'closed' ? 'closed' : h.code || 'not-granted'
    if (code === 'closed') closed++
    heldWhy[code] = (heldWhy[code] || 0) + 1
  }
  return { held: _heldSpaceOps.size, heldClosed: closed, heldWhy }
}
// Let held ops go (those `which` picks) and drain again.
function releaseHeld(which) {
  let n = 0
  for (const [key, h] of _heldSpaceOps) {
    if (!which(h)) continue
    _heldSpaceOps.delete(key)
    n++
  }
  if (!n) return
  bumpPending()
  setSync(heldSync())
  scheduleFlush()
}

async function _drainOutbox() {
  if (!isOnline()) {
    setSync({ online: false })
    return
  }
  // The account this drain is for: a sign-out mid-drain stops it.
  const gen = sessionGen
  const ops = await outbox.getOps(did)
  if (gen !== sessionGen) return
  // A held op that was replaced (a newer edit under its key) or went is
  // held no longer: the newer one is tried once.
  const live = new Map(ops.map((o) => [o.key, o.id]))
  for (const [key, h] of _heldSpaceOps) if (live.get(key) !== h.id || heldNoLonger(h)) _heldSpaceOps.delete(key)
  _waitingSpaces.clear()
  setSync({ pending: pendingCount(ops.length), ...heldSync(), syncing: ops.length > _heldSpaceOps.size, online: true })
  let reload = false
  // The space URIs the puts this pass dropped under the leak rule named.
  const leaked = []
  // The puts this pass threw away: a refused tracker's uri, else null.
  const dropped = []
  // What this pass threw away (sayDropped; less what a screen has claimed
  // meanwhile), then the reload that puts the PDS copy back. Also on the way
  // out when a later op stops the pass to retry.
  const settle = () => {
    const said = dropped.filter((uri) => !uri || !_claimed.has(uri))
    sayDropped(said.length, said.filter(Boolean))
    if (leaked.length) pushToast(leakWords('drained', leaked), 'error')
    if (reload) load()
  }
  // Each lane stops at its first op that fails for now; the other goes on.
  let publicStopped = false
  let spaceStopped = false
  // Ops into a space nothing has read yet this session, skipped this pass.
  let waiting = 0
  // Ops a clear of their space voided, or that wait while one is out.
  let clearSkipped = 0
  const hold = (op, why, code) => {
    _heldSpaceOps.set(op.key, { id: op.id, why, space: op.space, code })
    setSync(heldSync())
  }
  for (const op of ops) {
    if (gen !== sessionGen) return
    if (op.space ? spaceStopped : publicStopped) continue
    if (op.space && isHeld(op)) continue
    // Still the op this pass read? A newer edit (from this tab or another)
    // may have replaced it, or another drain written it, while earlier ops
    // were going out: the newer one is written by a later pass.
    const fresh = await outbox.getOp(op.key)
    if (gen !== sessionGen) return
    if (!fresh || fresh.id !== op.id) continue
    // item 8: your records in its space were cleared after it was queued
    // (forgetSpaceRecords is discarding it), or a clear of that space is out
    // now: it isn't sent (the clear's end drains again).
    if (op.space && (clearedOver(op) || getSpaceState().clearing?.[op.space])) {
      clearSkipped++
      continue
    }
    // A space type this session's sign-in doesn't cover: held unsent.
    if (op.space && !spaceTypeCovered(parseSpaceUri(op.space)?.type)) {
      hold(op, 'caps', capsHoldCode())
      continue
    }
    // Would the group take it? Closed to you: a put is held (a deletion
    // goes). Its read refused for the sign-in or the host: held. Not read
    // yet this session: it waits for the read (asked for below).
    if (op.space) {
      const ws = spaceWriteState(op.space)
      if (ws === 'closed' && op.type === 'put') {
        hold(op, 'closed', 'closed')
        continue
      }
      if (ws === 'held') {
        hold(op, 'read', spaceHeldCode(op.space) === 'scope' ? 'scope' : 'unsupported')
        continue
      }
      if (ws === 'unread') {
        _waitingSpaces.add(op.space)
        waiting++
        continue
      }
    }
    // The leak rule's backstop: every writer refuses to put a space URI in a
    // public record, but an op queued before one of them learned to (the
    // outbox outlives a deploy), or a writer that forgot, would publish the
    // space. It's dropped, never stripped: a record minus a field it needs is
    // worse than the last good one on the PDS.
    if (op.type === 'put' && !op.space && namesSpace(op.record)) {
      await outbox.deleteOpIf(op.key, op).catch(() => {})
      journalFlushed(op, true)
      repoMoved()
      reload = true
      leaked.push(...spaceUrisIn(op.record))
      continue
    }
    // When a space put went out (afterSpacePut), whether it answered or not.
    let sentAt = 0
    try {
      // An op carrying a `space` is a write into a permissioned repo (atproto
      // Spaces): same CRUD, a different namespace, and one extra `space` arg.
      // Coalescing and the 4xx drop are the same as a public op's; a failure
      // for now stops only its own lane, and a write the session can't make
      // at all is held (see the space lane above).
      // A check-in occurrence is merged with the PDS copy first (_occSeen).
      const occurrence = isOccurrencePut(op)
      const record = occurrence ? await mergedOccurrence(op) : op.record
      // The running clock's singleton is read first (timerPlan).
      const timer = isTimerOp(op) ? await timerPlan(op) : null
      if (gen !== sessionGen) return
      if (timer && !timer.write) {
        // Nothing to write: the singleton holds another device's clock.
      } else if (op.type === 'put') {
        if (op.space) {
          sentAt = Date.now()
          await agent.com.atproto.space.putRecord({ space: op.space, repo: did, collection: op.collection, rkey: op.rkey, record: op.record })
          if (gen === sessionGen) afterSpacePut(op, sentAt)
        } else {
          await agent.com.atproto.repo.putRecord({ repo: did, collection: op.collection, rkey: op.rkey, record })
        }
      } else if (op.space) {
        await agent.com.atproto.space.deleteRecord({ space: op.space, repo: did, collection: op.collection, rkey: op.rkey })
      } else {
        await agent.com.atproto.repo.deleteRecord({ repo: did, collection: op.collection, rkey: op.rkey })
      }
      // Only if it's still this op: an edit made while the write was in flight
      // replaced it under the same key and must stay queued.
      await outbox.deleteOpIf(op.key, op)
      // This tab's own op (another tab's can be drained here too).
      const own = journal.get(op.key)?.op.id === op.id
      journalFlushed(op)
      if (op.type === 'put') clearRefused(op)
      if (occurrence) occurrenceFlushed(op, record)
      if (timer) timerFlushed(op, timer, own)
      setSync({ pending: pendingCount(await outbox.countOps(did)) })
    } catch (e) {
      if (gen !== sessionGen) return
      if (op.space && holdsSpaceOp(e)) {
        hold(op, 'caps', errorHoldCode(e))
        continue
      }
      // A space put whose answer didn't come back (a timeout, a 5xx after
      // the host wrote it, the network gone mid-call) may have landed all the
      // same: around a clear of its space it is undone as an answered one is
      // (deleting a record that never landed is harmless).
      if (sentAt && retryable(e)) afterSpacePut(op, sentAt)
      if (retryable(e)) {
        // Leave this and the rest of its lane queued; we'll retry on
        // reconnect. A server's failure for now (a 5xx, 429, 408) stops only
        // its own lane. Offline, the network gone or the session lapsed,
        // every op would fail the same way: the pass stops.
        const whole = !isOnline() || e?.status == null || e.code === 'FRONTEND_SESSION_INVALID' || e.code === 'OAUTH_SESSION_MISSING' || e.code === 'VALIDATION_TRANSIENT_ERROR'
        if (!whole) {
          if (op.space) spaceStopped = true
          else publicStopped = true
          continue
        }
        setSync({ online: isOnline(), syncing: false })
        settle()
        // Offline, the 'online' event drains it; a lapsed session waits for
        // the sign-in. Anything else is tried again.
        if (isOnline() && e?.code !== 'FRONTEND_SESSION_INVALID' && e?.code !== 'OAUTH_SESSION_MISSING') scheduleRetry()
        return
      }
      await outbox.deleteOpIf(op.key, op) // permanent: drop
      journalFlushed(op, true)
      repoMoved()
      if (op.type === 'put') {
        reload = true
        dropped.push(noteRefused(op))
      }
    }
  }
  const left = await outbox.countOps(did)
  if (gen !== sessionGen) return
  setSync({ pending: pendingCount(left), ...heldSync(), syncing: false, online: true })
  settle()
  // The spaces whose ops waited: read each, then drain again (or later, when
  // nothing answered: the retry's wait, never a loop).
  for (const sp of _waitingSpaces) {
    confirmSpace(sp).then(
      (r) => {
        if (gen !== sessionGen) return
        if (r) scheduleFlush()
        else scheduleRetry(null, 'space')
      },
      () => {},
    )
  }
  // A timer op waits for a tracker this store hasn't loaded (timerPlan):
  // load now, unless a load is starting anyway (a resync loads after its
  // flush), and the drain goes again once it lands.
  if (_timerWantsLoad) {
    _timerWantsLoad = false
    setTimeout(() => {
      if (gen === sessionGen && !activeLoads.size) load()
    }, 0)
  }
  // A lane that stopped on a failure for now is tried again (scheduleRetry,
  // on its own wait), or sooner by the next trigger (reconnect, the next
  // write, a resync). A lane that didn't stop starts from the shortest wait.
  if (publicStopped) scheduleRetry(null, 'public')
  else resetRetry('public')
  if (spaceStopped) scheduleRetry(null, 'space')
  if (publicStopped || spaceStopped) return
  // While ops wait on a space's read, the wait before it is asked again
  // grows (scheduleRetry above): a read that keeps getting no answer is not
  // asked every few seconds for as long as it fails.
  if (!waiting) resetRetry('space')
  // Every op this pass read was written, dropped or held, so what's left
  // beyond the held ones was queued (or replaced, deleteOpIf) while it ran.
  // The flush its enqueue scheduled may have fired mid-drain and only joined
  // this one (flush() hands back the in-flight promise), so nothing else
  // would pick it up: drain again.
  if (pendingCount(left) - waiting - clearSkipped > 0) scheduleFlush()
}

async function bumpPending() {
  try {
    setSync({ pending: pendingCount(await outbox.countOps(did)) })
  } catch {
    setSync({ pending: getSync().pending })
  }
}
// A unique id per op, so the drain can tell the op it wrote from a newer one
// that replaced it under the same key (outbox.deleteOpIf).
let _opSeq = 0
const newOpId = () => `${Date.now().toString(36)}-${(++_opSeq).toString(36)}-${Math.random().toString(36).slice(2, 8)}`

// IndexedDB wouldn't keep the outbox (outbox.isDurable): changes still go
// out, but closing the app before they do loses them. Said once a session.
let _saidNotDurable = false
function sayIfNotDurable() {
  if (_saidNotDurable || typeof outbox.isDurable !== 'function' || outbox.isDurable()) return
  _saidNotDurable = true
  pushToast('This browser won’t let the app keep changes offline. Keep it open until they’ve synced.', 'info', 8000)
}

async function enqueue(op) {
  if (!op.did) return // signed out (resetTrackers): no account to queue it for
  if (!op.id) op.id = newOpId()
  repoMoved()
  // Journaled before the first await, so a load landing while the op is being
  // stored still keeps it.
  journalWrite(op)
  try {
    await outbox.addOp(op)
  } catch {
    journalForget(op)
    pushToast('Couldn’t queue an offline change.', 'error')
    return
  }
  journalStored(op)
  sayIfNotDurable()
  await bumpPending()
  scheduleFlush()
}
// ---- atproto Spaces routing ----
// A tracker that lives in a permissioned space has a space-form at:// URI, and
// every record hanging off it names that URI. So instead of threading a `space`
// argument through fifty write sites, a record's destination is READ OFF the
// parent it already points at. Records with no parent (preferences, progress,
// the running-timer singleton) stay in the public repo, which is where those
// personal UI records belong. A record that IS the thing in the space (a
// tracker, a project's milestone edit, a folder, a challenge) names no parent,
// so its writer passes `spaceOf(record)` explicitly.
//
// The leak rule (docs/SPACES.md): a record may store another record's URI only
// if that record is public or lives in the same space. A public record naming
// a space record publishes the space and the record. `canReference` is the
// store's check, and every writer that stores a URI goes through it:
// check-ins, occurrences, folders, widgets, linked milestones, a copy's
// `source`, a challenge's participant and template, likes, comments, the
// Quick Log layout. A clock on a space tracker never writes the public timer
// singleton at all (putRunningTimer).
const PARENT_URI_FIELDS = ['tracker', 'challenge', 'subject']

// Does a record name a space anywhere: any string, at any depth?
function namesSpace(v, depth = 0) {
  if (typeof v === 'string') return isSpaceUri(v)
  if (!v || typeof v !== 'object' || depth > 16) return false
  return Object.values(v).some((x) => namesSpace(x, depth + 1))
}
// The strings in a record that name a space, as namesSpace finds them.
function spaceUrisIn(v, out = [], depth = 0) {
  if (typeof v === 'string') {
    if (isSpaceUri(v)) out.push(v)
  } else if (v && typeof v === 'object' && depth <= 16) for (const x of Object.values(v)) spaceUrisIn(x, out, depth + 1)
  return out
}

/** May a record kept in `dest` (a space URI, or null for public) store `uri`? */
export function canReference(dest, uri) {
  const target = spaceOfUri(uri)
  return !target || target === (dest || null)
}

// Where the private records `uris` name are, in the screens' words
// (utils/groups.js#placesWords, spec §7): a group is never a space, one this
// app made "a private group" and an Open Social group, whose admins decide
// who reads it, "a group"; your own space "your private space", anyone
// else's (or a space of a type this build doesn't know, not yours) "a
// private space".
function privatePlace(uris) {
  const spaces = (Array.isArray(uris) ? uris : [uris]).map((u) => (typeof u === 'string' ? spaceOfUri(u) : null)).filter(Boolean)
  const groups = spaces.filter((sp) => groupKindOf(sp)).length
  const place = placesWords(spaces, { me: did }) || 'a private space'
  return { place, noun: !groups ? 'space' : groups === spaces.length ? 'group' : 'space or group' }
}

// The one-line reasons a write is refused under the leak rule, worded by
// where the private record is (leakWords).
const LEAK_REFUSED = {
  folder: ({ place, noun }) => `A tracker in ${place} can only be in a folder in the same ${noun}.`,
  widget: ({ place }) => `Trackers in ${place} can’t be added to a dashboard yet.`,
  milestone: ({ noun }) => `A project can only link to a private tracker kept in the same ${noun}.`,
  challenge: () => 'Only a tracker kept in the same place as the challenge can join it.',
  like: ({ place }) => `Likes aren’t available in ${place} yet.`,
  comment: ({ place }) => `Replies aren’t available in ${place} yet.`,
  checkin: ({ place }) => `Trackers in ${place} can’t be in a check-in.`,
  drained: ({ place }) => `A change that would have made something in ${place} public wasn’t saved.`,
}
const leakWords = (kind, uris = []) => LEAK_REFUSED[kind](privatePlace(uris))

/** The space a tracker lives in, or null for the public repo. */
export function spaceOf(tracker) {
  return tracker?.space || spaceOfUri(tracker?.uri) || null
}

/** The space a record should be written to, inferred from its parent. */
function inferSpace(collection, record) {
  for (const field of PARENT_URI_FIELDS) {
    const parent = record?.[field]
    if (typeof parent !== 'string') continue
    const space = spaceOfUri(parent)
    if (!space) continue
    // Follow the parent only into a space whose type actually declares this
    // collection. A dashboard widget charting a private tracker, for instance,
    // stays a personal report record in the public repo: `dashboard.widget`
    // isn't in the space's collections, so the OAuth grant wouldn't cover it
    // and the write would be refused.
    const type = parseSpaceUri(space)?.type
    return type && spaceAcceptsCollection(type, collection) ? space : null
  }
  return null
}

// `space` is optional on all three: pass an atproto Spaces URI to write into a
// permissioned repo instead of the public one. It rides the op so the drain can
// pick the namespace, and it is part of the coalescing key.
//
// A put into a group that is closed to you (spaceStore#isSpaceClosed: not a
// member any more, deleted, switched off, …) is refused before anything
// changes, with a toast: your PDS would take it, but nobody else would ever
// read it (interface item 3). Every action that puts a record into a space
// asks first (closedRefusal) and resolves CLOSED_REFUSAL, writing nothing;
// the ones whose success is the new record (createTracker, copyTracker,
// createChallenge, joinChallenge, joinChallengeByClone, postComment)
// resolve null, as they do for every refusal. A deletion still goes through
// (tidying up what you wrote there).
export const CLOSED_REFUSAL = Object.freeze({ ok: false, refused: 'closed' })
let _closedToastAt = 0
// The toast: why, then that the change didn't land.
function closedWords(code) {
  return `${groupRefusedWords(code) || 'This group isn’t open to you right now.'} That change wasn’t saved.`
}
// A new write into a group closed to you: said once (a burst of writes says
// it once), and true so the writer stops before changing anything.
function refuseClosedGroup(space) {
  const code = space ? isSpaceClosed(space) : null
  if (!code) return false
  if (Date.now() - _closedToastAt > 2000) pushToast(closedWords(code), 'error')
  _closedToastAt = Date.now()
  return true
}
// The space a write on `target` lands in: a record (a tracker, a folder, a
// challenge), or a URI under one.
const spaceOfTarget = (target) => (typeof target === 'string' ? spaceOfUri(target) : spaceOf(target)) || null
// CLOSED_REFUSAL (toasted) when a put on `target` would go into a group
// closed to you, else null.
const closedRefusal = (target) => (refuseClosedGroup(spaceOfTarget(target)) ? CLOSED_REFUSAL : null)
// A new tracker (New tracker's, a copy, a challenge's clone) goes in a group
// on a group host only when spaceStore#writableGroups offers it: one whose
// admins opened it to anyone, one that hasn't added this app, one this
// sign-in doesn't cover, any where private spaces don't work here, or one
// whose row isn't known yet (it may turn out open) is refused before
// anything changes, with a toast (utils/groups.js#newTrackerGroupWords over
// spaceStore#groupOfferWhy), and true.
// What you already keep there stays writable: a member may write (E9).
function refuseUnofferedGroup(space) {
  if (!space || groupKindOf(space) !== 'hosted') return false
  if (writableGroups().some((g) => g.uri === space)) return false
  pushToast(newTrackerGroupWords(groupRowFor(space), groupOfferWhy(space)), 'error')
  return true
}
// `evenIfClosed`: a session a stopped clock commits is kept in the outbox
// (the drain holds it while the group is closed), never thrown away.
const enqueuePut = (collection, rkey, record, space = null, { evenIfClosed = false } = {}) => {
  const dest = space || inferSpace(collection, record)
  // The backstop: every writer asks before its optimistic change.
  if (!evenIfClosed && refuseClosedGroup(dest)) {
    load()
    return Promise.resolve()
  }
  // Your PDS lists a space once you've written there: the space store counts
  // it among yours now, so this store reads your records from it.
  if (dest) noteSpaceWrite(dest)
  return enqueue({ key: outbox.opKey(did, collection, rkey, dest), did, type: 'put', collection, rkey, record, space: dest, ts: Date.now() })
}
const enqueueDelete = (collection, rkey, space = null) =>
  enqueue({ key: outbox.opKey(did, collection, rkey, space), did, type: 'delete', collection, rkey, space, ts: Date.now() })
// Bulk variant: one IndexedDB transaction + one pending-count refresh, for
// cascades (deleting a tracker enqueues an op per entry record) and a
// connection's sync (an op per day it changed). `list` is { type,
// collection, rkey, record?, space? }.
async function enqueueOps(list) {
  if (!list?.length || !did) return
  const ts = Date.now()
  const ops = list.map(({ type, collection, rkey, record, space = null }) => {
    if (type === 'put' && space) noteSpaceWrite(space)
    return { key: outbox.opKey(did, collection, rkey, space), id: newOpId(), did, type, collection, rkey, ...(type === 'put' ? { record } : {}), space, ts }
  })
  repoMoved()
  ops.forEach(journalWrite)
  try {
    await outbox.addOps(ops)
  } catch {
    ops.forEach(journalForget)
    pushToast('Couldn’t queue an offline change.', 'error')
    return
  }
  ops.forEach(journalStored)
  sayIfNotDurable()
  await bumpPending()
  scheduleFlush()
}
function enqueueDeletes(collection, rkeys, space = null) {
  return enqueueOps(rkeys.map((rkey) => ({ type: 'delete', collection, rkey, space })))
}

// ---- helpers ----
const byEntryTime = svc.byEntryTime
function upsertEntryByDate(list, entry, date) {
  const others = (list || []).filter((x) => x.value?.date !== date)
  return [...others, entry].sort(byEntryTime)
}
function currentTracker(uri) {
  return state.trackers.find((t) => t.uri === uri)
}
// Archived trackers are retired — refuse new datapoints (the archived section in
// TrackersView makes them reachable again, and the MCP server already refuses).
function refuseArchived(tracker) {
  if (!(currentTracker(tracker.uri) || tracker).value?.archivedAt) return false
  pushToast('This tracker is archived. Unarchive it to log.')
  return true
}

// ---- auto cross-post to Bluesky (public accountability) --------------------
// After a genuinely NEW log on a share-enabled tracker, count toward the
// tracker's "post every N logs" cadence and, when a window completes, publish an
// app.bsky.feed.post to the user's own Bluesky account with a link back to the
// app (carrying their referral code, so accountability posts double as referral
// drivers). The FIRST post per tracker opens a PREVIEW so the user sees exactly
// what gets shared; later ones post silently. A global kill switch
// (preferences.autoShareEnabled === false) pauses all of it. Connected/auto and
// archived trackers never auto-post. A share failure never disrupts logging.
// Compose the message + link-card embed for a tracker's accountability post.
// `event` selects the framing ('log' | 'goal' | 'record' | 'streak'); an explicit
// `valueScaled` overrides the auto-derived value text (used for a record's value).
// The figure comes from the pure utils/shareLog.js#logShareFigure (a summed
// goal reads in its own window, "Run this week: 14.1 of 20 km"), and the
// words, card and link from utils/shareText.js#accountabilityPost, which
// leaves every figure out when "Include the figure" is off. `share` (a draft
// of the share config, for Preview) stands in for the stored one.
function logShareContent(tracker, { note, event = 'log', valueScaled, share } = {}) {
  const cur = currentTracker(tracker.uri) || tracker
  const v = cur.value || {}
  const entries = state.entriesByTracker[tracker.uri] || []
  const figure = logShareFigure(cur, entries, { valueScaled: valueScaled ?? null })
  return accountabilityPost({
    name: v.name,
    substrate: substrateOf(cur),
    event,
    figure,
    note,
    share: share || v.share || null,
    handle: myHandle,
    ref: myHandle || did,
  })
}

// ---- posts that couldn't go out yet ----
// An auto-post goes over the network only (never the outbox), so offline,
// or on a failure for now, it waits here on this device (one per tracker,
// the latest) and goes out after the next load, when the network is back.
// A goal or streak milestone is latched only once its post is sent; while
// one waits, the milestone counts as taken, so it isn't posted twice.
const pendingSharesKey = (d) => `tracker-share-pending-${d}`
function readPendingShares(d = did) {
  try {
    const list = JSON.parse(localStorage.getItem(pendingSharesKey(d)) || '[]')
    return Array.isArray(list) ? list.filter((p) => p && p.trackerUri && p.message) : []
  } catch {
    return []
  }
}
function writePendingShares(list, d = did) {
  try {
    if (list.length) localStorage.setItem(pendingSharesKey(d), JSON.stringify(list))
    else localStorage.removeItem(pendingSharesKey(d))
  } catch {}
}
const milestoneTaken = (uri, latch) =>
  shareStore.hasFiredMilestone(did, uri, latch) || readPendingShares().some((p) => p.trackerUri === uri && p.latch === latch)
const shareRetryable = (e) => !isOnline() || e?.status == null || e.status >= 500 || e.status === 429 || e.status === 408

// Post one accountability post now, or keep it for later. → 'sent' | 'waiting' | 'failed'
async function sendAutoPost(trackerUri, { message, embed, ogImageUrl }, latch = null, { quiet = false } = {}) {
  try {
    if (!isOnline()) throw new Error('offline')
    await sendComposedPost(agent, did, { message, embed, ogImageUrl })
    if (latch) shareStore.markMilestone(did, trackerUri, latch)
    writePendingShares(readPendingShares().filter((p) => p.trackerUri !== trackerUri))
    pushToast('Shared to Bluesky', 'success', 2500)
    return 'sent'
  } catch (e) {
    if (shareRetryable(e)) {
      const list = readPendingShares().filter((p) => p.trackerUri !== trackerUri)
      writePendingShares([...list, { trackerUri, message, embed: embed || null, ogImageUrl: ogImageUrl || null, latch, at: nowIso() }])
      if (!quiet) pushToast(isOnline() ? 'Couldn’t post to Bluesky. It will go out later.' : 'You’re offline, so the post to Bluesky will go out when you’re back online.', 'info', 4000)
      return 'waiting'
    }
    writePendingShares(readPendingShares().filter((p) => p.trackerUri !== trackerUri))
    pushToast('Couldn’t post to Bluesky.', 'error')
    return 'failed'
  }
}

// After a load: send what waited, for trackers that still post (not deleted,
// archived, connected, in a space, or with sharing or all posting turned off).
let _sendingShares = null
function sendPendingShares() {
  if (_sendingShares || !agent || !did || !isOnline()) return _sendingShares || Promise.resolve()
  const gen = sessionGen
  const send = async () => {
    for (const p of readPendingShares()) {
      if (gen !== sessionGen || !isOnline()) return
      // Sent from another tab meanwhile (the list is every tab's): not again.
      if (!readPendingShares().some((x) => x.trackerUri === p.trackerUri && x.at === p.at)) continue
      const cur = currentTracker(p.trackerUri)
      const posts = !!cur && !!cur.value?.share?.enabled && state.preferences?.value?.autoShareEnabled !== false && !cur.value?.archivedAt && !hasConnection(cur) && !spaceOf(cur)
      if (!posts || (p.latch && shareStore.hasFiredMilestone(did, p.trackerUri, p.latch))) {
        writePendingShares(readPendingShares().filter((x) => x.trackerUri !== p.trackerUri))
        continue
      }
      if ((await sendAutoPost(p.trackerUri, p, p.latch, { quiet: true })) === 'waiting') return
    }
  }
  // One tab sends at a time, where the browser has Web Locks: a tab that
  // finds another sending leaves the list to it, so no post goes out twice.
  const locks = typeof navigator !== 'undefined' && navigator.locks && typeof navigator.locks.request === 'function' ? navigator.locks : null
  _sendingShares = Promise.resolve(locks ? locks.request(`tracker-share-${did}`, { ifAvailable: true }, (lock) => (lock ? send() : undefined)) : send()).finally(() => {
    _sendingShares = null
  })
  return _sendingShares
}

// Decide whether a fresh log should publish, based on the tracker's chosen
// trigger. `valueScaled` is the just-logged value; `prevMaxScaled` is the best
// value BEFORE it (for personal-record detection). Event-triggered shares latch
// so they fire once per milestone, not on every subsequent log; the latch is
// set when the post is sent (or its preview opens), never before.
async function maybeAutoShare(tracker, { isNew, note, valueScaled, prevMaxScaled } = {}) {
  try {
    if (!isNew || !agent || !did) return
    const cur = currentTracker(tracker.uri) || tracker
    const share = cur.value?.share
    if (!share?.enabled) return
    if (state.preferences?.value?.autoShareEnabled === false) return // global pause
    if (hasConnection(cur) || cur.value?.archivedAt) return
    // A tracker kept in a permissioned space must never auto-post to Bluesky.
    // The whole point of putting it there was to keep it off the public
    // network, and an accountability post would publish both the activity and
    // the fact that it's being tracked privately. This is a hard stop, not a
    // default: it ignores the tracker's own `share` config.
    if (spaceOf(cur)) return
    const entries = state.entriesByTracker[tracker.uri] || []
    // The trigger in effect: a goal change can take the stored one away, and
    // Sharing then says "As you log" (utils/shareTriggers.js#triggerFor).
    const trigger = triggerFor(cur)
    let fire = false
    let event = 'log'
    let latch = null
    let contentOpts = { note }
    if (trigger === 'cadence') {
      const every = Math.max(1, Math.floor(share.every) || 1)
      fire = shareStore.bumpAndShouldShare(did, tracker.uri, every).fire
    } else if (trigger === 'goal') {
      // Time evaluates its goal on per-day summed durations, so goalReached (which
      // aggregates raw per-session entries) would disagree with the tracker's
      // actual status — use the same engine the UI shows (deriveGoalStatus).
      const reached =
        substrateOf(cur) === 'time' ? deriveGoalStatus(cur, entries).met === true : goalReached(cur, entries)
      if (reached && !milestoneTaken(tracker.uri, 'goal')) {
        fire = true
        event = 'goal'
        latch = 'goal'
      }
    } else if (trigger === 'record') {
      // A new all-time best: strictly beats the prior max, and there WAS a prior
      // value (so the first-ever log isn't a "record").
      if (valueScaled != null && prevMaxScaled > 0 && valueScaled > prevMaxScaled) {
        fire = true
        event = 'record'
        contentOpts = { note, valueScaled }
      }
    } else if (trigger === 'streak') {
      // Time streaks count sessions per day (dailyItemCounts), matching goals.js.
      const streakSeries = substrateOf(cur) === 'time' ? dailyItemCounts(entries) : entries
      const m = streakMilestone(habitStreak(streakSeries, habitPeriod(cur), habitTarget(cur)))
      if (m && !milestoneTaken(tracker.uri, `streak-${m}`)) {
        fire = true
        event = 'streak'
        latch = `streak-${m}`
      }
    }
    if (!fire) return
    const content = logShareContent(cur, { ...contentOpts, event })
    if (!shareStore.hasSharedBefore(did, tracker.uri)) {
      // First auto-post for this tracker: preview + confirm before publishing.
      // The composer has it now (Not now skips that one post), so it's latched.
      if (latch) shareStore.markMilestone(did, tracker.uri, latch)
      openBskyCompose({ kind: 'log', trackerUri: tracker.uri, firstRun: true, message: content.message, embed: content.embed, link: content.link, ogImageUrl: content.ogImageUrl })
      return
    }
    await sendAutoPost(tracker.uri, content, latch)
  } catch {
    // The log already succeeded; a failed share must not surface as a log error.
  }
}

// Project milestone completions don't go through logValue, so they share via
// their own path: cadence = every Nth completion, goal = when the project hits
// 100%. Called from toggleMilestone when a milestone flips to done.
async function maybeAutoShareMilestone(tracker) {
  try {
    if (!agent || !did) return
    const cur = currentTracker(tracker.uri) || tracker
    const share = cur.value?.share
    if (!share?.enabled) return
    if (state.preferences?.value?.autoShareEnabled === false) return
    if (cur.value?.archivedAt) return
    // Same hard stop as maybeAutoShare: nothing in a permissioned space is ever
    // announced on the public network.
    if (spaceOf(cur)) return
    const ms = cur.value?.milestones || []
    const done = ms.filter((m) => m.done).length
    const total = ms.length || 1
    const pct = Math.round((done / total) * 100)
    const trigger = triggerFor(cur)
    let fire = false
    let event = 'log'
    let latch = null
    if (trigger === 'goal') {
      if (done >= total && total > 0 && !milestoneTaken(tracker.uri, 'goal')) {
        fire = true
        event = 'goal'
        latch = 'goal'
      }
    } else {
      const every = Math.max(1, Math.floor(share.every) || 1)
      fire = shareStore.bumpAndShouldShare(did, tracker.uri, every).fire
    }
    if (!fire) return
    const { message, embed, link, ogImageUrl: ogImage } = accountabilityPost({
      name: cur.value?.name || 'My project',
      substrate: 'project',
      event,
      figure: { valueText: `${pct}% complete` },
      share,
      handle: myHandle,
      ref: myHandle || did,
    })
    if (!shareStore.hasSharedBefore(did, tracker.uri)) {
      if (latch) shareStore.markMilestone(did, tracker.uri, latch)
      openBskyCompose({ kind: 'log', trackerUri: tracker.uri, firstRun: true, message, embed, link, ogImageUrl: ogImage })
      return
    }
    await sendAutoPost(tracker.uri, { message, embed, ogImageUrl: ogImage }, latch)
  } catch {
    // Share failure must not disrupt the milestone toggle.
  }
}

// Save/clear a tracker's auto-share config (per-tracker opt-in). Also seeds the
// "posted before" flag off so the first real post previews.
export function saveShareConfig(tracker, cfg) {
  return updateTracker(tracker, { share: cfg && cfg.enabled ? cfg : { ...(cfg || {}), enabled: false } })
}
// The composer calls this once the user has POSTED a tracker's first
// auto-post (never on Not now, Esc or the scrim: those skip that one post),
// so subsequent posts for that tracker go out silently.
export function markTrackerShared(trackerUri) {
  shareStore.markSharedBefore(did, trackerUri)
}
// Global pause/resume for all auto-sharing (synced via preferences).
export function setAutoShareEnabled(enabled) {
  return savePreferences({ autoShareEnabled: !!enabled })
}
export function isAutoShareEnabled() {
  return state.preferences?.value?.autoShareEnabled !== false
}
// Haptic feedback on/off (synced via preferences; applied by SettingsSync).
export function setHaptics(enabled) {
  return savePreferences({ haptics: !!enabled })
}
// Open the composer with a sample accountability post for this tracker (so the
// user can see/tweak/publish it now). Doesn't touch the auto-post cadence or
// the first-run flag. `share` is the settings' draft (the message and
// "Include the figure" as they are on screen, saved or not); `subject` names
// the tracker so the composer can say when it is off your profile, and
// `visibility` (the draft's, saved or not) tells it which way it is set now.
export function previewTrackerShare(tracker, { share, visibility } = {}) {
  const content = logShareContent(tracker, { share })
  // trackerUri (without firstRun): posting from a preview counts as the
  // tracker's first post, so the next auto-share doesn't preview again.
  const payload = { kind: 'log', subject: tracker?.uri, trackerUri: tracker?.uri, message: content.message, embed: content.embed, link: content.link, ogImageUrl: content.ogImageUrl }
  if (visibility === 'public' || visibility === 'unlisted') payload.visibility = visibility
  openBskyCompose(payload)
}

// ---- Number entry mutations (deterministic day rkey; one datapoint per day) ----
// opts.op === 'add' adds `value` to the existing datapoint for that date (for
// increment-style presets like "+1 coffee"); the default overwrites it. All
// Number writers stamp trackerKind:'number' and are gated on usesDayRkey — List
// and Dataset entries are TID pages (append), never per-day upserts.
export async function logNumber(tracker, value, opts = {}) {
  if (noAccount()) return { ok: false }
  if (!usesDayRkey(tracker)) return { ok: false } // list/dataset append via addListEntry/addRow
  const shut = closedRefusal(tracker)
  if (shut) return shut
  if (refuseArchived(tracker)) return { ok: false }
  // Connected trackers are auto-tracked (read-only); manual logs would be
  // clobbered on the next refresh, so refuse them up front.
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('It logs itself from another app, so there’s nothing to log by hand.')
    return { ok: false }
  }
  const date = opts.date || svc.todayLocalDate()
  // A day the store hasn't read since a cut snapshot: a set would write over
  // a value it can't see, an add would add to nothing.
  if (refuseTrimmedDay(tracker, date)) return { ok: false, refused: 'not-loaded' }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(tracker.uri, date)
  let next = value
  if (opts.op === 'add') {
    const existing = (state.entriesByTracker[tracker.uri] || []).find((x) => x.value?.date === date)
    next = (Number(existing?.value?.value) || 0) + value
  }
  // Guardrails: block a day's datapoint that falls outside the tracker's bounds
  // (a hard cap / daily limit) before it ever hits local state or the outbox.
  const guard = checkGuardrail(tracker.value?.entry, next, tracker.value?.scale || 0, tracker.value?.unit)
  if (!guard.ok) {
    pushToast(guard.message)
    return { ok: false }
  }
  const record = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'number',
    date,
    value: next,
    visibility: tracker.value?.visibility || 'unlisted',
    createdAt: nowIso(),
  }
  if (opts.note) record.note = opts.note
  // A brand-new day entry (not a re-log / +add on an existing day) is what
  // counts toward the auto-share cadence, so a day's increments don't spam. The
  // prior all-time max (before this entry) drives personal-record detection.
  const priorList = state.entriesByTracker[tracker.uri] || []
  const isNewDay = !priorList.some((x) => x.value?.date === date)
  const prevMaxScaled = allTimeMaxScaled(priorList)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: upsertEntryByDate(state.entriesByTracker[tracker.uri], { rkey, value: record }, date) } })
  persist()
  await enqueuePut(collection, rkey, record)
  maybeAutoShare(tracker, { isNew: isNewDay, note: opts.note, valueScaled: next, prevMaxScaled }).catch(() => {})
  return { ok: true }
}

// Log a tracker's user-defined quick-log preset (value is a scaled integer). An
// optional caller-supplied `note` overrides any note baked into the preset.
export function applyPreset(tracker, preset, note) {
  if (!preset || preset.value == null) return Promise.resolve()
  const n = note != null && String(note).trim() ? String(note).trim() : preset.note
  return logNumber(tracker, preset.value, { op: preset.op === 'add' ? 'add' : 'set', note: n })
}

export async function clearDay(tracker, date) {
  if (noAccount()) return
  if (!usesDayRkey(tracker)) return
  if (hasConnection(currentTracker(tracker.uri) || tracker)) return
  const d = date || svc.todayLocalDate()
  if (refuseTrimmedDay(tracker, d)) return { ok: false, refused: 'not-loaded' }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(tracker.uri, d)
  // A serialized counter burst on this (tracker,date) has an accumulator seeded
  // from local state; clearing the day resets that base so a later ± tap doesn't
  // resurrect the pre-clear value.
  _counterState.delete(`${tracker.uri}::${d}`)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: (state.entriesByTracker[tracker.uri] || []).filter((x) => x.value?.date !== d) } })
  persist()
  await enqueueDelete(collection, rkey, spaceOf(tracker))
}

// Edit an existing datapoint in place: overwrite the day's `value` (a scaled
// integer) and optionally its `note`, keeping the entry on its original date and
// preserving its `createdAt`/`visibility`. Used by the log-history editor. Runs
// the same guardrail check as a fresh log so an edit can't push a day out of
// bounds. `opts.note` (undefined = leave the existing note; '' = clear it).
export async function editDay(tracker, date, value, opts = {}) {
  if (noAccount()) return { ok: false }
  if (!usesDayRkey(tracker)) return { ok: false } // list/dataset pages edit via editListEntry/editRow
  const shut = closedRefusal(tracker)
  if (shut) return shut
  if (refuseTrimmedDay(tracker, date)) return { ok: false, refused: 'not-loaded' }
  // Connected trackers are auto-tracked; a manual edit would fight the next sync.
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('It logs itself from another app, so there’s nothing to log by hand.')
    return { ok: false }
  }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(tracker.uri, date)
  const existing = (state.entriesByTracker[tracker.uri] || []).find((x) => x.value?.date === date)
  const guard = checkGuardrail(tracker.value?.entry, value, tracker.value?.scale || 0, tracker.value?.unit)
  if (!guard.ok) {
    pushToast(guard.message)
    return { ok: false }
  }
  const record = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'number',
    date,
    value,
    visibility: existing?.value?.visibility || tracker.value?.visibility || 'unlisted',
    createdAt: existing?.value?.createdAt || nowIso(),
  }
  const note = opts.note !== undefined ? String(opts.note).trim() : existing?.value?.note
  if (note) record.note = note
  // An edited entry becomes a manual log (auto is dropped on purpose — the user
  // now owns it), but keep the backfill flag so imported history stays out of feeds.
  if (existing?.value?.backfill) record.backfill = true
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: upsertEntryByDate(state.entriesByTracker[tracker.uri], { rkey, value: record }, date) } })
  persist()
  await enqueuePut(collection, rkey, record)
  return { ok: true }
}

// Primary toggle tap (habit-flavored Number). Strict 1/0: tapping an unlogged day
// marks it done (value 1); tapping an already-done day clears it. There is no
// multi-per-day toggle (a repeated-per-day habit is a Counter with a
// timesPerPeriod streak goal, R11) — undo is untapToggle / clearDay.
export function tapToggle(tracker, entries, opts = {}) {
  if (noAccount()) return Promise.resolve({ ok: false })
  const note = opts.note
  const today = todayValueScaled(entries) || 0
  const shut = today >= 1 ? null : closedRefusal(tracker)
  if (shut) return Promise.resolve(shut)
  // Completing feels weightier than un-completing.
  haptic(today >= 1 ? 'light' : 'medium')
  return today >= 1 ? clearDay(tracker) : logNumber(tracker, 1, { note })
}

// Clear today's toggle completion. (entries kept for signature parity with
// tapToggle; a strict 1/0 toggle just clears the day.)
export function untapToggle(tracker, entries) {
  return clearDay(tracker)
}

// ---- Counter stepper (serialized ± increments; R-offline MANDATORY) ----
// A counter's ± taps must accumulate. Two rapid taps must NOT both read the day
// value from a post-await snapshot (both read 0 → both write 1 → a lost increment,
// made durable because the outbox coalesces on did::entry::dayRkey). We keep a
// per-(trackerUri,date) SYNCHRONOUS accumulator + a serialized promise chain: each
// tap applies its delta against the prior tap's running value (not local state),
// then set()s + enqueuePut()s. The single coalesced outbox op carries the summed
// value. (Smoke: 10 rapid offline taps → value 10 in local state AND the one op.)
const _counterState = new Map() // `${uri}::${date}` -> { value, chain }

async function _writeCounter(tracker, date, value, opts) {
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(tracker.uri, date)
  const cur = currentTracker(tracker.uri) || tracker
  const priorList = state.entriesByTracker[tracker.uri] || []
  const existing = priorList.find((x) => x.value?.date === date)
  // A counter climbs within a day; only the FIRST write of a new day is a fresh
  // datapoint for the auto-share cadence (so incrementing doesn't spam). The prior
  // all-time max excludes today so a personal-record check isn't self-comparing.
  const isNewDay = !existing
  const prevMaxScaled = allTimeMaxScaled(priorList.filter((x) => x.value?.date !== date))
  const record = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'number',
    date,
    value,
    visibility: cur.value?.visibility || 'unlisted',
    // Preserve the day's original createdAt so the timeline doesn't reorder as the
    // count climbs; only the first write of the day stamps a fresh timestamp.
    createdAt: existing?.value?.createdAt || nowIso(),
  }
  if (opts.note) record.note = opts.note
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: upsertEntryByDate(state.entriesByTracker[tracker.uri], { rkey, value: record }, date) } })
  persist()
  await enqueuePut(collection, rkey, record)
  if (isNewDay) maybeAutoShare(tracker, { isNew: true, note: opts.note, valueScaled: value, prevMaxScaled }).catch(() => {})
  return { ok: true, value }
}

export function stepCounter(tracker, delta = 1, opts = {}) {
  if (noAccount()) return Promise.resolve({ ok: false })
  if (!usesDayRkey(tracker)) return Promise.resolve({ ok: false })
  const shut = closedRefusal(tracker)
  if (shut) return Promise.resolve(shut)
  if (refuseArchived(tracker)) return Promise.resolve({ ok: false })
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('It logs itself from another app, so there’s nothing to log by hand.')
    return Promise.resolve({ ok: false })
  }
  const date = opts.date || svc.todayLocalDate()
  // The day's value is what a step builds on: not one a cut snapshot left out.
  if (refuseTrimmedDay(tracker, date)) return Promise.resolve({ ok: false, refused: 'not-loaded' })
  haptic('light')
  const key = `${tracker.uri}::${date}`
  const prior = _counterState.get(key)
  // Seed the running value from local state on the FIRST tap of this
  // (tracker,date) burst; every subsequent tap reads the accumulator (the prior
  // tap's result), never a post-await snapshot — so no increment is ever lost.
  const base = prior
    ? prior.value
    : Number((state.entriesByTracker[tracker.uri] || []).find((x) => x.value?.date === date)?.value?.value) || 0
  const next = Math.max(0, base + delta)
  const chainStart = prior?.chain || Promise.resolve()
  const entry = { value: next, chain: null }
  _counterState.set(key, entry)
  entry.chain = chainStart
    .then(() => _writeCounter(tracker, date, next, opts))
    .catch(() => ({ ok: false, value: next }))
    .finally(() => {
      // Drop the accumulator only when this was the last queued tap for the key
      // (a newer tap will have replaced the map entry and kept the running value).
      if (_counterState.get(key) === entry) _counterState.delete(key)
    })
  return entry.chain
}

// ---- Time sessions (start/stop clock; many per day; TID rkey) ----
// A time session is a regular …entry record with a TID rkey (many per day, like
// list pages — NEVER the deterministic day rkey), trackerKind 'time', `value` =
// the session's duration in WHOLE SECONDS (integer, scale 0 — so SUM(value)
// goal/leaderboard math stays uniform), the interval in startedAt/endedAt (full
// ISO), and `date` = the LOCAL day of startedAt (a midnight-crossing session
// belongs wholly to the day it started; no splitting). `choice` carries the
// category label (same role as a list's vocabulary pick). The RUNNING clock is
// the `…timer/self` singleton (startClock/stopClock below) — a session only
// becomes a record on stop / manual add, flowing through the same optimistic
// set + outbox as list entries.
export async function addTimeEntry(tracker, { startedAt, endedAt, category, note, durationSeconds } = {}, { evenIfClosed = false, evenIfArchived = false } = {}) {
  if (noAccount()) return { ok: false }
  if (substrateOf(tracker) !== 'time') return { ok: false }
  const shut = evenIfClosed ? null : closedRefusal(tracker)
  if (shut) return shut
  if (!evenIfArchived && refuseArchived(tracker)) return { ok: false }
  const startDate = new Date(startedAt)
  const endDate = new Date(endedAt)
  if (Number.isNaN(startDate.getTime()) || Number.isNaN(endDate.getTime())) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = generateRkey()
  const value = Number.isFinite(durationSeconds)
    ? Math.max(0, Math.round(durationSeconds))
    : Math.max(0, Math.round((endDate - startDate) / 1000))
  const record = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'time',
    date: svc.todayLocalDate(startDate),
    value,
    startedAt: startDate.toISOString(),
    endedAt: endDate.toISOString(),
    visibility: tracker.value?.visibility || 'unlisted',
    createdAt: nowIso(),
  }
  const pick = String(category || '').trim()
  if (pick) record.choice = pick
  const body = String(note || '').trim()
  if (body) record.note = body
  const list = [...(state.entriesByTracker[tracker.uri] || []), { rkey, value: record }].sort(byEntryTime)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, rkey, record, null, { evenIfClosed })
  // Every stopped/added session is a fresh datapoint — eligible for auto-share.
  maybeAutoShare(tracker, { isNew: true, note: body, valueScaled: value }).catch(() => {})
  return { ok: true, rkey }
}

// Edit one session in place (rkey-addressed, like list pages). New start/end
// times re-normalize to full ISO and recompute BOTH the duration `value` and the
// local `date` (the day can move with startedAt). `category`/`note` undefined =
// leave as-is; '' clears.
export async function editTimeEntry(tracker, entry, { startedAt, endedAt, category, note } = {}) {
  if (noAccount()) return { ok: false }
  if (!entry?.rkey) return { ok: false }
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const collection = svc.TRACKER_COLLECTIONS.entry
  const record = { ...entry.value }
  if (startedAt !== undefined || endedAt !== undefined) {
    const startDate = new Date(startedAt !== undefined ? startedAt : record.startedAt || record.createdAt)
    const endDate = new Date(endedAt !== undefined ? endedAt : record.endedAt || record.startedAt || record.createdAt)
    if (Number.isNaN(startDate.getTime()) || Number.isNaN(endDate.getTime())) return { ok: false }
    record.startedAt = startDate.toISOString()
    record.endedAt = endDate.toISOString()
    record.value = Math.max(0, Math.round((endDate - startDate) / 1000))
    record.date = svc.todayLocalDate(startDate)
  }
  if (category !== undefined) {
    const pick = String(category || '').trim()
    if (pick) record.choice = pick
    else delete record.choice
  }
  if (note !== undefined) {
    const body = String(note || '').trim()
    if (body) record.note = body
    else delete record.note
  }
  const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === entry.rkey ? { ...e, value: record } : e))
  const entriesByTracker = { ...state.entriesByTracker, [tracker.uri]: list }
  // A double stop follows the sessions: an edited start or end can end one.
  set({ entriesByTracker, timerConflicts: conflictsOf(entriesByTracker) })
  persist()
  await enqueuePut(collection, entry.rkey, record)
  return { ok: true }
}

export async function deleteTimeEntry(tracker, entry) {
  if (noAccount()) return
  if (!entry?.rkey) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  const entriesByTracker = { ...state.entriesByTracker, [tracker.uri]: (state.entriesByTracker[tracker.uri] || []).filter((e) => e.rkey !== entry.rkey) }
  // Deleting one of a double stop's sessions settles it (or leaves fewer to choose from).
  set({ entriesByTracker, timerConflicts: conflictsOf(entriesByTracker) })
  persist()
  await enqueueDelete(collection, entry.rkey, spaceOf(tracker))
}

// ---- Running clock (the ONE global timer; a PDS singleton, rkey 'self') --------
// The running session is a to.atpota.tracker.timer record so it syncs across
// devices: start on one device, keep using the app while it runs, continue/stop
// on another. It exists only while running and is deleted on stop/cancel; on stop
// the client turns it into a completed …entry session (addTimeEntry). State is
// mirrored locally (state.runningTimer, in the offline snapshot) for instant UI;
// load() treats the PDS singleton as the source of truth. useClock() feeds the
// header chip / Quick Log banner / entry bars.

// A clock on a tracker kept in a space stays on THIS device. The singleton is a
// public record and stores the tracker's URI, so syncing it would publish the
// space and the tracker; and neither space type declares the timer collection,
// so it can't follow the tracker in. The safest choice that keeps the
// cross-device clock for public trackers: a space clock lives in
// state.runningTimer and the snapshot (so it survives a reload here), never
// the PDS. It is still the one clock: starting any clock stops it, and when a
// load shows another device's public clock, the later start wins and the
// earlier one is committed where the later began (load()#resolveClock). The
// session itself is an ordinary entry, written into the space like any other.
// The shell can say "on this device only" with isLocalClock().
export function isLocalClock(running = state.runningTimer) {
  return isSpaceUri(running?.trackerUri)
}

// Is a device-local clock's missing tracker gone for good, rather than not
// loaded yet? Yes once spaces are definitely unavailable, once its space is no
// longer one of the account's, or once the last load read the tracker's own
// collection in that space and the tracker wasn't in it. No while the spaces
// probe has no answer, and no when that read failed (a failed read is not an
// absence: the load kept what it had).
function localClockOrphaned(running) {
  const p = parseSpaceUri(running?.trackerUri)
  const space = p?.spaceUri
  const st = getSpaceState()
  if (!space || st.status === 'idle' || st.status === 'checking') return false
  if (!st.supported) return st.reason != null
  if (!allSpaceUris().includes(space)) return st.status === 'ready'
  return !!p.collection && !!_spaceTrackerReads.get(space)?.has(p.collection)
}

// Sign-out forgets this device's store and snapshot, the only place a clock on
// a space tracker lives, so its session is committed first (the entry rides
// the outbox, which sign-out keeps). Resolves true when no such clock is left
// running; false when it couldn't be committed (its tracker hasn't loaded, or
// it's archived), so the caller can ask before discarding it.
export async function settleLocalClock() {
  if (!isLocalClock()) return true
  await stopClock()
  return !isLocalClock()
}

// ---- the singleton is never written blind ----
// Another device may have started a clock this one never saw (it was
// offline, or hadn't loaded since). So each timer op names `clocks`: every
// clock this device knew the singleton could hold when it queued the op
// (what it last saw there, the clock it stopped or cancelled, what its own
// earlier queued write put up). The drain reads the singleton first
// (timerPlan) and never deletes or overwrites a clock not on that list:
// the later start wins, and the earlier clock is committed as a session
// ending where the later began, as startClock does on one device.
const clockRef = (c) => (c?.trackerUri && c?.startedAt ? { tracker: c.trackerUri, startedAt: c.startedAt } : null)
const refIs = (ref, c) => !!ref && !!c && ref.tracker === c.trackerUri && ref.startedAt === c.startedAt
// The clock the PDS singleton held as this device last saw it (a load, or
// its own write), or null for none.
let _timerSeen = null
const timerOpKey = () => outbox.opKey(did, svc.TRACKER_COLLECTIONS.timer, 'self')
async function timerClocks(...also) {
  let queued = null
  try {
    queued = await outbox.getOp(timerOpKey())
  } catch {}
  const refs = [_timerSeen, ...(Array.isArray(queued?.clocks) ? queued.clocks : []), queued?.type === 'put' ? clockRef(clockFrom(queued.record)) : null, ...also.map(clockRef)]
  const out = []
  for (const r of refs) if (r && !out.some((o) => o.tracker === r.tracker && o.startedAt === r.startedAt)) out.push(r)
  return out
}
// ---- another tab's clock, still queued (D12) ----
// Every tab queues its timer op under the one key, so an op this tab queues
// replaces whatever another tab queued there before a drain wrote it. A put
// of a clock this tab doesn't show running (not its clock, not one it is
// knowingly replacing) is another tab's clock that never reached the PDS:
// replacing it blind would lose that clock without a session. So a put
// here commits it first, ending where this one began (as startClock does
// with the clock it stops), or yields to it when it began later (a later
// start wins, as a load decides between devices); and a delete here leaves
// it queued, knowing what the delete knew, so it takes this tab's stopped
// clock down when it is written. The drain's read-compare is unchanged.
async function foreignQueuedClock(...known) {
  let queued = null
  try {
    queued = await outbox.getOp(timerOpKey())
  } catch {}
  if (queued?.type !== 'put' || queued.space) return null
  const clock = clockFrom(queued.record)
  if (!clock || isLocalClock(clock)) return null
  if ([state.runningTimer, ...known].some((k) => k && sameClock(k, clock))) return null
  return { clock, op: queued }
}
// A delete of `clock` another tab queued (it isn't this tab's own op, and it
// knew the clock: it stopped or cancelled it), still waiting for a drain.
async function foreignQueuedStop(clock) {
  let queued = null
  try {
    queued = await outbox.getOp(timerOpKey())
  } catch {}
  if (queued?.type !== 'delete' || queued.space || !Array.isArray(queued.clocks)) return false
  if (journal.get(queued.key)?.op.id === queued.id) return false
  return queued.clocks.some((r) => refIs(r, clock))
}
async function enqueueTimerDelete(...also) {
  if (!did) return
  const foreign = await foreignQueuedClock(...also)
  const clocks = await timerClocks(...also)
  if (foreign) {
    await enqueue({ key: timerOpKey(), did, type: 'put', collection: svc.TRACKER_COLLECTIONS.timer, rkey: 'self', record: foreign.op.record, space: null, ts: Date.now(), clocks })
    return
  }
  await enqueue({ key: timerOpKey(), did, type: 'delete', collection: svc.TRACKER_COLLECTIONS.timer, rkey: 'self', space: null, ts: Date.now(), clocks })
}
const isTimerOp = (op) => !op.space && op.collection === svc.TRACKER_COLLECTIONS.timer && op.rkey === 'self' && Array.isArray(op.clocks)

// What a timer op does once the singleton is read: `write` it or not,
// `seen` (what the singleton holds after), a `commit` of the clock that
// lost, `other`, another device's clock this device should now show, and
// `stopped`, this device's clock that another device stopped meanwhile. A
// read that fails for now leaves the op queued; one refused for good
// writes as before.
async function timerPlan(op) {
  let cur
  try {
    cur = clockFrom((await svc.loadRunningTimer(agent, did))?.value)
  } catch (e) {
    if (retryable(e)) throw e
    return { write: true }
  }
  const known = !cur || op.clocks.some((r) => refIs(r, cur))
  if (op.type === 'delete') return known ? { write: !!cur, seen: null } : { write: false, seen: cur, other: cur }
  const mine = clockFrom(op.record)
  // F1-4: the clock was up when this put was queued (a category or note
  // change, `seenUp`). Not up as it was now: another device stopped it, or
  // put a clock over it, and whoever did saw it and settled it. It doesn't
  // go back up, and nothing is committed here.
  if (op.seenUp && !sameClock(cur, mine)) return cur ? { write: false, seen: cur, other: cur } : { write: false, seen: null, stopped: mine }
  if (known || sameClock(cur, mine)) return { write: true, seen: mine }
  if (Date.parse(cur.startedAt) > Date.parse(mine.startedAt)) return timerCommitReady(op, { write: false, seen: cur, other: cur, commit: { running: mine, endedAt: cur.startedAt } })
  return timerCommitReady(op, { write: true, seen: mine, commit: { running: cur, endedAt: mine.startedAt } })
}

// F1-3: the clock a timer op commits may be on a tracker this store hasn't
// loaded (another device made it after this one last loaded, and started
// its clock). Committed now, its session would be lost: commitClockAt has
// no tracker to put it on. So the op waits (a failure for now: its lane
// stops and is tried again) while a load runs, and is planned again once
// one that began after the wait has landed. Still not there then: none,
// when that load read the tracker's own place whole (the tracker is gone):
// the public listing of its collection for a public tracker, however a
// space's read or another public listing went, and that space's read of
// its collection for one in a space
// (trackerReadWhole); otherwise, or once TIMER_WAIT_MS has passed with no
// load landing, the session is written from the clock's own fields
// (commitClockFromFields).
const TIMER_WAIT_MS = 60 * 1000
const _timerWaits = new Map() // op id -> { seq: loadSeq at the wait, at: ms }
let _timerWantsLoad = false
// Whether the last applied load's public read came back partial (a read
// that failed), and which substrates' public tracker listings failed in it.
// A space read's failure says nothing of a public tracker, nor does another
// public listing's (follows, folders): one is judged by the listing of its
// own collection (trackerReadWhole).
let _lastPublicPartial = false
let _publicTrackerFails = new Set()
// Did the last applied load read whole the collection this tracker would
// be in? A public one: its substrate's public listing came back (a URI that
// names no tracker collection: the public read wasn't partial). One in a
// space: that space's read of its collection came back whole
// (`_spaceTrackerReads`; a space the merge didn't read, or a type it didn't
// cover, isn't).
function trackerReadWhole(uri) {
  if (!isSpaceUri(uri)) {
    const substrate = SUBSTRATE_OF[String(uri || '').split('/')[3]]
    return substrate ? !_publicTrackerFails.has(substrate) : !_lastPublicPartial
  }
  const p = parseSpaceUri(uri)
  return !!p?.collection && !!_spaceTrackerReads.get(p.spaceUri)?.has(p.collection)
}
const timerWait = () => Object.assign(new Error('The clock’s tracker hasn’t loaded here yet.'), { status: 503, code: 'TIMER_TRACKER_UNLOADED' })
function timerCommitReady(op, plan) {
  const uri = plan.commit?.running?.trackerUri
  if (!uri || currentTracker(uri)) {
    _timerWaits.delete(op.id)
    return plan
  }
  const w = _timerWaits.get(op.id)
  if (!w || (appliedLoadSeq <= w.seq && Date.now() - w.at < TIMER_WAIT_MS)) {
    if (!w) _timerWaits.set(op.id, { seq: loadSeq, at: Date.now() })
    _timerWantsLoad = true
    throw timerWait()
  }
  _timerWaits.delete(op.id)
  const loaded = appliedLoadSeq > w.seq
  return { ...plan, commit: { ...plan.commit, fromFields: !loaded || !trackerReadWhole(uri) } }
}
// After a timer op: note what the singleton holds, commit the clock that
// lost, and show another device's clock here, unless this device has moved
// on since (a newer timer write queued, or a clock of its own running).
// Only this tab's own op tells it what the singleton holds: another tab's
// clock, written by this tab's drain, was never shown here, so a start here
// must not take it for one it knowingly replaces.
function timerFlushed(op, plan, own = true) {
  if ('seen' in plan && own) _timerSeen = clockRef(plan.seen)
  if (plan.commit) commitClockAt(plan.commit.running, plan.commit.endedAt, { fromFields: !!plan.commit.fromFields }).catch(() => {})
  if (!plan.other && !plan.stopped) return
  const j = journal.get(op.key)
  if (j && j.op.id !== op.id) return
  const running = state.runningTimer
  if (running && !(op.type === 'put' && sameClock(running, clockFrom(op.record)))) return
  if (plan.stopped) {
    // Stopped on another device: it shows stopped here too.
    if (!running) return
    bumpTimerEpoch()
    set({ runningTimer: null })
    persist()
    pushToast('This clock was stopped on another device.', 'info', 4000)
    return
  }
  bumpTimerEpoch()
  set({ runningTimer: plan.other })
  persist()
}

// Write (or overwrite) the running-clock singleton from a UI-shape running object.
// `replaces` is a clock this write knowingly takes down, if any.
async function putRunningTimer(running, replaces = null) {
  bumpTimerEpoch()
  if (isLocalClock(running)) return persistNow()
  if (!did) return
  const collection = svc.TRACKER_COLLECTIONS.timer
  const record = {
    $type: collection,
    tracker: running.trackerUri,
    startedAt: running.startedAt,
    createdAt: running.startedAt,
  }
  if (running.category) record.category = running.category
  if (running.note) record.note = running.note
  // item 9: another tab stopped this very clock and its delete is still
  // queued (the clock still shows running here). A put now would replace
  // that delete under the one key, and put the stopped clock back up (its
  // session is already queued there): the stop stands, and it shows
  // stopped here too.
  if (await foreignQueuedStop(running)) {
    if (sameClock(state.runningTimer, running)) {
      bumpTimerEpoch()
      set({ runningTimer: null })
      persist()
      pushToast('This clock was stopped in another tab.', 'info', 4000)
    }
    return
  }
  // Another tab's clock still queued (see foreignQueuedClock).
  const foreign = await foreignQueuedClock(running, replaces)
  if (foreign) {
    const theirs = foreign.clock
    if (Date.parse(theirs.startedAt) > Date.parse(running.startedAt)) {
      // It began later: it runs, this one ends where it began, and its put
      // stays queued as it is.
      if (sameClock(state.runningTimer, running)) {
        bumpTimerEpoch()
        set({ runningTimer: theirs })
        persist()
      }
      await commitClockAt(running, theirs.startedAt)
      return
    }
    await commitClockAt(theirs, running.startedAt)
  }
  const clocks = await timerClocks(replaces)
  // F1-4: this very clock is up on the PDS as this device last saw it (a
  // category or note change to a running clock): if it isn't by the time
  // the put is written, another device stopped it (timerPlan). Not when
  // this tab's own stop or discard of it hasn't been written yet (an Undo,
  // its delete queued or on its way): this device is putting it back, and
  // its own delete landing first is no stop from elsewhere.
  const ownStop = journal.get(timerOpKey())
  const undoing = ownStop?.done === Infinity && ownStop.op.type === 'delete' && Array.isArray(ownStop.op.clocks) && ownStop.op.clocks.some((r) => refIs(r, running))
  const seenUp = refIs(_timerSeen, running) && !undoing
  await enqueue({ key: timerOpKey(), did, type: 'put', collection, rkey: 'self', record, space: null, ts: Date.now(), clocks, ...(seenUp ? { seenUp: true } : {}) })
}

// Clear the running clock locally + delete the PDS singleton. (Put→delete on the
// shared did::timer::self key coalesces, so a start+stop while offline nets to a
// delete — correct: the session entry is written separately.)
// A device-local clock (isLocalClock) never wrote the singleton, so it deletes
// nothing: the public record, if any, is another device's running clock.
async function clearRunningTimer() {
  const was = state.runningTimer
  const local = isLocalClock(was)
  bumpTimerEpoch()
  set({ runningTimer: null })
  if (local) persistNow()
  else persist()
  if (!local) await enqueueTimerDelete(was)
}

// Start the clock on a tracker. One global timer: if a clock is already running
// (this device or another, via the loaded singleton), stop+commit it first. The
// startedAt captured here is persisted to the PDS so another device can continue.
export async function startClock(tracker, { category, note } = {}) {
  if (noAccount()) return null
  if (!tracker?.uri) return null
  // Its session would go into a group closed to you: refused before the
  // clock running now is stopped.
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const prior = state.runningTimer ? await stopClock() : null
  // If the prior clock couldn't be committed (e.g. archived → kept alive), don't
  // clobber it with a new one.
  if (state.runningTimer) return prior
  const startedAt = nowIso()
  const running = { trackerUri: tracker.uri, startedAt, category: category ?? null, note: note ?? null }
  set({ runningTimer: running })
  persist()
  await putRunningTimer(running)
  return prior
}

// Stop the clock and commit the session. Single-flight: a concurrent stop/switch/
// double-tap rides the same in-flight promise, so the session commits once.
export function stopClock() {
  if (stopping) return stopping
  if (!state.runningTimer) return Promise.resolve(null)
  stopping = doStopClock().finally(() => {
    stopping = null
  })
  return stopping
}

async function doStopClock() {
  const running = state.runningTimer
  if (!running) return null
  const seconds = Math.round((Date.now() - Date.parse(running.startedAt)) / 1000)
  if (seconds < 1) {
    await clearRunningTimer() // a sub-second blip: discard, nothing to commit
    return null
  }
  const tracker = currentTracker(running.trackerUri)
  if (!tracker) {
    // A space tracker may be missing only because its space hasn't loaded
    // yet: keep the session for it then. Once it's gone for good (deleted on
    // another device, the space gone or left, spaces switched off) there's
    // nowhere to commit, and keeping it would block every other clock.
    if (isLocalClock(running)) {
      if (state.status === 'ready' && localClockOrphaned(running)) {
        await clearRunningTimer()
        pushToast('This clock’s tracker is gone, so its session wasn’t saved.', 'info', 4000)
        return null
      }
      pushToast('This clock’s tracker hasn’t loaded yet. Try again in a moment.', 'info', 4000)
      return null
    }
    // Only discard for a genuinely-gone tracker (store loaded). Before hydration,
    // keep the session so a reload doesn't destroy it.
    if (state.status === 'ready') await clearRunningTimer()
    return null
  }
  if (tracker.value?.archivedAt) {
    // Archived mid-session: addTimeEntry would refuse and the elapsed time would
    // be lost. Keep the clock running so the user can unarchive and stop it.
    pushToast('Unarchive this tracker to save the running session', 'info', 4000)
    return null
  }
  // A clock already running when its group closed to you still stops: its
  // session is kept in the outbox (held while the group is closed), so it
  // never blocks every other clock and is never thrown away.
  const result = await addTimeEntry(
    tracker,
    {
      startedAt: running.startedAt,
      endedAt: nowIso(),
      category: running.category,
      note: running.note,
    },
    { evenIfClosed: true },
  )
  // Only clear once the session is safely committed; on a hard refusal keep it.
  if (result?.ok) await clearRunningTimer()
  return result
}

// Abandon the running session without committing an entry.
export async function cancelClock() {
  if (!state.runningTimer) return
  await clearRunningTimer()
}

// Put back a clock that startClock stopped, as it was (its startedAt,
// category and note): the check-in's Undo after "Start the clock" stopped
// another tracker's clock. Only when no clock runs. Resolves { ok }.
export async function restoreClock(running) {
  if (noAccount()) return { ok: false }
  if (state.runningTimer || !running?.trackerUri || !Number.isFinite(Date.parse(running.startedAt || ''))) return { ok: false }
  const shut = closedRefusal(running.trackerUri)
  if (shut) return shut
  const next = { trackerUri: running.trackerUri, startedAt: running.startedAt, category: running.category ?? null, note: running.note ?? null }
  set({ runningTimer: next })
  persist()
  await putRunningTimer(next)
  return { ok: true }
}

// Change the running clock's category/note mid-session; re-put the singleton so
// the change syncs across devices (coalesces on the self key).
export function setClockCategory(category) {
  if (!state.runningTimer) return
  const running = { ...state.runningTimer, category: category ?? null }
  set({ runningTimer: running })
  persist()
  putRunningTimer(running).catch(() => {})
}

export function setClockNote(note) {
  if (!state.runningTimer) return
  const running = { ...state.runningTimer, note: note ?? null }
  set({ runningTimer: running })
  persist()
  putRunningTimer(running).catch(() => {})
}

// Resolve a multi-device double-stop: keep one session entry, delete the others
// (the ones the user didn't pick as official). Recomputes remaining conflicts.
// With `keep` (the session picked as official) it refuses, deleting nothing,
// when that session is gone already (deleted from Today meanwhile), so the
// last surviving stop is never the one dropped. → { ok }
export async function resolveTimerConflict(trackerUri, dropRkeys = [], { keep } = {}) {
  const tracker = currentTracker(trackerUri)
  if (!tracker) return { ok: false }
  if (keep && !(state.entriesByTracker[trackerUri] || []).some((e) => e.rkey === keep)) {
    set({ timerConflicts: conflictsOf(state.entriesByTracker) })
    return { ok: false }
  }
  for (const rkey of dropRkeys) {
    const entry = (state.entriesByTracker[trackerUri] || []).find((e) => e.rkey === rkey)
    if (entry) await deleteTimeEntry(tracker, entry)
  }
  set({ timerConflicts: conflictsOf(state.entriesByTracker) })
  return { ok: true }
}

// Reactive hook for the running clock (header chip, Quick Log banner, bars).
// It selects only the clock, so a write elsewhere doesn't re-render its users.
export function useClock() {
  const running = useSyncExternalStore(subscribe, () => state.runningTimer)
  return { running }
}

// Reactive hook for pending double-stop conflicts (the reconcile banner/sheet).
export function useTimerConflicts() {
  return useSyncExternalStore(subscribe, () => state.timerConflicts)
}

// ---- List pages (timestamped entries; many per day; TID rkey) ----
// A list entry is a regular …entry record with a TID rkey (time-sortable, so the
// repo listing is already a timeline), trackerKind 'list', value 1 (so
// count/streak aggregation works uniformly), text in `note`, an optional `title`,
// and an optional `choice` (for a choice-vocabulary list). Never routed through
// the per-day upsert paths above. Generalizes the old logbook page (+choice).
export async function addListEntry(tracker, { text, title, choice, date, images } = {}) {
  if (noAccount()) return { ok: false }
  const body = String(text || '').trim()
  const pick = String(choice || '').trim()
  if (!body && !pick) return { ok: false } // note-only or choice-only both allowed
  const shut = closedRefusal(tracker)
  if (shut) return shut
  if (refuseArchived(tracker)) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = generateRkey()
  const record = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'list',
    date: date || svc.todayLocalDate(),
    value: 1,
    visibility: tracker.value?.visibility || 'unlisted',
    createdAt: nowIso(),
  }
  if (body) record.note = body
  if (pick) record.choice = pick
  const head = String(title || '').trim()
  if (head) record.title = head
  // Already-uploaded blob refs from the composer (uploads can't ride the
  // outbox — the record embeds the server's refs), capped by the lexicon.
  if (Array.isArray(images) && images.length) record.images = images.slice(0, 4)
  const list = [...(state.entriesByTracker[tracker.uri] || []), { rkey, value: record }].sort(byEntryTime)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, rkey, record)
  // Every logbook page is a new entry — eligible for the auto-share cadence.
  maybeAutoShare(tracker, { isNew: true, note: body }).catch(() => {})
  return { ok: true, rkey }
}

// Edit one page in place (identified by rkey, not date — days hold many pages).
// Keeps the original date/createdAt/visibility so the timeline doesn't reorder.
// `images` (optional) replaces the photos: the ones kept plus any just
// uploaded (already blob refs, so this still rides the outbox); [] removes
// them all; undefined leaves them as they are.
export async function editListEntry(tracker, entry, { text, title, choice, images } = {}) {
  if (noAccount()) return { ok: false }
  if (!entry?.rkey) return { ok: false }
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const body = text !== undefined ? String(text || '').trim() : String(entry.value?.note || '').trim()
  const pick = choice !== undefined ? String(choice || '').trim() : String(entry.value?.choice || '').trim()
  if (!body && !pick) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const record = { ...entry.value }
  if (body) record.note = body
  else delete record.note
  if (pick) record.choice = pick
  else delete record.choice
  const head = title !== undefined ? String(title).trim() : entry.value?.title
  if (head) record.title = head
  else delete record.title
  if (Array.isArray(images)) {
    if (images.length) record.images = images.slice(0, 4)
    else delete record.images
  }
  const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === entry.rkey ? { ...e, value: record } : e))
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, entry.rkey, record)
  return { ok: true }
}

export async function deleteListEntry(tracker, entry) {
  if (noAccount()) return
  if (!entry?.rkey) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: (state.entriesByTracker[tracker.uri] || []).filter((e) => e.rkey !== entry.rkey) } })
  persist()
  await enqueueDelete(collection, entry.rkey, spaceOf(tracker))
}

// ---- Dataset rows (structured multi-field entries; many per day; TID rkey) ----
// A dataset row is a …entry record with a TID rkey, trackerKind 'dataset', and its
// data in `fields` ([{ key, value?/text?/choice? }]). Per R15 a dataset row has NO
// `value` key (a value:1 would corrupt SUM(value) leaderboard/leveling math);
// count/streak use per-day row counts instead. rkey-addressed merge (never
// date-keyed) — same proven pattern as list pages.
export async function addRow(tracker, { fields, date, note, images } = {}) {
  if (noAccount()) return { ok: false }
  const shut = closedRefusal(tracker)
  if (shut) return shut
  if (refuseArchived(tracker)) return { ok: false }
  const rows = Array.isArray(fields) ? fields.filter((f) => f && f.key != null) : []
  if (!rows.length) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = generateRkey()
  const record = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'dataset',
    date: date || svc.todayLocalDate(),
    // R15: NO value key for dataset — fields[] carries the data.
    fields: rows,
    visibility: tracker.value?.visibility || 'unlisted',
    createdAt: nowIso(),
  }
  const body = String(note || '').trim()
  if (body) record.note = body
  if (Array.isArray(images) && images.length) record.images = images.slice(0, 4)
  const list = [...(state.entriesByTracker[tracker.uri] || []), { rkey, value: record }].sort(byEntryTime)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, rkey, record)
  // Every row is a fresh datapoint — eligible for the auto-share cadence.
  maybeAutoShare(tracker, { isNew: true, note: body }).catch(() => {})
  return { ok: true, rkey }
}

// Edit one row in place (rkey-addressed). Never introduces a `value` key.
export async function editRow(tracker, entry, { fields, note } = {}) {
  if (noAccount()) return { ok: false }
  if (!entry?.rkey) return { ok: false }
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const collection = svc.TRACKER_COLLECTIONS.entry
  const record = { ...entry.value }
  if (fields !== undefined) {
    record.fields = Array.isArray(fields) ? fields.filter((f) => f && f.key != null) : []
  }
  if (note !== undefined) {
    const body = String(note || '').trim()
    if (body) record.note = body
    else delete record.note
  }
  const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === entry.rkey ? { ...e, value: record } : e))
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, entry.rkey, record)
  return { ok: true }
}

export async function deleteRow(tracker, entry) {
  if (noAccount()) return
  if (!entry?.rkey) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: (state.entriesByTracker[tracker.uri] || []).filter((e) => e.rkey !== entry.rkey) } })
  persist()
  await enqueueDelete(collection, entry.rkey, spaceOf(tracker))
}

// ---- Game sessions (score matches; many per day; TID rkey; live round edits) ----
// A game session is a …entry record (TID rkey, trackerKind 'game') whose match
// rounds live in `rounds[]`. It is created IN PROGRESS (startedAt set, endedAt/
// result absent) and edited round-by-round under the SAME rkey — the outbox
// coalesces repeated puts on that rkey, so a live match syncs as one record and a
// rapid burst of round-adds collapses to the final state. Reads are synchronous
// off the in-memory store (JS single-thread), so sequential edits never race.

const scoringOf = (tracker) => tracker?.value?.scoring || null
// The scale of the roundField the scoring aggregates (0 when unscored/absent).
// `count` aggregation yields a plain round count (scale 0), never the field scale.
function scoringScale(tracker) {
  const sc = scoringOf(tracker)
  if (!sc?.key || sc.aggregation === 'count') return 0
  const f = (tracker?.value?.roundFields || []).find((x) => x?.key === sc.key)
  return f?.scale || 0
}
// Sanitize a round into the lexicon shape { fields, oppFields? } (drops keyless
// values and an empty opponent side).
function normalizeRound(round) {
  const clean = (arr) => (Array.isArray(arr) ? arr.filter((f) => f && f.key != null) : [])
  const out = { fields: clean(round?.fields) }
  const opp = clean(round?.oppFields)
  if (opp.length) out.oppFields = opp
  return out
}
const isCricket = (tracker) => tracker?.value?.entryMode === 'cricket'
// Denormalize MY scored session total onto entry.value (scaled int) for cheap
// chart/leaderboard reads; omit `value` when there's no scoring or no data. Cricket
// denormalizes my POINTS (its own engine, not the single-key `scoring`).
function withGameTotal(tracker, record) {
  const out = { ...record }
  if (isCricket(tracker)) {
    out.value = cricketState({ value: record }).mine.points
    return out
  }
  const sc = scoringOf(tracker)
  if (sc?.key) {
    const scale = scoringScale(tracker)
    const real = gameSessionTotal({ value: record }, sc, { side: 'mine', scale })
    if (real != null) out.value = toStored(real, scale)
    else delete out.value
  }
  return out
}
const currentSession = (trackerUri, rkey) =>
  (state.entriesByTracker[trackerUri] || []).find((e) => e.rkey === rkey) || null
// rkey-addressed upsert of a session entry, keeping the list time-sorted.
function putGameSession(tracker, rkey, record) {
  const collection = svc.TRACKER_COLLECTIONS.entry
  const list = state.entriesByTracker[tracker.uri] || []
  const exists = list.some((e) => e.rkey === rkey)
  const next = (
    exists ? list.map((e) => (e.rkey === rkey ? { rkey, value: record } : e)) : [...list, { rkey, value: record }]
  ).sort(byEntryTime)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: next } })
  persist()
  return enqueuePut(collection, rkey, record)
}
// Resolve the effective result mode (versus defaults to derived, solo to none).
const resultModeOf = (tracker) =>
  tracker.value?.resultMode || (tracker.value?.format === 'solo' ? 'none' : 'derived')
// The result a record's scores give (cricket by its own engine), or null.
function scoredResult(tracker, record) {
  return isCricket(tracker)
    ? deriveCricketResult({ value: record })
    : deriveGameResult({ value: record }, scoringOf(tracker), { scale: scoringScale(tracker) })
}
// Stamp result onto a finished record (derive when the mode says so).
function stampResult(tracker, record, explicit) {
  let res = explicit
  if (res == null && resultModeOf(tracker) === 'derived') res = scoredResult(tracker, record)
  if (res === 'win' || res === 'loss' || res === 'draw') record.result = res
  return record
}
// A match's rounds changed: the running total follows, and on a FINISHED
// match whose result came from its scores, so does the result (a correction
// to last week's rounds must not leave the old Won in the record). A result
// set apart from the scores (picked by hand) stays as it was. endedAt, the
// day and auto-share are untouched: a correction is not a new match.
function withRounds(tracker, cur, rounds) {
  const record = withGameTotal(tracker, { ...cur.value, rounds })
  const finished = !!(cur.value?.endedAt || cur.value?.result)
  if (!finished || resultModeOf(tracker) !== 'derived') return record
  if (cur.value.result && cur.value.result !== scoredResult(tracker, cur.value)) return record
  delete record.result
  return stampResult(tracker, record)
}

// Start a match: create the in-progress session entry.
export async function startGameSession(tracker, { opponent, date } = {}) {
  if (noAccount()) return { ok: false }
  const shut = closedRefusal(tracker)
  if (shut) return shut
  if (refuseArchived(tracker)) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = generateRkey()
  const record = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'game',
    date: date || svc.todayLocalDate(),
    rounds: [],
    startedAt: nowIso(),
    visibility: tracker.value?.visibility || 'unlisted',
    createdAt: nowIso(),
  }
  const opp = String(opponent || '').trim()
  if (opp) record.opponent = opp
  await putGameSession(tracker, rkey, record)
  return { ok: true, rkey }
}

// Append a round to a live session, recomputing the running total.
export async function addGameRound(tracker, session, round) {
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const rounds = [...(cur.value.rounds || [])]
  rounds.push({ index: rounds.length, ...normalizeRound(round) })
  await putGameSession(tracker, session.rkey, withRounds(tracker, cur, rounds))
  return { ok: true }
}

// Edit one round in place (index-addressed).
export async function editGameRound(tracker, session, index, round) {
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const rounds = (cur.value.rounds || []).map((r, i) => (i === index ? { index: i, ...normalizeRound(round) } : r))
  await putGameSession(tracker, session.rkey, withRounds(tracker, cur, rounds))
  return { ok: true }
}

// Delete one round, re-indexing the remainder.
export async function deleteGameRound(tracker, session, index) {
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const rounds = (cur.value.rounds || []).filter((_, i) => i !== index).map((r, i) => ({ ...r, index: i }))
  await putGameSession(tracker, session.rkey, withRounds(tracker, cur, rounds))
  return { ok: true }
}

// End a match: stamp endedAt + result (derived unless manual/none or explicit),
// then fire the auto-share cadence (a finished match is the shareable datapoint).
export async function endGameSession(tracker, session, { result } = {}) {
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const record = stampResult(tracker, withGameTotal(tracker, { ...cur.value, endedAt: nowIso() }), result)
  await putGameSession(tracker, session.rkey, record)
  maybeAutoShare(tracker, { isNew: true }).catch(() => {})
  return { ok: true }
}

// Correct a finished match's result by hand (a mis-tapped Won): only the
// result changes. Unlike endGameSession it keeps endedAt and the day and
// never auto-shares, since a correction is not a new match. A result that
// isn't win/loss/draw clears it. → { ok }
export async function setGameResult(tracker, session, result) {
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const cur = currentSession(tracker.uri, session?.rkey)
  if (!cur) return { ok: false }
  const record = { ...cur.value }
  if (result === 'win' || result === 'loss' || result === 'draw') record.result = result
  else delete record.result
  await putGameSession(tracker, session.rkey, record)
  return { ok: true }
}

// Change who a match was played against (a typo would split head to head):
// rkey-addressed, the match keeps everything else. A blank name clears it.
export async function setGameOpponent(tracker, session, opponent) {
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const cur = currentSession(tracker.uri, session?.rkey)
  if (!cur) return { ok: false }
  const record = { ...cur.value }
  const opp = String(opponent || '').trim()
  if (opp) record.opponent = opp
  else delete record.opponent
  await putGameSession(tracker, session.rkey, record)
  return { ok: true }
}

// Abandon / delete a session (in-progress cancel or a finished-match delete).
export async function deleteGameSession(tracker, session) {
  if (noAccount()) return
  if (!session?.rkey) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: (state.entriesByTracker[tracker.uri] || []).filter((e) => e.rkey !== session.rkey) } })
  persist()
  await enqueueDelete(collection, session.rkey, spaceOf(tracker))
}
export const cancelGameSession = deleteGameSession

// Manually log a completed past match in one shot (rounds already assembled).
export async function logGameSession(tracker, { rounds, opponent, result, date } = {}) {
  if (noAccount()) return { ok: false }
  const shut = closedRefusal(tracker)
  if (shut) return shut
  if (refuseArchived(tracker)) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = generateRkey()
  const rs = (Array.isArray(rounds) ? rounds : []).map((r, i) => ({ index: i, ...normalizeRound(r) }))
  const base = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'game',
    date: date || svc.todayLocalDate(),
    rounds: rs,
    startedAt: nowIso(),
    endedAt: nowIso(),
    visibility: tracker.value?.visibility || 'unlisted',
    createdAt: nowIso(),
  }
  const opp = String(opponent || '').trim()
  if (opp) base.opponent = opp
  const record = stampResult(tracker, withGameTotal(tracker, base), result)
  await putGameSession(tracker, rkey, record)
  maybeAutoShare(tracker, { isNew: true }).catch(() => {})
  return { ok: true, rkey }
}

// Undo a list/dataset entry deletion: re-add the exact record (same rkey + value)
// and re-enqueue a put. The outbox coalesces by did::collection::rkey, so a restore
// that races the pending delete resolves to the put (record kept); after a flush it
// simply re-creates it. No-ops if the entry is somehow already back.
export async function restoreEntry(tracker, entry) {
  if (noAccount()) return
  if (!entry?.rkey || !entry.value) return
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const collection = svc.TRACKER_COLLECTIONS.entry
  const list = state.entriesByTracker[tracker.uri] || []
  if (list.some((e) => e.rkey === entry.rkey)) return
  const next = [...list, entry].sort((a, b) =>
    String(a.value?.createdAt || a.rkey).localeCompare(String(b.value?.createdAt || b.rkey)),
  )
  const entriesByTracker = { ...state.entriesByTracker, [tracker.uri]: next }
  // A restored time session may bring a double stop back (its card, not its toast).
  const timed = entry.value?.trackerKind === 'time'
  set(timed ? { entriesByTracker, timerConflicts: conflictsOf(entriesByTracker) } : { entriesByTracker })
  persist()
  await enqueuePut(collection, entry.rkey, entry.value)
}
// Flip a single entry's discoverability (feed/profile surfaces filter
// visibility='public'). Setting 'unlisted' hides just this one post from the
// broadcast feed without deleting it or touching the tracker's other entries.
// Substrate-agnostic: every entry is the same …entry collection.
export async function setEntryVisibility(tracker, entry, visibility) {
  if (noAccount()) return { ok: false }
  if (!entry?.rkey || !entry.value) return { ok: false }
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const vis = visibility === 'public' ? 'public' : 'unlisted'
  if ((entry.value.visibility || 'unlisted') === vis) return { ok: true }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const record = { ...entry.value, visibility: vis }
  const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === entry.rkey ? { ...e, value: record } : e))
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, entry.rkey, record)
  return { ok: true }
}

// ---- project milestone mutations (last-write-wins on the whole record) ----
// GLOBAL STRIPPING INVARIANT: the persisted milestones array must NEVER carry
// `done`/`doneAt` on a LINKED row (one with `trackerUri`). Linked completion is
// DERIVED at read time (projectMilestoneStatus → deriveGoalStatus), never stored,
// so a manual/derived flag can't round-trip into a write. putProject is the single
// store write chokepoint for the project record, so every mutation below — rename,
// move, remove, relink, toggle — passes through this strip. Manual milestones
// (no trackerUri) keep their persisted done/doneAt.
function stripLinkedDone(milestones) {
  return (milestones || []).map((m) => {
    if (m && m.trackerUri) {
      const { done, doneAt, ...keep } = m
      return keep
    }
    return m
  })
}
// A linked row may only name a tracker the project's own repo can reference
// (canReference): a public project naming a space tracker would publish it.
// Such a row (only possible in data written before the store checked) is kept
// as a plain, not-done step.
function keepReachableLinks(milestones, space) {
  return (milestones || []).map((m) => {
    if (!m?.trackerUri || canReference(space, m.trackerUri)) return m
    const { trackerUri, ...keep } = m
    return { ...keep, done: false }
  })
}
// The project lives where it was created: a project in a space is rewritten
// into that space, never the public repo (a project names no parent, so
// inferSpace can't place it).
function putProject(tracker, milestones) {
  if (noAccount()) return Promise.resolve({ ok: false })
  const shut = closedRefusal(tracker)
  if (shut) return Promise.resolve(shut)
  const collection = svc.TRACKER_COLLECTIONS.project
  const space = spaceOf(tracker)
  const record = { ...tracker.value, milestones: stripLinkedDone(keepReachableLinks(milestones, space)), $type: collection, updatedAt: nowIso() }
  set({ trackers: state.trackers.map((t) => (t.uri === tracker.uri ? { ...t, value: record } : t)) })
  persist()
  return enqueuePut(collection, tracker.rkey, record, space)
}
function refuseLink(project, trackerUri) {
  if (canReference(spaceOf(project), trackerUri)) return false
  // "The same group" is the project's own place when it is private; a public
  // project's, the tracker's.
  pushToast(leakWords('milestone', spaceOf(project) || trackerUri), 'error')
  return true
}
// Toggle a MANUAL milestone's completion. Refuses LINKED rows — their completion
// is derived from the linked tracker's goal and must never be hand-set.
export function toggleMilestone(tracker, milestoneId) {
  if (noAccount()) return Promise.resolve({ ok: false })
  const cur = currentTracker(tracker.uri) || tracker
  const shut = closedRefusal(cur)
  if (shut) return Promise.resolve(shut)
  // An archived project is read only, like every archived tracker's logging.
  if (refuseArchived(cur)) return Promise.resolve({ ok: false })
  const target = (cur.value.milestones || []).find((m) => m.id === milestoneId)
  if (target?.trackerUri) {
    pushToast('This milestone completes automatically from its linked tracker.')
    return Promise.resolve({ ok: false })
  }
  const becomingDone = target && !target.done
  haptic(becomingDone ? 'medium' : 'light')
  const ms = (cur.value.milestones || []).map((m) =>
    m.id === milestoneId ? { ...m, done: !m.done, doneAt: !m.done ? nowIso() : undefined } : m,
  )
  const res = putProject(cur, ms)
  // Completing a milestone can trigger an accountability share (state is already
  // updated by putProject's synchronous set()).
  if (becomingDone) maybeAutoShareMilestone(cur).catch(() => {})
  return res
}
export function addMilestone(tracker, title) {
  const cur = currentTracker(tracker.uri) || tracker
  const ms = [...(cur.value.milestones || []), { id: generateRkey(), title, done: false, order: (cur.value.milestones || []).length }]
  return putProject(cur, ms)
}
// Add a LINKED milestone: completion tracks another tracker's goal, so NO `done`
// is stored (putProject strips it anyway; we simply never set it).
export function addLinkedMilestone(tracker, { trackerUri, title }) {
  if (!trackerUri) return Promise.resolve({ ok: false })
  const cur = currentTracker(tracker.uri) || tracker
  if (refuseLink(cur, trackerUri)) return Promise.resolve({ ok: false })
  const ms = [...(cur.value.milestones || []), { id: generateRkey(), title, trackerUri, order: (cur.value.milestones || []).length }]
  return putProject(cur, ms)
}
// Change or clear a milestone's linked target. A non-empty trackerUri (re)links
// the row (dropping any manual done); an empty trackerUri converts it back to a
// manual, not-done milestone.
export function relinkMilestone(tracker, milestoneId, trackerUri) {
  const cur = currentTracker(tracker.uri) || tracker
  if (trackerUri && refuseLink(cur, trackerUri)) return Promise.resolve({ ok: false })
  const ms = (cur.value.milestones || []).map((m) => {
    if (m.id !== milestoneId) return m
    if (trackerUri) {
      const { done, doneAt, ...keep } = m
      return { ...keep, trackerUri }
    }
    const { trackerUri: _u, ...keep } = m
    return { ...keep, done: false, doneAt: undefined }
  })
  return putProject(cur, ms)
}
export function removeMilestone(tracker, milestoneId) {
  const cur = currentTracker(tracker.uri) || tracker
  return putProject(cur, (cur.value.milestones || []).filter((m) => m.id !== milestoneId))
}
export function renameMilestone(tracker, milestoneId, title) {
  const t = String(title || '').trim()
  if (!t) return Promise.resolve()
  const cur = currentTracker(tracker.uri) || tracker
  const ms = (cur.value.milestones || []).map((m) => (m.id === milestoneId ? { ...m, title: t } : m))
  return putProject(cur, ms)
}
// Move a milestone one slot up (-1) or down (+1), rewriting `order` to match
// the new array positions so the lexicon's order field stays truthful. The
// slots are the steps as drawn (utils/project.js#stepsInOrder: by `order`),
// not the record's array, which another client may have written out of order.
export function moveMilestone(tracker, milestoneId, dir) {
  const cur = currentTracker(tracker.uri) || tracker
  const ms = stepsInOrder(cur.value.milestones || [])
  const i = ms.findIndex((m) => m.id === milestoneId)
  const j = i + dir
  if (i < 0 || j < 0 || j >= ms.length) return Promise.resolve()
  ;[ms[i], ms[j]] = [ms[j], ms[i]]
  return putProject(cur, ms.map((m, k) => ({ ...m, order: k })))
}
// Move a milestone to a slot (the Reorder mechanic's drop, or its arrow key):
// the row leaves its place and the rows between shift by one — a MOVE, never a
// swap — then `order` is rewritten to the new array positions through the same
// putProject chokepoint moveMilestone uses. A slot past either end means that end.
export function moveMilestoneTo(tracker, milestoneId, toIndex) {
  const cur = currentTracker(tracker.uri) || tracker
  const ms = stepsInOrder(cur.value.milestones || [])
  const from = ms.findIndex((m) => m.id === milestoneId)
  if (from < 0 || !Number.isFinite(toIndex)) return Promise.resolve()
  const to = Math.max(0, Math.min(ms.length - 1, Math.trunc(toIndex)))
  if (to === from) return Promise.resolve()
  const [row] = ms.splice(from, 1)
  ms.splice(to, 0, row)
  return putProject(cur, ms.map((m, k) => ({ ...m, order: k })))
}
// Reorder milestones to match a full ordered list of ids (a drag-and-drop drop),
// rewriting `order` to the new positions. Ids not present are appended in their
// existing relative order so a stale list can never drop a milestone.
export function reorderMilestones(tracker, orderedIds) {
  const cur = currentTracker(tracker.uri) || tracker
  const ms = cur.value?.milestones || []
  const byId = new Map(ms.map((m) => [m.id, m]))
  const seen = new Set()
  const next = []
  for (const id of orderedIds) {
    const m = byId.get(id)
    if (m && !seen.has(id)) {
      next.push(m)
      seen.add(id)
    }
  }
  for (const m of stepsInOrder(ms)) if (!seen.has(m.id)) next.push(m)
  if (next.length !== ms.length) return Promise.resolve()
  return putProject(cur, next.map((m, k) => ({ ...m, order: k })))
}

// ---- project selectors (manual + derived-linked completion) ----
// Build a status-augmented milestone list. Each result is a FRESH object (never a
// mutation of the stored `m`), so a derived `done` can't leak back into a write.
//   manual → { ...m, done:<stored>, linked:false, goalStatus:null, broken:false }
//   linked → done derived from deriveGoalStatus(linkedTracker, entries).met===true
//     - linked tracker missing (deleted) → { done:false, broken:true }
//     - goal removed / unresolvable (met:null, data loaded) → broken-link
//     - entries not yet loaded → indeterminate (never a false complete)
export function projectMilestoneStatus(project) {
  const cur = currentTracker(project.uri) || project
  const ms = cur.value?.milestones || []
  return ms.map((m) => {
    if (!m.trackerUri) {
      return { ...m, done: !!m.done, linked: false, goalStatus: null, broken: false, indeterminate: false }
    }
    const linkedTracker = currentTracker(m.trackerUri)
    if (!linkedTracker) {
      return { ...m, done: false, linked: true, goalStatus: null, broken: true, indeterminate: false }
    }
    const entries = state.entriesByTracker[m.trackerUri]
    const goalStatus = deriveGoalStatus(linkedTracker, entries)
    const indeterminate = !!goalStatus?.indeterminate
    const met = goalStatus?.met === true
    // met:null with data loaded (no goal / archived-away goal) ⇒ broken link.
    const broken = !indeterminate && goalStatus?.met == null
    return { ...m, done: met, linked: true, goalStatus, broken, indeterminate }
  })
}
// Weighted completion fraction. Indeterminate (linked-but-unloaded) rows stay in
// the DENOMINATOR but are excluded from the NUMERATOR; if ANY row is
// indeterminate the caller should render the ring as indeterminate rather than a
// number (never a false 100%). Returns { percent (0..1), indeterminate, done, total }.
export function projectPercent(project) {
  const rows = projectMilestoneStatus(project)
  if (!rows.length) return { percent: 0, indeterminate: false, done: 0, total: 0 }
  let num = 0
  let den = 0
  let anyIndeterminate = false
  for (const r of rows) {
    const w = Number(r.weight) > 0 ? Number(r.weight) : 1
    den += w
    if (r.indeterminate) {
      anyIndeterminate = true
      continue // kept in denominator, excluded from numerator
    }
    if (r.done) num += w
  }
  return { percent: den ? num / den : 0, indeterminate: anyIndeterminate, done: num, total: den }
}

// ---- tracker mutations ----
// A tracker is created against one of the four substrate collections
// (number/list/dataset/project); the in-memory object carries `substrate`.
// `fields` already holds inputMethod / goal / fields[] / rollups / … shaped by the
// create sheet.
/**
 * Create a tracker.
 *
 * `opts.space` is an atproto Spaces URI: pass one and the tracker (and every
 * entry logged against it) is written to that permissioned repo instead of the
 * public one. Omit it — the default — and nothing changes: the tracker goes to
 * the public repo and onto the firehose as before.
 *
 * A tracker's destination is fixed at create. Moving one later would rewrite its
 * own at:// URI and every URI pointing at it (folder members, dashboard widgets,
 * challenge templates, linked milestones), so the app doesn't offer it.
 *
 * Resolves null, writing nothing, when refused: signed out, a group closed to
 * you, or a group on a group host that spaceStore#writableGroups doesn't
 * offer (refuseUnofferedGroup), each with its toast.
 */
export async function createTracker(substrate, fields, opts = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS[substrate]
  const space = opts.space || null
  if (refuseClosedGroup(space)) return null
  if (refuseUnofferedGroup(space)) return null
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, ...fields, createdAt: t0, updatedAt: t0 }
  // No visibility from the caller → the account default (D-6): absent means
  // unlisted, "Off your profile". A caller that passes one (a challenge clone
  // is always public) keeps it.
  if (record.visibility === undefined) record.visibility = getDefaultVisibility()
  cleanPrompt(record)
  // A tracker inside a space is already behind a membership perimeter, and the
  // app's broadcast surfaces (feed, public profiles, AppView) can't see it at
  // all — it never reaches the firehose. Stamping 'public' there would be a lie
  // the spec text would repeat back, so a space tracker is always unlisted.
  if (space) record.visibility = 'unlisted'
  // The leak rule: a copy of a space tracker made in the public repo (or
  // another space) doesn't name where it came from, and a project's linked
  // steps that point into another space become plain steps.
  if (record.source?.uri && !canReference(space, record.source.uri)) delete record.source
  if (Array.isArray(record.milestones)) record.milestones = keepReachableLinks(record.milestones, space)
  // New trackers inherit the account-wide engagement default (unless the create
  // flow set one explicitly). 'everyone' is the implicit default, so only a
  // stricter default is stamped — keeping records clean and the gate honest.
  if (record.engagement === undefined) {
    const def = state.preferences?.value?.defaultEngagement
    if (def && def !== 'everyone') record.engagement = def
  }
  const tracker = {
    substrate,
    uri: space ? buildSpaceRecordUri(space, did, collection, rkey) : svc.buildAtUri(did, collection, rkey),
    cid: null,
    rkey,
    ...(space ? { space } : {}),
    value: record,
  }
  set({ trackers: [tracker, ...state.trackers] })
  persist()
  await enqueuePut(collection, rkey, record, space)
  return tracker
}

// Copy/save another user's (or your own) tracker as a fresh record in your repo.
// `record` is the source tracker's field set (from the AppView or local state);
// `source` is { uri, did, handle } identifying the original. We strip identity
// and timestamps, take the account's default visibility rather than the
// original's (D-20; `opts.visibility` overrides it), and backlink to the origin.
// Entries/milestone-done state are the owner's history, so config carries over
// but a copied project resets MANUAL milestones to not-done and strips any
// stored done off LINKED milestones (their completion re-derives from the
// linked tracker).
export async function copyTracker(substrate, record, source, opts = {}) {
  const { $type, createdAt, updatedAt, archivedAt, visibility: _sourceVisibility, ...rest } = record || {}
  const fields = { ...rest }
  if (opts.visibility) fields.visibility = opts.visibility === 'public' ? 'public' : 'unlisted'
  if (Array.isArray(fields.milestones)) {
    fields.milestones = fields.milestones.map((m) => {
      if (m.trackerUri) {
        const { done, doneAt, ...keep } = m
        return keep
      }
      return { ...m, done: false, doneAt: undefined }
    })
  }
  // A copied connection starts tracking from now — carrying the original's
  // connectedAt would make the copy's first sync import history as live entries.
  if (fields.connection) {
    fields.connection = { ...fields.connection, connectedAt: nowIso() }
    delete fields.connection.backfilledAt
  }
  if (source?.uri) {
    fields.source = { uri: source.uri }
    if (source.did) fields.source.did = source.did
    if (source.handle) fields.source.handle = source.handle
  }
  // `opts.space` sends the copy to the same permissioned repo as its original.
  // Duplicating a track saved in a space must not quietly produce a PUBLIC
  // track with the same name, unit and schema on the firehose.
  return createTracker(substrate, fields, { space: opts.space })
}

export async function updateTracker(tracker, fields) {
  if (noAccount()) return
  // A tracker deleted this session: a put would bring it back (a sync or an
  // import still finishing, a page open on a stale copy).
  if (_deletedTrackers.has(tracker?.uri)) return
  const shut = closedRefusal(tracker)
  if (shut) return shut
  const collection = svc.TRACKER_COLLECTIONS[substrateOf(tracker)]
  const cur = currentTracker(tracker.uri) || tracker
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  if ('prompt' in fields) cleanPrompt(record)
  // The leak rule, as in createTracker.
  const space = spaceOf(cur)
  if (record.source?.uri && !canReference(space, record.source.uri)) delete record.source
  if ('milestones' in fields && Array.isArray(record.milestones)) record.milestones = stripLinkedDone(keepReachableLinks(record.milestones, space))
  set({ trackers: state.trackers.map((t) => (t.uri === tracker.uri ? { ...t, value: record } : t)) })
  persist()
  await enqueuePut(collection, tracker.rkey, record, space)
}
// A tracker's check-in question (D-1) is trimmed and clamped to the lexicon's
// 120; an empty one is removed, so the card words a question from the name.
function cleanPrompt(record) {
  const text = record.prompt == null ? '' : clampText(record.prompt, PROMPT_MAX)
  if (text) record.prompt = text
  else delete record.prompt
}
// Add or replace the tracker's embedded goal object.
export function setGoal(tracker, goal) {
  return updateTracker(tracker, { goal })
}
// Remove the goal entirely (an OPEN tracker), never leave a typeless {} behind.
// `goal: undefined` merges through updateTracker and drops the key on serialize.
export function clearGoal(tracker) {
  return updateTracker(tracker, { goal: undefined })
}
export function toggleArchive(tracker) {
  return updateTracker(tracker, { archivedAt: tracker.value?.archivedAt ? undefined : nowIso() })
}

// ---- auto-tracking (connect a foreign collection as the data source) ----
// Save the connection config onto the tracker record, then immediately derive
// its entries from the source collection so the UI fills in without a reload.
export async function connectTracker(tracker, connection) {
  // Editing an existing connection keeps its original connectedAt — re-stamping
  // would shift the forward-sync window and strand already-derived entries.
  const prev = (currentTracker(tracker.uri) || tracker).value?.connection
  const same = prev?.collection === connection?.collection
  const connectedAt = same && prev?.connectedAt ? prev.connectedAt : nowIso()
  const conn = { ...connection, connectedAt }
  // The days before connectedAt are still the ones an import brought in.
  if (same && prev?.backfilledAt && !conn.backfilledAt) conn.backfilledAt = prev.backfilledAt
  const res = await updateTracker(tracker, { connection: conn })
  if (res?.refused) return res
  await refreshConnection(tracker) // reads the freshly-updated tracker from state
}
// Stop auto-tracking. The already-materialized entries are real logs, so we keep
// them (manual logging re-enables and the user can edit/delete them from now on);
// only the connection config is removed so no further sync runs.
export async function disconnectTracker(tracker) {
  const res = await updateTracker(tracker, { connection: undefined })
  if (!res?.refused) noteConnection(tracker?.uri, null)
  return res
}
export function setVisibility(tracker, visibility) {
  return updateTracker(tracker, { visibility })
}

export async function deleteTracker(tracker) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS[substrateOf(tracker)]
  const space = spaceOf(tracker)
  const entries = state.entriesByTracker[tracker.uri] || []
  // Its entries on the days a cut snapshot (or a listing cut at its cap)
  // left out aren't known here yet: the next load that reads them whole
  // deletes them (sweepOrphans).
  if (scopeCut(space || 'public') && !_orphans.some((o) => o.uri === tracker.uri)) {
    _orphans = [..._orphans, { uri: tracker.uri, space }]
    writeOrphans()
  }
  noteConnection(tracker.uri, null)
  const nextE = { ...state.entriesByTracker }
  delete nextE[tracker.uri]
  set({ trackers: state.trackers.filter((t) => t.uri !== tracker.uri), entriesByTracker: nextE })
  persist()
  forgetRefused(tracker.uri)
  // A clock running on it has nowhere to commit: cancel it.
  if (state.runningTimer?.trackerUri === tracker.uri) await clearRunningTimer()
  await enqueueDelete(collection, tracker.rkey, space)
  // Also delete the tracker's entry records — they're world-readable PDS records
  // that would otherwise orphan in the repo (and keep resurfacing on reload).
  // One bulk transaction: per-op enqueues would be O(N) IDB round-trips and
  // widen the window where closing the app strands un-enqueued deletes.
  await enqueueDeletes(svc.TRACKER_COLLECTIONS.entry, entries.map((e) => e.rkey).filter(Boolean), space)
  // Drop the deleted tracker from any folder that referenced it (not one in
  // a group closed to you: nothing can be written there).
  const affected = state.folders.filter((f) => (f.value?.members || []).includes(tracker.uri) && !isSpaceClosed(spaceOf(f)))
  for (const f of affected) {
    await updateFolder(f, { members: (f.value?.members || []).filter((m) => m !== tracker.uri) })
  }
  // And from every check-in that asked about it (one write of the setup record).
  // Past occurrences keep the URI: they're history. A setup that can't be read
  // keeps it too; the check-in skips a missing tracker when it asks.
  const list = (await confirmSingleton('checkins')) ? checkinList() : []
  if (list.some((c) => (c.trackers || []).includes(tracker.uri))) {
    await putCheckins({ checkins: list.map((c) => ({ ...c, trackers: (c.trackers || []).filter((u) => u !== tracker.uri) })) })
  }
}

// ---- folder mutations (groups of trackers/challenges; embedded member URIs) ----
// A folder's members, minus any its repo can't name (the leak rule): a public
// folder never lists a space tracker or challenge. The screens offer only
// same-repo members (utils/spaceUri.js#sameRepo); this is the store's backstop.
function reachableMembers(members, space) {
  const list = Array.isArray(members) ? members : []
  const kept = list.filter((u) => typeof u === 'string' && canReference(space, u))
  if (kept.length < list.length) pushToast(leakWords('folder', list.filter((u) => !kept.includes(u))), 'error')
  return kept
}

// Folders are created in the public repo (a group's descriptor folder is
// written into its space by spaceService).
export async function createFolder(fields = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.folder
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, visibility: 'unlisted', members: [], ...fields, createdAt: t0, updatedAt: t0 }
  record.members = reachableMembers(record.members, null)
  const folder = { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record }
  set({ folders: [folder, ...state.folders] })
  persist()
  await enqueuePut(collection, rkey, record)
  return folder
}

function currentFolder(uri) {
  return state.folders.find((f) => f.uri === uri)
}

export async function updateFolder(folder, fields = {}) {
  if (noAccount()) return
  const shut = closedRefusal(currentFolder(folder.uri) || folder)
  if (shut) return shut
  const collection = svc.TRACKER_COLLECTIONS.folder
  const cur = currentFolder(folder.uri) || folder
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  if ('members' in fields) record.members = reachableMembers(record.members, spaceOf(cur))
  set({ folders: state.folders.map((f) => (f.uri === folder.uri ? { ...f, value: record } : f)) })
  persist()
  // A folder names no parent, so `inferSpace` can't place it: the destination
  // has to come from the folder's OWN uri. A group's name is a descriptor
  // folder inside its space, and writing the edit to the public repo instead
  // would publish the group's name and every space track it lists.
  await enqueuePut(collection, folder.rkey, record, spaceOf(cur))
}

// Add/remove a member (tracker or challenge AT-URI) from a folder.
export function toggleFolderMember(folder, memberUri) {
  const cur = currentFolder(folder.uri) || folder
  const members = cur.value?.members || []
  const next = members.includes(memberUri) ? members.filter((m) => m !== memberUri) : [...members, memberUri]
  return updateFolder(cur, { members: next })
}

export async function deleteFolder(folder) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.folder
  set({ folders: state.folders.filter((f) => f.uri !== folder.uri) })
  persist()
  await enqueueDelete(collection, folder.rkey, spaceOf(folder))
}

// ---- challenge mutations (created by me) + participation (challenges I joined) ----
/**
 * Create a challenge.
 *
 * `opts.space` puts it in a group space: the challenge record, everyone's
 * participant records, their cloned trackers and their entries all live in that
 * permissioned repo, so only members can read the field. Without it, nothing
 * changes — a public challenge on the public network, as before.
 */
// A challenge's template can carry a project's milestones, linked ones
// included: the links it can't name (the leak rule) become plain steps.
function reachableTemplate(record, space) {
  const ms = record.template?.milestones
  if (Array.isArray(ms)) record.template = { ...record.template, milestones: keepReachableLinks(ms, space) }
  return record
}

export async function createChallenge(fields = {}, opts = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.challenge
  const space = opts.space || null
  if (refuseClosedGroup(space)) return null
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = reachableTemplate({ $type: collection, visibility: 'public', ...fields, createdAt: t0, updatedAt: t0 }, space)
  // A challenge inside a space can't reach the feed or the AppView at all, so
  // 'public' would describe a reach it doesn't have.
  if (space) record.visibility = 'unlisted'
  const challenge = {
    uri: space ? buildSpaceRecordUri(space, did, collection, rkey) : svc.buildAtUri(did, collection, rkey),
    cid: null,
    rkey,
    ...(space ? { space } : {}),
    value: record,
  }
  set({ challenges: [challenge, ...state.challenges] })
  persist()
  await enqueuePut(collection, rkey, record, space)
  return challenge
}

export async function updateChallenge(challenge, fields = {}) {
  if (noAccount()) return
  const cur = state.challenges.find((c) => c.uri === challenge.uri) || challenge
  const shut = closedRefusal(cur)
  if (shut) return shut
  const collection = svc.TRACKER_COLLECTIONS.challenge
  const record = reachableTemplate({ ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }, spaceOf(cur))
  set({ challenges: state.challenges.map((c) => (c.uri === challenge.uri ? { ...c, value: record } : c)) })
  persist()
  await enqueuePut(collection, challenge.rkey, record, spaceOf(cur))
}

export async function deleteChallenge(challenge) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.challenge
  set({ challenges: state.challenges.filter((c) => c.uri !== challenge.uri) })
  persist()
  await enqueueDelete(collection, challenge.rkey, spaceOf(challenge))
}

const PARTICIPANT_NAME_GRAPHEMES = 64
const PARTICIPANT_NAME_BYTES = 100
const COMMENT_GRAPHEMES = 1500
const COMMENT_BYTES = 3000

// Join a challenge by writing a participant record to my own repo, binding one
// of my trackers whose public entries get scored. Deterministic rkey per
// challenge → re-joining (e.g. switching trackers) upserts, no duplicate.
// `substrate` denormalizes the bound tracker's substrate (written to the
// `trackerKind` field); `joinedVia` records clone vs bind.
export async function joinChallenge({ challengeUri, trackerUri, substrate, joinedVia, displayName }) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.challengeParticipant
  // Joining a group challenge writes the participant record into the same
  // space the challenge lives in — otherwise it would announce on the public
  // firehose that you joined something private, and name the group's URI.
  const space = spaceOfUri(challengeUri)
  if (refuseClosedGroup(space)) return null
  // The record names the tracker too, so the tracker has to live where the
  // challenge does: a space tracker bound to a public challenge would publish
  // the space, and one from another space would show it to the group.
  if ((spaceOfUri(trackerUri) || null) !== (space || null)) {
    pushToast(leakWords('challenge'), 'error')
    return null
  }
  const rkey = await deterministicRkey(`${did}|${challengeUri}`)
  const record = {
    $type: collection,
    challenge: challengeUri,
    tracker: trackerUri,
    trackerKind: substrate,
    createdAt: nowIso(),
  }
  if (joinedVia) record.joinedVia = joinedVia
  // The lexicon holds a participant's name to 100 bytes (a long Bluesky name,
  // or one in CJK or emoji, can pass that), cut on a grapheme boundary.
  const name = clampToLexicon(String(displayName || '').trim(), PARTICIPANT_NAME_GRAPHEMES, PARTICIPANT_NAME_BYTES)
  if (name) record.displayName = name
  const participation = {
    uri: space ? buildSpaceRecordUri(space, did, collection, rkey) : svc.buildAtUri(did, collection, rkey),
    cid: null,
    rkey,
    ...(space ? { space } : {}),
    value: record,
  }
  const others = state.participations.filter((p) => p.value?.challenge !== challengeUri)
  set({ participations: [participation, ...others] })
  persist()
  await enqueuePut(collection, rkey, record, space)
  return participation
}

// Join by cloning the challenge's template into a fresh PUBLIC tracker that
// carries the challenge's goal, so everyone competes on an identical metric and
// the entries are scored on the leaderboard. Falls back to a bare tracker when
// the challenge has no template.
export async function joinChallengeByClone(challenge, displayName) {
  if (noAccount()) return null
  const v = challenge?.value || {}
  const substrate = v.substrate
  if (!substrate) return null
  const tpl = v.template || {}
  const record = { name: v.name || 'Challenge', visibility: 'public' }
  if (v.icon || tpl.icon) record.icon = v.icon || tpl.icon
  if (substrate !== 'project') {
    record.inputMethod =
      tpl.inputMethod || (substrate === 'dataset' ? 'form' : substrate === 'time' ? 'clock' : 'value')
  }
  for (const k of ['unit', 'scale', 'rating', 'vocabulary', 'categories', 'fields', 'rollups']) {
    if (tpl[k] !== undefined) record[k] = tpl[k]
  }
  if (substrate === 'project') {
    // A cloned project starts fresh — manual milestones reset to not-done.
    record.milestones = (tpl.milestones || []).map(({ done, doneAt, ...m }) => ({ ...m, done: false }))
    record.startDate = nowIso()
  }
  if (v.goal && v.goal.type) record.goal = v.goal
  // The clone lands wherever the challenge lives: a public challenge gets a
  // public tracker (so the AppView can score it), a group challenge gets one
  // inside the group space (so only members can).
  const space = spaceOf(challenge)
  if (space) record.visibility = 'unlisted'
  const tracker = await createTracker(substrate, record, { space })
  // Refused (a group closed to you, a group host's group not offered for
  // new data, signed out): nothing was made.
  if (!tracker) return null
  // Backlink to the challenge as the copy source (parity with copyTracker).
  await updateTracker(tracker, { source: { uri: challenge.uri } })
  await joinChallenge({ challengeUri: challenge.uri, trackerUri: tracker.uri, substrate, joinedVia: 'clone', displayName })
  return tracker
}

export async function leaveChallenge(challengeUri) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.challengeParticipant
  const mine = state.participations.find((p) => p.value?.challenge === challengeUri)
  if (!mine) return
  set({ participations: state.participations.filter((p) => p.uri !== mine.uri) })
  persist()
  await enqueueDelete(collection, mine.rkey, spaceOf(mine))
}

// ---- comments (reply on a tracker/entry/challenge) ----
// Written to my own repo; the AppView aggregates them and derives a reply
// notification for the subject's author (subjectDid). Not cached in local state —
// others' comments surface via the AppView once the consumer is deployed.
//
// A reply on something in a space follows it into that space when the space's
// type declares comments (a group does: members reply to each other there),
// and is refused otherwise (the personal space has no one to reply to, and a
// public reply would publish the subject's URI). Returns the comment, with a
// space-form `uri` and `space` for one written into a space, or null when
// refused.
export async function postComment({ subjectUri, subjectDid, subjectCollection, text, visibility = 'public' }) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.comment
  const space = spaceOfUri(subjectUri)
  if (space && !spaceAcceptsCollection(parseSpaceUri(space)?.type, collection)) {
    pushToast(leakWords('comment', subjectUri), 'error')
    return null
  }
  if (refuseClosedGroup(space)) return null
  const rkey = generateRkey()
  const record = {
    $type: collection,
    subject: subjectUri,
    // The comment lexicon's limits: 1500 graphemes, 3000 bytes.
    text: clampToLexicon(String(text || '').trim(), COMMENT_GRAPHEMES, COMMENT_BYTES),
    // No broadcast surface can see inside a space, so 'public' would claim a
    // reach the reply doesn't have (the rule trackers and challenges follow).
    visibility: space ? 'unlisted' : visibility,
    createdAt: nowIso(),
  }
  if (subjectDid) record.subjectDid = subjectDid
  if (subjectCollection) record.subjectCollection = subjectCollection
  await enqueuePut(collection, rkey, record, space)
  return {
    uri: space ? buildSpaceRecordUri(space, did, collection, rkey) : svc.buildAtUri(did, collection, rkey),
    rkey,
    ...(space ? { space } : {}),
    value: record,
  }
}

// ---- social graph: follows (accounts I follow) ----
// A follow record is written to my own repo; the AppView aggregates the graph to
// power the following feed and follower/following counts. Deterministic rkey per
// (me, subject) → re-following upserts (no duplicate); unfollow deletes.
export async function followUser(subjectDid) {
  if (noAccount()) return
  // Blocking means no follow (blockUser drops one): unblock first.
  if (!subjectDid || subjectDid === did || isFollowing(subjectDid) || isBlocked(subjectDid)) return
  const collection = svc.TRACKER_COLLECTIONS.follow
  const rkey = await deterministicRkey(`${did}|${subjectDid}`)
  const record = { $type: collection, subject: subjectDid, createdAt: nowIso() }
  const follow = { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record }
  set({ follows: [follow, ...state.follows.filter((f) => f.value?.subject !== subjectDid)] })
  persist()
  await enqueuePut(collection, rkey, record)
}

export async function unfollowUser(subjectDid) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.follow
  const mine = state.follows.find((f) => f.value?.subject === subjectDid)
  const rkey = mine?.rkey || (await deterministicRkey(`${did}|${subjectDid}`))
  set({ follows: state.follows.filter((f) => f.value?.subject !== subjectDid) })
  persist()
  await enqueueDelete(collection, rkey)
}

// ---- engagement: likes on activity (feed entries / trackers / challenges) ----
// Deterministic rkey per (me, subject) → one like per subject; unlike deletes.
// Only my own likes live in local state (for instant liked/unliked feedback);
// aggregate counts and others' likes come from the AppView via feedService.
//
// A like on something in a space is refused: the like record is public and
// names its subject (it would publish the space), and no space type declares
// likes, so it can't follow the subject in. Resolves { ok } ({ ok: false,
// reason: 'space' } when refused).
export async function likeSubject({ subjectUri, subjectDid, subjectCollection }) {
  if (noAccount()) return { ok: false }
  if (!subjectUri) return { ok: false }
  if (isSpaceUri(subjectUri)) {
    pushToast(leakWords('like', subjectUri), 'error')
    return { ok: false, reason: 'space' }
  }
  if (isLiked(subjectUri)) return { ok: true }
  haptic('light')
  const collection = svc.TRACKER_COLLECTIONS.like
  const rkey = await deterministicRkey(`${did}|${subjectUri}`)
  const record = { $type: collection, subject: subjectUri, createdAt: nowIso() }
  if (subjectDid) record.subjectDid = subjectDid
  if (subjectCollection) record.subjectCollection = subjectCollection
  const like = { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record }
  set({ likes: [like, ...state.likes.filter((l) => l.value?.subject !== subjectUri)] })
  persist()
  await enqueuePut(collection, rkey, record)
  return { ok: true }
}

export async function unlikeSubject(subjectUri) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.like
  const mine = state.likes.find((l) => l.value?.subject === subjectUri)
  const rkey = mine?.rkey || (await deterministicRkey(`${did}|${subjectUri}`))
  set({ likes: state.likes.filter((l) => l.value?.subject !== subjectUri) })
  persist()
  await enqueueDelete(collection, rkey)
}

// ---- moderation: blocks (accounts I've blocked) ----
// An app-scoped block written to my own repo (a public record like follow, but
// the app hides each account's content from the other on its social surfaces).
// Deterministic rkey per (me, subject) → re-blocking upserts; unblock deletes.
// Mirrors followUser/unfollowUser exactly. Blocking someone I follow also drops
// the follow (you can't block-and-follow) — matching Bluesky's block semantics.
export async function blockUser(subjectDid) {
  if (noAccount()) return
  if (!subjectDid || subjectDid === did || isBlocked(subjectDid)) return
  const collection = svc.TRACKER_COLLECTIONS.block
  const rkey = await deterministicRkey(`${did}|${subjectDid}`)
  const record = { $type: collection, subject: subjectDid, createdAt: nowIso() }
  const block = { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record }
  set({ blocks: [block, ...state.blocks.filter((b) => b.value?.subject !== subjectDid)] })
  persist()
  await enqueuePut(collection, rkey, record)
  // Drop any follow of a blocked account (best-effort; ignore if not following).
  if (isFollowing(subjectDid)) unfollowUser(subjectDid).catch(() => {})
}

export async function unblockUser(subjectDid) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.block
  const mine = state.blocks.find((b) => b.value?.subject === subjectDid)
  const rkey = mine?.rkey || (await deterministicRkey(`${did}|${subjectDid}`))
  set({ blocks: state.blocks.filter((b) => b.value?.subject !== subjectDid) })
  persist()
  await enqueueDelete(collection, rkey)
}

// ---- moderation: engagement gate defaults ----
// Account-wide default for who may like/reply to my trackers: what a NEW
// tracker is stamped with (createTracker), never read by a viewer, so a
// tracker without its own `engagement` is open to everyone
// (utils/engagement.js#effectiveEngagement). On the singleton preferences
// record. Per-tracker modes go through setTrackerEngagement or updateTracker;
// applyEngagementToAll stamps it onto existing trackers.
export function setDefaultEngagement(mode) {
  return savePreferences({ defaultEngagement: mode || 'everyone' })
}
// Account-wide default visibility for new trackers and copies (D-6, D-20).
export function setDefaultVisibility(visibility) {
  return savePreferences({ defaultVisibility: visibility === 'public' ? 'public' : 'unlisted' })
}
// "Show my streak on my profile" (D-10, D-16), on the public preferences record
// so other people's clients can honour it.
export function setShowStreak(on) {
  return savePreferences({ showStreak: !!on })
}
// Set (or clear, with a falsy mode: viewers then read 'everyone') a single
// tracker's engagement gate.
export function setTrackerEngagement(tracker, mode) {
  return updateTracker(tracker, { engagement: mode || undefined })
}
// Stamp the given engagement mode onto EVERY tracker (the "apply across all
// trackers" action). Overwrites any per-tracker override — a deliberate bulk set.
// `include(tracker)` narrows the set (You's settings pass "not in a space": a
// space tracker can't be liked or replied to); a tracker that already says
// `mode` is counted but not rewritten. Returns the number of trackers the
// set covers. Rides the offline-first outbox.
export async function applyEngagementToAll(mode, { include } = {}) {
  const m = mode || 'everyone'
  const list = state.trackers.filter((t) => (typeof include === 'function' ? include(t) : true))
  for (const t of list) {
    if (t.value?.engagement === m) continue
    await updateTracker(t, { engagement: m })
  }
  return list.length
}

// ---- analytics dashboards + widgets (report layouts) ----
// A dashboard is a titled report holding an ORDERED list of widget AT-URIs (like
// a folder holds members). Each widget is its own record backlinking to the
// dashboard + the tracker it charts. All offline-first: optimistic local update,
// durable outbox op, background flush.
function currentDashboard(uri) {
  return state.dashboards.find((d) => d.uri === uri)
}
function currentWidget(uri) {
  return state.widgets.find((w) => w.uri === uri)
}

export async function createDashboard(fields = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.dashboard
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, visibility: 'unlisted', widgets: [], ...fields, createdAt: t0, updatedAt: t0 }
  const dashboard = { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record }
  set({ dashboards: [dashboard, ...state.dashboards] })
  persist()
  await enqueuePut(collection, rkey, record)
  return dashboard
}

export async function updateDashboard(dashboard, fields = {}) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.dashboard
  const cur = currentDashboard(dashboard.uri) || dashboard
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  set({ dashboards: state.dashboards.map((d) => (d.uri === dashboard.uri ? { ...d, value: record } : d)) })
  persist()
  await enqueuePut(collection, dashboard.rkey, record)
}

// Delete a dashboard and every widget record it owns (no orphans left behind).
export async function deleteDashboard(dashboard) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.dashboard
  const cur = currentDashboard(dashboard.uri) || dashboard
  const memberUris = new Set(cur.value?.widgets || [])
  const owned = state.widgets.filter((w) => memberUris.has(w.uri) || w.value?.dashboard === dashboard.uri)
  set({
    dashboards: state.dashboards.filter((d) => d.uri !== dashboard.uri),
    widgets: state.widgets.filter((w) => !owned.some((o) => o.uri === w.uri)),
  })
  persist()
  await enqueueDelete(collection, dashboard.rkey)
  for (const w of owned) await enqueueDelete(svc.TRACKER_COLLECTIONS.dashboardWidget, w.rkey)
}

// Create a widget, then append its URI to the parent dashboard's ordered list.
export async function createWidget(dashboardUri, fields = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.dashboardWidget
  // A widget is a personal report record in the PUBLIC repo, and it stores the
  // at:// URI of the tracker it charts. For a tracker in a permissioned space
  // that URI names the space and the record — so publishing the widget would
  // broadcast both the existence of the private tracker and where to find it.
  // Charting private trackers needs dashboards that live in the space too;
  // until then this is refused rather than quietly leaked. See docs/SPACES.md.
  if (fields.tracker && !canReference(null, fields.tracker)) {
    pushToast(leakWords('widget', fields.tracker), 'error')
    return null
  }
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, dashboard: dashboardUri, ...fields, createdAt: t0, updatedAt: t0 }
  const widget = { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record }
  set({ widgets: [widget, ...state.widgets] })
  persist()
  await enqueuePut(collection, rkey, record)
  const dash = currentDashboard(dashboardUri)
  if (dash) await updateDashboard(dash, { widgets: [...(dash.value?.widgets || []), widget.uri] })
  return widget
}

export async function updateWidget(widget, fields = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.dashboardWidget
  // Same rule as createWidget: re-pointing a widget at a space tracker is refused.
  if (fields.tracker && !canReference(null, fields.tracker)) {
    pushToast(leakWords('widget', fields.tracker), 'error')
    return null
  }
  const cur = currentWidget(widget.uri) || widget
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  set({ widgets: state.widgets.map((w) => (w.uri === widget.uri ? { ...w, value: record } : w)) })
  persist()
  await enqueuePut(collection, widget.rkey, record)
}

export async function deleteWidget(widget) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.dashboardWidget
  const cur = currentWidget(widget.uri) || widget
  set({ widgets: state.widgets.filter((w) => w.uri !== widget.uri) })
  persist()
  await enqueueDelete(collection, widget.rkey)
  const dash = currentDashboard(cur.value?.dashboard)
  if (dash) await updateDashboard(dash, { widgets: (dash.value?.widgets || []).filter((u) => u !== widget.uri) })
}

// Persist a new widget order (array of widget URIs) on the dashboard record.
export function reorderWidgets(dashboard, orderedUris) {
  return updateDashboard(dashboard, { widgets: orderedUris })
}

// The dashboard's widgets, resolved + ordered per its `widgets` array. Any URIs
// that no longer resolve (deleted out from under us) are dropped.
export function widgetsForDashboard(dashboardUri) {
  const dash = currentDashboard(dashboardUri)
  if (!dash) return []
  const byUri = new Map(state.widgets.map((w) => [w.uri, w]))
  return (dash.value?.widgets || []).map((u) => byUri.get(u)).filter(Boolean)
}
export function dashboardByUri(uri) {
  return currentDashboard(uri) || null
}

// ---- the 'self' singletons: a merge-write needs the record it merges over ----
// See `known`. Every merge-writer of a singleton checks singletonKnown first
// (synchronous, so the usual path stays instant) and otherwise awaits
// singletonReady, which reads the record now or refuses the write.
const SINGLETON_LOADERS = {
  preferences: svc.loadPreferences,
  progress: svc.loadProgress,
  referral: svc.loadReferral,
  profile: svc.loadProfile,
  checkins: svc.loadCheckins,
}
const SINGLETON_COLLECTION = Object.fromEntries(Object.entries(SINGLETON_SLICE).map(([collection, slice]) => [slice, collection]))
const NOT_LOADED = {
  preferences: 'Your settings haven’t loaded yet. Try again in a moment.',
  profile: 'Your profile hasn’t loaded yet. Try again in a moment.',
  checkins: 'Your check-ins haven’t loaded yet. Try again in a moment.',
}
const singletonKnown = (slice) => state[slice] != null || known.has(slice)
const _confirming = new Map()

// True when the store's value for `slice` is a record or a confirmed absence,
// else after reading the record now (online only). A write still queued for it
// from an earlier session is what the drain will put, so that is the base.
function confirmSingleton(slice) {
  if (singletonKnown(slice)) return Promise.resolve(true)
  if (!agent || !did || !isOnline() || !SINGLETON_LOADERS[slice]) return Promise.resolve(false)
  if (_confirming.has(slice)) return _confirming.get(slice)
  const gen = sessionGen
  const p = (async () => {
    try {
      const rec = await SINGLETON_LOADERS[slice](agent, did)
      const op = await outbox.getOp(outbox.opKey(did, SINGLETON_COLLECTION[slice], 'self')).catch(() => null)
      if (gen !== sessionGen) return false
      if (singletonKnown(slice)) return true // a load landed meanwhile
      const value = op ? (op.type === 'put' ? { uri: svc.buildAtUri(did, op.collection, 'self'), cid: null, rkey: 'self', value: op.record } : null) : rec
      known.add(slice)
      set({ [slice]: value })
      persist()
      return true
    } catch {
      return false
    } finally {
      _confirming.delete(slice)
    }
  })()
  _confirming.set(slice, p)
  return p
}
// confirmSingleton, saying so when the write is refused.
async function singletonReady(slice) {
  if (await confirmSingleton(slice)) return true
  if (NOT_LOADED[slice]) pushToast(NOT_LOADED[slice], 'info', 4000)
  return false
}

// ---- preferences (synced singleton: handedness, theme) ----
// Merge-write the user's 'self' preferences record so device-local settings sync
// across devices. Offline-first like every other write: optimistic local update,
// durable outbox op, background flush. rkey is the literal 'self'.
export async function savePreferences(fields = {}) {
  if (!did) return
  if (!singletonKnown('preferences') && !(await singletonReady('preferences'))) return
  const collection = svc.TRACKER_COLLECTIONS.preferences
  const rkey = 'self'
  const cur = state.preferences?.value || {}
  const record = { ...cur, ...fields, $type: collection, createdAt: cur.createdAt || nowIso(), updatedAt: nowIso() }
  set({ preferences: { uri: svc.buildAtUri(did, collection, rkey), cid: state.preferences?.cid || null, rkey, value: record } })
  persist()
  await enqueuePut(collection, rkey, record)
}

// ---- check-ins (decisions D-1, D-2, D-11, D-19) ----
// Two public records. The SETUP is a singleton (TRACKER_COLLECTIONS.checkins,
// rkey 'self') holding every check-in's id, name, ordered trackers and the
// shape of its schedule, merge-written whole like preferences. Clock times,
// random windows, reminders and Later never reach the PDS: they're device-local
// in state/checkinDevice.js. Each OCCURRENCE is its own record
// (TRACKER_COLLECTIONS.checkin) at the deterministic rkey
// <checkinId>-<YYYY-MM-DD>-<n>: which trackers were answered, which got a real
// no, the entries a time/list/dataset/game answer wrote, and when it started
// and finished. Every edit re-puts the whole occurrence on that rkey, so a run
// through a check-in coalesces into one outbox op. The answers themselves are
// ordinary entries written by the logging actions above; a skip is never an
// entry (D-2), so aggregations, XP and feeds never see it.
//
// The leak rule: both records are world-readable, so a tracker in a space is
// never listed in a check-in or an occurrence, and nothing device-local
// (utils/checkin.js#DEVICE_ONLY_KEYS) is ever written into the setup.
//
// Every setup action waits for checkinsReady first: the record is merge-written
// whole, so an edit computed over a setup that never loaded would replace every
// check-in on the PDS.

const MAX_CHECKINS = 32
const MAX_CHECKIN_TRACKERS = 64
const MAX_OCCURRENCE_ENTRIES = 128
const MAX_PAUSES = 64
const CHECKIN_NAME_MAX = 64 // graphemes, clamped by code point
export const PROMPT_MAX = 120 // graphemes, clamped by code point (lexicon `prompt`)
const CHECKIN_ID_RE = /^[a-z0-9][a-z0-9-]{0,31}$/
const ISO_DATE_RE = /^\d{4}-\d{2}-\d{2}$/
const KNOWN_SCHEDULE_KINDS = ['anytime', 'times', 'random', 'count']

// Trim, then clamp by code point. A string never has more graphemes than code
// points, so the result always fits a lexicon maxGraphemes of `max`.
const clampText = (s, max) => Array.from(String(s ?? '').trim()).slice(0, max).join('')
// A key set to undefined is removed, so a merge can clear a field.
const dropUndefined = (obj) => Object.fromEntries(Object.entries(obj).filter(([, v]) => v !== undefined))
// Same shape as utils/checkin.js#occurrenceRkey (data-map §9.3). Kept here too
// so the store doesn't depend on the pure model; change both together.
const occRkey = (checkinId, date, n) => `${checkinId}-${date}-${n}`

function checkinList() {
  const list = state.checkins?.value?.checkins
  return Array.isArray(list) ? list.filter((c) => c && typeof c.id === 'string') : []
}
const checkinsReady = () => (singletonKnown('checkins') ? Promise.resolve(true) : singletonReady('checkins'))

// Pause stretches in the lexicon's shape (#pause: { start, end? }), oldest
// first, at most 64: malformed ones, and ones that end before they begin, are
// dropped. Fresh objects, so the caller may set `end` on them.
const timeOf = (x) => (typeof x === 'string' ? Date.parse(x) : NaN)
function cleanPauses(list) {
  const out = []
  for (const p of Array.isArray(list) ? list : []) {
    const a = timeOf(p?.start)
    if (!Number.isFinite(a)) continue
    if (p.end == null) out.push({ start: p.start })
    else if (timeOf(p.end) > a) out.push({ start: p.start, end: p.end })
  }
  return out.sort((x, y) => timeOf(x.start) - timeOf(y.start)).slice(-MAX_PAUSES)
}
// End every stretch still running at `at` (an ISO string) there.
function endPausesAt(pauses, at) {
  const t = timeOf(at)
  for (const p of pauses) if (p.end == null || timeOf(p.end) > t) p.end = at
  return cleanPauses(pauses)
}

// Public-repo tracker URIs only, de-duplicated, in order, at most 64.
function cleanCheckinTrackers(list) {
  const out = []
  for (const u of Array.isArray(list) ? list : []) {
    if (typeof u !== 'string' || !u.startsWith('at://') || spaceOfUri(u) || out.includes(u)) continue
    out.push(u)
    if (out.length >= MAX_CHECKIN_TRACKERS) break
  }
  return out
}
function refuseSpaceTrackers(list) {
  const inSpace = (Array.isArray(list) ? list : []).filter((u) => typeof u === 'string' && spaceOfUri(u))
  if (!inSpace.length) return false
  pushToast(leakWords('checkin', inSpace), 'error')
  return true
}

// A schedule in the lexicon's shape (D-11), minus anything device-local (a
// form editing a check-in together with this device's times hands those in
// too). A kind this client doesn't know
// (written by a newer one) passes through untouched, so renaming a check-in
// never rewrites another client's schedule; a known kind keeps only the fields
// it uses: count (1..24) for all but anytime, period (day|week) for count,
// days (ISO weekdays 1..7, absent = every day) for times and random.
function normalizeSchedule(schedule) {
  const src = withoutDeviceFields(schedule && typeof schedule === 'object' ? schedule : {})
  const kind = typeof src.kind === 'string' && src.kind ? src.kind : 'anytime'
  if (!KNOWN_SCHEDULE_KINDS.includes(kind)) return { ...src, kind }
  const { count, period, days, ...rest } = src
  const out = { ...rest, kind }
  if (kind === 'anytime') return out
  const c = Math.trunc(Number(count))
  out.count = Number.isFinite(c) ? Math.max(1, Math.min(24, c)) : 1
  if (kind === 'count') out.period = period === 'week' ? 'week' : 'day'
  if (kind === 'times' || kind === 'random') {
    const weekdays = [...new Set((Array.isArray(days) ? days : []).map((d) => Math.trunc(Number(d))))]
      .filter((d) => d >= 1 && d <= 7)
      .sort((a, b) => a - b)
    if (weekdays.length) out.days = weekdays
  }
  return out
}

// One check-in in the lexicon's shape, or null without an id. Fields a newer
// client added are kept; device-local ones never are. A check-in that isn't
// paused has no stretch still running: resuming ends it now.
function normalizeCheckin(c) {
  if (!c || typeof c !== 'object' || typeof c.id !== 'string' || !c.id) return null
  const out = { ...withoutDeviceFields(c), name: clampText(c.name, CHECKIN_NAME_MAX), trackers: cleanCheckinTrackers(c.trackers), schedule: normalizeSchedule(c.schedule) }
  if (c.paused) out.paused = true
  else delete out.paused
  const pauses = out.paused ? cleanPauses(c.pauses) : endPausesAt(cleanPauses(c.pauses), nowIso())
  if (pauses.length) out.pauses = pauses
  else delete out.pauses
  return out
}

// A record-key-safe id that no check-in uses and no stored occurrence names: a
// deleted check-in's id is never reused, or its old occurrence rkeys would
// collide with the new one's. Without a wanted id it's a TID (13 chars of
// [2-7a-z]).
function newCheckinId(wanted) {
  const used = new Set([...checkinList().map((c) => c.id), ...state.checkinRecords.map((r) => r.value?.checkin)])
  const base = String(wanted || '')
    .toLowerCase()
    .replace(/[^a-z0-9-]+/g, '-')
    .replace(/-+/g, '-')
    .slice(0, 28)
    .replace(/^-+|-+$/g, '')
  if (!base) return generateRkey()
  if (!used.has(base)) return base
  for (let i = 2; i < 1000; i++) if (!used.has(`${base}-${i}`)) return `${base}-${i}`
  return generateRkey()
}

// The one write chokepoint for the setup record: normalizes every check-in
// (dropping duplicate ids), stamps the timestamps and queues the put on
// did::checkins::self, so a burst of edits coalesces. `value` merges over the
// current record; without `checkins` the current list is kept.
function putCheckins(value = {}) {
  if (!did || !singletonKnown('checkins')) return Promise.resolve() // checkinsReady first
  const collection = svc.TRACKER_COLLECTIONS.checkins
  const rkey = 'self'
  const cur = state.checkins?.value || {}
  const checkins = []
  for (const c of Array.isArray(value.checkins) ? value.checkins : checkinList()) {
    const n = normalizeCheckin(c)
    if (n && !checkins.some((x) => x.id === n.id)) checkins.push(n)
  }
  const record = dropUndefined({ ...cur, ...value, checkins: checkins.slice(0, MAX_CHECKINS), $type: collection, createdAt: cur.createdAt || nowIso(), updatedAt: nowIso() })
  const pauses = cleanPauses(record.pauses)
  if (pauses.length) record.pauses = pauses
  else delete record.pauses
  set({ checkins: { uri: svc.buildAtUri(did, collection, rkey), cid: state.checkins?.cid || null, rkey, value: record } })
  persist()
  return enqueuePut(collection, rkey, record)
}

// Merge-write the setup record (`checkins`, `pausedUntil`, `pauses`; a key
// set to undefined is removed). The actions below are the usual way in.
export async function saveCheckins(fields = {}) {
  if (!(await checkinsReady())) return
  await putCheckins(fields)
}

// Add a check-in at the end of the list. `id` is optional (a TID by default;
// first run passes 'morning' and 'evening'); a taken or retired id gets a
// suffix. Returns the stored check-in, or null without a name or past 32.
export async function createCheckin({ id, name, trackers = [], schedule, paused } = {}) {
  if (!did) return null
  const label = clampText(name, CHECKIN_NAME_MAX)
  if (!label) return null
  if (!(await checkinsReady())) return null
  const list = checkinList()
  if (list.length >= MAX_CHECKINS) {
    pushToast(`You can have up to ${MAX_CHECKINS} check-ins.`)
    return null
  }
  refuseSpaceTrackers(trackers) // says so; normalizeCheckin drops them
  const checkin = normalizeCheckin({ id: newCheckinId(id), name: label, trackers, schedule, paused, pauses: paused ? [{ start: nowIso() }] : undefined })
  await putCheckins({ checkins: [...list, checkin] })
  return checkin
}

// Merge fields into one check-in (`name`, `trackers` in ask order, `schedule`
// whole, `paused`). The id never changes; an empty name keeps the old one.
// Pausing opens a stretch in `pauses` and resuming ends it, so the paused days
// stay out of the streak afterwards too (utils/checkin.js#streak).
// Returns the stored check-in, or null when the id isn't there.
export async function updateCheckin(id, fields = {}) {
  if (!(await checkinsReady())) return null
  const list = checkinList()
  const cur = list.find((c) => c.id === id)
  if (!cur) return null
  const merged = dropUndefined({ ...cur, ...fields, id: cur.id })
  if (fields.paused !== undefined && !!fields.paused !== !!cur.paused && fields.paused) {
    merged.pauses = [...cleanPauses(fields.pauses !== undefined ? fields.pauses : cur.pauses), { start: nowIso() }]
  }
  // The lexicon requires these, so clearing one keeps what was there.
  if (!clampText(merged.name, CHECKIN_NAME_MAX)) merged.name = cur.name
  if (!merged.trackers) merged.trackers = cur.trackers
  if (!merged.schedule) merged.schedule = cur.schedule
  if (fields.trackers !== undefined) refuseSpaceTrackers(fields.trackers) // says so; normalizeCheckin drops them
  const next = normalizeCheckin(merged)
  await putCheckins({ checkins: list.map((c) => (c.id === id ? next : c)) })
  return next
}

// Remove a check-in. Its past occurrences stay (history), and this device
// forgets its times, window, reminder and Later.
export async function deleteCheckin(id) {
  if (!(await checkinsReady())) return
  const list = checkinList()
  if (!list.some((c) => c.id === id)) return
  forgetCheckinDevice(id)
  await putCheckins({ checkins: list.filter((c) => c.id !== id) })
}

// Order a run of items to match `orderedKeys`; keys not present are dropped and
// items the list leaves out are appended in their old order, so a stale list
// can never lose one (the reorderMilestones rule).
function reorderBy(items, orderedKeys, keyOf) {
  const byKey = new Map(items.map((x) => [keyOf(x), x]))
  const next = []
  for (const k of orderedKeys || []) {
    const x = byKey.get(k)
    if (x && !next.includes(x)) next.push(x)
  }
  for (const x of items) if (!next.includes(x)) next.push(x)
  return next
}

// The order the check-ins are listed in.
export async function reorderCheckins(orderedIds) {
  if (!(await checkinsReady())) return
  return putCheckins({ checkins: reorderBy(checkinList(), orderedIds, (c) => c.id) })
}

// The order a check-in asks its trackers in, as a full list of URIs.
export async function reorderCheckinTrackers(id, orderedUris) {
  if (!(await checkinsReady())) return null
  const cur = checkinById(id)
  if (!cur) return null
  return updateCheckin(id, { trackers: reorderBy(cur.trackers || [], orderedUris, (u) => u) })
}

// Move one tracker to a slot (the drag's drop, or an arrow key): a MOVE, the
// rows between shift by one; a slot past either end means that end.
export async function moveCheckinTracker(id, trackerUri, toIndex) {
  if (!(await checkinsReady())) return null
  const cur = checkinById(id)
  const list = [...(cur?.trackers || [])]
  const from = list.indexOf(trackerUri)
  if (from < 0 || !Number.isFinite(toIndex)) return null
  const to = Math.max(0, Math.min(list.length - 1, Math.trunc(toIndex)))
  if (to === from) return cur
  list.splice(from, 1)
  list.splice(to, 0, trackerUri)
  return updateCheckin(id, { trackers: list })
}

// Ask about a tracker in a check-in (added last) or stop asking. From a
// tracker's page ("Asked in") as well as the check-in's own setup.
export async function toggleCheckinTracker(id, trackerUri) {
  if (!(await checkinsReady())) return null
  const cur = checkinById(id)
  if (!cur || !trackerUri) return null
  if (refuseSpaceTrackers([trackerUri])) return null
  const list = cur.trackers || []
  return updateCheckin(id, { trackers: list.includes(trackerUri) ? list.filter((u) => u !== trackerUri) : [...list, trackerUri] })
}

// Pause or resume one check-in (not due, not counted against its streak).
export function setCheckinPaused(id, paused) {
  return updateCheckin(id, { paused: !!paused })
}

// "Pause check-ins": none is due before `until` (a Date or an ISO string, in
// the future). It also records the stretch in the setup's `pauses`, which
// keeps the paused days out of every streak once it's over; pausing again
// while paused moves the running stretch's end.
export async function pauseCheckins(until) {
  const d = until instanceof Date ? until : new Date(until ?? NaN)
  if (Number.isNaN(d.getTime()) || d.getTime() <= Date.now()) return { ok: false }
  if (!(await checkinsReady())) return { ok: false }
  const t = nowIso()
  const end = d.toISOString()
  const pauses = cleanPauses(state.checkins?.value?.pauses)
  const last = pauses[pauses.length - 1]
  if (last && timeOf(last.start) <= timeOf(t) && (last.end == null || timeOf(last.end) > timeOf(t))) last.end = end
  else pauses.push({ start: t, end })
  await putCheckins({ pausedUntil: end, pauses })
  return { ok: true }
}
// Resume early: the running stretch ends now.
export async function resumeCheckins() {
  if (!(await checkinsReady())) return
  return putCheckins({ pausedUntil: undefined, pauses: endPausesAt(cleanPauses(state.checkins?.value?.pauses), nowIso()) })
}

// The question a check-in asks for this tracker (D-1), clamped to the
// lexicon's 120. '' clears it, and the card words one from the name.
export function setTrackerPrompt(tracker, prompt) {
  return updateTracker(tracker, { prompt: clampText(prompt, PROMPT_MAX) || undefined })
}

// ---- check-in occurrences ----
// Every action after startOccurrence takes the occurrence as its rkey or its
// Record.

const occurrenceRkeyOf = (occ) => (typeof occ === 'string' ? occ : occ?.rkey || null)
function currentOccurrence(rkey) {
  return rkey ? state.checkinRecords.find((r) => r.rkey === rkey) : undefined
}

// The one write chokepoint for an occurrence: stamps updatedAt, upserts it in
// state by rkey (kept in load order) and queues the put. Resolves to the
// stored Record.
async function putOccurrence(rkey, value) {
  const collection = svc.TRACKER_COLLECTIONS.checkin
  const record = dropUndefined({ ...value, $type: collection, updatedAt: nowIso() })
  const prev = currentOccurrence(rkey)
  const rec = { uri: svc.buildAtUri(did, collection, rkey), cid: prev?.cid || null, rkey, value: record }
  const list = prev ? state.checkinRecords.map((r) => (r.rkey === rkey ? rec : r)) : [...state.checkinRecords, rec].sort(svc.byOccurrence)
  set({ checkinRecords: list })
  persist()
  await enqueueOccurrence(rkey, record)
  return rec
}

// An occurrence's put carries `base`, the PDS copy this device built it from
// (as _occSeen knew it, else the base of the op it replaces), so a drain after
// a restart can still merge. Journaled before the outbox read, so a load
// landing meanwhile keeps the write.
async function enqueueOccurrence(rkey, record) {
  const collection = svc.TRACKER_COLLECTIONS.checkin
  const key = outbox.opKey(did, collection, rkey)
  const op = { key, id: newOpId(), did, type: 'put', collection, rkey, record, space: null, ts: Date.now() }
  const queued = journal.get(key)
  if (_occSeen.has(rkey)) op.base = _occSeen.get(rkey)
  else if (queued && 'base' in queued.op) op.base = queued.op.base
  else {
    journalWrite(op)
    const prev = await outbox.getOp(key).catch(() => null)
    if (prev && 'base' in prev) op.base = prev.base
  }
  return enqueue(op)
}

// What the last load saw on the PDS, for every occurrence with no local write
// still to lay over it.
function noteOccurrencesSeen(records, local) {
  const collection = svc.TRACKER_COLLECTIONS.checkin
  const pending = (rkey) => local.has(outbox.opKey(did, collection, rkey))
  const seen = new Set()
  for (const r of records || []) {
    if (!r?.rkey) continue
    seen.add(r.rkey)
    if (!pending(r.rkey)) _occSeen.set(r.rkey, r.value)
  }
  for (const rkey of [..._occSeen.keys()]) if (!seen.has(rkey) && !pending(rkey)) _occSeen.delete(rkey)
}

const isOccurrencePut = (op) => op.type === 'put' && !op.space && op.collection === svc.TRACKER_COLLECTIONS.checkin
const isRecordNotFound = (e) =>
  e?.code === 'RecordNotFound' || e?.status === 404 || /could not locate record/i.test(String(e?.message || ''))

// The record an occurrence put writes: this device's copy merged with the
// PDS's (utils/checkinFlowMerge.js), so another device's answers, entries
// and finishedAt survive. A read that fails for good writes this device's
// copy as before; a retryable failure leaves the op queued.
async function mergedOccurrence(op) {
  let server = null
  try {
    const res = await agent.com.atproto.repo.getRecord({ repo: did, collection: op.collection, rkey: op.rkey })
    server = res?.data?.value || null
  } catch (e) {
    if (!isRecordNotFound(e)) {
      if (retryable(e)) throw e
      return op.record
    }
  }
  if (!server) return op.record
  const base = _occSeen.has(op.rkey) ? _occSeen.get(op.rkey) : op.base ?? null
  const merged = mergeOccurrenceValues(op.record, server, base)
  return namesSpace(merged) ? op.record : merged
}

// After an occurrence put: what the PDS holds now is what this device saw.
// With a newer local edit queued, that edit was built from this op's record,
// so the record is its base. Otherwise the merged copy is shown here too.
function occurrenceFlushed(op, written) {
  const j = journal.get(op.key)
  const newer = !!j && j.op.id !== op.id
  _occSeen.set(op.rkey, newer ? op.record : written)
  if (newer || written === op.record || sameOccurrence(written, op.record)) return
  if (j) j.op = { ...j.op, record: written }
  set({ checkinRecords: state.checkinRecords.map((r) => (r.rkey === op.rkey ? { ...r, value: written } : r)) })
  persist()
}

// The entry URIs an occurrence lists, minus those that belong to `trackerUri`
// (looked up in its current entries) and any named in `also`.
function entriesWithout(entries, trackerUri, also = []) {
  const mine = new Set(also.filter(Boolean))
  for (const e of state.entriesByTracker[trackerUri] || []) {
    if (e.uri) mine.add(e.uri)
    if (e.rkey) mine.add(svc.buildAtUri(did, svc.TRACKER_COLLECTIONS.entry, e.rkey))
  }
  return (entries || []).filter((u) => !mine.has(u))
}
const entryUriOf = ({ entryRkey, entryUri } = {}) =>
  entryUri || (entryRkey ? svc.buildAtUri(did, svc.TRACKER_COLLECTIONS.entry, entryRkey) : null)

// Start (or resume) one occurrence of a check-in on a local day. Idempotent:
// an occurrence already in state comes back untouched, so leaving and coming
// back keeps its answers and its startedAt. `n` is the occurrence within the
// day: 1 for a once-a-day check-in, the slot or draw for times and random, one
// more than the day's existing ones for count and anytime. Returns the Record,
// or null for an id, date or n the rkey can't carry.
export async function startOccurrence(checkinId, date = svc.todayLocalDate(), n = 1) {
  if (!did) return null
  const num = Math.trunc(Number(n))
  if (!CHECKIN_ID_RE.test(String(checkinId || '')) || !ISO_DATE_RE.test(String(date || '')) || !(num >= 1 && num <= 99)) return null
  const rkey = occRkey(checkinId, date, num)
  const existing = currentOccurrence(rkey)
  if (existing) return existing
  const t0 = nowIso()
  return putOccurrence(rkey, { checkin: checkinId, date, n: num, answered: [], skipped: [], startedAt: t0, createdAt: t0 })
}

// Record a tracker as answered. Call it after the logging action (logNumber,
// stepCounter, addListEntry, addTimeEntry, addRow, logGameSession, ...) has
// written the answer. For a time, list, dataset or game answer pass the entry
// it wrote, `entryRkey` (that action's `{ rkey }`) or `entryUri`, so the
// summary can edit or delete exactly that entry (D-19); a number answer needs
// none, its day rkey finds it. Answering a skipped tracker turns the skip into
// an answer. Either way it leaves Later on this device.
export async function answerOccurrence(occ, trackerUri, opts = {}) {
  const cur = currentOccurrence(occurrenceRkeyOf(occ))
  if (!cur || !trackerUri || spaceOfUri(trackerUri)) return { ok: false }
  const v = cur.value
  const answered = (v.answered || []).includes(trackerUri) ? v.answered : [...(v.answered || []), trackerUri]
  const skipped = (v.skipped || []).filter((u) => u !== trackerUri)
  let entries = v.entries || []
  const tracker = currentTracker(trackerUri)
  const uri = entryUriOf(opts)
  if (uri && !spaceOfUri(uri) && (!tracker || usesTidRkey(tracker)) && !entries.includes(uri) && entries.length < MAX_OCCURRENCE_ENTRIES) {
    entries = [...entries, uri]
  }
  await putOccurrence(cur.rkey, { ...v, answered, skipped, entries: entries.length ? entries : undefined })
  setLater(v.checkin, v.date, trackerUri, false)
  return { ok: true }
}

// A real no ("No run today", D-2): the tracker is skipped and nothing is
// logged. Skipping a tracker that was answered turns the answer into a skip
// and drops its entries from the occurrence: the ones still in the store, and
// the one named by `entryRkey`/`entryUri`, so the entry itself (deleted with
// the substrate's own action) may go before or after. It leaves Later on this
// device.
export async function skipOccurrence(occ, trackerUri, { entryRkey, entryUri } = {}) {
  const cur = currentOccurrence(occurrenceRkeyOf(occ))
  if (!cur || !trackerUri || spaceOfUri(trackerUri)) return { ok: false }
  const v = cur.value
  const skipped = (v.skipped || []).includes(trackerUri) ? v.skipped : [...(v.skipped || []), trackerUri]
  const answered = (v.answered || []).filter((u) => u !== trackerUri)
  const entries = entriesWithout(v.entries, trackerUri, [entryUriOf({ entryRkey, entryUri })])
  await putOccurrence(cur.rkey, { ...v, answered, skipped, entries: entries.length ? entries : undefined })
  setLater(v.checkin, v.date, trackerUri, false)
  return { ok: true }
}

// Undo an answer or a skip: the tracker is unasked again. Its entries leave the
// occurrence (the one named by `entryRkey`/`entryUri`, and any it lists that
// still belong to the tracker); undo the entry itself with the substrate's
// action (clearDay, deleteListEntry, deleteRow, ...). `reopen: true` also
// clears finishedAt, for an undo after the last card.
export async function unanswerOccurrence(occ, trackerUri, { entryRkey, entryUri, reopen = false } = {}) {
  const cur = currentOccurrence(occurrenceRkeyOf(occ))
  if (!cur || !trackerUri) return { ok: false }
  const v = cur.value
  const answered = (v.answered || []).filter((u) => u !== trackerUri)
  const skipped = (v.skipped || []).filter((u) => u !== trackerUri)
  const entries = entriesWithout(v.entries, trackerUri, [entryUriOf({ entryRkey, entryUri })])
  await putOccurrence(cur.rkey, {
    ...v,
    answered,
    skipped,
    entries: entries.length ? entries : undefined,
    finishedAt: reopen ? undefined : v.finishedAt,
  })
  return { ok: true }
}

// The last card was answered or skipped. An occurrence already finished keeps
// its first finishedAt, so changing an answer from the summary doesn't move
// when you checked in.
export async function finishOccurrence(occ) {
  const cur = currentOccurrence(occurrenceRkeyOf(occ))
  if (!cur) return { ok: false }
  if (cur.value.finishedAt) return { ok: true }
  await putOccurrence(cur.rkey, { ...cur.value, finishedAt: nowIso() })
  return { ok: true }
}

// The names the Phase 1 plan used for the same three actions.
export const answerInOccurrence = answerOccurrence
export const skipInOccurrence = skipOccurrence
export const unanswer = unanswerOccurrence

// ---- custom app profile (synced singleton, rkey 'self') ----
// The app's own identity record (displayName / bio / avatar / banner), mirroring
// app.bsky.actor.profile so users without a Bluesky profile still have one. When
// this record is absent the UI falls back to the Bluesky profile per-field.
// Merge-write, offline-first like every other singleton. A field passed as `null`
// is REMOVED from the record (so avatar/banner can be cleared); other fields
// merge over what's there. Blob refs (avatar/banner) must already be uploaded —
// the caller uploads the blob (needs a connection), then the record write itself
// rides the outbox.
// Resolves { ok: true } once written locally (and queued), { ok: false } when
// refused (signed out, or the record isn't known yet and can't be read now).
export async function saveProfile(fields = {}) {
  if (!did) return { ok: false }
  if (!singletonKnown('profile') && !(await singletonReady('profile'))) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.profile
  const rkey = 'self'
  const cur = state.profile?.value || {}
  const record = { ...cur, ...fields }
  for (const k of Object.keys(fields)) if (fields[k] == null) delete record[k]
  record.$type = collection
  record.createdAt = cur.createdAt || nowIso()
  record.updatedAt = nowIso()
  set({ profile: { uri: svc.buildAtUri(did, collection, rkey), cid: state.profile?.cid || null, rkey, value: record } })
  persist()
  await enqueuePut(collection, rkey, record)
  return { ok: true }
}

// Read the user's raw Bluesky profile record (or null). Onboarding uses this to
// detect whether they already have a Bluesky profile before offering to import.
export async function getBskyProfileRecord() {
  if (!agent || !did) return null
  return svc.loadBskyProfileRecord(agent, did).catch(() => null)
}

// Copy the user's existing Bluesky profile into our custom profile record. The
// avatar/banner blobs are re-referenced by CID from the same repo (no re-upload).
// Returns { ok, empty } — `empty` when there was no Bluesky profile to import.
export async function importBskyProfile() {
  const bsky = await getBskyProfileRecord()
  if (!bsky) return { ok: false, empty: true }
  const fields = {}
  if (bsky.displayName) fields.displayName = bsky.displayName
  if (bsky.description) fields.description = bsky.description
  if (bsky.avatar) fields.avatar = bsky.avatar
  if (bsky.banner) fields.banner = bsky.banner
  const res = await saveProfile(fields)
  return { ok: res?.ok !== false, refused: res?.ok === false }
}

// ---- leveling / progression (synced singleton, rkey 'self') ----
// The level/XP number itself is DERIVED from activity records (utils/leveling.js),
// never stored. This record only holds the equipped-badge flair + a claimedLevel
// bookkeeping value used to fire level-up celebrations. Offline-first like every
// other write. Merge-write so partial updates don't drop the other field.
export async function saveProgress(fields = {}) {
  if (!did) return
  // Refused quietly: its callers (the level watcher) try again on their own.
  if (!singletonKnown('progress') && !(await confirmSingleton('progress'))) return
  const collection = svc.TRACKER_COLLECTIONS.progress
  const rkey = 'self'
  const cur = state.progress?.value || {}
  const record = { ...cur, ...fields, $type: collection, createdAt: cur.createdAt || nowIso(), updatedAt: nowIso() }
  set({ progress: { uri: svc.buildAtUri(did, collection, rkey), cid: state.progress?.cid || null, rkey, value: record } })
  persist()
  await enqueuePut(collection, rkey, record)
}
// Equip an earned badge as profile flair ('' clears it).
export function equipBadge(badgeId) {
  return saveProgress({ equippedBadge: badgeId || '' })
}
// Record that the user has seen the celebration up to `level` (so we don't replay
// it). Also used to silently initialize claimedLevel for existing accounts.
export function markLevelClaimed(level) {
  return saveProgress({ claimedLevel: Math.max(0, Math.floor(level) || 0) })
}

// ---- referral attribution (synced singleton, rkey 'self') ------------------
// Records who referred this account (the inviter's DID). Written once, when a
// new user arrives through an invite link. World-readable/social — the AppView
// counts these per referrer to credit them. Idempotent: you can only be referred
// once, so an existing record is never overwritten.
// Resolves { ok: true } once the record is enqueued, else { ok: false, reason }:
// 'attributed' (already referred: final), 'self' (your own link: final),
// 'unconfirmed' (the referral record couldn't be read, so writing might
// replace one: try again later) or 'signedOut'.
export async function recordReferral(referrerDid, via = 'link') {
  if (!did || !referrerDid) return { ok: false, reason: 'signedOut' }
  if (referrerDid === did) return { ok: false, reason: 'self' } // can't refer yourself
  // Unread is not "not referred": an existing record must never be replaced.
  if (!singletonKnown('referral') && !(await confirmSingleton('referral'))) return { ok: false, reason: 'unconfirmed' }
  if (state.referral?.value?.referrer) return { ok: false, reason: 'attributed' } // already attributed
  const collection = svc.TRACKER_COLLECTIONS.referral
  const rkey = 'self'
  const record = { $type: collection, referrer: referrerDid, via, createdAt: nowIso() }
  set({ referral: { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record } })
  persist()
  await enqueuePut(collection, rkey, record)
  return { ok: true }
}

// If a `?ref=` invite code was captured before sign-in and we haven't recorded a
// referrer yet, resolve it (handle → DID) into state.pendingReferrer so the UI
// can offer an accept/decline choice. Does NOT write the record and does NOT
// clear the pending code — acceptReferral / declineReferral own that.
async function resolvePendingReferrer() {
  if (!did) return
  if (state.referral?.value?.referrer) {
    // Already attributed — nothing to offer; drop any stale pending code.
    clearPendingRef()
    if (state.pendingReferrer) set({ pendingReferrer: null })
    return
  }
  const ref = getPendingRef()
  if (!ref) return
  const referrerDid = ref.startsWith('did:') ? ref : await resolveHandleToDid(ref).catch(() => null)
  if (!referrerDid || referrerDid === did) {
    clearPendingRef() // unresolvable or self-referral → discard silently
    return
  }
  set({ pendingReferrer: { did: referrerDid, ref } })
}

// User accepted the referral: write the attribution record and clear the offer.
// The offer is cleared only once the answer is settled (the record enqueued,
// or one already there, or your own link): a yes that couldn't be saved
// ('unconfirmed', 'signedOut') keeps the code and the offer, so it can be
// answered again. Resolves recordReferral's { ok, reason }.
export async function acceptReferral() {
  const pending = state.pendingReferrer
  if (!pending?.did) return { ok: false, reason: 'none' }
  const res = await recordReferral(pending.did, 'link')
  if (res.ok || res.reason === 'attributed' || res.reason === 'self') {
    clearPendingRef()
    if (state.pendingReferrer?.did === pending.did) set({ pendingReferrer: null })
  }
  return res
}

// User declined: discard the pending code so we don't ask again.
export function declineReferral() {
  clearPendingRef()
  set({ pendingReferrer: null })
}

// ---- first-run onboarding ----
// Mark the welcome/persona wizard as finished so it doesn't reappear. Rides the
// preferences record, so the dismissal syncs across the user's devices. Called
// on both "finish" and "skip".
export async function completeOnboarding() {
  return savePreferences({ onboardedAt: nowIso() })
}

// Seed a batch of starter trackers (and optional persona folders) chosen in the
// onboarding wizard. `items` is [{ id, substrate, fields }] where `fields` is
// already shaped for createTracker; `groups` is [{ name, icon, ids }] where `ids`
// reference item ids to gather into a folder. Duplicate ids are created once, so
// presets shared by several personas collapse into a single tracker that can sit
// in multiple folders. Everything rides the offline-first path, so seeding works
// offline and syncs later. Returns the created trackers.
export async function seedOnboarding(items = [], groups = []) {
  if (noAccount()) return []
  const uriById = new Map()
  const created = []
  for (const it of items) {
    if (!it || !it.substrate || (it.id && uriById.has(it.id))) continue
    const t = await createTracker(it.substrate, it.fields)
    if (it.id) uriById.set(it.id, t.uri)
    created.push(t)
  }
  for (const g of groups || []) {
    const members = (g.ids || []).map((id) => uriById.get(id)).filter(Boolean)
    if (!members.length) continue
    const fields = { name: g.name, members }
    if (g.icon) fields.icon = g.icon
    await createFolder(fields)
  }
  // Kick off the first sync for any auto-tracking (e.g. teal.fm) trackers seeded
  // here, so their data starts materializing without waiting for the next load().
  for (const t of created) {
    if (hasConnection(t)) refreshConnection(t)?.catch?.(() => {})
  }
  return created
}

// ---- quick log layout (personal, synced via preferences) ----
// The Quick Log arrangement (pinned trackers, order, button sizes, folders)
// rides on the preferences record — a personal UI setting, not social data.
// Reads normalize whatever's on the record; writes go through the offline-first
// preferences write so the layout syncs across devices.
export function getQuickLog() {
  return normalizeQuickLog(state.preferences?.value?.quickLog)
}
// The layout lives on the public preferences record, so it never names a
// tracker kept in a space (the leak rule): those rows simply aren't arranged.
export function saveQuickLog(next) {
  // `next` was built from getQuickLog(); over preferences that never loaded
  // that's an empty layout, and saving it would replace the real one.
  if (!singletonKnown('preferences')) {
    singletonReady('preferences').catch(() => {})
    return Promise.resolve()
  }
  const ql = normalizeQuickLog(next)
  const keep = (it) => it.type === 'folder' || canReference(null, it.uri)
  const items = ql.items.filter(keep).map((it) => (it.type === 'folder' ? { ...it, items: it.items.filter(keep) } : it))
  return savePreferences({ quickLog: { items, removed: ql.removed.filter((u) => canReference(null, u)) } })
}
export function quickLogMode(uri) {
  return qlModeFor(getQuickLog(), uri)
}
// Toggle a tracker's Quick Log presence/size from its own settings ('off'|'full'|'square').
export async function setQuickLogMode(uri, mode) {
  if (!singletonKnown('preferences') && !(await singletonReady('preferences'))) return
  return saveQuickLog(qlApplyMode(getQuickLog(), uri, mode))
}

// ---- hooks / selectors ----
export function isFollowing(subjectDid) {
  return state.follows.some((f) => f.value?.subject === subjectDid)
}
export function isLiked(subjectUri) {
  return state.likes.some((l) => l.value?.subject === subjectUri)
}
export function isBlocked(subjectDid) {
  return state.blocks.some((b) => b.value?.subject === subjectDid)
}
// The set of DIDs the viewer has blocked (their OUTGOING blocks) — passed to the
// feed/notification services so a just-tapped Block hides content immediately,
// before the record is indexed. The reverse direction (who blocked me) is only
// knowable from the AppView and is added there.
export function blockedDids() {
  return state.blocks.map((b) => b.value?.subject).filter(Boolean)
}
// The account-wide engagement default (falls back to 'everyone').
export function getDefaultEngagement() {
  return state.preferences?.value?.defaultEngagement || 'everyone'
}
// The visibility new trackers and copies get when the flow doesn't pick one
// (D-6, D-20): absent means 'unlisted', "Off your profile".
export function getDefaultVisibility() {
  return state.preferences?.value?.defaultVisibility === 'public' ? 'public' : 'unlisted'
}
// "Show my streak on my profile" (D-10, D-16): absent means off.
export function getShowStreak() {
  return state.preferences?.value?.showStreak === true
}
// ---- check-in selectors (non-reactive) ----
// Every check-in in the user's order ([] with no setup record).
export function getCheckins() {
  return checkinList()
}
export function checkinById(id) {
  return checkinList().find((c) => c.id === id) || null
}
// "Pause check-ins" is on at `now`.
export function checkinsPaused(now = new Date()) {
  const until = Date.parse(state.checkins?.value?.pausedUntil || '')
  return Number.isFinite(until) && until > now.getTime()
}
export function occurrenceByRkey(rkey) {
  return currentOccurrence(rkey) || null
}
// One check-in's occurrence records, oldest first; only that day's with `date`.
export function occurrencesFor(checkinId, date) {
  return state.checkinRecords.filter((r) => r.value?.checkin === checkinId && (date === undefined || r.value?.date === date))
}
// Reactive slices for screens that only need the check-ins (they re-render on
// a check-in change, not on every store write like useTrackers).
export function useCheckinConfig() {
  return useSyncExternalStore(subscribe, () => state.checkins)
}
// Is the check-ins record known (read, or confirmed absent)? A null
// useCheckinConfig() alone can also mean the read failed (see `known`), and a
// screen must not call that "No check-ins yet".
export function useCheckinsKnown() {
  return useSyncExternalStore(subscribe, () => singletonKnown('checkins'))
}
export function useCheckinOccurrences() {
  return useSyncExternalStore(subscribe, () => state.checkinRecords)
}
export function useTrackers() {
  return useSyncExternalStore(subscribe, () => state)
}
// Has a load this session come back at all (`settledAt` set)? A slice, so a
// screen or an effect that needs only this doesn't re-render on every write.
export function useLoadSettled() {
  return useSyncExternalStore(subscribe, () => !!state.settledAt)
}
// The whole store, non-reactive: for code outside React (an effect deciding
// the first-run gate with needsOnboarding(getTrackerState(), getSync())).
export function getTrackerState() {
  return state
}
export function foldersContaining(uri) {
  return state.folders.filter((f) => (f.value?.members || []).includes(uri))
}
export function participationForChallenge(challengeUri) {
  return state.participations.find((p) => p.value?.challenge === challengeUri) || null
}
// Derive the current user's progress toward a challenge's goal from their bound
// tracker's entries, windowed to the challenge dates. Ranks by the CHALLENGE
// goal (not the tracker's own — a bound-existing tracker may have a different
// goal), so it's shimmed onto the tracker before deriveGoalStatus. Returns null
// when not joined / no bound tracker; a deriveGoalStatus shape otherwise (project
// returns a milestone-completion shape since it has no entry-based goal).
export function challengeSelfProgress(challenge) {
  const uri = challenge?.uri
  const v = challenge?.value
  if (!uri || !v) return null
  const mine = participationForChallenge(uri)
  if (!mine) return null
  const tracker = state.trackers.find((t) => t.uri === mine.value?.tracker)
  if (!tracker) return null
  // The scoring itself is pure and shared with the group-space leaderboard, so
  // your own number and everyone else's come out of the same function.
  return challengeProgressFor(v, tracker, entriesFor(tracker.uri), { substrateOf, deriveGoalStatus })
}
export function entriesFor(uri) {
  return state.entriesByTracker[uri] || []
}
// Non-reactive current-tracker lookup for imperative callers (e.g. the
// running-clock strip, app/RunningClock.jsx, naming the clock's tracker).
export function trackerByUri(uri) {
  return currentTracker(uri)
}
// Has the tracker cache finished loading? Lets an imperative caller tell a
// genuinely-deleted tracker (ready + not found → discard the session) from one
// that just hasn't hydrated yet (not ready → keep the running clock).
export function trackersReady() {
  return state.status === 'ready'
}
