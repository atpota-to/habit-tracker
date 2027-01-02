// Logging outside a check-in (pure; plan P3.8, spec §6 "Log something",
// artboard D4b, data-map §2.2, §2.3, §6.4): what the log sheet asks for, the
// day it writes, the amount picker's plan, the store call a save makes, its
// words and its one privacy sentence.
//
//   logKindOf(t)                 which input the sheet shows
//   refusalFor(t)                why a tracker cannot be logged by hand, or ''
//   logDateFor(day, picked, now) Today / Yesterday / a picked day → 'YYYY-MM-DD'
//   amountPlan(t, entries, ...)  the amount or count picker: start, step, picks
//                                ("5.9 km reaches 20"), add or set, the hint
//   numberWrite(plan, ...)       the store call that saves it
//   presetWrite(t, preset)       a quick pick's write (the same sum-goal rule)
//   logLabel(...)                "Log 5.9 km", "Set to 6 glasses", "Log Good"
//   sheetHeading(t, entries)     "Log Run" and "This week: 14.1 of 20 km"
//   privacyFor(t, what)          "Run is public, so this entry and its note will be too."
//                                (a form's own column visibilities named first, P8.3)
//
// The sum-goal rule (data-map §2.2): for a tracker whose goal sums (Run: 20 km
// a week) the amount is ADDED to the day ("Log 5.9 km" on a day with 3 km
// makes 8.9); every other number SETS the day, and a day already logged says
// "Saving changes it". A check-in's amount card (D2b) writes the day's total
// instead (the owner's call, 2026-10-20). Editing a past day from History
// always sets it.
//
// Units (D-24, D-25, P8.1): a measured amount (a km run, a kg weigh-in)
// plans in DISPLAY numbers (km or miles, the reader's own) through the
// figures adapter, and every figure the plan offers carries the stored
// integer it came from (`existingStored`, `initialStored`, a pick's
// `stored`), so a figure saved as shown writes that integer back unchanged
// (5230 m read as 3.25 mi stays 5230 m) and the pick that reaches the goal
// writes exactly what is left of it. A free-text amount takes the path it
// always took, with none of those keys.
//
// Pure: `now` is an argument (scripts/check-trackers.mjs,
// scripts/check-checkin-flow.mjs).

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { fromStored, toStored } from './scale.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, parseDayKey } from './dates.js'
import { valuesByDate } from './metrics.js'
import { countFromDay } from './goals.js'
import { hasConnection } from './connection.js'
import { LIBRARY_WORDS, libraryById, libraryOf } from './library.js'
import { fmtReal, fmtShort } from './readings.js'
import { goalScopeOf, heroModel, sourceName, visibilityOf } from './trackerPage.js'
import {
  displayNumberText,
  figureDecimals,
  figureStep,
  figureUnit,
  isMeasured,
  measuredFigure,
  measuredFigureStored,
  pickName,
  recordScale,
  recordToDisplay,
  storedToDisplayNumber,
} from './figures.js'
import { inputText, pickReading, storedDelta, storedZero, typedToStored } from './figureHelpers.js'
import { fieldVisibility, hasFieldVisibility, trackerVisibility } from './fieldPrivacy.js'
import { sportOf } from './workout.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { readOnlyWords } from './limits.js'

const withUnit = (s, unit) => `${s}${unit ? ` ${unit}` : ''}`
const round = (n, d = 6) => Math.round(n * 10 ** d) / 10 ** d

/**
 * The input a tracker's log sheet shows: 'amount' | 'count' | 'rating' |
 * 'yesno' | 'note' | 'composer' | 'choice' | 'form' | 'session' | 'match' |
 * 'steps' (a project: ticked on its page) | null.
 */
export function logKindOf(tracker) {
  const substrate = substrateOf(tracker)
  if (!tracker || !substrate) return null
  if (substrate === 'time') return 'session'
  if (substrate === 'dataset') return 'form'
  if (substrate === 'game') return 'match'
  if (substrate === 'project') return 'steps'
  if (substrate === 'list') {
    const input = inputMethodOf(tracker) || 'note'
    return input === 'choice' ? 'choice' : input === 'composer' ? 'composer' : 'note'
  }
  const input = inputMethodOf(tracker) || 'value'
  if (input === 'toggle') return 'yesno'
  if (input === 'counter') return 'count'
  if (input === 'rating') return 'rating'
  return 'amount'
}

