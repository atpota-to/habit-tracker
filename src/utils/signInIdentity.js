// Who a sign-in handle belongs to, worded (pure; the lookup itself is
// services/identityService.js). The sign-in page and the Accounts sheet look
// the account up before the trip to its host, so they can ask "Is this you?"
// with its face and name and say where the reader is about to go
// ("Continue at bsky.social"), as anisota's sign-in does.
//
//   normalizeSignInInput('@Alex.bsky.social ')                  'alex.bsky.social'
//   normalizeSignInInput('https://bsky.app/profile/alex.bsky.social')  'alex.bsky.social'
//   classifySignInInput('did:plc:abc')                          'did'
//   hostLabelForPds('https://morel.us-east.host.bsky.network')  'bsky.social'
//   continueWords('bsky.social')                                'Continue at bsky.social'

/** Thrown when a handle resolves to no account at all. */
export class IdentityNotFoundError extends Error {
  constructor(input) {
    super(`No account found for ${input}`)
    this.name = 'IdentityNotFoundError'
    this.input = input
  }
}

/** Thrown when the lookup itself failed (offline, the AppView down): the handle may be fine. */
export class IdentityLookupError extends Error {
  constructor(input, cause) {
    super(`Could not look up ${input}`)
    this.name = 'IdentityLookupError'
    this.input = input
    this.cause = cause
  }
}

const NO_ACCOUNT = /unable to resolve handle|handle not found|valid handle/i

/**
 * Whether resolveHandle's refusal says that no account has the handle: the
 * reference server's 400 "Unable to resolve handle", the lexicon's
 * HandleNotFound, or that no handle is written so. `said` is its XRPC error,
 * null for a page. Any other refusal, a 403 or a bare 404 too, may come from in
 * front of the server and says nothing about the handle.
 */
export function saysNoAccount(status, said) {
  if (status !== 400 && status !== 404) return false
  return said?.error === 'HandleNotFound' || NO_ACCOUNT.test(typeof said?.message === 'string' ? said.message : '')
}

// Characters a paste can carry that no handle holds: zero-width and bidi controls.
const INVISIBLE = /[\u200B-\u200D\uFEFF\u202A-\u202E\u2066-\u2069]/g

/**
 * What the reader typed, cleaned: invisible characters stripped, NFKC,
 * trimmed, lower case, a leading @ dropped, and a pasted bsky.app profile
 * link read as its handle. A host's address (`https://…`) passes through as
 * it is: a PDS or entryway URL signs in too (Create an account uses one).
 */
export function normalizeSignInInput(raw) {
  if (raw == null) return ''
  let value = String(raw).replace(INVISIBLE, '')
  try {
    value = value.normalize('NFKC')
  } catch {}
  value = value.trim()
  const profile = value.match(/^https?:\/\/(?:www\.)?bsky\.app\/profile\/([^/?#\s]+)/i)
  if (profile) {
    try {
      value = decodeURIComponent(profile[1])
    } catch {
      value = profile[1]
    }
  }
  if (/^https?:\/\//i.test(value)) return value
  return value.replace(/^@+/, '').toLowerCase()
}

/** 'empty', 'url' (a PDS or entryway), 'did' or 'handle'. */
export function classifySignInInput(value) {
  const v = String(value || '')
  if (!v) return 'empty'
  if (/^https?:\/\//i.test(v)) return 'url'
  if (v.startsWith('did:')) return 'did'
  return 'handle'
}

/** A URL's hostname, or null. */
export function hostnameOf(url) {
  try {
    return new URL(url).hostname || null
  } catch {
    return null
  }
}

/**
 * The host a reader recognises for a PDS. Bluesky's own PDSes sit behind the
 * bsky.social entryway, which is the page they sign in on.
 */
export function hostLabelForPds(pdsEndpoint) {
  const host = hostnameOf(pdsEndpoint)
  if (!host) return null
  if (host === 'bsky.network' || host.endsWith('.bsky.network')) return 'bsky.social'
  return host
}

/**
 * Where the reader approves the app, from a PDS's protected-resource
 * metadata (`/.well-known/oauth-protected-resource`): its first
 * authorization server's hostname, or null when it names none.
 */
export function hostFromResourceMeta(meta) {
  const servers = Array.isArray(meta?.authorization_servers) ? meta.authorization_servers : []
  for (const s of servers) {
    const host = typeof s === 'string' ? hostnameOf(s) : null
    if (host) return host
  }
  return null
}

const isDid = (v) => typeof v === 'string' && v.startsWith('did:')

/**
 * An identity from a public `app.bsky.actor.getProfile` answer, or null when
 * it names no account. `input` stands in for a handle the AppView marks
 * invalid.
 */
export function identityFromProfile(profile, input) {
  if (!profile || typeof profile.did !== 'string' || !isDid(profile.did)) return null
  const handle = profile.handle && profile.handle !== 'handle.invalid' ? String(profile.handle) : isDid(input) ? null : input || null
  const name = String(profile.displayName || '').trim()
  return { did: profile.did, handle, displayName: name || null, avatar: profile.avatar || null }
}

/** "@alex.bsky.social", else the DID, else '': how a line names an account. */
export function identityHandle(identity) {
  if (identity?.handle && !isDid(identity.handle)) return `@${identity.handle}`
  return identity?.did || ''
}

/** The name an identity row prints: its display name, else its handle, else the DID. */
export function identityName(identity) {
  if (identity?.displayName && !isDid(identity.displayName)) return identity.displayName
  if (identity?.handle && !isDid(identity.handle)) return identity.handle
  return identity?.did || ''
}

/** What to sign in with: the DID when known (a saved handle can be out of date), else the handle. */
export function signInIdOf(identity) {
  if (isDid(identity?.did)) return identity.did
  return identity?.handle && !isDid(identity.handle) ? identity.handle : null
}

/* ==========================================================================
   Words
   ========================================================================== */

/** The button that leaves for the host. */
export function continueWords(host) {
  return host ? `Continue at ${host}` : 'Continue to your host'
}

/** Its busy label, once pressed. */
export function openingWords(host) {
  return host ? `Opening ${host}` : 'Opening your host'
}

/** The line under it: the password is typed on the host's own page, not here. */
export function hostPageWords(host) {
  return `You sign in on ${host || 'your host'}’s own page, then come straight back.`
}

/** A handle no account has. */
export function notFoundWords(value) {
  return `No account has the handle @${String(value || '').replace(/^@/, '')}. Check the spelling, or use your full handle, like alex.bsky.social.`
}

/** A lookup that failed (offline, the AppView down): the handle may still be fine. */
export function lookupFailedWords(value) {
  return `Couldn’t look up @${String(value || '').replace(/^@/, '')} just now.`
}
