// The world check-account-deletion.mjs runs the app in: a network with our
// server and an account host behind it, and devices whose browsers have pages
// that open, close and are killed at any instruction. Nothing here is the
// app's: the app is the real client, stores, runner and gate, bundled once and
// run afresh for every page over that page's own globals.
//
//   const w = new World()                 the clock, the server, the host
//   const d = w.device({ online: true })  one browser: its storage and tabs
//   const p = d.open('/')                 a page: p.app is the bundle's exports
//   await w.until(() => p.dead)           runs time on until something is so
//
// Time is virtual: a timer fires when nothing else is left to do, so a wait
// of an hour costs nothing and a run comes out the same every time. The
// host's and the server's clocks are the world's; a device's own can be set
// wrong (`device.shift`).
//
// Two hooks make the loops:
//   w.fault = (n, call) => kind | null   what goes wrong with the nth request:
//       'drop' it never arrives; 'lost' it does, and the answer doesn't;
//       'hang' and 'mute' the same two with no end to the wait; 'broken' it
//       is acted on and answered with a page of HTML; 429, 500, 400, 403,
//       'html' and 'portal' an answer in the server's place; or a function
//       of the call that makes one
//   w.killAt = n                         the page that causes the nth effect
//                                        (a stored key, a database commit, a
//                                        request the server acted on) is gone
//                                        the moment it has
// and `w.rule(what)` is called on every effect, so a rule that must hold at
// all times is looked at at all times.
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { MINI_REACT } from './mini-react.mjs'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
export const BFF = 'https://bff.test'
export const APP = 'https://app.test'
/** Where an account's public records are read with no sign-in (src/services/ownRepo.js). */
export const PDS = 'https://pds.test'
export const NS = 'app.ethogram.'

/* ---- the bundle ---- */

/** The app's own code as a function of a page's globals. */
export async function bundleApp() {
  const esbuild = await import('esbuild').catch(() => null)
  if (!esbuild) return null
  const from = (p) => JSON.stringify(path.join(ROOT, p))
  const built = await esbuild.build({
    stdin: {
      contents: `
        export * as model from ${from('src/utils/accountDeletion.js')}
        export * as deletion from ${from('src/state/deletionStore.js')}
        import * as device from ${from('src/services/accountDeletionService.js')}
        import * as runner from ${from('src/services/accountDeletionRunner.js')}
        export const service = { ...device, ...runner }
        export * as store from ${from('src/state/trackerStore.js')}
        export { setCheckinDevice } from ${from('src/state/checkinDevice.js')}
        export * as spaces from ${from('src/state/spaceStore.js')}
        export * as outbox from ${from('src/state/outbox.js')}
        export * as toasts from ${from('src/state/toastStore.js')}
        export * as auth from ${from('src/hooks/useAuth.js')}
        export * as gate from ${from('src/app/gate.js')}
        export * as asks from ${from('src/hooks/useBeginDeletion.js')}
        export { useForget } from ${from('src/screens/accounts/useForget.js')}
        export { renderHook } from 'react'
        export { TRACKER_COLLECTIONS } from ${from('src/services/trackerService.js')}
        export { SPACE_COLLECTIONS, SPACE_TYPES } from ${from('src/constants/spaces.js')}
      `,
      resolveDir: ROOT,
      loader: 'js',
    },
    bundle: true,
    write: false,
    format: 'iife',
    globalName: '__app',
    platform: 'browser',
    logLevel: 'silent',
    jsx: 'automatic',
    loader: { '.css': 'empty' },
    define: { 'import.meta.env': '__env', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'page',
        setup(build) {
          build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'mini' }))
          build.onResolve({ filter: /^(react\/jsx-runtime|react-dom|react-router-dom)$/ }, (a) => ({ path: a.path, namespace: 'none' }))
          build.onLoad({ filter: /.*/, namespace: 'mini' }, () => ({ contents: MINI_REACT, loader: 'js' }))
          build.onLoad({ filter: /.*/, namespace: 'none' }, () => ({
            contents: `export const Link = null, useLocation = () => ({}), useNavigate = () => () => {}, jsx = () => null, jsxs = () => null, Fragment = null, flushSync = (f) => f()`,
            loader: 'js',
          }))
        },
      },
    ],
  })
  const names = ['window', 'document', 'navigator', 'location', 'history', 'localStorage', 'sessionStorage', 'indexedDB', 'caches', 'fetch', 'setTimeout', 'clearTimeout', 'setInterval', 'clearInterval', 'performance', 'Date', 'console', '__env']
  const run = new Function(...names, `${built.outputFiles[0].text}\nreturn __app`)
  return (globals) => run(...names.map((n) => globals[n]))
}

