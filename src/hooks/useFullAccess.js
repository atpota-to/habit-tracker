import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { mayWrite } from '../state/deletionStore.js'
import { fetchAccess, saveAccess } from '../services/accessService.js'
import { readSupportStatus } from './useSupportInfo.js'

/**
 * People with full access (D-55), for the page an admin keeps the list on.
 *
 * Returns `{ status, people, anisota, reload, set }`. `status` is 'wait' until
 * the first answer, 'ready' with the list, 'denied' when the server says this
 * account isn't an admin, and 'failed' when it couldn't be read: never an
 * empty list (architecture rule 9). A read that fails over a list already
 * shown leaves it. `set(did, role)` writes one person (null takes them off)
 * and resolves to '' or the server's word for why not; what it answers is the
 * list as it now stands.
 *
 * It lives in this hook's memory and nowhere on the device. Nothing is read or
 * written for an account on its way out (architecture rule 17), asked again
 * after each wait.
 */
export function useFullAccess() {
  const { oauthClient, session } = useAuth()
  const did = session?.did || null
  const [state, setState] = useState({ status: 'wait', people: [], anisota: null })
  const live = useRef(0)

  const take = useCallback((r) => {
    if (r.ok) setState({ status: 'ready', people: r.people, anisota: r.anisota })
    else if (r.error === 'NOT_ADMIN') setState({ status: 'denied', people: [], anisota: null })
    else setState((s) => (s.status === 'ready' ? s : { ...s, status: 'failed' }))
  }, [])

  // Only the newest answer is kept: a read begun before a write never lands over it.
  const reload = useCallback(async () => {
    if (!did || !mayWrite(did)) return
    const n = (live.current += 1)
    const r = await fetchAccess(oauthClient)
    if (n === live.current && mayWrite(did)) take(r)
  }, [oauthClient, did, take])

  useEffect(() => {
    setState({ status: 'wait', people: [], anisota: null })
    reload()
    return () => {
      live.current += 1
    }
  }, [reload])

  const set = useCallback(
    async (who, role) => {
      if (!did || !mayWrite(did)) return 'SIGNED_OUT'
      const n = (live.current += 1)
      const r = await saveAccess(oauthClient, who, role)
      if (!mayWrite(did)) return 'SIGNED_OUT'
      // Who stops being an admin here may no longer see the list, though the
      // answer to that last change still has it.
      if (n === live.current && (r.ok || r.error === 'NOT_ADMIN')) take(r.ok && who === did && role !== 'admin' ? { ok: false, error: 'NOT_ADMIN' } : r)
      // Your own: Settings' row and your support go by the status, read again.
      if (r.ok && who === did) readSupportStatus(oauthClient, { force: true })
      return r.ok ? '' : r.error
    },
    [oauthClient, did, take],
  )

  return { ...state, reload, set }
}

export default useFullAccess
