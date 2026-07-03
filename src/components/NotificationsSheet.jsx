import { useEffect } from 'react'
import { Bell, Trophy, UserPlus, MessageCircle, Heart, Gift } from 'lucide-react'
import Sheet from './Sheet.jsx'
import { useNotifications, refreshNotifications, markAllRead, tsOf } from '../state/notificationStore.js'
import { openChallengeDetail, openDetail, openActivity } from '../state/uiStore.js'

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
  if (n.type === 'referral') return `${who} joined through your invite — nice! 🎉`
  return `${who} sent you a notification`
}

function navigate(n) {
  // Nothing to open for a follow yet (no standalone profile surface).
  if (n.type === 'follow') return
  // A referral has no detail surface — it's just a celebratory ping.
  if (n.type === 'referral') return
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

export default function NotificationsSheet({ open, onClose }) {
  const { items, lastSeen, loading } = useNotifications()

  useEffect(() => {
    if (!open) return
    let alive = true
    let t
    // Mark read AFTER the fetch resolves (not on a blind timer) so a slow load
    // still clears the badge; the short delay lets unseen rows render highlighted.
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
        <div className="empty">
          <div className="empty-icon">
            <Bell size={24} />
          </div>
          <h3>{loading ? 'Loading…' : 'No notifications yet'}</h3>
          <p className="muted" style={{ marginTop: 6 }}>
            You’ll be notified when someone invites you to a challenge, joins yours, or replies to your activity.
          </p>
        </div>
      ) : (
        <div className="notif-list">
          {items.map((n) => {
            const unread = tsOf(n) > lastSeen
            return (
              <div
                key={n.key || n.id}
                className={`notif-row${unread ? ' unread' : ''}`}
                onClick={() => navigate(n)}
                onKeyDown={(e) => e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), navigate(n))}
                role="button"
                tabIndex={0}
              >
                <div className="notif-icon">{iconFor(n.type)}</div>
                <div className="grow" style={{ minWidth: 0 }}>
                  <div className="notif-text">{textFor(n)}</div>
                  <div className="notif-time">{relTime(tsOf(n))}</div>
                </div>
                {unread && <span className="notif-dot" />}
              </div>
            )
          })}
        </div>
      )}
    </Sheet>
  )
}
