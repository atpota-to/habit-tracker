/**
 * Check-in reminders: the pure schedule maths (plan P6.3, docs/design/reminders.md).
 *
 * Given one device's reminder schedule for one check-in, which moments are
 * reminders, as real instants in the device's time zone, and which comes next.
 * No I/O, no clock (every `now` is an argument), no dependencies: it runs under
 * plain Node, and backend/scripts/check-push.mjs asserts it.
 *
 * PARITY CONTRACT with src/utils/checkin.js (the app's own model), so a
 * reminder lands on the moment the app shows as due:
 *   - the seed rule (FNV-1a of `${id}|${date}`), the LCG (Numerical Recipes
 *     constants), its one warm-up step and the stratified draw in the middle
 *     80% of each of `count` equal parts of the window are COPIES of
 *     seedFor / lcg / randomMinutes there;
 *   - a missing or malformed window falls back to the same 10:00 to 20:00;
 *     a window that ends at or before it starts runs past midnight and keeps its
 *     late moments on the day it started;
 *   - `times` asks the earliest `count` of the device's times, sorted and
 *     de-duplicated, '24:00' and malformed ones dropped;
 *   - a check-in runs on the ISO weekdays in `days` (1 = Monday), every day
 *     when that is empty;
 *   - wall times become instants the way `new Date(y, m, d, 0, minutes)` does
 *     in that zone: minutes past 1440 roll into the next day, a time inside a
 *     DST gap moves past it (the offset before the change), an ambiguous one
 *     takes the earlier instant; moments are then sorted by instant and slot n
 *     follows that order.
 * Change one side, change the other; the check script compares them across
 * zones, DST weeks, windows and counts.
 */

const MAX_COUNT = 24;
const DAY_MS = 24 * 60 * 60 * 1000;
const MINUTE_MS = 60 * 1000;

/** The window a `random` check-in draws inside when the device has none (src/utils/checkin.js#DEFAULT_RANDOM_WINDOW). */
const DEFAULT_RANDOM_WINDOW = { start: '10:00', end: '20:00' };

/** A check-in id: record-key safe, the prefix of its occurrence rkeys (src/utils/checkin.js#CHECKIN_ID_RE). */
const CHECKIN_ID_RE = /^[a-z0-9][a-z0-9-]{0,31}$/;

/** The kinds that have moments to remind about. `anytime` and `count` have none. */
const REMINDER_KINDS = ['times', 'random'];

/** A reminder more than this late (the cron was down, the row was stuck) is skipped, not sent. */
const STALE_MS = 30 * MINUTE_MS;

/** How far ahead nextMoment looks: a week of days that don't run, plus the day before and after. */
const LOOKAHEAD_DAYS = 9;

const NAME_MAX = 64; // graphemes in the lexicon; clamped here by code point
const TZ_MAX = 64;

const DAY_RE = /^(\d{4})-(\d{2})-(\d{2})$/;
const CLOCK_RE = /^([01]?\d|2[0-3]):([0-5]\d)$/;

const pad = (n) => String(n).padStart(2, '0');

/* ==========================================================================
   Days and clock times (civil days, no zone)
   ========================================================================== */

// [year, monthIndex, day] for a real calendar day, else null ('2026-02-30' is null).
function ymd(day) {
  const m = typeof day === 'string' ? DAY_RE.exec(day) : null;
  if (!m) return null;
  const y = Number(m[1]);
  const mo = Number(m[2]) - 1;
  const d = Number(m[3]);
  const probe = new Date(Date.UTC(y, mo, d));
  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() !== mo || probe.getUTCDate() !== d) return null;
  return [y, mo, d];
}

function isDay(day) {
  return ymd(day) !== null;
}

/** The civil day `n` days after `day` ('YYYY-MM-DD'); null if not a day. */
function addDays(day, n) {
  const p = ymd(day);
  if (!p || !Number.isFinite(n)) return null;
  const d = new Date(Date.UTC(p[0], p[1], p[2] + Math.trunc(n)));
  return `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`;
}

/** ISO weekday of a civil day: 1 = Monday ... 7 = Sunday; null if not a day. */
function isoWeekday(day) {
  const p = ymd(day);
  if (!p) return null;
  return ((new Date(Date.UTC(p[0], p[1], p[2])).getUTCDay() + 6) % 7) + 1;
}

/** Minutes after midnight for 'HH:MM' (or 'H:MM'), and '24:00' as 1440; null otherwise. */
function parseClock(s) {
  if (typeof s !== 'string') return null;
  const t = s.trim();
  if (t === '24:00') return 1440;
  const m = CLOCK_RE.exec(t);
  return m ? Number(m[1]) * 60 + Number(m[2]) : null;
}

