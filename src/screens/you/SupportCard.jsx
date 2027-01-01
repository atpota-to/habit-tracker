// The Support card (D-47): where supporting the app is offered, on You under
// the level and the badges and at the top of Settings. One button that opens
// the Support sheet (app/overlays.js#openSupport): the heart and "Support the
// app", what it costs, your trackers filling the free ones
// (screens/shared/TrackerSlots.jsx) and the line that counts them. Its words
// are utils/supportPitch.js#supportCard's.
//
// Drawn only for someone who isn't a supporter, where there is a way to be
// one (supportPitch.js#supportPlaces): a supporter keeps Settings' own row,
// which is where support is changed.
//
//   <SupportCard className={s.supportCard} />
import { Icons } from '../../ui'
import { openSupport } from '../../app/overlays.js'
import { useSupportPitch } from '../../hooks/useSupportPitch.js'
import TrackerSlots from '../shared/TrackerSlots.jsx'
import s from './SupportCard.module.css'

export default function SupportCard({ className }) {
  const { places, usage, card } = useSupportPitch()
  if (!places.card) return null
  return (
    <button type="button" className={[s.card, className].filter(Boolean).join(' ')} aria-haspopup="dialog" data-support-card="" onClick={() => openSupport()}>
      <span className={s.top}>
        <span className={s.heart} aria-hidden="true">
          <Icons.heart size={16} strokeWidth={2.4} />
        </span>
        {/* Real spaces between the parts (the flex box draws none), so the button's name reads apart. */}
        <span className={s.title}>Support the app</span>{' '}
        {card.price && <span className={s.price}>{card.price}</span>}{' '}
        <span className={s.chev} aria-hidden="true">
          <Icons.chevronRight size={16} strokeWidth={2.4} />
        </span>
      </span>
      {usage?.trackers && <TrackerSlots usage={usage.trackers} />}
      <span className={s.line}>{card.line}</span>
    </button>
  )
}
