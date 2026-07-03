import { useState } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { Heart, MessageCircle } from 'lucide-react'
import TrackerGlyph from './TrackerGlyph.jsx'
import FollowButton from './FollowButton.jsx'
import LevelBadge from './LevelBadge.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import EntryImages from './EntryImages.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, likeSubject, unlikeSubject, isFollowing } from '../state/trackerStore.js'
import { openActivity, openUserProfile } from '../state/uiStore.js'
import { canEngage } from '../utils/engagement.js'
import { substrateStyle } from '../constants/kinds.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, relativeTime } from '../utils/format.js'
import { levelingFromXp, BADGES_BY_ID } from '../utils/leveling.js'
import { FEED_SUBJECT_COLLECTION } from '../services/feedService.js'

// Initial-fallback avatar (mirrors ProfileView's fallback) so we never block the
// feed on a per-row image; real avatars come from a batched getProfiles call.
export function Avatar({ src, name, size = 34 }) {
  if (src) return <img className="feed-avatar" src={src} alt="" style={{ width: size, height: size }} />
  return (
    <div className="feed-avatar center" style={{ width: size, height: size }}>
      {(name || '?')[0]?.toUpperCase()}
    </div>
  )
}

// List + Dataset entries carry text/rows as their payload — no value chip, and
// their note renders as body text (like the old logbook branch).
export const isTextPayload = (item) => item.substrate === 'list' || item.substrate === 'dataset'

// The value chip: Done/Missed for a Number/toggle entry, formatted number + unit
// for other Number inputs; List/Dataset/Project entries have no chip.
export function ActivityValue({ item }) {
  if (item.substrate !== 'number') return null
  if (item.inputMethod === 'toggle') {
    return item.value >= 1 ? <span className="feed-val success">Done</span> : <span className="feed-val miss">Missed</span>
  }
  const n = formatNum(Math.round(fromStored(item.value || 0, item.scale) * 1000) / 1000)
  return (
    <span className="feed-val">
      {n}
      {item.unit ? ` ${item.unit}` : ''}
    </span>
  )
}

export function subLabel(item) {
  if (isTextPayload(item)) {
    if (item.choice) return item.choice
    return [item.title, item.note].filter(Boolean).join(' — ') || (item.substrate === 'dataset' ? 'Added a row' : 'Wrote an entry')
  }
  if (item.note) return item.note
  if (item.substrate === 'number' && item.inputMethod === 'toggle') return item.value >= 1 ? 'Marked done' : 'Marked missed'
  return 'Logged'
}

