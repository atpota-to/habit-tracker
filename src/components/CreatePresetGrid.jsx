import SubstrateIcon from './SubstrateIcon.jsx'
import { PRESET_CATALOG, substrateStyle } from '../constants/kinds.js'

// Step 1 of the create flow: a grid of recognizable presets, each pre-filling a
// (substrate, inputMethod) and a `defaults` bag. Users never have to think in
// axes — they pick "Yes / No", "Counter", "Timer", etc. `onPick(preset)` advances
// to Step 2.
export default function CreatePresetGrid({ onPick }) {
  return (
    <div className="stack gap-16">
      <p className="muted" style={{ margin: 0 }}>
        What do you want to track?
      </p>
      <div className="kind-grid">
        {PRESET_CATALOG.map((p) => (
          <button key={p.id} type="button" className="kind-option" style={substrateStyle(p.substrate)} onClick={() => onPick(p)}>
            <span className="kind-option-icon">
              <SubstrateIcon substrate={p.substrate} inputMethod={p.inputMethod} size={18} />
            </span>
            <span className="kind-option-name">{p.label}</span>
            <span className="kind-option-desc">{p.blurb}</span>
          </button>
        ))}
      </div>
    </div>
  )
}
