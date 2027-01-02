// Books, films and coffee kept in another app (D-31, P10; D-82, P56): pure,
// no React, no network. A Books tracker keeps your books in Bookhive
// (`buzz.bookhive.book`), a Films tracker your film diary in Popfeed
// (`social.popfeed.feed.*`) and a Coffee tracker your brews in Arabica
// (`social.arabica.alpha.*`; the shell needs only which one a tracker is, so
// what a brew and a bag of beans are is utils/coffee.js).
// Their records are the record of truth: the tracker is a connected number
// tracker (utils/connection.js) whose connection is fixed at create, counting
// finished books by `finishedAt`, films watched by `experiencedOn` or brews by
// `createdAt`, and the page draws the shelf, the diary or the brews straight
// from those records.
//
//   libraryOf(t)                     'books', 'films', 'coffee' or null: by its connection, never a flag
//   yearlyLibraryOf(t)               'books' or 'films': the ones read by the year
//   LIBRARIES[id]                    the app, its collections, its words, the connection
//   bookShelf(records, now)          the shelf: reading, want to read, finished, didn't finish
//   bookForm / setBookStatus /       the book sheet's draft, what stops a save,
//     setBookMeasure / bookProblem   and the record it writes (unknown fields kept);
//     / bookRecord                   your place in a book by percent or by page
//   booksUnderWay / underWayWords    the books being read, for a goal's head: how
//                                    much of a book they add up to, and the words
//   filmDiary(logs) / watchlist(…)   the diary by month and the watchlist
//   filmForm / filmProblem /         the film sheet's draft, what stops a save,
//     planFilmSave / planFilmDelete  and every write a save makes, in order
//
// The rules for writing another app's records (architecture rule 16): a
// record is only ever built here, from the one it replaces, so every field
// this app doesn't own (a cover, a tag, a field the app adds next year) is
// kept as it was; an identifier is only ever one a catalogue gave (a hiveId,
// a TMDB or IMDb id), never made up; a write names the version it replaces
// (`swapRecord`), so an edit made meanwhile in the other app is never
// overwritten blind.

import { getByPath, recordLocalDate } from './connection.js'
import { formatNum, starWords } from './format.js'
import { isLinked } from './linkSources.js'
import { typedDigits } from './scale.js'

export const BOOKHIVE_BOOK = 'buzz.bookhive.book'
export const POPFEED = Object.freeze({
  log: 'social.popfeed.feed.log',
  review: 'social.popfeed.feed.review',
  listItem: 'social.popfeed.feed.listItem',
  list: 'social.popfeed.feed.list',
})

/** Arabica's collections (D-82): a brew names its beans, brewer, grinder and recipe, and beans their roaster. */
export const ARABICA = Object.freeze({
  brew: 'social.arabica.alpha.brew',
  bean: 'social.arabica.alpha.bean',
  roaster: 'social.arabica.alpha.roaster',
  brewer: 'social.arabica.alpha.brewer',
  grinder: 'social.arabica.alpha.grinder',
  recipe: 'social.arabica.alpha.recipe',
})

const BOOK_STATUS_PREFIX = 'buzz.bookhive.defs#'
const FINISHED_TOKEN = `${BOOK_STATUS_PREFIX}finished`

export const LIBRARIES = Object.freeze({
  books: Object.freeze({
    id: 'books',
    app: 'Bookhive',
    appUrl: 'https://bookhive.buzz',
    name: 'Books',
    one: 'book',
    many: 'books',
    glyph: 'book',
    collection: BOOKHIVE_BOOK,
    collections: Object.freeze([BOOKHIVE_BOOK]),
    connection: Object.freeze({
      collection: BOOKHIVE_BOOK,
      metric: 'count',
      dateField: 'finishedAt',
      filters: Object.freeze([Object.freeze({ path: 'status', op: 'eq', equals: FINISHED_TOKEN })]),
    }),
  }),
  films: Object.freeze({
    id: 'films',
    app: 'Popfeed',
    appUrl: 'https://popfeed.social',
    name: 'Films',
    one: 'film',
    many: 'films',
    glyph: 'film',
    collection: POPFEED.log,
    collections: Object.freeze([POPFEED.log, POPFEED.review, POPFEED.listItem, POPFEED.list]),
    connection: Object.freeze({
      collection: POPFEED.log,
      metric: 'count',
      dateField: 'experiencedOn',
      filters: Object.freeze([Object.freeze({ path: 'creativeWorkType', op: 'eq', equals: 'movie' })]),
    }),
  }),
  coffee: Object.freeze({
    id: 'coffee',
    app: 'Arabica',
    appUrl: 'https://alpha.arabica.social',
    name: 'Coffee',
    one: 'brew',
    many: 'brews',
    glyph: 'cup',
    collection: ARABICA.brew,
    collections: Object.freeze([ARABICA.brew, ARABICA.bean, ARABICA.roaster, ARABICA.brewer, ARABICA.grinder, ARABICA.recipe]),
    // Every brew counts, so there is no condition: a tracker made before
    // D-82 to count Arabica's brews is a Coffee tracker.
    connection: Object.freeze({
      collection: ARABICA.brew,
      metric: 'count',
      dateField: 'createdAt',
      filters: Object.freeze([]),
    }),
    // Several a day: read by the day and the week, as any count is, with the
    // trends and the month a book a fortnight has no use for.
    daily: true,
  }),
})

export const LIBRARY_IDS = Object.freeze(['books', 'films', 'coffee'])

/**
 * Each library's words (spec §6 "Books and films", "Coffee"). `kept` is the
 * one sentence a sheet or New tracker says about where what you add goes: it
 * is the other app's record, public, whatever the tracker's Who can see it.
 * `tap` is the one-tap button's word, `addTo(name)` its name and the row of
 * Search and commands; `counts` what a tracker's settings say it counts;
 * `records` the page's section while its records are read, `offline` what it
 * says with no connection.
 */
