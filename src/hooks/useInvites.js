// How inviting friends stands for you (D-71): what the server last said, this
// launch's or the copy this device kept (which has no friends' names in it),
// and whether what you earn waits because you are a supporter another way. It
// asks the server nothing of its own (app/effects/LimitsWatcher.jsx does at
// sign-in and as the app comes back), so the shell and a card cost no request.
//
//   const { invites, kept } = useInvites()
//   invites   utils/invites.js#cleanInvites's, or null: promise nothing
//   kept      say that what is earned is kept for when support ends
import { useSupportReading } from './useSupportInfo.js'
import { useLimitsState } from '../state/limitsStore.js'
import { supportVia } from '../utils/supportPitch.js'

export function useInvites() {
  const support = useSupportReading()
  const { reading } = useLimitsState()
  const supporter = support.isSupporter || (!support.supporter && reading?.active === true)
  return { invites: support.invites ?? reading?.invites ?? null, kept: supporter && supportVia(support.supporter, reading) !== 'invites' }
}

export default useInvites
