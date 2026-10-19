#!/usr/bin/env node
/**
 * check-journalboard — journals with photos and custom boards (plan P6.7,
 * P6.8): the pure models behind a list tracker's journal and its composer
 * (src/utils/journal.js) and the Board Select, chart tiles, chart sheet and
 * Arrange (src/utils/dashboard.js).
 *
 *   node scripts/check-journalboard.mjs     → exits 0, prints a line per group
 *
 * The analytics behind the charts read the real clock, so the entries here
 * are dated relative to now.
 */
process.env.TZ = 'Europe/London'

import * as J from '../src/utils/journal.js'
import * as D from '../src/utils/dashboard.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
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
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
// Spec §7: no em dashes in UI copy.
const plain = (s, what) => ok(!String(s).includes('—'), `${what}: no em dash (${s})`)

const pad = (n) => String(n).padStart(2, '0')
const key = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
const NOW = new Date()
const ago = (n, h = 20, m = 0) => new Date(NOW.getFullYear(), NOW.getMonth(), NOW.getDate() - n, h, m)
const DID = 'did:plc:checkjournal'
const uri = (coll, rkey) => `at://${DID}/to.atpota.tracker.${coll}/${rkey}`

/* ------------------------------------------------------------------ journal */

const img = (cid, alt) => ({ image: { $type: 'blob', ref: { $link: cid }, mimeType: 'image/jpeg', size: 10 }, ...(alt ? { alt } : {}) })
const note = (rkey, n, h, text, extra = {}) => ({ rkey, value: { date: key(ago(n)), createdAt: ago(n, h).toISOString(), value: 1, note: text, ...extra } })

group('journal: newest first, by day then time, then rkey', () => {
  const list = [note('a', 3, 9, 'old'), note('b', 0, 8, 'morning'), note('c', 0, 21, 'evening'), note('d', 0, 21, 'same minute later rkey')]
  const out = J.newestEntries(list).map((e) => e.rkey)
  ok(same(out, ['d', 'c', 'b', 'a']), `order ${out}`)
  ok(J.newestEntries([{ rkey: 'x', value: {} }]).length === 0, 'an entry without a day is left out')
})

group('journal: day headings', () => {
  const now = new Date(2026, 9, 18, 20, 20)
  ok(J.dayHeading('2026-10-18', now, 'en-GB') === 'Today', 'today')
  ok(J.dayHeading('2026-10-17', now, 'en-GB') === 'Yesterday', 'yesterday')
  ok(J.dayHeading('2026-10-15', now, 'en-GB') === 'Thursday 15 October', `long: ${J.dayHeading('2026-10-15', now, 'en-GB')}`)
  ok(/^Wednesday,? 31 December 2025$/.test(J.dayHeading('2025-12-31', now, 'en-GB')), `another year: ${J.dayHeading('2025-12-31', now, 'en-GB')}`)
  ok(J.dayHeading('', now) === '', 'no day')
  // Across a month boundary, yesterday is still yesterday.
  ok(J.dayHeading('2026-10-31', new Date(2026, 10, 1, 9), 'en-GB') === 'Yesterday', 'yesterday across months')
})

group('journal: days, items, paging', () => {
  const list = []
  for (let i = 0; i < 30; i++) list.push(note(`r${String(i).padStart(2, '0')}`, Math.floor(i / 2), 10 + (i % 2), `n${i}`))
  const j = J.journalDays(list, { now: NOW, limit: J.JOURNAL_PAGE })
  ok(j.total === 30 && j.shown === 25 && j.more, `paged: ${j.shown}/${j.total}`)
  ok(j.days[0].heading === 'Today', 'first day is today')
  ok(j.days.every((d) => d.items.length <= 2), 'two a day')
  const all = J.journalDays(list, { now: NOW })
  ok(all.shown === 30 && !all.more, 'unlimited shows all')
  ok(all.days.reduce((n, d) => n + d.items.length, 0) === 30, 'every entry once')
  const it = J.journalItem(note('k', 0, 20, 'words', { title: '  Bean rows ', choice: 'Rain', images: [img('c1', 'A'), { alt: 'no blob' }] }))
  ok(it.title === 'Bean rows' && it.text === 'words' && it.choice === 'Rain', 'item fields')
  ok(it.photos.length === 1, 'a photo without a blob is not a photo')
  ok(it.name === '“Bean rows”', `named by its title: ${it.name}`)
  const untitled = J.journalItem(note('k', 0, 20, 'words'))
  ok(untitled.name === `the entry at ${untitled.time}` && /^\d\d:\d\d$/.test(untitled.time), `named by its time: ${untitled.name}`)
  plain(it.name, 'item name')
})

