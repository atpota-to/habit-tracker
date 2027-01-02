// Support the app (D-43, D-47): why, what it costs and what it gives, or, once
// you are a supporter, where to change it. An app overlay
// (app/overlays.js#openSupport), since the Support card on You and Settings
// opens it, and so do the sidebar's link and every place a free limit is met.
//
// For someone who isn't a supporter it is a pitch, and every word and figure
// of it is utils/supportPitch.js's: the lede, your own trackers filling the
// free ones (screens/shared/TrackerSlots.jsx), what support gives with the
// badge beside your own name, and in the sheet's foot a button for each plan
// that says what pressing it costs as Stripe has it, the monthly one the
// primary. The plans are never a list to pick from in the sheet's body: on a
// phone the second one sat under the fold and wasn't seen (the owner,
// 2027-01-01), and the foot is always in view. With no price known (an older
// backend, a read that failed) the buttons read Support monthly and Support
// yearly and the line under them says that Checkout shows the price. Under
// that, the way that costs nothing: bringing friends (D-78).
import { useRef, useState } from 'react'
import { Avatar, Button, Icons, ResponsiveSheet } from '../../ui'
import { openInvite } from '../../app/overlays.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import { useInvites } from '../../hooks/useInvites.js'
import { supportSheetChoice } from '../../hooks/useSupportInfo.js'
import { useSupportPitch } from '../../hooks/useSupportPitch.js'
import { useGroupStore } from '../../state/groupStore.js'
import { useOnline } from '../../state/syncStore.js'
import { useTrackers } from '../../state/trackerStore.js'
import { supporterGroups } from '../../utils/groupRoom.js'
import { earnedWords, supportInviteWords } from '../../utils/invites.js'
import { withoutSupportWords } from '../../utils/limits.js'
import { effectiveProfile } from '../../utils/profile.js'
import { SUPPORT_LEDE, checkoutNote, graceDay, planButtons, supportPoints, thanksWords, usageWords } from '../../utils/supportPitch.js'
import { youName } from '../../utils/youSettings.js'
import TrackerSlots from '../shared/TrackerSlots.jsx'
import SupporterBadge from '../you/SupporterBadge.jsx'
import s from './SupportSheet.module.css'

/**
 * Your name as it would read with the badge: your face, your name with the
 * mark after it, your handle, as a feed card prints you. Decorative: the point
 * over it says so.
 */
function BadgePreview() {
  const { session } = useAuth()
  const { profile } = useTrackers()
  const p = effectiveProfile(profile?.value, session)
  const avatarUrl = useAvatarUrl(session?.did, p.avatarBlob, p.bskyAvatarUrl)
  const { name, showHandle } = youName(profile?.value, session)
  return (
    <div className={s.preview} aria-hidden="true">
      <Avatar name={name} src={avatarUrl || undefined} size={36} />
      <span className={s.previewWho}>
        <span className={s.previewName}>
          {name}
          <SupporterBadge size="xs" still />
        </span>
        {showHandle && <span className={s.previewHandle}>@{session.handle}</span>}
      </span>
    </div>
  )
}

/** The pitch: what is free and how much of it you use, then what support adds. */
function Pitch({ reading, usage, pending, groups }) {
  const line = usageWords(usage, { pending })
  const points = supportPoints(reading?.limits, groups)
  return (
    <div className={s.pitch}>
      {line && (
        <section className={s.part} aria-labelledby="support-free">
          <h3 id="support-free" className={s.partTitle}>
            Free
          </h3>
          <TrackerSlots usage={usage.trackers} />
          <p className={s.partLine}>{line}</p>
        </section>
      )}
      <section className={s.part} aria-labelledby="support-with">
        <h3 id="support-with" className={s.partTitle}>
          With support
        </h3>
        <ul className={s.points} role="list">
          {points.map((point) => (
            <li key={point.id} className={s.point}>
              <span className={s.tick} aria-hidden="true">
                <Icons.check size={12} strokeWidth={3.4} />
              </span>
              <span className={s.pointWords}>{point.words}</span>
            </li>
          ))}
        </ul>
        <BadgePreview />
      </section>
    </div>
  )
}

