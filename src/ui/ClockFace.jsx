import { PickGroup } from './Pick.jsx'
import s from './ClockFace.module.css'

/** "0:42", "12:05", "1:06:12" from whole seconds. */
export function formatElapsed(seconds) {
  const t = Math.max(0, Math.floor(seconds || 0))
  const h = Math.floor(t / 3600)
  const m = Math.floor((t % 3600) / 60)
  const sec = String(t % 60).padStart(2, '0')
  return h ? `${h}:${String(m).padStart(2, '0')}:${sec}` : `${m}:${sec}`
}

/** "1 hour 6 minutes 12 seconds", for screen readers. */
function spoken(seconds) {
  const t = Math.max(0, Math.floor(seconds || 0))
  const h = Math.floor(t / 3600)
  const m = Math.floor((t % 3600) / 60)
  const sec = t % 60
  const part = (n, w) => (n ? `${n} ${w}${n === 1 ? '' : 's'}` : null)
  return [part(h, 'hour'), part(m, 'minute'), part(sec, 'second')].filter(Boolean).join(' ') || '0 seconds'
}

function Play() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" aria-hidden="true" focusable="false">
      <path d="M7 4.5v15l12.5-7.5z" fill="currentColor" />
    </svg>
  )
}

function Stop() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" aria-hidden="true" focusable="false">
      <rect x="5" y="5" width="14" height="14" rx="2.5" fill="currentColor" />
    </svg>
  )
}

/**
 * ClockFace: a time tracker's clock (spec 10.3; not drawn): the elapsed
 * time, a line under it, Start or Stop, and the categories to pick before
 * starting.
 *
 * The caller ticks `elapsed` (whole seconds) and owns the clock; this only
 * draws it. The elapsed time is a role="timer" (not announced each second);
 * its name says the time in words.
 *
 * Props
 *   running              whether the clock is going
 *   elapsed              seconds since it started (or today's total when
 *                        stopped, with `line` saying so)
 *   line                 "Since 19:24", "1h 06m today"
 *   onStart / onStop     startLabel ("Start"), stopLabel ("Stop")
 *   categories           [{ value, label }]; category, onCategory: picked
 *                        with PickGroup; locked while running
 *   timerLabel           the timer's name prefix ("Reading")
 *   surface              "card" (default) or "page"
 */
export default function ClockFace({
  running = false,
  elapsed = 0,
  line,
  onStart,
  onStop,
  startLabel = 'Start',
  stopLabel = 'Stop',
  categories = [],
  category,
  onCategory,
  categoriesLabel = 'Category',
  timerLabel = 'Time',
  surface = 'card',
  className,
}) {
  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface} data-running={running || undefined}>
      <div className={s.face}>
        <span className={s.elapsed} role="timer" aria-live="off" aria-label={`${timerLabel}, ${spoken(elapsed)}`}>
          <span aria-hidden="true">{formatElapsed(elapsed)}</span>
        </span>
        {line && <span className={s.line}>{line}</span>}
      </div>

      {categories.length > 0 && (
        <PickGroup
          label={categoriesLabel}
          value={category}
          onChange={(v) => !running && onCategory?.(v)}
          options={categories.map((c) => ({ ...c, disabled: running && c.value !== category }))}
          onCard={surface === 'card'}
          columns={Math.min(3, categories.length)}
        />
      )}

      {running ? (
        <button type="button" className={s.go} data-kind="stop" onClick={onStop}>
          <Stop />
          {stopLabel}
        </button>
      ) : (
        <button type="button" className={s.go} data-kind="start" onClick={onStart}>
          <Play />
          {startLabel}
        </button>
      )}
    </div>
  )
}
