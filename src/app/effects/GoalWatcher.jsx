// GoalWatcher: celebrates a goal first met, a project reaching all its
// steps, or a daily yes-or-no passing a streak milestone, only on a real
// false-to-true change (utils/completions.js: the first observation is
// silent, so nothing already complete is celebrated again). Works off the
// store's derived state, so a completion from any source counts (a log, a
// connected sync, an undo). Renders nothing; the celebration is
// effects/Celebration.jsx.
//
// While a screen holds celebrations (the check-in cards, state/
// celebrationStore.js#holdCelebrations) the baseline stays where it was, so
// what the check-in completed is said once when it ends, and only if it is
// still complete then (an undo in between takes it back).
//
// Outside a hold, a completion taken back while its toast may still be up
// (a second tap that undoes it, a write the server refused and the store
// reverted) retracts the celebration.
import { useEffect, useRef } from 'react'
import { useTrackers } from '../../state/trackerStore.js'
import { celebrate, retractCelebration, useCelebrationsHeld } from '../../state/celebrationStore.js'
import { completionEvents, completionSnapshot, completionTitle } from '../../utils/completions.js'
import { substrateOf } from '../../constants/kinds.js'
import { dayKey } from '../../utils/dates.js'

// completionSnapshot's answer for one tracker, kept while its record, its
// entries and the day are the ones it was worked out from: the store keeps an
// untouched tracker's record and entries as the same objects, so a write
// works out again only the trackers it touched, not every tracker's whole
// history. A project's steps read the trackers they link, so a project is
// worked out each time, beside those trackers.
const parts = new WeakMap() // tracker → { entries, day, met, streak }

/** completionSnapshot(trackers, entriesByTracker), the same answer, reusing what didn't change. */
export function cachedCompletionSnapshot(trackers, entriesByTracker, now = new Date()) {
  const day = dayKey(now)
  const list = trackers || []
  const projects = list.filter((t) => substrateOf(t) === 'project' && !t.value?.archivedAt)
  let projectSnap = null
  if (projects.length) {
    const linked = new Set(projects.flatMap((p) => (p.value?.milestones || []).map((m) => m?.trackerUri).filter(Boolean)))
    projectSnap = completionSnapshot([...projects, ...list.filter((t) => linked.has(t.uri) && substrateOf(t) !== 'project')], entriesByTracker)
  }
  const met = new Map()
  const streaks = new Map()
  for (const t of list) {
    if (t.value?.archivedAt) continue
    if (substrateOf(t) === 'project') {
      met.set(t.uri, projectSnap.met.get(t.uri))
      continue
    }
    const entries = entriesByTracker?.[t.uri]
    let part = parts.get(t)
    if (!part || part.entries !== entries || part.day !== day) {
      const one = completionSnapshot([t], { [t.uri]: entries || [] })
      part = { entries, day, met: one.met.get(t.uri), streak: one.streaks.has(t.uri) ? one.streaks.get(t.uri) : undefined }
      parts.set(t, part)
    }
    met.set(t.uri, part.met)
    if (part.streak !== undefined) streaks.set(t.uri, part.streak)
  }
  return { met, streaks }
}

// Is a celebrated completion no longer true in `snap` (a completionSnapshot)?
// A goal or project no longer met (or its tracker gone), a streak back under its milestone.
function completionUndone(event, snap) {
  if (event.kind === 'streak') return (snap.streaks.get(event.uri) || 0) < event.milestone
  return snap.met.get(event.uri) !== true
}

export default function GoalWatcher() {
  const { status, trackers, entriesByTracker } = useTrackers()
  const held = useCelebrationsHeld()
  const prev = useRef(null)
  const said = useRef(null) // { id, events }: the last celebration, while it can still be taken back

  useEffect(() => {
    if (status !== 'ready' || (held && prev.current)) return
    const next = cachedCompletionSnapshot(trackers, entriesByTracker)
    if (said.current && said.current.events.some((ev) => completionUndone(ev, next))) {
      retractCelebration(said.current.id)
      said.current = null
    }
    const events = completionEvents(prev.current, next, trackers)
    prev.current = next
    if (!events.length) return
    const first = events[0]
    const name = trackers.find((t) => t.uri === first.uri)?.value?.name
    const title = name ? `${completionTitle(first)} · ${name}` : completionTitle(first)
    said.current = { id: celebrate({ title: events.length > 1 ? `${title}, and ${events.length - 1} more` : title, kind: first.kind }), events }
  }, [status, trackers, entriesByTracker, held])

  return null
}
