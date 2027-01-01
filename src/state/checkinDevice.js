// Device-local check-in settings (decisions D-1, D-2, D-17).
//
// The check-ins record on the PDS holds only the SHAPE of each schedule. What
// would publish a routine is kept here, in this browser's localStorage, keyed
// by DID so accounts don't bleed:
//   - each check-in's clock times (a `times` schedule) and its random window (a
//     `random` schedule), with when they were last set here (`at`): where the
//     account has a private space the tracker store keeps them in step with its
//     other devices through it (D-49), and everything still reads them here;
//   - whether this device reminds you;
//   - Later: the cards put off within one check-in on one day;
//   - Let go: last night's unfinished occurrences this device chose not to
//     catch up on (D1b "Let it go"), so Home, the sidebar's next check-in and
//     the check-in route all stop offering them (utils/homeModel.js#withLetGo).
// Reminders, Later and Let go are this device's alone. Without a private space
// a second device starts with no times either, and asks for them there.
//
// Keyboard shortcuts on/off (D-17) live here too, but device-wide rather than
// per account: whether single-key shortcuts suit you depends on the keyboard
// and assistive tech in front of you, and the signed-out pages read it before
// there is a DID.
//
// One-directional like spaceStore: this module imports nothing from the
// tracker store, so trackerStore can bind it to the signed-in DID and clean up
// after a deleted check-in. The snapshot is immutable and replaced on every
// change, so `useSyncExternalStore(subscribeCheckinDevice, getCheckinDevice)`
// re-renders only when something here changes.
import { useSyncExternalStore } from 'react'
import { dropDeviceSubscription, forgetPushAccount } from '../services/pushService.js'

export const CHECKIN_DEVICE_KEYS = {
  settings: (did) => `tracker-checkin-device-${did}`,
  later: (did) => `tracker-checkin-later-${did}`,
  letGo: (did) => `tracker-home-letgo-${did}`,
  shortcuts: 'tracker-keyboard-shortcuts',
}

// Later is about today and the catch-up morning after; anything older than
// this is dead weight and is pruned on the next write.
const LATER_KEEP_DAYS = 14
// A let-go key only matters until the catch-up closes (noon the next day).
const LET_GO_KEEP_DAYS = 3

// 'HH:MM' or 'H:MM' (utils/checkin.js#parseClock reads both); stored padded.
const TIME_RE = /^([01]?\d|2[0-3]):([0-5]\d)$/
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/

let did = null
let snap = freshSnapshot(null)
const listeners = new Set()

function readJson(key, fallback) {
  try {
    const s = localStorage.getItem(key)
    const v = s ? JSON.parse(s) : null
    return v && typeof v === 'object' && !Array.isArray(v) ? v : fallback
  } catch {
    return fallback
  }
}
function writeJson(key, value) {
  try {
    localStorage.setItem(key, JSON.stringify(value))
  } catch {}
}
function readShortcuts() {
  try {
    return localStorage.getItem(CHECKIN_DEVICE_KEYS.shortcuts) !== '0'
  } catch {
    return true
  }
}

// '<checkinId>|<YYYY-MM-DD>|<n>', as utils/homeModel.js#letGoKey writes them.
const LET_GO_RE = /^[^|]+\|\d{4}-\d{2}-\d{2}\|\d+$/
function readLetGo(d) {
  try {
    const raw = JSON.parse(localStorage.getItem(CHECKIN_DEVICE_KEYS.letGo(d)) || '[]')
    return Array.isArray(raw) ? [...new Set(raw.filter((k) => typeof k === 'string' && LET_GO_RE.test(k)))] : []
  } catch {
    return []
  }
}

function freshSnapshot(d) {
  return {
    did: d,
    checkins: d ? readJson(CHECKIN_DEVICE_KEYS.settings(d), {}) : {},
    later: d ? readJson(CHECKIN_DEVICE_KEYS.later(d), {}) : {},
    letGo: d ? readLetGo(d) : [],
    keyboardShortcuts: readShortcuts(),
  }
}

function emit(next) {
  snap = next
  listeners.forEach((l) => l())
}

// Another tab of the app wrote one of our keys: pick it up.
if (typeof window !== 'undefined') {
  window.addEventListener('storage', (e) => {
    const k = e.key
    if (
      k === null ||
      k === CHECKIN_DEVICE_KEYS.shortcuts ||
      (did && (k === CHECKIN_DEVICE_KEYS.settings(did) || k === CHECKIN_DEVICE_KEYS.later(did) || k === CHECKIN_DEVICE_KEYS.letGo(did)))
    ) {
      emit(freshSnapshot(did))
    }
  })
}

// ---- lifecycle ----

// Bind to the signed-in account (trackerStore.initTrackers calls this; pass
// null on sign-out). Idempotent per DID.
export function initCheckinDevice(didArg) {
  const next = didArg || null
  if (next === did) return
  did = next
  emit(freshSnapshot(did))
}

