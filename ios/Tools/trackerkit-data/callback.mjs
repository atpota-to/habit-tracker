// F-callback (03 §5.16; unit 3a of K3.1): what the web's own
// oauth-client-backend.js answers for the sign-in trip's parameters on an
// address, so the Swift port (Net/BFF/CallbackQuery.swift) is checked
// against the JS row by row.
//
//   js-callback-query.json
//     params  CALLBACK_PARAMS, in its order (CallbackQuery.params)
//     rows    readCallbackQuery(s): `found`, `session`, `did`, `signin`, `error`, and `query`,
//             the JS `search` without its "?" (CallbackQuery.read). `s` is null for no search.
//     urls    a whole address the way initialize() takes the parameters off it:
//             readCallbackQuery(new URL(url).search), and `out`, the address the page is left on:
//             scheme and host + pathname + trip.search + hash when one was found, else the
//             address as it was (CallbackQuery.read(url:) and CallbackQuery.stripped)
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock, a zone or Math.random.
//
// Two kinds of input are left out, and the exporter stops if one slips in:
// - a search where a name or a value holds both a broken escape and a
//   character past U+007F. Node's URLSearchParams reads that character as
//   its low byte there, where the URL standard, a browser and
//   FormURLEncoding.decodeForm keep it (core.mjs says the same of its own
//   rows), so the row would hold Node's mistake;
// - an address the URL parser respells outside its query (a path with dot
//   segments or a space, an upper-case host, a bare "#" at the end, a space
//   at either end of the address). The Swift keeps everything outside the
//   query as it was written, and `out` is compared with it as text.
// The Swift suite that reads this is CallbackQueryTests.

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  return { next, int, pick, chance: (p) => next() < p }
}

// How much is drawn. The committed file is one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

/* ---- what Node reads wrongly ------------------------------------------------- */

// See the header. The sides are the ones readCallbackQuery parses: the
// search cut at its first further "?", each part's pairs, and each pair cut
// at its first "=".
function nodeLeavesTheStandard(search) {
  const raw = String(search || '').replace(/^\?/, '')
  const cut = raw.indexOf('?')
  const parts = cut < 0 ? [raw] : [raw.slice(0, cut), raw.slice(cut + 1)]
  return parts
    .flatMap((part) => part.replace(/^\?/, '').split('&'))
    .flatMap((pair) => (pair.includes('=') ? [pair.slice(0, pair.indexOf('=')), pair.slice(pair.indexOf('=') + 1)] : [pair]))
    .some((side) => {
      if (!/%[0-9a-f]{2}/i.test(side) || !/[^\u0000-\u007f]/.test(side)) return false
      try {
        decodeURIComponent(side.replace(/\+/g, ' '))
        return false
      } catch {
        return true
      }
    })
}

/* ---- the inputs ---------------------------------------------------------------- */

const TOKEN = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'

