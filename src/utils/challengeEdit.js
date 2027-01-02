// The owner's edit of a challenge, and leaving one (D13's More menu; data-map
// §2.14, §6.11).
//
// PURE. What the owner may change, and why not when they can't:
//
//   - the name and what it's about: always;
//   - when it starts: while it hasn't started and nobody else has joined
//     (the window is what everyone signed up for);
//   - when it ends: any time before it ends, never into the past once it
//     runs; once someone else has joined it can only move later, so nobody
//     loses days they were counting on;
//   - the target ("Reach 100 km"): while nobody else has joined, so nobody's
//     target moves under them. What it counts and how it's won (the
//     substrate, the template, the kind of goal) stay fixed after create, as
//     the store's `updateChallenge` keeps them.
//
// "Nobody else has joined" needs to be known: a public challenge's people
// come from the AppView (participant records), a group's from its members'
// board. While neither can say (the AppView dark, the group unread), the
// fields that depend on it stay fixed and say why.
//
// Leaving: a challenge you joined with a copy made for it
// (`joinChallengeByClone`, its `source` the challenge) may take the copy
// with it, "Also delete my copy (12 entries)", off by default; your own
// tracker that you bound to it is never offered.

import { fromStored, toStored, typedNumber } from './scale.js'
import { dayKey } from './dates.js'
import { ABOUT_MAX, DAYS_DONE, WHOLE_TARGET, asOne, dayIso, dayOf, hasShared, hasTarget, phaseOf, tooShort } from './groups.js'
import { displayToStoredNumber, figureDecimals, figureStep, figureUnit, isMeasured, recordToDisplay, storedToDisplayNumber } from './figures.js'
import { goalFigureOpts, goalStoredScale, goalTyped } from './figureHelpers.js'
import { isMovingField, sportOf } from './workout.js'

const DAY_RE = /^\d{4}-\d{2}-\d{2}$/
const clamp6 = (s) => Math.max(0, Math.min(6, Math.trunc(Number(s) || 0)))
const tplOf = (v) => v?.template || {}

/** The words for each lock (spec §7: a setting that can't change says why). */
export const LOCK = {
  started: 'Fixed once it starts.',
  ended: 'Fixed: it has ended.',
  joined: 'Fixed once someone else has joined.',
  unknown: 'Fixed until who has joined can be read.',
  laterOnly: 'Someone else has joined, so it can only move later.',
  laterUnknown: 'It can only move later until who has joined can be read.',
}

/**
 * How many people other than the owner are in it: `count` is everyone in it
 * (null when unknown), `ownerIn` whether the owner is one of them.
 */
export function othersJoined(count, ownerIn = false) {
  const n = Number(count)
  if (count == null || !Number.isFinite(n)) return null
  return Math.max(0, Math.trunc(n) - (ownerIn ? 1 : 0))
}

// A measured target's figures opts (D-24): a number template that measures,
// or a dataset goal on a measured column or rollup; null for free text. The
// template has no uri, so it reads in the viewer's own system, never a pin.
function measuredOpts(v) {
  const t = tplOf(v)
  if (v?.substrate === 'number') return isMeasured(t) ? {} : null
  if (v?.substrate === 'dataset') return goalFigureOpts(t, v.goal)
  return null
}

// A workout's goal on its moving time (D-28): typed in hours, as a time
// challenge's target is, and stored in whole seconds.
function movingTarget(v) {
  const g = v?.goal
  if (v?.substrate !== 'dataset' || g?.basis !== 'field') return false
  const t = tplOf(v)
  return isMovingField(t, (Array.isArray(t.fields) ? t.fields : []).find((f) => f?.key === g.key))
}

/**
 * The target as the field shows it: `{ kind: 'amount'|'hours'|'count',
 * value, unit, step }` (a real number: km, hours, entries), or null when the
 * goal has none to edit (a race to the most, a streak). A measured target
 * is in the viewer's unit at its places ("62.14" mi). One everyone reaches
 * together (D-81 §14) is typed the same way, and `shared` says whose it is.
 */
