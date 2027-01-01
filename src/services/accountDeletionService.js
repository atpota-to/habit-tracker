// Delete account, this device's part (docs/design/account-deletion.md §8 and
// §4.6) over the pure utils/accountDeletion.js and the flag in
// state/deletionStore.js:
//
//   eraseAccountOnDevice(did)      everything this device keeps of an
//       account, read back; the token last, so whatever stops it is tried
//       again at the next launch.
//   heardDeleted(did)              /oauth/session said the data is gone.
//   finishClearing()               at every launch, before the app is drawn.
//   pauseDeletion()                the page is leaving the account.
//
// The run itself, the records and the spaces and the call to our server, is
// services/accountDeletionRunner.js, which comes with the pages that draw it.
// What is here is in the app's first file on purpose: any launch may have to
// clear the device, and no load that failed may stand in its way.
import * as outbox from '../state/outbox.js'
import { emptyRows } from '../state/deviceCopy.js'
import { closeForDeletion, forgetAccountOnDevice, resetTrackers, trackersAreOf } from '../state/trackerStore.js'
import { forgetSpacesCacheOf, resetSpaces, spacesAreOf } from '../state/spaceStore.js'
import { resetLibraries } from '../state/libraryStore.js'
import { resetPrivatePhotos } from './privatePhotos.js'
import { resetGroups } from '../state/groupStore.js'
import { forgetPeople } from './feedService.js'
import { settleDeviceSignOut } from '../state/checkinDevice.js'
import { clearingDids, closeAccount, readFlag, removeFlag, updateFlag, writeNote } from '../state/deletionStore.js'
import { DEVICE_KEYS, accountKeys, erasedWords, noteFrom } from '../utils/accountDeletion.js'
import { forgetPictures } from '../utils/keptPictures.js'
import { forgetLastClock } from '../utils/clock.js'

// The runner of the account this page is deleting, once the page that draws it
// has made one (accountDeletionRunner.js#deletionOf). One at a time.
let running = null
export const runningDeletion = () => running
export const setRunningDeletion = (runner) => (running = runner)
/** The page is leaving `did` for another account or a sign-in: its runner stops, its flag stays. */
export const pauseDeletion = () => running?.pause()

/* ==========================================================================
   This device (§8)
   ========================================================================== */

const DEVICE_MS = 10 * 1000
/** `p`, or a refusal with the code TIMEOUT when it takes longer than `ms`. */
export const within = (p, ms, what = 'No answer') => {
  let timer
  const late = new Promise((_, reject) => {
    timer = setTimeout(() => reject(Object.assign(new Error(what), { code: 'TIMEOUT' })), ms)
  })
  return Promise.race([p, late]).finally(() => clearTimeout(timer))
}

const DRAFTS = DEVICE_KEYS.filter((k) => k.store === 'session' && k.per === 'prefix').map((k) => k.key)
// This tab's drafts of the account: those that name it (ReportSheet's `by`),
// and with `inUse` those that name nobody.
function draftKeys(did, inUse) {
  const out = []
  const by = (key) => {
    try {
      return JSON.parse(sessionStorage.getItem(key))?.by || null
    } catch {
      return null
    }
  }
  try {
    for (let i = 0; i < sessionStorage.length; i++) {
      const k = sessionStorage.key(i)
      if (k && DRAFTS.some((p) => k.startsWith(p)) && (by(k) ? by(k) === did : inUse)) out.push(k)
    }
  } catch {}
  return out
}

// Every key of the account but its token and the flag. One that won't go
// doesn't stop the others.
function sweepKeys(did, inUse) {
  for (const key of accountKeys(did)) {
    try {
      localStorage.removeItem(key)
    } catch {}
  }
  forgetLastClock(did)
  for (const key of draftKeys(did, inUse)) {
    try {
      sessionStorage.removeItem(key)
    } catch {}
  }
}
function keysAreGone(did, inUse) {
  try {
    return accountKeys(did).every((key) => localStorage.getItem(key) == null) && forgetLastClock(did) && !draftKeys(did, inUse).length
  } catch {
    return false
  }
}
async function emptyQueue(did) {
  try {
    await within(outbox.deleteAll(did), DEVICE_MS)
    return (await within(outbox.countStored(did), DEVICE_MS)) === 0
  } catch {
    return false
  }
}
// What this device keeps of it in its two databases, and the pictures, which
// every account here shares: they can only go together.
const emptyDatabases = async (did) => (await Promise.all([emptyQueue(did), emptyRows(did), forgetPictures()])).every(Boolean)

