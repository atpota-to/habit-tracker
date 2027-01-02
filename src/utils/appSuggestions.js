// Trackers suggested from the other apps an account already uses (pure;
// decision D-45, spec §6 "From your other apps", data-map §6.13).
//
// An Atmosphere account's repo holds every app's records side by side, and
// reading them needs no permission. So first run, and New tracker's From
// another app, can look at what is already there and offer a tracker that
// counts it: the songs teal.fm or Rocksky scrobbled, the books finished in
// Bookhive, what Popfeed logged, the links saved in Semble, the articles
// published with standard.site, and the artists and albums in those plays
// heard for the first time.
//
// A collection being in the repo proves little: accounts try an app once,
// and an import writes years of old records in a day. So a suggestion goes
// by the dates INSIDE the newest records (a play's `playedTime`, a book's
// `finishedAt`), never by the record being there or by when it was written.
// One with nothing recent isn't offered.
//
//   APP_SUGGESTIONS                   the catalogue, in the order rows show
//   suggestionReads(collections)      which collections to read, how deep
//   suggestionsFrom(reads, opts)      the suggestions, each a first-run idea
//   isSuggestion(idea)
//   trackedSuggestion(idea, trackers) the live tracker that already counts it
//   sameIdea(suggestion, idea)        an idea the suggestion stands in for
//   shownSuggestions(list, opts)      the first three, the rest behind "Show n more"
//   SUGGESTIONS_NOTE                  the one line under the heading
//   pastLine(ideas)                   how far back the picked ones start
//   pastFor(idea, now)                how far back it starts: 'all' or a day
//   draftWithSuggestion(draft, s)     New tracker's draft, counting it
//
// A suggestion is a first-run idea (utils/firstRunIdeas.js) and more:
//   { id: 'app:<key>', key, label, note: 'counts itself', slot, asked: false,
//     suggestion: true, app, collection, library, past, count, more, window,
//     description, preset }
// `preset` is what draftFromPreset() takes, its connection the one a tracker
// made in From another app would store for the same source, so the tracker is
// no special kind. New artists and New albums count "How many new ones"
// (`metric: 'distinct'`, utils/connection.js#deriveEntries) over the name each
// play carries. Books, Films and Coffee are the library trackers (D-31,
// D-82): their
// connection is utils/library.js's, so the page, the sheet and the one tap
// are a Books, Films or Coffee tracker's.
//
// No React, no store: scripts/check-app-suggestions.mjs covers it.

import { connectionDefinition, deriveEntries, fieldPath, matchesFilters, recordLocalDate, valuesOf } from './connection.js'
import { withoutPublications } from './publications.js'
import { editableConnection } from './connectionForm.js'
import { LIBRARIES, libraryConnection } from './library.js'
import { dayKey, plusDays } from './dates.js'
import { formatNum } from './format.js'

/** How many rows show before "Show n more". */
export const SUGGESTIONS_SHOWN = 3
/** The days a counted stream starts with (each past day is a record written to the account). */
export const PAST_DAYS = 30

const TEAL = { app: 'teal.fm', dateField: 'playedTime' }
const ROCKSKY = { collection: 'app.rocksky.scrobble', app: 'Rocksky', dateField: 'createdAt' }
const POPFEED_LOG = LIBRARIES.films.collection

// Where a play keeps its plays, in order of preference, each reading `field`
// when what is counted is a name in it (none for a count of plays).
const plays = (field = {}) => [
  { collection: 'fm.teal.feed.play', ...TEAL, ...(field.teal ? { field: field.teal } : {}), pages: 3 },
  { collection: 'fm.teal.alpha.feed.play', ...TEAL, ...(field.teal ? { field: field.teal } : {}), pages: 3 },
  { ...ROCKSKY, ...(field.rocksky ? { field: field.rocksky } : {}), pages: 3 },
]

