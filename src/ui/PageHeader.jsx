// PageHeader: the top of a page and its one h1 (spec 4.1, 4.2; D1, D4, D11,
// D12, D15, D16, DD3, DD5).
//
//   A tab's top: the title (34px; 42 on desktop) with up to two 44px buttons.
//     <PageHeader title="Friends" actions={<><IconButton .../><IconButton .../></>} />
//     <PageHeader kicker="Sunday 18 October" title="Good evening" actions={...} />
//   A sub-page: "‹ Parent" above a 28px title, with the page's own buttons
//   (a Menu, Edit, Share) at the right of the back row.
//     <PageHeader back={{ label: 'Friends', href: '/friends', linkAs: Link }}
//       backActions={<Menu .../>} title="Groups and challenges" />
//
// Props
//   title, kicker (small words above the title), description (under it)
//   actions      right of the title (a tab page)
//   back         { label, href, onClick, linkAs, state, plain, link } or a
//                node; makes it a sub-page (`state` rides the router link,
//                `plain` drops the hidden "Back to", `link` draws a text link
//                with no chevron for a way on that isn't back: BackLink)
//   backActions  right of the back row (a sub-page)
//   headingLevel the heading level, 1 by default (one h1 per screen)
//   titleId      the heading's id, to label the page's <main> by it
//   flush        no side gutters (the page already pads its content)
//
// A tracker's or a challenge's page opens with its colour instead: that is
// SolidHero (D6, D13).
//
// On a phone it brings its own gutters (16px, the title at 22px) and the
// top safe-area inset; from 1000px the page's main padding takes over.
import BackLink from './BackLink.jsx'
import s from './PageHeader.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

export default function PageHeader({
  title,
  kicker,
  description,
  actions,
  back,
  backActions,
  headingLevel = 1,
  titleId,
  flush = false,
  className,
}) {
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  const sub = !!back
  const backNode =
    back && typeof back === 'object' && !('$$typeof' in back) ? (
      <BackLink
        href={back.href}
        onClick={back.onClick}
        linkAs={back.linkAs}
        plain={!!back.plain}
        link={!!back.link}
        state={back.state}
        className={back.link ? s.backText : undefined}
      >
        {back.label}
      </BackLink>
    ) : (
      back
    )

  if (sub) {
    return (
      <header className={cx(s.header, s.sub, flush && s.flush, className)}>
        <div className={s.backRow}>
          {backNode}
          {backActions && <div className={s.actions}>{backActions}</div>}
        </div>
        <div className={s.subTitles}>
          {kicker && <p className={s.kicker}>{kicker}</p>}
          <H id={titleId} className={s.subTitle}>
            {title}
          </H>
          {description && <p className={s.description}>{description}</p>}
        </div>
      </header>
    )
  }

  return (
    <header className={cx(s.header, s.tab, kicker && s.withKicker, flush && s.flush, className)}>
      <div className={s.titles}>
        {kicker && <p className={s.kicker}>{kicker}</p>}
        <H id={titleId} className={s.title}>
          {title}
        </H>
        {description && <p className={s.description}>{description}</p>}
      </div>
      {actions && <div className={s.actions}>{actions}</div>}
    </header>
  )
}
