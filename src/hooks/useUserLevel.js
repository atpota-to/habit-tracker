import { useCallback, useEffect, useState } from 'react'
import { loadLevel } from '../services/levelingService.js'
import { supabase } from '../services/supabase.js'

// Another user's level, read from the AppView and cached module-wide so the same
// DID isn't re-fetched across cards. For lists of DIDs prefer batching via
// levelingService.loadLevels; this is for one-off chips and a profile's
// Badges tab.
//
//   const { level, loading, failed, retrying, retry } = useUserLevel(did)
//
// `level` is { xp, equippedBadge }, or null (not loaded yet, no indexed
// activity, or the AppView undeployed). `loading` is true until the read for
// `did` has answered; `failed` says it came back with an error (offline, the
// AppView not answering), which is never cached: `retry()` reads it again
// (`retrying` while it does), and so does the next mount.
const cache = new Map() // did -> { xp, equippedBadge } | null

export function primeUserLevels(map) {
  if (!map) return
  for (const [did, val] of map) cache.set(did, val)
}

export function useUserLevel(did) {
  const [state, setState] = useState(() => ({ did, failed: false }))
  const [nonce, setNonce] = useState(0)
  const cached = !!did && cache.has(did)

  useEffect(() => {
    if (!supabase || !did || cache.has(did)) return undefined
    let alive = true
    let failed = false
    // Try again keeps the failure on screen (its button busy) until the read lands.
    setState((prev) => (prev.did === did && prev.failed ? { ...prev, reading: true } : { did, failed: false, reading: true }))
    loadLevel(did, {
      onError: () => {
        failed = true
      },
    }).then((r) => {
      if (!failed) cache.set(did, r)
      if (alive) setState({ did, failed, reading: false })
    })
    return () => {
      alive = false
    }
  }, [did, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])

  const mine = state.did === did ? state : { did, failed: false }
  const level = cached ? cache.get(did) : null
  const failed = !cached && !!mine.failed
  const loading = !!supabase && !!did && !cached && !failed
  return { level, loading, failed, retrying: failed && !!mine.reading, retry }
}
