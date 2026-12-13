/**
 * Backend (BFF) OAuth client.
 *
 * Auth runs through the confidential OAuth client in backend/ (see anisota's
 * cocoon pattern). Flow:
 *   1. signIn() writes a one-time nonce to this browser (localStorage) and
 *      redirects to `${backendUrl}/oauth/login` with a redirect_uri carrying
 *      it as `?signin=<nonce>`.
 *   2. The backend runs the OAuth dance with the user's PDS.
 *   3. The backend redirects back to that address, its query kept, with
 *      `&session=<token>&did=<did>` added (backend/api/oauth/callback.js).
 *   4. initialize() takes that token only when `signin` names a sign-in this
 *      browser started in the last SIGN_IN_WINDOW_MS (the nonce is spent
 *      then), and routes all authed XRPC through `${backendUrl}/oauth/proxy`
 *      (header `X-XRPC-Method`), exposing an `agent` whose
 *      `com.atproto.repo.*` methods mirror @atproto/api's shape. A link that
 *      carries `?session=&did=` without one (someone else's token in a shared
 *      link) signs nobody in: the params come off the address and the saved
 *      session, if any, stands.
 *
 * Contract mirrors cocoon's api/oauth/{login,callback,session,proxy}.js exactly.
 *
 * Two states sit between "signed in" and "signed out", and neither drops the
 * offline outbox:
 *   - `offline`: a saved session the backend couldn't confirm (no network, a
 *     timeout or a 5xx). The app runs signed in on the saved DID and profile,
 *     paints the snapshot and queues writes; `revalidate()` checks again once
 *     the network is back.
 *   - `needsSignIn`: the backend said the session is over. `signInReason` is
 *     'expired' (401 FRONTEND_SESSION_INVALID: the app's own session token is
 *     gone) or 'reauth' (401 OAUTH_SESSION_MISSING: the token is fine but the
 *     PDS grant behind it died). The store stops draining and keeps every
 *     queued op; signing in again (the same account) drains them. A third
 *     reason, 'scope', is a 403 SCOPE_MISSING on one of the app's own
 *     collections: the session was granted before the app's scope changed.
 * `onChange(fn)` reports either flipping.
 *
 * Sign-in asks only for the app's own lexicons (backend/lib/scopes.js).
 * `grants` says what the session may write beyond that, and
 * `requestAccess(collections)` sends the account back through OAuth to add
 * outside collections (writing another app's records, posting to Bluesky).
 */

import { getAppViewProxyHeader } from './src/utils/appViewService.js'

const SESSION_PREFIX = 'tracker-backend-session-'
const ACTIVE_DID_KEY = 'tracker-backend-did'
// The last profile and capabilities the backend confirmed, per DID, so an
// offline cold launch can show who's signed in and which surfaces exist.
const PROFILE_PREFIX = 'tracker-backend-profile-'
// How long the session check may take before the launch goes ahead offline.
// A connection that hangs (lie-fi, a captive portal) would otherwise hold the
// app on its skeleton with the snapshot sitting unread.
const SESSION_CHECK_TIMEOUT_MS = 8000

// The sign-ins this browser started and hasn't seen come back: `[{ nonce,
// at }]`, newest last. In localStorage, not sessionStorage, since the OAuth
// return may land in another tab of this origin; a few are kept so two tabs
// signing in at once both land.
const SIGN_IN_KEY = 'tracker-backend-signin'
const SIGN_IN_KEEP = 5
// How long a started sign-in may take to come back (the host's own pages,
// a second factor, a new account's form) before its nonce is refused.
export const SIGN_IN_WINDOW_MS = 15 * 60 * 1000
// The query params the OAuth trip puts on the way back: they never stay on
// the address (screens/auth/authWords.js#returnPathFor drops them too).
export const CALLBACK_PARAMS = ['session', 'did', 'signin', 'error']

const isPending = (x, now) =>
  !!x && typeof x.nonce === 'string' && !!x.nonce && Number.isFinite(x.at) && x.at <= now + 60_000 && now - x.at < SIGN_IN_WINDOW_MS

