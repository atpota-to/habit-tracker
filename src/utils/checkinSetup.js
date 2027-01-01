// Check-in setup: the pure model behind /check-ins and /check-ins/:id (plan
// P3.9; decisions D-1, D-2, D-11, D-15, D-18).
//
// A check-in's SHAPE lives in the public setup record (name, ordered
// trackers, schedule kind/count/period/days, paused); its clock times and
// random window live on this device (state/checkinDevice.js), never on the
// PDS. This file turns the two into what the screens show (a schedule in
// words, a row) and into an editable draft, and turns the draft back into
// the record's schedule and this device's settings.
//
// No React, no store, no Date.now(): `now` is always an argument, so
// scripts/check-checkin-setup.mjs runs it under plain Node. Weeks start on
// Monday (D-18), and weekdays are ISO (1 = Monday ... 7 = Sunday), the
// lexicon's `schedule.days`.

import { DEFAULT_RANDOM_WINDOW, MAX_COUNT, SCHEDULE_KINDS, parseClock } from './checkin.js'
import { hasConnection } from './connection.js'
import { isPrivateCheckin, mayAskAbout } from './privateCheckins.js'
import { isSpaceUri } from './spaceUri.js'
import { colorIdOf } from './trackerGlyph.js'
import { sourceName } from './trackerPage.js'
import { isReadOnly } from './limits.js'
import { clockSpan, clockTime } from './timeOfDay.js'

/** Monday first (D-18). */
export const WEEKDAYS = [
  { value: 1, short: 'Mon', long: 'Monday' },
  { value: 2, short: 'Tue', long: 'Tuesday' },
  { value: 3, short: 'Wed', long: 'Wednesday' },
  { value: 4, short: 'Thu', long: 'Thursday' },
  { value: 5, short: 'Fri', long: 'Friday' },
  { value: 6, short: 'Sat', long: 'Saturday' },
  { value: 7, short: 'Sun', long: 'Sunday' },
]
export const ALL_DAYS = [1, 2, 3, 4, 5, 6, 7]

/** The four schedule kinds (D-11) in plain words, in the order the form offers them. */
export const SETUP_KINDS = [
  { value: 'times', title: 'At set times', description: 'On the days you pick' },
  { value: 'random', title: 'At random moments', description: 'A few times a day inside a window, for sampling something like mood' },
  { value: 'count', title: 'A number of times', description: 'Per day or per week, whenever you like' },
  { value: 'anytime', title: 'When you start it', description: 'No schedule' },
]

/**
 * The one privacy sentence beside a public check-in (spec §7): anyone can read
 * the occurrence records, when each was done and what got a no included
 * (D-2), but never the clock times set here (D-1, D-50). True with reminders
 * on or off, so every screen shows this one.
 */
export const PRIVACY_LINE = 'Anyone can see when you check in and what you skip. The times you set aren’t public.'

/** The line under the list: PRIVACY_LINE, about the public ones alone where some are private (D-50), '' where all are. */
export function listPrivacyLine(checkins) {
  const list = (checkins || []).filter(Boolean)
  if (!list.some(isPrivateCheckin)) return PRIVACY_LINE
  return list.every(isPrivateCheckin) ? '' : 'Anyone can see when you do a public check-in and what you skip. The times you set aren’t public.'
}

/**
 * Lexicon limits the form enforces (state/trackerStore.js clamps to the same:
 * a 33rd check-in is refused, a 65th tracker URI dropped).
 */
export const NAME_MAX = 64
export const MAX_TIMES = MAX_COUNT
export const MAX_CHECKINS = 32
export const MAX_CHECKIN_TRACKERS = 64

const DAY_RE = /^(\d{4})-(\d{2})-(\d{2})$/
const CLOCK_RE = /^([01]?\d|2[0-3]):([0-5]\d)$/

const pad = (n) => String(n).padStart(2, '0')
const validDate = (d) => d instanceof Date && !Number.isNaN(d.getTime())
const clampCount = (n, fallback = 1) => {
  const x = Math.trunc(Number(n))
  return Number.isFinite(x) ? Math.max(1, Math.min(MAX_COUNT, x)) : fallback
}

