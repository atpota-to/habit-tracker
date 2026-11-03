#!/usr/bin/env node
/**
 * check-trackers — the Trackers screens' pure models against the preview
 * fixture (plan P3.8, P4.1 to P4.3): the list's groups and row readings
 * (utils/boardGroups.js, utils/boardTiles.js#rowReading), the board's tiles
 * (tileModel), a tracker page's head, month, rows and foot
 * (utils/trackerPage.js) and the log sheet's day, picks, write and words
 * (utils/trackerPageLog.js). The figures are the artboards' (D4, D5, D6,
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

/* ===================================================================== units (P8.1) */

// Units (D-24, D-25): the shared helpers over utils/figures.js, then a
// measured Run read through every figure its page prints. Each block pins
// the viewer (the Node default is the machine's region) and clears it after.
const U = await import('../src/utils/units.js')
const FG = await import('../src/utils/figures.js')
const H = await import('../src/utils/figureHelpers.js')
const R = await import('../src/utils/readings.js')
const GT = await import('../src/utils/goalText.js')
const EA = await import('../src/utils/entryActions.js')
const ME = 'did:plc:me'
const THEM = 'did:plc:them'
function viewing(system, did, fn) {
  U.setUnitsViewer({ system, did })
  try {
    return fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}
const RUN_GOAL = { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 20000000, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } }
const mRun = (extra = {}, did = ME) => ({
  uri: `at://${did}/to.atpota.tracker.number/run`,
  substrate: 'number',
  value: { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, goal: RUN_GOAL, ...extra },
})
// The fixture's km entries (scale 1) in metres at scale 3: 6.1 km is 6,100,000.
const runEntries = E('Run').map((e) => ({ ...e, value: { ...e.value, value: e.value.value * 100000 } }))
const mass = (extra = {}) => ({ uri: `at://${ME}/to.atpota.tracker.number/w`, substrate: 'number', value: { inputMethod: 'value', dimension: 'mass', unit: 'g', scale: 1, ...extra } })
const temp = { uri: `at://${ME}/to.atpota.tracker.number/t`, substrate: 'number', value: { inputMethod: 'value', dimension: 'temperature', unit: '°C', scale: 2 } }
const lifts = {
  uri: `at://${ME}/to.atpota.tracker.dataset/lifts`,
  substrate: 'dataset',
  value: {
    name: 'Lifts',
    inputMethod: 'form',
    fields: [
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', dimension: 'mass', unit: 'g', scale: 0 }],
  },
}
const glasses = { uri: `at://${ME}/to.atpota.tracker.number/g`, substrate: 'number', value: { inputMethod: 'value', unit: 'glasses', scale: 0, goal: { type: 'reach', targetValue: 8 } } }

await group('figureHelpers: measuredOf and measuredChange', () => {
  viewing('metric', ME, () => {
    eq(H.measuredOf(mRun(), 14100, 20000), '14.10 of 20 km', 'metric: a running figure of a trimmed target')
    eq(H.measuredOf(glasses, 5, 8), null, 'free text: null, the caller keeps its own words')
    const c = H.measuredChange(mRun(), 14100, 20000)
    ok(c && c.zero === false && c.sign === '+' && c.text === '5.90 km' && Math.abs(c.display - 5.9) < 1e-9, `a change up: ${JSON.stringify(c)}`)
    const down = H.measuredChange(mRun(), 20000, 14100)
    ok(down.sign === '−' && down.text === '5.90 km', `a change down signs with U+2212: ${JSON.stringify(down)}`)
    ok(H.measuredChange(mass(), 82400, 82420).zero === true, 'a 20 g change reads 0.0 kg: zero')
    ok(H.measuredChange(mass(), 82400, 82400).zero === true, 'no change: zero')
    eq(H.measuredChange(glasses, 1, 2), null, 'free text: null')
    eq(H.measuredChange(temp, 20, 21).text, '1.0 °C', 'a degree up in °C')
  })
  viewing('imperial', ME, () => {
    eq(H.measuredOf(mRun(), 14100, 20000), '8.76 of 12.43 mi', 'imperial: miles')
    // A °F change is a difference of display numbers (1 °C is 1.8 °F, never 33.8 °F).
    const f = H.measuredChange(temp, 20, 21)
    ok(f.text === '1.8 °F' && f.sign === '+' && !f.zero, `a degree up in °F: ${JSON.stringify(f)}`)
    eq(H.measuredChange(temp, 21, 20).sign, '−', 'and down')
  })
  // Whose units (D-25): the owner reads their pin, everyone else its counterpart.
  const pinned = mRun({ unitOverride: 'mi' })
  viewing('metric', ME, () => eq(H.measuredOf(pinned, 14100, 20000), '8.76 of 12.43 mi', 'the owner reads their pin on metric'))
  viewing('metric', THEM, () => eq(H.measuredOf(pinned, 14100, 20000), '14.10 of 20 km', 'someone else on metric reads its counterpart'))
  viewing('imperial', THEM, () => eq(H.measuredOf(pinned, 14100, 20000), '8.76 of 12.43 mi', 'someone else on imperial reads miles'))
  viewing('imperial', ME, () => eq(H.measuredOf(mRun({ unitOverride: 'km' }), 14100, 20000), '14.10 of 20 km', 'a km pin on imperial, for its owner'))
  eq(H.measuredOf(mRun(), 14100, 20000, { system: 'metric', owner: false }), '14.10 of 20 km', 'opts override the viewer')
})

await group('figureHelpers: feed items, goal figures, typed figures', () => {
  // A feed item: its tracker record when it has one, else a spec under the tracker's uri.
  const rec = mRun()
  ok(H.itemTracker({ tracker: rec, value: 5 }) === rec, 'an item with its tracker record reads the record')
  const spec = H.itemTracker({ trackerUri: rec.uri, uri: 'at://x/entry/1', value: 6100000, inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance', unitOverride: 'mi' })
  ok(spec.uri === rec.uri && spec.value.dimension === 'distance' && spec.value.unitOverride === 'mi' && spec.value.scale === 3, `a spec under the tracker's uri: ${JSON.stringify(spec)}`)
  viewing('metric', THEM, () => eq(FG.measuredFigureStored(spec, 6100000), '6.10 km', "someone else's pinned item reads its counterpart"))
  viewing('metric', ME, () => eq(FG.measuredFigureStored(spec, 6100000), '3.79 mi', 'its owner reads the pin'))
  const free = H.itemTracker({ trackerUri: 'at://x/n/1', value: 3, unit: 'glasses' })
  ok(free.value.unit === 'glasses' && free.value.scale === 0 && !FG.isMeasured(free), 'a free-text item is not measured')

  // Which goal figures convert.
  ok(H.goalFigureOpts(mRun()) && Object.keys(H.goalFigureOpts(mRun())).length === 0, 'a reach on a measured amount: {}')
  eq(H.goalFigureOpts(mRun({ goal: { type: 'streak', cadence: { frequency: 'daily' } } })), null, 'a streak: null')
  eq(H.goalFigureOpts(glasses), null, 'free text: null')
  eq(H.goalFigureOpts(lifts, { type: 'reach', basis: 'count', targetValue: 3 }), null, 'a count of rows: null')
  eq(JSON.stringify(H.goalFigureOpts(lifts, { type: 'reach', basis: 'field', key: 'weight' })), '{"field":"weight"}', 'a measured column')
  eq(H.goalFigureOpts(lifts, { type: 'reach', basis: 'field', key: 'reps' }), null, 'an unmeasured column: null')
  eq(JSON.stringify(H.goalFigureOpts(lifts, { type: 'limit', basis: 'rollup', key: 'volume' })), '{"field":{"rollup":"volume"}}', 'a measured rollup')
  eq(H.goalFigureOpts(mRun({ goal: undefined })), null, 'no goal: null')
  eq(JSON.stringify(H.statusFigureOpts(mRun(), { type: 'reach', unit: 'm' })), '{}', 'a reach status converts')
  eq(H.statusFigureOpts(mRun(), { type: 'streak' }), null, 'a streak status: null')
  eq(H.statusFigureOpts(mRun({ goal: { type: 'limit', targetValue: 0 } }), { type: 'limit', unit: 'days' }), null, 'days clean: null')
  eq(H.statusFigureOpts(mRun(), { type: 'reach', unit: '%' }), null, 'a percentage: null')
  eq(H.statusFigureOpts(mRun(), null), null, 'no status: null')

  // The scale a goal is stored at (trackerSettings.js#goalScaleOf's rule).
  eq(H.goalStoredScale(mRun(), RUN_GOAL), 3, "the tracker's scale")
  eq(H.goalStoredScale(lifts, { basis: 'field', key: 'weight' }), 1, "a column's")
  eq(H.goalStoredScale(lifts, { basis: 'rollup', key: 'volume' }), 0, 'a rollup at 0')
  eq(H.goalStoredScale(lifts, { basis: 'count' }), 0, 'a count at 0')

  // A rollup goal is stored at scale 0 (grams), whatever the dimension's scale.
  const vol = { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 10000000 }
  viewing('metric', ME, () => {
    eq(H.goalFigure(mRun(), RUN_GOAL, 20000000, { trim: true }), '20 km', 'a goal figure, trimmed')
    eq(H.goalFigure(glasses, glasses.value.goal, 8), null, 'free text: null')
    eq(H.goalFigure(lifts, vol, 10000000, { trim: true }), '10,000 kg', 'a rollup goal at scale 0: 10,000,000 g is 10,000 kg')
    eq(H.goalFigure(lifts, { type: 'reach', basis: 'field', key: 'weight', targetValue: 1000000 }, 1000000), '100.0 kg', 'a column goal at its scale (100,000 g at scale 1)')
    eq(H.goalTyped(mRun(), RUN_GOAL, 20), 20000000, '20 km typed stores 20,000,000')
    eq(H.goalTyped(lifts, vol, 10000), 10000000, '10,000 kg on a rollup stores grams at scale 0')
    eq(H.goalTyped(mRun(), RUN_GOAL, ''), null, 'nothing typed: null')
    eq(H.goalTyped(glasses, glasses.value.goal, 8), null, 'free text: null')
  })
  viewing('imperial', ME, () => {
    eq(H.goalFigure(mRun(), RUN_GOAL, 20000000, { trim: true }), '12.43 mi', 'imperial: miles')
    eq(H.goalFigure(lifts, vol, 10000000, { trim: true }), '22,046.2 lb', 'a rollup goal in pounds')
    ok(Math.abs(H.goalTyped(mRun(), RUN_GOAL, 12.4274238447) - 20000000) <= 1, '12.43 mi typed stores 20 km in metres')
  })

  // Typed figures.
  viewing('metric', ME, () => {
    eq(H.inputText(mRun(), 1650.123), '1650.12', 'ungrouped, at the unit places')
    eq(H.inputText(mRun(), 3.1), '3.1', 'no trailing zeros')
    eq(H.inputText(mRun(), ''), '', 'nothing: empty')
    eq(H.inputText(mRun(), null), '', 'null: empty')
    eq(H.typedToStored(mRun(), 5.23, { seeds: [{ stored: 5230400 }] }), 5230400, 'a seed read and saved unchanged keeps its stored figure')
    eq(H.typedToStored(mRun(), 5.24, { seeds: [{ stored: 5230400 }] }), 5240000, 'a changed figure stores what was typed')
    eq(H.typedToStored(mRun(), 5.24), 5240000, 'no seeds')
    eq(H.typedToStored(mRun(), ''), null, 'nothing typed: null')
    eq(H.typedToStored(mRun(), 2, { seeds: [{ stored: 'x' }, { stored: 1999000, display: 2 }] }), 1999000, 'a seed with its own display')
    eq(H.storedDelta(mRun(), 0.5), 500000, 'an add of 0.5 km')
  })
  viewing('imperial', ME, () => {
    eq(H.typedToStored(mRun(), 3.25, { seeds: [{ stored: 5230000 }] }), 5230000, '5230 m read as 3.25 mi and saved unchanged stays 5230 m')
    eq(H.typedToStored(mRun(), 3.25), 5230368, 'typed fresh, 3.25 mi is 5230.368 m')
    eq(H.storedDelta(temp, 1.8), 100, 'an add of 1.8 °F is 1 °C, not an absolute 1.8 °F')
    eq(H.typedToStored(temp, 68), 2000, '68 °F typed stores 20 °C')
  })
  eq(H.storedDelta(glasses, 2), 2, 'free text: the plain difference')
  eq(H.typedToStored(glasses, 3, { seeds: [{ stored: 3 }] }), 3, 'free text: as typed')
})

await group('a measured Run: readings, the page, goals and words', () => {
  const run = mRun()
  const es = runEntries
  viewing('metric', ME, () => {
    eq(R.trackerReading(run, es, now), '14.10 of 20 km', 'the reading (km at two places)')
    const h = tp.heroModel(run, es, { now, ctx })
    eq(`${h.label}|${h.value}|${h.unit}|${h.note}`, 'This week|14.10|of 20 km|5.90 km to go this week.', 'the head')
    ok(h.progress && h.progress.value === 14100 && h.progress.max === 20000, `the bar stays in record numbers: ${JSON.stringify(h.progress)}`)
    eq(tp.monthModel(run, es, now, now).meta, '47.60 km · 7 days', 'the month total')
    eq(tp.weekStats(run, es, now).map((r) => r.value).join(' | '), '14.10 km | 8.00 km | 2 of 7', 'the week: total, best day, days logged')
    eq(
      tp.historyItems(run, es, { now, limit: 2 }).map((x) => `${x.day} ${x.reading}`).join(' | '),
      'Yesterday 6.10 km | Thu 15 8.00 km',
      'history',
    )
    eq(EA.readingOf(run, es[es.length - 1]), '6.10 km', 'an entry read up close')
    eq(R.figureFor(run, es[es.length - 1]), '6.10 km', 'one entry figure')
    const st = deriveGoalStatus(run, es, { now })
    ok(st.label === '14.10 / 20 km' && st.unit === 'm' && st.current === 14100 && st.target === 20000, `the goal: a measured label, record numbers and unit: ${JSON.stringify(st)}`)
    eq(GT.goalClause(run), 'goal 20 km a week', 'the goal clause')
    eq(tp.goalRowWords(run), '20 km a week', 'the goal row')
    eq(GT.goalWords(run), 'Reach 20 km · in total · every week', 'the goal in a settings row')
    eq(GT.paceWords(run, run.value.goal), '2.86 km a day', 'a sum goal per day')
    eq(GT.specLine(run, { goal: false }), 'Number · an amount · km', 'the spec line names the reader’s unit')
    const sum = R.runningTotal(run, es, '2026-10-17', now)
    eq(sum.text, '14.10 of 20 this week', 'a running total keeps its unitless shape')
    const solo = R.soloFigure(run, es, now)
    eq(`${solo.fig} ${solo.sub}`, '14.10 of 20 km this week', 'a solo head')
    // The foot: an unlabelled pick reads in the reader's units, a written label never changes.
    const picks = [{ id: 'a', value: 5000000, op: 'set' }]
    eq(tp.mainAction(mRun({ presets: picks }), es, null, { now }).quick.label, '5 km', 'an unlabelled pick')
    eq(tp.mainAction(mRun({ presets: [{ id: 'b', value: 500000, op: 'add' }] }), es, null, { now }).quick.label, '+0.5 km', 'an add pick')
    eq(tp.mainAction(mRun({ presets: [{ id: 'c', label: '5 km loop', value: 5000000, op: 'set' }] }), es, null, { now }).quick.label, '5 km loop', 'a written label stays')
    // Open: a latest reading and its month, a limit and a range.
    const w = mass({ name: 'Weight' })
    const we = E('Weight').map((e) => ({ ...e, value: { ...e.value, value: e.value.value * 1000 } }))
    const hw = tp.heroModel(w, we, { now })
    eq(`${hw.label}|${hw.value}|${hw.unit}`, 'Latest|71.4|kg', 'a reading: the latest, bare, the unit beside it')
    eq(hw.note, '−0.6 kg this month.', 'its month (as the free-text Weight reads)')
    eq(tp.weekStats(w, we, now)[1].value, '71.4 to 71.9 kg', 'lowest to highest')
    eq(tp.monthModel(w, we, now, now).meta, 'Average 71.9 kg · 18 days', 'the month’s average')
    eq(R.trackerReading(w, we, now), '71.4 kg today', 'its reading')
    eq(tp.weekStats(w, we, now)[0].value, R.weekNumberFigures(w, we, weekWindowOf(now), now).mean, 'the week’s average is the figures’ mean')
    const lim = mRun({ goal: { type: 'limit', targetValue: 10000000, cadence: { frequency: 'weekly' } } })
    const hl = tp.heroModel(lim, es, { now })
    eq(`${hl.value}|${hl.unit}|${hl.note}`, '14.10|of 10 km|Over by 4.10 km this week.', 'a limit over')
    const rng = mRun({ goal: { type: 'range', min: 5000000, max: 7000000 } })
    const hr = tp.heroModel(rng, es, { now })
    eq(`${hr.value}|${hr.unit}`, '6.10|km', 'a range: the latest and the unit')
    eq(deriveGoalStatus(rng, es, { now }).label, '6.10 km (5–7)', 'a range label')
    const down = mRun({ goal: { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 5000000 } })
    eq(tp.heroModel(down, es, { now }).note, '1.10 km to lose.', 'a reading to come down to')
    eq(tp.heroModel(mRun({ goal: { type: 'streak', cadence: { frequency: 'daily' } } }), [...es, { value: { date: '2026-10-18', value: 3000000 } }], { now }).note, '3.00 km today.', 'a streak notes today')
  })
  viewing('imperial', ME, () => {
    eq(R.trackerReading(run, es, now), '8.76 of 12.43 mi', 'the reading in miles')
    const h = tp.heroModel(run, es, { now, ctx })
    eq(`${h.value}|${h.unit}|${h.note}`, '8.76|of 12.43 mi|3.67 mi to go this week.', 'the head in miles')
    eq(tp.monthModel(run, es, now, now).meta, '29.58 mi · 7 days', 'the month in miles')
    eq(tp.historyItems(run, es, { now, limit: 1 })[0].reading, '3.79 mi', 'history in miles')
    eq(GT.goalClause(run), 'goal 12.43 mi a week', 'the goal clause in miles')
    eq(deriveGoalStatus(run, es, { now }).label, '8.76 / 12.43 mi', 'the goal label in miles')
    eq(tp.mainAction(mRun({ presets: [{ id: 'a', value: 5000000, op: 'set' }] }), es, null, { now }).quick.label, '3.11 mi', 'a pick in miles')
    eq(GT.specLine(run, { goal: false }), 'Number · an amount · mi', 'the spec line in miles')
    const w = mass({ name: 'Weight' })
    const we = E('Weight').map((e) => ({ ...e, value: { ...e.value, value: e.value.value * 1000 } }))
    const hw = tp.heroModel(w, we, { now })
    eq(`${hw.value}|${hw.unit}|${hw.note}`, '157.4|lb|−1.3 lb this month.', 'a reading in pounds, its change a difference of pounds')
  })
  // The owner's pin: the owner reads it, someone else its counterpart.
  const pinned = mRun({ unitOverride: 'mi' })
  viewing('metric', ME, () => {
    eq(tp.heroModel(pinned, es, { now, ctx }).unit, 'of 12.43 mi', 'the owner reads their pin')
    eq(GT.goalClause(pinned), 'goal 12.43 mi a week', 'and their goal in it')
  })
  viewing('metric', THEM, () => {
    const theirs = { ...pinned }
    eq(tp.heroModel(theirs, es, { now, ctx }).unit, 'of 20 km', 'someone else on metric reads kilometres')
    eq(R.trackerReading(theirs, es, now), '14.10 of 20 km', 'and its reading')
  })
  // Track this too drops the owner's pins; Duplicate (copyTracker) keeps them.
  const copy = tp.foreignCopy({ ...pinned.value, fields: [{ key: 'w', dimension: 'mass', unitOverride: 'oz', unit: 'g', scale: 1 }, { key: 'n', type: 'text' }] })
  ok(!('unitOverride' in copy) && copy.dimension === 'distance' && copy.unit === 'm' && copy.scale === 3, `a foreign copy drops the pin, keeps the measure: ${JSON.stringify(copy)}`)
  ok(!('unitOverride' in copy.fields[0]) && copy.fields[0].dimension === 'mass' && copy.fields[1].key === 'n', 'and every column’s pin')
  const plain = tp.foreignCopy({ name: 'X', fields: [{ key: 'a' }] })
  ok(plain.fields[0].key === 'a' && Object.keys(plain).join(',') === 'name,fields', 'a copy with no pins is untouched')
})

await group('a measured column and free text untouched', () => {
  viewing('metric', ME, () => {
    // Free text still prints exactly as before.
    eq(R.trackerReading(T('Run'), E('Run'), now), '14.1 of 20 km', 'a free-text Run reads as before')
    eq(GT.goalClause(T('Run')), 'goal 20 km a week', 'and its goal')
    eq(EA.readingOf(T('Weight'), E('Weight').at(-1)), '71.4 kg', 'a free-text reading up close')
  })
  viewing('imperial', ME, () => {
    eq(R.trackerReading(T('Run'), E('Run'), now), '14.1 of 20 km', 'free text never converts, on imperial too')
    eq(tp.historyItems(T('Strength'), E('Strength'), { now, limit: 1 })[0].reading, 'Bench 5×5 · 55 kg', 'a free-text column too')
  })
  // A feed item read through itemTracker.
  viewing('imperial', THEM, () => {
    eq(R.itemReading({ substrate: 'number', inputMethod: 'value', value: 6100000, unit: 'm', scale: 3, dimension: 'distance', trackerUri: mRun().uri }), '3.79 mi', "someone else's feed item in the viewer's units")
    eq(R.itemReading({ substrate: 'number', inputMethod: 'value', value: 61, unit: 'km', scale: 1 }), '6.1 km', 'a free-text feed item as before')
  })
})

function weekWindowOf(d) {
  const day = (d.getDay() + 6) % 7
  const cols = []
  for (let i = 0; i < 7; i++) {
    const x = new Date(d.getFullYear(), d.getMonth(), d.getDate() - day + i)
    cols.push({ key: `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}` })
  }
  return { cols }
}

console.log(`\n${checks - failures} of ${checks} checks passed`)
process.exit(failures ? 1 : 0)
