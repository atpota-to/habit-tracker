import { useCallback, useEffect, useState, useSyncExternalStore } from 'react'
import { useAuth } from './useAuth.js'
import {
  useTrackers,
  likeSubject,
  postComment,
  isFollowing,
} from '../state/trackerStore.js'
import { readEngagement, loadRelationship, FEED_SUBJECT_COLLECTION } from '../services/feedService.js'
import { pushToast } from '../state/toastStore.js'
import { getSync, useOnline } from '../state/syncStore.js'
import { ownBlockRead, useOwnGraph, useOwnRecords } from './useOwnRecords.js'
import { unlike, useUnliked } from './useUnliked.js'
import { canEngage, needsOwnerEdge, needsViewerEdge, engagementBlockedReason, likeCountWithLocal, FOLLOWS_UNKNOWN } from '../utils/engagement.js'
import { isSpaceUri } from '../utils/spaceUri.js'

// Your own replies, held for the session until the AppView indexes them
// (postComment keeps nothing in the store; data-map §2.15). Keyed by the
// signed-in DID, then the subject URI, so a second account signed in on the
// same tab never reads the first one's replies as its own. Every thread of
// the same entry hears of a new one: a card's can be open under it and in the
// sheet over it at once.
const NONE = []
const myReplies = new Map()
const hearing = new Set()
const repliesOf = (viewerDid, uri) => myReplies.get(viewerDid || '')?.get(uri) || NONE
function keepReply(viewerDid, uri, row) {
  const key = viewerDid || ''
  if (!myReplies.has(key)) myReplies.set(key, new Map())
  myReplies.get(key).set(uri, [...repliesOf(viewerDid, uri), row])
  hearing.forEach((fn) => fn())
}
const hearReplies = (fn) => {
  hearing.add(fn)
  return () => hearing.delete(fn)
}

const LIMITED = 'Responses are limited here.'
const IN_SPACE = 'Likes and replies aren’t available in a private space yet.'
const RUNNING = 'Still running. It files when you stop the clock.'
const BLOCKED = 'You blocked this account, so you can’t like or reply.'

/**
 * One entry's thread: its likes, its replies and whether you may add to
 * them. Salvaged from `FeedInspector` (data-map §7.2).
 *
 * `uri` is the entry's at-uri (the like and reply subject); `item` is its
 * feed item (for the owner, the engagement mode and `live`).
 *
 * - Reads the AppView's likes and replies for the URI, without blocked
 *   accounts (`readEngagement`, which the page may have begun already).
 * - The gate is the authoritative one: it fetches the owner-to-viewer follow
 *   edge when the mode needs it (`following`, `mutuals`), and an unknown edge
 *   denies. Your own entry is always open to you.
 * - A running clock (`item.live`) and anything in a space take no likes or
 *   replies (a like or a reply is a public record that would name the space).
 * - Nor does anyone you blocked: the gate is closed whatever their mode.
 * - Signed out (no viewer: a public page, P6.19) the thread reads only and
 *   says nothing about why (`reason` ''), and `toggleLike` and `reply` do
 *   nothing: a like or a reply needs an account, and the page's bar is the
 *   way to one.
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
 * comments, busy, toggleLike, reply, loaded, found, failed, readOnline,
 * retry }`. `reason` is the sentence to show where the like or reply would
 * be (empty while the item loads); `reply(text)` resolves true when it was
 * posted. `loaded` says the AppView read for this URI has come back (until
 * then `likeCount` and `comments` hold only your own); `found` that it held
 * a like or a reply. An empty answer from an AppView that isn't indexing yet
 * reads the same as none, so a caller prints a figure only once it trusts
 * the AppView. `failed` says the read came back with an error (offline, or
 * the AppView not answering), which is not the same as nobody answering;
 * `retry()` reads it again (`retrying` while it does). `readOnline` says the read that landed was made
 * online, so its figures stand while the device is offline afterwards.
 */
