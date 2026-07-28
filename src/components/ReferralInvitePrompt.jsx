import { useState, useEffect } from 'react'
import { Check, X } from 'lucide-react'
import Avatar from './grain/Avatar.jsx'
import Btn from './grain/Btn.jsx'
import Toggle from './grain/Toggle.jsx'
import { Group } from './grain/Row.jsx'
import { useTrackers, acceptReferral, declineReferral, followUser } from '../state/trackerStore.js'
import { getProfiles } from '../services/bskyService.js'

// "You were invited by @X" — an opt-in accept/decline. NOTHING is written until
// the user accepts: referral attribution is a choice, never automatic. Shown in
// onboarding (when a ?ref= invite is pending) and in the Settings referral
// section. Once accepted it collapses to a small confirmation. `onDone(outcome)`
// fires after the user chooses (so onboarding can advance).
//
// GRAIN: an identity line, one honest sentence, the "also follow" choice as a
// row that flips, and two bordered buttons. No card, no tinted gift icon.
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

  // Already accepted → a compact confirmation only.
  if (accepted) {
    return (
      <p className="g-lede">
        Invited by <b>{name}</b>.
      </p>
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
    <div className="g-stack" data-compact={compact ? 'true' : undefined}>
      <span className="g-ident">
        <Avatar src={profile?.avatar} name={name || handle} size={40} />
        {/* Column, not two inline spans: side by side they render as one
            run-on token ("dame.art@dame.art"). Same fix as ProfileFormFields. */}
        <span className="g-grow g-trunc" style={{ display: 'flex', flexDirection: 'column', minWidth: 0 }}>
          <span className="g-ident-name g-trunc">{name} invited you</span>
          {handle && <span className="g-handle g-trunc">@{handle}</span>}
        </span>
      </span>

      <p className="g-lede">
        Accepting credits {name} for bringing you here — that’s all it does. It’s entirely optional and you can decline.
      </p>

      <Group>
        <Toggle
          label={`Also follow ${name}`}
          checked={alsoFollow}
          onChange={setAlsoFollow}
          onLabel="Yes"
          offLabel="No"
        />
      </Group>

      <div className="g-inline">
        <Btn className="g-grow" variant="quiet" icon={<X size={16} />} onClick={decline} disabled={busy}>
          No thanks
        </Btn>
        <Btn className="g-grow" variant="primary" icon={<Check size={16} />} onClick={accept} disabled={busy} loading={busy}>
          {busy ? 'Saving…' : 'Accept'}
        </Btn>
      </div>
    </div>
  )
}
