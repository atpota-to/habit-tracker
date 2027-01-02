// The ideas catalogue and what an idea says of itself (D-60): a goal for the
// year (src/utils/yearGoal.js), a preset's goal as a record stores it
// (src/utils/presetGoal.js), the few words under a chip
// (src/utils/presetNotes.js), the line where a tracker is set up and the
// ideas New tracker lists under a kind (src/utils/trackerForm.js), and the
// catalogue itself (src/constants/onboardingPresets.js). Every expected
// figure is worked out here by hand, in the comment beside it.
//
// What else reads the catalogue: check-tracker-models (its two builders
// agree on every preset, on four days, in both unit systems), check-welcome
// (first run's chips, groups and areas), check-areas (the templates),
// check-goal-pace (a yearly goal is a plan), check-workouts (the sports),
// check-health-data (which ideas are about health), check-glyphs.
//
//   node scripts/check-presets.mjs
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as Y from '../src/utils/yearGoal.js'
import { presetGoal } from '../src/utils/presetGoal.js'
import { COUNTS_ITSELF, presetNote } from '../src/utils/presetNotes.js'
import * as F from '../src/utils/trackerForm.js'
import * as I from '../src/utils/firstRunIdeas.js'
import * as U from '../src/utils/units.js'
import { ESSENTIALS, PERSONAS, PRESETS, SEARCH_PRESETS, buildPresetFields, getPreset } from '../src/constants/onboardingPresets.js'
import { LABEL_IDS } from '../src/utils/labels.js'
import { libraryConnection } from '../src/utils/library.js'
import { dayStamp } from '../src/utils/dates.js'

const root = fileURLToPath(new URL('..', import.meta.url))
let passed = 0
let failed = 0
const ok = (v, msg) => {
  if (v) passed++
  else {
    failed++
    console.error(`  ✗ ${msg}`)
  }
}
const eq = (a, b, msg) => ok(JSON.stringify(a) === JSON.stringify(b), `${msg}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
const near = (a, b) => Math.abs(a - b) < 1e-9
function group(name, fn) {
  const before = failed
  try {
    fn()
  } catch (e) {
    failed++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failed === before ? '✓' : '✗'} ${name}`)
}
// A day as the app's goal words print it ("Dec 31", "31 Dec": the runner's locale).
const md = (y, m, d) => new Date(y, m - 1, d).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
const EM_DASH = /—/

// The days the figures below are worked out for, by the LOCAL calendar.
const OCT18 = new Date(2026, 9, 18, 20, 20) // 75 of 365 days left
const JAN1 = new Date(2027, 0, 1, 0, 30) // the whole year
const all = Object.values(PRESETS)

/* ---- a goal for the year ------------------------------------------------ */

group('yearPlan: from today to 31 December, by the share of the year left', () => {
  // 18 October 2026: January to September is 31+28+31+30+31+30+31+31+30 = 273
  // days, and 17 of October are gone: 290. 365 − 290 = 75 left, today included.
  const p = Y.yearPlan(OCT18)
  eq([p.year, p.start, p.end, p.next], [2026, '2026-10-18', '2026-12-31', false], '18 October: to the end of this year')
  ok(near(p.share, 75 / 365), `75 of 365 days (${p.share})`)
  // 1 January: nothing gone, the whole year.
  const j = Y.yearPlan(JAN1)
  eq([j.year, j.start, j.end, j.share, j.next], [2027, '2027-01-01', '2027-12-31', 1, false], '1 January: all of it')
  // 31 January: 30 gone, 335 left.
  ok(near(Y.yearPlan(new Date(2026, 0, 31, 12)).share, 335 / 365), '31 January: 335 of 365')
  // 30 November: 273 + 31 + 29 = 333 gone, 32 left, the last day this year's plan is made.
  const n = Y.yearPlan(new Date(2026, 10, 30, 23, 59))
  eq([n.end, n.next], ['2026-12-31', false], '30 November: still this year')
  ok(near(n.share, 32 / 365), '32 of 365')
  // December: too little left to plan over, so next year's, whole.
  for (const d of [new Date(2026, 11, 1, 0, 0), new Date(2026, 11, 15, 9), new Date(2026, 11, 31, 23, 59)]) {
    const x = Y.yearPlan(d)
    eq([x.year, x.end, x.share, x.next], [2027, '2027-12-31', 1, true], `December ${d.getDate()}: to the end of next year, for the whole figure`)
    eq(x.start, `2026-12-${String(d.getDate()).padStart(2, '0')}`, 'starting that day')
  }
  // A leap year has 366: on 29 February 31 + 28 = 59 are gone, 307 left.
  const l = Y.yearPlan(new Date(2028, 1, 29, 23, 50))
  eq([l.start, l.end], ['2028-02-29', '2028-12-31'], '29 February 2028')
  ok(near(l.share, 307 / 366), '307 of 366')
  ok(near(Y.yearPlan(new Date(2100, 2, 1, 12)).share, (365 - 59) / 365), '2100 is no leap year')
  // The late evening and the small hours are the same local day.
  eq([Y.yearPlan(new Date(2026, 9, 18, 0, 1)).share, Y.yearPlan(new Date(2026, 9, 18, 23, 59)).share], [p.share, p.share], 'the whole of a day is one share')
  eq(Y.yearStamps(p), { startDate: '2026-10-18T12:00:00.000Z', deadline: '2026-12-31T12:00:00.000Z' }, 'its two days as a goal stores them (noon UTC, D-30)')
  eq(Y.yearStamps(p), { startDate: dayStamp('2026-10-18'), deadline: dayStamp('2026-12-31') }, 'which are day stamps')
})

