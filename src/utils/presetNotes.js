// What an idea will be, in a few words for its chip (D-60; pure).
//
// First run's chips are names: "Water", "Books", "Sleep". A name doesn't say
// what pressing it makes: a count toward eight a day, a tracker kept in
// Bookhive with a goal for the year, a reading to hold between seven and
// nine hours. `presetNote` is that, short enough to sit under the name:
//
//   a habit             "every day", "8 a day", "3 a week"
//   a goal for the year "24 a year", "500 km a year", "150 hours a year"
//   an average          "8,000 a day"
//   a total per period  "10 hours a week", "100 km a month"
//   a total in all      "100 pages in all"
//   a range             "7 to 9 hrs"
//   a limit             "under 7 a week", "under 2 hours a day", "not once"
//   one that counts another app's records   "counts itself"
//   no goal, by what it is   "yes or no", "a count", "1 to 5", "kg", "a clock",
//                            "a journal", "a form", "a workout", "a scorecard",
//                            "5 steps"; nothing where the name says it
//                            ("Journal", "Dream journal")
//
// A goal for the year is said as the year's figure, whatever the date: what
// the tracker is asked for by 31 December (a share of it, utils/yearGoal.js)
// is said where the tracker is set up (trackerForm.js#ideaLine). A measured
// figure is in its reader's unit, rounded as the goal will be.
//
// The figures are the descriptor's own (REAL, constants/onboardingPresets.js),
// so nothing is built to word a chip. scripts/check-presets.mjs covers it; the
// iOS copy is TrackerKit's Util/FirstRun/PresetNotes.swift.

import { formatNum } from './format.js'
import { roundFigure } from './yearGoal.js'
import { DIMENSIONS, isDimension, isUnitOf, toBase, toDisplay, viewerSystem } from './units.js'
import { presetPickedUnit } from '../constants/onboardingPresets.js'
import { libraryOfConnection } from './library.js'

const PER = { __proto__: null, daily: 'a day', weekly: 'a week', monthly: 'a month', yearly: 'a year', day: 'a day', week: 'a week', month: 'a month', year: 'a year' }
const EVERY = { __proto__: null, daily: 'every day', weekly: 'every week', monthly: 'every month', yearly: 'every year' }

/** The note when it counts another app's records by itself. */
export const COUNTS_ITSELF = 'counts itself'

// What a measured goal's figures are in: the preset's own metric unit and the
// one its reader will type ("km" and "mi"), for an amount or the form column
// the goal reads. null for anything not measured.
function measureOf(p, system) {
  const g = p.goal || {}
  const spec = p.substrate === 'dataset' ? (g.basis === 'field' ? (p.fields || []).find((f) => f && f.key === g.key) : null) : p.substrate === 'number' ? p : null
  if (!spec || !isDimension(spec.dimension)) return null
  const metric = isUnitOf(spec.unit, spec.dimension) ? spec.unit : isUnitOf(g.unit, spec.dimension) ? g.unit : DIMENSIONS[spec.dimension].metric
  return { metric, pick: presetPickedUnit({ ...spec, unit: metric }, system) }
}

// "500 km", "310 mi", "150 hours", "24": a goal's figure as a chip says it.
// `unit` adds a free-text unit ("7 to 9 hrs"); a measure and hours always
// carry theirs.
function figure(p, real, system, { unit = false } = {}) {
  const n = Number(real) || 0
  if (p.substrate === 'time') return `${formatNum(n)} ${n === 1 ? 'hour' : 'hours'}`
  const m = measureOf(p, system)
  if (m) return `${formatNum(m.pick === m.metric ? n : roundFigure(toDisplay(toBase(n, m.metric), m.pick)))} ${m.pick}`
  const word = unit ? String(p.unit || '').trim() : ''
  return word ? `${formatNum(n)} ${word}` : formatNum(n)
}

function goalNote(p, system) {
  const g = p.goal
  if (!g?.type || p.substrate === 'project') return ''
  if (g.type === 'streak') {
    const freq = g.frequency || 'daily'
    const times = Number(g.timesPerPeriod) || 1
    return times > 1 ? `${formatNum(times)} ${PER[freq] || PER.daily}` : EVERY[freq] || EVERY.daily
  }
  if (g.type === 'range') return `${formatNum(Number(g.min) || 0)} to ${figure(p, g.max, system, { unit: true })}`
  if (g.type === 'limit') {
    if (!Number(g.targetValue)) return 'not once'
    return `under ${figure(p, g.targetValue, system)} ${PER[g.frequency || 'daily'] || PER.daily}`
  }
  if (g.type !== 'reach') return ''
  if (g.perYear != null) return `${figure(p, g.perYear, system)} a year`
  if (g.targetValue == null) return ''
  if ((g.aggregation || 'sum') === 'mean') return `${figure(p, g.targetValue, system)} a day`
  if (g.period && PER[g.period]) return `${figure(p, g.targetValue, system)} ${PER[g.period]}`
  return `${figure(p, g.targetValue, system, { unit: true })} in all`
}

// With no goal, what it is.
function kindNote(p, system) {
  if (p.substrate === 'time') return 'a clock'
  if (p.substrate === 'game') return 'a scorecard'
  if (p.substrate === 'dataset') return p.entryMode === 'workout' ? 'a workout' : 'a form'
  if (p.substrate === 'list') return p.inputMethod === 'choice' ? 'from a list' : p.inputMethod === 'note' ? 'notes' : 'a journal'
  if (p.substrate !== 'number') return ''
  if (p.inputMethod === 'toggle') return 'yes or no'
  if (p.inputMethod === 'counter') return 'a count'
  if (p.inputMethod === 'rating') return `${p.rating?.min ?? 1} to ${p.rating?.max ?? 5}`
  const m = isDimension(p.dimension) ? presetPickedUnit(p, system) : ''
  return m || String(p.unit || '').trim() || 'an amount'
}

/**
 * A preset's note for its chip, '' for nothing to say.
 *
 * @param {object} p  a preset (constants/onboardingPresets.js, REAL figures)
 * @param {{ system?: 'metric'|'imperial' }} [opts]  whose units a measure is said in
 */
export function presetNote(p, { system = viewerSystem() } = {}) {
  if (!p?.substrate) return ''
  if (p.substrate === 'project') {
    const n = (p.milestones || []).length
    return n ? `${n} ${n === 1 ? 'step' : 'steps'}` : ''
  }
  // One of ours kept in another app (Books, Films, Coffee) is said by its goal;
  // any other that counts records says that first: nothing is logged by hand.
  if (p.connection && !libraryOfConnection(p.connection)) return COUNTS_ITSELF
  const goal = goalNote(p, system)
  if (goal || p.connection) return goal || COUNTS_ITSELF
  // "Journal · a journal" says nothing: a kind the name already names is left out.
  const kind = kindNote(p, system)
  const last = kind.split(' ').pop().toLowerCase()
  return String(p.name || '').toLowerCase().split(/[^a-z0-9]+/).includes(last) ? '' : kind
}
