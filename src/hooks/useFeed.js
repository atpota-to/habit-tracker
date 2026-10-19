import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { loadGlobalFeed, loadFollowingFeed } from '../services/feedService.js'

/** Items per AppView page. */
export const FEED_PAGE = 40

/**
 * The Global or Following feed from the AppView, paged. Salvaged from
 * `FeedView` (data-map §7.2).
 *
 * - `scope` is 'global' or 'following'; any other scope (e.g. 'discover')
 *   loads nothing.
 * - It refetches when the scope, your DID, your blocks or (for Following)
 *   the people you follow change: your local follows and blocks are in the
 *   key, so a fresh follow or block counts at once.
 * - `loadMore()` reads the page before the last item's `indexedAt` and drops
 *   any item already held (an item can straddle the cursor).
 * - A full page means there is probably an older one (`hasMore`).
 * - An answer for a scope you have since left is dropped.
 *
 * Returns `{ items, loading, loadingMore, hasMore, followingCount, refresh,
 * loadMore }`. `followingCount` is how many accounts the Following scope
 * read (0 means you follow nobody yet). The AppView degrades to empty, so
 * `items` is `[]` while it is dark.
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
  const req = useRef(0)
  const moreBusy = useRef(false)

  const fetchPage = useCallback(
    async (before) => {
      const { followees: fl, blocked: bl } = latest.current
      if (scope === 'global') {
        return { page: await loadGlobalFeed({ viewerDid: did, blockedDids: bl, limit: pageSize, before }) }
      }
      const { items: page, followingCount: n } = await loadFollowingFeed({
        did,
        followees: fl,
        blockedDids: bl,
        limit: pageSize,
        before,
      })
      return { page, followingCount: n }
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
      return
    }
    setLoading(true)
    try {
      const { page, followingCount: n } = await fetchPage(null)
      if (id !== req.current) return
      setItems(page)
      setHasMore(page.length === pageSize)
      if (n != null) setFollowingCount(n)
    } finally {
      if (id === req.current) setLoading(false)
    }
  }, [active, fetchPage, pageSize])

  const loadMore = useCallback(async () => {
    const cursor = items[items.length - 1]?.indexedAt
    if (!active || !cursor || moreBusy.current) return
    const id = req.current
    moreBusy.current = true
    setLoadingMore(true)
    try {
      const { page } = await fetchPage(cursor)
      if (id !== req.current) return
      setItems((prev) => {
        const seen = new Set(prev.map((i) => i.id))
        return [...prev, ...page.filter((i) => !seen.has(i.id))]
      })
      setHasMore(page.length === pageSize)
    } finally {
      moreBusy.current = false
      setLoadingMore(false)
    }
  }, [active, items, fetchPage, pageSize])

  useEffect(() => {
    refresh()
  }, [refresh])

  return { items, loading, loadingMore, hasMore, followingCount, refresh, loadMore }
}
