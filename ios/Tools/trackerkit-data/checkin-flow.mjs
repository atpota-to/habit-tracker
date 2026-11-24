// F-checkin-flow (04 §5.4; unit 2h2): what the web's own checkinFlow.js
// answers, so CheckinFlow is checked against the JS row by row.
//
//   js-checkin-flow-numbers.json      a drawn pool of trackers of every
//                                     substrate and input method, each with
//                                     entries around 18 October 2026, and
//                                     what each reads as: its card, words,
//                                     quick picks, week, meta, rows and
//                                     answers
//   js-checkin-flow-words.json        the words that need no tracker: days
//                                     in en-US and en-GB, hints, keys,
//                                     the summary's words, prompts, clocks
//                                     and the rows of a workout
//   js-checkin-flow-occurrences.json  resolveOccurrence, sequenceFor,
//                                     summaryOccurrence, occurrenceEntries,
//                                     claimedOn and answerReading over the
//                                     preview account's variants (read from
//                                     the preview-*.json files), with check-
//                                     ins, records and a game added
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock: every moment is built from a day and a clock in London.
//
// How values are spelled:
// - a number is itself when it is a whole number (not -0), else the 16 hex
//   digits of its bits (`num`);
// - a moment is whole milliseconds since 1970;
// - an entry a result names is its index in the list the case was handed
//   (the JS hands back the very object), a record its rkey.
// The suite that reads these is CheckinFlowTests (JSCheckinFlowFixture.swift).

const TODAY = '2026-10-18'
const DID = 'did:plc:test'
const NS = 'to.atpota.tracker'

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  const some = (list, k) => {
    const chosen = new Set()
    while (chosen.size < Math.min(k, list.length)) chosen.add(int(0, list.length - 1))
    return [...chosen].sort((a, b) => a - b).map((i) => list[i])
  }
  return { next, int, pick, some, chance: (p) => next() < p }
}

// How much is drawn. The committed files are one helping; `build` below
// can be asked for more from other seeds (a larger run, not committed).
const ONCE = { times: 1, seed: 0 }

const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))

