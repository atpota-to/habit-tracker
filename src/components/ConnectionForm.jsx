import { useState } from 'react'
import { Zap } from 'lucide-react'
import Segmented from './Segmented.jsx'
import LexiconPicker from './LexiconPicker.jsx'
import ConnectionFilters from './ConnectionFilters.jsx'
import { previewConnection } from '../state/trackerStore.js'
import { summarizeEntries } from '../utils/connection.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'

const METRIC_HELP = {
  count: 'One point per record — e.g. posts per day. Pair with a Sum target for a running total.',
  distinct: 'Counts newly-seen values of the field below. With a Sum target this becomes a cumulative unique total (e.g. artists heard).',
  sum: 'Adds up the numeric field below per day (e.g. minutes listened).',
}

// Controlled editor for a tracker.connection object. `value` may be null.
// Connections are Number-only (R7): the CALLER gates rendering on
// `isConnectable(tracker)` — this form assumes it's only mounted for numbers.
export default function ConnectionForm({ value, onChange, scale = 0 }) {
  const conn = value || {}
  const [preview, setPreview] = useState(null)
  const [previewing, setPreviewing] = useState(false)
  const [previewErr, setPreviewErr] = useState('')

  const patch = (p) => onChange({ ...conn, ...p })
  const needsField = conn.metric === 'distinct' || conn.metric === 'sum'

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
    <div className="stack" style={{ gap: 12 }}>
      <div className="field">
        <label>Collection (lexicon)</label>
        <LexiconPicker value={conn.collection || ''} onChange={(c) => patch({ collection: c })} />
        <p className="tiny muted">Pick a record type from your repo. Its records are read from your PDS and counted by day.</p>
      </div>

      <div className="field">
        <label>Count as</label>
        <Segmented
          value={conn.metric || 'count'}
          onChange={(m) => patch({ metric: m })}
          options={[
            { value: 'count', label: 'Records' },
            { value: 'distinct', label: 'Unique' },
            { value: 'sum', label: 'Sum field' },
          ]}
        />
        <p className="tiny muted">{METRIC_HELP[conn.metric || 'count']}</p>
      </div>

      {needsField && (
        <div className="field">
          <label>{conn.metric === 'distinct' ? 'Unique field' : 'Number field'}</label>
          <input
            className="input"
            value={conn.field || ''}
            onChange={(e) => patch({ field: e.target.value.trim() })}
            placeholder={conn.metric === 'distinct' ? 'artistName' : 'durationMs'}
            autoCapitalize="none"
            autoCorrect="off"
            spellCheck={false}
          />
          <p className="tiny muted">Dot-path into each record (e.g. artistName, subject.uri).</p>
        </div>
      )}

      <details className="conn-adv">
        <summary className="small muted">Advanced</summary>
        <div className="stack" style={{ gap: 12, marginTop: 10 }}>
          <div className="field">
            <label>Date field</label>
            <input
              className="input"
              value={conn.dateField || ''}
              onChange={(e) => patch({ dateField: e.target.value.trim() })}
              placeholder="createdAt"
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
            />
            <p className="tiny muted">Which timestamp buckets records into days (default createdAt).</p>
          </div>
          <div className="field">
            <label>Only count records where…</label>
            <ConnectionFilters collection={conn.collection} filters={conn.filters || []} onChange={(filters) => patch({ filters })} />
            <p className="tiny muted">Every condition must pass for a record to count (e.g. embed.$type <em>is</em> app.bsky.embed.external, or artistName <em>is not</em> …).</p>
          </div>
        </div>
      </details>

      <div className="row" style={{ gap: 8, alignItems: 'center' }}>
        <button className="btn" onClick={runPreview} disabled={!conn.collection || previewing} type="button">
          <Zap size={15} /> {previewing ? 'Reading…' : 'Preview'}
        </button>
        {preview && (
          <span className="small secondary">
            {formatNum(preview.records)} record{preview.records === 1 ? '' : 's'} · {preview.days} day{preview.days === 1 ? '' : 's'} · total{' '}
            {formatNum(Math.round(preview.total * 100) / 100)}
            {preview.capped ? ' (capped)' : ''}
          </span>
        )}
        {previewErr && <span className="small danger-text">{previewErr}</span>}
      </div>
    </div>
  )
}
