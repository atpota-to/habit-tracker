// Folders on the Trackers list (D-13: a second grouping, with no screen of
// its own, data-map §2.6). Grouped by folder, the list is where folders are
// made and changed:
//
//   NewFolderButton   "New folder", in the tools row on desktop and at the
//                     list's end on a phone
//   FolderMenu        the ⋯ on a folder's heading: Edit folder, Delete folder
//                     (its trackers stay)
//   FolderSheet       a folder's name, which trackers it holds (a checkbox
//                     each, in the list's order) and the order they show in
//                     (Move up and Move down), saved in one go
//
// A folder is a public record, so only trackers in the public repo are
// offered; whatever else it holds (a challenge, an archived tracker) is kept
// when it is saved (utils/boardGroups.js#folderMembersToSave). Writes ride
// the offline-first store, so all of it works offline.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Button, Checkbox, CheckboxList, Field, IconButton, Icons, Menu, ResponsiveSheet, RowIcon } from '../../ui'
import { createFolder, deleteFolder, updateFolder, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { folderMembersToSave, folderPickList, moveMember } from '../../utils/boardGroups.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import s from './Trackers.module.css'

const MAX_NAME = 64

/**
 * New folder, or edit one (`folder`): its name, its trackers and their order.
 *
 * @param {{ open: boolean, onClose: () => void, folder?: object|null, onSaved?: (folder) => void }} props
 */
export function FolderSheet({ open, onClose, folder = null, onSaved }) {
  const { trackers } = useTrackers()
  // By name, so a long list is easy to scan; the order they show in is the section under it.
  const pick = useMemo(() => [...folderPickList(trackers)].sort((a, b) => String(a.value?.name || '').localeCompare(String(b.value?.name || ''))), [trackers])
  const listed = useMemo(() => pick.map((t) => t.uri), [pick])
  const byUri = useMemo(() => new Map(pick.map((t) => [t.uri, t])), [pick])
  const [name, setName] = useState('')
  const [chosen, setChosen] = useState([]) // tracker uris, in folder order
  const [busy, setBusy] = useState(false)
  const [tried, setTried] = useState(false)
  const [said, setSaid] = useState('')
  const [keep, setKeep] = useState(null) // { uri, dir } to refocus after a move
  const nameRef = useRef(null)
  const orderRef = useRef(null)
  const formId = useId()
  const orderId = useId()

  // Each opening starts from the folder as it is now.
  useEffect(() => {
    if (!open) return
    setName(folder?.value?.name || '')
    setChosen((folder?.value?.members || []).filter((u) => byUri.has(u)))
    setTried(false)
    setSaid('')
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, folder?.uri])

  // A move keeps focus on the button pressed (at an end it stays, aria-disabled).
  useEffect(() => {
    if (!keep) return
    const row = [...(orderRef.current?.querySelectorAll('li[data-uri]') || [])].find((li) => li.getAttribute('data-uri') === keep.uri)
    row?.querySelector(`button[data-move="${keep.dir}"]`)?.focus()
    setKeep(null)
  }, [keep, chosen])

  const trimmed = name.trim().slice(0, MAX_NAME)
  const blocker = !trimmed ? 'Give the folder a name' : ''
  const close = () => {
    if (!busy) onClose()
  }
  const toggle = (uri, on) => setChosen((list) => (on ? (list.includes(uri) ? list : [...list, uri]) : list.filter((u) => u !== uri)))
  const move = (uri, dir) => {
    const next = moveMember(chosen, uri, dir)
    if (next === chosen) return
    setChosen(next)
    setSaid(`${byUri.get(uri)?.value?.name || 'It'} moved to ${next.indexOf(uri) + 1} of ${next.length}.`)
    setKeep({ uri, dir: dir < 0 ? 'up' : 'down' })
  }

  const save = async (e) => {
    e?.preventDefault?.()
    if (busy) return
    if (blocker) {
      setTried(true)
      nameRef.current?.focus()
      return
    }
    setBusy(true)
    try {
      const members = folderMembersToSave(folder?.value?.members || [], chosen, listed)
      let saved = folder
      // Refused (a folder in a group closed to you): the store's toast says why, and the sheet keeps the edit.
      if (folder) {
        if ((await updateFolder(folder, { name: trimmed, members }))?.ok === false) return
        pushToast(`Saved the ${trimmed} folder`, 'success', 2500)
      } else {
        saved = await createFolder({ name: trimmed, members })
        if (!saved) return
        pushToast(`Made the ${trimmed} folder`, 'success', 2500)
      }
      onClose()
      onSaved?.(saved)
    } finally {
      setBusy(false)
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={close}
      title={folder ? `Edit ${folder.value?.name || 'the folder'}` : 'New folder'}
      initialFocus={nameRef}
      footer={
        <>
          <Button variant="secondary" onClick={close} disabled={busy}>
            Cancel
          </Button>
          {/* Pressed without a name, the name field says why (its error) and takes focus. */}
          <Button type="submit" form={formId} full busy={busy} busyLabel="Saving">
            {folder ? 'Save' : 'Make the folder'}
          </Button>
        </>
      }
    >
      <form id={formId} className={s.folderForm} onSubmit={save} noValidate>
        <Field
          ref={nameRef}
          label="Name"
          value={name}
          maxLength={MAX_NAME}
          placeholder="Body"
          autoComplete="off"
          error={tried && blocker ? blocker : undefined}
          onChange={(e) => setName(e.target.value)}
        />
        {pick.length ? (
          <CheckboxList legend="Trackers in it">
            {pick.map((t) => (
              <Checkbox key={t.uri} row label={t.value?.name || 'Untitled'} checked={chosen.includes(t.uri)} onChange={(e) => toggle(t.uri, e.target.checked)} />
            ))}
          </CheckboxList>
        ) : (
          <p className={s.sheetNote}>No trackers to put in it yet. Make one, then file it here or from its settings.</p>
        )}
        {chosen.length > 1 && (
          <section className={s.folderOrder} aria-labelledby={orderId}>
            <h3 id={orderId} className={s.folderOrderTitle}>
              The order they show in
            </h3>
            <ol className={s.orderList} ref={orderRef}>
              {chosen.map((uri, i) => {
                const t = byUri.get(uri)
                const label = t?.value?.name || 'Untitled'
                const first = i === 0
                const last = i === chosen.length - 1
                return (
                  <li key={uri} className={s.orderRow} data-uri={uri}>
                    <RowIcon color={colorIdOf(t)} icon={<TrackerGlyph tracker={t} size={18} />} size={32} />
                    <span className={s.orderName}>{label}</span>
                    <IconButton
                      variant="bare"
                      label={`Move ${label} up`}
                      icon={<Icons.chevronDown size={18} className={s.up} />}
                      aria-disabled={first || undefined}
                      data-move="up"
                      onClick={() => !first && move(uri, -1)}
                    />
                    <IconButton
                      variant="bare"
                      label={`Move ${label} down`}
                      icon={<Icons.chevronDown size={18} />}
                      aria-disabled={last || undefined}
                      data-move="down"
                      onClick={() => !last && move(uri, 1)}
                    />
                  </li>
                )
              })}
            </ol>
            <p className="sr" role="status">
              {said}
            </p>
          </section>
        )}
      </form>
    </ResponsiveSheet>
  )
}

/** "New folder": opens the folder sheet. `className` places it (the tools row, or the list's end). */
export function NewFolderButton({ className }) {
  const [open, setOpen] = useState(false)
  return (
    <>
      <Button variant="text" size="sm" icon={<Icons.plus size={18} />} className={className} onClick={() => setOpen(true)}>
        New folder
      </Button>
      <FolderSheet open={open} onClose={() => setOpen(false)} />
    </>
  )
}

/**
 * A folder's ⋯ on its heading: Edit folder (name, trackers, order) and
 * Delete folder (its trackers stay). `count` is how many trackers it shows.
 */
export default function FolderMenu({ folder, count = 0 }) {
  const name = folder?.value?.name || 'Folder'
  const [sheet, setSheet] = useState(null) // 'edit' | 'delete' | null
  const [busy, setBusy] = useState(false)
  if (!folder) return null

  const close = () => {
    if (!busy) setSheet(null)
  }
  const remove = async () => {
    setBusy(true)
    try {
      await deleteFolder(folder)
      pushToast(`Deleted the ${name} folder. Its trackers are still here.`, 'info', 3500)
      setSheet(null)
      // Its heading (and this menu) went with it: the page takes focus.
      requestAnimationFrame(() => document.getElementById('main')?.focus())
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <Menu
        label={`More for the ${name} folder`}
        items={[
          { label: 'Edit folder', icon: <Icons.edit size={18} />, onSelect: () => setSheet('edit') },
          { label: 'Delete folder', icon: <Icons.close size={18} />, onSelect: () => setSheet('delete'), separated: true },
        ]}
      />
      <FolderSheet open={sheet === 'edit'} onClose={() => setSheet(null)} folder={folder} />
      <ResponsiveSheet
        open={sheet === 'delete'}
        onClose={close}
        title={`Delete the ${name} folder?`}
        description={
          count ? `Its ${count === 1 ? 'tracker stays' : `${count} trackers stay`}, with everything logged. Only the folder goes.` : 'Only the folder goes.'
        }
        footer={
          <>
            <Button variant="secondary" onClick={close} disabled={busy}>
              Keep it
            </Button>
            <Button full busy={busy} busyLabel="Deleting" onClick={remove}>
              Delete folder
            </Button>
          </>
        }
      />
    </>
  )
}
