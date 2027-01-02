// A Books or Films tracker's page under its head (D-31, P10): the shelf or
// the diary, read straight from Bookhive's or Popfeed's records in your repo
// (state/libraryStore.js), in place of a number tracker's month, week and
// history (the head counts this year, from the entries the connection
// keeps). Each row opens the library sheet on that book or diary entry. A
// Coffee tracker's brews, beans and gear are CoffeeParts.jsx's (D-82).
//
// Books: Reading now (with how far through), Want to read, Finished (newest
// first) and Didn't finish. Films: Want to watch, then the diary by month.
// A long section shows its first rows and Show all, and a read that failed
// says so (LibraryList.jsx).
import { memo, useMemo, useState } from 'react'
import { Button, Empty, Icons, List, ListRow, ProgressBar, Section, StarRating } from '../../ui'
import { openLibrarySheet } from '../../app/overlays.js'
import { useLibrary } from '../../state/libraryStore.js'
import { MAX_PAGES } from '../../services/libraryService.js'
import {
  BOOKHIVE_BOOK,
  LIBRARY_WORDS,
  POPFEED,
  bookShelf,
  filmDiary,
  filmWatchlist,
  libraryOf,
} from '../../utils/library.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useReader } from '../../hooks/useReader.js'
import { useSteps } from '../../hooks/useSteps.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import CoffeeParts from './CoffeeParts.jsx'
import Cover, { didOfUri } from './Cover.jsx'
import { ReadState, Rows } from './LibraryList.jsx'
import c from './Library.module.css'

// A row is drawn again only when what it says changes: one more step of a long
// list, or a sheet over it, leaves the ones above alone.
const BookRow = memo(function BookRow({ row, tracker, last }) {
  const lines = [row.authors, row.line].filter(Boolean)
  return (
    <ListRow
      ref={last}
      size="lg"
      title={row.title}
      leading={<Cover did={didOfUri(row.uri)} blob={row.cover} kind="book" thumbnail />}
      subtitle={
        <span className={c.lines}>
          {lines.map((l) => (
            <span key={l} className={c.line}>
              {l}
            </span>
          ))}
          {row.progress && <ProgressBar className={c.bar} size="sm" value={row.progress.value} max={row.progress.max} />}
        </span>
      }
      onClick={() => openLibrarySheet(tracker.uri, { uri: row.uri })}
    />
  )
})

function Shelf({ tracker, entry, headingLevel, now }) {
  const books = entry.records?.[BOOKHIVE_BOOK]
  const reader = useReader()
  // `reader`: whose locale its days and pages are worded in.
  const shelf = useMemo(() => bookShelf(books || [], now), [books, now, reader])
  if (!shelf.total) {
    return (
      <Section title="Your shelf" headingLevel={headingLevel}>
        <Empty headingLevel={headingLevel + 1} icon={<Icons.book />} title={LIBRARY_WORDS.books.empty}>
          Add a book you’re reading, or one you want to read.
        </Empty>
      </Section>
    )
  }
  const parts = [
    { id: 'reading', title: 'Reading now', rows: shelf.reading },
    { id: 'wantToRead', title: 'Want to read', rows: shelf.wantToRead },
    { id: 'finished', title: 'Finished', rows: shelf.finished },
    { id: 'abandoned', title: 'Didn’t finish', rows: shelf.abandoned },
    { id: 'other', title: 'On your shelf', rows: shelf.other },
  ].filter((p) => p.rows.length)
  return parts.map((p) => (
    <Section key={p.id} title={p.title} meta={p.id === 'reading' ? undefined : String(p.rows.length)} headingLevel={headingLevel}>
      <Rows label={p.title} rows={p.rows} render={(row, last) => <BookRow key={row.uri} row={row} tracker={tracker} last={last} />} />
    </Section>
  ))
}

const FilmRow = memo(function FilmRow({ row, tracker, last }) {
  return (
    <ListRow
      ref={last}
      size="lg"
      title={row.title}
      leading={<Cover did={didOfUri(row.uri)} blob={row.poster} url={row.posterUrl} kind="film" thumbnail />}
      subtitle={
        <span className={c.lines}>
          <span className={c.line}>{[row.dayWords, row.revisit ? 'Seen before' : '', row.reviewed ? 'Reviewed' : ''].filter(Boolean).join(' · ')}</span>
          {row.line && <span className={c.line}>{row.line}</span>}
        </span>
      }
      value={row.stars ? <StarRating readOnly size="sm" value={row.stars} /> : undefined}
      onClick={() => openLibrarySheet(tracker.uri, { uri: row.uri })}
    />
  )
})

