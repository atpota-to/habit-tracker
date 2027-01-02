// Auto-tracking's form (pure): what New tracker's "From another app" kind and
// a tracker's "From another app" settings share (plan P6.9; data-map §2.13).
//
// A connected tracker is a number tracker that counts records from another
// collection in your own repo (Bluesky posts, teal.fm plays), or the ones in
// other people's that name you (Bluesky followers, D-69: a connection with a
// `linkPath`, utils/linkSources.js, which has no field, condition or date to
// choose). The reads are `trackerStore.fetchRepoCollections` /
// `fetchOtherLinks` / `fetchSampleFields` / `previewConnection`; the mapping is
// `utils/connection.js`. This module holds the rules around the connection
// draft the form edits:
//
//   - where it can count from: the repo's collections as choices, with
//     friendly names for the apps we know (spec §2.6: plain words; an NSID
//     only for an app we don't know), searchable; this app's own records and
//     one-per-account records are never a source, listed or typed;
//   - what it counts (count | distinct | sum) and over which field, and the
//     fields a sample of records offers (for a total, the numeric ones);
//   - which publications an article's source counts (D-77): every one, or
//     the ones picked, which is one of the conditions with a row id of its own
//     (utils/publications.js);
//   - conditions (path, op, equals) and the date field, with stable row ids
//     while editing (`cleanConnection` drops them on save; a blank date field
//     is the source's usual one);
//   - what stops it being saved, in words;
//   - the preview's figures and words (`summarizePreview` plus today, the
//     last seven days and what only arrives with an import);
//   - in a tracker's settings: whether it can be connected there at all (or
//     again, once disconnected), when its source is fixed, what a save
//     recounts and which days it keeps (so which precision it writes), and
//     the connected summary.

import { NS } from '../services/trackerService.js'
import { FILTER_OPS, KNOWN_SOURCES, cleanConnection, connectionDefinition, fieldPath, knownSource, localDateOf, looksLikeNsid, summarizePreview, usualDateField, valuesOf, wordsOfCount } from './connection.js'
import { LINK_FIELD, LINK_SOURCES, isLinkPath, isLinked, sourceFromKey, sourceKey } from './linkSources.js'
import { PUBLICATION_COPY, PUBLICATION_ROW, otherConditions, pickedPublications, publicationFilter, publicationSource, publicationsValue } from './publications.js'
import { fromStored } from './scale.js'
import { dayKey, plusDays, shortDate } from './dates.js'
import { formatNum } from './format.js'

export { KNOWN_SOURCES }

/* ==========================================================================
   Where it counts from
   ========================================================================== */

// One record per account: nothing to count day by day.
const SINGLETONS = new Set(['app.bsky.actor.profile', 'chat.bsky.actor.declaration', 'app.bsky.notification.declaration'])

const isOwn = (c) => c === NS || c.startsWith(`${NS}.`)

/** Not offered as a source: this app's own records (counting them is circular) and one-per-account records. */
export function isHiddenSource(collection) {
  const c = String(collection || '').trim()
  return isOwn(c) || SINGLETONS.has(c)
}

/** Why a collection can't be a source, in words ('' when it can). */
export function hiddenWhy(collection) {
  const c = String(collection || '').trim()
  if (isOwn(c)) return "That's this app's own records, so it would count itself"
  if (SINGLETONS.has(c)) return "There's one of those per account, so there's nothing to count"
  return ''
}

/** 'xyz.statusphere.status' → 'statusphere.xyz': the app's domain, from an NSID's authority. */
export function authorityOf(nsid) {
  const parts = String(nsid || '').trim().split('.')
  if (parts.length < 3) return ''
  return parts.slice(0, -1).reverse().join('.')
}

/**
 * A source in words: `{ collection, name, one, many, about, known, dateField }`.
 * An app we don't know is named by its NSID, "From statusphere.xyz". `from` is
 * a collection, or a connection: one that counts records naming you (D-69) is
 * another source than that collection of your own, and is `linked`.
 */
