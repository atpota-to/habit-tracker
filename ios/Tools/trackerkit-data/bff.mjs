// F-bff (03 §5.1, §5.2; unit 3a of K3.1): what the web's own backend
// client does, step by step, so the Swift port (Net/BFF/BFFClient.swift) is
// checked against it: oauth-client-backend.js#BackendOAuthClient, bundled
// with its backend address set (as scripts/check-shell.mjs bundles it) and
// run against a fake window, storage, navigator and fetch.
//
//   js-bff-client.json
//     backend, origin  the backend's address and the page's origin
//     timeout          seconds the session check may take (SESSION_CHECK_TIMEOUT_MS, read off the
//                      timer the client sets)
//     scenarios        one browser each, and the client of each page it loads (a sign-in's return
//                      and a sign-out load one): `storage` (its localStorage before the first client
//                      is made: the tokens, the pointer, the profile cache), `online` (false: navigator.onLine
//                      is false), `backend` (false: VITE_BACKEND_URL is not set), and `steps`
//     logins           `${backend}/oauth/login` with `handle` and `redirect_uri` set the way
//                      signIn() sets them (new URL, searchParams.set, toString), for the native
//                      callback: what BFFClient.loginURL answers. signIn() itself puts the page's
//                      address and a nonce there, which the port has none of (03 §2.5).
//
// A step is one call of the client, with everything it did:
//     do        initialize | callback | revalidate | revalidateTwice | proxy | readSpace | upload |
//               signOut | net (navigator.onLine becomes `online`; no call)
//     …         the call's arguments (below)
//     answers   what fetch answered, in the order the requests took them: `{ status, body }`
//               (the body as text), or `{ throws: true }` for a request with no answer
//     requests  each request: `method`, `url`, `headers`, `body` (text) when it had one, and
//               `timeout` (seconds) when it carried an abort signal
//     background  true when the last request is the session check _noteSuccess started and did
//               not wait for; everything below is as it was once that check had ended
//     result    what the call answered (below)
//     emitted   each status the client's listener was handed, in order; absent when none
//     state     the client afterwards, when the step changed it (the first step always has it):
//               `token`, `did`, `session`, `spaces` (capabilities.spaces === true), `authError`,
//               `offline`, `needsSignIn`, `reason`
//     storage   localStorage afterwards, when the step changed it: `active` (tracker-backend-did),
//               `tokens` by DID, `profiles` by DID (the cached text)
// In `state`, `result` and `emitted` a key is absent where the JS has null, undefined or false.
//
// The arguments and the answer of each call:
//     initialize        initialize() on a page with no query. `{ authenticated, session, offline }`
//     callback          initialize() back from a sign-in this browser started, on the new page the
//                       trip comes back to (a new client over the same storage): the page's query is
//                       a nonce it holds and then `query`, the trip's own parameters as the backend
//                       writes them. The port has no nonce: it is handed `query` on its callback
//                       address (BFFClient.completeSignIn), and starts afresh as a new page does.
//                       The same answer.
//     revalidate        revalidate(): the status
//     revalidateTwice   two calls of revalidate() at once: the status, which both got
//     proxy             proxyCall(method, nsid, Object.fromEntries(params), body, { atprotoProxy }):
//                       `{ ok: true, value }` (no `value` where the JS answered undefined)
//     readSpace         readSpace(space, collections, { dids }): the same
//     upload            agent.uploadBlob(new Uint8Array(bytes), { encoding }): `{ ok: true, value }`,
//                       `value` being its `data`
//     signOut           signOut(), then the page reloads to '/' (hooks/useAuth.js#signOutEverywhere):
//                       the steps after it run on a new client over the same storage. Nothing
//   A call that threw answers `{ threw: { message, code, status } }`, or `{ threw: { network: true,
//   message } }` for a request that got no answer: the fake fetch's own TypeError, with the words
//   Node's fetch throws ("fetch failed"), which BFFClient gives such a request too (03 §3.4).
//
// Every scenario is on a list or drawn from a seeded generator (mulberry32),
// so a second run writes the same bytes. Nothing in the output depends on
// the clock (the nonce a callback claims is stamped with it, and is not
// written).
//
// Left out on purpose, and the exporter stops if one slips in:
// - an upload with no session. The web sends `Bearer null`; the port throws
//   before sending (03 §2.3);
// - an answer whose `code` is not text or is a name every JS object has
//   (`constructor`, `toString`: SIGN_IN_CODES[code] finds Object's own), an
//   `error` that is not text, a session answer whose `user` has no `did`, and
//   a body that is the JSON `null` (the web throws a TypeError reading a key
//   of it). No backend sends any of them, and the port reads each as the
//   answer without that key.
// - two calls at once, other than revalidateTwice. The port drops an answer
//   about a token the client no longer holds (BFFClient.swift says why);
//   the web applies it.
// The Swift suite that reads this is BFFClientTests (BFFClientTests+Differential.swift).

import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const BACKEND = 'https://bff.test'
const ORIGIN = 'https://app.test'
const CALLBACK = 'tracker://oauth/callback'

const SESSION_PREFIX = 'tracker-backend-session-'
const ACTIVE_DID_KEY = 'tracker-backend-did'
const PROFILE_PREFIX = 'tracker-backend-profile-'
const SIGN_IN_KEY = 'tracker-backend-signin'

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

const ONCE = { times: 1, seed: 0 }

/* ---- the client, bundled ----------------------------------------------------- */

