// useSpaceRecord(uri): someone else's record in a space, for a page that
// shows it read only (RemoteTracker's space case, plan P6.10).
//
//   const { status, reason, record, busy, retry, open } = useSpaceRecord(uri)
//   status: 'idle' | 'loading' | 'ready' | 'unavailable' | 'confirm'
//   'confirm' (reason 'confirm'): a record in a group that isn't one of yours
//          and that you haven't said to open this session
//          (spaceStore#spaceLinkState). Nothing has been read: reading it
//          tells whoever runs the group who you are, so the page asks first,
//          as the group's own page does (SPACE_COPY.openUnknown), and
//          `open()` says to (spaceStore#confirmSpaceLink), then reads.
//          `retry()` doesn't read while it asks.
//   reason (when unavailable): 'unsupported' | 'personal' | 'offline' |
//          'refused' | 'signin' | 'signedout' | 'missing' | 'partial' |
//          'error', or a refusal's own code ('not-member', 'deleted',
//          'deactivated', 'scope', 'app-refused', 'version', 'unknown-host':
//          constants/spaces.js#REFUSAL_CODES; utils/spacesView.js#remoteSpaceWhy
//          words each)
//   record: { uri, cid, did, rkey, collection, value } once ready
//
// A permissioned record is never on a public endpoint, so it can't be read
// the way a public tracker is (hooks/useRemoteRecord). Another member's repo
// in a space needs a space credential, which the backend holds: this reads
// through it (spaceService#readAcrossMembers, the BFF's POST /spaces/read),
// asking for that one member's repo and that one collection. It doesn't try
// at all where it can't work: spaces off for this account ('unsupported',
// checked before the confirm, so a group link never asks 'Open this group?'
// where nothing could open it), someone else's personal space (only its
// owner is ever in it), offline, or signed out (P6.19: no session holds a
// credential, and the space store never starts, so it says so at once
// rather than waiting on it). Where the space store's check got no answer
// (not supported, no reason: offline at launch, a server error) that is no
// "off": it says it couldn't be read ('error'), and `retry()` asks the
// store to check again (spaceStore#refreshSpaces).
//
// What it has read it keeps, as useRemoteRecord does: going offline only
// stops a read from starting (the page stays as it was), coming back online
// reads again without blanking it, and a failed or partial re-read (a blip,
// a member's server that didn't answer) leaves the record shown. Only a
// read that answers without it (gone) or a refusal takes it away. A failure
// is a refusal only when it is one (spaceReadReason): a lapsed sign-in says
// sign in again, not "you aren't a member". `retry()` reads again after a
// blip ('error', 'partial'), keeping the answer on screen with `busy` set
// so the Try again that asked keeps focus.
import { useCallback, useEffect, useState } from 'react'
import { readAcrossMembers } from '../services/spaceService.js'
import { confirmSpaceLink, refreshSpaces, spaceLinkState, useSpaces } from '../state/spaceStore.js'
import { useSync } from '../state/syncStore.js'
import { SPACE_TYPES, isAppSpaceType } from '../constants/spaces.js'
import { parseSpaceUri } from '../utils/spaceUri.js'
import { spaceReadReason } from '../utils/spacesView.js'
import { useAuth } from './useAuth.js'
import { useSignedOut } from './useSignedOut.js'

const IDLE = { status: 'idle', reason: null, record: null, forUri: null }

export function useSpaceRecord(uri) {
  const p = parseSpaceUri(uri)
  const { oauthClient, session } = useAuth()
  const sp = useSpaces()
  const { online } = useSync()
  const signedOut = useSignedOut()
  const myDid = session?.did || null
  const known = sp.status === 'ready' || sp.status === 'unsupported'
  const space = p?.spaceUri || null

  // Why not to try at all, decided before any read.
  let skip = null
  if (!p || !p.did || !p.collection || !p.rkey) skip = 'missing'
  else if (signedOut) skip = 'signedout'
  else if (!known) skip = 'wait'
  // No answer from the spaces check isn't spaces off: 'unknown' (offline,
  // it waits for the connection, as below).
  else if (!sp.supported || !oauthClient?.readSpace) skip = sp.reason == null && !!oauthClient?.readSpace ? (online ? 'unknown' : 'offline') : 'unsupported'
  // Another app's kind of space: the backend reads only this app's three.
  else if (!isAppSpaceType(p.type)) skip = 'app-refused'
  else if (p.type === SPACE_TYPES.personal && p.authority !== myDid) skip = 'personal'
  else if (spaceLinkState(space, sp) === 'confirm') skip = 'confirm'
  else if (!online) skip = 'offline'

  const [state, setState] = useState(IDLE)
  const [nonce, setNonce] = useState(0)
  const key = skip ? `skip:${skip}:${uri}` : `${uri}`
  useEffect(() => {
    // What this page already read for this uri stays through a wait, a
    // re-check, going offline and a re-read.
    const held = (s) => s.status === 'ready' && s.forUri === uri && !!s.record
    if (skip === 'wait' || skip === 'offline') {
      setState((s) =>
        held(s) ? s : skip === 'wait' ? { status: 'loading', reason: null, record: null, forUri: uri } : { status: 'unavailable', reason: 'offline', record: null, forUri: uri },
      )
      return undefined
    }
    if (skip) {
      setState({ status: skip === 'confirm' ? 'confirm' : 'unavailable', reason: skip === 'unknown' ? 'error' : skip, record: null, forUri: uri })
      return undefined
    }
    let alive = true
    const blip = (s) => s.status === 'unavailable' && s.forUri === uri && (s.reason === 'error' || s.reason === 'partial')
    setState((s) => (held(s) ? s : blip(s) ? { ...s, busy: true } : { status: 'loading', reason: null, record: null, forUri: uri }))
    readAcrossMembers(oauthClient, space, [p.collection], { dids: [p.did] })
      .then((out) => {
        if (!alive) return
        const rec = (out?.records || []).find((r) => r && r.did === p.did && r.rkey === p.rkey && (r.collection || p.collection) === p.collection && r.value)
        if (rec) setState({ status: 'ready', reason: null, record: { ...rec, uri: rec.uri || uri, collection: rec.collection || p.collection }, forUri: uri })
        // A member's server that didn't answer isn't an absence.
        else if (out?.partial || out?.truncated) setState((s) => (held(s) ? s : { status: 'unavailable', reason: 'partial', record: null, forUri: uri }))
        else setState({ status: 'unavailable', reason: 'missing', record: null, forUri: uri })
      })
      .catch((e) => {
        if (!alive) return
        const reason = spaceReadReason(e)
        // A blip keeps what was read; a refusal or a lapsed sign-in doesn't.
        setState((s) => (reason === 'error' && held(s) ? s : { status: 'unavailable', reason, record: null, forUri: uri }))
      })
    return () => {
      alive = false
    }
    // `key` stands for the uri and the reason not to read.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, oauthClient, nonce])
  const retry = useCallback(() => {
    // The spaces check didn't answer: ask it again; its answer reads or asks.
    if (skip === 'unknown') refreshSpaces().catch(() => {})
    setNonce((n) => n + 1)
  }, [skip])
  // Said to open it: this session, its group's records are read.
  const open = useCallback(() => {
    if (space) confirmSpaceLink(space)
  }, [space])

  // A record held for another uri (the page was reused) is never shown.
  const current = state.forUri === uri || state.status === 'idle' ? state : IDLE
  return { ...current, busy: !!current.busy, retry, open }
}

export default useSpaceRecord
