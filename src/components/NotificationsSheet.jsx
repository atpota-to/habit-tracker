import { useEffect } from 'react'
import { Trophy, UserPlus, MessageCircle, Heart, Gift } from 'lucide-react'
import Sheet from './Sheet.jsx'
import { List } from './grain/Row.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { SkeletonRows } from './grain/Skeleton.jsx'
import { useNotifications, refreshNotifications, markAllRead, tsOf } from '../state/notificationStore.js'
import { openChallengeDetail, openDetail, openActivity, openUserProfile } from '../state/uiStore.js'

const NS_CHALLENGE = 'to.atpota.tracker.challenge'
const NS_ENTRY = 'to.atpota.tracker.entry'

function relTime(ts) {
  if (!ts) return ''
  const s = Math.max(0, (Date.now() - ts) / 1000)
  if (s < 60) return 'just now'
  const m = Math.floor(s / 60)
  if (m < 60) return `${m}m`
  const h = Math.floor(m / 60)
  if (h < 24) return `${h}h`
  const d = Math.floor(h / 24)
  if (d < 7) return `${d}d`
  return new Date(ts).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
}

function iconFor(type) {
  if (type === 'challenge_invite') return <Trophy size={16} />
  if (type === 'challenge_join') return <UserPlus size={16} />
  if (type === 'follow') return <UserPlus size={16} />
  if (type === 'like') return <Heart size={16} />
  if (type === 'referral') return <Gift size={16} />
  return <MessageCircle size={16} />
}

function textFor(n) {
  const who = n.actor_handle ? `@${n.actor_handle}` : 'Someone'
  if (n.type === 'challenge_invite') return `${who} invited you to “${n.record?.name || 'a challenge'}”`
  if (n.type === 'challenge_join') return `${who} joined your challenge`
  if (n.type === 'follow') return `${who} followed you`
  if (n.type === 'like') return `${who} liked your activity`
  if (n.type === 'comment') return `${who} replied: ${n.record?.text || ''}`
  if (n.type === 'referral') return `${who} joined through your invite. Nice! 🎉`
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

// One 2u row per notification. Unread is a leading accent tick on the row edge —
// never a coloured background; a wash would make the whole list shout.
export default function NotificationsSheet({ open, onClose }) {
  const { items, lastSeen, loading } = useNotifications()

  useEffect(() => {
    if (!open) return
    let alive = true
    let t
    // Mark read AFTER the fetch resolves (not on a blind timer) so a slow load
    // still clears the badge; the short delay lets unseen rows render marked.
    refreshNotifications().then(() => {
      if (alive) t = setTimeout(markAllRead, 800)
    })
    return () => {
      alive = false
      if (t) clearTimeout(t)
    }
  }, [open])

  return (
    <Sheet open={open} onClose={onClose} title="Notifications">
      {items.length === 0 ? (
        loading ? (
          <SkeletonRows rows={5} units={2} />
        ) : (
          // The sheet head already says "Notifications" — a label here would say
          // it twice, so the sentence stands alone.
          <EmptyState bare>
            Nothing yet. You’ll hear when someone invites you to a challenge, joins yours, follows you, or replies to
            your activity.
          </EmptyState>
        )
      ) : (
        <List>
          {items.map((n) => {
            const unread = tsOf(n) > lastSeen
            const go = () => navigate(n)
            return (
              <div
                key={n.key || n.id}
                className="g-u2 g-u--press"
                onClick={go}
                onKeyDown={(e) =>
                  e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), go())
                }
                role="button"
                tabIndex={0}
              >
                {/* the unread tick: a 2px accent edge, the same mark a target notch uses */}
                {unread && <span className="g-mark" style={{ left: 0 }} aria-hidden="true" />}
                <div className="g-row">
                  <span className="g-row-icon">{iconFor(n.type)}</span>
                  {/* `.g-k--stack` owns the ellipsis for its <b> (grain README):
                      re-adding overflow here is what sliced names mid-glyph. */}
                  <span className="g-k g-k--stack g-grow">
                    <b>{textFor(n)}</b>
                    <span className="g-sub">
                      {relTime(tsOf(n))}
                      {unread && <span className="g-sr"> · unread</span>}
                    </span>
                  </span>
                </div>
              </div>
            )
          })}
        </List>
      )}
    </Sheet>
  )
}
