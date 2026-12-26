// Project readers (pure): a project's steps with their linked completion
// derived, its weighted progress, the note a linked step prints, and the span
// its month ruler covers.
//
// `resolveMilestones` and `projectProgress` mirror the store's
// `trackerStore.projectMilestoneStatus` / `projectPercent` exactly, but take
// the trackers and entries as arguments, so pure code (kept.js, completions.js,
// trackerSettings.js) can ask "is this step done" without reaching the store.
// A linked step never carries `done`: its completion is the linked tracker's
// goal, derived here and never stored. `linkedNote` and the span rule are
// salvaged from the legacy `components/ProjectDetail.jsx`.
//
// Private fields (D-26, P8.3): a linked form's goal may read a column kept
// in the owner's personal space. Until this session has read those parts
// (or where they can't be read on this device) its rows hold only their
// public values, and a goal worked out from them is a guess, never "done"
// (architecture rule 9: values not read are never counted as none). Such a
// step reads indeterminate with `held` ('loading' | 'unavailable'), through
// `goalPartsHold`, the one rule every goal reader asks. Callers pass what
// the store knows as `partsState` ({ read, reachable }: trackerStore
// #getPartsState); without it the parts count as not read yet.

import { deriveGoalStatus } from './goals.js'
import { goalReadsPrivate, privatePartsHold } from './fieldPrivacy.js'

/**
 * Whether a tracker's goal must wait for its private parts (D-26, P8.3):
 * null when it can be worked out from `entries` as they are (the goal reads
 * no private column, nothing is logged, or the parts are read: whole this
 * session, or joined into the rows as the snapshot's are); 'loading' while
 * they may still be read; 'unavailable' where they can't be read on this
 * device. A held goal is worked out from nothing (`deriveGoalStatus(tracker,
 * null)`: indeterminate), never from the public values alone. `partsState`
 * is `{ read, reachable }` (trackerStore#getPartsState); absent, the parts
 * count as not read yet and reachable, so a caller that doesn't say waits
 * rather than guesses.
 *
 * @param {object} tracker
 * @param {Array} [entries]  the store's rows for it (joined with their parts)
 * @param {{ read?: boolean, reachable?: boolean }} [partsState]
 */
export function goalPartsHold(tracker, entries, partsState = undefined) {
  if (!Array.isArray(entries) || !entries.length) return null
  if (!goalReadsPrivate(tracker)) return null
  return privatePartsHold(tracker, entries, partsState || undefined)
}

/**
 * The project's steps, each with `{ done, linked, goalStatus, broken,
 * indeterminate }` resolved. A linked step is done when its tracker's goal is
 * met; broken when that tracker is missing or has no goal (with its data
 * loaded); indeterminate while the goal engine cannot tell yet, and while
 * its goal waits for private parts (`goalPartsHold`), when it also carries
 * `held` ('loading' | 'unavailable'; absent otherwise).
 *
 * @param {object} project  a project tracker record
 * @param {Array} trackers  every tracker the linked steps may point at
 * @param {object} entriesByTracker  `{ [trackerUri]: Entry[] }`
 * @param {Date} [now]
 * @param {{ partsState?: { read?: boolean, reachable?: boolean } }} [opts]
 */
export function resolveMilestones(project, trackers = [], entriesByTracker = {}, now = undefined, { partsState } = {}) {
  const ms = project?.value?.milestones || []
  // `now` (optional) is the moment a linked goal is judged at; absent, the goal engine's own clock.
  const opts = now ? { now } : undefined
  return ms.map((m) => {
    if (!m.trackerUri) {
      return { ...m, done: !!m.done, linked: false, goalStatus: null, broken: false, indeterminate: false }
    }
    const linkedTracker = (trackers || []).find((t) => t.uri === m.trackerUri)
    if (!linkedTracker) {
      return { ...m, done: false, linked: true, goalStatus: null, broken: true, indeterminate: false }
    }
    const entries = entriesByTracker?.[m.trackerUri]
    const held = goalPartsHold(linkedTracker, entries, partsState)
    const goalStatus = deriveGoalStatus(linkedTracker, held ? null : entries, opts)
    const indeterminate = !!goalStatus?.indeterminate
    const met = goalStatus?.met === true
    const broken = !indeterminate && goalStatus?.met == null
    const row = { ...m, done: met, linked: true, goalStatus, broken, indeterminate }
    if (held) row.held = held
    return row
  })
}

/**
 * A project's steps in the order they are drawn: by `order`, a step without
 * one at its place in the array, ties by the array. The one order every
 * reader (the page, the head, the next step) and every move in the store
 * (trackerStore.moveMilestone, moveMilestoneTo, reorderMilestones) uses, so
 * "move up" moves the step you see above. Returns a new array of the same
 * objects.
 *
 * @param {Array} milestones  the stored (or resolved) steps
 */
export function stepsInOrder(milestones = []) {
  return (milestones || [])
    .map((m, i) => ({ m, i, r: stepRank(m, i) }))
    .sort((a, b) => a.r - b.r || a.i - b.i)
    .map((x) => x.m)
}
const stepRank = (m, i) => (Number.isFinite(Number(m?.order)) && m?.order !== null && m?.order !== '' ? Number(m.order) : i)