group('roundFigure: a figure as someone would set it', () => {
  // Whole under 100; two significant figures from 100 up; never below 1.
  const cases = [
    [4.93, 5], [1.4, 1], [1.5, 2], [0.4, 1], [0, 1], [-5, 1], [NaN, 1], [99.4, 99], [99.5, 100],
    [102.74, 100], [205.5, 210], [410.96, 410], [995, 1000], [1027.4, 1000], [2054.8, 2100], [10274, 10000], [20548, 21000],
  ]
  for (const [x, want] of cases) eq(Y.roundFigure(x), want, `${x}`)
  ok(cases.every(([x]) => Number.isInteger(Y.roundFigure(x)) && Y.roundFigure(x) >= 1), 'always a whole number of one or more')
})

group('yearFigure: what "n a year" comes to over a plan', () => {
  const oct = Y.yearPlan(OCT18)
  const jan = Y.yearPlan(JAN1)
  const dec = Y.yearPlan(new Date(2026, 11, 15, 9))
  // 24 × 75/365 = 4.93; 52 × 75/365 = 10.68; 500 × 75/365 = 102.7; 365 × 75/365 = 75.
  eq([Y.yearFigure(24, oct), Y.yearFigure(52, oct), Y.yearFigure(500, oct), Y.yearFigure(365, oct)], [5, 11, 100, 75], 'a share of it in October')
  eq([Y.yearFigure(24, jan), Y.yearFigure(500, jan), Y.yearFigure(12.5, jan)], [24, 500, 12.5], 'the figure itself over a whole year, as written')
  eq([Y.yearFigure(24, dec), Y.yearFigure(150, dec)], [24, 150], 'and in December, whose plan is next year’s')
  // 6 × 32/365 = 0.53 on 30 November: never below 1.
  eq(Y.yearFigure(6, Y.yearPlan(new Date(2026, 10, 30, 12))), 1, 'never below 1')
  // In another unit: 500 km is 310.69 mi. Whole year: 310 (two figures).
  // October: 310.69 × 75/365 = 63.8, so 64.
  const toMiles = (km) => km / 1.609344
  eq([Y.yearFigure(500, jan, toMiles), Y.yearFigure(500, oct, toMiles)], [310, 64], 'a converted figure is rounded where it is read, on 1 January too')
  eq(Y.yearFigure(500, jan, (x) => x), 500, 'one that comes back the same is left as written')
})

/* ---- a preset's goal, as a record stores it ------------------------------- */

