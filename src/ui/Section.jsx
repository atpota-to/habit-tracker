// Section: a heading, an optional action and its content (spec 5; D1, D11,
// D12, D16, DD3, DD5).
//
//   <Section title="Groups and challenges" action={{ label: 'See all', href: '/friends/groups' }}>
//     ...
//   </Section>
//   <Section title="Evening check-in" meta="8:30 PM · 6 to go">...</Section>
//
// The <section> is labelled by its heading. The heading is display 19 at
// 800, inset 6px so it sits at the 22px title line inside a 16px gutter.
//
// Props
//   title       the heading's words
//   headingLevel  2 (default) or 3
//   meta        quieter words after the title, inside the heading (DD3)
//   action      a node, or { label, href, onClick, linkAs }: a 44px text
//               link at the right. Its name gets the title appended for
//               screen readers ("See all, Groups and challenges"), unless
//               the label already says it ("All settings" under Settings).
//   as          'section' (default) | 'div' (no landmark)
//   id          the heading id (generated when omitted)
//   Anything else (data-*, aria-*) goes to the root.
//
// Inside [data-sections='quiet'] (the board's inspector, DD3) every section
// has a small dim title close over its rows, its meta on the same line
// ("October · 47.6 km").
//
// A group that folds away when done (D4's finished check-in) is a
// Disclosure; a section drawn as a panel is a Card.
import { useId } from 'react'
import LinkOrButton from './LinkOrButton.jsx'
import s from './Section.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

// The name is one run of hidden text over the drawn label ("See all, Groups
// and challenges"): a hidden span after the label would be read with a space
// before its comma ("See all , Groups…").
function Action({ label, href, onClick, linkAs, title }) {
  const words = typeof label === 'string' || typeof label === 'number' ? String(label) : null
  const adds = typeof title === 'string' && title !== '' && !(words != null && words.toLowerCase().includes(title.toLowerCase()))
  let inner = label
  if (adds && words != null) {
    inner = (
      <>
        <span aria-hidden="true">{label}</span>
        <span className="sr">{`${words}, ${title}`}</span>
      </>
    )
  } else if (adds) {
    inner = (
      <>
        {label}
        <span className="sr">, {title}</span>
      </>
    )
  }
  return (
    <LinkOrButton className={s.action} href={href} linkAs={linkAs} onClick={onClick}>
      {inner}
    </LinkOrButton>
  )
}

export default function Section({
  title,
  headingLevel = 2,
  meta,
  action,
  as: Tag = 'section',
  id,
  className,
  headClassName,
  children,
  ...rest
}) {
  const auto = useId()
  const headingId = id || `${auto}-h`
  const H = headingLevel === 3 ? 'h3' : 'h2'
  const actionNode =
    action && typeof action === 'object' && !('$$typeof' in action) && 'label' in action ? <Action {...action} title={title} /> : action
  return (
    <Tag className={cx(s.section, className)} aria-labelledby={Tag === 'section' ? headingId : undefined} {...rest}>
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
