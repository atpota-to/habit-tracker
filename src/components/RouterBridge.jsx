import { useEffect } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { setNavigator, setLocation } from '../state/router.js'
import { classifyLocation } from '../utils/sheetRoutes.js'
import { _setSheet } from '../state/uiStore.js'
import { useIsMobile } from '../hooks/useIsMobile.js'

// Registers the live navigate()/location into state/router.js (so the flat
// uiStore open functions can navigate) and runs the location→store sync: whenever
// the URL (or the viewport size) changes, it derives which sheet — if any — should
// be open and pushes it into uiStore. This is what makes a cold deep-link, the
// Back/Forward buttons, and a desktop⇄mobile resize all open the right thing.
// Renders nothing.
export default function RouterBridge() {
  const navigate = useNavigate()
  const location = useLocation()
  const isMobile = useIsMobile()

  // Keep the registry current every render so open functions read a fresh location
  // (including history.state) when they compute the background to return to.
  setNavigator(navigate)
  setLocation(location)

  useEffect(() => {
    const { sheet } = classifyLocation(location, isMobile)
    _setSheet(sheet)
  }, [location, isMobile])

  return null
}
