// The tracker form (pure): what New tracker and a tracker's settings share.
//
// New tracker (D7 to D10, DD4) and the settings page (P4.5) edit the same
// thing, a `trackerDraft.js` draft, with the same editors. This module holds
// the rules around that draft that are not about serializing it (that is
// `trackerDraft.buildFields`, the one producer of tracker fields):
//
//   - the kinds New tracker offers, in plain words (spec §2.6: substrates and
//     input methods are code words and never appear in the UI), and how
//     picking one shapes the draft;
//   - the four steps, what each one shows once it is done, and what stops Next;
//   - the ideas search (D7 "Or search ideas: water, sleep, guitar") over the
//     onboarding presets;
//   - the live preview's model (DD4 "How it will look"), and the question a
//     check-in asks when the tracker has no prompt of its own;
//   - a goal in one line for its card (D9 "20 km a week, in total"), the
//     goal a kind starts on, and rescaling a goal when the precision changes;
//   - settings: a stored tracker back into a draft (read again, its column
//     rows keep their ids), what is fixed once you log (spec §7), the
//     `updateTracker` patch an edited draft makes, and the tracker that
//     patch would leave (the settings preview reads it);
//   - who can see it, in the three words (spec §7), and check-in membership.

import { INPUT_METHODS, substrateOf } from '../constants/kinds.js'
import { toDraftRoundFields } from '../constants/gamePresets.js'
import { formatDurationPadded } from './duration.js'
import { formatNum } from './format.js'
import { fromStored, toStored } from './scale.js'
import { labelOf } from './labels.js'
import { isoToDate } from './dates.js'
import { connectionBlocker, recordsWords, sourceOf } from './connectionForm.js'
import { groupKindOf, sameRepo } from './spaceUri.js'
import { fieldsToRows, isValidExpr, numericFieldKeys, rollupsToRows, serializeFields, serializeRollups, slug } from './dataset.js'
import {
  EMPTY_DRAFT,
  applyPreset,
  blockerFor,
  buildFields,
  clampText,
  cleanRating,
  deserializePresets,
  draftFromPreset,
  presetFor,
  withConnection,
  withDefaultGoal,
} from './trackerDraft.js'
import { goalScaleOf } from './trackerSettings.js'
import { paceFor } from './kept.js'
import { generateRkey } from './tid.js'
import { questionFor as cardQuestion } from './checkinFlow.js'

const clamp6 = (n) => Math.max(0, Math.min(6, Math.trunc(Number(n) || 0)))

/* ==========================================================================
   Kinds
   ========================================================================== */

/**
 * What New tracker offers, in the words D7 draws. `presetId` is the
 * `trackerDraft` preset a pick applies; `icon` is a key of `ui/icons.jsx`.
 * The substrate and input method stay behind the words.
 */
export const KINDS = [
  { id: 'yesno', title: 'Yes or no', sub: 'Meditated, vitamins', icon: 'yesNo', presetId: 'yesno' },
  { id: 'count', title: 'A count', sub: 'Glasses of water, pages', icon: 'count', presetId: 'counter' },
  { id: 'amount', title: 'An amount', sub: 'Km run, kg, money', icon: 'amount', presetId: 'measurement' },
  { id: 'rating', title: 'A rating', sub: 'Mood, energy, pain', icon: 'rating', presetId: 'rating' },
  { id: 'time', title: 'Time spent', sub: 'Sleep, practice, a clock', icon: 'time', presetId: 'stopwatch' },
  { id: 'notes', title: 'Notes', sub: 'A garden log, a journal', icon: 'notes', presetId: 'note' },
  { id: 'form', title: 'A form', sub: 'Workouts, meals', icon: 'form', presetId: 'multifield' },
  { id: 'project', title: 'A project', sub: 'Steps to a finish line', icon: 'project', presetId: 'project' },
  { id: 'game', title: 'A game', sub: 'Darts, tennis, golf', icon: 'trophy', presetId: 'game' },
]

/** Auto-tracking: a number tracker that counts records from another app (D7). */
export const AUTO_KIND = {
  id: 'auto',
  title: 'From another app',
  sub: 'Logs itself from Bluesky posts or teal.fm plays',
  icon: 'plug',
}

const KIND_BY_ID = Object.fromEntries([...KINDS, AUTO_KIND].map((k) => [k.id, k]))

/** A kind by id, or null. */
export function kindById(id) {
  return KIND_BY_ID[id] || null
}

/** Which kind a draft (or a stored tracker's draft) is: a KINDS id, 'auto', or null. */
export function kindOf(draft) {
  if (!draft?.substrate) return null
  const { substrate, inputMethod } = draft
  if (substrate === 'number') {
    if (draft.connection) return 'auto'
    if (inputMethod === 'toggle') return 'yesno'
    if (inputMethod === 'counter') return 'count'
    if (inputMethod === 'rating') return 'rating'
    return 'amount'
  }
  if (substrate === 'time') return 'time'
  if (substrate === 'list') return 'notes'
  if (substrate === 'dataset') return 'form'
  if (substrate === 'project') return 'project'
  if (substrate === 'game') return 'game'
  return null
}

// A form starts with one column to fill in, a project with one step, and a
// game's columns become editor rows (the catalogue's defaults are stored-shape).
function seedConfig(d) {
  const c = { ...(d.config || {}) }
  if (d.substrate === 'dataset' && !(c.fields || []).length) c.fields = [blankField()]
  if (d.substrate === 'game') c.roundFields = toDraftRoundFields(c.roundFields || [])
  if (d.substrate === 'project' && !(c.milestones || []).length) c.milestones = [{ id: generateRkey(), title: '' }]
  return { ...d, config: c }
}

function blankField() {
  return {
    id: generateRkey(),
    key: '',
    label: '',
    type: 'number',
    unit: '',
    scale: 0,
    rating: { min: 1, max: 5, labels: [] },
    vocabulary: [],
    required: false,
  }
}

/**
 * Pick a kind. Picking the kind already chosen keeps the draft as it is, so
 * coming back to step 1 never loses what was typed; another kind re-seeds the
 * per-kind settings and drops a goal or a connection tuned for the old one,
 * keeping the name, colour and question.
 */
