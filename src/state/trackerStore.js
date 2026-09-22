// Shared, optimistic, OFFLINE-FIRST tracker store.
//
// Every mutation: (1) updates local state instantly, (2) persists a localStorage
// snapshot for instant cold paint, (3) enqueues a durable op in the IndexedDB
// outbox. A background flush drains the outbox to the PDS whenever we're online;
// offline changes simply wait in the outbox and sync on reconnect. We never roll
// back on transient/offline failures — only a permanent (4xx) write is dropped,
// after which we reload from the PDS to reconcile.
import { useSyncExternalStore } from 'react'
import * as svc from '../services/trackerService.js'
import * as connSvc from '../services/connectionService.js'
import { hasConnection, deriveEntries, localDateOf } from '../utils/connection.js'
import { generateRkey, deterministicEntryRkey, deterministicRkey } from '../utils/tid.js'
import { checkGuardrail } from '../utils/guardrails.js'
import { todayValueScaled, habitStreak, habitPeriod, habitTarget, targetCurrentScaled, meanScaled, goalReached, allTimeMaxScaled, streakMilestone } from '../utils/metrics.js'
import { substrateOf, usesDayRkey, isConnectable, goalOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { dailyDurationTotals, dailyItemCounts, findSessionConflicts, gameSessionTotal, deriveGameResult } from '../utils/analytics.js'
import { cricketState, deriveCricketResult } from '../utils/cricket.js'
import { formatDuration } from '../utils/duration.js'
import { normalizeQuickLog, applyMode as qlApplyMode, modeFor as qlModeFor } from '../utils/quicklog.js'
import { fromStored, toStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { pushToast } from './toastStore.js'
import * as outbox from './outbox.js'
import * as shareStore from './shareStore.js'
import { openBskyCompose } from './uiStore.js'
import { sendComposedPost } from '../services/postService.js'
import { logPostText, logCardEmbed } from '../utils/shareText.js'
import { getPendingRef, clearPendingRef } from '../services/referralService.js'
import { spaceOfUri, parseSpaceUri, buildSpaceRecordUri } from '../utils/spaceUri.js'
import { challengeProgressFor } from '../utils/challenge.js'
import * as spaceSvc from '../services/spaceService.js'
import { getSpaceState, allSpaceUris, subscribeSpaces } from './spaceStore.js'
import { spaceAcceptsCollection } from '../constants/spaces.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { resolveHandleToDid } from '../utils/didResolver.js'
import { setSync, getSync } from './syncStore.js'
import { haptic } from '../utils/haptics.js'

let agent = null
let did = null
let myHandle = null
let loadedFor = null
let _listenersAttached = false

let state = { status: 'idle', trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [], follows: [], likes: [], blocks: [], dashboards: [], widgets: [], preferences: null, progress: null, referral: null, profile: null, runningTimer: null, timerConflicts: [], pendingReferrer: null, error: null }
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

function set(patch) {
  state = { ...state, ...patch }
  listeners.forEach((l) => l())
}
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
function persist() {
  try {
    localStorage.setItem(
      cacheKey(did),
      JSON.stringify({
        trackers: state.trackers,
        entriesByTracker: state.entriesByTracker,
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
      }),
    )
  } catch {}
}

// ---- lifecycle ----
export function initTrackers(agentArg, didArg, handleArg) {
  if (!agentArg || !didArg) return
  agent = agentArg
  did = didArg
  if (handleArg) myHandle = handleArg
  if (loadedFor === did) return
  loadedFor = did

  const cached = readCache(did)
  if (cached && cached.trackers) {
    set({
      status: 'ready',
      trackers: cached.trackers,
      entriesByTracker: cached.entriesByTracker || {},
      folders: cached.folders || [],
      challenges: cached.challenges || [],
      participations: cached.participations || [],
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
      timerConflicts: findSessionConflicts(cached.entriesByTracker || {}),
      error: null,
    })
  } else {
    set({ status: 'loading', trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [], follows: [], likes: [], blocks: [], dashboards: [], widgets: [], preferences: null, progress: null, referral: null, profile: null, runningTimer: null, timerConflicts: [], error: null })
  }

  attachConnectivityListeners()
  outbox.countOps(did).then((n) => setSync({ pending: n, online: isOnline() })).catch(() => {})
  resync()
}

function attachConnectivityListeners() {
  if (_listenersAttached || typeof window === 'undefined') return
  _listenersAttached = true
  window.addEventListener('online', () => {
    setSync({ online: true })
    resync()
  })
  window.addEventListener('offline', () => setSync({ online: false }))
}

// Push pending writes, then pull fresh truth (order matters so a refresh can't
// clobber not-yet-synced local changes).
async function resync() {
  await flush()
  await load()
}

export async function load() {
  if (!agent || !did) return
  if (!isOnline()) {
    if (state.status !== 'ready') set({ status: 'ready' })
    return
  }
  if (state.status !== 'ready') set({ status: 'loading', error: null })
  // Snapshot the running-clock epoch: if the user starts/stops the clock while
  // these reads are in flight, the PDS snapshot below is stale for the clock.
  const timerEpochAtStart = timerEpoch
  try {
    const [trackers, entriesByTracker, folders, challenges, participations, follows, likes, blocks, dashboards, widgets, preferences, progress, referral, profile, timerRec] = await Promise.all([
      svc.loadAllTrackers(agent, did),
      svc.loadEntriesByTracker(agent, did),
      svc.loadFolders(agent, did).catch(() => state.folders || []),
      svc.loadChallenges(agent, did).catch(() => state.challenges || []),
      svc.loadParticipations(agent, did).catch(() => state.participations || []),
      svc.loadFollows(agent, did).catch(() => state.follows || []),
      svc.loadLikes(agent, did).catch(() => state.likes || []),
      svc.loadBlocks(agent, did).catch(() => state.blocks || []),
      svc.loadDashboards(agent, did).catch(() => state.dashboards || []),
      svc.loadDashboardWidgets(agent, did).catch(() => state.widgets || []),
      svc.loadPreferences(agent, did).catch(() => state.preferences || null),
      svc.loadProgress(agent, did).catch(() => state.progress || null),
      svc.loadReferral(agent, did).catch(() => state.referral || null),
      svc.loadProfile(agent, did).catch(() => state.profile || null),
      svc.loadRunningTimer(agent, did).catch(() => null),
    ])
    // The running clock is the PDS singleton (source of truth across devices),
    // BUT an in-flight load can resolve while a just-started (or just-stopped)
    // clock's write is still sitting in the outbox — the PDS read is then stale
    // and would wrongly stop a running clock (or resurrect a stopped one). The
    // outbox is the local source of truth, so a not-yet-flushed op wins: a
    // pending put keeps/rebuilds the clock, a pending delete clears it, and we
    // fall back to the PDS record only when nothing is queued for this device.
    // (This is why starting a clock and closing its sheet no longer stops it.)
    const timerKey = outbox.opKey(did, svc.TRACKER_COLLECTIONS.timer, 'self')
    const pendingTimer = await outbox.getOp(timerKey).catch(() => undefined)
    const timerFromRec = timerRec?.value?.tracker
      ? { trackerUri: timerRec.value.tracker, startedAt: timerRec.value.startedAt, category: timerRec.value.category || null, note: timerRec.value.note || null }
      : null
    let runningTimer
    if (timerEpoch !== timerEpochAtStart) {
      // The clock changed locally mid-load; this snapshot is stale for it. Keep
      // whatever the local mutators have set (their outbox writes are authoritative).
      runningTimer = state.runningTimer
    } else if (pendingTimer?.type === 'put' && pendingTimer.record?.tracker) {
      const r = pendingTimer.record
      runningTimer = { trackerUri: r.tracker, startedAt: r.startedAt, category: r.category || null, note: r.note || null }
    } else if (pendingTimer?.type === 'delete') {
      runningTimer = null
    } else {
      runningTimer = timerFromRec
    }
    // atproto Spaces: anything the user keeps in a permissioned repo is invisible
    // to the reads above (different namespace, no firehose), so it's loaded
    // separately and merged. The merge is additive and total-failure-tolerant —
    // if the PDS stopped serving spaces, or a group was deleted out from under
    // us, the public-repo load still lands intact.
    const merged = await mergeSpaceData({ trackers, entriesByTracker, folders, challenges, participations })

    const timerConflicts = findSessionConflicts(merged.entriesByTracker)
    set({ status: 'ready', trackers: merged.trackers, entriesByTracker: merged.entriesByTracker, folders: merged.folders, challenges: merged.challenges, participations: merged.participations, follows, likes, blocks, dashboards, widgets, preferences, progress, referral, profile, runningTimer, timerConflicts, error: null })
    persist()
    // If we arrived through someone's invite link, resolve who invited us so the
    // UI can OFFER to accept the referral — but don't write anything yet. The
    // record is only created when the user explicitly accepts (onboarding or the
    // Settings referral card). No auto-attribution.
    resolvePendingReferrer().catch(() => {})
    // Then, in the background, sync every connected tracker forward: read its
    // source collection and materialize real …entry records for any days since it
    // was connected that we don't already have (fills gaps from time away). Writes
    // go through the offline-first outbox; failures just wait for the next resync.
    syncAllConnections(trackers).catch(() => {})
  } catch (e) {
    if (state.status !== 'ready') set({ status: 'error', error: e.message })
  }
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
 * bundle swallows its own failures: an unreachable space costs you that space's
 * data, never the load.
 */
// The space probe runs in parallel with the first tracker load, so that load
// usually lands before we know which spaces exist. Re-run it whenever the set
// changes — which also covers creating a private space or joining a group
// mid-session, without every one of those call sites remembering to refresh.
let _lastSpaceKey = null
subscribeSpaces(() => {
  if (!agent || !did) return
  const st = getSpaceState()
  if (st.status === 'checking') return
  const key = `${st.supported}:${allSpaceUris().join('|')}`
  if (key === _lastSpaceKey) return
  const first = _lastSpaceKey === null
  _lastSpaceKey = key
  // Nothing to fold in on the first settle if there are no spaces: the load
  // already running covers it.
  if (first && !allSpaceUris().length) return
  load()
})

async function mergeSpaceData(base) {
  const spaceState = getSpaceState()
  if (!spaceState.supported) return base
  const uris = allSpaceUris()
  if (!uris.length) return base

  let bundles = []
  try {
    bundles = await Promise.all(uris.map((uri) => spaceSvc.loadSpaceBundle(agent, did, uri)))
  } catch {
    return base
  }

  const trackers = [...base.trackers]
  const folders = [...base.folders]
  const challenges = [...base.challenges]
  const participations = [...base.participations]
  const entriesByTracker = { ...base.entriesByTracker }
  for (const b of bundles) {
    trackers.push(...b.trackers)
    folders.push(...b.folders)
    challenges.push(...b.challenges)
    participations.push(...b.participations)
    for (const [uri, entries] of Object.entries(b.entriesByTracker)) {
      entriesByTracker[uri] = entries
    }
  }
  // Same ordering rule as loadAllTrackers, applied to the union.
  trackers.sort((a, b) =>
    String(b.value?.updatedAt || b.value?.createdAt || '').localeCompare(
      String(a.value?.updatedAt || a.value?.createdAt || ''),
    ),
  )
  return { trackers, entriesByTracker, folders, challenges, participations }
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
  _syncing.add(cur.uri)
  try {
    const scale = cur.value?.scale || 0
    const connectedDate = localDateOf(conn.connectedAt) || svc.todayLocalDate()
    const since = history ? null : connectedDate
    const { records, capped } = await connSvc.listForeignRecords(agent, did, conn.collection)
    // The tracker may have been deleted while we were reading the source — its
    // entry deletes are already queued, and writing now would resurrect orphaned
    // entries (our puts share the deterministic rkeys of the queued deletes).
    if (!currentTracker(cur.uri)) return { ok: false }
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
      if (manualDates.has(date)) continue
      const prev = autoByDate.get(date)
      if (!prev || Number(prev.value?.value) !== Number(value)) {
        puts.push({ date, value, backfill: date < connectedDate })
      }
    }
    // Deletions reconcile source removals — but ONLY for the forward window. A
    // backfill is additive (a paging cap means we may not have re-seen the oldest
    // days, so we must not prune them); forward syncs cover the recent window,
    // which is never capped, so removing a vanished day there is safe.
    if (!history) {
      for (const [date] of autoByDate) {
        if (date < connectedDate) continue // pre-connect history: leave alone
        if (!derivedByDate.has(date)) deletes.push(date)
      }
    }

    if (!puts.length && !deletes.length) return { ok: true, capped, changed: 0 }
    if (!currentTracker(cur.uri)) return { ok: false } // deleted while diffing

    // Build the new local entry list (optimistic) + enqueue durable ops.
    const collection = svc.TRACKER_COLLECTIONS.entry
    const nextAuto = new Map(autoByDate)
    for (const d of deletes) {
      nextAuto.delete(d)
      const rkey = await deterministicEntryRkey(cur.uri, d)
      await enqueueDelete(collection, rkey, spaceOf(cur))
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
      await enqueuePut(collection, rkey, record)
    }
    const merged = [...manual, ...nextAuto.values()].sort(byEntryTime)
    set({ entriesByTracker: { ...state.entriesByTracker, [cur.uri]: merged } })
    persist()
    return { ok: true, capped, changed: puts.length + deletes.length }
  } catch {
    return { ok: false } // transient — next resync retries
  } finally {
    _syncing.delete(cur.uri)
  }
}

// Forward-sync every connected tracker (called after each load).
async function syncAllConnections(trackers) {
  const connected = (trackers || []).filter(hasConnection)
  for (const t of connected) await syncConnectedTracker(t, { history: false })
}

// Recompute one connected tracker after connecting/editing (forward window).
export function refreshConnection(tracker) {
  return syncConnectedTracker(tracker, { history: false })
}

// The opt-in "Backfill history" action: pull the whole source collection,
// materialize pre-connection days (tagged backfill), and stamp backfilledAt.
export async function backfillConnectedTracker(tracker) {
  const res = await syncConnectedTracker(tracker, { history: true })
  if (res?.ok) await updateTracker(tracker, { connection: { ...(currentTracker(tracker.uri)?.value?.connection || tracker.value?.connection), backfilledAt: nowIso() } })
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
      isOnline() ? 'Backfill failed. Try again.' : 'Can’t import history offline. Try again when you’re back.',
      'error',
    )
    return res
  }
  pushToast(
    res.changed
      ? `Backfilled ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ' (capped)' : ''}.`
      : 'Already up to date.',
    'success',
  )
  return res
}

