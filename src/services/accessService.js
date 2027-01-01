// The list of people with full access (D-55), read and changed by an admin
// alone (backend/api/admin/access.js, which asks the database who is one on
// every call). Every call answers `{ ok, people, anisota, error? }`; `ok: false`
// means nothing was changed or nobody could be asked, and never an empty list.
import { readAccess } from '../utils/fullAccess.js'

// Read when called, not at load, so the checks can import this file in Node.
function backendUrl() {
  return (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
}

async function call(oauthClient, init) {
  await oauthClient?.settled?.() // a launch may still be asking about the session
  const token = oauthClient?.sessionToken
  const BACKEND_URL = backendUrl()
  if (!BACKEND_URL || !token) return { ok: false, error: 'SIGNED_OUT' }
  try {
    const res = await fetch(`${BACKEND_URL}/api/admin/access`, {
      ...init,
      headers: { ...(init?.headers || {}), Authorization: `Bearer ${token}` },
    })
    const data = await res.json().catch(() => null)
    const list = readAccess(data)
    if (!res.ok || !list) return { ok: false, error: data?.error || `HTTP_${res.status}` }
    return { ok: true, ...list }
  } catch {
    return { ok: false, error: 'NETWORK' }
  }
}

export const fetchAccess = (oauthClient) => call(oauthClient, { method: 'GET' })

/** Give `did` a role ('member' | 'admin'), or take away what it was given (null). */
export const saveAccess = (oauthClient, did, role) =>
  call(oauthClient, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ did, role }) })