// Sign-out: delete what this device kept for an account (its check-in times,
// windows, reminders and Later), which D-1 keeps off the PDS because it shows
// the user's routine. The device-wide shortcuts setting stays. Reminders
// (P6.3): the browser's push subscription goes too, so nothing reminds this
// device after sign-out even when the backend's logout (which deletes the
// account's subscriptions on its side) couldn't be reached. That takes a few
// round trips to the service worker: settleDeviceSignOut waits for it.
let _dropping = null
export function forgetCheckinDeviceAccount(didArg, { keepSubscription = false } = {}) {
  if (!didArg) return
  try {
    localStorage.removeItem(CHECKIN_DEVICE_KEYS.settings(didArg))
    localStorage.removeItem(CHECKIN_DEVICE_KEYS.later(didArg))
    localStorage.removeItem(CHECKIN_DEVICE_KEYS.letGo(didArg))
  } catch {}
  forgetPushAccount(didArg)
  // Another account still signed in here may be the one this browser's
  // subscription reminds (the backend keeps one owner per endpoint), so it
  // stays; the backend's logout deleted this account's own.
  if (keepSubscription) {
    if (didArg === did) emit(freshSnapshot(did))
    return
  }
  const p = dropDeviceSubscription().catch(() => {})
  _dropping = p
  p.finally(() => {
    if (_dropping === p) _dropping = null
  })
  if (didArg === did) emit(freshSnapshot(did))
}

// Sign-out, before the page reloads: wait (at most `ms`) for the browser's
// push subscription to be dropped. Never rejects.
export function settleDeviceSignOut(ms = 2000) {
  const p = _dropping
  if (!p) return Promise.resolve()
  return Promise.race([p, new Promise((r) => setTimeout(r, ms))])
}

export function subscribeCheckinDevice(listener) {
  listeners.add(listener)
  return () => listeners.delete(listener)
}

// { did, checkins: { [checkinId]: { times?, window?, at?, remind? } },
//   later: { '<checkinId>|<YYYY-MM-DD>': trackerUri[] },
//   letGo: '<checkinId>|<YYYY-MM-DD>|<n>'[], keyboardShortcuts }
export function getCheckinDevice() {
  return snap
}

export function useCheckinDevice() {
  return useSyncExternalStore(subscribeCheckinDevice, getCheckinDevice)
}

// ---- schedule settings (times, window, reminders) ----

// "07:00" style, 24h local time ("7:00" is padded), or null.
function cleanTime(t) {
  const m = TIME_RE.exec(String(t ?? '').trim())
  return m ? `${m[1].padStart(2, '0')}:${m[2]}` : null
}
const cleanTimes = (list) =>
  [...new Set((Array.isArray(list) ? list : []).map(cleanTime).filter(Boolean))].sort().slice(0, 24)
// Stored as { from, to }; the model's { start, end } (DEFAULT_RANDOM_WINDOW)
// is read too, so an editor seeded from either saves.
function cleanWindow(w) {
  const from = cleanTime(w?.from ?? w?.start)
  const to = cleanTime(w?.to ?? w?.end)
  return from && to && from !== to ? { from, to } : null
}

// This device's settings for one check-in, with defaults filled in:
// { times: string[], window: { from, to } | null, remind: boolean }.
export function deviceSettingsFor(checkinId) {
  const s = snap.checkins[checkinId] || {}
  return { times: cleanTimes(s.times), window: cleanWindow(s.window), remind: s.remind === true }
}

// Merge settings for one check-in. A field left undefined is kept; null clears
// it. `times` is sorted and de-duplicated; `window` must be two different
// "HH:MM" times, as { from, to } or { start, end } (a window past midnight,
// from > to, is allowed). Times or a window that change are stamped (`at`), so
// that the latest set on any device wins; `at` is given when they come from the
// private space. Returns false when no account is bound.
export function setCheckinDevice(checkinId, { times, window: win, remind, at } = {}) {
  if (!did || !checkinId) return false
  const all = { ...snap.checkins }
  const cur = { ...(all[checkinId] || {}) }
  const was = JSON.stringify([cur.times, cur.window])
  if (times !== undefined) {
    const list = times === null ? [] : cleanTimes(times)
    if (list.length) cur.times = list
    else delete cur.times
  }
  if (win !== undefined) {
    const w = win === null ? null : cleanWindow(win)
    if (w) cur.window = w
    else delete cur.window
  }
  if (remind !== undefined) {
    if (remind) cur.remind = true
    else delete cur.remind
  }
  if (at) cur.at = at
  else if (JSON.stringify([cur.times, cur.window]) !== was) cur.at = new Date().toISOString()
  if (Object.keys(cur).length) all[checkinId] = cur
  else delete all[checkinId]
  writeJson(CHECKIN_DEVICE_KEYS.settings(did), all)
  emit({ ...snap, checkins: all })
  return true
}

