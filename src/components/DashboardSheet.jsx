import { useState, useEffect } from 'react'
import { Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import Section from './grain/Section.jsx'
import Field, { TextField } from './grain/Field.jsx'
import Btn from './grain/Btn.jsx'
import { useTrackers, createDashboard, updateDashboard, deleteDashboard } from '../state/trackerStore.js'
import { isTouchDevice } from '../utils/device.js'

// Create / edit a report's metadata (title, icon, visibility). Widgets are added
// from the report itself, not here.
//
// ONE WORD FOR THE THING. The record is a `dashboard` in the lexicon, but the
// Insights tab calls the section "Reports" and shares it as "my report", so the
// user-facing copy says REPORT everywhere. The stored field names are untouched.
//
// GRAIN: fields stacked in one column, the primary action in the sheet footer at
// the thumb, and the destructive path as its own labelled section — nothing is
// hidden behind a menu.
export default function DashboardSheet({ open, uri, onClose }) {
  const { dashboards } = useTrackers()
  const editing = dashboards.find((d) => d.uri === uri) || null

  const [title, setTitle] = useState('')
  const [icon, setIcon] = useState('')
  const [visibility, setVisibility] = useState('unlisted')
  const [confirm, setConfirm] = useState(false)
  const [submitting, setSubmitting] = useState(false)

  useEffect(() => {
    if (!open) return
    const v = editing?.value
    setTitle(v?.title || '')
    setIcon(v?.icon || '')
    setVisibility(v?.visibility === 'public' ? 'public' : 'unlisted')
    setConfirm(false)
  }, [open, uri])

  const submit = async () => {
    if (!title.trim() || submitting) return
    setSubmitting(true)
    try {
      const fields = { title: title.trim(), icon: icon || undefined, visibility }
      if (editing) await updateDashboard(editing, fields)
      else await createDashboard(fields)
      onClose()
    } catch {
      /* store surfaces a toast */
    } finally {
      setSubmitting(false)
    }
  }

  const footer = (
    <div className="g-cols">
      <Btn block onClick={onClose} disabled={submitting}>
        Cancel
      </Btn>
      <Btn variant="primary" block onClick={submit} disabled={!title.trim() || submitting} loading={submitting}>
        {submitting ? 'Saving…' : editing ? 'Save' : 'Create report'}
      </Btn>
    </div>
  )

  return (
    <Sheet open={open} onClose={onClose} title={editing ? 'Edit report' : 'New report'} footer={footer}>
      <div className="g-stack g-mt-4">
        <TextField
          label="Title"
          value={title}
          onChange={setTitle}
          placeholder="e.g. Fitness report"
          autoFocus={!isTouchDevice()}
        />

        <Field label="Icon">
          <EmojiPicker value={icon} onChange={setIcon} suggestFrom={title} />
        </Field>

        <Field
          label="Visibility"
          hint="All AT Protocol records are public; “unlisted” just keeps this report out of social features."
        >
          <Segmented
            value={visibility}
            onChange={setVisibility}
            ariaLabel="Visibility"
            options={[
              { value: 'unlisted', label: 'Unlisted' },
              { value: 'public', label: 'Public' },
            ]}
          />
        </Field>
      </div>

      {editing && (
        <Section label="Danger">
          {!confirm ? (
            <Btn variant="danger" block icon={<Trash2 size={16} />} onClick={() => setConfirm(true)}>
              Delete report
            </Btn>
          ) : (
            <Btn
              variant="danger"
              block
              onClick={async () => {
                await deleteDashboard(editing)
                onClose()
              }}
            >
              Confirm delete
            </Btn>
          )}
          <p className="g-lede g-mt-3">Deleting a report removes its widgets, not your trackers.</p>
        </Section>
      )}
    </Sheet>
  )
}
