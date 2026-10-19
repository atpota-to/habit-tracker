import ProgressBar from './ProgressBar.jsx'
import s from './LevelCard.module.css'

function Chevron() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M9.5 6l6 6-6 6" />
    </svg>
  )
}

/**
 * LevelCard: your level on You (spec 5, D16): "Level 9 Committed", an ink
 * progress bar (the only ink on the card), XP to the next level and a note.
 * Level titles come from utils/leveling.js; the screen passes them in.
 *
 * Props
 *   level, title       9, "Committed"
 *   xpToNext, nextLevel  340, 10: printed as "340 XP to 10"
 *   progress           0..1 through the current level
 *   note               a line under the bar ("23 days checked in")
 *   href / linkAs / onOpen   open achievements; the card becomes a link
 *                      with a chevron
 *   label              the card's accessible summary; default "Level 9,
 *                      Committed. 340 XP to level 10"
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
  const summary =
    label ??
    [`Level ${level}${title ? `, ${title}` : ''}.`, xpToNext != null ? `${xpToNext} XP to level ${nextLevel ?? level + 1}` : null]
      .filter(Boolean)
      .join(' ')
  // In the link the aria-label is the name; on a static card the words are read as they are.
  const hide = href !== undefined ? 'true' : undefined
  const body = (
    <>
      <span className={s.top}>
        <span className={s.level} aria-hidden={hide}>
          Level {level} {title && <span className={s.title}>{title}</span>}
        </span>
        {(xpToNext != null || href !== undefined) && (
          <span className={s.xp}>
            {xpToNext != null && (
              <span aria-hidden={hide}>
                {xpToNext} XP to {nextLevel ?? level + 1}
              </span>
            )}
            {href !== undefined && (
              <span className={s.chev}>
                <Chevron />
              </span>
            )}
          </span>
        )}
      </span>
      <ProgressBar value={progress} max={1} tone="ink" size="sm" />
      {note && <span className={s.note}>{note}</span>}
    </>
  )
  const cls = [s.card, className].filter(Boolean).join(' ')
  if (href !== undefined) {
    const props = { className: cls, 'aria-label': `${summary}${note ? ` ${note}.` : ''}`, onClick: onOpen, 'data-link': '' }
    return LinkAs ? (
      <LinkAs {...props} to={href}>
        {body}
      </LinkAs>
    ) : (
      <a {...props} href={href}>
        {body}
      </a>
    )
  }
  return (
    <section className={cls} aria-label={summary}>
      {body}
    </section>
  )
}
