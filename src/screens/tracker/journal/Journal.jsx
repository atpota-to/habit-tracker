// A list tracker's journal on its page (plan P6.7; data-map §2.9, §6.6): the
// entries newest first under day headings, each with its time, its word (a
// "pick a word" list), its title, its words and its photos. A photo opens the
// viewer; each entry can be edited (the log sheet, on that entry) or deleted
// with Undo, and a public one shared by its own link (P19.7). An entry with
// photos asks first and has no Undo: the PDS lets go of the photos with the
// record, so putting the old record back would fail.
// An archived tracker's entries can still be deleted, not edited. 25 at a
// time, then "Show older entries".
//
// The tracker page's History section hands a list tracker here
// (History.jsx); …/history draws it whole.
import { useId, useRef, useState } from 'react'
import { Button, Chip, Menu, Section } from '../../../ui'
import { deleteListEntry, entriesFor, restoreEntry } from '../../../state/trackerStore.js'
import { listWords } from '../../../utils/trackerPage.js'
import { pushToast } from '../../../state/toastStore.js'
import { openOverlay } from '../../../app/overlays.js'
import { useAuth } from '../../../hooks/useAuth.js'
import { usePhotoUrl } from '../../../hooks/useJournalPhotos.js'
import { deleteEntry, deletedWords } from '../../../utils/entryActions.js'
import { JOURNAL_PAGE, journalDays, photoLabel, photoName } from '../../../utils/journal.js'
import { refusalFor } from '../../../utils/trackerPageLog.js'
import { splitAtUri } from '../../../utils/permalinks.js'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
import { shareEntryItem } from '../../shared/shareItems.jsx'
import DeletePhotosSheet from './DeletePhotosSheet.jsx'
import { focusRowAt } from '../focusRow.js'
import PhotoViewer from './PhotoViewer.jsx'
import s from './Journal.module.css'

const ACTIONS = { deleteListEntry, restoreEntry }

/** One photo in an entry: a button that opens the viewer, the picture lazy, its words standing in until it loads. */
function Thumb({ did, space, img, index, count, entryName, onOpen }) {
  const { src, fail } = usePhotoUrl(did, img, space)
  const alt = String(img?.alt || '').trim()
  return (
    <li className={s.thumb}>
      <button
        type="button"
        className={s.thumbButton}
        data-loaded={src ? '' : undefined}
        onClick={() => onOpen(index)}
        aria-label={`Open ${photoLabel(index, count).toLowerCase()} in ${entryName}: ${photoName(img, index, count)}`}
      >
        {src ? <img src={src} alt="" loading="lazy" decoding="async" onError={fail} /> : <span className={s.thumbWords}>{alt || photoLabel(index, count)}</span>}
      </button>
    </li>
  )
}

function Entry({ tracker, item, did, session, headingLevel, canEdit, canDelete, onEdit, onDelete, onPhoto }) {
  const share = canDelete ? shareEntryItem(tracker, item.entry, { session }) : null
  const actions = [
    canEdit && { label: 'Edit', onSelect: () => onEdit(item) },
    share,
    canDelete && { label: 'Delete', onSelect: () => onDelete(item), separated: canEdit || !!share },
  ].filter(Boolean)
  const count = item.photos.length
  const Title = `h${Math.min(6, headingLevel + 2)}`
  return (
    <li className={s.entry} data-rkey={item.rkey || undefined}>
      <div className={s.entryHead}>
        <span className={s.time}>{item.time}</span>
        {item.choice && (
          <Chip size="sm" color={colorIdOf(tracker)} className={s.choice}>
            {item.choice}
          </Chip>
        )}
        {actions.length > 0 && <Menu className={s.menu} label={`${canEdit ? `Change${share ? ' or share' : ''}` : 'More for'} ${item.name}`} items={actions} />}
      </div>
      {item.title && <Title className={s.title}>{item.title}</Title>}
      {item.text && <p className={s.text}>{item.text}</p>}
      {count > 0 && (
        <ul role="list" className={s.thumbs} data-count={count} aria-label={count === 1 ? 'Photo' : `${count} photos`}>
          {item.photos.map((img, i) => (
            <Thumb key={i} did={did} space={tracker.space || null} img={img} index={i} count={count} entryName={item.name} onOpen={(at) => onPhoto(item, at)} />
          ))}
        </ul>
      )}
    </li>
  )
}

/**
 * @param {{ tracker, entries, now, headingLevel?: 2|3, full?: boolean, editable?: boolean }} props
 *   `full` is the …/history page: the count as the heading and a bigger page.
 */
