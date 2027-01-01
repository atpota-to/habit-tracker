#!/usr/bin/env node
/**
 * check-checkin-flow — asserts utils/checkinFlow.js, the words and decisions
 * behind the check-in flow and its summary (plan P3.4 to P3.7; artboards D2,
 * D2b, D2c, D3, DD2).
 *
 * Most groups run against the preview fixture (scripts/preview/fixture.mjs,
 * Alex Rivera's week) at the artboards' own moment, so the figures they
 * check are the ones the artboards print: "This week: 14.1 of 20 km",
 * "5.9 km reaches 20", "Same as Thursday?", "5 × 5 · 80 kg", "Mood is off your
 * profile. The rest is public.", "24 days".
 *
 * It also covers the decisions the review fixes added: a count or anytime
 * check-in never starts an empty occurrence, a clock answer finds its
 * session, catch-up cards and sessions keep to their day, a workout changes
 * in place, and utils/checkinFlowMerge.js (the store's drain merges an
 * occurrence with the PDS copy, so a stale device can't erase another's);
 * and the second round's: a no followed by a log on the tracker's page reads
 * as logged, and only a clock started on a card's day is that card's.
 * And utils/rowLocks.js (P8.3, D-26): a private column locked where it can't
 * be written is skipped by the required check and the write, and a form with
 * no private column reads exactly as it did.
 * And workouts (P8.5, D-28): the card worded by its sport ("Did you run
 * today?", "No run today", "Each run is saved on its own"), its rows read
 * as their figure and counted in its nouns, its header's weekly distance,
 * and moving time typed and read as a clock through utils/dataset.js
 * ("52:10" ↔ 3130 seconds), with a plain form's duration column and
 * Strength's words as they were.
 *
 *   node scripts/check-checkin-flow.mjs     → exits 0, prints a line per group
 */

// A pinned zone, so every machine reads the same days (as check-checkin.mjs).
process.env.TZ = 'Europe/London'

import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { buildFixture } from './preview/fixture.mjs'
import * as U from '../src/utils/units.js'
import * as lg from '../src/utils/trackerPageLog.js'
import { progressFor, queueFor, streak } from '../src/utils/checkin.js'
import { mergeOccurrenceValues, sameOccurrence } from '../src/utils/checkinFlowMerge.js'
import { heldDraft, lockedKeys, lockedOnce, seedWith, unlockedDefs, withoutLocked } from '../src/utils/rowLocks.js'
import { PRIVATE_LOCK_WORDS, joinPart, privateInputLocks } from '../src/utils/fieldPrivacy.js'
import { MOVING_ERROR, bestPerField, blankDraft, draftInSystem, draftToFields, fieldDisplay, fieldFigure, fieldHead, fieldKeyLine, missingRequired, movingError, rowToDraft } from '../src/utils/dataset.js'
import * as W from '../src/utils/workout.js'
import { SPACE_COPY } from '../src/constants/spaces.js'
import {
  CARD_KINDS,
  amountPicks,
  amountSeed,
  amountStart,
  answerReading,
  cardEnter,
  cardKindFor,
  cardMeta,
  challengePeriodWords,
  dailyTarget,
  clockOnCard,
  clockSessionFor,
  countPicks,
  gameSessionOn,
  importedRowsOn,
  keysLine,
  rowChanges,
  sessionTimesFor,
  dayWord,
  footHintFor,
  hintFor,
  isLiftForm,
  laterWords,
  lastNoteBefore,
  lastSessionBefore,
  longDate,
  noLabelFor,
  noteTitle,
  numberWord,
  occurrenceEntries,
  privacySentence,
  questionFor,
  queueTitle,
  raceRank,
  raceTitle,
  ratingOptions,
  ratingWeekNote,
  resolveOccurrence,
  rowDetail,
  sameAsTitle,
  sameRows,
  sequenceFor,
  sessionRows,
  stepFor,
  streakWords,
  summaryLine,
  summaryOccurrence,
  takesNote,
  vocabularyOf,
  weekSeries,
} from '../src/utils/checkinFlow.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
function eq(actual, expected, what) {
  ok(same(actual, expected), `${what}: got ${JSON.stringify(actual)}, want ${JSON.stringify(expected)}`)
}
function group(name, fn) {
  console.log(name)
  fn()
}

const NOW = new Date(2026, 9, 18, 20, 20) // Sunday 18 October 2026, 20:20
const MON_AM = new Date(2026, 9, 19, 7, 30)
const TODAY = '2026-10-18'
const SUNDAY = TODAY

function load(variant, now = NOW) {
  const fx = buildFixture(undefined, now, { variant })
  const s = fx.snapshot
  const byName = (n) => s.trackers.find((t) => t.value.name === n)
  const checkin = (id) => s.checkins?.value?.checkins.find((c) => c.id === id) || null
  const laterFor = (id, date) => fx.device.later[`${id}|${date}`] || []
  const entries = (t) => s.entriesByTracker[t.uri] || []
  const ctx = (id) => ({
    device: fx.device.settings[id] || null,
    records: s.checkinRecords,
    trackers: s.trackers,
    entriesByTracker: s.entriesByTracker,
    laterFor,
    pausedUntil: s.checkins?.value?.pausedUntil,
    pauses: s.checkins?.value?.pauses,
  })
  return { fx, s, byName, checkin, laterFor, entries, ctx }
}

const A = load('artboard')
const run = A.byName('Run')
const water = A.byName('Water')
const stretch = A.byName('Stretch')
const mood = A.byName('Mood')
const strength = A.byName('Strength')
const garden = A.byName('Garden log')
const reading = A.byName('Reading')
const weight = A.byName('Weight')
const reno = A.byName('Kitchen reno')
const meditate = A.byName('Meditate')

group('card kinds', () => {
  eq(cardKindFor(water), 'count', 'a counter is a count card')
  eq(cardKindFor(stretch), 'yesno', 'a toggle is a yes/no card')
  eq(cardKindFor(mood), 'rating', 'a rating')
  eq(cardKindFor(run), 'amount', 'an amount')
  eq(cardKindFor(weight), 'amount', 'a measurement is an amount')
  eq(cardKindFor(strength), 'workout', 'a dataset is a workout card')
  eq(cardKindFor(garden), 'note', 'a note list')
  eq(cardKindFor(reading), 'time', 'a time tracker')
  eq(cardKindFor(reno), 'project', 'a project')
  const choice = { substrate: 'list', uri: 'at://x/y/z', value: { name: 'Lunch', inputMethod: 'choice', vocabulary: [' Soup ', 'Salad', 'Soup', ''] } }
  eq(cardKindFor(choice), 'choice', 'a choice list with words')
  eq(vocabularyOf(choice), ['Soup', 'Salad'], 'vocabulary trimmed, blanks and repeats out')
  eq(cardKindFor({ substrate: 'list', value: { inputMethod: 'choice' } }), 'note', 'a choice list without words falls back to a note')
  eq(cardKindFor({ substrate: 'game', value: {} }), 'game', 'a game')
  ok(CARD_KINDS.length === 10, 'ten kinds')
  eq(ratingOptions(mood).map((o) => o.label), ['Awful', 'Low', 'Okay', 'Good', 'Great'], 'the rating words, 1 to 5')
  eq(ratingOptions({ value: {} }).map((o) => o.value), [1, 2, 3, 4, 5], 'no rating config reads 1 to 5')
  eq(stepFor(run), 0.1, 'scale 1 steps by 0.1')
  eq(stepFor(water), 1, 'scale 0 steps by 1')
})

group('the question, the hint, the real no (D2, D2b, D2c, D-21)', () => {
  eq(questionFor(run), 'How far did you run?', 'the prompt wins')
  eq(questionFor(mood), 'How was today, overall?', 'Mood asks the artboard question')
  const plain = (substrate, value) => ({ substrate, value: { name: 'Sleep', ...value } })
  eq(questionFor(plain('number', { inputMethod: 'rating' })), 'How was sleep today?', 'a rating with no prompt')
  eq(questionFor(plain('number', { inputMethod: 'value', unit: 'hours' })), 'How many hours today?', 'an amount with a unit')
  eq(questionFor(plain('number', { inputMethod: 'toggle' })), 'Sleep today?', 'a yes/no with no prompt')
  eq(questionFor({ substrate: 'project', value: { name: 'Kitchen reno' } }), 'Any progress on kitchen reno?', 'a project')
  eq(noLabelFor(run), 'No run today', 'D2b')
  eq(noLabelFor(strength), 'No training today', 'D2c: a workout says training')
  eq(noLabelFor(garden), 'Nothing today', 'a note')
  eq(noLabelFor(mood), null, 'a rating has no real no (D2)')
  eq(noLabelFor(stretch), null, 'a yes/no carries its own no (D-21)')
  eq(noLabelFor(water), null, 'a count can log 0')
  eq(noLabelFor(reading), 'No reading today', 'a clock')
  ok(takesNote('rating') && takesNote('amount') && !takesNote('note') && !takesNote('project'), 'which cards offer Add a note')
  eq(hintFor('rating', { layout: 'phone' }), 'Tap an answer to log it and move on.', 'D2')
  eq(hintFor('rating', { layout: 'desktop' }), 'Pick one to log it and move on.', 'DD2')
  eq(hintFor('yesno', { layout: 'desktop' }), 'Pick one to log it.', 'desktop never says tap (yes/no)')
  eq(hintFor('choice', { layout: 'desktop' }), 'Pick one to log it.', 'desktop never says tap (choice)')
  eq(hintFor('yesno'), 'Tap to log it.', 'a phone taps')
  eq(questionFor(plain('number', { inputMethod: 'rating' }), 'rating', { day: 'yesterday' }), 'How was sleep yesterday?', 'a catch-up card asks about its day')
  eq(questionFor(plain('list', { inputMethod: 'note' }), 'note', { day: 'Thursday' }), 'Anything for sleep on Thursday?', 'a weekday reads "on Thursday"')
  eq(questionFor(garden, 'note', { day: 'yesterday' }), 'Anything from the garden yesterday?', 'a tracker’s own prompt follows the day too')
  eq(questionFor(run, 'amount', { day: 'yesterday' }), run.value.prompt, 'a prompt without "today" stays as written')
  eq(questionFor({ value: { prompt: 'Today, how did it go?' } }, 'note', { day: 'Thursday' }), 'On Thursday, how did it go?', 'capitals kept')
  eq(noLabelFor(run, 'amount', { day: 'yesterday' }), 'No run yesterday', 'a catch-up card’s real no says its day')
  eq(noLabelFor(garden, 'note', { day: 'Thursday' }), 'Nothing on Thursday', 'a weekday')
  eq(answerReading(run, 'amount', { status: 'skipped', date: '2026-10-17', today: TODAY }).value, 'No run yesterday', 'the summary of last night says it too')
  eq(questionFor(plain('number', { inputMethod: 'toggle' }), 'yesno', { day: 'today' }), 'Sleep today?', 'today stays today')
  eq(keysLine({ rating: 5 }), 'Keys: 1 to 5 answers, ← goes back, N adds a note, L saves it for later, Esc leaves. You can turn keys off in Settings.', 'DD2 keys line')
  eq(keysLine({ note: false }), 'Keys: ← goes back, L saves it for later, Esc leaves. You can turn keys off in Settings.', 'no N where the card takes no note')
  eq(keysLine({ reviewing: true }), 'Keys: ← goes back, N adds a note, L goes to the next, Esc leaves. You can turn keys off in Settings.', 'a card gone back to: L is Next')
  eq(hintFor('amount'), null, 'D2b has no hint')
  eq(hintFor('note', { dayLabel: 'Sunday' }), 'It’s logged for Sunday.', 'a catch-up says its day')
  eq(footHintFor('amount', run), 'Drag the number, or tap it to type', 'D2b under the card')
  eq(footHintFor('workout', strength, { rows: 2 }), 'Each lift is saved as its own row', 'D2c under the card')
  eq(footHintFor('workout', strength, { rows: 1 }), null, 'one row needs no line')
})

group('the card header (D2b, D2c)', () => {
  const m = (t) => cardMeta(t, cardKindFor(t), A.entries(t), TODAY)
  eq(m(run), 'This week: 14.1 of 20 km', 'D2b')
  eq(m(strength), '2 of 3 this week', 'D2c')
  eq(m(water), 'Goal 8 a day', 'a count with a daily target')
  eq(m(stretch), '5-day streak', 'a yes/no with a run of days')
  eq(m(garden), 'Last note Thursday', 'a note list')
  eq(m(weight), null, 'an open measurement says nothing')
  eq(m(reading), null, 'a clock prints its own total')
  eq(m(reno), '5 of 9 steps', 'a project')
})

