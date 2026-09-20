import { Routes, Route, Navigate } from 'react-router-dom'
import TrackersView from './TrackersView.jsx'
import LogView from './LogView.jsx'
import FeedView from './FeedView.jsx'
import InsightsView from './InsightsView.jsx'
import ChallengesView from './ChallengesView.jsx'
import ProfileView from './ProfileView.jsx'
import SettingsView from './SettingsView.jsx'
import LeaderboardView from './LeaderboardView.jsx'
import ProfilePage from './ProfilePage.jsx'
import RecordView from './RecordView.jsx'
import RecordEdit from './RecordEdit.jsx'

// The routed page content, rendered inside the stable Shell. Taking an explicit
// `location` is what makes the tab transition work: during an exit animation the
// retained (previous) element keeps its own `location`, so it renders the OLD page
// while the new one animates in — instead of both resolving to the current route.
//
// In sheet-overlay mode Shell passes the retained background location here, so
// these routes only ever resolve to a real page (a tab, or a record/profile
// standalone permalink) — never a sheet URL.
export default function AppRoutes({ location }) {
  return (
    <Routes location={location}>
      <Route path="/" element={<TrackersView />} />
      {/* The same records read down the page (docs/multitrack.md §F) — the
          Timeline | Log toggle in the top bar links the pair. */}
      <Route path="/log" element={<LogView />} />
      <Route path="/feed" element={<FeedView />} />
      <Route path="/insights" element={<InsightsView />} />
      <Route path="/challenges" element={<ChallengesView />} />
      <Route path="/profile" element={<ProfileView />} />
      <Route path="/leaderboard" element={<LeaderboardView />} />
      <Route path="/settings" element={<SettingsView />} />
      {/* Record + profile permalinks (at-uri shaped). Rendered as standalone pages
          on a cold load / desktop; in-app on mobile the same URLs open a sheet
          (Shell renders the background page here instead). */}
      <Route path="/profile/:actor" element={<ProfilePage />} />
      <Route path="/profile/:actor/:tab" element={<ProfilePage />} />
      <Route path="/profile/:actor/:nsid/:rkey" element={<RecordView />} />
      <Route path="/profile/:actor/:nsid/:rkey/edit" element={<RecordEdit />} />
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  )
}
