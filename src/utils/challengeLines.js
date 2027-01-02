// A challenge's lines (D-51; spec §6 "Trends and Insights", "How it's
// going"): everyone's running total since the first day, day by day, with
// the even pace to its target, and a group's week together. Pure: the
// members' days come in (this device's entries for you, a group's space or
// the index for the others), words and geometry go out. Derived, never stored.
// One won on days (D-67) draws each person's longest streak so far, or, won on
// weeks or months, which of them each person made.
//
//   linesMeasure(v, { space })            → 'total' | 'run' | 'periods' | null
//   memberDays(v, tracker, entries, m)    → Map(day → real) | null
//   indexDays(v, rows, m)                 → Map(did → Map(day → real))
//   linesMembers(ranked, { max, of })     → who gets a line (you, then the leaders)
//   challengeLines(v, members, { now })   → the chart's model
//   paceStandings(v, members, { now })    → Map(id → "3.1 km ahead")
//   periodGrid(v, members, { now })       → who made which week or month
//   togetherModel(v, members, { now })    → a group's total and its week

import { dayKey, parseDayKey } from './dates.js'
import { formatNum } from './format.js'
import { goalSeriesDays } from './goals.js'
import { addDays, daysFrom, paceAlong } from './goalPace.js'
import { challengeCountProblem } from './fieldPrivacy.js'
import { fromStored } from './scale.js'
import { recordScale } from './figures.js'
import { goalStoredScale } from './figureHelpers.js'
import { daysWithin, doneDays, periodColumns, runningFigures, streakRule } from './challengeStreaks.js'
import { boardMeasure, challengeFigure, challengeUnit, countsWhole, dayOf, fmtFor, hasShared, monthOf, peopleWords, readsAsTime, streakFigure, targetNumber } from './groups.js'
import { WEEKDAY_LETTERS, WEEKDAY_NAMES, niceTicks, tickDuration, timeTicks, weekdayOf } from './trend.js'

/** The most lines one chart draws: you and the leaders. */
export const LINES_MAX = 8

const num = (x) => (x == null || !Number.isFinite(Number(x)) ? null : Number(x))
const DAY_WORDS = { weekday: 'short', day: 'numeric', month: 'short' }
const DAY_MONTH = { day: 'numeric', month: 'short' }
const words = (key, opts) => parseDayKey(key).toLocaleDateString(undefined, opts)

/**
 * What a challenge's lines add up, or null when it has none to draw: 'total'
 * for a target or a most-of that sums (an amount, time, entries, rows),
 * 'run' or 'periods' for one won on days (groups.js#boardMeasure). An
 * average, a latest reading, a limit, a range and a project's steps have no
 * running total. A public challenge (`space` false) draws only what the index
 * measures the way this app scores you (groups.js#boardMeasure).
 */
export function linesMeasure(v, { space = false } = {}) {
  const g = v?.goal
  if (!g?.type || v?.substrate === 'project') return null
  // An average has no running total (groups.js#boardMeasure's 'mean').
  if (!space || g.type === 'streak') return boardMeasure(v) === 'mean' ? null : boardMeasure(v)
  if (g.type !== 'reach') return null
  if (countsWhole(v)) return 'total'
  return g.aggregation === 'sum' ? 'total' : null
}

/**
 * One member's days inside the challenge's window, from their tracker and
 * its entries: Map(day key → the day's total, a REAL record number), or the
 * days they did it, each a 1, where days are what wins.
 * null when it can't be read: no tracker, entries not loaded, a column gone
 * private (P8.3, never scored), a goal that doesn't add up.
 */
export function memberDays(v, tracker, entries, measure = 'total') {
  if (!v || !tracker || entries == null || !measure) return null
  if (challengeCountProblem(tracker, v.goal)) return null
  const start = dayOf(v.startDate) || '0000-00-00'
  const end = dayOf(v.endDate) || '9999-12-31'
  const within = entries.filter((e) => {
    const d = e?.value?.date
    return d != null && d >= start && d <= end
  })
  const out = new Map()
  if (streakRule(v)) {
    for (const day of doneDays(v, within)) out.set(day, 1)
    return out
  }
  // The challenge's goal, never the tracker's own (challenge.js#challengeProgressFor), over its days alone.
  const { countFrom: _from, startDate: _start, deadline: _by, checkpoints: _cps, ...goal } = v.goal || {}
  const series = goalSeriesDays({ ...tracker, value: { ...tracker.value, goal } }, within, goal)
  if (!series || series.agg !== 'sum') return null
  for (const d of series.days) out.set(d.date, d.value)
  return out
}