group('presetGoal: each kind of goal', () => {
  const whole = { now: OCT18, store: (x) => Math.round(x) }
  eq(presetGoal(null, whole), undefined, 'no goal')
  eq(presetGoal({}, whole), undefined, 'nor one with no type')
  eq(presetGoal({ type: 'later' }, whole), undefined, 'nor a type this doesn’t know')
  // A habit.
  eq(presetGoal({ type: 'streak' }, whole), { type: 'streak', cadence: { frequency: 'daily' } }, 'a streak is every day')
  eq(presetGoal({ type: 'streak', frequency: 'weekly', timesPerPeriod: 3 }, whole), { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }, 'three a week')
  eq(presetGoal({ type: 'streak', frequency: 'weekly', timesPerPeriod: 1 }, whole), { type: 'streak', cadence: { frequency: 'weekly' } }, 'once a week names no count')
  // A range and a limit, through the store (a tenth: scale 1).
  const tenths = { now: OCT18, store: (x) => Math.round(x * 10) }
  eq(presetGoal({ type: 'range', min: 7, max: 9 }, tenths), { type: 'range', min: 70, max: 90 }, '7 to 9 at a tenth')
  eq(presetGoal({ type: 'range', min: 7 }, tenths), undefined, 'a range needs both ends')
  eq(presetGoal({ type: 'limit', targetValue: 7, frequency: 'weekly' }, whole), { type: 'limit', targetValue: 7, direction: 'decrease', cadence: { frequency: 'weekly' } }, 'under 7 a week')
  eq(presetGoal({ type: 'limit', targetValue: 0 }, whole), { type: 'limit', targetValue: 0, direction: 'decrease', cadence: { frequency: 'daily' } }, 'not once, a day')
  // A reach that is no goal for the year.
  eq(presetGoal({ type: 'reach', aggregation: 'mean', targetValue: 8000 }, whole), { type: 'reach', basis: 'value', aggregation: 'mean', direction: 'increase', targetValue: 8000 }, 'an average')
  eq(presetGoal({ type: 'reach', targetValue: 100, period: 'month', scope: 'current' }, whole), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 100, period: 'month', scope: 'current' }, 'a month’s total: a sum by default, no date')
  eq(presetGoal({ type: 'reach', targetValue: 100 }, whole), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 100 }, 'a total in all')
  eq(presetGoal({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 75 }, tenths).targetValue, 750, 'a reading to come down to, stored')
  // A goal for the year: 24 × 75/365 = 4.93, so 5, from today to 31 December.
  const dates = { startDate: '2026-10-18T12:00:00.000Z', deadline: '2026-12-31T12:00:00.000Z' }
  eq(presetGoal({ type: 'reach', perYear: 24 }, whole), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 5, ...dates }, '24 a year in October')
  eq(presetGoal({ type: 'reach', perYear: 24, fromStart: true }, whole).countFrom, 'start', 'counting from its start where it is asked to')
  ok(!('countFrom' in presetGoal({ type: 'reach', perYear: 24 }, whole)), 'and everything otherwise')
  eq(presetGoal({ type: 'reach', perYear: 24 }, { ...whole, now: JAN1 }), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 24, startDate: '2027-01-01T12:00:00.000Z', deadline: '2027-12-31T12:00:00.000Z' }, 'all 24 on 1 January')
  // The figure is rounded, then stored: 5,000 × 75/365 = 1,027.4, so 1,000, at two places 100,000.
  eq(presetGoal({ type: 'reach', perYear: 5000 }, { now: OCT18, store: (x) => Math.round(x * 100) }).targetValue, 100000, 'rounded, then stored')
  // Hours, stored as seconds: 150 × 75/365 = 30.8, so 31 hours.
  eq(presetGoal({ type: 'reach', perYear: 150 }, { now: OCT18, store: (h) => Math.round(h * 3600) }).targetValue, 111600, '31 hours in seconds')
  // A count of entries is a whole number, whatever the store: 100 × 75/365 = 20.5, so 21.
  eq(presetGoal({ type: 'reach', perYear: 100 }, { now: OCT18, count: true, store: (x) => x * 1000 }), { type: 'reach', basis: 'count', aggregation: 'sum', direction: 'increase', targetValue: 21, ...dates }, 'a list’s or a game’s: a count')
  eq(presetGoal({ type: 'reach', basis: 'count', perYear: 52 }, { now: OCT18, store: (x) => x * 1000 }).targetValue, 11, 'a form’s rows, by its own basis')
  eq(presetGoal({ type: 'reach', targetValue: 10.4 }, { now: OCT18, count: true }).targetValue, 10, 'and a count with no date')
  // A column, in its owner's unit: 500 km read in miles is 64 mi, stored from miles.
  const owner = { to: (km) => km / 1.609344, store: (mi) => Math.round(mi * 1609.344 * 1000) }
  const col = presetGoal({ type: 'reach', basis: 'field', key: 'distance', perYear: 500 }, { now: OCT18, store: (km) => Math.round(km * 1e6), owner })
  eq(col, { type: 'reach', basis: 'field', aggregation: 'sum', direction: 'increase', key: 'distance', targetValue: 102998016, ...dates }, '64 mi as 102,998.016 m, on the column it names')
  eq(presetGoal({ type: 'reach', perYear: 500 }, { now: OCT18, store: (km) => Math.round(km * 1e6) }).targetValue, 100000000, 'and with no other unit, 100 km')
})

/* ---- the catalogue --------------------------------------------------------- */

const NO_GROUP = ['athlete-run', 'reader-shelf', 'film-log', 'writer-wpd', 'musician-minutes', 'student-hours', 'engineer-focus', 'workout-run', 'workout-ride', 'workout-swim', 'workout-walk', 'workout-hike', 'workout-row', 'cycling-maintenance']

group('the catalogue: every idea is whole', () => {
  eq([all.length, PERSONAS.length, SEARCH_PRESETS.length], [169, 24, 162], '169 ideas in 24 groups, 162 of them searched')
  ok(Object.entries(PRESETS).every(([id, p]) => p.id === id), 'each knows its id')
  for (const p of all) {
    ok(typeof p.name === 'string' && p.name.trim() === p.name && p.name.length >= 3 && p.name.length <= 24, `${p.id}: a short name (${p.name})`)
    ok(typeof p.icon === 'string' && p.icon.length > 0, `${p.id}: an emoji`)
    ok(LABEL_IDS.includes(p.color), `${p.id}: one of the six colours (${p.color})`)
    ok(typeof p.blurb === 'string' && p.blurb.length >= 6 && p.blurb.length <= 60 && !/—|&|!|\.$/.test(p.blurb), `${p.id}: a plain line of what it is for (${p.blurb})`)
    ok(!p.description || !EM_DASH.test(p.description), `${p.id}: no em dash in its description`)
    ok(['number', 'time', 'list', 'dataset', 'game', 'project'].includes(p.substrate), `${p.id}: a kind the app has`)
  }
  // A name never carries a target: the goal does, and it changes with the day.
  eq(all.filter((p) => /\d/.test(p.name)).map((p) => p.id), ['reader-daily'], 'no figure in a name, but the habit named for its twenty minutes')
  ok(!all.some((p) => /\b(this month|this year|a year|per day)\b/i.test(p.name) && p.id !== 'writer-wpd'), 'nor a period')
  // Every one but the Running chip's look-alikes is named once among those searched.
  const names = SEARCH_PRESETS.map((p) => p.name.toLowerCase())
  eq(names.filter((n, i) => names.indexOf(n) !== i), [], 'no two searched ideas share a name')
  ok(Object.isFrozen(PRESETS) || Object.isFrozen(SEARCH_PRESETS), 'frozen')
  eq(getPreset('gen-water')?.name, 'Water', 'getPreset')
})

