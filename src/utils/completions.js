// Completions (pure): what just finished. A goal first met, a project
// reaching all its steps, a yes-or-no habit passing a streak milestone.
//
// Salvaged from the legacy `components/GoalWatcher.jsx`, split into a snapshot
// and a diff so a watcher effect stays a few lines. Rules kept: the first
// snapshot celebrates nothing (existing completions are never celebrated
// again); a tracker that first appears already complete is not a
// transition; archived trackers are skipped; met is derived, never stored.
// What a load brings in is never a completion either (`rebaseOnLoad`): it
// was logged on another device or in another app, not just now on this one.
// The project check reads linked steps through `project.js#projectProgress`
// (the store's `projectPercent`, made pure).
//
// Private fields (D-26, P8.3): a goal over a column kept in the personal
// space, or a project step linked to one, waits for the parts
// (`project.js#goalPartsHold`, `held` steps). Until they are read it is
// unknown, neither complete nor incomplete: the snapshot keeps what the
// previous one said (`prev`), or leaves it out, so reading the parts never
// reads as a completion just made.
//
// Checkpoints (D-30): a goal with checkpoints says when one is first
// reached ("Halfway reached · Books"), only for a checkpoint the snapshot
// before knew as not reached, so an edit to the goal (a checkpoint added
// below the figure, the figures moved by a re-scale) says nothing; a log
// passing two says the furthest, and one that meets the goal says only
// that. A checkpoint is a checkpoint, never a milestone.
//
// An edit to the goal itself is never a completion: a goal whose shape
// changed since the snapshot before (a lower target, Start again and its
// Undo, Counts moved back to Everything) takes where it stands as the new
// baseline, goal and checkpoints alike (`goals`, `goalSignature`).

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { deriveGoalStatus } from './goals.js'
import { habitStreak, streakMilestone } from './metrics.js'
import { goalPartsHold, projectProgress, resolveMilestones } from './project.js'
import { checkpointsOf, goalPlan, hasPlan } from './goalPace.js'

/**
 * Where every live tracker stands now: `{ met: Map<uri, boolean>,
 * streaks: Map<uri, milestone|0>, checkpoints: Map<uri, Map<key, { reached,
 * name }>>, goals: Map<uri, string> }`. `met` is goal met (or project
 * complete); `goals` each goal's shape (`goalSignature`); `streaks` holds each
 * daily yes-or-no's streak milestone (3, 7, 14, ...); `checkpoints` each
 * checkpoint of a goal with a plan, keyed by its figure and date
 * (`checkpointKey`), and whether it has been reached by `now`.
 * `partsState` is what the store knows of the private parts
 * (trackerStore#getPartsState); a goal or project held for them keeps its
 * value in `prev` (the snapshot before), or is left out of `met`.
 */
export function completionSnapshot(trackers, entriesByTracker, { partsState, prev = null, now = new Date() } = {}) {
  const met = new Map()
  const streaks = new Map()
  const checkpoints = new Map()
  const goals = new Map()
  for (const t of trackers || []) {
    if (t.value?.archivedAt) continue
    const substrate = substrateOf(t)
    if (substrate !== 'project' && goalOf(t)?.type) goals.set(t.uri, goalSignature(goalOf(t)))
    let complete = false
    let held = false
    if (substrate === 'project') {
      const p = projectProgress(t, trackers, entriesByTracker, { partsState })
      held = p.indeterminate && resolveMilestones(t, trackers, entriesByTracker, undefined, { partsState }).some((m) => m.held)
      complete = !p.indeterminate && p.percent >= 1 && p.total > 0
    } else if (goalOf(t)?.type) {
      const entries = entriesByTracker?.[t.uri] || []
      held = !!goalPartsHold(t, entries, partsState)
      complete = !held && deriveGoalStatus(t, entries).met === true
    }
    if (!held) met.set(t.uri, complete)
    else if (prev?.met?.has(t.uri)) met.set(t.uri, prev.met.get(t.uri))
    if (substrate !== 'project' && checkpointsOf(goalOf(t)).length && hasPlan(t)) {
      if (held) {
        if (prev?.checkpoints?.has(t.uri)) checkpoints.set(t.uri, prev.checkpoints.get(t.uri))
      } else {
        const plan = goalPlan(t, entriesByTracker?.[t.uri] || [], { now })
        if (plan) checkpoints.set(t.uri, new Map(plan.checkpoints.map((c) => [checkpointKey(c), { reached: c.state === 'reached', name: c.name || '' }])))
      }
    }
    if (substrate === 'number' && inputMethodOf(t) === 'toggle') {
      streaks.set(t.uri, streakMilestone(habitStreak(entriesByTracker?.[t.uri] || [], 'daily', 1)))
    }
  }
  return { met, streaks, checkpoints, goals }
}

