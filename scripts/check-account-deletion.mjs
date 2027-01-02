// Delete account (docs/design/account-deletion.md §16), in five parts:
//
//   lists    every collection, space type and storage key the app has is in
//            the lists a deletion goes by, and the other way round
//   model    utils/accountDeletion.js: the order, the flag and the note, what
//            follows each failure, every word of §13
//   runs     the real client, stores, runner and gate, bundled and run in
//            pages over a pretend host and server (deletion-world.mjs): a
//            person presses, answers fail at every call number in turn, the
//            page is closed after every single effect in turn, and at every
//            effect the rules of §1 are looked at
//   device   what a tab may still write, and what a device that hears of a
//            deletion elsewhere does
//   presses  the questions as the pages ask them (their hooks): pressed
//            twice, in the wrong order, and left in the middle
//
//   node scripts/check-account-deletion.mjs [part …] [--quiet]
//
// The long loops are shared out among worker threads.
import fs from 'node:fs'
import { createRequire } from 'node:module'
import os from 'node:os'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { Worker, isMainThread, parentPort } from 'node:worker_threads'
import * as M from '../src/utils/accountDeletion.js'
import { APP_NAME, CONTACT_EMAIL } from '../src/constants/app.js'
import { APP, BFF, FakeStorage, NS, PDS, World, bundleApp } from './deletion-world.mjs'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const A = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa'
const B = 'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb'
const HOUR = 3600 * 1000

let failed = 0
let passed = 0
const quiet = process.argv.includes('--quiet')
const said = (name) => {
  passed += 1
  if (!quiet) console.log(`ok    ${name}`)
}
async function check(name, fn) {
  try {
    await fn()
    said(name)
  } catch (e) {
    failed += 1
    console.log(`FAIL  ${name}\n      ${e.message}${process.env.TRACE ? `\n${e.stack}` : ''}`)
  }
}
const show = (v) => (typeof v === 'string' ? v : JSON.stringify(v))
function ok(cond, what) {
  if (!cond) throw new Error(what)
}
function same(got, want, what) {
  if (JSON.stringify(got) !== JSON.stringify(want)) throw new Error(`${what}\n        got  ${show(got)}\n        want ${show(want)}`)
}

/* ==========================================================================
   A person at a device
   ========================================================================== */


/** The world of most runs: A and B signed in on one device, each with data in two apps and in spaces. */
function setting(app, { records = null, spaces = true, storage = true, locks = true, known = null } = {}) {
  const w = new World({ app })
  const a = w.account(A, 'a.test')
  const b = w.account(B, 'b.test')
  a.known = new Set(M.OUR_COLLECTIONS)
  b.known = a.known
  if (records) for (const [c, n] of Object.entries(records)) a.fill(NS + c, n)
  else {
    a.fill(`${NS}checkin`, 1).fill(`${NS}entry`, 3).fill(`${NS}like`, 1).fill(`${NS}folder`, 1).fill(`${NS}number`, 2).fill(`${NS}habit`, 1).fill(`${NS}block`, 1)
    a.put(`${NS}preferences`, 'self', { onboardedAt: '2026-01-01T00:00:00Z' })
  }
  a.fill('app.bsky.feed.post', 2).fill('buzz.bookhive.book', 1).put('app.bsky.actor.profile', 'self')
  b.fill(`${NS}entry`, 2).fill(`${NS}number`, 1).put(`${NS}preferences`, 'self', { onboardedAt: '2026-01-01T00:00:00Z' })
  const S = {
    personal: `at:space/${A}/${NS}personal/self`,
    made: `at:space/${A}/${NS}group/3made`,
    theirs: `at:space/${B}/${NS}group/3theirs`,
    other: `at:space/${B}/${NS}personal/self`,
  }
  if (spaces) {
    a.space(S.personal, { records: [[A, `${NS}number`, 'p1'], [A, `${NS}entryPart`, 'e1']] })
    a.space(S.made, { members: [B], records: [[A, `${NS}challenge`, 'c1'], [B, `${NS}entry`, 'e9']] })
    b.space(S.theirs, { members: [A], records: [[A, `${NS}entry`, 'e2'], [A, `${NS}number`, 'n2'], [B, `${NS}entry`, 'e3'], [B, `${NS}challenge`, 'c2']] })
    b.space(S.other, { records: [[B, `${NS}number`, 'p1']] })
  }
  const d = w.device({ storage, locks })
  const keys = d.local.map
  const tokens = { [A]: w.signIn(A), [B]: w.signIn(B) }
  keys.set('tracker-backend-did', A)
  for (const [did, handle] of [[A, 'a.test'], [B, 'b.test']]) {
    keys.set(`tracker-backend-session-${did}`, tokens[did])
    for (const k of M.accountKeys(did)) keys.set(k, '{}')
  }
  keys.set('tracker-accounts', JSON.stringify([{ did: A, handle: 'a.test', usedAt: 2 }, { did: B, handle: 'b.test', usedAt: 1 }]))
  keys.set('tracker-last-clock', JSON.stringify({ [A]: `at://${A}/x`, [B]: `at://${B}/x` }))
  keys.set('ui-theme', 'dark')
  if (known) keys.set(`tracker-spaces-${A}`, JSON.stringify(known))
  d.database.rows.set(op(B, 'waiting').key, op(B, 'waiting'))
  d.caches.kept.set(PICTURES, [A, B])
  for (const did of [A, B]) for (const [k, text] of COPY_ROWS) d.database.copy.set(`${did}|${k}`, { key: `${did}|${k}`, text })
  const s = { w, d, a, b, S, tokens, laws: [] }
  s.before = { b: repoOf(b), foreign: foreign(a) }
  w.rule = (what, page) => watch(s, what, page)
  return s
}
// A copy in rows beside the old value, as a page closed between writing the one and letting go of the other leaves them.
const COPY_ROWS = [['', '{"v":1,"at":"0","order":[]}'], ['e|x', '[]'], ['s|trackers', '{"trackers":[]}'], ['s|self', '{}']]
// The pictures looked at here, whoever was in (public/sw-pictures.js).
const PICTURES = 'tracker-pictures-v1'
const repoOf = (acct) => JSON.stringify([...acct.repo].map(([c, r]) => [c, [...r.keys()]]))
const foreign = (acct) => JSON.stringify([...acct.repo].filter(([c]) => !c.startsWith(NS)).map(([c, r]) => [c, [...r.keys()]]))
const op = (did, rkey, more = {}) => ({ key: `${did}::${NS}entry::${rkey}`, did, type: 'put', collection: `${NS}entry`, rkey, space: null, record: { $type: `${NS}entry` }, ts: 1, ...more })
const inUse = (page) => {
  try {
    return page.app?.auth.getOAuthClient().userDid
  } catch {
    return null
  }
}

// The rules, at every effect. A page is only ever told off for its own doing.
function watch(s, what, page) {
  const broken = (why) => s.laws.push(`${why} (effect ${s.w.effects}${page?.dead ? ', a dead page' : ''})`)
  const map = s.d.local.map
  const flag = map.get(`tracker-deleting-${A}`)
  if (what.request) {
    const did = s.w.sessions.get(what.token)?.did
    const gone = what.deletes || []
    if (did === A && gone.length) {
      const theirs = gone.filter((x) => !x.split('|').pop().startsWith(NS))
      if (theirs.length) broken(`deleted what isn’t this app’s: ${theirs.join(', ')}`)
    }
    const deleting = gone.length || what.space || what.path === '/account/delete'
    if (did === A && deleting && !page.pressed) broken(`${what.xrpc || what.path} with nothing pressed on this page`)
    if (did === A && deleting && !flag) broken(`${what.xrpc || what.path} with no flag`)
    if (did === B && deleting) broken(`${what.xrpc || what.path} for the other account`)
    if (did === A && flag && what.sent > s.flagAt && what.xrpc && !gone.length && !what.space) broken(`${what.xrpc} for an account being deleted`)
    if (what.path === '/account/delete' && !what.body.recordsKept && s.a.count() - [...s.a.repo].reduce((n, [c, r]) => n + (c.startsWith(NS) && !s.a.known.has(c) ? r.size : 0), 0) > 0) broken('the server was told before the host was empty')
    if (what.path === '/oauth/logout' && did === A) broken('a sign-out of a session that is being ended')
  }
  if (what.storage) {
    const { key, value } = what
    if (!M.DEVICE_KEYS.some((k) => (k.per === 'account' || k.per === 'prefix' || k.key.endsWith('-') ? key.startsWith(k.key) : key === k.key))) broken(`a key §8.1 doesn’t have: ${key}`)
    if (key === `tracker-deleting-${A}` && value != null && s.flagWas == null && !page.confirming) broken('a flag nobody confirmed')
    // (A session our server says has ended is dropped, as at every launch.)
    if (key === `tracker-deleting-${A}` && s.flagWas == null) s.flagAt = s.w.now
    if (key.includes(B) && inUse(page) !== B && value !== s.keysB?.get(key) && !s.endedB) broken(`the other account’s ${key} changed`)
    if (key === 'tracker-accounts' && !JSON.parse(value || '[]').some((x) => x.did === B)) broken('the other account left the list')
    if (key === 'tracker-deleted' && value != null) {
      if (!s.a.server.gone) broken('done was said before the server had done its part')
      const left = remains(s)
      if (left.length) broken(`done was said with ${left.join(', ')} still here`)
      const note = M.parseNote(value)
      if (M.isAllGone(note)) {
        const host = still(s)
        if (host.length) broken(`everything was said to be gone with ${host.join(', ')} at the host`)
      }
    }
  }
  if (what.database && inUse(page) !== B && s.opsB != null) {
    if (s.d.database.of(B).length !== s.opsB) broken('the other account’s queue or copy was touched')
  }
  // What the app does in B, for B, is B's.
  if (what.request && s.w.sessions.get(what.token)?.did === B && !what.deletes && !what.space) s.before.b = repoOf(s.b)
  if (repoOf(s.b) !== s.before.b) broken('the other account’s records changed')
  if (foreign(s.a) !== s.before.foreign) broken('another app’s records changed')
  for (const [uri, sp] of s.b.spaces) if (uri === s.S.theirs && (sp.repos.get(B)?.size !== 2 || !sp.members.includes(A))) broken('someone else’s group changed')
  if (s.b.spaces.size !== s.spacesB) broken('someone else’s space went')
  s.flagWas = map.get(`tracker-deleting-${A}`) ?? null
  s.keysB = new Map([...map].filter(([k]) => k.includes(B)))
  s.opsB = s.d.database.of(B).length
}
/** What this device still keeps of A, but the flag. */
function remains(s) {
  const { map } = s.d.local
  const out = [...map.keys()].filter((k) => k.includes(A) && k !== `tracker-deleting-${A}`)
  if (JSON.parse(map.get('tracker-last-clock') || '{}')[A]) out.push('the clock')
  if ((map.get('tracker-accounts') || '').includes(A)) out.push('the list’s entry')
  if (map.get('tracker-backend-did') === A) out.push('the pointer')
  const ops = [...s.d.database.rows.values()].filter((o) => o.did === A).length
  if (ops) out.push(`${ops} queued`)
  const rows = s.d.database.of(A).length - ops
  if (rows) out.push(`${rows} rows of its copy`)
  if (s.d.caches.kept.size) out.push('the pictures')
  return out
}
/** What the host still keeps of A's that is this app's. */
function still(s) {
  const out = [...s.a.repo].filter(([c, r]) => c.startsWith(NS) && r.size).map(([c, r]) => `${r.size} ${c.slice(NS.length)}`)
  if (s.a.hostSpaces && s.a.spaces.size) out.push(`${s.a.spaces.size} spaces`)
  const mine = [...s.b.spaces.values()].reduce((n, x) => n + (x.repos.get(A)?.size || 0), 0)
  if (s.a.hostSpaces && mine) out.push(`${mine} in a group`)
  return out
}
function arm(s) {
  s.spacesB = s.b.spaces.size
  s.keysB = new Map([...s.d.local.map].filter(([k]) => k.includes(B)))
  s.opsB = s.d.database.of(B).length
  return s
}

/** Has the page gone? One on its way out is seen off first. */
async function gone(s, p) {
  if (p.leaving) await s.w.until(() => p.dead)
  return !!p.dead
}
/** main.jsx, then AppRoot: a page as far as its gate's phase. */
async function open(s, address = '/', { tab, start = true } = {}) {
  const { w, d } = s
  const p = d.open(address, { tab })
  if (await gone(s, p)) return p
  const { auth, deletion, service } = p.app
  if (deletion.clearingDids().length) await w.of(p, service.finishClearing(auth.getOAuthClient())).catch(() => {})
  if (await gone(s, p)) return p
  await w.of(p, auth.startAuth())
  if (await gone(s, p)) return p
  p.said = deletion.takeSaid()
  p.phase = phaseOf(p)
  if (start && p.phase === 'app') {
    const c = auth.getOAuthClient()
    p.app.store.initTrackers(c.agent, c.userDid, c.session?.handle)
    p.app.spaces.initSpaces(c, c.userDid)
  }
  return p
}
function phaseOf(p) {
  const { auth, deletion, gate } = p.app
  const c = auth.getOAuthClient()
  const phase = gate.gatePhase({
    auth: { isReady: true, isAuthenticated: !!c.userDid && !!c.session },
    store: { status: 'ready', loadedAt: 1, preferences: { value: { onboardedAt: 'x' } } },
    sync: {},
    onboardingOpen: false,
    deletion: { note: deletion.readNote(), clearing: deletion.clearingDids()[0] || null, flag: c.userDid ? deletion.readFlag(c.userDid) : null },
  })
  return phase === 'ready' || phase === 'booting' ? 'app' : phase
}
async function loaded(s, p) {
  ok(await s.w.until(() => p.app.store.getTrackerState().loadedAt), 'the account loads')
  await s.w.pass(3000)
}
const runnerOf = (p) => p.app.service.deletionOf(p.app.deletion.clearingDids()[0] || p.app.auth.getOAuthClient().userDid, p.app.auth.getOAuthClient())
/** The address a host sends them back to, signed in. */
function cameBack(s, to, did) {
  const u = new URL(to)
  ok(u.origin === BFF && u.pathname === '/oauth/login', `a sign-in went to ${to}`)
  ok(u.searchParams.get('handle') === did, `the sign-in was for ${u.searchParams.get('handle')}, not the account`)
  const back = new URL(u.searchParams.get('redirect_uri'))
  ok(back.origin === APP, 'a sign-in that comes back elsewhere')
  back.searchParams.set('session', s.w.signIn(did))
  back.searchParams.set('did', did)
  return back.toString()
}
const viewOf = (p) => p.app.model.deletingView(runnerOf(p).getState())
const confirm = async (s, p) => {
  const c = p.app.auth.getOAuthClient()
  p.pressed += 1
  p.confirming = true
  const said_ = await s.w.of(p, p.app.service.beginDeletion({ did: A, client: c, billing: s.billing ?? [], still: () => true }))
  p.confirming = false
  return said_
}

/**
 * Someone who means it: opens the app, confirms, and presses whatever goes on
 * until the done page has been read, or the account is gone from here.
 * `patience` is how often they try again before they leave the rest,
 * `onPage(p)` is called at each page, `choose(p, view)` may name the button
 * they press instead, or 'quit' to go away for good, and someone `bold`
 * deletes without signing in again when the app asks for it. Resolves
 * `{ note, pages, said, problems, phases }`.
 */
