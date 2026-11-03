// The area page's sheets (P8.4; not drawn: built from FolderTools' and
// GroupPage's sheets):
//
//   AddSheet      Add to <area>: your trackers and challenges not in it, as
//                 checkboxes, searched as Trackers' search does (names and
//                 descriptions); a tracker kept in your private space says so
//   DetailsSheet  Edit details: the area's name and its description
//   DeleteSheet   Delete the <area> area? Its trackers stay, with everything logged
//
// Each writes through hooks/useArea.js, at once and offline first.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Button, Checkbox, CheckboxList, Field, ResponsiveSheet, SearchField, TextArea } from '../../ui'
import { AREA_DESCRIPTION_MAX, AREA_NAME_MAX, cleanDetails } from '../../hooks/useArea.js'
import { isTouchDevice } from '../../utils/device.js'
import s from './Area.module.css'

/**
 * Add to <area>. `candidates(query)` is useArea's; `onAdd(uris)` adds the
 * ticked ones in the order offered.
 */
export function AddSheet({ open, onClose, areaName, candidates, onAdd }) {
  const [query, setQuery] = useState('')
  const [chosen, setChosen] = useState(() => new Set())
  const [busy, setBusy] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const searchRef = useRef(null)

  // Each opening starts afresh.
  useEffect(() => {
    if (!open) return
    setQuery('')
    setChosen(new Set())
  }, [open])

  const all = useMemo(() => (open ? candidates('') : []), [open, candidates])
  const shown = useMemo(() => (open && query.trim() ? candidates(query) : all), [open, query, candidates, all])
  // Ticked ones that are still on offer, in the order offered.
  const picked = all.filter((c) => chosen.has(c.uri))
  const count = picked.length

  const toggle = (uri, on) =>
    setChosen((set) => {
      const next = new Set(set)
      if (on) next.add(uri)
      else next.delete(uri)
      return next
    })
  const close = () => {
    if (!busy) onClose()
  }
  const add = async () => {
    if (busy || !count) return
    setBusy(true)
    try {
      await onAdd(picked.map((c) => c.uri))
      onClose()
    } finally {
      setBusy(false)
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={close}
      title={`Add to ${areaName}`}
      initialFocus={touch || !all.length ? undefined : searchRef}
      footer={
        <>
          <Button variant="secondary" onClick={close} disabled={busy}>
            Cancel
          </Button>
          <Button full onClick={add} busy={busy} busyLabel="Adding" disabled={!count}>
            {count ? `Add ${count}` : 'Add'}
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        {all.length ? (
          <>
            <SearchField
              ref={searchRef}
              size="sm"
              label="Search trackers"
              placeholder="Search trackers"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              onClear={() => setQuery('')}
            />
            {shown.length ? (
              <CheckboxList legend={`Trackers and challenges to add to ${areaName}`} hideLegend>
                {shown.map((c) => (
                  <Checkbox
                    key={c.uri}
                    row
                    label={c.record?.value?.name || (c.kind === 'challenge' ? 'A challenge' : 'Untitled')}
                    description={c.private ? 'Private space' : c.kind === 'challenge' ? 'Challenge' : undefined}
                    checked={chosen.has(c.uri)}
                    onChange={(e) => toggle(c.uri, e.target.checked)}
                  />
                ))}
              </CheckboxList>
            ) : (
              <p className={s.sheetNote} role="status">
                {`Nothing matches “${query.trim()}”.`}
              </p>
            )}
          </>
        ) : (
          <p className={s.sheetNote}>Everything you have is in this area.</p>
        )}
      </div>
    </ResponsiveSheet>
  )
}

/** Edit details: the name (required) and the description. `onSave(details)` resolves true once written. */
export function DetailsSheet({ open, onClose, folder, onSave }) {
  const [name, setName] = useState('')
  const [description, setDescription] = useState('')
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const nameRef = useRef(null)
  const formId = useId()

  // Each opening starts from the area as it is now.
  useEffect(() => {
    if (!open) return
    setName(folder?.value?.name || '')
    setDescription(folder?.value?.description || '')
    setTried(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, folder?.uri])

  const clean = cleanDetails({ name, description })
  const blocker = clean.name ? '' : 'Give the area a name'
  const close = () => {
    if (!busy) onClose()
  }
  const save = async (e) => {
    e?.preventDefault?.()
    if (busy) return
    if (blocker) {
      setTried(true)
      nameRef.current?.focus()
      return
    }
    setBusy(true)
    try {
      if (await onSave(clean)) onClose()
    } finally {
      setBusy(false)
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={close}
      title="Edit details"
      initialFocus={touch ? undefined : nameRef}
      footer={
        <>
          <Button variant="secondary" onClick={close} disabled={busy}>
            Cancel
          </Button>
          {/* Pressed without a name, the name field says why (its error) and takes focus. */}
          <Button type="submit" form={formId} full busy={busy} busyLabel="Saving">
            Save
          </Button>
        </>
      }
    >
      <form id={formId} className={s.sheetBody} onSubmit={save} noValidate>
        <Field
          ref={nameRef}
          label="Name"
          value={name}
          maxLength={AREA_NAME_MAX}
          autoComplete="off"
          error={tried && blocker ? blocker : undefined}
          onChange={(e) => setName(e.target.value)}
        />
        <TextArea label="Description" note="optional" value={description} maxLength={AREA_DESCRIPTION_MAX} rows={3} onChange={(e) => setDescription(e.target.value)} />
      </form>
    </ResponsiveSheet>
  )
}

/**
 * Delete the <area> area? `trackers` is how many trackers it holds (they
 * stay); `onDelete()` deletes it and leaves the page.
 */
export function DeleteSheet({ open, onClose, areaName, trackers = 0, onDelete }) {
  const [busy, setBusy] = useState(false)
  const close = () => {
    if (!busy) onClose()
  }
  const remove = async () => {
    if (busy) return
    setBusy(true)
    try {
      await onDelete()
    } finally {
      setBusy(false)
    }
  }
  const stay = trackers === 1 ? 'Its tracker stays, with everything logged. ' : trackers > 1 ? `Its ${trackers} trackers stay, with everything logged. ` : ''
  return (
    <ResponsiveSheet
      open={open}
      onClose={close}
      title={`Delete the ${areaName} area?`}
      description={`${stay}Only the area goes.`}
      footer={
        <>
          <Button variant="secondary" onClick={close} disabled={busy}>
            Keep it
          </Button>
          <Button full busy={busy} busyLabel="Deleting" onClick={remove}>
            Delete area
          </Button>
        </>
      }
    />
  )
}
