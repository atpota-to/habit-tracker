import { useEffect, useState } from 'react'
import { getProfiles } from '../services/bskyService.js'
import { getPendingInvite } from '../services/referralService.js'
import { inviterName } from '../utils/firstRunProfile.js'
import { resolveHandleToDid } from '../utils/didResolver.js'

/**
 * Who invited this visitor, for the line that says so before they have an
 * account (D-72; screens/invite/InvitedBy.jsx): the invite they opened, kept on
 * the device (services/referralService.js#getPendingInvite), and its sender's
 * public profile.
 *
 *   const inviter = useInviter()
 *   inviter            null with no invite waiting
 *   inviter.to         'app' | 'challenge' | 'group'
 *   inviter.name       their name, else their @handle, and null where no account
 *                      was found: anyone can type an address, so a handle that
 *                      leads nowhere is never printed
 *   inviter.avatar     their face, or null
 *   inviter.ready      false until the profile was asked for, so the line comes
 *                      up once, whole
 */
export function useInviter() {
  const [invite] = useState(getPendingInvite)
  const [found, setFound] = useState(null)
  const ref = invite?.ref || null
  useEffect(() => {
    if (!ref) return undefined
    let here = true
    const ask = async () => {
      const did = ref.startsWith('did:') ? ref : await resolveHandleToDid(ref)
      return (await getProfiles([did])).get(did) || null
    }
    ask()
      .catch(() => null)
      .then((profile) => here && setFound({ profile }))
    return () => {
      here = false
    }
  }, [ref])
  if (!invite) return null
  const profile = found?.profile || null
  return { to: invite.to, name: profile ? inviterName({ ref }, profile) : null, avatar: profile?.avatar || null, ready: !!found }
}

export default useInviter