// One-off preview for the connection editor (no store mutation).
export function previewConnection(connection, scale = 0) {
  if (!agent || !did || !connection?.collection) return Promise.resolve(null)
  return connSvc.previewConnection(agent, did, connection, scale)
}
// Collections present in the user's repo, for the connection picker.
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
function retryable(e) {
  if (!isOnline()) return true
  if (!e) return true
  if (e.code === 'OAUTH_SESSION_MISSING' || e.code === 'VALIDATION_TRANSIENT_ERROR') return true
  if (e.status == null) return true // fetch threw (offline / network)
  if (e.status >= 500 || e.status === 429 || e.status === 408) return true
  return false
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
export function flush() {
  if (!agent || !did) return Promise.resolve()
  if (_flushP) return _flushP
  _flushP = _drainOutbox().finally(() => {
    _flushP = null
  })
  return _flushP
}

async function _drainOutbox() {
  if (!isOnline()) {
    setSync({ online: false })
    return
  }
  const ops = await outbox.getOps(did)
  setSync({ pending: ops.length, syncing: ops.length > 0, online: true })
  let reload = false
  for (const op of ops) {
    try {
      // An op carrying a `space` is a write into a permissioned repo (atproto
      // Spaces): same CRUD, a different namespace, and one extra `space` arg.
      // Everything else about the queue — coalescing, retry, the 4xx drop — is
      // identical, which is the whole point of routing here rather than giving
      // spaces their own queue.
      if (op.type === 'put') {
        if (op.space) {
          await agent.com.atproto.space.putRecord({ space: op.space, repo: did, collection: op.collection, rkey: op.rkey, record: op.record })
        } else {
          await agent.com.atproto.repo.putRecord({ repo: did, collection: op.collection, rkey: op.rkey, record: op.record })
        }
      } else if (op.space) {
        await agent.com.atproto.space.deleteRecord({ space: op.space, repo: did, collection: op.collection, rkey: op.rkey })
      } else {
        await agent.com.atproto.repo.deleteRecord({ repo: did, collection: op.collection, rkey: op.rkey })
      }
      await outbox.deleteOp(op.key)
      setSync({ pending: await outbox.countOps(did) })
    } catch (e) {
      if (retryable(e)) {
        setSync({ online: isOnline(), syncing: false })
        return // leave this and the rest queued; we'll retry on reconnect
      }
      await outbox.deleteOp(op.key) // permanent: drop
      if (op.type === 'put') {
        reload = true
        pushToast('A change couldn’t be saved and was reverted.', 'error')
      }
    }
  }
  setSync({ pending: await outbox.countOps(did), syncing: false, online: true })
  if (reload) load()
}

async function bumpPending() {
  try {
    setSync({ pending: await outbox.countOps(did) })
  } catch {
    setSync({ pending: getSync().pending })
  }
}
async function enqueue(op) {
  try {
    await outbox.addOp(op)
  } catch {
    pushToast('Couldn’t queue an offline change.', 'error')
    return
  }
  await bumpPending()
  scheduleFlush()
}
// ---- atproto Spaces routing ----
// A tracker that lives in a permissioned space has a space-form at:// URI, and
// every record hanging off it names that URI. So instead of threading a `space`
// argument through fifty write sites, a record's destination is READ OFF the
// parent it already points at. Records with no parent (preferences, progress,
// the running-timer singleton) stay in the public repo, which is where those
// personal UI records belong.
const PARENT_URI_FIELDS = ['tracker', 'challenge', 'subject']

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
const enqueuePut = (collection, rkey, record, space = null) => {
  const dest = space || inferSpace(collection, record)
  return enqueue({ key: outbox.opKey(did, collection, rkey, dest), did, type: 'put', collection, rkey, record, space: dest, ts: Date.now() })
}
const enqueueDelete = (collection, rkey, space = null) =>
  enqueue({ key: outbox.opKey(did, collection, rkey, space), did, type: 'delete', collection, rkey, space, ts: Date.now() })
// Bulk variant: one IndexedDB transaction + one pending-count refresh, for
// cascades (deleting a tracker enqueues an op per entry record).
async function enqueueDeletes(collection, rkeys, space = null) {
  if (!rkeys.length) return
  try {
    await outbox.addOps(rkeys.map((rkey) => ({ key: outbox.opKey(did, collection, rkey, space), did, type: 'delete', collection, rkey, space, ts: Date.now() })))
  } catch {
    pushToast('Couldn’t queue an offline change.', 'error')
    return
  }
  await bumpPending()
  scheduleFlush()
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
function logShareContent(tracker, { note, event = 'log', valueScaled } = {}) {
  const cur = currentTracker(tracker.uri) || tracker
  const v = cur.value || {}
  const substrate = substrateOf(cur)
  const goal = goalOf(cur)
  const scale = v.scale || 0
  const unit = v.unit || ''
  const entries = state.entriesByTracker[tracker.uri] || []
  const withUnit = (scaled) => `${formatNum(fromStored(scaled, scale))}${unit ? ` ${unit}` : ''}`
  let valueText = ''
  let streak = 0
  // Derive the shared value/label from the tracker's GOAL (substrate model). A
  // streak goal drives the streak count; a reach goal drives the value text via
  // its aggregation; open (no-goal) number trackers fall back to the derived
  // current reading. List/dataset carry no numeric value (the note snippet does).
  if (substrate === 'number') {
    const gt = goal?.type
    if (gt === 'streak') {
      streak = habitStreak(entries, habitPeriod(cur), habitTarget(cur))
    } else if (gt === 'reach') {
      valueText =
        goal.aggregation === 'mean'
          ? `${withUnit(meanScaled(entries))} avg`
          : withUnit(targetCurrentScaled(entries, goal.aggregation, goal.startValue || 0))
    } else {
      const s = deriveGoalStatus(cur, entries)
      if (s && s.current != null) valueText = `${formatNum(s.current)}${unit ? ` ${unit}` : ''}`
    }
  } else if (substrate === 'time') {
    // Time sessions: the shared value is today's SUMMED duration (the day total
    // reads better than one session). Streaks count SESSIONS PER DAY
    // (dailyItemCounts) to match goals.js deriveStreak — feeding summed seconds
    // to habitStreak would over-count against a timesPerPeriod > 1 target.
    const daily = dailyDurationTotals(entries)
    if (goal?.type === 'streak') {
      streak = habitStreak(dailyItemCounts(entries), habitPeriod(cur), habitTarget(cur))
    }
    const todayKey = svc.todayLocalDate()
    const todaySecs = daily.find((e) => e.value?.date === todayKey)?.value?.value || 0
    if (todaySecs > 0) valueText = formatDuration(todaySecs)
  }
  if (valueScaled != null) {
    valueText = substrate === 'time' ? formatDuration(valueScaled) : withUnit(valueScaled)
  }
  // Build the OG card params + a /s landing link (unfurls anywhere, carries the
  // referral code, and doubles as the card image uploaded to the Bluesky embed).
  const og = { kind: event, title: v.name || 'My tracker', handle: myHandle, subtitle: 'Public accountability on the AT Protocol' }
  if (event === 'streak') {
    og.value = String(streak)
    og.unit = 'days'
  } else if (valueText) {
    og.value = valueText
  }
  const link = shareUrl({ ...og, ref: myHandle || did, to: '/' })
  const ogImage = ogImageUrl(og)
  const message = logPostText({
    trackerName: v.name,
    kind: substrate,
    valueText,
    streak,
    note,
    event,
    custom: v.share?.message,
    includeStreak: v.share?.includeStreak !== false,
  })
  const embed = logCardEmbed({ link, trackerName: v.name, event, valueText, streak })
  return { message, embed, link, ogImageUrl: ogImage }
}

// Decide whether a fresh log should publish, based on the tracker's chosen
// trigger. `valueScaled` is the just-logged value; `prevMaxScaled` is the best
// value BEFORE it (for personal-record detection). Event-triggered shares latch
// so they fire once per milestone, not on every subsequent log.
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
    const trigger = share.trigger || 'cadence'
    let fire = false
    let event = 'log'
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
      if (reached && !shareStore.hasFiredMilestone(did, tracker.uri, 'goal')) {
        shareStore.markMilestone(did, tracker.uri, 'goal')
        fire = true
        event = 'goal'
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
      if (m && !shareStore.hasFiredMilestone(did, tracker.uri, `streak-${m}`)) {
        shareStore.markMilestone(did, tracker.uri, `streak-${m}`)
        fire = true
        event = 'streak'
      }
    }
    if (!fire) return
    const content = logShareContent(cur, { ...contentOpts, event })
    if (!shareStore.hasSharedBefore(did, tracker.uri)) {
      // First auto-post for this tracker: preview + confirm before publishing.
      openBskyCompose({ kind: 'log', trackerUri: tracker.uri, firstRun: true, message: content.message, embed: content.embed, link: content.link, ogImageUrl: content.ogImageUrl })
      return
    }
    await sendComposedPost(agent, did, { message: content.message, embed: content.embed, ogImageUrl: content.ogImageUrl })
    pushToast('Shared to Bluesky', 'success', 2500)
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
    const trigger = share.trigger || 'cadence'
    let fire = false
    let event = 'log'
    if (trigger === 'goal') {
      if (done >= total && total > 0 && !shareStore.hasFiredMilestone(did, tracker.uri, 'goal')) {
        shareStore.markMilestone(did, tracker.uri, 'goal')
        fire = true
        event = 'goal'
      }
    } else {
      const every = Math.max(1, Math.floor(share.every) || 1)
      fire = shareStore.bumpAndShouldShare(did, tracker.uri, every).fire
    }
    if (!fire) return
    const valueText = `${pct}% complete`
    const og = { kind: event, title: cur.value?.name || 'My project', value: valueText, handle: myHandle, subtitle: 'Public accountability on the AT Protocol' }
    const link = shareUrl({ ...og, ref: myHandle || did, to: '/' })
    const ogImage = ogImageUrl(og)
    const message = logPostText({ trackerName: cur.value?.name, kind: 'project', valueText, event, custom: share.message })
    const embed = logCardEmbed({ link, trackerName: cur.value?.name, event, valueText })
    if (!shareStore.hasSharedBefore(did, tracker.uri)) {
      openBskyCompose({ kind: 'log', trackerUri: tracker.uri, firstRun: true, message, embed, link, ogImageUrl: ogImage })
      return
    }
    await sendComposedPost(agent, did, { message, embed, ogImageUrl: ogImage })
    pushToast('Shared to Bluesky', 'success', 2500)
  } catch {
    // Share failure must not disrupt the milestone toggle.
  }
}

