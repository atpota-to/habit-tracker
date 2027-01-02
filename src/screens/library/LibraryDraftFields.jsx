// Books, Films and Coffee in New tracker (D-31, D-82). Their connection is fixed
// (utils/library.js), so New tracker never offers the connection form: it
// asks only whether to count what is already there, and says where what you
// add goes. A tracker's settings read it in LibrarySection.jsx.
import { Checkbox, PrivacyNote } from '../../ui'
import { LIBRARY_WORDS, libraryOf } from '../../utils/library.js'
import f from '../tracker/settings/Form.module.css'

/** New tracker's: count what is already there (on), and where what you add goes; a new challenge's (`form.shared`, D-57), which counts only its own days, the second alone. */
export default function LibraryDraftFields({ form }) {
  const id = libraryOf(form.draft)
  const w = LIBRARY_WORDS[id]
  if (!w) return null
  return (
    <div className={f.stack}>
      {!form.shared && (
        <Checkbox
          label={w.importLabel}
          description={w.importNote}
          checked={!!form.draft.connectionBackfill}
          onChange={(e) => {
            const on = e.target.checked
            form.setDraft((d) => ({ ...d, connectionBackfill: on }))
          }}
        />
      )}
      <PrivacyNote kind="public">{w.kept}</PrivacyNote>
    </div>
  )
}

