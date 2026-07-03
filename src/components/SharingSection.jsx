import { Share2 } from 'lucide-react'
import Segmented from './Segmented.jsx'
import { useTrackers, setAutoShareEnabled } from '../state/trackerStore.js'

// Settings card: the global switch for auto cross-posting logs to Bluesky. Each
// tracker opts in from its own Settings; this master switch pauses/resumes ALL
// of them at once. Default is on (a paused switch just stops the per-tracker
// automations from firing).
export default function SharingSection() {
  const { preferences, trackers } = useTrackers()
  const enabled = preferences?.value?.autoShareEnabled !== false
  const activeCount = trackers.filter((t) => t.value?.share?.enabled && !t.value?.archivedAt).length

  return (
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Share2 size={16} className="muted" />
        <div className="small strong secondary">Share to Bluesky</div>
      </div>
      <p className="tiny muted" style={{ marginTop: -4 }}>
        Some trackers can auto-post your progress to your Bluesky account for public accountability (turn it on per
        tracker in that tracker’s Settings). This master switch pauses or resumes all of them.
      </p>
      <div className="field">
        <Segmented
          value={enabled ? 'on' : 'off'}
          onChange={(v) => setAutoShareEnabled(v === 'on')}
          options={[
            { value: 'on', label: 'Enabled' },
            { value: 'off', label: 'Paused' },
          ]}
        />
        <p className="tiny muted">
          {activeCount > 0
            ? `${activeCount} tracker${activeCount === 1 ? '' : 's'} set to auto-post.`
            : 'No trackers are auto-posting yet.'}{' '}
          The first post from any tracker always shows a preview before it’s published.
        </p>
      </div>
    </div>
  )
}