// Save/clear a tracker's auto-share config (per-tracker opt-in). Also seeds the
// "posted before" flag off so the first real post previews.
export function saveShareConfig(tracker, cfg) {
  return updateTracker(tracker, { share: cfg && cfg.enabled ? cfg : { ...(cfg || {}), enabled: false } })
}
// The compose sheet calls this after the user confirms a tracker's first
// auto-post, so subsequent posts for that tracker go out silently.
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
// user can see/tweak/publish it now). Doesn't touch the auto-post cadence.
export function previewTrackerShare(tracker) {
  const content = logShareContent(tracker, {})
  openBskyCompose({ kind: 'log', message: content.message, embed: content.embed, link: content.link, ogImageUrl: content.ogImageUrl })
}

// ---- Number entry mutations (deterministic day rkey; one datapoint per day) ----
// opts.op === 'add' adds `value` to the existing datapoint for that date (for
// increment-style presets like "+1 coffee"); the default overwrites it. All
// Number writers stamp trackerKind:'number' and are gated on usesDayRkey — List
// and Dataset entries are TID pages (append), never per-day upserts.
export async function logNumber(tracker, value, opts = {}) {
  if (!usesDayRkey(tracker)) return { ok: false } // list/dataset append via addListEntry/addRow
  if (refuseArchived(tracker)) return { ok: false }
  // Connected trackers are auto-tracked (read-only); manual logs would be
  // clobbered on the next refresh, so refuse them up front.
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('This tracker auto-tracks from a connected lexicon.')
    return { ok: false }
  }
  const date = opts.date || svc.todayLocalDate()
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
  if (!usesDayRkey(tracker)) return
  if (hasConnection(currentTracker(tracker.uri) || tracker)) return
  const d = date || svc.todayLocalDate()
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
  if (!usesDayRkey(tracker)) return { ok: false } // list/dataset pages edit via editListEntry/editRow
  // Connected trackers are auto-tracked; a manual edit would fight the next sync.
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('This tracker auto-tracks from a connected lexicon.')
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
  const note = opts.note
  const today = todayValueScaled(entries) || 0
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
  if (!usesDayRkey(tracker)) return Promise.resolve({ ok: false })
  if (refuseArchived(tracker)) return Promise.resolve({ ok: false })
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('This tracker auto-tracks from a connected lexicon.')
    return Promise.resolve({ ok: false })
  }
  haptic('light')
  const date = opts.date || svc.todayLocalDate()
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
// device-local state in clockStore — a session only becomes a record on stop /
// manual add, flowing through the same optimistic set + outbox as list entries.
export async function addTimeEntry(tracker, { startedAt, endedAt, category, note, durationSeconds } = {}) {
  if (substrateOf(tracker) !== 'time') return { ok: false }
  if (refuseArchived(tracker)) return { ok: false }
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
  await enqueuePut(collection, rkey, record)
  // Every stopped/added session is a fresh datapoint — eligible for auto-share.
  maybeAutoShare(tracker, { isNew: true, note: body, valueScaled: value }).catch(() => {})
  return { ok: true, rkey }
}

