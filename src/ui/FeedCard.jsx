import { isValidElement, useId, useRef } from 'react'
import Avatar from './Avatar.jsx'
import Chip from './Chip.jsx'
import LinkOrButton from './LinkOrButton.jsx'
import { Icons } from './icons.jsx'
import { labelAttr } from './labels.js'
import s from './FeedCard.module.css'

/**
 * FeedCard: a friend's check-in in the feed (spec 5, D11, DD5). A neutral
 * avatar, the name (a link to their profile), "Evening check-in · 8:12 PM",
 * what they logged as chips on each tracker's tint (only what was logged,
 * only what is public), each note attached to its tracker ("On Run"), and
 * like and reply counts. No scores on people: never "3 of 4".
 *
 * Props
 *   name, initials?, avatarSrc?   the person (the avatar is decorative)
 *   badge             a node after the name, inside the heading (the
 *                     supporter badge); it is not part of the link
 *   nameHref / linkAs / onName    open their profile: with nameHref a link,
 *                     with only onName a button. The target covers the
 *                     avatar and the name (at least 44px tall), and so
 *                     does the ring (round the name alone it cut into the
 *                     meta line).
 *   meta              "Evening check-in · 8:12 PM"
 *   items             [{ id, text: "Run 8.4 km", color: "brick", onClick? }].
 *                     With onClick a chip is a button that opens a sheet (what
 *                     was logged): the same 32px chip, drawn in a 44px target
 *   notes             [{ id, tracker: "Run", color, text, opens? }]; notePrefix
 *                     ("On"); a note reads "On Run Canal loop, finally dry."
 *                     `opens`, the id of the item it says more of: a press on
 *                     the words is a press on that chip. The chip is the
 *                     control, for a keyboard and a screen reader; this is
 *                     only a bigger place to hit, and a drag still selects
 *   likes             { count, pressed, onToggle }: aria-pressed, named
 *                     "Like, 3 likes"
 *   replies           { count, onClick, href?, expanded?, controls? }:
 *                     named "Replies, 1"; expanded/controls when the thread
 *                     opens inline (desktop); with href a link to the
 *                     thread's page (through linkAs, as the name), so it
 *                     can be opened in a new tab (onClick still runs)
 *                     A count of null (or left out) prints no figure, for a
 *                     count the app can't know yet: named "Like", "Replies".
 *                     Either as { count, readOnly: true }: the figure alone,
 *                     not a button, for someone who can't respond (signed
 *                     out, a public page: P6.19): the outline heart or the
 *                     bubble and the count, read "4 likes", "2 replies";
 *                     nothing at all while the count is null.
 *   more              a node for the head's right end, normally a <Menu>
 *                     (which owns its button and popup):
 *                     more={<Menu label="More: mute or report" items={…} />}.
 *                     Or { label, onClick } for a plain button that opens
 *                     something else (a sheet): it does not claim a popup.
 *   media             a node after the notes and before the actions (a
 *                     public route's drawing: screens/shared/RouteFigure);
 *                     left out, the card is as before. mediaOpens: as a
 *                     note's `opens`
 *   children          the inline reply thread (FeedReplies), under a rule
 *                     (none when it renders nothing)
 *   layout            "phone" (an outlined card) or "desktop" (a surface)
 *   headingLevel      the name is a heading (3 by default) so the feed can
 *                     be skimmed by heading
 */
