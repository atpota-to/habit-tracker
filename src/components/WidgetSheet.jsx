import { useState, useEffect, useMemo } from 'react'
import { Check } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import DashboardWidget from './DashboardWidget.jsx'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { useTrackers, createWidget, updateWidget, deleteWidget } from '../state/trackerStore.js'

// Chart kinds a widget can be. Widgets bind to the data-bearing substrates
// (number/time/list/dataset); projects carry no datapoints.
const CHARTABLE_SUBSTRATES = ['number', 'time', 'list', 'dataset']
const BASE_TYPES = [
  { value: 'heatmap', label: 'Calendar heatmap' },
  { value: 'line', label: 'Line chart' },
  { value: 'area', label: 'Area chart' },
  { value: 'bar', label: 'Bar chart' },
  { value: 'stat', label: 'Big number' },
]
// Distribution reads the per-entry `choice`: a List's picked vocabulary word,
// or a Time session's category (summed seconds per bucket).
const DISTRIBUTION_TYPE = { value: 'distribution', label: 'Choice distribution' }
const TIME_DISTRIBUTION_TYPE = { value: 'distribution', label: 'Category breakdown' }
const RANGES = [
  { value: 0, label: 'All time' },
  { value: 30, label: '30 days' },
  { value: 90, label: '90 days' },
  { value: 180, label: '6 months' },
  { value: 365, label: '1 year' },
]
const PERIODS = ['day', 'week', 'month', 'year']
const AGGS = ['sum', 'mean', 'max', 'min', 'last', 'count']
const STATS = ['total', 'average', 'current', 'best', 'days', 'streak', 'rate']
const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']

// The dataset source picker encodes basis+key as a single select value:
// 'count' | 'field:<key>' | 'rollup:<key>'.
function datasetSourceOptions(tracker) {
  const v = tracker?.value || {}
  const opts = [{ value: 'count', label: 'Row count' }]
  for (const f of v.fields || []) {
    if (NUMERIC_FIELD_TYPES.includes(f.type)) opts.push({ value: `field:${f.key}`, label: f.label || f.key })
  }
  for (const r of v.rollups || []) opts.push({ value: `rollup:${r.key}`, label: `${r.label || r.key} (rollup)` })
  return opts
}

export default function WidgetSheet({ open, dashboardUri, uri, onClose }) {
  const { trackers, widgets } = useTrackers()
  const editing = widgets.find((w) => w.uri === uri) || null
  const options = trackers.filter((t) => !t.value?.archivedAt && CHARTABLE_SUBSTRATES.includes(substrateOf(t)))

  const [type, setType] = useState('heatmap')
  const [trackerUri, setTrackerUri] = useState('')
  const [title, setTitle] = useState('')
  const [rangeDays, setRangeDays] = useState(0)
  const [period, setPeriod] = useState('week')
  const [aggregation, setAggregation] = useState('sum')
  const [stat, setStat] = useState('total')
  const [showGoal, setShowGoal] = useState(false)
  const [datasetSource, setDatasetSource] = useState('count')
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
    setStat(c.stat || 'total')
    setShowGoal(!!c.showGoal)
    setDatasetSource(c.basis === 'field' || c.basis === 'rollup' ? `${c.basis}:${c.fieldKey || ''}` : 'count')
    setConfirm(false)
  }, [open, uri])

  const selected = trackers.find((t) => t.uri === trackerUri) || null
  const selSubstrate = substrateOf(selected)
  const isDataset = selSubstrate === 'dataset'
  const isList = selSubstrate === 'list'
  const isTime = selSubstrate === 'time'

  const types = useMemo(
    () => (isList ? [...BASE_TYPES, DISTRIBUTION_TYPE] : isTime ? [...BASE_TYPES, TIME_DISTRIBUTION_TYPE] : BASE_TYPES),
    [isList, isTime]
  )
  const sourceOpts = useMemo(() => (isDataset ? datasetSourceOptions(selected) : []), [isDataset, selected])

  // Keep `type`/`datasetSource` valid when the chosen tracker changes.
  useEffect(() => {
    if (!isList && !isTime && type === 'distribution') setType('heatmap')
  }, [isList, isTime, type])
  useEffect(() => {
    if (isDataset && !sourceOpts.some((o) => o.value === datasetSource)) setDatasetSource('count')
  }, [isDataset, sourceOpts, datasetSource])

  // Build the config object for the current type (only the relevant keys).
  const config = useMemo(() => {
    const c = {}
    if (type !== 'stat' && type !== 'distribution') c.rangeDays = rangeDays || undefined
    if (type === 'bar') {
      c.period = period
      c.aggregation = aggregation
    }
    if (type === 'line' || type === 'area') c.showGoal = showGoal || undefined
    if (type === 'stat') c.stat = stat
    if (isDataset && type !== 'distribution') {
      const [basis, key] = datasetSource.split(':')
      c.basis = basis
      if (key) c.fieldKey = key
    }
    return c
  }, [type, rangeDays, period, aggregation, stat, showGoal, isDataset, datasetSource])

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
            {types.map((t) => (
              <option key={t.value} value={t.value}>
                {t.label}
              </option>
            ))}
          </select>
        </div>

        <div className="field">
          <label>Tracker</label>
          {options.length === 0 ? (
            <p className="tiny muted">Create a Number, Time, List, or Multi-field tracker first — those carry the datapoints charts read.</p>
          ) : (
            <div className="folder-picklist">
              {options.map((t) => {
                const on = trackerUri === t.uri
                const sub = substrateOf(t)
                return (
                  <button
                    key={t.uri}
                    type="button"
                    className={`folder-pick${on ? ' on' : ''}`}
                    onClick={() => setTrackerUri(t.uri)}
                  >
                    <span className="folder-pick-glyph">
                      <TrackerGlyph icon={t.value?.icon} substrate={sub} size={16} />
                    </span>
                    <span className="grow truncate">{t.value?.name || 'Untitled'}</span>
                    <span className="tiny muted">{SUBSTRATE_META[sub]?.label}</span>
                    <span className={`folder-pick-check${on ? ' on' : ''}`}>{on && <Check size={13} strokeWidth={3} />}</span>
                  </button>
                )
              })}
            </div>
          )}
        </div>

        {isDataset && type !== 'distribution' && (
          <div className="field">
            <label>Measure</label>
            <select className="input" value={datasetSource} onChange={(e) => setDatasetSource(e.target.value)}>
              {sourceOpts.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
            <p className="tiny muted">Which field, rollup, or the count of rows this chart plots.</p>
          </div>
        )}

        {type !== 'stat' && type !== 'distribution' && (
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
            <p className="tiny muted">Streak &amp; success rate apply to streak goals. List &amp; Multi-field charts count items per day; Time charts sum tracked time per day.</p>
          </div>
        )}

        {type === 'distribution' && (
          <p className="tiny muted">
            {isTime
              ? 'Where the time went — total tracked time per category.'
              : 'Tallies each choice logged in this List tracker.'}
          </p>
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