group('journal: photos kept, removed, added, never more than four', () => {
  const entry = { rkey: 'e', value: { images: [img('a', 'one'), img('b', 'two'), img('c')] } }
  ok(J.photosOf(entry).length === 3, 'three photos')
  ok(same(J.keptPhotos(entry, [1]).map((p) => p.image.ref.$link), ['a', 'c']), 'remove the second')
  ok(J.photoRoom(J.keptPhotos(entry, [])) === 1, 'room for one more')
  ok(J.photoRoom([]) === 4, 'room for four on a new entry')
  ok(J.imagesForEdit(entry, [], []) === undefined, 'nothing changed: undefined, the store leaves them')
  ok(J.imagesForEdit(entry, [0], undefined).length === 2, 'removing writes the rest')
  const added = J.imagesForEdit(entry, [], [img('d'), img('e')])
  ok(added.length === 4 && added[3].image.ref.$link === 'd', 'uploads go after the kept ones, capped at four')
  ok(same(J.imagesForEdit(entry, [0, 1, 2], []), []), 'removing all writes an empty list')
  ok(J.imagesForEdit({ value: {} }, [], [img('z')]).length === 1, 'an entry with none takes new ones')
})

group('journal: what the composer needs, the words to pick', () => {
  ok(J.composerBlocker('note', { text: '  ' }) !== '', 'a note needs words')
  ok(J.composerBlocker('composer', { text: 'x' }) === '', 'words are enough')
  ok(J.composerBlocker('choice', { choice: 'Rain' }) === '', 'a pick is enough')
  ok(J.composerBlocker('choice', { text: 'x' }) === '', 'or words')
  ok(J.composerBlocker('choice', {}) !== '', 'a pick list needs one or the other')
  ok(same(J.choiceOptions([' Clear', 'Rain', 'Rain', '', 'Fog'], ''), ['Clear', 'Rain', 'Fog']), 'trimmed, blanks and repeats dropped')
  ok(same(J.choiceOptions(['Clear'], 'Sleet'), ['Sleet', 'Clear']), 'an old pick the list lost comes first')
  ok(same(J.choiceOptions(['Clear'], 'Clear'), ['Clear']), 'a current pick in the list stays once')
  for (const s of [J.composerBlocker('note', {}), J.composerBlocker('choice', {}), J.savedWords('Garden log'), J.savedWords('x', { edit: true })]) plain(s, 'composer copy')
  ok(J.savedWords('Garden log') === 'Added to Garden log', 'added words')
})

group('journal: the viewer', () => {
  ok(J.photoLabel(0, 3) === 'Photo 1 of 3' && J.photoLabel(0, 1) === 'Photo', 'labels')
  ok(J.photoName(img('a', ' Beans '), 0, 2) === 'Beans', 'the alt names it')
  ok(J.photoName(img('a'), 1, 2) === 'Photo 2 of 2, no description', 'no alt says so')
  ok(J.stepPhoto(0, 3, -1) === 0 && J.stepPhoto(2, 3, 1) === 2 && J.stepPhoto(1, 3, 1) === 2, 'steps clamp at the ends')
  ok(J.JOURNAL_LIMITS.title === 200 && J.JOURNAL_LIMITS.text === 3000 && J.JOURNAL_LIMITS.alt === 1000 && J.JOURNAL_LIMITS.photos === 4, 'limits from the entry lexicon')
})

/* --------------------------------------------------------------- dashboards */

const board = (rkey, title, created, extra = {}) => ({ uri: uri('dashboard', rkey), rkey, value: { title, widgets: [], createdAt: created, ...extra } })

