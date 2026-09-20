import Row, { Group } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import Swatches from './mt/Swatches.jsx'
import { Field, TextInput } from './mt/Field.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import NumberInputConfig from './NumberInputConfig.jsx'
import TimeInputConfig from './TimeInputConfig.jsx'
import ListInputConfig from './ListInputConfig.jsx'
import StructuredFieldBuilder, { numericFieldKeys } from './StructuredFieldBuilder.jsx'
import RollupEditor from './RollupEditor.jsx'
import GameInputConfig from './GameInputConfig.jsx'
import ProjectMilestoneBuilder from './ProjectMilestoneBuilder.jsx'
import SpaceDestination from './SpaceDestination.jsx'
import { sameRepo } from '../utils/spaceUri.js'
import { useTrackers } from '../state/trackerStore.js'
import { isConnectable, SUBSTRATE_META } from '../constants/kinds.js'
import { namePlaceholder } from '../utils/createView.js'

/**
 * STEP 2 — TUNE IT (New-2-Tune.dc.html).
 *
 * One run of rows under the preview lane: the name, the emoji, whatever the
 * substrate needs (unit, step and quick figures for a measure; categories for
 * a clock; columns and rollups for a dataset; steps for a project), the tape
 * label, the description, and who can see it. Nothing is nested, nothing is
 * behind an "Advanced" gate: density is a record, not a permission level
 * (rule 5). The goal is step 3, and it is optional.
 *
 * `draft` is the whole create draft; `patch` merges top-level fields and
 * `patchConfig` merges into the per-substrate config bag. `onConnect` opens
 * the collection screen (number tracks only).
 */
// The one place a description is spelled out is the artboard's measure track;
// every other shape says only that it is optional.
const DESCRIPTION_PLACEHOLDER = { value: 'Optional · road and trail' }

const VISIBILITY = [
  { id: 'public', label: 'Public' },
  { id: 'unlisted', label: 'Unlisted' },
]

const ENGAGEMENT = [
  { id: '', label: 'My default' },
  { id: 'everyone', label: 'Everyone' },
  { id: 'followers', label: 'Followers' },
  { id: 'following', label: 'People I follow' },
  { id: 'mutuals', label: 'Mutuals' },
  { id: 'nobody', label: 'No one' },
]

