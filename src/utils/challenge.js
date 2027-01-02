// Pure helpers for the goal-driven challenge model. A challenge value carries a
// `substrate`, an optional embedded `goal` (the shared #goal shape), and a
// `template` (cloneable metric config, incl. the display `unit`).

import { SUBSTRATE_ORDER, isChallengeEligible, substrateOf } from '../constants/kinds.js'
import { isSpaceUri, spaceOfUri } from './spaceUri.js'
import { astVars, rollupAstsFor } from './dataset.js'
import { isDimension, measureFields } from './units.js'
import { figureUnit, isMeasured, measureFor } from './figures.js'
import { challengeCountProblem, stripForTemplate } from './fieldPrivacy.js'
import { doneDays, streakRule, streakStatus, streakWords } from './challengeStreaks.js'
import { isWorkout, storedSportOf } from './workout.js'
import { isReadOnly } from './limits.js'
import { cleanConnection, looksLikeNsid } from './connection.js'
import { withoutPublications } from './publications.js'

// A short human label for how a challenge ranks participants, derived from its
// substrate + goal (parallels src/utils/goals.js goal types). A measured
// template's unit is the reader's ("Most km", "Most mi"): its template is a
// bare spec with no uri, so nobody reads a pin.
export function rankDescriptor(value) {
  if (!value) return 'Shared'
  if (value.substrate === 'project') return 'Most milestones'
  const goal = value.goal
  const unit = figureUnit(value.template || {})
  const t = goal?.type
  if (!t) return 'Track together'
  if (t === 'streak') return streakWords(value)
  if (t === 'reach') return goal.direction === 'decrease' ? `Lowest ${unit}`.trim() : `Most ${unit || 'progress'}`.trim()
  if (t === 'range') return 'Best adherence'
  if (t === 'limit') return `Least ${unit || 'usage'}`.trim()
  return 'Ranked by goal'
}

// ---- scoring one participant ----

/**
 * One participant's standing in a challenge, from their bound tracker and the
 * entries they logged inside the challenge window.
 *
 * Pure, so it scores YOU from the local store and everyone else from records
 * pulled out of a group space — same engine, same numbers, wherever the data
 * came from. Returns the `deriveGoalStatus` shape, or a project-shaped summary.
 *
 * A tracker that can't count any more (P8.3, D-26: the column or total the
 * challenge's goal is bound to is private now, fieldPrivacy
 * #challengeCountProblem; never in a group's space) is STOPPED: the shape
 * with no figure (`current`, `progress`, `met` null, `indeterminate`) and
 * `stopped: { code: 'private', key, label }`, so no private value is ever
 * scored. `challengeStoppedWords` says why.
 */
export function challengeProgressFor(challengeValue, tracker, entries, { substrateOf, deriveGoalStatus, now = new Date() }) {
  if (!challengeValue || !tracker) return null
  const problem = challengeCountProblem(tracker, challengeValue.goal)
  if (problem) return stoppedStatus(challengeValue.goal, problem)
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
  // Won on days: its own rules over the whole window, so a run that ended, and
  // one in a challenge that is over, still counts (D-67).
  const won = streakStatus(challengeValue, doneDays(challengeValue, within), now)
  if (won) return won
  // The challenge's goal overrides the tracker's own, so everyone is measured
  // against the same objective even if they bound a tracker with a different one.
  // With none of its own, the tracker's goal counts, over the challenge's
  // days alone: never from the goal's own start (D-30's countFrom).
  const goal = challengeValue.goal
  const own = tracker.value?.goal
  let shim = tracker
  if (goal && goal.type) shim = { ...tracker, value: { ...tracker.value, goal } }
  else if (own && (own.countFrom || own.startDate)) {
    const { countFrom: _from, startDate: _start, ...rest } = own
    shim = { ...tracker, value: { ...tracker.value, goal: rest } }
  }
  return deriveGoalStatus(shim, within)
}

