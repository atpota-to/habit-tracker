// The timeline engine — MULTITRACK §E (pure).
//
// Time runs across the screen: a WINDOW (a day, an ISO week, a year) is cut
// into COLUMNS, and every record a tracker holds becomes a MARK placed in that
// window as FRACTIONS of the lane. Nothing here knows a pixel: `x` is 0..1
// across the lane, `y` is 0..1 down it (0 = top). The renderer
// (`components/mt/timeline/*`) turns those into px and adds the per-kind
// inset the artboards draw.
//
// This module derives; it never stores and never writes. It composes the
// existing pure utils (`goals`, `metrics`, `analytics`, `scale`, `duration`,
// `format`, `feed`) and `constants/kinds`, and imports nothing from
// `src/services` or `src/state` (§K.1).
//
// LOCAL DAYS. Every bucket is a LOCAL civil day, matching
// `services/trackerService#todayLocalDate`, `analytics.localKey` and the
// per-day entry rkey. `dayKey()` below is that same ten-line helper,
// re-implemented here so this module stays service-free.

import { fromStored } from './scale.js'
import { formatNum } from './format.js'
import { habitPeriod, habitTarget, valuesByDate } from './metrics.js'
import { deriveGoalStatus } from './goals.js'
import { sessionsForDay, winLossRecord, deriveGameResult } from './analytics.js'
import { buildFeed } from './feed.js'
import { substrateOf, inputMethodOf, goalOf, hasActiveGoal } from '../constants/kinds.js'

/* ==========================================================================
   Local days
   ========================================================================== */

