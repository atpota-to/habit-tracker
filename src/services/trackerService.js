// PDS CRUD for the tracker substrates + shared entries.
// Everything writes to the signed-in user's own repo via the OAuth agent
// (oauthClient.agent.com.atproto.repo.*). Reads of your own data use listRecords
// and getRecord, straight from your host where its address is known (ownRepo.js):
// the loaders take the agent, or the one reader a whole load shares.
//
// Substrate recut (see docs/tracker-framework-build-spec.md §2a/§2b):
//   number  — one scalar per day (absorbs habit/target/average)
//   time    — start/stop-clock sessions, many per day (duration seconds in value)
//   list    — a running log, many timestamped pages per day (absorbs logbook)
//   dataset — a structured multi-field form/table, many rows per day
//   project — milestones (manual + linked), no per-day entries
//
// Key patterns (from anisota):
// - trackers use TID rkeys.
// - NUMBER entries use a deterministic rkey so re-logging a day upserts the same
//   record (one datapoint per tracker per day).
// - TIME/LIST/DATASET entries append with fresh TID rkeys (many per day) and share
//   the `entry` collection with number; the two rkey spaces are disjoint (no collision).
// - project milestone edits are serialized read-merge-write putRecords so two
//   quick toggles can't clobber each other (playerStateService write-chain). The
//   same chokepoint strips derived `done`/`doneAt` off any LINKED milestone row.

import { generateTid, tidFrom, deterministicEntryRkey } from '../utils/tid.js'
import { buildSpaceRecordUri } from '../utils/spaceUri.js'
import { isRecordMissing } from '../utils/recordNotFound.js'
import { eachCursor, rowsOf } from '../utils/eachCursor.js'
import { ownReads } from './ownRepo.js'

// Single source of truth for the namespace — the only place to touch on rename.
export const NS = 'app.ethogram'
/** What the app's records were called until 2026-12-27. An account that kept some then has used the app. */
export const NS_BEFORE = 'to.atpota.tracker'
export const TRACKER_COLLECTIONS = {
  number: `${NS}.number`,
  time: `${NS}.time`,
  list: `${NS}.list`,
  dataset: `${NS}.dataset`,
  game: `${NS}.game`,
  project: `${NS}.project`,
  entry: `${NS}.entry`,
  // The private part of a public dataset row (D-26, P8.3): only ever in the
  // owner's personal space, same rkey as its entry, never named by it.
  entryPart: `${NS}.entryPart`,
  folder: `${NS}.folder`,
  // The private part of an area (D-27, P8.4): only ever in the owner's
  // personal space, same rkey as its folder, never named by it.
  folderPart: `${NS}.folderPart`,
  challenge: `${NS}.challenge`,
  challengeParticipant: `${NS}.challengeParticipant`,
  comment: `${NS}.comment`,
  follow: `${NS}.follow`,
  like: `${NS}.like`,
  block: `${NS}.block`,
  dashboard: `${NS}.dashboard`,
  dashboardWidget: `${NS}.dashboard.widget`,
  preferences: `${NS}.preferences`,
  progress: `${NS}.progress`,
  referral: `${NS}.referral`,
  profile: `${NS}.profile`,
  timer: `${NS}.timer`,
  // Check-ins (decisions D-1, D-2). The two NSIDs differ by one letter: always
  // go through these keys, never a string literal. `checkins` is the setup
  // singleton (rkey 'self'); `checkin` is one record per occurrence.
  checkins: `${NS}.checkins`,
  checkin: `${NS}.checkin`,
  // Settings nobody else needs, and the check-ins' times (D-50): a singleton
  // only ever in the owner's personal space.
  privateSettings: `${NS}.privateSettings`,
}
// The six tracker substrates that carry their own collection.
export const TRACKER_SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
// @deprecated alias — remove after the substrate sweep lands everywhere.
export const TRACKER_KINDS = TRACKER_SUBSTRATES

const nowIso = () => new Date().toISOString()

