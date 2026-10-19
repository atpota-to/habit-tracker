// Check-in reminders: the pure parts (plan P6.3, docs/design/reminders.md).
//
//   reminderEligibility(checkin, device)   can this check-in remind at all?
//   reminderSchedule(checkin, device, …)   what the device sends the backend
//   reminderFingerprint(schedule)          "has it changed since it was sent?"
//   pushSupportFrom(env)                   this browser, in one word
//   reminderRow(input)                     the setup row's state and words
//
// Decision D-1 keeps clock times on the device; reminders are the one place
// they leave it (its note): the schedule built here goes to the app's backend,
// into a private table, never to the PDS. The row says so in one sentence.
//
// No React, no browser globals, no store: it runs under plain Node
// (scripts/check-reminders.mjs asserts it), so every relative import carries .js.
// The backend's copy of the schedule maths is backend/lib/push-schedule.js.

import { DEFAULT_RANDOM_WINDOW, isValidCheckinId, normalizeSchedule, parseClock } from './checkin.js'

/** The schedule kinds that have moments to remind about (D-11). */
export const REMINDER_KINDS = ['times', 'random']

const NAME_MAX = 64
const pad = (n) => String(n).padStart(2, '0')

// 'HH:MM' below 24:00, padded, or null.
function cleanClock(s) {
  const m = parseClock(s)
  return m != null && m < 1440 ? `${pad(Math.floor(m / 60))}:${pad(m % 60)}` : null
}
const cleanTimes = (list) => [...new Set((Array.isArray(list) ? list : []).map(cleanClock).filter(Boolean))].sort()

// The window this device draws in: its own, else the app's default (the same
// fallback utils/checkin.js#randomMinutes uses, so the server draws the same).
function windowFor(device) {
  const from = cleanClock(device?.window?.from ?? device?.window?.start)
  const to = cleanClock(device?.window?.to ?? device?.window?.end)
  if (from && to && from !== to) return { from, to }
  return { from: DEFAULT_RANDOM_WINDOW.start, to: DEFAULT_RANDOM_WINDOW.end }
}

/**
 * Can this check-in remind this device?
 *   'ok'       a `times` check-in with a time here, or a `random` one
 *   'kind'     `anytime` or `count`: no moment to remind at
 *   'no-time'  `times`, but this device has no time for it yet
 */
export function reminderEligibility(checkin, device) {
  const s = normalizeSchedule(checkin?.schedule)
  if (!REMINDER_KINDS.includes(s.kind)) return 'kind'
  if (s.kind === 'times' && !cleanTimes(device?.times).length) return 'no-time'
  return 'ok'
}

/**
 * What a device sends the backend for one check-in (POST /push/subscription,
 * action 'put'; backend/lib/push-schedule.js#normalizeScheduleInput), or null
 * when it can't remind (reminderEligibility):
 *   { checkinId, name, kind, count, days, times, window, timezone, paused, pausedUntil }
 * `times` is every time this device has (the moments use the earliest
 * `count`, as the app does); `window` is the one the app draws in.
 * `opts.pausedUntil` is the check-ins record's account-wide pause.
 */
export function reminderSchedule(checkin, device, { timezone, pausedUntil = null } = {}) {
  if (!checkin || !isValidCheckinId(checkin.id)) return null
  if (reminderEligibility(checkin, device) !== 'ok') return null
  if (typeof timezone !== 'string' || !timezone) return null
  const s = normalizeSchedule(checkin.schedule)
  const until = typeof pausedUntil === 'string' && Number.isFinite(Date.parse(pausedUntil)) ? pausedUntil : null
  return {
    checkinId: checkin.id,
    name: [...String(checkin.name || '').trim()].slice(0, NAME_MAX).join(''),
    kind: s.kind,
    count: s.count,
    days: s.days,
    times: s.kind === 'times' ? cleanTimes(device?.times) : [],
    window: s.kind === 'random' ? windowFor(device) : null,
    timezone,
    paused: checkin.paused === true,
    pausedUntil: until,
  }
}

/** A stable string for a schedule (key order fixed), '' for none. */
export function reminderFingerprint(schedule) {
  if (!schedule) return ''
  const { checkinId, name, kind, count, days, times, window, timezone, paused, pausedUntil } = schedule
  return JSON.stringify([checkinId, name, kind, count, days, times, window, timezone, !!paused, pausedUntil || null])
}

/**
 * When does a schedule's change need a new send? Its moments: the kind,
 * count, days, times, window and zone. (A new name or pause also gets sent,
 * but neither moves a moment.)
 */
export function sameMoments(a, b) {
  if (!a || !b) return !a && !b
  const pick = (s) => JSON.stringify([s.kind, s.count, s.days, s.times, s.window, s.timezone])
  return pick(a) === pick(b)
}

/**
 * Is this an iPhone or iPad? iPadOS reports a Mac, so a Mac with a touch
 * screen counts too. `nav` is { userAgent, platform, maxTouchPoints }.
 */
export function isIosLike(nav) {
  const ua = String(nav?.userAgent || '')
  if (/iPad|iPhone|iPod/.test(ua)) return true
  return String(nav?.platform || '') === 'MacIntel' && Number(nav?.maxTouchPoints) > 1
}

/**
 * Can this browser get reminders?
 *   'ios-home-screen'  iPhone or iPad in a browser tab: web push works only
 *                      from an app added to the home screen (iOS 16.4+)
 *   'unsupported'      no service worker, Push API or notifications, or not
 *                      a secure page
 *   'ok'
 * `env`: { secure, serviceWorker, pushManager, notification, ios, standalone }.
 */
export function pushSupportFrom(env) {
  if (env?.ios && !env?.standalone) return 'ios-home-screen'
  if (!env?.secure || !env?.serviceWorker || !env?.pushManager || !env?.notification) return 'unsupported'
  return 'ok'
}

