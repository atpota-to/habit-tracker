import { PERSONAS } from '../../constants/onboardingPresets.js'

// Multi-select persona cells. Controlled: `selected` is an array of persona ids;
// `onToggle(id)` flips one. Pick as many as fit — recommendations merge and
// de-duplicate downstream.
//
// Grain: a flat bordered grid. Each cell is a 2u bordered rectangle carrying the
// persona's emoji, its name and blurb, and the 14px square mark that says it's
// chosen. No tiles, no shadow, no radius, no accent — selection is an ink border
// and a filled square.
export default function PersonaGrid({ selected, onToggle }) {
  return (
    <div className="g-scheme-grid" role="group" aria-label="Choose what you want to track">
      {PERSONAS.map((p) => {
        const on = selected.includes(p.id)
        return (
          <button
            key={p.id}
            type="button"
            className={`g-scheme-swatch g-check${on ? ' g-scheme-swatch--on' : ''}`}
            role="checkbox"
            aria-checked={on}
            onClick={() => onToggle(p.id)}
          >
            <span aria-hidden="true">{p.emoji}</span>
            <span className="g-k g-k--stack g-grow g-trunc">
              <b>{p.label}</b>
              <span className="g-sub">{p.blurb}</span>
            </span>
            <span className="g-toggle-mark" aria-hidden="true" />
          </button>
        )
      })}
    </div>
  )
}
