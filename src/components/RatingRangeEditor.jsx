import { X } from 'lucide-react'

// Controlled editor for a #rating object: { min, max, labels? }. Rating values are
// plain integers between min and max; labels[] optionally names each step from
// min→max. `value` may be undefined. Reused by NumberInputConfig (rating input)
// and StructuredFieldBuilder (a rating-typed field). `locked` freezes the range
// once entries exist (R16) — changing min/max would re-read stored integers.
export default function RatingRangeEditor({ value, onChange, locked = false }) {
  const rating = value || { min: 1, max: 5, labels: [] }
  const min = Number.isFinite(Number(rating.min)) ? Number(rating.min) : 1
  const max = Number.isFinite(Number(rating.max)) ? Number(rating.max) : 5
  const steps = max >= min ? Math.min(16, max - min + 1) : 0
  const labels = rating.labels || []

  const setLabel = (i, text) => {
    const next = []
    for (let k = 0; k < steps; k++) next[k] = labels[k] || ''
    next[i] = text
    onChange({ ...rating, min, max, labels: next })
  }

  return (
    <div className="stack" style={{ gap: 10 }}>
      <div className="row gap-16">
        <div className="field grow">
          <label>Lowest</label>
          <input
            className="input tnum"
            type="number"
            step="1"
            value={String(min)}
            disabled={locked}
            onChange={(e) => onChange({ ...rating, min: Math.floor(Number(e.target.value) || 0), max, labels })}
          />
        </div>
        <div className="field grow">
          <label>Highest</label>
          <input
            className="input tnum"
            type="number"
            step="1"
            value={String(max)}
            disabled={locked}
            onChange={(e) => onChange({ ...rating, max: Math.floor(Number(e.target.value) || 0), min, labels })}
          />
        </div>
      </div>
      {steps > 0 && steps <= 16 && (
        <div className="field">
          <label>Step labels (optional)</label>
          <div className="stack" style={{ gap: 6 }}>
            {Array.from({ length: steps }).map((_, i) => (
              <div className="row" key={i} style={{ gap: 8, alignItems: 'center' }}>
                <span className="tnum small muted" style={{ minWidth: 22, textAlign: 'right' }}>
                  {min + i}
                </span>
                <input
                  className="input grow"
                  value={labels[i] || ''}
                  onChange={(e) => setLabel(i, e.target.value)}
                  placeholder={`Label for ${min + i}`}
                  maxLength={40}
                />
                {labels[i] ? (
                  <button className="btn btn-icon btn-ghost" type="button" onClick={() => setLabel(i, '')} aria-label="Clear label">
                    <X size={14} />
                  </button>
                ) : null}
              </div>
            ))}
          </div>
        </div>
      )}
      {locked && (
        <p className="tiny muted" style={{ margin: 0 }}>
          The range is locked because entries already use it — changing it would re-read data you’ve logged.
        </p>
      )}
    </div>
  )
}

// Trim a rating object for persistence: drop empty labels arrays.
export function cleanRating(rating) {
  if (!rating) return undefined
  const min = Math.floor(Number(rating.min))
  const max = Math.floor(Number(rating.max))
  if (!Number.isFinite(min) || !Number.isFinite(max) || max < min) return undefined
  const labels = (rating.labels || []).map((l) => (l || '').trim())
  const out = { min, max }
  if (labels.some((l) => l)) out.labels = labels
  return out
}
