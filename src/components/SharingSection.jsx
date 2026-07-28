import Section from './grain/Section.jsx'
import { Group } from './grain/Row.jsx'
import Toggle from './grain/Toggle.jsx'
import { useTrackers, setAutoShareEnabled } from '../state/trackerStore.js'

// The global switch for auto cross-posting logs to Bluesky. Each tracker opts in
// from its own Settings; this master switch pauses/resumes ALL of them at once.
// Default is on (a paused switch just stops the per-tracker automations firing).
export default function SharingSection() {
  const { preferences, trackers } = useTrackers()
  const enabled = preferences?.value?.autoShareEnabled !== false
  const activeCount = trackers.filter((t) => t.value?.share?.enabled && !t.value?.archivedAt).length

  return (
    <Section label="Share to Bluesky">
      <Group>
        <Toggle
          label="Auto-post my logs"
          sub={
            activeCount > 0
              ? `${activeCount} tracker${activeCount === 1 ? '' : 's'} set to auto-post`
              : 'No trackers are auto-posting yet'
          }
          checked={enabled}
          onChange={(v) => setAutoShareEnabled(v)}
          onLabel="Enabled"
          offLabel="Paused"
        />
      </Group>
      <p className="g-lede g-mt-3">
        A tracker can auto-post your progress to Bluesky — turn that on in the tracker’s own settings. This switch pauses
        or resumes every one of them. A tracker’s first post always shows a preview before it publishes.
      </p>
    </Section>
  )
}
