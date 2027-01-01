// A Books or Films tracker's page under its head (D-31, P10): the shelf or
// the diary, read straight from Bookhive's or Popfeed's records in your repo
// (state/libraryStore.js), in place of a number tracker's month, week and
// history (the head counts this year, from the entries the connection
// keeps). Each row opens the library sheet on that book or diary entry.
//
// Books: Reading now (with how far through), Want to read, Finished (newest
// first) and Didn't finish. Films: Want to watch, then the diary by month.
// A long section shows its first rows and Show all.
//
// A read that failed is never read as none (rule 9): the section says it
// didn't load, with Try again, or that it loads once you're back online.
import { useState } from 'react'
import { Button, Empty, Icons, List, ListRow, Loading, ProgressBar, Section, SkeletonRow, StarRating } from '../../ui'
import { openLibrarySheet } from '../../app/overlays.js'
import { loadLibrary, useLibrary } from '../../state/libraryStore.js'
import { MAX_PAGES } from '../../services/libraryService.js'
import {
  BOOKHIVE_BOOK,
  LIBRARIES,
  LIBRARY_WORDS,
  POPFEED,
  bookShelf,
  filmDiary,
  filmWatchlist,
  libraryOf,
  libraryOfflineWords,
} from '../../utils/library.js'
import { useMinute } from '../../hooks/useMinute.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import Cover, { didOfUri } from './Cover.jsx'
import c from './Library.module.css'

/** How many rows a section shows before Show all. */
const FIRST_ROWS = 6

function Rows({ label, rows, render }) {
  const [all, setAll] = useState(false)
  const shown = all ? rows : rows.slice(0, FIRST_ROWS)
  return (
    <div className={c.rows}>
      <List label={label}>{shown.map(render)}</List>
      {rows.length > shown.length && (
        <Button variant="text" size="sm" className={c.more} onClick={() => setAll(true)}>
          {`Show all ${rows.length}`}
        </Button>
      )}
    </div>
  )
}

/** The library's read, waiting, failed or offline: what the section says meanwhile. */
function ReadState({ lib, entry, headingLevel }) {
  // Try again keeps the card, busy, while it reads.
  const [busy, setBusy] = useState(false)
  if (entry.status === 'ready') return null
  if (entry.status === 'offline') {
    return (
      <Empty live headingLevel={headingLevel + 1} icon={<Icons.offline />} title="You’re offline">
        {libraryOfflineWords(lib.id)}
      </Empty>
    )
  }
  if (busy || entry.status === 'error') {
    const retry = () => {
      setBusy(true)
      loadLibrary(lib.id, { force: true }).finally(() => setBusy(false))
    }
    return (
      <Empty
        live
        headingLevel={headingLevel + 1}
        icon={<Icons.alert />}
        title={lib.id === 'books' ? `Your ${lib.app} shelf didn’t load` : `Your ${lib.app} diary didn’t load`}
        action={
          <Button variant="secondary" size="sm" busy={busy} busyLabel="Loading again" onClick={retry}>
            Try again
          </Button>
        }
      >
        {`${lib.app} keeps it in your account, and it didn’t answer.`}
      </Empty>
    )
  }
  return (
    <Loading label={lib.id === 'books' ? 'Loading your shelf' : 'Loading your diary'}>
      <SkeletonRow />
      <SkeletonRow />
      <SkeletonRow />
    </Loading>
  )
}

function BookRow({ row, tracker }) {
  const lines = [row.authors, row.line].filter(Boolean)
  return (
    <ListRow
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
}

function Shelf({ tracker, entry, headingLevel, now }) {
  const shelf = bookShelf(entry.records?.[BOOKHIVE_BOOK] || [], now)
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
      <Rows label={p.title} rows={p.rows} render={(row) => <BookRow key={row.uri} row={row} tracker={tracker} />} />
    </Section>
  ))
}

function FilmRow({ row, tracker }) {
  return (
    <ListRow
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
}

function WatchRow({ row, tracker }) {
  return (
    <ListRow
      size="lg"
      title={row.title}
      leading={<Cover did={didOfUri(row.uri)} blob={row.poster} url={row.posterUrl} kind="film" thumbnail />}
      subtitle={row.line || undefined}
      onClick={() => openLibrarySheet(tracker.uri, { film: row.film })}
    />
  )
}

function Diary({ tracker, entry, headingLevel, now }) {
  const r = entry.records || {}
  const diary = filmDiary(r[POPFEED.log] || [], r[POPFEED.review] || [], now)
  const watchlist = filmWatchlist(r[POPFEED.listItem] || [], r[POPFEED.list] || [])
  // The latest months, a few at a time: Show more adds the next.
  const [months, setMonths] = useState(3)
  if (!diary.total && !watchlist.length) {
    return (
      <Section title="Your diary" headingLevel={headingLevel}>
        <Empty headingLevel={headingLevel + 1} icon={<Icons.film />} title={LIBRARY_WORDS.films.empty}>
          Log a film you’ve watched, or one you want to watch.
        </Empty>
      </Section>
    )
  }
  const shown = diary.months.slice(0, months)
  const left = diary.months.length - shown.length
  return (
    <>
      {watchlist.length > 0 && (
        <Section title="Want to watch" meta={String(watchlist.length)} headingLevel={headingLevel}>
          <Rows label="Want to watch" rows={watchlist} render={(row) => <WatchRow key={row.uri} row={row} tracker={tracker} />} />
        </Section>
      )}
      {shown.map((m) => (
        <Section key={m.month} title={m.label} meta={String(m.rows.length)} headingLevel={headingLevel}>
          <List label={`Watched in ${m.label}`}>
            {m.rows.map((row) => (
              <FilmRow key={row.uri} row={row} tracker={tracker} />
            ))}
          </List>
        </Section>
      ))}
      {left > 0 && (
        <Button variant="secondary" size="sm" className={c.more} onClick={() => setMonths((n) => n + 6)}>
          {left === 1 ? 'Show the month before' : 'Show earlier months'}
        </Button>
      )}
    </>
  )
}

/** The shelf or the diary for a Books or Films tracker; null for any other. */
export default function LibraryParts({ tracker, headingLevel = 2 }) {
  const id = libraryOf(tracker)
  const entry = useLibrary(id)
  const now = useMinute()
  const lib = LIBRARIES[id]
  if (!lib) return null
  if (entry.status !== 'ready') {
    return (
      <Section title={id === 'books' ? 'Your shelf' : 'Your diary'} headingLevel={headingLevel}>
        <ReadState lib={lib} entry={entry} headingLevel={headingLevel} />
      </Section>
    )
  }
  return (
    <div data-label={colorIdOf(tracker)} className={c.parts}>
      {id === 'books' ? <Shelf tracker={tracker} entry={entry} headingLevel={headingLevel} now={now} /> : <Diary tracker={tracker} entry={entry} headingLevel={headingLevel} now={now} />}
      {entry.capped && <p className={c.note}>{`Only your latest ${(MAX_PAGES * 100).toLocaleString()} show here.`}</p>}
    </div>
  )
}
