// Empty: an empty, error or offline state (spec 10.5; not drawn). A short
// heading that says what is missing, one line that says what to do, and
// at most one action. Errors are ink with an icon, never red.
//
//   <Empty icon={<ListIcon />} title="No trackers yet"
//     action={<Button size="sm">New tracker</Button>}>
//     Make one, or pick from the ideas.
//   </Empty>
//
// Props
//   title       the heading (h2 by default; level 3 inside a section)
//   children    the one line under it
//   icon        shown in a 48px circle on --fill (decorative)
//   action      a node (a Button)
//   tone        'card' (default: a --sunken card) | 'plain' (no card, for a
//               page that is empty)
//   headingLevel  2 | 3
//   live        announce it when it appears, for states that replace content
//               in place (a search with no results): a polite status whose
//               hidden copy of the words arrives just after it mounts, so it
//               is read once
import { useLateWords } from './Skeleton.jsx'
import s from './Empty.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

function Said({ words }) {
  const said = useLateWords(words)
  return <span className="sr">{said}</span>
}

export default function Empty({ title, icon, action, tone = 'card', headingLevel = 2, live = false, className, children }) {
  const H = headingLevel === 3 ? 'h3' : 'h2'
  const words = [title, typeof children === 'string' ? children : null].filter(Boolean).join('. ')
  return (
    <div className={cx(s.empty, tone === 'plain' ? s.plain : s.card, className)}>
      {live && (
        <div role="status" className="sr">
          <Said words={words} />
        </div>
      )}
      {icon && (
        <span className={s.icon} aria-hidden="true">
          {icon}
        </span>
      )}
      <H className={s.title}>{title}</H>
      {children && <p className={s.body}>{children}</p>}
      {action && <div className={s.action}>{action}</div>}
    </div>
  )
}
