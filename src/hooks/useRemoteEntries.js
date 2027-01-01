// useRemoteEntries(did, trackerUri, { space, enabled }): someone else's
// entries for one tracker, for the figures its page works out read only
// (RemoteTracker's metric tiles, P8.2, D-26; the signed-out public page too).
//
//   const { entries, status, busy, retry } = useRemoteEntries(did, uri, { space, enabled })
//   status: 'idle' | 'loading' | 'ready' | 'offline' | 'failed' | 'partial'
//   entries: [{ uri, cid, rkey, value }] in byEntryTime order, [] until ready
//
// A public tracker's entries are read off its owner's PDS with a plain
// fetch (no store, no agent, so it works signed out): their whole `…entry`
// collection, kept in memory for the last person read
// (services/theirEntries.js), so another of their trackers, or this one
// again, has its entries from the first render and reads again behind once
// they are a minute old. A history too long to read whole says 'partial'
// rather than work a figure out of part of it. One in a
// space is never on a public endpoint: signed in it reads that member's repo
// through the backend's space credential (spaceService#readAcrossMembers, as
// hooks/useSpaceRecord does), and a member's server that didn't answer is
// 'partial'; signed out it stays 'idle' (no session holds a credential).
//
// It stays 'idle' and reads nothing without `did` and `trackerUri`, or when
// `enabled` is false (RemoteTracker reads only for a record carrying
// metrics). What it has read it keeps, as useRemoteRecord does: offline it
// starts no read ('offline' until it has one), coming back online reads
// again without blanking, and a failed or partial re-read leaves the
// entries shown. A retry keeps the failed state on screen with `busy` set,
// so the Try again that asked keeps focus. A read that didn't finish is
// never an empty history (architecture rule 9).
import { useCallback, useEffect, useState } from 'react'
import { TRACKER_COLLECTIONS, byEntryTime } from '../services/trackerService.js'
import { keptTheirEntries, loadTheirEntries, rowOf, theirEntriesAreNew } from '../services/theirEntries.js'
import { readAcrossMembers } from '../services/spaceService.js'
import { useOnline } from '../state/syncStore.js'
import { useAuth } from './useAuth.js'
import { useSignedOut } from './useSignedOut.js'

const NONE = Object.freeze([])

/** Every entry of one tracker in its owner's public repo: { entries, partial }. */
const readPublic = (did, trackerUri) =>
  loadTheirEntries(did).then(({ byTracker, partial }) => ({ entries: byTracker.get(trackerUri) || NONE, partial }))

/** The same in a space, through the backend: that one member's repo. */
async function readSpace(oauthClient, space, did, trackerUri) {
  const coll = TRACKER_COLLECTIONS.entry
  const out = await readAcrossMembers(oauthClient, space, [coll], { dids: [did] })
  const entries = (out?.records || [])
    .filter((r) => r && r.did === did && (r.collection || coll) === coll && r.value?.tracker === trackerUri)
    .map(rowOf)
    .sort(byEntryTime)
  return { entries, partial: !!out?.partial }
}

export function useRemoteEntries(did, trackerUri, { space = null, enabled = true } = {}) {
  const online = useOnline()
  const { oauthClient } = useAuth()
  const signedOut = useSignedOut()
  // Only a space read goes through the session; a public one never re-reads for it.
  const client = space ? oauthClient : null
  const key = `${did || ''}|${trackerUri || ''}|${space || ''}`
  // A space needs a session; signed out there is nothing it can read.
  const idle = !enabled || !did || !trackerUri || (!!space && signedOut)
  const kept = idle || space ? null : keptTheirEntries(did, trackerUri)
  const [state, setState] = useState({ entries: NONE, status: 'idle', busy: false, key })
  const [nonce, setNonce] = useState(0)
  useEffect(() => {
    if (idle) {
      setState({ entries: NONE, status: 'idle', busy: false, key })
      return undefined
    }
    const held = (s) => s.key === key && s.status === 'ready'
    if (kept) setState((s) => (held(s) ? s : { entries: kept, status: 'ready', busy: false, key }))
    // Read a moment ago, with another of their trackers or by this page; a Try again always asks.
    if (kept && !nonce && theirEntriesAreNew(did)) return undefined
    if (!online) {
      setState((s) => (held(s) ? s : { entries: NONE, status: 'offline', busy: false, key }))
      return undefined
    }
    let alive = true
    const blip = (s) => s.key === key && (s.status === 'failed' || s.status === 'partial')
    setState((s) => (held(s) ? s : blip(s) ? { ...s, busy: true } : { entries: NONE, status: 'loading', busy: false, key }))
    const read = space ? readSpace(client, space, did, trackerUri) : readPublic(did, trackerUri)
    read
      .then((r) => {
        if (!alive) return
        if (r.partial) setState((s) => (held(s) ? { ...s, busy: false } : { entries: NONE, status: 'partial', busy: false, key }))
        else setState({ entries: r.entries, status: 'ready', busy: false, key })
      })
      .catch(() => {
        if (!alive) return
        setState((s) => (held(s) ? { ...s, busy: false } : { entries: NONE, status: 'failed', busy: false, key }))
      })
    return () => {
      alive = false
    }
    // `key` stands for did, trackerUri and space.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, idle, online, nonce, client])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  // Entries read for another tracker (the page was reused) are never shown.
  const read = state.key === key && (state.status !== 'idle' || idle)
  const current = read ? state : kept ? { entries: kept, status: 'ready', busy: false } : { entries: NONE, status: idle ? 'idle' : 'loading', busy: false }
  return { entries: current.entries, status: current.status, busy: !!current.busy, retry }
}

export default useRemoteEntries
