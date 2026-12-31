// The Metrics editor's model (pure, D-26, P8.2): what a tracker's settings do
// to its `metrics[]` before the page's one Save, over the frozen core in
// utils/trackerMetrics.js (what a metric reads, its options, names, targets
// and figures).
//
// `spec` is the tracker as Save would leave it, `{ substrate, value, uri? }`
// (trackerForm.previewTracker over the settings patch), so What it counts
// follows columns, totals and categories edited but not yet saved. Every
// figure here is the owner's: a draft has only its owner, so targets are read
// and typed with `owner: true` (their pin), in their `system`.
//
// Metrics live in the settings draft as `draft.metrics` (trackerForm
// .draftFromTracker), ride the settings patch through trackerDraft
// .buildFields (cleanMetrics; a blank name saves as the name it offered) and
// are never fixed once you log (derived, never stored). Keys are made once,
// at Add a metric, and never change: a rename keeps the key.
//
// Private fields (D-26, P8.3): an open row says what makes its metric
// public or private, in one reading line (`metricPrivacyLine`, over
// utils/fieldPrivacy.js#metricVisibilityWords): only on a form one of whose
// columns has a visibility of its own, so every other tracker's editor
// draws exactly what it did. A metric is never hidden on its own; the line
// only describes, and on a metric that reads a private value it says that
// its name and target stay in the public record (they are the tracker
// record's). So a first target is never seeded from a private value
// (`startTarget`): the reading would go into the public record unasked.
//
// Pure (architecture rule 10): no state, hooks, ui or app. Asserted by
// scripts/check-tracker-form.mjs ('metrics: the editor model').

import {
  MAX_METRICS,
  PERIOD_WORDS,
  deriveMetric,
  freshAggregation,
  metricGoalOf,
  metricKind,
  metricOptionId,
  metricOptions,
  metricProblem,
  metricTargetInputText,
  metricTargetScale,
  metricTargetSpec,
  metricTargetToDisplay,
  metricTargetToStored,
  newMetric,
  newMetricKey,
  offersMetrics,
  suggestedLabel,
  withMetricOption,
} from './trackerMetrics.js'
import { hasFieldVisibility, metricInputs, metricReadsPrivate, metricVisibilityWords, partKeysOf } from './fieldPrivacy.js'
import { figureSpec, repeatsFigure } from './trackerPage.js'
import { clampText } from './trackerDraft.js'
import { toStored } from './scale.js'
import { unitFor } from './connection.js'

const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)
const listOf = (metrics) => (Array.isArray(metrics) ? metrics : [])
const hasText = (s) => typeof s === 'string' && s.trim() !== ''

/** A metric's name at most this many graphemes (the lexicon's `label`). */
export const METRIC_LABEL_MAX = 64
const METRIC_LABEL_BYTES = 640

// The bases whose How is implied (the editor hides it there; a change is ignored).
const IMPLIED = new Set(['count', 'ratio'])

/* ---- the section and the list ---------------------------------------------- */

/**
 * Is the Metrics section offered? For the trackers that take metrics (a
 * number amount or counter, connected ones too, time, dataset), and for any
 * other that already holds some (a hand-made record's metrics on a yes or no
 * can still be removed).
 */
export function metricsSectionOffered(spec, metrics = []) {
  return offersMetrics(spec) || listOf(metrics).length > 0
}

// The periods Add a metric tries, in order, before the next option.
const ADD_PERIODS = ['week', 'month', 'year', 'all', 'day']

// What a metric reads, for telling two apart: What it counts, the category, How and Over.
const readsAs = (m) => `${metricOptionId(m)}|${hasText(m?.choice) ? m.choice : ''}|${m?.aggregation ?? ''}|${m?.period ?? ''}`

/**
 * Add a metric: the tracker's first option, a total this week, its suggested
 * name and a key unique among the others (trackerMetrics#newMetric). One
 * fact, one place: when that would print what the tracker's head or its row
 * in Trackers already prints (trackerPage#figureSpec, repeatsFigure: a time
 * tracker's week, a weekly summing goal's total), or what a metric in the
 * list already reads, it takes the next period (this month, this year, all
 * time, today), then the next option, so the first metric an owner adds
 * shows on the page. newMetric's when every one is taken. `{ metrics, added
 * }`, or null at eight or when the tracker takes none.
 *
 * @param {{ entries?: object[]|null, now?: Date }} [opts] the tracker's
 *   entries, for a time tracker's row (today's time when there is some)
 */
