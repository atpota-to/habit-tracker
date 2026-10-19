#!/usr/bin/env node
/**
 * check-timeprojgame — time tracking, projects and games in depth (plan P6.4
 * to P6.6): the pure models behind a time tracker's page and its running
 * clock (src/utils/timeTracking.js), a project's steps (src/utils/projectSteps.js),
 * a game's scorecard (src/utils/gameScorecard.js), and the settings rules
 * they lean on (src/utils/trackerForm.js: a game's locks once matches exist,
 * a step's link changed in settings).
 *
 *   node scripts/check-timeprojgame.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import * as T from '../src/utils/timeTracking.js'
import * as P from '../src/utils/projectSteps.js'
import * as G from '../src/utils/gameScorecard.js'
import * as F from '../src/utils/trackerForm.js'
import { buildFields } from '../src/utils/trackerDraft.js'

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
// Spec §7: no em dashes in UI copy, sentence case, no jargon.
const NO_DASH = (s) => !String(s).includes('—')

// Sunday 18 October 2026, 20:20 (the artboards' moment).
const NOW = new Date(2026, 9, 18, 20, 20)
const at = (off, h, m) => new Date(2026, 9, 18 - off, h, m)
const key = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
const session = (rkey, start, min, choice, note) => ({
  rkey,
  value: { date: key(start), value: min * 60, startedAt: start.toISOString(), endedAt: new Date(start.getTime() + min * 60000).toISOString(), choice, note },
})

/* ===================================================================== time */

group('time: the week by category counts the running session', () => {
  const entries = [
    session('a', at(6, 21, 5), 40, 'Fiction'), // Monday
    session('b', at(4, 12, 40), 55, 'Non-fiction'),
    session('c', at(0, 12, 35), 29, 'Non-fiction'),
    session('d', at(8, 10, 0), 90, 'Fiction'), // last week: out
    session('e', at(1, 9, 0), 10, undefined),
  ]
  const plain = T.weekByCategory(entries, NOW)
  ok(same(plain.map((g) => g.label), ['Non-fiction', 'Fiction', 'No category']), 'most first, last week left out, no category named')
  ok(plain[0].display === '1h 24m' && plain[1].display === '40m', 'durations read 1h 24m, 40m')
  const running = { trackerUri: 'at://t', startedAt: new Date(NOW.getTime() - 42 * 60000).toISOString(), category: 'Fiction' }
  const live = T.weekByCategory(entries, NOW, { running, trackerUri: 'at://t', nowMs: NOW.getTime() })
  ok(live.find((g) => g.label === 'Fiction').seconds === (40 + 42) * 60, 'the running 42 minutes count in Fiction')
  const other = T.weekByCategory(entries, NOW, { running, trackerUri: 'at://other', nowMs: NOW.getTime() })
  ok(other.find((g) => g.label === 'Fiction').seconds === 40 * 60, "another tracker's clock doesn't count here")
  const lastWeekClock = { ...running, startedAt: at(9, 9, 0).toISOString() }
  ok(T.weekByCategory([], NOW, { running: lastWeekClock, trackerUri: 'at://t', nowMs: NOW.getTime() }).length === 0, 'a clock started before this week belongs to that week')
})

group("time: today's sessions as rows", () => {
  const rows = T.todaySessions([session('b', at(0, 17, 30), 37, 'Fiction', 'Bus'), session('a', at(0, 12, 35), 29, 'Non-fiction'), session('z', at(1, 9, 0), 5)], NOW)
  ok(rows.length === 2, 'only today')
  ok(rows[0].title === '12:35 to 13:04' && rows[0].value === '29m', 'in start order, "12:35 to 13:04", 29m')
  ok(rows[1].subtitle === 'Fiction · Bus', 'category and note')
  ok(rows[0].label === 'the 12:35 session', 'a menu is named by its start')
  ok(rows.every((r) => NO_DASH(r.title) && NO_DASH(r.subtitle || '')), 'no em dashes')
})