// Edit one session in place (rkey-addressed, like list pages). New start/end
// times re-normalize to full ISO and recompute BOTH the duration `value` and the
// local `date` (the day can move with startedAt). `category`/`note` undefined =
// leave as-is; '' clears.
export async function editTimeEntry(tracker, entry, { startedAt, endedAt, category, note } = {}) {
  if (!entry?.rkey) return { ok: false }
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
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, entry.rkey, record)
  return { ok: true }
}

export async function deleteTimeEntry(tracker, entry) {
  if (!entry?.rkey) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: (state.entriesByTracker[tracker.uri] || []).filter((e) => e.rkey !== entry.rkey) } })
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

// Write (or overwrite) the running-clock singleton from a UI-shape running object.
async function putRunningTimer(running) {
  bumpTimerEpoch()
  const collection = svc.TRACKER_COLLECTIONS.timer
  const record = {
    $type: collection,
    tracker: running.trackerUri,
    startedAt: running.startedAt,
    createdAt: running.startedAt,
  }
  if (running.category) record.category = running.category
  if (running.note) record.note = running.note
  await enqueuePut(collection, 'self', record)
}

// Clear the running clock locally + delete the PDS singleton. (Put→delete on the
// shared did::timer::self key coalesces, so a start+stop while offline nets to a
// delete — correct: the session entry is written separately.)
async function clearRunningTimer() {
  bumpTimerEpoch()
  set({ runningTimer: null })
  persist()
  await enqueueDelete(svc.TRACKER_COLLECTIONS.timer, 'self')
}

