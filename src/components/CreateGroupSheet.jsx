import { useState, useEffect } from 'react'
import Sheet from './mt/Sheet.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Field, { TextInput, TextArea } from './mt/Field.jsx'
import Btn from './mt/Btn.jsx'
import HandleTypeahead from './HandleTypeahead.jsx'
import { createGroup } from '../state/spaceStore.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { pushToast } from '../state/toastStore.js'

// CREATE A GROUP SPACE — MULTITRACK §H (a sheet: grab line, head, body, foot).
//
// A simplespace space is just (authority, type, skey) — it has no name field —
// so the name here becomes a descriptor record written INTO the space, which is
// how members learn what the group is called.
//
// Membership is the read perimeter. Unlike the advisory allowlist on a public
// league (which anyone can write a participant record against, and which only
// the AppView honours), this one is enforced by the space authority: a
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
      scrim={false}
      title="New group"
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Cancel
        </button>
      }
      foot={
        <>
          {/* A disabled primary always says why, in the left slot — never in
              place of the verb (§I). */}
          <span className="mt-meta mt-dim mt-ellipsis">
            {name.trim()
              ? people.length
                ? `${people.length} ${people.length === 1 ? 'person' : 'people'} invited`
                : 'Only you, for now'
              : 'Name it to continue'}
          </span>
          <Btn onClick={submit} disabled={!canSubmit}>
            {submitting ? 'Creating…' : 'Create group'}
          </Btn>
        </>
      }
    >
      <Section label="Group">
        <Field k="Name">
          <TextInput
            value={name}
            onChange={setName}
            label="Group name"
            placeholder="Morning run crew"
            maxLength={100}
            autoFocus
          />
        </Field>
        <Field k="What it’s for" top>
          <TextArea
            value={description}
            onChange={setDescription}
            label="What the group is for"
            placeholder="Optional"
            rows={3}
            maxLength={500}
          />
        </Field>
      </Section>

      <Section label="Members">
        <p className="mt-copy mt-dim">
          Only these accounts can read what’s logged in the group. You can add and remove people later.
        </p>
        <HandleTypeahead selected={people} onChange={setPeople} />
      </Section>

      <Section label="Before you start">
        <Group>
          <Row k="Access" v="Members only" note={SPACE_COPY.notEncrypted} />
          <Row k="Alpha" v="Testable, not durable" note={SPACE_COPY.alpha} />
        </Group>
      </Section>
    </Sheet>
  )
}