/** Why a tracker takes no hand-logged entry ('' when it does). */
export function refusalFor(tracker) {
  if (!tracker) return 'This tracker is gone.'
  const name = tracker.value?.name || 'This tracker'
  if (tracker.value?.archivedAt) return `${name} is archived. Unarchive it to log again.`
  if (tracker.overLimit) return readOnlyWords(tracker.overLimit)
  const library = libraryOf(tracker)
  if (library) return `${name} is kept in ${libraryById(library).app}. ${LIBRARY_WORDS[library].add} on its page.`
  if (substrateOf(tracker) === 'number' && hasConnection(tracker)) {
    return `${name} logs itself from ${sourceName(tracker.value?.connection)}, so there’s nothing to log by hand.`
  }
  if (substrateOf(tracker) === 'project') return `${name} is a project. Tick its steps on its page.`
  return ''
}

/** The trackers the picker offers: live, loggable by hand, not projects. */
export function loggableTrackers(trackers) {
  return (trackers || []).filter((t) => t?.uri && !refusalFor(t))
}

/** Why the picker has nothing to log, for the live trackers it leaves out (each logs itself, is a project, or is Books, Films or Coffee). */
export function pickerItselfWords(live) {
  const projects = live.filter((t) => substrateOf(t) === 'project').length
  const libraries = live.filter((t) => libraryOf(t)).length
  if (projects === live.length) return 'Your projects are ticked step by step on their pages, so there’s nothing to log here.'
  if (libraries === live.length && live.some((t) => libraryOf(t) === 'coffee')) return 'Your trackers are logged on their own pages, so there’s nothing to log here.'
  if (libraries === live.length) return 'Your books and films are added on their own pages, so there’s nothing to log here.'
  if (libraries) return 'Your trackers log themselves, or are kept on their own pages, so there’s nothing to log here.'
  if (projects) return 'Your trackers log themselves, or are projects ticked on their pages, so there’s nothing to log by hand.'
  return 'Your trackers log themselves, so there’s nothing to log by hand.'
}

/**
 * The day an entry is for: 'today', 'yesterday', or 'pick' with `picked`
 * ('YYYY-MM-DD', never after today). null when a picked day is missing or
 * in the future.
 */
export function logDateFor(day, picked, now = new Date()) {
  const today = dayKey(now)
  if (day === 'yesterday') {
    const y = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1)
    return dayKey(y)
  }
  if (day === 'pick') {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(String(picked || ''))) return null
    return picked > today ? null : picked
  }
  return today
}

/** The DayPicker choice for a date: 'today', 'yesterday' or 'pick'. */
export function dayChoiceFor(date, now = new Date()) {
  if (!date) return 'today'
  if (date === dayKey(now)) return 'today'
  if (date === logDateFor('yesterday', null, now)) return 'yesterday'
  return 'pick'
}

/**
 * The day turned (or the clock went back) under a sheet with something typed
 * for `date`: the choice that names that date now, `{ day, picked, date }`,
 * null when it still does. No entry is for a day to come, so where the clock
 * went back past it, it is today's.
 */
export function keptDay({ day, picked = null, date }, now = new Date()) {
  if (!date || logDateFor(day, picked, now) === date) return null
  const today = dayKey(now)
  if (date > today) return { day: 'today', picked, date: today }
  const next = dayChoiceFor(date, now)
  return { day: next, picked: next === 'pick' ? date : picked, date }
}

function dayWord(date, now) {
  const choice = dayChoiceFor(date, now)
  return choice === 'today' ? 'Today' : choice === 'yesterday' ? 'Yesterday' : 'That day'
}

const decimalsOf = (step) => {
  const t = String(step)
  return t.includes('e-') ? Number(t.split('e-')[1]) : (t.split('.')[1] || '').length
}

/**
 * The amount (or count) picker for one day:
 * `{ mode: 'add' | 'set', existing, existingNote, initial, step, min, max,
 *    unit, scale, picks: [{ value, label, sub? }], hint, target }`, real
 * numbers throughout. `edit` (from History) always sets the day.
 *
 *   add   a summing goal: the amount is added to the day; the pick that
 *         reaches the goal reads "5.9 km" over "reaches 20" (today only)
 *   set   anything else: the day becomes the amount
 */
