// The accounts this device has signed in with (pure; the list is kept in
// localStorage by oauth-client-backend.js, which passes its storage in).
// One entry per DID, newest first:
//
//   { did, handle, displayName, avatar, lastUsed, signedOut?, ended? }
//
// `signedOut` marks one whose session was ended here, or that the backend
// refused: it stays listed, so signing back in is one press, until it is
// forgotten. Whether an account is signed in right now is whether the client
// holds a session token for it (`tokens`, a Set of DIDs), never this flag
// alone. `ended` says the session ended by itself, with nobody signing out:
// what only this device holds of the account waits for it to sign in again
// (state/deletionStore.js#takeBack). Of who it is, only public fields are kept
// (a handle, a name, an avatar URL), as anisota's account list keeps.
//
//   partitionAccounts(list, { activeDid, tokens })  { current, others, signedOut }
//   lastHereWords(Date.now() - 86400000)            'here yesterday'

import { identityHandle, identityName } from './signInIdentity.js'

export const ACCOUNTS_KEY = 'tracker-accounts'
// A device with more than this many is unusual; the oldest signed-out go first.
const KEEP = 12
const DAY_MS = 86400000

const isDid = (v) => typeof v === 'string' && v.startsWith('did:')
const str = (v) => (typeof v === 'string' && v.trim() ? v.trim() : null)

function clean(entry) {
  if (!entry || !isDid(entry.did)) return null
  const out = {
    did: entry.did,
    handle: str(entry.handle) && !isDid(entry.handle) && entry.handle !== 'handle.invalid' ? entry.handle.trim() : null,
    displayName: str(entry.displayName),
    avatar: str(entry.avatar),
    lastUsed: Number.isFinite(entry.lastUsed) ? entry.lastUsed : 0,
  }
  if (entry.signedOut === true) out.signedOut = true
  if (out.signedOut && entry.ended === true) out.ended = true
  return out
}

/** Newest first, one per DID, malformed entries dropped. */
export function sortAccounts(list) {
  const seen = new Set()
  const out = []
  for (const e of (Array.isArray(list) ? list : []).map(clean).filter(Boolean).sort((a, b) => b.lastUsed - a.lastUsed)) {
    if (seen.has(e.did)) continue
    seen.add(e.did)
    out.push(e)
  }
  return out
}

/** The saved list from `storage`, newest first. Never throws. */
export function readAccounts(storage = globalThis.localStorage) {
  try {
    return sortAccounts(JSON.parse(storage?.getItem(ACCOUNTS_KEY) || '[]'))
  } catch {
    return []
  }
}

/** Write the list (empty removes the key). Never throws. */
export function writeAccounts(storage, list) {
  try {
    const kept = sortAccounts(list)
    if (kept.length) storage?.setItem(ACCOUNTS_KEY, JSON.stringify(kept))
    else storage?.removeItem(ACCOUNTS_KEY)
  } catch {}
}

/**
 * The list with `who` signed in now: added, or its fields refreshed (a field
 * the session lacks keeps what was saved), `lastUsed` now, no longer signed
 * out. The oldest signed-out entries go past KEEP.
 */
export function rememberAccount(list, who, now = Date.now()) {
  if (!isDid(who?.did)) return sortAccounts(list)
  const old = sortAccounts(list).find((e) => e.did === who.did) || {}
  const next = clean({
    did: who.did,
    handle: str(who.handle) && !isDid(who.handle) ? who.handle : old.handle,
    displayName: str(who.displayName) || old.displayName,
    avatar: str(who.avatar) || old.avatar,
    lastUsed: now,
  })
  let rest = sortAccounts(list).filter((e) => e.did !== who.did)
  while (rest.length + 1 > KEEP) {
    const i = rest.map((e) => !!e.signedOut).lastIndexOf(true)
    rest.splice(i >= 0 ? i : rest.length - 1, 1)
  }
  return sortAccounts([next, ...rest])
}

/**
 * The list with `did` marked signed out (kept, so it can sign back in);
 * `ended` when its session ended by itself.
 */
export function markSignedOut(list, did, { ended = false } = {}) {
  return sortAccounts(list).map((e) => (e.did === did ? clean({ ...e, signedOut: true, ended }) : e))
}

/** The list without `did`. */
export function forgetAccountEntry(list, did) {
  return sortAccounts(list).filter((e) => e.did !== did)
}

/**
 * Fresh public fields merged in (`profiles`: `{ [did]: { handle,
 * displayName, avatar } }`, from services/identityService.js#loadAccountProfiles),
 * keeping `lastUsed` and `signedOut`.
 */
export function refreshAccounts(list, profiles) {
  return sortAccounts(list).map((e) => {
    const p = profiles?.[e.did]
    if (!p) return e
    return clean({ ...e, handle: p.handle || e.handle, displayName: p.displayName || e.displayName, avatar: p.avatar || e.avatar })
  })
}

