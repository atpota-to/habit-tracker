#!/usr/bin/env node
// Asserts src/utils/homeModel.js (Home's model, plan P3.1 to P3.3) against the
// preview fixture (scripts/preview/fixture.mjs) at the artboards' moments:
// D1 and DD1 (Sunday 20:20), D1b (Monday 07:30 after a finished evening with
// Garden log put off), and the states the artboards don't draw (nothing due,
// a random moment waiting, a weekly count, no check-ins at all, done for the
// day), and a measured Run and Weight in each viewer's units (P8.1, D-24,
// D-25), and trackers with none to log day by day (spec §10.57: which
// accounts it is, who is listed and in what order, the card's words). A
// workout (P8.5, D-28) on Home and on the Trackers row and tile
// (boardTiles.js, over trackerPage.js#workoutWeek): "27.5 km this week",
// its goal's and its streak's words, its day's distance, "Done, 2 runs" in
// the ledger. Pure Node, no browser: `node scripts/check-home.mjs`.
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { readFileSync, readdirSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { buildFixture, PREVIEW_DID, CHECKIN_DEVICE_KEYS } from './preview/fixture.mjs'
import * as H from '../src/utils/homeModel.js'
import * as G from '../src/utils/trackerGlyph.js'
import { boardFormat, rankRows } from '../src/utils/groups.js'
import * as K from '../src/utils/kept.js'
import * as R from '../src/utils/readings.js'
import * as U from '../src/utils/units.js'
import { dayKey, weekWindow } from '../src/utils/dates.js'
import * as BT from '../src/utils/boardTiles.js'
import * as W from '../src/utils/workout.js'
import { figureSpec } from '../src/utils/trackerPage.js'
import { setTimeFormatViewer } from '../src/utils/timeOfDay.js'

// The times below are written as the artboards write them (20:30); how each reads
// by default, 8:30 PM, is check-time-format's (D-64).
setTimeFormatViewer('24h')

let passed = 0
let failed = 0
function check(name, fn) {
  try {
    fn()
    passed++
  } catch (e) {
    failed++
    console.error(`FAIL ${name}\n  ${e.message.split('\n').join('\n  ')}`)
  }
}
const eq = (a, b, msg) => assert.deepEqual(a, b, msg)
const ok = (v, msg) => assert.ok(v, msg)

// The store slices Home reads, from a fixture built at `built` and read at `now`.
function stateOf(variant, built, now) {
  const f = buildFixture(PREVIEW_DID, new Date(built), { variant })
  const s = f.snapshot
  const dev = JSON.parse(f.storage[CHECKIN_DEVICE_KEYS.settings(PREVIEW_DID)] || '{}')
  const later = JSON.parse(f.storage[CHECKIN_DEVICE_KEYS.later(PREVIEW_DID)] || '{}')
  return {
    config: s.checkins,
    deviceFor: (id) => dev[id] || null,
    records: s.checkinRecords,
    trackers: s.trackers,
    entriesByTracker: s.entriesByTracker,
    laterFor: (id, d) => later[`${id}|${d}`] || [],
    letGo: new Set(),
    now: new Date(now),
    follows: s.follows,
    participations: s.participations,
    challenges: s.challenges,
  }
}
function modelOf(st) {
  const checkins = H.homeCheckins(st)
  const order = [checkins.hero, checkins.upcoming, ...checkins.others].filter(Boolean).map((d) => d.id)
  return {
    checkins,
    soFar: H.soFarToday({ ...st, pending: checkins.pending }),
    newWeek: H.newWeekReadings(st),
    today: H.todayTrackers(st),
    ledger: H.weekLedger({ ...st, order, pending: checkins.pending, pendingWord: checkins.pendingWord }),
  }
}
const names = (list) => list.map((x) => x.name ?? x.value?.name)
const rowOf = (L, name) => L.groups.flatMap((g) => g.rows).find((r) => r.name === name)

/* ---- words ---- */

check('greeting by local time', () => {
  eq(H.greetingFor(new Date('2026-10-18T07:30')), 'Good morning')
  eq(H.greetingFor(new Date('2026-10-18T11:59')), 'Good morning')
  eq(H.greetingFor(new Date('2026-10-18T12:00')), 'Good afternoon')
  eq(H.greetingFor(new Date('2026-10-18T17:59')), 'Good afternoon')
  eq(H.greetingFor(new Date('2026-10-18T18:00')), 'Good evening')
  eq(H.greetingFor(new Date('2026-10-18T23:30')), 'Good evening')
  eq(H.partOfDay(new Date('2026-10-18T00:10')), 'morning')
})

check('date line follows the locale (en-GB draws the artboards)', () => {
  eq(H.dateLine(new Date('2026-10-18T20:20'), 'en-GB'), 'Sunday 18 October')
  eq(H.dateLine(new Date('invalid')), '')
})

check('time words', () => {
  eq(H.timeWords(0), 'Under a minute')
  eq(H.timeWords(40), 'Under a minute')
  eq(H.timeWords(60), 'About a minute')
  eq(H.timeWords(80), 'About a minute')
  eq(H.timeWords(120), 'About 2 minutes')
  eq(H.timeWords(200), 'About 3 minutes')
})

check('streak words', () => {
  eq(H.streakText({ length: 23, unit: 'day' }), '23-day streak')
  eq(H.streakText({ length: 6, unit: 'week' }), '6-week streak')
  eq(H.streakText({ length: 0, unit: 'day' }), '')
  eq(H.streakText(null), '')
})

check('list words and ordinals', () => {
  eq(H.listWords(['Water']), 'Water')
  eq(H.listWords(['Water', 'Run']), 'Water and Run')
  eq(H.listWords(['Water', 'Run', 'Mood']), 'Water, Run and Mood')
  eq(H.listWords([]), '')
  eq([1, 2, 3, 4, 11, 12, 13, 21, 22].map(H.ordinal), ['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd'])
})

check('random stretch: the window cut in equal parts', () => {
  eq(H.randomStretch({ from: '10:00', to: '20:00' }, 3, 1), { from: '10:00', to: '13:20' })
  eq(H.randomStretch({ from: '10:00', to: '20:00' }, 3, 3), { from: '16:40', to: '20:00' })
  eq(H.randomStretch(null, 2, 2), { from: '15:00', to: '20:00' })
  eq(H.randomStretch({ from: '22:00', to: '02:00' }, 2, 2), { from: '00:00', to: '02:00' })
})

check('glyphs: emoji, then name, then kind', () => {
  const t = (value, substrate = 'number') => ({ uri: 'at://x/y/z', substrate, value })
  eq(G.glyphNameFor(t({ name: 'Run', icon: '🏃' })), 'run')
  eq(G.glyphNameFor(t({ name: 'Lift', icon: '🏋️' })), 'strength')
  eq(G.glyphNameFor(t({ name: 'Weight', icon: '⚖️' })), 'weight')
  eq(G.glyphNameFor(t({ name: 'Evening jog' })), 'run')
  eq(G.glyphNameFor(t({ name: 'Pages', inputMethod: 'counter' })), 'count')
  eq(G.glyphNameFor(t({ name: 'Did it', inputMethod: 'toggle' })), 'yesNo')
  eq(G.glyphNameFor(t({ name: 'Thing' }, 'time')), 'time')
  eq(G.glyphNameFor(t({ name: 'Thing' }, 'list')), 'notes')
  eq(G.glyphNameFor(t({ name: 'Thing' }, 'dataset')), 'form')
  eq(G.glyphNameFor(t({ name: 'Thing' }, 'project')), 'project')
  eq(G.glyphNameFor(t({ name: 'Thing' })), 'amount')
})

check('visibility sentence from the rows', () => {
  const r = (name, offProfile) => ({ name, offProfile })
  eq(H.visibilitySentence([r('Mood', true), r('Run', false)]), 'Mood is off your profile. The rest is public.')
  eq(H.visibilitySentence([r('Mood', true), r('Sleep', true), r('Run', false)]), 'Mood and Sleep are off your profile. The rest is public.')
  eq(H.visibilitySentence([r('Run', false)]), 'All of these are public.')
  eq(H.visibilitySentence([r('Mood', true)]), 'Mood is off your profile.')
  eq(H.visibilitySentence([r('Mood', true), r('Sleep', true)]), 'All of these are off your profile.')
  eq(H.visibilitySentence([]), '')
})

check('space sentence', () => {
  eq(H.spaceSentence(['Resting pulse']), 'Resting pulse is in a private space.')
  eq(H.spaceSentence(['Resting pulse', 'Crew km']), 'Resting pulse and Crew km are in private spaces.')
  eq(H.spaceSentence(['a', 'b', 'c', 'd']), '4 of these are in private spaces.')
  eq(H.spaceSentence([]), '')
})

check('rank line names ranks, not people', () => {
  // The rail's words are the challenge page's (utils/groups.js#gapWords) over
  // a ranked board, with a full stop: the board's own order and ties decide.
  const line = (v, rows) => H.rankLine(rankRows(rows, v), v)
  const km = { substrate: 'number', template: { unit: 'km', scale: 1 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 1000 } }
  eq(line(km, [{ current: 52 }, { you: true, current: 47.6 }, { current: 58.3 }]), '4.4 km to 2nd.')
  eq(line(km, [{ current: 52 }, { you: true, current: 60 }]), '8.0 km ahead of 2nd.')
  eq(line(km, [{ you: true, current: 5 }]), '', 'alone on the board')
  eq(line(km, [{ current: 5 }]), '', 'not on the board')
  // Two tied above you share 1st: the gap is to 1st, never a 2nd nobody holds.
  eq(line(km, [{ current: 10 }, { current: 10 }, { you: true, current: 7 }]), '3.0 km to 1st.')
  // Sharing 1st with the only other person: level with 1st, not a 2nd.
  eq(line(km, [{ you: true, current: 10 }, { current: 10 }]), 'Level with 1st.')
  eq(line(km, [{ you: true, current: 10 }, { current: 10 }, { current: 4 }]), '6.0 km ahead of 3rd.')
  // A board counted in days: the figure is days, never the template's unit.
  const run = { substrate: 'number', template: { unit: 'km', scale: 1 }, goal: { type: 'streak' } }
  eq(line(run, [{ current: 7 }, { you: true, current: 5 }]), '2 days to 1st.')
  eq(line(run, [{ current: 6 }, { you: true, current: 5 }]), '1 day to 1st.')
  eq(line({ ...run, winBy: 'periods', goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } }, [{ current: 4 }, { you: true, current: 2 }]), '2 weeks to 1st.')
  // A limit with a target: the least ranks first, so more is behind, not level.
  const coffee = { substrate: 'number', template: { unit: 'coffees' }, goal: { type: 'limit', targetValue: 2, cadence: { frequency: 'daily' } } }
  eq(line(coffee, [{ you: true, current: 5 }, { current: 3 }]), '2 coffees to 1st.')
  eq(line(coffee, [{ you: true, current: 3 }, { current: 5 }]), '2 coffees ahead of 2nd.')
  // A reach that decreases ranks the least first too.
  const weight = { substrate: 'number', template: { unit: 'kg', scale: 1 }, goal: { type: 'reach', direction: 'decrease', targetValue: 700 } }
  eq(line(weight, [{ current: 80.2 }, { you: true, current: 78.5 }]), '1.7 kg ahead of 2nd.')
  eq(line(weight, [{ you: true, current: 81 }, { current: 78.5 }]), '2.5 kg to 1st.')
  // Time: a duration, no unit after it.
  const time = { substrate: 'time', goal: { type: 'reach', aggregation: 'sum', targetValue: 36000 } }
  eq(line(time, [{ current: 5400 }, { you: true, current: 3000 }], 'h'), '40m to 1st.')
})

