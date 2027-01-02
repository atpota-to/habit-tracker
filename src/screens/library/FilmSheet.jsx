// A film in your Popfeed diary (D-31, P10.3): Log a film finds one (Wikidata,
// by title: the ids Popfeed matches a film by), then the form; a diary entry
// opens the form on its log, and a film on your watchlist opens it on Want to
// watch.
// The form: watched or want to watch (a new one only); the day you watched
// it, your stars in halves, a review and its spoilers, whether you'd seen it
// before, and for a film on your watchlist whether logging it takes it off.
// Save writes every record Popfeed keeps for that (utils/library.js#planFilmSave:
// the review, the log, the Watched Movies item, the watchlist's item moved
// or deleted), straight to your repo, each naming the version it replaces; a
// failure part way takes back what it made. Delete takes the entry from the
// diary, after a confirm. Network only. One privacy sentence: the diary is
// public.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Button, Checkbox, ChipRadioGroup, DayPicker, FieldLabel, PrivacyNote, ResponsiveSheet, StarRating, TextArea } from '../../ui'
import { useCatalogSearch } from '../../hooks/useCatalogSearch.js'
import { useLibrarySheet } from '../../hooks/useLibrarySheet.js'
import { useMinute } from '../../hooks/useMinute.js'
import { loadLibrary } from '../../state/libraryStore.js'
import { networkAccount } from '../../state/trackerStore.js'
import { sheetFocus } from '../../utils/mobileAutofocus.js'
import { generateTid } from '../../utils/tid.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import {
  FILM_REVIEW_MAX,
  LIBRARY_WORDS,
  POPFEED,
  catalogFilmLine,
  dayOf,
  filmForm,
  filmFromRecord,
  filmProblem,
  libraryOfflineWords,
  planFilmDelete,
  planFilmSave,
  planUnwatchlist,
  reviewFor,
  sameWork,
  starWords,
  watchlistItemFor,
} from '../../utils/library.js'
import Cover, { didOfUri } from './Cover.jsx'
import { AccessButton, AccessLine } from './LibraryAccess.jsx'
import { CatalogSearch } from './LibrarySheet.jsx'
import c from './Library.module.css'

const W = LIBRARY_WORDS.films
const STATUS_OPTIONS = [
  { value: 'watched', label: 'Watched' },
  { value: 'watchlist', label: 'Want to watch' },
]

const yesterdayOf = (now) => dayOf(new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1))
/** DayPicker's choice for a day. */
function dayChoice(day, now) {
  if (day === dayOf(now)) return 'today'
  if (day === yesterdayOf(now)) return 'yesterday'
  return 'pick'
}

