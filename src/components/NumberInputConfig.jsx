import Segmented from './Segmented.jsx'
import PresetEditor from './PresetEditor.jsx'
import RatingRangeEditor from './RatingRangeEditor.jsx'
import DurationConfig from './DurationConfig.jsx'

// Step-2 config fragment for a Number tracker, dispatched by input method. Writes
// into the draft `config` bag via `patch(partial)`. Toggle exposes polarity ONLY
// (no multi-per-day — R11 routes many-per-day habits to Counter + Streak cadence).
// `locked` freezes scale / rating range once entries exist (R16); reused by
// NumberConfigSettings post-create.
export default function NumberInputConfig({ inputMethod, config, patch, locked = false }) {
  const scale = Number.isFinite(config.scale) ? config.scale : 0
  const setScale = (v) => patch({ scale: Math.max(0, Math.min(6, Math.floor(Number(v) || 0))) })

  if (inputMethod === 'toggle') {
    return (
      <div className="field">
        <label>Type</label>
        <Segmented
          value={config.polarity || 'good'}
          onChange={(p) => patch({ polarity: p })}
          options={[
            { value: 'good', label: 'Build (do it)' },
            { value: 'bad', label: 'Break (avoid it)' },
          ]}
        />
        <p className="tiny muted" style={{ marginTop: 2 }}>
          A simple yes/no, one tap a day. “Build” suggests a streak goal; “Break” suggests a limit. To count something several
          times a day, use a Counter instead.
        </p>
      </div>
    )
  }

  if (inputMethod === 'counter') {
    return (
      <div className="stack" style={{ gap: 12 }}>
        <div className="row gap-16">
          <div className="field grow">
            <label>Step size</label>
            <input
              className="input tnum"
              type="number"
              min="1"
              step="1"
              value={config.step == null ? '1' : String(config.step)}
              onChange={(e) => patch({ step: Math.max(1, Math.floor(Number(e.target.value) || 1)) })}
              style={{ maxWidth: 120 }}
            />
          </div>
          <div className="field grow">
            <label>Unit (optional)</label>
            <input className="input" value={config.unit || ''} onChange={(e) => patch({ unit: e.target.value })} placeholder="cups, reps…" />
          </div>
        </div>
        <div className="field">
          <label>Quick-log presets</label>
          <PresetEditor presets={config.presets || []} onChange={(p) => patch({ presets: p })} unit={(config.unit || '').trim()} />
        </div>
      </div>
    )
  }

  if (inputMethod === 'value') {
    return (
      <div className="stack" style={{ gap: 12 }}>
        <div className="row gap-16">
          <div className="field grow">
            <label>Unit</label>
            <input className="input" value={config.unit || ''} onChange={(e) => patch({ unit: e.target.value })} placeholder="km, kg, $…" />
          </div>
          <div className="field grow">
            <label>Decimals</label>
            <input
              className="input tnum"
              type="number"
              min="0"
              max="6"
              value={String(scale)}
              disabled={locked}
              onChange={(e) => setScale(e.target.value)}
            />
          </div>
        </div>
        {locked && (
          <p className="tiny muted" style={{ margin: 0 }}>
            Decimals stay at {scale} — changing them would re-interpret every value you’ve logged.
          </p>
        )}
        <div className="field">
          <label>Quick-log presets</label>
          <PresetEditor presets={config.presets || []} onChange={(p) => patch({ presets: p })} unit={(config.unit || '').trim()} />
        </div>
      </div>
    )
  }

  if (inputMethod === 'rating') {
    return (
      <div className="field">
        <label>Rating scale</label>
        <RatingRangeEditor value={config.rating} onChange={(r) => patch({ rating: r })} locked={locked} />
      </div>
    )
  }

  if (inputMethod === 'timer') {
    return <DurationConfig config={config} patch={patch} />
  }

  return null
}