/* ==========================================================================
   Words
   ========================================================================== */

/** 1 'Once', 2 'Twice', else '3 times'. */
export function howMany(n) {
  const c = clampCount(n)
  if (c === 1) return 'Once'
  if (c === 2) return 'Twice'
  return `${c} times`
}

/** 'a' · 'a and b' · 'a, b and c'. */
export function joinWords(list) {
  const xs = (list || []).filter((x) => x != null && x !== '')
  if (xs.length <= 1) return xs.join('')
  return `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`
}

/** 'HH:MM', or null (accepts '7:00', returns '07:00'). */
export function cleanClock(t) {
  const m = CLOCK_RE.exec(String(t ?? '').trim())
  return m ? `${pad(m[1])}:${m[2]}` : null
}

/** Valid clock times, de-duplicated and sorted, at most MAX_TIMES. */
export function cleanTimes(list) {
  return [...new Set((Array.isArray(list) ? list : []).map(cleanClock).filter(Boolean))].sort().slice(0, MAX_TIMES)
}

/** Valid ISO weekdays, de-duplicated and sorted. */
export function cleanDays(list) {
  return [...new Set((Array.isArray(list) ? list : []).map((d) => Math.trunc(Number(d))))].filter((d) => d >= 1 && d <= 7).sort((a, b) => a - b)
}

/**
 * The days a schedule runs on, two ways round:
 *   lead  'Every day' | 'Weekdays' | 'Weekends' | 'Mon, Wed and Fri'
 *   tail  'every day' | 'on weekdays' | 'on weekends' | 'on Mon, Wed and Fri'
 * Absent or empty `days` is every day (the lexicon's rule).
 */
export function daysPhrase(days) {
  const d = cleanDays(days)
  const key = d.join(',')
  if (!d.length || d.length === 7) return { lead: 'Every day', tail: 'every day', every: true }
  if (key === '1,2,3,4,5') return { lead: 'Weekdays', tail: 'on weekdays', every: false }
  if (key === '6,7') return { lead: 'Weekends', tail: 'on weekends', every: false }
  const names = joinWords(d.map((x) => WEEKDAYS[x - 1].short))
  return { lead: names, tail: `on ${names}`, every: false }
}

/** This device's random window as { from, to }, or the default (D-11's 10:00 to 20:00). */
export function windowOf(device) {
  const w = device?.window
  const from = cleanClock(w?.from ?? w?.start)
  const to = cleanClock(w?.to ?? w?.end)
  if (from && to && from !== to) return { from, to }
  return { from: DEFAULT_RANDOM_WINDOW.start, to: DEFAULT_RANDOM_WINDOW.end }
}

/**
 * When a check-in asks, in words, from its schedule and this device's
 * settings for it (`device`: { times?, window? }):
 *   times    'Every day at 8:30 PM' · 'Weekdays at 7:00 AM and 12:30 PM' ·
 *            'Every day · no time on this device yet'
 *   random   '3 times between 10:00 AM and 8:00 PM' (+ ' on weekdays')
 *   count    'Twice a week' · 'Once a day'
 *   anytime  'When you start it' (also any kind this client doesn't know)
 * Pausing is said separately (checkinRow's `paused`). Nothing here promises
 * a reminder (spec §10.10).
 */
export function scheduleWords(checkin, device = {}) {
  const sc = checkin?.schedule && typeof checkin.schedule === 'object' ? checkin.schedule : {}
  const kind = SCHEDULE_KINDS.includes(sc.kind) ? sc.kind : 'anytime'
  const count = clampCount(sc.count)
  const days = daysPhrase(sc.days)
  if (kind === 'times') {
    // The model asks the earliest `count` device times (utils/checkin.js#occurrencesFor);
    // a slot with none is still asked, just without a set time here.
    const times = cleanTimes(device?.times).slice(0, count)
    if (!times.length) return `${days.lead} · ${count > 1 ? 'no times' : 'no time'} on this device yet`
    const missing = count - times.length
    const more = missing > 0 ? ` · ${missing === 1 ? 'one' : missing} more with no time on this device yet` : ''
    return `${days.lead} at ${joinWords(times.map((t) => clockTime(t)))}${more}`
  }
  if (kind === 'random') {
    const w = windowOf(device)
    const { from, to } = clockSpan(w.from, w.to)
    return `${howMany(count)} between ${from} and ${to}${days.every ? '' : ` ${days.tail}`}`
  }
  if (kind === 'count') return `${howMany(count)} a ${sc.period === 'week' ? 'week' : 'day'}`
  return 'When you start it'
}