/**
 * Everything this device keeps of an account (§8.1), then read back. The
 * session token, the cached profile and the list's entry go only once the
 * rest has: until then the app is out of the account all the same, and the
 * next launch tries again. Never touches another account's but the pictures,
 * which that one fetches again.
 *
 * Resolves `{ ok, unsent, inUse, next }`: `unsent` how many changes went
 * with it that were never sent, `next` the account signed in here that the
 * app carries on as.
 */
export async function eraseAccountOnDevice(did, { client }) {
  const inUse = client.userDid === did || trackersAreOf(did)
  closeAccount(did)
  const next = client.leaveAccount(did)
  if (trackersAreOf(did)) await closeForDeletion().catch(() => {})
  const unsent = await within(outbox.countStored(did), DEVICE_MS).catch(() => 0)
  let ok = await emptyDatabases(did)
  const quietly = (fn) => {
    try {
      fn()
    } catch {
      ok = false
    }
  }
  quietly(() => {
    if (trackersAreOf(did)) resetTrackers({ forgetSnapshot: true, keepDeviceSubscription: !!next })
    else forgetAccountOnDevice(did, { keepDeviceSubscription: !!next || !inUse })
  })
  quietly(() => (spacesAreOf(did) ? resetSpaces({ forgetCache: true }) : forgetSpacesCacheOf(did)))
  if (inUse) quietly(resetLibraries)
  if (inUse) quietly(resetPrivatePhotos)
  if (inUse) quietly(resetGroups) // its cache is one of the keys below
  if (inUse) quietly(forgetPeople)
  sweepKeys(did, inUse)
  ok = keysAreGone(did, inUse) && ok
  if (ok) ok = client.eraseAccount(did)
  await settleDeviceSignOut()
  // What was still on its way when it all went.
  sweepKeys(did, inUse)
  await emptyDatabases(did)
  return { ok, unsent, inUse, next }
}

// A flag's `device` part: this device, then the done page's note, and the
// flag last. False when something wouldn't go; the next launch tries again.
export async function clearDevice(did, note, client) {
  const { ok } = await eraseAccountOnDevice(did, { client })
  return ok && writeNote(note) && removeFlag(did)
}

/** At every launch, before the gate is asked: what a closed page left of §8 to do. */
export async function finishClearing(client) {
  let ok = true
  for (const did of clearingDids()) ok = (await clearDevice(did, readFlag(did).device, client).catch(() => false)) && ok
  return ok
}

/**
 * `/oauth/session` says this account's data was deleted (§4.6). With a flag
 * whose call to the server was made, that call had worked and its answer was
 * lost: this device goes, and the done page says so. Otherwise another device
 * did it: this one is cleared, and told in a toast's words.
 *
 * Resolves `{ done, words, inUse }`: `done` when the done page is to be
 * shown, `words` the toast ('' when nothing may be claimed).
 */
export async function heardDeleted(did, client) {
  // The runner hears it too, and finishes what it is at.
  if (running?.did === did && running.isRunning()) return { done: false, words: '', inUse: true, running: true }
  const flag = readFlag(did)
  const handle = flag?.handle || client.accounts().find((a) => a.did === did)?.handle || null
  if (flag?.plan || flag?.device) {
    const note = flag.device || noteFrom({ flag, plan: flag.plan })
    updateFlag(did, { device: note })
    const inUse = client.userDid === did
    await clearDevice(did, note, client).catch(() => false)
    return { done: true, words: '', inUse }
  }
  const { ok, unsent, inUse } = await eraseAccountOnDevice(did, { client })
  if (ok && flag) removeFlag(did)
  return { done: false, words: ok ? erasedWords(handle, unsent) : '', inUse }
}
