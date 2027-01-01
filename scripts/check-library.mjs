#!/usr/bin/env node
/**
 * check-library — Books and Films kept in Bookhive and Popfeed (D-31, P10):
 * which trackers are Books or Films, the shelf and the diary, stars, the
 * sheets' drafts and what stops a save, the records they write (every field
 * this app doesn't own kept), the plan of a film's writes in order, the
 * catalogue answers as the sheets read them, the bare dates Popfeed stores
 * read as the day they name, west of Greenwich too, and which read of a
 * library its page keeps and what it shows after a save
 * (state/libraryStore.js, bundled with esbuild); your place in a book by
 * percent or by page, the record each writes, and the books in progress on
 * the head of a tracker that counts finished ones (P10.4).
 *
 *   node scripts/check-library.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'America/Los_Angeles'

import path from 'node:path'
import { fileURLToPath } from 'node:url'
import * as L from '../src/utils/library.js'
import { deriveEntries, recordLocalDate } from '../src/utils/connection.js'
import { filmQuery, filmsFromSparql } from '../src/services/catalogService.js'
import { runOps, sizedCovers, uploadCover } from '../src/services/libraryService.js'
import { grantAllowsWrite } from '../oauth-client-backend.js'
import { rowReading, tileModel } from '../src/utils/boardTiles.js'
import { rowReading as homeRowReading, trackerSubtitle } from '../src/utils/homeModel.js'
import { oneTapFor } from '../src/utils/oneTap.js'
import { goalRowWords, heroModel, metricTiles } from '../src/utils/trackerPage.js'
import { buildFields } from '../src/utils/trackerDraft.js'
import { createBlocker, kindOf, madeWords, pickKind, previewModel } from '../src/utils/trackerForm.js'
import { loggableTrackers, pickerItselfWords, refusalFor } from '../src/utils/trackerPageLog.js'
import { MINI_REACT } from './mini-react.mjs'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
const EM_DASH = /—/
const NOW = new Date(2026, 11, 17, 18, 30) // Thursday 17 December 2026, 18:30 local (LA)
const TODAY = '2026-12-17'
const DID = 'did:plc:reader'
let n = 0
const tid = () => `3tid${String(++n).padStart(9, '0')}`

const BOOKS = { substrate: 'number', value: { name: 'Books', inputMethod: 'value', connection: { ...L.libraryConnection('books'), connectedAt: '2026-12-01T10:00:00Z' } } }
const FILMS = { substrate: 'number', value: { name: 'Films', inputMethod: 'value', connection: { ...L.libraryConnection('films'), connectedAt: '2026-12-01T10:00:00Z' } } }

await group('which trackers are Books or Films: by their connection', () => {
  ok(L.libraryOf(BOOKS) === 'books' && L.libraryOf(FILMS) === 'films', 'a tracker')
  ok(L.libraryOf({ substrate: 'number', connection: L.libraryConnection('films') }) === 'films', 'a New tracker draft')
  ok(L.libraryOf({ substrate: 'number', value: { connection: { collection: 'buzz.bookhive.book', metric: 'count' } } }) === null, 'Bookhive counted without the finished condition is a plain connection')
  ok(L.libraryOf({ substrate: 'number', value: { connection: { ...L.libraryConnection('books'), metric: 'sum' } } }) === null, 'a sum is not')
  ok(L.libraryOf({ substrate: 'number', value: { connection: { collection: 'social.popfeed.feed.log', filters: [{ path: 'creativeWorkType', op: 'eq', equals: 'tv_show' }] } } }) === null, 'a diary of shows is not Films')
  ok(L.libraryOf({ substrate: 'dataset', value: { connection: L.libraryConnection('books') } }) === null, 'only a number tracker')
  const extra = { substrate: 'number', value: { connection: { ...L.libraryConnection('books'), filters: [...L.libraryConnection('books').filters, { path: 'owned', op: 'eq', equals: 'true' }] } } }
  ok(L.libraryOf(extra) === 'books', 'another condition beside it still counts finished books')
  const c = L.libraryConnection('books')
  c.filters[0].equals = 'x'
  ok(L.LIBRARIES.books.connection.filters[0].equals === 'buzz.bookhive.defs#finished', 'a copy, never the frozen original')
})

await group('bare dates are the day they name, west of Greenwich too', () => {
  ok(recordLocalDate({ experiencedOn: '2026-08-15' }, 'experiencedOn') === '2026-08-15', 'experiencedOn 2026-08-15 stays the 15th in Los Angeles')
  ok(recordLocalDate({ experiencedOn: '2026-02-30' }, 'experiencedOn') === null, 'a day that does not exist is none')
  ok(recordLocalDate({ finishedAt: '2026-12-17T02:00:00.000Z' }, 'finishedAt') === '2026-12-16', 'an instant is still its local day')
  const logs = [
    { creativeWorkType: 'movie', experiencedOn: '2026-12-01', createdAt: '2026-12-02T01:00:00Z' },
    { creativeWorkType: 'movie', experiencedOn: '2026-12-01', createdAt: '2026-12-02T01:00:00Z' },
    { creativeWorkType: 'tv_show', experiencedOn: '2026-12-01', createdAt: '2026-12-02T01:00:00Z' },
    { creativeWorkType: 'movie', experiencedOn: '2026-12-03', createdAt: '2026-12-04T01:00:00Z' },
  ]
  const entries = deriveEntries(logs, L.libraryConnection('films'), 0)
  const byDate = Object.fromEntries(entries.map((e) => [e.value.date, e.value.value]))
  ok(same(byDate, { '2026-12-01': 2, '2026-12-03': 1 }), `films counted on the day watched, shows left out (${JSON.stringify(byDate)})`)
  const books = [
    { status: 'buzz.bookhive.defs#finished', finishedAt: '2026-12-10T20:00:00Z' },
    { status: 'buzz.bookhive.defs#reading', startedAt: '2026-12-10T20:00:00Z' },
    { status: 'buzz.bookhive.defs#finished', finishedAt: '2026-12-11T04:00:00Z' },
  ]
  const be = Object.fromEntries(deriveEntries(books, L.libraryConnection('books'), 0).map((e) => [e.value.date, e.value.value]))
  ok(same(be, { '2026-12-10': 2 }), `finished books counted on the local day finished (${JSON.stringify(be)})`)
})

await group('stars: 1 to 10, in halves', () => {
  ok(L.cleanStars(9) === 9 && L.cleanStars(0) === null && L.cleanStars(11) === null && L.cleanStars('7') === 7 && L.cleanStars(null) === null, 'stored whole, 1 to 10')
  ok(L.starWords(9) === '4½ stars' && L.starWords(2) === '1 star' && L.starWords(1) === '½ star' && L.starWords(10) === '5 stars' && L.starWords(null) === '' && L.starWords(12) === '' && L.starWords('x') === '', 'in words')
})

await group('the catalogue as the sheets read it', () => {
  const hit = { id: 'bk_1', title: 'Piranesi', authors: 'Susanna Clarke', numPages: 245, publicationYear: 2020, cover: 'https://i.example/c.jpg', thumbnail: 'http://insecure/t.jpg', identifiers: { hiveId: 'bk_1', isbn13: '9781526622426', goodreadsId: '50202953', junk: 1 } }
  const b = L.catalogBook(hit)
  ok(b.hiveId === 'bk_1' && b.pages === 245 && b.year === 2020 && b.cover && b.thumbnail === null, 'a hit: its hiveId, pages, year, an https cover only')
  ok(same(b.identifiers, { hiveId: 'bk_1', goodreadsId: '50202953', isbn13: '9781526622426' }), 'only the identifiers Bookhive knows')
  ok(L.catalogBook({ title: 'No id', authors: 'X' }) === null && L.catalogBook({ id: 'bk_2', title: 'No author' }) === null, 'no hiveId or no author: not offered')
  ok(L.catalogBookLine(b) === 'Susanna Clarke · 2020 · 245 pages', 'its line')
  ok(L.namesText(L.authorsList('A\tB\tC')) === 'A, B and C', 'tab separated authors in words')

  const q = filmQuery('say "hi"\n\\', 12)
  ok(q.includes('mwapi:search "say \\"hi\\" \\\\"') && q.includes('LIMIT 12') && q.includes('wdt:P4947'), 'the search is one escaped literal, films with a TMDB id')
  const sparql = {
    results: {
      bindings: [
        { item: { value: 'Q1' }, title: { value: 'Arrival' }, tmdb: { value: '329865' }, imdb: { value: 'tt2543164' }, released: { value: '2016-09-01T00:00:00Z' }, directors: { value: 'Denis Villeneuve' } },
        { item: { value: 'Q2' }, title: { value: 'Arrival' }, tmdb: { value: '329865' } },
        { item: { value: 'Q3' }, title: { value: 'Bad' }, tmdb: { value: 'abc' } },
        { item: { value: 'Q4' }, title: { value: 'The Arrival' }, tmdb: { value: '12' }, imdb: { value: 'nope' }, directors: { value: 'A|B' } },
      ],
    },
  }
  const films = filmsFromSparql(sparql)
  ok(films.length === 2 && films[0].tmdbId === '329865' && films[0].year === 2016 && films[0].releaseDate === '2016-09-01T00:00:00.000Z', 'Wikidata rows: one per TMDB id, a bad id dropped')
  ok(films[1].imdbId === null && same(films[1].directors, ['A', 'B']), 'a bad IMDb id is none; directors split')
  ok(L.catalogFilmLine(films[0]) === '2016 · Denis Villeneuve', 'its line')
})

const book = (rkey, value, cid = `cid-${rkey}`) => ({ uri: `at://${DID}/buzz.bookhive.book/${rkey}`, cid, value: { $type: 'buzz.bookhive.book', title: rkey, authors: 'A', hiveId: `bk_${rkey}`, createdAt: '2026-01-01T00:00:00Z', ...value } })

await group('the shelf', () => {
  const shelf = L.bookShelf(
    [
      book('r1', { status: 'buzz.bookhive.defs#reading', startedAt: '2026-12-01T12:00:00Z', bookProgress: { currentPage: 120, totalPages: 245, updatedAt: '2026-12-16T12:00:00Z' } }),
      book('r2', { status: 'buzz.bookhive.defs#reading', startedAt: '2026-12-10T12:00:00Z' }),
      book('w1', { status: 'buzz.bookhive.defs#wantToRead', createdAt: '2026-11-01T00:00:00Z' }),
      book('w2', { status: 'buzz.bookhive.defs#wantToRead', createdAt: '2026-12-01T00:00:00Z' }),
      book('f1', { status: 'buzz.bookhive.defs#finished', finishedAt: '2026-12-03T20:00:00Z', stars: 9 }),
      book('f2', { status: 'buzz.bookhive.defs#finished', finishedAt: '2025-06-01T20:00:00Z' }),
      book('a1', { status: 'buzz.bookhive.defs#abandoned' }),
      book('o1', { status: 'buzz.bookhive.defs#owned' }),
      book('o2', {}),
    ],
    NOW,
  )
  ok(same(shelf.reading.map((r) => r.rkey), ['r1', 'r2']), 'reading: newest progress first')
  ok(shelf.reading[0].line === 'Page 120 of 245' && same(shelf.reading[0].progress, { value: 120, max: 245 }), 'page of pages, and the bar')
  ok(shelf.reading[1].line === 'Started 10 Dec' && shelf.reading[1].progress === null, 'no pages yet: when it started')
  ok(same(shelf.wantToRead.map((r) => r.rkey), ['w2', 'w1']), 'want to read: newest added first')
  ok(same(shelf.finished.map((r) => r.rkey), ['f1', 'f2']) && shelf.finishedThisYear === 1, 'finished: newest first; one this year')
  ok(shelf.finished[0].line === 'Finished 3 Dec · 4½ stars' && shelf.finished[1].line === 'Finished 1 Jun 2025', 'a finish in words, the year when not this one')
  ok(shelf.abandoned[0].line === 'Didn’t finish' && same(shelf.other.map((r) => r.rkey).sort(), ['o1', 'o2']), 'didn’t finish; a shelf this app doesn’t know waits aside')
  ok(shelf.total === 9, 'every record counted')
})

await group('the book sheet: its draft and what stops a save', () => {
  const f = L.bookForm(null, { pages: 245 })
  ok(f.status === 'wantToRead' && f.pages === '245' && f.page === '' && f.stars === null, 'a new book: want to read, the catalogue’s pages')
  const reading = L.setBookStatus(f, 'reading', TODAY)
  ok(reading.started === TODAY && reading.finished === '', 'Reading starts today')
  const done = L.setBookStatus(reading, 'finished', TODAY)
  ok(done.finished === TODAY && done.started === TODAY, 'Finished finishes today, keeping the start')
  ok(L.setBookStatus({ ...reading, started: '2026-11-01' }, 'reading', TODAY).started === '2026-11-01', 'a start chosen stays')
  const byPage = L.setBookMeasure(reading, 'page')
  ok(L.bookProblem({ ...byPage, page: '300', pages: '245' }, { today: TODAY }) === 'The page is past the last one, 245.', 'past the last page')
  ok(L.bookProblem({ ...byPage, page: '1.5' }, { today: TODAY }).startsWith('The page is a whole number'), 'a whole page')
  // A draft from before P10.4 carries no measure: it is read by page, as it was.
  ok(L.bookProblem({ status: 'reading', started: TODAY, page: '300', pages: '245', review: '' }, { today: TODAY }) === 'The page is past the last one, 245.', 'a draft with no measure is by page')
  ok(L.bookProblem({ ...done, started: '2026-12-10', finished: '2026-12-01' }, { today: TODAY }) === 'It finishes before it starts.', 'finishes before it starts')
  ok(L.bookProblem({ ...done, finished: '2026-12-20' }, { today: TODAY }) === 'The day you finished is still to come.', 'not in the future')
  ok(L.bookProblem({ ...f, status: '' }, { today: TODAY }) === 'Choose a shelf for it.', 'a shelf to choose')
  ok(L.bookProblem(done, { today: TODAY }) === '', 'a good one saves')
  ok(same([L.pageTyped('p. 120', 'en-US'), L.pageTyped('1.200', 'de-DE'), L.pageTyped('١٢٠', 'ar-EG'), L.pageTyped('१२०', 'hi-IN-u-nu-deva')], ['120', '1200', '120', '120']), 'a page is its digits, the viewer’s own ones too')
  const prev = book('x', { status: 'buzz.bookhive.defs#reading', startedAt: '2026-11-02T18:00:00Z', bookProgress: { currentPage: 50, totalPages: 300, currentChapter: 4, updatedAt: '2026-12-01T00:00:00Z' }, stars: 6, review: 'Good', owned: true })
  const back = L.bookForm(prev)
  ok(back.status === 'reading' && back.started === '2026-11-02' && back.page === '50' && back.pages === '300' && back.stars === 6 && back.review === 'Good' && back.owned, 'a record back into the sheet')
})

await group('a book’s record: only what the sheet owns changes', () => {
  const cat = L.catalogBook({ id: 'bk_9', title: 'Piranesi', authors: 'Susanna Clarke', numPages: 245, identifiers: { isbn13: '9781526622426' } })
  const fresh = L.bookRecord(null, L.setBookStatus(L.bookForm(null, { pages: 245 }), 'reading', TODAY), { book: cat, now: NOW, cover: { $type: 'blob', ref: { $link: 'bafy' } } })
  ok(fresh.$type === 'buzz.bookhive.book' && fresh.hiveId === 'bk_9' && fresh.title === 'Piranesi' && fresh.authors === 'Susanna Clarke' && fresh.createdAt === NOW.toISOString(), 'a new book: the catalogue’s, made now')
  ok(fresh.status === 'buzz.bookhive.defs#reading' && fresh.startedAt === NOW.toISOString() && fresh.cover?.ref?.$link === 'bafy', 'reading, started now, its cover')
  ok(same(fresh.identifiers, { hiveId: 'bk_9', isbn13: '9781526622426' }) && !('finishedAt' in fresh) && !('stars' in fresh) && !('review' in fresh) && !('owned' in fresh), 'its identifiers; nothing it wasn’t given')
  ok(fresh.bookProgress?.totalPages === 245 && fresh.bookProgress.currentPage === undefined && fresh.bookProgress.updatedAt, 'the pages from the catalogue')

  const prev = { $type: 'buzz.bookhive.book', title: 'T', authors: 'A', hiveId: 'bk_1', createdAt: '2026-01-01T00:00:00Z', status: 'buzz.bookhive.defs#reading', startedAt: '2026-11-02T18:00:00Z', bookProgress: { currentPage: 50, totalPages: 300, currentChapter: 4, updatedAt: '2026-12-01T00:00:00Z' }, cover: { ref: 'keep' }, hiveBookUri: 'at://x', tags: ['mine'] }
  const form = L.bookForm({ value: prev })
  const same1 = L.bookRecord(prev, form, { now: NOW })
  ok(same1.startedAt === prev.startedAt && same(same1.bookProgress, prev.bookProgress), 'nothing changed: the start and the progress stay exactly as stored')
  ok(same1.cover.ref === 'keep' && same1.hiveBookUri === 'at://x' && same(same1.tags, ['mine']), 'fields this app doesn’t own are kept')
  const moved = L.bookRecord(prev, { ...form, page: '80' }, { now: NOW })
  ok(moved.bookProgress.currentPage === 80 && moved.bookProgress.currentChapter === 4 && moved.bookProgress.percent === 27 && moved.bookProgress.updatedAt === NOW.toISOString(), 'a page read: progress, percent, the chapter kept')
  const fin = L.bookRecord(prev, { ...L.setBookStatus(form, 'finished', TODAY), stars: 9, review: '  Loved it  ', owned: true }, { now: NOW })
  ok(fin.status === 'buzz.bookhive.defs#finished' && fin.finishedAt === NOW.toISOString() && fin.stars === 9 && fin.review === 'Loved it' && fin.owned === true, 'finished today with stars, a review and a copy')
  ok(fin.startedAt === prev.startedAt, 'the start stays')
  const past = L.bookRecord(prev, { ...L.setBookStatus(form, 'finished', TODAY), finished: '2026-12-03' }, { now: NOW })
  ok(L.storedDay(past.finishedAt) === '2026-12-03', 'a past finish reads back as that day')
  const cleared = L.bookRecord({ ...prev, stars: 6, review: 'x', owned: true }, { ...form, stars: null, review: '', owned: false }, { now: NOW })
  ok(!('stars' in cleared) && !('review' in cleared) && cleared.owned === false, 'stars and a review cleared go; a copy no longer owned says so')
  const again = L.bookRecord({ ...prev, status: 'buzz.bookhive.defs#finished', finishedAt: '2026-03-01T12:00:00Z' }, { ...form, status: 'reading' }, { now: NOW })
  ok(again.finishedAt === '2026-03-01T12:00:00Z' && again.status === 'buzz.bookhive.defs#reading', 'read again: the old finish stays as it was')
  ok(L.findBook([book('a', {}), book('b', {})], 'bk_b')?.uri.endsWith('/b') && L.findBook([], 'bk_b') === null, 'a catalogue book already on your shelf is found by its hiveId')
})

const ARRIVAL = L.catalogFilm({ tmdbId: '329865', imdbId: 'tt2543164', title: 'Arrival', year: 2016, releaseDate: '2016-09-01', directors: ['Denis Villeneuve'] })
const rec = (collection, rkey, value) => ({ uri: `at://${DID}/${collection}/${rkey}`, cid: `cid-${rkey}`, value: { $type: collection, ...value } })
const WATCHLIST = rec(L.POPFEED.list, 'wl', { name: 'Movie Watchlist', listType: 'movie_watchlist', createdAt: '2026-01-01T00:00:00Z' })
const WATCHED = rec(L.POPFEED.list, 'wd', { name: 'Watched Movies', listType: 'watched_movies', createdAt: '2026-01-01T00:00:00Z' })

await group('your place in a book: by percent or by page (P10.4)', () => {
  const READING = 'buzz.bookhive.defs#reading'
  // ---- the draft
  const fresh = L.bookForm(null, { pages: 245 })
  ok(fresh.measure === 'percent' && fresh.percent === '' && fresh.page === '', 'a new book keeps its place by percent, none yet')
  ok(same(L.BOOK_MEASURES.map((m) => m.id), ['percent', 'page']), 'percent is offered first')
  const paged = book('p', { status: READING, bookProgress: { currentPage: 50, totalPages: 300, percent: 17, currentChapter: 4, updatedAt: '2026-12-01T00:00:00Z' } })
  const fp = L.bookForm(paged)
  ok(fp.measure === 'page' && fp.page === '50' && fp.percent === '17', 'a book with a page stays by page')
  const pct = book('q', { status: READING, bookProgress: { percent: 40, updatedAt: '2026-12-01T00:00:00Z' } })
  ok(L.bookForm(pct).measure === 'percent' && L.bookForm(pct).percent === '40', 'a book with a percent alone is by percent')
  const bare = book('b', { status: READING, bookProgress: { totalPages: 172, updatedAt: '2027-01-01T19:38:02.800Z' } })
  ok(L.bookForm(bare).measure === 'percent' && L.bookForm(bare).percent === '' && L.bookForm(bare).pages === '172', 'a book with only its pages is by percent, none yet')
  ok(L.bookForm(book('o', { status: READING, bookProgress: { percent: 140, updatedAt: 'x' } })).percent === '', 'a percent Bookhive would refuse is not shown')

  // ---- choosing
  ok(L.setBookMeasure(fp, 'percent').percent === '17', 'to percent: the one it holds')
  ok(L.setBookMeasure({ ...fp, percent: '', page: '120', pages: '240' }, 'percent').percent === '50', 'to percent with none: the page says it')
  ok(L.setBookMeasure({ ...fresh, percent: '35' }, 'page').page === '' && L.setBookMeasure({ ...fresh, percent: '35' }, 'page').percent === '35', 'to page: no page made up, the percent kept for going back')
  ok(L.setBookMeasure(fresh, 'chapter') === fresh, 'only the two')

  // ---- what stops a save
  const reading = L.setBookStatus(fresh, 'reading', TODAY)
  ok(L.bookProblem(reading, { today: TODAY }) === '' && L.bookProblem({ ...reading, percent: '0' }, { today: TODAY }) === '' && L.bookProblem({ ...reading, percent: '100' }, { today: TODAY }) === '', 'none, 0 and 100 save')
  ok(L.bookProblem({ ...reading, percent: '101' }, { today: TODAY }) === 'The percent is a whole number from 0 to 100.' && L.bookProblem({ ...reading, percent: '3.5' }, { today: TODAY }) === 'The percent is a whole number from 0 to 100.', 'past 100, or not whole')
  ok(L.bookProblem({ ...reading, percent: '35', page: '999', pages: '10' }, { today: TODAY }) === '', 'by percent, a page left behind stops nothing')

  // ---- the record
  const form = L.bookForm(bare)
  const untouched = L.bookRecord(bare.value, form, { now: NOW })
  ok(same(untouched.bookProgress, bare.value.bookProgress), 'nothing entered: the progress stays exactly as stored')
  const first = L.bookRecord(bare.value, { ...form, percent: '35' }, { now: NOW })
  ok(same(first.bookProgress, { totalPages: 172, updatedAt: NOW.toISOString(), percent: 35 }) && !('currentPage' in first.bookProgress), 'a percent: Bookhive’s own field, the pages kept, no page made up')
  const again = L.bookRecord(first, L.bookForm({ value: first }), { now: new Date(NOW.getTime() + 60000) })
  ok(same(again.bookProgress, first.bookProgress), 'the same percent saved again writes nothing')
  const more = L.bookRecord(first, { ...L.bookForm({ value: first }), percent: '60' }, { now: new Date(NOW.getTime() + 60000) })
  ok(more.bookProgress.percent === 60 && more.bookProgress.updatedAt !== first.bookProgress.updatedAt, 'a higher one: the percent and when')
  const none = L.bookRecord(first, { ...L.bookForm({ value: first }), percent: '' }, { now: NOW })
  ok(!('percent' in none.bookProgress) && none.bookProgress.totalPages === 172, 'cleared: the percent goes, the pages stay')
  const zero = L.bookRecord(bare.value, { ...form, percent: '0' }, { now: NOW })
  ok(zero.bookProgress.percent === 0, 'a 0 is a percent')
  const kept = L.bookRecord(paged.value, fp, { now: NOW })
  ok(same(kept.bookProgress, paged.value.bookProgress), 'a book by page, untouched, stays exactly as stored')
  const moved = L.bookRecord(paged.value, { ...L.setBookMeasure(fp, 'percent'), percent: '25' }, { now: NOW })
  ok(moved.bookProgress.percent === 25 && !('currentPage' in moved.bookProgress) && moved.bookProgress.totalPages === 300 && moved.bookProgress.currentChapter === 4, 'from page to percent: the page goes, the pages and the chapter stay')
  const cat = L.catalogBook({ id: 'bk_9', title: 'Piranesi', authors: 'Susanna Clarke', numPages: 245 })
  const made = L.bookRecord(null, { ...reading, percent: '10' }, { book: cat, now: NOW })
  ok(same(made.bookProgress, { percent: 10, totalPages: 245, updatedAt: NOW.toISOString() }), 'a new book by percent keeps the catalogue’s pages')
  const done = L.bookRecord(first, L.setBookStatus(L.bookForm({ value: first }), 'finished', TODAY), { now: NOW })
  ok(same(done.bookProgress, first.bookProgress), 'finishing leaves the progress as it was')

  // ---- the shelf's row
  ok(L.readingLine(first) === '35% read' && same(L.readingProgress(first), { value: 35, max: 100 }), 'the row: "35% read" and its bar')
  ok(L.readingLine(paged.value) === 'Page 50 of 300', 'a book by page reads its page')

  // ---- the books in progress
  ok(L.readingShare(first) === 0.35 && L.readingShare(paged.value) === 50 / 300 && L.readingShare(bare.value) === null, 'a share of a book, or none said')
  ok(L.booksUnderWay([]) === null && L.booksUnderWay([book('f', { status: 'buzz.bookhive.defs#finished', bookProgress: { percent: 90, updatedAt: 'x' } })]) === null, 'nothing being read: none')
  ok(same(L.booksUnderWay([{ value: first }]), { count: 1, share: 0.35, percent: 35 }), 'one book 35% read')
  ok(same(L.booksUnderWay([bare]), { count: 1, share: 0, percent: null }), 'one book with no place adds nothing')
  ok(same(L.booksUnderWay([{ value: first }, paged, bare, book('w', { status: 'buzz.bookhive.defs#wantToRead' })]), { count: 3, share: 0.517, percent: null }), 'three being read add up; one to read is not one')
  ok(L.underWayWords(null) === '' && L.underWayWords({ count: 1, share: 0.35, percent: 35 }) === '1 in progress, 35% read.' && L.underWayWords({ count: 1, share: 0, percent: null }) === '1 in progress.' && L.underWayWords({ count: 3, share: 0.517, percent: null }) === '3 in progress.', 'the words')

  // ---- the head
  const goal = { type: 'reach', aggregation: 'sum', targetValue: 24, countFrom: 'start', startDate: '2026-01-01', deadline: '2026-12-31' }
  const t = { ...BOOKS, uri: 'at://did:plc:reader/app.ethogram.number/books', value: { ...BOOKS.value, unit: 'books', goal } }
  const under = { count: 1, share: 0.35, percent: 35 }
  const plain = heroModel(t, [], { now: NOW })
  const h = heroModel(t, [], { now: NOW, ctx: { underWay: under } })
  ok(h.value === '0' && h.value === plain.value && h.unit === plain.unit, `the figure stays the books finished (${h.value} ${h.unit})`)
  ok(h.progress?.partial === 0.35 && h.progress.value === 0 && h.progress.max === 24 && !('partial' in (plain.progress || {})), 'the bar carries what is read, only when there is some')
  ok(h.note === `${plain.note} 1 in progress, 35% read.`, `the note says it after the pace (${h.note})`)
  const most = [{ value: { date: '2026-06-01', value: 23 } }]
  ok(heroModel(t, most, { now: NOW, ctx: { underWay: { count: 2, share: 1.5, percent: null } } }).progress.partial === 1, 'never past the goal')
  const all = [{ value: { date: '2026-06-01', value: 24 } }]
  const met = heroModel(t, all, { now: NOW, ctx: { underWay: under } })
  ok(!('partial' in met.progress) && met.note.endsWith('1 in progress, 35% read.'), 'a goal reached has no room for it, and still says it')
  ok(!('partial' in heroModel(t, [], { now: NOW, ctx: { underWay: { count: 1, share: 0, percent: null } } }).progress), 'a book with no place draws nothing')
  const films = { ...FILMS, uri: 'at://did:plc:reader/app.ethogram.number/films', value: { ...FILMS.value, unit: 'films', goal } }
  const fh = heroModel(films, [], { now: NOW, ctx: { underWay: under } })
  ok(!('partial' in (fh.progress || {})) && !/in progress/.test(fh.note), 'Films has none')
  const open = heroModel(BOOKS, [], { now: NOW, ctx: { underWay: under } })
  ok(open.note === 'Nothing finished yet. 1 in progress, 35% read.' && heroModel(BOOKS, [], { now: NOW }).note === 'Nothing finished yet.', 'with no goal the note says it too')
  ok(L.libraryHero(FILMS, [], NOW, { underWay: under }).note === 'Nothing watched yet.' && L.libraryTile(BOOKS, [], NOW).note === 'Nothing finished yet', 'never Films, and the tile reads as it did')
})

await group('the diary and the watchlist', () => {
  const logs = [
    rec(L.POPFEED.log, 'l1', { creativeWorkType: 'movie', identifiers: { tmdbId: '1' }, title: 'One', experiencedOn: '2026-12-15', rating: 8, reviewUri: `at://${DID}/${L.POPFEED.review}/v1`, releaseDate: '2001-01-01T00:00:00.000Z', mainCredit: 'D' }),
    rec(L.POPFEED.log, 'l2', { creativeWorkType: 'movie', identifiers: { tmdbId: '2' }, title: 'Two', experiencedOn: '2026-11-30', isRevisit: true }),
    rec(L.POPFEED.log, 'l3', { creativeWorkType: 'tv_show', identifiers: { tmdbId: '3' }, title: 'Show', experiencedOn: '2026-12-16' }),
    rec(L.POPFEED.log, 'l4', { creativeWorkType: 'movie', identifiers: { tmdbId: '4' }, title: 'Old', experiencedOn: '2025-12-31' }),
  ]
  const reviews = [rec(L.POPFEED.review, 'v1', { rating: 8, text: 'Yes', identifiers: { tmdbId: '1' } })]
  const d = L.filmDiary(logs, reviews, NOW)
  ok(d.total === 3 && same(d.months.map((m) => m.label), ['December', 'November', 'December 2025']), 'films only, by month, newest first')
  const one = d.months[0].rows[0]
  ok(one.title === 'One' && one.dayWords === '15 Dec' && one.stars === 8 && one.reviewed && one.line === '2001 · D', 'a row: the day, stars, a written review, year and director')
  ok(d.months[1].rows[0].revisit === true, 'seen before')
  const items = [
    rec(L.POPFEED.listItem, 'i1', { creativeWorkType: 'movie', identifiers: { tmdbId: '7' }, title: 'Seven', listUri: WATCHLIST.uri, addedAt: '2026-12-01T00:00:00Z' }),
    rec(L.POPFEED.listItem, 'i2', { creativeWorkType: 'movie', identifiers: { tmdbId: '8' }, title: 'Eight', listUri: WATCHLIST.uri, addedAt: '2026-12-05T00:00:00Z' }),
    rec(L.POPFEED.listItem, 'i3', { creativeWorkType: 'movie', identifiers: { tmdbId: '9' }, title: 'Nine', listUri: WATCHED.uri, addedAt: '2026-12-05T00:00:00Z' }),
    rec(L.POPFEED.listItem, 'i4', { creativeWorkType: 'book', identifiers: { isbn13: '1' }, title: 'Book', listUri: WATCHLIST.uri, addedAt: '2026-12-06T00:00:00Z' }),
  ]
  const w = L.filmWatchlist(items, [WATCHLIST, WATCHED])
  ok(same(w.map((x) => x.title), ['Eight', 'Seven']), 'the watchlist: films in Movie Watchlist, newest first')
  ok(L.watchlistItemFor(items, [WATCHLIST], { tmdbId: '7' })?.uri.endsWith('/i1') && L.watchedItemFor(items, [WATCHED], { tmdbId: '9' })?.uri.endsWith('/i3'), 'an item found by its film')
  const older = rec(L.POPFEED.list, 'wl0', { listType: 'movie_watchlist', createdAt: '2025-01-01T00:00:00Z' })
  ok(L.systemList([WATCHLIST, older], 'movie_watchlist').uri === older.uri, 'two lists of a type: the oldest')
})

await group('the film sheet: its draft and what stops a save', () => {
  const f = L.filmForm({ today: TODAY })
  ok(f.status === 'watched' && f.day === TODAY && f.stars === null && f.unwatchlist === true, 'a new film: watched today')
  ok(L.filmForm({ today: TODAY, onWatchlist: true }).status === 'watchlist', 'one on your watchlist starts there')
  ok(L.filmProblem({ ...f, review: 'Great' }, { today: TODAY }).startsWith('Give it stars'), 'a review needs stars, said why')
  ok(L.filmProblem({ ...f, day: '2026-12-18' }, { today: TODAY }) === 'That day is still to come.', 'not tomorrow')
  ok(L.filmProblem({ ...f, stars: 7, review: 'Great' }, { today: TODAY }) === '', 'a good one saves')
  ok(L.filmProblem({ ...f, status: 'watchlist', day: '' }, { today: TODAY }) === '', 'want to watch needs no day')
})

await group('a film’s writes, in order', () => {
  n = 0
  // Watched, with stars and a review; the film on the watchlist: the review,
  // the log, then the watchlist's item moved to Watched Movies.
  const queued = rec(L.POPFEED.listItem, 'q1', { creativeWorkType: 'movie', identifiers: { tmdbId: '329865' }, title: 'Arrival', listUri: WATCHLIST.uri, listType: 'movie_watchlist', addedAt: '2026-11-01T00:00:00Z', posterUrl: 'https://keep' })
  const state = { did: DID, logs: [], reviews: [], items: [queued], lists: [WATCHLIST] }
  const form = { ...L.filmForm({ today: TODAY }), stars: 9, review: 'Big', spoilers: true }
  const ops = L.planFilmSave(state, form, ARRIVAL, { now: NOW, tid })
  ok(same(ops.map((o) => `${o.op} ${o.collection.split('.').pop()}`), ['create review', 'create log', 'create list', 'put listItem']), `review, log, the Watched list, the item moved (${ops.map((o) => o.op + ' ' + o.collection.split('.').pop()).join(', ')})`)
  const [review, log, list, item] = ops
  ok(review.record.logUri === `at://${DID}/${L.POPFEED.log}/${log.rkey}` && log.record.reviewUri === `at://${DID}/${L.POPFEED.review}/${review.rkey}`, 'each names the other')
  ok(log.record.creativeWorkType === 'movie' && log.record.experiencedOn === TODAY && log.record.rating === 9 && same(log.record.identifiers, { tmdbId: '329865', imdbId: 'tt2543164' }) && log.record.mainCreditRole === 'director', 'the log: a movie, the day, the stars, its ids, its director')
  ok(review.record.rating === 9 && review.record.text === 'Big' && review.record.containsSpoilers === true, 'the review: stars, text, spoilers')
  ok(list.record.listType === 'watched_movies' && list.record.name === 'Watched Movies' && list.record.ordered === false, 'the Watched Movies list, as Popfeed names it')
  ok(item.swap === 'cid-q1' && item.record.listUri === `at://${DID}/${L.POPFEED.list}/${list.rkey}` && item.record.listType === 'watched_movies' && item.record.sourceLogUri.endsWith(log.rkey) && item.record.posterUrl === 'https://keep' && item.record.addedAt === '2026-11-01T00:00:00Z', 'the item moved, everything else kept, naming the log')

  // Kept on the watchlist: a new Watched item, the watchlist's left.
  const keep = L.planFilmSave({ ...state, lists: [WATCHLIST, WATCHED] }, { ...L.filmForm({ today: TODAY }), unwatchlist: false }, ARRIVAL, { now: NOW, tid })
  ok(same(keep.map((o) => `${o.op} ${o.collection.split('.').pop()}`), ['create log', 'create listItem']), 'no stars: no review; kept on the watchlist: a new Watched item')
  ok(!('rating' in keep[0].record) && !('reviewUri' in keep[0].record), 'no stars on the log')

  // Seen before and already in Watched Movies: the log alone.
  const seen = rec(L.POPFEED.listItem, 's1', { creativeWorkType: 'movie', identifiers: { tmdbId: '329865' }, listUri: WATCHED.uri, addedAt: '2025-01-01T00:00:00Z' })
  const again = L.planFilmSave({ did: DID, logs: [], reviews: [], items: [seen], lists: [WATCHED] }, { ...L.filmForm({ today: TODAY }), revisit: true }, ARRIVAL, { now: NOW, tid })
  ok(same(again.map((o) => o.collection.split('.').pop()), ['log']) && again[0].record.isRevisit === true, 'a film seen again: one log, its first Watched item left alone')

  // Want to watch: the list made first, then the item; twice is once.
  const want = L.planFilmSave({ did: DID, logs: [], reviews: [], items: [], lists: [] }, { ...L.filmForm({ today: TODAY }), status: 'watchlist' }, ARRIVAL, { now: NOW, tid })
  ok(same(want.map((o) => `${o.op} ${o.collection.split('.').pop()}`), ['create list', 'create listItem']) && want[0].record.listType === 'movie_watchlist' && want[1].record.listType === 'movie_watchlist', 'want to watch: Movie Watchlist made, the film in it')
  ok(L.planFilmSave({ ...state }, { ...form, status: 'watchlist' }, ARRIVAL, { now: NOW, tid }).length === 0, 'already on it: nothing')

  // An edit: the log and its review rewritten, unknown fields kept; stars cleared take the review.
  const oldReview = rec(L.POPFEED.review, 'rv', { creativeWorkType: 'movie', identifiers: { tmdbId: '329865' }, rating: 6, text: 'Ok', createdAt: '2026-12-01T00:00:00Z', facets: [], tags: ['x'] })
  const oldLog = rec(L.POPFEED.log, 'lg', { creativeWorkType: 'movie', identifiers: { tmdbId: '329865' }, title: 'Arrival', experiencedOn: '2026-12-01', rating: 6, reviewUri: oldReview.uri, createdAt: '2026-12-01T00:00:00Z', poster: { ref: 'p' }, genres: ['Sci-Fi'] })
  const st = { did: DID, logs: [oldLog], reviews: [oldReview], items: [], lists: [] }
  const edit = L.planFilmSave(st, { ...L.filmForm({ log: oldLog, review: oldReview, today: TODAY }), stars: 8, day: '2026-12-02' }, L.filmFromRecord(oldLog.value), { log: oldLog, now: NOW, tid })
  ok(same(edit.map((o) => `${o.op} ${o.collection.split('.').pop()}`), ['put review', 'put log']) && edit.every((o) => o.swap), 'an edit: the review and the log put over the versions read')
  ok(edit[1].record.experiencedOn === '2026-12-02' && edit[1].record.rating === 8 && edit[1].record.poster.ref === 'p' && same(edit[1].record.genres, ['Sci-Fi']) && edit[1].record.updatedAt === NOW.toISOString(), 'the log: the new day and stars, its poster and genres kept')
  ok(edit[0].record.text === 'Ok' && same(edit[0].record.tags, ['x']) && edit[0].record.createdAt === '2026-12-01T00:00:00Z', 'the review: text and tags kept, made when it was')
  const unstar = L.planFilmSave(st, { ...L.filmForm({ log: oldLog, review: oldReview, today: TODAY }), stars: null, review: '' }, L.filmFromRecord(oldLog.value), { log: oldLog, now: NOW, tid })
  ok(same(unstar.map((o) => `${o.op} ${o.collection.split('.').pop()}`), ['put log', 'delete review']) && !('reviewUri' in unstar[0].record), 'stars cleared: the log first, then the review goes')
  const addStars = L.planFilmSave({ ...st, logs: [{ ...oldLog, value: { ...oldLog.value, rating: undefined, reviewUri: undefined } }], reviews: [] }, { ...L.filmForm({ log: oldLog, today: TODAY }), stars: 7 }, L.filmFromRecord(oldLog.value), { log: { ...oldLog, value: { ...oldLog.value, reviewUri: undefined } }, now: NOW, tid })
  ok(addStars[0].op === 'create' && addStars[0].record.title === 'Arrival' && same(addStars[0].record.genres, ['Sci-Fi']), 'stars added later: a review with the log’s own work fields')

  // Deleting: the review, the log, and the Watched item this log put there.
  const watchedByIt = rec(L.POPFEED.listItem, 'wi', { creativeWorkType: 'movie', identifiers: { tmdbId: '329865' }, listUri: WATCHED.uri, sourceLogUri: oldLog.uri })
  const del = L.planFilmDelete({ ...st, items: [watchedByIt], lists: [WATCHED] }, oldLog)
  ok(same(del.map((o) => `${o.op} ${o.collection.split('.').pop()}`), ['delete review', 'delete log', 'delete listItem']), 'delete: review, log, its Watched item')
  const otherLog = rec(L.POPFEED.log, 'lg2', { creativeWorkType: 'movie', identifiers: { tmdbId: '329865' }, experiencedOn: '2026-10-01' })
  ok(L.planFilmDelete({ ...st, logs: [oldLog, otherLog], items: [watchedByIt], lists: [WATCHED] }, oldLog).length === 2, 'seen on another day too: the Watched item stays')
  ok(same(L.planUnwatchlist({ items: [queued], lists: [WATCHLIST] }, ARRIVAL).map((o) => o.op), ['delete']), 'off the watchlist: its item goes')
})

await group('running a plan: in order, a failure undoes this run’s creates', async () => {
  const calls = []
  const agent = (failAt) => ({
    com: {
      atproto: {
        repo: {
          createRecord: async (p) => {
            calls.push(`create ${p.rkey}`)
            if (calls.length === failAt) throw Object.assign(new Error('x'), { code: 'InvalidSwap' })
            return { data: { uri: `at://${DID}/${p.collection}/${p.rkey}`, cid: 'c' } }
          },
          putRecord: async (p) => {
            calls.push(`put ${p.rkey} ${p.swapRecord}`)
            if (calls.length === failAt) throw Object.assign(new Error('x'), { code: 'InvalidSwap' })
            return { data: { uri: `at://${DID}/${p.collection}/${p.rkey}`, cid: 'c2' } }
          },
          deleteRecord: async (p) => {
            calls.push(`delete ${p.rkey}`)
            return { data: {} }
          },
        },
      },
    },
  })
  const ops = [
    { op: 'create', collection: 'a.b.c', rkey: 'r1', record: {} },
    { op: 'create', collection: 'a.b.c', rkey: 'r2', record: {} },
    { op: 'put', collection: 'a.b.c', rkey: 'r3', record: {}, swap: 'old' },
  ]
  const good = await runOps(agent(0), DID, ops)
  ok(good.ok && good.written.length === 3 && same(calls, ['create r1', 'create r2', 'put r3 old']), 'in order, the put naming the version it replaces')
  calls.length = 0
  const bad = await runOps(agent(3), DID, ops)
  ok(same(bad.written, []) && bad.done === 0, 'nothing of it stayed')
  ok(!bad.ok && bad.error.code === 'InvalidSwap' && same(calls, ['create r1', 'create r2', 'put r3 old', 'delete r2', 'delete r1']), 'the put refused: the two creates undone, newest first')
})

await group('a new film’s records go in one commit, or one at a time where the host won’t take them together', async () => {
  const host = ({ together = null, single = null, gone = false } = {}) => {
    const calls = []
    const on = (name, fails) => async (p) => {
      const back = name === 'together' && p.writes.every((w) => w.$type.endsWith('#delete'))
      calls.push(name === 'together' ? `${back ? 'take back' : 'together'} ${p.writes.map((w) => w.rkey).join(' ')}` : `${name} ${p.rkey}`)
      if (back && gone) throw new Error('offline')
      if (back) return { data: { results: [] }, limit: null }
      const error = typeof fails === 'function' ? fails(p) : fails
      if (error) throw error
      return name === 'together' ? { data: { results: p.writes.map((w) => ({ uri: `at://${DID}/${w.collection}/${w.rkey}`, cid: `c-${w.rkey}` })) }, limit: null } : { data: { uri: `at://${DID}/${p.collection}/${p.rkey}`, cid: `c-${p.rkey}` } }
    }
    const sent = []
    const repo = { applyWrites: async (p) => (sent.push(p), on('together', together)(p)), createRecord: on('create', single), putRecord: on('put'), deleteRecord: on('delete', gone && new Error('offline')) }
    return { calls, sent, agent: { com: { atproto: { repo } } } }
  }
  const says = (status, code) => Object.assign(new Error('x'), { status, code })
  let n = 0
  const ops = L.planFilmSave({ logs: [], reviews: [], items: [], lists: [] }, { ...L.filmForm({ today: TODAY }), stars: 8 }, ARRIVAL, { now: NOW, tid: () => `t${++n}` })
  const rkeys = ops.map((o) => o.rkey)
  ok(ops.length === 4 && ops.every((o) => o.op === 'create'), 'the first film with stars: its review, its log, the list and its item')

  const good = host()
  const res = await runOps(good.agent, DID, ops)
  ok(same(good.calls, [`together ${rkeys.join(' ')}`]), 'one call')
  ok(good.sent[0].repo === DID && same(good.sent[0].writes.map((w) => [w.$type, w.collection, w.value]), ops.map((o) => ['com.atproto.repo.applyWrites#create', o.collection, o.record])), 'the same records as ever')
  ok(res.ok && same(res.written.map((w) => [w.op, w.uri, w.cid]), ops.map((o) => [o, `at://${DID}/${o.collection}/${o.rkey}`, `c-${o.rkey}`])), 'each answer with its own write')
  const quiet = host()
  quiet.agent.com.atproto.repo.applyWrites = async () => ({ data: { commit: { cid: 'x' } }, limit: null })
  const unsaid = await runOps(quiet.agent, DID, ops)
  ok(unsaid.ok && unsaid.written.every((w) => w.cid === null && w.uri), 'a host that gives no cids: saved, and read again before the sheet goes')

  for (const e of [says(400, 'InvalidRequest'), says(404, 'XRPCNotSupported'), says(501, 'MethodNotImplemented')]) {
    const no = host({ together: e })
    const one = await runOps(no.agent, DID, ops)
    ok(one.ok && same(no.calls.slice(1), rkeys.map((k) => `create ${k}`)), `${e.status}: one at a time, in order`)
  }
  const bad = host({ together: says(400, 'InvalidRecord'), single: (p) => p.rkey === rkeys[2] && says(400, 'InvalidRecord') })
  const why = await runOps(bad.agent, DID, ops)
  ok(!why.ok && why.error.code === 'InvalidRecord' && same(bad.calls.slice(-2), [`delete ${rkeys[1]}`, `delete ${rkeys[0]}`]), 'and one of them refused: undone as ever')

  for (const e of [says(403, 'SCOPE_MISSING'), says(401, 'OAUTH_SESSION_MISSING'), says(429, 'RateLimitExceeded')]) {
    const no = host({ together: e })
    const out = await runOps(no.agent, DID, ops)
    ok(!out.ok && out.error === e && no.calls.length === 1, `${e.status}: none landed, and the sheet says why`)
  }
  for (const e of [new TypeError('Failed to fetch'), says(503, 'UpstreamFailure'), says(408)]) {
    for (const gone of [false, true]) {
      const lost = host({ together: e, gone })
      const out = await runOps(lost.agent, DID, ops)
      ok(!out.ok && out.error === e && same(lost.calls.slice(1), [`take back ${rkeys.join(' ')}`]), `${e.message} ${e.status || ''}: none may be left behind by a lost answer, nor the sheet held for a call each`)
    }
  }

  const alone = host()
  await runOps(alone.agent, DID, ops.slice(0, 1))
  await runOps(alone.agent, DID, [ops[0], { op: 'delete', collection: 'a.b.c', rkey: 'old', swap: 'v1' }])
  ok(same(alone.calls, [`create ${rkeys[0]}`, `create ${rkeys[0]}`, 'delete old']), 'one record, or a plan that replaces something, goes as it did')
})

await group('a new book’s cover: a sized one, and never in the way of the save', async () => {
  // As Bookhive's search gives them (sampled 2027-01-01: 82 of 84 hits had both).
  const DIR = 'https://i.gr-assets.com/images/S/compressed.photo.goodreads.com/books/1609095173i/'
  const book = { cover: `${DIR}50202953.jpg`, thumbnail: `${DIR}50202953._SY75_.jpg` }
  ok(same(sizedCovers(book.cover, book.thumbnail), [`${DIR}50202953._SY800_.jpg`, `${DIR}50202953._SX318_.jpg`]), 'the size in the small one’s address, asked for larger')
  ok(same(sizedCovers(book.cover, `${DIR}50202953._SX50_.jpg`), sizedCovers(book.cover, book.thumbnail)), 'a width as a height')
  const odd = [
    [`${DIR}52718613SY75_.jpg`, `${DIR}52718613._SX50_SY75_.jpg`, 'two sizes'],
    [`${DIR}1.jpg`, `${DIR}2._SY75_.jpg`, 'another file'],
    [`${DIR}1.jpg`, `${DIR}1.jpg`, 'no size in it'],
    [`${DIR}1.jpg`, null, 'none'],
    [null, `${DIR}1._SY75_.jpg`, 'no cover'],
  ]
  for (const [cover, thumbnail, what] of odd) ok(same(sizedCovers(cover, thumbnail), []), `no sized address made up: ${what}`)

  const wasFetch = globalThis.fetch
  const wasTimeout = globalThis.setTimeout
  /** What is uploaded, and what was asked for, where the image server answers each address as told. */
  const upload = async (answers, { cover, thumbnail } = book, { refuse = false } = {}) => {
    const asked = []
    const sent = []
    globalThis.fetch = async (url, { signal } = {}) => {
      const name = url.slice(DIR.length).replace('50202953', '')
      asked.push(name)
      const a = answers[name]
      if (a === 'hangs') {
        await new Promise((_, no) => {
          if (signal.aborted) no(signal.reason)
          signal.addEventListener('abort', () => no(signal.reason))
        })
      }
      if (a === undefined) throw new TypeError('Failed to fetch')
      if (typeof a === 'number') return new Response(new Blob([new Uint8Array(a)], { type: 'image/jpeg' }), { headers: { 'content-type': 'image/jpeg' } })
      return new Response('x', a)
    }
    const agent = {
      uploadBlob: async (bytes, { encoding }) => {
        if (refuse) throw new Error('502')
        sent.push([bytes.length, encoding])
        return { data: { blob: { ref: bytes.length } } }
      },
    }
    try {
      const got = await uploadCover(agent, cover, { thumbnail })
      return { asked, sent, got: got?.ref ?? null }
    } finally {
      globalThis.fetch = wasFetch
      globalThis.setTimeout = wasTimeout
    }
  }
  const TALL = '._SY800_.jpg'
  const NARROW = '._SX318_.jpg'
  const WHOLE = '.jpg'
  const notFound = { status: 404 }
  const page = { headers: { 'content-type': 'text/html' } }
  ok(same(await upload({ [TALL]: 58687, [WHOLE]: 598247 }), { asked: [TALL], sent: [[58687, 'image/jpeg']], got: 58687 }), 'the sized one alone is fetched and kept')
  ok((await upload({ [TALL]: 757807, [NARROW]: 34909 })).got === 34909, 'a file handed over as it is: the smaller size')
  ok((await upload({ [TALL]: 757807, [NARROW]: notFound })).got === 757807, 'with no smaller one, that file, as before')
  ok((await upload({ [TALL]: 4531566, [NARROW]: 57726 })).got === 57726 && (await upload({ [TALL]: 4531566 })).got === null, 'one too big to keep is kept small, or not at all')
  for (const [what, a] of [['not there', notFound], ['a page in its place', page], ['no answer', undefined]]) {
    ok(same(await upload({ [TALL]: a, [WHOLE]: 52974 }), { asked: [TALL, WHOLE], sent: [[52974, 'image/jpeg']], got: 52974 }), `the sized one ${what}: the whole file, as the catalogue gave it`)
  }
  ok(same((await upload({ [WHOLE]: 9365 }, { cover: book.cover, thumbnail: null })).asked, [WHOLE]), 'no size known: the whole file at once')
  ok(same(await upload({}), { asked: [TALL, WHOLE], sent: [], got: null }), 'none to be had: the book is saved without one')
  ok((await upload({ [TALL]: 58687 }, book, { refuse: true })).got === null, 'nor does an upload that fails stop it')
  ok(same((await upload({}, { cover: 'http://covers.example/1.jpg', thumbnail: null })).asked, []), 'only https is asked')
  globalThis.setTimeout = (fn) => wasTimeout(fn, 0)
  ok(same(await upload({ [TALL]: 'hangs', [WHOLE]: 'hangs' }), { asked: [TALL, WHOLE], sent: [], got: null }), 'an image server that hangs is left')
})

