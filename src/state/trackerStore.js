// Shared, optimistic, OFFLINE-FIRST tracker store.
//
// Every mutation: (1) updates local state instantly, (2) saves this device's
// copy for the next cold paint, a moment later (deviceCopy.js), (3) enqueues a
// durable op in the IndexedDB outbox. A background flush drains the outbox to
// the PDS whenever we're online; offline changes simply wait in the outbox and
// sync on reconnect. We never roll back on transient/offline failures — only a
// permanent (4xx) write is dropped, after which we reload from the PDS to
// reconcile.
import { useEffect, useSyncExternalStore } from 'react'
import * as svc from '../services/trackerService.js'
import { ownReads } from '../services/ownRepo.js'
import * as connSvc from '../services/connectionService.js'
import { hasConnection, deriveEntries, localDateOf, reachedDay, connectionDefinition } from '../utils/connection.js'
import { isLinked, sourceKey, stopsAtADay } from '../utils/linkSources.js'
import { libraryById, libraryOfConnection } from '../utils/library.js'
import { GLYPH_EMOJI } from '../utils/trackerGlyph.js'
import { suggestionReads } from '../utils/appSuggestions.js'
import { generateRkey, deterministicEntryRkey, deterministicRkey } from '../utils/tid.js'
import { checkGuardrail } from '../utils/guardrails.js'
import { todayValueScaled, habitStreak, habitPeriod, habitTarget, targetCurrentScaled, meanScaled, goalReached, allTimeMaxScaled, streakMilestone } from '../utils/metrics.js'
import { substrateOf, usesDayRkey, usesTidRkey, isConnectable, goalOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { hasPlan, restartedGoal } from '../utils/goalPace.js'
import { dayStamp, stampDay } from '../utils/dates.js'
import { goalPartsHold, nextStepOrder, stepsInOrder } from '../utils/project.js'
import { dailyDurationTotals, dailyItemCounts, findSessionConflicts, gameSessionTotal, deriveGameResult } from '../utils/analytics.js'
import { cricketState, deriveCricketResult } from '../utils/cricket.js'
import { formatDuration } from '../utils/duration.js'
import { normalizeQuickLog, applyMode as qlApplyMode, modeFor as qlModeFor } from '../utils/quicklog.js'
import { fromStored, numberFault, numberFaultWords, toStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { DIMENSIONS, SYSTEMS, isDimension, setUnitsViewer, systemFromPreference } from '../utils/units.js'
import { TIME_FORMATS, setTimeFormatViewer } from '../utils/timeOfDay.js'
import { isBskyAppChoice } from '../utils/bskyApps.js'
import { cleanMeasure } from '../utils/measureRecord.js'
import { dismissToast, pushToast, toastShowing } from './toastStore.js'
import * as outbox from './outbox.js'
import { TOGETHER_MIN, hasRoom, plainRun, tookAll, writesOf } from './outboxBatch.js'
import * as sources from './countedSources.js'
import * as shareStore from './shareStore.js'
import { openBskyCompose } from './uiStore.js'
import { sendComposedPost } from '../services/postService.js'
import { accountabilityPost } from '../utils/shareText.js'
import { logShareFigure } from '../utils/shareLog.js'
import { getPendingRef, getPendingVia, clearPendingRef } from '../services/referralService.js'
import { spaceOfUri, parseSpaceUri, buildSpaceRecordUri, buildSpaceUri, isSpaceUri, rkeyOfUri } from '../utils/spaceUri.js'
import { cleanFieldPrivacy, goalOnBroadcast, hasPrivateColumns, isPartRow, isPersonalSpaceUri, joinEntryParts, joinPart, partFor, partKeysOf, partRecordUri, privateFieldKeys, publicRow, publicValueOf, refusesEntryRoute, resplitRow, routeVisibility, splitRow, stripForTemplate, unjoinRow, writesParts } from '../utils/fieldPrivacy.js'
import { challengeProgressFor, templateConnection, unpinned } from '../utils/challenge.js'
import { withoutPublications } from '../utils/publications.js'
import { SPORT_IDS, cleanRoutes, defaultMetrics, isWorkout, orderedColumns } from '../utils/workout.js'
import { isBrokenMetric } from '../utils/trackerMetrics.js'
import { importTimes, isRouteShape } from '../utils/route.js'
import { isHealthRecord, isHeartKey, startsAs, withHeartVisibility } from '../utils/healthData.js'
import { areaMembers, areaPartGate, areasWith, canJoinArea, folderPartFor, folderPartOf as partOfFolder, folderPartUri, isAreaFolder, joinedOrder, partsOfGoneFolders, privateUnsavedWords, splitMembers, templateFolderMembers, templateSeedItems } from '../utils/areas.js'
import { clampText as clampToLexicon } from '../utils/trackerDraft.js'
import { positionsFor } from '../utils/trackerOrder.js'
import * as spaceSvc from '../services/spaceService.js'
import { getSpaceState, allSpaceUris, ensurePersonalSpace, personalKeeps, subscribeSpaces } from './spaceStore.js'
import { SPACE_TYPES, spaceAcceptsCollection } from '../constants/spaces.js'
import { resolveHandleToDid } from '../utils/didResolver.js'
import { setSync, getSync } from './syncStore.js'
import { haptic } from '../utils/haptics.js'
import { deviceTimes, initCheckinDevice, forgetCheckinDevice, forgetCheckinDeviceAccount, setCheckinDevice, setLater, subscribeCheckinDevice } from './checkinDevice.js'
import { forgetChallengesOnDevice } from './challengeDevice.js'
import { withoutDeviceFields } from '../utils/checkin.js'
import { mergeOccurrenceValues, sameOccurrence } from '../utils/checkinFlowMerge.js'
import { joinCheckins, joinKept } from '../utils/privateCheckins.js'
import { KEPT_PRIVATE, joinSettings, movedFieldsIn, reconcileTimes, splitSettings } from '../utils/privateSettings.js'
import { isRecordMissing, isRecordNotFound } from '../utils/recordNotFound.js'
import { isNameless } from '../utils/unclearAnswer.js'
import { takeTurn, takeTurns } from '../utils/tabTurn.js'
import * as deviceCopy from './deviceCopy.js'
import { noteWrites, resetDeletedHere } from './deletedHere.js'
import { mayWriteHere, needsQueueCheck, queueChecked } from './deletionStore.js'
import { forgetSupportOnDevice, getLimitsState, initLimits, subscribeLimits } from './limitsStore.js'
import { keepList, keepLists, keepRecord, sameData } from '../utils/keepHeld.js'
import { NO_LIMITS, applyLimits, boardReadOnlyWords, boardsFullWords, challengeOwner, isReadOnly, limitsFor, readOnlyWords, roomOf, trackersFullWords } from '../utils/limits.js'
import { emptiedWords, isOurs } from '../utils/accountDeletion.js'
import { accountsHere, readBskyList } from '../services/bskyGraphService.js'
import { EMPTY_GRAPH, blockList, graphOf, graphRecord, graphSettings, heldGraph, onBluesky, withException } from '../utils/bskyGraph.js'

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
//
// Private fields (D-26, P8.3): `entryParts` is the private parts of this
// account's form rows, read from its personal space ({ uri, cid, rkey,
// space, value }, value an app.ethogram.entryPart), and each one is
// joined to its entry in `entriesByTracker` by rkey (utils/fieldPrivacy.js
// #joinEntryParts), so the owner's screens read whole rows. Kept in the
// snapshot on this device only. `partsAt` is when this session last read
// the personal space's parts whole (ms), or null: never from the snapshot,
// so a cold start never takes the snapshot's parts for the whole list (an
// edit then leaves every private value where it was: resplitRow's
// `writable`).
//
// Areas (D-27, P8.4): `folderParts` is the private parts of this account's
// areas, read from its personal space ({ uri, cid, rkey, space, value },
// value an app.ethogram.folderPart: the area's whole order, the trackers
// kept in the personal space included). Kept in the snapshot on this device
// only, and never joined into `folders` (those stay the public records:
// leveling, the first-run gate and the export read them); utils/areas.js
// #areaMembers joins an area's two records when a screen asks
// (areaMembersOf). `folderPartsAt` is when this session read them whole
// (ms), or null: never from the snapshot.
//
// `follows` and `blocks` are this app's own records. Who you follow and block
// here is `graph` (D-36, utils/bskyGraph.js#graphOf), worked out in set() from
// them, the preferences' `bskyGraph` and `bsky`: your Bluesky lists as last
// read, kept on this device under a key of their own. `bskyAt` is when this
// session read them whole (ms), or null; `bskyFailed`, that the last read
// didn't come back. Screens read `graph`, isFollowing, isBlocked and
// blockedDids; only XP, the export and Delete account count the records.
//
// Kept in the personal space (D-50). `checkinSetup` is the public check-in
// setup and `privateCheckins` the one kept there; `checkins`, which screens
// read, is the two joined in set() (utils/privateCheckins.js#joinCheckins),
// each private check-in marked `private`. `settings` is `preferences` with
// `privateSettings` joined over it (utils/privateSettings.js#joinSettings):
// read a setting there, and `preferences` only for what is always public.
// `checkinRecords`, `dashboards` and `widgets` hold the rows of both repos, a
// private one with its `space`, as `trackers` does.
//
// The free limits (D-43, utils/limits.js): set() marks each tracker and custom
// board past them `overLimit`, beside its value and never in it, and says in
// `room` what they are, how many more can be made (a count, or null for no
// limit) and how many trackers are past it: { limits, trackers, boards, past }.
const INITIAL_STATE = { status: 'idle', trackers: [], entriesByTracker: {}, entryParts: [], partsAt: null, folderParts: [], folderPartsAt: null, folders: [], challenges: [], participations: [], follows: [], likes: [], blocks: [], dashboards: [], widgets: [], preferences: null, progress: null, referral: null, profile: null, runningTimer: null, timerConflicts: [], pendingReferrer: null, checkinSetup: null, privateCheckins: null, checkins: null, privateSettings: null, settings: null, checkinRecords: [], levelSaid: null, bsky: null, bskyAt: null, bskyFailed: false, graph: EMPTY_GRAPH, room: NO_LIMITS, loadedAt: null, settledAt: null, error: null, retrying: false, refused: [] }
let state = { ...INITIAL_STATE }
// The 'self' singletons whose value the PDS confirmed (a record, or null for
// absent): by a load this session, or by the one the snapshot was saved after.
// A merge-write rebuilds its record from the value the store holds, so over a
// null that is only "the read failed" or "never read on this device" it would
// replace the record on the PDS with one built from {}. Those writes read the
// record first, or refuse (confirmSingleton).
let known = new Set()
// Check-in occurrences as this device last saw them on the PDS (rkey → value),
// from a load with no local write pending for that rkey, from a drain that
// wrote one, or, until either has, from the snapshot (noteOccurrencesHeld). An occurrence's rkey is deterministic (D-2), so another device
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

function set(patch) {
  state = { ...state, ...patch }
  syncJoined()
  syncGraph()
  syncUnitsViewer()
  setTimeFormatViewer(state.settings?.value?.timeFormat)
  syncLimits()
  listeners.forEach((l) => l())
}
// The check-ins and the settings, each joined from its two records (D-50),
// again only when one of them has changed.
let joinedFrom = []
function syncJoined() {
  const from = [state.checkinSetup, state.privateCheckins, state.preferences, state.privateSettings]
  if (joinedFrom.length && from.every((v, i) => v === joinedFrom[i])) return
  const same = (...at) => joinedFrom.length && at.every((i) => from[i] === joinedFrom[i])
  const checkins = same(0, 1) ? state.checkins : joinCheckins(state.checkinSetup, state.privateCheckins)
  const settings = same(2, 3) ? state.settings : state.privateSettings ? { value: joinSettings(state.preferences?.value, state.privateSettings.value) } : state.preferences
  joinedFrom = from
  state = { ...state, checkins, settings }
}
// Who you follow and block (D-36), worked out again only when something it is
// made of has changed, and a new object only when its answer has: a feed
// reads again on a new `graph`.
let graphFrom = []
function syncGraph() {
  const from = [state.follows, state.blocks, state.preferences?.value?.bskyGraph, state.bsky]
  if (from.every((v, i) => v === graphFrom[i]) && graphFrom.length) return
  graphFrom = from
  const next = graphOf({ follows: state.follows, blocks: state.blocks, settings: graphSettings(state.preferences?.value), held: state.bsky })
  if (next.key !== state.graph.key) state = { ...state, graph: next }
}
// What the free limits leave in use (D-43), worked out again only when what it
// is made of has changed, a grace that has just run out included.
let limitsFrom = []
function syncLimits() {
  const { reading, over } = getLimitsState()
  const limits = did ? limitsFor(reading, Date.now()) : null
  const from = () => [state.trackers, state.dashboards, state.participations, limits, over, did]
  if (limitsFrom.length && from().every((v, i) => v === limitsFrom[i])) return
  const now = { limits, did, over }
  const marked = applyLimits(state, now)
  if (marked.trackers !== state.trackers || marked.dashboards !== state.dashboards) state = { ...state, ...marked }
  const room = roomOf(state, now)
  if (Object.keys(room).some((k) => room[k] !== state.room[k])) state = { ...state, room }
  limitsFrom = from()
}
subscribeLimits(() => did && set({}))
// Who reads the figures, and in which system (D-24, D-25): kept current
// BEFORE listeners run, so every screen re-rendering on a change of the
// Units setting already reads the new system (utils/units.js#setUnitsViewer).
let unitsViewerSig = null
function syncUnitsViewer() {
  const pref = state.preferences?.value?.units
  const sig = `${pref || ''}|${did || ''}`
  if (sig === unitsViewerSig) return
  unitsViewerSig = sig
  setUnitsViewer({ system: systemFromPreference(pref), did: did || null })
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

// ---- this device's copy ----
// What the app paints at launch and all it has offline, called the snapshot
// elsewhere (deviceCopy.js keeps it). It holds the owner's rows as the store
// does (P8.3's precedent): a workout's public route in its entry and a private
// route in its part (D-28, P8.6), each a simplified polyline of at most 7200
// characters; the full track (its points, times, heights and heart rates)
// never reaches the store, so never this. Never strip routes from it to make
// it smaller: an edit made from a cold paint re-puts the row it holds (editRow
// spreads the entry, partFor keeps the part's route), so a stripped route
// would be written away.
//
// Called after set() and before the op is queued. What changed is told by its
// reference (deviceCopy.js#rowsOf), so a slice is never changed in place.
function persist({ loaded } = {}) {
  if (!did) return // signed out: nothing to save, and no key to save it under
  if (!mayWriteHere(did)) return // the account is being deleted, or this tab missed its end
  if (_opening) return // the copy isn't read yet: over it, this would be nothing at all
  persistHere()
  deviceCopy.saveCopy(did, {
    trackers: state.trackers,
    entriesByTracker: state.entriesByTracker,
    entryParts: state.entryParts,
    folderParts: state.folderParts,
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
    checkins: state.checkinSetup,
    privateCheckins: state.privateCheckins,
    privateSettings: state.privateSettings,
    checkinRecords: state.checkinRecords,
    levelSaid: state.levelSaid,
    known: [...known],
  }, { loaded })
}
// Your Bluesky lists, as this device last read them (D-36). Kept apart from
// the copy: they are long, and change only when they are read.
const bskyKey = (d) => `tracker-bsky-graph-${d}`
function readHeldGraph(d) {
  try {
    return heldGraph(JSON.parse(localStorage.getItem(bskyKey(d))))
  } catch {
    return null
  }
}
function persistGraph() {
  if (!did || !mayWriteHere(did)) return
  try {
    if (state.bsky) localStorage.setItem(bskyKey(did), JSON.stringify(state.bsky))
    else localStorage.removeItem(bskyKey(did))
  } catch {}
}
// What nothing but this device knows: which trackers are still to be counted
// again (_recount), and a clock kept on this device alone (isLocalClock). Two tabs
// each save the copy as they see it, so these are kept apart, and a tab writes
// only what it changed over what is there by then.
const hereKey = (d) => `tracker-only-here-${d}`
const NOTHING_HERE = { recount: [], clock: null }
let _here = NOTHING_HERE // as this tab last read or wrote it
/** What is kept for `d`, or null when nothing ever was: then a clock may be in its copy. */
function readHere(d) {
  try {
    const kept = JSON.parse(localStorage.getItem(hereKey(d)))
    return kept && { recount: Array.isArray(kept.recount) ? kept.recount.filter((uri) => typeof uri === 'string') : [], clock: kept.clock?.trackerUri ? kept.clock : null }
  } catch {
    return null
  }
}
function persistHere() {
  const mine = { recount: [..._recount], clock: isLocalClock(state.runningTimer) ? state.runningTimer : null }
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
  if (same(mine, _here)) return
  const kept = readHere(did) || NOTHING_HERE
  const counted = _here.recount.filter((uri) => !_recount.has(uri))
  const next = {
    recount: [...new Set([...kept.recount, ...mine.recount])].filter((uri) => !counted.includes(uri)),
    clock: same(mine.clock, _here.clock) ? kept.clock : mine.clock,
  }
  try {
    localStorage.setItem(hereKey(did), JSON.stringify(next))
    _here = mine
  } catch {} // no room: tried again at the next save
}

// ---- lifecycle ----
export function initTrackers(agentArg, didArg, handleArg) {
  if (!agentArg || !didArg) return
  // Another account in the same tab (sign-out normally reloads first): nothing
  // of the previous one may carry over.
  if (loadedFor && loadedFor !== didArg) resetTrackers()
  agent = agentArg
  did = didArg
  syncUnitsViewer()
  if (handleArg) myHandle = handleArg
  if (loadedFor === did) return
  loadedFor = did
  initCheckinDevice(did)
  initLimits(did)

  const here = readHere(did)
  _here = here || NOTHING_HERE
  for (const uri of _here.recount) _recount.add(uri)
  const bsky = readHeldGraph(did)
  attachConnectivityListeners()
  if (!deviceCopy.inRows()) {
    paintCopy(deviceCopy.readOld(did), { here, bsky })
    begin()
    return
  }
  // Read, with the queue laid over it, and painted in one set(): until then
  // the store is as it was before (`status` 'idle', the app's boot screen),
  // and every load and flush waits (_opening).
  const gen = sessionGen
  const token = beginLoad()
  const opening = deviceCopy
    .openCopy(did)
    .then(({ fields, ops }) => {
      if (gen !== sessionGen || !mayWriteHere(did)) return false
      _opening = null
      const local = localWritesFor(
        token,
        ops.filter((o) => o.queued).map((o) => o.op),
      )
      for (const { op } of ops) if (!local.has(op.key)) local.set(op.key, { op, queued: false })
      paintCopy(fields, { here, bsky, local })
      return true
    })
    .catch(() => {
      if (gen !== sessionGen) return false
      _opening = null
      paintCopy(null, { here, bsky }) // one that can't be painted is none
      return true
    })
    .finally(() => {
      endLoad(token)
      if (_opening === opening) _opening = null
    })
  _opening = opening
  opening.then((painted) => painted && begin())
}

// The copy was saved by a build that knew no private check-ins: until a load
// has looked, that there are none isn't known, and nor is it worth a wait.
let _copyBeforePrivate = false

// The launch's read of the copy while it is out, or null.
let _opening = null

function begin() {
  outbox.countOps(did).then((n) => setSync({ pending: n, online: isOnline() })).catch(() => {})
  resync()
}

// What this device kept of the account goes up: `cached` (null for none, or
// none that could be read: not loaded yet, never an empty account), and over
// it `local`, the writes still queued, as a load lays them over what it read.
// The copy holds them too, but for what was queued in the moment before the
// page closed; a tap on a figure without them would write it without them.
function paintCopy(cached, { here, bsky, local = null }) {
  // Another tab may have stopped the clock the copy still shows.
  let clock = here && (here.clock || isLocalClock(cached?.runningTimer || null)) ? here.clock : cached?.runningTimer || null
  if (!cached?.trackers) {
    set({ ...INITIAL_STATE, status: 'loading', runningTimer: clock, bsky })
    return
  }
  known = new Set(Array.isArray(cached.known) ? cached.known.filter((k) => SINGLETON_LOADERS[k]) : [])
  const slices = {
    trackers: cached.trackers,
    entriesByTracker: cached.entriesByTracker || {},
    // The joined rows above are painted as they were saved; `partsAt`
    // waits for this session's own read of the parts.
    entryParts: Array.isArray(cached.entryParts) ? cached.entryParts : [],
    // An area's private part (D-27), as it was saved; `folderPartsAt`
    // waits for this session's own read.
    folderParts: Array.isArray(cached.folderParts) ? cached.folderParts : [],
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
    checkinSetup: cached.checkins || null,
    privateCheckins: cached.privateCheckins || null,
    privateSettings: cached.privateSettings || null,
    checkinRecords: cached.checkinRecords || [],
  }
  _copyBeforePrivate = !('privateCheckins' in cached)
  if (local?.size) {
    overlayLocalWrites(slices, local)
    joinQueuedParts(slices, local)
    // The last change to a clock, the public one or the private space's.
    const timer = [...local.values()].map(({ op }) => op).filter(isTimerOp).sort((a, b) => (b.ts || 0) - (a.ts || 0))[0]
    if (timer && !isLocalClock(clock)) clock = timer.type === 'put' ? clockFrom(timer.record, timer.space) : null
  }
  set({
    status: 'ready',
    ...slices,
    partsAt: null,
    folderPartsAt: null,
    runningTimer: clock,
    timerConflicts: findSessionConflicts(slices.entriesByTracker),
    levelSaid: Number.isFinite(cached.levelSaid) ? cached.levelSaid : null,
    bsky,
    bskyAt: null,
    bskyFailed: false,
    loadedAt: null,
    settledAt: null,
    error: null,
  })
  if (slices.checkinRecords.length) noteOccurrencesHeld(slices.checkinRecords).catch(() => {})
  // The copy holds what was laid over it before any of it is sent.
  if (local?.size) persist()
}
// The overlay puts a queued row up as its public record alone: joined again
// with its private part, which the copy's list or a queued part op holds.
function joinQueuedParts(slices, local) {
  const moved = new Set([...local.values()].filter(({ op }) => op.collection === C_.entry || op.collection === C_.entryPart).map(({ op }) => op.rkey))
  if (!moved.size || !(slices.entryParts.length || [...local.values()].some(({ op }) => op.collection === C_.entryPart))) return
  const touched = Object.fromEntries(Object.entries(slices.entriesByTracker).filter(([, list]) => list.some((e) => moved.has(e?.rkey))))
  slices.entriesByTracker = { ...slices.entriesByTracker, ...joinEntryParts(touched, slices.entryParts, { did, trackers: slices.trackers }) }
}

/** Is this the account the store is bound to? */
export const trackersAreOf = (didArg) => !!didArg && didArg === did

/**
 * Forget the signed-in account: memory back to empty, no agent, and anything
 * still in flight for it (a load, a drain, a counter burst) drops its result
 * when it lands. `forgetSnapshot: true` also deletes this device's copy of
 * the account (sign-out: it can hold space records, which are not public;
 * deviceCopy.js#copiesGone waits for its rows to go), its check-in times and
 * Later (state/checkinDevice.js; they show a routine) and its challenge notes
 * and reads (state/challengeDevice.js). What state/shareStore.js counts stays:
 * with that gone, signing in again would post milestones to Bluesky a second
 * time. Without `forgetSnapshot`, what the copy still lacks is saved.
 * The outbox is kept, space ops included: its ops are keyed by DID and are the
 * user's unsynced work, so they drain the next time this account signs in.
 */
export function resetTrackers({ forgetSnapshot = false, keepDeviceSubscription = false } = {}) {
  if (!forgetSnapshot) deviceCopy.saveNow()
  if (forgetSnapshot && did) {
    deviceCopy.forgetCopy(did)
    try {
      localStorage.removeItem(hereKey(did))
      localStorage.removeItem(bskyKey(did))
    } catch {}
    sources.forgetNotes(did)
    forgetCheckinDeviceAccount(did, { keepSubscription: keepDeviceSubscription })
    forgetChallengesOnDevice(did)
    forgetSupportOnDevice(did)
  }
  sessionGen++
  _opening = null
  agent = null
  did = null
  syncUnitsViewer()
  myHandle = null
  loadedFor = null
  stopping = null
  if (_flushTimer) clearTimeout(_flushTimer)
  _flushTimer = null
  _flushP = null
  stopRetrying()
  _retryWait = RETRY_MIN_MS
  _signInFirst = false
  _saidUnstored = false
  _copyBeforePrivate = false
  _privateReadAt = 0
  _checkinsGone.clear()
  _leftBehind.clear()
  _counterState.clear()
  _dayRest.clear()
  _syncing.clear()
  _countNext.clear()
  _recount.clear()
  _here = NOTHING_HERE
  _graphRead = null
  _sharing = false
  journal.clear()
  activeLoads.clear()
  _lastSpaceKey = null
  _spacesRead = null
  _spacesMoved = false
  _resyncing = 0
  _lastResyncAt = 0
  known = new Set()
  _occSeen.clear()
  _confirming.clear()
  _spaceTrackerReads = new Map()
  _trackerReads = new Set()
  _spaceFailStreak = new Map()
  _refused.clear()
  _claimed.clear()
  _deletedTrackers.clear()
  _deletedRows.clear()
  resetDeletedHere()
  _partsSwept.clear()
  _folderPartsSwept.clear()
  _strayParts.clear()
  _strayFolderParts.clear()
  _areasDeletedHere.clear()
  _areaPartsTaken.clear()
  _partsDecidedAway.clear()
  _partsDropped.clear()
  _sent.clear()
  _tried.clear()
  _queuedHere.clear()
  _ambiguous.clear()
  _unclear.clear()
  _landedOps.clear()
  _clockSent = null
  _landed.clear()
  _refusedSince.clear()
  _dropped = { id: 0, count: 0, uris: [] }
  retries = 0
  initCheckinDevice(null)
  initLimits(null)
  set({ ...INITIAL_STATE })
  setSync({ pending: 0, syncing: false })
}

/**
 * Delete account (docs/design/account-deletion.md §7), once its flag is
 * stored: a load or drain under way drops its answer, and the request that is
 * out is waited for, a little. Nothing goes on from here (mayWriteHere): the
 * queue and the snapshot stay as they are, so a Stop's reload has them back.
 */
const CLOSE_MS = 10 * 1000
export async function closeForDeletion() {
  const draining = _flushP
  sessionGen++
  if (_flushTimer) clearTimeout(_flushTimer)
  _flushTimer = null
  stopRetrying()
  _sharing = false
  if (draining) await Promise.race([draining.catch(() => {}), new Promise((done) => setTimeout(done, CLOSE_MS))])
}

/**
 * Signing out of another account signed in on this device (not the one
 * loaded): forget its snapshot, its check-in times and its challenge notes and
 * reads, as resetTrackers' forgetSnapshot does for the account you're in. Its outbox stays, keyed by
 * DID, as it does there. `keepDeviceSubscription` as resetTrackers'.
 */
export function forgetAccountOnDevice(didArg, { keepDeviceSubscription = true } = {}) {
  if (!didArg || didArg === did) return
  deviceCopy.forgetCopy(didArg)
  try {
    localStorage.removeItem(hereKey(didArg))
    localStorage.removeItem(bskyKey(didArg))
  } catch {}
  sources.forgetNotes(didArg)
  forgetCheckinDeviceAccount(didArg, { keepSubscription: keepDeviceSubscription })
  forgetChallengesOnDevice(didArg)
  forgetSupportOnDevice(didArg)
}

/**
 * Does this device hold a clock of another account's running only here (a
 * space tracker's)? Signing out of that account forgets it, so the Accounts
 * sheet asks first. It is kept apart from the copy (persistHere), but for one
 * last saved by a build from before that, whose copy is in the old value.
 */
export function deviceClockOf(didArg) {
  if (!didArg) return false
  if (didArg === did) return isLocalClock(state.runningTimer)
  const here = readHere(didArg)
  return isLocalClock(here ? here.clock : deviceCopy.readOld(didArg)?.runningTimer || null)
}

// Back online, a signed-in account flushes and reloads. syncStore flips the
// online flag itself (it listens from load, signed in or out), and its
// listener was added first, so the flag is already true when this runs;
// signed out (no agent) there is nothing to resync.
//
// A page looked at again sends what it still has at once: nothing tried while
// it was in the background (retryLater), and the foreground resync below comes
// at most every 30 seconds.
function attachConnectivityListeners() {
  if (_listenersAttached || typeof window === 'undefined') return
  _listenersAttached = true
  window.addEventListener('online', () => {
    if (agent && did) resync()
  })
  // The copy's last moment of writing: a phone may end the page any time after.
  window.addEventListener('pagehide', () => deviceCopy.saveOnLeaving())
  if (typeof document === 'undefined') return
  document.addEventListener('visibilitychange', () => {
    if (!isOnScreen()) deviceCopy.saveOnLeaving()
    if (isOnScreen() && isOnline() && !_signInFirst && getSync().pending > 0) flush().catch(() => {})
  })
}

// The launch's session check, while it is out on a page drawn without waiting
// for it (oauth-client-backend.js#settled): nothing is sent and no load begins
// before it is answered, so what is tapped meanwhile goes once, as it then
// stands, and the load knows where the host is. Null when none is.
const checkOut = () => agent?.settled?.() || null
const OVER = 'This session has ended'

// Push pending writes, then pull fresh truth (order matters so a refresh can't
// clobber not-yet-synced local changes).
//
// Its load reads the spaces too, whichever are known by the time its public
// reads are in, so while one is out a set of spaces that changes starts no
// load of its own (the subscription by mergeSpaceData): at a launch both used
// to run, and an account with a private space or a group read its whole repo
// twice. `_resyncing` is the newest resync out (0: none): one left hanging
// stops counting at the next.
let _lastResyncAt = 0
let _resyncCount = 0
let _resyncing = 0
async function resync() {
  const launch = !_lastResyncAt // the session was asked about a moment ago
  _lastResyncAt = Date.now()
  const gen = sessionGen
  const mine = (_resyncing = ++_resyncCount)
  const asked = checkOut()
  try {
    await flush()
    const stands = !asked || (await asked)
    if (gen !== sessionGen) return // another account's now, and it has its own
    if (!stands) return loadFailed(OVER) // nothing of it can be read
    await load({ launch })
  } finally {
    if (gen === sessionGen && mine === _resyncing) {
      _resyncing = 0
      readMovedSpaces()
    }
  }
  sendWaitingShares().catch(() => {})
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
  const held = !!options?.held
  useEffect(() => (held ? undefined : startForegroundResync(minIntervalMs != null ? { minIntervalMs } : undefined)), [minIntervalMs, held])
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
const journal = new Map() // op key -> { op, done, stored } (done: writeClock at flush; Infinity while queued. stored: the outbox has taken it)
const activeLoads = new Map() // load token -> mark (writeClock at its start)
let _loadToken = 0

function journalWrite(op, stored = false) {
  journal.set(op.key, { op, done: Infinity, stored })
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
// Another page of this account (a second tab) sends what this one queued too,
// and nothing here is told. One the outbox has let go of is on the PDS, or was
// refused: laid over every load from now on, it would hide whatever was
// written to that record since, and the next tap would write over it. Asked
// before a load's reads begin, so they have seen it. Not one queued over what
// this page has on its way now (_going), which may yet land on top of it
// (newerGoesAgain).
let _going = null // the keys of the ops this page's pass is sending, or sent last
const waiting = () => [...journal.values()].filter((j) => j.stored && j.done === Infinity && !_going?.has(j.op.key))
async function letGoOfSent() {
  const mine = waiting()
  const queued = new Set((await outbox.getOps(did)).map((op) => op.id))
  for (const j of mine) if (j.done === Infinity && !queued.has(j.op.id)) journalFlushed(j.op)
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
// Is `op`, from the outbox, what took the place of the one journaled here?
const replacedHere = (op) => {
  const j = journal.get(op.key)
  return !!j?.stored && j.op.id !== op.id && (j.op.ts || 0) <= (op.ts || 0)
}
// The local writes a load must keep, by op key: `queued` is true while the op
// hasn't reached the PDS. Synchronous on purpose (the outbox read is passed
// in), so load() can take it and set() with no await between.
function localWritesFor(token, queuedOps) {
  const mark = activeLoads.get(token) ?? writeClock
  const out = new Map()
  // One the host has already (_landedOps) is in what the load read, or in the
  // journal: another device may have written over it since.
  for (const op of queuedOps || []) if (!_landedOps.has(op.id)) out.set(op.key, { op, queued: true })
  for (const [key, j] of journal) {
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
  // A row's private part (D-26): a put or delete still queued, or just
  // flushed, survives a load like any record's, so the join after the
  // overlay sees it.
  [C_.entryPart]: 'entryParts',
  // An area's private part (D-27), the same way: every part write stamps
  // updatedAt, so a newer copy from another device wins once this one's op
  // has reached the server.
  [C_.folderPart]: 'folderParts',
}
const SINGLETON_SLICE = {
  [C_.preferences]: 'preferences',
  [C_.progress]: 'progress',
  [C_.referral]: 'referral',
  [C_.profile]: 'profile',
  [C_.checkins]: 'checkinSetup',
}
// The 'self' records of the personal space (D-50).
const PRIVATE_SINGLETON_SLICE = {
  [C_.checkins]: 'privateCheckins',
  [C_.privateSettings]: 'privateSettings',
}
const PRIVATE_COLLECTION = Object.fromEntries(Object.entries(PRIVATE_SINGLETON_SLICE).map(([collection, slice]) => [slice, collection]))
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
    const rec = (prev) => ({ uri, cid: prev?.cid ?? null, rkey: op.rkey, ...(space ? { space } : {}), value: op.record })
    const substrate = SUBSTRATE_OF[op.collection]
    if (substrate) {
      const i = slices.trackers.findIndex(isIt)
      const prev = slices.trackers[i]
      if (put && yields(prev)) continue
      if (i >= 0) slices.trackers.splice(i, 1)
      if (put) slices.trackers.push({ substrate, ...rec(prev) })
      trackersMoved = true
    } else if (op.collection === C_.entry) {
      // A row logged on this device names no space (it has no `uri` yet): it is
      // where its tracker is.
      const isRow = (tracker) => (r) => r?.rkey === op.rkey && (spaceOf(r) || spaceOfUri(tracker) || null) === space
      if (put) {
        const tracker = op.record?.tracker
        if (!tracker) continue
        const list = slices.entriesByTracker[tracker] || []
        const mine = isRow(tracker)
        const prev = list.find(mine)
        if (yields(prev)) continue
        slices.entriesByTracker[tracker] = [...list.filter((e) => !mine(e)), rec(prev)].sort(byEntryTime)
      } else {
        // `entriesByTracker[uri]` is absent for a tracker with no entries.
        for (const [t, list] of Object.entries(slices.entriesByTracker)) {
          const mine = isRow(t)
          if (!list.some(mine)) continue
          const next = list.filter((e) => !mine(e))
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
    } else if (op.rkey === 'self' && (space ? isPersonalSpaceUri(space, did) && PRIVATE_SINGLETON_SLICE[op.collection] : SINGLETON_SLICE[op.collection])) {
      const key = (space ? PRIVATE_SINGLETON_SLICE : SINGLETON_SLICE)[op.collection]
      const prev = slices[key]
      if (put && yields(prev)) continue
      slices[key] = put ? { uri, cid: prev?.cid || null, rkey: 'self', ...(space ? { space } : {}), value: op.record } : null
    }
  }
  if (trackersMoved) slices.trackers.sort(byNewest)
  slices.checkinRecords = joinKept(slices.checkinRecords).sort(svc.byOccurrence)
  slices.dashboards = joinKept(slices.dashboards)
  slices.widgets = joinKept(slices.widgets)
  return slices
}

// Every load() takes a number, and the newest one to land wins: a slow load
// that started earlier can't replace a later one's result with an older read.
let loadSeq = 0
let appliedLoadSeq = 0
// Loads in flight that started from 'error' (`state.retrying` while any is).
let retries = 0

// The public repo is read straight from your host (services/ownRepo.js), which
// goes on answering when the session has ended. So a load that isn't the
// launch's asks about the session beside its reads, and one that was refused
// drops them and keeps what the store holds: an account whose data was
// deleted elsewhere clears this device (useAuth's onDataDeleted), and is never
// taken for one with nothing in it.
export async function load({ launch = false } = {}) {
  if (_opening) await _opening // what the copy holds goes up first
  const asked = checkOut()
  const before = sessionGen
  if (asked && !(await asked)) return void (before === sessionGen && did && loadFailed(OVER))
  if (!agent || !did || !mayWriteHere(did)) return
  // Offline there's nothing to read. A painted snapshot is already 'ready';
  // without one the store stays 'loading' rather than calling an account it
  // has never read empty and 'ready' (the first-run wizard would open over an
  // existing account). The reconnect resync loads it.
  if (!isOnline()) return
  if (waiting().length) {
    await letGoOfSent()
    if (!agent || !did || !mayWriteHere(did)) return
  }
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
  const token = beginLoad()
  const copyAt = deviceCopy.copyStamp(did)
  // Snapshot the running-clock epoch: if the user starts/stops the clock while
  // these reads are in flight, the PDS snapshot below is stale for the clock.
  const timerEpochAtStart = timerEpoch
  const reads = ownReads(agent)
  const stands = launch ? null : reads.sessionStands?.()
  try {
    // A failed read keeps what the store already holds for that collection
    // and marks the load partial (so `loadedAt` doesn't move). The fallbacks
    // are public-repo records only: the space merge below adds the space ones,
    // and keeping them here too would list them twice. A failed entries read
    // fails the whole load and the store keeps everything.
    let partial = false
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
    // With nothing painted yet ('loading': no snapshot), the preferences
    // record goes up the moment its one read lands, long before the rest: an
    // `onboardedAt` there tells the gate first run won't open, so it draws
    // the app's chrome around the loading screen (app/gate.js#bootChrome),
    // and the account's theme applies then too. The load's own set below
    // takes the same read.
    const preferencesRead = svc.loadPreferences(reads, did)
    const checkinsRead = svc.loadCheckins(reads, did)
    if (state.status === 'loading') {
      preferencesRead.then(
        async (p) => {
          if (stands && !(await stands)) return
          if (p && gen === sessionGen && state.status === 'loading') set({ preferences: p })
        },
        () => {},
      )
    }
    let occurrencesRead = false
    const trackersRead = new Set(SPACE_TRACKER_COLLECTIONS)
    const [trackers, entriesByTracker, folders, challenges, participations, follows, likes, blocks, dashboards, widgets, preferences, progress, referral, profile, timerRec, checkins, checkinRecords] = await Promise.all([
      svc.loadAllTrackers(reads, did, {
        onError: (substrate) => {
          partial = true
          trackersRead.delete(C_[substrate])
          return publicOnly(state.trackers).filter((t) => t.substrate === substrate)
        },
      }),
      svc.loadEntriesByTracker(reads, did),
      keep(svc.loadFolders(reads, did), publicOnly(state.folders)),
      keep(svc.loadChallenges(reads, did), publicOnly(state.challenges)),
      keep(svc.loadParticipations(reads, did), publicOnly(state.participations)),
      keep(svc.loadFollows(reads, did), state.follows || []),
      keep(svc.loadLikes(reads, did), state.likes || []),
      keep(svc.loadBlocks(reads, did), state.blocks || []),
      keep(svc.loadDashboards(reads, did), publicOnly(state.dashboards)),
      keep(svc.loadDashboardWidgets(reads, did), publicOnly(state.widgets)),
      // The singleton loaders throw on a failed read (null only when the
      // record is absent), so a blip keeps the record we had instead of
      // erasing it, and the next merge-write can't rebuild it from {}. What
      // "we had" is read when the load lands (`held` below), not now: a
      // confirmSingleton read may fill it in meanwhile.
      keep(preferencesRead, undefined, 'preferences'),
      keep(svc.loadProgress(reads, did), undefined, 'progress'),
      keep(svc.loadReferral(reads, did), undefined, 'referral'),
      keep(svc.loadProfile(reads, did), undefined, 'profile'),
      // undefined: the read failed, so whatever clock we have stands.
      keep(svc.loadRunningTimer(reads, did), undefined),
      keep(checkinsRead, undefined, 'checkinSetup'),
      keep(
        svc.loadCheckinRecords(reads, did, { setup: checkinsRead }).then((list) => {
          occurrencesRead = true
          return list
        }),
        publicOnly(state.checkinRecords),
      ),
    ])
    if (gen !== sessionGen) return
    if (stands && !(await stands)) throw new Error('This session has ended')
    if (gen !== sessionGen) return
    // atproto Spaces: anything the user keeps in a permissioned repo is invisible
    // to the reads above (different namespace, no firehose), so it's loaded
    // separately and merged. The merge is additive and total-failure-tolerant —
    // if the PDS stopped serving spaces, or a group was deleted out from under
    // us, the public-repo load still lands intact.
    const spaceReads = new Map()
    const spacesAt = spaceKey() // the set mergeSpaceData reads
    // `entryParts` starts empty: the parts live only in the personal space,
    // so the merge brings them (or holds the store's, for a failed read).
    // An area's parts (`folderParts`, D-27) the same way.
    // What is the personal space's alone (D-50) comes as `own`: its 'self'
    // records, each undefined when it wasn't read, and whether its occurrences
    // were.
    const { partial: spacePartial, partsRead, folderPartsRead, own = {}, ...merged } = await mergeSpaceData({ trackers, entriesByTracker, folders, challenges, participations, dashboards, widgets, checkinRecords, entryParts: [], folderParts: [] }, spaceReads)
    if (spacePartial) partial = true
    for (const slice of Object.keys(PRIVATE_COLLECTION)) if (own[slice] !== undefined) confirmed.add(slice)
    const queuedOps = await outbox.getOps(did).catch(() => [])
    // Checked after the last await, so nothing local can slip in before set().
    if (gen !== sessionGen || seq < appliedLoadSeq) return
    appliedLoadSeq = seq
    _spacesRead = spacesAt
    const local = localWritesFor(token, queuedOps)
    if (occurrencesRead) noteOccurrencesSeen(checkinRecords, local)
    if (own.occurrencesIn) noteOccurrencesSeen(merged.checkinRecords.filter((r) => spaceOf(r)), local, own.occurrencesIn)
    const held = (slice, v) => (confirmed.has(slice) ? v : state[slice] || null)
    const singletons = { preferences: held('preferences', preferences), progress: held('progress', progress), referral: held('referral', referral), profile: held('profile', profile), checkinSetup: held('checkinSetup', checkins), privateCheckins: own.none ? null : held('privateCheckins', own.privateCheckins), privateSettings: held('privateSettings', own.privateSettings) }
    // A row's part a refusal dropped (unholdDroppedPart) stays out of a load
    // that couldn't read the parts, even one whose reads came back before
    // that decision and still hold it; a part op queued since is laid over.
    if (!partsRead && _partsDropped.size) merged.entryParts = (merged.entryParts || []).filter((p) => !_partsDropped.has(partRkey(p)))
    noteLeftBehind(merged)
    const slices = overlayLocalWrites({ ...merged, follows, likes, blocks, ...singletons, checkinRecords: joinKept(merged.checkinRecords), dashboards: joinKept(merged.dashboards), widgets: joinKept(merged.widgets) }, local)
    // Private fields (D-26): each form row joined with its private part by
    // rkey, AFTER the overlay (it rebuilds a queued row from its public
    // record alone). A part whose entry is gone is never joined and never
    // deleted: it stays in the personal space, held here, read by nothing
    // (it may be another device's Undo or entry write still on its way, and
    // an orphaned part is private and harmless: the cost of never losing a
    // private value). A tracker with no part keeps its rows as they are.
    // A part whose tracker is gone (deleted where the personal space couldn't
    // be reached) is left out, but only of a load that read everything whole,
    // the parts this session and every tracker: a tracker not read is never a
    // tracker gone (architecture rule 9). The next such load that finds it
    // gone too deletes it (stillGone).
    const partsWhole = partsRead && !partial
    const strayParts = partsWhole ? partsOfGoneTrackers(slices.entryParts, [...slices.trackers, ...(merged.trackers || [])]) : []
    const goneParts = partsWhole ? stillGone(_strayParts, strayParts, seq) : []
    if (strayParts.length) slices.entryParts = slices.entryParts.filter((p) => !strayParts.includes(p))
    slices.entriesByTracker = joinEntryParts(slices.entriesByTracker, slices.entryParts, { did, trackers: slices.trackers })
    // An area's part (D-27) whose folder is gone (deleted where the personal
    // space couldn't be reached) is left out and then deleted the same way:
    // only by loads that read the folders and the parts whole.
    const folderPartsWhole = folderPartsRead && !partial
    const strayFolderParts = folderPartsWhole ? partsOfGoneFolders(slices.folderParts, [...slices.folders, ...(merged.folders || [])], { did }).filter((p) => !_areasDeletedHere.has(partRkey(p))) : []
    const goneFolderParts = folderPartsWhole ? stillGone(_strayFolderParts, strayFolderParts, seq) : []
    if (strayFolderParts.length) slices.folderParts = slices.folderParts.filter((p) => !strayFolderParts.includes(p))
    const personal = privatePartSpace()
    const clock = resolveClock(
      [
        { space: null, read: timerRec, local: local.get(outbox.opKey(did, C_.timer, 'self')) },
        ...(personal ? [{ space: personal, read: own.timer, local: local.get(outbox.opKey(did, C_.timer, 'self', personal)) }] : []),
      ],
      timerEpochAtStart,
      slices.entriesByTracker,
    )
    if (own.none) known.delete('privateCheckins')
    for (const k of confirmed) known.add(k)
    if (own.privateSettings !== undefined && own.privateCheckins !== undefined) {
      _privateReadAt = Date.now()
      _copyBeforePrivate = false
    }
    _trackerReads = trackersRead
    _spaceTrackerReads = spaceReads
    _dayRest.clear()
    if (partsRead) for (const k of [..._partsDecidedAway]) if (k.startsWith(C_.entryPart + '::')) _partsDecidedAway.delete(k)
    if (partsRead) _partsDropped.clear()
    if (folderPartsRead) for (const k of [..._partsDecidedAway]) if (k.startsWith(C_.folderPart + '::')) _partsDecidedAway.delete(k)
    if (folderPartsRead) _areaPartsTaken.clear()
    // Last, over the local writes and the joined parts: what says the same as
    // what is held stays the held one, so a load that brings nothing new
    // changes nothing a screen or the snapshot is made from. That it came
    // back is in the stamps.
    for (const [slice, brought] of Object.entries(slices)) {
      const keep = slice === 'entriesByTracker' ? keepLists : Array.isArray(brought) ? keepList : keepRecord
      slices[slice] = keep(state[slice], brought)
    }
    const running = sameData(state.runningTimer, clock.running) ? state.runningTimer : clock.running
    const conflicts = findSessionConflicts(slices.entriesByTracker)
    const timerConflicts = sameData(state.timerConflicts, conflicts) ? state.timerConflicts : conflicts
    set({ status: 'ready', ...slices, runningTimer: running, timerConflicts, partsAt: partsRead ? Date.now() : state.partsAt, folderPartsAt: folderPartsRead ? Date.now() : state.folderPartsAt, loadedAt: partial ? state.loadedAt : Date.now(), settledAt: Date.now(), error: null })
    persist({ loaded: copyAt })
    if (goneParts.length) deleteParts(goneParts).catch(() => {})
    if (goneFolderParts.length) deleteFolderParts(goneFolderParts).catch(() => {})
    settleClock(clock)
    // If we arrived through someone's invite link, resolve who invited us so the
    // UI can OFFER to accept the referral — but don't write anything yet. The
    // record is only created when the user explicitly accepts (onboarding or the
    // Settings referral card). No auto-attribution.
    resolvePendingReferrer().catch(() => {})
    // Then, in the background, sync every connected tracker forward: read its
    // source collection, unless nothing in it has changed since, and materialize
    // real …entry records for any days since it was connected that we don't
    // already have (fills gaps from time away). Writes
    // go through the offline-first outbox; failures just wait for the next resync.
    syncAllConnections(slices.trackers).catch(() => {})
    syncBskyGraph().catch(() => {})
    tidyPrivate().catch(() => {})
  } catch (e) {
    if (gen !== sessionGen) return
    loadFailed(e.message)
  } finally {
    endLoad(token)
    if (retry && gen === sessionGen) {
      retries = Math.max(0, retries - 1)
      if (!retries && state.retrying) set({ retrying: false })
    }
  }
}

// A load came back with nothing: what is on screen stays.
function loadFailed(error) {
  set(state.status === 'ready' ? { settledAt: Date.now() } : { status: 'error', error, settledAt: Date.now() })
}

// The running clock after a load. The PDS singleton is the source of truth
// across devices, BUT an in-flight load can resolve while a just-started (or
// just-stopped) clock's write is still sitting in the outbox — the PDS read is
// then stale and would wrongly stop a running clock (or resurrect a stopped
// one). The outbox is the local source of truth, so a not-yet-flushed op wins:
// a pending put keeps/rebuilds the clock, a pending delete clears it, and we
// fall back to the PDS record only when nothing is queued for this device.
//
// The clock of a tracker kept in the personal space has a singleton of its own
// there (D-50), and one on any other space tracker lives only on this device
// (putRunningTimer). So there can be two clocks for one account, or three: the
// latest start wins, and each earlier one stops where the next began, which is
// what startClock does on one device. `handoffs` are the sessions to commit
// and `drops` the clocks whose records go; settleClock does both once the load
// has landed.
//
// A clock whose session is among the `rows` has been stopped: its start's
// answer was lost, and sending it again put it back after another device's
// stop. It goes, here and on the host.
const clockFrom = (v, space = null) => (v?.tracker ? { trackerUri: v.tracker, startedAt: v.startedAt, category: v.category || null, note: v.note || null, ...(space ? { space } : {}) } : null)
const sameClock = (a, b) => a?.trackerUri === b?.trackerUri && a?.startedAt === b?.startedAt
const isLogged = (rows, running) => (rows || []).some((e) => e.value?.startedAt === running.startedAt)
/** `hosts`: the public singleton's read first, then the personal space's: `{ space, read, local }`. */
function resolveClock(hosts, epochAtStart, rows) {
  // The clock changed locally mid-load, or the read failed: keep whatever the
  // local mutators have set (their outbox writes are authoritative).
  if (timerEpoch !== epochAtStart || hosts[0].read === undefined) return { running: state.runningTimer }
  const now = state.runningTimer
  const drops = []
  // This device's own clock, and one of the space's that wasn't read.
  const unread = !!now?.space && !hosts.some((h) => h.space === now.space && h.read !== undefined)
  const clocks = isLocalClock(now) || unread ? [now] : []
  for (const host of hosts) {
    const { clock, drop } = clockOn(host, rows)
    if (drop) drops.push(drop)
    if (clock && !clocks.some((c) => sameClock(c, clock))) clocks.push(clock)
  }
  clocks.sort((a, b) => Date.parse(a.startedAt) - Date.parse(b.startedAt))
  const running = clocks.pop() || null
  const handoffs = clocks.map((c, i) => ({ running: c, endedAt: (clocks[i + 1] || running).startedAt }))
  return { running, handoffs, drops: [...drops, ...clocks.filter((c) => !isLocalClock(c))] }
}
// The clock one record says is running, or null, and the one to be taken out
// of it. This device's write wins over the read while it's queued, and also
// once it reached the PDS after this load began (the read may predate it),
// unless the read shows a clock started after it: another device's, newer.
function clockOn({ space, read: rec, local: mine }, rows) {
  const read = clockFrom(rec?.value, space)
  const op = mine?.op || null
  const opClock = op?.type === 'put' ? clockFrom(op.record, space) : null
  const opAt = opClock ? Date.parse(opClock.startedAt) : op?.ts || 0
  const local = op && (mine.queued || !read || sameClock(read, opClock) || !(Date.parse(read.startedAt) > opAt)) ? op : null
  const latest = local ? opClock : read
  const stopped = !!latest && isLogged(rows[latest.trackerUri], latest)
  // A public singleton naming a space tracker was written before space clocks
  // went device-local, and it publishes the space's URI: the clock moves to
  // this device and the public copy goes.
  return { clock: stopped ? null : latest, drop: stopped || (!local && isLocalClock(latest)) ? latest : null }
}
async function settleClock({ handoffs = [], drops = [] } = {}) {
  const [gen, epoch] = [sessionGen, timerEpoch]
  const trackers = []
  for (const { running } of handoffs) {
    try {
      trackers.push(await clockTracker(running))
    } catch {
      return // the clocks are as they were: the next load finds them again
    }
    if (gen !== sessionGen || epoch !== timerEpoch) return
  }
  handoffs.forEach((h, i) => endUnlessLogged(trackers[i], h.running, h.endedAt).catch(() => {}))
  for (const drop of drops) enqueueTimer(null, drop).catch(() => {})
}
// The tracker a clock runs on. One this device hasn't read (made on another
// since its last load) is read off the host, so that the clock's time isn't
// lost with it. null when it's gone, or not a public one of this account's.
// Throws when that can't be told yet.
async function clockTracker(running) {
  const held = currentTracker(running.trackerUri)
  if (held) return held
  if (running.space && !clockOrphaned(running)) throw new Error('Its space hasn’t been read')
  const [, repo, collection, rkey] = AT_URI_RE.exec(running.trackerUri) || []
  if (repo !== did || collection !== C_.time) return null
  const reads = ownReads(agent)
  try {
    const { data } = await reads.com.atproto.repo.getRecord({ repo, collection, rkey })
    if (!data?.value) throw new Error('the answer had no record in it')
    return { uri: running.trackerUri, cid: data.cid || null, rkey, substrate: 'time', value: data.value }
  } catch (e) {
    const list = async () => ({ records: await svc.loadTrackersOfKind(reads, did, 'time') })
    if (await isRecordMissing(e, rkey, list)) return null
    if (retryable(e)) throw e
    return null
  }
}
// End a clock another one replaced, as a session on `tracker` ending at
// `endedAt`. Nothing for a tracker that's gone or archived, or under a second;
// nor when its session is there already: it was stopped since, or this comes
// round again.
async function endUnlessLogged(tracker, running, endedAt) {
  if (!tracker || tracker.value?.archivedAt) return
  if (isLogged(state.entriesByTracker[tracker.uri], running)) return
  if (!(Date.parse(endedAt) - Date.parse(running.startedAt) >= 1000)) return
  await addTimeEntry(tracker, { startedAt: running.startedAt, endedAt, category: running.category, note: running.note, wasRunning: true })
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
// The space probe runs in parallel with the first tracker load, which may
// land before we know which spaces exist. Re-run it whenever the set changes,
// which also covers creating a private space or joining a group mid-session,
// without every one of those call sites remembering to refresh. A resync that
// is out covers the change itself when its merge comes after it; when it came
// before, the load is run again as the resync ends (readMovedSpaces).
const spaceKey = () => `${getSpaceState().supported}:${allSpaceUris().join('|')}`
let _lastSpaceKey = null
// The set the last applied load read (null: none has landed this session),
// and whether it has changed while a resync was out.
let _spacesRead = null
let _spacesMoved = false
// Per space, the tracker collections the last applied load read successfully
// (space URI -> Set of NSIDs), so a missing space tracker can be told apart
// from one whose space, or whose collection, just didn't read (stopClock).
let _spaceTrackerReads = new Map()
// The same for the public repo's.
let _trackerReads = new Set()
// Per space, how many loads in a row failed to read one of its collections.
// After SPACE_FAIL_LIMIT of them the load is accepted for that space: it no
// longer marks the load partial, so `loadedAt` moves (the first-run gate and
// a cold launch with no snapshot need it), and it no longer holds the store's
// old records for the failed collections, so a space that went away for good
// (a host that dropped spaces, a group still listed after it was deleted)
// cannot hold stale records forever; the entries of a tracker that did read
// (or is held) are kept all the same. Any load that reads the space whole
// resets its count. A failed read still never counts as an absence for the
// running clock (`_spaceTrackerReads` only names collections that read).
const SPACE_FAIL_LIMIT = 3
let _spaceFailStreak = new Map()
subscribeSpaces(() => {
  if (!agent || !did) return
  if (getSpaceState().status === 'checking') return
  const key = spaceKey()
  if (key === _lastSpaceKey) return
  const first = _lastSpaceKey === null
  _lastSpaceKey = key
  // Nothing to fold in on the first settle if there are no spaces: the load
  // already running covers it.
  if (first && !allSpaceUris().length) return
  // The launch's own resync starts once its copy is up (_opening).
  if (_resyncing || _opening) _spacesMoved = true
  else load()
})
// As a resync ends: the spaces changed while it was out, and what is on
// screen was read with the set from before, or nothing was read at all (the
// launch's load failed; this is then its second try).
function readMovedSpaces() {
  const moved = _spacesMoved
  _spacesMoved = false
  if (moved && _spacesRead !== spaceKey()) load()
}

// `read` collects, per space, the tracker collections this load read (for
// stopClock). A collection whose read failed keeps the records the store
// already holds for it in that space, and a failed tracker or folder read
// marks the result `partial` (the first-run gate must not see an account
// whose space trackers didn't read as empty), until the space has failed
// SPACE_FAIL_LIMIT loads in a row (see `_spaceFailStreak`).
//
// The personal space also holds the private parts of public form rows (D-26):
// `entryParts` gathers them, a failed part read keeping the store's (it never
// marks the load partial, as for entries), and `partsRead` says the personal
// space's part read came back whole, so load() can stamp `partsAt`.
//
// And the private parts of areas (D-27): `folderParts` the same way, with
// `folderPartsRead`. Where spaces are known not to work here, the store keeps
// the parts it holds (an area can then say its private trackers aren't
// available here, and an edit there never touches its part); where they work
// but there is no personal space, no part can exist, so the parts read as
// none, read whole.
const SPACE_TRACKER_COLLECTIONS = svc.TRACKER_SUBSTRATES.map((s) => svc.TRACKER_COLLECTIONS[s])
// What the store holds of a list in any space (the held records of a failed read).
const heldInSpaces = (list) => (list || []).filter((r) => spaceOf(r))
/** The collections the store holds records of in a space. */
function heldCollections(space) {
  const here = (r) => spaceOf(r) === space
  const held = new Set(state.trackers.filter(here).map((t) => C_[t.substrate]))
  for (const [collection, slice] of Object.entries(LIST_SLICE)) if ((state[slice] || []).some(here)) held.add(collection)
  if (Object.entries(state.entriesByTracker).some(([uri, entries]) => entries.length && spaceOfUri(uri) === space)) held.add(C_.entry)
  for (const [collection, slice] of Object.entries(PRIVATE_SINGLETON_SLICE)) if (here(state[slice])) held.add(collection)
  if (state.runningTimer?.space === space) held.add(C_.timer)
  return held
}

async function mergeSpaceData(base, read = null) {
  const spaceState = getSpaceState()
  // Not known yet whether spaces work (the probe is still out, or got no
  // answer): keep the space records the store already holds. Dropping them
  // would empty every space tracker from the screen and the snapshot until
  // the probe settles and reloads.
  const unknown = spaceState.status === 'idle' || spaceState.status === 'checking' || (!spaceState.supported && spaceState.reason == null)
  if (unknown) return withHeldSpaceRecords(base)
  const heldFolderParts = () => [...(base.folderParts || []), ...heldInSpaces(state.folderParts)]
  // Known not to work here: what is kept there isn't shown (`none`), but for
  // the settings, which go on as this device last had them.
  if (!spaceState.supported) return { ...base, folderParts: heldFolderParts(), own: { none: true } }
  const uris = allSpaceUris()
  // Spaces work and none of them is this account's personal space: no area
  // part can exist, unless the listing failed (then it proves nothing, and
  // the parts held stay).
  const noPersonal = !uris.some((u) => isPersonalSpaceUri(u, did))
  const nothingOwn = { privateCheckins: null, privateSettings: null, timer: null }
  const heldOwn = () => ({
    dashboards: [...base.dashboards, ...heldInSpaces(state.dashboards)],
    widgets: [...base.widgets, ...heldInSpaces(state.widgets)],
    checkinRecords: [...base.checkinRecords, ...heldInSpaces(state.checkinRecords)],
  })
  if (!uris.length) return spaceState.error ? { ...base, ...heldOwn(), folderParts: heldFolderParts() } : { ...base, folderPartsRead: true, own: nothingOwn }

  let bundles = []
  try {
    bundles = await Promise.all(uris.map((uri) => spaceSvc.loadSpaceBundle(agent, did, uri, { held: heldCollections(uri) })))
    _spaceFailStreak.delete('*')
  } catch {
    const streak = (_spaceFailStreak.get('*') || 0) + 1
    _spaceFailStreak.set('*', streak)
    if (streak >= SPACE_FAIL_LIMIT) return { ...base, ...heldOwn(), folderParts: heldFolderParts(), partial: false }
    return { ...withHeldSpaceRecords(base), partial: true }
  }

  const trackers = [...base.trackers]
  const folders = [...base.folders]
  const challenges = [...base.challenges]
  const participations = [...base.participations]
  const entriesByTracker = { ...base.entriesByTracker }
  const entryParts = [...(base.entryParts || [])]
  const folderParts = [...(base.folderParts || [])]
  const dashboards = [...(base.dashboards || [])]
  const widgets = [...(base.widgets || [])]
  const checkinRecords = [...(base.checkinRecords || [])]
  let own = {}
  const C = svc.TRACKER_COLLECTIONS
  let partial = false
  let partsRead = false
  let folderPartsRead = false
  for (const b of bundles) {
    const failed = new Set(b.failed || [])
    // The private parts' reads (D-26, and an area's, D-27) stand apart from
    // the space's streak: a part read that keeps failing (a declaration not
    // yet republished, a grant from before the collection) must never turn a
    // one-off tracker, entry or folder failure into an accepted absence
    // (architecture rule 9). A failed part read holds the parts the store has
    // until one succeeds; it never marks the load partial and never stamps
    // `partsAt` (or `folderPartsAt`).
    // So do those of what only the personal space keeps (D-50).
    const partCols = [C.entryPart, C.folderPart, ...spaceSvc.OWN_COLLECTIONS].filter((c) => failed.has(c))
    const counted = failed.size - partCols.length
    const streak = counted ? (_spaceFailStreak.get(b.space) || 0) + 1 : 0
    if (streak) _spaceFailStreak.set(b.space, streak)
    else _spaceFailStreak.delete(b.space)
    // Failing for SPACE_FAIL_LIMIT loads in a row: take the space as it read.
    const accepted = streak >= SPACE_FAIL_LIMIT
    const holding = accepted ? new Set(partCols) : failed
    // What the store holds in this space for a collection whose read failed.
    const held = (list, collectionOf) => (list || []).filter((r) => spaceOf(r) === b.space && holding.has(collectionOf(r)))
    read?.set(b.space, new Set(SPACE_TRACKER_COLLECTIONS.filter((c) => !failed.has(c))))
    if (!accepted && (failed.has(C.folder) || SPACE_TRACKER_COLLECTIONS.some((c) => failed.has(c)))) partial = true
    trackers.push(...b.trackers, ...held(state.trackers, (t) => C[t.substrate]))
    folders.push(...b.folders, ...held(state.folders, () => C.folder))
    challenges.push(...b.challenges, ...held(state.challenges, () => C.challenge))
    participations.push(...b.participations, ...held(state.participations, () => C.challengeParticipant))
    entryParts.push(...(b.parts || []), ...held(state.entryParts, () => C.entryPart))
    if (!failed.has(C.entryPart) && isPersonalSpaceUri(b.space, did)) partsRead = true
    folderParts.push(...(b.folderParts || []), ...held(state.folderParts, () => C.folderPart))
    if (!failed.has(C.folderPart) && isPersonalSpaceUri(b.space, did)) folderPartsRead = true
    if (isPersonalSpaceUri(b.space, did)) {
      const rows = (c) => b.own?.[c] || []
      dashboards.push(...rows(C.dashboard), ...held(state.dashboards, () => C.dashboard))
      widgets.push(...rows(C.dashboardWidget), ...held(state.widgets, () => C.dashboardWidget))
      checkinRecords.push(...rows(C.checkin), ...held(state.checkinRecords, () => C.checkin))
      const self = (c) => (failed.has(c) ? undefined : rows(c).find((x) => x.rkey === 'self' && x.value) || null)
      own = { privateCheckins: self(C.checkins), privateSettings: self(C.privateSettings), timer: self(C.timer), occurrencesIn: failed.has(C.checkin) ? null : b.space }
    }
    // Entries that didn't read stay while their tracker is there, however
    // often that happens: shown without them, the next tap would count from 0
    // and be written over the day.
    if (failed.has(C.entry)) {
      const here = accepted ? new Set(trackers.map((t) => t.uri)) : null
      for (const [uri, entries] of Object.entries(state.entriesByTracker)) {
        if (spaceOfUri(uri) === b.space && (!here || here.has(uri))) entriesByTracker[uri] = entries
      }
    }
    for (const [uri, entries] of Object.entries(b.entriesByTracker)) {
      entriesByTracker[uri] = entries
    }
  }
  // Same ordering rule as loadAllTrackers, applied to the union.
  trackers.sort(byNewest)
  if (noPersonal) {
    if (spaceState.error) {
      folderParts.push(...heldInSpaces(state.folderParts))
      dashboards.push(...heldInSpaces(state.dashboards))
      widgets.push(...heldInSpaces(state.widgets))
      checkinRecords.push(...heldInSpaces(state.checkinRecords))
    } else {
      folderPartsRead = true
      own = nothingOwn
    }
  }
  dashboards.sort(byNewest)
  widgets.sort(byNewest)
  return { trackers, entriesByTracker, folders, challenges, participations, entryParts, folderParts, dashboards, widgets, checkinRecords, own, partial, partsRead, folderPartsRead }
}

// A public-repo load plus the space records already in the store.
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
    entryParts: [...(base.entryParts || []), ...held(state.entryParts)],
    folderParts: [...(base.folderParts || []), ...held(state.folderParts)],
    dashboards: [...(base.dashboards || []), ...held(state.dashboards)],
    widgets: [...(base.widgets || []), ...held(state.widgets)],
    checkinRecords: [...(base.checkinRecords || []), ...held(state.checkinRecords)],
  }
}

// A load reads the parts a little after the trackers and folders they name, so
// one whose tracker isn't there may have been made with it, on another device,
// in between. It is deleted only when a load begun after one that found it so
// finds it so again. `seen`: a part's rkey -> the newest load begun by the
// time it was first found.
const _strayParts = new Map()
const _strayFolderParts = new Map()
function stillGone(seen, found, seq) {
  const was = new Map(seen)
  seen.clear()
  for (const p of found) seen.set(partRkey(p), was.get(partRkey(p)) ?? loadSeq)
  return found.filter((p) => seq > seen.get(partRkey(p)))
}
// The parts (D-26) whose tracker this account no longer has: well-formed
// parts of its own, in its personal space, naming one of its own forms that
// `trackers` (a whole load's, the outbox's writes over it) doesn't hold. A
// part of a tracker that exists but whose entry is gone is not one of them:
// that entry may still be on its way from another device's outbox, or come
// back with an Undo there, so it is kept, never joined and never deleted.
function partsOfGoneTrackers(parts, trackers) {
  if (!did || !Array.isArray(parts) || !parts.length) return []
  const have = new Set((trackers || []).map((t) => t?.uri).filter(Boolean))
  return parts.filter((p) => {
    if (!isPartRow(p, { did }) || !isPersonalSpaceUri(spaceOf(p), did)) return false
    const t = p.value.tracker
    const rkey = rkeyOfUri(t)
    return !!rkey && t === svc.buildAtUri(did, C_.dataset, rkey) && !have.has(t)
  })
}
// Delete parts of gone trackers through the outbox, one bulk write per
// space, each part once a session (a delete the host turns down is dropped
// quietly, and asking again on every load would only ask again).
const _partsSwept = new Set()
async function deleteParts(parts) {
  const bySpace = new Map()
  for (const p of parts) {
    const sp = spaceOf(p)
    const rkey = partRkey(p)
    if (!rkey || !isPersonalSpaceUri(sp, did)) continue
    const key = outbox.opKey(did, C_.entryPart, rkey, sp)
    if (_partsSwept.has(key)) continue
    _partsSwept.add(key)
    if (!bySpace.has(sp)) bySpace.set(sp, [])
    bySpace.get(sp).push(rkey)
  }
  for (const [sp, rkeys] of bySpace) await enqueueDeletes(C_.entryPart, rkeys, sp)
}
// Delete the parts of areas whose folder is gone (D-27, utils/areas.js
// #partsOfGoneFolders after a whole load), each in its own space through the
// outbox, each once a session, as deleteParts does for rows. Never
// deleteParts, partRowFor or partRecordUri: those are a row's part's.
const _folderPartsSwept = new Set()
const _areasDeletedHere = new Set() // rkeys of areas deleted in this session (their Undo may still come)
// The parts this device deleted with an area's last private member, by the
// area's rkey (writeArea). One known to be gone needs no read before it is
// written again (areaGateFor), so an Undo before the parts are read isn't
// refused. Forgotten once a load reads the parts, or a refused folder write
// leaves the host's in doubt.
const _areaPartsTaken = new Map()
async function deleteFolderParts(parts) {
  for (const p of parts) {
    const sp = spaceOf(p)
    const rkey = partRkey(p)
    if (!rkey || !isPersonalSpaceUri(sp, did)) continue
    const key = outbox.opKey(did, C_.folderPart, rkey, sp)
    if (_folderPartsSwept.has(key)) continue
    _folderPartsSwept.add(key)
    await enqueueDelete(C_.folderPart, rkey, sp)
  }
}

export const refresh = resync

// ---- auto-tracking sync (materialize connected sources into real entries) ----
//
// A connected tracker's datapoints are REAL app.ethogram.entry records so
// they persist and flow to the AppView/firehose like manual logs. We reconcile
// rather than blindly rewrite: read the source collection, derive one value per
// day, and enqueue only the diffs (new/changed days as puts, vanished days as
// deletes). Deterministic per-day rkeys make it idempotent; only entries we own
// (value.auto === true) are ever overwritten or removed — manual logs are safe.
//
// The source is read newest first and at most so far (listForeignRecords). A
// read that stopped at that cap proves nothing about the day it stopped in
// (reachedDay) or the days before: what was counted there stays as it is, and
// no other day is taken away either.

// Trackers with an in-flight sync (de-dupe): URI -> when the read it counts from
// began (0 for a save's count, made over an older read).
const _syncing = new Map()
// A count asked for with its records (syncLibraryCount) while a sync of the
// same tracker was reading: that sync may have begun before a book was saved,
// so the count is made when it ends, from the newest records given. One from a
// read begun before that sync's is not: what the sync reads is newer.
const _countNext = new Map() // tracker URI -> { conn, history, records, capped, was, began, saved }
// Tracker URIs told to count another way, not counted again yet. Kept on the
// device (persistHere): the next page counts them when this one goes before
// it could.
const _recount = new Set()
const sameConnection = (a, b) => connectionDefinition(a) === connectionDefinition(b) && a?.connectedAt === b?.connectedAt

// history=false → forward window from connection.connectedAt (default open sync).
// history=true  → whole collection (the opt-in "Backfill history" button); days
//                 before connectedAt are tagged backfill:true so feeds can hide them.
// `records` (with `capped`, and `began`, when its read did): the source's
// record values when the caller has just read the whole collection (a Books,
// Films or Coffee page, D-31), so it isn't read twice.
// `was`: those records as they were before a save here changed them. They may
// have been read hours ago, and a load have counted since what the other app
// added, so only the days the save changed are counted, and of those only the
// ones that still count what `was` makes of them. The rest is for the read that
// follows a save.
// `from` (a local day, with history): an import of part of the past, the days
// from that one on (first run's suggestions, D-45). Days before it are neither
// brought in nor taken away, and the connection isn't stamped `backfilledAt`,
// so the rest can still be brought in from the tracker's settings.
export async function syncConnectedTracker(tracker, { history = false, from = null, records: given = null, capped: givenCapped = false, was = null, began = Date.now() } = {}) {
  const cur = agent && did ? toCount(tracker) : null
  if (!cur) return { ok: false }
  if (_syncing.has(cur.uri)) {
    const next = _countNext.get(cur.uri)
    if (Array.isArray(given) && (was || began >= _syncing.get(cur.uri))) {
      // Over a count already waiting, a save's has that one's changes to make
      // too: an earlier save's (its `was`), and a page's read, under this one's
      // records, whose time it keeps (a save alone is never a read). `saved`:
      // when what it wrote was on the host.
      _countNext.set(cur.uri, { conn: cur.value.connection, history, records: given, capped: givenCapped, was: was && (next?.was || was), began: was ? (next?.began ?? -Infinity) : began, saved: was ? Date.now() : null })
    }
    return { ok: false }
  }
  _syncing.set(cur.uri, was ? 0 : began)
  try {
    const read = Array.isArray(given) ? { records: given, capped: !!givenCapped } : await readFor(agent, did, [cur], { history, from })
    return await countIn(cur, toWrite(cur, read, { history, from, was }))
  } catch {
    return { ok: false } // transient — next resync retries
  } finally {
    syncOver(cur)
  }
}

// The source `trackers` count, read for them. Records that name the account
// (D-69) are read only as far back as the days wanted, where that is enough to
// tell them; and an index that knows of none at all isn't believed over days
// already counted from it: it has lost its place, and following it would take
// every one of them away.
async function readFor(via, who, trackers, { history = false, from = null } = {}) {
  const conn = trackers[0].value.connection
  if (!isLinked(conn)) return connSvc.readSource(via, who, conn)
  const days = trackers.map((t) => firstDayWanted(t, { history, from }))
  const since = days.every(Boolean) && trackers.every((t) => stopsAtADay(t.value.connection)) ? [...days].sort()[0] : null
  const read = await connSvc.readSource(via, who, conn, { since })
  const counted = (t, i) => (state.entriesByTracker[t.uri] || []).some((e) => e.value?.auto && (!days[i] || e.value.date >= days[i]))
  if (read.empty && trackers.some(counted)) throw new Error('The index lists nothing, and something was counted from it')
  return read
}

// The first local day a count writes: the day it was connected, a part
// import's, or null for the whole past.
const isDay = (x) => typeof x === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(x)
const connectedDayOf = (tracker) => localDateOf(tracker.value.connection.connectedAt) || svc.todayLocalDate()
const firstDayWanted = (tracker, { history, from }) => (!history ? connectedDayOf(tracker) : isDay(from) ? from : null)

// The tracker as it is now, where its source is to be counted; null where it isn't.
function toCount(tracker) {
  const cur = currentTracker(tracker.uri) || tracker
  // Connections are Number-only (List/Dataset are TID-many-per-day; a day-rkey
  // reconcile would corrupt them). Belt-and-suspenders — create/settings gate the
  // ConnectionForm on isConnectable, so a non-Number tracker never reaches here.
  if (!isConnectable(cur)) return null
  // One that is archived, or past the free limit, waits: its days are counted
  // once it is back.
  if (!cur.value?.connection?.collection || isReadOnly(cur)) return null
  return cur
}

// A tracker's sync is over, and what was turned away while it was out runs now:
// the count from records given meanwhile, of what the tracker still counts:
// whole where their read is no older than this one's, else (a source's own
// read may have begun after it was given, syncSource) only the days a save
// changed, and not those of one that read has already: a day another app added
// to meanwhile would pass for one still to count, and be counted twice. Or the
// sync asked for because what the tracker counts was changed.
function syncOver(cur) {
  const began = _syncing.get(cur.uri)
  const next = _countNext.get(cur.uri)
  _syncing.delete(cur.uri)
  _countNext.delete(cur.uri)
  const live = currentTracker(cur.uri)?.value?.connection
  const whole = next?.began >= began
  const saves = next?.was && next.saved >= began
  if (next && sameConnection(live, next.conn) && (whole || saves)) syncConnectedTracker(cur, whole ? { ...next, was: null } : next).catch(() => {})
  else if (live?.collection && !sameConnection(live, cur.value.connection)) syncConnectedTracker(cur).catch(() => {})
}

// What a read of its source (`{ records, capped }`) wants of the days a
// tracker holds: a function that says so of the days held when it is called,
// or null when this read is no use any more. Asked again after each wait, so
// that what is queued is told from the days held at that moment.
function toWrite(cur, { records, capped }, { history = false, from = null, was = null } = {}) {
  const conn = cur.value.connection
  const connectedDate = connectedDayOf(cur)
  const since = firstDayWanted(cur, { history, from })
  const partFrom = history ? since : null
  const edge = capped ? reachedDay(records, conn) : null
  const byDate = (rows) => new Map(deriveEntries(rows, conn, cur.value.scale || 0, { since }).map((e) => [e.value.date, e.value.value]))
  const derivedByDate = byDate(records)
  const wasByDate = was ? byDate(was) : null

  return () => {
    // The tracker may have been deleted while we were reading the source — its
    // entry deletes are already queued, and writing now would resurrect orphaned
    // entries (our puts share the deterministic rkeys of the queued deletes).
    const now = currentTracker(cur.uri)
    if (!now || isReadOnly(now)) return null
    // Told to count something else meanwhile: what was read is the old count.
    // Disconnected, the days it read are kept and none is taken away.
    const live = now.value?.connection
    if (live?.collection && !sameConnection(live, conn)) return null
    const recount = _recount.has(cur.uri)

    // Existing entries for this tracker, split into manual (never touched) + auto.
    const existing = state.entriesByTracker[cur.uri] || []
    const manual = existing.filter((e) => !e.value?.auto)
    const manualDates = new Set(manual.map((e) => e.value?.date))
    const autoByDate = new Map(existing.filter((e) => e.value?.auto).map((e) => [e.value.date, e]))

    // A value first seen before what a capped read reached looks new on the
    // next day it comes up: up to the last day counted, the count made when
    // the read still reached further is the right one.
    const last = capped && conn.metric === 'distinct' && !recount ? [...autoByDate.keys()].sort().pop() : null
    const countedFrom = conn.backfilledAt ? '' : connectedDate
    const isLeft = (date, value, prev) => {
      if (capped && !edge) return true
      if (edge && date === edge) return true
      if (edge && date < edge) return !history || !!prev
      return !!last && date >= countedFrom && date < last && !(prev && value < Number(prev.value?.value))
    }
    // Is this day a save's to count (`was`)?
    const isSaved = (date) => {
      const before = Number(wasByDate.get(date)) || 0
      return before !== (Number(derivedByDate.get(date)) || 0) && before === (Number(autoByDate.get(date)?.value?.value) || 0)
    }

    const puts = [] // { date, value, backfill }
    const deletes = [] // date
    for (const [date, value] of derivedByDate) {
      // A manually-logged day shares the deterministic rkey — writing the derived
      // value would silently overwrite the user's own log, so leave it alone.
      if (manualDates.has(date)) continue
      const prev = autoByDate.get(date)
      if (isLeft(date, value, prev) || (wasByDate && !isSaved(date))) continue
      if (numberFault(value)) continue // a day too large for a record: left as it is, or each load would try it again
      if (!prev || Number(prev.value?.value) !== Number(value)) {
        puts.push({ date, value, backfill: date < connectedDate })
      }
    }
    // Deletions reconcile source removals: a forward sync's in its own window,
    // and an import's in every day, so an auto day that no longer counts (the
    // conditions or what it counts changed since it was brought in) goes, as
    // it would now. A capped read takes no day away, but for one it read whole
    // when the owner has just changed what is counted.
    if (live?.collection && (!capped || (recount && edge))) {
      for (const [date] of autoByDate) {
        if (!history && date < connectedDate) continue // pre-connect history: leave alone
        if (partFrom && date < partFrom) continue // before a part import's first day: not read, so not judged
        if (edge && date <= edge) continue
        if (!derivedByDate.has(date) && (!wasByDate || isSaved(date))) deletes.push(date)
      }
    }
    return { now, manual, autoByDate, puts, deletes, capped, whole: !was }
  }
}

// Write what the read wants (`wanted`, from toWrite), on screen and to the queue.
async function countIn(cur, wanted) {
  const conn = cur.value.connection
  const rkeys = new Map() // date -> its rkey
  let plan
  for (;;) {
    plan = wanted()
    if (!plan) return { ok: false }
    const dates = [...plan.deletes, ...plan.puts.map((p) => p.date)].filter((date) => !rkeys.has(date))
    if (!dates.length) break
    for (const date of dates) rkeys.set(date, await deterministicEntryRkey(cur.uri, date))
  }
  // From here to the queue there is no wait: a day logged, a tracker deleted
  // or a load landing after this comes after these writes.
  const { now, manual, autoByDate, puts, deletes, capped, whole } = plan
  if (!puts.length && !deletes.length) {
    if (whole && _recount.delete(cur.uri)) persist()
    return { ok: true, capped, changed: 0 }
  }

  // Build the new local entry list (optimistic) + enqueue durable ops.
  const collection = svc.TRACKER_COLLECTIONS.entry
  const nextAuto = new Map(autoByDate)
  const items = deletes.map((date) => ({ type: 'delete', collection, rkey: rkeys.get(date), space: spaceOf(now) }))
  for (const d of deletes) nextAuto.delete(d)
  for (const { date, value, backfill } of puts) {
    const record = {
      $type: collection,
      tracker: cur.uri,
      // Connections are Number-only, so the substrate is a constant here — hardcode
      // it rather than read a renamed field (offline-minor: no dependence on cur.substrate).
      trackerKind: 'number',
      date,
      value,
      visibility: now.value?.visibility || 'unlisted',
      auto: true,
      // Truthful createdAt so timelines order by the datapoint's day, not sync time.
      createdAt: `${date}T12:00:00.000Z`,
    }
    if (backfill) record.backfill = true
    nextAuto.set(date, { rkey: rkeys.get(date), value: record })
    items.push({ type: 'put', collection, rkey: rkeys.get(date), record, fresh: !autoByDate.has(date) })
  }
  const merged = [...manual, ...nextAuto.values()].sort(byEntryTime)
  set({ entriesByTracker: { ...state.entriesByTracker, [cur.uri]: merged } })
  persist()
  await enqueueBatch(items)
  // Counted again once that is queued, unless told to count yet another way, or
  // only a save's days were counted.
  if (whole && sameConnection(currentTracker(cur.uri)?.value?.connection, conn) && _recount.delete(cur.uri)) persist()
  return { ok: true, capped, changed: puts.length + deletes.length }
}

// Forward-sync every connected tracker (called after each load), a source at a
// time: however many trackers count it, it is read once.
async function syncAllConnections(trackers) {
  if (!mayWriteHere(did)) return
  const gen = sessionGen
  const bySource = new Map()
  for (const t of trackers || []) {
    if (!hasConnection(t) || isReadOnly(t)) continue
    const source = sourceKey(t.value.connection)
    bySource.set(source, [...(bySource.get(source) || []), t])
  }
  for (const [source, list] of bySource) {
    await syncSource(source, list)
    if (gen !== sessionGen || !mayWriteHere(did)) return
  }
  sources.keepOnlyNotes(did, [...bySource.keys()])
}

// One source, for every tracker in `list` that counts it. A long one is asked
// first whether anything in it has changed (countedSources.js has the rules,
// and why they are enough); otherwise, and wherever that is in any doubt, it
// is read.
async function syncSource(source, list) {
  const [via, who, gen] = [agent, did, sessionGen]
  const gone = () => gen !== sessionGen || !mayWriteHere(who)
  const due = list.map(toCount).filter((t) => t && sourceKey(t.value.connection) === source && !_syncing.has(t.uri))
  const since = (began) => due.forEach((t) => _syncing.set(t.uri, began))
  if (!via || !due.length) return
  since(Date.now())
  const mark = () => connSvc.sourceMark(via, who, due[0].value.connection)
  let note = null
  try {
    const last = sources.noteOf(who, source)
    const before = last && (await mark())
    if (gone()) return
    if (sources.noteStands(last, before) && (await nothingToCount(due, last.days))) return
    if (gone()) return
    const began = Date.now()
    const read = await readFor(via, who, due)
    if (gone()) return
    // Newer than what a page gave before it began, now that it is here: one
    // that fails leaves that to be counted.
    since(began)
    // Asked before anything is written, which would move the repo on.
    const long = sources.isLong(read.pages)
    const where = long ? mark() : null
    const days = {}
    for (const t of due) {
      // Disconnected meanwhile: the days it has are the owner's now.
      if (!hasConnection(currentTracker(t.uri))) continue
      const zone = sources.zoneHere()
      let wanted = null
      let res = null
      try {
        wanted = toWrite(t, read)
        res = await countIn(t, wanted)
      } catch {
        // This one isn't counted this time; the others are.
      }
      // Noted only once this read wants nothing more of the days it left, and
      // they are still the days of where this device is.
      const rest = res?.ok && !_recount.has(t.uri) && zone === sources.zoneHere() ? wanted() : null
      if (rest && !rest.puts.length && !rest.deletes.length) days[t.uri] = await sources.trackerMark(rest.now, state.entriesByTracker[t.uri])
      if (gone()) return
    }
    note = async () => (long ? sources.newNote({ before, after: await where, read: await connSvc.readMark(read), last, days }) : null)
  } catch {
    // Transient: read again at the next load.
  } finally {
    for (const t of due) syncOver(t)
  }
  // The trackers are counted, and an import the owner asks for needn't wait for
  // the host's answer: a day written meanwhile isn't in `days`, so the note
  // won't stand for that tracker.
  const kept = await note?.().catch(() => null)
  if (note && !gone()) sources.keepNote(who, source, kept)
}

// Are these trackers as they were when their source was last counted (`days`,
// its note's), none told to count another way, and nothing of theirs waiting
// to be sent?
async function nothingToCount(trackers, days) {
  const theirs = new Set(trackers.map((t) => t.uri))
  // A day to be deleted names no tracker.
  const isTheirs = (op) => theirs.has(svc.buildAtUri(did, op.collection, op.rkey)) || (op.collection === C_.entry && (op.type === 'delete' || theirs.has(op.record?.tracker)))
  if ((await outbox.getOps(did)).some(isTheirs)) return false
  const marks = await Promise.all(trackers.map((t) => sources.trackerMark(currentTracker(t.uri) || t, state.entriesByTracker[t.uri])))
  return trackers.every((t, i) => days[t.uri] === marks[i] && !_recount.has(t.uri))
}

// Recompute one connected tracker after connecting/editing (forward window).
export function refreshConnection(tracker) {
  return syncConnectedTracker(tracker, { history: false })
}

// The opt-in "Backfill history" action: pull the whole source collection,
// materialize pre-connection days (tagged backfill), and stamp backfilledAt
// on the connection it was for (disconnected meanwhile, that would connect it
// again).
export async function backfillConnectedTracker(tracker) {
  const asked = (currentTracker(tracker.uri) || tracker).value?.connection
  const res = await syncConnectedTracker(tracker, { history: true })
  const conn = currentTracker(tracker.uri)?.value?.connection
  if (res?.ok && conn?.collection && sameConnection(conn, asked)) await updateTracker(tracker, { connection: { ...conn, backfilledAt: nowIso() } })
  return res
}

// Part of the past, quietly: the days from `from` (a local day) on, as first
// run's suggestions start (D-45, utils/appSuggestions.js#pastFor). The whole
// collection is still read (listRecords can't ask for a date), but only those
// days are written, so a year of plays is 30 records, not 365. Not stamped
// `backfilledAt`: "Bring in past history" stays, for the rest.
export function importPastFrom(tracker, from) {
  // Anything but a day would read as no first day at all, the whole past.
  if (typeof from !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(from)) return Promise.resolve({ ok: false })
  return syncConnectedTracker(tracker, { history: true, from })
}

// A sync already reading this tracker (a load's forward one, landing between
// its create and here) would turn the import away: wait it out, a little.
async function onceFree(uri, run) {
  for (let i = 0; i < 40 && _syncing.has(uri); i++) await new Promise((r) => setTimeout(r, 250))
  return run()
}

// Backfill + say what happened. Shared by the create flow's "import past
// history", the connection editor's same toggle, and the Backfill now button,
// so all three report one result in one wording.
export async function backfillWithFeedback(tracker) {
  if (refuseReadOnly(currentTracker(tracker.uri) || tracker)) return { ok: false }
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
  pushToast(
    res.changed
      ? `Brought in ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ', from your latest records only' : ''}.`
      : 'Nothing new to bring in.',
    'success',
  )
  return res
}

/**
 * A Books, Films or Coffee tracker's count (D-31), from the records its page just
 * read (`began`: when that read did), or from those held with what a save wrote
 * over them (`was`: as they were before it): the whole collection when its
 * history was brought in, else from the day it was connected, as every load's
 * forward sync counts.
 */
export function syncLibraryCount(tracker, records, { capped = false, was = null, began } = {}) {
  const cur = currentTracker(tracker?.uri) || tracker
  if (!cur || isReadOnly(cur) || !Array.isArray(records)) return Promise.resolve({ ok: false })
  // The page reads whole records ({ uri, cid, value }); the count reads their values.
  const values = (rows) => rows.map((r) => (r && r.value && r.uri ? r.value : r)).filter(Boolean)
  return syncConnectedTracker(cur, { history: !!cur.value?.connection?.backfilledAt, records: values(records), capped, was: was && values(was), began })
}

/**
 * The signed-in agent and DID, for a network-only write to another app's
 * records (D-31: services/libraryService.js), or null signed out.
 */
export function networkAccount() {
  return agent && did ? { agent, did } : null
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
/**
 * What else names this account, for the same picker (D-69): asked of the public
 * index only when it is called. null when it couldn't say.
 */
export function fetchOtherLinks() {
  if (!agent || !did) return Promise.resolve(null)
  return connSvc.listOtherLinks(did).catch(() => null)
}
/**
 * What the account's other apps hold, for the trackers to suggest (D-45):
 * the repo's collections, then the newest pages of each one the catalogue
 * knows (utils/appSuggestions.js#suggestionReads), read side by side.
 * `{ reads }` maps a collection to `{ records, capped }`; one whose read
 * failed is left out, and null means the repo itself couldn't be listed (a
 * failed read is never read as none: nothing is suggested, and nothing says
 * there is nothing). Reads only, of public records, with no permission
 * needed; nothing is kept.
 */
export async function readOtherApps() {
  const who = did
  const via = agent
  if (!via || !who || !mayWriteHere(who)) return null
  const collections = await connSvc.listRepoCollections(via, who)
  if (collections == null || who !== did || !mayWriteHere(who)) return null
  const reads = {}
  await Promise.all(
    suggestionReads(collections).map(async ({ collection, pages }) => {
      try {
        reads[collection] = await connSvc.listForeignRecords(via, who, collection, { maxPages: pages })
      } catch {
        // Left out: that app suggests nothing this time.
      }
    }),
  )
  if (who !== did || !mayWriteHere(who)) return null
  return { reads }
}
/**
 * The publications a source's records are in, for picking which ones a tracker
 * counts (D-79): connectionService.js#listPublications, or null when the
 * account couldn't be read. Nothing is kept.
 */
export async function fetchPublications(connection, { picked = [] } = {}) {
  const who = did
  const via = agent
  if (!via || !who || !mayWriteHere(who)) return null
  const read = await connSvc.listPublications(via, who, connection, { picked }).catch(() => null)
  return who === did && mayWriteHere(who) ? read : null
}
/** The records of the publications a tracker counts, for their names: public ones, asked of whoever's they are. */
export const fetchPublicationNames = (uris) => connSvc.namePublications(uris)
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
const errorName = (e) => e?.code || e?.error || ''
const notImplemented = (e) => e?.status === 501 || errorName(e) === 'MethodNotImplemented'
// An answer that isn't the host's word on a write: what a server in front of
// it, or in front of the backend, says while it is away. A 404 is its word only
// by a name a host gives one, or in words (isRecordNotFound); `XRPCNotSupported`
// isn't one, since the backend's SDK calls a bare 404 that. Any other refusal is
// its word by any name (isNameless): the backend gives those that came without
// one its own (backend/lib/unclear-answer.js).
const HOST_SAYS_404 = new Set(['RepoNotFound', 'SpaceNotFound', 'AccountNotFound', 'RepoTakendown', 'RepoSuspended', 'RepoDeactivated', 'AccountTakedown', 'AccountDeactivated', 'InvalidRequest', 'InvalidSwap'])
function isUnclear(e) {
  if (e?.code === 'HOST_UNCLEAR') return true
  if (e?.status === 404) return !HOST_SAYS_404.has(errorName(e)) && !isRecordNotFound(e)
  return isNameless(e)
}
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
// A read before a write that is worth waiting for. One without a clear answer
// isn't: the write, which never goes over what the read didn't show, asks the
// same host, and waits on its own answer.
const worthReading = (e) => retryable(e) && !isUnclear(e)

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

// ---- trying again ----
// A pass that ends with writes it couldn't send (the host away, a limit, a
// lost answer, a queue the host wasn't there to be asked about) sets one timer,
// and all the timer does is flush(). It waits as long as a 429 asked, else
// RETRY_MIN_MS, twice that after each try that ends the same way and
// RETRY_MAX_MS at most, since a write that never gets a clear answer is sent
// again for as long as the app is open. A write that lands starts it over.
//
// Only while the page is on screen and online. Two tabs sending one queue are
// how a private value can still be lost (docs/SPACES.md "Writes"), so one in
// the background doesn't try; it sends what it has as soon as it is looked at
// (attachConnectivityListeners), as one that is back online does. And never
// after a refusal that only signing in again mends.
const RETRY_MIN_MS = 3 * 1000
const RETRY_MAX_MS = 2 * 60 * 1000
const RETRY_ASKED_MAX_MS = 60 * 60 * 1000
let _retryTimer = null
let _retryWait = RETRY_MIN_MS // how long the next one waits
let _signInFirst = false // the last pass was refused for the session or its grant
const isOnScreen = () => typeof document === 'undefined' || document.visibilityState !== 'hidden'
const SESSION_OVER = { code: 'FRONTEND_SESSION_INVALID' }
const asksToSignIn = (e) => e?.code === 'FRONTEND_SESSION_INVALID' || e?.code === 'OAUTH_SESSION_MISSING' || (e?.code === 'SCOPE_MISSING' && !!e.base)
function stopRetrying() {
  if (_retryTimer) clearTimeout(_retryTimer)
  _retryTimer = null
}
// `e` is what the pass ended on.
function retryLater(e) {
  stopRetrying()
  _signInFirst = asksToSignIn(e)
  if (_signInFirst || !isOnline() || !isOnScreen()) return
  const asked = e?.status === 429 ? Math.min(Number(e.retryAfter) * 1000 || 0, RETRY_ASKED_MAX_MS) : 0
  const wait = asked > 0 ? asked : _retryWait
  // A little over, and never the same: devices turned away together don't come back together.
  _retryTimer = setTimeout(() => {
    _retryTimer = null
    if (!isOnline() || !isOnScreen()) return
    _retryWait = Math.min(_retryWait * 2, RETRY_MAX_MS)
    flush().catch(() => {})
  }, wait * (1 + Math.random() / 4))
}
function writeLanded() {
  _retryWait = RETRY_MIN_MS
  _signInFirst = false
  _saidUnstored = false
}

// Drain the outbox. RE-ENTRANT CALLERS GET THE IN-FLIGHT PROMISE, not a no-op:
// resync() does `await flush()` before load() precisely so a just-started clock's
// write lands on the PDS before load() reads it back. A boolean guard made that
// awaited flush return immediately whenever a background flush was mid-write, so
// load() ran concurrently, read a stale timer-less repo, and stopped the running
// clock. Returning the live promise makes `await flush()` actually wait. (Ops
// enqueued after this flush's snapshot are covered by load()'s outbox
// reconciliation and the next scheduled flush.)
// `asks`: the caller says itself what of it is kept nowhere (useAuth.js#
// changesLeft), so no pass does (sayUnstored) until another change is queued.
export function flush({ asks = false } = {}) {
  if (asks) _asked = true
  if (_opening) return _opening.then(() => flush()) // nothing leaves the queue before the copy is read with it
  const out = checkOut()
  if (out) {
    const gen = sessionGen
    return out.then((stands) => (stands ? flush() : void (gen === sessionGen && did && retryLater(SESSION_OVER))))
  }
  if (!agent || !did || !mayWriteHere(did)) return Promise.resolve()
  if (_flushP) return _flushP
  const turn = { end: () => {} }
  const p = _drainOutbox(turn).finally(() => {
    turn.end()
    if (_flushP !== p) return
    _flushP = null
    _going = null
    settleMoves()
  })
  _flushP = p
  return p
}

// The first drain after a sign-in, with something queued: this device may
// have been signed out when the account's data was deleted elsewhere, and
// sending the queue would put a little of it back. An account that lists
// nothing of ours was emptied since, unless a first run waits here
// (`preferences`): the queue is dropped, and said. No answer waits, as
// offline does. → may the drain go on? (account-deletion.md §4.6)
async function queueStillWanted() {
  const gen = sessionGen
  const ops = await outbox.getOps(did)
  if (gen !== sessionGen) return false
  if (ops.length && !ops.some((op) => op.type === 'put' && !op.space && op.collection === C_.preferences)) {
    let listed = null
    let failed = null
    try {
      listed = (await agent.com.atproto.repo.describeRepo({ repo: did }))?.data?.collections
    } catch (e) {
      failed = e
    }
    if (gen !== sessionGen) return false
    if (!Array.isArray(listed)) {
      setSync({ online: isOnline(), syncing: false })
      retryLater(failed)
      return false
    }
    if (!listed.some(isOurs)) {
      try {
        await outbox.deleteAll(did)
      } catch {
        return false
      }
      if (gen !== sessionGen) return false
      ops.forEach((op) => journalFlushed(op, true))
      pushToast(emptiedWords(ops.length), 'info', 8000)
    }
  }
  queueChecked(did)
  return true
}

// The order a pass sends its ops in: the outbox's (by `ts`), except that a
// private part (D-26, D-27) never goes ahead of the public write it follows,
// whatever queued it and however old its op is. A row's part
// (app.ethogram.entryPart, put or delete) follows every queued op on its
// public entry (the same rkey, no space) and, for a put, on the tracker
// record it names; an area's part (app.ethogram.folderPart) follows
// every queued op on its folder (the same rkey, no space). Everything else
// keeps its place (a stable reorder: a part waiting on a later op goes just
// after it, parts waiting on the same op in their own order). The drain
// stops at a retried failure, so a part is never sent while the write it
// follows is unsent, and a refused one decides its parts (partDecision).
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
// ---- a refused write and its private parts (D-26, D-27) ----
// The rule is never to lose a private value; a stale part (an old value
// kept beside the entry the host has) or an orphan (a part whose entry
// never landed) is the accepted cost.
//
// A part op (a row's app.ethogram.entryPart, an area's
// app.ethogram.folderPart, put or delete) carries `versions`, oldest
// first, each { tag, type, record? }: what the part was to be beside each
// public write it rode with. The op's own type and record are its newest
// version. A version's `tag` is the `since` of the entry (or folder) op
// queued WITH it, in the same outbox transaction (stampOps): never one it
// inherits from the part op it replaces, whose versions it keeps. Tag 0
// rides with nothing that can be refused: a part written alone (an area's
// order, a sweep's delete), or the part the host had when the op was
// first queued (`host: true`, the writer's `base`: none for a new row).
//
// When the server refuses an entry or folder op for good (`since` s) and no
// newer write of it is queued, its live part op is decided (partDecision):
// the versions tagged at or after s rode with refused writes and go, and so
// do those of a write this tab saw refused while a newer one was queued
// (_refusedSince). Of what remains, the newest version whose write this tab
// saw land (_landed), or tagged 0, is what the host's part should be beside
// the host's entry. A version after it rode with a write whose answer this
// tab never saw (a retried failure, or a write from before a reload): it
// may have landed or not, so the part sent keeps every value either way,
// the known version's fields with each later put's over them (mergePart),
// a later delete skipped. Sending what the host already has is no write.
//
// What this can't see: a second tab on the same outbox whose pass took an
// op this page queued, whenever that pass ran (its sends aren't in this
// page's _sent, _tried or _ambiguous, nor under this tab's lock). An op this page didn't queue (after a relaunch or a
// sign-out) or whose request got no answer counts as possibly landed
// (mayHaveLanded), so its refusal never takes the versions riding with it.
const PARENT_OF_PART = { [C_.entryPart]: C_.entry, [C_.folderPart]: C_.folder }
const partCollectionOf = (op) => (op.space ? null : op.collection === C_.entry ? C_.entryPart : op.collection === C_.folder ? C_.folderPart : null)
const personalSpaceOf = (d) => buildSpaceUri(d, SPACE_TYPES.personal, 'self')
function partOpsOf(op, ops) {
  const part = partCollectionOf(op)
  if (!part) return []
  return ops.filter((o) => o.collection === part && o.did === op.did && o.rkey === op.rkey && isPersonalSpaceUri(o.space, o.did))
}
const sinceOf = (op) => op.since ?? op.ts ?? 0
// A write's knowledge key: its entry (or folder) op key and its since.
const tagKey = (parentKey, tag) => `${parentKey}#${tag}`
const _landed = new Set() // tagKeys of entry and folder writes this tab saw land
const _refusedSince = new Set() // tagKeys of writes this tab saw refused for good
// A part op's versions; an op queued before versions existed reads as one
// version tagged with its since (or ts).
function versionsOf(op) {
  if (Array.isArray(op?.versions) && op.versions.length) return op.versions
  return [versionOf(op?.since ?? op?.ts ?? 0, op)]
}
const versionOf = (tag, { type, record }, extra = {}) => ({ tag, type, ...(type === 'put' ? { record } : {}), ...extra })
const hostVersion = (base) => (base ? versionOf(0, { type: 'put', record: base }, { host: true }) : versionOf(0, { type: 'delete' }, { host: true }))
// What a write's status is, as this tab knows it.
function tagStatus(parentKey, tag) {
  if (!tag) return 'known'
  const k = tagKey(parentKey, tag)
  if (_landed.has(k)) return 'known'
  return _refusedSince.has(k) ? 'refused' : 'unsure'
}
// Versions a refusal can never need: those of a refused write, those before
// the newest one known (tagged 0 or landed), and an older one of a write
// that has a newer one (an edit coalesced before that write was sent).
function pruneVersions(versions, parentKey) {
  let list = versions.filter((v) => tagStatus(parentKey, v.tag) !== 'refused')
  for (let i = list.length - 1; i >= 0; i--) {
    if (tagStatus(parentKey, list[i].tag) === 'known') {
      list = list.slice(i)
      break
    }
  }
  const seen = new Set()
  const out = []
  for (let i = list.length - 1; i >= 0; i--) {
    const tag = list[i].tag || 0
    if (tag && seen.has(tag)) continue
    seen.add(tag)
    out.unshift(list[i])
  }
  return out
}
// Two part records as one that loses neither's values: the newer's, with
// the older's fields (an area's members) it doesn't name after its own.
function mergePart(collection, older, newer) {
  if (!older) return newer
  if (!newer) return older
  if (collection === C_.folderPart) {
    const members = Array.isArray(newer.members) ? newer.members : []
    const rest = (Array.isArray(older.members) ? older.members : []).filter((u) => !members.includes(u))
    return { ...older, ...newer, members: [...members, ...rest] }
  }
  const fields = Array.isArray(newer.fields) ? newer.fields : []
  const keys = new Set(fields.map((f) => f?.key))
  const rest = (Array.isArray(older.fields) ? older.fields : []).filter((f) => !keys.has(f?.key))
  const out = { ...older, ...newer, fields: [...fields, ...rest] }
  if (newer.route === undefined && older.route !== undefined) out.route = older.route
  return out
}
const sameRecord = (a, b) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null)
/**
 * What a refused write (`since`) leaves of a part op's `versions`: null when
 * nothing is to be sent (the host's part stays as it is), else the { type,
 * record } to send. `status(tag)` is 'known' (tagged 0, or its write
 * landed), 'refused' or 'unsure' (tagStatus).
 */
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
// The live part op `live` after `op` (its entry or folder write) was
// refused: undefined to leave it as it is, null to delete it, else the op
// to put in its place (its one version the decision, tagged 0, so a later
// refusal keeps it).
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
// Parts a refusal decided (their op dropped or rewritten): until a load
// reads the parts again, the part this device holds for that rkey isn't one
// on its way to the host, so an edit that leaves it as it is still sends it.
const _partsDecidedAway = new Set() // `${part collection}::${rkey}`
// A refusal's decision rewrote a part op to `record`: the part this device
// holds (and joins) is that record, not the optimistic one it held.
function holdSentPart(live, record) {
  const rkey = live.rkey
  const space = live.space
  if (live.collection === C_.entryPart) {
    const row = partRowFor(space, rkey, record)
    const entriesByTracker = {}
    for (const [uri, list] of Object.entries(state.entriesByTracker || {})) {
      entriesByTracker[uri] = list.some((e) => e?.rkey === rkey) ? list.map((e) => (e?.rkey === rkey ? joinPart(e, row, currentTracker(uri)) : e)) : list
    }
    set({ entryParts: withPartRow(state.entryParts, row), entriesByTracker })
  } else if (live.collection === C_.folderPart) {
    const folder = (state.folders || []).find((f) => folderRkeyOf(f) === rkey)
    if (folder) set({ folderParts: withPartRow(state.folderParts, { uri: folderPartUri(space, folder.uri), cid: null, rkey, space, value: record }) })
  }
  persist()
}
// A refusal's decision dropped a row's part op: the host keeps the part it
// had, so the part this device holds for that rkey (the refused write's) is
// no longer one on its way there, and it leaves the parts list. The row
// painted now is still the refused write's, its part joined, so an edit
// before the reload sends both (_partsDecidedAway); the reload joins the
// host's entry with the host's part, or, while the parts can't be read,
// with none (partsAt is cleared: nothing moves a private value until a
// whole read), never with the refused write's part, which may lack a value
// that write moved into its entry; a load that couldn't read the parts
// leaves it out too, even one whose reads came back before the decision
// (_partsDropped, until a part op of that rkey is queued or the parts are
// read whole). An area's part stays held: its page reads only that copy
// (holdSentPart covers a rewritten one).
const _partsDropped = new Set() // rkeys of rows whose part op a refusal dropped, no part op queued since
function unholdDroppedPart(live) {
  if (live.collection !== C_.entryPart) return
  _partsDropped.add(live.rkey)
  if (!(state.entryParts || []).some((p) => isPartOf(p, live.rkey, live.space))) return
  set({ entryParts: withoutPartRow(state.entryParts, live.rkey, live.space) })
  persist()
}
// Under the outbox lock: decide `op`'s parts, then delete `op`, with
// nothing returning between (a run stopped part-way leaves `op` queued: it
// is sent again, refused again and decided again, which changes nothing
// already decided). → null when the account changed before anything was
// written; { superseded } when a newer write of the record is queued (its
// parts are left for the pass after it); else { live, next } (refusedPartOp).
async function decideRefused(op, gen) {
  const coll = partCollectionOf(op)
  const live = coll ? await outbox.getOp(outbox.opKey(op.did, coll, op.rkey, personalSpaceOf(op.did))) : null
  if (gen !== sessionGen) return null
  let decided = { live: null, next: undefined }
  if (live && isPersonalSpaceUri(live.space, live.did)) {
    const cur = await outbox.getOp(op.key)
    if (gen !== sessionGen) return null
    if (cur && cur.id !== op.id) return { superseded: true }
    const next = refusedPartOp(live, op)
    if (next === null) await outbox.deleteOpIf(live.key, live)
    else if (next) await outbox.addOp(next)
    decided = { live, next }
  }
  await outbox.deleteOpIf(op.key, op)
  return decided
}

// One outbox lock per tab: an enqueue's read of what is queued and its
// write, a pass's snapshot (and the ops it marks taken), and a refusal's
// decision each run whole, never interleaved, so no pass takes an op
// between the read that stamped a write and the write, and no edit lands
// between a decision's read and its write. Another tab draining the same
// outbox isn't covered.
let _outboxLock = Promise.resolve()
function underOutboxLock(fn) {
  const run = _outboxLock.then(() => fn())
  _outboxLock = run.then(
    () => {},
    () => {},
  )
  return run
}

// The ops a pass left because their answer said nothing (isUnclear), by id, the
// last asked last. Later passes send them after the rest, in that order, and
// stop at UNCLEAR_LIMIT such answers in a row: however many never get through,
// they hold up none.
const _unclear = new Set()
const UNCLEAR_LIMIT = 3

// What the host has of the queue that couldn't leave it yet, by id: never sent
// again by this page, nor laid over what a later load reads.
const _landedOps = new Set()
// An op the host has leaves the queue once this device's copy holds what it
// did: closed in between, the next launch would paint neither, and a tap would
// write a count without it over the host's. Where the copy can't be brought up
// to date, nor even given up, it stays queued (false), and the rest goes on.
// One only this page keeps goes all the same: queued, it would outlive nothing.
// An account being deleted meanwhile keeps both.
async function leaveQueue(op) {
  if (!(await deviceCopy.copyHolds(op.did)) && (!outbox.onlyHere(op) || !mayWriteHere(op.did))) return false
  _landedOps.delete(op.id)
  // Only if it's still this op: an edit made while the write was in flight
  // replaced it under the same key and must stay queued.
  await outbox.deleteOpIf(op.key, op)
  return true
}
// `op` has gone, or may have, and this page has queued over it since. Another
// tab may have sent the newer one before this landed on top of it: under an id
// no tab has taken, it is sent again. One that has gone goes only where the
// host has this one: anything else there came after it.
async function newerGoesAgain(op) {
  const { op: newer, stored } = journal.get(op.key) || {}
  if (!stored || newer.id === op.id || replacedHere(op)) return
  const gen = sessionGen
  if (!(await outbox.getOp(op.key)) && (!mayWriteHere(op.did) || !(await mayBeOnHost(op)))) return
  await underOutboxLock(async () => {
    const cur = await outbox.getOp(op.key)
    if (gen !== sessionGen || !mayWriteHere(op.did) || (cur && cur.id !== newer.id)) return
    const again = { ...newer, id: newOpId() }
    if (cur && _queuedHere.has(newer.id)) _queuedHere.add(again.id)
    await outbox.addOp(again)
    journalWrite(again, true)
  })
}

// A long run of plain writes (outboxBatch.js says which) goes in one request,
// where it can: sent from `i` on, → how many went, or 0 for one at a time.
// Anything but a plain yes is 0: the host has all of them or none, nobody knows
// which, and the pass goes on with each of them (`alone`) as if it had been
// sent once before without an answer, so it ends where it always did. A 429 is
// the one answer to go by: the next write gets it in place of another request
// (`turnedAway`), and the pass stops for as long as it says.
async function sendTogether(batch, i) {
  const { gen, held } = batch
  const run = batch.turnedAway ? [] : await togetherFrom(batch, i)
  if (!run.length || gen !== sessionGen || !mayWriteHere(did)) return 0
  for (const op of run) _tried.set(op.key, op.id)
  _going = new Set(run.map((op) => op.key))
  try {
    const said = await agent.com.atproto.repo.applyWrites({ repo: did, writes: writesOf(run) })
    if (!tookAll(said?.data, run)) throw new Error('Not an answer to each')
    batch.limit = said.limit || null
  } catch (e) {
    if (gen !== sessionGen) return 0
    for (const op of run) batch.alone.add(op.id)
    if (!retryable(e)) return 0
    for (const op of run) _ambiguous.add(op.id)
    for (const op of run) await newerGoesAgain(op).catch(() => {})
    if (e?.status === 429) batch.turnedAway = e
    return 0
  }
  // From here as after one that went alone (_drainOutbox), for each.
  if (gen === sessionGen) {
    writeLanded()
    for (const op of run) {
      _landed.add(tagKey(op.key, sinceOf(op)))
      if (!journal.has(op.key) || replacedHere(op)) journalWrite(op, true)
    }
  }
  const stay = await leaveTogether(run)
  if (gen !== sessionGen || (stay.length && !mayWriteHere(did))) return 0
  for (const op of stay) {
    _landedOps.add(op.id)
    held.add(op.id)
  }
  for (const op of run) await newerGoesAgain(op).catch(() => {})
  if (gen !== sessionGen) return 0
  run.forEach((op) => journalFlushed(op))
  await bumpPending()
  return run.length
}
// The run of them that starts at `i`, none for fewer than are worth it. What is
// queued now has the last word: none another tab has sent or anyone has queued
// over, and none a private part follows. Asked once this tab has the turn on
// each, which it keeps until the answer, as for one that goes alone (`turn`).
async function togetherFrom({ ops, skip, alone, limit, turn }, i) {
  const may = (op) => !skip.has(op) && !alone.has(op.id) && !_landedOps.has(op.id) && !_unclear.has(op.id) && !(op.type === 'put' && namesSpace(op.record))
  let run = plainRun(ops, i, may)
  if (run.length >= TOGETHER_MIN && hasRoom(limit, run)) {
    turn.end = await takeTurns(run.map((op) => turnOn(op.key)))
    const queued = await outbox.getOps(run[0].did).catch(() => [])
    const live = new Map(queued.map((op) => [op.key, op.id]))
    const followed = new Set(queued.flatMap(partFollows))
    const not = run.filter((op) => live.get(op.key) !== op.id || followed.has(op.key))
    for (const op of not) alone.add(op.id)
    if (not.length) run = run.slice(0, run.indexOf(not[0]))
    if (run.length >= TOGETHER_MIN) return run
  }
  for (const op of run) alone.add(op.id)
  return []
}
// leaveQueue, for all of them at once. → those that stay queued
async function leaveTogether(run) {
  const goes = (await deviceCopy.copyHolds(run[0].did)) ? run : run.filter((op) => outbox.onlyHere(op) && mayWriteHere(op.did))
  goes.forEach((op) => _landedOps.delete(op.id))
  await outbox.deleteOpsIf(goes)
  return run.filter((op) => !goes.includes(op))
}

// Does the host have what `op` wrote? True too where it doesn't say, and for
// an occurrence, which is merged with what is there.
async function mayBeOnHost(op) {
  if (isOccurrencePut(op)) return true
  const at = { repo: did, collection: op.collection, rkey: op.rkey }
  try {
    const { data } = await (op.space ? agent.com.atproto.space.getRecord({ space: op.space, ...at }) : agent.com.atproto.repo.getRecord(at))
    return op.type === 'put' && sameData(data.value, op.record)
  } catch (e) {
    return op.type === 'delete' || !isRecordNotFound(e)
  }
}

// The turn on the record the drain is sending (utils/tabTurn.js): from the
// look at what is queued for it to the answer, so that no other tab's newer
// write of it overtakes the one on its way and is then written over by it.
// `turn.end` ends it: at the next op, and at the end of the pass.
const turnOn = (key) => `tracker-write::${key}`
async function _drainOutbox(turn) {
  if (!isOnline()) {
    setSync({ online: false })
    return
  }
  stopRetrying() // this is the next try
  // The account this drain is for: a sign-out mid-drain stops it.
  const gen = sessionGen
  if (needsQueueCheck(did) && !(await queueStillWanted())) return
  if (gen !== sessionGen) return
  // This pass sends what it read, even an op an edit replaces meanwhile, so
  // an entry or folder write queued from now on over one of these may land
  // behind it: it starts its own `since` (sinceFor).
  const ops = await underOutboxLock(async () => {
    const queued = await outbox.getOps(did)
    // Those left without a clear answer go last (_unclear).
    const byId = new Map(queued.map((op) => [op.id, op]))
    const last = [..._unclear].map((id) => byId.get(id)).filter(Boolean)
    const list = drainOrder([...queued.filter((op) => !_unclear.has(op.id)), ...last])
    if (gen === sessionGen) for (const op of list) if (SENT_MARKED.has(op.collection)) _sent.set(op.key, op.id)
    return list
  })
  if (gen !== sessionGen) return
  setSync({ pending: ops.length, syncing: ops.length > 0, online: true })
  let reload = false
  let leaked = false
  // The puts this pass threw away: a refused tracker's uri, else null.
  const dropped = []
  // What this pass threw away (sayDropped; less what a screen has claimed
  // meanwhile), then the reload that puts the PDS copy back. Also on the way
  // out when a later op stops the pass to retry.
  const settle = () => {
    const said = dropped.filter((uri) => !uri || !_claimed.has(uri))
    sayDropped(said.length, said.filter(Boolean))
    if (leaked) pushToast(PRIVATE_LEAK_WORDS, 'error')
    if (reload) load()
  }
  // The part ops this pass won't send: dropped or rewritten by a refused
  // write's decision, or held for a later pass behind a newer write of
  // their entry or folder.
  const skip = new Set()
  // The ids of ops this pass leaves queued for a later one, going on with the
  // rest, and the last answer that left one.
  const held = new Set()
  let heldBy = null
  let unclear = 0 // answers in a row that said nothing (isUnclear)
  const batch = { ops, skip, held, gen, turn, alone: new Set(), limit: null, turnedAway: null }
  for (let i = 0; i < ops.length; i++) {
    const op = ops[i]
    turn.end()
    if (gen !== sessionGen || !mayWriteHere(did)) return
    if (skip.has(op)) continue
    const together = await sendTogether(batch, i)
    if (gen !== sessionGen || !mayWriteHere(did)) return
    if (together) {
      unclear = 0
      i += together - 1
      continue
    }
    turn.end() // the turns of some that go alone after all
    // The leak rule's backstop: every writer refuses to put a space URI in a
    // public record, but an op queued before one of them learned to (the
    // outbox outlives a deploy), or a writer that forgot, would publish the
    // space. It's dropped, never stripped: a record minus a field it needs is
    // worse than the last good one on the PDS.
    if (op.type === 'put' && !op.space && namesSpace(op.record)) {
      await outbox.deleteOpIf(op.key, op).catch(() => {})
      journalFlushed(op, true)
      reload = leaked = true
      continue
    }
    // A row's private part (D-26) only ever goes to the account's personal
    // space: one queued without it (enqueuePut refuses that, so only an op
    // from a writer that forgot) would put private values in the public repo.
    // Dropped, never sent.
    // An area's part (D-27) the same: it names the trackers kept there.
    // So do the private settings (D-50).
    if (SPACE_ONLY.has(op.collection) && !isPersonalSpaceUri(op.space, op.did)) {
      await outbox.deleteOpIf(op.key, op).catch(() => {})
      journalFlushed(op, true)
      reload = true
      if (op.type === 'put') leaked = true
      continue
    }
    // The host has this one, and the copy couldn't be told (leaveQueue).
    if (_landedOps.has(op.id)) {
      if (await leaveQueue(op)) await bumpPending()
      else held.add(op.id)
      if (gen !== sessionGen) return
      continue
    }
    // Another tab sends the same queue. What it has sent since this pass read
    // it, or queued over, doesn't go from here: it would land on top of the
    // later one. One this page queued over does: the next pass sends that.
    turn.end = await takeTurn(turnOn(op.key))
    if (gen !== sessionGen || !mayWriteHere(did)) return
    const live = await outbox.getOp(op.key).catch(() => op)
    if (gen !== sessionGen || !mayWriteHere(did)) return
    if (live?.id !== op.id && !(live && journal.get(op.key)?.op.id === live.id)) {
      if (live) ops.slice(i + 1).forEach((o) => partFollows(o).includes(op.key) && skip.add(o))
      else journalFlushed(op)
      continue
    }
    // An entry or folder write whose request leaves may land whatever its
    // answer: it stays taken (_tried), so an edit over it starts its own
    // `since`, even after a pass stops before it is sent again.
    if (SENT_MARKED.has(op.collection)) _tried.set(op.key, op.id)
    _going = new Set([op.key])
    try {
      if (batch.turnedAway) throw batch.turnedAway
      // An op carrying a `space` is a write into a permissioned repo (atproto
      // Spaces): same CRUD, a different namespace, and one extra `space` arg.
      // Everything else about the queue — coalescing, retry, the 4xx drop — is
      // identical, which is the whole point of routing here rather than giving
      // spaces their own queue.
      // A clock's write may give way to another device's first, and a change
      // to the clock goes only over the one it was chosen for.
      const changed = isClockChange(op) ? await putClockChange(op, gen) : undefined
      if (isTimerOp(op) && op.type === 'delete') _clockSent = null
      if (changed === null) {
        if (gen !== sessionGen) return
        held.add(op.id)
        continue
      }
      if (changed === false || (changed === undefined && (await yieldsToAnotherClock(op)))) {
        if (gen !== sessionGen) return
        await outbox.deleteOpIf(op.key, op)
        journalFlushed(op, true)
        reload = true
        continue
      }
      if (gen !== sessionGen) return
      const occurrence = isOccurrencePut(op)
      let record = op.record
      if (occurrence) {
        // A check-in occurrence is merged with the PDS copy first (_occSeen).
        record = await putMergedOccurrence(op, gen)
        if (!record) {
          if (gen !== sessionGen) return
          // Another device kept writing it. Nothing queued needs this one
          // first, so the rest goes on and this waits for the next flush.
          held.add(op.id)
          continue
        }
      } else if (changed) {
        // Written above.
      } else if (op.type === 'put') {
        if (op.space) {
          await agent.com.atproto.space.putRecord({ space: op.space, repo: did, collection: op.collection, rkey: op.rkey, record: op.record })
        } else {
          await agent.com.atproto.repo.putRecord({ repo: did, collection: op.collection, rkey: op.rkey, record })
        }
      } else if (op.space) {
        await agent.com.atproto.space.deleteRecord({ space: op.space, repo: did, collection: op.collection, rkey: op.rkey })
      } else {
        await agent.com.atproto.repo.deleteRecord({ repo: did, collection: op.collection, rkey: op.rkey })
      }
      unclear = 0
      writeLanded()
      _unclear.delete(op.id)
      if (isTimerOp(op)) _clockSent = op.record?.startedAt || null
      // The host has this write: a refusal later decides its parts' versions
      // by it (partDecision).
      if (partCollectionOf(op)) _landed.add(tagKey(op.key, sinceOf(op)))
      // One an earlier page queued was never journaled: a load out now whose
      // reads missed it must lay it over them as it does this page's own.
      // So was one another tab queued over this page's.
      if (!journal.has(op.key) || replacedHere(op)) journalWrite(op, true)
      if (!(await leaveQueue(op))) {
        if (gen !== sessionGen || !mayWriteHere(did)) return
        _landedOps.add(op.id)
        held.add(op.id)
      }
      await newerGoesAgain(op)
      if (gen !== sessionGen) return
      journalFlushed(op)
      if (op.type === 'put') clearRefused(op)
      if (occurrence) occurrenceFlushed(op, record)
      setSync({ pending: await outbox.countOps(did) })
    } catch (e) {
      if (gen !== sessionGen) return
      // The pass stops here, this op and the rest left queued. The ops after
      // `from` weren't sent by this pass: one no pass has sent may still be
      // carried by an edit queued from now on (sinceFor). This one, sent,
      // stays taken: a retried failure (a 5xx, a timeout, a lost answer)
      // may have landed.
      const stop = (from) => {
        for (const o of ops.slice(from)) if (_sent.get(o.key) === o.id) _sent.delete(o.key)
        outbox.store().then(sayUnstored)
        setSync({ online: isOnline(), syncing: false })
        settle()
        retryLater(e)
      }
      // A host that doesn't implement spaces answers a space write with a
      // 501 (or MethodNotImplemented), which no retry will change: holding
      // it would hold every op queued behind it, so it is dropped like a 4xx.
      // The names come as the host gave them: no SDK reads a space's answer.
      const never = op.space && (notImplemented(e) || errorName(e) === 'XRPCNotSupported')
      if (!never && retryable(e)) {
        await newerGoesAgain(op).catch(() => {})
        if (gen !== sessionGen) return
      }
      // No clear answer (isUnclear): the host may be away, or only this write
      // turned back on its way there. It waits, with the parts that follow
      // it, and the rest goes on; a few such answers in a row and the pass
      // ends, since the host is away.
      if (!never && isOnline() && isUnclear(e)) {
        if (SENT_MARKED.has(op.collection)) _ambiguous.add(op.id)
        _unclear.delete(op.id) // to the end of them
        _unclear.add(op.id)
        held.add(op.id)
        heldBy = e
        for (const o of ops.slice(i + 1)) {
          if (!partFollows(o).includes(op.key)) continue
          skip.add(o)
          held.add(o.id)
        }
        if (++unclear < UNCLEAR_LIMIT) continue
        stop(i + 1)
        return
      }
      if (!never && retryable(e)) {
        if (SENT_MARKED.has(op.collection)) _ambiguous.add(op.id)
        stop(i + 1)
        return // leave this and the rest queued, and try again later
      }
      unclear = 0
      _unclear.delete(op.id)
      // Permanent: dropped. This answer refused a public entry (or folder)
      // op, but the op may still have landed before it (mayHaveLanded: an
      // earlier attempt whose answer never came, or a send from before this
      // page queued it). Only when it can't have is its write noted as
      // refused (_refusedSince); one that may have landed keeps the part
      // versions that rode with it (refusedPartOp). Its parts are decided
      // first, under the outbox lock, from the live part op (decideRefused,
      // partDecision), and only then is the refused op deleted, with nothing
      // returning between. A run stopped part-way (a sign-out, a closed tab)
      // leaves it queued, to be sent again, refused again and decided
      // again. While a newer write of that record is queued (it replaced
      // this one in flight), its parts are neither sent nor changed here:
      // the next pass sends them after that write, whose landing or refusal
      // decides them. An outbox that can't be read or written stops the
      // pass the same way. The parts this device holds may now differ from
      // the host's, so partsAt (folderPartsAt for a folder) is cleared:
      // nothing writes a part from them until a whole read. A decision that
      // drops or rewrites the part op marks its rkey (_partsDecidedAway: an
      // edit leaving that part as it was still queues it, until a load reads
      // the parts), one that rewrites it to a put holds that record as the
      // store's part (holdSentPart), and one that drops a row's lets go of
      // the part held for it (unholdDroppedPart).
      if (partCollectionOf(op) && !mayHaveLanded(op)) _refusedSince.add(tagKey(op.key, sinceOf(op)))
      if (op.collection === C_.folder) _areaPartsTaken.clear()
      if (partCollectionOf(op)) set(op.collection === C_.folder ? { folderPartsAt: null } : { partsAt: null })
      let decided = null
      try {
        decided = await underOutboxLock(() => decideRefused(op, gen))
      } catch {
        if (gen !== sessionGen) return
        stop(i)
        return
      }
      if (!decided || gen !== sessionGen) return
      const parts = partOpsOf(op, ops).filter((p) => !skip.has(p))
      if (decided.superseded) parts.forEach((p) => skip.add(p))
      else if (decided.live && decided.next !== undefined) {
        reload = true
        _partsDecidedAway.add(`${decided.live.collection}::${decided.live.rkey}`)
        if (decided.next?.type === 'put') holdSentPart(decided.live, decided.next.record)
        else if (decided.next === null) unholdDroppedPart(decided.live)
        if (decided.next === null) {
          parts.forEach((p) => skip.add(p))
          journalFlushed(decided.live, true)
        } else {
          // The decision goes in this pass, in the part op's place.
          journalWrite(decided.next, true)
          for (let j = i + 1; j < ops.length; j++) if (ops[j].key === decided.next.key && !skip.has(ops[j])) ops[j] = decided.next
        }
      }
      journalFlushed(op, true)
      if (op.type === 'put') {
        reload = true
        dropped.push(noteRefused(op))
      }
    }
  }
  turn.end()
  // What went and couldn't be taken out: the next page would send it again,
  // over whatever was written since.
  await outbox.store()
  if (held.size) sayUnstored()
  const left = await outbox.countOps(did)
  if (gen !== sessionGen) return
  setSync({ pending: left, syncing: false, online: true })
  settle()
  // Every op this pass read was written or dropped, so what's left was queued
  // (or replaced, deleteOpIf) while it ran. The flush its enqueue scheduled may
  // have fired mid-drain and only joined this one (flush() hands back the
  // in-flight promise), so nothing else would pick it up: drain again. Not at
  // once for an op this pass left on purpose, which is what didn't work.
  if (!left) return
  const more = !held.size || (await outbox.getOps(did)).some((o) => !held.has(o.id))
  if (gen !== sessionGen) return
  if (more) scheduleFlush()
  else retryLater(heldBy)
}

async function bumpPending() {
  try {
    setSync({ pending: await outbox.countOps(did) })
  } catch {
    setSync({ pending: getSync().pending })
  }
}
// A unique id per op, so the drain can tell the op it wrote from a newer one
// that replaced it under the same key (outbox.deleteOpIf).
let _opSeq = 0
const newOpId = () => `${Date.now().toString(36)}-${(++_opSeq).toString(36)}-${Math.random().toString(36).slice(2, 8)}`

// `since` (D-26, D-27): which writes a refused entry or folder op stands
// for. Such an op carries the stamp of the oldest write it stands for that
// no pass has sent: its own, or, when it replaces an op still queued under
// its key that no pass in this tab has taken (the outbox coalesces, last
// write wins), the one that op carried. It is stored with the op (the
// outbox keeps whole ops), so it outlives a reload. A write's own stamp is
// its `ts`, made strictly later than the last one stamped here (an entry
// and the next edit can share a millisecond), so stamps keep the order the
// writes were queued in.
//
// An op replacing one a pass has taken starts its own: the pass's snapshot
// (`_sent`, from the moment it reads the outbox, since it sends what it
// read even when an edit replaces it meanwhile), and every op whose request
// has left (`_tried`, kept until sign-out: a retried failure, a 5xx, a
// timeout or a lost answer, may have landed). Were it to carry the old one's, its
// refusal would take part versions that rode with a write that may be on
// the host. Both know this tab's passes only; an op another tab's pass took
// still reads as unsent, while one this page didn't queue (`_queuedHere`)
// is counted as possibly sent.
//
// A part op carries `versions` instead (see partDecision), tagged here
// with the `since` of the entry or folder op in the same enqueue.
const PARENT_COLLECTIONS = new Set([C_.entry, C_.folder])
const SENT_MARKED = PARENT_COLLECTIONS
const _sent = new Map() // op key -> the id of the op of that key a drain pass last took
const _tried = new Map() // op key -> the id of the op of that key whose request last left (kept until sign-out)
const _queuedHere = new Set() // ids of entry and folder ops this page queued
const _ambiguous = new Set() // ids of entry and folder ops whose request left and got no answer (a retried failure)
const mayHaveLanded = (op) => _ambiguous.has(op.id) || !_queuedHere.has(op.id)
// The last stamp given, or found waiting (addStamped): a device whose clock
// was set back still stamps after the writes an earlier page queued.
let _lastSince = 0
const ownSince = (op) => (_lastSince = Math.max(op.ts || 0, _lastSince + 1))
function sinceFor(op, prev) {
  if (!prev || prev.did !== op.did) return ownSince(op)
  if (_sent.get(op.key) === prev.id || _tried.get(op.key) === prev.id || !_queuedHere.has(prev.id)) return ownSince(op)
  return sinceOf(prev)
}
const isPartOp = (op) => op.collection === C_.entryPart || op.collection === C_.folderPart
const isTimerOp = (op) => op.collection === C_.timer
const stamped = (op) => isPartOp(op) || isTimerOp(op) || (PARENT_COLLECTIONS.has(op.collection) && !op.space)
// Stamp each op of an enqueue from the ops queued now (`queued`, by key):
// an entry or folder op its `since`; a part op its versions, the ones of
// the part op it replaces (or, for the first, the writer's `base`: the part
// the host has, null for none) and its own, tagged with the `since` of the
// entry or folder op of its rkey in `list` (0 when there is none: it rides
// alone). Ops later in `list` that share a key carry the earlier one's.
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
    if (isTimerOp(op)) {
      const prev = queued.get(op.key)
      // Its clock hasn't started on the host yet: this goes as the start.
      if (op.over && prev?.type === 'put' && !prev.over && prev.record?.startedAt === op.record?.startedAt) delete op.over
      op.clocks = [...new Set([...(prev?.clocks || []), prev?.record?.startedAt, ...(op.clocks || [])].filter(Boolean))].sort()
      continue
    }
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
// Queue `list` in ONE outbox transaction, stamped (stampOps) from one read
// of what is queued, both under the outbox lock: a pass sees all of it or
// none, and none of it is stamped from a queue a pass changed meanwhile. A
// queue that can't be read is the one this page last knew (state/outbox.js).
function addStamped(list) {
  if (!list.some(stamped)) return list.length === 1 ? outbox.addOp(list[0]) : outbox.addOps(list)
  return underOutboxLock(async () => {
    let queued
    if (list.length === 1) {
      const [op] = list
      const part = partCollectionOf(op)
      const keys = [op.key, part && outbox.opKey(op.did, part, op.rkey, personalSpaceOf(op.did))].filter(Boolean)
      queued = new Map((await Promise.all(keys.map(outbox.getOp))).filter(Boolean).map((o) => [o.key, o]))
    } else queued = new Map((await outbox.getOps(did)).map((o) => [o.key, o]))
    for (const o of queued.values()) if (isPartOp(o) || PARENT_COLLECTIONS.has(o.collection)) _lastSince = Math.max(_lastSince, ...(isPartOp(o) ? versionsOf(o).map((v) => v.tag || 0) : [sinceOf(o)]))
    stampOps(list, queued)
    if (list.length === 1) await outbox.addOp(list[0])
    else await outbox.addOps(list)
  })
}

function enqueue(op) {
  if (!op.did) return Promise.resolve() // signed out (resetTrackers): no account to queue it for
  if (!op.id) op.id = newOpId()
  return enqueueOps([op])
}
// One write's ops: journaled, queued, and a flush on its way.
async function enqueueOps(given) {
  if (!mayWriteHere(given[0]?.did)) return
  const ops = withoutFaults(given)
  if (!ops.length) return
  // What the index may still answer with, for the surfaces that read it
  // beside the store (state/deletedHere.js): before the first await, so it
  // is known in the render that shows the store's own change.
  noteWrites(ops)
  // Journaled before the first await, so a load landing while they are being
  // stored still keeps them.
  ops.forEach((op) => journalWrite(op))
  _asked = false
  _saidUnstored = false
  await addStamped(ops)
  for (const op of ops) {
    const j = journal.get(op.key)
    if (j?.op === op) j.stored = true
  }
  // Online they are on their way whatever the browser stored; if they can't
  // be sent either, the pass says so.
  if (!isOnline()) sayUnstored()
  await bumpPending()
  scheduleFlush()
}
// Nothing with a number atproto can't hold is queued (utils/scale.js#numberFault):
// a host refuses a fraction, and the same write again each time it is made; one
// that answers anything but a 4xx to it would hold up the whole queue; and NaN
// reaches it as null, which it keeps. Whatever shares its record key goes with
// it: a row or an area and its private part, a record moved to the private
// space and the delete of its public one. The writers that take a figure ask
// first (refuseFigures), so that nothing is on screen that isn't saved; this is
// the backstop behind the others, and the next load puts back what they drew.
function withoutFaults(ops) {
  const faults = ops.map((op) => (op.type === 'put' ? numberFault(op.record) : null))
  const fault = faults.find(Boolean)
  if (!fault) return ops
  pushToast(numberFaultWords(fault), 'error')
  const dropped = new Set(ops.filter((_, i) => faults[i]).map((op) => op.rkey))
  return ops.filter((op) => !dropped.has(op.rkey))
}
// The same, asked by a writer BEFORE it changes state, of every record it is
// about to put: true when it mustn't, and the toast has said why.
function refuseFigures(...records) {
  const fault = records.map((r) => numberFault(r)).find(Boolean)
  if (fault) pushToast(numberFaultWords(fault), 'error')
  return !!fault
}
let _asked = false // the person was asked about what isn't stored (flush)
let _saidUnstored = false // said since the last write queued or sent: not by each try again
// A change is on this page's screen and nowhere else.
function sayUnstored() {
  if (_asked || _saidUnstored || outbox.isStored()) return
  _saidUnstored = true
  pushToast('Couldn’t queue an offline change.', 'error')
}
// ---- atproto Spaces routing ----
// A tracker that lives in a permissioned space has a space-form at:// URI, and
// every record hanging off it names that URI. So instead of threading a `space`
// argument through fifty write sites, a record's destination is READ OFF the
// parent it already points at. Records with no parent (preferences, progress)
// stay in the public repo. A record that IS the thing in the space (a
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
// singleton at all (putRunningTimer). Check-ins, their occurrences, boards,
// charts and the clock each have a private kind too, in the personal space
// (D-50), where they may name what is public or kept there.
const PARENT_URI_FIELDS = ['tracker', 'challenge', 'subject']

// Does a record name a space anywhere: any string, at any depth?
function namesSpace(v, depth = 0) {
  if (typeof v === 'string') return isSpaceUri(v)
  if (!v || typeof v !== 'object' || depth > 16) return false
  return Object.values(v).some((x) => namesSpace(x, depth + 1))
}

/** May a record kept in `dest` (a space URI, or null for public) store `uri`? */
export function canReference(dest, uri) {
  const target = spaceOfUri(uri)
  return !target || target === (dest || null)
}

// The one-line reasons a write is refused under the leak rule.
const LEAK_REFUSED = {
  folder: 'A tracker in a group or circle can’t be in an area.',
  widget: 'This tracker can’t go on this board.',
  milestone: 'A project can only link to a private tracker kept in the same space.',
  challenge: 'A tracker in a private space can’t count for a challenge outside it.',
  like: 'Likes aren’t available in a private space yet.',
  comment: 'Replies aren’t available in a private space yet.',
}

/** The space a tracker lives in, or null for the public repo. */
export function spaceOf(tracker) {
  return tracker?.space || spaceOfUri(tracker?.uri) || null
}

/** The space a record should be written to, inferred from its parent. */
function inferSpace(collection, record) {
  // A chart is kept where its board is, whatever it charts.
  for (const field of collection === C_.dashboardWidget ? ['dashboard'] : PARENT_URI_FIELDS) {
    const parent = record?.[field]
    if (typeof parent !== 'string') continue
    const space = spaceOfUri(parent)
    if (!space) continue
    // Follow the parent only into a space whose type actually declares this
    // collection: the OAuth grant covers no other.
    const type = parseSpaceUri(space)?.type
    return type && spaceAcceptsCollection(type, collection) ? space : null
  }
  return null
}

// `space` is optional on all three: pass an atproto Spaces URI to write into a
// permissioned repo instead of the public one. It rides the op so the drain can
// pick the namespace, and it is part of the coalescing key.
//
// The private-field backstops (D-26), at enqueue so nothing is ever queued:
// a part goes only where its writer names, the personal space (inferSpace
// finds none: a part names only public records); and a public form row never
// carries a value for a private column unless that value was already in the
// row's stored public entry (`prior`, its fields before this write: resplitRow
// keeps an old value where it was when the part can't be written). A writer
// that passes no `prior` gets no exception. The form-row writers ask it
// first (refusesPublicRow), before they change state, so a refusal never
// leaves its record behind as the row a later write is measured against.
//
// `after` (a row's private part, queued just after its entry) stamps the op
// a millisecond later, so the outbox's own order (by `ts`, then by key: a
// space key sorts before a public one) already has the entry first. The
// drain enforces that order itself whatever the stamps say (drainOrder): a
// part is never sent ahead of the public write it follows.
//
// An area's part (D-27) likewise goes only to the personal space, naming the
// public folder at its own rkey, with its members a list; and a public folder
// never names a space (its writers split the members first: this is the
// backstop). A folder written into its space (a group's descriptor) is not a
// public folder.
//
// A workout's route (D-28, P8.6) on a PUBLIC entry passes only while its
// tracker's routes are Public in effect and the route is a trimmed one
// (utils/fieldPrivacy.js#refusesEntryRoute), unless it is exactly the route
// the stored entry already carried (`priorRoute`, storedPublicRoute: an old
// public route stays where it was when routes went private or off and the
// row is edited). An unknown tracker refuses a route. A record without
// `route` passes exactly as it did before routes.
const enqueuePut = (collection, rkey, record, space = null, { prior, priorRoute, after = false } = {}) => {
  const dest = space || inferSpace(collection, record)
  if (refusePrivateLeak(collection, record, space, dest, prior, rkey, priorRoute)) return Promise.resolve()
  return enqueue({ key: outbox.opKey(did, collection, rkey, dest), did, type: 'put', collection, rkey, record, space: dest, ts: Date.now() + (after ? 1 : 0) })
}
// Kept nowhere but the personal space; and the records that have a public kind
// and a private one, whose public kind names nothing kept in a space.
const SPACE_ONLY = new Set([C_.entryPart, C_.folderPart, C_.privateSettings])
const NAMES_NO_SPACE = new Set([C_.folder, C_.checkins, C_.checkin, C_.timer, C_.dashboard, C_.dashboardWidget])
const PRIVATE_LEAK_WORDS = 'A change that would have made private space data public wasn’t saved.'
function refusePrivateLeak(collection, record, space, dest, prior, rkey = null, priorRoute = null) {
  const refused =
    collection === C_.entryPart || collection === C_.privateSettings
      ? !isPersonalSpaceUri(space, did)
      : collection === C_.folderPart
        ? !isFolderPartRecordFor(record, space, rkey)
        : NAMES_NO_SPACE.has(collection)
          ? !dest && namesSpace(record)
          : collection === C_.entry && !dest && (carriesPrivateValue(record, prior) || carriesRefusedRoute(record, priorRoute))
  if (refused) pushToast(PRIVATE_LEAK_WORDS, 'error')
  return refused
}
// Does a public entry carry a route it may not (see enqueuePut)?
function carriesRefusedRoute(record, priorRoute) {
  if (record?.route === undefined) return false
  return refusesEntryRoute(currentTracker(record.tracker), record, { prior: priorRoute ?? null })
}
// May `record` be put as the area part `rkey` in `space`: this account's
// personal space, naming its own public folder with the same rkey, its
// members a list naming nothing kept anywhere but that space?
function isFolderPartRecordFor(record, space, rkey) {
  if (!did || !rkey || !isPersonalSpaceUri(space, did)) return false
  if (record?.folder !== svc.buildAtUri(did, C_.folder, rkey) || !Array.isArray(record?.members)) return false
  const own = spaceOfUri(space) || space
  return record.members.every((u) => typeof u === 'string' && (!isSpaceUri(u) || spaceOfUri(u) === own))
}
// The same backstop, asked by a form-row writer BEFORE it changes state: a
// refused write leaves the store's row and the snapshot exactly as they
// were. Were its record kept, it would become the `prior` a retry (or any
// later write of that row) is measured against, and that write would pass.
function refusesPublicRow(record, prior, priorRoute = null) {
  return refusePrivateLeak(C_.entry, record, null, inferSpace(C_.entry, record), prior, null, priorRoute)
}
const sameFieldValue = (a, b) => JSON.stringify(a) === JSON.stringify(b)
// Does a public form row hold a private column's value its stored entry didn't?
function carriesPrivateValue(record, prior) {
  if (record?.trackerKind !== 'dataset' || !Array.isArray(record.fields)) return false
  const tracker = currentTracker(record.tracker)
  if (!tracker) return false
  const keys = new Set(privateFieldKeys(tracker))
  if (!keys.size) return false
  const was = Array.isArray(prior) ? prior : []
  return record.fields.some((fv) => keys.has(fv?.key) && !was.some((p) => sameFieldValue(p, fv)))
}
const enqueueDelete = (collection, rkey, space = null) =>
  enqueue({ key: outbox.opKey(did, collection, rkey, space), did, type: 'delete', collection, rkey, space, ts: Date.now() })
// One write's ops in ONE outbox transaction (V4, D-26, D-27): a row's
// entry and its part, an area's folder and its part, an import's rows, a
// tracker's entries and their parts. A pass sees all of them or none, and
// each part op is tagged with the `since` of its entry (or folder) op in
// the batch (stampOps). One pending-count refresh, too (per-op enqueues
// re-read the whole outbox to count it, so an archive of hundreds of
// workouts would be quadratic). Each put passes the same backstop as
// enqueuePut, and a part whose entry (or folder) put it refuses is left
// out with it; each op is the shape enqueuePut and enqueueDelete queue; an
// `after` op (a part, put or deleted) is stamped a millisecond later, so
// the entries come first in the outbox's order too (the drain enforces it:
// drainOrder), and one that says `after: 2` after those; a part item's
// `base` is the part the host has (null for none), its versions' start when
// no part op is queued for it.
async function enqueueBatch(items) {
  if (!did || !items?.length) return
  const t = Date.now()
  const ops = []
  const refused = new Set()
  for (const it of items) {
    const ts = t + Number(it.after || 0)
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
    ops.push({ key: outbox.opKey(did, it.collection, it.rkey, dest), id: newOpId(), did, type: 'put', collection: it.collection, rkey: it.rkey, record: it.record, space: dest, ts, ...(it.fresh ? { fresh: true } : {}), ...extra })
  }
  if (!ops.length) return
  await enqueueOps(ops)
}
// Bulk deletes of one collection: one IndexedDB transaction + one
// pending-count refresh, for cascades and sweeps.
async function enqueueDeletes(collection, rkeys, space = null) {
  if (!rkeys.length || !did) return
  const ops = rkeys.map((rkey) => ({ key: outbox.opKey(did, collection, rkey, space), id: newOpId(), did, type: 'delete', collection, rkey, space, ts: Date.now() }))
  await enqueueOps(ops)
}

// ---- private fields (D-26, P8.3) ----
// A form column may be kept in A private space: a row's values for it never
// enter the public entry, they go in the row's private PART, a
// app.ethogram.entryPart in the account's personal space with the
// entry's rkey (utils/fieldPrivacy.js holds every rule; the store only
// routes). Every dataset-row writer passes the chokepoints below: a tracker
// in a space, or a form with no private column and no known part, writes
// exactly what it always did.

/**
 * Where a row's private part goes: this account's personal space, or null
 * where it can't (spaces off on this device, or no personal space yet). The
 * store never makes the space: the settings' Save and New tracker do.
 */
export function privatePartSpace() {
  if (!did) return null
  const sp = getSpaceState()
  if (!sp?.supported) return null
  const p = parseSpaceUri(sp.personal)
  if (!p || p.type !== SPACE_TYPES.personal || p.authority !== did || p.collection) return null
  return isPersonalSpaceUri(p.spaceUri, did) ? p.spaceUri : null
}

/**
 * The personal space, where this sign-in may keep `collections` in it (D-50:
 * spaceStore#personalKeeps), or null: then a new check-in, board or setting
 * stays public, and a clock on this device.
 */
const privateHome = (...collections) => (personalKeeps(...collections) ? privatePartSpace() : null)

// One of the personal space's 'self' records: null when there is none there,
// and a throw for a read that failed (trackerService's singletons' contract).
async function loadPrivateSelf(collection, space = privatePartSpace()) {
  if (!space) throw new Error('No private space to read')
  try {
    const rec = await spaceSvc.getSpaceRecord(agent, space, did, collection, 'self')
    if (!rec?.value || typeof rec.value !== 'object') throw new Error(`${collection} wasn't read`)
    return { uri: buildSpaceRecordUri(space, did, collection, 'self'), cid: rec.cid || null, rkey: 'self', space, value: rec.value }
  } catch (e) {
    if (isRecordNotFound(e)) return null
    throw e
  }
}

// Spaces are known not to work here, or there is no personal space to hold
// parts: the parts can't be read on this device. A probe still out, or one
// that got no answer, is not a "no" (the store holds what it had).
function partsUnreachable(sp) {
  if (!sp) return false
  if (sp.status === 'unsupported') return sp.reason != null
  return sp.status === 'ready' && !!sp.supported && !sp.personal && !sp.error
}
let _partsState = Object.freeze({ read: false, reachable: true })
/**
 * What the owner's figures over private columns may assume (D-26, P8.3):
 * `{ read, reachable }`, the options of utils/fieldPrivacy.js#privatePartsHold
 * and the `partsState` a goal reader passes (utils/project.js#goalPartsHold).
 * `read`: this session has read the personal space's parts whole
 * (`partsAt`); `reachable`: they can be read on this device. The same frozen
 * object until either changes, so it can sit in a memo's deps.
 */
export function getPartsState() {
  const read = state.partsAt != null
  const reachable = !!privatePartSpace() || !partsUnreachable(getSpaceState())
  if (_partsState.read !== read || _partsState.reachable !== reachable) _partsState = Object.freeze({ read, reachable })
  return _partsState
}
function subscribePartsState(l) {
  const offStore = subscribe(l)
  const offSpaces = subscribeSpaces(l)
  return () => {
    offStore()
    if (typeof offSpaces === 'function') offSpaces()
  }
}
/** `getPartsState()`, re-rendering when the store or the space state changes it. */
export function usePartsState() {
  return useSyncExternalStore(subscribePartsState, getPartsState, getPartsState)
}
/**
 * Whether a tracker's goal waits for its private parts here:
 * utils/project.js#goalPartsHold over the store's rows and getPartsState().
 * null, 'loading' or 'unavailable'.
 */
export function goalHeld(tracker, entries = state.entriesByTracker[tracker?.uri]) {
  return goalPartsHold(tracker, entries, getPartsState())
}

// ---- areas (D-27, P8.4): an area's private part ----
// A public folder never names a tracker kept in a space (the leak rule), so
// an area holding trackers from the personal space keeps its whole order in
// a private part there (app.ethogram.folderPart, the folder's rkey;
// utils/areas.js holds every rule, the store only routes). Every write of an
// area's members goes through setAreaMembers; an area with no private member
// writes exactly what a folder always did.

// Were the personal space's trackers read whole this session (so one it
// doesn't hold is gone, not unread)? Where spaces work and there is no
// personal space, there is none to read.
function privateTrackersRead() {
  const personal = privatePartSpace()
  if (personal) {
    const r = _spaceTrackerReads.get(personal)
    return !!r && SPACE_TRACKER_COLLECTIONS.every((c) => r.has(c))
  }
  const sp = getSpaceState()
  return state.folderPartsAt != null && sp?.status === 'ready' && !!sp.supported && !sp.personal && !sp.error
}
let _areaPartsState = Object.freeze({ partSpace: null, read: false, reachable: true, privateRead: false })
/**
 * What an area's screens may assume about its private part (D-27):
 * `{ partSpace, read, reachable, privateRead }`. `partSpace`: where a part
 * goes (privatePartSpace(), null where it can't); `read`: this session has
 * read the parts whole (`folderPartsAt`); `reachable`: they can be read on
 * this device; `privateRead`: the personal space's trackers were read whole
 * this session (areaMembers' option). The same frozen object until a field
 * changes, so it can sit in a memo's deps.
 */
export function getAreaPartsState() {
  const partSpace = privatePartSpace()
  const read = state.folderPartsAt != null
  const reachable = !!partSpace || !partsUnreachable(getSpaceState())
  const privateRead = privateTrackersRead()
  const s = _areaPartsState
  if (s.partSpace !== partSpace || s.read !== read || s.reachable !== reachable || s.privateRead !== privateRead) {
    _areaPartsState = Object.freeze({ partSpace, read, reachable, privateRead })
  }
  return _areaPartsState
}
/** `getAreaPartsState()`, re-rendering when the store or the space state changes it. */
export function useAreaPartsState() {
  return useSyncExternalStore(subscribePartsState, getAreaPartsState, getAreaPartsState)
}
/** The part the store holds for an area (a row: { uri, cid, rkey, space, value }), or null. */
export function folderPartOf(folder) {
  return partOfFolder(state.folderParts, folder)
}
/** Whether an area's part may be written now: utils/areas.js#areaPartGate ('ready' | 'loading' | 'unavailable'). */
export function areaGateFor(folder) {
  const known = !!folderPartOf(folder) || _areaPartsTaken.has(folderRkeyOf(folder))
  return areaPartGate({ partSpace: privatePartSpace(), held: known, read: state.folderPartsAt != null })
}
/**
 * An area's members by the join rule (utils/areas.js#areaMembers): its
 * folder and its part, against the store's trackers and `challenges` (the
 * store's own by default; pass the ones you joined too).
 */
export function areaMembersOf(folder, { challenges } = {}) {
  const cur = currentFolder(folder?.uri) || folder
  return areaMembers(cur, folderPartOf(cur), { trackers: state.trackers, challenges: challenges ?? state.challenges, privateRead: privateTrackersRead() })
}
/** The areas holding `uri` (a tracker kept in the personal space is found through its area's part). */
export function areasContaining(uri) {
  return areasWith(uri, state.folders, state.folderParts)
}

const partRkey = (p) => p?.rkey || rkeyOfUri(p?.uri)
const isPartOf = (p, rkey, space) => !!p && partRkey(p) === rkey && (spaceOf(p) || null) === (space || null)
// The parts list with `row` in (replacing the one it supersedes), or without one.
const withPartRow = (list, row) => [row, ...(list || []).filter((p) => !isPartOf(p, row.rkey, row.space))]
const withoutPartRow = (list, rkey, space) => (list || []).filter((p) => !isPartOf(p, rkey, space))
// A part row as the store keeps it: { uri, cid, rkey, space, value }.
const partRowFor = (space, rkey, value, cid = null) => ({ uri: partRecordUri(space, did, rkey), cid, rkey, space, value })
// The part a row is known to have: joined in, or in the parts list.
function knownPart(trackerUri, row) {
  if (row?.part) return row.part
  return (state.entryParts || []).find((p) => p?.value?.tracker === trackerUri && partRkey(p) === row?.rkey) || null
}
// The backstop's `prior`: a row's public fields as stored, from the store's
// own row, else from one that carries its part (its public value is then
// exact). A bare row the store doesn't hold proves nothing: undefined.
function storedPublicFields(stored, row = null) {
  const from = stored || (row?.part ? row : null)
  if (!from) return undefined
  const v = publicValueOf(from)
  return Array.isArray(v?.fields) ? v.fields : []
}
// The route backstop's `priorRoute` (D-28, P8.6), the twin of
// storedPublicFields: the route a row's stored public entry carries (its
// public value's, never a part's), null when it carries none; undefined when
// the store holds neither its own row nor one carrying its part.
function storedPublicRoute(stored, row = null) {
  const from = stored || (row?.part ? row : null)
  if (!from) return undefined
  return publicValueOf(from)?.route ?? null
}
// The row an edit of a split form row starts from: the store's own when it
// carries the part, else the caller's when that does, else the store's (what
// is stored), so a screen's stale copy never decides what a private column
// holds; the caller's only when the store holds no such row.
function splitBaseRow(stored, entry) {
  if (stored?.part) return stored
  if (entry?.part) return entry
  return stored || entry
}
// Is `entry` the version `remembered` holds (the deleted row as the store had
// it, joined, or as its public row alone)? An Undo of that delete, not a
// revert to an older version.
function isRememberedVersion(remembered, entry) {
  if (!remembered || !entry?.value) return false
  return sameFieldValue(remembered.value, entry.value) || sameFieldValue(publicValueOf(remembered), entry.value)
}
// Rows deleted this session (tracker uri::rkey → the row as the store held
// it), so an Undo re-puts exactly what was stored, its part too, and the
// backstop knows the public entry it had. A few dozen at most.
const _deletedRows = new Map()
const DELETED_ROWS_MAX = 50
function rememberDeletedRow(trackerUri, row) {
  const key = `${trackerUri}::${row.rkey}`
  _deletedRows.delete(key)
  _deletedRows.set(key, row)
  while (_deletedRows.size > DELETED_ROWS_MAX) _deletedRows.delete(_deletedRows.keys().next().value)
}

const joinNames = (xs) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`)
// "Heart rate wasn’t saved: it’s kept in your private space, which isn’t available here."
// `reason` 'loading': "…, which hasn’t loaded yet." (an edit before this
// session has read the parts: the value stays where it was).
function unsavedPrivateWords(tracker, keys, reason = 'unavailable') {
  const cols = Array.isArray(tracker?.value?.fields) ? tracker.value.fields : []
  const labels = [...new Set(keys)].map((k) => String(cols.find((f) => f?.key === k)?.label || k).trim())
  const one = labels.length === 1
  const why = reason === 'loading' ? 'hasn’t loaded yet' : 'isn’t available here'
  return `${joinNames(labels)} ${one ? 'wasn’t' : 'weren’t'} saved: ${one ? 'it’s' : 'they’re'} kept in your private space, which ${why}.`
}
// Said once while it shows: a check-in logged again edits each of its rows,
// and one toast stands for all of them.
let _unsavedToast = { id: null, words: '' }
function sayUnsavedPrivate(words) {
  if (_unsavedToast.id != null && _unsavedToast.words === words && toastShowing(_unsavedToast.id)) return
  _unsavedToast = { id: pushToast(words, 'error'), words }
}
// One cell of a row, as a value (its key order and absent parts aside).
const cellOf = (fv) => JSON.stringify([fv?.value ?? null, fv?.text ?? null, fv?.choice ?? null])
// The private values an edit typed that this write doesn't keep: each edited
// cell of a private column (or one the row's part holds) that neither the
// public record nor the part being written holds as typed. [] when the edit
// re-split (the part takes them) or left them as they were.
function unsavedPrivateKeys(tracker, edited, record, part, row) {
  if (!Array.isArray(edited) || !edited.length) return []
  const keys = new Set([...privateFieldKeys(tracker), ...partKeysOf(row)])
  if (!keys.size) return []
  const kept = [...(Array.isArray(record?.fields) ? record.fields : []), ...(Array.isArray(part?.fields) ? part.fields : [])]
  return edited.filter((fv) => keys.has(fv?.key) && !kept.some((k) => k?.key === fv.key && cellOf(k) === cellOf(fv))).map((fv) => fv.key)
}

// ---- helpers ----
const byEntryTime = svc.byEntryTime
// A number's day as this app holds it: one entry, in place of whatever the day
// held. Another app can have written the day too, under an rkey of its own:
// that record leaves the screen, not the host, so it is kept in mind for
// clearing the day (`_dayRest`).
function upsertEntryByDate(list, entry, date) {
  const rest = (list || []).filter((x) => x.value?.date === date && x.rkey && x.rkey !== entry.rkey)
  if (rest.length) {
    const key = `${entry.value.tracker}::${date}`
    _dayRest.set(key, [...(_dayRest.get(key) || []).filter((x) => !rest.some((r) => r.rkey === x.rkey)), ...rest])
  }
  const others = (list || []).filter((x) => x.value?.date !== date)
  return [...others, entry].sort(byEntryTime)
}
// `${trackerUri}::${date}` → the records of that day this app's own stands in
// front of since the last load, which brings them back into the list.
const _dayRest = new Map()
function currentTracker(uri) {
  return state.trackers.find((t) => t.uri === uri)
}
// A read-only tracker takes no new datapoints: one that is archived (the
// archived section makes it reachable again, and the MCP server refuses it
// too), or one past the free limit (D-43; this app's own rule: another app may
// still write to it). `limit: false` asks about the archive alone.
function refuseReadOnly(tracker, { limit = true } = {}) {
  const cur = currentTracker(tracker.uri) || tracker
  if (cur.value?.archivedAt) pushToast('This tracker is archived. Unarchive it to log.')
  else if (limit && cur.overLimit) pushToast(readOnlyWords(cur.overLimit), 'info', 5000)
  else return false
  return true
}
// No room for another active tracker (D-43): said, and refused. A screen that
// asks something before it makes one calls it first.
export function refuseFull() {
  if (state.room.trackers !== 0) return false
  pushToast(trackersFullWords(state.room), 'info', 5000)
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

// May this tracker post by itself, as it is now?
function postsItself(cur) {
  if (!cur?.value?.share?.enabled) return false
  // The global pause; not read yet, it may be on.
  if (!settingsSettled() || state.settings?.value?.autoShareEnabled === false) return false
  if (hasConnection(cur) || isReadOnly(cur)) return false
  // A tracker kept in a permissioned space must never auto-post to Bluesky.
  // The whole point of putting it there was to keep it off the public
  // network, and an accountability post would publish both the activity and
  // the fact that it's being tracked privately. This is a hard stop, not a
  // default: it ignores the tracker's own `share` config.
  return !spaceOf(cur)
}

// The milestone a tracker is at under its trigger, as the key it is posted
// once under, or null. Event-triggered shares latch on it, so they go once
// per milestone, not on every subsequent log.
function shareMilestone(cur) {
  const entries = state.entriesByTracker[cur.uri] || []
  const trigger = cur.value.share.trigger || 'cadence'
  if (trigger === 'goal') {
    if (substrateOf(cur) === 'project') {
      const { done, total } = projectSteps(cur)
      return done >= total ? 'goal' : null
    }
    // A post is public, and the rows are joined with their private parts
    // here: a goal others can't read is met in silence.
    if (!goalOnBroadcast(cur)) return null
    // Time evaluates its goal on per-day summed durations, so goalReached (which
    // aggregates raw per-session entries) would disagree with the tracker's
    // actual status — use the same engine the UI shows (deriveGoalStatus).
    // A goal counting from its start (D-30) is the engine's too, and each
    // start is a goal of its own: started again, it can be shared again.
    // Only that start keys the latch: a date or a checkpoint added to a goal
    // counting everything stamps a start too, and must not post it twice.
    const g = goalOf(cur)
    const fromStart = g?.countFrom === 'start'
    const reached = substrateOf(cur) === 'time' || fromStart ? deriveGoalStatus(cur, entries).met === true : goalReached(cur, entries)
    if (!reached) return null
    return fromStart && g.startDate ? `goal:${stampDay(g.startDate)}` : 'goal'
  }
  if (trigger === 'streak') {
    // Time streaks count sessions per day (dailyItemCounts), matching goals.js.
    const streakSeries = substrateOf(cur) === 'time' ? dailyItemCounts(entries) : entries
    const m = streakMilestone(habitStreak(streakSeries, habitPeriod(cur), habitTarget(cur)))
    return m ? `streak-${m}` : null
  }
  return null
}
function projectSteps(cur) {
  const ms = cur.value?.milestones || []
  return { done: ms.filter((m) => m.done).length, total: ms.length || 1 }
}

// Decide whether a fresh log should publish, based on the tracker's chosen
// trigger. `rkey` is its entry, `valueScaled` the just-logged value;
// `prevMaxScaled` is the best value BEFORE it (for personal-record detection).
async function maybeAutoShare(tracker, { isNew, rkey, valueScaled, prevMaxScaled } = {}) {
  try {
    if (!isNew || !agent || !did) return
    const cur = currentTracker(tracker.uri) || tracker
    if (postsItself(cur)) {
      const share = cur.value.share
      const trigger = share.trigger || 'cadence'
      if (trigger === 'cadence') {
        if (shareStore.bumpAndShouldShare(did, tracker.uri, share.every).fire) shareDue(cur, `log:${rkey}`, { entry: rkey })
      } else if (trigger === 'record') {
        // A new all-time best: strictly beats the prior max, and there WAS a prior
        // value (so the first-ever log isn't a "record").
        if (valueScaled != null && prevMaxScaled > 0 && valueScaled > prevMaxScaled) shareDue(cur, `record:${rkey}`, { entry: rkey })
      } else {
        const milestone = shareMilestone(cur)
        if (milestone && !shareStore.hasFiredMilestone(did, tracker.uri, milestone)) shareDue(cur, milestone, { entry: rkey })
      }
    }
    await sendWaitingShares()
  } catch {
    // The log already succeeded; a failed share must not surface as a log error.
  }
}

// Project milestone completions don't go through logValue, so they share via
// their own path: cadence = every Nth completion, goal = when the project hits
// 100%. Called from toggleMilestone when a milestone flips to done.
async function maybeAutoShareMilestone(tracker, step) {
  try {
    if (!agent || !did) return
    const cur = currentTracker(tracker.uri) || tracker
    if (postsItself(cur)) {
      const share = cur.value.share
      if (share.trigger === 'goal') {
        const milestone = shareMilestone(cur)
        if (milestone && !shareStore.hasFiredMilestone(did, tracker.uri, milestone)) shareDue(cur, milestone)
      } else if (shareStore.bumpAndShouldShare(did, tracker.uri, share.every).fire) {
        shareDue(cur, `log:${step}`, { step })
      }
    }
    await sendWaitingShares()
  } catch {
    // Share failure must not disrupt the milestone toggle.
  }
}

// A post is due. The first of a tracker is only ever offered: preview +
// confirm before publishing. The rest wait in shareStore until they have gone.
const isMilestoneShare = (event) => /^(goal|streak-)/.test(event)
function shareDue(cur, event, what = {}) {
  if (!shareStore.hasSharedBefore(did, cur.uri)) {
    if (isMilestoneShare(event)) shareStore.markMilestone(did, cur.uri, event)
    const content = dueShareContent(cur, { event, ...what })
    if (content) openBskyCompose({ kind: 'log', trackerUri: cur.uri, firstRun: true, message: content.message, embed: content.embed, link: content.link, ogImageUrl: content.ogImageUrl })
    return
  }
  shareStore.holdShare(did, cur.uri, event, { ...what, day: svc.todayLocalDate(), tab: TAB, post: generateRkey() })
}

// What a due post says, from what is logged now; null once it isn't so any
// more (the entry is gone, the step unticked, the goal not met).
function dueShareContent(cur, w) {
  const share = cur.value.share
  if (isMilestoneShare(w.event) && shareMilestone(cur) !== w.event) return null
  if (substrateOf(cur) === 'project') {
    if (w.step && (share.trigger === 'goal' || !(cur.value.milestones || []).some((m) => m.id === w.step && m.done))) return null
    const { done, total } = projectSteps(cur)
    return accountabilityPost({
      name: cur.value?.name || 'My project',
      substrate: 'project',
      event: isMilestoneShare(w.event) ? 'goal' : 'log',
      figure: { valueText: `${Math.round((done / total) * 100)}% complete` },
      share,
      handle: myHandle,
      ref: myHandle || did,
    })
  }
  const entries = state.entriesByTracker[cur.uri] || []
  const entry = entries.find((e) => e.rkey === w.entry)
  if (isMilestoneShare(w.event)) return logShareContent(cur, { note: entry?.value?.note, event: w.event.startsWith('goal') ? 'goal' : 'streak' })
  if (!entry || (share.trigger || 'cadence') !== (w.event.startsWith('record:') ? 'record' : 'cadence')) return null
  if (share.trigger !== 'record') return logShareContent(cur, { note: entry.value?.note })
  const valueScaled = Number(entry.value?.value)
  const before = allTimeMaxScaled(entries.filter((e) => e !== entry))
  return before > 0 && valueScaled > before ? logShareContent(cur, { note: entry.value?.note, event: 'record', valueScaled }) : null
}

// The ledger is the browser's, and an entry another tab logged isn't here until
// a load brings it: that log's post is that tab's to let go, until its day ends.
const TAB = generateRkey()
function loggedInAnotherTab(w) {
  const isHere = !w.entry || (state.entriesByTracker[w.uri] || []).some((e) => e.rkey === w.entry)
  return !isHere && !!w.tab && w.tab !== TAB && w.day === svc.todayLocalDate()
}

// Sends the posts that are due, those a lost connection held back first.
// Asked after every new log and every resync (launch, back online, the app
// put in front again); one pass at a time.
//
// A post goes by itself only on the day it became due: its words are about
// that day ("1:30 of Focus today", "this week"), and the next morning they
// would read as news. After that a log's own post is let go, while a
// milestone stays due, unmarked, for the next log that finds it met.
let _sharing = false
async function sendWaitingShares() {
  const asked = checkOut()
  if (asked && !(await asked)) return // one's words are put together once it can go
  if (_sharing || !agent || !did || !isOnline()) return
  const gen = sessionGen
  const tried = new Set()
  const said = new Set()
  _sharing = true
  try {
    for (;;) {
      const w = shareStore.waitingShares(did).find((x) => !tried.has(x.post))
      if (!w || !mayWriteHere(did)) return
      tried.add(w.post)
      const forget = () => shareStore.dropShare(did, w.uri, w.event)
      const cur = currentTracker(w.uri)
      if (!cur) {
        if (publicTrackerGone(w.uri)) forget()
        continue
      }
      const milestone = isMilestoneShare(w.event)
      const content = w.day === svc.todayLocalDate() && postsItself(cur) ? dueShareContent(cur, w) : null
      // Several logs waiting on one tracker may come to the same words.
      if (!content || said.has(`${w.uri} ${content.message}`)) {
        if (!milestone && !loggedInAnotherTab(w)) forget()
        continue
      }
      try {
        await sendComposedPost(agent, did, { message: content.message, embed: content.embed, ogImageUrl: content.ogImageUrl, rkey: w.post })
      } catch (e) {
        if (gen !== sessionGen || retryable(e)) return
        // The host won't have it: asking again would only be refused again.
        if (milestone) shareStore.markMilestone(did, w.uri, w.event)
        forget()
        pushToast(`Couldn’t share ${cur.value?.name || 'your log'} to Bluesky.`, 'error')
        continue
      }
      if (gen !== sessionGen) return
      if (milestone) shareStore.markMilestone(did, w.uri, w.event)
      forget()
      if (!said.size) pushToast('Shared to Bluesky', 'success', 2500)
      said.add(`${w.uri} ${content.message}`)
    }
  } finally {
    if (gen === sessionGen) _sharing = false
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
  return state.settings?.value?.autoShareEnabled !== false
}
// Haptic feedback on/off (synced via preferences; applied by SettingsSync).
export function setHaptics(enabled) {
  return savePreferences({ haptics: !!enabled })
}
// Metric or imperial (D-24; synced via preferences). set() re-points the
// units viewer from preferences.units before listeners run, so every screen
// re-renders its figures in the new system. Absent, the device's region rules.
export function setUnits(system) {
  if (!SYSTEMS.includes(system)) return Promise.resolve()
  return savePreferences({ units: system })
}
// 12-hour or 24-hour times (D-64; synced, in the private settings where they
// can be kept). set() says it to utils/timeOfDay.js before listeners run, as it
// does the units. Absent, 12-hour.
export function setTimeFormat(format) {
  if (!TIME_FORMATS.includes(format)) return Promise.resolve()
  return savePreferences({ timeFormat: format })
}
// The Bluesky app that profiles and posts open in (D-72; synced, in the private
// settings where they can be kept), or 'ask' for the list each time. Absent,
// the list.
export function setBskyApp(app) {
  if (!isBskyAppChoice(app)) return Promise.resolve()
  return savePreferences({ bskyApp: app })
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
// `opts.note` is the note given with it; with none a day logged again keeps its
// own, and `opts.presetNote` (a quick pick's) is only for a day that has none.
export async function logNumber(tracker, value, opts = {}) {
  if (noAccount()) return { ok: false }
  if (!usesDayRkey(tracker)) return { ok: false } // list/dataset append via addListEntry/addRow
  if (refuseReadOnly(tracker)) return { ok: false }
  // Connected trackers are auto-tracked (read-only); manual logs would be
  // clobbered on the next refresh, so refuse them up front.
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('It logs itself from another app, so there’s nothing to log by hand.')
    return { ok: false }
  }
  const date = opts.date || svc.todayLocalDate()
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(tracker.uri, date)
  const existing = (state.entriesByTracker[tracker.uri] || []).find((x) => x.value?.date === date)
  let next = value
  if (opts.op === 'add') next = (Number(existing?.value?.value) || 0) + value
  // Guardrails: block a day's datapoint that falls outside the tracker's bounds
  // (a hard cap / daily limit) before it ever hits local state or the outbox.
  const guard = checkGuardrail(tracker.value?.entry, next, tracker.value?.scale || 0, tracker.value?.unit, tracker)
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
    // A past day logged again keeps when it was first written: written late, it
    // would lose its XP (leveling.js#LATE_DAYS).
    createdAt: (date !== svc.todayLocalDate() && existing?.value?.createdAt) || nowIso(),
  }
  if (refuseFigures(record)) return { ok: false }
  const note = opts.note || existing?.value?.note || opts.presetNote
  if (note) record.note = note
  // A brand-new day entry (not a re-log / +add on an existing day) is what
  // counts toward the auto-share cadence, so a day's increments don't spam. The
  // prior all-time max (before this entry) drives personal-record detection.
  const priorList = state.entriesByTracker[tracker.uri] || []
  const isNewDay = !priorList.some((x) => x.value?.date === date)
  const prevMaxScaled = allTimeMaxScaled(priorList)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: upsertEntryByDate(state.entriesByTracker[tracker.uri], { rkey, value: record }, date) } })
  persist()
  await enqueuePut(collection, rkey, record)
  maybeAutoShare(tracker, { isNew: isNewDay, rkey, valueScaled: next, prevMaxScaled }).catch(() => {})
  return { ok: true }
}

// Log a tracker's user-defined quick-log preset (value is a scaled integer). An
// optional caller-supplied `note` replaces the day's; the preset's own doesn't.
export function applyPreset(tracker, preset, note) {
  if (!preset || preset.value == null) return Promise.resolve()
  return logNumber(tracker, preset.value, { op: preset.op === 'add' ? 'add' : 'set', note: String(note ?? '').trim(), presetNote: preset.note })
}

// Takes a day out: every record of it, whichever app wrote it (D-59), or the
// next load would bring back what another app had put beside this one's.
// Resolves to the entries it deleted, for an Undo (`restoreEntry` each).
// `opts.own`: only the record this app keeps for the day, for taking back what
// this app wrote and nothing else; what it stood in front of is back in view.
export async function clearDay(tracker, date, { own = false } = {}) {
  if (noAccount()) return []
  if (!usesDayRkey(tracker)) return []
  if (hasConnection(currentTracker(tracker.uri) || tracker)) return []
  const d = date || svc.todayLocalDate()
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(tracker.uri, d)
  // A serialized counter burst on this (tracker,date) has an accumulator seeded
  // from local state; clearing the day resets that base so a later ± tap doesn't
  // resurrect the pre-clear value.
  const key = `${tracker.uri}::${d}`
  _counterState.delete(key)
  const list = state.entriesByTracker[tracker.uri] || []
  const held = list.filter((x) => x.value?.date === d)
  const day = [...held, ...(_dayRest.get(key) || []).filter((x) => !held.some((h) => h.rkey === x.rkey))]
  _dayRest.delete(key)
  const gone = own ? day.filter((x) => x.rkey === rkey) : day
  const left = day.filter((x) => !gone.includes(x))
  const others = list.filter((x) => x.value?.date !== d)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: left.length ? [...others, ...left].sort(byEntryTime) : others } })
  persist()
  // This app's own record goes whether or not one is held here.
  await enqueueDeletes(collection, [...new Set([rkey, ...gone.map((x) => x.rkey).filter(Boolean)])], spaceOf(tracker))
  return gone
}

// Edit an existing datapoint in place: overwrite the day's `value` (a scaled
// integer) and optionally its `note`, keeping the entry on its original date and
// preserving its `createdAt`/`visibility`. Used by the log-history editor. Runs
// the same guardrail check as a fresh log so an edit can't push a day out of
// bounds. `opts.note` (undefined = leave the existing note; '' = clear it).
export async function editDay(tracker, date, value, opts = {}) {
  if (noAccount()) return { ok: false }
  if (!usesDayRkey(tracker)) return { ok: false } // list/dataset pages edit via editListEntry/editRow
  // Connected trackers are auto-tracked; a manual edit would fight the next sync.
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('It logs itself from another app, so there’s nothing to log by hand.')
    return { ok: false }
  }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(tracker.uri, date)
  const existing = (state.entriesByTracker[tracker.uri] || []).find((x) => x.value?.date === date)
  if (!existing && refuseReadOnly(tracker)) return { ok: false } // a day with nothing on it: a log, not an edit
  const guard = checkGuardrail(tracker.value?.entry, value, tracker.value?.scale || 0, tracker.value?.unit, tracker)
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
  if (refuseFigures(record)) return { ok: false }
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
  // The day's note stays under a tap, as its createdAt does.
  const note = opts.note || existing?.value?.note
  if (note) record.note = note
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: upsertEntryByDate(state.entriesByTracker[tracker.uri], { rkey, value: record }, date) } })
  persist()
  await enqueuePut(collection, rkey, record)
  if (isNewDay) maybeAutoShare(tracker, { isNew: true, rkey, valueScaled: value, prevMaxScaled }).catch(() => {})
  return { ok: true, value }
}

export function stepCounter(tracker, delta = 1, opts = {}) {
  if (noAccount()) return Promise.resolve({ ok: false })
  if (!usesDayRkey(tracker)) return Promise.resolve({ ok: false })
  if (refuseReadOnly(tracker)) return Promise.resolve({ ok: false })
  if (hasConnection(currentTracker(tracker.uri) || tracker)) {
    pushToast('It logs itself from another app, so there’s nothing to log by hand.')
    return Promise.resolve({ ok: false })
  }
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
  if (refuseFigures({ value: next })) return Promise.resolve({ ok: false })
  haptic('light')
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
// `wasRunning`: a clock's session, begun while the tracker could be logged to,
// so the free limit never loses it.
export async function addTimeEntry(tracker, { startedAt, endedAt, category, note, durationSeconds, wasRunning = false } = {}) {
  if (noAccount()) return { ok: false }
  if (substrateOf(tracker) !== 'time') return { ok: false }
  if (refuseReadOnly(tracker, { limit: !wasRunning })) return { ok: false }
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
  if (refuseFigures(record)) return { ok: false }
  const pick = String(category || '').trim()
  if (pick) record.choice = pick
  const body = String(note || '').trim()
  if (body) record.note = body
  const list = [...(state.entriesByTracker[tracker.uri] || []), { rkey, value: record }].sort(byEntryTime)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, rkey, record)
  // Every stopped/added session is a fresh datapoint — eligible for auto-share.
  maybeAutoShare(tracker, { isNew: true, rkey }).catch(() => {})
  return { ok: true, rkey }
}

// Edit one session in place (rkey-addressed, like list pages). New start/end
// times re-normalize to full ISO and recompute BOTH the duration `value` and the
// local `date` (the day can move with startedAt). `category`/`note` undefined =
// leave as-is; '' clears.
export async function editTimeEntry(tracker, entry, { startedAt, endedAt, category, note } = {}) {
  if (noAccount()) return { ok: false }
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
  const entriesByTracker = { ...state.entriesByTracker, [tracker.uri]: list }
  // A double stop follows the sessions: an edited start or end can end one.
  set({ entriesByTracker, timerConflicts: findSessionConflicts(entriesByTracker) })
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
  set({ entriesByTracker, timerConflicts: findSessionConflicts(entriesByTracker) })
  persist()
  await enqueueDelete(collection, entry.rkey, spaceOf(tracker))
}

// ---- Running clock (the ONE global timer; a PDS singleton, rkey 'self') --------
// The running session is an app.ethogram.timer record so it syncs across
// devices: start on one device, keep using the app while it runs, continue/stop
// on another. It exists only while running and is deleted on stop/cancel; on stop
// the client turns it into a completed …entry session (addTimeEntry). State is
// mirrored locally (state.runningTimer, in the offline snapshot) for instant UI;
// load() treats the PDS singleton as the source of truth. useClock() feeds the
// header chip / Quick Log banner / entry bars.

// The singleton is a public record and stores the tracker's URI, so a clock on
// a tracker kept in a space never goes there: it would publish the space and
// the tracker. The personal space has a singleton of its own (D-50), and the
// clock of a tracker kept there is written to it, so it syncs like any other;
// such a clock names it (`running.space`). Where this sign-in can't write one
// there yet, and for a tracker in a group's space (a clock is nobody else's),
// it lives in state.runningTimer and on this device alone (persistHere: it
// survives a reload). It is still the one clock: starting any clock stops it,
// and when a load shows another device's, the later start wins and the earlier
// one is committed where the later began (load()#resolveClock). The session
// itself is an ordinary entry, written into the space like any other. The
// shell can say "on this device only" with isLocalClock().
export function isLocalClock(running = state.runningTimer) {
  return isSpaceUri(running?.trackerUri) && !running.space
}
/** Where the clock of `trackerUri` is written: `{ space }` for the personal space, else nothing to add. */
function clockPlace(trackerUri) {
  const space = spaceOfUri(trackerUri)
  return space && space === privateHome(C_.timer) ? { space } : {}
}

// Is a space clock's missing tracker gone for good, rather than not
// loaded yet? Yes once spaces are definitely unavailable, once its space is no
// longer one of the account's, or once the last load read the tracker's own
// collection in that space and the tracker wasn't in it. No while the spaces
// probe has no answer, and no when that read failed (a failed read is not an
// absence: the load kept what it had).
function clockOrphaned(running) {
  const p = parseSpaceUri(running?.trackerUri)
  const space = p?.spaceUri
  const st = getSpaceState()
  if (!space || st.status === 'idle' || st.status === 'checking') return false
  if (!st.supported) return st.reason != null
  if (!allSpaceUris().includes(space)) return st.status === 'ready'
  return !!p.collection && !!_spaceTrackerReads.get(space)?.has(p.collection)
}
// The same for a public tracker the store doesn't have: gone only once the
// last load read its own collection. A failed read keeps the trackers held,
// which on a new device are none.
function publicTrackerGone(uri) {
  const collection = AT_URI_RE.exec(uri || '')?.[2]
  return state.status === 'ready' && (!collection || _trackerReads.has(collection))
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

// Write (or overwrite) the running-clock singleton from a UI-shape running object.
// `over`: a change to it, not its start (putClockChange).
async function putRunningTimer(running, { over = false } = {}) {
  bumpTimerEpoch()
  if (isLocalClock(running)) return
  const collection = svc.TRACKER_COLLECTIONS.timer
  const record = {
    $type: collection,
    tracker: running.trackerUri,
    startedAt: running.startedAt,
    createdAt: running.startedAt,
  }
  if (running.category) record.category = running.category
  if (running.note) record.note = running.note
  await enqueueTimer(record, null, { over, space: running.space || null })
}

// Clear the running clock locally + delete the PDS singleton. (Put→delete on the
// shared did::timer::self key coalesces, so a start+stop while offline nets to a
// delete — correct: the session entry is written separately.)
// A device-local clock (isLocalClock) never wrote the singleton, so it deletes
// nothing: the public record, if any, is another device's running clock.
async function clearRunningTimer() {
  const running = state.runningTimer
  bumpTimerEpoch()
  set({ runningTimer: null })
  persist()
  if (!isLocalClock(running)) await enqueueTimer(null, running)
}

// Queue …timer/self: `record`, or its delete for null, in the public repo or
// (`space`, else where the clock `known` was) the personal space. There is one record
// and every device writes it: a start or a stop sent late, from a device that
// was offline, would replace or delete a clock started elsewhere meanwhile,
// and its time would be lost without a word. So each write names the clocks
// this device knew of (`clocks`, by when they started; `known` is the one that
// was here until now, and stampOps adds the ones of the write it replaces),
// and one the drain finds on the host that isn't among them is dealt with as
// when a load finds two (yieldsToAnotherClock).
function enqueueTimer(record, known = null, { over = false, space = known?.space || null } = {}) {
  const collection = C_.timer
  if (record && refusePrivateLeak(collection, record, null, space)) return Promise.resolve()
  const op = { key: outbox.opKey(did, collection, 'self', space), did, type: record ? 'put' : 'delete', collection, rkey: 'self', space, ts: Date.now(), clocks: known?.startedAt ? [known.startedAt] : [] }
  if (record) op.record = record
  if (record && over) op.over = true
  return enqueue(op)
}
const loadTimer = (space) => (space ? loadPrivateSelf(C_.timer, space) : svc.loadRunningTimer(agent, did))

// Settles a clock on the host this device never knew of, before `op` is sent.
// → true when that clock runs on, so `op` isn't to be sent. A read worth
// trying again throws, and leaves the op queued; one that fails for good
// lets it go as it is, and so does an op from before clocks were named.
async function yieldsToAnotherClock(op) {
  if (op.collection !== C_.timer || !Array.isArray(op.clocks)) return false
  const gen = sessionGen
  let theirs
  try {
    theirs = clockFrom((await loadTimer(op.space))?.value, op.space)
  } catch (e) {
    if (retryable(e)) throw e
    return false
  }
  if (gen !== sessionGen || !theirs || isLocalClock(theirs) || op.clocks.includes(theirs.startedAt)) return false
  // A stop is of the clock that ran here, not of theirs.
  if (op.type !== 'put') return true
  const ours = clockFrom(op.record, op.space)
  if (theirs.startedAt === ours.startedAt) return false
  const [from, to] = [Date.parse(theirs.startedAt), Date.parse(ours.startedAt)]
  if (!Number.isFinite(from) || !Number.isFinite(to)) return false
  // The later start runs, and the earlier one ends where it began.
  if (from < to) {
    const tracker = await clockTracker(theirs)
    // Queued before the clock it is of is gone from the host.
    if (gen === sessionGen) await endUnlessLogged(tracker, theirs, ours.startedAt)
    return false
  }
  const tracker = await clockTracker(ours)
  if (gen === sessionGen) await endUnlessLogged(tracker, ours, theirs.startedAt)
  if (gen !== sessionGen) return false
  letGoOf(ours, theirs)
  return true
}
// Shows the clock the host has (`theirs`, null for none) where `ours` still ran.
function letGoOf(ours, theirs) {
  if (!sameClock(state.runningTimer, ours)) return
  bumpTimerEpoch()
  set({ runningTimer: isLocalClock(theirs) ? null : theirs })
  persist()
}

// A new category or note is a put of the whole clock, for the clock it was
// chosen for only (`over`, enqueueTimer): sent once another device has
// stopped that one, it would bring it back, and over the next one it would
// take its place. A change made before the clock's start has left stays that
// start (stampOps); one made while it was on its way is told by _clockSent.
let _clockSent = null // when the clock this page last put on the host started
const isClockChange = (op) => isTimerOp(op) && op.type === 'put' && (!!op.over || (!!_clockSent && op.record?.startedAt === _clockSent))
// How many times one pass reads and writes a clock that keeps changing on the
// PDS between the read and the put.
const CLOCK_TRIES = 5
// → true once it is written, over the version of that clock it was read as;
// false when the host has no such clock any more: nothing is written, and this
// device lets the clock go, as a load that read that would; null when it can't
// be told in this pass. A read that fails throws, and nothing is written.
async function putClockChange(op, gen) {
  const ours = clockFrom(op.record, op.space)
  for (let i = 0; i < CLOCK_TRIES; i++) {
    const held = await loadTimer(op.space)
    if (gen !== sessionGen || !mayWriteHere(did)) return null
    const theirs = clockFrom(held?.value, op.space)
    if (!sameClock(theirs, ours)) {
      letGoOf(ours, theirs)
      return false
    }
    try {
      // A space's put names no version: the read just above is all there is.
      if (op.space) await spaceSvc.putSpaceRecord(agent, op.space, did, op.collection, op.rkey, op.record)
      else await agent.com.atproto.repo.putRecord({ repo: did, collection: op.collection, rkey: op.rkey, record: op.record, ...(held.cid ? { swapRecord: held.cid } : {}) })
      return true
    } catch (e) {
      if (gen !== sessionGen || !isSwapRefused(e)) throw e
    }
  }
  return null
}

// Start the clock on a tracker. One global timer: if a clock is already running
// (this device or another, via the loaded singleton), stop+commit it first. The
// startedAt captured here is persisted to the PDS so another device can continue.
export async function startClock(tracker, { category, note } = {}) {
  if (noAccount()) return null
  if (!tracker?.uri || refuseReadOnly(tracker)) return null
  const prior = state.runningTimer ? await stopClock() : null
  // If the prior clock couldn't be committed (e.g. archived → kept alive), don't
  // clobber it with a new one.
  if (state.runningTimer) return prior
  const startedAt = nowIso()
  const running = { trackerUri: tracker.uri, startedAt, category: category ?? null, note: note ?? null, ...clockPlace(tracker.uri) }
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
    if (isSpaceUri(running.trackerUri)) {
      if (state.status === 'ready' && clockOrphaned(running)) {
        await clearRunningTimer()
        pushToast('This clock’s tracker is gone, so its session wasn’t saved.', 'info', 4000)
        return null
      }
      pushToast('This clock’s tracker hasn’t loaded yet. Try again in a moment.', 'info', 4000)
      return null
    }
    // Only discard for a genuinely-gone tracker: its session would be lost,
    // on every device.
    if (publicTrackerGone(running.trackerUri)) await clearRunningTimer()
    else if (state.status === 'ready') pushToast('This clock’s tracker hasn’t loaded yet. Try again in a moment.', 'info', 4000)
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
    wasRunning: true,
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

// Put back a clock that startClock stopped, as it was (its startedAt,
// category and note): the check-in's Undo after "Start the clock" stopped
// another tracker's clock. Only when no clock runs. Resolves { ok }.
export async function restoreClock(running) {
  if (noAccount()) return { ok: false }
  if (state.runningTimer || !running?.trackerUri || !Number.isFinite(Date.parse(running.startedAt || ''))) return { ok: false }
  const next = { trackerUri: running.trackerUri, startedAt: running.startedAt, category: running.category ?? null, note: running.note ?? null, ...clockPlace(running.trackerUri) }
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
  putRunningTimer(running, { over: true }).catch(() => {})
}

export function setClockNote(note) {
  if (!state.runningTimer) return
  const running = { ...state.runningTimer, note: note ?? null }
  set({ runningTimer: running })
  persist()
  putRunningTimer(running, { over: true }).catch(() => {})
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
    set({ timerConflicts: findSessionConflicts(state.entriesByTracker) })
    return { ok: false }
  }
  for (const rkey of dropRkeys) {
    const entry = (state.entriesByTracker[trackerUri] || []).find((e) => e.rkey === rkey)
    if (entry) await deleteTimeEntry(tracker, entry)
  }
  set({ timerConflicts: findSessionConflicts(state.entriesByTracker) })
  return { ok: true }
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
  if (noAccount()) return { ok: false }
  const body = String(text || '').trim()
  const pick = String(choice || '').trim()
  if (!body && !pick) return { ok: false } // note-only or choice-only both allowed
  if (refuseReadOnly(tracker)) return { ok: false }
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
  maybeAutoShare(tracker, { isNew: true, rkey }).catch(() => {})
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
//
// Private fields (D-26): a row of a form with a private column is split by
// each column's visibility as it is written (utils/fieldPrivacy.js#splitRow):
// the public entry gets the public and off-your-profile values, the part in
// the personal space the private ones, both through the outbox. The row the
// store keeps is the two joined. Where the part can't go (spaces off here,
// or no personal space yet) a private value is never put in the entry: it
// isn't saved, and a toast names it (the log sheet locks those inputs first).
export async function addRow(tracker, { fields, date, note, images } = {}) {
  if (noAccount()) return { ok: false }
  if (refuseReadOnly(tracker)) return { ok: false }
  const rows = Array.isArray(fields) ? fields.filter((f) => f && f.key != null) : []
  if (!rows.length || refuseFigures(rows)) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = generateRkey()
  const cur = currentTracker(tracker.uri) || tracker
  // No private column: `entryFields` is `rows` itself and there is no part.
  const { entryFields, partFields } = splitRow(cur, rows)
  const record = {
    $type: collection,
    tracker: tracker.uri,
    trackerKind: 'dataset',
    date: date || svc.todayLocalDate(),
    // R15: NO value key for dataset — fields[] carries the data.
    fields: entryFields,
    visibility: tracker.value?.visibility || 'unlisted',
    createdAt: nowIso(),
  }
  const body = String(note || '').trim()
  if (body) record.note = body
  if (Array.isArray(images) && images.length) record.images = images.slice(0, 4)
  let partRow = null
  if (partFields.length) {
    const dest = privatePartSpace()
    const part = dest ? partFor({ rkey, value: record }, partFields, { did, trackerUri: tracker.uri, now: record.createdAt }) : null
    if (part) partRow = partRowFor(dest, rkey, part)
    else {
      sayUnsavedPrivate(unsavedPrivateWords(cur, partFields.map((fv) => fv.key)))
      if (!entryFields.length) return { ok: false }
    }
  }
  if (refusesPublicRow(record, undefined)) return { ok: false }
  const row = partRow ? joinPart({ rkey, value: record }, partRow, cur) : { rkey, value: record }
  const list = [...(state.entriesByTracker[tracker.uri] || []), row].sort(byEntryTime)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list }, ...(partRow ? { entryParts: withPartRow(state.entryParts, partRow) } : {}) })
  persist()
  // The entry and its part in one outbox transaction (enqueueBatch); a new
  // rkey has no part on the host.
  await enqueueBatch([{ type: 'put', collection, rkey, record }, ...(partRow ? [{ type: 'put', collection: C_.entryPart, rkey, record: partRow.value, space: partRow.space, after: true, base: null }] : [])])
  // Every row is a fresh datapoint — eligible for the auto-share cadence.
  maybeAutoShare(tracker, { isNew: true, rkey }).catch(() => {})
  return { ok: true, rkey }
}

// Edit one row in place (rkey-addressed). Never introduces a `value` key.
// A row with a part, or of a form with a private column, is re-split by the
// current visibility (utils/fieldPrivacy.js#resplitRow), starting from the
// STORED public record, never the joined value (which holds private ones):
// the part is put only when its values changed, deleted when the edit leaves
// none, and where it can't be written (spaces off here, or the parts not read
// whole this session) every private value stays exactly where it was.
export async function editRow(tracker, entry, { fields, note } = {}) {
  if (noAccount()) return { ok: false }
  if (!entry?.rkey || refuseFigures(fields)) return { ok: false }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const cur = currentTracker(tracker.uri) || tracker
  const stored = (state.entriesByTracker[tracker.uri] || []).find((e) => e.rkey === entry.rkey)
  const row = splitBaseRow(stored, entry)
  if (row.part || hasPrivateColumns(cur)) return editSplitRow(tracker, cur, entry, stored, row, { fields, note })
  const record = { ...entry.value }
  if (fields !== undefined) {
    record.fields = Array.isArray(fields) ? fields.filter((f) => f && f.key != null) : []
  }
  if (note !== undefined) {
    const body = String(note || '').trim()
    if (body) record.note = body
    else delete record.note
  }
  // A workout's route (D-28, P8.6) rides along as it was stored: an edit
  // never adds, moves or re-trims one (nor drops `auto`, startedAt or
  // endedAt). `priorRoute` lets an old public route stay where it is after
  // routes went private or off; asked before anything changes.
  const priorRoute = storedPublicRoute(stored, row)
  if (record.route !== undefined && refusesPublicRow(record, undefined, priorRoute)) return { ok: false }
  const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === entry.rkey ? { ...e, value: record } : e))
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, entry.rkey, record, null, { priorRoute })
  return { ok: true }
}

async function editSplitRow(tracker, cur, entry, stored, row, { fields, note }) {
  const collection = svc.TRACKER_COLLECTIONS.entry
  const rkey = entry.rkey
  const edited = fields === undefined ? undefined : Array.isArray(fields) ? fields.filter((f) => f && f.key != null) : []
  const space = privatePartSpace()
  const writable = !!space && (row.part != null || state.partsAt != null)
  const priorPart = row.part?.value || null
  let split = resplitRow(cur, edited, row, { writable })
  let nextPart = split.part === 'delete' || split.part === 'none' ? null : row.part || null
  let put = null
  const decidedAway = _partsDecidedAway.delete(`${C_.entryPart}::${rkey}`)
  if (split.part === 'put' && (decidedAway || !(priorPart && sameFieldValue(priorPart.fields, split.partFields)))) {
    put = partFor({ rkey, uri: row.uri, value: publicValueOf(row) }, split.partFields, { did, trackerUri: tracker.uri, prior: priorPart })
    if (put) nextPart = partRowFor(space, rkey, put, row.part?.cid ?? null)
    else {
      // It can't name its public entry: nothing private moves.
      split = resplitRow(cur, edited, row, { writable: false })
      nextPart = row.part || null
    }
  }
  const record = { ...publicValueOf(row) }
  if (edited !== undefined) record.fields = split.entryFields
  if (note !== undefined) {
    const body = String(note || '').trim()
    if (body) record.note = body
    else delete record.note
  }
  // `prior`: the public entry as stored, so a value kept where it was passes.
  // Asked before anything changes: a refused edit leaves the row as it was.
  const prior = storedPublicFields(stored, row)
  const priorRoute = storedPublicRoute(stored, row)
  if (refusesPublicRow(record, prior, priorRoute)) return { ok: false }
  // A private value typed where the part can't be written (spaces off here,
  // or the parts not read yet) stays where it was, and the toast says so,
  // as addRow's does. A held value sent back as it was says nothing.
  const lost = unsavedPrivateKeys(cur, edited, record, nextPart?.value, row)
  if (lost.length) sayUnsavedPrivate(unsavedPrivateWords(cur, lost, space ? 'loading' : 'unavailable'))
  const dropSpace = split.part === 'delete' ? spaceOf(row.part) : null
  const rebuild = (e) => {
    const pub = { ...publicRow(e), value: record }
    return nextPart ? joinPart(pub, nextPart, cur) : pub
  }
  const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === rkey ? rebuild(e) : e))
  const entryParts = put ? withPartRow(state.entryParts, nextPart) : dropSpace ? withoutPartRow(state.entryParts, rkey, dropSpace) : null
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list }, ...(entryParts ? { entryParts } : {}) })
  persist()
  // The entry and its part's put or delete in one outbox transaction
  // (enqueueBatch); the part as the store held it is the host's (`base`).
  // A part put still queued from before, when this edit leaves the part as
  // it was, stays as it is: the drain sends it after this entry put however
  // old it is (drainOrder).
  const partItem = put
    ? { type: 'put', collection: C_.entryPart, rkey, record: put, space, after: true, base: priorPart }
    : dropSpace && isPersonalSpaceUri(dropSpace, did)
      ? { type: 'delete', collection: C_.entryPart, rkey, space: dropSpace, after: true, base: priorPart }
      : null
  await enqueueBatch([{ type: 'put', collection, rkey, record, prior, priorRoute }, ...(partItem ? [partItem] : [])])
  return { ok: true }
}

// Deleting a row deletes its part only when the store holds it (joined into
// the row, or in the parts list): never a blind delete, since an Undo could
// put back only a part this device has seen. A part the store doesn't hold
// (spaces off here, the parts not read whole, or one made on another device
// since) stays where it is: an Undo finds it joined again, and with no Undo
// it is an orphan, private and read by nothing, removed with its tracker.
export async function deleteRow(tracker, entry) {
  if (noAccount()) return
  if (!entry?.rkey) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  const cur = currentTracker(tracker.uri) || tracker
  const stored = (state.entriesByTracker[tracker.uri] || []).find((e) => e.rkey === entry.rkey)
  const part = knownPart(tracker.uri, stored?.part ? stored : entry)
  const partSpace = part && isPersonalSpaceUri(spaceOf(part), did) ? spaceOf(part) : null
  // Only a row the store held (or one carrying its part) stands for what was
  // stored. A row with a public route is remembered too, so its Undo puts
  // that route back even after routes went private or off.
  // The part deleted with it is remembered with it (joined in, when the
  // store held it only in the parts list), so its Undo puts that part back.
  const held = stored || (entry.part ? entry : null)
  const remembered = held && part && !held.part ? joinPart(held, part, cur) : held
  if (held && (part || hasPrivateColumns(cur) || routeVisibility(cur) === 'private' || held.value?.route !== undefined)) rememberDeletedRow(tracker.uri, remembered)
  const entriesByTracker = { ...state.entriesByTracker, [tracker.uri]: (state.entriesByTracker[tracker.uri] || []).filter((e) => e.rkey !== entry.rkey) }
  set(part ? { entriesByTracker, entryParts: withoutPartRow(state.entryParts, entry.rkey, spaceOf(part)) } : { entriesByTracker })
  persist()
  await enqueueBatch([{ type: 'delete', collection, rkey: entry.rkey, space: spaceOf(tracker) }, ...(partSpace ? [{ type: 'delete', collection: C_.entryPart, rkey: entry.rkey, space: partSpace, after: true, base: part.value ?? null }] : [])])
}

// ---- imported workouts and their routes (D-28, P8.6) ----
// A workout's page imports GPX and FIT files (the import sheet parses them
// in memory, utils/routeParse.js#previewWorkouts). Each workout found is a form
// row with a deterministic rkey (route.js#importRkey: the same workout
// always gets the same one, so importing it again upserts, never
// duplicates), `auto: true` (as a connected entry's), `backfill: true` when
// it started more than 48 hours before the import (so an archive never
// floods the feeds), its start and end, the columns the tracker has on, and
// its route as the tracker's routes say: none when they are off, the trimmed
// route in the public entry when Public, the route in the row's private part
// when private (utils/fieldPrivacy.js#splitRow places it); a row imported
// before keeps the route it has where it is. The full track
// never reaches the store: a caller passes only the stored route
// (route.js#storedRoute), and the record copies exactly { polyline, trimmed? }.

// A TID (13 base32-sortable chars, the top bit clear): what an import rkey is.
const TID_RE = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/

/**
 * Where a workout's routes are written now (D-28, P8.6): null (not a
 * workout, routes off, or a tracker in a space: fieldPrivacy.js#routeVisibility),
 * 'public' (the trimmed route in the public entry), 'private' (in the row's
 * part: the personal space can be written here), 'unavailable' (private,
 * and spaces are known not to work here or there is no personal space: no
 * route is saved anywhere) or 'loading' (private, and the space check hasn't
 * settled: an import waits). Reads the tracker as given (a settings draft's
 * routes too); one given by its uri alone is read from the store.
 */
export function routeWriteState(tracker) {
  const cur = tracker?.value ? tracker : (tracker?.uri && currentTracker(tracker.uri)) || tracker
  const rv = routeVisibility(cur)
  if (rv == null) return null
  if (rv === 'public') return 'public'
  if (privatePartSpace()) return 'private'
  return partsUnreachable(getSpaceState()) ? 'unavailable' : 'loading'
}
/** `routeWriteState(tracker)`, re-rendering when the store or the space state changes it. */
export function useRouteWriteState(tracker) {
  const get = () => routeWriteState(tracker)
  return useSyncExternalStore(subscribePartsState, get, get)
}

let _heldRkeys = { source: null, map: new Map() }
/**
 * Every entry rkey the store holds, and the tracker whose row it is
 * (Map<rkey, trackerUri>): entry rkeys are repo-wide, so an import whose
 * rkey another tracker holds is that tracker's workout ("Already in Run").
 * The same Map until the entries change.
 */
export function heldEntryRkeys() {
  const src = state.entriesByTracker
  if (_heldRkeys.source === src) return _heldRkeys.map
  const map = new Map()
  for (const [uri, list] of Object.entries(src || {})) {
    for (const e of Array.isArray(list) ? list : []) if (e?.rkey && !map.has(e.rkey)) map.set(e.rkey, uri)
  }
  _heldRkeys = { source: src, map }
  return map
}

// One imported cell as a workout column stores it ({ key, value }, a whole
// number at the column's scale), or null.
function importCell(fv, keys) {
  if (!fv || typeof fv.key !== 'string' || !keys.has(fv.key)) return null
  return Number.isSafeInteger(fv.value) ? { key: fv.key, value: fv.value } : null
}

/**
 * Import workouts read from files into a workout tracker (D-28 decision 4).
 * `workouts`: [{ rkey (route.js#importRkey), startedAt, endedAt?, fields
 * (workout.js#importFields), route? (route.js#storedRoute, as
 * previewWorkouts gives it; never points) }]. Returns { ok, written: [rkey],
 * skipped: [{ rkey, reason: 'elsewhere' | 'invalid', trackerUri? }], routes:
 * 'kept' | 'none' | 'unavailable' | 'loading' }: 'kept' when every route
 * given was written (in the entry or the part), 'none' when none was given
 * or routes are off, 'unavailable' when routes are private and the part
 * can't be written here (no route anywhere, never a public one), 'loading'
 * when that isn't known yet (nothing is written). One state change and one
 * snapshot for the whole batch; never a post, a haptic or a toast per row.
 * A held row of this tracker keeps its hand-added note, title and photos,
 * its own backfill flag and the route it has stored, where it is (routes
 * already written stay: a re-import after the setting moved never moves or
 * deletes one); an rkey another tracker holds is skipped.
 */
export async function importWorkouts(tracker, workouts, { now = new Date() } = {}) {
  const refused = (routes = 'none') => ({ ok: false, written: [], skipped: [], routes })
  if (noAccount()) return refused()
  if (!tracker?.uri || refuseReadOnly(tracker)) return refused()
  const cur = currentTracker(tracker.uri) || tracker
  if (!isWorkout(cur)) return refused()
  const rv = routeVisibility(cur)
  if (rv === 'private' && routeWriteState(cur) === 'loading') return refused('loading')
  const collection = C_.entry
  const partSpace = privatePartSpace()
  const partWritable = !!partSpace
  const keys = new Set(orderedColumns(cur).map((f) => f?.key).filter(Boolean))
  const holders = heldEntryRkeys()
  const own = state.entriesByTracker[cur.uri] || []
  const writes = []
  const skipped = []
  const seen = new Set()
  const lost = new Set()
  let given = 0
  let kept = 0
  for (const w of Array.isArray(workouts) ? workouts : []) {
    const rkey = w?.rkey
    if (typeof rkey !== 'string' || !TID_RE.test(rkey)) {
      skipped.push({ rkey: typeof rkey === 'string' ? rkey : null, reason: 'invalid' })
      continue
    }
    if (seen.has(rkey)) continue // the same workout twice in one batch: once
    const holder = holders.get(rkey)
    if (holder && holder !== cur.uri) {
      skipped.push({ rkey, reason: 'elsewhere', trackerUri: holder })
      continue
    }
    const times = importTimes({ startedAt: w.startedAt, endedAt: w.endedAt }, { now })
    const fields = []
    for (const fv of Array.isArray(w.fields) ? w.fields : []) {
      const cell = importCell(fv, keys)
      if (cell && !fields.some((f) => f.key === cell.key)) fields.push(cell)
    }
    if (!times || !fields.length) {
      skipped.push({ rkey, reason: 'invalid' })
      continue
    }
    const held = own.find((e) => e.rkey === rkey) || null
    const heldValue = held ? publicValueOf(held) || {} : null
    const kp = knownPart(cur.uri, held || { rkey })
    // Routes already written stay where they are (D-28): a row's stored
    // route (its public entry's, or its known part's) is kept as stored,
    // wherever the routes setting points now, and the file's route is
    // placed by the setting only for a row with none stored. A held row
    // whose part may be there unread (the parts not read this session) may
    // hold one: no route is placed for it, and its part is neither put nor
    // deleted (its private values wait, said as not loaded yet).
    const heldPublicRoute = held ? storedPublicRoute(held) : null
    const heldPartRoute = kp && isRouteShape(kp.value?.route) ? kp.value.route : null
    const partUnknown = !!held && !kp && state.partsAt == null && !partsUnreachable(getSpaceState())
    const route = heldPublicRoute || heldPartRoute || partUnknown ? null : w.route ?? null
    const split = splitRow(cur, fields, { route, partWritable })
    // The record, key for key as the harness fixture writes it.
    const record = { $type: collection, tracker: cur.uri, trackerKind: 'dataset', date: times.date, startedAt: times.startedAt }
    if (times.endedAt) record.endedAt = times.endedAt
    record.fields = split.entryFields
    const entryRoute = heldPublicRoute || split.entryRoute
    if (entryRoute) record.route = entryRoute
    record.visibility = cur.value?.visibility || 'unlisted'
    record.auto = true
    if (held ? heldValue.backfill === true : times.backfill) record.backfill = true
    record.createdAt = times.createdAt
    // What was added by hand to a row imported before stays (never from the
    // file: a GPX name can name a place).
    if (heldValue?.note) record.note = heldValue.note
    if (heldValue?.title) record.title = heldValue.title
    if (Array.isArray(heldValue?.images) && heldValue.images.length) record.images = heldValue.images
    let part = null
    if (partWritable && !partUnknown && (split.partFields.length || split.partRoute || heldPartRoute)) {
      // A new part is dated as its workout; one put again keeps its
      // createdAt and is stamped with the import's time. A part holding a
      // route keeps it (partFor keeps `prior`'s when `route` is left out).
      const routeOpt = heldPartRoute ? {} : { route: split.partRoute ?? null }
      part = partFor({ rkey, value: record }, split.partFields, { did, trackerUri: cur.uri, now: kp ? now : record.createdAt, ...routeOpt, prior: kp?.value })
    }
    const partRow = part ? partRowFor(partSpace, rkey, part, kp && spaceOf(kp) === partSpace ? kp.cid ?? null : null) : null
    // A part this row had that isn't rewritten goes (where parts can be
    // written; elsewhere it is kept as it is), never one holding a route the
    // rewrite doesn't carry. Only a part the store holds is ever deleted, as
    // deleteRow's: one that may be on the host unread (the parts not read
    // this session, or made on another device since) is left where it is,
    // an orphan kept and ignored until this rkey's entry is written again.
    const kpSpace = kp ? spaceOf(kp) : null
    const dropPart = partWritable && kp && (!partRow || kpSpace !== partSpace) && isPersonalSpaceUri(kpSpace, did) && !(heldPartRoute && !partRow?.value?.route) ? kpSpace : null
    const keepPart = !partRow && !dropPart && kp ? kp : null
    if (!record.fields.length && !partRow && !record.route && !keepPart) {
      skipped.push({ rkey, reason: 'invalid' })
      continue
    }
    // Asked before anything changes: the batch writes only what passes.
    const prior = storedPublicFields(held)
    const priorRoute = storedPublicRoute(held)
    if (refusesPublicRow(record, prior, priorRoute)) {
      skipped.push({ rkey, reason: 'invalid' })
      continue
    }
    // Private values with nowhere to go are not saved (never public); a part
    // kept as it is that holds them as read keeps them.
    if (!partRow) {
      for (const fv of split.partFields) {
        if (!(keepPart?.value?.fields || []).some((k) => k?.key === fv.key && cellOf(k) === cellOf(fv))) lost.add(fv.key)
      }
    }
    const base = held ? { ...publicRow(held), value: record } : { rkey, value: record }
    const row = partRow ? joinPart(base, partRow, cur) : keepPart ? joinPart(base, keepPart, cur) : base
    if (w.route != null) {
      given++
      if (record.route || part?.route) kept++
    }
    seen.add(rkey)
    writes.push({ rkey, record, row, partRow, dropPart, prior, priorRoute, base: kp?.value ?? null })
  }
  const routes = rv == null ? 'none' : rv === 'private' && !partWritable ? 'unavailable' : given && kept === given ? 'kept' : 'none'
  // Where the part can be written, a value is lost only while a held row's
  // part waits to be read; elsewhere the private space isn't available here.
  if (lost.size) sayUnsavedPrivate(unsavedPrivateWords(cur, [...lost], partWritable ? 'loading' : 'unavailable'))
  if (!writes.length) return { ok: false, written: [], skipped, routes }
  const byRkey = new Map(writes.map((x) => [x.rkey, x.row]))
  const list = [...own.filter((e) => !byRkey.has(e.rkey)), ...byRkey.values()].sort(byEntryTime)
  let entryParts = state.entryParts
  for (const x of writes) {
    if (x.dropPart) entryParts = withoutPartRow(entryParts, x.rkey, x.dropPart)
    if (x.partRow) entryParts = withPartRow(entryParts, x.partRow)
  }
  set({ entriesByTracker: { ...state.entriesByTracker, [cur.uri]: list }, ...(entryParts !== state.entryParts ? { entryParts } : {}) })
  persist()
  // One outbox transaction: each entry, then (a millisecond later) its part
  // put, or the stale part it held deleted, the part held its `base`.
  const items = []
  for (const x of writes) {
    items.push({ type: 'put', collection, rkey: x.rkey, record: x.record, prior: x.prior, priorRoute: x.priorRoute })
    if (x.partRow) items.push({ type: 'put', collection: C_.entryPart, rkey: x.rkey, record: x.partRow.value, space: x.partRow.space, after: true, base: x.base })
    if (x.dropPart) items.push({ type: 'delete', collection: C_.entryPart, rkey: x.rkey, space: x.dropPart, after: true, base: x.base })
  }
  await enqueueBatch(items)
  return { ok: true, written: writes.map((x) => x.rkey), skipped, routes }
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
  if (refuseReadOnly(tracker)) return { ok: false }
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
  const record = withRounds(tracker, cur, rounds)
  if (refuseFigures(record)) return { ok: false }
  await putGameSession(tracker, session.rkey, record)
  return { ok: true }
}

// Edit one round in place (index-addressed).
export async function editGameRound(tracker, session, index, round) {
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const rounds = (cur.value.rounds || []).map((r, i) => (i === index ? { index: i, ...normalizeRound(round) } : r))
  const record = withRounds(tracker, cur, rounds)
  if (refuseFigures(record)) return { ok: false }
  await putGameSession(tracker, session.rkey, record)
  return { ok: true }
}

// Delete one round, re-indexing the remainder.
export async function deleteGameRound(tracker, session, index) {
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const rounds = (cur.value.rounds || []).filter((_, i) => i !== index).map((r, i) => ({ ...r, index: i }))
  await putGameSession(tracker, session.rkey, withRounds(tracker, cur, rounds))
  return { ok: true }
}

// End a match: stamp endedAt + result (derived unless manual/none or explicit),
// then fire the auto-share cadence (a finished match is the shareable datapoint).
export async function endGameSession(tracker, session, { result } = {}) {
  const cur = currentSession(tracker.uri, session.rkey)
  if (!cur) return { ok: false }
  const record = stampResult(tracker, withGameTotal(tracker, { ...cur.value, endedAt: nowIso() }), result)
  await putGameSession(tracker, session.rkey, record)
  maybeAutoShare(tracker, { isNew: true, rkey: session.rkey }).catch(() => {})
  return { ok: true }
}

// Correct a finished match's result by hand (a mis-tapped Won): only the
// result changes. Unlike endGameSession it keeps endedAt and the day and
// never auto-shares, since a correction is not a new match. A result that
// isn't win/loss/draw clears it. → { ok }
export async function setGameResult(tracker, session, result) {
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
  if (refuseReadOnly(tracker)) return { ok: false }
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
  if (refuseFigures(record)) return { ok: false }
  await putGameSession(tracker, rkey, record)
  maybeAutoShare(tracker, { isNew: true, rkey }).catch(() => {})
  return { ok: true, rkey }
}

// Undo a list/dataset entry deletion: re-add the exact record (same rkey + value)
// and re-enqueue a put. The outbox coalesces by did::collection::rkey, so a restore
// that races the pending delete resolves to the put (record kept); after a flush it
// simply re-creates it. No-ops if the entry is somehow already back.
// A form row with a private part (D-26) is restored as both records exactly
// as they were stored (never re-split): the public entry and the part, back
// in the personal space it came from.
export async function restoreEntry(tracker, entry) {
  if (noAccount()) return
  if (!entry?.rkey || !entry.value) return
  const collection = svc.TRACKER_COLLECTIONS.entry
  const list = state.entriesByTracker[tracker.uri] || []
  if (list.some((e) => e.rkey === entry.rkey)) return
  const cur = currentTracker(tracker.uri) || tracker
  const remembered = _deletedRows.get(`${tracker.uri}::${entry.rkey}`) || null
  if (entry.part || remembered?.part || (entry.value.trackerKind === 'dataset' && hasPrivateColumns(cur))) return restoreSplitRow(tracker, entry, remembered, list)
  // A workout's public route (D-28, P8.6) comes back as it was stored: the
  // remembered row's is its `priorRoute`, so an Undo passes after routes
  // went private or off. Asked before anything changes.
  const priorRoute = storedPublicRoute(remembered, entry)
  if (entry.value.route !== undefined && refusesPublicRow(entry.value, undefined, priorRoute)) return
  const next = [...list, entry].sort(byEntryTime)
  const entriesByTracker = { ...state.entriesByTracker, [tracker.uri]: next }
  // A restored time session may bring a double stop back (its card, not its toast).
  const timed = entry.value?.trackerKind === 'time'
  set(timed ? { entriesByTracker, timerConflicts: findSessionConflicts(entriesByTracker) } : { entriesByTracker })
  persist()
  await enqueuePut(collection, entry.rkey, entry.value, null, { priorRoute })
}
async function restoreSplitRow(tracker, entry, remembered, list) {
  const collection = svc.TRACKER_COLLECTIONS.entry
  // The row as the store held it when it was deleted, only when that is the
  // version being put back (an Undo of that delete). A check-in's revert of
  // an edit deletes the edited row and restores the one from before it: that
  // is `entry`, never the remembered edit.
  let row = entry.part ? entry : isRememberedVersion(remembered, entry) ? remembered : entry
  // What was stored is what comes back: the backstop's `prior` is the public
  // fields of the version put back when it carries its part (exact), else of
  // the row the store last held. Asked before anything changes.
  let prior = storedPublicFields(row.part ? row : remembered, row)
  let priorRoute = storedPublicRoute(row.part ? row : remembered, row)
  if (refusesPublicRow(publicValueOf(row), prior, priorRoute)) {
    // That version would publish a private value, so it isn't put back. The
    // row comes back as the store last held it instead (its own public
    // fields its prior), so a refused Undo or revert never loses the row.
    if (!remembered || row === remembered) return { ok: false }
    row = remembered
    prior = storedPublicFields(remembered, row)
    priorRoute = storedPublicRoute(remembered, row)
  }
  const { entry: publicRecord, part } = unjoinRow(row)
  const partSpace = part ? spaceOf(row.part) : null
  const partRow = part && isPersonalSpaceUri(partSpace, did) ? partRowFor(partSpace, entry.rkey, part, row.part.cid ?? null) : null
  const next = [...list, row].sort(byEntryTime)
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: next }, ...(partRow ? { entryParts: withPartRow(state.entryParts, partRow) } : {}) })
  persist()
  // Back where it was stored, in one outbox transaction (the backstop refuses
  // a part anywhere but the personal space). With the delete still queued
  // the part's versions go on from its op; else the host has none.
  await enqueueBatch([{ type: 'put', collection, rkey: entry.rkey, record: publicRecord, prior, priorRoute }, ...(part ? [{ type: 'put', collection: C_.entryPart, rkey: entry.rkey, record: part, space: partSpace, after: true, base: null }] : [])])
  return { ok: true }
}
// Flip a single entry's discoverability. Setting 'unlisted' hides just this one
// from the feeds and your profile without deleting it or touching the tracker's
// other entries. 'public' shows it only while its tracker is public too (D-38).
// Substrate-agnostic: every entry is the same …entry collection.
//
// A form row with a part, or of a form with a private column (D-26), puts its
// STORED public record with the new visibility (never the joined value), and
// its part stays as it is; the store keeps the joined row.
export async function setEntryVisibility(tracker, entry, visibility) {
  if (noAccount()) return { ok: false }
  if (!entry?.rkey || !entry.value) return { ok: false }
  const vis = visibility === 'public' ? 'public' : 'unlisted'
  const cur = currentTracker(tracker.uri) || tracker
  const stored = (state.entriesByTracker[tracker.uri] || []).find((e) => e.rkey === entry.rkey)
  const row = splitBaseRow(stored, entry)
  if (row.part || hasPrivateColumns(cur)) {
    const pub = publicValueOf(row)
    if ((pub?.visibility || 'unlisted') === vis) return { ok: true }
    const record = { ...pub, visibility: vis }
    // Asked before anything changes: a refused flip leaves the row as it was.
    const prior = storedPublicFields(stored, row)
    const priorRoute = storedPublicRoute(stored, row)
    if (refusesPublicRow(record, prior, priorRoute)) return { ok: false }
    const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === entry.rkey ? { ...e, value: { ...e.value, visibility: vis } } : e))
    set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
    persist()
    await enqueuePut(svc.TRACKER_COLLECTIONS.entry, entry.rkey, record, null, { prior, priorRoute })
    return { ok: true }
  }
  if ((entry.value.visibility || 'unlisted') === vis) return { ok: true }
  const collection = svc.TRACKER_COLLECTIONS.entry
  const record = { ...entry.value, visibility: vis }
  // A workout's stored public route (D-28, P8.6) stays as it was.
  const priorRoute = storedPublicRoute(stored, row)
  if (record.route !== undefined && refusesPublicRow(record, undefined, priorRoute)) return { ok: false }
  const list = (state.entriesByTracker[tracker.uri] || []).map((e) => (e.rkey === entry.rkey ? { ...e, value: record } : e))
  set({ entriesByTracker: { ...state.entriesByTracker, [tracker.uri]: list } })
  persist()
  await enqueuePut(collection, entry.rkey, record, null, { priorRoute })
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
  const collection = svc.TRACKER_COLLECTIONS.project
  const space = spaceOf(tracker)
  const record = { ...tracker.value, milestones: stripLinkedDone(keepReachableLinks(milestones, space)), $type: collection, updatedAt: nowIso() }
  set({ trackers: state.trackers.map((t) => (t.uri === tracker.uri ? { ...t, value: record } : t)) })
  persist()
  return enqueuePut(collection, tracker.rkey, record, space)
}
function refuseLink(project, trackerUri) {
  if (canReference(spaceOf(project), trackerUri)) return false
  pushToast(LEAK_REFUSED.milestone, 'error')
  return true
}
// Toggle a MANUAL milestone's completion. Refuses LINKED rows — their completion
// is derived from the linked tracker's goal and must never be hand-set.
export function toggleMilestone(tracker, milestoneId) {
  if (noAccount()) return Promise.resolve({ ok: false })
  const cur = currentTracker(tracker.uri) || tracker
  // An archived project is read only, like every archived tracker's logging.
  if (refuseReadOnly(cur)) return Promise.resolve({ ok: false })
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
  if (becomingDone) maybeAutoShareMilestone(cur, milestoneId).catch(() => {})
  return res
}
export function addMilestone(tracker, title) {
  const cur = currentTracker(tracker.uri) || tracker
  const ms = [...(cur.value.milestones || []), { id: generateRkey(), title, done: false, order: nextStepOrder(cur.value.milestones) }]
  return putProject(cur, ms)
}
// Add a LINKED milestone: completion tracks another tracker's goal, so NO `done`
// is stored (putProject strips it anyway; we simply never set it).
export function addLinkedMilestone(tracker, { trackerUri, title }) {
  if (!trackerUri) return Promise.resolve({ ok: false })
  const cur = currentTracker(tracker.uri) || tracker
  if (refuseLink(cur, trackerUri)) return Promise.resolve({ ok: false })
  const ms = [...(cur.value.milestones || []), { id: generateRkey(), title, trackerUri, order: nextStepOrder(cur.value.milestones) }]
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
    // A goal over a private column waits for the parts (D-26): never "done"
    // from the public values alone (utils/project.js#resolveMilestones).
    const held = goalHeld(linkedTracker, entries)
    const goalStatus = deriveGoalStatus(linkedTracker, held ? null : entries)
    const indeterminate = !!goalStatus?.indeterminate
    const met = goalStatus?.met === true
    // met:null with data loaded (no goal / archived-away goal) ⇒ broken link.
    const broken = !indeterminate && goalStatus?.met == null
    const row = { ...m, done: met, linked: true, goalStatus, broken, indeterminate }
    if (held) row.held = held
    return row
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
 * null, and a toast, where the free limits leave no room for one (D-43), unless
 * `opts.free`: it is for someone else's challenge, which counts toward none.
 */
export async function createTracker(substrate, fields, opts = {}) {
  if (noAccount() || (!opts.free && refuseFull())) return null
  const collection = svc.TRACKER_COLLECTIONS[substrate]
  const space = opts.space || null
  const rkey = generateRkey()
  const t0 = nowIso()
  // Units (D-24, P8.1 rule 3): a measure only where it measures, with its base
  // unit and scale, whoever built the fields (a copy, a clone, a seed).
  // Private fields (D-26): a column's visibility only where it means
  // something (a form outside a space), never 'public' (absent means it).
  // Routes (D-28, P8.6): kept only on a workout outside a space, as exactly
  // { visibility } (utils/workout.js#cleanRoutes; deletes only).
  const record = cleanRoutes(substrate, { $type: collection, ...cleanFieldPrivacy(substrate, cleanMeasure(substrate, fields), { inSpace: !!space }), createdAt: t0, updatedAt: t0 }, { inSpace: !!space })
  // No visibility from the caller → the account's default (D-6), Public until
  // it is changed. A caller that passes one (a challenge clone is always
  // public) keeps it. A health tracker has no default: every flow asks first,
  // so one that got here unasked stays off the profile (D-35).
  if (record.visibility === undefined) record.visibility = isHealthRecord(record) ? 'unlisted' : getDefaultVisibility()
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
    const def = state.settings?.value?.defaultEngagement
    if (def && def !== 'everyone') record.engagement = def
  }
  if (refuseFigures(record)) return null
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
// A health one asks before it gets here (app/overlays.js#askWhoCanSee): the
// answers are `opts.visibility` and `opts.heart`, a workout's heart rate
// columns, which are never copied Public without one (D-35). Your own copied
// with neither (Duplicate) is never more visible than the original.
// Entries/milestone-done state are the owner's history, so config carries over
// but a copied project resets MANUAL milestones to not-done and strips any
// stored done off LINKED milestones (their completion re-derives from the
// linked tracker).
export async function copyTracker(substrate, record, source, opts = {}) {
  // What the original reached is its own (D-46): the copy starts with nothing.
  const { $type, createdAt, updatedAt, archivedAt, reached, visibility: sourceVisibility, ...rest } = record || {}
  let fields = { ...rest }
  const foreign = !!source?.did && source.did !== did
  if (opts.visibility) fields.visibility = opts.visibility === 'public' ? 'public' : 'unlisted'
  else if (!foreign && sourceVisibility !== 'public') fields.visibility = 'unlisted'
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
    // Which publications it counts are its owner's (D-79): someone else's copy
    // counts every one of theirs.
    fields.connection = { ...(foreign ? withoutPublications(fields.connection) : fields.connection), connectedAt: nowIso() }
    delete fields.connection.backfilledAt
  }
  // A goal's plan (D-30) starts when the copy does: the copy has none of the
  // original's entries, so the same plan runs from today, its date and
  // checkpoints moved with it (goalPace#restartedGoal: "24 books from 1 Jan
  // to 31 Dec" copied on 17 Dec runs to 16 Dec next year). A start with no
  // plan is today's. `opts.now`: the clock of the page that asked, else this one.
  const now = opts.now || new Date()
  if (fields.goal && hasPlan({ substrate, value: fields }, fields.goal)) {
    fields.goal = restartedGoal({ substrate, value: { ...fields, createdAt } }, { now })
  } else if (fields.goal?.startDate) fields.goal = { ...fields.goal, startDate: dayStamp(svc.todayLocalDate(now)) }
  if (source?.uri) {
    fields.source = { uri: source.uri }
    if (source.did) fields.source.did = source.did
    if (source.handle) fields.source.handle = source.handle
  }
  // A workout's routes setting (D-28, P8.6) is its owner's: Track this too
  // (someone else's tracker) starts with routes off, as a challenge's clone
  // does; Duplicate (your own) keeps it.
  if (foreign && 'routes' in fields) delete fields.routes
  // So is how its tile is drawn on their board (D-58).
  if (foreign) delete fields.tile
  // A copy is a new tracker: it goes where new ones do, whoever's it was (D-80).
  delete fields.position
  // Nor is a copy linked to Apple Health until its owner links it (docs/ios/port/25).
  delete fields.health
  fields = withHeartVisibility(fields, opts.heart)
  // `opts.space` sends the copy to the same permissioned repo as its original.
  // Duplicating a track saved in a space must not quietly produce a PUBLIC
  // track with the same name, unit and schema on the firehose.
  return createTracker(substrate, fields, { space: opts.space })
}

// `false` when it was refused (refuseFigures), and nothing was changed.
export async function updateTracker(tracker, fields) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS[substrateOf(tracker)]
  const cur = currentTracker(tracker.uri) || tracker
  // Units (D-24, P8.1 rule 3): connecting a tracker, or making an amount a
  // counter, toggle or rating, drops its measure (a connection's figures are
  // in the source's own units); a free-text record comes back as it was.
  const substrate = substrateOf(cur) || substrateOf(tracker)
  const space = spaceOf(cur)
  // Private fields (D-26), as in createTracker: deletes only.
  let record = cleanFieldPrivacy(substrate, cleanMeasure(substrate, { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }), { inSpace: !!space })
  if ('prompt' in fields) cleanPrompt(record)
  // A form's entry mode is fixed at create (D-28): a workout stays one and a
  // plain form never becomes one, whatever an update says (its settings never
  // offer it: trackerForm.js#locksFor).
  if (substrate === 'dataset' && 'entryMode' in fields) {
    if (cur.value?.entryMode === undefined) delete record.entryMode
    else record.entryMode = cur.value.entryMode
  }
  // Routes (D-28, P8.6), after that lock: kept only on a workout outside a
  // space; turning them off (`routes: undefined`) leaves no `routes` key at
  // all (an undefined key would ride the outbox op: IndexedDB keeps it).
  record = cleanRoutes(substrate, record, { inSpace: !!space })
  // The leak rule, as in createTracker.
  if (record.source?.uri && !canReference(space, record.source.uri)) delete record.source
  if ('milestones' in fields && Array.isArray(record.milestones)) record.milestones = stripLinkedDone(keepReachableLinks(record.milestones, space))
  if (refuseFigures(record)) return false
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
/**
 * Writes down what a tracker has reached (D-46: utils/reached.js works it out,
 * app/effects/GoalWatcher.jsx asks). `updatedAt` stays as it was: the trackers
 * load in its order, and reaching a goal isn't an edit that should move one.
 */
export async function recordReached(uri, reached) {
  const cur = noAccount() ? null : currentTracker(uri)
  if (!cur) return
  const { reached: _was, ...rest } = cur.value
  const record = reached.length ? { ...rest, reached } : rest
  set({ trackers: state.trackers.map((t) => (t.uri === uri ? { ...t, value: record } : t)) })
  persist()
  await enqueuePut(svc.TRACKER_COLLECTIONS[substrateOf(cur)], cur.rkey, record, spaceOf(cur))
}
/**
 * How the tracker's tile on the board is drawn (D-58: utils/tileViews.js says
 * which pictures there are); '' goes back to the one it starts with, and the
 * record then says nothing. `updatedAt` stays as it was, as for what was
 * reached: choosing a picture must not move the tile being looked at.
 */
export async function setTileView(uri, view) {
  const cur = noAccount() ? null : currentTracker(uri)
  if (!cur || (cur.value?.tile || '') === (view || '')) return
  const { tile: _was, ...rest } = cur.value
  const record = view ? { ...rest, tile: view } : rest
  set({ trackers: state.trackers.map((t) => (t.uri === uri ? { ...t, value: record } : t)) })
  persist()
  await enqueuePut(svc.TRACKER_COLLECTIONS[substrateOf(cur)], cur.rkey, record, spaceOf(cur))
}
/**
 * The order the owner put some of their trackers in (D-80), after `moved` was
 * taken to its place among them: `uris` is the whole run as it is drawn, the
 * trackers in no area or no check-in. utils/trackerOrder.js says which of them
 * need a new `position`, and those go to the host in one batch. An edit of
 * none of them: `updatedAt` stays, as for a tile's picture.
 */
export async function arrangeTrackers(uris, moved) {
  if (noAccount()) return
  const run = uris.map(currentTracker).filter(Boolean)
  const put = new Map(positionsFor(run, moved).map((x) => [x.uri, { ...currentTracker(x.uri).value, position: x.position }]))
  if (!put.size) return
  set({ trackers: state.trackers.map((t) => (put.has(t.uri) ? { ...t, value: put.get(t.uri) } : t)) })
  persist()
  const written = run.filter((t) => put.has(t.uri))
  await enqueueBatch(written.map((t) => ({ type: 'put', collection: svc.TRACKER_COLLECTIONS[substrateOf(t)], rkey: t.rkey, record: put.get(t.uri), space: spaceOf(t) })))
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
// Archive or unarchive, which needs room under the free limits (D-43). → { ok }
export async function toggleArchive(tracker) {
  if (noAccount()) return { ok: false }
  const archived = !!tracker.value?.archivedAt
  if (archived && refuseFull()) return { ok: false }
  await updateTracker(tracker, { archivedAt: archived ? undefined : nowIso() })
  return { ok: true }
}

// ---- auto-tracking (connect a foreign collection as the data source) ----
// Save the connection config onto the tracker record, then immediately derive
// its entries from the source collection so the UI fills in without a reload.
export async function connectTracker(tracker, connection) {
  // Editing an existing connection keeps its original connectedAt — re-stamping
  // would shift the forward-sync window and strand already-derived entries.
  const prev = (currentTracker(tracker.uri) || tracker).value?.connection
  const same = !!prev?.collection && sourceKey(prev) === sourceKey(connection)
  const connectedAt = same && prev?.connectedAt ? prev.connectedAt : nowIso()
  const conn = { ...connection, connectedAt }
  // The days before connectedAt are still the ones an import brought in.
  if (same && prev?.backfilledAt && !conn.backfilledAt) conn.backfilledAt = prev.backfilledAt
  if (prev?.collection && connectionDefinition(prev) !== connectionDefinition(conn)) _recount.add(tracker.uri)
  await updateTracker(tracker, { connection: conn })
  await refreshConnection(tracker) // reads the freshly-updated tracker from state
}
// Stop auto-tracking. The already-materialized entries are real logs, so we keep
// them (manual logging re-enables and the user can edit/delete them from now on);
// only the connection config is removed so no further sync runs.
export async function disconnectTracker(tracker) {
  _recount.delete(tracker.uri)
  await updateTracker(tracker, { connection: undefined })
}
export function setVisibility(tracker, visibility) {
  return updateTracker(tracker, { visibility })
}

export async function deleteTracker(tracker) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS[substrateOf(tracker)]
  const space = spaceOf(tracker)
  const entries = state.entriesByTracker[tracker.uri] || []
  const nextE = { ...state.entriesByTracker }
  delete nextE[tracker.uri]
  // Its rows' private parts (D-26) go too, orphans included: every part that
  // names it, and any joined in; while the parts aren't read whole this
  // session, a blind delete for each other row of a form with a private
  // column, or of a workout whose routes are private (D-28), one that isn't
  // there being no failure.
  const cur = currentTracker(tracker.uri) || tracker
  const parts = new Map() // space -> Set of rkeys
  const addPart = (sp, rkey) => {
    if (!rkey || !isPersonalSpaceUri(sp, did)) return
    if (!parts.has(sp)) parts.set(sp, new Set())
    parts.get(sp).add(rkey)
  }
  const ownParts = (state.entryParts || []).filter((p) => p?.value?.tracker === tracker.uri)
  for (const p of ownParts) addPart(spaceOf(p), partRkey(p))
  for (const e of entries) if (e?.part) addPart(spaceOf(e.part), e.rkey)
  _recount.delete(tracker.uri)
  const blind = !space && writesParts(cur) && state.partsAt == null ? privatePartSpace() : null
  if (blind) for (const e of entries) if (!e?.part) addPart(blind, e.rkey)
  set({ trackers: state.trackers.filter((t) => t.uri !== tracker.uri), entriesByTracker: nextE, ...(ownParts.length ? { entryParts: state.entryParts.filter((p) => !ownParts.includes(p)) } : {}) })
  persist()
  forgetRefused(tracker.uri)
  // A clock running on it has nowhere to commit: cancel it.
  if (state.runningTimer?.trackerUri === tracker.uri) await clearRunningTimer()
  // Also delete the tracker's entry records — they're world-readable PDS records
  // that would otherwise orphan in the repo (and keep resurfacing on reload).
  // One bulk transaction, the tracker's own delete first in it and the parts'
  // riding with their entries' (each part held its `base`): per-op enqueues
  // would be O(N) IDB round-trips, and an app closed between two of them would
  // leave entries whose tracker is gone, which nothing deletes.
  const heldPart = new Map()
  for (const p of ownParts) heldPart.set(`${spaceOf(p)}::${partRkey(p)}`, p.value)
  for (const e of entries) if (e?.part?.value) heldPart.set(`${spaceOf(e.part)}::${e.rkey}`, e.part.value)
  const items = [{ type: 'delete', collection, rkey: tracker.rkey, space }]
  for (const e of entries) if (e?.rkey) items.push({ type: 'delete', collection: C_.entry, rkey: e.rkey, space, after: 1 })
  for (const [sp, rkeys] of parts) {
    for (const rkey of rkeys) {
      const base = heldPart.get(`${sp}::${rkey}`)
      items.push({ type: 'delete', collection: C_.entryPart, rkey, space: sp, after: 2, ...(base ? { base } : {}) })
    }
  }
  await enqueueBatch(items)
  // Drop the deleted tracker from any folder that referenced it: from every
  // area whose joined order holds it (so one kept in the personal space is
  // found through its area's part, D-27), and from a folder in a space as
  // before.
  const affected = state.folders.filter((f) => spaceOf(f) && (f.value?.members || []).includes(tracker.uri))
  for (const f of affected) {
    await updateFolder(f, { members: (f.value?.members || []).filter((m) => m !== tracker.uri) })
  }
  await dropFromAreas(tracker.uri)
  // And from every check-in that asked about it (one write of the setup record).
  // Past occurrences keep the URI: they're history. A setup that can't be read
  // keeps it too; the check-in skips a missing tracker when it asks.
  const list = (await confirmSingleton('checkinSetup')) ? checkinList() : []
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
  if (kept.length < list.length) pushToast(LEAK_REFUSED.folder, 'error')
  return kept
}

// Areas (D-27): a public folder of this account's, never a group's
// descriptor or another folder kept in a space. Its members are written
// through writeArea, which splits them between the folder and its private
// part (utils/areas.js#splitMembers); every other folder keeps the raw path.
const AREA_NAME_MAX = 100 // graphemes (the folder lexicon's name)
const AREA_NAME_BYTES = 200
const AREA_DESCRIPTION_MAX = 1000 // graphemes (the folder lexicon's description)
const AREA_DESCRIPTION_BYTES = 2000
const isArea = (folder) => !!folder && !spaceOf(folder) && isAreaFolder(folder, { did })
const folderRkeyOf = (f) => f?.rkey || rkeyOfUri(f?.uri)
const uriList = (list) => [...new Set((Array.isArray(list) ? list : []).filter((u) => typeof u === 'string' && u))]
const sameList = (a, b) => a.length === b.length && a.every((x, i) => x === b[i])
const inPersonalSpace = (uri) => isSpaceUri(uri) && isPersonalSpaceUri(spaceOfUri(uri), did)
const trackerNamesOf = (uris) => uris.map((u) => String(currentTracker(u)?.value?.name || '').trim())
// An area's name and description held to the lexicon (trimmed; an empty
// description is no description). A name that trims to nothing keeps the
// one the folder has.
function areaDetails(fields) {
  const out = { ...fields }
  if ('name' in out) {
    const name = typeof out.name === 'string' ? clampToLexicon(out.name.trim(), AREA_NAME_MAX, AREA_NAME_BYTES).trim() : ''
    if (name) out.name = name
    else delete out.name
  }
  if ('description' in out) {
    const text = typeof out.description === 'string' ? clampToLexicon(out.description.trim(), AREA_DESCRIPTION_MAX, AREA_DESCRIPTION_BYTES).trim() : ''
    out.description = text || undefined
  }
  return out
}
const withoutUndefined = (record) => {
  for (const k of Object.keys(record)) if (record[k] === undefined) delete record[k]
  return record
}
// What an edit of an area starts from: its joined order (areaMembersOf). Before
// a whole load this session, a member the store doesn't hold may only be
// unread, so the order is the join alone, nothing dropped (rule 9).
function editableOrder(folder) {
  if (state.loadedAt == null) return joinedOrder(folder, folderPartOf(folder))
  return areaMembersOf(folder).order
}
/** The order an edit of an area starts from, for a screen that moves one of its members (D-80). */
export function areaOrderOf(folder) {
  return editableOrder(currentFolder(folder?.uri) || folder)
}
// A folder's members as its record lists them.
const rawMembersOf = (f) => (Array.isArray(f?.value?.members) ? f.value.members : [])
// An area with no private part held whose folder names no space: the store's
// own edits of its members (a tracker's areas, a delete's cascade) take the
// raw path, so it is written exactly as a folder always was (a member the
// store doesn't hold, or one that is neither a tracker nor a challenge, keeps
// its place). The area page's edits start from the join (useArea).
const isPlainArea = (f) => !folderPartOf(f) && !rawMembersOf(f).some((u) => isSpaceUri(u))

// Take `uri` (a tracker or a challenge) out of every area holding it (D-27;
// one kept in the personal space is found through its area's part): a plain
// area by its raw members, filtered as a folder always was; any other
// through setAreaMembers' split.
async function dropFromAreas(uri) {
  for (const f of areasContaining(uri)) {
    const cur = currentFolder(f.uri) || f
    if (isPlainArea(cur)) await writeFolderRaw(cur, { members: rawMembersOf(cur).filter((m) => m !== uri) })
    else await setAreaMembers(cur, editableOrder(cur).filter((m) => m !== uri))
  }
}

// Folders are created in the public repo (a group's descriptor folder is
// written into its space by spaceService). `fields.members` is the whole
// order: a member kept in the personal space goes in the area's private part
// (D-27), put with the folder (a new rkey has no part on any other device, so
// nothing waits), and the folder lists the public ones. With none, the record
// is exactly what a folder always was.
export async function createFolder(fields = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.folder
  const rkey = generateRkey()
  const t0 = nowIso()
  const uri = svc.buildAtUri(did, collection, rkey)
  const record = { $type: collection, visibility: 'unlisted', members: [], ...fields, createdAt: t0, updatedAt: t0 }
  const list = Array.isArray(record.members) ? record.members : []
  let partRow = null
  if (!list.some((u) => isSpaceUri(u))) record.members = reachableMembers(record.members, null)
  else {
    const partSpace = privatePartSpace()
    const split = splitMembers(uriList(list), { partSpace })
    record.members = split.folderMembers
    sayAreaLeftOut(split.dropped.filter((u) => !inPersonalSpace(u)), split.dropped.filter(inPersonalSpace), 'unavailable')
    if (split.part === 'put') {
      const value = folderPartFor(uri, split.partMembers, { now: t0 })
      if (value) partRow = { uri: folderPartUri(partSpace, uri), cid: null, rkey, space: partSpace, value }
    }
  }
  // The leak rule's backstop, asked before anything changes (a writer that
  // put a space URI in another field): nothing is kept or queued.
  if (refusesPublicFolder(record, rkey)) return null
  const folder = { uri, cid: null, rkey, value: record }
  set({ folders: [folder, ...state.folders], ...(partRow ? { folderParts: withPartRow(state.folderParts, partRow) } : {}) })
  persist()
  // The folder and its part in one outbox transaction; a new rkey has no
  // part on the host.
  await enqueueBatch([{ type: 'put', collection, rkey, record }, ...(partRow ? [{ type: 'put', collection: C_.folderPart, rkey, record: partRow.value, space: partRow.space, after: true, base: null }] : [])])
  return folder
}

// enqueuePut's backstop for a public folder, asked by its writers BEFORE
// they change state, so a refused write leaves the store as it was.
function refusesPublicFolder(record, rkey) {
  return refusePrivateLeak(C_.folder, record, null, null, undefined, rkey)
}

// Members an area edit couldn't keep, said once each: a tracker in a group's
// space (no record of the area may name it), and one kept in the personal
// space while its part can't be written (`reason`: the gate).
function sayAreaLeftOut(group = [], personal = [], reason = 'unavailable') {
  if (group.length) pushToast(LEAK_REFUSED.folder, 'error')
  if (personal.length) pushToast(privateUnsavedWords(trackerNamesOf(personal), reason), 'error')
}

/**
 * Make an area (D-27): a folder named `name` (trimmed, held to the lexicon),
 * with `description` when there is one, holding `members` (the whole order;
 * one kept in the personal space goes in its part). A member that can't be in
 * an area here (utils/areas.js#canJoinArea: a tracker in a group's space, or
 * one in the personal space where no part can be written) is left out, and
 * said unless `quiet`. No icon. → the folder, or null with no account.
 */
export async function createArea({ name, description, members = [] } = {}, { quiet = false } = {}) {
  if (noAccount()) return null
  const partSpace = privatePartSpace()
  const kept = []
  const group = []
  const personal = []
  for (const u of uriList(members)) {
    if (!isSpaceUri(u) || canJoinArea(currentTracker(u) || { uri: u }, { partSpace })) kept.push(u)
    else (inPersonalSpace(u) ? personal : group).push(u)
  }
  if (!quiet) sayAreaLeftOut(group, personal, 'unavailable')
  const details = areaDetails({ name: String(name ?? ''), description })
  return createFolder({ name: details.name || '', ...(details.description ? { description: details.description } : {}), members: kept })
}

/**
 * Make an area from a template's checklist (utils/areas.js#templateDraft):
 * the checked trackers it doesn't have yet, one at a time through
 * createTracker (the outbox, so it works offline), then the area holding
 * them and the ones you already had, in the template's order, then the first
 * sync of any connected one it made. → { folder, created }.
 */
export async function seedArea({ name, description, draft, system } = {}) {
  if (noAccount()) return { folder: null, created: [] }
  const items = templateSeedItems(draft, { now: new Date(), system })
  const made = new Map()
  const created = []
  for (const it of items) {
    const t = await createTracker(it.substrate, it.fields)
    if (!t) break // no room for the rest (D-43)
    made.set(it.id, t.uri)
    created.push(t)
  }
  const folder = await createArea({ name, description, members: templateFolderMembers(draft, made) })
  for (const t of created) {
    if (hasConnection(t)) refreshConnection(t)?.catch?.(() => {})
  }
  return { folder, created }
}

function currentFolder(uri) {
  return state.folders.find((f) => f.uri === uri)
}

// The write every folder had before areas: the record with `fields` over it,
// into the folder's own repo (a group's descriptor stays in its space).
async function writeFolderRaw(cur, fields, { clean = false } = {}) {
  const collection = svc.TRACKER_COLLECTIONS.folder
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  if ('members' in fields) record.members = reachableMembers(record.members, spaceOf(cur))
  if (clean) withoutUndefined(record)
  if (!spaceOf(cur) && refusesPublicFolder(record, folderRkeyOf(cur))) return
  set({ folders: state.folders.map((f) => (f.uri === cur.uri ? { ...f, value: record } : f)) })
  persist()
  // A folder names no parent, so `inferSpace` can't place it: the destination
  // has to come from the folder's OWN uri. A group's name is a descriptor
  // folder inside its space, and writing the edit to the public repo instead
  // would publish the group's name and every space track it lists.
  await enqueuePut(collection, folderRkeyOf(cur), record, spaceOf(cur))
}

// An area's whole ordered member list written (D-27): the folder takes the
// public members, when they changed (or `extra`, its name and description,
// is given), and the part the whole order, when it changed and the part may
// be written (areaGateFor 'ready'); a part held is deleted once no member is
// private, and where no part can be written it is left as it is on the host
// (the copy this device holds follows the edit, below). A member kept in the
// personal space that the area didn't hold, added while its part can't be
// written, is left out and said (`refused`). A personal-space tracker that
// a folder written before the leak rule lists can't be kept anywhere while
// the part can't be written: an edit that would drop it is refused whole,
// and said (where the part can be written, the split moves it there).
async function writeArea(cur, order, extra = {}) {
  const collection = svc.TRACKER_COLLECTIONS.folder
  const rkey = folderRkeyOf(cur)
  const partSpace = privatePartSpace()
  const held = folderPartOf(cur)
  const gate = areaGateFor(cur)
  const list = uriList(order)
  const curMembers = rawMembersOf(cur)
  if (gate !== 'ready') {
    const inPart = new Set(held ? uriList(held.value?.members) : [])
    const stranded = curMembers.filter((u) => inPersonalSpace(u) && list.includes(u) && !inPart.has(u))
    if (stranded.length) {
      pushToast(privateUnsavedWords(trackerNamesOf(stranded), gate), 'error')
      return { ok: false, refused: stranded }
    }
  }
  const before = gate === 'ready' ? null : editableOrder(cur)
  const refused = before ? list.filter((u) => inPersonalSpace(u) && !before.includes(u)) : []
  const kept = refused.length ? list.filter((u) => !refused.includes(u)) : list
  const split = splitMembers(kept, { partSpace })
  const group = split.dropped.filter((u) => !inPersonalSpace(u))
  const hasExtra = Object.keys(extra).length > 0
  const record = hasExtra || !sameList(split.folderMembers, curMembers) ? withoutUndefined({ ...cur.value, ...extra, members: split.folderMembers, $type: collection, updatedAt: nowIso() }) : null
  if (record && refusesPublicFolder(record, rkey)) return { ok: false, refused: [] }
  let partRow = null
  let dropPart = null
  let heldCopy = null
  if (split.part === 'put' && gate === 'ready') {
    if (_partsDecidedAway.delete(`${C_.folderPart}::${rkey}`) || !held || !sameList(uriList(held.value?.members), split.partMembers)) {
      const value = folderPartFor(cur, split.partMembers, { prior: (held || _areaPartsTaken.get(rkey))?.value })
      if (value) partRow = { uri: folderPartUri(partSpace, cur), cid: held?.cid ?? null, rkey, space: partSpace, value }
    }
  } else if (split.part === 'delete' && held) dropPart = held
  else if (split.part === 'keep' && held) {
    // No part space here: the part on the host is never written, but the copy
    // this device holds takes the edit's order (never queued, its stamps
    // kept), so the join here draws what was done here, a move above all. A
    // load that reads the part replaces the copy; there the part's own order
    // wins (docs/SPACES.md "Areas").
    const members = kept.filter((u) => !isSpaceUri(u) || inPersonalSpace(u))
    if (members.some(inPersonalSpace) && !sameList(uriList(held.value?.members), members)) {
      heldCopy = { ...held, rkey: partRkey(held), space: spaceOf(held), value: { ...held.value, members } }
    }
  }
  const patch = {}
  if (record) patch.folders = state.folders.map((f) => (f.uri === cur.uri ? { ...f, value: record } : f))
  if (partRow) patch.folderParts = withPartRow(state.folderParts, partRow)
  else if (dropPart) patch.folderParts = withoutPartRow(state.folderParts, partRkey(dropPart), spaceOf(dropPart))
  else if (heldCopy) patch.folderParts = withPartRow(state.folderParts, heldCopy)
  if (partRow) _areaPartsTaken.delete(rkey)
  else if (dropPart) _areaPartsTaken.set(rkey, dropPart)
  if (Object.keys(patch).length) {
    set(patch)
    persist()
  }
  sayAreaLeftOut(group, refused, gate)
  // The folder and its part's put or delete in one outbox transaction (the
  // part held is the host's, its `base`); a part written with no folder
  // write rides alone.
  const items = record ? [{ type: 'put', collection, rkey, record }] : []
  if (partRow) items.push({ type: 'put', collection: C_.folderPart, rkey, record: partRow.value, space: partRow.space, after: true, base: held?.value ?? null })
  else if (dropPart) items.push({ type: 'delete', collection: C_.folderPart, rkey, space: spaceOf(dropPart), after: true, base: dropPart.value ?? null })
  if (items.length) await enqueueBatch(items)
  return { ok: true, refused }
}

/**
 * The ONE write of an area's whole ordered member list (D-27): `order` holds
 * its public trackers and challenges and the trackers kept in the personal
 * space, in the area's order (an edit starts from areaMembersOf's `order`,
 * which keeps the ones not drawn here in their slots). The folder gets the
 * public ones, the private part the whole list (see writeArea). → { ok,
 * refused }: `refused` the private trackers it couldn't save, already said.
 * A folder in a space (a group's descriptor) is written as it always was.
 */
export async function setAreaMembers(folder, order) {
  if (noAccount()) return { ok: false, refused: [] }
  const cur = currentFolder(folder?.uri) || folder
  if (!cur?.uri) return { ok: false, refused: [] }
  if (spaceOf(cur)) {
    await writeFolderRaw(cur, { members: Array.isArray(order) ? order : [] })
    return { ok: true, refused: [] }
  }
  if (!isArea(cur)) return { ok: false, refused: [] }
  return writeArea(cur, order)
}

// An area with `members` in `fields` takes them as its whole order
// (setAreaMembers' write, its name and description with it; a plain area
// given no space member is written as a folder always was); without, only
// the folder is written and the part is left as it is, unless the folder
// was written before the leak rule and names a space: then its whole order
// goes through the split, so the edit moves a private tracker to the part
// (or, where the part can't be written, is refused and said). → writeArea's
// { ok, refused } for an area written through it. Any other folder (a
// group's descriptor) as it always was.
export async function updateFolder(folder, fields = {}) {
  if (noAccount()) return
  const cur = currentFolder(folder.uri) || folder
  if (!isArea(cur)) return writeFolderRaw(cur, fields)
  const { members, ...rest } = fields
  const extra = areaDetails(rest)
  if ('members' in fields) {
    const list = Array.isArray(members) ? members : []
    if (isPlainArea(cur) && !list.some((u) => isSpaceUri(u))) return writeFolderRaw(cur, { ...extra, members }, { clean: true })
    return writeArea(cur, members, extra)
  }
  if (rawMembersOf(cur).some((u) => isSpaceUri(u))) return writeArea(cur, editableOrder(cur), extra)
  return writeFolderRaw(cur, extra, { clean: true })
}

// Add/remove a member (tracker or challenge AT-URI) from a folder. An area's
// is toggled in its joined order (a new one at the end), so the trackers its
// part holds stay where they are; a plain area's (no part, no space named),
// given a public member, in its raw members, as a folder always was.
export function toggleFolderMember(folder, memberUri) {
  if (noAccount()) return Promise.resolve({ ok: false, refused: [] })
  const cur = currentFolder(folder.uri) || folder
  if (isArea(cur) && (!isPlainArea(cur) || isSpaceUri(memberUri))) {
    const order = editableOrder(cur)
    const next = order.includes(memberUri) ? order.filter((m) => m !== memberUri) : [...order, memberUri]
    return setAreaMembers(cur, next)
  }
  const members = cur.value?.members || []
  const next = members.includes(memberUri) ? members.filter((m) => m !== memberUri) : [...members, memberUri]
  return updateFolder(cur, { members: next })
}

// Deleting an area deletes its private part too, where a part may be written
// (areaGateFor 'ready'): the one held, else (the parts read whole this
// session, none held for it) one made since on another device, blindly (a
// part that isn't there is no failure). Elsewhere no part is deleted (nor
// where this device deleted it already, _areaPartsTaken): before
// the parts are read ('loading') Undo couldn't put back one this device
// hasn't seen, and where spaces don't work ('unavailable') the part is never
// written; the copy held here is dropped (Undo puts it back), and the sweep
// after a whole load where the parts are read (partsOfGoneFolders) deletes
// the part once its folder is gone. → { folder, part } for an Undo
// (restoreArea); a group's descriptor as it always was.
export async function deleteFolder(folder) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.folder
  const cur = currentFolder(folder?.uri) || folder
  if (!isArea(cur)) {
    set({ folders: state.folders.filter((f) => f.uri !== folder.uri) })
    persist()
    await enqueueDelete(collection, folder.rkey, spaceOf(folder))
    return
  }
  const rkey = folderRkeyOf(cur)
  const held = folderPartOf(cur)
  const partSpace = areaGateFor(cur) === 'ready' && (held || state.folderPartsAt != null) ? held?.space || privatePartSpace() : null
  if (!partSpace) _areasDeletedHere.add(rkey)
  set({ folders: state.folders.filter((f) => f.uri !== cur.uri), ...(held ? { folderParts: withoutPartRow(state.folderParts, partRkey(held), spaceOf(held)) } : {}) })
  persist()
  await enqueueBatch([{ type: 'delete', collection, rkey, space: null }, ...(partSpace ? [{ type: 'delete', collection: C_.folderPart, rkey, space: partSpace, after: true, base: held?.value ?? null }] : [])])
  return { folder: cur, part: held }
}

/**
 * Undo an area's delete (deleteFolder's result): the folder back at its own
 * rkey (its createdAt kept, updatedAt now), and its part where one was held
 * and the personal space can be written. Each put takes the key its delete
 * was queued under, so a delete still queued is replaced. Where no part can
 * be written, the delete queued none, so the copy held here comes back as it
 * was, never queued. → the folder, or null.
 */
export async function restoreArea({ folder, part } = {}) {
  if (noAccount()) return null
  if (!folder?.uri || !folder.value || !isArea(folder)) return null
  const collection = svc.TRACKER_COLLECTIONS.folder
  const rkey = folderRkeyOf(folder)
  // The leak rule: a folder from before it never comes back naming a space.
  const members = (Array.isArray(folder.value.members) ? folder.value.members : []).filter((u) => typeof u === 'string' && !isSpaceUri(u))
  const record = { ...folder.value, members, $type: collection, updatedAt: nowIso() }
  const partSpace = privatePartSpace()
  let partRow = null
  let heldCopy = null
  if (part?.value && partSpace) {
    // The space its delete was queued in, so the put replaces it.
    const dest = isPersonalSpaceUri(spaceOf(part), did) ? spaceOf(part) : partSpace
    const value = folderPartFor(folder, part.value.members, { prior: part.value })
    if (value) partRow = { uri: folderPartUri(dest, folder), cid: null, rkey, space: dest, value }
  } else if (part?.value) {
    const copy = partOfFolder([part], folder)
    if (copy) heldCopy = { ...copy, rkey: partRkey(copy), space: spaceOf(copy) }
  }
  if (refusesPublicFolder(record, rkey)) return null
  const restored = { uri: folder.uri, cid: folder.cid ?? null, rkey, value: record }
  const partBack = partRow || heldCopy
  set({ folders: [restored, ...state.folders.filter((f) => f.uri !== folder.uri)], ...(partBack ? { folderParts: withPartRow(state.folderParts, partBack) } : {}) })
  persist()
  // In one outbox transaction; with the delete still queued the part's
  // versions go on from its op, else the host has none.
  await enqueueBatch([{ type: 'put', collection, rkey, record }, ...(partRow ? [{ type: 'put', collection: C_.folderPart, rkey, record: partRow.value, space: partRow.space, after: true, base: null }] : [])])
  return restored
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
// Nor does a template carry a column's visibility (D-26: the challenge
// lexicon's #field has none; a joiner's columns start at their own defaults).
function reachableTemplate(record, space) {
  const ms = record.template?.milestones
  if (Array.isArray(ms)) record.template = { ...record.template, milestones: keepReachableLinks(ms, space) }
  const fields = record.template?.fields
  const bare = stripForTemplate(fields)
  if (bare !== fields) record.template = { ...record.template, fields: bare }
  return record
}

export async function createChallenge(fields = {}, opts = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.challenge
  const space = opts.space || null
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = reachableTemplate({ $type: collection, visibility: 'public', ...fields, createdAt: t0, updatedAt: t0 }, space)
  // A challenge inside a space can't reach the feed or the AppView at all, so
  // 'public' would describe a reach it doesn't have.
  if (space) record.visibility = 'unlisted'
  if (refuseFigures(record)) return null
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

// `false` when it was refused, as updateTracker.
export async function updateChallenge(challenge, fields = {}) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.challenge
  const cur = state.challenges.find((c) => c.uri === challenge.uri) || challenge
  const record = reachableTemplate({ ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }, spaceOf(cur))
  if (refuseFigures(record)) return false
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
  // And from every area that held it (D-27), as a deleted tracker is.
  await dropFromAreas(challenge.uri)
}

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
  // The record names the tracker too: a space tracker bound to a public
  // challenge would publish the space, and one from another space would show
  // it to the group. One in your public repo may count in a group (D-57): only
  // the group reads the record that names it.
  if (!canReference(space, trackerUri)) {
    pushToast(LEAK_REFUSED.challenge, 'error')
    return null
  }
  const rkey = await deterministicRkey(`${did}|${challengeUri}`)
  const record = {
    $type: collection,
    challenge: challengeUri,
    tracker: trackerUri,
    trackerKind: substrate,
    // Counting it with another tracker isn't joining again.
    createdAt: state.participations.find((p) => p.value?.challenge === challengeUri)?.value?.createdAt || nowIso(),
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
// the challenge has no template. One that fills itself in (D-57) is connected
// to your own records from now, and the challenge's days so far are brought in.
export async function joinChallengeByClone(challenge, displayName) {
  if (noAccount()) return null
  const v = challenge?.value || {}
  const substrate = v.substrate
  if (!substrate) return null
  const tpl = v.template || {}
  const connection = templateConnection(v)
  const library = spaceOf(challenge) ? libraryById(libraryOfConnection(connection)) : null
  if (library) return joinWithLibrary(challenge, library, { connection, displayName })
  const record = { name: v.name || 'Challenge', visibility: 'public' }
  if (v.icon || tpl.icon) record.icon = v.icon || tpl.icon
  if (substrate !== 'project') {
    record.inputMethod =
      tpl.inputMethod || (substrate === 'dataset' ? 'form' : substrate === 'time' ? 'clock' : 'value')
  }
  // A workout's template (D-28, P8.5) clones a workout: its mode and its
  // sport (one this app knows) after the input method, as a made one reads.
  const workout = substrate === 'dataset' && tpl.entryMode === 'workout'
  if (workout) {
    record.entryMode = 'workout'
    if (SPORT_IDS.includes(tpl.sport)) record.sport = tpl.sport
  }
  for (const k of ['unit', 'scale', 'dimension', 'rating', 'vocabulary', 'categories', 'fields', 'rollups']) {
    if (tpl[k] !== undefined) record[k] = tpl[k]
  }
  // A workout takes no totals, and its tiles are its sport's default metrics:
  // the template never carries metrics (they are its owner's), so the clone
  // gets the ones a new workout of the sport starts with.
  // A default over a column the template has off would start broken, so it
  // is left out, as New tracker leaves it (trackerForm.js#setWorkoutColumn).
  if (workout) {
    delete record.rollups
    const holder = { substrate: 'dataset', value: record }
    record.metrics = defaultMetrics(record.sport ?? null).filter((m) => !isBrokenMetric(holder, m))
  }
  // A template's columns carry no visibility (D-26): the clone's start public.
  if (record.fields !== undefined) record.fields = stripForTemplate(record.fields)
  // Units (D-24, D-25): a measured template's tracker stores the dimension's
  // base unit at its scale (the goal's target is already in it), and never
  // carries a pin or how precise it is read (D-54): each joiner reads their
  // own system, at its units' places.
  if (substrate === 'number' && record.inputMethod === 'value' && isDimension(tpl.dimension)) {
    record.unit = DIMENSIONS[tpl.dimension].base
    record.scale = DIMENSIONS[tpl.dimension].scale
  } else delete record.dimension
  if (Array.isArray(record.fields)) record.fields = record.fields.map(unpinned)
  if (substrate === 'project') {
    // A cloned project starts fresh — manual milestones reset to not-done.
    record.milestones = (tpl.milestones || []).map(({ done, doneAt, ...m }) => ({ ...m, done: false }))
    record.startDate = nowIso()
  }
  if (v.goal && v.goal.type) record.goal = v.goal
  if (connection) record.connection = { ...connection, connectedAt: nowIso() }
  // The clone lands wherever the challenge lives: a public challenge gets a
  // public tracker (so the AppView can score it), a group challenge gets one
  // inside the group space (so only members can).
  const space = spaceOf(challenge)
  if (space) record.visibility = 'unlisted'
  // Joining shares what the challenge counts, not a workout's heart rate: that
  // stays off your profile unless the challenge is about it (D-35).
  const shared = isHeartKey(v.goal?.key) ? record : withHeartVisibility(record, 'unlisted')
  // Someone else's challenge can always be joined; a tracker for your own counts.
  const tracker = await createTracker(substrate, shared, { space, free: challengeOwner(challenge.uri) !== did })
  if (!tracker) return null
  // Backlink to the challenge as the copy source (parity with copyTracker).
  await updateTracker(tracker, { source: { uri: challenge.uri } })
  await joinChallenge({ challengeUri: challenge.uri, trackerUri: tracker.uri, substrate, joinedVia: 'clone', displayName })
  if (connection) countFromStart(tracker, v.startDate)
  return tracker
}

// Books, Films or Coffee in a group (D-57): never kept in a space (D-31), so the new
// tracker is an ordinary one of yours, Off your profile, which the group's
// record names. It says nothing of the group: not the challenge's name, its
// goal, its icon, nor where it was copied from.
async function joinWithLibrary(challenge, library, { connection, displayName }) {
  const { unit, scale = 0 } = challenge.value.template
  const fields = { name: library.name, icon: GLYPH_EMOJI[library.glyph], visibility: 'unlisted', inputMethod: 'value', unit: unit || library.many, scale, connection: { ...connection, connectedAt: nowIso() } }
  const tracker = await createTracker('number', fields, { free: challengeOwner(challenge.uri) !== did })
  if (!tracker) return null
  await joinChallenge({ challengeUri: challenge.uri, trackerUri: tracker.uri, substrate: 'number', joinedVia: 'clone', displayName })
  countFromStart(tracker, challenge.value.startDate)
  return tracker
}

// What a challenge's new tracker counts for the days it has already run: an
// import from its first day, else today's count alone. In the background, and
// said only where it didn't come.
function countFromStart(tracker, startDate) {
  const from = String(startDate || '').slice(0, 10)
  const past = /^\d{4}-\d{2}-\d{2}$/.test(from) && from < svc.todayLocalDate()
  const first = past ? onceFree(tracker.uri, () => importPastFrom(tracker, from)) : refreshConnection(tracker)
  Promise.resolve(first)
    .catch(() => null)
    .then((res) => {
      if (past && !res?.ok && currentTracker(tracker.uri)) pushToast(`The days since it started didn’t come in. Bring them in from ${tracker.value.name}’s settings.`, 'error')
    })
}

export async function leaveChallenge(challengeUri) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.challengeParticipant
  const mine = state.participations.find((p) => p.value?.challenge === challengeUri)
  if (!mine) return
  set({ participations: state.participations.filter((p) => p.uri !== mine.uri) })
  persist()
  await enqueueDelete(collection, mine.rkey, spaceOf(mine))
  // Someone else's challenge leaves your list with it, so it leaves your
  // areas too (D-27); one of your own stays in both.
  if (!state.challenges.some((c) => c.uri === challengeUri)) await dropFromAreas(challengeUri)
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
    pushToast(LEAK_REFUSED.comment, 'error')
    return null
  }
  const rkey = generateRkey()
  const record = {
    $type: collection,
    subject: subjectUri,
    text: String(text || '').trim(),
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

// ---- your Bluesky follows and blocks, live (D-36) ----
// Read off your own PDS once a session and again when the app comes back after
// a while, in the background: a load never waits for it. A read that fails
// keeps what this device held (never read as "none", architecture rule 9).
const GRAPH_AGAIN_MS = 30 * 60 * 1000
let _graphRead = null // the read under way
export function syncBskyGraph({ force = false } = {}) {
  if (!did || !mayWriteHere(did)) return Promise.resolve()
  const want = graphSettings(state.preferences?.value)
  if (!want.follows && !want.blocks) {
    if (state.bsky || state.bskyFailed) holdBskyGraph(null)
    return Promise.resolve()
  }
  const missing = () => {
    const s = graphSettings(state.preferences?.value)
    return (s.follows && !state.bsky?.follows) || (s.blocks && !state.bsky?.blocks)
  }
  if (!isOnline()) return Promise.resolve()
  if (_graphRead) return _graphRead
  if (!force && !missing() && state.bskyAt && Date.now() - state.bskyAt < GRAPH_AGAIN_MS) return Promise.resolve()
  const gen = sessionGen
  const mine = did
  const read = (async () => {
    try {
      const [follows, blocks] = await Promise.all([want.follows ? readBskyList(mine, 'follow') : null, want.blocks ? readBskyList(mine, 'block') : null])
      const here = await accountsHere([...(follows || []), ...(blocks || [])])
      if (gen !== sessionGen) return
      // An AppView that can't say keeps who was here when it last could.
      holdBskyGraph({ follows, blocks, here: here || state.bsky?.here || null })
    } catch {
      if (gen === sessionGen) set({ bskyFailed: true })
    }
  })().finally(() => {
    if (_graphRead === read) _graphRead = null
    // The other list was turned on meanwhile.
    if (gen === sessionGen && !state.bskyFailed && missing()) syncBskyGraph().catch(() => {})
  })
  _graphRead = read
  return read
}
// Keep what a read gave: only the lists that count.
function holdBskyGraph(read, settings = graphSettings(state.preferences?.value)) {
  const held = read && (settings.follows || settings.blocks) ? heldGraph({ ...read, follows: settings.follows ? read.follows : null, blocks: settings.blocks ? read.blocks : null }) : null
  set({ bsky: held, bskyAt: held ? Date.now() : null, bskyFailed: false })
  persistGraph()
}
/**
 * Count your Bluesky follows, your Bluesky blocks, both or neither here.
 * `read` is what the asking screen just read (hooks/useBskyGraph), so turning
 * it on answers at once. Who you had unfollowed or unblocked here stays so.
 * Resolves whether it was saved.
 */
export async function setBskyGraph({ follows = false, blocks = false } = {}, read = null) {
  if (noAccount()) return false
  if (!singletonKnown('preferences') && !(await singletonReady('preferences'))) return false
  const next = { ...graphSettings(state.preferences?.value), follows: !!follows, blocks: !!blocks }
  if (read) holdBskyGraph(read, next)
  await savePreferences({ bskyGraph: graphRecord(next) })
  syncBskyGraph().catch(() => {})
  return true
}
/** Does a counted Bluesky list have you following (`kind` 'follow') or blocking ('block') them? Undoing it here leaves it there. */
export const blueskyHas = (kind, subjectDid) => onBluesky(kind, subjectDid, graphSettings(state.preferences?.value), state.bsky)
// Someone Bluesky has you following (or blocking) is undone here by an
// exception in the preferences, and taken back the same way. Resolves true
// when there was one to write.
function saveException(kind, subjectDid, undo) {
  const next = withException(kind, subjectDid, undo, graphSettings(state.preferences?.value), state.bsky)
  return next ? savePreferences({ bskyGraph: graphRecord(next) }).then(() => true) : null
}

// ---- social graph: follows (accounts I follow) ----
// A follow record is written to my own repo; the AppView aggregates the graph to
// power the following feed and follower/following counts. Deterministic rkey per
// (me, subject) → re-following upserts (no duplicate); unfollow deletes.
export async function followUser(subjectDid) {
  if (noAccount()) return
  // Blocking means no follow (blockUser drops one): unblock first.
  if (!subjectDid || subjectDid === did || isFollowing(subjectDid) || isBlocked(subjectDid)) return
  // Followed on Bluesky and unfollowed here before: taking that back is all it needs.
  const saved = saveException('follow', subjectDid, false)
  if (saved && isFollowing(subjectDid)) return void (await saved)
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
  const excepted = saveException('follow', subjectDid, true)
  const collection = svc.TRACKER_COLLECTIONS.follow
  const mine = state.follows.find((f) => f.value?.subject === subjectDid)
  if (mine || !excepted) {
    const rkey = mine?.rkey || (await deterministicRkey(`${did}|${subjectDid}`))
    set({ follows: state.follows.filter((f) => f.value?.subject !== subjectDid) })
    persist()
    await enqueueDelete(collection, rkey)
  }
  await excepted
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
    pushToast(LEAK_REFUSED.like, 'error')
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
  // Asked before the block: once it counts, nobody blocked reads as followed.
  const wasFollowing = isFollowing(subjectDid)
  const saved = saveException('block', subjectDid, false)
  if (saved && isBlocked(subjectDid)) {
    await saved
    if (wasFollowing) unfollowUser(subjectDid).catch(() => {})
    return
  }
  const collection = svc.TRACKER_COLLECTIONS.block
  const rkey = await deterministicRkey(`${did}|${subjectDid}`)
  const record = { $type: collection, subject: subjectDid, createdAt: nowIso() }
  const block = { uri: svc.buildAtUri(did, collection, rkey), cid: null, rkey, value: record }
  set({ blocks: [block, ...state.blocks.filter((b) => b.value?.subject !== subjectDid)] })
  persist()
  await enqueuePut(collection, rkey, record)
  // Drop any follow of a blocked account (best-effort; ignore if not following).
  if (wasFollowing) unfollowUser(subjectDid).catch(() => {})
}

export async function unblockUser(subjectDid) {
  if (noAccount()) return
  const excepted = saveException('block', subjectDid, true)
  const collection = svc.TRACKER_COLLECTIONS.block
  const mine = state.blocks.find((b) => b.value?.subject === subjectDid)
  if (mine || !excepted) {
    const rkey = mine?.rkey || (await deterministicRkey(`${did}|${subjectDid}`))
    set({ blocks: state.blocks.filter((b) => b.value?.subject !== subjectDid) })
    persist()
    await enqueueDelete(collection, rkey)
  }
  await excepted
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
//
// A new board is kept in the personal space (D-50) where this sign-in can:
// nobody else reads one, and there it may chart a tracker kept in the space
// beside public ones. One made before that is a public record and stays so
// until a private tracker is added to it: a public chart would name the space
// (the leak rule), so the whole board moves (moveBoard).
function currentDashboard(uri) {
  return state.dashboards.find((d) => d.uri === uri)
}
function currentWidget(uri) {
  return state.widgets.find((w) => w.uri === uri)
}
// A board past the free limit is view only (D-43): it can be read, shared and
// deleted, and so can its charts, but not changed.
function refuseBoard(uri) {
  if (!currentDashboard(uri)?.overLimit) return false
  pushToast(boardReadOnlyWords(state.room.limits?.boards ?? 0), 'info', 5000)
  return true
}

export async function createDashboard(fields = {}) {
  if (noAccount()) return null
  if (state.room.boards === 0) {
    pushToast(boardsFullWords(state.room.limits.boards), 'info', 5000)
    return null
  }
  const collection = svc.TRACKER_COLLECTIONS.dashboard
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, visibility: 'unlisted', widgets: [], ...fields, createdAt: t0, updatedAt: t0 }
  const space = boardSpace()
  const dashboard = { uri: keptUri(collection, rkey, space), cid: null, rkey, ...(space ? { space } : {}), value: record }
  set({ dashboards: [dashboard, ...state.dashboards] })
  persist()
  await enqueuePut(collection, rkey, record, space)
  return dashboard
}
/** Where a new board goes: the personal space, or null for the public repo. */
const boardSpace = () => privateHome(C_.dashboard, C_.dashboardWidget)
const keptUri = (collection, rkey, space) => (space ? buildSpaceRecordUri(space, did, collection, rkey) : svc.buildAtUri(did, collection, rkey))

/**
 * May a chart of `tracker` go on `dashboard`? 'yes'; 'moves', when that takes
 * the board into the personal space first; or 'no'.
 */
export function boardTakes(dashboard, tracker) {
  const target = spaceOf(tracker)
  if (!target || target === spaceOf(dashboard)) return 'yes'
  return !spaceOf(dashboard) && target === boardSpace() ? 'moves' : 'no'
}
// The board `uri` names, ready to take a chart of `trackerUri`: moved into the
// space when the tracker is kept there. Null, said, when it can't be.
async function boardFor(uri, trackerUri) {
  const dash = currentDashboard(uri)
  const takes = trackerUri ? boardTakes(dash, { uri: trackerUri }) : 'yes'
  if (takes === 'yes') return dash || null
  const moved = takes === 'moves' && dash ? await moveBoard(dash) : null
  if (!moved) pushToast(LEAK_REFUSED.widget, 'error')
  return moved
}
// Into the personal space whole, under the same rkeys (`?board=` names one).
// The public copies stay until the space has these (settleMoves).
async function moveBoard(dash) {
  const space = boardSpace()
  if (!space) return null
  const t0 = nowIso()
  const at = (collection, rkey) => keptUri(collection, rkey, space)
  const uri = at(C_.dashboard, dash.rkey)
  const order = dash.value?.widgets || []
  const charts = state.widgets.filter((w) => order.includes(w.uri) || w.value?.dashboard === dash.uri)
  const row = (r, collection, value) => ({ uri: at(collection, r.rkey), cid: null, rkey: r.rkey, space, value: { ...value, updatedAt: t0 } })
  const board = row(dash, C_.dashboard, { ...dash.value, widgets: order.map((u) => at(C_.dashboardWidget, rkeyOfUri(u))) })
  const moved = new Map(charts.map((w) => [w.uri, row(w, C_.dashboardWidget, { ...w.value, dashboard: uri })]))
  set({ dashboards: state.dashboards.map((d) => (d.uri === dash.uri ? board : d)), widgets: state.widgets.map((w) => moved.get(w.uri) || w) })
  persist()
  const puts = [...[...moved.values()].map((w) => [C_.dashboardWidget, w]), [C_.dashboard, board]]
  for (const [collection, r] of puts) leaveBehind(collection, r.rkey)
  await enqueueBatch(puts.map(([collection, r]) => ({ type: 'put', collection, rkey: r.rkey, record: r.value, space })))
  return currentDashboard(uri)
}

export async function updateDashboard(dashboard, fields = {}) {
  if (noAccount() || refuseBoard(dashboard.uri)) return
  return writeDashboard(dashboard, fields)
}
async function writeDashboard(dashboard, fields) {
  const collection = svc.TRACKER_COLLECTIONS.dashboard
  const cur = currentDashboard(dashboard.uri) || dashboard
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  set({ dashboards: state.dashboards.map((d) => (d.uri === dashboard.uri ? { ...d, value: record } : d)) })
  persist()
  await enqueuePut(collection, dashboard.rkey, record, spaceOf(cur))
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
  await deleteKept(collection, cur)
  for (const w of owned) await deleteKept(svc.TRACKER_COLLECTIONS.dashboardWidget, w)
}

// Create a widget, then append its URI to the parent dashboard's ordered list.
export async function createWidget(dashboardUri, fields = {}) {
  if (noAccount() || refuseBoard(dashboardUri)) return null
  const collection = svc.TRACKER_COLLECTIONS.dashboardWidget
  const dash = await boardFor(dashboardUri, fields.tracker)
  if (!dash) return null
  const space = spaceOf(dash)
  const rkey = generateRkey()
  const t0 = nowIso()
  const record = { $type: collection, dashboard: dash.uri, ...fields, createdAt: t0, updatedAt: t0 }
  const widget = { uri: keptUri(collection, rkey, space), cid: null, rkey, ...(space ? { space } : {}), value: record }
  set({ widgets: [widget, ...state.widgets] })
  persist()
  await enqueuePut(collection, rkey, record, space)
  await updateDashboard(dash, { widgets: [...(currentDashboard(dash.uri)?.value?.widgets || []), widget.uri] })
  return widget
}

export async function updateWidget(widget, fields = {}) {
  if (noAccount()) return null
  const collection = svc.TRACKER_COLLECTIONS.dashboardWidget
  const was = currentWidget(widget.uri) || widget
  if (refuseBoard(was.value?.dashboard)) return null
  const dash = await boardFor(was.value?.dashboard, fields.tracker)
  if (fields.tracker && !dash) return null
  const cur = state.widgets.find((w) => w.rkey === widget.rkey) || was // its board may have moved
  const record = { ...cur.value, ...fields, $type: collection, updatedAt: nowIso() }
  set({ widgets: state.widgets.map((w) => (w.uri === cur.uri ? { ...w, value: record } : w)) })
  persist()
  await enqueuePut(collection, cur.rkey, record, spaceOf(cur))
}

export async function deleteWidget(widget) {
  if (noAccount()) return
  const collection = svc.TRACKER_COLLECTIONS.dashboardWidget
  const cur = currentWidget(widget.uri) || widget
  set({ widgets: state.widgets.filter((w) => w.uri !== widget.uri) })
  persist()
  await deleteKept(collection, cur)
  const dash = currentDashboard(cur.value?.dashboard)
  if (dash) await writeDashboard(dash, { widgets: (dash.value?.widgets || []).filter((u) => u !== widget.uri) })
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
  checkinSetup: svc.loadCheckins,
  // The personal space's (D-50): confirmed absent only once read there.
  privateCheckins: () => loadPrivateSelf(C_.checkins),
  privateSettings: () => loadPrivateSelf(C_.privateSettings),
}
const SINGLETON_COLLECTION = { ...Object.fromEntries(Object.entries(SINGLETON_SLICE).map(([collection, slice]) => [slice, collection])), ...PRIVATE_COLLECTION }
/** A new 'self' row for `slice`, where it is kept. */
function selfRow(slice, value) {
  const collection = SINGLETON_COLLECTION[slice]
  const space = PRIVATE_COLLECTION[slice] ? privatePartSpace() : null
  const uri = space ? buildSpaceRecordUri(space, did, collection, 'self') : svc.buildAtUri(did, collection, 'self')
  return { uri, cid: state[slice]?.cid || null, rkey: 'self', ...(space ? { space } : {}), value }
}
const NOT_LOADED = {
  preferences: 'Your settings haven’t loaded yet. Try again in a moment.',
  profile: 'Your profile hasn’t loaded yet. Try again in a moment.',
  checkinSetup: 'Your check-ins haven’t loaded yet. Try again in a moment.',
  privateCheckins: 'Your check-ins haven’t loaded yet. Try again in a moment.',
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
      const op = await outbox.getOp(outbox.opKey(did, SINGLETON_COLLECTION[slice], 'self', PRIVATE_COLLECTION[slice] ? privatePartSpace() : null)).catch(() => null)
      if (gen !== sessionGen) return false
      if (singletonKnown(slice)) return true // a load landed meanwhile
      const value = op ? (op.type === 'put' ? { ...selfRow(slice, op.record), cid: null } : null) : rec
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

// ---- preferences (synced singletons) ----
// Merge-write the user's settings so they sync across devices. Offline-first
// like every other write: optimistic local update, durable outbox op,
// background flush. Two records (D-50): what nobody else needs goes to the
// private settings where the account can keep them (utils/privateSettings.js
// #PRIVATE_KEYS), and the rest to the public 'self' preferences record.
export async function savePreferences(fields = {}) {
  if (!did) return
  const cut = splitSettings(fields)
  const apart = Object.keys(cut.private).length > 0 && privateSettingsReady()
  if (apart) await putPrivateSettings(cut.private)
  const rest = apart ? cut.public : fields
  const marks = apart && singletonKnown('preferences') && !state.preferences?.value?.[KEPT_PRIVATE]
  if (marks) rest[KEPT_PRIVATE] = true
  if (!Object.keys(rest).length) return
  if (!singletonKnown('preferences') && !(await singletonReady('preferences'))) return
  // A field the private record holds is never written back beside it: the
  // later record wins, and this one is about to be that.
  const held = privateSettingsReady() ? state.privateSettings?.value || {} : {}
  const moved = Object.keys(movedFieldsIn(state.preferences?.value) || {}).filter((k) => held[k] !== undefined)
  await putPreferences({ ...Object.fromEntries(moved.map((k) => [k, undefined])), ...rest })
}
function putPreferences(fields) {
  const cur = state.preferences?.value || {}
  const record = dropUndefined({ ...cur, ...fields, $type: C_.preferences, createdAt: cur.createdAt || nowIso(), updatedAt: nowIso() })
  set({ preferences: selfRow('preferences', record) })
  persist()
  return enqueuePut(C_.preferences, 'self', record)
}

// ---- kept in the personal space (D-50) ----

const privateSettingsReady = () => !!privateHome(C_.privateSettings) && singletonKnown('privateSettings')
function putPrivateSettings(fields) {
  const space = privateHome(C_.privateSettings)
  if (!space || !singletonKnown('privateSettings')) return Promise.resolve()
  const cur = state.privateSettings?.value || {}
  const record = dropUndefined({ ...cur, ...fields, $type: C_.privateSettings, createdAt: cur.createdAt || nowIso(), updatedAt: nowIso() })
  set({ privateSettings: selfRow('privateSettings', record) })
  persist()
  return enqueuePut(C_.privateSettings, 'self', record, space)
}

/**
 * Whether what the settings say is the whole of it: false while the private
 * ones may still come, so that no default is taken for a choice.
 */
export function settingsSettled() {
  if (!singletonKnown('preferences')) return false
  if (singletonKnown('privateSettings')) return true
  if (state.preferences?.value?.[KEPT_PRIVATE]) return false
  if (_copyBeforePrivate) return true
  const sp = getSpaceState()
  return !sp.personal && sp.status !== 'checking' && sp.status !== 'idle'
}
export function useSettingsSettled() {
  return useSyncExternalStore(subscribePartsState, settingsSettled, settingsSettled)
}

// When this session last read the personal space's settings and check-ins (ms).
let _privateReadAt = 0
// Check-ins deleted here since: their set times go with them.
const _checkinsGone = new Set()

// Is the record this device holds for a private 'self' record on the host?
// Sent first, then read back, since a refused write leaves the queue too.
async function landedInSpace(collection, holds) {
  const space = privatePartSpace()
  const gen = sessionGen
  if (!space || !isOnline()) return false
  await flush()
  if (gen !== sessionGen || (await outbox.getOp(outbox.opKey(did, collection, 'self', space)))) return false
  const there = await loadPrivateSelf(collection, space).catch(() => null)
  return gen === sessionGen && !!there && holds(there.value)
}

// Public copies of what was moved into the space (a board and its charts, a
// private check-in's occurrences), by their public op key: each goes once the
// space's copy is on the host, so a write the host refuses loses nothing.
const _leftBehind = new Map()
const leaveBehind = (collection, rkey) => _leftBehind.set(outbox.opKey(did, collection, rkey), { collection, rkey })
// A load found the same record in both repos: a move that was cut short.
function noteLeftBehind(slices) {
  for (const collection of [C_.checkin, C_.dashboard, C_.dashboardWidget]) {
    const rows = slices[LIST_SLICE[collection]] || []
    const mine = new Set(rows.filter(spaceOf).map((r) => r.rkey))
    if (mine.size) for (const r of rows) if (!spaceOf(r) && mine.has(r.rkey)) leaveBehind(collection, r.rkey)
  }
}
async function dropLeftBehind() {
  const gen = sessionGen
  const space = privatePartSpace()
  for (const [key, { collection, rkey }] of [..._leftBehind]) {
    if (gen !== sessionGen || !space || !mayWriteHere(did)) return
    if (await outbox.getOp(outbox.opKey(did, collection, rkey, space))) continue
    let there
    try {
      there = !!(await spaceSvc.getSpaceRecord(agent, space, did, collection, rkey))?.value
    } catch (e) {
      // Nothing queued and nothing there: the host refused it, so it stays public.
      if (isRecordNotFound(e) && gen === sessionGen) _leftBehind.delete(key)
      continue
    }
    if (there && gen === sessionGen && _leftBehind.delete(key)) await enqueueDelete(collection, rkey)
  }
}
// Takes out what a move into the space left in the public repo. Asked as each
// pass ends, so a move goes on as soon as the space's copies are sent.
let _settling = null
function settleMoves() {
  if (_settling || !did || !isOnline() || !privatePartSpace() || !(_leftBehind.size || movedCheckins().length)) return Promise.resolve()
  _settling = flush()
    .then(settleMovedCheckins)
    .then(dropLeftBehind)
    .catch(() => {})
    .finally(() => {
      _settling = null
    })
  return _settling
}
// Delete a row where it is kept, and the public copy a move left behind.
async function deleteKept(collection, row) {
  await enqueueDelete(collection, row.rkey, spaceOf(row))
  if (_leftBehind.delete(outbox.opKey(did, collection, row.rkey)) && spaceOf(row)) await enqueueDelete(collection, row.rkey)
}

/**
 * After a load: bring the private space in step. What the public preferences
 * still hold of the private settings moves (the copy in the space first, the
 * public one dropped once that is on the host), this device's times and the
 * space's are reconciled, and a check-in on its way into the space leaves the
 * public setup. The space is made here, without a word, when there is
 * something to keep in it: the load its making starts comes round again.
 */
let _tidying = false
async function tidyPrivate() {
  if (_tidying || !did || !mayWriteHere(did) || !state.loadedAt || !personalKeeps(C_.privateSettings)) return
  const gen = sessionGen
  _tidying = true
  try {
    const moved = movedFieldsIn(state.preferences?.value)
    if (!privatePartSpace()) {
      const timed = Object.values(deviceTimes()).some((t) => t.times.length || t.window)
      if ((moved || timed) && getSpaceState().status === 'ready' && !getSpaceState().error) await ensurePersonalSpace({ quiet: true })
      return
    }
    if (!_privateReadAt || !singletonKnown('preferences') || !singletonKnown('privateSettings')) return
    if (moved) {
      const now = state.settings.value
      const late = Object.keys(moved).filter((k) => state.privateSettings?.value?.[k] !== now[k])
      if (late.length) await putPrivateSettings(Object.fromEntries(late.map((k) => [k, now[k]])))
    }
    syncCheckinTimes()
    if (moved && (await landedInSpace(C_.privateSettings, (v) => Object.keys(moved).every((k) => v[k] !== undefined)))) {
      const still = Object.keys(movedFieldsIn(state.preferences?.value) || {}).filter((k) => state.privateSettings?.value?.[k] !== undefined)
      if (gen === sessionGen && mayWriteHere(did) && still.length) await putPreferences({ ...Object.fromEntries(still.map((k) => [k, undefined])), [KEPT_PRIVATE]: true })
    }
    if (gen === sessionGen) await settleMoves()
  } finally {
    _tidying = false
  }
}

// The times set for each check-in, here and in the private settings: the
// later one wins (utils/privateSettings.js#reconcileTimes). After a load, and
// as soon as some are set here.
function syncCheckinTimes() {
  if (!did || !_privateReadAt || !privateSettingsReady() || !mayWriteHere(did)) return
  const ids = singletonKnown('checkinSetup') && singletonKnown('privateCheckins') ? checkinList().map((c) => c.id) : null
  const { toDevice, items } = reconcileTimes({ device: deviceTimes(), value: state.privateSettings?.value, ids, gone: [..._checkinsGone] })
  if (items) putPrivateSettings({ checkinTimes: items }).catch(() => {})
  for (const [id, t] of Object.entries(toDevice)) setCheckinDevice(id, { times: t.times, window: t.window, at: t.at })
}
subscribeCheckinDevice(() => syncCheckinTimes())

// ---- check-ins (decisions D-1, D-2, D-11, D-19) ----
// Two kinds of record. The SETUP is a singleton (TRACKER_COLLECTIONS.checkins,
// rkey 'self') holding every check-in's id, name, ordered trackers and the
// shape of its schedule, merge-written whole like preferences. Clock times and
// random windows are never in it: they're this device's, in
// state/checkinDevice.js, and the private settings' (syncCheckinTimes).
// Reminders and Later are the device's alone. Each OCCURRENCE is its own record
// (TRACKER_COLLECTIONS.checkin) at the deterministic rkey
// <checkinId>-<YYYY-MM-DD>-<n>: which trackers were answered, which got a real
// no, the entries a time/list/dataset/game answer wrote, and when it started
// and finished. Every edit re-puts the whole occurrence on that rkey, so a run
// through a check-in coalesces into one outbox op. The answers themselves are
// ordinary entries written by the logging actions above; a skip is never an
// entry (D-2), so aggregations, XP and feeds never see it.
//
// A PRIVATE check-in (D-50) is kept in a second setup, in the personal space,
// and its occurrences there too. The lists here are of both, joined
// (`state.checkins`), a private one marked `private`, and putCheckins cuts
// them in two again.
//
// The leak rule: the public records are world-readable, so a tracker in a
// space is never listed in a public check-in or occurrence; a private one may
// ask about public trackers and the personal space's. Nothing device-local
// (utils/checkin.js#DEVICE_ONLY_KEYS) is ever written into a setup.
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
// Both setups, where there can be two.
const checkinsReady = async () => (singletonKnown('checkinSetup') || (await singletonReady('checkinSetup'))) && (!privatePartSpace() || singletonKnown('privateCheckins') || (await singletonReady('privateCheckins')))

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

// The tracker URIs a check-in kept in `space` (null for public) may name,
// de-duplicated, in order, at most 64.
function cleanCheckinTrackers(list, space = null) {
  const out = []
  for (const u of Array.isArray(list) ? list : []) {
    if (typeof u !== 'string' || !(u.startsWith('at://') || isSpaceUri(u)) || !canReference(space, u) || out.includes(u)) continue
    out.push(u)
    if (out.length >= MAX_CHECKIN_TRACKERS) break
  }
  return out
}
function refuseSpaceTrackers(list, space = null) {
  if (!(Array.isArray(list) ? list : []).some((u) => typeof u === 'string' && !canReference(space, u))) return false
  pushToast(space ? 'A tracker in a group or circle can’t be in a check-in.' : 'A public check-in can’t ask about a private tracker.', 'error')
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
// Where it is kept (`private`) is the app's mark, never the record's.
function normalizeCheckin(c) {
  if (!c || typeof c !== 'object' || typeof c.id !== 'string' || !c.id) return null
  const { private: apart, ...own } = withoutDeviceFields(c)
  const out = { ...own, name: clampText(c.name, CHECKIN_NAME_MAX), trackers: cleanCheckinTrackers(c.trackers, apart ? privatePartSpace() : null), schedule: normalizeSchedule(c.schedule) }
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

// The one write chokepoint for the setup records: normalizes every check-in
// (dropping duplicate ids), stamps the timestamps and queues the puts on
// did::checkins::self, the public one and the personal space's, so a burst of
// edits coalesces. `value` merges over the current records; without `checkins`
// the current list is kept. Only a record that changes is written, and a pause
// goes to both. A check-in moved into the space stays in the public record as
// it was until the space's copy is on the host (settleMoves).
function putCheckins(value = {}) {
  if (!did || !singletonKnown('checkinSetup')) return Promise.resolve() // checkinsReady first
  const space = privatePartSpace()
  const was = state.checkinSetup?.value || {}
  const wasMine = state.privateCheckins?.value || {}
  const mine = []
  const open = []
  for (const c of Array.isArray(value.checkins) ? value.checkins : checkinList()) {
    const n = normalizeCheckin(c)
    if (!n || mine.some((x) => x.id === n.id) || open.some((x) => x.id === n.id)) continue
    const leaving = c.private && (was.checkins || []).find((x) => x?.id === n.id)
    if (c.private && space) mine.push(n)
    if (!c.private || leaving) open.push(leaving || n)
  }
  const merged = { pausedUntil: state.checkins?.value?.pausedUntil, pauses: state.checkins?.value?.pauses, ...value }
  const recordOf = (cur, checkins, more = {}) => {
    const { pausedUntil, pauses, checkins: _list, ...rest } = merged
    const kept = cleanPauses(pauses)
    return dropUndefined({ ...cur, ...rest, ...more, checkins, pausedUntil, pauses: kept.length ? kept : undefined, $type: C_.checkins, createdAt: cur.createdAt || nowIso(), updatedAt: nowIso() })
  }
  const order = (Array.isArray(value.checkins) ? value.checkins : checkinList()).map((c) => c?.id).filter((id) => mine.some((x) => x.id === id) || open.some((x) => x.id === id))
  const next = recordOf(was, open.slice(0, MAX_CHECKINS))
  const nextMine = recordOf(wasMine, mine.slice(0, MAX_CHECKINS), { order: mine.length ? order.slice(0, 2 * MAX_CHECKINS) : undefined })
  const differs = (a, b, keys) => keys.some((k) => !sameData(a[k] ?? null, b[k] ?? null))
  const PARTS = ['checkins', 'pausedUntil', 'pauses']
  const toMine = !!space && (mine.length || (wasMine.checkins || []).length) && differs(nextMine, wasMine, [...PARTS, 'order'])
  // With no check-in of its own, and none there before, the public record
  // has nothing to say: a pause of private check-ins stays private.
  const toOpen = mine.length ? (open.length || (was.checkins || []).length) && differs(next, was, PARTS) : !toMine || differs(next, was, PARTS)
  set({ ...(toOpen ? { checkinSetup: selfRow('checkinSetup', next) } : {}), ...(toMine ? { privateCheckins: selfRow('privateCheckins', nextMine) } : {}) })
  persist()
  return enqueueBatch([
    ...(toOpen ? [{ type: 'put', collection: C_.checkins, rkey: 'self', record: next }] : []),
    // After the public one: a check-in moved out of the space is there first.
    ...(toMine ? [{ type: 'put', collection: C_.checkins, rkey: 'self', record: nextMine, space, after: true }] : []),
  ])
}

// A check-in moved into the space leaves the public setup once the space's
// setup, with it in, is on the host.
function movedCheckins() {
  const mine = new Set((state.privateCheckins?.value?.checkins || []).map((c) => c?.id))
  return (state.checkinSetup?.value?.checkins || []).map((c) => c?.id).filter((id) => mine.has(id))
}
async function settleMovedCheckins() {
  const gen = sessionGen
  const ids = movedCheckins()
  if (!ids.length) return
  if (!(await landedInSpace(C_.checkins, (v) => ids.every((id) => (v.checkins || []).some((c) => c?.id === id))))) return
  if (gen !== sessionGen || !mayWriteHere(did)) return
  const gone = new Set(movedCheckins().filter((id) => ids.includes(id)))
  if (!gone.size) return
  const cur = state.checkinSetup.value
  const record = { ...cur, checkins: cur.checkins.filter((c) => !gone.has(c?.id)), updatedAt: nowIso() }
  set({ checkinSetup: selfRow('checkinSetup', record) })
  persist()
  await enqueuePut(C_.checkins, 'self', record)
}

// Merge-write the setup record (`checkins`, `pausedUntil`, `pauses`; a key
// set to undefined is removed). The actions below are the usual way in.
export async function saveCheckins(fields = {}) {
  if (!(await checkinsReady())) return
  await putCheckins(fields)
}

// Add a check-in at the end of the list. `id` is optional (a TID by default;
// first run passes 'morning' and 'evening'); a taken or retired id gets a
// suffix. `private`: kept in the personal space, which the caller has made
// (ensurePersonalSpace); null, and nothing written, where it can't be. Returns
// the stored check-in, or null without a name or past 32.
export async function createCheckin({ id, name, trackers = [], schedule, paused, private: apart = false } = {}) {
  if (!did) return null
  const label = clampText(name, CHECKIN_NAME_MAX)
  if (!label) return null
  if (!(await checkinsReady())) return null
  const list = checkinList()
  if (list.length >= MAX_CHECKINS) {
    pushToast(`You can have up to ${MAX_CHECKINS} check-ins.`)
    return null
  }
  const space = apart ? privateHome(C_.checkins, C_.checkin) : null
  if (apart && !space) return null
  refuseSpaceTrackers(trackers, space) // says so; normalizeCheckin drops them
  const checkin = { ...normalizeCheckin({ id: newCheckinId(id), name: label, trackers, schedule, paused, private: apart, pauses: paused ? [{ start: nowIso() }] : undefined }), ...(apart ? { private: true } : {}) }
  await putCheckins({ checkins: [...list, checkin] })
  return checkin
}

// Merge fields into one check-in (`name`, `trackers` in ask order, `schedule`
// whole, `paused`). The id never changes; an empty name keeps the old one.
// Pausing opens a stretch in `pauses` and resuming ends it, so the paused days
// stay out of the streak afterwards too (utils/checkin.js#streak).
// `private` moves it into the personal space or out of it; its past
// occurrences stay where they are. One that asks about a private tracker
// stays in the space: those are dropped first.
// Returns the stored check-in, or null when the id isn't there, or it can't
// be kept where it was asked to be.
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
  if (merged.private && !cur.private && !privateHome(C_.checkins, C_.checkin)) return null
  if (!merged.private) delete merged.private
  if (fields.trackers !== undefined) refuseSpaceTrackers(fields.trackers, merged.private ? privatePartSpace() : null) // says so; normalizeCheckin drops them
  const next = { ...normalizeCheckin(merged), ...(merged.private ? { private: true } : {}) }
  await putCheckins({ checkins: list.map((c) => (c.id === id ? next : c)) })
  return next
}

// Remove a check-in. Its past occurrences stay (history), and this device
// forgets its times, window, reminder and Later.
export async function deleteCheckin(id) {
  if (!(await checkinsReady())) return
  const list = checkinList()
  if (!list.some((c) => c.id === id)) return
  _checkinsGone.add(id)
  const put = putCheckins({ checkins: list.filter((c) => c.id !== id) })
  forgetCheckinDevice(id)
  await put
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
  if (refuseSpaceTrackers([trackerUri], cur.private ? privatePartSpace() : null)) return null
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
// Where an occurrence goes: one in the space stays there, and so does every
// one of a private check-in, a public one begun before it was moved included.
// Undefined where that space can't be reached: nothing is written, never to
// the public repo instead.
function occurrencePlace(prev, checkinId) {
  if (prev?.space) return prev.space
  if (!checkinById(checkinId)?.private) return null
  return privatePartSpace() || undefined
}
// May an occurrence name this tracker, wherever the two are kept?
const mayAnswer = (occ, trackerUri) => canReference(occurrencePlace(occ, occ.value?.checkin) || null, trackerUri)

// The one write chokepoint for an occurrence: stamps updatedAt, upserts it in
// state by rkey (kept in load order) and queues the put. Resolves to the
// stored Record.
async function putOccurrence(rkey, value) {
  const collection = svc.TRACKER_COLLECTIONS.checkin
  const record = dropUndefined({ ...value, $type: collection, updatedAt: nowIso() })
  const prev = currentOccurrence(rkey)
  const space = occurrencePlace(prev, record.checkin)
  if (space === undefined) return null
  const moves = !!prev && !!space && !prev.space
  const uri = space ? buildSpaceRecordUri(space, did, collection, rkey) : svc.buildAtUri(did, collection, rkey)
  const rec = { uri, cid: moves ? null : prev?.cid || null, rkey, ...(space ? { space } : {}), value: record }
  const list = prev ? state.checkinRecords.map((r) => (r.rkey === rkey ? rec : r)) : [...state.checkinRecords, rec].sort(svc.byOccurrence)
  set({ checkinRecords: list })
  persist()
  await enqueueOccurrence(rkey, record, space)
  if (moves) {
    leaveBehind(collection, rkey)
  }
  return rec
}

// An occurrence's put carries `base`, the PDS copy this device built it from
// (as _occSeen knew it, else the base of the op it replaces), so a drain after
// a restart can still merge. Journaled before the outbox read, so a load
// landing meanwhile keeps the write.
async function enqueueOccurrence(rkey, record, space = null) {
  const collection = svc.TRACKER_COLLECTIONS.checkin
  const key = outbox.opKey(did, collection, rkey, space)
  const op = { key, id: newOpId(), did, type: 'put', collection, rkey, record, space, ts: Date.now() }
  const queued = journal.get(key)
  const seen = seenKey(rkey, space)
  if (_occSeen.has(seen)) op.base = _occSeen.get(seen)
  else if (queued && 'base' in queued.op) op.base = queued.op.base
  else {
    journalWrite(op)
    const prev = await outbox.getOp(key).catch(() => null)
    if (prev && 'base' in prev) op.base = prev.base
  }
  return enqueue(op)
}

// _occSeen's key: the space's copy and the public one are two records.
const seenKey = (rkey, space = null) => (space ? `${space} ${rkey}` : rkey)

// What the last load saw on the PDS (the public repo's, or `space`'s), for
// every occurrence with no local write still to lay over it.
function noteOccurrencesSeen(records, local, space = null) {
  const pending = (rkey) => local.has(outbox.opKey(did, C_.checkin, rkey, space))
  const seen = new Set()
  for (const r of records || []) {
    if (!r?.rkey) continue
    seen.add(r.rkey)
    if (!pending(r.rkey)) _occSeen.set(seenKey(r.rkey, space), r.value)
  }
  for (const key of [..._occSeen.keys()]) {
    const at = key.lastIndexOf(' ')
    if ((at < 0 ? null : key.slice(0, at)) !== space) continue
    const rkey = key.slice(at + 1)
    if (!seen.has(rkey) && !pending(rkey)) _occSeen.delete(key)
  }
}

// The snapshot's occurrences are what an earlier page last saw, but for one
// with a write of its own still queued. An edit made before this page has read
// the PDS builds on them: taken for this device's own answers, they would undo
// what another device changed since.
async function noteOccurrencesHeld(records) {
  const gen = sessionGen
  const queued = new Set((await outbox.getOps(did)).map((op) => op.key))
  if (gen !== sessionGen) return
  for (const r of records) {
    const key = outbox.opKey(did, C_.checkin, r?.rkey, r?.space)
    const seen = seenKey(r?.rkey, r?.space)
    if (r?.rkey && !queued.has(key) && !journal.has(key) && !_occSeen.has(seen)) _occSeen.set(seen, r.value)
  }
}

const isOccurrencePut = (op) => op.type === 'put' && op.collection === svc.TRACKER_COLLECTIONS.checkin
// The PDS refused a put because the record isn't the version it named.
const isSwapRefused = (e) => e?.code === 'InvalidSwap' || (e?.status === 400 && /record was at/i.test(String(e?.message || '')))

// The record an occurrence put writes: this device's copy merged with the
// PDS's (utils/checkinFlowMerge.js), so another device's answers, entries
// and finishedAt survive. `swap` is the version it was merged from, as
// putRecord's `swapRecord` takes it: a cid (undefined where the host gave
// none), or null for no record, so one the read didn't show is never written
// over. A space's put takes none. A retryable failure leaves the op queued.
async function mergedOccurrence(op) {
  let held = null
  try {
    held = op.space
      ? await spaceSvc.getSpaceRecord(agent, op.space, did, op.collection, op.rkey)
      : (await agent.com.atproto.repo.getRecord({ repo: did, collection: op.collection, rkey: op.rkey }))?.data
  } catch (e) {
    if (!isRecordNotFound(e) && worthReading(e)) throw e
  }
  const server = held?.value || null
  if (!server) return { record: op.record, swap: null }
  const seen = seenKey(op.rkey, op.space)
  const base = _occSeen.has(seen) ? _occSeen.get(seen) : op.base ?? null
  const merged = mergeOccurrenceValues(op.record, server, base)
  return { record: !op.space && namesSpace(merged) ? op.record : merged, swap: held.cid || undefined }
}

// How many times one pass reads, merges and writes an occurrence that keeps
// changing on the PDS between the read and the put.
const OCCURRENCE_TRIES = 5

// Writes an occurrence over the version it was merged from, never over one
// that landed since: then it is read and merged again. Resolves to the record
// written, or null when it wasn't: the session changed, or it was still
// changing after the last try.
async function putMergedOccurrence(op, gen) {
  for (let i = 0; i < OCCURRENCE_TRIES; i++) {
    const { record, swap } = await mergedOccurrence(op)
    if (gen !== sessionGen) return null
    try {
      if (op.space) await spaceSvc.putSpaceRecord(agent, op.space, did, op.collection, op.rkey, record)
      else await agent.com.atproto.repo.putRecord({ repo: did, collection: op.collection, rkey: op.rkey, record, ...(swap === undefined ? {} : { swapRecord: swap }) })
      return record
    } catch (e) {
      if (gen !== sessionGen || !isSwapRefused(e)) throw e
    }
  }
  return null
}

// After an occurrence put: what the PDS holds now is what this device saw.
// With a newer local edit queued, that edit was built from this op's record,
// so the record is its base. Otherwise the merged copy is shown here too.
function occurrenceFlushed(op, written) {
  const j = journal.get(op.key)
  const newer = !!j && j.op.id !== op.id
  _occSeen.set(seenKey(op.rkey, op.space), newer ? op.record : written)
  if (newer || written === op.record || sameOccurrence(written, op.record)) return
  if (j) j.op = { ...j.op, record: written }
  set({ checkinRecords: state.checkinRecords.map((r) => (r.rkey === op.rkey && (r.space || null) === (op.space || null) ? { ...r, value: written } : r)) })
  persist()
}

// The entry URIs an occurrence lists, minus those that belong to `trackerUri`
// (looked up in its current entries) and any named in `also`.
function entriesWithout(entries, trackerUri, also = []) {
  const mine = new Set(also.filter(Boolean))
  for (const e of state.entriesByTracker[trackerUri] || []) {
    if (e.uri) mine.add(e.uri)
    if (e.rkey) mine.add(entryUriOf({ entryRkey: e.rkey }, trackerUri))
  }
  return (entries || []).filter((u) => !mine.has(u))
}
// An entry is kept where its tracker is.
const entryUriOf = ({ entryRkey, entryUri } = {}, trackerUri = null) => {
  if (entryUri || !entryRkey) return entryUri || null
  const space = spaceOfUri(trackerUri)
  return space ? buildSpaceRecordUri(space, did, C_.entry, entryRkey) : svc.buildAtUri(did, C_.entry, entryRkey)
}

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
  if (!cur || !trackerUri || !mayAnswer(cur, trackerUri)) return { ok: false }
  const v = cur.value
  const answered = (v.answered || []).includes(trackerUri) ? v.answered : [...(v.answered || []), trackerUri]
  const skipped = (v.skipped || []).filter((u) => u !== trackerUri)
  let entries = v.entries || []
  const tracker = currentTracker(trackerUri)
  const uri = entryUriOf(opts, trackerUri)
  if (uri && mayAnswer(cur, uri) && (!tracker || usesTidRkey(tracker)) && !entries.includes(uri) && entries.length < MAX_OCCURRENCE_ENTRIES) {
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
  if (!cur || !trackerUri || !mayAnswer(cur, trackerUri)) return { ok: false }
  const v = cur.value
  const skipped = (v.skipped || []).includes(trackerUri) ? v.skipped : [...(v.skipped || []), trackerUri]
  const answered = (v.answered || []).filter((u) => u !== trackerUri)
  const entries = entriesWithout(v.entries, trackerUri, [entryUriOf({ entryRkey, entryUri }, trackerUri)])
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
  const entries = entriesWithout(v.entries, trackerUri, [entryUriOf({ entryRkey, entryUri }, trackerUri)])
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

// Read the user's raw Bluesky profile record, to see whether there is one to
// import. null when there is none; throws when it couldn't be read.
export async function getBskyProfileRecord() {
  if (!agent || !did) return null
  return svc.loadBskyProfileRecord(agent, did)
}

// Copy the user's existing Bluesky profile into our custom profile record. The
// avatar/banner blobs are re-referenced by CID from the same repo (no re-upload).
// Returns { ok, empty } — `empty` when there was no Bluesky profile to import.
// Throws when it couldn't be read.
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
// Record that a level was said (so it isn't said again), in the public progress
// record: never a level private spaces lifted (utils/levelClaim.js). Also used
// to silently initialize claimedLevel for existing accounts.
export function markLevelClaimed(level) {
  return saveProgress({ claimedLevel: Math.max(0, Math.floor(level) || 0) })
}
// The same on this device alone (`levelSaid`, in its snapshot and never a
// record), where your own level counts whole.
export function markLevelSaid(level) {
  if (!did) return
  set({ levelSaid: Math.max(0, Math.floor(level) || 0) })
  persist()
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
  const me = did
  let referrerDid = ref
  if (!ref.startsWith('did:')) {
    try {
      referrerDid = await resolveHandleToDid(ref)
    } catch (e) {
      // Only the answer that there is no such handle lets go of an invite: one
      // that couldn't be asked about is asked again with the next load.
      if (!/HTTP 400$/.test(e?.message || '')) return
      referrerDid = null
    }
    if (did !== me || getPendingRef() !== ref) return
  }
  if (!referrerDid || referrerDid === did) {
    clearPendingRef() // nobody, or yourself: discard silently
    set({ pendingReferrer: null }) // and whoever waits for it hears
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
  const res = await recordReferral(pending.did, getPendingVia())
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

// Seed a batch of starter trackers (and optional persona areas) chosen in the
// onboarding wizard. `items` is [{ id, substrate, fields, past?, space? }] where `fields` is
// already shaped for createTracker (`past`: how far back a tracker counting
// another app's records starts, 'all' or a local day; utils/appSuggestions.js
// #pastFor; `space`: the private space one chosen for it is made in, as
// createTracker's `opts.space`: the screen makes the space first, over the
// network, and the store never does); `groups` is [{ name, ids }] where `ids`
// reference item ids to gather into an area (createArea; an `icon` is no
// longer written). Duplicate ids are created once, so
// presets shared by several personas collapse into a single tracker that can sit
// in multiple folders. Everything rides the offline-first path, so seeding works
// offline and syncs later. Returns the created trackers.
export async function seedOnboarding(items = [], groups = []) {
  if (noAccount()) return []
  const uriById = new Map()
  const pastOf = new Map()
  const created = []
  for (const it of items) {
    if (!it || !it.substrate || (it.id && uriById.has(it.id))) continue
    const t = await createTracker(it.substrate, it.fields, it.space ? { space: it.space } : {})
    if (!t) break // no room for the rest (D-43)
    if (it.id) uriById.set(it.id, t.uri)
    created.push(t)
    if (it.past) pastOf.set(t.uri, it.past)
  }
  // Each group is an area (D-27), made quietly: no icon, no description.
  for (const g of groups || []) {
    const members = (g.ids || []).map((id) => uriById.get(id)).filter(Boolean)
    if (!members.length) continue
    await createArea({ name: g.name, members }, { quiet: true })
  }
  // Kick off the first sync for any auto-tracking (e.g. teal.fm) trackers seeded
  // here, so their data starts materializing without waiting for the next load().
  // One suggested from another app starts with some of its past (D-45): an
  // import derives every day it reads, today's too, so it stands in for the
  // forward sync. Quiet either way; one that fails (offline) is left to the
  // next load's forward sync, and its past to the tracker's settings.
  for (const t of created) {
    if (!hasConnection(t)) continue
    const past = pastOf.get(t.uri)
    const first = past === 'all' ? onceFree(t.uri, () => backfillConnectedTracker(t)) : past ? onceFree(t.uri, () => importPastFrom(t, past)) : refreshConnection(t)
    first?.catch?.(() => {})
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
  return state.graph.allFollows.has(subjectDid)
}
export function isLiked(subjectUri) {
  return state.likes.some((l) => l.value?.subject === subjectUri)
}
export function isBlocked(subjectDid) {
  return state.graph.allBlocks.has(subjectDid)
}
// The DIDs the viewer has blocked (their OUTGOING blocks), those who use this
// app first — passed to the feed/notification services so a just-tapped Block
// hides content immediately, before the record is indexed. The reverse direction (who blocked me) is only
// knowable from the AppView and is added there.
export function blockedDids() {
  return blockList(state.graph)
}
// The account-wide engagement default (falls back to 'everyone').
export function getDefaultEngagement() {
  return state.settings?.value?.defaultEngagement || 'everyone'
}
// The visibility new trackers and copies get when the flow doesn't pick one
// (D-6, D-20): 'public' until the account says otherwise, and 'unlisted' while
// what it says hasn't been read (utils/healthData.js#startsAs). Never a health
// tracker's, which is always asked (D-35).
export function getDefaultVisibility() {
  return startsAs(state.settings?.value, { known: settingsSettled() })
}
export function useDefaultVisibility() {
  return useSyncExternalStore(subscribePartsState, getDefaultVisibility)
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
  return useSyncExternalStore(subscribePartsState, checkinsKnown)
}
// Both setups, where the account has a private space: one that hasn't been
// read may hold check-ins. A copy saved before there were any stands for both.
const checkinsKnown = () => singletonKnown('checkinSetup') && (!privatePartSpace() || singletonKnown('privateCheckins') || _copyBeforePrivate)
export function useCheckinOccurrences() {
  return useSyncExternalStore(subscribe, () => state.checkinRecords)
}
export function useTrackers() {
  return useSyncExternalStore(subscribe, () => state)
}
// The whole store, non-reactive: for code outside React (an effect deciding
// the first-run gate with needsOnboarding(getTrackerState(), getSync())).
export function getTrackerState() {
  return state
}
// The free limits (D-43) and how many more trackers and boards they leave
// (`room`, above), for a screen that offers to make one.
export function useRoom() {
  return useSyncExternalStore(subscribe, () => state.room)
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
