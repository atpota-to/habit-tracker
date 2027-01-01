// --variant deleting:<state> and deleted:<left>: Delete account's own pages
// (docs/design/account-deletion.md §13.3 to §13.5), each line of them, over
// the fixture account. shoot.mjs takes the word off the variant and gives it
// here; the rest of the variant is the fixture's.
//
//   deleting:<state>  a deletion begun on this device: its flag is seeded, so
//       every address draws the question. `question` stays there; any other
//       state presses "Go on deleting" and has the fake host, server or
//       device do what brings the state on.
//   deleted:<left>    the done page: its note is seeded and nobody is in (with
//       --accounts, the account carried on as).
//
// Without either, the fake backend and host still delete, so
// `/settings/delete-account --click "Delete my data" --click "Delete it all"`
// runs the real thing to its end.
import { NS } from './fixture.mjs'
import { billingOf } from './flags.mjs'

const HOST = 'bsky.social'
const HOUR = 3600

const refused = (status, code, more = {}) => ({ status, body: { success: false, error: code || 'Refused', ...(code ? { code } : {}), ...more } })
const said = (data) => ({ status: 200, body: { success: true, data } })
// What one call was: `xrpc` the host's method without its prefix, or `route` one of our server's.
const only = (xrpc, answer) => (c) => (c.xrpc === xrpc ? answer : null)
const host = (answer) => (c) => (c.xrpc && !c.xrpc.startsWith('space.') && !c.xrpc.startsWith('memberspace.') ? answer : null)
const server = (answer) => (c) => (c.route === '/account/delete' ? answer : null)
const empty = (c) => (c.xrpc === 'repo.describeRepo' ? said({ did: c.did, handle: '', collections: [] }) : null)

/**
 * Each state: `says` the words it is there on, `answer(call)` what is
 * answered (a response, 'hold' until the shot, or null for the fixture's
 * own), `fast` to run the waits between tries short, `page` a script the page
 * starts with, `flag` what its flag holds besides, `spaces` when the host has
 * them, `session` what /oauth/session adds.
 */
const DELETING = {
  question: {},
  'question-0': { flag: { deleted: 0 } },
  records: { says: '640 of 1,316 deleted', answer: host('hold') },
  'records-past': { says: '1,340 deleted', flag: { deleted: 1340 }, answer: host('hold') },
  spaces: { says: 'Deleting your private spaces.', spaces: true, answer: (c) => empty(c) || (c.xrpc?.startsWith('space.') ? 'hold' : null) },
  server: { says: 'Deleting what our server keeps.', answer: (c) => empty(c) || server('hold')(c) },
  device: { says: 'Clearing this device.', answer: empty, page: 'database' },
  elsewhere: { says: 'It’s going on in another tab.', page: 'lock', stay: true },
  offline: { says: 'You’re offline.', page: 'offline' },
  limit: { says: 'It goes on at about', answer: only('repo.describeRepo', refused(429, null, { retryAfter: 80 * 60 })) },
  'limit-tomorrow': { says: 'tomorrow at about', answer: only('repo.describeRepo', refused(429, null, { retryAfter: 12 * HOUR + 50 * 60 })) },
  silent: { says: 'isn’t answering.', fast: true, answer: host(refused(502)) },
  refused: { says: 'refused to delete', answer: (c) => (c.xrpc === 'repo.applyWrites' || (c.xrpc === 'repo.deleteRecord' && /\.(number|list)$/.test(c.body.collection)) ? refused(400, 'InvalidRequest') : null) },
  'refused-1': { says: 'refused to delete 1 record.', answer: (c) => (c.xrpc === 'repo.applyWrites' ? refused(400, 'InvalidRequest') : c.xrpc === 'repo.deleteRecord' && c.body.collection.endsWith('.preferences') ? refused(400, 'InvalidRequest') : null) },
  deactivated: { says: 'Your account is deactivated', answer: host(refused(400, 'RepoDeactivated')) },
  barred: { says: 'doesn’t let any app change', answer: host(refused(400, 'RepoTakendown')) },
  scope: { says: 'Sign in again first', session: { grants: { generic: false, collections: [], missingAppCollections: [`${NS}.checkin`] } } },
  signin: { says: 'Sign in again to go on.', answer: host(refused(401, 'OAUTH_SESSION_MISSING')), session: { oauthSessionMissing: true } },
  busy: { says: 'Something else is still saving', fast: true, answer: writer() },
  'spaces-unread': { says: 'Your private spaces didn’t load', fast: true, spaces: true, answer: (c) => empty(c) || (c.xrpc?.startsWith('space.') ? refused(502) : null) },
  'server-silent': { says: 'so what it keeps isn’t deleted yet.', fast: true, answer: (c) => empty(c) || server(refused(503, 'SERVER_DELETE_FAILED'))(c) },
  'device-stuck': { says: 'This device wouldn’t let go', answer: empty, page: 'keys' },
}