export function sourceOf(from) {
  const k = knownSource(from)
  const linked = isLinked(from)
  if (k) return { ...k, known: true, linked }
  const c = String((from && typeof from === 'object' ? from.collection : from) || '').trim()
  const domain = authorityOf(c)
  return { collection: c, ...(linked ? { linkPath: from.linkPath } : {}), name: c, one: 'record', many: 'records', about: domain ? `From ${domain}` : '', known: false, linked, dateField: usualDateField(from) }
}

/** The record in words, counted: "1 post", "412 posts". */
export function recordsWords(n, source) {
  const s = source || sourceOf('')
  return `${formatNum(n)} ${n === 1 ? s.one : s.many}`
}

/**
 * A name to suggest for a tracker that counts a source: the app's own words
 * ("Bluesky posts"), else the NSID's last part ("Status"), else "Posts".
 */
export function namePlaceholderFor(connection) {
  const c = String(connection?.collection || '').trim()
  if (!looksLikeNsid(c)) return 'Posts'
  const s = sourceOf(connection)
  if (s.known) return s.suggested || s.name
  const last = c.split('.').pop()
  return last ? last.charAt(0).toUpperCase() + last.slice(1) : 'Posts'
}

/**
 * The repo's collections as choices for the picker, the apps we know first
 * (in KNOWN_SOURCES order), then the rest by name; hidden ones left out;
 * `query` matches the name, the NSID or the line.
 *
 * @returns {{ value: string, title: string, description: string, known: boolean }[]}
 */
export function sourceChoices(collections, { query = '' } = {}) {
  const seen = new Set()
  const list = []
  for (const c of collections || []) {
    const id = String(c || '').trim()
    if (!id || seen.has(id) || isHiddenSource(id) || !looksLikeNsid(id)) continue
    seen.add(id)
    const s = sourceOf(id)
    list.push({ value: id, title: s.name, description: s.about, known: s.known })
  }
  const rank = (x) => (x.known ? KNOWN_SOURCES.findIndex((k) => k.collection === x.value) : KNOWN_SOURCES.length)
  list.sort((a, b) => rank(a) - rank(b) || a.value.localeCompare(b.value))
  return list.filter((x) => matches(x, query))
}

const matches = (x, query) => {
  const q = String(query || '').trim().toLowerCase()
  return !q || [x.title, x.value, x.description].some((w) => String(w).toLowerCase().includes(q))
}

/** Where in a record you are named, to read: "subject", "facets[…].did"; '' for a record that is your name and nothing else. */
export const placeWords = (linkPath) => String(linkPath || '').replace(/^\./, '')

/**
 * The records of other people's that name you, as choices (D-69): the ones we
 * can name, then whatever else the index said of this account (`others`,
 * trackerStore.fetchOtherLinks, null or [] until it is asked), which is named
 * by its NSID and says how many there are.
 */
export function linkChoices(others, { query = '' } = {}) {
  const known = LINK_SOURCES.map((s) => ({ value: sourceKey(s), title: s.name, description: s.about, known: true }))
  // Where in the record it is matters only to tell two of one collection apart.
  const twice = (x) => (others || []).filter((y) => y.collection === x.collection).length > 1 && placeWords(x.linkPath)
  const rest = (others || []).map((x) => ({
    value: sourceKey(x),
    title: x.collection,
    description: [`${formatNum(x.records)} ${x.records === 1 ? 'record' : 'records'}${x.people ? ` from ${formatNum(x.people)} ${x.people === 1 ? 'person' : 'people'}` : ''}`, twice(x) ? `named in ${placeWords(x.linkPath)}` : ''].filter(Boolean).join(', '),
    known: false,
  }))
  return [...known, ...rest].filter((x) => matches(x, query))
}

/** Why a typed collection name can't be used ('' when it can, or when nothing is typed). */
export function typedError(text) {
  const t = String(text || '').trim()
  if (!t) return ''
  if (!looksLikeNsid(t)) return 'Write it like app.bsky.feed.post'
  return hiddenWhy(t)
}

/* ==========================================================================
   What it counts
   ========================================================================== */

export const METRICS = ['count', 'distinct', 'sum']

/** A metric needs a field to read. */
export const needsField = (metric) => metric === 'distinct' || metric === 'sum'

