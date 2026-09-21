import { useState, useEffect, useMemo } from 'react'
import { useLocation } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import Words from './mt/Words.jsx'
import Btn from './mt/Btn.jsx'
import Sw from './mt/Sw.jsx'
import Empty from './mt/Empty.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import DashboardWidget from './DashboardWidget.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { SUBSTRATE_META, substrateOf, hasActiveGoal } from '../constants/kinds.js'
import { useTrackers, createWidget, updateWidget, deleteWidget } from '../state/trackerStore.js'

// Charts bind to the data-bearing substrates; a project carries milestones,
// not datapoints.
const CHARTABLE = ['number', 'time', 'list', 'dataset']

// The words name the MARK THAT IS DRAWN, not the stored id. A `line` draws as
// a LANE for any track that has marks — a number's bars, a time track's clips,
// a list's flags, a dataset's row stacks — so it reads "Lane";
// `area` is offered only to a widget that already carries it, because the
// lexicon enum can lose nothing but a new chart should not have two words for
// one mark.
const LANE_SUBSTRATES = ['number', 'time', 'list', 'dataset']
const TYPE_WORDS = (substrate, current) => {
  const daily = LANE_SUBSTRATES.includes(substrate) ? 'Lane' : 'Days'
  const base = [
    { id: 'heatmap', label: 'Calendar' },
    { id: 'line', label: daily },
    { id: 'bar', label: 'Periods' },
    { id: 'stat', label: 'Figure' },
  ]
  if (current === 'area') base.push({ id: 'area', label: `${daily} (area)` })
  if (substrate === 'list') base.push({ id: 'distribution', label: 'Choices' })
  if (substrate === 'time') base.push({ id: 'distribution', label: 'Categories' })
  return base
}

const RANGES = [
  { id: '0', label: 'All time' },
  { id: '30', label: '30 days' },
  { id: '90', label: '90 days' },
  { id: '180', label: '6 months' },
  { id: '365', label: '1 year' },
]
const PERIODS = [
  { id: 'day', label: 'Day' },
  { id: 'week', label: 'Week' },
  { id: 'month', label: 'Month' },
  { id: 'year', label: 'Year' },
]
const AGGS = ['sum', 'mean', 'max', 'min', 'last', 'count'].map((a) => ({
  id: a,
  label: a[0].toUpperCase() + a.slice(1),
}))
const STATS = [
  { id: 'total', label: 'Total' },
  { id: 'average', label: 'Average' },
  { id: 'current', label: 'Current' },
  { id: 'best', label: 'Best day' },
  { id: 'days', label: 'Days logged' },
  { id: 'streak', label: 'Streak' },
  { id: 'rate', label: 'Success rate' },
]
const YES_NO = [
  { id: 'yes', label: 'Yes' },
  { id: 'no', label: 'No' },
]
const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']

// A dataset's source encodes basis+key as one word id: 'count' |
// 'field:<key>' | 'rollup:<key>'.
function datasetSources(tracker) {
  const v = tracker?.value || {}
  const opts = [{ id: 'count', label: 'Rows' }]
  for (const f of v.fields || []) {
    if (NUMERIC_FIELD_TYPES.includes(f.type)) opts.push({ id: `field:${f.key}`, label: f.label || f.key })
  }
  for (const r of v.rollups || []) opts.push({ id: `rollup:${r.key}`, label: r.label || r.key })
  return opts
}

/**
 * The chart editor — MULTITRACK §G "Charts", §H — the page at
 * /insights/chart (uiStore.openWidgetEdit). The report it belongs to
 * (`dashboardUri`) and, when editing, the chart itself (`uri`) ride
 * history.state as the `hint`; opened cold, with no report to add to, the
 * page says so.
 *
 * The track is a run of rows, one of them marked CHOSEN. Everything else is a
 * row of WORDS: the mark, the range, the bucket, how it is reduced, which
 * figure, whether the goal is drawn. No select, no toggle, no colour picker —
 * the track's tape label already colours the series, and a note says so.
 */