export function targetField(v) {
  if (hasShared(v)) return { ...targetField(asOne(v)), shared: true }
  if (!hasTarget(v)) return null
  const g = v.goal
  const raw = Number(g.targetValue)
  if (v.substrate === 'time' || movingTarget(v)) return { kind: 'hours', value: Math.round((raw / 3600) * 100) / 100, unit: 'hours', step: 0.5 }
  const o = measuredOpts(v)
  if (o) {
    const t = tplOf(v)
    // A number goal is stored at the template's scale; a dataset goal at its column's (a rollup's at 0).
    const shown = (v.substrate === 'number' ? storedToDisplayNumber(t, raw) : recordToDisplay(t, fromStored(raw, goalStoredScale(t, g)), o)) ?? 0
    return { kind: 'amount', value: Number(shown.toFixed(figureDecimals(t, o))), unit: figureUnit(t, o), step: figureStep(t, o) }
  }
  if (v.substrate === 'list' || v.substrate === 'dataset' || g.basis === 'count') {
    // A workout's count is its sport's ("runs", D-28), a form's rows.
    const unit = v.substrate === 'dataset' ? (sportOf(tplOf(v))?.plural ?? 'rows') : 'entries'
    return { kind: 'count', value: Math.trunc(raw), unit, step: 1 }
  }
  // A yes or no adds up in days done.
  if (tplOf(v).inputMethod === 'toggle') return { kind: 'amount', value: raw, unit: DAYS_DONE, step: 1 }
  const scale = clamp6(tplOf(v).scale)
  return { kind: 'amount', value: fromStored(raw, scale), unit: String(tplOf(v).unit || '').trim(), step: scale ? 1 / 10 ** Math.min(scale, 2) : 1 }
}

// The places its field is filled at (targetField), which typedNumber reads by.
function targetPlaces(v) {
  if (v?.substrate === 'time' || movingTarget(v)) return 2
  const o = measuredOpts(v)
  if (o) return figureDecimals(tplOf(v), o)
  return v?.substrate === 'list' || v?.substrate === 'dataset' || v?.goal?.basis === 'count' ? 0 : clamp6(tplOf(v).scale)
}

/**
 * A real target, or one as typed, as the record stores it (seconds, a whole count, or scaled;
 * a measured one typed in the viewer's unit, stored in the base unit). `locale` is the viewer's.
 */
export function targetToStored(v, real, { locale } = {}) {
  const t = typedNumber(real, { locale, places: targetPlaces(v) })
  if (!Number.isFinite(t) || t <= 0) return null
  if (v?.substrate === 'time' || movingTarget(v)) return Math.round(t * 3600)
  const o = measuredOpts(v)
  if (o) return v.substrate === 'dataset' ? goalTyped(tplOf(v), v.goal, t) : displayToStoredNumber(tplOf(v), t)
  if (v?.substrate === 'list' || v?.substrate === 'dataset' || v?.goal?.basis === 'count') return Math.trunc(t)
  return toStored(t, clamp6(tplOf(v).scale))
}

/**
 * What the owner may change now: `{ start, end, target }`, each `{ editable,
 * reason, min? }` (`target` is null when there is none to edit).
 * `others`: people other than the owner in it (`othersJoined`), null unknown.
 */
export function editModel(challenge, { now = new Date(), others = null } = {}) {
  const v = challenge?.value || {}
  const phase = phaseOf(v, now)
  const today = dayKey(now)
  const start = dayOf(v.startDate)
  const end = dayOf(v.endDate)
  const nobody = others === 0
  const joinReason = others == null ? LOCK.unknown : LOCK.joined

  let startField
  if (phase === 'ended') startField = { editable: false, reason: LOCK.ended }
  else if (phase === 'active') startField = { editable: false, reason: LOCK.started }
  else if (!nobody) startField = { editable: false, reason: joinReason }
  else startField = { editable: true, reason: '', min: today }

  let endField
  if (phase === 'ended') endField = { editable: false, reason: LOCK.ended }
  else {
    // Never into the past, never before it starts.
    const floor = [start, phase === 'active' ? today : ''].filter(Boolean).sort().pop() || today
    endField = nobody
      ? { editable: true, reason: '', min: floor }
      : { editable: true, reason: others == null ? LOCK.laterUnknown : LOCK.laterOnly, min: end && end > floor ? end : floor }
  }

  const field = targetField(v)
  let target = null
  if (field) {
    if (phase === 'ended') target = { ...field, editable: false, reason: LOCK.ended }
    else if (!nobody) target = { ...field, editable: false, reason: joinReason }
    else target = { ...field, editable: true, reason: '' }
  }
  return { phase, start: startField, end: endField, target }
}

const NAME_MAX = 100
const clip = (s, n) => Array.from(String(s || '').trim()).slice(0, n).join('')

/**
 * The fields to save from a draft `{ name, about, start, end, target }` (dates
 * as 'YYYY-MM-DD', the target real), or the first problem: `{ fields,
 * problem: { field, message } | null }`. Only what changed (and is allowed
 * to) is in `fields`; `fields.goal` is the goal with its new target, or
 * `fields.sharedTarget` the one everyone reaches together. `locale`
 * is the viewer's, which the target is read by.
 */