group('quick picks and where an amount starts (D2b)', () => {
  eq(amountPicks(run, A.entries(run), TODAY), [
    { value: 5, label: '5 km' },
    { value: 5.9, label: '5.9 km', sub: 'reaches 20' },
    { value: 10, label: '10 km' },
  ], 'the presets and the pick that reaches 20')
  eq(amountPicks(weight, A.entries(weight), TODAY), [], 'no presets, no goal: no picks')
  eq(countPicks(water), [
    { value: 6, label: '6' },
    { value: 8, label: '8', sub: 'your goal' },
    { value: 10, label: '10' },
  ], 'a count: either side of its target, the goal said as such (not "8 reaches 8")')
  eq(amountStart(run, A.entries(run), TODAY), 5.9, 'D2b: an empty day opens on the pick that reaches the goal')
  eq(amountStart(weight, A.entries(weight), '2026-10-19'), 71.4, 'a weight starts at the last weigh-in')
  const fresh = { substrate: 'number', uri: 'at://x/n/new', value: { name: 'Swim', inputMethod: 'value', unit: 'km', scale: 1 } }
  eq(amountStart(fresh, [], TODAY), 0, 'no history and no goal: 0 (the card won’t log it)')
  const picked = { ...fresh, value: { ...fresh.value, presets: [{ id: 'b', label: '2 km', value: 20, op: 'set' }, { id: 'a', label: '1 km', value: 10, op: 'set' }] } }
  eq(amountStart(picked, [], TODAY), 1, 'picks and nothing logged yet: it opens on the first pick, never on 0 (spec §5)')
  eq(amountStart(picked, [{ value: { date: '2026-10-12', value: 15 } }], TODAY), 1.5, 'picks and a value before: the last value')
  const D = load('evening:done')
  eq(amountStart(D.byName('Run'), D.entries(D.byName('Run')), TODAY), 5.9, 'a changed answer starts at the answer')
  eq(amountPicks(D.byName('Run'), D.entries(D.byName('Run')), TODAY)[1], { value: 5.9, label: '5.9 km', sub: 'reaches 20' }, 'the reaching pick leaves today out')
})

group('the workout card (D2c)', () => {
  const es = A.entries(strength)
  const prev = lastSessionBefore(es, TODAY)
  ok(prev && prev.date === '2026-10-15', 'last session is Thursday')
  eq(sameAsTitle(prev.date, TODAY), 'Same as Thursday?', 'D2c title')
  eq(sameAsTitle('2026-10-17', TODAY), 'Same as yesterday?', 'yesterday')
  eq(sameAsTitle('2026-10-01', TODAY, 'en-GB'), 'Same as 1 October?', 'a date past a week')
  eq(sessionRows(strength, prev.rows).map(({ name, detail }) => ({ name, detail })), [
    { name: 'Squat', detail: '5 × 5 · 80 kg' },
    { name: 'Bench', detail: '5 × 5 · 55 kg' },
  ], 'the rows as D2c prints them')
  eq(rowDetail(strength.value.fields, prev.rows[0]), 'Squat · 5 × 5 · 80 kg', 'without skipKey the name leads')
  ok(sameRows(prev.rows, prev.rows.map((e) => ({ ...e, rkey: 'other' }))), 'same fields, same rows')
  ok(!sameRows(prev.rows, prev.rows.slice(0, 1)), 'fewer rows are not the same')
  ok(!sameRows([], []), 'nothing is never "the same"')
  const without = lastSessionBefore(es, TODAY, { exclude: prev.rows.map((e) => e.rkey) })
  ok(without && without.date < prev.date, 'excluding a session finds the one before')
})

group('context: this week and the last note (D2, DD2)', () => {
  const w = weekSeries(mood, A.entries(mood), TODAY)
  eq(w.labels, ['M', 'T', 'W', 'T', 'F', 'S', 'Today'], 'Monday to today')
  eq(w.values, [3, 4, 2, 3, 4, 4, null], 'the artboard week, today still to come')
  ok(w.todayEmpty && w.todayIndex === 6, 'today is the pending point')
  eq(ratingWeekNote(mood, w), 'Average 3.3. Yesterday: Good.', 'DD2')
  const note = lastNoteBefore(A.entries(mood), TODAY)
  eq(note, { text: 'Long day, good dinner with Sam.', date: '2026-10-17' }, 'Saturday’s note')
  eq(noteTitle(note.date, TODAY), 'Your note yesterday', 'DD2')
  eq(noteTitle('2026-10-15', TODAY), 'Your note on Thursday', 'a weekday')
  eq(noteTitle('2026-09-01', TODAY), 'Your last note', 'long ago')
  eq(weekSeries(reading, A.entries(reading), TODAY).values, [40, null, 55, 30, null, 80, 66], 'a clock’s week in minutes')
  const wed = weekSeries(mood, A.entries(mood), '2026-10-14')
  eq(wed.labels, ['M', 'T', 'Today'], 'midweek: the week so far')
})

group('days in words', () => {
  eq(dayWord(TODAY, TODAY), 'today', 'today')
  eq(dayWord('2026-10-17', TODAY), 'yesterday', 'yesterday')
  eq(dayWord('2026-10-15', TODAY), 'Thursday', 'this past week')
  eq(dayWord('2026-10-11', TODAY, 'en-GB'), '11 October', 'a week ago')
  eq(longDate(TODAY, 'en-GB'), 'Sunday 18 October', 'D3 date line (en-GB)')
  eq(queueTitle(TODAY, TODAY, NOW), 'Tonight', 'DD2')
  eq(queueTitle(TODAY, TODAY, new Date(2026, 9, 18, 7, 0)), 'This morning', 'a morning check-in')
  eq(queueTitle('2026-10-17', TODAY, MON_AM), 'Last night', 'a catch-up')
})

group('which occurrence opens (P3.4)', () => {
  const r1 = resolveOccurrence(A.checkin('evening'), NOW, A.ctx('evening'))
  eq(r1, { action: 'start', date: TODAY, n: 1 }, 'tonight’s evening, not started: start it')
  const r2 = resolveOccurrence(A.checkin('morning'), NOW, A.ctx('morning'))
  eq([r2.action, r2.rkey], ['summary', `morning-${TODAY}-1`], 'the morning, done at 07:12: its summary')
  const r3 = resolveOccurrence(A.checkin('mood-sample'), NOW, A.ctx('mood-sample'))
  eq(r3.action, 'none', 'a paused check-in has nothing to ask')
  const B = load('evening:2')
  eq(resolveOccurrence(B.checkin('evening'), NOW, B.ctx('evening')), { action: 'resume', rkey: `evening-${TODAY}-1`, date: TODAY, n: 1 }, 'under way: resume it')
  const D = load('evening:done')
  eq(resolveOccurrence(D.checkin('evening'), NOW, D.ctx('evening')).action, 'resume', 'finished with a card for later: carry on with it')
  const M = load('evening:done', new Date(2026, 9, 18, 21, 14))
  const ctxM = { ...M.ctx('evening') }
  eq(resolveOccurrence(M.checkin('evening'), MON_AM, ctxM), { action: 'resume', rkey: `evening-${SUNDAY}-1`, date: SUNDAY, n: 1 }, 'D1b: last night’s Later, before noon')
  eq(resolveOccurrence(M.checkin('evening'), new Date(2026, 9, 19, 12, 30), ctxM).action, 'start', 'after noon it’s gone: tonight starts early')
  eq(summaryOccurrence('evening', D.s.checkinRecords, TODAY)?.rkey, `evening-${TODAY}-1`, 'the summary finds tonight')
  eq(summaryOccurrence('evening', A.s.checkinRecords, TODAY)?.rkey, `evening-2026-10-17-1`, 'no tonight yet: last night (a catch-up)')
  eq(summaryOccurrence('nope', A.s.checkinRecords, TODAY), null, 'unknown check-in: nothing')

  // A count check-in whose trackers are all logged today (Weight at 07:05)
  // never starts one more occurrence per visit.
  const C = load('count')
  const wi = C.checkin('weigh-in')
  eq(resolveOccurrence(wi, NOW, C.ctx('weigh-in')), { action: 'none', next: null, logged: true }, 'count: nothing to ask, nothing started')
  const opened = {
    uri: 'at://did:example/app.ethogram.checkin/weigh-in-2026-10-18-1',
    rkey: `weigh-in-${TODAY}-1`,
    value: { checkin: 'weigh-in', date: TODAY, n: 1, answered: [C.byName('Weight').uri], skipped: [], startedAt: '2026-10-18T07:06:00.000Z', finishedAt: '2026-10-18T07:07:00.000Z', createdAt: '2026-10-18T07:06:00.000Z' },
  }
  const ctxC = { ...C.ctx('weigh-in'), records: [...C.s.checkinRecords, opened] }
  eq(resolveOccurrence(wi, NOW, ctxC).action, 'summary', 'count: today’s finished one is shown, not a third')
  const notLogged = { ...C.s.entriesByTracker, [C.byName('Weight').uri]: C.entries(C.byName('Weight')).filter((e) => e.value.date !== TODAY) }
  eq(resolveOccurrence(wi, NOW, { ...C.ctx('weigh-in'), entriesByTracker: notLogged }).action, 'start', 'count: with something to ask it starts')
  eq(resolveOccurrence(A.checkin('evening'), NOW, A.ctx('evening')).action, 'start', 'times check-ins are unchanged')
})

group('clock answers, games, catch-up times (D-19)', () => {
  const D = load('evening:done')
  const occ = D.s.checkinRecords.find((r) => r.rkey === `evening-${TODAY}-1`)
  const r = D.byName('Reading')
  const clockOcc = { ...occ, value: { ...occ.value, answered: [...occ.value.answered, r.uri] } }
  const at = (h, m) => new Date(2026, 9, 18, h, m).toISOString()
  const session = (rkey, start, mins) => ({ rkey, value: { tracker: r.uri, trackerKind: 'time', date: TODAY, value: mins * 60, startedAt: start, endedAt: start, createdAt: start } })
  const before = session('3before', at(20, 0), 30)
  const mine = session('3mine', at(20, 40), 25)
  const later = session('3later', at(22, 0), 10)
  eq(occurrenceEntries(clockOcc, r, [before, mine, later]).map((e) => e.rkey), ['3mine'], 'a clock answer: the first session after the occurrence began')
  eq(occurrenceEntries(clockOcc, r, [before]).length, 0, 'none after it: nothing (the clock was put away)')
  eq(occurrenceEntries(occ, r, [mine]).length, 0, 'not answered: never guessed')
  const linked = { ...clockOcc, value: { ...clockOcc.value, entries: [...(clockOcc.value.entries || []), `at://did:example/app.ethogram.entry/3later`] } }
  eq(occurrenceEntries(linked, r, [mine, later]).map((e) => e.rkey), ['3later'], 'once linked, the listed one')
  eq(answerReading(r, 'time', { status: 'answered', entries: [], running: false }).value, 'Clock stopped', 'a clock answer with no session')
  eq(answerReading(r, 'time', { status: 'answered', entries: [], running: true }).value, 'Clock running', 'still running')
  eq(gameSessionOn([{ rkey: 'a', value: { date: '2026-10-17' } }, { rkey: 'b', value: { date: TODAY } }, { rkey: 'c', value: { date: TODAY } }], TODAY)?.rkey, 'c', 'the newest game that day')
  eq(gameSessionOn([], TODAY), null, 'no game')
  // A workout imported from a file that day answers the card (P8.6, D-19).
  const imp = (rkey, value) => ({ rkey, value: { date: TODAY, trackerKind: 'dataset', fields: [{ key: 'distance', value: 5000000 }], ...value } })
  const rowsToday = [
    imp('3imp9', { auto: true, startedAt: `${TODAY}T18:00:00.000Z` }),
    imp('3hand', { startedAt: undefined }),
    imp('3imp1', { auto: true, startedAt: `${TODAY}T07:00:00.000Z` }),
    imp('3arch', { auto: true, backfill: true, startedAt: `${TODAY}T06:00:00.000Z` }),
    imp('3yday', { auto: true, date: '2026-10-17', startedAt: '2026-10-17T07:00:00.000Z' }),
  ]
  eq(importedRowsOn(rowsToday, TODAY).map((e) => e.rkey), ['3imp1', '3imp9'], 'the auto rows that day, oldest first: never a hand log, an archive (backfill) or another day')
  eq(importedRowsOn(rowsToday, TODAY, { exclude: ['3imp1'] }).map((e) => e.rkey), ['3imp9'], 'one another occurrence lists is left to it (one import answers one check-in)')
  eq(importedRowsOn(rowsToday, TODAY, { exclude: new Set(['3imp1', '3imp9']) }).length, 0, 'every one listed: none')
  eq(importedRowsOn(null, TODAY), [], 'no rows: none')
  ok(rowsToday[0].rkey === '3imp9', 'the rows given are never reordered')
  ok(clockSessionFor({ date: TODAY, startedAt: 'nope', entries: [] }, [mine]) === null, 'no start time: no guess')

  const now = new Date(2026, 9, 18, 21, 30)
  const t1 = sessionTimesFor(TODAY, 1800, { now })
  eq([t1.startedAt.getHours(), t1.startedAt.getMinutes(), t1.endedAt.getHours(), t1.endedAt.getMinutes()], [21, 0, 21, 30], 'today: ends now')
  const mon = new Date(2026, 9, 19, 7, 30)
  const t2 = sessionTimesFor(TODAY, 1800, { now: mon, startedAt: new Date(2026, 9, 18, 20, 31).toISOString() })
  eq([t2.startedAt.getDate(), t2.startedAt.getHours(), t2.startedAt.getMinutes()], [18, 20, 1], 'catch-up: ends when last night’s check-in began, on Sunday')
  const t3 = sessionTimesFor(TODAY, 1800, { now: mon, startedAt: mon.toISOString() })
  eq([t3.startedAt.getDate(), t3.startedAt.getHours(), t3.endedAt.getHours()], [18, 20, 21], 'catch-up started this morning: 21:00 on Sunday')
  const t4 = sessionTimesFor(TODAY, 23 * 3600, { now: mon })
  eq([t4.startedAt.getDate(), t4.startedAt.getHours()], [18, 0], 'never starts before its day')
  eq(sessionTimesFor(TODAY, 0, { now }), null, 'no time, no session')
})

