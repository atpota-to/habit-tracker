import React from 'react'
import ReactDOM from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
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

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <BrowserRouter>
      {/* One stable App/Layout; the page content is routed INSIDE it (Shell →
          AppRoutes) so tab transitions animate against a persistent shell instead
          of remounting the whole layout per route. The BFF redirects back to "/"
          with ?session=&did=, which useAuth consumes on init. */}
      <App />
    </BrowserRouter>
  </React.StrictMode>,
)
