#!/usr/bin/env node
/**
 * check-reminders — the reminders switch and the schedule a device sends
 * (plan P6.3, docs/design/reminders.md; src/utils/reminders.js).
 *
 * Asserts which check-ins can remind, the schedule built for the backend (and
 * that the backend's own reader takes it unchanged and draws the same moments
 * the app shows), the fingerprint, browser detection, and every state of the
 * setup row with its words (spec 7: sentence case, no em dash, no exclamation
 * mark). The backend's maths has its own bench: backend/scripts/check-push.mjs.
 *
 *   node scripts/check-reminders.mjs     → exits 0 when all pass
 */

process.env.TZ = 'Europe/London'

import { createRequire } from 'node:module'
import {
  REMINDER_KINDS,
  REMINDER_LABEL,
  REMINDER_COPY,
  PRIVACY_LINE_REMINDING,
  reminderEligibility,
  reminderSchedule,
  reminderFingerprint,
  sameMoments,
  isIosLike,
  pushSupportFrom,
  reminderRow,
  reminderPrivacy,
  deviceReminds,
} from '../src/utils/reminders.js'
import { occurrencesFor } from '../src/utils/checkin.js'

const require = createRequire(import.meta.url)
const backend = require('../backend/lib/push-schedule.js')

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
function group(name, fn) {
  console.log(name)
  fn()
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)

const EVENING = { id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 1 } }
const MOOD = { id: 'mood-sample', name: 'Mood sample', trackers: [], schedule: { kind: 'random', count: 3, days: [1, 2, 3, 4, 5] } }
const WEIGH = { id: 'weigh-in', name: 'Weigh in', trackers: [], schedule: { kind: 'count', count: 2, period: 'week' } }
const REVIEW = { id: 'review', name: 'Weekend review', trackers: [], schedule: { kind: 'anytime' } }
const TZ = 'Europe/London'

group('which check-ins can remind', () => {
  ok(same(REMINDER_KINDS, ['times', 'random']), 'times and random')
  ok(reminderEligibility(EVENING, { times: ['20:30'] }) === 'ok', 'set times with a time here')
  ok(reminderEligibility(EVENING, {}) === 'no-time', 'set times with no time on this device')
  ok(reminderEligibility(EVENING, { times: ['nope', '25:00'] }) === 'no-time', 'only bad times is no time')
  ok(reminderEligibility(MOOD, {}) === 'ok', 'random moments, even with no window here (the default window)')
  ok(reminderEligibility(WEIGH, {}) === 'kind', 'a number of times: nothing to remind at')
  ok(reminderEligibility(REVIEW, {}) === 'kind', 'when you start it: nothing to remind at')
  ok(reminderEligibility({ id: 'x', schedule: { kind: 'later-kind' } }, {}) === 'kind', 'an unknown kind reads as anytime')
})

group('the schedule a device sends', () => {
  const s = reminderSchedule(EVENING, { times: ['20:30', '7:00', '20:30'], window: { from: '10:00', to: '20:00' }, remind: true }, { timezone: TZ })
  ok(s && s.checkinId === 'evening' && s.name === 'Evening' && s.kind === 'times' && s.count === 1, 'id, name, kind, count')
  ok(s && same(s.times, ['07:00', '20:30']), 'every time here, padded, sorted, de-duplicated (the count picks the earliest)')
  ok(s && s.window === null && same(s.days, []), 'no window for set times; no days is every day')
  ok(s && s.timezone === TZ && s.paused === false && s.pausedUntil === null, 'zone, not paused')
  ok(!('remind' in s) && !('later' in s), 'nothing else from the device rides along')
  const r = reminderSchedule(MOOD, { window: null }, { timezone: TZ })
  ok(r && same(r.window, { from: '10:00', to: '20:00' }) && same(r.times, []), 'random with no window here sends the default window')
  ok(same(reminderSchedule(MOOD, { window: { start: '22:00', end: '02:00' } }, { timezone: TZ }).window, { from: '22:00', to: '02:00' }), 'the model’s start/end spelling reads too')
  ok(same(r.days, [1, 2, 3, 4, 5]), 'days kept')
  const paused = reminderSchedule({ ...EVENING, paused: true }, { times: ['20:30'] }, { timezone: TZ, pausedUntil: '2026-10-20T00:00:00.000Z' })
  ok(paused.paused === true && paused.pausedUntil === '2026-10-20T00:00:00.000Z', 'paused, and the account pause')
  ok(reminderSchedule(EVENING, { times: ['20:30'] }, { timezone: TZ, pausedUntil: 'soon' }).pausedUntil === null, 'a pause that isn’t a date is dropped')
  ok([...reminderSchedule({ ...EVENING, name: 'é'.repeat(100) }, { times: ['20:30'] }, { timezone: TZ }).name].length === 64, 'the name is clamped to 64')
  ok(reminderSchedule(EVENING, {}, { timezone: TZ }) === null, 'no time here: nothing to send')
  ok(reminderSchedule(WEIGH, {}, { timezone: TZ }) === null, 'count: nothing to send')
  ok(reminderSchedule({ ...EVENING, id: 'Not OK' }, { times: ['20:30'] }, { timezone: TZ }) === null, 'a bad id: nothing to send')
  ok(reminderSchedule(EVENING, { times: ['20:30'] }, {}) === null, 'no zone: nothing to send')
  ok(reminderSchedule(null, {}, { timezone: TZ }) === null, 'no check-in: nothing')
})