group('the catalogue: the groups', () => {
  eq(PERSONAS.map((g) => g.label), [
    'Fitness', 'Health and body', 'Personal care', 'Mind', 'Reading', 'Film and TV', 'Listening', 'Writing', 'Art and making', 'Playing music', 'Learning', 'Work and focus', 'Money',
    'Home', 'Family and friends', 'Garden', 'Farm and land', 'Kitchen', 'Food and drink', 'Outdoors', 'Pets', 'Games', 'Online', 'Cutting back',
  ], 'the 24, in order')
  for (const g of PERSONAS) {
    ok(g.id && g.emoji && g.blurb && !/—|&|!/.test(`${g.label}${g.blurb}`), `${g.id}: a name, an emoji and a plain line`)
    ok(g.presetIds.length >= 4 && g.presetIds.length <= 10, `${g.id}: four to ten ideas (${g.presetIds.length})`)
    ok(g.presetIds.every((id) => PRESETS[id]), `${g.id}: every idea exists`)
    eq(new Set(g.presetIds).size, g.presetIds.length, `${g.id}: each once`)
    ok(Number.isInteger(g.starter) && g.starter >= 2 && g.starter <= 4 && g.starter < g.presetIds.length, `${g.id}: two to four start ticked in its area (${g.starter})`)
    // What a group opens with says what the app can do: never five of one kind.
    const kinds = new Set(g.presetIds.map((id) => `${PRESETS[id].substrate}:${PRESETS[id].inputMethod || ''}:${PRESETS[id].connection ? 'c' : ''}`))
    // Online is the exception: everything in it counts another app's records.
    if (g.id === 'online') ok(g.presetIds.every((id) => PRESETS[id].connection), 'online: every idea counts itself')
    else ok(kinds.size >= 3, `${g.id}: three kinds of tracker or more (${kinds.size})`)
  }
  const grouped = new Set(PERSONAS.flatMap((g) => g.presetIds))
  eq(Object.keys(PRESETS).filter((id) => !grouped.has(id)), NO_GROUP, 'in no group: the older look-alikes New tracker still finds, the workout templates and the Cycling area’s journal')
  eq(ESSENTIALS.presetIds, ['gen-water', 'gen-sleep', 'gen-mood', 'gen-meditate', 'gen-steps'], 'Essentials')
  ok(ESSENTIALS.presetIds.every((id) => grouped.has(id)), 'each of which a group lists')
  // One idea two groups list: the same preset, counted for both.
  const twice = Object.keys(PRESETS).filter((id) => PERSONAS.filter((g) => g.presetIds.includes(id)).length > 1)
  eq(twice, ['health-floss', 'mind-outside', 'music-scrobbles', 'money-nospend'], 'Floss, Time outside, Songs played and No-spend day sit in two groups each')
})

group('the catalogue: goals', () => {
  const goals = all.filter((p) => p.goal)
  ok(goals.every((p) => ['streak', 'reach', 'range', 'limit'].includes(p.goal.type)), 'the four kinds of goal')
  ok(all.filter((p) => p.substrate === 'project').every((p) => !p.goal && p.milestones.length === 5), 'a project has steps, five of them, and no goal')
  // A goal for the year: many of them, each a total, a positive figure.
  const yearly = all.filter((p) => p.goal?.perYear != null)
  eq(yearly.length, 36, '36 carry a goal for the year')
  ok(yearly.every((p) => p.goal.type === 'reach' && (p.goal.aggregation || 'sum') === 'sum' && p.goal.perYear >= 4 && !('targetValue' in p.goal) && !p.goal.period), 'each a total, four a year or more, with no figure or period of its own')
  ok(yearly.length > all.filter((p) => p.goal?.type === 'reach' && p.goal.perYear == null).length, 'more of them than every other reach together')
  // One that can hold days from before it was made counts from its start:
  // the ones that count another app's records.
  eq(yearly.filter((p) => p.goal.fromStart).map((p) => p.id), ['reader-books', 'film-count', 'music-artists', 'online-followers', 'online-photos'], 'the five that count from their start')
  ok(yearly.filter((p) => p.goal.fromStart).every((p) => p.connection) && !yearly.some((p) => p.connection && !p.goal.fromStart), 'which are the connected ones, all of them')
  // A limit is met at its figure or under, but the app words it "Under 7":
  // "Under 1" would read as none, so a limit is 0 or two and more.
  eq(all.filter((p) => p.goal?.type === 'limit').map((p) => [p.id, p.goal.targetValue, p.goal.frequency]), [['less-alcohol', 7, 'weekly'], ['less-screen', 2, 'daily'], ['less-smoking', 0, 'daily'], ['less-takeaway', 2, 'weekly'], ['less-sweets', 3, 'weekly']], 'the limits')
  ok(all.filter((p) => p.goal?.type === 'limit').every((p) => p.goal.targetValue !== 1), 'never "under 1"')
  // Books and Films are D-31's trackers.
  eq(['reader-books', 'film-count', 'coffee-brews'].map((id) => PRESETS[id].connection), ['books', 'films', 'coffee'].map(libraryConnection), 'Books, Films and Coffee brews are kept in Bookhive, Popfeed and Arabica')
  ok(all.filter((p) => p.connection).every((p) => p.substrate === 'number' && p.inputMethod === 'value'), 'every idea that counts itself is a number')
  // Songs played and New artists, the eight in Online (two of them records that name you, D-69), Books, Films and Coffee brews.
  eq(all.filter((p) => p.connection).length, 13, 'thirteen of them')
})