export function todayLocalDate(d = new Date()) {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

export function buildAtUri(did, collection, rkey) {
  return `at://${did}/${collection}/${rkey}`
}

// ---------- trackers ----------

// Create a tracker. `fields` are the substrate-specific properties (name,
// inputMethod, goal, fields[], rollups, …). Adds $type/createdAt/updatedAt and a
// visibility default.
export async function createTracker(agent, did, substrate, fields = {}) {
  const collection = TRACKER_COLLECTIONS[substrate]
  if (!collection) throw new Error(`Unknown tracker substrate: ${substrate}`)
  const rkey = generateTid()
  const record = {
    $type: collection,
    visibility: 'unlisted',
    ...fields,
    createdAt: nowIso(),
    updatedAt: nowIso(),
  }
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
  return { substrate, rkey, uri: res?.data?.uri || buildAtUri(did, collection, rkey), cid: res?.data?.cid || null, value: record }
}

// Every record of one of the user's own collections, a page of rows at a time.
// With `cuts`, a list longer than a page is read in ranges where your host
// allows it (ownRepo.js#listInRanges), and comes as one page, in the same order.
async function eachPage(agent, did, collection, take, cuts) {
  const reads = ownReads(agent)
  const page = { repo: did, collection, limit: 100 }
  let read = (cuts && (await reads.listInRanges?.(page, cuts))) || null
  await eachCursor(async (cursor) => {
    const res = read ? { data: read } : await reads.com.atproto.repo.listRecords({ ...page, cursor })
    read = null
    take(rowsOf(res, 'records'))
    return res.data.cursor
  })
}

const daysAgo = (days) => Date.now() - days * 24 * 60 * 60 * 1000

// Where a repo's entries are cut into ranges. A number's day is keyed by a
// hash, spread evenly over a to z and 2 to 7. Everything else is a TID, which
// sorts by its time and starts with a 3: those go by their age.
export const entryCuts = () => ['v', 'r', 'n', 'j', 'f', 'b', '5', ...[60, 180, 365, 730].map((days) => tidFrom(daysAgo(days) * 1000))]

// And its check-in occurrences, `<check-in>-<day>-<n>`: each check-in of the
// `setup`, by age. One that was removed since is read with the one above it.
const occurrenceCuts = (setup) => {
  const ids = (Array.isArray(setup?.value?.checkins) ? setup.value.checkins : []).map((c) => c?.id).filter((id) => typeof id === 'string' && id)
  return ids.slice(0, 4).flatMap((id) => [-1, 180, 365, 730].map((days) => `${id}-${new Date(daysAgo(days)).toISOString().slice(0, 10)}`))
}

// Load all of one substrate from the user's repo.
export async function loadTrackersOfKind(agent, did, substrate) {
  const out = []
  await eachPage(agent, did, TRACKER_COLLECTIONS[substrate], (page) => {
    for (const r of page) {
      const rkey = r.uri.split('/').pop()
      out.push({ substrate, uri: r.uri, cid: r.cid, rkey, value: r.value })
    }
  })
  return out
}

// Load all trackers (all six substrates), newest first. A substrate whose read
// fails reads as empty, unless `onError(substrate, error)` says what to use
// instead: the store passes the trackers it already holds, so one failed read
// can't make a whole substrate vanish until the next good load.
export async function loadAllTrackers(agent, did, { onError } = {}) {
  const lists = await Promise.all(
    TRACKER_SUBSTRATES.map((s) => loadTrackersOfKind(agent, did, s).catch((e) => (onError ? onError(s, e) : []))),
  )
  return lists
    .flat()
    .sort((a, b) => String(b.value?.updatedAt || b.value?.createdAt || '').localeCompare(String(a.value?.updatedAt || a.value?.createdAt || '')))
}

// Load all folders (groups) from the user's repo, newest first.
export async function loadFolders(agent, did) {
  const out = await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.folder)
  return out.sort((a, b) =>
    String(b.value?.updatedAt || b.value?.createdAt || '').localeCompare(String(a.value?.updatedAt || a.value?.createdAt || '')),
  )
}

