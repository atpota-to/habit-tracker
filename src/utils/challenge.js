// Pure helpers for the goal-driven challenge model. A challenge value carries a
// `substrate`, an optional embedded `goal` (the shared #goal shape), and a
// `template` (cloneable metric config, incl. the display `unit`).

// A short human label for how a challenge ranks participants, derived from its
// substrate + goal (parallels src/utils/goals.js goal types).
export function rankDescriptor(value) {
  if (!value) return 'Shared'
  if (value.substrate === 'project') return 'Most milestones'
  const goal = value.goal
  const unit = value.template?.unit || ''
  const t = goal?.type
  if (!t) return 'Track together'
  if (t === 'streak') return 'Longest streak'
  if (t === 'reach') return goal.direction === 'decrease' ? `Lowest ${unit}`.trim() : `Most ${unit || 'progress'}`.trim()
  if (t === 'range') return 'Best adherence'
  if (t === 'limit') return `Least ${unit || 'usage'}`.trim()
  return 'Ranked by goal'
}

// Lifecycle bucket from the challenge window vs now: 'upcoming' | 'active' | 'ended'.
export function challengeLifecycle(value, now = new Date()) {
  const start = value?.startDate ? new Date(value.startDate) : null
  const end = value?.endDate ? new Date(value.endDate) : null
  if (start && now < start) return 'upcoming'
  if (end && now > end) return 'ended'
  return 'active'
}

export const LIFECYCLE_LABEL = { upcoming: 'Upcoming', active: 'Active', ended: 'Ended' }

// ---- scoring one participant ----

/**
 * One participant's standing in a challenge, from their bound tracker and the
 * entries they logged inside the challenge window.
 *
 * Pure, so it scores YOU from the local store and everyone else from records
 * pulled out of a group space — same engine, same numbers, wherever the data
 * came from. Returns the `deriveGoalStatus` shape, or a project-shaped summary.
 */
export function challengeProgressFor(challengeValue, tracker, entries, { substrateOf, deriveGoalStatus }) {
  if (!challengeValue || !tracker) return null
  const start = challengeValue.startDate ? String(challengeValue.startDate).slice(0, 10) : '0000-00-00'
  const end = challengeValue.endDate ? String(challengeValue.endDate).slice(0, 10) : '9999-12-31'

  if (substrateOf(tracker) === 'project') {
    const ms = tracker.value?.milestones || []
    const total = ms.length
    // Linked milestones derive their completion from another tracker, which may
    // not be in the space at all — only manual ones are counted, matching the
    // local self-progress path and the XP rules.
    const done = ms.filter((m) => m.done && !m.trackerUri).length
    return {
      type: 'project',
      met: total > 0 && done >= total,
      progress: total ? done / total : null,
      current: done,
      target: total,
      unit: 'milestones',
      label: `${done} / ${total} milestones`,
      indeterminate: false,
    }
  }

  const within = (entries || []).filter((e) => {
    const d = e.value?.date
    return d != null && d >= start && d <= end
  })
  // The challenge's goal overrides the tracker's own, so everyone is measured
  // against the same objective even if they bound a tracker with a different one.
  const goal = challengeValue.goal
  const shim = goal && goal.type ? { ...tracker, value: { ...tracker.value, goal } } : tracker
  return deriveGoalStatus(shim, within)
}

/** Rank participants by progress, most-complete first. Ties keep input order. */
export function rankParticipants(rows) {
  return [...rows].sort((a, b) => {
    const ap = a.status?.progress
    const bp = b.status?.progress
    if (ap == null && bp == null) return 0
    if (ap == null) return 1
    if (bp == null) return -1
    return bp - ap
  })
}
