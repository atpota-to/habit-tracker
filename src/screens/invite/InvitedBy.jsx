// Who invited you, for a visitor who opened an invite (D-72): a face and
// "Mira Okafor invited you to a challenge", beside the way in, on the landing,
// the sign-in pages and the public pages (app/PublicBar.jsx). It stays while
// the invite is unanswered, whatever page they go on to, and first run asks
// whether it is so. Nothing where no invite was opened.
//
// Its line is kept from the start and filled once the sender's profile has been
// asked for, so nothing under it moves. In the colour of what it sits on.
import { Avatar } from '../../ui'
import { useInviter } from '../../hooks/useInviter.js'
import { invitedWords } from '../../utils/inviteTargets.js'
import s from './InvitedBy.module.css'

export default function InvitedBy({ className }) {
  const inviter = useInviter()
  if (!inviter) return null
  const { name, avatar, to, ready } = inviter
  return (
    <p className={[s.invited, className].filter(Boolean).join(' ')} data-invited={to} data-ready={ready || undefined}>
      {ready && (
        <>
          {name && <Avatar name={name.replace(/^@/, '')} src={avatar || undefined} size={32} />}
          <span>{invitedWords(name, to)}</span>
        </>
      )}
    </p>
  )
}