// Something that saves another record whenever a list has come to its end.
function writer() {
  let n = 0
  return (c) => {
    if (c.xrpc === 'repo.describeRepo') return said({ did: c.did, handle: '', collections: [`${NS}.entry`] })
    if (c.xrpc === 'repo.listRecords') return said({ records: [{ uri: `at://${c.did}/${NS}.entry/late${(n += 1)}`, cid: 'bafyreipreview', value: {} }] })
    return null
  }
}

const LEFT = { records: null, count: 0, spaces: null, other: [] }
const DELETED = {
  nothing: {},
  refused: { left: { records: 'refused', count: 3 } },
  'refused-1': { left: { records: 'refused', count: 1 } },
  deactivated: { left: { records: 'deactivated' } },
  barred: { left: { records: 'barred' } },
  silent: { left: { records: 'silent', spaces: 'known' } },
  signin: { left: { records: 'signin' } },
  busy: { left: { records: 'busy' } },
  spaces: { left: { spaces: 'known' } },
  'spaces-perhaps': { left: { spaces: 'perhaps' } },
  other: { left: { other: ['habit', 'target'] } },
  stripe: { stripe: 'cancelled' },
  'stripe-pending': { stripe: 'pending' },
  billing: { billing: [{ provider: 'apple', renews: true, until: '2027-03-03T12:00:00Z' }, { provider: 'patreon', renews: null, until: null }] },
  'spaces-off': { spacesOff: true },
  // Deleted on another device: this one, signed in, hears it from our server.
  heard: { heard: true, answer: (c) => (c.route === '/oauth/session' || c.route === '/oauth/proxy' ? { status: 401, body: { success: false, authenticated: false, error: 'This account’s data was deleted', code: 'DATA_DELETED' } } : null) },
}

export const DELETION_VARIANTS = [...Object.keys(DELETING).map((s) => `deleting:${s}`), ...Object.keys(DELETED).map((s) => `deleted:${s}`)]

/** A --variant's deletion and what is left of it for the fixture: `{ deletion, rest }`, both null when there is none. */
export function parseDeletion(variant) {
  const words = String(variant || '')
    .split(',')
    .map((w) => w.trim())
    .filter(Boolean)
  const mine = words.filter((w) => /^delet(ing|ed):/.test(w))
  if (!mine.length) return { deletion: null, rest: variant || null }
  if (mine.length > 1) throw new Error(`--variant ${mine.join(',')}: one of them at a time`)
  if (!DELETION_VARIANTS.includes(mine[0])) throw new Error(`--variant ${mine[0]}: want ${DELETION_VARIANTS.join(' | ')}`)
  const [kind, state] = mine[0].split(':')
  return { deletion: { kind, state, ...(kind === 'deleting' ? DELETING : DELETED)[state] }, rest: words.filter((w) => w !== mine[0]).join(',') || null }
}

/** The name its shots have, whatever address they were taken at. */
export const deletionName = (d) => `${d.kind}-${d.state}`

/** What the device holds as the page opens: `{ key: value }`. */
export function deletionStorage(d, { did, handle }) {
  if (d.heard) return {}
  if (d.kind === 'deleted') return { 'tracker-deleted': JSON.stringify({ v: 1, handle, host: HOST, spacesOff: !!d.spacesOff, stripe: d.stripe || null, billing: d.billing || [], left: { ...LEFT, ...d.left } }) }
  return { [`tracker-deleting-${did}`]: JSON.stringify({ v: 1, handle, deleted: 640, total: 1316, spaces: [], billing: [], plan: null, device: null, ...d.flag }) }
}

/** Which phase of the app it is (src/app/gate.js); after `heard` the next account here, if any, in first run. */
export const deletionPhase = (d) => (d.heard ? ['signed-out', 'onboarding'] : d.kind)

/** What /oauth/session says besides (§9.2). */
export const deletionSession = (d) => ({ issuer: `https://${HOST}`, ...d?.session })

