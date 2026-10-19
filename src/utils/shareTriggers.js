// Auto-share triggers: what a tracker can post to Bluesky on, and how often.
//
// PURE. Salvaged from the legacy `ShareSettings.jsx` (data-map §7.1) with its
// behaviour unchanged. The triggers offered must match what
// `trackerStore.maybeAutoShare` evaluates (`share.trigger`: cadence | goal |
// record | streak), so a tracker is never offered a trigger the store would
// ignore.

import { substrateOf, goalOf } from '../constants/kinds.js'

/**
 * The trigger lists, keyed by what a tracker can measure. Each is
 * `[{ value, label }]`, cadence first.
 *
 * Time sessions offer no 'record': a time personal best is a day total, and
 * the store's record check compares one just-logged value with the prior
 * per-entry maximum.
 */
export const TRIGGERS = {
  streak: [
    { value: 'cadence', label: 'As you log' },
    { value: 'streak', label: 'Streak milestones' },
  ],
  reach: [
    { value: 'cadence', label: 'As you log' },
    { value: 'goal', label: 'Hit the goal' },
    { value: 'record', label: 'New record' },
  ],
  number: [{ value: 'cadence', label: 'As you log' }],
  list: [{ value: 'cadence', label: 'As you write' }],
  project: [
    { value: 'cadence', label: 'Every milestone' },
    { value: 'goal', label: 'When complete' },
  ],
  time: [{ value: 'cadence', label: 'As you record' }],
  timeStreak: [
    { value: 'cadence', label: 'As you record' },
    { value: 'streak', label: 'Streak milestones' },
  ],
  timeReach: [
    { value: 'cadence', label: 'As you record' },
    { value: 'goal', label: 'Hit the goal' },
  ],
}

/** The triggers a tracker can offer, from its substrate and its goal type. */
export function triggersFor(tracker) {
  const substrate = substrateOf(tracker)
  if (substrate === 'project') return TRIGGERS.project
  if (substrate === 'list' || substrate === 'dataset') return TRIGGERS.list
  const gt = goalOf(tracker)?.type
  if (substrate === 'time') {
    if (gt === 'streak') return TRIGGERS.timeStreak
    if (gt === 'reach') return TRIGGERS.timeReach
    return TRIGGERS.time
  }
  if (gt === 'streak') return TRIGGERS.streak
  if (gt === 'reach') return TRIGGERS.reach
  return TRIGGERS.number
}

/**
 * The trigger in effect: the stored `share.trigger` when this tracker still
 * offers it (a goal change can take one away), else 'cadence'.
 */
export function triggerFor(tracker) {
  const stored = tracker?.value?.share?.trigger
  return stored && triggersFor(tracker).some((t) => t.value === stored) ? stored : 'cadence'
}

/** Milestone counts a streak trigger posts at, for the copy under it. */
export const STREAK_MILESTONES_NOTE = 'At 7, 30, 100 days…'

/** "Post every N": a whole number clamped to 1..365 (anything unreadable is 1). */
export function clampEvery(n) {
  return Math.max(1, Math.min(365, Math.floor(Number(n) || 1)))
}

/**
 * The unit a cadence counts, for a substrate: `{ one, many }` (entry, milestone,
 * session, else log).
 */
export function shareUnitWords(substrate) {
  if (substrate === 'list') return { one: 'entry', many: 'entries' }
  if (substrate === 'project') return { one: 'milestone', many: 'milestones' }
  if (substrate === 'time') return { one: 'session', many: 'sessions' }
  return { one: 'log', many: 'logs' }
}

/** "3 sessions": an every-N count in its tracker's unit. */
export function everyText(n, substrate) {
  const u = shareUnitWords(substrate)
  return `${n} ${n === 1 ? u.one : u.many}`
}
