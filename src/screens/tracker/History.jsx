// A tracker's history (P4.3; data-map §2.3): every entry, newest first, each
// editable (it opens the log sheet on that entry) and deletable (with Undo;
// a row with photos asks first and has none, journal/DeletePhotosSheet.jsx),
// and a public one shared by its own link (P19.7), a day a connected tracker
// counted too.
// On the page it is the History section (a list's is its Journal) with "See
// all"; in the board's inspector it is "Recent", read only; at …/history it
// is the whole of it, a page at a time.
//
// A form's private columns (P8.3, D-26): the owner's rows are joined with
// their private parts, so they read whole. Until this session has read the
// parts (none read, no row carrying one), or where they can't be read on
// this device, the rows hold only their public values, so one line under
// the head says which columns are kept in your private space and why they
// aren't shown ("Heart rate is kept in your private space, which isn’t
// available here."), never rows that read as if nothing was logged there
// (architecture rule 9; hooks/usePrivateInputLocks.js#usePrivatePartsHold).
// On the page the line is left to a metric tile that reads a private
// column, which says it already (one fact, one place). A workout's row
// reads as one line (trackerPage.js#historyItems, workout.js#rowFigure:
// "10.2 km · 52:10 · 5:07 /km"), breaking only between its parts, and a row
// that carries a route (P8.6) draws it small under the line (the owner's: a
// private one from its part), on the page and at …/history, never in the
// inspector.
import { useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, DotLine, hasDots, Menu, Section } from '../../ui'
import {
  clearDay,
  deleteGameSession,
  deleteListEntry,
  deleteRow,
  deleteTimeEntry,
  entriesFor,
  restoreEntry,
  toggleMilestone,
} from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { openOverlay } from '../../app/overlays.js'
import { trackerHistoryPath } from '../../app/nav.js'
import { substrateOf } from '../../constants/kinds.js'
import { deleteEntry } from '../../utils/entryActions.js'
import { photosOf } from '../../utils/journal.js'
import { hasConnection } from '../../utils/connection.js'
import { historyItems, listWords, privateHistoryNote } from '../../utils/trackerPage.js'
import { metricReadsPrivate } from '../../utils/fieldPrivacy.js'
import { isBrokenMetric, metricsOf } from '../../utils/trackerMetrics.js'
import { usePrivatePartsHold } from '../../hooks/usePrivateInputLocks.js'
import { useReader } from '../../hooks/useReader.js'
import { refusalFor } from '../../utils/trackerPageLog.js'
import { countWords, isWorkout, sportOf } from '../../utils/workout.js'
import { splitAtUri } from '../../utils/permalinks.js'
import EntryImages from './EntryImages.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import RouteFigure from '../shared/RouteFigure.jsx'
import { shareEntryItem } from '../shared/shareItems.jsx'
import { focusRowAt } from './focusRow.js'
import MatchSheet from './game/MatchSheet.jsx'
import DeletePhotosSheet from './journal/DeletePhotosSheet.jsx'
import Journal from './journal/Journal.jsx'
import s from './Tracker.module.css'

const ACTIONS = { clearDay, deleteTimeEntry, deleteListEntry, deleteRow, deleteGameSession, toggleMilestone, restoreEntry }

// A reading of parts ("10.2 km · 52:10 · 5:07 /km", "37m · Fiction · 5:30
// to 6:07 PM") breaks between its parts, never inside one, so a pace's "/km"
// or a session's second hour never stands alone, and no dot hangs at a
// line's end (ui/DotLine; a part wider than the line still wraps).

// The line under History's head while a form's private values aren't in
// its rows is utils/trackerPage.js#privateHistoryNote (check-trackers).

/** Open the log sheet on one entry: a number day by its date, anything else by its rkey. */
export function editEntry(tracker, entry) {
  return openOverlay('log', { trackerUri: tracker.uri, date: entry?.value?.date || null, rkey: substrateOf(tracker) === 'number' ? null : entry?.rkey || null, edit: true })
}