group('changing a workout in place (data-map §2.3)', () => {
  const D = load('evening:done')
  const occ = D.s.checkinRecords.find((r) => r.rkey === `evening-${TODAY}-1`)
  const t = D.byName('Strength')
  const rows = occurrenceEntries(occ, t, D.entries(t))
  const same = rows.map((e) => e.value.fields)
  const c1 = rowChanges(rows, same)
  eq([c1.keep.length, c1.edit.length, c1.add.length, c1.remove.length], [2, 0, 0, 0], 'the same rows: nothing to write')
  const heavier = [same[0], same[1].map((f) => (f.key === 'weight' ? { ...f, value: 600 } : f))]
  const c2 = rowChanges(rows, heavier)
  eq([c2.keep.map((e) => e.rkey), c2.edit.map((x) => x.entry.rkey)], [[rows[0].rkey], [rows[1].rkey]], 'one lift changed: that row is edited, keeping its rkey')
  const c3 = rowChanges(rows, [same[0]])
  eq(c3.remove.map((e) => e.rkey), [rows[1].rkey], 'a row taken out is deleted, the first (with the note) kept')
  const c4 = rowChanges(rows, [...same, same[0]])
  eq(c4.add.length, 1, 'a row added is a new entry')
})

group('two devices, one occurrence (D-2, the drain’s merge)', () => {
  const T = (k) => `at://did:example/app.ethogram.number/${k}`
  const E = (k) => `at://did:example/app.ethogram.entry/${k}`
  // The desktop finished tonight; the phone opened it from a stale snapshot.
  const desktop = { checkin: 'evening', date: TODAY, n: 1, answered: [T('water'), T('run'), T('strength')], skipped: [T('mood')], entries: [E('s1'), E('s2')], startedAt: '2026-10-18T19:30:00.000Z', finishedAt: '2026-10-18T19:34:00.000Z', createdAt: '2026-10-18T19:30:00.000Z' }
  const phone = { checkin: 'evening', date: TODAY, n: 1, answered: [], skipped: [], startedAt: '2026-10-18T20:20:00.000Z', createdAt: '2026-10-18T20:20:00.000Z' }
  const m1 = mergeOccurrenceValues(phone, desktop, null)
  eq([m1.answered, m1.skipped, m1.entries], [desktop.answered, desktop.skipped, desktop.entries], 'nothing of the desktop’s is lost')
  eq([m1.startedAt, m1.finishedAt], [desktop.startedAt, desktop.finishedAt], 'the earliest start, the desktop’s finish (the streak day)')
  const phone2 = { ...phone, answered: [T('garden')], entries: [E('g1')] }
  const m2 = mergeOccurrenceValues(phone2, desktop, null)
  eq([m2.answered, m2.entries], [[T('garden'), ...desktop.answered], [E('g1'), ...desktop.entries]], 'and the phone’s own answer joins them')
  // The same device: an undo removes what its last write put there.
  const base = { ...desktop }
  const undone = { ...desktop, answered: [T('water'), T('run')], entries: [], updatedAt: 'x' }
  const m3 = mergeOccurrenceValues(undone, desktop, base)
  eq([m3.answered, m3.entries], [undone.answered, undefined], 'an undo since the base stays undone')
  ok(sameOccurrence(mergeOccurrenceValues(undone, base, base), undone), 'nobody else wrote: this device’s copy as it is')
  // The other side removed something since the base.
  const remote = { ...desktop, answered: [T('water'), T('run')], entries: [E('s1')] }
  const m4 = mergeOccurrenceValues({ ...desktop, answered: [...desktop.answered, T('garden')] }, remote, base)
  eq(m4.answered, [T('water'), T('run'), T('garden')], 'a removal on the other side is kept, an addition here too')
  eq(m4.entries, [E('s1')], 'entries merge the same way')
  // Both changed one tracker: this device's own choice wins.
  const m5 = mergeOccurrenceValues({ ...phone, skipped: [T('run')] }, { ...desktop }, null)
  ok(m5.skipped.includes(T('run')) && !m5.answered.includes(T('run')), 'answered there, a no here: the no (this device) wins')
  // A reopen here (undo after the last card) with the PDS unchanged.
  const reopened = { ...desktop }
  delete reopened.finishedAt
  eq(mergeOccurrenceValues(reopened, desktop, desktop).finishedAt, undefined, 'a reopen here stands while the PDS kept the old finish')
  eq(mergeOccurrenceValues(desktop, null, null), desktop, 'no PDS copy: written as it is')
  // Each list at the most its lexicon takes: 128 entries, 64 trackers.
  const many = (mk, n) => Array.from({ length: n }, (_, i) => mk(`e${i}`))
  const both = (key, mk, n, mine) => mergeOccurrenceValues({ ...phone, [key]: many(mk, n).slice(0, mine) }, { ...desktop, answered: [], skipped: [], entries: [], [key]: many(mk, n).slice(mine) }, null)[key]
  eq(both('entries', E, 80, 40), many(E, 80), '40 entries here and 40 there: all 80 kept')
  eq(both('entries', E, 140, 70), many(E, 128), 'past 128 entries, the first 128')
  eq(both('answered', T, 80, 40), many(T, 64), 'past 64 answered, the first 64')
  eq(both('skipped', T, 80, 40), many(T, 64), 'past 64 skipped, the first 64')
})

group('the sequence: progress, queue, summary order', () => {
  const ev = A.checkin('evening')
  const s1 = sequenceFor(ev, null, A.s.trackers, A.s.entriesByTracker, [], TODAY)
  eq(s1.map((x) => [x.tracker.value.name, x.status]), [
    ['Water', 'ask'],
    ['Stretch', 'ask'],
    ['Mood', 'ask'],
    ['Run', 'ask'],
    ['Strength', 'ask'],
    ['Garden log', 'ask'],
  ], 'not started: six to ask, in order (Water logged earlier still asks: a count)')
  const B = load('evening:3')
  const occ3 = B.s.checkinRecords.find((r) => r.rkey === `evening-${TODAY}-1`)
  const s3 = sequenceFor(B.checkin('evening'), occ3, B.s.trackers, B.s.entriesByTracker, [], TODAY)
  eq(s3.map((x) => x.status), ['answered', 'answered', 'answered', 'ask', 'ask', 'ask'], 'D2b: three done, Run next')
  const later = sequenceFor(B.checkin('evening'), occ3, B.s.trackers, B.s.entriesByTracker, [B.byName('Run').uri], TODAY)
  eq(later.slice(3).map((x) => [x.tracker.value.name, x.later]), [
    ['Strength', false],
    ['Garden log', false],
    ['Run', true],
  ], 'Later goes to the end')
  const ordered = sequenceFor(B.checkin('evening'), occ3, B.s.trackers, B.s.entriesByTracker, [B.byName('Run').uri], TODAY, { order: 'checkin' })
  eq(ordered.map((x) => x.tracker.value.name), ['Water', 'Stretch', 'Mood', 'Run', 'Strength', 'Garden log'], 'the summary keeps the check-in’s order')
  const skipped = { ...occ3, value: { ...occ3.value, skipped: [B.byName('Run').uri] } }
  eq(sequenceFor(B.checkin('evening'), skipped, B.s.trackers, B.s.entriesByTracker, [], TODAY)[3].status, 'skipped', 'a real no is done, not asked')
  const M = load('artboard')
  const morningOcc = M.s.checkinRecords.find((r) => r.rkey === `morning-${TODAY}-1`)
  eq(sequenceFor(M.checkin('morning'), morningOcc, M.s.trackers, M.s.entriesByTracker, [], TODAY).map((x) => x.status), ['answered', 'answered'], 'the morning: both answered')
})

group('answers in words (the undo strip, the queue, D3)', () => {
  const D = load('evening:done')
  const occ = D.s.checkinRecords.find((r) => r.rkey === `evening-${TODAY}-1`)
  const read = (name, status = 'answered') => {
    const t = D.byName(name)
    const es = D.entries(t)
    const mine = occurrenceEntries(occ, t, es)
    return answerReading(t, cardKindFor(t), {
      status,
      entries: mine,
      allEntries: es,
      previous: cardKindFor(t) === 'workout' ? lastSessionBefore(es, TODAY, { exclude: mine.map((e) => e.rkey) }) : null,
      date: TODAY,
      today: TODAY,
    })
  }
  eq(read('Water'), { strip: '8 of 8', value: '8 of 8', extra: 'goal reached' }, 'D3 Water')
  eq(read('Stretch'), { strip: 'done', value: 'Done', extra: null }, 'D3 Stretch, DD2 "Stretch: done"')
  eq(read('Mood'), { strip: 'Good', value: 'Good', extra: null }, 'D3 Mood, D2b "Mood: Good"')
  eq(read('Run'), { strip: '5.9 km', value: '5.9 km', extra: '20.0 of 20 this week' }, 'D3 Run, D2c "Run: 5.9 km"')
  eq(read('Strength'), { strip: 'same as Thursday', value: 'Same as Thursday', extra: null }, 'D3 Strength')
  eq(read('Run', 'skipped'), { strip: 'no run today', value: 'No run today', extra: null }, 'a real no')
  eq(read('Garden log', 'later').value, 'Later', 'put off')
  const t = D.byName('Strength')
  eq(occurrenceEntries(occ, t, D.entries(t)).length, 2, 'the occurrence lists both rows it wrote (D-19)')
  eq(occurrenceEntries(occ, D.byName('Run'), D.entries(D.byName('Run'))).map((e) => e.value.date), [TODAY], 'a number answer is the day’s entry')
  eq(occurrenceEntries(null, t, D.entries(t)), [], 'no occurrence, no entries')
})

group('a no, then a log on its page; a clock on another day', () => {
  const B = load('evening:3')
  const ev = B.checkin('evening')
  const occ3 = B.s.checkinRecords.find((r) => r.rkey === `evening-${TODAY}-1`)
  const runT = B.byName('Run')
  const gardenT = B.byName('Garden log')
  const waterT = B.byName('Water')
  const statusOf = (seq, t) => seq.find((x) => x.uri === t.uri)?.status
  const said = { ...occ3, value: { ...occ3.value, skipped: [runT.uri, gardenT.uri] } }
  const s0 = sequenceFor(ev, said, B.s.trackers, B.s.entriesByTracker, [], TODAY)
  eq([statusOf(s0, runT), statusOf(s0, gardenT)], ['skipped', 'skipped'], 'said no to: skipped')
  // Then a run logged on its page tonight, and a garden note added there.
  const at = new Date(2026, 9, 18, 21, 40).toISOString()
  const runToday = { rkey: 'outside-run', value: { tracker: runT.uri, trackerKind: 'number', date: TODAY, value: 52, createdAt: at } }
  const gardenToday = { rkey: 'outside-garden', value: { tracker: gardenT.uri, trackerKind: 'list', date: TODAY, value: 1, note: 'Watered.', createdAt: at } }
  const logged = { ...B.s.entriesByTracker, [runT.uri]: [...B.entries(runT), runToday], [gardenT.uri]: [...B.entries(gardenT), gardenToday] }
  const s1 = sequenceFor(ev, said, B.s.trackers, logged, [], TODAY)
  eq(statusOf(s1, runT), 'logged', 'a number said no to, then logged on its page: logged')
  eq(statusOf(sequenceFor(ev, said, B.s.trackers, logged, [], TODAY, { order: 'checkin' }), runT), 'logged', 'in the summary’s order too')
  eq(
    answerReading(runT, 'amount', { status: 'answered', entries: occurrenceEntries(said, runT, logged[runT.uri]), allEntries: logged[runT.uri], date: TODAY, today: TODAY }).value,
    '5.2 km',
    'so the summary reads the run, not "No run today"',
  )
  eq(statusOf(s1, gardenT), 'skipped', 'a list keeps its no (a note on its page is not this card’s answer)')
  const p = progressFor(ev, said, B.s.trackers, logged, [], TODAY)
  eq([p.skipped, p.logged, p.done], [1, 1, 5], 'the queue model agrees (utils/checkin.js)')
  ok(!queueFor(ev, said, B.s.trackers, logged, [], TODAY).some((q) => q.uri === runT.uri), 'and does not ask it again')
  const saidWater = { ...occ3, value: { ...occ3.value, answered: occ3.value.answered.filter((u) => u !== waterT.uri), skipped: [waterT.uri] } }
  eq(statusOf(sequenceFor(ev, saidWater, B.s.trackers, B.s.entriesByTracker, [], TODAY), waterT), 'logged', 'a counter said no to, then counted on its page: logged, not asked again')
  const noEntry = { ...B.s.entriesByTracker, [waterT.uri]: B.entries(waterT).filter((e) => e.value.date !== TODAY) }
  eq(statusOf(sequenceFor(ev, saidWater, B.s.trackers, noEntry, [], TODAY), waterT), 'skipped', 'with nothing logged the no stands')

  const R = B.byName('Reading')
  const clock = (d) => ({ trackerUri: R.uri, startedAt: d.toISOString(), category: 'Fiction', note: null })
  const sunEve = clock(new Date(2026, 9, 18, 20, 40))
  const monAm = clock(new Date(2026, 9, 19, 6, 48))
  ok(clockOnCard(sunEve, R.uri, SUNDAY), 'a clock started on Sunday is Sunday’s card’s')
  ok(!clockOnCard(monAm, R.uri, SUNDAY), 'one started this morning is not last night’s catch-up (its session is Monday’s)')
  ok(clockOnCard(clock(new Date(2026, 9, 18, 23, 50)), R.uri, SUNDAY), 'started late Sunday, running past midnight: still Sunday’s')
  ok(!clockOnCard(sunEve, R.uri, '2026-10-19'), 'yesterday’s clock is not today’s card’s')
  ok(clockOnCard(monAm, R.uri, '2026-10-19'), 'this morning’s is today’s')
  ok(!clockOnCard(sunEve, runT.uri, SUNDAY), 'another tracker’s clock')
  ok(!clockOnCard(null, R.uri, SUNDAY) && !clockOnCard({ trackerUri: R.uri, startedAt: 'nope' }, R.uri, SUNDAY) && !clockOnCard(sunEve, R.uri, null), 'no clock, no start, no day')
  // Last night's catch-up, on Monday: the week's last bar is Sunday, not Today.
  const cw = weekSeries(mood, A.entries(mood), SUNDAY, { today: '2026-10-19' })
  eq([cw.labels[cw.todayIndex], cw.longLabels[cw.todayIndex], cw.beforeWord], ['S', 'Sunday', 'Saturday'], 'a catch-up names its own day')
  eq(ratingWeekNote(mood, cw), 'Average 3.3. Saturday: Good.', 'and the day before it')
  const tw = weekSeries(mood, A.entries(mood), SUNDAY, { today: SUNDAY })
  eq([tw.labels[tw.todayIndex], tw.beforeWord], ['Today', 'Yesterday'], 'on the day itself: Today and Yesterday')
})

