import { useEffect, useRef, useState } from 'react'
import Sheet from './mt/Sheet.jsx'
import Btn from './mt/Btn.jsx'
import { Section } from './mt/Row.jsx'
import Field, { TextInput, TextArea } from './mt/Field.jsx'
import EntryImages from './EntryImages.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, addListEntry, editListEntry, deleteListEntry, restoreEntry } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { uploadEntryImages, MAX_ENTRY_IMAGES } from '../utils/images.js'
import { isTouchDevice } from '../utils/device.js'

/**
 * The list composer — MULTITRACK §H ("Composer: a title input + the textarea +
 * an images row; foot 'Write it'").
 *
 * Room to write: an optional title, a tall `mt-textarea`, and up to four
 * attached images with an alt line each. The WORDS ride the offline outbox
 * like every other write; the IMAGES do not — the record embeds the server's
 * blob refs, so an upload cannot be queued and the sheet says so rather than
 * failing silently.
 *
 * With an `rkey` it edits that page in place (the store is rkey-addressed:
 * a list day holds many pages). Its images are shown but not re-edited —
 * `editListEntry` rewrites the words, never the blobs.
 *
 * Cancel and a successful write both go BACK to the track, not to nowhere:
 * `openDetail(uri)`, so the new page is on screen where you left off.
 */