export default function WidgetSheet() {
  const close = useClosePage('/insights')
  const { state } = useLocation()
  const hint = state?.hint || null
  const uri = hint?.uri || null
  const { trackers, widgets, status } = useTrackers()
  const editing = (uri && widgets.find((w) => w.uri === uri)) || null
  // A chart record backlinks its report, so an edit needs no second hint.
  const dashboardUri = hint?.dashboardUri || editing?.value?.dashboard || null

  if (!uri && !dashboardUri) {
    return (
      <PageFrame title="New chart" back="Charts" onClose={close}>
        <Empty
          title="No report to add to"
          copy="A chart is added from a report on the Charts tab — open one there and press Add."
          action={<Btn onClick={close}>Back</Btn>}
        />
      </PageFrame>
    )
  }

  // Asked for a chart that isn't in the store: still loading, or gone.
  if (uri && !editing) {
    return (
      <PageFrame title="Chart" back="Charts" onClose={close}>
        {status !== 'ready' ? (
          <SkeletonLines n={3} />
        ) : (
          <Empty
            title="No chart here"
            copy="This chart isn’t in your repository — it may have been removed from its report."
            action={<Btn onClick={close}>Back</Btn>}
          />
        )}
      </PageFrame>
    )
  }

  // The form seeds from the record once; a different record is a fresh form.
  return (
    <ChartEditor
      key={editing ? editing.uri : 'new'}
      editing={editing}
      dashboardUri={dashboardUri}
      trackers={trackers}
      close={close}
    />
  )
}

