import { useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import { useTrackers, setDefaultEngagement, applyEngagementToAll } from '../state/trackerStore.js'
import { openBlockedAccounts } from '../state/uiStore.js'
import { ENGAGEMENT_OPTIONS, engagementLabel } from '../utils/engagement.js'
import { pushToast } from '../state/toastStore.js'

const ENGAGEMENT_WORDS = ENGAGEMENT_OPTIONS.map((o) => ({ id: o.value, label: o.label }))
const HELP = Object.fromEntries(ENGAGEMENT_OPTIONS.map((o) => [o.value, o.help]))

// Safety and moderation: the account-wide default engagement gate (used by new
// tracks and any track without its own setting), one word that applies it to
// every existing track, and the way in to the blocked-accounts manager.
//
// MULTITRACK: the five modes are a wrapping row of words (§C.5), and the
// honest note under them says the gate is advisory — every record stays public
// on the network either way.
export default function ModerationSection() {
  const { preferences, blocks, trackers } = useTrackers()
  const def = preferences?.value?.defaultEngagement || 'everyone'
  const [applying, setApplying] = useState(false)

  const applyAll = async () => {
    if (applying || !trackers.length) return
    setApplying(true)
    try {
      const n = await applyEngagementToAll(def)
      pushToast(`Applied to ${n} track${n === 1 ? '' : 's'}`, 'success')
    } finally {
      setApplying(false)
    }
  }

  return (
    <Section label="Moderation" note="a gate on this app’s surfaces, not encryption">
      <Group>
        <Row k="Who can reply" v={engagementLabel(def)} />
      </Group>
      {/* Five words do not fit a row's value column, so — exactly as the
          colour scheme below — the row STATES the choice and the words that
          change it take the full width under it (§C.5: they wrap, they never
          become a select). */}
      <div className="mt-mt-3">
        <Words
          value={def}
          onChange={setDefaultEngagement}
          options={ENGAGEMENT_WORDS}
          ariaLabel="Default engagement"
        />
      </div>
      <div className="mt-note">
        {HELP[def]} New tracks start here, and each one can say something else in its own settings. Every record
        is public on the network either way.
      </div>

      <Group>
        <Row
          k="Apply to all"
          v={applying ? 'Applying…' : `Set all ${trackers.length} to “${engagementLabel(def)}”`}
          t="›"
          onClick={applyAll}
          disabled={applying || !trackers.length}
          ariaLabel={`Apply ${engagementLabel(def)} to all ${trackers.length} tracks`}
        />
        <Row
          k="Blocked accounts"
          v={blocks.length > 0 ? `${blocks.length} blocked` : 'None'}
          t="›"
          onClick={openBlockedAccounts}
        />
      </Group>
    </Section>
  )
}
