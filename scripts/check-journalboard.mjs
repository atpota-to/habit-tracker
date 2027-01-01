#!/usr/bin/env node
/**
 * check-journalboard — journals with photos and custom boards (plan P6.7,
 * P6.8): the pure models behind a list tracker's journal and its composer
 * (src/utils/journal.js) and the Board Select, chart tiles, chart sheet and
 * Arrange (src/utils/dashboard.js), and a measured tracker's charts and
 * board tiles in each reader's units (P8.1: src/utils/charts.js,
 * src/utils/dashboard.js, src/utils/boardTiles.js).
 *
 *   node scripts/check-journalboard.mjs     → exits 0, prints a line per group
 *
 * The analytics behind the charts read the real clock, so the entries here
 * are dated relative to now.
 */
process.env.TZ = 'Europe/London'

import * as J from '../src/utils/journal.js'
import * as D from '../src/utils/dashboard.js'
import * as E from '../src/utils/entryActions.js'
import * as U from '../src/utils/units.js'
import * as C from '../src/utils/charts.js'
import * as B from '../src/utils/boardTiles.js'
import * as RT from '../src/utils/route.js'
import * as WO from '../src/utils/workout.js'
import { setTimeFormatViewer } from '../src/utils/timeOfDay.js'

// The times below are written as the artboards write them (20:30); how each reads
// by default, 8:30 PM, is check-time-format's (D-61).
setTimeFormatViewer('24h')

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
const agoFrom = (at, n, h = 20, m = 0) => new Date(at.getFullYear(), at.getMonth(), at.getDate() - n, h, m)
const ago = (n, h = 20, m = 0) => agoFrom(NOW, n, h, m)
const DID = 'did:plc:checkjournal'
const uri = (coll, rkey) => `at://${DID}/app.ethogram.${coll}/${rkey}`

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
  // In the journal a name carries its day, so the same time on two days (or a
  // pick-a-word list's same word) never names two menus alike.
  const sameTime = [note('a', 0, 7, '', { choice: 'Cloudy' }), note('b', 1, 7, '', { choice: 'Cloudy' }), note('c', 3, 7, 'x'), note('d', 4, 7, 'y')]
  const names = J.journalDays(sameTime, { now: NOW, locale: 'en-GB' }).days.flatMap((d) => d.items.map((i) => i.name))
  ok(new Set(names).size === names.length, `distinct names: ${names.join(' | ')}`)
  ok(names[0] === '“Cloudy” from today, 07:00' && names[1] === '“Cloudy” from yesterday, 07:00', `a word, then the day: ${names[0]}`)
  // Another year's day carries its year ("Tuesday, 29 December 2026" early in January).
  ok(/^the entry from \w+,? \d+ \w+(?: \d{4})?, 07:00$/.test(names[2]), `an untitled entry: ${names[2]}`)
  ok(J.entryName({ title: 'Bean rows', choice: 'Rain', time: '20:47' }, 'Tuesday 13 October') === '“Bean rows” from Tuesday 13 October, 20:47', 'a title wins over a word')
  for (const n of names) plain(n, 'entry name')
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
  // Deleting an entry with photos asks first (no Undo: the PDS drops the blobs).
  const one = J.deleteEntryWords({ title: 'Bean rows', photos: [img('a')] })
  ok(one.title === 'Delete “Bean rows”?' && one.text.startsWith('Its photo goes'), `one photo: ${one.title} ${one.text}`)
  const two = J.deleteEntryWords({ title: '', photos: [img('a'), img('b')] })
  ok(two.title === 'Delete this entry?' && two.text.startsWith('Its 2 photos go'), `two photos: ${two.text}`)
  for (const t of [one.title, one.text, two.text]) plain(t, 'photo copy')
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
const pulse = { ...T('number', 'Resting pulse', { inputMethod: 'value', unit: 'bpm', scale: 0 }), space: 'at:space/did:plc:x/app.ethogram.personal/self' }
const archived = T('number', 'Old', { inputMethod: 'value', archivedAt: '2026-01-01T00:00:00Z' })

const numEntries = (vals, scale = 0, at = NOW) => vals.map((v, i) => (v == null ? null : { rkey: `n${i}`, value: { date: key(agoFrom(at, vals.length - 1 - i)), value: Math.round(v * 10 ** scale), createdAt: agoFrom(at, vals.length - 1 - i).toISOString() } })).filter(Boolean)

