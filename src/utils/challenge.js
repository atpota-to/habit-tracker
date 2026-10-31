// Pure helpers for the goal-driven challenge model. A challenge value carries a
// `substrate`, an optional embedded `goal` (the shared #goal shape), and a
// `template` (cloneable metric config, incl. the display `unit`).

import { SUBSTRATE_ORDER, isChallengeEligible, substrateOf } from '../constants/kinds.js'
import { spaceOfUri } from './spaceUri.js'
import { astVars, rollupAstsFor } from './dataset.js'
import { dayKey, parseDayKey } from './dates.js'

// A short human label for how a challenge ranks participants, derived from its
// substrate + goal (parallels src/utils/goals.js goal types).
export function rankDescriptor(value) {
  if (!value) return 'Shared'
  if (value.substrate === 'project') return 'Most milestones'
  const goal = value.goal
  const unit = value.template?.unit || ''
  const t = goal?.type
  if (!t) return 'Track together'
  if (t === 'streak') return 'Longest streak'
  if (t === 'reach') return goal.direction === 'decrease' ? `Lowest ${unit}`.trim() : `Most ${unit || 'progress'}`.trim()
  if (t === 'range') return 'Best adherence'
  if (t === 'limit') return `Least ${unit || 'usage'}`.trim()
  return 'Ranked by goal'
}

// A stored challenge date's day: its date part, which a challenge writes as
// noon UTC on the chosen day (groups.js#dayIso), so it is that day everywhere.
const dayPart = (iso) => /^(\d{4}-\d{2}-\d{2})/.exec(String(iso || ''))?.[1] || ''

// Lifecycle bucket from the challenge window vs now: 'upcoming' | 'active' |
// 'ended', by local days, so a challenge runs all of its first and last day
// (comparing the stored instants would end it at noon UTC on its last day).
// The same rule as groups.js#phaseOf.
export function challengeLifecycle(value, now = new Date()) {
  const today = dayKey(now instanceof Date ? now : new Date(now))
  const start = dayPart(value?.startDate)
  const end = dayPart(value?.endDate)
  if (start && today < start) return 'upcoming'
  if (end && today > end) return 'ended'
  return 'active'
}

export const LIFECYCLE_LABEL = { upcoming: 'Upcoming', active: 'Active', ended: 'Ended' }

// ---- scoring one participant ----

/**
 * One participant's standing in a challenge, from their bound tracker and the
 * entries they logged inside the challenge window.
 *
 * Pure, so it scores YOU from the local store and everyone else from records
 * pulled out of a group space — same engine, same numbers, wherever the data
 * came from. Returns the `deriveGoalStatus` shape, or a project-shaped summary.
 */
export function challengeProgressFor(challengeValue, tracker, entries, { substrateOf, deriveGoalStatus, now = new Date() }) {
  if (!challengeValue || !tracker) return null
  const start = challengeValue.startDate ? String(challengeValue.startDate).slice(0, 10) : '0000-00-00'
  const end = challengeValue.endDate ? String(challengeValue.endDate).slice(0, 10) : '9999-12-31'

  if (substrateOf(tracker) === 'project') {
    const ms = tracker.value?.milestones || []
    const total = ms.length
    // Linked milestones derive their completion from another tracker, which may
    // not be in the space at all — only manual ones are counted, matching the
    // local self-progress path and the XP rules.
    const done = ms.filter((m) => m.done && !m.trackerUri).length
    return {
      type: 'project',
      met: total > 0 && done >= total,
      progress: total ? done / total : null,
      current: done,
      target: total,
      unit: 'milestones',
      label: `${done} / ${total} milestones`,
      indeterminate: false,
    }
  }

  const within = (entries || []).filter((e) => {
    const d = e.value?.date
    return d != null && d >= start && d <= end
  })
  // The challenge's goal overrides the tracker's own, so everyone is measured
  // against the same objective even if they bound a tracker with a different one.
  const goal = challengeValue.goal
  const shim = goal && goal.type ? { ...tracker, value: { ...tracker.value, goal } } : tracker
  // An ended challenge is read as it stood at the close of its last day: read
  // from today, a streak walks back from a day after the window and a limit or
  // a period goal reads an empty current period.
  const clock = now instanceof Date ? now : new Date(now)
  const close = parseDayKey(end)
  close.setHours(23, 59, 59, 999)
  const at = Number.isFinite(close.getTime()) && close < clock ? close : clock
  return deriveGoalStatus(shim, within, { now: at })
}