// Start the clock on a tracker. One global timer: if a clock is already running
// (this device or another, via the loaded singleton), stop+commit it first. The
// startedAt captured here is persisted to the PDS so another device can continue.
export async function startClock(tracker, { category, note } = {}) {
  if (!tracker?.uri) return null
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
  const result = await addTimeEntry(tracker, {
    startedAt: running.startedAt,
    endedAt: nowIso(),
    category: running.category,
    note: running.note,
  })
  // Only clear once the session is safely committed; on a hard refusal keep it.
  if (result?.ok) await clearRunningTimer()
  return result
}

// Abandon the running session without committing an entry.
export async function cancelClock() {
  if (!state.runningTimer) return
  await clearRunningTimer()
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
export async function resolveTimerConflict(trackerUri, dropRkeys = []) {
  const tracker = currentTracker(trackerUri)
  if (!tracker) return
  for (const rkey of dropRkeys) {
    const entry = (state.entriesByTracker[trackerUri] || []).find((e) => e.rkey === rkey)
    if (entry) await deleteTimeEntry(tracker, entry)
  }
  set({ timerConflicts: findSessionConflicts(state.entriesByTracker) })
}

// Reactive hook for the running clock (header chip, Quick Log banner, bars).
export function useClock() {
  const s = useSyncExternalStore(subscribe, () => state)
  return { running: s.runningTimer }
}

// Reactive hook for pending double-stop conflicts (the reconcile banner/sheet).
export function useTimerConflicts() {
  const s = useSyncExternalStore(subscribe, () => state)
  return s.timerConflicts
}

// ---- List pages (timestamped entries; many per day; TID rkey) ----
// A list entry is a regular …entry record with a TID rkey (time-sortable, so the
// repo listing is already a timeline), trackerKind 'list', value 1 (so
// count/streak aggregation works uniformly), text in `note`, an optional `title`,
// and an optional `choice` (for a choice-vocabulary list). Never routed through
// the per-day upsert paths above. Generalizes the old logbook page (+choice).
export async function addListEntry(tracker, { text, title, choice, date, images } = {}) {
  const body = String(text || '').trim()
  const pick = String(choice || '').trim()
  if (!body && !pick) return { ok: false } // note-only or choice-only both allowed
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
export async function editListEntry(tracker, entry, { text, title, choice } = {}) {
  if (!entry?.rkey) return { ok: false }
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
  const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === entry.rkey ? { ...e, value: record } : e))
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, entry.rkey, record)
  return { ok: true }
}

