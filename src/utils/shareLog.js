// The figure an accountability post carries (plan P6.14, data-map §2.19):
// what trackerStore's auto-share and "Preview a post" put after the tracker's
// name. PURE: (tracker, entries, options) → { valueText, period, total,
// streak }, worded by utils/shareText.js#accountabilityPost.
//
// A figure is never worded as if it were one log when it is a total: a
// summed reach goal reads through the goal engine (utils/goals.js
// #deriveGoalStatus), which honours the goal's window, so a "20 km a week"
// tracker posts "Run this week: 14.1 of 20 km", not every kilometre ever run.
//
//   number, streak goal     the streak (the post says "· 6-day streak")
//   number, reach, sum      "14.1 of 20 km" with `period` ("this week",
//                           from the goal's scope) or `total` (no window:
//                           "Run so far: …")
//   number, reach, mean     "3.3 avg" (in its window when it has one)
//   number, reach, latest   the latest reading, "8 glasses"
//   number, other or none   the latest reading
//   time                    today's summed duration ("1:30"); the streak for
//                           a streak goal, counting sessions per day
//   valueScaled given       that one value (a new best), no window
//   list, dataset, project  no figure (the note, or the caller's words)
//
// A measured amount (D-24) prints through utils/figures.js: the post is
// composed once for everyone in the composer's units (D-25), and the composer
// is the tracker's owner, so the adapter's default (the owner's system, their
// pin honoured) is right. "Run this week: 14.10 of 20 km", "8.76 of 12.43 mi".
//
// Private fields (P8.3, D-26): a form posts no figure here, and its share
// triggers are cadence only, so nothing a column off your profile or in a
// private space holds can reach a post. A workout (P8.5, D-28) is a form and
// posts no figure here either ("Logged Running"); the check-in summary's
// workout line is shareText.js#datasetShareLine's, from public columns only.
// TRAP for any later figure: a form's must read only public inputs
// (fieldPrivacy.js#metricOnBroadcast, #goalOnBroadcast, #fieldOnBroadcast)
// from public values (#broadcastRows: the owner's `entries` are joined with
// their private parts), and so must any trigger that fires on one (a goal
// met, a record).

import { substrateOf, goalOf } from '../constants/kinds.js'
import { countFromDay, deriveGoalStatus } from './goals.js'
import { dayText } from './goalPace.js'
import { habitStreak, habitPeriod, habitTarget } from './metrics.js'
import { dailyDurationTotals, dailyItemCounts } from './analytics.js'
import { formatDuration } from './duration.js'
import { fromStored } from './scale.js'
import { forOthers, formatNum } from './format.js'
import { isMeasured, measuredFigure, measuredFigureStored } from './figures.js'

const localDay = (d) => {
  const x = d instanceof Date ? d : new Date(d)
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`
}

/** The window a goal's figure covers, in words: "today", "this week", "this month", "in the last 7 days", else "". */
export function goalPeriodWords(goal) {
  if (!goal || goal.scope !== 'current') return ''
  if (goal.period === 'day') return 'today'
  if (goal.period === 'week') return 'this week'
  if (goal.period === 'month') return 'this month'
  if (goal.period === 'rolling') return `in the last ${Number(goal.rollingWindowDays) || 7} days`
  return ''
}

const withUnit = (n, unit) => `${formatNum(n)}${unit ? ` ${unit}` : ''}`

/**
 * The figure for a tracker's post: `{ valueText, period, total, streak }`.
 * `valueScaled` (a stored value) overrides the derived figure (a record's
 * value). `now` pins the clock.
 */
export const logShareFigure = (tracker, entries = [], opts = {}) => forOthers(() => shareFigure(tracker, entries, opts))

function shareFigure(tracker, entries, { valueScaled = null, now = new Date() }) {
  const out = { valueText: '', period: '', total: false, streak: 0 }
  if (!tracker) return out
  const v = tracker.value || {}
  const substrate = substrateOf(tracker)
  const goal = goalOf(tracker)
  const list = entries || []
  if (substrate === 'number') {
    const unit = v.unit || ''
    if (valueScaled != null) {
      out.valueText = measuredFigureStored(tracker, valueScaled) ?? withUnit(fromStored(valueScaled, v.scale || 0), unit)
      return out
    }
    if (goal?.type === 'streak') {
      out.streak = habitStreak(list, habitPeriod(tracker), habitTarget(tracker), now)
      return out
    }
    const s = deriveGoalStatus(tracker, list, { now })
    if (!s || s.indeterminate || s.current == null || !Number.isFinite(Number(s.current))) return out
    const u = s.unit || unit
    // The status's figures are record numbers (base units when measured);
    // a limit of 0 counts clean days, never an amount (utils/goals.js).
    const measured = s.unit !== 'days' && isMeasured(tracker)
    const mf = (n, o) => (measured ? measuredFigure(tracker, n, o) : null)
    if (goal?.type === 'reach') {
      const agg = goal.aggregation || 'latest'
      if (agg === 'sum') {
        if (Number(s.target) > 0) {
          out.valueText = measured ? `${mf(s.current, { bare: true })} of ${mf(s.target, { trim: true })}` : `${formatNum(s.current)} of ${withUnit(s.target, u)}`
        } else {
          out.valueText = mf(s.current) ?? withUnit(s.current, u)
        }
        // A total counting from its start (D-30) says from when: "Books
        // since 1 Jan: 7 of 24 books"; only a total over all time is "so far".
        const since = dayText(countFromDay(goal, 'sum', tracker), now)
        out.period = goalPeriodWords(goal) || (since ? `since ${since}` : '')
        out.total = !out.period
      } else if (agg === 'mean') {
        out.valueText = `${mf(s.current) ?? withUnit(s.current, u)} avg`
        out.period = goalPeriodWords(goal)
      } else {
        out.valueText = mf(s.current) ?? withUnit(s.current, u)
      }
      return out
    }
    out.valueText = mf(s.current) ?? withUnit(s.current, u)
    return out
  }
  if (substrate === 'time') {
    if (goal?.type === 'streak') out.streak = habitStreak(dailyItemCounts(list), habitPeriod(tracker), habitTarget(tracker), now)
    if (valueScaled != null) {
      out.valueText = formatDuration(valueScaled)
      return out
    }
    const today = localDay(now)
    const secs = dailyDurationTotals(list).find((e) => e.value?.date === today)?.value?.value || 0
    if (secs > 0) out.valueText = formatDuration(secs)
    return out
  }
  return out
}