export function pickKind(draft, kindId) {
  const d = draft || EMPTY_DRAFT
  if (kindOf(d) === kindId) return d
  if (kindId === 'auto') {
    // Counting records is an amount a day, whatever the draft was before.
    const base = d.substrate === 'number' && d.inputMethod === 'value' ? d : applyPreset(d, presetFor('number', 'value'))
    return withConnection(base)
  }
  const kind = KIND_BY_ID[kindId]
  if (!kind) return d
  const preset = presetById(kind.presetId)
  return preset ? seedConfig(applyPreset(d, preset)) : d
}

function presetById(id) {
  const pairs = {
    yesno: ['number', 'toggle'],
    counter: ['number', 'counter'],
    measurement: ['number', 'value'],
    rating: ['number', 'rating'],
    stopwatch: ['time', 'clock'],
    note: ['list', 'note'],
    multifield: ['dataset', 'form'],
    project: ['project', null],
    game: ['game', 'scorecard'],
  }
  const p = pairs[id]
  return p ? presetFor(p[0], p[1]) : null
}

/** How a list is written, in words (the Notes kind's three inputs). */
export const NOTE_STYLES = [
  { value: 'note', label: 'A line' },
  { value: 'composer', label: 'A page' },
  { value: 'choice', label: 'Pick a word' },
]

/** Switch a list between a line, a page and a word, keeping its choices. */
export function setNoteStyle(draft, method) {
  if (draft?.substrate !== 'list' || !INPUT_METHODS.list.includes(method)) return draft
  const config = { ...(draft.config || {}) }
  if (method === 'choice' && !config.vocabulary) config.vocabulary = []
  return { ...draft, inputMethod: method, presetId: presetFor('list', method)?.id || draft.presetId, config }
}

/** The four number inputs, in words, for a tracker's settings ("How it's logged"). */
export const NUMBER_INPUTS = [
  { value: 'toggle', label: 'Yes or no' },
  { value: 'counter', label: 'A count' },
  { value: 'value', label: 'An amount' },
  { value: 'rating', label: 'A rating' },
]

/** "How it's logged" in words, for a read-only settings row. */
export function inputWords(draft) {
  const k = kindOf(draft)
  if (k === 'notes') return NOTE_STYLES.find((s) => s.value === draft.inputMethod)?.label || 'A line'
  if (k === 'auto') return 'Counted from another app'
  return KIND_BY_ID[k]?.title || 'A tracker'
}

/* ==========================================================================
   Precision
   ========================================================================== */

/** "How precise" as D8 draws it: 5 | 5.2 | 5.25 (scale 0, 1, 2). */
export function precisionOptions(current = 0) {
  const opts = [
    { value: 0, label: '5' },
    { value: 1, label: '5.2' },
    { value: 2, label: '5.25' },
  ]
  const s = clamp6(current)
  if (s > 2) opts.push({ value: s, label: (5.25).toFixed(s) })
  return opts
}

/**
 * Change an amount's precision: the quick picks are real-valued strings in
 * the draft, so they stay as typed; a goal is stored scaled, so it is
 * rescaled to read the same figure at the new precision.
 */
export function setPrecision(draft, scale) {
  const from = clamp6(draft?.config?.scale)
  const to = clamp6(scale)
  if (from === to) return draft
  const goal = draft.goal ? rescaleGoal(draft.goal, from, to) : draft.goal
  return { ...draft, goal, config: { ...(draft.config || {}), scale: to } }
}

/** A goal's scaled figures read at `from` decimals, written at `to`. */
export function rescaleGoal(goal, from, to) {
  if (!goal || from === to) return goal
  const out = { ...goal }
  for (const k of ['targetValue', 'min', 'max', 'startValue']) {
    if (out[k] != null && Number.isFinite(Number(out[k]))) out[k] = toStored(fromStored(Number(out[k]), from), to)
  }
  return out
}

/* ==========================================================================
   What stops Next, and the steps
   ========================================================================== */

/**
 * What stops the tracker being created, in words for the button ('' when
 * nothing does): `trackerDraft.blockerFor`, plus what the editors here can
 * leave half done (a rating whose top is not above its bottom, a connection
 * with nothing to count).
 */
export function createBlocker(d) {
  // From another app: where it counts from comes first on its step (choosing
  // one names it), so it is asked before the name, in the form's own words.
  if (kindOf(d) === 'auto') {
    const why = connectionBlocker(d.connection || {})
    if (why) return `${why} to continue`
  }
  const base = blockerFor(d)
  if (base) return base
  if (d?.substrate === 'number' && d.inputMethod === 'rating') {
    const r = d.config?.rating
    if (r && !cleanRating(r)) return 'Make the top of the range higher than the bottom'
  }
  if (d?.substrate === 'dataset') {
    const rows = d.config?.fields || []
    const keys = numericFieldKeys(rows)
    // A total that no longer works out would be dropped without a word.
    for (const r of d.config?.rollups || []) {
      const label = String(r.label || '').trim()
      const expr = String(r.expr || '').trim()
      if (!label && !expr) continue
      if (!expr || !isValidExpr(expr, keys)) return `Fix how ${label || 'the total'} is worked out, or remove it`
    }
    // A goal bound to a column or a total that is gone measures nothing.
    const g = d.goal
    if (g?.type && (g.basis === 'field' || g.basis === 'rollup')) {
      const live = g.basis === 'field' ? keys : (serializeRollups(d.config?.rollups || [], keys) || []).map((r) => r.key)
      if (!live.includes(g.key)) return 'Choose what the goal measures'
    }
  }
  return ''
}

/**
 * What stops Save on a tracker's settings ('' when nothing): the create
 * rules, worded for saving, and a column that holds data left without a
 * name (a blank name would delete it, and what it holds with it).
 *
 * @param {object} d  the edited draft
 * @param {{ storedKeys?: Set<string> }} [ctx]  the keys of the stored columns
 */
export function settingsBlocker(d, { storedKeys = new Set() } = {}) {
  if (!String(d?.name || '').trim()) return 'Name it to save'
  // The cause first: a blank name would delete the column (and break what
  // is worked out from it).
  const rows = d?.substrate === 'dataset' ? d.config?.fields || [] : d?.substrate === 'game' ? d.config?.roundFields || [] : []
  if (rows.some((r) => r.key && storedKeys.has(r.key) && !String(r.label || '').trim())) return 'Name every column that holds data'
  return createBlocker(d).replace(/ to continue$/, ' to save')
}

/**
 * The stored columns and totals a settings Save would remove (their names),
 * so the page can say so before it writes. A total goes when it is removed
 * or when a column it is worked out from goes.
 */
