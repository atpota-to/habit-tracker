// Support the app (D-43, D-47): why, what it costs and what it gives, or, once
// you are a supporter, where to change it. An app overlay
// (app/overlays.js#openSupport), since the Support card on You and Settings
// opens it, and so do the sidebar's link and every place a free limit is met.
//
// For someone who isn't a supporter it is a pitch, and every word and figure
// of it is utils/supportPitch.js's: the lede, your own trackers filling the
// free ones (screens/shared/TrackerSlots.jsx), what support gives with the
// badge beside your own name, each plan with its price as Stripe has it, and
// one button that says what pressing it costs. With no price known (an older
// backend, a read that failed) the plans read Monthly and Yearly and the note
// says that Checkout shows the price.
import { useRef, useState } from 'react'
import { Avatar, Button, ChoiceCard, ChoiceGroup, Icons, ResponsiveSheet } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import { supportSheetChoice } from '../../hooks/useSupportInfo.js'
import { useSupportPitch } from '../../hooks/useSupportPitch.js'
import { useOnline } from '../../state/syncStore.js'
import { useTrackers } from '../../state/trackerStore.js'
import { withoutSupportWords } from '../../utils/limits.js'
import { effectiveProfile } from '../../utils/profile.js'
import { SUPPORT_LEDE, checkoutNote, firstPlan, graceDay, planChoices, plansOffered, supportButtonWords, supportPoints, usageWords } from '../../utils/supportPitch.js'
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
function Pitch({ reading, usage, pending }) {
  const line = usageWords(usage, { pending })
  const points = supportPoints(reading?.limits)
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
  // A supporter by what this device kept is one here too until this launch's
  // read says (offline it never does): thanked, with nothing to press, rather
  // than offered checkout again.
  const support = { ...pitch.support, isSupporter: pitch.places.supporter }
  const online = useOnline()
  const first = useRef(null)
  const [picked, setPicked] = useState(null)
  // Patreon's own page, the Apple Account line, or Stripe's portal (a Stripe
  // plan that counts keeps Manage your support while Stripe is offered).
  const { manageOnPatreon, appStoreOnly, manageStripe, actions } = supportSheetChoice(support)
  const now = Date.now()
  // Support that ended lately: the limits aren't in force yet, and the sheet
  // says from when (utils/limits.js's sentence, the iOS app's too).
  const pending = !support.isSupporter && !!graceDay(reading, now)
  const offered = plansOffered(prices)
  const plan = offered.includes(picked) ? picked : firstPlan(prices)
  const stripe = !support.isSupporter && support.showStripe
  const patreon = !support.isSupporter && !!support.patreonUrl

  // One primary, and it says what pressing it costs. The sheet's × closes it.
  const footer = support.isSupporter ? (
    <Button variant="secondary" full onClick={onClose}>
      Done
    </Button>
  ) : stripe ? (
    <Button ref={first} full onClick={() => support.support(plan)} busy={support.starting} busyLabel="Opening checkout" disabled={!online}>
      {supportButtonWords(plan, prices)}
    </Button>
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
      description={support.isSupporter ? 'You’re a supporter. Thank you.' : SUPPORT_LEDE}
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
            <Pitch reading={reading} usage={usage} pending={pending} />
            {stripe && (
              <>
                <ChoiceGroup legend="Plan" hideLegend value={plan} onChange={setPicked}>
                  {planChoices(prices).map((choice) => (
                    <ChoiceCard key={choice.value} value={choice.value} title={choice.title} badge={choice.badge || undefined} align="center" disabled={support.starting} />
                  ))}
                </ChoiceGroup>
                <p className={s.note}>{checkoutNote(plan, prices)}</p>
              </>
            )}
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
