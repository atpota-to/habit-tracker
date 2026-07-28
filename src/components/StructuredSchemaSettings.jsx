import { useState, useEffect } from 'react'
import StructuredFieldBuilder, { serializeFields, numericFieldKeys } from './StructuredFieldBuilder.jsx'
import RollupEditor, { serializeRollups } from './RollupEditor.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Banner from './grain/Banner.jsx'
import { updateTracker, useTrackers, entriesFor } from '../state/trackerStore.js'
import { generateRkey } from '../utils/tid.js'
import { pushToast } from '../state/toastStore.js'

// Post-create schema editor for a dataset. Adding fields/rollups is safe; removing
// or retyping a field that already has logged values is destructive, so we warn
// when entries exist. Field/rollup config reuses the create-flow builders.
//
// GRAIN: two flat sections — Columns and Computed — no disclosure, no "advanced".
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
    updateTracker(tracker, {
      fields,
      rollups: serializeRollups(
        rollups,
        fields.filter((f) => ['number', 'rating', 'duration', 'toggle'].includes(f.type)).map((f) => f.key),
      ),
    })
    setDirty(false)
    pushToast('Saved', 'success')
  }

  return (
    <>
      <Section label="Columns">
        <div className="g-stack">
          {hasEntries && (
            <Banner>
              This tracker has logged rows. Adding a column is safe, but removing or retyping one won’t rewrite entries
              you have already saved.
            </Banner>
          )}
          <StructuredFieldBuilder
            fields={rows}
            onChange={(r) => {
              setRows(r)
              setDirty(true)
            }}
          />
        </div>
      </Section>

      <Section label="Computed">
        <div className="g-stack">
          <RollupEditor
            rollups={rollups}
            fieldKeys={fieldKeys}
            onChange={(r) => {
              setRollups(r)
              setDirty(true)
            }}
          />
          {dirty && (
            <Btn variant="primary" onClick={save}>
              Save schema
            </Btn>
          )}
        </div>
      </Section>
    </>
  )
}
