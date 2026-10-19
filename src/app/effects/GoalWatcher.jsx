// GoalWatcher: celebrates a goal first met, a project reaching all its
// steps, or a daily yes-or-no passing a streak milestone, only on a real
// false-to-true change (utils/completions.js: the first observation is
// silent, so nothing already complete is celebrated again). Works off the
// store's derived state, so a completion from any source counts (a log, a
// connected sync, an undo). Renders nothing; the celebration is
// effects/Celebration.jsx.
import { useEffect, useRef } from 'react'
import { useTrackers } from '../../state/trackerStore.js'
import { celebrate } from '../../state/celebrationStore.js'
import { completionEvents, completionSnapshot, completionTitle } from '../../utils/completions.js'

export default function GoalWatcher() {
  const { status, trackers, entriesByTracker } = useTrackers()
  const prev = useRef(null)

  useEffect(() => {
    if (status !== 'ready') return
    const next = completionSnapshot(trackers, entriesByTracker)
    const events = completionEvents(prev.current, next, trackers)
    prev.current = next
    if (!events.length) return
    const first = events[0]
    const name = trackers.find((t) => t.uri === first.uri)?.value?.name
    const title = name ? `${completionTitle(first)} · ${name}` : completionTitle(first)
    celebrate({ title: events.length > 1 ? `${title}, and ${events.length - 1} more` : title, kind: first.kind })
  }, [status, trackers, entriesByTracker])

  return null
}
