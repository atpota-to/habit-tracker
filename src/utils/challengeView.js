// Challenge readings: the pure words a challenge row, card and page print.
//
// Salvaged from the legacy `utils/leaguesView.js` (data-map §7.1) with its
// behaviour unchanged. Nothing here derives a goal, a rank or an XP figure:
// `utils/goals.js` (through `trackerStore.challengeSelfProgress`),
// `utils/challenge.js` and `utils/leveling.js` own all of that. This file only
// turns what they return into words (a pace sentence, a reading) so
// every challenge surface says the same thing the same way.
//
// Copy follows spec §7: the noun is "challenge" (the legacy screens said
// "league"), durations read "1h 06m", sentence case, no em dashes.

import { formatNum } from './format.js'
import { formatDurationPadded } from './duration.js'
import { figureUnit, isMeasured, measuredFigure } from './figures.js'
import { statusFigureOpts } from './figureHelpers.js'
import { dayKey } from './dates.js'
import { challengePaceWords, daysFrom } from './goalPace.js'
import { asOne, challengeFigure, dayOf, readsAsTime, streakReading } from './groups.js'

/** Clamp a number into 0..1; anything non-finite reads as 0. */
export const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0)

/**
 * The standing's reading: `{ big, unit, paired }`. "{current} of {target}"
 * when both resolve, the bare current otherwise, and nothing (`big: null`)
 * when there is nothing to read yet: a figure slot stays silent until it has a
 * reading.
 *
 * A target of 0 is not a target: a goal carrying none would otherwise print
 * "42,750 of 0 ml", a reading divided by nothing.
 *
 * `target` formats the target (a measured one trims: "14.10 of 20 km");
 * `unit` replaces the status's (a measured challenge's figures read in the
 * viewer's unit, its status keeps the record's). Both default to the
 * reading's own: `readingFormat` gives the three together.
 *
 * A tracker that stopped counting (P8.3, `status.stopped`: its column went
 * private) reads nothing: its line is challenge.js#challengeStoppedWords.
 */
export function heroReading(status, fmt = formatNum, { target = fmt, unit } = {}) {
  if (status?.stopped) return { big: null, unit: '', paired: false }
  const cur = status?.current == null ? NaN : Number(status.current)
  const tgt = Number(status?.target)
  const u = unit ?? (status?.unit || '')
  if (Number.isFinite(cur) && Number.isFinite(tgt) && tgt > 0) return { big: `${fmt(cur)} of ${target(tgt)}`, unit: u, paired: true }
  if (Number.isFinite(cur)) return { big: fmt(cur), unit: u, paired: false }
  return { big: null, unit: '', paired: false }
}

/** The same reading as one string, unit included ("268 of 400 km"), or ''. */
export function readingText(status, fmt = formatNum, opts = {}) {
  const r = heroReading(status, fmt, opts)
  if (r.big == null) return ''
  return r.unit ? `${r.big} ${r.unit}` : r.big
}

/**
 * A challenge's pace (D-30 §6), under your figure on its page and after the
 * gap on Home's card: "On pace, 462 km at this rate." ("On pace." when that
 * rate falls short; on its last day what is left, "On pace, 10 km today gets
 * you there.") or "Behind the pace, 10.2 km a day gets you there." (Home's
 * card, `withTarget`, names the target: "… reaches 400 km."), in the
 * challenge's own nouns and units (groups.js#challengeFigure). '' when it
 * says nothing: before the start or after the end, on pace until a tenth of
 * its days (at least 3, at most 14) have gone, once the figure reaches the
 * target, a figure stopped or not known yet, or a goal that isn't a total
 * counting up from nothing (a streak, a limit, a range, an average, a latest
 * reading, a project's steps). The line runs from nothing on its first day to
 * the target at the end of its last.
 *
 * @param {object} v  the challenge record's value (dates, goal, template)
 * @param {object} status  your standing (challengeProgressFor / standingFor)
 * @param {'upcoming'|'active'|'ended'} lifecycle
 * @param {Date} [now]
 * @param {{ withTarget?: boolean }} [opts]  end on the target in words
 */
export function paceLine(v, status, lifecycle, now = new Date(), { withTarget = false } = {}) {
  if (!status || status.indeterminate || status.stopped || lifecycle !== 'active') return ''
  if (status.type !== 'reach' || status.direction === 'decrease' || status.met) return ''
  const g = v?.goal || {}
  const counts = g.basis === 'count' || v?.substrate === 'list' || v?.substrate === 'game'
  if (!counts && (g.aggregation || 'latest') !== 'sum') return ''
  if (!v?.startDate || !v?.endDate) return ''
  // The challenge's own nouns and units, as its rule and board write them.
  const fig = challengeFigure(v)
  return challengePaceWords({
    current: status.current,
    target: status.target,
    startDay: dayOf(v.startDate),
    endDay: dayOf(v.endDate),
    now,
    fig,
    whole: counts,
    reaches: withTarget ? fig(status.target) : '',
  })
}