group('time: the running clock, the stop words, the category to start in', () => {
  const trackers = [{ uri: 'at://r', value: { name: 'Reading', categories: ['Fiction', 'Non-fiction'] } }]
  const running = { trackerUri: 'at://r', startedAt: new Date(NOW.getTime() - 66 * 60000).toISOString(), category: 'Fiction' }
  const c = T.clockModel(running, trackers, { trackerUri: 'at://r', nowMs: NOW.getTime() })
  ok(c.name === 'Reading' && c.seconds === 66 * 60 && c.mine && c.known && c.since === '19:14', 'name, elapsed, mine, since 19:14')
  ok(T.clockModel(null, trackers) === null, 'no clock, no model')
  ok(T.clockModel({ ...running, trackerUri: 'at://gone' }, trackers).known === false, 'a clock on a tracker not loaded is not known')
  ok(T.stopWords(66 * 60 + 5, 'Reading') === 'Logged 1h 06m of Reading', '"Logged 1h 06m of Reading"')
  ok(T.stopWords(42 * 60) === 'Logged 42m', 'without a name')
  ok(same(T.categoryChoices(['Fiction'], 'Old').map((o) => o.value), ['Old', 'Fiction', '']), 'a removed category the session carries comes first; none last')
  ok(T.startCategory(['A', 'B'], { last: 'B' }) === 'B', "the last session's category")
  ok(T.startCategory(['A', 'B'], { last: 'Gone' }) === 'A', 'else the first')
  ok(T.startCategory(['A', 'B'], { picked: '' }) === '', 'no category, when picked')
  ok(T.startCategory(['A', 'B'], { picked: 'B', last: 'A' }) === 'B', 'a pick wins')
  ok(T.startCategory([], {}) === '', 'no categories, none')
})

group('time: a double stop as a choice', () => {
  const c = T.conflictChoice({
    trackerUri: 'at://r',
    startedAt: at(0, 19, 5).toISOString(),
    sessions: [
      { rkey: 'x', endedAt: at(0, 19, 40).toISOString(), seconds: 35 * 60 },
      { rkey: 'y', endedAt: at(0, 19, 52).toISOString(), seconds: 47 * 60 },
    ],
  })
  ok(c.startText === '19:05' && c.options.length === 2, 'two stops of the 19:05 session')
  ok(c.options[0].title === 'Stopped at 19:40' && c.options[1].description === '47m', '"Stopped at 19:40", 47m')
  ok(same(c.dropFor('y'), ['x']), 'keeping one deletes the other')
  ok(NO_DASH(c.text) && /two devices/.test(c.text), 'plain words')
})

group('time: the category editor rules', () => {
  const issues = T.categoryIssues(['Fiction', '', 'fiction', 'x'.repeat(41)])
  ok(issues[0] === '' && /remove it/.test(issues[1]) && /already/.test(issues[2]) && /40 characters/.test(issues[3]), 'blank, repeat (any case), too long')
  ok(same(T.renameCategory(['A', 'B'], 1, 'C'), ['A', 'C']), 'rename in place')
  const r = T.removeCategory(['A', 'B', 'C'], 1)
  ok(same(r.list, ['A', 'C']) && r.removed === 'B' && r.index === 1, 'remove keeps what to put back')
  ok(same(T.restoreCategory(r.list, r.removed, r.index), ['A', 'B', 'C']), 'Undo puts it back where it was')
  ok(same(T.restoreCategory(['A', 'b', 'C'], 'B', 1), ['A', 'b', 'C']), 'not when one of that name is there')
  ok(same(T.moveCategory(['A', 'B', 'C'], 0, 1), ['B', 'A', 'C']) && same(T.moveCategory(['A', 'B'], 0, -1), ['A', 'B']), 'move, and not past an end')
  ok(T.canAddCategory(new Array(63).fill('x')) && !T.canAddCategory(new Array(64).fill('x')), 'at most 64')
})

/* ================================================================= projects */