export default function FilmSheet({ open, onClose, trackerUri, uri = null, film: given = null }) {
  const now = useMinute()
  const today = dayOf(now)
  const [query, setQuery] = useState('')
  const [film, setFilm] = useState(given) // the work, for a new entry
  const [form, setForm] = useState(null)
  // The log and the review the form was made from: the versions a save
  // replaces, whatever a read landing behind it brings (BookSheet.jsx says why).
  const [from, setFrom] = useState(null)
  const [pick, setPick] = useState(null) // DayPicker's choice, once touched
  const [tried, setTried] = useState(false)
  const [confirm, setConfirm] = useState(false)
  const fieldRef = useRef(null)
  const problemId = useId()
  const starsId = useId()
  // Goes on under the form, so Back has the results it was opened from. An edit has no query.
  const search = useCatalogSearch('films', query)
  const sheet = useLibrarySheet(trackerUri, { uri, onClose, dirty: !!form })
  const { entry, online, access, needsAccess, saving, error, run, tracker } = sheet
  const r = entry.records || {}
  const logs = r[POPFEED.log] || null
  const log = useMemo(() => (uri && logs ? logs.find((l) => l.uri === uri) || null : null), [uri, logs])
  const review = useMemo(() => (log ? reviewFor(log, r[POPFEED.review] || []) : null), [log, r])
  const onWatchlist = film && entry.status === 'ready' ? !!watchlistItemFor(r[POPFEED.listItem], r[POPFEED.list], film) : false

  // The form starts from the log once it is read (an edit), or for the film
  // chosen: one opened from Want to watch starts there, one searched for is
  // being logged.
  const fresh = filmForm({ onWatchlist: !!given, today })
  useEffect(() => {
    if (form) return
    if (uri && log) {
      setForm(filmForm({ log, review, today }))
      setFrom({ log, review })
    } else if (!uri && film) setForm(filmForm({ onWatchlist: !!given, today }))
  }, [form, uri, log, review, film, given, today])

  // catalogService answers with catalogue films already (utils/library.js#catalogFilm).
  const hits = search.results || []
  const choose = (f) => {
    setFilm(f)
    setForm(filmForm({ today }))
    setTried(false)
  }
  const back = () => {
    setFilm(null)
    setForm(null)
    setPick(null)
    setTried(false)
    requestAnimationFrame(() => sheetFocus(fieldRef.current)?.focus())
  }
  const color = colorIdOf(tracker)
  const editing = !!uri

  // ---- the search ----
  if (!editing && !film) {
    const items = r[POPFEED.listItem] || []
    const lists = r[POPFEED.list] || []
    const rows = hits.map((f) => {
      const seen = (logs || []).some((l) => l.value?.creativeWorkType === 'movie' && sameWork(l.value, f))
      const queued = entry.status === 'ready' && watchlistItemFor(items, lists, f)
      return {
        key: f.tmdbId,
        title: f.title,
        subtitle: [catalogFilmLine(f), seen ? 'In your diary' : queued ? 'On your watchlist' : ''].filter(Boolean).join(' · '),
        leading: <Cover kind="film" />,
        onClick: () => choose(f),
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

  // ---- an edit whose log isn't read yet (or is gone) ----
  if (editing && !log) {
    const gone = entry.status === 'ready'
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={W.item}
        footer={
          <>
            {entry.status === 'error' && (
              <Button variant="secondary" onClick={() => loadLibrary('films', { force: true })}>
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
          {gone ? 'This entry isn’t in your diary any more.' : entry.status === 'offline' ? libraryOfflineWords('films') : entry.status === 'error' ? 'Your diary didn’t load.' : 'Loading your diary…'}
        </p>
      </ResponsiveSheet>
    )
  }

  // ---- the form ----
  const work = editing ? filmFromRecord(log.value) : film
  const f = form || fresh
  const set = (patch) => setForm((x) => ({ ...(x || f), ...patch }))
  const problem = filmProblem(f, { today })
  const watched = f.status === 'watched'
  // A new one needs your lists read first, so no list or item is made twice.
  const listsWait = !editing && entry.status !== 'ready'
  const blocked = !online ? 'You’re offline. Saving to Popfeed needs a connection.' : listsWait ? (entry.status === 'error' ? 'Your diary didn’t load, so this can’t be saved yet.' : 'Your diary is still loading.') : ''
  const state = () => ({ did: networkAccount()?.did, logs: r[POPFEED.log] || [], reviews: r[POPFEED.review] || [], items: r[POPFEED.listItem] || [], lists: r[POPFEED.list] || [] })
  // Already on the watchlist: nothing to add; it can come off.
  const queuedOnly = !editing && !watched && onWatchlist
  const save = () => {
    setTried(true)
    if (problem || blocked || queuedOnly) return
    const st = state()
    if (!st.did) return
    if (editing) {
      const prev = from || { log, review }
      const ops = planFilmSave({ ...st, reviews: prev.review ? [prev.review] : [] }, f, work, { log: prev.log, now: new Date(), tid: generateTid })
      run(ops, 'Saved.').then((ok) => ok || setFrom(null))
      return
    }
    run(planFilmSave(st, f, work, { now: new Date(), tid: generateTid }), watched ? `${work.title} is in your diary.` : `${work.title} is on your watchlist.`)
  }
  const unwatchlist = () => {
    const st = state()
    if (!st.did || blocked) return
    run(planUnwatchlist(st, work), `${work.title} is off your watchlist.`)
  }
  const remove = () => {
    setConfirm(false)
    const st = state()
    if (!st.did) return
    run(planFilmDelete(st, log), 'Deleted from your diary.')
  }
  const said = (tried && problem) || blocked || error
  const dayPick = pick || dayChoice(f.day, now)
  const setDay = (choice) => {
    setPick(choice)
    if (choice === 'today') set({ day: today })
    else if (choice === 'yesterday') set({ day: yesterdayOf(now) })
  }

  const footer = (
    <div className={c.footer}>
      {!editing && !given && (
        <Button variant="secondary" onClick={back} disabled={saving}>
          Back
        </Button>
      )}
      {editing && (
        <Button variant="secondary" onClick={() => setConfirm(true)} disabled={saving || needsAccess || !online}>
          Delete
        </Button>
      )}
      {needsAccess ? (
        <AccessButton app="Popfeed" access={access} disabled={!online} />
      ) : queuedOnly ? (
        <Button full busy={saving} busyLabel="Saving" disabled={!!blocked} onClick={unwatchlist}>
          Take it off your watchlist
        </Button>
      ) : (
        <Button full busy={saving} busyLabel="Saving" disabled={!online} aria-describedby={said ? problemId : undefined} onClick={save}>
          {editing ? 'Save' : watched ? 'Log it' : 'Add to your watchlist'}
        </Button>
      )}
    </div>
  )

  return (
    <>
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={work.title}
        description={catalogFilmLine(work) || undefined}
        leading={<Cover did={didOfUri(log?.uri)} blob={log?.value?.poster} kind="film" />}
        closeDisabled={saving}
        footer={footer}
      >
        <div className={c.body} data-label={color}>
          {!editing && <ChipRadioGroup legend="Watched or want to watch" hideLegend value={f.status} onChange={(status) => set({ status })} options={STATUS_OPTIONS} />}
          {queuedOnly && (
            <p className={c.status} role="status">
              It’s on your watchlist.
            </p>
          )}
          {watched && (
            <>
              <DayPicker
                legend="The day you watched it"
                day={dayPick}
                onDay={setDay}
                date={f.day}
                onDate={(day) => set({ day })}
                max={today}
                labels={{ field: 'The day you watched it' }}
              />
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
              <TextArea label="Review" note="optional" rows={3} maxLength={FILM_REVIEW_MAX} value={f.review} onChange={(e) => set({ review: e.target.value })} />
              <div className={c.checks}>
                {String(f.review || '').trim() && <Checkbox label="It has spoilers" checked={!!f.spoilers} onChange={(e) => set({ spoilers: e.target.checked })} />}
                <Checkbox label="I’d seen it before" checked={!!f.revisit} onChange={(e) => set({ revisit: e.target.checked })} />
                {!editing && onWatchlist && <Checkbox label="Take it off your watchlist" checked={f.unwatchlist !== false} onChange={(e) => set({ unwatchlist: e.target.checked })} />}
              </div>
            </>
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
        title={`Delete ${work.title} from your diary?`}
        description="It goes from Popfeed too, with its stars and review."
        footer={
          <>
            <Button variant="secondary" onClick={() => setConfirm(false)}>
              Keep it
            </Button>
            <Button full data-final="" onClick={remove}>
              Delete
            </Button>
          </>
        }
      />
    </>
  )
}
