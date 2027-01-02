import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { mayWrite } from '../state/deletionStore.js'
import { fetchHostedGroups } from '../services/hostedGroupsService.js'

const NOTHING = { counts: 'unset', at: null, people: null, groups: [] }

/**
 * The groups on the group host we run (D-68), for the page a moderator or an
 * admin reads them on.
 *
 * Returns `{ status, view, reload }`. `status` is 'wait' until the first
 * answer, 'ready' with the `view` (utils/hostedGroups.js#readHosted), 'denied'
 * when the server says this account is neither, 'elsewhere' when the groups
 * started here are on another's host, and 'failed' when they couldn't be read:
 * never an empty list (architecture rule 9). A read that fails over a list
 * already shown leaves it.
 *
 * It lives in this hook's memory and nowhere on the device. Nothing is read
 * for an account on its way out (architecture rule 17), asked again after the
 * wait.
 */
export function useHostedGroups() {
  const { oauthClient, session } = useAuth()
  const did = session?.did || null
  const [state, setState] = useState({ status: 'wait', view: NOTHING })
  const live = useRef(0)

  const reload = useCallback(async () => {
    if (!did || !mayWrite(did)) return
    const n = (live.current += 1)
    const { ok, error, ...view } = await fetchHostedGroups(oauthClient)
    if (n !== live.current || !mayWrite(did)) return
    if (ok) setState({ status: 'ready', view })
    else if (error === 'NOT_STAFF') setState({ status: 'denied', view: NOTHING })
    else if (error === 'NO_HOST') setState({ status: 'elsewhere', view: NOTHING })
    else setState((s) => (s.status === 'ready' ? s : { status: 'failed', view: NOTHING }))
  }, [oauthClient, did])

  useEffect(() => {
    setState({ status: 'wait', view: NOTHING })
    reload()
    return () => {
      live.current += 1
    }
  }, [reload])

  return { ...state, reload }
}

export default useHostedGroups