/** 'YYYY-MM-DD' of a LOCAL civil day (identical to trackerService#todayLocalDate). */
export function dayKey(d = new Date()) {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

/** 'YYYY-MM-DD' → a local Date at midnight. */
export function parseDayKey(key) {
  return new Date(`${key}T00:00:00`)
}

function startOfDay(d) {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}

function addDays(d, n) {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}

const DAY_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const MONTH_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

/** 'Wed 16' — the day name used in ruler labels, day heads and mark aria. */
export function dayName(d) {
  const x = d instanceof Date ? d : parseDayKey(String(d))
  return `${DAY_SHORT[x.getDay()]} ${x.getDate()}`
}

function timeOf(iso) {
  const t = Date.parse(iso)
  return Number.isFinite(t) ? new Date(t) : null
}

function hhmm(d) {
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

/** Seconds → 'H:MM' (0:42, 1:32) — the clock reading the artboards print. */
export function hoursMins(seconds) {
  const m = Math.max(0, Math.round((Number(seconds) || 0) / 60))
  return `${Math.floor(m / 60)}:${String(m % 60).padStart(2, '0')}`
}

/**
 * Seconds → the artboards' duration voice: '2 h 44', '8 h 05', '10 h' on a
 * whole hour, '30 min' under one. The scope word ('a week', 'a day') is
 * appended by the caller. Also the voice a goal's time target is written in
 * (mt/spec.js#goalLine); mt/spec.js#parseGoal reads it back, and the compact
 * '2h 15m' too.
 */
export function hoursSpaced(seconds) {
  const m = Math.max(0, Math.round((Number(seconds) || 0) / 60))
  const h = Math.floor(m / 60)
  if (!h) return `${m} min`
  if (!(m % 60)) return `${h} h`
  return `${h} h ${String(m % 60).padStart(2, '0')}`
}

/** The ISO week number of a date (Monday-start, the week the window names). */
export function isoWeek(d) {
  const x = startOfDay(d)
  x.setDate(x.getDate() + 4 - (x.getDay() || 7))
  const jan1 = new Date(x.getFullYear(), 0, 1)
  return Math.ceil(((x - jan1) / 86400000 + 1) / 7)
}

function mondayOf(d) {
  const x = startOfDay(d)
  const dow = (x.getDay() + 6) % 7 // 0 = Monday
  return addDays(x, -dow)
}

/* ==========================================================================
   §E.1 Zoom and window
   ========================================================================== */

export const ZOOMS = ['day', 'week', 'year']

/**
 * The window a zoom + anchor describes, cut into columns.
 *
 * @param {'day'|'week'|'year'} zoom
 * @param {Date} anchor  any moment inside the window
 * @param {Date} [now]   used only to flag today's / future columns
 * @returns {{ zoom, start: Date, end: Date, cols: Array }}
 *   col = { key, index, start, end, label, short, today, future, major }
 */
export function windowFor(zoom, anchor = new Date(), now = new Date()) {
  const a = anchor instanceof Date ? anchor : new Date(anchor || Date.now())
  const z = ZOOMS.includes(zoom) ? zoom : 'week'
  const cols = []

  if (z === 'day') {
    const start = startOfDay(a)
    const end = addDays(start, 1)
    const key = dayKey(start)
    for (let h = 0; h < 24; h++) {
      const cs = new Date(start)
      cs.setHours(h, 0, 0, 0)
      const ce = new Date(start)
      ce.setHours(h + 1, 0, 0, 0)
      cols.push({
        key: `${key}T${String(h).padStart(2, '0')}`,
        index: h,
        start: cs,
        end: ce,
        label: `${String(h).padStart(2, '0')}:00`,
        short: String(h).padStart(2, '0'),
        today: now >= cs && now < ce,
        future: cs > now,
        major: h % 3 === 0,
      })
    }
    return { zoom: z, start, end, cols }
  }

  if (z === 'year') {
    const start = new Date(a.getFullYear(), 0, 1)
    const end = new Date(a.getFullYear() + 1, 0, 1)
    for (let m = 0; m < 12; m++) {
      const cs = new Date(a.getFullYear(), m, 1)
      const ce = new Date(a.getFullYear(), m + 1, 1)
      cols.push({
        key: `${a.getFullYear()}-${String(m + 1).padStart(2, '0')}`,
        index: m,
        start: cs,
        end: ce,
        label: MONTH_SHORT[m],
        short: MONTH_SHORT[m],
        today: now >= cs && now < ce,
        future: cs > now,
        major: true,
      })
    }
    return { zoom: z, start, end, cols }
  }

  const start = mondayOf(a)
  const end = addDays(start, 7)
  const todayKey = dayKey(now)
  for (let i = 0; i < 7; i++) {
    const cs = addDays(start, i)
    const ce = addDays(start, i + 1)
    const key = dayKey(cs)
    const today = key === todayKey
    cols.push({
      key,
      index: i,
      start: cs,
      end: ce,
      // "Mon 14" for the first column and for today, else the weekday alone.
      label: i === 0 || today ? dayName(cs) : DAY_SHORT[cs.getDay()],
      // Every column dated, for a ruler wide enough to print it (the desktop
      // board: Desktop-Timeline.dc.html dates all seven).
      long: dayName(cs),
      short: DAY_SHORT[cs.getDay()],
      today,
      future: key > todayKey,
      major: true,
    })
  }
  return { zoom: z, start, end, cols }
}

/** A date's position in the window, 0..1 (clamped). */
export function xOf(date, window) {
  if (!window) return 0
  const t = date instanceof Date ? date.getTime() : Date.parse(date)
  if (!Number.isFinite(t)) return 0
  const s = window.start.getTime()
  const e = window.end.getTime()
  if (e <= s) return 0
  return Math.max(0, Math.min(1, (t - s) / (e - s)))
}

/** Now's position in the window, or null when now is outside it. */
export function nowX(window, now = new Date()) {
  if (!window) return null
  const t = now instanceof Date ? now.getTime() : Date.parse(now)
  if (!Number.isFinite(t)) return null
  if (t < window.start.getTime() || t > window.end.getTime()) return null
  return xOf(new Date(t), window)
}

/** 'WEEK 38' · 'SAT 19' · '2026' — the top bar's caps title for a window. */
export function labelForWindow(zoom, window) {
  if (!window) return ''
  if (zoom === 'day') return dayName(window.start).toUpperCase()
  if (zoom === 'year') return String(window.start.getFullYear())
  return `WEEK ${isoWeek(window.start)}`
}

/** Move the anchor by whole windows. */
export function shiftAnchor(zoom, anchor = new Date(), delta = 0) {
  const a = anchor instanceof Date ? new Date(anchor.getTime()) : new Date(anchor || Date.now())
  const n = Number(delta) || 0
  if (zoom === 'day') return addDays(a, n)
  if (zoom === 'year') return new Date(a.getFullYear() + n, a.getMonth(), a.getDate())
  return addDays(a, n * 7)
}

/* ==========================================================================
   Lane geometry — fractions of the lane height.

   The numbers come straight off the artboards, divided by the 90px phone
   lane, so a mini lane (62px) or the desktop lane (82px) keeps the same
   proportions. Fixed-size things (a 14px tick, a 5px dataset row, a 14px
   diamond) carry only their TOP here; their size is px in the renderer.
   ========================================================================== */

export const LANE = {
  barBase: 1 - 12 / 90, // bars sit 12px off the floor
  barMax: 52 / 90, // the tallest bar
  clipTop: 34 / 90,
  clipH: 22 / 90,
  tickTop: 38 / 90,
  flagTop: 30 / 90,
  flagH: 30 / 90,
  rowTop: 30 / 90, // dataset row stacks
  stepTop: 14 / 90, // a rating at its ceiling
  stepSpan: 56 / 90, // down to its floor
  squareTop: 40 / 90, // the toggle square
  gameTop: 34 / 90,
  regionTop: 40 / 90,
  regionH: 10 / 90,
  diamondTop: 38 / 90,
}

/* ==========================================================================
   Small readers over a tracker + its entries
   ========================================================================== */

const CAD_WORD = { daily: 'day', weekly: 'wk', monthly: 'mo', yearly: 'yr' }
const CAD_TOTAL = { daily: 'day', weekly: 'wk', monthly: 'mo', yearly: 'this yr' }

function scaleOf(tracker) {
  return tracker?.value?.scale || 0
}

function unitOf(tracker) {
  return tracker?.value?.unit || ''
}

function realOf(entry, scale) {
  const v = Number(entry?.value?.value)
  return Number.isFinite(v) ? fromStored(v, scale) : null
}

function fmtReal(n, scale = 0) {
  if (n == null || !Number.isFinite(n)) return ''
  if (scale > 0) return n.toFixed(Math.min(scale, 3))
  return formatNum(n)
}

// A target prints as short as it is true: "20", not "20.0" — the figure beside
// it keeps its decimals ("14.2 of 20 km").
function fmtTarget(n, scale = 0) {
  const s = fmtReal(n, scale)
  return s.includes('.') ? s.replace(/\.?0+$/, '') : s
}

/**
 * The per-day benchmark a lane scales against: a reach target spread over its
 * cadence, a streak's times-per-period, a limit's cap. REAL units (seconds for
 * time). null when the tracker has no goal.
 */
export function paceFor(tracker) {
  const g = goalOf(tracker)
  if (!g || g.type == null) return null
  const substrate = substrateOf(tracker)
  const tScale = substrate === 'number' ? scaleOf(tracker) : 0
  const per = { daily: 1, weekly: 7, monthly: 30, yearly: 365 }[g.cadence?.frequency || 'daily'] || 1
  if (g.type === 'reach' && g.targetValue != null) {
    const target = fromStored(Number(g.targetValue) || 0, tScale)
    return g.aggregation === 'sum' ? target / per : target
  }
  if (g.type === 'limit' && g.targetValue != null) return fromStored(Number(g.targetValue) || 0, tScale)
  if (g.type === 'range' && g.max != null) return fromStored(Number(g.max) || 0, tScale)
  if (g.type === 'streak') return habitTarget(tracker)
  return null
}

/** Entries whose local day falls inside the window (all zooms). */
function entriesInWindow(entries, window) {
  const from = dayKey(window.start)
  const to = dayKey(addDays(window.end, -1))
  return (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d >= from && d <= to
  })
}

function colIndexOfKey(window, key) {
  if (!key) return -1
  if (window.zoom === 'year') {
    const m = String(key).slice(0, 7)
    return window.cols.findIndex((c) => c.key === m)
  }
  return window.cols.findIndex((c) => c.key === key)
}

/**
 * The index of the column that holds a moment — by time, not by hour number,
 * so a clipped day window (a solo's 06–24 hour ruler) places marks correctly.
 * -1 when the moment falls outside the window.
 */
export function colIndexAt(window, date) {
  const t = date instanceof Date ? date.getTime() : Date.parse(date)
  if (!Number.isFinite(t)) return -1
  const cols = window?.cols || []
  for (let i = 0; i < cols.length; i++) {
    if (t >= cols[i].start.getTime() && t < cols[i].end.getTime()) return i
  }
  return -1
}

function colSpan(window, index) {
  const n = window.cols.length || 1
  return { x0: index / n, x1: (index + 1) / n, w: 1 / n }
}

/** Where inside its column a moment sits, as a fraction of the whole window. */
function xInColumn(window, index, iso) {
  const { x0, w } = colSpan(window, index)
  const d = timeOf(iso)
  if (!d) return x0 + w * 0.12
  const col = window.cols[index]
  const span = col.end.getTime() - col.start.getTime()
  const f = span > 0 ? (d.getTime() - col.start.getTime()) / span : 0
  return x0 + w * Math.max(0, Math.min(1, f))
}

function firstWords(text, max = 18) {
  const s = String(text || '').replace(/\s+/g, ' ').trim()
  if (!s) return ''
  return s.length > max ? `${s.slice(0, max - 1)}…` : s
}

function ratingWord(tracker, value) {
  const r = tracker?.value?.rating || {}
  const labels = Array.isArray(r.labels) ? r.labels : []
  const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
  const i = Math.round(Number(value)) - min
  return labels[i] || ''
}

function categoriesOf(tracker) {
  return Array.isArray(tracker?.value?.categories) ? tracker.value.categories : []
}

/* ==========================================================================
   §E.2 Marks
   ========================================================================== */

/**
 * Every mark a tracker draws in a window.
 *
 * @param {object} tracker
 * @param {Array}  entries  the tracker's entries ([{ rkey, value }])
 * @param {{zoom, window, now, runningTimer}} opts
 *   runningTimer = the store's singleton ({ trackerUri, startedAt, category })
 * @returns {Array} Mark[]  { id, kind, x0, x1, y0?, y1?, tint?, label?, stub?,
 *   live?, ghost?, backfill?, plan?, above?, entry?, milestone?, count?,
 *   index?, value?, date?, aria }
 */
export function marksFor(tracker, entries, { zoom = 'week', window, now = new Date(), runningTimer = null } = {}) {
  if (!tracker || !window) return []
  const w = window
  const substrate = substrateOf(tracker)
  const name = tracker.value?.name || 'Untitled'
  const running = runningTimer && runningTimer.trackerUri === tracker.uri ? runningTimer : null

  const ctx = { tracker, entries: entries || [], window: w, zoom, now, name, running }
  if (substrate === 'time') return timeMarks(ctx)
  if (substrate === 'list') return listMarks(ctx)
  if (substrate === 'dataset') return datasetMarks(ctx)
  if (substrate === 'game') return gameMarks(ctx)
  if (substrate === 'project') return projectMarks(ctx)
  return numberMarks(ctx)
}

function ariaOf(name, when, figure) {
  return [name, when, figure].filter(Boolean).join(', ')
}

function colWhen(window, col) {
  if (window.zoom === 'day') return col.label
  if (window.zoom === 'year') return col.label
  return dayName(col.start)
}

/* ---- number -------------------------------------------------------------- */

function numberMarks({ tracker, entries, window: w, zoom, now, name }) {
  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const input = inputMethodOf(tracker) || 'value'
  const pace = paceFor(tracker)
  const inWin = entriesInWindow(entries, w)
  const marks = []

  // One (column index → { value, entry }) bag per zoom.
  const bag = []
  if (zoom === 'year') {
    const byMonth = new Map()
    for (const e of inWin) {
      const i = colIndexOfKey(w, e.value.date)
      if (i < 0) continue
      const v = realOf(e, scale)
      if (v == null) continue
      const g = byMonth.get(i) || { sum: 0, days: 0, kept: 0, backfill: true }
      g.sum += v
      g.days += 1
      if (input === 'toggle' ? v > 0 : v >= (pace || 1)) g.kept += 1
      if (!e.value.backfill) g.backfill = false
      byMonth.set(i, g)
    }
    const goal = goalOf(tracker)
    const mean = goal?.aggregation === 'mean' || goal?.aggregation === 'latest'
    for (const [i, g] of byMonth) {
      // §E.2: a month of counters or toggles is a bar of DAYS KEPT; a month of
      // values is its sum (or its mean when the goal reads latest/mean).
      let value
      if (input === 'toggle' || input === 'counter') value = g.kept
      else value = mean ? g.sum / (g.days || 1) : g.sum
      bag.push({ index: i, value, backfill: g.backfill, entry: null, kept: g.kept, days: g.days })
    }
  } else if (zoom === 'day') {
    const key = w.cols[0]?.key?.slice(0, 10)
    for (const e of entries || []) {
      if (e.value?.date !== key) continue
      const at = timeOf(e.value?.createdAt) || w.start
      const i = colIndexAt(w, at)
      if (i < 0) continue
      const v = realOf(e, scale)
      if (v == null) continue
      bag.push({ index: i, value: v, backfill: !!e.value.backfill, entry: e })
    }
  } else {
    for (const e of inWin) {
      const i = colIndexOfKey(w, e.value.date)
      if (i < 0) continue
      const v = realOf(e, scale)
      if (v == null) continue
      bag.push({ index: i, value: v, backfill: !!e.value.backfill, entry: e })
    }
  }

  const maxIn = bag.reduce((m, b) => Math.max(m, b.value || 0), 0)
  const denom = Math.max(pace ? pace * 2 : 0, maxIn, 1e-9)
  const yearly = zoom === 'year'

  for (const b of bag) {
    const col = w.cols[b.index]
    if (!col) continue
    const { x0, x1 } = colSpan(w, b.index)
    const when = colWhen(w, col)
    const id = `${tracker.uri}:${col.key}`
    const figure = `${fmtReal(b.value, yearly && input !== 'value' ? 0 : scale)}${unit ? ` ${unit}` : ''}`

    if (!yearly && input === 'toggle') {
      marks.push({
        id,
        kind: b.value > 0 ? 'yes' : 'no',
        x0,
        x1,
        y0: LANE.squareTop,
        backfill: b.backfill,
        entry: b.entry,
        value: b.value,
        date: col.key,
        aria: ariaOf(name, when, b.value > 0 ? 'kept' : 'missed'),
      })
      continue
    }

    if (!yearly && input === 'rating') {
      const r = tracker.value?.rating || {}
      const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
      const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
      const norm = max > min ? (b.value - min) / (max - min) : 0
      const word = ratingWord(tracker, b.value)
      marks.push({
        id,
        kind: 'step',
        x0,
        x1,
        y0: LANE.stepTop + (1 - Math.max(0, Math.min(1, norm))) * LANE.stepSpan,
        label: word || String(b.value),
        backfill: b.backfill,
        entry: b.entry,
        value: b.value,
        date: col.key,
        aria: ariaOf(name, when, word ? `${word}, ${b.value}` : String(b.value)),
      })
      continue
    }

    if (!yearly && input === 'counter') {
      const goalTicks = Math.max(0, Math.round(pace || 0))
      const drawn = Math.max(Math.round(b.value), goalTicks)
      if (drawn > 0 && drawn <= 12) {
        for (let k = 0; k < drawn; k++) {
          marks.push({
            id: `${id}:${k}`,
            kind: 'tick',
            x0,
            x1,
            y0: LANE.tickTop,
            index: k,
            ghost: k >= Math.round(b.value),
            backfill: b.backfill,
            entry: b.entry,
            value: b.value,
            date: col.key,
            aria: ariaOf(name, when, figure),
          })
        }
        continue
      }
      // Too many to count by eye — the counter falls back to a bar.
    }

    const frac = Math.max(0, Math.min(1, denom ? b.value / denom : 0))
    marks.push({
      id,
      kind: 'bar',
      x0,
      x1,
      y0: LANE.barBase - frac * LANE.barMax,
      y1: LANE.barBase,
      label: fmtReal(b.value, yearly && input !== 'value' ? 0 : scale),
      backfill: b.backfill,
      entry: b.entry,
      value: b.value,
      date: col.key,
      aria: ariaOf(name, when, figure),
    })
  }

  return marks
}

/* ---- time ---------------------------------------------------------------- */

function timeMarks({ tracker, entries, window: w, zoom, now, name, running }) {
  const cats = categoriesOf(tracker)
  const marks = []
  const tintOf = (c) => {
    const i = cats.indexOf(c)
    return i >= 0 ? i : undefined
  }

  if (zoom === 'day') {
    const key = w.cols[0]?.key?.slice(0, 10)
    const sessions = sessionsForDay(entries, key)
    for (const s of sessions) {
      const start = timeOf(s.startedAt)
      const end = timeOf(s.endedAt)
      if (!start) continue
      const x0 = xOf(start, w)
      const x1 = Math.max(x0 + 0.002, xOf(end || new Date(start.getTime() + s.seconds * 1000), w))
      marks.push({
        id: `${tracker.uri}:${s.rkey}`,
        kind: 'clip',
        x0,
        x1,
        y0: LANE.clipTop,
        y1: LANE.clipTop + LANE.clipH,
        tint: tintOf(s.category),
        entry: s.entry,
        value: s.seconds,
        date: key,
        aria: ariaOf(name, hhmm(start), `${hoursMins(s.seconds)}${s.category ? `, ${s.category}` : ''}`),
      })
    }
    if (running && dayKey(timeOf(running.startedAt) || now) === key) {
      const start = timeOf(running.startedAt)
      const x0 = xOf(start, w)
      const x1 = Math.max(x0 + 0.002, nowX(w, now) ?? x0)
      const secs = Math.max(0, Math.round((now - start) / 1000))
      marks.push({
        id: `${tracker.uri}:live`,
        kind: 'clip',
        x0,
        x1,
        y0: LANE.clipTop,
        y1: LANE.clipTop + LANE.clipH,
        tint: tintOf(running.category),
        live: true,
        value: secs,
        date: key,
        aria: ariaOf(name, hhmm(start), `recording, ${hoursMins(secs)}`),
      })
    }
    return marks
  }

  // week / year: one clip per column, width ∝ minutes (90 min fills a day column).
  const totals = new Map()
  for (const e of entriesInWindow(entries, w)) {
    const i = colIndexOfKey(w, e.value.date)
    if (i < 0) continue
    const t = totals.get(i) || { secs: 0, cats: new Map(), live: false, backfill: true }
    const secs = Number(e.value.value) || 0
    t.secs += secs
    const c = e.value.choice || null
    t.cats.set(c, (t.cats.get(c) || 0) + secs)
    if (!e.value.backfill) t.backfill = false
    totals.set(i, t)
  }
  if (running) {
    const start = timeOf(running.startedAt)
    const i = start ? colIndexOfKey(w, dayKey(start)) : -1
    if (i >= 0) {
      const t = totals.get(i) || { secs: 0, cats: new Map(), live: false, backfill: false }
      const secs = Math.max(0, Math.round((now - start) / 1000))
      t.secs += secs
      t.cats.set(running.category || null, (t.cats.get(running.category || null) || 0) + secs)
      t.live = true
      t.backfill = false
      totals.set(i, t)
    }
  }

  // 90 minutes fills a day column; a month column takes a month of them.
  const full = zoom === 'year' ? 90 * 60 * 30 : 90 * 60
  const nowFrac = nowX(w, now)
  for (const [i, t] of totals) {
    const col = w.cols[i]
    if (!col) continue
    const { x0, w: cw } = colSpan(w, i)
    const frac = Math.max(0.08, Math.min(1, t.secs / full))
    // A running clip ends AT the playhead (§0 rule 1) — otherwise a saturated
    // day fills its column to the edge and pushes the record dot off screen.
    const end =
      t.live && nowFrac != null
        ? Math.max(x0 + 0.002, Math.min(x0 + cw * frac, nowFrac))
        : x0 + cw * frac
    let dom = null
    let best = -1
    for (const [c, s] of t.cats) {
      if (s > best) {
        best = s
        dom = c
      }
    }
    marks.push({
      id: `${tracker.uri}:${col.key}`,
      kind: 'clip',
      x0,
      x1: end,
      y0: LANE.clipTop,
      y1: LANE.clipTop + LANE.clipH,
      tint: tintOf(dom),
      live: t.live,
      backfill: t.backfill,
      value: t.secs,
      date: col.key,
      aria: ariaOf(name, colWhen(w, col), `${hoursMins(t.secs)}${t.live ? ', recording' : ''}`),
    })
  }
  return marks
}

/* ---- list ---------------------------------------------------------------- */

function listMarks({ tracker, entries, window: w, zoom, name }) {
  const marks = []
  const dayOnly = zoom === 'day' ? w.cols[0]?.key?.slice(0, 10) : null

  if (zoom === 'year') {
    const counts = new Map()
    for (const e of entriesInWindow(entries, w)) {
      const i = colIndexOfKey(w, e.value.date)
      if (i < 0) continue
      counts.set(i, (counts.get(i) || 0) + 1)
    }
    const max = Math.max(1, ...counts.values())
    for (const [i, n] of counts) {
      const col = w.cols[i]
      const { x0, x1 } = colSpan(w, i)
      marks.push({
        id: `${tracker.uri}:${col.key}`,
        kind: 'bar',
        x0,
        x1,
        y0: LANE.barBase - (n / max) * LANE.barMax,
        y1: LANE.barBase,
        label: String(n),
        count: n,
        date: col.key,
        aria: ariaOf(name, col.label, `${n} entries`),
      })
    }
    return marks
  }

  const list = (dayOnly ? (entries || []).filter((e) => e.value?.date === dayOnly) : entriesInWindow(entries, w)).slice()
  list.sort((a, b) => String(a.value?.createdAt || '').localeCompare(String(b.value?.createdAt || '')))
  const place = stubPlacer()
  for (const e of list) {
    const idx = zoom === 'day' ? colIndexAt(w, timeOf(e.value?.createdAt) || w.start) : colIndexOfKey(w, e.value?.date)
    if (idx < 0) continue
    const col = w.cols[idx]
    if (!col) continue
    const x0 = xInColumn(w, idx, e.value?.createdAt)
    const text = firstWords(e.value?.title || e.value?.note || e.value?.choice || '')
    const { keep, end } = place(x0, !!text)
    marks.push({
      id: `${tracker.uri}:${e.rkey}`,
      kind: 'flag',
      x0,
      x1: x0,
      y0: LANE.flagTop,
      y1: LANE.flagTop + LANE.flagH,
      stub: keep ? text : '',
      stubEnd: end,
      backfill: !!e.value?.backfill,
      entry: e,
      date: e.value?.date,
      aria: ariaOf(name, colWhen(w, col), text || 'a note'),
    })
  }
  return marks
}

/**
 * §E.2 — where a mark's STUB may be drawn, and whether it may be drawn at all.
 *
 * A stub is words beside a mark, and words have width: the renderer caps one
 * at 68px and offsets it 11px from the stem (20-timeline.css), so its box is
 * roughly 79px of a phone lane's ~294px — `STUB_SPAN` of the lane. Two stubs
 * whose boxes intersect overprint ("Mulched the…" over "Staked tom…"), and a
 * stub whose box runs past the lane's right edge is cut mid-word by the
 * lane's own clip ("Staked tom").
 *
 * So each stub is placed in turn: to the RIGHT of its stem when that is clear
 * of the last placed box AND inside the lane; failing that, reversed to the
 * LEFT of its stem (`end`, which the renderer right-aligns) when THAT is
 * clear; failing both, it stands down and only the mark is drawn. The mark
 * itself never moves — the words do, or they go.
 *
 * Returns a stateful placer: call it with each mark's x0 in reading order.
 */
const STUB_SPAN = 0.27

function stubPlacer() {
  let prevEnd = -1
  return (x0, wanted = true) => {
    if (!wanted) return { keep: false, end: false }
    if (x0 >= prevEnd && x0 + STUB_SPAN <= 1) {
      prevEnd = x0 + STUB_SPAN
      return { keep: true, end: false }
    }
    const left = x0 - STUB_SPAN
    if (left >= prevEnd && left >= 0) {
      prevEnd = x0
      return { keep: true, end: true }
    }
    return { keep: false, end: false }
  }
}

/* ---- dataset ------------------------------------------------------------- */

/** A dataset row's first text-ish field — what names the row in one word. */
function rowText(e) {
  const f = (e?.value?.fields || []).find((x) => x.text || x.choice)
  return f?.text || f?.choice || ''
}

function datasetMarks({ tracker, entries, window: w, zoom, name }) {
  const marks = []
  if (zoom === 'year') {
    const counts = new Map()
    for (const e of entriesInWindow(entries, w)) {
      const i = colIndexOfKey(w, e.value.date)
      if (i < 0) continue
      counts.set(i, (counts.get(i) || 0) + 1)
    }
    const max = Math.max(1, ...counts.values())
    for (const [i, n] of counts) {
      const col = w.cols[i]
      const { x0, x1 } = colSpan(w, i)
      marks.push({
        id: `${tracker.uri}:${col.key}`,
        kind: 'bar',
        x0,
        x1,
        y0: LANE.barBase - (n / max) * LANE.barMax,
        y1: LANE.barBase,
        label: String(n),
        count: n,
        date: col.key,
        aria: ariaOf(name, col.label, `${n} rows`),
      })
    }
    return marks
  }

  const byCol = new Map()
  const src = zoom === 'day' ? (entries || []).filter((e) => e.value?.date === w.cols[0]?.key?.slice(0, 10)) : entriesInWindow(entries, w)
  for (const e of src) {
    const idx = zoom === 'day' ? colIndexAt(w, timeOf(e.value?.createdAt) || w.start) : colIndexOfKey(w, e.value.date)
    if (idx < 0) continue
    const arr = byCol.get(idx) || []
    arr.push(e)
    byCol.set(idx, arr)
  }
  // §E.2 — a stack's first row carries the first row's first text field beside
  // it (Solo-Dataset.dc.html draws "Squat 3x5 80" next to every stack).
  // Without it a dataset lane is anonymous bars and a week reads as less than
  // it is. Placed by the same rule a list flag's stub is: it stands down
  // rather than overprint the stack before it or run past the lane's edge, so
  // a week of adjacent sessions stays legible.
  const place = stubPlacer()
  for (const [idx, arr] of [...byCol].sort((a, b) => a[0] - b[0])) {
    const col = w.cols[idx]
    if (!col) continue
    const { x0, x1 } = colSpan(w, idx)
    const shown = arr.slice(0, 4)
    const lead = firstWords(rowText(arr[0]), 18)
    const { keep, end } = place(x0, !!lead)
    shown.forEach((e, r) => {
      marks.push({
        id: `${tracker.uri}:${e.rkey}`,
        kind: 'row',
        x0,
        x1,
        y0: LANE.rowTop,
        index: r,
        ...(r === 0 && keep ? { stub: lead, stubBeside: true, stubEnd: end } : {}),
        backfill: !!e.value?.backfill,
        entry: e,
        date: e.value?.date,
        aria: ariaOf(name, colWhen(w, col), `row ${r + 1} of ${arr.length}`),
      })
    })
    if (arr.length > 4) {
      marks.push({
        id: `${tracker.uri}:${col.key}:more`,
        kind: 'row',
        x0,
        x1,
        y0: LANE.rowTop,
        index: 4,
        stub: `+${arr.length - 4}`,
        count: arr.length - 4,
        date: col.key,
        aria: ariaOf(name, colWhen(w, col), `${arr.length} rows`),
      })
    }
  }
  return marks
}

/* ---- game ---------------------------------------------------------------- */

function gameMarks({ tracker, entries, window: w, zoom, name }) {
  const marks = []
  const scoring = tracker.value?.scoring || null
  const scale = scaleOf(tracker)
  const src = zoom === 'day' ? (entries || []).filter((e) => e.value?.date === w.cols[0]?.key?.slice(0, 10)) : entriesInWindow(entries, w)

  if (zoom === 'year') {
    const counts = new Map()
    for (const e of src) {
      const i = colIndexOfKey(w, e.value.date)
      if (i < 0) continue
      counts.set(i, (counts.get(i) || 0) + 1)
    }
    const max = Math.max(1, ...counts.values())
    for (const [i, n] of counts) {
      const col = w.cols[i]
      const { x0, x1 } = colSpan(w, i)
      marks.push({
        id: `${tracker.uri}:${col.key}`,
        kind: 'bar',
        x0,
        x1,
        y0: LANE.barBase - (n / max) * LANE.barMax,
        y1: LANE.barBase,
        label: String(n),
        count: n,
        date: col.key,
        aria: ariaOf(name, col.label, `${n} played`),
      })
    }
    return marks
  }

  for (const e of src) {
    const idx = zoom === 'day' ? colIndexAt(w, timeOf(e.value?.startedAt || e.value?.createdAt) || w.start) : colIndexOfKey(w, e.value.date)
    if (idx < 0) continue
    const col = w.cols[idx]
    if (!col) continue
    const { x0, x1 } = colSpan(w, idx)
    const rounds = (e.value?.rounds || []).length
    const result = e.value?.result || (scoring ? deriveGameResult(e.value, scoring, { scale }) : null)
    const letter = result === 'win' ? 'W' : result === 'loss' ? 'L' : result === 'draw' ? 'D' : ''
    marks.push({
      id: `${tracker.uri}:${e.rkey}`,
      kind: 'game',
      x0,
      x1,
      y0: LANE.gameTop,
      count: rounds,
      stub: letter,
      entry: e,
      date: e.value?.date,
      aria: ariaOf(name, colWhen(w, col), `${rounds} rounds${letter ? `, ${result}` : ''}`),
    })
  }
  return marks
}

/* ---- project ------------------------------------------------------------- */

function projectMarks({ tracker, window: w, now, name }) {
  const v = tracker.value || {}
  const ms = [...(v.milestones || [])].sort((a, b) => (a.order ?? 0) - (b.order ?? 0))
  const dates = ms.map((m) => m.doneAt || m.dueDate).filter(Boolean).sort()
  const startISO = v.startDate || dates[0] || null
  const endISO = v.targetDate || dates[dates.length - 1] || addDays(now, 30).toISOString()
  const start = timeOf(startISO) || w.start
  const end = timeOf(endISO) || addDays(now, 30)
  const marks = []
  const x0 = xOf(start, w)
  const x1 = xOf(end, w)
  const nx = nowX(w, now)
  if (x1 > 0 && x0 < 1) {
    marks.push({
      id: `${tracker.uri}:region-plan`,
      kind: 'region-plan',
      x0,
      x1,
      y0: LANE.regionTop,
      y1: LANE.regionTop + LANE.regionH,
      plan: true,
      aria: ariaOf(name, 'plan', `${dayName(start)} to ${dayName(end)}`),
    })
    marks.push({
      id: `${tracker.uri}:region`,
      kind: 'region',
      x0,
      x1: Math.min(x1, nx == null ? (now > end ? x1 : x0) : nx),
      y0: LANE.regionTop,
      y1: LANE.regionTop + LANE.regionH,
      aria: ariaOf(name, 'elapsed', `since ${dayName(start)}`),
    })
  }
  // Names alternate above and below the region, so a name only ever collides
  // with the previous one on ITS OWN side. When even that is too close (two
  // steps inside one column) the later name stands down and the step reads as
  // a diamond alone — the same rule the list's stubs follow.
  const MIN_GAP = 0.16
  const lastOn = [-Infinity, -Infinity]
  ms.forEach((m, i) => {
    const at = m.doneAt || m.dueDate
    if (!at) return
    const d = timeOf(at)
    if (!d || d < w.start || d > w.end) return
    const done = !!m.done && !m.trackerUri
    const x = xOf(d, w)
    const side = i % 2 === 0 ? 0 : 1
    const named = x - lastOn[side] > MIN_GAP
    if (named) lastOn[side] = x
    marks.push({
      id: `${tracker.uri}:ms:${m.id || i}`,
      kind: done ? 'diamond' : 'diamond-plan',
      x0: xOf(d, w),
      x1: xOf(d, w),
      y0: LANE.diamondTop,
      label: named ? m.title || `Step ${i + 1}` : '',
      // Centred words on the last diamonds run off the lane's right edge, so
      // near the edge the name ends at the diamond instead of straddling it.
      labelEnd: x > 0.86,
      above: i % 2 === 0,
      plan: !done,
      milestone: m,
      date: dayKey(d),
      aria: ariaOf(name, dayName(d), `${m.title || `step ${i + 1}`}${done ? ', done' : ', planned'}`),
    })
  })
  return marks
}

/* ==========================================================================
   §F readings and totals
   ========================================================================== */

function periodBounds(period, date, now) {
  const d = date instanceof Date ? date : parseDayKey(String(date || dayKey(now)))
  if (period === 'weekly') {
    const s = mondayOf(d)
    return [dayKey(s), dayKey(addDays(s, 6))]
  }
  if (period === 'monthly') {
    const s = new Date(d.getFullYear(), d.getMonth(), 1)
    const e = new Date(d.getFullYear(), d.getMonth() + 1, 0)
    return [dayKey(s), dayKey(e)]
  }
  if (period === 'yearly') {
    return [`${d.getFullYear()}-01-01`, `${d.getFullYear()}-12-31`]
  }
  const k = dayKey(d)
  return [k, k]
}

function between(entries, from, to) {
  return (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d >= from && d <= to
  })
}

