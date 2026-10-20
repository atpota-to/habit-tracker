// useHomeChallenges(uris): the challenges you joined but didn't create, read
// publicly off their owners' PDSes (data-map §2.14; one read each, cached for
// the session), for Friends' groups (hooks/useFriendsGroups). A challenge in
// a space the store doesn't hold can't be read publicly and is left out.
// Home's rail and the check-in summary read theirs as a challenge's page
// does instead (hooks/useJoinedChallenge), group challenges included.
//
//   const byUri = useHomeChallenges(['at://did/…challenge/…'])   // Map uri → { uri, value }
import { useEffect, useState } from 'react'
import { getRecordFromPds } from '../utils/didResolver.js'
import { isSpaceUri } from '../utils/spaceUri.js'

const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/
const cache = new Map() // uri → { uri, value } | null (missing)
const inflight = new Map() // uri → Promise

function read(uri) {
  if (cache.has(uri)) return Promise.resolve(cache.get(uri))
  if (inflight.has(uri)) return inflight.get(uri)
  const m = isSpaceUri(uri) ? null : PUBLIC_URI.exec(uri)
  if (!m) {
    cache.set(uri, null)
    return Promise.resolve(null)
  }
  const p = getRecordFromPds(m[1], m[2], m[3])
    .then((r) => {
      const rec = r ? { uri: r.uri || uri, value: r.value } : null
      cache.set(uri, rec)
      return rec
    })
    // A failed read (offline) is tried again on the next visit.
    .catch(() => null)
    .finally(() => inflight.delete(uri))
  inflight.set(uri, p)
  return p
}

const known = (uris) => new Map(uris.filter((u) => cache.get(u)).map((u) => [u, cache.get(u)]))

export function useHomeChallenges(uris) {
  const key = [...new Set((uris || []).filter(Boolean))].sort().join(' ')
  const [byUri, setByUri] = useState(() => known(key ? key.split(' ') : []))
  useEffect(() => {
    const list = key ? key.split(' ') : []
    setByUri(known(list))
    if (!list.length) return undefined
    let alive = true
    Promise.all(list.map(read)).then(() => {
      if (alive) setByUri(known(list))
    })
    return () => {
      alive = false
    }
  }, [key])
  return byUri
}

export default useHomeChallenges