/**
 * A goal's shape as a string, its keys in order, so the same goal reads
 * the same however its record was written.
 */
export function goalSignature(goal) {
  const order = (x) => {
    if (Array.isArray(x)) return x.map(order)
    if (x && typeof x === 'object') return Object.fromEntries(Object.keys(x).sort().map((k) => [k, order(x[k])]))
    return x
  }
  return JSON.stringify(order(goal ?? null))
}

/** A checkpoint's key in a snapshot: its figure and its day ("12|2026-06-30"). */
export function checkpointKey(c) {
  return `${Number(c?.value)}|${c?.date || ''}`
}

/**
 * The completions between two snapshots, in tracker order:
 * `[{ kind: 'goal' | 'project' | 'streak' | 'checkpoint', uri, milestone?,
 * key?, name? }]`. Pass `prev` null for the first snapshot (nothing is new).
 *
 * @param {object|null} prev  an earlier `completionSnapshot`
 * @param {object} next  the current one
 * @param {Array} trackers  to tell a project from a goal
 */
export function completionEvents(prev, next, trackers = []) {
  if (!prev) return []
  const out = []
  const kindOf = new Map((trackers || []).map((t) => [t.uri, substrateOf(t)]))
  for (const [uri, complete] of next.met) {
    // The goal edited since the snapshot before: where it stands is the new
    // baseline, not something just reached.
    const edited = !!prev.goals && !!next.goals && prev.goals.get(uri) !== next.goals.get(uri)
    const goalMet = !edited && prev.met.has(uri) && complete && !prev.met.get(uri)
    if (goalMet) out.push({ kind: kindOf.get(uri) === 'project' ? 'project' : 'goal', uri })
    // The furthest checkpoint first reached since the snapshot before.
    const now = next.checkpoints?.get(uri)
    const was = prev.checkpoints?.get(uri)
    if (!edited && !goalMet && now && was) {
      let last = null
      for (const [key, c] of now) if (c.reached && was.has(key) && !was.get(key).reached) last = { key, name: c.name }
      if (last) out.push({ kind: 'checkpoint', uri, key: last.key, name: last.name })
    }
    if (!next.streaks.has(uri)) continue
    const ms = next.streaks.get(uri)
    if (prev.streaks.has(uri) && ms && ms > (prev.streaks.get(uri) || 0)) out.push({ kind: 'streak', uri, milestone: ms })
  }
  return out
}

/**
 * The baseline after a load: a load came back between `before` and `after`
 * (two snapshots), and what it brought in was logged somewhere else (another
 * device, another app) or some time ago, so it is news to this device and
 * nothing just done here. Every tracker the load moved is taken as it now
 * stands (its goal, its streak and its checkpoints together); the rest stay
 * as `prev` (the baseline so far) had them, so what a held screen (the
 * check-in) completed before the load is still said when the hold ends.
 *
 * @param {object|null} prev  the baseline so far
 * @param {object|null} before  the snapshot at the last look before the load
 * @param {object} after  the snapshot with the load in
 */
export function rebaseOnLoad(prev, before, after) {
  if (!prev || !before) return after
  const flat = (m) => (m ? JSON.stringify([...m].sort(([a], [b]) => (a < b ? -1 : 1))) : '')
  const moved = (uri) =>
    before.met.get(uri) !== after.met.get(uri) ||
    (before.streaks.get(uri) || 0) !== (after.streaks.get(uri) || 0) ||
    flat(before.checkpoints?.get(uri)) !== flat(after.checkpoints?.get(uri))
  const out = { met: new Map(prev.met), streaks: new Map(prev.streaks), checkpoints: new Map(prev.checkpoints), goals: new Map(prev.goals) }
  const uris = new Set([...before.met.keys(), ...after.met.keys(), ...before.streaks.keys(), ...after.streaks.keys()])
  for (const uri of uris) {
    if (!moved(uri)) continue
    for (const k of ['met', 'streaks', 'checkpoints', 'goals']) {
      if (after[k]?.has(uri)) out[k].set(uri, after[k].get(uri))
      else out[k].delete(uri)
    }
  }
  return out
}

/**
 * A completion in words for a celebration: "Goal reached", "Project
 * complete", "7-day streak", "Halfway reached" (a named checkpoint), else
 * "Checkpoint reached".
 */
export function completionTitle(event) {
  if (event?.kind === 'project') return 'Project complete'
  if (event?.kind === 'checkpoint') return event.name ? `${event.name} reached` : 'Checkpoint reached'
  if (event?.kind === 'streak') return `${event.milestone}-day streak`
  return 'Goal reached'
}
