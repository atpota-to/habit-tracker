// Solo (detail) view helpers — MULTITRACK §G "Solo (detail)".
//
// PURE. Nothing here reads a store, a service or the DOM; it only composes the
// existing pure utils (`timeline`, `goals`, `analytics`, `scale`, `duration`,
// `format`) and `constants/kinds` into the handful of readings a solo head and
// a solo body print. No derivation is invented here: the goal engine, the mark
// engine and the analytics tallies stay where they are.
//
// Readings follow §I — a figure with a unit and a scope, misses counted and
// never scolded.

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { fromStored } from './scale.js'
import { formatNum } from './format.js'
import { deriveGoalStatus } from './goals.js'
import { dayKey, dayName, hoursSpaced, paceFor, keptOnDate, windowFor, LANE } from './timeline.js'

/* ---- small formatters ----------------------------------------------------- */

const scaleOf = (t) => t?.value?.scale || 0
const unitOf = (t) => t?.value?.unit || ''

/** A real number in the track's own voice ("14.2", "1,250"). */
export function fmtReal(n, scale = 0) {
  if (n == null || !Number.isFinite(Number(n))) return ''
  const v = Number(n)
  return scale > 0 ? v.toFixed(Math.min(scale, 3)) : formatNum(v)
}

/** A target prints as short as it is true: "20", not "20.0". */
export function fmtShort(n, scale = 0) {
  const s = fmtReal(n, scale)
  return s.includes('.') ? s.replace(/\.?0+$/, '') : s
}

/* ---- the head ------------------------------------------------------------- */

/**
 * "TIME" · "NUMBER" · "PROJECT" — the caps word after SOLO in the head
 * (§I: caps labels are nouns). The substrate's own name, not its marketing
 * label: the six words of §0 are the ones the rest of the contract uses.
 */
const KIND_WORD = {
  number: 'Number',
  time: 'Time',
  list: 'List',
  dataset: 'Dataset',
  game: 'Game',
  project: 'Project',
}

export function soloKind(tracker) {
  return KIND_WORD[substrateOf(tracker)] || 'Track'
}

/**
 * The solo head's spec line — Solo-Time.dc.html: "Time · clock · Fiction,
 * Papers, With kid · goal 30 min a day". Substrate, input method, the one
 * clause that says what this track is made of, and the goal. Dim, 12px, and
 * never longer than it has to be: a track with no unit, no categories and no
 * goal reads "Number · counter".
 */
export function specLine(tracker, { goal = true, now = new Date() } = {}) {
  if (!tracker) return ''
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  const out = [KIND_WORD[substrate] || 'Track']

  // The input method by its own name (the vocabulary of §E.2: "number ·
  // value", "number · counter", "time"), lowercase like the artboard's
  // "clock". A project has none.
  const method = inputMethodOf(tracker)
  if (method && substrate !== 'project') out.push(String(method).toLowerCase())

  // One fact, one place (§I): the categories, the fields and the step count
  // are drawn by the body (the category bars, the table, the head figure),
  // so the line names only what nothing else on the page says.
  if (substrate === 'list') {
    const vocab = (v.vocabulary || []).filter(Boolean)
    if (vocab.length) out.push(vocab.length > 3 ? `${vocab.slice(0, 3).join(', ')} +${vocab.length - 3}` : vocab.join(', '))
  } else if (substrate === 'project') {
    if (v.targetDate) {
      const d = new Date(v.targetDate)
      if (!Number.isNaN(d.getTime())) {
        out.push(`due ${d.toLocaleDateString(undefined, { day: 'numeric', month: 'short' })}`)
        const left = runOut(v.targetDate, now)
        if (left) out.push(left)
      }
    }
  } else if (substrate === 'number') {
    if (method === 'rating') {
      const r = v.rating || {}
      const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
      const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
      out.push(`${min} to ${max}`)
    } else if (v.unit) {
      out.push(v.unit)
    }
  }

  // The head figure already reads "6.1 of 20 km this week" for a track with
  // a target, so the line repeats the goal only when the figure cannot.
  const clause = goal ? goalClause(tracker) : null
  if (clause) out.push(clause)
  return out.join(' · ')
}

/**
 * "6 weeks left", "3 days left", "due today", "4 days over" — the run-out to
 * a due date, or '' without one. A date already past says so rather than
 * counting backwards.
 */
export function runOut(targetDate, now = new Date()) {
  if (!targetDate) return ''
  const end = new Date(targetDate)
  if (Number.isNaN(end.getTime())) return ''
  const days = Math.round((end - now) / 864e5)
  if (days < 0) return `${-days} ${-days === 1 ? 'day' : 'days'} over`
  if (days === 0) return 'due today'
  if (days < 14) return `${days} ${days === 1 ? 'day' : 'days'} left`
  const weeks = Math.round(days / 7)
  return `${weeks} weeks left`
}

