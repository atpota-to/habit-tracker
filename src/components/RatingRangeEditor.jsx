import { X } from 'lucide-react'
import Btn from './grain/Btn.jsx'
import Field, { TextField } from './grain/Field.jsx'
import { Group } from './grain/Row.jsx'

// Controlled editor for a #rating object: { min, max, labels? }. Rating values are
// plain integers between min and max; labels[] optionally names each step from
// min→max. `value` may be undefined. Reused by NumberInputConfig (rating input)
// and StructuredFieldBuilder (a rating-typed field). `locked` freezes the range
// once entries exist (R16) — changing min/max would re-read stored integers.
//
// GRAIN: the range is two bare fields; each step is a row whose number sits on
// the left and whose name is written straight into the row.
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
    <>
      <div className="g-cols">
        <TextField
          label="Lowest"
          type="number"
          inputMode="numeric"
          step="1"
          value={String(min)}
          disabled={locked}
          onChange={(v) => onChange({ ...rating, min: Math.floor(Number(v) || 0), max, labels })}
        />
        <TextField
          label="Highest"
          type="number"
          inputMode="numeric"
          step="1"
          value={String(max)}
          disabled={locked}
          onChange={(v) => onChange({ ...rating, max: Math.floor(Number(v) || 0), min, labels })}
        />
      </div>

      {steps > 0 && steps <= 16 && (
        <Field label="Step names" className="g-mt-4" hint="Optional — what each number means.">
          <Group>
            {Array.from({ length: steps }).map((_, i) => (
              <div className="g-u2" key={i}>
                <div className="g-row g-row--pe">
                  <span className="g-num" style={{ width: 'var(--sp-5)', textAlign: 'right' }}>
                    {min + i}
                  </span>
                  <input
                    className="g-input g-grow"
                    value={labels[i] || ''}
                    onChange={(e) => setLabel(i, e.target.value)}
                    placeholder={`Name for ${min + i}`}
                    maxLength={40}
                    aria-label={`Name for ${min + i}`}
                  />
                  {labels[i] ? (
                    <Btn iconOnly variant="quiet" icon={<X size={14} />} ariaLabel="Clear name" onClick={() => setLabel(i, '')} />
                  ) : null}
                </div>
              </div>
            ))}
          </Group>
        </Field>
      )}

      {locked && (
        <p className="g-field-hint">The range is locked because entries already use it — changing it would re-read data you’ve logged.</p>
      )}
    </>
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