/**
 * The index's entry rows (`did`, `entry_date`, `value`, stored integers, and a
 * form's `fields`) as each person's days: Map(did → Map(day → real)), measured
 * as its board is (sql/039: a sum of the stored values, a form's rows or the
 * column its goal reads, or the days that were done).
 */
export function indexDays(v, rows) {
  const form = v?.substrate === 'dataset'
  const scale = form ? goalStoredScale(v.template || {}, v.goal) : v?.substrate === 'number' ? recordScale(v?.template || {}) : 0
  const stored = !form ? (r) => r.value : v.goal?.basis === 'field' ? (r) => (Array.isArray(r.fields) ? r.fields : []).find((f) => f?.key === v.goal.key)?.value : () => 1
  const by = new Map()
  const onDays = !!streakRule(v)
  for (const r of rows || []) {
    const did = r?.did
    const day = String(r?.entry_date || '').slice(0, 10)
    if (!did || day.length !== 10) continue
    let m = by.get(did)
    if (!m) by.set(did, (m = new Map()))
    if (onDays) for (const d of doneDays(v, [{ date: day, value: r.value }])) m.set(d, 1)
    else m.set(day, (m.get(day) || 0) + fromStored(Number(stored(r)) || 0, scale))
  }
  return by
}

/**
 * Who gets a line, from a board's ranked rows: you, then the leaders, at
 * most `max` in all, in the board's order. `{ shown, more }`, `more` the
 * people left out: of the whole board, `of`, where only its top was read
 * (groups.js#rankPage).
 */
export function linesMembers(ranked, { max = LINES_MAX, of = 0 } = {}) {
  const rows = ranked || []
  const you = rows.find((r) => r.you)
  const others = rows.filter((r) => !r.you).slice(0, Math.max(0, max - (you ? 1 : 0)))
  const keep = new Set([...(you ? [you] : []), ...others])
  const shown = rows.filter((r) => keep.has(r))
  return { shown, more: Math.max(rows.length, of) - shown.length }
}

// The window the lines run over: its first day, the last day drawn (today,
// or its last day once over) and the day the axis ends on.
function windowOf(v, members, now) {
  const today = dayKey(now)
  let start = dayOf(v?.startDate)
  if (!start) {
    for (const m of members) for (const d of m.days?.keys() || []) if (!start || d < start) start = d
  }
  const end = dayOf(v?.endDate)
  if (!start || today < start || (end && end < start)) return null
  const last = end && end < today ? end : today
  const through = end || last
  return { start, end, last, through, today, over: !!end && end < today, slots: daysFrom(start, through) + 1, drawn: daysFrom(start, last) + 1 }
}

// The plan's line: nothing when the first day begins, the target when the last ends.
const planOf = (v, w, measure) => {
  const target = measure === 'total' && v?.goal?.type === 'reach' && w.end ? targetNumber(v) : null
  return target ? { target, points: [{ x: 0, y: 0 }, { x: w.slots, y: target }] } : null
}

// How figures print: bare in the readout ("36.2"), with the unit in a sentence ("36.2 km").
function figuresOf(v) {
  const counted = streakFigure(v)
  if (counted) return { bare: fmtFor(v, 'streak'), full: counted, unit: 'days', axis: streakRule(v).by === 'run' ? 'Longest streak, in days' : 'Days done', time: false, amount: (n) => Number(n) || 0, whole: true }
  const time = readsAsTime(v)
  const fig = challengeFigure(v)
  const whole = countsWhole(v)
  const unit = time ? '' : challengeUnit(v)
  // What the axis counts, where the figures don't say: "km", "runs", "entries".
  const axis = time ? '' : unit || (whole ? fig(2).replace(/^\S+\s*/, '') : '')
  return { bare: fmtFor(v, 'reach'), full: fig, unit, axis, time, amount: time ? (n) => Number(n) || 0 : fig.amount, whole }
}

