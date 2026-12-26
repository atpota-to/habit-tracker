// The question before deleting an entry with photos (data-map §2.3). The PDS
// lets go of the photos with the record, so a re-put of the old one would be
// refused: such a delete has no Undo and asks first. The journal and History
// (a dataset row with photos) draw it.
import { Button, ResponsiveSheet } from '../../../ui'
import { deleteEntryWords } from '../../../utils/journal.js'
import s from './Journal.module.css'

/**
 * @param {{ open: boolean, item: { title?: string, photos: Array }|null,
 *   onClose: () => void, onConfirm: () => void, busy?: boolean }} props
 *   `item` is kept after close so the sheet's exit still shows its words.
 */
export default function DeletePhotosSheet({ open, item, onClose, onConfirm, busy = false }) {
  const words = deleteEntryWords(item)
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={words.title}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button variant="primary" full data-final="" busy={busy} busyLabel="Deleting" onClick={onConfirm}>
            Delete the entry
          </Button>
        </>
      }
    >
      <p className={s.confirmText}>{words.text}</p>
    </ResponsiveSheet>
  )
}
