// Global-singleton auth hook. One client + one shared state across the app.
// Picks the OAuth client by VITE_USE_BACKEND_OAUTH (only the BFF client ships
// today; a browser client can slot in behind the same flag later — callers only
// ever touch oauthClient.agent.* so nothing downstream changes).
//
// Beyond signed in / signed out, two flags the shell shows (neither drops the
// offline outbox; see oauth-client-backend.js):
//   - `offline`: signed in on the saved session because the backend couldn't
//     be reached at launch. Rechecked when the network or the app comes back.
//   - `needsSignIn` (+ `signInReason` 'expired' | 'reauth' | 'scope'): the
//     session is over, or its grant predates the app's current scope. Writes
//     keep queuing; prompt `login(session.handle || session.did)`.
//
// A launch opens on the saved session, with the backend still being asked
// about it, when this device holds all it needs to draw the account's own page
// (`opensAhead`); otherwise it waits for the answer. Either of the two above,
// or a deletion heard of, may then come a moment after the page is up.
//
// Several accounts on one device (anisota's pattern; oauth-client-backend.js):
// `accounts` lists the ones this device has signed in with (signed out ones
// too), `switchAccount(did)` moves to another signed in here (the page
// reloads as it), `signOutAccount(did)` ends another one's session here,
// `forgetAccount(did)` takes a signed-out one off this device with everything
// it left here (`forgetCosts(did)` says what would be lost) and
// `checkAccounts()` asks the backend which saved sessions still stand, once
// at each launch online too.
// Signing out of the account you're in carries on as the next one signed in
// here, when there is one.
//
// Delete account (docs/design/account-deletion.md): this is where the client
// hears that an account's data was deleted (`onDataDeleted`), where a page
// learns which account it started with (deletionStore#pageStartsWith), and
// where leaving the account stops its runner (`pauseDeletion`).
//
// Write access beyond the app's own lexicons is asked for when it's needed:
// `hasWriteAccess(nsid)` (true / false / null when unknown) and
// `requestAccess([nsid], { returnPath })`, which sends the account back
// through OAuth to add it (oauth-client-backend.js#requestAccess). It and
// `login` ask first (`mayLeave`) when the trip would lose a change.
//
// The terms and the account's email (D-40, D-41): `termsAccepted` is the
// newest terms version the account had accepted when this launch asked (null
// when the backend didn't say, offline included), which the gate reads with
// utils/terms.js#termsDue, and `acceptTerms({ news })` keeps an acceptance;
// `contact` is `{ offered, held }` (`offered`: this backend keeps addresses;
// `held`: it keeps one for this account). The address and the two email
// choices are Settings' own read (hooks/useEmailChoices.js).
import { useEffect, useState } from 'react'
import { BackendOAuthClient, isSignInReturn } from '../../oauth-client-backend.js'
import { resetTrackers, settleLocalClock, flush, forgetAccountOnDevice, deviceClockOf } from '../state/trackerStore.js'
import { resetSpaces, refreshSpaces, forgetSpacesCacheOf } from '../state/spaceStore.js'
import { resetLibraries } from '../state/libraryStore.js'
import { resetModeration } from '../state/moderationStore.js'
import { resetPrivatePhotos } from '../services/privatePhotos.js'
import { forgetGroupsCacheOf, resetGroups } from '../state/groupStore.js'
import { settleDeviceSignOut } from '../state/checkinDevice.js'
import { copiesGone, copyAhead, sweepCopies, warmCopy } from '../state/deviceCopy.js'
import { countOps, countUnstored, isStored, letGo, losesUntold, store as storeQueue } from '../state/outbox.js'
import { pushToast } from '../state/toastStore.js'
import { askToLeave } from '../state/uiStore.js'
import { looksFirstRun } from '../utils/onboarding.js'
import { forgetPictures } from '../utils/keptPictures.js'
import { forgetPeople } from '../services/feedService.js'
import { pressOnNotice } from '../utils/readFirst.js'
import { termsDue } from '../utils/terms.js'
import { flaggedDids, mayWrite, pageLeaves, pageSignedIn, pageStartsWith, readFlag, readNote, removeFlag, sayAfterReload, watchDeletion } from '../state/deletionStore.js'
import { POLICY_DATE, TERMS_VERSION } from '../constants/legalFacts.js'
import { eraseAccountOnDevice, heardDeleted, pauseDeletion } from '../services/accountDeletionService.js'

const useBackend = import.meta.env.VITE_USE_BACKEND_OAUTH !== 'false'

const SESSION_HINT = 'tracker-had-session'

