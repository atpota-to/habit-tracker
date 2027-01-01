// useBskyGraph(active): who you follow and block on Bluesky as it stands now,
// for the places that ask about counting them here (D-36): first run's
// profile step, Settings' sheet, and Friends (D-56, hooks/useFriendsBluesky).
//
//   const { status, read, retry } = useBskyGraph(active, { keep })
//
// status  'checking'     still reading
//         'found'        `read` is { follows, blocks, here }, one of the lists
//                        with someone in it
//         'none'         you follow and block nobody there
//         'failed'       a list couldn't be read (never taken for "none")
//         'unavailable'  the AppView can't count Bluesky's lists yet
//                        (services/bskyGraphService.js#accountsHere), so
//                        nobody is offered them
//
// Read once per account and kept for five minutes, so Back and Next, or the
// sheet opened twice, never read a long list again; `keep` (ms) takes an
// older reading, for a page that is opened often and only suggests (Friends).
// Coming back online after a failure reads again. `useGraphOffered(active)`
// is only the last question: may Settings show its row.
import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useOnline } from '../state/syncStore.js'
import { accountsHere, readBskyList } from '../services/bskyGraphService.js'

const KEEP_MS = 5 * 60 * 1000
const kept = new Map() // DID → { at, result }
const reading = new Map() // DID → promise

function readGraph(did, keep = KEEP_MS) {
  const had = kept.get(did)
  if (had && Date.now() - had.at < keep) return Promise.resolve(had.result)
  if (reading.has(did)) return reading.get(did)
  const p = (async () => {
    // Asked first: with no answer there is nothing to offer, and no list to read.
    if (!(await accountsHere([]))) return { status: 'unavailable', read: null }
    const [follows, blocks] = await Promise.all([readBskyList(did, 'follow'), readBskyList(did, 'block')])
    if (!follows.length && !blocks.length) return { status: 'none', read: { follows, blocks, here: [] } }
    const here = await accountsHere([...follows, ...blocks])
    return here ? { status: 'found', read: { follows, blocks, here } } : { status: 'unavailable', read: null }
  })()
    .then((result) => {
      if (result.status !== 'unavailable') kept.set(did, { at: Date.now(), result })
      return result
    })
    .catch(() => ({ status: 'failed', read: null }))
    .finally(() => reading.delete(did))
  reading.set(did, p)
  return p
}

export function useBskyGraph(active = true, { keep = KEEP_MS } = {}) {
  const { session } = useAuth()
  const online = useOnline()
  const did = session?.did || null
  const [state, setState] = useState({ did: null, status: 'checking', read: null })
  const [nonce, setNonce] = useState(0)
  const mine = state.did === did ? state : { status: 'checking', read: null }
  // An AppView that couldn't say may be back, so Try again asks it too.
  const settled = mine.status === 'found' || mine.status === 'none'
  useEffect(() => {
    if (!active || !did || settled) return undefined
    if (online === false) {
      setState({ did, status: 'failed', read: null })
      return undefined
    }
    let alive = true
    setState((s) => (s.did === did && s.status === 'checking' ? s : { did, status: 'checking', read: null }))
    readGraph(did, keep).then((r) => alive && setState({ did, ...r }))
    return () => {
      alive = false
    }
    // `settled` is read as the effect runs: only these ask again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [active, did, online, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  return { status: mine.status, read: mine.read, retry }
}

let offered = false
/** Can the AppView count Bluesky's lists here? False until it has said so. */
export function useGraphOffered(active = true) {
  const online = useOnline()
  const [yes, setYes] = useState(offered)
  useEffect(() => {
    if (!active || yes || online === false) return undefined
    let alive = true
    accountsHere([]).then((here) => {
      if (!here) return
      offered = true
      if (alive) setYes(true)
    })
    return () => {
      alive = false
    }
  }, [active, yes, online])
  return yes
}

export default useBskyGraph
