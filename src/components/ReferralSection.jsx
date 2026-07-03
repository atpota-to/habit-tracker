import { useState } from 'react'
import { Gift, Copy, Check, Share2, Palette, Heart, Sparkles, Users } from 'lucide-react'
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

// Settings card: invite friends and earn rewards. Sharing your personal invite
// link attributes anyone who signs up through it to you; the AppView counts your
// referrals and turns them into XP, badges, a rank, and free premium unlocks.
export default function ReferralSection() {
  const { session } = useAuth()
  const { referrals = 0 } = useLeveling()
  const [copied, setCopied] = useState(false)

  // An unfurling /s landing link (og card + redirect) that carries the ref code.
  const ogFields = {
    kind: 'referral',
    title: `Join ${session?.handle ? `@${session.handle}` : 'me'} on ${APP_NAME}`,
    subtitle: 'Track your habits & goals on the AT Protocol — your data, your account.',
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
      pushToast('Couldn’t copy — select the link to copy it manually')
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
      icon: <Palette size={16} />,
      title: 'All premium color schemes',
      desc: `Refer ${PREMIUM_SCHEMES_AT} people to unlock every premium scheme — free, no leveling required.`,
      at: PREMIUM_SCHEMES_AT,
    },
    {
      icon: <Heart size={16} />,
      title: 'Supporter perks, free',
      desc: `Refer ${SUPPORTER_AT} people to unlock supporter-tier perks without paying.`,
      at: SUPPORTER_AT,
    },
  ]

  return (
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Gift size={16} className="muted" />
        <div className="small strong secondary">Invite friends</div>
      </div>

      {/* If this user themselves arrived via an invite and hasn't decided yet,
          let them accept/decline right here (also shown in onboarding). */}
      <ReferralInvitePrompt />

      <p className="tiny muted" style={{ marginTop: -4 }}>
        Share your link. Anyone who joins through it counts as your referral — you earn {REFERRAL_XP} XP each, unlock
        badges and a rank, and can unlock premium features for free.
      </p>

      <div className="ref-link-row">
        <div className="ref-link" title={link}>{link}</div>
        <button className="btn btn-icon" onClick={copy} aria-label="Copy invite link">
          {copied ? <Check size={16} /> : <Copy size={16} />}
        </button>
      </div>

      <button className="btn btn-primary" onClick={shareToBsky}>
        <Share2 size={16} /> Share invite on Bluesky
      </button>

      <div className="ref-stat rule-top" style={{ paddingTop: 12 }}>
        <Users size={18} className="muted" />
        <span className="ref-count">{referrals}</span>
        <span className="small muted">referral{referrals === 1 ? '' : 's'}</span>
        {tier && <span className="chip chip-active" style={{ marginLeft: 'auto' }}><Sparkles size={12} /> {tier}</span>}
      </div>

      <div className="ref-ladder">
        {rewards.map((r) => {
          const unlocked = referrals >= r.at
          return (
            <div key={r.title} className={`ref-reward ${unlocked ? 'unlocked' : 'locked'}`}>
              <span className="ref-reward-icon">{r.icon}</span>
              <div className="ref-reward-body">
                <div className="small strong">{r.title}</div>
                <div className="tiny muted">{r.desc}</div>
              </div>
              <span className="chip">{unlocked ? 'Unlocked' : `${r.at}`}</span>
            </div>
          )
        })}
      </div>

      {next ? (
        <>
          <div className="ref-meter" aria-hidden="true">
            <span style={{ width: `${Math.min(100, Math.round((referrals / next.at) * 100))}%` }} />
          </div>
          <p className="tiny muted">
            {next.at - referrals} more referral{next.at - referrals === 1 ? '' : 's'} to unlock {next.reward}.
          </p>
        </>
      ) : (
        <p className="tiny muted">You’ve unlocked every referral reward — thank you for spreading the word! 🎉</p>
      )}

      <p className="tiny muted">
        Referral counts come online once the AppView consumer is deployed. Your link works now; credit appears when the
        firehose is indexed.
      </p>
    </div>
  )
}
