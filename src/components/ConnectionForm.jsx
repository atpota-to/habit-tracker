import { useState } from 'react'
import { Zap } from 'lucide-react'
import LexiconPicker from './LexiconPicker.jsx'
import ConnectionFilters from './ConnectionFilters.jsx'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import Field, { TextField } from './grain/Field.jsx'
import OptionList from './grain/OptionList.jsx'
import Label from './grain/Label.jsx'
import Banner from './grain/Banner.jsx'
import { previewConnection } from '../state/trackerStore.js'
import { summarizeEntries } from '../utils/connection.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'

// Each metric's consequence, in words — the sentence IS the option.
const METRICS = [
  { value: 'count', label: 'Records', sub: 'One point per record (e.g. posts per day). Pair with a Sum target for a running total.' },
  {
    value: 'distinct',
    label: 'Unique',
    sub: 'Counts newly-seen values of the field below. With a Sum target this becomes a cumulative unique total (e.g. artists heard).',
  },
  { value: 'sum', label: 'Sum field', sub: 'Adds up the numeric field below per day (e.g. minutes listened).' },
]
const METRIC_LABEL = Object.fromEntries(METRICS.map((m) => [m.value, m.label]))

// Controlled editor for a tracker.connection object. `value` may be null.
// Connections are Number-only (R7): the CALLER gates rendering on
// `isConnectable(tracker)` — this form assumes it's only mounted for numbers.
//
// GRAIN: nothing behind an "Advanced" fold. The date field and the conditions —
// the two things that used to be hidden — are rows like everything else.
export default function ConnectionForm({ value, onChange, scale = 0 }) {
  const conn = value || {}
  const [preview, setPreview] = useState(null)
  const [previewing, setPreviewing] = useState(false)
  const [previewErr, setPreviewErr] = useState('')
  const [pickMetric, setPickMetric] = useState(false)

  const patch = (p) => onChange({ ...conn, ...p })
  const metric = conn.metric || 'count'
  const needsField = metric === 'distinct' || metric === 'sum'

  const runPreview = async () => {
    if (!conn.collection) return
    setPreviewing(true)
    setPreviewErr('')
    setPreview(null)
    try {
      const res = await previewConnection(conn, scale)
      if (!res) {
        setPreviewErr('Sign in to preview.')
        return
      }
      const sum = summarizeEntries(res.entries, conn.metric || 'count')
      setPreview({ ...res, days: sum.days, total: fromStored(sum.total, scale) })
    } catch (e) {
      setPreviewErr('Could not read that collection.')
    } finally {
      setPreviewing(false)
    }
  }

  return (
    <div className="g-stack">
      <LexiconPicker value={conn.collection || ''} onChange={(c) => patch({ collection: c })} />
      <p className="g-lede">
        Pick a record type from your repo. Its records are read from your PDS and counted by day.
      </p>

      {/* Flush groups: the metric list expands directly under its row. */}
      <div>
        <Group>
          <Row
            units={2}
            label="Count as"
            sub={METRICS.find((m) => m.value === metric)?.sub}
            value={METRIC_LABEL[metric]}
            onPress={() => setPickMetric((o) => !o)}
            aria-expanded={pickMetric}
          />
        </Group>
        {pickMetric && (
          <OptionList
            ariaLabel="Count as"
            value={metric}
            onChange={(m) => {
              setPickMetric(false)
              patch({ metric: m })
            }}
            options={METRICS}
          />
        )}
      </div>

      {needsField && (
        <TextField
          label={metric === 'distinct' ? 'Unique field' : 'Number field'}
          value={conn.field || ''}
          onChange={(val) => patch({ field: val.trim() })}
          placeholder={metric === 'distinct' ? 'artistName' : 'durationMs'}
          hint="Dot-path into each record (e.g. artistName, subject.uri)."
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
        />
      )}

      <TextField
        label="Date field"
        value={conn.dateField || ''}
        onChange={(val) => patch({ dateField: val.trim() })}
        placeholder="createdAt"
        hint="Which timestamp buckets records into days (default createdAt)."
        autoCapitalize="none"
        autoCorrect="off"
        spellCheck={false}
      />

      <Field
        label="Only count records where…"
        hint="Every condition must pass for a record to count — e.g. embed.$type is app.bsky.embed.external."
      >
        <ConnectionFilters collection={conn.collection} filters={conn.filters || []} onChange={(filters) => patch({ filters })} />
      </Field>

      <div className="g-stack">
        <Btn icon={<Zap size={15} />} onClick={runPreview} disabled={!conn.collection || previewing}>
          {previewing ? 'Reading…' : 'Preview'}
        </Btn>
        {preview && (
          <>
            <Label>What we read</Label>
            <Group>
              <Row units={1} label="Records" value={formatNum(preview.records)} tone="accent" />
              <Row units={1} label="Days" value={formatNum(preview.days)} tone="accent" />
              <Row units={1} label="Total" value={formatNum(Math.round(preview.total * 100) / 100)} tone="accent" />
              {preview.capped && <Row units={1} label="Sample" value="Capped — older records not read" tone="quiet" />}
            </Group>
          </>
        )}
        {previewErr && <Banner tone="err">{previewErr}</Banner>}
      </div>
    </div>
  )
}
