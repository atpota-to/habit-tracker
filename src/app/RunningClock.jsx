// RunningClock: the strip that shows the one running clock anywhere in the
// app (plan P6.4; data-map §2.8, §6.15). The clock is the PDS singleton
// (trackerStore.runningTimer), so a clock started on another device shows
// here too, and Stop here ends it there. The exception is a clock on a
// tracker kept in a space: the store keeps it on this device only (syncing it
// would publish the space), and the strip says so ("Only on this device").
//
//   ● Reading · Fiction ⌄                    42:00   ■ Stop
//
// The dot and the band are the tracker's colour; the name opens the
// tracker; the category is a native select that changes the running
// session's category (setClockCategory, synced with the clock); Stop saves
// the session and says what it logged ("Logged 42m of Reading").
//
// Where it sits: on a phone, just above the tab bar, under the thumb; on a
// page that brings its own bottom bar (data-tabbar="off"), at the top
// instead, so it never covers that bar; on desktop, at the top of the content
// column, sticky as the page scrolls. It hides on its own tracker's page,
// which shows the same clock with its own Stop. The CSS module places it
// (RunningClock.module.css says how it shares the safe areas with the shell).
//
// The shell draws it twice, `place="top"` before the content and
// `place="bottom"` after it, and the CSS shows the one that fits where it
// sits, so the tab order follows what you see (WCAG 2.4.3): a strip at the
// bottom comes after the page, not before its header. While it shows, a
// control that takes focus behind it is scrolled clear of it (WCAG 2.4.11),
// whatever scroll padding the page set for its own bars. Stop takes the
// strip away, so focus goes to the page (the toast says what was logged).
//
// It is a labelled region (a landmark), since it sits outside <main>. It
// ticks once a second, so the elapsed time is not a live region; the timer's
// name carries the reading, and Stop is named by its tracker.
import { useEffect, useRef, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { isLocalClock, setClockCategory, useClock, useTrackers } from '../state/trackerStore.js'
import { stopClockWithToast } from '../hooks/useTrackerClock.js'
import { formatDuration } from '../utils/duration.js'
import { categoryChoices, clockModel } from '../utils/timeTracking.js'
import { colorIdOf } from '../utils/trackerGlyph.js'
import { Button, Icons, Select, formatElapsed } from '../ui'
import { trackerPath } from './nav.js'
import s from './RunningClock.module.css'

const strip = (p) => String(p || '').replace(/\/+$/, '')

// Is `el` inside something fixed or sticky (the tab bar, a sticky foot)?
// Scrolling the page would not move it, so it is left alone.
function inFixed(el) {
  for (let n = el; n && n !== document.body; n = n.parentElement) {
    const pos = getComputedStyle(n).position
    if (pos === 'fixed' || pos === 'sticky') return true
  }
  return false
}

/**
 * While the strip is showing: a control that takes keyboard focus behind it
 * is scrolled clear (WCAG 2.4.11, focus not obscured). A strip at the top
 * (sticky on desktop) clears the control above; one at the bottom (fixed over
 * the tab bar) clears it below, tab bar included.
 */
function useFocusClear(ref, on) {
  useEffect(() => {
    if (!on) return undefined
    const onFocus = (e) => {
      const el = e.target
      const bar = ref.current
      if (!bar || !(el instanceof Element) || bar.contains(el)) return
      requestAnimationFrame(() => {
        if (document.activeElement !== el || !el.matches(':focus-visible') || inFixed(el)) return
        const b = bar.getBoundingClientRect()
        if (!b.height) return
        const r = el.getBoundingClientRect()
        if (r.right <= b.left || r.left >= b.right) return
        const gap = 16
        const atTop = b.top < window.innerHeight / 2
        if (atTop && r.top < b.bottom) window.scrollBy(0, r.top - b.bottom - gap)
        else if (!atTop && r.bottom > b.top) window.scrollBy(0, r.bottom - b.top + gap)
      })
    }
    document.addEventListener('focusin', onFocus)
    return () => document.removeEventListener('focusin', onFocus)
  }, [ref, on])
}

/**
 * The strip's height, published on <html> while it shows, for what must
 * clear it: --clock-h (the bottom strip; the page's end padding, toasts and
 * the shell's scroll padding on a phone) and --sticky-top (the sticky strip
 * on desktop; the board's inspector sticks under it). Measured, since "Only
 * on this device" makes it a line taller. The hidden placement measures 0
 * and publishes nothing.
 */
function useStripHeight(ref, on, place) {
  useEffect(() => {
    const el = ref.current
    if (!on || !el) return undefined
    const root = document.documentElement
    const name = place === 'bottom' ? '--clock-h' : '--sticky-top'
    const apply = () => {
      const h = Math.ceil(el.getBoundingClientRect().height)
      const counts = h > 0 && (place === 'bottom' || getComputedStyle(el).position === 'sticky')
      if (counts) root.style.setProperty(name, `${h}px`)
      else root.style.removeProperty(name)
    }
    apply()
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(apply) : null
    ro?.observe(el)
    window.addEventListener('resize', apply)
    return () => {
      ro?.disconnect()
      window.removeEventListener('resize', apply)
      root.style.removeProperty(name)
    }
  }, [ref, on, place])
}

/** @param {{ place?: 'top'|'bottom', className?: string }} props */
export default function RunningClock({ place = 'top', className }) {
  const { running } = useClock()
  const { trackers } = useTrackers()
  const { pathname } = useLocation()
  const [, setTick] = useState(0)
  const [stopping, setStopping] = useState(false)
  const ref = useRef(null)
  const href = running ? trackerPath(running.trackerUri) : ''
  const shown = !!running && strip(pathname) !== strip(href)

  useEffect(() => {
    if (!running) return undefined
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [running])
  useFocusClear(ref, shown)
  useStripHeight(ref, shown, place)

  if (!running) return null
  const clock = clockModel(running, trackers)
  // Its own page draws this clock already (the head, Running now, Stop in the foot).
  if (!shown) return null

  const tracker = trackers.find((t) => t.uri === running.trackerUri)
  const color = colorIdOf(tracker)
  const cats = clock.categories
  const local = isLocalClock(running)

  const stop = async () => {
    if (stopping) return
    setStopping(true)
    const had = !!ref.current?.contains(document.activeElement)
    try {
      const res = await stopClockWithToast()
      // The strip goes with the clock: focus goes to the page, and the toast says what was logged.
      if (res?.ok && had) requestAnimationFrame(() => document.getElementById('main')?.focus({ preventScroll: true }))
    } finally {
      setStopping(false)
    }
  }

  return (
    <div
      ref={ref}
      className={[s.strip, className].filter(Boolean).join(' ')}
      data-label={color}
      data-clock-strip=""
      data-place={place}
      data-local={local || undefined}
      role="region"
      aria-label="Running clock"
    >
      <span className={s.dot} aria-hidden="true" />
      <span className={s.what}>
        <span className={s.whatLine}>
          <Link to={href} className={s.name}>
            {clock.name}
          </Link>
          {cats.length > 0 ? (
            <>
              <span className={s.sep} aria-hidden="true">
                ·
              </span>
              <Select
                className={s.category}
                look="bare"
                size="sm"
                label={`Category of the running ${clock.name} session`}
                value={running.category || ''}
                options={categoryChoices(cats, running.category)}
                onChange={(c) => setClockCategory(c || null)}
              />
            </>
          ) : running.category ? (
            <span className={s.plain}>{` · ${running.category}`}</span>
          ) : null}
        </span>
        {local && <span className={s.local}>Only on this device</span>}
      </span>
      <span className={s.elapsed} role="timer" aria-live="off" aria-label={`${clock.name}, running for ${formatDuration(clock.seconds)}`}>
        <span aria-hidden="true">{formatElapsed(clock.seconds)}</span>
      </span>
      <Button
        variant="label"
        color={color}
        size="sm"
        icon={<Icons.stop size={16} />}
        busy={stopping}
        busyLabel="Stopping"
        onClick={stop}
        aria-label={`Stop ${clock.name}`}
        className={s.stop}
      >
        Stop
      </Button>
    </div>
  )
}
