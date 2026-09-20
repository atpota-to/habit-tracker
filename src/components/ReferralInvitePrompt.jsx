import { useState, useEffect } from 'react'
import Row, { Group } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import Avatar from './mt/Avatar.jsx'
import { useTrackers, acceptReferral, declineReferral, followUser } from '../state/trackerStore.js'
import { getProfiles } from '../services/bskyService.js'

const YESNO = [
  { id: 'yes', label: 'Yes' },
  { id: 'no', label: 'No' },
]

// "You were invited by @X" — an opt-in accept or decline. NOTHING is written
// until the user accepts: referral attribution is a choice, never automatic.
// Shown in onboarding (when a ?ref= invite is pending) and in the Settings
// referral section. Once accepted it collapses to one quiet line.
// `onDone(outcome)` fires after the user chooses, so onboarding can advance.
//
// MULTITRACK: rows. The person is a row with a square avatar, "also follow" is
// a yes/no pair of words, and accept/decline are two words — no card, no gift
// icon, no filled confirm button.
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

  // Already accepted → one quiet line.
  if (accepted) {
    return <p className="mt-copy mt-dim mt-mb-3">Invited by {name}.</p>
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
    <div className="mt-mb-3" data-compact={compact ? 'true' : undefined}>
      <Group>
        <Row
          large
          // Geometry only: the key column becomes the avatar.
          style={{ gridTemplateColumns: '34px minmax(0, 1fr) auto' }}
        >
          <Avatar src={profile?.avatar} name={name || handle} size={26} />
          <span className="mt-ellipsis">{name} invited you</span>
          <span className="mt-row-t mt-ellipsis">{handle ? `@${handle}` : ''}</span>
        </Row>
        <Row>
          <span className="mt-row-k">Also follow</span>
          <Words
            value={alsoFollow ? 'yes' : 'no'}
            onChange={(v) => setAlsoFollow(v === 'yes')}
            options={YESNO}
            ariaLabel={`Also follow ${name}`}
          />
          <span className="mt-row-t" aria-hidden="true" />
        </Row>
        {/* Two reachable rows, not two words in one: accepting writes a
            record and declining discards the code — each is an action, and
            an action is a row (§C.4, rule 5). */}
        <Row
          k="Accept"
          v={busy ? 'Writing the record…' : `Credit ${name} for bringing you here`}
          t="›"
          onClick={accept}
          disabled={busy}
          ariaLabel={`Accept the invite from ${name}`}
        />
        <Row
          k="Decline"
          v="Keep the credit to yourself"
          t="›"
          onClick={decline}
          disabled={busy}
          ariaLabel="Decline the invite"
        />
      </Group>
      <div className="mt-note">
        Accepting credits {name} for bringing you here — that is all it does. It is entirely optional, and
        nothing is written until you accept.
      </div>
    </div>
  )
}
