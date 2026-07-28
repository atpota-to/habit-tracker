import { PERSONAS } from '../../constants/onboardingPresets.js'
import Row, { Group } from '../grain/Row.jsx'
import Glyph from '../grain/Glyph.jsx'

// Multi-select persona picker. Controlled: `selected` is an array of persona ids;
// `onToggle(id)` flips one. Pick as many as fit — recommendations merge and
// de-duplicate downstream.
//
// Grain: a single column of 2u rows in one hairline Group — the same
// checkbox-row grammar the review step uses. It was a two-column grid borrowing
// the colour-scheme picker's classes, which made every persona a four-sided
// bordered tile (a card, banned by rule 2) and left the blurb 117px wide at
// 390px: 7 of 15 blurbs ellipsised, and "Cook / homesteader" overran its cell.
// One column hands the name and blurb the row's whole ~300px.
export default function PersonaGrid({ selected, onToggle }) {
  return (
    <Group role="group" aria-label="Choose what you want to track">
      {PERSONAS.map((p) => {
        const on = selected.includes(p.id)
        return (
          <Row
            key={p.id}
            units={2}
            className="g-check"
            role="checkbox"
            aria-checked={on}
            onPress={() => onToggle(p.id)}
          >
            <Glyph icon={p.emoji} />
            <span className="g-k g-k--stack g-grow g-trunc">
              <b>{p.label}</b>
              <span className="g-sub">{p.blurb}</span>
            </span>
            <span className="g-toggle-mark" aria-hidden="true" />
          </Row>
        )
      })}
    </Group>
  )
}
