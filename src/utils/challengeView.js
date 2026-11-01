// Challenge readings: the pure words a challenge row, card and page print.
//
// Salvaged from the legacy `utils/leaguesView.js` (data-map §7.1) with its
// behaviour unchanged. Nothing here derives a goal, a rank or an XP figure:
// `utils/goals.js` (through `trackerStore.challengeSelfProgress`),
// `utils/challenge.js` and `utils/leveling.js` own all of that. This file only
// turns what they return into words (a window, a pace sentence, a reading) so
// every challenge surface says the same thing the same way.
//
// Copy follows spec §7: the noun is "challenge" (the legacy screens said
// "league"), durations read "1h 06m", sentence case, no em dashes.

import { formatNum } from './format.js'
import { readingOf } from './groups.js'
import { formatDurationPadded } from './duration.js'

const MS_DAY = 86400000

/** Clamp a number into 0..1; anything non-finite reads as 0. */
export const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0)
const round2 = (n) => Math.round((Number(n) || 0) * 100) / 100

/**
 * A short locale date ("Oct 1", "1 Oct"), optionally with the year. Returns ''
 * when there is no date, so callers drop the clause (filter(Boolean),
 * conditional joins) rather than printing a placeholder.
 */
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

/** "Jul 1 – Aug 1" (an en dash range), one bound alone, or '': never a dangling dash. */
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
 * The challenge window in whole days (inclusive):
 * `{ totalDays, daysElapsed, daysLeft, startsInDays }`. Missing or inverted
 * bounds return nulls so callers skip pace math instead of dividing by zero;
 * elapsed is clamped to [1, total] so a just-started or long-ended window
 * stays sane. `startsInDays` is set only while the start is still ahead.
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
 * The standing's reading: `{ big, unit, paired }`. "{current} of {target}"
 * when both resolve, the bare current otherwise, and nothing (`big: null`)
 * when there is nothing to read yet: a figure slot stays silent until it has a
 * reading.
 *
 * A target of 0 is not a target: a goal carrying none would otherwise print
 * "42,750 of 0 ml", a reading divided by nothing.
 */
export function heroReading(status, fmt = formatNum) {
  // Nothing logged yet is `current: null` (goals.js), never 0: no reading.
  const cur = readingOf(status?.current)
  const tgt = readingOf(status?.target)
  if (cur != null && tgt != null && tgt > 0) return { big: `${fmt(cur)} of ${fmt(tgt)}`, unit: status.unit || '', paired: true }
  if (cur != null) return { big: fmt(cur), unit: status.unit || '', paired: false }
  return { big: null, unit: '', paired: false }
}

/** The same reading as one string, unit included ("268 of 400 km"), or ''. */
export function readingText(status, fmt = formatNum) {
  const r = heroReading(status, fmt)
  if (r.big == null) return ''
  return r.unit ? `${r.big} ${r.unit}` : r.big
}

/**
 * The derived pace sentence, or null. A projection only means anything for
 * cumulative climb-to-a-target goals (reach/increase, project milestones);
 * every other goal type returns null and the caller falls back to the derived
 * status label. Before the start there is no elapsed window to project from.
 */
export function paceLine(status, lifecycle, win, fmt = formatNum) {
  if (!status || status.indeterminate) return null
  // No reading (nothing logged: `current: null`) is no figure, never 0.
  const cur = readingOf(status.current)
  if (lifecycle === 'ended') return cur != null ? `Ended, final ${fmt(cur)}` : 'Ended'
  if (lifecycle === 'upcoming') return null
  if (status.met) return 'Goal met'
  const tgt = readingOf(status.target)
  const cumulative = (status.type === 'reach' && status.direction !== 'decrease') || status.type === 'project'
  if (!cumulative || cur == null || tgt == null || tgt <= 0) return null
  if (!win?.totalDays) return null
  const projection = (cur / Math.max(1, win.daysElapsed)) * win.totalDays
  const perDay = Math.max(0, tgt - cur) / Math.max(1, win.daysLeft)
  const verb = projection >= tgt ? 'stay ahead' : 'hit it'
  return `On pace for ${fmt(round2(projection))} · ${fmt(round2(perDay))}/day to ${verb}`
}

/**
 * How a challenge's figures are written. Time challenges read in seconds
 * (goals.js resolves the series to summed seconds a day, unit ''), so they
 * format as durations in the spec's voice ("1h 06m"; the legacy screens wrote
 * "1h 6m"); streak counts and the cap-0 "days clean" limit variant (unit
 * 'days') stay plain numbers.
 */
export function valueFormatter(substrate, status) {
  return substrate === 'time' && status && !status.unit && (status.type === 'reach' || status.type === 'limit')
    ? formatDurationPadded
    : formatNum
}

/** "3 challenges · 2 running · 1 joined" (was `leagueCount`). */
export function challengeCount(total, active, joined) {
  const bits = [`${total} challenge${total === 1 ? '' : 's'}`]
  if (active) bits.push(`${active} running`)
  if (joined) bits.push(`${joined} joined`)
  return bits.join(' · ')
}

const days = (n) => `${n} day${n === 1 ? '' : 's'}`

/**
 * When a challenge runs, relative to now: "Starts in 2 days", "13 days left",
 * "Ends today", or null when the window can't say (an ended challenge, a
 * missing bound). Was the inline `starts in Nd` / `Nd left` the two legacy
 * challenge screens each built for themselves.
 */
export function whenText(lifecycle, win) {
  if (lifecycle === 'upcoming' && win?.startsInDays != null) return `Starts in ${days(win.startsInDays)}`
  if (lifecycle === 'active' && win?.daysLeft != null) return win.daysLeft === 0 ? 'Ends today' : `${days(win.daysLeft)} left`
  return null
}
