import Kbd from '../Kbd.jsx'
import LinkOrButton from '../LinkOrButton.jsx'
import Progress from '../Progress.jsx'
import { Icons } from '../icons.jsx'
import s from './FocusBar.module.css'

/**
 * FocusBar: the top bar of a flow, with no sidebar or tabs (spec 4.2, 5;
 * D2, DD2 for the check-in, D8, DD4 for creating a tracker). The way out,
 * then progress or a title, then the step count.
 *
 * Props
 *   surface    "checkin" (on the dark check-in page) or "light" (a flow on
 *              the page or canvas: a surface bar with a hairline on desktop),
 *              the same word Progress takes
 *   layout     "phone" (an icon-only way out, the bar, the count) or
 *              "desktop" (the way out with its word and Esc, the centre, the
 *              context or step on the right)
 *   exit       { label: "Leave" | "Cancel", ariaLabel?: "Leave the check-in.
 *              Answers so far are saved", onClick?, href?, kbd?: "Esc" }.
 *              On a phone only the icon shows, so ariaLabel (or label)
 *              names it. On desktop the word shows and the rest of
 *              ariaLabel follows it as hidden text, so the name starts with
 *              the word and there is no aria-label; kbd "Esc" draws the
 *              aria-hidden hint and sets aria-keyshortcuts="Escape".
 *   progress   props for Progress ({ total, current, color, states,
 *              valueText, ariaLabel }); the bar's surface and layout follow
 *              the bar's
 *   title      the flow's name ("New tracker"): the desktop centre when
 *              there is no progress
 *   step       the count ("3 of 6", "2 of 4"), aria-hidden when progress
 *              already says it
 *   context    the right side on desktop ("Evening check-in")
 *   as         the root element ("header")
 */
export default function FocusBar({
  as: Tag = 'header',
  surface = 'checkin',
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
  // On desktop the name is the words on the button: the visible word, then
  // the rest of ariaLabel as hidden text ("Cancel" + " the new tracker"),
  // so it starts with what you see and needs no aria-label (WCAG 2.5.3).
  // The Esc hint is aria-hidden, outside the name; aria-keyshortcuts says it.
  // A name that doesn't start with the word keeps the aria-label.
  const lead = desk && exit?.label && exitName?.startsWith(exit.label) ? exit.label : null
  const rest = lead ? exitName.slice(lead.length) : ''
  const exitInner = (
    <>
      <Icons.close size={20} />
      {desk && exit?.label && (
        <span aria-hidden={lead || !exit.ariaLabel ? undefined : 'true'}>
          {exit.label}
          {rest && <span className="sr">{rest}</span>}
        </span>
      )}
      {desk && exit?.kbd && <Kbd>{exit.kbd}</Kbd>}
    </>
  )
  const exitProps = {
    className: s.exit,
    'aria-label': lead || (desk && !exit?.ariaLabel) ? undefined : exitName,
    'aria-keyshortcuts': desk && exit?.kbd === 'Esc' ? 'Escape' : undefined,
    onClick: exit?.onClick,
  }
  const exitEl = exit ? (
    <LinkOrButton {...exitProps} href={exit.href} linkAs={LinkAs}>
      {exitInner}
    </LinkOrButton>
  ) : (
    <span />
  )

  const bar = progress ? (
    <Progress
      surface={surface === 'checkin' ? 'checkin' : 'light'}
      layout={desk ? 'desktop' : 'phone'}
      showCount={!!step}
      countText={step}
      {...progress}
    />
  ) : null

  return (
    <Tag
      className={[s.bar, className].filter(Boolean).join(' ')}
      data-variant={surface}
      data-layout={layout}
      data-surface={surface === 'checkin' ? 'dark' : undefined}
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
