// The workout card's "Change it first" (D2c): last session's rows as an
// inline form on the card, built from the dataset's own fields, so a lift can
// change before it is logged. Each row is saved as its own entry (addRow).
//
// The fields sit on the card's solid with the card-field look NoteInput uses
// (a dark wash, a 3:1 on-solid outline, white words): native inputs, labelled,
// with the required ones enforced before anything is written (data-map §2.10).
//
// A private column whose value can't be written here (D-26: spaces off on
// this device, hooks/usePrivateInputLocks.js) is locked on every row: read
// only and empty, still focusable, with its reason under it. Its rows log
// nothing of it, and the required check skips it.
//
// A workout (D-28, P8.5; `sport`, workout.js#sportOf) is the same form in its
// sport's words: each row is a run ("Run", "Run 2", "Add another run", "Log
// the run", "Log 2 runs"), its columns in the workout's order (Distance and
// Moving time first), and its moving time one text field taking h:mm:ss,
// mm:ss or minutes (read and written through utils/dataset.js, so a row
// stores whole seconds); a time that doesn't read stops the log with its
// reason. Lifts and plain forms are drawn as they were.
import { useEffect, useId, useRef, useState } from 'react'
import { AlertIcon, Button, IconButton, Icons } from '../../ui'
import { blankDraft, draftToFields, missingRequired, movingError, namingField, ratingOptions, rowToDraft, unheldFigures } from '../../utils/dataset.js'
import { countWords, isMovingField, orderedColumns, sportOf } from '../../utils/workout.js'
import { figureUnit, isMeasured, storedToDisplayNumber } from '../../utils/figures.js'
import { inputText, typedToStored } from '../../utils/figureHelpers.js'
import { viewerSystem } from '../../utils/units.js'
import { heldDraft, lockedKeys, unlockedDefs } from '../../utils/rowLocks.js'
import { usePrivateInputLocks } from '../../hooks/usePrivateInputLocks.js'
import s from './Checkin.module.css'

let seq = 0
const rowId = () => `r${++seq}`

/**
 * Props
 *   tracker     the dataset's record: a measured column is labelled and typed
 *               in the reader's unit ("Weight (lb)")
 *   fields      the dataset's #field defs
 *   drafts      the starting rows, as dataset.js drafts ({ key: string | bool })
 *   seeds       the entries those drafts were read from, row for row: a
 *               measured cell left as it read keeps its stored figure (a new
 *               row has none)
 *   onLog(rows) rows as lexicon fields[] arrays, one per row
 *   onCancel    back to the repeat view (omit when there is none)
 *   logWord     'Log' (a new answer) or 'Save' (a change)
 *   focusOnMount  opened by "Change it first": focus moves in, to the first
 *               field on desktop and to the form on a phone (a field there
 *               would open the keyboard over the rows)
 *   layout      'phone' | 'desktop' (desktop sets each row on one line)
 *   sport       a workout's sport (workout.js#sportOf; CardInput passes it):
 *               its words and its columns' order; null for any other form
 */