const RUN = { substrate: 'number', uri: 'at://me/to.atpota.tracker.number/run', value: { name: 'Run', unit: 'km', scale: 1, inputMethod: 'value', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } } } }
const MOOD = { substrate: 'number', uri: 'at://me/to.atpota.tracker.number/mood', value: { name: 'Mood', inputMethod: 'rating' } }
const OLD = { substrate: 'number', uri: 'at://me/to.atpota.tracker.number/old', value: { name: 'Old', archivedAt: 'x', goal: { type: 'streak', cadence: { frequency: 'daily' } } } }
const SPACE_T = { substrate: 'number', uri: 'at://me/space/to.atpota.tracker.personal/self/me/to.atpota.tracker.number/p', space: 'at://me/space/to.atpota.tracker.personal/self', value: { name: 'Pulse', goal: { type: 'streak', cadence: { frequency: 'daily' } } } }
const PROJECT = {
  substrate: 'project',
  uri: 'at://me/to.atpota.tracker.project/k',
  value: {
    name: 'Kitchen',
    startDate: new Date(2026, 6, 11).toISOString(),
    targetDate: new Date(2026, 10, 28).toISOString(),
    milestones: [
      { id: 'b', title: 'Electrics', order: 1, done: false, dueDate: new Date(2026, 9, 27).toISOString() },
      { id: 'a', title: 'Demo', order: 0, done: true, doneAt: new Date(2026, 6, 13).toISOString() },
      { id: 'c', title: 'Run it', order: 2, trackerUri: RUN.uri },
      { id: 'd', title: 'Gone', order: 3, trackerUri: 'at://me/to.atpota.tracker.number/gone' },
    ],
  },
}

group('projects: the trackers a step can link to', () => {
  const c = P.linkCandidates([RUN, MOOD, OLD, SPACE_T, PROJECT], { projectUri: PROJECT.uri })
  ok(same(c.map((x) => x.name), ['Run']), 'a goal, not archived, not a project, same repo')
  ok(c[0].goal === '20 km a week', 'its goal in words')
  ok(same(P.linkCandidates([RUN, SPACE_T], { space: SPACE_T.space }).map((x) => x.name), ['Pulse', 'Run']), 'a project in a space may link a public tracker or one in its space')
  ok(P.canLinkFrom(null, RUN.uri) && !P.canLinkFrom(null, SPACE_T.uri), 'a public project never names a space record')
  ok(P.linkedTitle(c[0]) === 'Run 20 km a week', 'a blank linked step takes its goal as its name')
})

group('projects: the steps in order with their state', () => {
  const ctx = { trackers: [RUN], entriesByTracker: { [RUN.uri]: [] } }
  const m = P.stepsModel(PROJECT, ctx)
  ok(same(m.rows.map((r) => r.id), ['a', 'b', 'c', 'd']), 'by order')
  ok(same(m.rows.map((r) => r.state), ['done', 'todo', 'linked', 'broken']), 'done, to do, linked, broken')
  // Dates follow the locale ("13 Jul" in en-GB, "Jul 13" in en-US).
  ok(/^Done (13 Jul|Jul 13)$/.test(m.rows[0].note) && /^Due (27 Oct|Oct 27)$/.test(m.rows[1].note), 'done and due dates')
  ok(/^Linked to Run/.test(m.rows[2].note) && /gone/.test(m.rows[3].note), 'a linked note; a broken link says why')
  ok(m.done === 1 && m.total === 4 && P.stepsMeta(m) === '1 of 4', '"1 of 4"')
  ok(/^(28 Nov|Nov 28) · 6 weeks left$/.test(P.finishByWords(PROJECT, NOW).value), 'finish by 28 Nov, 6 weeks left')
  ok(P.finishByWords({ value: {} }, NOW).value === 'Not set', 'or not set')
  ok(/^Behind the pace for (28 Nov|Nov 28)\.$/.test(P.paceLine(PROJECT, ctx, NOW)), 'behind the pace (a quarter done, most of the time gone)')
  ok(P.paceLine({ value: { ...PROJECT.value, startDate: undefined } }, ctx, NOW) === '', 'no start, no pace')
})

group('projects: the draft edits (settings, New tracker)', () => {
  let steps = [{ id: 'a', title: 'A', done: true, doneAt: 'x' }, { id: 'b', title: 'B', done: false }]
  steps = P.addStep(steps, { id: 'c', title: '' })
  ok(steps.length === 3 && steps[2].done === false && P.untitled(steps[2]), 'a blank step to name')
  steps = P.renameStep(steps, 'c', 'C')
  ok(steps[2].title === 'C', 'renamed')
  const r = P.removeStep(steps, 'b')
  ok(same(r.steps.map((x) => x.id), ['a', 'c']) && r.index === 1, 'removed, with its place')
  ok(same(P.restoreStep(r.steps, r.removed, r.index).map((x) => x.id), ['a', 'b', 'c']), 'Undo puts it back')
  ok(P.restoreStep(steps, steps[0], 0) === steps, 'not twice')
  ok(same(P.moveStep(steps, 'a', 1).map((x) => x.id), ['b', 'a', 'c']), 'moved down')
  const linked = P.linkStep(steps, 'a', RUN.uri)
  ok(linked[0].trackerUri === RUN.uri && !('done' in linked[0]) && !('doneAt' in linked[0]), 'a linked step carries no done')
  const unlinked = P.linkStep(linked, 'a', '')
  ok(unlinked[0].trackerUri === null && unlinked[0].done === false, 'unlinked: a step you tick, not done (null tells Save to unlink)')
  ok(P.addStep(new Array(100).fill({ id: 'x' }), { id: 'y' }).length === 100, 'at most 100')
})

