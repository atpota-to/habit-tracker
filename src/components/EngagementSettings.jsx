import { Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import { Field } from './mt/Field.jsx'
import { useTrackers, setTrackerEngagement, getDefaultEngagement } from '../state/trackerStore.js'
import { ENGAGEMENT_OPTIONS, engagementLabel } from '../utils/engagement.js'

/**
 * Who can like or reply to this track and its entries.
 *
 * An advisory flag, not encryption — everything logged is world-readable on
 * the network either way; this only gates responses on this app. "Account
 * default" clears the per-track field so it inherits
 * `preferences.defaultEngagement`.
 *
 * MULTITRACK: the enum is a row of WORDS with the consequence printed under
 * it (§C.5, §I), not a list of cards.
 */
export default function EngagementSettings({ tracker }) {
  const { trackers } = useTrackers()
  const cur = trackers.find((t) => t.uri === tracker.uri) || tracker
  const own = cur.value?.engagement || 'default'
  const def = getDefaultEngagement()
  const chosen = ENGAGEMENT_OPTIONS.find((o) => o.value === own)

  const options = [
    { id: 'default', label: 'Account default' },
    ...ENGAGEMENT_OPTIONS.map((o) => ({ id: o.value, label: o.label })),
  ]

  const note =
    own === 'default'
      ? `Follows your account-wide setting, which is ${engagementLabel(def).toLowerCase()} right now. Every record stays public on the network — this only decides who may respond here.`
      : `${chosen?.help || ''} Every record stays public on the network — this only decides who may respond here.`

  return (
    <Section label="Social" note="advisory, not privacy">
      <Field k="Who can reply" as="div" top note={note}>
        <Words
          ariaLabel="Who can reply"
          value={own}
          onChange={(v) => setTrackerEngagement(cur, v === 'default' ? '' : v)}
          options={options}
        />
      </Field>
    </Section>
  )
}
