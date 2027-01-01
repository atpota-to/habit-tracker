// DotLine: words joined by a middle dot, whose dot never hangs at a line's
// end nor begins one (the audit's "Every day in October ·" over "13 days
// left").
//
//   <DotLine text="Every day in October · 13 days left" />
//   <ListRow subtitle="Most km in October · 13 days left" />   ListRow uses it
//
// Each part is a flex item that wraps as a whole where it fits, with its dot
// in a gutter at its left; the line is shifted left by that gutter and
// clipped, so the dot of a part that starts a line isn't drawn. The text in
// the DOM is the string as given, dots included, so a reader hears and a
// test finds the same words.
//
// Props
//   text       the string; one with no " · " is returned as it is
//   className
import s from './DotLine.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const SEP = ' · '

/** Whether a node is a string DotLine would lay out. */
export const hasDots = (text) => typeof text === 'string' && text.includes(SEP)

export default function DotLine({ text, className }) {
  if (!hasDots(text)) return text ?? null
  const parts = text.split(SEP)
  return (
    <span className={cx(s.line, className)}>
      <span className={s.parts}>
        {parts.map((part, i) => (
          <span key={i} className={s.part}>
            {i > 0 && <span className={s.dot}>{SEP}</span>}
            {part}
          </span>
        ))}
      </span>
    </span>
  )
}
