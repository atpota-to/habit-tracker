#!/usr/bin/env node
/**
 * check-push — the reminder schedule's test bench (plan P6.3,
 * docs/design/reminders.md).
 *
 * Asserts lib/push-schedule.js: that its copy of the app's seed rule and draws
 * agrees with src/utils/checkin.js (the parity contract), that its wall times
 * become the same instants the app's own `new Date(y, m, d, 0, min)` gives in
 * a dozen zones across DST changes, and the due logic the cron runs on: the
 * next moment, staleness, pauses and fresher records, input checks,
 * subscriptions and the notification's words, and where a check-in is read at
 * send time, a private one in its owner's space (D-48). No network, no Supabase.
 * If the web-push package is installed (npm install here) it also checks that
 * a generated VAPID pair signs and encrypts a push.
 *
 *   node scripts/check-push.mjs     (or: npm run check)  → exits 0 when all pass
 */

import { createRequire } from 'node:module';
import { createECDH, randomBytes } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const require = createRequire(import.meta.url);
const HERE = dirname(fileURLToPath(import.meta.url));
const P = require('../lib/push-schedule.js');
const app = await import('../../src/utils/checkin.js');

let failures = 0;
let checks = 0;
function ok(cond, what) {
  checks++;
  if (!cond) {
    failures++;
    console.error(`  ✗ ${what}`);
  }
}
function group(name, fn) {
  console.log(name);
  return fn();
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const iso = (ms) => (ms == null ? null : new Date(ms).toISOString());

const IDS = ['evening', 'morning', 'mood-sample', 'a', '3mx72wnal22k2', 'weigh-in-2'];
const WINDOWS = [
  undefined,
  { from: '10:00', to: '20:00' },
  { start: '07:15', end: '07:45' },
  { from: '22:00', to: '02:00' },
  { from: '23:30', to: '23:00' },
  { from: '00:00', to: '23:59' },
  { from: '12:00', to: '12:00' }, // malformed: same time, reads as the default
  { from: 'nope', to: '20:00' },
];

/* ==========================================================================
   1. The seed rule and the draws are the app's
   ========================================================================== */

group('seed rule and draws agree with src/utils/checkin.js', () => {
  let day = '2026-01-01';
  for (let i = 0; i < 400; i++) {
    const id = IDS[i % IDS.length];
    ok(P.seedFor(id, day) === app.seedFor(id, day), `seedFor(${id}, ${day})`);
    const a = P.lcg(P.seedFor(id, day));
    const b = app.lcg(app.seedFor(id, day));
    ok(same([a(), a(), a()], [b(), b(), b()]), `lcg sequence for ${id} ${day}`);
    for (const w of WINDOWS) {
      for (const count of [1, 2, 3, 5, 24, 0, 30, 2.5]) {
        ok(same(P.randomMinutes(id, day, count, w), app.randomMinutes(id, day, count, w)), `randomMinutes(${id}, ${day}, ${count}, ${JSON.stringify(w)})`);
      }
    }
    day = P.addDays(day, 1);
  }
  ok(same(P.DEFAULT_RANDOM_WINDOW, app.DEFAULT_RANDOM_WINDOW), 'the same default window');
  ok(P.MAX_COUNT === app.MAX_COUNT, 'the same count limit');
  ok(String(P.CHECKIN_ID_RE) === String(app.CHECKIN_ID_RE), 'the same check-in id rule');
});

/* ==========================================================================
   2. Moments are the app's instants, zone by zone (DST included)
   ========================================================================== */

const ZONES = [
  'Europe/London',
  'America/New_York',
  'America/Los_Angeles',
  'Europe/Berlin',
  'Australia/Sydney',
  'Australia/Lord_Howe', // a 30-minute DST change
  'Asia/Kolkata', // +05:30, no DST
  'Asia/Kathmandu', // +05:45
  'Pacific/Chatham', // +12:45 / +13:45
  'America/Sao_Paulo',
  'UTC',
  'Pacific/Apia',
];
// Days around 2026's changes (US 8 Mar / 1 Nov, EU 29 Mar / 25 Oct, AU 5 Apr / 4 Oct,
// Lord Howe the same days) and the artboard week.
const DAYS = [
  '2026-03-07', '2026-03-08', '2026-03-09', '2026-03-28', '2026-03-29', '2026-03-30',
  '2026-04-04', '2026-04-05', '2026-04-06', '2026-10-03', '2026-10-04', '2026-10-05',
  '2026-10-17', '2026-10-18', '2026-10-19', '2026-10-24', '2026-10-25', '2026-10-26',
  '2026-10-31', '2026-11-01', '2026-11-02', '2026-12-31', '2027-01-01', '2028-02-29',
];
const TIMES_SETS = [
  ['20:30'],
  ['07:00', '20:30'],
  ['02:30', '01:30', '03:30', '00:00'],
  ['23:59', '00:01', '12:00'],
  ['02:00', '02:15', '02:45'],
  ['24:00', 'bad', '9:05'],
];

function appMoments(checkin, device, day) {
  return app
    .occurrencesFor(checkin, device, day)
    .filter((o) => o.at)
    .map((o) => ({ date: o.date, n: o.n, at: o.at.getTime() }));
}

group('moments match the app in every zone, DST days included', () => {
  const saved = process.env.TZ;
  for (const tz of ZONES) {
    process.env.TZ = tz; // the app reads local time from the process zone
    for (const day of DAYS) {
      for (const [ti, times] of TIMES_SETS.entries()) {
        for (const count of [1, 2, 4]) {
          const days = ti % 2 ? [1, 2, 3, 4, 5] : [];
          const checkin = { id: 'evening', schedule: { kind: 'times', count, days } };
          const schedule = { checkinId: 'evening', kind: 'times', count, days, times, timezone: tz };
          const want = appMoments(checkin, { times }, day);
          const got = P.momentsForDay(schedule, day);
          ok(same(got, want), `${tz} ${day} times ${times.join(',')} ×${count}: ${JSON.stringify(got.map((m) => iso(m.at)))} vs ${JSON.stringify(want.map((m) => iso(m.at)))}`);
        }
      }
      for (const w of WINDOWS) {
        for (const count of [1, 3, 7]) {
          const checkin = { id: 'mood-sample', schedule: { kind: 'random', count, days: [] } };
          const schedule = { checkinId: 'mood-sample', kind: 'random', count, days: [], window: w, timezone: tz };
          const want = appMoments(checkin, { window: w }, day);
          const got = P.momentsForDay(schedule, day);
          ok(same(got, want), `${tz} ${day} random ${JSON.stringify(w)} ×${count}`);
        }
      }
    }
  }
  process.env.TZ = saved;
});

/* ==========================================================================
   3. Wall time to instant, by hand
   ========================================================================== */

group('wall times become instants like new Date(y, m, d, 0, min)', () => {
  const at = (day, clock, tz) => iso(P.zonedInstant(day, P.parseClock(clock), tz));
  ok(at('2026-10-18', '20:30', 'Europe/London') === '2026-10-18T19:30:00.000Z', 'London summer time is +1');
  ok(at('2026-10-26', '20:30', 'Europe/London') === '2026-10-26T20:30:00.000Z', 'London winter time is +0');
  ok(at('2026-03-08', '02:30', 'America/New_York') === '2026-03-08T07:30:00.000Z', 'a time in the spring gap lands past it (03:30 EDT)');
  ok(at('2026-11-01', '01:30', 'America/New_York') === '2026-11-01T05:30:00.000Z', 'a repeated time is the earlier instant (EDT)');
  ok(at('2026-10-25', '01:30', 'Europe/London') === '2026-10-25T00:30:00.000Z', 'London 01:30 on the last Sunday of October is BST');
  ok(at('2026-03-29', '01:30', 'Europe/London') === '2026-03-29T01:30:00.000Z', 'London 01:30 in the spring gap is 02:30 BST');
  ok(at('2026-10-18', '08:00', 'Asia/Kolkata') === '2026-10-18T02:30:00.000Z', 'Kolkata is +05:30');
  ok(at('2026-10-18', '08:00', 'Asia/Kathmandu') === '2026-10-18T02:15:00.000Z', 'Kathmandu is +05:45');
  ok(iso(P.zonedInstant('2026-10-18', 1500, 'Europe/London')) === '2026-10-19T00:00:00.000Z', '25:00 rolls into the next day (01:00 BST on the 19th)');
  ok(P.zonedInstant('2026-02-30', 600, 'UTC') === null, 'not a day: null');
  ok(P.localDay(Date.parse('2026-10-18T23:30:00Z'), 'Europe/London') === '2026-10-19', 'local day after midnight BST');
  ok(P.localDay(Date.parse('2026-10-18T23:30:00Z'), 'America/New_York') === '2026-10-18', 'still the 18th in New York');
  ok(P.offsetAt(Date.parse('2026-07-01T12:00:00Z'), 'Australia/Lord_Howe') === 10.5 * 3600e3, 'Lord Howe winter is +10:30');
  ok(P.offsetAt(Date.parse('2026-12-01T12:00:00Z'), 'Australia/Lord_Howe') === 11 * 3600e3, 'Lord Howe summer is +11');
  ok(P.isValidTimeZone('Europe/London') && P.isValidTimeZone('UTC'), 'real zones are valid');
  ok(!P.isValidTimeZone('Mars/Olympus') && !P.isValidTimeZone('') && !P.isValidTimeZone(null), 'made-up zones are not');
});

/* ==========================================================================
   4. The next moment and the due rules
   ========================================================================== */

const LONDON_EVENING = { checkinId: 'evening', name: 'Evening', kind: 'times', count: 2, days: [], times: ['07:00', '20:30'], window: null, timezone: 'Europe/London', paused: false, pausedUntil: null };

group('the next moment', () => {
  const now = Date.parse('2026-10-18T19:20:00Z'); // Sunday 20:20 BST, the artboard moment
  const a = P.nextMoment(LONDON_EVENING, now);
  ok(a && iso(a.at) === '2026-10-18T19:30:00.000Z' && a.date === '2026-10-18' && a.n === 2, `20:30 tonight is slot 2 (${JSON.stringify(a)})`);
  const b = P.nextMoment(LONDON_EVENING, a.at);
  ok(b && iso(b.at) === '2026-10-19T06:00:00.000Z' && b.date === '2026-10-19' && b.n === 1, 'then 07:00 Monday, slot 1');
  ok(P.nextMoment(LONDON_EVENING, a.at - 1).at === a.at, 'strictly after: a moment one ms ahead is next');
  const winter = P.nextMoment(LONDON_EVENING, Date.parse('2026-10-25T08:00:00Z'));
  ok(winter && iso(winter.at) === '2026-10-25T20:30:00.000Z', 'after the clocks go back, 20:30 is 20:30Z');

  const weekdays = { ...LONDON_EVENING, count: 1, times: ['07:00'], days: [1, 2, 3, 4, 5] };
  const fri = P.nextMoment(weekdays, Date.parse('2026-10-23T07:00:00Z')); // Friday 08:00 BST
  ok(fri && fri.date === '2026-10-26' && iso(fri.at) === '2026-10-26T07:00:00.000Z', 'weekdays only: Friday after 07:00 waits for Monday');
  const sundaysOnly = { ...weekdays, days: [7] };
  const sun = P.nextMoment(sundaysOnly, Date.parse('2026-10-19T12:00:00Z'));
  ok(sun && sun.date === '2026-10-25', 'one day a week is found a week out');

  const late = { checkinId: 'night', name: 'Night', kind: 'random', count: 3, days: [], times: [], window: { from: '22:00', to: '02:00' }, timezone: 'Europe/Berlin' };
  const nights = P.momentsForDay(late, '2026-06-10');
  ok(nights.length === 3 && nights.every((m) => m.date === '2026-06-10'), 'a window past midnight keeps its day');
  ok(nights.some((m) => P.localDay(m.at, 'Europe/Berlin') === '2026-06-11') || nights.every((m) => P.localDay(m.at, 'Europe/Berlin') === '2026-06-10'), 'its late moments may fall on the next wall day');
  const afterMidnight = Date.parse('2026-06-10T22:01:00Z'); // 00:01 Berlin on the 11th
  const nx = P.nextMoment(late, afterMidnight);
  const expectNx = [...P.momentsForDay(late, '2026-06-10'), ...P.momentsForDay(late, '2026-06-11')].filter((m) => m.at > afterMidnight).sort((x, y) => x.at - y.at)[0];
  ok(nx && same(nx, expectNx), 'after midnight, last night’s window is still looked at');

  let t = Date.parse('2026-10-01T00:00:00Z');
  let prev = null;
  let monotonic = true;
  for (let i = 0; i < 200; i++) {
    const m = P.nextMoment({ ...late, timezone: 'America/New_York' }, t);
    if (!m || (prev && m.at <= prev.at)) monotonic = false;
    prev = m;
    t = m ? m.at : t + 3600e3;
  }
  ok(monotonic, 'walking nextMoment through two DST-crossing months only moves forward');

  const noTimes = { ...LONDON_EVENING, times: [] };
  ok(P.nextMoment(noTimes, Date.now()) === null, 'no times: no moment');
  ok(P.nextMoment({ ...LONDON_EVENING, kind: 'count' }, Date.now()) === null, 'count check-ins have no moments');
  ok(P.nextMoment({ ...LONDON_EVENING, timezone: 'Nowhere/Land' }, Date.now()) === null, 'a bad zone has no moments');
});

group('due rules: stale, still a moment, paused', () => {
  const at = Date.parse('2026-10-18T19:30:00Z');
  ok(!P.isStale(at, at + 29 * 60e3), '29 minutes late is still sent');
  ok(P.isStale(at, at + 31 * 60e3), '31 minutes late is skipped');
  ok(P.isMoment(LONDON_EVENING, '2026-10-18', 2, at), '20:30 tonight is a moment');
  ok(!P.isMoment({ ...LONDON_EVENING, times: ['21:00', '07:00'] }, '2026-10-18', 2, at), 'not after the time moved');
  ok(!P.isMoment({ ...LONDON_EVENING, count: 1 }, '2026-10-18', 2, at), 'not after the count dropped');
  ok(P.isPausedAt({ ...LONDON_EVENING, paused: true }, at), 'a paused check-in');
  ok(P.isPausedAt({ ...LONDON_EVENING, pausedUntil: '2026-10-20T00:00:00Z' }, at), 'an account paused until later');
  ok(!P.isPausedAt({ ...LONDON_EVENING, pausedUntil: '2026-10-01T00:00:00Z' }, at), 'a pause that is over');
  ok(P.occurrenceRkey('evening', '2026-10-18', 2) === 'evening-2026-10-18-2', 'the occurrence rkey');
  ok(P.occurrenceRkey('evening', '2026-10-18', 2) === app.occurrenceRkey('evening', '2026-10-18', 2), 'the same rkey as the app');
  ok(P.occurrenceRkey('Evening', '2026-10-18', 2) === null && P.occurrenceRkey('evening', '2026-10-18', 0) === null, 'bad parts: null');
});

group('a re-send keeps a moment that is due and not yet sent', () => {
  const at = Date.parse('2026-10-18T19:30:00Z'); // 20:30 BST, slot 2
  const row = { next_due_at: new Date(at).toISOString(), next_due_date: '2026-10-18', next_due_n: 2 };
  const kept = P.keepDueMoment(row, LONDON_EVENING, at + 2 * 60e3);
  ok(kept && kept.at === at && kept.date === '2026-10-18' && kept.n === 2, 'saved at 20:32 before the run: 20:30 is still sent');
  ok(P.keepDueMoment(row, { ...LONDON_EVENING, name: 'Night' }, at + 2 * 60e3)?.at === at, 'a rename keeps it');
  ok(P.keepDueMoment(row, { ...LONDON_EVENING, times: ['07:00', '21:00'] }, at + 2 * 60e3) === null, 'a new time drops it (the new schedule has no 20:30)');
  ok(P.keepDueMoment(row, LONDON_EVENING, at - 60e3) === null, 'not due yet: worked out from now as usual');
  ok(P.keepDueMoment(row, LONDON_EVENING, at + 31 * 60e3) === null, 'stale: dropped');
  ok(P.keepDueMoment(null, LONDON_EVENING, at) === null && P.keepDueMoment({ next_due_at: null }, LONDON_EVENING, at) === null, 'nothing stored: nothing kept');
  ok(P.keepDueMoment({ ...row, next_due_n: null }, LONDON_EVENING, at + 60e3) === null, 'a row without its slot: nothing kept');
  // After the run claimed it, the row's next moment is tomorrow's: a save then
  // works out the next one from now, so 20:30 is never sent twice.
  const claimed = { next_due_at: '2026-10-19T06:00:00.000Z', next_due_date: '2026-10-19', next_due_n: 1 };
  ok(P.keepDueMoment(claimed, LONDON_EVENING, at + 2 * 60e3) === null, 'a moment already claimed is not brought back');
});

group('a fresher check-ins record only ever skips', () => {
  const moment = { at: Date.parse('2026-10-18T19:30:00Z'), date: '2026-10-18', n: 2 };
  const record = (patch = {}, pausedUntil = null) => ({ checkin: { id: 'evening', name: 'Evening', schedule: { kind: 'times', count: 2 }, ...patch }, pausedUntil });
  ok(P.freshVeto(record(), LONDON_EVENING, moment) === '', 'unchanged: send');
  ok(P.freshVeto(record({ paused: true }), LONDON_EVENING, moment) === 'paused', 'paused on another device');
  ok(P.freshVeto(record({}, '2026-10-19T00:00:00Z'), LONDON_EVENING, moment) === 'paused', 'all check-ins paused');
  ok(P.freshVeto(record({ schedule: { kind: 'anytime' } }), LONDON_EVENING, moment) === 'changed', 'no longer timed');
  ok(P.freshVeto(record({ schedule: { kind: 'random', count: 3 } }), LONDON_EVENING, moment) === 'changed', 'another kind');
  ok(P.freshVeto(record({ schedule: { kind: 'times', count: 1 } }), LONDON_EVENING, moment) === 'changed', 'fewer times a day');
  ok(P.freshVeto(record({ schedule: { kind: 'times', count: 2, days: [1, 2, 3, 4, 5] } }), LONDON_EVENING, moment) === 'changed', 'not on Sundays any more');
  ok(P.freshVeto(record({ schedule: { kind: 'times', count: 2, days: [7] } }), LONDON_EVENING, moment) === '', 'still Sundays');
  ok(P.freshVeto(null, LONDON_EVENING, moment) === '', 'nothing read: no veto');
});

/* ==========================================================================
   5. What a device may send
   ========================================================================== */

group('schedule input is checked', () => {
  const base = { checkinId: 'evening', name: 'Evening', kind: 'times', count: 1, days: [7, 1, 1, 9], times: ['20:30', '7:00', '20:30', '25:00'], timezone: 'Europe/London' };
  const r = P.normalizeScheduleInput(base);
  ok(r.ok, 'a times schedule reads');
  ok(r.ok && same(r.schedule.days, [1, 7]), 'days de-duplicated, sorted, out of range dropped');
  ok(r.ok && same(r.schedule.times, ['07:00', '20:30']), 'times padded, sorted, de-duplicated, invalid dropped');
  ok(r.ok && r.schedule.window === null && r.schedule.paused === false && r.schedule.pausedUntil === null, 'no window, not paused');
  const rnd = P.normalizeScheduleInput({ ...base, kind: 'random', count: 3, window: { from: '22:00', to: '02:00' }, times: ['09:00'] });
  ok(rnd.ok && same(rnd.schedule.window, { from: '22:00', to: '02:00' }) && rnd.schedule.times.length === 0, 'a random schedule keeps its window, drops times');
  ok(!P.normalizeScheduleInput({ ...base, kind: 'random', window: { from: '10:00', to: '10:00' } }).ok, 'a window that ends where it starts is refused');
  ok(!P.normalizeScheduleInput({ ...base, kind: 'anytime' }).ok, 'anytime has nothing to remind about');
  ok(!P.normalizeScheduleInput({ ...base, kind: 'count' }).ok, 'neither has count');
  ok(!P.normalizeScheduleInput({ ...base, times: [] }).ok, 'times with no time is refused');
  ok(!P.normalizeScheduleInput({ ...base, checkinId: 'Evening!' }).ok, 'a bad id is refused');
  ok(!P.normalizeScheduleInput({ ...base, timezone: 'Not/AZone' }).ok, 'a bad zone is refused');
  ok(!P.normalizeScheduleInput(null).ok && !P.normalizeScheduleInput([]).ok, 'not an object is refused');
  const clamp = P.normalizeScheduleInput({ ...base, count: 99, name: 'x'.repeat(200), paused: 'yes', pausedUntil: '2026-10-20T00:00:00Z' });
  ok(clamp.ok && clamp.schedule.count === 24 && [...clamp.schedule.name].length === 64, 'count and name clamped');
  ok(clamp.ok && clamp.schedule.paused === false && clamp.schedule.pausedUntil === '2026-10-20T00:00:00.000Z', 'paused only when true; pausedUntil as ISO');
  const row = {
    checkin_id: 'evening', name: 'Evening', kind: 'times', count: 2, days: [1, 2], times: ['07:00'],
    window_from: null, window_to: null, timezone: 'Europe/London', paused: false, paused_until: null,
  };
  ok(same(P.scheduleFromRow(row), { checkinId: 'evening', name: 'Evening', kind: 'times', count: 2, days: [1, 2], times: ['07:00'], window: null, timezone: 'Europe/London', paused: false, pausedUntil: null }), 'a stored row reads back as the schedule');
});

group('subscriptions: only real push services', () => {
  const keys = { p256dh: 'BNcRdreALRFXTkOOUHK1EtK2wtaz5Ry4YfYCA_0QTpQtUbVlUls0VJXg7A8u-Ts1XbjhazAkj7I99e8QcYP7DkM', auth: 'tBHItJI5svbpez7KI4CCXg' };
  const sub = (endpoint, k = keys) => P.readSubscriptionInput({ endpoint, keys: k });
  ok(!!sub('https://fcm.googleapis.com/fcm/send/abc:def'), 'Chrome (FCM)');
  ok(!!sub('https://updates.push.services.mozilla.com/wpush/v2/gAAA'), 'Firefox');
  ok(!!sub('https://web.push.apple.com/QGuQyavXutnMH'), 'Safari');
  ok(!!sub('https://wns2-par02p.notify.windows.com/w/?token=BQYAAAB'), 'Edge on Windows (a regional subdomain)');
  ok(!sub('http://fcm.googleapis.com/fcm/send/abc'), 'not over http');
  ok(!sub('https://evil.example/fcm.googleapis.com'), 'not another host');
  ok(!sub('https://fcm.googleapis.com.evil.example/x'), 'not a lookalike host');
  ok(!sub('https://user:pw@fcm.googleapis.com/x'), 'not with credentials');
  ok(!sub('https://127.0.0.1/x') && !sub('https://localhost/x'), 'not local addresses');
  ok(!!P.readSubscriptionInput({ endpoint: 'https://push.example.org/x', keys }, ['example.org']), 'an extra host the deployment allows');
  ok(!sub('https://fcm.googleapis.com/x', { p256dh: 'short', auth: keys.auth }), 'keys must look like keys');
  ok(!sub('https://fcm.googleapis.com/x', { p256dh: keys.p256dh, auth: 'has spaces in it' }), 'auth must be base64url');
  ok(!P.readSubscriptionInput(null), 'nothing is nothing');
});

group('the notification says the check-in, and opens it', () => {
  ok(P.reminderText('Evening').title === 'Time for your evening check-in', '“Time for your evening check-in”');
  ok(P.reminderText('Evening check-in').title === 'Time for your evening check-in', 'a name ending in check-in is not doubled');
  ok(P.reminderText('Weekend review').title === 'Time for your weekend review check-in', 'a capitalised first word is lowered mid-sentence, like the app');
  ok(P.reminderText('AM meds').title === 'Time for your AM meds check-in', 'an acronym stays as typed');
  ok(P.reminderText('PT with Sam').title === 'Time for your PT with Sam check-in', 'so does the rest of the name');
  ok(P.reminderText('Weekend Review').title === 'Time for your weekend Review check-in', 'only the first letter is lowered (src/utils/checkinFlow.js#lower)');
  ok(P.reminderText('').title === 'Time for your check-in' && P.reminderText(null).title === 'Time for your check-in', 'no name');
  ok(!/to go|\d+ of \d+/.test(P.reminderText('Evening').title), 'never a count the server can’t know');
  ok(!/[—!]/.test(P.reminderText('Evening').title), 'no em dash, no exclamation mark');
  const payload = P.reminderPayload(LONDON_EVENING, { date: '2026-10-18', n: 2, at: 1 });
  ok(payload.url === '/check-in/evening' && payload.tag === 'checkin-evening', 'opens /check-in/<id>, one notification per check-in');
  ok(payload.date === '2026-10-18' && payload.n === 2, 'carries the occurrence');
  ok(JSON.stringify(payload).length < 1000, 'well under the 4 KB push limit');
});

/* ==========================================================================
   Where a check-in is read: the public record, then the private space (D-48)
   ========================================================================== */

await group('a private check-in is found in its owner’s space', async () => {
  const push = require('../lib/push.js');
  const did = 'did:plc:me';
  const row = { did, checkin_id: 'night' };
  const has = (...ids) => ({ found: true, value: { checkins: ids.map((id) => ({ id, name: id })), pausedUntil: '2027-01-02T00:00:00Z' } });
  const world = (pub, priv) => {
    const asked = [];
    const read = (place, rec) => async (d, collection, rkey) => {
      asked.push(`${place} ${collection} ${rkey}`);
      return rec;
    };
    return { asked, readers: { public: read('public', pub), private: read('private', priv) } };
  };
  const none = { found: false };
  let w = world(has('night'), null);
  let r = await push.freshCheckin(row, new Map(), w.readers);
  ok(r.place === 'public' && r.pausedUntil && w.asked.length === 1, 'a public one never asks the space');
  w = world(has('morning'), has('night'));
  const cache = new Map();
  r = await push.freshCheckin(row, cache, w.readers);
  ok(r.checkin.id === 'night' && r.place === 'private', 'one only the space lists');
  await push.freshCheckin({ did, checkin_id: 'late' }, cache, w.readers);
  ok(w.asked.length === 2, 'each record once a run');
  ok((await push.freshCheckin(row, new Map(), world(none, none).readers)).gone, 'in neither: gone');
  ok((await push.freshCheckin(row, new Map(), world(none, null).readers)).unread, 'the space unread: neither sent nor dropped');
  ok((await push.freshCheckin(row, new Map(), world(null, has('night')).readers)) === null, 'the public one unread: as before');
  w = world(none, { found: true, value: { finishedAt: '2027-01-01T20:00:00Z' } });
  ok((await push.isFinished(did, 'night-2027-01-01-1', 'private', w.readers)) && /^private/.test(w.asked[0]), 'its occurrence is read where it is');

  const asked = [];
  const session = (status, body) => ({
    fetchHandler: async (path) => {
      asked.push(path);
      return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
    },
  });
  const read = (s, on = true) => push.readPrivateRecord(did, 'app.ethogram.checkins', 'self', { spacesEnabled: on, restoreSession: async () => s });
  ok((await read(session(200, { value: { checkins: [] } }))).found, 'read as the person');
  const q = new URL(asked[0], 'https://x').searchParams;
  ok(q.get('space') === `at:space/${did}/app.ethogram.personal/self` && q.get('repo') === did, 'in their own private space');
  ok((await read(session(400, { error: 'RecordNotFound', message: 'Could not locate record: x' }))).found === false, 'no such record');
  ok((await read(session(403, { error: 'InsufficientScope', message: 'x' }))).found === false, 'a sign-in without spaces');
  ok((await read(session(501, { error: 'MethodNotImplemented', message: 'x' }))).found === false, 'a host without spaces');
  ok((await read(session(400, { error: 'InvalidRequest', message: 'x' }))) === null, 'any other refusal is unread');
  ok((await read(session(502, {}))) === null && (await read(null)) === null, 'so is a host that is down, and no sign-in kept');
  ok((await read(null, false)).found === false, 'spaces off on this server');
});

/* ==========================================================================
   6. The VAPID script, and (with web-push installed) a real signed push
   ========================================================================== */

await group('VAPID keys sign and encrypt a push', async () => {
  const out = execFileSync(process.execPath, [join(HERE, 'generate-vapid-keys.js')], { encoding: 'utf8' });
  const pub = /VAPID_PUBLIC_KEY=([A-Za-z0-9_-]+)/.exec(out)?.[1];
  const priv = /VAPID_PRIVATE_KEY=([A-Za-z0-9_-]+)/.exec(out)?.[1];
  const secret = /CRON_SECRET=([A-Za-z0-9_-]+)/.exec(out)?.[1];
  ok(pub && Buffer.from(pub, 'base64url').length === 65 && Buffer.from(pub, 'base64url')[0] === 4, 'the public key is an uncompressed P-256 point');
  ok(priv && Buffer.from(priv, 'base64url').length === 32, 'the private key is 32 bytes');
  ok(secret && Buffer.from(secret, 'base64url').length === 32, 'a 32-byte cron secret');

  let webpush = null;
  try {
    webpush = require('web-push');
  } catch {
    console.log('  (web-push not installed here: npm install, then run again to sign a real push)');
    return;
  }
  const client = createECDH('prime256v1');
  client.generateKeys();
  const subscription = {
    endpoint: 'https://fcm.googleapis.com/fcm/send/check-push',
    keys: { p256dh: client.getPublicKey().toString('base64url'), auth: randomBytes(16).toString('base64url') },
  };
  ok(!!P.readSubscriptionInput(subscription), 'a browser-shaped subscription passes our check');
  const details = webpush.generateRequestDetails(subscription, JSON.stringify(P.reminderPayload(LONDON_EVENING, { date: '2026-10-18', n: 2, at: 1 })), {
    TTL: 1800,
    urgency: 'high',
    vapidDetails: { subject: 'mailto:check@example.com', publicKey: pub, privateKey: priv },
  });
  ok(details.method === 'POST' && details.endpoint === subscription.endpoint, 'a POST to the endpoint');
  ok(/^vapid t=.+, k=/.test(details.headers.Authorization || ''), 'signed with VAPID');
  ok(details.headers['Content-Encoding'] === 'aes128gcm' && details.body?.length > 0, 'an encrypted body');
  ok(String(details.headers.TTL) === '1800' && details.headers.Urgency === 'high', 'TTL and urgency');
});

console.log('');
if (failures) {
  console.error(`check-push: ${failures} of ${checks} checks FAILED`);
  process.exit(1);
}
console.log(`check-push: ${checks} checks passed`);
