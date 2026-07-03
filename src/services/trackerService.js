// PDS CRUD for the five tracker types + shared entries.
// Everything writes to the signed-in user's own repo via the OAuth agent
// (oauthClient.agent.com.atproto.repo.*). Reads of your own data use listRecords.
//
// Key patterns (from anisota):
// - trackers use TID rkeys; entries use a deterministic rkey so re-logging a day
//   upserts the same record (one datapoint per tracker per day).
// - project milestone edits are serialized read-merge-write putRecords so two
//   quick toggles can't clobber each other (playerStateService write-chain).

import { generateRkey, deterministicEntryRkey } from '../utils/tid.js'

// Single source of truth for the namespace — the only place to touch on rename.
export const NS = 'to.atpota.tracker'
export const TRACKER_COLLECTIONS = {
  habit: `${NS}.habit`,
  target: `${NS}.target`,
  average: `${NS}.average`,
  project: `${NS}.project`,
  logbook: `${NS}.logbook`,
  entry: `${NS}.entry`,
  folder: `${NS}.folder`,
  challenge: `${NS}.challenge`,
  challengeParticipant: `${NS}.challengeParticipant`,
  comment: `${NS}.comment`,
  follow: `${NS}.follow`,
  like: `${NS}.like`,
  dashboard: `${NS}.dashboard`,
  dashboardWidget: `${NS}.dashboard.widget`,
  preferences: `${NS}.preferences`,
  progress: `${NS}.progress`,
  referral: `${NS}.referral`,
}
export const TRACKER_KINDS = ['habit', 'target', 'average', 'project', 'logbook']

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

// Create a tracker. `fields` are the kind-specific properties (name, polarity,
// targetValue, ...). Adds $type/createdAt/updatedAt and a visibility default.
export async function createTracker(agent, did, kind, fields = {}) {
  const collection = TRACKER_COLLECTIONS[kind]
  if (!collection) throw new Error(`Unknown tracker kind: ${kind}`)
  const rkey = generateRkey()
  const record = {
    $type: collection,
    visibility: 'unlisted',
    ...fields,
    createdAt: nowIso(),
    updatedAt: nowIso(),
  }
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
  return { kind, rkey, uri: res?.data?.uri || buildAtUri(did, collection, rkey), cid: res?.data?.cid || null, value: record }
}

// Load all of one kind from the user's repo.
export async function loadTrackersOfKind(agent, did, kind) {
  const collection = TRACKER_COLLECTIONS[kind]
  const out = []
  let cursor
  do {
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection, limit: 100, cursor })
    const page = res?.data?.records || []
    for (const r of page) {
      const rkey = r.uri.split('/').pop()
      out.push({ kind, uri: r.uri, cid: r.cid, rkey, value: r.value })
    }
    cursor = res?.data?.cursor
  } while (cursor)
  return out
}

// Load all trackers (all four kinds), newest first.
export async function loadAllTrackers(agent, did) {
  const lists = await Promise.all(TRACKER_KINDS.map((k) => loadTrackersOfKind(agent, did, k).catch(() => [])))
  return lists
    .flat()
    .sort((a, b) => String(b.value?.updatedAt || b.value?.createdAt || '').localeCompare(String(a.value?.updatedAt || a.value?.createdAt || '')))
}

// Load all folders (groups) from the user's repo, newest first.
export async function loadFolders(agent, did) {
  const collection = TRACKER_COLLECTIONS.folder
  const out = []
  let cursor
  do {
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection, limit: 100, cursor })
    const page = res?.data?.records || []
    for (const r of page) {
      out.push({ uri: r.uri, cid: r.cid, rkey: r.uri.split('/').pop(), value: r.value })
    }
    cursor = res?.data?.cursor
  } while (cursor)
  return out.sort((a, b) =>
    String(b.value?.updatedAt || b.value?.createdAt || '').localeCompare(String(a.value?.updatedAt || a.value?.createdAt || '')),
  )
}

// Load one collection from the user's own repo as generic { uri, cid, rkey, value }.
async function loadOwnCollection(agent, did, collection) {
  const out = []
  let cursor
  do {
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection, limit: 100, cursor })
    const page = res?.data?.records || []
    for (const r of page) out.push({ uri: r.uri, cid: r.cid, rkey: r.uri.split('/').pop(), value: r.value })
    cursor = res?.data?.cursor
  } while (cursor)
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

// ---------- preferences (singleton per user, rkey 'self') ----------

// Read the user's synced preferences record. Returns null when none exists yet
// (first run) — a missing record is expected, not an error.
export async function loadPreferences(agent, did) {
  const collection = TRACKER_COLLECTIONS.preferences
  try {
    const res = await agent.com.atproto.repo.getRecord({ repo: did, collection, rkey: 'self' })
    return { uri: res?.data?.uri, cid: res?.data?.cid || null, rkey: 'self', value: res?.data?.value || {} }
  } catch (e) {
    // RecordNotFound (or the whole collection missing) → treat as "no prefs yet".
    return null
  }
}

// ---------- progress (singleton per user, rkey 'self') ----------

// Read the user's leveling/progression record (equipped flair + claimedLevel).
// Returns null when none exists yet — expected, not an error (the level itself is
// always derived from activity records regardless of whether this exists).
export async function loadProgress(agent, did) {
  const collection = TRACKER_COLLECTIONS.progress
  try {
    const res = await agent.com.atproto.repo.getRecord({ repo: did, collection, rkey: 'self' })
    return { uri: res?.data?.uri, cid: res?.data?.cid || null, rkey: 'self', value: res?.data?.value || {} }
  } catch (e) {
    return null
  }
}