export function removedParts(tracker, draft) {
  const v = tracker?.value || {}
  if (draft?.substrate === 'game') {
    // A game's score columns: matches scored in a removed one keep it, but it shows nowhere.
    const keys = new Set(serializeFields(draft.config?.roundFields || []).map((f) => f.key))
    return { columns: (v.roundFields || []).filter((f) => f?.key && !keys.has(f.key)).map((f) => f.label || f.key), totals: [] }
  }
  if (draft?.substrate !== 'dataset') return { columns: [], totals: [] }
  const rows = draft.config?.fields || []
  const keys = new Set(serializeFields(rows).map((f) => f.key))
  const totals = new Set((serializeRollups(draft.config?.rollups || [], numericFieldKeys(rows)) || []).map((r) => r.key))
  return {
    columns: (v.fields || []).filter((f) => !keys.has(f.key)).map((f) => f.label || f.key),
    totals: (v.rollups || []).filter((r) => !totals.has(r.key)).map((r) => r.label || r.key),
  }
}

const IDENT = /[A-Za-z_][A-Za-z0-9_]*/g

/**
 * New columns for a form, keeping what points at them: a new column's key
 * follows its name, so when one is renamed the totals worked out from it and
 * a goal bound to it follow the new key (a stored column keeps its key).
 */
export function setColumns(draft, rows) {
  const before = new Map((draft?.config?.fields || []).filter((r) => r.id).map((r) => [r.id, (r.key || '').trim() || slug(r.label)]))
  const moved = new Map()
  for (const r of rows || []) {
    const was = before.get(r.id)
    const now = (r.key || '').trim() || slug(r.label)
    if (was && now && was !== now) moved.set(was, now)
  }
  let config = { ...(draft?.config || {}), fields: rows }
  let goal = draft?.goal || null
  if (moved.size) {
    if (Array.isArray(config.rollups)) {
      config.rollups = config.rollups.map((r) => ({ ...r, expr: String(r.expr || '').replace(IDENT, (w) => moved.get(w) || w) }))
    }
    if (goal?.basis === 'field' && moved.has(goal.key)) goal = { ...goal, key: moved.get(goal.key) }
  }
  return { ...draft, config, goal }
}

/** New totals for a form; a goal bound to a renamed new total follows its key. */
export function setTotals(draft, rows) {
  const before = new Map((draft?.config?.rollups || []).filter((r) => r.id).map((r) => [r.id, (r.key || '').trim() || slug(r.label)]))
  let goal = draft?.goal || null
  if (goal?.basis === 'rollup') {
    for (const r of rows || []) {
      const was = before.get(r.id)
      const now = (r.key || '').trim() || slug(r.label)
      if (was && was === goal.key && now && now !== was) goal = { ...goal, key: now }
    }
  }
  return { ...draft, config: { ...(draft?.config || {}), rollups: rows }, goal }
}

/**
 * A yes or no's direction (create): something to do or to stop. It is not
 * stored; it seeds the habit goal, so a goal still at the other direction's
 * default (or none yet) moves with it: a daily streak to do, a daily limit
 * of 0 to stop.
 */
export function setPolarity(draft, polarity) {
  const p = polarity === 'bad' ? 'bad' : 'good'
  const d = { ...draft, config: { ...(draft?.config || {}), polarity: p } }
  const defaults = ['good', 'bad'].map((x) => withDefaultGoal({ ...draft, goal: null, config: { ...(draft?.config || {}), polarity: x } }).goal)
  if (!draft?.goal || defaults.some((g) => g && sameValue(g, draft.goal))) return withDefaultGoal({ ...d, goal: null })
  return d
}

/** A copy's name: "Run copy", held to the lexicon's 100 graphemes (200 bytes). */
export function copyName(name) {
  const base = String(name || '').trim() || 'Tracker'
  return `${clampText(base, 95, 195).trimEnd()} copy`
}

/**
 * The folders a tracker can be filed in: the account's own folders in the
 * same repo, never a group's descriptor folder (it is a space's name, not a
 * folder). A tracker in a space has none (a public folder must never list a
 * space tracker); New tracker passes `inSpace`.
 */
export function folderChoices(folders, { tracker = null, inSpace = false } = {}) {
  if (inSpace || tracker?.space) return []
  return (folders || []).filter((f) => f?.uri && !f.space && sameRepo(f, tracker || { space: null }))
}

/** The four steps (DD4's StepList; the FocusBar's "2 of 4" on a phone). */
export const STEPS = [
  { id: 'kind', path: '', title: 'What kind', hint: '' },
  { id: 'details', path: 'details', title: 'Details', hint: '' },
  { id: 'goal', path: 'goal', title: 'Goal', hint: 'Optional' },
  { id: 'who', path: 'who', title: 'When and who', hint: 'Check-in and sharing' },
]

/** The one page with every setting (D-15). */
export const ONE_PAGE = 'all'

/** The step a `/trackers/new/<rest>` path is on: a STEPS id, 'all', or null for an unknown path. */
export function stepForPath(rest) {
  const r = String(rest || '').replace(/^\/+|\/+$/g, '')
  if (r === ONE_PAGE) return ONE_PAGE
  const st = STEPS.find((x) => x.path === r)
  return st ? st.id : null
}

/** The path under `/trackers/new` for a step id ('' for the first). */
export function pathForStep(id) {
  if (id === ONE_PAGE) return ONE_PAGE
  return STEPS.find((x) => x.id === id)?.path ?? ''
}

/** What stops a step's Next ('' when nothing). The goal and the last step never block. */
export function stepBlocker(stepId, d) {
  if (stepId === 'kind') return d?.substrate ? '' : 'Pick a kind to continue'
  if (stepId === 'details') return createBlocker(d)
  return ''
}

/**
 * The furthest step a draft may open: the first one whose Next is blocked,
 * so a cold link to "/trackers/new/goal" with no kind chosen starts at the
 * beginning instead of on a page with nothing to show.
 */
export function reachableStep(stepId, d) {
  const want = STEPS.findIndex((x) => x.id === stepId)
  if (want < 0) return 'kind'
  for (let i = 0; i < want; i++) if (stepBlocker(STEPS[i].id, d)) return STEPS[i].id
  return stepId
}

