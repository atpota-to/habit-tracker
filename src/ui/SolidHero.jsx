import { useId } from 'react'
import BackLink from './BackLink.jsx'
import ProgressBar from './ProgressBar.jsx'
import DayBoxes from './charts/DayBoxes.jsx'
import Tick from './Tick.jsx'
import { labelAttr } from './labels.js'
import s from './SolidHero.module.css'

/**
 * SolidHero, SolidPanel: the top of a tracker's or a challenge's page, in
 * its colour (D6 "Run · This week 14.1 of 20 km", D13 "Autumn kilometres ·
 * 3rd"). The band is the label's solid with on-solid words: the back row
 * with the page's buttons, an eyebrow line, the icon and the title (the
 * page's h1), the big figure with its unit, an on-solid ProgressBar and a
 * note. The page's body follows in a SolidPanel, a --page panel with a 32px
 * top radius that rises over the band. From 1000px the band is a rounded
 * card and the panel does not overlap.
 *
 *   <SolidHero color="brick" back={{ label: 'Trackers', href: '/trackers', linkAs }}
 *     backActions={<Button variant="text" size="sm">Edit</Button>}
 *     icon={<Icons.run size={24} />} title="Run"
 *     figureLabel="This week" value="14.1" unit="of 20 km"
 *     progress={{ value: 14.1, max: 20 }} note="5.9 km to go this week." />
 *   <SolidPanel>…</SolidPanel>
 *
 *   <SolidHero color="brick" back={…} eyebrow="Public challenge · 6 people"
 *     eyebrowIcon={<Icons.globe size={14} />} title="Autumn kilometres"
 *     description="Most km in October. Ends Saturday 31 October."
 *     value="3rd" aside={<><strong>47.6 km</strong><span>4.4 km to 2nd</span></>} />
 *
 * Props
 *   color          the label id
 *   back           { label, href, onClick, linkAs, state, plain, link } or a
 *                  node, as PageHeader's (BackLink: `state` rides the router
 *                  link, `plain` drops the hidden "Back to", `link` draws a
 *                  text link with no chevron, in the on-solid colour);
 *                  backActions
 *   eyebrow, eyebrowIcon   a 13px line above the title (D13)
 *   icon           the tracker's emoji on a 44px white circle beside the title
 *   title, headingLevel (1), titleId, description (a 15px line under it)
 *   figureLabel    "This week" over the figure (D6)
 *   value, unit    the figure (64px; 56 under 1000px) and its unit (19px)
 *   aside          words beside the figure instead of a unit (D13)
 *   progress       { value, max, mark?, partial? }: an on-solid ProgressBar
 *                  (decorative: the figure says it; `mark` where the pace
 *                  toward a goal's date stands today, D-30; `partial` what
 *                  is under way and not yet counted, P10.4)
 *   slots          { days, columns }: in place of the bar, a slot for each
 *                  time the goal asks for, the ones done filled ("1 of 4
 *                  times", D-73; DayBoxes, decorative as the bar is)
 *   note           a 15px line at the foot
 */
export default function SolidHero({
  color,
  back,
  backActions,
  eyebrow,
  eyebrowIcon,
  icon,
  title,
  headingLevel = 1,
  titleId,
  description,
  figureLabel,
  value,
  unit,
  aside,
  progress,
  slots,
  note,
  className,
}) {
  const auto = useId()
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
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
  return (
    <header className={[s.hero, className].filter(Boolean).join(' ')} data-label={labelAttr(color, 'SolidHero')} data-surface="solid">
      {(backNode || backActions) && (
        <div className={s.backRow}>
          {backNode || <span />}
          {backActions && <div className={s.actions}>{backActions}</div>}
        </div>
      )}
      {eyebrow && (
        <p className={s.eyebrow}>
          {eyebrowIcon && (
            <span className={s.eyebrowIcon} aria-hidden="true">
              {eyebrowIcon}
            </span>
          )}
          {eyebrow}
        </p>
      )}
      <div className={s.titleRow}>
        {icon && (
          <span className={s.icon} aria-hidden="true">
            {icon}
          </span>
        )}
        <H id={titleId || `${auto}-t`} className={s.title}>
          {title}
        </H>
      </div>
      {description && <p className={s.description}>{description}</p>}
      {(value != null || figureLabel) && (
        <div className={s.figureBlock} data-aside={aside ? '' : undefined}>
          {figureLabel && <span className={s.figureLabel}>{figureLabel}</span>}
          <span className={s.figure}>
            {value != null && <Tick className={s.value}>{value}</Tick>}
            {unit && <span className={s.unit}>{unit}</span>}
            {aside && <span className={s.aside}>{aside}</span>}
          </span>
        </div>
      )}
      {progress && <ProgressBar className={s.progress} value={progress.value} max={progress.max} mark={progress.mark} partial={progress.partial} tone="on-solid" />}
      {slots && <DayBoxes className={s.progress} days={slots.days} columns={slots.columns} tone="solid" decorative />}
      {note && <p className={s.note}>{note}</p>}
    </header>
  )
}

/** The page's body under a SolidHero: a --page panel rising over the band. */
export function SolidPanel({ as: Tag = 'div', className, children, ...rest }) {
  return (
    <Tag className={[s.panel, className].filter(Boolean).join(' ')} {...rest}>
      {children}
    </Tag>
  )
}