async function person(s, { patience = 5, pages = 40, onPage = null, choose = null, bold = false } = {}) {
  const { w } = s
  const out = { note: null, pages: 0, said: [], problems: [], phases: [] }
  let tab = new FakeStorage()
  let address = '/'
  let tries = 0
  while (out.pages < pages) {
    out.pages += 1
    const p = await open(s, address, { tab })
    address = '/'
    if (p.said) out.said.push(p.said)
    if (!(await gone(s, p))) {
      out.phases.push(p.phase)
      await onPage?.(p, out)
      // A person who never leaves: everything until this page is gone.
      while (!(await gone(s, p))) {
        const phase = phaseOf(p)
        const { deletion } = p.app
        const c = p.app.auth.getOAuthClient()
        const flag = deletion.readFlag(A)
        if (phase === 'deleted') {
          out.note = deletion.readNote()
          deletion.removeNote()
          p.die('closed')
          return out
        }
        if (phase === 'signed-out' || (phase === 'app' && c.userDid !== A)) {
          if (s.a.server.gone && !flag) {
            out.quiet = true
            p.die('closed')
            return out
          }
          c.signIn(A, { redirectPath: '/' })
          continue
        }
        if (phase === 'app') {
          if (c.needsSignIn && !bold) {
            c.signIn(A, { redirectPath: '/' })
            continue
          }
          const answer = await confirm(s, p)
          if (await gone(s, p)) break
          if (answer !== 'begun') {
            out.problems.push(answer)
            if (++tries > 12) throw new Error(`it never begins: ${answer}`)
            s.onAgain?.(tries)
            await w.pass(3000)
            continue
          }
        }
        const r = runnerOf(p)
        if (p.runner !== r) {
          p.runner = r
          await w.of(p, r.open())
          if (await gone(s, p)) break
        }
        const settled = () => p.dead || p.leaving || (!r.isRunning() && (r.getState().problem || ['question', 'elsewhere'].includes(r.getState().step)))
        if (!(await w.until(settled))) throw new Error(`it stands still at ${show(r.getState())}`)
        if (await gone(s, p)) break
        const state = r.getState()
        const view = viewOf(p)
        if (state.problem) out.problems.push(state.problem.kind)
        const chosen = choose?.(p, view, out)
        if (chosen === 'quit') return p.die('closed'), out
        const has = (id) => (chosen ? id === chosen : view.actions.some((x) => x.id === id))
        if (state.step === 'elsewhere') {
          await w.pass(1000)
          continue
        }
        p.pressed += 1
        if (has('go')) r.start()
        else if (has('without')) r.withoutSpaces()
        else if (has('leave') && tries >= patience) {
          if ((out.leaves = (out.leaves || 0) + 1) > 6) throw new Error(`they leave the rest and it is never done: ${out.problems.join(', ')}`)
          r.leaveRest()
        }
        else if (has('signin')) c.signIn(A, { redirectPath: '/' })
        else if (has('again')) {
          tries += 1
          if (tries > patience + 12) throw new Error(`it is never done: ${out.problems.join(', ')}`)
          s.onAgain?.(tries)
          r.again()
        } else if (has('notnow')) p.app.deletion.putOffClearing()
        else throw new Error(`nothing to press at ${show(state)}`)
      }
    }
    if (p.dead === 'away') address = cameBack(s, p.to, A)
    if (p.dead === 'killed') tab = new FakeStorage()
  }
  throw new Error(`forty pages later it isn’t done: ${show(s.d.local.map.get(`tracker-deleting-${A}`))}, ${still(s).join(', ')}`)
}
/** Everything that must be so once it ended. */
function ended(s, out, { all = true } = {}) {
  same(s.laws, [], 'a rule was broken')
  same(s.w.serverErrors, [], 'the host was asked for what no one asks')
  ok(out.note || out.quiet, 'nothing said it was done')
  ok(s.a.server.gone, 'the server was never told')
  same(remains(s), [], 'this device still has')
  ok(!s.d.local.map.has(`tracker-deleting-${A}`), 'the flag is still here')
  ok(!s.d.local.map.has('tracker-deleted'), 'the note is still here')
  if (all) {
    same(still(s), [], 'the host still has')
    if (out.note) ok(M.isAllGone(out.note), `it says something is left: ${show(out.note.left)}`)
  }
}

/* ==========================================================================
   The loops: one job each, run by whichever thread is free
   ========================================================================== */

// What is done to the nth call. `for`: how many calls in a row it lasts, or
// 'two' for as long as it takes to be asked twice what to do.
const KINDS = ['drop', 'lost', 'broken', 429, 500, 400, 'html', 'portal', 'hang', 'mute']
const ENDS = {
  ended: () => ({ status: 401, body: { success: false, code: 'FRONTEND_SESSION_INVALID', authenticated: false } }),
  reauth: () => ({ status: 401, body: { success: false, code: 'OAUTH_SESSION_MISSING' } }),
}

const JOBS = {
  // The nth request fails in one way, once, three times, or until they have
  // tried again twice.
  async fault({ n, kind, last }, app) {
    const s = arm(setting(app))
    let healed = false
    let first = null
    s.onAgain = (tries) => {
      if (tries >= 2) healed = true
    }
    s.w.fault = (i, call) => {
      if (healed || i < n) return null
      first ??= i
      if (kind in ENDS && call.token === s.tokens[B]) s.endedB = true
      return last !== 'two' && i >= first + last ? null : ENDS[kind] || kind
    }
    const out = await person(s, { patience: 6 })
    ended(s, out)
    return out
  },
  // The page is closed after the nth thing that changed anything.
  async close({ n, then }, app) {
    const s = arm(setting(app))
    s.w.killAt = n
    // The next page may be closed too, a little further on.
    if (then) s.d.onKill = () => (s.w.killAt = s.w.effects + then)
    const out = await person(s)
    ended(s, out)
    return { reached: s.w.effects >= n }
  },
  // Stop is pressed while the nth call is out.
  async stop({ n }, app) {
    const s = arm(setting(app))
    let at = null
    let page = null
    const queued = () => [...s.d.database.rows.values()].filter((o) => o.did === A).length
    let calls = 0
    s.w.fault = (i) => {
      if (!page || at != null || !runnerOf(page).isRunning() || ++calls !== n) return null
      if (!viewOf(page).stop) return null
      at = { i }
      runnerOf(page).stop()
      return null
    }
    const p = await open(s)
    await loaded(s, p)
    // Something is waiting to be sent, and stays.
    s.d.database.rows.set(op(A, 'late').key, op(A, 'late'))
    page = p
    const before = s.a.count()
    const began = await confirm(s, p)
    ok(p.dead || began === 'begun', `it said ${began}`)
    if (!(await s.w.until(() => p.dead))) throw new Error('it never ends')
    if (!at) return { reached: false }
    same(s.laws, [], 'a rule was broken')
    const after = s.a.count()
    const later = s.w.calls.slice(at.i).filter((c) => c.method === 'POST') // a read of two calls may finish
    ok(!later.length, `after Stop it still asked for ${later.map((c) => c.xrpc || c.path).join(', ')}`)
    ok(!s.a.server.gone, 'the server was told after a Stop')
    ok(!s.d.local.map.has(`tracker-deleting-${A}`), 'the flag is still here after a Stop')
    same(queued(), 1, 'what was waiting is still here')
    const next = await open(s, p.to || '/', { tab: p.tab })
    same(next.phase, 'app', 'the app opens after a Stop')
    const m = /^Stopped\. (No|[\d,]+) records? (was|were) deleted\.$/.exec(next.said)
    ok(m, `the toast says ${next.said}`)
    const gone = before - after
    ok((m[1] === 'No' ? 0 : Number(m[1])) === gone, `“${next.said}”, and ${gone} are gone`)
    // And what was waiting is sent.
    await s.w.until(() => queued() === 0)
    ok(s.a.repo.get(`${NS}entry`)?.has('late'), 'what was waiting was never sent')
    same(s.laws, [], 'a rule was broken')
    return { reached: true }
  },
  // The app goes to the other account while the nth call is out.
  async switch({ n }, app) {
    const s = arm(setting(app))
    let page = null
    let i0 = null
    let calls = 0
    let going = null
    let left = Infinity
    s.w.fault = (i) => {
      if (!page || i0 != null || !runnerOf(page).isRunning() || ++calls !== n) return null
      if (!viewOf(page).accounts) return null
      i0 = i
      going = page.app.auth.switchAccount(B)
      going.then(
        (r) => r.ok && (left = s.w.now),
        () => {},
      )
      return null
    }
    const p = await open(s)
    await loaded(s, p)
    page = p
    await confirm(s, p)
    await s.w.until(() => p.dead)
    if (i0 == null) return { reached: false }
    const after = s.w.calls.filter((c) => c.token === s.tokens[A] && c.sent > left && !/session|\.(list|get|describe)[A-Z]/.test(c.xrpc || c.path))
    ok(!after.length, `after it had gone, ${after.map((c) => c.xrpc || c.path).join(', ')}`)
    const count = s.a.count()
    const next = await open(s, p.to || '/')
    same(next.app.auth.getOAuthClient().userDid, B, 'the app is in the other account')
    // One pressed as the last step began finishes first: then Done is what's here.
    same(next.phase, s.a.server.gone ? 'deleted' : 'app', 'which is as it was')
    await s.w.pass(60000)
    same(s.a.count(), count, 'nothing more was deleted meanwhile')
    ok(s.d.local.map.has(`tracker-deleting-${A}`) || s.a.server.gone, 'the deletion is still unfinished')
    same(s.laws, [], 'a rule was broken')
    // Back again: it asks.
    s.w.fault = null
    if (s.a.server.gone) return { reached: true }
    const back = await s.w.of(next, next.app.auth.switchAccount(A)).catch(() => null)
    const third = await open(s, next.to || '/')
    same(third.phase, 'deleting', `it asks again (${show(back)})`)
    same(runnerOf(third).getState().step, 'question', 'with the question')
    await s.w.pass(HOUR)
    same(s.a.count(), count, 'and goes on for no one who hasn’t pressed')
    third.die('closed')
    ended(s, await person(s))
    return { reached: true }
  },
  // Another device finishes deleting the account while the nth call is out.
  async elsewhere({ n, flag }, app) {
    const s = arm(setting(app))
    const from = { calls: 0 }
    let on = !flag
    let done = false
    s.w.fault = () => {
      if (!on || done || ++from.calls !== n) return null
      done = true
      s.a.deleteElsewhere()
      return null
    }
    if (flag) {
      const out = await person(s, {
        onPage: () => {
          on = true
        },
      })
      ended(s, out)
      return { reached: done }
    }
    // Nobody pressed anything here: the app is only open.
    let p = await open(s)
    if (!p.dead) await s.w.pass(3000)
    await gone(s, p)
    if (!done) return { reached: false }
    // It hears of it at the latest when it is opened again.
    let hops = 0
    let toast = p.dead ? '' : toastsOf(p)
    if (!p.dead && inUse(p) === A) p.die('closed')
    for (;;) {
      const next = await open(s, p.to || '/', { tab: p.dead === 'left' ? p.tab : undefined })
      toast ||= next.said || (next.dead ? '' : toastsOf(next))
      p = next
      if (!p.dead) break
      ok(++hops < 5, 'it goes round and round')
    }
    same(inUse(p), B, 'it goes on as the other account')
    same(remains(s), [], 'this device still has')
    ok(/^@a\.test’s .* data was deleted, so it’s signed out and cleared here\./.test(toast), `it says “${toast}”`)
    same(s.laws, [], 'a rule was broken')
    return { reached: true }
  },
  // Another device deleted the account, and each page that hears of it is
  // closed after the nth thing it changes.
  async hearing({ n }, app) {
    const s = arm(setting(app))
    s.d.database.rows.set(op(A, 'late').key, op(A, 'late'))
    s.a.deleteElsewhere()
    s.w.killAt = n
    let p = await open(s)
    for (let hops = 0; await gone(s, p); hops++) {
      ok(hops < 6, 'it goes round and round')
      p = await open(s)
    }
    await s.w.pass(3000) // the look at the other accounts, where the page was closed too early
    same([inUse(p), remains(s), s.laws], [B, [], []], 'on as the other account, with nothing of this one here, and no rule broken')
    return { reached: s.w.effects >= n }
  },
  // They leave the records at a host that won't change the account, and the
  // page is closed after every effect of that in turn: whenever the done page
  // comes, it says so.
  async leaving({ n }, app) {
    const s = arm(setting(app))
    s.a.away = 'RepoDeactivated'
    s.w.killAt = n
    const out = await person(s, { patience: 0 })
    ended(s, out, { all: false })
    ok(out.note, 'the done page was read')
    same(out.note.left.records, 'deactivated', 'it says what is left')
    same(M.doneWords(out.note).title, 'Most of your data is deleted', 'its title')
    return { reached: s.w.effects >= n }
  },
  // A record the host refuses, each in turn, and with what words.
  async refuse({ i, with: how }, app) {
    const s = arm(setting(app))
    const all = [...s.a.repo].filter(([c]) => c.startsWith(NS)).flatMap(([c, r]) => [...r.keys()].map((k) => `${c}/${k}`))
    if (i >= all.length) return { reached: false }
    s.a.refuses.add(all[i])
    s.a.refuseWith = how
    const out = await person(s, { patience: 1 })
    same(s.laws, [], 'a rule was broken')
    same(still(s), [`1 ${all[i].slice(NS.length).split('/')[0]}`], 'the host has the one it refused')
    same(remains(s), [], 'this device still has')
    same(out.note?.left, { records: 'refused', count: 1, spaces: null, other: [] }, 'the done page says what is left')
    same(M.doneWords(out.note).title, 'Most of your data is deleted', 'its title')
    ok(out.problems.every((x) => x === 'refused'), `it said ${out.problems.join(', ')}`)
    return { reached: true }
  },
}
const toastsOf = (p) => {
  const hook = p.app.renderHook(() => p.app.toasts.useToasts())
  hook.render()
  return hook.result.map((t) => t.message).join(' ')
}

/* ---- the threads ---- */

if (!isMainThread) {
  const app = await bundleApp()
  parentPort.on('message', async ({ id, job, args }) => {
    try {
      parentPort.postMessage({ id, result: (await JOBS[job](args, app)) || {} })
    } catch (e) {
      parentPort.postMessage({ id, error: e.message, stack: e.stack })
    }
  })
  parentPort.postMessage({ ready: true })
}

class Crew {
  constructor(size) {
    this.free = []
    this.waiting = []
    this.jobs = new Map()
    this.next = 0
    this.workers = Array.from({ length: size }, () => {
      const w = new Worker(fileURLToPath(import.meta.url))
      w.on('message', (m) => {
        if (!m.ready) {
          const j = this.jobs.get(m.id)
          this.jobs.delete(m.id)
          if (m.error) j.reject(Object.assign(new Error(m.error), { stack: m.stack }))
          else j.resolve(m.result)
        }
        this.free.push(w)
        this.go()
      })
      w.on('error', (e) => {
        console.log(`FAIL  a thread died: ${e.stack}`)
        process.exit(1)
      })
      return w
    })
  }
  run(job, args) {
    return new Promise((resolve, reject) => {
      this.waiting.push({ id: ++this.next, job, args, resolve, reject })
      this.go()
    })
  }
  go() {
    while (this.free.length && this.waiting.length) {
      const { id, job, args, resolve, reject } = this.waiting.shift()
      this.jobs.set(id, { resolve, reject })
      this.free.shift().postMessage({ id, job, args })
    }
  }
  /** Runs every one of `list`, and says which went wrong. Resolves the answers. */
  async all(name, job, list, { least = 1 } = {}) {
    await check(name, async () => {
      const wrong = []
      const got = await Promise.all(
        list.map((args) =>
          this.run(job, args).catch((e) => {
            wrong.push(`${show(args)}: ${e.message}${process.env.TRACE ? `\n${e.stack}` : ''}`)
            return null
          }),
        ),
      )
      const reached = got.filter((r) => r && r.reached !== false).length
      if (wrong.length) throw new Error(`${wrong.length} of ${list.length}\n      ${wrong.slice(0, 6).join('\n      ')}`)
      ok(reached >= least, `only ${reached} of ${list.length} came to it`)
    })
  }
  end() {
    this.workers.forEach((w) => w.terminate())
  }
}

/* ==========================================================================
   Everything, in order
   ========================================================================== */

async function main() {
  const parts = process.argv.slice(2).filter((x) => !x.startsWith('-'))
  const wanted = (p) => !parts.length || parts.includes(p)
  const app = await bundleApp()
  if (!app) {
    console.log('check-account-deletion: esbuild isn’t installed here, so nothing was run')
    process.exit(1)
  }
  // One job of a loop by itself: `--job stop '{"n":5}'`, with TRACE=1 its calls.
  const at = process.argv.indexOf('--job')
  if (at > 0) return void console.log(await JOBS[process.argv[at + 1]](JSON.parse(process.argv[at + 2]), app))
  if (wanted('lists')) await lists(app)
  if (wanted('model')) await model()
  if (wanted('runs')) await runs(app)
  if (wanted('device')) await device(app)
  if (wanted('presses')) await presses(app)
  console.log(`${passed} passed, ${failed} failed`)
  process.exit(failed ? 1 : 0)
}

/* ==========================================================================
   Lists
   ========================================================================== */

const read = (p) => fs.readFileSync(path.join(ROOT, p), 'utf8')
function files(dir, keep) {
  return fs.readdirSync(path.join(ROOT, dir), { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name)
    return e.isDirectory() ? files(p, keep) : keep.test(e.name) ? [p] : []
  })
}
const sorted = (x) => [...new Set(x)].sort()