/**
 * What can be suggested. Each entry: the tracker (`label`, `icon`, `unit`,
 * `color`), `windows` (days, shortest first: the figure reads over the first
 * one holding anything, and with nothing in the last it isn't offered),
 * `past` (how far back the tracker starts), and `sources` in order of
 * preference, each a collection with the field its day comes from, the
 * conditions a record must meet and how many pages of 100 to read.
 *
 * teal.fm keeps plays in two collections, `fm.teal.feed.play` (what its
 * scrobblers write now) and the older `fm.teal.alpha.feed.play`; Rocksky
 * writes its own scrobble and usually a teal.fm play beside it. They are one
 * suggestion: two trackers counting the same listening would be noise.
 *
 * New artists and New albums (D-45 §11) read the same plays another way:
 * `metric: 'distinct'`, each source with the `field` holding the name. A name
 * counts on the first day it shows up (the form's "How many new ones"), so
 * the tracker is a count of first listens, not of how many different ones a
 * week held. Names and not MusicBrainz ids: Rocksky's scrobbles carry an
 * artist's id only sometimes and an album's never, and a teal.fm play that
 * wasn't matched carries neither (about one in seven of the plays read on
 * 2027-01-01). A play's artists are a list in teal.fm's records, each
 * counted, and one text in Rocksky's. They come last: what another app
 * holds is offered before a second way to count the same plays.
 */
export const APP_SUGGESTIONS = Object.freeze([
  {
    key: 'music',
    label: 'Songs played',
    icon: '🎵',
    unit: 'plays',
    color: 'plum',
    windows: [7, 30],
    past: PAST_DAYS,
    sources: plays(),
  },
  {
    key: 'books',
    library: 'books',
    label: LIBRARIES.books.name,
    icon: '📚',
    unit: LIBRARIES.books.many,
    color: 'kraft',
    verb: 'finished',
    windows: [365],
    past: 'all',
    sources: [{ collection: LIBRARIES.books.collection, app: LIBRARIES.books.app, dateField: LIBRARIES.books.connection.dateField, filters: LIBRARIES.books.connection.filters, pages: 3 }],
  },
  {
    key: 'films',
    library: 'films',
    label: LIBRARIES.films.name,
    icon: '🎬',
    unit: LIBRARIES.films.many,
    color: 'slate',
    verb: 'watched',
    windows: [365],
    past: 'all',
    sources: [{ collection: POPFEED_LOG, app: LIBRARIES.films.app, dateField: LIBRARIES.films.connection.dateField, filters: LIBRARIES.films.connection.filters, pages: 2 }],
  },
  {
    key: 'coffee',
    library: 'coffee',
    label: LIBRARIES.coffee.name,
    icon: '☕',
    unit: LIBRARIES.coffee.many,
    color: 'kraft',
    windows: [30, 90],
    past: 'all',
    sources: [{ collection: LIBRARIES.coffee.collection, app: LIBRARIES.coffee.app, dateField: LIBRARIES.coffee.connection.dateField, filters: LIBRARIES.coffee.connection.filters, pages: 2 }],
  },
  {
    key: 'episodes',
    label: 'Episodes watched',
    icon: '📺',
    unit: 'episodes',
    color: 'brick',
    windows: [30, 90],
    past: PAST_DAYS,
    sources: [{ collection: POPFEED_LOG, app: 'Popfeed', dateField: 'experiencedOn', filters: [{ path: 'creativeWorkType', op: 'eq', equals: 'tv_episode' }], pages: 2 }],
  },
  {
    key: 'links',
    label: 'Links saved',
    icon: '🔖',
    unit: 'links',
    color: 'moss',
    windows: [30, 90],
    past: PAST_DAYS,
    // A Semble card is a link or a note on one; only the links count.
    sources: [{ collection: 'network.cosmik.card', app: 'Semble', dateField: 'createdAt', filters: [{ path: 'type', op: 'eq', equals: 'URL' }], pages: 1 }],
  },
  {
    key: 'articles',
    label: 'Articles published',
    icon: '✍️',
    unit: 'articles',
    color: 'mustard',
    windows: [90, 365],
    past: PAST_DAYS,
    sources: [{ collection: 'site.standard.document', app: 'standard.site', dateField: 'publishedAt', pages: 1 }],
  },
  {
    key: 'artists',
    label: 'New artists',
    icon: '🎧',
    unit: 'artists',
    color: 'slate',
    metric: 'distinct',
    verb: 'played',
    windows: [7, 30],
    past: PAST_DAYS,
    sources: plays({ teal: 'artists.artistName', rocksky: 'artist' }),
  },
  {
    key: 'albums',
    label: 'New albums',
    icon: '💿',
    unit: 'albums',
    color: 'brick',
    metric: 'distinct',
    verb: 'played',
    windows: [7, 30],
    past: PAST_DAYS,
    sources: plays({ teal: 'releaseName', rocksky: 'album' }),
  },
])

