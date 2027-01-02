// Boot: no UI of its own (architecture.md). In order:
//   1. Keep who invited this person (an invite's address, or a `?ref=`)
//      before anything can strip it (OAuth's initialize() rewrites the
//      address), and turn an invite's address into the one it opens; after
//      sign-in the app offers an accept or decline, never an automatic
//      attribution.
//   2. The theme: the cached System, Light or Dark choice (index.html's
//      pre-paint script already set data-theme; this attaches the System
//      listener). preferences.theme takes over once it loads.
//   3. The device guards, the update check and the launch update gate
//      (utils/updateGate.js: a new build found now installs behind the
//      boot screen and reloads before the old one is drawn).
//   4. What a closed page left of a deletion on this device, before anything
//      is drawn from it (services/accountDeletionService.js#finishClearing).
//      It needs no network, and there is nearly always nothing. And this
//      build's stylesheet, where the page came with another build's
//      (utils/chunkFiles.js#pageStyles): nearly always the page has it.
//   5. The data router over app/routes.jsx, under StrictMode, with page
//      transitions (app/viewTransitions.js).
//   6. Counting the visit (D-52, app/visits.js): at the app's own address
//      only, once the page has loaded, and never its address.
import React from 'react'
import ReactDOM from 'react-dom/client'
import { RouterProvider, createBrowserRouter } from 'react-router-dom'
import { captureRefFromUrl } from './services/referralService.js'
import { initTheme } from './app/theme.js'
import { initMobileAutofocusGuard } from './utils/mobileAutofocus.js'
import { init as initUpdates } from './utils/versionService.js'
import { startUpdateGate } from './utils/updateGate.js'
import { pageStyles } from './utils/chunkFiles.js'
import { clearingDids } from './state/deletionStore.js'
import { finishClearing } from './services/accountDeletionService.js'
import { getOAuthClient, hadSession } from './hooks/useAuth.js'
import './ui/fonts.css'
import './ui/tokens.css'
import './ui/base.css'
import './ui/splash.css'
import { routes } from './app/routes.jsx'
import { withPageTransitions } from './app/viewTransitions.js'
import { countVisits } from './app/visits.js'

captureRefFromUrl({ known: hadSession() })

initTheme()
// Keep auto-focused inputs from popping the keyboard on touch devices.
initMobileAutofocusGuard()
// Detect new deployments and refresh to apply them (deferred while busy:
// hooks/useAppUpdater.js).
initUpdates()
// Go on from index.html's check for a new build, so AppRoot can hold the boot
// screen while one installs.
startUpdateGate()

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

const draw = () =>
  ReactDOM.createRoot(document.getElementById('root')).render(
    <React.StrictMode>
      <RouterProvider router={router} future={{ v7_startTransition: true }} />
    </React.StrictMode>,
  )
const first = [clearingDids().length ? finishClearing(getOAuthClient()).catch(() => {}) : null, pageStyles()].filter(Boolean)
if (first.length) Promise.all(first).then(draw)
else draw()

countVisits(routes)