/**
 * The Log's TOTAL column for one line: the track's running figure in the
 * period its goal counts by ('8 / 8 day', '14.2 / 20 wk', '13 sess mo').
 *
 * @returns {{ text: string, cadence: string }}
 */
export function runningTotal(tracker, entries, date, now = new Date()) {
  const substrate = substrateOf(tracker)
  const period = habitPeriod(tracker)
  const cadence = CAD_WORD[period] || 'day'
  const word = CAD_TOTAL[period] || 'day'
  const [from, to] = periodBounds(period, date, now)
  const within = between(entries, from, to)
  const g = goalOf(tracker)
  const scale = scaleOf(tracker)

  if (substrate === 'time') {
    const secs = within.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    return { text: `${hoursMins(secs)} ${word}`, cadence }
  }
  if (substrate === 'list') {
    return { text: `${within.length} ${word}`, cadence }
  }
  if (substrate === 'dataset') {
    return { text: `${within.length} sess ${word}`, cadence }
  }
  if (substrate === 'game') {
    return { text: `${within.length} played ${word}`, cadence }
  }
  if (substrate === 'project') {
    const ms = tracker.value?.milestones || []
    const done = ms.filter((m) => m.done && !m.trackerUri).length
    return { text: `${done} of ${ms.length} steps`, cadence }
  }

  const input = inputMethodOf(tracker) || 'value'
  if (input === 'rating') return { text: '—', cadence }
  const agg = g?.aggregation
  const values = within.map((e) => realOf(e, scale)).filter((v) => v != null)
  let cur
  if (input === 'toggle') cur = values.filter((v) => v > 0).length
  else if (agg === 'latest') cur = values.length ? values[values.length - 1] : 0
  else if (agg === 'mean') cur = values.length ? values.reduce((a, b) => a + b, 0) / values.length : 0
  else cur = values.reduce((a, b) => a + b, 0)

  const target = g?.type === 'reach' && g.targetValue != null ? fromStored(Number(g.targetValue) || 0, scale) : null
  if (input === 'toggle') {
    const days = between(entries, from, to).length
    return { text: `${cur} of ${days || cur} ${word}`, cadence }
  }
  if (target != null) return { text: `${fmtReal(cur, scale)} / ${fmtTarget(target, scale)} ${word}`, cadence }
  const unit = unitOf(tracker)
  return { text: `${fmtReal(cur, scale)}${unit ? ` ${unit}` : ''} ${word}`, cadence }
}