export function editFields(challenge, draft = {}, model = editModel(challenge), { locale } = {}) {
  const v = challenge?.value || {}
  const fail = (field, message) => ({ fields: null, problem: { field, message } })
  const name = clip(draft.name, NAME_MAX)
  if (!name) return fail('name', 'Give it a name.')
  const fields = { name }
  const about = clip(draft.about, ABOUT_MAX)
  if (about !== String(v.description || '').trim()) fields.description = about || undefined

  const curStart = dayOf(v.startDate)
  const curEnd = dayOf(v.endDate)
  const start = model.start.editable ? String(draft.start || curStart) : curStart
  const end = String(draft.end || curEnd)
  if (model.start.editable && start !== curStart) {
    if (!DAY_RE.test(start)) return fail('start', 'Pick a start.')
    if (model.start.min && start < model.start.min) return fail('start', 'It can’t start in the past.')
    fields.startDate = dayIso(start)
  }
  if (model.end.editable && end !== curEnd) {
    if (!DAY_RE.test(end)) return fail('end', 'Pick an end.')
    if (start && end < start) return fail('end', 'The end is before the start.')
    if (model.end.min && end < model.end.min) return fail('end', model.end.reason === LOCK.laterOnly || model.end.reason === LOCK.laterUnknown ? model.end.reason : 'It can’t end in the past.')
    fields.endDate = dayIso(end)
  } else if (start && curEnd && end < start) {
    return fail('start', 'The start is after the end.')
  }
  const short = fields.startDate || fields.endDate ? tooShort(v, start, end) : ''
  if (short) return fail(fields.endDate ? 'end' : 'start', short)

  // A measured target left as it was shown writes nothing: read back from
  // the viewer's unit it would not be the stored figure (62.14 mi is not
  // 100 km to the metre).
  const typed = typedNumber(draft.target, { locale, places: targetPlaces(v) })
  const untouched = !!measuredOpts(v) && model.target && typed === Number(model.target.value)
  if (model.target?.editable && !untouched && draft.target !== undefined && draft.target !== null && draft.target !== '') {
    const stored = targetToStored(v, typed)
    const { kind, step } = model.target
    // A measured one's step is its unit's: its base unit holds the rest.
    const whole = kind === 'count' || (kind === 'amount' && step === 1 && !measuredOpts(v))
    if (whole && stored != null && !Number.isInteger(typed)) return fail('target', WHOLE_TARGET)
    // Too small to be stored as anything but 0.
    if (!(stored > 0)) return fail('target', 'Give it a target above 0.')
    if (model.target.shared) {
      if (stored !== Number(v.sharedTarget)) fields.sharedTarget = stored
    } else if (stored !== Number(v.goal?.targetValue)) fields.goal = { ...v.goal, targetValue: stored }
  }
  return { fields, problem: null }
}

/**
 * Leaving: `{ copy, entries, label, also, note }`. `copy` is true when the
 * tracker you count it with is the copy joining made for it (joined by
 * clone, its `source` the challenge), the only case where deleting it is
 * offered; `label` is the checkbox's words with the honest count.
 *
 * A copy is public and set up like the challenge, so it is the tracker
 * another challenge counting the same thing picks by default (D-3). `also`
 * is how many of your other `participations` count with it, and `note` the
 * line that says so under the checkbox ("It also counts for 100 km in
 * November."), since deleting it takes it out of those too. `nameOf(uri)`
 * names another challenge where it can ('' when it can't).
 */
export function leaveModel({ challenge, participation, tracker, entries = [], participations = [], nameOf = null } = {}) {
  const via = participation?.value?.joinedVia
  const src = tracker?.value?.source?.uri
  const copy = !!(tracker && via === 'clone' && challenge?.uri && src === challenge.uri)
  const n = Array.isArray(entries) ? entries.length : Math.max(0, Math.trunc(Number(entries) || 0))
  const count = n === 0 ? 'nothing logged yet' : n === 1 ? '1 entry' : `${n.toLocaleString()} entries`
  const others = copy
    ? [...new Set((participations || []).filter((p) => p?.value?.tracker === tracker.uri && p.value?.challenge && p.value.challenge !== challenge.uri).map((p) => p.value.challenge))]
    : []
  const name = others.length === 1 && typeof nameOf === 'function' ? String(nameOf(others[0]) || '').trim() : ''
  const note = !others.length
    ? ''
    : others.length > 1
      ? `It also counts for ${others.length} other challenges.`
      : `It also counts for ${name || 'another challenge'}.`
  return { copy, entries: n, label: copy ? `Also delete my copy (${count})` : '', also: others.length, note }
}
