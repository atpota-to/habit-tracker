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
//   level       2 | 3
//   live        announce it when it appears (role="status"), for states that
//               replace content in place (a search with no results)
import s from './Empty.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

export default function Empty({ title, icon, action, tone = 'card', level = 2, live = false, className, children }) {
  const H = level === 3 ? 'h3' : 'h2'
  return (
    <div className={cx(s.empty, tone === 'plain' ? s.plain : s.card, className)} role={live ? 'status' : undefined}>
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