/**
 * The `.mt-track-read` line under a track's name — a figure with a unit and a
 * scope, per substrate and input method (§E.2, §I).
 * '14.2 of 20 km' · '3 of 8 today' · '2 h 44 wk' · '3 notes wk' ·
 * '3 sessions wk' · '2 played · 1 won' · '5 of 9 steps'. Connected number
 * tracks append '· auto'.
 */
export function formatReading(tracker, entries, now = new Date()) {
  const substrate = substrateOf(tracker)
  const auto = substrate === 'number' && tracker?.value?.connection?.collection ? ' · auto' : ''
  const week = windowFor('week', now, now)
  const [wFrom, wTo] = [dayKey(week.start), dayKey(addDays(week.end, -1))]
  const thisWeek = between(entries, wFrom, wTo)
  const today = dayKey(now)

  if (substrate === 'time') {
    const secs = thisWeek.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    return `${hoursSpaced(secs)} wk${auto}`
  }
  if (substrate === 'list') {
    const n = thisWeek.length
    return `${n} note${n === 1 ? '' : 's'} wk${auto}`
  }
  if (substrate === 'dataset') {
    const days = new Set(thisWeek.map((e) => e.value?.date)).size
    return `${days} session${days === 1 ? '' : 's'} wk${auto}`
  }
  if (substrate === 'game') {
    const wins = winLossRecord(thisWeek).find((r) => r.label === 'win')?.count || 0
    const played = thisWeek.length
    return `${played} played · ${wins} won${auto}`
  }
  if (substrate === 'project') {
    const ms = tracker.value?.milestones || []
    const done = ms.filter((m) => m.done && !m.trackerUri).length
    return `${done} of ${ms.length} steps`
  }

  const scale = scaleOf(tracker)
  const unit = unitOf(tracker)
  const input = inputMethodOf(tracker) || 'value'
  const g = goalOf(tracker)
  const byDate = valuesByDate(entries || [])
  const todayReal = byDate[today] == null ? null : fromStored(Number(byDate[today]) || 0, scale)

  if (input === 'counter') {
    const target = paceFor(tracker)
    const n = todayReal == null ? 0 : todayReal
    return target ? `${fmtReal(n, scale)} of ${fmtTarget(target, scale)} today${auto}` : `${fmtReal(n, scale)} today${auto}`
  }
  if (input === 'toggle') {
    const period = habitPeriod(tracker)
    const [from, to] = periodBounds(period, now, now)
    const within = between(entries, from, to)
    const kept = within.filter((e) => (Number(e.value?.value) || 0) > 0).length
    return `kept ${kept} of ${within.length || kept}${auto}`
  }
  if (input === 'rating') {
    if (todayReal != null) {
      const word = ratingWord(tracker, todayReal)
      return `${word ? `${word} · ` : ''}${fmtReal(todayReal, scale)}${auto}`
    }
    const r = tracker.value?.rating || {}
    const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
    const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
    return `${min} to ${max}${(r.labels || []).length ? ', words' : ''}${auto}`
  }

  // value
  if (g?.type === 'reach' && g.targetValue != null) {
    const status = deriveGoalStatus(tracker, entries || [], { now })
    const cur = status?.current
    const target = fromStored(Number(g.targetValue) || 0, scale)
    return `${fmtReal(cur ?? 0, scale)} of ${fmtTarget(target, scale)}${unit ? ` ${unit}` : ''}${auto}`
  }
  if (todayReal != null) return `${fmtReal(todayReal, scale)}${unit ? ` ${unit}` : ''} today${auto}`
  const sum = thisWeek.reduce((n, e) => n + (realOf(e, scale) || 0), 0)
  return `${fmtReal(sum, scale)}${unit ? ` ${unit}` : ''} wk${auto}`
}

