import { Zap, X } from 'lucide-react'
import Section from './grain/Section.jsx'
import Field, { TextField } from './grain/Field.jsx'
import Select from './grain/Select.jsx'
import OptionList from './grain/OptionList.jsx'
import Btn from './grain/Btn.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import ConnectionForm from './ConnectionForm.jsx'
import NumberInputConfig from './NumberInputConfig.jsx'
import TimeInputConfig from './TimeInputConfig.jsx'
import ListInputConfig from './ListInputConfig.jsx'
import StructuredFieldBuilder, { numericFieldKeys, serializeFields } from './StructuredFieldBuilder.jsx'
import RollupEditor, { serializeRollups } from './RollupEditor.jsx'
import GameInputConfig from './GameInputConfig.jsx'
import ProjectMilestoneBuilder from './ProjectMilestoneBuilder.jsx'
import GoalPicker from './GoalPicker.jsx'
import { useTrackers } from '../state/trackerStore.js'
import SpaceDestination from './SpaceDestination.jsx'
import { SPACE_COPY } from '../constants/spaces.js'
import { isConnectable, INPUT_METHOD_META, SUBSTRATE_META } from '../constants/kinds.js'

// STEP 3 — ANYTHING ELSE.
//
// Every remaining option, flat, on one screen: columns, rollups, goal, cadence,
// folder, icon, visibility, engagement, auto-tracking. All optional, all
// skippable, nothing nested and nothing behind an "Advanced" gate (grain rule 5
// — density is a record, not a permission level). `draft` holds the whole create
// draft; `patch` merges top-level fields; `patchConfig` merges into the
// per-substrate config bag.
const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']

const NAME_PLACEHOLDER = {
  toggle: 'e.g. Floss',
  counter: 'e.g. Cups of coffee',
  value: 'e.g. Weight',
  rating: 'e.g. Mood',
  clock: 'e.g. Deep work',
  note: 'e.g. Ideas',
  composer: 'e.g. Garden log',
  choice: 'e.g. Workout type',
  form: 'e.g. Strength training',
  scorecard: 'e.g. Darts',
}

const ENGAGEMENT_OPTIONS = [
  { value: '', label: 'Use my default' },
  { value: 'everyone', label: 'Everyone' },
  { value: 'followers', label: 'People who follow me' },
  { value: 'following', label: 'People I follow' },
  { value: 'mutuals', label: 'Mutuals only' },
  { value: 'nobody', label: 'Nobody' },
]