/** 'No trackers' · '1 tracker' · '6 trackers'. */
export function trackerCount(n) {
  const c = Math.max(0, Math.trunc(Number(n) || 0))
  if (!c) return 'No trackers'
  return `${c} ${c === 1 ? 'tracker' : 'trackers'}`
}

const isLive = (t) => !!t && !isReadOnly(t)
// In a space this check-in can't ask about (`apart`: the check-in is private).
const outOfReach = (t, apart) => !!t && (!!t.space || isSpaceUri(t.uri)) && !mayAskAbout({ private: apart }, isSpaceUri(t.uri) ? t.uri : t.space)

/**
 * Can a check-in ask this tracker? The one rule the setup shares with the
 * flow (utils/checkin.js#classify, utils/checkinFlow.js#sequenceFor):
 * present, not archived nor past the free limit (D-43), not auto-tracked (a
 * connected tracker fills itself in, so no card asks it), and not in a space,
 * unless the check-in is private (`apart`, D-50) and the space is your own.
 */
export const canAsk = (t, apart = false) => isLive(t) && !outOfReach(t, apart) && !hasConnection(t)

/**
 * The check-ins that could ask about a tracker kept in `space` ('personal',
 * 'group', null for a public one), and, when none could, why in words (D-50).
 */
export function checkinsOpenTo(space, checkins) {
  const list = (checkins || []).filter((c) => c && typeof c.id === 'string')
  if (!space) return { list, why: '' }
  if (space !== 'personal') return { list: [], why: 'In a group’s space, so a check-in can’t ask about it. Log it yourself from Trackers.' }
  const mine = list.filter(isPrivateCheckin)
  return { list: mine, why: mine.length ? '' : 'Only a private check-in can ask about a private tracker, and you have none yet.' }
}

/**
 * The trackers a check-in will actually ask about (canAsk), in order, once
 * each. Missing ones are skipped at read time, never rewritten (lexicon).
 */
export function askedTrackers(checkin, trackersByUri) {
  const out = []
  for (const uri of Array.isArray(checkin?.trackers) ? checkin.trackers : []) {
    const t = trackersByUri?.get?.(uri)
    if (canAsk(t, isPrivateCheckin(checkin)) && !out.includes(t)) out.push(t)
  }
  return out
}

/** A check-in's name, or the stand-in for one without. */
export const checkinName = (checkin) => String(checkin?.name || '').trim() || 'Untitled'

/**
 * One row of the check-in list: { id, title, subtitle, paused, count }.
 * subtitle = 'Every day at 8:30 PM · 6 trackers', and ' · private space' on a
 * private one; `paused` is this check-in's own pause (the account-wide one is
 * said once, above the list).
 */
export function checkinRow(checkin, device, trackersByUri) {
  const count = trackersByUri ? askedTrackers(checkin, trackersByUri).length : (checkin?.trackers || []).length
  return {
    id: checkin?.id,
    title: checkinName(checkin),
    subtitle: `${scheduleWords(checkin, device)} · ${trackerCount(count)}${isPrivateCheckin(checkin) ? ' · private space' : ''}`,
    paused: checkin?.paused === true,
    count,
  }
}

/* ==========================================================================
   Pausing every check-in (the setup's pausedUntil)
   ========================================================================== */

function parseDay(key) {
  const m = DAY_RE.exec(String(key || ''))
  if (!m) return null
  const d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]))
  return d.getFullYear() === Number(m[1]) && d.getMonth() === Number(m[2]) - 1 && d.getDate() === Number(m[3]) ? d : null
}

/** 'YYYY-MM-DD' of the local day `n` days after `now`. */
export function dayAfter(now, n = 1) {
  if (!validDate(now)) return ''
  const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + n)
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
}

