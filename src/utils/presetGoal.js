// A preset's goal descriptor → the stored #goal (pure).
//
// A preset (constants/onboardingPresets.js) writes its goal in REAL figures,
// in the preset's own unit. This turns one into the goal a record stores,
// for the two producers that must agree: the catalogue's own
// buildPresetFields and trackerDraft.js#draftFromPreset, which first run and
// New tracker use. They differ only in how a figure is stored, so each hands
// that in. The iOS copy is TrackerKit's Util/Goals/PresetGoal.swift.
//
// The descriptor:
//
//   { type: 'streak', frequency?, timesPerPeriod?, rate? }
//        "every day", "3 a week", a count's "8 a day"
//   { type: 'reach', aggregation?, targetValue, period?, scope?, basis?, key?, direction? }
//        an average, a total over a week or a month, a total in all
//   { type: 'reach', perYear, fromStart?, basis?, key? }
//        a total for the year (D-60): utils/yearGoal.js says how much of it
//        is asked for by 31 December. `fromStart` counts only from the day
//        it is made, for a tracker that can hold older days (one that counts
//        another app's records)
//   { type: 'range', min, max }       "7 to 9 hrs"
//   { type: 'limit', targetValue, frequency? }   "under 7 a week"; 0 is "not once"
//
// A time tracker's figures are HOURS here (stored as seconds): its `store`
// says so. Its imports are yearGoal.js alone; scripts/check-presets.mjs
// covers it.

import { yearFigure, yearPlan, yearStamps } from './yearGoal.js'

/**
 * @param {object} g  the descriptor
 * @param {object} how
 * @param {Date} [how.now]  dates a yearly goal
 * @param {(real: number) => number} how.store  a REAL figure in the preset's
 *   unit → the stored integer
 * @param {{ to: (real: number) => number, store: (figure: number) => number }} [how.owner]
 *   for a measured preset read in another unit than it is written in (km by
 *   someone who reads miles): `to` the preset's figure in the owner's unit,
 *   `store` a figure in the owner's unit → the stored integer. A yearly
 *   figure is rounded in the owner's unit, then stored from it.
 * @param {boolean} [how.count]  a list or a game: a reach counts entries
 * @returns {object|undefined} the stored #goal
 */
export function presetGoal(g, { now = new Date(), store = (x) => Math.round(x), owner = null, count = false } = {}) {
  if (!g || !g.type) return undefined

  if (g.type === 'streak') {
    const cadence = { frequency: g.frequency || 'daily' }
    if (g.timesPerPeriod > 1) cadence.timesPerPeriod = g.timesPerPeriod
    if (g.rate != null) cadence.rate = g.rate
    return { type: 'streak', cadence }
  }

  if (g.type === 'range') {
    if (g.min == null || g.max == null) return undefined
    return { type: 'range', min: store(g.min), max: store(g.max) }
  }

  if (g.type === 'limit') {
    return { type: 'limit', targetValue: store(Number(g.targetValue) || 0), direction: 'decrease', cadence: { frequency: g.frequency || 'daily' } }
  }

  if (g.type === 'reach') {
    const basis = count ? 'count' : g.basis || 'value'
    const counted = basis === 'count'
    const goal = { type: 'reach', basis, aggregation: g.aggregation || 'sum', direction: g.direction || 'increase' }
    if (g.key) goal.key = g.key
    if (g.perYear != null) {
      // A total for the year: a count is a whole number of entries; a figure
      // is rounded where its owner reads it.
      const plan = yearPlan(now)
      const figure = yearFigure(g.perYear, plan, counted ? null : owner?.to)
      goal.targetValue = counted ? figure : owner ? owner.store(figure) : store(figure)
      Object.assign(goal, yearStamps(plan))
      if (g.fromStart) goal.countFrom = 'start'
      return goal
    }
    if (g.targetValue != null) goal.targetValue = counted ? Math.round(g.targetValue) : store(g.targetValue)
    // A total over a period ("100 km a month") is that period's.
    if (g.period) goal.period = g.period
    if (g.scope) goal.scope = g.scope
    return goal
  }

  return undefined
}