/**
 * The chart: each member's running total (or longest streak, or days done) at
 * the end of every day since the first, from nothing, with the even pace to
 * the target as a dashed line. One won on weeks or months moves too seldom for
 * a line, and has none: `periodGrid`.
 *
 * `members`: the board's rows in its order, `[{ id, name, you, days }]`,
 * `days` a Map(day → real) or null for a member whose days couldn't be read
 * (named in `missing`, never drawn as a flat line at zero).
 *
 * Returns `{ ready: false }` before the first day or with no line to draw,
 * else `{ ready, slots, count, lines, axis, xTicks, guide, legend, readout,
 * valueText, label, missing, last }`:
 *   slots   the days the axis runs over (the whole window); count the days so far
 *   lines   [{ id, name, you, values }] values[i] the total after day i, in
 *           the numbers the axis draws (the viewer's unit; seconds for a time)
 *   axis    { max, ticks: [{ value, label }] }
 *   xTicks  [{ slot, label }] a day's label under the end of its slot
 *   guide   { to, label: "Pace to 100 km" } or null
 *   axisWords  what the axis counts, where the figures don't say ("km", "runs")
 *   readout(i) → { title: "Sat 10 Oct", rows: [{ id, name, you, value }], pace }
 *           the day's totals, highest first; `pace` the plan's figure by the
 *           end of that day ("32.3"), said "by the end of today" on the day running
 *   valueText(i) the same in one sentence, for a screen reader
 */
export function challengeLines(v, members = [], { now = new Date(), measure = linesMeasure(v) } = {}) {
  const rule = streakRule(v)
  const w = measure && (!rule || rule.freq === 'daily') ? windowOf(v, members, now) : null
  if (!w) return { ready: false, missing: [] }
  const F = figuresOf(v)
  const days = Array.from({ length: w.drawn }, (_, i) => addDays(w.start, i))
  const drawn = members.filter((m) => m.days instanceof Map)
  const missing = members.filter((m) => !(m.days instanceof Map)).map((m) => (m.you ? 'you' : m.name || 'a member'))
  if (!drawn.length) return { ready: false, missing }

  const lines = drawn.map((m) => {
    let sum = 0
    const real = rule ? runningFigures(v, m.days, days) : days.map((d) => (sum += m.days.get(d) || 0))
    return { id: m.id, name: m.you ? 'You' : m.name || 'A member', you: !!m.you, real, values: real.map(F.amount) }
  })
  const plan = planOf(v, w, measure)
  const top = Math.max(plan ? F.amount(plan.target) : 0, ...lines.map((l) => l.values[l.values.length - 1] || 0))
  const scale = F.time ? timeTicks(top) : niceTicks(0, top, { integer: F.whole })
  const axis = { max: scale.max, ticks: scale.ticks.map((t) => ({ value: t, label: F.time ? tickDuration(t) : formatNum(t) })) }

  // A label under the first day, the last, and about three between, a week apart where the window is long.
  const xTicks = []
  const step = w.slots <= 8 ? 1 : w.slots <= 35 ? 7 : Math.ceil(w.slots / 5 / 7) * 7
  for (let i = 0; i < w.slots; i += step) xTicks.push({ slot: i + 1, label: words(addDays(w.start, i), DAY_MONTH) })
  const lastSlot = xTicks[xTicks.length - 1]?.slot
  if (lastSlot !== w.slots) {
    // The last day always shows; a label too near it gives way.
    if (w.slots - lastSlot < Math.max(2, step / 2)) xTicks.pop()
    xTicks.push({ slot: w.slots, label: words(w.through, DAY_MONTH) })
  }

  const paceAt = (i) => (plan ? (plan.target * (i + 1)) / w.slots : null)
  const running = (i) => !w.over && i === w.drawn - 1
  const readout = (i) => {
    const k = Math.max(0, Math.min(w.drawn - 1, i))
    const rows = lines.map((l) => ({ id: l.id, name: l.name, you: l.you, real: l.real[k], value: F.bare(l.real[k]) })).sort((a, b) => b.real - a.real)
    const p = paceAt(k)
    return { day: days[k], title: running(k) ? `Today, ${words(days[k], DAY_MONTH)}` : words(days[k], DAY_WORDS), rows, pace: p == null ? '' : F.bare(p), paceNote: p != null && running(k) ? 'by the end of today' : '' }
  }
  const valueText = (i) => {
    const r = readout(i)
    const unit = F.unit ? ` ${F.unit}` : ''
    const who = r.rows.map((x) => `${x.name} ${x.value}${rule && x.real === 1 ? ' day' : unit}`).join(', ')
    return `${r.title}: ${who}${r.pace ? `; the pace ${r.pace}${unit}${r.paceNote ? ` ${r.paceNote}` : ''}` : ''}.`
  }
  const targetWords = plan ? F.full(plan.target, { places: 0 }) : ''
  const others = lines.filter((l) => !l.you).length
  const legend = [
    ...(lines.some((l) => l.you) ? [{ key: 'you', label: 'You' }] : []),
    ...(others ? [{ key: 'others', label: lines.some((l) => l.you) ? (others === 1 ? lines.find((l) => !l.you).name : 'Everyone else') : others === 1 ? lines[0].name : 'Everyone' }] : []),
    ...(plan ? [{ key: 'pace', label: `Pace to ${targetWords}` }] : []),
  ]
  const since = words(w.start, DAY_MONTH)
  return {
    ready: true,
    slots: w.slots,
    count: w.drawn,
    last: w.drawn - 1,
    lines: lines.map(({ real: _real, ...l }) => l),
    axis,
    xTicks,
    guide: plan ? { to: F.amount(plan.target), label: `Pace to ${targetWords}` } : null,
    legend,
    unit: F.unit,
    axisWords: F.axis,
    readout,
    valueText,
    label: `${!rule ? 'Running totals' : rule.by === 'run' ? 'The longest streak of each person' : 'The days each person has done'} since ${since}, ${peopleWords(lines.length)}${plan ? `, against the pace to ${targetWords}` : ''}`,
    missing,
  }
}

