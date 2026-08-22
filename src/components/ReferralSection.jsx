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
// GRAIN: the link is a ROW, not the URL itself — printed raw it measured 1507px
// against a 307px slot, so 80% of it hid behind an ellipsis and the visible part
// was pure query-string boilerplate. The row names the link in a person's words;
// the full URL rides the clipboard and the title. The reward ladder is rows and
// progress toward the next reward is a Progress bar (a derived percentage — the
// one place the accent belongs).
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

  // ONE SPELLING. The app's own label is "Colour scheme", so the reward is named
  // in colour here and nowhere else re-worded — `nextReferralReward` (a service)
  // still returns its own string, and this list is what the UI prints.
  // The sub is ONE line: at 390px the value slot leaves it ~310px, so a 73-character
  // sentence ended "…free and wi…". Say the condition, not the whole story.
  const rewards = [
    {
      key: 'schemes',
      title: 'All premium colour schemes',
      desc: `Refer ${PREMIUM_SCHEMES_AT} people. No leveling needed.`,
      at: PREMIUM_SCHEMES_AT,
    },
    {
      key: 'supporter',
      title: 'Supporter perks, free',
      desc: `Refer ${SUPPORTER_AT} people. No payment needed.`,
      at: SUPPORTER_AT,
    },
  ]
  const nextTitle = rewards.find((r) => r.at === next?.at)?.title || next?.reward || ''
  const towards = nextTitle ? nextTitle.charAt(0).toLowerCase() + nextTitle.slice(1) : ''

  return (
    <Section label="Invite friends">
      {/* If this user themselves arrived via an invite and hasn't decided yet,
          let them accept/decline right here (also shown in onboarding). */}
      <ReferralInvitePrompt />

      <p className="g-lede g-mb-4">
        Anyone who joins through your link counts as a referral. Each earns {REFERRAL_XP} XP and moves you toward
        badges, a rank, and free premium features.
      </p>

      <Group>
        <Row units={2} rowClassName="g-row--pe" title={link}>
          <span className="g-k g-k--stack g-grow">
            <b>Your invite link</b>
            <span className="g-sub">{session?.handle ? `@${session.handle}` : 'Ready to share'}</span>
          </span>
          <Btn size="sm" onClick={copy} icon={copied ? <Check size={16} /> : <Copy size={16} />}>
            {copied ? 'Copied' : 'Copy'}
          </Btn>
        </Row>
      </Group>

      <div className="g-mt-4">
        {/* Bordered, not ink-filled: an ask never takes the page's loudest voice. */}
        <Btn block icon={<Share2 size={16} />} onClick={shareToBsky}>
          Share invite on Bluesky
        </Btn>
      </div>

      <Group className="g-mt-5">
        <Row
          label="Referrals"
          value={tier ? `${referrals} · ${tier}` : String(referrals)}
          tone={referrals > 0 ? 'accent' : 'quiet'}
        />
        {/* A THRESHOLD IS NOT A COUNT. Read down the value column these sat as
            "0", "3", "10" in identical type, so two targets looked like tallies.
            "at 3" says which is which without a legend. */}
        {rewards.map((r) => (
          <Row
            key={r.key}
            units={2}
            label={r.title}
            sub={r.desc}
            value={referrals >= r.at ? 'Unlocked' : `at ${r.at}`}
            tone={referrals >= r.at ? 'accent' : 'quiet'}
          />
        ))}
        {/* The progress row IS the "N more to go" sentence — it was printed both
            ways, in two spellings, 30px apart. The bar stays; the sentence went.
            No bar at zero: an accent 0% is a bright reading of nothing — the
            reward rows' "at 3" / "at 10" draw the ladder until there's a count. */}
        {next && referrals > 0 && (
          <Progress label={`Toward ${towards}`} value={Math.min(referrals, next.at)} max={next.at} />
        )}
      </Group>

      <p className="g-lede g-mt-3">
        {next
          ? 'Your link works now; referral counts appear once the firehose is indexed.'
          : 'You’ve unlocked every referral reward. Thanks for spreading the word.'}
      </p>
    </Section>
  )
}
