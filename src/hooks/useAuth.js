// Global-singleton auth hook. One client + one shared state across the app.
// Picks the OAuth client by VITE_USE_BACKEND_OAUTH (only the BFF client ships
// today; a browser client can slot in behind the same flag later — callers only
// ever touch oauthClient.agent.* so nothing downstream changes).
//
// Beyond signed in / signed out, two flags the shell shows (neither drops the
// offline outbox; see oauth-client-backend.js):
//   - `offline`: signed in on the saved session because the backend couldn't
//     be reached at launch. Rechecked when the network or the app comes back.
//   - `needsSignIn` (+ `signInReason` 'expired' | 'reauth'): the session is
//     over. Writes keep queuing; prompt `login(session.handle || session.did)`.
//
// `capabilities` is what this session's sign-in covers with atproto Spaces
// (oauth-client-backend.js#normalizeCapabilities: spaces, spaceTypes,
// groups, …); when a new answer from the backend changes it, the spaces store
// checks again.
import { useEffect, useState } from 'react'
import { BackendOAuthClient, normalizeCapabilities, readCallbackQuery } from '../../oauth-client-backend.js'
import { holdLoadsUntil, resetTrackers, settleLocalClock } from '../state/trackerStore.js'
import { resetSpaces, refreshSpaces } from '../state/spaceStore.js'
import { settleDeviceSignOut } from '../state/checkinDevice.js'
import { pushToast } from '../state/toastStore.js'

const useBackend = import.meta.env.VITE_USE_BACKEND_OAUTH !== 'false'

const SESSION_HINT = 'tracker-had-session'

// Synchronous hint (from a prior successful auth) so the UI can boot straight
// into the app chrome instead of a blank splash before the async session check
// resolves. Not a security signal — purely a loading-state optimization.
export function hadSession() {
  try {
    return localStorage.getItem(SESSION_HINT) === '1'
  } catch {
    return false
  }
}

function rememberSession(authed) {
  try {
    if (authed) localStorage.setItem(SESSION_HINT, '1')
    else localStorage.removeItem(SESSION_HINT)
  } catch {}
}

let _client = null
let _state = {
  isReady: false,
  isAuthenticated: false,
  session: null,
  authError: null,
  offline: false,
  needsSignIn: false,
  signInReason: null,
  capabilities: null,
}
let _initPromise = null
let _watching = false
const _subs = new Set()

function setState(patch) {
  _state = { ..._state, ...patch }
  _subs.forEach((fn) => fn(_state))
}

function getClient() {
  if (!_client) {
    if (!useBackend) {
      console.warn('[auth] VITE_USE_BACKEND_OAUTH=false but only the backend client ships; using it anyway.')
    }
    _client = new BackendOAuthClient()
  }
  return _client
}

// Mirror the client's offline / needs-sign-in flags, and recheck an offline
// session when the network or the app comes back. Attached once.
function watchClient(client) {
  if (_watching) return
  _watching = true
  client.onChange((s) => {
    if (!_state.isAuthenticated) return
    const wasOffline = _state.offline
    const capsChanged = !!s.capabilities && JSON.stringify(s.capabilities) !== JSON.stringify(_state.capabilities)
    setState({ offline: s.offline, needsSignIn: s.needsSignIn, signInReason: s.signInReason, session: s.session || _state.session, capabilities: s.capabilities || _state.capabilities })
    // Back from an offline launch: the spaces probe ran without the backend
    // (or on cached capabilities), so ask again now that it can answer. The
    // same when the backend's word on this session's grant changed.
    if ((wasOffline && !s.offline) || capsChanged) refreshSpaces().catch(() => {})
  })
  if (typeof window === 'undefined') return
  const recheck = () => {
    if (_state.isAuthenticated && _state.offline) client.revalidate().catch(() => {})
  }
  window.addEventListener('online', recheck)
  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') recheck()
    })
  }
}

// ---- the snapshot before the session's answer ----
// A device signed in before (a saved session and the profile it last
// confirmed) is taken as signed in at once, on that profile and its
// capabilities, as an offline launch is: the app and its snapshot paint
// while /oauth/session answers, rather than after. Nothing is read or
// written meanwhile (trackerStore#holdLoadsUntil): the answer lets the
// loads go, or, when the session is over, signs out and resets what was
// painted. Never for a sign-in coming back (?session=, ?error=), offline
// (initialize answers at once then), or without a confirmed profile.
function signInEarly(client, trip) {
  if (trip || client.offline || client.session || !client.sessionToken || !client.userDid) return null
  if (typeof navigator !== 'undefined' && navigator.onLine === false) return null
  const cached = typeof client._readProfile === 'function' ? client._readProfile(client.userDid) : null
  const session = cached?.session
  if (!session || session.did !== client.userDid || typeof client._buildAgent !== 'function') return null
  let answer
  const answered = new Promise((resolve) => (answer = resolve))
  holdLoadsUntil(answered)
  const capabilities = normalizeCapabilities(cached.capabilities)
  client.capabilities = capabilities
  if (!client.agent) client.agent = client._buildAgent()
  setState({ isReady: true, isAuthenticated: true, session, authError: null, offline: false, needsSignIn: false, signInReason: null, capabilities })
  return { answer, capabilities }
}
// The session's answer, after an early sign-in: go on, or undo it.
function settleEarly(early, authenticated, client) {
  early.answer(!!authenticated)
  if (!authenticated) {
    resetTrackers()
    resetSpaces()
    return
  }
  // The spaces store probed on the profile's capabilities; ask again when
  // the backend's word on this session's grant differs.
  if (JSON.stringify(client.capabilities) !== JSON.stringify(early.capabilities)) refreshSpaces().catch(() => {})
}