// Synchronous hint (from a prior successful auth) so the UI can boot straight
// into the app chrome instead of a blank splash before the async session check
// resolves. Not a security signal — purely a loading-state optimization.
// Read once, as the page loads: the session check writes the hint for whoever
// it finds, and the boot screen asks what was here before that (a sign-in
// that has just come back had none), so its chrome doesn't change under it.
// Whatever else writes the hint (a sign-out, a switch) reloads the page.
// The built page reads it too, by name, before any of this has loaded
// (vite.config.js, screenAhead).
const HAD_SESSION = (() => {
  try {
    return localStorage.getItem(SESSION_HINT) === '1'
  } catch {
    return false
  }
})()
export function hadSession() {
  return HAD_SESSION
}

// Was this page opened as the way back from a sign-in this browser started
// (oauth-client-backend.js#isSignInReturn)? Read as the page loads, before
// initialize() takes the session off the address. Someone is about to be
// signed in, so the boot screen draws the app's frame rather than a visitor's
// plain page; like the hint above, it decides nothing but how loading looks.
const SIGNING_IN = (() => {
  try {
    return typeof window !== 'undefined' && isSignInReturn(window.location.search)
  } catch {
    return false
  }
})()
export function signingIn() {
  return SIGNING_IN
}

function rememberSession(authed) {
  try {
    if (authed) localStorage.setItem(SESSION_HINT, '1')
    else localStorage.removeItem(SESSION_HINT)
  } catch {}
}

let _client = null
let _state = {
  isReady: false,
  isAuthenticated: false,
  session: null,
  authError: null,
  signInFailed: null, // the error a sign-in this browser started came back with
  offline: false,
  needsSignIn: false,
  signInReason: null,
  accounts: [],
  termsAccepted: null,
  contact: { offered: false, held: false },
  moderator: false,
  hostsGroups: false,
}
let _initPromise = null
let _watching = false
const _subs = new Set()

function setState(patch) {
  _state = { ..._state, ...patch }
  _subs.forEach((fn) => fn(_state))
}

/** The one client, for what runs before React does (main.jsx). */
export function getOAuthClient() {
  return getClient()
}

// What the client holds about the terms and the email, for the state.
const termsOf = (client) => ({
  termsAccepted: Number.isInteger(client.termsAtLaunch) ? client.termsAtLaunch : null,
  contact: {
    offered: client.capabilities?.email === true,
    held: client.email?.held === true,
  },
  // A moderator (D-66): the backend's MODERATOR_DIDS names this account. It
  // only decides what is drawn; the server checks every action itself.
  moderator: client.capabilities?.moderator === true,
  // The groups started here are on a host we run, so whoever looks after it
  // has Groups we host in Settings (D-70).
  hostsGroups: client.capabilities?.hostsGroups === true,
})

function getClient() {
  if (!_client) {
    if (!useBackend) {
      console.warn('[auth] VITE_USE_BACKEND_OAUTH=false but only the backend client ships; using it anyway.')
    }
    _client = new BackendOAuthClient()
  }
  return _client
}

// Mirror the client's offline / needs-sign-in flags, and recheck an offline
// session when the network or the app comes back. Attached once.
function watchClient(client) {
  if (_watching) return
  _watching = true
  client.onAccountsChange((accounts) => setState({ accounts }))
  // The account's data was deleted, on another device or by a call of this
  // one's whose answer was lost: gone from here too, then said.
  client.onDataDeleted(async (did) => {
    const r = await heardDeleted(did, client)
    if (r.running) return
    if (r.inUse && typeof window !== 'undefined') {
      if (r.words) sayAfterReload(r.words)
      rememberSession(!!client.nextAccount())
      pageLeaves()
      window.location.replace('/')
      return
    }
    setState({ accounts: client.accounts() })
    if (r.words) pushToast(r.words, 'info', 8000)
  })
  watchDeletion(() => (_state.isAuthenticated ? client.userDid : null))
  client.onChange((s) => {
    if (!_state.isAuthenticated) return
    const wasOffline = _state.offline
    setState({ offline: s.offline, needsSignIn: s.needsSignIn, signInReason: s.signInReason, session: s.session || _state.session, ...termsOf(client) })
    // Back from an offline launch: the spaces probe ran without the backend
    // (or on cached capabilities), so ask again now that it can answer.
    if (wasOffline && !s.offline) {
      refreshSpaces().catch(() => {})
      askAboutOthers(client)
    }
  })
  if (typeof window === 'undefined') return
  const recheck = () => {
    if (_state.isAuthenticated && _state.offline) client.revalidate().catch(() => {})
  }
  window.addEventListener('online', recheck)
  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') recheck()
    })
  }
}

