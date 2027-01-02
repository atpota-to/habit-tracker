// Community challenges (D-81): whose they are and where they are read.
//
// A community challenge is an ordinary `app.ethogram.challenge` record, in
// the repo of the app's own account, that anyone may join. Nothing marks it
// but whose it is: no field (any account could write one) and no list kept
// beside it. utils/community.js says which of that account's challenges are.
//
// No imports and plain values only: the check scripts, the preview harness
// and Vercel's edge bundle (og/read.js) import this file by a relative path.

// A build's own settings (Vite's; absent in Node and at the edge).
const env = (typeof import.meta !== 'undefined' && import.meta.env) || {}
const didOr = (value, fallback) => (/^did:[a-z]+:[A-Za-z0-9._:%-]+$/.test(String(value || '')) ? String(value) : fallback)

/**
 * The account that hosts them: ethogram.app. A build's
 * VITE_COMMUNITY_OWNER_DID wins (a staging deployment with its own; the
 * preview harness, whose sample account then hosts).
 */
export const COMMUNITY_OWNER_DID = didOr(env.VITE_COMMUNITY_OWNER_DID, 'did:plc:t6nrcpfchakxdkz7zzeahgkd')
export const COMMUNITY_OWNER_HANDLE = 'ethogram.app'

export const COMMUNITY_PATH = '/community'

/** How many of that account's challenges are read, newest first: one page of its host's. */
export const COMMUNITY_PAGE = 100
/** How many of them a device keeps. */
export const COMMUNITY_KEPT = 30
