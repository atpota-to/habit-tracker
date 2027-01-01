// Check-in reminders by web push: the browser and the backend (plan P6.3,
// docs/design/reminders.md). NET + BFF.
//
// The browser half: is web push possible here (pushSupport), notification
// permission (notificationPermission, watchPermission), the service worker's
// PushSubscription (subscribeDevice, deviceSubscription,
// dropDeviceSubscription) and its messages (listenToWorker: a pressed
// reminder, a subscription the push service replaced). The backend half, signed in with
// the BFF session token like reportService: the VAPID public key
// (getPushConfig), and one check-in's reminder on this browser
// (putReminder, deleteReminder, reminderStatus). What was last sent per
// check-in is remembered here per account (sentFingerprint), so a re-send only
// happens when something changed.
//
// The schedule a reminder sends holds this device's times or window and time
// zone: decision D-1's note. It goes to the backend's private tables, never to
// the PDS. The pure parts are utils/reminders.js; the page's flow is
// hooks/useReminders.js; the worker's push handler is public/sw-push.js.
//
// This module imports nothing from src/state, so state/checkinDevice.js can
// call dropDeviceSubscription on sign-out. It also loads under plain Node (the
// check scripts import checkinDevice.js), so nothing at its top level reads a
// browser global, and `import.meta.env` may be absent there.

import { pushSupportFrom, isIosLike } from '../utils/reminders.js'

const ENV = import.meta.env || {}
const BACKEND_URL = String(ENV.VITE_BACKEND_URL || '').replace(/\/+$/, '')

const CONFIG_KEY = 'tracker-push-config'
const SENT_KEY = (did) => `tracker-push-sent-${did}`
const READY_WAIT_MS = 4000

/* ==========================================================================
   Dev only: stand in for the browser and a configured server
   ========================================================================== */
// The preview harness runs the dev server, where no service worker is
// registered and the fake BFF has no VAPID key, so it can only ever show "not
// set up yet". `?push=<state>` on the page's address stands in for the rest:
//   unsupported · ios · default (not asked yet) · granted · denied
// with a configured server and a subscription that needs no network.
// import.meta.env.DEV is false in a build, so a build never takes this path.

const PREVIEW_STATES = ['unsupported', 'ios', 'default', 'granted', 'denied']
const PREVIEW_KEY = 'BPreviewPreviewPreviewPreviewPreviewPreviewPreviewPreviewPreviewPreviewPreviewPreviewPrev'
const PREVIEW_ENDPOINT = 'https://fcm.googleapis.com/fcm/send/preview'
const previewDevice = { permission: null, subscribed: null }

function preview() {
  if (!import.meta.env || !import.meta.env.DEV || typeof window === 'undefined') return null
  try {
    const v = new URLSearchParams(window.location.search).get('push')
    return PREVIEW_STATES.includes(v) ? v : null
  } catch {
    return null
  }
}

function previewPermission(p) {
  return previewDevice.permission || (p === 'default' || p === 'denied' ? p : 'granted')
}

function previewSubscription() {
  return {
    endpoint: PREVIEW_ENDPOINT,
    toJSON: () => ({ endpoint: PREVIEW_ENDPOINT, keys: { p256dh: 'preview', auth: 'preview' } }),
    unsubscribe: async () => {
      previewDevice.subscribed = false
      return true
    },
  }
}

/* ==========================================================================
   The browser
   ========================================================================== */

/** Is the page running as an installed app (home screen, standalone window)? */
function isStandalone() {
  try {
    return window.matchMedia?.('(display-mode: standalone)').matches === true || window.navigator.standalone === true
  } catch {
    return false
  }
}

/** 'ok' | 'unsupported' | 'ios-home-screen' (utils/reminders.js#pushSupportFrom). */
export function pushSupport() {
  const p = preview()
  if (p === 'unsupported') return 'unsupported'
  if (p === 'ios') return 'ios-home-screen'
  if (p) return 'ok'
  if (typeof window === 'undefined' || typeof navigator === 'undefined') return 'unsupported'
  return pushSupportFrom({
    secure: window.isSecureContext !== false,
    serviceWorker: 'serviceWorker' in navigator,
    pushManager: 'PushManager' in window,
    notification: 'Notification' in window,
    ios: isIosLike(navigator),
    standalone: isStandalone(),
  })
}

