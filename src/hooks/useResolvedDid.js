import { useState, useEffect, useCallback, useSyncExternalStore } from 'react'
import { onTheWay } from '../utils/briefMemory.js'
import { resolveHandleToDid } from '../utils/didResolver.js'
import { remoteReadFailure } from '../utils/trackerPage.js'
import { useOnline } from '../state/syncStore.js'

// Resolve an `:actor` route param (a DID, or a handle with or without "@")
// to a DID. useResolvedDid returns the DID, or null while a handle is
// resolving or if it didn't resolve. useResolvedActor says which:
// `{ did, status, retry }` with status 'ready' | 'resolving' | 'missing'
// (the lookup answered without a DID: no account has that handle) |
// 'offline' (no lookup while offline; it resolves once back online) |
// 'failed' (the lookup didn't answer, or hasn't in ten seconds; `retry()` asks
// again, and an answer that comes after all still counts). Resolved
// handles are cached for the session, and a lookup on its way is shared, so a
// route and its screen asking for the same handle make one request. Once one
// of them has the DID they all have it, a route whose own lookup failed too:
// its screen's Try again asks for both.

const cache = new Map() // handle → did
const asking = onTheWay() // handle → Promise<did>
const waiting = new Set() // told when a handle is resolved
const onResolved = (l) => {
  waiting.add(l)
  return () => waiting.delete(l)
}

/** How long a lookup may go without an answer before the screen says it didn't load. */
export const LOOKUP_MS = 10_000

const norm = (a) => String(a || '').trim().replace(/^@/, '')

function lookup(handle) {
  const k = handle.toLowerCase()
  const out = asking.get(k)
  if (out) return out
  const p = resolveHandleToDid(handle).then((d) => {
    if (d && String(d).startsWith('did:')) {
      cache.set(k, d)
      waiting.forEach((l) => l())
    }
    return d
  })
  asking.set(k, p)
  return p
}

export function useResolvedActor(actor) {
  const a = norm(actor)
  const resolved = () => cache.get(a.toLowerCase()) || null
  const known = useSyncExternalStore(onResolved, resolved, resolved)
  const direct = a.startsWith('did:') ? a : known
  const online = useOnline()
  const initial = () => (direct ? { key: a, did: direct, status: 'ready' } : { key: a, did: null, status: a ? 'resolving' : 'missing' })
  const [state, setState] = useState(initial)
  const [nonce, setNonce] = useState(0)

  useEffect(() => {
    if (!a) {
      setState({ key: a, did: null, status: 'missing' })
      return undefined
    }
    if (direct) {
      setState({ key: a, did: direct, status: 'ready' })
      return undefined
    }
    if (!online) {
      setState({ key: a, did: null, status: 'offline' })
      return undefined
    }
    let alive = true
    setState({ key: a, did: null, status: 'resolving' })
    const late = setTimeout(() => setState({ key: a, did: null, status: 'failed' }), LOOKUP_MS)
    lookup(a)
      .then((d) => {
        if (!alive) return
        if (d && String(d).startsWith('did:')) setState({ key: a, did: d, status: 'ready' })
        else setState({ key: a, did: null, status: 'missing' })
      })
      .catch((e) => {
        if (!alive) return
        // An answer of no (the lookup's 400) is missing; no answer waits or asks again.
        const why = remoteReadFailure(e) === 'missing' ? 'missing' : typeof navigator !== 'undefined' && navigator.onLine === false ? 'offline' : 'failed'
        setState({ key: a, did: null, status: why })
      })
      .finally(() => clearTimeout(late))
    return () => {
      alive = false
      clearTimeout(late)
    }
  }, [a, direct, online, nonce])

  const retry = useCallback(() => setNonce((n) => n + 1), [])
  // A render between a change of actor and its effect reads the new one.
  if (state.key !== a) return { ...initial(), retry }
  return { did: state.did, status: state.status, retry }
}

export function useResolvedDid(actor) {
  return useResolvedActor(actor).did
}