group('the backend takes it as sent and draws the app’s moments', () => {
  const cases = [
    [EVENING, { times: ['20:30'] }],
    [{ ...EVENING, schedule: { kind: 'times', count: 2, days: [6, 7] } }, { times: ['07:00', '20:30', '23:00'] }],
    [MOOD, {}],
    [MOOD, { window: { from: '22:00', to: '02:00' } }],
    [{ ...MOOD, schedule: { kind: 'random', count: 24 } }, { window: { from: '06:00', to: '23:30' } }],
  ]
  for (const [checkin, device] of cases) {
    const sent = reminderSchedule(checkin, device, { timezone: TZ })
    const read = backend.normalizeScheduleInput(JSON.parse(JSON.stringify(sent)))
    ok(read.ok, `${checkin.id}: the backend accepts it (${read.error || ''})`)
    if (!read.ok) continue
    ok(same(read.schedule, sent), `${checkin.id}: read back unchanged`)
    let day = '2026-10-12'
    for (let i = 0; i < 21; i++) {
      const app = occurrencesFor(checkin, device, day)
        .filter((o) => o.at)
        .map((o) => ({ date: o.date, n: o.n, at: o.at.getTime() }))
      ok(same(backend.momentsForDay(read.schedule, day), app), `${checkin.id} ${day}: the same moments as the app`)
      day = backend.addDays(day, 1)
    }
  }
})

group('fingerprints', () => {
  const a = reminderSchedule(EVENING, { times: ['20:30'] }, { timezone: TZ })
  const b = reminderSchedule(EVENING, { times: ['20:30'] }, { timezone: TZ })
  ok(reminderFingerprint(a) === reminderFingerprint(b) && reminderFingerprint(a).length > 0, 'the same schedule, the same print')
  ok(reminderFingerprint(a) !== reminderFingerprint(reminderSchedule(EVENING, { times: ['21:00'] }, { timezone: TZ })), 'a new time, a new print')
  ok(reminderFingerprint(a) !== reminderFingerprint(reminderSchedule(EVENING, { times: ['20:30'] }, { timezone: 'Europe/Paris' })), 'a new zone, a new print')
  ok(reminderFingerprint(a) !== reminderFingerprint(reminderSchedule({ ...EVENING, name: 'Night' }, { times: ['20:30'] }, { timezone: TZ })), 'a new name, a new print')
  ok(reminderFingerprint(null) === '', 'none: empty')
  ok(sameMoments(a, reminderSchedule({ ...EVENING, name: 'Night', paused: true }, { times: ['20:30'] }, { timezone: TZ })), 'a rename or pause moves no moment')
  ok(!sameMoments(a, reminderSchedule(EVENING, { times: ['21:00'] }, { timezone: TZ })), 'a new time moves them')
  ok(!sameMoments(a, null) && sameMoments(null, null), 'one missing is a change; both missing is not')
})