/* ==========================================================================
   Kept — how many goal-carrying tracks are met on a day
   ========================================================================== */

/** Whether a track's goal is met ON a given local day (pure, per-day). */
export function keptOnDate(tracker, entries, date, now = new Date()) {
  if (!hasActiveGoal(tracker)) return null
  const substrate = substrateOf(tracker)
  const key = typeof date === 'string' ? date : dayKey(date)
  const g = goalOf(tracker)
  const pace = paceFor(tracker)
  const onDay = between(entries, key, key)

  if (substrate === 'project') {
    const ms = tracker.value?.milestones || []
    return ms.length > 0 && ms.every((m) => m.done)
  }
  if (substrate === 'time') {
    const secs = onDay.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
    if (g.type === 'limit') return secs <= (pace ?? Infinity)
    return pace ? secs >= pace : secs > 0
  }
  if (substrate === 'list' || substrate === 'dataset' || substrate === 'game') {
    const n = onDay.length
    if (g.type === 'limit') return n <= (pace ?? Infinity)
    return pace ? n >= pace : n > 0
  }
  const scale = scaleOf(tracker)
  const v = onDay.length ? realOf(onDay[onDay.length - 1], scale) : null
  if (g.type === 'limit') return (v ?? 0) <= (pace ?? Infinity)
  if (v == null) return false
  if (g.type === 'range') {
    const min = g.min != null ? fromStored(Number(g.min) || 0, scale) : -Infinity
    const max = g.max != null ? fromStored(Number(g.max) || 0, scale) : Infinity
    return v >= min && v <= max
  }
  if (inputMethodOf(tracker) === 'toggle') return v > 0
  return pace ? v >= pace : v > 0
}

