// The Friends feed as cards (spec §5 FeedCard, D11, DD5; data-map §3.15, §6.9).
//
// PURE. Feed items (data-map §3.15: the AppView's rows, and your own from
// `feedItem.myFeedItems`) become one card per person per check-in session:
//
// - Your own entries name the check-in occurrence that asked for them
//   (`occurrenceIndex` over your `app.ethogram.checkin` records: the
//   answered trackers that day, and the exact entry URIs list, time and
//   dataset answers carry, D-19), so a card reads "Evening check-in · 8:12 PM".
//   Anyone else's do too, from their own records (hooks/useFriendsOccurrences).
// - What no check-in asked for is grouped by time, one card per sitting
//   (D-59): a person's entries on one day, each within 15 minutes of the one
//   before it. Something logged later is a card of its own, with its own like
//   and replies. A card from a single tracker reads "Run · 8:12 PM", otherwise
//   just the time.
//
// What a person's trackers counted by themselves in a day is a card of its own
// too ("Songs · 4:57 PM"), at the time the index last heard of a count. Such an
// entry is stamped with its day alone (dates.js#isDayOnly) and written again at
// every new count, so it never joins what was logged by hand: it would move
// that card, or split it, and take its thread along.
//
// A yes or no said twice shows once (D-59, `foldRepeats`). A number keeps one
// record a day, but another app can write a second for a day already logged,
// and the same tick with the same note is nothing new: the first stands.
//
// What a card prints follows spec §2.5 and §7: only what was logged, each
// item as a chip on its tracker's colour ("Run 8.4 km", "Water 8 of 8",
// "Meditate"), each note attached to its tracker ("On Run · Canal loop"),
// never a score ("3 of 4"). A recorded miss on a yes/no tracker (a 0) is not
// shown: a friend's card lists what they did. A tracker logged more than once
// in a sitting has a line for each log, with its time ("On Reading 2:01 PM ·
// 25m · Light Bringer"), under one chip: their total where they add up
// ("Reading 45m"), else its name (D-59).
//
// A card's likes and replies hang off one entry, its lead: the earliest item
// (D11 and DD5 hang the thread off the check-in's first answer, and it stays
// put as later answers join the card). What is loaded can still change under
// a card in both directions ("Show older" pulls an earlier entry into it at a
// page boundary; a refresh adds later ones), so a caller passes the leads it
// has already shown (`leads`) and a card keeps the one it had: its lead, its
// id, an open thread and the target of a like all stay put for the visit.
// The like a card shows counts every entry on it (`cardLikes`), so a like
// given on any of them reads as given and Unlike clears it; `cardFigures`
// prints a like or reply figure only where the app actually knows it (never
// a 0 from an AppView that can't answer yet). `cardGate` decides whether the
// viewer may add to them (utils/engagement.js).
//
// Private fields (P8.3, D-26): a card is a broadcast surface, so a form's
// row prints only the columns whose own visibility is public. `rowWords` is
// the one chokepoint (itemNote, entryNames and cardWords all read a row
// through it): a column off your profile or in a private space is simply
// absent, with no sentence of its own. The items already carry only public
// values (feedItem.js); this keeps it so whatever an item holds.
//
// A workout (P8.5, D-28) is a form whose note is its row in its sport's
// words (utils/workout.js#rowFigure over the public columns only: "10.2 km
// · 52:10 · 5:07 /km", a pace only when distance and moving time are both
// public; a friend's swim in your metres or yards); its chip stays its name.
//
// Routes (P8.6, D-28): a card draws one route, the first item on it that
// carries one (the lead first, then the newest): `route` on an item is only
// ever a PUBLIC route (feedItem.js and feedService.js read it through
// fieldPrivacy.js#broadcastRoute), and an item in a space never draws one.
// Its name says the sport, the day and the distance, the distance only from
// a public distance column. A card with no routed item is exactly as before.
//
// Nothing here reads a store, a service or the DOM.

import { fromStored } from './scale.js'
import { formatDurationPadded } from './duration.js'
import { fieldDisplay } from './dataset.js'
import { measuredFigureStored } from './figures.js'
import { itemTracker } from './figureHelpers.js'
import { labelOf } from './labels.js'
import { RESULT_WORD } from './game.js'
import { readOccurrence } from './checkin.js'
import { isSpaceUri } from './spaceUri.js'
import { broadcastFields, fieldOnBroadcast } from './fieldPrivacy.js'
import { isWorkout, routeLabel, rowFigure, rowReading } from './workout.js'
import { countedAt, dayEnd, isDayOnly, routeDayWords } from './dates.js'
import { clockTime } from './timeOfDay.js'
import { unitFor } from './connection.js'
import { canEngage, engagementBlockedReason, FOLLOWS_UNKNOWN, likeCountWithLocal, needsOwnerEdge, needsViewerEdge } from './engagement.js'

/** A sitting ends once a person has logged nothing for this long (minutes). */
export const SESSION_GAP_MIN = 15

const MIN = 60000
const DAY = 86400000
const RATING_WORDS = ['Awful', 'Low', 'Okay', 'Good', 'Great']
const WEEKDAY = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const MONTH = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

