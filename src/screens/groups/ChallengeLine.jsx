// A challenge row's line under its name (D12: "Most km in October · 13 days
// left"; utils/groups.js#rowSubtitle's words). D12 draws one line; a rule
// too long for it wraps to a second rather than cutting off the time, which
// stays whole on whichever line it lands ("13 days left", never "13 days…"),
// and only past two lines does the rule end in an ellipsis (WCAG 1.4.10).
// Its words read as they do in rowSubtitle.
import { ruleLine, whenWords } from '../../utils/groups.js'
import s from './Groups.module.css'

export default function ChallengeLine({ value, now }) {
  const rule = ruleLine(value)
  const when = whenWords(value, now)
  return (
    <span className={s.rowLine}>
      {rule}
      {rule && when ? ' · ' : ''}
      {when && <span className={s.when}>{when}</span>}
    </span>
  )
}
