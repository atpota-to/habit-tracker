import { useState, useEffect, useMemo } from 'react'
import { Trash2 } from 'lucide-react'
import EntryImages from './EntryImages.jsx'
import { GoalStatus, StatRows } from './NumberDetail.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Table from './grain/Table.jsx'
import Section from './grain/Section.jsx'
import Toggle from './grain/Toggle.jsx'
import Select from './grain/Select.jsx'
import { TextField } from './grain/Field.jsx'
import { Spark } from './grain/Bars.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { editRow, deleteRow, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fieldSeries, rollupSeries, parseRollupExpr, evalRollup, dailyItemCounts } from '../utils/analytics.js'
import { habitStreak } from '../utils/metrics.js'
import { toStored, fromStored } from '../utils/scale.js'
import { formatNum, timeLabel } from '../utils/format.js'

// The Dataset detail body in Grain: each entry is a ROW OF A TABLE — hairline
// separated, numeric columns right-aligned, and every computed rollup printed in
// the accent because a rollup is a DERIVED value. Tapping a row opens the form
// editor for it.

const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration']
const round2 = (n) => Math.round(n * 100) / 100

// A table cell is a narrow column, so the day drops its weekday: "Sun, Jul 26"
// wrapped to two lines in a 90px cell and made every row of the log 1.6× taller
// than the data in it.
function shortDay(dateStr) {
  const d = new Date(`${dateStr}T00:00:00`)
  return Number.isNaN(d.getTime())
    ? String(dateStr || '')
    : d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
}

// One entry-row's value for a given field, as displayable text.
function fieldDisplay(field, fv) {
  if (!fv) return '—'
  if (field.type === 'toggle') return fv.value ? 'Yes' : 'No'
  if (field.type === 'text') return fv.text || '—'
  if (field.type === 'choice') return fv.choice || '—'
  if (fv.value == null) return '—'
  const real = fromStored(Number(fv.value) || 0, field.scale || 0)
  return `${formatNum(round2(real))}${field.unit ? ` ${field.unit}` : ''}`
}

// Build the initial editable state for a row from its stored fields.
function rowToDraft(fields, entry) {
  const byKey = {}
  for (const fv of entry.value?.fields || []) byKey[fv.key] = fv
  const d = {}
  for (const f of fields) {
    const fv = byKey[f.key]
    if (f.type === 'toggle') d[f.key] = fv?.value ? true : false
    else if (f.type === 'text') d[f.key] = fv?.text || ''
    else if (f.type === 'choice') d[f.key] = fv?.choice || ''
    else d[f.key] = fv?.value == null ? '' : String(fromStored(Number(fv.value) || 0, f.scale || 0))
  }
  return d
}

// Assemble a lexicon fields[] array from the editable draft.
function draftToFields(fields, draft) {
  const out = []
  for (const f of fields) {
    const val = draft[f.key]
    if (f.type === 'toggle') out.push({ key: f.key, value: val ? 1 : 0 })
    else if (f.type === 'text') {
      if (String(val).trim()) out.push({ key: f.key, text: String(val).trim() })
    } else if (f.type === 'choice') {
      if (val) out.push({ key: f.key, choice: val })
    } else if (String(val).trim() !== '' && !Number.isNaN(Number(val))) {
      out.push({ key: f.key, value: toStored(Number(val), f.scale || 0) })
    }
  }
  return out
}

function RowEditor({ tracker, fields, entry, did, onDone, onRemove }) {
  const [draft, setDraft] = useState(() => rowToDraft(fields, entry))
  const [confirm, setConfirm] = useState(false)
  const set = (k, v) => setDraft((d) => ({ ...d, [k]: v }))
  const save = async () => {
    const res = await editRow(tracker, entry, { fields: draftToFields(fields, draft) })
    if (res?.ok !== false) onDone()
  }
  const v = entry.value || {}
  return (
    <div className="g-stack">
      {fields.map((f) => {
        const label = `${f.label || f.key}${f.unit ? ` (${f.unit})` : ''}`
        if (f.type === 'toggle') {
          return (
            <Group key={f.key}>
              <Toggle label={label} checked={!!draft[f.key]} onChange={(next) => set(f.key, next)} />
            </Group>
          )
        }
        if (f.type === 'choice') {
          return (
            <Select
              key={f.key}
              label={label}
              value={draft[f.key]}
              onChange={(next) => set(f.key, next)}
              options={[{ value: '', label: '—' }, ...(f.vocabulary || []).map((c) => ({ value: c, label: c }))]}
            />
          )
        }
        if (f.type === 'text') {
          return (
            <TextField
              key={f.key}
              label={label}
              value={draft[f.key]}
              onChange={(next) => set(f.key, next)}
              maxLength={2000}
            />
          )
        }
        return (
          <TextField
            key={f.key}
            label={label}
            value={draft[f.key]}
            onChange={(next) => set(f.key, next)}
            type="number"
            inputMode="decimal"
          />
        )
      })}
      {v.note ? <p className="g-lede">{v.note}</p> : null}
      <EntryImages did={did} images={v.images} />
      <div className="g-inline">
        <Btn className="g-grow" onClick={onDone}>
          Cancel
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={save}>
          Save
        </Btn>
      </div>
      {confirm ? (
        <Btn variant="danger" block icon={<Trash2 size={15} />} onClick={onRemove}>
          Delete this row
        </Btn>
      ) : (
        <Btn variant="quiet" block icon={<Trash2 size={15} />} onClick={() => setConfirm(true)}>
          Delete row
        </Btn>
      )}
    </div>
  )
}