/** The instant a pause chosen as a day ends: that day's local midnight, or null. */
export function pauseEndFor(dayKey) {
  return parseDay(dayKey)
}

/**
 * The day a pause ends in the user's locale (spec §7; en-GB draws
 * 'Monday 26 October'), with the year when it isn't `now`'s, plus ', 2:00 PM'
 * when not at midnight. `locale` is for the check script.
 */
export function untilWords(until, now, locale) {
  const d = validDate(until) ? until : typeof until === 'string' ? new Date(until) : null
  if (!validDate(d)) return ''
  const otherYear = validDate(now) && now.getFullYear() !== d.getFullYear()
  const day = d.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long', ...(otherYear ? { year: 'numeric' } : {}) })
  const clock = d.getHours() || d.getMinutes() ? `, ${clockTime(d)}` : ''
  return `${day}${clock}`
}

/** The account-wide pause: { paused, until: Date | null }. Past or malformed is not paused. */
export function pauseState(config, now) {
  const raw = config?.value?.pausedUntil
  const t = typeof raw === 'string' ? Date.parse(raw) : NaN
  if (!Number.isFinite(t) || !validDate(now) || t <= now.getTime()) return { paused: false, until: null }
  return { paused: true, until: new Date(t) }
}

/* ==========================================================================
   The form's draft
   ========================================================================== */

const DEFAULTS = { draws: 3, perPeriod: 2, period: 'week' }

/**
 * A time for a new check-in's first field: 20:30, else 07:00 when 20:30 is
 * taken on this device, else 12:00, else empty.
 */
export function suggestTime(takenTimes = []) {
  const taken = new Set(cleanTimes(takenTimes))
  return ['20:30', '07:00', '12:00'].find((t) => !taken.has(t)) || ''
}

const NAME_FOR_TIME = { '07:00': 'Morning', '12:00': 'Midday', '20:30': 'Evening' }
const NAMES = ['Evening', 'Morning', 'Midday', 'Night', 'Weekend review']

/**
 * A name to suggest (the Name field's placeholder, the "like Evening" of its
 * error): the one that goes with `time` (07:00 Morning, 12:00 Midday, 20:30
 * Evening), else the first of Evening, Morning, Midday, Night and Weekend
 * review that no other check-in uses; '' when all are taken.
 */
export function suggestName(usedNames = [], time = '') {
  const taken = new Set((usedNames || []).map((n) => String(n || '').trim().toLowerCase()))
  const first = NAME_FOR_TIME[cleanClock(time)]
  return [first, ...NAMES].filter(Boolean).find((n) => !taken.has(n.toLowerCase())) || ''
}

/**
 * The editable draft for a check-in (or a new one when `checkin` is null):
 *   { name, trackers: at-uri[] (ask order, hidden ones kept in place), kind,
 *     times: string[] (the slots of a `times` schedule, '' = no time on this
 *     device), spare: boolean[] (beside `times`), timesCount, days:
 *     number[], draws, window: { from, to }, perPeriod, period, paused,
 *     private (D-50: kept in your private space),
 *     prompts: { [uri]: string } (only the questions edited on this page),
 *     original: the stored schedule (kept whole for a kind this client
 *     doesn't know) }
 * `timesCount` is the record's count of a stored `times` check-in (D-11: how
 * many times a day, shared by every device), or null when there is none yet
 * (a new check-in, or one that isn't `times`): then the filled-in times are
 * the count. A slot this device has no time for stays a slot (D-1's second
 * device), and every time this device has is shown, even past `count`: those
 * past it are `spare` (they add nothing to the count; the model asks the
 * earliest `count` times), the rest are the count's own slots, so
 * timesCount is always how many slots aren't spare.
 * `device` is this device's settings for it; `suggest` the first time a new
 * `times` check-in offers.
 */
