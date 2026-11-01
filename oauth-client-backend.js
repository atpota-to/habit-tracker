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
 *     queued op; signing in again (the same account) drains them.
 * `onChange(fn)` reports either flipping.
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
// Also the trip's, and dropped the same way: a failed sign-in's description,
// which the backend sends beside the error's code (backend/api/oauth/
// callback.js), on whatever address the sign-in was started from.
export const CALLBACK_EXTRA_PARAMS = ['error_description']

/**
 * Pure: what the backend's /oauth/session says this deployment and this
 * session can do with atproto Spaces, read defensively (an older backend
 * sends only `{ spaces }`, an offline launch the cached copy):
 *
 *   spaces          the granted scope holds a space: grant
 *   spaceTypes      { personal, group, hostedGroup }: which types it covers
 *   spacesEnv       this app's server has spaces turned on (ENABLE_SPACES)
 *   spacesRefused   this session came from the fallback after the sign-in
 *                   server refused the space grant (invalid_scope)
 *   groups          Open Social groups can be looked up (hostedGroup granted,
 *                   a group host configured)
 *   spacesWildcard  the grant is the development form, space:*, which also
 *                   lets the app manage every space you own, in any app
 *   groupHosts      the configured group hosts' names ("opensocial.fyi"),
 *                   for the words that say which host a lookup asks
 *   scopeUnknown    true only when the backend couldn't read the granted
 *                   scope (its own `scopeUnknown`: no OAuth session
 *                   restored, a token set it couldn't read). Then nothing
 *                   the scope decides is known: `spaces` and each type read
 *                   false here, but it is no "no space grant"
 *                   (spaceService#capabilityReason is null for it, and
 *                   spaceStore#spaceTypeCovered lets the host say). The
 *                   client keeps what it already knew instead
 *                   (BackendOAuthClient#_applySession) and never caches it.
 */
export function normalizeCapabilities(raw) {
  const c = raw && typeof raw === 'object' ? raw : {}
  const spaces = c.spaces === true
  const t = c.spaceTypes && typeof c.spaceTypes === 'object' ? c.spaceTypes : null
  return {
    spaces,
    // An older backend names no types: its grant was the personal and group ones.
    spaceTypes: {
      personal: t ? t.personal === true : spaces,
      group: t ? t.group === true : spaces,
      hostedGroup: t ? t.hostedGroup === true : false,
    },
    spacesEnv: typeof c.spacesEnv === 'boolean' ? c.spacesEnv : spaces,
    spacesRefused: c.spacesRefused === true,
    groups: c.groups === true && (t ? t.hostedGroup === true : false),
    spacesWildcard: c.spacesWildcard === true,
    groupHosts: Array.isArray(c.groupHosts) ? c.groupHosts.filter((h) => typeof h === 'string' && /^[a-z0-9.-]+$/i.test(h)).slice(0, 8) : [],
    ...(c.scopeUnknown === true ? { scopeUnknown: true } : {}),
  }
}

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
 * param '' when absent, `found` when any was there at all, plus
 * `description` when the backend sent `error_description` beside the
 * error's code. The backend's error redirects put the two on the address the
 * sign-in started from (its nonce kept), or on the configured frontend URL
 * when it couldn't recover that (backend/api/oauth/callback.js). An address
 * joined as text, `?signin=…?error=…`, still reads right: a second '?'
 * starts more params rather than ending up inside `signin`.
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
  const description = params.get('error_description') || ''
  for (const k of CALLBACK_EXTRA_PARAMS) {
    out.found = out.found || params.has(k)
    params.delete(k)
  }
  const rest = params.toString()
  return { ...out, ...(description ? { description } : {}), search: rest ? `?${rest}` : '' }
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

// The two 401 codes that mean "sign in again", as opposed to a bad request.
const SIGN_IN_CODES = { FRONTEND_SESSION_INVALID: 'expired', OAUTH_SESSION_MISSING: 'reauth' }

// A status the session check can't read as an answer about the session: the
// backend is down or overloaded, so the saved session stands for now.
const isTransientStatus = (status) => status >= 500 || status === 408 || status === 429

