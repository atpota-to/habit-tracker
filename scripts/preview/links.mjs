// The public index of links' fake (every run has it; D-68): who follows the
// sample account on Bluesky, which posts mention it, and what else names it,
// asked at LINK_INDEX_URL as the app asks (services/linkIndex.js).
//
//   sampleLinks(now)   the records, the same ones for the same `now`: about
//                      three new followers every two days for 200 days, a
//                      mention every few, a follow in another app, a
//                      verification, and a block and a list, which the app
//                      must never offer
//   makeLinkNet(…)     answers /links and /links/all about the sample account,
//                      as the real index does (the newest first, `limit` at
//                      most 100, a cursor while there is more), and hands
//                      anything else to the net under it (the feedback board's,
//                      the people's)
//
// --links <mode>: `error`, it answers 502; `none`, it knows of nothing.
import { LINK_INDEX_URL } from '../../src/constants/links.js'
import { LINK_SOURCES } from '../../src/utils/linkSources.js'
import { tidFrom } from '../../src/utils/tid.js'

export const LINK_MODES = ['error', 'none']
const INDEX_HOST = new URL(LINK_INDEX_URL).host
const DAY = 24 * 60 * 60 * 1000
const B32 = 'abcdefghijklmnopqrstuvwxyz234567'

// A small generator of its own, so that the fixture's other draws stay as they are.
function draws(seed) {
  let x = seed >>> 0
  return () => {
    x = (Math.imul(x, 1664525) + 1013904223) >>> 0
    return x / 2 ** 32
  }
}

/** The records that name the sample account: `[{ did, collection, path, rkey, ms }]`, the newest first. */
export function sampleLinks(now) {
  const next = draws(68)
  const stranger = () => `did:plc:${Array.from({ length: 24 }, () => B32[Math.floor(next() * 32)]).join('')}`
  const end = now.getTime()
  const midnight = new Date(now).setHours(0, 0, 0, 0)
  const out = []
  const add = (source, ms, did = stranger()) => {
    if (ms <= end) out.push({ did, collection: source.collection, path: source.path || source.linkPath, rkey: tidFrom(ms * 1000, 7), ms })
  }
  const [followers, mentions] = LINK_SOURCES
  const fans = Array.from({ length: 5 }, stranger)
  for (let off = 200; off >= 0; off--) {
    const day = midnight - off * DAY
    const at = () => day + Math.floor((7 + next() * 14) * 60 * 60 * 1000)
    for (let n = Math.floor(next() * 4); n > 0; n--) add(followers, at())
    if (next() < 0.3) add({ ...mentions, path: mentions.paths[next() < 0.8 ? 0 : 1] }, at(), fans[Math.floor(next() * fans.length)])
    if (off % 17 === 0) add({ collection: 'sh.tangled.graph.follow', path: '.subject' }, at())
  }
  // Today always has one that has come.
  add(followers, end - 90 * 60 * 1000)
  add({ collection: 'app.bsky.graph.verification', path: '.subject' }, end - 61 * DAY)
  add({ collection: 'app.bsky.graph.block', path: '.subject' }, end - 30 * DAY)
  add({ collection: 'app.bsky.graph.listitem', path: '.subject' }, end - 31 * DAY)
  return out.sort((a, b) => b.ms - a.ms)
}

const answer = (body, status = 200) => ({
  status,
  contentType: 'application/json',
  headers: { 'access-control-allow-origin': '*', 'cache-control': 'no-store' },
  body: JSON.stringify(body),
})

/** The index's answers about `did`, over whatever net the run has (`under`). `rows`: sampleLinks'. */
export function makeLinkNet({ rows, did, mode = null, under = null }) {
  const held = (url, resourceType) => !!under?.held(url, resourceType)
  const find = (actor) => under?.find(actor) || null
  function handle(url, resourceType) {
    if (url.host !== INDEX_HOST || url.searchParams.get('target') !== did) return under?.handle(url, resourceType) || null
    if (mode === 'error') return answer({ error: 'InternalServerError', message: 'The index did not answer (preview --links error)' }, 502)
    const known = mode === 'none' ? [] : rows
    if (url.pathname === '/links') {
      const q = url.searchParams
      const all = known.filter((r) => r.collection === q.get('collection') && r.path === q.get('path'))
      const limit = Math.max(1, Math.min(100, Number(q.get('limit')) || 16))
      const from = Number(q.get('cursor')) || 0
      const page = all.slice(from, from + limit).map(({ did: who, collection, rkey }) => ({ did: who, collection, rkey }))
      return answer({ total: all.length, linking_records: page, cursor: from + limit < all.length ? String(from + limit) : null })
    }
    if (url.pathname === '/links/all') {
      const links = {}
      for (const r of known) {
        const at = ((links[r.collection] ||= {})[r.path] ||= { records: 0, who: new Set() })
        at.records++
        at.who.add(r.did)
      }
      for (const paths of Object.values(links)) for (const [p, x] of Object.entries(paths)) paths[p] = { records: x.records, distinct_dids: x.who.size }
      return answer({ links })
    }
    return answer({ error: 'NotFound' }, 404)
  }
  return { handle, held, find }
}
