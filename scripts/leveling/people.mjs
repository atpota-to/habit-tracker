// Made-up people and a year of their records, for check-leveling.mjs (the
// device's count against the SQL view's) and scripts/leveling/simulate.mjs
// (what a set of weights comes to over a year). Deterministic: no clock, no
// Math.random.
//
// Each person is `{ name, did, records }`; a record is `{ coll, rkey, uri, day,
// value, space }`, `day` the day of the year (0 to 364) it was written on.
import { completionSnapshot } from '../../src/utils/completions.js'
import { reachedChanges } from '../../src/utils/reached.js'

export const NS = 'app.ethogram.'
export const DAYS = 365
const DAY = 864e5
const START = new Date(2026, 0, 1, 12)
export const momentOf = (day) => new Date(START.getFullYear(), 0, 1 + day, 12)
export const dayKeyOf = (day) => {
  const d = momentOf(day)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const MANY_A_DAY = ['time', 'list', 'dataset', 'game']
const LIST_OF = { folder: 'folders', challenge: 'challenges', challengeParticipant: 'participations', follow: 'follows', like: 'likes', dashboard: 'dashboards' }

class Person {
  constructor(name, seed) {
    this.name = name
    this.did = `did:plc:${name.toLowerCase().replace(/[^a-z]/g, '').padEnd(24, 'x').slice(0, 24)}`
    this.records = []
    this.seed = seed
    this.checkins = []
  }
  chance(p) {
    this.seed = (this.seed * 1103515245 + 12345) % 2147483648
    return this.seed / 2147483648 < p
  }
  put(coll, value, day, { space = false, rkey = `r${this.records.length}` } = {}) {
    const home = space ? `at:space/${this.did}/${NS}personal/self/${this.did}/` : `at://${this.did}/`
    const rec = { coll, rkey, uri: `${home}${NS}${coll}/${rkey}`, day, space, value: { $type: NS + coll, createdAt: new Date(START.getTime() + day * DAY).toISOString(), ...value } }
    this.records.push(rec)
    return rec
  }
  tracker(sub, name, extra = {}, { day = 0, space = false } = {}) {
    return this.put(sub, { name, ...(space ? {} : { visibility: 'public' }), ...extra }, day, { space })
  }
  /** A log for `day`, written that day unless `on` says when. */
  log(t, day, extra = {}, on = day) {
    const rkey = MANY_A_DAY.includes(t.coll) ? undefined : `${t.rkey}-${dayKeyOf(day)}`
    return this.put('entry', { tracker: t.uri, trackerKind: t.coll, date: dayKeyOf(day), value: 1, ...extra }, on, { space: t.space, rkey })
  }
  /** A finished occurrence of a daily check-in. */
  checkin(id, day) {
    if (!this.checkins.some((c) => c.id === id)) this.checkins.push({ id, name: id, trackers: [], schedule: { kind: 'times', count: 1 } })
    const at = momentOf(day).toISOString()
    return this.put('checkin', { checkin: id, date: dayKeyOf(day), n: 1, startedAt: at, finishedAt: at }, day, { rkey: `${id}-${dayKeyOf(day)}-1` })
  }
}

/** The store's shape of what they had written by the end of `day`. */
export function stateOf(person, day = DAYS - 1) {
  const s = { trackers: [], entriesByTracker: {}, folders: [], challenges: [], participations: [], follows: [], likes: [], dashboards: [], checkins: { value: { checkins: person.checkins } }, checkinRecords: [], now: momentOf(day) }
  for (const r of person.records) {
    if (r.day > day) continue
    if (r.coll === 'entry') (s.entriesByTracker[r.value.tracker] ||= []).push(r)
    else if (r.coll === 'checkin') s.checkinRecords.push(r)
    else if (SUBSTRATES.includes(r.coll)) s.trackers.push({ ...r, substrate: r.coll, collection: NS + r.coll, value: valueOn(r, day) })
    else s[LIST_OF[r.coll]].push(r)
  }
  return s
}

/**
 * A record's value on `day`: a project's steps are done from their `doneDay`
 * on, and what it reached is there from the day it was.
 */
export function valueOn(r, day = DAYS - 1) {
  let value = r.value
  if (r.reached?.length) {
    const reached = r.reached.filter((x) => x.day <= day).map(({ day: _day, ...x }) => x)
    if (reached.length) value = { ...value, reached }
  }
  if (!Array.isArray(value.milestones) || !value.milestones.some((m) => m?.doneDay != null)) return value
  return { ...value, milestones: value.milestones.map(({ doneDay, ...m }) => (doneDay <= day ? { ...m, done: true, doneAt: momentOf(doneDay).toISOString() } : m)) }
}

/** Walks the year as the app does, writing down what each tracker reaches (utils/reached.js). */
function reach(p) {
  const mine = p.records.filter((r) => r.coll === 'project' || r.value.goal?.type === 'reach')
  if (!mine.length) return
  const on = new Set([0, ...p.records.flatMap((r) => [r.day, ...(Array.isArray(r.value.milestones) ? r.value.milestones : []).map((m) => m?.doneDay)])])
  let before = null
  for (const d of [...on].filter((x) => x >= 0).sort((a, b) => a - b)) {
    const s = stateOf(p, d)
    const next = completionSnapshot(s.trackers, s.entriesByTracker, { prev: before, now: s.now })
    for (const c of reachedChanges(before, next, s.trackers, s.entriesByTracker, s.now)) {
      const r = mine.find((x) => x.uri === c.uri)
      const had = r.reached || []
      r.reached = c.reached.map((x) => had.find((h) => h.at === x.at && h.kind === x.kind && h.value === x.value) || { ...x, day: d })
    }
    before = next
  }
}

const DAILY = { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } }
const days = (f) => {
  for (let d = 0; d < DAYS; d++) f(d)
}
const RUN_DAYS = [1, 3, 5, 6]
const run = { entryMode: 'workout', sport: 'run', fields: [] }

