// A tracker's history (P4.3; data-map §2.3): every entry, newest first, each
// editable (it opens the log sheet on that entry) and deletable (with Undo).
// On the page it is the History section (a list's is its Journal) with "See
// all"; in the board's inspector it is "Recent", read only; at …/history it
// is the whole of it, a page at a time.
import { useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, Menu, Section } from '../../ui'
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
import { hasConnection } from '../../utils/connection.js'
import { historyItems } from '../../utils/trackerPage.js'
import { refusalFor } from '../../utils/trackerPageLog.js'
import { splitAtUri } from '../../utils/permalinks.js'
import EntryImages from './EntryImages.jsx'
import MatchSheet from './game/MatchSheet.jsx'
import Journal from './journal/Journal.jsx'
import s from './Tracker.module.css'

const ACTIONS = { clearDay, deleteTimeEntry, deleteListEntry, deleteRow, deleteGameSession, toggleMilestone, restoreEntry }

/** Open the log sheet on one entry: a number day by its date, anything else by its rkey. */
export function editEntry(tracker, entry) {
  return openOverlay('log', { trackerUri: tracker.uri, date: entry?.value?.date || null, rkey: substrateOf(tracker) === 'number' ? null : entry?.rkey || null, edit: true })
}

// After a row is deleted its menu button is gone with it, so focus moves to
// the row that took its place, else the one before, else the section heading.
function refocusAfterDelete(list, section, index) {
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
  if (typeof requestAnimationFrame === 'function') requestAnimationFrame(go)
  else setTimeout(go, 0)
}

export function HistoryList({ tracker, items, compact = false, editable = true }) {
  const did = splitAtUri(tracker.uri)?.did
  const listRef = useRef(null)
  // A game's match is corrected in its scorecard (game/MatchSheet), not the log sheet.
  const [matchRkey, setMatchRkey] = useState(null)
  const canEdit = editable && !refusalFor(tracker)
  // An auto-tracked tracker's entries are the app's to keep in step with
  // their source (data-map §2.13): no hand edits or deletes; the page's foot
  // says why.
  const canChange = editable && !(substrateOf(tracker) === 'number' && hasConnection(tracker))
  const substrate = substrateOf(tracker)
  const remove = async (entry, index) => {
    const list = listRef.current
    const section = list?.closest('section')
    // Toast (with Undo) only when the entry is really gone: the store
    // refuses some deletes quietly.
    const toast = (...args) => {
      if (entriesFor(tracker.uri).some((e) => e.rkey === entry.rkey)) return
      pushToast(...args)
    }
    await deleteEntry(tracker, entry, { actions: ACTIONS, toast })
    refocusAfterDelete(list, section, index)
  }
  return (
    <>
      <ul role="list" className={s.history} ref={listRef}>
        {items.map((it, index) => (
          <li key={it.id} className={s.item}>
            <span className={s.when}>
              <span>{it.day}</span>
              {it.time && <span className={s.whenTime}>{it.time}</span>}
            </span>
            <span className={s.what}>
              {it.title && <span className={s.entryTitle}>{it.title}</span>}
              {it.reading && <span className={s.reading}>{it.reading}</span>}
              {it.text && <span className={s.text}>{compact && it.text.length > 120 ? `${it.text.slice(0, 119)}…` : it.text}</span>}
              {it.flag && <span className={s.flag}>{it.flag}</span>}
              {!compact && it.images.length > 0 && <EntryImages did={did} images={it.images} />}
            </span>
            {!compact && canChange && (
              <Menu
                className={s.itemMenu}
                label={`Change the entry from ${it.day}`}
                items={[
                  ...(canEdit ? [{ label: 'Edit', onSelect: () => (substrate === 'game' ? setMatchRkey(it.entry?.rkey || null) : editEntry(tracker, it.entry)) }] : []),
                  { label: 'Delete', onSelect: () => remove(it.entry, index) },
                ]}
              />
            )}
          </li>
        ))}
      </ul>
      {substrate === 'game' && !compact && <MatchSheet tracker={tracker} rkey={matchRkey} onClose={() => setMatchRkey(null)} />}
    </>
  )
}

/**
 * The History section of a tracker's page (or "Recent" in the inspector, or
 * "Journal" for a list).
 */
export default function History({ tracker, entries, now, compact = false, headingLevel = 2, limit }) {
  // A list's history is its journal: day headings, titles and photos (journal/Journal.jsx).
  if (!compact && substrateOf(tracker) === 'list') return <Journal tracker={tracker} entries={entries} now={now} headingLevel={headingLevel} />
  const max = limit ?? (compact ? 3 : 10)
  const all = historyItems(tracker, entries, { now })
  const items = all.slice(0, max)
  const list = substrateOf(tracker) === 'list'
  const title = compact ? 'Recent' : list ? 'Journal' : 'History'
  const more = all.length > items.length
  return (
    <Section
      title={title}
      headingLevel={headingLevel}
      action={more ? { label: 'See all', href: trackerHistoryPath(tracker.uri), linkAs: Link } : undefined}
    >
      {items.length ? (
        <HistoryList tracker={tracker} items={items} compact={compact} />
      ) : (
        <p className={s.note}>{list ? 'Nothing written yet.' : 'Nothing logged yet.'}</p>
      )}
    </Section>
  )
}

/** The whole history, a page at a time (…/history). */
export function FullHistory({ tracker, entries, now, headingLevel = 2 }) {
  const [shown, setShown] = useState(50)
  if (substrateOf(tracker) === 'list') return <Journal tracker={tracker} entries={entries} now={now} headingLevel={headingLevel} full />
  const all = historyItems(tracker, entries, { now })
  const items = all.slice(0, shown)
  return (
    <Section title={`${all.length} ${all.length === 1 ? 'entry' : 'entries'}`} headingLevel={headingLevel}>
      {items.length ? <HistoryList tracker={tracker} items={items} /> : <p className={s.note}>Nothing logged yet.</p>}
      {all.length > shown && (
        <Button variant="secondary" size="sm" className={s.more} onClick={() => setShown((n) => n + 50)}>
          Show older entries
        </Button>
      )}
    </Section>
  )
}