/* ---- the world ---- */

const tick = () => new Promise((r) => setImmediate(r))
const json = (status, body) => ({ status, body })
const refusal = (status, code, error = code, more = {}) => json(status, { success: false, error, code, ...more })

// What comes instead of an answer: the server never acted on it.
const INSTEAD = {
  429: refusal(429, 'RateLimitExceeded', 'Too many', { retryAfter: 120 }),
  500: refusal(500, 'InternalServerError'),
  400: refusal(400, 'InvalidRequest'),
  403: refusal(403, 'SCOPE_MISSING', 'No', { base: false }),
  html: { status: 502, html: true },
  portal: { status: 200, html: true },
}

export class World {
  constructor({ app, start = '2026-10-18T14:00:00Z' }) {
    this.app = app
    this.start = Date.parse(start)
    this.now = 0
    this.timers = []
    this.seq = 0
    this.sessions = new Map() // token → { did, state: 'live' | 'ended' | 'deleted' | 'reauth' }
    this.accounts = new Map() // did → Account
    this.calls = []
    this.mostCalls = 20000 // more than that is a run that never ends
    this.effects = 0
    this.fault = null
    this.slow = null // (call) → how much longer its answer takes, in ms
    this.killAt = 0
    this.rule = null
    this.tokens = 0
    this.serverErrors = []
  }

  account(did, handle) {
    const a = new Account(did, handle, this)
    this.accounts.set(did, a)
    return a
  }
  signIn(did) {
    const token = `T${++this.tokens}-${did}`
    this.sessions.set(token, { did, state: 'live' })
    return token
  }
  device(opts) {
    return new Device(this, opts)
  }

  /* time */
  after(ms, fn, page = null) {
    const t = { at: this.now + Math.max(0, Number(ms) || 0), seq: ++this.seq, fn, page }
    let i = this.timers.length
    while (i > 0 && this.timers[i - 1].at > t.at) i -= 1
    this.timers.splice(i, 0, t)
    return t
  }
  cancel(t) {
    const i = this.timers.indexOf(t)
    if (i >= 0) this.timers.splice(i, 1)
  }
  /** Runs on until `done()` holds; false once nothing more would ever happen. */
  async until(done, { steps = 200000 } = {}) {
    for (let i = 0; i < steps; i++) {
      await tick()
      if (done()) return true
      if (this.calls.length > this.mostCalls) break
      let t
      do t = this.timers.shift()
      while (t && t.page?.dead)
      if (!t) return false
      this.now = Math.max(this.now, t.at)
      t.fn()
    }
    throw new Error(`It never ends: ${this.calls.length} calls, the last ${this.calls.at(-1)?.xrpc || this.calls.at(-1)?.path}`)
  }
  /** Waits for a promise of `page`'s, or for the page to go. */
  async of(page, promise) {
    let out = null
    Promise.resolve(promise).then(
      (value) => (out = { value }),
      (error) => (out = { error }),
    )
    const ended = await this.until(() => out || page.dead)
    if (out?.error) throw out.error
    if (!ended) throw new Error('It waits for something that never comes')
    return out?.value
  }
  async pass(ms) {
    const end = this.now + ms
    this.after(ms, () => {})
    await this.until(() => this.now >= end)
  }

  /** Something outside the page's memory has changed. */
  effect(page, what) {
    this.effects += 1
    this.rule?.(what, page)
    if (this.killAt && this.effects === this.killAt) page.die('killed')
  }

