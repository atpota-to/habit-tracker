/*
 * Pictures kept on the device: an entry's photos, covers, faces and banners.
 *
 * They are public, on their owner's host, at com.atproto.sync.getBlob, and a
 * host's answer can't be used twice (a large one sends each ask on to an
 * address good for a minute), so without this every look at a page fetches
 * every picture on it again, and offline there are none.
 *
 *   which     an <img>'s own request for a blob: a GET, no range, nothing that
 *             signs in. The app's own reads (fetch) go by untouched, and so
 *             does a picture in a space, which comes through the backend.
 *   where     a cache of its own, one entry a picture, under whose it is and
 *             which (did and cid) whatever host it came from.
 *   what      a 200 of an image type, at most 2 MB, whose bytes are the ones the
 *             cid names. So an address in somebody's record, which may say any
 *             did and cid, can't put another picture in that one's place.
 *   how long  30 days from when it was fetched, used or not: what a host has
 *             taken down is gone from here by then. At most about 200 pictures
 *             or 50 MB, the ones not looked at for longest going first.
 *
 * It asks with CORS, so that it can read the answer; a host that won't have
 * that is asked again as the page did, and its picture is shown and not kept.
 * Nothing that goes wrong with the cache is ever the page's to notice, and with
 * no room left the whole of it goes: logs and the app come first.
 *
 * src/utils/keptPictures.js has the same name and keys, for the page: to show a
 * picture offline, and to empty all of it when an account leaves the device
 * (docs/design/account-deletion.md §8.1).
 *
 * vite.config.js#oneWorker puts this at the top of sw.js.
 */
/* eslint-env serviceworker */

const PICTURES = 'tracker-pictures-v1'
const BLOB = '/xrpc/com.atproto.sync.getBlob'
const DAY = 24 * 60 * 60 * 1000
const KEEP_MS = 30 * DAY
const MAX_BYTES = 2 * 1000 * 1000
const MOST = 200
const MOST_BYTES = 50 * 1000 * 1000
// How many more are kept, and how much, before they are counted again.
const COUNT_AGAIN = 20
const COUNT_AGAIN_BYTES = 5 * 1000 * 1000

const num = (res, name) => Number(res.headers.get(name)) || 0
// A clock put back is no reason to keep one for longer.
const isOld = (fetched) => !(fetched <= Date.now() && Date.now() - fetched < KEEP_MS)

self.addEventListener('fetch', (event) => {
  const { request } = event
  if (request.method !== 'GET' || request.destination !== 'image' || !request.url.includes(BLOB)) return
  if (request.headers.has('range') || request.headers.has('authorization') || self.registration.waiting) return
  const { pathname, searchParams } = new URL(request.url)
  const [did, cid] = [searchParams.get('did'), searchParams.get('cid')]
  if (pathname === BLOB && did && cid) event.respondWith(orGiveBack(request.url, picture(event, did, cid)))
})

// A new build gets in once this worker has nothing to do
// (src/utils/versionService.js#letIn), so a host that is slow to answer would
// keep it out. One waiting, a picture not answered yet is given back: the
// browser is sent to the same address, and that goes by, as all do from then on.
function orGiveBack(url, answer) {
  let timer
  const back = new Promise((resolve) => {
    const look = () => {
      if (self.registration.waiting) resolve(Response.redirect(url))
      else timer = setTimeout(look, 250)
    }
    timer = setTimeout(look, 250)
  })
  return Promise.race([answer, back]).finally(() => clearTimeout(timer))
}

// An update is a good time to let go of the old ones: they are not only looked
// at when there is a new one to keep.
self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      if (await self.caches.has(PICTURES)) await trim(await self.caches.open(PICTURES))
    })().catch(() => {}),
  )
})

