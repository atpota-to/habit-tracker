// The pictures the service worker keeps (public/sw-pictures.js: entries'
// photos, covers, faces and banners, all public, for 30 days at most), as the
// page needs them: to show one whose host can't be asked, and to let go of them.
//
// One cache holds the pictures every account here has looked at, each under
// whose it is and which. So it isn't any one account's: it goes whole when one
// signs out, is forgotten or is deleted (docs/design/account-deletion.md §8.1),
// and the accounts still here fetch what they look at again.

const PICTURES = 'tracker-pictures-v1'
const ANSWER_MS = 3 * 1000

const inTime = (p) => {
  let timer
  const late = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new Error('The cache didn’t answer')), ANSWER_MS)
  })
  return Promise.race([p, late]).finally(() => clearTimeout(timer))
}
const any = () => typeof caches !== 'undefined' && !!caches

/**
 * The address of a picture this device holds, or null. It is on the app's own
 * host, where there is nothing: only the worker answers it, from what it keeps.
 */
export async function keptPictureUrl(did, cid) {
  if (!any() || !navigator.serviceWorker?.controller) return null
  const key = `/xrpc/com.atproto.sync.getBlob?did=${encodeURIComponent(did)}&cid=${encodeURIComponent(cid)}`
  try {
    // Looked for before it is opened, which would make it.
    if (!(await inTime(caches.has(PICTURES)))) return null
    return (await inTime((await caches.open(PICTURES)).keys(key))).length ? key : null
  } catch {
    return null
  }
}

// One at a time first: a cache deleted whole keeps its room on the device for
// as long as the worker, or a page, still holds it.
async function empty() {
  if (!(await caches.has(PICTURES))) return
  const cache = await caches.open(PICTURES)
  await Promise.all((await cache.keys()).map((key) => cache.delete(key)))
}

/** Lets go of all of them. Resolves true once none is left, looked for after. */
export async function forgetPictures() {
  if (!any()) return true
  try {
    // Twice, since a picture asked for meanwhile makes the cache again.
    for (let i = 0; i < 2; i++) {
      await inTime(empty()).catch(() => {})
      await inTime(caches.delete(PICTURES))
      if (!(await inTime(caches.has(PICTURES)))) return true
    }
    return false
  } catch (e) {
    // A browser that lets this page have no caches has kept none.
    return e?.name === 'SecurityError'
  }
}

/**
 * Something else wouldn't fit on the device: the pictures make way. Resolves
 * true when that made room, so it is worth trying again.
 */
export async function makeRoom() {
  try {
    return any() && (await inTime(caches.has(PICTURES))) && (await forgetPictures())
  } catch {
    return false
  }
}

// About what a whole build takes.
const BUILD_BYTES = 4 * 1000 * 1000

/** A build that couldn't be installed: the pictures make way where it was for want of room. */
export async function makeRoomForBuild() {
  try {
    if (!any() || !(await inTime(caches.has(PICTURES)))) return
    const cache = await caches.open(PICTURES)
    try {
      await cache.put('/room', new Response(new Uint8Array(BUILD_BYTES)))
    } catch (e) {
      if (e?.name === 'QuotaExceededError') await forgetPictures()
    }
    await cache.delete('/room')
  } catch {
    /* no cache, or none that answers */
  }
}
