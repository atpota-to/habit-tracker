// The Sessions (feed) screen's own derivations — MULTITRACK §F, §G "Sessions".
//
// PURE. It maps the two item shapes the feed already has onto the shapes the
// engines want:
//
//   an AppView item  (services/feedService#enrichEntries)  ─┐
//                                                            ├─→ Mark[]  (mt/timeline)
//   your own records (utils/feed#buildFeed + the store)    ─┘   LogDay[] (mt/log)
//
// It derives nothing new about tracking: figures, durations and totals all
// come from the existing pure utils (`scale`, `format`, `duration`,
// `timeline`). Nothing here reads a store or a service, and nothing here
// knows a pixel — a Mark's x/y are fractions of the lane, exactly as
// `utils/timeline.js#marksFor` returns them.

import { fromStored } from './scale.js'
import { formatReading } from './format.js'
import { buildFeed } from './feed.js'
import { dayKey, dayName, parseDayKey, windowFor, xOf, hoursMins, runningTotal } from './timeline.js'

/* ==========================================================================
   The day window
   ========================================================================== */

/** Hours the feed's ruler starts at by default (Feed-Timeline.dc.html). */
export const FEED_DAY_START = 6

function timeOf(iso) {
  const t = Date.parse(iso)
  return Number.isFinite(t) ? new Date(t) : null
}

/**
 * The window the Sessions timeline draws.
 *
 * At DAY zoom it is `windowFor('day')` CLIPPED to 06:00–24:00, the artboard's
 * own range (its ruler prints 06:00…21:00 every third hour, which is what the
 * clipped columns' `major` flags give).
 *
 * It widens DOWN when something happened earlier — a 05:40 run is a session,
 * not a rounding error, and a mark clamped to the left edge would lie about
 * when it happened. It never widens up: midnight is the end of the day.
 *
 * At WEEK zoom it is the plain ISO week: seven day columns, all of them
 * labelled, the marks placed by the moment they happened.
 *
 * @param {'day'|'week'} zoom
 * @param {Date} anchor  any moment inside the window
 * @param {Array} items  the window's items (their `createdAt` / `startedAt`)
 * @param {Date} now
 * @returns {{zoom:'day'|'week', start: Date, end: Date, cols: Array}}
 */
export function feedWindow(zoom = 'day', anchor = new Date(), items = [], now = new Date()) {
  if (zoom === 'week') return windowFor('week', anchor, now)
  const base = windowFor('day', anchor, now)
  let first = FEED_DAY_START
  for (const it of items || []) {
    const at = timeOf(it.startedAt) || timeOf(it.createdAt)
    if (!at) continue
    if (dayKey(at) !== dayKey(base.start)) continue
    first = Math.min(first, at.getHours())
  }
  const from = Math.max(0, Math.min(FEED_DAY_START, first))
  const cols = base.cols.slice(from)
  return { zoom: 'day', start: cols[0] ? cols[0].start : base.start, end: base.end, cols }
}

/** The day keys a window covers — what an item's `date` is matched against. */
export function windowDays(win) {
  const out = new Set()
  for (const c of win?.cols || []) out.add(dayKey(c.start))
  return out
}

/** The items that fall inside the drawn window (by their local day). */
export function itemsInWindow(items = [], win) {
  const days = windowDays(win)
  return items.filter((it) => days.has(it.date))
}

/* ==========================================================================
   Reading an item
   ========================================================================== */

/** List and dataset entries carry words as their payload, never a figure. */
export const isTextPayload = (item) => item?.substrate === 'list' || item?.substrate === 'dataset'

function words(s, max = 22) {
  const t = String(s || '').replace(/\s+/g, ' ').trim()
  if (t.length <= max) return t
  return `${t.slice(0, max - 1).trimEnd()}…`
}

/**
 * The ENTRY column: what was logged, as a figure with its unit or as the
 * first words of the note. Readings are never compacted (§I).
 */