export function draftFrom(checkin, device = {}, { suggest = '20:30' } = {}) {
  const sc = checkin?.schedule && typeof checkin.schedule === 'object' ? checkin.schedule : {}
  const kind = checkin ? (typeof sc.kind === 'string' && sc.kind ? sc.kind : 'anytime') : 'times'
  const count = clampCount(sc.count)
  const days = cleanDays(sc.days)
  const deviceTimes = cleanTimes(device?.times)
  let times
  let timesCount = null
  if (!checkin) times = [suggest || '']
  else if (kind === 'times') {
    timesCount = count
    times = [...deviceTimes]
    while (times.length < Math.min(count, MAX_TIMES)) times.push('')
  } else times = deviceTimes.length ? deviceTimes : [suggest || '']
  return {
    name: String(checkin?.name || ''),
    trackers: Array.isArray(checkin?.trackers) ? checkin.trackers.filter((u) => typeof u === 'string') : [],
    kind,
    times,
    // The device times are sorted, so the spare ones are the latest.
    spare: times.map((_, i) => timesCount != null && i >= timesCount),
    timesCount,
    days: days.length ? days : [...ALL_DAYS],
    draws: kind === 'random' ? count : DEFAULTS.draws,
    window: windowOf(device),
    perPeriod: kind === 'count' ? count : DEFAULTS.perPeriod,
    period: kind === 'count' ? (sc.period === 'week' ? 'week' : 'day') : DEFAULTS.period,
    paused: checkin?.paused === true,
    private: isPrivateCheckin(checkin),
    prompts: {},
    original: checkin ? sc : null,
  }
}

/**
 * The draft's spare flags, one per slot. A draft made by hand (no flags, or
 * flags that no longer line up) treats the slots past the count as spare,
 * which is how draftFrom lays them out.
 */
function spareOf(d) {
  const times = Array.isArray(d?.times) ? d.times : []
  if (Array.isArray(d?.spare) && d.spare.length === times.length) return d.spare.map(Boolean)
  const c = d?.timesCount == null ? Infinity : clampCount(d.timesCount)
  return times.map((_, i) => i >= c)
}

/**
 * Add a time slot, or take slot `i` out: the patch for the draft (null when
 * there is nothing to do). Only here does a stored `times` check-in's count
 * change, and only by the slot itself, never to how many slots this device
 * shows (it can show more than the count):
 *   add        a new slot of the count's own: it asks one more time a day
 *   take out   one of the count's own slots: it asks one fewer, never fewer
 *              than once (a spare one then becomes the count's own); a
 *              spare one: the count stays, since it was never asked
 * So taking a time out never makes it ask more often, and adding a slot and
 * taking the same one out again leaves the draft as it was.
 */
export function addTimeSlot(d) {
  const times = [...(d?.times || [])]
  if (times.length >= MAX_TIMES) return null
  const spare = [...spareOf(d), false]
  times.push('')
  return { times, spare, timesCount: d?.timesCount == null ? null : Math.min(MAX_TIMES, clampCount(d.timesCount) + 1) }
}
export function removeTimeSlot(d, i) {
  const before = Array.isArray(d?.times) ? d.times : []
  if (!Number.isInteger(i) || i < 0 || i >= before.length) return null
  const flags = spareOf(d)
  let times = before.filter((_, j) => j !== i)
  let spare = flags.filter((_, j) => j !== i)
  if (!times.length) {
    times = ['']
    spare = [false]
  }
  if (d?.timesCount == null) return { times, spare: spare.map(() => false), timesCount: null }
  let count = clampCount(d.timesCount) - (flags[i] ? 0 : 1)
  if (count < 1 || !spare.includes(false)) {
    count = Math.max(1, count)
    if (!spare.includes(false)) spare[0] = false
  }
  return { times, spare, timesCount: Math.min(count, times.length) }
}

/**
 * A line under the times of a stored `times` check-in, when its slots and
 * this device's times don't line up one to one ('' otherwise):
 *   more times than the count   'It asks once a day, so this device uses the earliest one.'
 *   fewer times than the count  'A time left empty isn’t set on this device, so that one shows up when you open the app.'
 * With exactly `count` times an empty slot asks nothing (the model asks the
 * earliest `count` times), so it gets no line.
 */
export function timesNote(d) {
  if (d?.kind !== 'times' || d.timesCount == null) return ''
  const c = clampCount(d.timesCount)
  const filled = cleanTimes(d.times).length
  if (filled > c) return `It asks ${howMany(c).toLowerCase()} a day, so this device uses the earliest ${c === 1 ? 'one' : c}.`
  if (filled < c) return 'A time left empty isn’t set on this device, so that one shows up when you open the app.'
  return ''
}