const PEOPLE = {
  'One habit, every day': (p) => {
    const t = p.tracker('number', 'Meditate', { inputMethod: 'toggle', goal: DAILY })
    days((d) => p.log(t, d))
  },
  'Three habits, 70% of days': (p) => {
    const ts = [1, 2, 3].map((i) => p.tracker('number', `Habit ${i}`, { inputMethod: 'toggle', goal: DAILY }))
    days((d) => ts.forEach((t) => p.chance(0.7) && p.log(t, d)))
  },
  'Three habits in a check-in': (p) => {
    const ts = [1, 2, 3].map((i) => p.tracker('number', `Habit ${i}`, { inputMethod: 'toggle', goal: DAILY }))
    days((d) => {
      if (!p.chance(0.85)) return
      ts.forEach((t) => p.chance(0.8) && p.log(t, d))
      p.checkin('evening', d)
    })
  },
  'Twelve daily toggles': (p) => {
    const ts = [...Array(12)].map((_, i) => p.tracker('number', `Toggle ${i}`, { inputMethod: 'toggle' }))
    days((d) => ts.forEach((t) => p.chance(0.85) && p.log(t, d)))
  },
  'Journal, every day': (p) => {
    const t = p.tracker('list', 'Journal', { inputMethod: 'note', goal: DAILY })
    days((d) => p.log(t, d, { note: 'A page.' }))
  },
  'Runs by hand, 4 a week': (p) => {
    const t = p.tracker('dataset', 'Running', { ...run, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } })
    days((d) => RUN_DAYS.includes(d % 7) && p.log(t, d, { value: undefined, fields: [] }))
  },
  'Runs imported, 4 a week': (p) => {
    const t = p.tracker('dataset', 'Running', run)
    days((d) => RUN_DAYS.includes(d % 7) && p.log(t, d, { value: undefined, fields: [], auto: true }))
  },
  'Deep work, 4 sessions a weekday': (p) => {
    const t = p.tracker('time', 'Deep work', { categories: ['Work'], goal: DAILY })
    days((d) => d % 7 < 5 && [1, 2, 3, 4].forEach(() => p.log(t, d, { value: 2700, choice: 'Work' })))
  },
  '24 books through Bookhive': (p) => {
    const t = p.tracker('number', 'Books', { inputMethod: 'counter', connection: { collection: 'buzz.bookhive.book', metric: 'count' }, goal: { type: 'reach', aggregation: 'sum', targetValue: 24 } })
    days((d) => d % 15 === 14 && p.log(t, d, { auto: true }))
  },
  '24 books by hand, a goal and checkpoints': (p) => {
    const goal = { type: 'reach', aggregation: 'sum', targetValue: 24, checkpoints: [6, 12, 18].map((value) => ({ value })) }
    const t = p.tracker('number', 'Books read', { inputMethod: 'counter', goal })
    days((d) => d % 14 === 13 && p.log(t, d))
  },
  'Gym twice a week': (p) => {
    const t = p.tracker('number', 'Gym', { inputMethod: 'toggle', goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 2 } } })
    days((d) => [1, 4].includes(d % 7) && p.log(t, d))
  },
  'A 12-step project': (p) => {
    p.tracker('project', 'Novel', { milestones: [...Array(12)].map((_, i) => ({ id: `s${i}`, title: `Chapter ${i + 1}`, doneDay: (i + 1) * 30 })) })
  },
  'Three private trackers and one follow': (p) => {
    const ts = [1, 2, 3].map((i) => p.tracker('number', `Private ${i}`, { inputMethod: 'toggle', goal: DAILY }, { space: true }))
    days((d) => ts.forEach((t) => p.chance(0.7) && p.log(t, d)))
    p.put('follow', { subject: 'did:plc:someone' }, 200)
  },
  'Mostly likes and follows': (p) => {
    const t = p.tracker('number', 'Walk', { inputMethod: 'toggle' })
    days((d) => {
      if (d % 7 === 0) p.log(t, d)
      if (d < 40) p.put('follow', { subject: `did:plc:friend${d}` }, d)
      if (d % 2 === 0) p.put('like', { subject: `at://did:plc:friend/${NS}entry/${d}` }, d)
    })
  },
  'Farming, all on day one': (p) => {
    for (let i = 0; i < 100; i++) p.log(p.tracker('number', `Junk ${i}`, { inputMethod: 'toggle' }), 0)
    for (let i = 0; i < 200; i++) {
      p.put('follow', { subject: `did:plc:any${i}` }, 0)
      p.put('like', { subject: `at://did:plc:any/${NS}entry/${i}` }, 0)
    }
  },
  'A year filled in on day one': (p) => {
    const t = p.tracker('number', 'Backdated', { inputMethod: 'toggle' })
    days((d) => p.log(t, d - DAYS + 1, {}, 0))
  },
}

