// The signed-in account's email address and its two opt-in choices, the
// newsletter and email notifications (backend/api/account/email.js). The
// address comes from the account's host at sign-in (`account:email`); the
// choices start off and change only here.
//
// Every call answers { ok, email, confirmed, news, notifications, error? }.
// `ok: false` means the backend couldn't be asked or said no; the caller keeps
// what it knew.

// Read when called, not at load, so the checks can import this file in Node.
function backendUrl() {
  return (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
}

/** What a choices answer reads as, or null when it isn't one. */
export function readChoices(data) {
  if (!data || typeof data !== 'object' || data.success !== true) return null
  return {
    email: typeof data.email === 'string' && data.email ? data.email : null,
    confirmed: data.confirmed === true,
    news: data.news === true,
    notifications: data.notifications === true,
  }
}

async function call(oauthClient, init) {
  await oauthClient?.settled?.() // a launch may still be asking about the session
  const token = oauthClient?.sessionToken
  const BACKEND_URL = backendUrl()
  if (!BACKEND_URL || !token) return { ok: false, error: 'SIGNED_OUT' }
  try {
    const res = await fetch(`${BACKEND_URL}/account/email`, {
      ...init,
      headers: { ...(init?.headers || {}), Authorization: `Bearer ${token}` },
    })
    const data = await res.json().catch(() => null)
    const choices = readChoices(data)
    if (!res.ok || !choices) return { ok: false, error: data?.error || `HTTP_${res.status}` }
    return { ok: true, ...choices }
  } catch {
    return { ok: false, error: 'NETWORK' }
  }
}

export function fetchEmailChoices(oauthClient) {
  return call(oauthClient, { method: 'GET' })
}

/** `changes`: { news?: boolean, notifications?: boolean }. */
export function saveEmailChoices(oauthClient, changes) {
  return call(oauthClient, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(changes || {}),
  })
}
