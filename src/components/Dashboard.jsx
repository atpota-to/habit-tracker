import { useEffect, useState, useCallback } from 'react'
import { useAuth } from '../hooks/useAuth.js'
import {
  TRACKER_KINDS,
  loadAllTrackers,
  loadEntriesByTracker,
  createTracker,
  deleteTracker,
  updateTracker,
  logEntry,
  deleteEntryForDate,
  toggleMilestone,
  mutateProject,
  projectPercent,
  todayLocalDate,
} from '../services/trackerService.js'
import { toStored, fromStored } from '../utils/scale.js'
import { generateRkey } from '../utils/tid.js'
import { targetPace } from '../utils/pace.js'
import TrackerCardSkeleton from './TrackerCardSkeleton.jsx'
import { Plus, Trash2, Eye, EyeOff } from 'lucide-react'

// NOTE: this is a deliberately minimal placeholder UI to prove the data pipeline
// (BFF auth -> PDS write -> PDS read) for all record types. The polished swipe /
// pace-line / chart UIs come in the next pass.

export default function Dashboard() {
  const { oauthClient, session } = useAuth()
  const agent = oauthClient?.agent
  const did = session?.did

  const [loading, setLoading] = useState(true)
  const [trackers, setTrackers] = useState([])
  const [entries, setEntries] = useState({})
  const [error, setError] = useState(null)
  const [busy, setBusy] = useState(false)
  const [showCreate, setShowCreate] = useState(false)

  const refresh = useCallback(async () => {
    if (!agent || !did) return
    setLoading(true)
    setError(null)
    try {
      const [tr, ent] = await Promise.all([loadAllTrackers(agent, did), loadEntriesByTracker(agent, did)])
      setTrackers(tr)
      setEntries(ent)
    } catch (e) {
      setError(e.message)
    } finally {
      setLoading(false)
    }
  }, [agent, did])

  useEffect(() => {
    refresh()
  }, [refresh])

  const run = async (fn) => {
    setBusy(true)
    setError(null)
    try {
      await fn()
      await refresh()
    } catch (e) {
      setError(e.message)
    } finally {
      setBusy(false)
    }
  }

  const handleCreate = (kind, fields) =>
    run(async () => {
      await createTracker(agent, did, kind, fields)
      setShowCreate(false)
    })

  return (
    <div className="stack" style={{ gap: 16 }}>
      <div className="row spread">
        <h2 style={{ margin: 0 }}>Your trackers</h2>
        <button className="btn btn-primary" onClick={() => setShowCreate((s) => !s)} disabled={busy}>
          <Plus size={16} /> New
        </button>
      </div>

      {error && (
        <div className="card" style={{ borderColor: 'var(--color-error)', color: 'var(--color-error)' }}>
          {error}
        </div>
      )}

      {showCreate && <CreateForm onCreate={handleCreate} busy={busy} onCancel={() => setShowCreate(false)} />}

      {loading ? (
        <div className="stack">
          <TrackerCardSkeleton />
          <TrackerCardSkeleton />
        </div>
      ) : trackers.length === 0 ? (
        <div className="card muted">No trackers yet. Create one to get started.</div>
      ) : (
        <div className="stack fade-in">
          {trackers.map((t) => (
            <TrackerCard
              key={t.uri}
              tracker={t}
              entries={entries[t.uri] || []}
              busy={busy}
              onLog={(value, note) =>
                run(() =>
                  logEntry(agent, did, {
                    trackerUri: t.uri,
                    trackerKind: t.kind,
                    date: todayLocalDate(),
                    value,
                    note,
                    visibility: t.value?.visibility || 'unlisted',
                  }),
                )
              }
              onUnlogToday={() => run(() => deleteEntryForDate(agent, did, t.uri, todayLocalDate()))}
              onDelete={() => run(() => deleteTracker(agent, did, t.kind, t.rkey))}
              onToggleVisibility={() =>
                run(() =>
                  updateTracker(agent, did, t.kind, t.rkey, {
                    visibility: t.value?.visibility === 'public' ? 'unlisted' : 'public',
                  }),
                )
              }
              onToggleMilestone={(id) => run(() => toggleMilestone(agent, did, t.rkey, id))}
              onAddMilestone={(title) =>
                run(() =>
                  mutateProject(agent, did, t.rkey, (p) => ({
                    ...p,
                    milestones: [
                      ...(p.milestones || []),
                      { id: generateRkey(), title, done: false, order: (p.milestones || []).length },
                    ],
                  })),
                )
              }
            />
          ))}
        </div>
      )}
    </div>
  )
}

