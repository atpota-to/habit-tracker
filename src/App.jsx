import Layout from './components/Layout.jsx'
import TrackersView from './components/TrackersView.jsx'
import FeedView from './components/FeedView.jsx'
import InsightsView from './components/InsightsView.jsx'
import ChallengesView from './components/ChallengesView.jsx'
import ProfileView from './components/ProfileView.jsx'
import SettingsView from './components/SettingsView.jsx'
import LeaderboardView from './components/LeaderboardView.jsx'

const PAGES = {
  trackers: TrackersView,
  feed: FeedView,
  insights: InsightsView,
  challenges: ChallengesView,
  profile: ProfileView,
  settings: SettingsView,
  leaderboard: LeaderboardView,
}

export default function App({ page = 'trackers' }) {
  const Page = PAGES[page] || TrackersView
  return (
    <Layout>
      <Page />
    </Layout>
  )
}
