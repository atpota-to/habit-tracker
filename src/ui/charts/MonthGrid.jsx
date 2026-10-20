import s from './MonthGrid.module.css'

const ORD = (d) => {
  const t = d % 100
  if (t >= 11 && t <= 13) return `${d}th`
  return `${d}${{ 1: 'st', 2: 'nd', 3: 'rd' }[d % 10] || 'th'}`
}

/**
 * MonthGrid: a month as a calendar of days (D6, the DD3 inspector). A day
 * with an entry is the label's solid; a past day without one is a sunken
 * cell; today has an ink ring; days still to come are outlined and faint.
 *
 * - `days`: days in the month; `startWeekday`: the column of the 1st, 0 for
 *   Monday to 6 for Sunday (the caller decides the week start).
 * - `done`: day numbers with an entry; `today`: today's day number, null
 *   for a month wholly past, 0 for a month wholly ahead.
 * - `weekdays`: optional header letters (["M","T","W","T","F","S","S"]).
 * - `size`: "md" (30px cells) or "sm" (26px, the inspector).
 * - Text alternative: `label` (e.g. "October so far: ran on the 2nd, 4th
 *   and 7th"), else one listing the done days.
 */
export default function MonthGrid({
  days = 30,
  startWeekday = 0,
  done = [],
  today = null,
  weekdays,
  size = 'md',
  label,
  monthName,
  className,
}) {
  const doneSet = new Set(done)
  const lead = ((startWeekday % 7) + 7) % 7
  const sorted = [...doneSet].sort((a, b) => a - b)
  const alt =
    label ||
    `${monthName ? `${monthName}: ` : ''}${
      sorted.length ? `entries on the ${sorted.map(ORD).join(', ')}` : 'no entries yet'
    }${today ? `. Today is the ${ORD(today)}` : ''}`

  const stateOf = (d) => {
    const isDone = doneSet.has(d)
    if (today != null && d === today) return isDone ? 'today-done' : 'today'
    if (isDone) return 'done'
    if (today == null || d < today) return 'past'
    return 'future'
  }

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} data-size={size} role="img" aria-label={alt}>
      {weekdays?.map((w, i) => (
        <span key={`w${i}`} className={s.weekday} aria-hidden="true">
          {w}
        </span>
      ))}
      {Array.from({ length: lead }, (_, i) => (
        <span key={`b${i}`} aria-hidden="true" />
      ))}
      {Array.from({ length: days }, (_, i) => {
        const d = i + 1
        return (
          <span key={d} className={s.day} data-state={stateOf(d)} aria-hidden="true">
            {d}
          </span>
        )
      })}
    </div>
  )
}