// What "new ones" and "a total" might read in a source we know; nothing for the rest.
const PLAY_EXAMPLES = { distinct: 'a new artist', sum: 'the seconds played' }
const EXAMPLES = {
  'app.bsky.feed.post': { distinct: 'a new language', sum: '' },
  'fm.teal.feed.play': PLAY_EXAMPLES,
  'fm.teal.alpha.feed.play': PLAY_EXAMPLES,
  'app.bsky.graph.follow': { distinct: '', sum: '' },
}

/** The ways to count, in words for one source (radio cards): three, two where records name you, none where there is one way to say it. */
export function metricOptions(source) {
  const s = source || sourceOf('')
  if (s.linked) {
    if (s.metric) return []
    return [
      { value: 'count', title: `How many ${s.many}`, description: `Each ${s.one} counts once, on its day.` },
      { value: 'distinct', title: 'How many people', description: `Each person counts the first time, on that day.` },
    ]
  }
  const ex = EXAMPLES[s.collection] || {}
  return [
    { value: 'count', title: `How many ${s.many}`, description: `Each ${s.one} counts once, on its day.` },
    { value: 'distinct', title: 'How many new ones', description: `A value counts the first time it shows up${ex.distinct ? `, like ${ex.distinct}` : ''}.` },
    { value: 'sum', title: 'A total', description: `Adds up a number in each ${s.one}${ex.sum ? `, like ${ex.sum}` : ''}.` },
  ]
}

/** The chosen card's own words: "How many posts", "How many new ones", "A total". */
export function metricTitle(connection) {
  const m = METRICS.includes(connection?.metric) ? connection.metric : 'count'
  return metricOptions(sourceOf(connection)).find((o) => o.value === m)?.title || ''
}

const NUMERIC = /^-?\d+(\.\d+)?$/
const DATE_LIKE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/

/** Does a sample preview read as a date and time? */
export const isDateLike = (preview) => DATE_LIKE.test(String(preview || ''))

/**
 * The fields a sample offers for what it counts: for a total, the numeric
 * ones; for new ones, any value that isn't a list, a type tag or a date.
 * `fields` is `fetchSampleFields(...).fields` (`[{ path, preview, array? }]`).
 */
export function fieldChoices(fields, metric, max = 10) {
  const out = []
  for (const f of fields || []) {
    if (!f?.path || f.array || /(^|\.)\$type$/.test(f.path)) continue
    const p = String(f.preview ?? '')
    if (metric === 'sum' && !NUMERIC.test(p)) continue
    if (metric === 'distinct' && (isDateLike(p) || p === '')) continue
    out.push({ value: f.path, label: f.path, sub: p.length > 24 ? `${p.slice(0, 23)}…` : p })
    if (out.length >= max) break
  }
  return out
}

/** The date fields a sample offers, createdAt first. */
export function dateChoices(fields, max = 6) {
  const out = (fields || []).filter((f) => f?.path && !f.array && isDateLike(f.preview)).map((f) => ({ value: f.path, label: f.path }))
  out.sort((a, b) => (a.value === 'createdAt' ? -1 : b.value === 'createdAt' ? 1 : a.value.localeCompare(b.value)))
  return out.slice(0, max)
}

/* ==========================================================================
   The draft
   ========================================================================== */

let rowSeq = 0
const rowId = () => `c${Date.now().toString(36)}${(rowSeq++).toString(36)}`

/**
 * A stored connection as the form edits it: conditions get row ids (the one
 * that says which publications count, the picker's), the date field is
 * spelled out, and the field is the path it reads (a play's
 * `artistName`, stored before its artists were read as a list, is
 * `artists.artistName`: connection.js#fieldPath).
 */
export function editableConnection(connection) {
  const c = connection ? { ...connection } : { metric: 'count', dateField: 'createdAt' }
  if (!c.metric) c.metric = 'count'
  if (!c.dateField) c.dateField = usualDateField(c)
  if (c.field) c.field = fieldPath(c.collection, c.field)
  const pick = publicationFilter(c)
  c.filters = (c.filters || []).map((f) => {
    const row = { id: f.id || (f === pick ? PUBLICATION_ROW : rowId()), path: f.path || '', op: f.op || 'eq', equals: f.equals ?? '' }
    const more = valuesOf(f).slice(1)
    return more.length ? { ...row, orEquals: more } : row
  })
  return c
}

