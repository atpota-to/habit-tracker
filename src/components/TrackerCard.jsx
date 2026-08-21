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
// stacked 4u `band` form: the name line at full voice, a reading hard right,
// and a full-width strip of cells. The strip tells the truth about the
// tracker's SHAPE, not just its days:
//   · daily trackers   — the last 28 local days, TODAY AT THE RIGHT EDGE,
//     'partial' when a day fell short of its per-day benchmark
//   · weekly trackers  — (a streak goal on a weekly cadence) four week
//     segments, the running week ringed: a game night is not a daily failure
//   · projects         — one segment per milestone, the current one ringed:
//     projects have no daily entries, and 28 permanently empty slots read as
//     neglect when the honest state is "1 of 3 done"
// The value slot is silent unless it has a reading (today's accent ring
// already says "nothing yet today"); a list peeks its latest line in the
// quiet voice, because a list is about its words, not its count.
// No box, no glass, no glyph tile. The whole band is one tap into detail.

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

// A per-day benchmark (scaled like the day's own value) when the goal really
// judges single days: a 'latest'-aggregation reach target IS the day's ask,
// and a 'mean' reach target is the value every day is averaged against — a
// day under it drags the mean, so it honestly reads 'partial' (this is what
// gives TIME bands intensity: "average 2h/day" makes a 20-minute day lighter
// than a 3-hour one). Cumulative 'sum' goals measure a climb across days, so
// no single day can be judged against them.
function dailyTargetOf(tracker) {
  const goal = tracker?.value?.goal
  if (!goal || goal.type !== 'reach') return null
  const agg = goal.aggregation
  if (agg != null && agg !== 'latest' && agg !== 'mean') return null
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

// A weekly-shaped tracker: a streak goal on a weekly cadence ("play once a
// week"). Its band buckets by week instead of imposing a daily grid.
function weeklyStreakGoal(tracker) {
  const goal = tracker?.value?.goal
  return goal?.type === 'streak' && goal?.cadence?.frequency === 'weekly' ? goal : null
}

// Four rolling 7-day buckets ending today, oldest → newest. A week is 'kept'
// when it has at least `timesPerPeriod` ACTIVE DAYS (deduped by date — the
// same per-active-day reading leveling uses; a number day must carry a
// positive value, anything else counts by presence). A started-but-short week
// is 'partial'; the running week wears the ring.
function weekBuckets(tracker, entries, goal, weeks = 4) {
  const times = Math.max(1, Math.floor(Number(goal?.cadence?.timesPerPeriod)) || 1)
  const isNumber = substrateOf(tracker) === 'number'
  const active = new Set()
  for (const e of entries || []) {
    const v = e.value
    if (!v?.date) continue
    if (isNumber && !(Number(v.value) > 0)) continue
    active.add(v.date)
  }
  const now = new Date()
  const out = []
  let met = 0
  for (let w = weeks - 1; w >= 0; w--) {
    let count = 0
    for (let d = 0; d < 7; d++) {
      const date = todayLocalDate(new Date(now.getTime() - (w * 7 + d) * DAY_MS))
      if (active.has(date)) count++
    }
    const kept = count >= times
    if (kept) met++
    out.push({ date: null, state: kept ? 'kept' : count > 0 ? 'partial' : 'none', ring: w === 0 })
  }
  return { days: out, met, weeks }
}

// One segment per milestone, the current (first undone, unbroken) one ringed.
function milestoneSegments(tracker) {
  const rows = projectMilestoneStatus(tracker)
  if (rows.length === 0) return null
  const cur = rows.findIndex((m) => !m.done && !m.broken)
  return {
    days: rows.map((m, i) => ({ date: null, state: m.done ? 'kept' : 'none', ring: i === cur })),
    done: rows.filter((m) => m.done).length,
    total: rows.length,
  }
}

// The newest entry, by creation time (entry order in the store is not
// guaranteed here).
function latestEntry(entries) {
  let best = null
  let bestT = ''
  for (const e of entries || []) {
    const t = String(e.value?.createdAt || e.value?.date || '')
    if (!best || t > bestT) {
      best = e
      bestT = t
    }
  }
  return best
}

// The band's reading. `null` value = silence: today's accent ring already says
// "nothing yet today", and an em-dash repeated down the board was the same
// fact printed ten times. A list peeks its latest line in the quiet voice.
export function bandReading(tracker, entries) {
  const substrate = substrateOf(tracker)
  const v = tracker?.value || {}
  const today = todayLocalDate()

  if (substrate === 'list') {
    const last = latestEntry(entries)
    const text = last?.value?.title || last?.value?.note || last?.value?.choice || null
    return text ? { value: text, tone: 'quiet' } : { value: null }
  }
  if (substrate === 'time') {
    let secs = 0
    for (const e of entries || []) if (e.value?.date === today) secs += Number(e.value?.value) || 0
    return { value: secs > 0 ? formatDuration(secs) : null }
  }
  if (substrate === 'dataset' || substrate === 'game') {
    const n = (entries || []).filter((e) => e.value?.date === today).length
    return { value: n > 0 ? formatNum(n) : null }
  }
  // number — a MEASURED reading, so it prints in full ("2,000 ml", never
  // "2k ml"): this is the number the user is trying to hit, and it has to read
  // the same as the target beside it. Unlogged is silence, not "0".
  const scaled = todayValueScaled(entries)
  if (scaled == null) return { value: null }
  const real = fromStored(scaled, v.scale || 0)
  if (v.inputMethod === 'toggle') return { value: real >= 1 ? 'Done' : 'Missed' }
  return { value: formatReading(real, v.unit) }
}

export default function TrackerCard({ tracker, entries = [] }) {
  if (!tracker?.uri) return null
  const v = tracker.value || {}
  const name = v.name || 'Untitled'
  const substrate = substrateOf(tracker)

  let days
  let cells
  let segments = false
  let reading

  const weeklyGoal = substrate !== 'project' ? weeklyStreakGoal(tracker) : null
  if (substrate === 'project') {
    const seg = milestoneSegments(tracker)
    if (seg) {
      days = seg.days
      cells = seg.days.length
      segments = true
      reading = { value: `${seg.done}/${seg.total}` }
    } else {
      // A project with no milestones yet: an empty day strip, like a new tracker.
      days = coreDays(tracker, entries)
      cells = 28
      reading = { value: null }
    }
  } else if (weeklyGoal) {
    const wk = weekBuckets(tracker, entries, weeklyGoal)
    days = wk.days
    cells = wk.days.length
    segments = true
    reading = { value: `${wk.met} of ${wk.weeks} weeks` }
  } else {
    days = coreDays(tracker, entries)
    cells = 28
    reading = bandReading(tracker, entries)
  }

  return (
    <CoreSample
      band
      segments={segments}
      label={name}
      days={days}
      cells={cells}
      value={reading.value ?? undefined}
      valueTone={reading.tone || 'ink'}
      onPress={() => openDetail(tracker.uri)}
      ariaLabel={`${name}${reading.value ? `, ${reading.value}` : ''} — open details`}
    />
  )
}