export function useThread(uri, item) {
  const { session } = useAuth()
  const { likes, graph } = useTrackers()
  const ownState = useOwnRecords()
  const followState = useOwnGraph('follow')
  const viewerDid = session?.did || null
  const ownerDid = item?.actorDid || null
  const known = !!item && !!ownerDid
  const isMine = !!ownerDid && ownerDid === viewerDid
  // You never like or reply to someone you blocked, from any surface.
  const blockedOwner = !!ownerDid && !isMine && graph.allBlocks.has(ownerDid)
  const mode = item?.engagement || 'everyone'
  const live = !!item?.live
  const inSpace = isSpaceUri(uri)
  const needsEdge = known && !isMine && needsOwnerEdge(mode) && !!viewerDid

  // `uri` and `loaded` say which subject the counts are for and that the read
  // has come back, so nobody prints a figure from before it landed.
  const [eng, setEng] = useState({ uri: null, loaded: false, failed: false, online: false, likeCount: 0, likedByMe: false, comments: [] })
  const [nonce, setNonce] = useState(0)
  // The owner-to-viewer edge, tagged with the pair it was read for so a stale
  // answer for another owner never opens the gate. null = unknown (denies).
  const edgeKey = needsEdge ? `${viewerDid} ${ownerDid}` : ''
  const [edge, setEdge] = useState({ key: '', ownerFollowsViewer: null })
  const held = () => repliesOf(viewerDid, uri)
  const mine = useSyncExternalStore(hearReplies, held, held)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (!uri) return undefined
    let alive = true
    // Try again keeps what it showed until the read lands.
    setEng((prev) => (nonce && prev.uri === uri ? { ...prev, reading: true } : { uri, loaded: false, failed: false, online: false, likeCount: 0, likedByMe: false, comments: [] }))
    if (live || inSpace) return undefined
    const online = getSync().online !== false
    readEngagement(uri, viewerDid, ownBlockRead(), { again: nonce > 0 }).then(({ failed, ...e }) => {
      if (!alive) return
      // A read that failed keeps the replies an earlier one showed.
      if (failed) setEng((prev) => ({ ...(prev.uri === uri ? prev : { likeCount: 0, likedByMe: false, comments: [] }), uri, loaded: true, failed: true, reading: false, online: prev.uri === uri && prev.online }))
      else setEng({ ...e, uri, loaded: true, failed: false, online })
    })
    return () => {
      alive = false
    }
  }, [uri, viewerDid, live, inSpace, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  // Back online after a read that failed: read it again.
  const nowOnline = useOnline()
  const failedRead = eng.uri === uri && eng.loaded && eng.failed
  useEffect(() => {
    if (nowOnline !== false && failedRead) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [nowOnline])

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
  // Your follow can't be read yet: a gate that needs it says why it waits.
  const followsUnknown =
    known && !gate && !isMine && !!viewerDid && followState !== 'known' && needsViewerEdge(mode) && !isFollowing(ownerDid) && !(mode === 'mutuals' && ownerFollowsViewer === false)
  const allowed = !!viewerDid && !!uri && !live && !inSpace && !blockedOwner && gate
  const ready = !!uri && (live || inSpace || blockedOwner || (known && edgeSettled))
  const reason = allowed || !viewerDid
    ? ''
    : live
      ? RUNNING
      : inSpace
        ? IN_SPACE
        : blockedOwner
          ? BLOCKED
          : !known
            ? ''
            : followsUnknown
              ? FOLLOWS_UNKNOWN[followState] || ''
              : engagementBlockedReason(mode) || LIMITED

  // Until the store has read your likes, the AppView's word on yours stands.
  const unliked = useUnliked()
  const { liked, count: likeCount } = likeCountWithLocal(eng, likes, uri, { known: ownState === 'known', unliked })

  const indexed = new Set(eng.comments.map((c) => c.uri).filter(Boolean))
  // Someone you block from this thread (a reply's More menu) goes at once,
  // before any read again: the store's blocks are the word on yours.
  const blockedSet = graph.allBlocks
  const comments = [...eng.comments.filter((c) => !c.did || c.did === viewerDid || !blockedSet.has(c.did)), ...mine.filter((c) => !c.uri || !indexed.has(c.uri))]

  const toggleLike = useCallback(() => {
    // A like names the owner as its subject; there is none until the item
    // lands. Signed out there is nobody to like it.
    if (!ownerDid || !viewerDid) return
    if (!allowed) {
      pushToast(reason || LIMITED, 'info')
      return
    }
    if (liked) unlike(uri)
    else likeSubject({ subjectUri: uri, subjectDid: ownerDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }, [allowed, reason, liked, uri, ownerDid, viewerDid])

  const reply = useCallback(
    async (raw) => {
      const text = String(raw || '').trim()
      if (!text || busy || !ownerDid || !viewerDid) return false
      if (!allowed) {
        pushToast(reason || LIMITED, 'info')
        return false
      }
      setBusy(true)
      try {
        const res = await postComment({ subjectUri: uri, subjectDid: ownerDid, subjectCollection: FEED_SUBJECT_COLLECTION, text })
        if (!res) return false
        const row = { uri: res.uri || null, text, createdAt: new Date().toISOString(), handle: session?.handle, did: viewerDid }
        keepReply(viewerDid, uri, row)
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

  // The read has landed for this subject; `found` when it held anything at
  // all (proof the AppView answers, hooks/useFriendsAppView).
  const loaded = eng.loaded && eng.uri === uri
  const found = loaded && !eng.failed && ((Number(eng.likeCount) || 0) > 0 || eng.comments.length > 0)
  const failed = loaded && eng.failed
  const readOnline = loaded && eng.online
  const retrying = loaded && !!eng.reading

  return { allowed, ready, reason, mode, isMine, liked, likeCount, comments, busy, toggleLike, reply, loaded, found, failed, readOnline, retry, retrying }
}