/**
 * The words under a done step ("An amount", "Run", "20 km a week, in total",
 * "Off your profile"). `space` is where the who step put it, by kind
 * (NewTracker.jsx: 'personal', 'own' or 'hosted'; a space URI reads by its
 * kind too), null outside a space: Who can see it's reading (spec §7), "A
 * private space" for your own and "A private group" for a group of either
 * kind (New tracker offers only groups that keep it private:
 * spaceStore#writableGroups).
 */
export function stepValue(stepId, d, { visibility, space } = {}) {
  if (stepId === 'kind') return kindById(kindOf(d))?.title || ''
  if (stepId === 'details') return (d?.name || '').trim()
  if (stepId === 'goal') return d?.goal?.type ? goalLineFor(d.goal, shapeOf(d)) : 'No goal'
  if (stepId === 'who') return space ? whoSpaceWords(space) : VISIBILITY[visibility || d?.visibility || 'unlisted']?.title || ''
  return ''
}
// The who step's reading for a tracker in a space (stepValue).
const whoSpaceWords = (space) => (space === 'own' || space === 'hosted' || groupKindOf(space) ? 'A private group' : VISIBILITY.space.title)

/* ==========================================================================
   Ideas (the onboarding presets, searched by name)
   ========================================================================== */

const norm = (s) =>
  String(s || '')
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[̀-ͯ]/g, '')

/**
 * Presets matching a typed idea ("water", "sleep", "guitar"), best first:
 * a name that starts with the word, then one that contains it, then a match
 * in its unit, blurb or categories. Each preset appears once.
 *
 * @param {string} query
 * @param {Record<string, object>|object[]} presets  `onboardingPresets.PRESETS`
 * @returns {object[]} presets (at most `limit`)
 */
export function searchIdeas(query, presets, limit = 6) {
  const q = norm(query).trim()
  if (q.length < 2) return []
  const list = Array.isArray(presets) ? presets : Object.values(presets || {})
  const seen = new Set()
  const scored = []
  for (const p of list) {
    if (!p?.name || !p.substrate) continue
    const name = norm(p.name)
    if (seen.has(name)) continue
    const words = name.split(/[^a-z0-9]+/)
    let score = 0
    if (name.startsWith(q)) score = 4
    else if (words.some((w) => w.startsWith(q))) score = 3
    else if (name.includes(q)) score = 2
    else {
      const rest = norm([p.unit, p.blurb, p.description, ...(p.categories || []), ...(p.vocabulary || [])].filter(Boolean).join(' '))
      if (rest.includes(q)) score = 1
    }
    if (!score) continue
    seen.add(name)
    scored.push({ p, score })
  }
  scored.sort((a, b) => b.score - a.score || a.p.name.length - b.p.name.length || a.p.name.localeCompare(b.p.name))
  return scored.slice(0, limit).map((x) => x.p)
}

/** An idea → a draft to carry on from (its name, colour, settings and goal). */
export function draftFromIdea(preset, { now = new Date() } = {}) {
  const d = draftFromPreset(preset, { now })
  return d ? seedConfig(d) : null
}

/** "An amount · km": what an idea is, in the kinds' words, for its row. */
export function ideaWords(preset) {
  const d = draftFromPreset(preset)
  if (!d) return ''
  const kind = kindById(kindOf(d))?.title || ''
  const unit = (d.config?.unit || '').trim()
  return unit ? `${kind} · ${unit}` : kind
}

/* ==========================================================================
   The shape the editors and the preview read
   ========================================================================== */

/**
 * What a draft serializes to, as the goal editor and the preview read it:
 * `{ substrate, inputMethod, name, unit, scale, rating, fields, rollups,
 * presets, categories, vocabulary, milestones, connection }` (stored shapes,
 * scaled presets).
 */
export function shapeOf(d) {
  if (!d?.substrate) return { substrate: null }
  const v = buildFields(d)
  return {
    substrate: d.substrate,
    inputMethod: d.substrate === 'dataset' ? 'form' : d.inputMethod || null,
    name: v.name || '',
    unit: v.unit || '',
    scale: v.scale || 0,
    rating: v.rating || (d.inputMethod === 'rating' ? { min: 1, max: 5 } : null),
    fields: v.fields || v.roundFields || [],
    rollups: v.rollups || [],
    presets: v.presets || [],
    categories: v.categories || [],
    vocabulary: v.vocabulary || [],
    milestones: v.milestones || [],
    connection: v.connection || null,
    step: v.entry?.step || 1,
  }
}

/**
 * The question a check-in asks when the tracker has no prompt of its own
 * ("How far did you run?" is typed; this is the stand-in from the name), in
 * the check-in card's own words (`checkinFlow.questionFor`), so the preview
 * says what the card will.
 */
export function questionFor(shape) {
  const value = {
    name: (shape?.name || '').trim() || 'It',
    unit: shape?.unit || '',
    inputMethod: shape?.inputMethod || undefined,
    vocabulary: shape?.vocabulary || [],
  }
  return cardQuestion({ substrate: shape?.substrate, value })
}

const zero = (scale) => (0).toFixed(clamp6(scale))

/**
 * The live preview (DD4 "How it will look"): the card the check-in will show,
 * the row in your list and the tile on your board, as plain values.
 *
 * @returns {{ name, color, question, card: { kind, value?, unit?, picks?, words?, rows? },
 *   row: { subtitle, action }, tile: { value, unit, note?, chart, max?, steps?, done? } }}
 *   tile.max: a count's ring target, the day's (none: the tile draws bars)
 */
