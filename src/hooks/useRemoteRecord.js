import { useCallback, useEffect, useState } from 'react'
import { getRecordFromPds } from '../utils/didResolver.js'
import { remoteReadFailure } from '../utils/trackerPage.js'
import { useOnline } from '../state/syncStore.js'

/**
 * Someone else's record, read publicly off its owner's PDS: `{ record,
 * status, busy, retry }` with `status` 'idle' | 'loading' | 'ready' |
 * 'offline' | 'missing' | 'failed' and `record` the `{ did, uri, cid, value }`
 * read (null until ready). Salvaged from `RecordView` (data-map §7.2).
 *
 * It stays 'idle' (and reads nothing) without all three of `did`, `nsid` and
 * `rkey`, when `enabled` is false (say, the store already holds the record),
 * and for a record in a space (`space` set): a permissioned record is never
 * on a public endpoint, so there is nothing to fetch.
 *
 * 'missing' is an answer (the PDS says there is no such record, or the
 * owner's account can't be found: utils/trackerPage.js#remoteReadFailure);
 * 'failed' is a read that didn't answer (a network error, a server error),
 * which `retry()` reads again. What it has read it keeps, as useSpaceRecord does:
 * offline it doesn't start a read ('offline' until it has one), coming back
 * online reads again without blanking it, and a failed re-read leaves it
 * shown. A retry keeps the failed state on screen with `busy` set, so the
 * Try again that asked keeps focus.
 */
export function useRemoteRecord(did, nsid, rkey, { enabled = true, space = null } = {}) {
  const online = useOnline()
  const key = `${did || ''}|${nsid || ''}|${rkey || ''}`
  const [state, setState] = useState({ record: null, status: 'idle', busy: false, key })
  const [nonce, setNonce] = useState(0)
  useEffect(() => {
    if (!enabled || space || !did || !nsid || !rkey) {
      setState({ record: null, status: 'idle', busy: false, key })
      return undefined
    }
    const held = (s) => s.key === key && s.status === 'ready' && !!s.record
    if (!online) {
      setState((s) => (held(s) ? s : { record: null, status: 'offline', busy: false, key }))
      return undefined
    }
    let alive = true
    setState((s) => (held(s) ? s : s.key === key && s.status === 'failed' ? { ...s, busy: true } : { record: null, status: 'loading', busy: false, key }))
    getRecordFromPds(did, nsid, rkey)
      .then((r) => {
        if (alive) setState(r ? { record: r, status: 'ready', busy: false, key } : { record: null, status: 'missing', busy: false, key })
      })
      .catch((e) => {
        if (!alive) return
        // An answer of no (no such record, no such account) is gone; no answer is a retry.
        const gone = remoteReadFailure(e) === 'missing'
        setState((s) => (gone ? { record: null, status: 'missing', busy: false, key } : held(s) ? s : { record: null, status: 'failed', busy: false, key }))
      })
    return () => {
      alive = false
    }
  }, [key, did, nsid, rkey, enabled, space, online, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  // A record read for another address (the page was reused) is never shown.
  const current = state.key === key ? state : { record: null, status: 'idle', busy: false }
  return { record: current.record, status: current.status, busy: !!current.busy, retry }
}
