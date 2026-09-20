import { useRef } from 'react'
import { cx } from '../cx.js'
import { useScrub } from '../useScrub.js'
import { labelOf } from '../../../utils/labels.js'
import Mark from './Mark.jsx'

/**
 * A lane — one track's stretch of time (MULTITRACK §B.5, §E.4).
 *
 * Presentational: it takes marks (fractions) and draws them absolutely inside
 * a relative box, over the window's grid columns. It never reads a store.
 *
 * Interaction:
 *  - every mark is a focusable button (see Mark) and `onSelect(id, mark)` fires
 *    on tap;
 *  - `onTap(col)` fires when the lane itself is tapped (the today column opens
 *    the track's Mark sheet, per §E.4);
 *  - `onScrub` turns the today column into a drag-or-key figure: the shared
 *    pointer engine (`mt/useScrub.js` — never reimplemented) with its 4px
 *    intent threshold, `touch-action: pan-y` and arrow-key stepping.
 *
 * @param {Array}  marks     from utils/timeline.js#marksFor
 * @param {string} color     the track's tape-label id (null ⇒ grey)
 * @param {number} cols      how many grid columns the window has
 * @param {number} todayCol  index of today's column (-1 when out of window)
 * @param {object} scrub     { value, min, max, step, format } for onScrub
 */
export function Lane({
  marks = [],
  color = null,
  cols = 7,
  todayCol = -1,
  selected = null,
  onSelect,
  onTap,
  onScrub,
  scrub = null,
  ariaLabel,
  className,
}) {
  const fillRef = useRef(null)
  const n = Math.max(1, Number(cols) || 1)
  const min = scrub?.min ?? 0
  const max = scrub?.max ?? 100
  const step = scrub?.step ?? 1

  const { bind, dragging } = useScrub({
    min,
    max,
    step,
    value: scrub?.value ?? 0,
    disabled: !onScrub,
    onCommit: (v) => onScrub && onScrub(v),
    onPaint: (v) => {
      const el = fillRef.current
      if (!el) return
      const span = max - min || 1
      el.style.height = `${Math.max(0, Math.min(1, (v - min) / span)) * 100}%`
    },
    fine: true,
  })

  const lines = []
  for (let i = 1; i < n; i++) {
    lines.push(<span key={i} className="mt-tl-gridline" style={{ left: `${(i / n) * 100}%` }} aria-hidden="true" />)
  }

  return (
    <div
      className={cx('mt-lane', className)}
      data-label={labelOf(color) || 'grey'}
      onClick={onTap ? (e) => (e.target === e.currentTarget ? onTap() : undefined) : undefined}
      role={onTap ? 'presentation' : undefined}
    >
      {lines}
      {marks.map((m) => (
        <Mark key={m.id} m={m} color={color} selected={selected === m.id} onSelect={onSelect} />
      ))}
      {onScrub && todayCol >= 0 ? (
        <button
          type="button"
          {...bind}
          className="mt-lane-drag"
          data-dragging={dragging ? '' : undefined}
          style={{ left: `${(todayCol / n) * 100}%`, width: `${(1 / n) * 100}%` }}
          aria-label={ariaLabel || 'Log today — drag or use the arrow keys'}
        >
          <span
            ref={fillRef}
            className="mt-lane-fill"
            style={{ height: `${Math.max(0, Math.min(1, ((scrub?.value ?? 0) - min) / (max - min || 1))) * 100}%` }}
            aria-hidden="true"
          />
        </button>
      ) : null}
    </div>
  )
}

export default Lane
