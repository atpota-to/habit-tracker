// The library sheet (D-31, P10): a book kept in Bookhive or a film in
// Popfeed. Opened from a Books or Films tracker's foot (Add a book, Log a
// film), a shelf row or a diary entry (`uri`), or a film on the watchlist
// (`film`) by app/overlays.js#openLibrarySheet, and drawn by
// app/OverlayHost.jsx (a sheet on a phone, a centred dialog from 1000px), as
// the log sheet is. BookSheet.jsx and FilmSheet.jsx draw each; this file
// holds what they share: the catalogue search, the grant line, and the sheet
// for a tracker that is gone.
import { useId } from 'react'
import { Button, List, ListRow, Loading, ResponsiveSheet, SearchField, SkeletonRow } from '../../ui'
import { APP_NAME } from '../../constants/app.js'
import { useTrackers } from '../../state/trackerStore.js'
import { libraryOf } from '../../utils/library.js'
import BookSheet from './BookSheet.jsx'
import FilmSheet from './FilmSheet.jsx'
import { isReadOnly, readOnlyWords } from '../../utils/limits.js'
import c from './Library.module.css'

/** The sheet for a tracker that is gone, archived, or not a library. */
export function GoneSheet({ open, onClose, tracker }) {
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={tracker ? tracker.value?.name || 'This tracker' : 'This tracker'}
      footer={
        <Button variant="secondary" onClick={onClose}>
          Close
        </Button>
      }
    >
      <p className={c.status}>{!tracker ? 'This tracker is gone.' : tracker.value?.archivedAt ? 'This tracker is archived.' : tracker.overLimit ? readOnlyWords(tracker.overLimit) : 'Only a Books or Films tracker keeps these.'}</p>
    </ResponsiveSheet>
  )
}

/**
 * The catalogue search: the field, then what it found, each a row to choose.
 * `search` is useCatalogSearch's answer; `row(hit)` gives a row's props.
 */
export function CatalogSearch({ label, placeholder, query, onQuery, search, rows, none, fieldRef }) {
  const statusId = useId()
  const words =
    search.status === 'offline'
      ? 'You’re offline. Finding one needs a connection.'
      : search.status === 'error'
        ? 'The search didn’t answer. Try again in a moment.'
        : search.status === 'done' && !rows.length
          ? none
          : search.status === 'done'
            ? `${rows.length} found.`
            : ''
  return (
    <div className={c.body}>
      <SearchField
        ref={fieldRef}
        label={label}
        placeholder={placeholder}
        value={query}
        onChange={(e) => onQuery(e.target.value)}
        onClear={() => onQuery('')}
        aria-describedby={statusId}
        autoComplete="off"
        enterKeyHint="search"
      />
      <div className={c.results} aria-busy={search.status === 'searching' || undefined}>
        <p id={statusId} role="status" className={!words || (search.status === 'done' && rows.length) ? 'sr' : c.status}>
          {words}
        </p>
        {search.status === 'searching' && !rows.length ? (
          <Loading label="Searching">
            <SkeletonRow />
            <SkeletonRow />
            <SkeletonRow />
          </Loading>
        ) : (
          rows.length > 0 && (
            <List label={label}>
              {rows.map(({ key, ...row }) => (
                <ListRow key={key} size="lg" {...row} />
              ))}
            </List>
          )
        )}
      </div>
    </div>
  )
}

/** The line for a write this account hasn't granted yet, and why asking couldn't start. */
export function AccessLine({ words, access }) {
  return (
    <p className={c.status} role="status">
      {access.error || words}
    </p>
  )
}

/** The primary button while the grant is missing: "Let Ethogram save to Bookhive". */
export function AccessButton({ app, access, disabled }) {
  return (
    <Button full busy={access.asking} busyLabel="Opening your account" disabled={disabled} onClick={() => access.ask()}>
      {`Let ${APP_NAME} save to ${app}`}
    </Button>
  )
}

export default function LibrarySheet({ open, onClose, trackerUri = null, uri = null, film = null }) {
  const { trackers } = useTrackers()
  const tracker = (trackerUri && trackers.find((t) => t.uri === trackerUri)) || null
  const id = libraryOf(tracker)
  if (!tracker || !id || isReadOnly(tracker)) return <GoneSheet open={open} onClose={onClose} tracker={tracker} />
  if (id === 'books') return <BookSheet open={open} onClose={onClose} trackerUri={trackerUri} uri={uri} />
  return <FilmSheet open={open} onClose={onClose} trackerUri={trackerUri} uri={uri} film={film} />
}
