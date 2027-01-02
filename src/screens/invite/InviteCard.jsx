// Invite friends, as a card (D-77): first in Friends' rail, under the filter
// on a phone, and over the tabs on You. One button that opens the Invite sheet
// (app/overlays.js#openInvite): what the next friend earns, the places on the
// way there and how many are taken. Its words are utils/invites.js's.
//
// Gone once everything there is has been earned: the Invite buttons stay.
//
//   <InviteCard />
//   <InviteCard note="Only you see this." />     on a page others see too
import { Icons } from '../../ui'
import { openInvite } from '../../app/overlays.js'
import { useInvites } from '../../hooks/useInvites.js'
import { inviteCard } from '../../utils/invites.js'
import InviteSlots from './InviteSlots.jsx'
import s from './InviteCard.module.css'

export default function InviteCard({ note = '', className }) {
  const { invites, kept } = useInvites()
  const card = inviteCard(invites, { kept })
  if (!card) return null
  return (
    <button type="button" className={[s.card, className].filter(Boolean).join(' ')} aria-haspopup="dialog" data-invite-card="" onClick={() => openInvite()}>
      <span className={s.top}>
        <span className={s.icon} aria-hidden="true">
          <Icons.invite size={16} strokeWidth={2.4} />
        </span>
        {/* Real spaces between the parts (the flex box draws none), so the button's name reads apart. */}
        <span className={s.title}>Invite friends</span>{' '}
        {card.count && <span className={s.count}>{card.count}</span>}{' '}
        <span className={s.chev} aria-hidden="true">
          <Icons.chevronRight size={16} strokeWidth={2.4} />
        </span>
      </span>
      {card.slots.length > 0 && <InviteSlots slots={card.slots} />}
      <span className={s.line}>
        {card.line}
        {note && ` ${note}`}
      </span>
    </button>
  )
}
