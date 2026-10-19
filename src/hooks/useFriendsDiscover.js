// useFriendsDiscover(active): Discover on Friends (P5.1; data-map §3.4,
// §6.9): public trackers other people made, popular first, each one a
// "Track this too" away.
//
//   { status, items, retry, savedCopy(uri) }
//
// - `status`: 'dark' (the AppView isn't set up: say it's coming online),
//   'loading', 'ready' or 'error' (discoveryService THROWS on a PostgREST
//   error; it is caught here and the screen says so, with Try again).
// - `items` leave out your own trackers and anyone you blocked.
// - `savedCopy(uri)` is your tracker copied from that one, or null: read from
//   the store (each copy names its `source`), so a remount can never offer
//   the same save twice (data-map §3.4).
import { useCallback, useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { isDiscoveryConfigured, loadDiscoverTrackers } from '../services/discoveryService.js'

export function useFriendsDiscover(active = true) {
  const { session } = useAuth()
  const me = session?.did || null
  const { trackers, blocks } = useTrackers()
  const configured = isDiscoveryConfigured()
  const [state, setState] = useState({ status: configured ? 'loading' : 'dark', items: [] })
  const [tick, setTick] = useState(0)

  useEffect(() => {
    if (!active) return undefined
    if (!configured) {
      setState({ status: 'dark', items: [] })
      return undefined
    }
    let alive = true
    setState((s) => ({ status: 'loading', items: s.items }))
    loadDiscoverTrackers({ sort: 'popular', limit: 60 })
      .then((r) => alive && setState({ status: r?.configured === false ? 'dark' : 'ready', items: r?.items || [] }))
      .catch(() => alive && setState({ status: 'error', items: [] }))
    return () => {
      alive = false
    }
  }, [active, configured, tick])

  const blocked = useMemo(() => new Set((blocks || []).map((b) => b.value?.subject).filter(Boolean)), [blocks])
  const items = useMemo(() => state.items.filter((r) => r && r.uri && r.did !== me && !blocked.has(r.did)), [state.items, me, blocked])
  const copies = useMemo(() => {
    const m = new Map()
    for (const t of trackers || []) {
      const src = t.value?.source?.uri
      if (src && !m.has(src)) m.set(src, t)
    }
    return m
  }, [trackers])
  const savedCopy = useCallback((uri) => copies.get(uri) || null, [copies])
  const retry = useCallback(() => setTick((n) => n + 1), [])

  return { status: state.status, items, retry, savedCopy }
}

export default useFriendsDiscover
