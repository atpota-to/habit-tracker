import { useEffect, useState } from 'react'
import { getRecordFromPds } from '../utils/didResolver.js'

/**
 * Someone else's record, read publicly off its owner's PDS: `{ record,
 * status }` with `status` 'idle' | 'loading' | 'ready' | 'missing' and
 * `record` the `{ did, uri, cid, value }` read (null until ready). Salvaged
 * from `RecordView` (data-map §7.2).
 *
 * It stays 'idle' (and reads nothing) without all three of `did`, `nsid` and
 * `rkey`, when `enabled` is false (say, the store already holds the record),
 * and for a record in a space (`space` set): a permissioned record is never
 * on a public endpoint, so there is nothing to fetch. A failed or empty read
 * is 'missing'.
 */
export function useRemoteRecord(did, nsid, rkey, { enabled = true, space = null } = {}) {
  const [state, setState] = useState({ record: null, status: 'idle' })
  useEffect(() => {
    if (!enabled || space || !did || !nsid || !rkey) {
      setState({ record: null, status: 'idle' })
      return undefined
    }
    let alive = true
    setState({ record: null, status: 'loading' })
    getRecordFromPds(did, nsid, rkey)
      .then((r) => {
        if (alive) setState({ record: r || null, status: r ? 'ready' : 'missing' })
      })
      .catch(() => {
        if (alive) setState({ record: null, status: 'missing' })
      })
    return () => {
      alive = false
    }
  }, [did, nsid, rkey, enabled, space])
  return state
}
