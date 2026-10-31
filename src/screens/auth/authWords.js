// The sign-in pages' words for what went wrong, pure. The OAuth callback
// returns to the address the sign-in started from (its deep link, or `/`)
// with `?error=` (an OAuth code, "access_denied") and `error_description`
// (the host's or the backend's description) as separate params; an older
// backend sent one or the other alone to the bare origin. Either way a code
// is never shown as it is: the code is read first, then the description.
//
//   signInErrorWords('access_denied')               "Sign-in was cancelled. …"
//   signInErrorWords('server_error', 'Timed out')   "Your account’s host isn’t answering …"
//   signInErrorWords('server_error')                "Couldn’t sign you in. Try again."

import { APP_NAME } from '../../constants/app.js'

// The app's name (constants/app.js, the placeholder until decision D-14 picks
// one), here for the pure code that words a link with it
// (app/nav.js#usePublicBack's "What is [App name]?").
export { APP_NAME }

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

/**
 * Plain words for an OAuth or sign-in error ('' for none): its code (or a
 * sentence), then its description when the code alone says nothing more.
 */
export function signInErrorWords(raw, description = null) {
  const text = raw == null ? '' : String(raw).trim()
  const more = description == null ? '' : String(description).trim()
  if (!text && !more) return ''
  for (const t of [text, more]) {
    if (!t) continue
    for (const [re, key] of RULES) if (re.test(t)) return SIGN_IN_WORDS[key]
  }
  return SIGN_IN_WORDS.generic
}

// Query parameters that belong to the trip, not the page: the referral
// code (kept on the device at boot) and the OAuth callback's own, the
// sign-in's nonce among them (oauth-client-backend.js#CALLBACK_PARAMS and
// #CALLBACK_EXTRA_PARAMS).
const TRIP_PARAMS = ['ref', 'session', 'did', 'signin', 'error', 'error_description']

/**
 * The address a signed-out page should return to after sign-in: the deep
 * link the visitor arrived on, never the sign-in pages themselves ('/'
 * then). `path` is a pathname with its query, if any (a group's page is
 * /friends/groups?group=…; OAuth returns to the whole address); anything
 * that isn't a same-origin path is '/'. The hash is dropped.
 */
export function returnPathFor(path) {
  const p = typeof path === 'string' ? path : ''
  if (!/^\/(?!\/)/.test(p)) return '/'
  let url
  try {
    url = new URL(p, 'https://app.invalid')
  } catch {
    return '/'
  }
  // Dot segments resolve only here: "/.//host" comes out as "//host".
  if (!/^\/(?!\/)/.test(url.pathname)) return '/'
  if (/^\/(sign-in|create-account)\/?$/.test(url.pathname)) return '/'
  for (const k of TRIP_PARAMS) url.searchParams.delete(k)
  return url.pathname + url.search
}

/** A typed handle as login() takes it: trimmed, no leading "@", lower case. */
export function cleanHandle(raw) {
  return String(raw || '')
    .trim()
    .replace(/^@/, '')
    .toLowerCase()
}

/** What Sign in says when it's pressed with the field empty. */
export const NO_HANDLE = 'Type your handle, like alex.bsky.social.'

/**
 * Why a typed handle can't be right, before the redirect ('' when it may be):
 * a handle is a domain ("alex.bsky.social"); a DID or a host's address also
 * signs in, so those pass. Empty is the caller's case (NO_HANDLE).
 */
export function handleProblem(raw) {
  const h = cleanHandle(raw)
  if (!h || h.startsWith('did:') || /^https?:\/\//.test(h)) return ''
  if (/\s/.test(h)) return 'A handle has no spaces. It looks like alex.bsky.social.'
  if (!/^[a-z0-9.-]+$/.test(h)) return 'A handle is letters, numbers, dots and dashes, like alex.bsky.social.'
  if (!h.includes('.') || h.startsWith('.') || h.endsWith('.')) return 'Use your full handle, like alex.bsky.social.'
  return ''
}
