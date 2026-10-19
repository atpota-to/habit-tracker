// The landing page's model (pure; plan P6.1). The signed-out page explains
// the app by showing it: the sample week (utils/landingSample.js
// #buildLandingWeek, in the store's own record shapes) run through the same
// pure models Home and the board use (utils/checkin.js for the queue and the
// streak, utils/homeModel.js for the hero's words and the week ledger,
// utils/boardTiles.js for the tiles), so what a visitor sees is what the app
// draws for a real week, not a picture of one.
//
//   landingModel(now)  { moment, sample, hero, mood, tiles, ledger, challenge }
//
// The sample is drawn at landingMoment(now), the Sunday evening on or before
// the visit, so it is a whole week on any day (a Monday visitor sees the
// same full week as a Sunday one) and the ledger's days are named without
// dates ("Mon", not "Mon 12"): it is someone's week, not this calendar's.
// `now` is always an argument; nothing here reads the clock, the store or
// the DOM (scripts/check-welcome.mjs runs it under plain Node).

import { buildLandingWeek, landingMoment } from './landingSample.js'
import { progressFor, queueFor, streak } from './checkin.js'
import { checkinTitle, streakText, timeWords, weekLedger } from './homeModel.js'
import { colorIdOf } from './trackerGlyph.js'
import { tileModel } from './boardTiles.js'
import { dayKey } from './dates.js'

const LETTER = ['S', 'M', 'T', 'W', 'T', 'F', 'S']
const LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
// The ledger's columns, Monday first (weekLedger's order).
const WEEK_SHORT = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
const WEEK_LONG = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']

/** The trackers the landing's board draws, in order (D5's mix: an amount, a count, a yes/no, a time, a project, a measurement). */
export const LANDING_TILES = ['Run', 'Water', 'Stretch', 'Reading', 'Kitchen reno', 'Weight']

/** The sample challenge (D13, DD1's rail): ranks, never a score on a person. */
export const LANDING_CHALLENGE = {
  name: 'Autumn kilometres',
  meta: 'Public challenge · 13 days left',
  unit: 'km',
  color: 'brick',
  rows: [
    { id: 'jb', rank: 1, name: 'Jonas Berg', initials: 'JB', value: '58.3', fraction: 1 },
    { id: 'mo', rank: 2, name: 'Mira Okafor', initials: 'MO', value: '52.0', fraction: 52 / 58.3 },
    { id: 'you', rank: 3, name: 'You', value: '47.6', fraction: 47.6 / 58.3, you: true },
  ],
  line: '4.4 km to 2nd. Tonight’s run counts.',
}

const byName = (trackers, name) => trackers.find((t) => t.value?.name === name)

/**
 * The hero (D1, DD1): the evening check-in with its queue still to ask
 * tonight, in the CheckinHero's props. The sample keeps tonight unasked, so
 * it is "6 to go" at any hour.
 */
function heroFor(sample, now) {
  const evening = sample.checkins.value.checkins.find((c) => c.id === 'evening')
  const today = dayKey(now)
  const queue = queueFor(evening, null, sample.trackers, sample.entriesByTracker, [], today)
  const progress = progressFor(evening, null, sample.trackers, sample.entriesByTracker, [], today)
  const words = timeWords(progress.seconds)
  const time = sample.device.evening.times[0]
  return {
    id: evening.id,
    name: checkinTitle(evening),
    remaining: progress.toGo,
    total: progress.total,
    line: words,
    lineDesktop: `${words}. It asks at ${time}.`,
    streak: streakText(streak(evening, sample.checkinRecords, now, { device: sample.device.evening })),
    queue: queue.map((q) => ({ id: q.uri, name: q.tracker.value.name, color: colorIdOf(q.tracker) })),
    pending: queue.map((q) => q.uri),
  }
}

/**
 * The Mood card (D2): its question, answers and the last six days as the
 * MiniLine above them (today still to come).
 */
