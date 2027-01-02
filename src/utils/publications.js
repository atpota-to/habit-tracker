// Which of your publications a tracker counts (D-79).
//
// An article on the Atmosphere is a record in its writer's repo that names the
// publication it belongs to. Someone with two blogs has both of their articles
// in one collection, so a tracker that counts the collection counts both. Here
// is what tells them apart, and nothing else: which sources can be split by
// publication (PUBLICATION_SOURCES), the condition a pick is stored as, the
// publications to pick from, and their names.
//
// A pick is an ordinary condition of the connection (`{ path, op: 'eq', equals,
// orEquals }`, connection.js#matchesFilters): one publication is its `equals`,
// more stand beside it in `orEquals`. So the counting knows nothing of
// publications, and a reader of the record that knows nothing of them either
// has the condition to go by. Picking every publication is no condition at all,
// so that one started later counts too.
//
// What an article names is a publication's address (at://…, in its owner's
// repo, which for a shared blog may not be yours) or, for one with no such
// record, the web address it is published at. A publication can be named both
// ways by the articles of one account, and is one choice.
//
// Pure: no network (services/connectionService.js#listPublications reads), no
// state, no ui. connectionForm.js edits the draft with it.
import { valuesOf } from './connection.js'
import { formatNum } from './format.js'
import { bytesOf } from './graphemes.js'
import { isLinked } from './linkSources.js'

/**
 * The sources whose records name a publication: `path`, where they do, and
 * `records`, the collection the account's own publications are in. Other
 * blogging apps' records only point at one of these (Offprint's, pckt's) or
 * name each article's own address (GreenGale's), so there is nothing to split.
 */
export const PUBLICATION_SOURCES = {
  'site.standard.document': { path: 'site', records: 'site.standard.publication' },
  'pub.leaflet.document': { path: 'publication', records: 'pub.leaflet.publication' },
}

/** How a connection's records name their publication, or null for one whose records don't. */
export function publicationSource(connection) {
  const collection = String(connection?.collection || '').trim()
  return !isLinked(connection) && Object.hasOwn(PUBLICATION_SOURCES, collection) ? PUBLICATION_SOURCES[collection] : null
}

/**
 * The row of a draft that is the pick (connectionForm.js gives every condition
 * an id as it is edited). One being typed by hand has an id of its own, so it
 * stays where it is typed until it is saved.
 */
export const PUBLICATION_ROW = 'publication'

const textOf = (x) => (typeof x === 'string' ? x.trim() : '')

/**
 * The condition that says which publications count: in a draft the row kept
 * for it, in a record the first that asks for one. Null when every one counts.
 */
export function publicationFilter(connection) {
  const source = publicationSource(connection)
  if (!source) return null
  const isPick = (f) => (f?.id ? f.id === PUBLICATION_ROW : (f?.op || 'eq') === 'eq' && textOf(f?.path) === source.path && !!textOf(f?.equals))
  return (connection.filters || []).find(isPick) || null
}

/** The publications picked, as the records name them: null when every one counts, [] when none is picked yet. */
export function pickedPublications(connection) {
  const f = publicationFilter(connection)
  return f ? valuesOf(f).filter(Boolean) : null
}

/** The conditions that aren't the pick. */
export function otherConditions(connection) {
  const pick = publicationFilter(connection)
  return (connection?.filters || []).filter((f) => f !== pick)
}

/**
 * A connection without the pick, for someone else: a copy of a tracker or a
 * challenge built from one counts its new owner's articles, which are in none
 * of the publications the first owner picked. The same object when there is none.
 */
export function withoutPublications(connection) {
  if (!publicationFilter(connection)) return connection
  const { filters: _all, ...rest } = connection
  const filters = otherConditions(connection)
  return filters.length ? { ...rest, filters } : rest
}

/* ---- the publications to pick from ---------------------------------------- */

// A condition's value has room for this much (the lexicons' maxLength).
const LONGEST_VALUE = 256
const fits = (value) => !!value && bytesOf(value) <= LONGEST_VALUE

export const isRecordAddress = (value) => String(value).startsWith('at://')

