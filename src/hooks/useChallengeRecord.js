import { useEffect, useState } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { isSpaceUri } from '../utils/spaceUri.js'

const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/

/**
 * A challenge record by at-uri: yours from the store, else (a challenge you
 * joined, or one opened from a link) read publicly off its owner's PDS.
 * Salvaged from `ChallengeDetailSheet` and `ChallengesView` (data-map §7.2).
 *
 * `initial` (a challenge value the caller already holds) is used without a
 * read. A challenge in a space that the store doesn't hold can't be read
 * publicly, so it is missing here.
 *
 * Returns `{ challenge, local, loading, missing }`: `challenge` is `{ uri,
 * value }` or null, `local` whether it came from the store.
 */
export function useChallengeRecord(uri, { initial = null } = {}) {
  const { challenges } = useTrackers()
  const local = (uri && (challenges || []).find((c) => c.uri === uri)) || null
  const hasLocal = !!local
  const [remote, setRemote] = useState(null)
  const [loading, setLoading] = useState(false)
  const [missing, setMissing] = useState(false)

  const given = !!initial
  useEffect(() => {
    setMissing(false)
    if (!uri || hasLocal || given) {
      setRemote(null)
      setLoading(false)
      return undefined
    }
    const m = isSpaceUri(uri) ? null : PUBLIC_URI.exec(uri)
    if (!m) {
      setRemote(null)
      setLoading(false)
      setMissing(true)
      return undefined
    }
    let alive = true
    setLoading(true)
    getRecordFromPds(m[1], m[2], m[3])
      .then((r) => {
        if (!alive) return
        setRemote(r ? { uri: r.uri, value: r.value } : null)
        setMissing(!r)
      })
      .catch(() => {
        if (!alive) return
        setRemote(null)
        setMissing(true)
      })
      .finally(() => alive && setLoading(false))
    return () => {
      alive = false
    }
  }, [uri, hasLocal, given])

  const challenge = local || (initial && uri ? { uri, value: initial } : remote)
  return { challenge, local: hasLocal, loading, missing: !hasLocal && !given && missing }
}