/** Pure: the pending sign-ins with `nonce` started at `now` added, stale ones dropped, the newest few kept. */
export function addPendingSignIn(pending, nonce, now) {
  const live = (Array.isArray(pending) ? pending : []).filter((x) => isPending(x, now) && x.nonce !== nonce)
  return [...live, { nonce, at: now }].slice(-SIGN_IN_KEEP)
}

/**
 * Pure: does `nonce` name a sign-in started within SIGN_IN_WINDOW_MS of
 * `now`? `{ ok, pending }`: `pending` is the list without it (a nonce is
 * good once) and without the stale ones.
 */
export function claimPendingSignIn(pending, nonce, now) {
  const live = (Array.isArray(pending) ? pending : []).filter((x) => isPending(x, now))
  const ok = typeof nonce === 'string' && !!nonce && live.some((x) => x.nonce === nonce)
  return { ok, pending: ok ? live.filter((x) => x.nonce !== nonce) : live }
}

/**
 * Pure: the OAuth trip's params on an address's query (`'?…'`), and the
 * query without them: `{ session, did, signin, error, found, search }`, each
 * param '' when absent, `found` when any was there at all. The backend's
 * error redirects set `error` as a query param on the configured frontend
 * URL (backend/api/oauth/callback.js#withError). An address joined as text,
 * `?signin=…?error=…`, still reads right: a second '?' starts more params
 * rather than ending up inside `signin`.
 */
export function readCallbackQuery(search) {
  const raw = String(search || '').replace(/^\?/, '')
  const cut = raw.indexOf('?')
  const params = new URLSearchParams(cut < 0 ? raw : raw.slice(0, cut))
  if (cut >= 0) for (const [k, v] of new URLSearchParams(raw.slice(cut + 1))) params.set(k, v)
  const out = { found: false }
  for (const k of CALLBACK_PARAMS) {
    out.found = out.found || params.has(k)
    out[k] = params.get(k) || ''
    params.delete(k)
  }
  const rest = params.toString()
  return { ...out, search: rest ? `?${rest}` : '' }
}

// A fresh nonce: 128 random bits as hex.
function newNonce() {
  const bytes = new Uint8Array(16)
  globalThis.crypto.getRandomValues(bytes)
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('')
}

// Where the pending list lives: localStorage, else (storage blocked) this
// tab's sessionStorage, so a same-tab return still lands.
function signInStores() {
  const out = []
  try {
    if (typeof localStorage !== 'undefined') out.push(localStorage)
  } catch {}
  try {
    if (typeof sessionStorage !== 'undefined') out.push(sessionStorage)
  } catch {}
  return out
}
function readPending(store) {
  try {
    const list = JSON.parse(store.getItem(SIGN_IN_KEY) || '[]')
    return Array.isArray(list) ? list : []
  } catch {
    return []
  }
}
function writePending(store, list) {
  if (list.length) store.setItem(SIGN_IN_KEY, JSON.stringify(list))
  else store.removeItem(SIGN_IN_KEY)
}

/**
 * Whether a session grant (the backend's `grants`) covers writing records of
 * `collection`: true, false, or null when the grant is unknown.
 */
export function grantAllowsWrite(grants, collection) {
  if (!grants || !collection) return null
  if (grants.generic || grants.anyCollection) return true
  if (String(collection).startsWith('to.atpota.tracker.')) {
    return !(grants.missingAppCollections || []).includes(collection)
  }
  return (grants.collections || []).includes(collection)
}

// The two 401 codes that mean "sign in again", as opposed to a bad request.
const SIGN_IN_CODES = { FRONTEND_SESSION_INVALID: 'expired', OAUTH_SESSION_MISSING: 'reauth' }

// A status the session check can't read as an answer about the session: the
// backend is down or overloaded, so the saved session stands for now.
const isTransientStatus = (status) => status >= 500 || status === 408 || status === 429

export class BackendOAuthClient {
  constructor() {
    this.backendUrl = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
    this.sessionToken = null
    this.userDid = null
    this.session = null // { did, sub, handle, displayName, avatar }
    this.agent = null
    this.authError = null
    this.capabilities = { spaces: false }
    // What the session may write (backend/api/oauth/session.js), or null when
    // unknown: { generic, anyCollection, collections, missingAppCollections, images }
    this.grants = null
    this.offline = false
    this.needsSignIn = false
    this.signInReason = null // 'expired' | 'reauth' | 'scope' | null
    this._listeners = new Set()
    this._revalidating = null
  }

