import { useEffect, useMemo, useRef, useState } from 'react'
import { localKey } from '../../utils/analytics.js'
import { formatDuration } from '../../utils/duration.js'
import { timeLabel } from '../../utils/format.js'
import { clamp } from '../../utils/grain.js'
import { INTENT_PX } from '../grain/constants.js'
import Segmented from '../grain/Segmented.jsx'
import Btn from '../grain/Btn.jsx'

// DAY TIMELINE — where the day went.
//
// One full-width clock track: a hairline rule in --hr, tick marks, and every
// session drawn as a filled INK block positioned by its real start and end —
// recorded sessions are data, so only the RUNNING block reads accent (rule 3:
// it is the one live value here, and accent on history would drown it).
// This is the read the daily-total bars cannot give you — two hours of practice
// at 07:00 and two at 21:00 are the same bar and a completely different day.
//
// ZOOM · PAN · NOW. A whole day in 358px makes a four-minute session a 2px
// sliver, so the track shows a WINDOW of the day (24 / 12 / 6 / 3 / 1 hours)
// which you can drag sideways. In Grain the zoom is a segmented control and
// "Now" is a bordered action — there are no icon buttons in circles.
//
// GRAIN: the row IS the control. The track is a 2u gesture row (`.g-scrub`, so
// touch-action stays `pan-y` and the page still scrolls from on top of it).
// Where there is somewhere to pan (any zoom under 24h) a horizontal drag pans
// the window and a TAP moves the playhead; at full-day zoom, where panning is
// meaningless, the drag moves the playhead directly. Either way the playhead is
// a full-height strong hairline (`.g-tl-now`) and the readout row names
// the session under it. CATEGORY IS A LABEL, NEVER A HUE — per-category colour
// is banned, so the only thing that tells two categories apart is the word in
// the readout.
//
// `sessions` come from analytics.sessionsForDay; `date` ('YYYY-MM-DD') pins the
// day; `live` is the running session ({ startedAt, category }) when this
// tracker's clock is ticking on `date`.

const DAY_SECONDS = 86400
const DAY_HOURS = 24
// Visible hours per zoom step — the pre-Grain ladder, unchanged.
const ZOOM = [24, 12, 6, 3, 1]
const ZOOM_OPTIONS = ZOOM.map((h) => ({ value: h, label: `${h} hours`, short: `${h}h` }))
// Five evenly-spaced gridlines/labels across the window, so the axis strip
// (`justify-content: space-between`) lines up with the ticks at any zoom.
const TICK_FRACTIONS = [0, 0.25, 0.5, 0.75, 1]
// How far off a block a tap may land and still select it, as a FRACTION of the
// visible window (~1% either side): at 24h that is ~15 minutes, at 1h ~35s.
const PICK_SLOP_FRACTION = 0.01
// A drag that has moved this far vertically was a page scroll, not a pan.
const SCROLL_GIVEUP_PX = 8

// Seconds since LOCAL midnight for an ISO timestamp (null when unparseable).
function secondsOfDay(iso) {
  const d = new Date(iso)
  if (Number.isNaN(+d)) return null
  return d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds()
}

function nowSeconds() {
  const n = new Date()
  return Math.min(DAY_SECONDS, n.getHours() * 3600 + n.getMinutes() * 60 + n.getSeconds())
}

// `left` for a w-pixel-wide vertical mark, pinned inside the track: the window
// start sits flush left and its end flush right instead of hanging 1–2px past
// the gutter (which would give the page a horizontal scrollbar).
function markLeft(p, w) {
  const c = clamp(p, 0, 100)
  return `calc(${c}% - ${(c / 100) * w}px)`
}

// A seconds-of-day offset as a wall clock reading, for blocks whose own ISO
// stamp we don't have (a session clipped at midnight, the live head).
function clockOf(sec) {
  const h = Math.floor(clamp(sec, 0, DAY_SECONDS) / 3600)
  const m = Math.floor((clamp(sec, 0, DAY_SECONDS) % 3600) / 60)
  return `${String(Math.min(23, h)).padStart(2, '0')}:${String(m).padStart(2, '0')}`
}

// A fractional hour as an axis label. 24 reads '24:00', not '00:00' — the right
// edge of a full day is the end of it.
function hourLabel(h) {
  const t = clamp(h, 0, DAY_HOURS)
  const hh = Math.floor(t)
  const mm = Math.round((t - hh) * 60)
  return mm === 60 ? `${String(hh + 1).padStart(2, '0')}:00` : `${String(hh).padStart(2, '0')}:${String(mm).padStart(2, '0')}`
}