/**
 * Choose where it counts from: `key` is a collection, or a link's key
 * (linkSources.js#sourceKey). Another source starts over on what it
 * reads (a field and conditions are another app's paths) and takes its date
 * field, unless that was changed by hand; to or from one that counts records
 * naming you, it starts over on how it counts too.
 */
export function chooseSource(connection, key) {
  const c = editableConnection(connection)
  const to = sourceFromKey(key)
  if (sourceKey(to) === sourceKey(c)) return c
  if (isLinked(to) || isLinked(c)) {
    const fresh = { ...c, ...to, dateField: usualDateField(to), filters: [] }
    if (!isLinked(to)) delete fresh.linkPath
    return chooseMetric(fresh, knownSource(to)?.metric || 'count')
  }
  const next = to.collection
  const before = sourceOf(c.collection)
  const dateField = !c.dateField || c.dateField === 'createdAt' || c.dateField === before.dateField ? sourceOf(next).dateField : c.dateField
  const out = { ...c, collection: next, dateField, filters: [] }
  delete out.field
  return out
}

/** Choose how it counts; counting records reads no field. */
export function chooseMetric(connection, metric) {
  const c = editableConnection(connection)
  const m = METRICS.includes(metric) ? metric : 'count'
  if (isLinked(c)) {
    const { field: _field, ...rest } = c
    return m === 'distinct' ? { ...rest, metric: m, field: LINK_FIELD } : { ...rest, metric: 'count' }
  }
  const out = { ...c, metric: m }
  if (!needsField(m)) delete out.field
  return out
}

/**
 * Pick the publications that count: the values their articles name them by,
 * [] for none yet, or null for every one. In one order, so that the same ones
 * picked another way round are the same connection.
 */
export function pickPublications(connection, values) {
  const c = editableConnection(connection)
  const source = publicationSource(c)
  if (!source) return c
  if (!values) return { ...c, filters: otherConditions(c) }
  const [equals = '', ...orEquals] = [...new Set(values)].sort()
  const row = { id: PUBLICATION_ROW, path: source.path, op: 'eq', equals, ...(orEquals.length ? { orEquals } : {}) }
  const pick = publicationFilter(c)
  return { ...c, filters: pick ? c.filters.map((f) => (f === pick ? row : f)) : [row, ...c.filters] }
}

export function addCondition(connection) {
  const c = editableConnection(connection)
  return { ...c, filters: [...c.filters, { id: rowId(), path: '', op: 'eq', equals: '' }] }
}

export function updateCondition(connection, id, patch) {
  const c = editableConnection(connection)
  return { ...c, filters: c.filters.map((f) => (f.id === id ? { ...f, ...patch } : f)) }
}

export function removeCondition(connection, id) {
  const c = editableConnection(connection)
  return { ...c, filters: c.filters.filter((f) => f.id !== id) }
}

const opNeedsValue = (op) => FILTER_OPS.find((o) => o.op === op)?.needsValue ?? true

/** The values that stand beside a condition's own, in words ('' with none): the form has one field for a value. */
export function moreValuesWords(f) {
  const more = opNeedsValue(f?.op || 'eq') ? valuesOf(f).slice(1) : []
  return more.length ? `Or ${more.join(', or ')}.` : ''
}

/** A condition row's problem in words ('' when it is complete or still blank). */
export function conditionError(f) {
  const path = String(f?.path || '').trim()
  const hasValue = !(f?.equals === '' || f?.equals == null)
  if (!path && !hasValue) return ''
  if (!path) return 'Name the field this checks'
  if (opNeedsValue(f.op || 'eq') && !hasValue) return 'Give it a value to match'
  return ''
}

/**
 * What stops the connection being saved, in words ('' when nothing): a
 * source to count, named like an NSID, from another app; the field a
 * new-ones count or a total reads; no publication picked where only some
 * count (D-77); a condition half filled in
 * (cleanConnection would drop it without a word). The create flow appends
 * " to continue", so every phrase reads before it.
 */
