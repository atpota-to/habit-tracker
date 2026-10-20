// useRecordUri() — the at-uri a record page is about, from its route.
//
// `/profile/:actor/:nsid/:rkey[/…]` → `at://did/nsid/rkey`, or null while a
// handle in the URL is still resolving to a DID (a shared link may carry one;
// the app itself always writes DIDs) or didn't resolve. `/space/:authority/
// :type/:skey/:did/:nsid/:rkey[/…]` → the space-form URI (utils/spaceUri.js);
// every part of it is a DID or a key already, so nothing resolves.
//
// useRecordUriState() is the same with why there is no uri yet: `{ uri,
// status, retry }`, status as hooks/useResolvedDid#useResolvedActor's
// ('ready' | 'resolving' | 'missing' | 'offline' | 'failed'), so a screen
// can say a handle didn't resolve instead of loading forever.

import { useParams } from 'react-router-dom'
import { useResolvedActor } from './useResolvedDid.js'
import { recordUri } from '../utils/permalinks.js'

export function useRecordUriState() {
  const { actor, nsid, rkey, authority, type, skey, did: spaceDid } = useParams()
  const inSpace = !!authority
  const who = useResolvedActor(inSpace ? undefined : actor)
  if (inSpace) {
    const uri = spaceDid && nsid && rkey ? recordUri(spaceDid, nsid, rkey, { authority, type, skey }) : null
    return { uri, status: uri ? 'ready' : 'missing', retry: who.retry }
  }
  const uri = who.did && nsid && rkey ? recordUri(who.did, nsid, rkey) : null
  return { uri, status: uri ? 'ready' : who.status === 'ready' ? 'missing' : who.status, retry: who.retry }
}

export function useRecordUri() {
  return useRecordUriState().uri
}

export default useRecordUri