export function addMetric(spec, metrics, { entries = null, now = new Date() } = {}) {
  const list = listOf(metrics)
  if (list.length >= MAX_METRICS) return null
  const fallback = newMetric(spec, list)
  if (!fallback) return null
  const shown = [figureSpec(spec, entries, { now, where: 'head' }), figureSpec(spec, entries, { now, where: 'row' })]
  const taken = new Set(list.filter(isObj).map(readsAs))
  const free = (m) => !shown.some((f) => repeatsFigure(f, m)) && !taken.has(readsAs(m))
  let added = free(fallback) ? fallback : null
  for (const option of added ? [] : metricOptions(spec)) {
    for (const period of ADD_PERIODS) {
      const draft = withMetricOption({ period, aggregation: freshAggregation(spec, option) }, option)
      if (!free(draft)) continue
      const label = suggestedLabel(spec, draft)
      added = { key: newMetricKey(label, list), label, ...draft }
      break
    }
    if (added) break
  }
  added = added || fallback
  return { metrics: [...list, added], added }
}

/** Move Up (-1) or Down (+1): the list with the metric moved; the same array when it can't move. */
export function moveMetric(metrics, index, delta) {
  const list = listOf(metrics)
  const i = Number(index)
  const j = i + Number(delta)
  if (!Number.isInteger(i) || !Number.isInteger(j) || i < 0 || i >= list.length || j < 0 || j >= list.length || i === j) return metrics
  const out = [...list]
  ;[out[i], out[j]] = [out[j], out[i]]
  return out
}

/**
 * Remove one: `{ metrics, removed: { metric, index } }` (what Undo needs);
 * `removed` is null, and the list the same, for an index that isn't there.
 */
export function removeMetric(metrics, index) {
  const list = listOf(metrics)
  const i = Number(index)
  if (!Number.isInteger(i) || i < 0 || i >= list.length) return { metrics, removed: null }
  return { metrics: list.filter((_, k) => k !== i), removed: { metric: list[i], index: i } }
}

/**
 * Undo a removal: the metric back at its index (clamped to the list). The
 * list is unchanged when its key has been taken again meanwhile, or the list
 * is full.
 */
export function restoreMetric(metrics, removed) {
  const list = listOf(metrics)
  const m = removed?.metric
  if (!isObj(m) || list.length >= MAX_METRICS) return metrics
  if (m.key != null && list.some((x) => x && x.key === m.key)) return metrics
  const i = Number(removed.index)
  const at = Math.max(0, Math.min(list.length, Number.isInteger(i) ? i : list.length))
  return [...list.slice(0, at), m, ...list.slice(at)]
}

/* ---- editing one ------------------------------------------------------------- */

/**
 * Does the metric's name still follow its choices? True while it is blank or
 * reads exactly the name they offer (`suggestedLabel`): then changing What it
 * counts, the category, How or Over renames it too. Typing a name stops that.
 */
export function labelFollows(spec, metric) {
  const label = String(metric?.label ?? '').trim()
  return !label || label === suggestedLabel(spec, metric)
}

/**
 * One edit to one metric; the next metric (the same one when nothing changes).
 * `change` is one of:
 *   { option }       an id from metricOptions(spec): What it counts
 *                    (withMetricOption: its target goes when the option
 *                    changes; the option it already reads is no change)
 *   { choice }       a time category, or null / '' for every session
 *   { aggregation }  How (ignored where the basis implies it: count, ratio)
 *   { period }       Over
 *   { label }        the name as typed, held to 64 graphemes (never re-keys)
 * For an option, a choice, How or Over, a name that follows its choices
 * (labelFollows) becomes the name the new choices offer.
 */