// oauth-client-backend.js reads import.meta.env in its constructor, which
// Node does not have, so it is bundled with the value defined: the backend's
// address, or '' for a build without one.
async function bundleClient(backend, fail) {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  let out
  try {
    out = await esbuild.build({
      entryPoints: [path.join(ROOT, 'oauth-client-backend.js')],
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      define: { 'import.meta.env': JSON.stringify({ VITE_BACKEND_URL: backend }) },
    })
  } catch (err) {
    fail(`oauth-client-backend.js did not bundle:\n${err.message}`)
  }
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

/* ---- answers ------------------------------------------------------------------- */

const J = (status, json) => ({ status, body: JSON.stringify(json) })
const T = (status, body) => ({ status, body })
const X = { throws: true }
const HTML = '<html><body>502 Bad Gateway</body></html>'

const A = 'did:plc:x'
const B = 'did:plc:alice'

// A confirmed session, as backend/api/oauth/session.js answers (03 §2.4.3).
const confirmed = (did, more = {}) =>
  J(200, {
    success: true,
    authenticated: true,
    oauthSessionMissing: false,
    capabilities: { spaces: true },
    user: { did, handle: 'x.test', displayName: 'X', avatar: 'a', followersCount: 3 },
    ...more,
  })
const grantGone = (did) => J(200, { success: true, authenticated: true, oauthSessionMissing: true, capabilities: { spaces: false }, user: { did } })
const expired = J(401, { success: false, error: 'Invalid or expired session', authenticated: false, code: 'FRONTEND_SESSION_INVALID' })
const noHeader = J(401, { success: false, error: 'Missing or invalid authorization header', authenticated: false })
const transient = J(503, {
  success: false,
  error: 'Session validation temporarily unavailable, please retry',
  authenticated: false,
  code: 'VALIDATION_TRANSIENT_ERROR',
})
const missingGrant = J(401, { success: false, error: 'OAuth session missing. Automatic re-authentication required.', code: 'OAUTH_SESSION_MISSING' })

const proxied = (data) => J(200, { success: true, data })
const LISTED = { records: [{ uri: `at://${A}/to.atpota.tracker.entry/3k1`, cid: 'bafy1', value: { $type: 'to.atpota.tracker.entry', value: 5 } }], cursor: '3k1' }
const BLOB = { blob: { $type: 'blob', ref: { $link: 'bafkrei' }, mimeType: 'image/jpeg', size: 9 } }
const SPACE = `at://${A}/space/to.atpota.tracker.group/3kg`
const SPACE_READ = {
  space: SPACE,
  records: [{ did: A, collection: 'to.atpota.tracker.entry', rkey: '3k1', cid: 'bafy1', uri: `${SPACE}/${A}/to.atpota.tracker.entry/3k1`, value: { value: 5 } }],
  members: [A, B],
  partial: true,
  failures: [{ did: B, error: 'fetch failed' }],
}

/* ---- storage --------------------------------------------------------------------- */

const profileText = (did, more = {}) =>
  JSON.stringify({ session: { did, sub: did, handle: 'cached.test', displayName: 'Cached' }, capabilities: { spaces: true }, ...more })

// A browser holding `token` for `did`, with the profile cache as `profile`
// spells it (undefined: none).
const saved = (did, token, profile) => ({
  [ACTIVE_DID_KEY]: did,
  [SESSION_PREFIX + did]: token,
  ...(profile !== undefined ? { [PROFILE_PREFIX + did]: profile } : {}),
})

/* ---- steps ------------------------------------------------------------------------ */

// The trip's parameters as the backend writes them (callback.js: searchParams.set).
function tripQuery(params) {
  const q = new URLSearchParams()
  for (const [k, v] of Object.entries(params)) q.set(k, v)
  return q.toString()
}

const init = (...answers) => ({ do: 'initialize', answers })
const back = (params, ...answers) => ({ do: 'callback', query: tripQuery(params), answers })
const reval = (...answers) => ({ do: 'revalidate', answers })
const revalTwice = (...answers) => ({ do: 'revalidateTwice', answers })
const get = (nsid, params, ...answers) => ({ do: 'proxy', method: 'GET', nsid, params, answers })
const getVia = (nsid, params, atprotoProxy, ...answers) => ({ do: 'proxy', method: 'GET', nsid, params, atprotoProxy, answers })
const post = (nsid, body, ...answers) => ({ do: 'proxy', method: 'POST', nsid, params: [], body, answers })
const read = (collections, dids, ...answers) => ({ do: 'readSpace', space: SPACE, collections, ...(dids ? { dids } : {}), answers })
const upload = (bytes, encoding, ...answers) => ({ do: 'upload', bytes, ...(encoding !== undefined ? { encoding } : {}), answers })
const out = (...answers) => ({ do: 'signOut', answers })
const net = (online) => ({ do: 'net', online, answers: [] })

const LIST = ['com.atproto.repo.listRecords', [['repo', 'did:plc:alex'], ['collection', 'to.atpota.tracker.entry'], ['limit', 100], ['cursor', null]]]
const GET_RECORD = ['com.atproto.repo.getRecord', [['repo', A], ['collection', 'to.atpota.tracker.profile'], ['rkey', 'self']]]
const PUT = ['com.atproto.repo.putRecord', { repo: A, collection: 'to.atpota.tracker.entry', rkey: '3k1', record: { $type: 'to.atpota.tracker.entry', value: 15, note: 'a/b é' } }]
const NOT_FOUND = J(400, { success: false, error: `Could not locate record: at://${A}/to.atpota.tracker.profile/self`, code: 'RecordNotFound' })

// 03 §5.2's rows first, then every answer of every endpoint (03 §2.4) and the
// flows between the states.
const SCENARIOS = [
  // Row 1: no backend.
  { name: 'no backend', backend: false, steps: [init(), back({ session: 'abc', did: A }), reval(), get(...LIST), read(['a.b'], null), out(), init()] },
  { name: 'no backend, a saved session', backend: false, storage: saved(A, 'abc'), steps: [init(), reval(), out()] },

  // Rows 2 to 4: back from a sign-in.
  { name: 'row 2: a sign-in comes back', steps: [back({ session: 'abc', did: A }, confirmed(A)), get(...LIST, proxied(LISTED))] },
  { name: 'row 3: a refused sign-in, nothing saved', steps: [back({ error: 'access_denied' }), init()] },
  { name: 'row 4: a refused sign-in over a good session', storage: saved(A, 'abc'), steps: [back({ error: 'access_denied' }, confirmed(A))] },
  { name: 'a refused sign-in over a dead session', storage: saved(A, 'abc'), steps: [back({ error: 'Denied' }, expired), init()] },
  { name: 'a refused sign-in, the backend away', storage: saved(A, 'abc', profileText(A)), steps: [back({ error: 'User denied it' }, X)] },
  { name: 'a callback with a session and no did', steps: [back({ session: 'abc' }), init()] },
  { name: 'a callback with a did and no session', storage: saved(A, 'old'), steps: [back({ did: B }, confirmed(A))] },
  { name: 'a callback with an empty session', steps: [back({ session: '', did: A, error: '' })] },
  { name: 'a callback with a session and an error', steps: [back({ session: 'abc', did: A, error: 'stale' }, confirmed(A))] },
  { name: 'a callback with nothing on it', storage: saved(A, 'abc'), steps: [back({}, confirmed(A))] },
  { name: 'a second account signs in', storage: saved(A, 'abc', profileText(A)), steps: [back({ session: 'def', did: B }, confirmed(B)), out(J(200, { success: true })), init()] },
  { name: 'a second account signs in and is refused by the backend', storage: saved(A, 'abc'), steps: [back({ session: 'def', did: B }, expired), init()] },
  { name: 'the same account signs in again', storage: saved(A, 'abc'), steps: [init(grantGone(A)), back({ session: 'new', did: A }, confirmed(A)), get(...LIST, proxied(LISTED))] },
  { name: 'the backend names another account than the callback', steps: [back({ session: 'abc', did: A }, confirmed(B)), init(confirmed(B))] },
  { name: 'a sign-in with the backend away', steps: [back({ session: 'abc', did: A }, X), reval(confirmed(A))] },
  { name: 'a sign-in while known offline', online: false, steps: [back({ session: 'abc', did: A }), net(true), reval(confirmed(A))] },
  // A return is a new page, so nothing of the session before stays.
  { name: 'signed in again after the session ended, the backend away', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, expired), back({ session: 'fresh', did: A }, X), reval(confirmed(A))] },
  { name: 'signed in again after the session ended, the backend busy', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, expired), back({ session: 'fresh', did: A }, transient)] },
  { name: 'signed in again while known offline after the grant went', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init(), reval(missingGrant), back({ session: 'fresh', did: A })] },
  { name: 'another account refused after the grant went', storage: saved(A, 'abc'), steps: [init(grantGone(A)), back({ session: 'fresh', did: B }, expired), init()] },
  { name: 'a refused sign-in, then sign out', storage: saved(A, 'abc'), steps: [back({ error: 'access_denied' }, X), out(J(200, { success: true })), init()] },

  // Rows 5 and 6: no answer launches on the saved session.
  { name: 'row 5: known offline, the profile cached', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init()] },
  { name: 'row 5: known offline, nothing cached', online: false, storage: saved(A, 'abc'), steps: [init()] },
  { name: 'row 5: known offline, another account cached', online: false, storage: saved(A, 'abc', profileText(B)), steps: [init()] },
  { name: 'known offline, the cache is not JSON', online: false, storage: saved(A, 'abc', '{"session":'), steps: [init()] },
  { name: 'known offline, the cache is a number', online: false, storage: saved(A, 'abc', '5'), steps: [init()] },
  { name: 'known offline, the cache is null', online: false, storage: saved(A, 'abc', 'null'), steps: [init()] },
  { name: 'known offline, the cache is a list', online: false, storage: saved(A, 'abc', '[]'), steps: [init()] },
  { name: 'known offline, the cache is empty', online: false, storage: saved(A, 'abc', '{}'), steps: [init()] },
  { name: 'known offline, the cache has no session', online: false, storage: saved(A, 'abc', '{"session":null,"capabilities":{"spaces":true}}'), steps: [init()] },
  { name: 'known offline, the cache has no capabilities', online: false, storage: saved(A, 'abc', profileText(A, { capabilities: null })), steps: [init()] },
  { name: 'known offline, the cached capabilities are odd', online: false, storage: saved(A, 'abc', profileText(A, { capabilities: { spaces: 'yes' } })), steps: [init()] },
  { name: 'known offline, the cached session has no sub', online: false, storage: saved(A, 'abc', `{"session":{"did":"${A}","avatar":"a"}}`), steps: [init()] },
  { name: 'row 6: the request fails', storage: saved(A, 'abc', profileText(A)), steps: [init(X)] },
  { name: 'row 6: a 500', storage: saved(A, 'abc'), steps: [init(J(500, { success: false, error: 'boom', authenticated: false }))] },
  { name: 'row 6: a 503', storage: saved(A, 'abc', profileText(A)), steps: [init(transient)] },
  { name: 'row 6: a 408', storage: saved(A, 'abc'), steps: [init(T(408, ''))] },
  { name: 'row 6: a 429', storage: saved(A, 'abc'), steps: [init(J(429, { error: 'slow down' }))] },
  { name: 'a 502 with a page', storage: saved(A, 'abc'), steps: [init(T(502, HTML))] },
  { name: 'a 599 that says authenticated', storage: saved(A, 'abc'), steps: [init(J(599, { authenticated: true, user: { did: A } }))] },

  // Rows 7 to 9: a definite answer.
  { name: 'row 7: the token is unknown', storage: saved(A, 'abc', profileText(A)), steps: [init(expired), init(), reval(), get(...LIST)] },
  { name: 'row 8: 200 and not authenticated', storage: saved(A, 'abc', profileText(A)), steps: [init(J(200, { authenticated: false })), init()] },
  { name: 'row 9: the grant is gone', storage: saved(A, 'abc'), steps: [init(grantGone(A)), get(...LIST, missingGrant), get(...LIST, proxied(LISTED))] },
  { name: 'a 401 with no code', storage: saved(A, 'abc'), steps: [init(noHeader)] },
  { name: 'a 401 that is no JSON', storage: saved(A, 'abc'), steps: [init(T(401, 'Unauthorized'))] },
  { name: 'a 400', storage: saved(A, 'abc'), steps: [init(J(400, { error: 'bad' }))] },
  { name: 'a 404 that says authenticated', storage: saved(A, 'abc'), steps: [init(J(404, { authenticated: true, user: { did: A } }))] },
  { name: 'a 300', storage: saved(A, 'abc'), steps: [init(T(300, ''))] },
  { name: 'a 200 that is no JSON', storage: saved(A, 'abc'), steps: [init(T(200, HTML))] },
  { name: 'a 200 with no keys', storage: saved(A, 'abc'), steps: [init(J(200, {}))] },
  { name: 'a 204', storage: saved(A, 'abc'), steps: [init(T(204, ''))] },
  { name: 'authenticated is 1', storage: saved(A, 'abc'), steps: [init(J(200, { authenticated: 1, oauthSessionMissing: 1, user: { did: A, handle: 'x.test' } }))] },
  { name: 'authenticated is 0', storage: saved(A, 'abc'), steps: [init(J(200, { authenticated: 0, user: { did: A } }))] },
  { name: 'authenticated is a word', storage: saved(A, 'abc'), steps: [init(J(201, { authenticated: 'yes', capabilities: {}, user: { did: A, handle: '', displayName: null } }))] },
  { name: 'a session with no user', storage: saved(A, 'abc'), steps: [init(J(200, { authenticated: true }))] },
  { name: 'a session with user null and capabilities true', storage: saved(A, 'abc'), steps: [init(J(200, { authenticated: true, user: null, capabilities: true }))] },
  { name: 'a session for another account than the token', storage: saved(A, 'abc', profileText(A)), steps: [init(confirmed(B)), out(J(200, { success: true })), init()] },
  { name: 'launched twice', storage: saved(A, 'abc'), steps: [init(confirmed(A)), init(confirmed(A, { capabilities: { spaces: false } })), init(expired), init()] },

  // What is saved, and what is not.
  { name: 'nothing saved', steps: [init(), reval(), get(...LIST), read(['a.b'], null), out(), init()] },
  { name: 'a pointer with no token', storage: { [ACTIVE_DID_KEY]: A }, steps: [init()] },
  { name: 'a token with no pointer', storage: { [SESSION_PREFIX + A]: 'abc' }, steps: [init()] },
  { name: 'an empty pointer', storage: { [ACTIVE_DID_KEY]: '', [SESSION_PREFIX]: 'abc' }, steps: [init()] },
  { name: 'an empty token', storage: { [ACTIVE_DID_KEY]: A, [SESSION_PREFIX + A]: '' }, steps: [init()] },
  { name: 'two accounts saved', storage: { ...saved(B, 'def', profileText(B)), ...saved(A, 'abc') }, steps: [init(confirmed(A)), out(X), init()] },
  { name: 'two accounts saved, the one in use dies', storage: { ...saved(B, 'def'), ...saved(A, 'abc') }, steps: [init(expired), init()] },

  // Row 10: revalidate.
  { name: 'row 10: the grant is gone', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init(), reval(missingGrant)] },
  { name: 'row 10: a 401 with no code', online: false, storage: saved(A, 'abc'), steps: [init(), reval(noHeader)] },
  { name: 'row 10: a 401 that names the token', online: false, storage: saved(A, 'abc'), steps: [init(), reval(expired), reval(expired)] },
  { name: 'row 10: a 400', online: false, storage: saved(A, 'abc'), steps: [init(), reval(J(400, { error: 'bad' }))] },
  { name: 'row 10: a 503', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init(), reval(transient)] },
  { name: 'row 10: the request fails', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init(), reval(X)] },
  { name: 'row 10: confirmed', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init(), reval(confirmed(A)), reval(confirmed(A))] },
  { name: 'row 10: two at once', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init(), revalTwice(confirmed(A)), revalTwice(X)] },
  { name: 'row 10: two at once, a dead session', storage: saved(A, 'abc'), steps: [init(X), revalTwice(expired)] },
  { name: 'row 10: signed out', steps: [reval(), revalTwice()] },
  { name: 'revalidate: 200 and not authenticated', storage: saved(A, 'abc'), steps: [init(X), reval(J(200, { authenticated: false }))] },
  { name: 'revalidate: 200 with a code', storage: saved(A, 'abc'), steps: [init(X), reval(J(200, { code: 'OAUTH_SESSION_MISSING' }))] },
  { name: 'revalidate: a page', storage: saved(A, 'abc'), steps: [init(X), reval(T(200, HTML))] },
  { name: 'revalidate: a 403 with another code', storage: saved(A, 'abc'), steps: [init(X), reval(J(403, { code: 'SESSION_EXPIRED' }))] },
  { name: 'revalidate: the grant is gone, then back', storage: saved(A, 'abc'), steps: [init(X), reval(grantGone(A)), reval(confirmed(A)), reval(expired), reval(confirmed(A))] },
  { name: 'revalidate: a 408 and a 429', storage: saved(A, 'abc'), steps: [init(X), reval(T(408, '')), reval(J(429, {}))] },
  { name: 'revalidate after a confirmed launch', storage: saved(A, 'abc'), steps: [init(confirmed(A)), reval(confirmed(A, { user: { did: A, handle: 'new.test' } })), reval(X)] },
  { name: 'revalidate names another account', storage: saved(A, 'abc'), steps: [init(X), reval(confirmed(B)), get(...LIST, proxied(LISTED))] },

  // Rows 11 to 19: calls through the proxy.
  { name: 'row 11: the session expired, twice', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, expired), get(...LIST, expired), post(...PUT, expired)] },
  { name: 'row 13: another 401', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, J(401, { code: 'SESSION_EXPIRED' })), get(...LIST, J(401, { success: false, error: 'Missing or invalid authorization header' }))] },
  { name: 'row 14: a success clears reauth', storage: saved(A, 'abc'), steps: [init(grantGone(A)), get(...LIST, proxied(LISTED)), get(...LIST, proxied(LISTED))] },
  { name: 'row 14: a success leaves expired', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, expired), get(...LIST, proxied(LISTED))] },
  { name: 'row 15: a success while offline asks again', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init(), get(...LIST, proxied(LISTED), confirmed(A)), get(...LIST, proxied(LISTED))] },
  { name: 'row 15: and the session is dead', storage: saved(A, 'abc'), steps: [init(X), post(...PUT, proxied({ uri: 'at://x', cid: 'c' }), expired)] },
  { name: 'row 15: and still no answer', storage: saved(A, 'abc'), steps: [init(X), get(...LIST, proxied(LISTED), X), get(...LIST, proxied(LISTED), transient)] },
  { name: 'row 15: offline and reauth', storage: saved(A, 'abc'), steps: [init(X), get(...LIST, missingGrant), get(...LIST, proxied(LISTED), grantGone(A))] },
  { name: 'row 16: a record that is not there', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...GET_RECORD, NOT_FOUND)] },
  { name: 'row 17: a 502 with a page', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, T(502, HTML)), post(...PUT, T(502, HTML))] },
  { name: 'row 18: 200 and success false', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, J(200, { success: false, error: 'x' })), get(...LIST, J(200, { success: false }))] },
  { name: 'row 19: no session', steps: [get(...LIST), post(...PUT), read(['a.b'], null)] },
  { name: 'proxy: a 401 that only says not authenticated', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, J(401, { success: false, authenticated: false }))] },
  { name: 'proxy: a 401 with another code and not authenticated', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, J(401, { authenticated: false, code: 'VALIDATION_TRANSIENT_ERROR', error: 'later' }))] },
  { name: 'proxy: a 401 where authenticated is 0', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, J(401, { authenticated: 0 })), get(...LIST, J(401, { authenticated: null }))] },
  { name: 'proxy: a 403 that names a session code', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, J(403, { code: 'FRONTEND_SESSION_INVALID', authenticated: false })), get(...LIST, J(200, { success: false, code: 'OAUTH_SESSION_MISSING' }))] },
  { name: 'proxy: a 401 that is no JSON', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, T(401, 'Unauthorized'))] },
  { name: 'proxy: the grant is gone, then the token', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, missingGrant), get(...LIST, expired), get(...LIST, missingGrant), get(...LIST, proxied(LISTED))] },
  { name: 'proxy: the backend is away', storage: saved(A, 'abc'), steps: [init(confirmed(A)), get(...LIST, X), post(...PUT, X), get(...LIST, transient), get(...LIST, J(429, { error: 'Too many requests' })), get(...LIST, T(408, ''))] },
  { name: 'proxy: errors of the host', storage: saved(A, 'abc'), steps: [
    init(confirmed(A)),
    post(...PUT, J(400, { success: false, error: 'Invalid record', code: 'InvalidRequest' })),
    post(...PUT, J(409, { success: false, error: 'Record was at bafy', code: 'InvalidSwap' })),
    get('com.atproto.space.listSpaces', [['limit', 1]], J(501, { success: false, error: 'Method Not Implemented', code: 'MethodNotImplemented' })),
    get('x.y.z', [], J(500, { success: false, error: 'Unknown XRPC method: x.y.z' })),
    get(...LIST, J(400, { success: false, error: '', code: 'InvalidRequest' })),
    get(...LIST, J(404, {})),
    get(...LIST, J(403, { error: 'Forbidden' })),
  ] },
  { name: 'proxy: what a success answers', storage: saved(A, 'abc'), steps: [
    init(confirmed(A)),
    get(...LIST, proxied(LISTED)),
    get(...LIST, J(200, { success: true })),
    get(...LIST, J(200, { success: true, data: null })),
    get(...LIST, J(200, { data: [1, 'two', { three: 3 }] })),
    get(...LIST, J(201, { success: 0, data: 'text' })),
    get(...LIST, J(200, {})),
    get(...LIST, T(200, HTML)),
    get(...LIST, T(204, '')),
    get(...LIST, J(200, [1, 2])),
    get(...LIST, J(200, { success: 'false', data: 0 })),
    post('com.atproto.repo.deleteRecord', { repo: A, collection: 'a.b', rkey: 'c' }, proxied({})),
  ] },
  { name: 'proxy: how a query is written', storage: saved(A, 'abc'), steps: [
    init(confirmed(A)),
    get('m', [], proxied(1)),
    get('m', [['a', 1], ['b', null], ['d', 'x y'], ['e', false], ['f', ''], ['g', ['p', 'q']], ['h', 0], ['i', true]], proxied(1)),
    get('m', [['q', 'c++ a&b'], ['cursor', '2026-10-18T19:20:00.123+00:00'], ['r', 'did:plc:x']], proxied(1)),
    get('m', [['uris', ['at://did:plc:a/b.c/d', 'at://did:plc:e/f.g/h']], ['é', '🏃 ~*-._'], ['n', -7], ['empty', []]], proxied(1)),
    get('m', [['only', null]], proxied(1)),
    getVia('app.bsky.actor.getProfile', [['actor', A]], 'did:web:api.bsky.app#bsky_appview', proxied({ did: A, handle: 'x.test' })),
    getVia('m', [['a', 'b']], '', proxied(1)),
    getVia('m', [['a', 'b']], null, proxied(1)),
  ] },
  { name: 'proxy: how a body is written', storage: saved(A, 'abc'), steps: [
    init(confirmed(A)),
    post(...PUT, proxied({ uri: `at://${A}/to.atpota.tracker.entry/3k1`, cid: 'bafy2', validationStatus: 'unknown' })),
    post('m', null, proxied(1)),
    post('m', {}, proxied(1)),
    post('m', { n: 9007199254740991, f: 1.5, t: true, nil: null, list: [1, [2], {}], text: 'a "b" \\ / \n é 🏃' }, proxied(1)),
    { do: 'proxy', method: 'POST', nsid: 'm', params: [['ignored', 'yes']], body: { a: 1 }, atprotoProxy: 'did:web:x#y', answers: [proxied(1)] },
  ] },

  // Row 12, and the rest of the space read.
  { name: 'row 12: the space read says not authenticated', storage: saved(A, 'abc'), steps: [init(confirmed(A)), read(['to.atpota.tracker.entry'], null, J(401, { success: false, authenticated: false })), read(['to.atpota.tracker.entry'], null, J(401, { success: false, authenticated: false }))] },
  { name: 'a space read', storage: saved(A, 'abc'), steps: [
    init(confirmed(A)),
    read(['to.atpota.tracker.challengeParticipant', 'to.atpota.tracker.entry'], null, proxied(SPACE_READ)),
    read(['to.atpota.tracker.entry'], [A, B], proxied({ ...SPACE_READ, partial: false, failures: [] })),
    read([], [], proxied({ records: [], members: [] })),
    read(['a.b'], null, J(200, { success: true })),
    read(['a.b'], null, J(200, { success: true, data: null })),
    read(['a.b'], null, T(200, HTML)),
  ] },
  { name: 'a space read that fails', storage: saved(A, 'abc'), steps: [
    init(confirmed(A)),
    read(['a.b'], null, J(401, { success: false, error: 'Missing authorization' })),
    read(['a.b'], null, J(400, { success: false, error: 'A valid space URI is required' })),
    read(['a.b'], null, J(403, { success: false, error: 'Credential refused', code: 'Forbidden' })),
    read(['a.b'], null, J(503, { success: false, authenticated: false })),
    read(['a.b'], null, T(502, HTML)),
    read(['a.b'], null, J(200, { success: false, error: 'x' })),
    read(['a.b'], null, X),
    read(['a.b'], null, missingGrant),
  ] },
  { name: 'a space read does not note a success', storage: saved(A, 'abc'), steps: [init(X), read(['a.b'], null, proxied(SPACE_READ)), init(grantGone(A)), read(['a.b'], null, proxied(SPACE_READ))] },

  // Uploads.
  { name: 'an upload', storage: saved(A, 'abc'), steps: [
    init(confirmed(A)),
    upload([0, 1, 2, 250, 251, 252, 253, 254, 255], undefined, proxied(BLOB)),
    upload([255, 216, 255], 'image/jpeg', proxied(BLOB)),
    upload([], '', proxied(BLOB)),
    upload([104], null, J(200, { success: true })),
    upload([104, 105], 'text/plain', T(200, HTML)),
    upload(Array.from({ length: 256 }, (_, i) => i), 'application/octet-stream', proxied(BLOB)),
  ] },
  { name: 'an upload that fails', storage: saved(A, 'abc'), steps: [
    init(confirmed(A)),
    upload([1], 'image/png', J(401, { success: false, error: 'Invalid or expired session' })),
    upload([1], 'image/png', J(401, { success: false, error: 'Session expired. Please re-authenticate.', code: 'SESSION_EXPIRED' })),
    upload([1], 'image/png', J(400, { success: false, error: 'Missing blob data' })),
    upload([1], 'image/png', T(413, 'Request Entity Too Large')),
    upload([1], 'image/png', J(500, { success: false })),
    upload([1], 'image/png', J(200, { success: false })),
    upload([1], 'image/png', X),
    upload([1], 'image/png', J(401, { success: false, error: 'OAuth session not found or expired. Please re-authenticate.', code: 'OAUTH_SESSION_MISSING' })),
    upload([1], 'image/png', proxied(BLOB)),
  ] },
  { name: 'an upload does not note a success', storage: saved(A, 'abc'), steps: [init(X), upload([1], 'image/png', proxied(BLOB)), init(grantGone(A)), upload([1], 'image/png', proxied(BLOB))] },

  // Row 20: signing out.
  { name: 'row 20: sign out', storage: saved(A, 'abc', profileText(A)), steps: [init(confirmed(A)), out(J(200, { success: true, message: 'Logged out successfully' })), get(...LIST), reval(), init()] },
  { name: 'row 20: the logout request fails', storage: saved(A, 'abc', profileText(A)), steps: [init(confirmed(A)), out(X), init()] },
  { name: 'sign out: a 500', storage: saved(A, 'abc'), steps: [init(confirmed(A)), out(T(500, HTML)), out()] },
  { name: 'sign out while offline and expired', storage: saved(A, 'abc', profileText(A)), steps: [init(X), get(...LIST, expired), out(X), reval()] },
  { name: 'sign out of a dead session', storage: saved(A, 'abc', profileText(A)), steps: [init(expired), out(), init()] },
  { name: 'sign out, then sign in', storage: saved(A, 'abc'), steps: [init(confirmed(A)), out(J(200, {})), back({ session: 'def', did: B }, grantGone(B)), out(J(200, {}))] },

  // The network comes and goes.
  { name: 'offline, then online', online: false, storage: saved(A, 'abc', profileText(A)), steps: [init(), net(true), init(confirmed(A)), net(false), init(), reval(expired)] },
]

