import { useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useLeveling } from '../hooks/useLeveling.js'
import { openBskyCompose } from '../state/uiStore.js'
import {
  PREMIUM_SCHEMES_AT,
  SUPPORTER_AT,
  REFERRAL_XP,
  referralTier,
  nextReferralReward,
} from '../services/referralService.js'
import { referralInviteText, inviteCardEmbed, APP_NAME } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { pushToast } from '../state/toastStore.js'
import ReferralInvitePrompt from './ReferralInvitePrompt.jsx'

// Invite friends. Sharing your personal link attributes anyone who signs up
// through it to you; the AppView counts those referrals and turns them into
// XP, badges, a rank and free premium unlocks.
//
// MULTITRACK: the link is a ROW, never the raw URL — printed out it is 1500px
// of query string. The row names it in a person's words and the full URL rides
// the clipboard. The ladder is rows: a threshold reads "at 3", a reached one
// reads "Unlocked". There is no progress bar and no accent; a count is a
// figure.
export default function ReferralSection() {
  const { session } = useAuth()
  const { referrals = 0 } = useLeveling()
  const [copied, setCopied] = useState(false)

  // An unfurling /s landing link (og card + redirect) that carries the ref code.
  const ogFields = {
    kind: 'referral',
    title: `Join ${session?.handle ? `@${session.handle}` : 'me'} on ${APP_NAME}`,
    subtitle: 'Track your habits & goals on the AT Protocol: your data, your account.',
    handle: session?.handle,
  }
  const link = shareUrl({ ...ogFields, ref: session?.handle || session?.did, to: '/' })
  const ogImage = ogImageUrl(ogFields)
  const tier = referralTier(referrals)
  const next = nextReferralReward(referrals)

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(link)
      setCopied(true)
      pushToast('Invite link copied', 'success', 2000)
      setTimeout(() => setCopied(false), 2000)
    } catch {
      pushToast('Couldn’t copy. Select the link to copy it manually', 'error')
    }
  }

  const shareToBsky = () => {
    openBskyCompose({
      kind: 'invite',
      message: referralInviteText(),
      embed: inviteCardEmbed({ link, handle: session?.handle }),
      link,
      ogImageUrl: ogImage,
    })
  }

  const rewards = [
    { key: 'schemes', title: 'Premium schemes', at: PREMIUM_SCHEMES_AT },
    { key: 'supporter', title: 'Supporter perks', at: SUPPORTER_AT },
  ]

  return (
    <Section label="Referrals" note={`${REFERRAL_XP} XP each`}>
      {/* If this user arrived through someone's invite and has not decided
          yet, they accept or decline right here (also shown in onboarding). */}
      <ReferralInvitePrompt />

      <Group>
        <Row
          k="Your link"
          v={session?.handle ? `@${session.handle}` : 'Ready to share'}
          title={link}
          t={
            <button type="button" className="mt-word" onClick={copy} aria-label="Copy your invite link">
              {copied ? 'Copied' : 'Copy link'}
            </button>
          }
        />
        <Row k="Bluesky" v="Post the invite to your feed" t="›" onClick={shareToBsky} />
      </Group>

      <Group>
        <Row k="Referrals" v={tier ? `${referrals} · ${tier}` : String(referrals)} />
        {rewards.map((r) => (
          <Row
            key={r.key}
            k={r.title}
            v={referrals >= r.at ? 'Unlocked' : `${Math.min(referrals, r.at)} of ${r.at} people`}
          />
        ))}
      </Group>

      <div className="mt-note">
        {next
          ? 'Anyone who joins through your link counts as a referral. The link works now; the counts arrive once the firehose is indexed.'
          : 'You have unlocked every referral reward. Thanks for spreading the word.'}
      </div>
    </Section>
  )
}
