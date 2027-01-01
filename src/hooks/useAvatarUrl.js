// Resolve a stored blob ref (custom profile avatar/banner) into a public,
// unauthenticated getBlob URL on the owner's PDS, falling back to a plain URL
// (e.g. the Bluesky avatar URL from the session) when there's no custom blob.
// Async resolution (PDS lookup) is cached inside resolveImageUrl. A picture
// imported from Bluesky is the very blob Bluesky's own address shows, so that
// address is used for it: nothing is looked up, and the browser keeps it. Where
// it didn't draw (Bluesky's picture host is down, blocked, or has taken the
// picture away), the blob on the owner's own host is used after all.

import { useEffect, useState, useSyncExternalStore } from 'react'
import { resolveImageUrl, imageCid } from '../utils/images.js'
import { showsBlob } from '../utils/bskyPictures.js'
import { isUndrawn, onUndrawn } from '../utils/undrawnPictures.js'

// `blob` is a raw blob ref (or null); `fallback` is a ready-to-use URL string.
export function useAvatarUrl(did, blob, fallback = null) {
  const failed = () => isUndrawn(fallback)
  const undrawn = useSyncExternalStore(onUndrawn, failed, failed)
  const [url, setUrl] = useState(undrawn ? null : fallback)
  const cid = blob ? imageCid({ image: blob }) : null
  useEffect(() => {
    let alive = true
    if (did && blob && (undrawn || !showsBlob(fallback, cid))) {
      resolveImageUrl(did, { image: blob }).then((u) => alive && setUrl(u || fallback || null))
    } else {
      setUrl(fallback || null)
    }
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [did, cid, fallback, undrawn])
  return url
}
