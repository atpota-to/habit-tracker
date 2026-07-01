import { useState, useEffect } from 'react'
import { Check, Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import { KIND_META } from '../constants/kinds.js'
import { useTrackers, createFolder, updateFolder, deleteFolder } from '../state/trackerStore.js'
import { isTouchDevice } from '../utils/device.js'

export default function FolderSheet({ open, uri, onClose }) {
  const { trackers, folders } = useTrackers()
  const editing = folders.find((f) => f.uri === uri) || null
  const active = trackers.filter((t) => !t.value?.archivedAt)

  const [name, setName] = useState('')
  const [icon, setIcon] = useState('')
  const [visibility, setVisibility] = useState('unlisted')
  const [members, setMembers] = useState([])
  const [confirm, setConfirm] = useState(false)
  const [submitting, setSubmitting] = useState(false)

  // Populate from the folder being edited (or reset for a new one) whenever opened.
  useEffect(() => {
    if (!open) return
    const v = editing?.value
    setName(v?.name || '')
    setIcon(v?.icon || '')
    setVisibility(v?.visibility === 'public' ? 'public' : 'unlisted')
    setMembers(v?.members || [])
    setConfirm(false)
  }, [open, uri])

  const toggle = (memberUri) =>
    setMembers((m) => (m.includes(memberUri) ? m.filter((x) => x !== memberUri) : [...m, memberUri]))

  const submit = async () => {
    if (!name.trim() || submitting) return
    setSubmitting(true)
    try {
      const fields = { name: name.trim(), icon: icon || undefined, visibility, members }
      if (editing) await updateFolder(editing, fields)
      else await createFolder(fields)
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
      <button className="btn btn-primary grow" onClick={submit} disabled={!name.trim() || submitting}>
        {submitting ? 'Saving…' : editing ? 'Save' : 'Create folder'}
      </button>
    </>
  )

  return (
    <Sheet open={open} onClose={onClose} title={editing ? 'Edit folder' : 'New folder'} footer={footer}>
      <div className="stack gap-16">
        <div className="field">
          <label>Name</label>
          <input
            className="input"
            value={name}
            onChange={(e) => setName(e.target.value)}
            placeholder="e.g. Marathon training"
            autoFocus={!isTouchDevice()}
          />
        </div>

        <div className="field">
          <label>Icon</label>
          <EmojiPicker value={icon} onChange={setIcon} kind="project" />
        </div>

        <div className="field">
          <label>Trackers in this folder</label>
          {active.length === 0 ? (
            <p className="tiny muted">Create some trackers first, then add them to folders.</p>
          ) : (
            <div className="folder-picklist">
              {active.map((t) => {
                const on = members.includes(t.uri)
                return (
                  <button
                    key={t.uri}
                    type="button"
                    className={`folder-pick${on ? ' on' : ''}`}
                    onClick={() => toggle(t.uri)}
                  >
                    <span className="folder-pick-glyph">
                      <TrackerGlyph icon={t.value?.icon} kind={t.kind} size={16} />
                    </span>
                    <span className="grow truncate">{t.value?.name || 'Untitled'}</span>
                    <span className="tiny muted">{KIND_META[t.kind]?.label}</span>
                    <span className={`folder-pick-check${on ? ' on' : ''}`}>{on && <Check size={13} strokeWidth={3} />}</span>
                  </button>
                )
              })}
            </div>
          )}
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
          <p className="tiny muted">All AT Protocol records are public; “unlisted” just keeps the folder out of social features.</p>
        </div>

        {editing && (
          <div className="row" style={{ borderTop: '1px solid var(--color-border)', paddingTop: 12 }}>
            {!confirm ? (
              <button className="btn danger-text" onClick={() => setConfirm(true)}>
                <Trash2 size={16} /> Delete folder
              </button>
            ) : (
              <button
                className="btn danger-text"
                style={{ borderColor: 'var(--color-negative)' }}
                onClick={async () => {
                  await deleteFolder(editing)
                  onClose()
                }}
              >
                Confirm delete
              </button>
            )}
            <span className="tiny muted" style={{ marginLeft: 'auto' }}>
              Deleting a folder keeps its trackers.
            </span>
          </div>
        )}
      </div>
    </Sheet>
  )
}
