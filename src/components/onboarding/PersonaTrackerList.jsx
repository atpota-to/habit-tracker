import Section from '../grain/Section.jsx'
import Row, { Group } from '../grain/Row.jsx'
import Btn from '../grain/Btn.jsx'
import Glyph from '../grain/Glyph.jsx'
import Toggle from '../grain/Toggle.jsx'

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
// Grain: one Section per persona — a caps head (the persona name only: the
// emoji shrank illegibly at label size and every row below carries its own
// Glyph) with the running count as a `.g-count` in the right slot beside the
// single Add all / Clear action, a hairline run of checkbox rows, then the
// folder switch as its own row. There is deliberately NO substrate badge: it
// cost 44–99px of every row (the dataset one was 99px of a 358px row), hard-cut
// names like "Discover 100 new artists" down to "Discover 100 new", and named a
// system concept ("Multi-field") at a user who has never heard of a substrate.
// Grain already says substrates are told apart by name and shape.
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
            label={persona.label}
            action={
              <span style={{ display: 'flex', alignItems: 'center' }}>
                {/* .g-page-actions precedent: a g-count keeps --sp-3 of breath
                    before a text button. */}
                <span className="g-count" style={{ marginInlineEnd: 'var(--sp-3)' }}>
                  {onCount}/{ids.length}
                </span>
                <Btn size="sm" variant="quiet" onClick={() => onSetGroupAll(persona.id, ids, !allOn)}>
                  {allOn ? 'Clear' : 'Add all'}
                </Btn>
              </span>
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
                    <span className="g-toggle-mark" aria-hidden="true" />
                  </Row>
                )
              })}

              {canFolder && (
                <Toggle
                  // The folder name goes in the sub, not the label: inlined, a
                  // long persona ("Cook / homesteader") pushed the label past
                  // the row and it read "Group into a “Cook / homesteader” f…".
                  label="Group into a folder"
                  sub={onCount < 2 ? 'Add at least two trackers to group them' : `Named “${persona.label}”`}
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