export default function DayTimeline({ sessions = [], date = null, live = null, ariaLabel }) {
  const [tick, setTick] = useState(0)
  const [sel, setSel] = useState(null) // index into model.blocks
  const [head, setHead] = useState(null) // playhead, seconds of day
  const [visibleHours, setVisibleHours] = useState(ZOOM[0])
  const [winStart, setWinStart] = useState(0) // left edge of the window, hours
  const trackRef = useRef(null)
  const dragging = useRef(null)

  // Tick every second while a clock runs here so the live block grows. (The
  // store holds no interval; consumers derive from startedAt.)
  useEffect(() => {
    if (!live) return
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [live])

  const dayKey = date ?? (sessions[0]?.startedAt ? localKey(new Date(sessions[0].startedAt)) : localKey(new Date()))
  const isToday = dayKey === localKey(new Date())

  // Reset the readout AND the window when the day or the tracker changes.
  useEffect(() => {
    setSel(null)
    setHead(null)
    setVisibleHours(ZOOM[0])
    setWinStart(0)
  }, [dayKey])

  const model = useMemo(() => {
    const blocks = []
    let total = 0

    for (let i = 0; i < sessions.length; i++) {
      const s = sessions[i]
      if (!s?.startedAt) continue
      const start = secondsOfDay(s.startedAt)
      if (start == null) continue
      const secs = Math.max(0, Number(s.seconds) || 0)
      // A session that runs past midnight belongs WHOLLY to startedAt's local
      // day — it is drawn clipped at 24:00, never wrapped or split.
      const end = Math.min(DAY_SECONDS, start + secs)
      blocks.push({
        key: s.rkey || `${s.startedAt}-${i}`,
        start,
        end,
        seconds: secs,
        category: s.category ?? null,
        startedAt: s.startedAt,
        live: false,
      })
      total += secs
    }

    // The running session, growing in real time.
    if (live?.startedAt && localKey(new Date(live.startedAt)) === dayKey) {
      const start = secondsOfDay(live.startedAt)
      if (start != null) {
        const now = Math.max(start + 1, nowSeconds())
        blocks.push({
          key: 'live',
          start,
          end: Math.min(DAY_SECONDS, now),
          seconds: now - start,
          category: live.category ?? null,
          startedAt: live.startedAt,
          live: true,
        })
        total += now - start
      }
    }

    blocks.sort((a, b) => a.start - b.start)
    return { blocks, total }
    // `tick` forces a per-second recompute so the live block grows.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sessions, live, dayKey, tick])

  const blocks = model.blocks
  const selected = sel != null && sel < blocks.length ? blocks[sel] : null
  const canPan = visibleHours < DAY_HOURS
  const winEnd = winStart + visibleHours

  const clampStart = (h) => clamp(h, 0, DAY_HOURS - visibleHours)
  // A second of the day → its position in the visible window, 0..1 (outside the
  // window it goes negative / past 1, and the caller clips).
  const frac = (sec) => (sec / 3600 - winStart) / visibleHours
  const pctOf = (sec) => frac(sec) * 100

  // Keep a second of the day inside the window, centring it when it is outside.
  // Used by the keyboard, which steps between sessions rather than pixels.
  const ensureVisible = (sec) => {
    const h = sec / 3600
    if (h >= winStart && h <= winEnd) return
    setWinStart(clampStart(h - visibleHours / 2))
  }

  // Move the playhead to a second of the day and select the block under it (or
  // the nearest one within the slop — a four-minute session is a 2px block).
  const pickAt = (sec) => {
    setHead(sec)
    let best = null
    let bestDist = Infinity
    for (let i = 0; i < blocks.length; i++) {
      const b = blocks[i]
      const d = sec < b.start ? b.start - sec : sec > b.end ? sec - b.end : 0
      if (d < bestDist) {
        bestDist = d
        best = i
      }
    }
    setSel(bestDist <= visibleHours * 3600 * PICK_SLOP_FRACTION ? best : null)
  }

  const pickFromPointer = (clientX) => {
    const el = trackRef.current
    if (!el) return
    const r = el.getBoundingClientRect()
    if (!r.width) return
    const f = clamp((clientX - r.left) / r.width, 0, 1)
    pickAt(clamp((winStart + f * visibleHours) * 3600, 0, DAY_SECONDS))
  }

  // Zoom anchors on the selected session when it is on screen (you picked it,
  // so it is what you want a closer look at) and otherwise on the window
  // CENTRE, which is where your eye already is.
  const zoomTo = (nextHours) => {
    const selMid = selected ? (selected.start + selected.end) / 2 / 3600 : null
    const anchor = selMid != null && selMid >= winStart && selMid <= winEnd ? selMid : winStart + visibleHours / 2
    setVisibleHours(nextHours)
    setWinStart(clamp(anchor - nextHours / 2, 0, DAY_HOURS - nextHours))
  }

  // "Now": bring the current moment into view and park the playhead on it.
  const centreOnNow = () => {
    const sec = nowSeconds()
    const h = sec / 3600
    setWinStart(clampStart(h - visibleHours / 2))
    pickAt(sec)
  }

  // Keyboard fallback: step the selection through the sessions themselves —
  // there is nothing useful about scrubbing empty track one pixel at a time.
  const step = (delta) => {
    if (!blocks.length) return
    const next = clamp(sel == null ? (delta > 0 ? 0 : blocks.length - 1) : sel + delta, 0, blocks.length - 1)
    setSel(next)
    setHead(blocks[next].start)
    ensureVisible(blocks[next].start)
  }

  const jumpTo = (index) => {
    if (!blocks.length) return
    setSel(index)
    setHead(blocks[index].start)
    ensureVisible(blocks[index].start)
  }

  const onKeyDown = (e) => {
    if (e.key === 'ArrowRight' || e.key === 'ArrowDown') {
      e.preventDefault()
      step(1)
    } else if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') {
      e.preventDefault()
      step(-1)
    } else if (e.key === 'Home') {
      e.preventDefault()
      jumpTo(0)
    } else if (e.key === 'End') {
      e.preventDefault()
      jumpTo(blocks.length - 1)
    } else if (e.key === 'Enter' || e.key === ' ') {
      e.preventDefault()
      if (sel == null) step(1)
    } else if (e.key === 'Escape') {
      setSel(null)
      setHead(null)
    }
  }

  const onPointerDown = (e) => {
    dragging.current = { x: e.clientX, y: e.clientY, intent: false, win: winStart }
    e.currentTarget.setPointerCapture?.(e.pointerId)
    // Nothing to pan at full-day zoom, so the drag IS the playhead and a press
    // acts immediately. When panning is live, a press must stay neutral until
    // release tells us it was a tap.
    if (!canPan) pickFromPointer(e.clientX)
  }

  const onPointerMove = (e) => {
    const d = dragging.current
    if (!d) return
    // §D.3: don't act until the gesture is clearly horizontal, so a vertical
    // flick scrolls the page instead of dragging the track.
    if (!d.intent) {
      const dx = Math.abs(e.clientX - d.x)
      const dy = Math.abs(e.clientY - d.y)
      if (dx < INTENT_PX || dx <= dy) {
        if (dy > SCROLL_GIVEUP_PX) dragging.current = null // it was a scroll — let it go
        return
      }
      d.intent = true
    }
    if (e.cancelable) e.preventDefault()
    if (canPan) {
      const w = trackRef.current?.getBoundingClientRect().width || 1
      const dxHours = ((e.clientX - d.x) / w) * visibleHours
      setWinStart(clamp(d.win - dxHours, 0, DAY_HOURS - visibleHours))
    } else {
      pickFromPointer(e.clientX)
    }
  }

  const endDrag = (e) => {
    const d = dragging.current
    dragging.current = null
    e.currentTarget?.releasePointerCapture?.(e.pointerId)
    // A tap on a pannable track selects; a pan does not move the playhead.
    if (canPan && d && !d.intent && e.type === 'pointerup') pickFromPointer(e.clientX)
  }

  // The readout. No selection → the day's headline; a selection → the session's
  // span, its category (the ONLY place category is expressed) and its length.
  let readKey = live ? 'Recording' : 'Tracked'
  let readVal = formatDuration(model.total)
  let readAccent = !!live
  if (selected) {
    const from = selected.startedAt ? timeLabel(selected.startedAt) : clockOf(selected.start)
    const to = selected.live ? 'now' : clockOf(selected.end)
    readKey = `${from}–${to}`
    readVal = formatDuration(selected.seconds)
    readAccent = selected.live
  } else if (head != null) {
    readKey = clockOf(head)
    readVal = 'nothing tracked'
    readAccent = false
  }

  const label =
    ariaLabel ||
    `Sessions on ${dayKey}: ${blocks.length} session${blocks.length === 1 ? '' : 's'}, ${formatDuration(model.total)}. Showing ${hourLabel(winStart)} to ${hourLabel(winEnd)}. Drag across the track, or use the arrow keys, to read each one.`

  // Slider semantics: the value set is the day's sessions. 0 means the playhead
  // is parked on empty track — hence the min of 0 rather than 1.
  let valueText
  if (!blocks.length) valueText = 'No sessions'
  else if (selected) {
    const from = selected.startedAt ? timeLabel(selected.startedAt) : clockOf(selected.start)
    const to = selected.live ? 'now' : clockOf(selected.end)
    valueText = `Session ${sel + 1} of ${blocks.length}, ${selected.category || 'no category'}, ${from} to ${to}, ${formatDuration(selected.seconds)}`
  } else if (head != null) valueText = `${clockOf(head)}, no session`
  else valueText = `No session selected, ${blocks.length} session${blocks.length === 1 ? '' : 's'}, ${formatDuration(model.total)}`

  const headPct = head == null ? null : pctOf(head)
  const headVisible = headPct != null && headPct >= 0 && headPct <= 100

  return (
    <div>
      {/* Zoom + Now. The zoom is chart chrome, so it rides compact — the same
          bordered control at the 44px floor — beside the Now action. */}
      <div className="g-inline g-mb-2">
        <Segmented
          compact
          className="g-grow"
          value={visibleHours}
          onChange={zoomTo}
          options={ZOOM_OPTIONS}
          ariaLabel="Timeline zoom"
        />
        {isToday && (
          <Btn size="sm" onClick={centreOnNow}>
            Now
          </Btn>
        )}
      </div>

      <div className="g-u g-u--bare">
        <div className="g-row">
          <span className="g-k g-trunc">
            {selected?.category ? (
              <>
                <b>{selected.category}</b> · {readKey}
              </>
            ) : (
              readKey
            )}
          </span>
          <span className={readAccent ? 'g-v g-v--ac' : selected || head == null ? 'g-v' : 'g-v g-v--q'}>{readVal}</span>
        </div>
      </div>

      <div
        ref={trackRef}
        className="g-u2 g-scrub g-u--press"
        role="slider"
        tabIndex={0}
        aria-label={label}
        aria-orientation="horizontal"
        aria-valuemin={0}
        aria-valuemax={blocks.length}
        aria-valuenow={selected ? sel + 1 : 0}
        aria-valuetext={valueText}
        onKeyDown={onKeyDown}
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={endDrag}
        onPointerCancel={endDrag}
      >
        {/* the clock rule — a hairline, the full width of the window; colour
            lives in the class, the inline style carries geometry only */}
        <span className="g-tl-rule" style={{ top: 'calc(var(--u) - 1px)' }} aria-hidden="true" />
        {/* tick marks, evenly spaced across the window */}
        {TICK_FRACTIONS.map((f) => (
          <span key={f} className="g-mark g-mark--ghost" style={{ left: markLeft(f * 100, 1) }} aria-hidden="true" />
        ))}
        {/* every session in the window, as a filled block on the rule — ink
            for the recorded ones, accent only for the running one */}
        {blocks.map((b) => {
          const l = pctOf(b.start)
          const r = pctOf(b.end)
          if (r < 0 || l > 100) return null // culled: outside the window
          const cl = Math.max(0, l)
          const cr = Math.min(100, r)
          return (
            <span
              key={b.key}
              className={b.live ? 'g-tl-block g-tl-block--live' : 'g-tl-block'}
              style={{
                left: `${cl}%`,
                width: `${Math.max(0, cr - cl)}%`,
                top: 'calc(var(--u) - 5px)',
                height: '10px',
              }}
              aria-hidden="true"
            />
          )
        })}
        {/* the playhead — a full-height strong hairline, not a second accent */}
        {headVisible && <span className="g-tl-now" style={{ left: markLeft(headPct, 1) }} aria-hidden="true" />}
      </div>

      <div className="g-bars-axis" aria-hidden="true">
        {TICK_FRACTIONS.map((f) => (
          <span key={f}>{hourLabel(winStart + f * visibleHours)}</span>
        ))}
      </div>
    </div>
  )
}