export function previewModel(d, { subtitle = 'No goal yet' } = {}) {
  const s = shapeOf(d)
  const name = s.name || 'Your tracker'
  const color = labelOf(d?.color) || 'grey'
  const question = (d?.prompt || '').trim() || questionFor({ ...s, name })
  const unit = s.unit
  const pickWords = (s.presets || []).slice(0, 2).map((p) => `${formatNum(fromStored(p.value, s.scale))}${unit ? ` ${unit}` : ''}`)
  let card = { kind: 'yesno' }
  let action = 'Log'
  let tile = { value: '0', unit: 'this week', chart: 'bars' }
  const k = kindOf(d)
  if (k === 'yesno') {
    card = { kind: 'yesno' }
    action = 'Done'
    tile = { value: '0', unit: 'days in a row', chart: 'boxes' }
  } else if (k === 'count') {
    card = { kind: 'count', value: '0', unit, picks: pickWords }
    action = `+${s.step || 1}`
    // The board's rule (boardTiles.tileModel): a ring against the day's
    // target when the goal sets one, else the week's bars.
    const target = paceFor({ substrate: 'number', value: { inputMethod: 'counter', scale: s.scale, goal: d.goal?.type ? d.goal : undefined } })
    tile = target
      ? { value: '0', unit: unit ? `${unit} today` : 'today', chart: 'ring', max: Math.round(target * 10) / 10 }
      : { value: '0', unit: unit ? `${unit} today` : 'today', chart: 'bars' }
  } else if (k === 'amount' || k === 'auto') {
    card = k === 'auto' ? { kind: 'auto', source: s.connection?.collection ? sourceOf(s.connection.collection).name : '' } : { kind: 'amount', value: zero(s.scale), unit, picks: pickWords }
    action = k === 'auto' ? '' : 'Log'
    // One that counts records has nothing to show until it is made and has
    // read them (the connection's own preview has the figures meanwhile).
    tile = k === 'auto' ? { value: '', unit: '', note: 'Fills in once it’s made', chart: 'bars' } : { value: zero(s.scale), unit: unit ? `${unit} this week` : 'this week', chart: 'bars' }
  } else if (k === 'rating') {
    const min = Number(s.rating?.min ?? 1)
    const max = Number(s.rating?.max ?? 5)
    const labels = s.rating?.labels || []
    const words = []
    for (let n = min; n <= max && words.length < 10; n++) words.push(labels[n - min] || String(n))
    card = { kind: 'rating', words }
    action = 'Rate'
    tile = { value: '–', unit: 'this week', chart: 'line' }
  } else if (k === 'time') {
    card = { kind: 'time', value: '0:00', picks: (s.categories || []).slice(0, 2) }
    action = 'Start'
    tile = { value: '0m', unit: 'this week', chart: 'bars' }
  } else if (k === 'notes') {
    card = d.inputMethod === 'choice' ? { kind: 'choice', picks: (s.vocabulary || []).slice(0, 3) } : { kind: 'note' }
    action = 'Log'
    tile = { value: '', unit: 'Nothing written yet', chart: 'quote' }
  } else if (k === 'form') {
    card = { kind: 'form', rows: (s.fields || []).slice(0, 4).map((f) => f.label) }
    action = 'Log'
    tile = { value: '0', unit: 'this week', chart: 'session' }
  } else if (k === 'game') {
    card = { kind: 'game', rows: (s.fields || []).slice(0, 3).map((f) => f.label) }
    action = 'Open'
    tile = { value: '0', unit: 'played', chart: 'none' }
  } else if (k === 'project') {
    const steps = draftSteps(d)
    const done = steps.filter((m) => m.done).length
    // What is next, not the first three: done steps are behind you.
    card = { kind: 'project', rows: steps.filter((m) => !m.done).slice(0, 3).map((m) => m.title) }
    action = 'Open'
    // No steps yet: the board's own empty tile (boardTiles.tileModel), no figure and no boxes.
    tile = steps.length ? { value: String(done), unit: `of ${steps.length} steps`, chart: 'steps', steps: steps.length, done } : { value: '', unit: '', note: 'No steps yet', chart: 'none' }
  }
  return { name, color, question, card, row: { subtitle, action }, tile }
}

/**
 * New tracker's board tile and list row for one that will log itself, from
 * its connection's preview (connectionForm.previewFacts), so "How it will
 * look" shows what it will count instead of a blank: today's figure, the
 * last seven days as bars, and the row's line ("2 posts today ·
 * automatic"). Without an import it starts counting today (the days before
 * arrive only with "Bring in past history"), so only today's bar is drawn
 * and the note says so. null with no facts yet, or nothing that counts
 * (the tile then says it fills in once it's made).
 *
 * @param {object|null} facts  previewFacts(...)
 * @param {{ connection?: object, unit?: string, importPast?: boolean }} [opts]
 * @returns {null | { value, unit, note, values: (number|null)[], subtitle, summary }}
 */
export function autoPreviewTile(facts, { connection = null, unit = '', importPast = false } = {}) {
  if (!facts || !facts.records || !facts.days) return null
  const metric = connection?.metric || 'count'
  const source = sourceOf(connection?.collection)
  const words = (n) => (metric === 'count' ? recordsWords(n, source) : `${formatNum(n)}${unit ? ` ${unit}` : ''}`)
  const today = Number(facts.today) || 0
  const last = (facts.last7 || []).length - 1
  const values = (facts.last7 || []).map((v, i) => (importPast || i === last ? (v == null ? null : Number(v) || 0) : null))
  const week = values.reduce((n, v) => n + (v || 0), 0)
  const todayWords = words(today)
  const unitWord = todayWords.replace(/^[\d,.\s]+/, '')
  return {
    value: formatNum(today),
    unit: unitWord,
    note: importPast ? `Today. ${words(week)} in the last 7 days` : 'Today, its first day',
    values,
    subtitle: `${todayWords} today · automatic`,
    summary: importPast ? `${todayWords} today, ${words(week)} in the last 7 days` : `${todayWords} today`,
  }
}

/** A project's line in your list: "9 steps", "5 of 9 steps done", "No steps yet" (its goal is its steps). */
// The draft's own step rows (serializing drops `done`), named ones only.
const draftSteps = (d) => (d?.config?.milestones || []).map((m) => ({ ...m, title: String(m.title || '').trim() })).filter((m) => m.title)

export function projectStepsWords(d) {
  const steps = draftSteps(d)
  if (!steps.length) return 'No steps yet'
  const done = steps.filter((m) => m.done).length
  return done ? `${done} of ${steps.length} steps done` : `${steps.length} ${steps.length === 1 ? 'step' : 'steps'}`
}

/* ==========================================================================
   Goals
   ========================================================================== */

const PERIOD_A = { day: 'a day', week: 'a week', month: 'a month', year: 'a year', daily: 'a day', weekly: 'a week', monthly: 'a month', yearly: 'a year' }

/**
 * A goal in one line, for the chosen card (D9 "20 km a week, in total") and
 * the step list: "Every day", "3 times a week", "20 km a week, in total",
 * "8 hrs a day on average", "71.5 kg, the latest one", "8 glasses a day"
 * (a count's latest), "100 km in all", "7 to 9 hrs", "Under 2 a day",
 * "10 entries in all". '' without a goal.
 *
 * @param {object} goal  a stored #goal (scaled figures)
 * @param {{ substrate, scale?, unit?, fields? }} shape
 */
