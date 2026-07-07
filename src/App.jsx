import Layout from './components/Layout.jsx'
import SkyBackdrop from './components/SkyBackdrop.jsx'
import { useParallax } from './hooks/useParallax.js'

// A single, stable Layout owns the chrome and routes the page content internally
// (Shell → AppRoutes), so switching tabs animates against a persistent shell
// rather than remounting the layout (and every sheet/watcher) per route.
// SkyBackdrop is the Observatory's living time-of-day sky — mounted here, above
// Layout, so it sits behind BOTH the logged-in shell and the landing page.
// useParallax publishes scroll offset (--lp-y) app-wide so the sky drifts subtly
// over the scroll on every page, not just the landing.
export default function App() {
  useParallax()
  return (
    <>
      <SkyBackdrop />
      <Layout />
    </>
  )
}
