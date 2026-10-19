import Kbd from '../Kbd.jsx'
import Progress from '../Progress.jsx'
import s from './FocusBar.module.css'

function Close({ size = 20 }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M6 6l12 12M18 6L6 18" />
    </svg>
  )
}

/**
 * FocusBar: the top bar of a flow, with no sidebar or tabs (spec 4.2, 5;
 * D2, DD2 for the check-in, D8, DD4 for creating a tracker). The way out,
 * then progress or a title, then the step count.
 *
 * Props
 *   variant    "checkin" (on the dark check-in page) or "light" (a flow on
 *              the page or canvas: a surface bar with a hairline on desktop)
 *   layout     "phone" (an icon-only way out, the bar, the count) or
 *              "desktop" (the way out with its word and Esc, the centre, the
 *              context or step on the right)
 *   exit       { label: "Leave" | "Cancel", ariaLabel?: "Leave the check-in.
 *              Answers so far are saved", onClick?, href?, kbd?: "Esc" }.
 *              On a phone only the icon shows, so ariaLabel (or label)
 *              names it.
 *   progress   props for Progress ({ total, current, label, states,
 *              valueText, ariaLabel }); the bar's surface follows variant
 *   title      the flow's name ("New tracker"): the desktop centre when
 *              there is no progress
 *   step       the count ("3 of 6", "2 of 4"), aria-hidden when progress
 *              already says it
 *   context    the right side on desktop ("Evening check-in")
 *   as         the root element ("header")
 */
export default function FocusBar({
  as: Tag = 'header',
  variant = 'checkin',
  layout = 'phone',
  exit,
  progress,
  title,
  step,
  context,
  linkAs: LinkAs,
  className,
}) {
  const desk = layout === 'desktop'
  const exitName = exit ? exit.ariaLabel || exit.label : undefined
  const exitInner = (
    <>
      <Close />
      {desk && exit?.label && <span aria-hidden={exit.ariaLabel ? 'true' : undefined}>{exit.label}</span>}
      {desk && exit?.kbd && <Kbd>{exit.kbd}</Kbd>}
    </>
  )
  const exitProps = {
    className: s.exit,
    'aria-label': desk && !exit?.ariaLabel ? undefined : exitName,
    onClick: exit?.onClick,
  }
  let exitEl = <span />
  if (exit) {
    if (exit.href !== undefined)
      exitEl = LinkAs ? (
        <LinkAs {...exitProps} to={exit.href}>
          {exitInner}
        </LinkAs>
      ) : (
        <a {...exitProps} href={exit.href}>
          {exitInner}
        </a>
      )
    else
      exitEl = (
        <button type="button" {...exitProps}>
          {exitInner}
        </button>
      )
  }

  const bar = progress ? (
    <Progress
      surface={variant === 'checkin' ? 'checkin' : 'light'}
      size={desk ? 'desktop' : 'phone'}
      showCount={!!step}
      countText={step}
      {...progress}
    />
  ) : null

  return (
    <Tag
      className={[s.bar, className].filter(Boolean).join(' ')}
      data-variant={variant}
      data-layout={layout}
      data-surface={variant === 'checkin' ? 'dark' : undefined}
    >
      <div className={s.start}>{exitEl}</div>
      <div className={s.centre}>
        {bar || (title && <span className={s.title}>{title}</span>)}
      </div>
      <div className={s.end}>
        {desk && context && <span className={s.context}>{context}</span>}
        {!bar && step && <span className={s.step}>{step}</span>}
      </div>
    </Tag>
  )
}