// After a row is deleted its menu button is gone with it, so focus moves to
// the row that took its place, else the one before, else the section heading.
// After the photos question, `wait` lets the closing sheet hand focus back
// first (to the ⋯ that went with the row).
function refocusAfterDelete(list, section, index, wait = false) {
  const go = () => {
    const rows = list?.isConnected ? list.querySelectorAll(':scope > li') : []
    const row = rows[index] || rows[index - 1]
    const button = row?.querySelector('button[aria-haspopup="menu"]')
    if (button) return button.focus()
    const heading = section?.isConnected ? section.querySelector('h2, h3') : null
    if (heading) {
      heading.setAttribute('tabindex', '-1')
      heading.focus()
    }
  }
  if (wait) setTimeout(go, 60)
  else if (typeof requestAnimationFrame === 'function') requestAnimationFrame(go)
  else setTimeout(go, 0)
}

export function HistoryList({ tracker, items, compact = false, editable = true }) {
  const did = splitAtUri(tracker.uri)?.did
  const { session } = useAuth()
  const listRef = useRef(null)
  // A game's match is corrected in its scorecard (game/MatchSheet), not the log sheet.
  const [matchRkey, setMatchRkey] = useState(null)
  // The row with photos waiting on "Delete it?" (kept after close for the
  // exit), and the answer deleteEntry is waiting for.
  const [ask, setAsk] = useState({ open: false, item: null })
  const answer = useRef(null)
  const settle = (yes) => {
    const resolve = answer.current
    answer.current = null
    setAsk((a) => ({ ...a, open: false }))
    resolve?.(yes)
  }
  const canEdit = editable && !refusalFor(tracker)
  // An auto-tracked tracker's entries are the app's to keep in step with
  // their source (data-map §2.13): no hand edits or deletes; the page's foot
  // says why.
  const canChange = editable && !(substrateOf(tracker) === 'number' && hasConnection(tracker))
  const substrate = substrateOf(tracker)
  const remove = async (it, index) => {
    const entry = it.entry
    const list = listRef.current
    const section = list?.closest('section')
    // Toast (with Undo) only when the entry is really gone: the store
    // refuses some deletes quietly.
    const toast = (...args) => {
      if (entriesFor(tracker.uri).some((e) => e.rkey === entry.rkey)) return
      pushToast(...args)
    }
    // Photos can't come back after the delete reaches the PDS: ask first.
    let asked = false
    const confirm = () => {
      asked = true
      answer.current?.(false)
      return new Promise((resolve) => {
        answer.current = resolve
        setAsk({ open: true, item: { title: it.title, photos: photosOf(entry) } })
      })
    }
    const done = await deleteEntry(tracker, entry, { actions: ACTIONS, toast, confirm })
    if (done) refocusAfterDelete(list, section, index, asked)
  }
  return (
    <>
      <ul role="list" className={s.history} ref={listRef}>
        {items.map((it, index) => {
          const share = !compact && editable ? shareEntryItem(tracker, it.entry, { session }) : null
          const from = [it.day, it.at].filter(Boolean).join(', ')
          return (
            <li key={it.id} className={s.item}>
              <span className={s.when}>
                <span>{it.day}</span>
                {it.time && <span className={s.whenTime}>{it.time}</span>}
              </span>
              <span className={s.what}>
                {it.title && <span className={s.entryTitle}>{it.title}</span>}
                {it.reading && <span className={s.reading}>{hasDots(it.reading) ? <DotLine text={it.reading} /> : it.reading}</span>}
                {!compact && it.route && <RouteFigure size="sm" tone="surface" tracker={tracker} polyline={it.route.polyline} label={it.route.label} className={s.itemRoute} />}
                {it.text && <span className={s.text}>{compact && it.text.length > 120 ? `${it.text.slice(0, 119)}…` : it.text}</span>}
                {it.flag && <span className={s.flag}>{it.flag}</span>}
                {!compact && it.images.length > 0 && <EntryImages did={did} space={tracker.space || null} images={it.images} />}
              </span>
              {!compact && (canChange || share) && (
                <Menu
                  className={s.itemMenu}
                  label={canChange ? `Change ${share ? 'or share ' : ''}the entry from ${from}` : `Share the entry from ${from}`}
                  items={[
                    ...(canChange && canEdit ? [{ label: 'Edit', onSelect: () => (substrate === 'game' ? setMatchRkey(it.entry?.rkey || null) : editEntry(tracker, it.entry)) }] : []),
                    ...(share ? [share] : []),
                    ...(canChange ? [{ label: 'Delete', onSelect: () => remove(it, index) }] : []),
                  ]}
                />
              )}
            </li>
          )
        })}
      </ul>
      {substrate === 'game' && !compact && <MatchSheet tracker={tracker} rkey={matchRkey} onClose={() => setMatchRkey(null)} />}
      {!compact && canChange && <DeletePhotosSheet open={ask.open} item={ask.item} onClose={() => settle(false)} onConfirm={() => settle(true)} />}
    </>
  )
}

