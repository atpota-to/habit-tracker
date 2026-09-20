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
 *  - `onTap()` fires when the lane itself is tapped (anywhere but a mark);
 *  - `onTapToday()` fires instead when that tap landed in the TODAY column —
 *    §E.4's "a counter takes a tap on today, a toggle a tap";
 *  - `onScrub` turns the today column into a drag-or-key figure: the shared
 *    pointer engine (`mt/useScrub.js` — never reimplemented) with its 4px
 *    intent threshold, `touch-action: pan-y` and arrow-key stepping.
 *
 * @param {Array}  marks     from utils/timeline.js#marksFor
 * @param {string} color     the track's tape-label id (null ⇒ grey)
 * @param {number} cols      how many grid columns the window has
 * @param {number} todayCol  index of today's column (-1 when out of window)
 * @param {object} scrub     { value, min, max, step, format?, unit? } for onScrub;
 *   `format`/`unit` only spell the value the handle announces (role=slider)
 * @param {boolean} decorative  draw the marks as a picture: no tab stops, no
 *   press (a wizard option's mini lane). `tabIndex` is forwarded to every mark
 *   when given.
 */
export function Lane({
  marks = [],
  color = null,
  cols = 7,
  todayCol = -1,
  selected = null,
  onSelect,
  onTap,
  onTapToday,
  onScrub,
  scrub = null,
  ariaLabel,
  tabIndex,
  decorative = false,
  vfill = true,
  className,
}) {
  const fillRef = useRef(null)
  const dragRef = useRef(null)
  const n = Math.max(1, Number(cols) || 1)
  const min = scrub?.min ?? 0
  const max = scrub?.max ?? 100
  const step = scrub?.step ?? 1
  // The handle is a slider, so it must SAY the value it is setting: the
  // reading a screen reader speaks while the drag or an arrow key moves it
  // (mt/Scrub.jsx does the same, §D.3). `scrub.format`/`scrub.unit` are
  // optional — without them the figure is spoken bare.
  const readingOf = (v) => {
    const text = scrub?.format ? scrub.format(v) : String(v)
    return scrub?.unit ? `${text} ${scrub.unit}` : text
  }

  const { bind, dragging } = useScrub({
    min,
    max,
    step,
    value: scrub?.value ?? 0,
    disabled: !onScrub,
    onCommit: (v) => onScrub && onScrub(v),
    onPaint: (v) => {
      const el = fillRef.current
      if (el) {
        const span = max - min || 1
        el.style.height = `${Math.max(0, Math.min(1, (v - min) / span)) * 100}%`
      }
      // Paint the spoken value from the same frame that paints the fill, so
      // the reading is announced while the drag is still happening.
      const btn = dragRef.current
      if (btn) {
        btn.setAttribute('aria-valuenow', String(v))
        btn.setAttribute('aria-valuetext', readingOf(v))
      }
    },
    fine: true,
  })

  // Which column a lane tap landed in — so a counter can take a tap on today
  // and the rest of the lane can still open the track (§E.4).
  const tap = (e) => {
    if (e.target !== e.currentTarget) return
    const box = e.currentTarget.getBoundingClientRect()
    const col = box.width > 0 ? Math.floor(((e.clientX - box.left) / box.width) * n) : -1
    if (onTapToday && todayCol >= 0 && col === todayCol) {
      onTapToday(col)
      return
    }
    if (onTap) onTap(col)
  }

  const lines = []
  for (let i = 1; i < n; i++) {
    lines.push(<span key={i} className="mt-tl-gridline" style={{ left: `${(i / n) * 100}%` }} aria-hidden="true" />)
  }

  return (
    <div
      className={cx('mt-lane', className)}
      data-label={labelOf(color) || 'grey'}
      onClick={onTap || onTapToday ? tap : undefined}
      role={onTap || onTapToday ? 'presentation' : undefined}
    >
      {lines}
      {marks.map((m) => (
        <Mark
          key={m.id}
          m={m}
          color={color}
          selected={selected === m.id}
          onSelect={decorative ? undefined : onSelect}
          tabIndex={decorative ? -1 : tabIndex}
          vfill={vfill}
        />
      ))}
      {onScrub && todayCol >= 0 ? (
        <button
          type="button"
          {...bind}
          ref={(el) => {
            dragRef.current = el
            bind.ref.current = el
          }}
          className="mt-lane-drag"
          data-dragging={dragging ? '' : undefined}
          style={{ left: `${(todayCol / n) * 100}%`, width: `${(1 / n) * 100}%` }}
          role="slider"
          aria-orientation="vertical"
          aria-valuemin={min}
          aria-valuemax={max}
          aria-valuenow={scrub?.value ?? 0}
          aria-valuetext={readingOf(scrub?.value ?? 0)}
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