// deriveGoalStatus's shape for a tracker that stopped counting: no figure.
function stoppedStatus(goal, problem) {
  return {
    type: goal?.type || 'none',
    met: null,
    progress: null,
    current: null,
    target: null,
    min: null,
    max: null,
    unit: '',
    direction: goal?.direction ?? null,
    label: '',
    indeterminate: true,
    stopped: { code: problem.code, key: problem.key, label: problem.label },
  }
}

/**
 * Why your tracker stopped counting for a challenge, in one line ("Heart
 * rate is private now, so Ride doesn’t count here."), from a stopped status
 * (challengeProgressFor); '' for any other.
 */
export function challengeStoppedWords(status, trackerName) {
  const st = status?.stopped
  if (!st) return ''
  const label = String(st.label || st.key || '').trim() || 'What it counts'
  const name = String(trackerName || '').trim() || 'your tracker'
  return `${label} is private now, so ${name} doesn’t count here.`
}

/**
 * The trackers a group's challenge is counted with that aren't in the group:
 * `[{ did, uri }]`, once each, from the field its members' repos were read
 * into (services/spaceService.js#loadSpaceChallengeField). Only someone's own
 * tracker, and not `except`'s (you: this device knows yours).
 */
export function trackersOutside(field, challenge, except = null) {
  const out = new Map()
  for (const p of field?.participants || []) {
    const uri = p?.value?.tracker
    if (p?.value?.challenge !== challenge?.uri || p.did === except) continue
    if (typeof uri !== 'string' || isSpaceUri(uri) || !uri.startsWith(`at://${p.did}/`)) continue
    out.set(uri, { did: p.did, uri })
  }
  return [...out.values()]
}