async function lists(app) {
  const page = new World({ app }).device().open('/')
  const { TRACKER_COLLECTIONS, SPACE_COLLECTIONS, SPACE_TYPES } = page.app
  const lexicons = files('lexicons', /\.json$/).map((p) => JSON.parse(read(p)))
  const of = (type) => sorted(lexicons.filter((l) => l.defs?.main?.type === type).map((l) => l.id))
  const scopes = createRequire(import.meta.url)('../backend/lib/scopes.js')
  const all = sorted([...M.OUR_COLLECTIONS, ...M.SPACE_ONLY])

  await check('every record lexicon has its place in the order, and every place a lexicon', () => same(of('record'), all, 'lexicons/, and accountDeletion.js'))
  await check('the app’s own table names the same', () => same(sorted(Object.values(TRACKER_COLLECTIONS)), all, 'TRACKER_COLLECTIONS, and accountDeletion.js'))
  await check('and the sign-in may delete them', () => {
    same(sorted(scopes.APP_COLLECTIONS), sorted(M.OUR_COLLECTIONS), 'APP_COLLECTIONS, and OUR_COLLECTIONS')
    same(sorted(scopes.SPACE_ONLY_COLLECTIONS), sorted(M.SPACE_ONLY), 'SPACE_ONLY_COLLECTIONS, and SPACE_ONLY')
  })
  await check('every kind of space has a rule, and what it holds a place', () => {
    same(of('space'), sorted(Object.keys(M.SPACE_RULES)), 'lexicons/, and SPACE_RULES')
    same(sorted(Object.values(SPACE_TYPES)), sorted(Object.keys(M.SPACE_RULES)), 'SPACE_TYPES, and SPACE_RULES')
    same(sorted(Object.values(SPACE_COLLECTIONS).flat()).filter((c) => !all.includes(c)), [], 'SPACE_COLLECTIONS that have no place')
  })

  // What reaches a storage call by a name that is a parameter there: where
  // its keys are named instead.
  const HANDED_ON = {
    'src/state/deletionStore.js key': ['FLAG_PREFIX', 'NOTE_KEY', 'TOKEN_PREFIX'],
    'src/state/deletionStore.js prefix': ['LAUNCH_PREFIXES'],
    'src/state/checkinDevice.js key': ['CHECKIN_DEVICE_KEYS'],
    'src/state/challengeDevice.js key': ['CHALLENGE_DEVICE_KEYS'],
    'src/services/accountDeletionService.js key': [], // DEVICE_KEYS itself
    'src/screens/moderation/ReportSheet.jsx key': [], // reportDraftKey, below
    'oauth-client-backend.js k': ['SESSION_PREFIX'],
    'src/state/deviceCopy.js oldKey': ['OLD_PREFIX'],
    'src/state/deviceCopy.js k': ['OLD_PREFIX'],
  }
  const table = new Map(M.DEVICE_KEYS.map((k) => [k.key, k]))
  const known = (k) => M.DEVICE_KEYS.some((d) => (/[-:]$/.test(d.key) ? k.startsWith(d.key) : k === d.key))
  const source = [...files('src', /\.jsx?$/), 'oauth-client-backend.js', ...files('public', /^sw-.*\.js$/)].filter((p) => p !== 'src/utils/accountDeletion.js')
  const texts = new Map(source.map((p) => [p, read(p)]))
  // What a name is given: the text of its `const`, with the names in it filled in.
  const given = (p, name) => {
    const def = new RegExp(`(?:^|\\n)(?:export )?(?:const|let) ${name} = ([\\s\\S]*?)\\n(?=\\n|const |let |export |function |//)`).exec(texts.get(p))?.[1]
    return def?.replace(/\$\{([A-Z_]+)\}/g, (_, other) => given(p, other)?.replace(/^['"]|['"]$/g, '') ?? '')
  }
  const literals = (t) => [...(t || '').matchAll(/['"`]([a-z][\w:.-]{3,})(?:\$\{|['"`])/g)].map((m) => m[1])
  const used = new Set(literals(/reportDraftKey[\s\S]*?\n}/.exec(texts.get('src/utils/moderation.js'))?.[0]).filter((k) => k.startsWith('report-')))
  await check('every key the app hands to storage is in the device’s table', () => {
    const lost = []
    for (const [p, t] of texts) {
      const calls = [...t.matchAll(/\??\.(?:getItem|setItem|removeItem)\(\s*(`[^`]*`|'[^']*'|"[^"]*"|\$\{(?:JSON\.stringify\(\s*[\w$]+)?|[\w$.]+)/g), ...t.matchAll(/indexedDB\.open\(\s*([\w$.]+|'[^']*')/g), ...t.matchAll(/caches\.(?:open|has|delete)\(\s*(`[^`]*`|'[^']*'|[\w$.]+)/g)]
      for (const [, arg] of calls) {
        if (/^['"`]/.test(arg)) {
          literals(`${arg}`).forEach((k) => used.add(k))
          continue
        }
        // A key written into a script's own text (index.html's pre-paint
        // scripts, app/theme.js and app/splash.js): the name it is given by.
        const written = /^\$\{(?:JSON\.stringify\(\s*([\w$]+))?$/.exec(arg)
        const root = written ? written[1] || 'THEME_KEY' : arg.split('.')[0]
        const names = HANDED_ON[`${p} ${root}`] || [root]
        for (const name of names) {
          const keys = literals(given(p, name))
          if (!keys.length) lost.push(`${p}: ${name}`)
          keys.forEach((k) => used.add(k))
        }
      }
    }
    same(sorted(lost), [], 'names this check can’t follow (say where their keys are in HANDED_ON)')
    used.delete('workbox-precache-v2-') // the app's own files
    same(sorted([...used].filter((k) => !known(k))), [], 'keys that aren’t in DEVICE_KEYS')
    ok(used.size > 25, `only ${used.size} were found`)
  })
  await check('and every key in it is one the app uses', () => {
    same([...table.keys()].filter((k) => ![...used].some((u) => (/[-:]$/.test(k) ? u.startsWith(k) : u === k))), [], 'keys no one uses')
  })
  await check('the token goes after everything but the flag', () => {
    const last = (k) => table.get(k).last || 0
    ok(!M.accountKeys(A).some((k) => k.includes('session') || k.includes('deleting')), 'neither is in the first sweep')
    ok(last('tracker-deleting-') > last('tracker-backend-session-') && last('tracker-backend-session-') > last('tracker-cache-v2-'), 'the order')
  })
}

/* ==========================================================================
   Model
   ========================================================================== */

async function model() {
  const at = (...names) => names.map((n) => NS + n)
  const err = (status, code, more = {}) => ({ status, code, ...more })

  await check('the order: entries before their trackers, a block until the end, preferences last, a stranger before those', () => {
    const list = M.inDeletionOrder([...at('preferences', 'zebra', 'number', 'entry', 'block', 'habit', 'checkin', 'folder', 'like', 'entry'), 'app.bsky.feed.post', 'to.atpota.other.entry', 'app.ethogram.', null, 7])
    same(list, at('checkin', 'entry', 'like', 'folder', 'number', 'habit', 'zebra', 'block', 'preferences'), 'the order')
    same(M.inDeletionOrder(null), [], 'nothing')
  })
  await check('nothing outside this app is ever asked to go', () => {
    same(M.deleteWrites(at('entry')[0], ['a']), [{ $type: 'com.atproto.repo.applyWrites#delete', collection: at('entry')[0], rkey: 'a' }], 'a write')
    for (const c of ['app.bsky.feed.post', 'app.ethogramother.x', 'app.ethogram.', '', undefined]) {
      let threw = false
      try {
        M.deleteWrites(c, ['a'])
      } catch {
        threw = true
      }
      ok(threw, `${c} was taken`)
    }
  })

  await check('a flag as it is stored: an unreadable one is one, and strange fields are dropped', () => {
    same(M.parseFlag(null), null, 'none')
    for (const raw of ['', '{', '7', '[]', 'null']) ok(M.parseFlag(raw)?.unreadable, `${raw} is a flag`)
    const f = M.newFlag({ handle: 'a.test', total: 12, spaces: ['at:space/x', 'at:space/x', 'at://x', 7], billing: [{ provider: 'stripe', renews: 1, until: 5 }, { provider: 'cash' }] })
    same(f, { v: 1, handle: 'a.test', deleted: 0, total: 12, spaces: ['at:space/x'], billing: [{ provider: 'stripe', renews: null, until: null }], plan: null, device: null }, 'a new one')
    same(M.newFlag({}).billing, null, 'support that couldn’t be read')
    same(M.parseFlag(JSON.stringify(f)), f, 'read back')
  })
  await check('a note: “gone” only with nothing left, whatever came with it', () => {
    const plan = { host: 'bsky.social', left: {} }
    ok(M.isAllGone(M.noteFrom({ plan })), 'nothing left')
    ok(!M.isAllGone(M.noteFrom({ plan, answer: { recordsLeft: at('entry') } })), 'the server found some')
    for (const left of [...['refused', 'deactivated', 'barred', 'silent', 'signin', 'busy'].map((records) => ({ records })), { spaces: 'known' }, { spaces: 'perhaps' }, { other: ['habit'] }]) {
      const note = M.noteFrom({ plan: { ...plan, left } })
      ok(!M.isAllGone(note), `${show(left)} is called gone`)
      same(M.doneWords(note).title, 'Most of your data is deleted', show(left))
      same(M.doneWords(note).left.length, 1, `${show(left)} has a line`)
    }
    same(M.noteFrom({ flag: { billing: [{ provider: 'stripe' }] }, plan }).stripe, 'pending', 'an answer that was lost')
    same(M.noteFrom({ flag: { billing: [{ provider: 'stripe' }] }, plan, answer: { support: { stripe: 'cancelled', billing: [] } } }).stripe, 'cancelled', 'one that wasn’t')
    same(M.noteFrom({ flag: { billing: [{ provider: 'stripe' }] }, plan, answer: { again: true, support: null } }).stripe, 'pending', 'a second call')
    same(M.parseNote('{'), null, 'an unreadable note')
  })

  await check('what follows each failure at the host (§5.4)', () => {
    const f = M.afterFailure
    same(f({}, { online: false }), { next: 'offline' }, 'offline')
    same([1, 2, 3, 4].map((tries) => f({}, { tries })), [2, 8, 30].map((seconds) => ({ next: 'retry', seconds })).concat({ next: 'stop', kind: 'silent', leave: true }), 'no answer')
    same([1, 4].map((tries) => f(err(503, ''), { tries }).next), ['retry', 'stop'], 'a 5xx')
    same(f(err(429, '', { retryAfter: 90 })), { next: 'wait', seconds: 90 }, '429')
    same(f(err(429, ''), { limits: 1 }).seconds, 60, 'with no word of how long')
    same(f(err(401, 'FRONTEND_SESSION_INVALID')), { next: 'stop', kind: 'signin', leave: false }, 'the session')
    same(f(err(401, 'OAUTH_SESSION_MISSING')), { next: 'stop', kind: 'signin', leave: true }, 'the grant')
    same(f(err(403, 'SCOPE_MISSING', { base: true })), { next: 'stop', kind: 'scope', leave: false }, 'one of ours')
    same(f(err(403, 'SCOPE_MISSING', { base: false }), { batch: true }), { next: 'skip' }, 'an early one')
    for (const [codes, kind] of [[['RepoDeactivated', 'AccountDeactivated'], 'deactivated'], [['RepoSuspended', 'RepoTakendown', 'RepoNotFound', 'AccountTakedown'], 'barred']]) for (const c of codes) same(f(err(400, c)), { next: 'stop', kind, leave: true }, c)
    same([f(err(400, 'InvalidRequest'), { batch: true }).next, f(err(500, ''), { batch: true, tries: 3 }).next, f(err(500, ''), { batch: true, tries: 2 }).next], ['singles', 'singles', 'retry'], 'a batch')
    for (const [status, name] of [[404, 'a page'], [400, 'a 410, as the SDK numbers it']]) same([1, 2, 3].map((tries) => f(err(status, 'HOST_UNCLEAR'), { batch: true, tries }).next), ['retry', 'retry', 'singles'], `${name} from in front of the host`)
  })
  await check('what a server in front of the host says while it is away refuses nothing (§5.4)', () => {
    const f = M.afterFailure
    const away = [err(404, 'HOST_UNCLEAR'), err(403, 'HOST_UNCLEAR'), err(410, 'HOST_UNCLEAR'), err(401, 'HOST_UNCLEAR'), err(401), err(402), err(403), err(404), err(404, 'XRPCNotSupported'), err(405), err(410, '')]
    for (const e of away) {
      same([1, 2, 3].map((tries) => f(e, { batch: true, tries }).next), ['retry', 'retry', 'singles'], `a batch, ${show(e)}`)
      same([M.isHostsNo(e), M.saysGone(e)], [false, false], show(e))
    }
    for (const e of [err(404, 'SpaceNotFound'), err(403, 'NotAuthorized'), err(400, 'InvalidRequest')]) same([M.isHostsNo(e), M.saysGone(e)], [true, true], show(e))
    for (const status of [400, 413]) same(M.isHostsNo(err(status)), true, `a bare ${status} is about the request, whoever says it`)
    for (const e of [err(401), err(408), err(429), err(500), err(403, 'SCOPE_MISSING'), err(400, 'RepoDeactivated'), err(400, 'RepoTakendown'), {}]) same(M.saysGone(e), false, show(e))
  })
  await check('what follows each answer of our server (§9.1)', () => {
    const f = M.afterServerFailure
    same(f({}, { online: false }), { next: 'offline' }, 'offline')
    same(f(err(409, 'RECORDS_LEFT', { collections: [...at('preferences', 'entry'), 'x.y.z'] })), { next: 'records', collections: at('entry', 'preferences') }, 'some left')
    same(f(err(409, 'WRONG_ACCOUNT')).next, 'reload', 'another account')
    same([f(err(409, 'HOST_REFUSES', { reason: 'deactivated' })).kind, f(err(409, 'HOST_REFUSES', { reason: 'barred' })).kind], ['deactivated', 'barred'], 'the host refuses')
    same(f(err(401, 'FRONTEND_SESSION_INVALID')), { next: 'stop', kind: 'signin', leave: false }, 'the session')
    for (const s of [400, 405, 415]) same(f(err(s, 'x')), { next: 'stop', kind: 'server', leave: false }, `${s}`)
    for (const c of ['VALIDATION_TRANSIENT_ERROR', 'not_configured', 'SERVER_DELETE_FAILED', undefined]) same([1, 2, 3, 4].map((tries) => f(err(c ? 503 : 0, c), { tries }).seconds || 'stop'), [2, 8, 30, 'stop'], `${c}`)
    same(f(err(503, 'HOST_UNREACHABLE'), { tries: 4 }), { next: 'stop', kind: 'silent', leave: true }, 'the host, through it')
  })
  await check('the host’s limit: a tenth is left to other apps (§5.2)', () => {
    same([500, 499, 0].map((remaining) => M.waitForLimit({ limit: 5000, remaining, resetIn: 1840 })), [0, 1840, 1840], 'seconds')
    same([null, {}, { limit: 5000 }, { limit: 0, remaining: 0 }].map(M.waitForLimit), [0, 0, 0, 0], 'when it didn’t say')
    same([1, 2, 3, 4, 5, 6].map((t) => M.waitAfter429(60, t)), [60, 120, 240, 480, 900, 900], '429s in a row')
  })
  await check('what is done about spaces (§6)', () => {
    const f = M.spacesPlan
    same(f({ listed: true, answered: true }), 'delete', 'listed')
    same(f({ answered: true, reason: 'pds' }), 'none', 'a host with none')
    same(f({ answered: true, reason: 'backend' }), 'off', 'off at our server')
    for (const x of [{ answered: false, reason: 'pds' }, { answered: true, reason: 'pds', known: true }, { answered: true, reason: 'backend', known: true }, { answered: true, reason: null }, { answered: true, reason: 'idle' }, { answered: true, reason: 'checking' }, {}]) same(f(x), 'unread', show(x))
    const space = (authority, type) => ({ authority, type: NS + type })
    same([space(A, 'personal'), space(A, 'group'), space(B, 'group'), space(B, 'personal'), space(A, 'other'), null].map((x) => M.spaceRule(x, A)), ['space', 'space', 'records', null, null, null], 'whose')
  })
  await check('counting: a whole load or no figure (§5.3)', () => {
    const state = { trackers: [{}, { space: 'at://s' }], entriesByTracker: { x: [{}, {}], y: [{ space: 'at://s' }] }, follows: [{}], preferences: {}, checkinSetup: {} }
    same(M.accountCounts(state), { whole: false, trackers: 2, entries: 3, total: null, nothing: false }, 'no whole load')
    same(M.accountCounts({ ...state, loadedAt: 1 }), { whole: true, trackers: 2, entries: 3, total: 6, nothing: false }, 'a whole one')
    same(M.accountCounts({ loadedAt: 1, preferences: {} }), { whole: true, trackers: 0, entries: 0, total: 1, nothing: true }, 'an empty account')
    same(M.spacesNamedBy(state), ['at://s'], 'spaces the snapshot names')
    const kept = { space: 'at://p' }
    same(M.accountCounts({ ...state, loadedAt: 1, dashboards: [kept], widgets: [kept], checkinRecords: [kept], privateCheckins: kept, privateSettings: kept }).total, 6, 'what the private space keeps goes with it')
    for (const k of ['dashboards', 'widgets', 'checkinRecords']) same(M.spacesNamedBy({ [k]: [kept] }), ['at://p'], k)
    for (const k of ['privateCheckins', 'privateSettings']) same(M.spacesNamedBy({ [k]: kept }), ['at://p'], k)
  })
  await words()
}

async function words() {
  const D = M.DELETE_WORDS
  const now = new Date('2026-10-18T14:00:00')
  const line = (billing) => M.billingLines(billing, now).map((l) => l.text)
  await check('words: what goes on billing', () => {
    const b = (provider, renews, until = null) => [{ provider, renews, until }]
    same(line(b('apple', true)), ['Apple goes on billing your support until you cancel it.'], 'Apple')
    same(line(b('apple', null)), ['Apple goes on billing your support until you cancel it.'], 'Apple, not said')
    same(M.billingLines(b('apple', true))[0].manage, true, 'with Manage subscription')
    const day = new Date('2027-03-03T12:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'long', year: 'numeric' })
    same(line(b('apple', false, '2027-03-03T12:00:00')), [`Your App Store support ends on ${day}. Apple won’t bill it again.`], 'Apple, ending')
    same(line(b('patreon', null)), ['Patreon goes on billing until you cancel there.'], 'Patreon')
    same(line(b('stripe', true)), [], 'Stripe ends with it')
    same(line(null), ['If you pay for support through the App Store or Patreon, it goes on billing until you cancel it there.'], 'unread')
  })
  await check('words: the page', () => {
    const mine = [{ name: 'Crew km', people: 4 }, { name: 'Sunday swims', people: null }, { name: 'Only me', people: 1 }]
    same(M.goesLines({ counts: { whole: true, trackers: 11, entries: 1204 }, spaces: { any: true, mine, theirs: true }, madeChallenge: true, billing: [{ provider: 'stripe' }] }), [
      '11 trackers, 1,204 entries, your photos, and your check-ins, areas, boards and challenges',
      `Your follows, likes, replies and blocks, your ${APP_NAME} profile and your settings`,
      'Your private space, and what you added to groups and circles',
      'What our server keeps under your account: sign-ins, reminders, reports you sent and supporter status',
      'What’s on this device',
      '2 circles you made, for everyone in them: Crew km (4 people), Sunday swims (we couldn’t see who’s in it).',
      'Challenges you made end for everyone. The trackers people joined with stay theirs.',
      'You stay on the member list of circles you’re in until their owners remove you.',
      'Your support through Stripe ends. The days left aren’t refunded.',
    ], 'everything there is')
    same(M.goesLines({ counts: { whole: true, trackers: 1, entries: 1 } })[0], '1 tracker, 1 entry, your photos, and your check-ins, areas, boards and challenges', 'one of each')
    same(M.goesLines({ counts: { trackers: 3, entries: 9 } })[0], 'Your trackers, entries and photos, check-ins, areas, boards and challenges', 'no whole load')
    same(M.groupsLine([{ name: 'Crew km', people: 4 }]), '1 circle you made, for everyone in it: Crew km (4 people).', 'one circle')
    same(M.groupsLine([{ name: 'Only me', people: 1 }]), '', 'one that holds nobody else')
    same(M.staysLines({ library: true, paid: true }), [
      'Posts you shared to Bluesky',
      'Books in Bookhive and films in Popfeed',
      'Feedback you sent, and your votes and replies there',
      'Copies others already made',
      'What others wrote to you, and reports others sent about you, so they can be looked into',
      'A record of past payments, without your account, so a late notice from Stripe or Apple can’t bring your support back',
      'Server logs and backups, until they run out',
    ], 'what stays')
    same(M.staysLines().length, 5, 'and what is always so')
    same(M.staysLines({ groups: true })[2], 'Atmosphere Groups you started or joined, and your place in them. Leave or delete a group on its page first.', 'an Atmosphere Group is left standing, and they can leave it')
    const theirs = { groups: [{ uri: 'at:space/did:plc:x/app.ethogram.group/3k', mine: false }] }
    same([M.spacesForWords(theirs, { did: 'did:me' }).theirs, M.spacesForWords(theirs, { did: 'did:me', kindOf: () => 'group' }).theirs], [true, false], 'the member list only its owner can change is a circle’s (D-84)')
    same(M.longLine(4500), '', 'up to 4,500 records')
    const long = (time) => `Your host may only let an app delete about 5,000 records an hour, so this can take ${time}. It isn’t finished until this page says so: keep ${APP_NAME} on this device until then.`
    same([4501, 13500, 31500, 31501, 63001].map((n) => M.longLine(n)), ['about 2 hours', 'about 3 hours', 'about 7 hours', 'about 2 days', 'about 3 days'].map(long), 'how long')
    same(M.longLine(4501, 'bsky.social').startsWith('bsky.social may only let an app'), true, 'by the host’s name')
    same(M.wholeAccountWords('bsky.social', 'b'), 'This deletes the account itself: your Bluesky, and what every other Atmosphere app keeps in it. It’s done on bsky.social’s own page, with your password and a code by email. Make sure it says @b there, then choose Delete account. Once it’s gone, we delete what our server keeps.', 'the whole account')
    same(
      [D.row, D.title, D.dataTitle, D.dataLead, D.dataEnd, D.staysTitle, D.policy, D.download, D.downloadNote, D.button, D.offline, D.accountTitle, D.accountStripe, D.accountStripePerhaps, D.noHost, D.manage],
      ['Delete account', 'Delete account', `Delete my ${APP_NAME} data`, 'Your Atmosphere account stays, with everything other apps keep in it. This goes:', 'Every other device is signed out when it finishes, and what it hasn’t sent is lost. This can’t be undone.', 'This stays', 'Privacy policy', 'Download your data', 'Your photos and replies aren’t in the file. Save the ones you want first.', 'Delete my data', 'You’re offline.', 'Delete my whole account', `Your support through Stripe goes on billing unless you delete your ${APP_NAME} data first.`, `If you pay for support through Stripe, it goes on billing unless you delete your ${APP_NAME} data first.`, 'Your host didn’t answer. Try again.', 'Manage subscription'],
      'the rest',
    )
    same([M.openHostWords('bsky.social'), M.noPageWords('bsky.social'), M.noPageWords(null)], ['Open bsky.social', 'No such page? Ask bsky.social.', 'No such page? Ask your host.'], 'the way out')
    const last = (billing) => M.goesLines({ billing }).at(-1)
    same([last(null), last(undefined), last([])], ['Support through Stripe, if you pay that way, ends. The days left aren’t refunded.', 'What’s on this device', 'What’s on this device'], 'billing that couldn’t be read, isn’t yet, and none')
  })
  await check('words: the confirmation', () => {
    const c = (counts, spaces) => M.confirmWords({ counts, spaces }).text
    same(M.confirmWords().title, `Delete your ${APP_NAME} data?`, 'its title')
    same(c({ whole: true, trackers: 11, entries: 1204 }), `11 trackers and 1,204 entries, and everything else ${APP_NAME} keeps in this account. This can’t be undone.`, 'counted')
    same(c({ whole: true, trackers: 1, entries: 1 }), `1 tracker and 1 entry, and everything else ${APP_NAME} keeps in this account. This can’t be undone.`, 'one of each')
    same(c({ whole: false, trackers: 1 }), `Everything ${APP_NAME} keeps in this account. This can’t be undone.`, 'no whole load')
    same(c({ whole: true, nothing: true }), 'This account has nothing in it yet. What our server and this device keep goes too. This can’t be undone.', 'an empty account')
    same(c({ whole: true, nothing: true }, { any: true }), `Everything ${APP_NAME} keeps in this account. This can’t be undone.`, 'empty but for a space')
    same(M.confirmWords({ spaces: { mine: [{ name: 'Crew km', people: 4 }] } }).groups, '1 circle you made, for everyone in it: Crew km (4 people).', 'their circles again')
    same([D.keep, D.confirm, D.checking, D.cantKeep, D.notYet], ['Keep it', 'Delete it all', 'Checking', `This browser won’t let ${APP_NAME} save anything, so it couldn’t go on after a stop. Try another browser.`, 'Our server isn’t answering, so nothing is deleted yet.'], 'its buttons and refusals')
  })
  await check('words: while it goes on', () => {
    const v = (state) => M.deletingView(state, now.getTime())
    const q = v({ step: 'question', deleted: 640 })
    same([q.title, q.line, q.more, q.actions.map((a) => a.label), q.stop, q.accounts], ['Go on deleting?', `You started deleting this account’s ${APP_NAME} data. 640 records are gone.`, `Everything ${APP_NAME} keeps in this account now goes too, also what you saved since.`, ['Go on deleting'], true, true], 'the question')
    same([v({ deleted: 0 }).line, v({ deleted: 1 }).line], [`You started deleting this account’s ${APP_NAME} data.`, `You started deleting this account’s ${APP_NAME} data. 1 record is gone.`], 'at none, and at one')
    const r = v({ step: 'records', deleted: 640, total: 1316 })
    same([r.title, r.line, r.hold, r.progress, r.awake, r.status.includes('640')], ['Deleting your data', '640 of 1,316 deleted', 'Keep this page open.', { value: 640, max: 1316 }, true, false], 'records')
    same([v({ step: 'records', deleted: 1340, total: 1316 }).line, v({ step: 'records', deleted: 1340, total: 1316 }).progress, v({ step: 'records', deleted: 640 }).line], ['1,340 deleted', null, '640 deleted'], 'past the total, and with none')
    same([v({ step: 'spaces' }).line, v({ step: 'spaces' }).hold], ['Deleting your private spaces.', 'Keep this page open.'], 'spaces')
    const s = v({ step: 'server' })
    same([s.line, s.stop, s.accounts, s.actions], ['Deleting what our server keeps. This takes about half a minute.', false, false, []], 'the server')
    const d = v({ step: 'device' })
    same([d.line, d.stop, d.accounts], ['Clearing this device.', false, false], 'this device')
    same([v({ step: 'elsewhere' }).line, v({ step: 'elsewhere' }).stop, v({ step: 'elsewhere' }).accounts], ['It’s going on in another tab.', false, true], 'another tab')
    const w = (wait) => v({ step: 'records', deleted: 5, total: 10, wait })
    same([w('offline').line, w('offline').awake, w('offline').stop], ['You’re offline. It goes on when you’re back.', false, true], 'offline')
    same(w({ until: new Date(2026, 9, 18, 15, 40).getTime() }).line, `Your host limits how much can be deleted at a time. It goes on at about 3:40\u00a0PM if this page is still open.`, 'the limit')
    same(w({ until: new Date(2026, 9, 19, 9, 10).getTime() }).line, `Your host limits how much can be deleted at a time. It goes on tomorrow at about 9:10\u00a0AM if this page is still open.`, 'until tomorrow')
    same(v({ step: 'records', wait: { until: new Date(2026, 9, 18, 15, 40).getTime() }, host: 'bsky.social' }).line.startsWith('bsky.social limits how much'), true, 'by the host’s name')
    same([D.stopTitle, D.stopText, D.goOn, D.stop, D.accountsNote], ['Stop deleting?', 'What’s gone stays gone. The rest stays in your account, and you can start again from Settings.', 'Go on deleting', 'Stop', 'Deleting waits while you use another account.'], 'Stop, and Accounts')
    same([M.stoppedWords(640), M.stoppedWords(1)], ['Stopped. 640 records were deleted.', 'Stopped. 1 record was deleted.'], 'after a Stop')
  })
  await check('the figure aloud: at most every 30 seconds, and every tenth', () => {
    const f = (o) => M.sayFigure({ total: 1000, saidAt: 0, saidDeleted: 0, ...o })
    same([f({ deleted: 500, now: 29999 }), f({ deleted: 99, now: 60000 }), f({ deleted: 100, now: 30000 }), f({ deleted: 1, total: null, now: 30000 }), f({ deleted: 0, total: null, now: 30000 })], [false, false, true, true, false], 'said')
  })
  await check('words: when it can’t go on', () => {
    const h = 'bsky.social'
    const p = (kind, more = {}) => {
      const w = M.problemWords({ kind, leave: true, ...more }, h)
      return [w.line, w.actions.map((a) => a.label)]
    }
    const rest = 'Delete what our server keeps and leave the rest'
    same(p('silent'), ['bsky.social isn’t answering.', ['Try again', rest]], 'silent')
    same(p('refused', { count: 3 }), ['bsky.social refused to delete 3 records.', ['Try again', rest]], 'refused')
    same(p('refused', { count: 1 })[0], 'bsky.social refused to delete 1 record.', 'refused one')
    same(p('deactivated'), ['Your account is deactivated at bsky.social, so its records can’t be deleted now. Reactivate it and come back, or delete the whole account there.', ['Open bsky.social', 'Try again', rest]], 'deactivated')
    same(p('barred'), ['bsky.social doesn’t let any app change this account now.', ['Open bsky.social', 'Try again', rest]], 'barred')
    same(p('scope'), [`Sign in again first, so ${APP_NAME} may delete everything it saved.`, ['Sign in']], 'too little')
    same([p('signin'), p('signin', { leave: false })], [['Sign in again to go on.', ['Sign in', rest]], ['Sign in again to go on.', ['Sign in']]], 'the sign-in')
    same(p('busy'), [`Something else is still saving ${APP_NAME} records in this account, such as another device or an agent. Close it there, then try again.`, ['Try again', rest]], 'busy')
    same([p('spaces', { tries: 2 }), p('spaces', { tries: 3 })[1]], [['Your private spaces didn’t load, so they aren’t deleted yet.', ['Try again']], ['Try again', 'Go on without them']], 'spaces')
    same(p('server', { leave: false }), ['Our server isn’t answering, so what it keeps isn’t deleted yet.', ['Try again']], 'our server')
    same(p('device', { leave: false }), ['This device wouldn’t let go of everything. Close other tabs and try again.', ['Try again', 'Not now']], 'this device')
    const more = `If it keeps failing, write to ${CONTACT_EMAIL}.`
    for (const kind of ['silent', 'refused', 'deactivated', 'barred', 'spaces', 'server']) same([M.problemWords({ kind, tries: 2 }, h).more, M.problemWords({ kind, tries: 3 }, h).more], ['', more], `${kind}, after three tries`)
    for (const kind of ['silent', 'refused', 'deactivated', 'barred', 'scope', 'signin', 'busy', 'spaces', 'server']) same([M.deletingView({ step: 'records', problem: { kind } }).stop, M.deletingView({ step: 'records', problem: { kind } }).accounts], [true, true], `${kind}: Stop and Accounts`)
    same([M.deletingView({ step: 'device', problem: { kind: 'device' } }).stop, M.deletingView({ step: 'device', problem: { kind: 'device' } }).accounts], [false, false], 'but not on the last')
  })
  await check('words: Done', () => {
    const d = (note, more) => M.doneWords({ v: 1, handle: 'b', host: 'bsky.social', ...note }, { now, ...more })
    const all = d({})
    same([all.title, all.lead, all.left, all.notes.map((x) => x.text)], ['Your data is deleted', `Your ${APP_NAME} records, what our server kept under your account and what was on this device are gone. Your Atmosphere account is still yours.`, [], [`If bsky.social still lists ${APP_NAME} as a connected app, you can remove it there.`]], 'all of it')
    same(d({ left: { records: 'busy' } }).lead, 'What our server kept under your account and what was on this device are gone. This is left:', 'most of it')
    const left = (l) => d({ left: l }).left[0]
    same(left({ records: 'refused', count: 3 }), '3 records bsky.social refused to delete. They’re still in your account.', 'refused')
    same(left({ records: 'refused', count: 1 }), '1 record bsky.social refused to delete. It’s still in your account.', 'refused one')
    same(left({ records: 'deactivated' }), 'Your records, because your account is deactivated at bsky.social. Reactivate it, sign in here and choose Delete account again, or delete the whole account there.', 'deactivated')
    same(left({ records: 'barred' }), 'Your records, because bsky.social doesn’t let any app change this account now. Only bsky.social can delete them.', 'barred')
    same(left({ records: 'silent' }), 'Perhaps your records: bsky.social didn’t answer. When it does, sign in here and choose Delete account again.', 'silent')
    for (const records of ['signin', 'busy']) same(left({ records }), 'Some records in your account. Sign in here and choose Delete account again.', records)
    same(left({ spaces: 'known' }), 'Your private spaces: they couldn’t be reached. Sign in here later and choose Delete account again.', 'spaces')
    same(left({ spaces: 'perhaps' }), 'Any private spaces you have: they couldn’t be reached. Sign in here later and choose Delete account again.', 'perhaps spaces')
    same(left({ other: ['habit', 'target'] }), 'Records from an early version, which this app can’t delete: habit, target.', 'early ones')
    const notes = (note, more) => d(note, more).notes.map((x) => x.text)
    ok(notes({ stripe: 'cancelled' }).includes('Your support through Stripe is cancelled.'), 'Stripe, cancelled')
    ok(notes({ stripe: 'pending' }).includes(`Your support through Stripe isn’t cancelled yet. We keep trying until it is. If you’re charged again, write to ${CONTACT_EMAIL}.`), 'Stripe, not yet')
    ok(notes({ billing: [{ provider: 'patreon' }] }).includes('Patreon goes on billing until you cancel there.'), 'Patreon')
    ok(notes({ spacesOff: true }).includes('Private spaces are switched off here at the moment, so none was looked for.'), 'spaces switched off')
    ok(notes({}, { carryOn: 'You’ll carry on as @x.' }).includes('You’ll carry on as @x.'), 'who is next')
  })
  await check('words: elsewhere', () => {
    same(M.erasedWords('b'), `@b’s ${APP_NAME} data was deleted, so it’s signed out and cleared here.`, 'a device that hears of it')
    same([M.erasedWords('b', 5), M.erasedWords('b', 1)].map((x) => x.split('here.')[1]), [' 5 changes that were never sent are gone.', ' 1 change that was never sent is gone.'], 'with a queue')
    same([M.emptiedWords(5), M.emptiedWords(1)], [`This account’s ${APP_NAME} data was deleted, so 5 changes waiting here weren’t sent.`, `This account’s ${APP_NAME} data was deleted, so 1 change waiting here wasn’t sent.`], 'a queue left behind')
    same([M.UNFINISHED, M.UNFINISHED_SIGNED_OUT], ['Deleting isn’t finished', 'Deleting isn’t finished. Sign in to go on.'], 'Accounts, and Welcome back')
    same(M.forgetWarning('@b', { unsent: 3 }), '@b has 3 changes that were never sent. Forget it again to lose them.', 'Forget')
    same(M.forgetWarning('@b', { unsent: 1 }), '@b has 1 change that was never sent. Forget it again to lose it.', 'Forget, with one')
    same(M.forgetWarning('@b', { flagged: true, unsent: 3 }), 'Deleting @b isn’t finished. Forget it again to leave the rest in the account.', 'Forget, with a deletion begun')
    same(M.forgetWarning('@b'), '', 'Forget, with nothing to lose')
  })
  await check('the host’s own page: that host and no other', () => {
    same(M.accountPageUrl('bsky.social', { did: A }), 'https://bsky.social/account', 'its account page')
    same(M.accountPageUrl('bsky.social', { did: A, path: '/account/u/<did>/manage' }), `https://bsky.social/account/u/${A}/manage`, 'for this account')
    for (const h of [null, '', 'evil.com/@bsky.social', 'user:x@evil.com', 'a b', 'evil.com?x']) same(M.accountPageUrl(h, { did: A }), null, `${h}`)
  })
}

/* ==========================================================================
   Device
   ========================================================================== */

async function device(app) {
  const at = (name) => NS + name
  const flagIt = (s, more = {}) => s.d.local.map.set(`tracker-deleting-${A}`, (s.flagWas = JSON.stringify({ ...M.newFlag({ handle: 'a.test' }), ...more })))
  const rows = (s, did) => [...s.d.database.rows.values()].filter((o) => o.did === did)

  // Another tab confirmed, or signed out, and this one heard nothing of it.
  const WHYS = { 'a flag': (s) => flagIt(s), 'no token': (s) => s.d.local.map.delete(`tracker-backend-session-${A}`) }
  const DOES = {
    'a change': (p) => p.app.store.createTracker('number', { title: 'New', inputMethod: 'toggle' }).catch(() => {}),
    'a drain': (p) => p.app.store.flush(),
    'a load': (p) => p.app.store.load(),
    'a look': (p) => p.fire('visibilitychange', {}),
    'Back into it': (p) => p.fire('pageshow', { persisted: true }),
  }
  for (const [why, how] of Object.entries(WHYS))
    for (const [what, act] of Object.entries(DOES))
      await check(`a tab that missed ${why}: ${what} writes nothing, sends nothing, and it reloads`, async () => {
        const s = arm(setting(app))
        const p = await open(s)
        await loaded(s, p)
        p.asleep = true // no storage event
        s.d.database.rows.set(op(A, 'late').key, op(A, 'late'))
        how(s)
        const again = ['backend-profile', 'spaces', 'spaces-support', 'groups', 'support', 'checkin-device'].map((k) => `tracker-${k}-${A}`) // what a launch writes by itself: with no token, it goes
        const keys = JSON.stringify([...s.d.local.map].filter(([k]) => why === 'a flag' || !again.includes(k)))
        const calls = s.w.calls.length
        act(p)
        await s.w.pass(30000)
        same([p.dead, p.to], ['reloaded', `${APP}/`], 'the page')
        same(s.w.calls.slice(calls).map((c) => c.xrpc || c.path), [], 'what it asked for')
        same(rows(s, A).map((o) => o.rkey), ['late'], 'what is queued')
        same(JSON.stringify([...s.d.local.map]), keys, 'what is stored')
      })
  await check('a tab that is told reloads at once', async () => {
    const s = arm(setting(app))
    const p = await open(s)
    await loaded(s, p)
    flagIt(s)
    p.fire('storage', { key: `tracker-deleting-${A}` })
    await gone(s, p)
    same(p.dead, 'reloaded', 'the page')
  })
  await check('a tab at the question, when another stops it: reloads into the app', async () => {
    const s = arm(setting(app))
    flagIt(s)
    const p = await open(s)
    same(p.phase, 'deleting', 'it asks')
    s.d.local.map.delete(`tracker-deleting-${A}`)
    p.fire('storage', { key: `tracker-deleting-${A}` })
    await gone(s, p)
    same(p.dead, 'reloaded', 'the page')
    same((await open(s)).phase, 'app', 'and then')
  })
  await check('the other account’s tab goes on', async () => {
    const s = arm(setting(app))
    s.d.local.map.set('tracker-backend-did', B)
    const p = await open(s)
    await loaded(s, p)
    flagIt(s)
    p.fire('storage', { key: `tracker-deleting-${A}` })
    ok(p.app.deletion.mayWrite(B), 'it may write')
    await s.w.of(p, p.app.store.createTracker('number', { title: 'New', inputMethod: 'toggle' }))
    await s.w.pass(30000)
    same([p.dead, s.b.repo.get(at('number')).size], [null, 2], 'and does')
  })
  await check('storage that can’t be read stops nobody', async () => {
    const w = new World({ app })
    const p = w.device({ storage: false }).open('/')
    same([p.app.deletion.mayWrite(A), p.app.deletion.readFlag(A), p.app.deletion.startFlag(A, {})], [true, null, false], 'may write, no flag, and none to be had')
  })
  await check('a flag that is gone is never written again', async () => {
    const s = arm(setting(app))
    flagIt(s)
    const p = await open(s)
    same(p.app.deletion.updateFlag(A, { deleted: 5 }), true, 'while it is there')
    s.d.local.map.delete(`tracker-deleting-${A}`)
    same([p.app.deletion.updateFlag(A, { deleted: 6 }), s.d.local.map.has(`tracker-deleting-${A}`)], [false, false], 'and after')
  })

  /* DATA_DELETED, at each of the four places it is heard */
  const cleared = (s, did) => [...s.d.local.map.keys()].filter((k) => k.includes(did) && !k.startsWith('tracker-deleting-')).concat(s.d.database.of(did).map((o) => o.key), [...s.d.caches.kept.keys()])
  // (The copy is in its rows once the app has been open as that account.)
  const untouched = (s, did) =>
    [`tracker-cache-v2-${did}`, `tracker-backend-session-${did}`, `tracker-share-${did}`].filter((k) => !s.d.local.map.has(k) && !(k.includes('cache') && s.d.database.copy.has(`${did}|`)))
  const deletedToast = `@a.test’s ${APP_NAME} data was deleted, so it’s signed out and cleared here.`
  for (const [name, flag, want] of [
    ['no flag', null, 'toast'],
    ['a flag, and the server never called', {}, 'toast'],
    ['a flag whose call was made', { plan: { host: 'host.test', left: { records: 'refused', count: 2 } } }, 'done'],
  ])
    await check(`heard at launch, with ${name}: ${want === 'done' ? 'Done, with what was left' : 'cleared, and a toast'}`, async () => {
      const s = arm(setting(app))
      s.d.database.rows.set(op(A, 'late').key, op(A, 'late'))
      if (flag) flagIt(s, flag)
      s.a.deleteElsewhere()
      const tab = new FakeStorage()
      const p = await open(s, '/trackers', { tab })
      same([p.dead, p.to], ['left', `${APP}/`], 'the page goes')
      const q = await open(s, p.to, { tab })
      same([cleared(s, A), untouched(s, B), s.laws], [[], [], []], 'A’s are gone, B’s are not')
      if (want === 'done') {
        same([q.phase, q.app.deletion.readNote().left], ['deleted', { records: 'refused', count: 2, spaces: null, other: [] }], 'the done page')
        same(q.said, '', 'and no toast')
      } else same([q.phase, inUse(q), q.said], ['app', B, `${deletedToast} 1 change that was never sent is gone.`], 'on as B, with a toast')
      ok(!s.w.calls.some((c) => c.path === '/oauth/logout'), 'no sign-out: there is nothing left to end')
    })
  // The same, a moment after a launch drew the account from this device (useAuth.js#opensAhead).
  const slowSession = async (s, more = () => {}) => {
    s.a.terms = 1
    const q = await open(s)
    await loaded(s, q)
    await s.w.pass(3000)
    q.die('closed')
    more()
    s.w.slow = (call) => (call.path === '/oauth/session' ? 3000 : 0)
    return s.w.calls.length
  }
  await check('heard after the app opened on the saved session: what was tapped meanwhile never goes, and the device is cleared', async () => {
    const s = arm(setting(app))
    const from = await slowSession(s, () => s.a.deleteElsewhere())
    const tab = new FakeStorage()
    const p = await open(s, '/trackers', { tab })
    same([p.phase, !!p.app.auth.getOAuthClient().settled(), p.dead], ['app', true, null], 'it opens with the question still out')
    ok(await s.w.until(() => p.app.store.getTrackerState().status === 'ready' && p.app.store.getTrackerState().trackers.length), 'and draws the account')
    for (let i = 0; i < 3; i++) p.app.store.createTracker('number', { title: `New ${i}`, inputMethod: 'toggle' }).catch(() => {})
    p.fire('visibilitychange', {})
    p.app.store.load().catch(() => {})
    ok(await s.w.until(() => p.dead), 'the page goes')
    const sent = s.w.calls.slice(from).filter((c) => c.token === s.tokens[A] || c.token === '')
    same(sent.filter((c) => c.path !== '/push/config').map((c) => c.path), ['/oauth/session'], 'nothing of the account was asked for or sent, but the question')
    const q = await open(s, p.to, { tab })
    same([q.phase, inUse(q), cleared(s, A), untouched(s, B), s.laws], ['app', B, [], [], []], 'on as B, A’s gone, B’s not')
    ok(q.said.startsWith(deletedToast) && /3 changes that were never sent are gone/.test(q.said), `and told: ${q.said}`)
  })
  await check('a launch with anything of a deletion on the device waits for the answer', async () => {
    for (const [what, how] of Object.entries({ 'a flag': (s) => flagIt(s), 'the other account’s flag': (s) => s.d.local.map.set(`tracker-deleting-${B}`, JSON.stringify(M.newFlag({ handle: 'b.test' }))), 'the done note': (s) => s.d.local.map.set('tracker-deleted', JSON.stringify({ did: A, at: Date.now(), left: null })) })) {
      const s = arm(setting(app))
      await slowSession(s, () => how(s))
      const at = s.w.now
      const p = await open(s, '/')
      ok(s.w.now - at >= 3000 && p.app.auth.getOAuthClient().settled() === null, `${what}: it opened before the answer, ${s.w.now - at} ms`)
    }
  })
  await check('heard in the middle of using it: the session is asked about once, before any sign-in', async () => {
    const s = arm(setting(app))
    const tab = new FakeStorage()
    const p = await open(s, '/', { tab })
    await loaded(s, p)
    s.a.deleteElsewhere()
    const from = s.w.calls.length
    p.app.store.createTracker('number', { title: 'New', inputMethod: 'toggle' }).catch(() => {})
    ok(await s.w.until(() => p.dead), 'the page goes')
    same(s.w.calls.slice(from).filter((c) => c.path === '/oauth/session').length, 1, 'times it asked')
    const q = await open(s, p.to, { tab })
    same([inUse(q), cleared(s, A), q.said.startsWith(deletedToast)], [B, [], true], 'on as B, cleared, and told')
  })
  await check('heard by a load that read the records straight from their host: cleared, never drawn as an account with nothing in it', async () => {
    for (const emptied of [true, false]) {
      // With no spaces nothing of a load goes through our server but the question about the session.
      const s = setting(app, { spaces: false })
      s.a.hostSpaces = s.a.backendSpaces = false
      s.w.rule = null // the repo is emptied by hand
      const tab = new FakeStorage()
      const p = await open(s, '/', { tab })
      await loaded(s, p)
      const had = p.app.store.getTrackerState().trackers.length
      if (emptied) s.a.deleteElsewhere()
      else for (const session of s.w.sessions.values()) if (session.did === A) session.state = 'deleted'
      const from = s.w.calls.length
      p.app.store.load().catch(() => {})
      let fewest = had
      for (let i = 0; i < 1000 && !p.dead; i++) {
        await s.w.pass(10)
        const { status, trackers } = p.app.store.getTrackerState() // 'idle' once it is cleared, and the page on its way
        if (!p.dead && status === 'ready') fewest = Math.min(fewest, trackers.length)
      }
      const straight = s.w.calls.slice(from).filter((c) => c.url.origin === PDS)
      ok(straight.length && straight.every((c) => !c.token), `the load read from the host itself, with no sign-in (${straight.length})`)
      const q = await open(s, p.to, { tab })
      same([had > 0, fewest, inUse(q), cleared(s, A), q.said.startsWith(deletedToast)], [true, had, B, [], true], emptied ? 'nothing left at the host' : 'all of it still there')
    }
  })
  await check('heard on the way into the other account, and by the look at the others at launch', async () => {
    for (const how of ['switch', 'launch']) {
      const s = setting(app)
      s.w.rule = null // B is the one that goes here
      if (how === 'launch') s.b.deleteElsewhere()
      const p = await open(s)
      if (how === 'switch') {
        await loaded(s, p)
        s.b.deleteElsewhere()
        same((await s.w.of(p, p.app.auth.switchAccount(B))).reason, 'deleted', 'the switch')
      } else await s.w.pass(3000)
      same([p.dead, inUse(p), cleared(s, B), untouched(s, A)], [null, A, [], []], how)
      ok(!s.d.local.map.get('tracker-accounts').includes(B), 'the list lets go of it')
      ok(toastsOf(p).startsWith(`@b.test’s ${APP_NAME} data was deleted`), `${how}: it says “${toastsOf(p)}”`)
    }
  })
  await check('a host that says it, through the proxy or a read of a space: nothing happens', async () => {
    const s = arm(setting(app))
    s.w.fault = (i, call) => (call.path === '/oauth/proxy' || call.path === '/spaces/read' ? () => ({ status: 401, body: { success: false, code: 'DATA_DELETED', error: 'DATA_DELETED' } }) : null)
    const p = await open(s)
    await s.w.pass(HOUR)
    same([p.dead, inUse(p), untouched(s, A), untouched(s, B), toastsOf(p)], [null, A, [], [], ''], 'the page, and the device')
  })
  await check('a sign-in between the question and its answer: the old session’s end says nothing about the new', async () => {
    for (const when of ['launch', 'later']) {
      const s = arm(setting(app))
      let fresh = null
      s.w.fault = (i, call) => {
        if (fresh || call.path !== '/oauth/session' || call.token !== s.tokens[A] || (when === 'later' && s.a.server.gone === false)) return null
        s.w.sessions.get(s.tokens[A]).state = 'deleted'
        fresh = s.w.signIn(A) // in another tab
        s.d.local.map.set(`tracker-backend-session-${A}`, fresh)
        return null
      }
      const p = await open(s)
      if (when === 'later') {
        await loaded(s, p)
        s.a.server.gone = true
        await s.w.of(p, p.app.auth.getOAuthClient().revalidate())
      }
      await s.w.pass(3000)
      same([p.dead, inUse(p), p.app.auth.getOAuthClient().sessionToken === fresh, untouched(s, A)], [null, A, true, []], when)
    }
  })

  /* the first drain after a sign-in */
  const signedOutWith = (s, ...ops) => {
    const m = s.d.local.map
    for (const k of [...m.keys()]) if (k.includes(A)) m.delete(k)
    m.set('tracker-backend-did', B)
    m.delete('tracker-backend-session-' + B)
    m.delete('tracker-backend-did')
    m.set('tracker-accounts', JSON.stringify([{ did: A, handle: 'a.test', signedOut: true, usedAt: 2 }, { did: B, handle: 'b.test', signedOut: true, usedAt: 1 }]))
    ops.forEach((o) => s.d.database.rows.set(o.key, o))
    return arm(s)
  }
  const back = async (s) => {
    const p = await open(s)
    same(p.phase, 'signed-out', 'signed out')
    p.app.auth.getOAuthClient().signIn(A, { redirectPath: '/' })
    await gone(s, p)
    const q = await open(s, cameBack(s, p.to, A), { tab: p.tab })
    await s.w.pass(5000)
    return q
  }
  const prefs = { ...op(A, 'self'), collection: at('preferences'), key: `${A}::${at('preferences')}::self`, record: { onboardedAt: 'x' } }
  await check('signed out when it was deleted elsewhere: the queue is dropped, and said', async () => {
    const s = signedOutWith(setting(app), op(A, 'one'), op(A, 'two'))
    s.a.deleteElsewhere()
    s.a.server.gone = false
    const p = await back(s)
    same([s.a.count(), rows(s, A).length, rows(s, B).length], [0, 0, 1], 'nothing was put back, and the other account’s waits')
    ok(toastsOf(p).includes(M.emptiedWords(2)), `it says “${toastsOf(p)}”`)
  })
  await check('the same with a first run waiting to be sent: it is sent', async () => {
    const s = signedOutWith(setting(app), op(A, 'one'), prefs)
    s.a.deleteElsewhere()
    await back(s)
    same([s.a.count(), rows(s, A).length], [2, 0], 'both went')
  })
  await check('the same with no answer: it waits, and is sent once the account is seen to be there', async () => {
    for (const kind of ['drop', 500, 'portal', 400]) {
      const s = signedOutWith(setting(app), op(A, 'one'))
      let off = true
      s.w.fault = (i, call) => (off && call.xrpc?.endsWith('describeRepo') ? kind : null)
      const p = await back(s)
      same([s.a.repo.get(at('entry')).has('one'), rows(s, A).length], [false, 1], `${kind}: it waits`)
      off = false
      p.app.store.flush()
      await s.w.pass(60000)
      same([s.a.repo.get(at('entry')).has('one'), rows(s, A).length], [true, 0], `${kind}: and goes`)
    }
  })

  /* Signing out */
  await check('a sign-out, of the account in use or of another here, lets go of the pictures: they are nobody’s alone', async () => {
    const s = setting(app)
    s.w.rule = null
    const p = await open(s)
    await loaded(s, p)
    same([(await s.w.of(p, p.app.auth.signOutAccount(B))).ok, s.d.caches.kept.size, p.dead], [true, 0, null], 'the other one')
    s.d.caches.kept.set(PICTURES, [A])
    same([(await s.w.of(p, p.app.auth.signOutEverywhere())).ok, s.d.caches.kept.size], [true, 0], 'the one in use')
    const t = setting(app)
    t.w.rule = null
    t.d.caches.mute = true
    const q = await open(t)
    await loaded(t, q)
    same((await t.w.of(q, q.app.auth.signOutEverywhere())).ok, true, 'and a cache that doesn’t answer holds nobody in')
  })

  // The other tab's launch waits for its session answer, or has opened ahead of it, and the
  // answer lands at any moment of this one's: before, in the instant the other is told and goes, after.
  for (const [what, first, act] of [
    ['signed out of', A, (s, q) => s.w.of(q, q.app.auth.signOutEverywhere())],
    ['forgotten', B, async (s, q) => (await s.w.of(q, q.app.auth.signOutAccount(A)), await s.w.of(q, q.app.auth.forgetAccount(A)))],
  ])
    await check(`${what} in another tab while a launch has its session asked about: the answer puts nothing of it back, and the launch goes on without it`, async () => {
      for (const ahead of [true, false])
        for (const late of [10, 30, 50, 70, 90, 3000]) {
          const s = setting(app)
          s.w.rule = null
          const at = `${ahead ? 'opened ahead' : 'waiting'}, the answer after ${late} ms`
          await slowSession(s)
          const { map } = s.d.local
          for (const [k, v] of [...map]) if (k.includes(A) && v === '{}') map.delete(k) // what the app itself keeps, and no more
          const profile = `tracker-backend-profile-${A}`
          if (!ahead) map.set(profile, JSON.stringify({ ...JSON.parse(map.get(profile)), terms: null }))
          s.w.slow = null
          map.set('tracker-backend-did', first)
          const q = await open(s)
          await loaded(s, q)
          map.set('tracker-backend-did', A)
          const asked = s.w.calls.length
          s.w.slow = (call) => (call.path === '/oauth/session' ? late : 0)
          let p = null
          open(s, '/').then((x) => (p = x))
          ok(await s.w.until(() => s.w.calls.slice(asked).some((c) => c.path === '/oauth/session')), `${at}: it asks`)
          s.w.slow = null
          await act(s, q)
          await s.w.pass(HOUR)
          same([cleared(s, A), !!p.dead || inUse(p) !== A], [[], true], at)
          same((JSON.parse(map.get('tracker-accounts')).find((e) => e.did === A) || { signedOut: true }).signedOut, true, `${at}: and it isn’t listed as signed in`)
        }
    })
  await check('…and where this tab sees what the other removed only a moment later, and writes as if the account were still here', async () => {
    let wrote = 0
    for (let n = 0; n < 48; n++) {
      const [ahead, late] = [n % 2 === 0, 2 + n * 2]
      const s = setting(app)
      s.w.rule = null
      const q = await open(s)
      await loaded(s, q)
      const { local } = s.d
      for (const [k, v] of [...local.map]) if (k.includes(A) && v === '{}') local.map.delete(k)
      const profile = `tracker-backend-profile-${A}`
      if (!ahead) local.map.set(profile, JSON.stringify({ ...JSON.parse(local.map.get(profile)), terms: null }))
      const asked = s.w.calls.length
      s.w.slow = (call) => (call.path === '/oauth/session' ? late : 0)
      open(s, '/')
      ok(await s.w.until(() => s.w.calls.slice(asked).some((c) => c.path === '/oauth/session')), `${late} ms: it asks`)
      local.lag = 30
      let there = true
      s.w.rule = ({ key }) => key === profile && ((wrote += !there && local.map.has(profile)), (there = local.map.has(profile)))
      await s.w.of(q, q.app.auth.signOutEverywhere())
      await s.w.pass(HOUR)
      same([cleared(s, A), s.d.pages.filter((p) => !p.dead).map(inUse).includes(A)], [[], false], `${ahead ? 'opened ahead' : 'waiting'}, the answer after ${late} ms`)
    }
    ok(wrote > 0, 'it wrote, at some of them')
  })
  await check('…nor do the check-in times a load brings from the private space stay, written in that moment', async () => {
    const s = setting(app)
    s.w.rule = null
    const key = `tracker-checkin-device-${A}`
    const [p, q] = [await open(s), await open(s)]
    for (const x of [p, q]) await loaded(s, x)
    s.d.local.lag = 30
    let wrote = 0
    s.w.rule = ({ key: k }) => {
      if (k !== `tracker-backend-session-${A}` || s.d.local.map.has(k)) return
      s.w.after(10, () => (wrote += p.app.setCheckinDevice('morning', { times: ['07:30'] }) && s.d.local.map.has(key)), p)
    }
    await s.w.of(q, q.app.auth.signOutEverywhere())
    await s.w.pass(HOUR)
    same([wrote, p.dead, s.d.local.map.has(key)], [1, 'reloaded', false])
  })
  await check('a session that ends by itself, found by another tab: this one reloads, and what only the device holds of the account stays', async () => {
    const notes = JSON.stringify({ mine: [], groups: {}, asked: { 'did:plc:g1': '2026-10-01T00:00:00Z' }, events: [], declined: { 'did:plc:g2': '2026-10-01T00:00:00Z' } })
    const times = JSON.stringify({ morning: { times: ['07:30'], remind: true, at: '2026-10-01T00:00:00Z' } })
    for (const how of ['a launch', 'the look at the others', 'the switch', 'a sign-out'])
      for (const lag of [0, 30]) {
        const at = `${how}, heard ${lag} ms late`
        const s = setting(app)
        s.w.rule = null
        const { map } = s.d.local
        map.set(`tracker-groups-${A}`, notes)
        map.set(`tracker-checkin-device-${A}`, times)
        const p = await open(s)
        await loaded(s, p)
        map.set('tracker-backend-did', how === 'a launch' ? A : B)
        const q = how === 'a launch' ? null : await open(s)
        if (q) await loaded(s, q)
        const spaces = map.get(`tracker-spaces-${A}`)
        ok(spaces && inUse(p) === A, `${at}: in the account, its spaces known`)
        if (how !== 'a sign-out') s.w.sessions.get(s.tokens[A]).state = 'ended'
        else map.set('tracker-backend-did', A)
        s.d.local.lag = lag
        const c = q?.app.auth.getOAuthClient()
        if (how === 'a launch') {
          map.delete(`tracker-backend-profile-${A}`) // one that opens on no answer waits for it
          await open(s)
        } else if (how === 'a sign-out') await s.w.of(q, q.app.auth.signOutAccount(A))
        else await s.w.of(q, how === 'the switch' ? c.switchTo(A) : c.checkAccounts())
        await s.w.pass(30000)
        const kept = how !== 'a sign-out'
        same([p.dead, map.has(`tracker-backend-session-${A}`), map.has(`tracker-backend-profile-${A}`)], ['reloaded', false, false], at)
        same([map.get(`tracker-groups-${A}`) || null, map.get(`tracker-spaces-${A}`) || null, map.get(`tracker-checkin-device-${A}`) || null], kept ? [notes, spaces, times] : [null, null, null], `${at}: what is kept`)
        same(JSON.parse(map.get('tracker-accounts')).find((e) => e.did === A).ended, kept || undefined, `${at}: what the list says`)
      }
  })
  await check('the other accounts asked about at launch, and a switch, with one signed out of or forgotten in another tab before the answer: it stays so', async () => {
    for (const how of ['the look at the others', 'the switch']) {
      const s = setting(app)
      s.w.rule = null
      const q = await open(s)
      await loaded(s, q)
      const p = await open(s)
      await loaded(s, p)
      s.w.slow = (call) => (call.path === '/oauth/session' ? 3000 : 0)
      const asked = s.w.calls.length
      const c = p.app.auth.getOAuthClient()
      let answer = null
      ;(how === 'the switch' ? c.switchTo(B) : c.checkAccounts()).then((x) => (answer = x))
      ok(await s.w.until(() => s.w.calls.length > asked), `${how}: it asks`)
      await s.w.of(q, q.app.auth.signOutAccount(B))
      same(await s.w.of(q, q.app.auth.forgetAccount(B)), true, `${how}: forgotten`)
      await s.w.until(() => answer)
      same([cleared(s, B), s.d.local.map.get('tracker-accounts').includes(B), s.d.local.map.get('tracker-backend-did')], [[], false, A], how)
      if (how === 'the switch') same(answer, { ok: false, reason: 'signed-out' }, how)
    }
  })

  /* Forget */
  await check('Forget: everything an account left here, and nothing of another’s', async () => {
    const s = setting(app)
    s.w.rule = null
    s.d.database.rows.set(op(A, 'late').key, op(A, 'late'))
    s.a.limit = { limit: 1, remaining: 0, every: 24 * HOUR, resetAt: 24 * HOUR }
    s.d.local.map.delete(`tracker-backend-session-${B}`)
    s.d.subscribed = true
    const p = await open(s)
    same(await s.w.of(p, p.app.auth.forgetCosts(B)), { unsent: 1, flagged: false }, 'what it would lose')
    same(await s.w.of(p, p.app.auth.forgetAccount(B)), true, 'forgotten')
    same([cleared(s, B), untouched(s, A), JSON.parse(s.d.local.map.get('tracker-last-clock'))[B] ?? null], [[], [], null], 'B’s are gone, A’s are not')
    ok(!s.d.local.map.get('tracker-accounts').includes(B), 'the list lets go of it')
    same(await s.w.of(p, p.app.auth.forgetAccount(A)), false, 'never the one in use')
    same(s.d.subscribed, true, 'and the reminders of the one in use still come')
  })
  await check('Forget, with a deletion begun, and on a device that won’t let go', async () => {
    const s = setting(app)
    s.w.rule = null
    s.d.local.map.delete(`tracker-backend-session-${B}`)
    s.d.local.map.set(`tracker-deleting-${B}`, JSON.stringify(M.newFlag({ handle: 'b.test' })))
    const p = await open(s)
    same(await s.w.of(p, p.app.auth.forgetCosts(B)), { unsent: 1, flagged: true }, 'what it would leave')
    s.d.local.stuck = (k) => k === `tracker-share-${B}`
    same([await s.w.of(p, p.app.auth.forgetAccount(B)), s.d.local.map.get('tracker-accounts').includes(B), s.d.local.map.has(`tracker-deleting-${B}`)], [false, true, true], 'it is still listed')
    s.d.local.stuck = null
    same([await s.w.of(p, p.app.auth.forgetAccount(B)), cleared(s, B), s.d.local.map.has(`tracker-deleting-${B}`)], [true, [], false], 'and then it isn’t')
  })
  await check('the only account on the device: the landing after Done', async () => {
    const s = setting(app)
    s.w.rule = null
    for (const k of [...s.d.local.map.keys()]) if (k.includes(B)) s.d.local.map.delete(k)
    s.d.local.map.set('tracker-accounts', JSON.stringify([{ did: A, handle: 'a.test', usedAt: 2 }]))
    s.d.database.rows.clear()
    s.d.subscribed = true
    const out = await person(s)
    ok(M.isAllGone(out.note), 'the done page was read')
    same(s.d.subscribed, false, 'no reminder comes here any more')
    same([(await open(s)).phase, remains(s), s.d.local.map.has('tracker-had-session')], ['signed-out', [], false], 'and then')
  })
}

async function runs(app) {
  let calls = 0
  let effects = 0
  await check('a deletion with nothing in its way: one page, then Done', async () => {
    const s = arm(setting(app))
    const out = await person(s)
    ended(s, out)
    same(out.phases, ['app', 'deleted'], 'the pages')
    same(out.problems, [], 'what stood in its way')
    calls = s.w.calls.length
    effects = s.w.effects
    if (process.env.TRACE) s.w.calls.forEach((c, i) => console.log(i + 1, c.xrpc || c.path, c.status))
  })
  const crew = new Crew(Math.max(2, Math.min(6, os.cpus().length - 2)))
  const each = (n, fn) => Array.from({ length: n }, (_, i) => fn(i + 1)).flat()
  const range = calls + 4
  await crew.all('any answer that goes wrong, once, at every call', 'fault', each(range, (n) => [...KINDS, 'ended', 'reauth'].map((kind) => ({ n, kind, last: 1 }))))
  await crew.all('the same three times over', 'fault', each(range, (n) => ['drop', 'lost', 'broken', 429, 500, 400, 'reauth'].map((kind) => ({ n, kind, last: 3 }))))
  await crew.all('and from then on, until they have tried again twice', 'fault', each(range, (n) => ['drop', 'lost', 500, 400, 'html', 'mute'].map((kind) => ({ n, kind, last: 'two' }))))
  await crew.all('the page is closed after every single thing it changes', 'close', each(effects + 4, (n) => ({ n })), { least: effects - 6 })
  await crew.all('Stop, at every call', 'stop', each(range, (n) => ({ n })), { least: 30 })
  await crew.all('into the other account, at every call', 'switch', each(range, (n) => ({ n })), { least: 30 })
  await crew.all('another device finishes first, at every call of a deletion', 'elsewhere', each(range, (n) => ({ n, flag: true })), { least: 40 })
  await crew.all('another device deletes the account while the app is open', 'elsewhere', each(30, (n) => ({ n, flag: false })), { least: 20 })
  await crew.all('and the page that hears of it is closed after every single thing', 'hearing', each(40, (n) => ({ n })), { least: 20 })
  await crew.all('leaving the records at a host that refuses, closed after every single thing', 'leaving', each(45, (n) => ({ n })), { least: 30 })
  await crew.all('the host refuses a record, each in turn', 'refuse', each(12, (n) => [400, 500].map((how) => ({ i: n - 1, with: how }))), { least: 20 })
  crew.end()
  await scenes(app)
}

/* ---- one scene at a time ---- */

async function scenes(app) {
  const at = (name) => NS + name
  const none = { records: {}, spaces: false }
  const batches = (s) => s.w.calls.filter((c) => c.xrpc === 'com.atproto.repo.applyWrites')

  for (const n of [0, 1, 200, 201]) {
    await check(`${n} records`, async () => {
      const s = arm(setting(app, { ...none, records: { entry: n } }))
      const out = await person(s)
      ended(s, out)
      same(batches(s).map((c) => c.body.writes.length), n === 0 ? [] : n === 201 ? [200, 1] : [n], 'the batches')
    })
  }

  // 30,000 at a host that takes 5,000 an hour, which another app is using too.
  const long = async (shift) => {
    const s = setting(app, { ...none, records: { entry: 29000, number: 1000 } })
    s.d.shift = shift
    s.a.limit = { limit: 5000, every: HOUR }
    let least = Infinity
    let most = 0
    s.a.afterWrite = (a) => (least = Math.min(least, a.limit.remaining))
    const out = await person(arm(s))
    ended(s, out)
    for (const c of batches(s)) most = Math.max(most, c.body.writes.length)
    return { at: s.w.now, least, most, refused: s.w.calls.filter((c) => c.status === 429).length, seen: out }
  }
  await check('30,000 records in about seven hours, with a tenth of the limit left to other apps', async () => {
    const r = await long(0)
    same(r.most, 200, 'the largest batch')
    same(r.refused, 0, 'times the host had to say stop')
    ok(r.least >= 300, `it went down to ${r.least} of 5,000`)
    ok(r.at > 6 * HOUR && r.at < 8 * HOUR, `it took ${(r.at / HOUR).toFixed(1)} hours`)
    for (const days of [1, -1]) same((await long(days * 24 * HOUR)).at, r.at, `with the device’s clock ${days} day out, the same`)
  })
  await check('a 429 waits as long as the host asked, whatever the device’s clock says', async () => {
    const one = async (shift, asks, jump = 0) => {
      const s = arm(setting(app, { ...none, records: { entry: 1 } }))
      s.d.shift = shift
      let hit = null
      s.w.fault = (i, call) => {
        if (call.xrpc !== 'com.atproto.repo.applyWrites' || (hit && hit.n >= asks.length)) return null
        hit ||= { n: 0, at: [] }
        hit.at.push(s.w.now)
        s.w.after(20000, () => (s.d.shift += jump))
        const retryAfter = asks[hit.n++]
        return () => ({ status: 429, body: { success: false, code: 'RateLimitExceeded', retryAfter } })
      }
      ended(s, await person(s))
      const tries = batches(s).map((c) => c.at)
      return tries.slice(1).map((t, i) => Math.round((t - tries[i]) / 1000))
    }
    same(await one(0, [120]), [120], 'seconds between')
    same(await one(24 * HOUR, [120]), [120], 'with the clock a day ahead')
    same(await one(-24 * HOUR, [120]), [120], 'and a day behind')
    for (const jump of [24 * HOUR, -24 * HOUR]) same(await one(0, [120], jump), [120], 'and set to another day meanwhile')
    same(await one(0, [60, 60, 60, 60, 60, 60, 60]), [60, 120, 240, 480, 900, 900, 900], 'doubling to a quarter of an hour')
    same(await one(0, [3000, 3000]), [3000, 3000], 'never less than it asked')
  })

  await check('a collection the sign-in doesn’t cover: once, then named', async () => {
    const s = arm(setting(app))
    s.a.uncovered.add(at('habit'))
    const out = await person(s)
    ended(s, out, { all: false })
    same(batches(s).filter((c) => c.body.writes[0].collection === at('habit')).length, 1, 'times it was tried')
    same(out.note.left, { records: null, count: 0, spaces: null, other: ['habit'] }, 'what is left')
    same(still(s), ['1 habit'], 'what the host has')
    same([M.doneWords(out.note).title, M.doneWords(out.note).left], ['Most of your data is deleted', ['Records from an early version, which this app can’t delete: habit.']], 'the words')
  })
  await check('a sign-in that covers too little: nothing deleted until they have signed in again', async () => {
    const s = arm(setting(app))
    s.a.missing = [at('like')]
    const signIn = s.w.signIn.bind(s.w)
    s.w.signIn = (did) => ((s.a.missing = []), same(batches(s).length, 0, 'batches before it'), signIn(did))
    const out = await person(s)
    ended(s, out)
    same(out.problems, ['scope'], 'what it said')
  })

  for (const [word, kind] of [['RepoDeactivated', 'deactivated'], ['AccountDeactivated', 'deactivated'], ['RepoSuspended', 'barred'], ['RepoTakendown', 'barred'], ['RepoNotFound', 'barred'], ['AccountTakedown', 'barred']]) {
    await check(`an account that is ${word}: said at once, and what is left is named`, async () => {
      const s = arm(setting(app))
      s.a.away = word
      const out = await person(s, { patience: 0 })
      ended(s, out, { all: false })
      same(out.problems, [kind], 'what it said')
      same(out.note.left.records, kind, 'what is left')
      const told = s.w.calls.find((c) => c.path === '/account/delete')
      same(told.body, { did: A, recordsKept: true }, 'what our server was told')
      same(s.a.spaces.size, 0, 'spaces are tried all the same')
    })
  }
  await check('reactivated meanwhile: everything goes', async () => {
    const s = arm(setting(app))
    s.a.away = 'RepoDeactivated'
    s.onAgain = () => (s.a.away = null)
    ended(s, await person(s))
  })
  for (const when of ['before they begin', 'in the middle'])
    await check(`a sign-in at the host that ended for good ${when}: what our server keeps goes all the same`, async () => {
      const s = arm(setting(app))
      const lose = () => (s.w.sessions.get(s.tokens[A]).state = 'reauth')
      if (when === 'in the middle') s.a.afterWrite = lose
      else lose()
      const out = await person(s, { patience: 0, bold: true, choose: (p, view) => (view.actions.some((x) => x.id === 'leave') ? 'leave' : undefined) })
      ended(s, out, { all: false })
      same(out.problems, ['signin'], 'what it said')
      same([out.note.left.records, out.note.left.spaces], ['signin', when === 'in the middle' ? 'known' : 'perhaps'], 'what is left, and the spaces it couldn’t ask about')
    })
  await check('the account has moved to another host: sign in again, and never “done”', async () => {
    const s = arm(setting(app, none))
    s.a.serverSees = [at('entry')]
    const signIn = s.w.signIn.bind(s.w)
    // The new sign-in is at the new host, where the records are.
    s.w.signIn = (did) => {
      if (s.a.serverSees.length) s.a.fill(at('entry'), 3)
      s.a.serverSees = []
      return signIn(did)
    }
    const out = await person(s)
    ended(s, out)
    ok(out.problems.includes('signin'), `it said ${out.problems.join(', ') || 'nothing'}`)
  })
  await check('something else goes on writing: three rounds, then it says so', async () => {
    const s = arm(setting(app))
    let n = 0
    s.a.afterWrite = (a) => a.put(at('entry'), `new${++n}`)
    const out = await person(s, { patience: 1 })
    same(s.laws, [], 'a rule was broken')
    same(out.problems, ['busy', 'busy'], 'what it said')
    same(out.note.left.records, 'busy', 'what is left')
    s.a.afterWrite = null
  })
  await check('the server finds something saved at the very end: it says so', async () => {
    const s = arm(setting(app))
    s.w.fault = (i, call) => {
      if (call.path !== '/account/delete') return null
      const answer = s.w.serve(call)
      answer.body.recordsLeft = [at('entry')]
      return () => answer
    }
    // (The rule about pages is `ended`'s; here the answer is the server's.)
    const out = await person(s)
    same(out.note.left.records, 'busy', 'what is left')
    same(M.doneWords(out.note).title, 'Most of your data is deleted', 'its title')
  })

  const spaces = (name, prepare, want, habits) =>
    check(`spaces: ${name}`, async () => {
      const s = arm(setting(app, prepare.known ? { known: prepare.known } : {}))
      prepare(s)
      const out = await person(s, habits)
      ended(s, out, { all: false })
      want(s, out)
    })
  await spaces('a host that has none, and none known', (s) => (s.a.hostSpaces = false), (s, out) => {
    same(out.problems, [], 'nothing to say')
    ok(M.isAllGone(out.note), 'all gone')
  })
  const without = (s) => (s.a.spaces.clear(), s.b.spaces.get(s.S.theirs).repos.delete(A))
  await spaces('switched off at our server, and none known: a line on the done page', (s) => (without(s), (s.a.backendSpaces = false)), (s, out) => {
    same(out.problems, [], 'nothing stands in the way')
    same(out.note.spacesOff, true, 'the note')
    ok(M.doneWords(out.note).notes.some((x) => x.text === 'Private spaces are switched off here at the moment, so none was looked for.'), 'the line')
  })
  const cached = { capable: true, personal: `at:space/${A}/${NS}personal/self`, groups: [] }
  await spaces(
    'a no while one is known is no no: said, and left only by choice',
    Object.assign((s) => (s.a.hostSpaces = false), { known: cached }),
    (s, out) => {
      same(out.problems, ['spaces', 'spaces', 'spaces'], 'what it said')
      same(out.note.left.spaces, 'known', 'what is left')
      ok(!M.isAllGone(out.note), 'and it isn’t called gone')
    },
  )
  await spaces(
    'no answer about them, and none known: “any private spaces you have”',
    (s) => (s.w.fault = (i, call) => (call.xrpc?.includes('space.') ? 500 : null)),
    (s, out) => {
      same(new Set(out.problems), new Set(['spaces']), 'what it said')
      same(out.note.left.spaces, 'perhaps', 'what is left')
      same(s.a.spaces.size, 2, 'and they are still there')
    },
  )
  await spaces(
    'left behind, then reached on the way back from our server: not said to be left',
    (s) => {
      let down = true
      s.w.fault = (i, call) => {
        if (call.path === '/account/delete' && down) return (down = false), () => ({ status: 409, body: { success: false, code: 'RECORDS_LEFT', collections: [at('entry')] } })
        return down && call.xrpc?.includes('space.') ? 500 : null
      }
    },
    (s, out) => {
      same(out.problems, ['spaces', 'spaces', 'spaces'], 'what it said')
      same(s.a.spaces.size, 0, 'spaces still there')
      ok(M.isAllGone(out.note), `it says something is left: ${show(out.note.left)}`)
    },
  )
  await spaces(
    'one refusing to go is never called gone',
    (s) => (s.w.fault = (i, call) => (call.xrpc?.endsWith('deleteSpace') && call.body.space.includes('group') ? 400 : null)),
    (s, out) => {
      same(out.note.left.spaces, 'known', 'what is left')
      same([...s.a.spaces.keys()], [s.S.made], 'the group it wouldn’t delete')
    },
  )

  // A host that no longer lists a space this device knew of is asked by its address.
  for (const [says, body, gone] of [['there is no such space', { code: 'SpaceNotFound' }, true], ['nothing, a server in front of it does', {}, false], ['the account is deactivated', { code: 'RepoDeactivated' }, false]]) {
    await spaces(
      `one the host doesn’t list, of which it says ${says}: ${gone ? 'gone' : 'not gone'}`,
      Object.assign(
        (s) => {
          if (gone) s.a.spaces.delete(s.S.personal)
          s.w.fault = (i, call) => {
            if (call.xrpc?.endsWith('deleteSpace') && call.body.space === s.S.personal) return () => ({ status: 404, body: { success: false, error: 'No', ...body } })
            if (!call.xrpc?.endsWith('listSpaces')) return null
            const answer = s.w.serve(call)
            answer.body.data.spaces = answer.body.data.spaces.filter((x) => x.uri !== s.S.personal)
            return () => answer
          }
        },
        { known: cached },
      ),
      (s, out) => {
        same(out.problems.length > 0, !gone, 'it said something')
        same(out.note.left.spaces, gone ? null : 'known', 'what is left')
      },
    )
  }
  await check('a server in front of the host turns a few deletes back: tried again, and nothing was refused', async () => {
    const s = arm(setting(app))
    let turns = 4
    s.w.fault = (i, call) => (/repo[.](applyWrites|deleteRecord)$/.test(call.xrpc || '') && turns-- > 0 ? () => ({ status: 403, body: { success: false, error: 'No clear answer', code: 'HOST_UNCLEAR' } }) : null)
    const out = await person(s)
    ended(s, out)
    same(out.problems, [], 'what it said')
  })

  for (const [status, code] of [[500, 'SERVER_DELETE_FAILED'], [503, 'not_configured'], [503, 'VALIDATION_TRANSIENT_ERROR'], [400, 'BAD_REQUEST'], [415, 'UNSUPPORTED_MEDIA_TYPE'], [503, 'HOST_UNREACHABLE']]) {
    await check(`our server says ${code}: it says so, and tries again`, async () => {
      const s = arm(setting(app))
      let off = false
      s.onAgain = (n) => (off = n >= 3)
      s.w.fault = (i, call) => (call.path === '/account/delete' && !off ? () => ({ status, body: { success: false, code } }) : null)
      const out = await person(s)
      ended(s, out)
      const kind = code === 'HOST_UNREACHABLE' ? 'silent' : 'server'
      same(out.problems, [kind, kind, kind], 'what it said')
    })
  }
  await check('our server says WRONG_ACCOUNT: the page reloads, and asks', async () => {
    const s = arm(setting(app))
    let once = false
    s.w.fault = (i, call) => (call.path === '/account/delete' && !once ? ((once = true), () => ({ status: 409, body: { success: false, code: 'WRONG_ACCOUNT' } })) : null)
    const out = await person(s)
    ended(s, out)
    same(out.phases, ['app', 'deleting', 'deleted'], 'the pages')
  })
  for (const [reason, kind] of [['deactivated', 'deactivated'], ['barred', 'barred']]) {
    await check(`our server hears the account is ${reason}`, async () => {
      const s = arm(setting(app))
      s.w.fault = (i, call) => (call.path === '/account/delete' && !call.body.recordsKept ? () => ({ status: 409, body: { success: false, code: 'HOST_REFUSES', reason } }) : null)
      const out = await person(s, { patience: 0 })
      same([out.problems, out.note.left.records], [[kind], kind], 'what it said, and what is left')
    })
  }
  await check('a server from before this: nothing begins', async () => {
    const s = arm(setting(app))
    s.a.serverCan = false
    const p = await open(s)
    same(await confirm(s, p), 'server', 'the answer')
    ok(!s.d.local.map.has(`tracker-deleting-${A}`), 'no flag')
    await s.w.pass(HOUR)
    same([s.a.count(), s.a.server.gone, p.dead], [11, false, null], 'and nothing is deleted')
  })
  await check('nowhere to keep the flag: nothing begins', async () => {
    const s = arm(setting(app))
    s.d.local.full = (k) => k.startsWith('tracker-deleting-')
    const p = await open(s)
    same(await confirm(s, p), 'storage', 'the answer')
    await s.w.pass(HOUR)
    same([s.a.count(), s.a.server.gone, p.dead], [11, false, null], 'and nothing is deleted')
    // It goes on being the app: what is logged is still sent.
    ok(p.app.deletion.mayWrite(A), 'the app goes on')
  })

  for (const raw of ['{', '[]', 'null', '""', '{"v":1}']) {
    await check(`a flag that reads ${raw}: the question, and nothing by itself`, async () => {
      const s = arm(setting(app))
      s.d.local.map.set(`tracker-deleting-${A}`, raw)
      const p = await open(s)
      same([p.phase, runnerOf(p).getState().step], ['deleting', 'question'], 'what opens')
      await s.w.of(p, runnerOf(p).open())
      p.app.store.initTrackers(p.app.auth.getOAuthClient().agent, A, 'a.test') // the gate wouldn't; it is refused
      await s.w.pass(1000) // the other account's session is asked about, as at every launch
      const before = s.w.calls.length
      p.fire('online', {})
      p.fire('visibilitychange', {})
      await s.w.pass(24 * HOUR)
      same([s.a.count(), s.w.calls.slice(before).map((c) => c.xrpc || c.path), p.dead], [11, [], null], 'a day later')
      p.die('closed')
      const out = await person(s)
      ended(s, out)
    })
  }

  const stuck = (name, jam, free) =>
    check(`this device won’t let go of ${name}: never “done”, and again at the next launch`, async () => {
      const s = arm(setting(app))
      s.d.database.rows.set(op(A, 'late').key, op(A, 'late'))
      jam(s)
      let seen = 0
      const out = await person(s, {
        choose: (p, view) => {
          if (!view.actions.some((x) => x.id === 'notnow')) return undefined
          same([view.stop, view.line], [false, M.DELETE_WORDS.device], 'what it says')
          ok(!s.d.local.map.has('tracker-deleted'), 'and no note')
          if (++seen === 2) free(s)
          return 'again'
        },
      })
      ended(s, out)
      same(out.problems, ['device', 'device'], 'it said so')
    })
  await stuck('its queue', (s) => (s.d.database.stuck = 'tracker-outbox-v2'), (s) => (s.d.database.stuck = false))
  await stuck('its copy', (s) => (s.d.database.stuck = 'tracker-snapshot-v1'), (s) => (s.d.database.stuck = false))
  await stuck('a copy that never answers', (s) => (s.w.fault = (i, c) => (c.path === '/account/delete' && (s.d.database.mute = 'tracker-snapshot-v1'), null)), (s) => (s.d.database.mute = false))
  await stuck('the pictures', (s) => (s.d.caches.stuck = true), (s) => (s.d.caches.stuck = false))
  await stuck('pictures in a cache that never answers', (s) => (s.w.fault = (i, c) => (c.path === '/account/delete' && (s.d.caches.mute = true), null)), (s) => (s.d.caches.mute = false))
  await stuck('its database', (s) => (s.w.fault = (i, c) => (c.path === '/account/delete' && (s.d.database.shut = true), null)), (s) => (s.d.database.shut = false))
  await stuck('a database that never answers', (s) => (s.w.fault = (i, c) => (c.path === '/account/delete' && (s.d.database.mute = true), null)), (s) => (s.d.database.mute = false))
  for (const key of [`tracker-cache-v2-${A}`, `tracker-share-${A}`, `tracker-backend-session-${A}`, `tracker-backend-profile-${A}`]) await stuck(key.replace(A, '…'), (s) => (s.d.local.stuck = (k) => k === key), (s) => (s.d.local.stuck = null))
  await check('“Not now” opens the app, and the next launch tries again', async () => {
    const s = arm(setting(app))
    s.d.local.stuck = (k) => k === `tracker-cache-v2-${A}`
    const out = await person(s, { choose: (p, view) => (view.actions.some((x) => x.id === 'notnow') ? 'quit' : undefined) })
    same(out.problems, ['device'], 'what it said')
    const p = await open(s)
    same(p.phase, 'deleting', 'the next launch says it isn’t finished')
    p.app.deletion.putOffClearing()
    same([inUse(p), p.app.deletion.useClearingDid && s.a.server.gone], [B, true], 'the other account is in use meanwhile')
    p.die('closed')
    s.d.local.stuck = null
    const q = await open(s)
    same([q.phase, remains(s)], ['deleted', []], 'and then it is done')
    same(s.laws, [], 'a rule was broken')
  })

  await check('the flag gone from the device, or another account in the app, while a call is out: nothing more is sent', async () => {
    // Neither tells the runner: another tab, or the browser's own clearing, does it.
    const hands = { flag: (s) => s.d.local.map.delete(`tracker-deleting-${A}`), account: (s, p) => (p.app.auth.getOAuthClient().userDid = B) }
    for (const [name, hand] of Object.entries(hands)) {
      let reached = 0
      for (let n = 1; ; n += 4) {
        const s = arm(setting(app))
        const p = await open(s)
        await loaded(s, p)
        let calls = 0
        let at = null
        s.w.fault = (i) => {
          if (at != null || !runnerOf(p).isRunning() || ++calls !== n) return null
          at = i
          hand(s, p)
          return null
        }
        await confirm(s, p)
        await s.w.until(() => p.dead || at != null)
        await s.w.pass(HOUR)
        if (at == null) break
        // The server's call can't be called back, and it can be the one that is out.
        const later = s.w.calls.slice(at).filter((c) => c.method === 'POST')
        same(later.map((c) => c.xrpc || c.path), [], `${name}, at call ${n}`)
        reached += 1
      }
      ok(reached > 3, `${name}: only ${reached} calls were met`)
    }
  })

  await check('a second tab: reloads itself, says where it goes on, and asks once the first has gone', async () => {
    const s = arm(setting(app))
    s.a.limit = { limit: 5000, remaining: 100, every: HOUR, resetAt: HOUR }
    const one = await open(s)
    const two = await open(s)
    await loaded(s, one)
    await loaded(s, two)
    await confirm(s, one)
    ok(await s.w.until(() => two.dead), 'the second reloads')
    same(two.dead, 'reloaded', 'by itself')
    const again = await open(s, two.to, { tab: two.tab })
    same(again.phase, 'deleting', 'and it knows')
    await s.w.of(again, runnerOf(again).open())
    const view = viewOf(again)
    same([view.line, view.actions, view.stop, view.accounts], ['It’s going on in another tab.', [], false, true], 'what it says')
    one.die('killed')
    ok(await s.w.until(() => runnerOf(again).getState().step === 'question'), 'it asks once the lock is free')
    const count = s.a.count()
    await s.w.pass(2 * HOUR)
    same(s.a.count(), count, 'and begins nothing')
    again.die('closed')
    s.a.limit = null
    ended(s, await person(s))
  })
  await check('two tabs at once with no locks: every step is safe twice', async () => {
    const s = arm(setting(app, { locks: false }))
    const one = await open(s)
    await loaded(s, one)
    await confirm(s, one)
    const two = await open(s)
    same(two.phase, 'deleting', 'the second tab')
    two.pressed += 1
    runnerOf(two).start()
    await s.w.until(() => one.dead && two.dead)
    const out = await person(s)
    ended(s, out)
  })

  await check('what was waiting to be sent: kept, closed, all the while, and gone with the rest', async () => {
    const s = arm(setting(app))
    const p = await open(s)
    await loaded(s, p)
    s.d.database.rows.set(op(A, 'late').key, op(A, 'late'))
    let during = null
    s.w.fault = (i, call) => {
      if (call.path === '/account/delete') during = [...s.d.database.rows.values()].filter((o) => o.did === A).length
      return null
    }
    await confirm(s, p)
    await s.w.until(() => p.dead)
    same([during, s.a.repo.get(at('entry'))?.has('late') || false], [1, false], 'kept, and not sent')
    const out = await person(s)
    ended(s, out)
  })
  await check('a page of someone else’s in the place of an answer is never counted as deleting', async () => {
    const s = arm(setting(app))
    s.w.fault = (i, call) => (call.xrpc?.endsWith('applyWrites') ? 'portal' : null)
    const p = await open(s)
    await confirm(s, p)
    await s.w.until(() => batches(s).length)
    await s.w.pass(1000)
    runnerOf(p).stop()
    await s.w.until(() => p.dead)
    same([(await open(s, p.to, { tab: p.tab })).said, s.a.count()], ['Stopped. No records were deleted.', 11], 'what it says')
  })
  await check('confirmed in the middle of a drain: what is out arrives, and nothing after it', async () => {
    const s = arm(setting(app))
    const p = await open(s)
    await loaded(s, p)
    for (const k of 'abcdefgh') s.d.database.rows.set(op(A, k).key, op(A, k))
    let sent = 0
    s.w.fault = (i, call) => {
      if (call.xrpc?.endsWith('putRecord') && ++sent === 3) confirm(s, p)
      return null
    }
    p.app.store.flush()
    await s.w.until(() => p.dead)
    const out = await person(s)
    ended(s, out)
    ok(sent < 8, `all ${sent} were sent`)
  })
  await check('a change waiting to be tried again as it begins is never sent, by this tab or one that is asleep', async () => {
    for (const here of [true, false])
      for (let ms = 250; ms <= 12000; ms += 1250) {
        const s = arm(setting(app))
        const p = await open(s)
        const other = here ? p : await open(s)
        await loaded(s, p)
        if (!here) await loaded(s, other)
        let away = true
        s.w.fault = (i, call) => (away && call.xrpc?.endsWith('putRecord') ? 500 : null)
        other.app.store.createTracker('number', { title: 'New', inputMethod: 'toggle' }).catch(() => {})
        await s.w.pass(ms)
        ok([...s.d.database.rows.values()].some((o) => o.did === A), `${ms} ms: it waits`)
        away = false
        other.asleep = !here
        await confirm(s, p)
        await s.w.until(() => p.dead)
        await s.w.pass(HOUR)
        const late = s.w.calls.filter((c) => c.xrpc?.endsWith('putRecord') && c.sent > s.flagAt)
        same([late.length, s.laws, remains(s)], [0, [], []], `${ms} ms, ${here ? 'this tab' : 'another'}`)
      }
  })
  await check('an answer lost after they had left the rest never reads as all gone', async () => {
    const s = arm(setting(app))
    s.a.away = 'RepoSuspended'
    let n = 0
    s.w.fault = (i, call) => (call.path === '/account/delete' && !n++ ? 'lost' : null)
    const out = await person(s, { patience: 0 })
    ended(s, out, { all: false })
    same(out.note.left.records, 'barred', 'what is left')
  })
  await check('support: what the answer said, else what was known before it', async () => {
    const billing = [{ provider: 'stripe', renews: true, until: null }, { provider: 'apple', renews: true, until: null }]
    for (const lose of [false, true]) {
      const s = arm(setting(app))
      s.a.server.billing = billing
      s.billing = billing
      let n = 0
      s.w.fault = (i, call) => (lose && call.path === '/account/delete' && !n++ ? 'lost' : null)
      const out = await person(s)
      ended(s, out)
      same([out.note.stripe, out.note.billing.map((b) => b.provider)], [lose ? 'pending' : 'cancelled', ['stripe', 'apple']], lose ? 'its answer lost' : 'answered')
    }
  })
}

/* ==========================================================================
   Presses: twice, at once, in the wrong order, and gone in the middle
   ========================================================================== */

async function presses(app) {
  const rows = (s, did) => [...s.d.database.rows.values()].filter((o) => o.did === did)
  const cleared = (s, did) => [...s.d.local.map.keys()].filter((k) => k.includes(did)).concat(rows(s, did).map((o) => o.key))
  const batches = (s) => s.w.calls.filter((c) => c.xrpc === 'com.atproto.repo.applyWrites')
  const asks = (s, p, props = {}) => {
    const h = p.app.renderHook(() => p.app.asks.useBeginDeletion({ did: A, client: p.app.auth.getOAuthClient(), billing: [], ...props }))
    h.render()
    return h
  }
  const nothing = (s, what) => same([s.a.count(), s.a.server.gone, s.d.local.map.has(`tracker-deleting-${A}`)], [11, false, false], what)
  const opened = async () => {
    const s = arm(setting(app))
    const p = await open(s)
    await loaded(s, p)
    p.pressed += 1
    return [s, p]
  }

  await check('a double press on “Delete my data” never confirms it', async () => {
    for (const apart of [0, 60, 250, 500]) {
      const [s, p] = await opened()
      const h = asks(s, p)
      h.result.ask()
      await s.w.pass(apart)
      same(await s.w.of(p, h.result.confirm()), null, `${apart} ms apart`)
      await s.w.pass(HOUR)
      same([h.result.asking, h.result.busy, h.result.problem], [true, false, null], 'the question stands')
      nothing(s, 'nothing has begun')
    }
    // A slow page hears a press long after it was made: the sheet goes by when it was made.
    ok(/data-final=""[^>]*onClick=\{begin\}/.test(read('src/screens/settings/DeleteAccount.jsx')), '“Delete it all” is data-final')
  })
  await check('“Delete it all” twice: it begins once', async () => {
    const [s, p] = await opened()
    p.confirming = true
    const h = asks(s, p)
    h.result.ask()
    await s.w.pass(1000)
    const said = [h.result.confirm(), h.result.confirm()]
    same([h.result.busy, h.result.close() ?? h.result.asking], [true, true], 'it can’t be closed while it asks')
    same([await s.w.of(p, said[1]), await s.w.of(p, said[0])], [null, 'begun'], 'the answers')
    p.confirming = false
    await s.w.until(() => p.dead)
    ended(s, await person(s))
  })
  await check('Back while it asks our server: nothing begins, whenever it answers', async () => {
    for (const when of [0, 5000]) {
      const [s, p] = await opened()
      const h = asks(s, p)
      h.result.ask()
      await s.w.pass(1000)
      let answer = null
      s.w.fault = (i, call) => (call.path === '/oauth/session' ? (when ? 'hang' : ((answer = true), null)) : null)
      const said = h.result.confirm()
      h.unmount()
      if (when) s.w.pass(when)
      same(await s.w.of(p, said), 'left', 'what came of it')
      ok(when || answer, 'our server had answered')
      await s.w.pass(HOUR)
      nothing(s, 'nothing has begun')
      ok(p.app.deletion.mayWrite(A), 'and the app goes on')
    }
  })
  await check('another account in the app by the time our server answers: nothing begins', async () => {
    const [s, p] = await opened()
    const c = p.app.auth.getOAuthClient()
    const askSession = c.askSession.bind(c)
    c.askSession = async () => {
      const answer = await askSession()
      c.userDid = B
      return answer
    }
    same(await s.w.of(p, p.app.service.beginDeletion({ did: A, client: c, billing: [], still: () => true })), 'server', 'what it says')
    nothing(s, 'and nothing went')
  })
  await check('offline, and a server that doesn’t answer: it says so, and closing forgets it', async () => {
    const [s, p] = await opened()
    const h = asks(s, p, { offline: true })
    h.result.ask()
    await s.w.pass(1000)
    await s.w.of(p, h.result.confirm())
    same(h.result.problem, 'offline', 'offline')
    h.unmount()
    const g = asks(s, p)
    g.result.ask()
    await s.w.pass(1000)
    s.w.fault = (i, call) => (call.path === '/oauth/session' ? 500 : null)
    await s.w.of(p, g.result.confirm())
    same([g.result.problem, g.result.busy], ['server', false], 'our server')
    g.result.close()
    same([g.result.asking, g.result.problem], [false, null], 'closed')
    nothing(s, 'nothing has begun')
  })
  await check('“Stop deleting?” goes with its button, and doesn’t come back by itself', async () => {
    const [, p] = await opened()
    let can = true
    const h = p.app.renderHook(() => p.app.asks.useStopQuestion(can))
    h.render()
    const look = (now) => ((can = now), h.render(), h.result[0])
    h.result[1](true)
    same([h.result[0], look(false), look(true)], [true, false, false], 'asked, its button gone, and back')
  })

  await check('Stop, offline before our server has been asked: it stops', async () => {
    const [s, p] = await opened()
    s.w.fault = (i, call) => (call.path === '/account/delete' ? (s.d.setOnline(false), 'drop') : null)
    await confirm(s, p)
    const r = runnerOf(p)
    ok(await s.w.until(() => r.getState().wait === 'offline'), 'it waits for the network')
    same([r.getState().step, viewOf(p).stop], ['server', true], 'with a Stop')
    r.stop()
    await s.w.pass(3000)
    same([p.dead, s.d.local.map.has(`tracker-deleting-${A}`), s.a.server.gone], ['left', false, false], 'and it stops')
    same(s.laws, [], 'a rule was broken')
  })
  await check('Stop, while our server is at its part: there is none, and pressing it changes nothing', async () => {
    const [s, p] = await opened()
    let r = null
    const shown = []
    s.w.fault = (i, call) => {
      if (call.path === '/account/delete') {
        shown.push(viewOf(p).stop)
        r.stop()
      }
      return null
    }
    await confirm(s, p)
    r = runnerOf(p)
    await s.w.until(() => p.dead)
    same(shown, [false], 'no button')
    ended(s, await person(s))
  })
  await check('off to a sign-in that comes to nothing: it asks, and says nothing is going on', async () => {
    const [s, p] = await opened()
    let left = false
    s.w.fault = (i, call) => {
      if (batches(s).length === 2 && !left) {
        left = true
        p.app.service.pauseDeletion()
      }
      return null
    }
    await confirm(s, p)
    ok(await s.w.until(() => left && !runnerOf(p).isRunning()), 'it stops at the next request')
    await s.w.pass(2 * HOUR)
    const view = viewOf(p)
    same([view.title, view.actions.map((a) => a.id), view.stop, view.accounts], ['Go on deleting?', ['go'], true, true], 'what the page says')
    s.w.fault = null
    p.pressed += 1
    runnerOf(p).start()
    ok(await s.w.until(() => p.dead), 'and goes on from there')
    ended(s, await person(s))
  })
  await check('the question isn’t drawn again on the way from a press to the first request', async () => {
    const [s, p] = await opened()
    const r = p.app.service.deletionOf(A, p.app.auth.getOAuthClient())
    const drawn = []
    r.subscribe(() => drawn.push(p.app.model.deletingView(r.getState()).title))
    await confirm(s, p)
    drawn.push(viewOf(p).title)
    await s.w.until(() => p.dead)
    ok(!drawn.includes('Go on deleting?'), `it said ${drawn[0]}`)
    ended(s, await person(s))
  })

  /* Forget, as the Accounts sheet asks */
  const forgetting = async (more = () => {}) => {
    const s = setting(app)
    s.w.rule = null
    s.d.local.map.delete(`tracker-backend-session-${B}`)
    more(s)
    const p = await open(s)
    const said = []
    const h = p.app.renderHook(() => p.app.useForget((words) => said.push(words)))
    h.render()
    return { s, p, said, h, forget: () => h.result(p.app.auth.getOAuthClient().accounts().find((x) => x.did === B) || { did: B, handle: 'b.test' }) }
  }
  await check('Forget pressed twice at once: changes never sent are still there, and said', async () => {
    for (const apart of [0, 150, 450]) {
      const { s, p, said, forget } = await forgetting()
      const one = forget()
      await s.w.pass(apart)
      same([await s.w.of(p, forget()), await s.w.of(p, one)], [false, false], `${apart} ms apart`)
      same([rows(s, B).length, s.d.local.map.has(`tracker-share-${B}`)], [1, true], 'nothing is lost')
      ok(said.length && said.every((x) => x === '@b.test has 1 change that was never sent. Forget it again to lose it.'), `it said ${show(said)}`)
      await s.w.pass(2000)
      same([await s.w.of(p, forget()), rows(s, B).length, said.at(-1)], [true, 0, null], 'read, and pressed again')
    }
  })
  await check('and with nothing to lose: once, and no word about the device', async () => {
    const { s, p, said, forget } = await forgetting((x) => x.d.database.rows.clear())
    const both = [forget(), forget()]
    same([await s.w.of(p, both[0]), await s.w.of(p, both[1]), said], [true, false, [null]], 'the answers')
    same(cleared(s, B), [], 'gone')
  })
  await check('a double press never forgets the account under the one it forgot', async () => {
    const C = 'did:plc:cccccccccccccccccccccccc'
    const { s, p, h } = await forgetting((x) => {
      x.d.database.rows.clear()
      x.d.local.map.set('tracker-accounts', JSON.stringify([{ did: A, handle: 'a.test', usedAt: 3 }, { did: B, handle: 'b.test', usedAt: 2 }, { did: C, handle: 'c.test', usedAt: 1 }]))
    })
    const press = (did) => s.w.of(p, h.result(p.app.auth.getOAuthClient().accounts().find((x) => x.did === did)))
    same(await press(B), true, 'the first')
    await s.w.pass(200)
    same([await press(C), p.app.auth.getOAuthClient().accounts().map((x) => x.did)], [false, [A, C]], 'the next, 200 ms later')
    await s.w.pass(2000)
    same(await press(C), true, 'and by a press of its own')
  })
  await check('an unsent report goes with the account that wrote it, and with no other', async () => {
    const drafts = { [`report-draft:account:${B}1`]: { by: A, details: 'mine' }, 'report-draft:entry:x': { by: B, details: 'theirs' }, 'report-draft:entry:y': { details: 'from before' } }
    const { s, p, forget } = await forgetting((x) => x.d.database.rows.clear())
    for (const [k, v] of Object.entries(drafts)) p.tab.map.set(k, JSON.stringify(v))
    same(await s.w.of(p, forget()), true, 'forgotten')
    same([...p.tab.map.keys()].filter((k) => k in drafts), [`report-draft:account:${B}1`, 'report-draft:entry:y'], 'the one in use keeps its own')
    p.tab.map.set('report-draft:entry:x', JSON.stringify({ by: B }))
    await confirm(s, p)
    await s.w.until(() => p.dead)
    same([...p.tab.map.keys()].filter((k) => k in drafts), ['report-draft:entry:x'], 'and its own go with it')
  })
}

if (isMainThread) await main()