// A number as the fixtures spell it: itself when it is a whole number JSON
// holds exactly, else its bits.
function num(x) {
  if (x === null || x === undefined) return null
  if (Number.isSafeInteger(x) && !Object.is(x, -0)) return x
  const view = new DataView(new ArrayBuffer(8))
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`checkinFlow.js exports ${name}, which checkin-flow.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`checkinFlow.js no longer exports ${name}`)
}

const READ = [
  'CARD_KINDS', 'APPENDING_KINDS', 'cardKindFor', 'vocabularyOf', 'categoriesOf', 'ratingOptions', 'ratingWord', 'isWorkout', 'questionFor',
  'noLabelFor', 'takesNote', 'hintFor', 'keysLine', 'footHintFor', 'weekdayName', 'longDate', 'dayWord', 'sameAsTitle', 'queueTitle',
  'dayEntry', 'occurrenceEntries', 'clockSessionFor', 'clockOnCard', 'gameSessionOn', 'claimedOn', 'sessionTimesFor', 'realValue', 'stepFor',
  'weeklySumGoal', 'dailyTarget', 'weekSum', 'amountPicks', 'countPicks', 'amountStart', 'rowDetail', 'sessionRows', 'lastSessionBefore',
  'sameRows', 'rowChanges', 'cardMeta', 'runOfDays', 'weekSeries', 'lastNoteBefore', 'noteTitle', 'ratingWeekNote', 'answerReading',
  'sequenceFor', 'resolveOccurrence', 'summaryOccurrence', 'numberWord', 'summaryLine', 'challengePeriodWords', 'raceRank', 'raceTitle',
  'laterWords', 'privacySentence', 'streakWords',
]

/* ---- days and moments, in London -------------------------------------------- */

const pad = (n) => String(n).padStart(2, '0')
const utcDay = (day, n) => {
  const [y, m, d] = day.split('-').map(Number)
  return new Date(Date.UTC(y, m - 1, d + n, 12)).toISOString().slice(0, 10)
}
const at = (day, hm) => {
  const [y, mo, d] = day.split('-').map(Number)
  const [h, m] = hm.split(':').map(Number)
  return new Date(y, mo - 1, d, h, m)
}

/* ---- drawn trackers and entries ---------------------------------------------- */

const NAMES = ['Run', 'Water', 'Mood', 'Sleep', 'BJJ', 'Garmin', 'Strength', 'Yoga', 'Garden log', 'Reading', 'Kitchen reno', 'Chess', ' Swim ',
  '', '  ', 'élan', 'Élan', '🏃 Run', 'iPad time', 'A', 'Ab', 'TODAY', 'Today run', 'x']
const PROMPTS = ['How far did you run?', 'Today, how did it go?', 'Did you run today? TODAY!', 'Anything from the garden today?',
  'todayish today_ today2 (today) Today', '  ', '', 'toDay?', 'today', 'Was today good?', 'Heute today, ще today']
const UNITS = ['km', 'glasses', ' hours ', '', 'kg', '  ', 'steps', 'mins']
const VOCAB = [[' Soup ', 'Salad', 'Soup', ''], ['Calm', 'Busy'], [], ['', ' '], [null, 5, 'Five', '5'], ['é', 'é', 'é'], 'x']
const CATEGORIES = [['Fiction', 'Non-fiction'], [' Fiction ', 'Fiction', ''], [], ['Work', null, 7], undefined]
const RATINGS = [
  { min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] }, { min: 0, max: 20 }, { min: 3, max: 2 }, {}, { min: 1, max: 10, labels: ['', 'Two'] },
  { min: '2', max: '6', labels: ['a', 'b', 'c'] }, { min: null, max: 4 }, { min: -2, max: 2, labels: ['--', '-', '0', '+', '++'] }, { min: 1.7, max: 4.2 }, 'stars',
]

function drawGoal(r) {
  switch (r.int(0, 9)) {
    case 0: return undefined
    case 1: return { type: 'reach', aggregation: 'sum', targetValue: r.pick([200, 50, 20, 0, 7, 155]), period: 'week', scope: 'current', cadence: { frequency: 'weekly' } }
    case 2: return { type: 'reach', aggregation: 'sum', targetValue: r.pick([200, 30, 45]), cadence: { frequency: r.pick(['weekly', 'daily']) } }
    case 3: return { type: 'reach', aggregation: 'latest', targetValue: r.pick([8, 20, 6, 1, 35]), cadence: { frequency: 'daily' } }
    case 4: return { type: 'reach', aggregation: 'mean', targetValue: 40 }
    case 5: return { type: 'reach', aggregation: 'sum', targetValue: r.pick([100, null]), period: r.pick(['month', 'day', undefined]), cadence: { frequency: r.pick(['weekly', 'monthly']) } }
    case 6: return { type: 'streak', cadence: { frequency: r.pick(['weekly', 'daily']), timesPerPeriod: r.pick([3, 0, 2, '4', undefined, 2.5]) } }
    case 7: return { type: 'limit', targetValue: 3, cadence: { frequency: 'daily' } }
    case 8: return { type: 'reach', targetValue: r.pick([8, '12', 'x']) }
    default: return r.pick([{}, { type: null }, 'reach', []])
  }
}

function drawPresets(r) {
  if (r.chance(0.4)) return undefined
  if (r.chance(0.05)) return 'presets'
  const out = []
  for (let i = r.int(0, 5); i > 0; i--) {
    out.push(
      r.chance(0.08)
        ? r.pick([null, 5, 'x', { value: 'abc' }, { op: 'add', value: 10 }])
        : row({
            id: `p${i}`,
            label: r.chance(0.4) ? r.pick(['5 km', '10 km', 'A glass', '', 'Two']) : undefined,
            value: r.pick([50, 100, 59, 20, 10, 0, -5, 15, 141, 8, 6, '30', 1234567]),
            op: r.pick(['set', 'set', 'set', 'add', undefined]),
          }),
    )
  }
  return out
}

const FIELD_SETS = [
  [{ key: 'exercise', label: 'Exercise', type: 'text', required: true }, { key: 'sets', label: 'Sets', type: 'number', scale: 0 }, { key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }],
  [{ key: 'pose', type: 'choice', vocabulary: ['Tree', 'Crow'] }, { key: 'minutes', type: 'duration' }, { key: 'felt', type: 'rating', min: 1, max: 5 }],
  [{ key: 'Sets', type: 'number' }, { key: 'note', type: 'text' }, { key: 'done', type: 'toggle' }],
  [{ key: 'distance', type: 'number', unit: 'km', scale: 2 }, { key: 'route', type: 'text' }],
  [{ key: 'REPS', type: 'number' }],
  [],
]

// Every kind of card in turn, so each is drawn several times.
const SUBSTRATE_CYCLE = ['number', 'number', 'list', 'number', 'time', 'dataset', 'number', 'list', 'number', 'game', 'number', 'project', 'time', 'dataset', 'number', 'hologram']
const INPUT_CYCLE = ['rating', 'toggle', 'counter', 'value', 'counter', 'toggle', 'value', 'timer', 'rating', 'counter', undefined, 'choice']
const LIST_CYCLE = ['choice', 'note', 'choice', 'composer', undefined]

function drawTracker(r, i) {
  const substrate = SUBSTRATE_CYCLE[i % SUBSTRATE_CYCLE.length]
  const name = r.chance(0.9) ? r.pick(NAMES) : r.pick([undefined, 7, null])
  const v = { name }
  if (substrate === 'number') {
    v.inputMethod = INPUT_CYCLE[Math.floor(i / 2) % INPUT_CYCLE.length]
    v.scale = r.pick([0, 0, 0, 1, 1, 2, 3, 6, 9, -1, undefined])
    if (r.chance(0.6)) v.unit = r.pick(UNITS)
    if (v.inputMethod === 'rating' || r.chance(0.1)) v.rating = r.pick(RATINGS)
    v.presets = drawPresets(r)
    // An amount with a weekly sum is the card with the most to it (D2b).
    const amount = !['rating', 'toggle', 'counter'].includes(v.inputMethod)
    v.goal = amount && r.chance(0.5) ? { type: 'reach', aggregation: 'sum', targetValue: r.pick([200, 50, 20, 7, 155, 1000]), period: 'week', scope: 'current', cadence: { frequency: 'weekly' } } : drawGoal(r)
    if (r.chance(0.2)) v.entry = { step: r.pick([2, 0.5, 0, -1, '3', 5]) }
  } else if (substrate === 'time') {
    v.inputMethod = 'clock'
    v.categories = r.pick(CATEGORIES)
    v.goal = r.chance(0.3) ? drawGoal(r) : undefined
  } else if (substrate === 'list') {
    v.inputMethod = LIST_CYCLE[Math.floor(i / 2) % LIST_CYCLE.length]
    v.vocabulary = r.pick(VOCAB)
  } else if (substrate === 'dataset') {
    v.inputMethod = 'form'
    v.fields = r.pick(FIELD_SETS)
    v.goal = r.chance(0.5) ? r.pick([{ type: 'streak', basis: 'count', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }, drawGoal(r)]) : undefined
  } else if (substrate === 'project') {
    // Not a string: cardMeta throws on one (`ms.filter`), which has no answer to compare.
    v.milestones = r.pick([[{ id: 'a', title: 'Demo', done: true }, { id: 'b', title: 'Electrics' }, { id: 'c', done: 1 }], [], [{ done: false }], { done: true }, [null, { done: true }]])
  }
  if (r.chance(0.4)) v.prompt = r.pick(PROMPTS)
  v.visibility = r.pick(['public', 'unlisted', undefined])
  const rkey = `t${i}`
  return { substrate, uri: `at://${DID}/${NS}.${substrate}/${rkey}`, rkey, value: row(v) }
}

const DAYS = ['2026-10-05', '2026-10-09', '2026-10-11', '2026-10-12', '2026-10-13', '2026-10-14', '2026-10-15', '2026-10-16', '2026-10-17', '2026-10-18', '2026-10-19']

