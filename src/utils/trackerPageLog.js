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
//
// The sum-goal rule (data-map §2.2): for a tracker whose goal sums (Run: 20 km
// a week) the amount is ADDED to the day ("Log 5.9 km" on a day with 3 km
// makes 8.9); every other number SETS the day, and a day already logged says
// "Saving changes it". A check-in's amount card (D2b) writes the day's total
// instead (the owner's call, 2026-10-20). Editing a past day from History
// always sets it.
//
// Pure: `now` is an argument (scripts/check-trackers.mjs).

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { fromStored, toStored } from './scale.js'
import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { dayKey, parseDayKey } from './dates.js'
import { valuesByDate } from './metrics.js'
import { hasConnection } from './connection.js'
import { fmtReal, fmtShort } from './readings.js'
import { goalScopeOf, heroModel, sourceName, visibilityOf } from './trackerPage.js'
import { groupKindOf, spaceOfUri } from './spaceUri.js'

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
  if (substrateOf(tracker) === 'number' && hasConnection(tracker)) {
    return `${name} logs itself from ${sourceName(tracker.value?.connection?.collection)}, so there’s nothing to log by hand.`
  }
  if (substrateOf(tracker) === 'project') return `${name} is a project. Tick its steps on its page.`
  return ''
}

/** The trackers the picker offers: live, loggable by hand, not projects. */
export function loggableTrackers(trackers) {
  return (trackers || []).filter((t) => t?.uri && !refusalFor(t))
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
    const scoped = periodEntries(entries, g, now)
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

// The entries a summing goal counts now, scoped as the goal engine scopes
// them (trackerPage.js#goalScopeOf): a Monday week, a month, a day, or
// everything.
function periodEntries(entries, g, now) {
  const today = dayKey(now)
  const scope = goalScopeOf(g)
  let from = null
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
  if (plan.mode === 'add') {
    const keep = typed || plan.existingNote || undefined
    return { call: 'logNumber', value: toStored(real, scale), opts: { date, op: 'add', note: keep } }
  }
  const value = toStored(real, scale)
  if (plan.existing != null) return { call: 'editDay', date, value, opts: { note: seededNote ? typed : typed || undefined } }
  return { call: 'logNumber', value, opts: { date, op: 'set', note: typed || undefined } }
}

/**
 * A quick pick's write (the page foot's "5 km", the inspector's): the
 * sum-goal rule again, so a pick on a tracker whose goal adds up ADDS to the
 * day, as the log sheet does (a check-in writes the day's total instead);
 * anything else follows the preset's own op. `{ value, opts: { op, note } }`
 * for logNumber (scaled value).
 */
export function presetWrite(tracker, preset) {
  const g = goalOf(tracker)
  const sums = g?.type === 'reach' && g.aggregation === 'sum'
  const op = sums || preset?.op === 'add' ? 'add' : 'set'
  return { value: Number(preset?.value) || 0, opts: { op, note: preset?.note || undefined } }
}

/**
 * The sheet's primary button: "Log 5.9 km", "Set to 6 glasses", "Log Good",
 * "Log done", "Log 45m", "Log it".
 */
export function logLabel(kind, { value, unit = '', scale = 0, plan = null, word = '', yes = null, seconds = null, edit = false } = {}) {
  const verb = edit ? 'Save' : 'Log'
  if (kind === 'amount' || kind === 'count') {
    if (value == null || !Number.isFinite(Number(value))) return verb
    const fig = withUnit(kind === 'count' ? formatNum(Number(value)) : fmtReal(Number(value), scale), unit)
    if (!edit && plan?.mode === 'set' && plan?.existing != null) return `Set to ${fig}`
    return `${verb} ${fig}`
  }
  if (kind === 'rating') return word ? `${verb} ${word}` : verb
  if (kind === 'yesno') return yes == null ? verb : `${verb} ${yes ? 'done' : 'not done'}`
  if (kind === 'session') return seconds ? `${verb} ${formatDurationPadded(seconds)}` : verb
  if (kind === 'match') return edit ? 'Save' : 'Log the match'
  if (kind === 'form') return edit ? 'Save the row' : 'Log the row'
  return edit ? 'Save' : 'Log it'
}

// The sheet's title, in the words of the control that opened it (the list's
// Rate and Note, the page's Add past): "Log Run", "Rate Mood", "Add a note to
// Garden log".
function titleFor(tracker, name) {
  const kind = logKindOf(tracker)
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
 * 'off-profile' | 'space', text, open? }`. `what` names what is written
 * ("entry and its note", "match"). In a space it says who can ask by where
 * the tracker is: your own private space (only you), a group this app made
 * (its members), a group on a group host (whoever its admins let in), or,
 * once that group's admins opened it to anyone (`group`: spaceStore's row
 * for the tracker's space, `open` from the host's readableBy), anyone
 * (`open: true`; the screen still adds the not-encrypted sentence, as on the
 * group's page). A group is never called a space (design §7).
 */
export function privacyFor(tracker, what = 'entry and its note', { group = null } = {}) {
  const name = tracker?.value?.name || 'This tracker'
  const vis = visibilityOf(tracker)
  const first = what.split(' ')[0]
  if (vis.kind === 'public') return { kind: 'public', text: `${name} is public, so this ${what} will be too.` }
  if (vis.kind === 'space') {
    const kind = groupKindOf(tracker?.space || spaceOfUri(tracker?.uri)) || null
    if (kind === 'hosted' && group?.open) return { kind: 'space', open: true, text: `${name}’s group is open to anyone, so anyone can read this ${what}.` }
    if (kind === 'hosted') return { kind: 'space', text: `${name} is in a group, so only the people its admins let in can ask for this ${first}.` }
    if (kind === 'own') return { kind: 'space', text: `${name} is in a private group, so only its members can ask for this ${first}.` }
    return { kind: 'space', text: `${name} is in your private space, so only you can ask for this ${first}.` }
  }
  return { kind: 'off-profile', text: `${name} is off your profile, so this ${first} is too. It can still be looked up.` }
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