group('boards: the Select, a linked board, names', () => {
  const list = [board('b2', 'Garden', '2026-10-08T21:00:00Z'), board('b1', 'Weekly review', '2026-09-28T21:00:00Z'), board('b3', 'Old', '2026-01-01T00:00:00Z', { archivedAt: '2026-02-01T00:00:00Z' })]
  ok(same(D.liveBoards(list).map((d) => d.rkey), ['b1', 'b2']), 'live boards, oldest first')
  const opts = D.boardOptions(list)
  ok(opts[0].value === D.DEFAULT_BOARD && opts[0].label === 'Your trackers' && opts.length === 3, 'Your trackers first')
  ok(D.boardForKey(list, 'b2')?.value.title === 'Garden', 'by rkey')
  ok(D.boardForKey(list, uri('dashboard', 'b1'))?.rkey === 'b1', 'by uri')
  ok(D.boardForKey(list, 'b3') === null && D.boardForKey(list, '') === null && D.boardForKey(list, 'nope') === null, 'archived, blank and gone are the default board')
  ok(D.boardName(board('x', '  ', '')) === 'Untitled board', 'a blank name')
  ok(D.boardNameError('', list) !== '', 'blank')
  ok(D.boardNameError('x'.repeat(201), list) !== '', 'too long')
  ok(D.boardNameError('x'.repeat(200), list) === '', '200 is fine')
  ok(D.boardNameError(' garden ', list) !== '', 'a name another board has, any case')
  ok(D.boardNameError('Garden', list, uri('dashboard', 'b2')) === '', 'its own name on rename')
  ok(D.boardNameError('Old', list) === '', 'an archived board’s name is free')
  ok(D.boardNameError('your trackers', list) !== '', 'the default board’s name is taken')
  for (const s of [D.boardNameError('', list), D.boardNameError('Garden', list), D.boardNameError('Your trackers', list)]) plain(s, 'name errors')
  const w = D.deleteBoardWords(list[0], 5)
  ok(w.title === 'Delete Garden?' && w.text.startsWith('Its 5 charts go with it.'), `delete words: ${w.text}`)
  ok(D.deleteBoardWords(list[0], 1).text.startsWith('Its chart goes'), 'one chart')
  ok(D.deleteBoardWords(list[0], 0).text.startsWith('It has no charts.'), 'no charts')
  plain(w.text, 'delete words')
})

group('boards: charts in order, Arrange', () => {
  const d = board('b1', 'Weekly', '2026-09-28T21:00:00Z')
  const w = (rkey, created, dash = d.uri) => ({ uri: uri('dashboard.widget', rkey), rkey, value: { dashboard: dash, tracker: 't', type: 'stat', createdAt: created } })
  d.value.widgets = [uri('dashboard.widget', 'w2'), uri('dashboard.widget', 'gone'), uri('dashboard.widget', 'w1')]
  const widgets = [w('w1', '1'), w('w2', '2'), w('w3', '3'), w('w9', '9', uri('dashboard', 'other'))]
  ok(same(D.boardCharts(d, widgets).map((x) => x.rkey), ['w2', 'w1', 'w3']), 'listed order, a missing one dropped, an unlisted one of this board after')
  ok(D.boardCharts(null, widgets).length === 0, 'no board, no charts')
  const order = ['a', 'b', 'c']
  ok(same(D.moveChart(order, 'b', -1), ['b', 'a', 'c']), 'up')
  ok(same(D.moveChart(order, 'b', 1), ['a', 'c', 'b']), 'down')
  ok(same(D.moveChart(order, 'a', -1), order) && same(D.moveChart(order, 'c', 1), order), 'the ends stay')
  ok(same(D.moveChart(order, 'x', 1), order), 'an unknown chart stays')
  ok(same(D.placeChart(['a', 'b', 'c', 'n'], 'n', 1), ['a', 'n', 'b', 'c']), 'Undo puts it back in its place')
  ok(same(D.placeChart(['a', 'n'], 'n', 9), ['a', 'n']), 'clamped to the end')
})