// How long a call through the backend may take before it is given up on. A
// fetch that never answers would otherwise hold whatever awaits it: the
// tracker store's drain holds the outbox's Web Lock ('tracker-outbox-<did>')
// for as long as one write is out, and every other tab's drain waits on it.
// Generous, since the backend may itself wait on a slow PDS (and a space
// read on several); an upload carries a photo. A call that times out throws
// an Error with `code: 'TIMEOUT'` and no `status`, which every caller takes
// for a network failure: the store's drain keeps the write queued and tries
// again (trackerStore#retryable).
export const PROXY_TIMEOUT_MS = 30 * 1000
export const SPACE_READ_TIMEOUT_MS = 45 * 1000
export const UPLOAD_TIMEOUT_MS = 120 * 1000
// Deleting everything of yours in a space (com.atproto.space.clearRecords,
// Delete what I wrote) is one call that can run long on a big repo, and the
// host carries on with it whether or not anyone is still waiting: given up
// on early, the screen would say it failed while it went through.
export const CLEAR_RECORDS_TIMEOUT_MS = 120 * 1000
// fetch, then the JSON body (`{}` when it isn't JSON), both within `ms`:
// a response whose headers came but whose body stalls holds nothing either.
// Resolves `{ res, data }`.
export async function fetchJson(url, init = {}, ms = PROXY_TIMEOUT_MS) {
  const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
  let timedOut = false
  const timer = ctrl
    ? setTimeout(() => {
        timedOut = true
        ctrl.abort()
      }, ms)
    : null
  const timeout = () => {
    const err = new Error('The server didn’t answer in time.')
    err.code = 'TIMEOUT'
    err.name = 'TimeoutError'
    return err
  }
  try {
    const res = await fetch(url, ctrl ? { ...init, signal: ctrl.signal } : init)
    const data = await res.json().catch(() => ({}))
    // A body cut off by the wait is no answer, not an empty one.
    if (timedOut) throw timeout()
    return { res, data }
  } catch (e) {
    if (timedOut) throw e?.code === 'TIMEOUT' ? e : timeout()
    throw e
  } finally {
    if (timer) clearTimeout(timer)
  }
}

// A refusal the backend answered with (HTTP 200, `{ refused: <code> }`), as
// an Error every caller's failure path takes.
function refusal(message, code, name) {
  const err = new Error(message)
  err.code = name
  err.refused = code || null
  err.status = 200
  return err
}