/* ---- drawn scenarios ----------------------------------------------------------------- */

const CODES = [undefined, undefined, 'FRONTEND_SESSION_INVALID', 'OAUTH_SESSION_MISSING', 'SESSION_EXPIRED', 'VALIDATION_TRANSIENT_ERROR', 'RecordNotFound', 'InvalidRequest', '']
const ERRORS = [undefined, undefined, 'Invalid or expired session', 'boom', '', 'Could not locate record: at://did:plc:x/a.b/c']
const FLAGS = [undefined, true, true, false, false, null, 0, 1, 'yes', '']
const STATUSES = [200, 200, 200, 200, 201, 204, 300, 400, 401, 401, 401, 403, 404, 408, 429, 500, 502, 503, 599]

function drawUser(r, did) {
  if (r.chance(0.15)) return undefined
  if (r.chance(0.05)) return null
  const user = { did: r.chance(0.9) ? did : r.pick([A, B]) }
  if (r.chance(0.6)) user.handle = r.pick(['x.test', 'alice.test', ''])
  if (r.chance(0.4)) user.displayName = r.pick(['X', 'Älice 🏃', '', null])
  if (r.chance(0.3)) user.avatar = r.pick(['https://cdn.test/a.jpg', null])
  if (r.chance(0.3)) user.followersCount = r.int(0, 9)
  return user
}