// An automatic figure is stamped with its day's noon in UTC (trackerStore.js):
// no time anything was logged, so none is printed.
check('a figure stamped with only its day has no clock', () => {
  const now = new Date('2026-06-18T09:00')
  const day = '2026-06-18'
  const noon = `${day}T12:00:00.000Z`
  const songs = { uri: 'at://me/n/songs', substrate: 'number', value: { name: 'Songs', inputMethod: 'value', unit: 'songs' } }
  const says = (value) => H.soFarToday({ trackers: [songs], entriesByTracker: { [songs.uri]: [{ rkey: 'a', value: { date: day, value: 3, ...value } }] }, now })[0]?.value
  eq(says({ createdAt: noon, auto: true }), '3 songs')
  eq(says({ createdAt: noon }), '3 songs', 'changed by hand since, its stamp kept')
  eq(says({ createdAt: noon, updatedAt: new Date('2026-06-18T08:15').toISOString() }), '3 songs · 08:15', 'a time of its own')
  const clock = (iso) => new Date(iso).toTimeString().slice(0, 5)
  eq(says({ createdAt: '2026-06-17T12:00:00.000Z' }), `3 songs · ${clock(noon)}`, 'another day’s noon is a time')
  const run = { uri: 'at://me/d/run', substrate: 'dataset', value: { name: 'Run', inputMethod: 'form', fields: [] } }
  eq(
    H.soFarToday({ trackers: [run], entriesByTracker: { [run.uri]: [{ rkey: 'b', value: { date: day, createdAt: noon, startedAt: noon, auto: true } }] }, now })[0].value,
    `Done · ${clock(noon)}`,
    'a run that started at noon has its time',
  )
  // A friend's, as the AppView writes its stamps.
  const it = (name, createdAt, extra = {}) => ({ actorDid: 'mira', actorName: 'Mira', name, trackerUri: name, date: day, createdAt, substrate: 'number', inputMethod: 'counter', value: 3, ...extra })
  const time = (...items) => H.friendsToday(items, new Date('2026-06-18T18:00'), 'me')[0].time
  eq(time(it('Songs', `${day}T12:00:00+00:00`)), '')
  eq(time(it('Songs', noon), it('Water', new Date('2026-06-18T07:05').toISOString())), '07:05', 'the latest that has a time')
  // When the index last heard of a count is when it was made, as the feed's cards say.
  const heard = (at, who = 'mira') => ({ ...it('Songs', `${day}T12:00:00+00:00`), actorDid: who, indexedAt: new Date(at).toISOString() })
  eq(time(heard('2026-06-18T16:57')), '16:57')
  eq(time(it('Water', new Date('2026-06-18T07:05').toISOString()), heard('2026-06-18T16:57')), '16:57')
  const sam = { ...it('Water', new Date('2026-06-18T15:00').toISOString()), actorDid: 'sam' }
  eq(H.friendsToday([sam, heard('2026-06-18T16:57'), heard('2026-06-18T13:29', 'jo'), { ...it('Songs', noon), actorDid: 'ann' }], new Date('2026-06-18T18:00'), 'me').map((p) => p.did), ['mira', 'sam', 'jo', 'ann'], 'in the order they came in')
  eq(H.friendsToday([{ ...heard('2026-06-18T08:02'), date: '2026-06-17', createdAt: '2026-06-17T12:00:00+00:00' }], new Date('2026-06-18T18:00'), 'me'), [], 'yesterday counted to its end this morning is yesterday’s')
  // One of what a source counts is singular, as its card says it.
  const posts = (value) => ({ ...heard('2026-06-18T16:57'), name: 'Posts', inputMethod: 'value', unit: 'posts', value, trackerRecord: { unit: 'posts', connection: { collection: 'app.bsky.feed.post' } } })
  eq([1, 2].map((n) => H.friendsToday([posts(n)], new Date('2026-06-18T18:00'), 'me')[0].what), ['Posts 1 post', 'Posts 2 posts'])
  // Started then, on the day it was for whoever reads it.
  const read = new Date(Date.parse(noon) + 60000)
  eq(H.friendsToday([it('Run', noon, { startedAt: noon })], read, 'me')[0].time, clock(noon))
})

check('friends today: today only, each tracker once, latest first, never you', () => {
  const now = new Date('2026-10-18T20:20')
  const it = (actorDid, name, createdAt, extra = {}) => ({ actorDid, actorName: actorDid.toUpperCase(), name, createdAt: new Date(createdAt).toISOString(), substrate: 'number', inputMethod: 'toggle', ...extra })
  const items = [
    it('mira', 'Run', '2026-10-18T19:50', { inputMethod: 'value', value: 84, scale: 1, unit: 'km', trackerUri: 'r' }),
    it('mira', 'Water', '2026-10-18T20:12', { inputMethod: 'counter', value: 8, trackerUri: 'w' }),
    it('mira', 'Water', '2026-10-18T20:05', { inputMethod: 'counter', value: 7, trackerUri: 'w' }),
    it('sam', 'Reading', '2026-10-18T19:15', { substrate: 'time', value: 4200, trackerUri: 'b' }),
    it('jonas', 'Run', '2026-10-17T07:40', { inputMethod: 'value', value: 120, scale: 1, unit: 'km' }),
    it('me', 'Run', '2026-10-18T19:00'),
  ]
  const out = H.friendsToday(items, now, 'me')
  eq(out.map((p) => p.did), ['mira', 'sam'])
  eq(out[0].what, 'Run 8.4 km, Water')
  eq(out[0].time, '20:12')
  eq(out[1].what, 'Reading 1h 10m')
  eq(H.friendsCountText(3), '3 people checked in today')
  eq(H.friendsCountText(1), '1 person checked in today')
  // Under the count, who they are: as many as the strip has faces, and how many more.
  const named = (...names) => H.friendsNames(names.map((name) => ({ name })))
  eq(named('Mira Okafor'), 'Mira Okafor')
  eq(named('Mira Okafor', '@jonas.example', 'Sam Lee'), 'Mira Okafor, @jonas.example and Sam Lee')
  eq(named('Mira', 'Jonas', 'Sam', 'Ana', 'Priya'), 'Mira, Jonas, Sam and 2 more')
  eq(H.friendsNames(null), '')
  // And the picture each was read with.
  eq(H.friendsToday([it('mira', 'Run', '2026-10-18T19:50', { actorAvatar: 'https://cdn/mira' }), it('sam', 'Run', '2026-10-18T19:15')], now, 'me').map((p) => p.avatar), ['https://cdn/mira', ''])
})

// A face drawn from a name alone is initials for good, even where the picture
// was read: that was the strip's, a reply's and the standings' fault until
// 2027-01-02. The landing's people are made up and have none.
check('every face that has a name is handed its picture', () => {
  const src = fileURLToPath(new URL('../src/', import.meta.url))
  const files = readdirSync(src, { recursive: true }).filter((f) => f.endsWith('.jsx') && !/^ui.gallery|^screens.landing/.test(f))
  let faces = 0
  for (const f of files) {
    const text = readFileSync(src + f, 'utf8').replace(/^\s*(\/\/|\*).*$/gm, '')
    for (const [tag, one] of text.matchAll(/<Avatar(Stack)?\s[^]*?\/>/g)) {
      if (!/\bnames?=/.test(tag)) continue
      faces++
      ok((one ? /\bsrcs=/ : /\bsrc=/).test(tag), `${f}: ${tag}`)
    }
  }
  ok(faces > 30, `found ${faces}`)
  for (const f of ['screens/friends/FeedThread.jsx', 'screens/challenge/Notes.jsx']) ok(/avatarSrc:/.test(readFileSync(src + f, 'utf8')), `${f} gives its rows theirs`)
})

check('friends: quiet words never claim a quiet day the AppView can’t see', () => {
  const base = { configured: true, following: 3, loading: false, people: [] }
  eq(H.friendsQuiet({ ...base, configured: false }), 'Friends’ check-ins are coming online.')
  eq(H.friendsQuiet({ ...base, following: 0 }), 'Follow people to see their check-ins here.')
  eq(H.friendsQuiet({ ...base, online: false }), 'Friends’ check-ins load when you’re online.')
  eq(H.friendsQuiet({ ...base, loading: true }), null)
  eq(H.friendsQuiet(base), 'Friends’ check-ins are coming online.', 'configured but dark reads the same as empty')
  eq(H.friendsQuiet({ ...base, live: true }), 'No one you follow has checked in today.')
  eq(H.friendsQuiet({ ...base, people: [{ did: 'x' }] }), '')
  eq(H.friendsQuiet({ ...base, online: false, people: [{ did: 'x' }] }), '', 'offline, people already read stay')
  // A read that didn't come back says so, not "coming online"; offline first.
  eq(H.friendsQuiet({ ...base, failed: true }), H.FRIENDS_FAILED)
  eq(H.friendsQuiet({ ...base, failed: true, live: true }), 'Friends’ check-ins didn’t load just now.')
  eq(H.friendsQuiet({ ...base, failed: true, online: false }), 'Friends’ check-ins load when you’re online.')
  eq(H.friendsQuiet({ ...base, failed: true, people: [{ did: 'x' }] }), '', 'a failed refresh keeps what it had')
  // Offline keeps what it had too, and so does a read running again.
  eq(H.friendsQuiet({ ...base, online: false, people: [{ did: 'x' }] }), '', 'offline keeps the people already read')
  eq(H.friendsQuiet({ ...base, loading: true, people: [{ did: 'x' }] }), '', 'a read running again keeps them')
})
check('a quiet day read a moment ago is said again while it is read again, and never over midnight', () => {
  const at = (h, m) => +new Date(2026, 9, 18, h, m)
  eq([at(20, 19), at(20, 16), at(20, 14), null].map((t) => H.quietStands(t, new Date(2026, 9, 18, 20, 20))), [true, true, false, false])
  eq(H.quietStands(at(23, 59), new Date(2026, 9, 19, 0, 1)), false)
  eq(H.quietStands(at(20, 20) + 40_000, new Date(2026, 9, 18, 20, 20)), true, 'the minute Home goes by is behind the clock')
})

check('pick challenge: active, ending soonest, joined first', () => {
  const now = new Date('2026-10-18T20:20')
  const c = (uri, start, end) => ({ uri, value: { startDate: start, endDate: end } })
  const p = (uri, createdAt) => ({ rkey: uri, value: { challenge: uri, createdAt } })
  const byUri = { a: c('a', '2026-10-01', '2026-10-31'), b: c('b', '2026-10-01', '2026-10-25'), d: c('d', '2026-09-01', '2026-09-30') }
  const life = (v) => (new Date(v.endDate) < now ? 'ended' : 'active')
  eq(H.pickChallenge([p('a', '1'), p('b', '2'), p('d', '0')], (u) => byUri[u], life).challenge.uri, 'b')
  eq(H.pickChallenge([p('d', '0')], (u) => byUri[u], life), null)
  eq(H.pickChallenge([], (u) => byUri[u], life), null)
})

/* ---- D1 / DD1: Sunday 20:20, the evening asks at 20:30 ---- */

const D1 = modelOf(stateOf('artboard', '2026-10-18T20:20', '2026-10-18T20:20'))

check('D1 hero: the evening, 6 to go, its queue in order', () => {
  const h = D1.checkins.hero
  assert.ok(h, 'a hero')
  eq(h.name, 'Evening check-in')
  eq(h.state, 'due')
  eq(h.remaining, 6)
  eq(h.line, 'About 2 minutes')
  eq(h.lineDesktop, 'About 2 minutes. It asks at 20:30, or start now.')
  eq(h.streak, '23-day streak')
  eq(names(h.queue), ['Water', 'Stretch', 'Mood', 'Run', 'Strength', 'Garden log'])
  eq(h.queue.map((q) => q.color), ['slate', 'moss', 'plum', 'brick', 'kraft', 'mustard'])
  eq(h.startable, true)
  eq(D1.checkins.others, [])
  eq(D1.checkins.catchUps, [])
  eq(D1.checkins.lastNight, null)
  eq(D1.checkins.pendingWord, 'tonight')
})

check('D1 so far today: the morning, then the rest, without what tonight still asks', () => {
  eq(
    D1.soFar.map((x) => `${x.name}: ${x.value}`),
    ['Meditate: Done · 07:12', 'Weight: 71.4 kg · 07:05', 'Reading: 1h 06m'],
  )
  // Each row leads with its tracker's emoji (D-37): Reading's own, the other two the one their name stands in as.
  eq(D1.soFar.map((x) => x.emoji), ['🧘', '⚖️', '📖'])
  eq(D1.newWeek, [], 'not a Monday')
})

check('DD1 ledger: groups soonest first, the week, the footnote', () => {
  const L = D1.ledger
  eq(L.days.map((d) => d.short), ['Mon 12', 'Tue 13', 'Wed 14', 'Thu 15', 'Fri 16', 'Sat 17', 'Today'])
  eq(L.groups.map((g) => g.title), ['Evening check-in', 'Morning check-in', 'Not in a check-in'])
  eq(L.groups.map((g) => names(g.rows)), [['Water', 'Stretch', 'Mood', 'Run', 'Strength', 'Garden log'], ['Meditate', 'Weight'], ['Reading']])
  eq(L.footnote, 'Mood is off your profile. The rest is public. Dashed days are still to come tonight.')
  eq(L.footnoteKind, 'off-profile')
  eq(rowOf(L, 'Mood').offProfile, true)
  eq(rowOf(L, 'Run').offProfile, false)
})

check('DD1 ledger: This week figures as DD1 prints them', () => {
  const L = D1.ledger
  const sum = (n) => rowOf(L, n).summary
  eq(sum('Water'), '4 days at 8')
  eq(sum('Stretch'), '5-day streak')
  eq(sum('Mood'), 'Average 3.3')
  eq(sum('Run'), '14.1 of 20 km')
  eq(sum('Strength'), '2 of 3')
  eq(sum('Garden log'), '2 notes')
  eq(sum('Meditate'), '13-day streak')
  eq(sum('Weight'), '−0.4 kg')
  eq(sum('Reading'), '4h 31m')
})