export const LIBRARY_WORDS = Object.freeze({
  books: Object.freeze({
    importLabel: 'Count the books you’ve already finished',
    importNote: 'From your Bookhive shelf, each on the day you finished it.',
    kept: 'Books you add are saved to your Bookhive shelf, where anyone can see them.',
    add: 'Add a book',
    item: 'A book',
    find: 'Find a book',
    findHint: 'Title, author or ISBN',
    empty: 'Nothing on your shelf yet',
    none: 'No books match.',
    access: 'Saving to Bookhive needs your account’s say-so once.',
    tap: 'Add',
    addTo: (name) => `Add a book to ${name}`,
    counts: 'Books you finish',
    verb: 'finished',
    records: 'Your shelf',
    loading: 'Loading your shelf',
    failed: 'Your Bookhive shelf didn’t load',
    offline: 'Your shelf loads once you’re back online.',
  }),
  films: Object.freeze({
    importLabel: 'Count the films already in your diary',
    importNote: 'From your Popfeed diary, each on the day you watched it.',
    kept: 'Films you log are saved to your Popfeed diary, where anyone can see them.',
    add: 'Log a film',
    item: 'A film',
    find: 'Find a film',
    findHint: 'A film’s title',
    empty: 'Nothing in your diary yet',
    none: 'No films match.',
    access: 'Saving to Popfeed needs your account’s say-so once.',
    tap: 'Log',
    addTo: (name) => `Log a film in ${name}`,
    counts: 'Films you watch',
    verb: 'watched',
    records: 'Your diary',
    loading: 'Loading your diary',
    failed: 'Your Popfeed diary didn’t load',
    offline: 'Your diary loads once you’re back online.',
  }),
  coffee: Object.freeze({
    importLabel: 'Count the brews you’ve already logged',
    importNote: 'From your brews in Arabica, each on the day you made it.',
    kept: 'Brews, beans and gear you add are saved to Arabica, where anyone can see them.',
    add: 'Log a brew',
    item: 'A brew',
    empty: 'No brews yet',
    access: 'Saving to Arabica needs your account’s say-so once.',
    tap: 'Log',
    addTo: (name) => `Log a brew in ${name}`,
    counts: 'Brews you log',
    verb: 'brewed',
    records: 'Your brews',
    loading: 'Loading your brews',
    failed: 'Your brews didn’t load',
    offline: 'Your brews and beans load once you’re back online.',
  }),
})

/** A library by id, or null. */
export function libraryById(id) {
  return Object.prototype.hasOwnProperty.call(LIBRARIES, id) ? LIBRARIES[id] : null
}

/** A fresh, writable copy of a library's connection (no `connectedAt`: the draft builder stamps it). */
export function libraryConnection(id) {
  const lib = libraryById(id)
  if (!lib) return null
  const c = lib.connection
  return { collection: c.collection, metric: c.metric, dateField: c.dateField, filters: c.filters.map((f) => ({ ...f })) }
}

/**
 * Which library a connection is: its collection, a count, and the library's
 * condition among its conditions. Anything else (a sum, another collection,
 * Bookhive counted without the finished condition) is a plain connection.
 */
export function libraryOfConnection(conn) {
  if (!conn?.collection || isLinked(conn)) return null
  if ((conn.metric || 'count') !== 'count') return null
  for (const id of LIBRARY_IDS) {
    const want = LIBRARIES[id].connection
    if (conn.collection !== want.collection) continue
    const filters = Array.isArray(conn.filters) ? conn.filters : []
    // A library that counts every record has no condition: with one, it is a count of some of them.
    if (!want.filters.length && filters.length) continue
    const has = want.filters.every((w) => filters.some((f) => f && f.path === w.path && (f.op || 'eq') === w.op && String(f.equals ?? '') === w.equals))
    if (has) return id
  }
  return null
}

/** A tracker's (or a New tracker draft's) library: 'books', 'films', 'coffee' or null. */
export function libraryOf(trackerOrDraft) {
  const t = trackerOrDraft
  if (!t) return null
  const substrate = t.substrate ?? t.value?.substrate
  if (substrate && substrate !== 'number') return null
  return libraryOfConnection(t.value?.connection ?? t.connection)
}

/**
 * A library read by the year, 'books' or 'films', or null: its head, row and
 * tile count this year, and its page has no days to chart. Coffee is read as
 * any count that fills itself in is, by the day and the week.
 */
export function yearlyLibraryOf(trackerOrDraft) {
  const id = libraryOf(trackerOrDraft)
  return id && !LIBRARIES[id].daily ? id : null
}

/** What the page and its sheets say while the records can't be read offline. */
export function libraryOfflineWords(id) {
  return LIBRARY_WORDS[id]?.offline || ''
}

/* ==========================================================================
   Stars: both apps store 1 to 10, drawn as five stars in halves
   ========================================================================== */

/** A rating as the apps store it: a whole number 1 to 10, or null. */
export function cleanStars(n) {
  const v = Number(n)
  if (!Number.isFinite(v)) return null
  const r = Math.round(v)
  return r >= 1 && r <= 10 ? r : null
}

export { starWords }

/* ==========================================================================
   Dates
   ========================================================================== */

const two = (n) => String(n).padStart(2, '0')
const BARE_DAY = /^\d{4}-\d{2}-\d{2}$/

/** 'YYYY-MM-DD' of a Date, local. */
export function dayOf(d) {
  return `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`
}

/** The local day a stored date names ('' when it names none). */
export function storedDay(raw) {
  if (!raw) return ''
  return recordLocalDate({ d: raw }, 'd') || ''
}

/** Is `s` a real 'YYYY-MM-DD'? */
export function isDay(s) {
  if (!BARE_DAY.test(String(s || ''))) return false
  const [y, m, d] = s.split('-').map(Number)
  const t = new Date(y, m - 1, d)
  return t.getFullYear() === y && t.getMonth() === m - 1 && t.getDate() === d
}

/**
 * A day as an instant to store, as Bookhive stores `startedAt` and
 * `finishedAt`: the stored one when it is still that day (never rewritten for
 * nothing), else noon that day, local (so it reads back as that day anywhere
 * nearby). Today is now, as the apps write it.
 */
export function instantFor(day, prev, now = new Date()) {
  if (!isDay(day)) return undefined
  if (prev && storedDay(prev) === day) return prev
  if (day === dayOf(now)) return now.toISOString()
  const [y, m, d] = day.split('-').map(Number)
  return new Date(y, m - 1, d, 12, 0, 0).toISOString()
}

const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']
const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

/** "3 Dec", or "3 Dec 2024" in another year. */
export function dayWords(day, now = new Date()) {
  if (!isDay(day)) return ''
  const [y, m, d] = day.split('-').map(Number)
  return `${d} ${MONTHS_SHORT[m - 1]}${y === now.getFullYear() ? '' : ` ${y}`}`
}

/** "December", or "December 2024" in another year. */
export function monthWords(month, now = new Date()) {
  const [y, m] = String(month || '').split('-').map(Number)
  if (!y || !m) return ''
  return `${MONTHS[m - 1]}${y === now.getFullYear() ? '' : ` ${y}`}`
}

