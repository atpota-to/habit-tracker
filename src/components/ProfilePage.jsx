import { useMemo } from 'react'
import { useLocation, useParams } from 'react-router-dom'
import BackLink from './mt/BackLink.jsx'
import { useDesktop } from './mt/useDesktop.js'
import { PageRow } from './PageFrame.jsx'
import UserProfileBody from './UserProfileBody.jsx'
import ProfileActions from './profile/ProfileActions.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useChrome } from '../hooks/useChrome.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useResolvedDid } from '../hooks/useResolvedDid.js'

// Somebody's public profile: /profile/:actor(/:tab) — every `openUserProfile`
// lands here (a feed card, a follower row, a notification, your own "as
// others see it"), and so does a cold-opened link.
//
// MULTITRACK Profile.dc.html: "‹ Back" at the left of the 44px bar, the caps
// noun beside it. Back pops in-app history when there is any, else falls
// home, so a shared link still has a way into the app. The artboard's foot
// (Follow · Invite to a league · Report · Block) is the page's action row —
// the dock's on a phone, the desk foot's on a desktop.
//
// An in-app open hands over what the opener already knew about the person
// ({ handle, displayName, avatar }, the `actor` of the hint), so the head
// paints before the profile round-trip.
export default function ProfilePage() {
  const { actor, tab } = useParams()
  const { session } = useAuth()
  const hint = useLocation().state?.hint
  const close = useClosePage('/')
  const did = useResolvedDid(actor)
  const isMe = did && did === session?.did
  const known = hint?.type === 'userProfile' && did && hint.did === did ? hint.actor || null : null
  // A handle in the URL is a handle; a DID in the URL is not one. The actions
  // only need it for the invite payload and the words they speak.
  const handle = known?.handle || (actor && !actor.startsWith('did:') ? actor : '')

  // The chrome spec has to be STABLE (hooks/useChrome.js): the shell
  // re-renders on every registration, so a spec rebuilt each render would
  // spin. `close` is stable by construction.
  // The way out is the bar's on desktop and the dock's page row on a phone
  // (§C.3), where the profile's actions already are.
  const desktop = useDesktop()
  const chrome = useMemo(
    () => ({
      left: desktop ? <BackLink onClick={close}>Back</BackLink> : null,
      title: isMe ? 'Your public profile' : 'Profile',
      act: isMe || !did ? null : <ProfileActions did={did} handle={handle} />,
      zoom: desktop ? null : <PageRow left={<BackLink onClick={close}>Back</BackLink>} />,
    }),
    [close, isMe, did, handle, desktop]
  )
  useChrome(chrome)

  if (!did) return <p className="mt-copy mt-dim mt-mt-3">Resolving @{actor}…</p>
  return <UserProfileBody did={did} actor={known} tab={tab} active />
}
