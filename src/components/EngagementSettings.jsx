import { Shield } from 'lucide-react'
import { useTrackers, setTrackerEngagement, getDefaultEngagement } from '../state/trackerStore.js'
import { ENGAGEMENT_OPTIONS, engagementLabel } from '../utils/engagement.js'

// Per-tracker engagement gate, shown in the tracker detail sheet's Settings. Sets
// who can like/comment on THIS tracker and its entries; "Account default" clears
// the per-tracker field so it inherits preferences.defaultEngagement. A vertical
// option list (too many choices for a segmented row).
export default function EngagementSettings({ tracker }) {
  const { trackers } = useTrackers()
  const cur = trackers.find((t) => t.uri === tracker.uri) || tracker
  const own = cur.value?.engagement || 'default'
  const def = getDefaultEngagement()

  const options = [
    { value: 'default', label: `Account default (${engagementLabel(def)})`, help: 'Follow your account-wide setting.' },
    ...ENGAGEMENT_OPTIONS,
  ]
  const set = (v) => setTrackerEngagement(cur, v === 'default' ? '' : v)

  return (
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Shield size={16} className="muted" />
        <div className="small strong secondary">Engagement</div>
      </div>
      <p className="tiny muted" style={{ marginTop: -4 }}>
        Who can like or comment on this tracker and its entries. Everything you log is still public on the network — this
        controls responses on this app’s social surfaces.
      </p>
      <div className="stack" style={{ gap: 6 }} role="radiogroup" aria-label="Who can engage">
        {options.map((o) => (
          <button
            key={o.value}
            type="button"
            role="radio"
            aria-checked={own === o.value}
            className={`opt-card${own === o.value ? ' selected' : ''}`}
            onClick={() => set(o.value)}
          >
            <span className="strong">{o.label}</span>
            <span className="tiny muted">{o.help}</span>
          </button>
        ))}
      </div>
    </div>
  )
}
