// How much the app is used, for its admins (D-71): read from
// backend/api/admin/usage.js, which asks the database who is an admin on every
// call. Answers `{ ok: true, usage }`, or `{ ok: false, error }`: a read that
// failed is never an empty one.
import { readUsage } from '../utils/usage.js'

// Read when called, not at load, so the checks can import this file in Node.
function backendUrl() {
  return (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
}

export async function fetchUsage(oauthClient) {
  await oauthClient?.settled?.() // a launch may still be asking about the session
  const token = oauthClient?.sessionToken
  const BACKEND_URL = backendUrl()
  if (!BACKEND_URL || !token) return { ok: false, error: 'SIGNED_OUT' }
  try {
    const res = await fetch(`${BACKEND_URL}/api/admin/usage`, { headers: { Authorization: `Bearer ${token}` } })
    const data = await res.json().catch(() => null)
    const usage = res.ok ? readUsage(data) : null
    return usage ? { ok: true, usage } : { ok: false, error: data?.error || `HTTP_${res.status}` }
  } catch {
    return { ok: false, error: 'NETWORK' }
  }
}
