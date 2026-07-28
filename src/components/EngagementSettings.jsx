import Section from './grain/Section.jsx'
import OptionList from './grain/OptionList.jsx'
import { useTrackers, setTrackerEngagement, getDefaultEngagement } from '../state/trackerStore.js'
import { ENGAGEMENT_OPTIONS, engagementLabel } from '../utils/engagement.js'

// Per-tracker engagement gate, shown in the tracker detail sheet's Settings. Sets
// who can like/comment on THIS tracker and its entries; "Account default" clears
// the per-tracker field so it inherits preferences.defaultEngagement.
//
// GRAIN: the options ARE the rows, each stating its consequence — no card, no
// select, nothing folded away.
export default function EngagementSettings({ tracker }) {
  const { trackers } = useTrackers()
  const cur = trackers.find((t) => t.uri === tracker.uri) || tracker
  const own = cur.value?.engagement || 'default'
  const def = getDefaultEngagement()

  const options = [
    { value: 'default', label: `Account default (${engagementLabel(def)})`, sub: 'Follow your account-wide setting.' },
    ...ENGAGEMENT_OPTIONS.map((o) => ({ value: o.value, label: o.label, sub: o.help })),
  ]
  const set = (v) => setTrackerEngagement(cur, v === 'default' ? '' : v)

  return (
    <Section label="Engagement">
      <div className="g-stack">
        <p className="g-lede">
          Who can like or comment on this tracker and its entries. Everything you log stays public on the network; this
          only controls responses on this app.
        </p>
        <OptionList ariaLabel="Who can engage" value={own} onChange={set} options={options} />
      </div>
    </Section>
  )
}
