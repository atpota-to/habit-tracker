import { useMemo } from 'react'
import { useChartWidth } from './useChartWidth.js'
import { localKey } from '../../utils/analytics.js'

// One day of time sessions on a horizontal 00:00–24:00 band. Each session is a
// rounded block placed by its LOCAL start/end clock time, clamped to the day's
// edges (a midnight-crossing session fills to the right edge — it belongs
// wholly to startedAt's day). Fill is the tracker's --k color with the
// category's index in `categories` rotating fixed opacity steps (uncategorized
// sits at 0.6), so the palette stays token-pure. Glance-only by design — no
// hover dependency, mobile first. `sessions` come from analytics.sessionsForDay;
// optional `date` ('YYYY-MM-DD') pins the day for the now-marker when the
// sessions list is empty.

const DAY_SECONDS = 86400
const HOUR_TICKS = [0, 6, 12, 18, 24]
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

export default function DayTimeline({ sessions = [], categories = [], color, height = 96, date = null }) {
  const [ref, width] = useChartWidth()
  const style = color ? { '--k': color } : undefined

  const geom = useMemo(() => {
    if (!width) return null
    const m = { top: 8, right: 8, bottom: 18, left: 8 }
    const w = Math.max(width, 120)
    const iw = w - m.left - m.right
    const ih = height - m.top - m.bottom
    const x = (sec) => (Math.max(0, Math.min(DAY_SECONDS, sec)) / DAY_SECONDS) * iw

    let dayKey = date
    const blocks = []
    for (let i = 0; i < sessions.length; i++) {
      const s = sessions[i]
      if (!s?.startedAt) continue
      const start = secondsOfDay(s.startedAt)
      if (start == null) continue
      if (dayKey == null) dayKey = localKey(new Date(s.startedAt))
      const end = Math.min(DAY_SECONDS, start + Math.max(0, Number(s.seconds) || 0))
      const x0 = x(start)
      blocks.push({
        key: s.rkey || `${s.startedAt}-${i}`,
        x: x0,
        width: Math.max(2, x(end) - x0),
        opacity: blockOpacity(s.category, categories),
      })
    }

    let nowX = null
    if (dayKey === localKey(new Date())) {
      const now = new Date()
      nowX = x(now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds())
    }
    return { m, w, iw, ih, blocks, nowX }
  }, [width, sessions, categories, height, date])

  return (
    <div className="chart" ref={ref} style={style}>
      {geom && (
        <svg width={geom.w} height={height} role="img" className="chart-svg">
          <g transform={`translate(${geom.m.left},${geom.m.top})`}>
            <rect x={0} y={0} width={geom.iw} height={geom.ih} rx={4} fill="var(--color-ring-track)" />
            {HOUR_TICKS.map((t) => {
              const tx = (t / 24) * geom.iw
              return (
                <g key={t}>
                  <line className="chart-grid" x1={tx} x2={tx} y1={0} y2={geom.ih} />
                  <text
                    className="chart-axis"
                    x={tx}
                    y={geom.ih + 13}
                    textAnchor={t === 0 ? 'start' : t === 24 ? 'end' : 'middle'}
                  >
                    {String(t).padStart(2, '0')}
                  </text>
                </g>
              )
            })}
            {geom.blocks.map((b) => (
              <rect
                key={b.key}
                x={b.x}
                y={1}
                width={b.width}
                height={Math.max(1, geom.ih - 2)}
                rx={3}
                fill="var(--k, var(--color-accent))"
                fillOpacity={b.opacity}
              />
            ))}
            {geom.nowX != null && (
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
          </g>
        </svg>
      )}
    </div>
  )
}