/* ==========================================================================
   Text
   ========================================================================== */

const segmenter = typeof Intl !== 'undefined' && Intl.Segmenter ? new Intl.Segmenter(undefined, { granularity: 'grapheme' }) : null
function graphemes(s) {
  const t = String(s ?? '')
  return segmenter ? Array.from(segmenter.segment(t), (x) => x.segment) : Array.from(t)
}
/** How many graphemes (what a reader counts as characters). */
export function graphemeCount(s) {
  return graphemes(s).length
}

/** The most a book's review holds (Bookhive's `review`, maxGraphemes). */
export const BOOK_REVIEW_MAX = 15000
/** The most a film's review holds (Popfeed's `text` is 100000 bytes; this keeps it well under). */
export const FILM_REVIEW_MAX = 15000

/** Authors as Bookhive stores them (tab separated) → a list. */
export function authorsList(authors) {
  return String(authors || '')
    .split('\t')
    .map((a) => a.trim())
    .filter(Boolean)
}

/** "Susanna Clarke", "A and B", "A, B and C". */
export function namesText(list) {
  const xs = (list || []).filter(Boolean)
  if (xs.length <= 1) return xs[0] || ''
  return `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`
}

const own = (o, k) => o != null && Object.prototype.hasOwnProperty.call(o, k)
const rkeyOf = (uri) => String(uri || '').split('/').pop() || ''
const atUri = (did, collection, rkey) => `at://${did}/${collection}/${rkey}`

/* ==========================================================================
   Books (Bookhive)
   ========================================================================== */

/** The shelves, in the order the sheet offers them. */
export const BOOK_STATUSES = Object.freeze([
  Object.freeze({ id: 'reading', label: 'Reading', heading: 'Reading now' }),
  Object.freeze({ id: 'wantToRead', label: 'Want to read', heading: 'Want to read' }),
  Object.freeze({ id: 'finished', label: 'Finished', heading: 'Finished' }),
  Object.freeze({ id: 'abandoned', label: 'Didn’t finish', heading: 'Didn’t finish' }),
])
const BOOK_STATUS_IDS = BOOK_STATUSES.map((s) => s.id)

/** A record's shelf: 'reading', 'wantToRead', 'finished', 'abandoned', or null (none, or one this app doesn't know). */
export function bookStatusOf(value) {
  const raw = String(value?.status || '')
  const id = raw.includes('#') ? raw.slice(raw.lastIndexOf('#') + 1) : raw
  return BOOK_STATUS_IDS.includes(id) ? id : null
}

/** What the shelf says about a catalogue hit already on it: "On your shelf · Reading". */
export function onShelfWords(record) {
  const st = BOOK_STATUSES.find((x) => x.id === bookStatusOf(record?.value))
  return st ? `On your shelf · ${st.label}` : 'On your shelf'
}

/** A shelf's token, as Bookhive writes it. */
export function bookStatusToken(id) {
  return BOOK_STATUS_IDS.includes(id) ? `${BOOK_STATUS_PREFIX}${id}` : undefined
}

/**
 * A Bookhive search hit as the sheet reads it. Only a hit with a hiveId is a
 * book this app can save: Bookhive keeps a record only for a book in its
 * catalogue.
 */
export function catalogBook(hit) {
  if (!hit || typeof hit !== 'object') return null
  const hiveId = String(hit.id || hit.identifiers?.hiveId || '').trim()
  const title = String(hit.title || '').trim()
  // Bookhive's record needs both, and an author: a hit without one can't be kept.
  if (!hiveId || !title || !String(hit.authors || '').trim()) return null
  const ids = hit.identifiers && typeof hit.identifiers === 'object' ? hit.identifiers : {}
  const identifiers = { hiveId }
  for (const k of ['goodreadsId', 'isbn10', 'isbn13']) if (typeof ids[k] === 'string' && ids[k].trim()) identifiers[k] = ids[k].trim()
  const pages = Number(hit.numPages)
  const year = Number(hit.publicationYear)
  return {
    hiveId,
    title,
    authors: String(hit.authors || '').trim(),
    year: Number.isInteger(year) && year > 0 ? year : null,
    pages: Number.isInteger(pages) && pages > 0 ? pages : null,
    cover: typeof hit.cover === 'string' && /^https:\/\//.test(hit.cover) ? hit.cover : null,
    thumbnail: typeof hit.thumbnail === 'string' && /^https:\/\//.test(hit.thumbnail) ? hit.thumbnail : null,
    identifiers,
  }
}

/** "Susanna Clarke · 2020 · 245 pages": a search hit's line. */
export function catalogBookLine(book) {
  if (!book) return ''
  return [namesText(authorsList(book.authors)), book.year, book.pages ? `${book.pages} pages` : null].filter(Boolean).join(' · ')
}

/** The record on your shelf for a catalogue book (by its hiveId), or null. */
export function findBook(records, hiveId) {
  if (!hiveId) return null
  return (records || []).find((r) => r?.value?.hiveId === hiveId) || null
}

/** The percent a record's progress holds, when it is one Bookhive takes (a whole number 0 to 100), else null. */
function heldPercent(progress) {
  const n = progress?.percent
  return Number.isInteger(n) && n >= 0 && n <= 100 ? n : null
}

/** The two ways the sheet keeps your place in a book (P10.4). */
export const BOOK_MEASURES = Object.freeze([
  Object.freeze({ id: 'percent', label: 'Percent' }),
  Object.freeze({ id: 'page', label: 'Page' }),
])

/**
 * The book sheet's draft: from the record on your shelf when there is one,
 * else a new book starting on Want to read. Pages read are whole numbers as
 * text, as typed. `measure` is how your place is kept (P10.4): by page for a
 * book that already has one, by percent for any other, a new one too.
 */
export function bookForm(record, { pages = null } = {}) {
  const v = record?.value || null
  const p = v?.bookProgress || {}
  const page = Number.isInteger(p.currentPage) ? String(p.currentPage) : ''
  const percent = heldPercent(p)
  return {
    status: (v && bookStatusOf(v)) || (v ? '' : 'wantToRead'),
    started: storedDay(v?.startedAt),
    finished: storedDay(v?.finishedAt),
    stars: cleanStars(v?.stars),
    review: typeof v?.review === 'string' ? v.review : '',
    owned: v?.owned === true,
    measure: page ? 'page' : 'percent',
    percent: percent == null ? '' : String(percent),
    page,
    pages: Number.isInteger(p.totalPages) ? String(p.totalPages) : pages ? String(pages) : '',
  }
}