export function goalLineFor(goal, shape = {}) {
  if (!goal?.type) return ''
  const time = shape.substrate === 'time'
  const scale = shape.substrate === 'dataset' ? goalScaleOf({ fields: shape.fields }, goal) : goal.basis === 'count' ? 0 : shape.scale || 0
  let unit = time ? '' : shape.unit || ''
  if (shape.substrate === 'dataset' && goal.basis === 'field') unit = (shape.fields || []).find((f) => f.key === goal.key)?.unit || ''
  const bare = (raw) => {
    if (time) return formatDurationPadded(Math.max(0, Math.round(Number(raw) || 0)))
    return formatNum(Math.round(fromStored(Number(raw) || 0, scale) * 1000) / 1000)
  }
  const fig = (raw) => (unit ? `${bare(raw)} ${unit}` : bare(raw))
  if (goal.type === 'streak') {
    const freq = goal.cadence?.frequency || 'daily'
    const times = Number(goal.cadence?.timesPerPeriod) || 1
    const per = PERIOD_A[freq] || 'a day'
    return times > 1 ? `${times} times ${per}` : `Every ${per.replace(/^an? /, '')}`
  }
  if (goal.type === 'range') return `${bare(goal.min ?? 0)} to ${fig(goal.max ?? 0)}`
  if (goal.type === 'limit') {
    const per = PERIOD_A[goal.cadence?.frequency || 'daily'] || 'a day'
    // A cap of 0 is breaking a habit: "Not once a day", not "Under 0 a day".
    if (!Number(goal.targetValue)) return `Not once ${per}`
    return `Under ${fig(goal.targetValue ?? 0)} ${per}`
  }
  // reach
  if (goal.basis === 'count' || shape.substrate === 'list' || shape.substrate === 'game') {
    const n = Math.max(0, Math.floor(Number(goal.targetValue) || 0))
    const noun = shape.substrate === 'game' ? (n === 1 ? 'game' : 'games') : shape.substrate === 'dataset' ? (n === 1 ? 'row' : 'rows') : n === 1 ? 'entry' : 'entries'
    return `${formatNum(n)} ${noun} in all`
  }
  const t = fig(goal.targetValue ?? 0)
  if (goal.aggregation === 'mean') return `${t} a day on average`
  if (goal.aggregation === 'latest') {
    // The latest reading against a target: a count's reading is the day's
    // own ("8 glasses a day"), as is one stored with a cadence or a period;
    // a measurement's is just the latest one ("71.5 kg, the latest one").
    const per = PERIOD_A[goal.period] || PERIOD_A[goal.cadence?.frequency] || (shape.inputMethod === 'counter' ? 'a day' : '')
    return per ? `${t} ${per}` : `${t}, the latest one`
  }
  return goal.period && PERIOD_A[goal.period] ? `${t} ${PERIOD_A[goal.period]}, in total` : `${t} in all`
}

/**
 * The goal a kind starts on when it is picked (so a fresh "Reach an amount"
 * reads 10 km, not 0): stored figures at the shape's scale. A rating's reach
 * starts at its top and its range at its bounds (the goal form does that
 * itself, so they are left to it).
 */
export function defaultGoal(type, shape = {}) {
  const sub = shape.substrate
  const scale = sub === 'number' ? shape.scale || 0 : 0
  const isRating = sub === 'number' && shape.inputMethod === 'rating'
  const real = (n) => toStored(n, scale)
  if (type === 'streak') return { type: 'streak', cadence: { frequency: sub === 'dataset' || sub === 'game' ? 'weekly' : 'daily' } }
  if (type === 'reach') {
    if (sub === 'list' || sub === 'game') return { type: 'reach', basis: 'count', targetValue: 10 }
    if (sub === 'time') return { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 5 * 3600, period: 'week', scope: 'current' }
    if (isRating) return null
    if (shape.inputMethod === 'toggle') return { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 5, period: 'week', scope: 'current' }
    if (sub === 'dataset') return null
    return { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: real(shape.inputMethod === 'counter' ? 8 : 10), period: shape.inputMethod === 'counter' ? 'day' : 'week', scope: 'current' }
  }
  if (type === 'range') {
    if (isRating || sub === 'dataset') return null
    return { type: 'range', min: real(1), max: real(10) }
  }
  if (type === 'limit') {
    if (sub === 'time') return { type: 'limit', targetValue: 3600, direction: 'decrease', cadence: { frequency: 'daily' } }
    if (isRating || sub === 'dataset') return null
    return { type: 'limit', targetValue: real(shape.inputMethod === 'toggle' ? 0 : 2), direction: 'decrease', cadence: { frequency: 'daily' } }
  }
  return null
}

/* ==========================================================================
   Who can see it (spec §7: the three visibility words, exactly)
   ========================================================================== */

export const VISIBILITY = {
  public: {
    title: 'Public',
    description: 'On your profile and in the feed. Like a Bluesky post, anyone can read it.',
  },
  unlisted: {
    title: 'Off your profile',
    description: 'Kept out of the feed and off your profile. Still public data, like an unlisted link.',
  },
  space: {
    title: 'A private space',
    description: 'Only you, or a group you pick. It can’t be moved out later.',
  },
}

/* ==========================================================================
   Check-ins
   ========================================================================== */

/** The ids of the check-ins that ask about `uri`, in the user's order. */
export function checkinsWith(checkins, uri) {
  if (!uri) return []
  return (checkins || []).filter((c) => (c?.trackers || []).includes(uri)).map((c) => c.id)
}

/** The check-ins whose membership must flip to go from `before` to `after` (ids, in the order given). */
export function membershipToggles(before = [], after = []) {
  const a = new Set(before)
  const b = new Set(after)
  return [...after.filter((id) => !a.has(id)), ...before.filter((id) => !b.has(id))]
}

/** "Evening check-in": a check-in's name as the app prints it. */
export function checkinTitle(c) {
  const name = String(c?.name || '').trim()
  return name ? `${name} check-in` : 'Check-in'
}

/* ==========================================================================
   Settings: a stored tracker as a draft, the locks, the patch
   ========================================================================== */

/**
 * A stored tracker → a draft the editors can work on, as `trackerDraft`
 * builds one: figures back to real-valued strings, columns to editor rows.
 * `buildFields(draftFromTracker(t))` reads back the tracker's own settings.
 */