export default function CreateInputConfig({ draft, patch, patchConfig, onConnect }) {
  const state = useTrackers()
  const { substrate, inputMethod, config } = draft
  const folders = state.folders || []
  const placeholder = namePlaceholder(substrate, inputMethod)
  const substrateLabel = SUBSTRATE_META[substrate]?.label || 'Track'
  const conn = draft.connection
  // A folder stores its members' at:// URIs, so it can only hold tracks from
  // its own repo (utils/spaceUri.js#sameRepo). A PUBLIC folder naming a
  // permissioned track would publish the space and the record — the one thing
  // choosing a space was meant to avoid. The same gate runs again at create.
  const filableFolders = folders.filter((f) => sameRepo(f, { space: draft.space || null }))

  return (
    <div className="mt-new-form">
      <Field k="Name">
        <TextInput
          value={draft.name}
          onChange={(v) => patch({ name: v })}
          label="Name"
          placeholder={placeholder}
          maxLength={100}
          className="mt-new-name"
        />
      </Field>

      {substrate === 'number' ? (
        <NumberInputConfig inputMethod={inputMethod} config={config} patch={patchConfig} />
      ) : null}
      {substrate === 'time' ? <TimeInputConfig config={config} patch={patchConfig} color={draft.color} /> : null}
      {substrate === 'list' ? (
        <ListInputConfig
          inputMethod={inputMethod}
          config={config}
          patch={patchConfig}
          onInputMethod={(m) => patch({ inputMethod: m })}
        />
      ) : null}
      {substrate === 'dataset' ? (
        <>
          <div className="mt-ed-block">
            <div className="mt-caps--s mt-mb-1">Columns · in row order</div>
            <StructuredFieldBuilder fields={config.fields || []} onChange={(f) => patchConfig({ fields: f })} />
          </div>
          <div className="mt-ed-block">
            <div className="mt-caps--s mt-mb-1">Rollups · computed per row</div>
            <RollupEditor
              rollups={config.rollups || []}
              fieldKeys={numericFieldKeys(config.fields || [])}
              onChange={(r) => patchConfig({ rollups: r })}
            />
          </div>
        </>
      ) : null}
      {substrate === 'game' ? <GameInputConfig config={config} patch={patchConfig} /> : null}
      {substrate === 'project' ? (
        <>
          <div className="mt-ed-block">
            <div className="mt-caps--s mt-mb-1">Steps · in order</div>
            <ProjectMilestoneBuilder
              milestones={config.milestones || []}
              onChange={(m) => patchConfig({ milestones: m })}
              owner={{ space: draft.space || null }}
            />
          </div>
          <Field k="Due" k2="optional">
            <TextInput
              type="date"
              value={config.targetDate || ''}
              onChange={(v) => patchConfig({ targetDate: v })}
              label="Target date"
            />
          </Field>
        </>
      ) : null}

      <Field k="Tape label" as="div" note="Colour names the track, never how it is going.">
        <Swatches value={draft.color} onChange={(c) => patch({ color: c })} />
      </Field>

      <EmojiPicker
        value={draft.icon}
        onChange={(v) => patch({ icon: v })}
        substrate={substrate}
        variant="row"
        suggestFrom={`${draft.name || ''} ${draft.description || ''}`}
      />

      <Field k="Description">
        <TextInput
          value={draft.description}
          onChange={(v) => patch({ description: v })}
          label="Description"
          placeholder={DESCRIPTION_PLACEHOLDER[inputMethod] || 'Optional'}
          maxLength={1000}
        />
      </Field>

      {/* atproto Spaces: which repo this track is written to. Absent unless
          the account's PDS actually serves spaces, so the default flow is
          unchanged for everyone else. */}
      <SpaceDestination
        value={draft.space || null}
        onChange={(uri) =>
          // A folder chosen for the old destination can't hold the track in
          // the new one, so the pick clears it rather than leaving a choice
          // that would be silently dropped at create.
          patch({ space: uri, ...((uri || null) === (draft.space || null) ? {} : { folderUri: '' }) })
        }
      />

      {draft.space ? (
        // Visibility and the engagement gate both govern this app's broadcast
        // surfaces (the feed, public profiles, the AppView), and none of them
        // can reach a permissioned repo: the record never touches the
        // firehose, and a note written on it is saved into the same space.
        // Offering either control here would be offering a setting with
        // nothing to act on; one honest line replaces both.
        <div className="mt-note">
          Saved in a space, so the feed and public profiles can’t see it either way, and who may reply is settled by
          who is in the space.
        </div>
      ) : (
        <>
          <Field
            k="Visibility"
            as="div"
            top
            note="Every record is public on the network either way. Unlisted only keeps this track off the feed and your profile."
          >
            <Words ariaLabel="Visibility" value={draft.visibility} onChange={(v) => patch({ visibility: v })} options={VISIBILITY} />
          </Field>

          <Field
            k="Likes and notes"
            as="div"
            top
            note="Advisory, like visibility: it shapes this app's social surfaces, not the records themselves."
          >
            <Words
              ariaLabel="Who can like and comment"
              value={draft.engagement || ''}
              onChange={(v) => patch({ engagement: v })}
              options={ENGAGEMENT}
            />
          </Field>
        </>
      )}

      {filableFolders.length > 0 ? (
        <Field
          k="Folder"
          as="div"
          top
          note={
            draft.space
              ? 'Only folders saved in the same space are offered: a public folder listing this track would publish where it lives.'
              : undefined
          }
        >
          <Words
            ariaLabel="Folder"
            value={draft.folderUri || ''}
            onChange={(v) => patch({ folderUri: v })}
            options={[{ id: '', label: 'None' }, ...filableFolders.map((f) => ({ id: f.uri, label: f.value?.name || 'Folder' }))]}
          />
        </Field>
      ) : null}

      {isConnectable({ substrate }) && onConnect ? (
        <Group>
          <Row
            k="Auto-track"
            v={conn?.collection ? conn.collection : 'Logged by hand'}
            t={conn?.collection ? 'Edit' : 'Connect'}
            onClick={onConnect}
            note={
              conn?.collection
                ? `Counted from your own ${conn.collection} records. Manual logging is off while it is connected.`
                : `Read a ${substrateLabel.toLowerCase()} from another collection in your repository instead of logging it by hand.`
            }
          />
        </Group>
      ) : null}
    </div>
  )
}
