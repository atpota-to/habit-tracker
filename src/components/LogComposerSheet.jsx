import { useState, useEffect, useRef } from 'react'
import { ImagePlus, X } from 'lucide-react'
import Sheet from './Sheet.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, addListEntry } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { substrateStyle } from '../constants/kinds.js'
import { uploadEntryImages, MAX_ENTRY_IMAGES } from '../utils/images.js'
import { isTouchDevice } from '../utils/device.js'

// The dedicated logbook composer: a full sheet with room to write — an optional
// title, a tall text area, and up to four attached images. Text-only entries
// ride the offline outbox like everything else; images need a connection (the
// record embeds the server's blob refs, so the upload can't be queued).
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
    <>
      <button className="btn btn-lg btn-ghost" onClick={() => openDetail(tracker.uri)} disabled={busy}>
        Cancel
      </button>
      <button
        type="button"
        className="btn btn-lg btn-note"
        onClick={() => fileRef.current?.click()}
        disabled={!canAttach || !online || drafts.length >= MAX_ENTRY_IMAGES || busy}
        aria-label="Attach images"
        title={!online ? 'Images need a connection' : 'Attach images'}
      >
        <ImagePlus size={20} />
      </button>
      <button className="btn btn-primary btn-lg grow" onClick={submit} disabled={!text.trim() || busy}>
        {busy ? (drafts.length ? 'Uploading…' : 'Adding…') : 'Add entry'}
      </button>
    </>
  )

  return (
    <Sheet open={open} onClose={onClose} title={tracker?.value?.name || 'New entry'} footer={tracker ? footer : null}>
      {tracker && (
        <div className="stack gap-16" style={substrateStyle('list')}>
          <input
            className="input"
            placeholder="Title (optional)"
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            maxLength={200}
            disabled={busy}
          />
          <textarea
            className="textarea lc-text"
            placeholder="What happened?"
            value={text}
            onChange={(e) => setText(e.target.value)}
            maxLength={3000}
            rows={7}
            autoFocus={!isTouchDevice()}
            disabled={busy}
          />
          <input ref={fileRef} type="file" accept="image/*" multiple hidden onChange={pick} />
          {drafts.length > 0 && (
            <div className="lc-thumbs">
              {drafts.map((d) => (
                <div key={d.id} className="lc-thumb">
                  <img src={d.previewUrl} alt="" />
                  <button className="lc-thumb-x" onClick={() => removeDraft(d.id)} aria-label="Remove image" disabled={busy}>
                    <X size={13} strokeWidth={2.6} />
                  </button>
                  <input
                    className="lc-alt"
                    placeholder="Alt text"
                    value={d.alt}
                    onChange={(e) => setDrafts((ds) => ds.map((x) => (x.id === d.id ? { ...x, alt: e.target.value } : x)))}
                    maxLength={1000}
                    disabled={busy}
                  />
                </div>
              ))}
            </div>
          )}
          <p className="tiny muted" style={{ margin: 0 }}>
            {canAttach
              ? `Up to ${MAX_ENTRY_IMAGES} images. Photos are resized before upload and stored in your PDS, world-readable, like the text.`
              : 'Sign in to attach images.'}
            {!online && ' You’re offline: text still saves and syncs later; images need a connection.'}
          </p>
        </div>
      )}
    </Sheet>
  )
}
