import { useCallback, useRef } from 'react'
import s from './LinesChart.module.css'

const clamp = (n, lo, hi) => Math.max(lo, Math.min(hi, n))

/**
 * LinesChart: several running totals over the same days, one of them
 * yours, against a dashed guide (D-47, P23; no artboard: spec §6 "Trends
 * and Insights", a challenge's "How it's going"). Emphasis, not a colour a
 * person: your line wears the nearest data-label's colour, everyone else's
 * a quiet grey, told apart by the order the caller's readout lists them in
 * (highest first, as the dots sit). Plain numbers in
 * (utils/challengeLines.js#challengeLines); every word is the caller's.
 *
 * - `lines`: `[{ id, you?, values }]`. `values[i]` is the total after day
 *   `i`; every line starts from nothing at the plot's left edge.
 * - `slots`: the days the x axis runs over (the whole window); `count`: the
 *   days drawn so far (`values.length`).
 * - `axis`: `{ max, ticks: [{ value, label }] }`, from 0.
 * - `xTicks`: `[{ slot, label }]`, a label under the end of that day's slot.
 * - `guide`: `{ to }`, a dashed line from nothing to `to` at the right edge
 *   (the even pace to a target). Its name is in the caller's legend.
 * - `picked` and `onPick(index)`: the day the readout under the chart is
 *   about. The pointer picks the day nearest it (a press and drag on a
 *   touch screen), Left and Right the one beside it, Home and End the ends.
 * - `valueText(index)`: the picked day in words, what a screen reader hears.
 * - `label`: the control's name. `height`: the plot's, 220.
 *
 * One tab stop, a slider over the days, so every figure is a key press away
 * and none is behind a hover. The lines wipe in from the left once, and
 * again when `drawKey` changes; never under reduced motion.
 */
export default function LinesChart({ lines = [], slots = 1, count, axis, xTicks = [], guide = null, picked = 0, onPick, valueText, label, height = 220, drawKey = '', className }) {
  const plot = useRef(null)
  const n = count ?? Math.max(0, ...lines.map((l) => l.values.length))
  const all = Math.max(1, slots)
  const max = axis?.max || 1
  const at = (v) => clamp((v / max) * 100, 0, 100)
  const xOf = (i) => ((i + 1) / all) * 100
  const index = clamp(picked, 0, Math.max(0, n - 1))

  const pickAt = useCallback(
    (clientX) => {
      const el = plot.current
      if (!el || !n) return
      const r = el.getBoundingClientRect()
      if (!r.width) return
      const i = clamp(Math.round(((clientX - r.left) / r.width) * all) - 1, 0, n - 1)
      if (i !== index) onPick?.(i)
    },
    [n, all, index, onPick],
  )

  const onKeyDown = (e) => {
    let next = index
    if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') next = index - 1
    else if (e.key === 'ArrowRight' || e.key === 'ArrowUp') next = index + 1
    else if (e.key === 'Home') next = 0
    else if (e.key === 'End') next = n - 1
    else if (e.key === 'PageUp') next = index + 7
    else if (e.key === 'PageDown') next = index - 7
    else return
    e.preventDefault()
    next = clamp(next, 0, n - 1)
    if (next !== index) onPick?.(next)
  }

  // Quiet lines first, yours on top.
  const order = [...lines].sort((a, b) => Number(!!a.you) - Number(!!b.you))
  const path = (l) => ['0,100', ...l.values.map((v, i) => `${xOf(i).toFixed(3)},${(100 - at(v)).toFixed(3)}`)].join(' ')
  const tone = (l) => (l.you ? 'you' : undefined)

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} style={{ '--h': `${height}px` }}>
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
          <span key={t.value} className={s.grid} data-base={t.value === 0 || undefined} style={{ '--at': `${at(t.value)}%` }} />
        ))}
        {n > 0 && <span className={s.cross} style={{ '--x': `${xOf(index)}%` }} />}
        <div className={s.lineBox} key={drawKey}>
          <svg className={s.svg} viewBox="0 0 100 100" preserveAspectRatio="none" focusable="false">
            {guide && <line className={s.guide} x1="0" y1="100" x2="100" y2={100 - at(guide.to)} />}
            {order.map((l) => (
              <polyline key={l.id} className={s.line} data-tone={tone(l)} points={path(l)} />
            ))}
          </svg>
          {order.map((l) => {
            const end = l.values.length - 1
            if (end < 0) return null
            const k = Math.min(index, end)
            return <span key={l.id} className={s.dot} data-tone={tone(l)} data-end={k === end || undefined} style={{ '--x': `${xOf(k)}%`, '--at': `${at(l.values[k])}%` }} />
          })}
        </div>
      </div>
      <div className={s.xaxis} aria-hidden="true">
        {xTicks.map((t, i) => (
          <span key={t.slot} className={s.xtick} data-edge={i === xTicks.length - 1 && t.slot === all ? 'end' : i === 0 && t.slot / all < 0.1 ? 'start' : undefined} style={{ '--x': `${(t.slot / all) * 100}%` }}>
            {t.label}
          </span>
        ))}
      </div>
    </div>
  )
}