export default function LogComposerSheet({ open, uri, rkey = null, onClose }) {
  const { oauthClient, isAuthenticated, session } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entry = rkey && tracker ? (entriesByTracker[tracker.uri] || []).find((e) => e.rkey === rkey) : null
  const editing = !!entry
  const hasEntry = !!entry

  const [title, setTitle] = useState('')
  const [text, setText] = useState('')
  const [drafts, setDrafts] = useState([]) // [{ id, file, previewUrl, alt }]
  const [busy, setBusy] = useState(false)
  const [confirm, setConfirm] = useState(false)
  const fileRef = useRef(null)

  // Prefill on open. Depend on PRESENCE, not identity: a cold link's entry can
  // arrive after the sheet, but a background resync must not clobber an edit.
  useEffect(() => {
    if (!open) return
    setTitle(entry?.value?.title || '')
    setText(entry?.value?.note || '')
    setConfirm(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, uri, rkey, hasEntry])

  useEffect(() => {
    if (open) return undefined
    // Reset AFTER the close animation, so the exiting panel keeps its content.
    const t = setTimeout(() => {
      setTitle('')
      setText('')
      setDrafts((ds) => {
        ds.forEach((d) => URL.revokeObjectURL(d.previewUrl))
        return []
      })
      setBusy(false)
      setConfirm(false)
    }, 350)
    return () => clearTimeout(t)
  }, [open])

  const canAttach = isAuthenticated && !!oauthClient?.agent?.uploadBlob && !editing
  const online = typeof navigator === 'undefined' ? true : navigator.onLine

  const pick = (e) => {
    const files = [...(e.target.files || [])].filter((f) => f.type.startsWith('image/'))
    e.target.value = '' // so the same file can be picked again
    if (!files.length) return
    setDrafts((ds) => {
      const room = MAX_ENTRY_IMAGES - ds.length
      if (files.length > room) pushToast(`Up to ${MAX_ENTRY_IMAGES} images an entry.`, 'info')
      const next = files.slice(0, Math.max(0, room)).map((file) => ({
        id: `${file.name}-${file.size}-${Math.random().toString(36).slice(2, 8)}`,
        file,
        previewUrl: URL.createObjectURL(file),
        alt: '',
      }))
      return [...ds, ...next]
    })
  }

  const removeDraft = (id) =>
    setDrafts((ds) => {
      const d = ds.find((x) => x.id === id)
      if (d) URL.revokeObjectURL(d.previewUrl)
      return ds.filter((x) => x.id !== id)
    })

  const back = () => (tracker ? openDetail(tracker.uri) : onClose())

  const submit = async () => {
    if (!tracker || !text.trim() || busy) return
    setBusy(true)
    try {
      if (editing) {
        const res = await editListEntry(tracker, entry, { text, title })
        if (res?.ok !== false) {
          pushToast('Entry saved', 'success', 2000)
          back()
        }
        return
      }
      let images
      if (drafts.length) {
        if (!online) {
          pushToast('Images need a connection. Remove them or reconnect.', 'error')
          setBusy(false)
          return
        }
        images = await uploadEntryImages(oauthClient, drafts)
      }
      const res = await addListEntry(tracker, { text, title, images })
      if (res?.ok) {
        pushToast('Entry written', 'success', 2000)
        back()
      }
    } catch (e) {
      pushToast(e?.message || 'That image would not upload. Try again.', 'error')
    } finally {
      setBusy(false)
    }
  }

  const remove = async () => {
    if (!tracker || !entry) return
    await deleteListEntry(tracker, entry)
    pushToast('Entry deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, entry) })
    back()
  }

  const foot = tracker ? (
    <>
      {editing ? (
        <Btn variant="text" size="s" className="mt-sb-neg" onClick={() => (confirm ? remove() : setConfirm(true))} disabled={busy}>
          {confirm ? 'Delete it for good' : 'Delete this entry'}
        </Btn>
      ) : (
        <span />
      )}
      <Btn onClick={submit} disabled={!text.trim() || busy}>
        {busy ? (drafts.length ? 'Uploading…' : 'Writing…') : editing ? 'Save the entry' : 'Write it'}
      </Btn>
    </>
  ) : null

  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      title={tracker?.value?.name || 'New entry'}
      left={
        <button type="button" className="mt-s mt-dim" onClick={back}>
          Cancel
        </button>
      }
      foot={foot}
    >
      {tracker ? (
        <>
          <Section label={editing ? 'The entry' : 'Write'}>
            <Field k="Title">
              <TextInput value={title} onChange={setTitle} placeholder="Optional" maxLength={200} disabled={busy} />
            </Field>
            <TextArea
              value={text}
              onChange={setText}
              rows={7}
              placeholder="What happened?"
              maxLength={3000}
              label="The entry"
              autoFocus={!isTouchDevice()}
              disabled={busy}
            />
          </Section>

          {editing ? (
            entry.value?.images?.length ? (
              <Section label="Images" note="attached when it was written">
                <EntryImages did={session?.did} images={entry.value.images} size={72} />
              </Section>
            ) : null
          ) : (
            <Section
              className="mt-sb-sec"
              label="Images"
              action={
                <Btn
                  variant="text"
                  size="s"
                  onClick={() => fileRef.current?.click()}
                  disabled={!canAttach || !online || drafts.length >= MAX_ENTRY_IMAGES || busy}
                >
                  Add an image
                </Btn>
              }
            >
              <input ref={fileRef} type="file" accept="image/*" multiple hidden onChange={pick} />
              {drafts.length === 0 ? null : (
                <div className="mt-sb-drafts">
                  {drafts.map((d) => (
                    <div className="mt-sb-draft" key={d.id}>
                      <img className="mt-sb-draftimg" src={d.previewUrl} alt="" />
                      <div className="mt-sb-draftmain">
                        <TextInput
                          value={d.alt}
                          onChange={(val) => setDrafts((ds) => ds.map((x) => (x.id === d.id ? { ...x, alt: val } : x)))}
                          placeholder="Describe it"
                          label="Alt text"
                          maxLength={1000}
                          disabled={busy}
                        />
                        <Btn variant="text" size="s" onClick={() => removeDraft(d.id)} disabled={busy}>
                          Remove
                        </Btn>
                      </div>
                    </div>
                  ))}
                </div>
              )}
              <p className="mt-sb-lede">
                {!canAttach
                  ? 'Sign in to attach images.'
                  : !online
                    ? 'You are offline. The words save now and sync later; images need a connection.'
                    : `Up to ${MAX_ENTRY_IMAGES}, resized before they are uploaded. Every record is public on the network.`}
              </p>
            </Section>
          )}
        </>
      ) : null}
    </Sheet>
  )
}