const CADENCE_WORD = { daily: 'a day', weekly: 'a week', monthly: 'a month', yearly: 'a year' }
const PERIOD_WORD = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }

/**
 * The goal clause of a solo's spec line — "goal 30 min a day", "goal 20 km a
 * week", "goal every day". `null` for an open track.
 */
export function goalClause(tracker) {
  const g = goalOf(tracker)
  if (!g || g.type == null) return null
  const substrate = substrateOf(tracker)
  const time = substrate === 'time'
  const scale = substrate === 'number' ? scaleOf(tracker) : 0
  const unit = time ? '' : unitOf(tracker)
  const freq = g.cadence?.frequency || 'daily'
  // A time target is written in the artboards' duration voice — "30 min",
  // "10 h", "2 h 15" — the same one `utils/timeline.js` gives every reading
  // and `mt/spec.js#goalLine` gives every spec.
  const amount = (raw) => {
    const real = fromStored(Number(raw) || 0, scale)
    return time ? hoursSpaced(real) : `${fmtShort(real, scale)}${unit ? ` ${unit}` : ''}`
  }
  if (g.type === 'streak') {
    const times = Number(g.cadence?.timesPerPeriod) || 1
    if (times > 1) return `goal ${times}× a ${PERIOD_WORD[freq] || 'day'}`
    return `goal every ${PERIOD_WORD[freq] || 'day'}`
  }
  if (g.type === 'range') return `goal ${amount(g.min ?? 0)} to ${amount(g.max ?? 0)}`
  if (g.type === 'limit') return `goal under ${amount(g.targetValue ?? 0)} ${CADENCE_WORD[freq] || 'a day'}`
  // reach — a sum spreads over its cadence, and so does a MEAN (30 minutes a
  // day, averaged): only a `latest` target stands on its own.
  const head = `goal ${amount(g.targetValue ?? 0)}`
  return g.aggregation === 'latest' ? head : `${head} ${CADENCE_WORD[freq] || 'a day'}`
}

/**
 * The figure block at the right of a solo head: `{ fig, sub }` or null when
 * the track has no reading to print (§G — the slot is silent, never an
 * em-dash, and never a false 0).
 */
export function soloFigure(tracker, entries = [], now = new Date(), liveSeconds = 0) {
  const substrate = substrateOf(tracker)
  const today = dayKey(now)
  const onToday = (entries || []).filter((e) => e?.value?.date === today)

  if (substrate === 'time') {
    // The clock ticking right now belongs to today's figure, or the head and
    // the session list below it would print two different totals.
    const secs = onToday.reduce((n, e) => n + (Number(e.value?.value) || 0), 0) + Math.max(0, liveSeconds)
    if (!secs) return null
    return { fig: hoursSpaced(secs), sub: 'today' }
  }

  if (substrate === 'project') {
    const ms = tracker.value?.milestones || []
    if (!ms.length) return null
    const done = ms.filter((m) => m.done && !m.trackerUri).length
    return { fig: `${done} of ${ms.length}`, sub: 'steps' }
  }

  if (substrate === 'list' || substrate === 'dataset' || substrate === 'game') {
    const win = windowFor('week', now, now)
    const from = dayKey(win.start)
    const n = (entries || []).filter((e) => {
      const d = e?.value?.date
      return d != null && d >= from && d <= today
    }).length
    if (!n) return null
    const one = n === 1
    const word = substrate === 'list' ? `${one ? 'note' : 'notes'} this week` : substrate === 'dataset' ? `${one ? 'row' : 'rows'} this week` : 'played this week'
    return { fig: String(n), sub: word }
  }

  // number
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const status = deriveGoalStatus(tracker, entries)
  if (status?.type === 'reach' && Number.isFinite(Number(status.target)) && Number(status.target) > 0) {
    // The scope rides under the figure ("km this week", "glasses today"), so
    // the spec line need not say the goal again.
    const g = goalOf(tracker)
    const freq = g?.cadence?.frequency || 'daily'
    const scope = g?.aggregation === 'latest' || freq === 'daily' ? 'today' : `this ${PERIOD_WORD[freq] || 'week'}`
    return {
      fig: `${fmtReal(status.current ?? 0, scale)} of ${fmtShort(status.target, scale)}`,
      sub: `${unit || 'so far'} ${scope}`,
    }
  }
  const pace = paceFor(tracker)
  const last = onToday.length ? Number(onToday[onToday.length - 1].value?.value) : null
  if (last == null || !Number.isFinite(last)) return null
  const real = fromStored(last, scale)
  if (inputMethodOf(tracker) === 'counter' && pace) {
    return { fig: `${fmtReal(real, scale)} of ${fmtShort(pace, scale)}`, sub: unit || 'today' }
  }
  return { fig: fmtReal(real, scale), sub: unit || 'today' }
}