// Which of the other accounts' sessions still stand, once a visit: one of
// them may have been deleted on another device.
let _askedAboutOthers = false
async function askAboutOthers(client) {
  try {
    await client.settled?.()
    if (_askedAboutOthers || client.offline || (typeof navigator !== 'undefined' && navigator.onLine === false)) return
    _askedAboutOthers = true
    await client.checkAccounts()
  } catch {
    /* the Accounts sheet asks again */
  }
}

// The account this page most likely opens as (oauth-client-backend.js#ACTIVE_DID_KEY).
function likelyDid() {
  try {
    return localStorage.getItem('tracker-backend-did')
  } catch {
    return null
  }
}

// May the app open as `did` before the backend has answered about its session
// (oauth-client-backend.js#initialize)? Only where nothing it could be told
// would have drawn another page than the account's own: no deletion is under
// way on this device, the terms this account last accepted (`saved`, its
// profile as last confirmed) are the ones in force, and the device's copy is
// of an account that is set up, not one first run may be next for. Should the
// answer have the terms due after all, they are asked for at the next launch,
// which finds them so in the profile and waits: never over an open draft.
async function opensAhead(did, saved) {
  const accepted = saved.terms?.accepted
  if (!Number.isInteger(accepted) || termsDue(accepted)) return false
  if (readNote() || flaggedDids().length) return false
  const copy = await copyAhead(did)
  return !!copy?.trackers && !looksFirstRun(copy)
}

async function ensureInit() {
  if (_initPromise) return _initPromise
  _initPromise = (async () => {
    const client = getClient()
    watchClient(client)
    // Read while the backend is asked about the session (trackerStore#
    // initTrackers paints it).
    warmCopy(likelyDid())
    sweepCopies()
    try {
      const { authenticated, session, deleted } = await client.initialize({ ahead: opensAhead })
      if (!authenticated) warmCopy(null)
      if (deleted) return // the page is on its way to whoever is next (onDataDeleted)
      rememberSession(authenticated)
      if (authenticated) {
        pageStartsWith(client.userDid)
        if (client.signedInNow) pageSignedIn(client.signedInNow)
      }
      setState({
        isReady: true,
        isAuthenticated: authenticated,
        session,
        authError: client.authError || null,
        signInFailed: client.signInFailed || null,
        offline: authenticated && client.offline,
        needsSignIn: authenticated && client.needsSignIn,
        signInReason: authenticated ? client.signInReason : null,
        accounts: client.accounts(),
        ...(authenticated ? termsOf(client) : {}),
      })
      askAboutOthers(client)
    } catch (e) {
      rememberSession(false)
      setState({ isReady: true, isAuthenticated: false, session: null, authError: e.message, offline: false, needsSignIn: false, signInReason: null, accounts: client.accounts() })
    }
  })()
  return _initPromise
}

/**
 * Sign out of the account you're in, then leave nothing of it behind in this
 * tab: the tracker
 * store (and on this device its snapshot and the check-in times), the
 * spaces store (and its cache), the Books and Films records read and what was
 * read of other people are reset, the pictures the worker keeps go
 * (utils/keptPictures.js), and the
 * page reloads to '/', which
 * also clears every module cache that has no reset of its own (notifications,
 * levels, profiles). Queued writes stay in the outbox, keyed by DID, and sync
 * the next time this account signs in: they are unsynced work, space records
 * included.
 *
 * A clock running on a space tracker exists only in this device's store, so
 * its session is committed first. When it can't be (its tracker hasn't
 * loaded, or is archived), the first call refuses and says so, and a second
 * within a minute, once that was up long enough to read (utils/readFirst.js),
 * signs out and loses it, as `{ discardClock: true }` does.
 * `{ reload: false }` skips the reload (tests; nothing in the app needs it).
 *
 * A change the browser wouldn't store goes with the page. It is sent first;
 * when it can't be, the call refuses with `reason: 'unkept'` and how many
 * (`unkept`), unless as many were accepted: `{ unkept }`.
 *
 * When another account is signed in on this device the reload carries on as
 * it (the client moved the active pointer), and the browser's push
 * subscription stays, since it may be that account's reminders.
 * Resolves { ok, next }: the DID carried on as, or null.
 */
