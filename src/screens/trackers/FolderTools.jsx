// A folder's own controls on the Trackers list grouped by folder (D-13 gives
// folders no screen, data-map §2.6): a ⋯ menu on the folder's heading to
// rename it or delete it (its trackers stay). Filing a tracker in a folder,
// and a new folder, live in the tracker's settings and New tracker, where the
// tracker is chosen; an empty folder draws nothing here.
import { useId, useRef, useState } from 'react'
import { Button, Field, Menu, ResponsiveSheet } from '../../ui'
import { deleteFolder, updateFolder } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'

const MAX_NAME = 64

export default function FolderMenu({ folder, count = 0 }) {
  const name = folder?.value?.name || 'Folder'
  const [sheet, setSheet] = useState(null) // 'rename' | 'delete' | null
  const [draft, setDraft] = useState(name)
  const [busy, setBusy] = useState(false)
  const field = useRef(null)
  const formId = useId()
  if (!folder) return null

  const close = () => {
    if (!busy) setSheet(null)
  }
  const rename = async (e) => {
    e?.preventDefault?.()
    const next = draft.trim().slice(0, MAX_NAME)
    if (!next || next === name) return setSheet(null)
    setBusy(true)
    try {
      await updateFolder(folder, { name: next })
      pushToast(`Renamed the folder to ${next}`, 'success', 2500)
      setSheet(null)
    } finally {
      setBusy(false)
    }
  }
  const remove = async () => {
    setBusy(true)
    try {
      await deleteFolder(folder)
      pushToast(`Deleted the ${name} folder. Its trackers are still here.`, 'info', 3500)
      setSheet(null)
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <Menu
        label={`More for the ${name} folder`}
        items={[
          {
            label: 'Rename folder',
            onSelect: () => {
              setDraft(name)
              setSheet('rename')
            },
          },
          { label: 'Delete folder', onSelect: () => setSheet('delete'), separated: true },
        ]}
      />
      <ResponsiveSheet
        open={sheet === 'rename'}
        onClose={close}
        title={`Rename ${name}`}
        initialFocus={field}
        footer={
          <>
            <Button variant="secondary" onClick={close}>
              Cancel
            </Button>
            <Button type="submit" form={formId} full busy={busy} busyLabel="Saving" disabled={!draft.trim()}>
              Save
            </Button>
          </>
        }
      >
        <form id={formId} onSubmit={rename}>
          <Field ref={field} label="Name" value={draft} maxLength={MAX_NAME} onChange={(e) => setDraft(e.target.value)} />
        </form>
      </ResponsiveSheet>
      <ResponsiveSheet
        open={sheet === 'delete'}
        onClose={close}
        title={`Delete the ${name} folder?`}
        description={`Its ${count === 1 ? 'tracker stays' : `${count} trackers stay`}, with everything logged. Only the folder goes.`}
        footer={
          <>
            <Button variant="secondary" onClick={close}>
              Cancel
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