  // ---- status listeners (offline / needs sign-in) ----
  /** Subscribe to offline / needsSignIn / session changes. Returns an unsubscribe. */
  onChange(fn) {
    this._listeners.add(fn)
    return () => this._listeners.delete(fn)
  }
  _emit() {
    this._listeners.forEach((fn) => {
      try {
        fn(this.getStatus())
      } catch {}
    })
  }
  /** { offline, needsSignIn, signInReason, session } as of now. */
  getStatus() {
    return { offline: this.offline, needsSignIn: this.needsSignIn, signInReason: this.signInReason, session: this.session }
  }
  _setSignIn(reason) {
    const needs = !!reason
    if (this.needsSignIn === needs && this.signInReason === (reason || null)) return
    this.needsSignIn = needs
    this.signInReason = reason || null
    this._emit()
  }
  // A failed backend response as an Error with `status` and `code`. Only a
  // 401 that is about the session ends it: one of the two session codes, or
  // the backend's own `authenticated: false` (spaces/read's session check,
  // tagged FRONTEND_SESSION_INVALID here so the outbox keeps the op). Any
  // other 401 is about that one call (a space credential the authority
  // stopped honouring, an upstream service refusing auth) and leaves the
  // session alone: signing in again couldn't fix it.
  _failure(res, data, fallback) {
    let code = data?.code
    if (res.status === 401 && !SIGN_IN_CODES[code] && data?.authenticated === false) code = 'FRONTEND_SESSION_INVALID'
    if (res.status === 401 && SIGN_IN_CODES[code]) this._setSignIn(SIGN_IN_CODES[code])
    const err = new Error(data?.error || fallback)
    err.code = code
    err.status = res.status
    if (code === 'SCOPE_MISSING') {
      // `base`: one of the app's own collections, so the grant is out of date
      // and an ordinary sign-in fixes it. Otherwise the caller can offer
      // requestAccess([err.collection]).
      err.collection = data?.collection || null
      err.actions = data?.actions || []
      err.base = data?.base === true
      if (err.base) this._setSignIn('scope')
      else if (err.collection && this.grants) {
        // What we believed was wrong; forget it until the next session check.
        this.grants = { ...this.grants, collections: (this.grants.collections || []).filter((n) => n !== err.collection) }
      }
    }
    return err
  }
  // A call went through, so the backend is reachable and the session works:
  // leave offline mode (re-reading the profile) and clear a 'reauth' (the PDS
  // grant came back). An 'expired' token can't succeed, so it never clears here.
  _noteSuccess() {
    if (this.signInReason === 'reauth') this._setSignIn(null)
    if (this.offline) this.revalidate().catch(() => {})
  }

  // ---- the confirmed profile, cached for an offline launch ----
  _readProfile(did) {
    try {
      const raw = JSON.parse(localStorage.getItem(PROFILE_PREFIX + did) || 'null')
      return raw && typeof raw === 'object' ? raw : null
    } catch {
      return null
    }
  }
  _writeProfile(did) {
    try {
      localStorage.setItem(PROFILE_PREFIX + did, JSON.stringify({ session: this.session, capabilities: this.capabilities, grants: this.grants }))
    } catch {}
  }
  _clearProfile(did) {
    try {
      if (did) localStorage.removeItem(PROFILE_PREFIX + did)
    } catch {}
  }

  // Signed in on the saved token without the backend's word: the saved DID,
  // the last confirmed profile and capabilities, and an agent whose calls fail
  // as network errors (which the outbox keeps) until the network is back.
  _enterOffline() {
    const cached = this._readProfile(this.userDid)
    const s = cached?.session
    this.session = s && s.did === this.userDid ? s : { did: this.userDid, sub: this.userDid }
    this.capabilities = cached?.capabilities || { spaces: false }
    this.grants = cached?.grants || null
    this.offline = true
    this.agent = this._buildAgent()
    return { authenticated: true, session: this.session, offline: true }
  }

