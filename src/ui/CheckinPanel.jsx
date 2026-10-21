import { useId } from 'react'
import s from './CheckinPanel.module.css'

/**
 * CheckinPanel: a context panel in the desktop check-in's right column
 * (spec 4.2, DD2 "Mood, this week", "Your note yesterday"): the raised
 * check-in grey, a 24px radius, a small dim heading and whatever context
 * helps answer (a MiniLine tone="dark", last time's note).
 *
 *   <CheckinPanel title="Mood, this week" note="Average 3.3. Yesterday: Good.">
 *     <MiniLine tone="dark" … />
 *   </CheckinPanel>
 *   <CheckinPanel title="Your note yesterday" text="Long day, good dinner with Sam." />
 *
 * Props
 *   title         the heading (13px, 700); headingLevel (2)
 *   text          a body line (15/21, 500), e.g. last time's note
 *   children      a chart or anything else, under the heading
 *   note          a 13px line at the foot ("Average 3.3. Yesterday: Good.")
 *
 * Stack panels in an <aside> named for the tracker ("About Mood") beside the
 * card; hide the column under 1000px (spec 4.2: side columns that only add
 * context hide).
 */
export default function CheckinPanel({ title, headingLevel = 2, text, note, className, children }) {
  const id = useId()
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  return (
    <section className={[s.panel, className].filter(Boolean).join(' ')} data-surface="dark" aria-labelledby={`${id}-t`}>
      <H id={`${id}-t`} className={s.title}>
        {title}
      </H>
      {text && <p className={s.text}>{text}</p>}
      {children && <div className={s.body}>{children}</div>}
      {note && <p className={s.note}>{note}</p>}
    </section>
  )
}
