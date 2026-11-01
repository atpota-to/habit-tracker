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
 * subscriptions and the notification's words. Pure: no network, no Supabase.
 * If the web-push package is installed (npm install here) it also checks that
 * a generated VAPID pair signs and encrypts a push. Then it drives the send
 * run (lib/push.js#runDue) over an in-memory store and fake PDSes answering
 * as the reference PDS does, for accounts that are active, deactivated,
 * taken down, suspended, gone or moved; that its reads keep to the outbound
 * host rules (no request to a PDS on http, a port, an address or a private
 * host, B1); and that it keeps to its clock, so a reminder it claims is
 * always sent before the function's 30 s (B4).
 *
 *   node scripts/check-push.mjs     (or: npm run check)  → exits 0 when all pass
 */

import { createRequire, Module } from 'node:module';
import { createECDH, randomBytes } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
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

/* ==========================================================================
   7. The send run asks whether the account is active (B15), reads only
      where the outbound host rules allow (B1), and keeps to its clock (B4)
   ========================================================================== */

await group('the send run: an account its PDS does not serve now is not reminded, and keeps its schedule', async () => {
  const CHECKINS = { checkins: [{ id: 'evening', name: 'Evening', schedule: { kind: 'times', count: 2 } }] };
  const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });

  // PDSes answering as the reference PDS does (SP/research/dl/pds, the
  // 2026-10-29 alpha): com.atproto.repo.getRecord serves only an active
  // account (getDidForActor leaves deactivated and taken-down ones out), so
  // for any other it hands the read to its AppView or answers a plain
  // InvalidRequest; com.atproto.sync.getRepoStatus answers every account it
  // holds, and RepoNotFound for one it doesn't.
  const hosts = new Map();
  const host = (origin, opts = {}) => {
    const h = { accounts: new Map(), ...opts };
    hosts.set(origin, h);
    return h;
  };
  const NAMED = { deactivated: 'RepoDeactivated', takendown: 'RepoTakendown', suspended: 'RepoSuspended' };
  // DID documents, served as the PLC directory and a did:web host serve them
  // (complete, so @atproto/identity's resolver reads them too).
  const PLC = 'https://plc.directory';
  const didDocs = new Map(); // did -> the #atproto_pds endpoint its document names
  const didDocument = (did, pds) => ({
    '@context': ['https://www.w3.org/ns/did/v1', 'https://w3id.org/security/multikey/v1'],
    id: did,
    alsoKnownAs: ['at://bench.test'],
    verificationMethod: [{ id: `${did}#atproto`, type: 'Multikey', controller: did, publicKeyMultibase: 'zQ3shXjHeiBuRCKmM36cuYnm7YEMzhGnCmCyW92sRJ9pribSF' }],
    service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: pds }],
  });
  // Every request the run makes ({ url, redirect }), the fake clock the B4
  // runs read, and what a host's request costs on it (`tick`).
  const seen = [];
  const clock = { t: 0, now: () => clock.t };
  const hang = (signal) =>
    new Promise((_, reject) => {
      if (signal?.aborted) return reject(signal.reason);
      signal?.addEventListener('abort', () => reject(signal.reason), { once: true });
    });
  const fakeFetch = async (url, init = {}) => {
    const u = new URL(String(url));
    seen.push({ url: u.href, redirect: init.redirect });
    if (u.origin === PLC) {
      const did = decodeURIComponent(u.pathname.slice(1));
      return didDocs.has(did) ? json(200, didDocument(did, didDocs.get(did))) : json(404, { message: 'DID not registered' });
    }
    if (u.pathname === '/.well-known/did.json') {
      const did = `did:web:${encodeURIComponent(u.host)}`;
      if (didDocs.has(did)) return json(200, didDocument(did, didDocs.get(did)));
    }
    const h = hosts.get(u.origin);
    if (!h || h.down) throw new TypeError('fetch failed');
    if (h.tick) clock.t += h.tick;
    if (h.hang) return hang(init.signal);
    if (u.pathname === '/xrpc/com.atproto.sync.getRepoStatus') {
      if (h.noRepoStatus) return json(501, { error: 'MethodNotImplemented', message: 'Method Not Implemented' });
      const did = u.searchParams.get('did');
      const a = h.accounts.get(did);
      if (!a) return json(400, { error: 'RepoNotFound', message: `Could not find repo for DID: ${did}` });
      return a.status === 'active' ? json(200, { did, active: true, rev: '3m2c3bd5wxk2a' }) : json(200, { did, active: false, status: a.status });
    }
    if (u.pathname === '/xrpc/com.atproto.repo.getRecord') {
      const did = u.searchParams.get('repo');
      const uri = `at://${did}/${u.searchParams.get('collection')}/${u.searchParams.get('rkey')}`;
      const a = h.accounts.get(did);
      if (!a || a.status !== 'active') {
        if (h.appView) return h.appView(uri);
        if (h.namesInactive && a) return json(400, { error: NAMED[a.status], message: `Repo has been ${a.status}: ${did}` });
        return json(400, { error: 'InvalidRequest', message: 'Could not locate record' });
      }
      const value = a.records[`${u.searchParams.get('collection')}/${u.searchParams.get('rkey')}`];
      return value ? json(200, { uri, cid: 'bafyreib2rxk3rybk3aobmv5cjuql3bm2twh4jo5uxgf5j3e3ahjndxg2le', value }) : json(400, { error: 'RecordNotFound', message: `Could not locate record: ${uri}` });
    }
    return json(404, { error: 'XRPCNotSupported', message: 'XRPCNotSupported' });
  };
  const account = (h, did, status = 'active') => h.accounts.set(did, { status, records: { 'to.atpota.tracker.checkins/self': CHECKINS } });

  // The tables, in memory: the rows the run reads, claims and moves on.
  const rows = new Map();
  const pushes = [];
  const failuresMarked = [];
  let seq = 0;
  const store = {
    onDue: null,
    async dueSchedules(now, limit) {
      if (store.onDue) store.onDue();
      return [...rows.values()].filter((r) => r.next_due_at && Date.parse(r.next_due_at) <= now).slice(0, limit).map((r) => JSON.parse(JSON.stringify(r)));
    },
    async claimSchedule(row, next, patch = {}) {
      const r = rows.get(row.id);
      if (!r || (r.claim || 0) !== (row.claim || 0)) return false;
      Object.assign(r, patch, next ? { next_due_at: new Date(next.at).toISOString(), next_due_date: next.date, next_due_n: next.n } : { next_due_at: null, next_due_date: null, next_due_n: null }, { claim: (row.claim || 0) + 1 });
      return true;
    },
    async deleteScheduleById(id) {
      rows.delete(id);
    },
    async deleteSubscriptionById(id) {
      for (const [k, r] of rows) if (r.subscription.id === id) rows.delete(k);
    },
    async markSent() {},
    async markFailure(id, n) {
      failuresMarked.push({ id, n });
    },
  };
  const webpush = {
    hangOn: new Set(), // endpoints whose push service never answers
    async sendNotification(sub, payload) {
      if (webpush.hangOn.has(sub.endpoint)) return new Promise(() => {});
      pushes.push({ endpoint: sub.endpoint, payload: JSON.parse(payload) });
    },
  };
  const due = (did, { created = '2026-10-01T00:00:00.000Z' } = {}) => {
    seq++;
    const row = {
      id: `sch_${seq}`, did, checkin_id: 'evening', name: 'Evening', kind: 'times', count: 2, days: [], times: ['07:00', '20:30'],
      window_from: null, window_to: null, timezone: 'Europe/London', paused: false, paused_until: null,
      next_due_at: '2026-10-18T19:30:00.000Z', next_due_date: '2026-10-18', next_due_n: 2, created_at: created, claim: 0,
      subscription: { id: `sub_${seq}`, did, endpoint: `https://fcm.googleapis.com/fcm/send/bench-${seq}`, p256dh: 'p', auth: 'a', failures: 0 },
    };
    rows.set(row.id, row);
    return row;
  };
  const pushedTo = (row) => pushes.some((p) => p.endpoint === row.subscription.endpoint);

  // lib/push.js, loaded fresh over these fakes.
  const pushPath = require.resolve('../lib/push.js');
  const realLoad = Module._load;
  const realFetch = globalThis.fetch;
  const savedEnv = { ...process.env };
  Object.assign(process.env, { VAPID_PUBLIC_KEY: 'BPublicBench', VAPID_PRIVATE_KEY: 'privateBench', VAPID_SUBJECT: 'mailto:bench@example.com', CRON_SECRET: 'bench-secret' });
  // The production rules and the default PLC directory, whatever this shell has.
  for (const k of ['PLC_URL', 'SPACES_ALLOW_INSECURE_HOSTS']) delete process.env[k];
  // The names the bench's hosts resolve to: public, but for one private host.
  const ADDRESSES = { 'pds-internal.bench.test': ['10.1.2.3'] };
  const lookups = [];
  const fakeLookup = async (hostname) => {
    lookups.push(hostname);
    return ADDRESSES[hostname] || ['93.184.215.14'];
  };
  Module._load = function (request, parent, ...rest) {
    if (parent && parent.filename === pushPath) {
      if (request === './push-store') return store;
      if (request === './supabase') return { isSupabaseAvailable: () => true };
      if (request === 'web-push') return webpush;
      // The real outbound rules and guarded fetch, over the bench's DNS.
      if (request === './spaces') return { ...realLoad.call(this, request, parent, ...rest), defaultLookup: fakeLookup };
    }
    return realLoad.call(this, request, parent, ...rest);
  };
  delete require.cache[pushPath];
  let push;
  const { log, warn } = console;
  try {
    console.log = console.warn = () => {}; // lib/config.js says what it read
    push = require(pushPath);
    Object.assign(console, { log, warn });
    ok(push.pushConfig().configured, `the bench's push config is complete (missing ${push.pushConfig().missing.join(', ')})`);
  } finally {
    Object.assign(console, { log, warn });
    Module._load = realLoad;
  }
  globalThis.fetch = fakeFetch;
  try {
    const A = host('https://pds-a.bench.test');
    const D = 'did:plc:benchdeactivatedaaaaaaaa';
    const T = 'did:plc:benchtakendownaaaaaaaaaa';
    const G = 'did:plc:benchgoneaaaaaaaaaaaaaaa';
    const L = 'did:plc:benchliveaaaaaaaaaaaaaaa';
    const M = 'did:plc:benchmoveraaaaaaaaaaaaaa';
    account(A, L);
    account(A, D, 'deactivated');
    account(A, T, 'takendown');
    account(A, M);
    for (const did of [D, T, G, L, M]) didDocs.set(did, 'https://pds-a.bench.test');
    // Another host that names the state on a repo read and has no getRepoStatus.
    const N = host('https://pds-names.bench.test', { namesInactive: true, noRepoStatus: true });
    const S = 'did:plc:benchsuspendedaaaaaaaaaa';
    account(N, S, 'suspended');
    didDocs.set(S, 'https://pds-names.bench.test');
    // A PDS that hands an unserved account's read to an AppView answering RecordNotFound.
    const V = host('https://pds-appview.bench.test', { appView: (uri) => json(400, { error: 'RecordNotFound', message: `Could not locate record: ${uri}` }) });
    const VD = 'did:plc:benchappviewdeactaaaaaaa';
    account(V, VD, 'deactivated');
    didDocs.set(VD, 'https://pds-appview.bench.test');
    // Best effort stays: a host that can't say, or doesn't answer at all.
    const Q = host('https://pds-quiet.bench.test', { noRepoStatus: true });
    const QL = 'did:plc:benchquietaaaaaaaaaaaaaa';
    account(Q, QL);
    didDocs.set(QL, 'https://pds-quiet.bench.test');
    host('https://pds-down.bench.test', { down: true });
    const DN = 'did:plc:benchdownaaaaaaaaaaaaaaa';
    didDocs.set(DN, 'https://pds-down.bench.test');

    const live = due(L);
    const deact = due(D);
    const taken = due(T);
    const gone = due(G);
    const susp = due(S);
    const viaAppView = due(VD);
    const quiet = due(QL);
    const down = due(DN);
    const mover = due(M);
    // A second mover, cached at the PDS that hands an unserved account's read
    // to an AppView, whose new PDS can't say how it is.
    const M2 = 'did:plc:benchmovertwoaaaaaaaaaaa';
    account(V, M2);
    didDocs.set(M2, 'https://pds-appview.bench.test');
    const mover2 = due(M2);

    let stats = await push.runDue({ now: Date.parse('2026-10-18T19:31:00Z') });
    ok(pushedTo(live) && pushedTo(mover) && pushedTo(mover2), `an active account is reminded (sent ${stats.sent})`);
    ok(!pushedTo(deact), 'a deactivated account is not (the PDS: getRecord InvalidRequest "Could not locate record", getRepoStatus active:false deactivated)');
    ok(!pushedTo(taken), 'nor a taken-down one (getRepoStatus active:false takendown)');
    ok(!pushedTo(susp), 'nor one its host names suspended on the read (RepoSuspended), with no getRepoStatus to ask');
    ok(!pushedTo(gone), 'nor one its PDS no longer has (getRepoStatus RepoNotFound)');
    ok(!pushedTo(viaAppView), 'nor a deactivated one whose PDS hands the read to an AppView that says RecordNotFound');
    ok(stats.skipped.inactive === 5, `each is skipped as inactive (got ${JSON.stringify(stats.skipped)})`);
    ok(pushedTo(quiet) && pushedTo(down), "a PDS that can't say, or doesn't answer, still never stops a reminder");
    for (const [name, row] of Object.entries({ deact, taken, susp, gone, viaAppView })) {
      const kept = rows.get(row.id);
      ok(kept && kept.next_due_at === '2026-10-19T06:00:00.000Z' && kept.next_due_n === 1, `${name}: the schedule stays and moves on to its next moment (got ${kept ? kept.next_due_at : 'deleted'})`);
    }

    // The account comes back: its next moment is sent, from the schedule kept.
    A.accounts.get(D).status = 'active';
    // The mover moves: the PDS cached for it now holds it deactivated.
    const B = host('https://pds-b.bench.test');
    account(B, M);
    A.accounts.get(M).status = 'deactivated';
    didDocs.set(M, 'https://pds-b.bench.test');
    // The second mover's new PDS has no getRepoStatus; the one it left
    // holds it deactivated and its AppView says RecordNotFound.
    const C = host('https://pds-c.bench.test', { noRepoStatus: true });
    account(C, M2);
    V.accounts.get(M2).status = 'deactivated';
    didDocs.set(M2, 'https://pds-c.bench.test');
    pushes.length = 0;
    stats = await push.runDue({ now: Date.parse('2026-10-19T06:01:00Z') });
    ok(pushedTo(deact), `reactivated, it is reminded again (got ${JSON.stringify(stats.skipped)})`);
    ok(!pushedTo(taken) && !pushedTo(susp), 'the others still are not');
    ok(pushedTo(mover), 'an account that moved is asked about where it is now, not where it was cached');
    ok(rows.has(mover2.id) && pushedTo(mover2), `one that moved to a PDS that can't say how it is: its record is read there, not at the PDS it left, so its schedule is neither deleted nor skipped (got ${JSON.stringify(stats.skipped)})`);

    // B1: every read keeps to the outbound host rules (lib/config.js#outboundUrl,
    // lib/spaces.js#safeFetch), whatever a DID document names.
    console.log("the send run's reads: only to a PDS the outbound host rules allow (B1)");
    console.warn = () => {}; // the run's own warnings (a refused PDS, a failed send), restored below
    rows.clear();
    pushes.length = 0;
    seen.length = 0;
    lookups.length = 0;
    const named = {
      'http, a port and an address': ['did:plc:benchloopbackaaaaaaaaaaa', 'http://127.0.0.1:2583'],
      'a name that resolves to a private address': ['did:plc:benchprivatehostaaaaaaaa', 'https://pds-internal.bench.test'],
      'the link-local metadata address': ['did:plc:benchmetadataaaaaaaaaaaa', 'https://169.254.169.254'],
      'a port': ['did:plc:benchportaaaaaaaaaaaaaaa', 'https://pds-a.bench.test:8443'],
      'a did:web on localhost with a port': ['did:web:localhost%3A8080', 'https://pds-a.bench.test'],
      'a did:web on an address': ['did:web:10.0.0.9', 'https://pds-a.bench.test'],
    };
    const ruled = {};
    for (const [what, [did, pds]] of Object.entries(named)) {
      didDocs.set(did, pds);
      ruled[what] = due(did);
    }
    account(host('https://pds-internal.bench.test'), named['a name that resolves to a private address'][0]);
    // A did:web on a public name is read as before: this one is deactivated.
    const WEB = 'did:web:alice.bench.test';
    didDocs.set(WEB, 'https://pds-a.bench.test');
    account(A, WEB, 'deactivated');
    const web = due(WEB);
    stats = await push.runDue({ now: Date.parse('2026-10-18T19:31:00Z') });
    const hostsAsked = new Set(seen.map((r) => new URL(r.url).host));
    const plcRuled = Object.values(named).map(([did]) => did).filter((did) => did.startsWith('did:plc:'));
    ok(plcRuled.every((did) => seen.some((r) => decodeURIComponent(r.url) === `${PLC}/${did}`)), 'each did:plc document is read (so what follows is the PDS rule, not the DID)');
    ok(!hostsAsked.has('127.0.0.1:2583'), `a DID document naming http://127.0.0.1:2583 gets no request there (asked: ${[...hostsAsked].join(', ')})`);
    ok(lookups.includes('pds-internal.bench.test') && !hostsAsked.has('pds-internal.bench.test'), 'a PDS whose name resolves to a private address is looked up and refused: no request goes to it');
    ok(!hostsAsked.has('169.254.169.254'), 'nor to the link-local metadata address');
    ok(!hostsAsked.has('pds-a.bench.test:8443'), 'nor to a PDS on a port');
    ok(![...hostsAsked].some((h) => h.startsWith('localhost') || h === '10.0.0.9'), 'a did:web on localhost or an address: not even its document is fetched');
    ok(seen.length > 0 && seen.every((r) => r.redirect === 'error'), `every request the run makes follows no redirect (${seen.filter((r) => r.redirect !== 'error').map((r) => r.url).join(', ') || 'all do'})`);
    ok(Object.values(ruled).every(pushedTo), `couldn't ask still never stops a reminder: each of those is sent (sent ${stats.sent})`);
    ok(!pushedTo(web) && stats.skipped.inactive === 1 && hostsAsked.has('alice.bench.test'), `a did:web on a public name: its document and its PDS are read, and its deactivated account is not reminded (got ${JSON.stringify(stats.skipped)})`);

    // B4: the run's clock. A reminder it claims is sent before the function's
    // 30 s; one it can't send in time is left due for the next run.
    console.log("the send run's clock: what it claims, it sends before the function ends (B4)");
    const vercel = JSON.parse(readFileSync(join(HERE, '..', 'vercel.json'), 'utf8'));
    const globRe = (g) => new RegExp(`^${g.split('**/').map((part) => part.split('*').map((x) => x.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('[^/]*')).join('(?:.*/)?')}$`);
    const fnKey = Object.keys(vercel.functions || {}).find((k) => k === 'api/push/send.js' || globRe(k).test('api/push/send.js'));
    const maxMs = (vercel.functions?.[fnKey]?.maxDuration || 0) * 1000;
    const RT = push.RUN_TIMING || {};
    const claimBy = RT.runEndMs - RT.sendMs - 2 * RT.storeMs;
    ok(maxMs === 30_000 && RT.runEndMs <= maxMs - 2_000, `the run's work ends by ${RT.runEndMs} ms, at least 2 s inside api/push/send.js's ${maxMs} ms (vercel.json)`);
    ok(claimBy === 15_000 && RT.sendMs === 8_000 && RT.storeMs === 2_000, `a reminder is claimed only before ${claimBy} ms: the claim, an 8 s send and markSent then end by ${RT.runEndMs} ms`);
    // verify:be6: vercel.json ships no crons block (docs/SETUP.md §8), so the
    // backend's own docs never say it runs the send.
    const saysVercelRuns = (rel) => /vercel\.json`? runs it|Vercel's cron sends this[^\n]*\n?[^\n]*vercel\.json\)/i.test(readFileSync(join(HERE, '..', rel), 'utf8'));
    ok(!vercel.crons && !saysVercelRuns('README.md') && !saysVercelRuns('env.example'), 'vercel.json has no crons block, and README.md and env.example never say it runs /api/push/send');

    const runAt = (opts = {}) => push.runDue({ now: Date.parse('2026-10-18T19:31:00Z'), clock: clock.now, ...opts });
    const stillDue = (row) => {
      const r = rows.get(row.id);
      return !!r && r.claim === 0 && r.next_due_at === '2026-10-18T19:30:00.000Z';
    };
    // Reads that run past the cut-off (6 s each on the bench's clock: the
    // status and the record, then the occurrence, 18 s).
    rows.clear();
    pushes.length = 0;
    clock.t = 0;
    const SLOW = host('https://pds-slow.bench.test', { tick: 6_000 });
    const SL = 'did:plc:benchslowreadsaaaaaaaaaa';
    account(SLOW, SL);
    didDocs.set(SL, 'https://pds-slow.bench.test');
    const slow = due(SL);
    stats = await runAt();
    ok(!pushedTo(slow) && stillDue(slow) && stats.skipped.budget === 1, `a reminder whose reads end after the cut-off is not claimed: it stays due, as it was (got ${JSON.stringify(stats.skipped)}, claim ${rows.get(slow.id)?.claim}, sent ${stats.sent})`);
    SLOW.tick = 0;
    clock.t = 0;
    stats = await runAt();
    ok(pushedTo(slow) && !stillDue(slow), `the next run sends it (sent ${stats.sent})`);

    // One found not due needs only its claim, so it still moves on after the
    // cut-off (16 s of reads; the check-in is paused on the record).
    rows.clear();
    pushes.length = 0;
    clock.t = 0;
    SLOW.tick = 8_000;
    const SP = 'did:plc:benchslowpausedaaaaaaaaa';
    SLOW.accounts.set(SP, { status: 'active', records: { 'to.atpota.tracker.checkins/self': { checkins: [{ ...CHECKINS.checkins[0], paused: true }] } } });
    didDocs.set(SP, 'https://pds-slow.bench.test');
    const slowPaused = due(SP);
    stats = await runAt();
    ok(!pushedTo(slowPaused) && !stillDue(slowPaused) && stats.skipped.paused === 1, `a reminder found paused after the cut-off is still moved on (got ${JSON.stringify(stats.skipped)})`);
    SLOW.tick = 0;

    // No row starts after the cut-off.
    rows.clear();
    pushes.length = 0;
    seen.length = 0;
    clock.t = 0;
    const late = [due(L), due(QL)];
    store.onDue = () => {
      clock.t += 15_500;
    };
    stats = await runAt();
    store.onDue = null;
    ok(late.every(stillDue) && pushes.length === 0 && seen.length === 0 && stats.skipped.budget === 2, `rows not begun by the cut-off are left due, unread, and counted (got ${JSON.stringify(stats.skipped)}, ${seen.length} requests)`);

    // On the real clock, with a short timing: a PDS that never answers is
    // given up on at the read deadline, and nothing claimed goes unsent.
    const within = (p, ms) => Promise.race([p, new Promise((r) => setTimeout(() => r('no answer'), ms))]);
    rows.clear();
    pushes.length = 0;
    const HANG = host('https://pds-hang.bench.test', { hang: true });
    const HG = 'did:plc:benchhangingpdsaaaaaaaaa';
    account(HANG, HG);
    didDocs.set(HG, 'https://pds-hang.bench.test');
    const hung = due(HG);
    const short = { runEndMs: 1_500, storeMs: 100, sendMs: 300 }; // reads cut at 1 s
    let began = Date.now();
    let answer = await within(push.runDue({ now: Date.parse('2026-10-18T19:31:00Z'), timing: short }), 3_000);
    let took = Date.now() - began;
    ok(answer !== 'no answer' && took < short.runEndMs, `a PDS that never answers: the run answers in ${took} ms, inside its ${short.runEndMs} ms`);
    ok(pushedTo(hung) || stillDue(hung), 'and the reminder is either sent or left due, never claimed and dropped');

    // A push service that never answers is given up on at sendMs.
    rows.clear();
    pushes.length = 0;
    failuresMarked.length = 0;
    const stuck = due(L);
    webpush.hangOn.add(stuck.subscription.endpoint);
    began = Date.now();
    answer = await within(push.runDue({ now: Date.parse('2026-10-18T19:31:00Z'), timing: { runEndMs: 5_000, storeMs: 100, sendMs: 300 } }), 3_000);
    took = Date.now() - began;
    webpush.hangOn.clear();
    ok(answer !== 'no answer' && took < 2_000 && answer.failed === 1 && failuresMarked.some((f) => f.id === stuck.subscription.id), `a push service that never answers: given up on after the send's 300 ms and counted a failure (took ${took} ms, ${JSON.stringify(answer === 'no answer' ? answer : { failed: answer.failed })})`);
  } finally {
    console.warn = warn;
    globalThis.fetch = realFetch;
    for (const k of ['VAPID_PUBLIC_KEY', 'VAPID_PRIVATE_KEY', 'VAPID_SUBJECT', 'CRON_SECRET', 'PLC_URL', 'SPACES_ALLOW_INSECURE_HOSTS']) {
      if (k in savedEnv) process.env[k] = savedEnv[k];
      else delete process.env[k];
    }
    delete require.cache[pushPath];
  }
});

console.log('');
if (failures) {
  console.error(`check-push: ${failures} of ${checks} checks FAILED`);
  process.exit(1);
}
console.log(`check-push: ${checks} checks passed`);