export function draftFromTracker(tracker) {
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  if (!substrate) return { ...EMPTY_DRAFT }
  const methods = INPUT_METHODS[substrate] || []
  const inputMethod = substrate === 'dataset' ? 'form' : substrate === 'project' ? null : methods.includes(v.inputMethod) ? v.inputMethod : methods[0] || null
  const scale = clamp6(v.scale)
  const config = {}
  if (substrate === 'number') {
    if (v.unit) config.unit = v.unit
    config.scale = scale
    if (v.entry?.step != null) config.step = Math.max(1, Math.round(Number(v.entry.step) || 1))
    config.presets = deserializePresets(v.presets, scale)
    if (inputMethod === 'rating') config.rating = { min: v.rating?.min ?? 1, max: v.rating?.max ?? 5, labels: [...(v.rating?.labels || [])] }
  } else if (substrate === 'time') {
    config.categories = [...(v.categories || [])]
  } else if (substrate === 'list') {
    config.vocabulary = [...(v.vocabulary || [])]
  } else if (substrate === 'dataset') {
    config.fields = fieldsToRows(v.fields)
    config.rollups = rollupsToRows(v.rollups)
  } else if (substrate === 'game') {
    config.format = v.format === 'solo' ? 'solo' : 'versus'
    if (v.entryMode) config.entryMode = v.entryMode
    config.roundFields = fieldsToRows(v.roundFields)
    config.rollups = rollupsToRows(v.rollups)
    if (v.scoring?.key) config.scoring = { ...v.scoring }
    if (v.resultMode) config.resultMode = v.resultMode
  } else if (substrate === 'project') {
    config.milestones = (v.milestones || []).map((m) => ({ id: m.id, title: m.title || '', trackerUri: m.trackerUri, done: m.trackerUri ? undefined : !!m.done }))
    config.targetDate = isoToDate(v.targetDate)
  }
  return {
    ...EMPTY_DRAFT,
    substrate,
    inputMethod,
    presetId: presetFor(substrate, inputMethod)?.id || null,
    name: v.name || '',
    description: v.description || '',
    prompt: v.prompt || '',
    icon: v.icon || '',
    color: labelOf(v.color) || '',
    visibility: v.visibility === 'public' ? 'public' : 'unlisted',
    engagement: v.engagement || '',
    space: tracker.space || null,
    config,
    connection: v.connection || null,
    goal: v.goal || null,
  }
}

// A dataset's fields, a game's round fields and their totals: draft rows that
// draftFromTracker gives a fresh id on every read (the stored record has none).
const COLUMN_ROWS = ['fields', 'roundFields', 'rollups']

/**
 * `next` (a draft read again from the same tracker) with each column row that
 * `prev` already showed keeping its id, matched by its stored key, so a real
 * stored change (another device's edit, a reverted write) never remounts the
 * rows it didn't touch, nor takes the focus out of one. A row `prev` didn't
 * have gets the new id; nothing else changes.
 */
export function keepRowIds(prev, next) {
  if (!prev?.config || !next?.config) return next
  let config = null
  for (const k of COLUMN_ROWS) {
    const was = prev.config[k]
    const now = next.config[k]
    if (!Array.isArray(was) || !Array.isArray(now)) continue
    const ids = new Map(was.filter((r) => r?.key && r.id).map((r) => [r.key, r.id]))
    if (!ids.size) continue
    config = config || { ...next.config }
    config[k] = now.map((r) => (r?.key && ids.has(r.key) ? { ...r, id: ids.get(r.key) } : r))
  }
  return config ? { ...next, config } : next
}

/**
 * What is fixed once a tracker has entries (spec §7 "fixed once you log",
 * data-map §2.4): the input method, a number's precision, a rating's range,
 * and the type and precision of a dataset column that already holds data.
 * `count` is how many entries fix them (0 frees everything).
 */
export function locksFor(tracker, count = 0) {
  const n = Math.max(0, Number(count) || 0)
  const v = tracker?.value || {}
  const substrate = substrateOf(tracker)
  const on = n > 0
  return {
    count: n,
    inputMethod: on,
    scale: on && substrate === 'number',
    ratingRange: on && substrate === 'number' && v.inputMethod === 'rating',
    fieldKeys: on && (substrate === 'dataset' || substrate === 'game') ? new Set(((substrate === 'game' ? v.roundFields : v.fields) || []).map((f) => f.key)) : new Set(),
    // A game with matches keeps its format and a cricket scorecard (past
    // matches were played that way) and its stored score columns' type and
    // precision; its other settings stay open (utils/gameScorecard.js#gameLocks).
    game: on && substrate === 'game',
  }
}

const stable = (o) => {
  if (o === undefined) return 'undefined'
  if (o == null) return 'null'
  if (typeof o !== 'object') return JSON.stringify(o)
  if (Array.isArray(o)) return `[${o.map(stable).join(',')}]`
  return `{${Object.keys(o)
    .sort()
    .filter((k) => o[k] !== undefined)
    .map((k) => `${k}:${stable(o[k])}`)
    .join(',')}}`
}

/** Are two values the same once serialized (key order and undefined keys ignored)? */
export const sameValue = (a, b) => stable(a) === stable(b)

// Handled by their own setters, or by the project's step actions.
const NOT_IN_PATCH = new Set(['goal', 'visibility', 'engagement', 'connection', 'milestones', 'startDate'])
// What a game's first match fixes (the rest of its settings stay open).
const GAME_KEYS = new Set(['format', 'entryMode'])

/**
 * The `updateTracker` fields an edited draft makes, against the draft it was
 * opened from: only what the person changed, so a field another device wrote
 * meanwhile is never put back. A key the edit removes is `undefined` (the
 * store drops it). Locked settings are held to the stored record, the
 * counter step keeps the guardrails stored beside it in `entry`, and a name
 * is never cleared. Goal, visibility, engagement, connection and project
 * steps have their own setters and are left out.
 *
 * @param {object} initial  `draftFromTracker(tracker)` when the page opened
 * @param {object} draft    the edited draft
 * @param {object} tracker  the tracker as the store holds it now
 * @param {ReturnType<typeof locksFor>} locks
 */
