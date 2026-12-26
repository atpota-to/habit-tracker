// Per-tracker auto-share bookkeeping (device-local). Tracks how many new logs
// have accrued toward each tracker's "post every N logs" cadence, whether a
// tracker has already had its first auto-post (the first one opens a preview so
// the user sees exactly what gets published; later ones post silently), which
// milestones were posted, and the posts that are due and haven't gone yet.
//
// This is deliberately localStorage-only, NOT a synced PDS record: it's a
// throwaway automation counter, and keeping it off the firehose avoids
// publishing "I auto-post this" and avoids cross-device double-posting races
// (each device paces its own logs). Keyed by DID so accounts don't bleed.

const key = (did) => `tracker-share-${did}`

// A ledger this browser wouldn't store, by DID: kept for as long as the page is.
const unstored = new Map()
const mapOf = (x) => (x && typeof x === 'object' && !Array.isArray(x) ? x : {})

// Anything that isn't a ledger reads as an empty one.
function read(did) {
  let data = unstored.get(did)
  if (!data) {
    try {
      data = JSON.parse(localStorage.getItem(key(did)))
    } catch {}
  }
  data = mapOf(data)
  return { ...data, counts: mapOf(data.counts), posted: mapOf(data.posted), milestones: mapOf(data.milestones), waiting: mapOf(data.waiting) }
}
function write(did, data) {
  try {
    localStorage.setItem(key(did), JSON.stringify(data))
    unstored.delete(did)
  } catch {
    unstored.set(did, data)
  }
}

// Increment a tracker's counter and report whether this log completes a cadence
// window (count % every === 0) — i.e. time to post. Returns { count, fire }.
export function bumpAndShouldShare(did, trackerUri, every = 1) {
  if (!did || !trackerUri) return { count: 0, fire: false }
  const data = read(did)
  const n = (Number(data.counts[trackerUri]) || 0) + 1
  data.counts[trackerUri] = n
  write(did, data)
  const step = Math.max(1, Math.floor(every) || 1)
  return { count: n, fire: n % step === 0 }
}

// Has this tracker already published its first auto-post?
export function hasSharedBefore(did, trackerUri) {
  return !!read(did).posted[trackerUri]
}
export function markSharedBefore(did, trackerUri) {
  if (!did || !trackerUri) return
  const data = read(did)
  data.posted[trackerUri] = true
  write(did, data)
}

// One-shot milestone latches (goal reached / a given streak length), so an
// event-triggered share fires ONCE per milestone rather than on every log after
// the milestone is crossed. `event` is a stable key (e.g. 'goal', 'streak-30').
export function hasFiredMilestone(did, trackerUri, event) {
  return !!read(did).milestones[`${trackerUri}::${event}`]
}
export function markMilestone(did, trackerUri, event) {
  if (!did || !trackerUri) return
  const data = read(did)
  data.milestones[`${trackerUri}::${event}`] = true
  write(did, data)
}

// Posts due and not sent yet, by what each is of (`event`: a milestone's own
// key, or `log:`/`record:` and the entry): held before it is sent, so one
// that fails for want of a connection goes at the next chance. `post` is the
// Bluesky record's rkey, which stays the same however often it is tried, so
// it can never be there twice. The words aren't kept: they are written when
// it goes, from what is logged then.
export function holdShare(did, trackerUri, event, share) {
  if (!did || !trackerUri) return
  const data = read(did)
  const k = `${trackerUri}::${event}`
  data.waiting[k] = { ...share, uri: trackerUri, event, post: data.waiting[k]?.post || share.post }
  write(did, data)
}
export function waitingShares(did) {
  return Object.values(read(did).waiting).filter((w) => w?.uri && w.event && w.post)
}
export function dropShare(did, trackerUri, event) {
  const data = read(did)
  if (!data.waiting[`${trackerUri}::${event}`]) return
  delete data.waiting[`${trackerUri}::${event}`]
  write(did, data)
}
