// A book on your Bookhive shelf (D-31, P10.2): Add a book finds one in
// Bookhive's catalogue (title, author or ISBN), then the form; a shelf row
// opens the form on its record. The form: the shelf (Reading, Want to read,
// Finished, Didn't finish), the days started and finished, your place in it
// (by percent, in steps of 5 or typed, or by page: P10.4), your stars in
// halves, a review and whether you own a copy. Save writes
// the Bookhive record (utils/library.js#bookRecord, every field this app
// doesn't own kept; a new book with the catalogue's cover uploaded, as
// Bookhive does) straight to your repo, naming the version it replaces;
// Remove from your shelf deletes it, after a confirm. Network only: offline
// it says so. One privacy sentence: the shelf is public.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Button, Checkbox, ChipRadioGroup, Field, FieldLabel, PrivacyNote, ResponsiveSheet, StarRating, Stepper, TextArea } from '../../ui'
import { useCatalogSearch } from '../../hooks/useCatalogSearch.js'
import { useLibrarySheet } from '../../hooks/useLibrarySheet.js'
import { useMinute } from '../../hooks/useMinute.js'
import { loadLibrary } from '../../state/libraryStore.js'
import { networkAccount } from '../../state/trackerStore.js'
import { uploadCover } from '../../services/libraryService.js'
import { BOOKHIVE_URL } from '../../services/catalogService.js'
import { viewerLocale } from '../../utils/format.js'
import { sheetFocus } from '../../utils/mobileAutofocus.js'
import { generateTid } from '../../utils/tid.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import {
  BOOKHIVE_BOOK,
  BOOK_MEASURES,
  BOOK_REVIEW_MAX,
  BOOK_STATUSES,
  LIBRARY_WORDS,
  authorsList,
  bookForm,
  bookProblem,
  bookRecord,
  catalogBookLine,
  dayOf,
  findBook,
  namesText,
  setBookMeasure,
  setBookStatus,
  libraryOfflineWords,
  onShelfWords,
  pageTyped,
  starWords,
} from '../../utils/library.js'
import Cover, { didOfUri } from './Cover.jsx'
import { AccessButton, AccessLine } from './LibraryAccess.jsx'
import { CatalogSearch } from './LibrarySheet.jsx'
import c from './Library.module.css'

const W = LIBRARY_WORDS.books
const rkeyOf = (uri) => String(uri || '').split('/').pop() || ''
const STATUS_OPTIONS = BOOK_STATUSES.map((st) => ({ value: st.id, label: st.label }))
const MEASURE_OPTIONS = BOOK_MEASURES.map((m) => ({ value: m.id, label: m.label }))