function drawBody(r, did) {
  const body = {}
  const set = (k, v) => {
    if (v !== undefined) body[k] = v
  }
  set('success', r.pick([undefined, true, true, false, 0, 'false']))
  set('authenticated', r.pick(FLAGS))
  set('oauthSessionMissing', r.pick([undefined, undefined, false, true, 1, 0]))
  set('code', r.pick(CODES))
  set('error', r.pick(ERRORS))
  set('capabilities', r.pick([undefined, { spaces: true }, { spaces: false }, {}, null, { spaces: 1 }, true]))
  set('user', drawUser(r, did))
  set('data', r.pick([undefined, undefined, null, LISTED, SPACE_READ, BLOB, { uri: 'at://x', cid: 'c' }, [1], 'text', 0]))
  return body
}

// An answer to a request for `pathname`: mostly what that endpoint sends,
// sometimes any status with any body.
function drawAnswer(r, pathname, did) {
  if (r.chance(0.12)) return X
  if (r.chance(0.08)) return T(r.pick(STATUSES), r.pick([HTML, '', '7', '"text"', '[]', '{"success":']))
  if (r.chance(0.35)) return J(r.pick(STATUSES), drawBody(r, did))
  if (pathname === '/oauth/session') return r.pick([confirmed(did), confirmed(did), confirmed(did, { capabilities: { spaces: false } }), grantGone(did), expired, noHeader, transient, missingGrant, J(200, { authenticated: false })])
  if (pathname === '/oauth/proxy') return r.pick([proxied(LISTED), proxied(LISTED), proxied({}), expired, missingGrant, NOT_FOUND, transient, J(401, { code: 'SESSION_EXPIRED' }), J(200, { success: false, error: 'x' })])
  if (pathname === '/spaces/read') return r.pick([proxied(SPACE_READ), proxied(SPACE_READ), J(401, { success: false, authenticated: false }), missingGrant, J(503, { success: false, authenticated: false })])
  if (pathname === '/oauth/upload-blob') return r.pick([proxied(BLOB), proxied(BLOB), J(401, { success: false, error: 'Invalid or expired session' }), missingGrant, J(401, { code: 'SESSION_EXPIRED' })])
  return r.pick([J(200, { success: true }), T(500, HTML)])
}

