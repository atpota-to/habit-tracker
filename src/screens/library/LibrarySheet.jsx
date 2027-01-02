// The library sheet (D-31, P10; D-82, P56): a book kept in Bookhive, a film in
// Popfeed, or a brew, a bag of beans or a piece of gear in Arabica. Opened from
// the tracker's foot (Add a book, Log a film, Log a brew), a row of its page
// (`uri`, the record), a film on the watchlist (`film`) or a new bag (`add`)
// by app/overlays.js#openLibrarySheet, and drawn by app/OverlayHost.jsx (a
// sheet on a phone, a centred dialog from 1000px), as the log sheet is.
// BookSheet.jsx, FilmSheet.jsx, BrewSheet.jsx, BeanSheet.jsx and GearSheet.jsx
// draw each; this file holds the catalogue search the first two share, and the
// sheet for a tracker that is gone.
import { useId } from 'react'
import { Button, List, ListRow, Loading, ResponsiveSheet, SearchField, SkeletonRow } from '../../ui'
import { useTrackers } from '../../state/trackerStore.js'
import { libraryOf } from '../../utils/library.js'
import { gearOf, isBean } from '../../utils/coffeeEdit.js'
import BeanSheet from './BeanSheet.jsx'
import BookSheet from './BookSheet.jsx'
import BrewSheet from './BrewSheet.jsx'
import FilmSheet from './FilmSheet.jsx'
import GearSheet from './GearSheet.jsx'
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
      <p className={c.status}>{!tracker ? 'This tracker is gone.' : tracker.value?.archivedAt ? 'This tracker is archived.' : tracker.overLimit ? readOnlyWords(tracker.overLimit) : 'Only a Books, Films or Coffee tracker keeps these.'}</p>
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

export default function LibrarySheet({ open, onClose, trackerUri = null, uri = null, film = null, add = null }) {
  const { trackers } = useTrackers()
  const tracker = (trackerUri && trackers.find((t) => t.uri === trackerUri)) || null
  const id = libraryOf(tracker)
  if (!tracker || !id || isReadOnly(tracker)) return <GoneSheet open={open} onClose={onClose} tracker={tracker} />
  const props = { open, onClose, trackerUri, uri }
  if (id === 'books') return <BookSheet {...props} />
  if (id === 'films') return <FilmSheet {...props} film={film} />
  if (gearOf(uri)) return <GearSheet {...props} />
  return add === 'bean' || isBean(uri) ? <BeanSheet {...props} /> : <BrewSheet {...props} />
}