const everyDay = (days) => cleanDays(days).length === 7

/**
 * The draft's schedule in the lexicon's shape (D-11): never a clock time.
 * `days` is left out for every day. A `times` count is the stored one
 * (draft.timesCount, changed only by adding or taking out a slot), else how
 * many times were filled in.
 */
export function scheduleFromDraft(d) {
  const days = cleanDays(d?.days)
  const withDays = (s) => (days.length && !everyDay(days) ? { ...s, days } : s)
  switch (d?.kind) {
    case 'times':
      return withDays({ kind: 'times', count: d.timesCount != null ? clampCount(d.timesCount) : clampCount(cleanTimes(d.times).length || 1) })
    case 'random':
      return withDays({ kind: 'random', count: clampCount(d.draws, DEFAULTS.draws) })
    case 'count':
      return { kind: 'count', count: clampCount(d.perPeriod, DEFAULTS.perPeriod), period: d.period === 'week' ? 'week' : 'day' }
    case 'anytime':
      return { kind: 'anytime' }
    default:
      // A kind a newer client wrote: keep it whole.
      return d?.original && typeof d.original === 'object' ? d.original : { kind: 'anytime' }
  }
}

/**
 * What this device keeps for the check-in (state/checkinDevice.js#setCheckinDevice):
 * every time of a `times` schedule this device has (never cut to the count:
 * the model asks the earliest `count` of them), the window of a `random`
 * one; null clears the one the kind doesn't use.
 */
export function deviceFromDraft(d) {
  if (d?.kind === 'times') return { times: cleanTimes(d.times), window: null }
  if (d?.kind === 'random') return { times: null, window: { from: cleanClock(d.window?.from), to: cleanClock(d.window?.to) } }
  if (SCHEDULE_KINDS.includes(d?.kind)) return { times: null, window: null }
  return {} // an unknown kind: touch nothing here
}

/**
 * The questions this page changed, against the trackers they belong to:
 * [{ tracker, prompt }]. Only a question edited here (in `d.prompts`) and
 * still different from the tracker's own is written, so a question changed
 * on another device is never put back.
 */
export function promptChanges(d, trackersByUri) {
  const out = []
  for (const uri of d?.trackers || []) {
    const t = trackersByUri?.get?.(uri)
    if (!t || !Object.prototype.hasOwnProperty.call(d.prompts || {}, uri)) continue
    const next = String(d.prompts[uri] || '').trim()
    const cur = String(t.value?.prompt || '').trim()
    if (next !== cur) out.push({ tracker: t, prompt: next })
  }
  return out
}

/**
 * Comparable form of a draft (what Save would write to the record and this
 * device), for "is anything unsaved". The questions are promptChanges'.
 */
export function draftKey(d) {
  if (!d) return ''
  return JSON.stringify({
    name: String(d.name || '').trim(),
    trackers: d.trackers || [],
    schedule: scheduleFromDraft(d),
    device: deviceFromDraft(d),
    paused: !!d.paused,
    private: !!d.private,
  })
}

/** Is anything in the draft unsaved, against the draft the page started from? */
export function isDirty(draft, initial, trackersByUri) {
  if (!draft) return false
  return draftKey(draft) !== draftKey(initial) || promptChanges(draft, trackersByUri).length > 0
}

/** The URIs Save would keep (the store's rule: what the check-in may ask about, once each). */
export function savedTrackerUris(list, apart = false) {
  const out = []
  for (const u of Array.isArray(list) ? list : []) {
    if (typeof u === 'string' && (u.startsWith('at://') || isSpaceUri(u)) && mayAskAbout({ private: apart }, u) && !out.includes(u)) out.push(u)
  }
  return out
}

/** The first field with an error, in the order the form shows them. */
export const ERROR_ORDER = ['name', 'trackers', 'times', 'days', 'window']