await group('the head with no goal: this year, this month', () => {
  const entries = [
    { value: { date: '2026-12-03', value: 1 } },
    { value: { date: '2026-12-10', value: 2 } },
    { value: { date: '2026-03-01', value: 1 } },
    { value: { date: '2025-12-31', value: 4 } },
  ]
  const h = L.libraryHero(BOOKS, entries, NOW)
  ok(h.label === 'This year' && h.value === '4' && h.unit === 'books' && h.note === '3 this month.', `4 books this year, 3 this month (${JSON.stringify(h)})`)
  ok(L.libraryHero(FILMS, [], NOW).note === 'Nothing watched yet.' && L.libraryHero(FILMS, [{ value: { date: '2026-03-01', value: 1 } }], NOW).unit === 'film', 'nothing yet; 1 film')
  ok(L.libraryHero(BOOKS, [{ value: { date: '2026-03-01', value: 1 } }], NOW).note === 'None finished this month.', 'none this month')
  ok(L.libraryHero({ value: {} }, [], NOW) === null && L.libraryApp(FILMS) === 'Popfeed', 'only a library tracker; its app')
})

await group('access: the write grants each library asks for', () => {
  const grants = { known: true, collections: ['buzz.bookhive.book'] }
  ok(grantAllowsWrite(grants, 'buzz.bookhive.book') === true && grantAllowsWrite(grants, 'social.popfeed.feed.log') === false, 'Bookhive granted, Popfeed not')
  ok(same(L.LIBRARIES.films.collections, ['social.popfeed.feed.log', 'social.popfeed.feed.review', 'social.popfeed.feed.listItem', 'social.popfeed.feed.list']), 'Films writes the diary, reviews and lists')
})