export default function SupportSheet({ open, onClose }) {
  const pitch = useSupportPitch()
  const { reading, usage, prices } = pitch
  const { invites } = useInvites()
  // A supporter by what this device kept is one here too until this launch's
  // read says (offline it never does): thanked, with nothing to press, rather
  // than offered checkout again.
  const support = { ...pitch.support, isSupporter: pitch.places.supporter }
  const online = useOnline()
  // Only where this account can have a group at all (its host keeps spaces).
  const { status: groupsHere } = useGroupStore()
  const groups = groupsHere === 'off' || groupsHere === 'idle' ? null : supporterGroups(support.groups)
  const first = useRef(null)
  // The plan whose button was pressed: it is the busy one, the other waits.
  const [going, setGoing] = useState(null)
  // Patreon's own page, the Apple Account line, or Stripe's portal (a Stripe
  // plan that counts keeps Manage your support while Stripe is offered).
  const { manageOnPatreon, appStoreOnly, manageStripe, actions } = supportSheetChoice(support)
  const now = Date.now()
  // Support that ended lately: the limits aren't in force yet, and the sheet
  // says from when (utils/limits.js's sentence, the iOS app's too).
  const pending = !support.isSupporter && !!graceDay(reading, now)
  const stripe = !support.isSupporter && support.showStripe
  const patreon = !support.isSupporter && !!support.patreonUrl
  // The other way to be one (D-78): bringing friends.
  const free = support.isSupporter ? '' : supportInviteWords(invites)
  const start = (plan) => {
    setGoing(plan)
    support.support(plan)
  }

  // A button for each plan, each saying what pressing it costs: one primary,
  // the monthly plan. The sheet's × closes it.
  const footer = support.isSupporter ? (
    <Button variant="secondary" full onClick={onClose}>
      Done
    </Button>
  ) : stripe ? (
    <div className={s.plans}>
      {planButtons(prices).map((b) => {
        const busy = support.starting && going === b.plan
        return (
          <Button
            key={b.plan}
            ref={b.primary ? first : undefined}
            variant={b.primary ? 'primary' : 'secondary'}
            full
            sub={b.sub || undefined}
            onClick={() => start(b.plan)}
            busy={busy}
            busyLabel="Opening checkout"
            disabled={!online || (support.starting && !busy)}
          >
            {b.words}
          </Button>
        )
      })}
      <p className={s.plansNote}>{checkoutNote(prices)}</p>
      {free && (
        <Button
          variant="text"
          size="sm"
          className={s.free}
          aria-haspopup="dialog"
          onClick={() => {
            onClose()
            openInvite()
          }}
        >
          {free}
        </Button>
      )}
    </div>
  ) : patreon ? (
    <Button ref={first} full href={support.patreonUrl} target="_blank" rel="noopener noreferrer">
      Support on Patreon
    </Button>
  ) : (
    // Not "Close" again: the sheet's × has that name.
    <Button variant="secondary" full onClick={onClose}>
      Not now
    </Button>
  )

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Support the app"
      description={support.isSupporter ? (pitch.via === 'invites' && earnedWords(invites)) || thanksWords(pitch.via) : SUPPORT_LEDE}
      // A disabled button can't take focus: offline, focus starts on the sheet itself.
      initialFocus={online && actions ? first : undefined}
      footer={footer}
    >
      <div className={s.body}>
        {support.isSupporter ? (
          manageOnPatreon ? (
            <div className={s.actions}>
              <Button ref={first} variant="secondary" size="sm" href={support.patreonUrl} target="_blank" rel="noopener noreferrer">
                Manage on Patreon
              </Button>
            </div>
          ) : appStoreOnly ? (
            <p className={s.note}>You support the app through the App Store. You can change it in your Apple Account settings.</p>
          ) : (
            manageStripe && (
              <div className={s.actions}>
                <Button ref={first} variant="secondary" size="sm" onClick={support.manage} disabled={!online}>
                  Manage your support
                </Button>
              </div>
            )
          )
        ) : (
          <>
            {pending && <p className={s.ended}>{withoutSupportWords(reading, now)}</p>}
            <Pitch reading={reading} usage={usage} pending={pending} groups={groups} />
            {stripe && patreon && (
              <div className={s.other}>
                <Button variant="text" size="sm" href={support.patreonUrl} target="_blank" rel="noopener noreferrer">
                  Or support on Patreon
                </Button>
              </div>
            )}
          </>
        )}
        {!online && actions && <p className={s.note}>You’re offline. Supporting needs a connection.</p>}
      </div>
    </ResponsiveSheet>
  )
}