  /* the network */
  fetch(page, url, init = {}) {
    return new Promise((resolve, reject) => {
      const gone = () => page.dead
      const sent = this.now
      init.signal?.addEventListener('abort', () => !gone() && reject(Object.assign(new Error('Aborted'), { name: 'AbortError' })))
      if (init.signal?.aborted) return reject(Object.assign(new Error('Aborted'), { name: 'AbortError' }))
      this.after(4, () => {
        if (gone()) return
        const u = new URL(url)
        const call = {
          url: u,
          path: u.pathname,
          method: init.method || 'GET',
          xrpc: init.headers?.['X-XRPC-Method'] || null,
          token: String(init.headers?.Authorization || '').replace(/^Bearer /, ''),
          body: init.body ? JSON.parse(init.body) : null,
          params: Object.fromEntries(u.searchParams),
          device: page.device,
          sent,
          at: this.now,
        }
        const lost = () => this.after(4, () => !gone() && reject(new TypeError('Failed to fetch')), page)
        if (!page.device.online) return lost()
        const n = this.calls.push(call)
        const kind = this.fault?.(n, call) || null
        call.fault = kind
        if (kind === 'hang') return
        if (kind === 'drop') return lost()
        const before = typeof kind === 'function' ? kind(call) : INSTEAD[kind]
        const answer = before || this.serve(call)
        call.status = answer.status
        if (!before && answer.changed) this.effect(page, { ...call, request: true })
        if (kind === 'lost') return lost()
        if (kind === 'mute') return // applied, and never answered
        const out = kind === 'broken' ? { status: 500, html: true } : answer
        this.after(4 + (this.slow?.(call) || 0), () => {
          if (gone()) return
          resolve({
            ok: out.status >= 200 && out.status < 300,
            status: out.status,
            headers: { get: () => null },
            json: async () => {
              if (out.html) throw new SyntaxError('Unexpected token <')
              return structuredClone(out.body)
            },
            text: async () => (out.html ? '<html>' : JSON.stringify(out.body)),
          })
        }, page)
      }, page)
    })
  }

  serve(call) {
    if (call.url.origin === PDS) return this.straight(call)
    if (call.url.origin !== BFF) return json(404, { error: 'Not here' })
    const session = this.sessions.get(call.token)
    const route = `${call.method} ${call.path}`
    if (route === 'GET /oauth/session') {
      if (session?.state === 'deleted') return refusal(401, 'DATA_DELETED', 'Deleted', { authenticated: false })
      if (!session || session.state === 'ended') return refusal(401, 'FRONTEND_SESSION_INVALID', 'Ended', { authenticated: false })
      const a = this.accounts.get(session.did)
      return json(200, {
        success: true,
        authenticated: true,
        user: { did: a.did, handle: a.handle },
        capabilities: { spaces: a.backendSpaces, accountDeletion: a.serverCan, ...(a.terms == null ? {} : { terms: true }) },
        ...(a.terms == null ? {} : { terms: { accepted: a.terms } }),
        grants: { collections: [], missingAppCollections: a.missing },
        ...(a.issuer ? { issuer: a.issuer } : {}),
        ...(a.pds && session.state !== 'reauth' ? { pds: a.pds } : {}),
        ...(session.state === 'reauth' ? { oauthSessionMissing: true } : {}),
      })
    }
    if (route === 'POST /oauth/logout') {
      if (session?.state === 'live') session.state = 'ended'
      return { ...json(200, { success: true }), changed: true }
    }
    if (route === 'POST /account/delete') return this.deleteAccount(call, session)
    if (!session || session.state === 'ended' || session.state === 'deleted') return refusal(401, 'FRONTEND_SESSION_INVALID', 'Ended', { authenticated: false })
    if (call.path === '/oauth/proxy') {
      if (session.state === 'reauth') return refusal(401, 'OAUTH_SESSION_MISSING')
      return this.accounts.get(session.did).xrpc(call, this)
    }
    if (call.path === '/spaces/read') return json(200, { success: true, data: { records: [], members: [], partial: false, failures: [] } })
    if (call.path === '/api/stripe/status') return json(200, { success: true, supporter: null, stripeConfigured: false, billing: this.accounts.get(session.did).server.billing })
    if (call.path.startsWith('/push/')) return { ...json(200, { success: true, configured: false }), changed: call.method === 'POST' }
    return json(404, { success: false, error: 'No such route' })
  }

  // The host itself, asked by the page: anyone may read a public repo.
  straight(call) {
    const name = call.path.replace('/xrpc/', '')
    const a = this.accounts.get(call.params.repo)
    if (call.token || call.method !== 'GET' || !/^com\.atproto\.repo\.(listRecords|getRecord)$/.test(name)) {
      this.serverErrors.push(`${call.method} ${name} sent straight to the host`)
      return json(401, { error: 'AuthMissing' })
    }
    if (!a) return json(400, { error: 'InvalidRequest', message: `Could not find repo: ${call.params.repo}` })
    const { status, body } = a.xrpc({ ...call, xrpc: name }, this)
    return json(status, body.success ? body.data : { error: body.code, message: body.error })
  }