await group('the count after a read: record values, never whole rows', async () => {
  const { readFileSync } = await import('node:fs')
  const src = readFileSync(new URL('../src/state/trackerStore.js', import.meta.url), 'utf8')
  const body = src.slice(src.indexOf('export function syncLibraryCount'), src.indexOf('export function networkAccount'))
  ok(/rows\.map\(\(r\) => \(r && r\.value && r\.uri \? r\.value : r\)\)/.test(body), 'syncLibraryCount hands the sync the values of the rows the page read')
  // What it counts: a finished book on the day it was finished, from values.
  const rows = [
    { uri: 'at://did:plc:me/buzz.bookhive.book/a', value: { status: 'buzz.bookhive.defs#finished', finishedAt: '2026-10-07T19:00:00.000Z' } },
    { uri: 'at://did:plc:me/buzz.bookhive.book/b', value: { status: 'buzz.bookhive.defs#reading', startedAt: '2026-10-01T19:00:00.000Z' } },
  ]
  const conn = L.libraryConnection('books')
  ok(same(deriveEntries(rows.map((r) => r.value), conn, 0).map((e) => e.value), [{ date: '2026-10-07', value: 1 }]), 'the values count the finished book on its day')
  ok(deriveEntries(rows, conn, 0).length === 0, 'whole rows would count nothing (so the sync would take every day away)')
})

