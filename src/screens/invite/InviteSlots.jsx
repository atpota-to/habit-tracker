// The places on the way to the next thing inviting earns (D-78), as a row of
// faces: a friend who counts is their face with a tick, one who has joined and
// doesn't count yet their face alone, a place still empty the outline of one
// (spec 2.3: still to come). In ink, since a status is never a colour.
//
//   <InviteSlots slots={inviteCard(invites).slots} />
//
// Decorative: the line beside it says how many.
import { Avatar, DashedOutline, Icons } from '../../ui'
import { useProfiles } from '../../hooks/useProfiles.js'
import s from './InviteSlots.module.css'

export default function InviteSlots({ slots = [], className }) {
  const people = useProfiles(slots.map((x) => x.did))
  if (!slots.length) return null
  const who = new Map(people.map((p) => [p.did, p]))
  return (
    <span
      className={[s.slots, className].filter(Boolean).join(' ')}
      aria-hidden="true"
      data-invite-slots={slots.length}
      // The columns are a count, not a look: the whole way on one row.
      style={{ gridTemplateColumns: `repeat(${slots.length}, minmax(0, 32px))` }}
    >
      {slots.map(({ state, did }, i) => {
        const p = who.get(did)
        return (
          <span key={i} className={s.slot} data-state={state}>
            {state === 'open' ? (
              <DashedOutline radius={16} />
            ) : p?.handle || p?.displayName ? (
              <Avatar name={p.displayName || p.handle} src={p.avatar || undefined} size={32} className={s.face} />
            ) : (
              <span className={s.nobody} />
            )}
            {state === 'counted' && (
              <span className={s.tick}>
                <Icons.check size={8} strokeWidth={4} />
              </span>
            )}
          </span>
        )
      })}
    </span>
  )
}
