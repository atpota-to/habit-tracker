import Row, { Group, Section } from '../mt/Row.jsx'
import Words from '../mt/Words.jsx'
import Btn from '../mt/Btn.jsx'
import MiniLane, { shapeOf } from './MiniLane.jsx'

const YESNO = [
  { id: 'yes', label: 'Yes' },
  { id: 'no', label: 'No' },
]

// The review step: recommended tracks grouped by the personas the user picked,
// already de-duplicated (each track shows once, under the first persona that
// suggested it). Fully controlled by Onboarding.
//
// Props:
//  - groups: [{ persona, presets: [presetObj, …] }]  (non-empty groups only)
//  - enabled: Set<string> of preset ids currently on
//  - folders: Set<string> of persona ids to gather into a folder
//  - onTogglePreset(id) / onSetGroupAll(personaId, presetIds, enable) / onToggleFolder(personaId)
//
// MULTITRACK §G: "Row lists (recommended tracks) with a mini lane per row".
// Each track is a row carrying the mark it would draw (in grey — the track
// does not exist yet) and a yes/no pair of words; there is no checkbox and no
// switch. Each group's head carries one word that takes the lot and files
// them in a folder. No substrate tag: a track is told apart by its name and
// its shape.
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
        const foldered = folders.has(persona.id) && onCount >= 2

        const addAllAsFolder = () => {
          onSetGroupAll(persona.id, ids, !allOn)
          if (!allOn && canFolder && !folders.has(persona.id)) onToggleFolder(persona.id)
        }

        return (
          <Section
            key={persona.id}
            label={persona.label}
            note={`${onCount} of ${ids.length}`}
            action={
              <Btn variant="text" onClick={addAllAsFolder}>
                {allOn ? 'Clear the group' : 'Add all as a folder'}
              </Btn>
            }
          >
            <Group>
              {presets.map((p) => {
                const on = enabled.has(p.id)
                return (
                  <Row
                    key={p.id}
                    // Geometry only: the name takes the row, the mark it would
                    // draw sits beside it, and the words end the row — because
                    // a track's name is not a key.
                    style={{ gridTemplateColumns: 'minmax(0, 1fr) 96px auto' }}
                  >
                    <span className="mt-col mt-grow">
                      <span className="mt-ellipsis">{p.name}</span>
                      {p.blurb ? <span className="mt-meta mt-dim mt-ellipsis">{p.blurb}</span> : null}
                    </span>
                    <MiniLane kind={shapeOf(p)} />
                    <Words
                      value={on ? 'yes' : 'no'}
                      onChange={() => onTogglePreset(p.id)}
                      options={YESNO}
                      ariaLabel={`Add ${p.name}`}
                    />
                  </Row>
                )
              })}

              {canFolder ? (
                <Row>
                  <span className="mt-row-k">Folder</span>
                  <Words
                    value={foldered ? 'yes' : 'no'}
                    onChange={() => onToggleFolder(persona.id)}
                    options={[
                      { id: 'yes', label: 'Yes', disabled: onCount < 2 },
                      { id: 'no', label: 'No', disabled: onCount < 2 },
                    ]}
                    ariaLabel={`Group these into a folder named ${persona.label}`}
                  />
                  <span className="mt-row-t mt-ellipsis">
                    {onCount < 2 ? 'two or more' : persona.label}
                  </span>
                </Row>
              ) : null}
            </Group>
          </Section>
        )
      })}
    </>
  )
}
