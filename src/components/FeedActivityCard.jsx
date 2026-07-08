import { useState } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { Heart, MessageCircle } from 'lucide-react'
import TrackerGlyph from './TrackerGlyph.jsx'
import FollowButton from './FollowButton.jsx'
import LevelBadge from './LevelBadge.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import EntryImages from './EntryImages.jsx'
import WeekSegments from './instruments/WeekSegments.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, likeSubject, unlikeSubject, isFollowing } from '../state/trackerStore.js'
import { openActivity, openUserProfile } from '../state/uiStore.js'
import { canEngage } from '../utils/engagement.js'
import { substrateStyle } from '../constants/kinds.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, relativeTime } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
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
// for other Number inputs; List/Dataset/Project entries have no chip. Still used
// by ActivityDetailSheet — the feed card itself renders .activity-reading now.
export function ActivityValue({ item }) {
  // Time sessions read as a duration chip (+ the category, when filed under one).
  if (item.substrate === 'time') {
    return (
      <span className="row" style={{ gap: 6 }}>
        {item.choice && <span className="chip">{item.choice}</span>}
        <span className="feed-val">{formatDuration(item.value)}</span>
      </span>
    )
  }
  if (item.substrate !== 'number') return null
  if (item.inputMethod === 'toggle') {
    return item.value >= 1 ? <span className="feed-val success">Kept</span> : <span className="feed-val miss">Missed</span>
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
  if (item.substrate === 'time') return 'Tracked'
  if (item.substrate === 'number' && item.inputMethod === 'toggle') return item.value >= 1 ? 'Kept' : 'Missed'
  return 'Logged'
}

// The card's numeric reading, split for typography: { num, unit } for value
// inputs, { word, cls } for a toggle's Done/Missed (semantic colors keep their
// fixed meanings — rule 3). Null-safe: a missing value reads as 0, never NaN.
function numericReading(item) {
  if (item.inputMethod === 'toggle') {
    return item.value >= 1 ? { word: 'Kept', cls: ' success' } : { word: 'Missed', cls: ' miss' }
  }
  const num = formatNum(Math.round(fromStored(item.value || 0, item.scale) * 1000) / 1000)
  return { num, unit: item.unit || '', cls: '' }
}

const clamp01 = (v) => Math.max(0, Math.min(1, Number(v) || 0))

// 7-day kept/missed cells (oldest→today) for the WeekSegments micro-gauge.
// Enrichment may someday attach `weekCells`; until then the only history that
// exists client-side is the viewer's OWN store — entriesByTracker is keyed by
// at-uri (which embeds the DID), so it can only ever match the viewer's own
// trackers. No AppView query is added; returns null when there's nothing to
// draw so the card omits the viz cleanly for other actors / empty history.
function weekCellsFor(item, entriesByTracker) {
  if (Array.isArray(item.weekCells) && item.weekCells.length) return item.weekCells.map(clamp01)
  const list = entriesByTracker?.[item.trackerUri]
  if (!Array.isArray(list) || !list.length) return null
  const kept = new Set()
  for (const e of list) {
    if (e?.value?.date && Number(e.value.value) > 0) kept.add(e.value.date)
  }
  const cells = []
  for (let i = 6; i >= 0; i--) {
    const d = new Date()
    d.setDate(d.getDate() - i)
    cells.push(kept.has(`${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`) ? 1 : 0)
  }
  return cells
}

// One activity card in the global/following feed, meta-first telemetry shape:
// ONE header line (avatar orb · name · chips · a mono "KEPT {TRACKER} ·
// {READING} · {TIME}" run), then the payload (large mono reading or the prose
// quote), then the facts row (like/reply). Liked-state is read from the local
// store (reactive + optimistic); the displayed count adjusts the AppView count
// by the local delta.
export default function FeedActivityCard({ item, hideFollow = false }) {
  const { session } = useAuth()
  const { likes, entriesByTracker } = useTrackers()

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

  // Time sessions get the same big mono reading treatment as numbers — the
  // duration IS the datapoint (verb "Tracked", not Kept/Missed).
  const reading =
    item.substrate === 'number'
      ? numericReading(item)
      : item.substrate === 'time'
        ? { num: formatDuration(item.value), unit: '', cls: '' }
        : null
  const readingLabel = reading ? reading.word || `${reading.num}${reading.unit ? ` ${reading.unit}` : ''}` : null
  // The mono meta run — CSS uppercases it into the instrument voice. The verb
  // must match the reading: a recorded miss (toggle 0) is "Missed", never
  // "KEPT X · MISSED".
  const missed = reading?.word === 'Missed'
  const verb = missed ? 'Missed' : item.substrate === 'time' ? 'Tracked' : 'Kept'
  const cells = reading ? weekCellsFor(item, entriesByTracker) : null

  const [burst, setBurst] = useState(false)
  const open = () => openActivity(item.uri, item)
  const openProfile = () =>
    openUserProfile(item.actorDid, { handle: item.actorHandle, displayName: item.actorName, avatar: item.actorAvatar })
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
        {/* The actor cluster opens their profile; stopPropagation keeps the
            card's own click (the activity thread) from firing too. The handle
            no longer has its own line — it rides the aria-label/title. */}
        <div
          className="activity-actor-hit activity-actor activity-actor-line"
          onClick={(e) => {
            e.stopPropagation()
            openProfile()
          }}
          onKeyDown={(e) =>
            e.target === e.currentTarget &&
            (e.key === 'Enter' || e.key === ' ') &&
            (e.preventDefault(), e.stopPropagation(), openProfile())
          }
          role="button"
          tabIndex={0}
          aria-label={`View ${item.actorName || handle}'s profile${item.actorName && item.actorHandle ? ` (${handle})` : ''}`}
          title={item.actorName && item.actorHandle ? handle : undefined}
        >
          <Avatar src={item.actorAvatar} name={item.actorName || item.actorHandle} size={22} />
          <span className="truncate">{item.actorName || handle}</span>
          {authorLevel != null && <LevelBadge level={authorLevel} flair={authorFlair} />}
          <SupporterBadge show={!!item.actorSupporter} />
        </div>
        {/* Split into pieces so ONLY the tracker name (.truncate) shrinks — the
            reading and the timestamp (the card's only copy of when it happened)
            are flex:none siblings, protected from the ellipsis. */}
        <div className="activity-meta activity-meta-run">
          <TrackerGlyph icon={item.icon} substrate={item.substrate} size={12} />
          {reading && <span>{verb}</span>}
          <span className="truncate">{item.name}</span>
          {reading && !missed && <span>· {readingLabel}</span>}
          <span>· {relativeTime(item.createdAt)}</span>
        </div>
        {!isMine && !hideFollow && <FollowButton did={item.actorDid} />}
      </div>

      {reading ? (
        <div className="activity-payload">
          <div className={`activity-reading${reading.cls}`}>
            {reading.word || (
              <>
                {reading.num}
                {reading.unit && <span className="activity-reading-unit">{reading.unit}</span>}
              </>
            )}
          </div>
          {item.substrate === 'time' && item.choice && (
            <div className="row">
              <span className="chip">{item.choice}</span>
            </div>
          )}
          {item.note && <div className="activity-note">{item.note}</div>}
          {cells && <WeekSegments cells={cells} />}
        </div>
      ) : (
        <div className="activity-payload">
          <div className="activity-note activity-note-text activity-quote">{subLabel(item)}</div>
          <EntryImages did={item.actorDid} images={item.images} size={72} />
        </div>
      )}

      <div className="activity-actions">
        {canLike && (
          <button className={`act-btn${likedLocal ? ' liked' : ''}`} onClick={toggleLike} aria-label={likedLocal ? 'Unlike' : 'Like'}>
            <span className="act-heart-wrap">
              <motion.span
                key={likedLocal ? 'on' : 'off'}
                style={{ display: 'inline-flex' }}
                initial={{ scale: 0.8, filter: 'blur(2px)' }}
                animate={{ scale: 1, filter: 'blur(0px)' }}
                transition={{ duration: 0.24, ease: [0.22, 1, 0.36, 1] }}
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
