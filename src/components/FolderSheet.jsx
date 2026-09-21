import { useState } from 'react'
import { useLocation, useParams } from 'react-router-dom'

import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Sw from './mt/Sw.jsx'
import Words from './mt/Words.jsx'
import Empty from './mt/Empty.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import Field, { TextInput } from './mt/Field.jsx'

import { useClosePage } from '../hooks/useClosePage.js'
import { useRecordUri } from '../hooks/useRecordUri.js'
import { useTrackers, createFolder, updateFolder, deleteFolder } from '../state/trackerStore.js'
import { sameRepo } from '../utils/spaceUri.js'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { isTouchDevice } from '../utils/device.js'

// ─────────────────────────────────────────────────────────────────────────────
// FOLDER — a named run of tracks in the multitrack (docs/multitrack.md §H).
//
// A folder is not a screen: it is the 24px caps divider the Tracks board draws
// its members under, and the word the folder filter offers. So this page is
// its name, which tracks are in it, and what order they sit in — all of it
// words, no switches and no drag handles.
//
// Two doors to the same page: `/folder/new` (uiStore.openFolder(null)) makes a
// folder, and a folder's own record path (`/profile/:actor/…folder/:rkey`,
// which RecordView mounts with the `uri`) edits it. The Save verb sits in the
// dock's action row, at the thumb.
// ─────────────────────────────────────────────────────────────────────────────

const YES_NO = [
  { id: 'yes', label: 'In' },
  { id: 'no', label: 'Out' },
]

export default function FolderSheet({ uri: uriProp = null }) {
  const close = useClosePage('/')
  const { state } = useLocation()
  const { rkey: routeRkey } = useParams()
  const routeUri = useRecordUri()
  // From RecordView, else from the route, else from the opener's hint; null
  // is a new folder.
  const uri = uriProp || routeUri || state?.hint?.uri || null
  const { trackers, folders, status } = useTrackers()
  const editing = (uri && folders.find((f) => f.uri === uri)) || null

  const cancel = (
    <button type="button" className="mt-s mt-dim" onClick={close}>
      Cancel
    </button>
  )

  // A handle in a shared link resolves to a DID first (no uri yet), and the
  // store may still be loading: either way the folder is not missing yet.
  const resolving = (!uri && !!routeRkey) || (uri && !editing && status !== 'ready')
  if (resolving) {
    return (
      <PageFrame title="Folder" left={cancel} onClose={close} tabs={false}>
        <SkeletonLines n={3} />
      </PageFrame>
    )
  }
  if (uri && !editing) {
    return (
      <PageFrame title="Folder" left={cancel} onClose={close} tabs={false}>
        <Empty
          title="No folder here"
          copy="This folder isn’t in your repository — it may have been deleted."
          action={<Btn onClick={close}>Back</Btn>}
        />
      </PageFrame>
    )
  }

  // The form seeds from the record once; a different record is a fresh form.
  return (
    <FolderEditor key={editing ? editing.uri : 'new'} editing={editing} trackers={trackers} close={close} left={cancel} />
  )
}

function FolderEditor({ editing, trackers, close, left }) {
  // A folder stores its members' at:// URIs, so it can only hold tracks from
  // its own repo (utils/spaceUri.js#sameRepo). A public folder listing a
  // permissioned track would publish that track's space and rkey.
  const active = trackers.filter((t) => !t.value?.archivedAt && sameRepo(t, editing))

  const [name, setName] = useState(() => editing?.value?.name || '')
  const [visibility, setVisibility] = useState(() => (editing?.value?.visibility === 'public' ? 'public' : 'unlisted'))
  const [members, setMembers] = useState(() =>
    (editing?.value?.members || []).filter((u) => trackers.some((t) => t.uri === u)),
  )
  const [confirm, setConfirm] = useState(false)
  const [saving, setSaving] = useState(false)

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
      close()
    } catch {
      /* the store surfaces its own toast */
    } finally {
      setSaving(false)
    }
  }

  const inFolder = members.map((u) => active.find((t) => t.uri === u)).filter(Boolean)
  const outside = active.filter((t) => !members.includes(t.uri))

  return (
    <PageFrame
      title={editing ? `Folder · ${editing.value?.name || 'folder'}` : 'New folder'}
      left={left}
      onClose={close}
      tabs={false}
      foot={
        <>
          <Btn variant="text" onClick={close}>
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
                  close()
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
    </PageFrame>
  )
}
