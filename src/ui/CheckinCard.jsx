import { forwardRef, useId, useLayoutEffect, useRef } from 'react'
import Kbd from './Kbd.jsx'
import { Icons } from './icons.jsx'
import { labelAttr } from './labels.js'
import s from './CheckinCard.module.css'

/**
 * CheckinCard: one card of a check-in (spec 5, D2, D2b, D2c, DD2). The card
 * is the tracker's solid with on-solid text; it carries the header, the
 * question as the screen's h1, a hint, the input, and a foot with Back,
 * Add a note, the real no (where "no" means something) and Later.
 *
 *   <CheckinCard color="plum" icon={<Icons.mood />} name="Mood" offProfile
 *     question="How was today, overall?" hint="Tap an answer to log it and move on."
 *     context={<MiniLine tone="solid" … />} onBack={…} onNote={…} onLater={…}>
 *     {({ questionId, hintId }) => (
 *       <RatingInput labelledBy={questionId} describedBy={hintId} … />
 *     )}
 *   </CheckinCard>
 *
 * Props
 *   color, icon, name   the tracker: its label id, an icon (drawn at 22px),
 *                       its name
 *   offProfile          the "Off your profile" pill (`offProfileLabel`)
 *   inSpace             the "Private space" pill instead, with a lock
 *   meta                text at the right of the header instead of the pill
 *                       ("This week: 14.1 of 20 km", "2 of 3 this week")
 *   question            the h1 (`headingLevel` to change); hint: a line under it.
 *                       It takes tabIndex=-1, so a screen can move focus to it
 *                       when the card changes: pass `questionRef`, or call
 *                       ref.current.querySelector('[data-question]')
 *   position            hidden words that describe the question ("Question 3
 *                       of 6"): focus lands on it when the card changes, and
 *                       the bar's "3 of 6" is aria-hidden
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
 *   peekColor           the next card's label id: drawn peeking behind (phone)
 *   layout              "phone" (fills its container's height) or "desktop"
 *   enter               "forward" or "back": slide in from the right or the
 *                       left on mount (a 120ms fade under reduced motion).
 *                       The card it replaces leaves the same way at the same
 *                       time (below)
 *   as                  the card element ("section"; a screen may pass "main")
 *
 * Focus hand-off (spec 8, P3.4): when an answer swaps the card, the focused
 * radio unmounts. The screen moves focus to the new card's question
 * (questionRef.current.focus()) or to its input (each input forwards a ref
 * to the control that holds its tab stop). The ref is the card element.
 *
 * The card that was answered leaves as the next comes in (owner, 2026-12-29:
 * it used to go in one frame). A card is keyed, so React takes the old one
 * out in the commit that puts the new one in: the old card's layout cleanup
 * (its node still in the page) leaves its node and where it was, and the new
 * card, mounting with `enter` in that same commit, draws a copy of it over
 * itself, inert and hidden from assistive technology, sliding off the way
 * the new one comes from (CheckinCard.module.css `.ghost`). Nothing in the flow knows of
 * it: focus, the keys and a fast second answer go to the new card at once.
 */
let left = null

function drawLeaving(old, next, enter) {
  const ghost = old.node.cloneNode(true)
  ghost.className = `${old.node.className} ${s.ghost}`
  ghost.setAttribute('aria-hidden', 'true')
  ghost.setAttribute('inert', '')
  ghost.querySelector(`.${s.peek}`)?.remove()
  // A copy shares nothing with the page: no ids to point at, no radio group
  // to take a checked answer from, no entrance of its own to replay.
  for (const el of ghost.querySelectorAll('[id], [name], [for], [data-enter], [data-question]')) {
    el.removeAttribute('id')
    el.removeAttribute('name')
    el.removeAttribute('for')
    el.removeAttribute('data-enter')
    el.removeAttribute('data-question')
  }
  const card = ghost.querySelector(`.${s.card}`)
  if (!card) return
  card.setAttribute('data-leave', enter)
  // Laid over the new card, inside its box, so it keeps to that frame while
  // the page settles (the strip above makes room a render after the card
  // changes). On desktop a card is as tall as what it holds, so the copy
  // keeps its own height.
  if (old.node.getAttribute('data-layout') !== 'phone') Object.assign(ghost.style, { bottom: 'auto', height: `${old.rect.height}px` })
  const done = () => ghost.remove()
  card.addEventListener('animationend', (e) => e.target === card && done())
  card.addEventListener('animationcancel', (e) => e.target === card && done())
  setTimeout(done, 1200)
  next.appendChild(ghost)
}

function useLeaving(stack, enter) {
  useLayoutEffect(() => {
    const node = stack.current
    const old = left
    left = null
    // A node still in the page is this card's own (an effect run twice in
    // development), never one that left.
    if (old && enter && node && !old.node.isConnected) drawLeaving(old, node, enter)
    return () => {
      if (!node) return
      const mine = { node, rect: node.getBoundingClientRect() }
      left = mine
      // Only the commit that takes this card out may draw it leaving.
      queueMicrotask(() => {
        if (left === mine) left = null
      })
    }
    // On mount and unmount alone: `enter` is how this card came in.
  }, [])
}

const CheckinCard = forwardRef(function CheckinCard({
  as: Tag = 'section',
  color,
  icon,
  name,
  offProfile = false,
  offProfileLabel = 'Off your profile',
  inSpace = false,
  meta,
  question,
  position,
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
  peekColor,
  layout = 'phone',
  enter,
  questionRef,
  className,
}, ref) {
  const id = useId()
  const questionId = `${id}-q`
  const hintId = hint ? `${id}-hint` : undefined
  const positionId = position ? `${id}-pos` : undefined
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  const body = typeof children === 'function' ? children({ questionId, hintId }) : children
  const showKeys = keys && layout === 'desktop'
  const stack = useRef(null)
  useLeaving(stack, enter)

  return (
    <div
      ref={stack}
      className={[s.stack, className].filter(Boolean).join(' ')}
      data-layout={layout}
      data-peek={peekColor && layout === 'phone' ? '' : undefined}
    >
      {peekColor && layout === 'phone' && <div className={s.peek} data-label={labelAttr(peekColor, 'CheckinCard peek')} aria-hidden="true" />}
      <Tag
        ref={ref}
        className={s.card}
        data-label={labelAttr(color, 'CheckinCard')}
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
          {inSpace || offProfile ? (
            <span className={s.pill}>
              {inSpace ? <Icons.lock size={14} /> : <Icons.eyeOff size={14} />}
              {inSpace ? 'Private space' : offProfileLabel}
            </span>
          ) : meta ? (
            <span className={s.meta}>{meta}</span>
          ) : null}
        </div>

        <H id={questionId} ref={questionRef} tabIndex={-1} data-question="" className={s.question} aria-describedby={positionId}>
          {question}
        </H>
        {position && (
          <span id={positionId} className="sr">
            {position}
          </span>
        )}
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
                <Icons.chevronLeft size={18} />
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
                    <Icons.pencil size={17} />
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
})

export default CheckinCard
