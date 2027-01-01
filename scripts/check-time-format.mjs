#!/usr/bin/env node
/**
 * check-time-format — a time of day in words (src/utils/timeOfDay.js, D-64):
 * 12-hour until the account picks, on the clock of the device's own time zone,
 * the words each screen makes of it both ways, the setting and where it is
 * kept, and that no screen builds a time of its own.
 *
 *   node scripts/check-time-format.mjs     → exits 0, prints a line per group
 *
 * The other check scripts write their times as the artboards do (20:30), so
 * they set the 24-hour way first; what a reader sees by default is here.
 */
process.env.TZ = 'Europe/London'

import { readFileSync, readdirSync } from 'node:fs'
import * as T from '../src/utils/timeOfDay.js'
import * as Y from '../src/utils/youSettings.js'
import * as P from '../src/utils/privateSettings.js'
import * as S from '../src/utils/checkinSetup.js'
import * as H from '../src/utils/homeModel.js'
import { cardLog, cardWords, whenWords } from '../src/utils/friendsFeed.js'
import { clockFor } from '../src/utils/notifications.js'
import { notificationMeta } from '../src/utils/youNotifications.js'
import { journalItem } from '../src/utils/journal.js'
import { historyItems } from '../src/utils/trackerPage.js'
import { clockModel, conflictChoice, todaySessions } from '../src/utils/timeTracking.js'
import { checkinGroups } from '../src/utils/boardGroups.js'
import { checkinWhen } from '../src/utils/trackerForm.js'
import { whenWords as waitWords } from '../src/utils/accountDeletion.js'
import { trackerCsv } from '../src/utils/exportData.js'
import { CHECKIN_DEVICE_KEYS, PREVIEW_DID, buildFixture } from './preview/fixture.mjs'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
// What is printed has a space that never breaks before AM and PM; written here as a plain one.
const plain = (x) => JSON.parse(JSON.stringify(x ?? null).replaceAll('\u00a0', ' '))
const eq = (a, b, what) => ok(JSON.stringify(plain(a)) === JSON.stringify(b), `${what}: got ${JSON.stringify(plain(a))}, want ${JSON.stringify(b)}`)
function group(name, fn) {
  const before = failures
  try {
    fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
/** What `fn` says each way, the reader put back after: [12-hour, 24-hour]. */
function both(fn) {
  try {
    return ['12h', '24h'].map((f) => {
      T.setTimeFormatViewer(f)
      return fn()
    })
  } finally {
    T.setTimeFormatViewer(null)
  }
}

group('12-hour until the account says otherwise', () => {
  eq(T.timeFormat(), '12h', 'the default')
  eq(T.clockTime('16:47'), '4:47 PM', 'what the owner asked for')
  for (const odd of ['24h ', '24', 24, null, undefined, {}, 'military']) {
    T.setTimeFormatViewer('24h')
    T.setTimeFormatViewer(odd)
    eq(T.timeFormat(), '12h', `${JSON.stringify(odd)} is no format`)
  }
  eq(both(() => T.clockTime('16:47')), ['4:47 PM', '16:47'], 'each way')
})

group('the words of a time', () => {
  const at = (x) => [T.clockTime(x, '12h'), T.clockTime(x, '24h')]
  eq(at('00:00'), ['12:00 AM', '00:00'], 'midnight')
  eq(at('00:05'), ['12:05 AM', '00:05'], 'just after it')
  eq(at('9:05'), ['9:05 AM', '09:05'], 'an unpadded hour')
  eq(at('11:59'), ['11:59 AM', '11:59'], 'the last of the morning')
  eq(at('12:00'), ['12:00 PM', '12:00'], 'noon')
  eq(at('13:00'), ['1:00 PM', '13:00'], 'minutes are always said')
  eq(at('23:59'), ['11:59 PM', '23:59'], 'the last minute')
  eq(at('24:00'), ['12:00 AM', '00:00'], 'the end of a window')
  const d = new Date(2026, 9, 18, 16, 47, 59)
  eq([d, d.toISOString(), d.getTime()].map((x) => T.clockTime(x)), ['4:47 PM', '4:47 PM', '4:47 PM'], 'a Date, its stamp and its milliseconds are one moment')
  ok(T.clockTime('16:47') === '4:47\u00a0PM', 'AM and PM never start a line')
  for (const none of ['', null, undefined, 'nonsense', '25:00', '12:60', NaN, new Date(NaN)]) eq(at(none), ['', ''], `${String(none)} is no time`)
  ok(!/[^\x20-\x7e\u00a0]/.test(T.clockTime('16:47') + T.clockTime('16:47', '24h')), 'figures are 0 to 9')
})

group('two times said together', () => {
  const span = (a, b, f) => Object.values(T.clockSpan(a, b, f)).join(' to ')
  eq(span('21:05', '21:50', '12h'), '9:05 to 9:50 PM', 'the half of the day once')
  eq(span('09:05', '09:50', '12h'), '9:05 to 9:50 AM', 'in the morning too')
  eq(span('11:40', '12:10', '12h'), '11:40 AM to 12:10 PM', 'both across noon')
  eq(span('23:30', '00:10', '12h'), '11:30 PM to 12:10 AM', 'both across midnight')
  eq(span('23:00', '22:00', '12h'), '11:00 PM to 10:00 PM', 'both where it comes round again')
  eq(span('21:05', '21:50', '24h'), '21:05 to 21:50', '24-hour')
  eq(T.clockSpan('21:05', null), { from: '9:05 PM', to: '' }, 'one still open')
})

group('always the clock of the device’s own time zone', () => {
  const stamp = '2026-10-18T15:47:00.000Z'
  const zones = { 'Europe/London': '4:47 PM', 'America/New_York': '11:47 AM', 'America/Los_Angeles': '8:47 AM', 'Asia/Kolkata': '9:17 PM', 'Australia/Lord_Howe': '2:47 AM', UTC: '3:47 PM' }
  try {
    for (const [zone, want] of Object.entries(zones)) {
      process.env.TZ = zone
      eq([T.clockTime(stamp), clockFor({ indexed_at: stamp }), whenWords(Date.parse(stamp), new Date(stamp))], [want, want, want], zone)
      eq(T.clockTime('20:30'), '8:30 PM', `${zone}: a check-in’s own time is the one set`)
    }
  } finally {
    process.env.TZ = 'Europe/London'
  }
})

group('the setting: Time format', () => {
  eq([null, {}, { timeFormat: 'x' }, { timeFormat: '12h' }, { timeFormat: '24h' }].map((p) => Y.timeFormatWord(Y.timeFormatOf(p))), ['12-hour', '12-hour', '12-hour', '12-hour', '24-hour'], 'its value')
  eq(Y.timeFormatChoices(), [{ value: '12h', title: '12-hour', description: '8:30 PM' }, { value: '24h', title: '24-hour', description: '20:30' }], 'its two choices, each showing one time')
  eq(both(() => Y.timeFormatChoices().map((c) => c.description)), [['8:30 PM', '20:30'], ['8:30 PM', '20:30']], 'the same whichever is picked')
  const src = readFileSync(new URL('../src/screens/settings/SettingsRows.jsx', import.meta.url), 'utf8')
  const row = (id) => src.indexOf(`{ id: '${id}', group: 'device'`)
  ok(row('units') > 0 && row('units') < row('timeFormat') && row('timeFormat') < row('keys'), 'its row is after Units, on You and Settings')
  ok(/<ChoiceSheet open=\{sheet === 'timeFormat'\}[^>]* options=\{timeFormatChoices\(\)\} value=\{timeFormatOf\(p\)\} onChange=\{setTimeFormat\} \/>/.test(src), 'its sheet writes through the store')
  ok(P.PRIVATE_KEYS.includes('timeFormat'), 'kept in the private settings where the account can (D-50)')
  for (const id of ['preferences', 'privateSettings']) {
    const f = JSON.parse(readFileSync(new URL(`../lexicons/app.ethogram.${id}.json`, import.meta.url), 'utf8')).defs.main.record
    eq(f.properties.timeFormat?.knownValues, T.TIME_FORMATS, `app.ethogram.${id} knows the two`)
    ok(!(f.required || []).includes('timeFormat'), `${id}: absent is allowed`)
  }
})

// ---------------------------------------------------------------- what each screen says
const NOW = new Date('2026-10-18T20:20:00') // the artboards' moment
const fx = buildFixture(PREVIEW_DID, NOW)
const snap = fx.snapshot
const device = JSON.parse(fx.storage[CHECKIN_DEVICE_KEYS.settings(PREVIEW_DID)] || '{}')
const deviceFor = (id) => device[id] || null
const byName = (n) => snap.trackers.find((t) => t.value?.name === n)
const rowsOf = (t) => snap.entriesByTracker[t.uri] || []

group('check-ins: the list, a setup and the trackers’ page', () => {
  const times = (...list) => S.scheduleWords({ schedule: { kind: 'times', count: list.length } }, { times: list })
  eq(both(() => times('07:00', '20:30')), ['Every day at 7:00 AM and 8:30 PM', 'Every day at 07:00 and 20:30'], 'set times')
  const random = { schedule: { kind: 'random', count: 3 } }
  eq(both(() => S.scheduleWords(random, { window: { from: '10:00', to: '20:00' } })), ['3 times between 10:00 AM and 8:00 PM', '3 times between 10:00 and 20:00'], 'a random window')
  eq(both(() => S.scheduleWords(random, { window: { from: '13:00', to: '18:00' } }))[0], '3 times between 1:00 and 6:00 PM', 'one in the afternoon')
  eq(both(() => checkinWhen({ schedule: { kind: 'times', count: 2 } }, { times: ['07:00', '20:30'] })), ['7:00 AM · 8:30 PM', '07:00 · 20:30'], 'beside a check-in in a tracker’s settings')
  eq(both(() => S.untilWords(new Date(2026, 9, 20, 14, 0), NOW, 'en-GB')).map((w) => w.split(', ').pop()), ['2:00 PM', '14:00'], 'a pause that ends in the day')
  const groups = both(() => checkinGroups({ trackers: snap.trackers, checkins: snap.checkins, records: snap.checkinRecords, entriesByTracker: snap.entriesByTracker, now: NOW, device: deviceFor }).map((g) => g.meta).filter((m) => /\d:\d\d/.test(m)))
  eq(groups, [['8:30 PM · 6 to go', 'Done 7:12 AM · 2'], ['20:30 · 6 to go', 'Done 07:12 · 2']], 'Trackers by check-in')
})

group('Home', () => {
  const state = { config: snap.checkins, deviceFor, records: snap.checkinRecords, trackers: snap.trackers, entriesByTracker: snap.entriesByTracker }
  const hero = (now) => H.homeCheckins({ ...state, now }).hero
  eq(both(() => hero(NOW).lineDesktop), ['About 2 minutes. It asks at 8:30 PM, or start now.', 'About 2 minutes. It asks at 20:30, or start now.'], 'the evening’s')
  const day = both(() => H.soFarToday({ trackers: snap.trackers, entriesByTracker: snap.entriesByTracker, config: snap.checkins, now: NOW, partsState: 'ready' }).map((r) => JSON.stringify(r)).join(' '))
  ok(plain(day[0]).includes('7:12 AM') && !/\b(07|1[3-9]|2[0-3]):\d\d/.test(day[0]) && day[1].includes('07:12') && !/[AP]M/.test(day[1]), 'so far today')
  eq(both(() => [1, 2, 3].map((k) => Object.values(H.randomStretch({ from: '10:00', to: '20:00' }, 3, k)).join(' to '))), [['10:00 AM to 1:20 PM', '1:20 to 4:40 PM', '4:40 to 8:00 PM'], ['10:00 to 13:20', '13:20 to 16:40', '16:40 to 20:00']], 'a random moment’s stretch')
})

group('Notifications and Friends', () => {
  const n = { type: 'like', indexed_at: new Date(2026, 9, 18, 16, 47).toISOString() }
  eq(both(() => notificationMeta(n, true)), ['New · 4:47 PM', 'New · 16:47'], 'a row, as it came up')
  eq(both(() => notificationMeta({ type: 'like' }, true)), ['New', 'New'], 'one with no time says none')
  const ms = new Date(2026, 9, 17, 20, 12).getTime()
  eq(both(() => whenWords(ms, NOW)), ['Yesterday 8:12 PM', 'Yesterday 20:12'], 'a card')
  const sat = (id, h, m) => ({ id, uri: `at://x/app.ethogram.entry/${id}`, trackerUri: 'at://x/app.ethogram.time/r', substrate: 'time', name: 'Reading', value: 1500, date: '2026-10-18', createdAt: new Date(2026, 9, 18, h, m).toISOString() })
  const two = { items: [sat('a', 14, 1), sat('b', 14, 26)] }
  eq(both(() => cardWords(two, NOW).notes.map((n) => n.text)), [['2:01 PM · 25m', '2:26 PM · 25m'], ['14:01 · 25m', '14:26 · 25m']], 'a card’s lines, one for each log (D-59)')
  eq(both(() => cardLog(two, cardWords(two, NOW).chips[0].id, NOW).lines.map((l) => l.head)), [['2:01 PM · 25m', '2:26 PM · 25m'], ['14:01 · 25m', '14:26 · 25m']], 'and the sheet a press on it opens (D-62)')
})

group('a tracker’s page: sessions, entries and the clock', () => {
  const at = (h, m, d = 18) => new Date(2026, 9, d, h, m).toISOString()
  const session = (from, to, value) => ({ rkey: 'a', uri: 'at://x/app.ethogram.entry/a', value: { date: '2026-10-18', startedAt: from, endedAt: to, createdAt: to, value, choice: 'Fiction' } })
  const time = { uri: 'at://x/app.ethogram.time/r', substrate: 'time', value: { name: 'Reading' } }
  const one = session(at(17, 30), at(18, 7), 2220)
  eq(both(() => historyItems(time, [one], { now: NOW })[0].reading), ['37m · Fiction · 5:30 to 6:07 PM', '37m · Fiction · 17:30 to 18:07'], 'History’s row')
  eq(both(() => todaySessions([one], NOW)[0].title), ['5:30 to 6:07 PM', '17:30 to 18:07'], 'today’s')
  eq(both(() => todaySessions([one], NOW)[0].label), ['the 5:30 PM session', 'the 17:30 session'], 'the name of its menu')
  eq(both(() => clockModel({ trackerUri: time.uri, startedAt: at(19, 14) }, [time], { trackerUri: time.uri, nowMs: NOW.getTime() }).since), ['7:14 PM', '19:14'], 'the running clock')
  const twice = { trackerUri: time.uri, startedAt: at(19, 5), sessions: [{ rkey: 'a', endedAt: at(19, 40), seconds: 2100 }, { rkey: 'b', endedAt: at(20, 11), seconds: 3960 }] }
  eq(both(() => [conflictChoice(twice).startText, ...conflictChoice(twice).options.map((o) => o.title)]), [['7:05 PM', 'Stopped at 7:40 PM', 'Stopped at 8:11 PM'], ['19:05', 'Stopped at 19:40', 'Stopped at 20:11']], 'a double stop')
  eq(both(() => journalItem({ rkey: 'n', value: { date: '2026-10-18', createdAt: at(20, 43), value: 1, note: 'x' } }, { day: 'today' }).time), ['8:43 PM', '20:43'], 'a journal entry')
  const strength = byName('Strength')
  ok(historyItems(strength, rowsOf(strength), { now: NOW }).every((r) => /^\d{1,2}:\d\d\u00a0[AP]M$/.test(r.time)), 'a form’s rows')
})

group('Delete account’s wait', () => {
  eq(both(() => waitWords(new Date(2026, 9, 18, 21, 40).getTime(), NOW.getTime())), ['at about 9:40 PM', 'at about 21:40'], 'when it goes on')
})

group('a file is the same whoever reads it', () => {
  const strength = byName('Strength')
  const [a, b] = both(() => trackerCsv(strength, rowsOf(strength)))
  ok(a === b && /,20:42:00,/.test(a) && !/\b[AP]M\b/.test(a), 'a CSV’s times stay 24-hour')
})

// ---------------------------------------------------------------- nothing builds its own
// A time written any other way would miss the setting. Comments are left out;
// what is stored or typed (an <input type="time">'s value, a schedule's 'HH:MM')
// is not words and is made where it is named here.
group('every time on a screen comes from utils/timeOfDay.js', () => {
  const OWN = [
    [/toLocaleTimeString/, 'toLocaleTimeString'],
    [/\btimeStyle\b/, 'timeStyle'],
    [/\bhour:\s*['"](numeric|2-digit)/, 'an Intl hour'],
    [/\bhour12\b|\bhourCycle\b/, 'hour12'],
    [/toTimeString/, 'toTimeString'],
    [/getHours\(\)[^\n]{0,40}\}:\$\{/, 'hours and minutes put together'],
  ]
  const MAY = { 'utils/exportData.js': ['toTimeString'] } // a CSV's, above
  const code = (s) => s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/(^|[^:'"`\\])\/\/[^\n]*/g, '$1')
  const builds = (s) => OWN.filter(([re]) => re.test(code(s))).map(([, name]) => name)
  eq(builds('const a = `${p(d.getHours())}:${p(d.getMinutes())}`'), ['hours and minutes put together'], 'one that builds its own is seen')
  eq(builds("d.toLocaleTimeString(undefined, { hour: 'numeric' }) // x"), ['toLocaleTimeString', 'an Intl hour'], 'by the browser too')
  const src = new URL('../src/', import.meta.url)
  const files = readdirSync(src, { recursive: true }).filter((f) => /\.jsx?$/.test(f) && f !== 'utils/timeOfDay.js')
  ok(files.length > 300, `${files.length} files read`)
  for (const f of files) {
    const found = builds(readFileSync(new URL(f, src), 'utf8')).filter((n) => !MAY[f]?.includes(n))
    ok(!found.length, `src/${f} writes a time itself (${found.join(', ')}): use utils/timeOfDay.js#clockTime`)
  }
})

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
