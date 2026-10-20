// Completions (pure): what just finished. A goal first met, a project
// reaching all its steps, a yes-or-no habit passing a streak milestone.
//
// Salvaged from the legacy `components/GoalWatcher.jsx`, split into a snapshot
// and a diff so a watcher effect stays a few lines. Rules kept: the first
// snapshot celebrates nothing (existing completions are never celebrated
// again); a tracker that first appears already complete is not a
// transition; archived trackers are skipped; met is derived, never stored.
// The project check reads linked steps through `project.js#projectProgress`
// (the store's `projectPercent`, made pure).

import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import { deriveGoalStatus } from './goals.js'
import { habitStreak, streakMilestone } from './metrics.js'
import { projectProgress } from './project.js'

/**
 * Where every live tracker stands now: `{ met: Map<uri, boolean>,
 * streaks: Map<uri, milestone|0> }`. `met` is goal met (or project complete);
 * `streaks` holds each daily yes-or-no's streak milestone (3, 7, 14, ...).
 */
export function completionSnapshot(trackers, entriesByTracker) {
  const met = new Map()
  const streaks = new Map()
  for (const t of trackers || []) {
    if (t.value?.archivedAt) continue
    const substrate = substrateOf(t)
    let complete = false
    if (substrate === 'project') {
      const p = projectProgress(t, trackers, entriesByTracker)
      complete = !p.indeterminate && p.percent >= 1 && p.total > 0
    } else if (goalOf(t)?.type) {
      complete = deriveGoalStatus(t, entriesByTracker?.[t.uri] || []).met === true
    }
    met.set(t.uri, complete)
    if (substrate === 'number' && inputMethodOf(t) === 'toggle') {
      streaks.set(t.uri, streakMilestone(habitStreak(entriesByTracker?.[t.uri] || [], 'daily', 1)))
    }
  }
  return { met, streaks }
}

/**
 * The completions between two snapshots, in tracker order:
 * `[{ kind: 'goal' | 'project' | 'streak', uri, milestone? }]`. Pass `prev`
 * null for the first snapshot (nothing is new).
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
    if (prev.met.has(uri) && complete && !prev.met.get(uri)) {
      out.push({ kind: kindOf.get(uri) === 'project' ? 'project' : 'goal', uri })
    }
    if (!next.streaks.has(uri)) continue
    const ms = next.streaks.get(uri)
    if (prev.streaks.has(uri) && ms && ms > (prev.streaks.get(uri) || 0)) out.push({ kind: 'streak', uri, milestone: ms })
  }
  return out
}

/** A completion in words for a celebration: "Goal reached", "Project complete", "7-day streak". */
export function completionTitle(event) {
  if (event?.kind === 'project') return 'Project complete'
  if (event?.kind === 'streak') return `${event.milestone}-day streak`
  return 'Goal reached'
}