group('projects: a settings Save writes a changed link (trackerForm.mergeMilestones)', () => {
  const stored = [
    { id: 'a', title: 'A', done: true, doneAt: 'x', order: 0, weight: 2, dueDate: 'd' },
    { id: 'b', title: 'B', trackerUri: RUN.uri, order: 1 },
  ]
  const out = F.mergeMilestones(stored, [
    { id: 'a', title: 'A', trackerUri: MOOD.uri },
    { id: 'b', title: 'B', trackerUri: null },
  ])
  ok(out[0].trackerUri === MOOD.uri && !('done' in out[0]) && out[0].weight === 2 && out[0].dueDate === 'd', 'linked: done dropped, the rest kept')
  ok(!('trackerUri' in out[1]) && out[1].done === false, 'unlinked: not done')
  const kept = F.mergeMilestones(stored, [{ id: 'a', title: 'A2', trackerUri: undefined }, { id: 'b', title: 'B', trackerUri: RUN.uri }])
  ok(kept[0].done === true && kept[0].title === 'A2' && kept[1].trackerUri === RUN.uri, 'an unchanged link is kept, done kept')
  const created = buildFields({ substrate: 'project', name: 'K', config: { milestones: P.linkStep([{ id: 'x', title: '' }], 'x', RUN.uri) } }, { now: NOW })
  ok(created.milestones[0].trackerUri === RUN.uri && created.milestones[0].title === 'Milestone', 'New tracker writes a linked step (titled by the editor before then)')
})

/* ==================================================================== games */

const NIGHT = {
  substrate: 'game',
  uri: 'at://me/to.atpota.tracker.game/n',
  value: { name: 'Game night', format: 'versus', roundFields: [{ key: 'points', label: 'Points', type: 'number', scale: 0 }], scoring: { key: 'points', aggregation: 'sum', direction: 'high' }, resultMode: 'derived' },
}
const GOLF = {
  substrate: 'game',
  uri: 'at://me/to.atpota.tracker.game/g',
  value: {
    name: 'Golf',
    format: 'solo',
    roundFields: [
      { key: 'hole', label: 'Hole', type: 'number', scale: 0 },
      { key: 'strokes', label: 'Strokes', type: 'number', scale: 1 },
      { key: 'note', label: 'Note', type: 'text' },
      { key: 'water', label: 'In the water', type: 'toggle' },
    ],
    scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' },
  },
}
const DARTS = { substrate: 'game', uri: 'at://me/to.atpota.tracker.game/d', value: { name: 'Darts', format: 'versus', entryMode: 'cricket', resultMode: 'derived' } }
const match = (rkey, rounds, extra = {}) => ({ rkey, value: { rounds, startedAt: '2026-10-18T19:40:00.000Z', createdAt: '2026-10-18T19:40:00.000Z', ...extra } })

