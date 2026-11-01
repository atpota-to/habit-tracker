#!/usr/bin/env node
/**
 * check-trackers — the Trackers screens' pure models against the preview
 * fixture (plan P3.8, P4.1 to P4.3): the list's groups and row readings
 * (utils/boardGroups.js, utils/boardTiles.js#rowReading), the board's tiles
 * (tileModel), a tracker page's head, month, rows and foot
 * (utils/trackerPage.js) and the log sheet's day, picks, write and words
 * (utils/trackerPageLog.js, screens/log/logSeed.js). The figures are the artboards' (D4, D5, D6,
 * D4b, DD3) at their moment, Sunday 18 October 2026, 20:20.
 *
 *   node scripts/check-trackers.mjs     → exits 0, prints a line per group
 */

// The fixture's zone and moment, with the global clock pinned to it: a few
// kept metrics read `new Date()` themselves (data-map §4.4).
process.env.TZ = 'UTC'
const NOW_ISO = '2026-10-18T20:20:00'
{
  const Real = Date
  const fixed = new Real(NOW_ISO).getTime()
  class Pinned extends Real {
    constructor(...a) {
      super(...(a.length ? a : [fixed]))
    }
    static now() {
      return fixed
    }
  }
  globalThis.Date = Pinned
}

const { buildFixture } = await import('./preview/fixture.mjs')
const tp = await import('../src/utils/trackerPage.js')
const G = await import('../src/utils/trackerGlyph.js')
const bt = await import('../src/utils/boardTiles.js')
const bg = await import('../src/utils/boardGroups.js')
const lg = await import('../src/utils/trackerPageLog.js')
const ls = await import('../src/screens/log/logSeed.js')
const { deriveGoalStatus } = await import('../src/utils/goals.js')

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
const eq = (a, b, what) => ok(a === b, `${what}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
async function group(name, fn) {
  const before = failures
  await fn()
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const now = new Date(NOW_ISO)
const f = await buildFixture(undefined, now)
const S = f.snapshot
const ctx = { trackers: S.trackers, entriesByTracker: S.entriesByTracker }
const T = (name) => S.trackers.find((t) => t.value.name === name)
const E = (name) => S.entriesByTracker[T(name).uri] || []

await group('icons and visibility words', () => {
  eq(G.glyphNameFor(T('Run')), 'run', 'Run wears the run glyph (its emoji)')
  eq(G.glyphNameFor(T('Reading')), 'book', 'Reading wears the book')
  eq(G.glyphNameFor({ substrate: 'number', value: { name: 'Coffee', inputMethod: 'counter' } }), 'count', 'no emoji, no word: the kind (a count)')
  eq(G.glyphNameFor({ substrate: 'number', value: { name: 'Evening jog' } }), 'run', 'a word in the name')
  eq(tp.visibilityOf(T('Run')).word, 'Public', 'public')
  eq(tp.visibilityOf(T('Mood')).word, 'Off your profile', 'unlisted reads off your profile')
  eq(tp.visibilityOf({ uri: 'at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/1', value: {} }).kind, 'space', 'a space URI')
  eq(tp.visibilityOf({ value: {} }).word, 'Off your profile', 'absent visibility is off your profile')
})

await group('list rows (D4)', () => {
  const row = (n) => bt.rowReading(T(n), E(n), { now, ctx })
  eq(row('Water'), '5 of 8 glasses', 'Water')
  eq(row('Stretch'), '5-day streak', 'Stretch')
  eq(row('Mood'), 'Not rated yet · off your profile', 'Mood')
  eq(row('Run'), '14.1 of 20 km this week', 'Run')
  eq(row('Strength'), '2 of 3 sessions this week', 'Strength')
  eq(row('Garden log'), 'Last note Thursday', 'Garden log')
  eq(row('Reading'), '1h 06m today', 'Reading')
  eq(row('Kitchen reno'), '5 of 9 steps', 'Kitchen reno')
  eq(row('Meditate'), '13-day streak', 'Meditate')
  eq(row('Weight'), '71.4 kg today', 'Weight')
  const running = { trackerUri: T('Reading').uri, startedAt: new Date(now.getTime() - 42 * 60000).toISOString() }
  eq(bt.rowReading(T('Reading'), E('Reading'), { now, ctx, running, liveSeconds: 42 * 60 }), 'Running · 42m', 'a running clock')
  ok(bt.rowReading({ ...T('Run'), value: { ...T('Run').value, archivedAt: '2026-10-10T10:00:00Z' } }, E('Run'), { now }).startsWith('Archived'), 'archived')
})

await group('groups by check-in and by folder', () => {
  const groups = bg.checkinGroups({
    trackers: S.trackers,
    checkins: S.checkins,
    records: S.checkinRecords,
    entriesByTracker: S.entriesByTracker,
    now,
    device: (id) => f.device.settings[id],
    later: () => [],
  })
  eq(groups.map((g) => g.title).join(' | '), 'Evening check-in | Morning check-in | Not in a check-in', 'the order: due, done, none')
  eq(groups[0].meta, '20:30 · 6 to go', 'the evening reads its time and what is left (D4)')
  eq(groups[0].state, 'active', 'the evening is active')
  eq(groups[1].meta, 'Done 07:12 · 2', 'the morning is done, with its count (D4)')
  eq(groups[1].doneAt, '07:12', 'finished at')
  eq(groups[0].trackers.map((t) => t.value.name).join(','), 'Water,Stretch,Mood,Run,Strength,Garden log', 'the evening holds its six in order')
  eq(groups[2].trackers.map((t) => t.value.name).join(','), 'Reading,Kitchen reno', 'the rest')
  eq(bg.countTrackers(groups), 10, 'ten trackers, each once (Mood is in two check-ins)')
  const none = bg.checkinGroups({ trackers: S.trackers, checkins: null, now })
  ok(none.length === 1 && none[0].title === null && none[0].trackers.length === 10, 'no check-ins: one untitled group')
  const searched = bg.filterGroups(groups, 'garlic')
  eq(bg.countTrackers(searched), 0, 'search reads names and descriptions, not entries')
  eq(bg.countTrackers(bg.filterGroups(groups, 'slugs')), 1, 'a description matches (Garden log)')
  const folders = bg.folderGroups(S.trackers, S.folders)
  eq(folders.map((g) => `${g.title}:${g.trackers.length}`).join(','), 'Body:7,Home:3', 'the two folders')
  const desc = bg.folderGroups(S.trackers, [...S.folders, { uri: 'at://x/space/to.atpota.tracker.group/abc/did:x/to.atpota.tracker.folder/1', space: 'x', value: { name: 'Crew', members: [T('Run').uri] } }])
  ok(!desc.some((g) => g.title === 'Crew'), 'a group space descriptor is never a folder')
})

await group('board tiles (D5, DD3)', () => {
  const tile = (n) => bt.tileModel(T(n), E(n), { now, ctx })
  const run = tile('Run')
  eq(run.kind, 'bars', 'Run is bars')
  eq(`${run.value} ${run.unit}`, '14.1 of 20 km', 'Run 14.1 of 20 km')
  eq(run.chart.pending, 5.9, "today's dashed bar is what is left")
  eq(run.chart.values.filter((v) => v != null).join(','), '8,6.1', 'Thursday and Saturday')
  eq(tile('Water').kind, 'ring', 'Water is a ring')
  eq(`${tile('Water').chart.value}/${tile('Water').chart.max}`, '5/8', '5 of 8')
  ok(tile('Water').action?.kind === 'step', 'Water has its plus')
  eq(tile('Stretch').kind, 'boxes', 'Stretch is day boxes')
  eq(`${tile('Stretch').value} ${tile('Stretch').unit}`, '5 days running', '5 days running')
  eq(tile('Stretch').chart.days.join(','), 'missed,done,done,done,done,done,pending', "this week's boxes")
  eq(tile('Mood').kind, 'line', 'Mood is a line')
  eq(tile('Mood').meta, 'Average 3.3 · not rated today', 'Mood meta (D5)')
  eq(tile('Mood').metaShort, 'Average 3.3', 'Mood meta on desktop (DD3)')
  eq(tile('Strength').kind, 'session', 'Strength is its last session')
  eq(tile('Strength').chart.rows.join(' | '), 'Squat 5×5 · 80 kg | Bench 5×5 · 55 kg', "Thursday's rows (DD3)")
  eq(tile('Strength').meta, '2 of 3 this week', 'Strength meta')
  eq(tile('Garden log').kind, 'quote', 'Garden log is its last note')
  eq(tile('Garden log').chart.when, 'Thursday', 'written Thursday')
  eq(tile('Weight').kind, 'trend', 'Weight is a trend')
  eq(tile('Weight').meta, '−0.6 kg this month', 'Weight moved this month (DD3)')
  eq(tile('Reading').kind, 'split', 'Reading is time by category')
  eq(tile('Reading').value, '4h 31m', 'Reading this week')
  eq(tile('Kitchen reno').kind, 'steps', 'a project is steps')
  eq(tile('Kitchen reno').caption, 'Next: Splashback', 'next step (D5)')
  const last = bt.tileModel(T('Run'), E('Run'), { now, weekOffset: -1, ctx })
  ok(last.chart.pending === false && last.value === '19.8', `last week has no pending bar and its own total: ${last.value}`)
})

await group("a tracker's page (D6)", () => {
  const h = tp.heroModel(T('Run'), E('Run'), { now, ctx })
  eq(`${h.label}|${h.value}|${h.unit}|${h.note}`, 'This week|14.1|of 20 km|5.9 km to go this week.', 'the head')
  ok(h.progress && h.progress.value === 14.1 && h.progress.max === 20, 'the bar')
  const m = tp.monthModel(T('Run'), E('Run'), now, now)
  eq(m.done.join(','), '2,4,7,9,11,15,17', 'October runs')
  eq(m.meta, '47.6 km · 7 days', 'the month total')
  eq(m.startWeekday, 3, 'October 2026 starts on a Thursday')
  eq(m.today, 18, 'today')
  ok(m.hasPrev && !m.hasNext, 'September is there, November is not yet')
  eq(tp.goalRowWords(T('Run')), '20 km a week', 'the goal row')
  eq(tp.goalRowWords(T('Water')), '8 glasses a day', 'a latest target reads per day')
  eq(tp.goalRowWords(T('Mood')), 'No goal', 'an open tracker')
  eq(tp.goalRowWords(T('Kitchen reno')), null, 'a project has steps, not a goal')
  eq(tp.askedIn(T('Run'), S.checkins.value.checkins).words, 'Evening check-in', 'asked in')
  eq(tp.askedIn(T('Reading'), S.checkins.value.checkins).words, 'Not in a check-in', 'not asked')
  eq(tp.askedIn(T('Mood'), S.checkins.value.checkins).list.length, 2, 'Mood is in two')
  const hw = tp.heroModel(T('Water'), E('Water'), { now, ctx })
  eq(`${hw.label} ${hw.value} ${hw.unit} · ${hw.note}`, 'Today 5 of 8 glasses · 3 glasses to go today.', 'Water head')
  const hk = tp.heroModel(T('Kitchen reno'), [], { now, ctx })
  eq(`${hk.value} · ${hk.note.split(',')[0]}`, '5 of 9 · Next: Splashback', 'project head')
  const foot = tp.mainAction(T('Run'), E('Run'), null, { ctx, now })
  eq(`${foot.quick.label} | ${foot.main.label}`, '5 km | Log Run', "the foot: the first preset and the main action")
  eq(tp.mainAction(T('Reading'), E('Reading'), null, { now }).main.kind, 'start', 'a clock starts')
  eq(tp.mainAction(T('Reading'), E('Reading'), { trackerUri: T('Reading').uri }, { now }).main.kind, 'stop', 'and stops')
  eq(tp.mainAction(T('Kitchen reno'), [], null, { ctx, now }).main.label, 'Mark Splashback done', 'the next manual step')
  const conn = { ...T('Weight'), value: { ...T('Weight').value, connection: { collection: 'app.bsky.feed.post' } } }
  ok(!tp.mainAction(conn, [], null, { now }).main && /logs itself/.test(tp.mainAction(conn, [], null, { now }).reason), 'connected: no action, a reason')
  const hist = tp.historyItems(T('Run'), E('Run'), { now, limit: 2 })
  eq(hist.map((x) => `${x.day} ${x.reading}${x.text ? ` ${x.text}` : ''}`).join(' | '), 'Yesterday 6.1 km | Thu 15 8.0 km Hill repeats. Legs gone.', 'history, newest first with notes')
  eq(tp.historyItems(T('Strength'), E('Strength'), { now, limit: 1 })[0].reading, 'Bench 5×5 · 55 kg', 'a dataset row reads as words')
  eq(tp.weekStats(T('Weight'), E('Weight'), now)[0].label, 'Average', 'a measurement averages, never totals')
})

await group('the log sheet (D4b)', () => {
  eq(lg.logDateFor('today', null, now), '2026-10-18', 'today')
  eq(lg.logDateFor('yesterday', null, now), '2026-10-17', 'yesterday')
  eq(lg.logDateFor('pick', '2026-10-14', now), '2026-10-14', 'a picked day')
  eq(lg.logDateFor('pick', '2026-10-19', now), null, 'never a future day')
  eq(lg.dayChoiceFor('2026-10-17', now), 'yesterday', 'a date back to its chip')
  const p = lg.amountPlan(T('Run'), E('Run'), '2026-10-18', { now })
  eq(p.mode, 'add', 'a summing goal adds')
  eq(p.initial, 5.9, 'it starts at what reaches the goal')
  eq(p.picks.map((x) => `${x.label}${x.sub ? ` (${x.sub})` : ''}`).join(', '), '5 km, 5.9 km (reaches 20), 10 km', 'the picks (D4b)')
  eq(lg.logLabel('amount', { value: 5.9, unit: 'km', scale: 1, plan: p }), 'Log 5.9 km', 'Log 5.9 km')
  const w = lg.numberWrite(T('Run'), p, '2026-10-18', 5.9, '')
  ok(w.call === 'logNumber' && w.value === 59 && w.opts.op === 'add' && w.opts.date === '2026-10-18', `adds 59 (scaled) today: ${JSON.stringify(w)}`)
  const past = lg.amountPlan(T('Run'), E('Run'), '2026-10-17', { now })
  ok(past.hint.includes('6.1 km already') && !past.picks.some((x) => x.sub), 'a past day says what it has and offers no reaching pick')
  const pw = lg.amountPlan(T('Weight'), E('Weight'), '2026-10-18', { now })
  ok(pw.mode === 'set' && pw.initial === 71.4 && /Saving changes it/.test(pw.hint), 'a measurement sets the day')
  eq(lg.logLabel('amount', { value: 71.2, unit: 'kg', scale: 1, plan: pw }), 'Set to 71.2 kg', 'and says so')
  ok(lg.numberWrite(T('Weight'), pw, '2026-10-18', 71.2, '').call === 'editDay', 'an existing day is edited')
  const edit = lg.amountPlan(T('Run'), E('Run'), '2026-10-17', { now, edit: true })
  ok(edit.mode === 'set' && edit.initial === 6.1, 'History edit sets the day it opened')
  const pc = lg.amountPlan(T('Water'), E('Water'), '2026-10-18', { now })
  ok(pc.initial === 6 && pc.step === 1, 'a count starts one past today')
  eq(lg.logKindOf(T('Mood')), 'rating', 'Mood rates')
  eq(lg.logKindOf(T('Garden log')), 'note', 'Garden log notes')
  eq(lg.logKindOf(T('Strength')), 'form', 'Strength is a form')
  eq(lg.logKindOf(T('Reading')), 'session', 'Reading is a session')
  eq(lg.privacyFor(T('Run')).text, 'Run is public, so this entry and its note will be too.', 'the public sentence (D4b)')
  ok(/off your profile.*looked up/.test(lg.privacyFor(T('Mood')).text), 'off your profile, honestly')
  eq(lg.sheetHeading(T('Run'), E('Run'), { now, ctx }).description, 'This week: 14.1 of 20 km', 'the line under the title')
  ok(/project/.test(lg.refusalFor(T('Kitchen reno'))), 'a project is ticked on its page')
  eq(lg.loggableTrackers(S.trackers).length, 9, 'the picker leaves the project out')
  ok(!lg.refusalFor(T('Run')), 'Run takes entries')
})

await group('the log sheet · its day, and what another day re-seeds (screens/log/logSeed.js)', () => {
  // History's Edit on a number day (no rkey): the day it opened, past midnight too.
  const late = new Date('2026-10-18T23:59:00')
  const past = new Date('2026-10-19T00:00:30')
  const day = lg.dayChoiceFor('2026-10-17', late)
  const picked = lg.logDateFor('yesterday', null, late)
  eq(ls.sheetDate({ edit: true, initialDate: '2026-10-17', day, picked, now: late }), '2026-10-17', 'an edit opened at 23:59 is on its day')
  eq(ls.sheetDate({ edit: true, initialDate: '2026-10-17', day, picked, now: past }), '2026-10-17', 'and stays on it after midnight (not 2026-10-18)')
  eq(ls.sheetDate({ edit: true, initialDate: '2026-10-18', day: 'today', now: past }), '2026-10-18', 'an edit of today stays on that day')
  eq(ls.sheetDate({ entry: { value: { date: '2026-10-12' } }, edit: true, initialDate: '2026-10-17', now }), '2026-10-12', 'an entry keeps its own day')
  eq(ls.sheetDate({ day: 'yesterday', now }), '2026-10-17', 'a new entry follows the day picker')
  eq(ls.sheetDate({ day: 'pick', picked: '2026-10-14', now }), '2026-10-14', 'a picked day')
  eq(ls.sheetDate({ day: 'pick', picked: '2026-10-20', now }), null, 'never a future day')
  // A day change keeps what was typed; only an untouched figure reads the new day's.
  const at = (date, o = {}) => ({ uri: 'at://me/run', rkey: null, date, found: false, ...o })
  eq(ls.reseedFor(null, at('2026-10-18')), 'all', 'the first seed is everything')
  eq(ls.reseedFor(at('2026-10-18'), at('2026-10-18')), '', 'the same subject: nothing')
  eq(ls.reseedFor(at('2026-10-18'), at('2026-10-17')), 'day', 'another day: its figure, nothing typed')
  eq(ls.reseedFor(at('2026-10-18'), at('2026-10-17'), { figureTouched: true }), '', 'another day after the figure was changed: it stays')
  eq(ls.reseedFor(at('2026-10-18'), at('2026-10-18', { uri: 'at://me/water' })), 'all', 'another tracker: everything')
  eq(ls.reseedFor(at('2026-10-18', { rkey: 'a' }), at('2026-10-18', { rkey: 'b' })), 'all', 'another entry: everything')
  eq(ls.reseedFor(at('2026-10-18', { rkey: 'a' }), at('2026-10-12', { rkey: 'a', found: true })), 'all', 'the entry turning up: everything, from it')
  eq(ls.reseedFor(at('2026-10-12', { rkey: 'a', found: true }), at('2026-10-12', { rkey: 'a' })), '', 'the entry going from the store mid-edit: what was typed stays')
})

await group('one figure everywhere (review fixes)', () => {
  // A summed goal that is not weekly: the tile, the row and the head all read the goal engine.
  const days = ['2026-10-05', '2026-10-06', '2026-10-12', '2026-10-13', '2026-10-14', '2026-10-15', '2026-10-16', '2026-10-17', '2026-10-18']
  const drink = (period) => ({
    uri: `at://did:plc:t/to.atpota.tracker.number/${period}`,
    substrate: 'number',
    value: {
      name: 'Juice',
      inputMethod: 'value',
      unit: 'L',
      scale: 1,
      goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: period === 'day' ? 20 : 1000, ...(period === 'all' ? {} : { period, scope: 'current' }) },
    },
  })
  const es = days.map((d) => ({ rkey: d, value: { date: d, value: 15 } }))
  for (const period of ['day', 'month', 'all']) {
    const t = drink(period)
    const tile = bt.tileModel(t, es, { now, ctx })
    const hero = tp.heroModel(t, es, { now, ctx })
    const row = bt.rowReading(t, es, { now, ctx })
    eq(tile.value, hero.value, `${period}: the tile's figure is the head's`)
    ok(row.startsWith(`${hero.value} of`), `${period}: the row reads the head's figure: ${row} vs ${hero.value}`)
  }
  eq(bt.tileModel(drink('day'), es, { now, ctx }).note, '0.5 L to go today', 'a daily sum says today')
  eq(bt.tileModel(drink('all'), es, { now, ctx }).note, '86.5 L to go', 'an all-time sum has no scope')
  eq(bt.tileModel(T('Run'), E('Run'), { now, ctx }).value, '14.1', 'a weekly sum still adds the week')

  // A latest target that is not per day reads the last reading, never a false 0.
  const scale = {
    uri: 'at://did:plc:t/to.atpota.tracker.number/scale',
    substrate: 'number',
    value: { name: 'Scale', visibility: 'public', inputMethod: 'value', unit: 'kg', scale: 1, goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'decrease', targetValue: 700 } },
  }
  const morning = new Date('2026-10-18T07:00:00')
  const weigh = [{ rkey: 'a', value: { date: '2026-10-17', value: 718 } }]
  const hs = tp.heroModel(scale, weigh, { now: morning })
  eq(`${hs.label}|${hs.value}|${hs.unit}|${hs.note}`, 'Latest|71.8|of 70 kg|1.8 kg to lose.', 'the head reads the last weigh-in')
  eq(bt.rowReading(scale, weigh, { now: morning }), '71.8 of 70 kg', 'and so does the row')
  eq(bt.tileModel(scale, weigh, { now: morning }).value, '71.8', 'and the tile')
  eq(tp.heroModel(scale, [], { now: morning }).value, null, 'nothing logged prints nothing')
  eq(tp.heroModel(T('Water'), E('Water'), { now, ctx }).value, '5', 'a per-day target still reads today')

  // The same target as another client writes it, with a daily cadence or a
  // day period: a weight to come down to is still a reading, never today's
  // 0 read as met before the weigh-in (deriveGoalStatus says 71.8, not met).
  for (const extra of [{ cadence: { frequency: 'daily' } }, { period: 'day', scope: 'current' }, { cadence: { frequency: 'daily' }, period: 'day' }]) {
    const tag = JSON.stringify(extra)
    const daily = { ...scale, value: { ...scale.value, goal: { ...scale.value.goal, ...extra } } }
    const st = deriveGoalStatus(daily, weigh, { now: morning })
    eq(`${st.current}|${st.met}`, '71.8|false', `${tag}: the engine reads the last weigh-in`)
    eq(tp.latestPerDay(daily.value.goal), false, `${tag}: a decrease is not a per-day benchmark`)
    eq(tp.goalScopeOf(daily.value.goal), null, `${tag}: so it has no day scope`)
    const hd = tp.heroModel(daily, weigh, { now: morning })
    eq(`${hd.label}|${hd.value}|${hd.unit}|${hd.note}`, 'Latest|71.8|of 70 kg|1.8 kg to lose.', `${tag}: the head reads the last weigh-in`)
    eq(bt.rowReading(daily, weigh, { now: morning }), '71.8 of 70 kg', `${tag}: and so does the row`)
    const tl = bt.tileModel(daily, weigh, { now: morning })
    eq(`${tl.value}|${tl.unit}`, '71.8|kg', `${tag}: and the tile`)
    eq(tp.goalRowWords(daily), '70 kg', `${tag}: the goal row has no "a day"`)
    eq(tp.heroModel(daily, [], { now: morning }).value, null, `${tag}: nothing logged prints nothing`)
    // Once today is weighed, every surface reads today's figure.
    const today = [...weigh, { rkey: 'b', value: { date: '2026-10-18', value: 699 } }]
    const ht = tp.heroModel(daily, today, { now: morning })
    eq(`${ht.value}|${ht.note}`, '69.9|At or under 70 kg.', `${tag}: today's weigh-in under the target`)
    eq(deriveGoalStatus(daily, today, { now: morning }).met, true, `${tag}: and the engine agrees`)
    eq(bt.rowReading(daily, today, { now: morning }), '69.9 of 70 kg', `${tag}: the row too`)
  }
  // A climbing per-day target keeps its day, whatever writes it.
  const glasses = { ...T('Water'), value: { ...T('Water').value, goal: { ...T('Water').value.goal, direction: undefined } } }
  eq(tp.latestPerDay(glasses.value.goal), true, 'no direction climbs, so it is per day')
  eq(tp.goalRowWords(glasses), '8 glasses a day', 'and says so')

  // History's Edit can clear a note; a fresh log over a logged day keeps it.
  const pe = { mode: 'set', existing: 8 }
  eq(lg.numberWrite(T('Run'), pe, '2026-10-15', 8, '', { seededNote: true }).opts.note, '', 'an emptied note clears')
  eq(lg.numberWrite(T('Run'), pe, '2026-10-15', 8, '').opts.note, undefined, 'an unseen note is kept')

  // Asked in: paused check-ins do not ask; names never double "check-in".
  eq(tp.askedIn(T('Mood'), S.checkins.value.checkins).words, 'Evening check-in', 'the paused Mood check-in is left out')
  eq(tp.askedIn(T('Mood'), [{ id: 'm', name: 'Mood', trackers: [T('Mood').uri], paused: true }]).words, 'Mood check-in, paused', 'only a paused one says so')
  eq(tp.askedIn(T('Run'), [{ id: 'x', name: 'Morning check-in', trackers: [T('Run').uri] }]).words, 'Morning check-in', 'no "check-in check-in"')
  eq(tp.askedIn(T('Run'), [{ id: 'x', name: 'Morning', trackers: [T('Run').uri] }, { id: 'y', name: 'Evening', trackers: [T('Run').uri] }]).words, 'Morning and Evening', 'two by name')

  // Words.
  eq(tp.visibilityOf({ uri: 'at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/1', value: {} }).word, 'A private space', 'the space word (spec §7)')
  ok(/Sep/.test(tp.historyItems(T('Run'), E('Run'), { now }).find((x) => x.date < '2026-10-01')?.day || ''), 'an earlier month carries its month')
  eq(tp.historyItems(T('Run'), E('Run'), { now }).find((x) => x.date === '2026-10-15')?.day, 'Thu 15', 'this month does not')
  eq(lg.sheetHeading(T('Garden log'), E('Garden log'), { now, ctx }).title, 'Add a note to Garden log', 'a note sheet says so')
  eq(lg.sheetHeading(T('Mood'), E('Mood'), { now, ctx }).title, 'Rate Mood', 'a rating sheet rates')
  eq(lg.sheetHeading(T('Run'), E('Run'), { now, ctx }).title, 'Log Run', 'an amount logs')
  eq(tp.mainAction(T('Mood'), E('Mood'), null, { now }).main.label, 'Rate Mood', 'the foot rates too')
  const st = tp.mainAction(T('Stretch'), [], null, { now }).quick
  ok(st.label === 'Mark done' && st.pressed === false, `an undone yes/no offers Mark done: ${st.label}`)
  // A foot's name starts with the words it shows (WCAG 2.5.3, P7.3).
  eq(st.ariaLabel, 'Mark done: Stretch today', 'Mark done is named by its words first')
  const stDone = tp.mainAction(T('Stretch'), [{ rkey: 'd', value: { date: NOW_ISO.slice(0, 10), value: 1 } }], null, { now }).quick
  ok(stDone.label === 'Done' && stDone.ariaLabel === 'Done: Stretch today. Undo', `done says Done first: ${stDone.ariaLabel}`)
  eq(tp.mainAction(T('Reading'), E('Reading'), null, { now }).quick.ariaLabel, 'Add past session for Reading', 'Add past')
  eq(tp.mainAction(T('Strength'), E('Strength'), null, { now }).quick.ariaLabel, 'Same again: Thursday’s session', 'Same again')
  for (const n of ['Reading', 'Strength']) {
    // Two entries of a day differ by their time in a control's name ("Thu 15, 20:41").
    const names = tp.historyItems(T(n), E(n), { now }).map((x) => [x.day, x.at].filter(Boolean).join(', '))
    ok(new Set(names).size === names.length && names.every((x) => /, \d\d:\d\d$/.test(x)), `${n}'s entries have names of their own: ${names.slice(0, 4).join(' | ')}`)
  }
  eq(tp.historyItems(T('Run'), E('Run'), { now })[0].at, '', 'a number has one entry a day: no time')
  const conn = { ...T('Weight'), value: { ...T('Weight').value, connection: { collection: 'com.example.scale.reading' } } }
  ok(!/com\.example/.test(tp.mainAction(conn, [], null, { now }).reason + lg.refusalFor(conn)), 'a connected source is never an NSID')
  ok(/Bluesky posts/.test(lg.refusalFor({ ...conn, value: { ...conn.value, connection: { collection: 'app.bsky.feed.post' } } })), 'a known source by name')
  eq(lg.longDay('2026-10-17', 'en-GB'), 'Saturday 17 October', 'a long day in a locale')

  // The foot's quick pick follows the sum-goal rule: Run's "5 km" adds.
  const runPick = tp.mainAction(T('Run'), E('Run'), null, { ctx, now }).quick
  const pw2 = lg.presetWrite(T('Run'), runPick.preset)
  ok(pw2.opts.op === 'add' && pw2.value === 50 && /^Add 5 km to Run/.test(runPick.ariaLabel), `a summed goal's pick adds: ${JSON.stringify(pw2)} ${runPick.ariaLabel}`)
  eq(lg.presetWrite(T('Weight'), { value: 714, op: 'set' }).opts.op, 'set', 'a measurement pick sets')

  // Track this too drops what acts for the owner.
  const foreign = tp.foreignCopy({ name: 'X', share: { enabled: true, every: 1 }, engagement: 'mutuals', milestones: [{ id: 'a', title: 'Step', trackerUri: 'at://did:plc:o/to.atpota.tracker.number/1', done: true }] })
  ok(!('share' in foreign) && !('engagement' in foreign) && !foreign.milestones[0].trackerUri && foreign.milestones[0].done === false && foreign.milestones[0].title === 'Step', `a foreign copy: ${JSON.stringify(foreign)}`)
})