  // §9.1, as the app sees it.
  deleteAccount(call, session) {
    if (!call.body?.did) return refusal(400, 'BAD_REQUEST')
    if (session?.state === 'deleted') return json(200, { success: true, again: true, recordsLeft: [], support: null })
    if (!session || session.state === 'ended') return refusal(401, 'FRONTEND_SESSION_INVALID', 'Ended', { authenticated: false })
    if (session.did !== call.body.did) return refusal(409, 'WRONG_ACCOUNT')
    const a = this.accounts.get(session.did)
    if (!call.body.recordsKept) {
      if (a.away) return refusal(409, 'HOST_REFUSES', 'Away', { reason: a.away === 'RepoDeactivated' ? 'deactivated' : 'barred' })
      const left = [...a.repo.keys()].filter((c) => a.repo.get(c).size && a.known.has(c))
      if (left.length || a.serverSees.length) return refusal(409, 'RECORDS_LEFT', 'Left', { collections: left.length ? left : a.serverSees })
    }
    a.server.gone = true
    a.server.kept = !!call.body.recordsKept
    for (const s of this.sessions.values()) if (s.did === a.did) s.state = 'deleted'
    const billing = a.server.billing
    return {
      ...json(200, { success: true, again: false, recordsLeft: [], support: { stripe: billing.some((b) => b.provider === 'stripe') ? 'cancelled' : null, billing } }),
      changed: true,
    }
  }
}

/* ---- an account: its host's copy, and what our server keeps ---- */

class Account {
  constructor(did, handle, world) {
    this.did = did
    this.handle = handle
    this.world = world
    this.issuer = 'https://host.test'
    this.pds = PDS // null for a server that doesn't say
    this.repo = new Map() // collection → Map(rkey → value)
    this.spaces = new Map() // uri → { authority, members: [], repos: Map(did → Map(collection/rkey → value)) }
    this.server = { gone: false, billing: [] }
    this.serverCan = true // capabilities.accountDeletion
    this.backendSpaces = true
    this.hostSpaces = true
    this.missing = [] // grants.missingAppCollections
    this.known = new Set() // our server's own list of collections (APP_COLLECTIONS)
    this.serverSees = [] // collections our server finds at a host this sign-in doesn't reach
    this.uncovered = new Set() // collections this sign-in may not write
    this.refuses = new Set() // `${collection}/${rkey}` the host won't delete
    this.refuseWith = 400 // and with what: 400, or 500 as if it had fallen over
    this.away = null // 'RepoDeactivated', …
    this.limit = null // { limit, remaining, every }: points, given back whole
    this.afterWrite = null // something else that writes to the account
  }
  put(collection, rkey, value = {}) {
    if (!this.repo.has(collection)) this.repo.set(collection, new Map())
    this.repo.get(collection).set(rkey, value)
    return this
  }
  fill(collection, n) {
    for (let i = 0; i < n; i++) this.put(collection, `k${String(i).padStart(6, '0')}`)
    return this
  }
  count(prefix = NS) {
    let n = 0
    for (const [c, rows] of this.repo) if (c.startsWith(prefix)) n += rows.size
    return n
  }
  space(uri, { members = [], records = [] } = {}) {
    const authority = uri.split('/')[1] // at:space/<authority>/<type>/<skey>
    const s = { uri, authority, members, repos: new Map() }
    for (const [did, collection, rkey] of records) {
      if (!s.repos.has(did)) s.repos.set(did, new Map())
      s.repos.get(did).set(`${collection}/${rkey}`, {})
    }
    this.spaces.set(uri, s)
    return s
  }

  /** Another of their devices deletes the lot, server and all. */
  deleteElsewhere() {
    for (const c of [...this.repo.keys()]) if (c.startsWith(NS)) this.repo.delete(c)
    this.spaces.clear()
    for (const a of this.world.accounts.values()) for (const s of a.spaces.values()) s.repos.delete(this.did)
    this.server.gone = true
    for (const s of this.world.sessions.values()) if (s.did === this.did) s.state = 'deleted'
  }

