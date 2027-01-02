// A yes or no to do so many times a week, a month or a year ("4 times a
// month"): where the period running now stands (pure; D-72; spec §5 Tile, §6,
// §10.84).
//
// Its goal is a streak of whole periods, and a streak of months is 0 until a
// whole month has been kept, so read alone it says nothing for weeks on end
// and looks as if nothing was ever done. What such a tracker shows first is
// this period: how many times it has been done of the times it asks for, one
// slot a time. The streak of periods behind it is said beside that, once there
// is one. A yes or no done every day keeps its run of days and its day boxes:
// there the days are the goal.
//
//   timesGoalOf(t)                the goal as `{ of, freq, scope }`, or null
//   timesReading(t, entries, o)   the period now: `{ done, of, met, ... }`
//   timesWords(r)                 "1 of 4 this month", a row's whole line
//   timesInWeek(r, now)           "1 of 4 in Oct", in Home's table of the week
//   timesFigure(r)                the same as a value and its unit
//   timesNote(r)                  "3 to go, 12 days left."
//   timesStreak(r)                "3-month streak", or ''
//   timesSlots(r)                 the slots drawn, or null past MAX_SLOTS
//
// Every surface (the tile, the row, the tracker's page, Home, the check-in's
// card) reads through here, so they never disagree. The count and the streak
// are the goal engine's own (metrics.js#periodProgress, goals.js).
//
// Pure: `now` is always an argument (scripts/check-tile-views.mjs,
// check-trackers.mjs).

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { dayKey, monthShort } from './dates.js'
import { PERIOD_LABEL, PERIOD_THIS, periodProgress } from './metrics.js'
import { deriveGoalStatus } from './goals.js'

const SCOPE = { __proto__: null, weekly: 'week', monthly: 'month', yearly: 'year' }

/** The most times a period that are drawn one by one; past it a bar says the share. */
export const MAX_SLOTS = 20
// As many slots as one row holds on a phone's half tile.
const ROW = 10

/**
 * The goal of a yes or no asked for a number of times a week, a month or a
 * year: `{ of: 4, freq: 'monthly', scope: 'month' }`. Null for every other
 * tracker, for one done every day, and for a goal that forgives some periods
 * (`cadence.rate`, a share of them and not a count of times).
 */
export function timesGoalOf(tracker) {
  if (substrateOf(tracker) !== 'number' || inputMethodOf(tracker) !== 'toggle') return null
  const g = goalOf(tracker)
  const freq = g?.cadence?.frequency
  if (g?.type !== 'streak' || !SCOPE[freq] || Number(g.cadence.rate) > 0) return null
  return { of: Math.max(1, Math.floor(Number(g.cadence.timesPerPeriod)) || 1), freq, scope: SCOPE[freq] }
}

// The days of the period still open, today among them: a week ends on Sunday, a month and a year on their last day.
function daysToEnd(now, scope) {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 12)
  const end =
    scope === 'week'
      ? new Date(today.getFullYear(), today.getMonth(), today.getDate() + ((7 - today.getDay()) % 7), 12)
      : scope === 'month'
        ? new Date(today.getFullYear(), today.getMonth() + 1, 0, 12)
        : new Date(today.getFullYear(), 11, 31, 12)
  return Math.round((end - today) / 864e5) + 1
}

/**
 * The period running at `now`:
 *
 *   done, of   the times done of the times asked for (more than `of` is kept:
 *              "5 of 4")
 *   met, left  whether that is enough, and how many are still to do
 *   scope      'week' | 'month' | 'year'; `when` "this month"
 *   daysLeft   the days it can still be done on: today counts until it is
 *              done today
 *   run        the whole periods kept in a row, this one among them once met
 *   behind     the same without this one: what was kept before it
 *
 * Null for a tracker with no such goal (timesGoalOf).
 *
 * @param {{ now?: Date }} [opts]
 */
export function timesReading(tracker, entries = [], { now = new Date() } = {}) {
  const goal = timesGoalOf(tracker)
  if (!goal) return null
  const list = entries || []
  const { count: done, met } = periodProgress(list, goal.freq, goal.of, now)
  const run = Number(deriveGoalStatus(tracker, list, { now })?.current) || 0
  const today = dayKey(now)
  const doneToday = list.some((e) => e?.value?.date === today && (Number(e.value.value) || 0) > 0)
  return {
    ...goal,
    done,
    met,
    left: Math.max(0, goal.of - done),
    when: PERIOD_THIS[goal.freq],
    daysLeft: daysToEnd(now, goal.scope) - (doneToday ? 1 : 0),
    run,
    behind: run - (met ? 1 : 0),
  }
}

/**
 * The reading as a figure and its unit: "1" and "of 4 this month". Once a
 * period is a yes or no of its own, so it is said in words: "Done" or "Not
 * yet", "this week". `when: false` leaves the period to a label over it: "1"
 * and "of 4 times", "Done" alone.
 */
export function timesFigure(r, { when = true } = {}) {
  if (r.of === 1) return { value: r.met ? 'Done' : 'Not yet', unit: when ? r.when : '' }
  return { value: String(r.done), unit: `of ${r.of} ${when ? r.when : 'times'}` }
}

/** A row's whole line: "1 of 4 this month", "Done this week", "Not done yet this week". */
export function timesWords(r) {
  if (r.of === 1) return `${r.met ? 'Done' : 'Not done yet'} ${r.when}`
  return `${r.done} of ${r.of} ${r.when}`
}

/**
 * The count in the last column of Home's table of the week (DD1), which is
 * 118px wide and headed This week: a weekly goal's alone ("2 of 3"), a
 * month's or a year's by its name ("1 of 4 in Oct", "3 of 12 in 2026").
 */
export function timesInWeek(r, now) {
  const where = r.scope === 'month' ? ` in ${monthShort(now)}` : r.scope === 'year' ? ` in ${now.getFullYear()}` : ''
  return `${r.done} of ${r.of}${where}`
}

/** The periods kept in a row, once there is one behind this: "3-month streak", else ''. */
export function timesStreak(r) {
  return r.behind > 0 ? `${r.run}-${PERIOD_LABEL[r.freq]} streak` : ''
}

/**
 * What is left of it, under the head's figure: "3 to go, 12 days left.",
 * "Done for this month. 4-month streak.". Once a period the figure already
 * says Done or Not yet, so only the days are left to say: "12 days left.".
 */
export function timesNote(r) {
  const days = r.daysLeft === 1 ? '1 day left' : `${r.daysLeft || 'No'} days left`
  const once = r.of === 1
  const now = r.met ? (once ? '' : `Done for ${r.when}`) : once ? days : `${r.left} to go, ${days.toLowerCase()}`
  return [now, timesStreak(r)].filter(Boolean).map((words) => `${words}.`).join(' ')
}

/**
 * The slots, one a time, the ones done first: `{ days, columns }` as
 * ui/charts/DayBoxes takes them, in one row up to ten and two even rows up
 * to MAX_SLOTS. Null past that, where a bar says the share.
 */
export function timesSlots(r) {
  if (r.of > MAX_SLOTS) return null
  return {
    days: Array.from({ length: r.of }, (_, i) => (i < r.done ? 'done' : 'todo')),
    columns: r.of > ROW ? Math.ceil(r.of / 2) : r.of,
  }
}