/** { kept, total } over the goal-carrying trackers on one day. */
export function keptOn(trackers, entriesByTracker, date, now = new Date()) {
  let kept = 0
  let total = 0
  for (const t of trackers || []) {
    if (t.value?.archivedAt) continue
    if (!hasActiveGoal(t)) continue
    total += 1
    if (keptOnDate(t, entriesByTracker?.[t.uri] || [], date, now)) kept += 1
  }
  return { kept, total }
}

/**
 * '4 of 6 kept' (a past day, which is finished) / '2 of 6 kept so far' (today,
 * which is still running) — the top bar's dim sentence and a Log day head's
 * right-hand caps. The verb stays in both: a count of kept tracks is not a
 * scolding, and "so far" is what makes today provisional (§I).
 */
export function keptSummary(trackers, entriesByTracker, date = new Date(), now = new Date()) {
  const key = typeof date === 'string' ? date : dayKey(date)
  const { kept, total } = keptOn(trackers, entriesByTracker, key, now)
  if (!total) return ''
  return key === dayKey(now) ? `${kept} of ${total} kept so far` : `${kept} of ${total} kept`
}

/* ==========================================================================
   §F The Log
   ========================================================================== */

function entryText(tracker, item) {
  const substrate = item.substrate || substrateOf(tracker)
  if (item.type === 'milestone') return item.title || 'step done'
  if (substrate === 'time') return hoursMins(Number(item.value) || 0)
  if (substrate === 'list') return firstWords(item.title || item.note || item.choice || 'a note', 28)
  if (substrate === 'dataset') {
    // A dataset entry IS one row: name it by its first word-ish field, so the
    // line reads "Deadlift" rather than a count of its own columns.
    const f = (item.entry?.value?.fields || []).find((x) => x.text || x.choice)
    return firstWords(f?.text || f?.choice || '1 row', 24)
  }
  if (substrate === 'game') {
    const r = item.entry?.value?.result
    return r ? r : 'a match'
  }
  const scale = item.scale || 0
  const input = inputMethodOf(tracker) || 'value'
  const real = fromStored(Number(item.value) || 0, scale)
  if (input === 'toggle') return real > 0 ? 'kept' : 'missed'
  if (input === 'rating') {
    const word = ratingWord(tracker, real)
    return `${word ? `${word} · ` : ''}${fmtReal(real, scale)}`
  }
  return `${fmtReal(real, scale)}${item.unit ? ` ${item.unit}` : ''}`
}

