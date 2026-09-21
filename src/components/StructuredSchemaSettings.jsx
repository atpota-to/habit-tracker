import { useMemo, useState } from 'react'
import { serializeFields, numericFieldKeys } from './StructuredFieldBuilder.jsx'
import { serializeRollups } from './RollupEditor.jsx'
import RatingRangeEditor from './RatingRangeEditor.jsx'
import VocabularyEditor from './VocabularyEditor.jsx'
import PageFrame from './PageFrame.jsx'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import { Field, TextInput } from './mt/Field.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import { fieldDetail, fieldTypeWord, goalWords, lockNote, plural, rollupDetail } from '../utils/trackSettingsView.js'
import { parseRollupExpr } from '../utils/analytics.js'
import { updateTracker, entriesFor } from '../state/trackerStore.js'
import { generateRkey } from '../utils/tid.js'
import { pushToast } from '../state/toastStore.js'

/**
 * A dataset's columns and rollups — one row on the settings screen, and the
 * editor PAGE it links to (`/…/edit/fields`, Settings-Fields.dc.html; hosted
 * by RecordEdit through RecordEditSection).
 *
 * A row is one set of these fields, so the list reads in row order: a move
 * word, the name with what it holds, the type as a boxed tag, and Edit, which
 * opens that field's own settings in place.
 *
 * TYPES LOCK ONCE ROWS EXIST. Retyping a column, or changing its decimals or a
 * rating's bounds, would re-read values already written — so those rows print
 * LOCKED and the reason (rule 5) while naming, reordering, adding and rollups
 * stay open forever. Rollups are computed on this device from a whitelisted
 * expression (`utils/analytics.js#parseRollupExpr`), never stored and never
 * evaluated as code.
 */
const TYPES = [
  { id: 'number', label: 'Number' },
  { id: 'text', label: 'Text' },
  { id: 'choice', label: 'Choice' },
  { id: 'rating', label: 'Rating' },
  { id: 'duration', label: 'Duration' },
  { id: 'toggle', label: 'Yes / no' },
]
const TYPE_HELP = {
  number: 'A figure you can chart and add up.',
  text: 'Free words — never charted.',
  choice: 'One of a fixed set.',
  rating: 'A number inside a range.',
  duration: 'A length of time.',
  toggle: 'Counts as 1 or 0.',
}
const STEPS = [
  { id: '0', label: '1' },
  { id: '1', label: '0.1' },
  { id: '2', label: '0.01' },
  { id: '3', label: '0.001' },
]
const YESNO = [
  { id: 'no', label: 'Optional' },
  { id: 'yes', label: 'Required' },
]

const newField = () => ({
  id: generateRkey(),
  key: '',
  label: '',
  type: 'number',
  unit: '',
  scale: 0,
  rating: { min: 1, max: 5, labels: [] },
  vocabulary: [],
  required: false,
})

function fieldsToRows(fields) {
  return (fields || []).map((f) => ({
    id: generateRkey(),
    key: f.key || '',
    label: f.label || '',
    type: f.type || 'number',
    unit: f.unit || '',
    scale: f.scale || 0,
    rating: { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] },
    vocabulary: f.vocabulary || [],
    required: !!f.required,
  }))
}
function rollupsToRows(rollups) {
  return (rollups || []).map((r) => ({
    id: generateRkey(),
    key: r.key || '',
    label: r.label || '',
    expr: r.expr || '',
  }))
}

/** True when the expression parses cleanly against the available keys. */
function validExpr(expr, keys) {
  if (!expr || !expr.trim()) return false
  try {
    return !!parseRollupExpr(expr, keys)
  } catch {
    return false
  }
}

