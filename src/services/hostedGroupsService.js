// The groups on the group host we run (D-68), for a moderator or an admin
// (backend/api/admin/groups.js, which asks who is one on every call). Answers
// `{ ok, counts, at, people, groups, error? }`; `ok: false` means they couldn't
// be read, and never that there are none.
import { readHosted } from '../utils/hostedGroups.js'

// Read when called, not at load, so the checks can import this file in Node.
function backendUrl() {
  return (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
}

export async function fetchHostedGroups(oauthClient) {
  await oauthClient?.settled?.() // a launch may still be asking about the session
  const token = oauthClient?.sessionToken
  const BACKEND_URL = backendUrl()
  if (!BACKEND_URL || !token) return { ok: false, error: 'SIGNED_OUT' }
  try {
    const res = await fetch(`${BACKEND_URL}/api/admin/groups`, { headers: { Authorization: `Bearer ${token}` } })
    const data = await res.json().catch(() => null)
    const list = readHosted(data)
    if (!res.ok || !list) return { ok: false, error: data?.error || `HTTP_${res.status}` }
    return { ok: true, ...list }
  } catch {
    return { ok: false, error: 'NETWORK' }
  }
}
