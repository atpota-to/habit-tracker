import Layout from './components/Layout.jsx'
import Dashboard from './components/Dashboard.jsx'

// Thin page switch. As more pages land they get added here and to main.jsx routes.
const PAGES = {
  dashboard: Dashboard,
}

export default function App({ page = 'dashboard' }) {
  const Page = PAGES[page] || Dashboard
  return (
    <Layout>
      <Page />
    </Layout>
  )
}
