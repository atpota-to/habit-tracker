import { useState } from 'react'
import Row, { Group } from './mt/Row.jsx'
import Empty from './mt/Empty.jsx'
import { TextInput } from './mt/Field.jsx'
import { useTrackers } from '../state/trackerStore.js'
import { substrateOf, hasActiveGoal, SUBSTRATE_META } from '../constants/kinds.js'
import { sameRepo } from '../utils/spaceUri.js'

/**
 * Pick a track to stand in for a project step — MULTITRACK §G ("project").
 *
 * Only tracks that carry an ACTIVE GOAL are listed: that goal is the
 * completion signal for a linked step, so a goalless track cannot be one. The
 * list re-reads the live store every render, so a track that has since lost
 * its goal or been archived leaves the picker by itself.
 *
 * A search line and a run of rows — no chips, no icons: a substrate is told
 * apart by its NAME (§J bans per-substrate colour and icons doing a word's
 * job).
 *
 * `onPick(tracker)` receives the chosen track; `excludeUris` hides the ones
 * already linked (and the project itself).
 *
 * `owner` is the record that will STORE the chosen URI (the project). Only
 * tracks in the same repo are offered: a step in a public project can't link
 * a track in a private space without publishing that space's URI
 * (utils/spaceUri.js#sameRepo, docs/SPACES.md's leak rule).
 */
export default function LinkedTrackerPicker({ onPick, excludeUris = [], owner = null }) {
  const state = useTrackers()
  const [q, setQ] = useState('')
  const query = q.trim().toLowerCase()

  const options = (state.trackers || []).filter(
    (t) =>
      hasActiveGoal(t) &&
      !t.value?.archivedAt &&
      !excludeUris.includes(t.uri) &&
      sameRepo(t, owner) &&
      (!query || (t.value?.name || '').toLowerCase().includes(query)),
  )

  return (
    <div className="mt-sb-picker">
      <TextInput
        type="search"
        value={q}
        onChange={setQ}
        placeholder="Search your tracks with a goal"
        label="Search your tracks with a goal"
      />
      {options.length === 0 ? (
        <Empty
          title="Nothing to link yet"
          copy="A step can stand on another track only when that track carries a goal — the goal is what completes the step. Give one a goal first."
        />
      ) : (
        <Group as="ul">
          {options.map((t) => (
            <li key={t.uri}>
              <Row
                k={SUBSTRATE_META[substrateOf(t)]?.label || 'Track'}
                v={t.value?.name || 'Untitled'}
                t="Link ›"
                swatch={t.value?.color || null}
                onClick={() => onPick(t)}
                ariaLabel={`Link ${t.value?.name || 'this track'} as a step`}
              />
            </li>
          ))}
        </Group>
      )}
    </div>
  )
}
