import CoreSample from './grain/CoreSample.jsx'
import { substrateOf } from '../constants/kinds.js'
import { openDetail } from '../state/uiStore.js'
import { projectMilestoneStatus } from '../state/trackerStore.js'
import { todayLocalDate } from '../services/trackerService.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, formatReading } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import { todayValueScaled } from '../utils/metrics.js'

// GRAIN: a tracker on the home board is a CORE SAMPLE band, not a card — the
// stacked 4u `band` form: the name line at full voice, today's reading hard
// right, and the last 28 local days as a full-width strip of cells with TODAY
// AT THE RIGHT EDGE (under the reading). No box, no glass, no left spine, no
// glyph tile, no per-substrate colour. The whole band is one tap into detail.

const DAY_MS = 86400000

// One number per LOCAL day, whatever the substrate stores:
//   number  — the day's datapoint (one entry/day, so the sum IS the value)
//   time    — summed session seconds
//   list / game — one per entry (each carries value 1)
//   dataset — one per row (dataset entries OMIT `value`, so presence counts)
function dailyTotals(entries) {
  const map = new Map()
  for (const e of entries || []) {
    const d = e.value?.date
    if (!d) continue
    const raw = Number(e.value?.value)
    map.set(d, (map.get(d) || 0) + (Number.isFinite(raw) ? raw : 1))
  }
  return map
}

// A daily reach target (scaled like the day's own value) when the goal really is
// a per-day one — 'latest' aggregation. Cumulative sum/mean goals measure a
// climb across days, so no single day can be judged against them.
function dailyTargetOf(tracker) {
  const goal = tracker?.value?.goal
  if (!goal || goal.type !== 'reach') return null
  if (goal.aggregation != null && goal.aggregation !== 'latest') return null
  const t = Number(goal.targetValue)
  return Number.isFinite(t) && t > 0 ? t : null
}

// The last `cells` local days, oldest → newest, as CoreSample states. A day with
// no entry is 'none' (void, not a miss — the tracker may not have existed yet);
// an explicitly logged 0 is a real 'missed'.
export function coreDays(tracker, entries, cells = 28) {
  const totals = dailyTotals(entries)
  const target = dailyTargetOf(tracker)
  const out = []
  const now = new Date()
  for (let i = cells - 1; i >= 0; i--) {
    const d = new Date(now.getTime() - i * DAY_MS)
    const date = todayLocalDate(d)
    const v = totals.get(date)
    let state = 'none'
    if (v != null) {
      if (v <= 0) state = 'missed'
      else state = target != null && v < target ? 'partial' : 'kept'
    }
    out.push({ date, state })
  }
  return out
}

// Today's reading in one short phrase — the value that sits at the right of a
// board row. Shared with the home screen's KEPT stratum.
export function todaySummary(tracker, entries) {
  const substrate = substrateOf(tracker)
  const v = tracker?.value || {}
  const today = todayLocalDate()

  if (substrate === 'project') {
    const rows = projectMilestoneStatus(tracker)
    return `${rows.filter((r) => r.done).length}/${rows.length}`
  }
  if (substrate === 'time') {
    let secs = 0
    for (const e of entries || []) if (e.value?.date === today) secs += Number(e.value?.value) || 0
    return secs > 0 ? formatDuration(secs) : '—'
  }
  if (substrate === 'list' || substrate === 'dataset' || substrate === 'game') {
    const n = (entries || []).filter((e) => e.value?.date === today).length
    return n > 0 ? formatNum(n) : '—'
  }
  // number — a MEASURED reading, so it prints in full ("2,000 ml", never
  // "2k ml"): this is the number the user is trying to hit, and it has to read
  // the same as the target beside it.
  const scaled = todayValueScaled(entries)
  if (scaled == null) return '—'
  const real = fromStored(scaled, v.scale || 0)
  if (v.inputMethod === 'toggle') return real >= 1 ? 'Done' : 'Missed'
  return formatReading(real, v.unit)
}

export default function TrackerCard({ tracker, entries = [] }) {
  if (!tracker?.uri) return null
  const v = tracker.value || {}
  const name = v.name || 'Untitled'
  return (
    <CoreSample
      band
      label={name}
      days={coreDays(tracker, entries)}
      value={todaySummary(tracker, entries)}
      onPress={() => openDetail(tracker.uri)}
      ariaLabel={`${name}, ${todaySummary(tracker, entries)} today — open details`}
    />
  )
}