group('the catalogue: what is built, on two days', () => {
  const built = (id, now, system = 'metric') => buildPresetFields(PRESETS[id], { now, system })
  const dates = { startDate: '2026-10-18T12:00:00.000Z', deadline: '2026-12-31T12:00:00.000Z' }
  // Books: 24 × 75/365 = 4.93.
  eq(built('reader-books', OCT18).goal, { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 5, ...dates, countFrom: 'start' }, 'Books in October: 5 by 31 December, from today')
  eq([built('reader-books', JAN1).goal.targetValue, built('film-count', JAN1).goal.targetValue, built('film-count', OCT18).goal.targetValue], [24, 52, 11], 'all 24 and 52 on 1 January; 11 films from October')
  // A clock's hours are seconds: 150 × 75/365 = 30.8, so 31 h; 2 h a day; 10 h a week.
  eq([built('athlete-timer', OCT18).goal.targetValue, built('athlete-timer', JAN1).goal.targetValue], [111600, 540000], 'Training time: 31 hours, or 150')
  eq(built('less-screen', OCT18).goal, { type: 'limit', targetValue: 7200, direction: 'decrease', cadence: { frequency: 'daily' } }, 'Screen time: under two hours a day')
  eq(built('student-timer', OCT18).goal, { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 36000, period: 'week', scope: 'current' }, 'Study time: ten hours this week')
  // A journal, a game and a form count entries: 100 × 75/365 = 20.5; 12 × 75/365 = 2.5; 52 × 75/365 = 10.7.
  eq([built('out-birds', OCT18).goal.targetValue, built('games-golf', OCT18).goal.targetValue, built('music-albums', OCT18).goal.targetValue], [21, 2, 11], 'Birds seen 21, Golf 2 rounds, Albums heard 11')
  ok(['out-birds', 'games-golf', 'music-albums'].every((id) => built(id, OCT18).goal.basis === 'count'), 'each a count')
  // Money at two places: 5,000 × 75/365 = 1,027, so 1,000.
  eq([built('money-savings', OCT18).goal.targetValue, built('money-savings', JAN1).goal.targetValue], [100000, 500000], 'Savings: 1,000, or 5,000')
  // One a day for the year: 365 × 75/365 is the 75 days left.
  eq(built('home-declutter', OCT18).goal.targetValue, 75, 'Decluttered: one for each day left')
  // A weight, where its owner reads it: 50 kg × 75/365 = 10.3, so 10 kg
  // (100,000 at a tenth of a gram); 110.2 lb × 75/365 = 22.6, so 23 lb,
  // 10,432.6 g.
  eq([built('gardener-harvest', OCT18, 'metric').goal.targetValue, built('gardener-harvest', OCT18, 'imperial').goal.targetValue], [100000, 104326], 'Harvest: 10 kg, or 23 lb')
  eq([built('gen-sleep', OCT18).goal, built('gen-sleep', OCT18).scale], [{ type: 'range', min: 70, max: 90 }, 1], 'Sleep: 7 to 9 at a tenth of an hour')
  eq(built('gen-water', OCT18).goal, { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 8 } }, 'Water: eight a day')
  ok(all.every((p) => !p.goal || p.substrate === 'project' || built(p.id, OCT18).goal), 'every goal written builds')
  ok(all.every((p) => p.goal || !built(p.id, OCT18).goal), 'and none is invented')
})

/* ---- the words under a chip ------------------------------------------------ */

