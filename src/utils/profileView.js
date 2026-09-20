// Pure helpers for the You / profile screens — MULTITRACK §G "You",
// artboard `docs/multitrack/artboards/Profile.dc.html`.
//
// Presentation-shaping only: everything here maps records the store and the
// AppView already hold into the shapes the Timeline and the Log engines take
// (`utils/timeline.js#marksFor` / a `Line`'s props). No derivation logic
// lives here that is not already in `utils/timeline.js`, and nothing in this
// file reads a store or a service.

import {
  windowFor,
  marksFor,
  formatReading as trackReading,
  logLines,
  dayName,
  parseDayKey,
  isoWeek,
} from './timeline.js'
import { fromStored } from './scale.js'
import { formatReading as figureWithUnit } from './format.js'
import { formatDuration } from './duration.js'

/** The Monday–Sunday window every profile multitrack is drawn in. */
export function weekWindow(now = new Date()) {
  return windowFor('week', now, now)
}

/** "week 38" — the scope word beside a profile's tracks head. */
export function weekWord(now = new Date()) {
  return `week ${isoWeek(now)}`
}

/** "Now 14:32" — the right-hand word of that head (the artboard's own copy). */
export function nowWord(now = new Date()) {
  return `Now ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`
}

// A foreign record can be anything the network hands us, so every read of it
// is guarded: a broken track renders an empty lane, never a blank screen.
function safe(fn, fallback) {
  try {
    return fn()
  } catch {
    return fallback
  }
}

/**
 * Your own non-archived tracks, as `Timeline` rows plus their week marks.
 *
 * @returns {{ tracks: Array, marksByTrack: object }}
 */
export function ownTracks(trackers, entriesByTracker, { window: win, now = new Date(), runningTimer = null } = {}) {
  const tracks = []
  const marksByTrack = {}
  for (const t of trackers || []) {
    if (t?.value?.archivedAt) continue
    const entries = entriesByTracker?.[t.uri] || []
    tracks.push({
      uri: t.uri,
      name: t.value?.name || 'Untitled',
      reading: safe(() => trackReading(t, entries, now), ''),
      color: t.value?.color || null,
    })
    marksByTrack[t.uri] = safe(() => marksFor(t, entries, { zoom: 'week', window: win, now, runningTimer }), [])
  }
  return { tracks, marksByTrack }
}

/**
 * Someone else's PUBLIC tracks. The rows come from the discovery view
 * (`discoveryService` / `feedService.loadPublicTrackers`, each carrying the
 * whole tracker record) and the marks are bucketed out of the page of public
 * entries the AppView already returned for their profile. While the AppView
 * is dark there are no items, so the lanes draw empty above the honest copy.
 */
export function publicTracks(rows, items, { window: win, now = new Date() } = {}) {
  const byTracker = new Map()
  for (const it of items || []) {
    if (!it?.trackerUri) continue
    const list = byTracker.get(it.trackerUri) || []
    list.push({
      rkey: String(it.uri || it.id || '')
        .split('/')
        .pop(),
      value: {
        date: it.date,
        value: it.value,
        createdAt: it.createdAt,
        note: it.note || '',
        title: it.title || '',
        choice: it.choice || '',
        fields: it.fields || undefined,
      },
    })
    byTracker.set(it.trackerUri, list)
  }

  const tracks = []
  const marksByTrack = {}
  for (const r of rows || []) {
    if (!r?.uri) continue
    const tracker = { uri: r.uri, substrate: r.kind, value: r.record || {} }
    const entries = byTracker.get(r.uri) || []
    tracks.push({
      uri: r.uri,
      name: r.name || r.record?.name || 'Untitled',
      reading: entries.length ? safe(() => trackReading(tracker, entries, now), '') : '',
      color: r.record?.color || null,
    })
    marksByTrack[r.uri] = safe(() => marksFor(tracker, entries, { zoom: 'week', window: win, now }), [])
  }
  return { tracks, marksByTrack }
}