group('this browser', () => {
  const IPHONE = 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1'
  const MAC = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_4) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15'
  const ANDROID = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36'
  ok(isIosLike({ userAgent: IPHONE }), 'an iPhone')
  ok(isIosLike({ userAgent: MAC, platform: 'MacIntel', maxTouchPoints: 5 }), 'an iPad asking for the desktop site')
  ok(!isIosLike({ userAgent: MAC, platform: 'MacIntel', maxTouchPoints: 0 }), 'a Mac')
  ok(!isIosLike({ userAgent: ANDROID, platform: 'Linux armv8l', maxTouchPoints: 5 }), 'an Android phone')
  const all = { secure: true, serviceWorker: true, pushManager: true, notification: true, ios: false, standalone: false }
  ok(pushSupportFrom(all) === 'ok', 'everything there: ok')
  ok(pushSupportFrom({ ...all, ios: true }) === 'ios-home-screen', 'iPhone in a tab: add to the home screen first')
  ok(pushSupportFrom({ ...all, ios: true, standalone: true }) === 'ok', 'iPhone from the home screen: ok')
  ok(pushSupportFrom({ ...all, ios: true, standalone: true, pushManager: false }) === 'unsupported', 'an iPhone too old for web push')
  ok(pushSupportFrom({ ...all, ios: true, pushManager: false, notification: false }) === 'ios-home-screen', 'Safari in a tab hides the APIs: still the home screen words')
  for (const k of ['secure', 'serviceWorker', 'pushManager', 'notification']) ok(pushSupportFrom({ ...all, [k]: false }) === 'unsupported', `no ${k}: unsupported`)
  ok(pushSupportFrom(undefined) === 'unsupported', 'nothing known: unsupported')
})

group('the row, state by state', () => {
  const ready = { support: 'ok', eligibility: 'ok', config: 'configured', permission: 'granted', online: true }
  const row = (patch) => reminderRow({ ...ready, ...patch })
  const expect = (patch, state, checked, disabled, privacy) => {
    const r = row(patch)
    ok(r.state === state, `${JSON.stringify(patch)} → ${state} (got ${r.state})`)
    ok(r.checked === checked && r.disabled === disabled && r.showPrivacy === privacy, `${state}: checked ${checked}, disabled ${disabled}, privacy ${privacy}`)
    return r
  }
  expect({ on: true }, 'on', true, false, true)
  expect({ on: false }, 'off', false, false, true)
  expect({ on: false, permission: 'default' }, 'permission', false, false, true)
  expect({ on: true, permission: 'default' }, 'permission', false, false, true) // the flag without permission is off
  expect({ support: 'unsupported', on: true }, 'unsupported', false, true, false)
  expect({ permission: 'unsupported' }, 'unsupported', false, true, false)
  expect({ support: 'ios-home-screen' }, 'ios', false, true, false)
  expect({ support: 'ios-home-screen', permission: 'unsupported' }, 'ios', false, true, false) // Safari in a tab has no Notification
  expect({ eligibility: 'kind' }, 'kind', false, true, false)
  expect({ eligibility: 'no-time' }, 'no-time', false, true, false)
  expect({ config: 'unconfigured', on: true }, 'unconfigured', false, true, false)
  expect({ config: 'loading', on: true }, 'checking', true, true, false)
  expect({ config: 'unknown', online: false, on: true }, 'offline', true, true, false)
  expect({ config: 'unknown', online: true }, 'unreachable', false, true, false)
  expect({ permission: 'denied', on: true }, 'blocked', false, true, false)
  expect({ busy: 'on' }, 'turning-on', true, true, true)
  expect({ busy: 'off', on: true }, 'turning-off', false, true, true)
  expect({ online: false, on: true }, 'offline', true, true, false)
  expect({ on: true, pending: true }, 'pending', true, false, true)
  // An unsaved edit that can't remind, over a check-in that does: Save ends it, and the row says so.
  const ends = expect({ eligibility: 'kind', on: true, endsOnSave: true }, 'kind', false, true, false)
  ok(ends.description === `${REMINDER_COPY.kind} ${REMINDER_COPY.endsOnSave}`, 'a new kind says Save turns the reminder off')
  ok(row({ eligibility: 'no-time', on: true, endsOnSave: true }).description === `${REMINDER_COPY.noTime} ${REMINDER_COPY.endsOnSave}`, 'so does a cleared time')
  ok(row({ eligibility: 'kind' }).description === REMINDER_COPY.kind, 'without a reminder to end, just the reason')
  ok(row({ endsOnSave: true }).state === 'off' || row({ endsOnSave: true }).description === '', 'endsOnSave only speaks for an edit that can’t remind')
  ok(row({ support: 'unsupported', config: 'unconfigured', permission: 'denied' }).state === 'unsupported', 'the browser comes first')
  ok(row({ support: 'ios-home-screen', eligibility: 'kind' }).state === 'ios', 'then the home screen')
  ok(row({ eligibility: 'kind', config: 'unconfigured' }).state === 'kind', 'then the check-in')
  ok(row({ config: 'unconfigured', permission: 'denied' }).state === 'unconfigured', 'then the server')
  ok(row({ permission: 'denied', online: false }).state === 'blocked', 'then permission, then the network')
  ok(reminderRow().state === 'unreachable' || reminderRow().disabled, 'nothing known: never a live switch')
  ok(row({ config: 'unconfigured' }).description.includes('open the app'), 'not set up yet says what happens instead')
  ok(row({ permission: 'default' }).description === REMINDER_COPY.permission, 'not asked yet says the browser will ask')
  ok(row({ on: true }).description === '' && row({}).description === '', 'on and off need no line')
})