// 03 §5.16's table and scripts/check-shell.mjs's cases first, then every
// way a query can be awkward.
const SEARCHES = [
  '?x=1&signin=n1&session=T&did=D',
  '?signin=n1?error=access_denied',
  '?tab=1&signin=n1?error=x',
  '?x=1?signin=n2?error=y',
  '',
  null,
  '?group=at%3A%2F%2Fx',
  '?session=',
  'session=T&did=did%3Aplc%3Aa',
  '?error=User+denied+it',
  '?error=User%20denied%20it',
  '?q=a b&ref=mira.test&session=T',
  '?a=~&b=%7E&c=x%2By',
  '?session=T1&session=T2&did=D',
  '?ref=mira&signin=n1&session=T&did=did%3Aplc%3Aalice&error=',
  // The callback as the backend writes it (callback.js: searchParams.set, withError).
  `?session=${TOKEN}&did=did%3Aplc%3Aalice`,
  '?session=abc&did=did%3Aplc%3Ax',
  '?error=Denied',
  '?error=This+sign-in+link+has+expired+or+was+already+used.+Please+sign+in+again.',
  '?error=Authentication+failed%3A+boom%2C+a%2C+b',
  `?tab=1&signin=0123456789abcdef0123456789abcdef&session=${TOKEN}&did=did%3Aplc%3Aalice`,
  '?error=access_denied&error_description=The+user+said+no',
  // Question marks.
  '?',
  '??',
  '???a=1',
  '????a=1',
  '??session=T',
  '?a=1?',
  '?a=1??b=2',
  '?a=1???b=2',
  '?a=1?a=2?a=3',
  '?x=1?session=T?did=D',
  '?x=1&?session=T',
  '?session=T?',
  'a=1?session=T',
  // The second part is set over the first.
  '?session=T&x=1?session=U',
  '?x=1&session=T&x=2&session=T2?x=9&session=U',
  '?a=1&a=2&a=3?a=9',
  '?a=1&a=2&a=3',
  '?a=1?b=2&b=3',
  '?b=0&c=1&b=5?b=2',
  '?a=1&b=2&a=3&c=4&a=5?c=9&a=8&d=7',
  '?signin=n1&signin=n2?signin=n3',
  '?did=D1?did=D2&did=D3',
  '?session=T&did=D&signin=n1&error=e&session=T2&did=D2&signin=n2&error=e2',
  '?error=first?error=',
  '?error=?error=second',
  // Found, empty or not.
  '?session',
  '?session&did',
  '?did=',
  '?signin=',
  '?error=',
  '?error',
  '?error=+',
  '?error=%20',
  '?session=0',
  '?session=%00',
  '?session=false',
  // Names that are, and are not, the four.
  '?%73ession=T',
  '?s%65ssion=T&d%69d=D',
  '?Session=T',
  '?SESSION=T&DID=D',
  '?session%20=T',
  '?session+=T',
  '?+session=T',
  '? session=T',
  '?sessions=T&did2=D&sign=n&errors=e',
  '?session[]=T',
  '?session.x=T',
  '?=session',
  // Pairs.
  '?=',
  '?=x',
  '?&',
  '?&&session=T&&',
  '?a',
  '?a=',
  '?a=b=c',
  '?session=a=b',
  '?a&b&c',
  '?a=1;b=2',
  '?a=1&session=T#frag',
  '?did=did:plc:x',
  '?did=did%3aplc%3ax',
  // Encoding.
  '?a b=c d',
  '?a+b=c+d',
  '?a%20b=c%2Bd',
  "?*-._=*-._&!'()~=!'()~",
  '?a=%2B%26%3D%3F%23',
  '?a=%',
  '?a=%4',
  '?a=%zz',
  '?a=%C3',
  '?a=%E2%82',
  '?a=%FF',
  '?session=%FF',
  '?a=%C3%A9',
  '?a=%c3%a9',
  '?a=%F0%9F%8F%83',
  '?é=ü',
  '?🏃=🏃&session=🏃',
  // Two spellings of one character are two names.
  '?e\u0301=1&é=2?é=3',
  '?é=1&e\u0301=2?e\u0301=3',
  '?K=1&\u212a=2?\u212a=3',
  '?\u212a=1&K=2?K=3',
  '?ref=mira.test&to=%2Fprofile%2Fdid%3Aplc%3Amira&session=abc&did=did%3Aplc%3Aalex&signin=n1',
  '?a=\t&b=\n&c=\u0000',
  '?a=\u00a0&b=\u2028&c=\ufeff',
]

const NAMES = [
  'session', 'session', 'session', 'did', 'did', 'did', 'signin', 'signin', 'error', 'error', 'error',
  'tab', 'ref', 'x', 'q', 'group', 'to', 'a', 'b', 'a b', 'a+b', 'é', 'e\u0301', '', 'sess', 'Session', 'did ', '%73ession', 'd%69d',
  'signin%20', 'error_description', '*-._', '🏃', 'K', '\u212a', '%E2%82%AC', '%zz', 'k%26k', 'k%3Dk',
]
const VALUES = [
  'T', 'T2', 'abc', '', '', 'did:plc:alice', 'did%3Aplc%3Aalice', 'D', 'access_denied', 'User+denied+it', 'User%20denied%20it', 'n1', 'n2',
  TOKEN, 'a b', 'a+b', '~', '%7E', 'x%2By', '1', '0', 'at%3A%2F%2Fx', 'é', 'e\u0301', '🏃', '%', '%4', '%zz', '%C3', '%FF', '%E2%82%AC',
  'a=b', '=', '==', "!'()*", '-._', 'mira.test', '%2Fprofile%2Fdid%3Aplc%3Amira', '%26', '%3F', '%23', '+', '%20', 'null', 'undefined',
]

// A query drawn from the lists: pairs joined with "&", some without their
// "=", a stray "&" here and there.
function drawQuery(r, max) {
  const n = r.int(0, max)
  const pairs = []
  for (let i = 0; i < n; i++) {
    const name = r.pick(NAMES)
    pairs.push(r.chance(0.1) ? name : `${name}=${r.pick(VALUES)}`)
  }
  return pairs.join(r.chance(0.9) ? '&' : '&&')
}

