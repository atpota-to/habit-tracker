// The workout card's "Change it first" (D2c): last session's rows as an
// inline form on the card, built from the dataset's own fields, so a lift can
// change before it is logged. Each row is saved as its own entry (addRow).
//
// The fields sit on the card's solid with the card-field look NoteInput uses
// (a dark wash, a 3:1 on-solid outline, white words): native inputs, labelled,
// with the required ones enforced before anything is written (data-map §2.10).
import { useEffect, useId, useRef, useState } from 'react'
import { AlertIcon, Button, IconButton, Icons } from '../../ui'
import { blankDraft, draftToFields, missingRequired, namingField, ratingOptions } from '../../utils/dataset.js'
import s from './Checkin.module.css'

let seq = 0
const rowId = () => `r${++seq}`

/**
 * Props
 *   fields      the dataset's #field defs
 *   drafts      the starting rows, as dataset.js drafts ({ key: string | bool })
 *   onLog(rows) rows as lexicon fields[] arrays, one per row
 *   onCancel    back to the repeat view (omit when there is none)
 *   logWord     'Log' (a new answer) or 'Save' (a change)
 *   focusOnMount  opened by "Change it first": focus moves in, to the first
 *               field on desktop and to the form on a phone (a field there
 *               would open the keyboard over the rows)
 *   layout      'phone' | 'desktop' (desktop sets each row on one line)
 */
export default function WorkoutForm({ fields = [], drafts = [], onLog, onCancel, logWord = 'Log', busy = false, focusOnMount = false, layout = 'phone' }) {
  const id = useId()
  const [rows, setRows] = useState(() => (drafts.length ? drafts : [blankDraft(fields)]).map((d) => ({ id: rowId(), draft: { ...d } })))
  const [error, setError] = useState(null)
  const formRef = useRef(null)
  const namer = namingField(fields)

  useEffect(() => {
    if (!focusOnMount) return undefined
    const raf = requestAnimationFrame(() => {
      const form = formRef.current
      const first = layout === 'desktop' ? form?.querySelector('input, select') : null
      ;(first || form)?.focus({ preventScroll: layout === 'desktop' })
    })
    return () => cancelAnimationFrame(raf)
    // Once, on mount.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const setValue = (rid, key, value) => {
    setError(null)
    setRows((list) => list.map((r) => (r.id === rid ? { ...r, draft: { ...r.draft, [key]: value } } : r)))
  }
  const addRow = () => {
    const next = { id: rowId(), draft: blankDraft(fields) }
    setRows((list) => [...list, next])
    requestAnimationFrame(() => formRef.current?.querySelector(`[data-row="${next.id}"] input, [data-row="${next.id}"] select`)?.focus())
  }
  const removeRow = (rid, i) => {
    setRows((list) => list.filter((r) => r.id !== rid))
    requestAnimationFrame(() => {
      const left = formRef.current?.querySelectorAll('[data-row]')
      const target = left?.[Math.min(i, (left?.length || 1) - 1)]
      ;(target?.querySelector('input, select') || formRef.current?.querySelector('[data-add]'))?.focus()
    })
  }

  const rowName = (r, i) => String((namer && r.draft[namer.key]) || '').trim() || `Row ${i + 1}`
  const filled = rows.filter((r) => draftToFields(fields, r.draft).length > 0)

  const submit = (e) => {
    e.preventDefault()
    if (busy) return
    for (let i = 0; i < rows.length; i++) {
      const r = rows[i]
      if (!draftToFields(fields, r.draft).length) continue
      const missing = missingRequired(fields, r.draft)
      if (missing.length) {
        setError(`${rowName(r, i)} needs ${missing.map((m) => m.label.toLowerCase()).join(' and ')}.`)
        formRef.current?.querySelector(`[data-row="${r.id}"] [name="${missing[0].key}"]`)?.focus()
        return
      }
    }
    if (!filled.length) {
      setError('Fill in at least one row.')
      return
    }
    onLog?.(filled.map((r) => draftToFields(fields, r.draft)))
  }

  const n = filled.length
  return (
    <form ref={formRef} className={s.wForm} data-layout={layout} onSubmit={submit} noValidate tabIndex={-1} aria-label="Change the rows">
      <div className={s.wRows}>
        {rows.map((r, i) => (
          <fieldset key={r.id} className={s.wRow} data-row={r.id}>
            <legend className={namer ? 'sr' : s.wLegend}>{rowName(r, i)}</legend>
            <div className={s.wGrid}>
              {fields.map((f) => {
                const fid = `${id}-${r.id}-${f.key}`
                const label = `${f.label || f.key}${f.unit ? ` (${f.unit})` : ''}`
                const v = r.draft[f.key]
                const wide = f.type === 'text' || f.type === 'choice'
                if (f.type === 'toggle') {
                  return (
                    <label key={f.key} className={s.wCheck} htmlFor={fid}>
                      <input id={fid} name={f.key} type="checkbox" checked={!!v} onChange={(e) => setValue(r.id, f.key, e.target.checked)} />
                      {label}
                    </label>
                  )
                }
                const options = f.type === 'choice' ? (f.vocabulary || []).map((w) => ({ id: w, label: w })) : f.type === 'rating' ? ratingOptions(f) : null
                return (
                  <div key={f.key} className={s.wField} data-wide={wide ? '' : undefined}>
                    <label className={s.wLabel} htmlFor={fid}>
                      {label}
                      {f.required && <span className="sr"> (required)</span>}
                    </label>
                    {options ? (
                      <select id={fid} name={f.key} className={s.wInput} value={v ?? ''} onChange={(e) => setValue(r.id, f.key, e.target.value)}>
                        <option value="">Not set</option>
                        {options.map((o) => (
                          <option key={o.id} value={o.id}>
                            {o.label}
                          </option>
                        ))}
                      </select>
                    ) : (
                      <input
                        id={fid}
                        name={f.key}
                        className={s.wInput}
                        type="text"
                        inputMode={f.type === 'text' ? undefined : 'decimal'}
                        autoComplete="off"
                        value={v ?? ''}
                        aria-required={f.required || undefined}
                        onChange={(e) => setValue(r.id, f.key, e.target.value)}
                      />
                    )}
                  </div>
                )
              })}
            </div>
            {rows.length > 1 && (
              <IconButton
                className={s.wRemove}
                variant="wash"
                label={`Remove ${rowName(r, i)}`}
                icon={<Icons.close size={18} />}
                onClick={() => removeRow(r.id, i)}
              />
            )}
          </fieldset>
        ))}
      </div>
      <Button variant="on-solid-outline" size="sm" icon={<Icons.plus size={18} />} onClick={addRow} data-add="">
        Add a row
      </Button>
      {error && (
        <p className={s.wError} role="alert">
          <AlertIcon />
          {error}
        </p>
      )}
      <div className={s.wActions}>
        {onCancel && (
          <Button variant="on-solid-outline" size="sm" onClick={onCancel}>
            Cancel
          </Button>
        )}
        <Button variant="on-solid" type="submit" full busy={busy}>
          {n === 0 ? logWord : n === 1 ? `${logWord} 1 row` : `${logWord} ${n} rows`}
        </Button>
      </div>
    </form>
  )
}