export function feedEntryText(item) {
  if (!item) return ''
  if (item.type === 'milestone') return words(item.title || 'step done', 26)
  // ONE elapsed format in the app: h:mm, as the artboards print it and as the
  // personal Log's own entryText writes it (utils/timeline.js#hoursMins).
  if (item.substrate === 'time') return hoursMins(item.value || 0)
  if (item.substrate === 'list') return words(item.choice || item.title || item.note || 'a note', 26)
  if (item.substrate === 'dataset') {
    const f = (item.fields || []).find((x) => x && (x.text || x.choice))
    return words(f?.text || f?.choice || '1 row', 24)
  }
  if (item.substrate === 'game') return words(item.result || 'a match', 20)
  if (item.substrate === 'project') return words(item.title || 'a step', 24)
  if (item.inputMethod === 'toggle') return (item.value || 0) >= 1 ? 'Kept' : 'Missed'
  const real = Math.round(fromStored(item.value || 0, item.scale || 0) * 1000) / 1000
  return formatReading(real, item.unit)
}

/** The quiet second line: the category, the note, the words themselves. */
export function feedDetailText(item) {
  if (!item) return ''
  if (isTextPayload(item)) {
    if (item.substrate === 'dataset') {
      const parts = (item.fields || [])
        .map((f) => f?.text || f?.choice || (f?.value != null ? String(f.value) : ''))
        .filter(Boolean)
      return [item.note, parts.join(' · ')].filter(Boolean).join(' · ')
    }
    return [item.title, item.note].filter(Boolean).join(' — ')
  }
  return [item.choice, item.note].filter(Boolean).join(' · ')
}

/** "@tomas.dev" — or "you" for your own line. */
export function whoOf(item, myDid) {
  if (myDid && item?.actorDid === myDid) return 'you'
  if (item?.actorHandle) return `@${item.actorHandle}`
  if (item?.actorName) return item.actorName
  return item?.actorDid ? `${String(item.actorDid).slice(0, 18)}…` : 'someone'
}

/** "Garden log · Papers" — the track and, for a session, its category. */
export function trackOf(item) {
  const cat = item?.substrate === 'time' ? item.choice : ''
  return `${item?.name || 'a tracker'}${cat ? ` · ${cat}` : ''}`
}

/** The clock a line and a mark are placed at. */
export function clockOf(item) {
  const at = timeOf(item?.startedAt) || timeOf(item?.createdAt)
  if (!at) return ''
  return `${String(at.getHours()).padStart(2, '0')}:${String(at.getMinutes()).padStart(2, '0')}`
}

/* ==========================================================================
   Marks — the lanes of the Sessions timeline
   ========================================================================== */

// Fractions of the feed's 74px lane (Feed-Timeline.dc.html): a session block
// sits 27px down and is 20px tall; a flag's stem and a figure's tick both run
// 22→52. A tick's fixed 3×30 is the renderer's (m40-screens.css).
export const FEED_LANE = {
  blockTop: 27 / 74,
  blockBottom: 47 / 74,
  tickTop: 22 / 74,
  flagTop: 22 / 74,
  flagBottom: 52 / 74,
}

/**
 * One person's marks. Three shapes, all in ink (the lane overrides the tape
 * palette on this screen — a feed lane names a PERSON, not a track):
 *
 *   block (`clip`)  a timed session, start → end
 *   tick            a logged figure
 *   flag            a note or a row, with the first words as its stub
 *
 * A time session whose record carries no `startedAt` is placed backwards from
 * its creation time by its own duration — the AppView does not map the
 * columns yet (see the report's requests).
 *
 * @param {Array} items  feed items for ONE actor, already inside the window
 * @param {object} win   feedDayWindow()
 * @returns {Array} Mark[] in `utils/timeline.js`'s shape
 */
