import Layout from './components/Layout.jsx'
import TrackersView from './components/TrackersView.jsx'
import FeedView from './components/FeedView.jsx'

const PAGES = {
  trackers: TrackersView,
  feed: FeedView,
}

export default function App({ page = 'trackers' }) {
  const Page = PAGES[page] || TrackersView
  return (
    <Layout>
      <Page />
    </Layout>
  )
}