/**
 * The `order` of a step added after the last one drawn: one more than the
 * highest there (how many there are, while they are numbered by their places).
 *
 * @param {Array} milestones  the stored steps
 */
export function nextStepOrder(milestones = []) {
  return (milestones || []).reduce((n, m, i) => Math.max(n, Math.min(Math.floor(stepRank(m, i)) + 1, Number.MAX_SAFE_INTEGER)), 0)
}

// Callers that left out the trackers, warned once each (see projectSteps).
const warnedNoCtx = new Set()

/**
 * Does reading `project` need the trackers and entries its linked steps point
 * at? True when it has a linked step and `ctx` carries no `trackers` list.
 * Warns once per `where` (the caller's name) when so: without them a linked
 * step reads as not done, and one screen would count it two ways.
 *
 * @param {object} project
 * @param {{ trackers?: Array, entriesByTracker?: object } | undefined} ctx
 * @param {string} [where]
 */
export function missingLinkCtx(project, ctx, where = 'project') {
  const linked = (project?.value?.milestones || []).some((m) => m?.trackerUri)
  const missing = linked && !(ctx && Array.isArray(ctx.trackers))
  if (missing && !warnedNoCtx.has(where)) {
    warnedNoCtx.add(where)
    if (typeof console !== 'undefined') {
      console.warn(`${where}: a project with linked steps needs { trackers, entriesByTracker }; its linked steps read as not done`)
    }
  }
  return missing
}

/**
 * A project's steps counted `{ done, total }`, linked steps resolved through
 * `resolveMilestones` from `ctx = { trackers, entriesByTracker, partsState? }`.
 * Every reader of a project's progress (the readings, the ledger, settings)
 * counts through here, so a head, a row and a "Project complete" agree.
 * Without ctx a linked step reads as not done, with a warning
 * (`missingLinkCtx`); a step whose goal waits for private parts is not done.
 *
 * @param {object} project
 * @param {{ trackers?: Array, entriesByTracker?: object, partsState?: object }} ctx
 * @param {string} [where]  the caller's name, for the warning
 */
export function projectSteps(project, ctx, where = 'projectSteps') {
  missingLinkCtx(project, ctx, where)
  const rows = resolveMilestones(project, ctx?.trackers || [], ctx?.entriesByTracker || {}, undefined, { partsState: ctx?.partsState })
  return { done: rows.filter((m) => m.done).length, total: rows.length }
}

/**
 * Weighted completion `{ percent: 0..1, indeterminate, done, total }`. An
 * indeterminate step (a held one too) stays in the denominator and out of
 * the numerator, and makes the whole reading indeterminate (never a false
 * 100%). `opts.partsState` as for `resolveMilestones`.
 */
export function projectProgress(project, trackers = [], entriesByTracker = {}, { partsState } = {}) {
  const rows = resolveMilestones(project, trackers, entriesByTracker, undefined, { partsState })
  if (!rows.length) return { percent: 0, indeterminate: false, done: 0, total: 0 }
  let num = 0
  let den = 0
  let anyIndeterminate = false
  for (const r of rows) {
    const w = Number(r.weight) > 0 ? Number(r.weight) : 1
    den += w
    if (r.indeterminate) {
      anyIndeterminate = true
      continue
    }
    if (r.done) num += w
  }
  return { percent: den ? num / den : 0, indeterminate: anyIndeterminate, done: num, total: den }
}

/**
 * The note a linked step prints under its name, read and never stored:
 * "Linked to Run, 14.1 of 20 km", or why it cannot say. '' for a manual step.
 *
 * @param {object} m  a step from `resolveMilestones`
 * @param {Array} trackers
 */
export function linkedNote(m, trackers = []) {
  if (!m?.linked) return ''
  const linked = (trackers || []).find((t) => t.uri === m.trackerUri)
  if (!linked) return 'Linked, but that tracker is gone'
  // Its goal reads a column kept in your private space (goalPartsHold).
  if (m.held === 'unavailable') return `Linked to ${linked.value?.name || 'a tracker'}, kept in your private space, which isn’t available here`
  if (m.indeterminate) return 'Linked, still loading'
  if (m.broken) return 'Linked, but that tracker has no goal'
  const label = m.goalStatus?.label
  return `Linked to ${linked.value?.name || 'a tracker'}${label ? `, ${label}` : ''}`
}

/**
 * The span a project's month ruler covers: its start date, else its earliest
 * step date (done or due), else now; to its target date, else its latest
 * step date, else 30 days from now. `{ start: Date, end: Date }`.
 */
export function projectSpan(project, now = new Date()) {
  const v = project?.value || {}
  const dates = (v.milestones || [])
    .map((m) => m.doneAt || m.dueDate)
    .filter(Boolean)
    .sort()
  const start = v.startDate || dates[0] || now.toISOString()
  const end = v.targetDate || dates[dates.length - 1] || new Date(now.getTime() + 30 * 864e5).toISOString()
  return { start: new Date(start), end: new Date(end) }
}
