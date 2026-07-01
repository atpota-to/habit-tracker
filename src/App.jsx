import Layout from './components/Layout.jsx'
import TrackersView from './components/TrackersView.jsx'
import ChallengesView from './components/ChallengesView.jsx'
import ProfileView from './components/ProfileView.jsx'
import SettingsView from './components/SettingsView.jsx'

const PAGES = {
  trackers: TrackersView,
  challenges: ChallengesView,
  profile: ProfileView,
  settings: SettingsView,
}

export default function App({ page = 'trackers' }) {
  const Page = PAGES[page] || TrackersView
  return (
    <Layout>
      <Page />
    </Layout>
  )
}
