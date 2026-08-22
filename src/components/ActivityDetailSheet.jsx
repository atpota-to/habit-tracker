import { useEffect, useState } from 'react'
import { Heart, EyeOff, Eye, Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Banner from './grain/Banner.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { Ident } from './grain/Avatar.jsx'
import { JotLine } from './grain/MarginJot.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import FollowButton from './FollowButton.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import EntryImages from './EntryImages.jsx'
import { ActivityValue, subLabel, isTextPayload } from './FeedActivityCard.jsx'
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
import { canEngage, needsOwnerEdge, engagementBlockedReason } from '../utils/engagement.js'
import { relativeTime } from '../utils/format.js'
import { hhmm } from '../utils/grain.js'

// The thread view for a single feed activity: the entry, a like toggle, its
// public replies (from the AppView), and a composer. Likes/replies are public
// AT Protocol records; others' engagement lights up once the consumer is live.
//
// GRAIN: rows and hairlines — actor row, entry row (or the words at body size),
// owner actions, the reply thread as margin-jot lines, and the composer with
// its primary action in the sheet footer, at the thumb.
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
  const actorName = item?.actorName || (item?.actorHandle ? `@${item.actorHandle}` : 'someone')
  // A text entry prints its words below at body size, so the row must not
  // repeat them as its label.
  const entryDetail = item && !isTextPayload(item) ? [item.choice, item.note].filter(Boolean).join(' · ') : ''

  return (
    <Sheet
      open={open}
      onClose={onClose}
      // The tracker names the thread; "Activity" was a noun that said nothing
      // while the thing it described sat two rows lower. The `.g-trunc` span is
      // needed because `.g-sheet-title` is `display: flex`, which stops
      // `text-overflow` reaching a bare string (see UserProfileSheet).
      title={<span className="g-trunc">{item?.name || 'Activity'}</span>}
      scrollResetKey={uri}
      footer={
        allowed ? (
          <Btn variant="primary" block onClick={submit} disabled={!text.trim() || busy}>
            Post reply
          </Btn>
        ) : undefined
      }
    >
      {item && (
        <>
          <div className="g-u2 g-u--bare g-u--top">
            <div className="g-row g-row--pe">
              <Ident
                className="g-grow"
                src={item.actorAvatar}
                name={actorName}
                handle={item.actorHandle ? `@${item.actorHandle}` : null}
                size={32}
                onPress={() =>
                  openUserProfile(item.actorDid, {
                    handle: item.actorHandle,
                    displayName: item.actorName,
                    avatar: item.actorAvatar,
                  })
                }
                aria-label="View profile"
                badge={<SupporterBadge show={!!item.actorSupporter} />}
              />
              {item.actorDid !== session?.did && (
                <span className="g-inline g-nowrap">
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
                </span>
              )}
            </div>
          </div>

          <div className={isTextPayload(item) ? 'g-u g-u--bare' : 'g-u2'}>
            <div className="g-row">
              <span className="g-row-icon">
                <TrackerGlyph icon={item.icon} substrate={item.substrate} size={16} />
              </span>
              {/* The sheet title carries the tracker name now, so the row says
                  what happened and when instead of repeating it. The reading on
                  the right is the datapoint, so the left is the category / note
                  if there is one and the clock otherwise — and a bare clock is
                  meta, so it keeps the quiet voice rather than borrowing the
                  bold slot and competing with the reading. */}
              {entryDetail ? (
                <span className="g-k g-k--stack g-grow g-trunc">
                  <b className="g-trunc">{entryDetail}</b>
                  <span className="g-sub g-trunc">{relativeTime(item.createdAt)}</span>
                </span>
              ) : (
                <span className="g-k g-grow g-trunc">{relativeTime(item.createdAt)}</span>
              )}
              <ActivityValue item={item} />
            </div>
          </div>

          {isTextPayload(item) && (
            <div style={{ paddingBottom: 'var(--sp-4)' }}>
              <p>{subLabel(item)}</p>
              {item.images?.length > 0 && (
                <div className="g-mt-3">
                  <EntryImages did={item.actorDid} images={item.images} size={96} />
                </div>
              )}
            </div>
          )}
        </>
      )}

      {/* The row is the control: two 2u rows, the routine visibility toggle
          above the destructive one. Delete keeps its two-step confirm by
          swapping the row's label; the destructive voice is g-neg, never a
          second button color. */}
      {isMine && myTracker && myEntry && (
        <Section label="Your entry">
          <Group>
            <Row
              units={2}
              onPress={toggleVisibility}
              icon={entryPublic ? <EyeOff size={16} /> : <Eye size={16} />}
              label={entryPublic ? 'Unlist from feed' : 'Show in feed'}
            />
            <Row
              units={2}
              onPress={confirmDelete ? doDelete : () => setConfirmDelete(true)}
              icon={<Trash2 size={16} className="g-neg" />}
              label={<span className="g-neg">{confirmDelete ? 'Delete entry?' : 'Delete'}</span>}
            />
          </Group>
        </Section>
      )}

      {allowed && (
        <Row
          units={2}
          top
          onPress={toggleLike}
          aria-pressed={likedLocal}
          icon={<Heart size={16} fill={likedLocal ? 'currentColor' : 'none'} />}
          label={likedLocal ? 'Liked' : 'Like'}
          value={likeCount > 0 ? String(likeCount) : undefined}
        />
      )}

      {/* When there is nothing to head, the empty line IS the heading. A
          "REPLIES" head over ~90px of nothing over "NO REPLIES YET" over "Be the
          first to say something." was 183px of block to say one thing twice. */}
      {comments.length === 0 ? (
        <EmptyState bare>No replies yet. Be the first to say something.</EmptyState>
      ) : (
        <Section label={`Replies · ${comments.length}`}>
          {comments.map((c, i) => (
            <JotLine key={c.uri || `mine-${i}`} time={relativeTime(c.createdAt)}>
              <span className="g-k">{c.handle ? `@${c.handle}` : (c.did || 'someone').slice(0, 16)}</span> {c.text}
            </JotLine>
          ))}
        </Section>
      )}

      {allowed ? (
        <div className="g-jot g-mt-4">
          <div className="g-jot-gut">
            <span>{hhmm()}</span>
          </div>
          <input
            className="g-jot-in"
            type="text"
            placeholder="Write a reply…"
            value={text}
            disabled={busy}
            autoComplete="off"
            enterKeyHint="done"
            aria-label="Write a reply"
            onChange={(e) => setText(e.target.value)}
            onKeyDown={(e) => {
              if (e.key !== 'Enter') return
              e.preventDefault()
              submit()
            }}
          />
        </div>
      ) : (
        <Banner className="g-mt-4">{engagementBlockedReason(mode) || 'Engagement is limited here.'}</Banner>
      )}
    </Sheet>
  )
}
