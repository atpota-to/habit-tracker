import { Zap, X } from 'lucide-react'
import Segmented from './Segmented.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import ConnectionForm from './ConnectionForm.jsx'
import NumberInputConfig from './NumberInputConfig.jsx'
import TimeInputConfig from './TimeInputConfig.jsx'
import ListInputConfig from './ListInputConfig.jsx'
import StructuredFieldBuilder, { numericFieldKeys } from './StructuredFieldBuilder.jsx'
import RollupEditor from './RollupEditor.jsx'
import GameInputConfig from './GameInputConfig.jsx'
import ProjectMilestoneBuilder from './ProjectMilestoneBuilder.jsx'
import { useTrackers } from '../state/trackerStore.js'
import { isConnectable, SUBSTRATE_META } from '../constants/kinds.js'

// Step 2 of the create flow: the shared fields (name / description / icon / folder /
// visibility), the per-input config fragment, and — for a Number tracker — the
// optional auto-tracking connection. `draft` holds the whole create draft; `patch`
// merges top-level fields; `patchConfig` merges into the per-substrate config bag.
const NAME_PLACEHOLDER = {
  toggle: 'e.g. Floss',
  counter: 'e.g. Cups of coffee',
  value: 'e.g. Weight',
  rating: 'e.g. Mood',
  timer: 'e.g. Meditation',
  clock: 'e.g. Deep work',
  note: 'e.g. Ideas',
  composer: 'e.g. Garden log',
  choice: 'e.g. Workout type',
  form: 'e.g. Strength training',
  scorecard: 'e.g. Darts',
}

export default function CreateInputConfig({ draft, patch, patchConfig }) {
  const state = useTrackers()
  const { substrate, inputMethod, config } = draft
  const scale = Math.max(0, Math.min(6, Number(config.scale) || 0))
  const folders = state.folders || []
  const nameHint = NAME_PLACEHOLDER[inputMethod] || (substrate === 'project' ? 'e.g. Ship v1' : 'Name')

  return (
    <div className="stack gap-16">
      <div className="field">
        <label>Name</label>
        <input className="input" value={draft.name} onChange={(e) => patch({ name: e.target.value })} placeholder={nameHint} autoFocus />
      </div>

      <div className="field">
        <label>Description (optional)</label>
        <textarea
          className="textarea"
          rows={2}
          value={draft.description}
          onChange={(e) => patch({ description: e.target.value })}
          placeholder={substrate === 'list' ? 'What is this a log of?' : 'What are you tracking, and why?'}
          maxLength={1000}
        />
      </div>

      <div className="field">
        <label>Icon</label>
        <EmojiPicker value={draft.icon} onChange={(v) => patch({ icon: v })} kind={substrate} />
      </div>

      {/* per-input config fragment */}
      {substrate === 'number' && <NumberInputConfig inputMethod={inputMethod} config={config} patch={patchConfig} />}
      {substrate === 'time' && <TimeInputConfig config={config} patch={patchConfig} />}
      {substrate === 'list' && <ListInputConfig inputMethod={inputMethod} config={config} patch={patchConfig} />}
      {substrate === 'dataset' && (
        <>
          <div className="field">
            <label>Fields</label>
            <StructuredFieldBuilder fields={config.fields || []} onChange={(f) => patchConfig({ fields: f })} />
          </div>
          <div className="field">
            <label>Rollups (optional)</label>
            <RollupEditor rollups={config.rollups || []} fieldKeys={numericFieldKeys(config.fields || [])} onChange={(r) => patchConfig({ rollups: r })} />
          </div>
        </>
      )}
      {substrate === 'game' && <GameInputConfig config={config} patch={patchConfig} />}
      {substrate === 'project' && (
        <>
          <div className="field">
            <label>Milestones</label>
            <ProjectMilestoneBuilder milestones={config.milestones || []} onChange={(m) => patchConfig({ milestones: m })} />
          </div>
          <div className="field">
            <label>Target date (optional)</label>
            <input className="input" type="date" value={config.targetDate || ''} onChange={(e) => patchConfig({ targetDate: e.target.value })} style={{ maxWidth: 200 }} />
          </div>
        </>
      )}

      {/* auto-tracking — Number only */}
      {isConnectable(substrate) && (
        <div className="field">
          <label>Auto-track from a lexicon</label>
          {!draft.connection ? (
            <button className="chip chip-ghost" type="button" onClick={() => patch({ connection: { metric: 'count', dateField: 'createdAt' } })}>
              <Zap size={13} /> Connect a collection
            </button>
          ) : (
            <div className="stack" style={{ gap: 12 }}>
              <ConnectionForm value={draft.connection} onChange={(c) => patch({ connection: c })} scale={scale} />
              <button className="chip chip-ghost" type="button" onClick={() => patch({ connection: null })}>
                <X size={13} /> Remove connection (log manually)
              </button>
            </div>
          )}
          <p className="tiny muted" style={{ marginTop: 6 }}>
            Pull data automatically from another record type in your PDS instead of logging by hand.
          </p>
        </div>
      )}

      {folders.length > 0 && (
        <div className="field">
          <label>Folder (optional)</label>
          <select className="input log-select" value={draft.folderUri || ''} onChange={(e) => patch({ folderUri: e.target.value })}>
            <option value="">No folder</option>
            {folders.map((f) => (
              <option key={f.uri} value={f.uri}>
                {f.value?.name || 'Folder'}
              </option>
            ))}
          </select>
        </div>
      )}

      <div className="field">
        <label>Visibility</label>
        <Segmented
          value={draft.visibility}
          onChange={(v) => patch({ visibility: v })}
          options={[
            { value: 'unlisted', label: 'Unlisted' },
            { value: 'public', label: 'Public' },
          ]}
        />
        <p className="tiny muted" style={{ marginTop: 2 }}>
          Every AT Protocol record is public. “Unlisted” keeps this {SUBSTRATE_META[substrate]?.label.toLowerCase() || 'tracker'} out of the app’s social features; it doesn’t make it private.
        </p>
      </div>
    </div>
  )
}