export default function StructuredDetail({ tracker, entries }) {
  const { session } = useAuth()
  const [editRkey, setEditRkey] = useState(null)
  useEffect(() => {
    setEditRkey(null)
  }, [tracker.uri])

  const v = tracker.value || {}
  const fields = v.fields || []
  const rollups = v.rollups || []
  const status = deriveGoalStatus(tracker, entries)

  const fieldScales = useMemo(() => {
    const m = {}
    for (const f of fields) m[f.key] = f.scale || 0
    return m
  }, [fields])

  // Per-ROW rollups (rollupSeries is per-date and can't be mapped back to an
  // rkey when a day holds several rows), evaluated by the same CSP-safe engine.
  const rollupAsts = useMemo(
    () =>
      rollups.map((r) => {
        try {
          return { def: r, ast: parseRollupExpr(r.expr, Object.keys(fieldScales)) }
        } catch {
          return { def: r, ast: null }
        }
      }),
    [rollups, fieldScales],
  )
  const rowRollup = (entry, ast) => {
    if (!ast) return null
    const vals = {}
    for (const fv of entry.value?.fields || []) {
      if (fv?.key == null || fv.value == null) continue
      vals[fv.key] = fromStored(Number(fv.value) || 0, fieldScales[fv.key] || 0)
    }
    const n = evalRollup(ast, vals)
    return Number.isFinite(n) ? n : null
  }

  // Newest first, sorted rather than assumed — the stored order varies by
  // substrate and a bare `.reverse()` made two of the six read backwards.
  const ordered = useMemo(
    () =>
      [...entries].sort((a, b) => {
        const d = String(b.value?.date || '').localeCompare(String(a.value?.date || ''))
        return d !== 0 ? d : String(b.value?.createdAt || '').localeCompare(String(a.value?.createdAt || ''))
      }),
    [entries],
  )

  const days = new Set(entries.map((e) => e.value?.date)).size
  // Dataset entries deliberately OMIT `value` (a phantom value:1 would corrupt
  // SUM(value) leaderboard maths), so metrics' day tally — which reads
  // Number(e.value.value) — sees nothing and every streak comes back 0. Count
  // ROWS PER DAY instead: dailyItemCounts collapses the many-per-day rows into
  // one de-duped (tracker, date) datapoint, the same active-day rule the XP
  // model and sql/018 use.
  const streak = habitStreak(dailyItemCounts(entries), 'daily', 1)
  const anyImages = entries.some((e) => (e.value?.images || []).length > 0)

  // ONE table for the whole log, so the header is drawn once and every row
  // shares a single horizontal scroller. Per-day tables repeated the six-column
  // header twelve times (≈336px of nothing but labels) and each got its own
  // scroller, so the same column landed at three different x positions in three
  // consecutive groups. The day is a ROW-GROUP LABEL in the leading column:
  // printed once per day, the row's time on that day's later rows.
  //
  // Rollups come BEFORE the raw fields. A dataset's derived column is the whole
  // point of the tracker, and as the last column it was the first thing to fall
  // off a 320px screen — "672" rendered as "6" with no ellipsis and no visible
  // scroll affordance. Pinned near the day, it is always on screen and the raw
  // inputs it is computed from are what scroll.
  const columns = [
    { key: 'day', label: 'Day' },
    ...rollupAsts.map((r) => ({ key: `@${r.def.key}`, label: r.def.label || r.def.key, numeric: true })),
    ...fields.map((f) => ({
      key: f.key,
      label: f.label || f.key,
      numeric: NUMERIC_FIELD_TYPES.includes(f.type),
    })),
    ...(anyImages ? [{ key: '_img', label: '' }] : []),
  ]

  const rows = useMemo(() => {
    let lastDate = null
    return ordered.map((e) => {
      const byKey = {}
      for (const fv of e.value?.fields || []) byKey[fv.key] = fv
      const date = e.value?.date
      const firstOfDay = date !== lastDate
      lastDate = date
      const cells = {
        day: firstOfDay ? shortDay(date) : e.value?.createdAt ? timeLabel(e.value.createdAt) : '',
      }
      for (const f of fields) cells[f.key] = fieldDisplay(f, byKey[f.key])
      for (const r of rollupAsts) {
        const n = rowRollup(e, r.ast)
        // a rollup is DERIVED — the one thing that reads in the accent
        cells[`@${r.def.key}`] = n == null ? '—' : <span className="g-ac">{formatNum(round2(n))}</span>
      }
      if (anyImages) cells._img = <EntryImages did={session?.did} images={e.value?.images} size={44} />
      return { id: e.rkey, cells }
    })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ordered, fields, rollupAsts, anyImages, session?.did])

  const editing = editRkey ? entries.find((e) => e.rkey === editRkey) : null

  const removeRow = async (entry) => {
    await deleteRow(tracker, entry)
    setEditRkey(null)
    pushToast('Row deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, entry) })
  }

  return (
    <div className="g-stack">
      <GoalStatus status={status} />
      <StatRows
        items={[
          { label: entries.length === 1 ? 'row' : 'rows', val: entries.length },
          { label: days === 1 ? 'day' : 'days', val: days },
          { label: 'day streak', val: streak },
        ]}
      />

      {editing && (
        <Section label="Edit row">
          <RowEditor
            key={editing.rkey}
            tracker={tracker}
            fields={fields}
            entry={editing}
            did={session?.did}
            onDone={() => setEditRkey(null)}
            onRemove={() => removeRow(editing)}
          />
        </Section>
      )}

      {entries.length > 0 && rollupAsts.length > 0 && (
        <Section label="Derived">
          <Group>
            {rollupAsts.map((r) => {
              const pts = rollupSeries(entries, r.def, fieldScales).map((e) => e.value.value)
              const latest = pts.length ? pts[pts.length - 1] : null
              return (
                <Row
                  key={r.def.key}
                  units={1}
                  label={r.def.label || r.def.key}
                  value={latest == null ? '—' : formatNum(round2(latest))}
                  tone="accent"
                />
              )
            })}
          </Group>
          {rollupAsts.map((r) => {
            const pts = rollupSeries(entries, r.def, fieldScales).map((e) => e.value.value)
            if (pts.length < 2) return null
            return (
              <Spark
                key={r.def.key}
                data={pts.map((n, i) => ({ key: i, value: n }))}
                ariaLabel={`${r.def.label || r.def.key} trend`}
              />
            )
          })}
        </Section>
      )}

      {/* A strip is only worth its band when the numbers MOVE. Reps was twelve
          identical full-height slabs (every value 8) — a chart that says
          nothing, costing a 30px strip plus a label row. A constant field keeps
          its reading and loses the strip. */}
      {entries.length > 0 && fields.some((f) => NUMERIC_FIELD_TYPES.includes(f.type)) && (
        <Section label="Fields">
          <Group>
            {fields
              .filter((f) => NUMERIC_FIELD_TYPES.includes(f.type))
              .map((f) => {
                const pts = fieldSeries(entries, f.key, f.scale || 0).map((e) => e.value.value)
                if (!pts.length) return null
                const varies = pts.length > 1 && pts.some((n) => n !== pts[0])
                const label = `${f.label || f.key}${f.unit ? ` (${f.unit})` : ''}`
                return (
                  <div key={f.key}>
                    <Row
                      units={1}
                      label={label}
                      value={varies ? formatNum(round2(pts[pts.length - 1])) : `${formatNum(round2(pts[0]))} every row`}
                    />
                    {varies && (
                      <Spark data={pts.map((n, i) => ({ key: i, value: n }))} ariaLabel={`${label} trend`} />
                    )}
                  </div>
                )
              })}
          </Group>
        </Section>
      )}

      {entries.length === 0 ? (
        <EmptyState bare>
          No rows yet. Add one below — each row captures {fields.length || 'your'} field
          {fields.length === 1 ? '' : 's'}.
        </EmptyState>
      ) : (
        <Section label="Rows">
          <Table columns={columns} rows={rows} onRowPress={(r) => setEditRkey(r.id)} />
        </Section>
      )}
    </div>
  )
}
