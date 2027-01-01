// What this device knows of an account being deleted
// (docs/design/account-deletion.md §4.1, §7). It imports no other store, so
// every one of them can ask it.
//
//   tracker-deleting-<did>  the flag: the person pressed "Delete it all" for
//                           this account and it isn't finished. Only
//                           startFlag makes one; every later write reads the
//                           key first and does nothing when it is gone, so a
//                           Stop is never undone by an answer that lands
//                           after it.
//   tracker-deleted         the done page's note, for the device: written
//                           once this device is clear, removed by Done.
//   tracker-erased          session storage: a toast that has to survive the
//                           reload it is about.
//
// `mayWrite(did)` is the one question every store asks before it writes,
// queues, sends or reads for an account: false while it is being deleted
// here, while this page is erasing it, or when the page started with a
// session token for it that is gone now (another tab signed out or erased
// it, and this one missed it).
import { useSyncExternalStore } from 'react'
import { cleanNote, newFlag, parseFlag, parseNote } from '../utils/accountDeletion.js'
import { readAccounts } from '../utils/accounts.js'
import { letGo } from './outbox.js'

const FLAG_PREFIX = 'tracker-deleting-'
const NOTE_KEY = 'tracker-deleted'
const ERASED_KEY = 'tracker-erased'
// oauth-client-backend.js#SESSION_PREFIX: read here, never written.
const TOKEN_PREFIX = 'tracker-backend-session-'
const PROFILE_PREFIX = 'tracker-backend-profile-'
// What a launch writes of its account by itself. The groups' holds what only
// this device knows too (an invite turned down, a request to join); the
// check-ins' has the times its load brought from the private space (D-50).
const LAUNCH_PREFIXES = [PROFILE_PREFIX, 'tracker-spaces-', 'tracker-spaces-support-', 'tracker-groups-', 'tracker-support-', 'tracker-checkin-device-']