// Load one collection from the user's own repo as generic { uri, cid, rkey, value }.
async function loadOwnCollection(agent, did, collection, cuts) {
  const out = []
  const take = (page) => {
    for (const r of page) out.push({ uri: r.uri, cid: r.cid, rkey: r.uri.split('/').pop(), value: r.value })
  }
  await eachPage(agent, did, collection, take, cuts)
  return out
}

const byNewest = (a, b) =>
  String(b.value?.updatedAt || b.value?.createdAt || '').localeCompare(String(a.value?.updatedAt || a.value?.createdAt || ''))

// Challenges the user created (in their own repo), newest first.
export async function loadChallenges(agent, did) {
  return (await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.challenge)).sort(byNewest)
}

// The user's own challengeParticipant records (challenges they've joined).
export async function loadParticipations(agent, did) {
  return (await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.challengeParticipant)).sort(byNewest)
}

// The user's own follow records (accounts they follow). value.subject is a DID.
export async function loadFollows(agent, did) {
  return (await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.follow)).sort(byNewest)
}

// The user's own like records (activity they've liked). value.subject is an AT-URI.
export async function loadLikes(agent, did) {
  return (await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.like)).sort(byNewest)
}

// The user's own block records (accounts they've blocked). value.subject is a DID.
export async function loadBlocks(agent, did) {
  return (await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.block)).sort(byNewest)
}

// The user's analytics dashboards (report layouts), newest first. Each carries an
// ordered `widgets` array of dashboardWidget AT-URIs.
export async function loadDashboards(agent, did) {
  return (await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.dashboard)).sort(byNewest)
}

// Every dashboard widget in the repo (flat). The UI resolves each dashboard's
// ordered widgets by looking up its `widgets` URIs in this set.
export async function loadDashboardWidgets(agent, did) {
  return (await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.dashboardWidget)).sort(byNewest)
}

// ---------- singletons (rkey 'self') ----------

// Read one of the user's 'self' singletons. Null when the record doesn't exist
// (a first run: expected, not an error; utils/recordNotFound.js); any OTHER
// failure throws, and so does an answer with no record in it. The store then
// keeps what it had, because every singleton is merge-written: a failed read
// taken for "no record" would make the next save rebuild the record from {}
// and wipe every field it didn't touch on the PDS.
async function loadSingleton(agent, did, collection) {
  const reads = ownReads(agent)
  try {
    const res = await reads.com.atproto.repo.getRecord({ repo: did, collection, rkey: 'self' })
    const value = res?.data?.value
    if (!value || typeof value !== 'object') throw new Error(`${collection} wasn't read`)
    return { uri: res.data.uri, cid: res.data.cid || null, rkey: 'self', value }
  } catch (e) {
    const list = async () => (await reads.com.atproto.repo.listRecords({ repo: did, collection, limit: 100 })).data
    if (await isRecordMissing(e, 'self', list)) return null
    throw e
  }
}

// ---------- preferences (singleton per user, rkey 'self') ----------

// Read the user's synced preferences record. Returns null when none exists yet
// (first run); throws on a failed read (loadSingleton).
export function loadPreferences(agent, did) {
  return loadSingleton(agent, did, TRACKER_COLLECTIONS.preferences)
}

// ---------- check-ins (setup singleton + one record per occurrence) ----------

// Read the user's check-in setup (every check-in's id, name, ordered trackers
// and schedule shape). Returns null when none exists yet, like loadPreferences.
// Unlike the other singleton loaders, any OTHER failure throws: the store then
// keeps what it had, so a failed read never looks like "no check-ins" and the
// next edit can't rebuild the record from {} over every check-in on the PDS.
export function loadCheckins(agent, did) {
  return loadSingleton(agent, did, TRACKER_COLLECTIONS.checkins)
}

