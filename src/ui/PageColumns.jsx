import s from './PageColumns.module.css'

/**
 * Page layout pieces for desktop (spec 4.2), all flex, so nothing needs the
 * breakpoint in JS.
 *
 *   <PageBody>                     the main area: --main-pad, max 1120px, centred
 *     <PageHeader title="Home" />
 *     <PageColumns>
 *       <MainColumn>…hero, the week…</MainColumn>
 *       <Rail label="Friends and challenges">…cards…</Rail>
 *     </PageColumns>
 *   </PageBody>
 *
 * PageBody({ as = 'div', wide = false })   padding --main-pad (the phone
 *   gutter under 1000px), centred at --content-max (wide drops the max).
 * PageColumns({ gap = 'md' })   a wrapping row: the main column grows (flex
 *   999 1 560px), the rail takes 300 to 340px and wraps below the main column
 *   when the window is narrow. gap: 'md' 24px | 'lg' 32px.
 * MainColumn({ as = 'div' })    a column of stacked blocks, 16px apart;
 *   marked data-column="main", so a toast on desktop keeps to the band
 *   beside it (app/effects/Toaster.jsx).
 * Rail({ as = 'aside', label })  the context column (flex 1 1 300px, max
 *   340px); an <aside> named by `label`. Rails that only add context can be
 *   hidden under 1000px with `hideOnPhone`.
 * SubColumn({ as = 'div' })     a sub-page's own measure (Settings, Check-ins,
 *   Notifications): it wraps the page's header and body, which share one
 *   680px column (`--sub-max`). From 1000px the column starts at the page's
 *   left edge, where every place's title and every other sub-page's is, so
 *   a title never moves sideways between a place and a page under it; under
 *   1000px it is centred.
 */
export function PageBody({ as: Tag = 'div', wide = false, className, children, ...rest }) {
  return (
    <Tag className={[s.body, wide && s.wide, className].filter(Boolean).join(' ')} {...rest}>
      {children}
    </Tag>
  )
}

export default function PageColumns({ gap = 'md', className, children }) {
  return (
    <div className={[s.columns, className].filter(Boolean).join(' ')} data-gap={gap}>
      {children}
    </div>
  )
}

export function SubColumn({ as: Tag = 'div', className, children, ...rest }) {
  return (
    <Tag className={[s.sub, className].filter(Boolean).join(' ')} {...rest}>
      {children}
    </Tag>
  )
}

export function MainColumn({ as: Tag = 'div', className, children, ...rest }) {
  return (
    <Tag className={[s.main, className].filter(Boolean).join(' ')} data-column="main" {...rest}>
      {children}
    </Tag>
  )
}

export function Rail({ as: Tag = 'aside', label, hideOnPhone = false, className, children, ...rest }) {
  return (
    <Tag className={[s.rail, hideOnPhone && s.hideOnPhone, className].filter(Boolean).join(' ')} aria-label={label} {...rest}>
      {children}
    </Tag>
  )
}
