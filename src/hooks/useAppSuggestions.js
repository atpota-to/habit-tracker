import { useEffect, useMemo, useRef, useState } from 'react'
import { readOtherApps, useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { useAuth } from './useAuth.js'
import { suggestionsFrom, trackedSuggestion } from '../utils/appSuggestions.js'

// What was read, per account, for a few minutes: first run's steps and New
// tracker's From another app ask the same thing, and a Back shouldn't read
// six collections again. Memory only; another account reads its own.
const KEEP_MS = 5 * 60 * 1000
let kept = null // { did, at, reads }

/**
 * useAppSuggestions(enabled) → the trackers the account's other apps suggest
 * (D-45; utils/appSuggestions.js), for first run's ideas step and New
 * tracker's From another app. NET, read only, through the store.
 *
 *   status       'idle' | 'loading' | 'ready' | 'failed' | 'offline'
 *   suggestions  what to offer: those with something recent, less what a
 *                live tracker already counts. [] until 'ready', and on a
 *                failure: a read that didn't come back suggests nothing and
 *                is never read as "no other apps" (it is read again when the
 *                device comes back online).
 *
 * @param {boolean} [enabled]
 */
export function useAppSuggestions(enabled = true) {
  const { session } = useAuth()
  const did = session?.did || null
  const online = useOnline()
  const { trackers } = useTrackers()
  const fresh = () => (kept && kept.did === did && Date.now() - kept.at < KEEP_MS ? kept.reads : null)
  const [state, setState] = useState(() => {
    const reads = fresh()
    return reads ? { status: 'ready', reads } : { status: 'idle', reads: null }
  })
  const done = useRef(state.status === 'ready')
  useEffect(() => {
    if (!enabled || !did || done.current) return
    if (online === false) {
      setState((s) => (s.status === 'ready' ? s : { status: 'offline', reads: null }))
      return
    }
    let stale = false
    setState({ status: 'loading', reads: null })
    readOtherApps().then(
      (res) => {
        if (stale) return
        if (!res) {
          setState({ status: 'failed', reads: null })
          return
        }
        done.current = true
        kept = { did, at: Date.now(), reads: res.reads }
        setState({ status: 'ready', reads: res.reads })
      },
      () => {
        if (!stale) setState({ status: 'failed', reads: null })
      },
    )
    return () => {
      stale = true
    }
  }, [enabled, did, online])

  const all = useMemo(() => (state.reads ? suggestionsFrom(state.reads, { now: new Date() }) : []), [state.reads])
  const suggestions = useMemo(() => all.filter((s) => !trackedSuggestion(s, trackers)), [all, trackers])
  return useMemo(() => ({ status: state.status, suggestions }), [state.status, suggestions])
}

export default useAppSuggestions