let _clockWarnedAt = -Infinity
async function signOutEverywhere(opts) {
  const reload = opts?.reload !== false
  const pressed = performance.now()
  if (!(await settleLocalClock())) {
    const press = opts?.discardClock === true ? 'answer' : pressOnNotice(pressed, _clockWarnedAt)
    if (press === 'ask') {
      _clockWarnedAt = performance.now()
      pushToast('The running clock is only on this device and can’t be saved yet. Sign out again to discard it.', 'info', 6000)
    }
    if (press !== 'answer') return { ok: false, reason: 'clock' }
  }
  _clockWarnedAt = -Infinity
  const unkept = await unkeptChanges()
  if (unkept > (Number(opts?.unkept) || 0)) return { ok: false, reason: 'unkept', unkept }
  const client = getClient()
  const carryOn = !!client.nextAccount()
  letGo()
  pageLeaves()
  const { next } = await client.signOut()
  const pictures = forgetPictures()
  resetTrackers({ forgetSnapshot: true, keepDeviceSubscription: carryOn })
  resetSpaces({ forgetCache: true })
  resetLibraries()
  resetModeration()
  resetPrivatePhotos()
  resetGroups({ forgetCache: true })
  forgetPeople()
  rememberSession(!!next)
  setState({ isAuthenticated: false, session: null, offline: false, needsSignIn: false, signInReason: null, accounts: client.accounts() })
  // Reminders (P6.3): the browser's push subscription is dropped before the
  // reload can cut it off (offline, the backend's logout couldn't delete it).
  await settleDeviceSignOut()
  await Promise.all([copiesGone(), pictures])
  if (reload && typeof window !== 'undefined') window.location.replace('/')
  return { ok: true, next: next || null }
}

const wait = (ms) => new Promise((r) => setTimeout(r, ms))
// How long a switch waits for the account you're in to send what it queued.
const SWITCH_FLUSH_MS = 4000

/**
 * What the account you're in still has queued, after trying to send it (at
 * most SWITCH_FLUSH_MS): `pending`, how many changes leaving it for another
 * account would hold back until it is back, and `unkept`, how many of them
 * only this page has, which leaving it loses (state/outbox.js#countUnstored).
 * None signed out.
 */
async function changesLeft() {
  const from = getClient().userDid
  if (!from || readFlag(from)) return { pending: 0, unkept: 0 } // being deleted: nothing of it will sync
  await Promise.race([flush({ asks: true }).catch(() => {}), wait(SWITCH_FLUSH_MS)])
  await storeQueue()
  return { pending: await countOps(from).catch(() => 0), unkept: countUnstored(from) }
}

/** The `unkept` of changesLeft, at once when everything is stored. */
const unkeptChanges = async () => (isStored() ? 0 : (await changesLeft()).unkept)

/**
 * May the page go to another site, to come back as a new one? Resolves true
 * at once unless it holds a change nobody else has: that is sent first, and
 * when it can't be the person is asked (screens/accounts/LeaveSheet.jsx).
 */
let _asking = null
async function mayLeave() {
  if (!losesUntold()) return true
  _asking ||= (async () => {
    const unkept = await unkeptChanges()
    const yes = !unkept || (await askToLeave(unkept))
    if (yes) letGo()
    return yes
  })().finally(() => (_asking = null))
  return _asking
}

/** Sign in, or again. `opts.redirectPath`: where OAuth returns (default: this page's path). */
function login(handle, opts) {
  const go = () => {
    pauseDeletion()
    return getClient().signIn(handle, opts)
  }
  return losesUntold() ? mayLeave().then((yes) => (yes ? go() : undefined)) : go()
}

/**
 * Keep that the account in use accepted the terms as shown
 * (constants/legal.js's version and date), turning the newsletter on when
 * `news` is true. Resolves `{ ok: true }`, and the gate lets the app through;
 * `{ ok: false, reason }` ('offline' with no answer, else 'failed') with
 * nothing changed. Never for an account on its way out (deletionStore).
 */
async function acceptTerms({ news } = {}) {
  const client = getClient()
  const did = client.userDid
  if (!did || !mayWrite(did)) return { ok: false, reason: 'failed' }
  try {
    await client.acceptTerms({ version: TERMS_VERSION, policyDate: POLICY_DATE, ...(news === true ? { news: true } : {}) })
    return { ok: true }
  } catch (e) {
    return { ok: false, reason: e?.status === 0 ? 'offline' : 'failed' }
  }
}

/** oauth-client-backend.js#requestAccess; resolves `{ stayed: true }` when the person would rather not leave. */
async function requestAccess(collections, opts) {
  return (await mayLeave()) ? getClient().requestAccess(collections, opts) : { stayed: true }
}

