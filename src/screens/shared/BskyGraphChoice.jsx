// The two switches that count your Bluesky follows and blocks here (D-35):
// first run's profile step and Settings' sheet draw the same pair, each with
// how many there are and how many of them use this app (utils/bskyGraph.js
// #graphChoices), and under them what a change does from then on. A list with
// nobody in it has no switch. `value` is { follows, blocks }.
import { Checkbox, CheckboxList } from '../../ui'
import { graphChoices, graphHint } from '../../utils/bskyGraph.js'

export default function BskyGraphChoice({ read, settings, value, onChange, legend, disabled = false }) {
  const choices = graphChoices(read, settings)
  if (!choices.length) return null
  return (
    <CheckboxList legend={legend} hideLegend hint={value.follows || value.blocks ? graphHint(value) : undefined}>
      {choices.map((c) => (
        <Checkbox
          key={c.kind}
          row
          label={c.label}
          description={c.note || undefined}
          checked={value[c.kind]}
          disabled={disabled}
          onChange={(e) => onChange({ ...value, [c.kind]: e.target.checked })}
        />
      ))}
    </CheckboxList>
  )
}