function drawStorage(r) {
  const did = r.pick([A, A, B])
  const token = r.pick(['abc', 'abc', 'def', ''])
  const profile = r.pick([undefined, profileText(did), profileText(did), profileText(did === A ? B : A), '{}', 'not json', profileText(did, { capabilities: { spaces: false } }), `{"session":{"did":"${did}"}}`])
  const kind = r.int(0, 9)
  if (kind === 0) return {}
  if (kind === 1) return { [ACTIVE_DID_KEY]: did }
  if (kind === 2) return { [SESSION_PREFIX + did]: token }
  return saved(did, token, profile)
}

function drawStep(r) {
  const kind = r.pick(['initialize', 'initialize', 'callback', 'revalidate', 'revalidate', 'revalidateTwice', 'proxy', 'proxy', 'proxy', 'proxy', 'readSpace', 'upload', 'signOut', 'net'])
  switch (kind) {
    case 'callback': {
      const params = {}
      if (r.chance(0.8)) params.session = r.pick(['abc', 'def', 'ghi', ''])
      if (r.chance(0.8)) params.did = r.pick([A, B, ''])
      if (r.chance(0.3)) params.error = r.pick(['access_denied', 'User denied it', ''])
      return { do: kind, query: tripQuery(params) }
    }
    case 'proxy':
      return r.chance(0.6)
        ? { do: kind, method: 'GET', nsid: LIST[0], params: [['repo', r.pick([A, B])], ['collection', 'to.atpota.tracker.entry'], ['limit', r.pick([1, 100])], ['cursor', r.pick([null, '3k1', 'a+b c'])]] }
        : { do: kind, method: 'POST', nsid: PUT[0], params: [], body: r.pick([PUT[1], null, {}]) }
    case 'readSpace':
      return { do: kind, space: SPACE, collections: r.pick([['to.atpota.tracker.entry'], ['a.b', 'c.d']]), ...(r.chance(0.3) ? { dids: r.pick([[A], [A, B], []]) } : {}) }
    case 'upload':
      return { do: kind, bytes: Array.from({ length: r.int(0, 5) }, () => r.int(0, 255)), ...(r.chance(0.7) ? { encoding: r.pick(['image/jpeg', 'image/png', '']) } : {}) }
    case 'net':
      return { do: kind, online: r.chance(0.5) }
    default:
      return { do: kind }
  }
}

