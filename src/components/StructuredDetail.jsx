import { useState, useEffect, useMemo } from 'react'
import { Check, X, Trash2, Pencil } from 'lucide-react'
import EntryImages from './EntryImages.jsx'
import Sparkline from './Sparkline.jsx'
import SwipeRow from './SwipeRow.jsx'
import { Stat, GoalStatus } from './NumberDetail.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { editRow, deleteRow, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fieldSeries, rollupSeries } from '../utils/analytics.js'
import { habitStreak } from '../utils/metrics.js'
import { toStored, fromStored } from '../utils/scale.js'
import { formatNum, dayLabel, timeLabel } from '../utils/format.js'

const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration']
const round2 = (n) => Math.round(n * 100) / 100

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

function RowEditor({ tracker, fields, entry, onDone }) {
  const [draft, setDraft] = useState(() => rowToDraft(fields, entry))
  const set = (k, v) => setDraft((d) => ({ ...d, [k]: v }))
  const save = async () => {
    const res = await editRow(tracker, entry, { fields: draftToFields(fields, draft) })
    if (res?.ok !== false) onDone()
  }
  return (
    <div className="hist-edit stack">
      {fields.map((f) => (
        <div className="field" key={f.key}>
          <label>{f.label || f.key}{f.unit ? ` (${f.unit})` : ''}</label>
          {f.type === 'toggle' ? (
            <button
              type="button"
              className={`chip${draft[f.key] ? ' chip-active' : ''}`}
              onClick={() => set(f.key, !draft[f.key])}
              aria-pressed={!!draft[f.key]}
            >
              {draft[f.key] ? 'Yes' : 'No'}
            </button>
          ) : f.type === 'text' ? (
            <input className="input" value={draft[f.key]} onChange={(e) => set(f.key, e.target.value)} maxLength={2000} />
          ) : f.type === 'choice' ? (
            <select className="select" value={draft[f.key]} onChange={(e) => set(f.key, e.target.value)}>
              <option value="">—</option>
              {(f.vocabulary || []).map((c) => (
                <option key={c} value={c}>
                  {c}
                </option>
              ))}
            </select>
          ) : (
            <input
              className="input tnum"
              type="number"
              inputMode="decimal"
              value={draft[f.key]}
              onChange={(e) => set(f.key, e.target.value)}
            />
          )}
        </div>
      ))}
      <div className="row" style={{ gap: 8 }}>
        <button className="btn grow" onClick={onDone}>
          Cancel
        </button>
        <button className="btn btn-primary grow" onClick={save}>
          Save
        </button>
      </div>
    </div>
  )
}

function RowPage({ tracker, fields, entry, did, editing, onEdit, confirming, onDelete, onConfirmDelete, onCancelConfirm, onCancel }) {
  const v = entry.value || {}
  if (editing) {
    return (
      <div className="lb-item editing">
        <RowEditor tracker={tracker} fields={fields} entry={entry} onDone={onCancel} />
      </div>
    )
  }
  const byKey = {}
  for (const fv of v.fields || []) byKey[fv.key] = fv
  return (
    <div className="lb-item">
      <div className="lb-head">
        <span className="lb-time tnum">{v.createdAt ? timeLabel(v.createdAt) : ''}</span>
        <span className="grow" />
        {confirming ? (
          <div className="hist-actions">
            <button className="btn btn-icon btn-ghost" onClick={onCancelConfirm} aria-label="Cancel delete">
              <X size={15} />
            </button>
            <button className="btn btn-icon btn-danger" onClick={onConfirmDelete} aria-label="Confirm delete">
              <Check size={15} strokeWidth={3} />
            </button>
          </div>
        ) : (
          <div className="hist-actions">
            <button className="btn btn-icon btn-ghost" onClick={onEdit} aria-label="Edit row">
              <Pencil size={14} />
            </button>
            <button className="btn btn-icon btn-ghost danger-text" onClick={onDelete} aria-label="Delete row">
              <Trash2 size={14} />
            </button>
          </div>
        )}
      </div>
      <div className="ds-row-fields">
        {fields.map((f) => (
          <div className="ds-field" key={f.key}>
            <span className="ds-field-label">{f.label || f.key}</span>
            {/* free text is a human word — sans voice that wraps, not a clipped
                mono tabular reading */}
            <span className={`ds-field-val${f.type === 'text' ? ' ds-field-val-text' : ' tnum'}`}>
              {fieldDisplay(f, byKey[f.key])}
            </span>
          </div>
        ))}
      </div>
      {v.note && <div className="lb-text">{v.note}</div>}
      <EntryImages did={did} images={v.images} />
    </div>
  )
}