group('presetNote: the chips', () => {
  const note = (key, system = 'metric') => presetNote(I.IDEAS.find((i) => i.key === key).preset, { system })
  eq(I.IDEAS.map((i) => [i.label, note(i.key)]), [
    ['Running', '500 km a year'],
    ['Water', '8 a day'],
    ['Mood', '1 to 5'],
    ['Books', '24 a year'],
    ['Sleep', '7 to 9 hrs'],
    ['Meditation', 'every day'],
    ['Strength training', '3 a week'],
    ['Steps', '8,000 a day'],
    ['Weight', 'kg'],
    ['Journal', ''],
    ['Reading', 'every day'],
    ['Films', '52 a year'],
    ['Guitar practice', '150 hours a year'],
    ['Coffee', 'a count'],
    ['Bluesky posts', 'counts itself'],
  ], 'what each chip says under its name')
  // In miles country: 500 km is 310.7 mi, said as 310; a weight in pounds.
  eq([note('running', 'imperial'), note('weight', 'imperial'), note('water', 'imperial')], ['310 mi a year', 'lb', '8 a day'], 'a measure in its reader’s unit')
  // The year's figure whatever the date: the chip names the idea, the setup
  // step says what is asked for by 31 December.
  ok(!/\d{4}|Dec|by /.test(I.IDEAS.map((i) => note(i.key)).join(' ')), 'a chip carries no date')
  eq(COUNTS_ITSELF, 'counts itself', 'the word for one that counts another app’s records')
  // The chip's own note is the preset's, read for whoever is looking.
  try {
    U.setUnitsViewer({ system: 'imperial' })
    eq([I.IDEAS.find((i) => i.key === 'weight').note, I.IDEAS.find((i) => i.key === 'running').note], ['lb', '310 mi a year'], 'an idea’s note follows the reader')
    U.setUnitsViewer({ system: 'metric' })
    eq(I.IDEAS.find((i) => i.key === 'weight').note, 'kg', 'and changes with them')
  } finally {
    U.setUnitsViewer({ system: null })
  }
})

group('presetNote: each kind of note', () => {
  const n = (id, system = 'metric') => presetNote(PRESETS[id], { system })
  // Habits.
  eq([n('gen-meditate'), n('athlete-workout'), n('games-tennis'), n('cook-veg')], ['every day', '4 a week', 'every week', '5 a day'], 'a habit: every day, four a week, every week, five a day')
  // Goals for the year, with a measure's or a clock's unit and no other.
  eq([n('fit-ride'), n('fit-ride', 'imperial'), n('writer-timer'), n('writer-words'), n('farmer-harvest'), n('farmer-harvest', 'imperial')], ['2,000 km a year', '1,200 mi a year', '200 hours a year', '100,000 a year', '500 kg a year', '1,100 lb a year'], 'a year’s figure (2,000 km is 1,243 mi, said as 1,200; 500 kg is 1,102 lb, said as 1,100)')
  // Averages, a period's total, a total in all.
  eq([n('gen-steps'), n('writer-wpd'), n('student-timer'), n('athlete-run'), n('athlete-run', 'imperial'), n('artist-sketchbook')], ['8,000 a day', '1,000 a day', '10 hours a week', '100 km a month', '62 mi a month', '100 pages in all'], 'an average, a week’s hours, a month’s distance (100 km is 62.1 mi), a total with its unit')
  // A range and the limits.
  eq([n('gen-sleep'), n('less-alcohol'), n('less-screen'), n('less-smoking'), n('less-takeaway')], ['7 to 9 hrs', 'under 7 a week', 'under 2 hours a day', 'not once', 'under 2 a week'], 'a range, and limits: a count, a clock’s hours, none at all')
  // No goal: what it is.
  eq([n('gen-mood'), n('coffee-cups'), n('health-weight'), n('athlete-rhr'), n('money-spending'), n('tv-time'), n('games-darts'), n('workout-run'), n('reader-shelf'), n('home-chores'), n('reader-quotes'), n('mind-therapy')], ['1 to 5', 'a count', 'kg', 'bpm', 'an amount', 'a clock', 'a scorecard', 'a workout', 'a form', 'from a list', 'notes', 'a journal'], 'by its kind')
  eq([n('athlete-race'), presetNote({ substrate: 'project', milestones: ['One'] }), presetNote({ substrate: 'project', milestones: [] })], ['5 steps', '1 step', ''], 'a project: its steps')
  eq([n('online-posts'), n('music-scrobbles'), n('music-artists'), n('reader-books')], ['counts itself', 'counts itself', 'counts itself', '24 a year'], 'one that counts another app’s records says so, goal or not; Books says its goal')
  // A kind the name already says is left out.
  eq(all.filter((p) => !n(p.id)).map((p) => p.name), ['Journal', 'Dream journal', 'Family journal'], 'nothing under a name that says it: the journals')
  eq([presetNote({ substrate: 'time', name: 'Clock' }), presetNote({ substrate: 'number', inputMethod: 'toggle', name: 'Floss' }), presetNote({ substrate: 'number', inputMethod: 'value', name: 'Savings' })], ['', 'yes or no', 'an amount'], 'and the rest by their kind')
  eq([presetNote(null), presetNote({}), presetNote({ name: 'x' })], ['', '', ''], 'no preset, no note')
  // Every note: a few plain words, in both unit systems.
  for (const p of all) {
    for (const system of ['metric', 'imperial']) {
      const note = presetNote(p, { system })
      ok(note.length <= 20 && !/—|!|\.$/.test(note) && note === note.trim(), `${p.id} on ${system}: a few plain words (${note})`)
      ok(!note || !p.name.toLowerCase().split(/[^a-z0-9]+/).includes(note), `${p.id}: never its name again`)
    }
    ok(presetNote(p, { system: 'metric' }) === presetNote(p, { system: 'imperial' }) || U.isDimension(p.dimension) || (p.fields || []).some((f) => U.isDimension(f.dimension)), `${p.id}: the same on either system unless it measures`)
  }
})

