import { useCallback, useLayoutEffect, useRef, useState } from 'react'
import { cx, clamp } from '../../utils/grain.js'
import { TAP_MIN } from './constants.js'
import useScrub from './useScrub.js'

/* ==========================================================================
   THE VALUE DOMAIN — where the floor of the chart sits.

   A zero baseline is the honest default: the height of a mark is its value.
   But a series that lives far from zero (body weight 74.2–74.8 kg, a barbell
   log 60–82 kg) draws fifteen identical full-height bars against it — the
   chart conveys nothing at all, which is its own kind of lie.

   So: when the spread of the data is small relative to its distance from
   zero, the floor drops to just under the data and the chart SAYS SO — a
   hairline floor rule plus a quiet "from <value>" label — because a non-zero
   baseline exaggerates change and the reader has to know. Counting series
   (entries per day, sessions) keep their zero: they are small whole numbers
   whose distance from zero IS the reading.
   ========================================================================== */

const ZERO_RATIO = 0.4 // spread/top at or above this ⇒ zero belongs in the scale
const SMALL_COUNT_MAX = 12 // small whole counts always read from zero
const BASE_PAD = 0.15 // headroom left under the data floor

const round6 = (n) => Number(n.toFixed(6))

// Snap a floor DOWN to a readable number for the scale's own spread, so the
// printed label is "from 55", never "from 56.7000000001".
function niceFloor(v, spread) {
  if (!(spread > 0) || !(v > 0)) return 0
  const step = Math.pow(10, Math.floor(Math.log10(spread))) / 2
  return Math.max(0, round6(Math.floor(v / step) * step))
}

/**
 * barDomain — the { base, top } a bar chart is drawn against. Pure.
 *
 * `baseline` is `'auto'` (decide, the default), `0` (force a zero floor — pass
 * this for anything that is a count) or an explicit number.
 */
export function barDomain(values = [], { max, goal = null, baseline = 'auto' } = {}) {
  const finite = values.filter((v) => Number.isFinite(v))
  const hasGoal = goal != null && Number.isFinite(goal) && goal > 0
  const dataHi = finite.length ? Math.max(...finite) : 0
  const dataLo = finite.length ? Math.min(...finite) : 0
  const top = Number.isFinite(max) && max > 0 ? max : Math.max(1, dataHi, hasGoal ? goal : 0)

  let base = 0
  if (baseline !== 'auto') {
    base = Number.isFinite(baseline) && baseline > 0 ? baseline : 0
  } else if (finite.length > 1) {
    // A goal is part of the reading — the floor must never hide the target.
    const floorAt = hasGoal ? Math.min(dataLo, goal) : dataLo
    const spread = top - floorAt
    const smallCounts = finite.every(Number.isInteger) && top <= SMALL_COUNT_MAX
    if (floorAt > 0 && spread > 0 && spread / top < ZERO_RATIO && !smallCounts) {
      base = niceFloor(floorAt - spread * BASE_PAD, spread)
    }
  }
  if (!(base < top)) base = 0
  return { base, top }
}

const defaultFormat = (v) => String(round6(Number(v) || 0))

// A datum's reading, or null when the slot carries none — an unlogged MEASURE
// (see analytics.fillDays: a day you didn't weigh yourself is not 0 kg). A null
// keeps its place in the strip and draws no mark, and it stays out of the value
// domain entirely, so a chart's floor is never dragged down by absence.
function toValue(v) {
  if (v == null || v === '') return null
  const n = Number(v)
  return Number.isFinite(n) ? n : null
}

// Measure the strip so the interaction can be chosen from real pixels rather
// than guessed from a count.
function useStripWidth() {
  const ref = useRef(null)
  const [w, setW] = useState(0)
  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return undefined
    const read = () => setW(el.getBoundingClientRect().width)
    read()
    if (typeof ResizeObserver === 'undefined') return undefined
    const ro = new ResizeObserver(read)
    ro.observe(el)
    return () => ro.disconnect()
  }, [])
  return [ref, w]
}