function drawScenario(r, index) {
  const steps = []
  for (let i = r.int(3, 6); i > 0; i--) steps.push(drawStep(r))
  return { name: `drawn ${index}`, storage: drawStorage(r), online: r.chance(0.8), steps, draw: r }
}

/* ---- running a scenario ----------------------------------------------------------------- */

const GLOBALS = ['window', 'localStorage', 'sessionStorage', 'fetch', 'navigator', 'setTimeout']

function fakeStorage(seed = {}) {
  const m = new Map(Object.entries(seed))
  return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: (k) => m.delete(k), _m: m }
}

// A value with what the JS holds as null, undefined or false left out, at
// every level of an object. Lists are kept as they are.
function lean(v) {
  if (v === null || v === undefined || v === false) return undefined
  if (Array.isArray(v)) return v
  if (typeof v !== 'object') return v
  const o = {}
  for (const [k, x] of Object.entries(v)) {
    const y = lean(x)
    if (y !== undefined) o[k] = y
  }
  return o
}

// What no backend sends and the port reads otherwise (the header says).
function leftOut(answer) {
  if (answer.throws) return null
  let data
  try {
    data = JSON.parse(answer.body)
  } catch {
    return null
  }
  if (data === null) return 'a body that is the JSON null'
  if (typeof data !== 'object' || Array.isArray(data)) return null
  if ('code' in data && (typeof data.code !== 'string' || data.code in {})) return `the code ${JSON.stringify(data.code)}`
  if ('error' in data && typeof data.error !== 'string') return 'an error that is not text'
  if (data.user && (typeof data.user !== 'object' || typeof data.user.did !== 'string' || !data.user.did)) return 'a user with no did'
  for (const k of ['handle', 'displayName', 'avatar']) {
    const v = data.user?.[k]
    if (v != null && typeof v !== 'string') return `a user whose ${k} is not text`
  }
  return null
}

