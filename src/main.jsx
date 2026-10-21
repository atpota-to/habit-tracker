// Boot: no UI of its own (architecture.md). In order:
//   1. Capture a `?ref=<inviter>` referral code before anything can strip
//      it (OAuth's initialize() rewrites the address); after sign-in the app
//      offers an accept or decline, never an automatic attribution.
//   2. The theme: the cached System, Light or Dark choice (index.html's
//      pre-paint script already set data-theme; this attaches the System
//      listener). preferences.theme takes over once it loads.
//   3. The device guards and the update check.
//   4. The data router over app/routes.jsx, under StrictMode, with page
//      transitions (app/viewTransitions.js).
import React from 'react'
import ReactDOM from 'react-dom/client'
import { RouterProvider, createBrowserRouter } from 'react-router-dom'
import { captureRefFromUrl } from './services/referralService.js'
import { initTheme } from './app/theme.js'
import { initMobileAutofocusGuard } from './utils/mobileAutofocus.js'
import { init as initUpdates } from './utils/versionService.js'
import './ui/fonts.css'
import './ui/tokens.css'
import './ui/base.css'
import { routes } from './app/routes.jsx'
import { withPageTransitions } from './app/viewTransitions.js'

captureRefFromUrl()

initTheme()
// Keep auto-focused inputs from popping the keyboard on touch devices.
initMobileAutofocusGuard()
// Detect new deployments and refresh to apply them (deferred while busy:
// hooks/useAppUpdater.js).
initUpdates()

const router = withPageTransitions(() =>
  createBrowserRouter(routes, {
    future: {
      v7_relativeSplatPath: true,
      v7_fetcherPersist: true,
      v7_normalizeFormMethod: true,
      v7_partialHydration: true,
      v7_skipActionErrorRevalidation: true,
    },
  }),
)

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <RouterProvider router={router} future={{ v7_startTransition: true }} />
  </React.StrictMode>,
)