/* ---- the number body ------------------------------------------------------ */

/**
 * "This week" for a number track, over the window the lane draws.
 * `kept`/`short` are only counted when the track carries a goal — a track with
 * no goal is never short of anything.
 *
 * @returns {{kept, short, days, total, best, mean, unit}}
 */
export function weekNumberFigures(tracker, entries, win, now = new Date()) {
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const today = dayKey(now)
  const days = (win?.cols || []).filter((c) => c.key <= today)
  const inWin = (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && days.some((c) => c.key === d)
  })

  const values = inWin.map((e) => fromStored(Number(e.value?.value) || 0, scale))
  const total = values.reduce((a, b) => a + b, 0)
  const best = values.length ? Math.max(...values) : null
  const mean = values.length ? total / values.length : null

  let kept = null
  let short = null
  if (goalOf(tracker)?.type != null) {
    kept = days.filter((c) => keptOnDate(tracker, entries, c.key, now)).length
    short = Math.max(0, days.length - kept)
  }

  return {
    kept,
    short,
    days: days.length,
    total: `${fmtReal(total, scale)}${unit ? ` ${unit}` : ''}`,
    best: best == null ? null : `${fmtReal(best, scale)}${unit ? ` ${unit}` : ''}`,
    // A rating has no meaningful sum — six moods do not add up to twenty.
    mean: mean == null ? null : `${fmtShort(Math.round(mean * 10) / 10, Math.max(scale, 1))}${unit ? ` ${unit}` : ''}`,
    unit,
  }
}

/**
 * Where the pace line sits in a number lane, as a 0..1 fraction DOWN the lane
 * — the same arithmetic `utils/timeline.js#numberMarks` uses for its bars, read
 * back off the bars it produced so the line and the bars can never disagree.
 * `null` when the track has no pace, or draws no bars (ticks, squares, steps
 * carry their own benchmark).
 */
export function paceLineY(marks = [], pace) {
  if (!pace || !Number.isFinite(Number(pace))) return null
  const bars = marks.filter((m) => m.kind === 'bar')
  if (!bars.length) return null
  const maxIn = bars.reduce((m, b) => Math.max(m, Number(b.value) || 0), 0)
  const denom = Math.max(pace * 2, maxIn, 1e-9)
  const frac = Math.max(0, Math.min(1, pace / denom))
  return LANE.barBase - frac * LANE.barMax
}

/* ---- the time body -------------------------------------------------------- */

/**
 * The hour band a time solo draws: 06–24 by default (Solo-Time.dc.html),
 * widened at both ends to hold every session in `dayKeys` — and every moment
 * in `moments`, which is how the running clip and NOW itself stay on the
 * board at four in the morning (a playhead outside the window draws nothing).
 *
 * @returns {[number, number]} [firstHour, lastHourExclusive]
 */
export function hourSpan(entries = [], dayKeys = [], moments = []) {
  let lo = 6
  let hi = 24
  const keys = new Set(dayKeys)
  const widen = (d, endish) => {
    if (!d || Number.isNaN(d.getTime())) return
    if (endish) {
      const h = d.getHours() + (d.getMinutes() > 0 || d.getSeconds() > 0 ? 1 : 0)
      hi = Math.max(hi, Math.min(24, h))
    }
    lo = Math.min(lo, d.getHours())
  }
  for (const e of entries) {
    if (!keys.has(e?.value?.date)) continue
    widen(e.value?.startedAt ? new Date(e.value.startedAt) : null, false)
    widen(e.value?.endedAt ? new Date(e.value.endedAt) : null, true)
  }
  for (const m of moments) widen(m instanceof Date ? m : m ? new Date(m) : null, true)
  return [Math.max(0, Math.min(lo, 23)), Math.max(lo + 1, hi)]
}

/**
 * A day window clipped to `[h0, h1)` — the hour band above. The shape is the
 * one `utils/timeline.js` returns, so `marksFor`/`nowX`/`Ruler` all read it.
 */
export function hourWindow(day, h0, h1, now = new Date()) {
  const base = windowFor('day', day, now)
  const cols = base.cols.slice(h0, h1)
  if (!cols.length) return base
  return { zoom: 'day', start: cols[0].start, end: cols[cols.length - 1].end, cols }
}

/** The seven days a time solo shows: oldest first, today last. */
export function weekDays(now = new Date()) {
  const out = []
  for (let i = 6; i >= 0; i--) {
    const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i)
    out.push({ key: dayKey(d), date: d, label: dayName(d), today: i === 0 })
  }
  return out
}
