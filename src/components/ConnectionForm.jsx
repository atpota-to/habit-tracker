import { useEffect, useState } from 'react'
import { Plus, X, Zap } from 'lucide-react'
import Segmented from './Segmented.jsx'
import { fetchRepoCollections, previewConnection } from '../state/trackerStore.js'
import { summarizeEntries } from '../utils/connection.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'

// A few collections most users will recognise, offered even before describeRepo
// resolves (and merged with whatever the repo actually contains).
const SUGGESTED = ['app.bsky.feed.post', 'app.bsky.feed.like', 'app.bsky.feed.repost', 'app.bsky.graph.follow']

const METRIC_HELP = {
  count: 'One point per record — e.g. posts per day. Pair with a Sum target for a running total.',
  distinct: 'Counts newly-seen values of the field below. With a Sum target this becomes a cumulative unique total (e.g. artists heard).',
  sum: 'Adds up the numeric field below per day (e.g. minutes listened).',
}

let _listSeq = 0

// Controlled editor for a tracker.connection object. `value` may be null.
export default function ConnectionForm({ value, onChange, scale = 0 }) {
  const conn = value || {}
  const [collections, setCollections] = useState([])
  const [preview, setPreview] = useState(null)
  const [previewing, setPreviewing] = useState(false)
  const [previewErr, setPreviewErr] = useState('')
  const [listId] = useState(() => `conn-cols-${(_listSeq += 1)}`)

  useEffect(() => {
    let alive = true
    fetchRepoCollections()
      .then((cols) => alive && setCollections(cols))
      .catch(() => {})
    return () => {
      alive = false
    }
  }, [])

  const patch = (p) => onChange({ ...conn, ...p })
  const needsField = conn.metric === 'distinct' || conn.metric === 'sum'
  const options = [...new Set([...SUGGESTED, ...collections])]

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

  const setFilter = (i, p) => {
    const filters = [...(conn.filters || [])]
    filters[i] = { ...filters[i], ...p }
    patch({ filters })
  }
  const addFilter = () => patch({ filters: [...(conn.filters || []), { path: '', equals: '' }] })
  const removeFilter = (i) => patch({ filters: (conn.filters || []).filter((_, j) => j !== i) })

  return (
    <div className="stack" style={{ gap: 12 }}>
      <div className="field">
        <label>Collection (lexicon)</label>
        <input
          className="input"
          list={listId}
          value={conn.collection || ''}
          onChange={(e) => patch({ collection: e.target.value.trim() })}
          placeholder="app.bsky.feed.post"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
        />
        <datalist id={listId}>
          {options.map((c) => (
            <option key={c} value={c} />
          ))}
        </datalist>
        <p className="tiny muted">The NSID of a record type in your repo. Records are read from your PDS and counted by day.</p>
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
            <div className="stack" style={{ gap: 6 }}>
              {(conn.filters || []).map((f, i) => (
                <div className="row" key={i} style={{ gap: 6 }}>
                  <input
                    className="input"
                    style={{ flex: 2 }}
                    value={f.path || ''}
                    onChange={(e) => setFilter(i, { path: e.target.value.trim() })}
                    placeholder="path"
                    autoCapitalize="none"
                    spellCheck={false}
                  />
                  <span className="muted">=</span>
                  <input
                    className="input"
                    style={{ flex: 2 }}
                    value={f.equals || ''}
                    onChange={(e) => setFilter(i, { equals: e.target.value })}
                    placeholder="value"
                  />
                  <button className="btn btn-icon btn-ghost" onClick={() => removeFilter(i)} aria-label="Remove filter">
                    <X size={15} />
                  </button>
                </div>
              ))}
              <button className="chip chip-ghost" onClick={addFilter} type="button">
                <Plus size={13} /> Add filter
              </button>
            </div>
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