function moodFor(sample, now) {
  const mood = byName(sample.trackers, 'Mood')
  const entries = sample.entriesByTracker[mood.uri] || []
  const labels = (mood.value.rating?.labels || []).map(String)
  const values = []
  const letters = []
  const long = []
  for (let o = 6; o >= 0; o--) {
    const d = new Date(now)
    d.setHours(12, 0, 0, 0)
    d.setDate(d.getDate() - o)
    const key = dayKey(d)
    const e = entries.find((x) => x.value.date === key)
    values.push(o === 0 ? null : e ? Number(e.value.value) : null)
    letters.push(o === 0 ? 'Today' : LETTER[d.getDay()])
    long.push(o === 0 ? 'Today' : LONG[d.getDay()])
  }
  const past = values.slice(0, 6).filter((v) => v != null)
  const last = values[5]
  const word = last != null ? labels[last - 1] || String(last) : null
  return {
    tracker: mood,
    color: colorIdOf(mood),
    name: mood.value.name,
    question: mood.value.prompt,
    offProfile: mood.value.visibility !== 'public',
    options: labels.map((label, i) => ({ value: i + 1, label })),
    values,
    labels: letters,
    longLabels: long,
    chartLabel: `The last six days: ${past.join(', ')}.${word ? ` Yesterday was ${word}.` : ''}`,
  }
}

/** The board's tiles: [{ tracker, model }] in LANDING_TILES order (utils/boardTiles.js#tileModel). */
function tilesFor(sample, now) {
  const ctx = { trackers: sample.trackers, entriesByTracker: sample.entriesByTracker }
  return LANDING_TILES.map((name) => byName(sample.trackers, name))
    .filter(Boolean)
    .map((t) => ({ tracker: t, model: shortMeta(tileModel(t, sample.entriesByTracker[t.uri] || [], { now, ctx })) }))
}

// A trend's "−0.9 kg this month" wraps over two lines beside the name in a
// desktop tile a third of the landing's column wide; the figure alone fits
// (its chart's words still say "this month").
function shortMeta(model) {
  if (model?.kind !== 'trend' || model.metaShort || !/ this month$/.test(model.meta || '')) return model
  return { ...model, metaShort: model.meta.replace(/ this month$/, '') }
}

/** The desktop week (DD1 "This week"), with tonight's queue dashed. */
function ledgerFor(sample, now, pending) {
  const ledger = weekLedger({
    trackers: sample.trackers,
    entriesByTracker: sample.entriesByTracker,
    config: sample.checkins,
    order: ['evening', 'morning'],
    pending: new Set(pending),
    pendingWord: 'tonight',
    now,
  })
  // Someone's week, not this calendar's: the days by name, the last "Today".
  return { ...ledger, days: ledger.days.map((d, i) => (d.today ? d : { ...d, short: WEEK_SHORT[i] || d.short, long: WEEK_LONG[i] || d.long })) }
}

/**
 * Everything the landing draws from the sample week, drawn at
 * landingMoment(now) (the Sunday evening on or before `now`):
 *   moment     that Sunday at 20:20
 *   sample     the week itself (buildLandingWeek)
 *   hero       CheckinHero props: { name, remaining, line, lineDesktop, streak, queue }
 *   mood       the Mood card: { color, name, question, offProfile, options, values, labels, longLabels, chartLabel }
 *   tiles      [{ tracker, model }] for the board
 *   ledger     ui/Ledger props for the week (desktop)
 *   challenge  the sample standings (LANDING_CHALLENGE)
 */
export function landingModel(now = new Date()) {
  const at = landingMoment(now)
  const sample = buildLandingWeek(at)
  const hero = heroFor(sample, at)
  return {
    moment: at,
    sample,
    hero,
    mood: moodFor(sample, at),
    tiles: tilesFor(sample, at),
    ledger: ledgerFor(sample, at, hero.pending),
    challenge: LANDING_CHALLENGE,
  }
}

export default landingModel