await group('states and loose ends (P6.18)', async () => {
  // A connected count reads as a count: totals, never a measurement's average
  // (data-map §2.13), and one record is singular.
  const fc = await buildFixture(undefined, now, { variant: 'connected' })
  const C = fc.snapshot
  const posts = C.trackers.find((t) => t.value.name === 'Posts')
  const pe = C.entriesByTracker[posts.uri] || []
  const ws = tp.weekStats(posts, pe, now)
  eq(ws.map((r) => r.label).join(','), 'Total,Best day,Days logged', 'a connected count totals its week')
  eq(ws[0].value, '12 posts', 'its week, in posts')
  eq(tp.monthModel(posts, pe, now, now).meta, '20 posts · 11 days', 'its month adds up too')
  const one = [{ value: { date: '2026-10-18', value: 1, auto: true } }]
  eq(tp.weekStats(posts, one, now)[0].value, '1 post', 'one post, singular (week)')
  eq(tp.weekStats(posts, one, now)[1].value, '1 post', 'one post, singular (best day)')
  eq(tp.monthModel(posts, one, now, now).meta, '1 post · 1 day', 'one post, singular (month)')
  eq(tp.historyItems(posts, one, { now })[0].reading, '1 post', 'one post, singular (history)')
  const h = tp.heroModel(posts, one, { now, ctx })
  eq(`${h.value} ${h.unit} · ${h.note}`, '1 post · 1 post this week.', 'one post, singular (the head)')
  // A tracker that can never be asked has no "Asked in" row.
  ok(tp.askedIn(posts, C.checkins?.value?.checkins || []).never === true, 'one that logs itself is never asked')
  ok(tp.askedIn({ uri: 'at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/1', substrate: 'number', value: {} }, []).never === true, 'nor one in a space')
  ok(tp.askedIn(T('Reading'), S.checkins.value.checkins).never === false, 'one that could be is')

  // A list's entries by how it is logged: notes, a journal's entries, picks.
  const fj = await buildFixture(undefined, now, { variant: 'journal' })
  const J = fj.snapshot
  const sky = J.trackers.find((t) => t.value.name === 'Sky')
  const se = J.entriesByTracker[sky.uri] || []
  const hs = tp.heroModel(sky, se, { now })
  ok(hs.unit === 'picks' && /^Last pick /.test(hs.note), `a pick-a-word list says picks: ${hs.unit} · ${hs.note}`)
  ok(/picks$/.test(tp.monthModel(sky, se, now, now).meta), 'and so does its month')
  ok(/^Last pick /.test(bt.rowReading(sky, se, { now })), 'and its row')
  ok(/picks this week$/.test(bt.tileModel(sky, se, { now }).meta), 'and its tile')
  eq(tp.heroModel(T('Garden log'), E('Garden log'), { now }).unit, 'notes', 'a note list still says notes')
  const journal = { ...T('Garden log'), value: { ...T('Garden log').value, inputMethod: 'composer' } }
  eq(tp.heroModel(journal, [], { now }).note, 'No entries yet.', 'a journal says entries')
  eq(tp.listWords({ substrate: 'list', value: { inputMethod: 'choice' } }).none, 'Nothing picked yet.', 'nothing picked')

  // Folders: an empty folder keeps its heading on the list (where it is edited), never on the board.
  const folders = [
    ...S.folders,
    { uri: 'at://did:plc:x/to.atpota.tracker.folder/empty', value: { name: 'Later', members: [] } },
    { uri: 'at://did:plc:x/to.atpota.tracker.folder/old', value: { name: 'Old', members: [`${T('Run').uri}-archived`] } },
  ]
  const withArchived = [...S.trackers.filter((t) => t.value.name !== 'Weight'), { uri: `${T('Run').uri}-archived`, substrate: 'number', value: { name: 'Old run', archivedAt: '2026-10-01T00:00:00Z' } }]
  const board = bg.folderGroups(withArchived, folders)
  ok(!board.some((g) => g.title === 'Later' || g.title === 'Old'), 'the board leaves empty folders out')
  const list = bg.folderGroups(withArchived, folders, { withEmpty: true })
  const later = list.find((g) => g.title === 'Later')
  ok(later && later.trackers.length === 0 && later.empty === 'Nothing in it yet.', `an empty folder keeps its place: ${JSON.stringify(later)}`)
  eq(list.find((g) => g.title === 'Old')?.empty, 'Its trackers are archived.', 'one holding only archived trackers says so')
  eq(list.map((g) => g.title).join(','), 'Body,Home,Later,Old', 'in folder order')
  const loose = bg.folderGroups([...S.trackers, { uri: 'at://did:plc:x/to.atpota.tracker.number/loose', substrate: 'number', value: { name: 'Loose' } }], folders, { withEmpty: true })
  ok(loose[loose.length - 1].kind === 'none' && loose[loose.length - 1].title === 'In no folder', 'In no folder stays last')
  eq(bg.folderGroups(S.trackers, [], { withEmpty: true })[0].title, null, 'no folders: one untitled group')
  const twice = [...S.folders, { uri: 'at://did:plc:x/to.atpota.tracker.folder/mind', value: { name: 'Mind', members: [T('Meditate').uri, T('Mood').uri] } }]
  eq(bg.countTrackers(bg.folderGroups(S.trackers, twice)), S.trackers.filter((t) => !t.value.archivedAt).length, 'a tracker in two folders counts once')
  // The folder sheet keeps what it didn't offer, and moves one place at a time.
  const pickList = bg.folderPickList([...S.trackers, { uri: 'at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/9', space: 's', value: { name: 'Pulse' } }])
  ok(!pickList.some((t) => t.value.name === 'Pulse') && !pickList.some((t) => t.value.archivedAt), 'a folder offers public, live trackers only')
  eq(bg.folderMembersToSave(['c1', 'a', 'chal', 'b'], ['b', 'a', 'n'], ['a', 'b', 'n']).join(','), 'b,a,n,c1,chal', 'chosen first in order, then what it held unlisted')
  eq(bg.folderMembersToSave([], ['a', 'a', ''], ['a']).join(','), 'a', 'no repeats, no blanks')
  eq(bg.moveMember(['a', 'b', 'c'], 'c', -1).join(','), 'a,c,b', 'up one')
  const same = ['a', 'b']
  ok(bg.moveMember(same, 'a', -1) === same, 'at an end it stays')
  // A record of yours the store doesn't hold: an absence proves something only after a whole load.
  const ms = tp.missingState
  eq(ms({ status: 'loading' }), 'wait', 'the first load in flight: wait')
  eq(ms({ status: 'error' }, true), 'failed', 'a failed first load with nothing kept: Try again')
  eq(ms({ status: 'error' }, false), 'offline', 'and offline it waits for the connection')
  eq(ms({ status: 'ready', loadedAt: null, settledAt: null }, true), 'wait', 'a snapshot, its load still out: wait')
  eq(ms({ status: 'ready', loadedAt: null, settledAt: 5 }, true), 'failed', 'a snapshot whose load failed: not gone, Try again')
  eq(ms({ status: 'ready', loadedAt: null, settledAt: null }, false), 'offline', 'a snapshot, offline: needs a connection')
  eq(ms({ status: 'ready', loadedAt: 4, settledAt: 5 }, false), 'gone', 'a whole load came back without it: gone')
  // Someone else's record whose read threw: an answer of no is missing, no answer is a retry.
  const rf = tp.remoteReadFailure
  const httpErr = (status) => Object.assign(new Error(`getRecord ${status}`), { status })
  eq(rf(httpErr(400)), 'missing', 'the PDS has no such record (400)')
  eq(rf(httpErr(404)), 'missing', 'or 404')
  eq(rf(httpErr(502)), 'failed', 'its PDS erring: Try again')
  eq(rf(new Error('PLC directory lookup failed: HTTP 404')), 'missing', 'no such account in the PLC directory')
  eq(rf(new Error('PLC directory lookup failed: HTTP 410')), 'missing', 'a tombstoned account')
  eq(rf(new Error('PLC directory lookup failed: HTTP 503')), 'failed', 'the PLC directory down: Try again')
  eq(rf(new Error('Failed to resolve handle old.example.com: HTTP 400')), 'missing', 'a handle that no longer resolves')
  eq(rf(new Error('Unsupported DID method: did:key:z6Mk')), 'missing', 'a DID this app can’t resolve')
  eq(rf(new Error('No PDS endpoint found for did:plc:x (did:plc:x)')), 'missing', 'a DID with no PDS')
  eq(rf(new TypeError('Failed to fetch')), 'failed', 'a network error: Try again')
  eq(rf(new SyntaxError('Unexpected token <')), 'failed', 'an answer that isn’t JSON: Try again')
  // A tracker with nothing logged: the month says nothing (the head and the history do).
  eq(tp.monthModel(T('Run'), [], now, now).meta, '', 'nothing ever logged: no month words')
  eq(tp.monthModel(T('Run'), [{ value: { date: '2026-09-02', value: 50 } }], now, now).meta, 'Nothing yet', 'an empty month of a tracker with history still says so')
})

