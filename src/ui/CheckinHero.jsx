import { useId } from 'react'
import Emoji from './Emoji.jsx'
import Kbd from './Kbd.jsx'
import LinkOrButton from './LinkOrButton.jsx'
import { Icons } from './icons.jsx'
import { labelAttr } from './labels.js'
import s from './CheckinHero.module.css'

const HEADLINES = {
  due: ({ remaining }) => `${remaining} to go`,
  upcoming: ({ nextTime }) => (nextTime ? `Next at ${nextTime}` : 'Nothing due'),
  waiting: ({ remaining }) => (remaining > 1 ? `${remaining} are waiting` : 'One is waiting'),
  partial: ({ done, total }) => `${done} of ${total} today`,
  catchup: ({ remaining }) => (remaining > 1 ? `${remaining} left from last night` : 'One left from last night'),
}

const START = { due: 'Start', upcoming: 'Start now', waiting: 'Answer now', partial: 'Start', catchup: 'Answer it now' }

/**
 * CheckinHero: the next check-in on Home (spec 5, D1, D1b, DD1). The one
 * dark thing on the page: the check-in's name, the streak as a link, the big
 * "6 to go", a time line, the queue as chips in the order it will ask, and
 * Start (white on dark).
 *
 * Props
 *   name          "Evening check-in" (an h2; `headingLevel` changes it)
 *   state         "due" (default) | "upcoming" (nothing due: shows the
 *                 next time) | "waiting" (a random moment has passed) |
 *                 "partial" (a random or count check-in: "2 of 3 today") |
 *                 "catchup" (a times check-in left open from last night)
 *   remaining     how many are still to ask (due, waiting, catchup)
 *   done, total   for "partial"
 *   nextTime      for "upcoming": "8:30 PM" (the caller formats it)
 *   headline      overrides the big line; `line`: the time line under it
 *                 ("About 2 minutes", or on desktop "About 2 minutes. It
 *                 asks at 8:30 PM, or start now."). The caller writes it;
 *                 copy for times and random schedules mentions a reminder
 *                 only when this device has one on (spec 10.10).
 *   streak        "23-day streak"; streakHref / onStreak make it a link
 *   queue         [{ id, name, color, emoji? }] in the order it will ask:
 *                 each chip leads with the tracker's emoji (D-37), or its
 *                 label's dot where none is given
 *   queueLabel    the list's name ("In the order it will ask")
 *   startLabel    default per state ("Start", "Start now", "Answer now")
 *   onStart / startHref / linkAs   the Start action
 *   startKey      a key hint shown under Start on desktop ("Space")
 *   layout        "phone" (D1) or "desktop" (DD1: number and Start side by
 *                 side; the number steps down when the hero is narrow)
 */
export default function CheckinHero({
  name,
  state = 'due',
  remaining = 0,
  done = 0,
  total = 0,
  nextTime,
  headline,
  line,
  streak,
  streakHref,
  onStreak,
  queue = [],
  queueLabel = 'In the order it will ask',
  startLabel,
  onStart,
  startHref,
  startKey,
  linkAs: LinkAs,
  layout = 'phone',
  headingLevel = 2,
  className,
}) {
  const id = useId()
  const wide = layout === 'desktop'
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  const big = headline ?? (HEADLINES[state] || HEADLINES.due)({ remaining, done, total, nextTime })
  const startText = startLabel ?? START[state] ?? 'Start'

  const streakInner = (
    <>
      <span className={s.streakDot} aria-hidden="true" />
      {streak}
    </>
  )
  let streakEl = null
  if (streak) {
    if (streakHref !== undefined || onStreak)
      streakEl = (
        <LinkOrButton className={s.streak} href={streakHref} linkAs={LinkAs} onClick={onStreak} data-opens="">
          {streakInner}
        </LinkOrButton>
      )
    else streakEl = <span className={s.streak}>{streakInner}</span>
  }

  const startEl = (
    <LinkOrButton className={s.start} href={startHref} linkAs={LinkAs} onClick={onStart}>
      {startText}
      <Icons.arrowRight size={20} />
    </LinkOrButton>
  )

  const queueEl = queue.length ? (
    <ol className={s.queue} aria-label={queueLabel}>
      {queue.map((q) => (
        <li key={q.id ?? q.name} className={s.chip} data-label={labelAttr(q.color, 'CheckinHero queue')}>
          {q.emoji ? <Emoji size={15} className={s.chipEmoji}>{q.emoji}</Emoji> : <span className={s.dot} aria-hidden="true" />}
          <span className={s.chipName}>{q.name}</span>
        </li>
      ))}
    </ol>
  ) : null

  return (
    <section
      className={[s.hero, className].filter(Boolean).join(' ')}
      data-surface="dark"
      data-layout={wide ? 'wide' : 'compact'}
      data-state={state}
      aria-labelledby={`${id}-name`}
      aria-describedby={`${id}-big`}
    >
      <div className={s.head}>
        <H id={`${id}-name`} className={s.name}>
          {name}
        </H>
        {streakEl}
      </div>
      {wide ? (
        <div className={s.middle}>
          <div className={s.words}>
            <span id={`${id}-big`} className={s.big}>
              {big}
            </span>
            {line && <span className={s.line}>{line}</span>}
          </div>
          <div className={s.go}>
            {startEl}
            {startKey && (
              <span className={s.press} data-kbd="" aria-hidden="true">
                or press <Kbd>{startKey}</Kbd>
              </span>
            )}
          </div>
        </div>
      ) : (
        <div className={s.words}>
          <span id={`${id}-big`} className={s.big}>
            {big}
          </span>
          {line && <span className={s.line}>{line}</span>}
        </div>
      )}
      {queueEl}
      {!wide && startEl}
    </section>
  )
}

/**
 * CheckinCatchUp: last night's unfinished card, offered gently above the
 * morning's hero (D1b). On the tint of the tracker that is left, with
 * "Answer it now" and "Let it go".
 *
 *   <CheckinCatchUp color="mustard" title="One left from last night"
 *     text="Garden log is open until noon, and will be dated Sunday."
 *     onAnswer={…} onLetGo={…} />
 */
export function CheckinCatchUp({
  color,
  title = 'One left from last night',
  text,
  answerLabel = 'Answer it now',
  letGoLabel = 'Let it go',
  onAnswer,
  answerHref,
  onLetGo,
  linkAs: LinkAs,
  headingLevel = 2,
  className,
}) {
  const id = useId()
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  const answer = (
    <LinkOrButton className={s.catchAnswer} href={answerHref} linkAs={LinkAs} onClick={onAnswer}>
      {answerLabel}
    </LinkOrButton>
  )
  return (
    <section className={[s.catch, className].filter(Boolean).join(' ')} data-label={labelAttr(color, 'CheckinCatchUp')} aria-labelledby={`${id}-t`}>
      <div className={s.catchWords}>
        <H id={`${id}-t`} className={s.catchTitle}>
          {title}
        </H>
        {text && <p className={s.catchText}>{text}</p>}
      </div>
      <div className={s.catchActions}>
        {answer}
        {onLetGo && (
          <button type="button" className={s.catchLetGo} onClick={onLetGo}>
            {letGoLabel}
          </button>
        )}
      </div>
    </section>
  )
}
