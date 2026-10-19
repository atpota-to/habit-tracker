import { useId } from 'react'
import s from './RepeatForm.module.css'

/**
 * RepeatForm: the fast path for a workout (dataset) card: "Same as
 * Thursday?" with last session's rows, "Log the same again" and "Change it
 * first" (spec 5, D2c).
 *
 * Props
 *   title         "Same as Thursday?" (an h2 inside the card)
 *   rows          [{ name: "Squat", detail: "5 × 5 · 80 kg" }]
 *   onRepeat / repeatLabel   the primary ("Log the same again")
 *   onChange / changeLabel   open the form first ("Change it first")
 *   surface       "card" (default) or "page"
 *   headingLevel  2 by default (the card's question is the h1)
 */
export default function RepeatForm({
  title,
  rows = [],
  onRepeat,
  repeatLabel = 'Log the same again',
  onChange,
  changeLabel = 'Change it first',
  surface = 'card',
  headingLevel = 2,
  className,
}) {
  const id = useId()
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  return (
    <section className={[s.root, className].filter(Boolean).join(' ')} data-surface-tone={surface} aria-labelledby={`${id}-t`}>
      <H id={`${id}-t`} className={s.title}>
        {title}
      </H>
      {rows.length > 0 && (
        <ul role="list" className={s.rows}>
          {rows.map((r, i) => (
            <li key={r.id ?? `${r.name}-${i}`} className={s.row}>
              <span className={s.rowName}>{r.name}</span>
              <span className={s.rowDetail}>{r.detail}</span>
            </li>
          ))}
        </ul>
      )}
      <button type="button" className={s.repeat} onClick={onRepeat}>
        {repeatLabel}
      </button>
      {onChange && (
        <button type="button" className={s.change} onClick={onChange}>
          {changeLabel}
        </button>
      )}
    </section>
  )
}