await group('the row, the tile and the one tap read as the head does: this year, by hand', () => {
  const at = (date) => ({ value: { date, value: 1, auto: true } })
  const books = { ...BOOKS, uri: 'at://did:plc:reader/app.ethogram.number/books', value: { ...BOOKS.value, visibility: 'public' } }
  const films = { ...FILMS, uri: 'at://did:plc:reader/app.ethogram.number/films', value: { ...FILMS.value, visibility: 'public' } }
  const read = [at('2025-11-02'), at('2026-10-07'), at('2026-12-03')]
  ok(L.libraryRowWords(books, read, NOW) === '2 books this year', 'the row: this year’s count')
  ok(L.libraryRowWords(books, [at('2026-03-01')], NOW) === '1 book this year', 'one book')
  ok(L.libraryRowWords(films, [at('2025-06-01')], NOW) === 'None watched this year', 'only last year’s')
  ok(L.libraryRowWords(books, [], NOW) === 'Nothing finished yet', 'none at all')
  ok(rowReading(books, read, { now: NOW }) === '2 books this year', 'Trackers’ row, never "today" nor "automatic"')
  ok(rowReading({ ...books, value: { ...books.value, visibility: 'unlisted' } }, read, { now: NOW }) === '2 books this year · off your profile', 'who can see it still follows')
  ok(homeRowReading(books, read, NOW, {}) === '2 books this year', 'Home’s row')
  ok(trackerSubtitle(books, read, NOW, {}) === '2 books this year', 'Home’s line: no "automatic"')
  const plain = { substrate: 'number', uri: 'at://did:plc:reader/app.ethogram.number/posts', value: { name: 'Posts', inputMethod: 'value', visibility: 'public', connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-12-01T10:00:00Z' } } }
  ok(/automatic$/.test(trackerSubtitle(plain, [], NOW, {})) && /automatic$/.test(rowReading(plain, [], { now: NOW })), 'another app counted on its own still reads "automatic"')
  const t = tileModel(books, read, { now: NOW })
  ok(t.value === '2' && t.unit === 'books this year' && t.note === '1 this month' && t.chart === null, 'the tile: the year’s count, the month’s as the note, no chart')
  ok(t.summary === 'Books, 2 books this year. 1 this month.', 'the tile’s name')
  ok(same(tileModel(books, read, { now: NOW, weekOffset: 1 }).value, '2'), 'last week on the board reads the same year')
  const goal = { ...books, value: { ...books.value, goal: { type: 'reach', aggregation: 'sum', targetValue: 24, cadence: { frequency: 'yearly' } } } }
  ok(L.libraryRowWords(goal, read, NOW) === '2 books this year' && rowReading(goal, read, { now: NOW }) !== '2 books this year', 'a goal’s row is the goal’s reading')
  const tap = oneTapFor(books, read, null)
  ok(tap?.action === 'library' && tap.label === 'Add' && tap.ariaLabel === 'Add a book to Books', 'Books’ row: Add, opening its sheet')
  const tapF = oneTapFor(films, [], null)
  ok(tapF?.action === 'library' && tapF.label === 'Log' && tapF.ariaLabel === 'Log a film in Films', 'Films’ row: Log')
  ok(oneTapFor({ ...books, value: { ...books.value, archivedAt: '2026-12-01T00:00:00Z' } }, [], null) === null, 'archived: none')
  ok(oneTapFor(plain, [], null) === null, 'another app counted on its own: none')
  const draft = pickKind(null, 'books')
  const m = previewModel({ ...draft, name: 'Books' })
  ok(m.row.action === 'Add' && m.tile.chart === 'none', 'New tracker’s preview: Add, no bars')
  ok(previewModel({ ...pickKind(null, 'films'), name: 'Films' }).row.action === 'Log', 'Films’ preview: Log')
})

await group('a log’s review: the one it names, before one that names it', () => {
  const log = { uri: 'at://me/log/1', value: { reviewUri: 'at://me/review/mine' } }
  const older = { uri: 'at://me/review/older', value: { logUri: 'at://me/log/1', text: 'older' } }
  const mine = { uri: 'at://me/review/mine', value: { logUri: 'at://me/log/1', text: 'mine' } }
  ok(L.reviewFor(log, [older, mine]) === mine && L.reviewFor(log, [mine, older]) === mine, 'whatever order they came in')
  ok(L.reviewFor(log, [older]) === older, 'the one it names gone: the one that names it')
  ok(L.reviewFor({ uri: log.uri, value: {} }, [older, mine]) === older && L.reviewFor(log, []) === null && L.reviewFor(null, [mine]) === null, 'none named: the first that names it; none: null')
})

await group('the diary finds each film’s review as the sheet does, however many share one', () => {
  let seed = 11
  const int = (n) => (seed = (seed * 48271) % 2147483647) % n
  const at = (c, i) => `at://did:plc:alex/${c}/${i}`
  const logs = Array.from({ length: 300 }, (_, i) => ({
    uri: at(L.POPFEED.log, i),
    value: { creativeWorkType: 'movie', title: `Film ${i}`, experiencedOn: `2026-${String(1 + int(12)).padStart(2, '0')}-${String(1 + int(28)).padStart(2, '0')}`, identifiers: { tmdbId: String(i) }, ...(int(3) ? { reviewUri: at(L.POPFEED.review, int(400)) } : {}) },
  }))
  // Some twice, some naming a log that is gone, some naming none, some with no text.
  const reviews = Array.from({ length: 320 }, () => ({
    uri: at(L.POPFEED.review, int(400)),
    value: { creativeWorkType: 'movie', rating: 1 + int(10), ...(int(5) ? { logUri: at(L.POPFEED.log, int(330)) } : {}), ...(int(2) ? { text: 'Good.' } : {}) },
  }))
  const rows = L.filmDiary(logs, reviews, NOW).months.flatMap((m) => m.rows)
  ok(rows.length === logs.length, 'every film')
  let found = 0
  for (const row of rows) {
    const review = L.reviewFor(logs.find((l) => l.uri === row.uri), reviews)
    if (review) found++
    ok(row.stars === (review ? review.value.rating : null) && row.reviewed === !!review?.value.text, row.uri)
  }
  ok(found > 100 && found < 300, `${found} have one`)
})

await group('a hit already on your shelf says which one', () => {
  const on = (status) => L.onShelfWords({ value: { status } })
  ok(on('buzz.bookhive.defs#reading') === 'On your shelf · Reading', 'as Bookhive writes it')
  ok(on('reading') === 'On your shelf · Reading' && on('wantToRead') === 'On your shelf · Want to read', 'a bare word, as an old record has it')
  ok(on('buzz.bookhive.defs#owned') === 'On your shelf' && on(undefined) === 'On your shelf' && L.onShelfWords(null) === 'On your shelf', 'any other shelf')
})

await group('a film opened from Want to watch starts there, one searched for as watched', () => {
  ok(L.filmForm({ onWatchlist: true, today: TODAY }).status === 'watchlist', 'from Want to watch')
  ok(L.filmForm({ today: TODAY }).status === 'watched', 'searched for')
})

await group('Books and Films are picked, never counted by hand', () => {
  const auto = pickKind(null, 'auto')
  const hand = { ...auto, connection: { ...auto.connection, ...L.libraryConnection('books') } }
  ok(kindOf(hand) === 'auto', 'the same connection set up by hand stays From another app')
  ok(kindOf(pickKind(null, 'books')) === 'books' && kindOf(pickKind(null, 'films')) === 'films', 'the two kinds are themselves')
  ok(kindOf(pickKind(hand, 'books')) === 'books', 'and picking Books after makes it Books')
  ok(!('byHand' in (buildFields({ ...hand, name: 'Read' }).connection || {})), 'the record never says how it was made')
  const spaced = [hand, pickKind(null, 'books')].map((d) => createBlocker({ ...d, name: 'Read', space: 'at:space/did:plc:reader/x/self' }))
  ok(spaced.every((w) => w === 'Books and films can’t go in a private space'), 'neither goes in a private space: once made, both are Books')
  const amount = pickKind(null, 'amount')
  const picks = pickKind({ ...amount, config: { ...amount.config, presets: [{ value: '5' }, { value: '10' }] } }, 'books')
  ok(!('presets' in buildFields({ ...picks, name: 'Books' })), 'no quick picks left from the kind before')
})

await group('one book, one film, one post: the words the app chose agree with their figure', () => {
  const entries = [{ rkey: 'e', uri: 'at://did:plc:reader/e/1', value: { date: TODAY, value: 1, auto: true } }]
  const goals = [
    null,
    { type: 'reach', aggregation: 'sum', targetValue: 1 },
    { type: 'reach', aggregation: 'sum', targetValue: 2, scope: 'current', period: 'week' },
    { type: 'reach', aggregation: 'mean', targetValue: 1 },
    { type: 'limit', targetValue: 1, cadence: { frequency: 'weekly' } },
    { type: 'streak', cadence: { frequency: 'daily' } },
  ]
  const metrics = [{ key: 'w', label: 'Week', basis: 'value', aggregation: 'sum', period: 'week', goal: { direction: 'increase', targetValue: 2 } }]
  const said = []
  const strings = (x) => (typeof x === 'string' ? said.push(x) : x && typeof x === 'object' && Object.values(x).forEach(strings))
  for (const unit of ['books', 'films', 'posts']) {
    const conn = unit === 'posts' ? { collection: 'app.bsky.feed.post', metric: 'count' } : L.libraryConnection(unit)
    for (const goal of goals) {
      const t = { substrate: 'number', uri: 'at://did:plc:reader/app.ethogram.number/x', value: { name: 'X', inputMethod: 'value', unit, visibility: 'public', connection: { ...conn, connectedAt: '2026-12-01T10:00:00Z' }, metrics, ...(goal ? { goal } : {}) } }
      strings([heroModel(t, entries, { now: NOW }), metricTiles(t, entries, { now: NOW }), rowReading(t, entries, { now: NOW }), tileModel(t, entries, { now: NOW }), homeRowReading(t, entries, NOW, {}), trackerSubtitle(t, entries, NOW, {}), goalRowWords(t, { now: NOW })])
    }
  }
  const wrong = said.filter((w) => /(^|[^\d.,])1 (books|films|posts)/.test(w))
  ok(wrong.length === 0, `none says "1 books": ${JSON.stringify([...new Set(wrong)].slice(0, 6))}`)
  ok(['1 book', '1 film', '1 post'].every((w) => said.some((x) => x.includes(w))), 'and each says one')
})

await group('words that name what is really there', () => {
  const t = (id, name) => ({ ...(id === 'books' ? BOOKS : FILMS), uri: `at://did:plc:reader/app.ethogram.number/${id}`, value: { ...(id === 'books' ? BOOKS : FILMS).value, name } })
  const books = t('books', 'Books')
  const films = t('films', 'Films')
  const posts = { substrate: 'number', uri: 'at://did:plc:reader/app.ethogram.number/posts', value: { name: 'Posts', inputMethod: 'value', connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  const project = { substrate: 'project', uri: 'at://did:plc:reader/app.ethogram.project/p', value: { name: 'Garden' } }
  ok(refusalFor(books) === 'Books is kept in Bookhive. Add a book on its page.' && refusalFor(films) === 'Films is kept in Popfeed. Log a film on its page.', 'the log sheet names where to add one')
  ok(/logs itself/.test(refusalFor(posts)) && loggableTrackers([books, films, posts, project]).length === 0, 'another connection logs itself; none of them is offered')
  ok(pickerItselfWords([books, films]) === 'Your books and films are added on their own pages, so there’s nothing to log here.', 'only Books and Films')
  ok(pickerItselfWords([books, posts]) === 'Your trackers log themselves, or are kept on their own pages, so there’s nothing to log here.', 'one of them beside another')
  ok(pickerItselfWords([posts]) === 'Your trackers log themselves, so there’s nothing to log by hand.' && /ticked step by step/.test(pickerItselfWords([project])), 'neither: as before')
  ok(madeWords(books, { deferredImport: true }) === `Books is ready. ${L.LIBRARY_WORDS.books.importLabel} from its settings once you’re back online.`, 'the control in Books’ settings, by its name')
  ok(/^Films is ready\. Count the films already in your diary from/.test(madeWords(films, { deferredImport: true })), 'and in Films’')
  ok(madeWords(posts, { deferredImport: true }) === 'Posts is ready. Bring in past history from its settings once you’re back online.' && madeWords(books) === 'Books is ready.', 'any other connection; nothing waiting')
  ok(L.libraryOfflineWords('books') === 'Your shelf loads once you’re back online.' && L.libraryOfflineWords('films') === 'Your diary loads once you’re back online.', 'offline')
  ok(L.LIBRARY_WORDS.books.item === 'A book' && L.LIBRARY_WORDS.films.item === 'A film', 'a sheet whose record is not there isn’t adding one')
})

let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('which read a library keeps  (skipped: esbuild is not installed)')
}
if (esbuild) {
  const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
  // The store with its reads, its account and React stubbed: each read waits
  // to be answered by hand.
  const F = (globalThis.__lib = { did: 'did:plc:me', reads: [], counts: [], over: [], effects: [] })
  const stub = {
    'src/services/libraryService.js': `const F = globalThis.__lib
export const listCollections = (agent, did) => new Promise((resolve, reject) => F.reads.push({ did, resolve, reject }))
export const runOps = (agent, did, ops) => F.run(ops, did)`,
    'src/state/syncStore.js': 'export const useOnline = () => globalThis.__lib.online !== false',
    'src/state/trackerStore.js': `const F = globalThis.__lib
export const networkAccount = () => (F.did ? { did: F.did, agent: {} } : null)
export const getTrackerState = () => ({ trackers: [{ uri: 'at://t', substrate: 'number', value: { inputMethod: 'value', connection: F.connection } }] })
export const syncLibraryCount = (t, rows, { was = null, began } = {}) => {
  F.counts.push(rows.map((r) => r.uri))
  F.over.push(was ? was.map((r) => r.uri) : began)
}`,
  }
  F.connection = L.libraryConnection('books')
  const abs = Object.fromEntries(Object.entries(stub).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, 'src/state/libraryStore.js')],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    plugins: [
      {
        name: 'library-stubs',
        setup(build) {
          build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'custom' }))
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return abs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({
            contents: a.path === 'react' ? 'export const useSyncExternalStore = (_, get) => get(); export const useMemo = (fn) => fn(); export const useEffect = (fn, deps) => globalThis.__lib.effects.push({ fn, deps })' : abs[a.path],
            loader: 'js',
          }))
        },
      },
    ],
  })
  const S = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  const BOOK = L.BOOKHIVE_BOOK
  const shelf = (...rows) => ({ [BOOK]: { records: rows.map((r) => (typeof r === 'string' ? { uri: r, value: {} } : r)), capped: false } })
  const settle = () => new Promise((r) => setTimeout(r, 0))
  const rows = () => S.useLibrary('books').records?.[BOOK]
  const held = () => rows()?.map((r) => r.uri)
  // The host's answer to each write, in order: its address and a cid of its own.
  let cids = 0
  const landed = async (ops, did) => ({ ok: true, written: ops.map((op) => ({ op, uri: `at://${did}/${op.collection}/${op.rkey}`, cid: op.op === 'delete' ? null : `cid${++cids}` })) })
  const fresh = (did = 'did:plc:me') => {
    S.resetLibraries()
    Object.assign(F, { did, reads: [], counts: [], over: [], effects: [], online: true, run: landed })
  }
  const at = (rkey) => `at://did:plc:me/${BOOK}/${rkey}`
  const kept = (rkey, value, cid = `${rkey}-1`) => ({ uri: at(rkey), cid, value })
  const HELD = [kept('b', { hiveId: 'bk_b', title: 'Emma' }), kept('a', { hiveId: 'bk_a', title: 'Persuasion' })]
  const add = (rkey, hiveId) => [{ op: 'create', collection: BOOK, rkey, record: { hiveId } }]
  /** The shelf as a page read it. */
  const opened = async () => {
    fresh()
    const page = S.loadLibrary('books')
    F.reads[0].resolve(shelf(...HELD))
    await page
    F.counts.length = 0
  }
  /** With a global set for a while, and put back as it was. */
  const during = async (name, value, run) => {
    const was = Object.getOwnPropertyDescriptor(globalThis, name)
    Object.defineProperty(globalThis, name, { value, configurable: true })
    try {
      return await run()
    } finally {
      if (was) Object.defineProperty(globalThis, name, was)
      else delete globalThis[name]
    }
  }
  /** Has this settled, without waiting for it to? */
  const answered = async (p) => {
    let done = false
    p.then(() => (done = true))
    await settle()
    return done
  }

  await group('a save’s own read is never one that began before it', async () => {
    fresh()
    const page = S.loadLibrary('books')
    ok(S.loadLibrary('books') === page && F.reads.length === 1, 'a page opened twice reads once')
    const saved = S.saveLibrary('books', [{ op: 'put' }])
    await settle()
    ok(F.reads.length === 2, 'the save reads for itself')
    F.reads[1].resolve(shelf('after'))
    await saved
    ok(same(held(), ['after']), 'its page has what was saved')
    F.reads[0].resolve(shelf('before'))
    await page
    ok(same(held(), ['after']) && same(F.counts, [['after']]), 'the older read, last to answer, changes nothing and counts nothing')
  })

  await group('a save shows what was written, and doesn’t wait for the library to be read again', async () => {
    await opened()
    const saved = S.saveLibrary('books', add('c', 'bk_c'))
    ok((await answered(saved)) && F.reads.length === 2, 'it lets go when the write lands, with the read under way')
    ok(same(held(), ['c', 'b', 'a'].map(at)) && /^cid/.test(rows()[0].cid) && rows()[1] === HELD[0], 'the new book first, under the cid the host gave it, the others as they were')
    ok(same(F.counts, [['c', 'b', 'a'].map(at)]) && same(F.over.at(-1), ['b', 'a'].map(at)), 'and counted, as a change to what was held: a load may have counted more since')
    // The read behind it answers 502.
    F.reads[1].reject(new Error('502'))
    await settle()
    const now = S.useLibrary('books')
    ok(now.status === 'ready' && !now.refreshing && !!L.findBook(rows(), 'bk_c'), 'that read failing loses nothing: adding the book again finds it, and never makes a second')

    await opened()
    const edit = { hiveId: 'bk_a', title: 'Persuasion', stars: 9 }
    await S.saveLibrary('books', [{ op: 'put', collection: BOOK, rkey: 'a', record: edit, swap: 'a-1' }])
    ok(same(held(), ['b', 'a'].map(at)) && rows()[1].value === edit && /^cid/.test(rows()[1].cid), 'an edit in its own place, with the cid the next one names')
    await S.saveLibrary('books', [{ op: 'delete', collection: BOOK, rkey: 'b', swap: 'b-1' }])
    ok(same(held(), [at('a')]) && same(F.counts.at(-1), [at('a')]), 'a book removed is gone, and not counted')
    // What the other app holds stays the truth.
    F.reads.at(-1).resolve(shelf(kept('d', { hiveId: 'bk_d' }), HELD[1]))
    await settle()
    ok(same(held(), ['d', 'a'].map(at)) && same(F.counts.at(-1), ['d', 'a'].map(at)) && typeof F.over.at(-1) === 'number', 'the read behind a save replaces what was shown, and counts it whole')
  })

  await group('a save never loses what the one before it wrote', async () => {
    await opened()
    await S.saveLibrary('books', add('c', 'bk_c'))
    await S.saveLibrary('books', add('d', 'bk_d'))
    F.reads[1].resolve(shelf(kept('c', { hiveId: 'bk_c' }), ...HELD))
    await settle()
    ok(same(held(), ['d', 'c', 'b', 'a'].map(at)), 'the first save’s read, landing after the second wrote, changes nothing')
    await during('navigator', { onLine: false }, async () => {
      await S.saveLibrary('books', add('e', 'bk_e'))
      F.reads[2].resolve(shelf(kept('d', { hiveId: 'bk_d' }), kept('c', { hiveId: 'bk_c' }), ...HELD))
      await settle()
      ok(F.reads.length === 3 && same(held(), ['e', 'd', 'c', 'b', 'a'].map(at)), 'nor where the connection went with the answer, and no read could follow')
    })
  })

  await group('a save whose answers don’t say what is there waits for the read', async () => {
    const waits = async (what, run, ops = add('c', 'bk_c')) => {
      F.run = run
      const before = F.reads.length
      const saved = S.saveLibrary('books', ops)
      ok(!(await answered(saved)) && F.reads.length === before + 1 && !held()?.includes(at('c')), what)
      F.reads.at(-1).resolve(shelf('after'))
      ok(same((await saved).ok, (await run(ops, 'did:plc:me')).ok) && same(held(), ['after']), `${what}: what it read`)
    }
    await opened()
    await waits('a plan that failed', async () => ({ ok: false, error: new Error('x'), done: 1 }))
    await opened()
    await waits('a write answered with no cid', async (ops, did) => ({ ok: true, written: (await landed(ops, did)).written.map((w) => ({ ...w, cid: null })) }))
    fresh()
    await waits('no records held', landed)
  })

  await group('what landed of a plan that failed part way shows, though the read after it fails', async () => {
    await opened()
    const edit = { hiveId: 'bk_a', title: 'Persuasion', stars: 9 }
    F.run = async (ops, did) => ({ ok: false, error: new Error('x'), done: 1, written: (await landed(ops.slice(0, 1), did)).written })
    const saved = S.saveLibrary('books', [{ op: 'put', collection: BOOK, rkey: 'a', record: edit, swap: 'a-1' }, { op: 'delete', collection: BOOK, rkey: 'b', swap: 'b-1' }])
    await settle()
    ok(same(held(), ['b', 'a'].map(at)) && rows()[1].value === edit && F.counts.length === 1, 'the edit that landed, there and counted before the read answers')
    F.reads.at(-1).reject(new Error('offline'))
    ok(!(await saved).ok && S.useLibrary('books').status === 'ready' && rows()[1].value === edit && /^cid/.test(rows()[1].cid), 'and after it failed, under the cid the next edit names')
    fresh()
    const first = S.loadLibrary('books')
    F.reads[0].reject(new Error('offline'))
    await first
    const blind = S.saveLibrary('books', add('c', 'bk_c'))
    await settle()
    F.reads[1].reject(new Error('offline'))
    await blind
    ok(held() === undefined && S.useLibrary('books').status !== 'ready', 'a shelf never read is not said to hold one book')
  })

  await group('a save’s answer is never another account’s', async () => {
    for (const [what, leave, flag] of [
      ['a switch', () => (F.did = 'did:plc:two')],
      ['a sign-out', () => ((F.did = null), S.resetLibraries())],
      ['a deletion', () => {}, 'tracker-deleting-did:plc:me'],
    ]) {
      await opened()
      let land
      F.run = (ops, did) => new Promise((r) => (land = () => r(landed(ops, did))))
      const res = await during('localStorage', { getItem: (k) => (k === flag ? '{}' : null), setItem() {}, removeItem() {} }, () => {
        const saved = S.saveLibrary('books', add('c', 'bk_c'))
        leave()
        land()
        return saved
      })
      F.did = 'did:plc:me'
      ok(res.ok && F.reads.length === 1 && F.counts.length === 0 && !held()?.includes(at('c')), `${what} while it was being written: nothing shown, counted or read`)
    }
  })

  await group('a read begun by one account is never another’s', async () => {
    fresh('did:plc:one')
    const one = S.loadLibrary('books')
    F.did = 'did:plc:two'
    F.reads[0].resolve(shelf('theirs'))
    await one
    ok(F.counts.length === 0 && held() === undefined, 'nothing counted against the account now signed in')
    fresh()
    const gone = S.loadLibrary('books')
    S.resetLibraries()
    const again = S.loadLibrary('books')
    F.reads[0].reject(new Error('late'))
    await settle()
    ok(S.useLibrary('books').status === 'loading' && F.reads.length === 2, 'one from before a sign-out neither answers nor ends the new one')
    F.reads[1].resolve(shelf('mine'))
    await Promise.all([gone, again])
    ok(same(held(), ['mine']) && F.counts.length === 1, 'the new one is kept')
  })

  await group('a page opened offline reads once the connection is back', () => {
    fresh()
    F.online = false
    S.useLibrary('books')
    F.online = true
    S.useLibrary('books')
    ok(!same(F.effects[0].deps, F.effects[1].deps), 'its read runs again on the change')
  })
}