/** 'HH:MM', zero-padded, for a valid clock time below 24:00; null otherwise. */
function cleanClock(s) {
  const m = parseClock(s);
  return m != null && m < 1440 ? `${pad(Math.floor(m / 60))}:${pad(m % 60)}` : null;
}

/* ==========================================================================
   Time zones (Intl only: no tz database of our own)
   ========================================================================== */

const formatters = new Map();
function formatterFor(tz) {
  let f = formatters.get(tz);
  if (!f) {
    f = new Intl.DateTimeFormat('en-US', {
      timeZone: tz,
      hourCycle: 'h23',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
    });
    if (formatters.size > 500) formatters.clear();
    formatters.set(tz, f);
  }
  return f;
}

/** True for an IANA zone this runtime knows ('Europe/London', 'UTC'). */
function isValidTimeZone(tz) {
  if (typeof tz !== 'string' || !tz || tz.length > TZ_MAX) return false;
  try {
    formatterFor(tz).format(0);
    return true;
  } catch {
    return false;
  }
}

// The wall clock in `tz` at instant `ms`, as a UTC-epoch number of the same
// fields (so wall - instant is the zone's offset there), whole seconds.
function wallMs(ms, tz) {
  const parts = {};
  for (const p of formatterFor(tz).formatToParts(new Date(ms))) parts[p.type] = p.value;
  const hour = Number(parts.hour) % 24;
  return Date.UTC(Number(parts.year), Number(parts.month) - 1, Number(parts.day), hour, Number(parts.minute), Number(parts.second));
}

/** The zone's UTC offset at instant `ms`, in ms (+3 600 000 for BST). */
function offsetAt(ms, tz) {
  const base = Math.floor(ms / 1000) * 1000;
  return wallMs(base, tz) - base;
}

/** The local civil day in `tz` at instant `ms`, 'YYYY-MM-DD'. */
function localDay(ms, tz) {
  const d = new Date(wallMs(ms, tz));
  return `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`;
}

/**
 * The instant of wall time `minutes` after midnight of civil `day` in `tz`,
 * as `new Date(y, m, d, 0, minutes)` would give with that zone as local time:
 * minutes past 1440 roll on; an ambiguous wall time (the hour repeated when
 * clocks go back) is the earlier instant; a skipped one (clocks go forward)
 * uses the offset from before the change, so it lands just past the gap.
 * Returns epoch ms, or null.
 */
function zonedInstant(day, minutes, tz) {
  const p = ymd(day);
  if (!p || !Number.isFinite(minutes) || minutes < 0) return null;
  const t = Date.UTC(p[0], p[1], p[2], 0, Math.trunc(minutes)); // the wall time, read as if UTC
  const before = offsetAt(t - DAY_MS, tz);
  const after = offsetAt(t + DAY_MS, tz);
  const candidates = [...new Set([t - before, t - after])].filter((u) => offsetAt(u, tz) === t - u);
  if (candidates.length) return Math.min(...candidates);
  return t - before;
}

/* ==========================================================================
   Seeded random moments (COPIES of src/utils/checkin.js: keep in step)
   ========================================================================== */

/** The 32-bit seed for a check-in's random moments on a day: FNV-1a of `${id}|${date}`. */
function seedFor(id, date) {
  const s = `${id}|${date}`;
  let h = 0x811c9dc5;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h >>> 0;
}

/** The LCG (Numerical Recipes constants): numbers in [0, 1), same seed same sequence. */
function lcg(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 0x100000000;
  };
}

// A random window as [start, end] minutes; `end` past 1440 for a window that
// runs past midnight. Missing or malformed reads as DEFAULT_RANDOM_WINDOW.
function windowMinutes(window) {
  let start = parseClock(window?.start ?? window?.from);
  let end = parseClock(window?.end ?? window?.to);
  if (start == null || end == null || start === end || start >= 1440) {
    start = parseClock(DEFAULT_RANDOM_WINDOW.start);
    end = parseClock(DEFAULT_RANDOM_WINDOW.end);
  }
  if (end <= start) end += 1440;
  return [start, end];
}

/** The `count` random moments of a check-in on a day, minutes after that day's midnight, ascending. */
function randomMinutes(id, date, count, window) {
  const n = Number.isInteger(count) ? Math.min(MAX_COUNT, Math.max(1, count)) : 1;
  const [start, end] = windowMinutes(window);
  const rand = lcg(seedFor(id, date));
  rand(); // warm up: the first step of an LCG still tracks its seed
  const width = (end - start) / n;
  return Array.from({ length: n }, (_, i) => Math.floor(start + width * (i + 0.1 + 0.8 * rand())));
}