check('DD1 ledger: cells (values, checks, notes, dashed tonight)', () => {
  const L = D1.ledger
  const kinds = (n) => rowOf(L, n).cells.map((c) => (c.text ? `${c.kind}:${c.text}` : c.kind))
  eq(kinds('Water'), ['value:8', 'value:7', 'value:8', 'value:6', 'value:8', 'value:8', 'partial:5'])
  eq(kinds('Stretch'), ['nothing', 'done', 'done', 'done', 'done', 'done', 'pending'])
  eq(kinds('Run'), ['nothing', 'nothing', 'nothing', 'value:8.0', 'nothing', 'value:6.1', 'pending'])
  eq(kinds('Garden log'), ['nothing', 'note', 'nothing', 'note', 'nothing', 'nothing', 'pending'])
  eq(kinds('Meditate'), ['done', 'done', 'done', 'done', 'done', 'done', 'done'])
  eq(kinds('Weight').at(-1), 'value:71.4')
  eq(kinds('Reading'), ['value:40m', 'nothing', 'value:55m', 'value:30m', 'nothing', 'value:1h 20m', 'value:1h 06m'])
  eq(rowOf(L, 'Stretch').cells[0].sr, 'Not done', 'a recorded miss is an empty outline that says so')
  eq(rowOf(L, 'Stretch').cells.at(-1).sr, 'Still to come tonight')
  eq(L.words.pending, 'Still to come tonight')
})

/* ---- D1b: Monday 07:30, last night's evening finished with Garden log for Later ---- */

const D1b = modelOf(stateOf('evening:done', '2026-10-18T21:14', '2026-10-19T07:30'))

check('D1b: one left from last night, the morning hero', () => {
  const c = D1b.checkins
  eq(c.catchUps.length, 1)
  const cu = c.catchUps[0]
  eq(cu.title, 'One left from last night')
  eq(cu.text, 'Garden log is open until noon, and will be dated Sunday.')
  eq(cu.color, 'mustard')
  eq(cu.reason, 'later')
  eq(cu.id, 'evening')
  eq(cu.date, '2026-10-18')
  assert.ok(cu.rkey, 'names the occurrence to resume')
  eq(c.hero.name, 'Morning check-in')
  eq(c.hero.remaining, 2)
  eq(c.hero.line, 'Under a minute')
  eq(c.hero.streak, '24-day streak')
  eq(names(c.hero.queue), ['Meditate', 'Weight'])
  eq(c.others, [], 'the evening, asking at 20:30, is not a row in the morning')
  eq(c.pendingWord, 'today')
})

check('D1b: a new week and last night', () => {
  eq(D1b.newWeek.map((x) => `${x.name}: ${x.value}`), ['Run: 0 of 20 km · last week 20.0', 'Strength: 0 of 3 · last week 3'])
  eq(D1b.checkins.lastNight.title, 'Last night')
  eq(D1b.checkins.lastNight.subtitle, 'Evening check-in · 5 answered · 21:14')
  eq(D1b.soFar, [])
})

check('D1b ledger: Monday is today, the rest of the week ahead and blank', () => {
  const L = D1b.ledger
  eq(L.days[0].short, 'Today')
  eq(rowOf(L, 'Run').cells.slice(1).map((c) => c.kind), ['future', 'future', 'future', 'future', 'future', 'future'])
  eq(rowOf(L, 'Meditate').cells[0].kind, 'pending')
  eq(L.groups[0].title, 'Morning check-in')
})

check('D1b ledger: today with nothing yet and nothing to ask is blank, zeros read as the phone', () => {
  const L = D1b.ledger
  const reading = rowOf(L, 'Reading').cells[0]
  eq(reading.kind, 'future', 'not the missed outline')
  eq(reading.sr, 'Nothing yet')
  eq(rowOf(L, 'Run').summary, '0 of 20 km')
  eq(rowOf(L, 'Water').summary, '0 days at 8')
})

check('the streak link names the last finished occurrence', () => {
  const st = stateOf('artboard', '2026-10-18T20:20', '2026-10-18T20:20')
  const h = H.homeCheckins(st).hero
  eq(h.streakRkey, H.lastFinishedRkey(st.records, 'evening'))
  assert.match(h.streakRkey, /2026-10-17/, "Saturday's evening, the last one finished")
  eq(H.lastFinishedRkey([], 'evening'), null)
})

check('D1b after noon: the leftover and last night are gone', () => {
  const m = modelOf(stateOf('evening:done', '2026-10-18T21:14', '2026-10-19T12:30'))
  eq(m.checkins.catchUps, [])
  eq(m.checkins.lastNight, null)
})

check('D1b, let go: a let-go key hides an unfinished catch-up', () => {
  // Sunday's evening never started: at 09:00 Monday it is six left from last night.
  const st = stateOf('artboard', '2026-10-18T20:20', '2026-10-19T09:00')
  const m = H.homeCheckins(st)
  const cu = m.catchUps.find((c) => c.id === 'evening')
  assert.ok(cu, 'an unfinished catch-up')
  eq(cu.reason, 'unfinished')
  eq(cu.title, '6 left from last night')
  eq(cu.text, 'Evening check-in is open until noon, and will be dated Sunday.')
  eq(m.others.some((o) => o.id === 'evening'), false, 'not also a row')
  const after = H.homeCheckins({ ...st, letGo: new Set([cu.key]) })
  eq(after.catchUps.some((c) => c.id === 'evening'), false)
  eq(after.hero.name, 'Morning check-in')
  // Streaks never read the stand-in record.
  eq(after.hero.streak, m.hero.streak)
})

check('catch-up as the hero: the only check-in, left unfinished last night', () => {
  const st = stateOf('artboard', '2026-10-18T20:20', '2026-10-19T09:00')
  const only = { ...st.config, value: { ...st.config.value, checkins: st.config.value.checkins.filter((c) => c.id === 'evening') } }
  const m = H.homeCheckins({ ...st, config: only })
  eq(m.hero.state, 'catchup')
  eq(m.hero.catchUp, true)
  eq(m.hero.remaining, 6)
  eq(m.hero.line, 'Open until noon, and dated Sunday.')
  eq(m.hero.date, '2026-10-18')
  eq(m.catchUps, [], 'no second card for the same occurrence')
  // Last night's answers are dated Sunday, but tonight's evening still asks.
  eq(m.pending.size, 6, "tonight's evening is still to come")
  const run = st.trackers.find((t) => t.value.name === 'Run')
  eq(H.whenAsked(m.pendingAt, run.uri), 'Tonight')
  eq(m.pendingWord, 'tonight')
})

check('an unfinished catch-up beside the morning hero: tonight still dashes', () => {
  const st = stateOf('evening:3', '2026-10-18T20:40', '2026-10-19T07:30')
  const m = modelOf(st)
  const cu = m.checkins.catchUps.find((c) => c.id === 'evening')
  assert.ok(cu, 'the evening is a catch-up card')
  eq(cu.reason, 'unfinished')
  eq(m.checkins.hero.name, 'Morning check-in')
  const kinds = (n) => rowOf(m.ledger, n).cells[0].kind
  eq(['Water', 'Stretch', 'Mood', 'Run', 'Strength', 'Garden log'].map(kinds), ['pending', 'pending', 'pending', 'pending', 'pending', 'pending'])
  const run = st.trackers.find((t) => t.value.name === 'Run')
  eq(H.whenAsked(m.checkins.pendingAt, run.uri), 'Tonight')
  // Letting it go changes nothing about tonight.
  const after = modelOf({ ...st, letGo: new Set([cu.key]) })
  eq(rowOf(after.ledger, 'Run').cells[0].kind, 'pending')
})

/* ---- the states the artboards don't draw ---- */

check('nothing due: the evening at 20:30 as the smaller upcoming hero at 14:00', () => {
  const m = modelOf(stateOf('artboard', '2026-10-18T20:20', '2026-10-18T14:00'))
  eq(m.checkins.hero, null)
  const u = m.checkins.upcoming
  eq(u.state, 'upcoming')
  eq(u.headline, 'Next at 20:30')
  // The fixture's device reminds about the evening (P6.3), so the line says so.
  eq(u.line, '6 trackers, about 2 minutes. This device will remind you, or start it early.')
  eq(u.startable, true)
  eq(u.streak, '23-day streak')
  eq(names(m.today.todo), ['Stretch', 'Mood', 'Run', 'Strength', 'Garden log'])
  eq(names(m.today.done), ['Meditate', 'Weight', 'Water', 'Reading'])
})

check('done for the day: tomorrow morning as a quiet card', () => {
  const m = modelOf(stateOf('evening:done', '2026-10-18T21:14', '2026-10-18T21:40'))
  eq(m.checkins.hero, null)
  eq(m.checkins.upcoming.headline, 'Tomorrow at 07:00')
  eq(m.checkins.upcoming.startable, false)
  eq(m.checkins.upcoming.line, '2 trackers, under a minute. This device will remind you.')
  eq(m.checkins.pending.size, 0)
  assert.ok(!m.ledger.footnote.includes('Dashed'), 'nothing dashed when nothing is to come')
})

check('reminders: the words say so only when this device reminds (spec §10.10)', () => {
  const at = (variant, built, now, devPatch) => {
    const st = stateOf(variant, built, now)
    const base = st.deviceFor
    return modelOf({ ...st, deviceFor: (id) => (devPatch[id] === undefined ? base(id) : devPatch[id]) })
  }
  // Reminders off on this device: nothing promises one.
  const off = at('artboard', '2026-10-18T20:20', '2026-10-18T14:00', { evening: { times: ['20:30'] }, morning: { times: ['07:00'] } })
  eq(off.checkins.upcoming.line, '6 trackers, about 2 minutes. You can start it early.')
  const offDone = at('evening:done', '2026-10-18T21:14', '2026-10-18T21:40', { evening: { times: ['20:30'] }, morning: { times: ['07:00'] } })
  eq(offDone.checkins.upcoming.line, '2 trackers, under a minute.')
  // On, but no time here for it: it can't remind, so nothing says it will.
  const noTime = at('artboard', '2026-10-18T20:20', '2026-10-18T14:00', { evening: { remind: true }, morning: { times: ['07:00'] } })
  assert.ok(!JSON.stringify(noTime.checkins).includes('remind'), 'no time here: no reminder words')
  // A random check-in, its moment still to come today.
  const rnd = at('random-due', '2026-10-18T09:00', '2026-10-18T09:00', { 'mood-sample': { window: { from: '10:00', to: '20:00' }, remind: true } })
  const mood = [rnd.checkins.hero, rnd.checkins.upcoming, ...rnd.checkins.others].find((d) => d && d.id === 'mood-sample')
  assert.ok(mood, 'the mood check-in shows')
  assert.ok(/^This device reminds you between \d\d:\d\d and \d\d:\d\d, or answer now\.$/.test(mood.line || ''), `random, reminding: ${mood.line}`)
  const rndOff = at('random-due', '2026-10-18T09:00', '2026-10-18T09:00', { 'mood-sample': { window: { from: '10:00', to: '20:00' } } })
  const moodOff = [rndOff.checkins.hero, rndOff.checkins.upcoming, ...rndOff.checkins.others].find((d) => d && d.id === 'mood-sample')
  assert.ok(/^The first moment comes between/.test(moodOff.line || ''), `random, not reminding: ${moodOff.line}`)
  eq(H.remindsHere({ schedule: { kind: 'count', count: 2, period: 'week' } }, { remind: true }), false, 'a count check-in has no moment to remind at')
  eq(H.remindsHere({ schedule: { kind: 'times', count: 1 } }, { remind: true, times: ['07:00'] }), true)
  eq(H.remindsHere({ schedule: { kind: 'times', count: 1 } }, { times: ['07:00'] }), false)
  // On here, but a reminder can't reach this device (the server's setup
  // unknown or off, notifications not allowed: hooks/useRemindersLive): the
  // same words as off, as the setup row doesn't show it on either.
  eq(H.remindsHere({ schedule: { kind: 'times', count: 1 } }, { remind: true, times: ['07:00'] }, false), false)
  const dead = modelOf({ ...stateOf('artboard', '2026-10-18T20:20', '2026-10-18T14:00'), remindersLive: false })
  eq(dead.checkins.upcoming.line, '6 trackers, about 2 minutes. You can start it early.')
  const deadDone = modelOf({ ...stateOf('evening:done', '2026-10-18T21:14', '2026-10-18T21:40'), remindersLive: false })
  eq(deadDone.checkins.upcoming.line, '2 trackers, under a minute.')
  const rndSt = stateOf('random-due', '2026-10-18T09:00', '2026-10-18T09:00')
  const deadRnd = modelOf({ ...rndSt, deviceFor: (id) => (id === 'mood-sample' ? { window: { from: '10:00', to: '20:00' }, remind: true } : rndSt.deviceFor(id)), remindersLive: false })
  const deadMood = [deadRnd.checkins.hero, deadRnd.checkins.upcoming, ...deadRnd.checkins.others].find((d) => d && d.id === 'mood-sample')
  assert.ok(/^The first moment comes between/.test(deadMood?.line || ''), `random, can't reach: ${deadMood?.line}`)
})

check('a random moment waiting gets the hero; the evening is a row', () => {
  const m = modelOf(stateOf('random-due', '2026-10-18T20:20', '2026-10-18T20:20'))
  const h = m.checkins.hero
  eq(h.name, 'Mood check-in')
  eq(h.state, 'waiting')
  eq(h.remaining, 1)
  assert.match(h.line, /^A moment came at \d\d:\d\d\. Under a minute\.$/)
  eq(m.checkins.others.map((o) => [o.name, o.subtitle]), [['Evening check-in', 'At 20:30 · 6 to go']])
  eq(m.ledger.groups[0].title, 'Mood check-in')
})

