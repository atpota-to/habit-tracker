import Section from '../grain/Section.jsx'
import Row, { Group } from '../grain/Row.jsx'
import Btn from '../grain/Btn.jsx'
import Badge from '../grain/Badge.jsx'
import Glyph from '../grain/Glyph.jsx'
import Toggle from '../grain/Toggle.jsx'
import { SUBSTRATE_META } from '../../constants/kinds.js'

// The review step: recommended trackers grouped by the personas the user picked,
// already de-duplicated (each tracker shows once, under the first persona that
// suggested it). Fully controlled by Onboarding.
//
// Props:
//  - groups: [{ persona, presets: [presetObj, …] }]  (non-empty groups only)
//  - enabled: Set<string> of preset ids currently checked
//  - folders: Set<string> of persona ids to gather into a folder
//  - onTogglePreset(id) / onSetGroupAll(personaId, presetIds, enable) / onToggleFolder(personaId)
//
// Grain: one Section per persona — a caps head with the running count and a
// single Add all / Clear action, a hairline run of checkbox rows, then the
// folder switch as its own row. Substrate reads as a word in a bordered badge;
// there is no per-substrate colour.
export default function PersonaTrackerList({
  groups,
  enabled,
  folders,
  onTogglePreset,
  onSetGroupAll,
  onToggleFolder,
}) {
  return (
    <>
      {groups.map(({ persona, presets }) => {
        const ids = presets.map((p) => p.id)
        const onCount = ids.filter((id) => enabled.has(id)).length
        const allOn = onCount === ids.length
        const canFolder = presets.length >= 2
        return (
          <Section
            key={persona.id}
            label={`${persona.emoji} ${persona.label} · ${onCount}/${ids.length}`}
            action={
              <Btn size="sm" variant="quiet" onClick={() => onSetGroupAll(persona.id, ids, !allOn)}>
                {allOn ? 'Clear' : 'Add all'}
              </Btn>
            }
          >
            <Group>
              {presets.map((p) => {
                const on = enabled.has(p.id)
                return (
                  <Row
                    key={p.id}
                    units={2}
                    className="g-check"
                    role="checkbox"
                    aria-checked={on}
                    onPress={() => onTogglePreset(p.id)}
                  >
                    {p.icon ? <Glyph icon={p.icon} /> : null}
                    <span className="g-k g-k--stack g-grow g-trunc">
                      <b>{p.name}</b>
                      {p.blurb && <span className="g-sub">{p.blurb}</span>}
                    </span>
                    <Badge>{SUBSTRATE_META[p.substrate]?.label}</Badge>
                    <span className="g-toggle-mark" aria-hidden="true" />
                  </Row>
                )
              })}

              {canFolder && (
                <Toggle
                  label={`Group into a “${persona.label}” folder`}
                  sub={onCount < 2 ? 'Add at least two trackers to group them' : undefined}
                  checked={folders.has(persona.id) && onCount >= 2}
                  disabled={onCount < 2}
                  onChange={() => onToggleFolder(persona.id)}
                />
              )}
            </Group>
          </Section>
        )
      })}
    </>
  )
}
