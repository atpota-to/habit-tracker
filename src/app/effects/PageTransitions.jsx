// PageTransitions: tells app/viewTransitions.js when the router's view
// transition starts and ends (so the kind on <html data-vt> comes off after
// it), and who is signed in (your own profile and trackers belong to You and
// Trackers). Renders nothing. Mounted once at the root, above the gate.
import { useContext, useEffect } from 'react'
import { UNSAFE_ViewTransitionContext } from 'react-router-dom'
import { useAuth } from '../../hooks/useAuth.js'
import useIsoLayoutEffect from '../../ui/useIsoLayoutEffect.js'
import { routerTransitioning, setTransitionIdentity } from '../viewTransitions.js'

export default function PageTransitions() {
  const { isTransitioning } = useContext(UNSAFE_ViewTransitionContext)
  const { session } = useAuth()
  const did = session?.did
  const handle = session?.handle
  useEffect(() => setTransitionIdentity(did ? { did, handle } : null), [did, handle])
  useIsoLayoutEffect(() => routerTransitioning(!!isTransitioning), [isTransitioning])
  return null
}