/* ---- the line where a tracker is set up ------------------------------------ */

group('ideaLine: its kind and its goal', () => {
  const line = (id, opts = {}) => F.ideaLine(PRESETS[id], { now: OCT18, ...opts })
  const dec31 = md(2026, 12, 31)
  const oct18 = md(2026, 10, 18)
  try {
    U.setUnitsViewer({ system: 'metric' })
    eq(line('gen-water'), 'A count · 8 times a day', 'Water')
    eq(line('gen-meditate'), 'Yes or no · Every day', 'Meditation')
    eq(line('gen-sleep'), 'An amount · 7 to 9 hrs', 'Sleep')
    eq(line('gen-steps'), 'An amount · 8,000 steps a day on average', 'Steps')
    eq(line('less-alcohol'), 'A count · Under 7 drinks a week', 'Alcohol')
    eq(line('athlete-strength'), 'A form · 3 times a week', 'Strength log')
    // The goal as it will be made today, with its date.
    eq(line('fit-run'), `A workout · 100 km in all by ${dec31}`, 'Running: the share of the year left')
    eq(F.ideaLine(PRESETS['fit-run'], { now: JAN1 }), `A workout · 500 km in all by ${md(2027, 12, 31)}`, 'and all of it on 1 January')
    eq(line('athlete-timer'), `Time spent · 31h in all by ${dec31}`, 'a clock in hours')
    // Books and Films say where they are kept, and count from their start.
    eq(line('reader-books'), `Kept in Bookhive · 5 books from ${oct18} to ${dec31}`, 'Books')
    eq(line('film-count'), `Kept in Popfeed · 11 films from ${oct18} to ${dec31}`, 'Films')
    // With no goal, what it is.
    eq([line('gen-mood'), line('health-weight'), line('mind-journal'), line('coffee-cups'), line('online-posts'), line('athlete-race'), line('games-darts')], ['A rating', 'An amount · kg', 'Notes', 'A count · cups', 'From another app · posts', 'A project', 'A game'], 'no goal: its kind, and its unit')
    // Under a heading that names the kind, the goal alone, or nothing.
    eq([line('gen-water', { kind: false }), line('fit-run', { kind: false }), line('reader-books', { kind: false }), line('coffee-cups', { kind: false }), line('mind-journal', { kind: false })], ['8 times a day', `100 km in all by ${dec31}`, `5 books from ${oct18} to ${dec31}`, '', ''], 'kind: false')
    U.setUnitsViewer({ system: 'imperial' })
    eq([line('fit-run'), line('health-weight')], [`A workout · 64 mi in all by ${dec31}`, 'An amount · lb'], 'in miles country')
  } finally {
    U.setUnitsViewer({ system: null })
  }
  eq([F.ideaLine(null), F.ideaLine({})], ['', ''], 'no idea, no line')
  for (const p of all) {
    const l = F.ideaLine(p, { now: OCT18 })
    ok(l && !EM_DASH.test(l) && l.length <= 70, `${p.id}: a line (${l})`)
  }
})

/* ---- New tracker's ideas under a kind -------------------------------------- */