  spend(points) {
    const l = this.limit
    if (!l) return null
    if (this.world.now >= (l.resetAt ?? 0)) {
      l.remaining = l.limit
      l.resetAt = this.world.now + l.every
    }
    if (l.remaining < points) return refusal(429, 'RateLimitExceeded', 'Too many', { retryAfter: Math.ceil((l.resetAt - this.world.now) / 1000) })
    l.remaining -= points
    return null
  }
  limitNow() {
    const l = this.limit
    return l ? { limit: { limit: l.limit, remaining: l.remaining, resetIn: Math.ceil((l.resetAt - this.world.now) / 1000) } } : {}
  }

  xrpc(call, world) {
    const name = call.xrpc
    const p = call.method === 'GET' ? call.params : call.body
    const yes = (data, changed = false) => ({ ...json(200, { success: true, data, ...(changed ? this.limitNow() : {}) }), changed })
    const page = (all, key) => {
      const from = Number(p.cursor) || 0
      const to = from + (Number(p.limit) || 50)
      return yes({ [key]: all.slice(from, to), ...(to < all.length ? { cursor: String(to) } : {}) })
    }
    const wrong = (why) => {
      world.serverErrors.push(`${name}: ${why}`)
      return refusal(400, 'InvalidRequest', why)
    }
    if (name.startsWith('com.atproto.repo.')) {
      if (p.repo !== this.did) return wrong(`another account’s repo, ${p.repo}`)
      if (name.endsWith('describeRepo')) return this.away ? refusal(400, this.away) : yes({ did: this.did, collections: [...this.repo.keys()].filter((c) => this.repo.get(c).size) })
      if (name.endsWith('listRecords')) {
        if (this.away) return refusal(400, this.away)
        const rows = [...(this.repo.get(p.collection) || new Map()).keys()].sort().reverse()
        return page(rows.map((rkey) => ({ uri: `at://${this.did}/${p.collection}/${rkey}`, cid: 'c', value: this.repo.get(p.collection).get(rkey) })), 'records')
      }
      if (name.endsWith('getRecord')) {
        const value = this.repo.get(p.collection)?.get(p.rkey)
        return value ? yes({ uri: `at://${this.did}/${p.collection}/${p.rkey}`, cid: 'c', value }) : refusal(400, 'RecordNotFound')
      }
      const one = name.endsWith('deleteRecord') ? [{ $type: 'com.atproto.repo.applyWrites#delete', collection: p.collection, rkey: p.rkey }] : null
      const writes = one || (name.endsWith('applyWrites') ? p.writes : null)
      if (name.endsWith('putRecord')) {
        if (this.uncovered.has(p.collection)) return refusal(403, 'SCOPE_MISSING', 'No', { collection: p.collection, base: false })
        this.put(p.collection, p.rkey, p.record)
        return yes({ uri: `at://${this.did}/${p.collection}/${p.rkey}`, cid: 'c' }, true)
      }
      if (!writes) return wrong('a call no one makes')
      if (writes.length > 200) return wrong('more than 200 writes')
      if (this.away) return refusal(400, this.away)
      for (const x of writes) {
        if (this.uncovered.has(x.collection)) return refusal(403, 'SCOPE_MISSING', 'No', { collection: x.collection, base: false })
        if (this.missing.includes(x.collection)) return refusal(403, 'SCOPE_MISSING', 'No', { collection: x.collection, base: true })
      }
      const over = this.spend(writes.length)
      if (over) return over
      if (writes.some((x) => this.refuses.has(`${x.collection}/${x.rkey}`))) return refusal(this.refuseWith, 'InvalidRequest', 'Refused')
      // A batch naming a record that is gone fails whole; a single delete doesn't mind.
      if (!one && writes.some((x) => !this.repo.get(x.collection)?.has(x.rkey))) return refusal(500, 'InternalServerError')
      call.deletes = writes.map((x) => `${x.collection}/${x.rkey}`)
      for (const x of writes) this.repo.get(x.collection)?.delete(x.rkey)
      this.afterWrite?.(this)
      return yes({}, true)
    }
    if (name.startsWith('com.atproto.space.') || name.startsWith('com.atproto.memberspace.')) {
      if (!this.hostSpaces) return refusal(501, 'MethodNotImplemented')
      const mine = [...world.accounts.values()].flatMap((a) => [...a.spaces.values()]).filter((s) => s.authority === this.did || s.members.includes(this.did))
      if (name.endsWith('listSpaces')) return page(mine.filter((s) => (!p.spaceType || s.uri.split('/')[2] === p.spaceType) && (!p.spaceDid || s.authority === p.spaceDid)).map((s) => ({ space: s.uri })), 'spaces')
      const s = mine.find((x) => x.uri === p.space)
      if (!s) return refusal(400, 'SpaceNotFound')
      if (name.endsWith('listMembers')) return page([s.authority, ...s.members].map((did) => ({ did, read: true, write: true })), 'members')
      if (name.endsWith('deleteSpace')) {
        if (s.authority !== this.did) return wrong('another account’s space')
        call.space = s.uri
        for (const a of world.accounts.values()) a.spaces.delete(s.uri)
        return yes({}, true)
      }
      if (p.repo !== this.did) return wrong(`another account’s records in a space, ${p.repo}`)
      const rows = s.repos.get(this.did) || new Map()
      if (name.endsWith('listRecords')) {
        // One collection, or with none named everything in the space.
        const all = [...rows.keys()].sort().map((k) => k.split('/'))
        return page(
          all.filter(([collection]) => !p.collection || collection === p.collection).map(([collection, rkey]) => ({ rkey, collection, cid: 'c', value: {} })),
          'records',
        )
      }
      if (name.endsWith('deleteRecord')) {
        call.deletes = [`${p.space}|${p.collection}/${p.rkey}`]
        rows.delete(`${p.collection}/${p.rkey}`)
        return yes({}, true)
      }
      return wrong('a call no one makes')
    }
    return refusal(501, 'MethodNotImplemented')
  }
}