await group('a running clock ticks only the parts that print it (tick-1)', async () => {
  // useTrackerClock() re-renders its caller every second while any clock
  // runs. A tracker page's body and foot only ask whether a clock runs, and
  // where, so they pass { tick: false }; the figures that count the running
  // session tick through useLiveSeconds(running, tracker.uri), which ticks
  // only while the clock is on that tracker; TimeTop prints the elapsed time
  // (and another tracker's), so it keeps the tick.
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const calls = (code) => [...code.matchAll(/useTrackerClock\(([^)]*)\)/g)].map((m) => m[1].trim())
  const body = (code, head) => {
    const i = code.indexOf(head)
    if (i < 0) return ''
    const next = code.indexOf('\nexport ', i + head.length)
    const fn = code.indexOf('\nfunction ', i + head.length)
    const ends = [next, fn].filter((n) => n > 0)
    return code.slice(i, ends.length ? Math.min(...ends) : undefined)
  }
  const still = (args) => args.length > 0 && args.every((a) => /^\{\s*tick:\s*false\s*\}$/.test(a))
  for (const rel of ['src/screens/tracker/TrackerFoot.jsx', 'src/screens/tracker/time/TimeFoot.jsx']) {
    ok(still(calls(src(rel))), `${rel}: reads the clock with { tick: false } (got ${JSON.stringify(calls(src(rel)))})`)
  }
  const tb = src('src/screens/tracker/TrackerBody.jsx')
  const tbody = body(tb, 'export default function TrackerBody(')
  ok(tbody && !/useTrackerClock\(|useLiveSeconds\(/.test(tbody), 'TrackerBody itself reads no clock: a clock elsewhere leaves the whole body still')
  ok(still(calls(tb)) && /useLiveSeconds\(running, tracker\.uri\)/.test(tb), 'the inspector figure ticks alone, through useLiveSeconds on its own tracker')
  const tp2 = src('src/screens/tracker/time/TimeParts.jsx')
  const parts = body(tp2, 'export default function TimeParts(')
  ok(still(calls(parts)) && /useLiveSeconds\(running, tracker\.uri\)/.test(parts), 'TimeParts ticks only while the clock runs on its tracker (the week split counts the running share)')
  const top = calls(body(tp2, 'export function TimeTop('))
  ok(top.length > 0 && top.every((a) => a === ''), 'TimeTop keeps the tick: it prints the elapsed time')
})

await group('a tracker whose group closed: what the store still lets through stays live (wave 4 verify)', async () => {
  // The store's exceptions to a closed group's refusal: a clock already
  // running still stops (its session is kept, never lost), and deletions go
  // through (they tidy your own copy). The locked foot and More keep those live.
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const foot = src('src/screens/tracker/TrackerFoot.jsx')
  const locked = foot.slice(foot.indexOf('function LockedFoot('), foot.indexOf('export default function TrackerFoot('))
  ok(/main\?\.kind === 'stop'/.test(locked) && /onClick=\{\(\) => stopClockWithToast\(\)\}/.test(locked), 'V1: the locked foot keeps Stop live on a running clock (else Discard is the only way out)')
  const more = src('src/screens/tracker/settings/MoreSection.jsx')
  ok(/onClick=\{\(\) => setConfirm\(true\)\}>\s*\n\s*Delete \{name\}/.test(more) && !/locked\(\(\) => setConfirm\(true\)\)/.test(more), 'V2: More’s Delete is never held for a closed group (the store deletes there)')
})

await group('the log sheet’s privacy sentence names where the tracker is (F2-4)', async () => {
  const at = (type, skey = 'self', authority = 'did:plc:me') => `at://${authority}/space/to.atpota.tracker.${type}/${skey}/did:plc:me/to.atpota.tracker.number/3rides`
  const rides = (type, skey, authority) => ({ uri: at(type, skey, authority), substrate: 'number', value: { name: 'Rides' } })
  const hosted = rides('hostedGroup', 'self', 'did:plc:group')
  // A group host's group its admins opened to anyone (readableBy public, spaceStore's row `open`).
  const open = lg.privacyFor(hosted, 'entry and its note', { group: { kind: 'hosted', open: true } })
  eq(open.text, 'Rides’s group is open to anyone, so anyone can read this entry and its note.', 'opened to anyone: anyone reads it')
  ok(open.open === true && open.kind === 'space', 'still a space (the not-encrypted sentence follows)')
  eq(lg.privacyFor(hosted, 'match', { group: { kind: 'hosted', open: false } }).text, 'Rides is in a group, so only the people its admins let in can ask for this match.', 'a group host’s private group')
  eq(lg.privacyFor(hosted).text, 'Rides is in a group, so only the people its admins let in can ask for this entry.', 'its row not known: its admins decide')
  eq(lg.privacyFor(rides('group', '3kgroup', 'did:plc:me')).text, 'Rides is in a private group, so only its members can ask for this entry.', 'a group this app made')
  eq(lg.privacyFor(rides('personal')).text, 'Rides is in your private space, so only you can ask for this entry.', 'your own space: only you')
  for (const p of [open, lg.privacyFor(hosted), lg.privacyFor(rides('group', '3kgroup')), lg.privacyFor(rides('personal'))]) ok(!/—/.test(p.text), `plain: ${p.text}`)
  ok(!/space/.test(lg.privacyFor(rides('group', '3kgroup')).text) && !/space/.test(lg.privacyFor(hosted).text), 'a group is never called a space')
  // The page's "Who can see it" row, told the same row (spacesView#trackerVisibility).
  const V = await import('../src/utils/spacesView.js')
  eq(V.trackerVisibility(tp.visibilityOf(hosted), { kind: 'hosted', open: true }).word, 'Open to anyone', 'the row says who can')
  eq(V.trackerVisibility(tp.visibilityOf(hosted), { kind: 'hosted', open: false }).word, 'A private group', 'a private one is a private group, never a space (wave 5c item 17)')
  eq(V.trackerVisibility(tp.visibilityOf(T('Run')), { kind: 'hosted', open: true }).word, 'Public', 'a public tracker is as it was')
  // The sheets read the group's row from spaceStore (LogSheet, the match sheets).
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  ok(/privacyFor\(tracker, kind === 'match'[^\n]*, \{ group \}\)\n/.test(src('src/screens/log/LogSheet.jsx')), 'the log sheet passes the group')
  for (const f of ['src/screens/tracker/game/MatchSheet.jsx', 'src/screens/tracker/game/GameFoot.jsx']) ok(/useEntryPrivacy\(tracker, 'match'\)/.test(src(f)) && !/privacyFor\(/.test(src(f)), `${f}: through useEntryPrivacy`)
  ok(/trackerVisibility\(visibilityOf\(tracker\), group\)/.test(src('src/screens/tracker/TrackerBody.jsx')) && /groupRowFor\(space, sp\)/.test(src('src/screens/tracker/TrackerBody.jsx')), 'the page’s row reads the group’s row (visits too)')
  ok(/trackerVisibility\(\{ kind: 'space', word: 'A private space' \}, row\)\.word/.test(src('src/screens/tracker/settings/WhoFields.jsx')), 'and so does Sharing in its settings')
})

await group('a refused save never says Saved (I4)', async () => {
  // useTrackerSettings#save, More's Archive, the foot's repeat, the session
  // edit, a challenge's edit and a folder's: each checks the store's answer
  // before its success words ({ ok: false } is CLOSED_REFUSAL and the rest).
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const hook = src('src/hooks/useTrackerSettings.js')
  const save = hook.slice(hook.indexOf('const save = useCallback('), hook.indexOf('const reset = useCallback('))
  ok(/const res = await updateTracker\(cur, p\)\s*\n[^\n]*\n[^\n]*\n\s*if \(res\?\.ok === false\) return false/.test(save), 'settings: a refused tracker write returns before Saved, the edit kept')
  ok(save.indexOf('res?.ok === false') < save.indexOf("pushToast(partly ?"), 'and the check comes before the toast')
  ok(/toggleCheckinTracker\(id, uri\)\) == null\) partly = true/.test(save) && /toggleFolderMember\(folder, uri\)\)\?\.ok === false\) partly = true/.test(save), 'a refused check-in or folder change is not a whole save')
  ok(/const res = await toggleArchive\(tracker\)\s*\n[^\n]*\n\s*if \(res\?\.ok === false\) return/.test(src('src/screens/tracker/settings/MoreSection.jsx')), 'More: Archive checks before "is archived"')
  ok(/const res = await addRow\(tracker, \{ fields: row\.value\.fields \}\)[\s\S]{0,160}if \(res\?\.ok === false\) break/.test(src('src/screens/tracker/TrackerFoot.jsx')), 'the foot: the repeat counts only rows that went')
  ok(/const res = await editTimeEntry\(tracker, entry, patch\)\s*\n\s*if \(res\?\.ok\) done\('Saved the session'\)/.test(src('src/screens/log/LogSheet.jsx')), 'the log sheet: a session edit checks first')
  ok(/const put = await updateChallenge\(challenge, res\.fields\)[\s\S]{0,140}if \(put\?\.ok === false\) return/.test(src('src/screens/challenge/Challenge.jsx')), 'a challenge’s edit checks first')
  ok(/\(await updateFolder\(folder, \{ name: trimmed, members \}\)\)\?\.ok === false\) return/.test(src('src/screens/trackers/FolderTools.jsx')), 'a folder’s edit checks first')
})

