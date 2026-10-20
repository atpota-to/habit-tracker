import Section from './Section.jsx'
import { labelAttr } from './labels.js'
import s from './Card.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

/**
 * Card: a panel on the desktop canvas or a phone page (DD1 "This week",
 * "Friends today", DD5's rail cards, D3's stat cards). A surface with a
 * hairline ring and a 26px radius, and, with a title, a Section head: the
 * heading, quieter meta words and one action.
 *
 *   <Card title="Friends today" action={{ label: 'See all', href: '/friends' }} pad="list">…</Card>
 *   <Card tone="tint" color="brick" title="Autumn kilometres">…</Card>
 *   <Card>…</Card>                         no heading: a plain panel
 *
 * Props
 *   title, headingLevel (2), meta, action, id   as Section; without title it
 *                is a plain <div> (or `as`)
 *   tone         'surface' (default: --surface, a 1px --fill-2 ring) |
 *                'sunken' (--sunken, no ring) | 'tint' (the label's tint:
 *                DD5's promo; pass color)
 *   color        a label id for tone="tint"
 *   pad          'md' (20px, default) | 'lg' (22px 24px 16px, a wide card
 *                with a table) | 'list' (20px 20px 8px: rows run to the
 *                foot)
 *   as           'section' (default with a title) | 'div'
 *   Anything else (aria-labelledby, data-*) goes to the root.
 */
export default function Card({
  title,
  headingLevel = 2,
  meta,
  action,
  id,
  tone = 'surface',
  color,
  pad = 'md',
  as,
  className,
  children,
  ...rest
}) {
  const cls = cx(s.card, className)
  const data = { 'data-tone': tone, 'data-pad': pad, 'data-label': tone === 'tint' ? labelAttr(color, 'Card') : undefined }
  if (!title) {
    const Tag = as || 'div'
    return (
      <Tag className={cls} {...data} {...rest}>
        {children}
      </Tag>
    )
  }
  return (
    <Section
      as={as || 'section'}
      title={title}
      headingLevel={headingLevel}
      meta={meta}
      action={action}
      id={id}
      className={cls}
      headClassName={s.head}
      {...data}
      {...rest}
    >
      {children}
    </Section>
  )
}
