// The landing's sample week, pressed (pure). The signed-out page draws a
// sample week as the board's own tiles (utils/landingModel.js); a visitor can
// press six of them, and each press is an entry in the sample as the store
// would write it, run through the board's own tile model again, so what moves
// is what the app would draw. Nothing is written anywhere: the presses are a
// value the screen holds (hooks/useLandingPlay.js) and a reload forgets.
//
// The sample is a Sunday evening with tonight's check-in still to come, so a
// press answers tonight:
//
//   run      the dashed bar: the run that reaches the week's goal, on or off;
//            the challenge's standings count it
//   water    one more glass, up to the day's goal, then back to where it was
//   stretch  today's box, on or off
//   mood     today's rating: the scale's top two, then none
//   reading  the clock, which is running when the page opens: Stop logs the
//            session, Start runs it again
//   kitchen  the next step, until every step is done, then back
//
// What a press has to work with is read off the sample's own tiles
// (playRoom), never typed here, and a tile the sample leaves nothing to press
// on takes none. Weight and Garden log take none: this morning's weight is
// in, and a note is words.
//
//   startPlay(nowMs)                    the presses before any, the clock running
//   playRoom(model)                     what each press has to work with
//   pressPlay(play, key, room, nowMs)   the presses after one more
//   clockSeconds(play, nowMs)           how long the clock has run (0 stopped)
//   playedLanding(model, play, nowMs)   { tiles, challenge }: the board as pressed
//   pressLanding(model, play, key, nowMs)  { play, said }: a press and its words
//
// `model` is landingModel(now); `nowMs` is the real clock, which only the
// reading clock reads (the sample itself stays at its Sunday evening). Pure:
// no store, no DOM, no clock of its own (scripts/check-welcome.mjs).

import { LANDING_CHALLENGE } from './landingModel.js'
import { tileModel } from './boardTiles.js'
import { toStored } from './scale.js'
import { formatFixed, formatNum } from './format.js'
import { formatClock, formatDurationPadded } from './duration.js'

/** The tiles that take a press, by their tracker's rkey in the sample. */
export const PLAY_KEYS = ['run', 'water', 'stretch', 'mood', 'reading', 'kitchen']

/** How long the reading clock has been running when the page opens, in seconds. */
export const CLOCK_HEAD_START = 12 * 60

// The standings' figures (LANDING_CHALLENGE prints them): check-welcome holds
// the two together.
const STANDINGS = { jb: 58.3, mo: 52, you: 47.6 }

const round1 = (n) => Math.round(n * 10) / 10
const sentence = (s) => (s ? `${s}.` : '')
function ordinal(n) {
  const t = n % 100
  const last = n % 10
  return `${n}${t >= 11 && t <= 13 ? 'th' : last === 1 ? 'st' : last === 2 ? 'nd' : last === 3 ? 'rd' : 'th'}`
}
function spoken(seconds) {
  const t = Math.max(0, Math.floor(seconds || 0))
  const part = (n, w) => (n ? `${n} ${w}${n === 1 ? '' : 's'}` : null)
  return [part(Math.floor(t / 3600), 'hour'), part(Math.floor((t % 3600) / 60), 'minute'), part(t % 60, 'second')].filter(Boolean).join(' ') || '0 seconds'
}

const tileOf = (model, key) => (model?.tiles || []).find((t) => t.tracker?.rkey === key) || null
const undone = (tracker) =>
  [...(tracker?.value?.milestones || [])].filter((m) => !m.done).sort((a, b) => (Number(a.order) || 0) - (Number(b.order) || 0))

/** The presses before any: nothing answered tonight, the reading clock running. */
export function startPlay(nowMs = 0) {
  return { run: false, stretch: false, mood: null, water: 0, steps: 0, clock: { since: nowMs - CLOCK_HEAD_START * 1000, sessions: [] } }
}