/**
 * Bars — the chart. Flat vertical bars, no axes, no grid, no ticks: the shape
 * of the data is the whole decoration. Ink bars for real values, one accent bar
 * for the live or selected one, a dashed accent line for a goal.
 *
 * `data: [{ key, label, value }]`. `max` defaults to the data's own maximum;
 * `baseline` defaults to `'auto'` (see barDomain) — pass `0` for a count.
 * `axis` is an optional strip of dim labels under the bars. A `null` value is a
 * GAP — the slot is drawn empty and the datum is left out of the scale.
 *
 * PICKING. A bar is only a tap target when it is at least 44px wide (§B rule 7).
 * Past that the whole strip becomes ONE control — a playhead you scrub, the row
 * being the control — with the same keyboard path (←/→, Home/End) over every
 * datum. There is no in-between: a 0.9px button is not an affordance.
 *
 *   <Bars data={days} goal={2000} selectedKey={sel} onSelect={setSel}
 *         axis={['Mon', 'Sun']} />
 */
export default function Bars({
  data = [],
  max,
  baseline = 'auto',
  height,
  tone = 'ink',
  goal = null,
  selectedKey = null,
  onSelect,
  axis = [],
  format = defaultFormat,
  ariaLabel,
  className,
  ...rest
}) {
  const values = data.map((d) => toValue(d?.value))
  const { base, top } = barDomain(values, { max, goal, baseline })
  const span = top - base || 1
  const pct = (v) => (v == null ? 0 : clamp(((v - base) / span) * 100, 0, 100))

  const [wrapRef, width] = useStripWidth()
  const wants = typeof onSelect === 'function' && data.length > 0
  // (n bars + n-1 one-pixel gaps) share the strip.
  const perBar = data.length ? (width - (data.length - 1)) / data.length : 0
  const pickBar = wants && width > 0 && perBar >= TAP_MIN
  // Unknown width falls through to the scrub, so the strip is never inert.
  const pickScrub = wants && !pickBar

  // 365 bars and 364 one-pixel gaps do not fit in 358px: the gaps eat the whole
  // strip and the chart draws nothing at all. Below ~3px a slot, the marks run
  // contiguous instead.
  const slot = width > 0 && data.length ? width / data.length : Infinity
  const stripStyle = {}
  if (height != null) stripStyle['--chart-h'] = typeof height === 'number' ? `${height}px` : height
  if (slot < 3) stripStyle.gap = 0

  const selIndex = data.findIndex((d) => d?.key === selectedKey)
  const barsRef = useRef(null)
  const floatRef = useRef(null)

  const label = useCallback(
    (i) => {
      const d = data[i]
      if (!d) return ''
      return `${d.label ?? d.key ?? i}: ${values[i] == null ? '—' : format(values[i])}`
    },
    [data, values, format]
  )

  // Live paint: written straight to the DOM on every pointermove (never state).
  const paint = useCallback(
    (i, meta) => {
      const strip = barsRef.current
      if (strip) {
        const bars = strip.querySelectorAll('.g-bar')
        for (let n = 0; n < bars.length; n += 1) {
          const on = n === i
          bars[n].classList.toggle('g-bar--ac', on || tone === 'accent')
          bars[n].classList.toggle('g-bar--on', !on && tone !== 'accent' && values[n] > 0)
        }
      }
      const f = floatRef.current
      if (f) {
        f.style.left = `${meta?.floatLeft ?? 0}px`
        f.textContent = label(i)
        f.classList.toggle('g-float--on', !!meta?.dragging)
      }
    },
    [label, tone, values]
  )

  const scrub = useScrub({
    min: 0,
    max: Math.max(0, data.length - 1),
    step: 1,
    value: selIndex >= 0 ? selIndex : Math.max(0, data.length - 1),
    zones: true,
    immediate: true,
    disabled: !pickScrub,
    onPaint: paint,
    onCommit: (i) => {
      const d = data[i]
      if (d && typeof onSelect === 'function') onSelect(d.key, d)
    },
  })

  const now = selIndex >= 0 ? selIndex : Math.max(0, data.length - 1)

  const chart = (
    <div style={{ position: 'relative' }} {...rest}>
      <div
        className={cx('g-bars', pickScrub && 'g-scrub', className)}
        style={stripStyle}
        role={pickScrub ? 'slider' : !pickBar && ariaLabel ? 'img' : undefined}
        tabIndex={pickScrub ? 0 : undefined}
        aria-label={pickScrub ? ariaLabel || 'Chart' : pickBar ? undefined : ariaLabel}
        aria-valuemin={pickScrub ? 0 : undefined}
        aria-valuemax={pickScrub ? Math.max(0, data.length - 1) : undefined}
        aria-valuenow={pickScrub ? now : undefined}
        aria-valuetext={pickScrub ? label(now) : undefined}
        ref={(el) => {
          barsRef.current = el
          if (pickScrub) scrub.ref.current = el
        }}
        {...(pickScrub ? { onPointerDown: scrub.bind.onPointerDown, onKeyDown: scrub.bind.onKeyDown } : null)}
      >
        {data.map((d, i) => {
          const v = values[i]
          const selected = selIndex === i
          const cls = cx(
            'g-bar',
            (tone === 'accent' || selected) && 'g-bar--ac',
            tone !== 'accent' && !selected && v > 0 && 'g-bar--on'
          )
          const style = { height: `${pct(v)}%` }
          if (!pickBar) {
            return <i key={d?.key ?? i} className={cls} style={style} title={d?.label || undefined} />
          }
          return (
            <i
              key={d?.key ?? i}
              className={cls}
              style={style}
              role="button"
              tabIndex={0}
              aria-label={label(i)}
              aria-pressed={selected}
              onClick={() => onSelect(d?.key, d)}
              onKeyDown={(e) => {
                if (e.key !== 'Enter' && e.key !== ' ') return
                e.preventDefault()
                onSelect(d?.key, d)
              }}
            />
          )
        })}
        {goal != null && goal > 0 && goal > base && (
          <div className="g-goal-line" style={{ top: `${clamp(100 - pct(goal), 0, 100)}%` }} aria-hidden="true" />
        )}
        {pickScrub && <span className="g-float" ref={floatRef} aria-hidden="true" />}
      </div>
      <FloorNote base={base} format={format} axis={axis} />
    </div>
  )

  // The scrub needs headroom for its value bubble; nothing else does.
  return (
    <div ref={wrapRef} className={pickScrub ? 'g-scrubwrap' : undefined}>
      {chart}
    </div>
  )
}