/**
 * What stops the draft saving, as { field: 'the words' } (empty when it can).
 *   asked     how many of its trackers it would actually ask about (canAsk)
 *   missing   how many of its URIs name trackers that are gone (they are kept,
 *             and count toward the 64)
 *   nameHint  the name to suggest ('Evening' by default; '' for none)
 * A `times` check-in needs a time only when the times are its count (a new
 * one, or one turned into `times` here); a stored one may have none on this
 * device (D-1's second device).
 */
export function validateDraft(d, { asked, missing = 0, nameHint = 'Evening' } = {}) {
  const errors = {}
  if (!String(d?.name || '').trim()) errors.name = nameHint ? `Give it a name, like ${nameHint}.` : 'Give it a name.'
  const n = asked ?? (d?.trackers || []).length
  const total = savedTrackerUris(d?.trackers, d?.private).length
  if (!n) errors.trackers = 'Pick at least one tracker to ask about.'
  else if (total > MAX_CHECKIN_TRACKERS) {
    const gone = missing > 0 ? `, counting ${missing} deleted ${missing === 1 ? 'one' : 'ones'} it still lists` : ''
    errors.trackers = `A check-in can ask up to ${MAX_CHECKIN_TRACKERS} trackers${gone}. Take ${total - MAX_CHECKIN_TRACKERS} out.`
  }
  if (d?.kind === 'times') {
    const filled = (d.times || []).map(cleanClock).filter(Boolean)
    if (d.timesCount == null && !filled.length) errors.times = `Add a time, like ${clockTime('20:30')}.`
    else if (new Set(filled).size < filled.length) errors.times = 'Two of the times are the same. Change one or take it out.'
  }
  if ((d?.kind === 'times' || d?.kind === 'random') && !cleanDays(d.days).length) errors.days = 'Pick at least one day.'
  if (d?.kind === 'random') {
    const from = cleanClock(d.window?.from)
    const to = cleanClock(d.window?.to)
    if (!from || !to) errors.window = 'Give the window a start and an end.'
    else if (from === to) errors.window = 'The window needs to end at a different time.'
  }
  return errors
}

/** Does a random window run past midnight (22:00 to 02:00)? */
export function windowCrossesMidnight(w) {
  const a = parseClock(cleanClock(w?.from))
  const b = parseClock(cleanClock(w?.to))
  return a != null && b != null && b < a
}

/* ==========================================================================
   The trackers in a check-in
   ========================================================================== */

/**
 * Why a check-in won't ask a tracker it lists or could list, in words for
 * the row ('' when it would ask it): in a space it can't ask about (a public
 * record must never hold a space URI, the leak rule), auto-tracked, or
 * archived.
 */
export function notAskedWhy(t, apart = false) {
  if (!t) return ''
  if (outOfReach(t, apart)) return outOfReach(t, true) ? 'In a group’s space, so a check-in can’t ask about it' : 'Private, so only a private check-in can ask about it'
  if (hasConnection(t)) return `Logs itself from ${sourceName(t.value?.connection?.collection)}, so a check-in doesn’t ask it`
  if (t.value?.archivedAt) return 'Archived, so it isn’t asked'
  if (t.overLimit) return 'Read only, so it isn’t asked'
  return ''
}

/**
 * Every tracker the form can offer, sorted by name, the ones that can't be
 * added last:
 *   [{ uri, name, color, included, blocked: 'space' | 'connected' | null,
 *      archived, connected, why }]
 * One in a space the check-in can't ask about is never added (`apart`: this
 * check-in is private); an auto-tracked one isn't either, but one already in
 * the check-in can be taken out. Archived trackers, and those past
 * the free limit (D-43), appear only while they are in the check-in (so you can
 * take them out).
 */
export function trackerChoices(trackers, included = [], apart = false) {
  const set = new Set(included)
  const rows = []
  for (const t of trackers || []) {
    if (!t?.uri) continue
    const away = outOfReach(t, apart)
    const on = set.has(t.uri) && !away
    const archived = isReadOnly(t)
    if (archived && !on) continue
    const connected = hasConnection(t)
    const blocked = away ? 'space' : connected && !on ? 'connected' : null
    rows.push({ uri: t.uri, name: String(t.value?.name || '').trim() || 'Untitled', color: colorIdOf(t), included: on, blocked, archived, connected, why: notAskedWhy(t, apart) })
  }
  return rows.sort((a, b) => (a.blocked ? 1 : 0) - (b.blocked ? 1 : 0) || a.name.localeCompare(b.name, 'en', { sensitivity: 'base' }) || a.uri.localeCompare(b.uri))
}

