import Row, { Group, Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import { useTrackers, setAutoShareEnabled } from '../state/trackerStore.js'

const ONOFF = [
  { id: 'on', label: 'On' },
  { id: 'off', label: 'Off' },
]

// The global switch for auto cross-posting logs to Bluesky. Each track opts in
// from its own settings; this master word pauses or resumes all of them at
// once. Default is on (off just stops the per-track automations firing).
//
// MULTITRACK: a switch is a pair of WORDS (§C.5, rule 4), and the count of
// tracks that would post rides the row's trailing slot.
export default function SharingSection() {
  const { preferences, trackers } = useTrackers()
  const enabled = preferences?.value?.autoShareEnabled !== false
  const active = trackers.filter((t) => t.value?.share?.enabled && !t.value?.archivedAt).length

  return (
    <Section label="Sharing">
      <Group>
        <Row>
          <span className="mt-row-k">Auto-post</span>
          <Words
            value={enabled ? 'on' : 'off'}
            onChange={(v) => setAutoShareEnabled(v === 'on')}
            options={ONOFF}
            ariaLabel="Auto-post my logs to Bluesky"
          />
          <span className="mt-row-t">{active === 1 ? '1 track' : `${active} tracks`}</span>
        </Row>
      </Group>
      <div className="mt-note">Each track opts in from its own settings; the first post shows a preview first.</div>
    </Section>
  )
}
