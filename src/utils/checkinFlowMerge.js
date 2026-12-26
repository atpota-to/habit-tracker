// Merging two devices' copies of one check-in occurrence (decision D-2: the
// rkey is deterministic, so two devices write the same record). The store's
// drain reads the PDS copy before it puts an occurrence and writes
// mergeOccurrenceValues(local, server, base) instead of a blind overwrite, so
// a phone that opened tonight's check-in from a stale snapshot (offline, or
// before the first load landed) can't erase what the desktop already answered,
// listed (D-19 `entries`) or finished.
//
// Pure: no store, no Date.now(). scripts/check-checkin-flow.mjs asserts it.

const LISTS = ['answered', 'skipped', 'entries']
// The most the lexicon takes in each.
const MAX_LIST = { answered: 64, skipped: 64, entries: 128 }

const strings = (v) => (Array.isArray(v) ? [...new Set(v.filter((x) => typeof x === 'string' && x))] : [])
const time = (s) => {
  const t = Date.parse(s || '')
  return Number.isFinite(t) ? t : null
}
const earliest = (a, b) => {
  const ta = time(a)
  const tb = time(b)
  if (ta == null) return tb == null ? undefined : b
  if (tb == null) return a
  return tb < ta ? b : a
}

// A three-way set merge: what this device has, plus what the other side added
// since `base`, minus what the other side removed since `base`.
function threeWay(local, server, base, max) {
  const b = new Set(base)
  const s = new Set(server)
  const removed = new Set(base.filter((x) => !s.has(x)))
  const out = local.filter((x) => !removed.has(x))
  for (const x of server) if (!b.has(x) && !out.includes(x)) out.push(x)
  return out.slice(0, max)
}

/**
 * One occurrence value from this device's copy (`local`, the record about to
 * be written), the PDS copy (`server`) and `base`: the PDS copy this device
 * last saw, which `local` was built from (null or undefined: never seen, so
 * everything on the PDS counts as added there).
 *
 * - answered, skipped, entries: three-way set merges. A tracker that ends up
 *   both answered and skipped keeps this device's own choice, else the PDS's.
 * - startedAt, createdAt: the earliest.
 * - finishedAt: this device's, unless the PDS changed it since `base`; then
 *   the earliest of the two (when you checked in first stands).
 * - everything else: this device's (same rkey, so the same check-in, day, n).
 * Returns `local` itself when there is no PDS copy.
 */
export function mergeOccurrenceValues(local, server, base) {
  if (!server || typeof server !== 'object') return local
  if (!local || typeof local !== 'object') return server
  const b = base && typeof base === 'object' ? base : {}
  const out = { ...local }
  const merged = {}
  for (const k of LISTS) merged[k] = threeWay(strings(local[k]), strings(server[k]), strings(b[k]), MAX_LIST[k])

  const localAnswered = new Set(strings(local.answered))
  const localSkipped = new Set(strings(local.skipped))
  const serverAnswered = new Set(strings(server.answered))
  const both = merged.answered.filter((u) => merged.skipped.includes(u))
  for (const u of both) {
    const keepAnswer = localAnswered.has(u) ? true : localSkipped.has(u) ? false : serverAnswered.has(u)
    if (keepAnswer) merged.skipped = merged.skipped.filter((x) => x !== u)
    else merged.answered = merged.answered.filter((x) => x !== u)
  }

  out.answered = merged.answered
  out.skipped = merged.skipped
  if (merged.entries.length) out.entries = merged.entries
  else delete out.entries

  const started = earliest(local.startedAt, server.startedAt)
  if (started) out.startedAt = started
  const created = earliest(local.createdAt, server.createdAt)
  if (created) out.createdAt = created

  const remoteFinishChanged = (server.finishedAt || null) !== (b.finishedAt || null)
  if (remoteFinishChanged) {
    const finished = earliest(local.finishedAt, server.finishedAt)
    if (finished) out.finishedAt = finished
    else delete out.finishedAt
  } else if (!local.finishedAt) delete out.finishedAt
  return out
}

/** Do two occurrence values say the same thing (lists as sets, the times)? */
export function sameOccurrence(a, b) {
  if (!a || !b) return a === b
  const set = (v) => JSON.stringify(strings(v).sort())
  return (
    LISTS.every((k) => set(a[k]) === set(b[k])) &&
    (a.startedAt || null) === (b.startedAt || null) &&
    (a.finishedAt || null) === (b.finishedAt || null)
  )
}