// ---------- create form ----------

function CreateForm({ onCreate, busy, onCancel }) {
  const [kind, setKind] = useState('habit')
  const [name, setName] = useState('')
  const [unit, setUnit] = useState('')
  const [scale, setScale] = useState(0)
  // habit
  const [polarity, setPolarity] = useState('good')
  // target
  const [targetValue, setTargetValue] = useState('')
  const [direction, setDirection] = useState('increase')
  const [aggregation, setAggregation] = useState('latest')
  const [targetDate, setTargetDate] = useState('')
  // average
  const [period, setPeriod] = useState('week')
  const [scope, setScope] = useState('current')

  const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)

  const submit = (e) => {
    e.preventDefault()
    if (!name.trim()) return
    const base = { name: name.trim(), visibility: 'unlisted' }
    let fields
    if (kind === 'habit') {
      fields = { ...base, polarity, schedule: { type: 'daily' } }
    } else if (kind === 'target') {
      const s = Number(scale) || 0
      fields = {
        ...base,
        unit: unit || undefined,
        startValue: 0,
        targetValue: toStored(Number(targetValue) || 0, s),
        direction,
        aggregation,
        scale: s,
        startDate: new Date().toISOString(),
        targetDate: dateToIso(targetDate),
      }
    } else if (kind === 'average') {
      fields = {
        ...base,
        unit: unit || undefined,
        period,
        scope,
        scale: Number(scale) || 0,
      }
    } else {
      fields = { ...base, milestones: [] }
    }
    onCreate(kind, fields)
  }

  return (
    <form className="card stack" onSubmit={submit}>
      <div className="field">
        <label>Type</label>
        <select className="select" value={kind} onChange={(e) => setKind(e.target.value)}>
          {TRACKER_KINDS.map((k) => (
            <option key={k} value={k}>
              {k}
            </option>
          ))}
        </select>
      </div>
      <div className="field">
        <label>Name</label>
        <input className="input" value={name} onChange={(e) => setName(e.target.value)} placeholder="e.g. Read daily" />
      </div>

      {kind === 'habit' && (
        <div className="field">
          <label>Polarity</label>
          <select className="select" value={polarity} onChange={(e) => setPolarity(e.target.value)}>
            <option value="good">good (do it)</option>
            <option value="bad">bad (avoid it)</option>
          </select>
        </div>
      )}

      {kind === 'target' && (
        <>
          <div className="row" style={{ gap: 8 }}>
            <div className="field" style={{ flex: 1 }}>
              <label>Target value</label>
              <input className="input" type="number" value={targetValue} onChange={(e) => setTargetValue(e.target.value)} />
            </div>
            <div className="field" style={{ flex: 1 }}>
              <label>Unit</label>
              <input className="input" value={unit} onChange={(e) => setUnit(e.target.value)} placeholder="km, kg…" />
            </div>
          </div>
          <div className="row" style={{ gap: 8 }}>
            <div className="field" style={{ flex: 1 }}>
              <label>Direction</label>
              <select className="select" value={direction} onChange={(e) => setDirection(e.target.value)}>
                <option value="increase">increase</option>
                <option value="decrease">decrease</option>
              </select>
            </div>
            <div className="field" style={{ flex: 1 }}>
              <label>Aggregation</label>
              <select className="select" value={aggregation} onChange={(e) => setAggregation(e.target.value)}>
                <option value="latest">latest</option>
                <option value="sum">sum</option>
              </select>
            </div>
          </div>
          <div className="row" style={{ gap: 8 }}>
            <div className="field" style={{ flex: 1 }}>
              <label>Decimal places (scale)</label>
              <input className="input" type="number" min="0" max="6" value={scale} onChange={(e) => setScale(e.target.value)} />
            </div>
            <div className="field" style={{ flex: 1 }}>
              <label>Target date</label>
              <input className="input" type="date" value={targetDate} onChange={(e) => setTargetDate(e.target.value)} />
            </div>
          </div>
        </>
      )}

      {kind === 'average' && (
        <>
          <div className="row" style={{ gap: 8 }}>
            <div className="field" style={{ flex: 1 }}>
              <label>Unit</label>
              <input className="input" value={unit} onChange={(e) => setUnit(e.target.value)} />
            </div>
            <div className="field" style={{ flex: 1 }}>
              <label>Decimal places (scale)</label>
              <input className="input" type="number" min="0" max="6" value={scale} onChange={(e) => setScale(e.target.value)} />
            </div>
          </div>
          <div className="row" style={{ gap: 8 }}>
            <div className="field" style={{ flex: 1 }}>
              <label>Period</label>
              <select className="select" value={period} onChange={(e) => setPeriod(e.target.value)}>
                <option value="day">day</option>
                <option value="week">week</option>
                <option value="month">month</option>
                <option value="rolling">rolling</option>
              </select>
            </div>
            <div className="field" style={{ flex: 1 }}>
              <label>Scope</label>
              <select className="select" value={scope} onChange={(e) => setScope(e.target.value)}>
                <option value="current">current</option>
                <option value="overall">overall</option>
              </select>
            </div>
          </div>
        </>
      )}

      <div className="row" style={{ gap: 8 }}>
        <button className="btn btn-primary" disabled={busy || !name.trim()}>
          Create
        </button>
        <button type="button" className="btn btn-ghost" onClick={onCancel} disabled={busy}>
          Cancel
        </button>
      </div>
    </form>
  )
}