export function marksForItems(items = [], win) {
  const out = []
  // The artboard captions a tick and a flag alike; when two stubs would land
  // on top of each other only the FIRST keeps its words (§E.2). At week zoom
  // a day column is far too narrow for any of them.
  const captions = win?.zoom !== 'week'
  let lastStub = -1
  const room = (x) => {
    if (!captions) return false
    if (lastStub >= 0 && x - lastStub < 0.16) return false
    lastStub = x
    return true
  }
  for (const it of items) {
    const who = whoOf(it)
    const when = clockOf(it)
    const figure = feedEntryText(it)
    const aria = `${who}, ${trackOf(it)}, ${figure}${when ? ` at ${when}` : ''}`
    if (it.substrate === 'time') {
      const end = timeOf(it.endedAt) || timeOf(it.createdAt)
      const secs = Math.max(0, Number(it.value) || 0)
      const start = timeOf(it.startedAt) || (end ? new Date(end.getTime() - secs * 1000) : null)
      if (!start || !end) continue
      out.push({
        id: it.id,
        kind: 'clip',
        x0: xOf(start, win),
        x1: xOf(end, win),
        y0: FEED_LANE.blockTop,
        y1: FEED_LANE.blockBottom,
        aria,
        // The one live thing on screen: a running clip ends at the playhead
        // and carries the record dot (§0 rule 1).
        live: !!it.live,
        backfill: !!it.backfill,
      })
      continue
    }
    const at = timeOf(it.createdAt)
    if (!at) continue
    const x = xOf(at, win)
    if (isTextPayload(it) || it.substrate === 'game' || it.type === 'milestone') {
      out.push({
        id: it.id,
        kind: 'flag',
        x0: x,
        y0: FEED_LANE.flagTop,
        y1: FEED_LANE.flagBottom,
        stub: room(x) ? words(figure, 14) : '',
        aria,
        backfill: !!it.backfill,
      })
      continue
    }
    out.push({
      id: it.id,
      kind: 'tick',
      x0: x,
      y0: FEED_LANE.tickTop,
      index: 0,
      // "3 gl", "10.0 km" — the artboard prints the figure under its tick.
      stub: room(x) ? words(figure, 12) : '',
      aria,
      backfill: !!it.backfill,
    })
  }
  return out
}

/**
 * The lanes: one per person, you first, then everyone else in the order the
 * feed surfaced them (most recent activity first).
 *
 * @returns {Array} [{ key, name, sub, items, mine }]
 */
export function peopleLanes(items = [], { myDid = null, myItems = [] } = {}) {
  const lanes = []
  const byDid = new Map()
  if (myItems.length || myDid) {
    const mine = { key: myDid || 'me', name: 'you', items: [...myItems], mine: true }
    lanes.push(mine)
    if (myDid) byDid.set(myDid, mine)
  }
  for (const it of items) {
    const did = it.actorDid
    if (!did) continue
    let lane = byDid.get(did)
    if (!lane) {
      lane = { key: did, name: whoOf(it, myDid), items: [], mine: false }
      byDid.set(did, lane)
      lanes.push(lane)
    }
    // A person's own entries can arrive from both sides while the AppView is
    // live: keep one line per record.
    if (!lane.items.some((x) => x.id === it.id)) lane.items.push(it)
  }
  for (const l of lanes) {
    l.items.sort((a, b) => String(a.createdAt || '').localeCompare(String(b.createdAt || '')))
    l.sub = `${l.items.length} ${l.items.length === 1 ? 'item' : 'items'}`
  }
  return lanes.filter((l) => l.mine || l.items.length > 0)
}

/* ==========================================================================
   The Log
   ========================================================================== */

/**
 * The feed as `LogDay[]` for `<Log columns="feed">`: days ASCENDING, today
 * last, lines ascending inside a day — the newest line sits at the bottom
 * (§F). Imports never appear here (the AppView excludes `backfill`, and your
 * own items arrive from `buildFeed`, which drops them too).
 *
 * @param {Array} items    feed items (any order)
 * @param {object} opts    { now, myDid, who } — `who: false` drops the WHO
 *                         column (every line is yours: the personal Log)
 * @returns {Array} LogDay[] with `lines[i].item` carrying the source item
 */
