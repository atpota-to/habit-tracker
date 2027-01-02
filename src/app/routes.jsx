// The one route table (spec §6, data-map §5.6), for createBrowserRouter in
// main.jsx. Every screen is lazy (app/screens.jsx). The root element is
// AppRoot (the effects and the gate); signed in, its <Outlet/> renders one of
// two layouts: Shell (the four places and their sub-pages) or FocusLayout
// (the flows: a check-in, its summary, New tracker). Each layout's routes sit
// under a pathless errorElement, so a broken screen shows an error inside the
// layout and the rest of the app keeps working (in a flow, with Leave as the
// way out: app/RouteError.jsx).
//
// Kept public permalinks (shared in posts, OG cards and referral links):
// /profile, /profile/:actor[/:tab], /profile/:actor/:nsid/:rkey[/…] and its
// /space/… form (app/RecordRoute.jsx dispatches a tracker, a challenge, an
// entry or an area), /activity/:did/:rkey, /trackers/new, /settings (Stripe's return),
// /sign-in and /create-account (OAuth lands there; signed in they go to /),
// and /privacy, /terms and /contact (the OAuth client metadata names the
// first two, and the landing links all three).
// An invite's address (/invite/…, D-78) is turned into the page it opens before
// the router reads it (services/referralService.js#captureRefFromUrl); what is
// left of one goes Home.
// The /s share route (links made until 2027-01-01) is served by api/share.js before the app loads.
import { Navigate } from 'react-router-dom'
import AppRoot from './AppRoot.jsx'
import Shell from './Shell.jsx'
import FocusLayout from './FocusLayout.jsx'
import RecordRoute, { ShortRecordRoute } from './RecordRoute.jsx'
import { RootError, ScreenError } from './RouteError.jsx'
import { Lazy, S } from './screens.jsx'

const page = (screen) => <Lazy screen={screen} />
const to = (path) => <Navigate to={path} replace />

// Legacy paths: redirect the ones with public links or a near equivalent,
// drop the in-app ones to Home. Everything else unknown is "not found".
const REDIRECTS = [
  ['feed', '/friends'],
  ['feed/*', '/friends'],
  ['challenges', '/friends/groups'],
  ['challenges/new', '/friends/groups/new'],
  ['challenges/*', '/friends/groups'],
  ['insights', '/trackers/insights'],
  ['insights/*', '/trackers/insights'],
  ['folder/*', '/trackers'],
  ['log', '/'],
  ['log/*', '/'],
  ['quick-log', '/'],
  ['quick-log/*', '/'],
  ['record', '/'],
  ['invite/*', '/'],
]

export const SHELL_ROUTES = [
  { index: true, element: page(S.Home) },
  { path: 'check-ins', element: page(S.Checkins) },
  { path: 'check-ins/:id', element: page(S.CheckinSetup) },
  { path: 'trackers', element: page(S.Trackers) },
  { path: 'trackers/board', element: page(S.Board) },
  { path: 'trackers/insights', element: page(S.Insights) },
  { path: 'friends', element: page(S.Friends) },
  { path: 'friends/groups', element: page(S.Groups) },
  { path: 'friends/groups/members', element: page(S.GroupMembers) },
  { path: 'friends/groups/requests', element: page(S.GroupRequests) },
  // The challenges the app hosts (D-81), public signed out.
  { path: 'community', element: page(S.Community) },
  // The two short addresses: a handle in one resolves before the screen reads.
  { path: 'challenge/:did/:rkey', element: <ShortRecordRoute kind="challenge" /> },
  { path: 'activity/:did/:rkey', element: <ShortRecordRoute kind="activity" /> },
  { path: 'profile', element: page(S.You) },
  { path: 'profile/edit', element: page(S.EditProfile) },
  { path: 'profile/:actor', element: page(S.Profile) },
  { path: 'profile/:actor/:tab', element: page(S.Profile) },
  { path: 'profile/:actor/:nsid/:rkey/*', element: <RecordRoute /> },
  { path: 'space/:authority/:type/:skey/:did/:nsid/:rkey/*', element: <RecordRoute /> },
  { path: 'settings', element: page(S.Settings) },
  { path: 'settings/blocked', element: page(S.Blocked) },
  { path: 'settings/admin', element: page(S.Admin) },
  { path: 'settings/admin/usage/:measure', element: page(S.Usage) },
  { path: 'settings/moderation', element: page(S.Moderation) },
  { path: 'settings/spaces', element: page(S.Spaces) },
  { path: 'settings/invites', element: page(S.Invites) },
  { path: 'settings/access', element: page(S.Access) },
  { path: 'settings/groups', element: page(S.HostedGroups) },
  { path: 'settings/delete-account', element: page(S.DeleteAccount) },
  { path: 'notifications', element: page(S.Notifications) },
  { path: 'achievements', element: page(S.Achievements) },
  { path: 'leaderboard', element: page(S.Leaderboard) },
  { path: 'feedback', element: page(S.Feedback) },
  { path: 'feedback/:did/:rkey', element: page(S.FeedbackItem) },
  // The news about the app (D-68), public signed out but for the two that write.
  { path: 'updates', element: page(S.News) },
  { path: 'updates/new', element: page(S.NewsEditor) },
  { path: 'updates/:rkey', element: page(S.NewsItem) },
  { path: 'updates/:rkey/edit', element: page(S.NewsEditor) },
  // The legal pages (constants/legal.js), public signed out too.
  { path: 'privacy', element: page(S.Privacy) },
  { path: 'terms', element: page(S.Terms) },
  { path: 'contact', element: page(S.Contact) },
  ...REDIRECTS.map(([path, target]) => ({ path, element: to(target) })),
  { path: '*', element: page(S.NotFound) },
]

export const FOCUS_ROUTES = [
  { path: 'check-in/:id', element: page(S.Checkin) },
  { path: 'check-in/:id/done', element: page(S.CheckinDone) },
  { path: 'trackers/new/*', element: page(S.NewTracker) },
  { path: 'friends/groups/new', element: page(S.NewChallenge) },
  { path: 'friends/groups/new-group', element: page(S.NewGroup) },
]

export const routes = [
  {
    path: '/',
    element: <AppRoot />,
    errorElement: <RootError />,
    children: [
      { element: <Shell />, children: [{ errorElement: <ScreenError />, children: SHELL_ROUTES }] },
      { element: <FocusLayout />, children: [{ errorElement: <ScreenError layout="focus" />, children: FOCUS_ROUTES }] },
      // Signed in, the two ways in go Home (AppRoot renders the signed-out
      // screens itself, at any address, while nobody is signed in).
      { path: 'sign-in', element: to('/') },
      { path: 'create-account', element: to('/') },
    ],
  },
]

export default routes
