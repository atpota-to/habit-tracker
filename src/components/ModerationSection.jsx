import { useState } from 'react'
import { Shield, Ban } from 'lucide-react'
import { useTrackers, setDefaultEngagement, applyEngagementToAll } from '../state/trackerStore.js'
import { openBlockedAccounts } from '../state/uiStore.js'
import { ENGAGEMENT_OPTIONS, engagementLabel } from '../utils/engagement.js'
import { pushToast } from '../state/toastStore.js'

// The app-wide Safety & moderation card in Settings: the account-wide default
// engagement gate (applied to new trackers and any tracker without its own
// setting), a one-tap "apply to every existing tracker", and access to the
// blocked-accounts manager.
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
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Shield size={16} className="muted" />
        <div className="small strong secondary">Safety &amp; moderation</div>
      </div>

      <div className="field">
        <label>Default engagement for your trackers</label>
        <p className="tiny muted" style={{ marginTop: -2 }}>
          Who can like or comment on your trackers on this app’s social surfaces. New trackers use this; each tracker can
          still override it in its own settings.
        </p>
        <div className="stack" style={{ gap: 6 }} role="radiogroup" aria-label="Default engagement">
          {ENGAGEMENT_OPTIONS.map((o) => (
            <button
              key={o.value}
              type="button"
              role="radio"
              aria-checked={def === o.value}
              className={`opt-card${def === o.value ? ' selected' : ''}`}
              onClick={() => setDefaultEngagement(o.value)}
            >
              <span className="strong">{o.label}</span>
              <span className="tiny muted">{o.help}</span>
            </button>
          ))}
        </div>
        <button className="btn" style={{ marginTop: 8 }} onClick={applyAll} disabled={applying || !trackers.length}>
          {applying ? 'Applying…' : `Apply “${engagementLabel(def)}” to all my trackers`}
        </button>
      </div>

      <div className="field">
        <label>
          Blocked accounts <span className="muted tnum">{blocks.length}</span>
        </label>
        <button className="btn" onClick={openBlockedAccounts}>
          <Ban size={16} /> Manage blocked accounts
        </button>
      </div>
    </div>
  )
}
