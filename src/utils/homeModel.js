// Home's model (pure): what the hero says, which check-ins are still to come
// today, last night's leftovers, what was logged so far today, the Monday
// "A new week" readings, the week ledger (desktop) and the friends rail. Plan
// P3.1 to P3.3; spec §5 CheckinHero, §6 Home; artboards D1, D1b, DD1.
//
// Everything is derived from the store's own shapes plus `now`, always an
// argument: no Date.now(), no store, no React, no DOM (scripts/check-home.mjs
// runs it under plain Node against the preview fixture). The check-in maths is
// utils/checkin.js; this file only decides which of its answers Home shows and
// in what words (spec §7: sentence case, no em dashes, durations "1h 06m").
// A measured amount (D-24, P8.1) prints in its reader's units through the
// figures adapter (utils/figures.js), a friend's in yours (D-25); a free-text
// unit prints as it always has. A workout (P8.5, D-28) reads its week as its
// Trackers row does (trackerPage.js#workoutRowWords over
// its workoutWeek: "27.5 km this week") and its day as the
// distance logged ("10.2 km"), else "Done"; every other form as before.
//
// Inputs (named, so a caller can't swap two arrays):
//   config            state.checkins (the setup Singleton) or null
//   deviceFor(id)     this device's { times, window, remind } for a check-in
//   records           state.checkinRecords (occurrences)
//   trackers          state.trackers
//   entriesByTracker  state.entriesByTracker
//   laterFor(id, day) this device's Later list for an occurrence day
//   letGo             Set of '<id>|<date>|<n>' keys: last night's unfinished
//                     occurrences this device chose to let go
//   remindersLive     reminders can reach this device now (hooks/useRemindersLive);
//                     false keeps every "This device will remind you" out
//   now               a Date

import {
  addDays,
  catchUpFor,
  dayKey,
  isoWeekday,
  isPaused,
  normalizeSchedule,
  occurrenceRkey,
  occurrenceStates,
  parseClock,
  parseDay,
  progressFor,
  queueFor,
  rankCheckins,
  readOccurrence,
  slotProgress,
  startTarget,
  streak as checkinStreak,
  DEFAULT_RANDOM_WINDOW,
} from './checkin.js'
import { substrateOf, inputMethodOf, goalOf, hasActiveGoal } from '../constants/kinds.js'
import { isSpaceUri } from './spaceUri.js'
import { laterWithLetGo, letGoKey, withLetGo } from './homeLetGo.js'
import { hasConnection, unitFor } from './connection.js'
import { fromStored } from './scale.js'
import { formatDurationPadded } from './duration.js'
import { formatFixed, formatNum, formatReading } from './format.js'
import { BRIEF_MS } from './briefMemory.js'
import { weekWindow, dayName, countedAt, isDayOnly, isDayStamp } from './dates.js'
import { fmtMin } from './timeEntry.js'
import { clockSpan, clockTime } from './timeOfDay.js'
import { gapWords, whenWords } from './groups.js'
import { ledgerRows, weekSummary } from './kept.js'
import { trackerReading } from './readings.js'
import { colorIdOf, emojiFor } from './trackerGlyph.js'
import { reminderEligibility } from './reminders.js'
import { figureUnit, measuredFigure, measuredFigureStored } from './figures.js'
import { itemTracker } from './figureHelpers.js'
import { paceClause, workoutRowWords, workoutWeek } from './trackerPage.js'
import { timesInWeek, timesReading, timesWords } from './timesGoal.js'
import { isWorkout } from './workout.js'
import { libraryOf, libraryRowWords } from './library.js'
import { broadcastFields, privateFieldKeys, privatePartsHold } from './fieldPrivacy.js'
import { isReadOnly } from './limits.js'

/** An upcoming check-in this close (minutes) reads as the hero's "6 to go" (D1 at 20:20, asking at 20:30). */
export const SOON_MINUTES = 60

// The states of a slot today that will still ask (utils/checkin.js#OCCURRENCE_STATES).
const STILL_TO_COME = new Set(['upcoming', 'due', 'waiting', 'open', 'in-progress'])

/** The evening starts here: still to come after it is "tonight", before it "today". */
export const EVENING_FROM = '17:00'

