// Bluesky's picture host gives any public picture at a few sizes, under an
// address the picture's owner and content spell out, which a browser may keep
// for a week. An account's own host gives only the file as it was uploaded, and
// Bluesky's hosts give that through a signed address of its own each time, so
// it is fetched whole again at every launch.
//
//   smallPicture('https://<name>.host.bsky.network/xrpc/com.atproto.sync.getBlob?did=…&cid=…')
//     'https://cdn.bsky.app/img/feed_thumbnail/plain/<did>/<cid>'
//   smallFace('https://cdn.bsky.app/img/avatar/plain/<did>/<cid>')
//     'https://cdn.bsky.app/img/avatar_thumbnail/plain/<did>/<cid>'
//   showsBlob('https://cdn.bsky.app/img/avatar/plain/<did>/<cid>', '<cid>')   true
//
// Pure.

const PICTURES = 'https://cdn.bsky.app/img/'

/**
 * A picture on one of Bluesky's own hosts, at most 1000 px on its long edge:
 * the address to draw it small from, given its getBlob address. Null for a
 * picture on any other host: who reads it is between the reader and that host,
 * and no one else is told.
 */
export function smallPicture(url) {
  let u
  try {
    u = new URL(url)
  } catch {
    return null
  }
  if (u.protocol !== 'https:' || !u.hostname.endsWith('.host.bsky.network') || u.pathname !== '/xrpc/com.atproto.sync.getBlob') return null
  const did = u.searchParams.get('did') || ''
  const cid = u.searchParams.get('cid') || ''
  // A record is someone else's words: only what names one blob goes in a path.
  if (!/^did:[a-z]+:[\w.:%-]+$/.test(did) || !/^[a-z0-9]+$/i.test(cid)) return null
  return `${PICTURES}feed_thumbnail/plain/${did}/${cid}`
}

/**
 * A Bluesky avatar at 128 px, for a face drawn small: the address profiles
 * carry is the 1000 px one. Null for any other address.
 */
export function smallFace(url) {
  const large = `${PICTURES}avatar/`
  return String(url || '').startsWith(large) ? `${PICTURES}avatar_thumbnail/${url.slice(large.length)}` : null
}

/** Is this address (Bluesky's, or another AppView's) a picture of the blob `cid`? They end in what they show. */
export function showsBlob(url, cid) {
  return !!cid && String(url || '').replace(/@[a-z]+$/, '').endsWith(`/${cid}`)
}