// A web address as people write it ("example.com/notes"), and the same for two
// ways of writing one; '' for what isn't one.
function siteOf(address) {
  const text = textOf(address)
  if (!text || isRecordAddress(text)) return ''
  try {
    const u = new URL(/^https?:\/\//i.test(text) ? text : `https://${text}`)
    return u.hostname.includes('.') ? `${u.host}${u.pathname}`.replace(/\/+$/, '') : ''
  } catch {
    return ''
  }
}

export const UNNAMED = 'Unnamed publication'

/** A publication's record as it is named: `{ name, site }`, either '' when it doesn't say. */
function readPublication(record) {
  const v = record && typeof record === 'object' ? record : {}
  return { name: (textOf(v.name) || textOf(v.title)).replace(/\s+/g, ' '), site: siteOf(v.url) || siteOf(v.base_path) || siteOf(v.domain) }
}

/** What to call a publication, by what the records name it and its own record (null when that isn't known). */
function nameOf(value, record) {
  const own = readPublication(record)
  return own.name || own.site || siteOf(value) || (isRecordAddress(value) ? UNNAMED : value)
}

/**
 * The publications to pick from, the one with most articles first:
 * `[{ key, name, site, records, values }]`. `values` is what a pick of it
 * stores, more than one where the articles name it by its record and by its
 * web address. `site` is that address, or for a publication nothing is known
 * of its record's key, which tells two of them apart.
 *
 * @param {{ own?: { uri: string, value: object }[], seen?: Record<string, number>,
 *   named?: Record<string, object|null>, picked?: string[] }} read
 *   own: the account's publications. seen: how many records name each value.
 *   named: the records of the publications that aren't the account's, or that
 *   it has no more. picked: the values the tracker counts already, which are
 *   always there to take away; two names of one publication are two choices
 *   while only one of them is picked, since only that one's articles count.
 */
export function publicationChoices({ own = [], seen = {}, named = {}, picked = [] } = {}) {
  const held = new Set(picked)
  const list = []
  const byValue = new Map()
  const add = (value, record) => {
    const name = nameOf(value, record)
    const site = readPublication(record).site || siteOf(value) || (name === UNNAMED ? value.split('/').pop() : '')
    const choice = { key: value, name, site, records: 0, values: [value] }
    list.push(choice)
    byValue.set(value, choice)
  }
  for (const p of own) if (fits(p?.uri) && !byValue.has(p.uri)) add(p.uri, p.value)
  const others = [...new Set([...Object.keys(seen), ...picked])].filter((v) => fits(v) && !byValue.has(v))
  for (const value of others.filter(isRecordAddress)) add(value, named[value])
  for (const value of others.filter((v) => !isRecordAddress(v))) {
    const site = siteOf(value)
    const same = site && list.find((c) => c.site === site && c.values.every((v) => held.has(v) === held.has(value)))
    if (same) {
      same.values.push(value)
      byValue.set(value, same)
    } else add(value, null)
  }
  for (const [value, n] of Object.entries(seen)) {
    const choice = byValue.get(value)
    if (choice) choice.records += Number(n) || 0
  }
  return list.sort((a, b) => b.records - a.records || a.name.localeCompare(b.name) || a.key.localeCompare(b.key))
}

/** Is a choice among the values picked? */
export const isPicked = (choice, picked) => choice.values.some((v) => (picked || []).includes(v))

/** The values picked once a choice is ticked or unticked. */
export function withPublication(picked, choice, on) {
  const rest = (picked || []).filter((v) => !choice.values.includes(v))
  return on ? [...rest, ...choice.values] : rest
}

/* ---- words ---------------------------------------------------------------- */

export const PUBLICATION_COPY = {
  legend: 'Which publications',
  every: 'Every publication',
  everyNote: 'One you start later counts too.',
  some: 'Only the ones I pick',
  list: 'Publications to count',
  pick: 'Pick a publication',
  none: 'There are no publications in your account yet.',
  failed: 'Couldn’t read your publications.',
  offline: 'Your publications can’t be listed while you’re offline.',
  noneCount: 'None are in the publications you picked.',
}

/**
 * The line under a choice: how many articles, in the source's words, then the
 * web address unless that is its name. `capped`: not all of them were read, so
 * no number is said.
 */
export function choiceLine(choice, source, { capped = false } = {}) {
  const n = choice.records
  const count = capped ? '' : n ? `${formatNum(n)} ${n === 1 ? source.one : source.many}` : `No ${source.many} yet`
  return [count, choice.site === choice.name ? '' : choice.site].filter(Boolean).join(' · ')
}

/**
 * The publications picked, in a row of the settings: their names, once every
 * one is known (`named`, by address), else how many there are.
 */
export function publicationsValue(values, named = null) {
  const list = values || []
  const known = !!named && list.every((v) => !isRecordAddress(v) || named[v])
  const names = known ? [...new Set(list.map((v) => nameOf(v, named[v])))] : []
  return known ? names.join(', ') : `${formatNum(list.length)} ${list.length === 1 ? 'publication' : 'publications'}`
}