/** Rank participants by progress, most-complete first. Ties keep input order. */
export function rankParticipants(rows) {
  return [...rows].sort((a, b) => {
    const ap = a.status?.progress
    const bp = b.status?.progress
    if (ap == null && bp == null) return 0
    if (ap == null) return 1
    if (bp == null) return -1
    return bp - ap
  })
}

// ---- the template a joiner clones (salvaged from CreateChallengeSheet) ----

/**
 * The tracker fields a challenge `template` carries: the metric config a
 * joiner's copy is built from (no name, no goal). A template lifted off a
 * tracker also carries that tracker's `icon` (see `buildTemplate`): the
 * lexicon's `#template` does not declare it, but `joinChallengeByClone` reads
 * `template.icon` when the challenge has no icon of its own.
 */
export const TEMPLATE_KEYS = ['inputMethod', 'unit', 'scale', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']

/**
 * The substrates a new challenge may use: `isChallengeEligible` minus `game`,
 * which the challenge lexicon (substrate enum, template, participant
 * `trackerKind`) does not carry yet (data-map §2.14).
 */
export const CHALLENGE_SUBSTRATES = SUBSTRATE_ORDER.filter((s) => s !== 'game' && isChallengeEligible({ substrate: s }))

function pickTemplate(v) {
  const tpl = {}
  for (const k of TEMPLATE_KEYS) {
    if (v?.[k] !== undefined) tpl[k] = v[k]
  }
  return tpl
}

/** The template subset lifted off an existing tracker record. */
export function templateFromTracker(tracker) {
  return pickTemplate(tracker?.value || {})
}

/**
 * The template subset from a create draft, serialized by the same builder a
 * real tracker uses so a challenge and a tracker can never describe one metric
 * two ways. `buildFields(draft)` is that builder (`trackerDraft.buildFields`,
 * the only producer of `createTracker` fields); it is passed in so this module
 * stays free of the create flow.
 */
export function templateFromDraft(draft, buildFields) {
  if (typeof buildFields !== 'function') throw new TypeError('templateFromDraft needs the buildFields serializer')
  const d = draft || {}
  const rec = buildFields({ ...d, name: d.name || ' ', description: '', visibility: 'public' })
  return pickTemplate(rec || {})
}

/**
 * The template a new or edited challenge stores (was the create flow's
 * `buildTemplate`): from a tracker, its template keys plus its `icon`; when
 * editing, the challenge's stored template as it is (the metric is fixed once
 * created); else the draft's, through `templateFromDraft` (the draft's own
 * `icon` is not carried, as before).
 */
export function buildTemplate({ tracker = null, challenge = null, draft = null, icon = '' } = {}, buildFields) {
  if (tracker) {
    const glyph = tracker.value?.icon
    return { ...(glyph ? { icon: glyph } : {}), ...templateFromTracker(tracker) }
  }
  if (challenge) return challenge.value?.template
  return templateFromDraft({ ...(draft || {}), icon }, buildFields)
}

const clampScale = (s) => Math.max(0, Math.min(6, Number(s) || 0))
// The create flow's numeric field types for rollup operands (toggle counts as
// 0/1 here, as it did in the legacy wizard).
const METRIC_NUMERIC_TYPES = ['number', 'rating', 'duration', 'toggle']

/**
 * The active metric a challenge is built around:
 * `{ substrate, inputMethod, scale (0..6), unit, rating, fields, rollups }`.
 *
 * The source is the first of `tracker` (from a tracker), `challenge` (an
 * existing challenge's stored template; its substrate is fixed once created)
 * or `draft` (from scratch: `{ substrate, inputMethod, config }`). The draft's
 * dataset columns and rollups go through `serializeFields(fields)` and
 * `serializeRollups(rollups, numericKeys)` (the dataset serializers, passed in;
 * without them the draft rows are used as they are).
 */
export function metricFor({ tracker = null, challenge = null, draft = null } = {}, { serializeFields, serializeRollups } = {}) {
  if (tracker) {
    const v = tracker.value || {}
    return {
      substrate: substrateOf(tracker),
      inputMethod: v.inputMethod || null,
      scale: clampScale(v.scale),
      unit: v.unit || '',
      rating: v.rating || null,
      fields: v.fields || [],
      rollups: v.rollups || [],
    }
  }
  if (challenge) {
    const t = challenge.value?.template || {}
    return {
      substrate: challenge.value?.substrate,
      inputMethod: t.inputMethod || null,
      scale: clampScale(t.scale),
      unit: t.unit || '',
      rating: t.rating || null,
      fields: t.fields || [],
      rollups: t.rollups || [],
    }
  }
  const d = draft || {}
  const cfg = d.config || {}
  const fields = serializeFields ? serializeFields(cfg.fields || []) : cfg.fields || []
  const numericKeys = fields.filter((f) => METRIC_NUMERIC_TYPES.includes(f?.type)).map((f) => f.key)
  return {
    substrate: d.substrate,
    inputMethod: d.inputMethod,
    scale: clampScale(cfg.scale),
    unit: cfg.unit || '',
    rating: cfg.rating || null,
    fields,
    rollups: (serializeRollups ? serializeRollups(cfg.rollups || [], numericKeys) : cfg.rollups) || [],
  }
}

// ---- joining with a tracker you already have (decision D-3) ----

/**
 * How a goal combines a tracker's values: 'sum' | 'latest' | 'mean' for a
 * reach goal, null for any other goal (or none). A list or game reach, and a
 * dataset reach on `basis: 'count'`, always sum (goals.js forces it).
 */
export function goalAggregation(goal, substrate) {
  if (!goal || goal.type !== 'reach') return null
  if (substrate === 'list' || substrate === 'game' || goal.basis === 'count') return 'sum'
  return goal.aggregation || 'latest'
}

const unitKey = (u) => String(u || '').trim().toLowerCase()
const defaultSpaceOf = (r) => r?.space || spaceOfUri(r?.uri) || null

// Input methods that write the same kind of figure, so a tracker on one can be
// scored by a challenge on another: a counter and a value both write an amount
// per day; every list input writes `value: 1` per entry.
const INPUT_FAMILY = {
  toggle: 'yes-no',
  counter: 'amount',
  value: 'amount',
  timer: 'amount', // the retired number input, read as a value
  rating: 'rating',
  clock: 'clock',
  note: 'entries',
  composer: 'entries',
  choice: 'entries',
  form: 'form',
  scorecard: 'scorecard',
}
// The input a record without one is read as (a cloned challenge tracker gets
// the same default in `joinChallengeByClone`).
const DEFAULT_INPUT = { number: 'value', time: 'clock', list: 'note', dataset: 'form', game: 'scorecard' }

function inputFamily(method, substrate) {
  const m = method || DEFAULT_INPUT[substrate] || null
  return m ? INPUT_FAMILY[m] || m : null
}

function ratingSpan(r) {
  const min = Number.isFinite(Number(r?.min)) ? Number(r.min) : 1
  const max = Number.isFinite(Number(r?.max)) ? Number(r.max) : 5
  return `${min}..${max}`
}

// Two dataset fields store the same thing: same type, unit and scale (and the
// same rating span for a rating field).
function sameField(a, b) {
  if (!a || !b) return false
  if ((a.type || 'number') !== (b.type || 'number')) return false
  if (unitKey(a.unit) !== unitKey(b.unit)) return false
  if (clampScale(a.scale) !== clampScale(b.scale)) return false
  if ((a.type || 'number') === 'rating' && ratingSpan(a.rating) !== ratingSpan(b.rating)) return false
  return true
}

const exprKey = (e) => String(e || '').replace(/\s+/g, '')

// Does a dataset tracker carry the field or rollup the challenge goal is bound
// to, meaning the same thing? When the template defines it, the tracker's must
// match: a field by type, unit and scale; a rollup by its expression and every
// field it reads. A template that does not define it (an older challenge) can
// only be checked for the key.
function carriesBound(tv, tpl, bound) {
  if (bound.basis === 'field') {
    const mine = (tv.fields || []).find((f) => f?.key === bound.key)
    if (!mine) return false
    const theirs = (tpl.fields || []).find((f) => f?.key === bound.key)
    return theirs ? sameField(mine, theirs) : true
  }
  const mine = (tv.rollups || []).find((r) => r?.key === bound.key)
  if (!mine) return false
  const theirs = (tpl.rollups || []).find((r) => r?.key === bound.key)
  if (!theirs) return true
  if (exprKey(mine.expr) !== exprKey(theirs.expr)) return false
  const tplKeys = (tpl.fields || []).map((f) => f?.key)
  const [{ ast } = {}] = rollupAstsFor([theirs], tplKeys)
  for (const key of ast ? astVars(ast) : []) {
    const a = (tv.fields || []).find((f) => f?.key === key)
    const b = (tpl.fields || []).find((f) => f?.key === key)
    if (!sameField(a, b)) return false
  }
  return true
}

/**
 * Your trackers that can count for `challenge` as they are (D-3), in their
 * input order. A tracker qualifies when it:
 *
 * - is not archived;
 * - has the challenge's substrate;
 * - takes the same kind of input as the template: the same input method, with
 *   counter and value read as one (both write an amount) and every list input
 *   as one (each writes one entry); a rating also spans the same min to max;
 * - writes the same unit (trimmed, case-insensitive) and the same scale, so
 *   its stored integers mean what the challenge's do;
 * - aggregates the same way: when both the challenge goal and the tracker's
 *   own goal are reach goals, their aggregations match (a "most km" sum
 *   can't be scored from a tracker set up as a latest reading);
 * - carries the field or rollup a dataset challenge's goal is bound to, and
 *   it means the same: a field with the template field's type, unit and
 *   scale; a rollup with the same expression over such fields;
 * - lives in the same repo as the challenge (`sameRepo`): for a public
 *   challenge it is in no space and is itself public; for a challenge inside
 *   a group space it is in that same space (visibility is moot there, and a
 *   participant record never names a URI from another repo, the leak rule).
 *
 * A template without an input method is read as its substrate's default
 * ('value' for a number), the input a clone of it gets.
 *
 * `spaceOf(record)` defaults to the store's rule (`record.space`, else the
 * space in its URI).
 */
export function compatibleTrackers(challenge, trackers, spaceOf = defaultSpaceOf) {
  const v = challenge?.value
  if (!v?.substrate) return []
  const substrate = v.substrate
  const tpl = v.template || {}
  const goal = v.goal || null
  const want = goalAggregation(goal, substrate)
  const here = spaceOf(challenge) || null
  const bound = goal && (goal.basis === 'field' || goal.basis === 'rollup') && goal.key ? goal : null
  const tplInput = inputFamily(tpl.inputMethod, substrate)
  return (trackers || []).filter((t) => {
    const tv = t?.value || {}
    if (tv.archivedAt) return false
    if (substrateOf(t) !== substrate) return false
    if (substrate !== 'project') {
      const input = inputFamily(tv.inputMethod, substrate)
      if (input !== tplInput) return false
      if (input === 'rating' && ratingSpan(tv.rating) !== ratingSpan(tpl.rating)) return false
    }
    if (unitKey(tv.unit) !== unitKey(tpl.unit)) return false
    if (clampScale(tv.scale) !== clampScale(tpl.scale)) return false
    const have = goalAggregation(tv.goal, substrate)
    if (want && have && want !== have) return false
    if (bound && !carriesBound(tv, tpl, bound)) return false
    const there = spaceOf(t) || null
    if (there !== here) return false
    if (!here && tv.visibility !== 'public') return false
    return true
  })
}