// ---------- per-kind card ----------

function TrackerCard({ tracker, entries, busy, onLog, onUnlogToday, onDelete, onToggleVisibility, onToggleMilestone, onAddMilestone }) {
  const { kind, value } = tracker
  const isPublic = value?.visibility === 'public'
  return (
    <div className="card stack">
      <div className="row spread">
        <div className="row" style={{ gap: 8 }}>
          <span className="pill">{kind}</span>
          <strong>{value?.name}</strong>
        </div>
        <div className="row" style={{ gap: 6 }}>
          <button className="btn btn-ghost" title={isPublic ? 'Public — make unlisted' : 'Unlisted — make public'} onClick={onToggleVisibility} disabled={busy}>
            {isPublic ? <Eye size={16} /> : <EyeOff size={16} />}
          </button>
          <button className="btn btn-ghost" title="Delete tracker" onClick={onDelete} disabled={busy}>
            <Trash2 size={16} />
          </button>
        </div>
      </div>

      {kind === 'habit' && <HabitBody entries={entries} value={value} busy={busy} onLog={onLog} onUnlogToday={onUnlogToday} />}
      {kind === 'target' && <TargetBody entries={entries} value={value} busy={busy} onLog={onLog} />}
      {kind === 'average' && <AverageBody entries={entries} value={value} busy={busy} onLog={onLog} />}
      {kind === 'project' && <ProjectBody value={value} busy={busy} onToggleMilestone={onToggleMilestone} onAddMilestone={onAddMilestone} />}
    </div>
  )
}

function HabitBody({ entries, value, busy, onLog, onUnlogToday }) {
  const today = todayLocalDate()
  const todayEntry = entries.find((e) => e.value?.date === today)
  const todayState = todayEntry ? (todayEntry.value.value ? 'yes' : 'no') : '—'
  const yesCount = entries.filter((e) => e.value?.value === 1).length
  return (
    <div className="stack" style={{ gap: 8 }}>
      <div className="secondary" style={{ fontSize: 14 }}>
        Today: <strong>{todayState}</strong> · {yesCount} day(s) logged yes
        {value?.polarity === 'bad' ? ' · (bad habit — "no" is success)' : ''}
      </div>
      <div className="row" style={{ gap: 8 }}>
        <button className="btn btn-primary" onClick={() => onLog(1)} disabled={busy}>
          Yes
        </button>
        <button className="btn" onClick={() => onLog(0)} disabled={busy}>
          No
        </button>
        {todayEntry && (
          <button className="btn btn-ghost" onClick={onUnlogToday} disabled={busy}>
            Clear today
          </button>
        )}
      </div>
    </div>
  )
}

