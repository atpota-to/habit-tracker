import { useState, useEffect } from 'react'
import { Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import OptionList from './grain/OptionList.jsx'
import Btn from './grain/Btn.jsx'
import Field, { TextField } from './grain/Field.jsx'
import { Group } from './grain/Row.jsx'
import Toggle from './grain/Toggle.jsx'
import Section from './grain/Section.jsx'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { useTrackers, createFolder, updateFolder, deleteFolder } from '../state/trackerStore.js'
import { sameRepo } from '../utils/spaceUri.js'
import { isTouchDevice } from '../utils/device.js'

// Create / edit a folder — a name, a glyph, which trackers are in it, and how
// discoverable it is. GRAIN: membership is a run of toggle ROWS (the row is the
// switch), never a checklist of custom buttons.
export default function FolderSheet({ open, uri, onClose }) {
  const { trackers, folders } = useTrackers()
  const editing = folders.find((f) => f.uri === uri) || null
  // A folder stores its members' at:// URIs, so it can only hold trackers from
  // its own repo (see utils/spaceUri.js#sameRepo). A public folder listing a
  // permissioned tracker would publish that tracker's space and rkey.
  const active = trackers.filter((t) => !t.value?.archivedAt && sameRepo(t, editing))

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
  }, [open, uri]) // eslint-disable-line react-hooks/exhaustive-deps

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

  // Only the primary grows — a dismissal at equal width competed with the save.
  const footer = (
    <div className="g-inline">
      <Btn variant="quiet" onClick={onClose} disabled={submitting}>
        Cancel
      </Btn>
      <Btn className="g-grow" variant="primary" onClick={submit} disabled={!name.trim() || submitting}>
        {submitting ? 'Saving…' : editing ? 'Save' : 'Create folder'}
      </Btn>
    </div>
  )

  return (
    <Sheet open={open} onClose={onClose} title={editing ? 'Edit folder' : 'New folder'} footer={footer}>
      <div className="g-stack">
        <TextField
          label="Name"
          value={name}
          onChange={setName}
          placeholder="e.g. Marathon training"
          maxLength={64}
          autoFocus={!isTouchDevice()}
        />

        <Field label="Icon">
          <EmojiPicker value={icon} onChange={setIcon} substrate="project" suggestFrom={name} />
        </Field>

        {/* Same control, same words as the create sheet's Visibility — one
            concept is taught once. */}
        <Field label="Visibility" hint="All AT Protocol records are public; “unlisted” just keeps the folder out of social features.">
          <OptionList
            value={visibility}
            onChange={setVisibility}
            ariaLabel="Folder visibility"
            options={[
              { value: 'unlisted', label: 'Unlisted', sub: 'Off the feed and public profiles' },
              { value: 'public', label: 'Public', sub: 'Shows on the feed and your profile' },
            ]}
          />
        </Field>
      </div>

      <Section label="Trackers in this folder">
        {active.length === 0 ? (
          <p className="g-lede">Create some trackers first, then add them to folders.</p>
        ) : (
          <Group>
            {active.map((t) => (
              <Toggle
                key={t.uri}
                label={t.value?.name || 'Untitled'}
                sub={SUBSTRATE_META[substrateOf(t)]?.label}
                checked={members.includes(t.uri)}
                onChange={() => toggle(t.uri)}
                onLabel="In"
                offLabel="Add"
              />
            ))}
          </Group>
        )}
      </Section>

      {editing && (
        <Section label="Delete">
          <p className="g-lede g-mb-3">Deleting a folder keeps its trackers.</p>
          {!confirm ? (
            <Btn variant="danger" icon={<Trash2 size={16} />} onClick={() => setConfirm(true)}>
              Delete folder
            </Btn>
          ) : (
            <Btn
              variant="danger"
              onClick={async () => {
                await deleteFolder(editing)
                onClose()
              }}
            >
              Confirm delete
            </Btn>
          )}
        </Section>
      )}
    </Sheet>
  )
}
