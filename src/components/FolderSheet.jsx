import { useEffect, useState } from 'react'

import Sheet from './mt/Sheet.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Sw from './mt/Sw.jsx'
import Words from './mt/Words.jsx'
import Field, { TextInput } from './mt/Field.jsx'

import { useTrackers, createFolder, updateFolder, deleteFolder } from '../state/trackerStore.js'
import { sameRepo } from '../utils/spaceUri.js'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { isTouchDevice } from '../utils/device.js'

// ─────────────────────────────────────────────────────────────────────────────
// FOLDER — a named run of tracks in the multitrack (docs/multitrack.md §H).
//
// A folder is not a screen: it is the 24px caps divider the Tracks board draws
// its members under, and the word the folder filter offers. So this sheet is
// its name, which tracks are in it, and what order they sit in — all of it
// words, no switches and no drag handles.
// ─────────────────────────────────────────────────────────────────────────────

const YES_NO = [
  { id: 'yes', label: 'In' },
  { id: 'no', label: 'Out' },
]

export default function FolderSheet({ open, uri, onClose }) {
  const { trackers, folders } = useTrackers()
  const editing = folders.find((f) => f.uri === uri) || null
  // A folder stores its members' at:// URIs, so it can only hold tracks from
  // its own repo (utils/spaceUri.js#sameRepo). A public folder listing a
  // permissioned track would publish that track's space and rkey.
  const active = trackers.filter((t) => !t.value?.archivedAt && sameRepo(t, editing))

  const [name, setName] = useState('')
  const [visibility, setVisibility] = useState('unlisted')
  const [members, setMembers] = useState([])
  const [confirm, setConfirm] = useState(false)
  const [saving, setSaving] = useState(false)

  useEffect(() => {
    if (!open) return
    const v = editing?.value
    setName(v?.name || '')
    setVisibility(v?.visibility === 'public' ? 'public' : 'unlisted')
    setMembers((v?.members || []).filter((u) => trackers.some((t) => t.uri === u)))
    setConfirm(false)
  }, [open, uri]) // eslint-disable-line react-hooks/exhaustive-deps

  const setIn = (memberUri, into) =>
    setMembers((m) => (into ? (m.includes(memberUri) ? m : [...m, memberUri]) : m.filter((x) => x !== memberUri)))

  const move = (index, dir) =>
    setMembers((m) => {
      const j = index + dir
      if (j < 0 || j >= m.length) return m
      const next = m.slice()
      ;[next[index], next[j]] = [next[j], next[index]]
      return next
    })

  const submit = async () => {
    if (!name.trim() || saving) return
    setSaving(true)
    try {
      const fields = { name: name.trim(), visibility, members }
      if (editing) await updateFolder(editing, fields)
      else await createFolder(fields)
      onClose()
    } catch {
      /* the store surfaces its own toast */
    } finally {
      setSaving(false)
    }
  }

  const inFolder = members.map((u) => active.find((t) => t.uri === u)).filter(Boolean)
  const outside = active.filter((t) => !members.includes(t.uri))

  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      title={editing ? `Folder · ${editing.value?.name || 'folder'}` : 'New folder'}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Cancel
        </button>
      }
      foot={
        <>
          <Btn variant="text" onClick={onClose}>
            {editing ? 'Discard the changes' : 'Discard it'}
          </Btn>
          <Btn onClick={submit} disabled={!name.trim() || saving}>
            {editing ? 'Save the folder' : 'Create the folder'}
          </Btn>
        </>
      }
    >
      <Field k="Name">
        <TextInput
          value={name}
          onChange={setName}
          placeholder="Body, Home, Marathon"
          maxLength={64}
          autoFocus={!isTouchDevice()}
          label="Folder name"
        />
      </Field>

      <Field
        k="Visibility"
        as="div"
        top
        note="Every record is public on the network either way. Unlisted only keeps this folder off the feed and your profile."
      >
        <Words
          value={visibility}
          onChange={setVisibility}
          ariaLabel="Folder visibility"
          options={[
            { id: 'unlisted', label: 'Unlisted' },
            { id: 'public', label: 'Public' },
          ]}
        />
      </Field>

      <Section label="In this folder" note={`${inFolder.length} of ${active.length}`}>
        {inFolder.length === 0 ? (
          <p className="mt-copy mt-dim">Nothing yet. Put a track in from the run below.</p>
        ) : (
          <Group>
            {inFolder.map((t, i) => (
              <Row key={t.uri} className="mt-home-editrow">
                <span className="mt-row-k">
                  <Sw label={t} />
                  <span className="mt-ellipsis"> {t.value?.name || 'Untitled'}</span>
                </span>
                <span className="mt-row-v">
                  <span className="mt-home-moves">
                    <button
                      type="button"
                      className="mt-btn mt-btn--text mt-btn--s"
                      onClick={() => move(i, -1)}
                      disabled={i === 0}
                      aria-label={`Move ${t.value?.name || 'this track'} up`}
                    >
                      Move up
                    </button>
                    <button
                      type="button"
                      className="mt-btn mt-btn--text mt-btn--s"
                      onClick={() => move(i, 1)}
                      disabled={i === inFolder.length - 1}
                      aria-label={`Move ${t.value?.name || 'this track'} down`}
                    >
                      Move down
                    </button>
                  </span>
                  <Words
                    value="yes"
                    options={YES_NO}
                    ariaLabel={`Is ${t.value?.name || 'this track'} in this folder?`}
                    onChange={(id) => setIn(t.uri, id === 'yes')}
                  />
                </span>
              </Row>
            ))}
          </Group>
        )}
      </Section>

      {outside.length > 0 ? (
        <Section label="Every other track">
          <Group>
            {outside.map((t) => (
              <Row
                key={t.uri}
                className="mt-home-editrow"
              >
                <span className="mt-row-k">
                  <Sw label={t} />
                  <span className="mt-ellipsis"> {t.value?.name || 'Untitled'}</span>
                  <span className="mt-dim">{` · ${SUBSTRATE_META[substrateOf(t)]?.label || ''}`}</span>
                </span>
                <span className="mt-row-v">
                  <Words
                    value="no"
                    options={YES_NO}
                    ariaLabel={`Is ${t.value?.name || 'this track'} in this folder?`}
                    onChange={(id) => setIn(t.uri, id === 'yes')}
                  />
                </span>
              </Row>
            ))}
          </Group>
        </Section>
      ) : null}

      {editing ? (
        <Section label="More">
          <p className="mt-copy mt-dim">Deleting a folder keeps every track in it.</p>
          {confirm ? (
            <div className="mt-flex mt-gap-3">
              <Btn
                variant="text"
                className="mt-neg"
                onClick={async () => {
                  await deleteFolder(editing)
                  onClose()
                }}
              >
                Yes, delete the folder
              </Btn>
              <Btn variant="text" onClick={() => setConfirm(false)}>
                Keep it
              </Btn>
            </div>
          ) : (
            <Btn variant="text" onClick={() => setConfirm(true)}>
              Delete the folder
            </Btn>
          )}
        </Section>
      ) : null}
    </Sheet>
  )
}
