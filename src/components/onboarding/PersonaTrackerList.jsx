import { Check, Plus, FolderPlus } from 'lucide-react'
import { SUBSTRATE_META, substrateStyle } from '../../constants/kinds.js'

// The review step: recommended trackers grouped by the personas the user picked,
// already de-duplicated (each tracker shows once, under the first persona that
// suggested it). Fully controlled by Onboarding.
//
// Props:
//  - groups: [{ persona, presets: [presetObj, …] }]  (non-empty groups only)
//  - enabled: Set<string> of preset ids currently checked
//  - folders: Set<string> of persona ids to gather into a folder
//  - onTogglePreset(id) / onSetGroupAll(personaId, presetIds, enable) / onToggleFolder(personaId)
export default function PersonaTrackerList({ groups, enabled, folders, onTogglePreset, onSetGroupAll, onToggleFolder }) {
  return (
    <div className="otr">
      {groups.map(({ persona, presets }) => {
        const ids = presets.map((p) => p.id)
        const onCount = ids.filter((id) => enabled.has(id)).length
        const allOn = onCount === ids.length
        const canFolder = presets.length >= 2
        return (
          <section key={persona.id} className="otr-group">
            <div className="otr-group-head">
              <span className="otr-group-title">
                <span className="otr-group-emoji" aria-hidden="true">{persona.emoji}</span>
                {persona.label}
                <span className="otr-group-count">{onCount}/{ids.length}</span>
              </span>
              <button
                type="button"
                className="otr-all"
                onClick={() => onSetGroupAll(persona.id, ids, !allOn)}
              >
                {allOn ? 'Clear' : 'Add all'}
              </button>
            </div>

            <ul className="otr-rows">
              {presets.map((p) => {
                const on = enabled.has(p.id)
                return (
                  <li key={p.id}>
                    <button
                      type="button"
                      className={`otr-row${on ? ' otr-on' : ''}`}
                      onClick={() => onTogglePreset(p.id)}
                      aria-pressed={on}
                    >
                      <span className="otr-glyph" aria-hidden="true">{p.icon}</span>
                      <span className="otr-body">
                        <span className="otr-name">
                          {p.name}
                          <span className="otr-kind" style={substrateStyle(p.substrate)}>{SUBSTRATE_META[p.substrate].label}</span>
                        </span>
                        {p.blurb && <span className="otr-blurb">{p.blurb}</span>}
                      </span>
                      <span className="otr-check" aria-hidden="true">
                        {on ? <Check size={16} strokeWidth={3} /> : <Plus size={16} />}
                      </span>
                    </button>
                  </li>
                )
              })}
            </ul>

            {canFolder && (
              <button
                type="button"
                className={`otr-folder${folders.has(persona.id) ? ' otr-folder-on' : ''}`}
                onClick={() => onToggleFolder(persona.id)}
                aria-pressed={folders.has(persona.id)}
                disabled={onCount < 2}
                title={onCount < 2 ? 'Add at least two trackers to group them' : undefined}
              >
                <FolderPlus size={15} />
                Group into a “{persona.label}” folder
                <span className="otr-folder-state">{folders.has(persona.id) && onCount >= 2 ? 'On' : 'Off'}</span>
              </button>
            )}
          </section>
        )
      })}
    </div>
  )
}