/** That field with those trackers and what they logged in it (services/memberTrackers.js); one that couldn't be read leaves it `partial`. */
export function withOutside(field, found) {
  return {
    ...field,
    trackers: [...(field?.trackers || []), ...found.trackers],
    entriesByTracker: { ...field?.entriesByTracker, ...found.entriesByTracker },
    partial: !!field?.partial || found.missed.length > 0,
  }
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
 *
 * A measured one (D-24) names its `dimension`, with the base `unit` and
 * `scale`, and never a pin (`unitOverride`) or how precise its owner reads
 * it (`precision`, D-54): everyone reads it in their own units (D-25), at
 * those units' places, on the template and on its columns and totals alike.
 *
 * `metrics` is deliberately not a key (D-26, P8.2): a tracker's metrics are
 * its owner's own figures, so a challenge's cloneable template never carries
 * them, and a tracker joined by a clone (`joinChallengeByClone`) has none.
 * Nor does a column carry its `visibility` (P8.3): the challenge lexicon's
 * `#field` has none, so a joiner's columns start at their own defaults
 * (fieldPrivacy#stripForTemplate).
 *
 * A workout's `entryMode` and `sport` (D-28, P8.5) ride too, right after
 * `inputMethod` as the lexicon's `#template` declares them, so a challenge
 * made from a workout clones a workout. They are not keys here: only a
 * workout carries them (a cricket game's `entryMode` never rides), so every
 * other template is as it was.
 *
 * One that fills itself in (From another app, Books, Films, Coffee) carries its
 * `connection` last (D-57): what is counted, never when it was connected or
 * that its past came in, which are its owner's. Everyone who joins with a new
 * tracker counts their own records the same way.
 */
export const TEMPLATE_KEYS = ['inputMethod', 'unit', 'scale', 'dimension', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']

/**
 * The substrates a new challenge may use: `isChallengeEligible` minus `game`,
 * which the challenge lexicon (substrate enum, template, participant
 * `trackerKind`) does not carry yet (data-map §2.14).
 */
export const CHALLENGE_SUBSTRATES = SUBSTRATE_ORDER.filter((s) => s !== 'game' && isChallengeEligible({ substrate: s }))

const OWN_READING = ['unitOverride', 'precision']
const isPinned = (x) => !!x && typeof x === 'object' && OWN_READING.some((k) => x[k] !== undefined)

/** A column or total without its owner's pin and precision; the same object when it has neither. */
export const unpinned = (x) => {
  if (!isPinned(x)) return x
  const { unitOverride: _pin, precision: _places, ...rest } = x
  return rest
}

function pickTemplate(v) {
  const tpl = {}
  for (const k of TEMPLATE_KEYS) {
    if (v?.[k] !== undefined) tpl[k] = v[k]
  }
  // A dimension only where it measures (an amount, not counting another
  // app's records); the pins stay the owner's (unitOverride is not a key).
  if (tpl.dimension !== undefined && !(isDimension(tpl.dimension) && isMeasured(v))) delete tpl.dimension
  for (const k of ['fields', 'rollups']) {
    if (Array.isArray(tpl[k]) && tpl[k].some(isPinned)) tpl[k] = tpl[k].map(unpinned)
  }
  // A column's visibility is its owner's (P8.3); the challenge's #field has none.
  if (Array.isArray(tpl.fields)) tpl.fields = stripForTemplate(tpl.fields)
  const connection = cleanConnection(v?.connection)
  if (connection) tpl.connection = connection
  return isWorkout(v) ? withWorkout(tpl, v) : tpl
}

/**
 * What a challenge's template counts from another app, as a new tracker would
 * store it, or null. The record may be anyone's, so nothing in it is trusted:
 * only an amount fills itself in, from a collection that names one, and a
 * shape this app can't read is none.
 */
export function templateConnection(challengeValue) {
  const tpl = challengeValue?.template
  if (challengeValue?.substrate !== 'number' || tpl?.inputMethod !== 'value' || !tpl.connection) return null
  try {
    const connection = cleanConnection(tpl.connection)
    return connection && looksLikeNsid(connection.collection) ? connection : null
  } catch {
    return null
  }
}

// A workout's template (D-28): its mode and sport after the input method.
function withWorkout(tpl, v) {
  const { inputMethod, ...rest } = tpl
  const sport = storedSportOf(v)
  return { ...(inputMethod !== undefined ? { inputMethod } : {}), entryMode: 'workout', ...(sport ? { sport } : {}), ...rest }
}

// The workout keys a metric holder carries (D-28), so a swim's distance reads
// in metres or yards (units.js#SPORT_DISTANCE_UNITS); {} for anything else.
function workoutKeys(v) {
  if (!isWorkout(v)) return {}
  const sport = storedSportOf(v)
  return { entryMode: 'workout', ...(sport ? { sport } : {}) }
}

/**
 * The template subset lifted off an existing tracker record. The publications
 * one of yours counts (D-79) are yours, and no one else's articles are in
 * them, so they stay behind; what was typed for the challenge itself (a draft,
 * which has no address) is the challenge's.
 */
export function templateFromTracker(tracker) {
  const v = tracker?.value || {}
  return pickTemplate(tracker?.uri ? { ...v, connection: withoutPublications(v.connection) } : v)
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
  if (challenge) {
    // As stored; a column's visibility never rides along (an older record's).
    const t = challenge.value?.template
    const fields = Array.isArray(t?.fields) ? stripForTemplate(t.fields) : null
    return fields && fields !== t.fields ? { ...t, fields } : t
  }
  return templateFromDraft({ ...(draft || {}), icon }, buildFields)
}

const clampScale = (s) => Math.max(0, Math.min(6, Number(s) || 0))
// The create flow's numeric field types for rollup operands (toggle counts as
// 0/1 here, as it did in the legacy wizard).
const METRIC_NUMERIC_TYPES = ['number', 'rating', 'duration', 'toggle']

/**
 * The active metric a challenge is built around:
 * `{ substrate, inputMethod, scale (0..6), unit, rating, fields, rollups }`,
 * plus `dimension` when it measures (D-24), its unit and scale then the
 * dimension's base ones whatever the source says (and never a pin). A
 * workout's (D-28) also carries `entryMode` and `sport` after the input
 * method, so its columns read as the sport's (a swim's distance in metres
 * or yards).
 *
 * The source is the first of `tracker` (from a tracker), `challenge` (an
 * existing challenge's stored template; its substrate is fixed once created)
 * or `draft` (from scratch: `{ substrate, inputMethod, config }`). The draft's
 * dataset columns and rollups go through `serializeFields(fields)` and
 * `serializeRollups(rollups, numericKeys, fields)` (the dataset serializers,
 * passed in; without them the draft rows are used as they are).
 */
export function metricFor({ tracker = null, challenge = null, draft = null } = {}, { serializeFields, serializeRollups } = {}) {
  const measured = (out, dim) => {
    if (!dim) return out
    const base = measureFields(dim)
    return { ...out, scale: base.scale, unit: base.unit, dimension: base.dimension }
  }
  if (tracker) {
    const v = tracker.value || {}
    return measured(
      {
        substrate: substrateOf(tracker),
        inputMethod: v.inputMethod || null,
        ...workoutKeys(substrateOf(tracker) === 'dataset' ? v : null),
        scale: clampScale(v.scale),
        unit: v.unit || '',
        rating: v.rating || null,
        fields: v.fields || [],
        rollups: v.rollups || [],
      },
      measureFor(tracker)?.dimension,
    )
  }
  if (challenge) {
    const t = challenge.value?.template || {}
    return measured(
      {
        substrate: challenge.value?.substrate,
        inputMethod: t.inputMethod || null,
        ...workoutKeys(challenge.value?.substrate === 'dataset' ? t : null),
        scale: clampScale(t.scale),
        unit: t.unit || '',
        rating: t.rating || null,
        fields: t.fields || [],
        rollups: t.rollups || [],
      },
      challenge.value?.substrate === 'number' ? measureFor(t)?.dimension : null,
    )
  }
  const d = draft || {}
  const cfg = d.config || {}
  const fields = serializeFields ? serializeFields(cfg.fields || []) : cfg.fields || []
  const numericKeys = fields.filter((f) => METRIC_NUMERIC_TYPES.includes(f?.type)).map((f) => f.key)
  return measured(
    {
      substrate: d.substrate,
      inputMethod: d.inputMethod,
      ...workoutKeys(d.substrate === 'dataset' ? d : null),
      scale: clampScale(cfg.scale),
      unit: cfg.unit || '',
      rating: cfg.rating || null,
      fields,
      rollups: (serializeRollups ? serializeRollups(cfg.rollups || [], numericKeys, fields) : cfg.rollups) || [],
    },
    d.inputMethod === 'value' && isDimension(cfg.dimension) ? cfg.dimension : null,
  )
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

// What a number column measures (D-24), or null for a free-text one.
const dimOf = (f) => ((f?.type || 'number') === 'number' && isDimension(f?.dimension) ? f.dimension : null)

// Two dataset fields store the same thing: same type, unit and scale (and the
// same rating span for a rating field). Two measured columns match on what
// they measure (both store its base unit and scale; a pin is only the
// owner's reading); a measured column never matches a free-text one.
function sameField(a, b) {
  if (!a || !b) return false
  if ((a.type || 'number') !== (b.type || 'number')) return false
  const da = dimOf(a)
  const db = dimOf(b)
  if (da || db) return da === db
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
 * - is a workout of the template's sport when the template is a workout's
 *   (D-28, P8.5): its words count in that sport's nouns ("Reach 12 runs"),
 *   so a plain form never counts and nor does a swim for a run (a template
 *   naming no sport takes any workout); a workout still counts for a plain
 *   form's challenge, as any form does;
 * - takes the same kind of input as the template: the same input method, with
 *   counter and value read as one (both write an amount) and every list input
 *   as one (each writes one entry); a rating also spans the same min to max;
 * - writes the same unit (trimmed, case-insensitive) and the same scale, so
 *   its stored integers mean what the challenge's do; or, when either
 *   measures (D-24), measures the same: two measured ones both store the
 *   dimension's base unit and scale, whatever unit each owner reads or pins,
 *   and a measured tracker never fits a free-text template (nor the reverse);
 * - aggregates the same way: when both the challenge goal and the tracker's
 *   own goal are reach goals, their aggregations match (a "most km" sum
 *   can't be scored from a tracker set up as a latest reading);
 * - carries the field or rollup a dataset challenge's goal is bound to, and
 *   it means the same: a field with the template field's type, unit and
 *   scale (or the same dimension); a rollup with the same expression over
 *   such fields;
 * - can be named by the challenge's participant record (the leak rule): for
 *   a public challenge it is in no space and is itself public; for one inside
 *   a group's space it is in that same space, or it is in your public repo,
 *   Public or Off your profile (D-57): the record naming it is the group's
 *   alone, and its entries are public already. One in another space, your
 *   private space too, never is. The group's own come first;
 * - keeps public what the goal reads (P8.3, D-26): a form whose column, or
 *   total, the goal is bound to is private can't count
 *   (fieldPrivacy#challengeCountProblem); an off-your-profile one can. A
 *   tracker in a group's space has no private column of its own.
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
  const tplDim = measureFor(tpl)?.dimension || null
  const tplWorkout = substrate === 'dataset' && isWorkout(tpl)
  const tplSport = tplWorkout ? storedSportOf(tpl) : null
  const fits = (trackers || []).filter((t) => {
    const tv = t?.value || {}
    if (isReadOnly(t)) return false
    if (substrateOf(t) !== substrate) return false
    if (tplWorkout) {
      if (!isWorkout(t)) return false
      if (tplSport && storedSportOf(t) !== tplSport) return false
    }
    if (substrate !== 'project') {
      const input = inputFamily(tv.inputMethod, substrate)
      if (input !== tplInput) return false
      if (input === 'rating' && ratingSpan(tv.rating) !== ratingSpan(tpl.rating)) return false
    }
    const dim = measureFor(t)?.dimension || null
    if (tplDim || dim) {
      if (tplDim !== dim) return false
    } else {
      if (unitKey(tv.unit) !== unitKey(tpl.unit)) return false
      if (clampScale(tv.scale) !== clampScale(tpl.scale)) return false
    }
    const have = goalAggregation(tv.goal, substrate)
    if (want && have && want !== have) return false
    if (bound && !carriesBound(tv, tpl, bound)) return false
    const there = spaceOf(t) || null
    if (there && there !== here) return false
    if (!here && tv.visibility !== 'public') return false
    if (challengeCountProblem(t, goal)) return false
    return true
  })
  if (!here) return fits
  return [...fits.filter((t) => spaceOf(t)), ...fits.filter((t) => !spaceOf(t))]
}

/**
 * Your other trackers that can count for a yes or no won on days (D-67), past
 * the ones `compatibleTrackers` names, in their input order. It asks only
 * whether it was done that day, which anything logged that day answers: Run
 * for "Move every day", or Reading's clock. [] for any other challenge.
 *
 * The same rules as above for what its participant record may name; one in the
 * group's own space has to be of the challenge's substrate too, which is all a
 * group's board reads there. Never a project or a game, which hold no day of
 * yours the board could read.
 */
export function dayTrackers(challenge, trackers, spaceOf = defaultSpaceOf) {
  const v = challenge?.value
  if (!streakRule(v) || v.substrate !== 'number' || v.template?.inputMethod !== 'toggle') return []
  const here = spaceOf(challenge) || null
  const named = new Set(compatibleTrackers(challenge, trackers, spaceOf))
  return (trackers || []).filter((t) => {
    const sub = substrateOf(t)
    if (named.has(t) || isReadOnly(t) || sub === 'project' || !CHALLENGE_SUBSTRATES.includes(sub)) return false
    const there = spaceOf(t) || null
    if (there) return there === here && sub === v.substrate
    return !!here || t.value?.visibility === 'public'
  })
}
