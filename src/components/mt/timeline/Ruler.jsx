import { cx } from '../cx.js'
import { useScrub } from '../useScrub.js'
import { windowFor } from '../../../utils/timeline.js'

/**
 * The ruler over a multitrack — MULTITRACK §B.5, §E.3.
 *
 * 28px: a caps word over the label column, then one cell per column of the
 * window. Today's label is 600 ink; columns after today are dim (`--future`).
 * At day zoom only every third hour prints a label.
 *
 * `labels='long'` dates EVERY column (Desktop-Timeline.dc.html does, at a
 * width that has room); the default names the first column and today and
 * leaves the rest to their weekday.
 *
 * `tagFrom`..`tagTo` are the columns the playhead's NOW tag is drawn across
 * (it is wider than one column of a phone week). Their labels are left blank:
 * the tag IS the label there, and two words in one cell read as neither
 * (§C.1). The tag never gives way to a label.
 *
 * The window can be moved from here: a horizontal drag on the ruler (the
 * shared pointer engine; release on the left half = the previous window, on
 * the right half = the next) and, with the ruler focused, ← → do the same and
 * `T` returns to today.
 */
export function Ruler({
  zoom = 'week',
  anchor,
  now = new Date(),
  window: win,
  labelCol,
  label = 'Track',
  labels = 'auto',
  tagFrom = -1,
  tagTo = -1,
  onShift,
  onToday,
}) {
  const w = win || windowFor(zoom, anchor || now, now)
  const n = w.cols.length || 1

  const { bind } = useScrub({
    min: -1,
    max: 1,
    step: 1,
    value: 0,
    disabled: !onShift,
    onCommit: (v) => v && onShift && onShift(v),
  })

  return (
    <div
      className="mt-tl-ruler"
      style={labelCol != null ? { gridTemplateColumns: `${labelCol}px 1fr` } : undefined}
    >
      <div className="mt-tl-ruler-l">{label}</div>
      <div
        {...bind}
        className="mt-tl-grid"
        style={{ gridTemplateColumns: `repeat(${n}, minmax(0, 1fr))` }}
        role="group"
        tabIndex={onShift || onToday ? 0 : undefined}
        aria-label={`${w.cols[0]?.label || ''} to ${w.cols[n - 1]?.label || ''} — arrow keys move the window, T returns to today`}
        onKeyDown={(e) => {
          if ((e.key === 't' || e.key === 'T') && onToday) {
            e.preventDefault()
            onToday()
          }
        }}
      >
        {w.cols.map((c, i) => (
          <div
            key={c.key}
            className={cx('mt-tl-ruler-c', c.today && 'mt-tl-ruler-c--today', c.future && 'mt-tl-ruler-c--future')}
          >
            {(tagFrom >= 0 && i >= tagFrom && i <= Math.max(tagFrom, tagTo)) ||
            (w.zoom === 'day' && !c.major)
              ? ''
              : labels === 'long'
                ? c.long || c.label
                : c.label}
          </div>
        ))}
      </div>
    </div>
  )
}

export default Ruler
