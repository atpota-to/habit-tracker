// Made-up people and a year of their records, for check-leveling.mjs (the
// device's count against the SQL view's) and scripts/leveling/simulate.mjs
// (what a set of weights comes to over a year). Deterministic: no clock, no
// Math.random.
//
// Each person is `{ name, did, records }`; a record is `{ coll, rkey, uri, day,
// value, space }`, `day` the day of the year (0 to 364) it was written on.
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

/** A record's value on `day`: a project's steps are done from their `doneDay` on. */
export function valueOn(r, day = DAYS - 1) {
  if (!r.value.milestones) return r.value
  return { ...r.value, milestones: r.value.milestones.map(({ doneDay, ...m }) => (doneDay <= day ? { ...m, done: true } : m)) }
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

export const people = () =>
  Object.entries(PEOPLE).map(([name, fill], i) => {
    const p = new Person(name, 7 + i)
    fill(p)
    return p
  })