export async function deleteListEntry(tracker, entry) {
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
  if (!entry?.rkey) return { ok: false }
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
// Stamp result onto a finished record (derive when the mode says so).
function stampResult(tracker, record, explicit) {
  let res = explicit
  if (res == null && resultModeOf(tracker) === 'derived') {
    res = isCricket(tracker)
      ? deriveCricketResult({ value: record })
      : deriveGameResult({ value: record }, scoringOf(tracker), { scale: scoringScale(tracker) })
  }
  if (res === 'win' || res === 'loss' || res === 'draw') record.result = res
  return record
}

// Start a match: create the in-progress session entry.
export async function startGameSession(tracker, { opponent, date } = {}) {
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
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const rounds = [...(cur.value.rounds || [])]
  rounds.push({ index: rounds.length, ...normalizeRound(round) })
  await putGameSession(tracker, session.rkey, withGameTotal(tracker, { ...cur.value, rounds }))
  return { ok: true }
}

// Edit one round in place (index-addressed).
export async function editGameRound(tracker, session, index, round) {
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const rounds = (cur.value.rounds || []).map((r, i) => (i === index ? { index: i, ...normalizeRound(round) } : r))
  await putGameSession(tracker, session.rkey, withGameTotal(tracker, { ...cur.value, rounds }))
  return { ok: true }
}

// Delete one round, re-indexing the remainder.
export async function deleteGameRound(tracker, session, index) {
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const rounds = (cur.value.rounds || []).filter((_, i) => i !== index).map((r, i) => ({ ...r, index: i }))
  await putGameSession(tracker, session.rkey, withGameTotal(tracker, { ...cur.value, rounds }))
  return { ok: true }
}

// End a match: stamp endedAt + result (derived unless manual/none or explicit),
// then fire the auto-share cadence (a finished match is the shareable datapoint).
export async function endGameSession(tracker, session, { result } = {}) {
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const record = stampResult(tracker, withGameTotal(tracker, { ...cur.value, endedAt: nowIso() }), result)
  await putGameSession(tracker, session.rkey, record)
  maybeAutoShare(tracker, { isNew: true }).catch(() => {})
  return { ok: true }
}

// Abandon / delete a session (in-progress cancel or a finished-match delete).
export async function deleteGameSession(tracker, session) {
  if (!session?.rkey) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: (state.entriesByTracker[tracker.uri] || []).filter((e) => e.rkey !== session.rkey) } })
  persist()
  await enqueueDelete(collection, session.rkey, spaceOf(tracker))
}
export const cancelGameSession = deleteGameSession

