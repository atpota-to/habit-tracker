// GoalWatcher: celebrates a goal first met, a project reaching all its
// steps, a daily yes-or-no passing a streak milestone, or a goal's
// checkpoint first reached (D-30), only on a real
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
//
// A goal over a private column (D-26) waits for the private parts: while it
// can't be worked out it keeps what the last snapshot said, so reading the
// parts later never celebrates a goal met long ago.
import { useEffect, useRef } from 'react'
import { usePartsState, useTrackers } from '../../state/trackerStore.js'
import { celebrate, retractCelebration, useCelebrationsHeld } from '../../state/celebrationStore.js'
import { completionEvents, completionSnapshot, completionTitle } from '../../utils/completions.js'

// Is a celebrated completion no longer true in `snap` (a completionSnapshot)?
// A goal or project no longer met (or its tracker gone), a streak back under
// its milestone, a checkpoint no longer reached.
function completionUndone(event, snap) {
  if (event.kind === 'streak') return (snap.streaks.get(event.uri) || 0) < event.milestone
  if (event.kind === 'checkpoint') return snap.checkpoints?.get(event.uri)?.get(event.key)?.reached !== true
  return snap.met.get(event.uri) !== true
}

export default function GoalWatcher() {
  const { status, trackers, entriesByTracker } = useTrackers()
  const partsState = usePartsState()
  const held = useCelebrationsHeld()
  const prev = useRef(null)
  const said = useRef(null) // { id, events }: the last celebration, while it can still be taken back

  useEffect(() => {
    if (status !== 'ready' || (held && prev.current)) return
    const next = completionSnapshot(trackers, entriesByTracker, { partsState, prev: prev.current, now: new Date() })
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
  }, [status, trackers, entriesByTracker, held, partsState])

  return null
}
