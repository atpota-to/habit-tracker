import { useState, useEffect, useRef } from 'react'
import { ImagePlus, X } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Btn from './grain/Btn.jsx'
import { TextField } from './grain/Field.jsx'
import Select from './grain/Select.jsx'
import Toggle from './grain/Toggle.jsx'
import Avatar from './grain/Avatar.jsx'
import { Group } from './grain/Row.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, addRow } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { toStored } from '../utils/scale.js'
import { uploadEntryImages, MAX_ENTRY_IMAGES } from '../utils/images.js'
import { isTouchDevice } from '../utils/device.js'

function blankDraft(fields) {
  const d = {}
  for (const f of fields) d[f.key] = f.type === 'toggle' ? false : ''
  return d
}

// Assemble the lexicon fields[] from the editable draft (R15: a dataset row has
// NO top-level value; each datum rides fields[]).
function draftToFields(fields, draft) {
  const out = []
  for (const f of fields) {
    const val = draft[f.key]
    if (f.type === 'toggle') out.push({ key: f.key, value: val ? 1 : 0 })
    else if (f.type === 'text') {
      if (String(val).trim()) out.push({ key: f.key, text: String(val).trim() })
    } else if (f.type === 'choice') {
      if (val) out.push({ key: f.key, choice: val })
    } else if (String(val).trim() !== '' && !Number.isNaN(Number(val))) {
      out.push({ key: f.key, value: toStored(Number(val), f.scale || 0) })
    }
  }
  return out
}

const fieldLabel = (f) => `${f.label || f.key}${f.unit ? ` (${f.unit})` : ''}${f.required ? ' *' : ''}`

// A number / rating / duration column holds two or three characters. Given the
// whole 358px row each, a four-field schema (exercise, sets, reps, weight) ran
// 350px of form before the note — the primary control was two scrolls away at
// 320px. Consecutive narrow fields share a `.g-cols-3` grid instead (a 136px
// floor, so it stays two-up at 320 and never cuts a label); text, choice and
// toggle keep the full width they need.
const NARROW = new Set(['number', 'rating', 'duration'])

function groupFields(fields) {
  const out = []
  for (const f of fields) {
    const last = out[out.length - 1]
    if (NARROW.has(f.type || 'number')) {
      if (last?.narrow) last.items.push(f)
      else out.push({ narrow: true, items: [f] })
    } else out.push({ narrow: false, items: [f] })
  }
  return out
}

// The Structured (dataset) composer: one row per schema field + an optional
// note and up to four images. Text-only rows ride the offline outbox; images
// need a connection (the record embeds server blob refs).
export default function FormComposerSheet({ open, uri, onClose }) {
  const { oauthClient, isAuthenticated } = useAuth()
  const { trackers } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const fields = tracker?.value?.fields || []

  const [draft, setDraft] = useState({})
  const [note, setNote] = useState('')
  const [drafts, setDrafts] = useState([]) // image drafts [{ id, file, previewUrl, alt }]
  const [busy, setBusy] = useState(false)
  const fileRef = useRef(null)

  // Seed the field draft when the sheet opens onto a tracker.
  useEffect(() => {
    if (open && tracker) setDraft(blankDraft(fields))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, uri])

  useEffect(() => {
    if (open) return
    const t = setTimeout(() => {
      setDraft({})
      setNote('')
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
  const setField = (k, v) => setDraft((d) => ({ ...d, [k]: v }))

  const pick = (e) => {
    const files = [...(e.target.files || [])].filter((f) => f.type.startsWith('image/'))
    e.target.value = ''
    if (!files.length) return
    setDrafts((ds) => {
      const room = MAX_ENTRY_IMAGES - ds.length
      if (files.length > room) pushToast(`Up to ${MAX_ENTRY_IMAGES} images per row.`, 'info')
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

  const built = draftToFields(fields, draft)
  const canSubmit = built.length > 0 && !busy

  const submit = async () => {
    if (!tracker || !canSubmit) return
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
      const res = await addRow(tracker, { fields: built, note: note.trim() || undefined, images })
      if (res?.ok) {
        pushToast('Row added', 'success', 2000)
        openDetail(tracker.uri)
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
      <Btn variant="primary" className="g-grow" onClick={submit} disabled={!canSubmit}>
        {busy ? (drafts.length ? 'Uploading…' : 'Adding…') : 'Add row'}
      </Btn>
    </div>
  )

  return (
    <Sheet open={open} onClose={onClose} title={tracker?.value?.name || 'New row'} footer={tracker ? footer : null}>
      {tracker && (
        // g-mt-4: the sheet body has no top padding, so a form's first field
        // label sat with its cap-height flush on the head's hairline.
        <div className="g-stack g-mt-4">
          {fields.length === 0 && (
            <p className="g-lede">
              This tracker has no columns yet. Add them in the tracker’s settings and rows can go here.
            </p>
          )}
          {groupFields(fields).map((grp) =>
            grp.narrow ? (
              <div className="g-cols-3" key={grp.items[0].key}>
                {grp.items.map((f) => (
                  <TextField
                    key={f.key}
                    label={fieldLabel(f)}
                    type="number"
                    inputMode="decimal"
                    value={draft[f.key] || ''}
                    onChange={(v) => setField(f.key, v)}
                    disabled={busy}
                  />
                ))}
              </div>
            ) : grp.items[0].type === 'toggle' ? (
              <Group key={grp.items[0].key}>
                <Toggle
                  label={fieldLabel(grp.items[0])}
                  checked={!!draft[grp.items[0].key]}
                  onChange={(v) => setField(grp.items[0].key, v)}
                  onLabel="Yes"
                  offLabel="No"
                  disabled={busy}
                />
              </Group>
            ) : grp.items[0].type === 'choice' ? (
              <Select
                key={grp.items[0].key}
                label={fieldLabel(grp.items[0])}
                value={draft[grp.items[0].key] || ''}
                onChange={(v) => setField(grp.items[0].key, v)}
                disabled={busy}
                options={[
                  { value: '', label: '—' },
                  ...(grp.items[0].vocabulary || []).map((c) => ({ value: c, label: c })),
                ]}
              />
            ) : (
              <TextField
                key={grp.items[0].key}
                label={fieldLabel(grp.items[0])}
                value={draft[grp.items[0].key] || ''}
                onChange={(v) => setField(grp.items[0].key, v)}
                maxLength={2000}
                disabled={busy}
              />
            ),
          )}

          <TextField
            label="Note"
            placeholder="Optional"
            multiline
            rows={2}
            value={note}
            onChange={setNote}
            maxLength={3000}
            disabled={busy}
            autoFocus={!isTouchDevice() && fields.length === 0}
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
          {/* One line, not the four-line paragraph that used to sit between the
              last field and the footer. */}
          <p className="g-lede">
            {!canAttach
              ? 'Sign in to attach images.'
              : !online
                ? 'You’re offline. The row saves now and syncs later; images need a connection.'
                : `Saved to your PDS, world-readable. Up to ${MAX_ENTRY_IMAGES} images, resized before upload.`}
          </p>
        </div>
      )}
    </Sheet>
  )
}
