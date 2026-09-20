import { useMemo } from 'react'
import { Log } from '../mt/log/index.js'
import { dayKey, logLines } from '../../utils/timeline.js'
import { keptDays } from '../../utils/homeView.js'

function addDays(d, n) {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}

/**
 * The same sample week, read down: yesterday and today as the personal Log
 * (docs/multitrack.md §F, Landing-Log.dc.html). Lines are plain here (no
 * `onSelect`), the live line is the running clock, and the day heads count
 * what was kept — the engine's words, not the page's.
 */
export default function LandingLog({ sample, now }) {
  const { trackers, entriesByTracker, runningTimer } = sample
  const days = useMemo(
    () =>
      keptDays(
        logLines(trackers, entriesByTracker, {
          from: dayKey(addDays(now, -1)),
          to: dayKey(now),
          now,
          runningTimer,
        })
      ),
    [trackers, entriesByTracker, now, runningTimer]
  )
  return <Log days={days} />
}