// Chronological occurrence order: by local day, then start time (a morning
// check-in sorts before the evening one), then rkey. Exported so the store's
// optimistic upserts sort exactly like a fresh load.
export function byOccurrence(a, b) {
  return (
    String(a.value?.date || '').localeCompare(String(b.value?.date || '')) ||
    String(a.value?.startedAt || '').localeCompare(String(b.value?.startedAt || '')) ||
    String(a.rkey || '').localeCompare(String(b.rkey || ''))
  )
}

// Every check-in occurrence record in the repo (paged; listRecords has no date
// filter, so this reads them all), oldest first. `setup` is the same load's
// read of the setup (a promise), which says how the list may be cut.
export async function loadCheckinRecords(agent, did, { setup = null } = {}) {
  const known = Promise.resolve(setup).catch(() => null)
  const cuts = async () => occurrenceCuts(await known)
  return (await loadOwnCollection(agent, did, TRACKER_COLLECTIONS.checkin, cuts)).sort(byOccurrence)
}

// ---------- running timer (singleton per user, rkey 'self') ----------

// Read the user's currently-running time clock, if any. Returns null when no
// clock is running (the record is absent) — expected, not an error. Present ⇒ a
// session is running (possibly started on another device). Throws on a failed
// read, so a network blip never reads as "the clock stopped".
export function loadRunningTimer(agent, did) {
  return loadSingleton(agent, did, TRACKER_COLLECTIONS.timer)
}

// ---------- progress (singleton per user, rkey 'self') ----------

// Read the user's leveling/progression record (equipped flair + claimedLevel).
// Returns null when none exists yet — expected, not an error (the level itself is
// always derived from activity records regardless of whether this exists).
// Throws on a failed read (loadSingleton).
export function loadProgress(agent, did) {
  return loadSingleton(agent, did, TRACKER_COLLECTIONS.progress)
}

// ---------- referral (singleton per user, rkey 'self') ----------

// Read the user's referral record (who referred them). Returns null when none
// exists — the common case (most users weren't referred). Throws on a failed
// read, so a blip can't reopen the "who invited you" offer.
export function loadReferral(agent, did) {
  return loadSingleton(agent, did, TRACKER_COLLECTIONS.referral)
}

// ---------- profile (singleton per user, rkey 'self') ----------

// Read the user's custom app-profile record (displayName/description/avatar/
// banner). Returns null when none exists yet — the common case for a fresh
// account, in which the app falls back to the Bluesky profile per-field.
// Throws on a failed read (loadSingleton).
export function loadProfile(agent, did) {
  return loadSingleton(agent, did, TRACKER_COLLECTIONS.profile)
}

// Read the user's raw app.bsky.actor.profile record from their own repo. Used by
// onboarding to (a) detect whether they already have a Bluesky profile and (b)
// import its fields (displayName/description + the avatar/banner blob refs, which
// stay valid re-referenced within the same repo — no re-upload). Returns the
// record value, or null when they have no Bluesky profile record; throws on a
// failed read (loadSingleton).
export async function loadBskyProfileRecord(agent, did) {
  return (await loadSingleton(agent, did, 'app.bsky.actor.profile'))?.value ?? null
}

// Overwrite a tracker's fields (merge onto existing record).
export async function updateTracker(agent, did, substrate, rkey, fields = {}) {
  const collection = TRACKER_COLLECTIONS[substrate]
  const existing = await agent.com.atproto.repo.getRecord({ repo: did, collection, rkey })
  const record = {
    ...existing.data.value,
    ...fields,
    $type: collection,
    updatedAt: nowIso(),
  }
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
  return { substrate, rkey, uri: res?.data?.uri || buildAtUri(did, collection, rkey), cid: res?.data?.cid || null, value: record }
}

// Delete a tracker record. Entry cascade is driven by the store (it knows the
// tracker's entries) — this only removes the tracker record itself.
export async function deleteTracker(agent, did, substrate, rkey) {
  const collection = TRACKER_COLLECTIONS[substrate]
  await agent.com.atproto.repo.deleteRecord({ repo: did, collection, rkey })
}