/**
 * Each member against the even pace, for the standings: Map(id → "3.1 km
 * ahead" | "2.4 km behind" | "On pace" | "Reached" | "8 km short"). Empty
 * with no target or window, or before the first day. While it runs, the
 * day isn't over, so a total is held to where the pace stood when today
 * began, as the head's own pace line is (challengeView.js#paceLine): the
 * two never disagree. Once over, it is the target a total fell short of.
 */
export function paceStandings(v, members = [], { now = new Date(), measure = linesMeasure(v) } = {}) {
  const out = new Map()
  const w = measure ? windowOf(v, members, now) : null
  const plan = w ? planOf(v, w, measure) : null
  if (!plan) return out
  const F = figuresOf(v)
  const shows = (x) => (F.whole ? x >= 1 : F.full(x) !== F.full(0))
  for (const m of members) {
    const cur = num(m.current)
    if (cur == null) continue
    if (cur >= plan.target) {
      out.set(m.id, 'Reached')
      continue
    }
    if (w.over) {
      out.set(m.id, `${F.full(plan.target - cur)} short`)
      continue
    }
    const p = paceAlong({ points: plan.points, t: daysFrom(w.start, w.today), current: cur, baseline: 0, target: plan.target, whole: F.whole, today: w.today })
    const ahead = cur - p.shown
    if (p.state === 'behind' && shows(p.behindBy)) out.set(m.id, `${F.full(p.behindBy)} behind`)
    else if (ahead > 0 && shows(ahead)) out.set(m.id, `${F.full(ahead)} ahead`)
    else out.set(m.id, 'On pace')
  }
  return out
}

/**
 * One won on weeks or months, person by person: which ones each of them made
 * (D-67). Null for anything else, before the first day, or with nobody to draw.
 *
 * `{ rows, heads, names, label, sentence, missing }`: `heads` the columns'
 * short words ("5 Oct" is too long for a square, so a week is its number in
 * the challenge, a month its first letters), `names` the same in full, `rows`
 * as `togetherModel`'s. A square is full (4) for one that counts, shaded by how
 * far along it is (1 to 3) for one that doesn't, empty (0) with nothing done,
 * and not yet (null) ahead of today. `sentence` says what a full one is and how
 * long the one running has: "A full square is a week that counts. This one
 * runs to Sunday."
 */