/** How a suggestion counts: 'count' (records), or 'distinct' (the values of each source's `field`, each once). */
const metricOf = (entry) => entry?.metric || 'count'

const norm = (s) => String(s || '').trim().toLowerCase().replace(/\s+/g, ' ')
const live = (t) => t && !t.value?.archivedAt

/**
 * Which collections to read for the catalogue, given the repo's own
 * (describeRepo): `[{ collection, pages }]`, each once, as deep as the
 * deepest source that reads it. Nothing for a repo holding none of them, so
 * an account with only Bluesky costs one request.
 */
export function suggestionReads(collections) {
  const have = new Set((collections || []).map((c) => String(c || '').trim()))
  const out = new Map()
  for (const entry of APP_SUGGESTIONS) {
    for (const src of entry.sources) {
      if (!have.has(src.collection)) continue
      out.set(src.collection, Math.max(out.get(src.collection) || 0, src.pages || 1))
    }
  }
  return [...out].map(([collection, pages]) => ({ collection, pages }))
}

const WINDOW_WORDS = { 7: 'in the last 7 days', 30: 'in the last 30 days', 90: 'in the last 90 days', 365: 'in the last year' }
const windowWords = (days) => WINDOW_WORDS[days] || `in the last ${days} days`

/**
 * How many different values of a source's `field` some records hold, by the
 * tracker's own counting (deriveEntries: each value once, on the first day
 * it shows up; a list's values each; nothing for a record without one).
 */
function differentIn(records, src) {
  const days = deriveEntries(records, { collection: src.collection, metric: 'distinct', field: src.field, dateField: src.dateField }, 0)
  return days.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
}

/**
 * One source's reading: `{ count, more, window, index }` over the first of
 * `windows` holding a record that meets its conditions, or null with none in
 * any. `more`: the read stopped at its page limit before leaving the window,
 * so the count is a floor ("300+").
 *
 * With `metric` 'distinct' the count is the different values played in the
 * window ("12 played in the last 7 days"), not the new ones among them: the
 * few pages read here can't say which were heard before, and the tracker,
 * which reads far further back, can.
 */
function readingOf(src, read, windows, today, metric = 'count') {
  const records = Array.isArray(read?.records) ? read.records : null
  if (!records) return null
  const dated = []
  for (const rec of records) {
    if (!rec || typeof rec !== 'object' || !matchesFilters(rec, src.filters)) continue
    const day = recordLocalDate(rec, src.dateField)
    if (day && day <= today) dated.push({ rec, day })
  }
  if (!dated.length) return null
  // Records list newest written first, so the last one read is where the read
  // stopped: if even it is inside the window, older ones in it went unread.
  const tail = records.length ? recordLocalDate(records[records.length - 1], src.dateField) : null
  for (let index = 0; index < windows.length; index++) {
    const start = plusDays(-(windows[index] - 1), today)
    const inside = dated.filter((d) => d.day >= start)
    const count = metric === 'distinct' ? differentIn(inside.map((d) => d.rec), src) : inside.length
    if (!count) continue
    return { count, more: !!read.capped && (!tail || tail >= start), window: windows[index], index }
  }
  return null
}

