import { useState } from 'react'
import { Copy, Check, Share2 } from 'lucide-react'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Progress from './grain/Progress.jsx'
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

// Settings section: invite friends and earn rewards. Sharing your personal
// invite link attributes anyone who signs up through it to you; the AppView
// counts your referrals and turns them into XP, badges, a rank, and free
// premium unlocks.
//
// GRAIN: the link is a plain readable line with a copy button beside it, the
// reward ladder is rows, and progress toward the next reward is a Progress bar
// (a derived percentage — the one place the accent belongs).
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
    {
      key: 'schemes',
      title: 'All premium colour schemes',
      desc: `Refer ${PREMIUM_SCHEMES_AT} people to unlock every premium scheme, free and with no leveling.`,
      at: PREMIUM_SCHEMES_AT,
    },
    {
      key: 'supporter',
      title: 'Supporter perks, free',
      desc: `Refer ${SUPPORTER_AT} people to unlock supporter-tier perks without paying.`,
      at: SUPPORTER_AT,
    },
  ]

  return (
    <Section label="Invite friends">
      {/* If this user themselves arrived via an invite and hasn't decided yet,
          let them accept/decline right here (also shown in onboarding). */}
      <ReferralInvitePrompt />

      <p className="g-lede g-mb-4">
        Anyone who joins through your link counts as a referral. Each earns {REFERRAL_XP} XP and moves you toward
        badges, a rank, and free premium features.
      </p>

      <div className="g-spread">
        <span className="g-lede g-trunc g-grow" title={link}>
          {link}
        </span>
        <Btn
          iconOnly
          onClick={copy}
          ariaLabel="Copy invite link"
          icon={copied ? <Check size={16} /> : <Copy size={16} />}
        />
      </div>

      <div className="g-mt-4">
        <Btn variant="primary" block icon={<Share2 size={16} />} onClick={shareToBsky}>
          Share invite on Bluesky
        </Btn>
      </div>

      <Group className="g-mt-5">
        <Row
          label="Referrals"
          value={tier ? `${referrals} · ${tier}` : String(referrals)}
          tone={referrals > 0 ? 'accent' : 'quiet'}
        />
        {rewards.map((r) => (
          <Row
            key={r.key}
            units={2}
            label={r.title}
            sub={r.desc}
            value={referrals >= r.at ? 'Unlocked' : `${r.at}`}
            tone={referrals >= r.at ? 'accent' : 'quiet'}
          />
        ))}
        {next && <Progress label={`Toward ${next.reward}`} value={Math.min(referrals, next.at)} max={next.at} />}
      </Group>

      <p className="g-lede g-mt-3">
        {next
          ? `${next.at - referrals} more referral${next.at - referrals === 1 ? '' : 's'} to unlock ${next.reward}.`
          : 'You’ve unlocked every referral reward. Thanks for spreading the word.'}{' '}
        Your link works now; referral counts appear once the firehose is indexed.
      </p>
    </Section>
  )
}
