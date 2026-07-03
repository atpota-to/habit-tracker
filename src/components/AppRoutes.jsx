import { Routes, Route, Navigate } from 'react-router-dom'
import TrackersView from './TrackersView.jsx'
import FeedView from './FeedView.jsx'
import InsightsView from './InsightsView.jsx'
import ChallengesView from './ChallengesView.jsx'
import ProfileView from './ProfileView.jsx'
import SettingsView from './SettingsView.jsx'
import LeaderboardView from './LeaderboardView.jsx'

// The routed page content, rendered inside the stable Shell. Taking an explicit
// `location` is what makes the tab transition work: during an exit animation the
// retained (previous) element keeps its own `location`, so it renders the OLD page
// while the new one animates in — instead of both resolving to the current route.
export default function AppRoutes({ location }) {
  return (
    <Routes location={location}>
      <Route path="/" element={<TrackersView />} />
      <Route path="/feed" element={<FeedView />} />
      <Route path="/insights" element={<InsightsView />} />
      <Route path="/challenges" element={<ChallengesView />} />
      <Route path="/profile" element={<ProfileView />} />
      <Route path="/leaderboard" element={<LeaderboardView />} />
      <Route path="/settings" element={<SettingsView />} />
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  )
}