export default function FeedCard({
  name,
  badge,
  initials,
  avatarSrc,
  nameHref,
  linkAs: LinkAs,
  onName,
  meta,
  items = [],
  notes = [],
  notePrefix = 'On',
  media,
  mediaOpens,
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
  const opens = nameHref !== undefined || typeof onName === 'function'
  const nameEl = opens ? (
    <LinkOrButton className={s.nameLink} href={nameHref} linkAs={LinkAs} onClick={onName}>
      {name}
    </LinkOrButton>
  ) : (
    name
  )
  const likeEl = likes && (!likes.readOnly || likes.count != null) ? <FeedLike {...likes} /> : null
  let replyEl = null
  if (replies?.readOnly) {
    if (replies.count != null) replyEl = <Figure kind="replies" count={replies.count} one="reply" many="replies" icon={<Icons.bubble size={18} />} />
  } else if (replies) {
    // A link goes somewhere else, so it claims no inline thread.
    const link = replies.href !== undefined
    replyEl = (
      <LinkOrButton
        className={s.act}
        href={replies.href}
        linkAs={LinkAs}
        aria-label={replies.count == null ? 'Replies' : `Replies, ${replies.count}`}
        aria-expanded={link || replies.expanded === undefined ? undefined : !!replies.expanded}
        aria-controls={!link && replies.expanded ? replies.controls : undefined}
        onClick={replies.onClick}
      >
        <Icons.bubble size={18} />
        {replies.count != null && <span aria-hidden="true">{replies.count}</span>}
      </LinkOrButton>
    )
  }
  // A press on a note or the drawing is a press on its tracker's chip: focus
  // goes there first, so the sheet it opens hands it back to the chip.
  const chips = useRef(new Map())
  const opensItem = (itemId) => {
    const it = itemId === undefined ? null : items.find((i) => i.id === itemId && i.onClick)
    if (!it) return {}
    return {
      'data-opens': true,
      onClick: (e) => {
        if (window.getSelection?.()?.isCollapsed === false) return
        chips.current.get(itemId)?.focus({ preventScroll: true })
        it.onClick(e)
      },
    }
  }
  let moreEl = null
  if (isValidElement(more)) moreEl = <span className={s.moreSlot}>{more}</span>
  else if (more)
    moreEl = (
      <button type="button" className={s.more} aria-label={more.label || 'More'} onClick={more.onClick}>
        <Icons.dots size={20} />
      </button>
    )

  return (
    <article className={[s.card, className].filter(Boolean).join(' ')} data-layout={layout} aria-labelledby={`${id}-n`}>
      <div className={s.head}>
        <div className={s.person} data-opens={opens || undefined}>
          <Avatar name={name} initials={initials} src={avatarSrc} size={desk ? 44 : 40} />
          <div className={s.who}>
            <H id={`${id}-n`} className={s.name}>
              {nameEl}
              {badge}
            </H>
            {meta && <span className={s.meta}>{meta}</span>}
          </div>
        </div>
        {moreEl}
      </div>

      {items.length > 0 && (
        <ul role="list" className={s.items} data-opens={items.some((i) => i.onClick) || undefined} aria-label="Logged">
          {items.map((it) =>
            it.onClick ? (
              <li key={it.id ?? it.text}>
                <button
                  ref={(el) => (el ? chips.current.set(it.id, el) : chips.current.delete(it.id))}
                  type="button"
                  className={s.item}
                  aria-haspopup="dialog"
                  onClick={it.onClick}
                >
                  <Chip color={it.color} className={s.itemChip}>
                    {it.text}
                  </Chip>
                </button>
              </li>
            ) : (
              <Chip key={it.id ?? it.text} as="li" color={it.color}>
                {it.text}
              </Chip>
            ),
          )}
        </ul>
      )}

      {notes.map((n) => (
        <p key={n.id ?? n.text} className={s.note} data-label={labelAttr(n.color, 'FeedCard note')} {...opensItem(n.opens)}>
          {/* A real space ends the prefix: read "On Run Canal loop", not "On RunCanal loop". */}
          <span className={s.on}>
            {notePrefix} {n.tracker}{' '}
          </span>
          {n.text}
        </p>
      ))}

      {media && (
        <div className={s.media} {...opensItem(mediaOpens)}>
          {media}
        </div>
      )}

      {(likeEl || replyEl) && (
        <div className={s.actions}>
          {likeEl}
          {replyEl}
        </div>
      )}

      {children && <div className={s.thread}>{children}</div>}
    </article>
  )
}

/**
 * FeedLike: the like button under a FeedCard, or beside the replies in the
 * sheet one of its chips opens. The card's `likes`: { count, pressed,
 * onToggle }, or { count, readOnly: true } for the figure alone.
 */
export function FeedLike({ count, pressed = false, onToggle, readOnly = false }) {
  if (readOnly) return count == null ? null : <Figure kind="like" count={count} one="like" many="likes" icon={<Icons.heart />} />
  return (
    <button type="button" className={s.act} data-kind="like" aria-pressed={!!pressed} aria-label={count == null ? 'Like' : `Like, ${count} ${count === 1 ? 'like' : 'likes'}`} onClick={onToggle}>
      <span className={s.heart} data-label="brick">
        <Icons.heart filled={!!pressed} />
      </span>
      {count != null && <span aria-hidden="true">{count}</span>}
    </button>
  )
}

/** A read-only like or reply figure: the icon and the count, read "4 likes". */
function Figure({ kind, count, one, many, icon }) {
  return (
    <span className={s.figure} data-kind={kind}>
      <span className={s.figIcon}>{icon}</span>
      <span aria-hidden="true">{count}</span>
      <span className="sr">{`${count} ${count === 1 ? one : many}`}</span>
    </span>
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
 *   replies       [{ id, name, initials?, avatarSrc?, text, badge? }]
 *                 (avatarSrc: their picture; badge: a node after the name,
 *                 the supporter badge)
 *   value, onChange(string), onSend(value)
 *   replyTo       "Mira": the field's placeholder and name ("Reply to Mira")
 *   fieldLabel    the field's placeholder and name outright, when it isn't a
 *                 reply ("Add a note"); wins over replyTo
 *   sendLabel     ("Reply"); note: the privacy line under the field
 *   readOnly      the replies alone, no field and no line (a thread you
 *                 can't add to says why itself)
 *
 * A reply may carry `more`: a node at its end, normally a
 * `<Menu label="More: report or block Sam" … />` (report or block that
 * reply's author), which owns its button and popup.
 */
export function FeedReplies({
  id,
  replies = [],
  value = '',
  onChange,
  onSend,
  replyTo,
  fieldLabel,
  sendLabel = 'Reply',
  note = 'Replies are public, like the check-in.',
  readOnly = false,
}) {
  const fid = useId()
  const fieldName = fieldLabel || (replyTo ? `Reply to ${replyTo}` : 'Reply')
  const list = replies.length > 0 && (
    <ul role="list" className={s.replyList}>
      {replies.map((r) => (
        <li key={r.id ?? r.text} className={s.reply}>
          <Avatar name={r.name} initials={r.initials} src={r.avatarSrc} size={32} />
          <p className={s.replyText}>
            <strong className={s.replyName}>{r.name}</strong>
            {r.badge} {r.text}
          </p>
          {r.more && <div className={s.replyMore}>{r.more}</div>}
        </li>
      ))}
    </ul>
  )
  if (readOnly) {
    return (
      <div id={id} className={s.replies}>
        {list}
      </div>
    )
  }
  return (
    <div id={id} className={s.replies}>
      {list}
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
        <button type="submit" className={s.send} aria-disabled={!String(value).trim() || undefined}>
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