group('games: the round form, typed words in, the lexicon round out', () => {
  const f = G.roundFieldsOf(NIGHT)
  const d = G.blankRound(f)
  ok(same(d, { mine: { points: '' }, opp: { points: '' } }), 'a blank form per side')
  ok(G.roundFromDraft(f, d) === null, 'nothing typed, no round')
  ok(same(G.roundFromDraft(f, { mine: { points: '44' }, opp: { points: '38' } }), { fields: [{ key: 'points', value: 44 }], oppFields: [{ key: 'points', value: 38 }] }), 'both sides')
  ok(same(G.roundFromDraft(f, { mine: { points: '44' }, opp: { points: '' } }), { fields: [{ key: 'points', value: 44 }] }), 'an empty side is left out')
  ok(same(G.roundFromDraft(f, { mine: { points: '44' }, opp: { points: '38' } }, { versus: false }), { fields: [{ key: 'points', value: 44 }] }), 'solo has one side')
  ok(same(G.roundErrors(f, { mine: { points: 'abc' }, opp: { points: '3' } }), { mine: ['points'], opp: [] }), 'a word where a number goes is caught')
  const g = G.roundFieldsOf(GOLF)
  const golf = G.roundFromDraft(g, { mine: { hole: '3', strokes: '4,5', note: ' Windy ', water: true } }, { versus: false })
  ok(same(golf.fields, [{ key: 'hole', value: 3 }, { key: 'strokes', value: 45 }, { key: 'note', text: 'Windy' }, { key: 'water', value: 1 }]), 'scaled at the field precision ("4,5" is 4.5), text trimmed, a ticked toggle is 1')
  ok(same(G.roundToDraft(g, golf).mine, { hole: '3', strokes: '4.5', note: 'Windy', water: true }), 'and back into the form')
  ok(G.sideWords(g, golf.fields) === 'Hole 3 · Strokes 4.5 · Windy · In the water'.replace('Windy', 'Note Windy'), 'a side in words')
  ok(G.parseNumber('7.5') === 7.5 && G.parseNumber('') === null && G.parseNumber('1e3') === null, 'numbers parse plainly')
})

group('games: a match reads, totals and rounds', () => {
  const m = match('m', [
    { index: 0, fields: [{ key: 'points', value: 44 }], oppFields: [{ key: 'points', value: 38 }] },
    { index: 1, fields: [{ key: 'points', value: 29 }], oppFields: [{ key: 'points', value: 35 }] },
  ], { opponent: 'Sam' })
  const t = G.matchTotals(NIGHT, m)
  ok(t.mine === 73 && t.opp === 73 && t.line === '73 to 73', '"73 to 73"')
  ok(same(G.roundRows(NIGHT, m).map((r) => [r.n, r.mine, r.opp]), [[1, '44', '38'], [2, '29', '35']]), 'rounds as table rows')
  ok(G.matchHead(NIGHT, m) === 'vs Sam' && G.oppName(m) === 'Sam' && G.oppName(match('x', [])) === 'Them', 'who it is against')
  ok(G.matchHead(GOLF, match('g', [])) === 'Solo', 'solo')
  ok(G.totalUnit(NIGHT) === 'points' && G.totalUnit(DARTS) === 'points', 'counted in points')
})

group('games: the record and head to head', () => {
  const won = (rkey, opp, a, b) => match(rkey, [{ index: 0, fields: [{ key: 'points', value: a }], oppFields: [{ key: 'points', value: b }] }], { opponent: opp, endedAt: 'x', result: a > b ? 'win' : a < b ? 'loss' : 'draw' })
  const entries = [won('1', 'Sam', 131, 108), won('2', 'Ada', 66, 85), won('3', 'Sam', 70, 70), match('live', [], { opponent: 'Sam' })]
  const rows = G.recordRows(NIGHT, entries)
  ok(same(rows.map((r) => r.label), ['Played', 'Won, lost, drew', 'Won', 'Best']), 'played, won lost drew, won, best')
  ok(rows[0].value === '3', 'the match in play is not played yet')
  ok(rows[1].value === '1–1–1' && rows[2].value === '50%' && rows[3].value === '131 points', '1–1–1, 50% of decided, best 131 points')
  ok(G.recordRows(NIGHT, [match('live', [])]).length === 0, 'nothing finished, no record')
  const h = G.headToHeadRows(NIGHT, entries)
  ok(h[0].label === 'vs Sam' && h[0].value === '1–0–1' && h[0].games === 2, 'head to head, most played first')
  ok(same(G.recentOpponents(entries.map((e, i) => ({ ...e, value: { ...e.value, startedAt: `2026-10-1${i}T10:00:00Z` } }))), ['Sam', 'Ada']), 'opponents, most recent first, each once')
})