export function connectionBlocker(connection) {
  if (!connection) return ''
  const c = String(connection.collection || '').trim()
  if (!c) return 'Pick where it counts from'
  if (!looksLikeNsid(c)) return 'Name the records like app.bsky.feed.post'
  if (isHiddenSource(c)) return 'Pick records from another app'
  if (isLinked(connection)) return isLinkPath(connection.linkPath) ? '' : 'Pick where it counts from'
  if (needsField(connection.metric) && !String(connection.field || '').trim()) return 'Choose the field it reads'
  if (pickedPublications(connection)?.length === 0) return PUBLICATION_COPY.pick
  if ((connection.filters || []).some((f) => conditionError(f))) return 'Finish or remove the condition'
  return ''
}

/** The connection a valid draft stores (cleanConnection), or null while it is blocked. */
export function readyConnection(connection) {
  if (!connection || connectionBlocker(connection)) return null
  return cleanConnection(connection)
}

/** A condition in words: "embed.$type is app.bsky.embed.external", "langs is en or nl". */
export function conditionWords(f) {
  const op = FILTER_OPS.find((o) => o.op === (f?.op || 'eq'))
  const path = String(f?.path || '').trim()
  if (!op || !path) return ''
  return op.needsValue ? `${path} ${op.label} ${valuesOf(f).join(' or ')}`.trim() : `${path} ${op.label}`
}

/** The disclosure's meta: "None", "1 condition", "2 conditions · playedTime". */
export function refineMeta(connection, source) {
  const n = (connection?.filters || []).filter((f) => String(f?.path || '').trim()).length
  const date = String(connection?.dateField || '').trim()
  const bits = [n ? `${n} ${n === 1 ? 'condition' : 'conditions'}` : '']
  const usual = (source || sourceOf(connection)).dateField || 'createdAt'
  if (date && date !== usual) bits.push(date)
  return bits.filter(Boolean).join(' · ') || 'None'
}

// The unit a source fills in for a count: a known app's plural ("posts"), or
// "people" where they are what is counted, else nothing.
const autoUnit = (connection) => {
  const s = connection?.collection ? sourceOf(connection) : null
  const count = (connection?.metric || 'count') === 'count'
  if (s?.linked) return s.known || !count ? wordsOfCount(connection).many : ''
  return s?.known && count ? s.many : ''
}

/**
 * The unit after the connection changes from `before` to `after`: what the
 * source fills in, unless one was typed (it is kept when it is neither empty
 * nor what the last source filled in).
 */
export function followUnit(unit, before, after) {
  const u = String(unit || '')
  if (!u.trim() || u === autoUnit(before)) return autoUnit(after)
  return u
}

/**
 * A tracker draft after choosing a source: the connection, plus a name and
 * a unit for an app we know, unless they were typed (still empty, or still
 * what the last source filled in).
 */
export function withSource(draft, key) {
  const d = draft || {}
  const before = d.connection?.collection ? sourceOf(d.connection) : null
  const connection = chooseSource(d.connection, key)
  const after = sourceOf(connection)
  const name = String(d.name || '')
  const autoName = (s) => (s?.known ? s.suggested || s.name : '')
  const out = { ...d, connection }
  if (!name.trim() || name === autoName(before)) out.name = autoName(after)
  const unit = followUnit(d.config?.unit, d.connection, connection)
  if (unit !== String(d.config?.unit || '')) out.config = { ...(d.config || {}), unit }
  return out
}

/** A tracker draft after choosing a metric: a count's unit follows the source while it was filled in for it. */
export function withMetric(draft, metric) {
  const d = draft || {}
  const connection = chooseMetric(d.connection, metric)
  const out = { ...d, connection }
  const unit = followUnit(d.config?.unit, d.connection, connection)
  if (unit !== String(d.config?.unit || '')) out.config = { ...(d.config || {}), unit }
  return out
}

/* ==========================================================================
   The preview
   ========================================================================== */