export function periodGrid(v, members = [], { now = new Date(), max = 8 } = {}) {
  const rule = streakRule(v)
  if (rule?.freq !== 'weekly' && rule?.freq !== 'monthly') return null
  const drawn = members.filter((m) => m.days instanceof Map)
  const columns = periodColumns(v, { now, max })
  if (!drawn.length || !columns.some((c) => c.state !== 'ahead')) return null
  const noun = rule.freq === 'weekly' ? 'week' : 'month'
  const spell = (c) => (noun === 'month' ? monthOf(c.from) : `Week ${c.n}, ${words(c.from, DAY_MONTH)} to ${words(c.to, DAY_MONTH)}`)
  const names = columns.map(spell)
  const rows = drawn.map((m) => ({
    key: m.id,
    name: m.you ? 'You' : m.name || 'A member',
    you: !!m.you,
    cells: columns.map((c, i) => {
      if (c.state === 'ahead') return { step: null, text: `${names[i]}: not yet` }
      const n = daysWithin(m.days.keys(), c)
      const step = n >= rule.need ? 4 : n ? Math.min(3, Math.ceil((n / rule.need) * 3)) : 0
      return { step, text: `${names[i]}: ${n} of ${rule.need} ${rule.need === 1 ? 'day' : 'days'}${step === 4 ? ', counts' : ''}` }
    }),
  }))
  const running = columns.find((c) => c.state === 'now')
  const until = !running ? '' : running.to === dayKey(now) ? ' This one ends today.' : ` This one runs to ${words(running.to, noun === 'week' ? { weekday: 'long' } : DAY_WORDS)}.`
  return {
    rows,
    heads: columns.map((c) => (noun === 'month' ? words(c.from, { month: 'short' }) : String(c.n))),
    names,
    corner: noun === 'week' ? 'Week' : '',
    label: `Which ${noun}s count for each person, ${peopleWords(rows.length)}`,
    sentence: `A full square is a ${noun} that counts.${until}`,
    missing: members.filter((m) => !(m.days instanceof Map)).map((m) => (m.you ? 'you' : m.name || 'a member')),
  }
}

/**
 * A group's challenge, together (D-9): what everyone's totals come to, and who
 * logged on each day of this week. Days done don't add up to anything, so one
 * won on them has no total (`total` ''), nor has one everyone reaches together,
 * whose page opens on it (D-81 §14); and one that is over has no week (`rows`
 * []): null where that leaves nothing.
 *
 * `{ total: "221.7 km", since: "since 1 Oct", rows, weekdays, weekdayNames,
 * label, sentence }` or null with nothing to add up. `rows`: `[{ key, name,
 * you, cells: [{ step, text }] }]`, a cell filled (4) on a day that member
 * logged, empty (0) on one they didn't, and not yet (null) after today or
 * outside the challenge's days. `sentence`: "Everyone logged on Sat." or
 * "Nobody has logged yet this week."
 */
export function togetherModel(v, members = [], { now = new Date(), measure = linesMeasure(v, { space: true }) } = {}) {
  const w = measure ? windowOf(v, members, now) : null
  if (!w) return null
  const rowsIn = members.filter((m) => m.days instanceof Map)
  const noTotal = !!streakRule(v) || hasShared(v)
  if (rowsIn.length < 2 || (w.over && noTotal)) return null
  const F = figuresOf(v)
  let sum = 0
  for (const m of rowsIn) for (const [d, x] of m.days) if (d >= w.start && d <= w.last) sum += x
  // This week, Monday first, as the rest of the app's weeks run.
  const today = parseDayKey(w.today)
  const monday = addDays(w.today, -weekdayOf(today))
  const week = Array.from({ length: 7 }, (_, i) => addDays(monday, i))
  const open = (d) => d <= w.today && d >= w.start && (!w.end || d <= w.end)
  const rows = rowsIn.map((m) => ({
    key: m.id,
    name: m.you ? 'You' : m.name || 'A member',
    you: !!m.you,
    cells: week.map((d, i) => {
      if (!open(d)) return { step: null, text: d > w.today ? 'Not yet' : 'Outside the challenge' }
      const on = (m.days.get(d) || 0) > 0
      return { step: on ? 4 : 0, text: `${WEEKDAY_NAMES[i]}: ${on ? 'logged' : 'nothing'}` }
    }),
  }))
  const full = week.map((d, i) => (open(d) && rows.every((r) => r.cells[i].step === 4) ? i : -1)).filter((i) => i >= 0)
  const any = rows.some((r) => r.cells.some((c) => c.step === 4))
  const list = (idx) => {
    const names = idx.map((i) => WEEKDAY_NAMES[i])
    return names.length <= 2 ? names.join(' and ') : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`
  }
  const sentence = !any ? 'Nobody has logged yet this week.' : full.length ? `Everyone logged on ${list(full)}.` : 'No day this week has everyone on it yet.'
  return {
    total: noTotal ? '' : F.full(sum, F.time ? {} : { places: sum >= 100 ? 0 : 1 }),
    since: `since ${words(w.start, DAY_MONTH)}`,
    rows: w.over ? [] : rows,
    weekdays: WEEKDAY_LETTERS,
    weekdayNames: WEEKDAY_NAMES,
    sentence,
    label: `Who logged on each day this week, ${peopleWords(rows.length)}`,
  }
}