/* ---- a browser ---- */

export class FakeStorage {
  constructor() {
    this.map = new Map()
    this.stuck = null // (key) => true: it throws instead of letting go of it
    this.full = null // (key) => true: it throws instead of keeping it
    this.lag = 0 // how long, in ms, the other pages go on seeing what one of them has changed as it was
  }
  /** What one page sees of it. */
  for(page, name) {
    const { map } = this
    const storage = this
    const before = new Map() // key → what this page still sees there
    if (name === 'local') page.before = before
    const change = (key, fn) => {
      if (page.dead) return
      if (storage.lag && name === 'local')
        for (const p of page.device.pages)
          if (p !== page && !p.dead && p.before && !p.before.has(key)) {
            p.before.set(key, map.get(key) ?? null)
            page.device.world.after(storage.lag, () => p.before.delete(key), p)
          }
      before.delete(key)
      fn()
      page.device.world.effect(page, { storage: name, key, value: map.get(key) ?? null })
      if (name === 'local') page.device.tell(page, key)
    }
    return {
      get length() {
        return map.size
      },
      key: (i) => [...map.keys()][i] ?? null,
      getItem: (k) => before.get(k) ?? (before.has(k) || !map.has(k) ? null : map.get(k)),
      setItem: (k, v) => {
        if (storage.full?.(k)) throw Object.assign(new Error('QuotaExceededError'), { name: 'QuotaExceededError' })
        change(k, () => map.set(k, String(v)))
      },
      removeItem: (k) => {
        if (storage.stuck?.(k)) throw new Error('It won’t')
        if (map.has(k)) change(k, () => map.delete(k))
      },
    }
  }
}

globalThis.IDBKeyRange = { bound: (from, to) => ({ has: (k) => k >= from && k <= to }) }