/* ==========================================================================
   The row on a check-in's setup
   ========================================================================== */

export const REMINDER_LABEL = 'Remind me on this device'

export const REMINDER_COPY = {
  unsupported: 'This browser can’t show reminders.',
  ios: 'Add the app to your home screen first, then turn this on there.',
  kind: 'Only check-ins at set times or random moments can remind you.',
  noTime: 'Add a time on this device first.',
  endsOnSave: 'Saving turns this check-in’s reminder off.',
  checking: 'Checking this app’s server.',
  unconfigured: 'Reminders aren’t set up on this app’s server yet, so a check-in shows up when you open the app.',
  offline: 'You’re offline, so this can’t change now.',
  unreachable: 'This app’s server can’t be reached just now. Try again later.',
  blocked: 'Notifications are blocked for this site. Allow them in your browser’s settings, then turn this on.',
  permission: 'Your browser will ask to allow notifications.',
  pending: 'Turns on when you save.',
  turningOn: 'Turning on',
  turningOff: 'Turning off',
}

/**
 * The one privacy sentence beside the switch: what a reminder sends, and to
 * whom (decision D-1's note), worded so it is true with the switch on or off.
 * A random check-in sends its window.
 */
export function reminderPrivacy(kind) {
  const what = kind === 'random' ? 'window' : 'times'
  return `Reminders send this check-in’s ${what} and time zone to this app’s server, not to your public records.`
}

/**
 * The When section's privacy line while this device has reminders on, in
 * place of utils/checkinSetup.js#PRIVACY_LINE, whose "the times stay on this
 * device" would no longer be true. True with reminders on or off, so it is
 * the one to show whenever this app's server may hold this device's times
 * (deviceReminds), including while a change to that waits for the network.
 */
export const PRIVACY_LINE_REMINDING = 'Anyone can look up when you checked in and what you said no to, but not the times.'

/**
 * Does this device remind about any check-in, so this app's server may hold
 * its times? `deviceSnap` is state/checkinDevice.js#getCheckinDevice()'s
 * snapshot. Pages that show the check-ins privacy line pick
 * PRIVACY_LINE_REMINDING when it does (the list, first run).
 */
export function deviceReminds(deviceSnap) {
  return Object.values(deviceSnap?.checkins || {}).some((v) => v?.remind === true)
}

/**
 * The reminders switch on a check-in's setup:
 *   input  { support, eligibility, config, permission, online, on, pending, busy }
 *            support      pushSupportFrom's word
 *            eligibility  reminderEligibility's word (for the check-in as edited)
 *            config       'loading' | 'configured' | 'unconfigured' | 'unknown'
 *            permission   'default' | 'granted' | 'denied' | 'unsupported'
 *            online       false when offline (undefined: unknown, read as online)
 *            on           this device has, or has asked for, the reminder
 *            pending      on, but it applies on Save (a new check-in, or
 *                         unsaved changes to when it asks)
 *            busy         'on' | 'off' while turning it on or off
 *            endsOnSave   the device reminds about it now, and the edits
 *                         waiting for Save (a kind with no moments, no time
 *                         here) would turn that off: the row says so
 *   output { state, checked, disabled, description, showPrivacy }
 * `disabled` means the press does nothing (the switch says aria-disabled and
 * stays in the Tab order, so its reason can be found); `description` is the
 * line under it ('' for none). The first reason that applies wins: the
 * browser, then the check-in, then the server, then permission, then the
 * network.
 */
export function reminderRow({ support, eligibility = 'ok', config, permission, online, on = false, pending = false, busy = null, endsOnSave = false } = {}) {
  const off = (state, description, extra = {}) => ({ state, checked: false, disabled: true, description, showPrivacy: false, ...extra })
  // An edit that can't remind, over a check-in that does: Save is what ends it.
  const ends = (copy) => (endsOnSave ? `${copy} ${REMINDER_COPY.endsOnSave}` : copy)
  // iPhone first: Safari in a tab hides the notification API, which would
  // otherwise read as an unsupported browser.
  if (support === 'ios-home-screen') return off('ios', REMINDER_COPY.ios)
  if (support === 'unsupported' || permission === 'unsupported') return off('unsupported', REMINDER_COPY.unsupported)
  if (eligibility === 'kind') return off('kind', ends(REMINDER_COPY.kind))
  if (eligibility === 'no-time') return off('no-time', ends(REMINDER_COPY.noTime))
  if (config === 'unconfigured') return off('unconfigured', REMINDER_COPY.unconfigured)
  if (config === 'loading') return off('checking', REMINDER_COPY.checking, { checked: !!on })
  if (config !== 'configured') {
    return online === false ? off('offline', REMINDER_COPY.offline, { checked: !!on }) : off('unreachable', REMINDER_COPY.unreachable, { checked: !!on })
  }
  if (permission === 'denied') return off('blocked', REMINDER_COPY.blocked)
  if (busy === 'on') return off('turning-on', REMINDER_COPY.turningOn, { checked: true, showPrivacy: true })
  if (busy === 'off') return off('turning-off', REMINDER_COPY.turningOff, { showPrivacy: true })
  if (online === false) return off('offline', REMINDER_COPY.offline, { checked: !!on })
  const live = { disabled: false, showPrivacy: true }
  if (on && pending) return { state: 'pending', checked: true, description: REMINDER_COPY.pending, ...live }
  if (on && permission === 'granted') return { state: 'on', checked: true, description: '', ...live }
  if (permission === 'default') return { state: 'permission', checked: false, description: REMINDER_COPY.permission, ...live }
  return { state: 'off', checked: false, description: '', ...live }
}
