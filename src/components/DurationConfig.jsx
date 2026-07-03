import Segmented from './Segmented.jsx'
import PresetEditor from './PresetEditor.jsx'

// Config for the Timer input method (Number substrate). Picks the duration unit
// the day's value is recorded in and optional one-tap presets. `config` is the
// draft config bag; `patch(partial)` merges into it. Timer values are stored as a
// scaled integer count of the chosen unit (scale usually 0).
const UNIT_OPTS = [
  { value: 'sec', label: 'Seconds' },
  { value: 'min', label: 'Minutes' },
  { value: 'hr', label: 'Hours' },
]

export default function DurationConfig({ config, patch }) {
  const unit = config.unit || 'min'
  return (
    <div className="stack" style={{ gap: 12 }}>
      <div className="field">
        <label>Record time in</label>
        <Segmented value={unit} onChange={(u) => patch({ unit: u })} options={UNIT_OPTS} />
        <p className="tiny muted" style={{ marginTop: 2 }}>
          The timer and manual entry both capture a duration in this unit.
        </p>
      </div>
      <div className="field">
        <label>Quick-log presets</label>
        <PresetEditor presets={config.presets || []} onChange={(p) => patch({ presets: p })} unit={unit} />
      </div>
    </div>
  )
}