const DAY_LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`
const validDate = (d) => d instanceof Date && !Number.isNaN(d.getTime())

/**
 * Does an upcoming occurrence read as due now? A set time later today
 * within SOON_MINUTES (D1 at 8:20 PM, asking at 8:30 PM: "6 to go", "It asks at
 * 8:30 PM, or start now"); a random moment never does. `next` is
 * utils/checkin.js#nextOccurrence's. Home's hero and the sidebar's chip
 * (hooks/useNextCheckin) both ask this, so they say the same at 20:20.
 */
export function dueSoon(checkin, next, now) {
  if (next?.state !== 'upcoming' || !validDate(now) || !validDate(next.at)) return false
  if (normalizeSchedule(checkin?.schedule).kind === 'random') return false
  return next.date === dayKey(now) && (next.at.getTime() - now.getTime()) / 60000 <= SOON_MINUTES
}
const msOf = (x) => (validDate(x) ? x.getTime() : typeof x === 'string' ? Date.parse(x) : NaN)
const lowerFirst = (s) => (s ? s.charAt(0).toLowerCase() + s.slice(1) : s)
const live = (t) => t && !t.value?.archivedAt
const entriesOf = (byTracker, uri) => (Array.isArray(byTracker?.[uri]) ? byTracker[uri] : [])

/* ==========================================================================
   Words
   ========================================================================== */

/** 'morning' before noon, 'afternoon' before six, then 'evening' (local time). */
export function partOfDay(now) {
  const h = validDate(now) ? now.getHours() : 12
  if (h < 12) return 'morning'
  if (h < 18) return 'afternoon'
  return 'evening'
}

/**
 * Does this device remind you about this check-in (plan P6.3)? Its switch
 * is on here (`device.remind`, which useAppReminders turns off when the
 * browser blocks notifications or the server says reminders are off), the
 * check-in has moments to remind at (a `times` one with a time on this
 * device, or a `random` one), and `live`: reminders can reach this device
 * now (hooks/useRemindersLive: push supported, the server set up,
 * notifications allowed; the setup row's conditions for "on"). Copy
 * mentions a reminder only then (spec §10.10).
 */
export function remindsHere(checkin, device, live = true) {
  return live === true && device?.remind === true && reminderEligibility(checkin, device) === 'ok'
}

/** "Good morning", "Good afternoon", "Good evening" by local time. */
export function greetingFor(now) {
  return `Good ${partOfDay(now)}`
}

/** "Sunday 18 October" in the viewer's locale (en-GB draws the artboards'). */
export function dateLine(now, locale) {
  if (!validDate(now)) return ''
  return now.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long' })
}

/** A check-in's name as the hero says it: "Evening check-in". */
export function checkinTitle(checkin) {
  const name = String(checkin?.name || '').trim()
  return name ? `${name} check-in` : 'Your check-in'
}

/**
 * How long the cards take, in the hero's words: "Under a minute",
 * "About a minute", "About 2 minutes" (checkin.js counts SECONDS_PER_CARD a card).
 */
export function timeWords(seconds) {
  const s = Number(seconds) || 0
  if (s < 60) return 'Under a minute'
  const m = Math.round(s / 60)
  return m <= 1 ? 'About a minute' : `About ${m} minutes`
}

/** "23-day streak", "6-week streak", or '' for none. */
export function streakText(st) {
  const n = st?.length || 0
  if (n <= 0) return ''
  return `${n}-${st.unit === 'week' ? 'week' : 'day'} streak`
}

/** "Sunday" for a day key, in English as the copy is (the date line follows the locale). */
export function weekdayOf(day) {
  const d = parseDay(day)
  return d ? DAY_LONG[d.getDay()] : ''
}

/** "noon" for 12:00, else "7:00 AM". */
function untilWords(d) {
  if (!validDate(d)) return 'noon'
  return d.getHours() === 12 && d.getMinutes() === 0 ? 'noon' : clockTime(d)
}

/** "Water", "Water and Run", "Water, Run and Mood". */
export function listWords(names) {
  const n = names.filter(Boolean)
  if (n.length <= 1) return n[0] || ''
  return `${n.slice(0, -1).join(', ')} and ${n[n.length - 1]}`
}

/**
 * The stretch of the day a random check-in's slot `k` (1-based) of `count`
 * falls in, as clock words { from, to } ("3:00", "8:00 PM"): the device window
 * cut into equal parts, as utils/checkin.js#randomMinutes draws them. Telling
 * the stretch, never the moment, keeps the sampling a surprise.
 */
export function randomStretch(window, count, k) {
  let start = parseClock(window?.start ?? window?.from)
  let end = parseClock(window?.end ?? window?.to)
  if (start == null || end == null || start === end || start >= 1440) {
    start = parseClock(DEFAULT_RANDOM_WINDOW.start)
    end = parseClock(DEFAULT_RANDOM_WINDOW.end)
  }
  if (end <= start) end += 1440
  const n = Math.max(1, Number(count) || 1)
  const i = Math.min(n, Math.max(1, Number(k) || 1))
  const w = (end - start) / n
  return clockSpan(fmtMin(start + w * (i - 1)), fmtMin(start + w * i))
}

/* ==========================================================================
   Check-ins: the hero, the rest, last night
   ========================================================================== */

const LET_GO_KEY = letGoKey
export { laterWithLetGo, letGoKey, withLetGo }

function configOf(config) {
  const v = config?.value && typeof config.value === 'object' ? config.value : config
  const list = Array.isArray(v?.checkins) ? v.checkins.filter((c) => c && typeof c.id === 'string') : []
  return { list, pausedUntil: v?.pausedUntil, pauses: v?.pauses }
}

/** Does the user have any check-ins at all (D-15: Home without them shows today's trackers)? */
export function hasCheckins(config) {
  return configOf(config).list.length > 0
}

const queueChips = (queue) =>
  queue.map((q) => ({ id: q.uri, name: q.tracker?.value?.name || 'Untitled', color: colorIdOf(q.tracker), emoji: emojiFor(q.tracker) }))

/**
 * One ranked check-in as Home reads it at `now`: its state for the hero, the
 * numbers and the words, whether it can start now, and the trackers still to
 * come. Returns null for one with nothing to show (paused, done for the day,
 * nothing left to ask).
 */
function describe(r, ctx) {
  const { checkin, next } = r
  const { now, today, trackers, entriesByTracker, laterFor, recordsR, opts } = ctx
  const id = checkin.id
  const device = ctx.deviceFor(id)
  const sched = normalizeSchedule(checkin.schedule)
  const name = checkinTitle(checkin)
  const target = startTarget(checkin, device, recordsR, now, opts)
  const startable = !!target

  if (!next) {
    // anytime (and anything else with no occurrence to show): a row with Start.
    if (sched.kind !== 'anytime' || !startable || isPaused(checkin, now, opts.pausedUntil)) return null
    const progress = progressFor(checkin, null, trackers, entriesByTracker, laterFor(id, today), today)
    if (!progress.total) return null
    return {
      id,
      checkin,
      name,
      kind: sched.kind,
      actionable: false,
      today: false,
      state: 'anytime',
      startable,
      startLabel: 'Start',
      subtitle: `${plural(progress.total, 'tracker', 'trackers')} · start any time`,
      queue: [],
      pending: [],
      date: today,
    }
  }

  const day = next.date || today
  const record = next.record || null
  const later = laterFor(id, day)
  const progress = progressFor(checkin, record, trackers, entriesByTracker, later, day)
  const queue = queueFor(checkin, record, trackers, entriesByTracker, later, day)
  if (!progress.toGo) return null
  const slots = sched.kind === 'random' || sched.kind === 'count' ? slotProgress(checkin, device, recordsR, day, now, opts) : null
  const at = validDate(next.at) ? next.at : null
  const words = timeWords(progress.seconds)
  const weekly = sched.kind === 'count' && sched.period === 'week'
  const periodWord = weekly ? 'this week' : 'today'
  // This device reminds you about it (plan P6.3: web push, switched on in
  // the check-in's setup): only then may the words say so (spec §10.10).
  const reminds = remindsHere(checkin, device, ctx.remindersLive)

  let state = null
  let actionable = true
  let soon = false
  let headline
  let line
  let lineDesktop
  let startLabel
  let subtitle
  const catchUp = next.catchUp || next.rank === 3

  switch (next.state) {
    case 'in-progress':
    case 'due':
      if (catchUp) {
        state = 'catchup'
        line = `Open until ${untilWords(next.closesAt)}, and dated ${weekdayOf(day)}.`
        subtitle = 'Left from last night'
      } else {
        state = 'due'
        line = words
        subtitle = `${progress.toGo} to go`
      }
      if (next.state === 'in-progress') startLabel = 'Continue'
      break
    case 'waiting': {
      state = 'waiting'
      line = at ? `A moment came at ${clockTime(at)}. ${words}.` : `${words}.`
      subtitle = (slots?.waiting || 1) > 1 ? `${slots.waiting} are waiting` : 'One is waiting'
      break
    }
    case 'open':
      if (sched.kind === 'count') {
        state = 'partial'
        headline = `${slots.done} of ${slots.total} ${periodWord}`
        line = `${words}. Any time ${periodWord}.`
        subtitle = headline
      } else {
        // A times slot this device has no time for: due all day.
        state = 'due'
        line = words
        subtitle = `${progress.toGo} to go`
      }
      break
    case 'upcoming': {
      const isToday = next.date === today
      if (sched.kind === 'random') {
        const stretch = randomStretch(device?.window, sched.count, next.slot)
        const between = `between ${stretch.from} and ${stretch.to}`
        if (isToday && slots?.done > 0) {
          state = 'partial'
          line = reminds ? `This device reminds you next ${between}, or answer now.` : `The next moment comes ${between}, or answer now.`
          subtitle = `${slots.done} of ${slots.total} today`
        } else {
          actionable = false
          state = 'upcoming'
          headline = isToday ? 'Later today' : next.date === addDays(today, 1) ? 'Tomorrow' : weekdayOf(next.date)
          if (reminds) line = isToday ? `This device reminds you ${between}, or answer now.` : `This device reminds you ${between}.`
          else line = isToday ? `The first moment comes ${between}, or answer now.` : `Between ${stretch.from} and ${stretch.to}.`
          subtitle = `Between ${stretch.from} and ${stretch.to}`
        }
      } else if (dueSoon(checkin, next, now)) {
        state = 'due'
        soon = true
        line = words
        lineDesktop = `${words}. It asks at ${clockTime(at)}, or start now.`
        subtitle = `At ${clockTime(at)} · ${progress.toGo} to go`
      } else {
        actionable = false
        state = 'upcoming'
        const when = at ? clockTime(at) : null
        if (isToday) headline = when ? `Next at ${when}` : 'Later today'
        else if (next.date === addDays(today, 1)) headline = when ? `Tomorrow at ${when}` : 'Tomorrow'
        else headline = when ? `${weekdayOf(next.date)} at ${when}` : weekdayOf(next.date)
        const early = isToday && startable
        const tail = reminds ? (early ? ' This device will remind you, or start it early.' : ' This device will remind you.') : early ? ' You can start it early.' : ''
        line = `${plural(progress.toGo, 'tracker', 'trackers')}, ${lowerFirst(words)}.${tail}`
        subtitle = headline
      }
      break
    }
    default:
      return null
  }

  return {
    id,
    checkin,
    name,
    kind: sched.kind,
    state,
    actionable,
    soon,
    catchUp: state === 'catchup',
    today: day === today,
    date: day,
    n: next.n ?? null,
    rkey: next.rkey ?? null,
    at,
    remaining: state === 'waiting' ? Math.max(1, slots?.waiting || 1) : progress.toGo,
    done: slots?.done ?? progress.done,
    total: slots?.total ?? progress.total,
    toGo: progress.toGo,
    headline,
    line,
    lineDesktop: lineDesktop || line,
    startLabel,
    startable,
    subtitle,
    queue: queueChips(queue),
    pending: queue.map((q) => q.uri),
  }
}

/**
 * Everything Home says about check-ins at `now`:
 *   hasCheckins   any check-in set up at all
 *   hero          the one due soonest (describe()'s shape plus `streak` and
 *                 `streakRkey`, the last finished occurrence), or null
 *   upcoming      nothing due: the next one, as the smaller upcoming hero
 *                 (today, can start early) or a quiet card (a later day), or null
 *   others        the rest with something still to come today, or an
 *                 anytime one that can start: rows under the hero
 *   catchUps      last night's leftovers (D1b): [{ key, id, name, date, n,
 *                 rkey, reason, title, text, color, uris, names }]
 *   lastNight     before noon, last night's finished check-in: { id, date, n, rkey, title, subtitle }
 *   pending       Set of tracker URIs still to come today (the ledger's dashed days)
 *   pendingAt     Map of those URIs to the time they are asked (Date or null)
 *   pendingWord   'tonight' when all of it comes after EVENING_FROM, else 'today'
 *   allPaused     every check-in (or the account) is paused
 */
export function homeCheckins({ config, deviceFor = () => null, records = [], trackers = [], entriesByTracker = {}, laterFor = () => [], letGo = new Set(), remindersLive = true, now }) {
  const empty = { hasCheckins: false, hero: null, upcoming: null, others: [], catchUps: [], lastNight: null, pending: new Set(), pendingAt: new Map(), pendingWord: 'tonight', allPaused: false }
  if (!validDate(now)) return empty
  const { list, pausedUntil, pauses } = configOf(config)
  if (!list.length) return empty
  const today = dayKey(now)
  const opts = { pausedUntil, pauses }
  const recordsR = withLetGo(records, letGo, now)
  // Nothing put off on a let-go day: its Later cards can't bring it back as a
  // "later" catch-up (the check-in route reads the same, homeLetGo.js).
  const laterR = laterWithLetGo(laterFor, letGo)
  const ctx = { now, today, trackers, entriesByTracker, laterFor: laterR, recordsR, opts, deviceFor, remindersLive }

  const ranked = rankCheckins({ checkins: list, pausedUntil, pauses }, deviceFor, recordsR, now)
  const described = ranked.map((r) => describe(r, ctx)).filter(Boolean)

  let hero = described.find((d) => d.actionable) || null
  let upcoming = null
  if (!hero) {
    upcoming = described.find((d) => d.state === 'upcoming') || null
  }
  const lead = hero || upcoming
  // Rows under the hero: what can be done now, and anytime check-ins. A later
  // one today stays off the page (D1b has no evening row in the morning) but
  // its trackers still count as still to come.
  // Last night's leftovers are the catch-up cards above the hero, not rows.
  const others = described.filter((d) => d !== lead && !d.catchUp && (d.actionable || d.state === 'anytime'))
  const laterToday = described.filter((d) => d !== lead && !others.includes(d) && d.state === 'upcoming' && d.today)

  if (lead) {
    const st = checkinStreak(lead.checkin, records, now, { device: deviceFor(lead.id), pausedUntil, pauses })
    const text = streakText(st)
    // The streak link opens the summary of the last finished occurrence,
    // which prints the streak and its rule (D1 links it to D3).
    const extra = { streak: text, streakRkey: text ? lastFinishedRkey(records, lead.id) : null }
    if (hero) hero = { ...hero, ...extra }
    else upcoming = { ...upcoming, ...extra }
  }

  // Still to come today: the hero's, the upcoming card's and the rows' queues,
  // except last night's catch-up (its answers are dated yesterday).
  const pending = new Set()
  const pendingAt = new Map()
  let early = false
  for (const d of [lead, ...others, ...laterToday]) {
    if (!d || !d.today || d.catchUp || d.state === 'anytime') continue
    for (const u of d.pending) {
      pending.add(u)
      if (!pendingAt.has(u)) pendingAt.set(u, d.at || null)
    }
    const t = d.at ? d.at.getHours() * 60 + d.at.getMinutes() : null
    if (t == null || t < parseClock(EVENING_FROM)) early = true
  }
  // A check-in whose rank went to last night's catch-up still asks today
  // (tonight's evening while last night's is open until noon): its own slots
  // today are still to come too.
  for (const r of ranked) {
    const next = r.next
    if (!next || !(next.catchUp || next.rank === 3)) continue
    const kind = normalizeSchedule(r.checkin.schedule).kind
    if (kind === 'anytime') continue
    const id = r.checkin.id
    for (const o of occurrenceStates(r.checkin, deviceFor(id), recordsR, today, now, opts)) {
      if (!STILL_TO_COME.has(o.state) || (o.date && o.date !== today)) continue
      const queue = queueFor(r.checkin, o.record || null, trackers, entriesByTracker, laterR(id, today), today)
      if (!queue.length) continue
      const at = validDate(o.at) ? o.at : null
      for (const q of queue) {
        pending.add(q.uri)
        if (!pendingAt.has(q.uri)) pendingAt.set(q.uri, at)
      }
      const t = at ? at.getHours() * 60 + at.getMinutes() : null
      if (t == null || t < parseClock(EVENING_FROM)) early = true
    }
  }

  // Last night's leftovers, unless the hero is that very occurrence.
  const yesterday = addDays(today, -1)
  const catchUps = []
  for (const checkin of list) {
    const cu = catchUpFor(checkin, deviceFor(checkin.id), recordsR, now, { ...opts, later: laterR(checkin.id, yesterday) })
    if (!cu) continue
    const occ = cu.occurrence
    if (hero && hero.catchUp && hero.id === checkin.id && hero.date === cu.date) continue
    if (cu.reason === 'unfinished' && letGo.has(LET_GO_KEY(checkin.id, cu.date, occ.n))) continue
    const queue = queueFor(checkin, occ.record || null, trackers, entriesByTracker, laterR(checkin.id, cu.date), cu.date)
    const uris = cu.reason === 'later' ? cu.later.filter((u) => queue.some((q) => q.uri === u)) : queue.map((q) => q.uri)
    if (!uris.length) continue
    const byUri = new Map(queue.map((q) => [q.uri, q.tracker]))
    const names = uris.map((u) => byUri.get(u)?.value?.name || 'Untitled')
    const n = uris.length
    const subject = n <= 3 ? listWords(names) : checkinTitle(checkin)
    const verb = n === 1 || n > 3 ? 'is' : 'are'
    catchUps.push({
      key: LET_GO_KEY(checkin.id, cu.date, occ.n),
      id: checkin.id,
      name: checkinTitle(checkin),
      date: cu.date,
      n: occ.n ?? null,
      rkey: occ.rkey ?? null,
      reason: cu.reason,
      title: n === 1 ? 'One left from last night' : `${n} left from last night`,
      text: `${subject} ${verb} open until ${untilWords(cu.until)}, and will be dated ${weekdayOf(cu.date)}.`,
      color: colorIdOf(byUri.get(uris[0])),
      uris,
      names,
    })
  }

  // Before noon: last night's finished check-in (D1b "Last night").
  let lastNight = null
  if (now.getHours() < 12) {
    let best = null
    for (const r of records) {
      const o = readOccurrence(r)
      if (!o || o.date !== yesterday || !o.finished) continue
      if (!list.some((c) => c.id === o.checkin)) continue
      if (!best || msOf(o.finishedAt) > msOf(best.finishedAt)) best = o
    }
    const fin = best ? new Date(msOf(best.finishedAt)) : null
    if (best && fin.getHours() * 60 + fin.getMinutes() >= parseClock(EVENING_FROM)) {
      const checkin = list.find((c) => c.id === best.checkin)
      lastNight = {
        id: best.checkin,
        date: best.date,
        n: best.n,
        rkey: best.rkey,
        title: 'Last night',
        subtitle: `${checkinTitle(checkin)} · ${best.answered.length} answered · ${clockTime(fin)}`,
      }
    }
  }

  const allPaused = list.every((c) => isPaused(c, now, pausedUntil))
  return {
    hasCheckins: true,
    hero,
    upcoming,
    others,
    catchUps,
    lastNight,
    pending,
    pendingAt,
    pendingWord: early ? 'today' : 'tonight',
    allPaused,
  }
}

/** The rkey of a check-in's newest finished occurrence (by date, then n), or null. */
export function lastFinishedRkey(records, checkinId) {
  let best = null
  for (const r of Array.isArray(records) ? records : []) {
    const o = readOccurrence(r)
    if (!o || o.checkin !== checkinId || !o.finished || !o.rkey) continue
    if (!best || o.date > best.date || (o.date === best.date && (o.n || 0) > (best.n || 0))) best = o
  }
  return best ? best.rkey : null
}

/** "Tonight" when a tracker still to come is asked after EVENING_FROM, "Today" otherwise; '' when it isn't to come. */
export function whenAsked(pendingAt, uri) {
  if (!pendingAt?.has(uri)) return ''
  const at = pendingAt.get(uri)
  return at && at.getHours() * 60 + at.getMinutes() >= parseClock(EVENING_FROM) ? 'Tonight' : 'Today'
}

/* ==========================================================================
   Today's trackers
   ========================================================================== */

const onDay = (entries, key) => entries.filter((e) => e?.value?.date === key)
// When an entry was written, or null for a stamp that is only its day; what
// started at a time has one, at noon too.
const stampOf = (e) => {
  const at = e?.value?.updatedAt || e?.value?.createdAt || e?.value?.endedAt || null
  return !e?.value?.startedAt && isDayStamp(at, e?.value?.date) ? null : at
}

function ratingWord(tracker, real) {
  const r = tracker?.value?.rating || {}
  const labels = Array.isArray(r.labels) ? r.labels : []
  const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
  return labels[Math.round(real) - min] || ''
}

function figure(n, scale) {
  if (!Number.isFinite(n)) return ''
  return scale > 0 ? formatFixed(n, Math.min(scale, 3)) : formatReading(n, '', '')
}

// Nothing yet toward a target reads "0 of 20 km", not the scale's "0.0 of 20
// km" (D1b's "A new week"): the same words on a row, the ledger and that block.
const zeroOf = (text) => {
  const zero = formatNum(0)
  return String(text ?? '').replace(new RegExp(`^${zero}\\D${zero}+ of `), `${zero} of `)
}

// A workout's day: the distance its rows carry ("10.2 km", in the reader's
// units: a swim's metres or yards), else "Done": with the column off, no
// row carrying one, or a private distance whose parts aren't read yet
// (`partsState`, the store's; never a figure short of what was logged).
function workoutDayText(tracker, list, entries, partsState) {
  const cols = Array.isArray(tracker?.value?.fields) ? tracker.value.fields : []
  if (!cols.some((f) => f && f.key === 'distance')) return 'Done'
  if (privateFieldKeys(tracker).includes('distance') && privatePartsHold(tracker, entries || [], partsState)) return 'Done'
  let stored = 0
  let any = false
  for (const e of list) {
    const fv = (e?.value?.fields || []).find((f) => f && f.key === 'distance')
    const n = Number(fv?.value)
    if (fv?.value == null || !Number.isFinite(n)) continue
    stored += n
    any = true
  }
  return (any && measuredFigureStored(tracker, stored, { field: 'distance' })) || 'Done'
}

/**
 * One tracker's day in words for "So far today": "Done", "71.4 kg", "1h 06m",
 * "A note", a workout's distance ("10.2 km"); null when nothing was logged.
 * `partsState` (the store's) says whether a workout's private distance is read.
 */
export function dayWords(tracker, entries, key, { partsState } = {}) {
  const list = onDay(entries, key)
  if (!list.length) return null
  const sub = substrateOf(tracker)
  if (isWorkout(tracker)) return { text: workoutDayText(tracker, list, entries, partsState), clock: true }
  if (sub === 'time') return { text: formatDurationPadded(list.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)), clock: false }
  if (sub === 'list') return { text: list.length === 1 ? 'A note' : plural(list.length, 'note', 'notes'), clock: true }
  if (sub === 'dataset') return { text: 'Done', clock: true }
  if (sub === 'game') return { text: `${list.length} played`, clock: true }
  if (sub !== 'number') return null
  const scale = tracker.value?.scale || 0
  const last = list[list.length - 1]
  const real = fromStored(Number(last.value?.value) || 0, scale)
  const input = inputMethodOf(tracker) || 'value'
  if (input === 'toggle') return { text: real > 0 ? 'Done' : 'Not done', clock: true }
  if (input === 'rating') return { text: ratingWord(tracker, real) || figure(real, scale), clock: true }
  const unit = unitFor(tracker, real)
  return { text: measuredFigure(tracker, real) ?? `${figure(real, scale)}${unit ? ` ${unit}` : ''}`, clock: true }
}

// Trackers in the user's check-in order (each once), then the rest in store order.
function inCheckinOrder(trackers, config) {
  const byUri = new Map((trackers || []).map((t) => [t.uri, t]))
  const out = []
  const seen = new Set()
  for (const c of configOf(config).list) {
    for (const u of Array.isArray(c.trackers) ? c.trackers : []) {
      const t = byUri.get(u)
      if (t && !seen.has(u)) {
        seen.add(u)
        out.push(t)
      }
    }
  }
  for (const t of trackers || []) if (!seen.has(t.uri)) out.push(t)
  return out
}

/**
 * "So far today" (D1): what was logged today, in check-in order then the rest,
 * leaving out what a check-in will still ask (`pending`), projects and
 * archived trackers: [{ uri, name, color, emoji, value }] where value is
 * "Done · 7:12 AM", "71.4 kg · 7:05 AM", "1h 06m".
 */
export function soFarToday({ trackers = [], entriesByTracker = {}, config = null, pending = new Set(), now, partsState }) {
  if (!validDate(now)) return []
  const key = dayKey(now)
  const out = []
  for (const t of inCheckinOrder(trackers, config)) {
    if (!live(t) || pending.has(t.uri) || substrateOf(t) === 'project') continue
    const entries = entriesOf(entriesByTracker, t.uri)
    const w = dayWords(t, entries, key, { partsState })
    if (!w) continue
    const last = onDay(entries, key).map(stampOf).filter((s) => Number.isFinite(Date.parse(s))).sort().pop()
    const clock = w.clock && last ? clockTime(new Date(Date.parse(last))) : null
    out.push({ uri: t.uri, name: t.value?.name || 'Untitled', color: colorIdOf(t), emoji: emojiFor(t), value: clock ? `${w.text} · ${clock}` : w.text })
  }
  return out
}

/**
 * Today's trackers, for Home without a check-in due (D-15): the live ones
 * (no projects), split into what has nothing logged today and what has,
 * in check-in order then store order: { todo: Tracker[], done: Tracker[],
 * all: Tracker[] } (`all` is both in that order, for steadySplit). An
 * auto-tracked tracker, or one past the free limit (D-43), is never "to
 * log": it shows only once it has something today.
 */
export function todayTrackers({ trackers = [], entriesByTracker = {}, config = null, now }) {
  const key = validDate(now) ? dayKey(now) : null
  const todo = []
  const done = []
  const all = []
  for (const t of inCheckinOrder(trackers, config)) {
    if (!live(t) || substrateOf(t) === 'project') continue
    const logged = key && entriesOf(entriesByTracker, t.uri).some((e) => e?.value?.date === key)
    if (!logged && (hasConnection(t) || isReadOnly(t))) continue
    ;(logged ? done : todo).push(t)
    all.push(t)
  }
  return { todo, done, all }
}

// A tracker Home can list as "to log": live, logged from a row (a game's row
// opens its page), not one that counts itself or is Books or Films, not a
// project, not one past the free limit. todayTrackers' own rule, said once.
const byHand = (t) => live(t) && substrateOf(t) !== 'project' && !hasConnection(t) && !isReadOnly(t)

/** What Home says when it has trackers and none to log day by day (nothingByHand). */
export const NOTHING_BY_HAND = Object.freeze({
  heading: 'Your trackers',
  title: 'Nothing to log each day yet',
  text: 'Make a tracker for something you do most days. Then log it here in one tap, or let a check-in ask you about it.',
  action: 'New tracker',
})

/**
 * Home with trackers and none it asks about (spec §6 Home, §10.57; owner,
 * 2027-01-01: one tracker, Books, and a blank page): every live tracker
 * counts itself from another app, is Books or Films, is a project, or is past
 * the free limit, so "Still to log today" is empty day after day and no
 * check-in has anything to ask. Home then lists them all, each with its own
 * button (Books' Add, a project's Open, none for one that counts itself), in
 * check-in order then store order, over NOTHING_BY_HAND's card.
 *
 * Returns those trackers, or null: with one to log by hand (today's lists
 * hold it) and with none live (Nothing to track yet, or every one archived).
 */
export function nothingByHand({ trackers = [], config = null } = {}) {
  const mine = inCheckinOrder(trackers, config).filter(live)
  return mine.length && !mine.some(byHand) ? mine : null
}

/**
 * The two lists as drawn during one visit to Home: a row the user pressed
 * stays in the list it was in (`pins`: Map of uri to 'todo' | 'done'), so
 * logging moves nothing under the finger and focus stays on the pressed
 * button; the next visit sorts afresh. Order is `today.all`'s.
 */
export function steadySplit(today, pins) {
  const done = new Set((today?.done || []).map((t) => t.uri))
  const out = { todo: [], done: [] }
  for (const t of today?.all || [...(today?.todo || []), ...(today?.done || [])]) {
    const where = pins?.get?.(t.uri) || (done.has(t.uri) ? 'done' : 'todo')
    out[where === 'done' ? 'done' : 'todo'].push(t)
  }
  return out
}

/**
 * A tracker row's reading on Home: a yes/no reads its streak ("13-day
 * streak") or today ("Done today", "Not done yet"), one to do so many times a
 * week, a month or a year its count ("1 of 4 this month", D-74), a clock today's
 * time when there is some ("1h 06m today"), a rating not given yet reads
 * "Not rated yet" (D4), a workout its Trackers row's week ("27.5 km this
 * week", trackerPage.js#workoutRowWords); anything else is
 * readings.trackerReading.
 */
export function rowReading(tracker, entries, now, ctx) {
  const list = entries || []
  // Here, never in readings.js: boardTiles imports readings (a cycle).
  if (isWorkout(tracker)) return zeroOf(workoutRowWords(tracker, list, { now, ctx }))
  // Books and Films (D-31) with no goal: "5 books this year", as their head reads.
  if (!goalOf(tracker) && libraryOf(tracker)) return libraryRowWords(tracker, list, now)
  const sub = substrateOf(tracker)
  const key = dayKey(now)
  const today = onDay(list, key)
  if (sub === 'number' && inputMethodOf(tracker) === 'toggle') {
    const times = timesReading(tracker, list, { now })
    if (times) return timesWords(times)
    const week = weekSummary(tracker, list, { window: weekWindow(now, now), now, ctx })
    if (/-day streak$/.test(week)) return week
    if (!today.length) return 'Not done yet'
    return (Number(today[today.length - 1].value?.value) || 0) > 0 ? 'Done today' : 'Not done today'
  }
  if (sub === 'time') {
    const secs = today.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    if (secs > 0) return `${formatDurationPadded(secs)} today`
  }
  if (sub === 'number' && inputMethodOf(tracker) === 'rating' && !today.length) return 'Not rated yet'
  // A measurement with no target and nothing today reads its last value, not
  // a week's sum ("0.0 kg this week" would be false).
  const g = hasActiveGoal(tracker) ? goalOf(tracker) : null
  if (sub === 'number' && (inputMethodOf(tracker) || 'value') === 'value' && !today.length && !(g?.type === 'reach' && g.targetValue != null)) {
    const last = list[list.length - 1]
    if (!last?.value?.date) return 'Nothing logged yet'
    const w = dayWords(tracker, [last], last.value.date)
    const when = last.value.date === addDays(key, -1) ? 'yesterday' : `on ${dayName(new Date(`${last.value.date}T12:00:00`))}`
    return `Last ${w.text} ${when}`
  }
  return zeroOf(trackerReading(tracker, list, now, ctx))
}

/**
 * The line under a tracker row (D4): its reading, "automatic" for an
 * auto-tracked one (it can't be logged by hand), and who can see it when that
 * isn't public: "off your profile", or "private space" (Trackers' words).
 * `offProfile: false` leaves "off your profile" out where another part of
 * the screen already says it (the desktop ledger's footnote).
 */
export function trackerSubtitle(tracker, entries, now, ctx, { offProfile = true } = {}) {
  // Books and Films are logged by hand through their sheet: never "automatic".
  const connected = hasConnection(tracker)
  const auto = connected && !libraryOf(tracker)
  let reading = rowReading(tracker, entries, now, ctx)
  if (connected) reading = String(reading || '').replace(/ · auto$/, '')
  // A goal with a date or checkpoints says its pace after it (D-30), as
  // Trackers' row does: "15 of 24 books · on pace".
  const bits = [reading, paceClause(tracker, entries, { now, partsState: ctx?.partsState, line: reading })]
  if (auto) bits.push('automatic')
  if (isSpaceUri(tracker?.uri) || tracker?.space) bits.push('private space')
  else if (offProfile && tracker?.value?.visibility !== 'public') bits.push('off your profile')
  return bits.filter(Boolean).join(' · ')
}

/* ==========================================================================
   "A new week" (D1b, Mondays)
   ========================================================================== */

const isWeeklyGoal = (g) => g && (g.cadence?.frequency === 'weekly' || g.period === 'week')

function weekKeys(anchor, now) {
  return weekWindow(anchor, now).cols.map((c) => c.key)
}

/**
 * On a Monday, the trackers whose goal counts by the week, with this week so
 * far and last week: [{ uri, name, color, emoji, value }], value "0 of 20 km ·
 * last week 20.0" or "0 of 3 · last week 3" (a workout's "0 of 40 km · last
 * week 27.5"; `partsState` says whether its private distance is read). []
 * on other days.
 */
export function newWeekReadings({ trackers = [], entriesByTracker = {}, config = null, now, partsState }) {
  if (!validDate(now) || isoWeekday(dayKey(now)) !== 1) return []
  const thisWeek = new Set(weekKeys(now, now))
  const lastAnchor = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 7, 12)
  const lastWeek = new Set(weekKeys(lastAnchor, now))
  const out = []
  for (const t of inCheckinOrder(trackers, config)) {
    if (!t || isReadOnly(t) || !hasActiveGoal(t)) continue
    const g = goalOf(t)
    if (!isWeeklyGoal(g)) continue
    const entries = entriesOf(entriesByTracker, t.uri)
    const inSet = (set) => entries.filter((e) => set.has(e?.value?.date))
    const sub = substrateOf(t)
    let value = null
    if (isWorkout(t)) {
      // Its row's week (trackerPage.js#workoutWeek): a weekly streak counts
      // its rows, a weekly distance reach its distance; nothing while a
      // private distance waits for its parts.
      const ctx = { partsState }
      const w = workoutWeek(t, entries, { now, ctx })
      const lw = workoutWeek(t, entries, { now, weekOffset: -1, ctx })
      if (w.streak) value = `${w.streak.done} of ${w.streak.of} · last week ${lw.streak.done}`
      else if (w.goal && lw.distance) value = `${zeroOf(`${w.goal.current} of ${w.goal.target}`)} · last week ${lw.distance.value}`
      if (value) out.push({ uri: t.uri, name: t.value?.name || 'Untitled', color: colorIdOf(t), emoji: emojiFor(t), value })
      continue
    }
    if (g.type === 'streak' || (g.type === 'reach' && g.basis === 'count')) {
      const target = g.type === 'streak' ? Number(g.cadence?.timesPerPeriod) || 1 : Number(g.targetValue) || 0
      if (!target) continue
      const days = (set) => {
        const list = inSet(set).filter((e) => sub !== 'number' || (Number(e.value?.value) || 0) > 0)
        return g.type === 'streak' ? new Set(list.map((e) => e.value?.date)).size : list.length
      }
      value = `${days(thisWeek)} of ${target} · last week ${days(lastWeek)}`
    } else if (g.type === 'reach' && g.aggregation === 'sum' && g.targetValue != null) {
      if (sub === 'time') {
        const sum = (set) => inSet(set).reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
        value = `${formatDurationPadded(sum(thisWeek))} of ${formatDurationPadded(Number(g.targetValue) || 0)} · last week ${formatDurationPadded(sum(lastWeek))}`
      } else if (sub === 'number') {
        const scale = t.value?.scale || 0
        const sum = (set) => inSet(set).reduce((n, e) => n + fromStored(Number(e.value?.value) || 0, scale), 0)
        const short = (n) => (scale > 0 ? formatFixed(n, Math.min(scale, 3), { trim: true }) : figure(n, scale))
        const target = fromStored(Number(g.targetValue) || 0, scale)
        const unit = unitFor(t, target)
        // This week's figure as the tracker's row reads it ("0", "5.0"); the
        // target as short as it is true ("20"). A measured one in its reader's units.
        const bare = (n) => measuredFigure(t, n, { bare: true })
        const of = measuredFigure(t, target, { trim: true })
        value =
          of != null
            ? zeroOf(`${bare(sum(thisWeek))} of ${of}`) + ` · last week ${bare(sum(lastWeek))}`
            : zeroOf(`${figure(sum(thisWeek), scale)} of ${short(target)}${unit ? ` ${unit}` : ''}`) + ` · last week ${figure(sum(lastWeek), scale)}`
      }
    }
    if (value) out.push({ uri: t.uri, name: t.value?.name || 'Untitled', color: colorIdOf(t), emoji: emojiFor(t), value })
  }
  return out
}

/* ==========================================================================
   The week ledger (DD1)
   ========================================================================== */

const WEEKDAY_LONG = DAY_LONG

// A kept.ledgerRows cell as a ui/Ledger cell. `pending`: the tracker is still
// to come today (a dashed cell, or today's figure "so far").
function ledgerCell(c, pending, pendingWords) {
  switch (c.mark) {
    case 'figure':
      if (c.today && pending) return { kind: 'partial', text: c.figure }
      return { kind: 'value', text: c.figure }
    case 'done':
      return { kind: 'done', sr: c.text || 'Done' }
    case 'not-done':
      return { kind: 'nothing', sr: c.text || 'Not done' }
    case 'note':
      return { kind: 'note', sr: c.text || 'A note' }
    case 'pending':
      // Today with nothing yet: dashed when a check-in still asks for it,
      // else blank like the days ahead (an outline would read as missed).
      return pending ? { kind: 'pending', sr: pendingWords } : { kind: 'future', sr: 'Nothing yet' }
    case 'future':
      return { kind: 'future', sr: 'Not yet' }
    default:
      return { kind: 'nothing' }
  }
}

/**
 * The ledger's "This week" figure: kept.weekSummary's, with two of DD1's
 * readings it doesn't give: a weekly streak counts its days against the
 * times a week ("2 of 3", Strength), a yes/no to do so many times a month or
 * a year names which ("1 of 4 in Oct", D-74), and a daily target drops its
 * unit ("4 days at 8", the column is 118px).
 */
export function weekFigure(tracker, entries, summary, win, now) {
  const g = hasActiveGoal(tracker) ? goalOf(tracker) : null
  const per = Number(g?.cadence?.timesPerPeriod)
  if (g?.type === 'streak' && g.cadence?.frequency === 'weekly' && per > 0) {
    const todayKey = dayKey(now)
    const keys = new Set(win.cols.map((c) => c.key).filter((k) => k <= todayKey))
    const sub = substrateOf(tracker)
    const kept = (entries || []).filter((e) => keys.has(e?.value?.date) && (sub !== 'number' || (Number(e.value?.value) || 0) > 0))
    // A workout counts its rows, as its row and its page do ("2 of 3 runs").
    if (isWorkout(tracker)) return `${kept.length} of ${per}`
    const days = new Set(kept.map((e) => e.value.date)).size
    return `${days} of ${per}`
  }
  const times = timesReading(tracker, entries, { now })
  if (times) return timesInWeek(times, now)
  // The unit the summary printed (a measured one's in its reader's units).
  const unit = figureUnit(tracker)
  // Zero reads as the phone's "A new week" does: "0 days at 8", "0 of 20 km".
  let out = zeroOf(String(summary || '').replace(/^No days at /, '0 days at '))
  if (unit && /^\d+ days? at /.test(out) && out.endsWith(` ${unit}`)) out = out.slice(0, -unit.length - 1)
  return out
}

/** "Resting pulse is in a private space.", "Resting pulse and Crew km are in private spaces." (the not-encrypted sentence follows it). */
export function spaceSentence(names) {
  const n = (names || []).filter(Boolean)
  if (!n.length) return ''
  if (n.length === 1) return `${n[0]} is in a private space.`
  return `${n.length <= 3 ? listWords(n) : `${n.length} of these`} are in private spaces.`
}

/** "Mood is off your profile. The rest is public." from the rows' actual visibility. */
export function visibilitySentence(rows) {
  const off = rows.filter((r) => r.offProfile).map((r) => r.name)
  if (!rows.length) return ''
  if (!off.length) return 'All of these are public.'
  if (off.length === rows.length) return rows.length === 1 ? `${off[0]} is off your profile.` : 'All of these are off your profile.'
  const shown = off.length <= 3 ? listWords(off) : `${off.length} of these`
  return `${shown} ${off.length === 1 ? 'is' : 'are'} off your profile. The rest is public.`
}

/**
 * The desktop week (DD1 "This week"): Monday to Sunday, one row per tracker
 * grouped by check-in in the order they come up (`order`: check-in ids,
 * soonest first; a tracker sits in the first group that asks it), then "Not
 * in a check-in". Projects, archived trackers and trackers in a space are left
 * out (a space has its own sentence, P6.10). Returns the ui/Ledger props:
 * { caption, days, groups, footnote, footnoteKind, words, empty }.
 */
export function weekLedger({ trackers = [], entriesByTracker = {}, config = null, order = [], pending = new Set(), pendingWord = 'tonight', now, hrefFor = () => undefined, partsState }) {
  if (!validDate(now)) return { caption: '', days: [], groups: [], footnote: '', footnoteKind: 'public', words: {}, empty: true }
  const win = weekWindow(now, now)
  const days = win.cols.map((c) => {
    const d = new Date(`${c.key}T12:00:00`)
    return c.today ? { short: 'Today', long: 'Today', today: true } : { short: dayName(d), long: `${WEEKDAY_LONG[d.getDay()]} ${d.getDate()}` }
  })
  const inSpace = (t) => isSpaceUri(t?.uri) || !!t?.space
  const usable = (t) => live(t) && substrateOf(t) !== 'project' && !inSpace(t)
  const byUri = new Map((trackers || []).filter(usable).map((t) => [t.uri, t]))
  const spacesLeftOut = (trackers || []).some((t) => live(t) && substrateOf(t) !== 'project' && inSpace(t))
  const { list } = configOf(config)
  const ids = [...order.filter((id) => list.some((c) => c.id === id)), ...list.map((c) => c.id).filter((id) => !order.includes(id))]
  const used = new Set()
  const pendingWords = `Still to come ${pendingWord}`
  const ctx = { trackers, entriesByTracker, partsState }
  const rowsFor = (ts) =>
    ledgerRows(ts, entriesByTracker, { window: win, now, ctx }).map((r, i) => ({
      id: r.id,
      name: r.name,
      color: colorIdOf(ts[i]),
      emoji: emojiFor(ts[i]),
      offProfile: ts[i].value?.visibility !== 'public',
      href: hrefFor(ts[i]),
      cells: r.cells.map((c) => ledgerCell(c, pending.has(r.trackerUri), pendingWords)),
      summary: weekFigure(ts[i], entriesOf(entriesByTracker, ts[i].uri), r.week, win, now),
    }))

  const groups = []
  for (const id of ids) {
    const c = list.find((x) => x.id === id)
    const ts = []
    for (const u of Array.isArray(c.trackers) ? c.trackers : []) {
      const t = byUri.get(u)
      if (t && !used.has(u)) {
        used.add(u)
        ts.push(t)
      }
    }
    if (ts.length) groups.push({ id, title: checkinTitle(c), rows: rowsFor(ts) })
  }
  const rest = (trackers || []).filter((t) => byUri.has(t.uri) && !used.has(t.uri))
  if (rest.length) groups.push({ id: 'none', title: groups.length ? 'Not in a check-in' : undefined, rows: rowsFor(rest) })

  const rows = groups.flatMap((g) => g.rows)
  const anyPending = rows.some((r) => r.cells.some((c) => c.kind === 'pending' || c.kind === 'partial'))
  const sentence = visibilitySentence(rows)
  const footnote = [sentence, anyPending ? `Dashed days are still to come ${pendingWord}.` : ''].filter(Boolean).join(' ')
  return {
    caption: `${spacesLeftOut ? 'Your trackers outside spaces' : 'Every tracker'}, Monday to Sunday${groups.length > 1 || list.length ? ', grouped by check-in' : ''}`,
    days,
    groups,
    footnote,
    footnoteKind: rows.some((r) => r.offProfile) ? 'off-profile' : 'public',
    words: { pending: pendingWords },
    empty: rows.length === 0,
  }
}

/* ==========================================================================
   Friends today (the rail, the phone strip)
   ========================================================================== */

// When an item was logged, or counted where it is stamped with its day alone (ms, or NaN).
const itemAt = (it) => (isDayOnly(it) ? (countedAt(it) ?? NaN) : Date.parse(it?.createdAt || it?.startedAt || ''))

const itemDay = (it) => {
  const t = itemAt(it)
  return Number.isFinite(t) ? dayKey(new Date(t)) : it?.date || null
}

/**
 * The people you follow who logged something today, latest first:
 * [{ did, name, handle, avatar, what, time, count }]. `what` names what they
 * logged, each tracker once in the order it happened, with its figure for an
 * amount or a time ("Run 8.4 km, Water, Meditate"); never a score (spec 2.5).
 * `time` is the latest one's, an automatic figure's when it was counted
 * (dates.js#countedAt); '' when none can be told, and they come last.
 * Your own items and backfilled ones are left out.
 */
export function friendsToday(items, now, myDid = null) {
  if (!validDate(now)) return []
  const today = dayKey(now)
  const people = new Map()
  for (const it of Array.isArray(items) ? items : []) {
    if (!it?.actorDid || it.actorDid === myDid || itemDay(it) !== today) continue
    const p = people.get(it.actorDid) || {
      did: it.actorDid,
      name: it.actorName || (it.actorHandle ? `@${it.actorHandle}` : 'Someone'),
      handle: it.actorHandle || '',
      avatar: it.actorAvatar || '',
      items: [],
    }
    p.items.push(it)
    people.set(it.actorDid, p)
  }
  const out = []
  for (const p of people.values()) {
    const at = new Map(p.items.map((it) => [it, itemAt(it) || 0]))
    const sorted = p.items.slice().sort((a, b) => at.get(a) - at.get(b))
    const tracks = new Map()
    for (const it of sorted) {
      const k = it.trackerUri || it.name
      const cur = tracks.get(k) || { name: it.name || 'a tracker', items: [] }
      cur.items.push(it)
      tracks.set(k, cur)
    }
    const what = [...tracks.values()]
      .map(({ name, items: its }) => {
        const first = its[0]
        if (first.substrate === 'time') return `${name} ${formatDurationPadded(its.reduce((n, x) => n + (Number(x.value) || 0), 0))}`
        // A workout: the distance its public rows carry, in your units ("Running 10.2 km").
        if (first.substrate === 'dataset' && isWorkout(itemTracker(first))) {
          const m = workoutDistanceOf(its)
          return m ? `${name} ${m}` : name
        }
        if (first.substrate === 'number' && (first.inputMethod || 'value') === 'value' && first.value != null) {
          const last = its[its.length - 1]
          // A measured amount in your units, whatever theirs (D-25).
          const holder = itemTracker(last)
          const m = measuredFigureStored(holder, last.value)
          if (m) return `${name} ${m}`
          const real = fromStored(Number(last.value) || 0, last.scale || 0)
          const unit = unitFor(holder, real)
          return `${name} ${figure(real, last.scale || 0)}${unit ? ` ${unit}` : ''}`
        }
        return name
      })
      .join(', ')
    const latest = at.get(sorted[sorted.length - 1])
    out.push({ did: p.did, name: p.name, handle: p.handle, avatar: p.avatar, what, time: latest ? clockTime(latest) : '', count: sorted.length, latest })
  }
  return out.sort((a, b) => b.latest - a.latest)
}

// The distance a friend's workout items carry, summed, in the reader's units
// ("10.2 km"; a swim's metres or yards), from the public columns only
// (fieldPrivacy.js#broadcastFields over the item's tracker); '' with none.
function workoutDistanceOf(items) {
  let stored = 0
  let any = false
  for (const it of items) {
    const holder = itemTracker(it)
    const fv = broadcastFields(holder, it.fields || []).find((f) => f && f.key === 'distance')
    const n = Number(fv?.value)
    if (fv?.value == null || !Number.isFinite(n)) continue
    stored += n
    any = true
  }
  return any ? measuredFigureStored(itemTracker(items[items.length - 1]), stored, { field: 'distance' }) || '' : ''
}

/** What the friends strip and card say when the AppView's read failed (an error, with its icon). */
export const FRIENDS_FAILED = 'Friends’ check-ins didn’t load just now.'

/**
 * What the friends strip and card say when there are no rows, or '' when
 * there are rows to show, or null while loading. People already read stay
 * shown (offline, while a read runs again, after one that failed), as the
 * challenge card beside them keeps its standings. `configured` means the
 * AppView is set up, not that it is deployed (data-map §3.1), so an empty
 * read only says "no one checked in" once `live` (a read in this session
 * came back with something); offline it says so first; a read that didn't
 * come back (`failed`) says so (FRIENDS_FAILED), as the challenge card
 * beside it does, rather than passing for a dark AppView.
 */
export function friendsQuiet({ configured, following, loading, people, online = true, live = false, failed = false }) {
  if (!configured) return 'Friends’ check-ins are coming online.'
  if (!following) return 'Follow people to see their check-ins here.'
  if ((people || []).length) return ''
  if (!online) return 'Friends’ check-ins load when you’re online.'
  if (loading) return null
  return failed ? FRIENDS_FAILED : live ? 'No one you follow has checked in today.' : 'Friends’ check-ins are coming online.'
}

/**
 * Whether a day on which nobody had checked in, as read at `at`, may be said
 * again at `now` while it is being read again: for a few minutes, and never
 * over midnight.
 */
export function quietStands(at, now) {
  return at != null && Math.abs(now - at) < BRIEF_MS && dayKey(new Date(at)) === dayKey(now)
}

/** "3 people checked in today", "1 person checked in today". */
export function friendsCountText(n) {
  return `${plural(n, 'person', 'people')} checked in today`
}

/* ==========================================================================
   The challenge you're in (the rail)
   ========================================================================== */

const ORDINAL = (n) => {
  const s = ['th', 'st', 'nd', 'rd']
  const v = n % 100
  return `${n}${s[(v - 20) % 10] || s[v] || s[0]}`
}
export const ordinal = ORDINAL

/**
 * Which of your challenges the rail shows: the active ones you joined, the one
 * ending soonest, then the one joined first. `challengeOf(uri)` returns the
 * challenge record when it is known. Returns { participation, challenge } or null.
 */
export function pickChallenge(participations, challengeOf, lifecycleOf) {
  const list = (Array.isArray(participations) ? participations : [])
    .map((p) => ({ participation: p, challenge: challengeOf(p.value?.challenge) || null }))
    .filter((x) => x.participation?.value?.challenge)
  const active = list.filter((x) => x.challenge && lifecycleOf(x.challenge.value) === 'active')
  const endOf = (x) => {
    const t = Date.parse(x.challenge?.value?.endDate || '')
    return Number.isFinite(t) ? t : Infinity
  }
  const joined = (x) => String(x.participation.value?.createdAt || x.participation.rkey || '')
  active.sort((a, b) => endOf(a) - endOf(b) || joined(a).localeCompare(joined(b)))
  return active[0] || null
}

/**
 * The line under a challenge's name on Home's card: "Group challenge · 13
 * days left", its days counted as Groups counts them (`space` when it is in
 * one, `community` when it is one of the app's own, D-81).
 */
export function challengeMeta(v, { space = false, community = false, now = new Date() } = {}) {
  const kind = space ? 'Group challenge' : community ? 'Community challenge' : v?.visibility === 'public' ? 'Public challenge' : 'Challenge'
  return [kind, whenWords(v, now)].filter(Boolean).join(' · ')
}

/**
 * Your own figure in a challenge, where the rail has no standings to show:
 * "47.6 km", "5 days"; '' with nothing to read (a range with nothing logged in
 * its days, a column the form no longer has, a tracker that stopped counting),
 * which is no figure rather than a 0. `fmt` formats it, `unit` follows it.
 */
export function ownFigure(status, { fmt = String, unit = '' } = {}) {
  if (!status || status.stopped || status.indeterminate || status.current == null) return ''
  const n = Number(status.current)
  if (!Number.isFinite(n)) return ''
  return `${fmt(n)}${unit ? ` ${unit}` : ''}`
}

/**
 * The words around a challenge's standings, ranks not names (spec 2.5):
 * "4.4 km to 2nd.", "6.3 km ahead of 2nd.", "Level with 2nd.". `ranked` is
 * utils/groups.js#rankRows output ([{ you, current, rank }], real numbers,
 * ties sharing a rank), `v` the challenge record (its goal decides whether
 * lower is better). The words are
 * utils/groups.js#gapWords, which the challenge's page uses, with the rail's
 * full stop, so the two never disagree (a 1st everyone on the board shares
 * is "Level with 1st.").
 */
export function rankLine(ranked, v) {
  const words = gapWords(ranked, v)
  return words ? `${words}.` : ''
}