/**
 * Choose a shelf: Reading starts today when it has no start yet, Finished
 * finishes today when it has no finish yet (each can be changed after).
 */
export function setBookStatus(form, status, today) {
  if (!BOOK_STATUS_IDS.includes(status)) return form
  const next = { ...form, status }
  if (status === 'reading' && !next.started) next.started = today
  if (status === 'finished' && !next.finished) next.finished = today
  return next
}

/** What is typed in On page and Pages: its digits, the viewer's own read as 0 to 9. */
export const pageTyped = (text, locale) => typedDigits(text, { locale })

const wholeOrNull = (s) => {
  const t = String(s ?? '').trim()
  if (!t) return null
  return /^\d+$/.test(t) ? Number(t) : NaN
}

/** How a draft keeps your place: 'percent' or 'page' (a draft from before P10.4 has none: by page). */
const measureOf = (form) => (form?.measure === 'percent' ? 'percent' : 'page')

/**
 * Choose how your place is kept (P10.4). Going to percent with none yet, the
 * page you were on says it (120 of 240 is 50); going to page fills nothing: a
 * page worked out from a percent would be a guess.
 */
export function setBookMeasure(form, measure) {
  if (measure !== 'percent' && measure !== 'page') return form
  const next = { ...form, measure }
  if (measure === 'percent' && String(next.percent ?? '') === '') {
    const page = wholeOrNull(next.page)
    const pages = wholeOrNull(next.pages)
    if (page > 0 && pages > 0 && page <= pages) next.percent = String(Math.round((page / pages) * 100))
  }
  return next
}

/** What stops the book sheet's Save, in words, or ''. */
export function bookProblem(form, { today } = {}) {
  if (!BOOK_STATUS_IDS.includes(form?.status)) return 'Choose a shelf for it.'
  if (measureOf(form) === 'percent') {
    const percent = wholeOrNull(form.percent)
    if (Number.isNaN(percent) || percent > 100) return 'The percent is a whole number from 0 to 100.'
  } else {
    const page = wholeOrNull(form.page)
    const pages = wholeOrNull(form.pages)
    if (Number.isNaN(page) || page === 0) return 'The page is a whole number, 1 or more.'
    if (Number.isNaN(pages) || pages === 0) return 'The pages are a whole number, 1 or more.'
    if (page != null && pages != null && page > pages) return `The page is past the last one, ${pages}.`
  }
  if (form.started && !isDay(form.started)) return 'The day you started isn’t a date.'
  if (form.finished && !isDay(form.finished)) return 'The day you finished isn’t a date.'
  if (today && form.started > today) return 'The day you started is still to come.'
  if (today && form.status === 'finished' && form.finished > today) return 'The day you finished is still to come.'
  if (form.status === 'finished' && form.started && form.finished && form.finished < form.started) return 'It finishes before it starts.'
  if (graphemeCount(form.review) > BOOK_REVIEW_MAX) return `A review holds ${formatNum(BOOK_REVIEW_MAX)} characters at most.`
  return ''
}

/**
 * The record a book sheet saves: the one it replaces with only what the sheet
 * owns changed (status, dates, stars, review, a copy you own, pages read), or
 * a new one from the catalogue book. A field the sheet doesn't show for the
 * shelf chosen (the finish of a book you are reading again) is left as it
 * was; a cleared star or review is removed. `cover` is a blob ref already
 * uploaded, for a new book only.
 *
 * Your place by percent (P10.4) writes Bookhive's own `percent` (0 to 100)
 * and when; the book's pages stay, and a page number only leaves when the
 * place was kept by page before, since it would no longer be where you are.
 * Nothing changed writes nothing, as by page.
 */
export function bookRecord(prev, form, { book = null, now = new Date(), cover = null } = {}) {
  const base = prev ? { ...prev } : null
  const out = base || {
    $type: BOOKHIVE_BOOK,
    title: String(book?.title || '').slice(0, 512),
    authors: String(book?.authors || '').slice(0, 2048),
    hiveId: book?.hiveId,
    createdAt: now.toISOString(),
  }
  if (!base && book?.identifiers) out.identifiers = { ...book.identifiers }
  if (!base && cover) out.cover = cover
  out.$type = BOOKHIVE_BOOK
  out.status = bookStatusToken(form.status) || out.status

  if (form.status === 'reading' || form.status === 'finished' || form.status === 'abandoned') {
    const started = instantFor(form.started, prev?.startedAt, now)
    if (started) out.startedAt = started
    else if (!form.started) delete out.startedAt
  }
  if (form.status === 'finished') {
    const finished = instantFor(form.finished, prev?.finishedAt, now) || instantFor(dayOf(now), null, now)
    out.finishedAt = finished
  }

  const stars = cleanStars(form.stars)
  if (stars != null) out.stars = stars
  else delete out.stars
  const review = String(form.review || '').trim()
  if (review) out.review = review
  else delete out.review
  if (form.owned) out.owned = true
  else if (own(out, 'owned')) out.owned = false

  if (form.status === 'reading' && measureOf(form) === 'percent') {
    const percent = wholeOrNull(form.percent)
    const pages = wholeOrNull(form.pages)
    const prevP = prev?.bookProgress && typeof prev.bookProgress === 'object' ? prev.bookProgress : null
    const changed = prevP ? percent !== heldPercent(prevP) || Number.isInteger(prevP.currentPage) : percent != null || pages != null
    if (changed) {
      const p = { ...(prevP || {}) }
      if (percent != null) p.percent = percent
      else delete p.percent
      delete p.currentPage
      // A new book keeps the pages its catalogue gave.
      if (!prevP && pages != null) p.totalPages = pages
      p.updatedAt = now.toISOString()
      out.bookProgress = p
    }
  } else if (form.status === 'reading') {
    const page = wholeOrNull(form.page)
    const pages = wholeOrNull(form.pages)
    const prevP = prev?.bookProgress && typeof prev.bookProgress === 'object' ? prev.bookProgress : null
    const changed = !prevP || (page ?? null) !== (prevP.currentPage ?? null) || (pages ?? null) !== (prevP.totalPages ?? null)
    if (page != null || pages != null || prevP) {
      if (changed) {
        const p = { ...(prevP || {}) }
        if (page != null) p.currentPage = page
        else delete p.currentPage
        if (pages != null) p.totalPages = pages
        else delete p.totalPages
        if (page != null && pages != null) p.percent = Math.min(100, Math.max(0, Math.round((page / pages) * 100)))
        else delete p.percent
        p.updatedAt = now.toISOString()
        out.bookProgress = p
      }
    }
  }
  return out
}