function connectionFor(entry, src) {
  if (entry.library) return libraryConnection(entry.library)
  const metric = metricOf(entry)
  const c = { collection: src.collection, metric, ...(metric === 'distinct' ? { field: src.field } : {}), dateField: src.dateField }
  if (src.filters?.length) c.filters = src.filters.map((f) => ({ ...f }))
  return c
}

/** "214 in the last 7 days · teal.fm", "9 finished in the last year · Bookhive", "12 played in the last 7 days · teal.fm". */
function describe(entry, src, r) {
  return `${formatNum(r.count)}${r.more ? '+' : ''}${entry.verb ? ` ${entry.verb}` : ''} ${windowWords(r.window)} · ${src.app}`
}

/**
 * The suggestions for an account, in the catalogue's order. `reads` maps a
 * collection to `{ records, capped }` (record values, newest written first,
 * as listRecords gives them); a collection that wasn't read, or whose read
 * failed, is simply not there, and suggests nothing (a failed read is never
 * read as none: nothing here says an app is unused). With several sources,
 * the one with something in the shortest window wins, the first listed on a
 * tie (teal.fm before Rocksky).
 */
export function suggestionsFrom(reads, { now = new Date() } = {}) {
  const today = dayKey(now)
  const out = []
  for (const entry of APP_SUGGESTIONS) {
    let best = null
    for (const src of entry.sources) {
      const r = readingOf(src, reads?.[src.collection], entry.windows, today, metricOf(entry))
      if (r && (!best || r.index < best.r.index)) best = { src, r }
    }
    if (!best) continue
    const { src, r } = best
    out.push({
      id: `app:${entry.key}`,
      key: entry.key,
      label: entry.label,
      note: 'counts itself',
      slot: 'evening',
      asked: false,
      suggestion: true,
      app: src.app,
      collection: src.collection,
      library: entry.library || null,
      past: entry.past,
      count: r.count,
      more: r.more,
      window: r.window,
      description: describe(entry, src, r),
      preset: {
        substrate: 'number',
        inputMethod: 'value',
        name: entry.label,
        icon: entry.icon,
        unit: entry.unit,
        color: entry.color,
        connection: connectionFor(entry, src),
      },
    })
  }
  return out
}

export const isSuggestion = (idea) => !!idea?.suggestion

/** A suggestion's entry in the catalogue, whose sources are every collection counting the same thing (both of teal.fm's, and Rocksky's, for music). */
const entryOf = (idea) => APP_SUGGESTIONS.find((e) => e.key === idea?.key) || null

const conditions = (conn) => JSON.stringify((conn?.filters || []).map((f) => [f.path, f.op || 'eq', ...valuesOf(f)]).sort())

/**
 * Does a connection count what a catalogue entry does: one of its
 * collections, the same way (records, or new values of that source's field,
 * a play's old `artistName` read as the path it meant), under the same
 * conditions?
 */
function countsAs(conn, entry) {
  if (!entry || !conn?.collection || (conn.metric || 'count') !== metricOf(entry)) return false
  return entry.sources.some(
    (src) =>
      src.collection === conn.collection &&
      conditions(conn) === conditions({ filters: src.filters }) &&
      (metricOf(entry) !== 'distinct' || fieldPath(conn.collection, conn.field) === src.field),
  )
}

/**
 * The live tracker that already counts what a suggestion would: connected to
 * one of its collections, counting the same way, under the same conditions
 * (so a Films tracker doesn't stand for Episodes watched, which reads the
 * same Popfeed collection, nor Songs played for New artists, which reads the
 * same plays). Null when none does.
 */
export function trackedSuggestion(idea, trackers) {
  if (!isSuggestion(idea)) return null
  const entry = entryOf(idea)
  return (trackers || []).find((t) => live(t) && countsAs(t?.value?.connection, entry)) || null
}

/**
 * What the section draws: `{ shown, hidden }`. The first SUGGESTIONS_SHOWN,
 * and any picked one past them (a pick is never folded away); everything
 * once `all`.
 */