// Trackers for the charts: a weekly run, a rating, a counter, a measure, a
// time tracker, a list, a dataset with a rollup, a project, a space tracker.
const T = (substrate, name, value, extra = {}) => ({ substrate, uri: uri(substrate, name.toLowerCase().replace(/\s/g, '')), rkey: name, value: { name, ...value }, ...extra })
// Goal numbers are scaled ints: 200 at scale 1 is 20 km.
const run = T('number', 'Run', { inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', goal: { type: 'reach', aggregation: 'sum', period: 'week', scope: 'current', targetValue: 200 } })
const mood = T('number', 'Mood', { inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 } })
const water = T('number', 'Water', { inputMethod: 'counter', unit: 'glasses', scale: 0, goal: { type: 'reach', aggregation: 'latest', targetValue: 8 } })
const weight = T('number', 'Weight', { inputMethod: 'value', unit: 'kg', scale: 1 })
const reading = T('time', 'Reading', { inputMethod: 'clock', categories: ['Fiction'] })
const garden = T('list', 'Garden log', { inputMethod: 'note' })
const strength = T('dataset', 'Strength', {
  inputMethod: 'form',
  fields: [
    { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
    { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
  ],
  rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps' }],
  goal: { type: 'streak', basis: 'count', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
})
const kitchen = T('project', 'Kitchen', { milestones: [] })
const pulse = { ...T('number', 'Resting pulse', { inputMethod: 'value', unit: 'bpm', scale: 0 }), space: 'at://did:plc:x/space/to.atpota.tracker.personal/self' }
const archived = T('number', 'Old', { inputMethod: 'value', archivedAt: '2026-01-01T00:00:00Z' })

const numEntries = (vals, scale = 0) => vals.map((v, i) => (v == null ? null : { rkey: `n${i}`, value: { date: key(ago(vals.length - 1 - i)), value: Math.round(v * 10 ** scale), createdAt: ago(vals.length - 1 - i).toISOString() } })).filter(Boolean)

group('charts: which trackers, on which board (the sameRepo rule)', () => {
  const pick = D.chartPickList([run, mood, kitchen, pulse, archived, garden]).map((t) => t.value.name)
  ok(same(pick, ['Garden log', 'Mood', 'Resting pulse', 'Run']), `chartable and live, by name: ${pick}`)
  const pub = board('b', 'Weekly', '')
  ok(D.chartRefusal(run, pub) === '', 'a public tracker on a public board')
  const why = D.chartRefusal(pulse, pub)
  ok(why.includes('private space') && why.includes('same space'), `a space tracker is refused with the reason: ${why}`)
  ok(D.chartRefusal(pulse, { ...pub, space: pulse.space }) === '', 'the same space would do')
  ok(D.chartRefusal(kitchen, pub).includes('project'), 'a project says why')
  ok(D.chartRefusal(archived, pub).includes('archived'), 'archived says why')
  ok(D.chartRefusal(null, pub) !== '', 'nothing picked')
  for (const t of [pulse, kitchen, archived]) plain(D.chartRefusal(t, pub), 'refusal')
})

group('charts: the sheet’s draft and the record it writes', () => {
  ok(D.defaultDraft(run).type === 'bar' && D.defaultDraft(run).showGoal, 'a weekly sum: weekly bars with the goal')
  ok(D.defaultDraft(mood).type === 'line' && D.defaultDraft(mood).rangeDays === 30, 'a rating: a line of 30 days')
  ok(D.defaultDraft(water).type === 'heatmap', 'a count: a calendar')
  ok(D.defaultDraft(weight).type === 'line', 'a measure: a line')
  ok(D.defaultDraft(reading).type === 'bar', 'time: bars')
  ok(D.defaultDraft(garden).type === 'heatmap', 'a list: a calendar')
  ok(D.defaultDraft(strength).source === 'rollup:volume', 'a dataset: its rollup')
  const f = D.draftFields({ ...D.defaultDraft(run), title: '  ' }, run)
  ok(f.tracker === run.uri && f.type === 'bar' && f.title === undefined, 'a blank name is no name')
  ok(f.config.period === 'week' && f.config.aggregation === 'sum' && f.config.rangeDays === 90, `bar config ${JSON.stringify(f.config)}`)
  ok(f.config.showGoal === true, 'the goal line kept for a goal with a target')
  const noGoal = D.draftFields({ ...D.defaultDraft(weight), showGoal: true }, weight)
  ok(noGoal.config.showGoal === undefined, 'no goal, no goal line')
  const stat = D.draftFields({ ...D.defaultDraft(reading), type: 'stat', stat: 'average' }, reading)
  ok(stat.config.stat === 'average' && stat.config.rangeDays === undefined && stat.config.period === undefined, `a figure keeps only its stat: ${JSON.stringify(stat.config)}`)
  const ds = D.draftFields(D.defaultDraft(strength), strength)
  ok(ds.config.basis === 'rollup' && ds.config.fieldKey === 'volume', 'a dataset chart names its source')
  const allTime = D.draftFields({ ...D.defaultDraft(garden), rangeDays: 0 }, garden)
  ok(!('rangeDays' in allTime.config), 'all time stores no range')
  // Round trip: a stored chart reads back as the draft that wrote it.
  const back = D.draftFromWidget({ value: { ...f, title: 'Run km' } }, run)
  ok(back.type === 'bar' && back.period === 'week' && back.rangeDays === 90 && back.showGoal && back.title === 'Run km', 'round trip')
  ok(D.draftFromWidget({ value: { tracker: garden.uri, type: 'heatmap', config: {} } }, garden).rangeDays === 0, 'no range reads as all time')
  ok(same(D.chartKinds().map((k) => k.value), ['line', 'bar', 'heatmap', 'stat']), 'the four kinds the lexicon declares')
  ok(D.chartKinds('area').some((k) => k.value === 'area'), 'area only for a chart that has it')
  ok(D.sourceOptions(strength).map((o) => o.value).join() === 'count,field:sets,field:reps,rollup:volume', 'dataset sources')
  for (const list of [D.RANGES, D.PERIODS, D.AGGREGATIONS, D.STATS]) for (const o of list) plain(o.label, 'option')
})

group('charts: tiles', () => {
  // Run: 10 km every other day for 60 days.
  const runVals = Array.from({ length: 60 }, (_, i) => (i % 2 ? 10 : null))
  const runE = numEntries(runVals, 1)
  const bars = D.widgetTile({ value: { type: 'bar', tracker: run.uri, config: { rangeDays: 90, period: 'week', aggregation: 'sum', showGoal: true } } }, run, runE)
  ok(bars.chart?.kind === 'bars' && bars.chart.values.length > 0 && bars.chart.values.length <= 12, `weekly bars: ${bars.chart?.values.length}`)
  ok(bars.chart.goalTop != null && bars.chart.goalTop >= 0 && bars.chart.goalTop <= 100, `the goal sits on the chart: ${bars.chart.goalTop}`)
  ok(bars.value === '300' && bars.unit === 'km' && bars.note === 'total, the last 90 days', `lead: ${bars.value} ${bars.unit}, ${bars.note}`)
  ok(bars.meta === 'Each week' && bars.wide, 'meta and phone width')
  ok(bars.alt.startsWith('Each week, total:') && bars.alt.includes('Goal 20 km'), `bars alt: ${bars.alt.slice(0, 80)}`)
  // Mood: a rating line on 1 to 5, its average to one decimal.
  const moodE = numEntries([3, 4, 2, 3, 4, 4, null])
  const line = D.widgetTile({ value: { type: 'line', tracker: mood.uri, config: { rangeDays: 30 } } }, mood, moodE)
  ok(line.chart?.kind === 'line' && line.chart.min === 1 && line.chart.max === 5, 'a rating is drawn on its own scale')
  ok(line.value === '3.3' && line.note === 'average, the last 30 days', `average to one decimal: ${line.value}`)
  ok(line.chart.values.length === 30, `30 days drawn: ${line.chart.values.length}`)
  // Water: a calendar of whole weeks.
  const waterE = numEntries(Array.from({ length: 20 }, (_, i) => (i % 3 ? 8 : 4)))
  const heat = D.widgetTile({ value: { type: 'heatmap', tracker: water.uri, config: { rangeDays: 90 } } }, water, waterE)
  ok(heat.chart?.kind === 'heatmap' && heat.chart.weeks === 13 && heat.chart.cols.every((c) => c.length === 7), `13 weeks of 7: ${heat.chart?.weeks}`)
  const roles = new Set(heat.chart.cols.flat().map((c) => c.role))
  ok(roles.has('solid') && roles.has('mid'), `shades by the busiest day: ${[...roles]}`)
  ok(heat.chart.cols.flat().filter((c) => c.future).every((c) => c.role === null), 'days to come have no shade')
  ok(heat.alt.startsWith('Calendar of 13 weeks: 20 of'), `calendar alt: ${heat.alt}`)
  ok(!heat.deskWide, 'a 13-week calendar fits one desktop column')
  const yearHeat = D.widgetTile({ value: { type: 'heatmap', tracker: water.uri, config: {} } }, water, waterE)
  ok(yearHeat.deskWide, 'an all-time calendar takes two')
  // Weight: a measure leads with its latest.
  const wE = numEntries([72.0, 71.8, null, 71.5], 1)
  const wl = D.widgetTile({ value: { type: 'line', tracker: weight.uri, config: { rangeDays: 30 } } }, weight, wE)
  ok(wl.value === '71.5' && wl.note === 'latest', `latest: ${wl.value} ${wl.note}`)
  ok(wl.chart.values.filter((v) => v == null).length > 0, 'a measure leaves unlogged days as gaps')
  // Reading: a figure of time, as a duration.
  const rE = [0, 1, 2].map((n) => ({ rkey: `t${n}`, value: { date: key(ago(n)), value: 3960, choice: 'Fiction', createdAt: ago(n).toISOString() } }))
  const fig = D.widgetTile({ value: { type: 'stat', tracker: reading.uri, title: 'Reading time', config: { stat: 'total' } } }, reading, rE)
  ok(fig.heading === 'Reading time' && fig.value === '3h 18m' && fig.unit === '' && fig.chart === null, `a duration: ${fig.value}`)
  ok(fig.note === 'total, all time', `figure note: ${fig.note}`)
  // Strength volume: the rollup's total, not the weekly streak its goal counts.
  const sE = [0, 2].map((n) => ({ rkey: `s${n}`, value: { date: key(ago(n)), fields: [{ key: 'sets', value: 5 }, { key: 'reps', value: 5 }], createdAt: ago(n).toISOString() } }))
  const vol = D.widgetTile({ value: { type: 'bar', tracker: strength.uri, title: 'Volume', config: { rangeDays: 90, period: 'week', aggregation: 'sum', basis: 'rollup', fieldKey: 'volume' } } }, strength, sE)
  ok(vol.value === '50' && vol.note.startsWith('total'), `rollup total: ${vol.value} ${vol.note}`)
  // A list with nothing logged in range.
  const empty = D.widgetTile({ value: { type: 'line', tracker: garden.uri, config: { rangeDays: 30 } } }, garden, [])
  ok(empty.chart === null && empty.note === 'Nothing logged yet.' && empty.value === '', 'nothing logged says so')
  // A chart whose tracker was deleted.
  const gone = D.widgetTile({ value: { type: 'bar', tracker: uri('number', 'gone'), title: 'Old run' } }, null, [])
  ok(gone.missing && gone.heading === 'Old run' && gone.note.includes('deleted'), 'a deleted tracker says so')
  for (const t of [bars, line, heat, wl, fig, vol, empty, gone]) for (const s of [t.meta, t.note, t.alt]) plain(s, `tile ${t.heading}`)
})

group('charts: goal geometry', () => {
  ok(D.lineGoalTop(5, 0, 10) === 50, 'a line goal midway')
  ok(D.lineGoalTop(10, 0, 10) === 10 && D.lineGoalTop(0, 0, 10) === 90, 'top and bottom keep TrendLine’s 10% pad')
  ok(D.lineGoalTop(3, 3, 3) === 50, 'a flat line')
  ok(D.lineGoalTop(null, 0, 1) === null, 'no goal')
  ok(D.barGoalTop(20, 40) === 50 && D.barGoalTop(40, 40) === 0, 'a bar goal from the top')
  ok(D.barGoalTop(80, 40) === 0, 'clamped')
  ok(D.barGoalTop(5, 0) === null, 'no bars')
})

console.log(`\n${checks - failures} of ${checks} checks passed`)
if (failures) process.exit(1)
