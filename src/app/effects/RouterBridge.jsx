// RouterBridge: registers the live navigate() and location in
// state/router.js, so code outside components (app/nav.js movers, a toast's
// action, a store callback) can navigate. Renders nothing. Mounted once at the
// root, above the gate (data-map §5.2, fix 1). The legacy view-transition
// direction attribute is gone.
import { useLayoutEffect } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { setLocation, setNavigator } from '../../state/router.js'

export default function RouterBridge() {
  const navigate = useNavigate()
  const location = useLocation()
  // Assigned during render too, so a child effect that navigates on its first
  // commit already finds the router (an idempotent write of the same values).
  setNavigator(navigate)
  setLocation(location)
  useLayoutEffect(() => {
    setNavigator(navigate)
    setLocation(location)
  }, [navigate, location])
  return null
}