// Manually log a completed past match in one shot (rounds already assembled).
export async function logGameSession(tracker, { rounds, opponent, result, date } = {}) {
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
  if (!entry?.rkey || !entry.value) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  const list = state.entriesByTracker[tracker.uri] || []
  if (list.some((e) => e.rkey === entry.rkey)) return
  const next = [...list, entry].sort((a, b) =>
    String(a.value?.createdAt || a.rkey).localeCompare(String(b.value?.createdAt || b.rkey)),
  )
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: next } })
  persist()
  await enqueuePut(collection, entry.rkey, entry.value)
}
// Flip a single entry's discoverability (feed/profile surfaces filter
// visibility='public'). Setting 'unlisted' hides just this one post from the
// broadcast feed without deleting it or touching the tracker's other entries.
// Substrate-agnostic: every entry is the same …entry collection.
export async function setEntryVisibility(tracker, entry, visibility) {
  if (!entry?.rkey || !entry.value) return { ok: false }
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
function putProject(tracker, milestones) {
  const collection = svc.TRACKER_COLLECTIONS.project
  const record = { ...tracker.value, milestones: stripLinkedDone(milestones), $type: collection, updatedAt: nowIso() }
  set({ trackers: state.trackers.map((t) => (t.uri === tracker.uri ? { ...t, value: record } : t)) })
  persist()
  return enqueuePut(collection, tracker.rkey, record)
}
// Toggle a MANUAL milestone's completion. Refuses LINKED rows — their completion
// is derived from the linked tracker's goal and must never be hand-set.
export function toggleMilestone(tracker, milestoneId) {
  const cur = currentTracker(tracker.uri) || tracker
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
  const ms = [...(cur.value.milestones || []), { id: generateRkey(), title, trackerUri, order: (cur.value.milestones || []).length }]
  return putProject(cur, ms)
}
// Change or clear a milestone's linked target. A non-empty trackerUri (re)links
// the row (dropping any manual done); an empty trackerUri converts it back to a
// manual, not-done milestone.
export function relinkMilestone(tracker, milestoneId, trackerUri) {
  const cur = currentTracker(tracker.uri) || tracker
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
// the new array positions so the lexicon's order field stays truthful.
export function moveMilestone(tracker, milestoneId, dir) {
  const cur = currentTracker(tracker.uri) || tracker
  const ms = [...(cur.value.milestones || [])]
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
  const ms = [...(cur.value.milestones || [])]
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
  for (const m of ms) if (!seen.has(m.id)) next.push(m)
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
 */
export async function createTracker(substrate, fields, opts = {}) {
  const collection = svc.TRACKER_COLLECTIONS[substrate]
  const space = opts.space || null
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, visibility: 'unlisted', ...fields, createdAt: t0, updatedAt: t0 }
  // A tracker inside a space is already behind a membership perimeter, and the
  // app's broadcast surfaces (feed, public profiles, AppView) can't see it at
  // all — it never reaches the firehose. Stamping 'public' there would be a lie
  // the spec text would repeat back, so a space tracker is always unlisted.
  if (space) record.visibility = 'unlisted'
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
// and timestamps, default to unlisted, and backlink to the origin. Entries/
// milestone-done state are the owner's history, so config carries over but a
// copied project resets MANUAL milestones to not-done and strips any stored done
// off LINKED milestones (their completion re-derives from the linked tracker).
export async function copyTracker(substrate, record, source, opts = {}) {
  const { $type, createdAt, updatedAt, archivedAt, ...rest } = record || {}
  const fields = { ...rest, visibility: 'unlisted' }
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
  return createTracker(substrate, fields, opts)
}

export async function updateTracker(tracker, fields) {
  const collection = svc.TRACKER_COLLECTIONS[substrateOf(tracker)]
  const cur = currentTracker(tracker.uri) || tracker
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  set({ trackers: state.trackers.map((t) => (t.uri === tracker.uri ? { ...t, value: record } : t)) })
  persist()
  await enqueuePut(collection, tracker.rkey, record, spaceOf(cur))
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
  const connectedAt = prev?.collection === connection?.collection && prev?.connectedAt ? prev.connectedAt : nowIso()
  const conn = { ...connection, connectedAt }
  await updateTracker(tracker, { connection: conn })
  await refreshConnection(tracker) // reads the freshly-updated tracker from state
}
// Stop auto-tracking. The already-materialized entries are real logs, so we keep
// them (manual logging re-enables and the user can edit/delete them from now on);
// only the connection config is removed so no further sync runs.
export async function disconnectTracker(tracker) {
  await updateTracker(tracker, { connection: undefined })
}
export function setVisibility(tracker, visibility) {
  return updateTracker(tracker, { visibility })
}

export async function deleteTracker(tracker) {
  const collection = svc.TRACKER_COLLECTIONS[substrateOf(tracker)]
  const space = spaceOf(tracker)
  const entries = state.entriesByTracker[tracker.uri] || []
  const nextE = { ...state.entriesByTracker }
  delete nextE[tracker.uri]
  set({ trackers: state.trackers.filter((t) => t.uri !== tracker.uri), entriesByTracker: nextE })
  persist()
  await enqueueDelete(collection, tracker.rkey, space)
  // Also delete the tracker's entry records — they're world-readable PDS records
  // that would otherwise orphan in the repo (and keep resurfacing on reload).
  // One bulk transaction: per-op enqueues would be O(N) IDB round-trips and
  // widen the window where closing the app strands un-enqueued deletes.
  await enqueueDeletes(svc.TRACKER_COLLECTIONS.entry, entries.map((e) => e.rkey).filter(Boolean), space)
  // Drop the deleted tracker from any folder that referenced it.
  const affected = state.folders.filter((f) => (f.value?.members || []).includes(tracker.uri))
  for (const f of affected) {
    await updateFolder(f, { members: (f.value?.members || []).filter((m) => m !== tracker.uri) })
  }
}

// ---- folder mutations (groups of trackers/challenges; embedded member URIs) ----
export async function createFolder(fields = {}) {
  const collection = svc.TRACKER_COLLECTIONS.folder
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, visibility: 'unlisted', members: [], ...fields, createdAt: t0, updatedAt: t0 }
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
  const collection = svc.TRACKER_COLLECTIONS.folder
  const cur = currentFolder(folder.uri) || folder
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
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
export async function createChallenge(fields = {}, opts = {}) {
  const collection = svc.TRACKER_COLLECTIONS.challenge
  const space = opts.space || null
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, visibility: 'public', ...fields, createdAt: t0, updatedAt: t0 }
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
  const collection = svc.TRACKER_COLLECTIONS.challenge
  const cur = state.challenges.find((c) => c.uri === challenge.uri) || challenge
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  set({ challenges: state.challenges.map((c) => (c.uri === challenge.uri ? { ...c, value: record } : c)) })
  persist()
  await enqueuePut(collection, challenge.rkey, record, spaceOf(cur))
}

export async function deleteChallenge(challenge) {
  const collection = svc.TRACKER_COLLECTIONS.challenge
  set({ challenges: state.challenges.filter((c) => c.uri !== challenge.uri) })
  persist()
  await enqueueDelete(collection, challenge.rkey, spaceOf(challenge))
}

// Join a challenge by writing a participant record to my own repo, binding one
// of my trackers whose public entries get scored. Deterministic rkey per
// challenge → re-joining (e.g. switching trackers) upserts, no duplicate.
// `substrate` denormalizes the bound tracker's substrate (written to the
// `trackerKind` field); `joinedVia` records clone vs bind.
export async function joinChallenge({ challengeUri, trackerUri, substrate, joinedVia, displayName }) {
  const collection = svc.TRACKER_COLLECTIONS.challengeParticipant
  // Joining a group challenge writes the participant record into the same
  // space the challenge lives in — otherwise it would announce on the public
  // firehose that you joined something private, and name the group's URI.
  const space = spaceOfUri(challengeUri)
  const rkey = await deterministicRkey(`${did}|${challengeUri}`)
  const record = {
    $type: collection,
    challenge: challengeUri,
    tracker: trackerUri,
    trackerKind: substrate,
    createdAt: nowIso(),
  }
  if (joinedVia) record.joinedVia = joinedVia
  if (displayName) record.displayName = displayName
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
  // Backlink to the challenge as the copy source (parity with copyTracker).
  await updateTracker(tracker, { source: { uri: challenge.uri } })
  await joinChallenge({ challengeUri: challenge.uri, trackerUri: tracker.uri, substrate, joinedVia: 'clone', displayName })
  return tracker
}

export async function leaveChallenge(challengeUri) {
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
export async function postComment({ subjectUri, subjectDid, subjectCollection, text, visibility = 'public' }) {
  const collection = svc.TRACKER_COLLECTIONS.comment
  const rkey = generateRkey()
  const record = {
    $type: collection,
    subject: subjectUri,
    text: String(text || '').trim(),
    visibility,
    createdAt: nowIso(),
  }
  if (subjectDid) record.subjectDid = subjectDid
  if (subjectCollection) record.subjectCollection = subjectCollection
  await enqueuePut(collection, rkey, record)
  return { uri: svc.buildAtUri(did, collection, rkey), rkey, value: record }
}

// ---- social graph: follows (accounts I follow) ----
// A follow record is written to my own repo; the AppView aggregates the graph to
// power the following feed and follower/following counts. Deterministic rkey per
// (me, subject) → re-following upserts (no duplicate); unfollow deletes.
export async function followUser(subjectDid) {
  if (!subjectDid || subjectDid === did || isFollowing(subjectDid)) return
  const collection = svc.TRACKER_COLLECTIONS.follow
  const rkey = await deterministicRkey(`${did}|${subjectDid}`)
  const record = { $type: collection, subject: subjectDid, createdAt: nowIso() }
  const follow = { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record }
  set({ follows: [follow, ...state.follows.filter((f) => f.value?.subject !== subjectDid)] })
  persist()
  await enqueuePut(collection, rkey, record)
}

export async function unfollowUser(subjectDid) {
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
export async function likeSubject({ subjectUri, subjectDid, subjectCollection }) {
  if (!subjectUri || isLiked(subjectUri)) return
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
}

export async function unlikeSubject(subjectUri) {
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
  const collection = svc.TRACKER_COLLECTIONS.block
  const mine = state.blocks.find((b) => b.value?.subject === subjectDid)
  const rkey = mine?.rkey || (await deterministicRkey(`${did}|${subjectDid}`))
  set({ blocks: state.blocks.filter((b) => b.value?.subject !== subjectDid) })
  persist()
  await enqueueDelete(collection, rkey)
}

// ---- moderation: engagement gate defaults ----
// Account-wide default for who may like/comment on my trackers (applied to any
// tracker without its own `engagement`). Personal UI setting on the singleton
// preferences record. Per-tracker overrides go through setTrackerEngagement.
export function setDefaultEngagement(mode) {
  return savePreferences({ defaultEngagement: mode || 'everyone' })
}
// Set (or clear, with a falsy mode → inherit the account default) a single
// tracker's engagement gate.
export function setTrackerEngagement(tracker, mode) {
  return updateTracker(tracker, { engagement: mode || undefined })
}
// Stamp the given engagement mode onto EVERY tracker (the "apply across all
// trackers" action). Overwrites any per-tracker override — a deliberate bulk set.
// Returns the number of trackers touched. Rides the offline-first outbox.
export async function applyEngagementToAll(mode) {
  const m = mode || 'everyone'
  const list = state.trackers.slice()
  for (const t of list) {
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
  const collection = svc.TRACKER_COLLECTIONS.dashboard
  const cur = currentDashboard(dashboard.uri) || dashboard
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  set({ dashboards: state.dashboards.map((d) => (d.uri === dashboard.uri ? { ...d, value: record } : d)) })
  persist()
  await enqueuePut(collection, dashboard.rkey, record)
}

// Delete a dashboard and every widget record it owns (no orphans left behind).
export async function deleteDashboard(dashboard) {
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
  const collection = svc.TRACKER_COLLECTIONS.dashboardWidget
  // A widget is a personal report record in the PUBLIC repo, and it stores the
  // at:// URI of the tracker it charts. For a tracker in a permissioned space
  // that URI names the space and the record — so publishing the widget would
  // broadcast both the existence of the private tracker and where to find it.
  // Charting private trackers needs dashboards that live in the space too;
  // until then this is refused rather than quietly leaked. See docs/SPACES.md.
  if (fields.tracker && spaceOfUri(fields.tracker)) {
    pushToast('Trackers in a private space can’t be added to a dashboard yet.', 'error')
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
  const collection = svc.TRACKER_COLLECTIONS.dashboardWidget
  const cur = currentWidget(widget.uri) || widget
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  set({ widgets: state.widgets.map((w) => (w.uri === widget.uri ? { ...w, value: record } : w)) })
  persist()
  await enqueuePut(collection, widget.rkey, record)
}

export async function deleteWidget(widget) {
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

// ---- preferences (synced singleton: handedness, theme) ----
// Merge-write the user's 'self' preferences record so device-local settings sync
// across devices. Offline-first like every other write: optimistic local update,
// durable outbox op, background flush. rkey is the literal 'self'.
export async function savePreferences(fields = {}) {
  if (!did) return
  const collection = svc.TRACKER_COLLECTIONS.preferences
  const rkey = 'self'
  const cur = state.preferences?.value || {}
  const record = { ...cur, ...fields, $type: collection, createdAt: cur.createdAt || nowIso(), updatedAt: nowIso() }
  set({ preferences: { uri: svc.buildAtUri(did, collection, rkey), cid: state.preferences?.cid || null, rkey, value: record } })
  persist()
  await enqueuePut(collection, rkey, record)
}

// ---- custom app profile (synced singleton, rkey 'self') ----
// The app's own identity record (displayName / bio / avatar / banner), mirroring
// app.bsky.actor.profile so users without a Bluesky profile still have one. When
// this record is absent the UI falls back to the Bluesky profile per-field.
// Merge-write, offline-first like every other singleton. A field passed as `null`
// is REMOVED from the record (so avatar/banner can be cleared); other fields
// merge over what's there. Blob refs (avatar/banner) must already be uploaded —
// the caller uploads the blob (needs a connection), then the record write itself
// rides the outbox.
export async function saveProfile(fields = {}) {
  if (!did) return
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
  await saveProfile(fields)
  return { ok: true }
}

// ---- leveling / progression (synced singleton, rkey 'self') ----
// The level/XP number itself is DERIVED from activity records (utils/leveling.js),
// never stored. This record only holds the equipped-badge flair + a claimedLevel
// bookkeeping value used to fire level-up celebrations. Offline-first like every
// other write. Merge-write so partial updates don't drop the other field.
export async function saveProgress(fields = {}) {
  if (!did) return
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
export async function recordReferral(referrerDid, via = 'link') {
  if (!did || !referrerDid) return { ok: false }
  if (referrerDid === did) return { ok: false } // can't refer yourself
  if (state.referral?.value?.referrer) return { ok: false } // already attributed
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
export async function acceptReferral() {
  const pending = state.pendingReferrer
  clearPendingRef()
  set({ pendingReferrer: null })
  if (!pending?.did) return { ok: false }
  return recordReferral(pending.did, 'link')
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
export function saveQuickLog(next) {
  return savePreferences({ quickLog: normalizeQuickLog(next) })
}
export function quickLogMode(uri) {
  return qlModeFor(getQuickLog(), uri)
}
// Toggle a tracker's Quick Log presence/size from its own settings ('off'|'full'|'square').
export function setQuickLogMode(uri, mode) {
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
export function useTrackers() {
  return useSyncExternalStore(subscribe, () => state)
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
// Non-reactive current-tracker lookup for imperative callers (e.g. clockStore
// resolving a running clock's tracker at stop time, outside any hook).
export function trackerByUri(uri) {
  return currentTracker(uri)
}
// Has the tracker cache finished loading? clockStore uses this to distinguish a
// genuinely-deleted tracker (ready + not found → discard the session) from one
// that just hasn't hydrated yet (not ready → keep the running clock).
export function trackersReady() {
  return state.status === 'ready'
}