export default function WorkoutForm({
  tracker = null,
  fields = [],
  drafts = [],
  seeds = [],
  onLog,
  onCancel,
  logWord = 'Log',
  busy = false,
  focusOnMount = false,
  layout = 'phone',
  sport = sportOf(tracker),
}) {
  const id = useId()
  // The card's rows are new answers, or this check-in's own answered again:
  // a locked column stays empty on each (nothing of it is written here).
  // Answered again (Save), the rows are stored ones, so an edit before this
  // session has read the private parts locks a private column with "…which
  // hasn’t loaded yet.", as the log sheet's edit does: a row without its
  // part decides (its private values may be in a part not read yet).
  const edited = logWord === 'Save' ? seeds.find((e) => e && !e.part) || seeds.find(Boolean) || null : null
  const locks = usePrivateInputLocks(tracker, edited)
  const [rows, setRows] = useState(() =>
    (drafts.length ? drafts : [blankDraft(fields)]).map((d, i) => ({ id: rowId(), draft: heldDraft({ ...d }, blankDraft(fields), locks), seed: (drafts.length && seeds[i]) || null })),
  )
  const [error, setError] = useState(null)
  // The row whose moving time didn't read (P8.5), marked invalid until it changes.
  const [badMoving, setBadMoving] = useState(null)
  const formRef = useRef(null)
  const namer = namingField(fields)
  // A workout draws its columns in its own order; any other form in the record's.
  const columns = sport ? orderedColumns(tracker) : fields

  // A change of system while the form is up (a resync bringing the account's
  // Units choice) moves each measured cell into it through its stored integer
  // (the row's seed when the cell still reads as it did), as the log sheet
  // does, rather than saving it as if typed in the new one.
  const system = viewerSystem()
  const heldSystem = useRef(system)
  useEffect(() => {
    const was = heldSystem.current
    heldSystem.current = system
    if (!tracker || was === system) return
    setRows((list) =>
      list.map((r) => {
        let next = null
        for (const f of fields) {
          const field = { field: f.key }
          if (!isMeasured(tracker, field)) continue
          const val = r.draft[f.key]
          if (String(val ?? '').trim() === '' || Number.isNaN(Number(val))) continue
          const seedFv = (r.seed?.value?.fields || []).find((x) => x && x.key === f.key)
          const seeds = seedFv && seedFv.value != null ? [{ stored: Number(seedFv.value) }] : []
          const stored = typedToStored(tracker, Number(val), { ...field, system: was, seeds })
          if (stored == null) continue
          next = next || { ...r.draft }
          next[f.key] = inputText(tracker, storedToDisplayNumber(tracker, stored, { ...field, system }), { ...field, system })
        }
        return next ? { ...r, draft: next } : r
      }),
    )
    // Only when the system changes.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [system])

  // A column that locks empties on every row; one that unlocks takes its
  // row's value back (the row it was read from, else nothing). A form with
  // no locked column never runs this.
  const heldLocks = useRef(locks)
  const lockSig = lockedKeys(locks).join('\n')
  useEffect(() => {
    const was = lockedKeys(heldLocks.current)
    heldLocks.current = locks
    if (!was.length && !lockSig) return
    const blank = blankDraft(fields)
    const opened = was.filter((k) => !locks[k])
    setRows((list) =>
      list.map((r) => {
        // The row as the store holds it now (joined with its part once read), else the one it was read from.
        const seed = r.seed ? seeds.find((e) => e?.rkey && e.rkey === r.seed.rkey) || r.seed : null
        const back = opened.length && seed ? heldDraft(r.draft, rowToDraft(fields, seed, { tracker }), null, opened) : r.draft
        const draft = heldDraft(back, blank, locks)
        const nextSeed = opened.length ? seed : r.seed
        return draft === r.draft && nextSeed === r.seed ? r : { ...r, draft, seed: nextSeed }
      }),
    )
    // Only when the locks change.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [lockSig])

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
    setBadMoving(null)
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

  const rowName = (r, i) => String((namer && r.draft[namer.key]) || '').trim() || (sport ? (i ? `${sport.label} ${i + 1}` : sport.label) : `Row ${i + 1}`)
  // A locked column is skipped: never written, never required.
  const openDefs = unlockedDefs(fields, locks)
  const fieldsOf = (r) => draftToFields(openDefs, r.draft, { tracker, seed: r.seed })
  const filled = rows.filter((r) => fieldsOf(r).length > 0)

  const submit = (e) => {
    e.preventDefault()
    if (busy) return
    // A moving time that doesn't read (a workout's): nothing is logged until it does.
    for (let i = 0; sport && i < rows.length; i++) {
      const r = rows[i]
      const bad = movingError(openDefs, r.draft, { tracker })
      if (!bad) continue
      setError(rows.length > 1 ? `${rowName(r, i)}: ${bad}` : bad)
      setBadMoving(r.id)
      formRef.current?.querySelector(`[data-row="${r.id}"] [name="moving"]`)?.focus()
      return
    }
    for (let i = 0; i < rows.length; i++) {
      const r = rows[i]
      const opts = { tracker, seed: r.seed }
      if (!fieldsOf(r).length && !unheldFigures(openDefs, r.draft, opts).length) continue
      const missing = missingRequired(openDefs, r.draft, opts)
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
    onLog?.(filled.map(fieldsOf))
  }

  const n = filled.length
  const errId = `${id}-error`
  // "Log the run", "Log 2 runs"; a form's "Log 1 row", "Log 2 rows".
  const submitLabel = sport ? (n <= 1 ? `${logWord} the ${sport.noun}` : `${logWord} ${countWords(n, sport)}`) : n === 0 ? logWord : n === 1 ? `${logWord} 1 row` : `${logWord} ${n} rows`
  return (
    <form
      ref={formRef}
      className={s.wForm}
      data-layout={layout}
      data-mode={sport ? 'workout' : undefined}
      onSubmit={submit}
      noValidate
      tabIndex={-1}
      aria-label={sport ? `Change the ${sport.plural}` : 'Change the rows'}
    >
      <div className={s.wRows}>
        {rows.map((r, i) => (
          <fieldset key={r.id} className={s.wRow} data-row={r.id}>
            {/* A workout's one row needs no name over it: the card's question is its heading. */}
            <legend className={namer || (sport && rows.length < 2) ? 'sr' : s.wLegend}>{rowName(r, i)}</legend>
            <div className={s.wGrid}>
              {columns.map((f) => {
                const fid = `${id}-${r.id}-${f.key}`
                const moving = isMovingField(tracker, f)
                // Moving time reads as a clock, so it names no unit.
                const unit = moving ? '' : tracker ? figureUnit(tracker, { field: f.key }) : f.unit
                const label = moving ? 'Moving time' : `${f.label || f.key}${unit ? ` (${unit})` : ''}`
                const v = r.draft[f.key]
                const wide = f.type === 'text' || f.type === 'choice'
                const lock = locks[f.key]
                if (lock) {
                  // Spec §8's lock: read only and empty, still focusable, the reason under it (a whole line, so it reads).
                  return (
                    <div key={f.key} className={s.wField} data-wide="" data-locked="">
                      <label className={s.wLabel} htmlFor={fid}>
                        {label}
                      </label>
                      <input id={fid} name={f.key} className={s.wInput} type="text" value="" readOnly aria-disabled="true" aria-describedby={`${fid}-lock`} />
                      <p id={`${fid}-lock`} className={s.wLock}>
                        {lock}
                      </p>
                    </div>
                  )
                }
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
                    ) : moving ? (
                      <input
                        id={fid}
                        name={f.key}
                        className={s.wInput}
                        type="text"
                        autoComplete="off"
                        placeholder="h:mm:ss"
                        value={v ?? ''}
                        aria-required={f.required || undefined}
                        aria-invalid={badMoving === r.id || undefined}
                        aria-describedby={badMoving === r.id ? errId : undefined}
                        onChange={(e) => setValue(r.id, f.key, e.target.value)}
                      />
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
        {sport ? `Add another ${sport.noun}` : 'Add a row'}
      </Button>
      {error && (
        <p id={sport ? errId : undefined} className={s.wError} role="alert">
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
          {submitLabel}
        </Button>
      </div>
    </form>
  )
}
