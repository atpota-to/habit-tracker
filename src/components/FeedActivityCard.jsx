import { Heart, MessageCircle } from 'lucide-react'
import Row from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import DayDots from './grain/DayDots.jsx'
import { Ident } from './grain/Avatar.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import FollowButton from './FollowButton.jsx'
import LevelBadge from './LevelBadge.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import EntryImages from './EntryImages.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, likeSubject, unlikeSubject, isFollowing } from '../state/trackerStore.js'
import { openActivity, openUserProfile } from '../state/uiStore.js'
import { canEngage, engagementBlockedReason } from '../utils/engagement.js'
import { fromStored } from '../utils/scale.js'
import { formatReading, relativeTime } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import { levelingFromXp, BADGES_BY_ID } from '../utils/leveling.js'
import { FEED_SUBJECT_COLLECTION } from '../services/feedService.js'

// The square Grain avatar, re-exported under its historical name so the other
// social surfaces (profile, leaderboard, blocked accounts) keep their import.
export { default as Avatar } from './grain/Avatar.jsx'

// List + Dataset entries carry text/rows as their payload — no reading, and
// their words are the point, so they read at body size on their own line.
export const isTextPayload = (item) => item.substrate === 'list' || item.substrate === 'dataset'

// The reading for an entry: a duration (+ its category) for a time session, a
// Kept/Missed word for a toggle, a formatted number + unit otherwise. List /
// dataset / project entries have none. Still used by ActivityDetailSheet.
export function ActivityValue({ item }) {
  if (item.substrate === 'time') {
    return (
      <span className="g-v g-nowrap">
        {item.choice ? `${item.choice} · ` : ''}
        {formatDuration(item.value)}
      </span>
    )
  }
  if (item.substrate !== 'number') return null
  if (item.inputMethod === 'toggle') {
    return item.value >= 1 ? <span className="g-v">Kept</span> : <span className="g-v g-v--q">Missed</span>
  }
  return <span className="g-v g-nowrap">{formatReading(Math.round(fromStored(item.value || 0, item.scale) * 1000) / 1000, item.unit)}</span>
}

// The one-line description of what happened — the words for a text entry, the
// note or status for everything else.
export function subLabel(item) {
  if (isTextPayload(item)) {
    if (item.choice) return item.choice
    return (
      [item.title, item.note].filter(Boolean).join(' — ') ||
      (item.substrate === 'dataset' ? 'Added a row' : 'Wrote an entry')
    )
  }
  if (item.note) return item.note
  if (item.substrate === 'time') return 'Tracked'
  if (item.substrate === 'number' && item.inputMethod === 'toggle') return item.value >= 1 ? 'Kept' : 'Missed'
  return 'Logged'
}

// The row's reading, split so a toggle's word can read quiet when it's a miss.
function numericReading(item) {
  if (item.inputMethod === 'toggle') {
    return item.value >= 1 ? { text: 'Kept' } : { text: 'Missed', missed: true }
  }
  const real = Math.round(fromStored(item.value || 0, item.scale) * 1000) / 1000
  return { text: formatReading(real, item.unit) }
}