async function runScenario(clients, scenario, fail) {
  const { BackendOAuthClient } = scenario.backend === false ? clients.none : clients.set
  const local = fakeStorage(scenario.storage || {})
  let online = scenario.online !== false
  let href = `${ORIGIN}/`
  let asked = []
  let queued = []
  let used = []
  let timer = null
  let timeout = null
  // The client catches what fetch throws, so a fault found inside the fake
  // fetch is kept here and raised once the step has ended.
  let fault = null
  const faulty = (message) => {
    fault = fault || `bff.mjs: ${scenario.name}: ${message}`
    throw new TypeError('fetch failed')
  }

  const window = {
    location: {
      origin: ORIGIN,
      get href() {
        return href
      },
      set href(v) {
        href = v
      },
      get pathname() {
        return new URL(href).pathname
      },
    },
    history: { replaceState() {} },
  }
  const realSetTimeout = globalThis.setTimeout
  const fakes = {
    window,
    localStorage: local,
    sessionStorage: fakeStorage(),
    navigator: {
      get onLine() {
        return online
      },
    },
    // The one timer the client sets is the session check's.
    setTimeout: (fn, ms, ...rest) => {
      timer = ms
      return realSetTimeout(fn, ms, ...rest)
    },
    fetch: async (url, init = {}) => {
      const request = { method: init.method || 'GET', url: String(url), headers: { ...(init.headers || {}) } }
      if (init.body != null) request.body = String(init.body)
      if (init.signal) {
        if (timer == null) faulty('a request carried a signal and no timer was set')
        request.timeout = timer / 1000
        timeout = timer / 1000
      }
      timer = null
      asked.push(request)
      let answer
      if (queued.length) answer = queued.shift()
      else if (scenario.draw) answer = drawAnswer(scenario.draw, new URL(request.url).pathname, client.userDid || A)
      else faulty(`${request.method} ${request.url} has no answer on its step`)
      const why = leftOut(answer)
      if (why) {
        if (!scenario.draw) faulty(`an answer has ${why}; take it off the list`)
        answer = X
      }
      used.push(answer)
      if (answer.throws) throw new TypeError('fetch failed')
      return { ok: answer.status >= 200 && answer.status <= 299, status: answer.status, json: async () => JSON.parse(answer.body) }
    },
  }

  const before = {}
  for (const k of GLOBALS) {
    before[k] = Object.getOwnPropertyDescriptor(globalThis, k)
    Object.defineProperty(globalThis, k, { value: fakes[k], configurable: true, writable: true })
  }
  let client
  let emitted = []
  // A page load: a new client over the same storage, with the step's
  // listener on it.
  const load = () => {
    client = new BackendOAuthClient()
    client.onChange((s) => emitted.push(lean({ offline: s.offline, needsSignIn: s.needsSignIn, reason: s.signInReason, session: s.session }) || {}))
  }
  try {
    load()

    const storageNow = () => {
      const tokens = {}
      const profiles = {}
      for (const [k, v] of local._m) {
        if (k.startsWith(SESSION_PREFIX)) tokens[k.slice(SESSION_PREFIX.length)] = v
        if (k.startsWith(PROFILE_PREFIX)) profiles[k.slice(PROFILE_PREFIX.length)] = v
      }
      const active = local.getItem(ACTIVE_DID_KEY)
      return { ...(active !== null ? { active } : {}), tokens, profiles }
    }
    const stateNow = () =>
      lean({
        token: client.sessionToken,
        did: client.userDid,
        session: client.session,
        spaces: client.capabilities?.spaces === true,
        authError: client.authError,
        offline: client.offline,
        needsSignIn: client.needsSignIn,
        reason: client.signInReason,
      }) || {}
    const status = (s) => lean({ offline: s.offline, needsSignIn: s.needsSignIn, reason: s.signInReason, session: s.session }) || {}
    // `offline` is a key of the answer exactly when it is authenticated, so
    // leaving out a false one loses nothing.
    const launched = (r) => {
      if ('offline' in r !== (r.authenticated === true)) fail(`bff.mjs: ${scenario.name}: initialize() answered ${JSON.stringify(r)}`)
      return lean({ authenticated: r.authenticated, session: r.session, offline: r.offline }) || {}
    }
    const called = async (promise) => {
      try {
        const value = await promise
        return { ok: true, ...(value !== undefined ? { value } : {}) }
      } catch (e) {
        if (e instanceof TypeError && e.message === 'fetch failed') return { threw: { network: true, message: e.message } }
        if (!(e instanceof Error) || e instanceof TypeError) fail(`bff.mjs: ${scenario.name}: the client threw ${e?.stack || e}`)
        return { threw: lean({ message: e.message, code: e.code, status: e.status }) }
      }
    }

    let lastStorage = JSON.stringify(storageNow())
    let lastState = null
    const steps = []
    for (const given of scenario.steps) {
      let { answers, ...step } = given
      // A drawn upload with no session becomes a call the port also makes.
      if (step.do === 'upload' && (!client.sessionToken || !client.agent)) {
        if (!scenario.draw) fail(`bff.mjs: ${scenario.name}: an upload with no session; take it off the list`)
        step = { do: 'proxy', method: 'GET', nsid: LIST[0], params: LIST[1] }
      }
      asked = []
      used = []
      emitted = []
      queued = [...(answers || [])]
      let result
      switch (step.do) {
        case 'initialize':
          href = `${ORIGIN}/`
          result = launched(await client.initialize())
          break
        case 'callback': {
          // A sign-in this browser started: its nonce is in storage, and
          // the trip comes back to a new page.
          const nonce = '0123456789abcdef0123456789abcdef'
          local.setItem(SIGN_IN_KEY, JSON.stringify([{ nonce, at: Date.now() }]))
          href = `${ORIGIN}/?signin=${nonce}${step.query ? `&${step.query}` : ''}`
          load()
          result = launched(await client.initialize())
          // Without a backend initialize() returns before it reads the address.
          if (scenario.backend !== false && local.getItem(SIGN_IN_KEY) !== null) fail(`bff.mjs: ${scenario.name}: the callback's nonce was not spent`)
          local.removeItem(SIGN_IN_KEY)
          break
        }
        case 'revalidate':
          result = status(await client.revalidate())
          break
        case 'revalidateTwice': {
          const [first, second] = await Promise.all([client.revalidate(), client.revalidate()])
          if (JSON.stringify(first) !== JSON.stringify(second)) fail(`bff.mjs: ${scenario.name}: two revalidate() calls at once answered differently`)
          result = status(first)
          break
        }
        case 'proxy':
          result = await called(client.proxyCall(step.method, step.nsid, Object.fromEntries(step.params), step.body ?? null, { atprotoProxy: step.atprotoProxy }))
          break
        case 'readSpace':
          result = await called(client.readSpace(step.space, step.collections, step.dids ? { dids: step.dids } : {}))
          break
        case 'upload': {
          const got = await called(client.agent.uploadBlob(new Uint8Array(step.bytes), step.encoding !== undefined ? { encoding: step.encoding } : {}))
          result = got.ok ? { ok: true, ...(got.value.data !== undefined ? { value: got.value.data } : {}) } : got
          break
        }
        case 'signOut':
          // hooks/useAuth.js#signOutEverywhere then reloads the page to '/'.
          await client.signOut()
          load()
          break
        case 'net':
          online = step.online
          break
        default:
          fail(`bff.mjs: ${scenario.name}: no step called ${step.do}`)
      }
      // _noteSuccess starts a session check and does not wait for it: the
      // one request a proxy call makes past its own.
      const background = step.do === 'proxy' && asked.length === 2
      if (step.do === 'proxy' && asked.length > 2) fail(`bff.mjs: ${scenario.name}: a proxy call made ${asked.length} requests`)
      if (background && new URL(asked[1].url).pathname !== '/oauth/session') fail(`bff.mjs: ${scenario.name}: a proxy call's second request went to ${asked[1].url}`)
      while (client._revalidating) await client._revalidating
      await new Promise((resolve) => setImmediate(resolve))
      if (fault) fail(fault)
      if (queued.length) fail(`bff.mjs: ${scenario.name}: step ${steps.length + 1} (${step.do}) left ${queued.length} of its answers unused`)

      const storage = storageNow()
      const changed = JSON.stringify(storage) !== lastStorage
      lastStorage = JSON.stringify(storage)
      const state = stateNow()
      const moved = JSON.stringify(state) !== lastState
      lastState = JSON.stringify(state)
      steps.push({
        ...step,
        ...(used.length ? { answers: used } : {}),
        ...(asked.length ? { requests: asked } : {}),
        ...(background ? { background: true } : {}),
        ...(result !== undefined ? { result } : {}),
        ...(emitted.length ? { emitted } : {}),
        ...(moved ? { state } : {}),
        ...(changed ? { storage } : {}),
      })
    }
    return {
      scenario: {
        name: scenario.name,
        ...(scenario.backend === false ? { backend: false } : {}),
        ...(scenario.online === false ? { online: false } : {}),
        storage: scenario.storage || {},
        steps,
      },
      timeout,
    }
  } finally {
    for (const k of GLOBALS) {
      if (before[k]) Object.defineProperty(globalThis, k, before[k])
      else delete globalThis[k]
    }
  }
}

