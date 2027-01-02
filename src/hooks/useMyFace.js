// useMyFace(): your own name and picture, as your page and the sidebar have
// them: the app's own profile field by field, else Bluesky's (utils/profile.js),
// for your row among other people's (a reply, a note).
//
//   const { did, name, avatarSrc } = useMyFace()
//
// `name` is '' where there is neither a name nor a handle ("@handle" with no
// name); `avatarSrc` is undefined where there is no picture.
import { useAuth } from './useAuth.js'
import { useAvatarUrl } from './useAvatarUrl.js'
import { useTrackers } from '../state/trackerStore.js'
import { effectiveProfile } from '../utils/profile.js'

export function useMyFace() {
  const { session } = useAuth()
  const { profile } = useTrackers()
  const p = effectiveProfile(session ? profile?.value : null, session)
  const avatar = useAvatarUrl(session?.did, p.avatarBlob, p.bskyAvatarUrl)
  const named = p.displayName && p.displayName !== p.handle
  return { did: session?.did || null, name: named ? p.displayName : p.handle ? `@${p.handle}` : '', avatarSrc: avatar || undefined }
}

export default useMyFace