/**
 * The preview's figures. `res` is `previewConnection`'s result (entries
 * scaled to `scale`). `connectedAt` is the stored connection's, when it is
 * already connected (the past ends there), else the past ends today.
 *
 * @returns {null | { records, capped, days, total, past, today: number|null,
 *   last7: (number|null)[], dates: string[], firstDate: string }}
 */
export function previewFacts(res, { scale = 0, connectedAt = null, now = new Date() } = {}) {
  if (!res) return null
  const sum = summarizePreview(res, { connectedAt }, scale, now)
  const byDate = new Map((res.entries || []).map((e) => [e.value?.date, fromStored(Number(e.value?.value) || 0, scale)]))
  const today = dayKey(now)
  const dates = []
  for (let i = 6; i >= 0; i--) dates.push(plusDays(-i, now))
  const last7 = dates.map((d) => (byDate.has(d) ? byDate.get(d) : null))
  const sorted = [...byDate.keys()].filter(Boolean).sort()
  return {
    records: Number(res.records) || 0,
    capped: !!res.capped,
    days: sum.days,
    total: sum.total,
    past: sum.past,
    today: byDate.has(today) ? byDate.get(today) : null,
    last7,
    dates,
    firstDate: sorted[0] || '',
  }
}

const amount = (n, unit) => `${formatNum(n)}${unit ? ` ${unit}` : ''}`

/** One day's figure in words: "2 posts" for a count, "2 followers" or "2 people", "3 artists" or "245 seconds" otherwise. */
export function figureWords(n, { connection, unit = '' } = {}) {
  return isLinked(connection) || (connection?.metric || 'count') === 'count' ? recordsWords(n, wordsOfCount(connection)) : amount(n, unit)
}

/**
 * The preview in words: `{ headline, today, past, capped, empty }` (each ''
 * when it has nothing to say). `unit` is the tracker's unit; `connectedAt`
 * says the past ends there rather than today, and `backfilledAt` that those
 * days were already brought in. `changed`: the draft counts differently from
 * the stored connection, so days brought in before still hold the old count;
 * the import's checkbox and the recount note say so, and the past line says
 * nothing (it would claim they were brought in the new way). `counted`: it is
 * being connected again and already holds days it counted, so the past line
 * says nothing either (it would claim none of them are in); the checkbox
 * says what an import does to them.
 */
export function previewWords(facts, { connection, unit = '', connectedAt = null, backfilledAt = null, changed = false, counted = false } = {}) {
  const out = { headline: '', today: '', past: '', capped: '', empty: false }
  if (!facts) return out
  const s = sourceOf(connection)
  const metric = connection?.metric || 'count'
  const filters = otherConditions(connection).some((f) => String(f?.path || '').trim())
  const picked = pickedPublications(connection)?.length
  if (!facts.records) {
    out.empty = true
    out.headline = s.linked ? `No ${s.many} yet` : `No ${s.many} in your account yet`
    out.today = 'It starts counting with the next one.'
    return out
  }
  if (!facts.days) {
    out.empty = true
    if (s.linked) {
      out.headline = `None of the ${recordsWords(facts.records, s)} can be counted`
      out.today = 'They don’t say which day they’re from.'
      return out
    }
    out.headline = `None of your ${recordsWords(facts.records, s)} count`
    out.today = filters ? 'Check the conditions, or the field it reads.' : picked ? PUBLICATION_COPY.noneCount : needsField(metric) ? 'Check the field it reads.' : 'Check the date field.'
    return out
  }
  const dayWords = `${formatNum(facts.days)} ${facts.days === 1 ? 'day' : 'days'}`
  if (s.linked) out.headline = `${figureWords(facts.total, { connection })} on ${dayWords}`
  else if (metric === 'distinct') out.headline = `${formatNum(facts.total)} different ${facts.total === 1 ? 'value' : 'values'} over ${dayWords}`
  else if (metric === 'sum') out.headline = `${amount(facts.total, unit)} in all, over ${dayWords}`
  else out.headline = `${recordsWords(facts.total, s)} on ${dayWords}`
  if (facts.today == null) out.today = 'Today: none yet.'
  else out.today = `Today: ${figureWords(facts.today, { connection, unit })}.`
  if (facts.past && !counted && !(connectedAt && backfilledAt && changed)) {
    const before = connectedAt ? `before it was connected on ${shortDate(connectedAt)}` : 'before today'
    const one = facts.past === 1
    const which = facts.past === facts.days ? (facts.days === 1 ? 'That day is' : 'All of those days are') : `${formatNum(facts.past)} of those days ${one ? 'is' : 'are'}`
    out.past =
      connectedAt && backfilledAt
        ? `${which} ${before}. ${one ? 'It was' : 'They were'} brought in on ${shortDate(backfilledAt)}.`
        : `${which} ${before}, so ${one ? 'it comes' : 'they come'} in only if you bring in past history.`
  }
  if (facts.capped) out.capped = `It read ${s.linked && !s.known ? 'the' : 'your'} latest ${recordsWords(facts.records, s)}. Older ones aren't counted.`
  return out
}

