// usePeopleActor(actor): a profile route's `:actor` (a DID, or a handle with
// or without "@") as `{ did, status }`, where status is 'ready', 'resolving'
// or 'missing' (the handle didn't resolve: deleted, mistyped, or offline).
// hooks/useResolvedDid can't tell "still resolving" from "failed"; a profile
// page has to, so it can say the person can't be found instead of loading
// forever. Resolved handles are cached for the session.
import { useEffect, useState } from 'react'
import { resolveHandleToDid } from '../utils/didResolver.js'

const cache = new Map() // handle → did

const norm = (a) => String(a || '').trim().replace(/^@/, '')

export function usePeopleActor(actor) {
  const a = norm(actor)
  const direct = a.startsWith('did:') ? a : cache.get(a.toLowerCase()) || null
  const [state, setState] = useState(() => (direct ? { key: a, did: direct, status: 'ready' } : { key: a, did: null, status: a ? 'resolving' : 'missing' }))

  useEffect(() => {
    if (!a) {
      setState({ key: a, did: null, status: 'missing' })
      return undefined
    }
    if (direct) {
      setState({ key: a, did: direct, status: 'ready' })
      return undefined
    }
    let alive = true
    setState({ key: a, did: null, status: 'resolving' })
    resolveHandleToDid(a)
      .then((d) => {
        if (!alive) return
        if (d && String(d).startsWith('did:')) {
          cache.set(a.toLowerCase(), d)
          setState({ key: a, did: d, status: 'ready' })
        } else setState({ key: a, did: null, status: 'missing' })
      })
      .catch(() => alive && setState({ key: a, did: null, status: 'missing' }))
    return () => {
      alive = false
    }
  }, [a, direct])

  // A render between a change of actor and its effect reads the new one.
  if (state.key !== a) return direct ? { did: direct, status: 'ready' } : { did: null, status: a ? 'resolving' : 'missing' }
  return { did: state.did, status: state.status }
}

export default usePeopleActor
