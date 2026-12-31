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
// What a load brings in is never celebrated (owner, 2026-12-29): the store
// paints from its snapshot first, so a goal met in the iOS app, in another
// browser or by an agent arrives with the load a moment later, or with a
// foreground resync, and "Goal reached" would be said at launch for
// something done hours ago somewhere else. Each finished load (the store's
// `settledAt`) moves the baseline to where the load left things
// (utils/completions.js#rebaseOnLoad); what a connected tracker's sync
// writes after it still counts, as that is the first anyone hears of it.
//
// A goal over a private column (D-26) waits for the private parts: while it
// can't be worked out it keeps what the last snapshot said, so reading the
// parts later never celebrates a goal met long ago.
//
// It also writes down what was reached (D-44, utils/reached.js), at once and
// whatever holds the celebration, from what changed since the last look. What a
// load brought in is written down too, unless whoever logged it has done it: a
// log made by an agent reaches a goal like any other.
import { useEffect, useRef } from 'react'
import { recordReached, usePartsState, useTrackers } from '../../state/trackerStore.js'
import { celebrate, retractCelebration, useCelebrationsHeld } from '../../state/celebrationStore.js'
import { completionEvents, completionSnapshot, completionTitle, rebaseOnLoad } from '../../utils/completions.js'
import { reachedChanges } from '../../utils/reached.js'

// Is a celebrated completion no longer true in `snap` (a completionSnapshot)?
// A goal or project no longer met (or its tracker gone), a streak back under
// its milestone, a checkpoint no longer reached.
function completionUndone(event, snap) {
  if (event.kind === 'streak') return (snap.streaks.get(event.uri) || 0) < event.milestone
  if (event.kind === 'checkpoint') return snap.checkpoints?.get(event.uri)?.get(event.key)?.reached !== true
  return snap.met.get(event.uri) !== true
}

export default function GoalWatcher() {
  const { status, trackers, entriesByTracker, settledAt } = useTrackers()
  const partsState = usePartsState()
  const held = useCelebrationsHeld()
  const prev = useRef(null) // the baseline: what has been said, or was never news
  const latest = useRef(null) // the snapshot at the last look, held or not
  const settled = useRef(settledAt)
  const said = useRef(null) // { id, events }: the last celebration, while it can still be taken back

  useEffect(() => {
    if (status !== 'ready') return
    const now = new Date()
    const next = completionSnapshot(trackers, entriesByTracker, { partsState, prev: latest.current || prev.current, now })
    for (const c of reachedChanges(latest.current, next, trackers, entriesByTracker, now)) recordReached(c.uri, c.reached)
    // A load came back since the last look: what it moved is the baseline now.
    if (settled.current !== settledAt) {
      settled.current = settledAt
      prev.current = rebaseOnLoad(prev.current, latest.current, next)
    }
    latest.current = next
    if (held && prev.current) return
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
  }, [status, trackers, entriesByTracker, held, partsState, settledAt])

  return null
}
