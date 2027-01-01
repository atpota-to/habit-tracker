// useFriendsDiscover(active, { search, kind, sort }): Discover on Friends
// (P5.1; data-map §3.4, §6.9): public trackers other people made, each one
// a "Track this too" away.
//
//   { status, items, hasMore, loadingMore, loadMore, retry, savedCopy(uri) }
//
// - `search` matches the tracker's name (the AppView's `ilike`; debounced
//   here so each keystroke doesn't ask); `kind` is one of
//   utils/friendsProfile.js#DISCOVER_KINDS (the AppView narrows by kind of
//   record, the four number kinds, and a form from a workout (its record's
//   entryMode), are told apart here); `sort` is 'popular'
//   (most saved first) or 'recent' (newest first).
// - `status`: 'dark' (the AppView isn't set up: say it's coming online),
//   'offline' (no connection: say so), 'loading', 'ready' or 'error'
//   (discoveryService THROWS on a PostgREST error; it is caught here and the
//   screen says so, with Try again). A ready answer with rows proves the
//   AppView is live (hooks/useFriendsAppView); an empty one doesn't.
// - `loadMore()` asks for a longer list (the service has no cursor, so the
//   limit grows a page at a time); `hasMore` while the last answer was full.
// - `items` leave out your own trackers, anyone you blocked and anyone who
//   blocked you (hooks/useChallengeBlocks: a blocked pair never sees each
//   other, CLAUDE.md Moderation). Until that is known it is loading, and an
//   error when it couldn't be read.
// - `savedCopy(uri)` is your tracker copied from that one, or null: read from
//   the store (each copy names its `source`), so a remount can never offer
//   the same save twice (data-map §3.4).
import { useCallback, useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { isDiscoveryConfigured, loadDiscoverTrackers } from '../services/discoveryService.js'
import { DISCOVER_KINDS, matchesKind } from '../utils/friendsProfile.js'
import { markAppViewLive } from './useFriendsAppView.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'

export const DISCOVER_PAGE = 60
const SEARCH_DELAY = 300

export function useFriendsDiscover(active = true, { search = '', kind = 'all', sort = 'popular' } = {}) {
  const { session } = useAuth()
  const me = session?.did || null
  const { trackers } = useTrackers()
  const online = useOnline()
  const offline = online === false
  const configured = isDiscoveryConfigured()
  const [state, setState] = useState({ status: configured ? 'loading' : 'dark', items: [], limit: DISCOVER_PAGE, key: '' })
  const [tick, setTick] = useState(0)

  // The search waits for a pause in the typing.
  const term = String(search || '').trim()
  const [query, setQuery] = useState(term)
  useEffect(() => {
    if (term === query) return undefined
    const t = setTimeout(() => setQuery(term), SEARCH_DELAY)
    return () => clearTimeout(t)
  }, [term, query])

  const substrate = (DISCOVER_KINDS.find((k) => k.value === kind) || DISCOVER_KINDS[0]).substrate
  const order = sort === 'recent' ? 'recent' : 'popular'
  const key = `${query}|${substrate}|${order}`
  // How long a list is asked for; a new question starts from one page again.
  const [more, setMore] = useState({ key, limit: DISCOVER_PAGE })
  const limit = more.key === key ? more.limit : DISCOVER_PAGE

  useEffect(() => {
    if (!active) return undefined
    if (!configured) {
      setState({ status: 'dark', items: [], limit, key })
      return undefined
    }
    if (offline) {
      setState((s) => ({ ...s, status: s.items.length && s.key === key ? 'ready' : 'offline' }))
      return undefined
    }
    let alive = true
    setState((s) => ({ ...s, status: s.key === key && s.items.length ? 'ready' : 'loading', items: s.key === key ? s.items : [] }))
    loadDiscoverTrackers({ kind: substrate, search: query, sort: order, limit })
      .then((r) => {
        if (!alive) return
        const items = r?.items || []
        if (items.length) markAppViewLive()
        setState({ status: r?.configured === false ? 'dark' : 'ready', items, limit, key })
      })
      .catch(() => alive && setState({ status: 'error', items: [], limit, key }))
    return () => {
      alive = false
    }
  }, [active, configured, offline, tick, key, query, substrate, order, limit])

  // Yours (fresh from a tap) and who blocked you.
  const { blocked, known, failed: blocksFailed, busy, retry: askBlocks } = useChallengeBlocks(me)
  const status = state.status === 'ready' && !known ? (blocksFailed && !busy ? 'error' : 'loading') : state.status
  const items = useMemo(
    () => (known ? state.items.filter((r) => r && r.uri && r.did !== me && !blocked.has(r.did) && matchesKind(r, kind)) : []),
    [state.items, me, known, blocked, kind],
  )
  const copies = useMemo(() => {
    const m = new Map()
    for (const t of trackers || []) {
      const src = t.value?.source?.uri
      if (src && !m.has(src)) m.set(src, t)
    }
    return m
  }, [trackers])
  const savedCopy = useCallback((uri) => copies.get(uri) || null, [copies])
  const retry = useCallback(() => {
    askBlocks()
    setTick((n) => n + 1)
  }, [askBlocks])
  const hasMore = status === 'ready' && state.key === key && state.items.length >= state.limit
  // Asked for a longer list that hasn't landed yet.
  const loadingMore = state.key === key && limit > state.limit && status !== 'error'
  const loadMore = useCallback(() => {
    if (!hasMore || loadingMore) return
    setMore({ key, limit: limit + DISCOVER_PAGE })
  }, [hasMore, loadingMore, key, limit])

  return { status, items, hasMore, loadingMore, loadMore, retry, savedCopy, searching: term !== query }
}

export default useFriendsDiscover
