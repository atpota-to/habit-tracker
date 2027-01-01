import LinkOrButton from './LinkOrButton.jsx'
import ProgressBar from './ProgressBar.jsx'
import { Icons } from './icons.jsx'
import s from './LevelCard.module.css'

/**
 * LevelCard: your level on You's Badges (spec 5, D16): "Level 9 Committed", an ink
 * progress bar (the only ink on the card), XP to the next level and a note.
 * Level titles come from utils/leveling.js; the screen passes them in.
 *
 * Props
 *   level, title       9, "Committed"
 *   xpToNext, nextLevel  340, 10: printed as "340 XP to 10" (a number in
 *                      the locale's digits, "1,340"; a string as given)
 *   progress           0..1 through the current level
 *   note               a line under the bar ("23 days checked in")
 *   href / linkAs / onOpen   open achievements: with href the card is a
 *                      link, with only onOpen a button; either way it gets a
 *                      chevron. Without either it is a plain box whose words
 *                      are read as they are, not a landmark (it has no
 *                      heading of its own).
 *   label              the link's or button's name (the note follows it);
 *                      default "Level 9, Committed. 340 XP to 10." (the
 *                      words it shows, in order: WCAG 2.5.3)
 */
export default function LevelCard({
  level,
  title,
  xpToNext,
  nextLevel,
  progress = 0,
  note,
  href,
  linkAs: LinkAs,
  onOpen,
  label,
  className,
}) {
  // A number is printed in the locale's digits; words a caller already
  // formatted ("1,140") are printed as they are (Number() of them is NaN).
  const xp = xpToNext == null ? null : typeof xpToNext === 'number' ? xpToNext.toLocaleString() : String(xpToNext)
  const next = nextLevel ?? level + 1
  const summary =
    label ??
    [`Level ${level}${title ? `, ${title}` : ''}.`, xp != null ? `${xp} XP to ${next}.` : null]
      .filter(Boolean)
      .join(' ')
  const opens = href !== undefined || typeof onOpen === 'function'
  // In the link the aria-label is the name; on a static card the words are read as they are.
  const hide = opens ? 'true' : undefined
  // Real spaces between the level, the XP and the note (the flex boxes draw
  // none), so the card's words read "Committed 340 XP to 10 23 days", the
  // order the name says them in.
  const body = (
    <>
      <span className={s.top}>
        <span className={s.level} aria-hidden={hide}>
          Level {level} {title && <span className={s.title}>{title}</span>}
        </span>{' '}
        {(xp != null || opens) && (
          <span className={s.xp}>
            {xp != null && (
              <span aria-hidden={hide}>
                {xp} XP to {next}
              </span>
            )}
            {opens && (
              <span className={s.chev}>
                <Icons.chevronRight size={16} />
              </span>
            )}
          </span>
        )}
      </span>
      <ProgressBar value={progress} max={1} tone="ink" size="sm" />
      {note && ' '}
      {note && <span className={s.note}>{note}</span>}
    </>
  )
  const cls = [s.card, className].filter(Boolean).join(' ')
  if (opens) {
    return (
      <LinkOrButton
        className={cls}
        href={href}
        linkAs={LinkAs}
        onClick={onOpen}
        aria-label={`${summary}${note ? ` ${note}.` : ''}`}
        data-link=""
      >
        {body}
      </LinkOrButton>
    )
  }
  return <div className={cls}>{body}</div>
}
