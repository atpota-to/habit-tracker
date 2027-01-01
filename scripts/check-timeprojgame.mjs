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
import * as GM from '../src/utils/game.js'
import { buildFields, serializeMilestones } from '../src/utils/trackerDraft.js'
import { stepsInOrder, goalPartsHold, linkedNote, projectProgress, projectSteps, resolveMilestones } from '../src/utils/project.js'
import { completionEvents, completionSnapshot, rebaseOnLoad } from '../src/utils/completions.js'
import { trackerCsv } from '../src/utils/exportData.js'
import { readFileSync } from 'node:fs'
import * as U from '../src/utils/units.js'
import { findSessionConflicts } from '../src/utils/analytics.js'
import { setTimeFormatViewer } from '../src/utils/timeOfDay.js'

// The times below are written as the artboards write them (20:30); how each reads
// by default, 8:30 PM, is check-time-format's (D-64).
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

const RUN = { substrate: 'number', uri: 'at://me/app.ethogram.number/run', value: { name: 'Run', unit: 'km', scale: 1, inputMethod: 'value', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } } } }
const MOOD = { substrate: 'number', uri: 'at://me/app.ethogram.number/mood', value: { name: 'Mood', inputMethod: 'rating' } }
const OLD = { substrate: 'number', uri: 'at://me/app.ethogram.number/old', value: { name: 'Old', archivedAt: 'x', goal: { type: 'streak', cadence: { frequency: 'daily' } } } }
const SPACE_T = { substrate: 'number', uri: 'at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/p', space: 'at:space/did:plc:me/app.ethogram.personal/self', value: { name: 'Pulse', goal: { type: 'streak', cadence: { frequency: 'daily' } } } }
const PROJECT = {
  substrate: 'project',
  uri: 'at://me/app.ethogram.project/k',
  value: {
    name: 'Kitchen',
    startDate: new Date(2026, 6, 11).toISOString(),
    targetDate: new Date(2026, 10, 28).toISOString(),
    milestones: [
      { id: 'b', title: 'Electrics', order: 1, done: false, dueDate: new Date(2026, 9, 27).toISOString() },
      { id: 'a', title: 'Demo', order: 0, done: true, doneAt: new Date(2026, 6, 13).toISOString() },
      { id: 'c', title: 'Run it', order: 2, trackerUri: RUN.uri },
      { id: 'd', title: 'Gone', order: 3, trackerUri: 'at://me/app.ethogram.number/gone' },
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
  ok(P.paceLine({ value: { ...PROJECT.value, targetDate: 'soon' } }, ctx, NOW) === '' && P.paceLine({ value: { ...PROJECT.value, startDate: 'soon' } }, ctx, NOW) === '', 'a date that names no day, no pace')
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
  uri: 'at://me/app.ethogram.game/n',
  value: { name: 'Game night', format: 'versus', roundFields: [{ key: 'points', label: 'Points', type: 'number', scale: 0 }], scoring: { key: 'points', aggregation: 'sum', direction: 'high' }, resultMode: 'derived' },
}
const GOLF = {
  substrate: 'game',
  uri: 'at://me/app.ethogram.game/g',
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
const DARTS = { substrate: 'game', uri: 'at://me/app.ethogram.game/d', value: { name: 'Darts', format: 'versus', entryMode: 'cricket', resultMode: 'derived' } }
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
  const wide = [{ key: 'points', label: 'Points', type: 'number', scale: 0 }]
  ok(same(['1,500', '12,000', '7,5'].map((points) => G.roundFromDraft(wide, { mine: { points } }, { versus: false, locale: 'en-US' }).fields[0].value), [1500, 12000, 8]), '"1,500" points is 1500 in English')
  ok(same(['1,500', '1.500'].map((points) => G.roundFromDraft(wide, { mine: { points } }, { versus: false, locale: 'de-DE' }).fields[0].value), [2, 1500]), 'and "1.500" in German')
  ok(same(G.roundErrors(wide, { mine: { points: '1,500,000' }, opp: { points: '1e3' } }, { locale: 'en-US' }), { mine: [], opp: ['points'] }), 'grouped is a number, 1e3 isn’t')
  ok(G.parseNumber('7.5') === 7.5 && G.parseNumber('') === null && G.parseNumber('1e3') === null, 'numbers parse plainly')
})

group('a past match’s scores are one round', () => {
  const rounds = (match, scale = 1) => G.pastRounds({ scoring: { key: 'pts' }, roundFields: [{ key: 'pts', type: 'number', scale }] }, match)
  ok(same(rounds({ mine: '7.5', theirs: '6' }), [{ fields: [{ key: 'pts', value: 75 }], oppFields: [{ key: 'pts', value: 60 }] }]), 'yours and theirs, at the column’s scale')
  ok(same(rounds({ mine: '7,5', theirs: '6,25' }, 2), [{ fields: [{ key: 'pts', value: 750 }], oppFields: [{ key: 'pts', value: 625 }] }]), '"7,5" is 7.5, never 0')
  ok(same(G.pastRounds({ scoring: { key: 'pts' }, roundFields: [{ key: 'pts', type: 'number', scale: 0 }] }, { mine: '1,500', theirs: '12,000' }, { locale: 'en-US' }), [{ fields: [{ key: 'pts', value: 1500 }], oppFields: [{ key: 'pts', value: 12000 }] }]), '"1,500" is 1500 to a reader in English')
  ok(same(rounds({ mine: '21', theirs: ' ' }, 0), [{ fields: [{ key: 'pts', value: 21 }] }]), 'theirs left out')
  ok(same([rounds({ mine: '', theirs: '3' }), G.pastRounds({ roundFields: [] }, { mine: '3', theirs: '' })], [[], []]), 'none without yours, or without a score')
  const bad = (match, locale = 'en-US') => G.pastErrors({ scoring: { key: 'pts' }, roundFields: [{ key: 'pts', type: 'number', scale: 1 }] }, match, { locale })
  ok(same([bad({ mine: '1.234,5', theirs: '6' }), bad({ mine: '21', theirs: 'six' }), bad({ mine: '1e400', theirs: '1e30' })], [{ mine: G.NOT_A_SCORE, theirs: '' }, { mine: '', theirs: G.NOT_A_SCORE }, { mine: G.NOT_A_SCORE, theirs: G.NOT_A_SCORE }]), 'a score that doesn’t read, or no record can hold, is named: never 0')
  ok(same([bad({ mine: '1,234.5', theirs: ' ' }), bad({ mine: '1.234,5', theirs: '-3' }, 'de-DE'), bad({}), G.pastErrors({ roundFields: [] }, { mine: 'x' })], Array(4).fill({ mine: '', theirs: '' })), 'one that reads isn’t, nor is one left out')
  ok(same([bad({ mine: ' ', theirs: '6' }), bad({ theirs: '6' }), bad({ mine: '', theirs: 'six' }), G.pastErrors({ roundFields: [] }, { theirs: '6' })], [{ mine: G.YOUR_SCORE_TOO, theirs: '' }, { mine: G.YOUR_SCORE_TOO, theirs: '' }, { mine: G.YOUR_SCORE_TOO, theirs: G.NOT_A_SCORE }, { mine: '', theirs: '' }]), 'their score alone waits for yours: it was saved without a word, and lost')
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
  ok(G.followStored('win', 'win', 'loss') === 'loss', 'a corrected round changes the winner: the sheet follows')
  ok(G.followStored('draw', 'win', 'loss') === 'draw', 'a result you picked stays')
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

/* ============================================================ review fixes */

group('time: a double stop follows the sessions as they are now (review blocker)', () => {
  const start = at(0, 19, 5)
  const s40 = { rkey: 'x', value: { date: key(start), value: 35 * 60, startedAt: start.toISOString(), endedAt: at(0, 19, 40).toISOString() } }
  const s52 = { rkey: 'y', value: { date: key(start), value: 47 * 60, startedAt: start.toISOString(), endedAt: at(0, 19, 52).toISOString() } }
  const stored = [{ trackerUri: 'at://r', startedAt: start.toISOString(), sessions: [] }]
  ok(T.liveConflicts(stored, 'at://r', [s40, s52]).length === 1 && T.liveConflicts(stored, 'at://r', [s40, s52])[0].sessions.length === 2, 'both stops still there: one double stop of two')
  ok(T.liveConflicts(stored, 'at://r', [s52]).length === 0, 'one deleted from Today: nothing left to choose, no card')
  ok(T.liveConflicts([], 'at://r', [s40, s52]).length === 0, 'only the stops the store flagged')
  ok(T.liveConflicts(stored, 'at://other', [s40, s52]).length === 0, 'only this tracker')
})

group('time: a double stop is two time sessions, never two workout rows or matches (P8.6)', () => {
  const start = at(0, 19, 5)
  const s40 = { rkey: 'x', value: { date: key(start), value: 35 * 60, startedAt: start.toISOString(), endedAt: at(0, 19, 40).toISOString() } }
  const s52 = { rkey: 'y', value: { date: key(start), value: 47 * 60, startedAt: start.toISOString(), endedAt: at(0, 19, 52).toISOString() } }
  const timed = (e) => ({ ...e, value: { ...e.value, trackerKind: 'time' } })
  const both = findSessionConflicts({ 'at://r': [s40, s52] })
  ok(both.length === 1 && both[0].sessions.length === 2 && same(both[0].sessions.map((x) => x.rkey), ['x', 'y']), 'two time sessions sharing a start, no trackerKind: one double stop of two')
  const kinded = findSessionConflicts({ 'at://r': [timed(s40), timed(s52)] })
  ok(kinded.length === 1 && kinded[0].sessions.length === 2, "…with trackerKind 'time': still one")
  // Two imported workout rows of one run (a GPX and a FIT): form rows, their fields.
  const row = (rkey) => ({ rkey, value: { date: key(start), trackerKind: 'dataset', startedAt: start.toISOString(), endedAt: at(0, 19, 57).toISOString(), fields: [{ key: 'distance', value: 10200000 }], auto: true } })
  ok(same(findSessionConflicts({ 'at://w': [row('a'), row('b')] }), []), 'two dataset rows sharing a start and an end: no conflict')
  const bare = (rkey) => ({ rkey, value: { date: key(start), startedAt: start.toISOString(), endedAt: at(0, 19, 57).toISOString(), fields: [] } })
  ok(same(findSessionConflicts({ 'at://w': [bare('a'), bare('b')] }), []), '…a row with fields and no trackerKind: none either')
  const match = (rkey) => ({ rkey, value: { date: key(start), trackerKind: 'game', startedAt: start.toISOString(), endedAt: at(0, 20, 5).toISOString(), rounds: [] } })
  ok(same(findSessionConflicts({ 'at://g': [match('m'), match('n')] }), []), 'two game matches sharing a start: none')
})

group("time: the foot's categories fit one row, or a select (review)", () => {
  ok(T.segmentsFit(358, [56, 85, 90]), 'Fiction, Non-fiction, No category fit a 390px phone')
  ok(!T.segmentsFit(358, [56, 85, 125, 90]), 'a fourth with a long name does not')
  ok(!T.segmentsFit(800, [40, 40, 40, 40, 40]), 'never more than four')
  ok(!T.segmentsFit(0, [40]) && !T.segmentsFit(358, []), 'nothing measured, nothing to fit')
})

group('projects: a linked step reads its state; titles keep both lexicon limits (review)', () => {
  const run = { uri: 'u1', value: { name: 'Run' } }
  const med = { uri: 'u2', value: { name: 'Meditate' } }
  ok(P.linkedLine({ linked: true, trackerUri: 'u1', goalStatus: { label: '14.1 / 20 km' } }, [run]) === 'Linked to Run · 14.1 of 20 km', '"14.1 of 20 km", not a slash')
  ok(P.linkedLine({ linked: true, done: true, trackerUri: 'u2', goalStatus: { label: '13 day streak' } }, [med]) === 'Done · linked to Meditate · 13-day streak', 'done says so in words; "13-day streak"')
  ok(/gone/.test(P.linkedLine({ linked: true, broken: true, trackerUri: 'u9' }, [run])), 'a broken link still says why')
  const cjk = '漢'.repeat(200)
  const t = P.clampStepTitle(cjk)
  ok(new TextEncoder().encode(t).length <= 400 && t.length === 133, '200 CJK characters cut to 400 bytes (133), on a character')
  ok(P.clampStepTitle('  Paint  ') === 'Paint' && P.clampStepTitle('a'.repeat(250)).length === 200, 'trimmed; 200 graphemes at most')
  ok(new TextEncoder().encode(P.renameStep([{ id: 'a', title: '' }], 'a', cjk)[0].title).length <= 400, 'a draft rename too')
  ok(new TextEncoder().encode(serializeMilestones([{ id: 'a', title: cjk }])[0].title).length <= 400, 'and New tracker\'s steps')
  ok(new TextEncoder().encode(F.mergeMilestones([], [{ id: 'n', title: cjk }])[0].title).length <= 400, "and a settings Save's")
})

group('games: copy, the match in play, cricket turns (review)', () => {
  ok(GM.endButton('derived', null, 'draw').label === 'End as a draw' && GM.endButton('manual', 'win', null).label === 'End as a win', '"End as a draw", "End as a win"')
  ok(GM.matchReading(NIGHT, match('live', [{ index: 0, fields: [{ key: 'points', value: 44 }], oppFields: [{ key: 'points', value: 38 }] }]), { liveRkey: 'live' }) === 'In play · 44–38', 'the match in play is tagged')
  ok(GM.matchWho(DARTS, { value: { opponent: 'Jonas', rounds: [{}, {}, {}] } }) === 'vs Jonas · 3 turns', 'cricket counts turns')
  ok(GM.matchWho(NIGHT, { value: { opponent: 'Sam', rounds: [{}] } }) === 'vs Sam · 1 round', 'a points game, rounds')
  ok(G.resultModes('versus').every((m) => m.label.length <= 10), 'who decides fits a third of a phone row')
})

group('games: settings keep the scored column once matches exist (review)', () => {
  const two = { ...NIGHT, value: { ...NIGHT.value, roundFields: [...NIGHT.value.roundFields, { key: 'bonus', label: 'Bonus', type: 'number', scale: 0 }] } }
  const gd = F.draftFromTracker(two)
  const edit = { ...gd, config: { ...gd.config, scoring: { key: 'bonus', aggregation: 'sum', direction: 'low' } } }
  const locked = F.settingsPatch(gd, edit, two, F.locksFor(two, 3))
  ok(locked.scoring?.key === 'points' && locked.scoring?.direction === 'low', 'with matches: the scored column held, who wins saved')
  ok(F.settingsPatch(gd, edit, two, F.locksFor(two, 0)).scoring?.key === 'bonus', 'with none: the column can change')
  const dropped = { ...gd, config: { ...gd.config, roundFields: gd.config.roundFields.filter((r) => r.key !== 'bonus') } }
  ok(same(F.removedParts(two, dropped).columns, ['Bonus']), 'removing a score column is said before Save')
  ok(same(F.removedParts(two, gd).columns, []), 'nothing removed, nothing said')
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

/* ------------------------------------------- steps: one order, page and store */

// The store's three moves, lifted out of state/trackerStore.js and run over
// stand-ins for its private helpers, so the check runs the real code.
function storeMoves() {
  const src = readFileSync(new URL('../src/state/trackerStore.js', import.meta.url), 'utf8')
  const grab = (name) => {
    const at = src.indexOf(`export function ${name}(`)
    if (at < 0) throw new Error(`no ${name} in the store`)
    let i = src.indexOf('{', src.indexOf(')', at))
    let depth = 0
    for (; i < src.length; i++) {
      if (src[i] === '{') depth++
      else if (src[i] === '}' && --depth === 0) break
    }
    return src.slice(at, i + 1).replace(/^export /, '')
  }
  const body = ['moveMilestone', 'moveMilestoneTo', 'reorderMilestones'].map(grab).join('\n')
  const written = []
  // eslint-disable-next-line no-new-func
  const make = new Function('currentTracker', 'putProject', 'stepsInOrder', `${body}\nreturn { moveMilestone, moveMilestoneTo, reorderMilestones }`)
  const fns = make(
    () => null,
    (t, ms) => {
      written.push(ms)
      return Promise.resolve()
    },
    stepsInOrder,
  )
  return { ...fns, written }
}

group('projects: the store moves the steps the page draws (one order)', () => {
  const step = (id, order) => ({ id, title: id, ...(order === undefined ? {} : { order }) })
  // Written out of order by another client: the array says A, B, C; `order` says B, C, A.
  const project = { uri: 'at://did:plc:x/app.ethogram.project/p', substrate: 'project', value: { name: 'P', milestones: [step('A', 2), step('B', 0), step('C', 1)] } }
  const drawn = P.stepsModel(project, { trackers: [], entriesByTracker: {} }).rows.map((m) => m.id).join('')
  ok(drawn === 'BCA', `the page draws by order: ${drawn}`)
  ok(stepsInOrder(project.value.milestones).map((m) => m.id).join('') === drawn, 'stepsInOrder is the page order')
  const S = storeMoves()
  S.moveMilestone(project, 'C', -1)
  ok(stepsInOrder(S.written.at(-1)).map((m) => m.id).join('') === 'CBA', `Move up moves the step drawn above it: ${stepsInOrder(S.written.at(-1)).map((m) => m.id).join('')}`)
  ok(same(S.written.at(-1).map((m) => m.order), [0, 1, 2]), 'and rewrites order to the new places')
  S.moveMilestoneTo(project, 'A', 0)
  ok(S.written.at(-1).map((m) => m.id).join('') === 'ABC', `a drop at the top lands there: ${S.written.at(-1).map((m) => m.id).join('')}`)
  const before = S.written.length
  S.moveMilestone(project, 'B', -1)
  ok(S.written.length === before, 'the first step drawn can go no higher')
  S.reorderMilestones(project, ['A'])
  ok(S.written.at(-1).map((m) => m.id).join('') === 'ABC', `a short list keeps the rest in the page's order: ${S.written.at(-1).map((m) => m.id).join('')}`)
  // A step with no order keeps its place in the array; ties keep the array's order.
  ok(stepsInOrder([step('x'), step('y', 0), step('z')]).map((m) => m.id).join('') === 'xyz', 'no order: its array place (x at 0 ties y at 0, the array first)')
  ok(stepsInOrder([step('x', 5), step('y'), step('z', null)]).map((m) => m.id).join('') === 'yzx', 'a null order is no order')
  ok(stepsInOrder([step('x', 1), step('y', 1), step('z', 0)]).map((m) => m.id).join('') === 'zxy', 'ties by the array')
})

group('projects: the CSV reads a linked step as the page does', () => {
  const linkedTo = { uri: 'at://did:plc:x/app.ethogram.number/run', substrate: 'number', value: { name: 'Run', inputMethod: 'value', scale: 0, goal: { type: 'reach', targetValue: 5, aggregation: 'sum', period: 'week', scope: 'current' } } }
  const project = {
    uri: 'at://did:plc:x/app.ethogram.project/p',
    substrate: 'project',
    value: { name: 'P', milestones: [{ id: 'b', title: 'Second', order: 1, done: true }, { id: 'a', title: 'Run 5 a week', order: 0, trackerUri: linkedTo.uri }] },
  }
  const entries = { [linkedTo.uri]: [{ value: { date: '2026-10-18', value: 6 } }] }
  const lines = trackerCsv(project, [], { trackers: [linkedTo], entriesByTracker: entries, now: NOW }).split('\n')
  ok(lines[1] === `Run 5 a week,true,${linkedTo.uri}`, `the linked step is done, derived from its goal: ${lines[1]}`)
  ok(lines[2] === 'Second,true,', `in the page's order: ${lines[2]}`)
  const bare = trackerCsv(project, []).split('\n')
  ok(bare[1].startsWith('Run 5 a week,,'), 'without the trackers, a linked step stores no done (as before)')
})

group('projects: a step linked to a measured Run reads in the reader’s units (P8.1)', () => {
  // Distance stored in metres at scale 3 (D-24); the goal label converts, the line reads it as before.
  const run = {
    substrate: 'number',
    uri: 'at://did:plc:me/app.ethogram.number/mrun',
    value: { ...RUN.value, unit: 'm', scale: 3, dimension: 'distance', goal: { ...RUN.value.goal, targetValue: 20000000 } },
  }
  const project = { substrate: 'project', uri: 'at://did:plc:me/app.ethogram.project/m', value: { name: 'Base', milestones: [{ id: 'r', title: 'Run it', order: 0, trackerUri: run.uri }] } }
  const entries = { [run.uri]: [{ value: { date: '2026-10-15', value: 8000000 } }, { value: { date: '2026-10-17', value: 6100000 } }] }
  const lineIn = (system, did) => {
    U.setUnitsViewer({ system, did })
    try {
      return P.stepsModel(project, { trackers: [run], entriesByTracker: entries, now: NOW }).rows[0].note
    } finally {
      U.setUnitsViewer({ system: null, did: null })
    }
  }
  ok(lineIn('metric', 'did:plc:me') === 'Linked to Run · 14.10 of 20 km', `metric: ${lineIn('metric', 'did:plc:me')}`)
  ok(lineIn('imperial', 'did:plc:me') === 'Linked to Run · 8.76 of 12.43 mi', `imperial: ${lineIn('imperial', 'did:plc:me')}`)
  const ftLine = P.stepsModel(PROJECT, { trackers: [RUN], entriesByTracker: { [RUN.uri]: [{ value: { date: '2026-10-15', value: 80 } }, { value: { date: '2026-10-17', value: 61 } }] }, now: NOW }).rows[2].note
  ok(ftLine === 'Linked to Run · 14.1 of 20 km', `a free-text Run reads as before: ${ftLine}`)
})

// ---- private fields (D-26, P8.3): a goal over a private column waits for the parts

{
  const ME = 'did:plc:me'
  const RIDE = `at://${ME}/app.ethogram.dataset/ride`
  const RUN_URI = `at://${ME}/app.ethogram.number/run`
  const now = new Date('2026-10-08T12:00:00')
  const ride = { uri: RIDE, substrate: 'dataset', value: { name: 'Ride', fields: [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }], goal: { type: 'reach', basis: 'field', key: 'hr', aggregation: 'mean', direction: 'decrease', targetValue: 140 } } }
  const rideKm = { ...ride, value: { ...ride.value, goal: { type: 'reach', basis: 'field', key: 'km', aggregation: 'sum', targetValue: 5 } } }
  const run = { uri: RUN_URI, substrate: 'number', value: { name: 'Run', inputMethod: 'value', goal: { type: 'reach', aggregation: 'sum', targetValue: 1 } } }
  const e = (rkey, fields, d) => ({ rkey, value: { tracker: RIDE, trackerKind: 'dataset', date: d, fields, createdAt: `${d}T08:00:00.000Z` } })
  const rows = [e('r1', [{ key: 'km', value: 10 }], '2026-10-05'), e('r3', [{ key: 'km', value: 8 }, { key: 'hr', value: 120 }], '2026-10-07')]
  const joined = [{ ...rows[0], value: { ...rows[0].value, fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }] }, part: { rkey: 'r1', value: { fields: [{ key: 'hr', value: 150 }] }, entryFields: [{ key: 'km', value: 10 }] } }, rows[1]]
  const project = (uri) => ({ uri: 'at://did:plc:me/app.ethogram.project/p', substrate: 'project', value: { milestones: [{ id: 'm', title: 'x', trackerUri: uri }] } })
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
  const READ = { read: true, reachable: true }
  const OFF = { read: false, reachable: false }

  group('private fields: whether a goal waits for its private parts (goalPartsHold)', () => {
    ok(goalPartsHold(ride, rows) === 'loading', 'no partsState and no joined row: loading (a caller that doesn’t say waits)')
    ok(goalPartsHold(ride, rows, OFF) === 'unavailable', 'can’t be read here: unavailable')
    ok(goalPartsHold(ride, rows, READ) === null, 'read whole this session: no hold')
    ok(goalPartsHold(ride, joined) === null, 'a row carries its part (the snapshot’s joined rows): no hold')
    ok(goalPartsHold(ride, []) === null && goalPartsHold(ride, undefined) === null, 'nothing logged, or not loaded (the goal engine says indeterminate): no hold')
    ok(goalPartsHold(rideKm, rows) === null, 'a goal over a public column: no hold')
    ok(goalPartsHold(run, [{ value: { value: 1 } }]) === null, 'a number tracker: no hold')
  })

  group('private fields: a linked step whose goal reads a private column (resolveMilestones `held`)', () => {
    let [m] = resolveMilestones(project(RIDE), [ride], { [RIDE]: rows }, now)
    ok(same([m.done, m.indeterminate, m.broken, m.held], [false, true, false, 'loading']), `held: indeterminate, never done (${JSON.stringify([m.done, m.indeterminate, m.broken, m.held])})`)
    ok(linkedNote(m, [ride]) === 'Linked, still loading', 'its note while loading')
    ;[m] = resolveMilestones(project(RIDE), [ride], { [RIDE]: rows }, now, { partsState: OFF })
    ok(m.held === 'unavailable' && linkedNote(m, [ride]) === 'Linked to Ride, kept in your private space, which isn’t available here', `its note where the parts can’t be read (${linkedNote(m, [ride])})`)
    ;[m] = resolveMilestones(project(RIDE), [ride], { [RIDE]: rows }, now, { partsState: READ })
    ok(same([m.done, m.indeterminate, 'held' in m], [true, false, false]), 'read whole: the rows decide (r3’s 120 is the only Heart rate, under 140)')
    ;[m] = resolveMilestones(project(RUN_URI), [run], { [RUN_URI]: [{ rkey: 'a', value: { value: 1, date: '2026-10-07' } }] }, now)
    ok(same(Object.keys(m), ['id', 'title', 'trackerUri', 'done', 'linked', 'goalStatus', 'broken', 'indeterminate']), 'a step with no private goal keeps its exact keys (no held)')
    ok(projectProgress(project(RIDE), [ride], { [RIDE]: rows }).indeterminate === true, 'projectProgress: a held step is indeterminate')
    ok(projectProgress(project(RIDE), [ride], { [RIDE]: rows }, { partsState: READ }).indeterminate === false, 'projectProgress: partsState passes through')
    ok(projectSteps(project(RIDE), { trackers: [ride], entriesByTracker: { [RIDE]: rows } }).done === 0, 'projectSteps: held is not done')
    ok(projectSteps(project(RIDE), { trackers: [ride], entriesByTracker: { [RIDE]: rows }, partsState: READ }).done === 1, 'projectSteps: ctx.partsState passes through')
    const model = P.stepsModel(project(RIDE), { trackers: [ride], entriesByTracker: { [RIDE]: rows }, now, partsState: OFF })
    ok(model.rows[0].note === 'Linked to Ride, kept in your private space, which isn’t available here' && model.done === 0, `stepsModel: ctx.partsState reaches the step’s line (${model.rows[0].note})`)
    ok(P.stepsModel(project(RIDE), { trackers: [ride], entriesByTracker: { [RIDE]: rows }, now, partsState: READ }).done === 1, 'stepsModel: read whole, done')
  })

  group('private fields: a held goal is neither complete nor incomplete (completionSnapshot)', () => {
    const met = [{ ...rows[1] }] // 120 under 140: met once read
    const a = completionSnapshot([ride], { [RIDE]: met })
    ok(!a.met.has(RIDE), 'held with nothing before it: left out')
    const b = completionSnapshot([ride], { [RIDE]: met }, { partsState: READ, prev: a })
    ok(b.met.get(RIDE) === true && completionEvents(a, b, [ride]).length === 0, 'the parts read: met, and never celebrated as just made')
    const c = completionSnapshot([ride], { [RIDE]: met }, { prev: b })
    ok(c.met.get(RIDE) === true, 'held again: keeps what the snapshot before said')
    const pa = completionSnapshot([ride, project(RIDE)], { [RIDE]: met })
    ok(!pa.met.has(project(RIDE).uri), 'a project with a held step: left out')
    const pb = completionSnapshot([ride, project(RIDE)], { [RIDE]: met }, { partsState: READ, prev: pa })
    ok(pb.met.get(project(RIDE).uri) === true && completionEvents(pa, pb, [ride, project(RIDE)]).length === 0, 'its parts read: complete, no celebration')
    const plain = completionSnapshot([rideKm], { [RIDE]: rows })
    ok(plain.met.get(RIDE) === true, 'a goal over a public column reads as before')
  })

  group('what a load brings in is never a completion (rebaseOnLoad)', () => {
    // The app paints from its snapshot, then the load brings what another
    // device logged: news to this one, nothing just done here.
    const cold = completionSnapshot([rideKm], { [RIDE]: [] })
    const loaded = completionSnapshot([rideKm], { [RIDE]: rows }, { prev: cold })
    ok(cold.met.get(RIDE) === false && loaded.met.get(RIDE) === true && completionEvents(cold, loaded, [rideKm]).length === 1, 'without it, a goal the load found met would be celebrated at launch')
    const base = rebaseOnLoad(cold, cold, loaded)
    ok(base.met.get(RIDE) === true && completionEvents(base, loaded, [rideKm]).length === 0, 'the load’s own changes become the baseline: nothing is said')
    ok(rebaseOnLoad(null, null, loaded) === loaded && rebaseOnLoad(cold, null, loaded) === loaded, 'with nothing before it, the load is the baseline whole')
    // A goal made while a screen held the celebration (a check-in), then a
    // load that changes nothing about it: still said when the hold ends.
    const held = rebaseOnLoad(cold, loaded, loaded)
    ok(held.met.get(RIDE) === false && completionEvents(held, loaded, [rideKm]).length === 1, 'what was done here before the load, and the load didn’t move, is still a completion')
    // A load that takes a goal back (a row deleted on another device).
    const back = rebaseOnLoad(loaded, loaded, cold)
    ok(back.met.get(RIDE) === false && completionEvents(back, cold, [rideKm]).length === 0, 'a load that un-meets a goal moves the baseline too')
    ok(loaded.met.get(RIDE) === true && cold.met.get(RIDE) === false, 'and it changes neither snapshot it was given')
  })
}

// ---- checkpoints (D-30): a toast when one is first reached (completions.js)

{
  const { checkpointKey, completionTitle } = await import('../src/utils/completions.js')
  const { dayStamp } = await import('../src/utils/dates.js')
  // Thursday 17 December 2026, noon in London; a goal's dates as day stamps.
  const NOW_P = new Date('2026-12-17T12:00:00Z')
  const URI = 'at://did:plc:me/app.ethogram.number/books'
  const goal = {
    type: 'reach',
    aggregation: 'sum',
    direction: 'increase',
    targetValue: 24,
    deadline: dayStamp('2026-12-31'),
    startDate: dayStamp('2026-01-01'),
    checkpoints: [{ value: 10, date: dayStamp('2026-06-30') }, { value: 15, name: 'Halfway' }, { value: 20, name: 'Almost there' }],
  }
  const books = (g = goal, over = {}) => ({ uri: URI, substrate: 'number', value: { name: 'Books', inputMethod: 'value', unit: 'books', scale: 0, createdAt: '2025-06-01T10:00:00Z', goal: g, ...over } })
  const day = (date, value) => ({ uri: `at://did:plc:me/app.ethogram.entry/${date}`, value: { date, value } })
  const snap = (t, entries, prev = null, extra = {}) => completionSnapshot([t], { [URI]: entries }, { now: NOW_P, prev, ...extra })
  const states = (s) => [...(s.checkpoints.get(URI) || new Map())].map(([k, c]) => [k, c.reached, c.name])
  const FEB = [day('2026-02-01', 8)] // 8 by 1 Feb: none reached

  group('checkpoints: where each stands, by its figure and day (completionSnapshot, checkpointKey)', () => {
    const a = snap(books(), FEB)
    ok(a.met.get(URI) === false, 'the goal not met')
    ok(same(states(a), [['10|2026-06-30', false, ''], ['15|', false, 'Halfway'], ['20|', false, 'Almost there']]), `each checkpoint, not reached: ${JSON.stringify(states(a))}`)
    const b = snap(books(), [...FEB, day('2026-12-16', 3)], a)
    ok(same(states(b).map((x) => x[1]), [true, false, false]), 'the first reached at 11 (late, but reached)')
    ok(checkpointKey({ value: 12, date: '2026-06-30' }) === '12|2026-06-30' && checkpointKey({ value: '12' }) === '12|' && checkpointKey({ value: 12.5, date: null }) === '12.5|', 'a key is its figure and its day')
    ok(snap(books({ ...goal, checkpoints: undefined }), FEB).checkpoints.size === 0, 'a goal with no checkpoint: none')
    ok(snap(books({ type: 'reach', aggregation: 'sum', targetValue: 24, checkpoints: [{ value: 10 }] }), FEB).checkpoints.size === 1, 'checkpoints alone make a plan')
    ok(snap(books({ type: 'reach', aggregation: 'sum', targetValue: 24, period: 'week', scope: 'current', checkpoints: [{ value: 10 }] }), FEB).checkpoints.size === 0, 'a goal that doesn’t build: none')
    ok(snap(books(goal, { archivedAt: '2026-12-01T00:00:00Z' }), FEB).checkpoints.size === 0, 'an archived tracker: none')
  })

  group('checkpoints: one first reached is a completion of its own (completionEvents)', () => {
    const a = snap(books(), FEB)
    const one = snap(books(), [...FEB, day('2026-12-16', 3)], a)
    ok(same(completionEvents(a, one, [books()]), [{ kind: 'checkpoint', uri: URI, key: '10|2026-06-30', name: '' }]), `the first reached: one event (${JSON.stringify(completionEvents(a, one, [books()]))})`)
    ok(completionEvents(one, snap(books(), [...FEB, day('2026-12-16', 3)], one), [books()]).length === 0, 'the same again: nothing new')
    const two = snap(books(), [...FEB, day('2026-12-16', 13)], a)
    ok(same(completionEvents(a, two, [books()]), [{ kind: 'checkpoint', uri: URI, key: '20|', name: 'Almost there' }]), 'a log passing three: the furthest only')
    const met = snap(books(), [...FEB, day('2026-12-16', 20)], a)
    ok(same(completionEvents(a, met, [books()]), [{ kind: 'goal', uri: URI }]), 'one that meets the goal: the goal alone')
    ok(completionEvents(null, one, [books()]).length === 0, 'the first snapshot: nothing is new')
    // An edit adding a checkpoint already passed says nothing.
    const edited = books({ ...goal, checkpoints: [...goal.checkpoints, { value: 5 }] })
    const e = snap(edited, FEB, a)
    ok(same(states(e)[0], ['5|', true, '']) && completionEvents(a, e, [edited]).length === 0, 'a checkpoint added below the figure: no toast')
    // A checkpoint's figure moved under the figure (an edit) says nothing either.
    const moved = books({ ...goal, checkpoints: [{ value: 6, date: dayStamp('2026-06-30') }, ...goal.checkpoints.slice(1)] })
    ok(completionEvents(a, snap(moved, FEB, a), [moved]).length === 0, 'a checkpoint moved below the figure: no toast (a new key)')
  })

  {
    const { goalSignature } = await import('../src/utils/completions.js')
    const { startAgainGoal } = await import('../src/utils/goalPace.js')
    group('an edit to the goal is never a completion: its shape is the new baseline (goalSignature)', () => {
      const all = [...FEB, day('2026-03-01', 20)] // 28 in all: met, every checkpoint reached
      const metAll = snap(books(), all)
      // Start again (17 Dec): counting from today, not met, no checkpoint reached.
      const again = books(startAgainGoal(books(), NOW_P))
      ok(again.value.goal.countFrom === 'start' && again.value.goal.startDate === dayStamp('2026-12-17'), 'Start again counts from today')
      const s1 = snap(again, all, metAll)
      ok(s1.met.get(URI) === false && completionEvents(metAll, s1, [again]).length === 0, 'Start again: not met now, and nothing said')
      // Its Undo: met again, every checkpoint reached again, still nothing said.
      const s2 = snap(books(), all, s1)
      ok(s2.met.get(URI) === true && completionEvents(s1, s2, [books()]).length === 0, 'Undo: met again, no Goal reached, no checkpoint')
      // A target lowered under the figure: met by the edit, so nothing.
      const before = snap(books(), FEB)
      const low = books({ ...goal, targetValue: 8, checkpoints: undefined })
      const s3 = snap(low, FEB, before)
      ok(s3.met.get(URI) === true && completionEvents(before, s3, [low]).length === 0, 'a target lowered to the figure: no celebration')
      // After the edit, a log that passes a checkpoint still says so.
      const s4 = snap(again, all, s1)
      const s5 = snap(again, [...all, day('2026-12-17', 16)], s4)
      const ev = completionEvents(s4, s5, [again])
      ok(ev.length === 1 && ev[0].kind === 'checkpoint' && ev[0].name === 'Halfway', `a log after the edit: said as before (${JSON.stringify(ev)})`)
      ok(goalSignature({ b: 1, a: [{ d: 2, c: 3 }] }) === goalSignature({ a: [{ c: 3, d: 2 }], b: 1 }), 'the same goal in another key order reads the same')
      ok(goalSignature(goal) !== goalSignature({ ...goal, targetValue: 25 }), 'another target does not')
    })
  }

  group('checkpoints: a goal over a private column keeps the snapshot before while its parts are held', () => {
    const RIDE = 'at://did:plc:me/app.ethogram.dataset/ride'
    const ride = {
      uri: RIDE,
      substrate: 'dataset',
      value: {
        name: 'Ride',
        createdAt: '2026-01-01T10:00:00Z',
        fields: [{ key: 'km', label: 'Distance', type: 'number', scale: 0, visibility: 'private' }],
        goal: { type: 'reach', basis: 'field', key: 'km', aggregation: 'sum', targetValue: 1000, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01'), checkpoints: [{ value: 500, name: 'Halfway' }] },
      },
    }
    const row = (rkey, date, km) => ({ rkey, value: { tracker: RIDE, trackerKind: 'dataset', date, fields: [{ key: 'km', value: km }] } })
    const READ = { read: true, reachable: true }
    const rides = [row('a', '2026-03-01', 300)]
    const at = (entries, prev, partsState) => completionSnapshot([ride], { [RIDE]: entries }, { now: NOW_P, prev, partsState })
    const held = at(rides, null)
    ok(!held.checkpoints.has(RIDE), 'held with nothing before it: left out')
    const read = at(rides, held, READ)
    ok(read.checkpoints.get(RIDE)?.get('500|')?.reached === false, 'read whole: not reached')
    const heldAgain = at([...rides, row('b', '2026-12-16', 300)], read)
    ok(heldAgain.checkpoints.get(RIDE) === read.checkpoints.get(RIDE), 'held again: the snapshot before, as it was')
    ok(completionEvents(read, heldAgain, [ride]).length === 0, 'so nothing is said while held')
    const after = at([...rides, row('b', '2026-12-16', 300)], heldAgain, READ)
    ok(same(completionEvents(heldAgain, after, [ride]), [{ kind: 'checkpoint', uri: RIDE, key: '500|', name: 'Halfway' }]), 'read again: Halfway, reached')
  })

  group('checkpoints: the toast’s words (completionTitle)', () => {
    ok(completionTitle({ kind: 'checkpoint', name: 'Halfway' }) === 'Halfway reached', 'a named checkpoint: its name')
    ok(completionTitle({ kind: 'checkpoint', name: '' }) === 'Checkpoint reached' && completionTitle({ kind: 'checkpoint' }) === 'Checkpoint reached', 'unnamed: Checkpoint reached')
    ok(completionTitle({ kind: 'goal' }) === 'Goal reached' && completionTitle({ kind: 'project' }) === 'Project complete' && completionTitle({ kind: 'streak', milestone: 7 }) === '7-day streak', 'the others as before')
    ok(completionTitle(null) === 'Goal reached', 'nothing: Goal reached')
    ok(NO_DASH(completionTitle({ kind: 'checkpoint', name: 'Halfway' })), 'no em dash')
  })
}

console.log(`\n${checks - failures} of ${checks} checks passed`)
if (failures) process.exit(1)