export function amountPlan(tracker, entries = [], date, { now = new Date(), edit = false } = {}) {
  const v = tracker?.value || {}
  const scale = v.scale || 0
  const unit = v.unit || ''
  const kind = logKindOf(tracker)
  const g = goalOf(tracker)
  const sums = g?.type === 'reach' && g.aggregation === 'sum'
  const mode = !edit && kind === 'amount' && sums ? 'add' : 'set'
  const byDate = valuesByDate(entries || [])
  const day = date || dayKey(now)
  if (kind === 'amount' && isMeasured(tracker)) return measuredPlan(tracker, entries, day, { now, edit, mode, g, sums, byDate })
  const existing = byDate[day] == null ? null : fromStored(Number(byDate[day]) || 0, scale)
  const existingNote = (entries || []).find((e) => e?.value?.date === day)?.value?.note || ''
  const cfg = v.entry || {}
  const counterStep = Number(cfg.step) > 0 ? Number(cfg.step) : 1
  const step = kind === 'count' ? counterStep : 1 / 10 ** Math.min(6, scale)
  const min = Number.isFinite(cfg.min) ? fromStored(cfg.min, scale) : 0
  const max = Number.isFinite(cfg.max) ? fromStored(cfg.max, scale) : undefined

  // The goal this amount works toward, and what is left of it (the current period).
  let target = null
  let left = null
  if (sums && g.targetValue != null && day === dayKey(now)) {
    target = fromStored(Number(g.targetValue) || 0, scale)
    const scoped = periodEntries(entries, g, now, tracker)
    const sum = scoped.reduce((n, e) => n + fromStored(Number(e.value?.value) || 0, scale), 0)
    left = round(target - sum)
  }

  const picks = []
  for (const p of v.presets || []) {
    if (!p || p.value == null || picks.length >= 3) continue
    const real = fromStored(Number(p.value) || 0, scale)
    picks.push({ value: real, label: p.label || withUnit(fmtShort(real, scale), unit) })
  }
  if (mode === 'add' && left > 0 && !picks.some((p) => Math.abs(p.value - left) < step / 2)) {
    picks.push({ value: left, label: withUnit(fmtReal(left, scale), unit), sub: `reaches ${fmtShort(target, scale)}` })
  }
  picks.sort((a, b) => a.value - b.value)

  const last = [...(entries || [])].filter((e) => e?.value?.date && e.value.value != null).pop()
  const lastReal = last ? fromStored(Number(last.value.value) || 0, scale) : null
  let initial
  if (kind === 'count') initial = existing != null && !edit ? round(existing + counterStep) : existing ?? counterStep
  else if (mode === 'add') initial = left > 0 ? left : lastReal ?? picks[0]?.value ?? 0
  else initial = existing ?? lastReal ?? picks[0]?.value ?? 0
  initial = Math.max(min, max != null ? Math.min(max, initial) : initial)

  let hint = ''
  if (existing != null) {
    const fig = withUnit(fmtReal(existing, scale), unit)
    if (mode === 'add') hint = `${dayWord(day, now)} has ${fig} already. This adds to it.`
    else if (!edit) hint = `${dayWord(day, now)} has ${fig} already. Saving changes it.`
  }
  return { mode, existing, existingNote, initial: round(initial, decimalsOf(step) || 0), step, min, max, unit, scale, picks, hint, target, left }
}

const roundTo = (n, d) => Number(Number(n).toFixed(Math.max(0, Math.min(6, d))))

/**
 * amountPlan for a measured amount (P8.1): the same plan in DISPLAY numbers
 * (km or miles, the reader's own), every figure at the unit's places
 * (`decimals`: km keeps 2, so 5.23 stays 5.23 though the picker steps by
 * 0.1). Whether a goal is left to reach is decided on record numbers; the
 * reaching pick writes exactly the target less what the period holds
 * (stored integers), and each pick, the day's value and the start carry
 * the stored integer they came from (numberWrite's seeds).
 */
