import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import {
  useTrackers,
  likeSubject,
  unlikeSubject,
  postComment,
  isFollowing,
  blockedDids,
} from '../state/trackerStore.js'
import { loadEngagement, loadRelationship, FEED_SUBJECT_COLLECTION } from '../services/feedService.js'
import { pushToast } from '../state/toastStore.js'
import { canEngage, needsOwnerEdge, engagementBlockedReason, likeCountWithLocal } from '../utils/engagement.js'
import { isSpaceUri } from '../utils/spaceUri.js'

// Your own replies, held for the session until the AppView indexes them
// (postComment keeps nothing in the store; data-map §2.15). Keyed by the
// signed-in DID, then the subject URI, so a second account signed in on the
// same tab never reads the first one's replies as its own.
const myReplies = new Map()
const repliesOf = (viewerDid, uri) => myReplies.get(viewerDid || '')?.get(uri) || []
function keepReply(viewerDid, uri, row) {
  const key = viewerDid || ''
  if (!myReplies.has(key)) myReplies.set(key, new Map())
  const next = [...repliesOf(viewerDid, uri), row]
  myReplies.get(key).set(uri, next)
  return next
}

const LIMITED = 'Responses are limited here.'
const IN_SPACE = 'Likes and replies aren’t available in a private space yet.'
const RUNNING = 'Still running. It files when you stop the clock.'

/**
 * One entry's thread: its likes, its replies and whether you may add to
 * them. Salvaged from `FeedInspector` (data-map §7.2).
 *
 * `uri` is the entry's at-uri (the like and reply subject); `item` is its
 * feed item (for the owner, the engagement mode and `live`).
 *
 * - Reads `loadEngagement` (AppView) for the URI, without blocked accounts.
 * - The gate is the authoritative one: it fetches the owner-to-viewer follow
 *   edge when the mode needs it (`following`, `mutuals`), and an unknown edge
 *   denies. Your own entry is always open to you.
 * - A running clock (`item.live`) and anything in a space take no likes or
 *   replies (a like or a reply is a public record that would name the space).
 * - The like count folds in your own fresh tap (`likeCountWithLocal`).
 * - Your replies show at once and stay for the session, until the AppView
 *   returns the same reply.
 *
 * - Nothing is allowed until the item (its owner and engagement mode) is
 *   known: `useActivityItem` returns the uri at once but the item only after
 *   a cold PDS read, and a like or reply needs the owner as its subject. The
 *   owner edge is fetched again once the item lands. `ready` says the gate
 *   has what it needs (the item, and the edge when the mode asks for one).
 *
 * Returns `{ allowed, ready, reason, mode, isMine, liked, likeCount,
 * comments, busy, toggleLike, reply }`. `reason` is the sentence to show
 * where the like or reply would be (empty while the item loads);
 * `reply(text)` resolves true when it was posted.
 */
export function useThread(uri, item) {
  const { session } = useAuth()
  const { likes } = useTrackers()
  const viewerDid = session?.did || null
  const ownerDid = item?.actorDid || null
  const known = !!item && !!ownerDid
  const isMine = !!ownerDid && ownerDid === viewerDid
  const mode = item?.engagement || 'everyone'
  const live = !!item?.live
  const inSpace = isSpaceUri(uri)
  const needsEdge = known && !isMine && needsOwnerEdge(mode) && !!viewerDid

  const [eng, setEng] = useState({ likeCount: 0, likedByMe: false, comments: [] })
  // The owner-to-viewer edge, tagged with the pair it was read for so a stale
  // answer for another owner never opens the gate. null = unknown (denies).
  const edgeKey = needsEdge ? `${viewerDid} ${ownerDid}` : ''
  const [edge, setEdge] = useState({ key: '', ownerFollowsViewer: null })
  const [mine, setMine] = useState(() => repliesOf(viewerDid, uri))
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (!uri) return undefined
    let alive = true
    setEng({ likeCount: 0, likedByMe: false, comments: [] })
    setMine(repliesOf(viewerDid, uri))
    if (live || inSpace) return undefined
    loadEngagement(uri, viewerDid, blockedDids()).then((e) => alive && setEng(e))
    return () => {
      alive = false
    }
  }, [uri, viewerDid, live, inSpace])

  // The owner-to-viewer edge, only when the gate needs it, and again whenever
  // the owner or the mode changes (a cold item lands after the first render).
  useEffect(() => {
    if (!uri || live || inSpace || !edgeKey) return undefined
    let alive = true
    loadRelationship(viewerDid, ownerDid).then((r) => alive && setEdge({ key: edgeKey, ownerFollowsViewer: r?.ownerFollowsViewer ?? null }))
    return () => {
      alive = false
    }
    // edgeKey names viewerDid and ownerDid
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [uri, live, inSpace, edgeKey])
  const edgeSettled = !needsEdge || edge.key === edgeKey
  const ownerFollowsViewer = needsEdge && edgeSettled ? edge.ownerFollowsViewer : null

  const gate =
    known &&
    canEngage({
      ownerDid,
      viewerDid,
      mode,
      rel: { viewerFollowsOwner: isFollowing(ownerDid), ownerFollowsViewer },
    })
  const allowed = !!uri && !live && !inSpace && gate
  const ready = !!uri && (live || inSpace || (known && edgeSettled))
  const reason = allowed
    ? ''
    : live
      ? RUNNING
      : inSpace
        ? IN_SPACE
        : !known
          ? ''
          : engagementBlockedReason(mode) || LIMITED

  const { liked, count: likeCount } = likeCountWithLocal(eng, likes, uri)

  const indexed = new Set(eng.comments.map((c) => c.uri).filter(Boolean))
  const comments = [...eng.comments, ...mine.filter((c) => !c.uri || !indexed.has(c.uri))]

  const toggleLike = useCallback(() => {
    // A like names the owner as its subject; there is none until the item lands.
    if (!ownerDid) return
    if (!allowed) {
      pushToast(reason || LIMITED, 'info')
      return
    }
    if (liked) unlikeSubject(uri)
    else likeSubject({ subjectUri: uri, subjectDid: ownerDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }, [allowed, reason, liked, uri, ownerDid])

  const reply = useCallback(
    async (raw) => {
      const text = String(raw || '').trim()
      if (!text || busy || !ownerDid) return false
      if (!allowed) {
        pushToast(reason || LIMITED, 'info')
        return false
      }
      setBusy(true)
      try {
        const res = await postComment({ subjectUri: uri, subjectDid: ownerDid, subjectCollection: FEED_SUBJECT_COLLECTION, text })
        if (!res) return false
        const row = { uri: res.uri || null, text, createdAt: new Date().toISOString(), handle: session?.handle, did: viewerDid }
        setMine(keepReply(viewerDid, uri, row))
        return true
      } catch {
        pushToast('Couldn’t post the reply', 'error')
        return false
      } finally {
        setBusy(false)
      }
    },
    [busy, allowed, reason, uri, ownerDid, session?.handle, viewerDid],
  )

  return { allowed, ready, reason, mode, isMine, liked, likeCount, comments, busy, toggleLike, reply }
}
