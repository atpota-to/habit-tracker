// Time tracking (pure): what a time tracker's page, its foot and the running
// clock strip read (plan P6.4; data-map §2.8, §6.6, §6.7).
//
//   - the week by category, with the running session counted as it runs;
//   - today's sessions as rows ("5:30 to 6:07 PM", "Fiction · note", "37m");
//   - a double stop (one clock stopped on two devices) as a choice of stops;
//   - the category editor's rules: rename, remove, move, put back, and what
//     is wrong with a row (blank, said twice, too long), at the store's limits
//     (64 categories, 40 characters each; utils/trackerDraft.js).
//
// No store, no DOM. Copy follows spec §7 (durations "1h 06m", times as the
// reader has them, utils/timeOfDay.js).

import { durationByCategory, findSessionConflicts, sessionsForDay } from './analytics.js'
import { formatDurationPadded } from './duration.js'
import { clockSpan, clockTime } from './timeOfDay.js'
import { dayKey, weekWindow } from './dates.js'
import { elapsedSeconds } from './clock.js'
import { CATEGORY_MAX_CHARS, MAX_CATEGORIES, clampCategory } from './trackerDraft.js'

export { CATEGORY_MAX_CHARS, MAX_CATEGORIES }

/** What the strip and the foot call a session without a category. */
export const NO_CATEGORY = 'No category'

/* ---------------------------------------------------------------- the week */

/** The entries of the Monday week `now` is in (entries carry their local day). */
export function weekEntries(entries = [], now = new Date()) {
  const win = weekWindow(now, now)
  const from = win.cols[0].key
  const to = win.cols[win.cols.length - 1].key
  return (entries || []).filter((e) => e?.value?.date >= from && e?.value?.date <= to)
}

/**
 * This week by category: `[{ label, seconds, display }]`, most first, a
 * session with no category under "No category". A clock running on this
 * tracker counts its elapsed time in its category when it started this week
 * (its session will belong to the day it started).
 *
 * @param {Array} entries  the tracker's entries
 * @param {Date} now
 * @param {{ running?: { trackerUri, startedAt, category }|null, trackerUri?: string, nowMs?: number }} [opts]
 */
export function weekByCategory(entries = [], now = new Date(), { running = null, trackerUri = null, nowMs = now.getTime() } = {}) {
  const list = weekEntries(entries, now)
  if (running && trackerUri && running.trackerUri === trackerUri) {
    const started = new Date(running.startedAt || '')
    const secs = elapsedSeconds(running.startedAt, nowMs)
    if (!Number.isNaN(started.getTime()) && secs > 0 && weekEntries([{ value: { date: dayKey(started) } }], now).length) {
      list.push({ value: { date: dayKey(started), value: secs, choice: running.category || undefined } })
    }
  }
  return durationByCategory(list)
    .filter((g) => g.seconds > 0)
    .map((g) => ({ label: g.label || NO_CATEGORY, seconds: g.seconds, display: formatDurationPadded(g.seconds) }))
}

/* ---------------------------------------------------------------- sessions */

/**
 * Today's sessions as rows, in the order they started:
 * `[{ id, rkey, entry, title, subtitle, value, seconds, label }]`. `title` is
 * "5:30 to 6:07 PM", `subtitle` the category and the note, `value` "37m",
 * `label` the words a menu button is named by ("the 5:30 PM session").
 */
export function todaySessions(entries = [], now = new Date()) {
  return sessionsForDay(entries, dayKey(now)).map((x, i) => {
    const from = clockTime(x.startedAt)
    const span = clockSpan(x.startedAt, x.endedAt)
    return {
      id: x.rkey || `${x.startedAt}-${i}`,
      rkey: x.rkey,
      entry: x.entry,
      seconds: x.seconds,
      title: from && span.to ? `${span.from} to ${span.to}` : from || 'A session',
      subtitle: [x.category, x.note].filter(Boolean).join(' · ') || undefined,
      value: formatDurationPadded(x.seconds),
      label: from ? `the ${from} session` : 'this session',
    }
  })
}

/* ------------------------------------------------------- the running clock */

/**
 * The running clock as the strip and the page read it, or null:
 * `{ uri, name, category, seconds, since, mine }`. `mine` is whether it runs
 * on `trackerUri` (the page asking).
 *
 * @param {object|null} running  the store's runningTimer
 * @param {Array} trackers
 * @param {{ trackerUri?: string, nowMs?: number }} [opts]
 */
export function clockModel(running, trackers = [], { trackerUri = null, nowMs = Date.now() } = {}) {
  if (!running?.trackerUri) return null
  const t = (trackers || []).find((x) => x.uri === running.trackerUri)
  return {
    uri: running.trackerUri,
    name: t?.value?.name || 'A tracker',
    category: running.category || null,
    categories: t?.value?.categories || [],
    seconds: elapsedSeconds(running.startedAt, nowMs),
    since: clockTime(running.startedAt),
    mine: !!trackerUri && running.trackerUri === trackerUri,
    known: !!t,
  }
}

/** "Logged 42m of Reading": what a Stop says once the session is saved. */
export function stopWords(seconds, name) {
  return `Logged ${formatDurationPadded(seconds)}${name ? ` of ${name}` : ''}`
}

/**
 * The category choices a clock offers, for a Select or a segmented row:
 * `[{ value, label }]`, the tracker's own in order, a category the running
 * session still carries (removed since) first, and "No category" last.
 */
export function categoryChoices(categories = [], current = null) {
  const list = [...(categories || [])]
  if (current && !list.includes(current)) list.unshift(current)
  return [...list.map((c) => ({ value: c, label: c })), { value: '', label: NO_CATEGORY }]
}

