import { cx } from '../cx.js'
import { labelOf } from '../../../utils/labels.js'
import Sw from '../Sw.jsx'

/**
 * One line of the Log — MULTITRACK §B.6, §F.
 *
 * A 30px button: time (dim), swatch + track (+ " · category"), the entry at
 * the right (600 while live, with the record dot), and the running total in
 * dim. A selected line expands underneath with its actions (`children`).
 *
 * The expansion cannot live inside the button, so the line is a button plus a
 * sibling block; the pair is the row. An OPEN line wears `mt-line--sel` — the
 * 2px ink outline a selected mark wears — so the selection reads even before
 * the expansion draws.
 */
export function Line({
  time,
  swatch = null,
  track,
  who,
  entry,
  total,
  live = false,
  open = false,
  onPress,
  ariaLabel,
  children,
  className,
}) {
  const body = (
    <>
      <span className="mt-line-t">{time}</span>
      <span className="mt-line-track">
        <Sw label={swatch} />
        <span className="mt-ellipsis">
          {who ? <span className="mt-num">{who}</span> : null}
          {who ? <span className="mt-dim"> · {track}</span> : track}
        </span>
      </span>
      <span className="mt-line-e">
        <span className="mt-ellipsis">{entry}</span>
        {live ? <span className="mt-dot" aria-hidden="true" /> : null}
      </span>
      <span className="mt-line-total">{total}</span>
    </>
  )

  const label = [time, who, track, entry, total].filter(Boolean).join(', ')

  return (
    <div data-label={labelOf(swatch) || 'grey'}>
      {onPress ? (
        <button
          type="button"
          className={cx('mt-line', live && 'mt-line--live', open && 'mt-line--sel', className)}
          aria-label={ariaLabel || label}
          aria-expanded={children ? open : undefined}
          onClick={onPress}
        >
          {body}
        </button>
      ) : (
        <div className={cx('mt-line', live && 'mt-line--live', className)}>{body}</div>
      )}
      {open && children ? <div className="mt-line-x">{children}</div> : null}
    </div>
  )
}

export default Line