check('a weekly count: "0 of 2 this week" as a row on a Monday', () => {
  const m = modelOf(stateOf('count', '2026-10-18T20:20', '2026-10-19T09:00'))
  const w = m.checkins.others.find((o) => o.id === 'weigh-in')
  assert.ok(w, 'the weigh-in is a row')
  eq(w.state, 'partial')
  eq(w.subtitle, '0 of 2 this week')
  eq(w.startable, true)
})

check('a weekly count with its tracker logged today has nothing to ask', () => {
  const m = modelOf(stateOf('count', '2026-10-18T20:20', '2026-10-18T20:20'))
  eq(m.checkins.others.some((o) => o.id === 'weigh-in'), false)
})

check('a count check-in alone is the hero, "1 of 2 this week"', () => {
  const st = stateOf('count', '2026-10-18T20:20', '2026-10-18T20:20')
  const only = { ...st.config, value: { ...st.config.value, checkins: st.config.value.checkins.filter((c) => c.id === 'weigh-in') } }
  // Tuesday: one weigh-in done this week, Weight not logged yet that day.
  const tue = { ...st, config: only, entriesByTracker: Object.fromEntries(Object.entries(st.entriesByTracker).map(([u, l]) => [u, l.filter((e) => e.value.date <= '2026-10-12')])), now: new Date('2026-10-13T09:00') }
  const h = H.homeCheckins(tue).hero
  assert.ok(h, 'a hero')
  eq(h.state, 'partial')
  eq(h.headline, '1 of 2 this week')
  eq(h.line, 'Under a minute. Any time this week.')
})

check('in progress: the rest to go, Continue', () => {
  const m = modelOf(stateOf('evening:2', '2026-10-18T20:20', '2026-10-18T20:40'))
  const h = m.checkins.hero
  eq(h.state, 'due')
  eq(h.remaining, 4)
  eq(h.startLabel, 'Continue')
  eq(names(h.queue), ['Mood', 'Run', 'Strength', 'Garden log'])
  eq(m.soFar.map((x) => x.name), ['Meditate', 'Weight', 'Water', 'Stretch', 'Reading'])
})

check('no check-ins at all (D-15): no hero, today\'s trackers, one ledger group', () => {
  const m = modelOf(stateOf('no-checkins', '2026-10-18T20:20', '2026-10-18T20:20'))
  eq(m.checkins.hasCheckins, false)
  eq(m.checkins.hero, null)
  eq(m.checkins.upcoming, null)
  eq(m.ledger.groups.length, 1)
  eq(m.ledger.groups[0].title, undefined)
  eq(m.ledger.footnote, 'Mood is off your profile. The rest is public.')
  eq(m.today.todo.length + m.today.done.length, 9, 'every live tracker but the project')
  assert.ok(!m.today.todo.concat(m.today.done).some((t) => t.substrate === 'project'))
})

check('paused: every check-in paused reads as paused, nothing to start', () => {
  const st = stateOf('artboard', '2026-10-18T20:20', '2026-10-18T20:20')
  const paused = { ...st.config, value: { ...st.config.value, pausedUntil: '2026-10-25T00:00:00.000Z' } }
  const m = H.homeCheckins({ ...st, config: paused })
  eq(m.hero, null)
  eq(m.allPaused, true)
})

