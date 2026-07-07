import { useEffect, useState } from 'react'
import { Heart, Send, EyeOff, Eye, Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import FollowButton from './FollowButton.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import { Avatar, ActivityValue, subLabel, isTextPayload } from './FeedActivityCard.jsx'
import { openUserProfile } from '../state/uiStore.js'
import ModerationMenu from './ModerationMenu.jsx'
import { useAuth } from '../hooks/useAuth.js'
import {
  useTrackers,
  likeSubject,
  unlikeSubject,
  postComment,
  isFollowing,
  blockedDids,
  setEntryVisibility,
  deleteListEntry,
  restoreEntry,
} from '../state/trackerStore.js'
import { loadEngagement, loadRelationship, FEED_SUBJECT_COLLECTION } from '../services/feedService.js'
import { pushToast } from '../state/toastStore.js'
import { canEngage, needsOwnerEdge, engagementBlockedReason } from '../utils/engagement.js'
import { substrateStyle } from '../constants/kinds.js'
import { relativeTime } from '../utils/format.js'

// The thread view for a single feed activity: the entry, a like toggle, its
// public replies (from the AppView), and a composer. Likes/replies are public
// AT Protocol records; others' engagement lights up once the consumer is live.
export default function ActivityDetailSheet({ open, uri, item, onClose }) {
  const { session } = useAuth()
  const { likes, trackers, entriesByTracker } = useTrackers()
  const [eng, setEng] = useState({ likeCount: 0, likedByMe: false, comments: [] })
  const [mine, setMine] = useState([]) // my optimistic replies this session
  const [text, setText] = useState('')
  const [busy, setBusy] = useState(false)
  const [confirmDelete, setConfirmDelete] = useState(false)
  const [ownerFollowsViewer, setOwnerFollowsViewer] = useState(null) // AppView edge (null = unknown)

  const ownerDid = item?.actorDid
  const isMine = ownerDid && ownerDid === session?.did

  // My own posts get owner controls (delete / unlist from the feed). The entry +
  // its tracker live in my local store, keyed by the feed item's URIs.
  const myTracker = isMine && item ? trackers.find((t) => t.uri === item.trackerUri) : null
  const myEntry = isMine && item ? (entriesByTracker[item.trackerUri] || []).find((e) => e.uri === item.uri) : null
  const entryPublic = (myEntry?.value?.visibility || 'unlisted') === 'public'

  useEffect(() => setConfirmDelete(false), [uri])

  const toggleVisibility = async () => {
    if (!myTracker || !myEntry) return
    const next = entryPublic ? 'unlisted' : 'public'
    await setEntryVisibility(myTracker, myEntry, next)
    pushToast(next === 'unlisted' ? 'Unlisted, hidden from the feed' : 'Now public in the feed', 'success')
  }
  const doDelete = async () => {
    if (!myTracker || !myEntry) return
    const snapshot = myEntry
    await deleteListEntry(myTracker, snapshot)
    pushToast('Entry deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(myTracker, snapshot) })
    onClose()
  }
  const mode = item?.engagement || 'everyone'
  // Viewer→owner edge is reliable from the local follow store; owner→viewer is
  // fetched from the AppView (needed only for following/mutuals gates).
  const allowed = canEngage({
    ownerDid,
    viewerDid: session?.did,
    mode,
    rel: { viewerFollowsOwner: isFollowing(ownerDid), ownerFollowsViewer },
  })

  useEffect(() => {
    if (!open || !uri) return
    let alive = true
    setMine([])
    setEng({ likeCount: 0, likedByMe: false, comments: [] })
    setOwnerFollowsViewer(null)
    loadEngagement(uri, session?.did, blockedDids()).then((e) => alive && setEng(e))
    // Only fetch the owner→viewer edge when a gate actually needs it.
    if (!isMine && needsOwnerEdge(mode) && ownerDid && session?.did) {
      loadRelationship(session.did, ownerDid).then((r) => alive && setOwnerFollowsViewer(r.ownerFollowsViewer))
    }
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, uri, session?.did])

  const likedLocal = likes.some((l) => l.value?.subject === uri)
  const delta = (likedLocal ? 1 : 0) - (eng.likedByMe ? 1 : 0)
  const likeCount = Math.max(0, (eng.likeCount || 0) + delta)

  const toggleLike = () => {
    if (!allowed) {
      pushToast(engagementBlockedReason(mode) || 'Engagement is limited here', 'info')
      return
    }
    if (likedLocal) unlikeSubject(uri)
    else likeSubject({ subjectUri: uri, subjectDid: item?.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }

  const submit = async () => {
    const t = text.trim()
    if (!t || busy) return
    if (!allowed) {
      pushToast(engagementBlockedReason(mode) || 'Engagement is limited here', 'info')
      return
    }
    setBusy(true)
    try {
      await postComment({ subjectUri: uri, subjectDid: item?.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION, text: t })
      setMine((m) => [...m, { text: t, createdAt: new Date().toISOString(), handle: session?.handle, did: session?.did }])
      setText('')
    } catch {
      pushToast('Couldn’t post reply', 'error')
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
            {item.actorDid !== session?.did && (
              <div className="row" style={{ gap: 4 }}>
                <FollowButton did={item.actorDid} />
                <ModerationMenu
                  target={{
                    type: 'entry',
                    uri,
                    did: item.actorDid,
                    collection: FEED_SUBJECT_COLLECTION,
                    handle: item.actorHandle,
                    label: 'this activity',
                  }}
                />
              </div>
            )}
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

      {isMine && myTracker && myEntry && (
        <div className="owner-actions">
          <button className="btn" onClick={toggleVisibility}>
            {entryPublic ? (
              <>
                <EyeOff size={15} /> Unlist from feed
              </>
            ) : (
              <>
                <Eye size={15} /> Show in feed
              </>
            )}
          </button>
          {!confirmDelete ? (
            <button className="btn danger-text" onClick={() => setConfirmDelete(true)}>
              <Trash2 size={15} /> Delete
            </button>
          ) : (
            <button className="btn btn-danger" onClick={doDelete}>
              Delete entry
            </button>
          )}
        </div>
      )}

      {allowed && (
        <div className="activity-like-row">
          <button className={`act-btn lg${likedLocal ? ' liked' : ''}`} onClick={toggleLike} aria-pressed={likedLocal}>
            <Heart size={17} fill={likedLocal ? 'currentColor' : 'none'} />
            {likeCount > 0 ? likeCount : ''} {likedLocal ? 'Liked' : 'Like'}
          </button>
        </div>
      )}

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

      {allowed ? (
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
      ) : (
        <p className="gate-note" style={{ marginTop: 12 }}>
          {engagementBlockedReason(mode) || 'Engagement is limited here.'}
        </p>
      )}
    </Sheet>
  )
}
