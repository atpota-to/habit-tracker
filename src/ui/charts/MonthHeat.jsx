import { useRef } from 'react'
import s from './MonthHeat.module.css'

const LONG = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']

/**
 * MonthHeat: a month as a calendar whose days are shaded by how much each
 * held (D-51, P26; no artboard: spec §6 "Trends and Insights"). MonthGrid
 * says which days have an entry; this one says how big each was, on one
 * ramp from faint to the label's solid. The day's number sits over its
 * block, never on it, so it reads at any shade in both themes.
 *
 * - `days`: days in the month; `startWeekday`: the column of the 1st, 0 for
 *   Monday to 6 for Sunday.
 * - `shades`: one step per day (`shades[d - 1]`): 0 for a day with nothing,
 *   1 (the faintest) to `steps` (the strongest; 4 or 5).
 * - `today`: today's day number, null for a month wholly past, 0 for one
 *   wholly ahead.
 * - `weekdays`: the header letters (["M","T","W","T","F","S","S"]).
 * - `picked` and `onPick(day | null)`: the day the heading beside the
 *   calendar is about. A mouse picks the day under it and lets go as it
 *   leaves; a tap picks a day and a second tap on it, or one anywhere else,
 *   lets go; the keyboard moves through the days with the arrow keys and
 *   lets go as focus leaves the calendar.
 * - `dayLabel(day)`: a day in words ("Sunday 11 October: 7.8 km"), its
 *   cell's name.
 * - `label`: the calendar's name ("October"). `drawKey`: the cells fade in
 *   once, and again when it changes (another month); never under reduced
 *   motion.
 *
 * A grid with one tab stop (the picked day, else today, else the 1st):
 * arrows move a day or a week, Home and End to the ends of the week.
 */
export default function MonthHeat({ days = 30, startWeekday = 0, shades = [], steps = 4, today = null, weekdays, picked = null, onPick, dayLabel, label, drawKey = '', className }) {
  const root = useRef(null)
  // The day that was picked when a touch began: a tap on it lets it go.
  const heldAtDown = useRef(null)
  const lead = ((startWeekday % 7) + 7) % 7
  const cells = [...Array.from({ length: lead }, () => null), ...Array.from({ length: days }, (_, i) => i + 1)]
  while (cells.length % 7) cells.push(null)
  const weeks = []
  for (let i = 0; i < cells.length; i += 7) weeks.push(cells.slice(i, i + 7))
  const stop = picked || (today && today <= days ? today : 1)

  const stateOf = (d) => {
    if (today != null && d === today) return 'today'
    if (today == null || d < today) return 'past'
    return 'future'
  }

  const move = (e, d) => {
    let next = d
    const col = (lead + d - 1) % 7
    if (e.key === 'ArrowLeft') next = d - 1
    else if (e.key === 'ArrowRight') next = d + 1
    else if (e.key === 'ArrowUp') next = d - 7
    else if (e.key === 'ArrowDown') next = d + 7
    else if (e.key === 'Home') next = d - col
    else if (e.key === 'End') next = d + (6 - col)
    else return
    e.preventDefault()
    next = Math.max(1, Math.min(days, next))
    if (next === d) return
    onPick?.(next)
    root.current?.querySelector(`[data-day="${next}"]`)?.focus()
  }

  return (
    <div
      ref={root}
      className={[s.root, className].filter(Boolean).join(' ')}
      role="grid"
      aria-label={label}
      data-steps={steps}
      onPointerLeave={(e) => e.pointerType === 'mouse' && onPick?.(null)}
      onBlur={(e) => {
        if (!root.current?.contains(e.relatedTarget)) onPick?.(null)
      }}
    >
      {weekdays && (
        <div role="row" className={s.row}>
          {weekdays.map((w, i) => (
            <span key={i} role="columnheader" aria-label={LONG[i]} className={s.weekday}>
              {w}
            </span>
          ))}
        </div>
      )}
      {weeks.map((week, wi) => (
        <div role="row" className={s.row} key={`${drawKey}-${wi}`}>
          {week.map((d, i) =>
            d == null ? (
              <span key={`b${i}`} role="gridcell" />
            ) : (
              <span
                key={d}
                role="gridcell"
                tabIndex={d === stop ? 0 : -1}
                className={s.day}
                data-day={d}
                data-state={stateOf(d)}
                data-shade={shades[d - 1] || undefined}
                data-picked={d === picked || undefined}
                aria-label={dayLabel ? dayLabel(d) : String(d)}
                aria-selected={d === picked}
                style={{ '--i': wi * 7 + i }}
                onPointerEnter={(e) => e.pointerType === 'mouse' && onPick?.(d)}
                onPointerDown={(e) => {
                  heldAtDown.current = e.pointerType === 'mouse' ? null : picked
                }}
                onClick={(e) => {
                  const again = heldAtDown.current === d
                  heldAtDown.current = null
                  if (!again) return onPick?.(d)
                  onPick?.(null)
                  e.currentTarget.blur()
                }}
                onFocus={() => onPick?.(d)}
                onKeyDown={(e) => move(e, d)}
              >
                <span className={s.num} aria-hidden="true">
                  {d}
                </span>
                <span className={s.block} aria-hidden="true" />
              </span>
            ),
          )}
        </div>
      ))}
    </div>
  )
}