function measuredPlan(tracker, entries, day, { now, edit, mode, g, sums, byDate }) {
  const v = tracker?.value || {}
  const rs = recordScale(tracker)
  const decimals = figureDecimals(tracker)
  const step = figureStep(tracker)
  const unit = figureUnit(tracker)
  const rec = (stored) => fromStored(Number(stored) || 0, rs)
  const shown = (stored) => roundTo(storedToDisplayNumber(tracker, Number(stored) || 0), decimals)
  const sameShown = (a, b) => inputText(tracker, a) === inputText(tracker, b)
  // A reading as this sheet writes it: added to the day it is a difference.
  const zero = storedZero(tracker)
  const writes = (reading) => (mode === 'add' ? reading - zero : reading)
  const existingStored = byDate[day] == null ? null : Number(byDate[day]) || 0
  const existing = existingStored == null ? null : storedToDisplayNumber(tracker, existingStored)
  const existingNote = (entries || []).find((e) => e?.value?.date === day)?.value?.note || ''
  const cfg = v.entry || {}
  const min = Number.isFinite(cfg.min) ? storedToDisplayNumber(tracker, cfg.min) : 0
  const max = Number.isFinite(cfg.max) ? storedToDisplayNumber(tracker, cfg.max) : undefined

  // The goal this amount works toward, and what is left of it (the current period).
  let target = null
  let left = null
  let leftRecord = null
  let targetRecord = null
  let reachStored = null
  if (sums && g.targetValue != null && day === dayKey(now)) {
    targetRecord = rec(g.targetValue)
    const sumStored = periodEntries(entries, g, now, tracker).reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    const sumRecord = rec(sumStored)
    leftRecord = round(targetRecord - sumRecord)
    target = recordToDisplay(tracker, targetRecord)
    left = roundTo(target - recordToDisplay(tracker, sumRecord), decimals)
    reachStored = (Number(g.targetValue) || 0) - sumStored
  }

  const picks = []
  for (const p of v.presets || []) {
    if (!p || p.value == null || picks.length >= 3) continue
    const reading = pickReading(tracker, p)
    picks.push({ value: shown(reading), label: pickName(tracker, p) || measuredFigureStored(tracker, reading, { trim: true }), stored: writes(reading) })
  }
  if (mode === 'add' && leftRecord > 0 && left > 0) {
    // A pick that reads the same as what is left writes exactly what is left.
    const same = picks.find((p) => p.stored === reachStored || sameShown(p.value, left))
    if (same) same.stored = reachStored
    else {
      picks.push({
        value: left,
        label: `${displayNumberText(tracker, left, { trim: true })} ${unit}`,
        sub: `reaches ${measuredFigure(tracker, targetRecord, { trim: true, bare: true })}`,
        stored: reachStored,
      })
    }
  }
  picks.sort((a, b) => a.value - b.value)

  const last = [...(entries || [])].filter((e) => e?.value?.date && e.value.value != null).pop()
  const lastStored = last ? Number(last.value.value) || 0 : null
  const lastShown = last ? storedToDisplayNumber(tracker, lastStored) : null
  let initial
  let initialStored = null
  const from = (display, stored) => {
    initial = display
    initialStored = stored
  }
  if (mode === 'add' && leftRecord > 0 && left > 0) from(left, reachStored)
  else if (mode === 'set' && existing != null) from(existing, existingStored)
  else if (last) from(lastShown, writes(lastStored))
  else if (picks[0]) from(picks[0].value, picks[0].stored)
  else from(0, null)
  if (initial < min) from(min, Number.isFinite(cfg.min) ? writes(cfg.min) : null)
  if (max != null && initial > max) from(max, writes(cfg.max))

  let hint = ''
  if (existing != null) {
    const fig = measuredFigure(tracker, rec(existingStored))
    if (mode === 'add') hint = `${dayWord(day, now)} has ${fig} already. This adds to it.`
    else if (!edit) hint = `${dayWord(day, now)} has ${fig} already. Saving changes it.`
  }
  return {
    mode,
    existing,
    existingNote,
    initial: roundTo(initial, decimals),
    step,
    min,
    max,
    unit,
    scale: decimals,
    decimals,
    picks,
    hint,
    target,
    left,
    existingStored,
    initialStored: Number.isInteger(initialStored) ? initialStored : null,
  }
}