export function settingsPatch(initial, draft, tracker, locks = locksFor(tracker, 0)) {
  const now = new Date(0)
  const a = buildFields(initial, { now })
  const b = buildFields(draft, { now })
  const cur = tracker?.value || {}
  const patch = {}
  for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
    if (NOT_IN_PATCH.has(k)) continue
    if (locks.game && GAME_KEYS.has(k)) continue
    if (sameValue(a[k], b[k])) continue
    if (k === 'inputMethod' && locks.inputMethod) continue
    if (k === 'scale' && locks.scale) continue
    patch[k] = b[k]
  }
  if ('name' in patch && !String(patch.name || '').trim()) delete patch.name
  if ('entry' in patch) {
    const keep = { ...(cur.entry || {}) }
    delete keep.step
    const next = { ...keep, ...(patch.entry || {}) }
    patch.entry = Object.keys(next).length ? next : undefined
  }
  if ('rating' in patch && locks.ratingRange && cur.rating) {
    patch.rating = { ...(patch.rating || {}), min: cur.rating.min, max: cur.rating.max }
  }
  for (const k of ['fields', 'roundFields']) {
    if (!(k in patch) || !locks.fieldKeys?.size) continue
    const stored = new Map((cur[k] || []).map((f) => [f.key, f]))
    patch[k] = (patch[k] || []).map((f) => {
      const old = locks.fieldKeys.has(f.key) ? stored.get(f.key) : null
      if (!old) return f
      const out = { ...f, type: old.type }
      if (old.scale != null) out.scale = old.scale
      else delete out.scale
      return out
    })
  }
  // A game with matches keeps the column its score adds up and how: every
  // match stores its total from it (charts and leaderboards read that), so
  // a new column would mix two scores. Who wins stays open.
  if ('scoring' in patch && locks.game && cur.scoring?.key) {
    const next = { ...(patch.scoring || cur.scoring), key: cur.scoring.key }
    if (cur.scoring.aggregation !== undefined) next.aggregation = cur.scoring.aggregation
    else delete next.aggregation
    if (sameValue(next, cur.scoring)) delete patch.scoring
    else patch.scoring = next
  }
  return patch
}

/**
 * The tracker as Save would leave it (pure): the stored record with the
 * settings draft's edits over it, for the preview's row and tile. `fields`
 * is `settingsPatch` (what the person changed, record-shaped); the goal, who sees it and a
 * project's steps have their own setters, so they are read from the draft
 * here the way `useTrackerSettings.save` writes them.
 *
 * @param {object} tracker  the stored tracker
 * @param {object} draft    the settings draft
 * @param {object} [fields] `settingsPatch(initial, draft, tracker, locks)`
 */
export function previewTracker(tracker, draft, fields = {}) {
  if (!tracker || !draft) return tracker || null
  const stored = tracker.value || {}
  const value = { ...stored, ...(fields || {}) }
  value.goal = draft.goal?.type ? draft.goal : undefined
  if (!tracker.space && (draft.visibility || 'unlisted') !== (stored.visibility || 'unlisted')) {
    value.visibility = draft.visibility === 'public' ? 'public' : 'unlisted'
  }
  if (tracker.substrate === 'project') value.milestones = mergeMilestones(stored.milestones, draft.config?.milestones)
  return { ...tracker, value }
}

/** Does a draft differ from the one it was opened from, in anything `settingsPatch` or the goal would save? */
export function draftChanged(initial, draft) {
  const now = new Date(0)
  const a = buildFields(initial, { now })
  const b = buildFields(draft, { now })
  for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
    if (k === 'startDate' || k === 'milestones' || k === 'connection') continue
    if (!sameValue(a[k], b[k])) return true
  }
  return false
}

const TIMES_WORD = { 1: 'Once', 2: 'Twice' }

/**
 * When a check-in asks, as the row beside it says it (D10 "20:30"): this
 * device's times for a `times` check-in, its window for a `random` one, the
 * count for a `count` one ("Twice a week"), "When you start it" for
 * `anytime`. Times live on the device (D-1), so a second device that has
 * none yet says "Times not set here".
 *
 * @param {object} checkin  a check-in from the setup record
 * @param {{ times?: string[], window?: { from, to } | null }} device  this device's settings for it
 */
export function checkinWhen(checkin, device = {}) {
  const sc = checkin?.schedule || {}
  const kind = ['anytime', 'times', 'random', 'count'].includes(sc.kind) ? sc.kind : 'anytime'
  const count = Math.max(1, Math.trunc(Number(sc.count) || 1))
  const howMany = `${TIMES_WORD[count] || `${count} times`}`
  if (checkin?.paused) return 'Paused'
  if (kind === 'times') return (device.times || []).length ? device.times.join(' · ') : 'Times not set here'
  if (kind === 'random') {
    const w = device.window
    return w?.from && w?.to ? `${howMany} between ${w.from} and ${w.to}` : `${howMany} a day`
  }
  if (kind === 'count') return `${howMany} a ${sc.period === 'week' ? 'week' : 'day'}`
  return 'When you start it'
}

/**
 * A project's edited steps → the stored `#milestone[]`: a step that was
 * there keeps everything it had (done, doneAt, a link, its weight and due
 * date) with its new title and place; a new step starts not done; a blank
 * new step is dropped. A row that names a different link (its own
 * `trackerUri` key: a tracker, or null to unlink) is relinked, losing any
 * `done`, or becomes a step you tick, not done. The store strips `done` off
 * linked steps.
 *
 * @param {object[]} stored  the tracker's milestones now
 * @param {Array<{ id, title, trackerUri? }>} rows  the editor's rows, in order
 */
export function mergeMilestones(stored = [], rows = []) {
  const byId = new Map((stored || []).filter((m) => m?.id).map((m) => [m.id, m]))
  return (rows || [])
    .filter((r) => byId.has(r.id) || String(r.title || '').trim() || r.trackerUri)
    .map((r, i) => {
      const old = byId.get(r.id)
      // The lexicon's two limits (200 graphemes, 400 bytes), or the PDS refuses the project.
      const title = clampText(String(r.title || '').trim(), 200, 400).trim()
      if (old && 'trackerUri' in r && (r.trackerUri || null) !== (old.trackerUri || null)) {
        const { done, doneAt, trackerUri, ...keep } = old
        const base = { ...keep, title: title || old.title || 'Milestone', order: i }
        return r.trackerUri ? { ...base, trackerUri: r.trackerUri } : { ...base, done: false }
      }
      if (old) return { ...old, title: title || old.title || 'Milestone', order: i }
      const m = { id: r.id || generateRkey(), title: title || 'Milestone', order: i }
      return r.trackerUri ? { ...m, trackerUri: r.trackerUri } : { ...m, done: false }
    })
}