group('the words', () => {
  const lines = [REMINDER_LABEL, PRIVACY_LINE_REMINDING, reminderPrivacy('times'), reminderPrivacy('random'), ...Object.values(REMINDER_COPY)]
  for (const l of lines) {
    ok(!/[—!]/.test(l), `no em dash or exclamation mark: “${l}”`)
    // Sentence case: a capital only to start a sentence (iPhone is a name).
    const midCaps = l
      .split(/(?<=\.)\s+/)
      .flatMap((sentence) => sentence.split(/\s+/).slice(1))
      .filter((w) => /^[A-Z]/.test(w))
    ok(/^[A-Z]/.test(l) && midCaps.length === 0, `sentence case: “${l}”${midCaps.length ? ` (${midCaps.join(', ')})` : ''}`)
    ok(!/\b(PDS|substrate|VAPID|endpoint|push service)\b/i.test(l), `no jargon: “${l}”`)
  }
  ok(REMINDER_LABEL === 'Remind me on this device', 'the label says it is this device only')
  ok(reminderPrivacy('times').includes('times') && reminderPrivacy('random').includes('window'), 'times, or the window')
  for (const p of [reminderPrivacy('times'), reminderPrivacy('random'), PRIVACY_LINE_REMINDING]) {
    ok((p.match(/\./g) || []).length === 1 && p.endsWith('.'), `one sentence: “${p}”`)
  }
  ok(/server/.test(reminderPrivacy('times')) && /not to your public records/.test(reminderPrivacy('times')), 'says where they go and where they don’t')
  ok(!/encrypt|private\b/i.test(reminderPrivacy('times')), 'never calls it encrypted or private')
  ok(/not the times/.test(PRIVACY_LINE_REMINDING), 'the When line stays true with reminders on')
  ok(REMINDER_COPY.ios.startsWith('Add the app to your home screen first') && !/iPhone|iPad/.test(REMINDER_COPY.ios), 'the home screen words name no device (iPhone and iPad both)')
  ok(!/^Turning this on/.test(reminderPrivacy('times')) && /^Reminders send/.test(reminderPrivacy('times')), 'the privacy sentence is true with the switch on or off')
})

group('the check-ins privacy line follows the device', () => {
  ok(deviceReminds({ checkins: { evening: { times: ['20:30'], remind: true } } }) === true, 'one check-in reminding: the server may hold its times')
  ok(deviceReminds({ checkins: { evening: { times: ['20:30'] }, mood: { remind: false } } }) === false, 'none reminding: the times stay on the device')
  ok(deviceReminds({}) === false && deviceReminds(null) === false, 'nothing known: none')
})

console.log('')
if (failures) {
  console.error(`check-reminders: ${failures} of ${checks} checks FAILED`)
  process.exit(1)
}
console.log(`check-reminders: ${checks} checks passed`)