function ChartEditor({ editing, dashboardUri, trackers, close }) {
  // Tracks in a permissioned space are left out: a widget is a PUBLIC record
  // that stores the charted track's at:// URI, which for a space track would
  // publish the private space and the record inside it (see
  // trackerStore.createWidget and docs/SPACES.md). Private dashboards are a
  // follow-up.
  const options = trackers.filter(
    (t) => !t.value?.archivedAt && !t.space && CHARTABLE.includes(substrateOf(t)),
  )

  const v0 = editing?.value
  const c0 = v0?.config || {}
  const [type, setType] = useState(() => v0?.type || 'heatmap')
  const [trackerUri, setTrackerUri] = useState(() => v0?.tracker || '')
  const [title, setTitle] = useState(() => v0?.title || '')
  const [rangeDays, setRangeDays] = useState(() => Number(c0.rangeDays) || 0)
  const [period, setPeriod] = useState(() => c0.period || 'week')
  const [aggregation, setAggregation] = useState(() => c0.aggregation || 'sum')
  const [stat, setStat] = useState(() => c0.stat || 'total')
  const [showGoal, setShowGoal] = useState(() => !!c0.showGoal)
  const [source, setSource] = useState(() =>
    c0.basis === 'field' || c0.basis === 'rollup' ? `${c0.basis}:${c0.fieldKey || ''}` : 'count',
  )
  const [confirm, setConfirm] = useState(false)
  const [saving, setSaving] = useState(false)

  const selected = trackers.find((t) => t.uri === trackerUri) || null
  const substrate = substrateOf(selected)
  const isDataset = substrate === 'dataset'
  const isSplit = substrate === 'list' || substrate === 'time'
  const goalToDraw = hasActiveGoal(selected)
  const drawsLane = LANE_SUBSTRATES.includes(substrate) && (type === 'line' || type === 'area')

  const types = useMemo(() => TYPE_WORDS(substrate, type), [substrate, type])
  const sources = useMemo(() => (isDataset ? datasetSources(selected) : []), [isDataset, selected])

  // Keep `type` and the dataset source valid when the chosen track changes.
  useEffect(() => {
    if (!isSplit && type === 'distribution') setType('heatmap')
  }, [isSplit, type])
  useEffect(() => {
    if (isDataset && !sources.some((o) => o.id === source)) setSource('count')
  }, [isDataset, sources, source])

  const config = useMemo(() => {
    const c = {}
    if (type !== 'stat' && type !== 'distribution') c.rangeDays = rangeDays || undefined
    if (type === 'bar') {
      c.period = period
      c.aggregation = aggregation
    }
    if (type === 'line' || type === 'area' || type === 'bar') c.showGoal = showGoal || undefined
    if (type === 'stat') c.stat = stat
    if (isDataset && type !== 'distribution') {
      const [basis, key] = source.split(':')
      c.basis = basis
      if (key) c.fieldKey = key
    }
    return c
  }, [type, rangeDays, period, aggregation, stat, showGoal, isDataset, source])

  const preview = trackerUri
    ? { uri: 'preview', value: { type, tracker: trackerUri, title: title.trim() || undefined, config } }
    : null

  const submit = async () => {
    if (!trackerUri || saving) return
    setSaving(true)
    try {
      const fields = { type, tracker: trackerUri, title: title.trim() || undefined, config }
      if (editing) await updateWidget(editing, fields)
      // createWidget returns null when it refuses (a space track); the toast
      // it raised explains why, so stay here rather than leaving on a no-op.
      else if (!(await createWidget(dashboardUri, fields))) return
      close()
    } catch {
      /* the store surfaces its own toast */
    } finally {
      setSaving(false)
    }
  }

  const remove = async () => {
    if (!editing) return
    if (!confirm) {
      setConfirm(true)
      return
    }
    try {
      await deleteWidget(editing)
    } finally {
      close()
    }
  }

  return (
    <PageFrame
      title={editing ? 'Chart' : 'New chart'}
      back="Charts"
      onClose={close}
      foot={
        <>
          {editing ? (
            <Btn variant="text" onClick={remove} className={confirm ? 'mt-neg' : undefined}>
              {confirm ? 'Remove it from the report' : 'Remove chart'}
            </Btn>
          ) : (
            <Btn variant="text" onClick={close}>
              Discard it
            </Btn>
          )}
          <Btn onClick={submit} disabled={!trackerUri || saving}>
            {editing ? 'Save the chart' : 'Add the chart'}
          </Btn>
        </>
      }
    >
      {/* The track leads: which marks are on offer follows its substrate, so
          the words below are right on the first render instead of quietly
          resetting later. */}
      <Section label="Track" note={selected ? undefined : 'pick one'}>
        {options.length === 0 ? (
          <p className="mt-copy mt-dim">
            Make a number, time, list or multi-field track first. Those are the ones that carry the datapoints a chart
            reads.
          </p>
        ) : (
          <Group>
            {options.map((t) => {
              const on = trackerUri === t.uri
              return (
                <Row
                  key={t.uri}
                  className="mt-chart-pick"
                  on={on}
                  aria-pressed={on}
                  onClick={() => setTrackerUri(t.uri)}
                >
                  <span className="mt-row-k">
                    <Sw label={t} />
                    <span className="mt-ellipsis"> {t.value?.name || 'Untitled'}</span>
                  </span>
                  <span className="mt-row-t">{on ? 'Chosen' : SUBSTRATE_META[substrateOf(t)]?.label}</span>
                </Row>
              )
            })}
          </Group>
        )}
      </Section>

      <Section label="What it draws">
        <Field k="Mark" as="div" top note={drawsLane ? 'A lane: the track’s own marks, across the window.' : undefined}>
          <Words value={type} onChange={setType} ariaLabel="What the chart draws" options={types} />
        </Field>

        {isDataset && type !== 'distribution' ? (
          <Field k="Reads" as="div" top note="Which column, rollup or the count of rows this chart plots.">
            <Words value={source} onChange={setSource} ariaLabel="What the chart reads" options={sources} />
          </Field>
        ) : null}

        {type !== 'stat' && type !== 'distribution' ? (
          <Field k="Range" as="div" top>
            <Words
              value={String(rangeDays)}
              onChange={(v) => setRangeDays(Number(v))}
              ariaLabel="Date range"
              options={RANGES}
            />
          </Field>
        ) : null}

        {type === 'bar' ? (
          <>
            <Field k="Bucket" as="div" top>
              <Words value={period} onChange={setPeriod} ariaLabel="Bucket" options={PERIODS} />
            </Field>
            <Field k="Reduced by" as="div" top>
              <Words value={aggregation} onChange={setAggregation} ariaLabel="How a bucket is reduced" options={AGGS} />
            </Field>
          </>
        ) : null}

        {type === 'stat' ? (
          <Field
            k="Figure"
            as="div"
            top
            note="Streak and success rate read a streak goal. Lists and multi-field tracks count items per day; time tracks sum tracked time per day."
          >
            <Words value={stat} onChange={setStat} ariaLabel="Which figure" options={STATS} />
          </Field>
        ) : null}

        {/* A LANE has no goal line — the timeline engine draws the track's own
            marks — so the row belongs to the bars. The stored `showGoal` is
            left untouched either way. */}
        {type === 'bar' || ((type === 'line' || type === 'area') && !drawsLane) ? (
          <Field
            k="Goal line"
            as="div"
            top
            note={
              goalToDraw
                ? "Draws the goal's target across the bars as a dashed ink line. It is the target itself, not a share of it."
                : 'This track carries no goal yet, so there is no line to draw. Set one in the track’s own settings.'
            }
          >
            <Words
              value={showGoal ? 'yes' : 'no'}
              onChange={(v) => setShowGoal(v === 'yes')}
              ariaLabel="Draw the goal line"
              options={YES_NO}
            />
          </Field>
        ) : null}

        {type === 'distribution' ? (
          <p className="mt-note">
            {substrate === 'time'
              ? 'Where the time went: total tracked time per category.'
              : 'Tallies each choice logged in this list.'}
          </p>
        ) : null}

        {/* Colour is not a setting here. */}
        <p className="mt-note">
          The series takes the track&rsquo;s tape label, so the chart and the lane read as the same track. Change it in the
          track&rsquo;s own settings.
        </p>
      </Section>

      <Field k="Title">
        <TextInput
          value={title}
          onChange={setTitle}
          placeholder="Defaults to the track's name"
          maxLength={200}
          label="Chart title"
        />
      </Field>

      {preview ? (
        <Section label="Preview">
          <DashboardWidget widget={preview} />
        </Section>
      ) : null}
    </PageFrame>
  )
}
