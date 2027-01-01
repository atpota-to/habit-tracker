// A goal for the year (D-60; pure): how a preset's "24 a year" becomes a goal.
//
// The goal engine has no yearly period (utils/metrics.js counts over a day, a
// week or a month). A goal for the year is D-30's pace toward a goal: a total
// with a date, from the day it is made to 31 December.
//
//   yearPlan(now)            the plan a goal made today runs over
//   roundFigure(x)           a figure as someone would set it
//   yearFigure(n, plan, fn)  what "n a year" comes to over that plan
//   yearStamps(plan)         the plan's start and deadline, as day stamps
//
// The rule, in one place for the two builders that must agree
// (constants/onboardingPresets.js#buildPresetFields and
// trackerDraft.js#draftFromPreset) and for the iOS copy
// (TrackerKit's Util/Goals/YearGoal.swift, held to this by fixtures):
//
//   - The plan starts today and ends on 31 December of this year.
//   - Its target is the year's figure times the share of the year still to
//     come, today included: all of it on 1 January, about a fifth of it in
//     the middle of October. A share is rounded as someone would set it
//     (roundFigure), never below 1.
//   - In December there is too little of the year left to plan over, so the
//     plan runs to 31 December of NEXT year, for the whole figure.
//
// A goal that can be reached is started again from its page (D-30's Start
// again), which is how next year's begins.
//
// Its only import is dates.js. scripts/check-presets.mjs covers it.

import { dayKey, dayStamp } from './dates.js'

const leap = (y) => (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0

/**
 * The plan a yearly goal made on `now` runs over, by the LOCAL calendar:
 * `{ year, start, end, share, next }`. `start` and `end` are day keys
 * ('2026-10-18', '2026-12-31'); `share` is how much of the year's figure the
 * plan asks for (1 for all of it); `next` says the plan is next year's.
 */
export function yearPlan(now = new Date()) {
  const y = now.getFullYear()
  const next = now.getMonth() === 11
  const year = next ? y + 1 : y
  const days = leap(y) ? 366 : 365
  // Whole days of the year gone before today (UTC arithmetic on local parts,
  // so a clock change never makes a day 23 or 25 hours).
  const gone = Math.round((Date.UTC(y, now.getMonth(), now.getDate()) - Date.UTC(y, 0, 1)) / 86400000)
  return { year, start: dayKey(now), end: `${year}-12-31`, share: next ? 1 : (days - gone) / days, next }
}

/**
 * A figure as someone would set it: a whole number, to two significant
 * figures from 100 up (205.5 → 210, 10,274 → 10,000), and never below 1.
 */
export function roundFigure(x) {
  const n = Number(x)
  if (!Number.isFinite(n) || n < 1) return 1
  let step = 1
  while (n / step >= 100) step *= 10
  return Math.max(1, Math.round(n / step) * step)
}

/**
 * What `perYear` comes to over `plan`: the figure itself over a whole year,
 * else its share, rounded (roundFigure). `inOwner` turns the preset's figure
 * into the owner's unit first (1,000 km is 621.37 mi), and a converted
 * figure is always rounded, so nobody's goal is "621.37 mi".
 */
export function yearFigure(perYear, plan, inOwner = null) {
  const n = Number(perYear) || 0
  const whole = typeof inOwner === 'function' ? inOwner(n) : n
  if (plan.share >= 1 && whole === n) return n
  return roundFigure(whole * plan.share)
}

/** The plan's two days as a goal stores them (day stamps, D-30). */
export function yearStamps(plan) {
  return { startDate: dayStamp(plan.start), deadline: dayStamp(plan.end) }
}