/** "Page 120 of 245", "Page 120", "Started 3 Dec"; '' for none. */
export function readingLine(value, now = new Date()) {
  const p = value?.bookProgress || {}
  if (Number.isInteger(p.currentPage) && Number.isInteger(p.totalPages)) return `Page ${p.currentPage} of ${p.totalPages}`
  if (Number.isInteger(p.currentPage)) return `Page ${p.currentPage}`
  if (Number.isInteger(p.percent)) return `${p.percent}% read`
  const started = storedDay(value?.startedAt)
  return started ? `Started ${dayWords(started, now)}` : ''
}

/** How far through a book you are, for a bar: { value, max }, or null. */
export function readingProgress(value) {
  const p = value?.bookProgress || {}
  if (Number.isInteger(p.currentPage) && Number.isInteger(p.totalPages) && p.totalPages > 0) return { value: Math.min(p.currentPage, p.totalPages), max: p.totalPages }
  if (Number.isInteger(p.percent)) return { value: Math.min(100, Math.max(0, p.percent)), max: 100 }
  return null
}

/** How far through a book you are as a share, 0 to 1; null when its record doesn't say. */
export function readingShare(value) {
  const p = readingProgress(value)
  return p && p.max > 0 ? Math.min(1, Math.max(0, p.value / p.max)) : null
}

/**
 * The books you are reading, for the head of a tracker that counts finished
 * ones (P10.4): how many (`count`), how much of a book they add up to
 * (`share`: one half read is 0.5, one with no place kept adds nothing) and,
 * for a single book with a place, how far through it is (`percent`, else
 * null). Null when nothing is being read.
 */
export function booksUnderWay(records) {
  let count = 0
  let known = 0
  let share = 0
  for (const r of records || []) {
    if (bookStatusOf(r?.value) !== 'reading') continue
    count++
    const one = readingShare(r.value)
    if (one == null) continue
    known++
    share += one
  }
  if (!count) return null
  return { count, share: Math.round(share * 1000) / 1000, percent: count === 1 && known === 1 ? Math.round(share * 100) : null }
}

/** What a head says of the books being read: "1 in progress, 35% read.", "3 in progress."; '' for none. */
export function underWayWords(under) {
  const n = Number(under?.count) || 0
  if (n < 1) return ''
  if (n === 1 && under.percent > 0) return `1 in progress, ${under.percent}% read.`
  return `${formatNum(n)} in progress.`
}

/**
 * One book as a shelf row: its title, its authors, the line the shelf says
 * ("Page 120 of 245"; "Finished 3 Dec · 4½ stars"), how far through.
 */
export function bookRow(record, now = new Date()) {
  const v = record?.value || {}
  const status = bookStatusOf(v)
  const finished = storedDay(v.finishedAt)
  const stars = starWords(v.stars)
  let line = ''
  if (status === 'reading') line = readingLine(v, now)
  else if (status === 'finished') line = [finished ? `Finished ${dayWords(finished, now)}` : 'Finished', stars].filter(Boolean).join(' · ')
  else if (status === 'abandoned') line = ['Didn’t finish', stars].filter(Boolean).join(' · ')
  else line = stars
  return {
    uri: record?.uri || '',
    rkey: rkeyOf(record?.uri),
    title: String(v.title || 'Untitled'),
    authors: namesText(authorsList(v.authors)),
    status,
    line,
    progress: status === 'reading' ? readingProgress(v) : null,
    finished,
    hiveId: typeof v.hiveId === 'string' ? v.hiveId : '',
    cover: v.cover || null,
  }
}

/**
 * The shelf: reading (newest progress first), want to read (newest added
 * first), finished (newest finish first, with this year's count) and
 * didn't finish; a book on no shelf this app knows sits in `other`.
 */
export function bookShelf(records, now = new Date()) {
  const rows = (records || []).filter((r) => r?.value).map((r) => ({ record: r, row: bookRow(r, now) }))
  const stamp = (r, ...keys) => {
    for (const k of keys) {
      const v = getByPath(r.record.value, k)
      if (v) return String(v)
    }
    return ''
  }
  const by = (...keys) => (a, b) => stamp(b, ...keys).localeCompare(stamp(a, ...keys))
  const pick = (status) => rows.filter((r) => r.row.status === status)
  const year = String(now.getFullYear())
  const finished = pick('finished').sort((a, b) => (b.row.finished || '').localeCompare(a.row.finished || '') || by('createdAt')(a, b))
  return {
    reading: pick('reading').sort(by('bookProgress.updatedAt', 'startedAt', 'createdAt')).map((r) => r.row),
    wantToRead: pick('wantToRead').sort(by('createdAt')).map((r) => r.row),
    finished: finished.map((r) => r.row),
    finishedThisYear: finished.filter((r) => (r.row.finished || '').startsWith(year)).length,
    abandoned: pick('abandoned').sort(by('finishedAt', 'createdAt')).map((r) => r.row),
    other: pick(null).sort(by('createdAt')).map((r) => r.row),
    total: rows.length,
  }
}

/* ==========================================================================
   Films (Popfeed)
   ========================================================================== */

/**
 * A film from the catalogue (a Wikidata answer, catalogService#searchFilms)
 * as the sheet reads it. Only one with a TMDB id is a film this app can save:
 * Popfeed matches works by it.
 */
export function catalogFilm(hit) {
  if (!hit || typeof hit !== 'object') return null
  const tmdbId = String(hit.tmdbId || '').trim()
  const title = String(hit.title || '').trim()
  if (!/^\d+$/.test(tmdbId) || !title) return null
  const imdbId = /^tt\d+$/.test(String(hit.imdbId || '').trim()) ? String(hit.imdbId).trim() : null
  const year = Number(hit.year)
  const directors = Array.isArray(hit.directors) ? hit.directors.map((d) => String(d || '').trim()).filter(Boolean) : []
  const release = typeof hit.releaseDate === 'string' && /^\d{4}-\d{2}-\d{2}/.test(hit.releaseDate) ? `${hit.releaseDate.slice(0, 10)}T00:00:00.000Z` : null
  return { tmdbId, imdbId, title, year: Number.isInteger(year) && year > 0 ? year : null, directors, releaseDate: release }
}