/**
 * The category a new session starts in: the one picked, else the tracker's
 * last session's (when it still has it), else its first, else none ('').
 */
export function startCategory(categories = [], { picked = null, last = null } = {}) {
  const cats = categories || []
  if (picked != null) return picked === '' || cats.includes(picked) ? picked : cats[0] || ''
  if (last && cats.includes(last)) return last
  return cats[0] || ''
}

/* ------------------------------------------------------------ double stops */

/**
 * Do the choices fit one segmented row, each word on one line? `widths` are
 * the words' widths in px; the track (ui/Segmented.module.css) is
 * `trackWidth` wide with 4px padding and 4px gaps, its segments equal, and a
 * segment pads its words 12px a side (4px in a track 360px or narrower). At
 * most `max` segments (4): past that, or when a word would wrap, a Select.
 *
 * @param {number} trackWidth
 * @param {number[]} widths
 */
export function segmentsFit(trackWidth, widths = [], { max = 4 } = {}) {
  const n = (widths || []).length
  if (!n || n > max || !(trackWidth > 0)) return false
  const pad = trackWidth <= 360 ? 4 : 12
  const seg = (trackWidth - 8 - 4 * (n - 1)) / n
  return widths.every((w) => Number(w) + 2 * pad + 2 <= seg)
}

/**
 * A tracker's double stops as its sessions stand now: the conflicts the
 * store flagged on that tracker, each re-read from the live entries, so a
 * session deleted since (from Today, say) is never offered, and a stop with
 * fewer than two sessions left has nothing to choose. `[{ trackerUri,
 * startedAt, sessions }]`.
 *
 * @param {Array} stored  state.timerConflicts
 * @param {string} trackerUri
 * @param {Array} entries  that tracker's entries now
 */
export function liveConflicts(stored = [], trackerUri, entries = []) {
  const flagged = new Set((stored || []).filter((c) => c?.trackerUri === trackerUri).map((c) => c.startedAt))
  if (!flagged.size) return []
  return findSessionConflicts({ [trackerUri]: entries || [] }).filter((c) => flagged.has(c.startedAt))
}

/**
 * A double stop (store.timerConflicts row) as a choice: `{ id, startText,
 * text, options: [{ value: rkey, title, description }], dropFor(rkey) }`.
 * Each option is one stop, "Stopped at 8:30 PM" with its length "1h 06m";
 * `dropFor(keep)` lists the other sessions' rkeys, the ones to delete.
 *
 * @param {{ trackerUri, startedAt, sessions: [{ rkey, endedAt, seconds }] }} conflict
 */
export function conflictChoice(conflict) {
  const sessions = conflict?.sessions || []
  const startText = clockTime(conflict?.startedAt) || 'the same time'
  return {
    id: `${conflict?.trackerUri || ''}::${conflict?.startedAt || ''}`,
    startText,
    text: `The session that started at ${startText} was stopped on ${sessions.length === 2 ? 'two' : sessions.length} devices. Keep the stop that's right; the other ${sessions.length === 2 ? 'goes' : 'ones go'}.`,
    options: sessions.map((x) => ({
      value: x.rkey,
      title: `Stopped at ${clockTime(x.endedAt) || 'an unknown time'}`,
      description: formatDurationPadded(x.seconds),
    })),
    dropFor: (keep) => sessions.filter((x) => x.rkey !== keep).map((x) => x.rkey),
  }
}

/* ---------------------------------------------------------- the categories */

const norm = (s) => String(s ?? '').trim()
const same = (a, b) => norm(a).toLowerCase() === norm(b).toLowerCase()

/**
 * What is wrong with each category row, in words ('' when nothing): a blank
 * row, a name said twice (the second one), a name over 40 characters. The
 * store drops a blank and a repeat when it saves; the editor says so first.
 */
export function categoryIssues(list = []) {
  return (list || []).map((c, i) => {
    const t = norm(c)
    if (!t) return 'Name it, or remove it.'
    if ((list || []).slice(0, i).some((p) => same(p, t))) return `${t} is there already.`
    if (clampCategory(t) !== t) return `Up to ${CATEGORY_MAX_CHARS} characters.`
    return ''
  })
}

/** Rename the category at `i` (the raw words, cleaned when saved). */
export function renameCategory(list = [], i, text) {
  return (list || []).map((c, j) => (j === i ? String(text ?? '') : c))
}

/** Remove the category at `i`: `{ list, removed, index }` so it can be put back. */
export function removeCategory(list = [], i) {
  const items = list || []
  if (i < 0 || i >= items.length) return { list: items, removed: null, index: -1 }
  return { list: items.filter((_, j) => j !== i), removed: items[i], index: i }
}

/** Put a removed category back at `index` (or the end), unless one of that name is there. */
export function restoreCategory(list = [], removed, index) {
  const items = list || []
  if (removed == null || items.some((c) => same(c, removed) && norm(removed))) return items
  const at = Math.max(0, Math.min(items.length, Number.isFinite(index) ? index : items.length))
  return [...items.slice(0, at), removed, ...items.slice(at)]
}

/** Move the category at `i` up (-1) or down (+1); the list unchanged at an end. */
export function moveCategory(list = [], i, dir) {
  const items = [...(list || [])]
  const j = i + dir
  if (i < 0 || i >= items.length || j < 0 || j >= items.length) return items
  ;[items[i], items[j]] = [items[j], items[i]]
  return items
}

/** Can another category be added? (Fewer than 64.) */
export function canAddCategory(list = []) {
  return (list || []).length < MAX_CATEGORIES
}
