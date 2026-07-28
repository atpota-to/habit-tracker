import Segmented from './Segmented.jsx'
import PresetEditor from './PresetEditor.jsx'
import RatingRangeEditor from './RatingRangeEditor.jsx'
import Field, { TextField } from './grain/Field.jsx'

// Config fragment for a Number tracker, dispatched by input method. Writes into
// the draft `config` bag via `patch(partial)`. Toggle exposes polarity ONLY (no
// multi-per-day — R11 routes many-per-day habits to Counter + Streak cadence).
// `locked` freezes scale / rating range once entries exist (R16); reused by
// NumberConfigSettings post-create.
export default function NumberInputConfig({ inputMethod, config, patch, locked = false }) {
  const scale = Number.isFinite(config.scale) ? config.scale : 0
  const setScale = (v) => patch({ scale: Math.max(0, Math.min(6, Math.floor(Number(v) || 0))) })

  if (inputMethod === 'toggle') {
    return (
      <Field
        label="Type"
        hint="A simple yes/no, one tap a day. “Build” suggests a streak goal; “Break” suggests a limit. To count something several times a day, use a Counter instead."
      >
        <Segmented
          value={config.polarity || 'good'}
          onChange={(p) => patch({ polarity: p })}
          options={[
            { value: 'good', label: 'Build (do it)', short: 'Build' },
            { value: 'bad', label: 'Break (avoid it)', short: 'Break' },
          ]}
        />
      </Field>
    )
  }

  if (inputMethod === 'counter') {
    return (
      <>
        <div className="g-cols">
          <TextField
            label="Step size"
            type="number"
            inputMode="numeric"
            min="1"
            step="1"
            value={config.step == null ? '1' : String(config.step)}
            onChange={(v) => patch({ step: Math.max(1, Math.floor(Number(v) || 1)) })}
          />
          <TextField label="Unit" value={config.unit || ''} onChange={(v) => patch({ unit: v })} placeholder="cups, reps…" />
        </div>
        <Field label="Quick-log presets" className="g-mt-4">
          <PresetEditor presets={config.presets || []} onChange={(p) => patch({ presets: p })} unit={(config.unit || '').trim()} />
        </Field>
      </>
    )
  }

  if (inputMethod === 'value') {
    return (
      <>
        <div className="g-cols">
          <TextField label="Unit" value={config.unit || ''} onChange={(v) => patch({ unit: v })} placeholder="km, kg, $…" />
          <TextField
            label="Decimals"
            type="number"
            inputMode="numeric"
            min="0"
            max="6"
            value={String(scale)}
            disabled={locked}
            onChange={setScale}
            hint={locked ? `Locked at ${scale} — changing it would re-interpret every value you’ve logged.` : undefined}
          />
        </div>
        <Field label="Quick-log presets" className="g-mt-4">
          <PresetEditor presets={config.presets || []} onChange={(p) => patch({ presets: p })} unit={(config.unit || '').trim()} />
        </Field>
      </>
    )
  }

  if (inputMethod === 'rating') {
    return (
      <Field label="Rating scale">
        <RatingRangeEditor value={config.rating} onChange={(r) => patch({ rating: r })} locked={locked} />
      </Field>
    )
  }

  return null
}