// The copy of the account (src/state/deviceCopy.js); any other name is the outbox.
const COPY = 'tracker-snapshot-v1'
/** The two databases, each one object store by `key`; a transaction commits whole or not at all. */
class FakeDatabase {
  constructor() {
    this.rows = new Map() // the outbox
    this.copy = new Map()
    // Each true, or the name of the one database it is so for:
    this.shut = false // no transaction opens
    this.stuck = false // a transaction that deletes fails
    this.mute = false // a transaction never answers
  }
  /** What is kept of `did`, in either. */
  of(did) {
    return [...this.rows.values()].filter((o) => o.did === did).concat([...this.copy.values()].filter((r) => r.key.startsWith(`${did}|`)))
  }
  for(page) {
    const db = this
    const { world } = page.device
    const later = (fn) => world.after(1, fn, page)
    return {
      open(name) {
        const req = {}
        later(() => {
          req.result = connection(name)
          req.onsuccess?.()
        })
        return req
      },
    }
    function connection(name) {
      const at = name === COPY ? 'copy' : 'rows'
      const is = (how) => db[how] === true || db[how] === name
      return {
        objectStoreNames: { contains: () => true },
        createObjectStore() {},
        transaction() {
          if (is('shut')) throw Object.assign(new Error('Lost'), { name: 'InvalidStateError' })
          const tx = { error: null }
          const work = []
          const queue = (fn) => {
            const req = {}
            work.push(() => {
              req.result = fn()
              req.onsuccess?.()
            })
            return req
          }
          let next
          let wrote = null
          const keys = (k) => (k?.has ? [...next.keys()].filter((x) => k.has(x)) : [k])
          tx.objectStore = () => ({
            put: (v) => queue(() => ((wrote ||= []).push(`put ${v.key}`), next.set(v.key, structuredClone(v)))),
            delete: (k) => queue(() => void keys(k).forEach((x) => ((wrote ||= []).push(`delete ${x}`), next.delete(x)))),
            get: (k) => queue(() => structuredClone(next.get(k))),
            getAll: (range) => queue(() => (range ? keys(range) : [...next.keys()]).map((k) => structuredClone(next.get(k)))),
            count: (range) => queue(() => keys(range).length),
          })
          if (!is('mute'))
            later(() => {
              next = new Map(db[at])
              for (let i = 0; i < work.length; i++) work[i]()
              if (is('stuck') && wrote?.some((x) => x.startsWith('delete'))) {
                tx.error = new Error('It won’t')
                return tx.onerror?.()
              }
              if (wrote) {
                db[at] = next
                world.effect(page, { database: wrote })
              }
              if (!page.dead) tx.oncomplete?.()
            })
          return tx
        },
      }
    }
  }
}

/** Cache Storage, by the cache's name: what the worker keeps here for every account (public/sw-pictures.js). */
class FakeCaches {
  constructor() {
    this.kept = new Map()
    this.stuck = false // one that is there won't go
    this.mute = false // nothing answers
  }
  for(page) {
    const { world } = page.device
    const answer = (fn) =>
      new Promise((resolve, reject) => {
        if (this.mute) return
        world.after(1, () => {
          try {
            resolve(fn())
          } catch (e) {
            reject(e)
          }
        }, page) // prettier-ignore
      })
    return {
      has: (name) => answer(() => this.kept.has(name)),
      open: (name) => answer(() => (this.kept.has(name) || this.kept.set(name, []), { keys: () => answer(() => [...(this.kept.get(name) || [])]), delete: async () => false })),
      delete: (name) =>
        answer(() => {
          if (!this.kept.has(name)) return false
          if (this.stuck) throw new Error('It won’t')
          this.kept.delete(name)
          world.effect(page, { cache: name })
          return true
        }),
    }
  }
}

class Device {
  constructor(world, { online = true, storage = true, locks = true } = {}) {
    this.world = world
    this.online = online
    this.local = new FakeStorage()
    this.database = new FakeDatabase()
    this.caches = new FakeCaches()
    this.pages = []
    this.shift = 0 // how far this device's clock is out, in ms
    this.hasLocks = locks
    this.held = new Map() // lock → page
    this.queue = [] // { name, page, take }
    this.noStorage = !storage
  }
  open(address = '/', { tab = new FakeStorage() } = {}) {
    const p = new Page(this, address, tab)
    this.pages.push(p)
    return p
  }
  tell(from, key) {
    for (const p of this.pages) if (p !== from && !p.dead && !p.asleep) this.world.after(this.local.lag + 1, () => p.fire('storage', { key }), p)
  }
  setOnline(on) {
    this.online = on
    for (const p of this.pages) if (!p.dead) p.fire(on ? 'online' : 'offline', {})
  }
  // navigator.locks
  lock(page, name, opts, fn) {
    if (typeof opts === 'function') [fn, opts] = [opts, {}]
    return new Promise((resolve, reject) => {
      const take = () => {
        this.held.set(name, page)
        Promise.resolve(fn({ name })).then(
          (v) => (this.release(name, page), resolve(v)),
          (e) => (this.release(name, page), reject(e)),
        )
      }
      this.world.after(1, () => {
        const other = this.held.get(name)
        if (!other || other.dead) return take()
        if (opts.ifAvailable) return Promise.resolve(fn(null)).then(resolve, reject)
        this.queue.push({ name, page, take })
      }, page)
    })
  }
  release(name, page) {
    if (this.held.get(name) !== page) return
    this.held.delete(name)
    const i = this.queue.findIndex((q) => q.name === name && !q.page.dead)
    if (i >= 0) this.world.after(1, this.queue.splice(i, 1)[0].take)
  }
  freed(page) {
    for (const [name, by] of [...this.held]) if (by === page) this.release(name, page)
  }
}