async function ensureInit() {
  if (_initPromise) return _initPromise
  _initPromise = (async () => {
    const client = getClient()
    watchClient(client)
    let early = null
    try {
      // Read before initialize(), which cleans a sign-in's return from the URL.
      let trip = false
      try {
        trip = typeof window !== 'undefined' && readCallbackQuery(window.location.search).found
      } catch {}
      const pending = client.initialize()
      // initialize() has restored the saved session by its first await.
      early = signInEarly(client, trip)
      const { authenticated, session } = await pending
      rememberSession(authenticated)
      setState({
        isReady: true,
        isAuthenticated: authenticated,
        session,
        authError: client.authError || null,
        offline: authenticated && client.offline,
        needsSignIn: authenticated && client.needsSignIn,
        signInReason: authenticated ? client.signInReason : null,
        capabilities: authenticated ? client.capabilities : null,
      })
      if (early) settleEarly(early, authenticated, client)
    } catch (e) {
      rememberSession(false)
      setState({ isReady: true, isAuthenticated: false, session: null, authError: e.message, offline: false, needsSignIn: false, signInReason: null, capabilities: null })
      if (early) settleEarly(early, false, client)
    }
  })()
  return _initPromise
}

/**
 * Sign out, then leave nothing of the account behind in this tab: the tracker
 * store (and on this device its snapshot and the check-in times) and the
 * spaces store (and its cache) are reset, and the page reloads to '/', which
 * also clears every module cache that has no reset of its own (notifications,
 * levels, profiles). Queued writes stay in the outbox, keyed by DID, and sync
 * the next time this account signs in: they are unsynced work, space records
 * included.
 *
 * A clock running on a space tracker exists only in this device's store, so
 * its session is committed first. When it can't be (its tracker hasn't
 * loaded, or is archived), the first call refuses and says so, and a second
 * within a minute (or `{ discardClock: true }`) signs out and loses it.
 * `{ reload: false }` skips the reload (tests; nothing in the app needs it).
 * Resolves { ok }.
 */
const DISCARD_CLOCK_WINDOW_MS = 60 * 1000
let _clockWarnedAt = 0
async function signOutEverywhere(opts) {
  const reload = opts?.reload !== false
  if (!(await settleLocalClock())) {
    const confirmed = opts?.discardClock === true || Date.now() - _clockWarnedAt < DISCARD_CLOCK_WINDOW_MS
    if (!confirmed) {
      _clockWarnedAt = Date.now()
      pushToast('The running clock is only on this device and can’t be saved yet. Sign out again to discard it.', 'info', 6000)
      return { ok: false, reason: 'clock' }
    }
  }
  _clockWarnedAt = 0
  await getClient().signOut()
  resetTrackers({ forgetSnapshot: true })
  resetSpaces({ forgetCache: true })
  rememberSession(false)
  setState({ isAuthenticated: false, session: null, offline: false, needsSignIn: false, signInReason: null, capabilities: null })
  // Reminders (P6.3): the browser's push subscription is dropped before the
  // reload can cut it off (offline, the backend's logout couldn't delete it).
  await settleDeviceSignOut()
  if (reload && typeof window !== 'undefined') window.location.replace('/')
  return { ok: true }
}

export function useAuth() {
  const [, setLocal] = useState(_state)
  useEffect(() => {
    _subs.add(setLocal)
    ensureInit()
    return () => {
      _subs.delete(setLocal)
    }
  }, [])

  // `opts.redirectPath`: where OAuth returns (default: this page's path).
  const login = (handle, opts) => getClient().signIn(handle, opts)
  // Legacy callers pass the click event (onClick={logout}); it has no
  // `reload` or `discardClock`, so it behaves like the default.
  const logout = (opts) => signOutEverywhere(opts)
  // Ask the backend about the session now (the shell's Retry, or a resync).
  const revalidate = () => getClient().revalidate()

  return {
    ..._state,
    oauthClient: getClient(),
    login,
    logout,
    revalidate,
  }
}