export function shownSuggestions(list, { all = false, picked = [] } = {}) {
  const items = list || []
  if (all || items.length <= SUGGESTIONS_SHOWN) return { shown: items, hidden: 0 }
  const shown = items.filter((s, i) => i < SUGGESTIONS_SHOWN || picked.includes(s.id))
  return { shown, hidden: items.length - shown.length }
}

export const SUGGESTIONS_TITLE = 'From your other apps'
export const moreSuggestionsWords = (n) => `Show ${n} more`

/** The one line under the heading: what the rows are, and that nothing new is read. */
export const SUGGESTIONS_NOTE = 'Each counts itself, from records already in your account.'

const names = (list) => {
  const n = list.map((x) => x.label)
  return n.length <= 1 ? n[0] || '' : `${n.slice(0, -1).join(', ')} and ${n[n.length - 1]}`
}
const starts = (list) => (list.length === 1 ? 'starts' : 'start')

/**
 * How far back the picked suggestions start, for the step that asks who can
 * see each (every past day brought in is an entry of the tracker's, seen as
 * the tracker is): "Books starts with everything already there, Songs played
 * and Links saved with your last 30 days." '' with none picked.
 */
export function pastLine(ideas) {
  const items = (ideas || []).filter(isSuggestion)
  const whole = items.filter((s) => s.past === 'all')
  const recent = items.filter((s) => s.past !== 'all')
  const days = `your last ${PAST_DAYS} days`
  if (!items.length) return ''
  if (!recent.length) return `${names(whole)} ${starts(whole)} with everything already there.`
  if (!whole.length) return `${names(recent)} ${starts(recent)} with ${days}.`
  return `${names(whole)} ${starts(whole)} with everything already there, ${names(recent)} with ${days}.`
}

/**
 * How far back a suggestion's tracker starts: 'all' (Books, Films and Coffee, as New
 * tracker's "Count the books you’ve already finished"), or the local day
 * PAST_DAYS before today.
 */
export function pastFor(idea, now = new Date()) {
  if (!isSuggestion(idea)) return null
  return idea.past === 'all' ? 'all' : plusDays(-(Number(idea.past) || PAST_DAYS), now)
}

/**
 * New tracker's draft after a suggestion is picked in From another app: the
 * connection as the form edits it, and the suggestion's name, unit and emoji
 * where nothing was typed or picked yet, or where what the last suggestion
 * picked (`before`) filled in is still there. Books, Films and Coffee aren't drafts
 * of this kind: New tracker turns to their own kind (trackerForm.pickKind),
 * so this returns null for them.
 */
export function draftWithSuggestion(draft, s, before = null) {
  if (!isSuggestion(s) || s.library) return null
  const d = draft || {}
  const p = s.preset
  const was = before?.preset || null
  const out = { ...d, connection: editableConnection(p.connection) }
  const name = String(d.name || '')
  if (!name.trim() || (was && name === was.name)) out.name = p.name
  const unit = String(d.config?.unit || '')
  if (!unit.trim() || (was && unit === was.unit)) out.config = { ...(d.config || {}), unit: p.unit }
  if (!d.icon || (was && d.icon === was.icon)) out.icon = p.icon
  return out
}

/** Whether a draft's connection is still what a suggestion filled in, whichever publications were picked since (D-79). */
export function draftMatchesSuggestion(draft, s) {
  if (!isSuggestion(s) || !draft?.connection?.collection) return false
  return connectionDefinition(withoutPublications(draft.connection)) === connectionDefinition(s.preset.connection)
}

/** A label two ideas share ("Songs played" is also a Music lover preset), so only one is offered. */
export const sameLabel = (a, b) => norm(a?.label) === norm(b?.label)

/**
 * Is an idea the one a suggestion offers: under its name, or counting the
 * same records the same way under another (the catalogue's `music-artists`,
 * "Discover 100 new artists" until D-60 named it "New artists" too, while
 * New artists is suggested)? The ideas step offers only the suggestion then,
 * which reads the collection the account really writes.
 */
export const sameIdea = (suggestion, idea) => sameLabel(suggestion, idea) || (isSuggestion(suggestion) && countsAs(idea?.preset?.connection, entryOf(suggestion)))
