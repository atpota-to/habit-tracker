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
 * A launch that has the account on this device doesn't wait for the session
 * check: `initialize({ ahead })` signs in on the saved session as soon as
 * `ahead` says everything the app needs is here (hooks/useAuth.js), with the
 * check still out. `settled()` is a promise until it has been answered: true
 * when calls may go, false when the session is over. Nothing carrying the
 * token leaves before then but a sign-out: every call here waits
 * (`_afterCheck`), and a service that sends `sessionToken` itself awaits
 * `settled()` before it reads it. The reads of your own repo wait to hear
 * where its host is (`ownReads`). What the answer
 * then says lands as revalidate()'s does: a session that ended leaves the page
 * up with `needsSignIn`, and no answer makes it `offline`.
 *
 * Several accounts (anisota's pattern): a token is kept per DID with one
 * active pointer, and the accounts this device has signed in with are listed
 * (src/utils/accounts.js, `tracker-accounts`), signed out ones too, so
 * signing back in is one press. `accounts()` lists them, `switchTo(did)`
 * moves the pointer after asking the backend about that token (the caller
 * reloads), `signOut()` hands the pointer to the next account signed in
 * here, `signOutAccount(did)` ends another one's session, `forgetAccount(did)`
 * takes a signed-out one off the list and `checkAccounts()` asks about every
 * other saved token. Nothing on the backend changes: its sessions are per
 * DID already, and logout ends only the one it names.
 *
 * Delete account (docs/design/account-deletion.md §4.6, §9). `/oauth/session`
 * answers 401 DATA_DELETED to a session whose account's data was deleted, on
 * any device: it is the only place that says so and the only one believed.
 * Every refusal it gives is read here, before the token is dropped
 * (`_readRefusal`), and handed to `onDataDeleted`'s handler (hooks/useAuth.js),
 * which clears the account from this device. `deleteAccount()` is the one
 * call that deletes what the server keeps, `askSession()` asks about the
 * session afresh, and `eraseAccount(did)` takes an account's last keys off
 * the device.
 *
 * Sign-in asks only for the app's own lexicons (backend/lib/scopes.js).
 * `grants` says what the session may write beyond that, and
 * `requestAccess(collections)` sends the account back through OAuth to add
 * outside collections (writing another app's records, posting to Bluesky).
 */

import { getAppViewProxyHeader } from './src/utils/appViewService.js'
import { ownRepoReader, readsWhenKnown } from './src/services/ownRepo.js'
import { readAccounts, writeAccounts, rememberAccount, markSignedOut, forgetAccountEntry, nextAccountAfter, refreshAccounts, sortAccounts } from './src/utils/accounts.js'

const SESSION_PREFIX = 'tracker-backend-session-'
const ACTIVE_DID_KEY = 'tracker-backend-did'
// The last profile and capabilities the backend confirmed, per DID, so an
// offline cold launch can show who's signed in and which surfaces exist.
const PROFILE_PREFIX = 'tracker-backend-profile-'
// How long the session check may take before the launch goes ahead offline.
// A connection that hangs (lie-fi, a captive portal) would otherwise hold the
// app on its skeleton with the snapshot sitting unread.
const SESSION_CHECK_TIMEOUT_MS = 8000
// The server answers `/account/delete` after about 35 seconds, 80 at most.
const DELETE_TIMEOUT_MS = 120 * 1000
// Accepting the terms (/account/terms): how long the backend gets to answer.
const ACCOUNT_TIMEOUT_MS = 20 * 1000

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
 * Is an address's query (`'?…'`) the way back from a sign-in this browser
 * started, carrying its session? It only looks: nothing is taken or spent
 * (initialize() does that), so it signs nobody in. For the boot screen,
 * which draws the app's frame while that session is checked
 * (hooks/useAuth.js#signingIn).
 */
export function isSignInReturn(search, now = Date.now()) {
  const trip = readCallbackQuery(search)
  if (!trip.signin || !trip.session || !trip.did) return false
  return signInStores().some((store) => claimPendingSignIn(readPending(store), trip.signin, now).ok)
}

/**
 * Whether a session grant (the backend's `grants`) covers writing records of
 * `collection`: true, false, or null when the grant is unknown.
 */
export function grantAllowsWrite(grants, collection) {
  if (!grants || !collection) return null
  if (grants.generic || grants.anyCollection) return true
  if (String(collection).startsWith('app.ethogram.')) {
    return !(grants.missingAppCollections || []).includes(collection)
  }
  return (grants.collections || []).includes(collection)
}

// The two 401 codes that mean "sign in again", as opposed to a bad request.
const SIGN_IN_CODES = { FRONTEND_SESSION_INVALID: 'expired', OAUTH_SESSION_MISSING: 'reauth' }

// A status the session check can't read as an answer about the session: the
// backend is down or overloaded, so the saved session stands for now.
const isTransientStatus = (status) => status >= 500 || status === 408 || status === 429

// The account's data was deleted, here or on another device.
const DATA_DELETED = 'DATA_DELETED'

// The address of an account's host as the backend gives it: https, or a host
// on this machine (a development setup's). Null for anything else.
function hostOf(pds) {
  try {
    const u = new URL(typeof pds === 'string' ? pds : '')
    return u.protocol === 'https:' || (u.protocol === 'http:' && /^(localhost|127\.0\.0\.1)$/.test(u.hostname)) ? u.origin : null
  } catch {
    return null
  }
}

export class BackendOAuthClient {
  constructor() {
    this.backendUrl = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
    this.sessionToken = null
    this.userDid = null
    this.session = null // { did, sub, handle, displayName, avatar }
    this.agent = null
    this.authError = null
    // The error a sign-in this browser started came back with at launch.
    this.signInFailed = null
    this.capabilities = { spaces: false }
    // What the session may write (backend/api/oauth/session.js), or null when
    // unknown: { generic, anyCollection, collections, missingAppCollections, images }
    this.grants = null
    this.offline = false
    this.needsSignIn = false
    this.signInReason = null // 'expired' | 'reauth' | 'scope' | null
    // The authorization server this account signs in at (the token's `iss`),
    // or null when the backend didn't say.
    this.issuer = null
    // The account's own host, where its public records are read straight from
    // (src/services/ownRepo.js), as this session's last answer gave it; null
    // when it gave none. Never kept on the device: an account can move, and
    // the host it left may go on answering with what it held then.
    this.pds = null
    // The newest terms version this account accepted, `{ accepted }` (0:
    // none), and whether an email address is kept for it, `{ held }`, as the
    // backend last said; null when it didn't (D-40, D-41). Never the address
    // itself, which only Settings reads, in memory, for the sheets that show
    // it (src/services/emailService.js).
    this.terms = null
    this.email = null
    // `terms.accepted` as this launch's own session check gave it, or null
    // when that check gave none (offline, a backend with nowhere to keep
    // acceptances). The gate asks for the terms on this alone, so a later
    // answer never pulls a screen out from under a draft.
    this.termsAtLaunch = null
    // The account this very launch signed in to, by the address it came back
    // on: a queue left on the device from before is checked first.
    this.signedInNow = null
    this._onDeleted = null
    this._doubted = null
    this._listeners = new Set()
    this._accountListeners = new Set()
    this._revalidating = null
    this._checkingAccounts = null
    this._settling = null // settled()'s promise, while the launch's check is out
    this._tokenKept = false // whether this page's token was in storage as it launched (_leftHere)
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
  /**
   * What to do when `/oauth/session` says an account's data was deleted:
   * `handler(did, { inSession })`, awaited before anything here drops its
   * token, since clearing the device ends with the token.
   */
  onDataDeleted(handler) {
    this._onDeleted = handler
  }
  // A refusal of `/oauth/session`, for the token it was asked about:
  //   'deleted'   the data is gone, and the handler has cleared this device
  //   'replaced'  that token isn't the one kept any more: a sign-in came
  //               between, and the refusal says nothing about it
  //   'ended'     an ordinary end
  async _readRefusal(did, token, data) {
    const kept = this._tokenFor(did)
    if (kept && kept !== token) return 'replaced'
    if (data?.code !== DATA_DELETED) return 'ended'
    try {
      await this._onDeleted?.(did, { inSession: did === this.userDid })
    } catch {}
    return 'deleted'
  }
  // A call was refused for its session. The session itself is asked about
  // once before anyone is asked to sign in: it may have ended because the
  // account's data was deleted on another device. A second refusal with no
  // call going through between is taken at its word.
  _doubtSession(reason) {
    if (this.needsSignIn || this._doubted) return this._setSignIn(reason)
    this._doubted = reason
    this.revalidate().then((s) => {
      if (s.unanswered && !this.needsSignIn && this._doubted) this._setSignIn(reason)
    })
  }
  // A failed backend response as an Error with `status` and `code`. Only a
  // 401 that is about the session ends it: one of the two session codes, or
  // the backend's own `authenticated: false` (spaces/read's session check,
  // tagged FRONTEND_SESSION_INVALID here so the outbox keeps the op). Any
  // other 401 is about that one call (a space credential the authority
  // stopped honouring, an upstream service refusing auth) and leaves the
  // session alone: signing in again couldn't fix it.
  _failure(res, data, fallback) {
    const err = this._refusal(res, data, fallback)
    if (res.status === 401 && SIGN_IN_CODES[err.code]) this._doubtSession(SIGN_IN_CODES[err.code])
    if (err.code === 'SCOPE_MISSING') {
      if (err.base) this._setSignIn('scope')
      else if (err.collection && this.grants) {
        // What we believed was wrong; forget it until the next session check.
        this.grants = { ...this.grants, collections: (this.grants.collections || []).filter((n) => n !== err.collection) }
      }
    }
    return err
  }
  // The same as an Error alone, which says nothing of the session this page is
  // in: what a call made as another account here (agentFor) is refused with.
  _refusal(res, data, fallback) {
    let code = data?.code
    if (res.status === 401 && !SIGN_IN_CODES[code] && data?.authenticated === false) code = 'FRONTEND_SESSION_INVALID'
    const err = new Error(data?.error || fallback)
    err.code = code
    err.status = res.status
    if (data?.limit) err.limit = data.limit
    if (data?.retryAfter) err.retryAfter = data.retryAfter
    if (code === 'SCOPE_MISSING') {
      // `base`: one of the app's own collections, so the grant is out of date
      // and an ordinary sign-in fixes it. Otherwise the caller can offer
      // requestAccess([err.collection]).
      err.collection = data?.collection || null
      err.actions = data?.actions || []
      err.base = data?.base === true
    }
    return err
  }
  // A call went through, so the backend is reachable and the session works:
  // leave offline mode and clear a 'reauth' (the PDS grant came back), and ask
  // about the session again after either, since the last answer said nothing of
  // what the grant covers or where the account's host is. An 'expired' token
  // can't succeed, so it never clears here.
  _noteSuccess() {
    this._doubted = null
    const granted = this.signInReason === 'reauth'
    if (granted) this._setSignIn(null)
    if (this.offline || granted) this.revalidate().catch(() => {})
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
      localStorage.setItem(
        PROFILE_PREFIX + did,
        JSON.stringify({ session: this.session, capabilities: this.capabilities, grants: this.grants, issuer: this.issuer, terms: this.terms, email: this.email }),
      )
    } catch {}
  }
  // A session known to be over is no longer one to open on (initialize): the
  // next launch waits for the answer, and shows the sign-in. A confirmed one
  // writes the profile anew.
  _noteEnded(did) {
    const kept = this._readProfile(did)
    if (!kept) return
    try {
      localStorage.setItem(PROFILE_PREFIX + did, JSON.stringify({ ...kept, ended: true }))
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
    this._useSaved(this._readProfile(this.userDid))
    this.offline = true
    return { authenticated: true, session: this.session, offline: true }
  }
  // The same while the backend is still being asked (`check`): everything that
  // needs its word waits for it (settled).
  _openAhead(saved, check) {
    this._useSaved(saved)
    this.termsAtLaunch = Number.isInteger(this.terms?.accepted) ? this.terms.accepted : null
    this._settling = this._settle(check)
    return { authenticated: true, session: this.session, offline: false }
  }
  _useSaved(cached) {
    const s = cached?.session
    this.session = s && s.did === this.userDid ? s : { did: this.userDid, sub: this.userDid }
    this.capabilities = cached?.capabilities || { spaces: false }
    this.grants = cached?.grants || null
    this.issuer = cached?.issuer || null
    this.terms = cached?.terms || null
    this.email = cached?.email || null
    this.pds = null
    this.agent = this._buildAgent()
    this._writeAccounts(rememberAccount(this._readAccounts(), this.session))
  }

  // ---- a launch that didn't wait for the session check ----
  /**
   * Null once the launch's session check has been answered (at once, for a
   * launch that waited for it), else a promise: true when calls may go (no
   * answer included: they go as an offline launch's do), false when the
   * session is over or the account has left this page. Never rejects.
   */
  settled() {
    return this._settling
  }
  async _settle(check) {
    let s = await this.revalidate(check)
    // Another tab signed in to this account again: that session is the one to
    // ask about.
    for (let i = 0; i < 3 && s.replaced; i++) s = await this.revalidate()
    this._settling = null
    if (!this.sessionToken || s.deleted || this._leftHere()) return false
    if (s.unanswered || s.replaced) {
      this.offline = true
      this._emit()
      return true
    }
    return this.signInReason !== 'expired'
  }
  // What every call that carries the token waits for first. Refused here, it
  // is the backend's own refusal: the outbox keeps its op, as it does then.
  async _afterCheck() {
    if (!this._settling) return
    const did = this.userDid
    const stands = await this._settling
    if (did !== this.userDid || !this.sessionToken) throw new Error('Not authenticated')
    if (!stands) throw Object.assign(new Error('This session has ended'), { code: 'FRONTEND_SESSION_INVALID', status: 401 })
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
    this.issuer = typeof data.issuer === 'string' && data.issuer ? data.issuer : null
    this.pds = data.oauthSessionMissing ? null : hostOf(data.pds)
    this.terms = Number.isInteger(data.terms?.accepted) ? { accepted: data.terms.accepted } : null
    this.email = data.email && typeof data.email === 'object' ? { held: data.email.held === true } : null
    const session = {
      did: u.did,
      sub: u.did,
      handle: u.handle,
      displayName: u.displayName,
      avatar: u.avatar,
    }
    // The same answer again keeps the object, and the list as it is: nothing
    // drawn from either has to be drawn again.
    const news = this.offline || JSON.stringify(session) !== JSON.stringify(this.session)
    if (news) this.session = session
    this.offline = false
    // The token is good but the PDS grant behind it is gone: reads and writes
    // will 401 until the user signs in again, so say so now. A grant short of
    // one of the app's own collections ('scope', said as a write was refused)
    // stays said while the answer still has it short.
    const short = this.signInReason === 'scope' && !!this.grants?.missingAppCollections?.length
    this.needsSignIn = !!data.oauthSessionMissing || short
    this.signInReason = data.oauthSessionMissing ? 'reauth' : short ? 'scope' : null
    this._writeProfile(u.did)
    if (news) this._writeAccounts(rememberAccount(this._readAccounts(), this.session))
    if (!this.agent) this.agent = this._buildAgent()
  }

  // Everything a listener may draw, as text: whether an answer said anything new.
  _said() {
    return JSON.stringify([this.session, this.capabilities, this.grants, this.issuer, this.terms, this.email, this.offline, this.needsSignIn, this.signInReason])
  }

  // GET /oauth/session with a timeout, for this session or another saved
  // `token`. Resolves { res, data } or throws (network error, timeout, or an
  // answer that isn't the backend's, which always says `authenticated`: a
  // hotel's sign-in page must sign nobody out).
  async _checkSession(token = this.sessionToken) {
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
    const timer = ctrl ? setTimeout(() => ctrl.abort(), SESSION_CHECK_TIMEOUT_MS) : null
    try {
      const res = await fetch(`${this.backendUrl}/oauth/session`, {
        headers: { Authorization: `Bearer ${token}` },
        ...(ctrl ? { signal: ctrl.signal } : {}),
      })
      const data = await res.json().catch(() => null)
      if (typeof data?.authenticated !== 'boolean') throw new Error('No answer from the backend')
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
  // Has the account this page is in left the device since the page took its
  // token from there: signed out of in another tab, or erased by one? What is
  // still on its way to this page must then write nothing of it back, in the
  // moment before the page hears of it and goes (deletionStore#mayWrite is the
  // stores' own question). Where no token can be kept there is nothing to go by.
  _leftHere() {
    return this._tokenKept && !this._tokenFor(this.userDid)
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
  // Another account's token only: the active pointer stays where it is.
  _dropToken(did) {
    try {
      if (did) localStorage.removeItem(SESSION_PREFIX + did)
    } catch {}
  }
  // Sessions that ended by themselves: the accounts stay listed, signed out.
  // The list says so before a token goes, so that another tab, finding it
  // gone, knows nobody signed out (deletionStore#takeBack).
  _sessionsOver(dids, list = this._readAccounts()) {
    try {
      writeAccounts(localStorage, dids.reduce((l, did) => markSignedOut(l, did, { ended: true }), list))
    } catch {}
    for (const did of dids) {
      this._dropToken(did)
      this._clearProfile(did)
    }
    this._emitAccounts()
  }
  _setActive(did) {
    try {
      if (did) localStorage.setItem(ACTIVE_DID_KEY, did)
      else localStorage.removeItem(ACTIVE_DID_KEY)
    } catch {}
  }
  // The DIDs this browser holds a token for: the listed accounts', and any
  // stored before the list existed (a second sign-in used to leave the first
  // token behind), found by key.
  _tokenDids(list = this._readAccounts()) {
    const out = new Set()
    for (const e of list) if (this._tokenFor(e.did)) out.add(e.did)
    try {
      for (let i = 0; i < localStorage.length; i++) {
        const k = localStorage.key(i)
        if (k && k.startsWith(SESSION_PREFIX) && localStorage.getItem(k)) out.add(k.slice(SESSION_PREFIX.length))
      }
    } catch {}
    if (this.userDid && this.sessionToken) out.add(this.userDid)
    return out
  }

  // ---- the accounts this device has signed in with ----
  // Is `did` the account the app is in? A session the backend refused at
  // launch keeps userDid (initialize, for its queued writes) but no token:
  // that one is signed out, not current.
  _inSession(did) {
    return !!did && did === this.userDid && !!this.sessionToken
  }
  _readAccounts() {
    try {
      return readAccounts(localStorage)
    } catch {
      return []
    }
  }
  _writeAccounts(list) {
    try {
      writeAccounts(localStorage, list)
    } catch {}
    this._emitAccounts()
  }
  _emitAccounts() {
    const list = this.accounts()
    this._accountListeners.forEach((fn) => {
      try {
        fn(list)
      } catch {}
    })
  }
  /** Subscribe to the account list changing. Returns an unsubscribe. */
  onAccountsChange(fn) {
    this._accountListeners.add(fn)
    return () => this._accountListeners.delete(fn)
  }

  /**
   * The accounts this device has signed in with, newest first:
   * `{ did, handle, displayName, avatar, lastUsed, signedOut?, ended?,
   * signedIn, active }`. `signedIn` is whether this browser holds its token (and it
   * wasn't marked signed out); `active` is the one the app is in. A token
   * found with no entry (from before the list) is listed with what its
   * cached profile knows, until checkAccounts() asks about it.
   */
  accounts() {
    let list = this._readAccounts()
    const tokens = this._tokenDids(list)
    const listed = new Set(list.map((e) => e.did))
    const found = [...tokens].filter((d) => !listed.has(d)).map((d) => ({ ...(this._readProfile(d)?.session || {}), did: d, lastUsed: 0 }))
    if (found.length) list = sortAccounts([...list, ...found])
    return list.map((e) => ({
      ...e,
      signedIn: tokens.has(e.did) && !e.signedOut,
      active: this._inSession(e.did),
    }))
  }

  /**
   * Move the app to another account signed in on this device. Asks the
   * backend about its token first: `{ ok: true }` (the pointer moved; the
   * caller reloads), `{ ok: true, offline: true }` (no answer: it moved, and
   * the app launches offline on that account's snapshot, as a cold offline
   * launch does), `{ ok: false, reason: 'signed-out' }` (the session ended:
   * it is marked signed out) or `{ ok: false, reason: 'reauth' }` (the token
   * is good but the PDS grant behind it is gone: sign in at its host).
   */
  async switchTo(did) {
    if (!did) return { ok: false, reason: 'signed-out' }
    if (did === this.userDid && this.sessionToken) return { ok: true, same: true }
    const token = this._tokenFor(did)
    if (!token) {
      this._writeAccounts(markSignedOut(this._readAccounts(), did))
      return { ok: false, reason: 'signed-out' }
    }
    let res
    let data
    try {
      if (typeof navigator !== 'undefined' && navigator.onLine === false) throw new Error('offline')
      ;({ res, data } = await this._checkSession(token))
    } catch {
      res = null
    }
    // Signed out of, or signed in to again, in another tab meanwhile.
    if (this._tokenFor(did) !== token) return this.switchTo(did)
    if (!res || isTransientStatus(res.status)) {
      this._setActive(did)
      return { ok: true, offline: true }
    }
    if (!res.ok || !data.authenticated) {
      const why = await this._readRefusal(did, token, data)
      if (why === 'deleted') return { ok: false, reason: 'deleted' }
      if (why === 'replaced') return this.switchTo(did)
      this._sessionsOver([did])
      return { ok: false, reason: 'signed-out' }
    }
    if (data.user?.did && data.user.did !== did) return { ok: false, reason: 'signed-out' }
    this._writeAccounts(rememberAccount(this._readAccounts(), data.user || { did }))
    if (data.oauthSessionMissing) return { ok: false, reason: 'reauth' }
    this._setActive(did)
    return { ok: true }
  }

  /**
   * Ask the backend about every other token this browser holds, so the
   * list says which are still signed in. A refused one is dropped and marked
   * signed out; an answer refreshes its name and face; no answer leaves it as
   * it was. Resolves the list.
   */
  checkAccounts() {
    if (!this.backendUrl) return Promise.resolve(this.accounts())
    if (this._checkingAccounts) return this._checkingAccounts
    this._checkingAccounts = (async () => {
      try {
        const list = this._readAccounts()
        const others = [...this._tokenDids(list)].filter((d) => d !== this.userDid)
        const answers = await Promise.all(
          others.map(async (d) => {
            try {
              const token = this._tokenFor(d)
              const { res, data } = await this._checkSession(token)
              if (isTransientStatus(res.status)) return null
              if ((!res.ok || !data.authenticated) && (await this._readRefusal(d, token, data)) !== 'ended') return null
              return { did: d, token, ok: res.ok && !!data.authenticated && (!data.user?.did || data.user.did === d), user: data.user }
            } catch {
              return null
            }
          }),
        )
        let next = this._readAccounts()
        let changed = false
        const over = []
        for (const a of answers) {
          // One signed out of, forgotten or signed in to again meanwhile isn't
          // the one the answer is about.
          if (!a || this._tokenFor(a.did) !== a.token) continue
          const old = next.find((e) => e.did === a.did)
          if (a.ok) {
            // Keep when it was last used: a check is not a visit.
            next = rememberAccount(next, { ...(a.user || {}), did: a.did }, old?.lastUsed || 0)
          } else {
            over.push(a.did)
          }
          changed = true
        }
        if (changed) this._sessionsOver(over, next)
      } finally {
        this._checkingAccounts = null
      }
      return this.accounts()
    })()
    return this._checkingAccounts
  }

  /**
   * End another account's session on this device (not the one the app is
   * in: signOut() is for that). Best effort on the backend, then its token
   * and cached profile go and it stays listed as signed out.
   */
  async signOutAccount(did) {
    if (!did || this._inSession(did)) return
    const token = this._tokenFor(did)
    if (token && this.backendUrl) {
      try {
        await fetch(`${this.backendUrl}/oauth/logout`, { method: 'POST', headers: { Authorization: `Bearer ${token}` } })
      } catch {}
    }
    this._dropToken(did)
    this._clearProfile(did)
    this._writeAccounts(markSignedOut(this._readAccounts(), did))
  }

  /**
   * Fresher public faces for listed accounts (`profiles`: `{ [did]: {
   * handle, displayName, avatar } }`, from the public AppView).
   */
  updateProfiles(profiles) {
    if (!profiles || !Object.keys(profiles).length) return
    this._writeAccounts(refreshAccounts(this._readAccounts(), profiles))
  }

  /**
   * The app isn't in `did` any more, though its token is still kept (the rest
   * of it is being cleared from this device, which can fail, and the token is
   * what makes the next launch try again): it is listed as signed out, and
   * the pointer moves on to the next account signed in here.
   * Resolves that account's DID, or null.
   */
  leaveAccount(did) {
    if (!did) return null
    const list = this._readAccounts()
    let active = null
    try {
      active = localStorage.getItem(ACTIVE_DID_KEY)
    } catch {}
    const next = nextAccountAfter(this.accounts(), did, this._tokenDids(list))
    if (active === did) this._setActive(next?.did || null)
    this._writeAccounts(markSignedOut(list, did))
    return next?.did || null
  }

  /**
   * The last of an account on this device: its token, its cached profile and
   * its entry in the list. No call to `/oauth/logout`: its session has ended.
   * False when storage wouldn't let go of them.
   */
  eraseAccount(did) {
    if (!did) return false
    if (did === this.userDid) {
      this.sessionToken = null
      this.userDid = null
      this.session = null
      this.agent = null
      this.capabilities = { spaces: false }
      this.grants = null
      this.issuer = null
      this.pds = null
      this.terms = null
      this.email = null
      this.termsAtLaunch = null
      this.offline = false
      this.needsSignIn = false
      this.signInReason = null
    }
    let active = null
    try {
      active = localStorage.getItem(ACTIVE_DID_KEY)
    } catch {}
    // The token last: a page closed before then has it asked about again.
    this._clearProfile(did)
    this._writeAccounts(forgetAccountEntry(this._readAccounts(), did))
    if (active === did) this._setActive(nextAccountAfter(this._readAccounts(), did, this._tokenDids())?.did || null)
    this._dropToken(did)
    this._emit()
    try {
      return !localStorage.getItem(SESSION_PREFIX + did) && !localStorage.getItem(PROFILE_PREFIX + did) && !this._readAccounts().some((e) => e.did === did)
    } catch {
      return false
    }
  }

  /** Take a signed-out account off this device's list. One still signed in is kept. */
  forgetAccount(did) {
    if (!did || this._inSession(did) || this._tokenFor(did)) return false
    this._clearProfile(did)
    this._writeAccounts(forgetAccountEntry(this._readAccounts(), did))
    return true
  }

  /** Who signing out of the account you're in carries on as: another signed in here, or null. */
  nextAccount() {
    const list = this.accounts()
    return nextAccountAfter(list, this.userDid, this._tokenDids(list))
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
   *
   * `ahead(did, saved)` resolves true when the app can open as `did` on what
   * this device holds, `saved` being its last confirmed profile. Then this
   * doesn't wait for the backend's answer, unless that came first; settled()
   * says when it has come. Never with something of a sign-in on the address,
   * nor on a session already known to be over.
   */
  async initialize({ ahead } = {}) {
    if (!this.backendUrl) {
      this.authError = 'VITE_BACKEND_URL is not set.'
      return { authenticated: false, session: null }
    }

    // 1. Consume a callback redirect if present: only one this browser
    // asked for. Anything else carrying a token is dropped unread.
    let returning = true
    try {
      const url = new URL(window.location.href)
      const trip = readCallbackQuery(url.search)
      returning = trip.found
      if (trip.error) this.authError = trip.error
      const ours = !!trip.signin && this._claimSignIn(trip.signin)
      if (ours && trip.error) this.signInFailed = trip.error
      if (ours && trip.session && trip.did) {
        this._setToken(trip.did, trip.session)
        this.sessionToken = trip.session
        this.userDid = trip.did
        this.signedInNow = trip.did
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
    this._tokenKept = this._tokenFor(this.userDid) === this.sessionToken
    // Signed out of in another tab, or erased by one, before this launch was
    // through: nothing of it is put back, and the page opens as whoever this
    // device opens as now.
    const startOver = () => {
      this.sessionToken = null
      this.userDid = null
      this.signedInNow = null
      return this.initialize({ ahead })
    }

    // 3. Validate with the backend and hydrate the profile. Only a definite
    // answer signs out; no answer (offline, a timeout, a 5xx) launches offline
    // on the saved session, so the snapshot paints and writes queue.
    if (typeof navigator !== 'undefined' && navigator.onLine === false) return this._enterOffline()
    const check = this._checkSession()
    if (ahead && !returning) {
      const saved = this._readProfile(this.userDid)
      if (saved?.session?.did === this.userDid && !saved.ended) {
        const answered = check.then(
          () => false,
          () => false,
        )
        const here = ahead(this.userDid, saved).then(
          (yes) => yes || answered,
          () => answered,
        )
        const opens = await Promise.race([answered, here])
        if (this._leftHere()) return startOver()
        if (opens) return this._openAhead(saved, check)
      }
    }
    const { res, data } = await check.catch(() => ({}))
    if (this._leftHere()) return startOver()
    if (!res || isTransientStatus(res.status)) return this._enterOffline()
    if (!res.ok || !data.authenticated) {
      const why = await this._readRefusal(this.userDid, this.sessionToken, data)
      if (why === 'deleted') {
        this.sessionToken = null
        this.session = null
        return { authenticated: false, session: null, deleted: true }
      }
      if (why === 'replaced') {
        // Another tab signed in meanwhile: its token is the one to ask about.
        this.sessionToken = this._tokenFor(this.userDid)
        return this.initialize()
      }
      // The backend doesn't know this token (401), or said plainly that it's
      // not signed in: the session is over. Queued writes stay in the outbox,
      // keyed by DID, and drain when this account signs in again. It stays
      // on the device's list, signed out, so signing back in is one press.
      this._sessionsOver([this.userDid])
      this._setActive(null)
      this.sessionToken = null
      this.session = null
      return { authenticated: false, session: null }
    }
    this._applySession(data)
    this.termsAtLaunch = this.capabilities.terms === true && this.terms ? this.terms.accepted : null
    // A `?error=` in the URL describes the sign-in that just finished. If we
    // are signed in anyway — the backend replayed a duplicate callback, or a
    // good token was already in storage — that error is stale, and printing
    // it over a working session would be a lie.
    this.authError = null
    this.signInFailed = null
    return { authenticated: true, session: this.session, offline: false }
  }

  /**
   * Ask the backend about the saved session again: after an offline launch,
   * when the network comes back, or when the app returns to the foreground.
   * Never signs out: a dead session sets `needsSignIn` ('expired') and keeps
   * the token, the agent and the queue, so the shell can ask the user to sign
   * in again without losing anything. Resolves the status (see getStatus).
   * `check`: the launch's own, already out (_settle).
   */
  revalidate(check) {
    if (!this.sessionToken || !this.backendUrl) return Promise.resolve(this.getStatus())
    if (this._revalidating) return this._revalidating
    this._revalidating = (async () => {
      const did = this.userDid
      const token = this.sessionToken
      try {
        const { res, data } = await (check || this._checkSession())
        if (isTransientStatus(res.status)) return { ...this.getStatus(), unanswered: true }
        // Signed out, or erased, while it was asked, here or in another tab:
        // nothing of it is put back.
        if (did !== this.userDid || token !== this.sessionToken || this._leftHere()) return this.getStatus()
        const before = this._said()
        // A token that is someone else's is no session of this account's, whose
        // page is up and whose changes wait to be sent.
        if (res.ok && data.authenticated && (!data.user?.did || data.user.did === did)) {
          this._applySession(data)
        } else {
          const why = await this._readRefusal(did, token, data)
          this.pds = null // that session's
          if (why === 'deleted') return { ...this.getStatus(), deleted: true }
          if (why === 'replaced') {
            // Another tab signed in to this account again: carry on with that.
            this.sessionToken = this._tokenFor(did)
            this._doubted = null
            return { ...this.getStatus(), replaced: true }
          }
          this.offline = false
          this.needsSignIn = true
          this.signInReason = SIGN_IN_CODES[data.code] || 'expired'
          this._noteEnded(did)
        }
        if (this._said() !== before) this._emit()
      } catch {
        // Still no answer: stay as we are.
        return { ...this.getStatus(), unanswered: true }
      } finally {
        this._revalidating = null
      }
      return this.getStatus()
    })()
    return this._revalidating
  }

  /**
   * For a load that read the repo straight from `pds`, which a session that
   * has ended doesn't stop: does this one still stand, and is that still its
   * host? The backend is asked once. Refused, it is over (the shell then says
   * so, or the account's data was deleted and is cleared from here), and what
   * was read is not to be applied: an account emptied elsewhere would read as
   * one with nothing in it. No answer is not a refusal.
   */
  async _sessionStands(did, pds) {
    let s = await this.revalidate()
    const newer = !!s.replaced
    if (newer) s = await this.revalidate() // another tab signed in again: ask about that one
    if (did !== this.userDid || !this.sessionToken || s.deleted || s.replaced || this._leftHere()) return false
    if (s.unanswered) return !newer
    if (this.signInReason === 'expired' || this.signInReason === 'reauth') return false
    // An answer with no address in it says nothing against the one it gave before.
    return this.pds === pds || (!this.pds && !newer)
  }

  /**
   * The backend's answer about this session now, never a cached one:
   * `{ capabilities, grants, issuer, … }`, or null when it gave none, or the
   * session is over (the shell then says so, as after revalidate). What
   * Delete account asks before it begins.
   */
  async askSession() {
    if (this._settling) await this._settling
    if (!this.sessionToken || !this.backendUrl) return null
    const did = this.userDid
    try {
      const { res, data } = await this._checkSession()
      if (did !== this.userDid || this._leftHere() || isTransientStatus(res.status)) return null
      if (!res.ok || !data.authenticated) {
        await this.revalidate()
        return null
      }
      if (data.user?.did !== did) return null
      this._applySession(data)
      this._emit()
      return data
    } catch {
      return null
    }
  }

  /**
   * Delete what our server keeps under `did`, this session's account
   * (backend/api/account/delete.js; account-deletion.md §9.1). Resolves its
   * answer, `{ again, recordsLeft, support }`; anything else rejects with an
   * Error carrying `status` (0 for none, or for an answer that isn't one),
   * `code`, `collections` and `reason`.
   */
  async deleteAccount({ did, recordsKept = false } = {}) {
    if (this._settling) await this._afterCheck()
    if (!this.sessionToken || !did) throw new Error('Not authenticated')
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
    const timer = ctrl ? setTimeout(() => ctrl.abort(), DELETE_TIMEOUT_MS) : null
    try {
      const res = await fetch(`${this.backendUrl}/account/delete`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${this.sessionToken}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ did, ...(recordsKept ? { recordsKept: true } : {}) }),
        ...(ctrl ? { signal: ctrl.signal } : {}),
      })
      const data = await res.json().catch(() => null)
      if (res.ok && data?.success === true) return data
      const err = this._failure(res, data, `Couldn’t delete (${res.status})`)
      // A 200 that isn't ours (a proxy's page) is no answer.
      if (res.ok) err.status = 0
      err.collections = data?.collections || []
      err.reason = data?.reason || null
      throw err
    } finally {
      if (timer) clearTimeout(timer)
    }
  }

  // ---- accepting the terms (D-40) ----

  // A JSON call to one of the backend's /account endpoints, as this session.
  // Resolves its answer; rejects with an Error carrying `status` (0 for no
  // answer, or one that isn't the backend's) and `code`.
  async _account(path, { method = 'GET', body } = {}) {
    if (this._settling) await this._afterCheck()
    if (!this.sessionToken || !this.backendUrl) throw Object.assign(new Error('Not authenticated'), { status: 0 })
    const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
    const timer = ctrl ? setTimeout(() => ctrl.abort(), ACCOUNT_TIMEOUT_MS) : null
    try {
      const res = await fetch(`${this.backendUrl}${path}`, {
        method,
        headers: { Authorization: `Bearer ${this.sessionToken}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
        ...(body ? { body: JSON.stringify(body) } : {}),
        ...(ctrl ? { signal: ctrl.signal } : {}),
      })
      const data = await res.json().catch(() => null)
      if (res.ok && data?.success === true) return data
      const err = this._failure(res, data, `No answer (${res.status})`)
      if (res.ok) err.status = 0
      throw err
    } catch (e) {
      // No answer at all (offline, a timeout): status 0, as a page that isn't ours.
      throw typeof e?.status === 'number' ? e : Object.assign(new Error(e?.message || 'No answer'), { status: 0 })
    } finally {
      if (timer) clearTimeout(timer)
    }
  }

  /**
   * Keep that this account accepted the terms as the app showed them
   * (backend/api/account/terms.js): `version` and `policyDate` are the app's
   * own (constants/legal.js); `news: true` is the newsletter's tick, which
   * the backend turns on where it keeps an address for the account. Resolves
   * the newest version now kept, and the gate's copy moves with it; rejects
   * as `_account` does, with nothing changed.
   */
  async acceptTerms({ version, policyDate, news } = {}) {
    const did = this.userDid
    const data = await this._account('/account/terms', {
      method: 'POST',
      body: { version, policyDate, client: 'web', ...(news === true ? { news: true } : {}) },
    })
    const accepted = Number.isInteger(data.accepted) ? data.accepted : version
    if (did !== this.userDid || this._leftHere()) return accepted
    this.terms = { accepted }
    this.termsAtLaunch = accepted
    this._writeProfile(did)
    this._emit()
    return accepted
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

  /**
   * Revoke on the backend (best effort) and clear local state. The account
   * stays listed, signed out; when another is signed in on this device the
   * active pointer moves to it, so the reload carries on as that account.
   * Resolves `{ next }`: its DID, or null.
   */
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
    const next = this.nextAccount()
    const session = this.session
    this._clearToken(did)
    this._clearProfile(did)
    this._setActive(next?.did || null)
    this.sessionToken = null
    this.userDid = null
    this.session = null
    this.agent = null
    this.capabilities = { spaces: false }
    this.grants = null
    this.issuer = null
    this.pds = null
    this.terms = null
    this.email = null
    this.termsAtLaunch = null
    this.offline = false
    this.needsSignIn = false
    this.signInReason = null
    if (did) {
      const list = this._readAccounts()
      const listed = list.some((e) => e.did === did) || !session ? list : rememberAccount(list, session)
      this._writeAccounts(markSignedOut(listed, did))
    }
    this._emit()
    return { next: next?.did || null }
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
    if (this._settling) await this._afterCheck()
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
    if (data.already || !data.authUrl) {
      // Given in another tab or on another device: what this page holds of
      // the grant is behind, and hasWriteAccess answers from it.
      await this.revalidate()
      return { already: true }
    }
    window.location.href = data.authUrl
    return { redirecting: true }
  }

  /**
   * Transport for one XRPC call through the backend proxy.
   * @param {'GET'|'POST'} httpMethod  whether the XRPC method is a query or procedure
   * @param {string} xrpcMethod        the NSID (X-XRPC-Method)
   * @param {object} params            query params (GET)
   * @param {object} body             request body (POST)
   * @param {object} [opts]            { atprotoProxy, whole }: `whole` resolves
   *   { data, limit }, `limit` where the host's own limit on writes stands
   *   ({ limit, remaining, resetIn }), when it said. `as`: the DID of another
   *   account signed in on this device to make the call as (agentFor)
   */
  async proxyCall(httpMethod, xrpcMethod, params = {}, body = null, opts = {}) {
    if (this._settling) await this._afterCheck()
    const token = opts.as ? this._tokenOfOther(opts.as) : this.sessionToken
    if (!token) throw new Error('Not authenticated')
    const headers = {
      Authorization: `Bearer ${token}`,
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
    if (!res.ok || data.success === false) {
      const said = `Proxy call failed (${res.status})`
      throw opts.as ? this._refusal(res, data, said) : this._failure(res, data, said)
    }
    // A page in the backend's place (a hotel's sign-in) is no answer to a batch of deletes.
    if (opts.whole && data.success !== true) throw new Error('No answer from the backend')
    if (!opts.as) this._noteSuccess()
    return opts.whole ? { data: data.data, limit: data.limit || null } : data.data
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
    if (this._settling) await this._afterCheck()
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

  // ---- Atmosphere Groups (backend/api/groups/[action].js, docs/GROUPS.md) ----

  /** One call to /groups/<action>: query params for a GET, a JSON body for a POST. */
  async _groups(httpMethod, action, { query, body } = {}) {
    if (this._settling) await this._afterCheck()
    if (!this.sessionToken) throw new Error('Not authenticated')
    let url = `${this.backendUrl}/groups/${action}`
    const init = { method: httpMethod, headers: { Authorization: `Bearer ${this.sessionToken}` } }
    if (query) {
      const qs = new URLSearchParams(Object.entries(query).filter(([, v]) => v != null && v !== '')).toString()
      if (qs) url += `?${qs}`
    }
    if (body) {
      init.headers['Content-Type'] = 'application/json'
      init.body = JSON.stringify(body)
    }
    const res = await fetch(url, init)
    const data = await res.json().catch(() => ({}))
    if (!res.ok || data.success === false) throw this._failure(res, data, `Group call failed (${res.status})`)
    this._noteSuccess()
    return data.data
  }

  /** Register the backend for this person's inbox, so a group's invite can arrive as a push: { registered, reason }. */
  groupInviteNotify() {
    return this._groups('POST', 'notify', { body: {} })
  }

  /** The group host New group starts groups on: { url, host, did, domains } (url null: none). */
  groupHost() {
    return this._groups('GET', 'host')
  }

  /** Whether this person may start a group there now, and how far along they are (D-73, utils/groupRoom.js). */
  groupRoom() {
    return this._groups('GET', 'room')
  }

  /** Whether a new group there could have this address (a whole handle): { state: 'free' | 'taken' | 'refused', kept? }. */
  groupAddress(handle) {
    return this._groups('GET', 'address', { query: { handle } })
  }

  /** A group named by handle or DID: { did, handle, host, hostDid }. */
  resolveGroup(group) {
    return this._groups('GET', 'resolve', { query: { group } })
  }

  /**
   * Sign the app in AS a group: off to the group host, which asks the person
   * to approve and sends them back to `returnTo` with `group-signin=done`
   * (or `failed` and `error`).
   */
  async groupSignIn(group, returnTo = typeof window !== 'undefined' ? window.location.href : undefined) {
    const { authUrl } = await this._groups('GET', 'login', { query: { group, redirect_uri: returnTo } })
    if (typeof window !== 'undefined' && authUrl) window.location.assign(authUrl)
    return authUrl
  }

  /** This person's session for the group: { signedIn, scope }. */
  groupSession(group) {
    return this._groups('GET', 'session', { query: { group } })
  }

  groupSignOut(group) {
    return this._groups('POST', 'logout', { body: { group } })
  }

  /** One XRPC call as the group, with this person's group session. Rejects with code GROUP_SESSION_MISSING without one. */
  asGroup(group, method, { params, input } = {}) {
    return this._groups('POST', 'act', { body: { group, method, ...(params ? { params } : {}), ...(input ? { input } : {}) } })
  }

  /** One of this person's own calls to a group's host (requestJoin, leaveGroup, …), signed by their PDS. */
  groupRpc(method, { group, input, params } = {}) {
    return this._groups('POST', 'rpc', { body: { method, ...(group ? { group } : {}), ...(input ? { input } : {}), ...(params ? { params } : {}) } })
  }

  /** Upload an image as the group (its picture). Resolves { blob }. */
  async uploadGroupBlob(group, bytes, encoding) {
    let binary = ''
    const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes)
    for (let i = 0; i < arr.length; i++) binary += String.fromCharCode(arr[i])
    return this._groups('POST', 'upload', { body: { group, blob: btoa(binary), encoding } })
  }

  /** An image in a group's space, read as this person, as an object URL. */
  async groupBlobUrl(space, repo, cid) {
    return URL.createObjectURL(await this.spaceBlob(space, repo, cid, 'groups'))
  }

  /** An image a record in a space holds (a photo on a private entry), read as this person. Resolves the Blob. */
  async spaceBlob(space, repo, cid, from = 'spaces') {
    if (this._settling) await this._afterCheck()
    if (!this.sessionToken) throw new Error('Not authenticated')
    const qs = new URLSearchParams({ space, repo, cid }).toString()
    const res = await fetch(`${this.backendUrl}/${from}/blob?${qs}`, { headers: { Authorization: `Bearer ${this.sessionToken}` } })
    if (!res.ok) {
      const data = await res.json().catch(() => ({}))
      throw this._failure(res, data, `Image failed (${res.status})`)
    }
    return res.blob()
  }

  // `bytes`: a Blob, or what one holds. A picture is the request's body as
  // it is. A backend that can't read one fails without saying what it was
  // given (`form`, backend/api/oauth/upload-blob.js): it gets the picture
  // once more, in base64 in JSON, a third longer, and the next ones so too.
  // `as` is proxyCall's.
  async _uploadBlob(bytes, opts = {}) {
    if (this._settling) await this._afterCheck()
    const token = opts.as ? this._tokenOfOther(opts.as) : this.sessionToken
    const encoding = opts.encoding || 'application/octet-stream'
    const send = async (type, body) => {
      const res = await fetch(`${this.backendUrl}/oauth/upload-blob`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': type,
        },
        body,
      })
      return [res, await res.json().catch(() => ({}))]
    }
    const asItIs = /^image\//i.test(encoding) && !this._picturesInJson
    let [res, data] = asItIs ? await send(encoding, bytes) : []
    if (!asItIs || ((res.status === 400 || res.status >= 500) && data.form !== 'bytes')) {
      if (asItIs) this._picturesInJson = true
      let binary = ''
      const arr = new Uint8Array(bytes instanceof Blob ? await bytes.arrayBuffer() : bytes)
      for (let i = 0; i < arr.length; i++) binary += String.fromCharCode(arr[i])
      ;[res, data] = await send('application/json', JSON.stringify({ blob: btoa(binary), encoding }))
    }
    if (!res.ok || data.success === false) throw opts.as ? this._refusal(res, data, 'uploadBlob failed') : this._failure(res, data, 'uploadBlob failed')
    return { data: data.data }
  }

  // The token of another account signed in here, read as the call is made: it
  // may have been signed out of in another tab since.
  _tokenOfOther(did) {
    const token = this._tokenFor(did)
    if (!token) throw Object.assign(new Error('That account is signed out here'), { code: 'FRONTEND_SESSION_INVALID', status: 401 })
    return token
  }

  /**
   * An agent for an account signed in on this device: the page's own for the
   * account in use, else a small one that writes records and pictures as that
   * account, with its own session, or null where it isn't signed in here. Its
   * refusals are only its own: they never end the session in use, and the
   * ones about a sign-in are about that account's. The app's news is published
   * through it (src/state/newsWriter.js, D-68).
   */
  agentFor(did) {
    if (!did) return null
    if (did === this.userDid && this.sessionToken) return this.agent
    if (!this._tokenFor(did)) return null
    const call = (method, params) => this.proxyCall('POST', method, {}, params, { as: did }).then((data) => ({ data }))
    return {
      com: {
        atproto: {
          repo: {
            putRecord: (params) => call('com.atproto.repo.putRecord', params),
            deleteRecord: (params) => call('com.atproto.repo.deleteRecord', params),
          },
        },
      },
      uploadBlob: (bytes, opts = {}) => this._uploadBlob(bytes, { ...opts, as: did }),
    }
  }

  /** An object shaped like an @atproto/api Agent for the calls this app makes. */
  _buildAgent() {
    const self = this
    const wrap = (p) => p.then((data) => ({ data }))
    const agent = {
      // For one load of this account's own public records: read straight from
      // its host while its address is known (src/services/ownRepo.js), else
      // this agent. Offline it never is, so the first call through the
      // backend is still what ends that (_noteSuccess).
      // While the launch's check is out that address isn't known yet: its
      // reads wait for it, and then go the same way.
      ownReads: () => {
        const { userDid: did, pds } = self
        if (self._settling) return readsWhenKnown(() => self._afterCheck().then(agent.ownReads))
        if (!did || !pds) return agent
        return ownRepoReader({
          did,
          pds,
          proxied: agent.com.atproto.repo,
          signedIn: () => self.userDid === did && !!self.sessionToken,
          sessionStands: () => self._sessionStands(did, pds),
        })
      },
      settled: () => self.settled(),
      com: {
        atproto: {
          repo: {
            createRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.repo.createRecord', {}, params)),
            putRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.repo.putRecord', {}, params)),
            deleteRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.repo.deleteRecord', {}, params)),
            // Resolves { data, limit }: Delete account paces itself by it.
            applyWrites: (params) => self.proxyCall('POST', 'com.atproto.repo.applyWrites', {}, params, { whole: true }),
            getRecord: (params) => wrap(self.proxyCall('GET', 'com.atproto.repo.getRecord', params)),
            listRecords: (params) => wrap(self.proxyCall('GET', 'com.atproto.repo.listRecords', params)),
            // describeRepo lists the collections present in a repo — used to
            // suggest lexicons the user can auto-track (connectionService).
            describeRepo: (params) => wrap(self.proxyCall('GET', 'com.atproto.repo.describeRepo', params)),
          },
          // atproto Spaces (permissioned data). Same shape as `repo` above, plus
          // a `space` URI on every call, and the spaces themselves (create,
          // update, delete, describe). These reach the PDS through the same
          // proxy; the backend passes them through raw because the SDK it pins
          // predates Spaces (see backend/lib/spaces.js).
          space: {
            createRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.createRecord', {}, params)),
            putRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.putRecord', {}, params)),
            deleteRecord: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.deleteRecord', {}, params)),
            getRecord: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.getRecord', params)),
            listRecords: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.listRecords', params)),
            listSpaces: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.listSpaces', params)),
            createSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.createSpace', {}, params)),
            updateSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.updateSpace', {}, params)),
            deleteSpace: (params) => wrap(self.proxyCall('POST', 'com.atproto.space.deleteSpace', {}, params)),
            getSpace: (params) => wrap(self.proxyCall('GET', 'com.atproto.space.getSpace', params)),
          },
          // A member-list space's members (the `memberspace` baseline policy),
          // for spaces this account is the authority of.
          memberspace: {
            putMembers: (params) => wrap(self.proxyCall('POST', 'com.atproto.memberspace.putMembers', {}, params)),
            removeMembers: (params) => wrap(self.proxyCall('POST', 'com.atproto.memberspace.removeMembers', {}, params)),
            listMembers: (params) => wrap(self.proxyCall('GET', 'com.atproto.memberspace.listMembers', params)),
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
      uploadBlob: (bytes, opts) => self._uploadBlob(bytes, opts),
    }
    return agent
  }
}

export default BackendOAuthClient
