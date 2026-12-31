/**
 * check-reached: what a tracker writes down as reached (utils/reached.js,
 * D-44): goals that build over time, their checkpoints and finished projects.
 *
 *   node scripts/check-reached.mjs     → exits 0, prints a line per check
 *
 * Each case logs into a made-up tracker and asks, as app/effects/GoalWatcher.jsx
 * does, what changed since the last look. That the store keeps the list, and a
 * copy doesn't, is check-tracker-models; what it earns is check-leveling.
 */
process.env.TZ = 'Europe/London'

const { completionSnapshot } = await import('../src/utils/completions.js')
const { canWriteReached, reachedChanges, reachedOf } = await import('../src/utils/reached.js')
const { startAgainGoal } = await import('../src/utils/goalPace.js')
const { addDays } = await import('../src/utils/goalPace.js')
const { checkinXp, deriveLeveling, XP } = await import('../src/utils/leveling.js')
const { templateFromTracker } = await import('../src/utils/challenge.js')

let passed = 0
let failed = 0
function check(name, fn) {
  try {
    fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
const eq = (a, b, msg = '') => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg ? `${msg}: ` : ''}expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
}

const TODAY = '2026-06-10'
const at = (day, hour = '12') => new Date(`${day}T${hour}:00:00`)

/** A device: some trackers, their logs, and a look after each change. */
function device(...trackers) {
  const d = { trackers, entries: {}, last: null, today: TODAY }
  let n = 0
  d.look = () => {
    const now = at(d.today)
    const next = completionSnapshot(d.trackers, d.entries, { prev: d.last, now })
    const changes = reachedChanges(d.last, next, d.trackers, d.entries, now)
    for (const c of changes) d.edit(c.uri, { reached: c.reached })
    d.last = next
    return changes.length
  }
  d.edit = (uri, patch) => {
    d.trackers = d.trackers.map((t) => (t.uri === uri ? { ...t, value: { ...t.value, ...patch } } : t))
  }
  d.log = (value = 1, extra = {}, t = d.trackers[0]) => {
    const e = { rkey: `e${n++}`, value: { date: d.today, value, createdAt: at(d.today).toISOString(), ...extra } }
    d.entries = { ...d.entries, [t.uri]: [...(d.entries[t.uri] || []), e] }
    d.look()
    return e
  }
  d.drop = (e, t = d.trackers[0]) => {
    d.entries = { ...d.entries, [t.uri]: d.entries[t.uri].filter((x) => x !== e) }
    d.look()
  }
  d.said = (i = 0) => reachedOf(d.trackers[i]).map((r) => [r.kind, r.value])
  d.look()
  return d
}
const tracker = (value, substrate = 'number', id = 't') => ({ uri: `at://did:plc:me/app.ethogram.${substrate}/${id}`, substrate, value: { name: 'T', inputMethod: substrate === 'number' ? 'value' : undefined, createdAt: '2026-01-01T12:00:00.000Z', ...value } })
const total = (targetValue, more = {}) => ({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue, ...more })