/** `{ trackerUri → tape label }` for the lines under someone else's tracks. */
export function labelsByTracker(rows) {
  const map = new Map()
  for (const r of rows || []) if (r?.uri) map.set(r.uri, r.record?.color || null)
  return map
}

/**
 * Your latest lines, newest first — the profile's "Recent" block.
 *
 * `logLines` is the Log's own engine (days ascending, today last), so this
 * only walks it backwards and stamps each line with its weekday.
 */
export function recentOwnLines(trackers, entriesByTracker, { now = new Date(), limit = 10, runningTimer = null } = {}) {
  const days = safe(() => logLines(trackers, entriesByTracker, { now, runningTimer }), [])
  const out = []
  for (let i = days.length - 1; i >= 0 && out.length < limit; i--) {
    const day = days[i]
    const weekday = dayName(parseDayKey(day.key)).split(' ')[0]
    const lines = day.lines || []
    for (let j = lines.length - 1; j >= 0 && out.length < limit; j--) {
      const l = lines[j]
      out.push({ ...l, when: `${weekday}${l.time ? ` ${l.time}` : ''}` })
    }
  }
  return out
}

/** 'Sat 08:20' — a feed item's own stamp, in the Log's 24h clock. */
export function stampOf(iso) {
  const t = Date.parse(iso)
  if (!Number.isFinite(t)) return ''
  const d = new Date(t)
  const weekday = dayName(d).split(' ')[0]
  return `${weekday} ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

/**
 * The reading printed at the right of one enriched feed item — the same
 * semantics `FeedActivityCard` uses, as a figure with its unit (never
 * compacted) or, for the word substrates, the words themselves.
 */
export function itemReading(item) {
  if (!item) return ''
  const substrate = item.substrate
  if (substrate === 'list' || substrate === 'dataset') {
    return item.choice || item.title || item.note || (substrate === 'dataset' ? 'a row' : 'a note')
  }
  if (substrate === 'time') {
    const d = formatDuration(Number(item.value) || 0)
    return item.choice ? `${d} · ${item.choice}` : d
  }
  if (substrate === 'project') return item.title || 'a step'
  if (item.inputMethod === 'toggle') return (Number(item.value) || 0) >= 1 ? 'kept' : 'missed'
  return figureWithUnit(fromStored(Number(item.value) || 0, item.scale || 0), item.unit || '', '')
}

/**
 * The engagement a public line carries in its last column — the artboard's
 * "2 noted" / "1 reply". Silent when nobody has answered it.
 */
export function engagementWord(item) {
  const noted = Number(item?.likeCount) || 0
  const replies = Number(item?.commentCount) || 0
  const parts = []
  if (noted > 0) parts.push(`${noted} noted`)
  if (replies > 0) parts.push(`${replies} ${replies === 1 ? 'reply' : 'replies'}`)
  return parts.join(' · ')
}

/**
 * The Log grid a profile's "Recent" block uses (Profile.dc.html: the time,
 * the mark, then the engagement hard right). The entry keeps real room here,
 * because a public line is usually a sentence rather than a figure.
 */
export const RECENT_COLS = '70px minmax(0, 1fr) minmax(0, 1fr) auto'

/** Someone else's latest public marks as `Line` rows, newest first. */
export function recentFeedLines(items, labels, { limit = 10 } = {}) {
  return (items || []).slice(0, limit).map((it) => ({
    id: it.id,
    when: stampOf(it.createdAt),
    label: labels?.get?.(it.trackerUri) ?? null,
    track: it.name || 'a track',
    entry: itemReading(it),
    total: engagementWord(it),
    item: it,
  }))
}

/** 'Level 7 · 240 of 700 XP to 8' — split into its two readable halves. */
export function levelWords({ level, title, progress }) {
  const into = Number(progress?.into ?? 0)
  const span = Number(progress?.span ?? 0)
  return {
    head: title ? `${level} · ${title}` : String(level),
    xp: span > 0 ? `${into.toLocaleString()} of ${span.toLocaleString()} XP to level ${level + 1}` : '',
    pct: span > 0 ? Math.max(0, Math.min(100, Math.round((into / span) * 100))) : 0,
    into,
    span,
  }
}