/** "2016 · Denis Villeneuve": a film's line. */
export function catalogFilmLine(film) {
  if (!film) return ''
  return [film.year, namesText(film.directors)].filter(Boolean).join(' · ')
}

/** A film's identifiers as Popfeed stores them: the TMDB id and the IMDb id, each when known (never an empty one). */
export function filmIdentifiers(film) {
  const ids = {}
  if (film.tmdbId) ids.tmdbId = String(film.tmdbId)
  if (film.imdbId) ids.imdbId = film.imdbId
  return ids
}

/** Do two records (or a record and a film) name the same work: the same TMDB id, else the same IMDb id. */
export function sameWork(a, b) {
  const x = a?.identifiers || (a?.tmdbId ? a : {})
  const y = b?.identifiers || (b?.tmdbId ? b : {})
  if (x.tmdbId && y.tmdbId) return String(x.tmdbId) === String(y.tmdbId)
  if (x.imdbId && y.imdbId) return String(x.imdbId) === String(y.imdbId)
  return false
}

/** A film as a stored record names it (a log, a review or a list item), for the sheet's head. */
export function filmFromRecord(value) {
  if (!value) return null
  const ids = value.identifiers || {}
  const release = typeof value.releaseDate === 'string' ? value.releaseDate : ''
  const year = /^\d{4}/.test(release) ? Number(release.slice(0, 4)) : null
  const credit = String(value.mainCredit || '').trim()
  return {
    tmdbId: ids.tmdbId ? String(ids.tmdbId) : '',
    imdbId: ids.imdbId || null,
    title: String(value.title || 'Untitled'),
    year,
    directors: credit ? [credit] : [],
    releaseDate: release || null,
    poster: value.poster || null,
  }
}

