// A project's steps (pure): what a project's page, its settings and New
// tracker's project step read and change (plan P6.5; data-map §2.12, §6.6).
//
//   - the steps in order with their linked state worked out ("Linked to Run,
//     14.1 of 20 km"; a link to a tracker that is gone or has no goal is
//     broken), and the line each one prints;
//   - the trackers a step can be linked to: a goal, not archived, not a
//     project, kept where the project is kept (the leak rule, data-map §2.20);
//   - the draft edits the settings page and New tracker make before one Save
//     (add, rename, remove and put back, move, link and unlink);
//   - the finish-by line and the pace.
//
// A linked step never carries `done` (its completion is the linked tracker's
// goal, derived, never stored); every edit here keeps that so.

import { hasActiveGoal, substrateOf } from '../constants/kinds.js'
import { spaceOfUri } from './spaceUri.js'
import { resolveMilestones, linkedNote, projectProgress, stepsInOrder } from './project.js'
import { goalRowWords } from './trackerPage.js'
import { runOut } from './goalText.js'
import { projectPace } from './pace.js'
import { dayKey, isoToDate, shortDate } from './dates.js'
import { clampText } from './trackerDraft.js'

/** Steps a project holds at most. */
export const MAX_STEPS = 100
/** A step's title at most (the lexicon's): 200 graphemes, and 400 bytes. */
export const STEP_TITLE_MAX = 200
export const STEP_TITLE_MAX_BYTES = 400

/**
 * A step's title held to both of the lexicon's limits, trimmed: 200
 * graphemes and 400 UTF-8 bytes (about 133 CJK characters), cut on a
 * grapheme boundary. A title over either would make the PDS refuse the whole
 * project record.
 */
export function clampStepTitle(s) {
  return clampText(String(s ?? '').trim(), STEP_TITLE_MAX, STEP_TITLE_MAX_BYTES).trim()
}


/** Can a record kept in `dest` (a space URI or null) name `uri`? The store's own rule. */
export function canLinkFrom(dest, uri) {
  const target = spaceOfUri(uri)
  return !target || target === (dest || null)
}

/**
 * The trackers a step can be linked to, by name: a goal to meet, not
 * archived, not a project, kept in the same place as the project. `[{ uri,
 * name, goal, color, tracker }]`, `goal` in words ("20 km a week").
 *
 * @param {Array} trackers  the store's trackers
 * @param {{ projectUri?: string|null, space?: string|null }} [where]
 */
export function linkCandidates(trackers = [], { projectUri = null, space = null } = {}) {
  return (trackers || [])
    .filter((t) => t && t.uri !== projectUri && substrateOf(t) !== 'project' && !t.value?.archivedAt && hasActiveGoal(t) && canLinkFrom(space, t.uri))
    .map((t) => ({ uri: t.uri, name: t.value?.name || 'Untitled', goal: goalRowWords(t) || '', color: t.value?.color, tracker: t }))
    .sort((a, b) => a.name.localeCompare(b.name))
}

// The goal engine words a status "14.1 / 20 km" and "13 day streak"; a
// step's line reads it the way the rest of the app does.
function goalWords(label) {
  return String(label || '')
    .trim()
    .replace(/^(\S+) \/ (\S+)/, '$1 of $2')
    .replace(/\b(\d+) (day|week|month) streak\b/, '$1-$2 streak')
}

/**
 * A linked step's line: "Linked to Run · 14.1 of 20 km", "Done · linked to
 * Meditate · 13-day streak" once its goal is met (the check alone is not
 * enough to read it), or why the link is broken or still loading.
 */
export function linkedLine(m, trackers = []) {
  const linked = (trackers || []).find((t) => t.uri === m?.trackerUri)
  if (!m?.linked || !linked || m.indeterminate || m.broken) return linkedNote(m, trackers)
  const line = [`Linked to ${linked.value?.name || 'a tracker'}`, goalWords(m.goalStatus?.label)].filter(Boolean).join(' · ')
  return m.done ? `Done · ${line.charAt(0).toLowerCase()}${line.slice(1)}` : line
}

/**
 * The line a step prints under its title: a linked step's line (or why its
 * link is broken), else "Done 15 Oct", else "Due 27 Oct", else ''.
 */
export function stepNote(m, trackers = []) {
  if (m?.linked) return linkedLine(m, trackers)
  if (m?.done && m.doneAt) return `Done ${shortDate(isoToDate(m.doneAt))}`
  if (m?.dueDate) return `Due ${shortDate(isoToDate(m.dueDate))}`
  return ''
}

/**
 * A project's steps in order, each `{ ...milestone, done, linked, broken,
 * indeterminate, note, state }` with `state` 'done' | 'todo' | 'linked' |
 * 'broken', and the counts `{ done, total }` the head reads.
 *
 * @param {object} project
 * @param {{ trackers?: Array, entriesByTracker?: object }} ctx
 */
