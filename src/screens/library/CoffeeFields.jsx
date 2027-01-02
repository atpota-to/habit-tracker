// What the brew, beans and gear sheets share (D-82, P56): the coffee records
// joined, the sheet before its form can be drawn, a choice that can add a new
// one, the stars, and the foot and the lines under a form.
import { useEffect, useId, useMemo, useState } from 'react'
import { Button, FieldLabel, PrivacyNote, ResponsiveSheet, Select, StarRating } from '../../ui'
import { useLibrarySheet } from '../../hooks/useLibrarySheet.js'
import { loadLibrary } from '../../state/libraryStore.js'
import { networkAccount } from '../../state/trackerStore.js'
import { coffeeBook } from '../../utils/coffee.js'
import { ADD_NEW, arabicaUrl } from '../../utils/coffeeEdit.js'
import { LIBRARY_WORDS } from '../../utils/library.js'
import { starWords } from '../../utils/format.js'
import { AccessButton, AccessLine } from './LibraryAccess.jsx'
import c from './Library.module.css'

const W = LIBRARY_WORDS.coffee

/**
 * A coffee sheet's state: useLibrarySheet's, the records joined (`book`, null
 * until they are read), the record being edited, and the form. `start(book,
 * record)` makes the form, once, when they are here. `from` is the record it
 * was made from: a read landing behind it may bring a newer one, changed in
 * Arabica, and the save names the one the form came from, so the host refuses
 * what would write over that change; a save that failed has read again, and
 * goes by the newest.
 */
export function useCoffeeSheet(trackerUri, { uri = null, collection, onClose, start }) {
  const [form, setForm] = useState(null)
  const [from, setFrom] = useState(null)
  const [touched, setTouched] = useState(false)
  const [tried, setTried] = useState(false)
  const sheet = useLibrarySheet(trackerUri, { uri, onClose, dirty: touched })
  const { records, status } = sheet.entry
  const book = useMemo(() => (status === 'ready' && records ? coffeeBook(records) : null), [status, records])
  const record = (uri && records?.[collection]?.find((r) => r.uri === uri)) || null
  useEffect(() => {
    if (form || !book || (uri && !record)) return
    setForm(start(book, record))
    setFrom(record)
  }, [form, book, uri, record, start])
  const edit = (change) => {
    setForm((f) => (typeof change === 'function' ? change(f) : { ...f, ...change }))
    setTouched(true)
  }
  const save = async (plan, done) => {
    const did = networkAccount()?.did
    if (!did) return false
    const ok = await sheet.run(plan(did, from || record), done)
    if (!ok) setFrom(null)
    return ok
  }
  const blocked = sheet.online ? '' : 'You’re offline. Saving to Arabica needs a connection.'
  // What stands in the form's place: its records still to come, gone, or a
  // first save this account has to allow, asked before anything is typed
  // (the way there reloads the page).
  const before = uri && book && !record && !form ? 'gone' : !form ? (status === 'ready' ? 'loading' : status) : !uri && sheet.access.allowed === false && !touched ? 'allow' : null
  return { ...sheet, book, record, from: from || record, form, edit, save, blocked, before, tried, setTried, editing: !!uri }
}

/** The sheet while there is no form to draw (useCoffeeSheet's `before`). */
export function BeforeForm({ sheet, title, gone, open, onClose }) {
  const { before, access, online } = sheet
  const words = {
    gone,
    offline: W.offline,
    error: `${W.failed}.`,
    allow: `${W.access} You’ll go to your account’s own page, then come back here.`,
  }[before]
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={title}
      footer={
        <div className={c.footer}>
          <Button variant="secondary" onClick={onClose}>
            {before === 'allow' ? 'Not now' : 'Close'}
          </Button>
          {before === 'error' && <Button onClick={() => loadLibrary('coffee', { force: true })}>Try again</Button>}
          {before === 'allow' && <AccessButton app="Arabica" access={access} disabled={!online} />}
        </div>
      }
    >
      <div className={c.body}>
        <p className={c.status} role="status">
          {(before === 'allow' && access.error) || words || `${W.loading}…`}
        </p>
        {before === 'allow' && <PrivacyNote kind="public">{W.kept}</PrivacyNote>}
      </div>
    </ResponsiveSheet>
  )
}

/** A form's foot: Delete on an edit that may (`onDelete`), then Save, or the way to allow it. */
export function CoffeeFooter({ sheet, label, problemId, said, onSave, onDelete = null }) {
  const { saving, needsAccess, online, access } = sheet
  return (
    <div className={c.footer}>
      {onDelete && (
        <Button variant="secondary" onClick={onDelete} disabled={saving || needsAccess || !online}>
          Delete
        </Button>
      )}
      {needsAccess ? (
        <AccessButton app="Arabica" access={access} disabled={!online} />
      ) : (
        <Button full busy={saving} busyLabel="Saving" disabled={!online} aria-describedby={said ? problemId : undefined} onClick={onSave}>
          {label}
        </Button>
      )}
    </div>
  )
}

/** The lines that end a form: its page on Arabica, the grant still to give, what stops a save, and who can see it. */
export function CoffeeNotes({ sheet, uri, said, problemId }) {
  const href = arabicaUrl(uri)
  return (
    <>
      {href && (
        <Button variant="text" size="sm" className={c.headLink} href={href} target="_blank" rel="noopener noreferrer">
          Open in Arabica
        </Button>
      )}
      {sheet.needsAccess && <AccessLine words={W.access} access={sheet.access} />}
      {said && (
        <p id={problemId} className={c.problem} role="status">
          {said}
        </p>
      )}
      <PrivacyNote kind="public">{W.kept}</PrivacyNote>
    </>
  )
}

/** Delete one, asked first. */
export function ConfirmDelete({ open, title, text, onClose, onDelete }) {
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={title}
      description={text}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Keep it
          </Button>
          <Button full data-final="" onClick={onDelete}>
            Delete
          </Button>
        </>
      }
    />
  )
}

/** A select among the sheet's fields, under its label. */
export function Pick({ label, note, value, options, onChange }) {
  const id = useId()
  const labelId = `${id}-label`
  return (
    <div className={c.pick}>
      <FieldLabel id={labelId} htmlFor={id} note={note}>
        {label}
      </FieldLabel>
      <Select id={id} aria-labelledby={labelId} look="field" value={value} options={options} onChange={onChange} />
    </div>
  )
}

/**
 * One of yours, or a new one: the select, and under it the fields of the new
 * one while that is what's picked. With none to pick from (only Add in the
 * list) the fields stand alone.
 */
export function PickOrAdd({ label, note, value, options, onChange, children }) {
  const only = options.length === 1 && options[0].value === ADD_NEW
  return (
    <div className={c.added}>
      {!only && <Pick label={label} note={note} value={value} options={options} onChange={onChange} />}
      {value === ADD_NEW && children}
    </div>
  )
}

/** Your stars, half a star at a time, with a way to take them off. */
export function Stars({ value, onChange }) {
  const id = useId()
  return (
    <div className={c.stars}>
      <FieldLabel id={id} note="optional">
        Your stars
      </FieldLabel>
      <div className={c.starsRow}>
        <StarRating labelledBy={id} value={value} onChange={onChange} />
        {value ? (
          <Button variant="text" size="sm" onClick={() => onChange(null)} aria-label={`Clear your stars, ${starWords(value)}`}>
            Clear
          </Button>
        ) : null}
      </div>
    </div>
  )
}
