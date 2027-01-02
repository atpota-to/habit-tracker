// Invite friends (D-72): one sheet for every invite, wherever it is asked for
// (app/overlays.js#openInvite). You pick what it is to, the app itself, a
// challenge of yours or an Atmosphere Group of yours, and see the card its
// link shows, since each has one of its own (docs/OG.md, "Invites"). Then share
// the link, copy it, or post it on Bluesky.
//
// What can be invited to is hooks/useInviteTargets.js's: never anything in a
// space, whose link nobody outside it can open. What bringing friends earns is
// over it all, in utils/invites.js's words, and isn't mentioned where the
// server offers nothing.
//
// The picture is the real one, from the address a link reader would ask
// (/api/og?path=…). It needs a connection: without one, or while it can't be
// drawn, the same words stand in its place.
import { useEffect, useMemo, useState } from 'react'
import { BrandMark, Button, ChoiceCard, ChoiceGroup, Icons, ListRow, PrivacyNote, ResponsiveSheet, RowIcon, Skeleton } from '../../ui'
import { APP_NAME } from '../../constants/app.js'
import { openNewChallenge } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useInvites } from '../../hooks/useInvites.js'
import { useInviteTargets } from '../../hooks/useInviteTargets.js'
import { useTrackers } from '../../state/trackerStore.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { challengeColor } from '../../utils/groups.js'
import { inviteCard, laterWords, progressWords } from '../../utils/invites.js'
import { CLOSED_LINE, TARGETS_SHOWN, inviteWords, targetWords } from '../../utils/inviteTargets.js'
import { effectiveProfile } from '../../utils/profile.js'
import { challengeInvitePayload, groupInvitePayload, referralInvitePayload } from '../../utils/shareText.js'
import { youName } from '../../utils/youSettings.js'
import ChallengeIcon from '../groups/ChallengeIcon.jsx'
import { canShare, copyLink, shareLink } from '../friends/share.js'
import InviteSlots from './InviteSlots.jsx'
import s from './InviteSheet.module.css'

const APP = 'app'

/** The card the link shows, as the picture itself; its words while it can't be had. */
function CardPreview({ src, words }) {
  const [state, setState] = useState('loading')
  useEffect(() => setState('loading'), [src])
  return (
    <figure className={s.preview} data-state={state}>
      <div className={s.frame}>
        {state === 'failed' ? (
          <span className={s.standIn}>
            <BrandMark size={40} />
            <span>{words}</span>
          </span>
        ) : (
          <>
            {state === 'loading' && <Skeleton width="100%" height="100%" radius={0} className={s.loading} />}
            <img key={src} className={s.card} src={src} alt={words} width="1200" height="630" decoding="async" onLoad={() => setState('ready')} onError={() => setState('failed')} />
          </>
        )}
      </div>
      <figcaption className={s.caption}>The card your link shows</figcaption>
    </figure>
  )
}

export default function InviteSheet({ open, onClose, to = null }) {
  const online = useOnline()
  const { session } = useAuth()
  const { profile, trackers, participations } = useTrackers()
  const { invites, kept } = useInvites()
  const { targets, loading } = useInviteTargets(to)
  const [picked, setPicked] = useState(to?.id || APP)
  const [all, setAll] = useState(false)
  const target = targets.find((t) => t.id === picked) || null
  const earns = inviteCard(invites, { kept })

  const payload = useMemo(() => {
    if (target?.kind === 'challenge') return challengeInvitePayload({ challenge: target.record, session })
    if (target?.kind === 'group') return groupInvitePayload({ session, group: target })
    return referralInvitePayload({ session })
  }, [target, session])
  const me = youName(profile?.value, session).name || effectiveProfile(profile?.value, session).displayName || ''

  const post = () => {
    openBskyCompose(payload)
    onClose()
  }
  // The sheet stays: the same link can go to more than one person.
  const share = () => shareLink({ url: payload.link, title: inviteWords(target), text: inviteWords(target) }, 'Invite link')

  const shown = all ? targets : targets.slice(0, TARGETS_SHOWN)
  const trackerOf = (t) => {
    const uri = (participations || []).find((p) => p.value?.challenge === t.id)?.value?.tracker
    return (uri && (trackers || []).find((x) => x.uri === uri)) || null
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Invite friends"
      note={target?.kind === 'group' ? <PrivacyNote kind="public">A post on Bluesky says to anyone that you’re in this group.</PrivacyNote> : undefined}
      footer={
        <>
          {/* Offline it stays in reach and says why it can't (architecture rule 8). */}
          <Button variant="secondary" onClick={online ? post : () => pushToast('Posting on Bluesky needs a connection.', 'info')} aria-disabled={!online || undefined}>
            Post on Bluesky
          </Button>
          <Button full icon={canShare() ? <Icons.share size={18} /> : undefined} onClick={share}>
            {canShare() ? 'Share link' : 'Copy link'}
          </Button>
        </>
      }
    >
      <div className={s.body}>
        {invites && earns && (
          <div className={s.earns}>
            <InviteSlots slots={earns.slots} />
            <p className={s.earnsLine}>
              {[earns.line, laterWords(invites)].filter(Boolean).join(' ')}
              {progressWords(invites) && <span className="sr"> {progressWords(invites)}.</span>}
            </p>
          </div>
        )}
        {targets.length > 0 || loading ? (
          <ChoiceGroup legend="Invite them to" value={target ? picked : APP} onChange={setPicked}>
            <ChoiceCard value={APP} title={APP_NAME} description="The app itself" icon={<BrandMark size={22} />} />
            {shown.map((t) => {
              const tracker = t.kind === 'challenge' ? trackerOf(t) : null
              return (
                <ChoiceCard
                  key={t.id}
                  value={t.id}
                  title={t.name}
                  description={targetWords(t)}
                  icon={t.kind === 'challenge' ? <ChallengeIcon challenge={t.record} tracker={tracker} size={16} /> : <Icons.people size={16} />}
                  color={t.kind === 'challenge' ? challengeColor(t.record, tracker) : undefined}
                />
              )
            })}
          </ChoiceGroup>
        ) : (
          <ListRow
            as="div"
            variant="card"
            title="Start a challenge to invite them to"
            subtitle="Its link has a card of its own"
            leading={<RowIcon icon={<Icons.trophy size={20} />} />}
            onClick={() => {
              onClose()
              openNewChallenge()
            }}
          />
        )}
        {targets.length > shown.length && (
          <Button variant="text" size="sm" className={s.moreTargets} onClick={() => setAll(true)}>
            {`Show ${targets.length - shown.length} more`}
          </Button>
        )}
        {target?.record?.value.allowlist?.length > 0 && <p className={s.closed}>{CLOSED_LINE}</p>}
        <CardPreview src={payload.ogImageUrl} words={inviteWords(target, { name: me })} />
        {canShare() && (
          <Button variant="text" size="sm" className={s.copy} onClick={() => copyLink(payload.link, 'Invite link')}>
            Copy link
          </Button>
        )}
      </div>
    </ResponsiveSheet>
  )
}