/** Whole seconds the reading clock has run; 0 while it is stopped. */
export function clockSeconds(play, nowMs = 0) {
  const since = play?.clock?.since
  return since == null ? 0 : Math.max(0, Math.floor((nowMs - since) / 1000))
}

/**
 * What each press has to work with, read off the sample's own tiles:
 *   run      the km that reach the week's goal (the dashed bar), 0 for none
 *   water    glasses left to the day's goal
 *   stretch  whether today's box is still to come
 *   moods    the ratings a press steps through ([] when today is rated)
 *   steps    the project's steps still to do
 *   reading  whether there is a clock to run
 */
export function playRoom(model) {
  const run = tileOf(model, 'run')?.model
  const water = tileOf(model, 'water')?.model
  const stretch = tileOf(model, 'stretch')?.model
  const mood = tileOf(model, 'mood')
  const r = mood?.tracker?.value?.rating || {}
  const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
  return {
    run: run?.kind === 'bars' && Number(run.chart?.pending) > 0 ? Number(run.chart.pending) : 0,
    water: water?.kind === 'ring' ? Math.max(0, Math.round(Number(water.chart.max) - Number(water.chart.value))) : 0,
    stretch: stretch?.kind === 'boxes' && (stretch.chart?.days || []).includes('pending'),
    moods: mood?.model?.kind === 'line' && mood.model.chart?.pending ? [max - 1, max] : [],
    steps: undone(tileOf(model, 'kitchen')?.tracker).length,
    reading: tileOf(model, 'reading')?.tracker?.substrate === 'time',
  }
}

/** The rating the next press on Mood gives: the next of `room.moods`, then none (null). */
function nextMood(play, room) {
  const i = room.moods.indexOf(play.mood)
  return i + 1 < room.moods.length ? room.moods[i + 1] : null
}

/** The presses after one more on `key`; the same object when the press does nothing. */
export function pressPlay(play, key, room, nowMs = 0) {
  switch (key) {
    case 'run':
      return room.run ? { ...play, run: !play.run } : play
    case 'stretch':
      return room.stretch ? { ...play, stretch: !play.stretch } : play
    case 'mood':
      return room.moods.length ? { ...play, mood: nextMood(play, room) } : play
    case 'water':
      return room.water ? { ...play, water: (play.water + 1) % (room.water + 1) } : play
    case 'kitchen':
      return room.steps ? { ...play, steps: (play.steps + 1) % (room.steps + 1) } : play
    case 'reading': {
      if (!room.reading) return play
      if (play.clock.since == null) return { ...play, clock: { since: nowMs, sessions: play.clock.sessions } }
      const secs = clockSeconds(play, nowMs)
      return { ...play, clock: { since: null, sessions: secs > 0 ? [...play.clock.sessions, secs] : play.clock.sessions } }
    }
    default:
      return play
  }
}

/**
 * The sample with the presses in it: `{ trackers, entriesByTracker }`, each
 * press an entry dated the sample's own evening (a copy of one of the
 * tracker's entries, so it has the store's shape), the ticked steps on the
 * project's record. The sample itself is never changed.
 */