// ---------- referral (singleton per user, rkey 'self') ----------

// Read the user's referral record (who referred them). Returns null when none
// exists — the common case (most users weren't referred). Never throws.
export async function loadReferral(agent, did) {
  const collection = TRACKER_COLLECTIONS.referral
  try {
    const res = await agent.com.atproto.repo.getRecord({ repo: did, collection, rkey: 'self' })
    return { uri: res?.data?.uri, cid: res?.data?.cid || null, rkey: 'self', value: res?.data?.value || {} }
  } catch (e) {
    return null
  }
}

// Overwrite a tracker's fields (merge onto existing record).
export async function updateTracker(agent, did, kind, rkey, fields = {}) {
  const collection = TRACKER_COLLECTIONS[kind]
  const existing = await agent.com.atproto.repo.getRecord({ repo: did, collection, rkey })
  const record = {
    ...existing.data.value,
    ...fields,
    $type: collection,
    updatedAt: nowIso(),
  }
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
  return { kind, rkey, uri: res?.data?.uri || buildAtUri(did, collection, rkey), cid: res?.data?.cid || null, value: record }
}

export async function deleteTracker(agent, did, kind, rkey) {
  const collection = TRACKER_COLLECTIONS[kind]
  await agent.com.atproto.repo.deleteRecord({ repo: did, collection, rkey })
}

// ---------- entries (habit / target / average) ----------

// Upsert one datapoint for a tracker on a date. `value` is already scaled (int);
// habit uses 1/0. `visibility` should be copied from the parent tracker.
export async function logEntry(agent, did, { trackerUri, trackerKind, date, value, note, visibility = 'unlisted' }) {
  const collection = TRACKER_COLLECTIONS.entry
  const rkey = await deterministicEntryRkey(trackerUri, date)
  const record = {
    $type: collection,
    tracker: trackerUri,
    trackerKind,
    date,
    value,
    visibility,
    createdAt: nowIso(),
  }
  if (note) record.note = note
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record })
  return { rkey, uri: res?.data?.uri || buildAtUri(did, collection, rkey), cid: res?.data?.cid || null, value: record }
}

// All entries for one tracker (filtered client-side by the tracker URI).
export async function loadEntries(agent, did, trackerUri) {
  const collection = TRACKER_COLLECTIONS.entry
  const out = []
  let cursor
  do {
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection, limit: 100, cursor })
    const page = res?.data?.records || []
    for (const r of page) {
      if (r.value?.tracker === trackerUri) {
        out.push({ uri: r.uri, cid: r.cid, rkey: r.uri.split('/').pop(), value: r.value })
      }
    }
    cursor = res?.data?.cursor
  } while (cursor)
  return out.sort(byEntryTime)
}

// Chronological entry order: by civil date, then createdAt within a day (logbook
// trackers carry several timestamped entries per day; numeric kinds have one).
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
  const collection = TRACKER_COLLECTIONS.entry
  const byTracker = {}
  let cursor
  do {
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection, limit: 100, cursor })
    const page = res?.data?.records || []
    for (const r of page) {
      const t = r.value?.tracker
      if (!t) continue
      ;(byTracker[t] ||= []).push({ uri: r.uri, cid: r.cid, rkey: r.uri.split('/').pop(), value: r.value })
    }
    cursor = res?.data?.cursor
  } while (cursor)
  for (const t of Object.keys(byTracker)) {
    byTracker[t].sort(byEntryTime)
  }
  return byTracker
}

export async function deleteEntry(agent, did, rkey) {
  await agent.com.atproto.repo.deleteRecord({ repo: did, collection: TRACKER_COLLECTIONS.entry, rkey })
}

// Remove a logged day by recomputing its deterministic rkey.
export async function deleteEntryForDate(agent, did, trackerUri, date) {
  const rkey = await deterministicEntryRkey(trackerUri, date)
  await deleteEntry(agent, did, rkey)
}

// ---------- project milestones (serialized read-merge-write) ----------

let _projectWriteChain = Promise.resolve()

async function _mutateProjectImpl(agent, did, rkey, mutator) {
  const collection = TRACKER_COLLECTIONS.project
  const existing = await agent.com.atproto.repo.getRecord({ repo: did, collection, rkey })
  const value = { ...existing.data.value }
  const next = mutator(value) || value
  next.$type = collection
  next.updatedAt = nowIso()
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection, rkey, record: next })
  return { kind: 'project', rkey, uri: res?.data?.uri || buildAtUri(did, collection, rkey), cid: res?.data?.cid || null, value: next }
}

// Serialize project writes so concurrent edits don't lose updates.
export function mutateProject(agent, did, rkey, mutator) {
  const run = _projectWriteChain.then(() => _mutateProjectImpl(agent, did, rkey, mutator))
  _projectWriteChain = run.then(
    () => {},
    () => {},
  )
  return run
}

// Toggle a milestone's done flag (sets/clears doneAt).
export function toggleMilestone(agent, did, rkey, milestoneId) {
  return mutateProject(agent, did, rkey, (project) => {
    const milestones = (project.milestones || []).map((m) =>
      m.id === milestoneId ? { ...m, done: !m.done, doneAt: !m.done ? nowIso() : undefined } : m,
    )
    return { ...project, milestones }
  })
}

// Percent complete for a project record (weighted; default weight 1).
export function projectPercent(project) {
  const milestones = project?.milestones || []
  if (!milestones.length) return 0
  const total = milestones.reduce((s, m) => s + (m.weight || 1), 0)
  const done = milestones.filter((m) => m.done).reduce((s, m) => s + (m.weight || 1), 0)
  return total ? done / total : 0
}