export function feedLogDays(items = [], { now = new Date(), myDid = null, who = true } = {}) {
  const days = new Map()
  for (const it of items) {
    const at = timeOf(it.createdAt)
    const key = it.date || (at ? dayKey(at) : null)
    if (!key) continue
    if (!days.has(key)) days.set(key, [])
    days.get(key).push(it)
  }
  const todayKey = dayKey(now)
  const out = []
  for (const [key, rows] of [...days.entries()].sort((a, b) => a[0].localeCompare(b[0]))) {
    rows.sort((a, b) => String(a.createdAt || '').localeCompare(String(b.createdAt || '')))
    const people = new Set(rows.map((r) => r.actorDid).filter(Boolean))
    const isToday = key === todayKey
    out.push({
      key,
      label: dayName(parseDayKey(key)),
      sub: isToday ? '· today' : '',
      count:
        people.size > 1
          ? `${rows.length} marks from ${people.size} people`
          : `${rows.length} ${rows.length === 1 ? 'mark' : 'marks'}`,
      today: isToday,
      lines: rows.map((it) => ({
        id: it.id,
        time: clockOf(it),
        who: who ? whoOf(it, myDid) : undefined,
        track: trackOf(it),
        label: it.color || null,
        entry: feedEntryText(it),
        total: it.total || '',
        live: !!it.live,
        item: it,
      })),
    })
  }
  return out
}

/* ==========================================================================
   Your own records, in the feed's shape
   ========================================================================== */

/**
 * Your own entries as feed items, so the one screen draws both sides: the
 * "you" lane of the timeline, and — while the AppView is dark — the Log of
 * what you have logged yourself.
 *
 * Shaped exactly like `feedService.enrichEntries` returns, plus `total` (a
 * real running total, because your own tracker IS in the local store) and
 * `tracker` / `entry` for the surfaces that can act on them.
 *
 * @param {Array} trackers          the store's trackers
 * @param {object} entriesByTracker the store's entries
 * @param {object} opts             { did, handle, from, to, now }
 */
export function myFeedItems(trackers = [], entriesByTracker = {}, { did = null, handle = null, from = null, to = null, now = new Date() } = {}) {
  const byUri = Object.fromEntries((trackers || []).map((t) => [t.uri, t]))
  const out = []
  for (const g of buildFeed(trackers || [], entriesByTracker || {})) {
    if (from && g.date < from) continue
    if (to && g.date > to) continue
    for (const it of g.items) {
      const t = byUri[it.uri]
      if (!t) continue
      const entry = it.rkey ? (entriesByTracker[it.uri] || []).find((e) => e.rkey === it.rkey) : null
      const ev = entry?.value || {}
      out.push({
        id: it.id,
        uri: entry?.uri || it.uri,
        actorDid: did,
        actorHandle: handle,
        actorName: null,
        actorAvatar: '',
        trackerUri: it.uri,
        substrate: it.substrate,
        inputMethod: it.inputMethod || null,
        name: it.name,
        icon: it.icon || '',
        unit: it.unit || '',
        scale: it.scale || 0,
        color: t.value?.color || null,
        date: it.date,
        createdAt: it.createdAt,
        startedAt: ev.startedAt || null,
        endedAt: ev.endedAt || null,
        value: it.value,
        title: it.title || '',
        note: it.note || '',
        choice: it.choice || '',
        fields: ev.fields || null,
        result: ev.result || '',
        images: it.images || [],
        type: it.type,
        rkey: it.rkey || null,
        total: runningTotal(t, entriesByTracker[it.uri] || [], it.date, now).text,
        mine: true,
        tracker: t,
        entry: entry || null,
      })
    }
  }
  return out
}

/**
 * The running clock, as one live item for the "you" lane.
 *
 * It is not a record yet — it has no entry URI and nothing can be noted or
 * replied to until the clock stops and files it.
 */
export function runningItem(runningTimer, trackers = [], now = new Date(), did = null) {
  if (!runningTimer?.trackerUri) return null
  const t = (trackers || []).find((x) => x.uri === runningTimer.trackerUri)
  if (!t) return null
  const start = timeOf(runningTimer.startedAt)
  if (!start) return null
  const secs = Math.max(0, Math.round((now - start) / 1000))
  return {
    id: `${t.uri}:live`,
    uri: t.uri,
    trackerUri: t.uri,
    actorDid: did,
    substrate: 'time',
    name: t.value?.name || 'Untitled',
    color: t.value?.color || null,
    choice: runningTimer.category || '',
    date: dayKey(start),
    createdAt: now.toISOString(),
    startedAt: runningTimer.startedAt,
    endedAt: now.toISOString(),
    value: secs,
    live: true,
    mine: true,
    total: `${hoursMins(secs)} today`,
  }
}