const isMovie = (r) => r?.value?.creativeWorkType === 'movie'
// A poster some apps keep as an address beside (or instead of) a blob.
const posterUrlOf = (v) => (typeof v?.posterUrl === 'string' && /^https:\/\//.test(v.posterUrl) ? v.posterUrl : null)

/** Popfeed's own system lists, named and described as Popfeed names them. */
export const FILM_LISTS = Object.freeze({
  watched: Object.freeze({ listType: 'watched_movies', name: 'Watched Movies', description: 'A list of movies I have watched' }),
  watchlist: Object.freeze({ listType: 'movie_watchlist', name: 'Movie Watchlist', description: 'A list of movies I want to watch' }),
})

/** The list of a system type in your repo (the oldest when there are several), or null. */
export function systemList(lists, listType) {
  const found = (lists || []).filter((l) => l?.value?.listType === listType)
  if (!found.length) return null
  return found.sort((a, b) => String(a.value.createdAt || '').localeCompare(String(b.value.createdAt || '')) || String(a.uri).localeCompare(String(b.uri)))[0]
}

/** A list item's list: by its `listUri`, else by its `listType`. */
function itemIn(item, list, listType) {
  const v = item?.value || {}
  if (list && v.listUri) return v.listUri === list.uri
  return v.listType === listType
}

/** Your watchlist: the films in Movie Watchlist, newest added first. */
export function filmWatchlist(items, lists) {
  const list = systemList(lists, FILM_LISTS.watchlist.listType)
  return (items || [])
    .filter((i) => isMovie(i) && itemIn(i, list, FILM_LISTS.watchlist.listType))
    .sort((a, b) => String(b.value.addedAt || '').localeCompare(String(a.value.addedAt || '')))
    .map((i) => {
      const film = filmFromRecord(i.value)
      return { uri: i.uri, rkey: rkeyOf(i.uri), title: film.title, line: catalogFilmLine(film), film, poster: i.value.poster || null, posterUrl: posterUrlOf(i.value) }
    })
}

/** The watchlist item for a film, or null. */
export function watchlistItemFor(items, lists, film) {
  const list = systemList(lists, FILM_LISTS.watchlist.listType)
  return (items || []).find((i) => isMovie(i) && itemIn(i, list, FILM_LISTS.watchlist.listType) && sameWork(i.value, film)) || null
}

/** The Watched Movies item for a film, or null. */
export function watchedItemFor(items, lists, film) {
  const list = systemList(lists, FILM_LISTS.watched.listType)
  return (items || []).find((i) => isMovie(i) && itemIn(i, list, FILM_LISTS.watched.listType) && sameWork(i.value, film)) || null
}

/** A log's review, by the log's `reviewUri`, else a review that names the log. */
export function reviewFor(log, reviews) {
  if (!log) return null
  const uri = log.value?.reviewUri
  const list = reviews || []
  return (uri && list.find((r) => r.uri === uri)) || list.find((r) => r.value?.logUri === log.uri) || null
}

/**
 * The diary: films watched (Popfeed logs of a movie), newest first, by month.
 * Each row: the title, the day, the year and director, the stars, whether it
 * was seen before, and whether it has a written review.
 */
export function filmDiary(logs, reviews = [], now = new Date()) {
  // reviewFor, for a whole diary: each review by its address and by the log it
  // names, the first of two in the list as there.
  const byUri = new Map()
  const byLog = new Map()
  for (const r of reviews || []) {
    if (!byUri.has(r.uri)) byUri.set(r.uri, r)
    if (!byLog.has(r.value?.logUri)) byLog.set(r.value?.logUri, r)
  }
  const rows = (logs || [])
    .filter((l) => isMovie(l) && isDay(l.value?.experiencedOn))
    .map((l) => {
      const v = l.value
      const film = filmFromRecord(v)
      const review = (v.reviewUri && byUri.get(v.reviewUri)) || byLog.get(l.uri)
      return {
        uri: l.uri,
        rkey: rkeyOf(l.uri),
        title: film.title,
        day: v.experiencedOn,
        dayWords: dayWords(v.experiencedOn, now),
        line: catalogFilmLine(film),
        stars: cleanStars(v.rating ?? review?.value?.rating),
        revisit: v.isRevisit === true,
        reviewed: !!String(review?.value?.text || '').trim(),
        poster: v.poster || null,
        posterUrl: posterUrlOf(v),
      }
    })
    .sort((a, b) => b.day.localeCompare(a.day) || String(b.uri).localeCompare(String(a.uri)))
  const months = []
  for (const r of rows) {
    const key = r.day.slice(0, 7)
    let m = months[months.length - 1]
    if (!m || m.month !== key) {
      m = { month: key, label: monthWords(key, now), rows: [] }
      months.push(m)
    }
    m.rows.push(r)
  }
  return { months, total: rows.length }
}

/**
 * The film sheet's draft. `watched` or `watchlist`; the day it was watched
 * (today for a new one); stars; the review and its spoilers; seen before;
 * and, for a film on your watchlist, whether logging it takes it off (on).
 */
export function filmForm({ log = null, review = null, onWatchlist = false, today } = {}) {
  const v = log?.value || null
  const r = review?.value || null
  return {
    status: v ? 'watched' : onWatchlist ? 'watchlist' : 'watched',
    day: v?.experiencedOn && isDay(v.experiencedOn) ? v.experiencedOn : today || '',
    stars: cleanStars(v?.rating ?? r?.rating),
    review: typeof r?.text === 'string' ? r.text : '',
    spoilers: r?.containsSpoilers === true,
    revisit: v?.isRevisit === true,
    unwatchlist: true,
  }
}

/** What stops the film sheet's Save, in words, or ''. */
export function filmProblem(form, { today } = {}) {
  if (form?.status !== 'watched' && form?.status !== 'watchlist') return 'Choose watched or want to watch.'
  if (form.status === 'watchlist') return ''
  if (!isDay(form.day)) return 'Choose the day you watched it.'
  if (today && form.day > today) return 'That day is still to come.'
  if (String(form.review || '').trim() && cleanStars(form.stars) == null) return 'Give it stars to keep a review: Popfeed keeps a review with its stars.'
  if (graphemeCount(form.review) > FILM_REVIEW_MAX) return `A review holds ${formatNum(FILM_REVIEW_MAX)} characters at most.`
  return ''
}

// The work, as each Popfeed record names it.
function workFields(film) {
  const out = { creativeWorkType: 'movie', identifiers: filmIdentifiers(film), title: String(film.title).slice(0, 1000) }
  const credit = namesText(film.directors || []).slice(0, 1000)
  if (credit) {
    out.mainCredit = credit
    out.mainCreditRole = 'director'
  }
  if (film.releaseDate) out.releaseDate = film.releaseDate
  return out
}

// The work fields a log already carries, for a review added to it later.
const WORK_KEYS = ['creativeWorkType', 'identifiers', 'title', 'mainCredit', 'mainCreditRole', 'releaseDate', 'genres']
function workFrom(value) {
  const out = {}
  for (const k of WORK_KEYS) if (own(value, k)) out[k] = value[k]
  return out
}

/**
 * A record's base: the one it replaces, kept whole (the work never changes on
 * an edit), else the work as `from` (a log) names it, else the catalogue film's.
 */
function withWork(prev, film, from = null) {
  if (prev) return { ...prev }
  return from ? workFrom(from) : { ...workFields(film) }
}

/** The system list record to make when it isn't in your repo yet. */
export function listRecord(kind, now = new Date()) {
  const l = FILM_LISTS[kind]
  return { $type: POPFEED.list, name: l.name, listType: l.listType, description: l.description, ordered: false, tags: [], createdAt: now.toISOString() }
}

/**
 * Every write a film sheet's Save makes, in order, as ops for the service
 * (`{ op: 'create' | 'put' | 'delete', collection, rkey, record?, swap? }`):
 *
 *   Want to watch: the Movie Watchlist list when you have none, then the
 *   film's item in it (none when it is there already).
 *
 *   Watched: the review first when it has stars (it names the log), then the
 *   log (it names the review), then the film's Watched Movies item: the
 *   watchlist's item moved there when Take it off your watchlist is on (as
 *   Popfeed moves one), else a new one, else the one already there is left
 *   alone (a film seen again keeps its first). Editing a log rewrites it and
 *   its review only: stars cleared take the review away.
 *
 * `state` is `{ did, logs, reviews, items, lists }` (records with `uri` and
 * `cid`); `tid()` gives a fresh rkey. The work fields come from `film` for a
 * new record, and stay as stored on an edit.
 */
export function planFilmSave(state, form, film, { log = null, now = new Date(), tid } = {}) {
  const { did } = state
  const ops = []
  const iso = now.toISOString()
  const lists = [...(state.lists || [])]

  // A system list, made first when it isn't there.
  const ensureList = (kind) => {
    const existing = systemList(lists, FILM_LISTS[kind].listType)
    if (existing) return existing.uri
    const rkey = tid()
    const record = listRecord(kind, now)
    ops.push({ op: 'create', collection: POPFEED.list, rkey, record })
    const uri = atUri(did, POPFEED.list, rkey)
    lists.push({ uri, value: record })
    return uri
  }

  if (form.status === 'watchlist') {
    if (log) return ops // a diary entry stays one: the watchlist is a film's, not a log's
    if (watchlistItemFor(state.items, state.lists, film)) return ops
    const listUri = ensureList('watchlist')
    ops.push({
      op: 'create',
      collection: POPFEED.listItem,
      rkey: tid(),
      record: { $type: POPFEED.listItem, ...workFields(film), listUri, listType: FILM_LISTS.watchlist.listType, addedAt: iso },
    })
    return ops
  }

  // Watched.
  const stars = cleanStars(form.stars)
  const text = String(form.review || '').trim()
  const logRkey = log ? rkeyOf(log.uri) : tid()
  const logUri = atUri(did, POPFEED.log, logRkey)
  const prevReview = log ? reviewFor(log, state.reviews) : null

  let reviewUri = null
  if (stars != null) {
    const rkey = prevReview ? rkeyOf(prevReview.uri) : tid()
    reviewUri = atUri(did, POPFEED.review, rkey)
    const record = withWork(prevReview?.value, film, log?.value)
    record.$type = POPFEED.review
    record.rating = stars
    record.createdAt = record.createdAt || iso
    record.logUri = logUri
    record.isRevisit = form.revisit === true
    if (text) record.text = text
    else delete record.text
    record.containsSpoilers = !!text && form.spoilers === true
    ops.push(prevReview ? { op: 'put', collection: POPFEED.review, rkey, record, swap: prevReview.cid } : { op: 'create', collection: POPFEED.review, rkey, record })
  }

  const record = withWork(log?.value, film)
  record.$type = POPFEED.log
  record.experiencedOn = form.day
  record.isRevisit = form.revisit === true
  record.createdAt = record.createdAt || iso
  if (stars != null) record.rating = stars
  else delete record.rating
  if (reviewUri) record.reviewUri = reviewUri
  else delete record.reviewUri
  if (log) record.updatedAt = iso
  ops.push(log ? { op: 'put', collection: POPFEED.log, rkey: logRkey, record, swap: log.cid } : { op: 'create', collection: POPFEED.log, rkey: logRkey, record })

  // Stars cleared on an edit: the review goes (Popfeed keeps none without them).
  if (prevReview && stars == null) ops.push({ op: 'delete', collection: POPFEED.review, rkey: rkeyOf(prevReview.uri), swap: prevReview.cid })

  if (!log) {
    const watched = watchedItemFor(state.items, state.lists, film)
    const queued = watchlistItemFor(state.items, state.lists, film)
    if (!watched && queued && form.unwatchlist !== false) {
      const listUri = ensureList('watched')
      const moved = { ...queued.value, listUri, listType: FILM_LISTS.watched.listType, completedAt: iso, sourceLogUri: logUri }
      ops.push({ op: 'put', collection: POPFEED.listItem, rkey: rkeyOf(queued.uri), record: moved, swap: queued.cid })
    } else {
      if (!watched) {
        const listUri = ensureList('watched')
        ops.push({
          op: 'create',
          collection: POPFEED.listItem,
          rkey: tid(),
          record: { $type: POPFEED.listItem, ...workFields(film), listUri, listType: FILM_LISTS.watched.listType, addedAt: iso, completedAt: iso, sourceLogUri: logUri },
        })
      }
      if (queued && form.unwatchlist !== false) ops.push({ op: 'delete', collection: POPFEED.listItem, rkey: rkeyOf(queued.uri), swap: queued.cid })
    }
  }
  return ops
}

/**
 * Every write deleting a diary entry makes: its review, the log, and the
 * film's Watched Movies item when this log put it there and no other entry
 * of the film is left in the diary.
 */
export function planFilmDelete(state, log) {
  if (!log) return []
  const ops = []
  const review = reviewFor(log, state.reviews)
  if (review) ops.push({ op: 'delete', collection: POPFEED.review, rkey: rkeyOf(review.uri), swap: review.cid })
  ops.push({ op: 'delete', collection: POPFEED.log, rkey: rkeyOf(log.uri), swap: log.cid })
  const film = filmFromRecord(log.value)
  const others = (state.logs || []).some((l) => l.uri !== log.uri && isMovie(l) && sameWork(l.value, film))
  const watched = watchedItemFor(state.items, state.lists, film)
  if (watched && !others && watched.value?.sourceLogUri === log.uri) ops.push({ op: 'delete', collection: POPFEED.listItem, rkey: rkeyOf(watched.uri), swap: watched.cid })
  return ops
}

/** Taking a film off your watchlist: its item goes. */
export function planUnwatchlist(state, film) {
  const item = watchlistItemFor(state.items, state.lists, film)
  return item ? [{ op: 'delete', collection: POPFEED.listItem, rkey: rkeyOf(item.uri), swap: item.cid }] : []
}

/* ==========================================================================
   The page's head
   ========================================================================== */

// This year's and this month's counts, and whether anything has counted at all.
function libraryCounts(tracker, entries, now) {
  const lib = libraryById(yearlyLibraryOf(tracker))
  if (!lib) return null
  const year = String(now.getFullYear())
  const month = `${year}-${two(now.getMonth() + 1)}`
  let y = 0
  let m = 0
  let any = false
  for (const e of entries || []) {
    const d = String(e?.value?.date || '')
    const n = Number(e?.value?.value) || 0
    if (!d || n <= 0) continue
    any = true
    if (d.startsWith(year)) y += n
    if (d.startsWith(month)) m += n
  }
  return { lib, year: y, month: m, any, verb: LIBRARY_WORDS[lib.id].verb }
}

/**
 * The head with no goal: this year's count ("This year", "14", "books") and
 * this month's in the note, for Books and Films (null for Coffee, whose head
 * is the plain number tracker's, as a goal's is).
 * `underWay` (booksUnderWay, Books only) adds the books being read to the
 * note: "Nothing finished yet. 1 in progress, 35% read."
 */
export function libraryHero(tracker, entries = [], now = new Date(), { underWay = null } = {}) {
  const c = libraryCounts(tracker, entries, now)
  if (!c) return null
  const { lib, year: y, month: m, any, verb } = c
  const note = !any ? `Nothing ${verb} yet.` : m ? `${m} this month.` : `None ${verb} this month.`
  return {
    label: 'This year',
    value: String(y),
    unit: y === 1 ? lib.one : lib.many,
    progress: null,
    note: [note, lib.id === 'books' ? underWayWords(underWay) : ''].filter(Boolean).join(' '),
  }
}

/**
 * A library tracker's line in a list row, its head's figure in one line: "5
 * books this year", "None watched this year", "Nothing finished yet" ('' for
 * a tracker that isn't one).
 */
export function libraryRowWords(tracker, entries = [], now = new Date()) {
  const c = libraryCounts(tracker, entries, now)
  if (!c) return ''
  if (c.year) return `${c.year} ${c.year === 1 ? c.lib.one : c.lib.many} this year`
  return c.any ? `None ${c.verb} this year` : `Nothing ${c.verb} yet`
}

/**
 * A library tracker's board tile, as its head reads (D-31): this year's count
 * with this month's as the note. The week the board shows doesn't change it,
 * as a project's steps don't: a book takes longer than a week.
 */
export function libraryTile(tracker, entries = [], now = new Date()) {
  const c = libraryCounts(tracker, entries, now)
  if (!c) return null
  const h = libraryHero(tracker, entries, now)
  const name = tracker?.value?.name || 'Untitled'
  const note = h.note.replace(/\.$/, '')
  return { value: h.value, unit: `${h.unit} this year`, note, summary: `${name}, ${h.value} ${h.unit} this year. ${h.note}` }
}

/** The page's About row for a library tracker: "Bookhive", "Popfeed", "Arabica". */
export function libraryApp(tracker) {
  return libraryById(libraryOf(tracker))?.app || ''
}

/** A library's records (`{ [collection]: [{ uri, cid, value }] }`) with what a run wrote laid over them; a new record comes first. */
export function withWritten(records, written) {
  const next = { ...records }
  for (const { op, uri, cid } of written || []) {
    const held = next[op.collection]
    if (!held) continue
    if (op.op === 'delete') next[op.collection] = held.filter((r) => r.uri !== uri)
    else {
      const record = { uri, cid, value: op.record }
      next[op.collection] = held.some((r) => r.uri === uri) ? held.map((r) => (r.uri === uri ? record : r)) : [record, ...held]
    }
  }
  return next
}
