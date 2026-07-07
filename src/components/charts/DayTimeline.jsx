import { useEffect, useMemo, useRef, useState } from 'react'
import { Minus, Plus, Crosshair } from 'lucide-react'
import { useChartWidth } from './useChartWidth.js'
import { localKey } from '../../utils/analytics.js'
import { formatDuration } from '../../utils/duration.js'

// One day of time sessions on a horizontal clock band. Each session is a rounded
// block placed by its LOCAL start/end time. On top of the glance view it is
// INTERACTIVE: a running session fills LIVE and animated; the band ZOOMS in/out
// (24h → 1h) and you SCRUB by dragging — a fixed center playhead reads out the
// time it sits over and the session there. Fill is the tracker's --k color with
// the category's index rotating fixed opacity steps (uncategorized at 0.6), so
// the palette stays token-pure. `sessions` come from analytics.sessionsForDay;
// `date` ('YYYY-MM-DD') pins the day; `live` is the running session
// ({ startedAt, category }) when this tracker's clock is ticking on `date`.

const DAY_SECONDS = 86400
const ZOOM = [24, 12, 6, 3, 1] // visible hours per zoom step
const CATEGORY_STEPS = [0.95, 0.7, 0.5, 0.35, 0.85, 0.6, 0.45]

// Seconds since local midnight for an ISO timestamp (null when unparseable).
function secondsOfDay(iso) {
  const d = new Date(iso)
  if (Number.isNaN(+d)) return null
  return d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds()
}

function blockOpacity(category, categories) {
  if (category == null || category === '') return 0.6
  const idx = (categories || []).indexOf(category)
  if (idx < 0) return 0.6
  return CATEGORY_STEPS[idx % CATEGORY_STEPS.length]
}

// A fractional hour (e.g. 9.5) → 'HH:MM' clock label.
function hourLabel(h) {
  const hh = Math.floor(((h % 24) + 24) % 24)
  const mm = Math.round((h - Math.floor(h)) * 60) % 60
  return `${String(hh).padStart(2, '0')}:${String(mm).padStart(2, '0')}`
}

// Nice tick spacing (hours) for a given visible window, ~4-6 ticks.
function tickStep(visibleHours) {
  if (visibleHours >= 24) return 6
  if (visibleHours >= 12) return 3
  if (visibleHours >= 6) return 1
  if (visibleHours >= 3) return 0.5
  return 0.25
}