/**
 * The personal Log: days ascending, TODAY LAST, lines ascending inside a day.
 *
 * Items come from `feed.buildFeed` (entries + hand-completed project
 * milestones, backfill excluded) PLUS the backfilled entries it drops, which
 * read "imported" in the TOTAL column (§F).
 *
 * @returns {Array} LogDay[]:
 *   { key, label, sub, kept, today, lines: Line[] }
 *   Line = { id, time, track, trackerUri, label, entry, total, live, backfill,
 *            type, rkey, date, substrate, item }
 */
export function logLines(trackers, entriesByTracker, { from = null, to = null, now = new Date(), runningTimer = null } = {}) {
  const byUri = Object.fromEntries((trackers || []).map((t) => [t.uri, t]))
  const groups = buildFeed(trackers || [], entriesByTracker || {})
  const days = new Map()

  const ensure = (dateKeyStr) => {
    if (!days.has(dateKeyStr)) days.set(dateKeyStr, [])
    return days.get(dateKeyStr)
  }

  for (const g of groups) {
    if (from && g.date < from) continue
    if (to && g.date > to) continue
    for (const it of g.items) ensure(g.date).push({ item: it, backfill: false })
  }

  // The backfilled entries buildFeed deliberately excludes.
  for (const [uri, list] of Object.entries(entriesByTracker || {})) {
    const t = byUri[uri]
    if (!t) continue
    for (const e of list || []) {
      const ev = e.value || {}
      if (!ev.backfill || !ev.date) continue
      if (from && ev.date < from) continue
      if (to && ev.date > to) continue
      ensure(ev.date).push({
        backfill: true,
        item: {
          id: `${uri}-${e.rkey || ev.date}`,
          type: 'entry',
          uri,
          rkey: e.rkey,
          substrate: substrateOf(t),
          name: t.value?.name || 'Untitled',
          date: ev.date,
          createdAt: ev.createdAt || `${ev.date}T12:00:00`,
          value: ev.value,
          note: ev.note || '',
          title: ev.title || '',
          choice: ev.choice || '',
          scale: t.value?.scale || 0,
          unit: t.value?.unit || '',
          entry: e,
        },
      })
    }
  }

  const todayKey = dayKey(now)
  // A clock running on a day with nothing else logged yet is still today's
  // first line: the day exists for the live line to sit in, so a session
  // started at breakfast on a fresh Monday is in the Log before anything
  // else is.
  if (
    runningTimer?.trackerUri &&
    byUri[runningTimer.trackerUri] &&
    (!from || todayKey >= from) &&
    (!to || todayKey <= to)
  ) {
    ensure(todayKey)
  }
  const out = []
  for (const [key, rows] of [...days.entries()].sort((a, b) => a[0].localeCompare(b[0]))) {
    rows.sort((a, b) => String(a.item.createdAt || '').localeCompare(String(b.item.createdAt || '')))
    const isToday = key === todayKey
    const lines = rows.map(({ item, backfill }) => {
      const t = byUri[item.uri]
      // buildFeed flattens an entry; the line wants the record itself too (a
      // dataset row's fields, a game's result), so look it back up by rkey.
      if (!item.entry && item.rkey) {
        item = { ...item, entry: (entriesByTracker?.[item.uri] || []).find((e) => e.rkey === item.rkey) }
      }
      const at = timeOf(item.createdAt)
      const total = backfill
        ? { text: 'imported' }
        : t
          ? runningTotal(t, entriesByTracker?.[item.uri] || [], key, now)
          : { text: '' }
      const cat = item.substrate === 'time' ? item.choice || item.entry?.value?.choice : ''
      return {
        id: item.id,
        time: at ? hhmm(at) : '',
        trackerUri: item.uri,
        track: `${item.name}${cat ? ` · ${cat}` : ''}`,
        label: t ? t.value?.color || null : null,
        entry: t ? entryText(t, item) : '',
        total: total.text,
        live: false,
        backfill,
        type: item.type,
        rkey: item.rkey,
        date: key,
        substrate: item.substrate,
        item,
      }
    })

    // The clip touching the playhead is a line of its own, at the bottom.
    if (isToday && runningTimer?.trackerUri && byUri[runningTimer.trackerUri]) {
      const t = byUri[runningTimer.trackerUri]
      const start = timeOf(runningTimer.startedAt)
      const secs = start ? Math.max(0, Math.round((now - start) / 1000)) : 0
      const done = (entriesByTracker?.[t.uri] || []).filter((e) => e.value?.date === key)
      const dayTotal = done.reduce((n, e) => n + (Number(e.value?.value) || 0), 0) + secs
      lines.push({
        id: `${t.uri}:live`,
        time: start ? hhmm(start) : '',
        trackerUri: t.uri,
        track: `${t.value?.name || 'Untitled'}${runningTimer.category ? ` · ${runningTimer.category}` : ''}`,
        label: t.value?.color || null,
        entry: hoursMins(secs),
        total: `${hoursMins(dayTotal)} today`,
        live: true,
        backfill: false,
        type: 'live',
        rkey: null,
        date: key,
        substrate: 'time',
        item: null,
      })
    }

    out.push({
      key,
      label: dayName(parseDayKey(key)),
      sub: isToday ? '· today' : '',
      kept: keptSummary(trackers, entriesByTracker, key, now),
      today: isToday,
      lines,
    })
  }
  return out
}