group('the summary’s words (D3)', () => {
  eq(summaryLine({ answered: 5, later: 1 }), 'Five answered, one for later. Tap any to change it.', 'D3')
  eq(summaryLine({ answered: 2, open: 4 }), 'Two answered, four still to ask. Tap any to change it.', 'left half way')
  eq(summaryLine({ answered: 4, skipped: 1, later: 1 }), 'Four answered, one said no to, one for later. Tap any to change it.', 'with a real no')
  eq(summaryLine({}), 'Nothing answered yet.', 'nothing')
  eq(summaryLine({ answered: 5, later: 1 }, { layout: 'desktop' }), 'Five answered, one for later. Choose any to change it.', 'desktop never says tap')
  eq(challengePeriodWords('2026-10-01T12:00:00.000Z', '2026-10-31T12:00:00.000Z', 'en-GB'), 'in October', 'D3 "53.5 km in October"')
  eq(challengePeriodWords('2026-10-20', '2026-11-20'), 'so far', 'across months')
  eq(challengePeriodWords(null, null), 'so far', 'no dates')
  // D3 "Now 2nd in Autumn kilometres": the rank from the board, else the name alone.
  const board = [{ rank: 1, current: 58.3 }, { rank: 2, current: 53.5, you: true }, { rank: 3, current: 52 }]
  eq(raceRank(board), 2, 'your rank on the board')
  eq(raceTitle('Autumn kilometres', raceRank(board)), 'Now 2nd in Autumn kilometres', 'D3')
  eq(raceRank([{ rank: 1, current: 9, you: true }]), null, 'only you on it: no rank')
  eq(raceRank([]), null, 'no board yet (the AppView dark): nothing')
  eq(raceRank([{ rank: 1 }, { rank: 2 }]), null, 'you not on it: nothing')
  eq(raceRank([{ rank: 1, current: 5 }, { rank: 1, current: 5, you: true }]), 1, 'a tie shares the rank')
  eq(raceTitle('Autumn kilometres', null), 'Autumn kilometres', 'unknown: the name alone')
  eq(raceTitle('', 11), 'Now 11th in A challenge', '11th, and a nameless challenge')
  eq(numberWord(10), 'ten', 'words to ten')
  eq(numberWord(12), '12', 'digits after')
  eq(laterWords(A.checkin('evening')), 'Later, open till noon', 'D3, a times check-in')
  eq(laterWords({ schedule: { kind: 'anytime' } }), 'Later, open today', 'anytime')
  const ev = ['Water', 'Stretch', 'Mood', 'Run', 'Strength'].map(A.byName)
  eq(privacySentence(ev), { kind: 'public', text: 'Mood is off your profile. The rest is public.' }, 'D3')
  eq(privacySentence([water, stretch]), { kind: 'public', text: 'Your answers are public.' }, 'all public')
  eq(privacySentence([mood]), { kind: 'off-profile', text: 'Mood is off your profile.' }, 'one, off')
  const off = { ...weight, value: { ...weight.value, visibility: 'unlisted' } }
  eq(privacySentence([mood, off, run]).text, 'Mood and Weight are off your profile. The rest is public.', 'two off')
  eq(privacySentence([]), null, 'nothing answered: no sentence')
  ok(!JSON.stringify([privacySentence(ev), summaryLine({ answered: 5, later: 1 })]).includes('—'), 'no em dashes')
  // A form's own column visibility (P8.3, D-26) is named, so "The rest is public" stays true.
  const rideCols = [
    { key: 'distance', label: 'Distance', type: 'number' },
    { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' },
    { key: 'calories', label: 'Calories', type: 'number', visibility: 'unlisted' },
  ]
  const ride = { uri: 'at://did:plc:me/app.ethogram.dataset/ride', value: { name: 'Ride', substrate: 'dataset', visibility: 'public', fields: rideCols } }
  // A column kept in your private space: the not-encrypted sentence follows, as on the log sheet.
  const NE = SPACE_COPY.notEncrypted
  eq(privacySentence([ride]).text, `Ride’s Calories is off your profile, and Ride’s Heart rate is kept in your private space. The rest is public. ${NE}`, 'one form: its columns named')
  eq(privacySentence([mood, water, ride]), { kind: 'public', text: `Mood and Ride’s Calories are off your profile, and Ride’s Heart rate is kept in your private space. The rest is public. ${NE}` }, 'with an off-your-profile tracker')
  const onlyKept = { ...ride, value: { ...ride.value, fields: rideCols.filter((f) => f.key !== 'calories') } }
  eq(privacySentence([water, onlyKept]).text, `Ride’s Heart rate is kept in your private space. The rest is public. ${NE}`, 'only a private column')
  const offRide = { ...ride, value: { ...ride.value, visibility: 'unlisted' } }
  eq(privacySentence([mood, offRide]), { kind: 'off-profile', text: `Your answers are off your profile, and Ride’s Heart rate is kept in your private space. ${NE}` }, 'every tracker off: no rest, the private column still named')
  eq(privacySentence([offRide]).text, `Ride is off your profile, and Ride’s Heart rate is kept in your private space. ${NE}`, 'an unlisted form: its unlisted column is the tracker’s already')
  const publicCols = { ...ride, value: { ...ride.value, fields: [{ ...rideCols[0], visibility: 'public' }] } }
  eq(privacySentence([water, publicCols]).text, 'Your answers are public.', 'every column public: as before')
  const many = { ...ride, value: { ...ride.value, fields: ['a', 'b', 'c', 'd'].map((k) => ({ key: k, label: k.toUpperCase(), type: 'number', visibility: 'private' })) } }
  eq(privacySentence([water, many]).text, `Four columns are kept in your private space. The rest is public. ${NE}`, 'four or more: counted')
  // Only off your profile: no space is named, so no not-encrypted sentence.
  const offOnly = { ...ride, value: { ...ride.value, fields: rideCols.filter((f) => f.key !== 'hr') } }
  eq(privacySentence([water, offOnly]).text, 'Ride’s Calories is off your profile. The rest is public.', 'off your profile alone: no not-encrypted sentence')
  ok([privacySentence([ride]), privacySentence([offRide]), privacySentence([water, many])].every((p) => p.text.endsWith(NE) && p.text.split(NE).length === 2), 'a kept column: the sentence once, last')
  eq(privacySentence(ev), { kind: 'public', text: 'Mood is off your profile. The rest is public.' }, 'no column visibility: the old sentence, unchanged')
})

group('the streak, with its rule (D3, spec §10.11)', () => {
  const D = load('evening:done')
  const res = streak(D.checkin('evening'), D.s.checkinRecords, NOW, { device: D.fx.device.settings.evening })
  eq(res.length, 24, 'tonight done: 24 days (D3)')
  eq(streakWords(D.checkin('evening'), res), { value: '24 days', rule: 'Days you checked in. One rest day a week is fine.' }, 'D3 words')
  eq(streakWords({ schedule: { kind: 'count', count: 2, period: 'week' } }, { length: 6, unit: 'week' }), { value: '6 weeks', rule: 'Weeks you checked in twice.' }, 'a weekly count says weeks')
  eq(streakWords({ schedule: { kind: 'anytime' } }, { length: 1, unit: 'day' }), { value: '1 day', rule: 'Days you checked in.' }, 'anytime has no rest day')
  eq(streakWords(D.checkin('evening'), { length: 0, unit: 'day' }), null, 'no streak, no card')
  const res0 = streak(A.checkin('evening'), A.s.checkinRecords, NOW, { device: A.fx.device.settings.evening })
  eq(res0.length, 23, 'before tonight: 23 (D1)')
})

/* ---- Units (D-24, D-25, P8.1) ---------------------------------------------
   A measured Run (distance: metres at scale 3) and Strength's weight column
   (mass: grams at scale 1), built from the artboard fixture with every stored
   figure converted to the base unit. Each block pins the units viewer and
   resets it after, so nothing else in this file reads a system. */

// Read as `system` by `did` (the owner unless said otherwise); reset after.
function viewing(system, did, fn) {
  U.setUnitsViewer({ system, did })
  try {
    return fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}
const KM = 100000 // 59 (5.9 km at scale 1) → 5,900,000 (5900 m at scale 3)
const ownerOf = (t) => String(t.uri).slice(5).split('/')[0]
const mEntries = (list, f = KM) => list.map((e) => ({ ...e, value: { ...e.value, value: e.value.value * f } }))
// The fixture's Run, measured: no pick labels (so the picks read in the
// reader's unit) and, with `prompt: ''`, the question worded from its unit.
function mRunOf(t, extra = {}) {
  const v = t.value
  return {
    ...t,
    value: {
      ...v,
      dimension: 'distance',
      unit: 'm',
      scale: 3,
      presets: v.presets.map(({ label, ...p }) => ({ ...p, value: p.value * KM })),
      goal: { ...v.goal, targetValue: v.goal.targetValue * KM },
      ...extra,
    },
  }
}
const mRun = mRunOf(run)
const mRunE = mEntries(A.entries(run))
const ME = ownerOf(run)
// An open distance (no goal, no picks) whose last entry is 5230 m.
const mOpen = { ...mRun, value: { ...mRun.value, presets: [], goal: undefined, prompt: '' } }
const openE = [{ rkey: 'a', value: { date: '2026-10-16', value: 5230000, trackerKind: 'number' } }]

group('units: the check-in card (P8.1)', () => {
  viewing('metric', ME, () => {
    eq(questionFor({ ...mRun, value: { ...mRun.value, prompt: '' } }), 'How many km today?', 'a measured amount asks in the reader’s unit')
    eq(questionFor(mRun), 'How far did you run?', 'a tracker’s own prompt is never rewritten')
    eq(stepFor(mRun), 0.1, 'km steps by 0.1')
    eq(amountPicks(mRun, mRunE, TODAY), [
      { value: 5, label: '5 km', stored: 5000000 },
      { value: 5.9, label: '5.9 km', sub: 'reaches 20', stored: 5900000 },
      { value: 10, label: '10 km', stored: 10000000 },
    ], 'the picks read as the free-text Run’s, each with its stored figure')
    eq(amountStart(mRun, mRunE, TODAY), 5.9, 'it opens on the reaching pick')
    eq(amountSeed(mRun, mRunE, TODAY), { display: 5.9, stored: 5900000 }, 'with its exact stored figure')
    eq(amountStart(mOpen, openE, TODAY), 5.23, 'the last value at km’s two places (not 5.2)')
    eq(cardMeta(mRun, 'amount', mRunE, TODAY), 'This week: 14.10 of 20 km', 'the header at km’s places')
    eq(cardMeta(mOpen, 'amount', openE, TODAY), null, 'an open distance says nothing')
    const daily = { ...mOpen, value: { ...mOpen.value, goal: { type: 'reach', aggregation: 'latest', targetValue: 5000000 } } }
    eq(cardMeta(daily, 'amount', openE, TODAY), 'Goal 5 km', 'a day’s own target, trimmed')
    const D = load('evening:done')
    const dRun = mRunOf(D.byName('Run'))
    const dE = mEntries(D.entries(D.byName('Run')))
    const r = answerReading(dRun, 'amount', { status: 'answered', entries: [dE.find((e) => e.value.date === TODAY)], allEntries: dE, date: TODAY, today: TODAY })
    eq([r.value, r.extra], ['5.90 km', '20.00 of 20 this week'], 'the summary row')
    eq(amountPicks(dRun, dE, TODAY)[1], { value: 5.9, label: '5.9 km', sub: 'reaches 20', stored: 5900000 }, 'the reaching pick leaves today out')
    eq(amountSeed(dRun, dE, TODAY), { display: 5.9, stored: 5900000 }, 'a changed answer starts at the answer, with its stored figure')
  })
  viewing('imperial', ME, () => {
    eq(questionFor({ ...mRun, value: { ...mRun.value, prompt: '' } }), 'How many mi today?', 'imperial asks in miles')
    eq(stepFor(mRun), 0.1, 'miles step by 0.1')
    eq(amountPicks(mRun, mRunE, TODAY), [
      { value: 3.11, label: '3.11 mi', stored: 5000000 },
      { value: 3.67, label: '3.67 mi', sub: 'reaches 12.43', stored: 5900000 },
      { value: 6.21, label: '6.21 mi', stored: 10000000 },
    ], 'the picks in miles; the reaching one writes exactly what is left')
    eq(amountStart(mRun, mRunE, TODAY), 3.67, 'it opens on 3.67 mi')
    eq(amountSeed(mRun, mRunE, TODAY), { display: 3.67, stored: 5900000 }, 'whose stored figure is the 5.9 km left')
    eq(amountSeed(mOpen, openE, TODAY), { display: 3.25, stored: 5230000 }, '5230 m opens on 3.25 mi and keeps 5230 m')
    eq(cardMeta(mRun, 'amount', mRunE, TODAY), 'This week: 8.76 of 12.43 mi', 'the header in miles')
    const D = load('evening:done')
    const dRun = mRunOf(D.byName('Run'))
    const dE = mEntries(D.entries(D.byName('Run')))
    const r = answerReading(dRun, 'amount', { status: 'answered', entries: [dE.find((e) => e.value.date === TODAY)], allEntries: dE, date: TODAY, today: TODAY })
    eq([r.strip, r.extra], ['3.67 mi', '12.43 of 12.43 this week'], 'the summary row in miles')
    const pinned = { ...mRun, value: { ...mRun.value, prompt: '', unitOverride: 'mi' } }
    eq(questionFor(pinned), 'How many mi today?', 'the owner reads their pin')
    eq(amountPicks(run, A.entries(run), TODAY), [
      { value: 5, label: '5 km' },
      { value: 5.9, label: '5.9 km', sub: 'reaches 20' },
      { value: 10, label: '10 km' },
    ], 'a free-text km Run is untouched on imperial')
    eq(amountSeed(run, A.entries(run), TODAY), null, 'a free-text amount has no seed')
    eq(questionFor({ ...run, value: { ...run.value, prompt: '' } }), 'How many km today?', 'nor is its question')
  })
  viewing('metric', 'did:plc:someone-else', () => {
    const pinned = { ...mRun, value: { ...mRun.value, prompt: '', unitOverride: 'mi' } }
    eq(questionFor(pinned), 'How many km today?', 'anyone else reads a pin’s counterpart')
  })
})

group('units: a workout row (P8.1)', () => {
  const G = 1000 // 800 (80 kg at scale 1) → 800,000 (80,000 g at scale 1)
  const fields = strength.value.fields.map((f) => (f.key === 'weight' ? { ...f, dimension: 'mass', unit: 'g', scale: 1 } : f))
  const mStrength = { ...strength, value: { ...strength.value, fields } }
  const prev = lastSessionBefore(A.entries(strength), TODAY)
  const rows = prev.rows.map((e) => ({ ...e, value: { ...e.value, fields: e.value.fields.map((fv) => (fv.key === 'weight' ? { ...fv, value: fv.value * G } : fv)) } }))
  viewing('metric', ME, () => {
    eq(rowDetail(fields, rows[0], { tracker: mStrength }), 'Squat · 5 × 5 · 80.0 kg', 'a measured column at kg’s places')
    eq(sessionRows(mStrength, rows).map((r) => r.detail), ['5 × 5 · 80.0 kg', '5 × 5 · 55.0 kg'], 'the repeat rows')
  })
  viewing('imperial', ME, () => {
    eq(rowDetail(fields, rows[0], { tracker: mStrength }), 'Squat · 5 × 5 · 176.4 lb', 'in pounds on imperial')
    eq(rowDetail(strength.value.fields, prev.rows[0]), 'Squat · 5 × 5 · 80 kg', 'a free-text column is untouched')
  })
})

group('units: the log sheet (P8.1)', () => {
  const now = NOW
  viewing('metric', ME, () => {
    const p = lg.amountPlan(mRun, mRunE, TODAY, { now })
    eq([p.mode, p.initial, p.step, p.decimals, p.scale, p.unit, p.target, p.left, p.initialStored], ['add', 5.9, 0.1, 2, 2, 'km', 20, 5.9, 5900000], 'the plan in km')
    eq(p.picks.map((x) => `${x.label}${x.sub ? ` (${x.sub})` : ''}`).join(', '), '5 km, 5.9 km (reaches 20), 10 km', 'the picks (D4b)')
    eq(lg.logLabel('amount', { value: p.initial, unit: p.unit, scale: p.scale, plan: p, tracker: mRun }), 'Log 5.90 km', 'Log 5.90 km')
    eq(lg.logLabel('amount', { value: 5.9, unit: 'km', scale: 1, plan: p }), 'Log 5.9 km', 'without the tracker the free-text words stand')
    const past = lg.amountPlan(mRun, mRunE, '2026-10-17', { now })
    ok(past.hint === 'Yesterday has 6.10 km already. This adds to it.' && !past.picks.some((x) => x.sub), `a past day: ${past.hint}`)
    const open = lg.amountPlan(mOpen, openE, TODAY, { now })
    eq([open.mode, open.initial, open.initialStored], ['set', 5.23, 5230000], '5230 m opens on 5.23 (not 5.2)')
    const w = lg.numberWrite(mRun, p, TODAY, 5.9, '')
    ok(w.call === 'logNumber' && w.value === 5900000 && w.opts.op === 'add', `adds 5,900,000 (5.9 km): ${JSON.stringify(w)}`)
  })
  viewing('imperial', ME, () => {
    const p = lg.amountPlan(mRun, mRunE, TODAY, { now })
    eq([p.mode, p.initial, p.step, p.decimals, p.unit, p.left, p.initialStored], ['add', 3.67, 0.1, 2, 'mi', 3.67, 5900000], 'the plan in miles')
    eq(p.picks.map((x) => `${x.label}${x.sub ? ` (${x.sub})` : ''}`).join(', '), '3.11 mi, 3.67 mi (reaches 12.43), 6.21 mi', 'the picks in miles')
    eq(p.picks.map((x) => x.stored), [5000000, 5900000, 10000000], 'each pick with its stored figure')
    eq(lg.logLabel('amount', { value: 3.67, unit: p.unit, scale: p.scale, plan: p, tracker: mRun }), 'Log 3.67 mi', 'Log 3.67 mi')
    const reach = lg.numberWrite(mRun, p, TODAY, 3.67, '')
    eq(reach.value, 5900000, 'the reaching pick writes exactly what is left (not 3.67 mi = 5906 m)')
    const week = mRunE.filter((e) => e.value.date >= '2026-10-12' && e.value.date <= TODAY).reduce((n, e) => n + e.value.value, 0)
    eq(week + reach.value, mRun.value.goal.targetValue, 'so the week meets 20 km exactly')
    eq(lg.numberWrite(mRun, p, TODAY, 3.11, '').value, 5000000, 'a preset writes its own stored figure')
    eq(lg.numberWrite(mRun, p, TODAY, 1, '').value, 1609344, 'a typed mile adds 1609.344 m')
    const open = lg.amountPlan(mOpen, openE, TODAY, { now })
    eq([open.initial, open.initialStored], [3.25, 5230000], '5230 m opens on 3.25 mi')
    eq(lg.numberWrite(mOpen, open, TODAY, 3.25, '').value, 5230000, 'saved as shown, 5230 m stays 5230 m')
    eq(lg.numberWrite(mOpen, open, TODAY, 3.3, '').value, 5310835, 'a changed figure converts (3.3 mi)')
    const dayE = [...openE, { rkey: 'b', value: { date: TODAY, value: 5230000, trackerKind: 'number' } }]
    const edit = lg.amountPlan(mOpen, dayE, TODAY, { now, edit: true })
    eq([edit.mode, edit.initial, edit.existingStored], ['set', 3.25, 5230000], 'History’s edit opens on the day in miles')
    const ew = lg.numberWrite(mOpen, edit, TODAY, 3.25, '', { seededNote: true })
    ok(ew.call === 'editDay' && ew.value === 5230000, `the day saved unchanged keeps 5230 m: ${JSON.stringify(ew)}`)
    const plain = lg.amountPlan(run, A.entries(run), TODAY, { now })
    eq([plain.initial, plain.unit, 'decimals' in plain, 'initialStored' in plain, plain.picks.some((x) => 'stored' in x)], [5.9, 'km', false, false, false], 'a free-text Run plans as before on imperial')
    eq(lg.numberWrite(run, plain, TODAY, 5.9, '').value, 59, 'and writes as before')
  })
})

group('a row’s locked inputs: utils/rowLocks.js (P8.3, D-26)', () => {
  const M = load('metrics')
  const ride = M.byName('Ride')
  const rideE = M.entries(ride)
  const unavailable = PRIVATE_LOCK_WORDS.unavailable
  // Ride as P8.3's variant draws it: a required private Heart rate, an off-your-profile Calories.
  const hr = { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0, required: true, visibility: 'private' }
  const kcal = { key: 'kcal', label: 'Calories', type: 'number', scale: 0, visibility: 'unlisted' }
  const priv = { ...ride, value: { ...ride.value, fields: [...ride.value.fields, hr, kcal] } }
  const defs = priv.value.fields

  // A form with no private column: the one frozen {}, and every helper hands back what it was given.
  const plainDefs = strength.value.fields
  const none = privateInputLocks(strength, { writable: false })
  ok(Object.isFrozen(none) && !Object.keys(none).length, 'Strength (no private column) locks nothing, even where spaces are off')
  ok(lockedKeys(none) === lockedKeys({}) && Object.isFrozen(lockedKeys(none)) && !lockedKeys(none).length, 'no locks: one frozen []')
  eq([lockedKeys(null), lockedKeys(undefined), lockedKeys([]), lockedKeys('hr')], [[], [], [], []], 'anything but a locks object holds no key')
  ok(unlockedDefs(plainDefs, none) === plainDefs, 'no locks: the same defs (rule 1)')
  const sRow = A.entries(strength)[0]
  ok(withoutLocked(sRow.value.fields, none) === sRow.value.fields, 'no locks: the same fields')
  const sDraft = rowToDraft(plainDefs, sRow, { tracker: strength })
  ok(heldDraft(sDraft, blankDraft(plainDefs), none) === sDraft, 'no locks: the same draft')
  const sRows = A.entries(strength).slice(0, 3).map((e) => e.value.fields)
  ok(lockedOnce(sRows, none) === sRows, 'no locks: the same rows to repeat')
  ok(seedWith(sRow, rideE[0], []) === sRow, 'no keys: the same seed')

  // Where the part can't be written: the private column is locked, the off-your-profile one isn't.
  const off = privateInputLocks(priv, { writable: false })
  eq(off, { hr: unavailable }, 'spaces off: Heart rate locked with its reason, Calories open')
  eq(lockedKeys({ hr: unavailable, kcal: '' }), ['hr'], 'a key with no words is not locked')
  eq(lockedKeys(off), ['hr'], 'the locked keys')
  eq(unlockedDefs(defs, off).map((f) => f.key), ['distance', 'moving', 'kcal'], 'the required check skips Heart rate')
  ok(unlockedDefs(defs, { gone: unavailable }) === defs, 'a lock naming no column changes nothing')
  ok(privateInputLocks(priv, { writable: true }) === none, 'writable, a new row locks nothing')
  eq(privateInputLocks(priv, { writable: true, loaded: false, row: rideE[0] }), { hr: PRIVATE_LOCK_WORDS.loading }, 'an edit before the parts are read: hasn’t loaded yet')

  // The log sheet's checks over a new row where spaces are off.
  const draft = { ...blankDraft(defs), distance: '24.1', moving: '61', kcal: '540' }
  eq(missingRequired(defs, draft, { tracker: priv }).map((m) => m.key), ['hr'], 'without the lock, the empty Heart rate would block the row')
  eq(missingRequired(unlockedDefs(defs, off), draft, { tracker: priv }), [], 'locked, a required private column never makes the row unsaveable')
  const typed = draftToFields(unlockedDefs(defs, off), { ...draft, hr: '151' }, { tracker: priv })
  eq(typed.map((fv) => fv.key), ['distance', 'moving', 'kcal'], 'what can save ignores a locked value')
  ok(draftToFields(unlockedDefs(defs, off), { ...blankDraft(defs), hr: '151' }, { tracker: priv }).length === 0, 'a row with only a locked value has nothing to save')
  const whole = draftToFields(defs, { ...draft, hr: '151' }, { tracker: priv })
  eq(withoutLocked(whole, off).map((fv) => fv.key), ['distance', 'moving', 'kcal'], 'a new row logs nothing of a locked column')
  eq(withoutLocked(whole, off).find((fv) => fv.key === 'kcal'), { key: 'kcal', value: 540 }, 'Calories (off your profile) still logs')

  // An edit shows what the row holds; a new row shows nothing of a locked column.
  const part = { rkey: rideE[0].rkey, space: 'at:space/did:plc:preview7harness7fixturez/app.ethogram.personal/self', value: { fields: [{ key: 'hr', value: 148 }] } }
  const joined = joinPart({ ...rideE[0], value: { ...rideE[0].value, fields: [...rideE[0].value.fields, { key: 'kcal', value: 512 }] } }, part, priv)
  const held = rowToDraft(defs, joined, { tracker: priv })
  eq([held.hr, held.kcal], ['148', '512'], 'the joined row seeds Heart rate: the owner sees their private value')
  const repeat = heldDraft(held, blankDraft(defs), off)
  eq([repeat.hr, repeat.kcal, repeat.distance], ['', '512', held.distance], 'Same as Thursday on a new row leaves the locked column empty')
  const typedOver = { ...held, hr: '99' }
  eq(heldDraft(typedOver, held, off).hr, '148', 'a locked input always shows what is held')
  ok(heldDraft(held, held, off) === held, 'the same draft when it holds that already')
  eq(heldDraft({ ...held, hr: '' }, held, none, ['hr']).hr, '148', 'a column that unlocks takes the row’s value, so an edit never saves it blank')
  eq(heldDraft({ ...held }, { distance: '1' }, off).hr, held.hr, 'a locked key the source doesn’t name is left as it is')

  // The measured seed: the cells that unlock read the row as the store holds it.
  const bare = { ...rideE[0] }
  const merged = seedWith(bare, joined, ['hr'])
  eq(merged.value.fields.map((fv) => fv.key), ['distance', 'moving', 'hr'], 'the seed takes Heart rate from the joined row, the rest from its own')
  ok(seedWith(null, joined, ['hr']) === joined, 'no seed: the row itself')
  ok(merged.rkey === bare.rkey && bare.value.fields.length === 2, 'the seed it started from is untouched')

  // A repeat of the last session where the part can't be written: the store is told once.
  const rows = [
    [{ key: 'distance', value: 1 }, { key: 'hr', value: 140 }],
    [{ key: 'distance', value: 2 }],
    [{ key: 'distance', value: 3 }, { key: 'hr', value: 150 }, { key: 'kcal', value: 400 }],
  ]
  const once = lockedOnce(rows, off)
  ok(once !== rows && once[0] === rows[0] && once[1] === rows[1], 'the first row holding a locked value goes as it is (the store’s one toast); rows without one are the same')
  eq(once[2], [{ key: 'distance', value: 3 }, { key: 'kcal', value: 400 }], 'later rows leave the locked value out')
  const clean = [[{ key: 'distance', value: 1 }], [{ key: 'kcal', value: 4 }]]
  ok(lockedOnce(clean, off) === clean, 'rows holding no locked value: the same list')
})

group('a workout: its card and its moving time (P8.5, D-28)', () => {
  const owner = 'did:plc:workout7check7owner7zz'
  const mk = (sport, extra = {}) => ({
    uri: `at://${owner}/app.ethogram.dataset/3m${sport}`,
    rkey: `3m${sport}`,
    substrate: 'dataset',
    value: { name: W.getSport(sport).name, inputMethod: 'form', entryMode: 'workout', sport, visibility: 'public', fields: W.workoutColumns(sport), ...extra },
  })
  const wRun = mk('run')
  const wSwim = mk('swim')
  const wRide = mk('ride')
  const rowE = (rkey, date, fields) => ({ rkey, value: { date, trackerKind: 'dataset', fields } })
  const tenK = rowE('3w1', '2026-10-15', [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }])
  const fiveK = rowE('3w2', '2026-10-15', [{ key: 'distance', value: 5000000 }, { key: 'moving', value: 1500 }])

  // The card's words.
  eq(cardKindFor(wRun), 'workout', 'a workout is a workout card, as every form')
  eq(questionFor(wRun), 'Did you run today?', 'the sport’s question')
  eq(questionFor(wRun, 'workout', { day: 'yesterday' }), 'Did you run yesterday?', 'last night’s catch-up asks about its day')
  eq(questionFor(wSwim, 'workout', { day: 'Thursday' }), 'Did you swim on Thursday?', 'a weekday reads "on Thursday"')
  eq(questionFor({ ...wRun, value: { ...wRun.value, prompt: 'Out on the roads today?' } }), 'Out on the roads today?', 'an own prompt still wins')
  eq(questionFor({ ...wRun, value: { ...wRun.value, prompt: 'Out on the roads today?' } }, 'workout', { day: 'yesterday' }), 'Out on the roads yesterday?', 'and follows the day')
  const shape = { substrate: 'dataset', value: { name: 'Running', unit: '', inputMethod: undefined, vocabulary: [], entryMode: 'workout', sport: 'run' } }
  eq(questionFor(shape), 'Did you run today?', 'the shape trackerForm.questionFor passes (New tracker’s preview)')
  eq(questionFor({ substrate: 'dataset', value: { name: 'Rowing', vocabulary: [], entryMode: 'workout', sport: 'row' } }), 'Did you row today?', 'a row')
  eq(questionFor({ substrate: 'dataset', value: { name: 'Track', entryMode: 'workout', sport: 'skate' } }), 'Did you work out today?', 'another client’s sport reads as a workout')
  eq(questionFor({ substrate: 'dataset', value: { name: 'Track', entryMode: 'workout' } }), 'Did you work out today?', 'and so does none')
  eq(noLabelFor(wRun), 'No run today', 'the sport’s real no')
  eq(noLabelFor(wSwim, 'workout', { day: 'Thursday' }), 'No swim on Thursday', 'a weekday')
  eq(noLabelFor(wRide, 'workout', { day: 'yesterday' }), 'No ride yesterday', 'yesterday')
  eq(answerReading(wRun, 'workout', { status: 'skipped', date: '2026-10-17', today: TODAY }).value, 'No run yesterday', 'the summary of last night says it too')
  eq(footHintFor('workout', wRun, { rows: 2 }), 'Each run is saved on its own', 'two runs on the card')
  eq(footHintFor('workout', wSwim, { rows: 3 }), 'Each swim is saved on its own', 'three swims')
  eq(footHintFor('workout', wRun, { rows: 1 }), null, 'one run needs no line')
  // A form of lifts and a plain form keep their words (rule 1).
  ok(isLiftForm(strength) && !isLiftForm(wRun) && !isLiftForm({ ...wRun, value: { ...wRun.value, fields: [...wRun.value.fields, { key: 'sets', label: 'Sets', type: 'number' }] } }), 'Strength is a form of lifts; a workout never is')
  eq(noLabelFor(strength), 'No training today', 'Strength still says training')
  eq(footHintFor('workout', strength, { rows: 2 }), 'Each lift is saved as its own row', 'and saves each lift as its own row')
  const ride = load('metrics').byName('Ride')
  eq([noLabelFor(ride), footHintFor('workout', ride, { rows: 2 }), questionFor({ ...ride, value: { ...ride.value, prompt: '' } })], ['No ride today', 'Each row is saved on its own', 'Ride today?'], 'the metrics variant’s Ride (a plain form) reads as before')

  // Its rows: the sport's names, the row figure, a count in its nouns.
  viewing('metric', owner, () => {
    eq(sessionRows(wRun, [tenK, fiveK]).map(({ id, name, detail }) => ({ id, name, detail })), [
      { id: '3w1', name: 'Run', detail: '10.2 km · 52:10 · 5:07 /km' },
      { id: '3w2', name: 'Run 2', detail: '5 km · 25:00 · 5:00 /km' },
    ], 'Same again’s rows: the sport’s names and rowFigure')
    eq(sessionRows(wSwim, [rowE('3s', '2026-10-15', [{ key: 'distance', value: 1500000 }, { key: 'moving', value: 1680 }])])[0].detail, '1,500 m · 28:00 · 1:52 /100 m', 'a swim reads in metres, per 100 m')
    eq(answerReading(wRun, 'workout', { entries: [tenK] }).value, '10.2 km · 52:10 · 5:07 /km', 'one row reads its figure')
    eq(answerReading(wRun, 'workout', { entries: [tenK, fiveK] }), { strip: '2 runs', value: '2 runs', extra: null }, 'two are counted in its nouns')
    eq(answerReading(wRun, 'workout', { entries: [tenK], previous: { date: '2026-10-15', rows: [tenK] }, date: TODAY, today: TODAY }).value, 'Same as Thursday', 'the same as last time reads so, as a form’s')
    eq(answerReading(wRide, 'workout', { entries: [rowE('3r', TODAY, [{ key: 'distance', value: 24300000 }, { key: 'moving', value: 3600 }])] }).value, '24.3 km · 1:00:00 · 24.3 km/h', 'a ride reads its speed')
  })
  viewing('imperial', owner, () => {
    eq(sessionRows(wRun, [tenK])[0].detail, '6.34 mi · 52:10 · 8:14 /mi', 'imperial: miles, per mile')
  })
  // Strength's rows read as they did.
  eq(sessionRows(strength, A.entries(strength).slice(0, 1)).map((r) => r.name), [String(A.entries(strength)[0].value.fields.find((f) => f.key === 'exercise')?.text || 'Row 1')], 'Strength’s rows keep their names')

  // The header: a weekly distance goal reads its week before the card's day.
  const goal = { ...wRun, value: { ...wRun.value, goal: W.weeklyDistanceGoal('run', 'metric') } }
  const week = [rowE('a', '2026-10-12', [{ key: 'distance', value: 10200000 }]), rowE('b', '2026-10-14', [{ key: 'distance', value: 7100000 }]), rowE('c', TODAY, [{ key: 'distance', value: 5000000 }]), rowE('d', '2026-10-11', [{ key: 'distance', value: 9000000 }])]
  viewing('metric', owner, () => {
    eq(cardMeta(goal, 'workout', week, TODAY), 'This week: 17.3 of 20 km', 'the week so far, leaving out the card’s own day and last week')
    eq(cardMeta(wRun, 'workout', week, TODAY), null, 'no goal, no header words')
    const priv = { ...goal, value: { ...goal.value, fields: goal.value.fields.map((f) => (f.key === 'distance' ? { ...f, visibility: 'private' } : f)) } }
    eq(cardMeta(priv, 'workout', week, TODAY), null, 'a private distance says nothing (its values may wait in parts)')
    const swimGoal = { ...wSwim, value: { ...wSwim.value, goal: W.weeklyDistanceGoal('swim', 'metric') } }
    eq(cardMeta(swimGoal, 'workout', [rowE('s', '2026-10-13', [{ key: 'distance', value: 3500000 }])], TODAY), 'This week: 3,500 of 5,000 m', 'a swim’s, in metres')
  })
  viewing('imperial', owner, () => eq(cardMeta(goal, 'workout', week, TODAY), 'This week: 10.75 of 12.43 mi', 'imperial reads miles'))
  eq(cardMeta(strength, 'workout', A.entries(strength), TODAY), '2 of 3 this week', 'Strength’s header as before')

  // Moving time typed and read: utils/dataset.js, the one chokepoint.
  const cols = wRun.value.fields
  const moving = cols.find((f) => f.key === 'moving')
  viewing('metric', owner, () => {
    const d = rowToDraft(cols, tenK, { tracker: wRun })
    eq(d, { distance: '10.2', moving: '52:10', elevation: '', hr: '' }, 'a row reads its moving time as a clock')
    eq(draftToFields(cols, d, { tracker: wRun, seed: tenK }), tenK.value.fields, 'and writes it back as it was')
    eq(draftToFields(cols, { ...blankDraft(cols), distance: '10.2', moving: '52:10' }, { tracker: wRun }), [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }], 'typed: 10.2 km and 52:10 → 10,200,000 and 3130 seconds')
    eq(draftToFields(cols, { ...blankDraft(cols), distance: '10,2' }, { tracker: wRun }), [{ key: 'distance', value: 10200000 }], 'a decimal comma: 10,2 km is 10.2')
    const weight = [{ key: 'kg', label: 'Weight', type: 'number', scale: 1, required: true }]
    eq([draftToFields(weight, { kg: '62,5' }), missingRequired(weight, { kg: '62,5' }), draftToFields(weight, { kg: 'lots' })], [[{ key: 'kg', value: 625 }], [], []], 'in a plain column too')
    const steps = [{ key: 'n', label: 'Steps', type: 'number', scale: 0, required: true }]
    const typedIn = (locale) => ['1,500', '12,000', '1,234.5', '7,5', '1.500'].map((n) => draftToFields(steps, { n }, { locale })[0]?.value ?? null)
    eq([typedIn('en-US'), typedIn('de-DE')], [[1500, 12000, 1235, 8, 2], [2, 12, null, 8, 1500]], 'grouped as the viewer’s language groups, it is that number')
    eq(draftToFields(cols, { ...blankDraft(cols), distance: '1,234.5' }, { tracker: wRun, locale: 'en-US' }), [{ key: 'distance', value: 1234500000 }], 'a measured column too: 1,234.5 km')
    const [km, mi] = [{ system: 'metric' }, { system: 'imperial' }]
    eq(draftInSystem(wRun, cols, { ...blankDraft(cols), distance: '1,500' }, null, { ...km, locale: 'en-US' }, mi).distance, '932.06', 'units changed over 1,500 km typed')
    const inMiles = (distance, seed) => draftInSystem(wRun, cols, { ...blankDraft(cols), distance, moving: '52:10' }, seed, km, mi)
    eq([inMiles('10.2'), inMiles('10,2')].map((x) => [x.distance, x.moving]), [['6.34', '52:10'], ['6.34', '52:10']], 'units changed over an open form: its distance is moved, a decimal comma too')
    eq(draftInSystem(wRun, cols, inMiles('10.2', tenK), tenK, mi, km).distance, '10.2', 'and back to the figure it was filled from')
    const blank = blankDraft(cols)
    ok(draftInSystem(wRun, cols, blank, null, km, mi) === blank, 'nothing to move: the same draft')
    eq(rowToDraft(cols, rowE('x', TODAY, [{ key: 'moving', value: 3725 }]), { tracker: wRun }).moving, '1:02:05', 'over an hour: h:mm:ss')
    eq(draftToFields(cols, { moving: '1:02:05' }, { tracker: wRun }), [{ key: 'moving', value: 3725 }], 'and reads back')
    eq(draftToFields(cols, { moving: '52' }, { tracker: wRun }), [{ key: 'moving', value: 3120 }], 'a bare number is minutes')
    eq(draftToFields(cols, { moving: '5:75' }, { tracker: wRun }), [], 'a time that doesn’t read is left out')
    eq(movingError(cols, { moving: '5:75' }, { tracker: wRun }), MOVING_ERROR, 'and says so')
    eq(MOVING_ERROR, 'Moving time needs h:mm:ss, mm:ss or minutes.', 'in these words')
    eq([movingError(cols, { moving: '' }, { tracker: wRun }), movingError(cols, { moving: '  ' }, { tracker: wRun }), movingError(cols, { moving: '52:10' }, { tracker: wRun }), movingError(cols, {}, { tracker: wRun })], ['', '', '', ''], 'blank or reading: no error')
    eq(movingError(cols, { moving: '5:75' }), '', 'without the tracker nothing is a workout')
    const cairo = { tracker: wRun, locale: 'ar-EG' }
    eq([draftToFields(cols, { moving: '٥٢:١٠' }, cairo), movingError(cols, { moving: '٥٢:١٠' }, cairo), movingError(cols, { moving: '٥:٧٥' }, cairo)], [[{ key: 'moving', value: 3130 }], '', MOVING_ERROR], 'a clock in the viewer’s own digits reads')
    eq(missingRequired(cols, { moving: '5:75' }, { tracker: wRun }), [], 'no workout column is required')
    eq([fieldDisplay(moving, { key: 'moving', value: 3130 }, wRun), fieldFigure(moving, { key: 'moving', value: 3130 }, wRun), fieldHead(moving, wRun), fieldKeyLine(moving, wRun)], ['52:10', '52:10', 'Moving time', 'Moving time'], 'printed as a clock, with no "(s)"')
    eq(bestPerField(cols, [tenK, fiveK], wRun), ['Distance 10.2 km', 'Moving time 52:10'], 'its longest moving time as a clock')
    const minutes = { ...wRun, value: { ...wRun.value, fields: cols.map((f) => (f.key === 'moving' ? { ...f, unit: 'min' } : f)) } }
    const minCol = minutes.value.fields.find((f) => f.key === 'moving')
    eq(rowToDraft([minCol], rowE('m', TODAY, [{ key: 'moving', value: 52 }]), { tracker: minutes }).moving, '52:00', 'another client’s minutes read true')
    eq(draftToFields([minCol], { moving: '52:00' }, { tracker: minutes, seed: rowE('m', TODAY, [{ key: 'moving', value: 52 }]) }), [{ key: 'moving', value: 52 }], 'and keep their stored figure')
  })
  // A plain form's duration column reads as it always has (rule 1).
  const plainDur = { key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 }
  const plainForm = { uri: `at://${owner}/app.ethogram.dataset/3p`, value: { name: 'Laps', fields: [plainDur] } }
  eq([fieldDisplay(plainDur, { key: 'moving', value: 3130 }, plainForm), fieldHead(plainDur, plainForm), fieldKeyLine(plainDur, plainForm)], ['3,130 s', 'Moving time (s)', 'Moving time (s)'], 'a plain form’s ’s’ column: 3,130 s')
  eq(rowToDraft([plainDur], rowE('p', TODAY, [{ key: 'moving', value: 3130 }]), { tracker: plainForm }).moving, '3130', 'and drafts its figure')
  eq(draftToFields([plainDur], { moving: '52:10' }, { tracker: plainForm }), [], 'a clock in a plain form is still no number')
  eq(movingError([plainDur], { moving: '52:10' }, { tracker: plainForm }), '', 'and no moving error')
  const rideMin = ride.value.fields.find((f) => f.key === 'moving')
  eq(fieldDisplay(rideMin, { key: 'moving', value: 61 }, ride), '61 min', 'the metrics Ride (a plain form) reads its minutes as before')

  // P8.3's locks on a workout's private column.
  const pRun = { ...wRun, value: { ...wRun.value, fields: cols.map((f) => (f.key === 'hr' || f.key === 'moving' ? { ...f, visibility: 'private' } : f)) } }
  const pCols = pRun.value.fields
  const unavailable = PRIVATE_LOCK_WORDS.unavailable
  const offW = privateInputLocks(pRun, { writable: false })
  eq(offW, { moving: unavailable, hr: unavailable }, 'spaces off: the private moving time and heart rate are locked')
  eq(unlockedDefs(pCols, offW).map((f) => f.key), ['distance', 'elevation'], 'what is checked and written skips them')
  eq(movingError(unlockedDefs(pCols, offW), { moving: '5:75' }, { tracker: pRun }), '', 'a locked moving time is never an error')
  viewing('metric', owner, () => {
    const whole = draftToFields(pCols, { distance: '10.2', moving: '52:10', hr: '151' }, { tracker: pRun })
    eq(withoutLocked(whole, offW), [{ key: 'distance', value: 10200000 }], 'a new run logs nothing of a locked column')
    const part = { rkey: tenK.rkey, value: { fields: [{ key: 'moving', value: 3130 }, { key: 'hr', value: 148 }] } }
    const joined = joinPart({ ...tenK, value: { ...tenK.value, fields: [{ key: 'distance', value: 10200000 }] } }, part, pRun)
    const held = rowToDraft(pCols, joined, { tracker: pRun })
    eq([held.moving, held.hr], ['52:10', '148'], 'the joined row shows the owner their private moving time as a clock')
    eq(heldDraft(held, blankDraft(pCols), offW).moving, '', 'Same again on a new run leaves a locked moving time empty')
  })
  ok(privateInputLocks(wRun, { writable: false }) === privateInputLocks(strength, { writable: false }), 'a workout with no private column locks nothing (the one frozen {})')

  // The log sheet's words for it (utils/trackerPageLog.js, the page group's).
  eq([lg.logLabel('form', { tracker: wRun }), lg.logLabel('form', { tracker: wRun, edit: true }), lg.logLabel('form', { tracker: strength })], ['Log the run', 'Save the run', 'Log the row'], 'the sheet’s button: the sport’s, and a form’s as before')
})

