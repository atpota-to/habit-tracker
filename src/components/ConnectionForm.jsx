import { useState } from 'react'
import LexiconPicker from './LexiconPicker.jsx'
import ConnectionFilters from './ConnectionFilters.jsx'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import { Field, TextInput } from './mt/Field.jsx'
import { previewConnection } from '../state/trackerStore.js'
import { summarizeEntries, localDateOf } from '../utils/connection.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'

/**
 * A number track's connection to another collection in the same repository.
 *
 * Connections are number-only (R7): the CALLER gates this on
 * `isConnectable(tracker)`. A connection only ever reads days from
 * `connectedAt` forward, so the two questions this form answers are "what will
 * this read?" (Preview) and "what about everything before now?" (the import
 * words). The caller runs the import, because at create time the track does
 * not exist yet.
 *
 * MULTITRACK: nothing behind a fold. The date field and the conditions — the
 * two things that used to hide — are rows like everything else (rule 5), and
 * every choice is a row of words.
 *
 * @param {object|null} value @param {Function} onChange
 * @param {number} [scale] @param {boolean} [backfill] @param {Function} [onBackfillChange]
 */
const METRICS = [
  { id: 'count', label: 'Records' },
  { id: 'distinct', label: 'Unique' },
  { id: 'sum', label: 'Sum a field' },
]
const METRIC_HELP = {
  count: 'One point per record — posts a day.',
  distinct: 'New values of the field below, counted once each.',
  sum: 'Adds up the number field below, per day.',
}

export default function ConnectionForm({ value, onChange, scale = 0, backfill = false, onBackfillChange }) {
  const conn = value || {}
  const [preview, setPreview] = useState(null)
  const [previewing, setPreviewing] = useState(false)
  const [previewErr, setPreviewErr] = useState('')

  // A preview describes the config that produced it — once anything above
  // changes its figures are a lie, so they go rather than go stale.
  const patch = (p) => {
    setPreview(null)
    onChange({ ...conn, ...p })
  }
  const metric = conn.metric || 'count'
  const needsField = metric === 'distinct' || metric === 'sum'
  // An already-connected track measures "past" from connectedAt; a new one
  // from today. That is the same boundary the sync tags `backfill: true` at.
  const connected = !!conn.connectedAt
  const windowStart = localDateOf(conn.connectedAt) || localDateOf(new Date().toISOString())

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
      // Preview reads the WHOLE collection, but only days from windowStart
      // forward land without an import — count the rest and say so.
      const past = res.entries.filter((e) => (e.value?.date || '') < windowStart).length
      setPreview({ ...res, days: sum.days, total: fromStored(sum.total, scale), past })
    } catch {
      setPreviewErr('Could not read that collection.')
    } finally {
      setPreviewing(false)
    }
  }

  const pastNote = !preview
    ? connected
      ? 'Imports records from before you connected. Imported days are flagged, so they stay out of the feed.'
      : 'Imports records from before today. Imported days are flagged, so they stay out of the feed.'
    : !preview.past
      ? 'Nothing older to import.'
      : backfill
        ? `${formatNum(preview.past)} older days come in, flagged so they stay out of the feed.`
        : `${formatNum(preview.past)} older days stay out.`

  return (
    <div className="mt-conn">
      <LexiconPicker value={conn.collection || ''} onChange={(c) => patch({ collection: c })} />
      <p className="mt-copy mt-dim mt-mt-2">
        Pick a record type from your repository. Its records are read from your PDS and counted by day.
      </p>

      <div className="mt-group mt-tset-group mt-mt-3">
        <Field
          k="Count as"
          as="div"
          top
          note={`${METRIC_HELP[metric]} Records or Unique paired with a Sum goal gives a running total.`}
        >
          <Words ariaLabel="Count as" value={metric} onChange={(m) => patch({ metric: m })} options={METRICS} />
        </Field>

        {needsField ? (
          <Field
            k={metric === 'distinct' ? 'Unique field' : 'Number field'}
            note="A dot-path into each record, such as artistName or subject.uri."
          >
            <TextInput
              value={conn.field || ''}
              onChange={(val) => patch({ field: val.trim() })}
              label={metric === 'distinct' ? 'Unique field' : 'Number field'}
              placeholder={metric === 'distinct' ? 'artistName' : 'durationMs'}
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
            />
          </Field>
        ) : null}

        <Field k="Date field" note="Which timestamp buckets records into days. createdAt when left empty.">
          <TextInput
            value={conn.dateField || ''}
            onChange={(val) => patch({ dateField: val.trim() })}
            label="Date field"
            placeholder="createdAt"
            autoCapitalize="none"
            autoCorrect="off"
            spellCheck={false}
          />
        </Field>

        {onBackfillChange ? (
          <Field k="Past history" as="div" top note={pastNote}>
            <Words
              ariaLabel="Import past history"
              value={backfill ? 'import' : 'skip'}
              onChange={(id) => onBackfillChange(id === 'import')}
              options={[
                { id: 'skip', label: connected ? 'From now' : 'From today' },
                { id: 'import', label: 'Import the past' },
              ]}
            />
          </Field>
        ) : null}
      </div>

      <div className="mt-caps--s mt-mt-3 mt-mb-1">Only count records where…</div>
      <ConnectionFilters
        collection={conn.collection}
        filters={conn.filters || []}
        onChange={(filters) => patch({ filters })}
      />
      <p className="mt-copy mt-dim mt-mt-2">
        Every condition must pass for a record to count — for example, embed.$type is app.bsky.embed.external.
      </p>

      <div className="mt-mt-3">
        <Btn variant="line" onClick={runPreview} disabled={!conn.collection || previewing}>
          {previewing ? 'Reading…' : 'Preview what it reads'}
        </Btn>
      </div>

      {preview ? (
        <>
          <div className="mt-caps--s mt-mt-3 mt-mb-1">What it reads</div>
          <Group>
            <Row k="Records" v={formatNum(preview.records)} />
            <Row k="Days" v={formatNum(preview.days)} />
            <Row k="Total" v={formatNum(Math.round(preview.total * 100) / 100)} />
            {preview.past > 0 ? (
              <Row
                k={connected ? 'Before you connected' : 'Before today'}
                v={`${formatNum(preview.past)} days${backfill ? '' : ' — not imported'}`}
              />
            ) : null}
            {preview.capped ? <Row k="Sample" v="Capped — older records were not read" /> : null}
          </Group>
        </>
      ) : null}
      {previewErr ? <p className="mt-copy mt-neg mt-mt-2">{previewErr}</p> : null}
    </div>
  )
}