export function stepsModel(project, ctx = {}) {
  const trackers = ctx.trackers || []
  // The store's moves read the same order (utils/project.js#stepsInOrder).
  const rows = stepsInOrder(resolveMilestones(project, trackers, ctx.entriesByTracker || {}, ctx.now))
    .map((m) => ({
      ...m,
      note: stepNote(m, trackers),
      state: m.linked ? (m.broken ? 'broken' : m.done ? 'done' : 'linked') : m.done ? 'done' : 'todo',
    }))
  return { rows, done: rows.filter((m) => m.done).length, total: rows.length }
}

/** "5 of 9" (or '' with no steps). */
export function stepsMeta(model) {
  return model?.total ? `${model.done} of ${model.total}` : ''
}

/**
 * The finish-by row: `{ value, set }`, "28 Nov · 6 weeks left", or "Not set".
 *
 * @param {object} project
 * @param {Date} now
 */
export function finishByWords(project, now = new Date()) {
  const td = project?.value?.targetDate
  if (!td) return { value: 'Not set', set: false }
  const left = runOut(td, now)
  return { value: [shortDate(isoToDate(td)), left].filter(Boolean).join(' · '), set: true }
}

/**
 * The pace against the finish-by date, in words ('' without a start and a
 * finish, or once every step is done): "On pace for 28 Nov." or "Behind
 * the pace for 28 Nov." (the share done against the share of time gone),
 * and "Past 28 Nov, with steps to go." from the day after the finish-by day.
 */
export function paceLine(project, ctx = {}, now = new Date()) {
  const v = project?.value || {}
  if (!v.startDate || !v.targetDate) return ''
  const p = projectProgress(project, ctx.trackers || [], ctx.entriesByTracker || {})
  if (!p.total || p.indeterminate || p.percent >= 1) return ''
  const pace = projectPace({ startDate: v.startDate, targetDate: v.targetDate, actualPct: p.percent, today: now })
  if (!pace.hasPace) return ''
  const due = isoToDate(v.targetDate)
  const when = shortDate(due)
  // Counted in local days, as runOut is: the due day is not past until it ends.
  if (due && due < dayKey(now)) return `Past ${when}, with steps to go.`
  return pace.onPace ? `On pace for ${when}.` : `Behind the pace for ${when}.`
}

/* -------------------------------------------- the draft (settings, create) */

const clean = (s) => clampStepTitle(s)

/** Add a step at the end (a blank title is fine in a draft: it is named before saving). */
export function addStep(steps = [], { id, title = '', trackerUri } = {}) {
  if ((steps || []).length >= MAX_STEPS) return steps || []
  const row = { id, title: String(title ?? '') }
  if (trackerUri) row.trackerUri = trackerUri
  else row.done = false
  return [...(steps || []), row]
}

/** Rename one step (the raw words; trimmed when saved). */
export function renameStep(steps = [], id, title) {
  return (steps || []).map((m) => (m.id === id ? { ...m, title: clampText(String(title ?? ''), STEP_TITLE_MAX, STEP_TITLE_MAX_BYTES) } : m))
}

/** Remove one step: `{ steps, removed, index }`, so it can be put back. */
export function removeStep(steps = [], id) {
  const list = steps || []
  const index = list.findIndex((m) => m.id === id)
  if (index < 0) return { steps: list, removed: null, index: -1 }
  return { steps: list.filter((m) => m.id !== id), removed: list[index], index }
}

/** Put a removed step back where it was (or at the end), unless it is there already. */
export function restoreStep(steps = [], removed, index) {
  const list = steps || []
  if (!removed || list.some((m) => m.id === removed.id)) return list
  const at = Math.max(0, Math.min(list.length, Number.isFinite(index) && index >= 0 ? index : list.length))
  return [...list.slice(0, at), removed, ...list.slice(at)]
}

/** Move one step up (-1) or down (+1); unchanged at an end. */
export function moveStep(steps = [], id, dir) {
  const list = [...(steps || [])]
  const i = list.findIndex((m) => m.id === id)
  const j = i + dir
  if (i < 0 || j < 0 || j >= list.length) return list
  ;[list[i], list[j]] = [list[j], list[i]]
  return list
}

/**
 * Link one step to a tracker (it finishes when that goal is met, so it loses
 * any `done` it had), or unlink it with '' (a step you tick, not done).
 */
export function linkStep(steps = [], id, trackerUri) {
  return (steps || []).map((m) => {
    if (m.id !== id) return m
    if (trackerUri) {
      const { done, doneAt, ...keep } = m
      return { ...keep, trackerUri, title: clean(keep.title) ? keep.title : '' }
    }
    // `trackerUri: null` (not a missing key) tells a settings Save to unlink
    // the stored step (trackerForm.mergeMilestones).
    return { ...m, trackerUri: null, done: false }
  })
}

/**
 * A linked step's title when it has none: the linked tracker's goal, worded
 * ("Run 20 km a week"), so a step never saves as "Milestone".
 */
export function linkedTitle(candidate) {
  if (!candidate) return ''
  return [candidate.name, candidate.goal ? candidate.goal.charAt(0).toLowerCase() + candidate.goal.slice(1) : ''].filter(Boolean).join(' ')
}

/** Is a step's title blank where it would save as a placeholder? (A linked step may be blank.) */
export function untitled(m) {
  return !clean(m?.title) && !m?.trackerUri
}
