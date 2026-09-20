import { useEffect, useRef, useState } from 'react'
import { Btn, Jot, Sw, Row, Group, Empty, Inspector, InspectorSection } from './mt/index.js'
import { Line } from './mt/log/index.js'
import { Timeline } from './mt/timeline/index.js'
import FollowButton from './FollowButton.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import EntryImages from './EntryImages.jsx'
import { openUserProfile } from '../state/uiStore.js'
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
import { canEngage, needsOwnerEdge, engagementBlockedReason, engagementLabel } from '../utils/engagement.js'
import { relativeTime } from '../utils/format.js'
import { dayName, parseDayKey } from '../utils/timeline.js'
import { whoOf, trackOf, clockOf, feedEntryText, feedDetailText, isTextPayload } from '../utils/feedTimeline.js'

// THE SELECTED MARK — one block, two homes (MULTITRACK §C.2, §H).
//
// It is the inspector of `Desktop-FeedLog.dc.html`: who and what, the figure
// with its scope, the words themselves, who noted it, the replies as lines
// and a reply Jot. On a phone the SAME block is the body of
// `ActivityDetailSheet`; at ≥1000px it is the feed's right-hand column, and
// under the lanes on the Sessions timeline it is the "Selected" panel.
//
// Likes and replies are public AT Protocol records; others' engagement lights
// up when the consumer deploys. The engagement gate is the authoritative one
// here (it fetches the owner→viewer edge when the mode needs it), unlike a
// line in the Log, which can only read the local follow store.
export default function FeedInspector({ uri, item, onClose, board = null, head = 'Selected mark' }) {
  const { session } = useAuth()
  const { likes, trackers, entriesByTracker } = useTrackers()
  const [eng, setEng] = useState({ likeCount: 0, likedByMe: false, comments: [] })
  const [mine, setMine] = useState([]) // my optimistic replies this session
  const [busy, setBusy] = useState(false)
  const [confirmDelete, setConfirmDelete] = useState(false)
  const [ownerFollowsViewer, setOwnerFollowsViewer] = useState(null) // AppView edge (null = unknown)
  const rootRef = useRef(null)
  const jotRef = useRef(null)

  const ownerDid = item?.actorDid
  const isMine = !!ownerDid && ownerDid === session?.did

  // My own marks get owner controls (delete / unlist from the feed). The entry
  // and its tracker live in my local store, keyed by the item's URIs.
  const myTracker = isMine && item ? trackers.find((t) => t.uri === item.trackerUri) : null
  const myEntry = isMine && item ? (entriesByTracker[item.trackerUri] || []).find((e) => e.uri === uri) : null
  const entryPublic = (myEntry?.value?.visibility || 'unlisted') === 'public'

  const mode = item?.engagement || 'everyone'
  const allowed = canEngage({
    ownerDid,
    viewerDid: session?.did,
    mode,
    rel: { viewerFollowsOwner: isFollowing(ownerDid), ownerFollowsViewer },
  })

  useEffect(() => setConfirmDelete(false), [uri])

  useEffect(() => {
    if (!uri) return undefined
    let alive = true
    setMine([])
    setEng({ likeCount: 0, likedByMe: false, comments: [] })
    setOwnerFollowsViewer(null)
    // A new mark starts at the top of its own block, not at the last one's
    // scroll offset.
    rootRef.current?.closest('.mt-sheet-body')?.scrollTo?.(0, 0)
    loadEngagement(uri, session?.did, blockedDids()).then((e) => alive && setEng(e))
    // Only fetch the owner→viewer edge when a gate actually needs it.
    if (!isMine && needsOwnerEdge(mode) && ownerDid && session?.did) {
      loadRelationship(session.did, ownerDid).then((r) => alive && setOwnerFollowsViewer(r.ownerFollowsViewer))
    }
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [uri, session?.did])

  const likedLocal = likes.some((l) => l.value?.subject === uri)
  const delta = (likedLocal ? 1 : 0) - (eng.likedByMe ? 1 : 0)
  const likeCount = Math.max(0, (eng.likeCount || 0) + delta)
  const comments = [...eng.comments, ...mine]

  const toggleLike = () => {
    if (!allowed) {
      pushToast(engagementBlockedReason(mode) || 'Responses are limited here', 'info')
      return
    }
    if (likedLocal) unlikeSubject(uri)
    else likeSubject({ subjectUri: uri, subjectDid: ownerDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }

  const submit = async (raw) => {
    const t = String(raw || '').trim()
    if (!t || busy) return
    if (!allowed) {
      pushToast(engagementBlockedReason(mode) || 'Responses are limited here', 'info')
      return
    }
    setBusy(true)
    try {
      await postComment({ subjectUri: uri, subjectDid: ownerDid, subjectCollection: FEED_SUBJECT_COLLECTION, text: t })
      setMine((m) => [...m, { text: t, createdAt: new Date().toISOString(), handle: session?.handle, did: session?.did }])
    } catch {
      pushToast('Couldn’t post the reply', 'error')
    } finally {
      setBusy(false)
    }
  }

  // The Jot is the typed path (Enter commits); the Post word beside it is the
  // second path every composer keeps, and it commits through the Jot's own
  // handle rather than reading the DOM.
  const submitFromField = () => jotRef.current?.commit()

  const toggleVisibility = async () => {
    if (!myTracker || !myEntry) return
    const next = entryPublic ? 'unlisted' : 'public'
    await setEntryVisibility(myTracker, myEntry, next)
    pushToast(next === 'unlisted' ? 'Unlisted — off the feed and your profile' : 'Public in the feed', 'success')
  }

  const doDelete = async () => {
    if (!myTracker || !myEntry) return
    const snapshot = myEntry
    await deleteListEntry(myTracker, snapshot)
    pushToast('Mark deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(myTracker, snapshot) })
    if (onClose) onClose()
  }

  // A mark that is still running is not a record yet: there is nothing to
  // note, nothing to reply to, and no URI to hang either on.
  const isLive = !!item?.live
  const who = whoOf(item, session?.did)
  const detail = feedDetailText(item)
  const meta = [
    item?.date ? dayName(parseDayKey(item.date)) : '',
    clockOf(item),
    item && !isTextPayload(item) ? feedEntryText(item) : '',
    item?.total || '',
    likeCount > 0 ? `noted by ${likeCount}` : '',
  ]
    .filter(Boolean)
    .join(' · ')

  return (
    <Inspector
      head={
        <div ref={rootRef}>
          <div className="mt-caps--s">{head}</div>
          <div className="mt-feed-sel-t">
            <Sw label={item?.color || null} size="l" />
            <span className="mt-ellipsis">{item ? `${who} · ${trackOf(item)}` : 'This mark'}</span>
          </div>
          {meta ? <div className="mt-meta mt-dim mt-mt-1">{meta}</div> : null}
          {isTextPayload(item) && detail ? <p className="mt-copy mt-mt-2">{detail}</p> : null}
          {item?.images?.length > 0 ? (
            <div className="mt-mt-2">
              <EntryImages did={item.actorDid} images={item.images} size={96} />
            </div>
          ) : null}
          {isLive ? (
            <p className="mt-meta mt-dim mt-mt-2">Still running — it files when you stop the clock.</p>
          ) : null}
          <div className="mt-feed-sel-acts">
            {!isLive && allowed ? (
              <Btn
                variant="line"
                size="s"
                onClick={toggleLike}
                aria-pressed={likedLocal}
                ariaLabel={likedLocal ? 'Remove your note' : 'Note this mark'}
              >
                {likedLocal ? 'Noted' : 'Note it'}
                {likeCount > 0 ? ` · ${likeCount}` : ''}
              </Btn>
            ) : isLive ? null : (
              <span className="mt-meta mt-dim">{engagementBlockedReason(mode) || 'Responses are limited here.'}</span>
            )}
            {!isMine && item ? <FollowButton did={item.actorDid} /> : null}
            {!isMine && item ? (
              <Btn
                variant="text"
                size="s"
                onClick={() =>
                  openUserProfile(item.actorDid, {
                    handle: item.actorHandle,
                    displayName: item.actorName,
                    avatar: item.actorAvatar,
                  })
                }
              >
                Their tracks ›
              </Btn>
            ) : null}
            <SupporterBadge show={!!item?.actorSupporter} />
            {!isMine && item ? (
              <ModerationMenu
                target={{
                  type: 'entry',
                  uri,
                  did: item.actorDid,
                  collection: FEED_SUBJECT_COLLECTION,
                  handle: item?.actorHandle,
                  label: 'this activity',
                }}
              />
            ) : null}
          </div>
        </div>
      }
    >
      {isMine && myTracker && myEntry ? (
        <InspectorSection label="Your mark">
          <Group>
            <Row
              k="In the feed"
              v={entryPublic ? 'Public' : 'Unlisted'}
              t={entryPublic ? 'Unlist it' : 'Show it'}
              onClick={toggleVisibility}
            />
            <Row
              k="This mark"
              v={confirmDelete ? 'Delete it for good?' : 'Delete'}
              t={confirmDelete ? 'Delete' : '›'}
              onClick={confirmDelete ? doDelete : () => setConfirmDelete(true)}
            />
          </Group>
        </InspectorSection>
      ) : null}

      {isLive ? null : (
      <InspectorSection label={comments.length ? `Replies · ${comments.length}` : 'Replies'}>
        {comments.length === 0 ? (
          <Empty title="No replies yet" copy="Be the first to say something." />
        ) : (
          <div className="mt-feed-replies">
            {comments.map((c, i) => (
              <Line
                key={c.uri || `mine-${i}`}
                time={relativeTime(c.createdAt)}
                who={c.handle ? `@${c.handle}` : (c.did || 'someone').slice(0, 16)}
                track={c.text}
              />
            ))}
          </div>
        )}

        {allowed ? (
          <>
            <Jot
              ref={jotRef}
              placeholder={isMine ? 'Add a reply' : `Reply to ${who}`}
              ariaLabel="Write a reply"
              disabled={busy}
              onCommit={submit}
              action={
                <Btn variant="text" size="s" onClick={submitFromField} disabled={busy}>
                  Post
                </Btn>
              }
            />
            {/* Who may answer, said plainly while the gate still lets you
                (Desktop-FeedLog's "Followers may reply"). */}
            {mode !== 'everyone' ? (
              <p className="mt-meta mt-dim mt-mt-1">{`${engagementLabel(mode)} may reply.`}</p>
            ) : null}
          </>
        ) : (
          <p className="mt-meta mt-dim">{engagementBlockedReason(mode) || 'Responses are limited here.'}</p>
        )}
      </InspectorSection>
      )}

      {/* "Their tracks · week 38" — the owner's own lanes for the week, drawn
          from the marks already on this screen (Desktop-FeedLog.dc.html). It
          is the marks in hand, never a second read: a person whose week is
          not on this page simply has no board here. */}
      {board ? (
        <InspectorSection>
          <div className="mt-between">
            <span className="mt-caps--s">{`${isMine ? 'Your' : 'Their'} tracks · week ${board.week}`}</span>
            <span className="mt-caps--s">
              {board.count > board.tracks.length
                ? `${board.tracks.length} of ${board.count} tracks`
                : `${board.count} ${board.count === 1 ? 'track' : 'tracks'}`}
            </span>
          </div>
          <div className="mt-feed-board">
            <Timeline
              size="mini"
              zoom="week"
              window={board.window}
              now={new Date()}
              tracks={board.tracks}
              marksByTrack={board.marks}
              rulerLabels={false}
              labelCol={76}
            />
          </div>
          {ownerDid ? (
            <div className="mt-between mt-mt-2">
              <span className="mt-meta mt-dim">Everything here is public on the network.</span>
              <Btn
                variant="text"
                size="s"
                onClick={() =>
                  openUserProfile(ownerDid, {
                    handle: item?.actorHandle,
                    displayName: item?.actorName,
                    avatar: item?.actorAvatar,
                  })
                }
              >
                Profile ›
              </Btn>
            </div>
          ) : null}
        </InspectorSection>
      ) : null}
    </Inspector>
  )
}
