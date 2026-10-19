// Section: a heading, an optional action and its content (spec 5; D1, D11,
// D12, D16, DD3, DD5).
//
//   <Section title="Groups and challenges" action={{ label: 'See all', href: '/friends/groups' }}>
//     ...
//   </Section>
//   <Section title="Evening check-in" meta="20:30 · 6 to go">...</Section>
//
// The <section> is labelled by its heading. The heading is display 19 at
// 800, inset 6px so it sits at the 22px title line inside a 16px gutter.
//
// Props
//   title       the heading's words
//   level       2 (default) or 3
//   meta        quieter words after the title, inside the heading (DD3)
//   action      a node, or { label, href, onClick, linkAs }: a 44px text
//               link at the right. Its name gets the title appended for
//               screen readers ("See all, Groups and challenges").
//   as          'section' (default) | 'div' (no landmark)
//   id          the heading id (generated when omitted)
import { useId } from 'react'
import s from './Section.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

function Action({ label, href, onClick, linkAs: LinkAs, title }) {
  const extra = typeof title === 'string' ? <span className="sr">, {title}</span> : null
  if (href !== undefined) {
    return LinkAs ? (
      <LinkAs className={s.action} to={href} onClick={onClick}>
        {label}
        {extra}
      </LinkAs>
    ) : (
      <a className={s.action} href={href} onClick={onClick}>
        {label}
        {extra}
      </a>
    )
  }
  return (
    <button type="button" className={s.action} onClick={onClick}>
      {label}
      {extra}
    </button>
  )
}

export default function Section({ title, level = 2, meta, action, as: Tag = 'section', id, className, headClassName, children }) {
  const auto = useId()
  const headingId = id || `${auto}-h`
  const H = level === 3 ? 'h3' : 'h2'
  const actionNode =
    action && typeof action === 'object' && !('$$typeof' in action) && 'label' in action ? <Action {...action} title={title} /> : action
  return (
    <Tag className={cx(s.section, className)} aria-labelledby={Tag === 'section' ? headingId : undefined}>
      <div className={cx(s.head, headClassName)}>
        <H id={headingId} className={s.title}>
          {title}
          {meta && <span className={s.meta}>{meta}</span>}
        </H>
        {actionNode}
      </div>
      {children}
    </Tag>
  )
}