export function editMetric(spec, metric, change = {}) {
  const before = isObj(metric) ? metric : {}
  if ('label' in change) {
    const label = clampText(String(change.label ?? ''), METRIC_LABEL_MAX, METRIC_LABEL_BYTES)
    return label === before.label ? metric : { ...before, label }
  }
  let after = null
  if ('option' in change) {
    if (change.option === metricOptionId(before)) return metric
    const option = metricOptions(spec).find((o) => o.id === change.option)
    if (!option) return metric
    after = withMetricOption(before, option)
  } else if ('choice' in change) {
    const c = change.choice
    if (c == null || c === '') {
      if (!('choice' in before)) return metric
      const { choice, ...rest } = before
      after = rest
    } else {
      if (before.choice === c) return metric
      after = { ...before, choice: String(c) }
    }
  } else if ('aggregation' in change) {
    if (IMPLIED.has(before.basis) || !hasText(change.aggregation) || before.aggregation === change.aggregation) return metric
    after = { ...before, aggregation: change.aggregation }
    // A target typed for another figure goes: a count's 12 days is no 12 mm
    // under a Total (a change of what it is typed in, or of its scale).
    if ('goal' in after && (metricKind(spec, before) !== metricKind(spec, after) || metricTargetScale(spec, before) !== metricTargetScale(spec, after))) {
      const { goal, ...rest } = after
      after = rest
    }
  } else if ('period' in change) {
    if (!hasText(change.period) || before.period === change.period) return metric
    after = { ...before, period: change.period }
  } else {
    return metric
  }
  if (labelFollows(spec, before)) after = { ...after, label: suggestedLabel(spec, after) }
  return after
}

/* ---- the target ------------------------------------------------------------ */

const viewer = (system) => (system ? { system, owner: true } : { owner: true })

/**
 * A metric's target as its row edits it: `{ direction, display, text, spec }`.
 * direction 'none' (no target), 'increase' (At least) or 'decrease' (At
 * most); display the number typed (metricTargetSpec says in what: the
 * viewer's unit, seconds, seconds per km or mi…) and text what its input
 * holds ("6.21", "5:30"), null and '' without a target; unit the one beside
 * that number ("1 post"); spec metricTargetSpec's (unit, step, decimals, the
 * default direction).
 */
export function targetOf(spec, metric, { system } = {}) {
  const opts = viewer(system)
  const ts = metricTargetSpec(spec, metric, opts)
  const goal = metricGoalOf(metric)
  if (!goal) return { direction: 'none', display: null, text: '', spec: ts }
  const display = metricTargetToDisplay(spec, metric, goal.targetValue, opts)
  return {
    direction: goal.direction,
    display,
    text: metricTargetInputText(spec, metric, goal.targetValue, opts),
    // What a source counts reads in one beside a 1, as the goal's stepper has it.
    unit: (metric.basis === 'value' && spec?.value?.connection ? unitFor(spec, display) : ts?.unit) || '',
    spec: ts,
  }
}

/** A pace target's amount, named by its distance: "Pace per km", a swim's "Pace per 100 m". */
export function paceLegend(ts) {
  return `Pace per ${ts?.count > 1 ? `${ts.count} ` : ''}${ts?.per}`
}

const withoutGoal = (metric) => {
  if (!isObj(metric) || !('goal' in metric)) return metric
  const { goal, ...rest } = metric
  return rest
}

const directionOf = (d, fallback) => (d === 'increase' || d === 'decrease' ? d : fallback)

/**
 * Set a metric's target from its row: `{ direction, display }`.
 *   direction 'none'          no target (the goal key goes)
 *   a direction alone         At least or At most over the stored amount
 *                             (one with none yet starts as startTarget does)
 *   a display (and direction) the amount typed, stored through the core
 *                             (metricTargetToStored, seeded with the stored
 *                             target: an amount typed as it was read keeps the
 *                             stored integer, 10,000,000 m read as 6.21 mi
 *                             stays 10,000,000)
 * Nothing readable typed keeps the stored amount (a target always has one).
 */