  // Apply a confirmed /oauth/session answer.
  _applySession(data) {
    const u = data.user || { did: this.userDid }
    this.userDid = u.did
    // What the backend deployment can serve. `spaces` is false unless the
    // backend requested the `space:` OAuth grants at login, so the UI can hide
    // the Spaces surfaces rather than offer calls that must fail on scope.
    this.capabilities = data.capabilities || { spaces: false }
    this.grants = data.grants || null
    this.session = {
      did: u.did,
      sub: u.did,
      handle: u.handle,
      displayName: u.displayName,
      avatar: u.avatar,
    }
    this.offline = false
    // The token is good but the PDS grant behind it is gone: reads and writes
    // will 401 until the user signs in again, so say so now.
    this.needsSignIn = !!data.oauthSessionMissing
    this.signInReason = data.oauthSessionMissing ? 'reauth' : null
    this._writeProfile(u.did)
    if (!this.agent) this.agent = this._buildAgent()
  }

  // GET /oauth/session with a timeout. Resolves { res, data } or throws (network
  // error, timeout).
  async _checkSession() {
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
    const timer = ctrl ? setTimeout(() => ctrl.abort(), SESSION_CHECK_TIMEOUT_MS) : null
    try {
      const res = await fetch(`${this.backendUrl}/oauth/session`, {
        headers: { Authorization: `Bearer ${this.sessionToken}` },
        ...(ctrl ? { signal: ctrl.signal } : {}),
      })
      const data = await res.json().catch(() => ({}))
      return { res, data }
    } finally {
      if (timer) clearTimeout(timer)
    }
  }

  // ---- token storage (per-DID, with a single "active" pointer) ----
  _tokenFor(did) {
    try {
      return localStorage.getItem(SESSION_PREFIX + did)
    } catch {
      return null
    }
  }
  _setToken(did, token) {
    try {
      localStorage.setItem(SESSION_PREFIX + did, token)
      localStorage.setItem(ACTIVE_DID_KEY, did)
    } catch {}
  }
  _clearToken(did) {
    try {
      if (did) localStorage.removeItem(SESSION_PREFIX + did)
      localStorage.removeItem(ACTIVE_DID_KEY)
    } catch {}
  }

  // ---- the sign-in trip's nonce ----
  // Note a sign-in starting; its nonce rides the redirect_uri.
  _startSignIn() {
    const nonce = newNonce()
    const now = Date.now()
    for (const store of signInStores()) {
      try {
        writePending(store, addPendingSignIn(readPending(store), nonce, now))
        return nonce
      } catch {}
    }
    return nonce
  }
  // Spend a returning nonce: true when this browser started that sign-in
  // within the window.
  _claimSignIn(nonce) {
    const now = Date.now()
    let ok = false
    for (const store of signInStores()) {
      try {
        const claim = claimPendingSignIn(readPending(store), nonce, now)
        writePending(store, claim.pending)
        ok = ok || claim.ok
      } catch {}
    }
    return ok
  }

