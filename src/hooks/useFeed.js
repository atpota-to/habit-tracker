import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { blocks, keepFollowing, keptFollowing, loadGlobalFeed, loadFollowingFeed, loadUserFeed } from '../services/feedService.js'
import { ownBlockRead } from './useOwnRecords.js'

/** Items per AppView page. */
export const FEED_PAGE = 40

/** What a page of Following answers for: the viewer, who they follow and who they block (feedService#keptFollowing). */
export const followingKey = (did, graph) => [did, graph.follows.join(','), graph.blocks.join(',')].join(' ')

/**
 * The Global or Following feed from the AppView, or your own, paged. Salvaged from
 * `FeedView` (data-map §7.2).
 *
 * - `scope` is 'global', 'following' or 'own' (your own public entries, for
 *   You); any other scope (e.g. 'discover') loads nothing.
 * - It refetches when the scope, your DID, your blocks or (for Following)
 *   the people you follow change: your local follows and blocks are in the
 *   key, so a fresh follow or block counts at once.
 * - `loadMore()` reads on from the last item held and drops any item already
 *   held.
 * - A full page means there is probably an older one (`hasMore`).
 * - An answer for a scope you have since left is dropped.
 *
 * Returns `{ items, loading, loadingMore, hasMore, followingCount, refresh,
 * loadMore, heldAt, settled }`. `refresh` (a Try again, a pull) also asks again who
 * blocked whom. `followingCount` is how many accounts the Following
 * scope read (0 means you follow nobody yet). The AppView degrades to empty,
 * so `items` is `[]` while it is dark. `settled` is true once a read for the
 * current scope has come back (a switch of scope starts over; a refresh of
 * the same scope keeps it), so a screen can show its loading state rather
 * than the last scope's items or an empty page that is only a guess.
 * `failed` is true when the last first-page read didn't come back (the
 * AppView answered with an error); a failed refresh keeps the items it had.
 * `moreFailed` is the same for the last older page: it keeps `hasMore`, so
 * `loadMore()` can try that page again. Coming back online after a failed
 * first page reads it again by itself.
 *
 * `strip` is Home's: who logged what, and no more (no likes, replies or
 * supporters, so nothing of it goes on a card). It opens with the first page
 * of Following as it was last read, by Home or by Friends, while you still
 * follow and block the same people and it is known who blocked you (an answer
 * two minutes old at most, as for every feed), and reads it again behind it.
 * `heldAt` is when that page was read, until this one's own first read has come
 * back; then null.
 */
export function useFeed(scope = 'global', { pageSize = FEED_PAGE, strip = false } = {}) {
  const { session } = useAuth()
  const did = session?.did || null
  // Everyone you follow or block who uses this app (D-36).
  const { graph } = useTrackers()
  const followees = graph.follows
  const active = scope === 'global' || scope === 'following' || (scope === 'own' && !!did)
  const followKey = scope === 'following' ? followees.join(',') : ''
  const blockKey = graph.blocks.join(',')

  // The latest lists, read when a page is fetched (the keys above decide when).
  const latest = useRef({ followees })
  latest.current = { followees }

  const keepKey = scope === 'following' ? followingKey(did, graph) : null
  const [held] = useState(() => {
    const kept = strip && keepKey ? keptFollowing(keepKey) : null
    const out = kept && blocks.now('incoming', did)
    // Less whoever turned out since to have blocked you.
    return out ? { at: kept.at, items: kept.items.filter((i) => !out.has(i.actorDid)) } : null
  })
  const [heldAt, setHeldAt] = useState(held?.at ?? null)
  const [items, setItems] = useState(held?.items || [])
  const [loading, setLoading] = useState(active)
  const [loadingMore, setLoadingMore] = useState(false)
  const [hasMore, setHasMore] = useState(false)
  const [followingCount, setFollowingCount] = useState(0)
  const [settledScope, setSettledScope] = useState(null)
  const [failed, setFailed] = useState(false)
  const [moreFailed, setMoreFailed] = useState(false)
  const req = useRef(0)
  const moreBusy = useRef(false)

  const fetchPage = useCallback(
    async (before, onError, again = false) => {
      const { followees: fl } = latest.current
      // Your blocks are the whole outgoing half only once the store has loaded them.
      const { blockedDids: bl, localOutgoing } = ownBlockRead()
      if (scope === 'global') {
        return { page: await loadGlobalFeed({ viewerDid: did, blockedDids: bl, localOutgoing, limit: pageSize, before, again, onError }) }
      }
      if (scope === 'own') {
        return { page: await loadUserFeed({ did, viewerDid: did, blockedDids: bl, localOutgoing, limit: pageSize, before, again, onError }) }
      }
      const { items: page, followingCount: n } = await loadFollowingFeed({
        did,
        followees: fl,
        blockedDids: bl,
        localOutgoing,
        limit: pageSize,
        before,
        again,
        strip,
        onError,
      })
      return { page, followingCount: n }
    },
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [scope, did, pageSize, strip, followKey, blockKey],
  )

  const read = useCallback(async (again) => {
    const id = ++req.current
    if (!active) {
      setItems([])
      setHasMore(false)
      setLoading(false)
      setFailed(false)
      setSettledScope(scope)
      return
    }
    setLoading(true)
    setMoreFailed(false)
    let failedRead = false
    try {
      const { page, followingCount: n } = await fetchPage(
        null,
        () => {
          failedRead = true
        },
        again,
      )
      if (id !== req.current) return
      // A failed read keeps what was shown (a refresh that didn't come back).
      setItems((prev) => (failedRead && prev.length ? prev : page))
      setHasMore((prev) => (failedRead ? prev : page.length >= pageSize))
      if (n != null) setFollowingCount(n)
      setFailed(failedRead)
      if (keepKey && !failedRead) keepFollowing(keepKey, page)
    } finally {
      if (id === req.current) {
        setLoading(false)
        setSettledScope(scope)
        setHeldAt(null)
      }
    }
  }, [active, fetchPage, keepKey, pageSize, scope])
  const refresh = useCallback(() => read(true), [read])

  const loadMore = useCallback(async () => {
    const last = items[items.length - 1]
    if (!active || !last?.indexedAt || moreBusy.current) return
    const id = req.current
    moreBusy.current = true
    setLoadingMore(true)
    let failedPage = false
    try {
      const { page } = await fetchPage(last, () => {
        failedPage = true
      })
      if (id !== req.current) return
      // A page that didn't come back keeps hasMore, to be asked for again.
      setMoreFailed(failedPage)
      if (failedPage) return
      setItems((prev) => {
        const seen = new Set(prev.map((i) => i.id))
        return [...prev, ...page.filter((i) => !seen.has(i.id))]
      })
      setHasMore(page.length >= pageSize)
    } finally {
      moreBusy.current = false
      setLoadingMore(false)
    }
  }, [active, items, fetchPage, pageSize])

  useEffect(() => {
    read(false)
  }, [read])

  // Back online after a first page that failed: read it again.
  const online = useOnline()
  const failedNow = settledScope === scope && failed
  useEffect(() => {
    if (online !== false && failedNow) refresh()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  return { items, loading, loadingMore, hasMore, followingCount, refresh, loadMore, heldAt, settled: settledScope === scope, failed: settledScope === scope && failed, moreFailed: settledScope === scope && moreFailed }
}