export function setMetricTarget(spec, metric, { direction, display } = {}, { system } = {}) {
  if (!isObj(metric)) return metric
  if (direction === 'none') return withoutGoal(metric)
  const goal = metricGoalOf(metric)
  const ts = metricTargetSpec(spec, metric, viewer(system))
  const dir = directionOf(direction, goal?.direction || ts?.direction || 'increase')
  if (display === undefined) {
    if (!goal) return startTarget(spec, null, metric, dir, { system })
    return { ...metric, goal: { type: 'reach', direction: dir, targetValue: goal.targetValue } }
  }
  const stored = metricTargetToStored(spec, metric, display, { ...viewer(system), seed: goal?.targetValue })
  if (stored == null || !Number.isFinite(stored)) {
    if (!goal) return metric
    return { ...metric, goal: { type: 'reach', direction: dir, targetValue: goal.targetValue } }
  }
  return { ...metric, goal: { type: 'reach', direction: dir, targetValue: stored } }
}

// The default first target in display units, by kind.
const DEFAULT_DISPLAY = { count: 1, duration: 3600, pace: 300, speed: 20 }

// Decimal places a step carries ("0.05" → 2), so rounding to it prints cleanly.
function stepPlaces(step) {
  const s = String(step)
  const e = /e-(\d+)$/.exec(s)
  if (e) return Number(e[1])
  return (s.split('.')[1] || '').length
}

/**
 * A first target for a metric that has none, when its owner first picks At
 * least or At most: from its current reading (the figure it shows now,
 * rounded to its step: 47.63 km reads 47.6 km), else a default in the
 * owner's units (a count 1, a duration an hour, a pace 5:00 per km or mi, a
 * speed 20, anything else 1). A metric that already has one keeps its
 * amount and takes the direction. All conversion through the core's helpers.
 *
 * Never from a private value (D-26, P8.3): the target is saved in the public
 * tracker record, so a metric that reads a private column (as Save would
 * leave it), or a column whose values a row keeps in its private part (one
 * made public since), starts from the default, never its reading
 * (`readsHeldValue`).
 *
 * @param entries  the tracker's entries (null: not loaded, the default)
 * @param direction 'increase' | 'decrease' (else the spec's default)
 */
export function startTarget(spec, entries, metric, direction, { now = new Date(), system } = {}) {
  if (!isObj(metric)) return metric
  const opts = viewer(system)
  const ts = metricTargetSpec(spec, metric, opts)
  if (!ts) return metric
  const dir = directionOf(direction, ts.direction)
  const goal = metricGoalOf(metric)
  if (goal) return { ...metric, goal: { type: 'reach', direction: dir, targetValue: goal.targetValue } }

  let targetValue = null
  if (entries != null && !readsHeldValue(spec, entries, metric)) {
    const d = deriveMetric(spec, entries, metric, { now, ...opts })
    if (d.value != null && Number.isFinite(d.value) && !d.broken) {
      const display = metricTargetToDisplay(spec, metric, toStored(d.value, metricTargetScale(spec, metric)), opts)
      const step = Number(ts.step) > 0 ? Number(ts.step) : 1
      const places = Math.max(Number(ts.decimals) || 0, stepPlaces(step))
      const rounded = display == null ? null : Number((Math.round(display / step) * step).toFixed(places))
      if (rounded != null && Number.isFinite(rounded) && rounded > 0) targetValue = metricTargetToStored(spec, metric, rounded, opts)
    }
  }
  if (targetValue == null) targetValue = metricTargetToStored(spec, metric, DEFAULT_DISPLAY[ts.kind] ?? 1, opts)
  if (targetValue == null || !Number.isFinite(targetValue)) return metric
  return { ...metric, goal: { type: 'reach', direction: dir, targetValue } }
}

// Would a metric's reading over these rows print a private value? When it
// reads a private column of the tracker as Save would leave it, or a column
// some row keeps in its private part (the owner's joined rows: a column made
// public since keeps its old values there).
function readsHeldValue(spec, entries, metric) {
  if (metricReadsPrivate(spec, metric)) return true
  const keys = new Set(metricInputs(spec, metric).map((f) => f.key))
  if (!keys.size || !Array.isArray(entries)) return false
  return entries.some((row) => partKeysOf(row).some((k) => keys.has(k)))
}

/* ---- what its row says ------------------------------------------------------- */