await group('a long list drawn in steps: more as its last row comes into reach, or has focus', async () => {
  const { build } = await import('esbuild')
  const out = await build({
    stdin: { contents: "export { useSteps } from './src/hooks/useSteps.js'; export { renderHook } from 'react'", resolveDir: path.dirname(path.dirname(fileURLToPath(import.meta.url))) },
    bundle: true,
    format: 'esm',
    write: false,
    logLevel: 'silent',
    plugins: [{ name: 'react', setup(b) { b.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'react' })); b.onLoad({ filter: /.*/, namespace: 'react' }, () => ({ contents: MINI_REACT })) } }],
  })
  const { useSteps, renderHook } = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  const seen = new Map() // what each row is watched by
  const had = globalThis.IntersectionObserver
  globalThis.IntersectionObserver = class {
    constructor(fn) { this.fn = fn }
    observe(row) { this.row = row; seen.set(row, () => this.fn([{ isIntersecting: true }])) }
    disconnect() { seen.delete(this.row) }
  }
  const rows = Array.from({ length: 150 }, () => new EventTarget())
  const h = renderHook(() => useSteps(rows.length))
  h.render()
  let held = null // as React does: the last row's ref let go of, then given to the next
  let ref
  const draw = () => {
    const [drawn, last] = h.result
    const row = last && rows[drawn - 1]
    if (row !== held) {
      if (held) ref(null)
      held = row
      if (row) (ref = last)(row)
    }
    return drawn
  }
  ok(draw() === 60 && seen.size === 1, 'sixty at first')
  seen.get(rows[59])()
  ok(draw() === 120 && !seen.has(rows[59]) && seen.has(rows[119]), 'the last in reach: sixty more, and the new last is watched')
  rows[59].dispatchEvent(new Event('focusin'))
  ok(draw() === 120, 'a row that was the last asks for nothing')
  rows[119].dispatchEvent(new Event('focusin'))
  ok(draw() === 150 && seen.size === 0, 'the last has focus: the rest at once, and nothing watched')
  rows[119].dispatchEvent(new Event('focusin'))
  ok(draw() === 150 && h.result[1] === null, 'all of it')
  globalThis.IntersectionObserver = had
})

await group('words: sentence case, no em dash', () => {
  const words = [
    ...L.BOOK_STATUSES.flatMap((s) => [s.label, s.heading]),
    L.bookProblem({ status: '' }),
    L.filmProblem({ status: 'watched', day: TODAY, review: 'x' }),
    L.libraryHero(BOOKS, [], NOW).note,
    L.bookProblem({ status: 'reading', measure: 'percent', percent: '101' }),
    ...L.BOOK_MEASURES.map((m) => m.label),
    L.underWayWords({ count: 1, share: 0.35, percent: 35 }),
    L.underWayWords({ count: 3, share: 1, percent: null }),
    L.libraryRowWords(BOOKS, [], NOW),
    L.libraryTile(BOOKS, [], NOW).note,
  ]
  ok(words.every((w) => !EM_DASH.test(w)), 'no em dash')
  ok(words.every((w) => /^[A-Z½0-9]/.test(w)), 'each starts with a capital')
})

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
