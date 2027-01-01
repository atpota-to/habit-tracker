// The feedback board and one of its discussions, for the screens (D-61):
// the store's reads joined by the pure model (utils/feedback.js).
//
//   useFeedback()               the board: its state, the items, who you are to it
//   useFeedbackItem(did, rkey)  one discussion and its replies
//   useFeedbackAccess(role)     whether this sign-in may write feedback, and
//                               the trip to the account's server that adds it
import { useCallback, useEffect, useMemo } from 'react'
import { FEEDBACK_OWNER_DID, FEEDBACK_WRITES } from '../constants/feedback.js'
import { loadFeedback, loadFeedbackItem, loadMoreFeedback, loadThread, useFeedbackState } from '../state/feedbackStore.js'
import { useOnline } from '../state/syncStore.js'
import { boardOf, canSee, feedbackUri, threadOf } from '../utils/feedback.js'
import { useAuth } from './useAuth.js'
import { useWriteAccess } from './useWriteAccess.js'

/** How old a read may be before a page that opens reads again behind what it shows. */
const STALE_MS = 60 * 1000

export function useFeedback() {
  const entry = useFeedbackState()
  const { session } = useAuth()
  const me = session?.did || null
  const online = useOnline()

  useEffect(() => {
    if (!me) return
    loadFeedback().then((read) => {
      if (read?.status === 'ready' && read.loadedAt && Date.now() - read.loadedAt > STALE_MS) loadFeedback({ force: true })
    })
  }, [me, online])

  const { space, kinds, items, moderation, moderators, members, role } = useMemo(() => boardOf(entry, { me, ownerDid: FEEDBACK_OWNER_DID }), [entry, me])
  const retry = useCallback(() => loadFeedback({ force: true }), [])

  return {
    // 'loading' until the board's record is known, then 'ready' (with `space`
    // null where its owner hasn't made it), else 'error' or 'offline'.
    status: entry.status === 'idle' ? 'loading' : entry.status,
    space,
    kinds,
    items,
    moderation,
    moderators,
    members,
    me,
    role,
    isOwner: role === 'owner',
    isModerator: !!role,
    partial: entry.partial,
    refreshing: entry.refreshing,
    hasMore: !!entry.cursor,
    loadingMore: entry.loadingMore,
    more: loadMoreFeedback,
    retry,
  }
}

export function useFeedbackItem(did, rkey) {
  const board = useFeedback()
  const entry = useFeedbackState()
  const uri = feedbackUri(did, rkey)
  const open = board.status === 'ready' && !!board.space

  useEffect(() => {
    if (!open) return
    loadFeedbackItem(did, rkey)
    loadThread(uri)
  }, [open, did, rkey, uri])

  const found = board.items.find((i) => i.uri === uri) || null
  const item = found && canSee(found, { isModerator: board.isModerator }) ? found : null
  const extra = entry.extra[uri]
  const thread = entry.threads[uri]
  const replies = useMemo(() => threadOf(entry, board, uri, { me: board.me }), [entry, board.moderation, board.moderators, board.role, board.me, uri])

  // 'loading' · 'ready' · 'missing' (no such feedback, or hidden from you) ·
  // 'closed' (the board isn't open) · 'error' · 'offline'.
  let status
  if (board.status !== 'ready') status = board.status
  else if (!board.space) status = 'closed'
  else if (item) status = 'ready'
  else if (found) status = 'missing'
  else if (!extra || extra.status === 'loading') status = 'loading'
  else status = extra.status === 'ready' ? 'missing' : extra.status

  const retry = useCallback(() => {
    if (!open) return loadFeedback({ force: true })
    return Promise.all([loadFeedbackItem(did, rkey, { force: true }), loadThread(uri, { force: true })])
  }, [open, did, rkey, uri])
  const retryThread = useCallback(() => loadThread(uri, { force: true }), [uri])

  return {
    ...board,
    uri,
    item,
    status,
    replies,
    thread: {
      status: thread?.status || 'loading',
      partial: !!thread?.partial,
      capped: !!thread?.capped,
      refreshing: !!thread?.refreshing,
      retry: retryThread,
    },
    retry,
  }
}

/**
 * Whether this sign-in may write what `role` writes (everyone: feedback,
 * replies and votes; a moderator's and the owner's records on top), as
 * hooks/useWriteAccess.js answers: `{ allowed, asking, error, ask }`. Sign-in
 * asks for none of it, so the first press that needs it opens the sheet that
 * explains the trip (screens/feedback/AllowSheet.jsx).
 */
export function useFeedbackAccess(role, { returnPath } = {}) {
  const needs = useMemo(
    () => [...FEEDBACK_WRITES.everyone, ...(role ? FEEDBACK_WRITES.moderator : []), ...(role === 'owner' ? FEEDBACK_WRITES.owner : [])],
    [role],
  )
  return useWriteAccess(needs, { returnPath })
}