const PROBLEM_WORDS = {
  field: 'Its column is gone',
  over: 'A column it reads is gone',
  rollup: 'Its total is gone',
  choice: 'Its category is gone',
  basis: 'It counts something this tracker doesn’t have',
  input: 'This tracker doesn’t take metrics',
  period: 'This app can’t read it',
  aggregation: 'This app can’t read it',
}

/** What is wrong with a metric, in its row's words (metricProblem's code); '' when nothing. */
export function metricProblemWords(problem) {
  if (!problem) return ''
  // A Total of temperatures (metricProblem's aggregation 'sum'): readings don't add.
  if (problem.code === 'aggregation' && problem.name === 'sum') return 'A temperature doesn’t add up'
  return PROBLEM_WORDS[problem.code] || PROBLEM_WORDS.basis
}

/**
 * The line under a metric's row: what is wrong with it when it is broken,
 * else its figure now ("47.6 km this month", "12.1 km all time"), or
 * "Nothing this week" ("Nothing yet" for all time); '' while the entries
 * load (`entries` null). The period is left out when the row's name already
 * says it ("This month" reads "47.6 km", "This week’s volume" with nothing
 * "Nothing yet"), as on the tracker's page (trackerPage.js#metricTiles).
 */
export function metricRowMeta(spec, entries, metric, { now = new Date(), system } = {}) {
  const problem = metricProblem(spec, metric)
  if (problem) return metricProblemWords(problem)
  if (entries == null) return ''
  const d = deriveMetric(spec, entries, metric, { now, ...viewer(system) })
  if (d.broken) return metricProblemWords(d.problem)
  const period = d.periodWords || PERIOD_WORDS[metric?.period] || ''
  const words = period && !String(d.label || '').toLowerCase().includes(period) ? period : ''
  if (d.value == null || !d.text) return metric?.period === 'all' || !words ? 'Nothing yet' : `Nothing ${words}`
  return words ? `${d.text} ${words}` : d.text
}

/** Said after a private metric's reading: what of it the public tracker record holds (as a private column's card says of its name and goal). */
export const METRIC_PRIVATE_NOTE = 'Its name and target stay in the public record.'

/**
 * An open metric's reading line (D-26, P8.3): what makes it public or
 * private, as a sentence ("Pace uses Distance and Moving time, and both are
 * public."; "Average heart rate uses Heart rate, which is private. Its name
 * and target stay in the public record."), named `name` (the row's). A
 * metric that reads a private value says what stays public
 * (METRIC_PRIVATE_NOTE), beside its Target. '' unless one of the form's
 * columns has a visibility of its own, and '' for a tracker in a space or a
 * broken metric. `spec` is the tracker as Save would leave it, so the line
 * follows unsaved column edits.
 */
export function metricPrivacyLine(spec, metric, name = null) {
  const words = hasFieldVisibility(spec) ? metricVisibilityWords(spec, metric, name) : ''
  if (!words) return ''
  return metricReadsPrivate(spec, metric) ? `${words}. ${METRIC_PRIVATE_NOTE}` : `${words}.`
}

/* ---- when How it's logged changes ---------------------------------------------- */

const AMOUNTS = new Set(['value', 'counter'])
const asAmount = (m) => (m == null || m === '' || m === 'timer' ? 'value' : m)

/**
 * A number tracker's metrics when its input method changes (settings' Logged
 * as): a yes or no or a rating takes none ([]); between an amount and a count
 * each metric on the amount loses its target (it was typed at the old
 * precision or measure), counts keep theirs; otherwise the same array. No
 * input method, or the retired 'timer', reads as an amount.
 */
export function metricsOnInputSwitch(metrics, from, to) {
  const list = listOf(metrics)
  const a = asAmount(from)
  const b = asAmount(to)
  if (a === b) return metrics
  if (b === 'toggle' || b === 'rating') return list.length ? [] : metrics
  if (AMOUNTS.has(a) && AMOUNTS.has(b)) {
    let changed = false
    const out = list.map((m) => {
      if (!isObj(m) || m.basis !== 'value' || m.aggregation === 'count' || !('goal' in m)) return m
      changed = true
      return withoutGoal(m)
    })
    return changed ? out : metrics
  }
  return metrics
}
