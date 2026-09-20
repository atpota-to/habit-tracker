import { useMemo, useRef } from 'react'
import { useLocation, useNavigate, useParams } from 'react-router-dom'
import BackLink from './mt/BackLink.jsx'
import UserProfileBody from './UserProfileBody.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useChrome } from '../hooks/useChrome.js'
import { useResolvedDid } from '../hooks/useResolvedDid.js'

// The standalone profile page: /profile/:actor(/:tab) — a cold-opened link, or
// any profile on desktop (utils/sheetRoutes.js decides, not this screen). It
// renders the same <UserProfileBody> the sheet does.
//
// MULTITRACK Profile.dc.html: "‹ Back" at the left of the 44px bar, the caps
// noun at the right. Back pops in-app history when there is any, else falls
// home, so a shared link still has a way into the app.
export default function ProfilePage() {
  const { actor, tab } = useParams()
  const { session } = useAuth()
  const navigate = useNavigate()
  const location = useLocation()
  const did = useResolvedDid(actor)
  const isMe = did && did === session?.did

  // The chrome spec has to be STABLE (hooks/useChrome.js): the shell
  // re-renders on every registration, so a spec rebuilt each render would
  // spin. The back handler therefore reads the live router through a ref
  // instead of closing over it.
  const router = useRef(null)
  router.current = { navigate, key: location.key }
  const chrome = useMemo(
    () => ({
      left: (
        <BackLink
          onClick={() => {
            const r = router.current
            if (r.key !== 'default') r.navigate(-1)
            else r.navigate('/')
          }}
        >
          Back
        </BackLink>
      ),
      right: <span className="mt-caps--l mt-ink">{isMe ? 'Your public profile' : 'Profile'}</span>,
    }),
    [isMe]
  )
  useChrome(chrome)

  if (!did) return <p className="mt-copy mt-dim mt-mt-3">Resolving @{actor}…</p>
  return <UserProfileBody did={did} tab={tab} active />
}
