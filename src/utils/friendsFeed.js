// The Friends feed as cards (spec §5 FeedCard, D11, DD5; data-map §3.15, §6.9).
//
// PURE. Feed items (data-map §3.15: the AppView's rows, and your own from
// `feedItem.myFeedItems`) become one card per person per check-in session:
//
// - Your own entries name the check-in occurrence that asked for them
//   (`occurrenceIndex` over your `to.atpota.tracker.checkin` records: the
//   answered trackers that day, and the exact entry URIs list, time and
//   dataset answers carry, D-19), so a card reads "Evening check-in · 20:12".
// - Anyone else's are grouped by time, because the AppView doesn't index
//   check-in occurrences (D-2): a person's entries logged within the same
//   hour of one day are one card. A card from a single tracker reads
//   "Run · 20:12", otherwise just the time.
//
// What a card prints follows spec §2.5 and §7: only what was logged, each
// item as a chip on its tracker's colour ("Run 8.4 km", "Water 8 of 8",
// "Meditate"), each note attached to its tracker ("On Run · Canal loop"),
// never a score ("3 of 4"). A recorded miss on a yes/no tracker (a 0) is not
// shown: a friend's card lists what they did.
//
// A card's likes and replies hang off one entry, its lead (the earliest item,
// so the target stays put as later items join the card); `cardGate` decides
// whether the viewer may add to them (utils/engagement.js).
//
// Nothing here reads a store, a service or the DOM.

import { fromStored } from './scale.js'
import { formatDurationPadded } from './duration.js'
import { fieldDisplay } from './dataset.js'
import { labelOf } from './labels.js'
import { RESULT_WORD } from './game.js'
import { readOccurrence } from './checkin.js'
import { isSpaceUri } from './spaceUri.js'
import { canEngage, engagementBlockedReason, needsOwnerEdge } from './engagement.js'

/** A person's entries this close together (minutes, same day) share a card. */
export const SESSION_GAP_MIN = 60

const MIN = 60000
const DAY = 86400000
const RATING_WORDS = ['Awful', 'Low', 'Okay', 'Good', 'Great']
const WEEKDAY = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const MONTH = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

const pad2 = (n) => String(n).padStart(2, '0')
const hhmm = (d) => `${pad2(d.getHours())}:${pad2(d.getMinutes())}`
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
 * else its end or start, else noon on its day; null when nothing parses.
 */
export function itemTime(item) {
  if (!item) return null
  return parse(item.createdAt) ?? parse(item.endedAt) ?? parse(item.startedAt) ?? (item.date ? parse(`${item.date}T12:00:00`) : null)
}

/**
 * "20:12" today, "Yesterday 20:12", "Sat 20:12" within the week, else
 * "12 Oct 20:12" (with the year when it differs). Times are 24-hour, as the
 * artboards draw them (spec §7).
 */
export function whenWords(ms, now = new Date()) {
  if (!Number.isFinite(ms)) return ''
  const d = new Date(ms)
  const nowMs = now instanceof Date ? now.getTime() : Number(now)
  const today = startOfDay(nowMs)
  const day = startOfDay(ms)
  const time = hhmm(d)
  if (day === today) return time
  // Whole days back, rounded so a DST change can't make yesterday 0.96 days ago.
  const back = Math.round((today - day) / DAY)
  if (back === 1) return `Yesterday ${time}`
  if (back > 1 && back < 7) return `${WEEKDAY[d.getDay()]} ${time}`
  const year = d.getFullYear() !== new Date(nowMs).getFullYear() ? ` ${d.getFullYear()}` : ''
  return `${d.getDate()} ${MONTH[d.getMonth()]}${year} ${time}`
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
  return amountText(v, item.scale, item.unit)
}

/** The note words an item carries, attached to its tracker on the card, or ''. */
export function itemNote(item) {
  if (!item) return ''
  const note = String(item.note || '').trim()
  if (item.substrate === 'list') return [String(item.title || '').trim(), note].filter(Boolean).join(' · ')
  if (item.substrate === 'dataset') {
    const schema = Array.isArray(item.fieldSchema) ? item.fieldSchema : []
    const row = schema.length ? rowWords(schema, item.fields || []) : ''
    return [row, note].filter(Boolean).join(' · ')
  }
  return note
}

/**
 * A dataset row in words, as the check-in's workout card prints one: its
 * words first, then the plain figures joined with × ("5 × 5"), then the
 * figures with a unit: "Squat · 5 × 5 · 80 kg". '' without a schema.
 */
export function rowWords(schema = [], fields = []) {
  const byKey = {}
  for (const fv of fields || []) if (fv?.key) byKey[fv.key] = fv
  const words = []
  const plain = []
  const rest = []
  for (const f of schema || []) {
    const text = fieldDisplay(f, byKey[f.key])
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
 * answers, D-19). A number entry belongs to the occurrence that answered its
 * tracker that day (one entry a day, so the latest such occurrence). Other
 * entries of an answered tracker belong when they were logged between the
 * occurrence's start and finish.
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
    if (item.substrate === 'number' || !item.substrate) return byTrackerDay.get(`${tracker}|${item.date}`) || null
    const t = itemTime(item)
    if (t == null) return null
    const hit = spans.find((s) => s.tracker === tracker && t >= s.from && t <= s.to)
    return hit ? hit.occ : null
  }
}

/* ==========================================================================
   Cards
   ========================================================================== */