/** The Fields row of the settings page: it opens the editor page. */
export default function StructuredSchemaSettings({ tracker }) {
  const v = tracker.value || {}
  const storedFields = v.fields || []
  const storedRollups = v.rollups || []

  const summary = useMemo(() => {
    const bits = [plural(storedFields.length, 'field', 'fields')]
    if (storedRollups.length) bits.push(plural(storedRollups.length, 'rollup', 'rollups'))
    return bits.join(' · ')
  }, [storedFields.length, storedRollups.length])

  return (
    <Row
      k="Fields"
      v={summary}
      t="›"
      to={recordPathForUri(tracker.uri, 'edit/fields')}
      ariaLabel="Edit the fields and rollups"
    />
  )
}

/**
 * The fields editor as a PAGE — `/…/edit/fields` (RecordEditSection).
 *
 * The bar reads "‹ Settings · FIELDS · STRENGTH LOG" with the Save word at the
 * right; the dock's action row is the sheet's old foot — the field and rollup
 * count at the left, "Save the fields" (or "Done" while nothing has changed)
 * under the thumb at the right. The draft lives on this page: leaving by
 * ‹ Settings discards it, saving writes the record and goes back.
 *
 * @param {object} tracker
 * @param {Array} [entries]   the track's rows (RecordEdit passes them)
 * @param {string} [uri]      the track's at-uri (defaults to tracker.uri)
 */
