import Layout from './components/Layout.jsx'

// A single, stable Layout owns the chrome and routes the page content internally
// (Shell → AppRoutes), so switching tabs animates against a persistent shell
// rather than remounting the layout (and every sheet/watcher) per route.
export default function App() {
  return <Layout />
}
