// Build links back into the app that carry a referral code, so every shared
// post (accountability logs, challenge invites) doubles as a referral driver.
// The app root reads `?ref=<handle-or-did>` on first load and attributes the
// new user to that referrer (see services/referralService.js).

// The app's public origin. Uses the current origin at runtime; falls back to an
// optional build-time override for contexts where window isn't available.
export function appOrigin() {
  try {
    if (typeof window !== 'undefined' && window.location?.origin) return window.location.origin
  } catch {}
  const env = typeof import.meta !== 'undefined' ? import.meta.env?.VITE_APP_URL : null
  return (env || '').replace(/\/+$/, '')
}

// A shareable app link. `ref` is the referrer's handle (preferred, human-readable)
// or DID; `path` is the in-app route to land on (default home); `params` adds
// extra query params (e.g. a challenge at-uri to deep-link).
export function buildAppLink({ ref, path = '/', params = {} } = {}) {
  const origin = appOrigin()
  const usp = new URLSearchParams()
  if (ref) usp.set('ref', String(ref).replace(/^@/, ''))
  for (const [k, v] of Object.entries(params)) if (v != null && v !== '') usp.set(k, String(v))
  const qs = usp.toString()
  const p = path.startsWith('/') ? path : `/${path}`
  return `${origin}${p}${qs ? `?${qs}` : ''}`
}
