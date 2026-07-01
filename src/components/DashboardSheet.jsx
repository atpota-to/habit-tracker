import { useState, useEffect } from 'react'
import { Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import { useTrackers, createDashboard, updateDashboard, deleteDashboard } from '../state/trackerStore.js'
import { isTouchDevice } from '../utils/device.js'

// Create / edit an analytics dashboard's metadata (title, icon, visibility).
// Widgets are added from the dashboard view, not here.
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
    <>
      <button className="btn btn-ghost grow" onClick={onClose} disabled={submitting}>
        Cancel
      </button>
      <button className="btn btn-primary grow" onClick={submit} disabled={!title.trim() || submitting}>
        {submitting ? 'Saving…' : editing ? 'Save' : 'Create dashboard'}
      </button>
    </>
  )

  return (
    <Sheet open={open} onClose={onClose} title={editing ? 'Edit dashboard' : 'New dashboard'} footer={footer}>
      <div className="stack gap-16">
        <div className="field">
          <label>Title</label>
          <input
            className="input"
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            placeholder="e.g. Fitness report"
            autoFocus={!isTouchDevice()}
          />
        </div>

        <div className="field">
          <label>Icon</label>
          <EmojiPicker value={icon} onChange={setIcon} kind="target" />
        </div>

        <div className="field">
          <label>Visibility</label>
          <Segmented
            value={visibility}
            onChange={setVisibility}
            options={[
              { value: 'unlisted', label: 'Unlisted' },
              { value: 'public', label: 'Public' },
            ]}
          />
          <p className="tiny muted">
            All AT Protocol records are public; “unlisted” just keeps the dashboard out of social features.
          </p>
        </div>

        {editing && (
          <div className="row" style={{ borderTop: '1px solid var(--color-border)', paddingTop: 12 }}>
            {!confirm ? (
              <button className="btn danger-text" onClick={() => setConfirm(true)}>
                <Trash2 size={16} /> Delete dashboard
              </button>
            ) : (
              <button
                className="btn danger-text"
                style={{ borderColor: 'var(--color-negative)' }}
                onClick={async () => {
                  await deleteDashboard(editing)
                  onClose()
                }}
              >
                Confirm delete
              </button>
            )}
            <span className="tiny muted" style={{ marginLeft: 'auto' }}>
              Deleting a dashboard removes its widgets, not your trackers.
            </span>
          </div>
        )}
      </div>
    </Sheet>
  )
}
