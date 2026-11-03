// A workout's columns (D-28, P8.5; no artboard: built from CheckboxList and
// Checkbox, as a tracker's check-ins are, and FieldsEditor's sunken cards
// for who can see each). New tracker's Details, its one page and a
// tracker's settings share it.
//
// A workout's columns are the known workout fields (utils/workout.js), with
// fixed keys, types and words, so metrics, imports and a companion app can
// find them: each one the sport offers is turned on or off here (a swim has
// no cadence), never retyped or renamed, and a workout takes no columns of
// its own and no totals (its figures are metrics; a plain form stays for
// those). Each box says the unit its owner reads (km or mi, a swim's m or
// yd, bpm, spm or rpm, kcal; none for moving time, typed as a clock). A
// stored column turned off is removed on Save, which asks first and says
// what stops counting (TrackerSettings); turned back on, it is its stored
// self again. In New tracker turning one off takes the default metrics it
// breaks with it, and on again brings them back (trackerForm.setWorkoutColumn).
//
// Each column that is on says who can see its values (P8.3), as a form's
// does, in a card of its own named by the column (FieldsEditor's ColumnWho).
import { useId, useMemo } from 'react'
import { Checkbox, CheckboxList } from '../../../ui'
import { columnVisibilityChoice, setColumns, setWorkoutColumn, shapeOf, workoutColumnChoices } from '../../../utils/trackerForm.js'
import { figureUnit } from '../../../utils/figures.js'
import { workoutField } from '../../../utils/workout.js'
import { ColumnWho } from './FieldsEditor.jsx'
import s from './Form.module.css'

// The unit its owner reads beside a column's box: a measured one through
// the figures (their pin, else their system's; a swim's distance in m or
// yd), the others their own unit; moving time none (it is a clock).
function unitsByKey(draft) {
  const shape = shapeOf(draft)
  const fields = [...(shape.fields || [])]
  for (const c of workoutColumnChoices(draft)) {
    if (!fields.some((f) => f?.key === c.key)) {
      const f = workoutField(c.key, shape.sport ?? null)
      if (f) fields.push(f)
    }
  }
  const holder = { entryMode: 'workout', sport: shape.sport, fields }
  const out = {}
  for (const f of fields) {
    if (!f?.key || f.key === 'moving' || f.type === 'duration') continue
    out[f.key] = figureUnit(holder, { field: f.key, owner: true }) || ''
  }
  return out
}

function ColumnCard({ row, label, privacy, stored, locked, rows, onChange }) {
  const headId = useId()
  return (
    <li>
      <div className={s.item} role="group" aria-labelledby={headId}>
        <div className={s.itemHead}>
          <h3 id={headId} className={s.itemTitle}>
            {label}
          </h3>
        </div>
        <ColumnWho row={row} privacy={privacy} stored={stored} locked={locked} rows={rows} onChange={onChange} />
      </div>
    </li>
  )
}

export default function WorkoutEditor({ form }) {
  const { draft, setDraft, mode, locks } = form
  const settings = mode === 'settings'
  const storedKeys = settings ? form.storedKeys : null
  const choices = workoutColumnChoices(draft, { storedKeys })
  const units = useMemo(() => unitsByKey(draft), [draft])
  const rows = draft.config?.fields || []
  const privacy = form.privacy || null
  const opts = { create: !settings, storedVisibility: settings ? form.storedVisibility : null, storedFields: settings ? form.storedFields : null, locks: settings ? locks : null }
  const toggle = (key, on) => setDraft((d) => setWorkoutColumn(d, key, on, opts))
  // The columns that are on and offer a Who can see it, in the editor's order.
  const cards = choices
    .filter((c) => c.on)
    .map((c) => {
      const row = rows.find((r) => r?.key === c.key)
      const stored = settings && form.storedVisibility?.has(c.key) ? form.storedVisibility.get(c.key) : undefined
      return row && privacy && columnVisibilityChoice(row, { ...privacy, stored }) ? { ...c, row, stored } : null
    })
    .filter(Boolean)
  return (
    <div className={s.stack}>
      <CheckboxList legend="Columns">
        {choices.map((c) => (
          <Checkbox key={c.key} row label={c.label} trailing={units[c.key] || undefined} checked={c.on} onChange={(e) => toggle(c.key, e.target.checked)} />
        ))}
      </CheckboxList>
      {cards.length > 0 && (
        <ul className={s.list} aria-label="Who can see each column">
          {cards.map((c) => (
            <ColumnCard
              key={c.key}
              row={c.row}
              label={c.label}
              privacy={privacy}
              stored={c.stored}
              locked={!!locks?.fieldKeys?.has?.(c.key)}
              rows={settings ? locks?.count || 0 : 0}
              onChange={(next) => setDraft((d) => setColumns(d, (d.config?.fields || []).map((r) => (r?.key === c.key ? next : r))))}
            />
          ))}
        </ul>
      )}
    </div>
  )
}
