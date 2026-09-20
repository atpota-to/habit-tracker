import { PERSONAS } from '../../constants/onboardingPresets.js'
import MiniLane from './MiniLane.jsx'

// Multi-select persona picker. Controlled: `selected` is an array of persona
// ids; `onToggle(id)` flips one. Pick as many as fit — the recommendations
// merge and de-duplicate downstream.
//
// MULTITRACK: the wizard's option row (New-1-Kind.dc.html) — a 52px row with
// the name at 15px, the blurb under it in dim 12px, and a 96×32 mini lane at
// the right drawing a sample week in grey. The chosen rows carry a 2px ink
// outline; selection is never a colour.
export default function PersonaGrid({ selected, onToggle }) {
  return (
    <div role="group" aria-label="Choose what you want to track">
      {PERSONAS.map((p) => {
        const on = selected.includes(p.id)
        return (
          <button
            key={p.id}
            type="button"
            role="checkbox"
            aria-checked={on}
            className={`mt-opt${on ? ' mt-opt--on' : ''}`}
            onClick={() => onToggle(p.id)}
          >
            <span className="mt-col">
              <span className="mt-ob-opt-name">{p.label}</span>
              <span className="mt-meta mt-dim">{p.blurb}</span>
            </span>
            <MiniLane />
          </button>
        )
      })}
    </div>
  )
}
