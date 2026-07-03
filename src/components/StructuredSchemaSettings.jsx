import { useState, useEffect } from 'react'
import { ChevronDown, ChevronRight, AlertTriangle } from 'lucide-react'
import StructuredFieldBuilder, { serializeFields, numericFieldKeys } from './StructuredFieldBuilder.jsx'
import RollupEditor, { serializeRollups } from './RollupEditor.jsx'
import { updateTracker, useTrackers, entriesFor } from '../state/trackerStore.js'
import { generateRkey } from '../utils/tid.js'
import { pushToast } from '../state/toastStore.js'

// Post-create schema editor for a dataset. Adding fields/rollups is safe; removing
// or retyping a field that already has logged values is destructive, so we warn
// when entries exist. Field/rollup config reuses the create-flow builders.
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
  return (rollups || []).map((r) => ({ id: generateRkey(), key: r.key || '', label: r.label || '', expr: r.expr || '' }))
}

export default function StructuredSchemaSettings({ tracker }) {
  const [open, setOpen] = useState(false)
  useTrackers()
  const v = tracker.value || {}
  const [rows, setRows] = useState(() => fieldsToRows(v.fields))
  const [rollups, setRollups] = useState(() => rollupsToRows(v.rollups))
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    const cur = tracker.value || {}
    setRows(fieldsToRows(cur.fields))
    setRollups(rollupsToRows(cur.rollups))
    setDirty(false)
    setOpen(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])

  const hasEntries = entriesFor(tracker.uri).length > 0
  const fieldKeys = numericFieldKeys(rows)

  const save = () => {
    const fields = serializeFields(rows)
    if (!fields.length) {
      pushToast('A dataset needs at least one field', 'error')
      return
    }
    updateTracker(tracker, { fields, rollups: serializeRollups(rollups, fields.filter((f) => ['number', 'rating', 'duration', 'toggle'].includes(f.type)).map((f) => f.key)) })
    setDirty(false)
    pushToast('Saved', 'success')
  }

  return (
    <div className="field">
      <button type="button" className="adv-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        {open ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
        <span className="grow" style={{ textAlign: 'left' }}>
          Fields &amp; rollups
        </span>
      </button>
      {open && (
        <div className="stack" style={{ gap: 14, marginTop: 8 }}>
          {hasEntries && (
            <p className="tiny danger-text row" style={{ gap: 6, alignItems: 'flex-start', margin: 0 }}>
              <AlertTriangle size={13} style={{ flexShrink: 0, marginTop: 1 }} />
              <span>This tracker has logged rows. Adding fields is safe, but removing or retyping a field won’t rewrite existing entries.</span>
            </p>
          )}
          <div className="field">
            <label>Fields</label>
            <StructuredFieldBuilder
              fields={rows}
              onChange={(r) => {
                setRows(r)
                setDirty(true)
              }}
            />
          </div>
          <div className="field">
            <label>Rollups</label>
            <RollupEditor
              rollups={rollups}
              fieldKeys={fieldKeys}
              onChange={(r) => {
                setRollups(r)
                setDirty(true)
              }}
            />
          </div>
          {dirty && (
            <button className="btn btn-primary" onClick={save} style={{ marginTop: 4 }}>
              Save
            </button>
          )}
        </div>
      )}
    </div>
  )
}