// The entries a summing goal counts now, scoped as the goal engine scopes
// them (trackerPage.js#goalScopeOf): a Monday week, a month, a day, or
// everything.
function periodEntries(entries, g, now, tracker = null) {
  const today = dayKey(now)
  const scope = goalScopeOf(g)
  // A total counting from its start (D-30) counts from that day, as the goal does.
  let from = countFromDay(g, g?.aggregation || 'latest', tracker) || null
  if (scope === 'week') {
    const d = new Date(now.getFullYear(), now.getMonth(), now.getDate())
    d.setDate(d.getDate() - ((d.getDay() + 6) % 7))
    from = dayKey(d)
  } else if (scope === 'month') from = `${today.slice(0, 7)}-01`
  else if (scope === 'day') from = today
  return (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d <= today && (from == null || d >= from)
  })
}

/**
 * The store call that saves an amount, a count, a rating or a yes/no for a
 * day: `{ call: 'logNumber', value, opts }` or `{ call: 'editDay', date,
 * value, opts }` (scaled values). A note typed here replaces the day's note;
 * none keeps it (an added amount carries the day's note over), unless the
 * field showed the day's note to begin with (History's Edit, `seededNote`):
 * then what the field holds is the note, and an emptied field clears it
 * (editDay's `note: ''`).
 *
 * @param {object} tracker
 * @param {{ mode, existing, existingNote }} plan  from amountPlan (or a bare `{ mode: 'set', existing }`)
 * @param {string} date  'YYYY-MM-DD'
 * @param {number} real  the amount picked
 * @param {string} [note]
 * @param {{ seededNote?: boolean }} [opts]
 */
export function numberWrite(tracker, plan, date, real, note = '', { seededNote = false } = {}) {
  const scale = tracker?.value?.scale || 0
  const typed = String(note || '').trim()
  const measured = logKindOf(tracker) === 'amount' && isMeasured(tracker)
  if (plan.mode === 'add') {
    const keep = typed || plan.existingNote || undefined
    return { call: 'logNumber', value: measured ? addedStored(tracker, plan, real) : toStored(real, scale), opts: { date, op: 'add', note: keep } }
  }
  const value = measured ? setStored(tracker, plan, real) : toStored(real, scale)
  if (plan.existing != null) return { call: 'editDay', date, value, opts: { note: seededNote ? typed : typed || undefined } }
  return { call: 'logNumber', value, opts: { date, op: 'set', note: typed || undefined } }
}

// A measured amount SET as the day: the figure it was seeded from (the
// start, a pick, the day's own value) when it still reads the same, so a
// figure saved as shown writes its stored integer back unchanged; else the
// typed display number in the base unit.
function setStored(tracker, plan, real) {
  const seeds = [
    { display: plan.initial, stored: plan.initialStored },
    ...(plan.picks || []).map((p) => ({ display: p.value, stored: p.stored })),
    { display: plan.existing, stored: plan.existingStored },
  ].filter((x) => x.display != null && Number.isInteger(x.stored))
  return typedToStored(tracker, real, { seeds })
}

// A measured amount ADDED to the day: the pick (or the start) it reads as,
// whose stored figure is exact (the reaching pick meets the goal to the
// unit), else the typed amount as a stored delta.
function addedStored(tracker, plan, real) {
  const typed = inputText(tracker, real)
  const seeds = [{ display: plan.initial, stored: plan.initialStored }, ...(plan.picks || []).map((p) => ({ display: p.value, stored: p.stored }))]
  const hit = seeds.find((x) => x.display != null && Number.isInteger(x.stored) && inputText(tracker, x.display) === typed)
  return hit ? hit.stored : storedDelta(tracker, real)
}

/**
 * A quick pick's write (the page foot's "5 km", the inspector's): the
 * sum-goal rule again, so a pick on a tracker whose goal adds up ADDS to the
 * day, as the log sheet does (a check-in writes the day's total instead);
 * anything else follows the preset's own op. `{ value, opts: { op,
 * presetNote } }` for logNumber (scaled value). A pick that sets, added by
 * such a goal, adds the figure it reads as, from the reader's 0.
 */