/* ==========================================================================
   Pace toward a goal on a card and in the summary (D-30, P9.2)
   ========================================================================== */

// Thursday 17 December 2026 (London), a goal's dates as day stamps (noon UTC).
// A date's words are goalPace.js#dayText's, the lines' own call.
const { dayStamp } = await import('../src/utils/dates.js')
const { dayText } = await import('../src/utils/goalPace.js')
const P_TODAY = '2026-12-17'
const pday = (date, value) => ({ uri: `at://did:plc:me/app.ethogram.entry/${date}`, value: { date, value } })
// Books: 3 before the plan, then 2 a month to August and 1 a month after: 23 by 10 Dec.
const P_BOOKS = [pday('2025-09-01', 3)]
for (let m = 1; m <= 12; m++) P_BOOKS.push(pday(`2026-${String(m).padStart(2, '0')}-10`, m <= 8 ? 2 : 1))
const pBooksGoal = (over = {}) => ({
  type: 'reach',
  aggregation: 'sum',
  direction: 'increase',
  targetValue: 24,
  deadline: dayStamp('2026-12-31'),
  startDate: dayStamp('2026-01-01'),
  checkpoints: [{ value: 10, date: dayStamp('2026-06-30') }, { value: 20, name: 'Almost there' }],
  ...over,
})
const pNumber = (goal, over = {}) => ({
  uri: 'at://did:plc:me/app.ethogram.number/books',
  substrate: 'number',
  value: { name: 'Books', inputMethod: 'value', unit: 'books', scale: 0, visibility: 'public', createdAt: '2025-06-01T10:00:00Z', goal, ...over },
})
const pBooks = pNumber(pBooksGoal())