/* One everyone reaches together (D-81 §14), from what they have all added up (groups.js#sharedFigure). */

/** How that stands, in a sentence: "Reached together.", "It ended 1,240 km short.", or the pace while it runs; '' where there is nothing to say. */
export function sharedNote(v, figure, lifecycle, now = new Date()) {
  if (!figure) return ''
  if (figure.met) return 'Reached together.'
  if (lifecycle !== 'ended') return paceLine(asOne(v), { type: 'reach', direction: 'increase', current: figure.value, target: figure.max }, lifecycle, now)
  const fig = challengeFigure(asOne(v))
  const short = figure.max - figure.value
  return fig.amount(short) < (readsAsTime(v) ? 1 / 60 : 0.05) ? 'It ended just short.' : `It ended ${fig(short, { alone: true })} short.`
}

/** The same total on a card: "3,412 km so far", "10,240 km, reached together", "8,760 km in all". */
export function sharedSoFar(figure, lifecycle) {
  if (!figure) return ''
  return figure.met ? `${figure.full}, reached together` : lifecycle === 'ended' ? `${figure.full} in all` : `${figure.full} so far`
}

/** Where an even pace to it stood when today began, as a share of the target, for the bar's mark; undefined when it isn't running. */
export function sharedMark(v, figure, lifecycle, now = new Date()) {
  const start = dayOf(v?.startDate)
  const end = dayOf(v?.endDate)
  if (!figure || figure.met || lifecycle !== 'active' || !start || !end) return undefined
  // On its first day there is nowhere behind to be.
  return daysFrom(start, dayKey(now)) / (daysFrom(start, end) + 1) || undefined
}

/**
 * How a challenge's figures are written. Time challenges read in seconds
 * (goals.js resolves the series to summed seconds a day, unit ''), so they
 * format as durations in the spec's voice ("1h 06m"; the legacy screens wrote
 * "1h 6m"); streak counts and the cap-0 "days clean" limit variant (unit
 * 'days') stay plain numbers. Given the challenge's `template` (and its
 * `goal` for a dataset), a measured amount reads in the viewer's unit at its
 * places, unit-less ("14.10"); without one, nothing converts.
 */
export function valueFormatter(substrate, status, template = null, goal = null) {
  const o = template ? readingOpts({ substrate, template, goal: goal || (substrate === 'number' && AMOUNT_GOALS.includes(status?.type) ? { type: status.type } : null) }, status) : null
  if (o) return (n) => measuredFigure(template, n, { ...o, bare: true })
  return substrate === 'time' && status && !status.unit && (status.type === 'reach' || status.type === 'limit')
    ? formatDurationPadded
    : formatNum
}

const AMOUNT_GOALS = ['reach', 'range', 'limit']

// The figures opts (utils/figures.js) a challenge's reading converts through,
// or null when it doesn't (D-24, D-25). It reads the TEMPLATE, a bare spec
// with no uri, so every viewer reads their own system and never a pin: a
// number goal on a measured amount, a dataset goal on a measured column or
// rollup, or a measured amount with no goal (its latest reading). A streak,
// the days-clean limit and a count never convert.
function readingOpts(v, status) {
  const t = v?.template
  if (!t || !status || (v.substrate !== 'number' && v.substrate !== 'dataset')) return null
  if (v.goal?.type) return statusFigureOpts(t, status, v.goal)
  return v.substrate === 'number' && status.type === 'none' && isMeasured(t) ? {} : null
}

/**
 * How a challenge's reading is written: `{ fmt, target, unit }` for
 * `heroReading`/`readingText`. A measured challenge reads in the viewer's
 * unit at its places, the target trimmed ("14.10 of 20 km", "8.76 of 12.43
 * mi"); one won on days says what it counts ("12 days in a row", "3 weeks");
 * anything else as `valueFormatter` writes it, the status's own unit
 * (`unit` undefined).
 */
export function readingFormat(v, status) {
  const days = status?.streak ? streakReading(v) : null
  if (days) return { fmt: days, target: days, unit: '' }
  const t = v?.template || null
  const o = readingOpts(v, status)
  if (o) {
    return {
      fmt: (n) => measuredFigure(t, n, { ...o, bare: true }),
      target: (n) => measuredFigure(t, n, { ...o, bare: true, trim: true }),
      unit: figureUnit(t, o),
    }
  }
  const fmt = valueFormatter(v?.substrate, status)
  return { fmt, target: fmt, unit: undefined }
}

/** "3 challenges · 2 running · 1 joined" (was `leagueCount`). */
export function challengeCount(total, active, joined) {
  const bits = [`${total} challenge${total === 1 ? '' : 's'}`]
  if (active) bits.push(`${active} running`)
  if (joined) bits.push(`${joined} joined`)
  return bits.join(' · ')
}