export default function CreateInputConfig({ draft, patch, patchConfig }) {
  const state = useTrackers()
  const { substrate, inputMethod, config } = draft
  const scale = Math.max(0, Math.min(6, Number(config.scale) || 0))
  const folders = state.folders || []
  const nameHint = NAME_PLACEHOLDER[inputMethod] || (substrate === 'project' ? 'e.g. Ship v1' : 'Name')
  const substrateLabel = SUBSTRATE_META[substrate]?.label || 'Tracker'
  const methodLabel = INPUT_METHOD_META[inputMethod]?.label

  // Goal binding candidates for a dataset (fields + computed rollups).
  const goalFields = serializeFields(config.fields || [])
  const goalRollups =
    serializeRollups(
      config.rollups || [],
      goalFields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key),
    ) || []

  return (
    <>
      <Section label="What it is">
        <TextField label="Name" value={draft.name} onChange={(v) => patch({ name: v })} placeholder={nameHint} maxLength={100} />
        <TextField
          label="Description"
          className="g-mt-4"
          multiline
          rows={2}
          value={draft.description}
          onChange={(v) => patch({ description: v })}
          placeholder={substrate === 'list' ? 'What is this a log of?' : 'Why you’re tracking it, or the rule you follow'}
          maxLength={1000}
          hint="Optional."
        />
        <Field label="Icon" className="g-mt-4">
          {/* the tracker's own words seed the Suggested row */}
          <EmojiPicker
            value={draft.icon}
            onChange={(v) => patch({ icon: v })}
            substrate={substrate}
            suggestFrom={`${draft.name || ''} ${draft.description || ''}`}
          />
        </Field>
      </Section>

      {/* dataset's only input method is 'form', whose label IS the substrate's,
          so the pair would read "Multi-field · Multi-field". */}
      <Section label={methodLabel && methodLabel !== substrateLabel ? `${substrateLabel} · ${methodLabel}` : substrateLabel}>
        {substrate === 'number' && <NumberInputConfig inputMethod={inputMethod} config={config} patch={patchConfig} />}
        {substrate === 'time' && <TimeInputConfig config={config} patch={patchConfig} />}
        {substrate === 'list' && <ListInputConfig inputMethod={inputMethod} config={config} patch={patchConfig} />}
        {substrate === 'dataset' && (
          <>
            <Field label="Columns" hint="What each row records.">
              <StructuredFieldBuilder fields={config.fields || []} onChange={(f) => patchConfig({ fields: f })} />
            </Field>
            <Field label="Computed rollup" className="g-mt-4" hint="Optional — a value worked out from the columns (e.g. reps × weight).">
              <RollupEditor
                rollups={config.rollups || []}
                fieldKeys={numericFieldKeys(config.fields || [])}
                onChange={(r) => patchConfig({ rollups: r })}
              />
            </Field>
          </>
        )}
        {substrate === 'game' && <GameInputConfig config={config} patch={patchConfig} />}
        {substrate === 'project' && (
          <>
            <Field label="Milestones">
              <ProjectMilestoneBuilder
                milestones={config.milestones || []}
                onChange={(m) => patchConfig({ milestones: m })}
                owner={{ space: draft.space || null }}
              />
            </Field>
            <TextField
              label="Target date"
              className="g-mt-4"
              type="date"
              value={config.targetDate || ''}
              onChange={(v) => patchConfig({ targetDate: v })}
              hint="Optional."
            />
          </>
        )}
      </Section>

      {substrate !== 'project' && (
        <Section label="Goal">
          <p className="g-lede g-mb-3">Optional. Leave it on None for an open tracker that just collects.</p>
          <GoalPicker
            substrate={substrate}
            inputMethod={inputMethod}
            scale={scale}
            unit={config.unit || ''}
            rating={config.rating || null}
            fields={goalFields}
            rollups={goalRollups}
            goal={draft.goal}
            onChange={(g) => patch({ goal: g })}
          />
        </Section>
      )}

      {/* the predicate reads a tracker-shaped object, not a bare string — passing
          the string silently returned false and hid Auto-track from create. */}
      {isConnectable({ substrate }) && (
        <Section label="Auto-track">
          <p className="g-lede g-mb-3">Pull data from another record type in your own PDS instead of logging by hand.</p>
          {!draft.connection ? (
            <Btn icon={<Zap size={14} />} onClick={() => patch({ connection: { metric: 'count', dateField: 'createdAt' } })}>
              Connect a collection
            </Btn>
          ) : (
            <>
              {/* The import is an INTENT here — the tracker doesn't exist yet,
                  so CreateTrackerSheet.submit runs it right after the record
                  lands (see connectionBackfill). */}
              <ConnectionForm
                value={draft.connection}
                onChange={(c) => patch({ connection: c })}
                scale={scale}
                backfill={!!draft.connectionBackfill}
                onBackfillChange={(b) => patch({ connectionBackfill: b })}
              />
              <div className="g-mt-3">
                <Btn
                  variant="quiet"
                  icon={<X size={14} />}
                  onClick={() => patch({ connection: null, connectionBackfill: false })}
                >
                  Remove connection (log manually)
                </Btn>
              </div>
            </>
          )}
        </Section>
      )}

      <Section label="Where it lives">
        {folders.length > 0 && (
          <Select
            label="Folder"
            value={draft.folderUri || ''}
            onChange={(v) => patch({ folderUri: v })}
            options={[{ value: '', label: 'No folder' }, ...folders.map((f) => ({ value: f.uri, label: f.value?.name || 'Folder' }))]}
            hint="Optional."
          />
        )}
        {/* atproto Spaces: which repo this tracker is written to. Absent unless
            the account's PDS actually serves spaces, so the default flow is
            unchanged for everyone else. */}
        <SpaceDestination value={draft.space || null} onChange={(uri) => patch({ space: uri })} />
        {draft.space ? (
          // Visibility governs the app's broadcast surfaces (feed, public
          // profiles, AppView), and none of them can reach a permissioned repo:
          // the record never touches the firehose. Offering the control here
          // would be offering a setting with nothing to act on.
          <p className="g-lede g-mt-4">
            Saved in a space, so the feed and public profiles can’t see it either way. {SPACE_COPY.notEncrypted}
          </p>
        ) : (
          <Field
            label="Visibility"
            className={folders.length > 0 ? 'g-mt-4' : undefined}
            hint={`Every AT Protocol record is world-readable. “Unlisted” keeps this ${substrateLabel.toLowerCase()} off the app’s social surfaces; it does not make it private.`}
          >
            <OptionList
              value={draft.visibility}
              onChange={(v) => patch({ visibility: v })}
              ariaLabel="Visibility"
              options={[
                { value: 'unlisted', label: 'Unlisted', sub: 'Off the feed and public profiles' },
                { value: 'public', label: 'Public', sub: 'Shows on the feed and your profile' },
              ]}
            />
          </Field>
        )}
        <Select
          label="Who can like & comment"
          className="g-mt-4"
          value={draft.engagement || ''}
          onChange={(v) => patch({ engagement: v })}
          options={ENGAGEMENT_OPTIONS}
          hint="Advisory, like visibility — it shapes the app’s social surfaces, not the records."
        />
      </Section>
    </>
  )
}
