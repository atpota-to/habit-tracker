import { useMemo } from 'react'
import { Timeline } from '../mt/timeline/index.js'
import { formatReading, hoursMins, marksFor, windowFor } from '../../utils/timeline.js'
import { elapsedSeconds } from '../../utils/homeView.js'

const hhmm = (d) => `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`

/**
 * The landing page's board: the sample week as the SAME `Timeline` the home
 * screen draws, at week zoom, with the playhead at the real now and the clip
 * touching it running (docs/multitrack.md §G "Landing", Landing.dc.html).
 *
 * `decorative`: the marks are a picture here — no tab stops, no press — and
 * the labels are plain (no solo to open). Everything else is the engine:
 * `marksFor` places the marks, `formatReading` writes the readings, the live
 * line is the clock's elapsed.
 *
 * @param {{trackers, entriesByTracker, runningTimer}} sample  buildLandingSample()
 * @param {Date} now       ticks once a second while the clock runs
 * @param {boolean} desktop
 */
export default function LandingBoard({ sample, now, desktop = false }) {
  const win = useMemo(() => windowFor('week', now, now), [now])
  const { trackers, entriesByTracker, runningTimer } = sample

  const marksByTrack = useMemo(() => {
    const out = {}
    for (const t of trackers) {
      out[t.uri] = marksFor(t, entriesByTracker[t.uri] || [], { zoom: 'week', window: win, now, runningTimer })
    }
    return out
  }, [trackers, entriesByTracker, win, now, runningTimer])

  const tracks = useMemo(
    () =>
      trackers.map((t) => {
        const entries = entriesByTracker[t.uri] || []
        const live = runningTimer?.trackerUri === t.uri
        return {
          uri: t.uri,
          name: t.value?.name || 'Untitled',
          reading: formatReading(t, entries, now),
          live: live ? hoursMins(elapsedSeconds(runningTimer.startedAt, now.getTime())) : null,
          color: t.value?.color,
        }
      }),
    [trackers, entriesByTracker, now, runningTimer]
  )

  return (
    <Timeline
      zoom="week"
      window={win}
      now={now}
      tracks={tracks}
      marksByTrack={marksByTrack}
      decorative
      rulerLabel="Sample week"
      rulerLabelStyle={desktop ? 'long' : 'auto'}
      playheadLabel={`NOW ${hhmm(now)}`}
    />
  )
}