/**
 * Move to another account signed in on this device: the page reloads as it
 * (every per-account cache is keyed by DID, the snapshot and a clock running
 * only here included, so nothing needs settling). What the account you're in
 * still has queued is sent first; when some of it can't be, it resolves
 * `{ ok: false, reason: 'pending', pending, unkept }` and `{ leavePending: true }`
 * switches anyway (the ops stay in the outbox, keyed by DID, and drain when
 * that account is back). Otherwise the client's answer (switchTo):
 * `reason` 'signed-out' or 'reauth' when it didn't move. `{ to }` is where
 * the reload lands (default Home).
 */
async function switchAccount(toDid, opts = {}) {
  const client = getClient()
  const from = client.userDid
  if (!toDid || toDid === from) return { ok: true, same: true }
  if (from && !opts.leavePending) {
    const { pending, unkept } = await changesLeft()
    if (pending) return { ok: false, reason: 'pending', pending, unkept }
  }
  const r = await client.switchTo(toDid)
  setState({ accounts: client.accounts() })
  if (!r.ok) return r
  pauseDeletion()
  letGo()
  pageLeaves()
  rememberSession(true)
  // `to`: a same-origin path to land on (the sign-in page's deep link), else Home.
  const to = typeof opts.to === 'string' && /^\/(?!\/)/.test(opts.to) ? opts.to : '/'
  if (opts.reload !== false && typeof window !== 'undefined') window.location.replace(to)
  return r
}

/**
 * Sign out of another account signed in on this device. Its snapshot, its
 * check-in times and its spaces cache go, as signing out of the account
 * you're in does; its queued writes stay. A clock of its own running only on
 * this device would go too, so the first call refuses with `reason: 'clock'`
 * and `{ discardClock: true }` goes ahead. Resolves { ok }.
 */
async function signOutAccount(otherDid, opts = {}) {
  const client = getClient()
  if (!otherDid || otherDid === client.userDid) return { ok: false }
  if (!opts.discardClock && deviceClockOf(otherDid)) return { ok: false, reason: 'clock' }
  await client.signOutAccount(otherDid)
  forgetAccountOnDevice(otherDid, { keepDeviceSubscription: true })
  forgetSpacesCacheOf(otherDid)
  forgetGroupsCacheOf(otherDid)
  await forgetPictures()
  setState({ accounts: client.accounts() })
  return { ok: true }
}

/** What forgetting an account would lose: `{ unsent, flagged }`, its changes never sent and a deletion begun. */
async function forgetCosts(otherDid) {
  return { unsent: await countOps(otherDid).catch(() => 0), flagged: !!readFlag(otherDid) }
}

/**
 * Take a signed-out account off this device, with everything it left here
 * (accountDeletionService#eraseAccountOnDevice: its queue too). Resolves
 * false for the account in use or one still signed in, and when the device
 * wouldn't let go of all of it: then it is still listed.
 */
async function forgetAccount(otherDid) {
  const client = getClient()
  const entry = client.accounts().find((a) => a.did === otherDid)
  if (!entry || entry.signedIn || entry.active) return false
  const { ok } = await eraseAccountOnDevice(otherDid, { client })
  if (ok) removeFlag(otherDid)
  setState({ accounts: client.accounts() })
  return ok
}

// For scripts/check-account-deletion.mjs, which has pages and no React.
export { acceptTerms, changesLeft, ensureInit as startAuth, forgetAccount, forgetCosts, login, mayLeave, requestAccess, signOutAccount, signOutEverywhere, switchAccount, unkeptChanges }

// Stable across renders, so an effect can depend on it.
const checkAccounts = () => getClient().checkAccounts()

export function useAuth() {
  const [, setLocal] = useState(_state)
  useEffect(() => {
    _subs.add(setLocal)
    ensureInit()
    return () => {
      _subs.delete(setLocal)
    }
  }, [])

  // Legacy callers pass the click event (onClick={logout}); it has no
  // `reload` or `discardClock`, so it behaves like the default.
  const logout = (opts) => signOutEverywhere(opts)
  // Ask the backend about the session now (the shell's Retry, or a resync).
  const revalidate = () => getClient().revalidate()
  const hasWriteAccess = (collection) => getClient().hasWriteAccess(collection)

  return {
    ..._state,
    oauthClient: getClient(),
    login,
    logout,
    revalidate,
    hasWriteAccess,
    requestAccess,
    mayLeave,
    acceptTerms,
    switchAccount,
    changesLeft,
    unkeptChanges,
    signOutAccount,
    forgetAccount,
    forgetCosts,
    checkAccounts,
  }
}
