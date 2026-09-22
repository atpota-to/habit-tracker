import { useState, useEffect } from 'react'
import { useClock, stopClock } from '../state/clockStore.js'
import { trackerByUri } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatDuration } from '../utils/duration.js'
import { hoursMins } from '../utils/timeline.js'
import { openDetail } from '../state/uiStore.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import ClockStrip from './mt/ClockStrip.jsx'

// THE ONE LIVE THING OFF THE TIMELINE (docs/multitrack.md rule 1, §B.1, §C.1).
//
// A running session is normally the clip touching the playhead; this is that
// clip's telltale everywhere else — the `mt-clock-strip`, a paper band with
// one hairline carrying the track, its category, the ticking elapsed and a
// Stop word. The only red in the app is the record dot beside it.
//
// WHERE IT SITS (§C.1). On a phone the shell renders it as the dock's first
// row, at the thumb with everything else you press (Stop was out of reach
// under the top bar); the dock measures it into --dock-h. On desktop, where
// there is no dock, it is in flow directly under the top bar and `--clock-h`
// lets what sticks under the bar clear it. Either way it reserves its own
// height and can never cover a row or swallow a tap meant for one. The
// `data-clock="running"` root attribute is still written — a preserved root
// hook, §A.6 — and pages may key off it.
//
// The name opens the track; Stop stops the clock and logs the session.
// Renders nothing when no clock is running.
export default function RunningClockChip() {
  const { running } = useClock()
  const isMobile = useIsMobile()
  const [, setTick] = useState(0)

  useEffect(() => {
    if (!running) return
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [running])

  // The preserved root hook: a page can reserve for / key off a live clock.
  useEffect(() => {
    const root = document.documentElement
    if (!running) {
      delete root.dataset.clock
      return undefined
    }
    root.dataset.clock = 'running'
    return () => {
      delete root.dataset.clock
    }
  }, [running])

  if (!running) return null

  const tracker = trackerByUri(running.trackerUri)
  const name = tracker?.value?.name || 'Tracker'
  const secs = Math.max(0, Math.floor((Date.now() - Date.parse(running.startedAt)) / 1000))

  const stop = async () => {
    const logged = secs
    const res = await stopClock()
    if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'success', 2500)
  }

  // No live region on purpose — the readout ticks every second and would spam
  // screen readers; the link and the Stop button carry the state in their
  // labels. `to` is the track's solo view as a REAL <a> (§D), so long-press,
  // middle-click and "copy link" all work; on a phone the tap itself opens the
  // solo as a SHEET, exactly as tapping the track on the board does.
  //
  // The elapsed is h:mm ("0:42") — the one elapsed format in the app
  // (utils/timeline.js#hoursMins), the same figure the dock's transport, the
  // Log's live line and every artboard print.
  return (
    <ClockStrip
      name={name}
      category={running.category}
      elapsed={hoursMins(secs)}
      to={recordPathForUri(running.trackerUri) || undefined}
      onOpen={isMobile ? () => openDetail(running.trackerUri) : undefined}
      onStop={stop}
    />
  )
}