export class BackendOAuthClient {
  constructor() {
    this.backendUrl = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
    this.sessionToken = null
    this.userDid = null
    this.session = null // { did, sub, handle, displayName, avatar }
    this.agent = null
    this.authError = null
    // The failed sign-in's description, beside `authError` (its code), when
    // the backend sent one: screens/auth/authWords.js#signInErrorWords reads both.
    this.authErrorDescription = null
    this.capabilities = normalizeCapabilities(null)
    // The DID whose capabilities a /oauth/session answer confirmed in this
    // client (not the cached copy an offline launch shows), so an answer
    // that couldn't read the scope keeps them (_applySession).
    this._capsConfirmedFor = null
    this.offline = false
    this.needsSignIn = false
    this.signInReason = null // 'expired' | 'reauth' | null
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
  /** { offline, needsSignIn, signInReason, session, capabilities } as of now. */
  getStatus() {
    return { offline: this.offline, needsSignIn: this.needsSignIn, signInReason: this.signInReason, session: this.session, capabilities: this.capabilities }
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
    // Nothing of the backend's own came back (no JSON answer): the platform
    // in front of it answered instead (a response over its size limit, a
    // function that ran out of time).
    if (!data || typeof data !== 'object' || (data.success === undefined && data.error === undefined && data.code === undefined)) err.bodyless = true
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
  // Never an answer that couldn't read the scope: the copy keeps the
  // capabilities it last had (none, if it had none).
  _writeProfile(did) {
    try {
      const caps = this.capabilities?.scopeUnknown ? this._readProfile(did)?.capabilities : this.capabilities
      localStorage.setItem(PROFILE_PREFIX + did, JSON.stringify({ session: this.session, ...(caps && !caps.scopeUnknown ? { capabilities: caps } : {}) }))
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
    this.capabilities = normalizeCapabilities(cached?.capabilities)
    this.offline = true
    this.agent = this._buildAgent()
    return { authenticated: true, session: this.session, offline: true }
  }

  // Apply a confirmed /oauth/session answer.
  _applySession(data) {
    const u = data.user || { did: this.userDid }
    this.userDid = u.did
    // What the backend deployment and this session can do with spaces
    // (normalizeCapabilities): `spaces` is false unless the scope this
    // session was GRANTED holds a space: grant, so the UI can hide the Spaces
    // surfaces rather than offer calls that must fail on scope. An answer
    // that couldn't read the scope (`scopeUnknown`) says nothing new: the
    // capabilities this client already confirmed for this account stand,
    // else the cached profile's, else that unknown answer (never cached).
    this.capabilities = this._capabilitiesFrom(data.capabilities, u.did)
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

  // The capabilities a /oauth/session answer leaves this client with (see
  // _applySession), noting a known answer as confirmed for `did`.
  _capabilitiesFrom(raw, did) {
    const answer = normalizeCapabilities(raw)
    if (!answer.scopeUnknown) {
      this._capsConfirmedFor = did || null
      return answer
    }
    if (did && this._capsConfirmedFor === did && !this.capabilities?.scopeUnknown) return this.capabilities
    const cached = this._readProfile(did)?.capabilities
    if (cached && typeof cached === 'object' && cached.scopeUnknown !== true) return normalizeCapabilities(cached)
    return answer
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
      const ours = !!trip.signin && this._claimSignIn(trip.signin)
      // A failed sign-in's error: one this browser started (its nonce came
      // back with it), or one an older backend sent to the bare origin with
      // no nonce. An error on a link carrying someone else's nonce is not
      // about this browser and is dropped unread, like their session.
      if ((trip.error || trip.description) && (ours || !trip.signin)) {
        this.authError = trip.error || trip.description
        this.authErrorDescription = trip.error && trip.description ? trip.description : null
      }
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
    this.authErrorDescription = null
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
    this.capabilities = normalizeCapabilities(null)
    this._capsConfirmedFor = null
    this.offline = false
    this.needsSignIn = false
    this.signInReason = null
    this._emit()
  }

  /**
   * Transport for one XRPC call through the backend proxy.
   * @param {'GET'|'POST'} httpMethod  whether the XRPC method is a query or procedure
   * @param {string} xrpcMethod        the NSID (X-XRPC-Method)
   * @param {object} params            query params (GET)
   * @param {object} body             request body (POST)
   * @param {object} [opts]            { atprotoProxy, timeoutMs }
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

    const { res, data } = await fetchJson(url, init, opts.timeoutMs || PROXY_TIMEOUT_MS)
    if (!res.ok || data.success === false) throw this._failure(res, data, `Proxy call failed (${res.status})`)
    this._noteSuccess()
    return data.data
  }

  /**
   * Assemble one or more collections across every writer's repo in a space.
   *
   * This is the one read that can't go through `agent` + the XRPC proxy:
   * reading ANOTHER member's permissioned repo needs a space credential,
   * signed for with a key minted for it, and neither the credential, the key
   * nor the delegation token behind them belongs in the browser. So the
   * backend does the credential exchange and returns the assembled view
   * (backend/api/spaces/read.js, docs/SPACES.md).
   *
   *   readSpace(space, collections, { dids, record })
   *     `dids` narrows whose repos are read; it never widens them. `record`
   *     ({ did, collection, rkey }) asks that writer's host for one record.
   *
   * Resolves `{ space, records: [{ uri, did, collection, rkey, cid, value }],
   * writers, partial, truncated, writersTruncated, failures: [{ did, code,
   * collections }] }`. `partial` means some writer couldn't be read whole or
   * a cap was hit, `truncated` that a cap was hit, and `writersTruncated`
   * that the authority listed more writers than are read (those can't be
   * named): show it, don't hide it. Each failure names a writer whose
   * records are missing or cut short, `collections` the asked-for ones not
   * read to the end, and `code` one of the backend's READ_FAILURE_CODES
   * (backend/lib/spaces.js; a newer backend may send others). A refusal
   * (the space isn't open to you, it was deleted, your sign-in doesn't cover
   * it…) THROWS, an Error with
   * `code: 'SpaceRefused'` and `refused: <code>` (constants/spaces.js
   * #REFUSAL_CODES), so no caller can read a refusal as an empty space.
   */
  async readSpace(space, collections, opts = {}) {
    if (!this.sessionToken) throw new Error('Not authenticated')
    const { res, data } = await fetchJson(
      `${this.backendUrl}/spaces/read`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${this.sessionToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          space,
          collections: Array.isArray(collections) ? collections : [collections],
          ...(opts.dids ? { dids: opts.dids } : {}),
          // One record ({ did, collection, rkey }): the backend asks that
          // writer's host for it alone (getRecord), not their whole listing.
          ...(opts.record ? { record: opts.record } : {}),
        }),
      },
      SPACE_READ_TIMEOUT_MS,
    )
    if (!res.ok || data.success === false) throw this._failure(res, data, `Space read failed (${res.status})`)
    const out = data.data
    if (out && typeof out === 'object' && out.refused) throw refusal('Space read refused', out.refused, 'SpaceRefused')
    if (!out || typeof out !== 'object' || !Array.isArray(out.records)) throw refusal('Space read gave no records', null, 'SpaceReadMalformed')
    this._noteSuccess()
    return out
  }

  /**
   * One call to a group host (an Open Social group's own server) on your
   * behalf, through the backend, which mints the service auth for it
   * (backend/api/groups/host.js): only `getActorGroups` `{ cursor? }`,
   * `getGroup` `{ group }` and `createSpace` `{ group }`.
   *
   * Resolves the host's answer (getActorGroups: `{ groups, cursor?,
   * truncated }`, each group tagged with its `host`; getGroup: the host's
   * getGroup output; createSpace: `{ uri }`). A refusal (`unknown-host`: the
   * group isn't on a host this app knows; `stuck`: the space exists but the
   * group doesn't list it) THROWS an Error with `code: 'GroupRefused'` and
   * `refused`, as a failure does with the backend's `code`.
   */
  async groupHost(method, params = {}) {
    if (!this.sessionToken) throw new Error('Not authenticated')
    const { res, data } = await fetchJson(
      `${this.backendUrl}/groups/host`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${this.sessionToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ method, params: params || {} }),
      },
      SPACE_READ_TIMEOUT_MS,
    )
    if (!res.ok || data.success === false) throw this._failure(res, data, `Group host call failed (${res.status})`)
    const out = data.data
    if (out && typeof out === 'object' && out.refused) throw refusal('Group host refused', out.refused, 'GroupRefused')
    this._noteSuccess()
    return out || {}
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
          // atproto Spaces (permissioned data, the October 29 2026 alpha).
          // Records in your own repo in a space: the shape of `repo` above,
          // plus a `space` URI on every call; and the spaces themselves
          // (createSpace with a `spaceType` and one `policy`). These reach your
          // PDS through the same proxy, which passes only this app's three
          // space types and sends them out raw, since the SDK the backend pins
          // predates Spaces (backend/api/oauth/proxy.js, lib/spaces.js). The
          // credential methods (getDelegationToken, getSpaceCredential) are
          // never here: they run in the backend only.
          space: {
            putRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.putRecord', {}, params)),
            deleteRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.deleteRecord', {}, params)),
            getRecord: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.getRecord', params)),
            listRecords: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.listRecords', params)),
            clearRecords: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.clearRecords', {}, params, { timeoutMs: CLEAR_RECORDS_TIMEOUT_MS })),
            listSpaces: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.listSpaces', params)),
            createSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.createSpace', {}, params)),
            updateSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.updateSpace', {}, params)),
            deleteSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.deleteSpace', {}, params)),
            getSpace: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.getSpace', params)),
          },
          // A group space's member list (com.atproto.memberspace.policy): the
          // owner's alone to change or list.
          memberspace: {
            putMember: (params) => wrap(self.proxyCall('POST', 'com.atproto.memberspace.putMember', {}, params)),
            removeMember: (params) => wrap(self.proxyCall('POST', 'com.atproto.memberspace.removeMember', {}, params)),
            listMembers: (params) => wrap(self.proxyCall('GET', 'com.atproto.memberspace.listMembers', params)),
          },
        },
      },
      app: {
        bsky: {
          actor: {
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
        const { res, data } = await fetchJson(
          `${self.backendUrl}/oauth/upload-blob`,
          {
            method: 'POST',
            headers: {
              Authorization: `Bearer ${self.sessionToken}`,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify({ blob: btoa(binary), encoding: opts.encoding || 'application/octet-stream' }),
          },
          UPLOAD_TIMEOUT_MS,
        )
        if (!res.ok || data.success === false) throw self._failure(res, data, 'uploadBlob failed')
        return { data: data.data }
      },
    }
  }
}

export default BackendOAuthClient
