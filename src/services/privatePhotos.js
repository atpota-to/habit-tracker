// Photos on an entry in a space (D-48). Nothing public serves one: the backend
// reads it from its owner's host as the signed-in person
// (backend/api/spaces/blob.js, NET), and it is held here as an object URL, the
// newest KEEP of them, until the account leaves (resetPrivatePhotos). Offline
// there is none, and the photo's words stand in for it.
import { imageCid } from '../utils/images.js'

const KEEP = 60
const urls = new Map() // `<space> <did> <cid>` → Promise<object URL>

const revoke = (p) => p.then((u) => URL.revokeObjectURL(u)).catch(() => {})

/** An object URL for a stored photo in `space`, or null when it names none. Rejects when it can't be read; asking again then tries again. */
export function privatePhotoUrl(oauthClient, space, did, img) {
  const cid = imageCid(img)
  if (!space || !did || !cid || !oauthClient?.spaceBlob) return Promise.resolve(null)
  const key = `${space} ${did} ${cid}`
  let p = urls.get(key)
  if (p) urls.delete(key) // the newest asked for goes last
  else {
    p = oauthClient.spaceBlob(space, did, cid).then((blob) => URL.createObjectURL(blob))
    p.catch(() => urls.get(key) === p && urls.delete(key))
  }
  urls.set(key, p)
  for (const [k, old] of urls) {
    if (urls.size <= KEEP) break
    urls.delete(k)
    revoke(old)
  }
  return p
}

/** The account left: let go of every one. */
export function resetPrivatePhotos() {
  for (const p of urls.values()) revoke(p)
  urls.clear()
}