export default function DayTimeline({ sessions = [], categories = [], color, height = 96, date = null, live = null }) {
  const [ref, width] = useChartWidth()
  const style = color ? { '--k': color } : undefined
  const [zoomIdx, setZoomIdx] = useState(0)
  const visibleHours = ZOOM[zoomIdx]
  const [tick, setTick] = useState(0)

  // The left edge of the visible window, in hours [0, 24 - visibleHours].
  const [winStart, setWinStart] = useState(0)
  const clampStart = (h) => Math.max(0, Math.min(24 - visibleHours, h))

  const isToday = (date ?? (sessions[0]?.startedAt ? localKey(new Date(sessions[0].startedAt)) : null)) === localKey(new Date())

  // Tick every second while a clock runs here — grows the live block + moves the
  // now marker. (The store holds no interval; consumers derive from startedAt.)
  useEffect(() => {
    if (!live) return
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [live])

  // Center the window on "now" when a live clock starts (so the action is in
  // view); otherwise leave the full day showing.
  const centeredOnce = useRef(false)
  useEffect(() => {
    if (live && isToday && !centeredOnce.current) {
      centeredOnce.current = true
      const nowH = new Date().getHours() + new Date().getMinutes() / 60
      setWinStart(Math.max(0, Math.min(24 - visibleHours, nowH - visibleHours / 2)))
    }
    if (!live) centeredOnce.current = false
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [live])

  // Zoom keeping the window CENTER fixed (the natural scrub anchor).
  const zoomTo = (nextIdx) => {
    const center = winStart + visibleHours / 2
    const nextVis = ZOOM[nextIdx]
    setZoomIdx(nextIdx)
    setWinStart(Math.max(0, Math.min(24 - nextVis, center - nextVis / 2)))
  }
  const recenterNow = () => {
    const nowH = new Date().getHours() + new Date().getMinutes() / 60
    setWinStart(Math.max(0, Math.min(24 - visibleHours, nowH - visibleHours / 2)))
  }

  // Drag to PAN (scrub across the day). Pointer-driven so it works the same on
  // touch and mouse; disabled at full-day zoom (nothing to pan).
  const drag = useRef(null)
  const svgRef = useRef(null)
  const canPan = visibleHours < 24
  const onPointerDown = (e) => {
    if (!canPan) return
    drag.current = { x: e.clientX, start: winStart }
    e.currentTarget.setPointerCapture?.(e.pointerId)
  }
  const onPointerMove = (e) => {
    if (!drag.current) return
    const iw = geom?.iw || 1
    const dxHours = ((e.clientX - drag.current.x) / iw) * visibleHours
    setWinStart(clampStart(drag.current.start - dxHours))
  }
  const endDrag = (e) => {
    if (!drag.current) return
    drag.current = null
    e.currentTarget?.releasePointerCapture?.(e.pointerId)
  }

  const geom = useMemo(() => {
    if (!width) return null
    const m = { top: 8, right: 8, bottom: 18, left: 8 }
    const w = Math.max(width, 120)
    const iw = w - m.left - m.right
    const ih = height - m.top - m.bottom
    const winEnd = winStart + visibleHours
    // seconds → x within the visible window (values outside get clipped by caller)
    const x = (sec) => ((sec / 3600 - winStart) / visibleHours) * iw

    let dayKey = date
    const raw = []
    const pushBlock = (startSec, endSec, category, key, isLive) => {
      const bx = x(startSec)
      const bxe = x(endSec)
      // cull blocks fully outside the window
      if (bxe < 0 || bx > iw) return
      const cx = Math.max(0, bx)
      const cxe = Math.min(iw, bxe)
      raw.push({
        key,
        x: cx,
        width: Math.max(2, cxe - cx),
        opacity: blockOpacity(category, categories),
        live: !!isLive,
        startSec,
        endSec,
        category: category ?? null,
      })
    }

    for (let i = 0; i < sessions.length; i++) {
      const s = sessions[i]
      if (!s?.startedAt) continue
      const start = secondsOfDay(s.startedAt)
      if (start == null) continue
      if (dayKey == null) dayKey = localKey(new Date(s.startedAt))
      const end = Math.min(DAY_SECONDS, start + Math.max(0, Number(s.seconds) || 0))
      pushBlock(start, end, s.category, s.rkey || `${s.startedAt}-${i}`, false)
    }

    // The live, growing running block (accent, pulses via CSS).
    let liveInfo = null
    if (live?.startedAt) {
      const start = secondsOfDay(live.startedAt)
      if (start != null && localKey(new Date(live.startedAt)) === (dayKey ?? localKey(new Date()))) {
        const nowSec = Math.min(DAY_SECONDS, new Date().getHours() * 3600 + new Date().getMinutes() * 60 + new Date().getSeconds())
        pushBlock(start, Math.max(start + 1, nowSec), live.category, 'live', true)
        liveInfo = { startSec: start, endSec: nowSec, category: live.category ?? null }
      }
    }

    // Ticks at nice boundaries within the window.
    const step = tickStep(visibleHours)
    const ticks = []
    const first = Math.ceil(winStart / step) * step
    for (let h = first; h <= winEnd + 1e-6; h += step) {
      if (h < winStart - 1e-6) continue
      ticks.push({ h, x: x(h * 3600) })
    }

    // Center playhead = the scrub head. Read out the session it sits over.
    const centerSec = (winStart + visibleHours / 2) * 3600
    const under =
      raw.find((b) => centerSec >= b.startSec && centerSec <= b.endSec) ||
      (liveInfo && centerSec >= liveInfo.startSec && centerSec <= liveInfo.endSec
        ? { ...liveInfo, live: true }
        : null)

    let nowX = null
    if ((dayKey ?? (isToday ? localKey(new Date()) : null)) === localKey(new Date())) {
      const now = new Date()
      nowX = x(now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds())
    }

    return { m, w, iw, ih, blocks: raw, ticks, nowX, centerHour: winStart + visibleHours / 2, under }
    // `tick` forces a per-second recompute so the live block grows + now moves.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [width, sessions, categories, height, date, winStart, visibleHours, live, isToday, tick])

  // Scrub readout: the time under the playhead + the session there (or a hint).
  const readout = geom
    ? (() => {
        const t = hourLabel(geom.centerHour)
        if (geom.under) {
          const dur = formatDuration(Math.max(0, (geom.under.endSec - geom.under.startSec)))
          const cat = geom.under.category || 'No category'
          return { time: t, detail: geom.under.live ? `recording · ${cat}` : `${cat} · ${dur}`, live: !!geom.under.live }
        }
        return { time: t, detail: 'no session', live: false }
      })()
    : null

  return (
    <div className="day-timeline" style={style}>
      <div className="day-timeline-bar">
        <div className="day-timeline-readout">
          {readout && (
            <>
              <span className="day-timeline-time tnum">{readout.time}</span>
              <span className={`day-timeline-detail${readout.live ? ' live' : ''}`}>{readout.detail}</span>
            </>
          )}
        </div>
        <div className="day-timeline-zoom">
          {isToday && (
            <button type="button" className="btn btn-icon btn-ghost" onClick={recenterNow} aria-label="Center on now" title="Now">
              <Crosshair size={15} />
            </button>
          )}
          <button
            type="button"
            className="btn btn-icon btn-ghost"
            onClick={() => zoomTo(Math.max(0, zoomIdx - 1))}
            disabled={zoomIdx === 0}
            aria-label="Zoom out"
          >
            <Minus size={15} />
          </button>
          <button
            type="button"
            className="btn btn-icon btn-ghost"
            onClick={() => zoomTo(Math.min(ZOOM.length - 1, zoomIdx + 1))}
            disabled={zoomIdx === ZOOM.length - 1}
            aria-label="Zoom in"
          >
            <Plus size={15} />
          </button>
        </div>
      </div>
      <div className="chart" ref={ref}>
        {geom && (
          <svg
            ref={svgRef}
            width={geom.w}
            height={height}
            role="img"
            className={`chart-svg${canPan ? ' day-timeline-pannable' : ''}`}
            style={{ touchAction: canPan ? 'none' : 'auto', cursor: canPan ? (drag.current ? 'grabbing' : 'grab') : 'default' }}
            onPointerDown={onPointerDown}
            onPointerMove={onPointerMove}
            onPointerUp={endDrag}
            onPointerCancel={endDrag}
          >
            <g transform={`translate(${geom.m.left},${geom.m.top})`}>
              <rect x={0} y={0} width={geom.iw} height={geom.ih} rx={4} fill="var(--color-ring-track)" />
              {geom.ticks.map((t) => (
                <g key={t.h}>
                  <line className="chart-grid" x1={t.x} x2={t.x} y1={0} y2={geom.ih} />
                  <text
                    className="chart-axis"
                    x={t.x}
                    y={geom.ih + 13}
                    textAnchor={t.x < 12 ? 'start' : t.x > geom.iw - 12 ? 'end' : 'middle'}
                  >
                    {hourLabel(t.h)}
                  </text>
                </g>
              ))}
              {geom.blocks.map((b) => (
                <rect
                  key={b.key}
                  className={b.live ? 'day-timeline-live-block' : undefined}
                  x={b.x}
                  y={1}
                  width={b.width}
                  height={Math.max(1, geom.ih - 2)}
                  rx={3}
                  fill={b.live ? 'var(--color-accent)' : 'var(--k, var(--color-accent))'}
                  fillOpacity={b.live ? 1 : b.opacity}
                />
              ))}
              {geom.nowX != null && geom.nowX >= 0 && geom.nowX <= geom.iw && (
                <line
                  x1={geom.nowX}
                  x2={geom.nowX}
                  y1={-3}
                  y2={geom.ih + 3}
                  stroke="var(--color-accent)"
                  strokeWidth={1.5}
                  opacity={0.85}
                />
              )}
              {/* center playhead — the scrub head */}
              <line
                className="day-timeline-playhead"
                x1={geom.iw / 2}
                x2={geom.iw / 2}
                y1={-4}
                y2={geom.ih + 4}
              />
            </g>
          </svg>
        )}
      </div>
    </div>
  )
}