export function FieldsEditor({ tracker, entries, uri }) {
  const close = useClosePage(recordPathForUri(uri || tracker.uri, 'edit'))
  const v = tracker.value || {}
  const [rows, setRows] = useState(() => fieldsToRows(v.fields))
  const [rollups, setRollups] = useState(() => rollupsToRows(v.rollups))
  const [dirty, setDirty] = useState(false)
  const [editing, setEditing] = useState(null) // a field row id
  const [editingRollup, setEditingRollup] = useState(null)

  const count = (entries ?? entriesFor(tracker.uri)).length
  const hasEntries = count > 0
  const fieldKeys = numericFieldKeys(rows)

  const patch = (id, p) => {
    setRows((rs) => rs.map((f) => (f.id === id ? { ...f, ...p } : f)))
    setDirty(true)
  }
  const moveField = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= rows.length) return
    const next = rows.slice()
    ;[next[i], next[j]] = [next[j], next[i]]
    setRows(next)
    setDirty(true)
  }
  const removeField = (id) => {
    setRows((rs) => rs.filter((f) => f.id !== id))
    setEditing(null)
    setDirty(true)
  }
  const addField = () => {
    const f = newField()
    setRows((rs) => [...rs, f])
    setEditing(f.id)
    setDirty(true)
  }

  const patchRollup = (id, p) => {
    setRollups((rs) => rs.map((r) => (r.id === id ? { ...r, ...p } : r)))
    setDirty(true)
  }
  const addRollup = () => {
    const r = { id: generateRkey(), key: '', label: '', expr: '' }
    setRollups((rs) => [...rs, r])
    setEditingRollup(r.id)
    setDirty(true)
  }
  const removeRollup = (id) => {
    setRollups((rs) => rs.filter((r) => r.id !== id))
    setEditingRollup(null)
    setDirty(true)
  }

  const save = () => {
    const fields = serializeFields(rows)
    if (!fields.length) {
      pushToast('A dataset needs at least one field', 'error')
      return
    }
    updateTracker(tracker, {
      fields,
      rollups: serializeRollups(
        rollups,
        fields.filter((f) => ['number', 'rating', 'duration', 'toggle'].includes(f.type)).map((f) => f.key),
      ),
    })
    setDirty(false)
    pushToast('Fields saved')
    close()
  }

  const goalRead = goalWords(tracker)

  const foot = (
    <>
      <span className="mt-meta mt-dim">
        {plural(rows.length, 'field', 'fields')} · {plural(rollups.length, 'rollup', 'rollups')}
      </span>
      <Btn onClick={dirty ? save : close}>{dirty ? 'Save the fields' : 'Done'}</Btn>
    </>
  )

  return (
    <PageFrame
      title={`Fields · ${v.name || 'Track'}`}
      back="Settings"
      onClose={close}
      right={
        // Dim until there is something to save: a disabled word must read as one.
        <button type="button" className={dirty ? 'mt-s' : 'mt-s mt-dim'} onClick={save} disabled={!dirty}>
          Save
        </button>
      }
      foot={foot}
      tabs={false}
    >
      <p className="mt-copy mt-dim">
        A row is one set of these fields.{' '}
        {hasEntries
          ? `Types lock once rows exist (${count} so far); you can still add fields and rollups, rename, and reorder.`
          : 'Types lock as soon as the first row is written, so set them now.'}
      </p>

      <div className="mt-gb-head mt-mt-3">
        <span>Fields · in row order</span>
        <span>move to reorder</span>
      </div>
      <Group>
        {rows.map((f, i) => {
          const on = editing === f.id
          return (
            <div key={f.id}>
              <div className="mt-fld">
                <span className="mt-cat-move">
                  <button
                    type="button"
                    className="mt-word"
                    onClick={() => moveField(i, -1)}
                    disabled={i === 0}
                    aria-label={`Move ${f.label || 'the field'} up`}
                  >
                    up
                  </button>
                  <button
                    type="button"
                    className="mt-word"
                    onClick={() => moveField(i, 1)}
                    disabled={i === rows.length - 1}
                    aria-label={`Move ${f.label || 'the field'} down`}
                  >
                    down
                  </button>
                </span>
                <span className="mt-cat-name">
                  <span className="mt-cat-n">{f.label || 'Unnamed field'}</span>
                  <span className="mt-cat-s">{fieldDetail(f)}</span>
                </span>
                <span className="mt-tag">{fieldTypeWord(f)}</span>
                <button
                  type="button"
                  className="mt-btn--text"
                  onClick={() => setEditing(on ? null : f.id)}
                  aria-expanded={on}
                  aria-label={`Edit ${f.label || 'the field'}`}
                >
                  {on ? 'Done' : 'Edit'}
                </button>
              </div>

              {on ? (
                <div className="mt-fld-x">
                  <Field k="Name">
                    <TextInput
                      value={f.label}
                      onChange={(val) => patch(f.id, { label: val })}
                      label="Field name"
                      maxLength={40}
                      placeholder="Weight"
                      autoFocus
                    />
                  </Field>
                  {hasEntries ? (
                    <Row
                      k="Type"
                      v={fieldTypeWord(f)}
                      lock
                      note={lockNote(count, 'Changing what kind of value a column holds')}
                    />
                  ) : (
                    <Field k="Type" as="div" top note={TYPE_HELP[f.type]}>
                      <Words
                        ariaLabel="Field type"
                        value={f.type}
                        onChange={(t) => patch(f.id, { type: t })}
                        options={TYPES}
                      />
                    </Field>
                  )}
                  {f.type === 'number' || f.type === 'duration' ? (
                    <Field k="Unit">
                      <TextInput
                        value={f.unit}
                        onChange={(val) => patch(f.id, { unit: val })}
                        label="Unit"
                        maxLength={16}
                        placeholder="kg"
                      />
                    </Field>
                  ) : null}
                  {f.type === 'number' || f.type === 'duration' ? (
                    hasEntries ? (
                      <Row
                        k="Step"
                        v={String(1 / 10 ** (f.scale || 0))}
                        lock
                        note={lockNote(count, 'Changing how many decimals a column carries')}
                      />
                    ) : (
                      <Field k="Step" as="div">
                        <Words
                          ariaLabel="Step"
                          value={String(f.scale || 0)}
                          onChange={(id) => patch(f.id, { scale: Number(id) || 0 })}
                          options={STEPS}
                        />
                      </Field>
                    )
                  ) : null}
                  {f.type === 'rating' ? (
                    <div className="mt-tset-sub-block">
                      <div className="mt-caps--s mt-mb-1">Range</div>
                      <RatingRangeEditor
                        value={f.rating}
                        locked={hasEntries}
                        onChange={(r) => patch(f.id, { rating: r })}
                      />
                    </div>
                  ) : null}
                  {f.type === 'choice' ? (
                    <div className="mt-tset-sub-block">
                      <div className="mt-caps--s mt-mb-1">Choices</div>
                      <VocabularyEditor value={f.vocabulary} onChange={(x) => patch(f.id, { vocabulary: x })} />
                    </div>
                  ) : null}
                  <Field k="Required" as="div" note="A row cannot be saved without a required field.">
                    <Words
                      ariaLabel="Required"
                      value={f.required ? 'yes' : 'no'}
                      onChange={(id) => patch(f.id, { required: id === 'yes' })}
                      options={YESNO}
                    />
                  </Field>
                  {f.key ? <Row k="Key" v={f.key} note="What entries and rollups reference. It follows the name." /> : null}
                  <div className="mt-mt-2">
                    <Btn variant="text" onClick={() => removeField(f.id)}>
                      Remove this field
                    </Btn>
                  </div>
                </div>
              ) : null}
            </div>
          )
        })}
        <Row k="+ Add a field" v="" onClick={addField} ariaLabel="Add a field" />
      </Group>

      <div className="mt-gb-head mt-mt-3">
        <span>Rollups · computed per row</span>
        <span>+ − × ÷ and fields</span>
      </div>
      <Group>
        {rollups.map((r) => {
          const on = editingRollup === r.id
          const ok = validExpr(r.expr, fieldKeys)
          return (
            <div key={r.id}>
              <div className="mt-fld">
                <span className="mt-cat-move" />
                <span className="mt-cat-name">
                  <span className="mt-cat-n">{r.label || 'Unnamed rollup'}</span>
                  <span className="mt-cat-s">{rollupDetail(r) || 'no expression yet'}</span>
                </span>
                <span className="mt-tag">{ok ? 'reads' : 'invalid'}</span>
                <button
                  type="button"
                  className="mt-btn--text"
                  onClick={() => setEditingRollup(on ? null : r.id)}
                  aria-expanded={on}
                  aria-label={`Edit ${r.label || 'the rollup'}`}
                >
                  {on ? 'Done' : 'Edit'}
                </button>
              </div>
              {on ? (
                <div className="mt-fld-x">
                  <Field k="Name">
                    <TextInput
                      value={r.label}
                      onChange={(val) => patchRollup(r.id, { label: val })}
                      label="Rollup name"
                      maxLength={40}
                      placeholder="Volume"
                      autoFocus
                    />
                  </Field>
                  <Field
                    k="Expression"
                    note={
                      fieldKeys.length
                        ? `Fields you can use: ${fieldKeys.join(', ')}.`
                        : 'Add a numeric field first — a rollup has nothing to read yet.'
                    }
                  >
                    <TextInput
                      value={r.expr}
                      onChange={(val) => patchRollup(r.id, { expr: val })}
                      label="Expression"
                      placeholder="sets * reps * weight"
                      autoCapitalize="none"
                      autoCorrect="off"
                      spellCheck={false}
                    />
                  </Field>
                  <Row k="Reads" v={ok ? 'A valid expression' : 'Not a valid expression yet'} />
                  <div className="mt-mt-2">
                    <Btn variant="text" onClick={() => removeRollup(r.id)}>
                      Remove this rollup
                    </Btn>
                  </div>
                </div>
              ) : null}
            </div>
          )
        })}
        <Row k="+ Add a rollup" v="" onClick={addRollup} ariaLabel="Add a rollup" />
      </Group>
      <p className="mt-copy mt-dim mt-mt-2">
        Rollups are worked out on your device from a whitelisted expression — nothing here runs code from the
        network.
      </p>

      <div className="mt-gb-head mt-mt-3">
        <span>Goal reads</span>
      </div>
      <Group>
        <Row
          k="Goal"
          v={goalRead}
          note="A goal can bind to a numeric field, a rollup, or the row count. Set it in the Goal section."
        />
      </Group>
    </PageFrame>
  )
}
