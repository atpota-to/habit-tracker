// Per-tracker auto-share bookkeeping (device-local). Tracks how many new logs
// have accrued toward each tracker's "post every N logs" cadence, and whether a
// tracker has already had its first auto-post (the first one opens a preview so
// the user sees exactly what gets published; later ones post silently).
//
// This is deliberately localStorage-only, NOT a synced PDS record: it's a
// throwaway automation counter, and keeping it off the firehose avoids
// publishing "I auto-post this" and avoids cross-device double-posting races
// (each device paces its own logs). Keyed by DID so accounts don't bleed.

const key = (did) => `tracker-share-${did}`

function read(did) {
  try {
    const s = localStorage.getItem(key(did))
    return s ? JSON.parse(s) : { counts: {}, posted: {} }
  } catch {
    return { counts: {}, posted: {} }
  }
}
function write(did, data) {
  try {
    localStorage.setItem(key(did), JSON.stringify(data))
  } catch {}
}

// Increment a tracker's counter and report whether this log completes a cadence
// window (count % every === 0) — i.e. time to post. Returns { count, fire }.
export function bumpAndShouldShare(did, trackerUri, every = 1) {
  if (!did || !trackerUri) return { count: 0, fire: false }
  const data = read(did)
  const n = (data.counts[trackerUri] || 0) + 1
  data.counts[trackerUri] = n
  write(did, data)
  const step = Math.max(1, Math.floor(every) || 1)
  return { count: n, fire: n % step === 0 }
}

// Has this tracker already published its first auto-post?
export function hasSharedBefore(did, trackerUri) {
  return !!read(did).posted?.[trackerUri]
}
export function markSharedBefore(did, trackerUri) {
  if (!did || !trackerUri) return
  const data = read(did)
  data.posted = data.posted || {}
  data.posted[trackerUri] = true
  write(did, data)
}

// One-shot milestone latches (goal reached / a given streak length), so an
// event-triggered share fires ONCE per milestone rather than on every log after
// the milestone is crossed. `event` is a stable key (e.g. 'goal', 'streak-30').
export function hasFiredMilestone(did, trackerUri, event) {
  return !!read(did).milestones?.[`${trackerUri}::${event}`]
}
export function markMilestone(did, trackerUri, event) {
  if (!did || !trackerUri) return
  const data = read(did)
  data.milestones = data.milestones || {}
  data.milestones[`${trackerUri}::${event}`] = true
  write(did, data)
}
