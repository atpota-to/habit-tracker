// One person's check-in in the feed (spec §5 FeedCard, D11, DD5): a card
// model from utils/friendsFeed.js drawn with ui/FeedCard.
//
// - The name opens their profile (yours opens You), carrying what the card
//   already knows so the profile's head paints at once.
// - Like toggles at once through the offline-first store (`likeSubject`),
//   its count folding in your fresh tap (`likeCountWithLocal`).
// - Replies: on a phone they open the entry's own page (the thread); on
//   desktop the thread opens inline under the card (FeedThread).
// - Where the owner limits who can respond, the buttons give way to a
//   gentle line saying who can (utils/engagement.js).
// - More (someone else's card): report or block them.
import { Link } from 'react-router-dom'
import { FeedCard, Icons, Menu } from '../../ui'
import { YOU_PATH, activityPath, openActivity, openProfile, profilePath } from '../../app/nav.js'
import { likeSubject, unlikeSubject, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { FEED_SUBJECT_COLLECTION } from '../../services/feedService.js'
import { likeCountWithLocal } from '../../utils/engagement.js'
import { cardWords } from '../../utils/friendsFeed.js'
import { canReport } from '../profile/Moderation.jsx'
import FeedThread from './FeedThread.jsx'
import s from './Friends.module.css'

const modified = (e) => e && (e.defaultPrevented || e.button > 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey)

export function personName(card) {
  return card?.actorName || (card?.actorHandle ? `@${card.actorHandle}` : 'Someone')
}

/**
 * `thread`: how the replies open. 'link' (a phone's feed: the entry's own
 * page), 'toggle' (desktop: inline under the card, `expanded` and
 * `onToggleThread`), or 'open' (the activity page: always open under the
 * card; Replies moves focus to the reply field).
 */
export default function FriendCard({ card, viewerDid, now, layout = 'phone', headingLevel = 2, thread, expanded = false, onToggleThread, threadCount, onThreadCount, mod }) {
  const { likes } = useTrackers()
  const words = cardWords(card, now)
  const lead = card.lead
  const mine = !!viewerDid && card.actorDid === viewerDid
  const name = personName(card)
  const desk = layout === 'desktop'
  const hint = { handle: card.actorHandle || undefined, displayName: card.actorName || undefined, avatar: card.actorAvatar || undefined }
  const nameHref = mine ? YOU_PATH : card.actorDid ? profilePath(card.actorDid) : undefined
  const onName = (e) => {
    if (mine || !card.actorDid || modified(e)) return
    e.preventDefault()
    openProfile(card.actorDid, { hint })
  }

  const { allowed, reason } = card.gate || {}
  const { liked, count } = likeCountWithLocal(lead, likes)
  const toggleLike = () => {
    if (!allowed) {
      pushToast(reason || 'Responses are limited here.', 'info')
      return
    }
    if (liked) unlikeSubject(lead.uri)
    else likeSubject({ subjectUri: lead.uri, subjectDid: card.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }
  const replyCount = Math.max(Number(lead.commentCount) || 0, Number(threadCount) || 0)
  const threadId = `thread-${String(card.id).replace(/[^a-zA-Z0-9_-]/g, '')}`
  const mode = thread || (desk ? 'toggle' : 'link')
  const focusReply = () => document.getElementById(threadId)?.querySelector('input, textarea')?.focus()
  const replies =
    mode === 'open'
      ? { count: replyCount, expanded: true, controls: threadId, onClick: focusReply }
      : mode === 'toggle'
        ? { count: replyCount, expanded, controls: threadId, onClick: () => onToggleThread?.(card.id) }
        : { count: replyCount, onClick: () => openActivity(lead.uri, undefined, { item: lead }) }

  const person = { did: card.actorDid, handle: card.actorHandle, name }
  const more =
    !mine && card.actorDid && mod ? (
      <Menu
        label={`More: report or block ${name}`}
        items={[
          ...(canReport ? [{ label: 'Report this check-in', icon: <Icons.flag size={18} />, onSelect: () => mod.report({ type: 'entry', uri: lead.uri, did: card.actorDid, collection: FEED_SUBJECT_COLLECTION, handle: card.actorHandle, name }) }] : []),
          { label: `Block ${name}`, icon: <Icons.block size={18} />, onSelect: () => mod.block(person) },
        ]}
      />
    ) : undefined

  // A project step or a running clock has no entry to answer; a gated card
  // says who can respond instead of offering buttons that refuse.
  const answerable = !!lead?.uri && lead.type !== 'milestone' && !lead.live
  const gateNote = answerable && !allowed && reason ? <p className={s.gateNote}>{reason}</p> : null

  return (
    <FeedCard
      layout={layout}
      headingLevel={headingLevel}
      name={name}
      avatarSrc={card.actorAvatar || undefined}
      nameHref={nameHref}
      linkAs={Link}
      onName={onName}
      meta={words.meta}
      items={words.chips}
      notes={words.notes}
      likes={answerable && allowed ? { count, pressed: liked, onToggle: toggleLike } : undefined}
      replies={answerable && allowed ? replies : undefined}
      more={more}
    >
      {mode === 'open' ? (
        <FeedThread id={threadId} item={lead} replyTo={mine ? undefined : name.split(' ')[0]} onCount={onThreadCount} />
      ) : (
        gateNote ||
        (mode === 'toggle' && expanded && answerable && allowed ? (
          <FeedThread id={threadId} item={lead} replyTo={mine ? undefined : name.split(' ')[0]} onCount={onThreadCount} />
        ) : null)
      )}
    </FeedCard>
  )
}

/** The permalink a card stands for (its lead entry's thread). */
export const cardPath = (card) => activityPath(card?.lead?.uri)