/**
 * The trackers in ask order that the form shows (present, not in a space it can't ask about),
 * as [{ uri, tracker, name, color, archived, connected, asked, why }];
 * `asked` is canAsk. URIs of missing trackers stay in the draft untouched,
 * so nothing is rewritten silently.
 */
export function orderRows(list, trackersByUri, apart = false) {
  const out = []
  for (const uri of list || []) {
    const t = trackersByUri?.get?.(uri)
    if (!t || outOfReach(t, apart) || out.some((r) => r.uri === uri)) continue
    const archived = isReadOnly(t)
    const connected = hasConnection(t)
    out.push({ uri, tracker: t, name: String(t.value?.name || '').trim() || 'Untitled', color: colorIdOf(t), archived, connected, asked: canAsk(t, apart), why: notAskedWhy(t, apart) })
  }
  return out
}

/** How many of a list's trackers a check-in would ask (canAsk), and how many of its URIs name trackers that are gone. */
export function trackerCounts(list, trackersByUri, apart = false) {
  const uris = savedTrackerUris(list, apart)
  let asked = 0
  let missing = 0
  for (const uri of uris) {
    const t = trackersByUri?.get?.(uri)
    if (!t) missing++
    else if (canAsk(t, apart)) asked++
  }
  return { asked, missing }
}

/**
 * What changing who sees a check-in does that its cards don't show, '' for
 * nothing: a public one drops the private trackers it asked about, and the
 * check-ins already done stay where they are. `stored` is the check-in as it
 * is (null for a new one), `hasPast` whether it has been done.
 */
export function privateMoveNote(d, stored, trackersByUri, hasPast = false) {
  const gone = d?.private ? [] : (d?.trackers || []).map((u) => trackersByUri?.get?.(u)).filter((t) => t && outOfReach(t, false))
  const names = gone.map((t) => String(t.value?.name || '').trim() || 'Untitled')
  const parts = []
  if (names.length) parts.push(`${names.length <= 3 ? joinWords(names) : `${names.length} private trackers`} ${names.length === 1 ? 'leaves' : 'leave'} this check-in.`)
  if (stored && hasPast && isPrivateCheckin(stored) !== !!d?.private) parts.push(`Past check-ins stay ${isPrivateCheckin(stored) ? 'private' : 'public'}.`)
  return parts.join(' ')
}

/**
 * Add a tracker at the end of the ask order (on) or take it out (off). One in
 * a space it can't ask about is refused, and so is an auto-tracked one (no
 * card would ask it).
 */
export function toggleIn(list, uri, on, trackersByUri, apart = false) {
  const cur = (list || []).filter((u) => u !== uri)
  if (!on) return cur
  const t = trackersByUri?.get?.(uri)
  if (outOfReach(t, apart) || hasConnection(t)) return list || []
  return [...cur, uri]
}

/**
 * Move a tracker one place up (delta -1) or down (+1) among the rows the
 * form shows, swapping it with the next shown neighbour; hidden URIs keep
 * their slots. Returns { list, index, total } (index among the shown rows,
 * 0-based) or null when it can't move that way.
 */
export function moveIn(list, uri, delta, isShown = () => true) {
  const all = [...(list || [])]
  const shown = all.filter(isShown)
  const from = shown.indexOf(uri)
  const to = from + (delta < 0 ? -1 : 1)
  if (from < 0 || to < 0 || to >= shown.length) return null
  const a = all.indexOf(uri)
  const b = all.indexOf(shown[to])
  ;[all[a], all[b]] = [all[b], all[a]]
  return { list: all, index: to, total: shown.length }
}

/** What a move says to a screen reader: 'Run moved up, 2 of 6.' */
export function movedWords(name, delta, index, total) {
  return `${name} moved ${delta < 0 ? 'up' : 'down'}, ${index + 1} of ${total}.`
}