export default function StructuredDetail({ tracker, entries }) {
  const { session } = useAuth()
  const [editRkey, setEditRkey] = useState(null)
  const [confirmRkey, setConfirmRkey] = useState(null)
  useEffect(() => {
    setEditRkey(null)
    setConfirmRkey(null)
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

  const groups = useMemo(() => {
    const rows = [...entries].reverse()
    const out = []
    const byDate = {}
    for (const e of rows) {
      const d = e.value?.date
      if (!d) continue
      if (!byDate[d]) {
        byDate[d] = { date: d, items: [] }
        out.push(byDate[d])
      }
      byDate[d].items.push(e)
    }
    return out
  }, [entries])

  const days = new Set(entries.map((e) => e.value?.date)).size
  const streak = habitStreak(entries, 'daily', 1)

  return (
    <div className="stack">
      <GoalStatus status={status} />
      <div className="detail-stats">
        <Stat val={entries.length} label={entries.length === 1 ? 'row' : 'rows'} />
        <Stat val={days} label={days === 1 ? 'day' : 'days'} />
        <Stat val={streak} label="day streak" />
      </div>

      {entries.length > 0 && (fields.some((f) => NUMERIC_FIELD_TYPES.includes(f.type)) || rollups.length > 0) && (
        <div className="ds-charts">
          {fields
            .filter((f) => NUMERIC_FIELD_TYPES.includes(f.type))
            .map((f) => {
              const pts = fieldSeries(entries, f.key, f.scale || 0).map((e) => e.value.value)
              if (pts.length < 2) return null
              return (
                <div className="ds-chart" key={f.key}>
                  <div className="small muted">{f.label || f.key}{f.unit ? ` (${f.unit})` : ''}</div>
                  <Sparkline points={pts} height={48} />
                </div>
              )
            })}
          {rollups.map((r) => {
            const series = rollupSeries(entries, r, fieldScales)
            const pts = series.map((e) => e.value.value)
            if (pts.length < 2) return null
            const latest = pts[pts.length - 1]
            return (
              <div className="ds-chart" key={r.key}>
                <div className="row spread">
                  <span className="small muted">{r.label || r.key}</span>
                  <span className="small secondary tnum">{formatNum(round2(latest))}</span>
                </div>
                <Sparkline points={pts} height={48} />
              </div>
            )
          })}
        </div>
      )}

      {entries.length === 0 ? (
        <div className="muted small" style={{ padding: '18px 0', textAlign: 'center' }}>
          No rows yet. Add one below — each row captures {fields.length || 'your'} field{fields.length === 1 ? '' : 's'}.
        </div>
      ) : (
        <div className="lb-timeline">
          {groups.map((g) => (
            <div key={g.date} className="lb-day">
              <div className="lb-day-label">{dayLabel(g.date)}</div>
              {g.items.map((e) => {
                const row = (
                  <RowPage
                    tracker={tracker}
                    fields={fields}
                    entry={e}
                    did={session?.did}
                    editing={editRkey === e.rkey}
                    onEdit={() => {
                      setConfirmRkey(null)
                      setEditRkey(e.rkey)
                    }}
                    confirming={confirmRkey === e.rkey}
                    onDelete={() => {
                      setEditRkey(null)
                      setConfirmRkey(e.rkey)
                    }}
                    onConfirmDelete={async () => {
                      await deleteRow(tracker, e)
                      setConfirmRkey(null)
                    }}
                    onCancelConfirm={() => setConfirmRkey(null)}
                    onCancel={() => setEditRkey(null)}
                  />
                )
                if (editRkey === e.rkey) return <div key={e.rkey}>{row}</div>
                return (
                  <SwipeRow
                    key={e.rkey}
                    actions={[
                      {
                        icon: <Trash2 size={17} />,
                        label: 'Delete',
                        danger: true,
                        onAction: async () => {
                          await deleteRow(tracker, e)
                          pushToast('Row deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, e) })
                        },
                      },
                    ]}
                  >
                    {row}
                  </SwipeRow>
                )
              })}
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