group('which way a card comes in (cardEnter)', () => {
  const seq = [{ uri: 'at://a/water' }, { uri: 'at://a/stretch' }, { uri: 'at://a/mood' }]
  ok(cardEnter('at://a/water', 'at://a/stretch', seq) === 'forward', 'the next card: from the right')
  ok(cardEnter('at://a/mood', 'at://a/water', seq) === 'back', 'an earlier card (Back, Undo): from the left')
  ok(cardEnter('at://a/water', 'at://a/water', seq) === null, 'the same card drawn again (its status changed): nothing moves')
  ok(cardEnter(null, 'at://a/water', seq) === null && cardEnter('at://a/water', null, seq) === null, 'the first card drawn: nothing moves')
  ok(cardEnter('at://a/gone', 'at://a/water', seq) === 'forward' && cardEnter('at://a/water', 'at://a/new', seq) === 'forward', 'a card the sequence doesn’t hold: forward')
  ok(cardEnter('at://a/mood', 'at://a/water') === 'forward', 'no sequence to go by: forward')
})

group('pace: a card’s meta says where the goal stands and its pace (cardMeta)', () => {
  eq(cardKindFor(pBooks), 'amount', 'Books is an amount card')
  eq(cardMeta(pBooks, 'amount', P_BOOKS, P_TODAY), '23 of 24 books, on pace', 'on pace: the figure, then the pace')
  eq(cardMeta(pBooks, 'amount', P_BOOKS.slice(0, 9), P_TODAY), '19 of 24 books, 3 books behind the pace', 'behind, by a whole count')
  eq(cardMeta(pBooks, 'amount', [...P_BOOKS, pday(P_TODAY, 1)], P_TODAY), '23 of 24 books, on pace', 'as of the day before the card’s: answering doesn’t move it')
  eq(cardMeta(pBooks, 'amount', P_BOOKS, '2027-01-05'), `23 of 24 books, past ${dayText('2026-12-31', new Date(2027, 0, 5, 12))}`, 'past its date: the date alone after the figure')
  eq(cardMeta(pBooks, 'amount', [...P_BOOKS, pday('2026-12-14', 2)], P_TODAY), '25 of 24 books', 'met: the figure, no pace')
  eq(cardMeta(pNumber(pBooksGoal({ startDate: dayStamp('2026-12-17'), checkpoints: undefined })), 'amount', P_BOOKS, P_TODAY), '23 of 24 books', 'the plan’s first day: the figure alone')
  eq(cardMeta(pBooks, 'project', P_BOOKS, P_TODAY), null, 'a project card never reads a plan')
  // A total in all with no plan is no day's target: no "Goal 24 books".
  eq(cardMeta(pNumber(pBooksGoal({ deadline: undefined, checkpoints: undefined, startDate: undefined })), 'amount', P_BOOKS, P_TODAY), null, 'a total in all, no date: nothing')
  const pushups = pNumber({ type: 'reach', aggregation: 'sum', targetValue: 3000 }, { inputMethod: 'counter', unit: 'push-ups' })
  eq(cardKindFor(pushups), 'count', 'a counter is a count card')
  eq(cardMeta(pushups, 'count', [], P_TODAY), null, '“3,000 push-ups” in all is never “Goal 3,000 a day”')
  // A journal's card reads its notes and its own nouns, as of the day before.
  const notes = []
  for (let i = 1; i <= 8; i++) notes.push({ uri: `at://did:plc:me/app.ethogram.entry/n${i}`, value: { date: `2026-11-${String(i * 3).padStart(2, '0')}`, value: 1, note: 'A sketch' } })
  for (const d of ['2026-12-02', '2026-12-04', '2026-12-08', '2026-12-16']) notes.push({ uri: `at://did:plc:me/app.ethogram.entry/${d}`, value: { date: d, value: 1, note: 'A sketch' } })
  const sketches = {
    uri: 'at://did:plc:me/app.ethogram.list/sketches',
    substrate: 'list',
    value: {
      name: 'Sketches',
      inputMethod: 'note',
      visibility: 'public',
      createdAt: '2026-10-20T10:00:00Z',
      goal: { type: 'reach', basis: 'count', targetValue: 30, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-11-01'), checkpoints: [{ value: 25 }, { value: 20, date: dayStamp('2026-12-15') }, { value: 10, date: dayStamp('2026-11-30') }] },
    },
  }
  const fewer = notes.filter((n) => n.value.date !== '2026-12-16')
  eq(cardMeta(sketches, 'note', notes, P_TODAY), '12 of 30 notes, on pace', 'a journal: its notes, on pace')
  eq(cardMeta(sketches, 'note', fewer, P_TODAY), '11 of 30 notes, 1 note behind the pace', 'one behind, in the singular')
  eq(cardMeta({ ...sketches, value: { ...sketches.value, goal: undefined } }, 'note', notes, P_TODAY, { locale: 'en-GB' }), 'Last note yesterday', 'no plan: its last note, as before')
  // A time tracker's hours in all, as durations.
  const piano = {
    uri: 'at://did:plc:me/app.ethogram.time/piano',
    substrate: 'time',
    value: { name: 'Piano', inputMethod: 'clock', visibility: 'public', createdAt: '2026-01-01T10:00:00Z', categories: [], goal: { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 360000, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01') } },
  }
  const sessions = []
  for (let m = 1; m <= 12; m++) sessions.push({ uri: `at://did:plc:me/app.ethogram.entry/s${m}`, value: { date: `2026-${String(m).padStart(2, '0')}-05`, value: 7 * 3600, trackerKind: 'time' } })
  eq(cardMeta(piano, cardKindFor(piano), sessions, P_TODAY), '84h of 100h, 11h 53m behind the pace', 'a time card: hours as durations')
})

group('pace: a card over a private column waits for its parts (cardMeta, answerReading)', () => {
  const form = {
    uri: 'at://did:plc:me/app.ethogram.dataset/pushups',
    substrate: 'dataset',
    value: {
      name: 'Push-ups',
      inputMethod: 'form',
      visibility: 'public',
      createdAt: '2026-01-01T10:00:00Z',
      fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0, unit: 'reps', visibility: 'private' }],
      goal: { type: 'reach', basis: 'field', key: 'reps', aggregation: 'sum', targetValue: 3000, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01') },
    },
  }
  const rows = []
  for (let m = 1; m <= 12; m++) rows.push({ uri: `at://did:plc:me/app.ethogram.entry/r${m}`, rkey: `r${m}`, value: { date: `2026-${String(m).padStart(2, '0')}-05`, trackerKind: 'dataset', fields: [{ key: 'reps', value: 200 }] } })
  const READ = { read: true, reachable: true }
  eq(cardMeta(form, 'workout', rows, P_TODAY), null, 'the parts not said read: nothing, never a figure short')
  eq(cardMeta(form, 'workout', rows, P_TODAY, { partsState: READ }), '2,400 of 3,000 reps, 476 reps behind the pace', 'read whole: the column’s figure and its pace')
  const today = { uri: 'at://did:plc:me/app.ethogram.entry/rt', rkey: 'rt', value: { date: P_TODAY, trackerKind: 'dataset', fields: [{ key: 'reps', value: 50 }] } }
  const answer = { status: 'answered', pace: true, entries: [today], allEntries: [...rows, today], date: P_TODAY, today: P_TODAY }
  eq(answerReading(form, 'workout', answer).extra, null, 'the summary waits too')
  eq(answerReading(form, 'workout', { ...answer, partsState: READ }).extra, '426 reps behind the pace', 'read whole: the summary says it, today’s row counted')
})

group('pace: the summary’s rows say it after an answer (answerReading, pace: true)', () => {
  const today = pday(P_TODAY, 1)
  const answer = (all, over = {}) => answerReading(pBooks, 'amount', { status: 'answered', entries: [today], allEntries: all, date: P_TODAY, today: P_TODAY, ...over })
  const behind = [...P_BOOKS.slice(0, 9), today]
  eq(answer(behind, { pace: true }), { strip: '1 books', value: '1 books', extra: '2 books behind the pace' }, 'the pace in extra, over every entry, today’s counted')
  eq(answer(behind), { strip: '1 books', value: '1 books', extra: null }, 'without pace: true (the strip, the queue), nothing')
  eq(answer(behind, { pace: true }).value, answer(behind).value, 'its value never carries the pace (a post never says it)')
  eq(answer(behind, { pace: true, now: new Date(2026, 11, 17, 21, 0) }).extra, '2 books behind the pace', 'a given now reads the same day')
  eq(answer([...P_BOOKS, today], { pace: true }).extra, null, 'met by this answer (24 of 24): nothing')
  eq(answer(behind, { pace: true, allEntries: [] }).extra, null, 'no entries given: nothing')
  eq(answer(behind, { pace: true, allEntries: undefined }).extra, null, 'entries not passed: nothing')
  eq(answerReading(pBooks, 'amount', { status: 'skipped', pace: true, allEntries: behind, date: P_TODAY, today: P_TODAY }).extra, null, 'a skip never says the pace')
  const late = pday('2027-01-05', 0)
  eq(
    answerReading(pBooks, 'amount', { status: 'answered', pace: true, entries: [late], allEntries: [...P_BOOKS, late], date: '2027-01-05', today: '2027-01-05' }).extra,
    `1 books to go, past ${dayText('2026-12-31', new Date(2027, 0, 5, 12))}`,
    'past its date: what is left, then the date',
  )
  eq(answerReading(pNumber(pBooksGoal({ deadline: undefined, checkpoints: undefined })), 'amount', { status: 'answered', pace: true, entries: [today], allEntries: behind, date: P_TODAY, today: P_TODAY }).extra, null, 'no plan: nothing')
  // A goal with no plan keeps its own extra (the week's words) either way.
  const runE = A.entries(run)
  const runDay = runE.filter((e) => e.value.date === TODAY)
  eq(
    answerReading(run, 'amount', { status: 'answered', pace: true, entries: runDay, allEntries: runE, date: TODAY, today: TODAY }),
    answerReading(run, 'amount', { status: 'answered', entries: runDay, allEntries: runE, date: TODAY, today: TODAY }),
    'Run’s weekly reading is the same with pace: true',
  )
})

group('pace: a total in all, or over a month or a year, is no day’s target (dailyTarget)', () => {
  const g = (goal, over) => pNumber(goal, over)
  eq(dailyTarget(pBooks), null, 'a total in all with a date: none')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'sum', targetValue: 24 })), null, 'a total in all: none')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'sum', targetValue: 50, period: 'month', scope: 'current' })), null, 'a month’s total: none')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'sum', targetValue: 50, period: 'year', scope: 'current' })), null, 'a year’s total: none')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'sum', targetValue: 50, period: 'week', scope: 'current' })), null, 'a week’s total: none (the week’s header says it)')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'sum', targetValue: 50, cadence: { frequency: 'monthly' } })), null, 'a monthly cadence: none')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'sum', targetValue: 55, period: 'day', scope: 'current' }, { scale: 1 })), 5.5, 'a day’s total is the day’s, in real units')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'sum', targetValue: 5, cadence: { frequency: 'daily' } })), 5, 'a daily cadence too')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'latest', targetValue: 8 }, { inputMethod: 'counter' })), 8, 'a counter’s reading is the day’s, as before')
  eq(dailyTarget(g({ type: 'reach', aggregation: 'mean', targetValue: 8 })), null, 'an average: none')
  eq(dailyTarget(g({ type: 'streak', cadence: { frequency: 'daily' } })), null, 'a streak: none')
})

