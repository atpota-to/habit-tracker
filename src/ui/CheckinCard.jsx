import { useId } from 'react'
import Kbd from './Kbd.jsx'
import s from './CheckinCard.module.css'

function EyeOff() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M3.5 12s3-6 8.5-6 8.5 6 8.5 6-3 6-8.5 6-8.5-6-8.5-6z" />
      <path d="M4 20L20 4" />
    </svg>
  )
}

function Chevron() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M14.5 6l-6 6 6 6" />
    </svg>
  )
}

function Pencil() {
  return (
    <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M4.5 19.5h4l10-10a2.1 2.1 0 0 0-3-3l-10 10z" />
    </svg>
  )
}

/**
 * CheckinCard: one card of a check-in (spec 5, D2, D2b, D2c, DD2). The card
 * is the tracker's solid with on-solid text; it carries the header, the
 * question as the screen's h1, a hint, the input, and a foot with Back,
 * Add a note, the real no (where "no" means something) and Later.
 *
 *   <CheckinCard label="plum" icon={<MoodIcon />} name="Mood" offProfile
 *     question="How was today, overall?" hint="Tap an answer to log it and move on."
 *     context={<MiniLine tone="solid" … />} onBack={…} onNote={…} onLater={…}>
 *     {({ questionId, hintId }) => (
 *       <RatingInput labelledBy={questionId} describedBy={hintId} … />
 *     )}
 *   </CheckinCard>
 *
 * Props
 *   label, icon, name   the tracker (icon: an svg, drawn at 22px)
 *   offProfile          the "Off your profile" pill (`offProfileLabel`)
 *   meta                text at the right of the header instead of the pill
 *                       ("This week: 14.1 of 20 km", "2 of 3 this week")
 *   question            the h1 (`headingLevel` to change); hint: a line under it
 *   context             a chart or note for context, centred in the free
 *                       space above the input (D2's last six days)
 *   children            the input; a function gets { questionId, hintId }
 *                       for aria-labelledby and aria-describedby
 *   onBack / backDisabled / backLabel      "‹ Back" (the first card can
 *                       disable it; Leave lives in the FocusBar)
 *   onNote / noteLabel  "Add a note" (omit when the input has its own)
 *   no                  { label: "No run today", onClick }: the real no
 *   onLater / laterLabel "Later": save this card for later
 *   keys                show key hints (desktop): ← Back, N note, L Later
 *   peekLabel           the next card's label id: drawn peeking behind (phone)
 *   layout              "phone" (fills its container's height) or "desktop"
 *   enter               "forward" or "back": slide in from the right or the
 *                       left on mount (a 120ms fade under reduced motion)
 *   as                  the card element ("section"; a screen may pass "main")
 */
export default function CheckinCard({
  as: Tag = 'section',
  label,
  icon,
  name,
  offProfile = false,
  offProfileLabel = 'Off your profile',
  meta,
  question,
  hint,
  headingLevel = 1,
  context,
  children,
  onBack,
  backLabel = 'Back',
  backDisabled = false,
  onNote,
  noteLabel = 'Add a note',
  no,
  onLater,
  laterLabel = 'Later',
  keys = false,
  peekLabel,
  layout = 'phone',
  enter,
  className,
}) {
  const id = useId()
  const questionId = `${id}-q`
  const hintId = hint ? `${id}-hint` : undefined
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  const body = typeof children === 'function' ? children({ questionId, hintId }) : children
  const showKeys = keys && layout === 'desktop'

  return (
    <div
      className={[s.stack, className].filter(Boolean).join(' ')}
      data-layout={layout}
      data-peek={peekLabel && layout === 'phone' ? '' : undefined}
    >
      {peekLabel && layout === 'phone' && <div className={s.peek} data-label={peekLabel} aria-hidden="true" />}
      <Tag
        className={s.card}
        data-label={label}
        data-surface="solid"
        data-enter={enter}
        aria-labelledby={questionId}
        aria-describedby={hintId}
      >
        <div className={s.head}>
          {icon && (
            <span className={s.icon} aria-hidden="true">
              {icon}
            </span>
          )}
          <span className={s.name}>{name}</span>
          {offProfile ? (
            <span className={s.pill}>
              <EyeOff />
              {offProfileLabel}
            </span>
          ) : meta ? (
            <span className={s.meta}>{meta}</span>
          ) : null}
        </div>

        <H id={questionId} className={s.question}>
          {question}
        </H>
        {hint && (
          <p id={hintId} className={s.hint}>
            {hint}
          </p>
        )}

        <div className={s.body}>
          {context && <div className={s.context}>{context}</div>}
          <div className={s.input}>{body}</div>
        </div>

        {(onBack || onNote || no || onLater) && (
          <div className={s.foot}>
            {onBack ? (
              <button type="button" className={s.footBtn} onClick={onBack} disabled={backDisabled} data-edge="start">
                <Chevron />
                {backLabel}
                {showKeys && <Kbd>←</Kbd>}
              </button>
            ) : (
              <span />
            )}
            {(onNote || no) && (
              <span className={s.middle}>
                {onNote && (
                  <button type="button" className={s.footBtn} onClick={onNote}>
                    <Pencil />
                    {noteLabel}
                    {showKeys && <Kbd>N</Kbd>}
                  </button>
                )}
                {no && (
                  <button type="button" className={s.footBtn} onClick={no.onClick}>
                    {no.label}
                  </button>
                )}
              </span>
            )}
            {onLater ? (
              <button type="button" className={s.footBtn} onClick={onLater} data-edge="end">
                {laterLabel}
                {showKeys && <Kbd>L</Kbd>}
              </button>
            ) : (
              <span />
            )}
          </div>
        )}
      </Tag>
    </div>
  )
}