/** The seven bars' text alternative: "Last 7 days: Mon 12: 2 posts, Tue 13: none, …". */
export function last7Label(facts, { dayName = (k) => k, connection = null, unit = '' } = {}) {
  if (!facts) return ''
  const words = (n) => (n == null ? 'none' : connection ? figureWords(n, { connection, unit }) : formatNum(n))
  return `Last 7 days: ${facts.dates.map((d, i) => `${dayName(d)}: ${words(facts.last7[i])}`).join(', ')}`
}

/* ==========================================================================
   A tracker's settings
   ========================================================================== */

/**
 * Can a tracker that is not connected start counting records from its
 * settings? `{ can, why }`: a rating can't count records ('rating'), and one
 * with days logged by hand would mix what it logged with what it counts, in
 * a unit and a precision that fit the old figures ('logged'). Both make a new
 * tracker from another app instead. One whose every day was counted from
 * another app (it was connected, then disconnected) can be connected again
 * ('again'): those days stay as they were counted, at their precision.
 * `handCount` is how many of the `entryCount` days were logged by hand (all
 * of them when not given).
 */
export function connectOffer(tracker, entryCount = 0, handCount = entryCount) {
  if ((tracker?.value?.inputMethod || 'value') === 'rating') return { can: false, why: 'rating' }
  const n = Number(entryCount) || 0
  if (Math.min(n, Number(handCount) || 0) > 0) return { can: false, why: 'logged' }
  if (n > 0) return { can: true, why: 'again' }
  return { can: true, why: '' }
}

/**
 * The days a save leaves as they are: before the stored connection's day
 * (a forward sync counts from there on), or before today for one being
 * connected (it counts from today on). An import counts them again; nothing
 * else does, so while there are any the precision stays (`shapeScale`).
 */
export function keptDays(entries, connection = null, now = new Date()) {
  const from = connectedDay(connection) || dayKey(now)
  return (entries || []).filter((e) => {
    const d = String(e?.value?.date || '')
    return !!d && d < from
  }).length
}

/** Does the edited draft count another way (how many, new ones, a total) than the stored connection? */
export function metricChanged(stored, draft) {
  if (!stored?.collection || !draft) return false
  return (stored.metric || 'count') !== (draft.metric || 'count')
}

/**
 * The precision a save writes with how it is counted: a total's choice,
 * else whole numbers, unless it keeps days it won't count again (`kept`),
 * which are read at the stored precision, so that one stays.
 */
export function shapeScale(metric, chosen, { storedScale = 0, kept = 0 } = {}) {
  if ((Number(kept) || 0) > 0) return Math.max(0, Number(storedScale) || 0)
  return metric === 'sum' ? Math.max(0, Number(chosen) || 0) : 0
}

/**
 * A connected tracker's source is fixed once it has counted days: another
 * source would put two kinds of record under one name and one unit, and an
 * import would overwrite what the first one counted.
 */
export const sourceLocked = (entryCount = 0) => (Number(entryCount) || 0) > 0

/** Does the edited draft count differently from the stored connection (source, metric, field, conditions, date)? */
export function definitionChanged(stored, draft) {
  return connectionDefinition(stored) !== connectionDefinition(draft)
}