group('games: cricket', () => {
  const m = match('c', [
    { index: 0, fields: [{ key: 'n20', value: 3 }, { key: 'n19', value: 1 }] },
    { index: 1, fields: [], oppFields: [{ key: 'n20', value: 2 }] },
    { index: 2, fields: [{ key: 'n20', value: 1 }] },
  ])
  const grid = G.cricketGrid(m, { n19: 2 }, 'mine')
  const r20 = grid.rows.find((r) => r.key === 'n20')
  const r19 = grid.rows.find((r) => r.key === 'n19')
  ok(grid.rows.length === 7 && grid.rows[6].label === 'Bull', '20 down to 15, then the bull')
  ok(r20.mine.closed && r20.mine.words === 'Closed' && r20.opp.words === '2 marks', 'closed, and 2 marks')
  ok(r19.pending === 2 && r19.mine.words === '1 mark', 'the turn in progress shows on its number')
  ok(grid.mine.points === 20 && grid.mine.closed === 1, 'a fourth mark on an open 20 scores 20')
  ok(r20.scores === true, 'still scoring on 20 while they are open on it')
  ok(G.pendingWords({ n20: 2, bull: 1 }) === '20 ×2 and Bull ×1', '"20 ×2 and Bull ×1"')
  ok(G.cricketTurnWords([{ key: 'n17', value: 2 }]) === '17 ×2', 'a turn in words')
  ok(G.marksWords(0) === 'No marks' && G.marksWords(5) === 'Closed', 'marks in words')
})

group('games: putting a deleted round back', () => {
  const a = { index: 0, fields: [{ key: 'p', value: 1 }] }
  const b = { index: 1, fields: [{ key: 'p', value: 2 }] }
  const c = { index: 1, fields: [{ key: 'p', value: 3 }] }
  ok(same(G.restoreRoundOps([a, c], b, 1), [{ op: 'edit', index: 1, round: { fields: b.fields } }, { op: 'add', round: { fields: c.fields } }]), 'edit in place from its index, then append')
  ok(same(G.restoreRoundOps([a], b, 1), [{ op: 'add', round: { fields: b.fields } }]), 'the last round: an append')
  ok(G.restoreRoundOps([a], null, 0).length === 0, 'nothing to restore')
})

group('games: what settings can change once matches exist', () => {
  ok(G.gameLocks(NIGHT, 0).format === false && G.gameLocks(NIGHT, 3).format === true, 'the format is fixed by the first match')
  ok(G.gameLocks(DARTS, 2).cricket && !G.gameLocks(NIGHT, 2).cricket, 'so is a cricket scorecard')
  ok(G.gameLocks(NIGHT, 1).words === 'Fixed once you play: 1 match is scored this way.', 'and says why')
  ok(same(G.resultModes('solo').map((m) => m.value), ['manual', 'none']), 'solo: no result from the scores')
  ok(G.draftResultMode({ format: 'solo', resultMode: 'derived' }) === 'manual' && G.draftResultMode({ format: 'versus' }) === 'derived', 'a mode that fits the format')
  ok(same(G.scoreFieldOptions(GOLF.value.roundFields).map((o) => o.value), ['hole', 'strokes']), 'a score adds up from a number column')
  const gd = F.draftFromTracker(NIGHT)
  const edit = { ...gd, config: { ...gd.config, format: 'solo', resultMode: 'manual', scoring: { key: 'points', aggregation: 'sum', direction: 'low' } } }
  const locked = F.settingsPatch(gd, edit, NIGHT, F.locksFor(NIGHT, 2))
  ok(!('format' in locked) && locked.resultMode === 'manual' && locked.scoring.direction === 'low', 'with matches: the format held, who decides and who wins saved')
  ok(F.settingsPatch(gd, edit, NIGHT, F.locksFor(NIGHT, 0)).format === 'solo', 'with none: the format too')
})

group('copy: plain words, no em dashes', () => {
  const words = [
    T.stopWords(60, 'Reading'),
    T.categoryIssues(['', 'a', 'a']).join(' '),
    G.gameLocks(NIGHT, 2).words,
    P.paceLine(PROJECT, { trackers: [RUN], entriesByTracker: {} }, NOW),
    ...G.resultModes('versus').map((m) => m.label),
    ...G.RESULTS.map((r) => r.label),
  ]
  ok(words.every(NO_DASH), 'no em dash anywhere')
  ok(words.every((w) => !/\b(substrate|scorecard|milestone|inputMethod)\b/i.test(w)), 'no implementation words')
})

console.log(`\n${checks - failures} of ${checks} checks passed`)
if (failures) process.exit(1)