/* ---- the fixture ------------------------------------------------------------------------- */

// Handles as a person types them, and what else `handle` carries: a DID, a
// host's address for a new account.
const HANDLES = [
  'alice.bsky.social',
  'did:plc:alice',
  'did:web:example.com',
  'https://pds.example.com',
  'https://bsky.social/',
  '@alice.test',
  'Alice.Test',
  ' alice.test ',
  'a b+c&d=e/f?g#h',
  'é.test',
  '🏃.test',
  "a~*-._!'()",
  '',
  '%41lice.test',
]

async function clientFixture(fail, more = ONCE) {
  const clients = { set: await bundleClient(BACKEND, fail), none: await bundleClient('', fail) }
  const { times, seed } = more

  const scenarios = []
  let timeout = null
  const keep = (ran) => {
    scenarios.push(ran.scenario)
    if (ran.timeout != null) {
      if (timeout != null && timeout !== ran.timeout) fail('bff.mjs: the session check was timed two ways')
      timeout = ran.timeout
    }
  }
  for (const scenario of SCENARIOS) keep(await runScenario(clients, scenario, fail))
  const r = random(401 + seed)
  for (let i = 0; i < 60 * times; i++) keep(await runScenario(clients, drawScenario(r, i + 1), fail))
  if (timeout == null) fail('bff.mjs: no session check was timed')

  // signIn()'s own lines, for the callback the app names.
  const logins = HANDLES.map((handle) => {
    const u = new URL(`${BACKEND}/oauth/login`)
    u.searchParams.set('handle', handle)
    u.searchParams.set('redirect_uri', CALLBACK)
    return { handle, callback: CALLBACK, url: u.toString() }
  })

  return {
    about:
      'oauth-client-backend.js#BackendOAuthClient, bundled with VITE_BACKEND_URL set and run step by step against a fake window, localStorage, navigator and fetch (ios/Tools/trackerkit-data/bff.mjs says what each key holds). In state, result and emitted a key is absent where the JS has null, undefined or false.',
    backend: BACKEND,
    origin: ORIGIN,
    timeout,
    scenarios,
    logins,
  }
}

/* ---- registration ------------------------------------------------------------------------ */

const FIXTURES = {
  'js-bff-client': (fail, more) => clientFixture(fail, more),
}

export default function register({ fixture, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(fail), { zone: LONDON, depth: 4 })
}

/**
 * A larger comparison than the committed one: the same list, with `times`
 * as many drawn scenarios from a seed moved on by `seed`. Nothing here
 * writes a file. A script outside the repo imports this, writes the answer
 * as `js-bff-client.json` into a scratch folder, and runs BFFClientTests
 * with TRACKERKIT_BFF_FIXTURES naming that folder:
 *
 *   fs.writeFileSync(`${dir}/js-bff-client.json`, JSON.stringify(await build('js-bff-client', { fail, times: 40, seed: 1000 })))
 *
 * `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { fail, times = 1, seed = 0 }) {
  return FIXTURES[name](fail, { times, seed })
}