/** Is the edited draft a different source from the stored one (so it starts again from today)? */
export function changesSource(stored, draft) {
  return !!stored?.collection && !!draft?.collection && sourceKey(stored) !== sourceKey(draft)
}

/**
 * What saving an edit to a connected tracker does, in words ('' when it
 * changes nothing that was counted): the days since it was connected are
 * counted again; days brought in before that keep the old count until they
 * are brought in again.
 */
export function recountWords(stored, draft) {
  if (!stored?.collection || !definitionChanged(stored, draft) || changesSource(stored, draft)) return ''
  const since = shortDate(stored.connectedAt)
  const head = since ? `Saving counts the days since ${since} again, the new way.` : 'Saving counts the days since it was connected again, the new way.'
  return stored.backfilledAt ? `${head} The days brought in before that keep the old count unless you bring them in again.` : head
}

/** "The Morning check-in stops asking for it." for the check-ins that ask for it ('' when none). */
export function checkinStopWords(names = []) {
  const list = (names || []).map((n) => String(n || '').trim().replace(/\s*check-?in$/i, '')).filter(Boolean)
  if (!list.length) return ''
  if (list.length === 1) return `The ${list[0]} check-in stops asking for it.`
  const all = list.length === 2 ? `${list[0]} and ${list[1]}` : `${list.slice(0, -1).join(', ')} and ${list[list.length - 1]}`
  return `The ${all} check-ins stop asking for it.`
}

/**
 * The read-only rows of a connected tracker's settings:
 * `[{ id, title, value }]` (Counts, As, Reads, Only in, Only when, Day from, Since, The days before).
 * `pastFrom` (pastFromOf): the first day of a past brought in only in part.
 * `named`: the records of the publications picked, by address, once they are
 * known (hooks/usePublications.js#usePublicationNames).
 */
export function summaryRows(connection, { pastFrom = '', named = null } = {}) {
  if (!connection?.collection) return []
  const s = sourceOf(connection)
  const rows = [{ id: 'source', title: 'Counts', value: s.name }]
  const as = metricTitle(connection)
  if (as) rows.push({ id: 'metric', title: 'As', value: as })
  // The path it reads, which for a play's old `artistName` is not the stored one.
  const field = s.linked ? (s.known ? '' : placeWords(s.linkPath)) : fieldPath(connection.collection, String(connection.field || '').trim())
  if ((s.linked || needsField(connection.metric)) && field) rows.push({ id: 'field', title: 'Reads', value: field })
  const picked = pickedPublications(connection)
  if (picked) rows.push({ id: 'publications', title: 'Only in', value: publicationsValue(picked, named) })
  const conds = otherConditions(connection).map(conditionWords).filter(Boolean)
  if (conds.length) rows.push({ id: 'filters', title: 'Only when', value: conds.join('; ') })
  const date = connection.dateField || 'createdAt'
  if (date !== s.dateField) rows.push({ id: 'date', title: 'Day from', value: date })
  rows.push({ id: 'since', title: 'Since', value: shortDate(connection.connectedAt) || 'It was connected' })
  const past = connection.backfilledAt ? `Brought in ${shortDate(connection.backfilledAt)}` : pastFrom ? `From ${shortDate(pastFrom)}` : 'Not brought in'
  rows.push({ id: 'past', title: 'The days before', value: past })
  return rows
}

/**
 * The first day a part import brought in: the earliest day counted from
 * before the tracker was connected, when its whole past wasn't (no
 * `backfilledAt`). One suggested in first run starts with its last 30 days
 * (D-45, utils/appSuggestions.js#pastFor), so its settings say "From 1 Dec"
 * about days that are there rather than "Not brought in". '' with none.
 */
export function pastFromOf(connection, entries) {
  if (!connection?.collection || connection.backfilledAt) return ''
  let first = ''
  for (const e of entries || []) {
    const v = e?.value
    if (!v?.auto || !v.backfill || typeof v.date !== 'string') continue
    if (!first || v.date < first) first = v.date
  }
  return first
}

/** The local day a stored connection started ('' when none). */
export const connectedDay = (connection) => localDateOf(connection?.connectedAt) || ''