/** Is an entry missing a face or a handle worth a public read? */
export function needsRefresh(entry) {
  return !entry?.handle || !entry?.avatar
}

/**
 * The account you're in, the others signed in on this device (each a
 * switch away) and the signed-out ones, each newest first. An entry counts
 * as signed in when the client holds its token (`tokens`), unless `refused`
 * (a Set: a session check said it ended) names it.
 */
export function partitionAccounts(list, { activeDid = null, tokens = new Set(), refused = new Set() } = {}) {
  let current = null
  const others = []
  const signedOut = []
  for (const e of sortAccounts(list)) {
    if (e.did === activeDid) current = e
    else if (tokens.has(e.did) && !refused.has(e.did) && !e.signedOut) others.push(e)
    else signedOut.push(e)
  }
  return { current, others, signedOut }
}

/** Who you carry on as after signing out of `did`: the newest other signed-in account, or null. */
export function nextAccountAfter(list, did, tokens = new Set()) {
  return sortAccounts(list).find((e) => e.did !== did && tokens.has(e.did) && !e.signedOut) || null
}

/* ==========================================================================
   Words
   ========================================================================== */

/** The name a row prints: display name, else handle, else the DID. */
export const accountName = (entry) => identityName(entry)

/** "@handle", else the DID. */
export const accountHandle = (entry) => identityHandle(entry)

/** "@handle", else the name: how a sentence names an account. */
export function accountLabel(entry) {
  return entry?.handle && !isDid(entry.handle) ? `@${entry.handle}` : accountName(entry)
}

/**
 * When this device last used the account: 'here today', 'here yesterday',
 * 'here 3 days ago', 'here a week ago', … '' when unknown.
 */
export function lastHereWords(lastUsed, now = Date.now()) {
  if (!lastUsed || !Number.isFinite(lastUsed)) return ''
  const today = new Date(now)
  today.setHours(0, 0, 0, 0)
  const days = Math.max(0, Math.ceil((today.getTime() - lastUsed) / DAY_MS))
  if (days === 0) return 'here today'
  if (days === 1) return 'here yesterday'
  if (days < 7) return `here ${days} days ago`
  if (days < 30) {
    const weeks = Math.round(days / 7)
    return weeks === 1 ? 'here a week ago' : `here ${weeks} weeks ago`
  }
  if (days < 365) {
    const months = Math.max(1, Math.round(days / 30))
    return months === 1 ? 'here a month ago' : `here ${months} months ago`
  }
  return 'here over a year ago'
}

/** A saved account's line under its name: "@alex.bsky.social · here yesterday". */
export function accountMeta(entry, now = Date.now()) {
  return [accountHandle(entry), lastHereWords(entry?.lastUsed, now)].filter(Boolean).join(' · ')
}

/** The Accounts row's value in You and Settings: how many are signed in here, once there is more than one. */
export function accountsRowValue(signedInCount) {
  const n = Math.max(0, Number(signedInCount) || 0)
  return n > 1 ? `${n} signed in` : ''
}

/**
 * Leaving with `pending` changes still queued. They stay in the device's
 * outbox and sync `when`, but for the `unkept` of them the browser wouldn't
 * store (state/outbox.js#countUnstored): those go with the page, and `back`
 * is what won't bring them back. '' with none.
 */
export function pendingWords(pending, unkept, { when = '', back }) {
  const n = Math.max(0, Number(pending) || 0)
  const lost = Math.min(n, Math.max(0, Number(unkept) || 0))
  const kept = n - lost
  const what = (x) => (x === 1 ? 'One change hasn’t synced yet.' : `${x} changes haven’t synced yet.`)
  const out = []
  if (kept) out.push(what(kept), `${kept === 1 ? 'It stays' : 'They stay'} on this device and ${kept === 1 ? 'syncs' : 'sync'} ${when}.`)
  else if (lost) out.push(what(lost))
  if (lost) {
    const it = lost === 1 ? 'it' : 'them'
    out.push(`This device can’t keep ${kept ? `${lost === 1 ? 'one' : lost} more` : it}, and ${back} won’t bring ${it} back.`)
  }
  return out.join(' ')
}

/** Switching away with changes still queued: they are kept for this account. '' with none. */
export function switchPendingWords(pending, from, unkept = 0) {
  const who = from ? accountLabel(from) : 'this account'
  return pendingWords(pending, unkept, { when: `when you’re back as ${who}`, back: `coming back as ${who}` })
}

/** Signing out of the account you're in while another is signed in here. */
export function carryOnWords(next) {
  return next ? `You’ll carry on as ${accountLabel(next)}.` : ''
}