/** The tracks with nothing logged today — the Log's `.mt-notyet` words. */
export function notYetToday(trackers, entriesByTracker, now = new Date()) {
  const key = dayKey(now)
  return (trackers || [])
    .filter((t) => !t.value?.archivedAt)
    .filter((t) => substrateOf(t) !== 'project')
    .filter((t) => !(entriesByTracker?.[t.uri] || []).some((e) => e.value?.date === key))
    .map((t) => ({ uri: t.uri, name: t.value?.name || 'Untitled', label: t.value?.color || null }))
}

/* ==========================================================================
   Ledger (desktop): days down, tracks across
   ========================================================================== */

/**
 * Rows for the desktop Ledger — one per day in the window, a cell per track.
 * A cell holds the day's figure as it stands (the store keeps no edit history,
 * so there are no corrections to strike; §F).
 */
export function ledgerRows(trackers, entriesByTracker, { window, now = new Date() } = {}) {
  if (!window) return []
  const rows = []
  const todayKey = dayKey(now)
  const days = []
  for (let d = new Date(window.start); d < window.end; d = addDays(d, 1)) days.push(dayKey(d))
  for (const key of days) {
    if (key > todayKey) continue
    const cells = (trackers || []).map((t) => {
      const list = (entriesByTracker?.[t.uri] || []).filter((e) => e.value?.date === key)
      const substrate = substrateOf(t)
      let text = ''
      if (list.length) {
        if (substrate === 'time') text = hoursMins(list.reduce((n, e) => n + (Number(e.value?.value) || 0), 0))
        else if (substrate === 'number') text = entryText(t, { substrate, value: list[list.length - 1].value?.value, scale: scaleOf(t), unit: unitOf(t) })
        else text = `${list.length}`
      }
      return {
        id: `${t.uri}:${key}`,
        trackerUri: t.uri,
        date: key,
        text,
        blank: !text && key === todayKey,
        aria: `${dayName(parseDayKey(key))}, ${t.value?.name || 'Untitled'}: ${text || 'nothing'}`,
      }
    })
    const { kept, total } = keptOn(trackers, entriesByTracker, key, now)
    rows.push({
      key,
      label: dayName(parseDayKey(key)),
      today: key === todayKey,
      kept: total ? (key === todayKey ? `${kept} so far` : `${kept} of ${total}`) : '',
      cells,
    })
  }
  return rows
}

export default marksFor