// ---------- entries ----------

// NUMBER: upsert one datapoint for a tracker on a date via the deterministic day
// rkey. `value` is already scaled (int); toggle uses 1/0. `visibility` should be
// copied from the parent tracker. Always stamps trackerKind:'number'.
export async function logNumber(agent, did, { trackerUri, date, value, note, visibility = 'unlisted' }) {
  const collection = TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(trackerUri, date)
  const record = {
    $type: collection,
    tracker: trackerUri,
    trackerKind: 'number',
    date,
    value,
    visibility,
    createdAt: nowIso(),
  }
  if (note) record.note = note
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
  return { rkey, uri: res?.data?.uri || buildAtUri(did, collection, rkey), cid: res?.data?.cid || null, value: record }
}

// LIST + DATASET: append an entry with a fresh TID rkey (many per day). The
// `value` field is SUBSTRATE-CONDITIONAL (R15):
//   list    → value:1 (keeps count/streak/leaderboard math uniform)
//   dataset → value OMITTED entirely (fields[] carries the data; a phantom
//             value:1 would corrupt SUM(value) leaderboard/leveling math).
// `trackerKind` carries the substrate string.
export async function appendEntry(
  agent,
  did,
  { trackerUri, substrate, date, note, title, choice, fields, images, visibility = 'unlisted' },
) {
  const collection = TRACKER_COLLECTIONS.entry
  const rkey = generateTid()
  const record = {
    $type: collection,
    tracker: trackerUri,
    trackerKind: substrate,
    date,
    visibility,
    createdAt: nowIso(),
  }
  if (substrate === 'list') record.value = 1
  // dataset: no value key.
  if (title) record.title = title
  if (note) record.note = note
  if (choice) record.choice = choice
  if (Array.isArray(fields) && fields.length) record.fields = fields
  if (Array.isArray(images) && images.length) record.images = images
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
  return { rkey, uri: res?.data?.uri || buildAtUri(did, collection, rkey), cid: res?.data?.cid || null, value: record }
}

// All entries for one tracker (filtered client-side by the tracker URI).
export async function loadEntries(agent, did, trackerUri) {
  const out = []
  await eachPage(agent, did, TRACKER_COLLECTIONS.entry, (page) => {
    for (const r of page) {
      if (r.value?.tracker === trackerUri) {
        out.push({ uri: r.uri, cid: r.cid, rkey: r.uri.split('/').pop(), value: r.value })
      }
    }
  })
  return out.sort(byEntryTime)
}

// Chronological entry order: by civil date, then createdAt within a day (list and
// dataset trackers carry several timestamped entries per day; number has one).
// Exported so the store's optimistic mutations sort exactly like a fresh load.
export function byEntryTime(a, b) {
  return (
    String(a.value?.date || '').localeCompare(String(b.value?.date || '')) ||
    String(a.value?.createdAt || '').localeCompare(String(b.value?.createdAt || ''))
  )
}

// All entries in the repo, grouped by tracker URI → { [trackerUri]: entry[] }.
// Used by the dashboard to show per-tracker state with a single read.
export async function loadEntriesByTracker(agent, did) {
  const byTracker = {}
  const take = (page) => {
    for (const r of page) {
      const t = r.value?.tracker
      if (!t) continue
      ;(byTracker[t] ||= []).push({ uri: r.uri, cid: r.cid, rkey: r.uri.split('/').pop(), value: r.value })
    }
  }
  await eachPage(agent, did, TRACKER_COLLECTIONS.entry, take, entryCuts)
  for (const t of Object.keys(byTracker)) {
    byTracker[t].sort(byEntryTime)
  }
  return byTracker
}

export async function deleteEntry(agent, did, rkey) {
  await agent.com.atproto.repo.deleteRecord({ repo: did, collection: TRACKER_COLLECTIONS.entry, rkey })
}