const isoDay = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`

// 7 day cells (oldest→today) for the DayDots micro-gauge. Enrichment may some
// day attach `weekCells`; until then the only history that exists client-side is
// the viewer's OWN store — entriesByTracker is keyed by at-uri (which embeds the
// DID), so it can only ever match the viewer's own trackers. No AppView query is
// added; returns null when there's nothing to draw so the row omits the gauge
// cleanly for other actors / empty history.
function weekDaysFor(item, entriesByTracker) {
  const dates = []
  for (let i = 6; i >= 0; i--) {
    const d = new Date()
    d.setDate(d.getDate() - i)
    dates.push(isoDay(d))
  }
  if (Array.isArray(item.weekCells) && item.weekCells.length) {
    const cells = item.weekCells.slice(-7)
    return cells.map((c, i) => ({
      date: dates[dates.length - cells.length + i],
      state: Number(c) >= 1 ? 'kept' : Number(c) > 0 ? 'partial' : 'missed',
    }))
  }
  const list = entriesByTracker?.[item.trackerUri]
  if (!Array.isArray(list) || !list.length) return null
  const kept = new Set()
  for (const e of list) {
    if (e?.value?.date && Number(e.value.value) > 0) kept.add(e.value.date)
  }
  return dates.map((date) => ({ date, state: kept.has(date) ? 'kept' : 'missed' }))
}

// One activity in the global / following feed. GRAIN: not a card — hairline-
// bounded lines that end in the separator every other item shares.
//   1. the actor (avatar · name · level · supporter · Follow) — SUPPRESSED when
//      the item above it is by the same person (`showActor={false}`)
//   2. the payload: a 2u row carrying "Water … 1.25 L", or, for a list /
//      dataset entry, the words themselves at body size on their own line
//   3. a quiet meta line: like · reply · when
// Liked-state is read from the local store (reactive + optimistic); the shown
// count adjusts the AppView count by the local delta.
export default function FeedActivityCard({ item, hideFollow = false, showActor = true }) {
  const { session } = useAuth()
  const { likes, entriesByTracker } = useTrackers()

  const likedLocal = likes.some((l) => l.value?.subject === item.uri)
  const delta = (likedLocal ? 1 : 0) - (item.likedByMe ? 1 : 0)
  const likeCount = Math.max(0, (item.likeCount || 0) + delta)
  const isMine = item.actorDid === session?.did
  const handle = item.actorHandle ? `@${item.actorHandle}` : 'someone'
  // Engagement gate: hide the inline like when the viewer isn't allowed. The
  // row can only cheaply know the viewer→owner edge (local follow store); the
  // owner→viewer edge is unknown here, so following/mutuals gates fall back to
  // deny — the activity thread does the authoritative check with a graph fetch.
  const mode = item.engagement || 'everyone'
  const canLike =
    isMine ||
    canEngage({
      ownerDid: item.actorDid,
      viewerDid: session?.did,
      mode,
      rel: { viewerFollowsOwner: isFollowing(item.actorDid), ownerFollowsViewer: null },
    })
  const authorLevel = item.actorXp != null ? levelingFromXp(item.actorXp).level : null
  const authorFlair = item.actorFlair ? BADGES_BY_ID[item.actorFlair]?.icon : undefined

  const text = isTextPayload(item)
  // Time sessions read as a duration — the duration IS the datapoint (verb
  // "Tracked", not Kept/Missed).
  const reading =
    item.substrate === 'number'
      ? numericReading(item)
      : item.substrate === 'time'
        ? { text: formatDuration(item.value) }
        : null
  const missed = !!reading?.missed
  // THE READING IS THE VERB. The label used to be prefixed "Kept · " / "Missed ·
  // " / "Tracked · ", which printed the same word twice in one row for every
  // toggle ("Kept · Morning pages" on the left, "Kept" on the right) and added
  // nothing to a duration or a measurement. The left is what was tracked, the
  // right is what happened to it.
  const detail = [item.choice, item.note].filter(Boolean).join(' · ')
  const week = reading ? weekDaysFor(item, entriesByTracker) : null

  const open = () => openActivity(item.uri, item)
  const openProfile = () =>
    openUserProfile(item.actorDid, { handle: item.actorHandle, displayName: item.actorName, avatar: item.actorAvatar })
  const toggleLike = (e) => {
    e.stopPropagation()
    if (likedLocal) unlikeSubject(item.uri)
    else likeSubject({ subjectUri: item.uri, subjectDid: item.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }
  const onWordsKey = (e) =>
    e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), open())

  return (
    <article className="g-fade">
      {/* 1 — the actor. Suppressed for a run by one person: three consecutive
          logs by the same account redrew their avatar, name, level, supporter
          mark and Follow button three times, 56px each, for no new information.
          An item costs 168px with the actor row and 112px without it. */}
      {showActor && (
        <div className="g-u2 g-u--bare">
          <div className="g-row g-row--pe">
            <Ident
              className="g-grow"
              src={item.actorAvatar}
              name={item.actorName || handle}
              handle={item.actorName && item.actorHandle ? handle : null}
              size={28}
              onPress={openProfile}
              aria-label={`View ${item.actorName || handle}'s profile`}
              badge={
                <span className="g-inline g-nowrap">
                  {authorLevel != null && <LevelBadge level={authorLevel} flair={authorFlair} />}
                  <SupporterBadge show={!!item.actorSupporter} />
                </span>
              }
            />
            {!isMine && !hideFollow && <FollowButton did={item.actorDid} />}
          </div>
        </div>
      )}

      {/* 2 — the payload */}
      {reading ? (
        <Row units={2} bare onPress={open} aria-label={`Open ${item.name} activity`}>
          <span className="g-row-icon">
            <TrackerGlyph icon={item.icon} substrate={item.substrate} size={15} />
          </span>
          <span className="g-k g-k--stack g-grow g-trunc">
            <b className="g-trunc">{item.name}</b>
            {detail && <span className="g-sub g-trunc">{detail}</span>}
          </span>
          {week && <DayDots days={week} ariaLabel="Last seven days" />}
          <span className={missed ? 'g-v g-v--q' : 'g-v'}>{reading.text}</span>
        </Row>
      ) : (
        <>
          <div className="g-u g-u--bare">
            <div className="g-row">
              <span className="g-row-icon">
                <TrackerGlyph icon={item.icon} substrate={item.substrate} size={13} />
              </span>
              <span className="g-k g-grow g-trunc">
                {item.name}
                {text && item.choice ? ` · ${item.choice}` : ''}
              </span>
            </div>
          </div>
          <div
            className="g-u--press"
            role="button"
            tabIndex={0}
            onClick={open}
            onKeyDown={onWordsKey}
            aria-label={`Open ${item.name} activity`}
            style={{ paddingBottom: 'var(--sp-4)' }}
          >
            <p>{subLabel(item)}</p>
            {item.images?.length > 0 && (
              <div className="g-mt-3">
                <EntryImages did={item.actorDid} images={item.images} size={72} />
              </div>
            )}
          </div>
        </>
      )}

      {/* 3 — the quiet meta line; its hairline separates this item from the next */}
      <div className="g-u2">
        <div className="g-row g-row--pe">
          <span className="g-inline">
            {canLike ? (
              <Btn
                size="sm"
                variant="quiet"
                onClick={toggleLike}
                ariaLabel={likedLocal ? 'Unlike' : 'Like'}
                aria-pressed={likedLocal}
                icon={<Heart size={15} fill={likedLocal ? 'currentColor' : 'none'} />}
              >
                {likeCount > 0 ? likeCount : ''}
              </Btn>
            ) : (
              <span className="g-k g-trunc">{engagementBlockedReason(mode) || 'Responses are limited here.'}</span>
            )}
            <Btn
              size="sm"
              variant="quiet"
              onClick={(e) => {
                e.stopPropagation()
                open()
              }}
              ariaLabel={canLike ? 'Reply' : 'View thread'}
              icon={<MessageCircle size={15} />}
            >
              {item.commentCount > 0 ? item.commentCount : ''}
            </Btn>
          </span>
          <span className="g-k g-nowrap">{relativeTime(item.createdAt)}</span>
        </div>
      </div>
    </article>
  )
}