export default function BookSheet({ open, onClose, trackerUri, uri = null }) {
  const now = useMinute()
  const today = dayOf(now)
  const [query, setQuery] = useState('')
  const [book, setBook] = useState(null) // a catalogue book, for a new one
  const [pickedUri, setPickedUri] = useState(uri) // the record being edited
  const [form, setForm] = useState(null)
  // The record the form was made from. A read landing behind it (the one that
  // follows an earlier save) may bring a newer one, changed in Bookhive: the
  // version this replaces is still the one it was made from, so the host
  // refuses what would write over that change. Let go of by a save that failed,
  // which has read again.
  const [from, setFrom] = useState(null)
  const [tried, setTried] = useState(false)
  const [confirm, setConfirm] = useState(false)
  const fieldRef = useRef(null)
  const problemId = useId()
  const starsId = useId()
  // Goes on under the form, so Back has the results it was opened from. An edit has no query.
  const search = useCatalogSearch('books', query)
  const sheet = useLibrarySheet(trackerUri, { uri, onClose, dirty: !!form })
  const { entry, online, access, needsAccess, saving, error, run, tracker } = sheet
  const records = entry.records?.[BOOKHIVE_BOOK] || null
  const record = useMemo(() => (pickedUri && records ? records.find((r) => r.uri === pickedUri) || null : null), [pickedUri, records])

  // The form starts from the record once it is read (an edit), or from the catalogue book.
  useEffect(() => {
    if (form) return
    if (pickedUri && record) {
      setForm(bookForm(record))
      setFrom(record)
    } else if (book) setForm(bookForm(null, { pages: book.pages }))
  }, [form, pickedUri, record, book])

  // catalogService answers with catalogue books already (utils/library.js#catalogBook).
  const hits = search.results || []
  const choose = (b) => {
    const held = records ? findBook(records, b.hiveId) : null
    if (held) {
      setPickedUri(held.uri)
      setForm(bookForm(held))
      setFrom(held)
    } else {
      setBook(b)
      setForm(bookForm(null, { pages: b.pages }))
    }
    setTried(false)
  }
  const back = () => {
    setBook(null)
    setPickedUri(null)
    setForm(null)
    setFrom(null)
    setTried(false)
    requestAnimationFrame(() => sheetFocus(fieldRef.current)?.focus())
  }

  const color = colorIdOf(tracker)
  const editing = !!pickedUri
  const searching = !editing && !book

  // ---- the search ----
  if (searching) {
    const rows = hits.map((b) => {
      const held = records ? findBook(records, b.hiveId) : null
      return {
        key: b.hiveId,
        title: b.title,
        subtitle: [catalogBookLine(b), held ? onShelfWords(held) : ''].filter(Boolean).join(' · '),
        leading: <Cover url={b.thumbnail || b.cover} kind="book" />,
        onClick: () => choose(b),
      }
    })
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={W.add}
        initialFocus={fieldRef}
        footer={
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
        }
      >
        <div data-label={color}>
          <CatalogSearch label={W.find} placeholder={W.findHint} query={query} onQuery={setQuery} search={search} rows={rows} none={W.none} fieldRef={fieldRef} />
        </div>
      </ResponsiveSheet>
    )
  }

  // ---- an edit whose record isn't read yet (or is gone) ----
  const value = record?.value || null
  const title = value?.title || book?.title || W.item
  const by = namesText(authorsList(value?.authors || book?.authors))
  if (editing && !record) {
    const gone = entry.status === 'ready'
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={W.item}
        footer={
          <>
            {!gone && entry.status === 'error' && (
              <Button variant="secondary" onClick={() => loadLibrary('books', { force: true })}>
                Try again
              </Button>
            )}
            <Button variant="secondary" onClick={onClose}>
              Close
            </Button>
          </>
        }
      >
        <p className={c.status} role="status">
          {gone ? 'This book isn’t on your shelf any more.' : entry.status === 'offline' ? libraryOfflineWords('books') : entry.status === 'error' ? 'Your shelf didn’t load.' : 'Loading your shelf…'}
        </p>
      </ResponsiveSheet>
    )
  }

  // ---- the form ----
  const f = form || bookForm(record, { pages: book?.pages })
  const set = (patch) => setForm((x) => ({ ...(x || f), ...patch }))
  const problem = bookProblem(f, { today })
  // A new book needs the shelf read first, so it never lands on the shelf twice.
  const shelfWait = !editing && entry.status !== 'ready'
  const blocked = !online ? 'You’re offline. Saving to Bookhive needs a connection.' : shelfWait ? (entry.status === 'error' ? 'Your shelf didn’t load, so this can’t be added yet.' : 'Your shelf is still loading.') : ''
  const save = () => {
    setTried(true)
    if (problem || blocked) return
    if (editing) {
      const prev = from || record
      run([{ op: 'put', collection: BOOKHIVE_BOOK, rkey: rkeyOf(prev.uri), record: bookRecord(prev.value, f, { now: new Date() }), swap: prev.cid }], 'Saved.').then((ok) => ok || setFrom(null))
      return
    }
    // Read meanwhile and already on the shelf: this saves onto that record, never a second one.
    const held = findBook(records, book.hiveId)
    if (held) {
      run([{ op: 'put', collection: BOOKHIVE_BOOK, rkey: rkeyOf(held.uri), record: bookRecord(held.value, f, { now: new Date() }), swap: held.cid }], 'Saved.')
      return
    }
    run(async () => {
      const acct = networkAccount()
      const cover = acct && book?.cover ? await uploadCover(acct.agent, book.cover, { thumbnail: book.thumbnail }) : null
      return [{ op: 'create', collection: BOOKHIVE_BOOK, rkey: generateTid(), record: bookRecord(null, f, { book, now: new Date(), cover }) }]
    }, `${book.title} is on your shelf.`)
  }
  const remove = () => {
    setConfirm(false)
    run([{ op: 'delete', collection: BOOKHIVE_BOOK, rkey: rkeyOf(record.uri), swap: record.cid }], 'Removed from your shelf.')
  }
  const said = (tried && problem) || blocked || error
  const hiveId = value?.hiveId || book?.hiveId

  const footer = (
    <div className={c.footer}>
      {!editing && (
        <Button variant="secondary" onClick={back} disabled={saving}>
          Back
        </Button>
      )}
      {editing && (
        <Button variant="secondary" onClick={() => setConfirm(true)} disabled={saving || needsAccess || !online}>
          Remove
        </Button>
      )}
      {needsAccess ? (
        <AccessButton app="Bookhive" access={access} disabled={!online} />
      ) : (
        <Button full busy={saving} busyLabel="Saving" disabled={!online} aria-describedby={said ? problemId : undefined} onClick={save}>
          {editing ? 'Save' : 'Add to your shelf'}
        </Button>
      )}
    </div>
  )

  return (
    <>
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={title}
        description={by || undefined}
        leading={<Cover did={didOfUri(record?.uri)} blob={value?.cover} url={book?.thumbnail || book?.cover} kind="book" />}
        closeDisabled={saving}
        footer={footer}
      >
        <div className={c.body} data-label={color}>
          <ChipRadioGroup legend="Shelf" value={f.status} onChange={(status) => setForm((x) => setBookStatus(x || f, status, today))} options={STATUS_OPTIONS} />
          {(f.status === 'reading' || f.status === 'finished' || f.status === 'abandoned') && (
            <div className={f.status === 'finished' ? c.pair : undefined}>
              <Field label="Started" note="optional" type="date" max={today} value={f.started} onChange={(e) => set({ started: e.target.value })} />
              {f.status === 'finished' && <Field label="Finished" type="date" max={today} value={f.finished} onChange={(e) => set({ finished: e.target.value })} />}
            </div>
          )}
          {f.status === 'reading' && (
            <div className={c.place}>
              <ChipRadioGroup legend="Keep your place by" value={f.measure} onChange={(measure) => setForm((x) => setBookMeasure(x || f, measure))} options={MEASURE_OPTIONS} />
              {f.measure === 'percent' ? (
                // Steps of 5, and a typed figure kept as typed (37 stays 37).
                <Stepper
                  className={c.percent}
                  label="Percent read"
                  unit="%"
                  value={Number(f.percent) || 0}
                  step={5}
                  decimals={0}
                  min={0}
                  max={100}
                  lessLabel="5 percent less"
                  moreLabel="5 percent more"
                  surface="page"
                  onChange={(n) => set({ percent: String(n) })}
                />
              ) : (
                <div className={c.pair}>
                  <Field label="On page" note="optional" inputMode="numeric" value={f.page} onChange={(e) => set({ page: pageTyped(e.target.value, viewerLocale()) })} />
                  <Field label="Pages" note="optional" inputMode="numeric" value={f.pages} onChange={(e) => set({ pages: pageTyped(e.target.value, viewerLocale()) })} />
                </div>
              )}
            </div>
          )}
          <div className={c.stars}>
            <FieldLabel id={starsId} note="optional">
              Your stars
            </FieldLabel>
            <div className={c.starsRow}>
              <StarRating labelledBy={starsId} value={f.stars} onChange={(stars) => set({ stars })} />
              {f.stars ? (
                <Button variant="text" size="sm" onClick={() => set({ stars: null })} aria-label={`Clear your stars, ${starWords(f.stars)}`}>
                  Clear
                </Button>
              ) : null}
            </div>
          </div>
          <TextArea label="Review" note="optional" rows={3} maxLength={BOOK_REVIEW_MAX} value={f.review} onChange={(e) => set({ review: e.target.value })} />
          <Checkbox label="I own a copy" checked={!!f.owned} onChange={(e) => set({ owned: e.target.checked })} />
          {hiveId && (
            <Button variant="text" size="sm" className={c.headLink} href={`${BOOKHIVE_URL}/books/${encodeURIComponent(hiveId)}`} target="_blank" rel="noopener noreferrer">
              Open in Bookhive
            </Button>
          )}
          {needsAccess && <AccessLine words={W.access} access={access} />}
          {said && (
            <p id={problemId} className={c.problem} role="status">
              {said}
            </p>
          )}
          <PrivacyNote kind="public">{W.kept}</PrivacyNote>
        </div>
      </ResponsiveSheet>
      <ResponsiveSheet
        open={confirm}
        onClose={() => setConfirm(false)}
        title={`Remove ${title} from your shelf?`}
        description="It goes from Bookhive too, with its stars and review."
        footer={
          <>
            <Button variant="secondary" onClick={() => setConfirm(false)}>
              Keep it
            </Button>
            <Button full data-final="" onClick={remove}>
              Remove
            </Button>
          </>
        }
      />
    </>
  )
}
