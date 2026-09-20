import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import { Field, NumberInput, TextInput } from './mt/Field.jsx'

/**
 * A `#rating` object: `{ min, max, labels? }`. A rating value is a plain
 * integer between min and max; `labels[]` optionally names each step from min
 * up to max. Reused by the number fragment and by a rating-typed dataset
 * column. `value` may be undefined.
 *
 * MULTITRACK: the range is two fields; each step is a row whose number is the
 * key and whose name is the row's input. The range LOCKS once entries exist
 * (R16) — changing it would re-read integers already written — so the row
 * prints LOCKED and the reason rather than going grey and silent (rule 5).
 */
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
    <div className="mt-ed">
      {locked ? (
        <Group>
          <Row
            k="Range"
            v={`${min} to ${max}`}
            lock
            note="Changing the range a rating is read in would re-read every figure already logged. Duplicate the track to start again on another range."
          />
        </Group>
      ) : (
        <div className="mt-ed-pair">
          <Field k="Lowest">
            <NumberInput
              value={String(min)}
              onChange={(v) => onChange({ ...rating, min: Math.floor(Number(v) || 0), max, labels })}
              label="Lowest"
            />
          </Field>
          <Field k="Highest">
            <NumberInput
              value={String(max)}
              onChange={(v) => onChange({ ...rating, max: Math.floor(Number(v) || 0), min, labels })}
              label="Highest"
            />
          </Field>
        </div>
      )}

      {steps > 0 && steps <= 16 ? (
        <>
          <div className="mt-caps--s mt-mt-2 mt-mb-1">Step names · optional</div>
          <div className="mt-group">
            {Array.from({ length: steps }).map((_, i) => (
              <div className="mt-ed-row mt-ed-row--step" key={i}>
                <span className="mt-num mt-dim mt-ed-step-n">{min + i}</span>
                <TextInput
                  value={labels[i] || ''}
                  onChange={(v) => setLabel(i, v)}
                  label={`Name for ${min + i}`}
                  placeholder={`Name for ${min + i}`}
                  maxLength={40}
                />
                <span className="mt-ed-acts">
                  {labels[i] ? (
                    <Btn variant="text" size="s" onClick={() => setLabel(i, '')} ariaLabel={`Clear the name for ${min + i}`}>
                      Clear
                    </Btn>
                  ) : null}
                </span>
              </div>
            ))}
          </div>
        </>
      ) : null}
    </div>
  )
}

/** Trim a rating object for persistence: an all-empty labels array goes. */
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