export function presetWrite(tracker, preset) {
  const g = goalOf(tracker)
  const sums = g?.type === 'reach' && g.aggregation === 'sum'
  const op = sums || preset?.op === 'add' ? 'add' : 'set'
  const stored = Number(preset?.value) || 0
  const value = op === 'add' && preset?.op !== 'add' ? stored - storedZero(tracker) : stored
  return { value, opts: { op, presetNote: preset?.note || undefined } }
}

/**
 * The sheet's primary button: "Log 5.9 km", "Set to 6 glasses", "Log Good",
 * "Log done", "Log 45m", "Log it". `tracker`: a measured amount's `value` is
 * a display number, read at its unit's places ("Log 5.23 km", "Log 3.25 mi");
 * a workout's row is its sport's ("Log the run", "Save the run", P8.5).
 */
export function logLabel(kind, { value, unit = '', scale = 0, plan = null, word = '', yes = null, seconds = null, edit = false, tracker = null } = {}) {
  const verb = edit ? 'Save' : 'Log'
  if (kind === 'amount' || kind === 'count') {
    if (value == null || !Number.isFinite(Number(value))) return verb
    const measured = kind === 'amount' && tracker && isMeasured(tracker)
    const fig = measured
      ? `${displayNumberText(tracker, Number(value))} ${figureUnit(tracker)}`
      : withUnit(kind === 'count' ? formatNum(Number(value)) : fmtReal(Number(value), scale), unit)
    if (!edit && plan?.mode === 'set' && plan?.existing != null) return `Set to ${fig}`
    return `${verb} ${fig}`
  }
  if (kind === 'rating') return word ? `${verb} ${word}` : verb
  if (kind === 'yesno') return yes == null ? verb : `${verb} ${yes ? 'done' : 'not done'}`
  if (kind === 'session') return seconds ? `${verb} ${formatDurationPadded(seconds)}` : verb
  if (kind === 'match') return edit ? 'Save' : 'Log the match'
  if (kind === 'form') {
    const noun = sportOf(tracker)?.noun || 'row'
    return edit ? `Save the ${noun}` : `Log the ${noun}`
  }
  return edit ? 'Save' : 'Log it'
}

/**
 * The toast once a number is saved, over the button's own words (`logLabel`):
 * "Logged 5.9 km of Run", "Saved Good for Mood", "Meditate done". A rating
 * kept from outside the tracker's range has no word: "Logged Mood".
 */
export function numberSavedWords(kind, label, name, { edit = false, yes = null } = {}) {
  const verb = edit ? 'Saved' : 'Logged'
  if (kind === 'yesno') return yes ? `${name} done` : `${name} logged as not done`
  const figure = String(label).replace(/^(Log|Save|Set to)( |$)/, '')
  if (!figure) return `${verb} ${name}`
  return `${verb} ${figure} ${kind === 'rating' ? 'for' : 'of'} ${name}`
}

// The sheet's title, in the words of the control that opened it (the list's
// Rate and Note, the page's Add past, a workout's "Log a run"): "Log Run",
// "Rate Mood", "Add a note to Garden log".
function titleFor(tracker, name) {
  const kind = logKindOf(tracker)
  const noun = kind === 'form' ? sportOf(tracker)?.noun : null
  if (noun) return `Log a ${noun}`
  if (kind === 'rating') return `Rate ${name}`
  if (kind === 'note') return `Add a note to ${name}`
  if (kind === 'composer') return `Write in ${name}`
  if (kind === 'choice') return `Pick one for ${name}`
  if (kind === 'session') return `Add a session to ${name}`
  return `Log ${name}`
}

/** The sheet's title and the line under it: `{ title: 'Log Run', description: 'This week: 14.1 of 20 km' }`. */
export function sheetHeading(tracker, entries = [], { now = new Date(), edit = false, ctx } = {}) {
  const name = tracker?.value?.name || 'Tracker'
  const h = heroModel(tracker, entries, { now, ctx })
  const fig = h.value != null && h.value !== '' ? `${h.label}: ${h.value}${h.unit ? ` ${h.unit}` : ''}` : ''
  return { title: edit ? `Edit ${name}` : titleFor(tracker, name), description: fig }
}