function TargetBody({ entries, value, busy, onLog }) {
  const scale = value?.scale || 0
  const [input, setInput] = useState('')
  const raws = entries.map((e) => e.value?.value || 0)
  const currentRaw = value?.aggregation === 'sum' ? raws.reduce((s, v) => s + v, 0) : raws.length ? raws[raws.length - 1] : (value?.startValue || 0)
  const current = fromStored(currentRaw, scale)
  const target = fromStored(value?.targetValue || 0, scale)
  const pace = targetPace({
    startValue: fromStored(value?.startValue || 0, scale),
    targetValue: target,
    startDate: value?.startDate,
    targetDate: value?.targetDate,
    direction: value?.direction || 'increase',
    current,
  })
  return (
    <div className="stack" style={{ gap: 8 }}>
      <div className="secondary" style={{ fontSize: 14 }}>
        {current} / {target} {value?.unit || ''}
        {pace.hasPace && (
          <span className="pill" style={{ marginLeft: 8, color: pace.onPace ? 'var(--color-success)' : 'var(--color-warning)' }}>
            {pace.onPace ? 'on pace' : 'behind pace'}
          </span>
        )}
      </div>
      <div className="row" style={{ gap: 8 }}>
        <input className="input" type="number" placeholder="value today" value={input} onChange={(e) => setInput(e.target.value)} style={{ maxWidth: 160 }} />
        <button
          className="btn btn-primary"
          disabled={busy || input === ''}
          onClick={() => {
            onLog(toStored(Number(input), scale))
            setInput('')
          }}
        >
          Log
        </button>
      </div>
    </div>
  )
}

function AverageBody({ entries, value, busy, onLog }) {
  const scale = value?.scale || 0
  const [input, setInput] = useState('')
  const raws = entries.map((e) => e.value?.value || 0)
  const meanRaw = raws.length ? raws.reduce((s, v) => s + v, 0) / raws.length : 0
  const mean = fromStored(meanRaw, scale)
  const target = value?.target != null ? fromStored(value.target, scale) : null
  return (
    <div className="stack" style={{ gap: 8 }}>
      <div className="secondary" style={{ fontSize: 14 }}>
        avg {mean.toFixed(scale)} {value?.unit || ''} {target != null ? `(target ${target})` : ''} · {raws.length} entr(ies) · {value?.period}/{value?.scope}
      </div>
      <div className="row" style={{ gap: 8 }}>
        <input className="input" type="number" placeholder="value today" value={input} onChange={(e) => setInput(e.target.value)} style={{ maxWidth: 160 }} />
        <button
          className="btn btn-primary"
          disabled={busy || input === ''}
          onClick={() => {
            onLog(toStored(Number(input), scale))
            setInput('')
          }}
        >
          Log
        </button>
      </div>
    </div>
  )
}

function ProjectBody({ value, busy, onToggleMilestone, onAddMilestone }) {
  const [title, setTitle] = useState('')
  const milestones = value?.milestones || []
  const pct = Math.round(projectPercent(value) * 100)
  return (
    <div className="stack" style={{ gap: 8 }}>
      <div className="secondary" style={{ fontSize: 14 }}>
        {pct}% complete · {milestones.filter((m) => m.done).length}/{milestones.length} milestones
      </div>
      <div style={{ height: 8, background: 'var(--color-surface-2)', borderRadius: 999, overflow: 'hidden' }}>
        <div style={{ width: `${pct}%`, height: '100%', background: 'var(--color-accent)' }} />
      </div>
      <div className="stack" style={{ gap: 4 }}>
        {milestones.map((m) => (
          <label key={m.id} className="row" style={{ gap: 8, cursor: 'pointer' }}>
            <input type="checkbox" checked={!!m.done} onChange={() => onToggleMilestone(m.id)} disabled={busy} />
            <span style={{ textDecoration: m.done ? 'line-through' : 'none', color: m.done ? 'var(--color-text-muted)' : 'inherit' }}>{m.title}</span>
          </label>
        ))}
      </div>
      <div className="row" style={{ gap: 8 }}>
        <input className="input" placeholder="add milestone" value={title} onChange={(e) => setTitle(e.target.value)} />
        <button
          className="btn"
          disabled={busy || !title.trim()}
          onClick={() => {
            onAddMilestone(title.trim())
            setTitle('')
          }}
        >
          Add
        </button>
      </div>
    </div>
  )
}
