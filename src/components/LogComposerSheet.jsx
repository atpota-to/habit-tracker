import { useState, useEffect, useRef } from 'react'
import { ImagePlus, X } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Btn from './grain/Btn.jsx'
import { TextField } from './grain/Field.jsx'
import Avatar from './grain/Avatar.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, addListEntry } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { uploadEntryImages, MAX_ENTRY_IMAGES } from '../utils/images.js'
import { isTouchDevice } from '../utils/device.js'

// The dedicated list composer: room to write — an optional title, a tall text
// area, and up to four attached images. Text-only entries ride the offline
// outbox like everything else; images need a connection (the record embeds the
// server's blob refs, so the upload can't be queued).
export default function LogComposerSheet({ open, uri, onClose }) {
  const { oauthClient, isAuthenticated } = useAuth()
  const { trackers } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null

  const [title, setTitle] = useState('')
  const [text, setText] = useState('')
  const [drafts, setDrafts] = useState([]) // [{ id, file, previewUrl, alt }]
  const [busy, setBusy] = useState(false)
  const fileRef = useRef(null)

  useEffect(() => {
    if (open) return
    // Reset AFTER the close animation, so the exiting panel keeps its content.
    const t = setTimeout(() => {
      setTitle('')
      setText('')
      setDrafts((ds) => {
        ds.forEach((d) => URL.revokeObjectURL(d.previewUrl))
        return []
      })
      setBusy(false)
    }, 350)
    return () => clearTimeout(t)
  }, [open])

  const canAttach = isAuthenticated && !!oauthClient?.agent?.uploadBlob
  const online = typeof navigator === 'undefined' ? true : navigator.onLine

  const pick = (e) => {
    const files = [...(e.target.files || [])].filter((f) => f.type.startsWith('image/'))
    e.target.value = '' // allow re-picking the same file
    if (!files.length) return
    setDrafts((ds) => {
      const room = MAX_ENTRY_IMAGES - ds.length
      if (files.length > room) pushToast(`Up to ${MAX_ENTRY_IMAGES} images per entry.`, 'info')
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

  const submit = async () => {
    if (!tracker || !text.trim() || busy) return
    setBusy(true)
    try {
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
        pushToast('Entry added', 'success', 2000)
        openDetail(tracker.uri) // back to the timeline, new page on top
      }
    } catch (e) {
      pushToast(e?.message || 'Couldn’t upload an image. Try again.', 'error')
    } finally {
      setBusy(false)
    }
  }

  const footer = (
    <div className="g-inline">
      <Btn variant="quiet" onClick={() => openDetail(tracker.uri)} disabled={busy}>
        Cancel
      </Btn>
      <Btn
        iconOnly
        icon={<ImagePlus size={18} />}
        onClick={() => fileRef.current?.click()}
        disabled={!canAttach || !online || drafts.length >= MAX_ENTRY_IMAGES || busy}
        ariaLabel="Attach images"
        title={!online ? 'Images need a connection' : 'Attach images'}
      />
      <Btn variant="primary" className="g-grow" onClick={submit} disabled={!text.trim() || busy}>
        {busy ? (drafts.length ? 'Uploading…' : 'Adding…') : 'Add entry'}
      </Btn>
    </div>
  )

  return (
    <Sheet open={open} onClose={onClose} title={tracker?.value?.name || 'New entry'} footer={tracker ? footer : null}>
      {tracker && (
        // g-mt-4: the sheet body has no top padding (row runs open flush on the
        // head's hairline, which is correct for them). A form's first FIELD LABEL
        // measured its cap-height 0px below that hairline and read as clipped.
        <div className="g-stack g-mt-4">
          <TextField
            label="Title"
            placeholder="Optional"
            value={title}
            onChange={setTitle}
            maxLength={200}
            disabled={busy}
          />
          <TextField
            label="Entry"
            multiline
            rows={7}
            placeholder="What happened?"
            value={text}
            onChange={setText}
            maxLength={3000}
            autoFocus={!isTouchDevice()}
            disabled={busy}
          />
          <input ref={fileRef} type="file" accept="image/*" multiple hidden onChange={pick} />
          {drafts.length > 0 && (
            <div className="g-stack">
              {drafts.map((d) => (
                <div className="g-inline" key={d.id}>
                  <Avatar src={d.previewUrl} size={44} alt="" />
                  <input
                    className="g-input g-grow"
                    placeholder="Alt text"
                    aria-label="Alt text"
                    value={d.alt}
                    onChange={(e) => setDrafts((ds) => ds.map((x) => (x.id === d.id ? { ...x, alt: e.target.value } : x)))}
                    maxLength={1000}
                    disabled={busy}
                  />
                  <Btn
                    variant="quiet"
                    iconOnly
                    icon={<X size={16} />}
                    ariaLabel="Remove image"
                    onClick={() => removeDraft(d.id)}
                    disabled={busy}
                  />
                </div>
              ))}
            </div>
          )}
          {/* One short honest line, not a paragraph. The old copy ran four lines
              — 18% of the sheet body — before you had typed anything, and it
              pushed the writing area off the fold. */}
          <p className="g-lede">
            {!canAttach
              ? 'Sign in to attach images.'
              : !online
                ? 'You’re offline. The words save now and sync later; images need a connection.'
                : `Saved to your PDS, world-readable. Up to ${MAX_ENTRY_IMAGES} images, resized before upload.`}
          </p>
        </div>
      )}
    </Sheet>
  )
}