export default function Journal({ tracker, entries = [], now = new Date(), headingLevel = 2, full = false, editable = true }) {
  const [shown, setShown] = useState(full ? JOURNAL_PAGE * 2 : JOURNAL_PAGE)
  const [viewer, setViewer] = useState(null) // { rkey, index }
  // The entry with photos waiting on "Delete it?" (kept after close for the exit).
  const [confirm, setConfirm] = useState({ open: false, item: null })
  const [deleting, setDeleting] = useState(false)
  const listRef = useRef(null)
  const baseId = useId()
  const did = splitAtUri(tracker.uri)?.did
  const { session } = useAuth()
  const j = journalDays(entries, { now, limit: shown })
  // An archived tracker takes no edits, but its entries can still be deleted
  // (as History lets every other tracker's).
  const canEdit = editable && !refusalFor(tracker)
  const canDelete = editable
  const name = tracker.value?.name || 'this tracker'

  const edit = (item) => openOverlay('log', { trackerUri: tracker.uri, date: item.date || null, rkey: item.rkey, edit: true })

  // After a delete the entry's menu button is gone with it: focus moves to the
  // entry that took its place, else the one before, else the heading.
  const rowsIn = (root) => [...(root?.isConnected ? root.querySelectorAll('li[data-rkey]') : [])]
  const refocus = (root, at) => {
    const go = () => {
      const rows = rowsIn(root)
      const row = rows[at] || rows[at - 1]
      const button = row?.querySelector('button[aria-haspopup="menu"]')
      if (button) return button.focus()
      const heading = document.getElementById(`${baseId}-head`) || document.getElementById('main')
      if (heading) {
        if (!heading.hasAttribute('tabindex')) heading.setAttribute('tabindex', '-1')
        heading.focus()
      }
    }
    if (typeof requestAnimationFrame === 'function') requestAnimationFrame(go)
    else setTimeout(go, 0)
  }

  const remove = async (item) => {
    // Photos can't come back after the delete reaches the PDS: ask first.
    if (item.photos.length) {
      setConfirm({ open: true, item })
      return
    }
    const root = listRef.current
    const at = rowsIn(root).findIndex((li) => li.getAttribute('data-rkey') === item.rkey)
    const toast = (...args) => {
      // The store refuses some deletes quietly: say so only when it is gone.
      if (entriesFor(tracker.uri).some((e) => e.rkey === item.rkey)) return
      pushToast(...args)
    }
    await deleteEntry(tracker, item.entry, { actions: ACTIONS, toast })
    refocus(root, Math.max(0, at))
  }

  const closeConfirm = () => setConfirm((c) => ({ ...c, open: false }))
  const removeWithPhotos = async () => {
    const item = confirm.item
    if (!item || deleting) return
    const root = listRef.current
    const at = rowsIn(root).findIndex((li) => li.getAttribute('data-rkey') === item.rkey)
    setDeleting(true)
    try {
      await deleteListEntry(tracker, item.entry)
      closeConfirm()
      if (!entriesFor(tracker.uri).some((e) => e.rkey === item.rkey)) pushToast(deletedWords(item.photos.length), 'info')
      // The sheet hands focus back to the ⋯ that opened it, which went with
      // the entry; once it has tried, move on to the entry in its place.
      setTimeout(() => refocus(root, Math.max(0, at)), 60)
    } finally {
      setDeleting(false)
    }
  }

  const open = viewer ? j.days.flatMap((d) => d.items).find((it) => it.rkey === viewer.rkey) : null
  const dayOf = (item) => j.days.find((d) => d.date === item.date)?.heading || ''

  // Its entries in the words its page uses: notes, a journal's entries, picks (trackerPage.listWords).
  const w = listWords(tracker)
  const counted = `${j.total} ${j.total === 1 ? w.one : w.many}`
  const title = full ? counted : 'Journal'
  return (
    <Section id={`${baseId}-head`} title={title} headingLevel={headingLevel} meta={!full && j.total ? counted : undefined}>
      {j.days.length ? (
        <div className={s.days} ref={listRef}>
          {j.days.map((day) => {
            const Day = `h${Math.min(6, headingLevel + 1)}`
            // Not labelled, so a day is no landmark of its own (a region a
            // day crowds the landmarks list); its heading leads it.
            return (
              <section key={day.date} className={s.day}>
                <Day className={s.dayHead}>
                  {day.heading}
                </Day>
                <ul role="list" className={s.entries}>
                  {day.items.map((item) => (
                    <Entry
                      key={item.id}
                      tracker={tracker}
                      item={item}
                      did={did}
                      session={session}
                      headingLevel={headingLevel}
                      canEdit={canEdit}
                      canDelete={canDelete}
                      onEdit={edit}
                      onDelete={remove}
                      onPhoto={(it, index) => setViewer({ rkey: it.rkey, index })}
                    />
                  ))}
                </ul>
              </section>
            )
          })}
        </div>
      ) : (
        <p className={s.empty}>{`Nothing ${w.one === 'pick' ? 'picked' : 'written'} in ${name} yet.`}</p>
      )}
      {j.more && (
        <Button
          variant="secondary"
          size="sm"
          className={s.more}
          onClick={() => {
            // The first older entry takes focus, so the last page's click doesn't drop it.
            const at = rowsIn(listRef.current).length
            setShown((n) => n + JOURNAL_PAGE)
            focusRowAt(() => rowsIn(listRef.current), at)
          }}
        >
          {`Show older ${w.many}`}
        </Button>
      )}
      <PhotoViewer
        open={!!open}
        onClose={() => setViewer(null)}
        did={did}
        space={tracker.space || null}
        photos={open?.photos || []}
        index={viewer?.index || 0}
        onIndex={(index) => setViewer((v) => (v ? { ...v, index } : v))}
        when={open ? [dayOf(open), open.time].filter(Boolean).join(', ') : ''}
      />
      <DeletePhotosSheet open={confirm.open} item={confirm.item} onClose={closeConfirm} onConfirm={removeWithPhotos} busy={deleting} />
    </Section>
  )
}
