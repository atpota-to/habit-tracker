import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { mayWrite } from '../state/deletionStore.js'
import { fetchUsage } from '../services/usageService.js'

const FRESH_MS = 60_000
// The last answer, for whom and when, so a tile's own page opens on what the
// Admin page just read. In memory only: a reload asks again.
let kept = { did: null, usage: null, at: 0 }

/**
 * How much the app is used (D-69), for the admins' pages.
 *
 * Returns `{ status, usage, reload }`. `status` is 'wait' until the first
 * answer, 'ready' with `usage` (utils/usage.js#readUsage), 'denied' when the
 * server says this account isn't an admin, 'off' where the database hasn't
 * sql/040 yet, and 'failed' when it couldn't be read: never a page of zeros
 * (architecture rule 9). A read that fails over figures already shown leaves
 * them. Nothing is read for an account on its way out (rule 17).
 */
export function useUsage() {
  const { oauthClient, session } = useAuth()
  const did = session?.did || null
  const held = kept.did === did ? kept.usage : null
  const [state, setState] = useState({ status: held ? 'ready' : 'wait', usage: held })
  const live = useRef(0)

  const reload = useCallback(async () => {
    if (!did || !mayWrite(did)) return
    const n = (live.current += 1)
    const r = await fetchUsage(oauthClient)
    if (n !== live.current || !mayWrite(did)) return
    if (r.ok) {
      kept = { did, usage: r.usage, at: Date.now() }
      setState({ status: 'ready', usage: r.usage })
    } else if (r.error === 'NOT_ADMIN' || r.error === 'NOT_SET_UP') {
      kept = { did: null, usage: null, at: 0 }
      setState({ status: r.error === 'NOT_ADMIN' ? 'denied' : 'off', usage: null })
    } else setState((s) => (s.status === 'ready' ? s : { status: 'failed', usage: null }))
  }, [oauthClient, did])

  useEffect(() => {
    const had = kept.did === did && kept.usage
    setState({ status: had ? 'ready' : 'wait', usage: had || null })
    if (!had || Date.now() - kept.at > FRESH_MS) reload()
    return () => {
      live.current += 1
    }
  }, [reload, did])

  return { ...state, reload }
}

export default useUsage