/** 'default' | 'granted' | 'denied' | 'unsupported'. */
export function notificationPermission() {
  const p = preview()
  if (p) return p === 'unsupported' || p === 'ios' ? 'unsupported' : previewPermission(p)
  if (typeof Notification === 'undefined') return 'unsupported'
  const v = Notification.permission
  return v === 'granted' || v === 'denied' ? v : 'default'
}

/**
 * Call `onChange(permission)` when notification permission changes (the
 * Permissions API where there is one, and on coming back to the page, since
 * the setting lives in the browser's own settings). Returns an unsubscribe.
 */
export function watchPermission(onChange) {
  if (typeof window === 'undefined') return () => {}
  let status = null
  let live = true
  const fire = () => live && onChange(notificationPermission())
  try {
    navigator.permissions
      ?.query({ name: 'notifications' })
      .then((s) => {
        if (!live) return
        status = s
        status.addEventListener?.('change', fire)
      })
      .catch(() => {})
  } catch {}
  // Safari and iOS don't fire the Permissions API's change for notifications:
  // coming back to the page (or its window) reads it again.
  const onVisible = () => document.visibilityState === 'visible' && fire()
  document.addEventListener('visibilitychange', onVisible)
  window.addEventListener('focus', fire)
  return () => {
    live = false
    status?.removeEventListener?.('change', fire)
    document.removeEventListener('visibilitychange', onVisible)
    window.removeEventListener('focus', fire)
  }
}

/**
 * Messages from the service worker (public/sw-push.js):
 *   'reminder:open'     a reminder was pressed while the app was open:
 *                       onOpen(path) routes there in the app (so a form's
 *                       leave guard still asks) and returns true when it did;
 *                       the worker navigates the window itself otherwise
 *   'reminders:resync'  the push service changed this browser's
 *                       subscription: onResync() sends the schedules again
 * Returns an unsubscribe.
 */
export function listenToWorker({ onOpen, onResync } = {}) {
  if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) return () => {}
  const sw = navigator.serviceWorker
  const onMessage = (e) => {
    const data = e?.data
    if (!data || typeof data !== 'object') return
    if (data.type === 'reminder:open') {
      let done = false
      try {
        done = typeof onOpen === 'function' && onOpen(String(data.path || '')) === true
      } catch {}
      try {
        e.ports?.[0]?.postMessage({ ok: done })
      } catch {}
    } else if (data.type === 'reminders:resync') {
      onResync?.()
    }
  }
  sw.addEventListener('message', onMessage)
  try {
    sw.startMessages?.()
  } catch {}
  return () => sw.removeEventListener('message', onMessage)
}

// Ask for permission. Call it straight from the press, before any other await:
// Safari only shows the prompt inside the user's gesture.
function requestPermission() {
  const p = preview()
  if (p) {
    if (previewPermission(p) === 'default') previewDevice.permission = 'granted'
    return Promise.resolve(previewPermission(p))
  }
  if (typeof Notification === 'undefined') return Promise.resolve('unsupported')
  return new Promise((resolve) => {
    // Old Safari takes a callback; everything else returns a promise.
    const r = Notification.requestPermission((v) => resolve(v))
    if (r && typeof r.then === 'function') r.then(resolve, () => resolve(notificationPermission()))
  })
}

// The app's service worker registration, or null (none yet, or a dev build).
async function registration() {
  if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) return null
  try {
    const reg = await navigator.serviceWorker.getRegistration()
    if (reg) return reg
    // Installing on a first visit: wait a little for it, never forever.
    return await Promise.race([navigator.serviceWorker.ready, new Promise((r) => setTimeout(() => r(null), READY_WAIT_MS))])
  } catch {
    return null
  }
}

function keyBytes(base64url) {
  const s = String(base64url || '').replace(/-/g, '+').replace(/_/g, '/')
  const raw = atob(s + '='.repeat((4 - (s.length % 4)) % 4))
  return Uint8Array.from(raw, (c) => c.charCodeAt(0))
}

function sameKey(a, b) {
  if (!a || !b) return false
  const x = new Uint8Array(a)
  return x.length === b.length && x.every((v, i) => v === b[i])
}

