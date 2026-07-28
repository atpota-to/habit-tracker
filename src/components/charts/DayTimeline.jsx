import { useEffect, useMemo, useRef, useState } from 'react'
import { localKey } from '../../utils/analytics.js'
import { formatDuration } from '../../utils/duration.js'
import { timeLabel } from '../../utils/format.js'
import { clamp } from '../../utils/grain.js'

// DAY TIMELINE — where the day went.
//
// One full-width 24-hour track: a hairline rule in --hr, tick marks at
// 00/06/12/18/24, and every session drawn as a filled block in --ac positioned
// by its real start and end. This is the read the daily-total bars cannot give
// you — two hours of practice at 07:00 and two at 21:00 are the same bar and a
// completely different day.
//
// GRAIN: the row IS the control. The track is a 2u gesture row (`.g-scrub`, so
// touch-action stays `pan-y` and the page still scrolls from on top of it);
// dragging or tapping moves an ink playhead (`.g-mark`, ink like Strata's
// selected period) and the readout row above names the session under it.
// CATEGORY IS A LABEL, NEVER A HUE — per-category colour is banned, so the only
// thing that tells two categories apart is the word in the readout.
//
// `sessions` come from analytics.sessionsForDay; `date` ('YYYY-MM-DD') pins the
// day; `live` is the running session ({ startedAt, category }) when this
// tracker's clock is ticking on `date`.

const DAY_SECONDS = 86400
const TICKS = [0, 6, 12, 18, 24]
const AXIS = ['00', '06', '12', '18', '24']
// How far off a block a tap may land and still select it (15 minutes of day).
const PICK_SLOP = 900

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

const pct = (sec) => `${clamp((sec / DAY_SECONDS) * 100, 0, 100)}%`

// `left` for a w-pixel-wide vertical mark, pinned inside the track: 00:00 sits
// flush left and 24:00 flush right instead of hanging 1–2px past the gutter
// (which would give the page a horizontal scrollbar).
function markLeft(sec, w) {
  const p = clamp((sec / DAY_SECONDS) * 100, 0, 100)
  return `calc(${p}% - ${(p / 100) * w}px)`
}

// A seconds-of-day offset as a wall clock reading, for blocks whose own ISO
// stamp we don't have (a session clipped at midnight, the live head).
function clockOf(sec) {
  const h = Math.floor(clamp(sec, 0, DAY_SECONDS) / 3600)
  const m = Math.floor((clamp(sec, 0, DAY_SECONDS) % 3600) / 60)
  return `${String(Math.min(23, h)).padStart(2, '0')}:${String(m).padStart(2, '0')}`
}

export default function DayTimeline({ sessions = [], date = null, live = null, ariaLabel }) {
  const [tick, setTick] = useState(0)
  const [sel, setSel] = useState(null) // index into model.blocks
  const [head, setHead] = useState(null) // playhead, seconds of day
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

  // Reset the readout when the day or the tracker's sessions change under us.
  useEffect(() => {
    setSel(null)
    setHead(null)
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

  // Move the playhead to a second of the day and select the block under it (or
  // the nearest one within PICK_SLOP — a two-minute session is a 2px block).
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
    setSel(bestDist <= PICK_SLOP ? best : null)
  }

  const pickFromPointer = (clientX) => {
    const el = trackRef.current
    if (!el) return
    const r = el.getBoundingClientRect()
    if (!r.width) return
    pickAt(clamp((clientX - r.left) / r.width, 0, 1) * DAY_SECONDS)
  }

  // Keyboard fallback: step the selection through the sessions themselves —
  // there is nothing useful about scrubbing empty track one pixel at a time.
  const step = (delta) => {
    if (!blocks.length) return
    const next = clamp(sel == null ? (delta > 0 ? 0 : blocks.length - 1) : sel + delta, 0, blocks.length - 1)
    setSel(next)
    setHead(blocks[next].start)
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
      if (blocks.length) {
        setSel(0)
        setHead(blocks[0].start)
      }
    } else if (e.key === 'End') {
      e.preventDefault()
      if (blocks.length) {
        setSel(blocks.length - 1)
        setHead(blocks[blocks.length - 1].start)
      }
    } else if (e.key === 'Enter' || e.key === ' ') {
      e.preventDefault()
      if (sel == null) step(1)
    } else if (e.key === 'Escape') {
      setSel(null)
      setHead(null)
    }
  }

  const endDrag = (e) => {
    dragging.current = null
    e.currentTarget?.releasePointerCapture?.(e.pointerId)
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
    `Sessions on ${dayKey}: ${blocks.length} session${blocks.length === 1 ? '' : 's'}, ${formatDuration(model.total)}. Drag across the track, or use the arrow keys, to read each one.`

  return (
    <div>
      <div className="g-u g-u--bare">
        <div className="g-row" aria-live="polite">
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
        role="button"
        tabIndex={0}
        aria-label={label}
        onKeyDown={onKeyDown}
        onPointerDown={(e) => {
          dragging.current = { x: e.clientX, y: e.clientY, intent: false }
          e.currentTarget.setPointerCapture?.(e.pointerId)
          pickFromPointer(e.clientX) // a tap alone selects
        }}
        onPointerMove={(e) => {
          const d = dragging.current
          if (!d) return
          // §D.3: don't scrub until the gesture is clearly horizontal, so a
          // vertical flick scrolls the page instead of dragging the playhead.
          if (!d.intent) {
            const dx = Math.abs(e.clientX - d.x)
            const dy = Math.abs(e.clientY - d.y)
            if (dx < 4 || dx <= dy) {
              if (dy > 8) dragging.current = null // it was a scroll — let it go
              return
            }
            d.intent = true
          }
          pickFromPointer(e.clientX)
        }}
        onPointerUp={endDrag}
        onPointerCancel={endDrag}
      >
        {/* the 24-hour rule — a hairline, the full width of the day */}
        <span
          className="g-fill"
          style={{ left: 0, width: '100%', top: 'calc(var(--u) - 1px)', bottom: 'auto', height: '1px', background: 'var(--hr)' }}
          aria-hidden="true"
        />
        {/* tick marks at 00 / 06 / 12 / 18 / 24 */}
        {TICKS.map((h) => (
          <span
            key={h}
            className="g-mark g-mark--ghost"
            style={{ left: markLeft(h * 3600, 1) }}
            aria-hidden="true"
          />
        ))}
        {/* every session, as a filled block on the rule */}
        {blocks.map((b) => (
          <span
            key={b.key}
            className="g-fill"
            style={{
              left: pct(b.start),
              width: pct(b.end - b.start),
              minWidth: '2px',
              top: 'calc(var(--u) - 5px)',
              bottom: 'auto',
              height: '10px',
              background: 'var(--ac)',
            }}
            aria-hidden="true"
          />
        ))}
        {/* the playhead — ink, the way Strata marks its selected period */}
        {head != null && (
          <span className="g-mark" style={{ left: markLeft(head, 2), background: 'var(--tx)' }} aria-hidden="true" />
        )}
      </div>

      <div className="g-bars-axis" aria-hidden="true">
        {AXIS.map((a) => (
          <span key={a}>{a}</span>
        ))}
      </div>
    </div>
  )
}