function playedSample(model, play, room) {
  const { sample, moment } = model
  const at = moment.toISOString()
  const today = sample.today
  const entries = { ...sample.entriesByTracker }
  const add = (t, rkey, fields) => {
    const list = entries[t.uri] || []
    const like = list[0]
    entries[t.uri] = [
      ...list,
      {
        uri: like ? like.uri.replace(/[^/]+$/, rkey) : `${t.uri}/${rkey}`,
        rkey,
        value: { ...(like?.value || { tracker: t.uri }), date: today, createdAt: at, ...fields },
      },
    ]
  }
  const tracker = (key) => tileOf(model, key)?.tracker

  if (play.run && room.run) add(tracker('run'), 'play-run', { value: toStored(room.run, tracker('run').value.scale || 0) })
  if (play.stretch && room.stretch) add(tracker('stretch'), 'play-stretch', { value: 1 })
  if (play.mood != null && room.moods.length) add(tracker('mood'), 'play-mood', { value: play.mood })
  if (play.water && room.water) {
    // One datapoint a day: today's glasses are the entry's own figure, moved on.
    const t = tracker('water')
    const step = toStored(play.water, t.value.scale || 0)
    const list = entries[t.uri] || []
    const i = list.findIndex((e) => e.value?.date === today)
    if (i < 0) add(t, 'play-water', { value: step })
    else entries[t.uri] = list.map((e, j) => (j === i ? { ...e, value: { ...e.value, value: (Number(e.value.value) || 0) + step } } : e))
  }
  if (room.reading) {
    const t = tracker('reading')
    const category = (t.value.categories || [])[0]
    play.clock.sessions.forEach((secs, k) => {
      add(t, `play-reading-${k + 1}`, {
        value: secs,
        startedAt: new Date(moment.getTime() - secs * 1000).toISOString(),
        endedAt: at,
        ...(category ? { choice: category } : {}),
      })
    })
  }
  let trackers = sample.trackers
  if (play.steps && room.steps) {
    const kitchen = tracker('kitchen')
    const ticked = new Set(undone(kitchen).slice(0, play.steps).map((m) => m.id))
    const next = { ...kitchen, value: { ...kitchen.value, milestones: kitchen.value.milestones.map((m) => (ticked.has(m.id) ? { ...m, done: true, doneAt: at } : m)) } }
    trackers = sample.trackers.map((t) => (t.uri === kitchen.uri ? next : t))
  }
  return { trackers, entriesByTracker: entries }
}

// What a press on a tile is called and, for the two that are on or off,
// whether it is on. A name starts with the tile's own words (spec §8); the
// on-or-off ones keep one name and say which by `pressed`, as a row's Done.
function pressFor(key, base, tracker, play, room) {
  const name = base.tracker.value?.name || 'Untitled'
  switch (key) {
    case 'run':
      return room.run ? { key, label: `${name}, ${base.model.chart.format(room.run)} logged today`, pressed: !!play.run } : null
    case 'stretch':
      return room.stretch ? { key, label: `${name} done today`, pressed: !!play.stretch } : null
    case 'mood': {
      if (!room.moods.length) return null
      const next = nextMood(play, room)
      const r = base.tracker.value?.rating || {}
      const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
      const word = next == null ? '' : (Array.isArray(r.labels) && r.labels[next - min]) || formatNum(next)
      return { key, label: next == null ? `${name}. Clear today’s rating` : `${name}. Rate today ${word}` }
    }
    case 'water': {
      if (!room.water) return null
      const step = Number(base.model.action?.step) > 0 ? Number(base.model.action.step) : 1
      const unit = base.tracker.value?.unit
      const back = `${formatNum(Number(base.model.chart.value))}${unit ? ` ${unit}` : ''}`
      return { key, label: play.water < room.water ? `${name}. Add ${formatNum(step)}` : `${name}. Back to ${back}` }
    }
    case 'kitchen': {
      if (!room.steps) return null
      const next = undone(tracker)[0]
      if (next) return { key, label: `${name}. Tick ${next.title || 'the next step'}` }
      return { key, label: `${name}. Untick the last ${room.steps === 1 ? 'step' : `${room.steps} steps`}` }
    }
    case 'reading':
      return room.reading ? { key, label: play.clock.since != null ? `${name}. Stop the clock` : `${name}. Start the clock` } : null
    default:
      return null
  }
}

/**
 * The standings with tonight's run in them: the rows ranked again, the line
 * in ranks, never names. Without the run it is LANDING_CHALLENGE itself.
 */