function drawEntries(r, t, i) {
  const out = []
  const n = r.int(0, 11)
  for (let k = 0; k < n; k++) {
    const date = r.chance(0.04) ? r.pick([undefined, '', 'x', '2026-10-18T12:00']) : r.pick(DAYS)
    const v = { tracker: t.uri, date }
    const s = t.substrate
    if (s === 'number' || s === 'hologram') {
      v.value = r.chance(0.92) ? r.pick([0, 1, 1, 3, 4, 5, 8, 50, 59, 61, 75, 80, 714, 715, -2, 2]) : r.pick([undefined, null, '5', 'x', 2.5])
    } else if (s === 'time') {
      v.value = r.pick([1500, 3960, 1800, 0, 59, 3600, 2220])
      v.startedAt = typeof date === 'string' && date.length === 10 && date !== 'x' ? at(date, r.pick(['07:00', '20:31', '20:40', '21:00', '12:00'])).toISOString() : 'nope'
      if (r.chance(0.6)) v.choice = r.pick(['Fiction', ' Non-fiction ', '', 'Work'])
    } else if (s === 'list') {
      v.value = 1
      if (r.chance(0.7)) v.note = r.pick(['Staked tomatoes along the south fence before the rain', 'Beans up.', '  ', '  Long day,\n good   dinner with Sam.  ', 'x'.repeat(30), 'a 🍅 tomato and then some more words', ''])
      if (r.chance(0.2)) v.title = r.pick(['Planting', '', 'A very long title that goes on and on'])
      if (r.chance(0.4)) v.choice = r.pick(['Soup', ' Salad ', ''])
    } else if (s === 'dataset') {
      const fields = t.value.fields || []
      v.fields = fields.filter(() => r.chance(0.85)).map((f) => {
        if (f.type === 'text') return { key: f.key, text: r.pick(['Squat', 'Bench', ' Deadlift ', '']) }
        if (f.type === 'choice') return { key: f.key, choice: r.pick(['Tree', 'Crow']) }
        if (f.type === 'toggle') return { key: f.key, value: r.pick([0, 1]) }
        return { key: f.key, value: r.pick([5, 3, 800, 550, 600, 12, 0]) }
      })
      if (r.chance(0.1)) v.fields.push({ key: 'sets', value: 9 })
    } else if (s === 'game') {
      v.value = r.pick([12, 0, 5])
    }
    v.createdAt = typeof date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(date) ? at(date, `${pad(8 + (k % 12))}:${pad(k)}`).toISOString() : '2026-10-18T09:00:00.000Z'
    out.push(row({ rkey: r.chance(0.05) ? undefined : `e${i}-${k}`, value: row(v) }))
  }
  return out
}

/* ---- js-checkin-flow-numbers.json ----------------------------------------------- */

const PROBES = ['2026-10-18', '2026-10-14', '2026-10-19', '2026-10-12', 'x']
const QUESTION_DAYS = [null, 'today', 'yesterday', 'Thursday', '12 October', '', 'on Friday']

