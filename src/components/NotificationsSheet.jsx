import { useEffect, useMemo } from 'react'
import Sheet from './mt/Sheet.jsx'
import Empty from './mt/Empty.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import LogDay from './mt/log/LogDay.jsx'
import { useNotifications, refreshNotifications, markAllRead, tsOf } from '../state/notificationStore.js'
import { openChallengeDetail, openDetail, openActivity, openUserProfile } from '../state/uiStore.js'
import { dayKey, dayName, parseDayKey } from '../utils/timeline.js'

const NS_CHALLENGE = 'to.atpota.tracker.challenge'
const NS_ENTRY = 'to.atpota.tracker.entry'

// The type, as the one caps word a notification needs (§J: no bell, no icons
// doing a word's job).
const TYPE_WORD = {
  challenge_invite: 'Invite',
  challenge_join: 'Join',
  follow: 'Follow',
  like: 'Note',
  comment: 'Reply',
  referral: 'Referral',
}

function textFor(n) {
  const who = n.actor_handle ? `@${n.actor_handle}` : 'Someone'
  if (n.type === 'challenge_invite') return `${who} invited you to “${n.record?.name || 'a league'}”`
  if (n.type === 'challenge_join') return `${who} joined your league`
  if (n.type === 'follow') return `${who} followed you`
  if (n.type === 'like') return `${who} noted your mark`
  if (n.type === 'comment') return `${who} replied: ${n.record?.text || ''}`
  if (n.type === 'referral') return `${who} joined through your invite`
  return `${who} sent you a notification`
}

function navigate(n) {
  // A follow or referral points at a person, not a record — open their profile.
  if (n.type === 'follow' || n.type === 'referral') {
    if (n.actor_did) openUserProfile(n.actor_did, { handle: n.actor_handle })
    return
  }
  const uri = n.subject_uri
  if (!uri) return
  if (n.type === 'challenge_invite' || n.type === 'challenge_join' || n.subject_collection === NS_CHALLENGE) {
    openChallengeDetail(uri)
  } else if (n.type === 'like' || n.subject_collection === NS_ENTRY) {
    openActivity(uri)
  } else {
    openDetail(uri)
  }
}

function hhmm(d) {
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

// Group the rows into days, newest day first (a notification list reads from
// the top, unlike the personal Log, whose today sits at the bottom).
function groupByDay(items, now) {
  const today = dayKey(now)
  const days = new Map()
  for (const n of items || []) {
    const ts = tsOf(n)
    const d = ts ? new Date(ts) : null
    const key = d ? dayKey(d) : 'unknown'
    if (!days.has(key)) days.set(key, [])
    days.get(key).push({ n, at: d })
  }
  return [...days.entries()]
    .sort((a, b) => b[0].localeCompare(a[0]))
    .map(([key, rows]) => ({
      key,
      label: key === 'unknown' ? 'Earlier' : dayName(parseDayKey(key)),
      sub: key === today ? '· today' : '',
      count: `${rows.length} ${rows.length === 1 ? 'item' : 'items'}`,
      rows,
    }))
}

// NOTIFICATIONS — MULTITRACK §H. Lines grouped under day heads: the time, the
// sentence, the type as a caps word, and the word "unread" where it applies.
export default function NotificationsSheet({ open, onClose }) {
  const { items, lastSeen, loading } = useNotifications()

  useEffect(() => {
    if (!open) return
    let alive = true
    let t
    // Mark read AFTER the fetch resolves (not on a blind timer) so a slow load
    // still clears the count; the short delay lets unseen rows render marked.
    refreshNotifications().then(() => {
      if (alive) t = setTimeout(markAllRead, 800)
    })
    return () => {
      alive = false
      if (t) clearTimeout(t)
    }
  }, [open])

  const days = useMemo(() => groupByDay(items, new Date()), [items])

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="Notifications"
      scrim={false}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Close
        </button>
      }
      right={
        items.length > 0 ? (
          <button type="button" className="mt-s" onClick={markAllRead}>
            Mark all read
          </button>
        ) : null
      }
    >
      {items.length === 0 ? (
        loading ? (
          <SkeletonLines n={5} />
        ) : (
          <Empty
            title="Nothing yet"
            copy="You’ll hear here when someone invites you to a league, joins yours, follows you, or replies to one of your marks."
          />
        )
      ) : (
        <div className="mt-log mt-notif">
          {days.map((d) => (
            <LogDay key={d.key} label={d.label} sub={d.sub} count={d.count}>
              {d.rows.map(({ n, at }) => {
                const unread = tsOf(n) > lastSeen
                const text = textFor(n)
                const word = TYPE_WORD[n.type] || 'Note'
                return (
                  // A notification has no track, so it has no tape swatch —
                  // the Log's own line grammar, without the `Line` primitive's
                  // (always present) swatch cell.
                  <button
                    key={n.key || n.id}
                    type="button"
                    className={unread ? 'mt-line mt-notif--unread' : 'mt-line'}
                    onClick={() => navigate(n)}
                    aria-label={[at ? hhmm(at) : '', text, word, unread ? 'unread' : ''].filter(Boolean).join(', ')}
                  >
                    <span className="mt-line-t">{at ? hhmm(at) : ''}</span>
                    <span className="mt-line-track">
                      <span className="mt-ellipsis">{text}</span>
                    </span>
                    <span className="mt-line-e">
                      <span className="mt-ellipsis">{word}</span>
                    </span>
                    <span className="mt-line-total">{unread ? 'unread' : ''}</span>
                  </button>
                )
              })}
            </LogDay>
          ))}
        </div>
      )}
    </Sheet>
  )
}
