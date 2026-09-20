// LEAGUES — the pure reading helpers the league screens share.
//
// MULTITRACK is presentation only (docs/multitrack.md §0.1): nothing here
// derives a goal, a rank or an XP figure. `utils/goals.js` (through
// `trackerStore.challengeSelfProgress`), `utils/challenge.js` and
// `utils/leveling.js` still own all of that. This file only turns what they
// return into the words a row prints — a window, a pace sentence, a reading —
// so `ChallengesView`, `ChallengeDetailSheet` and the standings row can all
// say the same thing the same way.
//
// Lifted verbatim (behaviour unchanged) from the GRAIN `ChallengeDetailSheet`.

import { formatNum } from './format.js'
import { formatDuration } from './duration.js'

const MS_DAY = 86400000

export const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0)
const round2 = (n) => Math.round((Number(n) || 0) * 100) / 100

// Returns '' when there is no date — callers drop the clause (filter(Boolean),
// conditional joins) rather than printing a placeholder.
export function fmtDate(iso, withYear = false) {
  if (!iso) return ''
  try {
    return new Date(iso).toLocaleDateString(undefined, {
      month: 'short',
      day: 'numeric',
      ...(withYear ? { year: 'numeric' } : null),
    })
  } catch {
    return String(iso).slice(0, 10)
  }
}

// "Jul 1 – Aug 1", or one bound alone, or '' — never a dangling dash.
export function windowText(v, withYear = false) {
  if (!v) return ''
  return [fmtDate(v.startDate, withYear), fmtDate(v.endDate, withYear)].filter(Boolean).join(' – ')
}

// Anchor date-only strings at local noon so the day math can't slip a day
// across timezones/DST.
const parseDay = (iso) => {
  if (!iso) return null
  const d = new Date(`${String(iso).slice(0, 10)}T12:00:00`)
  return Number.isNaN(d.getTime()) ? null : d
}

/**
 * The league window in whole days (inclusive). Missing or inverted bounds
 * return nulls so callers skip pace math instead of dividing by zero; elapsed
 * is clamped to [1, total] so a just-started or long-ended window stays sane.
 */
export function challengeWindow(v, now = new Date()) {
  const start = parseDay(v?.startDate)
  const end = parseDay(v?.endDate)
  const startsInDays = start && now < start ? Math.max(0, Math.ceil((start - now) / MS_DAY)) : null
  if (!start || !end || end < start) return { totalDays: null, daysElapsed: null, daysLeft: null, startsInDays }
  const totalDays = Math.max(1, Math.round((end - start) / MS_DAY) + 1)
  const daysElapsed = Math.min(totalDays, Math.max(1, Math.floor((now - start) / MS_DAY) + 1))
  const daysLeft = Math.max(0, Math.round((end - now) / MS_DAY))
  return { totalDays, daysElapsed, daysLeft, startsInDays }
}

/**
 * The standing's reading: "{current} of {target} {unit}" when both resolve,
 * the bare current otherwise, and NOTHING (big: null) when there is nothing to
 * read yet — a figure slot is silent until it has a reading (§G).
 *
 * A target of 0 is not a target: a goal carrying none would otherwise print
 * "42,750 of 0 ml", a reading divided by nothing.
 */
export function heroReading(status, fmt = formatNum) {
  const cur = Number(status?.current)
  const tgt = Number(status?.target)
  if (Number.isFinite(cur) && Number.isFinite(tgt) && tgt > 0)
    return { big: `${fmt(cur)} of ${fmt(tgt)}`, unit: status.unit || '', paired: true }
  if (Number.isFinite(cur)) return { big: fmt(cur), unit: status.unit || '', paired: false }
  return { big: null, unit: '', paired: false }
}

// The same reading as one string, unit included — what a standings row prints.
export function readingText(status, fmt = formatNum) {
  const r = heroReading(status, fmt)
  if (r.big == null) return ''
  return r.unit ? `${r.big} ${r.unit}` : r.big
}

/**
 * The derived pace sentence. A projection only means anything for cumulative
 * climb-to-a-target goals (reach/increase, project milestones); every other
 * goal type falls back to the derived status label.
 */
export function paceLine(status, lifecycle, win, fmt = formatNum) {
  if (!status || status.indeterminate) return null
  const cur = Number(status.current)
  if (lifecycle === 'ended') return Number.isFinite(cur) ? `Ended, final ${fmt(cur)}` : 'Ended'
  // Before the start there is no elapsed window to project from (the head
  // already says "starts in Nd") — a "/day" figure would be fiction.
  if (lifecycle === 'upcoming') return null
  if (status.met) return 'Goal met'
  const tgt = Number(status.target)
  const cumulative = (status.type === 'reach' && status.direction !== 'decrease') || status.type === 'project'
  if (!cumulative || !Number.isFinite(cur) || !Number.isFinite(tgt) || tgt <= 0) return null
  if (!win?.totalDays) return null
  const projection = (cur / Math.max(1, win.daysElapsed)) * win.totalDays
  const perDay = Math.max(0, tgt - cur) / Math.max(1, win.daysLeft)
  const verb = projection >= tgt ? 'stay ahead' : 'hit it'
  return `On pace for ${fmt(round2(projection))} · ${fmt(round2(perDay))}/day to ${verb}`
}

/**
 * How a league's figures are written. Time leagues read in seconds (goals.js
 * resolves the series to summed seconds a day, unit ''), so they format as
 * durations; streak counts and the cap-0 "days clean" limit variant (unit
 * 'days') stay plain numbers. A paired reading never compacts.
 */
export function valueFormatter(substrate, status) {
  return substrate === 'time' && status && !status.unit && (status.type === 'reach' || status.type === 'limit')
    ? formatDuration
    : formatNum
}

// "3 leagues · 2 running · 1 joined" — the one numeric voice on the head.
export function leagueCount(total, active, joined) {
  const bits = [`${total} league${total === 1 ? '' : 's'}`]
  if (active) bits.push(`${active} running`)
  if (joined) bits.push(`${joined} joined`)
  return bits.join(' · ')
}