/** This browser's push subscription for the app, or null. */
export async function deviceSubscription() {
  const p = preview()
  if (p) return previewDevice.subscribed !== false && previewPermission(p) === 'granted' ? previewSubscription() : null
  const reg = await registration()
  try {
    return (await reg?.pushManager?.getSubscription()) || null
  } catch {
    return null
  }
}

/**
 * Get this browser subscribed with the backend's key, asking for permission
 * first when it hasn't been asked. Call it from the switch's press.
 * Returns { ok: true, subscription } or { ok: false, reason } where reason is
 * 'denied' | 'dismissed' | 'no-worker' | 'failed'.
 */
export async function subscribeDevice(publicKey) {
  let permission = notificationPermission()
  if (permission === 'default') permission = await requestPermission()
  if (permission !== 'granted') return { ok: false, reason: permission === 'denied' ? 'denied' : 'dismissed' }
  if (preview()) {
    previewDevice.subscribed = true
    return { ok: true, subscription: previewSubscription() }
  }
  const reg = await registration()
  if (!reg?.pushManager) return { ok: false, reason: 'no-worker' }
  try {
    const key = keyBytes(publicKey)
    let sub = await reg.pushManager.getSubscription()
    // Subscribed with another key (the backend's keys were changed): start over.
    if (sub && !sameKey(sub.options?.applicationServerKey, key)) {
      await sub.unsubscribe().catch(() => {})
      sub = null
    }
    if (!sub) sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key })
    return { ok: true, subscription: sub }
  } catch {
    return { ok: false, reason: notificationPermission() === 'denied' ? 'denied' : 'failed' }
  }
}

/**
 * Sign-out: this browser stops being reminded for anyone. Local only (the
 * backend's logout deletes the account's subscriptions itself), so it works
 * after the session token is gone. Never throws.
 */
export async function dropDeviceSubscription() {
  if (preview()) {
    previewDevice.subscribed = false
    return
  }
  try {
    if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) return
    const reg = await navigator.serviceWorker.getRegistration()
    const sub = await reg?.pushManager?.getSubscription()
    if (sub) await sub.unsubscribe()
  } catch {}
}

/* ==========================================================================
   The backend
   ========================================================================== */

// `said`: the backend itself answered that reminders are off (its route is
// there and says configured: false), rather than having no such route.
const UNCONFIGURED = { status: 'unconfigured', publicKey: null, said: false }
const UNCONFIGURED_SAID = { status: 'unconfigured', publicKey: null, said: true }
let _config = null
let _configP = null

function readCachedConfig() {
  try {
    const c = JSON.parse(localStorage.getItem(CONFIG_KEY) || 'null')
    if (c?.status === 'configured' && typeof c.publicKey === 'string' && c.publicKey) return { status: 'configured', publicKey: c.publicKey }
    if (c?.status === 'unconfigured') return c.said === true ? UNCONFIGURED_SAID : UNCONFIGURED
  } catch {}
  return null
}

/**
 * The backend's reminder setup as last known, without asking:
 * { status: 'loading' | 'configured' | 'unconfigured', publicKey, said? }.
 * 'loading' means nothing is known yet (call getPushConfig).
 */
export function cachedPushConfig() {
  if (preview()) return { status: 'configured', publicKey: PREVIEW_KEY }
  if (!BACKEND_URL) return UNCONFIGURED
  return _config || readCachedConfig() || { status: 'loading', publicKey: null }
}

/**
 * Ask the backend (GET /push/config): { status, publicKey, said } where status
 * is 'configured' | 'unconfigured' | 'unknown' (it couldn't be asked: offline,
 * or the server failed; a remembered answer is used instead when there is
 * one). `said` is true when the backend's own route answered "not set up"
 * (so anything this device left there can still be deleted). Never throws.
 */
export async function getPushConfig() {
  if (preview()) return cachedPushConfig()
  if (!BACKEND_URL) return UNCONFIGURED
  if (!_configP) {
    _configP = (async () => {
      try {
        const res = await fetch(`${BACKEND_URL}/push/config`, { headers: { accept: 'application/json' } })
        // A backend from before reminders has no such route: not set up.
        if (res.status === 404) return remember(UNCONFIGURED)
        if (!res.ok) throw new Error(`push config ${res.status}`)
        const data = await res.json().catch(() => ({}))
        const ok = data?.configured === true && typeof data.publicKey === 'string' && data.publicKey
        if (ok) return remember({ status: 'configured', publicKey: data.publicKey })
        return remember(data?.success === true && data.configured === false ? UNCONFIGURED_SAID : UNCONFIGURED)
      } catch {
        return _config || readCachedConfig() || { status: 'unknown', publicKey: null }
      } finally {
        _configP = null
      }
    })()
  }
  return _configP
}