// Every check-in's times as this device has them: { [id]: { times, window, at } }.
export function deviceTimes() {
  return Object.fromEntries(
    Object.entries(snap.checkins).map(([id, s]) => [id, { times: cleanTimes(s?.times), window: cleanWindow(s?.window), at: typeof s?.at === 'string' ? s.at : null }]),
  )
}

// Drop everything this device kept for a check-in (its times, window, reminder
// and Later). trackerStore.deleteCheckin calls this.
export function forgetCheckinDevice(checkinId) {
  if (!did || !checkinId) return
  const all = { ...snap.checkins }
  delete all[checkinId]
  const later = Object.fromEntries(Object.entries(snap.later).filter(([k]) => !k.startsWith(`${checkinId}|`)))
  const letGo = snap.letGo.filter((k) => !k.startsWith(`${checkinId}|`))
  writeJson(CHECKIN_DEVICE_KEYS.settings(did), all)
  writeJson(CHECKIN_DEVICE_KEYS.later(did), later)
  if (letGo.length !== snap.letGo.length) writeLetGo(letGo)
  emit({ ...snap, checkins: all, later, letGo })
}

// ---- Later (never stored on the PDS, D-2) ----

const laterKey = (checkinId, date) => `${checkinId}|${date}`

// Local YYYY-MM-DD, `days` before today.
function dateDaysAgo(days) {
  const d = new Date()
  d.setDate(d.getDate() - days)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
function pruneLater(later) {
  const cutoff = dateDaysAgo(LATER_KEEP_DAYS)
  return Object.fromEntries(
    Object.entries(later).filter(([k, uris]) => {
      const date = k.slice(k.lastIndexOf('|') + 1)
      return Array.isArray(uris) && uris.length && date >= cutoff
    }),
  )
}

// The trackers put off in one check-in on one day, in the order they were put
// off.
export function laterFor(checkinId, date) {
  const list = snap.later[laterKey(checkinId, date)]
  return Array.isArray(list) ? list : []
}

// Put a tracker off (on = true) or take it back (on = false). trackerStore
// takes a tracker back itself when it is answered or skipped.
export function setLater(checkinId, date, trackerUri, on = true) {
  if (!did || !checkinId || !DATE_RE.test(String(date || '')) || !trackerUri) return false
  const k = laterKey(checkinId, date)
  const cur = laterFor(checkinId, date)
  const has = cur.includes(trackerUri)
  if (has === !!on) return true
  const nextList = on ? [...cur, trackerUri] : cur.filter((u) => u !== trackerUri)
  const later = pruneLater({ ...snap.later, [k]: nextList })
  writeJson(CHECKIN_DEVICE_KEYS.later(did), later)
  emit({ ...snap, later })
  return true
}

export function clearLater(checkinId, date) {
  if (!did) return
  const k = laterKey(checkinId, date)
  if (!snap.later[k]) return
  const later = { ...snap.later }
  delete later[k]
  writeJson(CHECKIN_DEVICE_KEYS.later(did), later)
  emit({ ...snap, later })
}

// ---- Let go (D1b; never stored on the PDS) ----

function writeLetGo(list) {
  try {
    localStorage.setItem(CHECKIN_DEVICE_KEYS.letGo(did), JSON.stringify(list))
  } catch {
    // Storage blocked: it is let go for this visit only.
  }
}

// The let-go keys as a Set, one per snapshot list (stable between changes, so
// a memo keyed on it only recomputes when something was let go or taken back).
const letGoSets = new WeakMap()
export function letGoSet(device = snap) {
  const list = Array.isArray(device?.letGo) ? device.letGo : []
  let set = letGoSets.get(list)
  if (!set) {
    set = new Set(list)
    letGoSets.set(list, set)
  }
  return set
}

// Let last night's unfinished occurrence go (on = true), or take that back
// (Undo). `key` is '<checkinId>|<YYYY-MM-DD>|<n>' (utils/homeModel.js#letGoKey).
// Keys older than a few days are pruned on each write.
export function setLetGo(key, on = true) {
  if (!did || !LET_GO_RE.test(String(key || ''))) return false
  const has = snap.letGo.includes(key)
  if (has === !!on) return true
  const cutoff = dateDaysAgo(LET_GO_KEEP_DAYS)
  const kept = snap.letGo.filter((k) => k !== key && (k.split('|')[1] || '') >= cutoff)
  const letGo = on ? [...kept, key] : kept
  writeLetGo(letGo)
  emit({ ...snap, letGo })
  return true
}

// ---- keyboard shortcuts (device-wide, D-17; default on) ----

export function keyboardShortcutsEnabled() {
  return snap.keyboardShortcuts
}

export function setKeyboardShortcuts(on) {
  const value = !!on
  try {
    localStorage.setItem(CHECKIN_DEVICE_KEYS.shortcuts, value ? '1' : '0')
  } catch {}
  if (value !== snap.keyboardShortcuts) emit({ ...snap, keyboardShortcuts: value })
}
