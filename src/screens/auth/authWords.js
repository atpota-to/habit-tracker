// The sign-in pages' words for what went wrong, pure. The OAuth callback
// returns `?error=` with whatever the account's host or the backend said:
// an OAuth code ("access_denied"), the host's description of it, or one of
// the backend's own sentences. A code is never shown as it is.
//
//   signInErrorWords('access_denied')   "Sign-in was cancelled. …"
//   signInErrorWords('server_error')    "Couldn’t sign you in. Try again."

export const SIGN_IN_WORDS = {
  cancelled: 'Sign-in was cancelled. Try again when you’re ready.',
  expired: 'That sign-in link has expired or was already used. Sign in again.',
  unavailable: 'Your account’s host isn’t answering right now. Try again in a moment.',
  notSetUp: 'Sign-in isn’t set up on this copy of the app yet.',
  generic: 'Couldn’t sign you in. Try again.',
}

const RULES = [
  [/access_denied|denied|reject|cancel/i, 'cancelled'],
  [/expired|already used|unknown authorization session|invalid_grant/i, 'expired'],
  [/temporarily_unavailable|unavailable|timed? ?out|timeout|ECONN|fetch failed|network/i, 'unavailable'],
  [/VITE_BACKEND_URL/, 'notSetUp'],
]

/** Plain words for an OAuth or sign-in error ('' for none). */
export function signInErrorWords(raw) {
  const text = raw == null ? '' : String(raw).trim()
  if (!text) return ''
  for (const [re, key] of RULES) if (re.test(text)) return SIGN_IN_WORDS[key]
  return SIGN_IN_WORDS.generic
}

/**
 * The address a signed-out page should return to after sign-in: the deep
 * link the visitor arrived on, never the sign-in pages themselves ('/'
 * then). `path` is a pathname; anything that isn't a same-origin path is '/'.
 */
export function returnPathFor(path) {
  const p = typeof path === 'string' ? path : ''
  if (!/^\/(?!\/)/.test(p)) return '/'
  if (/^\/(sign-in|create-account)\/?$/.test(p)) return '/'
  return p
}