const pad2 = (n) => String(n).padStart(2, '0')
const dayOf = (ms) => {
  const d = new Date(ms)
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`
}
const startOfDay = (ms) => {
  const d = new Date(ms)
  d.setHours(0, 0, 0, 0)
  return d.getTime()
}
const parse = (iso) => {
  const t = Date.parse(iso || '')
  return Number.isFinite(t) ? t : null
}

/**
 * When an item was logged, in ms: its `createdAt` (a session's is its stop),
 * else its end or start, else noon on its day; null when nothing parses. One
 * stamped with its day alone is when it was counted (dates.js#countedAt), or
 * the end of its day where the index only heard of it after that.
 */
export function itemTime(item) {
  if (!item) return null
  if (isDayOnly(item) && parse(item.indexedAt) != null) return countedAt(item) ?? dayEnd(item.date)
  return parse(item.createdAt) ?? parse(item.endedAt) ?? parse(item.startedAt) ?? (item.date ? parse(`${item.date}T12:00:00`) : null)
}

// ---- which view Friends opens on (D-65) --------------------------------------

/** How long the people you follow can have logged nothing before Friends opens on All. */
export const QUIET_DAYS = 3

/** The newest of some items, in ms (`itemTime`), or null. */
export function newestTime(items = []) {
  let max = null
  for (const it of items || []) {
    const t = itemTime(it)
    if (t != null && (max == null || t > max)) max = t
  }
  return max
}

/**
 * Why All should stand in for Following, or null while Following has something
 * to show: 'nobody' (you follow no one here) or 'quiet' (nobody you follow has
 * logged anything in QUIET_DAYS). `following` is how many you follow, `newest`
 * when the newest thing any of them logged was. Ask only of a read that came
 * back: a failed one, or one made offline, says nothing (architecture rule 9).
 */
export function quietFollowing({ following = 0, newest = null, now = new Date() } = {}) {
  if (!following) return 'nobody'
  return newest == null || +now - newest > QUIET_DAYS * 86400000 ? 'quiet' : null
}

/** The line over All while it stands in for Following: why it is All you see. */
export function standInWords(why) {
  if (why === 'nobody') return 'You don’t follow anyone yet, so this is everyone.'
  return why === 'quiet' ? 'Nothing new in Following, so this is everyone.' : ''
}

/**
 * "8:12 PM" today, "Yesterday 8:12 PM", "Sat 8:12 PM" within the week, else
 * "12 Oct 8:12 PM" (with the year when it differs).
 */
export function whenWords(ms, now = new Date()) {
  if (!Number.isFinite(ms)) return ''
  return [dayBefore(ms, now), clockTime(new Date(ms))].filter(Boolean).join(' ')
}

// The day of `ms` as whenWords says it: '' today, "Yesterday", "Sat", "12 Oct".
function dayBefore(ms, now) {
  const d = new Date(ms)
  const nowMs = now instanceof Date ? now.getTime() : Number(now)
  const today = startOfDay(nowMs)
  const day = startOfDay(ms)
  if (day === today) return ''
  // Whole days back, rounded so a DST change can't make yesterday 0.96 days ago.
  const back = Math.round((today - day) / DAY)
  if (back === 1) return 'Yesterday'
  if (back > 1 && back < 7) return WEEKDAY[d.getDay()]
  const year = d.getFullYear() !== new Date(nowMs).getFullYear() ? ` ${d.getFullYear()}` : ''
  return `${d.getDate()} ${MONTH[d.getMonth()]}${year}`
}

/** "Evening" → "Evening check-in"; a name that already says check-in is kept. */
export function checkinWords(name) {
  const n = String(name || '').trim()
  if (!n) return 'Check-in'
  return /check-?in/i.test(n) ? n : `${n} check-in`
}

/** A scaled amount with its unit, at the tracker's precision: "8.4 km", "12.0 km", "8 glasses". */
export function amountText(stored, scale = 0, unit = '') {
  const sc = Math.max(0, Math.min(6, Math.round(Number(scale) || 0)))
  const real = fromStored(Number(stored) || 0, sc)
  const digits = Math.min(sc, 2)
  const n = real.toLocaleString(undefined, { minimumFractionDigits: digits, maximumFractionDigits: digits })
  return unit ? `${n} ${unit}` : n
}

/**
 * The words after a tracker's name on its chip ("8.4 km", "8 of 8", "40m",
 * "Good"), '' when the name alone says it (a yes/no done, a list or dataset
 * entry, whose words are notes), or null when the item isn't shown at all
 * (a recorded miss on a yes/no tracker).
 *
 * Optional decorations a caller may put on an item it knows the tracker of
 * (your own): `target` (a counter's daily target, real), `ratingLabels` and
 * `ratingMin` (the label list starts at the rating's min).
 */
export function itemReading(item) {
  if (!item) return null
  if (item.type === 'milestone') return item.title || 'A step'
  switch (item.substrate) {
    case 'time':
      return formatDurationPadded(item.value || 0)
    case 'list':
      return item.choice || ''
    case 'dataset':
      return ''
    case 'game':
      return item.result ? RESULT_WORD[item.result] || '' : ''
    case 'project':
      return item.title || ''
    default:
      break
  }
  const v = Number(item.value)
  if (item.inputMethod === 'toggle') return v >= 1 ? '' : null
  if (!Number.isFinite(v)) return ''
  if (item.inputMethod === 'rating') {
    const labels = Array.isArray(item.ratingLabels) ? item.ratingLabels : null
    const min = Number.isFinite(Number(item.ratingMin)) ? Number(item.ratingMin) : 1
    if (labels && labels[v - min]) return String(labels[v - min])
    if (!labels && v >= 1 && v <= 5 && !item.scale) return RATING_WORDS[v - 1]
    return amountText(v, item.scale, '')
  }
  const target = Number(item.target)
  if (item.inputMethod === 'counter' && Number.isFinite(target) && target > 0) {
    return `${amountText(v, item.scale, '')} of ${target.toLocaleString()}`
  }
  // A measured amount reads in the reader's units: someone's 5.23 km run is
  // "3.25 mi" to a reader on imperial (D-25). One of what a source counts is
  // singular: "1 post".
  const holder = itemTracker(item)
  return measuredFigureStored(holder, v) ?? amountText(v, item.scale, unitFor(holder, fromStored(v, item.scale || 0)))
}

/**
 * The note words an item carries, attached to its tracker on the card, or ''.
 * A workout's is its row in its sport's words, from its public columns only
 * ("10.2 km · 52:10 · 5:07 /km"), then the note.
 */
export function itemNote(item) {
  if (!item) return ''
  const note = String(item.note || '').trim()
  if (item.substrate === 'list') return [String(item.title || '').trim(), note].filter(Boolean).join(' · ')
  const holder = item.substrate === 'dataset' ? itemTracker(item) : null
  if (holder && isWorkout(holder)) {
    const row = rowFigure(holder, { value: { fields: broadcastFields(holder, item.fields || []) } }) || ''
    return [row, note].filter(Boolean).join(' · ')
  }
  if (item.substrate === 'dataset') {
    const schema = Array.isArray(item.fieldSchema) ? item.fieldSchema : []
    const row = schema.length ? rowWords(schema, item.fields || [], itemTracker(item)) : ''
    return [row, note].filter(Boolean).join(' · ')
  }
  return note
}

/**
 * A dataset row in words, as the check-in's workout card prints one: its
 * words first, then the plain figures joined with × ("5 × 5"), then the
 * figures with a unit: "Squat · 5 × 5 · 80 kg". '' without a schema.
 * `holder` is the tracker the row belongs to (a feed item's is
 * figureHelpers.js#itemTracker), so a measured column reads in the reader's
 * units ("80.0 kg", "176.4 lb"); a measured column always has a unit, so it
 * stays with the figures that carry one. Only the columns a broadcast
 * surface may print (fieldPrivacy.js#fieldOnBroadcast: their own visibility
 * public, never a tracker in a space): an unlisted or a private column is
 * left out, whatever value the row holds for it.
 */
export function rowWords(schema = [], fields = [], holder = null) {
  const byKey = {}
  for (const fv of fields || []) if (fv?.key) byKey[fv.key] = fv
  const words = []
  const plain = []
  const rest = []
  for (const f of schema || []) {
    if (!f || !fieldOnBroadcast(holder, f)) continue
    const text = fieldDisplay(f, byKey[f.key], holder)
    if (!text) continue
    if (f.type === 'text' || f.type === 'choice') words.push(text)
    else if (f.type === 'number' && !f.unit) plain.push(text)
    else rest.push(text)
  }
  return [...words, plain.join(' × '), ...rest].filter(Boolean).join(' · ')
}

/* ==========================================================================
   Your own check-in occurrences
   ========================================================================== */

/**
 * A lookup from one of your feed items to the check-in occurrence that asked
 * for it: `(item) => { key, name, at, date } | null`. `records` are your
 * occurrence records (the store's `checkinRecords`), `config` the check-ins
 * singleton (its `value.checkins` names them).
 *
 * An entry the occurrence lists by URI belongs to it (list, time and dataset
 * answers, D-19). Any other entry of an answered tracker belongs when it was
 * logged between the occurrence's start and finish (five minutes either
 * side). That holds for a number too: its one entry a day is rewritten in
 * place, and a re-log later in the day stamps a new `createdAt`, so the
 * evening's 5 glasses never read as the morning check-in's answer. A number
 * entry with no `createdAt` at all falls back to the occurrence that
 * answered its tracker that day.
 */
export function occurrenceIndex(records = [], config = null) {
  const list = config?.value?.checkins || config?.checkins || []
  const names = new Map((Array.isArray(list) ? list : []).filter((c) => c && c.id).map((c) => [c.id, c.name]))
  const byEntry = new Map()
  const byTrackerDay = new Map()
  const spans = []
  const occs = (records || []).map((r) => readOccurrence(r)).filter(Boolean)
  occs.sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : a.n - b.n))
  for (const o of occs) {
    const at = o.finishedAt || o.startedAt || null
    const occ = { key: o.rkey, name: checkinWords(names.get(o.checkin) || o.checkin), at, date: o.date, checkin: o.checkin }
    for (const u of o.entries) byEntry.set(u, occ)
    for (const t of o.answered) {
      byTrackerDay.set(`${t}|${o.date}`, occ)
      const from = parse(o.startedAt)
      const to = parse(o.finishedAt)
      if (from != null) spans.push({ tracker: t, from: from - 5 * MIN, to: (to ?? from + 30 * MIN) + 5 * MIN, occ })
    }
  }
  return (item) => {
    if (!item) return null
    if (item.uri && byEntry.has(item.uri)) return byEntry.get(item.uri)
    const tracker = item.trackerUri
    if (!tracker) return null
    const number = item.substrate === 'number' || !item.substrate
    const stamped = parse(item.createdAt)
    if (number && stamped == null) return byTrackerDay.get(`${tracker}|${item.date}`) || null
    const t = number ? stamped : itemTime(item)
    if (t == null) return null
    const hit = spans.find((s) => s.tracker === tracker && t >= s.from && t <= s.to && (!number || s.occ.date === item.date))
    return hit ? hit.occ : null
  }
}

/* ==========================================================================
   Cards
   ========================================================================== */

// What makes a tick the same one said again: whose, which tracker, which day
// and the same note. null for anything else, a recorded miss included.
function repeatKey(it) {
  const yes = (it.substrate === 'number' || !it.substrate) && it.inputMethod === 'toggle' && Number(it.value) >= 1
  return yes && it.trackerUri && it.date ? JSON.stringify([it.actorDid || '', it.trackerUri, it.date, itemNote(it)]) : null
}

// The rows with each yes or no shown once. The one a check-in asked for
// stands, so its card keeps its answer; then one already shown as a lead, so a
// card stays put for the visit; then the earliest.
function foldRepeats(rows, leads) {
  const shown = (r) => !!(leads && r.it.uri && leads.has(r.it.uri))
  const over = (a, b) => (!!a.occ !== !!b.occ ? !!a.occ : shown(a) !== shown(b) ? shown(a) : a.t < b.t)
  const kept = new Map()
  const keys = rows.map((r) => repeatKey(r.it))
  rows.forEach((r, i) => {
    const k = keys[i]
    if (k && (!kept.has(k) || over(r, kept.get(k)))) kept.set(k, r)
  })
  return kept.size ? rows.filter((r, i) => !keys[i] || kept.get(keys[i]) === r) : rows
}

/**
 * Feed items as cards, newest first: one per person per check-in occurrence
 * (`occurrenceOf(item)`, for the items that have one), else per person per
 * sitting: entries on one day, each within `gapMin` minutes of the one before
 * it. It is measured from a card's earliest entry back, so something newer
 * never splits a card already shown. `gapMin: Infinity` keeps a person's
 * entries on one card whenever they were logged (a card's own entries, handed
 * to its page). What was counted for them in a day (dates.js#isDayOnly) is one
 * card, apart from the rest. A yes or no said twice shows once (`foldRepeats`).
 *
 * Each card: `{ id, actorDid, actorHandle, actorName, actorAvatar,
 * actorSupporter, occ, items (oldest first), lead, newest, oldest, at }`
 * (`actorSupporter`: true when any of its items says the person supports
 * the app, feedService#enrichEntries' flag, for the badge beside the name;
 * false when the AppView's rows say not, which is also what they say when
 * their supporter read failed, so a false is "not proven", never primed into
 * hooks/useSupporters; null when no item came with it), where `newest`, `oldest`
 * and `at` are ms; `at` is the time the card prints (its check-in's finish,
 * else its newest item's) and the order cards come in. The lead is the item a
 * caller showed as a lead before (`leads`, a Set of entry URIs), else
 * `firstLead`'s. Items with no time are dropped.
 */
export function clusterItems(items = [], { occurrenceOf = () => null, gapMin = SESSION_GAP_MIN, leads = null } = {}) {
  const gap = gapMin * MIN
  const sitting = (c, t) => gap === Infinity || (dayOf(c.oldest) === dayOf(t) && c.oldest - t <= gap)
  const all = []
  for (const it of items || []) {
    const t = itemTime(it)
    if (t == null) continue
    all.push({ it, t, occ: occurrenceOf(it) || null })
  }
  const rows = foldRepeats(all, leads).sort((a, b) => b.t - a.t)
  const cards = []
  const lastFree = new Map() // actor → the most recent card of theirs with no occurrence
  const byOcc = new Map() // actor|occ key → card
  const counted = new Map() // actor|day → the card of what was counted for them that day
  for (const r of rows) {
    const actor = r.it.actorDid || ''
    const day = !r.occ && gap !== Infinity && isDayOnly(r.it) ? `${actor}|${r.it.date}` : null
    let card = null
    if (r.occ) {
      card = byOcc.get(`${actor}|${r.occ.key}`) || null
    } else if (day) {
      card = counted.get(day) || null
    } else {
      const c = lastFree.get(actor)
      if (c && sitting(c, r.t)) card = c
    }
    if (!card) {
      card = {
        actorDid: r.it.actorDid || null,
        actorHandle: r.it.actorHandle || null,
        actorName: r.it.actorName || null,
        actorAvatar: r.it.actorAvatar || '',
        actorSupporter: typeof r.it.actorSupporter === 'boolean' ? r.it.actorSupporter : null,
        occ: r.occ,
        items: [],
        newest: r.t,
        oldest: r.t,
      }
      cards.push(card)
      if (r.occ) byOcc.set(`${actor}|${r.occ.key}`, card)
      else if (day) counted.set(day, card)
      else lastFree.set(actor, card)
    }
    card.items.unshift(r.it)
    card.oldest = Math.min(card.oldest, r.t)
    card.newest = Math.max(card.newest, r.t)
    if (!card.actorName && r.it.actorName) card.actorName = r.it.actorName
    if (!card.actorHandle && r.it.actorHandle) card.actorHandle = r.it.actorHandle
    if (!card.actorAvatar && r.it.actorAvatar) card.actorAvatar = r.it.actorAvatar
    if (r.it.actorSupporter === true) card.actorSupporter = true
    else if (r.it.actorSupporter === false && card.actorSupporter == null) card.actorSupporter = false
  }
  for (const c of cards) {
    c.lead = (leads && leads.size ? c.items.find((i) => i.uri && leads.has(i.uri)) : null) || firstLead(c.items)
    c.id = `${c.actorDid || ''}|${c.occ ? c.occ.key : c.lead.id || c.lead.uri}`
    c.at = cardTime(c)
  }
  cards.sort((a, b) => b.at - a.at || b.newest - a.newest)
  return cards
}

// The item a card's likes and replies hang off where none was shown as it yet:
// the earliest, or, on a card of automatic figures, the same one whichever was
// counted again since (the first by address), so a reply never leaves the card.
function firstLead(items) {
  return isDayOnly(items[0]) ? items.reduce((a, b) => (String(b.uri || b.id) < String(a.uri || a.id) ? b : a)) : items[0]
}

/** The moment a card prints: its check-in's finish (else start), else its newest item's. */
function cardTime(card) {
  return (card?.occ?.at ? parse(card.occ.at) : null) ?? card?.newest ?? 0
}

// When a card was, in words: whenWords, or the day alone ("Today", "Sat") for
// automatic figures nobody can say the time of (dates.js#countedAt).
function cardWhen(card, now) {
  const last = card?.items?.[card.items.length - 1]
  if (card?.occ?.at || !isDayOnly(last) || countedAt(last) != null) return whenWords(cardTime(card), now)
  return dayBefore(parse(`${last.date}T12:00:00`), now) || 'Today'
}

/**
 * The like a card shows, over every entry on it: `{ liked, count, likedUris }`.
 * `liked` is true when you like any of them (your local likes, so a fresh tap
 * counts at once); `count` adds each entry's likes with your tap folded in
 * (`likeCountWithLocal`); `likedUris` are the entries you like, which Unlike
 * clears. An entry with no URI (a project step, a running clock) counts nothing.
 * `known` and `unliked` are likeCountWithLocal's (false until the store has
 * read your likes; what you took back this session).
 */
export function cardLikes(card, likes = [], { known = true, unliked = null } = {}) {
  let count = 0
  const likedUris = []
  for (const it of card?.items || []) {
    if (!it?.uri || it.live || it.type === 'milestone') continue
    const r = likeCountWithLocal(it, likes, it.uri, { known, unliked })
    count += r.count
    if (r.liked) likedUris.push(it.uri)
  }
  return { liked: likedUris.length > 0, count, likedUris }
}

/** Can an item take likes and replies at all (an entry with a URI, not a running clock or a project step)? */
export const answerableItem = (it) => !!it?.uri && !it.live && it.type !== 'milestone'

/** Has the AppView given this item its counts (a feed row has them; a store or PDS read doesn't)? */
export const hasCounts = (it) => typeof it?.likeCount === 'number'

/**
 * Items with the counts read for them since (`counts`, a Map from entry URI
 * to `{ likeCount, likedByMe, commentCount }`) filled in, for the ones that
 * came without. An item that has its own keeps them. Returns the same array
 * when there is nothing to fill.
 */
export function withCounts(items = [], counts = null) {
  if (!counts || !counts.size) return items
  let changed = false
  const out = (items || []).map((it) => {
    const c = it?.uri && !hasCounts(it) ? counts.get(it.uri) : null
    if (!c) return it
    changed = true
    return { ...it, likeCount: Number(c.likeCount) || 0, likedByMe: !!c.likedByMe, commentCount: Number(c.commentCount) || 0 }
  })
  return changed ? out : items
}

/**
 * The figures a card prints beside its like and reply buttons:
 * `{ liked, likedUris, likes, replies }`, where `likes` and `replies` are a
 * number, or null when the app doesn't know it (the button then shows no
 * figure). `liked` and `likedUris` are `cardLikes`'.
 *
 * - `known`: the AppView has answered this session (hooks/useFriendsAppView).
 *   Until it has, an empty answer reads the same as an AppView that isn't
 *   indexing yet, and other people's likes can't be read at all, so both are
 *   null, as the profile's counts are.
 * - `thread`: the open thread's reading (`{ likeCount, replies, loaded }`,
 *   FeedThread), trusted once `loaded`: the lead's likes and the replies are
 *   then the thread's own, and the other entries' likes are added to them.
 * - Without a loaded thread the card's own counts stand, unless the lead came
 *   without any (an entry read from the store or its PDS: `needThread`), when
 *   they wait for the thread.
 * - `countsReady`: false while the other entries' counts are still being
 *   read (the activity page), so the like figure waits rather than printing
 *   the lead's alone.
 * - `threadCount`: the replies an inline thread showed before it closed.
 */
export function cardFigures(card, likes = [], { known = true, likesKnown = true, unliked = null, thread = null, needThread = false, countsReady = true, threadCount = 0 } = {}) {
  const agg = cardLikes(card, likes, { known: likesKnown, unliked })
  const base = { liked: agg.liked, likedUris: agg.likedUris }
  if (!known) return { ...base, likes: null, replies: null }
  const lead = card?.lead
  if (thread && thread.loaded) {
    const leadOwn = answerableItem(lead) ? likeCountWithLocal(lead, likes, lead.uri, { known: likesKnown, unliked }).count : 0
    // The thread's own word on your like of the lead (the AppView's, until the store has read yours).
    const leadLiked = !!thread.liked && answerableItem(lead)
    return {
      ...base,
      liked: base.liked || leadLiked,
      likedUris: leadLiked && !base.likedUris.includes(lead.uri) ? [...base.likedUris, lead.uri] : base.likedUris,
      likes: countsReady ? Math.max(0, agg.count - leadOwn + (Number(thread.likeCount) || 0)) : null,
      replies: Math.max(0, Number(thread.replies) || 0),
    }
  }
  if (needThread) return { ...base, likes: null, replies: null }
  return {
    ...base,
    likes: countsReady ? agg.count : null,
    replies: Math.max(Number(lead?.commentCount) || 0, Number(threadCount) || 0),
  }
}

/** "Run", "Run and Water", "Run, Water and Stretch". */
export function listWords(names = []) {
  const n = (names || []).filter(Boolean)
  if (n.length <= 1) return n[0] || ''
  return `${n.slice(0, -1).join(', ')} and ${n[n.length - 1]}`
}

/** "share, report or block": the choices behind a More button, for its name. */
export const orWords = (w = []) => (w.length > 2 ? `${w.slice(0, -1).join(', ')} or ${w.at(-1)}` : w.join(' or '))

/**
 * Names for the entries on one card that tell them apart in a menu, aligned
 * with `items`: `{ short, long }`. `long` is the tracker and what was logged
 * ("Run 8.4 km", "Stretch"); `short` is the tracker alone ("Run"). Where two
 * entries would read the same (two rows of one workout, two sessions), the
 * short name takes the long one, then the first words of the note ("Strength:
 * Squat"), then a count ("Garden log (2)").
 */
export function entryNames(items = []) {
  const list = (items || []).map((it) => {
    const name = it?.name || 'A tracker'
    const reading = itemReading(it)
    return { name, long: reading ? `${name} ${reading}` : name, note: String(itemNote(it) || '').split(' · ')[0].trim() }
  })
  const dupes = (key) => {
    const n = new Map()
    for (const x of list) n.set(x[key], (n.get(x[key]) || 0) + 1)
    return (x) => n.get(x[key]) > 1
  }
  const nameTwice = dupes('name')
  const longTwice = dupes('long')
  for (const x of list) {
    x.short = nameTwice(x) ? x.long : x.name
    if (longTwice(x) && x.note) {
      x.long = `${x.long}: ${x.note}`
      x.short = x.long
    }
  }
  const seen = new Map()
  const stillTwice = dupes('long')
  return list.map((x) => {
    if (!stillTwice(x)) return { short: x.short, long: x.long }
    const k = (seen.get(x.long) || 0) + 1
    seen.set(x.long, k)
    return { short: `${x.short} (${k})`, long: `${x.long} (${k})` }
  })
}

/**
 * The one privacy sentence on your own card (spec §7), from the names of
 * its entries that are off your profile (`off`) out of `total` entries on
 * the card: undefined when none is, "This check-in is off your profile.
 * Replies are public." when all are, else "Mood is off your profile. The
 * rest, and replies, are public."
 */
export function offProfileWords(off = [], total = 0) {
  const names = (off || []).filter(Boolean)
  if (!names.length) return undefined
  if (names.length >= total) return 'This check-in is off your profile. Replies are public.'
  return `${listWords(names)} ${names.length === 1 ? 'is' : 'are'} off your profile. The rest, and replies, are public.`
}

/** An item's colour, as its chip wears it. */
export const colorOfItem = (item) => labelOf(item?.color) || 'grey'

// A route's day in its name (dates.js#routeDayWords), still read from here.
export { routeDayWords }

/**
 * The route a card draws: `{ polyline, color, label }` from the first item
 * on it carrying a route (the lead first, then the newest), else null. An
 * item's `route` is a public route's polyline already; one in a space is
 * never drawn. The label is "Route of the run on Saturday, 10.2 km", the
 * distance read only from a public distance column (left out otherwise).
 */
export function cardRoute(card, now = new Date()) {
  const items = card?.items || []
  const lead = card?.lead
  const order = [lead, ...[...items].reverse().filter((i) => i !== lead)]
  const it = order.find((i) => i && typeof i.route === 'string' && i.route && !isSpaceUri(i.uri) && !isSpaceUri(i.trackerUri))
  if (!it) return null
  const holder = itemTracker(it)
  const distance = rowReading(holder, { value: { fields: broadcastFields(holder, it.fields || []) } })?.distanceText || ''
  return { polyline: it.route, color: colorOfItem(it), label: routeLabel(holder, { day: routeDayWords(it.date, now), distance }) }
}

/**
 * What a card prints: `{ meta, chips: [{ id, text, color }], notes: [{ id,
 * tracker, color, text }], shown, route? }`. `meta` is "Evening check-in ·
 * 8:12 PM", "Run · 8:12 PM" (one tracker) or "8:12 PM"; "Songs · Yesterday"
 * for automatic figures whose day was over when they were last counted. Chips
 * are in the order things were logged, one per tracker; `shown` is false when
 * nothing on the card is worth showing (only recorded misses). `route`
 * (`cardRoute`) only when an item on it carries a public route.
 *
 * `notes` are what was written, each on its tracker. A tracker logged more
 * than once has a line for every log, written on or not: when it was, its
 * reading, its note ("2:01 PM · 25m · Light Bringer"), and its chip then says
 * their total (time) or only its name. The times are left out where they would
 * all read the same (a workout's rows, answered together).
 */
export function cardWords(card, now = new Date()) {
  const chips = []
  const logs = []
  const byTracker = new Map()
  for (const it of card?.items || []) {
    const reading = itemReading(it)
    if (reading === null) continue
    const key = it.type === 'milestone' ? `${it.trackerUri || it.uri}|${it.id}` : it.trackerUri || it.uri || it.id
    let chip = byTracker.get(key)
    if (!chip) {
      chip = { id: it.id || it.uri || key, name: it.name || 'A tracker', color: colorOfItem(it), item: it, logs: [] }
      byTracker.set(key, chip)
      chips.push(chip)
    }
    const log = { it, chip, reading, time: isDayOnly(it) ? '' : clockTime(itemTime(it)) }
    chip.logs.push(log)
    logs.push(log)
  }
  for (const c of chips) c.timed = new Set(c.logs.map((l) => l.time).filter(Boolean)).size > 1
  const out = chips.map((c) => {
    const reading = c.item.substrate === 'time' ? formatDurationPadded(c.logs.reduce((n, l) => n + (Number(l.it.value) || 0), 0)) : c.logs.length > 1 ? '' : c.logs[0].reading
    return { id: c.id, text: reading ? `${c.name} ${reading}` : c.name, color: c.color }
  })
  const notes = []
  for (const { it, chip, reading, time } of logs) {
    const note = itemNote(it)
    const text = chip.logs.length > 1 ? [chip.timed ? time : '', reading, note].filter(Boolean).join(' · ') : note
    if (text) notes.push({ id: `${it.id || it.uri}-note`, tracker: it.name || 'A tracker', color: colorOfItem(it), text })
  }
  const when = cardWhen(card, now)
  let meta = when
  if (card?.occ) meta = `${card.occ.name} · ${when}`
  else if (out.length === 1 && chips[0]) meta = `${chips[0].name} · ${when}`
  const route = cardRoute(card, now)
  return { meta, chips: out, notes, shown: out.length > 0 || notes.length > 0, ...(route ? { route } : {}) }
}

// Which chip an item's words belong to: one a tracker, and one a project step.
const chipKey = (it) => (it.type === 'milestone' ? `${it.trackerUri || it.uri}|${it.id}` : it.trackerUri || it.uri || it.id)
const idOfItem = (it) => it.id || it.uri || chipKey(it)

/**
 * The chip a press on a card belongs to, by its id in `cardWords`: a chip's
 * own, or a note's (the line under the chips that says more of it). null when
 * the card doesn't hold it (any more).
 */
export function chipIdOf(card, id) {
  const shown = (card?.items || []).filter((i) => itemReading(i) !== null)
  const it = shown.find((i) => idOfItem(i) === id || `${idOfItem(i)}-note` === id)
  return it ? idOfItem(shown.find((i) => chipKey(i) === chipKey(it))) : null
}

/** The chip whose route the card draws (`cardRoute`), or null. */
export function routeChipOf(card, now = new Date()) {
  const line = cardRoute(card, now)?.polyline
  const it = line ? (card.items || []).find((i) => i.route === line) : null
  return it ? chipIdOf(card, idOfItem(it)) : null
}

// One log of a tracker's, for its sheet: `figure`, what reads as an amount
// ("8.4 km", "25m", "Good", "Won", "Done" for a yes, which its chip says by the
// name alone), `head`, what reads as a title (a note's choice and title, a
// form's row, a session's category, a project's step), and its note.
function logOf(it) {
  const note = String(it.note || '').trim()
  const reading = itemReading(it)
  if (it.type === 'milestone' || it.substrate === 'project') return { figure: '', head: reading, note: '' }
  if (it.substrate === 'time') return { figure: reading, head: String(it.choice || '').trim(), note }
  if (it.substrate === 'list') return { figure: '', head: [reading, String(it.title || '').trim()].filter(Boolean).join(' · '), note }
  if (it.substrate === 'dataset') return { figure: '', head: itemNote({ ...it, note: '' }), note }
  return { figure: reading || (it.inputMethod === 'toggle' ? 'Done' : ''), head: '', note }
}

/**
 * What a press on one of a card's chips opens (spec §6 "What a friend logged"):
 * everything the card holds of that one tracker, or null when it holds none.
 *
 *   { id, item, items, trackerUri, substrate, name, color, when, figure,
 *     lines: [{ id, head, text }], route?, others, record }
 *
 * - `items`: the card's items it is made of, `item` among them.
 * - `when`: "Evening check-in · 8:12 PM", else the time alone: the sheet's title
 *   says the tracker, as the card's line does where it has only one.
 * - `figure`: "8.4 km", "Done"; sessions' total where there are several; ''
 *   where nothing adds up (notes, a form's rows, several logs of a number).
 * - `lines`: what was written and, for several logs, a line each that begins
 *   with its time, left out where every one of them would say the same minute
 *   (a workout's rows, answered together).
 * - `route`: as `cardRoute`, of this tracker's own items.
 * - `others`: does the card hold another tracker's too, so its replies are to
 *   more than this?
 * - `record`: the tracker's public record, where the item came with one.
 *
 * It says no more than the card may: a form's columns through `rowWords`, a
 * route through `cardRoute`.
 */
export function cardLog(card, id, now = new Date()) {
  const chip = chipIdOf(card, id)
  if (!chip) return null
  const shown = card.items.filter((i) => itemReading(i) !== null)
  const item = shown.find((i) => idOfItem(i) === chip)
  const items = shown.filter((i) => chipKey(i) === chipKey(item))
  const logs = items.map((it) => ({ id: idOfItem(it), ...logOf(it), time: isDayOnly(it) ? '' : clockTime(itemTime(it)) }))
  const several = logs.length > 1
  const timed = new Set(logs.map((l) => l.time).filter(Boolean)).size > 1
  const total = item.substrate === 'time' ? formatDurationPadded(items.reduce((n, i) => n + (Number(i.value) || 0), 0)) : ''
  const lines = logs
    .map((l) => ({ id: l.id, head: (several ? [timed ? l.time : '', l.figure, l.head] : [l.head]).filter(Boolean).join(' · '), text: l.note }))
    .filter((l) => l.head || l.text)
  const when = cardWhen(card, now)
  const route = cardRoute({ items, lead: items.includes(card.lead) ? card.lead : items[0] }, now)
  return {
    id: chip,
    item,
    items,
    trackerUri: item.trackerUri || null,
    substrate: item.substrate || 'number',
    name: item.name || 'A tracker',
    color: colorOfItem(item),
    when: card.occ ? `${card.occ.name} · ${when}` : when,
    figure: several ? total : logs[0].figure,
    lines,
    ...(route ? { route } : {}),
    others: shown.length > items.length,
    record: item.trackerRecord || item.tracker?.value || null,
  }
}

/**
 * May the viewer like and reply to a card? `{ allowed, reason, needsEdge }`.
 * The lead item's tracker sets the mode (null means everyone). An item in a
 * space, a running clock or a project step has nothing public to answer.
 * `edge` is the owner-to-viewer follow (true, false, or null for unknown,
 * which denies the modes that need it); `follows(did)` is your local follow,
 * and `own` hooks/useOwnRecords's word on the store's follows: until it is
 * 'known' a gate that needs your follow, and doesn't find it, says why it
 * waits (FOLLOWS_UNKNOWN) rather than that you don't follow them. With no
 * viewer (signed out, a public page: P6.19) nothing is allowed and nothing
 * is said: a like or a reply needs an account, and the page's bar is the
 * way to one.
 */
export function cardGate(card, { viewerDid = null, follows = () => false, edge = null, own = 'known' } = {}) {
  const lead = card?.lead
  if (!viewerDid || !lead || !lead.uri || lead.live || lead.type === 'milestone') return { allowed: false, reason: '', needsEdge: false }
  if (isSpaceUri(lead.uri)) return { allowed: false, reason: 'Likes and replies aren’t available in a private space yet.', needsEdge: false }
  const ownerDid = card.actorDid
  const mode = lead.engagement || 'everyone'
  const mine = !!viewerDid && ownerDid === viewerDid
  const needsEdge = !mine && needsOwnerEdge(mode)
  const allowed = canEngage({
    ownerDid,
    viewerDid,
    mode,
    rel: { viewerFollowsOwner: !!follows(ownerDid), ownerFollowsViewer: edge },
  })
  const waits = !allowed && !!viewerDid && !mine && own !== 'known' && needsViewerEdge(mode) && !follows(ownerDid) && !(mode === 'mutuals' && edge === false)
  if (waits) return { allowed: false, reason: FOLLOWS_UNKNOWN[own] || '', needsEdge }
  return { allowed, reason: allowed ? '' : engagementBlockedReason(mode) || 'Responses are limited here.', needsEdge }
}

/* ==========================================================================
   Your own items in the feed
   ========================================================================== */

/**
 * The AppView's items with your own (from the store) merged in, so what you
 * just logged shows at once, offline too, and the feed isn't empty of you
 * while the AppView is dark. An item the AppView already has keeps your
 * store's words (the check-in it came from, its target) and takes the
 * AppView's counts. Deduped by entry URI.
 */
export function mergeOwnItems(appItems = [], ownItems = []) {
  const own = new Map()
  for (const o of ownItems || []) if (o?.uri) own.set(o.uri, o)
  const seen = new Set()
  const out = []
  for (const a of appItems || []) {
    if (!a) continue
    const o = a.uri ? own.get(a.uri) : null
    if (o) {
      seen.add(a.uri)
      out.push({
        ...o,
        likeCount: a.likeCount,
        likedByMe: a.likedByMe,
        commentCount: a.commentCount,
        indexedAt: a.indexedAt,
        engagement: a.engagement ?? o.engagement ?? null,
        actorName: o.actorName || a.actorName,
        actorHandle: o.actorHandle || a.actorHandle,
        actorAvatar: o.actorAvatar || a.actorAvatar,
        // Only the AppView's row knows who supports the app.
        actorSupporter: a.actorSupporter ?? o.actorSupporter,
      })
    } else {
      out.push(a)
    }
  }
  for (const o of ownItems || []) if (o?.uri && !seen.has(o.uri)) out.push(o)
  return out
}

/** How many of your own check-ins You shows at first, and how many more Show older brings. */
export const OWN_PAGE = 40

/**
 * Your own check-ins for your own profile (You): `{ items, older }`. The
 * store has them all, so they are shown by how many there are and never by
 * how long ago: someone who logs once a month still sees their check-ins.
 * The newest `want` of them, and the rest of the last one's day, so a
 * check-in is never cut in two; `older` says there are more. The AppView's
 * rows add the likes and replies (mergeOwnItems), and one the store hasn't
 * read yet; those from before the last day shown wait with it.
 */
export function ownWindow(appItems = [], ownItems = [], want = OWN_PAGE) {
  const at = (i) => itemTime(i) ?? 0
  const own = (ownItems || []).filter(Boolean).sort((a, b) => at(b) - at(a))
  if (own.length <= want) return { items: mergeOwnItems(appItems, own), older: false }
  const floor = startOfDay(at(own[Math.max(1, want) - 1]))
  const since = (list) => (list || []).filter((i) => i && at(i) >= floor)
  const shown = since(own)
  return { items: mergeOwnItems(since(appItems), shown), older: shown.length < own.length }
}

/**
 * A counter's daily target, real, from a tracker's goal: a reach goal on the
 * day's latest value (or a sum per day) with a target. null otherwise.
 */
export function dailyTarget(tracker) {
  const v = tracker?.value || {}
  const g = v.goal
  if (!g || g.type !== 'reach' || g.direction === 'decrease') return null
  const agg = g.aggregation || 'latest'
  const daily = agg === 'latest' ? !g.period || g.period === 'day' : agg === 'sum' && g.period === 'day'
  const target = Number(g.targetValue)
  if (!daily || !Number.isFinite(target) || target <= 0) return null
  return fromStored(target, v.scale || 0)
}

/**
 * Words the store knows about one of your items that the AppView row doesn't
 * carry: the tracker's colour, its engagement mode, a counter's daily target,
 * rating labels, a dataset's field schema and a workout's mode and sport.
 * Returns a new item.
 */
export function decorateOwnItem(item, tracker, defaultEngagement = null) {
  if (!item) return item
  const v = tracker?.value || {}
  const out = { ...item }
  if (!out.color && v.color) out.color = v.color
  if (out.engagement == null) out.engagement = v.engagement || defaultEngagement || null
  const target = dailyTarget(tracker)
  if (target != null) out.target = target
  const labels = v.rating?.labels
  if (Array.isArray(labels) && labels.some(Boolean)) {
    out.ratingLabels = labels
    out.ratingMin = Number.isFinite(Number(v.rating?.min)) ? Number(v.rating.min) : 1
  }
  if (!out.fieldSchema && Array.isArray(v.fields)) out.fieldSchema = v.fields
  // A workout's mode and sport (P8.5), so its row reads in its sport's words.
  if (v.entryMode === 'workout' && !out.entryMode) {
    out.entryMode = 'workout'
    if (!out.sport && v.sport) out.sport = v.sport
  }
  // A measured amount converts for each reader (D-24): an item the AppView
  // row or the store built without them takes the tracker's.
  if (!v.connection) {
    if (!out.dimension && v.dimension) out.dimension = v.dimension
    if (!out.unitOverride && v.unitOverride) out.unitOverride = v.unitOverride
    if (!out.precision && v.precision) out.precision = v.precision
  }
  return out
}

/**
 * Someone else's item with the words its tracker's public record gives (the
 * AppView row and the cold PDS read carry the tracker's `goal` and `rating`):
 * a counter's daily target ("Water 8 of 8", D11) and the rating's own words.
 * Returns the item itself when there is nothing to add.
 */
export function decorateAppItem(item) {
  if (!item || (!item.goal && !item.rating)) return item
  if (item.target != null || item.ratingLabels) return item
  const tracker = { value: { goal: item.goal || undefined, rating: item.rating || undefined, scale: item.scale || 0 } }
  return decorateOwnItem(item, tracker, null)
}