/**
 * People made for the edges of the rules, for the comparison with the SQL
 * alone: a year of any of them would say nothing.
 */
const EDGES = {
  'Late, early and on the line': (p) => {
    const t = p.tracker('number', 'Late', {})
    for (const [day, on] of [[100, 107], [101, 109], [102, 101], [103, 101], [104, 104], [150, 157], [151, 158], [152, 159], [153, 161]]) p.log(t, day, {}, on)
    // Written on the same UTC day whatever the clock beside it says.
    p.log(t, 200, { createdAt: `${dayKeyOf(207)}T23:30:00-05:00` })
    p.log(t, 210, { createdAt: `${dayKeyOf(217)}T23:30:00Z` })
    p.log(t, 220, { createdAt: `${dayKeyOf(219)}T01:00:00+02:00` })
  },
  'By hand and by an app on one day': (p) => {
    const ts = [1, 2, 3, 4, 5, 6].map((i) => p.tracker(i < 4 ? 'dataset' : 'number', `T${i}`, {}))
    days((d) => ts.forEach((t, i) => p.chance(0.6) && p.log(t, d, { auto: p.chance(0.5), backfill: i === 5 && p.chance(0.5) })))
    // Both on one tracker: by hand.
    for (const auto of [true, false, true]) p.log(ts[0], 3, { auto })
  },
  'Weeks of three, four and seven': (p) => {
    const t = p.tracker('number', 'Weeks', {})
    // Day 4 is Monday 5 January: three days, then five, seven and five.
    for (const d of [4, 5, 10, 11, 12, 13, 14, 17, 18, 19, 20, 21, 22, 23, 24, 25, 28, 29, 30, 31]) p.log(t, d)
  },
  'More than counts of everything': (p) => {
    for (let i = 0; i < 12; i++) p.put('folder', { name: `Area ${i}`, members: [] }, i)
    for (let i = 0; i < 7; i++) p.put('challenge', { name: `Challenge ${i}`, substrate: 'number', visibility: 'public' }, i)
    for (let i = 0; i < 13; i++) p.put('challengeParticipant', { challenge: `at://did:plc:someone/${NS}challenge/${i}`, tracker: `at://did:plc:me/${NS}number/${i}` }, i)
    for (let i = 0; i < 25; i++) p.put('follow', { subject: `did:plc:any${i}` }, i)
    for (let i = 0; i < 130; i++) p.put('like', { subject: `at://did:plc:any/${NS}entry/${i}` }, i)
  },
  'Steps in a hurry, and odd ones': (p) => {
    const step = (id, extra) => ({ id, title: id, done: true, ...extra })
    const at = (day, hour = '12') => `${dayKeyOf(day)}T${hour}:00:00.000Z`
    p.tracker('project', 'A', { milestones: [...Array(8)].map((_, i) => step(`a${i}`, { doneAt: at(10, `0${i}`) })) })
    p.tracker('project', 'B', { milestones: [step('b1', { doneAt: at(10) }), step('b2', { doneAt: at(11) }), ...[1, 2, 3, 4, 5].map((i) => step(`u${i}`, {}))] })
    p.tracker('project', 'C', { milestones: [step('c1', { done: 'banana' }), step('c2', { done: 1 }), step('c3', { doneAt: at(12), trackerUri: `at://did:plc:me/${NS}number/x` }), { id: 'c4', title: 'Open' }, null, 'text', step('c5', { doneAt: 'whenever' })] })
    p.tracker('project', 'D', { milestones: 'none' })
  },
  'Goals in a hurry, and odd ones': (p) => {
    const at = (month, day = '10') => `2026-0${month}-${day}T12:00:00.000Z`
    const got = (kind, when, extra) => ({ kind, at: when, value: 1, ...extra })
    // Five trackers in one month: only three of them earn.
    for (const i of [1, 2, 3, 4, 5]) p.tracker('number', `Goal ${i}`, { reached: [got('goal', at(3, `0${i}`))] })
    // The best a tracker has each month, and the best of the month's trackers.
    p.tracker('number', 'Steps up', { reached: [got('checkpoint', at(4)), got('checkpoint', at(4, '20')), got('goal', at(4, '30')), got('checkpoint', at(5))] })
    p.tracker('project', 'Shed', { milestones: [], reached: [got('project', at(5)), got('project', at(5, '11'))] })
    for (const i of [1, 2, 3]) p.tracker('list', `Small ${i}`, { reached: [got('checkpoint', at(5)), got('checkpoint', at(6))] })
    // The turn of a month, by the moment it was written in UTC.
    p.tracker('time', 'Edge', { reached: [got('goal', '2026-07-31T23:59:59.000Z'), got('goal', '2026-08-01T00:00:00.000Z')] })
    // Not something reached, or with no day to it.
    p.tracker('game', 'Odd', { reached: [null, 'goal', 7, [], {}, got('streak', at(9)), got('goal', undefined), got('checkpoint', 20260901), got('goal', null)] })
    p.tracker('dataset', 'None', { reached: 'goal' })
    p.tracker('dataset', 'One thing', { reached: got('goal', at(9)) })
  },
}

const made = (all, seed) =>
  Object.entries(all).map(([name, fill], i) => {
    const p = new Person(name, seed + i)
    fill(p)
    return p
  })
export const edgePeople = () => made(EDGES, 70)
export const people = () => {
  const all = made(PEOPLE, 7)
  all.forEach(reach)
  return all
}