const listeners = new Set()
const emit = () => listeners.forEach((l) => l())
export function subscribeDeletion(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

// Throws where storage can't be read; the callers say what that means.
const get = (key) => localStorage.getItem(key)
const read = (key) => {
  try {
    return get(key)
  } catch {
    return null
  }
}

// One value per stored text, so React sees the same object until it changes.
const parsed = new Map()
function once(key, parse) {
  const raw = read(key)
  const old = parsed.get(key)
  if (old && old.raw === raw) return old.value
  const value = parse(raw)
  parsed.set(key, { raw, value })
  return value
}

/* ---- the flag ---- */

/** The flag of `did`, or null. One that can't be read is a flag (`unreadable`). */
export const readFlag = (did) => (did ? once(FLAG_PREFIX + did, parseFlag) : null)

/** Confirm, and nothing else: true once the flag is stored and reads back. */
export function startFlag(did, fields) {
  if (!did) return false
  const raw = JSON.stringify(newFlag(fields))
  try {
    localStorage.setItem(FLAG_PREFIX + did, raw)
    if (get(FLAG_PREFIX + did) !== raw) return false
  } catch {
    return false
  }
  emit()
  return true
}

/** Change the flag, if there still is one: false when it is gone, or won't be stored. */
export function updateFlag(did, patch) {
  try {
    const raw = get(FLAG_PREFIX + did)
    if (raw == null) return false
    const { unreadable, ...flag } = parseFlag(raw)
    localStorage.setItem(FLAG_PREFIX + did, JSON.stringify({ ...flag, ...patch }))
  } catch {
    return false
  }
  emit()
  return true
}

/** True once there is no flag of `did` left. */
export function removeFlag(did) {
  try {
    localStorage.removeItem(FLAG_PREFIX + did)
    if (get(FLAG_PREFIX + did) != null) return false
  } catch {
    return false
  }
  emit()
  return true
}

/** The accounts with a flag on this device. */
export function flaggedDids() {
  const out = []
  try {
    for (let i = 0; i < localStorage.length; i++) {
      const k = localStorage.key(i)
      if (k && k.startsWith(FLAG_PREFIX)) out.push(k.slice(FLAG_PREFIX.length))
    }
  } catch {}
  return out.sort()
}

/** Those the server has done its part for: only this device's copies are left. */
export const clearingDids = () => flaggedDids().filter((did) => readFlag(did)?.device)

// "Not now" on this device's own row: the app opens, and the next launch
// tries again.
let putOff = false
export function putOffClearing() {
  putOff = true
  emit()
}
const clearingNow = () => (putOff ? null : clearingDids()[0] || null)

/* ---- the done page's note ---- */

let noteRead = false // Done was pressed, whether or not storage let go of it
export const readNote = () => (noteRead ? null : once(NOTE_KEY, parseNote))

/** True once the note is stored and reads back. */
export function writeNote(note) {
  const raw = JSON.stringify(cleanNote(note))
  noteRead = false
  try {
    localStorage.setItem(NOTE_KEY, raw)
    if (get(NOTE_KEY) !== raw) return false
  } catch {
    return false
  }
  emit()
  return true
}

export function removeNote() {
  noteRead = true
  try {
    localStorage.removeItem(NOTE_KEY)
  } catch {}
  emit()
}

/* ---- words a reload carries ---- */

export function sayAfterReload(text) {
  try {
    sessionStorage.setItem(ERASED_KEY, String(text))
  } catch {}
}
/** The words kept for this page, once. */
export function takeSaid() {
  try {
    const text = sessionStorage.getItem(ERASED_KEY)
    if (text != null) sessionStorage.removeItem(ERASED_KEY)
    return text || ''
  } catch {
    return ''
  }
}

/* ---- may this page write for an account? ---- */

// The accounts this page started with a token for, and those whose flag it
// found there: such a page shows the deleting page already.
const started = new Set()
const knew = new Set()
// The accounts this page is erasing: nothing of theirs may come back.
const closed = new Set()
// The account this page is deleting: it never reloads itself.
let deleting = null
let leaving = false

/** The page goes on as `did`: note whether this device holds its token now, and a flag. */
export function pageStartsWith(did) {
  if (!did) return
  if (read(TOKEN_PREFIX + did)) started.add(did)
  if (readFlag(did)) knew.add(did)
}

/** This page has been told to delete `did` (Confirm, or Go on); null when it stops. */
export function pageDeletes(did) {
  deleting = did || null
}

/** This page is erasing `did` from the device. */
export function closeAccount(did) {
  if (did) closed.add(did)
}

/** This page is on its way out by itself (a sign-out's own reload). */
export function pageLeaves() {
  leaving = true
}

export function mayWrite(did) {
  if (!did) return true
  if (closed.has(did)) return false
  try {
    if (get(FLAG_PREFIX + did) != null) return false
    return !(started.has(did) && !get(TOKEN_PREFIX + did))
  } catch {
    return true
  }
}

// Does this page show what is no longer so? One that began with the flag is
// behind once the flag is gone; any other once it may not write.
function behind(did) {
  if (!did || did === deleting || closed.has(did)) return false
  return knew.has(did) ? !readFlag(did) : !mayWrite(did)
}

let reload = () => {
  letGo() // what it holds of the account can go nowhere any more
  window.location.reload()
}
let reloading = false
function reloadIfBehind(did) {
  if (leaving || reloading || typeof window === 'undefined' || !behind(did)) return
  reloading = true
  takeBack(did)
  reload()
}

// Another tab took the account off this device. A browser tells each tab a
// moment late what another stored or removed, so this one may have written
// after that tab had cleared, still seeing the token. Now it sees none, and
// writes no more: what it wrote goes too. Of a session that ended by itself
// that is the profile alone: nobody signed out, so that tab cleared nothing
// else, and the rest waits for the account to sign in again.
function takeBack(did) {
  if (!started.has(did) || read(TOKEN_PREFIX + did) != null) return
  try {
    const ended = readAccounts(localStorage).some((e) => e.did === did && e.ended)
    for (const prefix of ended ? [PROFILE_PREFIX] : LAUNCH_PREFIXES) localStorage.removeItem(prefix + did)
  } catch {}
}

/**
 * mayWrite, for a store about to act: when the answer is no, the page is
 * showing what is no longer so, and it reloads (once), unless it is the one
 * deleting, erasing or already leaving.
 */
export function mayWriteHere(did) {
  if (mayWrite(did)) return true
  reloadIfBehind(did)
  return false
}

// Accounts signed in to by this very launch: what a queue left behind must be
// checked against before it is sent (trackerStore#queueStillWanted).
const unasked = new Set()
export const pageSignedIn = (did) => did && unasked.add(did)
export const needsQueueCheck = (did) => unasked.has(did)
export const queueChecked = (did) => unasked.delete(did)

/** For the check scripts: what a reload does here, and a page that has just begun. */
export function newPage(onReload) {
  if (onReload) reload = onReload
  reloading = false
  leaving = false
  deleting = null
  putOff = false
  noteRead = false
  started.clear()
  knew.clear()
  closed.clear()
  unasked.clear()
}

/**
 * Watch for another tab beginning, stopping or finishing a deletion of the
 * account this page is in, and for a page that comes back out of the
 * browser's cache or from the background, which may have missed the storage
 * event. Returns a stop function.
 */
export function watchDeletion(currentDid) {
  if (typeof window === 'undefined') return () => {}
  const onStorage = (e) => {
    if (e.key == null || e.key.startsWith(FLAG_PREFIX) || e.key === NOTE_KEY) emit()
    reloadIfBehind(currentDid())
  }
  const onShow = (e) => {
    if (!e.persisted) return
    emit()
    reloadIfBehind(currentDid())
  }
  const onVisible = () => {
    if (document.visibilityState === 'visible') reloadIfBehind(currentDid())
  }
  window.addEventListener('storage', onStorage)
  window.addEventListener('pageshow', onShow)
  document.addEventListener('visibilitychange', onVisible)
  return () => {
    window.removeEventListener('storage', onStorage)
    window.removeEventListener('pageshow', onShow)
    document.removeEventListener('visibilitychange', onVisible)
  }
}

/* ---- hooks ---- */

export const useDeletionFlag = (did) => useSyncExternalStore(subscribeDeletion, () => readFlag(did), () => null)
export const useDeletedNote = () => useSyncExternalStore(subscribeDeletion, readNote, () => null)
/** An account whose copies this device still has to let go of, or null. */
export const useClearingDid = () => useSyncExternalStore(subscribeDeletion, clearingNow, () => null)

// A list keeps its identity while it holds the same accounts.
let lastFlagged = []
const flaggedNow = () => {
  const now = flaggedDids()
  if (now.join() !== lastFlagged.join()) lastFlagged = now
  return lastFlagged
}
export const useFlaggedDids = () => useSyncExternalStore(subscribeDeletion, flaggedNow, () => lastFlagged)