// ---- the store's own put of an occurrence, against a host that keeps cids ----
let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  esbuild = null
}
if (esbuild) {
  console.log('two devices at the same moment: the put names what it merged from')
  const ROOT = fileURLToPath(new URL('..', import.meta.url))
  const stubs = {
    'src/state/outbox.js': `
const ops = (globalThis.__occOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export async function deleteOp(key) { ops.delete(key) }
export const isStored = () => true
export const letGo = () => {}
export const store = async () => true
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`,
    'src/state/toastStore.js': `
const T = (globalThis.__occToasts = [])
export function pushToast(message) { T.push(message); return T.length }
export function dismissToast() {}
export function toastShowing() { return false }
export const useToasts = () => T
`,
    'src/state/spaceStore.js': `
export function getSpaceState() { return { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] } }
export function allSpaceUris() { return [] }
export function subscribeSpaces() { return () => {} }
export const personalKeeps = () => false
export const ensurePersonalSpace = async () => null
`,
  }
  const custom = Object.fromEntries(Object.entries(stubs).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    stdin: { contents: "export * from './trackerStore.js'", loader: 'js', resolveDir: path.join(ROOT, 'src/state'), sourcefile: 'check-occurrence-store.js' },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'store-stubs',
        setup(build) {
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return custom[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: custom[a.path], loader: 'js', resolveDir: path.dirname(a.path) }))
        },
      },
    ],
  })
  const store = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  const ops = globalThis.__occOps
  const ME = 'did:plc:occme'
  const CHECKIN = 'app.ethogram.checkin'
  const T = (k) => `at://${ME}/app.ethogram.number/${k}`
  const refused = (code, message = code) => Object.assign(new Error(message), { status: 400, code })
  // A host that keeps each record's cid and refuses a put whose `swapRecord`
  // isn't it (null: there must be no record), as the reference PDS does.
  const host = { rows: new Map(), puts: [], reads: 0, n: 0, onPut: null, blind: false, away: false }
  const write = (collection, rkey, value) => host.rows.set(`${collection}/${rkey}`, { cid: `bafy${++host.n}`, value: structuredClone(value) })
  const held = (rkey) => host.rows.get(`${CHECKIN}/${rkey}`)?.value
  const repo = {
    listRecords: async ({ collection }) => ({
      data: { records: [...host.rows].filter(([k]) => k.startsWith(`${collection}/`)).map(([k, r]) => ({ uri: `at://${ME}/${k}`, cid: r.cid, value: structuredClone(r.value) })) },
    }),
    describeRepo: async () => ({ data: { collections: [] } }),
    getRecord: async ({ collection, rkey }) => {
      const r = host.rows.get(`${collection}/${rkey}`)
      if (collection === CHECKIN) host.reads++
      if (collection === CHECKIN && host.away) throw Object.assign(new Error('Not Found'), { status: 404 })
      if (!r) throw refused('RecordNotFound')
      return { data: { uri: `at://${ME}/${collection}/${rkey}`, value: structuredClone(r.value), ...(host.blind ? {} : { cid: r.cid }) } }
    },
    putRecord: async (a) => {
      if (a.collection === CHECKIN) host.onPut?.(a)
      const now = host.rows.get(`${a.collection}/${a.rkey}`)?.cid ?? null
      if ('swapRecord' in a && a.swapRecord !== now) throw refused('InvalidSwap', `Record was at ${now}`)
      host.puts.push(a)
      write(a.collection, a.rkey, a.record)
      return { data: {} }
    },
    deleteRecord: async () => ({ data: {} }),
  }
  const mem = new Map()
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  const saved = ['navigator', 'localStorage'].map((k) => [k, Object.getOwnPropertyDescriptor(globalThis, k)])
  put('navigator', { onLine: true })
  put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
  const until = async (fn, ms = 3000) => {
    const t0 = Date.now()
    while (!fn()) {
      if (Date.now() - t0 > ms) return false
      await new Promise((r) => setTimeout(r, 10))
    }
    return true
  }
  const drained = () => until(() => ![...ops.values()].length)
  // The other device's answer, landing on the host behind this one's back.
  const otherAnswers = (rkey, k) => {
    const now = held(rkey) || { $type: CHECKIN, checkin: 'evening', date: TODAY, n: 1, answered: [], skipped: [], startedAt: '2026-10-18T19:30:00.000Z', createdAt: '2026-10-18T19:30:00.000Z' }
    write(CHECKIN, rkey, { ...now, answered: [...now.answered, T(k)] })
  }
  const shown = (rkey) => store.getTrackerState().checkinRecords.find((r) => r.rkey === rkey)?.value.answered
  try {
    store.initTrackers({ com: { atproto: { repo } } }, ME, 'occ.test')
    ok(await until(() => store.getTrackerState().settledAt), 'the store loads against the empty host')

    // The first write of a check-in: the other device's lands between the read and the put.
    host.onPut = () => {
      host.onPut = null
      otherAnswers(`evening-${TODAY}-1`, 'run')
    }
    const first = await store.startOccurrence('evening', TODAY, 1)
    await store.answerOccurrence(first.rkey, T('water'))
    await drained()
    eq([...(held(first.rkey)?.answered || [])].sort(), [T('run'), T('water')], 'the first write, with one landing first: both answers')
    eq([...(shown(first.rkey) || [])].sort(), [T('run'), T('water')], 'and both are shown here')

    // A later one, the same.
    host.onPut = () => {
      host.onPut = null
      otherAnswers(first.rkey, 'mood')
    }
    await store.answerOccurrence(first.rkey, T('garden'))
    await drained()
    eq([...held(first.rkey).answered].sort(), [T('garden'), T('mood'), T('run'), T('water')], 'an answer landing between the read and the put survives it')

    // Nobody else: one read and one put, over the version read.
    host.puts.length = host.reads = 0
    const cid = host.rows.get(`${CHECKIN}/${first.rkey}`).cid
    await store.skipOccurrence(first.rkey, T('strength'))
    await drained()
    eq([host.reads, host.puts.map((p) => p.swapRecord)], [1, [cid]], 'nobody else writing: read once, put once, over the copy it read')

    // The other device writes every time: a few tries, then it waits, and what is queued behind it goes.
    let n = 0
    host.puts.length = host.reads = 0
    host.onPut = () => otherAnswers(first.rkey, `busy${n++}`)
    await store.answerOccurrence(first.rkey, T('stretch'))
    await store.followUser('did:plc:friend')
    await until(() => host.puts.some((p) => p.collection === 'app.ethogram.follow'))
    await new Promise((r) => setTimeout(r, 600))
    ok(host.reads >= 3 && host.reads <= 10, `a few tries, not on and on (${host.reads})`)
    eq([...ops.values()].map((o) => o.collection), [CHECKIN], 'then it stays queued, alone: the follow behind it went')
    ok(!held(first.rkey).answered.includes(T('stretch')) && held(first.rkey).answered.length === 4 + n, 'and nothing of the other device’s was written over')
    ok(shown(first.rkey).includes(T('stretch')), 'the answer is still shown here')
    host.onPut = null
    await store.flush()
    ok(held(first.rkey).answered.includes(T('stretch')) && held(first.rkey).answered.length === 5 + n && !ops.size, 'the next pass sends it, merged with them all')

    // A read that fails and says nothing of the record: none is written over, one that isn't there is.
    host.away = true
    const before = structuredClone(held(first.rkey))
    await store.answerOccurrence(first.rkey, T('sleep'))
    await store.flush()
    ok(JSON.stringify(held(first.rkey)) === JSON.stringify(before) && ops.size === 1, 'a record that couldn’t be read is never written over: the answer waits')
    const second = await store.startOccurrence('evening', TODAY, 2)
    await until(() => held(second.rkey))
    ok(!!held(second.rkey), 'one that isn’t there is written')
    host.away = false
    await store.flush()
    ok(held(first.rkey).answered.includes(T('sleep')) && held(first.rkey).answered.length === 6 + n && !ops.size, '…and it goes, merged, once the host answers')

    // A host that gives no cid takes the put as it always did.
    host.blind = true
    host.puts.length = 0
    await store.finishOccurrence(first.rkey)
    await drained()
    ok(host.puts.length === 1 && !('swapRecord' in host.puts[0]) && !!held(first.rkey).finishedAt, 'a read with no cid: a put that names none')
    eq(globalThis.__occToasts, [], 'nothing was said to be lost')
  } finally {
    store.resetTrackers()
    for (const [k, d] of saved) if (d) Object.defineProperty(globalThis, k, d)
    else delete globalThis[k]
  }
} else console.log('two devices at the same moment  (skipped: esbuild is not installed)')

if (failures) {
  console.error(`\n${failures} of ${checks} checks failed`)
  process.exit(1)
}
console.log(`\nAll ${checks} checks passed`)