  /**
   * Restore an existing session, or consume a fresh `?session=&did=` redirect
   * from a sign-in this browser started (its `?signin=` nonce).
   * Returns { authenticated, session }.
   */
  async initialize() {
    if (!this.backendUrl) {
      this.authError = 'VITE_BACKEND_URL is not set.'
      return { authenticated: false, session: null }
    }

    // 1. Consume a callback redirect if present: only one this browser
    // asked for. Anything else carrying a token is dropped unread.
    try {
      const url = new URL(window.location.href)
      const trip = readCallbackQuery(url.search)
      if (trip.error) this.authError = trip.error
      const ours = !!trip.signin && this._claimSignIn(trip.signin)
      if (ours && trip.session && trip.did) {
        this._setToken(trip.did, trip.session)
        this.sessionToken = trip.session
        this.userDid = trip.did
      }
      if (trip.found) {
        // Clean the URL so tokens don't linger in history / shares.
        window.history.replaceState({}, '', url.pathname + trip.search + url.hash)
      }
    } catch {}

    // 2. Otherwise restore the active DID's token.
    if (!this.sessionToken) {
      let activeDid = null
      try {
        activeDid = localStorage.getItem(ACTIVE_DID_KEY)
      } catch {}
      if (activeDid) {
        const token = this._tokenFor(activeDid)
        if (token) {
          this.sessionToken = token
          this.userDid = activeDid
        }
      }
    }

    if (!this.sessionToken) return { authenticated: false, session: null }

    // 3. Validate with the backend and hydrate the profile. Only a definite
    // answer signs out; no answer (offline, a timeout, a 5xx) launches offline
    // on the saved session, so the snapshot paints and writes queue.
    if (typeof navigator !== 'undefined' && navigator.onLine === false) return this._enterOffline()
    let res
    let data
    try {
      ;({ res, data } = await this._checkSession())
    } catch (e) {
      return this._enterOffline()
    }
    if (isTransientStatus(res.status)) return this._enterOffline()
    if (!res.ok || !data.authenticated) {
      // The backend doesn't know this token (401), or said plainly that it's
      // not signed in: the session is over. Queued writes stay in the outbox,
      // keyed by DID, and drain when this account signs in again.
      this._clearToken(this.userDid)
      this.sessionToken = null
      this.session = null
      return { authenticated: false, session: null }
    }
    this._applySession(data)
    // A `?error=` in the URL describes the sign-in that just finished. If we
    // are signed in anyway — the backend replayed a duplicate callback, or a
    // good token was already in storage — that error is stale, and printing
    // it over a working session would be a lie.
    this.authError = null
    return { authenticated: true, session: this.session, offline: false }
  }

  /**
   * Ask the backend about the saved session again: after an offline launch,
   * when the network comes back, or when the app returns to the foreground.
   * Never signs out: a dead session sets `needsSignIn` ('expired') and keeps
   * the token, the agent and the queue, so the shell can ask the user to sign
   * in again without losing anything. Resolves the status (see getStatus).
   */
  revalidate() {
    if (!this.sessionToken || !this.backendUrl) return Promise.resolve(this.getStatus())
    if (this._revalidating) return this._revalidating
    this._revalidating = (async () => {
      try {
        const { res, data } = await this._checkSession()
        if (isTransientStatus(res.status)) return this.getStatus()
        if (res.ok && data.authenticated) {
          this._applySession(data)
        } else {
          this.offline = false
          this.needsSignIn = true
          this.signInReason = SIGN_IN_CODES[data.code] || 'expired'
        }
        this._emit()
      } catch {
        // Still no answer: stay as we are.
      } finally {
        this._revalidating = null
      }
      return this.getStatus()
    })()
    return this._revalidating
  }

  /**
   * Redirect to the backend to begin OAuth. It returns to the page sign-in
   * started from, or to `redirectPath` (a same-origin path, '/…'): Create an
   * account passes the deep link the visitor arrived on, so a new account
   * still lands where its invite pointed. The return address carries this
   * sign-in's nonce (`?signin=`), the only thing initialize() takes a token
   * with.
   */
  signIn(handle, { redirectPath } = {}) {
    if (!this.backendUrl) throw new Error('VITE_BACKEND_URL is not set.')
    const path = typeof redirectPath === 'string' && /^\/(?!\/)/.test(redirectPath) ? redirectPath : window.location.pathname
    // Concatenated, not resolved: a path is never read as another host.
    const back = new URL(window.location.origin + path)
    for (const k of CALLBACK_PARAMS) back.searchParams.delete(k)
    back.searchParams.set('signin', this._startSignIn())
    const u = new URL(`${this.backendUrl}/oauth/login`)
    u.searchParams.set('handle', handle)
    u.searchParams.set('redirect_uri', back.toString())
    window.location.href = u.toString()
  }

  /** Revoke on the backend (best effort) and clear local state. */
  async signOut() {
    const did = this.userDid
    const token = this.sessionToken
    if (token) {
      try {
        await fetch(`${this.backendUrl}/oauth/logout`, {
          method: 'POST',
          headers: { Authorization: `Bearer ${token}` },
        })
      } catch {}
    }
    this._clearToken(did)
    this._clearProfile(did)
    this.sessionToken = null
    this.userDid = null
    this.session = null
    this.agent = null
    this.capabilities = { spaces: false }
    this.grants = null
    this.offline = false
    this.needsSignIn = false
    this.signInReason = null
    this._emit()
  }