check('row readings: yes/no streak, clock today, rating not yet', () => {
  const st = stateOf('artboard', '2026-10-18T20:20', '2026-10-18T20:20')
  const t = (n) => st.trackers.find((x) => x.value.name === n)
  const ctx = { trackers: st.trackers, entriesByTracker: st.entriesByTracker }
  const read = (n) => H.trackerSubtitle(t(n), st.entriesByTracker[t(n).uri], st.now, ctx)
  eq(read('Meditate'), '13-day streak')
  eq(read('Stretch'), '5-day streak')
  eq(read('Reading'), '1h 06m today')
  eq(read('Mood'), 'Not rated yet · off your profile')
  eq(read('Water'), '5 of 8 today')
  eq(read('Weight'), '71.4 kg today')
  const mon = { ...st, now: new Date('2026-10-19T09:00') }
  eq(H.trackerSubtitle(t('Weight'), st.entriesByTracker[t('Weight').uri], mon.now, ctx), 'Last 71.4 kg yesterday')
  const wed = new Date('2026-10-21T09:00')
  eq(H.trackerSubtitle(t('Weight'), st.entriesByTracker[t('Weight').uri], wed, ctx), 'Last 71.4 kg on Sun 18')
  eq(H.trackerSubtitle(t('Stretch'), st.entriesByTracker[t('Stretch').uri], mon.now, ctx), 'Not done yet')
  // Where the ledger's footnote says it, the row doesn't.
  eq(H.trackerSubtitle(t('Mood'), st.entriesByTracker[t('Mood').uri], st.now, ctx, { offProfile: false }), 'Not rated yet')
  // A tracker in a space says so; an auto-tracked one says why it has no button.
  const spaced = { ...t('Weight'), uri: 'at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/w' }
  eq(H.trackerSubtitle(spaced, st.entriesByTracker[t('Weight').uri], st.now, ctx), '71.4 kg today · private space')
  const auto = { ...t('Weight'), value: { ...t('Weight').value, visibility: 'public', connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  assert.match(H.trackerSubtitle(auto, st.entriesByTracker[t('Weight').uri], st.now, ctx), / · automatic$/)
})

check('today: auto-tracked trackers are never "to log"; the split holds still for a visit', () => {
  const st = stateOf('no-checkins', '2026-10-18T20:20', '2026-10-18T20:20')
  const stretch = st.trackers.find((x) => x.value.name === 'Stretch')
  const auto = { ...stretch, value: { ...stretch.value, connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  const withAuto = { ...st, trackers: st.trackers.map((x) => (x === stretch ? auto : x)) }
  const today = H.todayTrackers(withAuto)
  eq(today.todo.some((x) => x.uri === stretch.uri), false)
  eq(today.done.some((x) => x.uri === stretch.uri), false, 'nothing today: not on Home')
  const base = H.todayTrackers(st)
  eq(base.all.length, base.todo.length + base.done.length)
  eq(names(H.steadySplit(base, new Map()).todo), names(base.todo), 'no pins: the same split')
  // Stretch is pressed (pinned to todo) and then logged: it stays put.
  const logged = { ...st, entriesByTracker: { ...st.entriesByTracker, [stretch.uri]: [...(st.entriesByTracker[stretch.uri] || []), { value: { date: '2026-10-18', value: 1 } }] } }
  const after = H.todayTrackers(logged)
  eq(after.done.some((x) => x.uri === stretch.uri), true)
  const steady = H.steadySplit(after, new Map([[stretch.uri, 'todo']]))
  eq(names(steady.todo), names(base.todo), 'the pressed row keeps its place')
  eq(names(H.steadySplit(after, new Map()).todo).includes('Stretch'), false, 'unpinned, it sorts as usual')
})

check('trackers and none to log day by day: they are listed, over the card that says what would wait here', () => {
  const at = '2026-10-18T20:20'
  const quiet = (variant) => H.nothingByHand(stateOf(variant, at, at))
  // The owner's account of 2027-01-01: one tracker, Books, and check-ins that ask nothing.
  const books = stateOf('library,only:Books', at, at)
  eq(names(H.nothingByHand(books)), ['Books'])
  const c = H.homeCheckins(books)
  eq([c.hasCheckins, c.hero, c.upcoming, c.others.length, c.catchUps.length], [true, null, null, 0, 0], 'the check-ins are there and have nothing to ask')
  eq(H.todayTrackers(books).todo, [], 'Books is never "still to log today"')
  eq(names(quiet('library,only:Books+Films,no-checkins')), ['Books', 'Films'], 'with no check-ins too')
  // One that counts itself and a project; only projects (once "Your projects", a row that only pointed to Trackers).
  eq(names(quiet('connected,only:Posts+Kitchen reno')).sort(), ['Kitchen reno', 'Posts'])
  eq(names(quiet('only:Kitchen reno')), ['Kitchen reno'])
  // One to log by hand: today's lists hold it, and the rest stay off Home.
  eq([quiet('artboard'), quiet('only:Water'), quiet('library'), quiet('connected')], [null, null, null, null])
  eq(quiet('library,only:Books+Water'), null)
  // A game's row opens its page and it is listed as "to log", so it counts as one.
  eq(quiet('depth,only:Darts'), null)
  // None live is another state's: Nothing to track yet, every tracker archived.
  eq([quiet('no-trackers'), quiet('all-archived')], [null, null])
  // An archived one is never listed; one past the free limit is, in check-in
  // order then the store's (Water is the morning's).
  const two = stateOf('library,only:Books+Water', at, at)
  const put = (name, over) => ({ ...two, trackers: two.trackers.map((t) => (t.value.name === name ? over(t) : t)) })
  eq(names(H.nothingByHand(put('Water', (t) => ({ ...t, value: { ...t.value, archivedAt: '2026-10-18T10:00:00Z' } })))), ['Books'])
  eq(names(H.nothingByHand(put('Water', (t) => ({ ...t, overLimit: 'trackers' })))), ['Water', 'Books'])
  // The words: a heading for the list, then what is missing, what to do, one action.
  eq(H.NOTHING_BY_HAND, {
    heading: 'Your trackers',
    title: 'Nothing to log each day yet',
    text: 'Make a tracker for something you do most days. Then log it here in one tap, or let a check-in ask you about it.',
    action: 'New tracker',
  })
  ok(Object.isFrozen(H.NOTHING_BY_HAND))
  ok(!Object.values(H.NOTHING_BY_HAND).some((w) => /[—!]/.test(w)), 'no em dash, no exclamation mark')
})

check('ledger caption says when space trackers are left out', () => {
  const st = stateOf('no-checkins', '2026-10-18T20:20', '2026-10-18T20:20')
  eq(H.weekLedger(st).caption, 'Every tracker, Monday to Sunday')
  const w = st.trackers.find((x) => x.value.name === 'Weight')
  const spaced = { ...w, uri: 'at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/w' }
  eq(H.weekLedger({ ...st, trackers: [...st.trackers, spaced] }).caption, 'Your trackers outside spaces, Monday to Sunday')
})

check('model is total on empty input', () => {
  const now = new Date('2026-10-18T20:20')
  const m = H.homeCheckins({ config: null, now })
  eq(m.hasCheckins, false)
  eq(H.soFarToday({ now }), [])
  eq(H.newWeekReadings({ now: new Date('2026-10-19T08:00') }), [])
  eq(H.todayTrackers({ now }), { todo: [], done: [], all: [] })
  eq(H.steadySplit(null, null), { todo: [], done: [] })
  eq([H.nothingByHand(), H.nothingByHand({}), H.nothingByHand({ trackers: null })], [null, null, null])
  eq(H.weekLedger({ now }).empty, true)
  eq(H.friendsToday(null, now), [])
  eq(H.homeCheckins({ config: null, now: new Date('nope') }).hasCheckins, false)
})

/* ---- a measured amount in each viewer's units (P8.1) ---- */

// The fixture's Run and Weight made measured (D-24): the record's unit and
// scale become the dimension's base ones and every stored figure converts
// with them (km at scale 1 → metres at scale 3, ×100000; kg at scale 1 →
// grams at scale 1, ×1000). `patch` adds to a tracker's record.
const MEASURE = { Run: { dimension: 'distance', factor: 1e5 }, Weight: { dimension: 'mass', factor: 1e3 } }
function measuredState(st, patch = {}) {
  const spec = (t) => MEASURE[t.value.name]
  const trackers = st.trackers.map((t) => {
    if (!spec(t)) return t
    const g = t.value.goal
    const goal = g?.targetValue != null ? { ...g, targetValue: g.targetValue * spec(t).factor } : g
    return { ...t, value: { ...t.value, ...U.measureFields(spec(t).dimension, null, 'metric'), ...(goal ? { goal } : {}), ...(patch[t.value.name] || {}) } }
  })
  const entriesByTracker = { ...st.entriesByTracker }
  for (const t of st.trackers) if (spec(t)) entriesByTracker[t.uri] = (st.entriesByTracker[t.uri] || []).map((e) => ({ ...e, value: { ...e.value, value: e.value.value * spec(t).factor } }))
  return { ...st, trackers, entriesByTracker }
}
// Pin who reads (the Node default is this machine's region), then forget it.
function asViewer(system, did, fn) {
  U.setUnitsViewer({ system, did })
  try {
    fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}

check('a measured Run and Weight: So far today, the rows and the week in the viewer’s units', () => {
  const read = (system) => {
    let out
    asViewer(system, PREVIEW_DID, () => {
      const st = measuredState(stateOf('artboard', '2026-10-18T20:20', '2026-10-18T20:20'))
      const t = (n) => st.trackers.find((x) => x.value.name === n)
      const m = modelOf(st)
      const ctx = { trackers: st.trackers, entriesByTracker: st.entriesByTracker }
      const win = weekWindow(st.now, st.now)
      out = {
        day: H.dayWords(t('Weight'), st.entriesByTracker[t('Weight').uri], '2026-10-18').text,
        soFar: m.soFar.find((x) => x.name === 'Weight').value,
        run: [rowOf(m.ledger, 'Run').summary, rowOf(m.ledger, 'Run').cells.map((c) => c.text).filter(Boolean)],
        weight: [rowOf(m.ledger, 'Weight').summary, rowOf(m.ledger, 'Weight').cells.map((c) => c.text).filter(Boolean).at(-1)],
        cells: K.ledgerRows([t('Run')], st.entriesByTracker, { window: win, now: st.now })[0].cells.filter((c) => c.figure).map((c) => [c.figure, c.text]),
        last: H.trackerSubtitle(t('Weight'), st.entriesByTracker[t('Weight').uri], new Date('2026-10-19T09:00'), ctx),
        free: H.dayWords(t('Water'), st.entriesByTracker[t('Water').uri], '2026-10-18')?.text,
      }
    })
    return out
  }
  const metric = read('metric')
  eq(metric.day, '71.4 kg')
  eq(metric.soFar, '71.4 kg · 07:05')
  eq(metric.run, ['14.10 of 20 km', ['8.00', '6.10']], 'km at its two places')
  eq(metric.weight, ['−0.4 kg', '71.4'])
  eq(metric.cells, [['8.00', '8.00 km'], ['6.10', '6.10 km']], 'a cell’s figure and its words')
  eq(metric.last, 'Last 71.4 kg yesterday')
  const imperial = read('imperial')
  eq(imperial.day, '157.4 lb')
  eq(imperial.soFar, '157.4 lb · 07:05')
  eq(imperial.run, ['8.76 of 12.43 mi', ['4.97', '3.79']])
  eq(imperial.weight, ['−0.9 lb', '157.4'], 'the change its reader reads')
  eq(imperial.cells, [['4.97', '4.97 mi'], ['3.79', '3.79 mi']])
  eq(imperial.last, 'Last 157.4 lb yesterday')
  eq(imperial.free, metric.free, 'a free-text unit never converts')
})

check('a measured week: "A new week", a daily target and no change', () => {
  for (const [system, run, daily] of [
    ['metric', '0 of 20 km · last week 20.00', '7 days at 70'],
    ['imperial', '0 of 12.43 mi · last week 12.43', '7 days at 154.3'],
  ]) {
    asViewer(system, PREVIEW_DID, () => {
      const d1b = measuredState(stateOf('evening:done', '2026-10-18T21:14', '2026-10-19T07:30'))
      eq(H.newWeekReadings(d1b).map((x) => [x.name, x.value]), [['Run', run], ['Strength', '0 of 3 · last week 3']], `${system}: A new week`)
      // 70 kg a day (a latest reading): the ledger drops the unit as for free text.
      const st = measuredState(stateOf('artboard', '2026-10-18T20:20', '2026-10-18T20:20'), { Weight: { goal: { type: 'reach', aggregation: 'latest', targetValue: 700000, cadence: { frequency: 'daily' } } } })
      eq(rowOf(modelOf(st).ledger, 'Weight').summary, daily, `${system}: a daily target`)
      // A 20 g change prints as nothing at the unit's places.
      const w = st.trackers.find((x) => x.value.name === 'Weight')
      const two = [{ value: { date: '2026-10-17', value: 714000 } }, { value: { date: '2026-10-18', value: 714200 } }]
      eq(K.weekSummary({ ...w, value: { ...w.value, goal: undefined } }, two, { window: weekWindow(st.now, st.now), now: st.now }), 'No change', `${system}: 20 g`)
    })
  }
  // weekFigure strips the unit the summary printed, the reader's.
  const st = measuredState(stateOf('artboard', '2026-10-18T20:20', '2026-10-18T20:20'), { Weight: { goal: { type: 'reach', aggregation: 'latest', targetValue: 700000, cadence: { frequency: 'daily' } } } })
  const w = st.trackers.find((x) => x.value.name === 'Weight')
  const win = weekWindow(st.now, st.now)
  asViewer('imperial', PREVIEW_DID, () => {
    eq(H.weekFigure(w, [], 'No days at 154.3 lb', win, st.now), '0 days at 154.3')
    eq(H.weekFigure(w, [], 'No days at 70 kg', win, st.now), '0 days at 70 kg', 'another unit stays')
  })
})

check('friends today: someone else’s measured run in your units, their pin as its counterpart', () => {
  const now = new Date('2026-10-18T20:20')
  const MIRA = 'did:plc:mirafriend'
  const item = (extra = {}) => ({
    actorDid: MIRA,
    actorName: 'Mira',
    createdAt: '2026-10-18T18:00',
    trackerUri: `at://${MIRA}/app.ethogram.number/run`,
    name: 'Run',
    substrate: 'number',
    inputMethod: 'value',
    value: 8400000, // 8.4 km: metres at scale 3
    scale: 3,
    unit: 'm',
    dimension: 'distance',
    ...extra,
  })
  const what = (extra) => H.friendsToday([item(extra)], now, PREVIEW_DID)[0].what
  const free = { value: 84, scale: 1, unit: 'km', dimension: undefined }
  asViewer('metric', PREVIEW_DID, () => {
    eq(what(), 'Run 8.40 km')
    eq(what({ unitOverride: 'yd' }), 'Run 8,400 m', 'yards read as metres on metric')
    eq(what({ unitOverride: 'mi' }), 'Run 8.40 km', 'a mile pin reads as km')
    eq(what(free), 'Run 8.4 km', 'free text as written')
  })
  asViewer('imperial', PREVIEW_DID, () => {
    eq(what(), 'Run 5.22 mi')
    eq(what({ unitOverride: 'yd' }), 'Run 9,186 yd')
    eq(what(free), 'Run 8.4 km', 'free text never converts')
  })
  // Their own pin, read by them.
  asViewer('metric', MIRA, () => eq(what({ unitOverride: 'yd' }), 'Run 9,186 yd', 'the owner reads the pin'))
})

/* ---- Let it go reaches the check-in route (D1b) ---- */

const { resolveOccurrence } = await import('../src/utils/checkinFlow.js')
const { letGoContext, laterWithLetGo } = await import('../src/utils/homeLetGo.js')

// What hooks/useCheckinFlow.js#ctxFor hands resolveOccurrence.
function routeCtx(st, letGo) {
  return {
    device: st.deviceFor('evening'),
    ...letGoContext({ records: st.records, laterFor: st.laterFor, letGo, now: st.now }),
    trackers: st.trackers,
    entriesByTracker: st.entriesByTracker,
    pausedUntil: st.config?.value?.pausedUntil,
    pauses: st.config?.value?.pauses,
  }
}

check('let go: the check-in route starts tonight, not the occurrence let go', () => {
  // Sunday's evening stopped at 2 of 6; Monday 09:00.
  const st = stateOf('evening:2', '2026-10-18T20:40', '2026-10-19T09:00')
  const evening = st.config.value.checkins.find((c) => c.id === 'evening')
  const cu = H.homeCheckins(st).catchUps.find((c) => c.id === 'evening')
  assert.ok(cu && cu.reason === 'unfinished', 'last night is a catch-up')
  const before = resolveOccurrence(evening, st.now, routeCtx(st, new Set()))
  eq([before.action, before.date], ['resume', '2026-10-18'], 'before Let it go the route resumes last night')
  const letGo = new Set([cu.key])
  const after = resolveOccurrence(evening, st.now, routeCtx(st, letGo))
  eq([after.action, after.date], ['start', '2026-10-19'], "after Let it go it starts tonight's, early")
  const m = H.homeCheckins({ ...st, letGo })
  eq(m.catchUps.some((c) => c.id === 'evening'), false, 'Home agrees: no catch-up')
  eq(m.hero?.name, 'Morning check-in')
})

check('let go: Later cards on that night do not bring it back', () => {
  const st = stateOf('evening:2', '2026-10-18T20:40', '2026-10-19T09:00')
  const evening = st.config.value.checkins.find((c) => c.id === 'evening')
  const garden = st.trackers.find((t) => t.value.name === 'Garden log').uri
  const withLater = { ...st, laterFor: (id, d) => (id === 'evening' && d === '2026-10-18' ? [garden] : []) }
  const cu = H.homeCheckins(withLater).catchUps.find((c) => c.id === 'evening')
  assert.ok(cu && cu.reason === 'unfinished')
  const letGo = new Set([cu.key])
  eq(H.homeCheckins({ ...withLater, letGo }).catchUps.filter((c) => c.id === 'evening'), [], 'no "later" card for it')
  eq(resolveOccurrence(evening, st.now, routeCtx(withLater, letGo)).date, '2026-10-19')
  eq(laterWithLetGo(withLater.laterFor, letGo)('evening', '2026-10-18'), [])
  eq(laterWithLetGo(withLater.laterFor, letGo)('morning', '2026-10-18'), [], 'other check-ins read their own Later')
  eq(laterWithLetGo(withLater.laterFor, new Set())('evening', '2026-10-18'), [garden])
})

/* ---- a target with nothing yet reads "0", as "A new week" does ---- */

check('Monday morning: Run reads 0 of 20 km on its row and in A new week', () => {
  const st = stateOf('evening:done', '2026-10-18T21:14', '2026-10-19T07:30')
  const run = st.trackers.find((t) => t.value.name === 'Run')
  eq(H.trackerSubtitle(run, st.entriesByTracker[run.uri], st.now), '0 of 20 km')
  eq(H.newWeekReadings(st).find((x) => x.name === 'Run').value, '0 of 20 km · last week 20.0')
  // Sunday: a figure under way keeps its decimal.
  const sun = stateOf('artboard', '2026-10-18T20:20', '2026-10-18T20:20')
  eq(H.trackerSubtitle(run, sun.entriesByTracker[run.uri], sun.now), '14.1 of 20 km')
})

/* ---- Let it go reaches the sidebar and the device store (D1b) ---- */

const memory = new Map()
globalThis.localStorage = {
  getItem: (k) => (memory.has(k) ? memory.get(k) : null),
  setItem: (k, v) => memory.set(k, String(v)),
  removeItem: (k) => memory.delete(k),
}
const device = await import('../src/state/checkinDevice.js')
// The sidebar's hook (hooks/useNextCheckin.js) ranks with soonestCheckin over
// withLetGo(records, letGoSet(device), now); its module pulls in the store, so
// the ranking it wraps is checked here.
const { soonestCheckin } = await import('../src/utils/checkin.js')
const { withLetGo } = await import('../src/utils/homeLetGo.js')

check('let go: kept on this device, read by the sidebar as by Home', () => {
  const st = stateOf('artboard', '2026-10-18T20:20', '2026-10-19T09:00')
  const only = { ...st.config, value: { ...st.config.value, checkins: st.config.value.checkins.filter((c) => c.id === 'evening') } }
  const m = H.homeCheckins({ ...st, config: only })
  const key = m.hero.catchUp ? H.letGoKey('evening', m.hero.date, m.hero.n) : null
  assert.ok(key, 'the evening is last night’s catch-up')
  const before = soonestCheckin(only, st.deviceFor, st.records, st.now)
  eq(before.next.date, '2026-10-18', 'the sidebar offers last night’s')

  device.initCheckinDevice(PREVIEW_DID)
  eq(device.setLetGo(key, true), true)
  eq(device.letGoSet().has(key), true)
  eq(JSON.parse(memory.get(device.CHECKIN_DEVICE_KEYS.letGo(PREVIEW_DID))), [key], 'stored per account')
  eq(device.letGoSet(), device.letGoSet(), 'one Set per snapshot')
  const after = soonestCheckin(only, st.deviceFor, withLetGo(st.records, device.letGoSet(), st.now), st.now)
  eq(after.next.date, '2026-10-19', 'after Let it go the sidebar offers tonight’s')
  eq([after.next.state, after.next.at.getHours(), after.next.at.getMinutes()], ['upcoming', 20, 30])
  eq(H.homeCheckins({ ...st, config: only, letGo: device.letGoSet() }).hero, null, 'Home agrees: nothing due until tonight')

  eq(device.setLetGo('not a key', true), false, 'a malformed key is refused')
  device.setLetGo(key, false)
  eq(device.letGoSet().has(key), false, 'Undo takes it back')
  device.setLetGo(key, true)
  device.forgetCheckinDeviceAccount(PREVIEW_DID)
  eq(memory.has(device.CHECKIN_DEVICE_KEYS.letGo(PREVIEW_DID)), false, 'sign-out forgets it')
  device.initCheckinDevice(null)
})

check('due soon: the sidebar’s chip and Home’s hero say the same inside the hour', () => {
  // hooks/useNextCheckin words the chip from soonestCheckin's next, asking
  // dueSoon as Home's hero does: "6 to go" at 20:20 for 20:30, not "Next at".
  const at = (now) => {
    const st = stateOf('artboard', '2026-10-18T14:00', now)
    return { st, top: soonestCheckin(st.config, st.deviceFor, st.records, st.now), home: H.homeCheckins(st) }
  }
  const soon = at('2026-10-18T20:20')
  eq(soon.top.next.state, 'upcoming')
  eq(H.dueSoon(soon.top.checkin, soon.top.next, soon.st.now), true)
  eq([soon.home.hero?.id, soon.home.hero?.soon], [soon.top.checkin.id, true])
  const later = at('2026-10-18T19:00')
  eq(H.dueSoon(later.top.checkin, later.top.next, later.st.now), false, 'an hour and a half away: Next at 20:30')
  eq(later.home.hero, null)
  eq(later.home.upcoming.headline, 'Next at 20:30')
  eq(H.dueSoon({ schedule: { kind: 'random', count: 2 } }, { state: 'upcoming', date: '2026-10-18', at: new Date('2026-10-18T20:30') }, new Date('2026-10-18T20:20')), false, 'a random moment never reads as due')
})

/* ---- a workout (P8.5, D-28) ---- */

const WDID = PREVIEW_DID
const NOW_W = new Date('2026-10-18T20:20')
const workout = (sport, name, { keys = null, vis = {}, goal = null, visibility = 'public', rkey = sport } = {}) => ({
  uri: `at://${WDID}/app.ethogram.dataset/${rkey}`,
  rkey,
  substrate: 'dataset',
  value: {
    $type: 'app.ethogram.dataset',
    name,
    inputMethod: 'form',
    entryMode: 'workout',
    sport,
    visibility,
    fields: W.workoutColumns(sport, keys).map((f) => (vis[f.key] ? { ...f, visibility: vis[f.key] } : f)),
    metrics: W.defaultMetrics(sport),
    ...(goal ? { goal } : {}),
  },
})
let wseq = 0
// One row: distance in km (stored as metres at scale 3), moving in seconds, at a local clock time.
const wrow = (t, date, km, secs, { at = '07:40', hr = null } = {}) => {
  const rkey = `3kwork${String(++wseq).padStart(7, '0')}`
  const fields = []
  if (km != null) fields.push({ key: 'distance', value: Math.round(km * 1e6) })
  if (secs != null) fields.push({ key: 'moving', value: secs })
  if (hr != null) fields.push({ key: 'hr', value: hr })
  return { uri: `at://${WDID}/app.ethogram.entry/${rkey}`, rkey, value: { $type: 'app.ethogram.entry', tracker: t.uri, trackerKind: 'dataset', date, createdAt: `${date}T${at}:00`, fields } }
}
const RUN_W = workout('run', 'Running')
// This week (Monday 12 to Sunday 18): Tuesday, Thursday and Saturday, 27.5 km; last week one 5 km.
const runWeek = (t = RUN_W) => [
  wrow(t, '2026-10-07', 5, 1600),
  wrow(t, '2026-10-13', 10.2, 3130),
  wrow(t, '2026-10-15', 7.1, 2220),
  wrow(t, '2026-10-17', 10.2, 3130),
]
const WEEKLY_40 = { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', direction: 'increase', period: 'week', scope: 'current', targetValue: 40000000 }
const WEEKLY_3 = { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }

check('workout row: the week as its page reads it (boardTiles#rowReading over trackerPage#workoutWeek)', () => {
  asViewer('metric', WDID, () => {
    eq(BT.rowReading(RUN_W, runWeek(), { now: NOW_W }), '27.5 km this week')
    const reach = workout('run', 'Running', { goal: WEEKLY_40 })
    eq(BT.rowReading(reach, runWeek(reach).slice(0, 3), { now: NOW_W }), '17.3 of 40 km this week', 'a weekly distance reach')
    const streak = workout('run', 'Running', { goal: WEEKLY_3 })
    eq(BT.rowReading(streak, runWeek(streak).slice(0, 3), { now: NOW_W }), '2 of 3 runs this week', 'a weekly streak counts its rows')
    const off = workout('run', 'Running', { keys: ['moving', 'hr'] })
    eq(BT.rowReading(off, runWeek(off), { now: NOW_W }), '3 runs this week', 'distance off: the count')
    eq(BT.rowReading(RUN_W, [], { now: NOW_W }), 'No runs yet', 'never logged')
    eq(BT.rowReading(workout('ride', 'Cycling'), [], { now: NOW_W }), 'No rides yet', 'in its sport’s nouns')
    const held = workout('run', 'Running', { vis: { distance: 'private' } })
    eq(BT.rowReading(held, runWeek(held), { now: NOW_W, ctx: { partsState: { read: false, reachable: true } } }), '', 'a private distance not read yet: no figure, never 0')
    eq(BT.rowReading(held, runWeek(held), { now: NOW_W, ctx: { partsState: { read: true, reachable: true } } }), '27.5 km this week', 'read: the figure')
    const unlisted = workout('run', 'Running', { visibility: 'unlisted' })
    eq(BT.rowReading(unlisted, runWeek(unlisted), { now: NOW_W }), '27.5 km this week · off your profile')
  })
  asViewer('imperial', WDID, () => eq(BT.rowReading(RUN_W, runWeek(), { now: NOW_W }), '17.09 mi this week', 'in the reader’s units'))
  const swim = workout('swim', 'Pool swims')
  const swims = [wrow(swim, '2026-10-14', 1.5, 1680), wrow(swim, '2026-10-16', 1, 1150)]
  asViewer('metric', WDID, () => eq(BT.rowReading(swim, swims, { now: NOW_W }), '2,500 m this week', 'a swim in metres'))
  asViewer('imperial', WDID, () => eq(BT.rowReading(swim, swims, { now: NOW_W }), '2,734 yd this week', 'or yards'))
})

check('workout row: its figure is figureSpec "row", so the week’s distance line under it yields', () => {
  asViewer('metric', WDID, () => {
    const entries = runWeek()
    eq(figureSpec(RUN_W, entries, { now: NOW_W, where: 'row' }), { basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', choice: null })
    const lines = BT.metricLines(RUN_W, entries, { now: NOW_W })
    eq(lines.lines.map((l) => l.key), ['pace-this-month', 'longest-run', 'runs-this-week'], 'no "This week’s distance" line')
    eq(lines.lines.map((l) => l.text), ['5:10 /km', '10.2 km', '3'], 'the month’s pace takes in last week’s run')
    const off = workout('run', 'Running', { keys: ['moving', 'hr'] })
    const offLines = BT.metricLines(off, runWeek(off), { now: NOW_W })
    ok(!offLines || !offLines.lines.some((l) => l.key === 'runs-this-week'), 'distance off: the row is the count, so the count line yields')
    // Under a weekly streak the row reads the count ("2 of 3 runs this week"),
    // so the count line yields and the week's distance shows.
    const streak = workout('run', 'Running', { goal: WEEKLY_3 })
    const se = runWeek(streak).slice(0, 3)
    eq(figureSpec(streak, se, { now: NOW_W, where: 'row' }), { basis: 'count', aggregation: 'count', period: 'week', choice: null }, 'a weekly streak: the row is the count')
    const sl = BT.metricLines(streak, se, { now: NOW_W })
    ok(sl && !sl.lines.some((l) => l.key === 'runs-this-week'), 'a weekly streak: no "Runs this week" line repeating the row')
    ok(sl && sl.lines.some((l) => l.key === 'this-weeks-distance'), 'a weekly streak: the week’s distance line shows')
  })
})

check('workout tile: the week’s distance over the last day’s rows, in the sport’s words', () => {
  asViewer('metric', WDID, () => {
    const entries = runWeek()
    const m = BT.tileModel(RUN_W, entries, { now: NOW_W })
    eq([m.kind, m.value, m.unit, m.meta], ['session', '27.5', 'km', '3 runs this week'])
    eq(m.compact, { value: '27.5', unit: 'km this week', caption: 'Last run yesterday' })
    eq(m.chart, { when: 'Yesterday', rows: ['10.2 km · 52:10 · 5:07 /km'] })
    eq(m.summary, 'Running, 27.5 km this week, 3 runs. Last run yesterday: 10.2 km · 52:10 · 5:07 /km')
    const last = BT.tileModel(RUN_W, entries, { now: NOW_W, weekOffset: -1 })
    eq([last.value, last.unit, last.meta, last.compact.unit], ['5', 'km', '1 run last week', 'km last week'], 'last week, through workoutWeek')
    eq(last.chart.rows, ['5 km · 26:40 · 5:20 /km'], 'its last run is last week’s')
    ok(/^Last run /.test(last.compact.caption), last.compact.caption)
    const reach = workout('run', 'Running', { goal: WEEKLY_40 })
    const r = BT.tileModel(reach, runWeek(reach), { now: NOW_W })
    eq([r.value, r.unit, r.compact.unit], ['27.5', 'of 40 km', 'of 40 km this week'])
    const streak = workout('run', 'Running', { goal: WEEKLY_3 })
    const st = BT.tileModel(streak, runWeek(streak).slice(0, 3), { now: NOW_W })
    eq([st.value, st.meta, st.compact.value, st.compact.unit], ['', '2 of 3 runs this week', '2', 'of 3 runs this week'])
    const held = workout('run', 'Running', { vis: { distance: 'private' } })
    const h = BT.tileModel(held, runWeek(held), { now: NOW_W, ctx: { partsState: { read: false, reachable: true } } })
    eq([h.value, h.meta, h.compact.value, h.compact.unit], ['', '3 runs this week', '3', 'runs this week'], 'held: the count, no distance')
    const none = BT.tileModel(RUN_W, [], { now: NOW_W })
    eq([none.kind, none.note, none.summary], ['text', 'No runs yet', 'Running, no runs yet'])
  })
  asViewer('imperial', WDID, () => {
    const m = BT.tileModel(RUN_W, runWeek(), { now: NOW_W })
    eq([m.value, m.unit, m.chart.rows], ['17.09', 'mi', ['6.34 mi · 52:10 · 8:14 /mi']])
  })
})

check('workout on Home: its row, its day’s distance, So far today and A new week', () => {
  asViewer('metric', WDID, () => {
    const entries = runWeek()
    eq(H.rowReading(RUN_W, entries, NOW_W, {}), '27.5 km this week', 'the Trackers row’s words')
    eq(H.trackerSubtitle(RUN_W, entries, NOW_W, {}), '27.5 km this week')
    eq(H.rowReading(RUN_W, [], NOW_W, {}), 'No runs yet')
    eq(H.dayWords(RUN_W, entries, '2026-10-17'), { text: '10.2 km', clock: true }, 'the day’s distance')
    eq(H.dayWords(RUN_W, [...entries, wrow(RUN_W, '2026-10-17', 5, 1500)], '2026-10-17'), { text: '15.2 km', clock: true }, 'two rows add up')
    eq(H.dayWords(RUN_W, [wrow(RUN_W, '2026-10-17', null, 3130)], '2026-10-17').text, 'Done', 'no distance logged')
    const off = workout('run', 'Running', { keys: ['moving'] })
    eq(H.dayWords(off, runWeek(off), '2026-10-17').text, 'Done', 'distance off')
    const held = workout('run', 'Running', { vis: { distance: 'private' } })
    eq(H.dayWords(held, runWeek(held), '2026-10-17', { partsState: { read: false } }).text, 'Done', 'held: Done, never a figure short')
    eq(H.dayWords(held, runWeek(held), '2026-10-17', { partsState: { read: true } }).text, '10.2 km')
    const sat = new Date('2026-10-17T20:00')
    eq(H.soFarToday({ trackers: [RUN_W], entriesByTracker: { [RUN_W.uri]: entries }, now: sat }).map((x) => x.value), ['10.2 km · 07:40'])
    const reach = workout('run', 'Running', { goal: WEEKLY_40 })
    const mon = new Date('2026-10-19T07:30')
    eq(H.newWeekReadings({ trackers: [reach], entriesByTracker: { [reach.uri]: runWeek(reach) }, now: mon }).map((x) => x.value), ['0 of 40 km · last week 27.5'])
    const streak = workout('run', 'Running', { goal: WEEKLY_3 })
    const twoOnOne = [...runWeek(streak), wrow(streak, '2026-10-17', 3, 900, { at: '18:00' })]
    eq(H.newWeekReadings({ trackers: [streak], entriesByTracker: { [streak.uri]: twoOnOne }, now: mon }).map((x) => x.value), ['0 of 3 · last week 4'], 'a weekly streak counts its rows')
  })
  asViewer('imperial', WDID, () => eq(H.dayWords(RUN_W, runWeek(), '2026-10-17').text, '6.34 mi'))
})

check('workout in the ledger: "Done, 2 runs" and the week in runs (kept.js)', () => {
  asViewer('metric', WDID, () => {
    const entries = [...runWeek(), wrow(RUN_W, '2026-10-15', 3, 900, { at: '18:00' })]
    const win = weekWindow(NOW_W, NOW_W)
    const [r] = K.ledgerRows([RUN_W], { [RUN_W.uri]: entries }, { window: win, now: NOW_W })
    eq(r.cells.map((c) => c.text), ['', 'Done', '', 'Done, 2 runs', '', 'Done', ''])
    eq(r.week, '4 runs', 'its rows in its sport’s nouns')
    eq(K.weekSummary(RUN_W, runWeek().slice(0, 1), { window: win, now: NOW_W }), '', 'none this week: nothing')
    const ride = workout('ride', 'Cycling')
    eq(K.weekSummary(ride, [wrow(ride, '2026-10-14', 30, 4000)], { window: win, now: NOW_W }), '1 ride')
    const count = workout('run', 'Running', { goal: { type: 'reach', basis: 'count', aggregation: 'count', cadence: { frequency: 'weekly' }, targetValue: 3 } })
    eq(K.weekSummary(count, runWeek(count), { window: win, now: NOW_W }), '3 of 3', 'a count goal as a form’s')
    const streak = workout('run', 'Running', { goal: WEEKLY_3 })
    const two = [...runWeek(streak), wrow(streak, '2026-10-15', 3, 900, { at: '18:00' })]
    const L = H.weekLedger({ trackers: [streak], entriesByTracker: { [streak.uri]: two }, now: NOW_W })
    eq(rowOf(L, 'Running').summary, '4 of 3', 'a weekly streak counts its rows, as the row does')
  })
})

check('a friend’s workout today: its public distance in your units', () => {
  const MIRA = 'did:plc:mira'
  const swimCols = W.workoutColumns('swim')
  const item = (fields, schema = swimCols) => ({
    id: 'at://did:plc:mira/app.ethogram.entry/3kswim1',
    uri: 'at://did:plc:mira/app.ethogram.entry/3kswim1',
    actorDid: MIRA,
    actorName: 'Mira',
    trackerUri: 'at://did:plc:mira/app.ethogram.dataset/swim',
    substrate: 'dataset',
    inputMethod: 'form',
    entryMode: 'workout',
    sport: 'swim',
    fieldSchema: schema,
    fields,
    name: 'Pool swims',
    createdAt: '2026-10-18T08:00:00',
  })
  const one = [item([{ key: 'distance', value: 1500000 }, { key: 'moving', value: 1680 }])]
  asViewer('metric', PREVIEW_DID, () => eq(H.friendsToday(one, NOW_W, PREVIEW_DID)[0].what, 'Pool swims 1,500 m'))
  asViewer('imperial', PREVIEW_DID, () => eq(H.friendsToday(one, NOW_W, PREVIEW_DID)[0].what, 'Pool swims 1,640 yd'))
  const priv = swimCols.map((f) => (f.key === 'distance' ? { ...f, visibility: 'unlisted' } : f))
  asViewer('metric', PREVIEW_DID, () => eq(H.friendsToday([item([{ key: 'distance', value: 1500000 }], priv)], NOW_W, PREVIEW_DID)[0].what, 'Pool swims', 'a distance off their profile: the name only'))
})

check('the default fixture has no workout: Home reads exactly as before', () => {
  const st = stateOf('artboard', '2026-10-18T14:00', '2026-10-18T20:20')
  ok(st.trackers.every((t) => !W.isWorkout(t)), 'no workout, so no workout branch runs')
})

/* ---- pace toward a goal on Home (D-30): the rows, kept.js and the challenge card ---- */

// Thursday 17 December 2026, local noon; a goal's dates as day stamps (noon
// UTC), read by their date part, so these hold in any zone. A date's words
// come from goalPace.js#dayText, the lines' own call.
const PACE = await import('../src/utils/goalPace.js')
const { dayStamp: stampOf } = await import('../src/utils/dates.js')
const { paceLine: challengePace } = await import('../src/utils/challengeView.js')
const { dayIso, phaseOf } = await import('../src/utils/groups.js')
const NOW_P = new Date(2026, 11, 17, 12)
const LATER_P = new Date(2027, 0, 5, 12)
const pday = (date, value) => ({ uri: `at://${PREVIEW_DID}/app.ethogram.entry/${date}`, value: { date, value } })
// Books: 3 before the plan, then 2 a month to August and 1 a month after: 23 by 10 Dec.
const BOOKS_P = [pday('2025-09-01', 3)]
for (let m = 1; m <= 12; m++) BOOKS_P.push(pday(`2026-${String(m).padStart(2, '0')}-10`, m <= 8 ? 2 : 1))
const booksGoalP = (over = {}) => ({
  type: 'reach',
  aggregation: 'sum',
  direction: 'increase',
  targetValue: 24,
  deadline: stampOf('2026-12-31'),
  startDate: stampOf('2026-01-01'),
  checkpoints: [{ value: 10, date: stampOf('2026-06-30') }, { value: 20, name: 'Almost there' }],
  ...over,
})
const booksP = (goal, over = {}) => ({
  uri: `at://${PREVIEW_DID}/app.ethogram.number/books`,
  substrate: 'number',
  value: { name: 'Books', inputMethod: 'value', unit: 'books', scale: 0, visibility: 'public', createdAt: '2025-06-01T10:00:00Z', goal, ...over },
})
// A journal: 8 notes in November, 4 in December, the last on the 16th.
const NOTES_P = []
for (let i = 1; i <= 8; i++) NOTES_P.push({ value: { date: `2026-11-${String(i * 3).padStart(2, '0')}`, value: 1 } })
for (const d of ['2026-12-02', '2026-12-04', '2026-12-08', '2026-12-16']) NOTES_P.push({ value: { date: d, value: 1 } })
const sketchesP = {
  uri: `at://${PREVIEW_DID}/app.ethogram.list/sketches`,
  substrate: 'list',
  value: {
    name: 'Sketches',
    inputMethod: 'note',
    visibility: 'public',
    createdAt: '2026-10-20T10:00:00Z',
    goal: { type: 'reach', basis: 'count', targetValue: 30, deadline: stampOf('2026-12-31'), startDate: stampOf('2026-11-01'), checkpoints: [{ value: 25 }, { value: 20, date: stampOf('2026-12-15') }, { value: 10, date: stampOf('2026-11-30') }] },
  },
}

check('pace on Home’s rows: after the reading, as Trackers’ row says it (trackerSubtitle)', () => {
  const t = booksP(booksGoalP())
  eq(H.trackerSubtitle(t, BOOKS_P, NOW_P, {}), '23 of 24 books · on pace', 'on pace, after the figure')
  eq(H.trackerSubtitle(t, BOOKS_P.slice(0, 9), NOW_P, {}), '19 of 24 books · 3 books behind the pace', 'behind, by a whole count')
  eq(H.trackerSubtitle(t, BOOKS_P, LATER_P, {}), `23 of 24 books · past ${PACE.dayText('2026-12-31', LATER_P)}`, 'past its date: the date alone, the row already prints the figure')
  eq(H.trackerSubtitle(t, [...BOOKS_P, pday('2026-12-14', 2)], NOW_P, {}), '25 of 24 books', 'met: no pace')
  eq(H.trackerSubtitle(booksP(booksGoalP({ deadline: undefined, checkpoints: undefined })), BOOKS_P, NOW_P, {}), '23 of 24 books', 'no date and no checkpoint: no plan, no pace')
  eq(H.trackerSubtitle(booksP(booksGoalP({ startDate: stampOf('2026-12-17'), checkpoints: undefined })), BOOKS_P, NOW_P, {}), '23 of 24 books', 'the plan’s first day says nothing (every plan is on pace then)')
  eq(H.trackerSubtitle(booksP(booksGoalP(), { visibility: 'unlisted' }), BOOKS_P, NOW_P, {}), '23 of 24 books · on pace · off your profile', 'the pace before who can see it')
  eq(H.trackerSubtitle(booksP(booksGoalP(), { visibility: 'unlisted' }), BOOKS_P, NOW_P, {}, { offProfile: false }), '23 of 24 books · on pace', 'the ledger’s footnote says the rest')
  // A journal's row is its week, so the pace names what is left when the date goes by.
  eq(H.trackerSubtitle(sketchesP, NOTES_P, NOW_P, {}), '1 note this week · on pace', 'a journal: its week, then the pace')
  eq(H.trackerSubtitle(sketchesP, NOTES_P.filter((n) => n.value.date !== '2026-12-16'), NOW_P, {}), '0 notes this week · 1 note behind the pace', 'one behind, in its own noun')
  eq(H.trackerSubtitle(sketchesP, NOTES_P, LATER_P, {}), `0 notes this week · 18 notes to go, past ${PACE.dayText('2026-12-31', LATER_P)}`, 'past: what is left, since the row doesn’t print the goal')
})

check('pace on Home’s rows waits for a private column’s parts', () => {
  const form = {
    uri: `at://${PREVIEW_DID}/app.ethogram.dataset/pushups`,
    substrate: 'dataset',
    value: {
      name: 'Push-ups',
      inputMethod: 'form',
      visibility: 'public',
      createdAt: '2026-01-01T10:00:00Z',
      fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0, unit: 'reps', visibility: 'private' }],
      goal: { type: 'reach', basis: 'field', key: 'reps', aggregation: 'sum', targetValue: 3000, deadline: stampOf('2026-12-31'), startDate: stampOf('2026-01-01') },
    },
  }
  const rows = []
  for (let m = 1; m <= 12; m++) rows.push({ uri: `at://${PREVIEW_DID}/app.ethogram.entry/r${m}`, rkey: `r${m}`, value: { date: `2026-${String(m).padStart(2, '0')}-05`, trackerKind: 'dataset', fields: [{ key: 'reps', value: 200 }] } })
  eq(H.trackerSubtitle(form, rows, NOW_P, {}), '0 sessions this week', 'the parts not said read: no pace, never a figure short')
  eq(H.trackerSubtitle(form, rows, NOW_P, { partsState: { read: false, reachable: false } }), '0 sessions this week', 'unavailable here: no pace')
  eq(H.trackerSubtitle(form, rows, NOW_P, { partsState: { read: true, reachable: true } }), '0 sessions this week · 476 reps behind the pace', 'read whole: the pace')
})

check('kept.js#paceFor: a total in all sets no day’s benchmark (D-30)', () => {
  const km = (goal, over = {}) => ({ uri: 'at://x/n', substrate: 'number', value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, goal, ...over } })
  eq(K.paceFor(km({ type: 'reach', aggregation: 'sum', targetValue: 240 })), null, 'a total in all: none')
  eq(K.paceFor(km({ type: 'reach', aggregation: 'sum', targetValue: 240, deadline: stampOf('2026-12-31') })), null, 'nor with a date to reach it by')
  eq(K.paceFor(km({ type: 'reach', aggregation: 'sum', targetValue: 3000 }, { inputMethod: 'counter', unit: 'push-ups', scale: 0 })), null, '“3,000 push-ups” in all: none')
  eq(K.paceFor({ substrate: 'time', value: { goal: { type: 'reach', aggregation: 'sum', targetValue: 360000 } } }), null, 'a time tracker’s hours in all: none')
  eq(K.paceFor(km({ type: 'reach', aggregation: 'sum', targetValue: 140, period: 'week', scope: 'current' })), 2, 'a weekly 14 km total: 2 a day (the week over 7)')
  eq(K.paceFor(km({ type: 'reach', aggregation: 'sum', targetValue: 140, cadence: { frequency: 'weekly' } })), 2, 'a weekly cadence spreads the same')
  eq(K.paceFor({ substrate: 'time', value: { goal: { type: 'reach', aggregation: 'sum', targetValue: 25200, period: 'week', scope: 'current' } } }), 3600, 'a time tracker’s 7h a week: an hour a day')
  eq(K.paceFor(km({ type: 'reach', aggregation: 'sum', targetValue: 300, period: 'month', scope: 'current' })), 1, 'a monthly 30 km: over 30 days')
  eq(K.paceFor(km({ type: 'reach', aggregation: 'sum', targetValue: 3650, period: 'year', scope: 'current' })), 1, 'a yearly 365 km: over 365 days')
  const journal = (goal) => ({ substrate: 'list', value: { inputMethod: 'note', goal } })
  eq(K.paceFor(journal({ type: 'reach', basis: 'count', targetValue: 30, deadline: stampOf('2027-01-31') })), null, 'a count in all ("30 notes by 31 Jan"): none, never 30 in a day')
  eq(K.paceFor(journal({ type: 'reach', basis: 'count', targetValue: 7, cadence: { frequency: 'weekly' } })), 1, 'a count spreads over its cadence as a total does: 7 notes a week is one a day')
  eq(K.paceFor({ substrate: 'game', value: { goal: { type: 'reach', basis: 'count', targetValue: 50 } } }), null, 'a game’s count of matches in all: none')
  eq(K.paceFor(km({ type: 'reach', aggregation: 'sum', targetValue: 55, period: 'day', scope: 'current' })), 5.5, 'a day’s total is the day’s')
  eq(K.paceFor(km({ type: 'reach', aggregation: 'latest', targetValue: 715 })), 71.5, 'a latest reading is its target')
  eq(K.paceFor(km({ type: 'limit', targetValue: 20, cadence: { frequency: 'daily' } })), 2, 'a limit’s cap, as before')
  eq(K.paceFor(km(undefined)), null, 'no goal')
})

check('the challenge card: its last day runs all day, and its pace names the target', () => {
  // Stored as noon UTC (groups.js#dayIso): it runs all of its last day by its
  // days (phaseOf, the card's), after that instant has gone by too.
  const runs = { name: 'December runs', substrate: 'dataset', goal: { type: 'reach', basis: 'count', targetValue: 20 }, template: { name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: W.workoutColumns('run') } }
  const last = { ...runs, startDate: dayIso('2026-12-01'), endDate: dayIso('2026-12-17') }
  const whole = { ...runs, startDate: dayIso('2026-12-01'), endDate: dayIso('2026-12-31') }
  const eve = new Date(2026, 11, 17, 20, 30)
  for (let h = 0; h < 24; h++) eq(phaseOf(last, new Date(2026, 11, 17, h, 30)), 'active', `its last day, at ${h}:30`)
  eq(phaseOf(last, new Date(2026, 11, 18, 0, 30)), 'ended', 'the day after')
  // The line under its name: the same words from midnight to midnight.
  const meta = (v, day, opts) => [...new Set(Array.from({ length: 24 }, (_, h) => H.challengeMeta(v, { now: new Date(2026, 11, day, h, 30), ...opts })))]
  eq(meta(last, 17), ['Challenge · Ends today'], 'its last day')
  eq(meta({ ...last, visibility: 'public' }, 16), ['Public challenge · 1 day left'], 'the day before')
  eq(meta(last, 5, { kind: 'group' }), ['Group challenge · 12 days left'], 'in a group')
  eq(meta(last, 5, { kind: 'circle' }), ['Circle challenge · 12 days left'], 'in a circle')
  eq(H.challengeMeta({ visibility: 'public' }), 'Public challenge', 'no last day')
  // Over the clocks going back (where they do), its days are still days.
  const over = { startDate: dayIso('2026-10-10'), endDate: dayIso('2026-11-20') }
  for (let h = 0; h < 24; h++) eq(H.challengeMeta(over, { now: new Date(2026, 9, 12, h, 30) }), 'Challenge · 39 days left', `12 October, at ${h}:30`)
  const byUri = { a: { uri: 'a', value: last }, b: { uri: 'b', value: whole } }
  const p = (uri, createdAt) => ({ rkey: uri, value: { challenge: uri, createdAt } })
  eq(H.pickChallenge([p('a', '1'), p('b', '2')], (u) => byUri[u], (v) => phaseOf(v, eve))?.challenge.uri, 'a', 'the rail shows the one ending today, the soonest')
  const st = (current, target = 20) => ({ type: 'reach', direction: 'increase', current, target, met: current >= target })
  eq(challengePace(last, st(15), phaseOf(last, eve), eve, { withTarget: true }), 'Behind the pace, 5 runs today reaches 20 runs.', 'its last day: what is left today, the target named in its sport’s nouns')
  eq(challengePace(last, st(15), 'ended', eve, { withTarget: true }), '', 'read as ended, it would have said nothing')
  eq(challengePace(whole, st(5), phaseOf(whole, NOW_P), NOW_P, { withTarget: true }), 'Behind the pace, 1 run a day reaches 20 runs.', 'behind: the rate, the target named')
  eq(challengePace(whole, st(5), phaseOf(whole, NOW_P), NOW_P), 'Behind the pace, 1 run a day gets you there.', 'the page’s own line leaves the target to the head')
  eq(challengePace(whole, st(12), phaseOf(whole, NOW_P), NOW_P, { withTarget: true }), 'On pace, 21 runs at this rate.', 'on pace: the projection, floored to whole runs')
  eq(challengePace(whole, st(20), phaseOf(whole, NOW_P), NOW_P, { withTarget: true }), '', 'met: nothing')
})

check('the rail’s own figure: nothing to read is no figure, not a 0', () => {
  const km = { fmt: (n) => n.toFixed(1), unit: 'km' }
  eq(H.ownFigure({ type: 'reach', current: 47.6, indeterminate: false }, km), '47.6 km')
  eq(H.ownFigure({ type: 'reach', current: 0, indeterminate: false }, km), '0.0 km', 'a read 0 is a 0')
  const days = boardFormat({ substrate: 'number', goal: { type: 'streak' } })
  eq([H.ownFigure({ type: 'streak', current: 1 }, days), H.ownFigure({ type: 'streak', current: 4 }, days)], ['1 day', '4 days'])
  eq(H.ownFigure({ type: 'none', current: null, indeterminate: false }, km), '', 'no goal, nothing logged in its days')
  eq(H.ownFigure({ type: 'range', current: null, indeterminate: true }, km), '', 'a range with nothing logged')
  eq([H.ownFigure(null, km), H.ownFigure({ stopped: { reason: 'private' }, current: 3 }, km)], ['', ''])
})

check('a thousand reads as a thousand where "." groups', () => {
  // In a process of its own, started in German: the device's language is asked for once a second, and its formatters are kept.
  const code = `
    const [H, K, R, { goalClause }, { goalPhrase }, { weekWindow }] = await Promise.all(['homeModel', 'kept', 'readings', 'goalText', 'friendsProfile', 'dates'].map((f) => import('./src/utils/' + f + '.js')))
    const steps = (goal, scale = 0) => ({ uri: 'at://me/app.ethogram.number/s', substrate: 'number', value: { name: 'Steps', inputMethod: 'value', unit: 'steps', scale, goal } })
    const weekly = { type: 'reach', aggregation: 'sum', targetValue: 1000, period: 'week', cadence: { frequency: 'weekly' } }
    const e = (date, value) => ({ value: { date, value } })
    const list = [e('2026-10-13', 1250), e('2026-10-19', 500)]
    const monday = new Date('2026-10-19T08:00')
    // A link preview's goal (pagePreview.js): its target groups as the locale does.
    const row = (goal, scale = 0) => ({ uri: 'at://them/app.ethogram.number/s', record: { name: 'Run', unit: 'km', scale, goal } })
    console.log(JSON.stringify([
      [R.fmtShort(1000), R.fmtShort(20, 1), R.fmtShort(1000, 1)],
      goalClause(steps(weekly)),
      H.newWeekReadings({ trackers: [steps(weekly)], entriesByTracker: { [steps(weekly).uri]: list }, now: monday }).map((x) => x.value),
      K.weekSummary(steps(weekly), [e('2026-10-13', 1250)], { window: weekWindow(new Date('2026-10-14T12:00'), new Date('2026-10-14T12:00')), now: new Date('2026-10-14T12:00') }),
      goalPhrase(row({ type: 'reach', aggregation: 'latest', targetValue: 1000 })),
      goalPhrase(row({ type: 'reach', aggregation: 'latest', targetValue: 100000 }, 1)),
      goalPhrase(row({ type: 'reach', basis: 'count', aggregation: 'latest', targetValue: 2000 })),
    ]))
  `
  const r = spawnSync(process.execPath, ['--input-type=module', '-e', code], { cwd: fileURLToPath(new URL('..', import.meta.url)), env: { ...process.env, LC_ALL: 'de_DE.UTF-8' }, timeout: 20000, encoding: 'utf8' })
  eq(r.stdout.trim(), JSON.stringify([['1.000', '20', '1000'], 'goal 1.000 steps a week', ['500 of 1.000 steps · last week 1.250'], '1.250 of 1.000 steps', '1.000 km a day', '10.000 km a day', '2.000 entries a day']), r.stderr)
})

check('a daily run of years counts each day by its own entries', () => {
  const now = new Date(2026, 9, 18, 20, 20)
  const day = (i) => dayKey(new Date(2026, 9, 18 - i, 12))
  const on = (n, per = 1, skip = null) => Array.from({ length: n }, (_, i) => n - 1 - i).filter((i) => i !== skip).flatMap((i) => Array.from({ length: per }, (_, k) => ({ rkey: `${i}-${k}`, value: { date: day(i), value: 1 } })))
  const t = (substrate, times) => ({ uri: 'at://me/t', substrate, value: { name: 'Stretch', inputMethod: 'toggle', goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: times } } } })
  const read = (tracker, entries) => K.weekSummary(tracker, entries, { window: weekWindow(now, now), now })
  eq(read(t('number', 1), on(1095)), '1095-day streak')
  eq(read(t('number', 1), on(1095, 1, 400)), '400-day streak', 'to the day missed')
  eq(read(t('number', 1), on(1095, 1, 0)), '1094-day streak', 'today still open')
  eq(read(t('number', 1), [...on(500), { value: { date: day(0), value: 0 } }]), '499-day streak', 'the last entry of a day wins')
  eq(read(t('list', 2), on(300, 2)), '300-day streak', 'two notes a day')
  eq(read(t('list', 2), on(300, 1)), '7 notes', 'one a day is none of them')
})

check('a daily run walks past a day the calendar skipped (Samoa, 30 December 2011)', () => {
  // In a process of its own with a limit, so a walk that never ends fails here rather than hanging the script.
  const code = `
    const { habitStreak } = await import('./src/utils/metrics.js')
    const K = await import('./src/utils/kept.js')
    const now = new Date(2012, 0, 5, 12)
    const on = (days) => days.map((date) => ({ value: { date, value: 1 } }))
    const jan = ['2012-01-05', '2012-01-04', '2012-01-03', '2012-01-02', '2012-01-01', '2011-12-31']
    const run = [...jan, '2011-12-29', '2011-12-28']
    const gap = [...jan, '2011-12-20', '2011-12-19', '2011-12-18']
    const t = { substrate: 'number', value: { name: 'Swim', inputMethod: 'toggle', goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } } } }
    const window = { start: new Date(2012, 0, 2), end: new Date(2012, 0, 9) }
    const read = (days) => [habitStreak(on(days), 'daily', 1, now), K.weekSummary(t, on(days), { window, now })]
    console.log(JSON.stringify([read(run), read(gap)]))
  `
  const r = spawnSync(process.execPath, ['--input-type=module', '-e', code], { cwd: fileURLToPath(new URL('..', import.meta.url)), env: { ...process.env, TZ: 'Pacific/Apia' }, timeout: 20000, encoding: 'utf8' })
  ok(!r.error, `it ends (${r.error?.code})`)
  eq(r.stdout.trim(), JSON.stringify([[8, '8-day streak'], [6, '6-day streak']]), r.stderr)
})

const { watchMinute } = await import('../src/hooks/useMinute.js')
check('the minute is read again as the page is seen after a sleep, or in another time zone', () => {
  const real = { Date: globalThis.Date, setInterval: globalThis.setInterval, clearInterval: globalThis.clearInterval, setTimeout: globalThis.setTimeout, clearTimeout: globalThis.clearTimeout, document: globalThis.document, TZ: process.env.TZ }
  // A clock that is set, timers that are kept and run only when asked, and a page that is shown.
  let at = 0
  const timers = new Map()
  const shown = new Set()
  const hold = (fn, ms) => timers.set(timers.size + 1, { fn, ms }) && timers.size
  const drop = (id) => timers.has(id) && timers.set(id, null)
  const live = () => [...timers.values()].filter(Boolean)
  const show = (state = 'visible') => {
    globalThis.document.visibilityState = state
    for (const l of shown) l()
  }
  try {
    process.env.TZ = 'Europe/London'
    at = new real.Date(2026, 9, 16, 20, 20, 10).getTime()
    globalThis.Date = class extends real.Date {
      constructor(...a) {
        super(...(a.length ? a : [at]))
      }
    }
    Object.assign(globalThis, { setInterval: hold, setTimeout: hold, clearInterval: drop, clearTimeout: drop })
    globalThis.document = { visibilityState: 'visible', addEventListener: (_, l) => shown.add(l), removeEventListener: (_, l) => shown.delete(l) }
    const said = []
    const end = watchMinute((d) => said.push(`${dayKey(d)} ${d.getHours()}:${d.getMinutes()}`))
    const midnight = () => live().find((t) => t.ms !== 60_000)?.ms
    at += 20_000
    show()
    eq(said, [], 'looked away from for a moment')
    at += 11 * 3600_000
    show('hidden')
    eq(said, [], 'not while it is hidden')
    show()
    eq(said, ['2026-10-17 7:20'], 'eleven hours asleep')
    eq([live().length, midnight()], [2, (16 * 60 + 40) * 60_000 - 30_000], 'one interval, and one timer to the midnight to come')
    process.env.TZ = 'Pacific/Kiritimati'
    show()
    eq(said.slice(1), ['2026-10-17 20:20'], 'the same moment, in another time zone')
    show()
    eq(said.length, 2, 'read once')
    at += 60_000
    live().find((t) => t.ms === 60_000).fn()
    show()
    eq(said.slice(2), ['2026-10-17 20:21'], 'the minute had just been read')
    end()
    eq([live().length, shown.size], [0, 0], 'nothing left running')
  } finally {
    Object.assign(globalThis, { Date: real.Date, setInterval: real.setInterval, clearInterval: real.clearInterval, setTimeout: real.setTimeout, clearTimeout: real.clearTimeout, document: real.document })
    if (real.document === undefined) delete globalThis.document
    if (real.TZ === undefined) delete process.env.TZ
    else process.env.TZ = real.TZ
  }
})

console.log(`check-home: ${passed} passed, ${failed} failed`)
if (failed) process.exit(1)