async function numbersFixture(load, fail, { times, seed } = ONCE) {
  const F = await load('src/utils/checkinFlow.js')
  readsAll(fail, F, READ)
  const r = random(0x2b2 + seed)
  const trackers = []
  const entries = []
  for (let i = 0; i < 30 * times; i++) {
    const t = drawTracker(r, i)
    trackers.push(t)
    entries.push(drawEntries(r, t, i))
  }
  // And the cards whose picks a draw seldom reaches: a counter's target
  // either side of a step (a quarter of it ending in .5), and an amount
  // with more than three picks around the one that reaches its week.
  const fixed = (i, value, list) => {
    const rkey = `f${i}`
    trackers.push({ substrate: 'number', uri: `at://${DID}/${NS}.number/${rkey}`, rkey, value })
    entries.push(list.map(([date, v], k) => ({ rkey: `${rkey}-${k}`, value: { tracker: `at://${DID}/${NS}.number/${rkey}`, date, value: v, createdAt: at(date, '09:00').toISOString() } })))
  }
  ;[[6, undefined], [7, 2], [1, undefined], [35, 5], [3, 0.5], [10, 3], [2, 4], [18, undefined]].forEach(([target, step], k) => {
    fixed(k, row({ name: 'Glasses', inputMethod: 'counter', scale: 0, goal: { type: 'reach', aggregation: 'latest', targetValue: target, cadence: { frequency: 'daily' } }, entry: step === undefined ? undefined : { step } }), [])
  })
  const many = [10, 20, 30, 40, 50, 60, 80].map((v, k) => ({ id: `m${k}`, value: v, op: 'set' }))
  ;[[200, [['2026-10-13', 120], ['2026-10-15', 45]]], [200, [['2026-10-13', 190]]], [200, []], [200, [['2026-10-12', 120], ['2026-10-14', 10]]], [100, [['2026-10-16', 96]]]].forEach(([target, list], k) => {
    fixed(8 + k, { name: 'Ride', inputMethod: 'value', unit: 'km', scale: 1, presets: many, goal: { type: 'reach', aggregation: 'sum', targetValue: target, period: 'week', cadence: { frequency: 'weekly' } } }, list)
  })
  const index = (list, e) => (e == null ? null : list.indexOf(e))
  const statics = trackers.map((t) => {
    const kind = F.cardKindFor(t)
    const other = r.pick(F.CARD_KINDS)
    return {
      kind,
      vocabulary: F.vocabularyOf(t),
      categories: F.categoriesOf(t),
      rating: F.ratingOptions(t).map((o) => [o.value, o.label]),
      ratingWords: [0, 1, 2.5, 3, 4.49, 5, 9, -1, 1234.5678].map((x) => [num(x), F.ratingWord(t, x)]),
      workout: F.isWorkout(t),
      step: num(F.stepFor(t)),
      weekly: num(F.weeklySumGoal(t)?.target ?? null),
      daily: num(F.dailyTarget(t)),
      countPicks: F.countPicks(t).map((p) => [num(p.value), p.label, p.sub ?? null]),
      real: entries[trackers.indexOf(t)].map((e) => num(F.realValue(t, e))),
      questions: [...QUESTION_DAYS.map((d) => [null, d, F.questionFor(t, undefined, { day: d })]), [other, 'yesterday', F.questionFor(t, other, { day: 'yesterday' })], [other, null, F.questionFor(t, other)]],
      noLabels: [...QUESTION_DAYS.map((d) => [null, d, F.noLabelFor(t, undefined, { day: d })]), [other, 'Thursday', F.noLabelFor(t, other, { day: 'Thursday' })]],
      footHints: [0, 1, 2].map((rows) => [kind, rows, F.footHintFor(kind, t, { rows })]).concat([[other, 2, F.footHintFor(other, t, { rows: 2 })]]),
    }
  })
  const days = []
  trackers.forEach((t, ti) => {
    const es = entries[ti]
    const kind = F.cardKindFor(t)
    for (const date of PROBES) {
      const other = r.pick(F.CARD_KINDS)
      const series = [null, r.pick([TODAY, '2026-10-19', date])].map((today) => {
        const s = F.weekSeries(t, es, date, { today })
        return [today, { labels: s.labels, longLabels: s.longLabels, values: s.values.map(num), todayIndex: s.todayIndex, todayEmpty: s.todayEmpty, beforeWord: s.beforeWord }, F.ratingWeekNote(t, s)]
      })
      const last = F.lastSessionBefore(es, date)
      const exclude = last ? last.rows.slice(0, 1).map((e) => e.rkey).filter(Boolean) : []
      const lastEx = F.lastSessionBefore(es, date, { exclude })
      const note = F.lastNoteBefore(es, date)
      days.push({
        t: ti,
        date,
        amountPicks: F.amountPicks(t, es, date).map((p) => [num(p.value), p.label, p.sub ?? null]),
        amountStart: num(F.amountStart(t, es, date)),
        weekSum: num(F.weekSum(t, es, date)),
        weekSumEx: num(F.weekSum(t, es, date, { excludeDate: date })),
        weekSumEx17: num(F.weekSum(t, es, date, { excludeDate: '2026-10-17' })),
        meta: [[kind, F.cardMeta(t, kind, es, date)], [other, F.cardMeta(t, other, es, date)]],
        run: F.runOfDays(es, date),
        series,
        lastNote: note ? [note.text, note.date] : null,
        noteTitle: note ? F.noteTitle(note.date, date) : null,
        lastSession: last ? [last.date, last.rows.map((e) => index(es, e))] : null,
        lastSessionEx: lastEx ? [exclude, lastEx.date, lastEx.rows.map((e) => index(es, e))] : [exclude, null],
        dayEntry: index(es, F.dayEntry(es, date)),
        game: index(es, F.gameSessionOn(es, date)),
        gameEx: [es.slice(-1).map((e) => e.rkey).filter(Boolean), index(es, F.gameSessionOn(es, date, { exclude: es.slice(-1).map((e) => e.rkey).filter(Boolean) }))],
        rows: F.sessionRows(t, es.filter((e) => e.value.date === date)).map((x) => [x.id, x.name, x.detail]),
      })
    }
  })
  const answers = []
  trackers.forEach((t, ti) => {
    const es = entries[ti]
    const kinds = [F.cardKindFor(t), r.pick(F.CARD_KINDS)]
    for (let k = 0; k < 9; k++) {
      const kind = kinds[k % 2]
      const status = r.pick(['answered', 'answered', 'answered', 'logged', 'skipped', 'later', 'ask'])
      const pickDate = r.pick([TODAY, '2026-10-17', '2026-10-15', '2026-10-19', null])
      const today = r.pick([TODAY, TODAY, '2026-10-19', null, pickDate])
      const mine = es.filter((e) => e.value.date === pickDate)
      const chosen = r.chance(0.2) ? r.some(es, r.int(0, 3)) : mine
      const previous = kind === 'workout' && r.chance(0.8) ? F.lastSessionBefore(es, pickDate || TODAY, { exclude: chosen.map((e) => e.rkey) }) : null
      const running = r.chance(0.25)
      const answer = row({ status, entries: chosen, allEntries: es, previous, running, date: pickDate ?? undefined, today: today ?? undefined })
      const got = F.answerReading(t, kind, answer)
      answers.push({
        t: ti, kind, status, entries: chosen.map((e) => index(es, e)), previous: previous ? [previous.date, previous.rows.map((e) => index(es, e))] : null,
        running, date: pickDate, today, r: [got.strip, got.value, got.extra],
      })
    }
  })
  return { zone: process.env.TZ, today: TODAY, trackers, entries, statics, days, answers }
}

/* ---- js-checkin-flow-words.json -------------------------------------------------- */