/* ==========================================================================
   A device's reminder schedule
   ========================================================================== */

/**
 * Read and check what a device sent (POST /push/subscription, action 'put').
 * Returns { ok: true, schedule } or { ok: false, error } where schedule is
 *   { checkinId, name, kind: 'times' | 'random', count, days: number[],
 *     times: 'HH:MM'[], window: { from, to } | null, timezone, paused,
 *     pausedUntil: ISO string | null }
 * `times` keeps every time the device has, sorted and de-duplicated (the
 * moments use the earliest `count`, as the app does); a random window is
 * stored as given (it must be two different times).
 */
function normalizeScheduleInput(input) {
  const s = input && typeof input === 'object' && !Array.isArray(input) ? input : null;
  if (!s) return { ok: false, error: 'A schedule is required' };
  const checkinId = typeof s.checkinId === 'string' ? s.checkinId : '';
  if (!CHECKIN_ID_RE.test(checkinId)) return { ok: false, error: 'Invalid check-in id' };
  if (!REMINDER_KINDS.includes(s.kind)) return { ok: false, error: 'Only check-ins at set times or random moments can remind' };
  const name = [...String(typeof s.name === 'string' ? s.name : '').trim()].slice(0, NAME_MAX).join('');
  const count = Number.isInteger(s.count) ? Math.min(MAX_COUNT, Math.max(1, s.count)) : 1;
  const days = Array.isArray(s.days)
    ? [...new Set(s.days.filter((d) => Number.isInteger(d) && d >= 1 && d <= 7))].sort((a, b) => a - b)
    : [];
  if (!isValidTimeZone(s.timezone)) return { ok: false, error: 'Invalid time zone' };
  let times = [];
  let window = null;
  if (s.kind === 'times') {
    times = [...new Set((Array.isArray(s.times) ? s.times : []).map(cleanClock).filter(Boolean))].sort().slice(0, MAX_COUNT);
    if (!times.length) return { ok: false, error: 'A check-in at set times needs a time on this device' };
  } else {
    const from = cleanClock(s.window?.from ?? s.window?.start);
    const to = cleanClock(s.window?.to ?? s.window?.end);
    if (!from || !to || from === to) return { ok: false, error: 'Invalid random window' };
    window = { from, to };
  }
  const until = typeof s.pausedUntil === 'string' ? Date.parse(s.pausedUntil) : NaN;
  return {
    ok: true,
    schedule: {
      checkinId,
      name,
      kind: s.kind,
      count,
      days,
      times,
      window,
      timezone: s.timezone,
      paused: s.paused === true,
      pausedUntil: Number.isFinite(until) ? new Date(until).toISOString() : null,
    },
  };
}

/** Does the schedule run on this civil day? Empty `days` is every day. */
function runsOn(schedule, day) {
  const w = isoWeekday(day);
  if (!w) return false;
  const days = Array.isArray(schedule?.days) ? schedule.days : [];
  return days.length === 0 || days.includes(w);
}

// The device's times as minutes, sorted, de-duplicated, below 24:00.
function timeMinutes(times) {
  const mins = (Array.isArray(times) ? times : []).map(parseClock).filter((m) => m != null && m < 1440);
  return [...new Set(mins)].sort((a, b) => a - b);
}

/**
 * The reminder moments of a schedule's occurrences on one civil day:
 * [{ date, n, at }] with `at` in epoch ms, ascending, n the occurrence's slot
 * (its rkey is `<checkinId>-<date>-<n>`). A `times` slot this device has no
 * time for has no moment; a random moment past midnight keeps `date`.
 */
function momentsForDay(schedule, day) {
  if (!schedule || !REMINDER_KINDS.includes(schedule.kind) || !isDay(day) || !runsOn(schedule, day)) return [];
  if (!isValidTimeZone(schedule.timezone)) return [];
  const count = Number.isInteger(schedule.count) ? Math.min(MAX_COUNT, Math.max(1, schedule.count)) : 1;
  const mins =
    schedule.kind === 'times'
      ? timeMinutes(schedule.times).slice(0, count)
      : randomMinutes(schedule.checkinId, day, count, schedule.window);
  const ats = mins.map((m) => zonedInstant(day, m, schedule.timezone)).filter((x) => x != null);
  ats.sort((a, b) => a - b);
  return ats.map((at, i) => ({ date: day, n: i + 1, at }));
}

