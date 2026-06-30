// Pure pace-line math for TARGET and PROJECT trackers. Works in real (unscaled)
// numbers — callers convert stored integers via utils/scale.js first.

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