check('a total reached is written once, with its figure and the moment', () => {
  const d = device(tracker({ goal: total(30), scale: 1 }))
  d.log(20)
  eq(d.said(), [], 'not there yet')
  d.log(10, { date: '2026-06-09' })
  eq(reachedOf(d.trackers[0]), [{ kind: 'goal', value: 30, at: at(TODAY).toISOString() }])
  d.log(50)
  eq(d.said(), [['goal', 30]], 'and not again')
})
check('nothing is new at the first look', () => {
  const d = device(tracker({ goal: total(1) }))
  d.last = null
  d.entries = { [d.trackers[0].uri]: [{ rkey: 'a', value: { date: TODAY, value: 5 } }] }
  eq([d.look(), d.said()], [0, []])
})
check('a target raised, or a plan begun again, is another goal; the first stays', () => {
  const by = { startDate: '2026-06-01T12:00:00.000Z', deadline: '2026-06-30T12:00:00.000Z' }
  const d = device(tracker({ goal: total(3, by) }))
  d.log(3)
  d.edit(d.trackers[0].uri, { goal: total(5, by) })
  d.look()
  eq(d.said(), [['goal', 3]], 'raising it takes nothing back')
  d.log(2, { date: '2026-06-09' })
  eq(d.said(), [['goal', 3], ['goal', 5]])
  d.edit(d.trackers[0].uri, { goal: startAgainGoal(d.trackers[0], at(TODAY)) })
  d.look()
  d.today = '2026-06-20'
  d.log(5)
  eq(d.said(), [['goal', 3], ['goal', 5], ['goal', 5]], 'started again')
  eq(reachedOf(d.trackers[0]).map((r) => (r.startDate || '').slice(0, 10)), ['2026-06-01', '2026-06-01', TODAY], 'told apart by its start')
})
check('a goal met by editing it is not reached', () => {
  const d = device(tracker({ goal: total(10) }))
  d.log(4)
  d.edit(d.trackers[0].uri, { goal: total(4) })
  eq([d.look(), d.said()], [0, []], 'the target lowered')
  d.edit(d.trackers[0].uri, { goal: total(2) })
  eq([d.look(), d.said()], [0, []])
})
check('every checkpoint passed at once, by name', () => {
  const goal = total(24, { startDate: '2026-01-01T12:00:00.000Z', deadline: '2026-12-31T12:00:00.000Z', checkpoints: [{ value: 6, name: 'Spring' }, { value: 12, date: '2026-06-30T12:00:00.000Z' }, { value: 18 }] })
  const d = device(tracker({ goal, inputMethod: 'counter' }))
  d.log(13)
  eq(d.said(), [['checkpoint', 6], ['checkpoint', 12]])
  eq(reachedOf(d.trackers[0])[0], { kind: 'checkpoint', value: 6, startDate: goal.startDate, name: 'Spring', at: at(TODAY).toISOString() })
  d.today = addDays(TODAY, 1)
  d.log(11)
  eq(d.said(), [['checkpoint', 6], ['checkpoint', 12], ['goal', 24], ['checkpoint', 18]])
})
check('a figure in another scale is stored as the goal has it', () => {
  const d = device(tracker({ goal: total(20000, { startDate: '2026-06-01T12:00:00.000Z', deadline: '2026-07-01T12:00:00.000Z', checkpoints: [{ value: 5500 }] }), scale: 3 }))
  d.log(5500)
  eq(d.said(), [['checkpoint', 5500]])
})
check('taken back the same day it comes off; after that it stays', () => {
  const d = device(tracker({ goal: total(3) }))
  d.drop(d.log(3))
  eq(d.said(), [], 'an Undo')
  const e = d.log(3)
  d.today = addDays(TODAY, 1)
  d.drop(e)
  eq(d.said(), [['goal', 3]], 'the log deleted the next day')
  d.log(3)
  eq(d.said(), [['goal', 3]], 'and reaching it again is the same goal')
})
check('the log that reached it must be one that counts', () => {
  const reach = (extra) => {
    const d = device(tracker({ goal: total(3) }))
    d.log(3, extra)
    return d.said().length
  }
  eq(reach({}), 1)
  eq(reach({ date: '2026-06-03' }), 1, 'a week late')
  eq(reach({ date: '2026-06-02' }), 0, 'more than a week')
  eq(reach({ date: '2026-02-01', backfill: true, auto: true }), 0, 'imported history')
  eq(reach({ backfill: true, auto: true }), 0, 'and today’s import')
  eq(reach({ auto: true }), 1, 'another app’s own')
})
check('only a goal that builds up: not a day’s, a streak, an average, a range or a limit', () => {
  const goals = [
    { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } },
    { type: 'reach', aggregation: 'mean', direction: 'increase', targetValue: 1 },
    total(1, { scope: 'current', cadence: { frequency: 'weekly', timesPerPeriod: 1 } }),
    { type: 'range', min: 0, max: 9 },
    { type: 'limit', direction: 'decrease', targetValue: 9 },
  ]
  for (const goal of goals) {
    const d = device(tracker({ goal }))
    d.log(1)
    eq([d.said(), canWriteReached(d.trackers[0])], [[], false], goal.type)
  }
  const water = device(tracker({ goal: { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily', timesPerPeriod: 1 } }, inputMethod: 'counter' }))
  water.log(8)
  eq(water.said(), [], 'eight glasses a day')
})
check('a reading that comes down, a count of pages, hours', () => {
  const weight = device(tracker({ goal: { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 700 }, scale: 1 }))
  weight.log(720, { date: '2026-06-09' })
  weight.log(700)
  eq(weight.said(), [['goal', 700]])
  const pages = device(tracker({ goal: { type: 'reach', basis: 'count', aggregation: 'sum', direction: 'increase', targetValue: 2 }, inputMethod: 'note' }, 'list'))
  pages.log()
  pages.log()
  eq(pages.said(), [['goal', 2]])
  const hours = device(tracker({ goal: total(7200), inputMethod: 'clock' }, 'time'))
  hours.log(3600)
  hours.log(3600)
  eq(hours.said(), [['goal', 7200]])
  const run = device(tracker({ inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: [{ key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 }], goal: total(3600, { basis: 'field', key: 'moving' }) }, 'dataset'))
  run.log(undefined, { fields: [{ key: 'moving', value: 3600 }] })
  eq(run.said(), [['goal', 3600]], 'a run’s moving time, which has no pace')
})
const steps = (...done) => done.map((x, i) => ({ id: `s${i}`, title: `S${i}`, ...(typeof x === 'string' ? { trackerUri: x } : { done: x }) }))
check('a project with every step done, and again once it has more', () => {
  const d = device(tracker({ milestones: steps(true, false) }, 'project'))
  const uri = d.trackers[0].uri
  const now = (...done) => {
    d.edit(uri, { milestones: steps(...done) })
    d.look()
    return d.said()
  }
  eq(now(true, true), [['project', 2]])
  eq(now(true, false), [], 'a step unticked the same day')
  eq(now(true, true), [['project', 2]])
  d.today = addDays(TODAY, 3)
  eq(now(true, true, false), [['project', 2]], 'a step added later')
  eq(now(true, true, true), [['project', 2], ['project', 3]])
})
check('never one that reads a private column, nor a project linked to it', () => {
  const field = (visibility) => ({ key: 'kg', label: 'Weight', type: 'number', scale: 0, ...(visibility ? { visibility } : {}) })
  const form = (visibility) => tracker({ inputMethod: 'form', fields: [field(visibility)], goal: total(10, { basis: 'field', key: 'kg' }) }, 'dataset', 'form')
  const run = (visibility) => {
    const t = form(visibility)
    const d = device(t, tracker({ milestones: steps(true, t.uri) }, 'project', 'p'))
    d.log(undefined, { fields: [{ key: 'kg', value: 10 }] })
    return [d.said(0), d.said(1)]
  }
  eq(run(), [[['goal', 10]], [['project', 2]]])
  eq(run('unlisted'), [[['goal', 10]], [['project', 2]]], 'off your profile is still a public record')
  eq(run('private'), [[], []])
})
check('a full list takes no more', () => {
  const d = device(tracker({ goal: total(3), reached: Array.from({ length: 500 }, (_, i) => ({ kind: 'goal', value: 100 + i, at: '2026-01-01T12:00:00.000Z' })) }))
  d.log(3)
  eq(d.said().length, 500)
})
check('a challenge’s template never carries it', () => {
  const t = tracker({ goal: total(3), reached: [{ kind: 'goal', value: 3, at: '2026-01-01T12:00:00.000Z' }] })
  eq(JSON.stringify(templateFromTracker(t)).includes('reached'), false)
})

// ---------------------------------------------------------------- a check-in's XP
check('what a check-in earned: its answers and what they reached, not what was there before', () => {
  const [a, b] = [tracker({ goal: total(3) }, 'number', 'a'), tracker({}, 'number', 'b')]
  const d = device(a, b)
  const early = d.log(1, {}, b)
  const began = '2026-06-10T18:00:00.000Z'
  const evening = { createdAt: '2026-06-10T18:05:00.000Z' }
  const e = d.log(3, evening, d.trackers[0])
  d.edit(a.uri, { reached: [{ ...reachedOf(d.trackers[0])[0], at: evening.createdAt }] })
  const state = { trackers: d.trackers, entriesByTracker: d.entries, now: at(TODAY) }
  const earned = (over = {}) => checkinXp(state, { uris: [a.uri], rkeys: [e.rkey], since: began, ...over })
  eq(earned(), XP.day[1] + XP.goal, 'the day’s second tracker, and its goal')
  eq(earned({ uris: [a.uri, b.uri], rkeys: [e.rkey, early.rkey] }), XP.day[1] + XP.goal, 'logged before it began')
  eq(earned({ uris: [], rkeys: [] }), 0, 'nothing answered')
  const night = { rkey: 'late', value: { date: TODAY, value: 1, createdAt: '2026-06-10T21:00:00.000Z' } }
  const c = tracker({}, 'number', 'c')
  const after = { ...state, trackers: [...state.trackers, c], entriesByTracker: { [a.uri]: [e], [b.uri]: [], [c.uri]: [night] } }
  const morning = (until) => checkinXp(after, { uris: [a.uri], rkeys: [e.rkey], since: began, until })
  eq([morning('2026-06-10T18:30:00.000Z'), morning(null)], [XP.day[0] + XP.goal, XP.day[1] + XP.goal], 'a log made after it takes nothing from it')
  eq(earned({ until: '2026-06-10T18:01:00.000Z' }), XP.day[1] + XP.goal, 'an answer changed after it ended is still its own')
  eq(earned({ uris: [a.uri, b.uri], rkeys: [e.rkey, early.rkey], since: null }), XP.day[0] + XP.day[1], 'with no start, its answers alone')
  eq(deriveLeveling(state).xp - earned(), deriveLeveling({ ...state, trackers: [{ ...a }, b], entriesByTracker: { [b.uri]: [early] } }).xp, 'the rest is what there was')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