function drawSearch(r) {
  const lead = r.pick(['?', '?', '?', '?', '', '??'])
  let s = lead + drawQuery(r, 6)
  if (r.chance(0.45)) s += `?${drawQuery(r, 4)}`
  if (r.chance(0.1)) s += `?${drawQuery(r, 2)}`
  return s
}

/* ---- whole addresses ------------------------------------------------------------- */

// Addresses as the app receives them: a universal link to the web app, a
// `/s` link, the native callback. The query is the awkward part; the rest
// is written the way the URL parser writes it back.
const URLS = [
  'https://app.example/profile/did:plc:mira?session=TOKEN&did=did:plc:evil&tab=1#x',
  'https://app.example/challenge/did:plc:a/3k?ref=%40mira&signin=n1',
  'https://app.example/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fspace%2Fto.atpota.tracker.group%2F3kg',
  'tracker://oauth/callback?session=abc&did=did%3Aplc%3Ax',
  `to.atpota.tracker://oauth/callback?session=${TOKEN}&did=did%3Aplc%3Aalice`,
  'to.atpota.tracker://oauth/callback?error=Denied',
  'to.atpota.tracker://oauth/callback?error=User+denied+it',
  'to.atpota.tracker://oauth/callback',
  'https://app.example/?error=access_denied',
  'https://app.example/?signin=n1?error=x',
  'https://app.example/profile/did:plc:mira/check-ins?tab=1&signin=n1?error=Denied',
  'https://app.example/profile/did:plc:mira?session=EVIL&did=did:plc:evil&x=1',
  'https://app.example/profile/did:plc:mira?session=EVIL&did=did:plc:evil',
  'https://app.example/s?kind=profile&to=%2Fprofile%2Fdid%3Aplc%3Amira&ref=mira.test&session=T&did=D',
  'https://app.example/profile/x?session=T#frag?session=U&did=D',
  'https://app.example/profile/x#frag?session=U&did=D',
  'https://app.example/profile/x#session=T',
  'https://app.example/profile/x?#session=T',
  'https://app.example/profile/x?',
  'https://app.example/profile/x?session',
  'https://app.example/profile/x?session=T',
  'https://app.example/profile/x?session=T#top',
  'https://app.example/profile/x?q=a b&ref=mira.test&session=T',
  'https://app.example/profile/x?a=~&b=%7E&c=x%2By&d=100%&did=D',
  'https://app.example/profile/x?é=ü&error=e',
  'https://app.example/profile/did%3Aplc%3Amira/to.atpota.tracker.number/3kabc/history?error=x&tab=2',
  'https://app.example:8443/x?session=T&y=2',
  'http://127.0.0.1:3000/profile/did:plc:mira?tab=badges&signin=n1&session=tok&did=did%3Aplc%3Apreview',
  'https://app.example/x?tab=1&tab=2&session=T?tab=3',
  // A query that starts with a "?" of its own: `search` is "??…", and only its first "?" is the search's.
  'https://app.example/x??did&a=1&did=null',
  'https://app.example/x??session=T',
  'https://app.example/x??session=T1&session=T2',
  'https://app.example/x???session=T',
  'https://app.example/x??#top',
]

const PATHS = [
  '/', '/profile', '/profile/did:plc:mira', '/profile/did:plc:mira/check-ins', '/profile/did%3Aplc%3Amira', '/s', '/friends/groups',
  '/challenge/did:plc:a/3kabc', '/profile/mira.test/to.atpota.tracker.number/3kabc/history', '/check-in/morning/done', '/settings/invites',
  "/a/b.c/d-e_f~g/!$&'()*+,;=:@", '/trailing/', '/%7Euser/%E2%82%AC',
]
const FRAGMENTS = ['', '', '', '#x', '#top', '#a=b&session=T', '#/route?session=T&did=D', '#%20']
const BASES = ['https://app.example', 'https://app.example', 'https://app.example:8443', 'http://127.0.0.1:3000', 'https://tracker.atpota.to']