/**
 * The answer to a call to the fake backend: a response, 'hold', or null for
 * the fixture's own. Without a variant it deletes what it is asked to.
 */
export function deletionAnswer(d, { route, http, xrpc, postData, did, repo, stripe = null }) {
  let body = {}
  try {
    body = JSON.parse(postData || '{}')
  } catch {}
  const method = route === '/oauth/proxy' ? String(xrpc || '').replace(/^com\.atproto\./, '') : null
  const out = d?.answer?.({ route, xrpc: method, body, did })
  if (out === 'hold') return out
  const answer = out || own()
  return answer && { status: answer.status, contentType: 'application/json', headers: { 'cache-control': 'no-store' }, body: JSON.stringify(answer.body) }

  function own() {
    if (route === '/account/delete' && http === 'POST') return { status: 200, body: { success: true, again: false, recordsLeft: [], support: { stripe: stripe === 'supporter' ? 'cancelled' : null, billing: billingOf(stripe) } } }
    // A batch of deletes; new records together are shoot.mjs's, as any write is.
    if (method === 'repo.applyWrites' && body.writes?.every((w) => w.$type?.endsWith('#delete'))) {
      for (const w of body.writes) repo.del(w.collection, w.rkey)
      return { status: 200, body: { success: true, data: { commit: { cid: 'bafyreipreviewdel', rev: '1' } } } }
    }
    return null
  }
}

/** Runs in the page before anything else: the device a state is about. */
export function deletionPage({ page, fast, did }) {
  if (fast) {
    // The waits between tries, forty times as fast; what is drawn is the same.
    const from = performance.now()
    const now = performance.now.bind(performance)
    performance.now = () => from + (now() - from) * 40
    const later = window.setTimeout.bind(window)
    window.setTimeout = (fn, ms, ...args) => later(fn, ms >= 1000 ? ms / 40 : ms, ...args)
  }
  if (page === 'offline') {
    // The network goes as they press.
    let gone = false
    window.addEventListener('click', () => (gone = true), true)
    Object.defineProperty(Navigator.prototype, 'onLine', { configurable: true, get: () => !gone })
    const real = window.fetch.bind(window)
    window.fetch = (...args) => (gone ? Promise.reject(new TypeError('Failed to fetch')) : real(...args))
  }
  if (page === 'lock') navigator.locks.request(`tracker-deleting-${did}`, () => new Promise(() => {}))
  if (page === 'database') {
    // The queue's database never answers when it is asked to let go, and the
    // app's own patience (10 s) outlasts the shot.
    const open = IDBDatabase.prototype.transaction
    IDBDatabase.prototype.transaction = function (names, mode, ...rest) {
      return mode === 'readwrite' ? { objectStore: () => ({ getAll: () => ({}), put: () => ({}), delete: () => ({}) }), abort() {} } : open.call(this, names, mode, ...rest)
    }
    const later = window.setTimeout.bind(window)
    window.setTimeout = (fn, ms, ...args) => later(fn, ms === 10_000 ? 600_000 : ms, ...args)
  }
  if (page === 'keys') {
    const remove = Storage.prototype.removeItem
    Storage.prototype.removeItem = function (key) {
      if (!String(key).startsWith('tracker-share-')) remove.call(this, key)
    }
    localStorage.setItem(`tracker-share-${did}`, '{}')
  }
}

/**
 * After a step of a deletion's: it goes on by itself, and reloads the page as
 * it ends, stops or lets go of a device. Waits until what is drawn has stood
 * still for a second.
 */
export async function settleDeletion(page) {
  const drawn = () => page.evaluate(() => `${document.documentElement.dataset.app} ${document.querySelector('main')?.innerText || ''}`).catch(() => null)
  let last
  let since = Date.now()
  for (const end = Date.now() + 30_000; Date.now() < end; ) {
    const now = await drawn()
    if (now === null || now !== last || now.startsWith('booting')) since = Date.now()
    else if (Date.now() - since > 1000) return
    last = now
    await new Promise((r) => setTimeout(r, 100))
  }
}

/** Presses "Go on deleting" and waits for the state's own words. */
export async function playDeletion(page, d) {
  if (!d?.says) return
  if (!d.stay) await page.getByRole('button', { name: 'Go on deleting' }).click()
  await page.getByText(d.says, { exact: false }).locator('visible=true').first().waitFor({ timeout: 30_000 })
}
