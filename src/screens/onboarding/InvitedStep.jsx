// First run's first step for someone who came by an invite (D-73): "Did Mira
// Okafor invite you?", with their face and handle, Also follow them, and the
// one honest line. The foot answers it (FirstRun): Yes, they did writes the
// public record that gives them the credit, and the follow; No writes nothing.
// Either goes on to the next step, and the toast says what happened.
//
// The answer, the follow and the words are the shared prompt's
// (hooks/useReferralInvite.js). Until the load has found who it is, the name
// is the one the link carried.
import { Avatar, Checkbox, PrivacyNote } from '../../ui'
import { getPendingRef } from '../../services/referralService.js'
import { inviterHandle, inviterName } from '../../utils/firstRunProfile.js'
import { CREDIT, INVITE_PUBLIC, inviteQuestion } from '../../utils/referrals.js'
import s from './FirstRun.module.css'

/** How long the step waits to learn who the invite is from before it lets them go on. */
export const LOOKUP_MS = 5000
const LOOKUP_LATE = 'Couldn’t look up who sent it just now. You can go on, and say so later.'

export default function InvitedStep({ titleId, titleRef, invite, late }) {
  const link = { ref: getPendingRef() }
  const name = invite.name || inviterName(link)
  const handle = invite.did ? invite.handle : name !== inviterHandle(link) && inviterHandle(link)
  const open = !invite.answer
  const said = invite.words || invite.error || (late && !invite.did ? LOOKUP_LATE : '')
  return (
    <>
      <div className={s.inviter}>
        <Avatar name={(name || '').replace(/^@/, '')} src={invite.avatar || undefined} size={76} className={s.inviterFace} />
        <div className={s.head}>
          <h1 id={titleId} ref={titleRef} tabIndex={-1} className={s.title}>
            {inviteQuestion(name)}
          </h1>
          {handle && <p className={s.lede}>{handle}</p>}
          {open && <p className={s.lede}>{CREDIT}</p>}
        </div>
      </div>
      {open && invite.canFollow && (
        <Checkbox label="Also follow them" checked={invite.follow} onChange={(e) => invite.setFollow(e.target.checked)} disabled={invite.busy} />
      )}
      {open && <PrivacyNote kind="public">{INVITE_PUBLIC}</PrivacyNote>}
      <p className={said ? s.note : 'sr'} role="status">
        {said}
      </p>
    </>
  )
}
