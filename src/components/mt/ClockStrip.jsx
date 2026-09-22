import { Link } from 'react-router-dom'
import { cx } from './cx.js'

/**
 * ClockStrip — the running-clock telltale: the dock's first row on a phone,
 * under the top bar on desktop.
 *
 *   <ClockStrip name="Reading" category="Papers" elapsed="0:42"
 *               to="/t/reading" onStop={stopClock} />
 *
 * THE PLAYHEAD (rule 1): the one live thing on screen is the clip touching
 * it, and the only red in the app is the record dot beside it. This strip is
 * that dot, off the timeline — it appears on every screen that is not the
 * clock's own solo view, so a session started on one device and still running
 * is never out of sight.
 *
 * It reserves layout height rather than floating (the dock measures it into
 * --dock-h on a phone; --clock-h reserves for it on desktop), so it can
 * never swallow a tap meant for the page.
 * Presentational: the caller owns `startedAt` and formats `elapsed`, because
 * the clock is a PDS singleton and a cross-device stop must read the right
 * start.
 *
 * @param {string} name        the track
 * @param {string} [category]  the session's bucket
 * @param {string} elapsed     already formatted ("0:42", "1:05:20")
 * @param {Function} [onStop]
 * @param {string} [to]        the track's solo view
 * @param {Function} [onOpen]  handles the tap in-app (the solo opens as a
 *   sheet on a phone); the href stays for a cold load, a long-press and
 *   "copy link"
 */
export default function ClockStrip({ name, category, elapsed, onStop, to, onOpen, className, ...rest }) {
  const label = category ? `${name} · ${category}` : name

  return (
    <div className={cx('mt-clock-strip', className)} {...rest}>
      <span className="mt-dot" aria-hidden="true" />
      {to ? (
        <Link
          to={to}
          className="mt-grow mt-ellipsis"
          aria-label={`Open ${name}, recording ${elapsed}`}
          onClick={
            onOpen
              ? (e) => {
                  if (e.metaKey || e.ctrlKey || e.shiftKey || e.button !== 0) return
                  e.preventDefault()
                  onOpen()
                }
              : undefined
          }
        >
          {label}
        </Link>
      ) : (
        <span className="mt-grow mt-ellipsis">{label}</span>
      )}
      <span className="mt-num" role="timer" aria-live="off">
        {elapsed}
      </span>
      {onStop ? (
        <button type="button" className="mt-word mt-word--on" onClick={onStop} aria-label={`Stop recording ${name}`}>
          Stop
        </button>
      ) : null}
    </div>
  )
}