// The floor rule + the axis strip. A non-zero baseline gets a strong hairline
// under the marks and prints the value it starts from; a zero baseline draws
// nothing but the ordinary date labels.
function FloorNote({ base, format, axis }) {
  const dates = axis.filter(Boolean)
  if (!(base > 0)) {
    if (dates.length === 0) return null
    return (
      <div className="g-bars-axis">
        {dates.map((a, i) => (
          <span key={typeof a === 'string' ? `${a}-${i}` : i}>{a}</span>
        ))}
      </div>
    )
  }
  return (
    <>
      <div className="g-hr g-hr--strong" />
      <div className="g-bars-axis">
        <span>from {format(base)}</span>
        {dates.length > 0 && <span>{dates.join(' – ')}</span>}
      </div>
    </>
  )
}

/** Spark — the 1u inline form of the same chart. Read-only by design. */
export function Spark({ data = [], max, baseline = 'auto', format = defaultFormat, className, ariaLabel, ...rest }) {
  const values = data.map((d) => toValue(d?.value))
  const { base, top } = barDomain(values, { max, baseline })
  const span = top - base || 1
  const [wrapRef, width] = useStripWidth()
  const slot = width > 0 && data.length ? width / data.length : Infinity
  return (
    <div ref={wrapRef}>
      <div
        className={cx('g-bars', 'g-bars--mini', className)}
        style={slot < 3 ? { gap: 0 } : undefined}
        role={ariaLabel ? 'img' : undefined}
        aria-label={base > 0 && ariaLabel ? `${ariaLabel}, from ${format(base)}` : ariaLabel}
        {...rest}
      >
        {data.map((d, i) => (
          <i
            key={d?.key ?? i}
            className={cx('g-bar', values[i] > 0 && 'g-bar--on')}
            style={{ height: `${values[i] == null ? 0 : clamp(((values[i] - base) / span) * 100, 0, 100)}%` }}
          />
        ))}
      </div>
      <FloorNote base={base} format={format} axis={[]} />
    </div>
  )
}
