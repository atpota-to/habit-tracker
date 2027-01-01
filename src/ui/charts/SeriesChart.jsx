import { useCallback, useRef } from 'react'
import s from './SeriesChart.module.css'

const clamp = (n, lo, hi) => Math.max(lo, Math.min(hi, n))

/**
 * SeriesChart: one series over time with an axis, as bars (what adds up) or
 * a line (readings), and a pick the reader moves (D-49, P24; no artboard:
 * spec §6 "Trends and Insights"). The geometry and every word are the
 * caller's (utils/trend.js#trendModel): plain numbers in, colours from the
 * nearest data-label.
 *
 * - `kind`: "bars" | "line".
 * - `points`: oldest first, `{ key, value, tick?, before? }`. `value` is the
 *   number the axis draws, or null for nothing (no bar, a gap in the line);
 *   `tick` the label under the axis where one fits; `before` a bucket from
 *   before the series began (drawn as nothing, never a zero).
 * - `axis`: `{ min, max, ticks: [{ value, label }] }`.
 * - `reference`: `{ value, label }`, a dashed line across the plot (a goal,
 *   a limit, an average), named at its right end.
 * - `picked` and `onPick(index)`: the point the readout beside the chart is
 *   about. The pointer picks the column under it (a press and drag on a touch
 *   screen), Left and Right the one beside it, Home and End the ends.
 * - `valueText(index)`: the picked point in words ("Week of 12 Oct: 14.1 km,
 *   5.9 km short of the goal"): what a screen reader hears as the pick moves.
 * - `label`: the control's name ("Run by week"). `height`: the plot's, 200.
 *
 * The plot is one tab stop, a slider over the points (the pick is one of an
 * ordered run), so every value is a key press away and none is behind a
 * hover. It draws in once (the bars rise from the baseline, the line wipes
 * in from the left), and again when `drawKey` changes (another range);
 * never under reduced motion.
 */
export default function SeriesChart({ kind = 'bars', points = [], axis, reference = null, picked = 0, onPick, valueText, label, height = 200, drawKey = '', className }) {
  const plot = useRef(null)
  const n = points.length
  const min = axis?.min ?? 0
  const max = axis?.max ?? 1
  const span = max - min || 1
  const at = (v) => clamp(((v - min) / span) * 100, 0, 100)
  const index = clamp(picked, 0, Math.max(0, n - 1))

  const pickAt = useCallback(
    (clientX) => {
      const el = plot.current
      if (!el || !n) return
      const r = el.getBoundingClientRect()
      if (!r.width) return
      const i = clamp(Math.floor(((clientX - r.left) / r.width) * n), 0, n - 1)
      if (i !== index) onPick?.(i)
    },
    [n, index, onPick],
  )

  const onKeyDown = (e) => {
    let next = index
    if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') next = index - 1
    else if (e.key === 'ArrowRight' || e.key === 'ArrowUp') next = index + 1
    else if (e.key === 'Home') next = 0
    else if (e.key === 'End') next = n - 1
    else if (e.key === 'PageUp') next = index + Math.max(1, Math.round(n / 6))
    else if (e.key === 'PageDown') next = index - Math.max(1, Math.round(n / 6))
    else return
    e.preventDefault()
    next = clamp(next, 0, n - 1)
    if (next !== index) onPick?.(next)
  }

  // The line's runs between gaps, in the plot's own 0 to 100 box (the stroke doesn't scale).
  const x = (i) => ((i + 0.5) / (n || 1)) * 100
  const runs = []
  if (kind === 'line') {
    let run = []
    points.forEach((p, i) => {
      if (p.value == null) {
        if (run.length) runs.push(run)
        run = []
      } else run.push(`${x(i).toFixed(3)},${(100 - at(p.value)).toFixed(3)}`)
    })
    if (run.length) runs.push(run)
  }
  const dots = kind === 'line' && n <= 31

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-kind={kind} style={{ '--n': n || 1, '--h': `${height}px` }}>
      <div className={s.yaxis} aria-hidden="true">
        {(axis?.ticks || []).map((t) => (
          <span key={t.value} className={s.ytick}>
            {t.label}
          </span>
        ))}
      </div>
      <div
        ref={plot}
        className={s.plot}
        role="slider"
        tabIndex={0}
        aria-label={label}
        aria-orientation="horizontal"
        aria-valuemin={0}
        aria-valuemax={Math.max(0, n - 1)}
        aria-valuenow={index}
        aria-valuetext={valueText ? valueText(index) : undefined}
        onKeyDown={onKeyDown}
        onPointerMove={(e) => {
          // A mouse picks as it moves; a finger only while it is down (a scroll passes through).
          if (e.pointerType === 'mouse' || e.buttons > 0) pickAt(e.clientX)
        }}
        onPointerDown={(e) => pickAt(e.clientX)}
      >
        {(axis?.ticks || []).map((t) => (
          <span key={t.value} className={s.grid} data-base={t.value === min || undefined} style={{ '--at': `${at(t.value)}%` }} />
        ))}
        <span className={s.wash} style={{ '--i': index }} />
        {kind === 'bars' ? (
          <div className={s.cols} key={drawKey}>
            {points.map((p, i) => (
              <span key={p.key ?? i} className={s.col} data-picked={i === index || undefined}>
                {p.value != null && p.value > min && !p.before && <span className={s.bar} style={{ '--at': `${at(p.value)}%`, '--i': i }} />}
              </span>
            ))}
          </div>
        ) : (
          <div className={s.lineBox} key={drawKey}>
            <svg className={s.line} viewBox="0 0 100 100" preserveAspectRatio="none" focusable="false">
              {runs.map((r, i) => (r.length > 1 ? <polyline key={i} points={r.join(' ')} /> : null))}
            </svg>
            {points.map((p, i) =>
              p.value == null ? null : dots || i === index || isAlone(points, i) ? (
                <span key={p.key ?? i} className={s.dot} data-picked={i === index || undefined} style={{ '--x': `${x(i)}%`, '--at': `${at(p.value)}%`, '--i': i }} />
              ) : null,
            )}
          </div>
        )}
        {reference && (
          <span className={s.ref} style={{ '--at': `${at(reference.value)}%` }}>
            <span className={s.refLabel}>{reference.label}</span>
          </span>
        )}
      </div>
      <div className={s.xaxis} aria-hidden="true">
        {points.map((p, i) => (
          <span key={p.key ?? i} className={s.xtick} data-picked={i === index || undefined}>
            {p.tick ? <span>{p.tick}</span> : null}
          </span>
        ))}
      </div>
    </div>
  )
}

// A reading with a gap on both sides has no line through it: it always gets its dot.
function isAlone(points, i) {
  return (i === 0 || points[i - 1].value == null) && (i === points.length - 1 || points[i + 1].value == null)
}
