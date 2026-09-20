import { useState, useEffect } from 'react'
import Sheet from './Sheet.jsx'
import Section from './grain/Section.jsx'
import Field, { TextField } from './grain/Field.jsx'
import Btn from './grain/Btn.jsx'
import HandleTypeahead from './HandleTypeahead.jsx'
import { createGroup } from '../state/spaceStore.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { pushToast } from '../state/toastStore.js'

// CREATE A GROUP SPACE.
//
// A simplespace space is just (authority, type, skey) — it has no name field —
// so the name here becomes a descriptor record written INTO the space, which is
// how members learn what the group is called.
//
// Membership is the read perimeter. Unlike the advisory allowlist on a public
// challenge (which anyone can write a participant record against, and which
// only the AppView honours), this one is enforced by the space authority: a
// non-member's app is never issued a credential, so it cannot read the repos.
export default function CreateGroupSheet({ open, onClose }) {
  const [name, setName] = useState('')
  const [description, setDescription] = useState('')
  const [people, setPeople] = useState([])
  const [submitting, setSubmitting] = useState(false)

  useEffect(() => {
    if (!open) return
    setName('')
    setDescription('')
    setPeople([])
    setSubmitting(false)
  }, [open])

  const canSubmit = name.trim().length > 0 && !submitting

  const submit = async () => {
    if (!canSubmit) return
    setSubmitting(true)
    const uri = await createGroup({
      name: name.trim(),
      description: description.trim() || undefined,
      members: people.map((p) => p.did).filter(Boolean),
    })
    setSubmitting(false)
    if (uri) {
      pushToast(people.length ? `Group created with ${people.length} invited` : 'Group created')
      onClose()
    }
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="New group"
      footer={
        <Btn variant="primary" block onClick={submit} disabled={!canSubmit} loading={submitting}>
          Create group
        </Btn>
      }
    >
      <Section label="Group">
        <TextField
          label="Name"
          value={name}
          onChange={setName}
          placeholder="e.g. Morning run crew"
          maxLength={100}
          autoFocus
        />
        <TextField
          label="What it’s for"
          className="g-mt-4"
          value={description}
          onChange={setDescription}
          placeholder="Optional"
          multiline
          rows={3}
          maxLength={500}
        />
      </Section>

      <Section label="Members">
        <p className="g-lede">
          Only these accounts can read what’s logged in the group. You can add and remove people later.
        </p>
        <div className="g-mt-3">
          <HandleTypeahead selected={people} onChange={setPeople} />
        </div>
      </Section>

      <Section label="Before you start">
        <p className="g-lede">{SPACE_COPY.notEncrypted}</p>
        <p className="g-lede g-mt-3">{SPACE_COPY.alpha}</p>
      </Section>
    </Sheet>
  )
}
