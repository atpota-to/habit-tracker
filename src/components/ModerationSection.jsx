import { useState } from 'react'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import OptionList from './grain/OptionList.jsx'
import { useTrackers, setDefaultEngagement, applyEngagementToAll } from '../state/trackerStore.js'
import { openBlockedAccounts } from '../state/uiStore.js'
import { ENGAGEMENT_OPTIONS, engagementLabel } from '../utils/engagement.js'
import { pushToast } from '../state/toastStore.js'

const ENGAGEMENT_ROWS = ENGAGEMENT_OPTIONS.map((o) => ({ value: o.value, label: o.label, sub: o.help }))

// Safety & moderation: the account-wide default engagement gate (applied to new
// trackers and any tracker without its own setting), a one-tap "apply to every
// existing tracker", and the way in to the blocked-accounts manager.
export default function ModerationSection() {
  const { preferences, blocks, trackers } = useTrackers()
  const def = preferences?.value?.defaultEngagement || 'everyone'
  const [applying, setApplying] = useState(false)

  const applyAll = async () => {
    if (applying || !trackers.length) return
    setApplying(true)
    try {
      const n = await applyEngagementToAll(def)
      pushToast(`Applied to ${n} tracker${n === 1 ? '' : 's'}`, 'success')
    } finally {
      setApplying(false)
    }
  }

  return (
    <Section label="Safety & moderation">
      <p className="g-lede">
        Who can like or comment on your trackers. New trackers use this default; each one can override it in its own
        settings.
      </p>

      <div className="g-mt-3">
        <OptionList
          value={def}
          onChange={setDefaultEngagement}
          options={ENGAGEMENT_ROWS}
          ariaLabel="Default engagement"
        />
      </div>

      {/* Every control is a row (§F.4) — the quoted default lives in the sub,
          where long labels wrap instead of bursting a button. The blocked count
          stays silent at zero; the row is a link either way. */}
      <Group className="g-mt-4">
        <Row
          label="Apply to existing trackers"
          sub={
            applying
              ? 'Applying…'
              : `Sets all ${trackers.length} tracker${trackers.length === 1 ? '' : 's'} to “${engagementLabel(def)}”`
          }
          onPress={applyAll}
          disabled={applying || !trackers.length}
        />
        <Row
          label="Blocked accounts"
          value={blocks.length > 0 ? blocks.length : null}
          tone="quiet"
          chevron
          onPress={openBlockedAccounts}
        />
      </Group>
    </Section>
  )
}