  /**
   * Whether this session may write records of `collection`: true, false, or
   * null when the backend couldn't say (an older backend, an offline launch
   * with nothing cached). Callers treat null as "try, and handle
   * SCOPE_MISSING".
   */
  hasWriteAccess(collection) {
    return grantAllowsWrite(this.grants, collection)
  }

  /**
   * Ask for write access to more collections: the backend registers them and
   * answers with an authorization URL, and the browser goes there; the
   * account's server shows the person what's being added and sends them back
   * to `returnPath` (default: this page) signed in with the wider grant.
   *
   * Resolves { already: true } when nothing needed adding, or
   * { redirecting: true } once the browser is on its way. Rejects with an
   * Error whose `code` says why not: 'SCOPE_PENDING' (with `retryAfter`
   * seconds: the account's server hasn't seen the new collection yet),
   * 'TOO_MANY_NEW', 'REGISTRY_FULL', 'REGISTRY_UNAVAILABLE',
   * 'COLLECTION_REFUSED', or a session code.
   */
  async requestAccess(collections, { returnPath } = {}) {
    if (!this.backendUrl) throw new Error('VITE_BACKEND_URL is not set.')
    if (!this.sessionToken) throw new Error('Not authenticated')
    const path = typeof returnPath === 'string' && /^\/(?!\/)/.test(returnPath)
      ? returnPath
      : window.location.pathname + window.location.search
    const back = new URL(window.location.origin + path)
    for (const k of CALLBACK_PARAMS) back.searchParams.delete(k)
    back.searchParams.set('signin', this._startSignIn())
    const res = await fetch(`${this.backendUrl}/oauth/step-up`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${this.sessionToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ collections, redirect_uri: back.toString() }),
    })
    const data = await res.json().catch(() => ({}))
    if (!res.ok || data.success === false) {
      const err = this._failure(res, data, `Couldn’t ask for access (${res.status})`)
      if (data?.retryAfter) err.retryAfter = data.retryAfter
      if (data?.collection) err.collection = data.collection
      throw err
    }
    if (data.already || !data.authUrl) return { already: true }
    window.location.href = data.authUrl
    return { redirecting: true }
  }

  /**
   * Transport for one XRPC call through the backend proxy.
   * @param {'GET'|'POST'} httpMethod  whether the XRPC method is a query or procedure
   * @param {string} xrpcMethod        the NSID (X-XRPC-Method)
   * @param {object} params            query params (GET)
   * @param {object} body             request body (POST)
   * @param {object} [opts]            { atprotoProxy }
   */
  async proxyCall(httpMethod, xrpcMethod, params = {}, body = null, opts = {}) {
    if (!this.sessionToken) throw new Error('Not authenticated')
    const headers = {
      Authorization: `Bearer ${this.sessionToken}`,
      'X-XRPC-Method': xrpcMethod,
    }
    if (opts.atprotoProxy) headers['X-Atproto-Proxy'] = opts.atprotoProxy

    let url = `${this.backendUrl}/oauth/proxy`
    const init = { method: httpMethod, headers }
    if (httpMethod === 'GET') {
      const qs = new URLSearchParams(
        Object.fromEntries(Object.entries(params || {}).filter(([, v]) => v != null)),
      ).toString()
      if (qs) url += `?${qs}`
    } else {
      headers['Content-Type'] = 'application/json'
      init.body = JSON.stringify(body || {})
    }

    const res = await fetch(url, init)
    const data = await res.json().catch(() => ({}))
    if (!res.ok || data.success === false) throw this._failure(res, data, `Proxy call failed (${res.status})`)
    this._noteSuccess()
    return data.data
  }

  /**
   * Assemble one or more collections across every member repo in a space.
   *
   * This is the one read that can't go through `agent` + the XRPC proxy: pulling
   * ANOTHER member's permissioned repo needs a space credential, which is
   * DPoP-bound to a key the requester holds. That key belongs in the
   * confidential backend, not the browser, so the backend does the credential
   * dance and returns the assembled view (backend/api/spaces/read.js).
   *
   * Resolves { records, members, partial, failures }. `partial` means at least
   * one member's host failed — show it, don't hide it.
   */
  async readSpace(space, collections, opts = {}) {
    if (!this.sessionToken) throw new Error('Not authenticated')
    const res = await fetch(`${this.backendUrl}/spaces/read`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${this.sessionToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        space,
        collections: Array.isArray(collections) ? collections : [collections],
        ...(opts.dids ? { dids: opts.dids } : {}),
      }),
    })
    const data = await res.json().catch(() => ({}))
    if (!res.ok || data.success === false) throw this._failure(res, data, `Space read failed (${res.status})`)
    return data.data
  }

  /** An object shaped like an @atproto/api Agent for the calls this app makes. */
  _buildAgent() {
    const self = this
    const wrap = (p) => p.then((data) => ({ data }))
    return {
      com: {
        atproto: {
          repo: {
            createRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.repo.createRecord', {}, params)),
            putRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.repo.putRecord', {}, params)),
            deleteRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.repo.deleteRecord', {}, params)),
            getRecord: (params) => wrap(self.proxyCall('GET', 'com.atproto.repo.getRecord', params)),
            listRecords: (params) => wrap(self.proxyCall('GET', 'com.atproto.repo.listRecords', params)),
            // describeRepo lists the collections present in a repo — used to
            // suggest lexicons the user can auto-track (connectionService).
            describeRepo: (params) => wrap(self.proxyCall('GET', 'com.atproto.repo.describeRepo', params)),
          },
          // atproto Spaces (permissioned data). Same shape as `repo` above, plus
          // a `space` URI on every call. These reach the PDS through the same
          // proxy; the backend passes them through raw because the SDK it pins
          // predates Spaces (see backend/lib/spaces.js).
          space: {
            createRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.createRecord', {}, params)),
            putRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.putRecord', {}, params)),
            deleteRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.deleteRecord', {}, params)),
            getRecord: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.getRecord', params)),
            listRecords: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.listRecords', params)),
            listSpaces: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.listSpaces', params)),
          },
          // com.atproto.simplespace — the space-management implementation every
          // PDS must support. Creating, configuring and populating the member
          // list of a space all live here.
          simplespace: {
            createSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.simplespace.createSpace', {}, params)),
            updateSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.simplespace.updateSpace', {}, params)),
            deleteSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.simplespace.deleteSpace', {}, params)),
            getSpace: (params) => wrap(self.proxyCall('GET', 'com.atproto.simplespace.getSpace', params)),
            putMember: (params) => wrap(self.proxyCall('POST', 'com.atproto.simplespace.putMember', {}, params)),
            removeMember: (params) => wrap(self.proxyCall('POST', 'com.atproto.simplespace.removeMember', {}, params)),
            listMembers: (params) => wrap(self.proxyCall('GET', 'com.atproto.simplespace.listMembers', params)),
          },
        },
      },
      app: {
        bsky: {
          actor: {
            // Unused: an authenticated AppView call needs an `rpc:` grant that
            // sign-in doesn't ask for (backend/lib/scopes.js). Read profiles
            // from the public AppView (utils/appViewService.js) instead.
            getProfile: (params) =>
              wrap(self.proxyCall('GET', 'app.bsky.actor.getProfile', params, null, { atprotoProxy: getAppViewProxyHeader() })),
          },
        },
      },
      // Blob upload (not used by the foundation tracker types, included for parity).
      uploadBlob: async (bytes, opts = {}) => {
        let binary = ''
        const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes)
        for (let i = 0; i < arr.length; i++) binary += String.fromCharCode(arr[i])
        const res = await fetch(`${self.backendUrl}/oauth/upload-blob`, {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${self.sessionToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ blob: btoa(binary), encoding: opts.encoding || 'application/octet-stream' }),
        })
        const data = await res.json().catch(() => ({}))
        if (!res.ok || data.success === false) throw self._failure(res, data, 'uploadBlob failed')
        return { data: data.data }
      },
    }
  }
}

export default BackendOAuthClient
