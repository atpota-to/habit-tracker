import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { loadGlobalFeed, loadFollowingFeed } from '../services/feedService.js'
import { ownRecordsNow } from './useOwnRecords.js'

/** Items per AppView page. */
export const FEED_PAGE = 40

/**
 * May an older page follow this one? The feed's own word when it gives one
 * (the Following feed's `hasMore`), else a full page (the Global feed).
 */
export function pageHasMore(page, more, pageSize = FEED_PAGE) {
  return typeof more === 'boolean' ? more : (page || []).length === pageSize
}

/**
 * The Global or Following feed from the AppView, paged. Salvaged from
 * `FeedView` (data-map §7.2).
 *
 * - `scope` is 'global' or 'following'; any other scope (e.g. 'discover')
 *   loads nothing.
 * - It refetches when the scope, your DID, your blocks or (for Following)
 *   the people you follow change: your local follows and blocks are in the
 *   key, so a fresh follow or block counts at once.
 * - `loadMore()` reads the page before the last item's `cursor` (its indexed_at and uri) and drops
 *   any item already held (an item can straddle the cursor).
 * - A full page means there is probably an older one (`hasMore`); the
 *   Following feed says so itself (feedService#loadFollowingFeed's
 *   `hasMore`), since a row that leaves the feed between its two reads can
 *   make a page one short without it being the last.
 * - An answer for a scope you have since left is dropped.
 *
 * Returns `{ items, loading, loadingMore, hasMore, followingCount, refresh,
 * loadMore, settled }`. `followingCount` is how many accounts the Following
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
 */
export function useFeed(scope = 'global', { pageSize = FEED_PAGE } = {}) {
  const { session } = useAuth()
  const did = session?.did || null
  const { follows, blocks } = useTrackers()
  const followees = (follows || []).map((f) => f.value?.subject).filter(Boolean)
  const blocked = (blocks || []).map((b) => b.value?.subject).filter(Boolean)
  const active = scope === 'global' || scope === 'following'
  const followKey = scope === 'following' ? followees.join(',') : ''
  const blockKey = blocked.join(',')

  // The latest lists, read when a page is fetched (the keys above decide when).
  const latest = useRef({ followees, blocked })
  latest.current = { followees, blocked }

  const [items, setItems] = useState([])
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
    async (before, onError) => {
      const { followees: fl, blocked: bl } = latest.current
      // Your blocks are the whole outgoing half only once the store has loaded them.
      const localOutgoing = ownRecordsNow() === 'known'
      if (scope === 'global') {
        return { page: await loadGlobalFeed({ viewerDid: did, blockedDids: bl, localOutgoing, limit: pageSize, before, onError }) }
      }
      const { items: page, followingCount: n, hasMore: more } = await loadFollowingFeed({
        did,
        followees: fl,
        blockedDids: bl,
        localOutgoing,
        limit: pageSize,
        before,
        onError,
      })
      return { page, followingCount: n, more }
    },
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [scope, did, pageSize, followKey, blockKey],
  )

  const refresh = useCallback(async () => {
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
      const { page, followingCount: n, more } = await fetchPage(null, () => {
        failedRead = true
      })
      if (id !== req.current) return
      // A failed read keeps what was shown (a refresh that didn't come back).
      setItems((prev) => (failedRead && prev.length ? prev : page))
      setHasMore((prev) => (failedRead ? prev : pageHasMore(page, more, pageSize)))
      if (n != null) setFollowingCount(n)
      setFailed(failedRead)
    } finally {
      if (id === req.current) {
        setLoading(false)
        setSettledScope(scope)
      }
    }
  }, [active, fetchPage, pageSize, scope])

  const loadMore = useCallback(async () => {
    const cursor = items[items.length - 1]?.cursor
    if (!active || !cursor || moreBusy.current) return
    const id = req.current
    moreBusy.current = true
    setLoadingMore(true)
    let failedPage = false
    try {
      const { page, more } = await fetchPage(cursor, () => {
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
      setHasMore(pageHasMore(page, more, pageSize))
    } finally {
      moreBusy.current = false
      setLoadingMore(false)
    }
  }, [active, items, fetchPage, pageSize])

  useEffect(() => {
    refresh()
  }, [refresh])

  // Back online after a first page that failed: read it again.
  const { online } = useSync()
  const failedNow = settledScope === scope && failed
  useEffect(() => {
    if (online !== false && failedNow) refresh()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  return { items, loading, loadingMore, hasMore, followingCount, refresh, loadMore, settled: settledScope === scope, failed: settledScope === scope && failed, moreFailed: settledScope === scope && moreFailed }
}
