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
import RecordLog from './RecordLog.jsx'
import HistorySheet from './HistorySheet.jsx'
import CreateTrackerSheet from './CreateTrackerSheet.jsx'
import QuickLogSheet from './QuickLogSheet.jsx'
import QuickLogEditor from './QuickLogEditor.jsx'
import FolderSheet from './FolderSheet.jsx'
import CreateChallengeSheet from './CreateChallengeSheet.jsx'
import ActivityDetailSheet from './ActivityDetailSheet.jsx'
import LogDetailSheet from './LogDetailSheet.jsx'
import NotificationsSheet from './NotificationsSheet.jsx'
import BlockedAccountsSheet from './BlockedAccountsSheet.jsx'
import CreateGroupSheet from './CreateGroupSheet.jsx'
import SpaceMembersSheet from './SpaceMembersSheet.jsx'
import AchievementsSheet from './AchievementsSheet.jsx'
import EditProfileSheet from './EditProfileSheet.jsx'
import BskyComposeSheet from './BskyComposeSheet.jsx'
import ModerationSheet from './ModerationSheet.jsx'
import ReportSheet from './ReportSheet.jsx'
import DashboardSheet from './DashboardSheet.jsx'
import WidgetSheet from './WidgetSheet.jsx'
import ReconcileTimerSheet from './ReconcileTimerSheet.jsx'
import ChooserPage from './ChooserPage.jsx'

// The routed page content, rendered inside the stable Shell. Every screen is a
// page with an address (docs/multitrack.md §C.3, utils/sheetRoutes.js): the
// tabs, the record permalinks and the pages hung off them, and the flows that
// used to be sheets — the wizard, Mark, the composers, the editors. Taking an
// explicit `location` keeps the page tree keyed on what the shell renders.
//
// React Router ranks routes by specificity, not order: `/profile/edit` wins
// over `/profile/:actor` wherever it sits in this list.
export default function AppRoutes({ location }) {
  return (
    <Routes location={location}>
      <Route path="/" element={<TrackersView />} />
      {/* The same records read down the page (docs/multitrack.md §F) — the
          Timeline | Log toggle in the top bar links the pair. */}
      <Route path="/log" element={<LogView />} />
      <Route path="/log/entry" element={<LogDetailSheet />} />
      <Route path="/log/past" element={<ChooserPage mode="past" />} />
      <Route path="/record" element={<ChooserPage mode="record" />} />
      <Route path="/feed" element={<FeedView />} />
      <Route path="/insights" element={<InsightsView />} />
      <Route path="/insights/report" element={<DashboardSheet />} />
      <Route path="/insights/chart" element={<WidgetSheet />} />
      <Route path="/challenges" element={<ChallengesView />} />
      <Route path="/challenges/new" element={<CreateChallengeSheet />} />
      <Route path="/profile" element={<ProfileView />} />
      <Route path="/profile/edit" element={<EditProfileSheet />} />
      <Route path="/leaderboard" element={<LeaderboardView />} />
      <Route path="/settings" element={<SettingsView />} />
      <Route path="/settings/blocked" element={<BlockedAccountsSheet />} />
      <Route path="/settings/groups/new" element={<CreateGroupSheet />} />
      <Route path="/settings/spaces/members" element={<SpaceMembersSheet />} />
      <Route path="/achievements" element={<AchievementsSheet />} />
      <Route path="/notifications" element={<NotificationsSheet />} />
      <Route path="/trackers/new" element={<CreateTrackerSheet />} />
      <Route path="/quick-log" element={<QuickLogSheet />} />
      <Route path="/quick-log/edit" element={<QuickLogEditor />} />
      <Route path="/folder/new" element={<FolderSheet />} />
      <Route path="/activity/:did/:rkey" element={<ActivityDetailSheet />} />
      <Route path="/compose" element={<BskyComposeSheet />} />
      <Route path="/moderate" element={<ModerationSheet />} />
      <Route path="/report" element={<ReportSheet />} />
      <Route path="/timer/reconcile" element={<ReconcileTimerSheet />} />
      {/* The landing page's own routes mean nothing once signed in. */}
      <Route path="/sign-in" element={<Navigate to="/" replace />} />
      <Route path="/create-account" element={<Navigate to="/" replace />} />
      {/* Record + profile permalinks (at-uri shaped), and the pages hung off a
          record: its settings and their editors, its own Log, its composer. */}
      <Route path="/profile/:actor" element={<ProfilePage />} />
      <Route path="/profile/:actor/:tab" element={<ProfilePage />} />
      <Route path="/profile/:actor/:nsid/:rkey" element={<RecordView />} />
      <Route path="/profile/:actor/:nsid/:rkey/edit" element={<RecordEdit />} />
      <Route path="/profile/:actor/:nsid/:rkey/edit/:section" element={<RecordEdit />} />
      <Route path="/profile/:actor/:nsid/:rkey/history" element={<HistorySheet />} />
      <Route path="/profile/:actor/:nsid/:rkey/log" element={<RecordLog />} />
      {/* The same record pages for a record in an atproto space (a private
          track, a group's league): the address names the permissioned repo
          it lives in (utils/sheetRoutes.js). */}
      <Route path="/space/:authority/:type/:skey/:did/:nsid/:rkey" element={<RecordView />} />
      <Route path="/space/:authority/:type/:skey/:did/:nsid/:rkey/edit" element={<RecordEdit />} />
      <Route path="/space/:authority/:type/:skey/:did/:nsid/:rkey/edit/:section" element={<RecordEdit />} />
      <Route path="/space/:authority/:type/:skey/:did/:nsid/:rkey/history" element={<HistorySheet />} />
      <Route path="/space/:authority/:type/:skey/:did/:nsid/:rkey/log" element={<RecordLog />} />
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  )
}