async function wordsFixture(load, fail, { times, seed } = ONCE) {
  const F = await load('src/utils/checkinFlow.js')
  const C = await load('src/utils/checkin.js')
  const r = random(0x2b3 + seed)
  const DAY_TEXTS = ['2026-10-18', '2026-10-17', '2026-10-16', '2026-10-15', '2026-10-13', '2026-10-12', '2026-10-11', '2026-10-01', '2026-10-19', '2026-10-20',
    '2025-12-31', '2026-03-29', '2026-10-25', '2026-02-30', 'x', '', null, '2026-1-5', '2026-10-18T12:00']
  const TODAYS = ['2026-10-18', '2026-10-19', '2026-01-02', '2026-03-30', null, 'x']
  const dayWords = []
  for (const locale of ['en-US', 'en-GB']) {
    for (const day of DAY_TEXTS) {
      for (const today of TODAYS) dayWords.push([day, today, locale, F.dayWord(day, today, locale), F.sameAsTitle(day, today, locale), F.noteTitle(day, today, locale)])
    }
  }
  const dates = []
  for (const locale of ['en-US', 'en-GB']) for (const day of DAY_TEXTS) dates.push([day, locale, F.weekdayName(day, locale), F.longDate(day, locale)])
  const moments = [at(TODAY, '07:00'), at(TODAY, '11:59'), at(TODAY, '12:00'), at(TODAY, '16:59'), at(TODAY, '17:00'), at(TODAY, '20:20'), at(TODAY, '00:00'), at('2026-10-19', '07:30'), null]
  const queueTitles = []
  for (const day of ['2026-10-18', '2026-10-17', '2026-10-16', '2026-10-19', 'x', null]) {
    for (const today of ['2026-10-18', '2026-10-19', null]) for (const now of moments) queueTitles.push([day, today, now ? now.getTime() : null, F.queueTitle(day, today, now)])
  }
  const hints = []
  for (const kind of [...F.CARD_KINDS]) {
    for (const layout of ['phone', 'desktop']) for (const dayLabel of [null, '', 'Sunday', 'yesterday']) hints.push([kind, layout === 'desktop', dayLabel, F.hintFor(kind, { layout, dayLabel })])
  }
  const keys = []
  for (const rating of [0, 1, 5, 9, 10, 12, -1]) {
    for (const note of [true, false]) for (const reviewing of [false, true]) for (const later of [true, false]) keys.push([rating, note, reviewing, later, F.keysLine({ rating, note, reviewing, later })])
  }
  const numberWords = [0, 1, 5, 10, 11, 12, -1, -0.5, 2.9, 10.7, 100, 1e21, NaN, 0.4].map((n) => [num(n), F.numberWord(n)])
  const summaryLines = []
  for (let i = 0; i < 60 * times; i++) {
    const p = { answered: r.pick([0, 0, 1, 2, 5, 11, -1]), skipped: r.pick([0, 0, 1, 3]), later: r.pick([0, 1, 2]), open: r.pick([0, 0, 4, 10]) }
    const desktop = r.chance(0.3)
    summaryLines.push([p.answered, p.skipped, p.later, p.open, desktop, F.summaryLine(p, { layout: desktop ? 'desktop' : 'phone' })])
  }
  const periods = []
  const STAMPS = ['2026-10-01T12:00:00.000Z', '2026-10-31T12:00:00.000Z', '2026-10-20', '2026-11-20', '2026-02-01', '2026-02-28', '2026-13-01', '2026-10', 'x', '', null, '20261001', '2026-10-01T00:00:00+14:00']
  for (const locale of ['en-US', 'en-GB']) for (const a of STAMPS) for (const b of [a, '2026-10-31T12:00:00.000Z', '2026-02-14', null]) periods.push([a, b, locale, F.challengePeriodWords(a, b, locale)])
  const races = []
  for (let i = 0; i < 30 * times; i++) {
    const board = Array.from({ length: r.int(0, 4) }, () => [r.pick([1, 2, 3, 1, null, 0, -1, 11]), r.chance(0.3)])
    races.push([board, F.raceRank(board.map(([rank, you]) => row({ rank: rank ?? undefined, you })))])
  }
  const raceTitles = []
  for (const name of ['Autumn kilometres', '', '  ', null, ' Spaced ']) for (const rank of [1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 112, 0, -2, null]) raceTitles.push([name, rank, F.raceTitle(name, rank)])
  const SCHEDULES = [{ kind: 'times', count: 1 }, { kind: 'anytime' }, { kind: 'count', count: 2, period: 'week' }, { kind: 'count', count: 3, period: 'day' }, { kind: 'count', count: 1, period: 'week' },
    { kind: 'count', count: 3, period: 'week' }, { kind: 'random', count: 3 }, { kind: 'hourly' }, {}, null, { kind: 'count', count: 24 }, { kind: 'count', count: 30, period: 'week' }, { kind: 'count', period: 'month', count: 2 }]
  const laterWords = SCHEDULES.map((s) => [s, F.laterWords(s ? { schedule: s } : null)])
  const streaks = []
  for (const s of SCHEDULES) for (const length of [0, 1, 2, 24, -1]) for (const unit of ['day', 'week']) streaks.push([s, length, unit, F.streakWords(s ? { schedule: s } : null, { length, unit })])
  const VIS = ['public', 'unlisted', undefined, 'space', 'PUBLIC']
  const privacy = []
  for (let i = 0; i < 70 * times; i++) {
    const list = Array.from({ length: r.int(0, 6) }, () => [r.pick(['Water', 'Mood', 'Weight', ' Run ', '', 'Stretch', null]), r.pick(VIS)])
    const trackers = list.map(([name, visibility]) => ({ substrate: 'number', uri: `at://${DID}/${NS}.number/p`, rkey: 'p', value: row({ name: name ?? undefined, visibility }) }))
    privacy.push([list.map(([n, v]) => [n, v ?? null]), F.privacySentence(trackers)])
  }
  // Clocks and catch-up times.
  const sessionTimes = []
  const STARTS = [null, at(TODAY, '20:31').toISOString(), at('2026-10-19', '07:30').toISOString(), at('2026-10-17', '20:00').toISOString(), 'nope', '2026-10-18T20:31', at(TODAY, '00:10').toISOString()]
  const NOWS = [at(TODAY, '21:30'), at('2026-10-19', '07:30'), at(TODAY, '00:20'), at('2026-10-20', '12:00'), at('2026-10-25', '01:30'), at('2026-03-29', '03:00')]
  for (const date of [TODAY, '2026-10-17', '2026-10-19', '2026-10-25', '2026-03-29', 'x']) {
    for (const seconds of [1800, 0, 0.4, 0.5, 59.5, 23 * 3600, 86400, 90000, -60, NaN]) {
      for (let k = 0; k < 2; k++) {
        const now = r.pick(NOWS)
        const startedAt = r.pick(STARTS)
        const t = F.sessionTimesFor(date, seconds, { now, startedAt })
        sessionTimes.push([date, num(seconds), now.getTime(), startedAt, t ? [t.startedAt.getTime(), t.endedAt.getTime()] : null])
      }
    }
  }
  const URI = `at://${DID}/${NS}.time/reading`
  const clockOnCard = []
  const CLOCK_STARTS = [at(TODAY, '20:40'), at('2026-10-19', '06:48'), at(TODAY, '23:50'), at('2026-10-17', '23:59'), at('2026-10-25', '00:30'), at('2026-10-25', '01:30')]
  for (const start of [...CLOCK_STARTS.map((d) => d.toISOString()), 'nope', '', '2026-10-18T20:40']) {
    for (const uri of [URI, `at://${DID}/${NS}.time/other`, null, '']) {
      for (const date of [TODAY, '2026-10-19', '2026-10-17', '2026-10-25', null, 'x']) {
        const running = { trackerUri: URI, startedAt: start, category: 'Fiction', note: null }
        clockOnCard.push([start, uri, date, F.clockOnCard(running, uri, date)])
      }
    }
  }
  clockOnCard.push([null, URI, TODAY, F.clockOnCard(null, URI, TODAY)])
  // A clock answer's session: readable occurrences only (the port takes a read one).
  const clockSessions = []
  for (let i = 0; i < 60 * times; i++) {
    const date = r.pick([TODAY, '2026-10-17'])
    const started = r.pick([at(date, '20:31').toISOString(), at(date, '20:00').toISOString(), 'nope', undefined, '2026-10-18T20:31'])
    const pool = Array.from({ length: r.int(0, 5) }, (_, k) => row({
      rkey: r.chance(0.1) ? undefined : `s${k}`,
      value: row({ date: r.pick([date, date, '2026-10-19']), startedAt: r.pick([at(date, '20:30').toISOString(), at(date, '20:29').toISOString(), new Date(at(date, '20:30').getTime() - 60001).toISOString(), at(date, '21:00').toISOString(), at(date, '19:00').toISOString(), 'nope', undefined]), value: 600 }),
    }))
    const listed = pool.filter(() => r.chance(0.2)).map((e) => `at://${DID}/${NS}.entry/${e.rkey}`)
    const rkey = `ev-${date}-1`
    const record = { uri: `at://${DID}/${NS}.checkin/${rkey}`, rkey, value: row({ checkin: 'ev', date, n: 1, answered: [], entries: listed, startedAt: started }) }
    const occ = C.readOccurrence(record)
    if (!occ) fail('a clock-session record is not readable')
    const got = F.clockSessionFor(record, pool)
    clockSessions.push([record, pool, got ? pool.indexOf(got) : null])
  }
  // A workout's rows.
  const fields = FIELD_SETS[0]
  const squat = { rkey: 'r1', value: { date: TODAY, fields: [{ key: 'exercise', text: 'Squat' }, { key: 'sets', value: 5 }, { key: 'reps', value: 5 }, { key: 'weight', value: 800 }] } }
  const details = []
  for (let i = 0; i < 60 * times; i++) {
    const fs = r.pick(FIELD_SETS)
    const entry = { rkey: 'd', value: { fields: [...fs.filter(() => r.chance(0.8)).map((f) => (f.type === 'text' ? { key: f.key, text: r.pick(['Squat', '', ' x ']) } : f.type === 'choice' ? { key: f.key, choice: 'Tree' } : { key: f.key, value: r.pick([5, 0, 800, null, 1]) })), ...(r.chance(0.2) ? [{ key: fs[0]?.key, value: 9 }] : [])] } }
    const skipKey = r.pick([null, fs[0]?.key ?? null, 'weight', 'nope'])
    details.push([fs, entry.value.fields, skipKey, F.rowDetail(fs, entry, { skipKey })])
  }
  details.push([fields, squat.value.fields, null, F.rowDetail(fields, squat)])
  const sameRows = []
  const ROW_POOL = [
    [{ key: 'exercise', text: 'Squat' }, { key: 'weight', value: 800 }], [{ key: 'weight', value: 800 }, { key: 'exercise', text: 'Squat' }],
    [{ key: 'exercise', text: 'Squat' }, { key: 'weight', value: 600 }], [{ key: 'exercise', text: 'Squat' }, { key: 'weight', value: 800, unit: 'kg' }],
    [{ key: 'exercise', text: 'Squat' }, { key: 'weight', value: null }], [{ key: 'exercise', text: 'Squat' }], [],
    [{ key: 'b', value: 1 }, { key: 'B', value: 2 }, { key: 'a', choice: 'x' }], [{ key: 'B', value: 2 }, { key: 'a', choice: 'x' }, { key: 'b', value: 1 }],
    [{ value: 1 }, { key: null, value: 2 }], [{ key: null, value: 2 }, { value: 1 }], [{ key: 'é', value: 1 }], [{ key: 'é', value: 1 }],
    [{ key: 'w', value: 1.5 }], [{ key: 'w', value: 1.50 }], [{ key: 'w', value: '1.5' }], [{ key: 'w', text: 'Squat', choice: 'Squat' }], [{ key: 'w', value: { b: 1, a: 2 } }],
  ]
  for (let i = 0; i < 80 * times; i++) {
    const a = Array.from({ length: r.int(0, 3) }, (_, k) => ({ rkey: `a${k}`, value: { fields: r.pick(ROW_POOL) } }))
    const b = r.chance(0.4) ? a.map((e, k) => ({ rkey: `b${k}`, value: { fields: e.value.fields } })) : Array.from({ length: r.int(0, 3) }, (_, k) => ({ rkey: `b${k}`, value: { fields: r.pick(ROW_POOL) } }))
    sameRows.push([a.map((e) => e.value.fields), b.map((e) => e.value.fields), F.sameRows(a, b)])
  }
  const rowChanges = []
  for (let i = 0; i < 50 * times; i++) {
    const es = Array.from({ length: r.int(0, 4) }, (_, k) => ({ rkey: `c${k}`, value: { fields: r.pick(ROW_POOL) } }))
    const rows = Array.from({ length: r.int(0, 4) }, (_, k) => (k < es.length && r.chance(0.5) ? es[k].value.fields : r.pick(ROW_POOL)))
    const c = F.rowChanges(es, rows)
    rowChanges.push([es.map((e) => e.value.fields), rows, { keep: c.keep.map((e) => es.indexOf(e)), edit: c.edit.map((x) => [es.indexOf(x.entry), rows.indexOf(x.fields)]), add: c.add.length, remove: c.remove.map((e) => es.indexOf(e)) }])
  }
  return { zone: process.env.TZ, dayWords, dates, queueTitles, hints, keys, numberWords, summaryLines, periods, races, raceTitles, laterWords, streaks, privacy, sessionTimes, clockOnCard, clockSessions, details, sameRows, rowChanges, takesNote: F.CARD_KINDS.map((k) => [k, F.takesNote(k)]), cardKinds: F.CARD_KINDS, appending: F.APPENDING_KINDS }
}