async function picture(event, did, cid) {
  const key = `${BLOB}?did=${encodeURIComponent(did)}&cid=${encodeURIComponent(cid)}`
  const later = (work) => event.waitUntil(work.catch(() => {}))
  // Opened before anything is asked for: a picture on its way when the cache is
  // deleted goes with the one that was, and doesn't make another.
  let cache = null
  let held = null
  try {
    cache = await self.caches.open(PICTURES)
    held = await cache.match(key)
  } catch {}
  if (held && !isOld(num(held, 'x-fetched'))) {
    if (num(held, 'x-used') !== today()) later(useAgain(cache, key, held.clone()))
    return held
  }
  if (held) {
    letGo(held)
    later(cache.delete(key))
  }

  let res
  try {
    // By its address alone: the page's request has headers that would make a
    // browser ask the host's leave first. One that has had its 30 days is asked
    // of the host itself, not taken from what the browser kept of its answer.
    res = await fetch(event.request.url, { mode: 'cors', credentials: 'omit', cache: held ? 'no-cache' : 'default', signal: event.request.signal })
  } catch {
    return fetch(event.request)
  }
  if (cache && mayKeep(res)) later(keepNew(cache, key, cid, res.clone()))
  return res
}

// A picture read from the cache and not shown keeps its room on the device
// after it is deleted, until it is let go of.
const letGo = (res) => void res.body?.cancel().catch(() => {})

const today = () => Math.floor(Date.now() / DAY)

const mayKeep = (res) =>
  res.status === 200 &&
  /^image\//i.test(res.headers.get('content-type') || '') &&
  !/\bno-store\b/i.test(res.headers.get('cache-control') || '') &&
  num(res, 'content-length') <= MAX_BYTES

async function keepNew(cache, key, cid, res) {
  const bytes = await bytesOf(res)
  if (bytes && (await cidOf(bytes)) === cid) await keep(cache, key, bytes, res, Date.now())
}

// An answer's bytes, or nothing for one with more than are kept. Counted as
// they come too: a host needn't say how many there are, and may never stop.
async function bytesOf(res) {
  const reader = res.body.getReader()
  const parts = []
  let size = 0
  for (;;) {
    const { done, value } = await reader.read()
    if (done) return new Blob(parts).arrayBuffer()
    size += value.byteLength
    if (size > MAX_BYTES) return void reader.cancel().catch(() => {})
    parts.push(value)
  }
}

// Once a day, written again to say it was used: when it was fetched stays.
const useAgain = async (cache, key, held) => keep(cache, key, await held.arrayBuffer(), held, num(held, 'x-fetched'))

// The cid of a blob: version 1, raw bytes, their SHA-256, in base32.
async function cidOf(bytes) {
  const sum = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))
  let out = 'b'
  let bits = 0
  let value = 0
  for (const byte of [0x01, 0x55, 0x12, 0x20, ...sum]) {
    value = (value << 8) | byte
    for (bits += 8; bits >= 5; bits -= 5) out += 'abcdefghijklmnopqrstuvwxyz234567'[(value >>> (bits - 5)) & 31]
    value &= (1 << bits) - 1
  }
  return bits ? out + 'abcdefghijklmnopqrstuvwxyz234567'[(value << (5 - bits)) & 31] : out
}

let room = 0
let roomBytes = 0
// The bytes, their type and when: none of the host's other headers.
async function keep(cache, key, bytes, from, fetched) {
  const headers = { 'content-type': from.headers.get('content-type'), 'x-fetched': fetched, 'x-used': today(), 'x-size': bytes.byteLength }
  try {
    await cache.put(key, new Response(bytes, { headers }))
  } catch (e) {
    if (e?.name !== 'QuotaExceededError') return
    // One at a time first: a cache that is held, as this one is, keeps its room.
    for (const old of await cache.keys()) await cache.delete(old)
    await self.caches.delete(PICTURES)
    return
  }
  room -= 1
  roomBytes -= bytes.byteLength
  if (room < 0 || roomBytes < 0) await trim(cache)
}

/** The old ones go, then those not looked at for longest, until the rest are few enough. */
async function trim(cache) {
  room = COUNT_AGAIN
  roomBytes = COUNT_AGAIN_BYTES
  const all = []
  for (const key of await cache.keys()) {
    const res = await cache.match(key)
    if (!res) continue
    all.push({ key, fetched: num(res, 'x-fetched'), used: num(res, 'x-used'), size: num(res, 'x-size') })
    letGo(res)
  }
  all.sort((a, b) => b.used - a.used || b.fetched - a.fetched)
  let count = 0
  let bytes = 0
  for (const { key, fetched, size } of all) {
    const fits = !isOld(fetched) && count < MOST && bytes + size <= MOST_BYTES
    if (!fits) {
      await cache.delete(key)
      continue
    }
    count += 1
    bytes += size
  }
}