/**
 * The first reminder moment strictly after `afterMs`: { date, n, at } or null
 * (nothing in the next LOOKAHEAD_DAYS, which only happens with no times).
 * Pauses are not looked at here: whether a moment is sent is decided when it
 * comes, against the check-in as it is then.
 */
function nextMoment(schedule, afterMs) {
  if (!schedule || !Number.isFinite(afterMs) || !isValidTimeZone(schedule.timezone)) return null;
  const start = addDays(localDay(afterMs, schedule.timezone), -1);
  let best = null;
  for (let i = 0; i <= LOOKAHEAD_DAYS; i++) {
    const day = addDays(start, i);
    for (const m of momentsForDay(schedule, day)) {
      if (m.at > afterMs && (!best || m.at < best.at)) best = m;
    }
    // Moments only move forward from one day to the next, and a day's moments
    // can spill into the next day (a window past midnight): one more day, then stop.
    if (best && i > 0 && day > best.date) break;
  }
  return best;
}

/** Is `moment` (epoch ms) a moment of this schedule on `date` with slot `n`? */
function isMoment(schedule, date, n, atMs) {
  return momentsForDay(schedule, date).some((m) => m.n === n && m.at === atMs);
}

/** Too late to be worth sending. */
function isStale(atMs, nowMs) {
  return nowMs - atMs > STALE_MS;
}

/**
 * A re-send (a save, a sync) must not drop a moment that is due but not yet
 * sent: the send run moves a row's next moment on when it claims it, so a
 * stored next moment at or before `nowMs` hasn't gone out. Keep it when the
 * new schedule still has that moment and it isn't stale; else null (then
 * the next moment is worked out from now). `row` is the stored schedule row.
 */
function keepDueMoment(row, schedule, nowMs) {
  if (!row || !row.next_due_at || !schedule) return null;
  const at = Date.parse(row.next_due_at);
  if (!Number.isFinite(at) || at > nowMs || isStale(at, nowMs)) return null;
  const date = row.next_due_date;
  const n = Number(row.next_due_n);
  if (!isDay(date) || !Number.isInteger(n)) return null;
  return isMoment(schedule, date, n, at) ? { at, date, n } : null;
}

/** Paused at `atMs`: this check-in is, or the whole account is until `pausedUntil`. */
function isPausedAt(schedule, atMs) {
  if (schedule?.paused === true) return true;
  const until = typeof schedule?.pausedUntil === 'string' ? Date.parse(schedule.pausedUntil) : NaN;
  return Number.isFinite(until) && until > atMs;
}

/** The occurrence record's rkey `<id>-<YYYY-MM-DD>-<n>`, or null. */
function occurrenceRkey(id, date, n) {
  if (!CHECKIN_ID_RE.test(String(id || '')) || !isDay(date) || !Number.isInteger(n) || n < 1 || n > 99) return null;
  return `${id}-${date}-${n}`;
}

/**
 * The notification's words. The server can't know how many cards are left
 * ("6 to go" is the app's to say), so it names the check-in and nothing else:
 * "Time for your evening check-in". A name that already ends in "check-in"
 * isn't doubled; no name reads "Time for your check-in". Mid-sentence, a
 * capitalised first word is lowered and the rest kept as typed, the app's own
 * rule (src/utils/checkinFlow.js#lower), so "AM meds" or "PT with Sam" stay.
 */
function reminderText(name) {
  const base = String(name || '')
    .trim()
    .replace(/\s*check-?in$/i, '')
    .trim();
  const said = /^[A-Z][a-z]/.test(base) ? base[0].toLowerCase() + base.slice(1) : base;
  return { title: said ? `Time for your ${said} check-in` : 'Time for your check-in', body: '' };
}

/* ==========================================================================
   Rows, fresher records, subscriptions
   ========================================================================== */

/** A trackerapp_push_schedules row as a schedule (the shape normalizeScheduleInput returns). */
function scheduleFromRow(row) {
  return {
    checkinId: row.checkin_id,
    name: row.name,
    kind: row.kind,
    count: row.count,
    days: Array.isArray(row.days) ? row.days.map(Number) : [],
    times: Array.isArray(row.times) ? row.times : [],
    window: row.window_from && row.window_to ? { from: row.window_from, to: row.window_to } : null,
    timezone: row.timezone,
    paused: row.paused === true,
    pausedUntil: row.paused_until || null,
  };
}