// Remove a logged NUMBER day by recomputing its deterministic rkey.
export async function deleteEntryForDate(agent, did, trackerUri, date) {
  const rkey = await deterministicEntryRkey(trackerUri, date)
  await deleteEntry(agent, did, rkey)
}

// ---------- project milestones (serialized read-merge-write) ----------

// A LINKED milestone (one carrying `trackerUri`) derives its completion at read
// time from the linked tracker's goal status — it must NEVER persist `done`/
// `doneAt`. This is the single write chokepoint that enforces that invariant, so
// no mutator (rename/move/remove/relink/toggle) can leak a derived flag onto disk.
function stripLinkedDone(milestones) {
  if (!Array.isArray(milestones)) return milestones
  return milestones.map((m) => {
    if (m && m.trackerUri) {
      const { done, doneAt, ...rest } = m
      return rest
    }
    return m
  })
}

let _projectWriteChain = Promise.resolve()

// `space` (an atproto Spaces URI) reads and writes the project in that
// permissioned repo. Without it a project kept in a space would be read from,
// and rewritten into, the PUBLIC repo: a public copy of a private project.
async function _mutateProjectImpl(agent, did, rkey, mutator, space) {
  const collection = TRACKER_COLLECTIONS.project
  const ns = space ? agent.com.atproto.space : agent.com.atproto.repo
  const where = space ? { space, repo: did, collection, rkey } : { repo: did, collection, rkey }
  const existing = await ns.getRecord(where)
  const value = { ...existing.data.value }
  const next = mutator(value) || value
  if (Array.isArray(next.milestones)) next.milestones = stripLinkedDone(next.milestones)
  next.$type = collection
  next.updatedAt = nowIso()
  const res = await ns.putRecord({ ...where, record: next })
  const uri = space ? buildSpaceRecordUri(space, did, collection, rkey) : res?.data?.uri || buildAtUri(did, collection, rkey)
  return { substrate: 'project', rkey, uri, cid: res?.data?.cid || null, ...(space ? { space } : {}), value: next }
}

// Serialize project writes so concurrent edits don't lose updates. The mutator
// MUST NOT return `done`/`doneAt` on any row carrying `trackerUri` — the
// chokepoint strips them regardless, but callers should not rely on it silently.
// Pass `{ space }` for a project that lives in a space. (The store's own
// milestone writes go through trackerStore#putProject and the outbox; this is
// the direct-to-PDS path.)
export function mutateProject(agent, did, rkey, mutator, { space = null } = {}) {
  const run = _projectWriteChain.then(() => _mutateProjectImpl(agent, did, rkey, mutator, space))
  _projectWriteChain = run.then(
    () => {},
    () => {},
  )
  return run
}

// Toggle a MANUAL milestone's done flag (sets/clears doneAt). REFUSES linked rows:
// a milestone with `trackerUri` derives completion and is left untouched.
export function toggleMilestone(agent, did, rkey, milestoneId, opts = {}) {
  return mutateProject(agent, did, rkey, (project) => {
    const milestones = (project.milestones || []).map((m) => {
      if (m.id !== milestoneId) return m
      if (m.trackerUri) return m // linked → derived, refuse manual toggle
      return { ...m, done: !m.done, doneAt: !m.done ? nowIso() : undefined }
    })
    return { ...project, milestones }
  }, opts)
}

// Percent complete for a project record (weighted; default weight 1). Linked
// milestones resolve via `resolveDone(m) -> bool|null` (null = indeterminate,
// counted in the denominator but never the numerator); manual milestones default
// to `m.done`.
export function projectPercent(project, { resolveDone } = {}) {
  const milestones = project?.milestones || []
  if (!milestones.length) return 0
  const total = milestones.reduce((s, m) => s + (m.weight || 1), 0)
  const isDone = (m) => {
    if (m.trackerUri) return resolveDone ? resolveDone(m) === true : false
    return !!m.done
  }
  const done = milestones.filter(isDone).reduce((s, m) => s + (m.weight || 1), 0)
  return total ? done / total : 0
}
