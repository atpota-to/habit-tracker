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
