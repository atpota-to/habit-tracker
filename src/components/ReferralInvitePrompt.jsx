import { useState, useEffect } from 'react'
import { Gift, Check, X, UserPlus } from 'lucide-react'
import { useTrackers, acceptReferral, declineReferral, followUser } from '../state/trackerStore.js'
import { getProfiles } from '../services/bskyService.js'

// "You were invited by @X" — an opt-in accept/decline. Nothing is written until
// the user accepts (referral attribution is a choice, not automatic). Shown in
// onboarding (when a ?ref= invite is pending) and in the Settings referral card.
// Once accepted, it collapses to a small confirmation. `onDone(outcome)` fires
// after the user chooses (so onboarding can advance).
export default function ReferralInvitePrompt({ onDone, compact }) {
  const { pendingReferrer, referral } = useTrackers()
  const referrerDid = pendingReferrer?.did || referral?.value?.referrer || null
  const accepted = !!referral?.value?.referrer
  const [profile, setProfile] = useState(null)
  const [alsoFollow, setAlsoFollow] = useState(true)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (!referrerDid) return
    let alive = true
    getProfiles([referrerDid]).then((m) => {
      if (alive) setProfile(m.get(referrerDid) || { did: referrerDid, handle: '' })
    })
    return () => {
      alive = false
    }
  }, [referrerDid])

  if (!referrerDid) return null
  const handle = profile?.handle || ''
  const name = profile?.displayName || (handle ? `@${handle}` : 'someone')

  const avatar = profile?.avatar ? (
    <img className="avatar" style={{ width: 40, height: 40 }} src={profile.avatar} alt="" />
  ) : (
    <div className="avatar center" style={{ width: 40, height: 40, display: 'flex', color: 'var(--color-text-secondary)', fontWeight: 700 }}>
      {(handle || '?')[0]?.toUpperCase()}
    </div>
  )

  // Already accepted → a compact confirmation only.
  if (accepted) {
    return (
      <div className="ref-invite">
        <Gift size={16} className="muted" />
        <span className="small">Invited by <strong>{name}</strong></span>
      </div>
    )
  }

  const accept = async () => {
    if (busy) return
    setBusy(true)
    await acceptReferral()
    if (alsoFollow && referrerDid) await followUser(referrerDid).catch(() => {})
    onDone?.('accepted')
  }
  const decline = () => {
    declineReferral()
    onDone?.('declined')
  }

  return (
    <div className={`card stack ref-invite-card${compact ? ' compact' : ''}`}>
      <div className="row" style={{ gap: 11 }}>
        {avatar}
        <div className="grow" style={{ minWidth: 0 }}>
          <div className="strong truncate">{name} invited you 🎉</div>
          {handle && <div className="small muted">@{handle}</div>}
        </div>
      </div>
      <p className="tiny muted" style={{ marginTop: -2 }}>
        Accepting credits {name} for bringing you here — that’s all it does. It’s entirely optional and you can decline.
      </p>
      <label className="row" style={{ gap: 8, cursor: 'pointer' }}>
        <input type="checkbox" checked={alsoFollow} onChange={(e) => setAlsoFollow(e.target.checked)} />
        <span className="small">Also follow {name}</span>
        <UserPlus size={14} className="muted" style={{ marginLeft: 'auto' }} />
      </label>
      <div className="row" style={{ gap: 8 }}>
        <button className="btn btn-ghost grow" onClick={decline} disabled={busy}>
          <X size={16} /> No thanks
        </button>
        <button className="btn btn-primary grow" onClick={accept} disabled={busy}>
          <Check size={16} /> {busy ? 'Saving…' : 'Accept'}
        </button>
      </div>
    </div>
  )
}
