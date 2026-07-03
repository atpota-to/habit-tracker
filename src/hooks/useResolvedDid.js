import { useState, useEffect } from 'react'
import { resolveHandleToDid } from '../utils/didResolver.js'

// Resolve an `:actor` route param (a DID or a handle) to a DID. Returns null
// while a handle is resolving or if resolution fails.
export function useResolvedDid(actor) {
  const [did, setDid] = useState(actor && actor.startsWith('did:') ? actor : null)
  useEffect(() => {
    if (!actor) {
      setDid(null)
      return
    }
    if (actor.startsWith('did:')) {
      setDid(actor)
      return
    }
    let alive = true
    setDid(null)
    resolveHandleToDid(actor)
      .then((d) => alive && setDid(d || null))
      .catch(() => alive && setDid(null))
    return () => {
      alive = false
    }
  }, [actor])
  return did
}