await group('a closed group: the match in play and the running clock only read (wave 4 still open)', async () => {
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const game = src('src/screens/tracker/game/GameParts.jsx')
  const top = game.slice(game.indexOf('export function GameTop('), game.indexOf('export default function GameParts('))
  ok(/const readOnly = !!tracker\.value\?\.archivedAt \|\| !!closedLockOf\(tracker\)/.test(top), 'GameTop reads the lock')
  ok(/editable=\{!readOnly\}/.test(top) && /readOnly \? undefined : \(/.test(top) && !/editable=\{!archived\}/.test(top), 'no scoring, Change or Discard there')
  const time = src('src/screens/tracker/time/TimeParts.jsx')
  const here = time.slice(time.indexOf('function RunningHere('), time.indexOf('function useTrackerConflicts('))
  ok(/const locked = !!closedLockOf\(tracker\)/.test(here) && /\{!compact && !locked && \(/.test(here), 'the running clock’s Discard goes (Stop in the foot still ends it)')
  ok(/tracker\.value\?\.archivedAt \|\| closedLockOf\(tracker\) \? undefined/.test(time), 'today’s sessions only read')
  const V = await import('../src/utils/spacesView.js')
  const foot = src('src/screens/tracker/TrackerFoot.jsx')
  ok(/\{stops \? `\$\{lock\.line\} \$\{CLOSED_STOP_WORDS\}` : lock\.line\}/.test(foot), 'beside a live Stop, the line says Stop still works')
  eq(V.CLOSED_STOP_WORDS, 'Stop still works, and keeps the session on this device.', 'its words')
})

await group('an uncounted distinct connection names the values, not the records (wave 4 still open)', async () => {
  const { connectionNoteWords } = await import('../src/screens/tracker/settings/connectionNote.js')
  const plays = connectionNoteWords('uncounted', { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName' })
  ok(plays && !/which ones are new/.test(plays.settings), 'never "which ones": the plays aren’t what is new')
  ok(/which values are new/.test(plays.settings), `the values in its field are (${plays?.settings})`)
  ok(/but it counts every /.test(plays.settings), 'and a count of the records says it counts something else')
  eq(connectionNoteWords('uncounted', { collection: 'app.bsky.feed.post', metric: 'distinct', field: 'langs' }).settings, 'There are too many posts to tell which values are new, so nothing new is counted. Counting how many posts there are would work, but it counts every post, not just new values.', 'the words')
  ok(!/—/.test(plays.settings), 'no em dash')
})

await group('wave 5c: a group is never a space on a row; a closed clock only reads; refusals never say done; stale words fit a cut read; an uncounted connection prints no 0', async () => {
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const V = await import('../src/utils/spacesView.js')
  // Item 17: a row says where a space tracker is (spacesView#spaceRowWord).
  const at = (form) => ({ ...T('Water'), uri: `at://${form}/did:plc:x/to.atpota.tracker.number/w` })
  const own = at('did:plc:x/space/to.atpota.tracker.personal/self')
  const crew = at('did:plc:owner/space/to.atpota.tracker.group/3kgroup')
  const hosted = at('did:plc:host/space/to.atpota.tracker.hostedGroup/self')
  eq(V.spaceRowWord(own), 'your private space', 'your own space')
  eq(V.spaceRowWord(crew), 'private group', 'a group this app made')
  eq(V.spaceRowWord(hosted, { kind: 'hosted', open: false }), 'private group', 'a group host’s private group')
  eq(V.spaceRowWord(hosted, { kind: 'hosted', open: true }), 'open to anyone', 'one its admins opened to anyone')
  eq(V.spaceRowWord(hosted), 'private group', 'its row not known: private')
  eq(V.spaceRowWord(T('Water')), '', 'not in a space: nothing')
  ok(/ · private group$/.test(bt.rowReading(crew, E('Water'), { now, ctx })), `Trackers’ row in a group (${bt.rowReading(crew, E('Water'), { now, ctx })})`)
  ok(/ · open to anyone$/.test(bt.rowReading(hosted, E('Water'), { now, ctx, group: { kind: 'hosted', open: true } })), 'Trackers’ row in a group opened to anyone')
  ok(/ · your private space$/.test(bt.rowReading(own, E('Water'), { now, ctx })), 'Trackers’ row in your own space')
  ok(!/space/.test(bt.rowReading(crew, E('Water'), { now, ctx })), 'a group’s row never says space')
  eq(V.trackerVisibility(tp.visibilityOf(crew), { kind: 'own' }).word, 'A private group', '"Who can see it" for a group')
  eq(V.trackerVisibility(tp.visibilityOf(own), null).word, 'A private space', '"Who can see it" for your own space keeps the spec’s word')
  ok(/value=\{trackerVisibility\(\{ kind: 'space', word: 'A private space' \}, group \|\| /.test(src('src/screens/tracker/RemoteTracker.jsx')), 'someone’s tracker in a group says where it is too')
  for (const rel of ['src/screens/trackers/TrackerListRow.jsx', 'src/screens/home/HomeToday.jsx']) ok(/groupRowFor\(space, sp\)/.test(src(rel)), `${rel}: the row is told its group`)
  ok(/group: spaceOf\(t\) \? groupRowFor\(spaceOf\(t\), sp\) : null/.test(src('src/screens/log/LogSheet.jsx')), 'the log sheet’s picker too')

  // Item 16: on another page a clock in a group closed to you shows its category as words.
  const clock = src('src/app/RunningClock.jsx')
  ok(/const locked = !!closedLockOf\(tracker\)/.test(clock) && /const cats = locked \? \[\] : clock\.categories/.test(clock), 'the strip drops the category select for a closed group’s clock')

  // Item 18: a refused connection save or disconnect never says Connected or Disconnected.
  const ce = src('src/hooks/useConnectionEditor.js')
  ok(ce.indexOf("(await connectTracker(") > 0 && ce.indexOf("(await connectTracker(") < ce.indexOf("'Connected. "), 'save checks the store’s answer before “Connected”')
  ok(/if \(Object\.keys\(patch\)\.length && \(await updateTracker\(cur, patch\)\)\?\.ok === false\) return false/.test(ce), 'and the unit’s write before that')
  ok(/if \(\(await disconnectTracker\(tracker\)\)\?\.ok === false\) return false/.test(ce) && ce.indexOf('?.ok === false) return false\n    setEditing(false)\n    pushToast(\'Disconnected.') > 0, 'disconnect checks it before “Disconnected”')
  ok(/if \(await ed\.disconnect\(\)\) onDisconnected\?\.\(\)/.test(src('src/screens/tracker/settings/ConnectionSection.jsx')), 'the page keeps the connection when it was refused')

  // Item 19: a stale load's words fit a cut listing (it answered) and a server that didn't.
  const ln = src('src/screens/shared/LoadNotice.jsx')
  ok(/export const STALE_LINE = `These may be out of date: \$\{APP_NAME\} couldn’t read them all\.`/.test(ln) && /stale = STALE_LINE/.test(ln) && !/The server didn’t answer\.'/.test(ln), 'Trackers says it couldn’t read them all, not that the server didn’t answer')

  // Item 20: an uncounted (or undated) connection prints no 0 as a fact.
  const { connectionNoteWords, notedHero, notedTile } = await import('../src/screens/tracker/settings/connectionNote.js')
  const noted = connectionNoteWords('uncounted', { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName' })
  const hero = notedHero({ label: 'Today', value: '0', unit: 'artists', progress: null, note: '0 artists this week.' }, noted)
  eq(hero.value, null, 'the head prints no figure')
  eq(hero.note, 'New ones aren’t being counted.', 'it says new ones aren’t being counted')
  ok(!/\b0\b/.test(JSON.stringify(hero)), 'no 0 anywhere in the head')
  eq(notedHero({ label: 'Today', value: '3' }, null).value, '3', 'counting: the head as it is')
  const tile = notedTile({ kind: 'bars', value: '0', unit: 'artists', chart: { values: [0, 0] }, note: '0 this week', meta: 'x' }, noted)
  ok(!tile.value && !tile.chart && tile.note === 'New ones aren’t being counted', 'the board tile: no figure, no chart, the words')
  const auto = T('Water')
  ok(bt.rowReading(auto, E('Water'), { now, ctx, noted }).startsWith('New ones aren’t being counted'), 'Trackers’ row: the words in the figure’s place')
  ok(/notedHero\(heroModel\(/.test(src('src/screens/tracker/Tracker.jsx')), 'the tracker page’s head uses it')
  const body = src('src/screens/tracker/TrackerBody.jsx')
  ok(/notedHero\(heroModel\(/.test(body) && /if \(!rows\.length \|\| noted\) return null/.test(body), 'the inspector’s figure too, and no “This week” figures')
  ok(/rowReading\(tracker, entries, \{ now, ctx, running, liveSeconds, group, noted \}\)/.test(src('src/screens/trackers/TrackerListRow.jsx')), 'the list row passes the note')
  ok(/notedTile\(tileModel\(/.test(src('src/screens/trackers/BoardTile.jsx')), 'the board tile passes it')
})

await group('verify:ui (wave 5c): a connection that isn’t counting is said once on its page, by the head', async () => {
  const { readFileSync } = await import('node:fs')
  const body = readFileSync(new URL('../src/screens/tracker/TrackerBody.jsx', import.meta.url), 'utf8')
  // Every AboutRows sits under a head that says it (the page's hero, the
  // inspector's figure: notedHero), so the Counts row saying it too was the
  // same fact twice on one screen (spec §7, one fact, one place).
  const about = body.slice(body.indexOf('function AboutRows('), body.indexOf('function NumberWeek('))
  ok(about.length > 0 && !/subtitle=\{noted/.test(about), 'the Counts row doesn’t repeat “New ones aren’t being counted”')
  ok(/compact && <LiveFigure /.test(body) && /notedHero\(heroModel\(/.test(body), 'the inspector’s figure still says it (the page’s hero is checked above)')
})

await group('wave 6 (U4): a tracker’s settings preview reads as its row and tile do: its group, and a connection that isn’t counting', async () => {
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const PR = await import('../src/screens/tracker/settings/previewReadings.js')
  const hosted = { ...T('Water'), uri: 'at://did:plc:host/space/to.atpota.tracker.hostedGroup/self/did:plc:x/to.atpota.tracker.number/w' }
  const open = PR.previewReadings(hosted, E('Water'), { now, ctx, group: { kind: 'hosted', open: true } })
  ok(/ · open to anyone$/.test(open.subtitle), `a group its admins opened to anyone: ${open.subtitle}`)
  eq(open.subtitle, bt.rowReading(hosted, E('Water'), { now, ctx, group: { kind: 'hosted', open: true } }), 'the same line as its Trackers row')
  // A connection that isn't counting new ones: no figure, no chart, the words.
  const conn = { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName' }
  const noted = PR.previewNoted('uncounted', conn, { ...conn })
  ok(noted?.row === 'New ones aren’t being counted', 'the stored connection’s note, while the draft counts the same')
  const auto = T('Water')
  const r = PR.previewReadings(auto, E('Water'), { now, ctx, noted })
  ok(r.subtitle.startsWith('New ones aren’t being counted'), `the row’s words in the figure’s place: ${r.subtitle}`)
  ok(!r.tile.value && !r.tile.chart && r.tile.note === 'New ones aren’t being counted', 'the tile: no figure, no chart')
  eq(PR.previewNoted('uncounted', conn, { ...conn, field: 'trackName' }), null, 'a draft counting something else: the old note says nothing of it')
  eq(PR.previewNoted('uncounted', conn, null), null, 'a draft that disconnects: no note')
  eq(PR.previewNoted(null, conn, { ...conn }), null, 'counting: no note')
  const counting = PR.previewReadings(auto, E('Water'), { now, ctx })
  eq(counting.subtitle, bt.rowReading(auto, E('Water'), { now, ctx }), 'no note, no group: the row as it is')
  const hook = src('src/hooks/useTrackerSettingsPreview.js')
  ok(/const group = space \? groupRowFor\(space, sp\) : null/.test(hook) && /previewNoted\(note, tracker\.value\?\.connection, t\.value\?\.connection\)/.test(hook) && /previewReadings\(t, list, \{ now, ctx, group, noted \}\)/.test(hook), 'the hook passes the group row and the note')
})

await group('wave 6c G1: More’s Duplicate makes no copy in a group opened to anyone, and says why beside it', async () => {
  const { readFileSync } = await import('node:fs')
  const more = readFileSync(new URL('../src/screens/tracker/settings/MoreSection.jsx', import.meta.url), 'utf8')
  // verify:screens (wave 6e L1): through duplicateLockOf, which also tells copyLockOf whether writableGroups offers the group.
  ok(/const copyLock = duplicateLockOf\(tracker, sp\)/.test(more) && /return copyLockOf\(tracker, kind \? groupRowFor\(space, sp\) : null, \{ writable: /.test(more), 'reads the lock from the group’s row (spacesView#copyLockOf)')
  ok(/onClick=\{onDuplicate\}[^\n]*\{\.\.\.copyProps\}>\s*\n\s*Duplicate/.test(more) && !/onClick=\{(locked\()?duplicate\)?\}/.test(more), 'Duplicate goes through it, never straight to the copy')
  ok(/const onDuplicate = copyLock \? \(\) => pushToast\(copyLock\.line, 'info'\) : /.test(more), 'a press says why (it stays in reach, aria-disabled)')
  ok(/const copyProps = copyLock \? \{ 'aria-disabled': true, 'aria-describedby': lock \? lockId : copyId \} : \{\}/.test(more), 'and it is described by the line beside it')
  ok(/\{copyLock && !lock && \(\s*<p id=\{copyId\} className=\{s\.note\}>\s*\{copyLock\.line\}/.test(more), 'the open group’s line sits under it (a closed group’s is the one above)')
  ok(/onClick=\{locked\(archive\)\}/.test(more), 'Archive only edits what is there: the closed lock alone holds it')
})

await group('wave 6d K1: a tracker’s settings say where a space tracker is, a group never called a space', async () => {
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  // A user-facing string or JSX text that says "in a space" (comments aside).
  const saysSpace = (code) => [/"[^"\n]*\bin a space\b[^"\n]*"/, /'[^'\n]*\bin a space\b[^'\n]*'/, /`[^`\n]*\bin a space\b[^`\n]*`/, />[^<{}\n]*\bin a space\b[^<\n]*</].some((re) => re.test(code))
  const sharing = src('src/screens/tracker/settings/SharingSection.jsx')
  const who = src('src/screens/tracker/settings/WhoFields.jsx')
  const settings = src('src/screens/tracker/TrackerSettings.jsx')
  for (const [name, code] of [['SharingSection', sharing], ['WhoFields', who], ['TrackerSettings', settings]]) ok(!saysSpace(code), `${name} never says "in a space" to the reader`)
  ok(/It never posts to Bluesky, and it can’t be liked or replied to, so nothing here leaves \{groupKindOf\(spaceOf\(tracker\)\) \? 'the group' : 'your private space'\}\./.test(sharing), 'Sharing’s hard stop: your private space, or the group')
  ok(/export const engagementSpaceReason = \(place = ''\) => `A tracker in \$\{place \|\| SPACE_OR_GROUP\} can’t be liked or replied to\.`/.test(who), 'New tracker’s who step: words true of each place, as it passes none')
  // Final sweep S8: the unused constant is gone; every caller passes its place to engagementSpaceReason.
  ok(!/ENGAGEMENT_SPACE_REASON/.test(who), 'WhoFields no longer exports ENGAGEMENT_SPACE_REASON')
  ok(/Folders are public records, so a tracker in \{place \|\| SPACE_OR_GROUP\} isn’t filed in one\./.test(who) && /inSpace = false, place = '',/.test(who), 'Folders: by the place given, else true of each')
  ok(/inSpace: !!tracker\.space, place: spacePlace\(tracker\.space\) \}\}/.test(settings), 'settings give Folders the place')
  ok(/if \(tracker\.space\) return spaceCheckinsWords\(tracker\.space\)/.test(settings) && !/SPACE_CHECKINS/.test(settings), 'Check-ins: by where it is (checkinSetup#spaceCheckinsWords)')
  ok(/\$\{groupPrivacyLead\(row\)\} It can’t be moved out\.` : 'It can’t be moved out\.'/.test(who) && !/It can't be moved out\./.test(who), 'the note beside the not-encrypted sentence takes its curly apostrophe')
  const { SPACE_OR_GROUP, spacePlace } = await import('../src/utils/groups.js')
  eq(`A tracker in ${SPACE_OR_GROUP} can’t be liked or replied to.`, 'A tracker in a private space or a private group can’t be liked or replied to.', 'the who step’s words')
  eq(spacePlace('at://did:plc:me/space/to.atpota.tracker.hostedGroup/self'), 'a group', 'Folders and Check-ins in an Open Social group')
})

await group('wave 6e L7: New tracker’s who step names the place picked, in all three lines and its summary', async () => {
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const steps = src('src/screens/create/Steps.jsx')
  const onePage = src('src/screens/create/OnePage.jsx')
  const hook = src('src/hooks/useCreateTracker.js')
  const flow = src('src/screens/create/NewTracker.jsx')
  ok(/inSpace: c\.inSpace, place: c\.place \}/.test(steps), 'folderProps hands Folders the place')
  for (const [name, code] of [['Steps', steps], ['OnePage', onePage]]) {
    ok(/blocked=\{c\.inSpace \? engagementSpaceReason\(c\.place\) : ''\}/.test(code), `${name}: likes and replies by the place`)
    ok(!/ENGAGEMENT_SPACE_REASON/.test(code), `${name}: never the words true of each place`)
  }
  ok(/const checkinsBlocked = inSpace\s*\? spaceCheckinsWords\(spaceKind\)/.test(hook), 'Check-ins by the kind picked')
  ok(/space: c\.inSpace \? c\.spaceKind \|\| 'personal' : null/.test(flow), 'the step’s summary is told which kind ("personal", "own" or "hosted")')
  const { spaceCheckinsWords } = await import('../src/utils/checkinSetup.js')
  const { spacePlace } = await import('../src/utils/groups.js')
  // The three lines as WhoFields words likes and folders (its templates are asserted below) and checkinSetup words check-ins.
  const lines = (kind) => JSON.stringify([spaceCheckinsWords(kind), `A tracker in ${spacePlace(kind)} can’t be liked or replied to.`, `Folders are public records, so a tracker in ${spacePlace(kind)} isn’t filed in one.`])
  const list = (...a) => JSON.stringify(a)
  eq(lines('personal'), list(
    'Check-ins are public records, so a tracker in your private space can’t be in one. Log it yourself from Trackers.',
    'A tracker in your private space can’t be liked or replied to.',
    'Folders are public records, so a tracker in your private space isn’t filed in one.',
  ), 'Just you')
  eq(lines('own'), list(
    'Check-ins are public records, so a tracker in a private group can’t be in one. Log it yourself from Trackers.',
    'A tracker in a private group can’t be liked or replied to.',
    'Folders are public records, so a tracker in a private group isn’t filed in one.',
  ), 'a group this app made')
  eq(lines('hosted'), list(
    'Check-ins are public records, so a tracker in a group can’t be in one. Log it yourself from Trackers.',
    'A tracker in a group can’t be liked or replied to.',
    'Folders are public records, so a tracker in a group isn’t filed in one.',
  ), 'an Open Social group (spec §7: its admins decide who reads it)')
  const who = src('src/screens/tracker/settings/WhoFields.jsx')
  ok(/export const engagementSpaceReason = \(place = ''\) => `A tracker in \$\{place \|\| SPACE_OR_GROUP\} can’t be liked or replied to\.`/.test(who), 'the likes line WhoFields words, the place it is given')
  ok(/Folders are public records, so a tracker in \{place \|\| SPACE_OR_GROUP\} isn’t filed in one\./.test(who), 'and the folders line')
})

await group('wave 6e L14: a tracker in a space has no question for a check-in to ask', async () => {
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const details = src('src/screens/tracker/settings/DetailsFields.jsx')
  const sections = src('src/screens/tracker/settings/Sections.jsx')
  const steps = src('src/screens/create/Steps.jsx')
  ok(/export function PromptField\(\{ form, inSpace = false \}\)/.test(details) && /if \(kindOf\(draft\) === 'auto' \|\| inSpace\) return null/.test(details), 'PromptField draws nothing in a space')
  ok(/<PromptField form=\{form\} inSpace=\{!!folders\?\.inSpace\} \/>/.test(sections), 'Details (settings, the one page) tells it, from where the folders say it is')
  ok(/<PromptField form=\{form\} inSpace=\{c\.inSpace\} \/>/.test(steps), 'New tracker’s Details step too, once a space is picked')
  const settings = src('src/screens/tracker/TrackerSettings.jsx')
  ok(/inSpace: !!tracker\.space/.test(settings), 'a tracker’s settings pass inSpace in its folders')
})

await group('wave 6e L15: the words beside the not-encrypted sentence take its curly apostrophe', async () => {
  const { readFileSync } = await import('node:fs')
  const { SPACE_ONLY_YOU } = await (async () => {
    const who = readFileSync(new URL('../src/screens/tracker/settings/WhoFields.jsx', import.meta.url), 'utf8')
    const m = who.match(/export const SPACE_ONLY_YOU = (['"])(.*?)\1/)
    return { SPACE_ONLY_YOU: m ? m[2] : '' }
  })()
  eq(SPACE_ONLY_YOU, 'Only you. It can’t be moved out later.', 'Just you alone')
  const { SPACE_COPY } = await import('../src/constants/spaces.js')
  ok(/’/.test(SPACE_COPY.notEncrypted) && !/'/.test(SPACE_COPY.notEncrypted), 'notEncrypted is curly')
  const gallery = readFileSync(new URL('../src/ui/gallery/sections/11-Choosing.jsx', import.meta.url), 'utf8')
  const card = gallery.match(/value: 'space',[\s\S]*?description:\s*(['"])([\s\S]*?)\1,\n/)
  ok(card && !/[a-z]'[a-z]/i.test(card[2]) && /can’t be moved out later/.test(card[2]) && /It isn’t encrypted/.test(card[2]), 'the gallery’s copy of the card is curly throughout')
})

await group('verify:screens (wave 6e L1, L3): Duplicate is held wherever the store makes no new tracker, and How you log it points to Duplicate only where it makes one', async () => {
  const { readFileSync } = await import('node:fs')
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const V = await import('../src/utils/spacesView.js')
  const G = await import('../src/utils/groups.js')
  const TS = await import('../src/utils/trackerSettings.js')
  const hostedSpace = 'at://did:plc:commons/space/to.atpota.tracker.hostedGroup/self'
  const inHosted = { uri: `${hostedSpace}/did:plc:me/to.atpota.tracker.number/3run`, space: hostedSpace, value: { name: 'Run' } }
  // Objects compared by their JSON (eq here is ===).
  const deq = (a, b, what) => eq(JSON.stringify(a), JSON.stringify(b), what)
  const row = (patch) => ({ uri: hostedSpace, kind: 'hosted', known: true, added: true, private: true, open: false, ...patch })
  // trackerStore#createTracker (so copyTracker) refuses a group host's group writableGroups doesn't offer: More holds Duplicate there too.
  // Final sweep S7: in the copy form of the store's toast's words (groups.js#newTrackerGroupWords, copy: true).
  deq(V.copyLockOf(inHosted, null, { writable: false }), { code: 'unknown', line: G.newTrackerGroupWords(null, { copy: true }) }, 'its row not known yet: held, in the copy form of the store’s toast’s words')
  eq(V.copyLockOf(inHosted, null, { writable: false }).line, 'Its group hasn’t loaded, so a copy can’t go in it.')
  eq(V.copyLockOf(inHosted, row({ private: false }), { writable: false })?.code, 'unknown', 'answered, but not that it is private')
  deq(V.copyLockOf(inHosted, row({ added: false }), { writable: false }), { code: 'not-added', line: G.newTrackerGroupWords(row({ added: false }), { copy: true }) }, 'without this app')
  eq(V.copyLockOf(inHosted, row({ open: true, private: false }), { writable: false })?.line, V.OPEN_GROUP_COPY, 'opened to anyone keeps its own line')
  eq(V.copyLockOf(inHosted, row({}), { writable: true }), null, 'a group you can put data in takes the copy')
  eq(V.copyLockOf(inHosted, null), null, 'without the caller’s word, as before: a row not known yet holds nothing')
  eq(V.copyLockOf({ uri: 'at://did:plc:me/space/to.atpota.tracker.group/3g/did:plc:me/to.atpota.tracker.number/3r', value: {} }, null, { writable: false }), null, 'a group this app made: the store takes the copy')
  deq(V.copyLockOf({ ...inHosted, held: 'deleted' }, row({}), { writable: true }), V.closedLockOf({ ...inHosted, held: 'deleted' }), 'a closed group’s lock still wins')
  const more = src('src/screens/tracker/settings/MoreSection.jsx')
  ok(/export function duplicateLockOf\(tracker, sp\)/.test(more) && /\{ writable: kind !== 'hosted' \|\| writableGroups\(sp\)\.some\(\(g\) => g\.uri === space\), \.\.\.\(kind === 'hosted' \? groupOfferWhy\(space, sp\) : \{\}\) \}/.test(more), 'More asks writableGroups and groupOfferWhy, as the store does')
  // L3's caller: the lock note drops "Duplicate the tracker to start fresh." where Duplicate is held.
  const settings = src('src/screens/tracker/TrackerSettings.jsx')
  ok(/canCopy: !duplicateLockOf\(tracker, spaces\)/.test(settings), 'a tracker’s settings tell the form whether Duplicate makes a copy')
  const fields = src('src/screens/tracker/settings/InputFields.jsx')
  ok(/export function LockNote\(\{ count, canCopy = true, children \}\)/.test(fields) && /lockNote\(count, \{ canCopy \}\)/.test(fields), 'the lock note takes it')
  ok(/<LockNote count=\{locks\.count\} canCopy=\{form\.canCopy !== false\} \/>/.test(fields), 'How it’s logged passes the form’s word')
  eq(TS.lockNote(71, { canCopy: false }), 'Fixed once you log: 71 entries already use it.', 'held: no pointer to Duplicate')
  eq(TS.lockNote(71), 'Fixed once you log: 71 entries already use it. Duplicate the tracker to start fresh.', 'New tracker and every other tracker: as before')
})

await group('verify:screens (wave 6e L8): Agent access names the place its left-out trackers are in, from the list', async () => {
  const { readFileSync } = await import('node:fs')
  const sheet = readFileSync(new URL('../src/screens/settings/AgentSheet.jsx', import.meta.url), 'utf8')
  ok(/agentSpaceWords\(spaceTrackersLeftOut\(trackers\)\)/.test(sheet) && !/agentSpaceWords\(spaceTrackersLeftOut\(trackers\)\.length\)/.test(sheet), 'the sheet passes the trackers, not their count')
  const { agentSpaceWords } = await import('../src/utils/youSettings.js')
  const { spaceTrackersLeftOut } = await import('../src/utils/agentInstructions.js')
  const me = 'did:plc:me'
  const t = (space, name) => ({ uri: `${space}/${me}/to.atpota.tracker.number/3${name}`, space, substrate: 'number', value: { name, inputMethod: 'value' } })
  const personal = `at://${me}/space/to.atpota.tracker.personal/self`
  const hosted = 'at://did:plc:crew/space/to.atpota.tracker.hostedGroup/self'
  eq(agentSpaceWords(spaceTrackersLeftOut([t(personal, 'pulse')])), 'Your tracker in your private space isn’t in them, because what an agent logs is public.', 'one in your own space, by its place')
  eq(agentSpaceWords(spaceTrackersLeftOut([t(hosted, 'laps')])), 'Your tracker in a group isn’t in them, because what an agent logs is public.', 'one in an Open Social group')
})

console.log(`\n${checks - failures} of ${checks} checks passed`)
process.exit(failures ? 1 : 0)
