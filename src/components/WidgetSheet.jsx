import { useState, useEffect, useMemo } from 'react'
import { Check, Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import DashboardWidget from './DashboardWidget.jsx'
import { KIND_META } from '../constants/kinds.js'
import { useTrackers, createWidget, updateWidget, deleteWidget } from '../state/trackerStore.js'

// Chart kinds a widget can be. Projects have no datapoints, so widgets bind to
// the data-bearing kinds (habit/target/average).
const TYPES = [
  { value: 'heatmap', label: 'Calendar heatmap' },
  { value: 'line', label: 'Line chart' },
  { value: 'area', label: 'Area chart' },
  { value: 'bar', label: 'Bar chart' },
  { value: 'stat', label: 'Big number' },
]
const RANGES = [
  { value: 0, label: 'All time' },
  { value: 30, label: '30 days' },
  { value: 90, label: '90 days' },
  { value: 180, label: '6 months' },
  { value: 365, label: '1 year' },
]
const PERIODS = ['day', 'week', 'month', 'year']
const AGGS = ['sum', 'mean', 'max', 'min', 'last', 'count']
const GRANULARITIES = [
  { value: 'daily', label: 'Daily (one cell per day)' },
  { value: 'weekly', label: 'Weekly (one cell per week)' },
  { value: 'monthly', label: 'Monthly (one cell per month)' },
]
const STATS = ['total', 'average', 'current', 'best', 'days', 'streak', 'rate']
const CHARTABLE = ['habit', 'target', 'average']

export default function WidgetSheet({ open, dashboardUri, uri, onClose }) {
  const { trackers, widgets } = useTrackers()
  const editing = widgets.find((w) => w.uri === uri) || null
  const options = trackers.filter((t) => !t.value?.archivedAt && CHARTABLE.includes(t.kind))

  const [type, setType] = useState('heatmap')
  const [trackerUri, setTrackerUri] = useState('')
  const [title, setTitle] = useState('')
  const [rangeDays, setRangeDays] = useState(0)
  const [period, setPeriod] = useState('week')
  const [aggregation, setAggregation] = useState('sum')
  const [granularity, setGranularity] = useState('daily')
  const [stat, setStat] = useState('total')
  const [showGoal, setShowGoal] = useState(false)
  const [confirm, setConfirm] = useState(false)
  const [submitting, setSubmitting] = useState(false)

  useEffect(() => {
    if (!open) return
    const v = editing?.value
    const c = v?.config || {}
    setType(v?.type || 'heatmap')
    setTrackerUri(v?.tracker || '')
    setTitle(v?.title || '')
    setRangeDays(Number(c.rangeDays) || 0)
    setPeriod(c.period || 'week')
    setAggregation(c.aggregation || 'sum')
    setGranularity(c.granularity || 'daily')
    setStat(c.stat || 'total')
    setShowGoal(!!c.showGoal)
    setConfirm(false)
  }, [open, uri])

  // Build the config object for the current type (only the relevant keys).
  const config = useMemo(() => {
    const c = {}
    if (type !== 'stat') c.rangeDays = rangeDays || undefined
    if (type === 'bar') {
      c.period = period
      c.aggregation = aggregation
    }
    if (type === 'heatmap') {
      c.granularity = granularity
      if (granularity !== 'daily') c.aggregation = aggregation
    }
    if (type === 'line' || type === 'area') c.showGoal = showGoal || undefined
    if (type === 'stat') c.stat = stat
    return c
  }, [type, rangeDays, period, aggregation, granularity, stat, showGoal])

  const preview = trackerUri
    ? { uri: 'preview', value: { type, tracker: trackerUri, title: title.trim() || undefined, config } }
    : null

  const submit = async () => {
    if (!trackerUri || submitting) return
    setSubmitting(true)
    try {
      const fields = { type, tracker: trackerUri, title: title.trim() || undefined, config }
      if (editing) await updateWidget(editing, fields)
      else await createWidget(dashboardUri, fields)
      onClose()
    } catch {
      /* store surfaces a toast */
    } finally {
      setSubmitting(false)
    }
  }

  const footer = (
    <>
      <button className="btn btn-ghost grow" onClick={onClose} disabled={submitting}>
        Cancel
      </button>
      <button className="btn btn-primary grow" onClick={submit} disabled={!trackerUri || submitting}>
        {submitting ? 'Saving…' : editing ? 'Save widget' : 'Add widget'}
      </button>
    </>
  )

  return (
    <Sheet open={open} onClose={onClose} title={editing ? 'Edit widget' : 'Add widget'} footer={footer}>
      <div className="stack gap-16">
        <div className="field">
          <label>Chart type</label>
          <select className="input" value={type} onChange={(e) => setType(e.target.value)}>
            {TYPES.map((t) => (
              <option key={t.value} value={t.value}>
                {t.label}
              </option>
            ))}
          </select>
        </div>

        <div className="field">
          <label>Tracker</label>
          {options.length === 0 ? (
            <p className="tiny muted">Create a habit, target, or average tracker first — those carry the datapoints charts read.</p>
          ) : (
            <div className="folder-picklist">
              {options.map((t) => {
                const on = trackerUri === t.uri
                return (
                  <button
                    key={t.uri}
                    type="button"
                    className={`folder-pick${on ? ' on' : ''}`}
                    onClick={() => setTrackerUri(t.uri)}
                  >
                    <span className="folder-pick-glyph">
                      <TrackerGlyph icon={t.value?.icon} kind={t.kind} size={16} />
                    </span>
                    <span className="grow truncate">{t.value?.name || 'Untitled'}</span>
                    <span className="tiny muted">{KIND_META[t.kind]?.label}</span>
                    <span className={`folder-pick-check${on ? ' on' : ''}`}>{on && <Check size={13} strokeWidth={3} />}</span>
                  </button>
                )
              })}
            </div>
          )}
        </div>

        {type !== 'stat' && (
          <div className="field">
            <label>Date range</label>
            <select className="input" value={rangeDays} onChange={(e) => setRangeDays(Number(e.target.value))}>
              {RANGES.map((r) => (
                <option key={r.value} value={r.value}>
                  {r.label}
                </option>
              ))}
            </select>
          </div>
        )}

        {type === 'bar' && (
          <div className="row gap-16">
            <div className="field grow">
              <label>Bucket</label>
              <select className="input" value={period} onChange={(e) => setPeriod(e.target.value)}>
                {PERIODS.map((p) => (
                  <option key={p} value={p}>
                    {p[0].toUpperCase() + p.slice(1)}
                  </option>
                ))}
              </select>
            </div>
            <div className="field grow">
              <label>Aggregate</label>
              <select className="input" value={aggregation} onChange={(e) => setAggregation(e.target.value)}>
                {AGGS.map((a) => (
                  <option key={a} value={a}>
                    {a[0].toUpperCase() + a.slice(1)}
                  </option>
                ))}
              </select>
            </div>
          </div>
        )}

        {type === 'heatmap' && (
          <div className="field">
            <label>Cell granularity</label>
            <select className="input" value={granularity} onChange={(e) => setGranularity(e.target.value)}>
              {GRANULARITIES.map((g) => (
                <option key={g.value} value={g.value}>
                  {g.label}
                </option>
              ))}
            </select>
            {granularity !== 'daily' && (
              <>
                <label style={{ marginTop: 10 }}>Aggregate each {granularity === 'weekly' ? 'week' : 'month'}</label>
                <select className="input" value={aggregation} onChange={(e) => setAggregation(e.target.value)}>
                  {AGGS.map((a) => (
                    <option key={a} value={a}>
                      {a[0].toUpperCase() + a.slice(1)}
                    </option>
                  ))}
                </select>
              </>
            )}
            <p className="tiny muted">Weekly / monthly cells fit a long range without crowding.</p>
          </div>
        )}

        {type === 'stat' && (
          <div className="field">
            <label>Statistic</label>
            <select className="input" value={stat} onChange={(e) => setStat(e.target.value)}>
              {STATS.map((s) => (
                <option key={s} value={s}>
                  {s[0].toUpperCase() + s.slice(1)}
                </option>
              ))}
            </select>
            <p className="tiny muted">Streak &amp; success rate apply to habits.</p>
          </div>
        )}

        {(type === 'line' || type === 'area') && (
          <label className="row" style={{ gap: 8, cursor: 'pointer' }}>
            <input type="checkbox" checked={showGoal} onChange={(e) => setShowGoal(e.target.checked)} />
            <span>Show goal / target line</span>
          </label>
        )}

        <div className="field">
          <label>Title (optional)</label>
          <input
            className="input"
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            placeholder="Defaults to the tracker name"
          />
        </div>

        {preview && (
          <div className="field">
            <label>Preview</label>
            <DashboardWidget widget={preview} />
          </div>
        )}
      </div>
    </Sheet>
  )
}
