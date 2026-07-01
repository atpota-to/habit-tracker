// Global-singleton auth hook. One client + one shared state across the app.
// Picks the OAuth client by VITE_USE_BACKEND_OAUTH (only the BFF client ships
// today; a browser client can slot in behind the same flag later — callers only
// ever touch oauthClient.agent.* so nothing downstream changes).
import { useEffect, useState } from 'react'
import { BackendOAuthClient } from '../../oauth-client-backend.js'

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
let _state = { isReady: false, isAuthenticated: false, session: null, authError: null }
let _initPromise = null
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

async function ensureInit() {
  if (_initPromise) return _initPromise
  _initPromise = (async () => {
    const client = getClient()
    try {
      const { authenticated, session } = await client.initialize()
      rememberSession(authenticated)
      setState({
        isReady: true,
        isAuthenticated: authenticated,
        session,
        authError: client.authError || null,
      })
    } catch (e) {
      rememberSession(false)
      setState({ isReady: true, isAuthenticated: false, session: null, authError: e.message })
    }
  })()
  return _initPromise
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

  const login = (handle) => getClient().signIn(handle)
  const logout = async () => {
    await getClient().signOut()
    rememberSession(false)
    setState({ isAuthenticated: false, session: null })
  }

  return {
    ..._state,
    oauthClient: getClient(),
    login,
    logout,
  }
}