/* ---- js-checkin-flow-occurrences.json ---------------------------------------- */

// The preview files the account is read from, as preview.mjs writes them.
const SOURCES = [
  ['preview-london-2026-10-18T2020', '2026-10-18T20:20', 'artboard'],
  ['preview-london-2026-10-18T2020', '2026-10-18T20:20', 'evening:2'],
  ['preview-london-2026-10-18T2020', '2026-10-18T20:20', 'random-due'],
  ['preview-london-2026-10-18T2020', '2026-10-18T20:20', 'count'],
  ['preview-london-2026-10-18T2020', '2026-10-18T20:20', 'no-checkins'],
  ['preview-london-2026-10-18T2040', '2026-10-18T20:40', 'evening:3'],
  ['preview-london-2026-10-18T2114', '2026-10-18T21:14', 'evening:done'],
]

// The account a source is: the snapshot's own, then `extra` added.
function accountOf(f, extra) {
  const s = f.snapshot
  const trackers = [...s.trackers, ...extra.trackers]
  const entriesByTracker = { ...s.entriesByTracker, ...extra.entries }
  const records = [...s.checkinRecords, ...extra.records]
  const checkins = [...(s.checkins?.value?.checkins || []), ...extra.checkins]
  const devices = { ...f.device.settings, ...extra.devices }
  const later = { ...f.device.later, ...extra.later }
  return { trackers, entriesByTracker, records, checkins, devices, later, pausedUntil: s.checkins?.value?.pausedUntil, pauses: s.checkins?.value?.pauses }
}

