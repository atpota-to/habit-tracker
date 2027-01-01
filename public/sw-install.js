/*
 * A new build's files, asked for several at a time.
 *
 * Workbox's install asks for a file, waits for it, keeps it, then asks for the
 * next: about a round trip a file, and the boot screen is up meanwhile
 * (src/utils/updateGate.js). Here the next few files it will want are asked
 * for while it is at the one before, so each is there, or on its way, when it
 * gets to it.
 *
 * Only the asking is done here. What is in the cache already, what each file
 * is kept under, the hash the entry is held to, and that one bad answer ends
 * the whole install, are still Workbox's: nothing in this file writes to the
 * cache, so an install that is cut short leaves what it always left, whole
 * files under their own names, and the next one goes on from there.
 *
 * Files come side by side, so the order they are asked in no longer says that
 * the page is as old as the entry after it. So the page is held to this
 * build's stamp (vite.config.js#buildStamp), and every answer to being a file:
 * a 200, from where it was asked, and no web page where a script was wanted.
 *
 * A first install asks for its files as it always did, one by one: the page
 * that is open is loading the same ones, over the same line.
 *
 * vite.config.js#oneWorker puts this at the top of sw.js, and `thisBuild` with
 * it: `stamp`, and `files`, the very list it gives Workbox.
 */
/* eslint-env serviceworker */

const AT_ONCE = 6

self.addEventListener('install', () => {
  if (!self.registration.active) return
  const ask = self.fetch
  const { files, stamp } = self.thisBuild

  const get = async ({ url, revision, integrity }) => {
    const res = await ask.call(self, new Request(url, { integrity, cache: revision ? 'reload' : 'default', credentials: 'same-origin' }))
    const page = url.endsWith('.html')
    const isPage = /\btext\/html\b/i.test(res.headers.get('content-type') || '')
    if (res.status !== 200 || res.redirected || isPage !== page) throw new Error(`${url} isn't there: ${res.status}`)
    if (page && !(await res.clone().text()).includes(`"${stamp}"`)) throw new Error(`${url} is another build's`)
    return res
  }

  const all = new Map() // address -> file
  let wanted = [] // those not asked for yet, in the order Workbox will
  const coming = new Map() // address -> its answer, until Workbox has it
  const askFor = (file) => {
    wanted = wanted.filter((f) => f !== file)
    const answer = get(file)
    answer.catch(() => {}) // Workbox hears of it in its turn
    coming.set(file.url, answer)
    return answer
  }
  const askAhead = () => {
    while (coming.size < AT_ONCE && wanted.length) askFor(wanted[0])
    if (!coming.size) self.fetch = ask // nothing more to hand over
  }

  const looked = (async () => {
    const cache = await self.caches.open(`workbox-precache-v2-${self.registration.scope}`)
    const held = new Set((await cache.keys()).map((r) => r.url))
    for (const file of files) {
      const url = new URL(file.url, self.location.href).href
      if (all.has(url)) continue
      all.set(url, { ...file, url })
      const key = new URL(url)
      if (file.revision) key.searchParams.set('__WB_REVISION__', file.revision)
      if (!held.has(key.href)) wanted.push(all.get(url))
    }
    askAhead()
  })()
  looked.catch(() => {})

  // What Workbox's install calls, until it has the last of them.
  self.fetch = async (request, options) => {
    await looked
    const file = all.get(request.url)
    if (!file) return ask.call(self, request, options)
    const res = await (coming.get(file.url) || askFor(file))
    coming.delete(file.url)
    askAhead()
    return res
  }
})