const WatchRow = memo(function WatchRow({ row, tracker, last }) {
  return (
    <ListRow
      ref={last}
      size="lg"
      title={row.title}
      leading={<Cover did={didOfUri(row.uri)} blob={row.poster} url={row.posterUrl} kind="film" thumbnail />}
      subtitle={row.line || undefined}
      onClick={() => openLibrarySheet(tracker.uri, { film: row.film })}
    />
  )
})

function Diary({ tracker, entry, headingLevel, now }) {
  const { [POPFEED.log]: logs, [POPFEED.review]: reviews, [POPFEED.listItem]: items, [POPFEED.list]: lists } = entry.records || {}
  const reader = useReader()
  const diary = useMemo(() => filmDiary(logs || [], reviews || [], now), [logs, reviews, now, reader])
  const watchlist = useMemo(() => filmWatchlist(items || [], lists || []), [items, lists])
  // The latest months, a few at a time: Show more adds the next.
  const [months, setMonths] = useState(3)
  const shown = diary.months.slice(0, months)
  const [drawn, last] = useSteps(shown.reduce((n, m) => n + m.rows.length, 0))
  if (!diary.total && !watchlist.length) {
    return (
      <Section title="Your diary" headingLevel={headingLevel}>
        <Empty headingLevel={headingLevel + 1} icon={<Icons.film />} title={LIBRARY_WORDS.films.empty}>
          Log a film you’ve watched, or one you want to watch.
        </Empty>
      </Section>
    )
  }
  const left = diary.months.length - shown.length
  let n = 0 // the rows drawn in the months above
  return (
    <>
      {watchlist.length > 0 && (
        <Section title="Want to watch" meta={String(watchlist.length)} headingLevel={headingLevel}>
          <Rows label="Want to watch" rows={watchlist} render={(row, last) => <WatchRow key={row.uri} row={row} tracker={tracker} last={last} />} />
        </Section>
      )}
      {shown.map((m) => {
        const rows = m.rows.slice(0, drawn - n)
        if (!rows.length) return null
        n += rows.length
        const end = n === drawn ? rows.length - 1 : -1
        return (
          <Section key={m.month} title={m.label} meta={String(m.rows.length)} headingLevel={headingLevel}>
            <List label={`Watched in ${m.label}`}>
              {rows.map((row, i) => (
                <FilmRow key={row.uri} row={row} tracker={tracker} last={i === end ? last : undefined} />
              ))}
            </List>
          </Section>
        )
      })}
      {left > 0 && (
        <Button variant="secondary" size="sm" className={c.more} onClick={() => setMonths((n) => n + 6)}>
          {left === 1 ? 'Show the month before' : 'Show earlier months'}
        </Button>
      )}
    </>
  )
}

/**
 * The shelf, the diary or the brews for a tracker kept in another app; null
 * for any other. A Coffee tracker's page has more than its records (D-82), so
 * `part` says which: 'records' (its brews, the desktop page's rail), 'shelf'
 * (its beans, the desktop page's body), 'all' (both, a phone's) or 'gear'.
 */
export default function LibraryParts({ tracker, headingLevel = 2, part = 'records' }) {
  const id = libraryOf(tracker)
  const entry = useLibrary(id)
  const now = useMinute()
  if (!id) return null
  const coffee = id === 'coffee'
  // One section says how the read went: the one with the brews.
  if (entry.status !== 'ready') return coffee && part !== 'records' && part !== 'all' ? null : <ReadState id={id} entry={entry} headingLevel={headingLevel} />
  const props = { tracker, entry, headingLevel, now }
  return (
    <div data-label={colorIdOf(tracker)} className={c.parts}>
      {id === 'books' ? <Shelf {...props} /> : id === 'films' ? <Diary {...props} /> : <CoffeeParts {...props} part={part} />}
      {entry.capped && part !== 'shelf' && part !== 'gear' && <p className={c.note}>{`Only your latest ${(MAX_PAGES * 100).toLocaleString()} show here.`}</p>}
    </div>
  )
}