export function playedChallenge(play, room) {
  const extra = play?.run ? Number(room?.run) || 0 : 0
  if (!extra) return LANDING_CHALLENGE
  const km = { ...STANDINGS, you: round1(STANDINGS.you + extra) }
  const ranked = LANDING_CHALLENGE.rows.map((r) => ({ ...r, km: km[r.id] })).sort((a, b) => b.km - a.km)
  const top = ranked[0].km
  const rows = ranked.map(({ km: n, ...r }, i) => ({ ...r, rank: i + 1, value: formatFixed(n, 1), fraction: top > 0 ? n / top : 0 }))
  const i = ranked.findIndex((r) => r.you)
  const unit = LANDING_CHALLENGE.unit
  const gap = (a, b) => `${formatFixed(Math.abs(a - b), 1)} ${unit}`
  const line =
    i === 0
      ? `Now 1st. ${gap(ranked[0].km, ranked[1].km)} ahead of 2nd.`
      : `Now ${ordinal(i + 1)}. ${gap(ranked[i - 1].km, ranked[i].km)} to ${ordinal(i)}.`
  return { ...LANDING_CHALLENGE, rows, line }
}

/**
 * The board as pressed: `{ tiles, challenge }`.
 *   tiles      [{ tracker, model, press, clock }] in the board's order. `press`
 *              is `{ key, label, pressed? }` for a tile that takes one, else
 *              null; `clock` is the reading tile's line: running, `{ running:
 *              true, text: 'Running · 12:04', spoken }`; stopped, `{ running:
 *              false, text: '1h 18m today' }`
 *   challenge  the standings (playedChallenge)
 * With nothing pressed and the clock stopped, the tiles are the model's own.
 */
export function playedLanding(model, play, nowMs = 0) {
  const room = playRoom(model)
  const live = clockSeconds(play, nowMs)
  const played = playedSample(model, play, room)
  const ctx = { trackers: played.trackers, entriesByTracker: played.entriesByTracker }
  const tiles = (model.tiles || []).map((base) => {
    const key = base.tracker.rkey
    const tracker = played.trackers.find((t) => t.uri === base.tracker.uri) || base.tracker
    const press = PLAY_KEYS.includes(key) ? pressFor(key, base, tracker, play, room) : null
    if (!press) return { tracker: base.tracker, model: base.model, press: null, clock: null }
    const entries = played.entriesByTracker[tracker.uri] || []
    const tm = tileModel(tracker, entries, { now: model.moment, ctx, liveSeconds: key === 'reading' ? live : 0 })
    let clock = null
    if (key === 'reading') {
      const today = entries.filter((e) => e.value?.date === model.sample.today).reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
      clock =
        play.clock.since != null
          ? { running: true, text: `Running · ${formatClock(live)}`, spoken: `Running for ${spoken(live)}` }
          : { running: false, text: `${formatDurationPadded(today)} today` }
    }
    return { tracker, model: tm, press, clock }
  })
  return { tiles, challenge: playedChallenge(play, room) }
}

/**
 * One press on `key`: `{ play, said }`. `said` is what changed, for a reader
 * who can't see the tile move: the tile's own sentence, the session a stopped
 * clock logged, and where a run leaves you in the challenge. A press that
 * does nothing returns the same `play` and says nothing.
 */
export function pressLanding(model, play, key, nowMs = 0) {
  const room = playRoom(model)
  const next = pressPlay(play, key, room, nowMs)
  if (next === play) return { play, said: '' }
  const after = playedLanding(model, next, nowMs)
  const tile = after.tiles.find((t) => t.tracker.rkey === key)
  const name = tile?.tracker?.value?.name || ''
  const summary = sentence(tile?.model?.summary)
  let said = summary
  if (key === 'reading') {
    const logged = next.clock.sessions.length > play.clock.sessions.length ? next.clock.sessions[next.clock.sessions.length - 1] : 0
    if (next.clock.since != null) said = `The clock on ${name} is running.`
    else said = logged ? `Logged ${formatDurationPadded(logged)} of ${name}. ${summary}` : `The clock on ${name} stopped.`
  }
  if (key === 'run') {
    const you = after.challenge.rows.find((r) => r.you)
    if (you) said = `${said} Now ${ordinal(you.rank)} in ${after.challenge.name}.`
  }
  return { play: next, said }
}