/**
 * Feed items as cards, newest first: one per person per check-in occurrence
 * (`occurrenceOf(item)`, for the items that have one), else per person per
 * stretch of entries within `gapMin` minutes on one day.
 *
 * Each card: `{ id, actorDid, actorHandle, actorName, actorAvatar, occ,
 * items (oldest first), lead (the earliest item), newest, oldest }`, where
 * `newest` and `oldest` are ms. Items with no time are dropped.
 */
export function clusterItems(items = [], { occurrenceOf = () => null, gapMin = SESSION_GAP_MIN } = {}) {
  const gap = gapMin * MIN
  const rows = []
  for (const it of items || []) {
    const t = itemTime(it)
    if (t == null) continue
    rows.push({ it, t, occ: occurrenceOf(it) || null })
  }
  rows.sort((a, b) => b.t - a.t)
  const cards = []
  const lastFree = new Map() // actor → the most recent card of theirs with no occurrence
  const byOcc = new Map() // actor|occ key → card
  for (const r of rows) {
    const actor = r.it.actorDid || ''
    let card = null
    if (r.occ) {
      card = byOcc.get(`${actor}|${r.occ.key}`) || null
    } else {
      const c = lastFree.get(actor)
      if (c && dayOf(c.newest) === dayOf(r.t) && c.newest - r.t <= gap) card = c
    }
    if (!card) {
      card = {
        actorDid: r.it.actorDid || null,
        actorHandle: r.it.actorHandle || null,
        actorName: r.it.actorName || null,
        actorAvatar: r.it.actorAvatar || '',
        occ: r.occ,
        items: [],
        newest: r.t,
        oldest: r.t,
      }
      cards.push(card)
      if (r.occ) byOcc.set(`${actor}|${r.occ.key}`, card)
      else lastFree.set(actor, card)
    }
    card.items.unshift(r.it)
    card.oldest = Math.min(card.oldest, r.t)
    card.newest = Math.max(card.newest, r.t)
    if (!card.actorName && r.it.actorName) card.actorName = r.it.actorName
    if (!card.actorHandle && r.it.actorHandle) card.actorHandle = r.it.actorHandle
    if (!card.actorAvatar && r.it.actorAvatar) card.actorAvatar = r.it.actorAvatar
  }
  for (const c of cards) {
    c.lead = c.items[0]
    c.id = `${c.actorDid || ''}|${c.occ ? c.occ.key : c.lead.id || c.lead.uri}`
  }
  cards.sort((a, b) => b.newest - a.newest)
  return cards
}

const colorOfItem = (item) => labelOf(item?.color) || 'grey'

/**
 * What a card prints: `{ meta, chips: [{ id, text, color }], notes: [{ id,
 * tracker, color, text }], shown }`. `meta` is "Evening check-in · 20:12",
 * "Run · 20:12" (one tracker) or "20:12". Chips are in the order things were
 * logged, one per tracker (a tracker's timed sessions add up); `shown` is
 * false when nothing on the card is worth showing (only recorded misses).
 */
export function cardWords(card, now = new Date()) {
  const chips = []
  const notes = []
  const byTracker = new Map()
  for (const it of card?.items || []) {
    const reading = itemReading(it)
    if (reading === null) continue
    const key = it.type === 'milestone' ? `${it.trackerUri || it.uri}|${it.id}` : it.trackerUri || it.uri || it.id
    const color = colorOfItem(it)
    const name = it.name || 'A tracker'
    let chip = byTracker.get(key)
    if (!chip) {
      chip = { id: it.id || it.uri || key, name, color, item: it, seconds: 0, reading }
      byTracker.set(key, chip)
      chips.push(chip)
    }
    if (it.substrate === 'time') chip.seconds += Number(it.value) || 0
    const text = itemNote(it)
    if (text) notes.push({ id: `${it.id || it.uri}-note`, tracker: name, color, text })
  }
  const out = chips.map((c) => {
    const reading = c.item.substrate === 'time' ? formatDurationPadded(c.seconds) : c.reading
    return { id: c.id, text: reading ? `${c.name} ${reading}` : c.name, color: c.color }
  })
  const at = card?.occ?.at ? parse(card.occ.at) ?? card.newest : card?.newest
  const when = whenWords(at, now)
  let meta = when
  if (card?.occ) meta = `${card.occ.name} · ${when}`
  else if (out.length === 1 && chips[0]) meta = `${chips[0].name} · ${when}`
  return { meta, chips: out, notes, shown: out.length > 0 || notes.length > 0 }
}

/**
 * May the viewer like and reply to a card? `{ allowed, reason, needsEdge }`.
 * The lead item's tracker sets the mode (null means everyone). An item in a
 * space, a running clock or a project step has nothing public to answer.
 * `edge` is the owner-to-viewer follow (true, false, or null for unknown,
 * which denies the modes that need it); `follows(did)` is your local follow.
 */
export function cardGate(card, { viewerDid = null, follows = () => false, edge = null } = {}) {
  const lead = card?.lead
  if (!lead || !lead.uri || lead.live || lead.type === 'milestone') return { allowed: false, reason: '', needsEdge: false }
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
      })
    } else {
      out.push(a)
    }
  }
  for (const o of ownItems || []) if (o?.uri && !seen.has(o.uri)) out.push(o)
  return out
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
 * rating labels and a dataset's field schema. Returns a new item.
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
  return out
}
