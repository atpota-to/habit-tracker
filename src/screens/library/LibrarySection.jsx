// Books and Films in a tracker's settings (D-30, P10), in From another
// app's place: where its books or films are kept and what it counts, with
// Count the books you've already finished until that has been done. The
// connection is fixed, so there is nothing to change or disconnect.
import { useState } from 'react'
import { Button } from '../../ui'
import { backfillWithFeedback } from '../../state/trackerStore.js'
import { LIBRARY_WORDS, libraryById, libraryOf } from '../../utils/library.js'
import { SECTION_TITLES, SectionWrap } from '../tracker/settings/Sections.jsx'
import f from '../tracker/settings/Form.module.css'

/** What a library's count reads, for its settings: "Books you finish". */
const COUNTS = { books: 'Books you finish', films: 'Films you watch' }

/**
 * A tracker's settings, in From another app's place: where its books or
 * films are kept and what it counts, and the past brought in once.
 */
export default function LibrarySection({ tracker, online = true, bare = false, headingLevel = 2 }) {
  const id = libraryOf(tracker)
  const lib = libraryById(id)
  const [busy, setBusy] = useState(false)
  if (!lib) return null
  const w = LIBRARY_WORDS[id]
  const brought = !!tracker.value?.connection?.backfilledAt
  const bring = async () => {
    setBusy(true)
    try {
      await backfillWithFeedback(tracker)
    } finally {
      setBusy(false)
    }
  }
  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.connection} headingLevel={headingLevel}>
      <div className={f.stack}>
        <ul className={f.reads}>
          <li className={f.readRow}>
            <span className={f.readTitle}>Kept in</span>
            <span className={f.readValue}>{lib.app}</span>
          </li>
          <li className={f.readRow}>
            <span className={f.readTitle}>Counts</span>
            <span className={f.readValue}>{COUNTS[id]}</span>
          </li>
        </ul>
        {!brought && (
          <div className={f.actions}>
            <Button variant="secondary" size="sm" busy={busy} busyLabel="Counting" disabled={!online} onClick={bring}>
              {w.importLabel}
            </Button>
          </div>
        )}
        {!brought && !online && <p className={f.note}>You’re offline. This needs a connection.</p>}
      </div>
    </SectionWrap>
  )
}