// What every source gets added: check-ins of the kinds the variants lack
// (anytime, a daily count, two times a day, a live random one, a game),
// a game tracker with matches, records for those check-ins and Later lists.
function extraOf(r, base) {
  const uriOf = (name) => base.trackers.find((t) => t.value.name === name)?.uri
  const game = { substrate: 'game', uri: `at://${base.did}/${NS}.game/chess`, rkey: 'chess', value: { $type: `${NS}.game`, name: 'Chess', format: 'versus', visibility: 'public', createdAt: '2026-09-01T09:00:00.000Z' } }
  const space = `at://${base.did}/space/${NS}.space.personal/self/${base.did}/${NS}.number/secret`
  const gameEntries = ['2026-10-16', '2026-10-18', '2026-10-18', '2026-10-19'].map((date, k) => ({ uri: `at://${base.did}/${NS}.entry/g${k}`, rkey: `g${k}`, value: { $type: `${NS}.entry`, tracker: game.uri, trackerKind: 'game', date, value: 3, createdAt: at(date, '18:00').toISOString() } }))
  const checkins = [
    { id: 'anytime-mix', name: 'Whenever', trackers: [uriOf('Garden log'), uriOf('Reading'), game.uri], schedule: { kind: 'anytime' } },
    { id: 'count-day', name: 'Twice a day', trackers: [uriOf('Water'), uriOf('Weight'), uriOf('Water')], schedule: { kind: 'count', count: 2, period: 'day' } },
    { id: 'count-week', name: 'Three a week', trackers: [uriOf('Mood'), game.uri], schedule: { kind: 'count', count: 3, period: 'week' } },
    { id: 'two-times', name: 'Twice', trackers: [uriOf('Run'), uriOf('Strength'), uriOf('Stretch'), space], schedule: { kind: 'times', count: 2 } },
    { id: 'random-live', name: 'Sometimes', trackers: [uriOf('Mood'), 5, ''], schedule: { kind: 'random', count: 2 } },
    { id: 'games-only', name: 'Games', trackers: [game.uri], schedule: { kind: 'anytime' } },
    { id: 'paused-times', name: 'Paused', trackers: [uriOf('Meditate'), uriOf('Water')], schedule: { kind: 'times', count: 1 }, paused: true },
  ]
  const devices = { 'two-times': { times: ['07:00', '19:00'] }, 'random-live': { window: { from: '09:00', to: '21:00' } }, 'paused-times': { times: ['08:00'] } }
  const records = []
  const later = {}
  for (const c of checkins) {
    for (const date of ['2026-10-16', '2026-10-17', '2026-10-18', '2026-10-19']) {
      for (let n = 1; n <= 2; n++) {
        if (!r.chance(0.45)) continue
        const uris = c.trackers.filter((u) => typeof u === 'string' && u)
        const answered = uris.filter(() => r.chance(0.4))
        const skipped = uris.filter((u) => !answered.includes(u) && r.chance(0.3))
        const start = at(date, r.pick(['06:30', '07:10', '12:00', '19:10', '20:31', '22:45']))
        const finished = r.chance(0.6)
        const rkey = `${c.id}-${date}-${n}`
        records.push({ uri: `at://${base.did}/${NS}.checkin/${rkey}`, rkey, value: row({ $type: `${NS}.checkin`, checkin: c.id, date, n, answered, skipped, entries: answered.includes(game.uri) ? [gameEntries[1].uri] : undefined, startedAt: start.toISOString(), finishedAt: finished ? new Date(start.getTime() + 600000).toISOString() : undefined, createdAt: start.toISOString() }) })
        if (finished && r.chance(0.5)) later[`${c.id}|${date}`] = uris.filter((u) => !answered.includes(u) && !skipped.includes(u)).slice(0, 2)
      }
    }
  }
  return { trackers: [game], entries: { [game.uri]: gameEntries }, checkins, devices, records, later }
}

// The moments a check-in is opened at: around its slots, the catch-up's
// noon and midnights, on the four days around the artboards' Sunday.
const MOMENTS = ['2026-10-17', '2026-10-18', '2026-10-19', '2026-10-20'].flatMap((d) =>
  ['00:00', '06:59', '07:30', '11:59', '12:00', '12:30', '19:30', '20:20', '20:31', '22:30'].map((hm) => [d, hm]))

// The extra check-ins are asked on these sources only (they hold the same
// trackers; the variants differ in tonight's records and entries).
const EXTRA_ON = ['artboard', 'count', 'evening:done']

// Both occurrence files come from one run, made once per process and seed.
const occurrenceRuns = new Map()
const occurrenceRun = (load, fail, opts) => {
  const key = `${opts.times}|${opts.seed}`
  if (!occurrenceRuns.has(key)) occurrenceRuns.set(key, occurrenceRows(load, fail, opts))
  return occurrenceRuns.get(key)
}

