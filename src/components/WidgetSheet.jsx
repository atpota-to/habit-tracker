import { useState, useEffect, useMemo } from 'react'
import { Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import DashboardWidget from './DashboardWidget.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import { TextField } from './grain/Field.jsx'
import Select from './grain/Select.jsx'
import Toggle from './grain/Toggle.jsx'
import Btn from './grain/Btn.jsx'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { useTrackers, createWidget, updateWidget, deleteWidget } from '../state/trackerStore.js'

// Chart kinds a widget can be. Widgets bind to the data-bearing substrates
// (number/time/list/dataset); projects carry no datapoints.
const CHARTABLE_SUBSTRATES = ['number', 'time', 'list', 'dataset']
// Labels name the MARK THAT IS DRAWN. Grain has no line and no area mark — both
// of those stored types render one flat bar per day — so `line` reads "Daily
// bars" and `area` is offered only to a widget that already carries it (the
// `type` enum is lexicon-backed and nothing may be deleted from it, but a new
// widget should not be able to pick two options that draw the same chart).
const BASE_TYPES = [
  { value: 'heatmap', label: 'Calendar grid' },
  { value: 'line', label: 'Daily bars' },
  { value: 'bar', label: 'Bars, grouped by period' },
  { value: 'stat', label: 'Big number' },
]
const LEGACY_AREA_TYPE = { value: 'area', label: 'Daily bars (area)' }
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

const titleCase = (s) => s[0].toUpperCase() + s.slice(1)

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

// GRAIN: every option is a row or a bare select — no accordions, no "advanced"
// gate, and the live preview renders the real widget, not a mock.
export default function WidgetSheet({ open, dashboardUri, uri, onClose }) {
  const { trackers, widgets } = useTrackers()
  const editing = widgets.find((w) => w.uri === uri) || null
  // Trackers in a permissioned space are left out: a widget is a public record
  // that stores the charted tracker's at:// URI, which for a space tracker
  // would publish the private space and the record inside it (see
  // trackerStore.createWidget). Private dashboards are a follow-up.
  const options = trackers.filter(
    (t) => !t.value?.archivedAt && !t.space && CHARTABLE_SUBSTRATES.includes(substrateOf(t)),
  )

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
    setConfirm(false)
    setType(v?.type || 'heatmap')
    setTrackerUri(v?.tracker || '')
    setTitle(v?.title || '')
    setRangeDays(Number(c.rangeDays) || 0)
    setPeriod(c.period || 'week')
    setAggregation(c.aggregation || 'sum')
    setStat(c.stat || 'total')
    setShowGoal(!!c.showGoal)
    setDatasetSource(c.basis === 'field' || c.basis === 'rollup' ? `${c.basis}:${c.fieldKey || ''}` : 'count')
  }, [open, uri])

  const selected = trackers.find((t) => t.uri === trackerUri) || null
  const selSubstrate = substrateOf(selected)
  const isDataset = selSubstrate === 'dataset'
  const isList = selSubstrate === 'list'
  const isTime = selSubstrate === 'time'

  const types = useMemo(() => {
    const base = type === 'area' ? [...BASE_TYPES, LEGACY_AREA_TYPE] : BASE_TYPES
    if (isList) return [...base, DISTRIBUTION_TYPE]
    if (isTime) return [...base, TIME_DISTRIBUTION_TYPE]
    return base
  }, [isList, isTime, type])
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
      // createWidget returns null when it refuses (a space tracker); the toast
      // it raised explains why, so stay open rather than closing on a no-op.
      else if (!(await createWidget(dashboardUri, fields))) return
      onClose()
    } catch {
      /* store surfaces a toast */
    } finally {
      setSubmitting(false)
    }
  }

  const footer = (
    <div className="g-cols">
      <Btn block onClick={onClose} disabled={submitting}>
        Cancel
      </Btn>
      <Btn variant="primary" block onClick={submit} disabled={!trackerUri || submitting} loading={submitting}>
        {submitting ? 'Saving…' : editing ? 'Save widget' : 'Add widget'}
      </Btn>
    </div>
  )

  return (
    <Sheet open={open} onClose={onClose} title={editing ? 'Edit widget' : 'Add widget'} footer={footer}>
      {/* The tracker leads: the chart types on offer depend on its substrate
          (Distribution is List/Time-only, datasets add a Measure), so the type
          list is right on first render instead of quietly resetting later. */}
      <Section label="Tracker">
        {options.length === 0 ? (
          <p className="g-lede">
            Create a Number, Time, List, or Multi-field tracker first. Those carry the datapoints charts read.
          </p>
        ) : (
          <Group>
            {options.map((t) => {
              const on = trackerUri === t.uri
              const sub = substrateOf(t)
              return (
                <Row
                  key={t.uri}
                  units={2}
                  on={on}
                  icon={<TrackerGlyph icon={t.value?.icon} substrate={sub} size={16} />}
                  label={t.value?.name || 'Untitled'}
                  value={SUBSTRATE_META[sub]?.label}
                  tone={on ? 'ink' : 'quiet'}
                  onPress={() => setTrackerUri(t.uri)}
                  aria-pressed={on}
                />
              )
            })}
          </Group>
        )}
      </Section>

      <Section label="Configuration">
        <div className="g-stack">
          <Select label="Chart type" value={type} onChange={setType} options={types} />

          {isDataset && type !== 'distribution' && (
            <Select
              label="Measure"
              value={datasetSource}
              onChange={setDatasetSource}
              options={sourceOpts}
              hint="Which field, rollup, or the count of rows this chart plots."
            />
          )}

          {type !== 'stat' && type !== 'distribution' && (
            <Select
              label="Date range"
              value={String(rangeDays)}
              onChange={(v) => setRangeDays(Number(v))}
              options={RANGES.map((r) => ({ value: String(r.value), label: r.label }))}
            />
          )}

          {type === 'bar' && (
            <div className="g-cols">
              <Select
                label="Bucket"
                value={period}
                onChange={setPeriod}
                options={PERIODS.map((p) => ({ value: p, label: titleCase(p) }))}
              />
              <Select
                label="Aggregate"
                value={aggregation}
                onChange={setAggregation}
                options={AGGS.map((a) => ({ value: a, label: titleCase(a) }))}
              />
            </div>
          )}

          {type === 'stat' && (
            <Select
              label="Statistic"
              value={stat}
              onChange={setStat}
              options={STATS.map((s) => ({ value: s, label: titleCase(s) }))}
              hint="Streak & success rate apply to streak goals. List & Multi-field charts count items per day; Time charts sum tracked time per day."
            />
          )}

          {type === 'distribution' && (
            <p className="g-lede">
              {isTime
                ? 'Where the time went: total tracked time per category.'
                : 'Tallies each choice logged in this List tracker.'}
            </p>
          )}

          {(type === 'line' || type === 'area') && (
            <Group>
              <Toggle label="Goal line" sub="Draw the target across the chart" checked={showGoal} onChange={setShowGoal} />
            </Group>
          )}
        </div>
      </Section>

      {/* Last: the title defaults from the tracker name, so it can only be
          sensibly filled once the tracker above is picked. */}
      <div className="g-mt-5">
        <TextField
          label="Title (optional)"
          value={title}
          onChange={setTitle}
          placeholder="Defaults to the tracker name"
        />
      </div>

      {preview && (
        <Section label="Preview">
          <DashboardWidget widget={preview} />
        </Section>
      )}

      {editing && (
        <Section label="Danger">
          {!confirm ? (
            <Btn variant="danger" block icon={<Trash2 size={16} />} onClick={() => setConfirm(true)}>
              Remove widget
            </Btn>
          ) : (
            <Btn
              variant="danger"
              block
              onClick={async () => {
                await deleteWidget(editing)
                onClose()
              }}
            >
              Confirm remove
            </Btn>
          )}
          <p className="g-lede g-mt-3">Removing a widget touches neither the tracker nor its data.</p>
        </Section>
      )}
    </Sheet>
  )
}
