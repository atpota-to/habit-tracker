/**
 * Backend (BFF) OAuth client.
 *
 * Auth runs through the confidential OAuth client in backend/ (see anisota's
 * cocoon pattern). Flow:
 *   1. signIn() redirects the browser to `${backendUrl}/oauth/login`.
 *   2. The backend runs the OAuth dance with the user's PDS.
 *   3. The backend redirects back to this app with `?session=<token>&did=<did>`.
 *   4. initialize() captures that token and routes all authed XRPC through
 *      `${backendUrl}/oauth/proxy` (header `X-XRPC-Method`), exposing an `agent`
 *      whose `com.atproto.repo.*` methods mirror @atproto/api's shape.
 *
 * Contract mirrors cocoon's api/oauth/{login,callback,session,proxy}.js exactly.
 */

import { getAppViewProxyHeader } from './src/utils/appViewService.js'

const SESSION_PREFIX = 'tracker-backend-session-'
const ACTIVE_DID_KEY = 'tracker-backend-did'

export class BackendOAuthClient {
  constructor() {
    this.backendUrl = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
    this.sessionToken = null
    this.userDid = null
    this.session = null // { did, sub, handle, displayName, avatar }
    this.agent = null
    this.authError = null
    this.capabilities = { spaces: false }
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

  /**
   * Restore an existing session, or consume a fresh `?session=&did=` redirect.
   * Returns { authenticated, session }.
   */
  async initialize() {
    if (!this.backendUrl) {
      this.authError = 'VITE_BACKEND_URL is not set.'
      return { authenticated: false, session: null }
    }

    // 1. Consume a callback redirect if present.
    try {
      const url = new URL(window.location.href)
      const err = url.searchParams.get('error')
      const sessionParam = url.searchParams.get('session')
      const didParam = url.searchParams.get('did')
      if (err) this.authError = err
      if (sessionParam && didParam) {
        this._setToken(didParam, sessionParam)
        this.sessionToken = sessionParam
        this.userDid = didParam
      }
      if (sessionParam || didParam || err) {
        // Clean the URL so tokens don't linger in history / shares.
        url.searchParams.delete('session')
        url.searchParams.delete('did')
        url.searchParams.delete('error')
        window.history.replaceState({}, '', url.pathname + url.search + url.hash)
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

    // 3. Validate with the backend and hydrate the profile.
    try {
      const res = await fetch(`${this.backendUrl}/oauth/session`, {
        headers: { Authorization: `Bearer ${this.sessionToken}` },
      })
      const data = await res.json().catch(() => ({}))
      if (!res.ok || !data.authenticated) {
        // 503 transient → keep the token and report unauthenticated for now.
        if (res.status !== 503) this._clearToken(this.userDid)
        this.sessionToken = null
        this.session = null
        return { authenticated: false, session: null }
      }
      const u = data.user || { did: this.userDid }
      this.userDid = u.did
      // What the backend deployment can serve. `spaces` is false unless the
      // backend requested the `space:` OAuth grants at login, so the UI can hide
      // the Spaces surfaces rather than offer calls that must fail on scope.
      this.capabilities = data.capabilities || { spaces: false }
      this.session = {
        did: u.did,
        sub: u.did,
        handle: u.handle,
        displayName: u.displayName,
        avatar: u.avatar,
      }
      // A `?error=` in the URL describes the sign-in that just finished. If we
      // are signed in anyway — the backend replayed a duplicate callback, or a
      // good token was already in storage — that error is stale, and printing
      // it over a working session would be a lie.
      this.authError = null
      this.agent = this._buildAgent()
      return { authenticated: true, session: this.session }
    } catch (e) {
      // Network error: don't destroy the token, just report unauthenticated.
      this.sessionToken = null
      this.session = null
      return { authenticated: false, session: null }
    }
  }

  /** Redirect to the backend to begin OAuth. */
  signIn(handle) {
    if (!this.backendUrl) throw new Error('VITE_BACKEND_URL is not set.')
    const redirectUri = window.location.origin + window.location.pathname
    const u = new URL(`${this.backendUrl}/oauth/login`)
    u.searchParams.set('handle', handle)
    u.searchParams.set('redirect_uri', redirectUri)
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
    this.sessionToken = null
    this.userDid = null
    this.session = null
    this.agent = null
    this.capabilities = { spaces: false }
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
    if (!res.ok || data.success === false) {
      const err = new Error(data.error || `Proxy call failed (${res.status})`)
      err.code = data.code
      err.status = res.status
      throw err
    }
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
    if (!res.ok || data.success === false) {
      const err = new Error(data.error || `Space read failed (${res.status})`)
      err.code = data.code
      err.status = res.status
      throw err
    }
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
        if (!res.ok || data.success === false) throw new Error(data.error || 'uploadBlob failed')
        return { data: data.data }
      },
    }
  }
}

export default BackendOAuthClient
