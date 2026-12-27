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
// The heart rate columns start with nothing chosen, and Next or Save waits
// until each is picked (D-33, utils/healthData.js).
// In settings a measured one (Distance, Elevation gain) also takes its
// owner's Unit there (D-24, D-25: a pin reads only for its owner, and stays
// open once logged, as a form's does): the sport's unit in each system, km
// or mi (a swim's or a row's m or yd), m or ft, so a swimmer on miles can
// read a 25 m pool in metres. The unit the sport reads on their system is
// no pin. New tracker starts on the owner's system (trackerForm.pickSport)
// and keeps its step a checklist.
//
// In settings only, Routes ends it (D-28, P8.6; WhoFields#RoutesChoice):
// off until its owner turns them on, then Public (for good, its ends cut)
// or A private space (where spaces work). Not offered on a tracker in a
// space, nor in New tracker. A change applies to workouts written from then
// on, so it is never fixed once you log; once routes are saved, the note
// under it says where they stay (trackerForm.routesMovedNote).
import { useId, useMemo } from 'react'
import { Checkbox, CheckboxList, FieldLabel, Select } from '../../../ui'
import {
  columnPrivacy,
  columnVisibilityChoice,
  routeChoice,
  routesMovedNote,
  setColumnMeasure,
  setColumns,
  setRoutes,
  setWorkoutColumn,
  shapeOf,
  workoutColumnChoices,
} from '../../../utils/trackerForm.js'
import { figureUnit } from '../../../utils/figures.js'
import { DIMENSIONS, isDimension, viewerSystem } from '../../../utils/units.js'
import { sportOf, workoutField } from '../../../utils/workout.js'
import { ColumnWho } from './FieldsEditor.jsx'
import { RoutesChoice } from './WhoFields.jsx'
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

// A measured column's Unit (D-25's pin), or null for one that doesn't
// measure: `{ value, options, pick(unit) }`. Offered: the sport's unit in
// each system (`reads`: a distance's from SPORTS' distanceDisplay, an
// elevation's the dimension's own), and a pin made elsewhere that is
// neither, so the select shows it. `value` is the unit its owner reads now
// (`current`); `pick` gives the row's unitPick, the system's own unit for
// the one the sport reads on the owner's system, so it writes no pin.
function unitChoice(row, sport, current, system = viewerSystem()) {
  if (!row || (row.type || 'number') !== 'number' || !isDimension(row.dimension)) return null
  const dim = DIMENSIONS[row.dimension]
  const reads = row.dimension === 'distance' && sport?.distanceDisplay ? sport.distanceDisplay : { metric: dim.metric, imperial: dim.imperial }
  const ids = [reads.metric, reads.imperial]
  const own = reads[system === 'imperial' ? 'imperial' : 'metric']
  const value = current || own
  return {
    value,
    options: (ids.includes(value) ? ids : [value, ...ids]).map((id) => ({ value: id, label: id })),
    pick: (unit) => (unit === own ? dim[system === 'imperial' ? 'imperial' : 'metric'] : unit),
  }
}

function UnitSelect({ choice, onChange }) {
  const id = useId()
  return (
    <div className={s.group}>
      <FieldLabel htmlFor={id}>Unit</FieldLabel>
      <Select id={id} label="Unit" look="field" value={choice.value} options={choice.options} onChange={(unit) => onChange(choice.pick(unit))} />
    </div>
  )
}

function ColumnCard({ row, label, unit, onUnit, privacy, stored, locked, rows, onChange }) {
  const headId = useId()
  return (
    <li>
      <div className={s.item} role="group" aria-labelledby={headId}>
        <div className={s.itemHead}>
          <h3 id={headId} className={s.itemTitle}>
            {label}
          </h3>
        </div>
        {unit && <UnitSelect choice={unit} onChange={onUnit} />}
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
  const sport = sportOf(shapeOf(draft))
  // The columns that are on and offer a Unit or a Who can see it, in the editor's order.
  const cards = choices
    .filter((c) => c.on)
    .map((c) => {
      const row = rows.find((r) => r?.key === c.key)
      if (!row) return null
      const stored = settings && form.storedVisibility?.has(c.key) ? form.storedVisibility.get(c.key) : undefined
      const unit = settings ? unitChoice(row, sport, units[c.key]) : null
      const who = !!privacy && !!columnVisibilityChoice(row, { ...columnPrivacy(privacy, c.key), stored })
      return unit || who ? { ...c, row, stored, unit, who } : null
    })
    .filter(Boolean)
  // The cards' list is named by what they hold.
  const anyUnit = cards.some((c) => c.unit)
  const anyWho = cards.some((c) => c.who)
  const listName = anyUnit ? (anyWho ? 'Each column’s unit and who can see it' : 'Each column’s unit') : 'Who can see each column'
  // Its routes (P8.6), in settings only: none offered in a space.
  const routes = settings ? routeChoice(draft, privacy, { stored: form.storedRoutes ?? null }) : null
  return (
    <div className={s.stack}>
      <CheckboxList legend="Columns">
        {choices.map((c) => (
          <Checkbox key={c.key} row label={c.label} trailing={units[c.key] || undefined} checked={c.on} onChange={(e) => toggle(c.key, e.target.checked)} />
        ))}
      </CheckboxList>
      {cards.length > 0 && (
        <ul className={s.list} aria-label={listName}>
          {cards.map((c) => (
            <ColumnCard
              key={c.key}
              row={c.row}
              label={c.label}
              unit={c.unit}
              onUnit={(pick) => setDraft((d) => setColumnMeasure(d, c.row.id, c.row.dimension, pick))}
              privacy={privacy}
              stored={c.stored}
              locked={!!locks?.fieldKeys?.has?.(c.key)}
              rows={settings ? locks?.count || 0 : 0}
              onChange={(next) => setDraft((d) => setColumns(d, (d.config?.fields || []).map((r) => (r?.key === c.key ? next : r))))}
            />
          ))}
        </ul>
      )}
      {routes && (
        <RoutesChoice
          choice={routes}
          onChange={(v) => setDraft((d) => setRoutes(d, v))}
          moved={routesMovedNote(form.storedRoutes ?? 'off', routes.value, { routed: form.routedCount || 0 })}
          unavailable={routes.unavailable}
        />
      )}
    </div>
  )
}