// One activity row in the global/following feed: who + what they logged, with
// like and reply actions. Liked-state is read from the local store (reactive +
// optimistic); the displayed count adjusts the AppView count by the local delta.
export default function FeedActivityCard({ item }) {
  const { session } = useAuth()
  const { likes } = useTrackers()

  const likedLocal = likes.some((l) => l.value?.subject === item.uri)
  const delta = (likedLocal ? 1 : 0) - (item.likedByMe ? 1 : 0)
  const likeCount = Math.max(0, (item.likeCount || 0) + delta)
  const isMine = item.actorDid === session?.did
  const handle = item.actorHandle ? `@${item.actorHandle}` : 'someone'
  // Engagement gate: hide the inline like when the viewer isn't allowed. The
  // card can only cheaply know the viewer→owner edge (local follow store); the
  // owner→viewer edge is unknown here, so following/mutuals gates fall back to
  // deny — the activity thread does the authoritative check with a graph fetch.
  const canLike =
    isMine ||
    canEngage({
      ownerDid: item.actorDid,
      viewerDid: session?.did,
      mode: item.engagement || 'everyone',
      rel: { viewerFollowsOwner: isFollowing(item.actorDid), ownerFollowsViewer: null },
    })
  const authorLevel = item.actorXp != null ? levelingFromXp(item.actorXp).level : null
  const authorFlair = item.actorFlair ? BADGES_BY_ID[item.actorFlair]?.icon : undefined

  const [burst, setBurst] = useState(false)
  const open = () => openActivity(item.uri, item)
  const toggleLike = (e) => {
    e.stopPropagation()
    if (likedLocal) unlikeSubject(item.uri)
    else {
      likeSubject({ subjectUri: item.uri, subjectDid: item.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })
      setBurst(true)
      setTimeout(() => setBurst(false), 650)
    }
  }

  return (
    <div
      className="activity-card"
      style={substrateStyle(item.substrate)}
      onClick={open}
      // Only when the card ITSELF is focused — bubbled keydown from the
      // like/reply/follow buttons must keep their native activation.
      onKeyDown={(e) => e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), open())}
      role="button"
      tabIndex={0}
    >
      <div className="activity-head">
        {/* The actor block opens their profile; stopPropagation keeps the card's
            own click (the activity thread) from firing too. */}
        <div
          className="row activity-actor-hit"
          style={{ gap: 10, minWidth: 0, flex: 1 }}
          onClick={(e) => {
            e.stopPropagation()
            openUserProfile(item.actorDid, { handle: item.actorHandle, displayName: item.actorName, avatar: item.actorAvatar })
          }}
          onKeyDown={(e) =>
            e.target === e.currentTarget &&
            (e.key === 'Enter' || e.key === ' ') &&
            (e.preventDefault(), e.stopPropagation(), openUserProfile(item.actorDid, { handle: item.actorHandle, displayName: item.actorName, avatar: item.actorAvatar }))
          }
          role="button"
          tabIndex={0}
          aria-label={`View ${item.actorName || handle}'s profile`}
        >
          <Avatar src={item.actorAvatar} name={item.actorName || item.actorHandle} />
          <div className="grow" style={{ minWidth: 0 }}>
            <div className="activity-actor row" style={{ gap: 5 }}>
              <span className="truncate">{item.actorName || handle}</span>
              {authorLevel != null && <LevelBadge level={authorLevel} flair={authorFlair} />}
              <SupporterBadge show={!!item.actorSupporter} />
            </div>
            <div className="activity-meta">
              {item.actorName && item.actorHandle ? `${handle} · ` : ''}
              {relativeTime(item.createdAt)}
            </div>
          </div>
        </div>
        {!isMine && <FollowButton did={item.actorDid} />}
      </div>

      <div className="activity-body">
        <div className="activity-glyph">
          <TrackerGlyph icon={item.icon} substrate={item.substrate} size={18} />
        </div>
        <div className="grow" style={{ minWidth: 0 }}>
          <div className="activity-title">{item.name}</div>
          <div className={`activity-note${isTextPayload(item) ? ' activity-note-text' : ''}`}>{subLabel(item)}</div>
          {isTextPayload(item) && <EntryImages did={item.actorDid} images={item.images} size={72} />}
        </div>
        <ActivityValue item={item} />
      </div>

      <div className="activity-actions">
        {canLike && (
          <button className={`act-btn${likedLocal ? ' liked' : ''}`} onClick={toggleLike} aria-label={likedLocal ? 'Unlike' : 'Like'}>
            <span className="act-heart-wrap">
              <motion.span
                key={likedLocal ? 'on' : 'off'}
                style={{ display: 'inline-flex' }}
                initial={{ scale: 0.6 }}
                animate={{ scale: 1 }}
                transition={{ type: 'spring', stiffness: 600, damping: 15 }}
              >
                <Heart size={15} fill={likedLocal ? 'currentColor' : 'none'} />
              </motion.span>
              <AnimatePresence>
                {burst && (
                  <motion.span
                    className="act-heart-burst"
                    initial={{ scale: 0.4, opacity: 0.9 }}
                    animate={{ scale: 2.1, opacity: 0 }}
                    exit={{ opacity: 0 }}
                    transition={{ duration: 0.6, ease: 'easeOut' }}
                  >
                    <Heart size={15} fill="currentColor" />
                  </motion.span>
                )}
              </AnimatePresence>
            </span>
            {likeCount > 0 && <span>{likeCount}</span>}
          </button>
        )}
        <button className="act-btn" onClick={(e) => { e.stopPropagation(); open() }} aria-label={canLike ? 'Reply' : 'View thread'}>
          <MessageCircle size={15} />
          {item.commentCount > 0 && <span>{item.commentCount}</span>}
        </button>
      </div>
    </div>
  )
}
