import { useId } from 'react'
import Avatar from './Avatar.jsx'
import Chip from './Chip.jsx'
import s from './FeedCard.module.css'

function Heart({ filled }) {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill={filled ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth={filled ? 0 : 2} strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M12 20s-7.5-4.6-7.5-10A4.3 4.3 0 0 1 12 7.4 4.3 4.3 0 0 1 19.5 10c0 5.4-7.5 10-7.5 10z" />
    </svg>
  )
}

function Bubble() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M5 18.5v-12A1.5 1.5 0 0 1 6.5 5h11A1.5 1.5 0 0 1 19 6.5v8a1.5 1.5 0 0 1-1.5 1.5H8z" />
    </svg>
  )
}

function Dots() {
  return (
    <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true" focusable="false">
      <circle cx="5.5" cy="12" r="1.8" />
      <circle cx="12" cy="12" r="1.8" />
      <circle cx="18.5" cy="12" r="1.8" />
    </svg>
  )
}

/**
 * FeedCard: a friend's check-in in the feed (spec 5, D11, DD5). A neutral
 * avatar, the name (a link to their profile), "Evening check-in · 20:12",
 * what they logged as chips on each tracker's tint (only what was logged,
 * only what is public), each note attached to its tracker ("On Run"), and
 * like and reply counts. No scores on people: never "3 of 4".
 *
 * Props
 *   name, initials?, avatarSrc?   the person (the avatar is decorative)
 *   nameHref / linkAs / onName    the name as a link to their profile
 *   meta              "Evening check-in · 20:12"
 *   items             [{ id, text: "Run 8.4 km", label: "brick" }]
 *   notes             [{ id, tracker: "Run", label, text }]; notePrefix ("On")
 *   likes             { count, pressed, onToggle }: aria-pressed, named
 *                     "Like, 3 likes"
 *   replies           { count, onClick, expanded?, controls? }: named
 *                     "Replies, 1"; expanded/controls when the thread opens
 *                     inline (desktop)
 *   more              { label: "More: mute or report", onClick } (a menu
 *                     button; the menu itself is the caller's)
 *   children          the inline reply thread (FeedReplies), under a rule
 *   layout            "phone" (an outlined card) or "desktop" (a surface)
 *   headingLevel      the name is a heading (3 by default) so the feed can
 *                     be skimmed by heading
 */
export default function FeedCard({
  name,
  initials,
  avatarSrc,
  nameHref,
  linkAs: LinkAs,
  onName,
  meta,
  items = [],
  notes = [],
  notePrefix = 'On',
  likes,
  replies,
  more,
  children,
  layout = 'phone',
  headingLevel = 3,
  className,
}) {
  const id = useId()
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  const desk = layout === 'desktop'
  let nameEl = name
  if (nameHref !== undefined)
    nameEl = LinkAs ? (
      <LinkAs className={s.nameLink} to={nameHref} onClick={onName}>
        {name}
      </LinkAs>
    ) : (
      <a className={s.nameLink} href={nameHref} onClick={onName}>
        {name}
      </a>
    )

  return (
    <article className={[s.card, className].filter(Boolean).join(' ')} data-layout={layout} aria-labelledby={`${id}-n`}>
      <div className={s.head}>
        <Avatar name={name} initials={initials} src={avatarSrc} size={40} style={desk ? { '--av': '44px', fontSize: 15 } : undefined} />
        <div className={s.who}>
          <H id={`${id}-n`} className={s.name}>
            {nameEl}
          </H>
          {meta && <span className={s.meta}>{meta}</span>}
        </div>
        {more && (
          <button type="button" className={s.more} aria-label={more.label || 'More'} aria-haspopup="menu" onClick={more.onClick}>
            <Dots />
          </button>
        )}
      </div>

      {items.length > 0 && (
        <ul role="list" className={s.items} aria-label="Logged">
          {items.map((it) => (
            <Chip key={it.id ?? it.text} as="li" color={it.label}>
              {it.text}
            </Chip>
          ))}
        </ul>
      )}

      {notes.map((n) => (
        <p key={n.id ?? n.text} className={s.note} data-label={n.label}>
          <span className={s.on}>
            {notePrefix} {n.tracker}
          </span>
          {n.text}
        </p>
      ))}

      {(likes || replies) && (
        <div className={s.actions}>
          {likes && (
            <button
              type="button"
              className={s.act}
              data-kind="like"
              aria-pressed={!!likes.pressed}
              aria-label={`Like, ${likes.count} ${likes.count === 1 ? 'like' : 'likes'}`}
              onClick={likes.onToggle}
            >
              <span className={s.heart} data-label="brick">
                <Heart filled={!!likes.pressed} />
              </span>
              <span aria-hidden="true">{likes.count}</span>
            </button>
          )}
          {replies && (
            <button
              type="button"
              className={s.act}
              aria-label={`Replies, ${replies.count}`}
              aria-expanded={replies.expanded === undefined ? undefined : !!replies.expanded}
              aria-controls={replies.expanded ? replies.controls : undefined}
              onClick={replies.onClick}
            >
              <Bubble />
              <span aria-hidden="true">{replies.count}</span>
            </button>
          )}
        </div>
      )}

      {children && <div className={s.thread}>{children}</div>}
    </article>
  )
}

/**
 * FeedReplies: the reply thread opened inline under a FeedCard on desktop
 * (DD5): each reply, a reply field with its button, and the one privacy
 * sentence ("Replies are public, like the check-in.").
 *
 * Props
 *   id            put it on the thread so the card's replies button can
 *                 point at it (aria-controls)
 *   replies       [{ id, name, initials?, text }]
 *   value, onChange(string), onSend(value)
 *   replyTo       "Mira": the field's placeholder and name ("Reply to Mira")
 *   sendLabel     ("Reply"); note: the privacy line under the field
 */
export function FeedReplies({
  id,
  replies = [],
  value = '',
  onChange,
  onSend,
  replyTo,
  sendLabel = 'Reply',
  note = 'Replies are public, like the check-in.',
}) {
  const fid = useId()
  const fieldName = replyTo ? `Reply to ${replyTo}` : 'Reply'
  return (
    <div id={id} className={s.replies}>
      {replies.length > 0 && (
        <ul role="list" className={s.replyList}>
          {replies.map((r) => (
            <li key={r.id ?? r.text} className={s.reply}>
              <Avatar name={r.name} initials={r.initials} size={32} />
              <p className={s.replyText}>
                <strong className={s.replyName}>{r.name}</strong> {r.text}
              </p>
            </li>
          ))}
        </ul>
      )}
      <form
        className={s.compose}
        onSubmit={(e) => {
          e.preventDefault()
          if (String(value).trim()) onSend?.(value)
        }}
      >
        <label htmlFor={`${fid}-r`} className="sr">
          {fieldName}
        </label>
        <input
          id={`${fid}-r`}
          className={s.field}
          type="text"
          value={value}
          placeholder={fieldName}
          aria-describedby={note ? `${fid}-note` : undefined}
          onChange={(e) => onChange?.(e.target.value)}
        />
        <button type="submit" className={s.send} disabled={!String(value).trim()}>
          {sendLabel}
        </button>
      </form>
      {note && (
        <span id={`${fid}-note`} className={s.replyNote}>
          {note}
        </span>
      )}
    </div>
  )
}