group('charts: which trackers, on which board (the sameRepo rule)', () => {
  const pick = D.chartPickList([run, mood, kitchen, pulse, archived, garden]).map((t) => t.value.name)
  ok(same(pick, ['Garden log', 'Mood', 'Resting pulse', 'Run']), `chartable and live, by name: ${pick}`)
  const pub = board('b', 'Weekly', '')
  ok(D.chartRefusal(run, pub) === '', 'a public tracker on a public board')
  const why = D.chartRefusal(pulse, pub)
  ok(why === 'Resting pulse is in a private space, so it can’t go on this board.', `a space tracker on a board that can’t move: ${why}`)
  ok(D.chartRefusal(pulse, pub, 'moves') === '' && plain(D.BOARD_MOVES, 'the move') !== false, 'one the board can move for is taken, and the sheet says it moves')
  ok(D.chartRefusal(pulse, { ...pub, space: pulse.space }) === '', 'the same space would do')
  const [inSpace, offProfile] = [D.newBoardNote(true), D.newBoardNote(false)]
  ok(inSpace.kind === 'space' && !/looked up|profile/.test(inSpace.text), 'a new board kept in the space never says it can be looked up')
  ok(offProfile.kind === 'off-profile' && /can still be looked up/.test(offProfile.text), 'one kept in the public repo says it can be')
  for (const n of [inSpace, offProfile]) plain(n.text, 'the new board’s line')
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
  const steps = new Set(heat.chart.cols.flat().map((c) => c.step))
  ok(steps.has(4) && steps.has(2), `steps by the busiest day: ${[...steps]}`)
  ok(heat.chart.cols.flat().filter((c) => c.future).every((c) => c.step === null), 'days to come have no shade')
  ok(heat.meta === '' && heat.note === 'total, the last 90 days', `a calendar has no meta, the note says how long: ${heat.meta}`)
  // The steps rise with the day's value (8 of 8 is the top, 4 of 8 the second).
  const cells = heat.chart.cols.flat().filter((c) => c.value > 0)
  ok(cells.every((c) => c.step === (c.value === 8 ? 4 : 2)), 'the step follows the value')
  const empties = D.heatmapColumns([{ key: 'a', weekday: 0, value: 0 }, { key: 'b', weekday: 1, value: 1 }, { key: 'c', weekday: 2, value: 2 }, { key: 'd', weekday: 3, value: 3 }, { key: 'e', weekday: 4, value: 4 }])
  ok(same(empties.cols[0].map((c) => c.step), [null, 1, 2, 3, 4]), `quarters to steps 1 to 4: ${empties.cols[0].map((c) => c.step)}`)
  ok(heat.kindWord === 'Calendar' && bars.kindWord === 'Bars, each week', `Arrange names the kind: ${heat.kindWord}, ${bars.kindWord}`)
  ok(heat.alt.startsWith('Calendar of 13 weeks: 20 of') && heat.alt.endsWith(', the most 8 glasses in a day'), `calendar alt: ${heat.alt}`)
  // A journal of one note a day: no "the most 1 entries in a day".
  const oneADay = D.widgetTile({ value: { type: 'heatmap', tracker: garden.uri, config: { rangeDays: 30 } } }, garden, [0, 2, 5].map((n) => note(`g${n}`, n, 9, 'Weeded')))
  ok(/^Calendar of \d+ weeks: 3 of \d+ days logged$/.test(oneADay.alt), `one a day says no most: ${oneADay.alt}`)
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

group('charts: how often the goal was met (the rate figure)', () => {
  // Water: 8 a day (latest). Days of 8, 6, 8, 5, then today 5 so far.
  const wE = numEntries([8, 6, 8, 5, 5])
  ok(D.ratePeriod(water) === 'day', 'a latest reading is met by the day')
  const wr = D.goalRate(water, wE, NOW)
  ok(wr.met === 2 && wr.of === 4, `2 of 4 finished days met, today not yet: ${JSON.stringify(wr)}`)
  const wr2 = D.goalRate(water, numEntries([8, 6, 8, 5, 8]), NOW)
  ok(wr2.met === 3 && wr2.of === 5, `today counts once it is met: ${JSON.stringify(wr2)}`)
  const fig = D.widgetTile({ value: { type: 'stat', tracker: water.uri, config: { stat: 'rate' } } }, water, wE, NOW)
  ok(fig.value === '50' && fig.unit === '%' && fig.note === '2 of 4 days met', `the tile: ${fig.value}${fig.unit}, ${fig.note}`)
  // Run: 20 km a week, judged on each week's sum (scale 1).
  ok(D.ratePeriod(run) === 'week', 'a reach narrowed to a week is met by the week')
  const mon = (weeksAgo) => {
    const d = new Date(NOW.getFullYear(), NOW.getMonth(), NOW.getDate() - ((NOW.getDay() + 6) % 7) - 7 * weeksAgo, 9)
    return d
  }
  const runE = [
    [3, 0, 150], [3, 2, 100], // 25 km: met
    [2, 0, 120], [2, 1, 60], // 18 km: not met
    [1, 0, 200], // 20 km: met
  ].map(([w, plus, v], i) => {
    const d = new Date(mon(w).getFullYear(), mon(w).getMonth(), mon(w).getDate() + plus, 9)
    return { rkey: `r${i}`, value: { date: key(d), value: v, createdAt: d.toISOString() } }
  })
  const rr = D.goalRate(run, runE, NOW)
  ok(rr.met === 2 && rr.of === 3, `2 of 3 weeks met: ${JSON.stringify(rr)}`)
  // A weekly streak of 3 days with rows, counted per week.
  ok(D.ratePeriod(strength) === 'week', 'a weekly streak by the week')
  // No goal, or a goal met once (a running total): no rate on offer.
  ok(D.ratePeriod(weight) === null && D.ratePeriod(mood) === null && D.ratePeriod(garden) === null, 'no goal, no rate')
  const total = T('number', 'Pages', { inputMethod: 'value', scale: 0, goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 } })
  ok(D.ratePeriod(total) === null, 'a running total is met once, not per period')
  ok(!D.statOptions(weight).some((o) => o.value === 'rate'), 'not offered without a goal')
  ok(D.statOptions(run).find((o) => o.value === 'rate')?.label === 'Weeks the goal was met', 'named for its period')
  const none = D.widgetTile({ value: { type: 'stat', tracker: weight.uri, config: { stat: 'rate' } } }, weight, numEntries([71, 72]), NOW)
  ok(none.value === '' && none.note.includes('no goal'), `a stored rate without a goal says so: ${none.note}`)
  ok(D.draftFromWidget({ value: { tracker: weight.uri, type: 'stat', config: { stat: 'rate' } } }, weight).stat === 'total', 'and edits as the total')
  // Time keeps the % (its other figures are durations, with no unit).
  const timed = T('time', 'Practice', { inputMethod: 'clock', goal: { type: 'streak', cadence: { frequency: 'daily' } } })
  const tE = [1, 2].map((n) => ({ rkey: `p${n}`, value: { date: key(ago(n)), value: 600, createdAt: ago(n).toISOString() } }))
  const tf = D.widgetTile({ value: { type: 'stat', tracker: timed.uri, config: { stat: 'rate' } } }, timed, tE, NOW)
  ok(tf.value === '100' && tf.unit === '%', `a time tracker's rate keeps its %: ${tf.value} ${tf.unit}`)
  for (const t of [fig, none, tf]) plain(t.note, 'rate note')
})

group('boards: phone widths', () => {
  ok(same(D.phoneSpans([true, false, false, true]), [2, 1, 1, 2]), 'two figures share a row')
  ok(same(D.phoneSpans([true, false, true]), [2, 2, 2]), 'a figure alone takes the row')
  ok(same(D.phoneSpans([false, false, false]), [1, 1, 2]), 'the odd one out at the end')
  ok(same(D.phoneSpans([]), []), 'nothing')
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

/* --------------------------------------------- deleting an entry with photos */

// utils/entryActions.js#deleteEntry: every caller (the journal, History,
// your own card in Friends, the activity page, your profile's check-ins)
// gets no Undo for an entry with photos, since the PDS lets go of the blobs
// with the record and a re-put would be refused; a caller can ask first.
{
  const name = 'deleting: photos have no Undo, and a caller can ask first'
  const before = failures
  try {
    const garden = { uri: uri('list', 'g'), substrate: 'list', value: { name: 'Garden log', inputMethod: 'composer' } }
    const rows = { uri: uri('dataset', 'r'), substrate: 'dataset', value: { name: 'Strength', fields: [] } }
    const calls = []
    const actions = Object.fromEntries(['clearDay', 'deleteTimeEntry', 'deleteListEntry', 'deleteRow', 'deleteGameSession', 'toggleMilestone', 'restoreEntry'].map((n) => [n, async (...a) => calls.push(n)]))
    const toasts = []
    const toast = (...a) => toasts.push(a)
    const withPhotos = note('p', 0, 20, 'Bean rows', { images: [img('c1', 'Rows'), img('c2')] })
    const plainNote = note('q', 0, 21, 'Watered')

    ok(E.photoCount(withPhotos) === 2 && E.photoCount(plainNote) === 0 && E.photoCount({ value: { images: [{ alt: 'no blob' }] } }) === 0, 'photoCount counts blobs only')
    ok(E.deletedWords(0) === 'Entry deleted' && E.deletedWords(1) === 'Entry and its photo deleted' && E.deletedWords(2) === 'Entry and its 2 photos deleted' && E.deletedWords(0, 2) === '2 entries deleted', 'deletedWords')

    // Photos can't come back: with no confirm to ask, the delete is refused and nothing is written.
    const c0 = calls.length
    const t0 = toasts.length
    ok((await E.deleteEntry(garden, withPhotos, { actions, toast })) === false && calls.length === c0, 'without a confirm an entry with photos is refused')
    ok(toasts.length === t0, `and says nothing: ${JSON.stringify(toasts.at(-1))}`)

    // A caller that asks: declined deletes nothing, accepted deletes, still no Undo.
    let asked = null
    const n = calls.length
    ok((await E.deleteEntry(garden, withPhotos, { actions, toast, confirm: (w) => ((asked = w), false) })) === false && calls.length === n, 'declined: nothing deleted')
    ok(asked?.photos === 2, 'the confirm is told how many photos')
    ok((await E.deleteEntry(rows, { ...withPhotos, rkey: 'r1' }, { actions, toast, confirm: async () => true })) === true && calls.at(-1) === 'deleteRow', 'a dataset row with photos, accepted')
    ok(!toasts.at(-1)[3], 'no Undo for the row either')

    // No photos: no question, and Undo as before.
    let bothered = false
    const t = toasts.length
    await E.deleteEntry(garden, plainNote, { actions, toast, confirm: () => ((bothered = true), true) })
    ok(!bothered && toasts.length === t + 1 && toasts.at(-1)[3]?.label === 'Undo', 'an entry without photos is not asked about and keeps Undo')
    await toasts.at(-1)[3].onAction()
    ok(calls.at(-1) === 'restoreEntry', 'Undo restores it')
    for (const w of [E.deletedWords(0), E.deletedWords(1), E.deletedWords(3)]) plain(w, 'delete toast')
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

group('charts: a figure is as of the moment given, never the real clock (P6.18)', () => {
  // Meditate-like: done every day for the last 5 days up to NOW.
  const daily = T('number', 'Sit', { inputMethod: 'toggle', scale: 0, goal: { type: 'streak', cadence: { frequency: 'daily' } } })
  const done = [4, 3, 2, 1, 0].map((n) => ({ rkey: `s${n}`, value: { date: key(ago(n)), value: 1, createdAt: ago(n).toISOString() } }))
  const w = { value: { type: 'stat', tracker: daily.uri, config: { stat: 'streak' } } }
  const today = D.widgetTile(w, daily, done, NOW)
  ok(today.value === '5', `a streak today: ${today.value}`)
  // A week on, the same entries make no running streak: the moment given decides.
  const later = new Date(NOW.getFullYear(), NOW.getMonth(), NOW.getDate() + 7, 12)
  const after = D.widgetTile(w, daily, done, later)
  ok(after.value === '0', `a week later the streak has run out: ${after.value}`)
  // Two days back it was 3, and the chart says so with nothing after that day.
  const back = new Date(NOW.getFullYear(), NOW.getMonth(), NOW.getDate() - 2, 21)
  ok(D.widgetTile(w, daily, done, back).value === '3', 'two days back it was three')
  // A day series ends on the moment given: a 7-day line a week on is all gap.
  const lineLater = D.widgetTile({ value: { type: 'line', tracker: daily.uri, config: { rangeDays: 7 } } }, daily, done, later)
  ok(lineLater.note === 'Nothing logged yet.' || /Nothing/.test(lineLater.alt || lineLater.note), `a week on, the last 7 days have nothing: ${lineLater.note} / ${lineLater.alt}`)
})

/* ------------------------------------------- measured charts and tiles (P8.1) */

// A measured tracker stores its base unit at the dimension's scale (metres at
// 3, grams at 1) and every figure reads in the viewer's units (D-24, D-25);
// the chart's values, bounds and goal stay record numbers. Each block pins
// the viewer (the Node default is the machine's region) and resets it after.
const runM = T('number', 'Run km', { inputMethod: 'value', ...U.measureFields('distance', null, 'metric'), goal: { type: 'reach', aggregation: 'sum', period: 'week', scope: 'current', targetValue: 20000000 } })
const weightM = T('number', 'Weight kg', { inputMethod: 'value', ...U.measureFields('mass', null, 'metric') })
const strengthM = T('dataset', 'Lifts', {
  inputMethod: 'form',
  fields: [
    { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
    { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
    { key: 'weight', label: 'Weight', type: 'number', ...U.measureFields('mass', null, 'metric') },
  ],
  rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', dimension: 'mass' }],
})
// The measured tiles' moment: a Tuesday evening, after the day's entries, so
// the week buckets hold the same days whatever day the check runs.
const MEASURED_AT = new Date(2026, 9, 20, 21)
// 100 kg a lift (100000 g at scale 1), 5 × 5: a 2,500 kg volume a row.
const liftE = [0, 2].map((n) => ({ rkey: `l${n}`, value: { date: key(agoFrom(MEASURED_AT, n)), fields: [{ key: 'sets', value: 5 }, { key: 'reps', value: 5 }, { key: 'weight', value: 1000000 }], createdAt: agoFrom(MEASURED_AT, n).toISOString() } }))
const asViewer = (system, fn) => {
  U.setUnitsViewer({ system, did: DID })
  try {
    fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}

group('charts: a measured series names its measure; free text and counts do not', () => {
  ok(same(C.projectSeries('number', [], runM).measure, {}), 'a measured amount')
  ok(C.projectSeries('number', [], run).measure === null, 'a free-text amount')
  ok(C.projectSeries('number', [], water).measure === null && C.projectSeries('number', [], mood).measure === null, 'a counter and a rating never measure')
  ok(same(C.projectSeries('dataset', [], strengthM, { basis: 'field', fieldKey: 'weight' }).measure, { field: 'weight' }), 'a measured column')
  ok(same(C.projectSeries('dataset', [], strengthM, { basis: 'rollup', fieldKey: 'volume' }).measure, { field: { rollup: 'volume' } }), 'a measured rollup')
  ok(C.projectSeries('dataset', [], strengthM, { basis: 'field', fieldKey: 'sets' }).measure === null, 'a plain number column')
  ok(C.projectSeries('dataset', [], strengthM).measure === null, 'a count of rows')
  ok(C.projectSeries('dataset', [], strength, { basis: 'rollup', fieldKey: 'volume' }).measure === null, 'a free-text rollup')
  ok(C.projectSeries('time', [], reading).measure === null && C.projectSeries('list', [], garden).measure === null, 'time and lists')
  asViewer('metric', () => ok(C.projectSeries('number', [], runM).unit === 'km', 'the unit is the reader’s: km'))
  asViewer('imperial', () => {
    ok(C.projectSeries('number', [], runM).unit === 'mi', 'mi')
    ok(C.projectSeries('dataset', [], strengthM, { basis: 'rollup', fieldKey: 'volume' }).unit === 'lb', 'a rollup’s unit is the reader’s too')
  })
  // The series itself stays in the base unit at the record's scale.
  const p = C.projectSeries('number', numEntries([5000], 3), runM)
  ok(p.scale === 3 && p.entries[0].value.value === 5000000, `record numbers untouched: ${p.scale} ${p.entries[0]?.value.value}`)
})

group('charts: a measured tile reads in each viewer’s units; its geometry never moves', () => {
  // Run: 10 km every other day for 60 days, in metres.
  const at = MEASURED_AT
  const runE = numEntries(Array.from({ length: 60 }, (_, i) => (i % 2 ? 10000 : null)), 3, at)
  const barsW = { value: { type: 'bar', tracker: runM.uri, config: { rangeDays: 90, period: 'week', aggregation: 'sum', showGoal: true } } }
  const wE = numEntries([72000, 71800, null, 71500], 1, at)
  const lineW = { value: { type: 'line', tracker: weightM.uri, config: { rangeDays: 30 } } }
  let metric
  asViewer('metric', () => {
    const bars = D.widgetTile(barsW, runM, runE, at)
    metric = bars
    ok(bars.value === '300.00' && bars.unit === 'km' && bars.note === 'total, the last 90 days', `metric lead: ${bars.value} ${bars.unit}, ${bars.note}`)
    ok(bars.alt.includes('Goal 20.00 km') && bars.alt.includes(' 10.00 km'), `bars alt in km: ${bars.alt.slice(-60)}`)
    const wl = D.widgetTile(lineW, weightM, wE, at)
    ok(wl.value === '71.5' && wl.unit === 'kg' && wl.note === 'latest', `latest in kg: ${wl.value} ${wl.unit}`)
    ok(wl.alt === 'Line of each day over the last 30 days: from 72.0 kg to 71.5 kg', `line alt: ${wl.alt}`)
    ok(wl.chart.min === 71500 && wl.chart.max === 72000, `bounds stay grams: ${wl.chart.min} ${wl.chart.max}`)
    const avg = D.widgetTile({ value: { type: 'stat', tracker: weightM.uri, config: { stat: 'average' } } }, weightM, wE, at)
    ok(avg.value === '71.8' && avg.unit === 'kg', `an average at the unit's places: ${avg.value} ${avg.unit}`)
    const vol = D.widgetTile({ value: { type: 'bar', tracker: strengthM.uri, config: { rangeDays: 90, period: 'week', aggregation: 'sum', basis: 'rollup', fieldKey: 'volume' } } }, strengthM, liftE, at)
    ok(vol.value === '5,000.0' && vol.unit === 'kg' && vol.alt.endsWith('2,500.0 kg'), `a measured rollup: ${vol.value} ${vol.unit}, ${vol.alt.slice(-20)}`)
    const best = D.widgetTile({ value: { type: 'stat', tracker: strengthM.uri, config: { stat: 'best', basis: 'field', fieldKey: 'weight' } } }, strengthM, liftE, at)
    ok(best.value === '100.0' && best.unit === 'kg', `a measured column: ${best.value} ${best.unit}`)
    const m = C.widgetModel({ value: { type: 'stat', tracker: weightM.uri, config: { stat: 'current' } } }, weightM, wE, at)
    ok(m.headline.value === '71.5' && m.headline.unit === 'kg' && m.share.valueText === '71.5 kg', `the headline and its share text: ${m.share.valueText}`)
    // A count of entries per week stays a count.
    const counts = D.widgetTile({ value: { type: 'bar', tracker: runM.uri, config: { rangeDays: 90, period: 'week', aggregation: 'count' } } }, runM, runE, at)
    ok(counts.alt.startsWith('Each week, days logged:') && !/ km\b/.test(counts.alt) && / \d,/.test(counts.alt), `counted bars carry no unit: ${counts.alt.slice(0, 90)}`)
    for (const t of [bars, wl, avg, vol, best]) plain(t.alt, `measured tile ${t.heading}`)
  })
  asViewer('imperial', () => {
    const bars = D.widgetTile(barsW, runM, runE, at)
    ok(bars.value === '186.41' && bars.unit === 'mi', `imperial lead: ${bars.value} ${bars.unit}`)
    ok(bars.alt.includes('Goal 12.43 mi') && bars.alt.includes(' 6.21 mi'), `bars alt in miles: ${bars.alt.slice(-60)}`)
    ok(same(bars.chart, metric.chart), 'the bars, their top and the goal line are the same picture')
    const wl = D.widgetTile(lineW, weightM, wE, at)
    ok(wl.value === '157.6' && wl.unit === 'lb', `latest in lb: ${wl.value} ${wl.unit}`)
    ok(wl.alt === 'Line of each day over the last 30 days: from 158.7 lb to 157.6 lb', `line alt: ${wl.alt}`)
    const vol = D.widgetTile({ value: { type: 'bar', tracker: strengthM.uri, config: { rangeDays: 90, period: 'week', aggregation: 'sum', basis: 'rollup', fieldKey: 'volume' } } }, strengthM, liftE, at)
    ok(vol.value === '11,023.1' && vol.unit === 'lb', `a rollup in lb: ${vol.value} ${vol.unit}`)
    const best = D.widgetTile({ value: { type: 'stat', tracker: strengthM.uri, config: { stat: 'best', basis: 'field', fieldKey: 'weight' } } }, strengthM, liftE, at)
    ok(best.value === '220.5' && best.unit === 'lb', `a column in lb: ${best.value} ${best.unit}`)
    // Free text never converts, whatever the viewer reads in.
    const ft = D.widgetTile({ value: { type: 'line', tracker: weight.uri, config: { rangeDays: 30 } } }, weight, numEntries([72.0, 71.8, null, 71.5], 1, at), at)
    ok(ft.value === '71.5' && ft.unit === 'kg', `free text in imperial: ${ft.value} ${ft.unit}`)
  })
})

group('charts: a workout’s moving time reads as a duration, never seconds (D-28)', () => {
  const now = new Date(2026, 9, 18, 20, 20)
  const fields = [
    { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
    { key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 },
  ]
  const workout = { substrate: 'dataset', uri: uri('dataset', 'wrun'), rkey: 'wrun', value: { name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields } }
  const form = { substrate: 'dataset', uri: uri('dataset', 'plain'), rkey: 'plain', value: { name: 'Log', inputMethod: 'form', fields } }
  // 52:10, 1:02:05 and 45:00 on three days of this week; 1:20:00 the week before.
  const row = (d, s) => ({ rkey: `r${d}`, value: { date: `2026-10-${pad(d)}`, fields: [{ key: 'distance', value: 10000000 }, { key: 'moving', value: s }], createdAt: new Date(2026, 9, d, 7).toISOString() } })
  const rows = [row(6, 4800), row(13, 3130), row(15, 3725), row(17, 2700)]
  const moving = (type, config) => ({ value: { type, tracker: workout.uri, config: { basis: 'field', fieldKey: 'moving', ...config } } })
  const bars = D.widgetTile(moving('bar', { rangeDays: 30, period: 'week', aggregation: 'sum' }), workout, rows, now)
  ok(bars.value === '3h 59m' && bars.unit === '', `the total: ${bars.value} ${bars.unit}`)
  ok(bars.alt.endsWith('Oct 5 1h 20m, Oct 12 2h 39m') && !/\d s\b/.test(bars.alt), `the bars' words: ${bars.alt}`)
  const best = D.widgetTile(moving('stat', { stat: 'best' }), workout, rows, now)
  const avg = D.widgetTile(moving('stat', { stat: 'average' }), workout, rows, now)
  ok(best.value === '1h 20m' && best.unit === '' && avg.value === '59m' && avg.unit === '', `best day ${best.value}, average ${avg.value}`)
  const counted = D.widgetTile(moving('bar', { rangeDays: 30, period: 'week', aggregation: 'count' }), workout, rows, now)
  ok(counted.alt.endsWith('Oct 5 1, Oct 12 3'), `a count of rows stays a count: ${counted.alt}`)
  const line = D.widgetTile(moving('line', { rangeDays: 7 }), workout, rows, now)
  ok(line.alt === 'Line of each day over the last 7 days: from 52m to 45m', `the line's words: ${line.alt}`)
  // Another client's moving time in minutes reads true.
  const inMinutes = { ...workout, value: { ...workout.value, fields: fields.map((f) => (f.key === 'moving' ? { ...f, unit: 'min' } : f)) } }
  ok(D.widgetTile(moving('stat', { stat: 'total' }), inMinutes, [row(13, 52), row(15, 62)], now).value === '1h 54m', 'minutes read as minutes')
  // A plain form's duration column, and a workout's distance, read as before.
  const plainBars = D.widgetTile({ value: { type: 'bar', tracker: form.uri, config: { basis: 'field', fieldKey: 'moving', rangeDays: 30, period: 'week', aggregation: 'sum' } } }, form, rows, now)
  ok(plainBars.value === '14,355' && plainBars.unit === 's', `a plain form's seconds: ${plainBars.value} ${plainBars.unit}`)
  asViewer('metric', () => {
    const km = D.widgetTile({ value: { type: 'stat', tracker: workout.uri, config: { basis: 'field', fieldKey: 'distance', stat: 'total' } } }, workout, rows, now)
    ok(km.value === '40' && km.unit === 'km', `the distance: ${km.value} ${km.unit}`)
  })
  for (const t of [bars, best, avg, counted, line]) plain(t.alt, `workout tile ${t.heading}`)
})

group('board tiles: a measured amount, a trend and a row in each viewer’s units', () => {
  const now = new Date(2026, 9, 18, 20, 20)
  const day = (d, real, scale, h = 19) => ({ rkey: `d${d}`, value: { date: `2026-10-${pad(d)}`, value: Math.round(real * 10 ** scale), createdAt: new Date(2026, 9, d, h).toISOString() } })
  // 14.1 km this week of 20: metres at scale 3.
  const runWeek = [day(12, 5500, 3), day(14, 8000, 3), day(16, 600, 3)]
  const pub = (t) => ({ ...t, value: { ...t.value, visibility: 'public' } })
  // Weight this month: 72.0, 71.8, 71.4 kg, in grams at scale 1.
  const weighIns = [day(1, 72000, 1, 7), day(10, 71800, 1, 7), day(18, 71400, 1, 7)]
  let metric
  asViewer('metric', () => {
    const t = B.tileModel(runM, runWeek, { now })
    metric = t
    ok(t.kind === 'bars' && t.value === '14.10' && t.unit === 'of 20 km' && t.note === '5.90 km to go', `the week: ${t.value} ${t.unit}, ${t.note}`)
    ok(t.summary === 'Run km, 14.10 of 20 km this week, 5.90 km to go', `summary: ${t.summary}`)
    ok(t.chart.label === 'Run km this week: Monday 5.50 km, Wednesday 8.00 km, Friday 0.60 km. 5.90 km to go', `label: ${t.chart.label}`)
    ok(t.chart.format(5500) === '5.50 km', 'a bar’s figure')
    ok(same(t.chart.values, [5500, null, 8000, null, 600, null, null]) && t.chart.pending === 5900, `bars and the pending bar stay metres: ${t.chart.values} ${t.chart.pending}`)
    ok(B.rowReading(pub(runM), runWeek, { now }) === '14.10 of 20 km this week', 'the list row')
    const w = B.tileModel(weightM, weighIns, { now })
    ok(w.kind === 'trend' && w.value === '71.4' && w.unit === 'kg' && w.meta === '−0.6 kg this month', `trend: ${w.value} ${w.unit}, ${w.meta}`)
    ok(w.chart.label === 'Weight kg this month, from 72.0 kg to 71.4 kg' && same(w.chart.values, [72000, 71800, 71400]), `trend chart: ${w.chart.label}`)
    ok(B.tileModel(weightM, [day(1, 71400, 1), day(18, 71420, 1)], { now }).meta === 'No change this month', '20 g reads as no change')
    ok(B.rowReading(pub(weightM), weighIns, { now }) === '71.4 kg today', 'the last reading')
    const last = B.tileModel(runM, runWeek, { now: new Date(2026, 9, 25, 20), weekOffset: -1 })
    ok(last.value === '14.10' && last.summary === 'Run km, 14.10 of 20 km last week, 5.90 km to go', `last week: ${last.summary}`)
  })
  asViewer('imperial', () => {
    const t = B.tileModel(runM, runWeek, { now })
    ok(t.value === '8.76' && t.unit === 'of 12.43 mi' && t.note === '3.67 mi to go', `the week in miles: ${t.value} ${t.unit}, ${t.note}`)
    ok(t.chart.label === 'Run km this week: Monday 3.42 mi, Wednesday 4.97 mi, Friday 0.37 mi. 3.67 mi to go', `label: ${t.chart.label}`)
    ok(same(t.chart, { ...metric.chart, format: t.chart.format, label: t.chart.label }), 'the same bars')
    ok(B.rowReading(pub(runM), runWeek, { now }) === '8.76 of 12.43 mi this week', 'the list row in miles')
    const w = B.tileModel(weightM, weighIns, { now })
    ok(w.value === '157.4' && w.unit === 'lb' && w.meta === '−1.3 lb this month', `trend in lb: ${w.value} ${w.unit}, ${w.meta}`)
    ok(B.rowReading(pub(weightM), weighIns, { now }) === '157.4 lb today', 'the last reading in lb')
    // The free-text Run (km at scale 1) is untouched in imperial.
    const ft = B.tileModel(run, [day(12, 5.5, 1), day(14, 8, 1), day(16, 0.6, 1)], { now })
    ok(ft.value === '14.1' && ft.unit === 'of 20 km' && ft.note === '5.9 km to go', `free text: ${ft.value} ${ft.unit}, ${ft.note}`)
  })
})

group('board tiles: a workout with routes draws its newest route (P8.6)', () => {
  const now = new Date(2026, 9, 18, 20, 20)
  // A made-up 10 km loop, stored as utils/route.js#storedRoute stores it.
  const loop = Array.from({ length: 400 }, (_, i) => {
    const a = (2 * Math.PI * i) / 399
    const r = 10000 / (2 * Math.PI)
    return { lat: 10 + (r * Math.sin(a)) / 111320, lon: 20 + (r * (1 - Math.cos(a))) / (111320 * Math.cos((10 * Math.PI) / 180)) }
  })
  const pub = RT.storedRoute(loop, 'public')
  const priv = RT.storedRoute(loop, 'private')
  ok(RT.isPublicRoute(pub) && RT.isRouteShape(priv), 'the routes are stored routes')
  const fields = WO.workoutColumns('run')
  const workout = (extra = {}) => T('dataset', 'Running', { inputMethod: 'form', entryMode: 'workout', sport: 'run', visibility: 'public', color: 'brick', fields, ...extra })
  const on = workout({ routes: { visibility: 'public' } })
  const off = workout()
  const onPriv = workout({ routes: { visibility: 'private' } })
  const form = T('dataset', 'Log', { inputMethod: 'form', visibility: 'public', fields })
  const row = (d, km, secs, more = {}) => ({
    rkey: `r${d}`,
    value: { date: `2026-10-${pad(d)}`, fields: [{ key: 'distance', value: Math.round(km * 1e6) }, { key: 'moving', value: secs }], ...more, createdAt: new Date(2026, 9, d, 7).toISOString() },
  })
  const routed = [row(13, 10.2, 3130, { route: pub, auto: true }), row(15, 7.3, 2190), row(17, 10, 3000, { route: pub, auto: true })]
  const bare = routed.map((e) => {
    const { route: _r, ...value } = e.value
    return { ...e, value }
  })
  asViewer('metric', () => {
    const tOn = B.tileModel(on, routed, { now })
    const tOff = B.tileModel(off, routed, { now })
    ok(tOn.kind === 'session', `routes on: still a session tile (${tOn.kind})`)
    ok(same(tOn.chart.route, { polyline: pub.polyline, label: 'Route of the run yesterday, 10 km' }), `…its chart gains the newest row's route: ${JSON.stringify(tOn.chart.route?.label)}`)
    const { route: _route, ...onChart } = tOn.chart
    ok(same({ ...tOn, chart: onChart }, tOff), 'less the route, the tile is the routes-off one: words and summary unchanged')
    ok(!('route' in tOff.chart), 'routes off: no route on the tile')
    ok(same(tOff, B.tileModel(off, bare, { now })), "routes off: the rows' routes change nothing")
    // Pinned: a routes-off workout's tile as P8.5 draws it.
    ok(tOff.value === '27.5' && tOff.unit === 'km' && tOff.meta === '3 runs this week', `the routes-off tile: ${tOff.value} ${tOff.unit}, ${tOff.meta}`)
    ok(same(tOff.chart, { when: 'Yesterday', rows: ['10 km · 50:00 · 5:00 /km'] }), `…its rows: ${JSON.stringify(tOff.chart)}`)
    ok(tOff.summary === 'Running, 27.5 km this week, 3 runs. Last run yesterday: 10 km · 50:00 · 5:00 /km', `…its summary: ${tOff.summary}`)
    // The newest row without a route: the rows, not an older route.
    const lastBare = [...routed, row(18, 5, 1500)]
    ok(!('route' in B.tileModel(on, lastBare, { now }).chart), "the newest row has no route: the tile draws the rows")
    // A private route: the owner's, from the part.
    const parted = [row(17, 10, 3000, { auto: true })].map((e) => ({ ...e, part: { value: { fields: [], route: priv } } }))
    ok(B.tileModel(onPriv, parted, { now }).chart.route?.polyline === priv.polyline, "routes private: the part's route")
    ok(!('route' in B.tileModel(onPriv, parted.map(({ part: _p, ...e }) => e), { now }).chart), '…none while the part isn’t joined')
    // A plain form is untouched, whatever its rows carry.
    ok(same(B.tileModel(form, routed, { now }), B.tileModel(form, bare, { now })), "a plain form's tile: the same with or without routes on its rows")
    ok(same(B.tileModel({ ...form, value: { ...form.value, routes: { visibility: 'public' } } }, routed, { now }), B.tileModel(form, bare, { now })), '…even with a stray routes setting')
    plain(tOn.chart.route.label, 'the route’s label')
  })
})

group('private fields: a chart whose figure reads a private value (widgetReadsPrivate, P8.3)', () => {
  const ride = T('dataset', 'Ride', {
    inputMethod: 'form',
    visibility: 'public',
    fields: [
      { key: 'km', label: 'Distance', type: 'number' },
      { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' },
      { key: 'kcal', label: 'Calories', type: 'number', visibility: 'unlisted' },
    ],
    rollups: [
      { key: 'beats', label: 'Beats', expr: 'km * hr' },
      { key: 'load', label: 'Load', expr: 'km * kcal' },
    ],
    goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 2 } },
  })
  const rideHrGoal = { ...ride, value: { ...ride.value, goal: { type: 'reach', basis: 'field', key: 'hr', aggregation: 'mean', direction: 'decrease', targetValue: 140 } } }
  const w = (type, config = {}) => ({ value: { type, config } })
  ok(D.widgetReadsPrivate(w('line', { basis: 'field', fieldKey: 'hr' }), ride) === true, 'a chart of Heart rate (private)')
  ok(D.widgetReadsPrivate(w('bar', { basis: 'rollup', fieldKey: 'beats' }), ride) === true, 'a chart of a total over Heart rate')
  ok(D.widgetReadsPrivate(w('line', { basis: 'field', fieldKey: 'km' }), ride) === false, 'a chart of Distance (public)')
  ok(D.widgetReadsPrivate(w('line', { basis: 'field', fieldKey: 'kcal' }), ride) === false, 'off your profile is still the owner’s to see: not private')
  ok(D.widgetReadsPrivate(w('bar', { basis: 'rollup', fieldKey: 'load' }), ride) === false, 'a total over public and off-your-profile columns')
  ok(D.widgetReadsPrivate(w('heatmap'), ride) === false, 'a count of rows reads none')
  ok(D.widgetReadsPrivate(w('stat', { stat: 'rate' }), rideHrGoal) === true, 'how often a goal over Heart rate was met')
  ok(D.widgetReadsPrivate(w('stat', { stat: 'rate' }), ride) === false, 'how often a goal that reads no column was met')
  ok(D.widgetReadsPrivate(w('stat', { stat: 'total' }), rideHrGoal) === false, 'a goal over Heart rate, but a count’s figure')
  ok(D.widgetReadsPrivate(null, ride) === false && D.widgetReadsPrivate(w('line'), null) === false, 'no widget or no tracker: false')
  for (const t of [run, mood, water, weight, reading, garden, strength, kitchen]) {
    ok(['line', 'bar', 'heatmap', 'area', 'stat'].every((type) => D.widgetReadsPrivate(w(type, { basis: 'field', fieldKey: 'reps', stat: 'rate' }), t) === false), `${t.value.name}: no column visibility, never private`)
  }
})

console.log(`\n${checks - failures} of ${checks} checks passed`)
if (failures) process.exit(1)