const UNLOAD_MS = 60

class Page {
  constructor(device, address, tab) {
    const { world } = device
    this.device = device
    this.tab = tab
    this.dead = null // why it is gone: 'killed' | 'left' | 'reloaded' | 'away' | 'closed'
    this.leaving = null // the same, while it is still on its way out
    this.to = null // the address it left for
    this.errors = []
    this.pressed = 0
    const page = this
    const listeners = { window: {}, document: {} }
    const target = (of) => ({
      addEventListener: (type, fn) => void (listeners[of][type] ||= new Set()).add(fn),
      removeEventListener: (type, fn) => void listeners[of][type]?.delete(fn),
    })
    this.fire = (type, e) => {
      for (const of of ['window', 'document']) for (const fn of [...(listeners[of][type] || [])]) if (!page.dead) fn(e)
    }
    const url = new URL(address, APP)
    // A page that leaves goes on running until the next one takes its place.
    const go = (why, to) => {
      if (page.dead || page.leaving) return
      page.leaving = why
      const there = new URL(to, url).toString()
      world.after(UNLOAD_MS, () => page.die(why, there), page)
    }
    const location = {
      get href() {
        return url.toString()
      },
      set href(to) {
        go('away', to)
      },
      get origin() {
        return url.origin
      },
      get pathname() {
        return url.pathname
      },
      get search() {
        return url.search
      },
      get hash() {
        return url.hash
      },
      hostname: url.hostname,
      replace: (to) => go('left', to),
      assign: (to) => go('left', to),
      reload: () => go('reloaded', url.toString()),
    }
    const history = {
      replaceState: (_s, _t, to) => {
        const u = new URL(to, url)
        url.pathname = u.pathname
        url.search = u.search
        url.hash = u.hash
      },
    }
    const local = device.noStorage
      ? new Proxy({}, { get: () => { throw new Error('Storage is off') } }) // prettier-ignore
      : device.local.for(this, 'local')
    const session = tab.for(this, 'session')
    const navigator = {
      get onLine() {
        return device.online
      },
      userAgent: 'check',
      // This browser's own push subscription, where a check gives it one.
      ...(device.subscribed == null ? {} : { serviceWorker: { getRegistration: async () => ({ pushManager: { getSubscription: async () => (device.subscribed ? { unsubscribe: async () => (device.subscribed = false) } : null) } }), addEventListener() {} } }),
      ...(device.hasLocks ? { locks: { request: (name, opts, fn) => device.lock(page, name, opts, fn) } } : {}),
    }
    class PageDate extends Date {
      constructor(...a) {
        if (a.length) super(...a)
        else super(PageDate.now())
      }
      static now() {
        return world.start + world.now + device.shift
      }
    }
    const setTimeout = (fn, ms) => world.after(ms, fn, page)
    const clearTimeout = (t) => t && world.cancel(t)
    const every = (fn, ms) => {
      const box = {}
      const again = () => {
        box.t = world.after(ms, () => (fn(), again()), page)
      }
      again()
      return box
    }
    const document = { visibilityState: 'visible', ...target('document'), documentElement: { setAttribute() {}, getAttribute: () => null, style: {} }, querySelector: () => null }
    const window = { ...target('window'), location, history, navigator, localStorage: null, matchMedia: () => ({ matches: false, addEventListener() {}, removeEventListener() {} }) }
    this.document = document
    this.app = world.app({
      window,
      document,
      navigator,
      location,
      history,
      localStorage: local,
      sessionStorage: session,
      indexedDB: device.database.for(this),
      caches: device.caches.for(this),
      fetch: (to, init) => world.fetch(page, to, init),
      setTimeout,
      clearTimeout,
      setInterval: every,
      clearInterval: (box) => clearTimeout(box?.t),
      performance: { now: () => world.now },
      Date: PageDate,
      console: { ...console, warn() {}, info() {}, debug() {}, log() {}, error: (...a) => page.errors.push(a.join(' ')) },
      __env: { VITE_BACKEND_URL: BFF, MODE: 'production' },
    })
  }
  die(why, to = null) {
    if (this.dead) return
    this.dead = why
    this.to = to
    this.device.freed(this)
  }
}
