import { useEffect, useRef, useState } from 'react'
import { useLocation } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Empty from './mt/Empty.jsx'
import { Section } from './mt/Row.jsx'
import Field, { TextInput, NumberInput, TextArea } from './mt/Field.jsx'
import EntryImages from './EntryImages.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useRecordUri } from '../hooks/useRecordUri.js'
import { useTrackers, addRow, editRow, deleteRow, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import { uploadEntryImages, MAX_ENTRY_IMAGES } from '../utils/images.js'
import { isTouchDevice } from '../utils/device.js'
import { blankDraft, draftToFields, fieldKeyLine, rowToDraft } from '../utils/soloBodyView.js'

/**
 * The dataset composer — MULTITRACK §H ("Form composer: fields as Field rows;
 * foot '+ Row'"): the page at `/profile/:actor/:nsid/:rkey/log` for a dataset
 * track (RecordLog.jsx picks it by the record's collection).
 *
 * One `Field` per column, by its type, and each one is the control the type
 * actually needs — never a widget:
 *
 *   number / duration → a figure line (`NumberInput`) with the unit beside it
 *   text              → a line
 *   choice            → `Words`, or a native select past about twelve options
 *   rating            → `Words` (its labels, else its numbers)
 *   toggle            → yes / no `Words`
 *
 * The row to EDIT rides the opener's hint (`openFormComposer(uri, rkey)` →
 * `{ type: 'formComposer', uri, rkey, from }`); with an rkey it edits that row
 * in place and can delete it, without one it adds a row (a cold link opens
 * fresh). A dataset row NEVER carries a top-level `value` (R15) —
 * `draftToFields` is the one place that rule lives, shared with the dataset
 * solo.
 */

// Past about twelve options a row of words is a wall, so the vocabulary
// becomes a native select wearing the input line (§C.5).
const SELECT_AT = 12

function ratingOptions(f) {
  const min = Number.isFinite(Number(f.min)) ? Number(f.min) : 1
  const max = Number.isFinite(Number(f.max)) ? Number(f.max) : 5
  const labels = Array.isArray(f.labels) ? f.labels : []
  const out = []
  for (let n = min; n <= max && out.length < 20; n++) {
    out.push({ id: String(n), label: labels[n - min] || String(n) })
  }
  return out
}

function FieldControl({ f, value, onChange, disabled }) {
  const k = fieldKeyLine(f)

  if (f.type === 'toggle') {
    return (
      <Field k={k} as="div">
        <Words
          value={value ? 'yes' : 'no'}
          onChange={(id) => onChange(id === 'yes')}
          options={[
            { id: 'no', label: 'No' },
            { id: 'yes', label: 'Yes' },
          ]}
          ariaLabel={k}
        />
      </Field>
    )
  }

  if (f.type === 'choice') {
    const vocab = f.vocabulary || []
    if (vocab.length > SELECT_AT) {
      return (
        <Field k={k}>
          <select
            className="mt-input"
            value={value || ''}
            disabled={disabled}
            onChange={(e) => onChange(e.target.value)}
          >
            <option value="">Not set</option>
            {vocab.map((c) => (
              <option key={c} value={c}>
                {c}
              </option>
            ))}
          </select>
        </Field>
      )
    }
    return (
      <Field k={k} as="div">
        <Words
          value={value || 'none'}
          onChange={(id) => onChange(id === 'none' ? '' : id)}
          options={[{ id: 'none', label: 'Not set' }, ...vocab.map((c) => ({ id: c, label: c }))]}
          ariaLabel={k}
        />
      </Field>
    )
  }

  if (f.type === 'rating') {
    return (
      <Field k={k} as="div">
        <Words
          value={String(value ?? '')}
          onChange={(id) => onChange(id)}
          options={ratingOptions(f)}
          ariaLabel={k}
        />
      </Field>
    )
  }

  if (f.type === 'text') {
    return (
      <Field k={k}>
        <TextInput
          value={value || ''}
          onChange={onChange}
          placeholder="Not set"
          maxLength={2000}
          disabled={disabled}
        />
      </Field>
    )
  }

  // number · duration — a duration column is a figure with a unit like any
  // other; the track names that unit, and "minutes" stands in when it has not.
  return (
    <Field k={k} k2={f.unit ? undefined : f.type === 'duration' ? 'minutes' : undefined}>
      <NumberInput value={value || ''} onChange={onChange} placeholder="Not set" disabled={disabled} />
    </Field>
  )
}

export default function FormComposerSheet() {
  const uri = useRecordUri()
  const hint = useLocation().state?.hint
  const fromHint = hint?.type === 'formComposer' ? hint : null
  const rkey = fromHint?.rkey || null
  // `from` opens in ADD mode with an earlier row's values already in the
  // fields — the solo foot's "Repeat <day>". It is never edited or deleted:
  // the page writes a NEW row through the same path "+ Row" uses.
  const from = !rkey && fromHint?.from ? fromHint.from : null
  const close = useClosePage(uri ? recordPathForUri(uri) : '/')
  const { oauthClient, isAuthenticated, session } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const fields = tracker?.value?.fields || []
  const entry = rkey && tracker ? (entriesByTracker[tracker.uri] || []).find((e) => e.rkey === rkey) : null
  const editing = !!entry
  const hasEntry = !!entry
  const hasTracker = !!tracker
  const seed = from && tracker ? (entriesByTracker[tracker.uri] || []).find((e) => e.rkey === from) : null

  const [draft, setDraft] = useState(() => {
    if (!tracker) return {}
    const source = entry || seed
    return source ? rowToDraft(fields, source) : blankDraft(fields)
  })
  const [note, setNote] = useState(() => entry?.value?.note || '')
  const [drafts, setDrafts] = useState([]) // image drafts
  const [busy, setBusy] = useState(false)
  const [confirm, setConfirm] = useState(false)
  const fileRef = useRef(null)

  // Prefill. Depend on PRESENCE, not identity: the track or the row can land
  // after the page (the DID in the address still resolving), but a background
  // resync must not clobber an edit.
  useEffect(() => {
    if (!tracker) return
    const source = entry || seed
    setDraft(source ? rowToDraft(fields, source) : blankDraft(fields))
    setNote(entry?.value?.note || '')
    setConfirm(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [uri, rkey, from, hasEntry, hasTracker])

  // The image previews are object URLs; give them back when the page goes.
  const draftsRef = useRef(drafts)
  draftsRef.current = drafts
  useEffect(() => () => draftsRef.current.forEach((d) => URL.revokeObjectURL(d.previewUrl)), [])

  const canAttach = isAuthenticated && !!oauthClient?.agent?.uploadBlob && !editing
  const online = typeof navigator === 'undefined' ? true : navigator.onLine
  const setField = (k, val) => setDraft((d) => ({ ...d, [k]: val }))

  const pick = (e) => {
    const files = [...(e.target.files || [])].filter((f) => f.type.startsWith('image/'))
    e.target.value = ''
    if (!files.length) return
    setDrafts((ds) => {
      const room = MAX_ENTRY_IMAGES - ds.length
      if (files.length > room) pushToast(`Up to ${MAX_ENTRY_IMAGES} images a row.`, 'info')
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
  const back = () => close()

  const submit = async () => {
    if (!tracker || !canSubmit) return
    setBusy(true)
    try {
      if (editing) {
        const res = await editRow(tracker, entry, { fields: built, note: note.trim() || undefined })
        if (res?.ok !== false) {
          pushToast('Row saved', 'success', 2000)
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
      const res = await addRow(tracker, { fields: built, note: note.trim() || undefined, images })
      if (res?.ok) {
        pushToast('Row added', 'success', 2000)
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
    await deleteRow(tracker, entry)
    pushToast('Row deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, entry) })
    back()
  }

  const foot = tracker ? (
    <>
      {editing ? (
        <Btn
          variant="text"
          size="s"
          className="mt-neg"
          onClick={() => (confirm ? remove() : setConfirm(true))}
          disabled={busy}
        >
          {confirm ? 'Delete it for good' : 'Delete row'}
        </Btn>
      ) : (
        <span />
      )}
      <Btn onClick={submit} disabled={!canSubmit}>
        {busy ? (drafts.length ? 'Uploading…' : 'Adding…') : editing ? 'Save row' : '+ Row'}
      </Btn>
    </>
  ) : null

  return (
    <PageFrame title={tracker?.value?.name || 'New row'} back="Solo" onClose={close} foot={foot} tabs={false}>
      {!tracker ? (
        <Empty
          title="Nothing to write to"
          copy="This form writes a row to one of your own dataset tracks, and this address isn’t one of them."
          action={<Btn onClick={close}>Back</Btn>}
        />
      ) : (
        <>
          <Section label={editing ? 'The row' : 'Columns'}>
            {fields.length === 0 ? (
              <p className="mt-sb-lede">
                This track has no columns yet. Name them in Settings and rows can go here.
              </p>
            ) : (
              fields.map((f) => (
                <FieldControl
                  key={f.key}
                  f={f}
                  value={draft[f.key]}
                  onChange={(val) => setField(f.key, val)}
                  disabled={busy}
                />
              ))
            )}
          </Section>

          <Section label="Note">
            <TextArea
              value={note}
              onChange={setNote}
              rows={2}
              placeholder="Optional"
              maxLength={3000}
              label="A note on this row"
              disabled={busy}
              autoFocus={!isTouchDevice() && fields.length === 0}
            />
          </Section>

          {editing ? (
            entry.value?.images?.length ? (
              <Section label="Images" note="attached when the row was added">
                <EntryImages did={session?.did} images={entry.value.images} size={72} />
              </Section>
            ) : null
          ) : (
            <Section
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
              {drafts.length > 0 ? (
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
              ) : null}
              <p className="mt-sb-lede">
                {!canAttach
                  ? 'Sign in to attach images.'
                  : !online
                    ? 'You are offline. The row saves now and syncs later; images need a connection.'
                    : `Up to ${MAX_ENTRY_IMAGES}, resized before they are uploaded. Every record is public on the network.`}
              </p>
            </Section>
          )}
        </>
      )}
    </PageFrame>
  )
}