async function occurrenceRows(load, fail, { seed } = ONCE) {
  const F = await load('src/utils/checkinFlow.js')
  const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
  const r = random(0x2b4 + seed)
  const state = (f) => JSON.stringify({ t: f.snapshot.trackers, e: f.snapshot.entriesByTracker, r: f.snapshot.checkinRecords, c: f.snapshot.checkins, d: f.device, k: f.snapshot.runningTimer })
  // The bench builds evening:3 and evening:done at 20:20; the files hold
  // them built at 20:40 and 21:14. The state is the same, or the vectors of
  // 04 §5.4 would not hold for the files.
  for (const v of ['evening:3', 'evening:done']) {
    const file = SOURCES.find((x) => x[2] === v)
    if (state(buildFixture(PREVIEW_DID, new Date('2026-10-18T20:20'), { variant: v })) !== state(buildFixture(PREVIEW_DID, new Date(file[1]), { variant: v }))) {
      fail(`${v} built at 20:20 is not the state ${file[0]}.json holds: CheckinFlowTests reads the bench's vectors off that file`)
    }
  }
  const first = buildFixture(PREVIEW_DID, new Date(SOURCES[0][1]), { variant: SOURCES[0][2] })
  const extra = extraOf(r, { did: first.did, trackers: first.snapshot.trackers })
  const sources = SOURCES.map(([file, , variant]) => ({ file, variant }))
  const resolves = []
  const sequences = []
  const summaries = []
  const occEntries = []
  const claims = []
  const answers = []
  SOURCES.forEach(([, built, variant], si) => {
    const f = buildFixture(PREVIEW_DID, new Date(built), { variant })
    const a = accountOf(f, EXTRA_ON.includes(variant) ? extra : { ...extra, checkins: [] })
    // A tracker by its place in the account's list; a URI that is no
    // tracker of it (a space's, junk) as it is.
    const ref = (uri) => {
      const i = a.trackers.findIndex((t) => t.uri === uri)
      return i >= 0 ? i : uri
    }
    const laterFor = (id, date) => a.later[`${id}|${date}`] || []
    a.checkins.forEach((c, ci) => {
      for (const [d, hm] of MOMENTS) {
        const now = at(d, hm)
        const paused = r.chance(0.08)
        const ctx = { device: a.devices[c.id] || null, records: a.records, trackers: a.trackers, entriesByTracker: a.entriesByTracker, laterFor, pausedUntil: paused ? '2026-10-19T08:00:00.000Z' : a.pausedUntil, pauses: a.pauses }
        const got = F.resolveOccurrence(c, now, ctx)
        const out = got.action === 'resume' ? [got.rkey, got.date, got.n] : got.action === 'start' ? [got.date, got.n] : got.action === 'summary' ? [got.rkey, got.date] : [got.next ? got.next.getTime() : null, !!got.logged]
        resolves.push([si, ci, now.getTime(), paused, got.action, ...out])
      }
      const own = a.records.filter((x) => x.value.checkin === c.id && x.value.date >= '2026-10-16')
      for (const rec of [null, ...own]) {
        for (const day of [rec?.value?.date ?? TODAY, r.pick([TODAY, '2026-10-19', 'x', null])]) {
          const uris = (Array.isArray(c.trackers) ? c.trackers : []).filter((u) => typeof u === 'string')
          const later = r.chance(0.5) ? [] : r.some(uris, r.int(1, 2))
          const order = r.chance(0.3) ? 'checkin' : 'flow'
          const seq = F.sequenceFor(c, rec, a.trackers, a.entriesByTracker, later, day, { order })
          sequences.push([si, ci, rec?.rkey ?? null, later.map(ref), day, order === 'checkin', seq.map((x) => [ref(x.uri), x.status, x.later])])
        }
      }
    })
    const ids = [...new Set([...a.checkins.map((c) => c.id), 'nope'])]
    for (const id of ids) for (const today of ['2026-10-17', TODAY, '2026-10-19', '2026-10-20']) summaries.push([si, id, today, F.summaryOccurrence(id, a.records, today)?.rkey ?? null])
    const recent = a.records.filter((x) => x.value.date >= '2026-10-16')
    for (const rec of recent) {
      const c = a.checkins.find((x) => x.id === rec.value.checkin)
      if (!c) continue
      claims.push([si, c.id, rec.value.date, rec.rkey, F.claimedOn(a.records, c.id, rec.value.date, { except: rec.rkey })])
      claims.push([si, c.id, rec.value.date, null, F.claimedOn(a.records, c.id, rec.value.date)])
      const seq = F.sequenceFor(c, rec, a.trackers, a.entriesByTracker, laterFor(c.id, rec.value.date), rec.value.date, { order: 'checkin' })
      for (const item of seq) {
        const t = item.tracker
        const es = a.entriesByTracker[t.uri] || []
        const mine = F.occurrenceEntries(rec, t, es)
        occEntries.push([si, rec.rkey, ref(t.uri), mine.map((e) => es.indexOf(e))])
        const kind = F.cardKindFor(t)
        for (const status of [item.status, r.pick(['skipped', 'later', 'answered'])]) {
          const today = r.pick([rec.value.date, TODAY, '2026-10-19'])
          const running = kind === 'time' && r.chance(0.5)
          const previous = kind === 'workout' ? F.lastSessionBefore(es, rec.value.date, { exclude: mine.map((e) => e.rkey) }) : null
          const got = F.answerReading(t, kind, { status, entries: mine, allEntries: es, previous, running, date: rec.value.date, today })
          answers.push([si, rec.rkey, ref(t.uri), status, running, today, got.strip, got.value, got.extra])
        }
      }
    }
  })
  return { sources, extra, resolves, sequences, summaries, occEntries, claims, answers }
}

async function occurrencesFixture(load, fail, opts = ONCE) {
  const { sources, extra, resolves, summaries, claims } = await occurrenceRun(load, fail, opts)
  return { zone: process.env.TZ, sources, extraOn: EXTRA_ON, extra, resolves, summaries, claims }
}

async function sequencesFixture(load, fail, opts = ONCE) {
  const { sources, sequences, occEntries, answers } = await occurrenceRun(load, fail, opts)
  return { zone: process.env.TZ, sources, sequences, occEntries, answers }
}

const FIXTURES = {
  'js-checkin-flow-numbers': { run: numbersFixture, depth: 2 },
  'js-checkin-flow-words': { run: wordsFixture, depth: 2 },
  'js-checkin-flow-occurrences': { run: occurrencesFixture, depth: 2 },
  'js-checkin-flow-sequences': { run: sequencesFixture, depth: 2 },
}

// A larger run, for a scratch folder (not committed): `node -e` with
// `build(times, seed)` from this module.
export async function build(load, fail, times, seed) {
  return {
    numbers: await numbersFixture(load, fail, { times, seed }),
    words: await wordsFixture(load, fail, { times, seed }),
    occurrences: await occurrencesFixture(load, fail, { times, seed }),
    sequences: await sequencesFixture(load, fail, { times, seed }),
  }
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, depth }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone: LONDON, depth })
}
