import { useLayoutEffect } from 'react'
import { useLocation, useNavigate, useNavigationType } from 'react-router-dom'
import { setNavigator, setLocation } from '../state/router.js'
import { takeNextNav } from '../utils/navDirection.js'

// Registers the live navigate()/location into state/router.js (so the flat
// uiStore open functions can navigate) and writes the direction of every
// move on the document root as `data-nav` — 'push' for a page you open,
// 'pop' for one you leave — which the view-transition rules in 00-base.css
// key on (docs/multitrack.md §A.5). A real POP (the system Back button, the
// edge swipe) always reads as a pop; otherwise whoever started the move may
// have said which way it goes (utils/navDirection.js). Renders nothing.
export default function RouterBridge() {
  const navigate = useNavigate()
  const location = useLocation()
  const navType = useNavigationType()

  // Keep the registry current every render so open functions read a fresh
  // location when they decide between Back and a fallback.
  setNavigator(navigate)
  setLocation(location)

  // Layout effect: this runs inside the router's own commit, which is inside
  // document.startViewTransition's callback — so the attribute is in place
  // before the transition's pseudo-elements pick their animation.
  useLayoutEffect(() => {
    const hinted = takeNextNav()
    const dir = navType === 'POP' ? 'pop' : hinted || 'push'
    document.documentElement.dataset.nav = dir
  }, [location, navType])

  return null
}
