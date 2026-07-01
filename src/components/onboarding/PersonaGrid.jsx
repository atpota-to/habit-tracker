import { Check } from 'lucide-react'
import { PERSONAS } from '../../constants/onboardingPresets.js'

// Multi-select persona tiles. Controlled: `selected` is an array of persona ids;
// `onToggle(id)` flips one. Pick as many as fit — recommendations merge and
// de-duplicate downstream.
export default function PersonaGrid({ selected, onToggle }) {
  return (
    <ul className="persona-grid" aria-label="Choose what you want to track">
      {PERSONAS.map((p) => {
        const on = selected.includes(p.id)
        return (
          <li key={p.id}>
            <button
              type="button"
              className={`persona${on ? ' persona-on' : ''}`}
              onClick={() => onToggle(p.id)}
              aria-pressed={on}
            >
              <span className="persona-emoji" aria-hidden="true">{p.emoji}</span>
              <span className="persona-text">
                <span className="persona-label">{p.label}</span>
                <span className="persona-blurb">{p.blurb}</span>
              </span>
              <span className="persona-check" aria-hidden="true">
                <Check size={14} strokeWidth={3} />
              </span>
            </button>
          </li>
        )
      })}
    </ul>
  )
}
