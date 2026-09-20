import { PERSONAS, getPreset } from '../../constants/onboardingPresets.js'
import { haptic } from '../../utils/haptics.js'
import { HAPTIC } from '../mt/constants.js'
import MiniLane, { shapeOf } from './MiniLane.jsx'

// A persona suggests several tracks, so its lane can only draw one of them.
// Nearly every persona opens with a yes/no habit, so drawing the FIRST one
// would print the same five squares fifteen times and say nothing. Draw
// instead the first suggestion that is something other than a plain habit —
// still a shape this persona really makes, and the one that tells it apart.
function personaShape(persona) {
  const shapes = (persona.presetIds || []).map((id) => shapeOf(getPreset(id)))
  return shapes.find((s) => s !== 'yesno') || shapes[0] || 'bars'
}

// Multi-select persona picker. Controlled: `selected` is an array of persona
// ids; `onToggle(id)` flips one. Pick as many as fit — the recommendations
// merge and de-duplicate downstream.
//
// MULTITRACK: the wizard's option row (New-1-Kind.dc.html) — a 52px row with
// the name at 15px, the blurb under it in dim 12px, and a 96×32 mini lane at
// the right drawing the MARK that persona's first track would make, in grey.
// The chosen rows carry a 2px ink outline; selection is never a colour.
export default function PersonaGrid({ selected, onToggle }) {
  return (
    <div role="group" aria-label="Choose what you want to track">
      {/* The artboard opens a run of options with a 1px ink line (its group
          heads carry one); there are no groups here, so the run takes it. */}
      <div className="mt-rule" aria-hidden="true" />
      {PERSONAS.map((p) => {
        const on = selected.includes(p.id)
        const shape = personaShape(p)
        return (
          <button
            key={p.id}
            type="button"
            role="checkbox"
            aria-checked={on}
            className={`mt-opt${on ? ' mt-opt--on' : ''}`}
            onClick={() => {
              haptic(HAPTIC.pick)
              onToggle(p.id)
            }}
          >
            <span className="mt-col">
              <span className="mt-ob-opt-name">{p.label}</span>
              <span className="mt-meta mt-dim">{p.blurb}</span>
            </span>
            <MiniLane kind={shape} />
          </button>
        )
      })}
    </div>
  )
}