/**
 * The newest `limit` lines of a history, and how many entries it has in all
 * (the ones with a date, as historyItems counts them). Putting a row into
 * words is what costs, so only the rows drawn are, and again only when the
 * entries, the minute or the one reading them (their units, whose pins they
 * read, their locale) change. None at 0, for a list (its journal draws them).
 */
function useHistory(tracker, entries, now, limit) {
  const reader = useReader()
  const items = useMemo(() => (limit ? historyItems(tracker, entries, { now, limit }) : []), [tracker, entries, now, limit, reader])
  const total = useMemo(() => entries.reduce((n, e) => (e?.value?.date ? n + 1 : n), 0), [entries])
  return { items, total }
}

/**
 * The History section of a tracker's page (or "Recent" in the inspector, or
 * "Journal" for a list).
 */
export default function History({ tracker, entries, now, compact = false, headingLevel = 2, limit }) {
  const partsHold = usePrivatePartsHold(tracker, entries)
  const list = substrateOf(tracker) === 'list'
  const journal = list && !compact
  const { items, total } = useHistory(tracker, entries, now, journal ? 0 : (limit ?? (compact ? 3 : 10)))
  // A list's history is its journal: day headings, titles and photos (journal/Journal.jsx).
  if (journal) return <Journal tracker={tracker} entries={entries} now={now} headingLevel={headingLevel} />
  const title = compact ? 'Recent' : list ? 'Journal' : 'History'
  const more = total > items.length
  // A metric tile reading a private column already says why (MetricTiles; a broken one draws no tile).
  const tileSays = metricsOf(tracker).some((m) => metricReadsPrivate(tracker, m) && !isBrokenMetric(tracker, m))
  const held = items.length > 0 && !tileSays ? privateHistoryNote(tracker, partsHold) : null
  return (
    <Section
      title={title}
      headingLevel={headingLevel}
      action={more ? { label: 'See all', href: trackerHistoryPath(tracker.uri), linkAs: Link } : undefined}
    >
      {held && <p className={s.note}>{held}</p>}
      {items.length ? (
        <HistoryList tracker={tracker} items={items} compact={compact} />
      ) : (
        <p className={s.note}>{list ? (listWords(tracker).one === 'pick' ? 'Nothing picked yet.' : 'Nothing written yet.') : 'Nothing logged yet.'}</p>
      )}
    </Section>
  )
}

/** The whole history, a page at a time (…/history). */
export function FullHistory({ tracker, entries, now, headingLevel = 2 }) {
  const [shown, setShown] = useState(50)
  const wrapRef = useRef(null)
  const partsHold = usePrivatePartsHold(tracker, entries)
  const journal = substrateOf(tracker) === 'list'
  const { items, total } = useHistory(tracker, entries, now, journal ? 0 : shown)
  if (journal) return <Journal tracker={tracker} entries={entries} now={now} headingLevel={headingLevel} full />
  const more = () => {
    setShown((n) => n + 50)
    focusRowAt(() => [...(wrapRef.current?.querySelectorAll(':scope > ul > li') || [])], shown)
  }
  // No entries: the line alone (the page's title is History), not "0 entries" over it.
  if (!total) return <p className={s.note}>Nothing logged yet.</p>
  const held = privateHistoryNote(tracker, partsHold)
  // A workout counts in its sport's nouns ("11 runs").
  const title = isWorkout(tracker) ? countWords(total, sportOf(tracker)) : `${total} ${total === 1 ? 'entry' : 'entries'}`
  return (
    <Section title={title} headingLevel={headingLevel}>
      {held && <p className={s.note}>{held}</p>}
      <div ref={wrapRef}>
        <HistoryList tracker={tracker} items={items} />
      </div>
      {total > shown && (
        <Button variant="secondary" size="sm" className={s.more} onClick={more}>
          Show older entries
        </Button>
      )}
    </Section>
  )
}
