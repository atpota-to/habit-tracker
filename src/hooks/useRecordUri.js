// useRecordUri() — the at-uri a record page is about, from its route.
//
// `/profile/:actor/:nsid/:rkey[/…]` → `at://did/nsid/rkey`, or null while a
// handle in the URL is still resolving to a DID (a shared link may carry one;
// the app itself always writes DIDs). `/space/:authority/:type/:skey/:did/
// :nsid/:rkey[/…]` → the space-form URI (utils/spaceUri.js); every part of it
// is a DID or a key already, so nothing resolves.

import { useParams } from 'react-router-dom'
import { useResolvedDid } from './useResolvedDid.js'
import { recordUri } from '../utils/sheetRoutes.js'

export function useRecordUri() {
  const { actor, nsid, rkey, authority, type, skey, did: spaceDid } = useParams()
  const inSpace = !!authority
  const did = useResolvedDid(inSpace ? undefined : actor)
  if (inSpace) {
    return spaceDid && nsid && rkey ? recordUri(spaceDid, nsid, rkey, { authority, type, skey }) : null
  }
  return did && nsid && rkey ? recordUri(did, nsid, rkey) : null
}

export default useRecordUri
