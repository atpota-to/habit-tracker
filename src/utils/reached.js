// What a tracker has reached (pure; D-45, docs/design/leveling.md): a goal that
// builds over time, one of its checkpoints, or every step of a project, written
// down on the tracker as `reached` when it happens. The rest of a goal is
// worked out and never stored; this is stored because it can't be worked out
// later: a target raised, a plan begun again or a step added would take back
// what was reached. Levels and badges read it (leveling.js#deriveStats).
//
// Two snapshots say what changed (completions.js#completionSnapshot), so a goal
// already met when it was set, or met by editing it, is never written down.
//
// Not written down:
//   - a goal that starts again each day, week or month, a streak, a range or a
//     limit: those are kept, not reached (goalPace.js#isReachedOnce);
//   - one the log that reached it earns nothing for: imported history, or a
//     log written too long after its day (leveling.js#scoredDay);
//   - one that reads a value kept in your private space, or a project with a
//     step linked to one: the tracker's record is public, and that it was
//     reached says something about the value (D-26).
//
// Taken back the same day (an Undo, a figure mistyped), it comes off the list.
// After that it stays.

import { goalOf, substrateOf } from '../constants/kinds.js'
import { checkpointKey } from './completions.js'
import { addDays, checkpointsOf, goalPlan, hasPlan, isReachedOnce, reachedSince } from './goalPace.js'
import { goalSeriesDays } from './goals.js'
import { goalReadsPrivate } from './fieldPrivacy.js'
import { LATE_DAYS, scoredDay } from './leveling.js'
import { fromStored } from './scale.js'
import { dayKey, stampDay } from './dates.js'

const MOST = 500 // the lexicon's

/** A tracker's list, or an empty one. */
export const reachedOf = (tracker) => (Array.isArray(tracker?.value?.reached) ? tracker.value.reached : [])

// The same thing reached: a goal of the same figure and plan, a project of as
// many steps.
const same = (a, b) => a?.kind === b.kind && Number(a.value) === b.value && (stampDay(a.startDate) || '') === (stampDay(b.startDate) || '')

/** May this tracker say what it reached? `trackers` are where a project's linked steps point. */
export function canWriteReached(tracker, trackers = []) {
  if (substrateOf(tracker) !== 'project') return isReachedOnce(tracker) && !goalReadsPrivate(tracker)
  const linked = (tracker.value?.milestones || []).map((m) => m?.trackerUri).filter(Boolean)
  return !trackers.some((t) => linked.includes(t.uri) && goalReadsPrivate(t))
}

/**
 * The trackers whose list changes between two snapshots, each with its new
 * list: `[{ uri, reached }]`.
 *
 * @param {object|null} before  the completionSnapshot at the last look; null: nothing is new
 * @param {object} after  the one now
 * @param {Array} trackers
 * @param {object} entriesByTracker
 * @param {Date} [now]
 */
export function reachedChanges(before, after, trackers = [], entriesByTracker = {}, now = new Date()) {
  if (!before) return []
  const today = dayKey(now)
  const out = []
  for (const t of trackers) {
    const uri = t.uri
    if (!before.met.has(uri) || !after.met.has(uri) || before.goals.get(uri) !== after.goals.get(uri)) continue
    const moved = marksOf(t, before, after)
    if (!moved.length || !canWriteReached(t, trackers)) continue
    const entries = entriesByTracker[uri] || []
    let list = reachedOf(t)
    for (const { mark, reached } of moved) {
      const has = list.some((r) => same(r, mark))
      if (!reached) list = has ? list.filter((r) => !(same(r, mark) && dayOf(r.at) === today)) : list
      else if (!has && list.length < MOST && inTime(t, entries, mark, today, now)) list = [...list, { ...mark, at: now.toISOString() }]
    }
    if (list !== reachedOf(t) && list.length !== reachedOf(t).length) out.push({ uri, reached: list })
  }
  return out
}

const dayOf = (iso) => (Number.isNaN(Date.parse(iso)) ? '' : dayKey(new Date(iso)))

// What moved on a tracker, as it would be written: `[{ mark, reached }]`.
function marksOf(t, before, after) {
  const out = []
  const goal = goalOf(t)
  const project = substrateOf(t) === 'project'
  const is = after.met.get(t.uri)
  const start = goal?.startDate ? { startDate: goal.startDate } : {}
  if (is !== before.met.get(t.uri)) {
    const value = project ? t.value.milestones?.length || 0 : Number(goal?.targetValue)
    if (Number.isInteger(value)) out.push({ mark: { kind: project ? 'project' : 'goal', value, ...(project ? {} : start) }, reached: is })
  }
  const was = before.checkpoints?.get(t.uri)
  const now = after.checkpoints?.get(t.uri)
  if (project || !was || !now) return out
  const scale = goalSeriesDays(t, [], goal)?.targetScale || 0
  for (const c of checkpointsOf(goal)) {
    const key = checkpointKey({ value: fromStored(Number(c.value), scale), date: stampDay(c.date) || null })
    if (!was.has(key) || !now.has(key) || was.get(key).reached === now.get(key).reached) continue
    const name = String(c.name || '').trim()
    out.push({ mark: { kind: 'checkpoint', value: Number(c.value), ...start, ...(name ? { name } : {}) }, reached: now.get(key).reached })
  }
  return out
}

// Would the log that reached it earn anything? The day the figure got there is
// a recent one, and something logged for it counts. A project has no such day.
function inTime(t, entries, mark, today, now) {
  if (mark.kind === 'project') return true
  const day = reachedDay(t, entries, mark, now)
  return !!day && day >= addDays(today, -LATE_DAYS) && entries.some((e) => e?.value?.date === day && !e.value.backfill && scoredDay(e.value) !== null)
}

function reachedDay(t, entries, mark, now) {
  const goal = goalOf(t)
  const plan = hasPlan(t, goal) ? goalPlan(t, entries, { now }) : null
  const series = goalSeriesDays(t, entries, goal)
  if (!series) return null
  const value = fromStored(mark.value, series.targetScale)
  if (mark.kind === 'checkpoint') return plan?.checkpoints.find((c) => c.value === value && c.state === 'reached')?.reachedOn || null
  return plan ? plan.reachedOn : reachedSince(series.days, series.agg, value, goal.direction === 'decrease')
}
