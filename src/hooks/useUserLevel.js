import { useEffect, useState } from 'react'
import { loadLevel } from '../services/levelingService.js'
import { supabase } from '../services/supabase.js'

// Another user's level, read from the AppView and cached module-wide so the same
// DID isn't re-fetched across cards. Returns { xp, equippedBadge } or null (not
// yet loaded, no indexed activity, or AppView undeployed). For lists of DIDs
// prefer batching via levelingService.loadLevels; this is for one-off chips.
const cache = new Map() // did -> { xp, equippedBadge } | null

export function primeUserLevels(map) {
  if (!map) return
  for (const [did, val] of map) cache.set(did, val)
}

export function useUserLevel(did) {
  const [level, setLevel] = useState(() => (did && cache.has(did) ? cache.get(did) : null))

  useEffect(() => {
    if (!supabase || !did) return
    if (cache.has(did)) {
      setLevel(cache.get(did))
      return
    }
    let alive = true
    loadLevel(did).then((r) => {
      cache.set(did, r)
      if (alive) setLevel(r)
    })
    return () => {
      alive = false
    }
  }, [did])

  return level
}
