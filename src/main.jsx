import React from 'react'
import ReactDOM from 'react-dom/client'
import { createBrowserRouter, RouterProvider } from 'react-router-dom'
import App from './App.jsx'
import { initTheme } from './utils/theme.js'
import { initHand } from './utils/hand.js'
import { initMobileAutofocusGuard } from './utils/mobileAutofocus.js'
import { init as initUpdates } from './utils/versionService.js'
import { captureRefFromUrl } from './services/referralService.js'

// Stash any ?ref=<inviter> referral code before OAuth can redirect it away; after
// sign-in the app resolves it (trackerStore#resolvePendingReferrer) and offers an
// accept/decline choice — it's never auto-attributed.
captureRefFromUrl()

initTheme()
initHand()
// Keep auto-focused inputs from popping the keyboard on touch devices.
initMobileAutofocusGuard()
// Detect new deployments and refresh the app to apply them.
initUpdates()

// A DATA router with one catch-all route: the page tree is still the
// descendant <Routes> inside App → Layout → AppRoutes (one stable shell, the
// pages routed inside it). The data router is what gives `navigate(to,
// { viewTransition: true })` and `<Link viewTransition>` their meaning: React
// Router wraps those navigations — and the Back/Forward pops that return to
// them — in document.startViewTransition, which is how a page slides in over
// the one you came from and slides out again (docs/multitrack.md §A.5).
const router = createBrowserRouter([{ path: '*', element: <App /> }])

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <RouterProvider router={router} />
  </React.StrictMode>,
)
