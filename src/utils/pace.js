// Pure pace-line math for reach-goal Number trackers and Projects. Works in real
// (unscaled) numbers — callers convert stored integers via utils/scale.js first.
//
// Substrate-recut: a Number tracker's target/direction/deadline now live under
// `value.goal` (a `reach` goal), not as top-level tracker fields. `targetPace`/
// `projectPace` stay pure and primitive; `targetPaceForTracker` is the tracker-
// aware adapter that reads `value.goal.{targetValue,direction,deadline}` (+
// startValue / value.startDate) and unscales, so callers don't reach into the
// goal shape inline.

import { fromStored } from './scale.js'

const MS_PER_DAY = 24 * 60 * 60 * 1000

function startOfDay(d) {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}

export function daysBetween(a, b) {
  return Math.round((startOfDay(b) - startOfDay(a)) / MS_PER_DAY)
}

// TARGET pace: where you "should" be today on a straight line from start to target.
// Returns null-ish fields gracefully when dates are missing.
export function targetPace({
  startValue = 0,
  targetValue,
  startDate,
  targetDate,
  direction = 'increase',
  current = 0,
  today = new Date(),
}) {
  if (startDate == null || targetDate == null) {
    return { hasPace: false, onPace: null, expectedToday: null, requiredRate: null, projectedFinishValue: null, deltaFromExpected: null }
  }
  const totalDays = Math.max(1, daysBetween(startDate, targetDate))
  const elapsed = Math.max(0, Math.min(totalDays, daysBetween(startDate, today)))
  const requiredRate = (targetValue - startValue) / totalDays
  const expectedToday = startValue + requiredRate * elapsed
  const observedRate = elapsed > 0 ? (current - startValue) / elapsed : 0
  const remaining = totalDays - elapsed
  const projectedFinishValue = current + observedRate * remaining
  const onPace = direction === 'increase' ? current >= expectedToday : current <= expectedToday
  return {
    hasPace: true,
    onPace,
    expectedToday,
    requiredRate,
    projectedFinishValue,
    deltaFromExpected: current - expectedToday,
  }
}

// Tracker-aware TARGET pace. Reads the reach goal off `value.goal`
// (targetValue/direction/deadline, plus optional startValue) and `value.startDate`,
// unscaling to REAL numbers at the tracker's scale. `current` is the REAL current
// reading (callers derive it via deriveGoalStatus/metrics). Returns the same shape
// as targetPace; `hasPace:false` when the tracker has no dated reach goal.
export function targetPaceForTracker(tracker, { current = 0, today = new Date() } = {}) {
  const v = tracker?.value || {}
  const goal = v.goal || {}
  const scale = v.scale || 0
  const targetValueScaled = goal.targetValue != null ? Number(goal.targetValue) : null
  const targetDate = goal.deadline ?? v.targetDate ?? null
  if (goal.type !== 'reach' || targetValueScaled == null || v.startDate == null || targetDate == null) {
    return { hasPace: false, onPace: null, expectedToday: null, requiredRate: null, projectedFinishValue: null, deltaFromExpected: null }
  }
  return targetPace({
    startValue: fromStored(Number(goal.startValue) || 0, scale),
    targetValue: fromStored(targetValueScaled, scale),
    startDate: v.startDate,
    targetDate,
    direction: goal.direction || 'increase',
    current,
    today,
  })
}

// PROJECT pace: expected fraction complete today vs actual.
export function projectPace({ startDate, targetDate, actualPct = 0, today = new Date() }) {
  if (startDate == null || targetDate == null) {
    return { hasPace: false, onPace: null, expectedPct: null }
  }
  const totalDays = Math.max(1, daysBetween(startDate, targetDate))
  const elapsed = Math.max(0, Math.min(totalDays, daysBetween(startDate, today)))
  const expectedPct = elapsed / totalDays
  return { hasPace: true, onPace: actualPct >= expectedPct, expectedPct }
}
