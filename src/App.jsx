import Layout from './components/Layout.jsx'
import SkyBackdrop from './components/SkyBackdrop.jsx'

// A single, stable Layout owns the chrome and routes the page content internally
// (Shell → AppRoutes), so switching tabs animates against a persistent shell
// rather than remounting the layout (and every sheet/watcher) per route.
// SkyBackdrop is the Observatory's living time-of-day sky — mounted here, above
// Layout, so it sits behind BOTH the logged-in shell and the landing page.
export default function App() {
  return (
    <>
      <SkyBackdrop />
      <Layout />
    </>
  )
}