/**
 * The sheet's one privacy sentence (spec §7): `{ kind: 'public' |
 * 'off-profile' | 'space', text }`. `what` names what is written ("entry and
 * its note", "match").
 *
 * A form whose columns have a visibility of their own (D-26, P8.3) names
 * them first and the tracker's word goes to the rest, on spec §7's pattern
 * ("Mood is off your profile. The rest is public."), as the check-in
 * summary does: "Calories is off your profile but can still be looked up,
 * and Heart rate is kept in your private space. The rest of this entry and
 * its note will be public." and then the not-encrypted sentence when a
 * column is kept in your private space. On a tracker off your profile only
 * the private columns differ: "Heart rate is kept in your private space.
 * The rest of this entry is off your profile and can still be looked up."
 * Every other tracker reads as before.
 */
export function privacyFor(tracker, what = 'entry and its note') {
  const name = tracker?.value?.name || 'This tracker'
  const vis = visibilityOf(tracker)
  const noun = what.split(' ')[0]
  if (vis.kind === 'space') return { kind: 'space', text: `${name} is in a private space, so only its members can ask for this ${noun}.` }
  const kind = vis.kind === 'public' ? 'public' : 'off-profile'
  const cols = columnPrivacy(tracker)
  if (!cols) {
    const text = kind === 'public' ? `${name} is public, so this ${what} will be too.` : `${name} is off your profile, so this ${noun} is too. It can still be looked up.`
    return { kind, text }
  }
  const rest = kind === 'public' ? `The rest of this ${what} will be public.` : `The rest of this ${noun} is off your profile and can still be looked up.`
  return { kind, text: [cols.said, rest, cols.kept ? SPACE_COPY.notEncrypted : ''].filter(Boolean).join(' ') }
}

/**
 * A form's own column visibility, said once under its page's Who can see it
 * (P8.3): `{ kind, text }` with `kind` 'space' when a column is kept in your
 * private space (the screen adds SPACE_COPY.notEncrypted) else
 * 'off-profile', and `text` the columns as privacyFor names them ("Calories
 * is off your profile but can still be looked up, and Heart rate is kept in
 * your private space."). null for a tracker in a space and for every form
 * whose columns read as the tracker does, so their page draws what it did.
 */
export function columnPrivacyNote(tracker) {
  if (visibilityOf(tracker).kind === 'space') return null
  const cols = columnPrivacy(tracker)
  return cols ? { kind: cols.kept ? 'space' : 'off-profile', text: cols.said } : null
}

const NUMBER_WORDS = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten']
const andList = (xs) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`)
// Up to three columns by name, else counted ("four columns").
const namedColumns = (names) => (names.length <= 3 ? andList(names) : `${NUMBER_WORDS[names.length] || names.length} columns`)
const isAre = (names) => (names.length === 1 ? 'is' : 'are')

// privacyFor's words for a form's own column visibilities, or null when none
// differs from the tracker: `{ said, kept }`, `said` the columns off your
// profile (on a public tracker), then the ones kept in your private space,
// as one sentence; `kept` whether any is (the not-encrypted sentence follows).
function columnPrivacy(tracker) {
  if (!hasFieldVisibility(tracker)) return null
  const vis = trackerVisibility(tracker)
  const kept = []
  const off = []
  for (const f of Array.isArray(tracker?.value?.fields) ? tracker.value.fields : []) {
    if (!f || typeof f !== 'object') continue
    const label = String(f.label || f.key || '').trim() || 'A column'
    const v = fieldVisibility(tracker, f)
    if (v === 'private') kept.push(label)
    else if (v === 'unlisted' && vis === 'public') off.push(label)
  }
  const parts = [
    off.length ? `${namedColumns(off)} ${isAre(off)} off your profile but can still be looked up` : '',
    kept.length ? `${namedColumns(kept)} ${isAre(kept)} kept in your private space` : '',
  ].filter(Boolean)
  if (!parts.length) return null
  const words = parts.join(', and ')
  return { said: `${words.charAt(0).toUpperCase()}${words.slice(1)}.`, kept: kept.length > 0 }
}

/**
 * "Saturday 17 October" for a picked day's line, in the user's locale (spec
 * §7; `locale` is for checks, the app passes none).
 */
export function longDay(date, locale) {
  if (!date) return ''
  const d = parseDayKey(date)
  return d.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long' })
}