group('ideasForKind: the ideas New tracker lists under the kind picked', () => {
  const of = (k) => F.ideasForKind(k, SEARCH_PRESETS)
  // The kind cards, and From another app, which is a row under them.
  const KIND_IDS = [...F.KINDS.map((k) => k.id), 'auto']
  // A workout asks its sport, and Books, Films and Coffee are one tracker each.
  eq([of('workout'), of('books'), of('films'), of('coffee'), of('nope'), of(null), F.ideasForKind('count', null)], [[], [], [], [], [], [], []], 'none for a workout, Books, Films, Coffee, or no kind')
  // Every searched idea is under exactly one kind, or is one of those four.
  const listed = KIND_IDS.flatMap((k) => of(k).map((p) => p.id))
  eq(new Set(listed).size, listed.length, 'no idea under two kinds')
  const unlisted = SEARCH_PRESETS.filter((p) => !listed.includes(p.id))
  ok(unlisted.every((p) => p.entryMode === 'workout' || ['reader-books', 'film-count', 'coffee-brews'].includes(p.id)), `the rest are workouts, Books, Films and Coffee (${unlisted.map((p) => p.id).join(' ')})`)
  eq(unlisted.map((p) => p.id), ['fit-run', 'fit-ride', 'fit-swim', 'fit-walk', 'reader-books', 'film-count', 'coffee-brews', 'fit-hike', 'pets-walk'], 'nine of them')
  eq(listed.length + unlisted.length, SEARCH_PRESETS.length, 'so every idea is accounted for')
  // In the catalogue's order.
  for (const k of KIND_IDS) {
    const order = of(k).map((p) => SEARCH_PRESETS.indexOf(p))
    ok(order.every((x, i) => i === 0 || x > order[i - 1]), `${k}: in the catalogue’s order`)
  }
  // The first of each, by hand from the catalogue.
  eq(of('count').slice(0, 5).map((p) => p.name), ['Water', 'Articles read', 'Podcast episodes', 'Eggs', 'Fruit and veg'], 'a count’s first five')
  eq(of('rating').map((p) => p.name), ['Mood', 'Energy'], 'the two ratings')
  eq(of('game').map((p) => p.name), ['Game night', 'Darts', 'Tennis', 'Golf'], 'the four games')
  eq(of('auto').map((p) => p.name), ['Songs played', 'New artists', 'Bluesky posts', 'New followers', 'Mentions', 'Photos posted', 'Links shared', 'Replies', 'Likes given', 'New follows'], 'the ones that log themselves')
  ok(of('auto').every((p) => p.connection) && !of('amount').some((p) => p.connection), 'a connected number is never listed as an amount')
  ok(of('form').every((p) => p.substrate === 'dataset' && p.entryMode !== 'workout') && of('notes').every((p) => p.substrate === 'list') && of('time').every((p) => p.substrate === 'time') && of('project').every((p) => p.substrate === 'project'), 'each of its own kind')
  ok(of('yesno').every((p) => p.inputMethod === 'toggle') && of('count').every((p) => p.inputMethod === 'counter') && of('rating').every((p) => p.inputMethod === 'rating') && of('amount').every((p) => p.inputMethod === 'value'), 'and the numbers by how they are logged')
  ok(KIND_IDS.filter((k) => !['workout', 'books', 'films', 'coffee'].includes(k)).every((k) => of(k).length >= 2), 'every other kind has ideas')
  // The kind cards' example words name ideas of that kind.
  const EXAMPLES = { yesno: ['gen-meditate', 'health-vitamins'], count: ['gen-water', 'coffee-cups'], amount: ['health-weight', 'gen-steps', 'money-savings'], rating: ['gen-mood', 'health-energy'], time: ['reader-timer', 'musician-timer', 'engineer-focus-timer'], notes: ['mind-journal', 'gardener-log'], form: ['athlete-strength', 'wine-journal', 'out-places'], game: ['games-darts', 'games-tennis', 'games-golf'] }
  for (const [k, ids] of Object.entries(EXAMPLES)) ok(ids.every((id) => of(k).some((p) => p.id === id)), `${k}: its card’s examples are ideas of it (${F.KINDS.find((x) => x.id === k).sub})`)
  eq(F.KINDS.map((k) => [k.id, k.sub]), [
    ['yesno', 'Meditation, vitamins'], ['count', 'Glasses of water, coffees'], ['amount', 'Weight, steps, savings'], ['rating', 'Mood, energy'], ['time', 'Reading, practice, focus'],
    ['notes', 'A journal, a garden log'], ['form', 'Lifts, wines, places'], ['workout', 'Runs, rides, swims'], ['project', 'Steps to a finish line'], ['game', 'Darts, tennis, golf'],
    ['books', 'Kept in Bookhive'], ['films', 'Kept in Popfeed'], ['coffee', 'Kept in Arabica'],
  ], 'the cards’ words')
  // The heading and the button.
  eq(['yesno', 'count', 'amount', 'rating', 'time', 'notes', 'form', 'project', 'game', 'auto', 'nope'].map(F.kindIdeasTitle), ['Ideas for yes or no', 'Ideas for a count', 'Ideas for an amount', 'Ideas for a rating', 'Ideas for time spent', 'Ideas for notes', 'Ideas for a form', 'Ideas for a project', 'Ideas for a game', 'Ideas that log themselves', 'Ideas'], 'the heading over them')
  eq([F.IDEAS_SHOWN, F.moreIdeasWords(6), F.moreIdeasWords(29)], [5, 'Show 6 more', 'Show 29 more'], 'five at first, then the rest')
})

/* ---- pure ------------------------------------------------------------------ */

group('pure (architecture rule 10)', () => {
  const importsOf = (file) => [...readFileSync(`${root}${file}`, 'utf8').matchAll(/^import .* from '([^']+)'/gm)].map((m) => m[1])
  eq(importsOf('src/utils/yearGoal.js'), ['./dates.js'], 'yearGoal.js imports dates.js alone')
  eq(importsOf('src/utils/presetGoal.js'), ['./yearGoal.js'], 'presetGoal.js imports yearGoal.js alone')
  for (const file of ['src/utils/yearGoal.js', 'src/utils/presetGoal.js', 'src/utils/presetNotes.js', 'src/utils/firstRunIdeas.js', 'src/constants/onboardingPresets.js']) {
    const src = readFileSync(`${root}${file}`, 'utf8')
    ok(importsOf(file).every((p) => !/\/(state|hooks|ui|app|screens|services)\//.test(p) && !/^react/.test(p)), `${file}: no React, store, service or screen`)
    ok(!/Date\.now\(\)|Math\.random\(\)|localStorage|fetch\(/.test(src), `${file}: no clock read but the default, no randomness, storage or network`)
    ok(!/—/.test(src.replace(/^\s*(\/\/|\*|\/\*).*$/gm, '')), `${file}: no em dash in what it says`)
  }
})

console.log('')
if (failed) {
  console.error(`check-presets: ${failed} of ${failed + passed} checks FAILED`)
  process.exit(1)
}
console.log(`check-presets: ${passed} checks passed`)
