import { useEffect, useState } from 'react'
import { Heart, Send } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import FollowButton from './FollowButton.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import { Avatar, ActivityValue, subLabel, isTextPayload } from './FeedActivityCard.jsx'
import { openUserProfile } from '../state/uiStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, likeSubject, unlikeSubject, postComment } from '../state/trackerStore.js'
import { loadEngagement, FEED_SUBJECT_COLLECTION } from '../services/feedService.js'
import { pushToast } from '../state/toastStore.js'
import { substrateStyle } from '../constants/kinds.js'
import { relativeTime } from '../utils/format.js'

// The thread view for a single feed activity: the entry, a like toggle, its
// public replies (from the AppView), and a composer. Likes/replies are public
// AT Protocol records; others' engagement lights up once the consumer is live.
export default function ActivityDetailSheet({ open, uri, item, onClose }) {
  const { session } = useAuth()
  const { likes } = useTrackers()
  const [eng, setEng] = useState({ likeCount: 0, likedByMe: false, comments: [] })
  const [mine, setMine] = useState([]) // my optimistic replies this session
  const [text, setText] = useState('')
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (!open || !uri) return
    let alive = true
    setMine([])
    setEng({ likeCount: 0, likedByMe: false, comments: [] })
    loadEngagement(uri, session?.did).then((e) => alive && setEng(e))
    return () => {
      alive = false
    }
  }, [open, uri, session?.did])

  const likedLocal = likes.some((l) => l.value?.subject === uri)
  const delta = (likedLocal ? 1 : 0) - (eng.likedByMe ? 1 : 0)
  const likeCount = Math.max(0, (eng.likeCount || 0) + delta)

  const toggleLike = () => {
    if (likedLocal) unlikeSubject(uri)
    else likeSubject({ subjectUri: uri, subjectDid: item?.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }

  const submit = async () => {
    const t = text.trim()
    if (!t || busy) return
    setBusy(true)
    try {
      await postComment({ subjectUri: uri, subjectDid: item?.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION, text: t })
      setMine((m) => [...m, { text: t, createdAt: new Date().toISOString(), handle: session?.handle, did: session?.did }])
      setText('')
    } catch {
      pushToast('Couldn’t post reply')
    } finally {
      setBusy(false)
    }
  }

  const comments = [...eng.comments, ...mine]

  return (
    <Sheet open={open} onClose={onClose} title="Activity">
      {item && (
        <div className="activity-card static" style={substrateStyle(item.substrate)}>
          <div className="activity-head">
            <div
              className="row activity-actor-hit"
              style={{ gap: 10, minWidth: 0, flex: 1 }}
              onClick={() => openUserProfile(item.actorDid, { handle: item.actorHandle, displayName: item.actorName, avatar: item.actorAvatar })}
              onKeyDown={(e) =>
                e.target === e.currentTarget &&
                (e.key === 'Enter' || e.key === ' ') &&
                (e.preventDefault(), openUserProfile(item.actorDid, { handle: item.actorHandle, displayName: item.actorName, avatar: item.actorAvatar }))
              }
              role="button"
              tabIndex={0}
              aria-label="View profile"
            >
              <Avatar src={item.actorAvatar} name={item.actorName || item.actorHandle} />
              <div className="grow" style={{ minWidth: 0 }}>
                <div className="activity-actor row" style={{ gap: 5 }}>
                  <span className="truncate">{item.actorName || (item.actorHandle ? `@${item.actorHandle}` : 'someone')}</span>
                  <SupporterBadge show={!!item.actorSupporter} />
                </div>
                <div className="activity-meta">
                  {item.actorHandle ? `@${item.actorHandle} · ` : ''}
                  {relativeTime(item.createdAt)}
                </div>
              </div>
            </div>
            {item.actorDid !== session?.did && <FollowButton did={item.actorDid} />}
          </div>
          <div className="activity-body">
            <div className="activity-glyph">
              <TrackerGlyph icon={item.icon} substrate={item.substrate} size={18} />
            </div>
            <div className="grow" style={{ minWidth: 0 }}>
              <div className="activity-title">{item.name}</div>
              <div className={`activity-note${isTextPayload(item) ? ' activity-note-text' : ''}`}>{subLabel(item)}</div>
            </div>
            <ActivityValue item={item} />
          </div>
        </div>
      )}

      <div className="activity-like-row">
        <button className={`act-btn lg${likedLocal ? ' liked' : ''}`} onClick={toggleLike} aria-pressed={likedLocal}>
          <Heart size={17} fill={likedLocal ? 'currentColor' : 'none'} />
          {likeCount > 0 ? likeCount : ''} {likedLocal ? 'Liked' : 'Like'}
        </button>
      </div>

      <div className="thread">
        {comments.length === 0 ? (
          <p className="tiny muted">No replies yet. Be the first.</p>
        ) : (
          comments.map((c, i) => (
            <div key={c.uri || `mine-${i}`} className="thread-row">
              <span className="tiny strong secondary">{c.handle ? `@${c.handle}` : (c.did || 'someone').slice(0, 16)}</span>
              <span className="thread-text">{c.text}</span>
              <span className="thread-time">{relativeTime(c.createdAt)}</span>
            </div>
          ))
        )}
      </div>

      <div className="comment-compose" style={{ marginTop: 12 }}>
        <input
          className="input"
          placeholder="Write a reply…"
          value={text}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && submit()}
        />
        <button className="btn btn-primary" onClick={submit} disabled={!text.trim() || busy} aria-label="Post reply">
          <Send size={16} />
        </button>
      </div>
      <p className="tiny muted" style={{ marginTop: 10 }}>
        Likes and replies are public AT Protocol records. Others’ engagement appears here once the AppView is live.
      </p>
    </Sheet>
  )
}