function remember(config) {
  _config = config
  try {
    localStorage.setItem(CONFIG_KEY, JSON.stringify(config))
  } catch {}
  return config
}

async function call(oauthClient, body) {
  if (preview()) return { success: true, remaining: 0, subscribed: true, checkins: [], nextDueAt: null, preview: true }
  if (!BACKEND_URL) throw new Error('Reminders aren’t set up.')
  await oauthClient?.settled?.() // a launch may still be asking about the session
  const token = oauthClient?.sessionToken
  if (!token) throw new Error('You need to be signed in.')
  const res = await fetch(`${BACKEND_URL}/push/subscription`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })
  const data = await res.json().catch(() => ({}))
  if (!res.ok || data?.success === false) {
    const err = new Error(data?.error || `Reminders failed (${res.status})`)
    err.status = res.status
    throw err
  }
  return data
}

const subscriptionJson = (sub) => (typeof sub?.toJSON === 'function' ? sub.toJSON() : sub)

/** Turn one check-in's reminder on (or update it) for this browser. Resolves { nextDueAt }; throws on failure. */
export async function putReminder(oauthClient, subscription, schedule) {
  const data = await call(oauthClient, { action: 'put', subscription: subscriptionJson(subscription), schedule })
  return { nextDueAt: data.nextDueAt || null }
}

/**
 * Turn one check-in's reminder off for this browser (checkinId), or all of
 * them (null). Resolves { remaining }: how many this browser still has.
 */
export async function deleteReminder(oauthClient, endpoint, checkinId = null) {
  const data = await call(oauthClient, { action: 'delete', endpoint, checkinId })
  return { remaining: Number.isInteger(data.remaining) ? data.remaining : 0 }
}

/** What the backend reminds this browser about: { subscribed, checkins: [{ checkinId, nextDueAt }] }. */
export async function reminderStatus(oauthClient, endpoint) {
  const data = await call(oauthClient, { action: 'status', endpoint })
  if (data.preview) return { subscribed: true, checkins: null }
  return { subscribed: data.subscribed === true, checkins: Array.isArray(data.checkins) ? data.checkins : [] }
}

/* ==========================================================================
   What this device last sent, per account
   ========================================================================== */

function readSent(did) {
  try {
    const v = JSON.parse(localStorage.getItem(SENT_KEY(did)) || 'null')
    return v && typeof v === 'object' && v.checkins && typeof v.checkins === 'object' ? v : { endpoint: null, checkins: {} }
  } catch {
    return { endpoint: null, checkins: {} }
  }
}

function writeSent(did, value) {
  try {
    localStorage.setItem(SENT_KEY(did), JSON.stringify(value))
  } catch {}
}

/** The subscription endpoint this browser last sent a schedule with for the account, or null. */
export function sentEndpoint(did) {
  if (!did) return null
  const e = readSent(did).endpoint
  return typeof e === 'string' && e ? e : null
}

/** The fingerprint last sent for a check-in from this browser ('' for none, or a different subscription). */
export function sentFingerprint(did, checkinId, endpoint) {
  if (!did) return ''
  const s = readSent(did)
  return s.endpoint && s.endpoint === endpoint ? s.checkins[checkinId] || '' : ''
}

export function rememberSent(did, checkinId, fingerprint, endpoint) {
  if (!did || !checkinId) return
  const s = readSent(did)
  const checkins = s.endpoint === endpoint ? { ...s.checkins } : {}
  checkins[checkinId] = fingerprint
  writeSent(did, { endpoint, checkins })
}

export function forgetSent(did, checkinId) {
  if (!did) return
  const s = readSent(did)
  if (!(checkinId in s.checkins)) return
  const checkins = { ...s.checkins }
  delete checkins[checkinId]
  writeSent(did, { ...s, checkins })
}

/** Sign-out: forget what was sent for this account on this device. */
export function forgetPushAccount(did) {
  if (!did) return
  try {
    localStorage.removeItem(SENT_KEY(did))
  } catch {}
}