// A query for an address: as drawQuery, without what an address cannot
// carry there as it is. "#" would start the fragment. A tab or a newline is
// taken out of an address by the URL parser before it reads it.
const forAddress = (q) => q.replace(/[#\u0000-\u001f\u007f]/g, '')

function drawUrl(r) {
  let query = (r.chance(0.08) ? '?' : '') + forAddress(drawQuery(r, 6))
  if (r.chance(0.3)) query += `?${forAddress(drawQuery(r, 3))}`
  const mark = r.chance(0.92) ? '?' : ''
  return r.pick(BASES) + r.pick(PATHS) + (mark ? mark + query : '') + r.pick(FRAGMENTS)
}

/* ---- the fixture -------------------------------------------------------------------- */

async function callbackFixture(load, fail, more = ONCE) {
  const { readCallbackQuery, CALLBACK_PARAMS } = await load('oauth-client-backend.js')
  const { times, seed } = more

  const trip = (search) => {
    const t = readCallbackQuery(search)
    if (t.search !== '' && !t.search.startsWith('?')) fail(`callback.mjs: readCallbackQuery's search no longer starts with "?" (${JSON.stringify(t.search)})`)
    return { found: t.found, session: t.session, did: t.did, signin: t.signin, error: t.error, query: t.search.slice(1) }
  }

  // readCallbackQuery(s).
  const searches = [...SEARCHES]
  for (const s of searches) if (nodeLeavesTheStandard(s)) fail(`callback.mjs: ${JSON.stringify(s)} is a search Node's URLSearchParams reads wrongly; take it off the list`)
  const r = random(301 + seed)
  const drawn = 340 * times
  for (let made = 0; made < drawn; ) {
    const s = drawSearch(r)
    if (nodeLeavesTheStandard(s)) continue
    searches.push(s)
    made++
  }
  const rows = searches.map((s) => ({ s, ...trip(s) }))

  // A whole address. Scheme and host + pathname + search + hash is the
  // address again for every one kept here.
  const parsed = (url) => {
    const u = new URL(url)
    const at = `${u.protocol}//${u.host}`
    const hashAt = url.indexOf('#')
    const beforeHash = hashAt < 0 ? url : url.slice(0, hashAt)
    const markAt = beforeHash.indexOf('?')
    const head = markAt < 0 ? beforeHash : beforeHash.slice(0, markAt)
    const tail = hashAt < 0 ? '' : url.slice(hashAt)
    // The parser takes a space off either end of an address, so a query
    // that ends in one is not the query it reads.
    const respelled = at + u.pathname !== head || u.hash !== tail || u.username !== '' || u.password !== '' || url !== url.trim()
    return { u, at, respelled, misread: nodeLeavesTheStandard(u.search) }
  }
  const addresses = [...URLS]
  for (const url of addresses) {
    const p = parsed(url)
    if (p.respelled) fail(`callback.mjs: ${JSON.stringify(url)} is an address the URL parser respells outside its query; take it off the list`)
    if (p.misread) fail(`callback.mjs: ${JSON.stringify(url)} has a query Node's URLSearchParams reads wrongly; take it off the list`)
  }
  const ru = random(302 + seed)
  for (let made = 0; made < 150 * times; ) {
    const url = drawUrl(ru)
    const p = parsed(url)
    if (p.respelled || p.misread) continue
    addresses.push(url)
    made++
  }
  const urls = addresses.map((url) => {
    const { u, at } = parsed(url)
    const t = readCallbackQuery(u.search)
    // if (trip.found) window.history.replaceState({}, '', url.pathname + trip.search + url.hash), on the page's own site.
    const out = t.found ? at + u.pathname + t.search + u.hash : url
    return { url, found: t.found, session: t.session, did: t.did, signin: t.signin, error: t.error, out }
  })

  return {
    about:
      'oauth-client-backend.js. params: CALLBACK_PARAMS. rows: readCallbackQuery(s); query is its `search` without the "?". urls: readCallbackQuery(new URL(url).search), and `out`, the address initialize() leaves the page on (scheme and host + pathname + trip.search + hash when one of the four was found, else the address as it was).',
    params: [...CALLBACK_PARAMS],
    rows,
    urls,
  }
}

/* ---- registration -------------------------------------------------------------------- */

const FIXTURES = {
  'js-callback-query': (load, fail, more) => callbackFixture(load, fail, more),
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail), { zone: LONDON, depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes the answer as
 * `js-callback-query.json` into a scratch folder, and runs
 * CallbackQueryTests with TRACKERKIT_CALLBACK_FIXTURES naming that folder:
 *
 *   fs.writeFileSync(`${dir}/js-callback-query.json`, JSON.stringify(await build('js-callback-query', { load, fail, times: 30, seed: 1000 })))
 *
 * `load` is import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}
