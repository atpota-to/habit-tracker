// Pure pace-line math for Projects (the fraction of steps done against the
// days gone). A goal's pace toward its date, checkpoints and all, is
// utils/goalPace.js (D-30).

const MS_PER_DAY = 24 * 60 * 60 * 1000

function startOfDay(d) {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}

export function daysBetween(a, b) {
  return Math.round((startOfDay(b) - startOfDay(a)) / MS_PER_DAY)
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
