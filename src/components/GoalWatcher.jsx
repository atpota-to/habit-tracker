import { useRef, useEffect } from 'react'
import { useTrackers, projectPercent } from '../state/trackerStore.js'
import { celebrate } from '../state/celebrationStore.js'
import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { habitStreak, streakMilestone } from '../utils/metrics.js'

// Fires a lightweight celebration when something completes: a goal is first met,
// a project reaches 100%, or a toggle habit hits a streak milestone. Works off the
// store's own derived state (met is never stored), so it catches completions from
// any source — manual log, connected sync, undo — not just one write path. Seeds
// silently on first observation so existing completions aren't retro-celebrated,
// exactly like LevelWatcher adopts the current level on first run. Renders nothing.
export default function GoalWatcher() {
  const { trackers, entriesByTracker } = useTrackers()
  const met = useRef(null) // Map uri -> boolean (goal/project complete)
  const streaks = useRef(null) // Map uri -> last celebrated streak milestone

  useEffect(() => {
    const prevMet = met.current
    const prevStreak = streaks.current
    const nextMet = new Map()
    const nextStreak = new Map()

    for (const t of trackers) {
      if (t.value?.archivedAt) continue
      const substrate = substrateOf(t)

      // ---- completion (goal met / project 100%) ----
      let complete = false
      if (substrate === 'project') {
        const p = projectPercent(t)
        complete = !p.indeterminate && p.percent >= 1 && p.total > 0
      } else if (goalOf(t)?.type) {
        complete = deriveGoalStatus(t, entriesByTracker[t.uri] || []).met === true
      }
      nextMet.set(t.uri, complete)
      // Only a genuine transition celebrates — `prevMet.has` guards against a
      // tracker that first appears already-complete (initial load / pagination).
      if (prevMet && prevMet.has(t.uri) && complete && !prevMet.get(t.uri)) {
        celebrate(substrate === 'project' ? { title: 'Project complete!', emoji: '🎉' } : { title: 'Goal reached!', emoji: '🎯' })
      }

      // ---- streak milestones (toggle habits) ----
      if (substrate === 'number' && inputMethodOf(t) === 'toggle') {
        const ms = streakMilestone(habitStreak(entriesByTracker[t.uri] || [], 'daily', 1))
        nextStreak.set(t.uri, ms)
        if (prevStreak && prevStreak.has(t.uri) && ms && ms > (prevStreak.get(t.uri) || 0)) {
          celebrate({ title: `${ms}-day streak!`, emoji: '🔥' })
        }
      }
    }

    met.current = nextMet
    streaks.current = nextStreak
  }, [trackers, entriesByTracker])

  return null
}