/**
 * Why a moment should not be sent, judged against the check-in as the public
 * check-ins record has it now (`fresh`: { checkin, pausedUntil }), or ''.
 * Fresher data only ever SKIPS a moment, it never rewrites the device's
 * schedule: a change saved on the device can reach the backend before the
 * device's outbox has written it to the PDS.
 *   paused   the check-in is paused, or the account is at that moment
 *   changed  its kind, count or days no longer have this moment
 */
function freshVeto(fresh, schedule, moment) {
  const c = fresh?.checkin;
  if (!c || typeof c !== 'object') return '';
  if (c.paused === true) return 'paused';
  const until = typeof fresh.pausedUntil === 'string' ? Date.parse(fresh.pausedUntil) : NaN;
  if (Number.isFinite(until) && until > moment.at) return 'paused';
  const s = c.schedule && typeof c.schedule === 'object' ? c.schedule : {};
  if (!REMINDER_KINDS.includes(s.kind) || s.kind !== schedule.kind) return 'changed';
  const count = Number.isInteger(s.count) ? Math.min(MAX_COUNT, Math.max(1, s.count)) : 1;
  if (moment.n > count) return 'changed';
  const days = Array.isArray(s.days) ? s.days.filter((d) => Number.isInteger(d) && d >= 1 && d <= 7) : [];
  if (!runsOn({ days }, moment.date)) return 'changed';
  return '';
}

/**
 * The push services browsers use today. A subscription on any other host is
 * refused, so the send run never POSTs to an address someone made up.
 * Windows endpoints are per-region subdomains of notify.windows.com.
 */
const PUSH_HOSTS = [
  'fcm.googleapis.com',
  'android.googleapis.com',
  'updates.push.services.mozilla.com',
  'push.services.mozilla.com',
  'web.push.apple.com',
  'push.apple.com',
  'notify.windows.com',
];

/** True for an https URL (no credentials) on one of PUSH_HOSTS or `extraHosts`, matched as host suffixes. */
function isPushEndpoint(url, extraHosts = []) {
  if (typeof url !== 'string' || url.length > 1024) return false;
  try {
    const u = new URL(url);
    if (u.protocol !== 'https:' || u.username || u.password) return false;
    const host = u.hostname.toLowerCase();
    const hosts = [...PUSH_HOSTS, ...extraHosts.map((h) => String(h).trim().toLowerCase().replace(/^\.+/, '')).filter(Boolean)];
    return hosts.some((h) => host === h || host.endsWith(`.${h}`));
  } catch {
    return false;
  }
}

const B64URL_RE = /^[A-Za-z0-9_-]+={0,2}$/;

/** A browser's PushSubscription JSON, checked: { endpoint, p256dh, auth } or null. */
function readSubscriptionInput(input, extraHosts = []) {
  const endpoint = input?.endpoint;
  const p256dh = input?.keys?.p256dh;
  const auth = input?.keys?.auth;
  if (!isPushEndpoint(endpoint, extraHosts)) return null;
  if (typeof p256dh !== 'string' || p256dh.length < 16 || p256dh.length > 256 || !B64URL_RE.test(p256dh)) return null;
  if (typeof auth !== 'string' || auth.length < 8 || auth.length > 128 || !B64URL_RE.test(auth)) return null;
  return { endpoint, p256dh, auth };
}

/** The push payload the service worker (public/sw-push.js) shows. */
function reminderPayload(schedule, moment) {
  const { title, body } = reminderText(schedule?.name);
  return {
    v: 1,
    kind: 'checkin-reminder',
    title,
    body,
    url: `/check-in/${encodeURIComponent(schedule.checkinId)}`,
    tag: `checkin-${schedule.checkinId}`,
    checkinId: schedule.checkinId,
    date: moment?.date || null,
    n: moment?.n || null,
    at: moment?.at || null,
  };
}

module.exports = {
  MAX_COUNT,
  DEFAULT_RANDOM_WINDOW,
  CHECKIN_ID_RE,
  REMINDER_KINDS,
  STALE_MS,
  LOOKAHEAD_DAYS,
  isDay,
  addDays,
  isoWeekday,
  parseClock,
  cleanClock,
  isValidTimeZone,
  offsetAt,
  localDay,
  zonedInstant,
  seedFor,
  lcg,
  windowMinutes,
  randomMinutes,
  normalizeScheduleInput,
  runsOn,
  momentsForDay,
  nextMoment,
  isMoment,
  isStale,
  keepDueMoment,
  isPausedAt,
  occurrenceRkey,
  reminderText,
  reminderPayload,
  scheduleFromRow,
  freshVeto,
  PUSH_HOSTS,
  isPushEndpoint,
  readSubscriptionInput,
};
