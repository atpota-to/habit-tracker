# 13 · Port spec: Friends, profiles, groups and challenges, notifications, moderation, achievements, You and Settings

Scope of this file (the "social-you" slice of the native port):

| Web source | What it is | iOS home |
|---|---|---|
| `src/screens/friends/*` | Friends (D11 phone, DD5 iPad), the activity page, people search, Find people, Discover, the groups strip, the Bluesky card, share helpers, "Track this too" | `ios/Tracker/Screens/Friends/` |
| `src/screens/profile/*` | Someone's profile (D15), their followers and following, `FollowButton`, `PublicTiles`, the block confirm (`Moderation.jsx`) | `ios/Tracker/Screens/Profile/` |
| `src/screens/groups/*` | Groups and challenges (D12), a private group's page, New group, Start something together, `PeoplePicker`, `ChallengeIcon` | `ios/Tracker/Screens/Groups/` |
| `src/screens/challenge/*` | A challenge (D13), Join (D14), Invite, the owner's Edit, Notes | `ios/Tracker/Screens/Challenge/` |
| `src/screens/leaderboard` | The XP leaderboard | `ios/Tracker/Screens/Leaderboard/` |
| `src/screens/notifications` | Notifications | `ios/Tracker/Screens/Notifications/` |
| `src/screens/moderation` | The one report sheet, report menu items, block with Undo | `ios/Tracker/Screens/Moderation/` |
| `src/screens/achievements` | Achievements | `ios/Tracker/Screens/Achievements/` |
| `src/screens/you` | You (D16), Edit profile, `BadgeIcon`, `SupporterBadge` | `ios/Tracker/Screens/You/` |
| `src/screens/settings` | Settings and its rows (shared with You; the Accounts row's sheet, `src/screens/accounts`, is 11 §11.3's), the choice and pause sheets, Sign out, Blocked accounts, Private spaces, Invite friends, the referral sheet | `ios/Tracker/Screens/Settings/` |
| hooks used by these | `useFriendsFeed`, `useFeed`, `useFriendsAppView`, `useFriendsPull`, `useFriendsGroups`, `useFriendsOccurrences`, `useFriendsCounts`, `useFriendsDiscover`, `useFriendsBluesky`, `useThread`, `useUnliked`, `useActivityItem`, `useActorSearch`, `useProfiles`, `useSupporters`, `useFeaturedChallenge`, `useHomeChallenges`, `useChallengeBoard`, `useChallengeBlocks` (with `useBlockedBy`, `unblockAccount`), `useChallengeDiscovery`, `useChallengeList`, `useChallengeNotes`, `useChallengePeople`, `useChallengeRecord`, `useChallengeStandings`, `useGroups` (`useGroupRows`, `useGroupBoard`, `useGroup`), `useGroupsChallenges`, `useSpaceLeaderboard`, `useSpaceField`, `useSpaceSettings`, `useSpaceRecord`, `useLeaderboard`, `useLeveling`, `useUserLevel`, `useUserProfile`, `usePeopleActor`, `usePeopleWeek`, `usePeopleStreak`, `useResolvedDid` (`useResolvedActor`, read through 11's record route), `useAvatarUrl`, `useProfileDraft`, `useReferralInvite`, `useReferralStats`, `useSupportInfo`, `useSupportReturn`, `useYouBack`, `useYouRail`, `useYouStreak`, `useYouFollows`, `useSettingsTheme`; the shared state hooks `useOwnRecords` (`ownBlockRead`), `useLoadRetry`, `useRetryFocus`, `useSignedOut`; and the screen helpers `friends/useOlder.js`, `groups/OwnUnknown.jsx#useStoreRetry` | view models in the app target; the pure logic and the session caches in TrackerKit (§20) |

This file follows the web at `7ad3c23` (main is `d56a583`, which is
`7ad3c23` plus #179, 09's GPX scanner, a change none of this file's web
files take: 00's Web baseline). #177 (P9.2 and P9.3,
D-30, pace toward a goal) reaches these screens as your pace under your
figure on a challenge's page (§7.4, §7.5; its words are 06's
`ChallengeReadings.paceLine`, 06 §2.25, over 04 §2.21.10's
`GoalPace.challengePaceWords`). #176 (P10, D-31, and the scroll edges)
reaches them as the scroll edges of 10 §6.5: the foots of a challenge
(§7.7), Groups (§6.3), Start something together (§8.3, §8.6) and Edit
profile (§15.1, §15.2) fade the page into them, the Friends groups row
fades at its sides (§2.4), and the report sheet's body fades as every
sheet's does (§3.2). Books and Films (P10) reach this slice only where
one counts a challenge (its foot opens 14's library sheet, §7.7; §19.1
item 28) and at sign out, which resets the records read (§12.10); someone
else's Books tracker is 12's.

Read with: `docs/design/spec.md` (binding: §4 layout, §5 components, §6
screens and its "Signed-out public pages", §7 copy, §8 accessibility, §10
known gaps, §10.5 states, §10.24 the public pages' open ends),
`data-map.md` §5.7 (the public pages), §2.14
(challenges), §2.15 (social), §2.16 (preferences, profile, progress), §2.18
(referral), §2.20 (spaces), §3.1 to §3.11 (services and their dark states),
§6.9 to §6.12 and §6.15 (feature inventory), `decisions.md` (D-3, D-8, D-9,
D-10, D-12, D-16, D-17, D-20, D-22, D-23 matter most here, and since
`ddecb23` D-24 to D-28: units, metrics, private columns, areas, workouts
and routes, and since `2ac5180` D-29: several accounts on one device),
spec §6 "Workouts", "Routes" and "Sign in and accounts", §10.32 (what
several accounts leave open), 03 §2.2a (the accounts, iOS's in-process
switch),
`docs/ios/port/02-store.md` (every store action this file names), the
three Phase 8 util specs `07-utils-units-metrics.md` (units, figures),
`08-utils-privacy-areas.md` (private columns, areas) and
`09-utils-workouts-routes.md` (workouts, routes), cited here by JS name,
`docs/ios/port/12-screens-trackers.md` (`RouteFigureView`, the area page
that reuses this file's challenge rows, `MEASURE_OPTIONS`),
`docs/ios/port/10-design-system.md` (the primitives: `FeedCard`,
`FeedRepliesView`, `Standings`, `LevelCard`, `SolidHero`/`SolidPanel`, `Tile`,
`Board`, `PrivacyNote`, `EmptyState`, `Skeleton*`, `MoreMenu`, `SheetScaffold`,
`ChoiceCard`, `Segmented`, `ListRow`, `RowIcon`, `Chip`, `Avatar`,
`ProgressBar`, `Field`, `TextArea`, `SearchField`, `Checkbox`, `StepList`,
`Card`, `Section`) and `docs/ios/port/11-screens-home-checkin.md` (§1.2
`AppRouter`, §2.4 screen chrome, §2.5 flows, §2.6 sync status, §2.8
overlays, §2.9 the Bluesky composer, §2.10 toasts, §11.3 the Accounts
sheet this file's Accounts row opens). Artboards D11, D12, D13,
D14, D15, D16, DD5, DD5-phone in `docs/design/artboards/png/`; the rest of
this slice is not drawn and is built from those artboards' rows, cards and
sheets.

Conventions in this file (the same as file 11):

- **Strings in `code font` are normative copy.** Keep the curly apostrophe
  `’` and the curly quotes `“ ”` where the web has them. No em dashes, no
  exclamation marks (spec §7). `{name}` marks an interpolation. Where this
  file says "the same as the web" for a string, the web constant is quoted
  elsewhere in this file.
- "Phone" is iPhone and an iPad in compact width; "iPad" is regular
  horizontal size class, the port of the web's ≥1000px layout. Decide by
  `horizontalSizeClass`, never by device idiom.
- "Store" is TrackerKit's `@MainActor @Observable TrackerStore`; actions keep
  the web names in lowerCamelCase. Modes, as data-map §3.1 has them:
  **OFF** (offline-first: optimistic, then the outbox), **NET** (needs a
  connection now, never queued), **AV** (the Supabase AppView: degrades to
  empty, dark until the consumer deploys), **PDS** (a public read of
  someone's PDS or the public Bluesky AppView), **BFF** (the app's backend).
- ARIA → SwiftUI as in file 11: headings `.accessibilityAddTraits(.isHeader)`;
  `aria-current` → `.isSelected`; `aria-pressed` → a toggle trait;
  `role="status"` → `AccessibilityNotification.Announcement`; `Empty live` →
  announce "Title. Message." once; 44 pt minimum targets.
- Every screen works at Dynamic Type up to AX5 (rows with a trailing value or
  button stack the trailing part under the title past `.accessibility1`;
  use `ViewThatFits`), in light and dark, with Reduce Motion.

---

## 1. Native architecture for this slice

### 1.1 Files (app target)

```
ios/Tracker/Screens/
  Friends/
    FriendsView.swift              tab root; PhoneFriendsBody (D11) and PadFriendsBody (DD5)
    FriendsFeedModel.swift         port of useFriendsFeed (+ useFeed paging, own items, edges)
    FriendsFeedSection.swift       the cards, the notes above them, states, Show older
    FeedEmptyState.swift           FeedEmpty's five branches
    FriendCardView.swift           one card: FeedCard + like/replies/more + gate (FriendCard.jsx)
    FeedThreadView.swift           replies + reply field (FeedThread.jsx)
    ThreadModel.swift              port of useThread (likes, replies, the gate)
    ActivityView.swift             /activity/:did/:rkey (Activity.jsx)
    ActivityModel.swift            useActivityItem + useFriendsCounts + blocked-by
    PeopleSearchRow.swift          the header search (PeopleSearch.jsx), phone row and iPad field
    FindPeopleSection.swift        the follow-nobody finder (FindPeople.jsx)
    DiscoverSection.swift          Discover scope (Discover.jsx)
    DiscoverModel.swift            port of useFriendsDiscover
    GroupsCarousel.swift           D11's row of cards
    GroupsRailCard.swift           DD5's rail card of rows
    FeaturedChallengeCard.swift    DD5's featured challenge
    FriendsGroupsModel.swift       useFriendsGroups + useFeaturedChallenge
    BlueskySuggestionsCard.swift   DD5's "You follow them on Bluesky" (useFriendsBluesky)
    InviteMenu.swift               Copy / Share invite link
    TrackThisToo.swift             the copy action (trackToo.js, + TRACK_TOO_WAITS)
    ReadFailed.swift               a read that didn't come back, said in place, with Try again (§1.4)
    FeedSkeleton.swift             two feed-card shapes (Friends' feed, a profile's Check-ins)
    UnresolvedLink.swift           a record permalink whose handle didn't resolve (§1.4)
    OlderPager.swift               Show older's count announcement and focus (useOlder.js)
  Profile/
    ProfileView.swift              /profile/:actor[/:tab] (route dispatch, head, tabs, states)
    ProfileModel.swift             useUserProfile + usePeopleWeek + usePeopleStreak + useUserLevel + incoming block
    ProfileHeader.swift
    ProfileTrackersTab.swift  ProfileCheckinsTab.swift  ProfileBadgesTab.swift
    PeopleListView.swift           followers / following
    FollowButton.swift
    PublicTilesGrid.swift          PublicTiles.jsx (shared with Discover)
    ModerationController.swift     useModeration: the block confirm sheet
  Groups/
    GroupsView.swift               D12
    AtGroupsSection.swift          its Groups and Find a group (§6.10)
    OpenGroupSheet.swift           Join a group
    GroupPageView.swift            a private group
    AtGroupPageView.swift          an Atmosphere Group (§6.10), and `GroupDestination`: which of the two a route is
    AtGroupParts.swift             its head and joining, members, requests, rules, leaving
    AtGroupManage.swift            Run the group
    AtGroupSheets.swift            its sheets: details, who can join, a member's roles, inviting, invites waiting
    AtGroupRoleSheets.swift  AtGroupRuleSheets.swift
    AtGroupAudienceSheets.swift    who sees it, who finds it, who takes part in tracking
    GroupChallengeList.swift       the challenges on either kind of page (+ GroupReadFailed, SheetLine)
    GroupFace.swift                a group's picture, else its initials
    NewGroupFlow.swift             + NewGroupModel.swift
    NewChallengeFlow.swift         + NewChallengeModel.swift, WhatStep, RulesStep, WhoStep, ChallengePreview
    PeoplePicker.swift
    ChallengeIcon.swift
    ChallengeLine.swift            a challenge row's line, the time kept whole (§6.4)
    ChallengeRow.swift             ChallengeRow and UnreadRow (§6.4), `compact` for 12's area page (ddecb23)
    OwnUnknown.swift               your own challenges not known yet (+ StoreRetry, §1.4)
  Challenge/
    ChallengeView.swift            D13 (+ ChallengePageModel.swift)
    ChallengeStandingsSection.swift
    ChallengeFoot.swift
    JoinChallengeSheet.swift       D14
    InviteChallengeSheet.swift
    EditChallengeSheet.swift
    ChallengeNotesSection.swift    + ChallengeNotesModel.swift
    ChallengeUnavailableView.swift
  Leaderboard/   LeaderboardView.swift, LeaderboardModel.swift
  Notifications/ NotificationsView.swift
  Moderation/    ReportSheet.swift, ReportItems.swift, BlockWithUndo.swift
  Achievements/  AchievementsView.swift
  You/           YouView.swift, EditProfileView.swift, ProfileDraftModel.swift, BadgeIcon.swift, SupporterBadge.swift,
                 YouFollowsViewModel.swift (useYouFollows), LoadFailed.swift (§1.4)
  Settings/      SettingsView.swift, SettingsRows.swift, SettingsRowsModel.swift, ChoiceSheet.swift,
                 PauseCheckinsSheet.swift, SupportSheet.swift, YourDataSheet.swift, SignOutSection.swift,
                 BlockedAccountsView.swift, PrivateSpacesView.swift, SpaceSettingsModel.swift,
                 InvitesView.swift, ReferralStatsModel.swift, ReferralSheet.swift, ReferralInviteModel.swift,
                 AgentSheet.swift (+ AgentSheetViewModel, §12.11), NotLoadedNote.swift (§1.4),
                 UnitsSheet.swift (the Units row's sheet, §12.6; ddecb23)
```

`ReferralPromptCard` (the first-run card form of the referral question) lives
in `Settings/ReferralSheet.swift` and is used by first run (file 11 §9.2).
Settings' legal rows (§11.2) open file 11's `SafariSheet` through
`openLegal(_:)`; this slice adds no view for them. A feed card's route
(§2.6) is 12's `RouteFigureView` (`Screens/Shared/`); the Private spaces
page's forms list (§16.3) lives in `PrivateSpacesView.swift`.

### 1.2 Routes in this slice

`AppRoute` cases this file adds or fills (file 11 §1.2 owns the enum), and
the web paths they serve:

| Web path | AppRoute / FlowRoute | Tab | Default stack for a cold deep link |
|---|---|---|---|
| `/friends` (`/feed`, `/feed/*` redirect) | Friends tab root | Friends | `[]` |
| `/friends/groups` (`/challenges`, `/challenges/*` redirect) | `.groups` | Friends | `[.groups]` |
| `/friends/groups?group=<space uri, handle or DID>` | `.group(uri:, handoff: GroupHandoff?)` | Friends | `[.groups, .group]` |
| `/friends/groups/new` (`/challenges/new` redirect) | `FlowRoute.newChallenge(hint: NewChallengeHint)` cover | none | cover over Friends › Groups |
| `/friends/groups/new-group[?kind=own]` | `FlowRoute.newGroup` cover | none | cover over Friends › Groups |
| `/challenge/:did/:rkey`, a challenge's `/profile/:did/app.ethogram.challenge/:rkey` and `/space/…` permalink | `.challenge(uri:)` | Friends | `[.groups, .challenge]` (the web's back is "Groups and challenges") |
| `/activity/:did/:rkey`, an entry's record permalink | `.activity(uri:)` | Friends | `[.activity]` |
| `/profile/:actor`, `/profile/:actor/:tab` (someone else) | `.profile(actor:, tab:)` | Friends | `[.profile]` (people tabs: `[.profile(tab: nil), .profile(tab: .followers)]`) |
| `/profile/:me` | You tab root | You | `[]` |
| `/profile/:me/followers`, `/profile/:me/following` | `.profile(actor: me, tab: .followers/.following)` | You | `[.profile(...)]` |
| `/profile` | You tab root | You | `[]` |
| `/profile/edit` | `.editProfile` (presented as a sheet, §15) | You | sheet over You |
| `/settings` (Stripe's return: `?support=success&session_id=…` or `?support=cancelled`) | `.settings` | You | `[.settings]` |
| `/settings/blocked` | `.blockedAccounts` | You | `[.settings, .blockedAccounts]` |
| `/settings/spaces` | `.spaces` | You | `[.settings, .spaces]` |
| `/settings/invites` | `.invites` | You | `[.settings, .invites]` |
| `/notifications` | `.notifications` | You | `[.notifications]` |
| `/achievements` | `.achievements` | You | `[.achievements]` |
| `/leaderboard` | `.leaderboard` | You | `[.achievements, .leaderboard]` (the web's back is "Achievements") |

- **Hints.** The web passes `location.state` with a navigation (a profile's
  `{ hint: { handle, displayName, avatar } }`, an activity's `{ hint: { item,
  items } }`, a challenge's `{ join: true, hint: { value } }`, New
  challenge's `{ group }` and `{ invite: [person] }`, a group page's `{ add,
  name }`). Keep `AppRoute` `Hashable` and restorable: put the seeds in an
  app-target `RouteHints` (`@MainActor` dictionaries keyed by URI or DID,
  consumed once on appear) and keep only identifiers in the route. Movers:
  `openProfile(did, tab:, hint:)`, `openActivity(uri, card: FriendCard?)`,
  `openChallenge(uri, join: Bool = false, value: ChallengeValue? = nil)`,
  `openGroup(uri, handoff:)`, `openNewChallenge(group:, invite:)`,
  `openNewGroup(kind:)`.
- **A group's address.** `.group(uri:)` holds what it was opened by: a private
  group's space, or an Atmosphere Group's handle, DID or tracker space, as the
  web's `?group=`. `GroupDestination` draws the page it is. The same group by
  another of its names is the same page: `openGroup` goes back to the one that is
  open (`AppRouter.groupNamed`, over `AtGroupStore.did(named:)`). `?kind=own`
  opens New group on a group of its own (`RouteHints.takeNewGroupKind()`, once).
  What the web's sign-in as a group leaves on the address (`group-signin`,
  `error`) says nothing here: iOS's comes back to the page by itself (C-291).
- **Back labels.** The web's `useYouBack` exists because a page under You
  (Blocked accounts, Private spaces, Invite friends, Achievements,
  Notifications) can be opened from You or from Settings and its "‹ You"
  link had to say where it really goes. A native `NavigationStack` back
  button already names the screen underneath, so `useYouBack`,
  `FromYouLink` and `FromSettingsLink` have no port. (The web now routes
  Notifications through `useYouBack('you')` as well, which fixed the p618
  finding that it printed "‹ You" when opened from Settings; §19.1 item 9.)
  Since 2027-01-01 the web's hook goes further: Home is a parent these
  pages can name (`FromHomeLink`, on Home's bell), a page pushed from one
  it can't name reads `Back` and pops there, and a page Home opened stays
  in Home, its tab lit (`nav.js#placeOf`, web spec §10.51). The stack gives
  the app none of that by itself, since the mover puts such a page on You's
  stack whatever opened it: not carried (00, I-145).
- **Record permalinks with a handle** (`/profile/:handle/…challenge/…`,
  `…entry/…`): 11's record route resolves the handle (port of
  `hooks/useRecordUri.js#useRecordUriState` over
  `useResolvedDid.js#useResolvedActor`) and hands the challenge and activity
  screens 11's `RecordUriState` (`uri`, `status`: `.ready`, `.resolving`,
  `.missing`, `.offline`, `.failed`, and `retry()`), the web's `uriStatus`
  and `retryUri`. While `.resolving` the screen shows its
  loading state; `.missing`, `.offline` and `.failed` show `UnresolvedLink`
  (§1.4) instead of loading for ever.
- **Signed out** (D-22, §1.5): the profile rows (its tabs and people
  lists included), `.challenge` and `.activity` are public pages; every
  other row of this table shows 11's sign-in, which returns to the page.
  A public page opened signed out sits under 11's `PublicBar` with no
  tabs. Opened cold from a link, a check-in (`.activity`) gets its owner's
  profile built under it, so Back goes to the profile; a profile or a
  challenge is the stack's root, with "What is Ethogram?" in the back slot
  on iPhone (11 §2.15, 00 C-102).
- **Your own handle** in a profile link goes to You (`isMe` by DID or
  handle, TrackerKit `RouteParser.isMe`), except the people tabs, which stay
  `PeopleListView` so You can link to them (§13 adds that link).

### 1.3 Runtime concerns shared by every screen here (TrackerKit)

- **`AppViewTrust`** (port of `useFriendsAppView`; declare it
  `@MainActor @Observable public final class AppViewTrust`, one an
  `AppContainer` holds and hands on, with no `static let shared`: a test and a
  preview have their own): `configured` (a Supabase client
  exists, `!!supabase`), `live` (any AppView read this session came back
  with something: `markLive()` from every read that returns rows,
  idempotent; `live` is reported only while `configured`), and `state`:
  `.dark` (not configured: say it is coming online), `.unknown`
  (configured, nothing seen: hedge), `.live` (an empty answer is true).
  Profile and its lists add `.offline` when `SyncState.online == false` and
  not live (§5.1). An empty table **never** prints as a fact while `state
  != .live` (data-map §3.1). The web's flag is module-global and is never
  reset on sign-out; resetting it with the store is harmless (it only makes
  the next account hedge until its first non-empty read).
- **Session caches** (`SocialCaches`; cleared on sign-out with the store
  reset, and on an account change, below). An `actor` cannot be observed
  by SwiftUI (its state can't be read synchronously from a view), so
  either make the caches a `@MainActor @Observable final class` (they
  are small; the reads run in `Task`s), or
  keep the data in an `actor` and publish each cache's version counter
  through a `@MainActor @Observable` mirror the views observe. Contents:
  owner→viewer follow edges (`readEdge`, an unknown edge is
  asked again next visit), other authors' check-in occurrences (§2.6),
  Bluesky follow suggestions, supporters (5 min TTL, one batched read per
  list, a failed read records nothing, never prime a `false`), user levels
  (`primeUserLevels`), handle→DID (`useResolvedActor`), people's streaks,
  remote challenge reads (`readChallenge`, with public challenges persisted
  per account, the web's `tracker-challenges-read-<did>`), group challenges
  per space, the block edges (`blockEdges`, per viewer, below), referral inviter profiles and
  answers, your posted challenge notes (`tracker-challenge-notes-<did>`, 30
  per challenge), and the likes you took back this session (`unliked`, the
  port of `hooks/useUnliked.js`: a set of subject URIs, added to by
  `unlike(uri)` before it calls `unlikeSubject(uri)`; read only while the
  store's likes aren't known, §2.6). Each cache exposes a version counter
  the views observe, as the web's `useSyncExternalStore` versions do.
- **Blocks both ways** (port of `useChallengeBlocks`, `useBlockedBy`,
  `unblockAccount`). One AppView read per viewer per session,
  `feedService.loadBlockEdges(viewer, onError:)` → `{ outgoing, incoming }`
  (DIDs you blocked, DIDs who blocked you), kept in `SocialCaches.blockEdges`
  only when it answered: a failed read is not kept and is read again on the
  next mount, on `retry()` and when the device comes back online, and reads
  in flight are shared. Dark (no Supabase) it answers empty at once.
  `BlockSet.both(viewer:)` = the store's own blocks (fresh from a tap or an
  Unblock) ∪ `incoming`, plus `outgoing` while `ownRecordsState` is not
  `.known` (a failed first load holds no blocks, so the AppView's rows of
  yours count until the store has its own). Every list of people, every
  feed, the board, Starting soon, the leaderboard, Discover, the picker and
  notifications drop that set. A blocked pair never sees each other.
  - `BlockSet.blockedBy(viewer:, owner:)` (one account's side, for a
    profile, its people lists and a check-in): `{ known, blocked, iBlocked,
    failed, busy, retry }`: `known` false until the read answered (and
    after a failure, with `failed`); `blocked` they blocked you; `iBlocked`
    the AppView's row of you blocking them, which a screen counts only while
    the store's blocks aren't known; `busy` while a read runs. With no
    viewer, or yourself, it is `known` and no.
  - `unblockAccount(viewer, did)`: drops `did` from the cached `outgoing`
    (the row stays in the AppView until the consumer indexes the delete),
    then `unblockUser(did)` (OFF), so Unblock counts at once whichever half
    said it.
  - **Fail closed** (owner, 2026-10-20; spec §10.5): a feed, a thread or the
    notifications read whose block read failed fails too (it can't say whom
    to leave out; 03's `feedService`/`notificationService` contracts), and
    someone else's profile, people lists and check-in show nothing of theirs
    until `blockedBy` is `known`, then say they didn't load, with Try again,
    when it failed.
  - Every AppView read that leaves blocked accounts out takes
    the store helper `ownBlockRead() -> (blockedDids, localOutgoing)` (owner
    02; `blockedDids` the store's blocks' subjects, `localOutgoing`
    `ownRecordsState == .known`; port of `hooks/useOwnRecords.js#ownBlockRead`),
    so until the store has its blocks the AppView's outgoing rows count too.
    03's social reads (feed, engagement, user feed, notifications) take
    `localOutgoing:` (default false, as on the web), and the profile, level
    and typeahead reads an `onError:` (`ReadErrorHandler`); block reads fail
    closed.
- **Your own lists known** (`ownRecordsState(store, online:)`, owner 05,
  `Util/Trackers/OwnRecords.swift`; the port of `hooks/useOwnRecords.js`):
  `.known` (a load this session came back whole, or an offline snapshot
  with no load yet), `.wait`, `.offline`, `.failed`. An absence in the
  store's challenges, participations, follows, likes, blocks or trackers is
  read as none only while `.known`. Until then this slice never offers Join,
  Follow, Track this too, "No challenges yet", the featured challenge,
  Starting soon or the Bluesky card on an absence: each waits (`.wait`) or
  says the load failed (`.failed`, `.offline`), as each section says. A
  record the store does hold is yours whatever the load did.
- **A failed read is not an empty one.** Every AppView, PDS and Bluesky read
  here takes an `onError` (03's service contracts) and its model keeps a
  `failed` flag beside the result: a failed read says so where its content
  would be, with Try again (`ReadFailed`, §1.4), keeps what it showed, and
  is read again by itself when `SyncState.online` turns true (each model
  observes the transition, not the value). A Try again that works moves
  VoiceOver focus to the screen's title (`AccessibilityFocusState`; the
  port of `hooks/useRetryFocus.js`, 11 §2.16's target rule), never to
  nothing.
- **Signed out**: `\.isSignedOut` (11). §1.5 lists what each public page in
  this slice drops; the store refuses every mutation with no account
  (`noAccount`, 02), so a control the view forgot still writes nothing.
- **Naming people.** TrackerKit `PersonWords.person(_:)` (moderation's
  `personWords`: the name unless it is empty, starts with `@` or is
  `Someone`, else `@handle` (a leading `@` stripped first), else `this
  account`; file 06 declares it as `Moderation.personWords(_:)`) for menus,
  confirms and toasts; cards and rows use the display name, else
  `@handle`, else `Someone` / `An account` as each section says.
- **Online.** `SyncState.online` (file 11 §2.6). A NET action offline stays
  in reach and **says why it can't act** (architecture rule 8, spec §10.5):
  the web keeps it focusable with `aria-disabled` and puts the reason in a
  line beside it (announced) or a toast when pressed. Port: an enabled
  control drawn in its disabled look, the reason as `.accessibilityHint` and
  the visible line, and a press that posts the reason instead of acting.
  Where the web still disables a control outright with a visible line
  beside it (Edit profile's picture buttons and Import, §15.2), port that
  as it is: the line is the reason. Never a disabled control with no
  reason. "Needs a connection" is said only offline.
- **Units** (D-24, D-25; since `ddecb23`). Every figure this slice prints
  from a measured tracker, column or challenge template reads in the
  viewer's system: the account's `preferences.units`, else the device's
  region (07 `units.systemFromPreference`; on iOS 07's
  `Units.deviceSystem(locale:)` reads the Region setting through
  `IMPERIAL_REGIONS`, never `Locale.measurementSystem`: 07's C-158,
  §12.6). The web keeps a units registry current (`trackerStore.set()`
  calls 07's `units.setUnitsViewer`); Swift has none (07's C-156):
  every figure call takes `viewer:`, and these screens pass 02's
  `TrackerStore.unitsViewer`, an observed computed property, so a view
  re-renders when Units, the account or the region changes. A view never
  converts by hand, it calls 07's `figures` (`measuredFigure`,
  `figureUnit`) or the 06 helpers that wrap them (`Groups.challengeUnit`,
  `fmtFor`, …). A challenge's figures
  read through its **template**, a bare spec with no URI, so nobody ever
  reads a pin there; someone's tracker reads their pin only for them.
  Computation (ranks, gaps, bars, sums) stays on record numbers; only
  printing converts. Free-text units print as before.
- **Private parts** (D-26, D-28; since `ddecb23`). A form's private
  column and a workout's private route live in the owner's personal space
  (08). Nothing in this slice reads someone else's parts; your own screens
  here that depend on them take the store's `partsState` (02:
  `PartsState { read, reachable }`, the web's `usePartsState`): the
  challenge foot's main action (§7.7), Your data's hold (§12.9). A
  broadcast surface here (feed cards, the activity page, profile tiles,
  Discover) prints only public columns and only a public route (06
  `friendsFeed.rowWords`, `cardRoute`; `friendsProfile.trackerTile`).
- **An account change** (P9.1, D-29; since `2ac5180`; 03 §2.2a, 02
  C-127, 11 §2.1 and C-197). The web reloads into the other
  account, so every module here starts empty; iOS swaps the stores in
  process (a switch from the Accounts sheet or Welcome back, a sign-in
  that adds an account, a sign-out that carries on as the next one,
  §12.10). What this slice holds starts over with it, as on sign-out:
  - every view model here is rebuilt for the new DID: 11 §2.1 empties
    every tab's path and starts over (on Home, or the return address the
    sign-in's switch carries), so no screen of this slice outlives the
    account it was drawn for, and `RouteHints` are cleared;
  - `SocialCaches` is cleared and `AppViewTrust` reset (the next account
    hedges until its own first non-empty read), at their row of 02's
    account-change hub (02 §3.10, C-129, row 8: `leaving` with
    `.switched` or `.signedOut`), never by watching `store.did`;
  - `NotificationStore` (§4.2) reads `lastSeen` for the new DID and drops
    `items` (the web's `initNotifications(did)` keeps them, which only the
    reload makes safe); an answer for the account left is dropped;
  - the device keys kept per DID (`tracker-challenges-read-<did>`,
    `tracker-challenge-notes-<did>`, `tracker-notif-seen-<did>`) stay, as
    on the web, so switching back finds them;
  - `SupportModel` follows 24 §6.7 through its row of the hub (row 7: a
    different DID clears its token, `linkedElsewhere` and `server` at
    `arrived`, and `AppStoreSupport.refresh()` runs; a signed-out or
    forgotten DID's token goes at `leaving`);
  - an overlay this slice opened (the report sheet) closes with the others
    (11 §2.8 `closeAllOverlays()`), dropping any draft it kept for a
    sign-in (§3.2: cleared once closed), so a report drafted as one
    account is never restored or sent as the next (a sign-in from the
    sheet that comes back as another DID is such a change, 03
    `AuthSession.login`); a sheet a screen owns closes with its screen.
- **Now.** A minute clock (`MinuteClock`, the port of `useMinute`) drives
  "13 days left", "Yesterday 20:12", phase changes at midnight.

### 1.4 Components shared inside this slice

| Swift view | Web source | Used by |
|---|---|---|
| `FollowButton(did:, name:, size:, full:, variant:)` | `profile/FollowButton.jsx` | profile head, people lists, Find people, Bluesky card |
| `ModerationController` + `BlockConfirmSheet` | `profile/Moderation.jsx` | every screen that shows someone else's things |
| `ReportItems.item(target:, viewerDid:, label:, separated:)` | `moderation/items.jsx` | every More menu |
| `BlockWithUndo.block(person)` | `moderation/block.js` | confirm sheet, report sheet |
| `FriendCardView`, `FeedThreadView` | `friends/FriendCard.jsx`, `FeedThread.jsx` | Friends, activity, profile check-ins |
| `PublicTilesGrid` | `profile/PublicTiles.jsx` | profile Trackers, Discover |
| `PeoplePicker` | `groups/PeoplePicker.jsx` | New group, group Add people, New challenge, Invite sheet |
| `ChallengeIcon(challenge:, tracker:, size:)` | `groups/ChallengeIcon.jsx` | every challenge row and card |
| `SupporterBadge(size: .sm | .xs)` | `you/SupporterBadge.jsx` | cards, replies, profile, You, leaderboard |
| `BadgeIcon(id:, size: 24 | 34 | 44, locked:)`, `BadgeStack` | `you/BadgeIcon.jsx` | You, Achievements, Invites |
| `ChoiceSheet` | `settings/ChoiceSheet.jsx` | Settings rows |
| `ConfirmSheet(title:, message:, keep:, confirm:, busyLabel:, body:)` | every `ResponsiveSheet` confirm here | leave, delete, remove, sign out, leave guards |
| `ShareActions` (`copyLink`, `shareLink`, `inviteLink`, `profileLink`) | `friends/share.js` | Friends, profile, Invites |
| `ReadFailed(words:, offline:, retry:, busy:, alignment:)` | `friends/ReadFailed.jsx` | the feed over earlier cards, Find people, the thread, a challenge's standings, people count and notes, a group's page, the strip's and Groups' own-challenges line, notifications over earlier ones |
| `FeedSkeleton(label:)` | `friends/FeedSkeleton.jsx` | Friends' feed (`Loading check-ins`), a profile's Check-ins (`Loading their check-ins`) |
| `UnresolvedLink(status:, retry:, what:, action:)` | `friends/UnresolvedLink.jsx` | the challenge page, the activity page |
| `OwnUnknown(own:, label:)` + `StoreRetry` | `groups/OwnUnknown.jsx` | Friends' carousel and rail card, Groups' Your challenges; `StoreRetry` alone in the challenge page's foot |
| `LoadFailed(again:)` | `you/LoadFailed.jsx` | You's progress, Achievements |
| `NotLoadedNote(what:, again:)` | `settings/NotLoadedNote.jsx` | Your data, Agent access |
| `ChallengeLine(value:, now:)` | `groups/ChallengeLine.jsx` | Groups' rows, a group's page |
| `OlderPager` | `friends/useOlder.js` | Friends' feed, a profile's Check-ins |

**`ReadFailed`** (spec §10.5's "a read that fails where content shows, or
would"): one line in ink (never red) with the alert icon and the words,
then a text sm `Try again` (busy label `Loading again`, busy while `busy`).
Offline the Try again could only fail, so it isn't offered: the line shows
the `offline` words (when given) with the offline icon instead. It is a
polite status whose words are posted about 60 ms after it appears, so
VoiceOver hears it once (`AccessibilityNotification.Announcement`, the
visible text hidden from VoiceOver while it is a plain string). A Try again
that brings the content back takes the line away: focus then goes to the
screen's title (§1.3).

**`UnresolvedLink`** (a record permalink whose handle didn't resolve; the
words are the tracker page's, file 12's `MissingRecordView`): `.missing` → title
`No account has that handle`, message `The link may be mistyped, or the
handle may have changed.`, and the caller's `action` (a way on); `.offline`
→ `This {what} needs a connection` / `It opens once you’re back online.`;
`.failed` → `This {what} didn’t load` with the default line `The server
didn’t answer. Check the connection and try again.` and Try again →
`retry` (`what` is `challenge` or `check-in`). Announced (`live`).

**`OwnUnknown`** (your own challenges while the store can't say what they
are, `ownRecordsState` not `.known`): `.wait` → a `LoadingRegion` labelled
`label` (default `Loading your challenges`) with one skeleton row;
`.failed` → `ReadFailed` `Couldn’t load your challenges.` with Try again →
`StoreRetry` (the store's `refresh()`, busy from the press until it answers
and while `store.retrying`; a press while busy does nothing); `.offline` →
`Your challenges load when you’re back online.` (offline icon, no button).
While `.failed` or `.offline` it registers with 11's `LoadErrorCenter`, so
the app's failed-first-load toast stands aside (one fact, one place).

**`LoadFailed`** (in place of the level card when the store's first load
failed with nothing on this device, `store.status == .error`): `EmptyState`
(alert icon, announced) titled `Your trackers didn’t load`; online the
message `Your level and badges come from them. Check the connection and
try again.` and a secondary `Try again` (busy `Loading`); offline `Your
level and badges show once they load, when you’re back online.` and no
button. Its retry is the screen's `LoadRetry` (11 §2.16, the port of
`hooks/useLoadRetry.js`: registers with `LoadErrorCenter` while shown or
busy, stays busy through `store.retrying`, re-announces a second failure
by `attempt`, and moves focus on when the card goes), held by the screen
so it outlives the card.

**`NotLoadedNote`** (a settings sheet that makes a file from the account
while the first load failed): a status line with the alert icon, online
`Your trackers didn’t load, so there’s nothing to put in {what} yet.` and a
secondary sm `Try again` (busy `Loading`), offline `Your trackers didn’t
load. They load when you’re back online.` and no button. Re-announced on a
second failure. When the trackers land, focus goes to the sheet's primary
(Download).

**`OlderPager`** (port of `useOlder`): the cards Show older loads land
above the button, out of sight of where focus is, so once the page lands it
posts `{n} older check-in` / `{n} older check-ins` (n = cards added) as an
announcement, and when the last page takes the button away with focus on
nothing, moves focus to the first new card's first control. The
announcement sits outside the button so it survives the button going.

`ConfirmSheet` is a `SheetScaffold` with a content-sized detent: title,
message (the web's `description`), an optional body (a checkbox), and the
foot "keep" secondary on the left and the confirming primary `full` on the
right. Use it, not `.confirmationDialog`, for every confirm in this slice:
the copy is long, several carry a control in the body, and the look is
D14's sheet. VoiceOver focus starts on the title. Neither button counts until
it has been up for `AskedAgain.reading` (0.6 s), so the end of the double tap
that opened it answers nothing; the × and Esc always do (00 C-275). A step that
takes another's place in a sheet and asks something is a `ConfirmSheet` too.

**Share and copy** (`ShareActions`, port of `friends/share.js`):

- `inviteLink(session)` = `AppLinks.buildAppLink(ref: handle ?? did)`:
  `https://ethogram.app/?ref=dame.is` (web P19.5, 2027-01-01);
  `profileLink(person)` = the profile's own address,
  `AppLinks.buildAppLink(ref: nil, path: Paths.profilePath(handle ?? did))`:
  `https://ethogram.app/profile/dame.is`, no `/s` and no referral code (web
  D-44, 2027-01-01: that address has a card of its own, with the trackers).
- iOS always has a share sheet, so `canShare()` is true: present
  `ShareLink(item: url, subject: Text(title), message: Text(text))` (or a
  `UIActivityViewController` when it must be triggered from a menu item). A
  cancelled share says nothing.
- `copyLink(url, what = "Link")`: `UIPasteboard.general.url = url`, then
  toast `{what} copied` (success, 3 s); a failure toasts `Couldn’t copy the
  link` (error, 3 s). Fire `.sensoryFeedback(.success)`. (`copyText`, the
  web's clipboard fallback chain, has no port: the pasteboard is enough.)
- `ref` is `session.handle`, else `session.did` (the web uses `||`, so an
  empty handle falls through to the DID); `handle ?? did` likewise treats an
  empty string as missing.

**Web exports in this slice and their Swift homes** (so none is missed):
`share.js` `inviteLink`/`profileLink`/`copyLink`/`shareLink`/`canShare` →
`ShareActions` (`copyText` has no port); `trackToo.js#trackThisToo` →
`TrackThisToo.copy`; `GroupsStrip.jsx` `GroupsCarousel`/`GroupsCard`/
`FeaturedChallenge` → `GroupsCarousel`/`GroupsRailCard`/
`FeaturedChallengeCard`; `Discover.jsx#DISCOVER_DEFAULTS` (`{ search: "",
kind: "all", sort: "popular" }`) → the initial `DiscoverModel` filters held
by `FriendsView`; `FriendCard.jsx` `personName`/`ownEntryOf`/`cardPath`
(the lead's activity path) → `FriendCardView` helpers; `FeedThread.jsx#replyRows`
→ `ThreadModel`; `Notifications.jsx#useMarkNotificationsRead` → the on-appear
task of §4.2; `moderation/items.jsx` `canReport`/`reportItem` →
`ReportItems`; `moderation/block.js` `blockLine`/`blockWithUndo` →
`BlockWords.line`/`BlockWithUndo.block`; `profile/Moderation.jsx#useModeration`
→ `ModerationController`; `profile/PublicTiles.jsx` `PublicTile`/default →
`PublicTilesGrid`; `settings/ReferralSheet.jsx` `ReferralPrompt`/default →
`ReferralPromptCard`/`ReferralSheet`; `you/BadgeIcon.jsx` `BadgeIcon`/
`BadgeStack`; `friends/ReadFailed.jsx` → `ReadFailed`;
`friends/FeedSkeleton.jsx` → `FeedSkeleton`; `friends/UnresolvedLink.jsx`
`unresolved`/default → `UnresolvedLink` (`unresolved(status)` is
`status ∈ { missing, offline, failed }`); `friends/useOlder.js` →
`OlderPager`; `friends/trackToo.js#TRACK_TOO_WAITS` → `TrackThisToo.waits`;
`groups/OwnUnknown.jsx` `OWN_FAILED`/`OWN_OFFLINE`/`useStoreRetry`/default
→ `OwnUnknown`/`StoreRetry`; `groups/ChallengeLine.jsx` → `ChallengeLine`;
`you/LoadFailed.jsx` → `LoadFailed`; `settings/NotLoadedNote.jsx` →
`NotLoadedNote`; `settings/AgentSheet.jsx` → `AgentSheet`.

### 1.5 Signed out: the public pages in this slice (D-22)

Signed out (`\.isSignedOut`, 11), a shared link to someone's profile (its
tabs and people lists), a challenge or a check-in renders read only under
11's `PublicBar`: what the owner's PDS and the public AppView hold, as
honest about a dark, failed or offline AppView as signed in. Nothing writes,
and nothing links to a page that isn't public (names, standings and invited
rows and the people lists lead to profiles, counts to the people lists, a
phone card's Replies to the check-in's page). On iOS these pages are
reached only by a link the app receives (universal links, I-7), so they are
built after the signed-in screens (README A5.16). What each drops (the
detail is in each section):

| Page | Drops | Keeps | Back (port of `nav.js#usePublicBack`, 11) |
|---|---|---|---|
| Profile (§5) | Follow (head and people lists), Report, Block, Invite to a challenge, Track this too and every tile menu, the cards' More and gate line | the head, counts (to the lists), Share (moved up beside More), More with only `Open on Bluesky`, the tabs, the cards read only | the root of a shared link: pushed it pops; cold on a phone `What is Ethogram?` (a text link to the landing, no chevron, carrying the page so the landing's Sign in returns here; natively 11's leading toolbar text button that pushes the landing with `from`); on iPad none (the bar's brand goes there) |
| People lists (§5.8) | every row's Follow | the rows | back to the profile (a public page), as signed in |
| Challenge (§7) | Share (it posts), More, the foot (Invite, Join, the main action), the note field and `Join it to add a note.`, each note's More, every sheet | the band, Standings, Invited and the invite-only line, the notes | the root, as a profile; a challenge that can't be shown, and an unresolved handle, offer `What is Ethogram?` in the card unless the back slot already is that link |
| Check-in (§2.8) | Like (a figure), the reply field, the privacy sentence, More on the card and on every reply | the card, its replies, `No replies yet.` once the AppView is proven live | the owner's profile, labelled `Profile` (the web replaces the page with it, then the visit's first page; natively 11 builds the stack `[profile, check-in]`, the back title `Profile`); an unresolved handle has no owner: `What is Ethogram?` in the card, as above |

Likes and replies are figures, not buttons (file 10's `FeedCard` read-only
counts, read "4 likes", "2 replies"; nothing while unknown or 0). A
profile's tabs switch in place, never pushing (the web's tabs replace the
address so Back never steps through them; on iOS the tab is view state
already, §5.3). The navigation title is the page's `h1` words (the web
also titles the browser tab `{h1} · Ethogram`; `document.title` has no
port). The app never reads `session`, `did` or `signin` from a link it
receives (03; C-15).

---
## 2. Friends (`screens/friends/Friends.jsx`; D11 phone, DD5 iPad)

### 2.1 Entry and purpose

The Friends tab root (`/friends`; `/feed` and `/feed/*` redirect here).
Friends' check-ins, your groups and challenges, and people to find. The
scope (Following | All | Discover) is remembered per device: UserDefaults
`tracker-friends-scope`, default `following`, an unknown stored value reads
as `following`. Discover's search, kind and sort are held by the screen
(not persisted) so they survive a switch to Following and back.

### 2.2 Phone layout (D11), top to bottom

1. **Header** (`TabRootHeader`, file 11 §2.4): title `Friends` (34 pt) and
   two 44 pt round `fill` icon buttons on the right:
   - **Find people** (search glyph). Label `Find people`;
     `.accessibilityValue` "Expanded"/"Collapsed". Tap toggles the search row
     (§2.9). It is not `.searchable`: the tab root hides the navigation bar,
     and D11 draws the button in the header.
   - **Invite** menu (`InviteMenu`, invite glyph): a `MoreMenu` labelled
     `Invite someone from Bluesky` with two items: `Copy invite link` (share
     glyph) → `copyLink(inviteLink, "Invite link")`; `Share invite link`
     (invite glyph) → share sheet with url, title `Track with me`, text
     `Track habits and goals with me.` (copy fallback `Invite link`).
2. The sync pill line (zero height while synced).
3. **The search row** (only while open, 12 pt under the title): the people
   search field (§2.9) and a `Cancel` text button beside it (centred on the
   52 pt field, 4 pt down). Opening focuses the field (`@FocusState`; the tap
   is the deliberate act, so the keyboard comes up). Cancel, or Esc on an
   empty field, closes it and returns focus to the Find people button.
4. **Filter** 16 pt under the title: `Segmented(kind: .filter)` labelled
   `Show` (not "check-ins from": Discover shows trackers), items
   `Following`, `All`, `Discover`, stretched to
   the width. Filter semantics: each segment is a toggle button with
   `.isSelected` on the current one (not a tab control), per spec §5.
5. **Groups and challenges** (§2.4): the carousel.
6. **The body** 14 pt under the carousel: the feed for Following and All
   (§2.5), Discover for Discover (§2.10). A scope switch starts its own
   first read (the web keys the feed by scope: give the feed view
   `.id(scope)`).

The page scrolls as one `ScrollView` with `.refreshable` (§2.5). Pull to
refresh replaces the web's touch-drawn strip and its words (`Pull to
refresh`, `Release to refresh`, `Refreshing`): the system control says
them. Post `Refreshing check-ins` as an announcement when a refresh starts.

### 2.3 iPad layout (DD5)

`PageColumns` (file 11 §2.4): main column `flex 999 1 560` and a rail
(300–340 pt) labelled `Groups, challenges and people` (named for all it
holds, not the first card's heading: that card is a section of its own);
padding top 32, bottom 48.

- **Main column** (gap 14): a header row, the title `Friends` (display 800,
  40–44 pt, tight tracking) filling, then the tools (max 380 pt): the people
  search field as a floating combobox (§2.9) with the `/` key hint, and the
  Invite menu in its `outline` variant. Then the filter (natural width,
  leading), then the body. Feed cards use the iPad `FeedCard` layout, and a
  card's replies open **inline under it** (§2.7).
- **Rail**: `GroupsRailCard` (§2.4), `FeaturedChallengeCard` (§2.4),
  `BlueskySuggestionsCard` (§2.11), stacked.
- Hardware keyboard: `/` focuses the search field (only when shortcuts are
  on, `CheckinDevice.keyboardShortcuts`, and no text field has focus; phone
  width opens the search row instead).

### 2.4 Groups and challenges (`GroupsStrip.jsx`, `useFriendsGroups`, `useFeaturedChallenge`)

**Model** (`FriendsGroupsModel`, port of `useFriendsGroups(now)`):

- `entries`: TrackerKit `FriendsGroups.challengeEntries(challenges:,
  participations:, now:)` over the store's `challenges` plus the challenges
  you joined that live in someone else's repo (read publicly off their
  PDSes, `useHomeChallenges`: one `getRecordFromPds` per URI, cached for the
  session, a space URI is skipped, a failed read is tried again next
  visit). Ordered: running ones ending soonest, then upcoming starting
  soonest, then ones that ended in the last 7 days (`ENDED_KEEP_DAYS`).
  Each entry `{ uri, challenge, joined, participation, space, lifecycle,
  when, kind, name }` where `kind` is `Group challenge` in a space, else
  `Challenge`, `name` the record's name else `Challenge`, and `when` is
  `Starts in 2 days` / `13 days left` / `Ends today` / `Ended`. Recompute
  when the hour changes. `lifecycle` and `when` are Groups' own
  (`Groups.phaseOf`, `Groups.whenWords`: the reader's calendar days, so also
  `Starts tomorrow`), and the strip, Groups' row, Home's card and the
  challenge's page say the same all day. An
  ended challenge stays while `now − (endDate's date part at local
  23:59:59) ≤ 7 days`; ties sort by end/start instant then name
  (`localeCompare`).
- `groups`: only when spaces are supported (`spaceStore.supported`): each
  group space `{ uri, mine, name, members }`, `name` from its descriptor
  (`loadSpaceLabel`, read once) else `A private group`; `members` a count
  read once for a group you own (`loadMembers`), else nil: the strip asks for
  no one else's list (`useFriendsGroups.js`), though the group's own page and
  Private spaces read the one it publishes. An Atmosphere Group's tracker space
  is one of these spaces, and shows as the group (00 C-294): `name` and
  `avatarCid` from its profile (`SpaceStore.groupName`, §6.2; else `A group`),
  `members` how many are in it by its own list, `did`, and `ref` (its handle,
  else its DID), which opens its page (§6.10). Nothing is asked of its space.
- `featured`: the next upcoming challenge of yours you haven't joined, else
  the soonest public one from the AppView you could join
  (`challengeService.loadOpenChallenges(exclude: entries' URIs, blocked:,
  viewerDid:, limit: 3, now: storeClock.now())`, AV; 00 §3.8's
  environment clock, C-31), with `people` (how many are in) and
  `including` (the first name of the first person you follow who is in it,
  `challengeService.firstFollowedIn` then `getProfiles`, `firstName`: the
  display name's first word, else `@handle`). Nil while dark: never sample
  data. Nil, and the discovery read not made (`enabled: false`), until
  `ownRecordsState` is `.known`: until then `exclude` would leave yours in,
  and the card would offer Join on a challenge you are in.
- `own`: `ownRecordsState` (§1.3), for the empty states below: an empty
  `entries` means none only once it is `.known`.

**Each challenge's figure** (shared rule with Groups' rows and the
challenge page: `ChallengeBoardModel`, port of `useChallengeBoard`, §7.3):
only when joined; while the board is still being read, a skeleton (72×28,
radius 8, hidden from VoiceOver) rather than your own figure that turns
into a rank a moment later; then `Groups.standingFor(v:, status:,
board: ranked.count > 1 ? ranked : nil, entries:, now:)` (06; the web's
`GroupsStrip.jsx` imports it from `groups.js`) → `{ strong, rest
}` ("3rd" "of 6", "17" "of 18 days", "47.6" "km"; since `ddecb23` a
measured template in the viewer's units, "29.58" "of 62.14 mi", a workout
count "5" "of 12 runs", §6.4, §20.2); nil prints nothing, as it is for a
challenge that stopped counting your tracker (§7.6).

**Each challenge's colour**: `Groups.challengeColor(challenge, colorTracker)`
where `colorTracker` is the tracker you count it with, else the first of
yours that could count (`compatibleTrackers`), else a stable pick from its
URI. **Its icon**: `ChallengeIcon` (§6.9).

**Phone: `GroupsCarousel` (D11).**

- Head row: `Groups and challenges` (section heading, display 19/24 at
  800, header trait) at the 22 pt title inset, and `See all` (13 pt 700,
  44 pt target) at the right 12 pt from the edge → `.groups`. Its
  accessibility label is `See all groups and challenges` (the visible words
  first, no comma).
- With nothing and `own != .known`: `OwnUnknown(own)` (§1.4) in the
  carousel's place (a row's shape, or `Couldn’t load your challenges.` with
  Try again, or offline `Your challenges load when you’re back online.`).
- With nothing (`own == .known`): one card-variant `ListRow` (as a link)
  titled `Start a challenge`, subtitle `Run it with friends, in public or
  in a private group` → New challenge cover.
- Otherwise a horizontal `ScrollView` full bleed (content inset 16, spacing
  10, `.scrollTargetBehavior(.viewAligned)`, `.scrollIndicators(.hidden)`,
  `.scrollEdges(.horizontal)`: each side fades 24 pt while more cards are
  hidden there, 10 §6.5; #176's `useScrollEdges('x')` on the row; 5 pt
  of vertical padding inside it, as the web's, keeps the cards' ring
  shadow inside the masked frame), challenges first, then groups. Each card 169×108 pt, padding 12/14, radius
  `--r-choice`, the whole card one link:
  - **Challenge card**: background the label's solid with on-solid text
    and the solid ring shadow. Kicker (micro, 700, one line, truncated):
    `{Group | Challenge} · {when}` (a space challenge says `Group`, e.g.
    `Challenge · 13 days left`). Name (row-sm 800, two lines max). Figure at
    the foot (display 26/28 at 800): `{strong}` then `{rest}` at secondary
    size 700 ("3rd of 6"). Tap → `.challenge(uri:)`.
  - **Group card**: `fill` background. Kicker: a 12 pt lock glyph and
    `Private group` in `ink3`. Name. Members at the foot (caption 600
    `ink3`): `4 members` / `1 member` (TrackerKit `membersText`, empty when
    unknown). Tap → the group's page `.group(uri:)` (the web now links
    there too, `nav.js#groupPagePath`; §19.1 item 6). An Atmosphere Group's
    (C-294): the kicker `Group`, no lock, its picture (32 pt) at the foot's
    end, and its page by `ref`.
  - Accessibility: each card one element, label `"{kicker}, {name}, {figure}"`;
    the group card `"{Private group | Group}, {name}, {members}"`.
  - The cards are all as tall as the tallest, so a name on two lines beside a
    larger text size leaves no short one.
- Under the cards, when any group or any space challenge shows: the space
  note, `PrivacyNote(kind: .space(notEncrypted: SPACE_COPY.notEncrypted))`
  with `Private groups and their standings are in a private space.`, or, when
  all of them are Atmosphere Groups', their page's `Only the group’s members can
  open what’s in it.` (`FriendsGroupsModel.spaceNote`).

**iPad: `GroupsRailCard` (DD5).** A `Card` titled `Groups and challenges`
with the action `See all` (→ `.groups`), padding "list".

- Empty and `own != .known`: `OwnUnknown(own)`, as the carousel.
- Empty: `No groups or challenges yet.` then an inline link `Start a
  challenge` (→ New challenge).
- Otherwise a list labelled `Groups and challenges`: a challenge row
  (`ListRow`: title the name, subtitle `Group challenge` for a space one,
  leading `RowIcon(size: 32, color:)` holding `ChallengeIcon(size: 18)`,
  value: skeleton 56×14 while loading, else **strong** then `rest`
  ("**17** of 18 days"; the web's `fig.compact || fig.small` never finds a
  `compact`, because the figure is built from `standingFor`'s `{ strong,
  rest }` as `{ big, small }`; `compact: "in a row"` belongs to the unused
  `FriendsGroups.challengeFigure`), no chevron, links to
  the challenge); a group row (title the name, subtitle `Private group`,
  leading neutral `RowIcon` with a 16 pt lock, value the members text, links
  to the group page; an Atmosphere Group's says `Group` and wears its picture).
- The same space note under the list.

**iPad: `FeaturedChallengeCard` (DD5).** Only when `featured` is non-nil. A
tint `Card` in the challenge's colour, a section labelled by its title:
kicker `FriendsGroups.featuredKicker(entry)` (`Public challenge · starts
Sunday 1 November`, `Group challenge · …`, `Challenge`; the date in the
reader's locale), the name as an `h2` (display 22, 800), the line
`featuredLine(entry)` (`214 people in, including Jonas`, `1 person in`, else
the challenge's description, else nothing), and a `label`-variant `Join`
button (sm) in the colour → `openChallenge(uri, join: true, value:)` (the
challenge page opens its join sheet once).

### 2.5 The feed (`Feed`, `useFriendsFeed`, `useFeed`)

**Model** (`FriendsFeedModel(scope:)`, port of `useFriendsFeed`; `scope` is
`following` or `all`):

- **Reads** (AV): `feedService.loadFollowingFeed(did:, followees: your
  follows' subjects, blockedDids:, limit: 40, before:)` or
  `loadGlobalFeed(viewerDid:, blockedDids:, limit: 40, before:)`, both with
  an `onError` so a failed read is `failed`, not empty, and both with
  `localOutgoing: ownRecordsState == .known` (§1.3). Paged by
  `indexedAt`: `hasMore` when a page is full (40); `loadMore()` reads before
  the last item's `indexedAt` and drops items already held (by `id`). An
  older page that didn't come back sets `moreFailed` and keeps `hasMore`,
  so the same button asks for it again; a new first read clears it. The
  read key includes your local follows (Following) and blocks, so a fresh
  follow or block counts at once. An answer for a scope you have left is
  dropped. A refresh that fails keeps what was shown. Coming back online
  after a first page that failed reads it again by itself. `settled` is
  false until the scope's first read comes back; until then the feed shows
  its skeleton, never your own cards alone.
- **Your own items in All** (OFF): TrackerKit `FeedItem.myFeedItems(trackers
  not in a space, entriesByTracker, did:, handle:)` filtered to entries, a
  URI built for optimistic entries (`buildAtUri(did, entry, rkey)`),
  decorated with your name (`effectiveProfile(profile, session).displayName
  ?? handle`), avatar and `decorateOwnItem(item, tracker,
  getDefaultEngagement())`. Windowed to the AppView's pages (no gap between
  them), else the last 7 days (`OWN_DAYS`); "Show older" reaches back 7 days
  more at a time when the AppView has no more. Merged with
  `FriendsFeed.mergeOwnItems(app, own)` (dedupe by URI, your words win, the
  AppView's counts win). Exclude off-profile entries from All (data-map
  §6.9 note: `myFeedItems` without `includeUnlisted`).
- **Other people's items**: blocked actors dropped (the service drops them;
  the local block set drops a block not yet indexed), each decorated with
  `decorateAppItem` (a counter's daily target → "Water 8 of 8", rating
  words).
- **Grouping into cards**: `FriendsFeed.clusterItems(items, occurrenceOf:,
  leads:)`: one card per person per check-in occurrence, else per person per
  sitting, each entry within 15 minutes of the one before on one day (web
  D-59; 06 §2.3). `occurrenceOf`: your own
  from `occurrenceIndex(store.checkinRecords, store.checkins)`; anyone
  else's from their PDS (`AuthorOccurrences`, port of
  `useFriendsOccurrences`: for up to 30 authors, `resolvePdsEndpoint`, list
  their `…checkins` singleton (limit 1, `self`), then per check-in id
  (max 8) one page of 40 occurrences starting at `"{id}-{day after their
  newest card}"` and running back (`occurrenceCursor`, `pageFor`); cached
  per author with the day it reaches; re-read when a newer day appears; a
  failure leaves the card grouped by time). The leads already shown are
  kept (`leads` set held by the model for the visit), so Show older and a
  refresh never move a card's like target or open thread.
- **Cards shown**: only those whose `cardWords(card, now).shown` is true (a
  card holding only a recorded "No" is left out).
- **Gate per card**: `cardGate(card, viewerDid:, follows: store.isFollowing,
  edge:, own: ownRecordsState)`; when a card's mode needs the owner→viewer
  edge (`following`, `mutuals`), read it once per owner
  (`feedService.loadRelationship`, cached in `SocialCaches`, an unknown edge
  denies and is asked again next visit). With `own != .known` a mode that
  needs your follow of the owner (`followers`, `mutuals`) and doesn't find it
  says why it waits rather than that you don't follow them
  (`Engagement.followsUnknown`, `[OwnRecordsState: String]`: `.failed` `Likes and replies wait for who
  you follow, which couldn’t be loaded.`, `.offline` `Likes and replies
  wait for who you follow, which loads when you’re back online.`, `.wait`
  no words), unless a `mutuals` edge already answered no. With no viewer
  (signed out) nothing is allowed and nothing is said. Vectors in §20.1.
- Outputs: `cards`, `settled`, `failed`, `refreshing` (settled and a first
  page reading again: Try again, pull to refresh), `loadingMore`, `hasMore`,
  `moreFailed`, `moreNeedsNet` (settled, configured and the AppView has
  more: the next older page is the AppView's; otherwise it is your own,
  which reads offline), `configured` (`AppViewTrust.configured`), `live`,
  `followingCount` (configured: the Following read's count; dark:
  `follows.count`), `ownOnly` (All, settled, not failed, and dark or the
  AppView returned nothing), `online`, `refresh()`, `loadMore()`. Any read
  with items calls `AppViewTrust.markLive()`.
- **Refresh** on pull, and when the app comes back to the foreground after 2
  minutes or more away (`AWAY_MS`; `scenePhase` `.background` → `.active`),
  so a feed left open isn't stale and there is a way to refresh with no
  gesture (WCAG 2.5.1).

**Layout** (a section labelled `Check-ins`, a hidden header; cards 10 pt
apart on phone, 14 on iPad, in a `LazyVStack`):

1. A note above the cards (caption 600 `dim`, at the 22 pt inset):
   - `ownOnly` with cards: configured → `Only your own check-ins show here
     so far.`; dark → `Only your own public check-ins show here until the
     social feed comes online.`
   - `failed` with cards: `ReadFailed` `Couldn’t load other people’s
     check-ins.` with Try again (→ `refresh()`, busy while `refreshing`);
     offline its words are `You’re offline. These are from earlier.` with
     the offline icon and no button.
2. Not settled: `FeedSkeleton` (§1.4): two card shapes (a 40 pt circle, a
   45% × 14 and a 30% × 12 line, three chips 96/80/72 × 32 radius 12), in a
   `LoadingRegion` labelled `Loading check-ins`.
3. Cards: `FriendCardView` (§2.6), heading level 3; on iPad each card holds
   its own expanded state and remembers the reply count its inline thread
   showed (`threadCount`).
4. No cards: `FeedEmptyState` (below).
5. `hasMore` and cards, centred: first a status line (always there, empty
   while there is nothing to say): `moreFailed` online → alert icon and
   `Couldn’t load older check-ins.`; offline with `moreNeedsNet` → offline
   icon and `Older check-ins need a connection.`. Then a secondary sm
   button: `Try again` when `moreFailed` and online, else `Show older`;
   busy label `Loading older check-ins`. Offline with `moreNeedsNet` it
   stays in reach in its disabled look, its hint the line's words, and a
   press does nothing. `OlderPager` (§1.4) announces `{n} older check-ins`
   when a page lands.

**`FeedEmptyState`** (`FeedEmpty`), first branch that applies:

| Condition | Icon | Title | Message | Action / extra |
|---|---|---|---|---|
| offline | offline | `You’re offline` (live) | `Friends’ check-ins load when you’re back online.` | none |
| `failed` | alert | `Couldn’t load check-ins` (live) | `The social feed didn’t answer just now.` | `Try again` (secondary sm, busy `Loading again` while `refreshing`) → refresh; when it brings cards, focus to the title (§1.3) |
| not configured, `followingCount > 0` | people | `Friends’ check-ins are coming online` | `You follow {n} {person|people}. Their public check-ins will show here once the social feed is switched on.` | `Find people` (secondary sm, search glyph) |
| not configured, Following and you follow nobody | people | `Friends’ check-ins are coming online` | `Find people to follow now. Their public check-ins will show here once the social feed is switched on.` | then `FindPeopleSection` (§2.9) |
| not configured, All, you follow nobody | people | `Friends’ check-ins are coming online` | the same `Find people to follow now. …` | `Find people` |
| Following and you follow nobody | people | `You don’t follow anyone yet` | `Find people by name or handle, or see everyone’s check-ins in All.` | then `FindPeopleSection` |
| otherwise, `live` | people | `Nothing here yet` | Following: `The people you follow haven’t shared a check-in lately.`; All: `No one has shared a public check-in lately.` | none |
| otherwise, not live | people | `Nothing here yet` | `Check-ins show here once people share them. The social feed may still be coming online.` | none |

`Find people` opens the phone search row (iPad: focuses the header field).
(`people(n)`: `1 person`, `{n} people`.)

### 2.6 One card (`FriendCardView`, port of `FriendCard.jsx`)

Built on the DesignSystem `FeedCard` (file 10 §9.10). Inputs: the card,
`viewerDid`, `now`, layout, heading level, thread mode (`.link` phone feed,
`.toggle` iPad feed, `.open` activity page), expanded, the remembered
`threadCount`, `countsReady` (activity page), `onDeleted`, and
`metaInHeading` (a profile's Check-ins, where every card is the same
person's: the card's heading and name also carry the meta line, read
"Mira Okafor · Evening check-in · 20:12", so moving by heading tells the
cards apart).

- **Name**: `card.actorName`, else `@{actorHandle}`, else `Someone`
  (`personName`). The name (and avatar) opens their profile with the hint
  `{ handle, displayName, avatar }`; your own opens the You tab.
- **Supporter badge** beside the name (`SupporterBadge(size: .xs)`): when
  the card's `actorSupporter` is true (and prime the cache with it); when the
  card came with no flag (a cold read, your own entries) ask the supporter
  cache once for that person; a `false` from the feed is not proof (the
  feed's own failed read turns into `false`), so it is never primed and the
  cache's earlier yes still shows.
- **Meta** (`cardWords.meta`): `Evening check-in · 20:12`, `Run · 20:12`
  (one tracker, no occurrence) or `20:12`; the time is `whenWords`: `20:12`
  today, `Yesterday 20:12`, `Sat 20:12` within the week, else `12 Oct
  20:12` (with the year when it differs). 24-hour, as the artboards; see
  open question 4 on locale.
- **Chips** (`cardWords.chips`, one per tracker in logged order, a
  tracker's timed sessions summed): `Run 8.4 km`, `Water 8 of 8`,
  `Meditate`, `Reading 40m`, a rating's word (`Good`), a list's choice; on
  the tracker's tint (`labelOf(color) ?? grey`). List labelled `Logged`.
  A measured amount reads in the viewer's units (§1.3; 06
  `friendsFeed.itemReading`): Mira's 5.23 km run is `Run 3.25 mi` to a
  reader on imperial, `Run 5.23 km` on metric; her pin reads only for her
  (`check-friends`). A workout's chip stays its name.
- **Notes** (`cardWords.notes`): each attached to its tracker, prefix `On`
  + tracker name in the label's ink ("On Run Canal loop, finally dry."); a
  list's `{title} · {note}`; a dataset row's words (`Squat · 5 × 5 · 80 kg`;
  a measured column in the viewer's units, `Squat · 5 × 5 · 176.4 lb`),
  **public columns only**: a card is a broadcast surface, so a column off
  your profile or in a private space is simply absent, with no sentence of
  its own, whatever the item holds (06 `friendsFeed.rowWords` over 08
  `fieldPrivacy.fieldOnBroadcast`; D-26). A workout's note is its row in
  its sport's words from its public columns (09 `workout.rowFigure`: `10.2
  km · 52:10 · 5:07 /km`, a pace only when distance and moving time are
  both public), then the note.
- **Route** (P8.6, D-28; new at `ddecb23`): when an item on the card
  carries a public route (`cardWords.route`, 06 `friendsFeed.cardRoute`:
  the lead first, then the newest item that has one; an item in a space
  never draws one; the item's `route` is only ever a public route's
  polyline, 03's `enrichEntries` reading it through 08
  `fieldPrivacy.broadcastRoute`, and your own items from the store through
  06's `FeedItem.myFeedItems`, which reads the same way: a route shows
  only while its tracker's routes are Public now, so one whose tracker's
  routes went private or off since draws no more, your own included, and
  a part's route never does; `check-friends`, "routes: your own items
  (All, Activity) carry a public route only, never a part's"), the card
  draws it after the notes and
  before the actions, in `FeedCard`'s `media` slot (10's FeedCard, the
  web's new `media` prop): 12's `RouteFigureView(polyline:, color:
  route.color, label: route.label, size: .md, tone: .surface)`, a line in
  the item's tracker colour, no map, nothing fetched. Its name is
  `Route of the run today, 10.2 km` (`Route of the run yesterday, …`, `on
  Thursday`, `on 2 Oct`; 09 `workout.routeLabel` over `routeDayWords`),
  the distance only from a public distance column (else `Route of the run
  today`) (`check-friends`, "routes: a card draws the first routed item").
  A private route never draws here, yours included. A card with no routed
  item is exactly as before. The same card draws it on the activity page
  and a profile's Check-ins.
- **Answerable**: the lead has a URI, isn't a running clock (`live`) and
  isn't a project step. Only an answerable, allowed card shows Like and
  Replies. The gate (`allowed`, `reason`) is the card's `gate`, or, while a
  thread is open and ready, the thread's own (so the buttons agree with the
  thread under them).
- **Like**: `FriendsFeed.cardFigures(card, likes:, known: AppViewTrust.live,
  likesKnown: ownRecordsState == .known, unliked: SocialCaches.unliked,
  thread:, needThread:, countsReady:, threadCount:)` gives `liked`,
  `likedUris`, `likes`, `replies`; a figure prints only above 0 and only
  when known (a 0 is no figure; the buttons stay, named `Like` and
  `Replies`). Until the store has read your likes (`likesKnown` false: a
  failed first load holds none) the AppView's `likedByMe` stands for yours,
  unless `unliked` holds that URI (`Engagement.likeCountWithLocal(item,
  likes, uri, known:, unliked:)`; vectors in §20.1); while the open thread
  has landed, its own word on your like of the lead counts too. The
  thread's figures are trusted only once its read landed, was made online
  and didn't fail (`!failed && readOnline`); one made online stands while
  the device is offline afterwards. Toggle: not allowed → toast the reason
  (or `Responses are limited here.`, info); liked → `unlike(uri)` (§1.3:
  remembered in `unliked`, then `unlikeSubject`) for every liked entry on
  the card; else `likeSubject({ subjectUri: lead.uri, subjectDid:
  actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })` (OFF, a light
  haptic from the store). Pressed state: filled brick heart.
- **Replies**: `.link` (phone) → `openActivity(lead.uri, card:)` (the hint
  carries the lead and all the card's items; the web made it a real link so
  a new tab works, which has no iOS meaning: a `NavigationLink(value:)`);
  `.toggle` (iPad) → expand or collapse the inline thread
  (Expanded/Collapsed value); `.open` → focus the reply field.
- **Gate note**: answerable, not allowed and a reason → a caption 600 `dim`
  line in place of the buttons (`Only followers can respond here.`, `Only
  people the owner follows can respond here.`, `Only mutuals can respond
  here.`, `Responses are turned off here.`, `Likes and replies aren’t
  available in a private space yet.`, and while your follows aren't known
  `Engagement.followsUnknown`'s two sentences, §2.5). Signed out there is
  no gate note.
- **Thread**: `.open` always shows `FeedThreadView` under the card; `.toggle`
  shows it when expanded and answerable and allowed (otherwise the gate
  note); `.link` shows the gate note only.
- **More menu on your own card** (each of your entries on it, the lead
  first, resolved from the store with `ownEntryOf`: not a step, not live,
  not in a space, entry found by URI or rkey):
  - one visibility item per entry: public → `Take {who} off your profile`
    (eye-slash) else `Make {who} public` (globe), where `who` is `it` on a
    single-entry card, else the entry's short name (`entryNames`: "Run",
    "Run 8.4 km" when two share a name, "Strength: Squat", "Garden log
    (2)"). It calls `setEntryVisibility(tracker, entry, .unlisted |
    .public)` (OFF) and on success (`ok`) toasts (info, 4 s) `{long name}
    is public: on your profile and in friends’ feeds.` or `{long name} is
    off your profile. It can still be looked up.` An entry shows on the
    profile only while its tracker is public and it is itself (its own
    `visibility`, else the tracker's): `FeedItem.entryOnProfile` (web D-38).
    One whose tracker is off your profile has no visibility item: only the
    tracker's setting can bring it back (`OwnEntry.trackerIsOff`,
    `FriendCard.choosable`). The page the feed already held of that tracker
    goes at once too, as does a deleted tracker's (`FriendsFeedModel.goneFromProfile`):
    the app keeps the tab where the web reads the feed again on the way back.
    (The web since 2027-01-01, not carried, 00's I-154: the row of one
    entry deleted here or taken off your profile goes at once too,
    `feedItem.js#ownRowGone`; its card closes up; and the off-your-profile
    toast carries `Undo`.)
    When that leaves no card of a full page (a "No" is none, and one of yours from
    this device doesn't count), the page before it is read, and the feed keeps its
    loading shape until it is here. When it doesn't come, the feed says so with Try
    again, as for a first page, or Show older does under a card of yours; and it
    asks again, Try again busy, on the way back to the page or online.
  - then one `Delete {long name}` per entry (xmark; a separator before the
    first when a visibility item is above it; `role: .destructive`). It runs TrackerKit `EntryActions.delete
    (tracker, entry, actions:, confirm:)`: number → `clearDay`, time →
    `deleteTimeEntry`, list → `deleteListEntry`, dataset → `deleteRow`, game
    → `deleteGameSession`; toast `Entry deleted` (6 s) with `Undo` →
    `restoreEntry(tracker, entry)`; an entry with photos has no Undo, toasts
    `Entry and its photo deleted` / `Entry and its {n} photos deleted`
    (info, default length), and **asks first** (the web's card now passes a
    `confirm` to `deleteEntry`, the PDS letting go of the photos with the
    record; §19.1 item 2): file 12's `DeletePhotosSheet` with the item `{
    title: entry.title ?? "", photos: Journal.photosOf(entry) }`, so the
    words match History and the journal (`Journal.deleteEntryWords(item)`):
    title `Delete “{title}”?` (else `Delete this entry?`), text `Its photo
    goes with it. This can’t be undone.` / `Its {n} photos go with it. This
    can’t be undone.`, buttons `Cancel` / `Delete the entry` (busy
    `Deleting`). A second delete asked while one confirm waits answers the
    first one no. Photos counted by `EntryActions.photoCount` (`images`
    with a blob). A milestone item is
    never in this menu (`ownEntryOf` drops steps), so `toggleMilestone` is
    not reached from here. Deleting the lead on the activity page leaves the
    page (`onDeleted`, only when the deleted entry is the lead).
  - The menu's label: `More: who can see or delete {listWords(long names)}`
    ("Run, Water and Stretch"); `More: delete {…}` when no visibility item
    is offered.
- **More menu on someone else's card** (only signed in, with a
  `ModerationController` and the actor's DID): one report item per entry (lead first, not steps or
  live), `Report this check-in` when there is one, else `Report {long
  name}` each (target `{ type: entry, uri, did, collection: entry NSID,
  handle, name, label: long name }`), then `Block {personWords}` (block
  glyph; a separator when there is more than one report) → the block
  confirm. Label `More: report or block {name}`, or `More: block {name}`
  when no report item applies (no backend, `ReportItems` returns none).
- **Long press**: the same items as a `.contextMenu` on the card (an iOS
  idiom the web can't offer), plus `Like`/`Unlike` and `Replies` where
  allowed.
- **Signed out** (a profile's Check-ins, the activity page; §1.5): the card
  reads only, wherever it is drawn. Likes are a figure, not a button (only
  where the count is known, as above). Replies still opens the thread
  (`.link` the entry's page; `.toggle` inline and read only; `.open`, where
  the thread is always open, a figure too). No More, no gate note, no reply
  field (`cardGate` and `ThreadModel` allow nothing and say nothing with no
  viewer). An answerable card shows Replies when allowed **or** signed out.
- **Privacy sentence** passed to the thread on your own card:
  `FriendsFeed.offProfileWords(off names, total)`: none → the default;
  all off → `This check-in is off your profile. Replies are public.`; some
  → `{Mood} is off your profile. The rest, and replies, are public.` /
  `{Mood and Sleep} are off your profile. The rest, and replies, are
  public.`

### 2.7 The thread (`FeedThreadView`, `ThreadModel`; port of `FeedThread.jsx`, `useThread.js`)

**Model** (`ThreadModel(uri:, item:)`):

- Reads `feedService.loadEngagement(uri, viewerDid, ownBlockRead(),
  onError:)` (AV) unless the item is a running clock or the URI is in a
  space; `loaded` once it lands for this URI; `found` when it held a like
  or a reply and didn't fail (→ `AppViewTrust.markLive()`). `failed` when
  it came back with an error (offline, the AppView not answering), which is
  not nobody answering: it keeps the replies an earlier read showed.
  `readOnline` when the read that landed was made online. `retry()` reads
  again, keeping what it shows (`retrying` while it does); coming back
  online after a failed read retries by itself.
- The gate: nothing is allowed until the item and its owner are known (a
  cold item lands after a PDS read). `allowed = viewerDid != nil && uri !=
  nil && !live && !inSpace && !blockedOwner && canEngage(...)`, so a running
  clock or a space URI closes it for **everyone, the owner included**
  (canEngage itself always lets the owner in, and now lets nobody in with no
  viewer). Reasons, first that applies: allowed or no viewer → `""`; a
  running clock → `Still running. It files when you stop the clock.`; in a
  space → `Likes and replies aren’t available in a private space yet.`; you
  blocked the owner (and it isn't yours) → `You blocked this account, so
  you can’t like or reply.`; item not known yet → `""`; your follow can't
  be read yet (`ownRecordsState != .known`, the mode needs your follow, you
  don't follow them in the store, and not a `mutuals` edge that answered
  no) → `Engagement.followsUnknown[own]` (as §2.5; `""` while `.wait`);
  otherwise `engagementBlockedReason(mode)` else `Responses are limited
  here.` The
  mode is the item's `engagement`, else `everyone`. `canEngage({ ownerDid,
  viewerDid, mode, rel: { viewerFollowsOwner: isFollowing(owner),
  ownerFollowsViewer: edge } })` with the edge read only when the item is
  known, not yours, signed in and `needsOwnerEdge(mode)` (`following`,
  `mutuals`) via `loadRelationship`, tagged `"{viewer} {owner}"` so a stale
  answer for another owner never opens it (unknown = nil denies). `ready`
  = `uri != nil && (live || inSpace || blockedOwner || (known &&
  edgeSettled))`.
- `toggleLike()` (the thread's own; the card's button uses its own toggle):
  no owner or no viewer → nothing; not allowed → toast the reason (info);
  liked → `unlike(uri)`; else `likeSubject(...)`.
- Likes: `likeCountWithLocal(eng, likes, uri, known: ownRecordsState ==
  .known, unliked:)` (your fresh tap counted at once, never twice; the
  AppView's `likedByMe` stands for yours until the store has read your
  likes).
- Replies: the AppView's comments without blocked authors (except yours),
  plus yours held for the session until indexed (`myReplies[viewerDid][uri]`
  in `SocialCaches`). `reply(text)`: trimmed, not empty, owner known, a
  viewer, allowed (else toast the reason); `postComment({ subjectUri: uri,
  subjectDid: owner, subjectCollection: FEED_SUBJECT_COLLECTION, text })`
  (OFF: rides the outbox); keep the row; error toast `Couldn’t post the
  reply` (error).
- Publishes `{ allowed, ready, reason, liked, likeCount, replies, loaded,
  failed, readOnline }` to the card (`onState`) and the reply count
  (`onCount`).

**View** (DesignSystem `FeedRepliesView`):

- Rows (`replyRows`): each reply's name: yours → your display name, else
  `@{handle}`, else `You`; someone else's → their Bluesky display name
  (`ProfilesCache` batch), else `@{handle}`, else `Someone`; the supporter
  badge after the name (one batched supporter read for the thread); a More
  menu on someone else's indexed reply: `More: {who}’s reply` with `Report
  this reply` (target `{ type: comment, uri, did, collection: comment NSID,
  handle, name, label: text }`) and `Block {who}` (signed in only).
- The read's place (not for a running clock or a space, which are never
  read): until it lands, a reply-shaped row (`LoadingRegion` labelled
  `Loading the replies`: a 32 pt circle and a 60% × 14 line) holds the
  replies' place, so the field doesn't jump; a read that failed shows
  `ReadFailed` `Couldn’t load the replies.` with Try again (→ `retry()`,
  busy while `retrying`), offline `The replies load when you’re back
  online.`, above the replies and the field, never a thread nobody
  answered.
- Signed out (§1.5): read only, with that place, the replies, and nothing
  else: no field, no privacy sentence, no reason line, no reply menus. A
  thread nobody answered says `No replies yet.` (caption 600 `dim`) once
  the read landed without failing and `AppViewTrust.live`; otherwise
  nothing is drawn at all (so the card draws no rule over it).
- Not allowed: the read's place, replies read-only, then the reason (or a
  caller's `readOnlyNote`) as a caption line.
- Allowed: the reply field, named and prompted `Reply to {first name}` (the
  card owner's first word; your own card: `Reply`), the send button `Reply`
  (`Sending` while busy; disabled while empty), and the note: the privacy
  sentence (default `Replies are public, like the check-in.`), with ` Yours
  goes when you’re back online.` appended while offline. A successful post
  clears the field. `reply(text)` refuses while a post is in flight (`busy`)
  and returns false when `postComment` resolves nil; the kept row is `{ uri:
  res.uri, text, createdAt: now, handle: session.handle, did: viewer }` and
  shows until the AppView returns the same URI.
- Accessibility: a container labelled `Replies`; the field
  `.submitLabel(.send)`; after a post announce `Reply sent.`, or offline
  `Reply saved. It goes when you’re back online.` (a polite status, the
  same words announced again for a second reply), and keep focus in the
  field.

### 2.8 The activity page (`Activity.jsx`, `useActivityItem`, `useFriendsCounts`)

**Entry**: `/activity/:did/:rkey` (kept public permalink), an entry's record
permalink (`/profile/:did/app.ethogram.entry/:rkey`, and its `/space/…`
form), a phone feed card's Replies, a notification (like, reply). Tab:
Friends.

**Model** (`ActivityModel`):

- The item: the card the app opened it from (hint), else your own entry
  from the store (offline, off-profile included: it is your thread;
  06's `FeedItem.myFeedItems(…, includeUnlisted: true)`, which keeps
  unlisted entries and trackers but never an unlisted or private
  COLUMN: the item's `fields` are the row's public values and its
  `route` only a public route, 08's `fieldPrivacy.broadcastValue` and
  `broadcastRoute`, while `entry` stays the store's row for Edit, Delete
  and Undo), else
  someone else's read cold: `getRecordFromPds(did, entry, rkey)`, then its
  tracker (if its `tracker` is a public at-uri) and `getProfiles([did])`,
  built with `FeedItem.fromRecords(entry, tracker, profile, did:, rkey:)`.
  The cold read is tagged with the entry it was made for (a page reused for
  another entry never shows the last one's) and is `loading` until it
  answers for this entry (never a moment of "gone" first). A read that came
  back without the record is one of two answers
  (`TrackerPage.remoteReadFailure`, owner 05): no such record or account
  (gone), or no answer at all (`failed`: a network or server error), which
  `retry()` reads again (`busy` while it does, the failed state kept so its
  Try again keeps focus) and which is read again by itself once the device
  is back online. Returns `{ uri, item, loading, failed, busy, retry }`.
- Blocks (§1.3), for someone else's: `blockedBy = BlockSet.blockedBy(viewer:,
  owner:)`. Blocked by you: the store's blocks hold the owner, or (while
  `ownRecordsState != .known`) `blockedBy.iBlocked`. Blocked by them: not
  you, not blocked by you, `blockedBy.blocked`. Until `blockedBy.known`,
  nothing of theirs shows (`blockHeld`); when its read failed,
  `blockFailed`.
- The card: your own → `decorateOwnItem` with your name/avatar; someone
  else's cold → `decorateAppItem`. The card's other items: the hint's
  items; or, for your own, the other **public** entries of the same check-in
  occurrence (`occurrenceIndex`). Cluster, then make **this entry** the lead
  whatever the card's newest is; gate with `cardGate(…, own:)`.
- The other entries' counts (`FriendCounts`, port of `useFriendsCounts`):
  for answerable items without counts (not in a space), one
  `loadEngagement(uri, viewer, ownBlockRead(), onError:)` each (AV), `ready`
  false while reading, offline, and after a read that failed (a failed read
  answers 0, which would be a figure the app doesn't know: its counts are
  not applied); merged with `withCounts`. Any count above 0 marks the
  AppView live.

**Layout** (phone and iPad: a sub-page, the native back `Friends`; signed
out the back of §1.5, the owner's profile labelled `Profile`; content in a
narrow column):

- Title: blocked either way, or the block read pending or failed →
  `Check-in`; a card → yours `Your check-in`, else `{owner name}’s
  check-in`; else `Check-in`. Use it as the large in-content title and the
  navigation title.
- Body, first that applies:
  - reached by a record permalink whose handle didn't resolve
    (`uriStatus`, §1.2): `UnresolvedLink(status, retry: RecordUriState.retry, what:
    "check-in")`, with, signed out and when no account has the handle, the
    action `What is Ethogram?` (secondary sm → the landing) unless the
    back slot already is that link (a phone, opened cold); `.resolving` →
    the loading state below.
  - blocked by you: `EmptyState` (block icon) `You blocked {person}`,
    message `You won’t see each other’s check-ins, likes or replies here.`,
    action `Unblock` (secondary sm) → `unblockAccount(viewer, owner)` (§1.3).
  - blocked by them: `This check-in isn’t available` (live), `You and this
    account can’t see each other’s check-ins, likes or replies here.`
  - the block read failed: offline → file 12's `MissingRecordView(why: .offline)`
    `This check-in needs a connection` / `It opens once you’re back
    online.`; online → `MissingRecordView(why: .failed)` `This check-in didn’t load`
    with its default line `The server didn’t answer. Check the connection
    and try again.` and Try again → `blockedBy.retry()` (busy while
    `blockedBy.busy`).
  - the block read pending: `LoadingRegion` `Loading the check-in` with
    three skeleton lines.
  - a card: `FriendCardView` with thread `.open`, heading level 2,
    `countsReady`, `onDeleted` → go back (fallback Friends); signed out, no
    `ModerationController` (no More) and the card reads only (§2.6).
  - loading: `LoadingRegion` `Loading the check-in` with three skeleton
    lines.
  - the cold read failed: offline → `MissingRecordView(why: .offline)` `This
    check-in needs a connection` / `It opens once you’re back online.`;
    online → `MissingRecordView(why: .failed)` `This check-in didn’t load` / `Its
    owner’s server didn’t answer. Try again in a moment.` with Try again →
    `retry()` (busy while `busy`).
  - otherwise (an answer without it): `MissingRecordView(why: .gone)` `This
    check-in is gone` / `It may have been deleted, or the link is wrong.`
    (announced: it follows a loading state).
- Signed out no moderation sheets are mounted. The web also titles the
  browser tab `{title} · Ethogram` (no port, §1.5).

### 2.9 Finding people (`PeopleSearch.jsx`, `FindPeople.jsx`, `useActorSearch`)

**`ActorSearch`** (TrackerKit, port of `useActorSearch(query, { limit = 8,
minLength = 1, exclude = [], delay = 220 })`): the query trimmed, a leading
`@` dropped; under `max(1, minLength)` characters nothing is searched and
results clear (Friends' header search and Find people pass `minLength: 2`,
the sign-in field 2 with limit 6; `PeoplePicker` keeps the default 1 with
limit 6); each change waits 220 ms; a late answer for an older query is
dropped; the last answer stays while the next is pending; `exclude` (DIDs
or `{ did }` rows) filters without searching again. Calls
`bskyService.searchActorsTypeahead(q, limit, onError:)` (`typeahead.waow.tech`,
then the public Bluesky AppView, 03 §2.8.5; never throws; `onError` hears a
search neither answered). `results`, `loading`, `settled` (the answer for
the current query is in), `failed` (that answer was the search not
answering, not "nobody matches"), `retry()` (asks again with the same
query: `failed` holds while it does, with `loading`, so the line and its
Try again stay put until the new answer lands). Implement with an
`AsyncStream` of queries + `.debounce` (Swift Async Algorithms) or a `Task`
that sleeps 220 ms and checks cancellation.

**Status words** (both surfaces): offline → `Searching needs a connection.`;
loading with no results → `Searching…`; failed → `Couldn’t search just
now.`; settled, none → `No one on Bluesky matches “{typed}”.`; settled with
results → `{n} {person|people} found` (announced only, not shown). Announce
status changes politely.

**Header search** (`PeopleSearchRow`):

- Field: `SearchField` labelled `Find people`, placeholder `Find people by
  name or handle`; iPad also shows the `/` key hint when shortcuts are on
  and a keyboard is attached.
- Results: phone, in flow under the field; iPad, a floating list under the
  field (`.popover`-like overlay anchored under it, width max(field, 340)
  up to 420, max height min(420, 60% of the window), dialog shadow).
  Each option: a 36 pt avatar, the display name (or `@handle`) at row-sm
  700, `@handle` under it at caption 500 `dim` when there is a display
  name; min height 52. Tapping one opens their profile with the hint.
- Keyboard (iPad hardware): ↓/↑ move the highlighted option (wrapping),
  Return opens the highlighted (else the first), Esc closes the list, then
  clears the field, then (phone) closes the search row. VoiceOver: the list
  is a plain list of buttons (the web's combobox pattern is a web
  workaround; native rows suffice), labelled `People on Bluesky`.

**`FindPeopleSection`** (shown under the follow-nobody empty states): a
hidden header `Find people to follow`; a search field labelled `Find people
to follow`, placeholder `Find people by name or handle`; when 2+ characters
and results: a list labelled `People on Bluesky`, each row: title the
display name or `@handle` (else `An account`), subtitle `@handle` when there
is a display name, leading 40 pt avatar, the row opens their profile (yours
opens You), trailing `FollowButton(size: .sm, variant: .secondary)` (none on
your own row). The status line under the list (shown, hidden from VoiceOver)
plus the announcement; a search that didn't answer (2+ characters, online,
`failed`) shows `ReadFailed` `Couldn’t search just now.` with Try again →
`retry()` (busy while `loading`) in its place, which announces itself (the
hidden status says nothing then).

### 2.10 Discover (`Discover.jsx`, `useFriendsDiscover`)

**Model** (`DiscoverModel`, port of `useFriendsDiscover`):

- `discoveryService.loadDiscoverTrackers(kind: substrate of the chosen
  kind, search:, sort: "popular" | "recent", limit:)` (AV, **throws** on a
  PostgREST error: catch it → `.error`). The search waits 300 ms after
  typing stops. A new question starts at one page (60); `loadMore()` grows
  the limit by 60 (the service has no cursor); `hasMore` when the last
  answer was full; `loadingMore` while a longer list hasn't landed.
- `status`: `.dark` (not configured), `.offline` (no connection and nothing
  held for this question), `.loading`, `.ready`, `.error`. Rows with items
  mark the AppView live.
- Items drop your own, anyone either side of a block (`BlockSet.both`), and
  rows not matching the kind (`FriendsProfile.matchesKind`: the four number
  kinds told apart by input method; an amount also takes the retired
  `timer`; since `ddecb23` a form and a workout told apart by the record's
  `entryMode`: `A form` lists only what isn't a workout, `A workout` only
  workouts, D-28). The service is asked by substrate (`DISCOVER_KINDS`'
  `substrate`: `workout` asks for `dataset`), so the narrowing is done
  here.
- `savedCopy(uri)`: your tracker whose `source.uri` is that row, from the
  store (so a remount can't offer the same save twice).

**Layout** (a section labelled `Trackers to discover`, hidden header):

1. Tools (hidden while dark), a search region labelled `Search public
   trackers`: `SearchField(size: .sm)` labelled `Search public trackers`,
   placeholder `Search by name`; then two outline `SelectMenu`s: `Kind`
   (lead word `Kind`; options `Any kind`, `Yes or no`, `A count`, `An
   amount`, `A rating`, `Time spent`, `Notes`, `A form`, `A workout`, `A
   project`, `A game`: `A workout` after `A form`, as in New tracker, since
   `ddecb23`) and `Sort by` (lead `Sort`; `Most saved`, `Newest`). Native: a
   `Menu` with a `Picker` inside each.
2. Content:

| State | Icon | Title | Message | Action |
|---|---|---|---|---|
| dark | globe | `Discover is coming online` | `Public trackers other people made will show here once the social feed is switched on, each one ready to track too.` | |
| offline | offline | `You’re offline` (live) | `Discover loads when you’re back online.` | |
| error | alert | `Couldn’t load Discover` (live) | `The list didn’t come back. It may be a moment’s hiccup.` | `Try again` → retry |
| loading or searching, nothing held | | skeleton: four tiles 202 pt high (206 on an iPad), as tall as a tile lands, radius 24 in two columns, `Loading trackers to discover` | | |
| none, narrowed (search or kind) | search | `No trackers match` (live) | `Try another name, or any kind.` | |
| none, live | globe | `Nothing to discover yet` | `When people make public trackers, they show here.` | |
| none, not live | globe | `Nothing to show yet` | `Discover may still be coming online.` | |

3. Items: `PublicTilesGrid` (§5.6) where each tile is
   `FriendsProfile.discoverTile(row)`: the tracker's emoji and name, and as
   its note what kind of tracker it is ("An amount", "A count", "Yes or no",
   "A rating", "Time spent", "Notes", "A form", "A workout", "A project",
   "A game"), and nothing more: no goal, no description, no figure of its
   owner's and no note quoted, whatever the record holds (web spec §10.46,
   the owner on 2026-12-31). `@{handle}` is the tile's byline
   (`DiscoverPage.byline(row)`), at its foot over Track this too (web
   `e49254e4`). Every tile is the same height. Each tile's More menu `More: report {name}` with `Report
   this tracker` (target `{ type: tracker, uri, did, collection, handle,
   label: title }`). Names tell same-named tiles apart (`tileNames(rows,
   ownerOf: "@handle")`: "Run by @jonasberg.bsky.social", then "(2)").
   The tile is a button too (`Tile`'s `target`, 10 §9.9): a press anywhere
   on it but its dots and its action opens its sheet, below. Its name is
   `DiscoverPage.opens(name)`, "Run by @jonasberg.bsky.social. See what it
   tracks", and its value the tile's words, "An amount,
   @jonasberg.bsky.social" (C-306). A profile's tile (§5.6) opens the same
   sheet.
4. `hasMore`: centred `Show more` (secondary sm), busy `Loading more
   trackers`.

**A tile's sheet** (`DiscoverSheet`; `DiscoverSheet.jsx`; web spec §10.46,
the owner on 2026-12-31, and for a profile's tiles on 2027-01-01): what Track this too would copy, said before you
copy it, from `FriendsProfile.discoverDetails(row, now:, cal:, locale:,
viewer:)` (06 §2.5). A `SheetScaffold` (as tall as what is in it on iPhone,
a centred form on iPad), top to bottom:

1. Head: `RowIcon(emoji:, color:)` with the tracker's emoji on its colour's
   tint, the tracker's name as the title, the ×.
2. The tracker's description as written (`.body`), when it has one.
3. `ConceptList` labelled `About this tracker`: a `ListRow(size: .md)` with
   its value beside its label for `Kind` and `Goal` (and a project's
   `Steps`); a row with the names under its label (`subtitle`) for a wide
   one (`Columns`, `Categories`, `Choices`); last `Whose it is`, its value
   the tile's byline (`See their profile` for a row with no handle), which
   opens the owner's profile. On that profile the row is left out
   (`showsOwner: false`).
4. `RemoteTrackerWords.copyNote`: `Track this too makes your own copy: the
   same setup, none of their entries.`, or why it holds; none once you have
   your copy, and none signed out.
5. Foot, by `ProfilePage.tileAction(copied:, own:, signedOut:)`; none signed
   out, when the scaffold is given no footer at all (it keeps room for an
   empty one):
   `Track this too` (primary, full, a plus); held as on a tracker's page
   while your trackers aren't read (busy `Loading your trackers` while they
   load, else `waits`, and a press toasts why: the sheet stays); or `Tracking
   it` (secondary, full, a tick; named `Tracking it. Open your copy of
   {title}`), the way to your copy.

What a press in it leads to is done once the sheet has closed (C-306):
`View.discoverSheet(_:showsOwner:)`, which both screens present it with, keeps
what was asked (`DiscoverSheet.Then`: `.track`, `.openCopy`, `.profile`) and
does it in the sheet's `onDismiss`: `trackThisToo.copy(row)`
(§2.12: its toast, and the sheet that asks who can see a health tracker),
`router.openTracker`, `router.openProfile`. Nothing in it is the owner's
entries; a private column is named (06 §2.5).

### 2.11 "You follow them on Bluesky" (`BlueskyCard.jsx`, `useFriendsBluesky`; iPad rail only)

- Model: once per session per account (`SocialCaches`): your Bluesky
  follows (`friendsService.loadBskyFollows(did, max: 200)`, PDS: the public
  Bluesky AppView's `getFollows`, newest first), then of the first 100 not
  followed here, which have a public tracker in the AppView
  (`loadPublicTrackerNames`, AV); cached only when both answered. Picked and
  worded by `FriendsBluesky.blueskySuggestions` (most public trackers first,
  then follow order; at most 3; you, people you follow here, and blocked
  either way left out; anyone with no public tracker is dropped) with
  `line` = `Tracks {a}, {b}` (first two distinct names, compared
  case-insensitively, in the AppView's order; `midSentence`: lower-case the
  first character unless the rest of the first word has a capital, so
  "Sleep" → "sleep" but "BJJ" and "MyFitnessPal" stay). Who is asked about
  is fixed by your follows at the first read; a later follow only changes
  who is listed. Someone you follow from the card stays listed
  for the visit (their button turns to `Following`).
- Hidden while there is nobody to show (dark, unread, none): never a guess.
  Nothing is read (and the card stays hidden) until `ownRecordsState` is
  `.known`: "whom you don't follow here yet" holds only once the store has
  read your follows.
- View: a `Card` titled `You follow them on Bluesky`, a list labelled
  `People you follow on Bluesky`; each row: title the display name (else
  `@handle`, else `An account`), subtitle the `Tracks …` line, leading 36 pt
  avatar, row → profile, trailing `FollowButton(.sm, .secondary)`.

### 2.12 "Track this too" (`trackToo.js`)

`TrackThisToo.copy(row)`: needs a URI, a record and a known substrate; one
copy at a time per URI. Until `ownRecordsState` is `.known` no copy in the
store proves nothing, so it holds and toasts why (info) rather than make a
second copy (`TrackThisToo.waits`, the web's `TRACK_TOO_WAITS`, each
`{ toast, label }`): `.wait` `Your trackers are still loading.` / `your
trackers are still loading`; `.failed` `Couldn’t load your trackers, so
whether you track this already isn’t known.` / `your trackers couldn’t be
loaded`; `.offline` `Your trackers load when you’re back online, and then
you can track this too.` / `your trackers load when you’re back online`
(the `label` phrase goes into the tile action's name, §5.6).
`visibility = store.getDefaultVisibility()` (D-20), or what the sheet of 12
answers for a health tracker, which asks before the copy (D-35);
`copyTracker(substrate, TrackerPage.foreignCopy(record), source: { uri,
did, handle }, { visibility })` (OFF; `foreignCopy` drops `share` and
`engagement`, and resets project steps to undone without links). On
success (the copy has a URI) toast (success, 5 s) `{name} is in your
trackers, {public on your profile | off your profile}.` (`{name}` the
record's name, else the row's, else `It`; `public on your profile` only
when the default visibility is `public`) with the action `Open` →
`openTracker(copy.uri)`; the substrate is the row's `kind`, one of
`TRACKER_SUBSTRATES`;
a throw toasts `Couldn’t copy that tracker. Try again.` (error, 4 s).
Haptic `.success`.

### 2.13 Friends accessibility and native idioms

- One `h1`: `Friends`. The carousel and the rail card are sections labelled
  `Groups and challenges`, inside the iPad rail labelled `Groups,
  challenges and people`; the feed a section labelled `Check-ins`; the
  filter labelled `Show`.
- Each card is a container labelled by the person's name (header, level 3),
  so the headings rotor moves card to card.
- Pull to refresh: `.refreshable`; the Try again buttons stay for VoiceOver
  and Switch Control users.
- `.contextMenu` on cards (§2.6); no double-tap-to-like.
- Haptics: like (`.sensoryFeedback(.impact(weight: .light))` from the
  store's haptic hook), a copied link `.success`.

---

## 3. Moderation: report and block (`screens/moderation/*`, `profile/Moderation.jsx`)

### 3.1 Report menu items (`items.jsx` → `ReportItems`)

`ReportItems.item(target, viewerDid:, label:, separated:)` → a `MenuItem`
(flag glyph) that opens the one report sheet through
`OverlayCenter.openReport(target)` (file 11 §2.8), or nil when there is
nothing this viewer may report: no viewer (signed out: a report is sent as
you), no backend (`reportingEnabled` = `BACKEND_URL` set), a target without
a DID or a record, or the viewer's own (`Moderation.canReportTarget`). The
label defaults to the sheet's title.

A report target: `{ type: account | tracker | entry | comment | challenge,
did, uri?, collection?, handle?, name?, label?, noun? }` (`noun: "note"` for
a note on a challenge). Every More menu in this slice builds its targets
with this one helper.

### 3.2 The report sheet (`ReportSheet.jsx` → `ReportSheet`, presented by `OverlayHost`)

A `.sheet` on phone (content-sized detent, `.large` when it scrolls), a form
sheet on iPad. A target the viewer may not report closes at once.

**Head** (never scrolls, so the privacy sentence is always whole):

- Title `Moderation.reportTitle(target)`: account → `Report {person}`;
  tracker → `Report “{label}”` (else `Report this tracker`); entry →
  `Report this check-in`; comment → `Report this reply` (or `Report this
  note`); challenge → `Report this challenge`. A group's page: `Report the
  group` (§6.10).
- Description, two phrases: the detail line `Moderation.reportDetail(target)`
  (account: `@handle` when the title shows a name; tracker: `By {owner}`;
  entry: `{label} · {owner}` e.g. `Run 8.4 km · Mira Okafor`; comment: `“{snippet
  of 60}” · {owner}`; challenge: `{label} · made by {owner}`), then a
  `PrivacyNote(kind: .offProfile, size: .md)` with `Reports go to the app’s
  moderators, not to a public record. Nobody is told who reported them.`

**Body** (the form):

1. A problem line at the top when there is one (ink, with the alert or
   offline icon, never red; scrolled into view): offline (announced
   politely) `Reporting needs a connection. Send it once you’re back
   online.`; a failed send (announced as an alert) from
   `Moderation.FAILURE_WORDS`: `signed-out` → `Your sign-in has lapsed. Sign
   in again, then send it: what you chose here is kept.`; `rate-limited` →
   `You’ve sent a lot of reports in a short time. Try again in a while.`;
   `error` → `Couldn’t send the report. Try again.`
2. `ChoiceGroup` legend `What’s wrong?` (visible), one `ChoiceCard` per
   reason (`REPORT_REASONS`): `Spam` / `Ads, scams or the same thing over and
   over`; `Harassment` / `Aimed at someone, or abusive`; `Inappropriate` /
   `Something that doesn’t belong here`; `Misleading` / `Pretending to be
   someone else, or false claims`; `Something else` / `Tell us what in the
   note, if you can`. Required: Send with none marks the group invalid,
   shows `Choose what’s wrong first.` (alert icon, announced) and moves
   focus to the first choice.
3. `TextArea` labelled `Anything else`, note `optional`, 2 lines (grows),
   max 1000 characters (`REPORT_DETAILS_MAX`).
4. The body fades at its foot while more is below, and at its top once
   scrolled: every sheet's scroll edges, `SheetScaffold`'s body
   `.scrollEdges()` (10 §9.7, §6.5). The sheet draws no fade and no
   hairline of its own.

**Foot**: `Cancel` (secondary) and the primary: `Send report` (busy
`Sending the report`; offline it stays enabled but refuses, with the
problem line saying why: `.accessibilityHint` the same words); after a
`signed-out` failure the same button reads `Sign in` and runs
`AuthSession.login(handle ?? did)` keeping the reason and note for this
report (`Moderation.reportDraftKey(target)` = `report-draft:{type}:{did}`
for an account, else `report-draft:{type}:{uri ?? did}`; `""` without a
type or DID, which keeps nothing; a kept draft restores its reason only if
it is still one of `REPORT_REASONS` and its note clipped to 1000) → a
per-launch store, the web's
sessionStorage; on iOS keep it in memory plus `UserDefaults` keyed by the
draft key and cleared once sent or closed). `login` never throws (03
§3.4, C-137): once it returns, an `authError` that isn't nil and
doesn't read as cancelled toasts `signInErrorWords(authError)` (error;
11 §11.1). The web toasts a throw's message, or `Couldn’t start signing
in.`, which has no iOS case.

**Send**: `ReportService.submit(oauthClient, Moderation.reportSubject(target),
reason, details.trimmed)` (BFF, NET): POST `{BACKEND_URL}/moderation/report`
with `Authorization: Bearer {oauthClient.sessionToken}` and a JSON body
`{ subjectType, reason, subjectUri, subjectDid, subjectCollection, details }`
(the three subject fields and `details` `null` when absent; `details`
clipped to 1000; the body never names the reporter). No backend URL throws
`code: not_configured` before any request; no session token throws
`status: 401`; a non-2xx answer or `success: false` throws with the HTTP
status and the body's `code`. `reportFailure(err, online:)` maps it:
offline first, `unavailable` (`not_configured` or `not-configured`),
`signed-out` (401), `rate-limited` (429 or `rate_limited`), else `error`.

**Sent**: the sheet becomes title `Report sent`, body `Thank you. The app’s
moderators will look at it, and nobody is told it was you.` (announced),
the block offer (below), foot `Done` (focus moves to it).

**Not set up** (no backend, or a send that answered `not_configured`):
title as above and the detail line alone as the description (no privacy
note), body (alert icon, announced) `Reporting isn’t available in this app
yet, so it can’t be sent.`, the block offer, foot `Close` (secondary, full,
focus moves to it). The head's × stays beside it (10 §9.7's foot `Close`
rule; the web's `ResponsiveSheet` shows its close button in every state):
both are named `Close` and both close the sheet. The foot's `Close`
carries `.keyboardShortcut(.cancelAction)` and the × does not.

**The block offer** (sent and not-set-up states, only when not already
blocked): a secondary sm button `Block {person}` and under it
`BlockWords.line(following:)` (§3.3). It closes the sheet and runs
`BlockWithUndo.block(person)`.

**While it holds a draft** (a reason or a note, not sent)
`.interactiveDismissDisabled(true)` stops a swipe from losing it. The web
also marks its overlay busy then so a PWA update waits; the app claims no
overlay (11 §2.8: `setOverlayBusy` is a no-op, C-186; an App Store update
never reloads a running app). Cancel always discards the draft, as on the
web.

### 3.3 Block (`useModeration`, `block.js` → `ModerationController`, `BlockWithUndo`)

- `ModerationController` (an `@Observable` the screen owns; `block(person)`
  opens the confirm; `report(target)` opens the report sheet).
- **Confirm** (`ConfirmSheet`): title `Block {person}?`, message
  `BlockWords.line(following: isFollowing(did))`: when you follow them
  `You won’t see each other’s check-ins, likes or replies here, and you’ll
  stop following them. They aren’t told, but blocks are public records, as
  on Bluesky.`; otherwise `You won’t see each other’s check-ins, likes or
  replies here. They aren’t told, but blocks are public records, as on
  Bluesky.` Buttons `Cancel` / `Block` (primary, destructive role).
- **`BlockWithUndo.block(person)`**: remembers whether you followed them,
  `blockUser(did)` (OFF; it also unfollows), toasts `Blocked {person}`
  (info, held until nothing holds it, then 8 s) with `Undo`: wait for the
  block write, `unblockUser(did)`, and `followUser(did)` when you followed
  them. Focus: the content the block came from usually disappears; move
  VoiceOver focus to the toast's Undo when it would otherwise be lost
  (`AccessibilityFocusState` on the toast action, or post
  `.layoutChanged` with the toast), keep the toast while it holds focus,
  and when it goes move focus to the screen's title.
- Naming: `PersonWords.person` (display name if it isn't an `@` or
  `Someone`, else `@handle`, else `this account`).

---

## 4. Notifications (`screens/notifications/Notifications.jsx`; not drawn)

### 4.1 Entry

`/notifications` (You tab). Reached from the `Notifications` settings row on
You and Settings (its value `{n} new`), a notification-count badge on the
You tab (file 11 §2.3), and Home's bell (11 §3). Native back names the
screen underneath (You or Settings). From Home's bell the app changes to the
You tab and pushes the page there, so its back button shows You; the web,
since 2027-01-01, keeps it in Home and goes back to Home (web spec §10.51;
00, I-145).

### 4.2 Data (`NotificationStore`, port of `state/notificationStore.js`)

- `items` (the newest 50 `trackerapp_notifications` rows for you, blocked
  actors removed both ways: `notificationService.loadNotificationsResult(did,
  50, blockedDids)`, AV), `lastSeen` (per device:
  `tracker-notif-seen-<did>` in UserDefaults), `loading`, `failed` (the last
  read didn't answer; `items` are from earlier).
- `refresh()`: offline → `failed = true`, items kept; else read; a failed
  read keeps the items; an answer for an account that has since signed out
  or been switched away from is dropped (§1.3). A row's time
  (`tsOf`/`notificationTime`) is `indexed_at`, else `created_at`, in ms
  (0 when neither: such rows group as `Earlier`).
  `markAllRead()` stores `max(lastSeen, newest item's time)`.
  `unreadCount(items, lastSeen)` = rows with time > `lastSeen`; it feeds the
  tab badge and the settings row. The read is `trackerapp_notifications`
  `select *`, `recipient_did = did`, `order indexed_at desc`, `limit 50`, in
  parallel with `loadBlockExclusion(did, store blocks, localOutgoing:
  ownRecordsState == .known, onError:)`; `{ ok: false }` when unconfigured,
  on a PostgREST error, a throw, **or a block read that failed** (it can't
  say whom to leave out: blocks fail closed, §1.3).
- Coming back online after a read that failed reads again by itself.
- **On appear**: capture `seenAtOpen = lastSeen`, `refresh()`, and once it
  has settled (success or not) wait 0.8 s (`SEEN_AFTER_MS`) and
  `markAllRead()` (the badge clears, but lines that were new when the page
  opened stay marked New until you leave). Cancel on disappear.

### 4.3 Layout

Phone: sub-page, large title `Notifications`, the list. iPad: a 680 pt
column centred; each day is a surface panel (radius `--r-card-lg`, a 1 pt
`fill2` ring, padding 12/20/8).

Body, first that applies:

| Condition | Icon | Title | Message | Action |
|---|---|---|---|---|
| no items, no AppView (`!configured`) | bell | `Notifications are coming online` | `When someone follows you, likes or replies to what you logged, or invites you to a challenge, it shows here once the social side is switched on.` | |
| loading, no items, and this page's first read not back yet | | `LoadingRegion` `Loading your notifications`, three skeleton rows | | |
| no items, offline | offline | `You’re offline` (live) | `Notifications need a connection. They show here when you’re back.` | |
| no items, failed | alert | `Couldn’t load your notifications` (live) | `The social feed didn’t answer just now.` | `Try again` (secondary sm, busy `Loading again`) → refresh |
| no items | bell | `Nothing yet` (live) | `When someone follows you, likes or replies to what you logged, or invites you to a challenge, it shows here.` | `Check again` (busy `Loading again`) → refresh |
| items | | the days (below) | | |

Only the page's first read shows the loading shape: a Try again or Check
again keeps the page it has, its button busy; when it brings lines, focus
goes to the title (§1.3).

**The days** (24 pt apart): when `failed`, first `ReadFailed` (§1.4)
`Couldn’t check for new ones. These are from earlier.` with Try again →
refresh (busy while `loading`), offline `You’re offline. These are from
earlier.` with the offline icon. Then one day per
`Notifications.groupByDay(items, now)`: title `Today`, `Yesterday`, or the
long date (`Monday 19 October`, locale), or `Earlier` for rows with no
time; a hidden count `{n} notification(s)` read with the heading. Each day
is a heading over its list (labelled by the day), not a landmark of its
own (the web turned the per-day regions into plain headings so they don't
crowd the landmarks).

**A line** (`ListRow`, D12's rows): leading 40 pt `Avatar` (the actor's
Bluesky picture; else the Avatar's own initials from their display name,
else from `actor_handle`; only with neither, `actorInitials(n)`: the first
two letters of the DID's last `:` part upper-cased, else `?`); title
`YouNotifications.title(n, name:)` (name = the actor's Bluesky display
name, batched `getProfiles`; else `@handle`; else `Someone`):

| type | title |
|---|---|
| `challenge_invite` | `{who} invited you to “{record.name ?? "a challenge"}”` |
| `challenge_join` | `{who} joined your challenge` |
| `follow` | `{who} followed you` |
| `like` | `{who} liked your entry` |
| `comment` | `{who} replied` |
| `referral` | `{who} joined through your invite` |
| `group_invite` | `{group_name ?? "A group"} invited you to join` |
| `group_admitted` | `You’re in {group_name ?? "the group"}` |
| `group_requests` | `{n} people are waiting to join {group_name ?? "your group"}` (one: `1 person is waiting`) |
| other | `{who} sent you a notification` |

A row about a group (`group_…`) wears the group's picture
(`NotificationsPageModel.group(n)`: its DID, name and `avatarCid`), and nobody
asks Bluesky for a profile of it.

Subtitle: a reply's own words, or a group's with its invite
(`notificationQuote`, whitespace collapsed, body 400 `ink2`, two lines max), then the meta line: `New` (800 `ink`) when
its time is after `seenAtOpen`, ` · `, and the clock `18:50`
(`clockFor`, 24-hour). The line opens `Notifications.targetFor(n)`:
follow/referral → the actor's profile (`.profile(actor: handle ?? did)`);
invite/join or a challenge subject → `.challenge(uri:)`; a group's own row
(06 §2.12) → `.group(uri:)` with its handle or DID, and nobody asks Bluesky who
it is; like or an entry
subject → `.activity(uri:)`; anything else → the record's permalink route
(`Permalinks.recordPath(forUri:)`), or no link.

### 4.4 Accessibility and idioms

- `.refreshable` on the list as well (calls `refresh()`).
- A line is one element: "{title}. {quote}. New, 18:50."
- No swipe actions (nothing to do per line). Social push notifications are
  out of scope (only check-in reminders push today; file 11 §7.4); see
  §18 for an app-icon badge proposal.

---

## 5. Someone's profile (`screens/profile/*`; D15)

### 5.1 Entry, routing and the AppView state

- `/profile/:actor` and `/profile/:actor/:tab` (kept public permalinks),
  `:actor` a DID or a handle (`@` optional). Reached from a card's name, a
  reply, a people row, search, a notification, a member row, the
  leaderboard, an invited row. Tab: Friends (your own lists: You).
- `ProfilePage` dispatch (port of `Profile()`):
  1. `tab = FriendsProfile.profileTab(param)`: none → `trackers`; legacy
     `activity` → `check-ins`, `people` → `followers`, `checkins` →
     `check-ins`; one of `trackers`, `check-ins`, `badges`, `followers`,
     `following`; anything else → nil.
  2. You (`isMe`) and not a people tab → replace with the You tab root.
  3. `tab == nil` → **Not found**: title `Not found`, `EmptyState` (alert)
     `This page doesn’t exist`, `Go back to the profile to see their
     trackers, check-ins and badges.`
  4. Resolve the actor (`PeopleActor`, port of `useResolvedActor`: a DID is
     ready at once; a handle → `resolveHandleToDid`, cached; `resolving`,
     `missing`, and offline or a lookup that got no answer, which say so). Resolving: title `@{actor}` (else `This account`),
     `LoadingRegion` `Finding the account` (three lines). Missing: title
     `Can’t find this account`, `EmptyState` (people, live) `{@actor} can’t
     be found` / `This account can’t be found`, message offline `Finding
     someone needs a connection. Try again once you’re back online.` else
     `The handle may have changed, or the account may be gone.` (Signed
     out its back is §1.5's root back.)
  5. A people tab → `PeopleListView` (§5.8); else `ProfileView`.
- Signed out (§1.5) the dispatch is the same, except that with no session
  no actor is `isMe`: any DID or handle, yours too, is just a profile.
- The hint (handle, display name, avatar) from the opener paints the head
  until the profile read lands; a handle in the URL is a hint too. An empty
  hint is ignored (it must not stand in for "loaded").
- **`avState`** (port of `useAvState(found)`): `.dark` when not configured;
  `.live` when `AppViewTrust.live` or this page found anything (a count
  above 0, a feed item, a public tracker, XP above 0, which also marks the
  AppView live); else `.offline` when offline, else `.unknown`. Each empty
  tab words itself by this state (below); offline adds the offline icon and
  is announced.

### 5.2 Model (`ProfileModel`, port of `useUserProfile` + friends)

- Seven reads in parallel on appear (or when the DID changes): Bluesky
  profile (`getProfiles([did])`, PDS), `loadFollowCounts(did, onError:)`,
  `loadSupporterSet([did])`, `loadUserFeed({ did, viewerDid,
  ...ownBlockRead(), limit: 30, onError: })`, `loadPublicTrackers(did, 30,
  onError:)`, `loadFollowerDids(did, 200, onError:)`,
  `loadFollowingDids(did, onError:)` (all AV, never throw), plus their
  custom profile record `getRecordFromPds(did, TRACKER_COLLECTIONS.profile,
  "self")` (PDS; yours comes from the store). `effective =
  EffectiveProfile.resolve(custom, session: bsky)` (06; field by field: the custom record wins;
  avatar blob → URL with the owner's PDS `getBlob`, else the Bluesky avatar
  URL).
- `failed: { counts, feed, trackers, people }` says which AppView reads came
  back with an error (not the same as nothing to show; `people` is either
  list). `retry()` reads them all again, keeping what the page shows until
  they land (a retry of the same person never blanks the head); coming back
  online after any failure retries by itself.
- `followerCount = max(counts.followers, followerDids.count)`;
  `followingCount` = yours: `store.follows.count`; else `max(counts.following,
  followingDids.count)`. `countsKnown`: followers when configured, loaded
  and neither `failed.counts` nor `failed.people` (a failed read answers 0
  too); following when yours, or the same.
- `loadOlder()`: the next page of 30 before the last `indexedAt` (with
  `ownBlockRead()`), deduped. A page that didn't come back keeps `feedMore`
  and sets `olderFailed` (cleared by the next first read), so the page can
  say so and offer it again (§19.1 item 5).
- Blocks (§1.3), for someone else: `blockedBy = BlockSet.blockedBy(viewer:,
  owner: did)`. `iBlocked` = the store's blocks hold them, or (while
  `ownRecordsState != .known`) `blockedBy.iBlocked`; `theyBlocked` = not
  `iBlocked` and `blockedBy.blocked`; `hidden` = either. `open` =
  `blockedBy.known && !hidden`: the level and streak reads run only while
  `open`, and the week read only while not blocked and not `held`
  (`held` = `!blockedBy.known && !blockedBy.failed`; `blockFailed` =
  `!blockedBy.known && blockedBy.failed`, with `blockBusy` while it reads
  again). Nothing of theirs is read until the block read can say (§19.1
  item 3, now the web's behaviour).
- The page's Try again (`retry` handed to every tab): read the block edges
  again when not known, the level again when it failed, then
  `ProfileModel.retry()`.
- `level` (`UserLevelCache`, port of `useUserLevel(did)`:
  `levelingService.loadLevel(did, onError:)` AV, cached per DID only when
  it answered): `{ level: { xp, equippedBadge }?, loading, failed,
  retrying, retry }`. `loading` until the read for this DID answered;
  `failed` is never cached, and `retry()`, the next mount and coming back
  online read it again (the failure stays on screen, busy, until the read
  lands).
- `streak` (`PeopleStreak`, port of `usePeopleStreak`, PDS, cached per DID):
  only when their `preferences.showStreak == true` (D-10, D-16): their
  `…checkins/self` and up to 5 pages of 100 occurrence records, the longest
  current streak across their check-ins (`FriendsProfile.bestStreak`), `{
  length, unit }` or nil.
- `week` (`PeopleWeek`, port of `usePeopleWeek`, AV, with
  `ownBlockRead()`): their public activity paged 50 at a time (at most 8
  pages) until a page reaches back past Monday's midnight (D-18), this
  week's entries grouped by tracker (`FeedItem.entriesFromItems`);
  `partial` when the cap was hit (tiles then say "lately").

### 5.3 Phone layout (D15), top to bottom

1. **Navigation bar** (system, transparent, no inline title until the name
   scrolls under it): the back button (`Friends`, or whatever is
   underneath; signed out §1.5's root back); trailing items: the sync pill
   (phone only), signed out the `Share profile` icon button (bare; it moves
   up here because Follow's row is gone; not while `hidden`), and the More
   menu (`MoreMenu`, dots, bare) labelled `More for {person}:
   {orWords(the present actions)}`, the actions `report` (when reporting
   applies), `unblock` or `block`, `invite to a challenge` (not while
   `hidden`) and `open on Bluesky`, joined "a, b, c or d" (`orWords`: two
   join with ` or `), e.g. `More for Mira Okafor: report, block, invite to a
   challenge or open on Bluesky`; signed out `More for {person}: open on
   Bluesky`. Items (signed out only `Open on Bluesky`):
   - `Report {person}` (flag) when reporting applies (target `{ type:
     account, did, handle, name }`);
   - `iBlocked`: `Unblock {person}` → unblock with Undo (below); else `Block
     {person}` (block) → the block confirm;
   - not `hidden`: `Invite to a challenge` (trophy) → `openNewChallenge(invite:
     [{ did, handle, displayName, avatar }])` (New challenge seeds its
     invitees from it, §8.1);
   - `Open on Bluesky` (globe, separated) → `openURL("https://bsky.app/profile/{handle ?? did}")`,
     the path segment percent-encoded as `encodeURIComponent` does
     (file 06 `URIComponent`; a DID's `:` becomes `%3A`).
   - The invite item's person carries the Bluesky avatar URL
     (`effective.bskyAvatarUrl`), not the custom blob.
   - **Unblock with Undo** (More's item and the banner's button, the same as
     Blocked accounts, §17): `unblockAccount(viewer, did)` (§1.3; a failure
     toasts `Couldn’t unblock. Try again.`, error), then toast `Unblocked
     {person}.` (info, 6 s) with `Undo` → `blockUser(did)` (failure
     `Couldn’t block again. Try again.`). The profile comes back under the
     toast. Focus, only when it is lost (on nothing, the screen, or a toast
     on its way out): after the unblock to the head's Follow (else the
     title); after Undo back to the banner's Unblock.
2. **Who** (padding 6 top, 22 left, 16 right): 76 pt `Avatar`; the name as
   the screen's `h1` (subtitle size, display 800, tight; while loading and
   nameless a 180×28 skeleton with the hidden words `Loading the
   profile`); the name is the display name, else `@handle`, else `An
   account`. The handle line `@{handle}` (secondary 500 `dim`), else a
   150×14 skeleton while loading (never the DID while the read is out),
   else the DID. The bio (body) when there is one and not `hidden`.
3. **Meta** (not `hidden`; 10 pt below; two groups that wrap whole):
   - chips (`Chip(tone: .neutral, size: .sm)`, caption 800 `ink`): while
     the level is loading or `held`, a 128×28 skeleton (radius 14) in the
     level chip's place, so the counts barely move when it lands; the level
     chip `Level {14 · Dedicated}` (`FriendsProfile.levelChip`: only with
     XP above 0, and only while `open`), the streak chip `23-day streak` /
     `6-week streak` (`streakWords`, only while `open`), and `Supporter`
     with a heart (when the supporter read says so);
   - the counts, each a link with a 44 pt target: `**212** followers` →
     `.profile(actor, .followers)`, `**180** following` → `.following`. Each
     counts what the list it opens shows: the count minus the listed DIDs in
     `BlockSet.both`. A figure prints only while `avState == .live` and
     `countsKnown`; unknown counts read `Followers` / `Following` with no
     figure (`countWords`: never a false 0; a followers count of 0 while you
     follow them is unknown). Singular `1 follower`; `following` never
     changes.
4. **Actions** (not `hidden`, signed in only; 8 pt below; full width, iPad
   max 420; on a phone the row starts at the tabs' 16 pt inset, 6 pt out
   from Who's 22, since it is a row of boxes: web spec §10.47):
   `FollowButton(full, size: .md)` and a 44 pt `Share profile`
   icon button (share glyph) → share sheet with `profileLink` (title the
   display name, else `@handle`, else `A profile`; copy fallback `Profile
   link`).
5. **Tabs** (not `hidden`; 16 pt below, 16 inset): `Segmented(kind: .nav)`
   labelled `Profile`: `Trackers`, `Check-ins`, `Badges`. Switching a tab
   swaps the content in place (the route's tab is the initial value; keep
   it in `@State` and update the route for state restoration with
   `replace`, never a push, signed in or out), focus moves to the newly
   current segment.
6. **Content** 12 pt below: the tab (§5.5), or, `hidden`:
   - you blocked them: `EmptyState` (block icon) `You blocked {person}`,
     `You won’t see each other’s check-ins, likes or replies here.`, action
     `Unblock` (secondary sm) → unblock with Undo (above);
   - they blocked you: `EmptyState` (block icon, live) `This profile isn’t
     available`, `You and this account can’t see each other’s trackers,
     check-ins or replies here.` (§19.1 item 3: the shipped words).

### 5.4 iPad layout

The phone's column centred at 800 pt (padding 40 top, 48 bottom); the name
at title size (34/40); actions and tabs max 420 pt wide; tabs 24 pt below
the head; content 16 pt below.

### 5.5 The tabs

Every tab first waits on the block read (§5.2): while `held` it shows its
loading shape; once the block read failed (`blockFailed`) it shows its
failed state (below) with the page's Try again, busy while `blockBusy`.

**A tab's empty or failed state** (`StateEmpty`, port of the web's
helper): a read that failed, online → `EmptyState` (alert icon, live) with
the tab's failed title, the message `The social feed didn’t answer just
now.` and a secondary sm `Try again` (busy `Loading`, busy while the read
runs again) → the page's retry, focus to the title when it brings content
(§1.3); a failed read offline, or no failure, → the tab's words for
`avState` (offline adds the offline icon and is announced).

**Trackers** (their public trackers):

- Loading (`held`, or `loading` and none yet and the trackers read didn't
  fail, or trackers but the week still loading): four tile skeletons
  (radius 24) in the tiles' own grid (`PublicTilesGrid`'s `Board`, min 200),
  so nothing reflows when they land, `Loading their trackers`; signed out
  the skeletons take the height of a tile without its action.
- Failed (`blockFailed` or `failed.trackers`): `Couldn’t load their
  trackers`.
- None, by `avState`: dark `Their trackers are coming online` / `Public
  trackers show here once the social feed is switched on, each one ready to
  track too.` (signed out `Public trackers show here once the social feed
  is switched on.`: there is no Track this too); offline `You’re offline` / `Their public trackers load when
  you’re back online.`; unknown `No public trackers to show` / `The social
  feed may still be coming online.`; live `No public trackers yet` / `When
  {who} makes a tracker public, it shows here.` (no name: `When they make a
  tracker public, it shows here.`). Icon globe.
- Tiles (a hidden `h2` `Public trackers`): `PublicTilesGrid` where each tile
  is `FriendsProfile.trackerTile(row, entries, now, partial:)` (a list
  quotes its latest note from this week's entries plus the newest page of
  activity): time `5h 05m` "this week" (or the average day `7h 20m`
  "average this week" when its goal is a reach with `aggregation: mean`,
  dividing by the distinct days logged); a number reach with `aggregation:
  sum` `32.1 km` "this week"; `mean` `…` "average this week"; else the
  latest (by day, then by when written) `today` (its day is today) / `last
  logged`; a measured amount (one with a `dimension`, D-24) reads every
  one of those in the reader's units through 07's `figures.measuredFigure`
  (`bare`) and `figureUnit`, the row's `uri` naming its owner so only the
  owner reads their pin (`15.23` `km` metric, `9.46` `mi` imperial, §20.2);
  a free-text amount prints its stored unit as before; rating `3.4` (one
  decimal) `of 5` "average this week"; yes/no `5` `days` (`1 day`; days
  with a value ≥ 1) "this week"; dataset `{n}` `rows`/`row` "this week";
  a workout (09's `workout.isWorkout`, D-28) reads the week's distance as
  its page's head does (05's `TrackerPage.workoutWeek`, which 12 draws as the head), `27.5` `km` (`17.09`
  `mi`; a swim `1,500` `m`, `1,640` `yd`) "this week", only when its
  `distance` column is on the broadcast surfaces (08's
  `fieldPrivacy.fieldOnBroadcast`: an unlisted or private column never
  reads on a profile) and some row this week says how far; else the week's
  rows in its sport's nouns, `3` `runs`, `1` `run` "this week"; game `{n}`
  `matches`/`match` "this week";
  project `{done}` `of {n} steps` (linked steps, those with a
  `trackerUri`, never count as done; no steps → the description); a list
  quotes its latest note or title, this week or not, else the description;
  nothing this week → the description; `partial` → a trailing "this week"
  becomes "lately" (so "average this week" → "average lately"). Each
  tile's More menu `More: report {name}` with `Report this
  tracker` (none signed out, nor where reporting doesn't apply); names via
  `tileNames` ("Run (2)"). A press on a tile opens its sheet (§2.10), without
  Whose it is; its name is `DiscoverPage.opens(name)`, "Run. See what it
  tracks", and its value the tile's words, "32.1 km, this week" (C-306).

**Check-ins** (their public check-ins, drawn as the feed draws them):

- Cards from `loadUserFeed` items: `decorateAppItem`, their occurrences off
  their PDS (`AuthorOccurrences`), `clusterItems` with kept leads,
  `cardWords.shown`, `cardGate(…, own:)` with the owner→viewer edge read
  once when any item's mode is `following` or `mutuals`.
- Loading (`held`, or loading with none and the feed read didn't fail):
  `FeedSkeleton(label: "Loading their check-ins")`, the feed's own card
  shapes.
- Failed (`blockFailed`, or `failed.feed` with nothing held): `Couldn’t load
  their check-ins`.
- None, by `avState`: dark `Their check-ins are coming online` / `Public
  check-ins show here once the social feed is switched on.`; offline
  `You’re offline` / `Their public check-ins load when you’re back online.`;
  unknown `No public check-ins to show` / `The social feed may still be
  coming online.`; live `No public check-ins yet` / `What they share in
  public shows here.` Icon people.
- A hidden `h2` `Check-ins`; cards (`FriendCardView`, heading level 3,
  `metaInHeading`, phone replies link to the activity page, iPad inline;
  signed out read only, with no `ModerationController`); when `feedMore`,
  Show older as Friends' feed (§2.5): the status line (`olderFailed` online
  → `Couldn’t load older check-ins.`; offline → `Older check-ins need a
  connection.`), the button `Try again` when `olderFailed` and online, else
  `Show older` (busy `Loading older check-ins`; offline in reach, its hint
  the line, a press does nothing: an older page here is always the
  AppView's), and `OlderPager`'s announcement.

**Badges**:

- Loading (`held`, or the level read for this DID not back yet):
  `LoadingRegion` `Loading their level`, three skeleton lines.
- Failed (`blockFailed` or `level.failed`): `Couldn’t load their level`
  (Try again busy while `level.retrying` or `blockBusy`).
- Not live, or no level: dark `Levels and badges are coming online` / `A
  level and the badge someone wears show here once the social feed is
  switched on.`; offline `You’re offline` / `Their level and badge load
  when you’re back online.`; unknown `No level to show yet` / `Levels may
  still be coming online.`; live `No level yet` / `{who} hasn’t earned a
  level from public activity yet.` (no name: `They haven’t earned a level
  from public activity yet.`). Icon star.
- Otherwise: `LevelCard` from `levelingFromXp(xp)` (level, title, XP to next
  as `levelWords.left` (the web passes the raw number here, unlike You's
  grouped string), next level `level + 1` only when `left > 0`, progress
  `levelWords.pct / 100` (whole-percent rounded, unlike You's exact
  `into/span`), note `From their public activity`, not a link), then a
  `Section` `The badge they wear` (heading level 2): the badge row (title the
  badge name, subtitle its description, leading neutral `RowIcon` with the
  badge's glyph; see §10.4 for the iOS badge look) or the quiet line `{who}
  hasn’t chosen a badge to wear.` / `They haven’t chosen a badge to wear.`
- `who` everywhere: the display name's first word, else `@handle`, else
  nothing (the sentence says "they").

### 5.6 `PublicTilesGrid` (`PublicTiles.jsx`)

A `Board` grid (min tile width 200, two columns on phone) of `Tile`s (file
10 §9.9, "Someone else's tracker") on each tracker's colour, size auto,
value size `.sm`. Each tile (web `e49254e4`, web spec §10.46): the tracker's
emoji on its chip (`TrackerTile.emoji`, the tracker's own or its stand-in,
`TrackerGlyph.emoji(for:)`: the same as on its owner's screens), the More
menu, when there is one, level with it; the title at `.lg`; value and unit;
the note (a list's quote `“{text}”` clamped to three lines, or the tile's
note, which on Discover is the kind of tracker and nothing else, §2.10);
Discover's byline; and **one action**:

- not copied: `+ Track this too` (accessible `Track this too: {name}`) →
  `TrackThisToo.copy(row)` (§2.12);
- copied (`savedCopy`): `✓ Tracking it` (accessible `Tracking it. Open your
  copy of {name}`) → `openTracker(copy.uri)`;
- not copied while `ownRecordsState != .known` (no copy in the store proves
  nothing, §2.12): the same `+ Track this too`, its accessible name `Track
  this too: {name} ({waits.label})` (e.g. `Track this too: Run (your
  trackers are still loading)`); busy (a press does nothing) while
  `.wait`; in its disabled look but in reach while `.failed` or
  `.offline`, a press toasting `waits.toast`;
- signed out (§1.5): no action at all (there is no account to copy it
  into).

Loading: `PublicTilesSkeleton`, tiles as tall as one lands, 212 with its
action and 160 signed out (216 and 164 on an iPad).

Accessibility: each tile one container labelled `tileLabel(tile)` ("Run,
32.1 km this week") with the action and the More menu as its children; the
emoji is not read.

`PublicTile` may carry a `target` and a `linkLabel`, handed to `Tile`: where a
press on the tile leads and what that button is called. Discover's and a
profile's both open the tile's sheet (§2.10), signed out too.

### 5.7 `FollowButton` (`FollowButton.jsx`)

Observes the store. Signed out it draws nothing (no account to follow
from). `who = name ?? "this account"` in every label. Not blocked, not
following and `ownRecordsState != .known` (not following them proves
nothing yet): a secondary `Follow` (accessible `Follow {who}`) that never
follows: busy (`Loading`) while `.wait`; while `.failed` or `.offline` in
its disabled look but in reach, a press toasting (info)
`Engagement.followWaits` (`[OwnRecordsState: String]`): `Who you follow couldn’t be loaded.` /
`Who you follow loads when you’re back online.`. Otherwise: blocked
→ a disabled secondary `Blocked` (accessible `You blocked {who}`);
following → `Following` (accessible `Following {who}. Unfollow`) →
`unfollowUser(did)`; else `Follow` (accessible `Follow {who}`) →
`followUser(did)` (OFF; follow refuses yourself, a repeat, or someone you
block). Variant: a given `variant` applies to **both** states (the rows
pass `.secondary`, so their Follow is secondary too); without one,
following is secondary and Follow primary. A light haptic on change (a
native addition). Sizes: default `.lg`; `.sm` in rows, `.md` full width in
the profile head.

### 5.8 Followers and following (`PeopleList`)

- Title `Followers` / `Following`; under it (not yours, and known) the
  person's name (`{display name}` or `@handle`). Native back names the
  profile (yours: You).
- People: your own following → your follow records (offline, at once), and
  everyone shown stays for the visit so an Unfollow flips the button instead
  of pulling the row; else `followingDids` / `followerDids`. Drop anyone
  either side of a block (`BlockSet.both`). Names from `getProfiles`.
- Blocks (not your own lists; §5.2's rules): either side of a block their
  lists aren't shown, only §5.3's blocked state (you blocked them: `You
  blocked {person}` with Unblock with Undo, focus then waiting on the
  screen for the list, and after Undo on the banner's Unblock; they blocked
  you: `This profile isn’t available`). Until the block read answers the
  list stays loading (`blockHeld`); when it failed, the failed state below
  with Try again → `blockedBy.retry()`.
- Failed (`blockFailed`, or `failed.people` with nobody listed): as
  `StateEmpty` (§5.5), titled followers `Couldn’t load your followers`
  (yours) / `Couldn’t load their followers`, following `Couldn’t load who
  they follow`; its Try again → the block read again, or
  `ProfileModel.retry()` (busy while `loading`).
- States: not your own following, not live and nobody and not loading:
  dark → followers `Your followers are coming online` (yours) / `Followers
  are coming online`, following `Who they follow is coming online`, both
  with `Who follows whom shows here once the social feed is switched on.`;
  offline `You’re offline` / `This list loads when you’re back online.`;
  unknown `No one to show yet` / `The social feed may still be coming
  online.` Loading with nobody: three skeleton rows, `Loading followers` /
  `Loading following`. Nobody: `No followers yet` / `When people follow you,
  they show here.` (theirs: `When people follow {name ?? "this account"},
  they show here.`); `Not following anyone yet` / `People you follow show
  here.` (theirs: `People {name} follows show here.`).
- Rows (a list labelled by the title): title the display name or `@handle`
  (else `An account`), subtitle `@handle` when there is a name, the DID when
  there is no handle; leading 40 pt avatar; the row opens the profile (your
  own row opens You and has no button, and names you from the session when
  Bluesky has no profile); trailing `FollowButton(.sm, .secondary)` (none
  signed out).
- iPad: a 720 pt column.
- Native idiom: a `List` with `.listStyle(.plain)` styled as D12's rows,
  and a swipe action `Follow` / `Unfollow` mirroring the button.

---

## 6. Groups and challenges (`screens/groups/*`; D12)

### 6.1 Entry

`/friends/groups` (Friends tab; `/challenges` redirects): from Friends'
`See all`, the rail card's `See all`, a challenge page's back, the Home rail
(file 11). A group's page is `/friends/groups?group=<space uri>`
(`.group(uri:)`, §6.6).

### 6.2 Models

- **`ChallengeListModel`** (port of `useChallengeList(now)`): every
  challenge you made (the store's `challenges`, your repo and spaces) or
  joined (your `participations`; one in someone else's repo is read with
  `ChallengeReads.read(uri)`, §7.2). Items `{ uri, challenge?,
  participation?, tracker?, mine, state: ready | loading | missing |
  unreachable }`, sorted: running (ending soonest), upcoming (starting
  soonest), ended (most recent first); same day → the one you joined or
  made first, then by name. Recompute on day change and when any remote
  read lands.
- **`GroupRowsModel`** (port of `useGroupRows(now)`): `supported`
  (`spaceStore.supported`), and each group space `{ uri, name, mine, members
  (count or nil), memberList, challenge (the one the row names: one you
  joined that hasn't ended, else running, else next, else latest),
  challenges, challengesState: loading | ready | error }`. Reads (NET, once
  per space per session): `loadSpaceLabel`, `loadMembers` (a group may
  publish no list: unknown, never 0), and the group's challenges across every
  member's repo (`GroupChallenges.load(space)`, port of
  `useGroupsChallenges.loadGroupChallenges`: the BFF's `/spaces/read` for
  the challenge collection; cached per space; a failed read keeps what it
  had and says `error`, a partial one what it couldn't read again, C-247);
  your own records in the space (the store's) are folded in so a fresh one
  shows before the read. An Atmosphere Group's tracker space, a space of the same
  type, is left out as on the web (`AtGroupStore.isKnown`), and its page has the
  same list by the same `GroupRowsModel.challenges(in:own:_:)`.
- **What a group's space is called**: `SpaceStore.groupName(uri, groups)`
  (`Store/Social/GroupNames.swift`): a private group's label, or an Atmosphere
  Group's own name, else its `@handle`; `""` until either is read. New tracker's
  Which space, someone's tracker in a group (`RemoteTrackerModel.groupName`) and
  Friends' strip read it. `AtGroupStore.group(ofSpace:)` is the group a space
  is, nil for a private one. A tracker's Sharing section and the words before a
  tracker is filled in from Apple Health read it too (`TrackerSettingsTools` and
  `HealthTools` hold the groups). The web names private groups alone (00 C-294).
- **`ChallengeDiscoveryModel`** (port of `useChallengeDiscovery`):
  `challengeService.loadOpenChallenges(exclude: listed URIs, blocked:
  BlockSet.both, viewerDid:, limit: 6, now: storeClock.now())` (AV):
  upcoming public challenges soonest first, then running ones, each with `joined` (an exact count);
  invite-only ones without you, games and blocked owners left out; empty
  while dark (the section hides: never sample data). `enabled` false reads
  nothing: Groups passes `ownRecordsState == .known` (until your own list
  is known, `exclude` would leave yours in).
- **`GroupBoardModel`** (port of `useGroupBoard` over `useSpaceLeaderboard`,
  §7.3).

### 6.3 Phone layout (D12)

The page fills the screen so the foot sits at the bottom even when short;
the tab bar is hidden on this page (`.toolbarVisibility(.hidden, for:
.tabBar)`, the web's `data-tabbar="off"`) and the foot is placed with
`.scrollFoot` (10 §6.5: a safe-area inset of the page's scroll view, in
`Palette.page`, the page fading into it while it runs on under it; #176's
`<ScrollFoot>` around the phone's Start button).

1. Navigation bar: back `Friends`; the large in-content title `Groups and
   challenges` (sub-page header, 28 pt).
2. Sections 16 pt apart (14 under the title). Section heads are 19/24
   display 800 at the 22 pt title inset, rows straight under them.
3. **Your challenges** (`Section`): a list labelled `Your challenges` of
   challenge rows (§6.4); a row still being read is a skeleton row; a row
   whose record isn't here is an unread row. Empty and `ownRecordsState !=
   .known`: `OwnUnknown(own)` (§1.4), never `No challenges yet`. Empty:
   `EmptyState` (heading level 3) `No challenges yet` / `Start one with
   friends, or open one someone shares with you.` Left out here: a challenge in a space that is
   **some group row's named challenge** (`group.challenge?.uri == it.uri`,
   it shows under that group); the group's other challenges still list
   here. Items with no record sort last.
   Then **Groups** and **Find a group**, where Atmosphere Groups work (§6.10).
4. **Private groups** (only when spaces are supported, or you hold groups):
   `Section` with the action `New group` (→ New group cover). A list
   labelled `Private groups` of group rows, or the line `No private groups
   yet. Start something together and keep it to a group.` (secondary 600
   `dim`). Then `PrivacyNote(kind: .space(notEncrypted:))` `Only members
   can open a group.` (13/18 500 `ink3`, 8 under the rows).
5. **Starting soon** (only when discovery has items): `h2` `Starting soon`,
   a two-column grid (gap 10) of tinted cards (min height 96, padding
   12/14, radius 20, the label's tint, `ink`): the name (row 800; else `A
   challenge`) and, at the foot, the meta (caption 600 in the label's deep
   ink): `Starts {Sunday 1 November}` (`Groups.longDay`) for an upcoming one
   with a start, else `whenWords(v, now)` (`13 days left`, `Ends today`),
   then, only when `joined > 0`, ` · {1.2k} joined` (`Groups.joinedCount`:
   exact under 1000, then thousands with one decimal below 10k and whole
   from 10k: 1000 → `1k`, 1234 → `1.2k` (`1,2k` in German), 9950 → `10k`, 12345 → `12k`;
   verified with node). Each card →
   `openChallenge(uri, join: true, value:)`. Its colour:
   `challengeColor` with `colorTrackerFor`.
6. **The foot** (`.scrollFoot`, above): the one primary, `Start something
   together` (lg, full) → New challenge cover; a hairline on top; padding
   12/16/max(30, safe area + 12).

### 6.4 The rows

`ChallengeRow.swift` holds `ChallengeRow(item:, now:, myDid:, compact:
Bool = false)` and `UnreadRow(item:, online:, compact: Bool = false)`, used
here and by 12's area page (`ddecb23`: the web exports both from
`Groups.jsx` for `screens/area/Area.jsx`). `compact` draws the row to
`TrackerRow`'s measure so it lines up among an area's tracker rows: a 36 pt
`RowIcon` (the web's `RowIcon size={36}`, TrackerRow's tile) and the
web's `ListRow density="tracker"` (58 pt minimum, padding 7/6, the title
at 700 with or without a subtitle, `ListRow.module.css`
`.trackerDensity`). In Swift these are 10's `ListRow(density: .tracker)`
and `RowIcon(size: 36)`, the web's `ListRow` `density` prop and `RowIcon`
sizes 32 | 36 | 40 (`ui/ListRow.jsx` at `ddecb23`); this spec depends on
10 carrying both (the update log's "For 00 and the README"). Default
(`compact: false`) is unchanged: 40 pt icon, 64 pt row.

**Challenge row** (`ListRow`, 64 pt; `compact` 58):

- title the name (else `Challenge`); subtitle `ChallengeLine` (§1.4) over
  `Groups.rowLine(v, now)` → `RowLine { rule, when, words }` (`words` = rule and
  when joined by ` · `): `Most km in October · 13 days left`, `Every day in
  October · 13 days left`, `Under 20m a day between 1 and 31 October · 13
  days left` (the rule `ruleLine` then `whenWords`; verified with node);
  since `ddecb23` a measured template reads in the viewer's units (`Most mi
  in October · 13 days left` on imperial; 06's `Groups.challengeUnit`,
  never a pin), a workout count in its sport's plural (`Most runs in
  October`, `Reach 12 runs`), a goal on a workout's moving time as hours
  (`Reach 5h`) (§20.2). A
  rule too long for one line wraps rather than cutting off the time, and
  the time stays whole on whichever line it lands (`13 days left`, never
  `13 days…`; WCAG 1.4.10): draw `when` as one unbreakable run (a `Text`
  with `.lineLimit(1)` inside a wrapping layout, or non-breaking spaces).
  VoiceOver reads `words`. The web's `rowSubtitle` is gone (`rowLine`
  replaces it);
- leading `RowIcon(color:)` with `ChallengeIcon(challenge, tracker)`
  (36 pt when `compact`);
- value: joined and the board loading → a 56×14 skeleton; a standing →
  **strong** then rest (`3rd of 6`, `17 of 18 days`, `47.6 km`, `47.6 of
  100 km`; measured, in the viewer's units at the unit's places (07's
  figures: km and mi at 2; a workout's distance column drops trailing
  zeros, `47.6`): `47.60` `km`, `29.58` `of 62.14 mi`; a workout count `5` `of 12 runs`; moving
  time `2h 30m` `of 5h`; 06's `Groups.standingFor`, §20.2); joined with
  nothing to read, or a challenge that stopped counting your tracker
  (`standingFor` is nil when the status is `stopped`, §7.6) → no value and
  a chevron; not joined → `Not joined`;
- the board is the challenge page's (`ChallengeBoardModel`, active only
  when joined), so the row and the page agree; → `.challenge(uri:)`.

**Unread row** (a joined challenge whose record isn't here): leading a
neutral trophy `RowIcon` (36 pt when `compact`, the row at the tracker
measure); missing → title `A challenge that’s gone`,
subtitle `It was deleted. Open it to take it off your list.`; unreachable →
title `A challenge you joined`, subtitle online `Its host didn’t answer.
Open it to try again or remove it.`, offline `It needs a connection to
load. Open it to remove it.` → `.challenge(uri:)` (its unavailable page
offers the removal, §7.13).

**Group row**: title the name (else `A private group`); subtitle
`Groups.groupLine({ members, together, running })`, wrapping as
`ChallengeLine` does: the parts
`{n} member(s)` (only when the count is known and above 0) and `together
|| running`, joined by ` · `, e.g. `4 members · 268 km together`
(decision D-9: a combined total with no target; `togetherWords` sums the
board when the goal adds up: never for a streak, a range, a mean or a
project; measured, in the viewer's units, `361 km together` / `224 mi
together`; a workout count `8 runs together`, §20.2), `4 members · {the row challenge's name}` (`running` is the name
only while that challenge hasn't ended), or just `4 members`. Only when
that line is empty, there is no row challenge and `challengesState !=
loading` does it read `Nothing running yet`; empty → no subtitle. Leading a
neutral `RowIcon` with an 18 pt lock; → `.group(uri:)`. The row's
`GroupBoardModel` reads the board of the row's challenge.

**Swipe actions** (native addition): none on these rows (leaving or
deleting asks on the challenge page).

### 6.5 iPad layout

`PageColumns`: the main column holds `Your challenges`, `Groups` and `Find a
group` (§6.10) and `Private groups` as surface `Card`s (`pad: list`; the groups card carries the `New group`
action and the space note), gap 24; the rail, labelled `Start something
together`, holds first a sunken start `Card`: the line (body 600 `ink2`) `A
challenge with anyone on Bluesky, or a private group with people you
invite.` (spaces unsupported: `A challenge with anyone on Bluesky.`) and
the `Start something together` button (md), then `Starting soon` (a
one-column stack of the same tinted cards, only with items), so Starting
soon landing never moves the primary. No foot; the tab bar/sidebar stays.

### 6.6 A private group's page (`GroupPage.jsx`; not drawn, D12's rows)

**Entry**: `.group(uri:)` from a group row, the carousel card, Private
spaces' group rows, New group (with an optional handoff `{ add: [person],
name }` from a group that was made but not finished).

**Model** (`GroupPageModel`, port of `useGroup(uri, now)`): the group row
from `GroupRowsModel`, re-reading its members and its challenges
(`force`) when the page opens online. `owner` = the space URI's authority
is you. The owner's descriptor folder (in the store) names it until the
label read lands; `unnamed` = owner, no label, no descriptor, store ready.

**Not found**: while the spaces are still being checked: title `A private
group`, `LoadingRegion` `Loading the group`; otherwise title `This group
isn’t open to you`, `EmptyState` (live) `It isn’t one of your groups` / `It
may have been deleted, or you were taken out of it.` with the action
`Groups and challenges` (secondary) → `.groups`.

**Head**: back `Groups and challenges`; kicker `Private group · {4
members}` (else `Private group`); title the name (else `A private group`);
when `unnamed`, a trailing `Name it` (secondary sm) in the navigation bar
→ the name sheet; offline it stays in reach in its disabled look, named
`Name it (needs a connection)`, and a press toasts `Naming it needs a
connection.` (info).

Offline, every control that changes the group (Name it, Remove, Add
people, Delete, the sheets' primaries) works this way (§1.3): in reach, its
reason beside it or in a toast, never a bare disabled button.

**Challenges** (`Section`/iPad `Card` titled `Challenges`):

- none and loading → `LoadingRegion` `Loading the group’s challenges`;
  none and a read error → `ReadFailed` `Couldn’t load its challenges.` with
  Try again → `GroupPageModel.retry()` (reads the members and the
  challenges again), offline `Its challenges need a connection.`; none →
  `Nothing running yet.`
- a list labelled `The group’s challenges`, each item:
  - the challenge row (as §6.4, as a non-list `div`): title, subtitle
    `ChallengeLine`, icon (the colour and glyph from the tracker you count it
    with), value your place `{2nd} of {3}` (`groupPlace`: only on a board of
    2+ with your figure), else a chevron; → `.challenge(uri:)`;
  - under it, the board foot:
    - ended and not asked: a text button `See how it ended` (accessible
      `See how {name} ended`); asking reads its board (an ended one is read
      only when asked);
    - loading and no rows: `LoadingRegion` `Loading the standings for
      {name}` (two lines);
    - no rows: read error → `ReadFailed` `Couldn’t load its standings.`
      with Try again → the board's `retry()` (busy while it loads),
      offline `Its standings need a connection.`; else `Nobody in the group
      has joined it yet.`
    - rows: when 2+ rows and any has a figure, compact `Standings` (label
      `Standings, {name}`, colour, unit unless time: since `ddecb23`
      `Groups.challengeUnit(v)`, the viewer's unit for a measured template
      (`km`, `mi`), else the template's own words; a member's row links
      their tracker in the group (`GroupBoardRow.trackerURI`), else their
      profile) and the line
      `SpacesView.boardLine(ranked, v)` (`103 km together. Totals in km, from
      each person’s tracker for this challenge.`; measured, in the viewer's
      units through 06's `togetherWords` and `boardNote`: `224 mi
      together. Totals in mi, …` on imperial, §20.2); one row → yours `Only you
      so far. The standings show once someone else joins.`, else `One
      member has joined so far.`; several without figures → `Nobody has
      logged anything for it yet.`; `partial` adds `Some members’ servers
      didn’t answer, so someone may be missing.`
- owner: `Start one in this group` (secondary sm, plus) →
  `openNewChallenge(group: uri)`.

**Members** (`Section`/`Card` `Members`). The owner reads its own host's list;
anyone else in the group reads the one it publishes to its members, which every
group made since the live form does (`loadMembers`, 02 §1.17):

- members unread: before the first read `LoadingRegion` `Loading the
  members`; after: `ReadFailed` `Couldn’t load the members.` with Try
  again → `GroupModel.retry()`, offline `The members need a connection.`, for
  the owner, and for anyone else whose read failed (`didMembersFail`); others
  `Only the group’s owner can see who’s in it.`, where a whole read found none
  published. The web says that of a failed read too (`web-faults.md` Y)
- a list read before stays when a later read fails
- a list labelled `Members`: you → title `You`, leading the ink avatar
  `You`, no link; others → title the display name or `@handle` (else `A
  member`), subtitle `@handle` when named, 36 pt avatar, → profile; value
  `Owner` on the space's authority; owner sees trailing three
  dots (`MoreMenu`, `More for {name}`; offline in reach, its hint the line below)
  holding `Remove from group` (close glyph, destructive; offline a toast,
  `Changing who’s in it needs a connection.`) → the remove confirm. Native: also a swipe action `Remove` (destructive) for
  the owner.
- owner: `Add people` (secondary sm, invite glyph) → the add sheet; under
  it a status line, empty online, offline `Changing who’s in it needs a
  connection.` (the hint of Add people and everyone's three dots; a press toasts the
  same words); others: `Only the group’s owner can add or remove people.`

**The note**: `PrivacyNote(kind: .space)` `Only members can open a group.`
(phone: after Members; iPad: in the rail card).

**Delete** (owner): `Delete the group` (secondary, xmark; phone lg full,
iPad md) → the delete confirm; under it a status line, offline `Deleting
the group needs a connection.` (its hint; a press offline toasts it and
opens nothing). Leaving a group you don't
own isn't offered (Spaces has no "leave").

**iPad**: main column (Challenges, Members as cards) and a rail labelled
`About this group` with a card holding the note and Delete.

**Sheets**:

- **Add people** (opens at once when a handoff carries people): title `Add
  people to {name | the group}`, message `They can open the group and
  everything in it, and join its challenges.`; body `PeoplePicker(label:
  "Who to add", verb: "Add", exclude: current members)` (focus the search
  on open unless touch) and `PrivacyNote(.space)` `Members can open the group
  and everything in it.`; foot `Cancel` / `Add them` (busy `Adding`;
  disabled with nobody; offline with people picked in reach, its hint the
  line `Adding people needs a connection.` shown under the picker, and a
  press toasts the same words, info). Send: `addMember(space, did)` for each
  (NET, `spaceStore` toasts its own failures: the server's message, else
  `Couldn’t add that member.`); toast, only when at least one was added,
  `{name} is in {group} now.` (one: the person who went in, not the first
  picked; `spacesView.js#addedWords`) or `{n} people are in {group} now.` (`{group}` the
  name, else `the group`); then the picks clear and the sheet closes, even
  when nobody was added; Cancel/close also clears the picks.
- **Name the group**: title `Name the group`; a `Field` `Name`, max 100
  (no placeholder), prefilled from the handoff; error `Give the group a
  name.` on save with nothing (checked first, offline too); offline line
  `Naming it needs a connection.` (the primary's hint); foot `Cancel` /
  `Save the name` (busy `Saving`; offline in reach, a press toasting
  `Naming it needs a connection.`). `nameGroup(uri, { name: trimmed, clipped to 100 })` (NET);
  toast `It’s called {name} now.`; `spaceStore` toasts a failure itself
  (`Couldn’t name the group.`, error).
- **Remove confirm**: title `Remove {name} from {group}?`, message `They
  can’t open the group any more. What their apps have already synced can’t
  be recalled.`, buttons `Keep them` / `Remove` (busy `Removing`); offline
  the body adds the line `Removing them needs a connection.` (the primary's
  hint) and a press toasts it. `spaceStore.removeMember` (NET); toast `{name} is out of {group}.`; a
  failure toasts the server's message, else `Couldn’t remove that
  member.` (from `spaceStore`).
- **Delete confirm**: title `Delete {group}?`, message and button from
  `SpacesView.deleteGroupWords(trackers: yours in the space with their entry
  counts)`: no trackers → `Everyone loses access to the group, its
  challenges and what they keep in it. What their apps have already synced
  can’t be recalled.` / `Delete`; one → `Your tracker in it, {Run}, goes
  too, with its {12 entries}. Everyone else loses access to the group, its
  challenges and what they keep in it. What their apps have already synced
  can’t be recalled.` / `Delete it and 1 tracker`; several → `Your {3}
  trackers in it ({Run, Swim and Bike} | {a, b, c and 2 more}) go too, with
  their {n entries}. …` / `Delete it and {3} trackers`. The `, with
  its/their {n} entr(y|ies)` clause is left out when the entries total 0;
  a nameless tracker reads `Untitled` (verified with node). Keep button
  `Keep it`; busy `Deleting`; offline the body adds `Deleting the group
  needs a connection.` and a press toasts it. `deleteGroup(uri)` (NET;
  `spaceStore` toasts `Couldn’t delete the space.` on failure); toast
  `{group} is deleted.`; then back (`goBack`, `.groups` under a link's).

### 6.7 New group (`NewGroup.jsx`, `NewAtGroupForm.jsx`; a flow)

Two kinds of group since D-34. What follows is the private one, up to "A group
of its own".

**Entry**: `/friends/groups/new-group` → `FlowRoute.newGroup`, a
`fullScreenCover` with `FocusScreen` (file 11 §2.5): bar title `New group`,
exit `Cancel` (accessible `Cancel the new group`) or, on the state pages,
`Close`. Leaving (exit) goes back where it was opened, or to `.groups` when
cold.

**Model** (`NewGroupModel`): draft `{ name, members: [person] }`;
`SpacesView.spaceGate(spaceStore.gateInput, online:)`; `newGroupProblem`, `newGroupWhy`,
`cleanGroupDraft`; create = `spaceStore.createGroupSteps(clean, resume)`
(NET: the space, each person (you first), then its name); outcomes per
`SpacesView.afterFailedCreate` and `halfMadeWords`.

**States** (each a centred page: an `h1`, one lede, a foot with a status
line (announced) and the actions):

| State | Title | Lede | Status (foot) | Actions |
|---|---|---|---|---|
| spaces not known yet (cold link) | `Make a private group` | `LoadingRegion` `Checking whether private spaces work on this account` | | |
| the check had no answer | `Couldn’t check whether groups work here` | `spaceGate.line` (+ ` {after}`): online `The check didn’t get an answer. Check again in a moment.` (+ ` If it keeps happening, sign out and back in.` when refused); offline `You’re offline. Checking needs a connection.` | after a check: `Still no answer. Try again in a moment.` | `Check again` (busy `Checking`, disabled offline) → `refreshSpaces(force: true)` |
| spaces off here | `Groups aren’t available here` | `A group is a private space, and private spaces don’t work on this account yet.` | | `See why` → replace with `.spaces` (§16) |
| made, not finished | `The group is made, but not finished` | `halfMadeWords` (below) | offline `You’re offline. Finishing it needs a connection.`; after a retry `It still didn’t finish. Try again in a moment.` | `Open it as it is` (secondary) → `.group(uri:, handoff: { add: the people not added, name: when unnamed })`; `Finish it` (busy `Finishing`, disabled offline) |
| couldn't tell whether it was made | `Couldn’t tell whether it was made` | `The answer didn’t come back. Check again before trying once more, so you don’t end up with two groups.` | offline `You’re offline. Checking needs a connection.`; after a check `Still couldn’t tell. Try again in a moment.` | `Check again` (busy `Checking`) |

`halfMadeWords`: name failed → picked people → `Everyone you picked is in
it, but its name didn’t save, so it shows as “A private group” for now.`,
none picked → `It’s made, but its name didn’t save, so it shows as “A
private group” for now.`; stopped with nobody left → `Setting it up stopped
part way, so it has no name yet.`; else `Adding people stopped part way, so
{the person you picked isn’t | the {n} people you picked aren’t | {k} of the
{n} people you picked {isn’t|aren’t}} in it yet, and it has no name yet.`

**The form** (phone: one column; iPad: the form max 520 beside a preview):

- `h1` `Make a private group` (32/36 phone, 36/42 iPad).
- `Field` `Name`, max 100, no placeholder (the web dropped `Morning run
  crew`), no autocomplete; error (after a try) `Give the group a name.`
- `PeoplePicker(label: "Who’s in it", verb: "Add", hint: "You’re in it. You
  can add people later too.")`.
- `PrivacyNote(.space)` `Members can open the group and everything in it.`
- Foot (sticky; a hairline): the why line (announced, `newGroupWhy`):
  unsupported `Groups need private spaces, which aren’t available on this
  account.`; offline (from the start) `You’re offline. Making a group needs
  a connection.`; after a create that made nothing `Nothing was made. Try
  again.`; never the missing name (the field says it). The primary
  `Create {name}` (else `Create the group`), busy `Creating`, disabled
  offline, `Return` key hint on iPad; with a problem it marks the field and
  focuses it.
- iPad preview (`How it will look`): a card with the group's row (title the
  name, subtitle `Yours · {n} members` via `groupRowWords(mine: true,
  members: 1 + picks)`, lock icon) or `Give it a name to see it here.`
- Success: toast `{name} is ready.` and replace with `.group(uri:)`. Someone
  picked while it was being made waits in the group's Add people (the web's
  too now, `groupMaking.js#late`).
- **Leave guard** (exit with a name or people chosen, before it is made):
  `ConfirmSheet` title `Leave without making {name}?` (else `Leave without
  making it?`), message `What you’ve set up so far isn’t kept.`, buttons
  `Keep going` / `Leave`; its close button is named `Keep setting it up`.

**Which kind** (`NewAtGroupModel`; `AtGroupKind`): under the `h1`, a
`ChoiceGroup` `What kind of group`: `A group of its own` and `A private group`,
each with its line, shown only where the app's group host has said where a group
can be made (`hasKinds`; `AtGroupStore.loadHost`, asked once groups are known to
work here and there is a connection). Without a host there is the private form
and nothing to choose. The page's own gate (spaces not known, off) comes before
both. Each kind keeps its draft while the other is chosen, and the kind can't
change while one is being made.

`page` is `.form(kind)`, `.checking` or `.failed(busy:)`. The last two show only
where a group of its own was asked for by whoever opened the page and the host
hasn't answered: `Asking the group host`, then `Couldn’t reach the group host.`
(offline `Making a group needs a connection.`) with `Try again`; it also asks
again by itself once there is a connection. The web shows the private form
meanwhile and swaps it under whoever is typing, or leaves it there for good
(C-294), so it has no words for either. The model is made as the page opens, with
the kind the way in asked for (`RouteHints.takeNewGroupKind()`: `Groups`' New
group and `?kind=own`), else a private one.

**A group of its own** (`NewAtGroupState`): `h1` `Make a group`; `Name`;
`Address` (made from the name until it is typed in, lower case, under it `Its
handle: {address}.{domain}`); `About it (optional)`; `Who can join`; the checkbox
`Anyone can see its name and about` with its line; the note `It lives on {host}.
What’s in it is for its members.` over `SpaceCopy.notEncrypted`. The foot's line
is `why`: offline first, then the host's refusal, then the field that is wrong
once Make was pressed. `create()` answers `.fix(.name | .address)`, focus going
to it (an address that is taken, or an address or a name that isn't allowed
here, comes back to its own field, with everything typed still there:
`HandleTaken` and `InvalidHandle` to the address, `NameNotAllowed` to the name;
web D-48; a start the server refuses, `NoGroupRoom`, comes back to the form with
the server's own words, web D-73), `.open(did:)` after the toast `{name} is
made.`, on to the group's page, or `.stay`. A second press while one is out does
nothing. There is no half-made page: a try after a lost answer finds the address
taken. Leaving asks by the group's own name (`leaveTitle`).

On a phone and on iPad it is one column, 520 pt at most, with no preview; the two
kinds are one page, so the choice stays put as the rest changes under it. Return
goes from the name to the address and no further, since more is asked below; with
a keyboard attached, anywhere else on the page it is Make. Who can join's three
have a title alone, centred in its card. Only the kind showing asks before the
page is left, as on the web. Making it replaces the form with the group's page.
Offline the button is off, and the line says why.

### 6.8 `PeoplePicker` (`PeoplePicker.jsx`)

For inviting to a challenge and adding to a group. Value `[{ did, handle,
displayName }]`, max 50.

- `FieldLabel` (`label`), an optional hint line (caption, described-by), the
  chosen as removable chips (a list labelled `Invited` when `verb` is
  `Invite`, else `To add`; `Chip(.neutral, .lg)` showing the display name
  or `@handle`, remove button `Remove {name}`; removing moves focus to the
  next chip, else the previous, else the search field).
- `SearchField` (labelled `label`), placeholder `Find people by name or
  handle`, disabled when full; Return adds the top match (never submits the
  page); `ActorSearch(limit: 6, minLength: 1)` with `exclude` = chosen +
  `exclude` + `BlockSet.both` + you; nothing is searched offline. A
  hardware keyboard's ↓ moves from the field into the matches, ↑/↓ move
  between them, and ↑ from the first goes back to the field.
- A status line (always mounted, announced; the field's described-by while
  it says something): offline `Finding people needs a connection.`; a
  search that didn't answer (online, a query, `failed`) the alert icon and
  `Couldn’t search just now.`, then a text sm `Try again` (busy `Searching
  again`) → `retry()` (the same words asked again; once it answers and the
  button goes, focus goes back to the search field, since the picker may
  sit in a sheet); a settled empty search `Nobody matches that yet.`.
- A second, hidden status (outside the layout, so it never moves the rows)
  says what the screen shows without words, while the status line says
  nothing: `Searching` while a query is loading; `{n} person found` /
  `{n} people found` once matches land; after an add `{name} added, {n}
  invited` (verb `Invite`) or `{name} added, {n} to add` (else), `n` the
  chosen count after it; after a remove `{name} removed` (`name` the display
  name, else `@handle`). An add or remove is said once: typing clears it.
- Matches (online, query, results): a list labelled `Matches`, rows (md):
  title the display name or `@handle`, subtitle `@handle` when named, 36 pt
  avatar, no chevron; each row is named by its words with the verb first
  (`{verb} {name} @{handle}`, e.g. `Invite Mira Okafor @mira.bsky.social`:
  WCAG 2.5.3, the visible words inside the name; port: the label
  `"{verb} " + title`, the subtitle as the value); tap adds it, clears the
  query and refocuses the field.

### 6.9 `ChallengeIcon` (`ChallengeIcon.jsx`)

The emoji a challenge leads with (web D-37: `Groups.challengeEmoji(v,
trackerEmoji:)`, read through `ChallengeRowReading.emoji`): 🏆 for a race,
the counted tracker's own emoji for a streak; without a tracker, a streak
wears the emoji its own setup makes (`TrackerGlyph.emoji(for:
TrackerGlyph.challengeAsTracker(v))`). Drawn as `RowIcon(emoji:, color:)`
on the challenge's tint. Decorative (`.accessibilityHidden(true)`). Until
D-37 it was a line glyph (`challengeGlyph`: a trophy, or the tracker's).

### 6.10 An Atmosphere Group (`AtGroupsSection.jsx`, `AtGroupPage.jsx`, `useAtGroups.js`; not drawn)

The words are 06's (`AtGroupsList`, `AtGroupPage`), the groups and every write
02 §2.23a's `AtGroupStore`, which toasts what fails. The models say what went
well, to the account that asked. Everything goes over the network at once:
offline a press toasts why (info) and opens nothing. Where they differ from the
web is 00 C-294.

**`AtGroupsListModel`**: Groups and challenges' `Groups`, over the private ones.

- `isShown`: false until the server and the host say groups work here.
- `body`: `rows` (yours: name, picture, `Admin · 12 members`, `Let you in:
  confirm it`), else `loading`, `failed` or `none`. Waiting for a signal is
  `failed`, whose line says so. A group whose own list was read and hasn't you
  is left out, though your host may go on listing it (web-faults AQ). `invites`
  (`Invited you: ` and how the message begins, cut at a word by 90 characters) and
  `found` (Find a group: at most 8, never yours, one that invited you or one you
  blocked) stand on their own, and stay up while they are read again.
- `needsGrant`: the sign-in is from before groups.
- `start()` reads the groups again; `refresh()` is the pull. How many are in each
  is read then too, and after that as it comes: a row says the count last read,
  or none (00 C-331).
- Join a group: `isJoining`, `typed`, `problem` (once it was tried) and
  `openTyped()`, the handle to open the page by, or nil with focus back in the
  field.

It is drawn as two of the page's sections, between Your challenges and Private
groups (`AtGroupsSection`): `Groups`, with `New group` at its head (opening the
form for a group of its own) and `Join a group` under its rows, and `Find a
group`, there only with someone in it. A row is a `ListRow` with the group's
picture at 40, its name and its line, on as many lines as a stranger's message
takes. `Join a group` is a sheet (`OpenGroupSheet`): `The group’s handle`, and
`Open it`, which Return presses too. It opens the page and joins nothing, so it
needs no connection. Pulling down reads them again.

**`AtGroupPageModel`** (`ref:` a handle or a DID; `retry()` reads it all again,
its challenges too, as being back online does after something failed):

- `body`: `off(hostLacksSpaces:)`, `notFound`, `unreached`, or `page`, which holds
  the group's place while it loads. One of yours opens at once by a handle this
  device knows; any other is looked up (`isLooking`).
- The head: `head` (`loading`, `failed`, `ready`), `title`, `kicker`, `name`,
  `handle`, `avatarCid`, `about`, `site`, `policyLabel`.
- `standing` (`AtGroupPage.Standing`) has the button, its line and its busy word;
  `showsJoin` says whether they are drawn, `joinWaits` the line for no signal.
  It is `reading` for one of yours whose list isn't in, unless its host says that
  list isn't yours to read: it answers so once it has put someone out. Until then
  the page speaks as to a member (`countsAsMember`, as `atgroups.js`'s): its join
  policy under the handle, and `note`'s `Only the group’s members can open what’s
  in it.`
- `press()` does what the button says. Ask to join opens its sheet (`.ask`, with
  `message`), and `sendRequest()` closes it only once the group has the request.
  `turnDown()` is an invite's other answer.
- `challenges`: nil outside the group, `noTracking(canSetUp:)`, or the tracker
  space's, ordered and folded as §6.2's, each with its board (`GroupBoardModel`,
  §7.3). Anyone in the group may start one.
- `membersState`, `members` (those who said yes; `mayRoles` and `mayRemove` for
  whoever is signed in as the group), `unconfirmed` (for whoever lets people in;
  never one whose word wasn't read), `isPartial`, `rules`. The list waits for
  everyone's to be read, which the page asks for as it opens (00 C-331); its
  roles, its rules and the button don't.
- `requests`: nil for whoever may not answer them; `loading`, `failed`, or the
  people waiting. `letIn` and `turnAway`, one of them at a time (`answering`).
- `run`: nil where your roles run nothing; `loading`, `failed`, `signIn`, or the
  rows. `signIn()`, `signOut()`, and `setUp()`, which signs in first where that is
  needed and makes nothing when the sign-in doesn't come through. A sign-in the
  person closes says nothing.
- `doing`: the one thing under way. `sheet`: `ask`, a row of Run the group,
  `memberRoles`, or a question (`confirm`). A sheet closes by itself when what it
  was for is gone: the person, the role, the group. Being signed out as the group
  closes none, so nothing typed is lost.
- `carryOut(_:)` answers a question: true when the page gives way, after leaving
  or deleting. Until it has gone it shows the group as it was. A question whose
  answer failed stays, to try again.

Suites: `AtGroupsListModelTests`, `AtGroupPageModelTests` (every action again with
the account gone while its answer is out) and `AtGroupSpacesTests` (what the
other screens make of its space), over `AtGroupPageRig`.

#### What is drawn

On a phone one column: the head, Challenges, Waiting to join, Members, Rules, Run
the group, the note, `Leave the group`, the beta line. On iPad the main column
has the head, Challenges, Members and Rules, and the rail (`About this group`)
one card with Waiting to join and Run the group, where either is
there, and one with the note, the beta line and Leave. No section draws its own
card inside the rail's (`GroupsSection(carded: false)`); Rules has none anywhere,
as the web's. Outside the group there are the head with its joining, the note
and the beta line.

- **The head**: `GroupFace` at 60 beside the handle, the about, the website and
  how people join; over them at the accessibility sizes. The website is a link
  that opens in the browser. Joining: its button, `Turn down` beside it for an
  invite, and the line under them.
- **The group's picture** is read as the person, over the backend, and kept in
  memory only (C-293); until it is there, and where there is none, the initials.
  VoiceOver passes it by: the name is beside it.
- **Strangers' words** (the names, the about, the messages, the rules, the
  roles) are drawn as they stand: no Markdown, no link, on as many lines as they
  take. A page titled by the group's handle breaks it before a dot, as every
  `SubPageHeader` now does.
- **Challenges** are the private page's own rows (`GroupChallengeList`); anyone in
  the group has `Start one in this group`.
- **Members**: a row opens the person's page; for whoever may, three
  dots at its end (under the name at the accessibility sizes, as any row's control;
  `MoreMenu`, `More for {name}`) hold `Change roles` (edit glyph) and,
  set apart, `Remove from group` (close glyph, destructive), as on the web, and
  Remove is a swipe too. Nobody's dots are on your own row.
- **Waiting to join**: the person, their message, and under them `Let in` and
  `Turn down`, so the message keeps the row's width.
- **More** has one item, `Report the group`, for whoever doesn't run it (C-298).
  It isn't there while your place in the group is still being read.
- **Offline** nothing is taken away. A press says why it waits, the hint says so
  to VoiceOver, and joining and leaving say it in a line.
- **VoiceOver's place**: an answered request moves it to the next `Let in`, else to
  `Nobody is waiting to join.`; a member taken out, to the next person's three dots, else the title;
  joining and turning down, to the title, as the button goes; signing in as the group,
  to the first of its rows.
- A page the group has left goes back to where it was opened from (C-270), once
  the answer is in and only if it is still the page showing (C-269). Where another
  page has come over it, it stays and says how things are now (`stay(after:)`).
- One group's page may be opened from another's: it is a page of its own, and
  keeps nothing of the first (`.id` in `RouteDestination`).

`-sheet group:<name>/<sheet>` opens any of its sheets in a preview
(`PreviewSheet.OverGroup`).

#### The sheets over it

One model each, over an `AtGroupDesk`: the group as the store holds it, what your
roles let you do there, the read the sheet opens on, and one write at a time.
All are `AtGroupSheetModel`s: `start()` as the sheet opens and `stop()` as it
goes, `words` (title, line, button), and

- `phase`: `.reading`; `.failed(busy:)`, with `Try again` (`retry()`), read again
  by itself once there is a connection; `.ready`. Nothing is chosen, and nothing
  can be saved, before `.ready`: a sheet never shows a default as if it had been
  read. What was changed in the sheet is kept apart from what was read, so a read
  that lands late undoes nothing.
- `isSaving`: a second press does nothing. `waits` (offline): the press says
  `This needs a connection.` and sends nothing.
- `isOver`: the sheet closes. The role that allowed it, the group or the account
  went; or, before what it opens on was read, you turned out to be signed out as
  the group, said once (`Sign in as the group first.`). Signed out later it
  stays, with what was typed, and a save says why it can't go.
- A save that lands says its words and closes the sheet (`.close`); one the host
  refused is said by the store, in the host's words, and the sheet stays as it
  was (`.stay`); so is one whose member, role or rule has gone meanwhile, or whose
  new role's name was taken (02 §2.23a has the words); a wrong field is marked,
  and focus goes to it (`.fix(field)`).
  An answer that comes back to another account says nothing.
- Only what was changed in the sheet is saved, over what the group says at that
  moment (00 C-297): each model hands the store what it opened on beside what it
  is to be.

| Model | Sheet | Reads first | Offered to whoever may |
|---|---|---|---|
| `AtGroupDetailsModel` | name, picture, about, website | the profile | edit the profile |
| `AtGroupJoinPolicyModel` | Who can join | the profile | edit how people join |
| `AtGroupVisibilityModel` | Who can see its name and about | its meta space's policy | change who sees it |
| `AtGroupListingModel` | Who can find it | its declaration | change who sees it |
| `AtGroupTrackingModel` | Who takes part in tracking | its tracker space's policy | configure that space |
| `AtGroupMemberRolesModel` | a member's roles | | give roles |
| `AtGroupRolesModel` | Roles, and one role | what the host lets you give | edit or give roles |
| `AtGroupRulesModel` | Rules, their order, and one rule | | edit rules |
| `AtGroupInvitesModel` | Invite people | | invite |
| `AtGroupInvitesOutModel` | Invites waiting | the invites, each time it opens | invite |

- **Details**: `pick(_:)` makes a picked picture ready, Save waiting for it; the
  last one picked counts. A website that is no web address isn't shown, and a
  save that doesn't touch the field leaves it there.
- **Who can join**: a policy the app doesn't know leaves nothing chosen. Save is
  off until something else than what is so now is chosen, here and in the next
  two.
- **Tracking**: with no role ticked it says `Pick at least one role, or nobody
  can take part.` and sends nothing.
- **Roles**: the list and the editor are two pages of one sheet (`page`; the
  editor's back drops the draft). The capabilities wait (`isAsking`, `Reading its
  settings`) until the host was asked what you may give; where it doesn't say,
  your own roles do. `Every role` ticked hides the rest of `Which roles it can
  give`. A role that is given to someone can't be removed, with the reason under
  the button. A save closes only the editor it was made in.
- **Rules**: three pages of one sheet (`page`): the list, `Change the order`, which
  takes two rules (`hasOrder`), and the editor, which removes its rule too.
  `ordered` is the order as it was left here (`move(_:by:)`, `drop(_:before:)`,
  which answer the words for VoiceOver): this device's alone until `saveOrder()`
  sends it, once it isn't the list's any more (`canSaveOrder`). Back drops it. One
  refused stays as it was left, and can be sent again even where the list has come to
  read as it does. A rule that has gone since leaves it, and a new one comes after the
  others; with one rule left the list comes back.
- **Invite people**: held by the page, so who was picked and the message last
  while it is open. They are invited one at a time; where one couldn't be, those
  before are said (`AtGroupAdmin.invited`) and the sheet stays with the rest. Who
  is already in the group is neither offered nor kept. Ask to join is the page's
  own (`sendRequest()`).
- **Invites waiting**: `No invites waiting.` only from an answer of now. A host
  that doesn't list them, or not to you, is `.refused`, with its line and no Try
  again.

##### What is drawn in them

`AtGroupSheets.swift` (what changes one thing or one person),
`AtGroupAudienceSheets.swift` (who sees it, finds it and takes part),
`AtGroupRoleSheets.swift` and `AtGroupRuleSheets.swift`, over
`AtGroupSheetParts.swift`: `GroupSettingSheet` is the frame of a sheet with one
press, `GroupSheetPages` that of the two with an editor, `GroupSheetGo` the press.
All stand in `SheetScaffold`: from the foot of a phone, a dialog on an iPad.

- **Phases**: grey lines while it is read (to VoiceOver `Reading its
  settings`, `Reading whether it’s listed`, `Reading who takes part` or `Loading the
  invites`); `GroupReadFailed`
  with Try again, busy while it runs; then what is chosen. Save can't be pressed
  before that.
- **The foot**: Cancel, and the press, busy in its own word. While it runs the ×
  is off and Cancel isn't. Roles and Rules have Done and `New role` or `Add a
  rule`, their editors and the rules' order Back and the press; Invites waiting has
  Done alone.
- **Offline** the sheet says `This needs a connection.` under what it holds, and
  every button that sends something is grey, still in reach, with that for its
  hint. The lists of roles and rules send nothing, so they don't say it, and open
  their pages all the same.
- **Closing** with something typed drops it without asking, as the app's other
  sheets and the web's do. A New group's flow is what asks (§6.7).
- **A wrong field** has its problem under it, and takes the keyboard. The sheet
  scrolls until the problem shows too, over the keyboard (10 §9.7).
- **A list, its editor and the rules' order** are each a sheet of their own title in
  the one that is up; VoiceOver starts at the new title (`SheetTitleFocus`, 10 §9.7).
  An invite taken back goes on to the next Take back, else to `No invites waiting.`
- **What changes a group is a filled button** (secondary; sm but for the head's `Turn
  down`), as on the web: `Turn down`, `Take back`, `Sign out as the group`, `Delete the
  group`. A `text` one only reads again: Search again, See how it ended.
- **Details**: the picture at 60 beside its button, over it at the accessibility
  sizes; a picked one stands there at once.
- **Roles to tick** are a `CheckboxList` (`RoleBoxes`); one that isn't yours to give
  is drawn off. In the role editor `What it can do` is grey lines until the host
  has said what you may give.
- **Remove this role and Remove this rule** (`GroupSheetRemove`) stand under their
  editor's fields: secondary, small, as wide as their words, never red. One press.
- **Rules**: a rule is its title, its text under it and a chevron, and opens its
  editor; nothing else stands on it. From two rules on, `Change the order` is under
  the list, drawn as Remove is.
- **Change the order**: a rule is its title alone, with two round buttons at its end
  (`Move Be kind up`, `Move Be kind down`), the check-ins' own (`MoveButtons`, 11);
  under it at the accessibility sizes. The rest is as an area's Edit has it (12 §3.5):
  at either end the button stays in reach, grey, with the rule's place for its hint,
  and does nothing; a rule held is dragged; and VoiceOver reads its place with it
  ("2 of 5"), moves it from the row's actions too, stays with the button that moved
  it and hears where it went ("Be kind moved to 2 of 5.").
- The keyboard comes by itself only with one attached (Invite people's search, a
  rule's title).

A preview reaches them all: `-sheet group:longrun/<sheet> -group-session`,
`-groups error` and `-groups hold` for a read that fails or never ends, `-offline 8`
for a sheet that is open as the network goes (`-offline told` where a test says when).

Suites: `AtGroupSheetModelsTests` (every press again refused, pressed twice,
offline, with the account gone while its answer is out, and with the role gone),
`AtGroupRolesModelTests`, `AtGroupRulesModelTests`, `AtGroupInvitesModelTests` and
`NewAtGroupModelTests` (§6.7), over `AtGroupSheetRig`. In the simulator,
`AtGroupsUITests` has the list, the page, every sheet, New group's form (§6.7), a
challenge in a group (§8.4), and Friends and Notifications where one is met.

---

## 7. A challenge (`screens/challenge/*`; D13, D14)

### 7.1 Entry

`/challenge/:did/:rkey`, or a challenge's record permalink (old links, and
every challenge in a space: `/space/…`), via `RouteParser.recordTarget`.
From a Groups row, a Friends card, Starting soon (with `join`), the
featured card (with `join`), a notification (invite, join), Home's rail
(file 11), New challenge's done step. Tab: Friends; a cold link builds
`[.groups, .challenge]`. The hint value (from a card) paints the page while
the record is read; `join: true` opens the join sheet once, if you can join
(then the request is forgotten), and only once `ownRecordsState` is
`.known` (you may be in it already), never signed out.

A record permalink whose handle didn't resolve (§1.2): the state page
(title `Challenge`) with `UnresolvedLink(status, retry: RecordUriState.retry, what:
"challenge")`, its action when no account has the handle: signed in
`Groups and challenges` (secondary sm → `.groups`), signed out `What is
Ethogram?` (secondary sm → the landing) unless the back slot already is
that link. Signed out, a challenge in a group's space is never read (a
space read needs a session): it is the unavailable page's `members` case
(§7.13). Signed out the store never loads, so the loading test below drops
"the store not ready".

### 7.2 Reading the record (`ChallengeReads`, port of `useChallengeRecord` + `useGroupsChallenges`)

- Yours: from the store (`challenges`).
- Someone else's public one: `getRecordFromPds(did, collection, rkey)`
  (PDS). A 400/404 answer means **gone** (`missing`); anything else (offline,
  PLC or host not answering) is **unreachable** for now and is tried again
  next time. Public challenges read are kept on this device per account
  (they are public records) so a joined one opens offline.
- One in a group space: read across the group's members
  (`GroupChallenges.load(space)`, the one copy the page, the lists and Home
  show: 00 C-247); only a whole, successful read of the group says it is
  gone, and a partial one keeps what it had before and couldn't read again.
- One read per URI per session unless `retry()`; deduped while in flight.
- `{ challenge, local, loading, missing, unreachable, members, retry }`:
  `members` is true when signed out and the URI is in a space (nothing is
  read; only its members can read it, once signed in).

**Page state**: no URI, or loading with nothing to show, or (not found yet
and the store not ready) → the loading state: title `Challenge`,
`LoadingRegion` `Loading the challenge` (three lines). Nothing and not
loading → the unavailable page (§7.13). Else the page.

### 7.3 The board (`ChallengeBoardModel`, port of `useChallengeBoard`; shared with Groups' rows, Friends' cards and Home's rail)

Inputs: the challenge, `myDid`, `joined`, the tracker you count it with,
`active` (false reads nothing), `now`. Output `{ kind: group | public |
none, ranked, loading, partial, error, measure, status, answered, retry }`
(`retry()` reads the board again: the group field, or the public
standings):

- `status` (joined): `store.challengeSelfProgress(challenge)` (the goal
  engine over your tracker's entries inside the window). Since `ddecb23`
  it may come back **stopped**: when your tracker's bound column or total
  became private (08's `fieldPrivacy.challengeCountProblem`), 06's
  `challenge.challengeProgressFor` (Swift `Challenge.progress(_:tracker:
  entries:now:engine:)`) returns `{ indeterminate: true, stopped: { code:
  "private", key, label } }` and nothing is counted (§7.6, §7.7).
- **A group's challenge** → `GroupBoardModel` (port of `useGroupBoard` over
  `useSpaceLeaderboard`): the field from the members' repos
  (`spaceService.loadSpaceChallengeField(oauthClient, space, substrate)`,
  BFF `/spaces/read`; boards of the same space and substrate that mount
  within 400 ms share one read, `useSpaceField`), each participant scored
  by 06's `challenge.challengeProgressFor(v, tracker, entries)` (the same engine as
  yours); **your own row comes from this device** once the store is ready
  (join, leave and log show at once, offline too); after your writes are up
  (online, outbox drained, 700 ms settle) the field is read again. Ranked by
  `Groups.rankRows(rows, v)` (order: `desc`, `asc` for limits with a target
  and decreasing reaches, `progress` for ranges; ties share a rank).
  `partial` when a member's host didn't answer; `error` a read error;
  `retry()` reads the field again.
- **A public challenge** → `ChallengeStandings` (port of
  `useChallengeStandings`): only when `Groups.boardMeasure(v)` is `total`
  (a reach that adds up: number sum, list entries) or `days` (a streak, read
  as days logged); `challengeService.loadChallengeStandings(uri, viewerDid:,
  least:)` (AV, `trackerapp_challenge_leaderboard`; the first 200 in order, how
  many it ranks and your own place past them, 03 §2.8.8; `least` where
  `boardOrder(v)` is `asc`), ranked by `Groups.rankPage`: on a board longer than
  was read your row says `of {250}` (`RankedRow.of`), and stays off where your
  place couldn't be read, since last of the ones read isn't last of all. Names
  from `getProfiles`, values
  `standingValue(row, v)` (unscaled: a number challenge's `total` through
  07's `figures.recordScale(template)` since `ddecb23`, so a measured
  template's value is a record number in its base unit, metres for a
  distance, converted only where it prints by `Groups.fmtFor`; the view
  converts nothing; `sql/025` leaves out a participant whose tracker
  measures another dimension, and also a free-text tracker on a measured
  challenge and a measured one on a free-text challenge: `t.dimension IS
  NOT DISTINCT FROM c.dimension`); blocked either way dropped. Your row
  is replaced by `boardSelfValue(v, status:, entries:, now:)` (fresh from
  this device, measured the board's way); you are added when the view hasn't
  caught up with your joining (unless it is invite only without you,
  `notInvited`). `answered` = the AppView answered (an empty board is then
  true **only once the AppView is proven live**: the web now reads it so,
  §7.6, §19.1 item 1). A read with rows calls `AppViewTrust.markLive()`.
  `failed` when the read didn't come back (offline, or the AppView not
  answering); `retry()` reads it again, and so does coming back online
  (§19.1 item 19, now the web's behaviour).
  **`kind: public` only when the ranked list has rows**: an empty or
  unread public board comes back as `{ kind: none, ranked: [], loading:
  pub.loading, error: pub.failed ? "failed" : nil, measure: pub.measure,
  answered: pub.answered }`, which is what the standings notes in §7.6 read
  (`error == "failed"`, `answered`, `measure`).
- a group's board returns `{ kind: group, ..., error: group.error,
  measure: nil, answered: false }`.
- otherwise (`kind: none`, no measure): the page shows your own figure.

`ChallengePeople` (port of `useChallengePeople`, AV): an exact count of
participant records (`countChallengePeople`) for D14's "214 people" before
anyone logs; nil while dark or for a space. `{ count, answered, failed,
retry }`: a count above 0 marks the AppView live; a configured AppView
answers 0 until the consumer runs, so a 0 means nobody only once
`AppViewTrust.live`; `failed` when the read didn't come back, read again
by `retry()` and on coming back online.

### 7.4 Phone layout (D13), top to bottom

The page fills the screen; the tab bar is hidden when there is a foot.

1. **The band** (`SolidHero`, file 10, in the challenge's colour,
   `challengeColor(challenge, colorTrackerFor(...))`). Keep the system
   navigation bar, transparent, tinted on-solid
   (`.toolbarBackground(.hidden)`, `.toolbarColorScheme` dark for every label
   but mustard), so swipe-back works: back `Groups and challenges` (or
   whatever is underneath; signed out §1.5's root back: a phone opened cold
   draws `What is Ethogram?` in the band's on-solid colour). Trailing
   items (none signed out: nothing to share, the composer posts, and
   nothing to choose from More):
   - the sync pill (phone, on solid);
   - **Share** (public only: a post would name a group in public): icon
     button `Share this challenge` (offline: `Share this challenge (needs a
     connection)`, stays tappable and toasts `Sharing to Bluesky needs a
     connection.` info) → `OverlayCenter.openCompose(ShareText.
     challengeInvitePayload(challenge:, session:))` (the composer, file 11
     §2.9);
   - **More** (`MoreMenu`, dots) when it has items: owner → `Edit the
     challenge` (edit glyph); joined → `Leave the challenge` (leave glyph;
     resets "also delete my copy" to off); owner → `Delete the challenge`
     (xmark, separated, destructive); not the owner → `Report this challenge`
     (separated when joined; target `{ type: challenge, uri, did: maker,
     collection, handle, name, label: name }`, the maker's names from
     `getProfiles`). Label `More: {edit, leave, delete or report} the
     challenge`, listing only the present words ("More: leave or report the
     challenge", "More: edit, leave or delete the challenge").
   Band content (title 34/38 phone, the big figure 64/60):
   - eyebrow with a 14 pt icon (lock in a space, else globe; none in an
     Atmosphere Group):
     `Groups.eyebrowFor(space:, atGroup:, visibility:, count:)`: `Public
     challenge`, `Challenge by link` (unlisted), `Private group`, `Group` in an
     Atmosphere Group (the web says `Private group` there too, C-301), with
     ` · {6 people}` when known (`max(board rows when 2+, people count)`);
   - title the name (else `Challenge`), the screen's `h1`;
   - description `Groups.ruleSentence(v, now)`: `Most km in October. Ends
     Saturday 31 October.`; `Reach 100 km in November. Starts Sunday 1
     November.`; `Reach 400 km from 20 September. Ends Tuesday 20 October.`;
     ended → `… Ended {day}.`;
   - the figure: on a board of 2+ with you on it: value `3rd` and the aside
     **`47.6 km`** over `4.4 km to 2nd` (`gapWords`: `{gap} to {rank}`,
     `{gap} ahead of {the next rank below}`, `Level with 1st` when everyone
     on the board shares 1st (it read `Level with 2nd` before); ranks, never
     names).
     A board that counts days (`board.measure == days`, or a streak goal)
     formats with `daysFmt` and no unit: **`5 days`** over `2 days to 1st`
     (vectors in §20.1); else `fmtFor(v, reach)` and the unit
     `Groups.challengeUnit(v)` (since `ddecb23`; it was the template's
     `unit`): a measured template in the viewer's units at the unit's
     places (07's figures: km and mi at 2; a workout's distance column
     drops trailing zeros, `47.6`), **`47.60 km`** over `4.40 km to 1st` (imperial **`29.58 mi`**
     over `2.73 mi to 1st`); a workout count's unit is empty, a moving-time
     goal reads `13h 13m` (§20.2). No figure at all while the challenge
     has stopped counting your tracker (every figure branch requires it
     not stopped; §7.6).
     Else, joined, tracker present, not upcoming, and the board still
     loading with no rows: no figure yet (rather than your own figure that
     turns into a rank a moment later, as the Friends card does): the
     rank's shape, a 96 pt wide skeleton at the rank's height (radius 12)
     with the hidden words `Loading your place`, and two aside skeletons
     (72×16, 112×12), so nothing moves when it lands. Else (joined, tracker
     present, not upcoming) your own reading `standingFor(...)`: value `17`
     unit `of 18 days`, `47.6` `of 100 km`, `47.6` `km` (measured `47.60`
     `of 100 km`, `29.58` `of 62.14 mi`; `5` `of 12 runs`; `2h 30m` `of
     5h`); else none.
   - **Your pace** (P9.2, D-30; #177), the band's `note` under the
     figure (10 §9.6 `SolidHero`'s note, 15/21 at 600 on solid): when you
     are in it (`joined`), your tracker is here (`!trackerGone`), it has
     not stopped counting it (§7.6) and the board does not count days (a
     streak, or `board.measure == days`: `countsDays`),
     `ChallengeReadings.paceLine(v, status:, lifecycle:, now:, cal:,
     locale:, viewer:)` (06 §2.25, §3.6; its words are 04 §2.21.10's
     `GoalPace.challengePaceWords`), without the target (the head already
     says it), with the page's phase, `Groups.phaseOf(v, now:, cal:)`,
     passed as the lifecycle (the web's `paceLine(v, status, phase, now)`):
     `lifecycle: ChallengeLifecycle(Groups.phaseOf(v, now: now, cal: cal))`,
     06 §3.7's initializer, case for case and never failing. It says
     nothing (no note) unless the challenge is running, is a reach
     counting up (a total or a count) with a start and an end, and is not
     met; nothing before a tenth of
     its days have gone while on pace. Words: on its last day `{Behind the
     pace | On pace}, {what is left} today gets you there.`; behind
     `Behind the pace, {a rate} gets you there.` (a day, a week or a
     month, the first that reads 1 or more in the reader's unit, else the
     lot over the time left); on pace `On pace, {projected} at this
     rate.`, or `On pace.` when the projection falls short of the target.
     Vectors (check-home group `the challenge card: its last day runs all
     day, and its pace names the target`, L1159, `TZ=Europe/London`,
     en-US, a count of 20 runs to 31 Dec, noon on 17 Dec, 5 runs):
     `Behind the pace, 1 run a day gets you there.`; check-social-models
     group `challenge · the pace in its own words (challengeView.paceLine,
     withTarget)`, L805 (now 18 Oct 2026 20:12, a count of 20 runs in
     October): 6 runs `Behind the pace, 1 run a day gets you there.`; on
     its last day, 31 Oct, 18 runs `Behind the pace, 2 runs today gets you
     there.`; 10 hours of reading in October, 30000 s done, `On pace, 14h
     21m at this rate.`; met, or not running: nothing. 06 §5.15 holds the
     rest. Home's card names the target instead (11 §3.8).
2. **The panel** (`SolidPanel`, rising over the band, padding 20/16):
   1. the reason line (secondary 600 `ink2`) when there is one. Signed
      out only the invite-only line (`This challenge is invite only. Its
      board counts only the people it invites.`, when joinable and you
      aren't counted: the one line a visitor's choice turns on; signing in
      may not let them in). Signed in, while your place is unknown
      (`placeUnknown`: not joined in the store and `ownRecordsState !=
      .known`) and the challenge hasn't ended: with `.failed` or
      `.offline`, a `ReadFailed` line (no Try again of its own: the foot
      has it) whose words depend on whether a board row is you
      (`onBoard`): not on the board `Couldn’t load your challenges, so
      whether you’re in this one isn’t known yet.` (offline `Whether
      you’re in it shows when you’re back online.`); on the board
      `Couldn’t load your challenges, so the tracker you count it with
      isn’t known yet.` (offline `The tracker you count it with loads when
      you’re back online.`); with `.wait`, no line. While it shows, the page
      registers with `LoadErrorCenter` (the app's toast stands aside).
      Otherwise: archived → `{tracker name} is archived. Unarchive it to
      log again.`; the tracker page's own reason
      (`TrackerPage.mainAction(...).reason`, e.g. "It logs itself from
      another app"); not joined, joinable, invite only → `This challenge is
      invite only. Its board counts only the people it invites.` A
      tracker that stopped counting has no reason line (no main action is
      worked out for it, §7.7): the stopped line in Standings says why
      (§7.6).
   2. **Standings** (§7.6).
   3. **Invited** (§7.6).
   4. **Notes** (§7.12).
   5. **The foot** (§7.7) placed with `.scrollFoot` (10 §6.5: a safe-area
      inset of the page's scroll view, in `Palette.page`, the page fading
      into it while it runs on under it; #176's `<ScrollFoot>`; signed
      out none: 11's `PublicBar` is the foot, and the page doesn't fill the
      screen).

### 7.5 iPad layout

The band as a rounded card (radius 30) at the top of the 1120 pt column
(padding 40/…/48; your pace in its note as on a phone, §7.4), the reason
line and the foot under it (the foot max 560 pt, not sticky, so it takes
no `.scrollFoot` and draws no fade), then `PageColumns`: the main column holds Standings and
Notes as cards; a rail (only when you count it with a tracker, or it is an
invite-only public one) labelled `About your place in it` when you count it
with a tracker, else `The people it invites` and named by the Invited
card's heading (that card alone, a visitor's case: one landmark, not
"Invited" inside "The people it invites"), holds:

- **Counted with** (`Card`): one row (not a list of one) titled your
  tracker's name (else `Your tracker`), subtitle `A private space` /
  `Public` / `Off your profile`, leading the tracker's `RowIcon` and glyph,
  → the tracker page. Titled **`Joined with`** instead while the challenge
  has stopped counting it (since `ddecb23`: it is only what you joined
  with).
- **Invited** (as a card). A handle too long for the rail breaks before a
  dot (`@samlee.bsky` / `.social`), never mid-word, and reads whole (the
  web's `<wbr>`; port: `Text` with `.lineBreakStrategy` or a zero-width
  break before each `.`, the accessibility label the handle unbroken).

### 7.6 Standings and Invited

**Standings** (`Section`/iPad `Card` titled `Standings`, 19/800, rows
straight under):

`retry` below is the page's: the board's `retry()`, and the people count's
too when it failed. A failure line is `ReadFailed` (§1.4): its Try again
reads again (busy while the board loads), offline its offline words.

**Stopped** (since `ddecb23`, P8.3): joined with a tracker whose counted
column or total went private, `stopped = Challenge.challengeStoppedWords(
status, tracker.name)` (06; empty when not stopped): `Heart rate is
private now, so Ride doesn’t count here.` (the label falls back to the
column's key, then `What it counts`; the name to `your tracker`; §20.2).
The page treats it as a tracker that is gone: no figure of yours (hero or
own row), no standings failure line (the people-count line still
applies), no main action, and Join again in the foot. The
**stopped line** is `stopped`, plus ` Join again to count with another.`
when the foot offers Join again (`join == .again`): `Heart rate is private
now, so Ride doesn’t count here. Join again to count with another.`

- loading with no rows and no error: `LoadingRegion` `Loading the
  standings` (three lines); a read that failed stays on screen while its
  Try again reads again;
- rows: `Standings` (file 10; label `Standings`, colour, the unit
  `Groups.challengeUnit(v)` unless time or a board that counts days;
  rows from `Groups.boardRows(ranked, v, days:)`: name `You` for yours else the
  name (else `A member`), value formatted by `fmtFor` (time `1h 06m`,
  free-text numbers at the template's decimals, a measured template in the
  viewer's unit at its places, `260.50` km, imperial `161.87` mi,
  streak/days plain), the bar fraction
  of the leader (or leader/value for an `asc` board; a figure that couldn't be
  read has no value and no bar, 00 C-252), a row → that person's
  profile), then the note `Groups.boardNote(v, days:)`: `Totals in km, from
  each person’s tracker for this challenge.` (`Days logged, …`, `Streaks in
  days, …`, `Totals in hours and minutes, …`, `Entries, …`, `Steps done,
  …`, `Totals, …`); `partial` → `Some members’ hosts didn’t answer, so
  someone may be missing.`; joined but not counted → `It counts only the
  people it invites, so the board leaves you out.`; stopped → the stopped
  line; then the people-count line (below) when it applies.
- no rows: your own row (joined, a standing, not upcoming, tracker
  present, not stopped): a one-row list labelled `Your standing`, title `You`, leading the
  ink `You` avatar (32), value **strong** rest, on the label's tint (56 pt,
  radius 16, `.isSelected`); then, first that applies, a failure line in
  place of the note:
  - tracker gone or stopped: none (the note below says it);
  - a group's, an error, not upcoming: `Couldn’t load the group’s
    standings.` (offline `The group’s standings need a connection.`);
  - joined but not counted: none;
  - public, not upcoming, `board.error == "failed"`: joined `Couldn’t load
    everyone’s standings. This is your own figure, from {tracker name |
    your tracker}.` (offline `Everyone’s standings need a connection. This
    is your own figure, from {…}.`), else `Couldn’t load everyone’s
    standings.` (offline `Everyone’s standings need a connection.`);

  else the note, first that applies:
  - tracker gone: `The tracker you counted it with is gone, so nothing
    counts for you now. Join again to count with another.`
  - stopped: the stopped line.
  - a group's: upcoming → `The standings start when the challenge does.`;
    else `Nobody in the group has joined yet.`
  - joined, not counted: `It counts only the people it invites, so its
    board leaves you out.`
  - upcoming: `The standings start when the challenge does.`
  - (`a standing` here means `standingFor` gave one: not upcoming, the
    tracker not gone, a status to read)
  - `AppViewTrust.live && board.answered && board.measure` (its own read
    answered and the AppView is known to be live; the web now tests exactly
    this, §19.1 item 1): joined with a standing → `Nobody else has logged
    anything for it yet.`, else `Nobody has logged anything for it yet.`
  - otherwise: joined → `Everyone’s standings show here once they’re
    online. Until then this is your own figure, from {tracker name | your
    tracker}.`, else `Everyone’s standings show here once they’re online.`

  then, when there is no failure line, the people-count line.
- the people-count line (a public challenge whose people count failed while
  the board has one row or none, so the band's `· 6 people` can't be said):
  `ReadFailed` `Couldn’t load how many people are in it.` (offline `How many
  people are in it shows when you’re back online.`), its Try again the
  page's `retry`.
- in a space, under it: `PrivacyNote(.space)` `Only the group’s members can
  see these standings and notes.` (when you can post notes) or `Only the
  group’s members can see these standings.`

**Invited** (an invite-only public challenge: its `allowlist` minus you;
names from `getProfiles`; hidden when none or in a space): `Section`/`Card`
`Invited`, a list labelled `Invited`, rows: title the display name or
`@handle` (else `Someone`), subtitle `@handle` when named, 36 pt avatar,
value `Level {n}` when their XP is known (`UserLevelCache`), → profile.

### 7.7 The foot (`Foot`)

Shown when there is a main action, a join, you can invite, or the store's
Try again applies; never signed out.

- `canInvite`: signed in, and in a space → you made the challenge, the group is
  on your own account and you are online; public → not ended and (joined or
  owner). A private group's list is its owner's, and an Atmosphere Group is
  joined on its own page, so neither offers it to anyone else; the web's rule too
  since 2027-01-01 (`atgroups.js#canInviteToChallenge`; `../web-faults.md` AO).
- **Try again** (secondary, full; busy `Loading again`): while your place is
  unknown (`placeUnknown`, §7.4) with `ownRecordsState == .failed` and the
  challenge not ended, in Join's place: `StoreRetry` (§1.4), the store's own
  load again (busy through `store.retrying`). Whether you are in it waits on
  your challenges, and Join would rewrite your place in it.
- **Invite** (secondary; full when it is the only button) → the invite
  sheet.
- **Main action** (`label` variant in the challenge's colour, full):
  joined, the tracker present, not stopped (§7.6) and not ended →
  `TrackerPage.mainAction(tracker, entries, running, ctx, now)` (its `ctx`
  carries the store's `partsState` since `ddecb23`, 02's `PartsState`, which
  a project's linked steps read through `resolveMilestones` so the next
  step to mark agrees with its own page) worded by `Groups.actionWords(main, name)`:
  `Log a run` / `Log Run` (already names it), `Start Reading`, `Stop
  Reading`, `Add a note to Garden log`, `Pick one for Mood`, `Write in
  Journal`, `Unarchive Run`, else `{label}: {name}`; Books and Films (P10)
  keep their own words, `Add a book` and `Log a film` (since 2027-01-01). Tap: `sheet` → log sheet
  (`OverlayCenter.openLogSheet(trackerUri:)`), `start` → start the clock
  with its toast, `stop` → stop with its toast, `milestone` →
  `toggleMilestone`, `unarchive` → `toggleArchive(tracker)`, `library` →
  14's library sheet (`OverlayCenter.openLibrarySheet(tracker.uri)`, 11
  §1.2), as the tracker's own foot does. The web's `onMain` has no
  `library` case and falls through to the log sheet, which refuses (§19.1
  item 28); the port does not copy that.
- **Join** (`label`, full): signed in, your place known (not
  `placeUnknown`), joinable (has a substrate, not ended, not a game) and
  counted → not joined: `Join`; joined but the tracker is gone (`trackerGone`
  now needs `ownRecordsState == .known`, not just a ready store) or the
  challenge stopped counting it (§7.6, since `ddecb23`): `Join
  again` → the join sheet (dismissing a "You left" toast first).
- After a join, focus moves to the foot's new main action (`Log Run`) once
  it is there, unless something else has taken it (the sheet's Join went
  with the sheet; spec §8, WCAG 2.4.3): the join sheet calls `onJoined`
  before it closes, and the page moves VoiceOver focus
  (`AccessibilityFocusState`) when the main action appears.
- Sizes: phone lg (56), iPad md.
- Placement: on a phone, the page's `.scrollFoot` (§7.4 item 5,
  `Palette.page`, its buttons in the challenge's colour,
  `Groups.challengeColor`); on iPad, after the
  band, not sticky (§7.5). No hint: it is a page, not a flow's step.

### 7.8 Leave, delete and their confirms

- **Leave** (`ConfirmSheet`): title `Leave {name}?` (else `Leave this
  challenge?`; toasts name it `the challenge` when nameless); the checkbox
  shows only when `leaveModel.copy` and the tracker is not gone, and the
  copy is deleted only when `copy && ticked && tracker` exists; the entry
  count is the tracker's entries in the store, `toLocaleString`
  grouped; message: tracker gone →
  `You come off the board and it leaves your list.`; the box ticked → `You
  come off the board, and the copy made for it is deleted with everything
  logged in it. That can’t be undone.`; else `You come off the board.
  {tracker name} and everything in it stay yours.` Body, only when you
  joined with a copy made for it (`ChallengeEdit.leaveModel`: joined via
  clone and the tracker's `source` is this challenge): a `Checkbox`
  `Also delete my copy ({nothing logged yet | 1 entry | 12 entries})`, off
  by default, with the description `leaveModel.note` when the copy also
  counts for another of your challenges (deleting it takes it out of those
  too: a copy is public and set up like the challenge, so it is the tracker
  another challenge counting the same thing picks by default, D-3):
  `leaveModel(challenge:, participation:, tracker:, entries:,
  participations: store.participations, nameOf:)` counts your other
  participations naming the same tracker (`also`) and words `note`: one,
  named → `It also counts for {100 km in November}.`; one, unnamed → `It
  also counts for another challenge.`; several → `It also counts for {2}
  other challenges.`; none → no description. `nameOf(uri)` is the
  challenge's name from the store, else from the remote-challenge cache
  (`""` when this device doesn't know it). Vectors in §20.1. (The shipped
  words differ from 13's proposal, which put the clause in the checkbox
  label.) Buttons `Stay in` / `Leave` (`Leave and delete` when ticked),
  busy `Leaving`. Runs `leaveChallenge(uri)` then, ticked,
  `deleteTracker(tracker)` (OFF); toast: gone → `You left {name}.`; ticked →
  `You left {name}. Your copy is deleted.`; else `You left {name}. {tracker
  name} and everything in it stay yours.` (keep the toast's id: opening the
  join sheet dismisses it).
- **Delete** (owner): title `Delete {name}?` (else `Delete this
  challenge?`), message `It goes for everyone.
  The trackers people joined with stay theirs.`, buttons `Keep it` /
  `Delete` (busy `Deleting`). Runs (joined) `leaveChallenge`, then
  `deleteChallenge(challenge)` (OFF), forgets it from the group cache; toast
  `{name} is deleted.` (else `The challenge is deleted.`); goes back, as its
  Back button would (`.groups` under a link's).

### 7.9 Join (`JoinSheet.jsx`; D14; decision D-3)

A `.sheet` (content-sized detent) on phone, a form sheet on iPad, over the
challenge. No close button (Cancel is the way out; swipe down dismisses).

- Title `Join {name}` (else `Join this challenge`); description `{ruleLine}.`
  (`Reach 100 km between 1 and 30 November.`, `Most km in October.`).
- `ChoiceGroup` legend `Count it with` (shown, 15/800 as D14), from
  `Groups.joinModel(challenge, trackers, spaceOf:, checkins:)`:
  - one `ChoiceCard` per compatible tracker (`Challenge.compatibleTrackers`:
    not archived, same substrate, same input family, same rating span, same
    unit (case-insensitive) and scale, same aggregation when both have reach
    goals, the bound dataset field or rollup meaning the same, same repo, and
    public for a public challenge; since `ddecb23` (06): when either the
    template or the tracker measures (a `dimension`, D-24), the same
    dimension replaces the unit and scale test, so a km tracker and a mi
    tracker both count for a distance challenge and a pin never matters; a
    workout template takes only a workout, of its sport when it names one
    (D-28), while a workout still counts for a plain form's challenge; and
    a tracker whose bound column or total is private is left out, 08's
    `fieldPrivacy.challengeCountProblem`, while one off your profile
    (`unlisted`) still counts): title `Your {Run} tracker`, description
    `Groups.qualifyWords(challenge, tracker)`: `What you log in Run from 1
    November counts, so you log once. It’s public and uses km, so it
    qualifies.` (in a group: `It’s in this group`; no unit: ` and is set up
    the same way`; a measured template names its dimension, not a unit:
    `What you log in Run from October 1 counts, so you log once. It’s
    public and measures distance, so it qualifies.`, en-US, §20.2), the
    tracker's colour and glyph;
  - the copy card: title `A new tracker for this`, description `Starts
    empty, set up exactly like everyone else’s.` plus, when a check-in
    already asks for a compatible tracker, ` Your check-in would ask for it
    as well as {Run}.`; when chosen and a check-in applies (not in a
    space), a `Checkbox` inside it: `Add it to the {Evening} check-in`
    (else `Add it to a check-in`), on by default. The check-in is the one
    that already holds a compatible tracker, else the first valid one. A
    nameless one keeps `name` nil.
  - The default each time it opens: the first compatible tracker, else the
    copy (D-3). Focus starts on the first card (the first compatible
    tracker, else the copy), which is the default.
- The one privacy sentence (`PrivacyNote(size: .md, tone: .ink)`):
  public (globe) `Groups.joinSentence(challenge)`: `Joining is public: your
  name and {November km | your km | October time | your time | your days |
  your progress} show on the board. Leave any time; what you log stays
  yours.` (a measured template's unit is the viewer's, `October mi` on
  imperial; a workout count reads `your progress`); in a space (lock, + not-encrypted) `Joining shows your name and
  {…} to the group’s members. Leave any time; what you log stays yours.`
- Foot `Cancel` / `Join` (busy `Joining`).
- Join with a tracker: `joinChallenge({ challengeUri, trackerUri,
  substrate, joinedVia: "bind", displayName: session.displayName })` (OFF;
  the participant rkey is deterministic, so joining again upserts); toast
  `You joined {name}. {tracker} counts for it.`
- Join with a copy: `joinChallengeByClone(challenge, displayName)` (OFF; nil
  → toast `This challenge can’t be joined with a copy.` error; since
  `ddecb23` the copy keeps the template's `dimension`, `entryMode` and
  `sport`, and a workout's copy gets its sport's default metrics, 02 and
  06); the copy
  takes the challenge's colour (the page's resolved `color`) when that
  colour is not `grey` and the copy has none (`updateTracker(copy, {
  color })`); ticked and not in a space → `toggleCheckinTracker(checkin.id,
  copy.uri)`; toast `You joined {name} with a new tracker.` A bind that
  `joinChallenge` refuses (nil) closes nothing and toasts nothing. Names
  fall back to `the challenge` and `Your tracker` in the toasts. A join that
  went through calls the page's `onJoined` before the sheet closes (§7.7's
  focus rule).
- Haptic `.success` on join.
- **Apple Health (iOS only; 00 C-95: 25 §3.5's consent box and words
  supersede this bullet).** When the
  chosen compatible tracker fills from Apple Health and its values are not
  published (they stay on the device by default), the card's description
  adds file 20's consent sentence and a `Checkbox` inside the card (off by
  default), worded by file 20, e.g. `Publish my daily {km} from Apple Health
  to my public record so it counts.` Join stays disabled for that card until
  it is ticked (a hint says why); ticking it turns publishing on for the
  tracker (file 20's reconciler then writes `auto` entries) before
  `joinChallenge`. The copy card needs no consent (it is logged by hand).
  Only where a board reads stored entries (25 C-234): a public
  number, time or list challenge, or any group challenge. A public form,
  game or project challenge (workouts included) is on-device
  self-progress, so its cards are this section's as they are, with no
  checkbox and no Health sentence.

### 7.10 Invite (`InviteSheet.jsx`)

- Title: space → `Add people to the group`; else `Invite people to {name}`
  (else `this challenge`).
- Description: space → `They can see the group’s challenges and join
  them.`; invite only and not yours (`closed`) → `Mention them in a post on
  Bluesky with a link to it. It counts only the people its maker invites,
  so they can’t count unless its maker adds them.`; else `Mention them in a
  post on Bluesky with a link to the challenge.`
- Body: `PeoplePicker(label: space ? "Who to add" : "Who to invite", verb:
  space ? "Add" : "Invite")` (search focused on open unless touch); then
  `PrivacyNote(.space)` `Members can open the group and everything in it.`
  or `PrivacyNote(.public)` `The post is public on Bluesky, like any post.`
- Foot `Cancel` / space → `Add them` (busy `Adding`), else `Write the post`
  (busy `Opening the post`). It stays in reach in every state and says why
  it can't act (the web shipped §19.1 item 7's fix): offline a press toasts
  (info) `Adding people needs a connection.` (space) or `Sharing to Bluesky
  needs a connection.`; with nobody picked it is in its disabled look, its
  hint `Pick someone to add first.` / `Pick someone to invite first.`, and
  a press moves focus to the search field.
- Send: space → `addMember` per person (NET), toast `{name} is in the group
  now.` / `{n} people are in the group now.`; public → when you made it and
  it is invite only, add them to the allowlist (`updateChallenge(challenge,
  { allowlist })`, OFF); then close and open the composer with
  `challengeInvitePayload(challenge:, mentions: people, session:)` (the
  invitees @-mentioned, the link card, the OG image; since `ddecb23` 06's
  words name a measured template's unit in the composer's units, `the
  most mi` on imperial, text composed once and never rewritten, D-25). The payload is nil
  for a space challenge (never posted).

### 7.11 The owner's edit (`EditSheet`, `utils/challengeEdit.js`)

- Title `Edit {name}` (else `Edit the challenge`); description `What it
  counts and how it’s won stay as they are.` Focus the name on open (not on
  touch).
- Fields (`ChallengeEdit.editModel(challenge, now:, others:)`, where
  `others` = people other than you in it: a group's board rows minus you
  when read cleanly (not loading, no error, not partial); a public one's
  people count minus you (`othersJoined(count, joined)`) **only when
  `AppViewTrust.live && people.answered`**, else nil: the web now gates it
  so, §19.1 item 1):
  - `Name` (max 200 in the field; saved trimmed and clipped to 100
    **Unicode scalars**: the web's `clip` is `Array.from(s.trim()).slice(0,
    n)`, code points, not grapheme clusters, so in Swift
    `String(String.UnicodeScalarView(s.unicodeScalars.prefix(100)))`;
    error `Give it a name.`);
  - `About it`, note `optional`, 3 lines, max 3000 (saved clipped to 1500
    scalars the same way; written only when it differs from the stored
    description, an emptied one removes it);
  - `Starts` (date; editable only while upcoming and `others == 0`; else
    read-only with the reason as its hint: ended `Fixed: it has ended.`,
    running `Fixed once it starts.`, `others > 0` `Fixed once someone else
    has joined.`, `others == nil` `Fixed until who has joined can be
    read.`; min today);
  - `Ends` (date; read-only once ended; otherwise editable, with min = the
    later of the start and (running) today; when `others != 0` the min is
    the current end when that is later, and the hint is `EditLock.laterOnly`
    `Someone else has joined, so it can only move later.` when `others >
    0`, or `EditLock.laterUnknown` (web `LOCK.laterUnknown`) `It can only move later until who has joined
    can be read.` when `others == nil` (the web shipped §19.1 item 24's
    proposed words exactly; vectors in §20.1));
  - `Target` (only when the goal has one, `targetValue > 0`: number amount
    with its unit, stored scaled (`scale` clamped 0–6, step `1/10^min(scale,
    2)`); `hours` for time (seconds ÷ 3600 rounded to 2 decimals, step 0.5,
    saved `round(h × 3600)`); `entries`/`rows` for list, dataset or a
    `basis: count` goal (whole, saved truncated); editable while `others ==
    0` and not ended; hint the lock reason, else, when your copy was made
    for it, `Your copy takes the new target too.`). A target is saved only
    when it changed, as `goal: { ...goal, targetValue }`. Since `ddecb23`
    (06's `ChallengeEdit.targetField`/`targetToStored`): a measured target
    (a number template with a `dimension`, or a dataset goal on a measured
    column or total) shows in the viewer's unit at its places, never a
    pin (100 km reads `62.14` `mi` on imperial, step 0.1), and is typed
    there and stored in the base unit; a target left exactly as shown
    writes nothing (62.14 mi read back is not 100 km to the metre); a
    goal on a workout's moving time is `hours` like a time challenge's,
    stored in whole seconds (`5` hours for 18000 s); a workout's count
    unit is its sport's plural (`12` `runs`), a form's `rows` (§20.2).
  Native: `DatePicker` (`.compact`) with `in:` ranges from the model; a
  read-only field shows the date as text with the hint.
- Foot `Cancel` / `Save` (busy `Saving`). `ChallengeEdit.editFields(challenge,
  draft, model)` → problems (`Pick a start.`, `It can’t start in the
  past.`, `Pick an end.`, `The end is before the start.`, `It can’t end in
  the past.`, the end field's own reason (`laterOnly` or `laterUnknown`)
  for an end before its min, `The start is after the end.`, `Give it a
  target above 0.`) mark and focus the field; else `updateChallenge`
  (OFF), and with a new goal and a copy made for it `updateTracker(copy, {
  goal })`; toast `{name} is saved.`

### 7.12 Notes (`Notes.jsx`, `useChallengeNotes`)

**Model** (`ChallengeNotesModel`): a note is a `…comment` with the
challenge as its subject.

- Public challenge: everyone's from the AppView (`loadEngagement(uri,
  myDid, ownBlockRead(), onError:)`'s comments, dark → empty) plus, signed
  in, your own read off your repo (`agent.com.atproto.repo.listRecords(comment,
  3 pages of 100)`, filtered to this subject), so yours show today on any
  device. Signed out only the AppView's.
- Group challenge: every member's from the group (`readAcrossMembers(space,
  [comment])`, BFF), works today; never read signed out (a space read needs
  a session).
- `failed` when a read didn't come back (the AppView, your repo or the
  group's members not answering, or offline), which is not nobody having
  left a note: what came back still shows, `retry()` reads again keeping
  the notes it showed (`retrying` while it does), and coming back online
  retries by itself. `loading` until this challenge's first read answers.
- Your posted notes kept on this device until a read returns them
  (`tracker-challenge-notes-<did>`, 30 per challenge). Blocked either way
  dropped (your own blocks at once). Merged and sorted oldest first
  (`GroupsNotes.mergeNotes`).
- `post(text)` (refuses with no viewer): trimmed, clipped to 1500 Unicode scalars (`NOTE_MAX`,
  `Array.from(text).slice(0, 1500)`: code points, not grapheme clusters);
  `postComment({ subjectUri, subjectDid: maker, subjectCollection:
  challenge NSID, text })` (OFF; in a group it is written into the space);
  error toast `Couldn’t post the note. Try again.`

**View** (`Section` titled `Notes` on phone, 20 pt after the section above;
a `Card` on iPad). Hidden when you can't post, there are none and the read
didn't fail (a failed read keeps the card, even for someone who can't
post).

- Who can post: signed in, and joined or owner.
- Above the notes: a failed read → `ReadFailed` `Couldn’t load the notes.`
  with Try again → `retry()` (busy while `retrying`), offline `The notes load
  when you’re back online.`; else, while the first read loads and you can
  post, a note's place (`LoadingRegion` `Loading the notes`: a 32 pt circle
  and a 60% × 14 line, as the thread's replies), so the field holds where it
  lands.
- Each note: `FeedRepliesView` row: name `GroupsNotes.noteAuthor`: `You`
  (your initials on the avatar), else the display name, else `@handle`,
  else `A member` (group) / `Someone`; someone else's note (once it names a
  record) has a More menu `More: {who}’s note` with `Report this note`
  (target `{ type: comment, noun: note, … }`) and `Block {who}` (signed in
  only).
- Can post: the field named `Add a note`, send `Post` (`Posting` while
  busy), the note under it: `notesPrivacy`: public `Notes are public, like
  the challenge.`; unlisted `Notes show to anyone who opens the
  challenge.`; a group's says nothing here (the standings note names
  notes); offline adds `Yours goes when you’re back online.` After a post,
  keep the field in view (`ScrollViewReader.scrollTo` the field).
- Can't post: the notes read-only, then (signed in, your place known,
  joinable, counted) `Join it to add a note.`; signed out no line (the
  public bar is the way in), and no moderation sheets are mounted.

### 7.13 Unavailable (`Unavailable`)

Title `Challenge` in the navigation bar; an `EmptyState` (live). Signed out
there is no place to clear (`joined` is false) and the words are a
visitor's: nothing is kept on this device for them, and the way on is
`What is Ethogram?` (secondary → the landing; nil where the back slot
already is that link, a phone opened cold), never Groups and challenges.

| Case | Title | Message | Actions |
|---|---|---|---|
| signed out, in a space (`members`) | `This challenge can’t be shown` | `SpacesView.remoteSpaceWhy(.signedOut)` (`RemoteSpaceReason.signedOut`, web `"signedout"`): `It’s kept in a private space, which only its members can open once signed in.` | `What is Ethogram?` |
| gone | `This challenge is gone` | signed in `It may have been deleted, or it is in a group you are not in.`; signed out `It may have been deleted, or the link is wrong.` | joined: `Remove it from your list`; signed out: `What is Ethogram?`; else `Groups and challenges` |
| unreachable, online | `This challenge can’t be reached` | joined: `Its host didn’t answer. Try again, or take it off your list if it doesn’t come back.`; else `Its host didn’t answer. It may load if you try again.` | `Try again` → retry; joined also `Remove it from your list` |
| offline | signed in `This challenge isn’t on this device yet`; signed out `This challenge needs a connection` | joined: `It needs a connection to load. You can still take it off your list.`; signed out `It opens once you’re back online.`; else `It needs a connection to load. It opens once you are back online.` | joined: `Remove it from your list`; signed out: `What is Ethogram?`; else `Groups and challenges` |

`Remove it from your list` (busy `Removing`): `leaveChallenge(uri)` (OFF);
toast `It’s off your list.` (info; gone 3.5 s; otherwise 6 s with `Undo` →
`joinChallenge` with the old participation's tracker, kind, `joinedVia`,
display name); then back, as a deleted one (§7.8).

### 7.14 Accessibility and idioms

- The band: title `h1`; the figure one element ("3rd, 47.6 km, 4.4 km to
  2nd"); the eyebrow icon hidden.
- Standings: an ordered list, each row one element ("Rank 3, You, 47.6
  km", yours `.isSelected`).
- The foot buttons get `.keyboardShortcut(.defaultAction)` for the main one
  on iPad.
- After a join, focus to the foot's new main action (§7.7). The hero's
  loading shape reads `Loading your place`.
- Native additions: an App Intent and a widget can read your standing
  (§18). Keep the composer behind Share (it adds the mentions, the link card
  and the OG image); a plain `ShareLink` would lose them.

---

## 8. Start something together (`groups/NewChallenge.jsx`; not drawn, D7 to D10 and DD4's language)

### 8.1 Entry

`/friends/groups/new` (`/challenges/new` redirects) →
`FlowRoute.newChallenge(hint: NewChallengeHint(group: String?, invitees:
[PersonRef]))`, a `fullScreenCover` with `FocusScreen`. From Groups' foot or
rail, Friends' empty carousel and rail card, a group's `Start one in this
group` (seeds `group`, starting on "A private group" with it chosen), a
profile's `Invite to a challenge` (seeds `draft.invitees`; the web now does
too, §19.1 item 4): `seedInvitees(list, myDid)` keeps each person whose
`did` matches `^did:[a-z]+:[A-Za-z0-9._:%-]+$`, isn't you, isn't a repeat
and has a handle or a display name, as `{ did, handle, displayName }`
(strings, `""` when absent).

### 8.2 Model (`NewChallengeModel`)

- Draft (`Groups.emptyDraft(now)`): `{ source: nil, trackerUri, kind, unit:
  "", scale: 0, dimension: nil, win, target: "", name: "", start: today,
  end: today + 29 days, where: "public", group: nil, groupName: "",
  invitees: [], takePart: true }` (`dimension` since `ddecb23`: what a
  scratch amount measures, D-24).
- Since `ddecb23` (06's `Groups`): `metricOf` carries a source tracker's or
  a scratch amount's `dimension` (its template then names the base unit
  and scale, never a pin: `{ inputMethod: value, unit: m, scale: 3,
  dimension: distance }` for a distance) and a workout's `entryMode` and
  `sport`; `metricTarget(metric)` is the unit, step and places the target
  is typed in (the viewer's unit for a measured one: `{ km, 0.1, 2 }`, `{
  mi, 0.1, 2 }`); `goalForWin` stores a typed measured target in the base
  unit (10 km → 10000000, 10 mi → 16093440) (§20.2).
- Steps `what`, `rules`, `who` on one cover. `Groups.metricOf(draft,
  trackers)`; `winOptions(metric)`; `targetKind`; `draftProblem(draft,
  trackers:, now:, step:)` (the last step checks every step);
  `challengeFields(draft, trackers:, myDid:)`; `draftRule`; `bindsAsIs`;
  `takePartWords`; `setupLeaves`; `groupChoices`.
- Your groups (`spaces.groups` where `mine`) with their names
  (`loadSpaceLabel` for any not read yet, since this flow can open without
  Groups having been visited), then the Atmosphere Groups you're in that have a
  tracker space (D-34). One whose spaces couldn't be read is read again once there
  is a connection.
- Leaving with a source chosen asks first (§8.7).

### 8.3 Chrome

- `FocusScreen` bar: title `Start something together`, step `{1} of 3`;
  phone shows a segmented progress (`Start something together progress`,
  value `Step {n} of 3`); exit `Cancel` (accessible `Cancel starting
  something together`); after it is made, exit `Close`.
- iPad: three columns in a 1280 pt measure: the `StepList` (labelled
  `Steps`, sticky, 180–220 pt) with `What it counts`, `The rules`, `Who it’s
  for` (a done step shows its value: the tracker's name or the kind's title,
  then the rule, and can be tapped to go back), the form (max 520), and the
  preview (§8.6).
- The step's `h1` (32/36 phone, 36/42 iPad): `What will it count?`, `How
  does it work?`, `Who’s it for?`
- Moving between steps (Next, Back, a done step in the list, a problem sent
  back to its step) slides the way it goes (the web's
  `viewTransitions.js#stepTransition('forward' | 'back')`, spec §3.5): a
  push-like slide forward, the reverse back, nothing under Reduce Motion.
- The foot is the step's `.scrollFoot(hint: step)` (10 §6.5; #176's
  `<ScrollFoot hint={step}>`): on a phone `Palette.page` with the hairline,
  the step fading into it while it runs on under it, and the scroll
  indicators flashing once on each step a lot runs on under it (the web's
  arrow, not drawn on iOS); on iPad it stays at the window's foot under the
  form in `Palette.canvas`, no hairline. In it: when a problem was found, the problem line
  (announced; the same words as the field's error); `Back` (secondary on
  phone, outline on iPad; steps 2 and 3) and the primary (`full`): `Next:
  the rules`, `Next: who it’s for`, then `Create {name}` (else `Create it`),
  busy `Creating`, the `Return` key hint on iPad. While a new group isn't
  finished it also carries New group's title and status (§6.7), and the
  button is `Check again` when it can't tell whether the group was made; what
  is missing is said under Group name. A problem marks its field,
  focuses it, and (on the last step, for an earlier step's problem) goes
  back to that step with it marked.

### 8.4 The steps

**1. What it counts** (`WhatStep`):

- `ChoiceGroup` (legend `Start from`, hidden): `One of my trackers` / `How
  it’s set up becomes everyone’s, so all count the same way.` (disabled when
  you have none: `Groups.sourceTrackers`: not archived, a challenge
  substrate (number, time, list, dataset, project; never game); one that
  fills itself in is offered since 2027-01-01); `Something new` / `Pick what it counts. Everyone gets a
  tracker set up for it.` Changing resets the win and target.
- Trackers: `ChoiceGroup` legend `Which tracker`, a card per source tracker:
  title its name (else `Untitled`), description `sourceWords(t)`: the kind's
  title, its unit, and `A private space` when in one (`An amount · km`,
  `Yes or no · A private space`), its colour and a 13 pt glyph. Since
  `ddecb23`: the kind is read with the record's `entryMode`, so a workout
  is `A workout` (05's `TrackerForm.kindOf`); a measured tracker's unit is
  the one you read it in (07's `figures.figureUnit`: `An amount · mi` on
  imperial, your own pin when you set one), a workout's is its distance
  column's (`A workout · km`, a swim's `A workout · m` / `yd`; none
  without a distance column, `A workout`) (§20.2).
  Books and Films read where they are kept (`Kept in Bookhive`) and any
  other that fills itself in `From another app · plays`; the picked one adds
  `Anyone who joins with a new tracker logs it by hand.` (`Groups.sourceNote`,
  2027-01-01).
- Something new: `ChoiceGroup` legend `It counts`, a grid (two columns
  phone, three iPad) of tile cards with a 22 pt glyph:
  `An amount` / `Km run, pages read`; `A count` / `Glasses, push-ups`; `Yes
  or no` / `Meditated, no sugar`; `Time spent` / `Reading, practice`;
  `Entries` / `Books finished, walks`. For an amount, first (since
  `ddecb23`, D-24) an outline `SelectMenu(label: "Measures", lead:
  "Measures")` over 12's `MEASURE_OPTIONS` (`Something else`, then
  `Distance`, `Weight`, `Volume`, `Length`, `Elevation`, `Temperature`,
  `Speed`: `Something else`, then 07's `DIMENSION_ORDER` with each
  `DIMENSIONS[id].label`, in Swift 07's `MeasureDimension.pickerOrder` and
  `label`); choosing any option,
  `Something else` included, sets `draft.dimension` (nil for `Something
  else`) and clears the target (its unit moved). For an amount that measures nothing, or a count, a row:
  `Field` `Unit` (max 32; placeholder `km, pages, kg` for an amount,
  `glasses, push-ups` for a count) and, for an amount, `How precise` (a
  radio `Segmented`: `5`, `5.2`, `5.25`, fixed for everyone once made);
  both are hidden while it measures (the template names the base unit,
  everyone reads their own). When an amount measures nothing and its
  typed unit is one the app knows (07's `units.recogniseUnit`: `km`,
  `miles`, `kg`, `lbs`, `°C`; never `10 km`, `pages`, `steps`), an outline
  sm button `Measure as {dimension, lowercased}` (`Measure as distance`,
  `Measure as weight`; 12's `measureOfferWords`) offers it, never applied
  silently (`Measure as ` plus 07's dimension `label` lowercased, so mass
  reads `Measure as weight`); taking it sets the
  dimension and moves focus to Measures
  (the button is gone).

**2. The rules** (`RulesStep`):

- `How it’s won` (a visible label, the group's legend hidden), its error
  line `Pick how it’s won.` (alert icon) when shown; cards from
  `winOptions(metric)`:
  - yes/no: `Every day` / `The longest run of days wins.`; `Most days` /
    `The most days done wins.`
  - rating: `Highest average` / `The best average wins.`; `Every day`.
  - otherwise: `{Most km | Most time | Most entries | Most rows | Most in
    total}` / `The biggest total wins.`; `Reach a target` / `Everyone aims
    for the same figure; the board shows who is closest.`; `Every day`.
    Since `ddecb23` a measured metric's is in the viewer's unit (`Most mi`
    on imperial, `Most lb` for a weight) and a workout's in its sport's
    plural (`Most runs`).
  - a project: no choice; the lede `The most steps done wins.`
  - When `Reach a target` is chosen, a `Field` inside its card: `Target`
    (`Target, in hours` for time), decimal keyboard, the unit (`h`;
    `entries`; a dataset's count `rows`, a workout's its sport's plural,
    `runs`, since `ddecb23`; else `Groups.metricTarget(metric).unit`, the
    viewer's unit for a measured one, `km` or `mi`, typed there and stored
    in the base unit), error `Set a target above 0.`, or `The target is a
    whole number, 1 or more.` for one counted in entries or in a number with
    no decimals (06 §2.8)
- `Field` `Name`, placeholder `Autumn kilometres`, max 200 (saved trimmed
  and clipped to 100 Unicode scalars: `challengeFields` names its helper
  `graphemes` but it is `Array.from`, code points; file 06 §2.0.1 agrees);
  error `Give it a name.`
- `Starts` and `Ends` (dates, `DatePicker(.compact)`; `Ends` min the start);
  errors `Pick a start and an end.`, `The end is before the start.`, `The
  end has already passed.`

**3. Who it's for** (`WhoStep`):

- Spaces supported: `ChoiceGroup` legend `Where it runs`: `A public
  challenge` / `Anyone with the link can join. Names and totals show on the
  board.`; `A private group` / `Only the people you add can open it.`, which
  when chosen holds: `Which group` (a `SelectMenu`: `A new group` then your
  groups, `groupChoices` naming duplicates `Crew, made 3 October` / `(2)`),
  and with a new group a `Field` `Group name` (no placeholder), max 100,
  error `Name the new group, or pick one.`
  Unsupported: the plain line `A public challenge` (one place it can run:
  a line, not a choice of one).
- The privacy sentence: group → `PrivacyNote(.space)` `Only members can open
  a group, and they see how {tracker name} is set up.` when its setup
  leaves a space (`setupLeaves`), else `Only members can open a group.`;
  public → `PrivacyNote(.public)` `The challenge, its board and who joined
  are public, and so is how {tracker name} is set up.` / `The challenge,
  its board and who joined are public.`
- `PeoplePicker`: group → label `Add people`, verb `Add`, hint `They become
  members of the group.`; public → `Invite people`, `Invite`, hint `Only
  the people you invite, and you, count on the board. Leave it empty to let
  anyone join.`; an Atmosphere Group → no picker, but `Everyone in the group can
  open it and join.` (`who.everyone`, 14 pt 800 `ink`, the web's `.whereLine`):
  its members are the group's to change, on its page. Whoever was picked is still
  picked for anywhere else.
- `Checkbox` (on by default): `takePartWords`: `Take part, counting {Run}`
  when it binds as it is; else `Take part with a tracker set up for it`
  with (when checked) the reason: `{Run} is in a private space, so a new
  one set up the same way counts for you{ in the group}.`; `{Run} is off your
  profile, so a new public one set up the same way counts for you.`; `{Run}
  isn’t in the group, so a new one set up the same way counts for you
  there.` For one that fills itself in, `you log by hand` stands where
  `set up the same way` does (2027-01-01): a copy never carries its
  connection.

### 8.5 Create

1. A group: offline → toast `Making a private group needs a connection.`
   (error) and stop. An Atmosphere Group → its tracker space, and nobody is
   added. An existing private group → `addMember` each invitee (NET);
   a new one → New group's own steps (§6.7; `NewGroupModel` over
   `SpaceStore.createGroupSteps`, NET). One that stops part way is listed and
   said, and the challenge waits: the next Create goes on with that group, and
   nothing else is written until everyone still picked is in it, someone
   picked while it was being made too. The web does the same (`groupMaking.js`;
   its `createGroup` is gone).
2. `createChallenge(challengeFields(...), space:)` (OFF; a public one
   carries the invitees plus you as its `allowlist`; a group's members are
   its list).
3. Take part (`draft.takePart`): binds as it is (`Groups.bindsAsIs(tracker,
   draft, spaceOf:)`, which already holds the tracker to the challenge's
   space: the group's, or public; the web's extra `sameRepo(tracker.uri,
   challenge.uri)` hands two URI strings to a test of their `.space`, so
   it is always true, and the port drops it, since TrackerKit's
   `SpaceURI.sameRepo` compares two space URIs) → `joinChallenge({
   challengeUri, trackerUri, substrate, joinedVia: "bind", displayName
   })`; else `joinChallengeByClone(challenge, displayName)` and give the
   copy `challengeColor(challenge, colorTrackerFor(challenge, nil,
   trackers, spaceOf))` when that is not `grey` and the copy has no colour.
   An existing group's invitees are added one by one before the create
   (`addMember`, failures toast from `spaceStore` and don't stop it); a new
   group that isn't finished stops before anything else is written.
4. Show the done state (the steps all done, the page doesn't jump).

### 8.6 Preview (iPad) and the done state

- **Preview** (`How it will look`, an aside): a card with the challenge's
  row as Groups will show it: title the name, subtitle `draftRule` (`Most km
  in October`), leading `RowIcon` in `challengeColor` with `ChallengeIcon`
  (counted tracker only when it binds as it is and you take part); or
  `Pick what it counts and give it a name to see it here.`
- **Done**: `h1` `{name} is ready` (else `It is ready`); lede: group → `The
  group’s members can open it now.`; invitees → `Post the invite so they
  hear about it. It mentions them on Bluesky.`; else `Share it to Bluesky
  so people can find it.` Foot (a `.scrollFoot` with no hint, placed as
  §8.3's): group → `Open the challenge` (primary) →
  replace with `.challenge(uri:)`; public → first a status line (empty
  online; offline `Sharing to Bluesky needs a connection.`), then `Open it`
  (secondary/outline) and the primary `Write the invite post` (with
  invitees) / `Share to Bluesky` → the composer with
  `challengeInvitePayload(challenge:, mentions: invitees, session:)`.
  Offline the primary stays in reach in its disabled look, its hint the
  status line, and a press does nothing (the web shipped §19.1 item 7's
  fix this way). The exit (`Close`) also opens the challenge.

### 8.7 Leave guard

Exit with a source chosen and nothing made: `ConfirmSheet` title `Leave
without making {name}?` (else `Leave without making it?`), message `What
you’ve set up so far isn’t kept.`, buttons `Keep going` / `Leave`, close
named `Keep setting it up`. `.interactiveDismissDisabled(true)` on the cover.

### 8.8 Native additions (optional, gated)

- **Suggest a name** with the on-device Foundation Models
  (`SystemLanguageModel.default`, only when `.availability == .available`):
  a small `Suggest` text button beside `Name` on the rules step that asks
  for three short names from the metric, the rule and the month (a
  `@Generable struct NameIdeas { @Guide(description: "…", .count(3)) var
  names: [String] }`, the guide text asking for at most 40 characters,
  sentence case, no emoji, no exclamation marks; check each answer in code
  too, since a guide is a request, not a guarantee), shown
  as `Pick` chips; never filled in without a tap. Hidden when unavailable.
  See open question 7.

---

## 9. Leaderboard (`screens/leaderboard/Leaderboard.jsx`; not drawn)

### 9.1 Entry

`/leaderboard` (You tab), from Achievements' `Leaderboard` row; a cold link
builds `[.achievements, .leaderboard]` (the web's back says Achievements).

### 9.2 Model (`LeaderboardModel`, port of `useLeaderboard`)

`levelingService.loadLeaderboard(limit: 50, onError:)` (AV, rows with XP
above 0 by XP) once on appear and on `refresh()`, joined with
`getProfiles`; shown 20 at
a time (`showMore()` adds 20); each row `{ rank, did, xp, level, title,
name (display name, else handle, else the DID's first 16 + "…"),
handle, avatar, you }` (`level`/`title` from `levelingFromXp(xp)`). Blocked either
way are dropped and the ranks close up (`BlockSet.both`); the web filters
the **shown slice** (after the 20-row page), so a page can hold fewer than
20 rows. `loading` starts true; a read that throws still ends `loading`.
`failed` when the last read didn't come back (an error, not an empty
board); a failed refresh keeps the rows it had (and its page). `settled`
once the first read has come back, so a refresh keeps the page it has
instead of going back to its loading shape. Coming back online after a
failed read reads again by itself. Supporters: one batched supporter read
for the shown rows. Your own level: `LevelingModel` (§10.2). (§19.1 item 5:
the web shipped the `failed` result.)

### 9.3 Layout

Phone: sub-page, title `Leaderboard`, the list (padding top 16). iPad: a
680 pt column, the board in a surface card (radius `--r-card-lg`, a 1 pt
`fill2` ring).

- Over the list, when `privateXp > 0` and there are rows:
  `LeaderboardWords.privateXpNote`, `What you keep in private spaces doesn’t
  count here.` (caption 500 `dim`). The board is the public total, so the
  words under it and your own row are `publicXp` and `publicLevel`.
- Not settled, no rows: `LoadingRegion` `Loading the leaderboard`, four
  skeleton rows in a list labelled `Leaderboard`.
- Rows: a list labelled `Accounts by XP`; each `ListRow(size: .lg)`:
  leading the rank (24 pt wide, secondary 800 `dim`, right-aligned; read as
  `{1st}, `) and a 36 pt avatar (yours: the ink `You`); title `You` or the
  name, then the supporter badge (xs) when they support; subtitle `Level {9}
  · {Committed}`; value **`{4,160}`** ` XP`; your row `.isSelected` on the
  `fill-on` look; the row opens their profile (yours: You). No chevron.
- `Show more` (secondary sm) while more are held.
- Not shown in the top rows and XP above 0: `You’re not in the top {n} yet.
  You have {1,240} XP, level {7}.` (caption 500 `dim`; `{n}` is the number
  of rows shown now, 20 on the first page, not a fixed 20).
- No rows: `EmptyState` (heading level 2, live): online and `failed` →
  alert icon, `Couldn’t load the leaderboard` / `The social feed didn’t
  answer just now. Your own level is below.`; else trophy, online `The
  leaderboard comes online soon` / `Everyone’s levels show here once it’s
  running. Your own level is below.`; offline `The leaderboard needs a
  connection` / `It loads once you’re back online. Your own level is
  below.`; action (online and configured) `Try again` (secondary sm, busy
  `Loading the leaderboard`) → refresh, focus to the title when it brings
  rows (§1.3). Then a one-row list labelled `Your level`: you (ink avatar),
  title your display name (else handle, else `You`), subtitle `Level {n} ·
  {title}`, value **XP** ` XP`, `.isSelected`, → Achievements. It has no
  label of its own any more: it is named by what it shows, "{name}, Level
  {n} · {title}, {xp} XP" (WCAG 2.5.3), in the list named `Your level`, the
  chevron (a link trait) saying it opens.
- `.refreshable` → refresh.

---

## 10. Achievements (`screens/achievements/Achievements.jsx`; not drawn)

### 10.1 Entry

`/achievements` (You tab), from You's level card and badges row, the level-up
toast's `See it` (any page; file 11 effects), Settings (none today). A cold
link builds `[.achievements]`.

### 10.2 Model (`LevelingModel`, port of `useLeveling`)

- Local: `Leveling.derive(trackers, entriesByTracker, folders, challenges,
  participations, follows, likes, dashboards, referrals)` (TrackerKit port
  of `utils/leveling.js`; the score is web D-46's and mirrors `sql/035`, 04
  §2.14: a day's first four trackers 20, 10, 6 and 4, a week with four days
  30, the rest up to a cap each; backfill and logs over a week late excluded;
  streaks and dashboards feed badges only; and since `ddecb23` the stats also count `groupNames`, the folders that
  are a group's descriptor, so the breakdown splits Areas from Groups you
  named, §10.3; the total is unchanged). The derivation takes `now` (the app's
  minute clock): streak badges are read at it, and it recomputes when the
  day changes as well as when the records do. The curve is 04 §2.14.2's; titles
  `Sprout` 1, `Habitual` 3, `Committed` 6, `Dedicated` 10, `Relentless` 15,
  `Unstoppable` 20, `Legendary` 30.
- `referrals`: `referralService.loadReferralCount(did)` (AV, 0 dark),
  injected into the local derivation.
- The AppView's XP: `levelingService.loadLevel(did)` (AV), re-read when the
  local public XP changes. It is always a moment behind a log just made and
  never sees a private space, so it counts only where it is the higher of the
  two public totals (`source: appview`), and is then asked once more after
  5 s (a deleted record it hadn't heard of). What private spaces earned goes
  on top (`Leveling.own`, 04 §2.14.5a). `publicLevel` is what other people see.
- `equippedBadge` and `claimedLevel` from the store's `progress` record.
- The input carries the store's check-ins and their occurrences (their streaks
  earn badges) and how many of its challenges and participations are in a space.

### 10.3 Layout

Phone: sub-page (`Page`) titled `Achievements`; iPad: `PageColumns`, the
main column and a rail.

- **Before the first load** (`store.status != .ready`): hold the shapes, not
  "Level 1 / No badges yet": `LoadingRegion` `Loading your level and
  badges` with a level card shape (55%×26, an 8 pt bar, 40%×13) and a panel
  (45%×18 and two skeleton rows). When that first load **failed**
  (`store.status == .error`, nothing on this device): `LoadFailed` (§1.4)
  in their place, its retry the page's load retry (held by the page, not
  the card, so focus moves on when the card goes).
- **Level panel** (main column): `LevelCard` from
  `YouSettings.levelCardProps(leveling)`: `Level {9}` + title, `{340} XP to
  {10}` (`xpToNext` now the number; the card prints it in the locale's
  digits), the ink progress, accessible label `Level {9}, {Committed}.
  {340} XP to {10}.` (the card's words in the order it prints them, WCAG
  2.5.3; it read `XP to level {10}.` before; the XP grouped, `1,140`); note `YouSettings.levelNote`: `{4,160} XP in all ·
  {Dedicated} at level {10}` (no next title at the top). Under it a list
  labelled `More about your level` with one row `Leaderboard`, subtitle
  `Everyone’s levels, ranked by XP` (configured) or `Comes online soon`, →
  `.leaderboard`.
- **The badge you wear** (`Section`, meta `{11} of {38} earned`, from the gallery's
  `earned` and `total`):
  - none earned and none lost: `EmptyState` (star) `No badges yet` / `Log
    your first entry to earn one. The ones you earn can be worn beside your
    name.`
  - a lost badge (the record names one you no longer hold): a status line
    `You still wear {On fire}, which you no longer hold. Take it off, or
    wear one you have.` and a secondary sm `Take off {On fire}` →
    `equipBadge("")` (OFF), toast `Took off {On fire}.`, focus to `None`.
  - the page's one privacy sentence, after the lost line and before the
    choice: `PrivacyNote(.public)` `The badge you wear is public. It shows
    beside your name wherever your level does.` (wearing one writes the
    public `progress` record; it describes the choice group, its
    `.accessibilityHint`). Shipped words; §19.1 item 12.
  - earned: `ChoiceGroup` (legend `Wear one beside your name`, hidden):
    `None` / `Just your name.`, then each of the gallery's `wear` (web P21.4:
    of a family the furthest earned, and the one worn; `BadgeIcon(24)` as
    its icon, title its name, description how it is earned). Choosing →
    `equipBadge(id)` (OFF, writes the public `progress` record). With a lost
    badge, none is selected (so choosing None is a real change).
- **Still to earn** (`Section`): a list labelled `Badges still to earn`,
  rows (lg): leading `BadgeIcon(44, locked)`, title, subtitle how, value how far
  along it is (`24 of 30`) where the gallery has it; the first of them, if it has
  one, also draws a small ink `ProgressBar` under its words, and reads `{how}, {24 of
  30}` as its value. Only the next of each family is listed, the nearest first (web
  P21.4). Or `You have every badge there is.`
- **How you earned XP** (`Section` in the rail on iPad, last on phone):
  a list labelled `XP by where it came from` of `YouSettings.xpRows(sources)`
  (sources with `count > 0` only) as rows (lg): title (`Logging`, `From other
  apps`, `Full weeks`, `Project steps`, `Goals reached`, `Projects finished`,
  `Checkpoints reached`, `Trackers`, `Areas`, `Groups you named`,
  `Challenges you started`, `Challenges you joined`, `Following`, `Likes`,
  `Invites`),
  subtitle `{142} days, up to 40 XP each` (nouns: days, days logged for you,
  weeks with 4 days logged, steps finished, goals, projects, checkpoints, trackers, areas, groups named, challenges started,
  challenges joined, people followed, likes given, friends brought in;
  singular for one; `× {w} XP` from the source's `each`; past a cap `The first
  {5} of {10} trackers × 20 XP`, 05 §2.31.3). Since `ddecb23` (P8.4) the old
  `Folders` row is two: 04's `Leveling.computeXp` counts a group's
  descriptor folder apart from your areas, both at the folder weight 8,
  so `Areas` / `2 areas × 8 XP` and `Groups you named` / `1 group named ×
  8 XP` (the `groupFolder` source carries `each: 8`; a folder's private
  part never counts) (§20.2). Value
  **`{1,704} XP`**; biggest first, ties by title. Under it, with any row,
  `YouSettings.xpDayNote` (`The first tracker you log in a day earns 20 XP, and
  the next three 10, 6 and 4.`, web D-46), and `YouSettings.xpReachedNote` where
  `YouSettings.reachedCut(sources)` (a month held more goals, checkpoints and finished
  projects than earn). Then: when the source
  is the AppView (`source == appview`, i.e. `loadLevel` answered with an
  `xp`), `YouSettings.xpDifferenceWords(xpRowsTotal(rows), xp)`: the server more
  → `This device counts {x} XP. Your total, {y} XP, comes from the server,
  which also sees what other people’s records add.`; else `""`, and then (and
  whenever the source is local) `Streaks and boards earn badges, not XP.`
  Above either, when `privateXp > 0`, `YouSettings.privateXpNote`: `What you
  keep in private spaces counts here, but not in the level other people see.`
  (§19.1 item 12: the shipped words are the proposal's; vectors in §20.1).
  No rows:
  `Nothing yet. Logging, showing up each day and joining challenges all earn
  XP.`

### 10.4 Badges on iOS (`BadgeIcon`, `utils/youSettings.js#badgeLook`)

Each badge id has a look: an icon from the DesignSystem set on a label's
tint, the icon in the label's ink, a sentence-case name and how it is earned: 05
§2.31.3's table has all 38 (web P21.4; `unstoppable` is `A month straight` and
`dedicated` `30 days in` since). An unknown id
reads `star`/`grey`, its catalog name (else `A badge`) and `{desc}.`.
Sizes 24 (beside a name, in a choice card), 34 (the default; You's stack,
up to 3, each after the first overlapping the one before by 8 with a 2 pt
ring in the page colour, the surface colour on iPad), 44 (a locked row);
the glyph inside is 13, 17 and 22 pt respectively (on iPad the worn badge
beside You's name grows to 32 with a 17 pt glyph). Locked: the neutral
avatar grey with the icon in `dim`. Decorative: the words beside it name
the badge. `SupporterBadge`: `.sm` is a 28 pt neutral chip with a 14 pt
heart and `Supporter` (You's head, profiles); `.xs` a 22 pt badge-tone chip
with a 12 pt heart, set after a real space in running text (cards, replies,
leaderboard rows); never coloured. Its words are its accessible name
(`Supporter`): beside a name (`.xs`) the heading or row holding it reads
"Mira Okafor · Supporter" (the web puts a hidden ` · ` before it, since a
comma in a separate hidden span read "Mira Okafor , Supporter"); You's
`.sm` chip sits outside the heading and reads `Supporter`. Port: for `.xs`
the containing element's label joins name and badge with ` · `. Use this look on
someone's profile too (the web's Badges tab still shows the legacy emoji and
Title Case catalog name, "On Fire": port it with `badgeLook` so a badge reads
the same everywhere; §19). Since 2027-01-01 the web's supporter badge is no
chip: a seal-shaped mark with no word, a button named `Supporter` that opens
a sheet saying whose badge it is, and on a profile it follows the name where
it was a chip among the chips (web spec §6, D-47). Not carried: the app
keeps the chip described here (00's I-146).

---

## 11. Settings: the page and the shared rows (`settings/Settings.jsx`, `SettingsRows.jsx`)

### 11.1 Entry

`/settings` (You tab): You's `All settings` (the settings section's
action). It is also where Stripe's checkout returns (`?support=success&
session_id=…` or `?support=cancelled`; §12.8). Native back: `You`.

### 11.2 The rows model (`SettingsRows`, port of `useRows`)

One model for both surfaces: You's one list (`layout: .list`) and the
Settings page (`layout: .sections`, `full: true`). Each row `{ id, group,
title, value?, destination | action }`: one line, its title and its value,
never a line under them (web spec §10.49, 2027-01-01; until then
`engagement` read `For new trackers` under its title and `streak`
`Check-in records stay public.`, which their sheets say, §12.4 and §12.5).
Before the account's first load (`store.status != .ready`), account rows
print **no value** (never defaults that may not be yours).

| id | Group | Title | Value | Opens | Shown |
|---|---|---|---|---|---|
| `checkins` | When you’re asked | `Check-ins` | `CheckinsWord`: the count, `None`, or nothing while unknown | `.checkins` (file 11 §6) | always |
| `pause` | When you’re asked | `Pause check-ins` | `Off`, `Until tomorrow`, `Until {Mon 26 Oct}` | pause sheet (§12.2) | with a check-in, or while paused |
| `visibility` | Sharing | `New trackers start as` | `Public` / `Off your profile` | choice sheet | always |
| `engagement` | Sharing | `Who can like and reply` | `Everyone`, `Followers`, `People you follow`, `Mutuals`, `No one` | choice sheet | always |
| `streak` | Sharing | `Show my streak on my profile` | `On` / `Off` | choice sheet | check-ins unknown or 1+ |
| `spaces` | Sharing | `Private spaces` | `SpacesView.spacesRowValue`: nothing (checking or no answer), `Not available`, `Just you`, `{2} groups`, as many as its page lists (the web counts Atmosphere Groups' spaces too) | `.spaces` (§16) | Settings always; You only where spaces work |
| `autoShare` | Sharing | `Post to Bluesky as you log` | `On` / `Paused` | choice sheet | Settings only |
| `theme` | Appearance and keys | `Theme` | `System`, `Light`, `Dark` | choice sheet | always |
| `units` (`ddecb23`, D-24) | Appearance and keys | `Units` | `YouSettings.unitsWord(unitsOf(preferences))`: `Metric` / `Imperial`, the device's region until the account chooses (nothing before the first load) | units sheet (§12.6) | always (You and Settings) |
| `keys` | Appearance and keys | `Keyboard shortcuts` | `On` / `Off` | choice sheet | iOS: only when a hardware keyboard is attached (`GCKeyboard.coalesced`) or on iPad |
| `haptics` | Appearance and keys | `Vibrate on a tap` | `On` / `Off` | choice sheet | Settings only, and only on a device with a haptic engine (`CHHapticEngine.capabilitiesForHardware().supportsHaptics`: iPhone yes, iPad no) |
| `accounts` (`2ac5180`, P9.1) | Your account | `Accounts` | `accountsRowValue(n)` (`utils/accounts.js`, 03 §1.24), `n` the accounts signed in here (03 §2.2a's `accounts`, `signedIn`): `{2} signed in` once `n > 1`, else nothing; read from this device's list, so not held for the first load | the Accounts sheet: 11's `openAccounts()`, the `.accounts` overlay (11 §2.8), drawn by 11 §11.3 | always (You and Settings) |
| `notifications` | Your account | `Notifications` | `{2} new` or nothing | `.notifications` | always |
| `emailNews` (D-41) | Your account | `Email newsletter` | `On` / `Off` | choice sheet (§12.6a) | Settings only, and only while the server keeps an address for the account |
| `emailNotify` (D-41) | Your account | `Email notifications` | `On` / `Off` | choice sheet (§12.6a) | as `emailNews` |
| `blocked` | Your account | `Blocked accounts` | the count; `None` only once `ownRecordsState == .known` (else nothing while there are none) | `.blockedAccounts` | always |
| `data` | Your account | `Your data` | `Download` (nothing before the first load) | data sheet | always |
| `agent` | Your account | `Agent access` | | agent sheet (§12.11) | Settings only |
| `deleteAccount` | Your account, last | `Delete account` | | `.deleteAccount`, a page (§12.12) | Settings only, for a sample account too |
| `support` | Support | `Support the app` | `Supporter` (not on You, whose head wears the badge) | support sheet | web: you are a supporter (since 2027-01-01 everyone else has the Support card over the rows instead, D-47; it was Stripe on, a Patreon URL, or you are a supporter; not carried, 00's I-146); iOS: 24 §8.1's `SupportSheetModel.rowShown` (§12.7) |
| `referral` | Support | `You were invited` | the inviter's name | referral sheet (§14.4) | while a `?ref=` invite is unanswered |
| `invite` | Support | `Invite friends` | | `.invites` | always |
| `replay` | About | `Replay first run` | | `OnboardingStore.open()` | Settings only |
| `privacy` (`ddecb23`, #168) | About | `Privacy policy` | | 11's `openLegal(.privacy)` (the Safari sheet, C-194) | Settings only; left out when `LegalPage.privacy.url(config)` is nil (no `AppConfig.privacyPolicyURL`, a Debug build) |
| `terms` (`ddecb23`) | About | `Terms of use` | | `openLegal(.terms)` | Settings only |
| `contact` (`ddecb23`) | About | `Contact` | | `openLegal(.contact)` | Settings only; left out when its URL is nil (no `webAppURL`) |

Groups (Settings page headings, in order): `When you’re asked`, `Sharing`,
`Appearance and keys`, `Your account`, `Support`, `About`.

The legal rows are the web's in-app links to `/privacy`, `/terms` and
`/contact` (`constants/legal.js`' paths; the same pages the landing's foot
links). iOS draws no legal page (11's C-194): each row is a `Button`
calling `openLegal(_:)` with the link trait (as 11's landing links), a
chevron, no value; the sheet opens over Settings. These three are the one
exception to §11.3's "never a link trait" for a row that opens a sheet:
what opens is a web page, not a sheet of the app's own. A row whose URL is
nil is left out rather than opening a blank sheet (11's rule; a Release
build always has both URLs: 00 §1.3 edit 8's two Release checks,
`TRACKER_WEB_APP_URL` and, from 24 §9.2, `TRACKER_PRIVACY_POLICY_URL`).

### 11.3 Row look

D16's row: 50 pt, the title 16/700, the value 15/600 `dim`, a chevron in
`iconDim`; separators are rules. No row has a subtitle (§11.2). A row with a
destination is a `NavigationLink(value:)`; an action row a `Button`. The row
is one element: "{title}, {value}"; a pressed-state highlight. Every row that opens a sheet (pause, visibility,
engagement, streak, autoShare, theme, units, keys, haptics, data, agent, support,
referral) is marked as opening one on the web (`aria-haspopup="dialog"`; since
`2ac5180` `accounts` too, whose sheet is 11's overlay):
SwiftUI has no pop-up trait, so it is a `Button` (never a link trait) and
VoiceOver hears the sheet's title once it opens. Use a plain `LazyVStack` of `ListRow`s (not a
system `List`/`Form`, whose look is iOS grouped-insets, not D16).

### 11.4 The Settings page layout

- Phone: sub-page titled `Settings`; the sections (24 apart), each a
  heading titled by its group over its rows (the list named by the heading;
  the web made them headings over lists, not six regions each holding a
  list of the same name); then the About block under the About rows; then
  Sign out (§12.10).
- iPad: a 680 pt column; each section a surface panel (radius
  `--r-card-lg`, a 1 pt `fill2` ring, padding 12/20/8).
- **About** (after `Replay first run` and, since `ddecb23`, the rows
  `Privacy policy`, `Terms of use` and `Contact`, §11.2): iOS: `Version {1.0} ({42})` from the
  bundle (`CFBundleShortVersionString`, `CFBundleVersion`), secondary 600
  `dim`. The web's `Check for a new version` button (and its toasts `A new
  version is ready. It opens the next time you come back to the app.`,
  `You have the latest version.`, `Couldn’t check for a new version. Try
  again later.`, offline line `You’re offline. Checking needs a
  connection.`) has no App Store equivalent: drop it (open question 9).
- **Agent access** (the web built it at P6.18): the `agent` row in Your
  account opens the agent sheet (§12.11). 00 §8 I-39's default ("not in
  v1, no web screen uses it") no longer holds; this spec builds it in v1,
  Settings only, as the web does (see §19.2).

---

## 12. Settings sheets (`ChoiceSheet.jsx`, `PauseSheet.jsx`, `SignOut.jsx`, the sheets inside `SettingsRows.jsx`)

### 12.1 `ChoiceSheet`

A `.sheet` (content-sized detent) / iPad form sheet: title, optional
description, a `ChoiceGroup` (legend = the title, hidden) of `ChoiceCard`s
(title, description, optional `badge`), an optional note (caption 600
`dim`), optional extra content, and the foot `Done` (primary, full).
Choosing applies at once (the row behind already reads the new value); Done,
swipe or Esc close it. VoiceOver focus starts on the chosen card.

### 12.2 Pause check-ins (`PauseCheckinsSheet`)

- Paused (`YouSettings.pauseOf(checkins, now)`): title `Check-ins are
  paused`, message `Until {Monday 26 October}. They come back that day, and
  the paused days don’t break a streak.`; foot `Keep them paused` /
  `Resume now` (busy `Resuming`) → `resumeCheckins()` (OFF); toast
  `Check-ins are back on.`; error toast `Couldn’t resume your check-ins.
  Try again.`
- Not paused: title `Pause check-ins`, message `None of them asks while
  they’re paused, and the paused days don’t break a streak. Your check-in
  setup is public, so the pause and the day it ends are too.`; a
  `ChoiceGroup` legend `Until` (visible): `Tomorrow`, `A week from now`,
  `Two weeks from now` each with `Back on {Monday 19 October}`, and `A day
  you pick` / `Check-ins come back that day.`, which when chosen holds a
  date field `Back on` (`DatePicker`, range tomorrow…a year and a day,
  default a week ahead); errors (`Choose how long.`, `Pick a day.`, `Pick a
  day after today.`, `Pick a day within a year.`) under it (announced).
  Each opening starts on `Tomorrow`. Foot `Cancel` / `Pause check-ins` (busy
  `Pausing`) → `pauseCheckins(until)` (OFF); toast `Check-ins are paused
  until {Monday 26 October}.`; failure toast `Couldn’t pause your check-ins.
  Try again.`

### 12.3 New trackers start as (D-6, D-20, D-35)

Title `New trackers start as`; description `Each tracker can change it
later, in its own settings. Copies start this way too, unless your original
is off your profile. Health trackers always ask.`; choices
`Public` / `On your profile and in the feed. Like a Bluesky post, anyone
can read it.` with the badge `Default`, and `Off your profile` / `Kept out of the feed and off your
profile. Still public data, like an unlisted link.` → `setDefaultVisibility(v)` (OFF).

### 12.4 Who can like and reply (default for new trackers)

Title `Who can like and reply`; description `New trackers start with this.
Each tracker can change it in its own settings.`; choices `Everyone` /
`Anyone can like and reply.`; `Followers` / `Only people who follow you.`;
`People you follow` / `Only people you follow.`; `Mutuals` / `Only people
you follow who follow you back.`; `No one` / `No new likes or replies.` →
`setDefaultEngagement(v)` (OFF).

Extra, when some of your public-repo trackers (`engagementTargets`: not in a
space) read differently (`effectiveEngagement(t) != mode`): a secondary sm
`Use it for all {10} trackers` (busy `Changing every tracker`) →
`applyEngagementToAll(mode, include: not in a space)` (OFF); the note under
it: `{None of them use it yet | {3} of them {uses|use} something else now}.
This replaces what each one says; likes and replies they already have
stay.` Toast `YouSettings.engagementAppliedWords(mode, n)` (`n` the trackers
it stamped; one sentence per mode, never the option's label dropped into a
frame): `{Anyone | Only people who follow you | Only people you follow |
Only people you follow who follow you back} can like and reply on {your
tracker | all {n} trackers} now.`; `nobody` → `No one can like or reply on
{your tracker | any of your {n} trackers} now.` (an unknown mode reads as
`everyone`; vectors in §20.1). The shipped words differ from 13's proposal
(`Anyone can like and reply on all {10} trackers.`, `No one can like or
reply on {10} trackers now.`): both end in `now.`, and `nobody` says `any of
your`. Failure toast `Couldn’t change every tracker. Try again.`

### 12.5 Show my streak on my profile (D-10, D-16)

Title `Show my streak on my profile`; choices `On` / `Your check-in streak
shows on your profile in this app.` and `Off` / `This app keeps it off your
profile.`; the note `Check-in records are public, so anyone can still work
out your streak.` → `setShowStreak(v == "on")` (OFF).

### 12.6 Post to Bluesky as you log, Theme, Units, Keyboard shortcuts, Vibrate on a tap

- `Post to Bluesky as you log`: description `For every tracker at once.
  Each one chooses whether and when it posts.`; `On` / `Trackers set to post
  to Bluesky do, on your own account.`; `Paused` / `Nothing posts, whatever
  each tracker is set to.` → `setAutoShareEnabled(v == "on")` (OFF).
- `Theme`: `System` / `Follows this device’s light or dark setting.`;
  `Light` / `Always light.`; `Dark` / `Always dark.` → `ThemeController.set`
  (applies at once: the window's `overrideUserInterfaceStyle` /
  `.preferredColorScheme`) and `savePreferences({ theme })` (OFF, synced;
  another device's change arrives through the preferences sync, file 11
  §2.13).
- `Units` (since `ddecb23`, D-24, D-25; `UnitsSheet.swift`): `ChoiceSheet`'s
  look with one difference, so its own view: title `Units`, no
  description, foot one full `Done` (closes); `ChoiceGroup` (legend
  `Units`, hidden) of `YouSettings.unitsChoices()`: `Metric` / `km, kg,
  °C`; `Imperial` / `mi, lb, °F`. Selected: `YouSettings.unitsOf(
  preferences)` (05's Swift `YouSettings.unitsOf(_:locale:)`, the locale
  from the store's clock), the account's `units` when it has chosen, else
  the device's region (07's `units.systemFromPreference` over
  `defaultSystem`: the region in `IMPERIAL_REGIONS`, the US, Liberia,
  Myanmar and the US territories, → `imperial`, every other region, Great
  Britain included, → `metric`; on iOS 07's `Units.deviceSystem(locale:)`
  reads `locale.region` through the same set, never
  `Locale.measurementSystem`, which is not one to one with it: 07's
  C-158). Choosing → `store.setUnits(v)` (02's `setUnits(_ system:
  UnitSystem)`: `savePreferences({ units })`, OFF, synced; 02's computed
  `unitsViewer` reads `preferences.units`, so every figure on every screen
  re-reads at once). The
  difference: until the account has chosen (`preferences.units` is neither
  value), the card shown selected is only the device's default, and
  tapping it (or Space on it with a hardware keyboard) is a choice too, so
  that default becomes every device's; a radio already selected fires no
  change, so the card needs its own tap action. Opening and closing write
  nothing. No toast (the row's value changes under the sheet).
- `Keyboard shortcuts`: description `On this device only. They never fire
  while you type.`; `On` / `Space starts a check-in on Home, N makes a
  tracker, / searches, and a check-in answers to 1 to 5, N and L.`; `Off` /
  `No single-key shortcuts. Tab and Enter still reach everything.` →
  `CheckinDevice.setKeyboardShortcuts(on)` (per device, D-17). The web's
  two descriptions changed with its Search and commands (D-49,
  2027-01-01) to name keys the app doesn't have; the app keeps these (00,
  C-318, I-147).
- `Vibrate on a tap`: description `A short buzz when you log, like or tick
  a step, where the device can.`; `On`, `Off` → `setHaptics(on)` (OFF,
  synced).

### 12.6a Email newsletter and Email notifications (D-41, `useEmailChoices`; BFF)

Two `ChoiceSheet`s (§12.1) over `EmailChoicesModel` (03 §2.4.16), which the
Settings page reads when it opens and again as the connection comes back. A
read that fails keeps what was known, so the rows never come and go with it.
What they print is the web's (`utils/youSettings.js`): each opens with
`YouSettings.emailSheetWords` (`Sent to {address}, the address your account host
shares with us. Change it with your account host.`), then `emailNewsChoices` or
`emailNotificationChoices`. The choice is the server's, not a record: it shows at
once and, when it isn't kept, goes back with the toast `Couldn’t save your email
choice. Try again.`. The address is in memory only, and gone with the page.

### 12.7 Support the app (`useSupportInfo`; BFF)

**Model** (`SupportModel`, port of `useSupportInfo`, one shared reading):
`supporterService.fetchSupportInfo(oauthClient)` when signed in and again 3 s
later (one read in flight at a time; a read within 1.5 s of the last,
`RECENT_MS`, returns the shared reading unless forced); `{ supporter: {
active, tier, source, sources } | nil, stripeConfigured }` (S0.7,
`backend/api/stripe/status.js`: `source` the provider of the most
recently updated active support, else of the latest; `sources` every
provider active now, in the order `apple`, `patreon`, `stripe`, empty when
none is; the backend also answers `appStoreConfigured`, which the web
doesn't read); a failed read (`ok:
false`) keeps what this account knew (a supporter is never offered checkout
again on a flaky connection); signing out clears it; another account's
reading never shows (an account change, §1.3). `isSupporter`
(`supporter.active`), `showStripe` (`stripeEnabled && stripeConfigured !=
false`), `patreonUrl`. `recheckSupportAfterCheckout()` forces reads at 3, 8
and 15 s, stopping once `active`. `startCheckout(oauthClient, plan)` posts
the form `{ plan, session_token }` (the backend takes the account from the
session, never a DID from the form) and throws `Not signed in.` with no
session; `openBillingPortal` posts `{ session_token }`. On iOS the file
`Store/Social/SupportModel.swift` is this file's and its behaviour 24
§6.7's (00 C-93): the server rules above plus the App Store's reading.

**The sheet** (the web's; on iOS 24 §8 owns the row and the sheet, C-93)
(title `Support the app`; foot secondary full: `Done` for a supporter, else
`Not now`, never `Close` again, since the sheet's × already has that name):

- supporter: description `You’re a supporter. Thank you.`; then, in this
  order (`useSupportInfo.js#supportSheetChoice`, since PR #174's review):
  Patreon-sourced (`source == patreon`, the newest support) with a Patreon
  URL and no Stripe plan to manage (`manageStripe` false) → `Manage on
  Patreon` (opens Safari); else support through the App Store and none
  through Stripe (`appStoreOnly`: `sources` holds `apple` and not
  `stripe`) → the note `You support the app through the App Store. You
  can change it in your Apple Account settings.` and no button (Stripe's
  portal would have nothing to show); else a Stripe plan counts (`sources`
  holds `stripe`; with no `sources`, an older backend, `source` alone)
  and Stripe is on (`manageStripe`) → `Manage your support` (disabled
  offline) → `openBillingPortal(oauthClient)`; else nothing to press.
- not a supporter: description `Support pays for running the app, and a
  supporter badge shows beside your name.` (with free limits set, 24 §8's
  words; 00 C-304);
  Stripe → `Monthly` (primary sm; busy `Opening checkout`) and `Yearly`
  (secondary sm) → `startCheckout(oauthClient, plan)`; Patreon → `On
  Patreon`; with Stripe the note `Checkout shows the price before you pay,
  and you can stop any time.`
- offline with something to press (`supportActions`: a supporter →
  `Manage on Patreon` or `Manage your support` shows; else Stripe on or a
  Patreon URL): `You’re offline. Supporting needs a connection.`
- Errors toast the thrown message, else `Couldn’t start checkout. Try
  again.` / `Couldn’t open billing. Try again.` (error); signed out `Sign in
  first to become a supporter.` (info, 3 s). `Yearly` is also disabled while
  a checkout is starting; on a supporter, `Manage on Patreon` shows only
  when the newest support came through Patreon (`source == patreon`), a
  Patreon URL exists and `manageStripe` is false, and `Manage your
  support` only when a Stripe plan counts and Stripe is on; a supporter
  with neither has only `Done` and no offline line (focus then starts on
  the sheet).

**iOS** (00 C-93): 24 §8 owns the row and the sheet: the row's Shown is
24 §8.1's `SupportSheetModel.rowShown`, and the sheet sells the two App
Store plans, with no Stripe, Patreon or outside link (C-91). The web's
`appStoreOnly` note has no iOS twin: a supporter through this Apple
Account reads 24 §8.3's `active`, `ending`, `grace` or `billingRetry`
words and `Manage your support` (the system's manage sheet), one through
another Apple Account `otherAppleAccount`, one through Stripe or Patreon
24's `web` or `patreon` words. Until StoreKit is attached (README N6.5),
`offers` stays `.unavailable`, so the row shows only to existing
supporters, read-only (C-93). What stays this file's is the row's place
(§11.2) and `SupportModel`'s file.

### 12.8 Stripe's return (`useSupportReturn`)

On the web, `/settings?support=success|cancelled` toasts: `success`
`Thank you for supporting the app. Your badge shows once the payment is
confirmed.` (info, 6 s), then re-reads the status at 3, 8 and 15 s
(`recheckSupportAfterCheckout()`); `cancelled` `Checkout cancelled.
Nothing was charged.` (info, 4 s); the query is stripped. On iOS: none
(00 C-93, 24 §11.3; a purchase the backend can't verify yet re-reads
through 24 §6.7's `recheckAfterPurchase`).

### 12.9 Your data (P6.17)

Title `Your data`; description `Your trackers and entries, check-ins,
areas, challenges, boards, follows, likes, blocks, profile and settings
as one file, saved to this device. Your replies aren’t in it yet. Your
account keeps it all; this is a copy.` (`YouSettings.YOUR_DATA_WORDS`;
`areas` replaced `folders` in `ddecb23`); body: when the account's first load
failed with nothing on this device (inside the shell a store that isn't
ready has failed: the boot screen covers idle and loading),
`NotLoadedNote(what: "the file", again:)` (§1.4; the old `Your account is
still loading. The file is ready once it has.` is gone); since `ddecb23`,
once ready, the private parts' line when any apply: `held =
ExportData.accountPartsHold(store, partsState:)` (05, over 08's
`privatePartsHold` and `routeHold`; `partsState` the store's, 02), and
when it is non-nil `ExportData.accountExportNote(held)` as a sheet note:
while the parts may still be read (`hold == "loading"`) `The file waits
for Ride’s Heart rate: it’s kept in your private space, which hasn’t
loaded yet.`; where they can't be (`unavailable`) `The file won’t have
Ride’s Heart rate and Running’s routes: they’re kept in your private
space, which isn’t available here.` (§20.2; 05 has the rest); then `For one
tracker as a spreadsheet, export it from that tracker’s settings.`; foot
`Cancel` / `Download` (disabled until ready, and while `hold ==
"loading"`, so the file never leaves out a value that is only still
loading; once a Try again lands, focus goes to Download). The file holds
the entries as their public records, then each row's private part in
`entryParts` and each area's in `folderParts` (05's
`ExportData.exportDocument`, its key order), so the whole account is in
it and nothing private is merged into a public record.
iOS: `ExportData.exportAllFile(_:now:)` (TrackerKit) handed to
`.savesFile($file, onSaved:onFailure:)` (`Tracker/App/FileSaver.swift`), which
asks with the system's own picker, `UIDocumentPickerViewController(forExporting:)`
(never `asCopy: true`: its Keep Both then writes over the older file); on
success toast `Saved {name} to this device.` and close, the name the file was
kept under (`tracker-data.json`, or what a rename or Keep Both made of it; the
web's toast names the file it offered); a throw toasts `Couldn’t make the file.
Try again.`; a Cancel says nothing. The picker takes a file, so one is written
to `tmp/exports/` while it is up and removed however it ends. The picker holds
it, not the sheet that asked: that one can be gone before the picker comes, two
seconds later, and a picker without its file has a Save that does nothing and
says nothing. One left by a run cut short goes at the next launch or when the
account changes (`ExportFile.clearSent`). Not
`.fileExporter`: it writes a copy of its own to the temporary folder and leaves
it there after a Cancel, and once its picker has gone without saying so
`isPresented` stays true and no press brings another. The picker sometimes comes
without the bar that holds the file's name (iOS 27.2's simulator, in any app).

### 12.10 Sign out (`SignOut.jsx`)

Under the rows on You and on Settings: a secondary sm `Sign out` (busy
`Signing out`) and beside it, on Settings only, `Signed in as @{handle}`
(caption 600 `dim`; You leaves it out, `handleInHead`, since its head
prints the handle: the web shipped §19.1 item 11).

- The warning (`YouSettings.signOutMessage(pending, hasDevice, hasHealth:,
  next:, unkept:)`; `next` the `entry` of the newest other account signed in here,
  the first of 03 §2.2a's `accounts` with `signedIn` and not `active`,
  the one `logout()` carries on as, else nil; `hasHealth`
  `healthDevice.state.hasLinks(did:)` for the account signing out, 25
  §9.4, C-236): queued
  changes → `One change hasn’t synced yet. It stays on this device and
  syncs the next time you sign in here.` / `{n} changes haven’t synced yet.
  They stay on this device and sync the next time you sign in here.`, or,
  of those this device's storage wouldn't take, `This device can’t keep it,
  and signing back in won’t bring it back.` (05 §2.31.4 has each case); this
  device's check-in settings → `This device forgets your check-in times and
  anything saved for later. Signing back in won’t bring them back.` (both
  when both apply); with `hasHealth` (iOS only, C-236) `This iPhone
  stops reading Apple Health for this account and forgets which trackers
  use it here.` after the device line; with `next` (since `2ac5180`,
  P9.1) `carryOnWords(next)` last: `You’ll carry on as @{handle}.` (`accountLabel`: `@handle`, else
  the display name, else the DID), so a sign-out with nothing queued and
  no device settings still asks when another account is signed in here.
- While this device's storage has everything, the press asks at once. When it
  doesn't, the button is busy first while `auth.unkeptChanges()` sends and
  stores what it can (at most 4 s), and the count left goes into the warning.
- With a warning: `ConfirmSheet` title `Sign out?`, message the warning
  (else `Everything has synced now.`), buttons `Stay signed in` / `Sign out`
  (busy `Signing out`). Without: sign out at once. The confirm passes the
  count it said (`logout(losing:)`); a refusal `"unkept"`, more than that,
  keeps the question up, or brings it up, with the new count.
- `AuthSession.logout()` → `{ ok, reason?, next }` (03 §3.4; resets the
  stores, the space store, the Books and Films records read (14's
  `LibraryStore`, P10; the web's `resetLibraries()`) and the caches, forgets this device's check-in
  settings for the account and removes its reminders, either way, and
  keeps its queued ops keyed by its DID). With `next`, the app carries on
  as that account: the stores swap to it in process and the shell starts
  over on Home (§1.3, 11 §2.1; the web reloads to `/` as it), and that
  account's reminders are planned (11 §7.4). With none, it returns to the
  landing. A refused sign-out (a clock only this device holds) toasts `The
  running clock is only on this device and can’t be saved yet. Sign out
  again to discard it.` (info, 6 s) and closes the confirm; a second press
  within 60 s (`DISCARD_CLOCK_WINDOW_MS`) discards the clock.

### 12.11 Agent access (`AgentSheet.jsx`, `utils/agentInstructions.js`; Settings only)

What an AI agent needs to read your trackers and log to them in your own
repo, with this app not in between (the `mcp/` server is the other route).

- A `.sheet` (content-sized) / iPad form sheet. Title `Agent access`;
  description `YouSettings.AGENT_ACCESS_WORDS`: `Instructions for an AI
  agent, like Claude, to read your trackers and log to them in your own
  account. The app isn’t in between.`
- Body: when the store is ready, one line (caption 600 `dim`) joining
  `agentTrackersWords(n)` and `agentSpaceWords(m)` with a space, or nothing
  when both are `""`: `n` =
  `AgentInstructions.loggableTrackers(trackers).count` (number, time, list
  and dataset; not archived, not connected, never in a space), `m` =
  `AgentInstructions.spaceTrackersLeftOut(trackers).count` (the loggable
  ones left out only because they are in a space): `They name the one
  tracker you log by hand.` / `They name the {n} trackers you log by
  hand.`; `Your tracker in a space isn’t in them, because what an agent
  logs is public.` / `Your {m} trackers in a space aren’t in them, because
  what an agent logs is public.` (vectors in §20.1). Not ready (the first
  load failed): `NotLoadedNote(what: "the instructions", again:)`.
- The host: `resolvePdsEndpoint(did)` (NET) once per visit, started when
  the sheet opens, raced against 4 s (`PDS_WAIT_MS`): a press never waits
  longer; without it (offline, no answer) the instructions say how to find
  the host, so both actions work offline. A failed lookup is asked again
  next press.
- Foot: `Copy` (secondary, busy `Copying`) and `Download SKILL.md`
  (primary full, busy `Making the file`), both disabled until the store is
  ready and while the other runs. The context is `{ handle, did,
  pdsEndpoint, trackers }` (`AgentContext`, 05).
  - Copy: `UIPasteboard.general.string = AgentInstructions.build(ctx)`;
    toast `Copied the instructions.` and close; a throw toasts `Couldn’t
    copy them. Download the file instead.` (error).
  - Download: `AgentInstructions.skillFile(ctx)` (`SKILL.md`,
    `text/markdown`) handed to `.savesFile` as Your data's is (§12.9); on
    success toast `Saved {name} to this device.` (`SKILL.md`, or the name it was
    kept under) and close; a throw toasts
    `Couldn’t make the file. Try again.` (error). The file is made on this
    device; nothing is sent.
- Once a Try again lands, focus goes to `Download SKILL.md`.

### 12.12 Delete account (Settings only; web D-32, 00 C-258)

`docs/design/account-deletion.md` is the spec, on the web and here: §3 the page,
its two switches and the confirmation, §4 the run, §13 every word, §14 what is
iOS's own. The files: `Tracker/Screens/Settings/DeleteAccountView.swift` and
`DeleteAccountViewModel.swift` (the page, pushed), `DeletingAccountView.swift`
(the whole window while it runs, `DeletingAccountView`, and once it is done,
`AccountDeletedView`: 11 §2.1's two phases), over TrackerKit's
`AccountDeletionModel` and `AccountDeletionRunner`. No artboard draws them: they
are made of the existing primitives. The page reads the host afresh for what it
counts, so it says so offline and offers nothing.

---

## 13. You (`screens/you/You.jsx`; D16)

### 13.1 Entry

The You tab root (`/profile`; your own `/profile/:handle` and
`/profile/:did` also land here). The tab carries the unread notifications
badge (file 11 §2.3).

### 13.2 Phone layout (D16), top to bottom

1. **The head** (padding: safe area + 12 top, 22 left, 16 right; a grid):
   a 60 pt `Avatar` (your custom avatar blob → your PDS's `getBlob` URL,
   else the Bluesky avatar, else initials); the name as the screen's `h1`
   (26/30 display 800, tight): `YouSettings.youName(profile, session)`:
   your app profile's display name, else Bluesky's, else `@handle` (then the
   handle line is left out), else `You`; beside it the badge you wear
   (`BadgeIcon(24)`, accessible `Wearing {On fire}`; on the web since
   2027-01-01 it ends the name's last line as text, held to the last word,
   so a name that fills its lines never leaves it a line of its own, web
   spec §10.49; the app's is a `FlowLayout` item after the name, which can
   still wrap alone under a long name: 00's I-144); under it `@{handle}`
   (secondary 500 `dim`, one line). `Edit` (secondary sm pill, accessible
   `Edit your profile`) on the right → Edit profile (§15). Under the
   avatar's row (after Edit in reading order, so focus follows the rows) a
   meta row: on a phone the supporter badge (`SupporterBadge`, `.sm`), so
   the name and handle stay a pair, then the counts (item 3). Supporter = the
   backend's status (`SupportModel.isSupporter`) or the public supporters
   view (`trackerapp_supporters`, a view of `did` and `status` since S0.7's
   `sql/027`; `SupporterCache.isSupporter(did)`), whichever knows first.
2. **The sync line** (the sync pill on its own line, nothing while synced).
3. **Followers and following** (`YouFollowsViewModel`, port of
   `useYouFollows`; the web shipped them, §19.1 item 10, spec §10.13): two
   count links in the meta row, D15's counts style with 44 pt targets,
   about 17 pt under the handle on a phone: `**{n}** followers` →
   `.profile(actor: your DID, tab: .followers)`, `**{n}** following` →
   `.following` (by DID: the lists open at once and offline, never a handle
   lookup that could call your own account missing; the handle when there
   is no DID). Each figure counts what its list shows, leaving out anyone
   in `BlockSet.both`, and words itself with `FriendsProfile.countWords`
   (no figure, `Followers` / `Following`, while unknown):
   - followers (AV): `loadFollowCounts(did, onError:)` and
     `loadFollowerDids(did, 200, onError:)` together, only while configured
     and online; a read that failed keeps nothing. The figure is `count −
     the blocked among the DIDs`, printed only once `AppViewTrust.live` or
     the figure is above 0 (a configured AppView answers 0 before the
     consumer runs); a count above 0 marks the AppView live. Dark, offline,
     failed or unproven: `Followers`.
   - following (OFF): your follow records minus `BlockSet.both`, printed
     once `ownRecordsState == .known` or above 0 (a failed or partial first
     load says no 0). Blocking someone drops your follow of them, but a
     follow of someone who blocked you stays in your repo, hence the
     exclusion.
4. **Progress** (18 pt below; 10 pt apart):
   - before the first load: the held shapes (`LoadingRegion` `Loading your
     level`: a level card shape and a badges row shape); when that load
     failed (`store.status == .error`): `LoadFailed` (§1.4) in their place,
     and once a Try again lands focus goes to the level card (its first
     control) that took the card's place;
   - `LevelCard` (`levelCardProps`), its note `YouSettings.streakNote
     (yourStreak)`: `{23} days checked in` / `{6} weeks checked in` (D16's
     "only you see this" is dropped: the records are public, D-10); the
     card is a link → `.achievements`;
   - the badges row: a card-variant `ListRow` (60 pt): leading the stack of
     up to three of the gallery's `wear` (the worn one first, `stackOrder`) or a
     locked `firstSteps`; title `{12} badges` / `1 badge` / `No badges yet`
     (16/700) → `.achievements`.
5. **Settings** (`Section` titled `Settings`, 20 pt below; its action `All
   settings` → `.settings`): `SettingsRows(layout: .list, supporterInHead:
   true, handleInHead: true)` (§11.2), then Sign out (§12.10, without
   `Signed in as`).

### 13.2a Your week (iOS only; 22 §11.3)

Under the badges row: `Your week`, last week's dates beside it, while last week
(Monday to Sunday) has anything in it, in A private space or not, since You is
yours alone. Where there is an on-device model, up to four sentences and a
question, each checked against the week's figures, closed by `Written by Apple
Intelligence on this iPhone.`; until then, and where there is none, a row each for the busiest
trackers, opening its page. It stands with the level card and badges: in the rail
on iPad, or under them where the rail doesn't fit.

### 13.3 iPad layout

The head across the top of the 1120 pt measure (name at 40–44 pt, Edit at
the right, the supporter badge beside the name); below it a row: Settings
in the main column (a surface panel) and the level card and badges row as
two cards in a 340 pt rail beside it. When the width can't hold both
(560 + gap + 340), the level card and badges sit **side by side above**
Settings (not wrapped under the long list): build with `ViewThatFits(in:
.horizontal)` choosing the `HStack` (settings, rail) or a `VStack` (an
`HStack` of the two cards, then settings); the reading order follows what
is shown (port of `useYouRail`).

### 13.4 Accessibility and idioms

- One `h1` (the name); the level card one element (its label plus the
  streak note); the badges row "12 badges, Achievements".
- The tab root hides the navigation bar; `.navigationTitle("You")` stays
  for the back buttons of pushed pages.
- Pull to refresh on You runs the store's `resync()` (file 02) and the
  support and level reads.

---

## 14. Invite friends and the referral question (`settings/Invites.jsx`, `ReferralSheet.jsx`, `useReferralStats`, `useReferralInvite`, `utils/referrals.js`)

### 14.1 Entry

`/settings/invites` (You tab), from the `Invite friends` row on You and
Settings. Native back names the screen underneath.

### 14.2 Layout (phone a sub-page titled `Invite friends`; iPad a 680 pt column, sections as surface panels)

1. **Your link** (`Section`): the line `It carries your handle, {@alex},
   so anyone who signs up through it can say you invited them.` (no handle:
   `It carries your account, so …`); actions: the primary sm `Share your
   link` (share glyph) → share sheet (url `payload.link` else `inviteLink`,
   title `Track with me`, text the payload message; copy fallback `Invite
   link`); a secondary sm `Post the invite on Bluesky` → the composer with
   `ShareText.referralInvitePayload(session:)` (kind `invite`, message `I’m
   tracking my habits and goals on Ethogram, an open app in the
   Atmosphere where your data stays yours.`, the invite link card `Join
   @{handle} on Ethogram` (no handle: `Join on Ethogram`) / `Track
   anything in your life, alone or with friends. Your records stay in your
   own account.`, the OG image; disabled without a session).
   The name is `AppInfo.name` and the card's first sentence
   `AppInfo.tagline` (the web's `APP_NAME` and `APP_TAGLINE`, which replaced
   `shareText.js`'s own `tracker` and its old tagline; verified with node).
2. **Joined through your link** (`Section`; model `ReferralStatsModel`,
   port of `useReferralStats`: `referralService.readReferralCount(did)` (AV;
   nil = failed, never 0), proof of a live AppView from a count above 0 or
   your own `loadLevel` row; `state` dark | unknown | live; `refresh()`;
   `settled`, a counter of the reads that came back, so a Count again can
   tell when its own has):
   - loading the first count (not dark, not a Count again): one line's
     shape (a 60%×14 skeleton; the common answer is a line), `Counting who
     joined through your link`;
   - failed (online, and not loading or a Count again is running): the line
     `Couldn’t count who joined just now.` as an error (the alert icon,
     ink) in a polite status that is there from the start, so it is
     announced, and announced again when a second count fails; then `Count
     again`;
   - a figure (`Referrals.countWords`): the figure (display) and the noun
     `person` / `people`, then `{300} XP toward your level so far.` (the
     reader's locale for figures: the web dropped its `en-GB`, §19.1 item
     14);
   - else the line: dark `Counting who joined comes online soon. Your link
     works now.`; offline `You’re offline. Counting who joined needs a
     connection.`; unknown `Nobody yet, as far as the app can tell. The
     count may still be coming online.` (with `Count again` when online);
     live `Nobody yet.`
   - `Count again` (secondary sm, busy `Counting`): one button in one place
     for the failed and the unknown states, so a failed count that comes
     back hedged keeps the same button and focus on it. Busy from the press
     until that read comes back (`settled` moves); meanwhile the section
     keeps saying what the last count did (never back to the loading
     shape, which would take the button and focus away). When the answer
     takes the button away with focus on nothing, focus goes to the reading
     (the figure, or the line said in its place).
3. **What it earns** (`Section`; `Referrals.invitesModel`): only rewards
   that exist (D-23 recommendation: no colour schemes, no supporter perks):
   - when the count is known and above 0 and a next step remains: a sunken
     card with `{2 more} for the {Evangelist} badge` (`One person for …`,
     `{n} people for …` at 0) and an ink `ProgressBar` (value the count, max
     the next step, accessible label those words, value `{c} of {n}`);
   - a list labelled `What invites earn`, one row (lg) per step: leading the
     step's `BadgeIcon` (locked until reached) or, for a rank alone, a
     trophy mark; title `1 person`, `3 people`, `10 people`, `25 people`;
     subtitle `Recruiter badge · Friend rank`, `Evangelist badge · Advocate
     rank`, `Ambassador badge and rank`, `Champion rank`; value `Reached`
     when reached; the highest reached `.isSelected` (current step);
   - the line `Each person who joins also earns you 100 XP toward your
     level.`
4. `PrivacyNote(.public)` `Who joined through your link is public: each yes
   is a record that names you.`

### 14.3 The referral question model (`ReferralInviteModel`, port of `useReferralInvite`)

For a pending invite (`store.pendingReferrer`, `{ did, ref }`, captured
from `?ref=` before sign-in by `ReferralService.captureRef` in
`onOpenURL`/universal links). The inviter's profile read once per DID
(`getProfiles`, not remembered when offline); `name`
(`FirstRunProfile.inviterName`: display name, else `@handle`, else the
`ref` as a handle, else nil), `handle` (when different from the name),
`canFollow` (a name, and you don't already follow or block them),
`follow` (the box), `yes()`, `no()`, `answer`, `words`, `error`, `busy`.
The answer is remembered for the session by DID (first run's steps can
unmount and come back).

- `yes()`: `acceptReferral()` (OFF; writes the public referral record once,
  refuses yourself); not saved and not settled → no answer: `error` =
  `Couldn’t save that. Try again.` (offline: `Couldn’t save that while
  you’re offline. Try again once you’re back online.`); saved and the box
  ticked → `followUser(did)`. Words (`Referrals.answerWords`): yes → `Thanks.
  {Mira} gets the credit.` (no name: `Thanks. They get the credit.`), with
  `, and you’re following them` when a follow was written, and offline `…
  It saves when you’re back online.`; already answered → `That invite was
  already answered.`; your own link → `That link is your own, so there’s
  nothing to answer.`
- `no()`: `declineReferral()` (writes nothing, forgets the code); words
  `No problem. Nothing was saved.`

### 14.4 The referral sheet (the `You were invited · {name}` row)

The sheet keeps the referrer it opened with while it closes. Title
`Referrals.inviteQuestion(name)`: `Did {Mira Okafor} invite you?` (else `Did
someone invite you?`); description the `@handle` (else the credit line).
Body: `Say yes and they get the credit for bringing you here.` (when the
handle took the description), the `Also follow them` checkbox (when
`canFollow`), `PrivacyNote(.public)` `Saying yes writes a public record that
names who invited you.`, and the error line (announced). Foot `No thanks` /
`Yes, they did` (busy `Saving`). An answer closes the sheet, toasts its
words (info, 4 s) and, since the row is gone, moves focus to the `Invite
friends` row. A yes that couldn't be saved keeps the sheet open with the
reason.

`ReferralPromptCard` (first run's card, same model): heading the question,
the handle, then until answered the credit line, the box, `Yes, they did`
(secondary sm, described by the step's privacy sentence) and `No thanks`
(text sm); once answered only the words (announced).

---

## 15. Edit profile (`you/EditProfile.jsx`, `useProfileDraft`)

### 15.1 Entry and presentation

`/profile/edit` (You tab), from You's `Edit`. **iOS idiom**: present as a
`.sheet` with `.large` detent over You (a deep link opens You then the
sheet), with its own `NavigationStack`: title `Edit profile`, toolbar
`Cancel` (leading) and `Save` (trailing, bold, disabled until dirty or
while a picture is picked offline). `.interactiveDismissDisabled(dirty)`
and, when the user tries to dismiss while dirty, the unsaved-changes sheet
(§15.4): this replaces the web's route blocker and `beforeunload`. On iPad
a form sheet (≈680 pt wide). The toolbar is the web's foot (`Cancel` and
`Save` in a `<ScrollFoot>`, #176): the navigation bar's edge is the
system's scroll edge effect (10 §6.5), and nothing is drawn at the sheet's
foot.

### 15.2 The form (top to bottom, parts 24 apart)

1. **Picture** (a group labelled `Picture`): a 76 pt `Avatar` preview (the
   picked image; after `Remove picture` your Bluesky picture, else initials
   of the name being typed); `Choose a picture` / `Choose another picture`
   (secondary sm, disabled offline) → `PhotosPicker(matching: .images)`
   (only images; the web's `That file isn’t a picture. Choose a JPEG, PNG or
   similar.` toast can't happen with PhotosPicker); the second button
   (secondary sm too):
   picked and nothing saved → `Remove picture` (drops the pick, focus back
   to Choose); a saved picture → `Remove picture` (marks it for removal);
   marked → `Keep the picture` (undoes). While a removal waits: `Your
   Bluesky picture shows instead.` (when there is one).
2. **Banner** (`Banner`): a 3:1 preview (max height 160, radius) showing
   the picked or saved banner, else `No banner`; `Choose a banner` /
   `Choose another banner`; `Remove banner` / `Keep the banner` with the
   same rules (no fallback line).
3. Offline: `You’re offline. A picture needs a connection to save. The rest
   saves now and syncs later.` (first run's line, less `You’re offline.`).
4. `Field` `Name` (max 64, `DISPLAY_NAME_MAX`: the lexicon's
   `maxGraphemes: 64` / `maxLength: 640`; the web's `<input maxLength>`
   actually counts UTF-16 units, so it is stricter for emoji. iOS counts them
   too (64, and 256 for About you): 64 family emoji are 1,600 bytes, over the
   lexicon's `maxLength`; `.textContentType(.name)`;
   placeholder your Bluesky name, else `@handle`; hint `Leave it empty to
   use your Bluesky name.` when you have one, else `Leave it empty to show
   your handle.`).
5. `TextArea` `About you`, note `optional`, 4 lines, max 256 (`BIO_MAX`;
   lexicon `maxGraphemes: 256` / `maxLength: 2560`) with a count; hint
   `Leave it empty to use what your Bluesky profile says.` when the session
   carries a Bluesky bio (`session.description`).
6. `Import from Bluesky` (secondary sm, busy `Importing`, disabled offline
   or busy) with `Copies your Bluesky name, picture, banner and words about
   you here. You can still change them after.`: only when a Bluesky profile
   record exists and you have no app profile yet (`getBskyProfileRecord()`
   probed once the store is ready). A probe that failed is not "none": in
   its place, while online, `Your Bluesky profile didn’t load.` with `Try
   again`, and the connection coming back asks again by itself.
7. `PrivacyNote(.public)` `Your profile is public, like a Bluesky profile.`
8. Phone foot (when not using the sheet's toolbar): `Cancel` / `Save`
   (busy `Saving`), with `Saving a new picture needs a connection.` above
   it (announced) while a picture is picked offline. With the sheet's
   toolbar, show that line at the top of the form instead. Such a foot is
   a `.scrollFoot` (10 §6.5; #176's `<ScrollFoot>`): on a phone
   `Palette.page` with the hairline, the form fading into it while it
   runs on under it; on iPad `Palette.surface`, the sheet's own fill. With
   the sheet's toolbar the system's edge effect does that work and nothing
   is drawn.

Field vocabulary: Edit profile now uses first run's words (`Picture`,
`Choose a picture`, `Banner`, `Choose a banner`, `About you`; spec §6
"Edit profile"), which closes open question 6 (00 I-35). A field that
keyboard focus lands on is shown whole above the foot (the web's
`useRevealField`, WCAG 2.4.11); in a native `Form`/`ScrollView` with the
toolbar save, focus scrolling already keeps the focused field clear, so it
has no port beyond not pinning a foot over the form.

### 15.3 Model (`ProfileDraftModel`, port of `useProfileDraft`)

- Name and bio start from the record (else the Bluesky name; the bio from
  the record only); a field not yet typed in follows the record when it
  lands later.
- Avatar and banner drafts: a picked image (`Data` + a preview `UIImage`),
  `remove`, or unchanged.
- `save()`: uploads picked images first (`Images.uploadBlobImage`, NET:
  downscale to ≤ 2048 px JPEG ≤ 1 MB, the BFF `/oauth/upload-blob`), then
  `saveProfile(fields)` (OFF) with only what changed: `null` for a cleared
  name, bio or image (the app then falls back to Bluesky's), the new words
  otherwise; an untouched name is left out. "Changed" compares the typed
  text with the saved text untrimmed, then the saved value is trimmed.
  `dirty` = name or bio differs from saved, or an image draft is not
  unchanged. Success toast `Profile saved` (success, 2 s) and close; a
  failed upload or a throwing write toasts its message or `Couldn’t save
  your profile. Try again.` (error) and keeps the form (an upload refused
  with the session's code while the session stands has no message: 00 C-77);
  a write the store
  refuses (`ok: false`, the profile not loaded yet) keeps the form with no
  toast here (`saveProfile` says why itself).
- `bluesky`: none, found or failed. `canImport` is found, `isBlueskyUnread`
  failed, and `lookForBluesky()` asks again (00 §3.7: the read throws).
- `importFromBluesky()`: `importBskyProfile()` (NET read, OFF write;
  re-references the blob CIDs); `Imported your Bluesky profile` (success);
  none → `No Bluesky profile to import` (info), except when the store
  refused the write (`refused`), which has toasted already; a throw →
  `Couldn’t import. Try again.` (error).

### 15.4 Unsaved changes

Title `Save your profile?`; message `Your changes aren’t saved yet.` (with a
picture picked offline: `Your changes aren’t saved yet, and a new picture
needs a connection to save.`); buttons `Discard` (closes without saving) /
`Save` (busy `Saving`, disabled when blocked offline); close named `Keep
editing`.

---

## 16. Private spaces (`settings/Spaces.jsx`, `useSpaceSettings`, `utils/spacesView.js`)

### 16.1 Entry

`/settings/spaces` (You tab), from the `Private spaces` row (Settings
always; You only where spaces work), New group's `See why`.

### 16.2 Model (`SpaceSettingsModel`, port of `useSpaceSettings`)

`gate = SpacesView.spaceGate(spaceStore.gateInput, online:)`; `personal` (`{ uri,
exists, trackers (yours in it, by name), forms, words }`: since `ddecb23`
`forms = SpacesView.formsWithPrivateColumns(trackers, spaceOf:)` (06), the
trackers outside the space whose private columns it keeps (D-26) or whose
workout routes it keeps (a workout with routes A private space, D-28),
archived ones too, by name, each `{ uri, name (else Untitled), columns
(labels, else keys), routes: Bool, subtitle, tracker }`; and `words =
SpacesView.personalWords(exists:, count:, columns: Σ columns, routes:
forms with routes)`, so the head never reads empty while the space keeps
a column or a route); `groups` (the group rows, §6.2,
yours first, and no Atmosphere Group's); `recheck()` (`refreshSpaces(force: true)`, NET) which sets
`said` = `SpacesView.recheckWords(before, after, online:, answered:)`;
`makePersonal()` (`ensurePersonalSpace()`, NET; `spaceStore` toasts its own
failure `Couldn’t create your private space.`).

### 16.3 Layout (sub-page titled `Private spaces`; iPad 680 pt column, sections as panels)

An always-mounted hidden status that announces `said.text` (the page may
swap between Off and Ready under it).

- **Checking**: `LoadingRegion` `Checking whether private spaces work on
  this account` (two skeleton rows).
- **Off** (`EmptyState`, lock icon): title and words from the gate:
  - `backend`: `Not switched on for this app yet` / `This app’s server
    hasn’t turned private spaces on, so everything you track stays on the
    public network for now. Once it does, sign out and back in to use
    them.` No `Check again` (only a new sign-in can change it).
  - `pds`: `Your account’s server doesn’t offer them yet` / `A private space
    is kept by the server that hosts your account, and most don’t offer one
    yet. Everything still works on the public network, and this turns on by
    itself once yours does.` with `Check again`.
  - no answer: `Couldn’t check just now` / online `The check didn’t get an
    answer. Check again in a moment.` (+ ` If it keeps happening, sign out
    and back in.` when refused) / offline `You’re offline. Checking needs a
    connection.`, with `Check again`.
  - `Check again` (secondary sm, busy `Checking`, disabled offline; offline
    line `You’re offline. Checking needs a connection.` unless the words
    above already say it), then the shown result (not when quiet): `Checked.
    Nothing has changed.`, `Couldn’t check just now. Try again in a
    moment.`, `Still no answer. Try again in a moment.`; quiet results
    (`Checked. Private spaces work here now.`, `Checked. {new title}.`) are
    announced only. Off offers no space, so no privacy sentence.
- **Ready**, sections:
  1. **Just you** (meta `SpacesView.personalWords`: `Not made yet`,
     `Nothing in it yet`, `1 tracker`, `{n} trackers`; since `ddecb23` also
     counting columns and routes, `1 column`, `2 trackers and 3 columns`,
     `Routes of 1 workout`, `1 tracker, 1 column and routes of 1 workout`,
     §20.2): not made → `It’s made
     the first time you keep a tracker in it, or now.` and `Make it now`
     (secondary sm, busy `Making it`, disabled offline; offline `You’re
     offline. Making it needs a connection.`); made with no trackers in it → `New
     tracker` (secondary sm, plus) → the New tracker cover with the personal
     space chosen (`?in=personal`); with trackers → a list labelled
     `Trackers only you can open`, the first 5: title the name (else
     `Untitled`), subtitle `Archived` when archived, leading the tracker's
     `RowIcon` and glyph, → the tracker; more → a row `{n} more` / `In
     Trackers` → Trackers. Then, once made and with any (since `ddecb23`),
     **the forms whose private parts it keeps** (`FormColumns`, after the
     `New tracker` button or after the trackers list): a list labelled
     `Columns and routes only you can open` when any form keeps routes
     there, else `Columns only you can open`; the first 5 forms: title the
     name, subtitle `subtitle` (`Heart rate`, `Heart rate and Power`,
     `Routes`, `Heart rate and routes`, `Heart rate, Calories, 2 more and
     routes`; 06's `formsWithPrivateColumns` over 04's `JSFormat.namesWords`, §20.2), leading the
     tracker's `RowIcon` and glyph (20 pt), → the tracker's page; more → a
     row `{n} more` / `In Trackers` → Trackers. Nothing when there are none.
  2. **Groups** (meta `{n} group(s)`): a list labelled `Your groups`: title
     the name (else `A private group`), subtitle `groupRowWords`: `Yours ·
     {3} members`, `You’re a member · {3} members`, `Yours`, `You’re a
     member`; leading a neutral lock `RowIcon`; → `.group(uri:)`. None: `No
     groups yet.` Then `New group` (secondary sm, plus) → New group cover.
  3. **On this account**: `Private spaces work here. {SPACE_COPY.beta}`
     (`Spaces are new across the Atmosphere and may still change.`) and
     `Check again` with its result line.
  4. `PrivacyNote(.space(notEncrypted:))` `Only a space’s members can ask for
     what’s in it.` followed by `SPACE_COPY.notEncrypted` verbatim, the one
     constant (D-8, decided 2026-10-20; 00 I-1): `A space limits who can ask
     for the data. It isn’t encrypted: the server that hosts your account,
     and any app you sign in to, can still read it.`

---

## 17. Blocked accounts (`settings/Blocked.jsx`)

### 17.1 Entry

`/settings/blocked` (You tab), from the `Blocked accounts` row.

### 17.2 Layout (sub-page titled `Blocked accounts`; iPad 680 pt column, the list in a panel)

An empty list is `No one is blocked` only once the store's lists are the
whole of them (`ownRecordsState == .known`):

- None and `.failed` or `.offline` (a first load that failed or came back
  partial, nothing on this device): `EmptyState` (alert icon, announced,
  re-announced on a second failure) `Your blocks didn’t load`, online
  `Check the connection and try again.` with a secondary `Try again` (busy
  `Loading`; the screen's `LoadRetry`, §1.4's `LoadFailed` mechanics: the
  app's toast stands aside while it shows, and when a Try again lands focus
  goes to the title), offline `They load when you’re back online.` and no
  button.
- None and `.wait` (a painted snapshot's load on its way): `LoadingRegion`
  `Loading your blocks`, one skeleton row in the list's panel.
- None: `EmptyState` (block icon) `No one is blocked` / `Block someone from
  their profile. Neither of you then sees the other’s activity, likes or
  replies here.`
- A hidden `h2` `One blocked account` / `{n} blocked accounts`, then a list
  labelled by it; each row: title `YouSettings.blockedAccountWords(did,
  profile).name` (display name, else `@handle`, else the short DID
  `did:plc:preview7…ed7two`), subtitle `@handle` when named, leading a 40 pt
  avatar (initials from the DID's own part when nameless), the row opens
  their profile; trailing `Unblock` (secondary sm, accessible `Unblock
  {who}`). Native: also a trailing swipe action `Unblock`.
- `Unblock` → `unblockUser(did)` (OFF; failure toast `Couldn’t unblock. Try
  again.`), toast `Unblocked {who}.` (6 s) with `Undo` → `blockUser(did)`
  (failure `Couldn’t block again. Try from their profile.`). Focus: after an
  unblock, to the next row's Unblock (else the last, else the title); after
  Undo, to the restored row's Unblock.
- `PrivacyNote(.public)` `Blocks are public records, as on Bluesky: anyone
  can see who you blocked.`

---

## 18. Native additions in this slice (proposals; coordinate with the App Intents, Foundation Models and HealthKit spec files)

| Addition | What it does | Where it hooks in |
|---|---|---|
| `ChallengeEntity: AppEntity` (+ `ChallengeQuery`) | Your challenges (made or joined) by name for Shortcuts and Siri; id = the challenge URI; display `{name}` with `ruleLine` as the subtitle | `ChallengeListModel` items (store + `ChallengeReads` cache) |
| `ChallengeStandingIntent` ("What’s my rank in {challenge}?") | Answers from `ChallengeBoardModel` without opening the app: on a board `“{3rd} of {6} in {Autumn kilometres}. {47.6 km}, {4.4 km to 2nd}.”`; without one your own reading `“{47.6} of {100 km} in {name}.”`; upcoming `“{name} starts {Sunday 1 November}.”`; ranks never names. A snippet view draws the `Standings` compact rows | `Groups.standingFor`, `gapWords`, `ruleSentence` (TrackerKit) |
| `OpenChallengeIntent`, `OpenFriendsIntent`, `OpenNotificationsIntent` (`openAppWhenRun`) | Deep links into the router (`openChallenge`, the Friends tab, `.notifications`); the notifications one also speaks `“You have {2} new notifications.”` / `“Nothing new.”` (from `NotificationStore`) | `AppRouter` movers |
| `ShareInviteLinkIntent` | Returns your invite URL (`inviteLink(session)`) as a `URL` result, usable in Shortcuts | `ShareActions` |
| `AppShortcutsProvider` phrases | "What’s my rank in \(.applicationName)", "Show my \(.applicationName) friends", "Open \(.applicationName) notifications" (the app's name, D-14) | |
| Widget "Challenge standing" (small, medium; lock screen rectangular) | The challenge ending soonest that you're in: name, `3rd of 6`, your figure, the gap line; tap opens it. The app writes a snapshot to the App Group after each board read; timeline refresh at most hourly | `ChallengeBoardModel` snapshot writer |
| App icon badge | `UNUserNotificationCenter.setBadgeCount(unread)` when notification permission was granted (for reminders); cleared by `markAllRead()` | `NotificationStore` |
| `BGAppRefreshTask` | Refresh notifications (and the widget's board) in the background so the badge is current | `NotificationStore.refresh()` |
| `ShareLink` / activity sheet | Invite links, profile links (§1.4) | `ShareActions` |
| `.contextMenu` on cards, tiles and rows | The More menu's items on long press | `FriendCardView`, `PublicTilesGrid`, member rows |
| Swipe actions | `Unblock` on Blocked accounts, `Remove` on a group's members (owner), `Follow`/`Unfollow` on people lists | §5.8, §6.6, §17 |
| `.refreshable` | Friends, profile, notifications, leaderboard, You | per screen |
| Haptics (`.sensoryFeedback`) | like and follow (light impact, §5.4), join (success), copy link (success), block (warning) | gated by `preferences.haptics` (`setHaptics`) |
| Foundation Models (on-device) | `Suggest` names in Start something together (§8.8), and optionally a group name in New group; only when `SystemLanguageModel.default.availability == .available`; always a suggestion the user taps, never auto-filled | open question 7 |
| HealthKit | File 20 keeps Health-derived values on the device by default and makes publishing them an explicit per-tracker consent; a challenge's board needs published entries, so "the challenge join flow asks at join time". The join sheet adds that ask for a compatible tracker linked to Apple Health but not published (§7.9). Otherwise a Health-filled tracker qualifies by `compatibleTrackers` like any other | `JoinChallengeSheet`, file 20 |

With several accounts on the device (P9.1), each addition acts as the
account you're in and only it (21 §3.5, C-222): the badge is that
account's `unreadCount` (an account change recomputes it, §1.3), and the
challenge widget, the entities and the intents follow 21's snapshot and
never resolve another account's ids.

---

## 19. Known issues to fix in the port, and open questions

### 19.1 Known issues (from the retired `docs/design/p618-findings.md`, verified against the code, plus what this mapping found)

The web fixed most of these in P6.18 (#158, 2026-10-20). An item marked
**Fixed on the web** now describes the web's behaviour, which the port
follows (each section says how); it is kept so references by number still
resolve. Where the web shipped words for 13's proposed copy (00 I-34), the
shipped words are in the section and the difference is said here.

1. **Fixed on the web.** The challenge page trusted an empty AppView
   answer. Now the "nobody has logged" note needs `AppViewTrust.live &&
   board.answered && board.measure`, and the owner's edit's `others` needs
   `AppViewTrust.live && people.answered` (§7.6, §7.11).
2. **Fixed on the web.** Deleting your own photo entry from a feed card
   asks first, with file 12's `DeletePhotosSheet` (§2.6).
3. **Fixed on the web.** Someone who blocked you gets `This profile isn’t
   available`, nothing of theirs is read until the block read answers, and
   a failed block read fails closed (§5.2, §5.3, §5.8; the activity page
   too, §2.8). Shipped message `You and this account can’t see each other’s
   trackers, check-ins or replies here.` (13's proposal said `check-ins,
   likes or replies`; the activity page keeps that wording for a check-in).
4. **Fixed on the web.** "Invite to a challenge" seeds the invitees
   (`seedInvitees`, §8.1), and the More label names every action (`More for
   {person}: report, block, invite to a challenge or open on Bluesky`,
   §5.3; 13 proposed `More: report, block, invite or open {person} on
   Bluesky`).
5. **Fixed on the web.** The leaderboard says a failed read (`Couldn’t load
   the leaderboard` / `The social feed didn’t answer just now. Your own
   level is below.`; 13 proposed `The server didn’t answer. Try again in a
   moment.`), and an older page that failed keeps Show older and says
   `Couldn’t load older check-ins.` above it, the button reading `Try
   again` (13 proposed `Couldn’t load older check-ins. Try again` inline)
   (§2.5, §5.5, §9).
6. **Fixed on the web.** Group cards link to the group (§2.4).
7. **Fixed on the web.** Share buttons offline: New challenge's done step
   keeps the primary in reach with the line `Sharing to Bluesky needs a
   connection.` above it (a press does nothing); the invite sheet's primary
   toasts `Sharing to Bluesky needs a connection.` (or `Adding people needs
   a connection.` for a group) (§7.10, §8.6).
8. **Fixed on the web.** "Also delete my copy" says when the copy counts for
   another challenge: the checkbox keeps its label and gains the
   description `It also counts for {name}.` / `It also counts for another
   challenge.` / `It also counts for {n} other challenges.` (13 proposed
   the clause inside the label, `Also delete my copy ({12 entries}). It
   also counts for {100 km in November}.`); the delete is still offered
   (§7.8).
9. **Back labels under You**: solved by the native stack (the web now uses
   `useYouBack` on Notifications too).
10. **Fixed on the web.** Your own followers and following on You (§13.2
    item 3).
11. **Fixed on the web.** No `Signed in as` on You (§12.10).
12. **Fixed on the web.** Achievements' XP note gives the reason by
    direction (`xpDifferenceWords`, the proposal's words), and wearing a
    badge has its privacy sentence: shipped `The badge you wear is public.
    It shows beside your name wherever your level does.` (13 proposed `The
    badge you wear shows beside your name wherever your level does, like
    your profile.`), placed before the choice (§10.3).
13. **Fixed on the web.** "Use it for all" toasts one sentence per mode
    (`engagementAppliedWords`; the shipped words end in `now.`, §12.4).
14. **Fixed on the web.** Invites formats with the reader's locale (§14.2).
15. **Fixed on the web.** Field vocabulary: Edit profile uses first run's
    words (§15.2; open question 6 closed).
16. **Fixed on the web.** Agent access is in Settings (§12.11).
17. **Fixed (D-8).** `SPACE_COPY.notEncrypted` is the decided sentence (§16.3).
18. **Fixed on the web.** The profile's Badges tab reads `badgeLook` and draws
    `BadgeIcon` (`youSettings.js#wornBadge`), as You and Achievements do
    (§10.4).
19. **Fixed on the web.** A public board's (and the people count's) failed
    read retries on reconnecting and has a Try again (§7.3).
20. **Fixed on the web.** Profile AppView reads tell an error from empty
    (`failed`, `StateEmpty`'s failed state, §5.2, §5.5).
21. **Open.** `whenWords` and `clockFor` hard-code 24-hour English (`20:12`,
    `Sat`, `12 Oct`): see open question 4.
22. **Fixed in both** (26 December 2026). Friends' strip counted a challenge's
    days by the instants it stores and Groups by the reader's days, so on its
    last afternoon one said `Ended` and the other `Ends today`. Both are
    `Groups.phaseOf` and `Groups.whenWords` now, and Home's card with them.
23. **Fixed on the web** (26 December 2026). `Add it to the your check-in` for
    a check-in with no name: it says `Add it to a check-in`, as here.
24. **Fixed on the web.** The owner's edit words the unknown-joiners end date
    `It can only move later until who has joined can be read.`
    (`EditLock.laterUnknown`, the web's `LOCK.laterUnknown`, exactly the proposal) (§7.11).
25. **Open, harmless.** The rail's challenge row never shows a streak's
    compact words (`GroupsStrip.jsx` reads `fig.compact`, which `useFigure`
    never sets): port the visible behaviour (`rest`).
26. **Fixed on the web.** The group page's add toast names the person who
    went in (`spacesView.js#addedWords`).
27. **Gone on the web (2026-12-31).** Discover's line for a workout with a
    count goal read `A workout · 3 entries a week` (`friendsProfile.js`'
    goal phrase counted a dataset's rows as entries), while the same
    workout's profile tile reads `3 runs` and its challenge `Reach 12
    runs` (node, scratch `v4.mjs`). A Discover tile now says only `A
    workout` (§2.10), in both apps, so there is no line to differ.
28. **Fixed on the web.** A Books or Films tracker (P10, D-31) can count a
    public number challenge whose template is an amount in `books` (or
    `films`) at scale 0. Its page's foot reads `Add a book` (or `Log a
    film`; `mainAction`'s `library` kind through `actionWords`), and a
    press opens 14's library sheet, as `TrackerFoot` does (§7.7).

### 19.2 Open questions for the owner

1. **Supporting on iOS**: decided (00 I-6, 24): StoreKit; 24 §8 owns the
   row and the sheet.
2. **D-8**: decided (00 I-1, §16.3).
3. **D-22**: decided for the web (read-only public pages); the port follows
   (00 I-3, §1.5), built after the signed-in screens (README A5.16).
4. **Times and dates on cards and notifications**: the artboards draw
   24-hour en-GB (`20:12`, `Sat 20:12`, `12 Oct`), the web hard-codes it,
   and spec §7 says times and dates follow the user's locale. Proposal:
   format with the locale (`Date.FormatStyle`: `.hour().minute()`,
   `.weekday(.abbreviated)`), so a US device reads `8:12 PM`.
5. **D-23**: decided (00 I-4): only badges, ranks and XP.
6. **One vocabulary for profile fields**: closed by the web (Edit profile
   took first run's words, §15.2; 00 I-35).
7. **On-device model suggestions** (challenge and group names): welcome, or
   out of keeping with "copy earns its place"?
8. **Keyboard shortcuts row on iPhone**: hide it unless a hardware keyboard
   is attached (this spec), or always show it?
9. **About**: drop `Check for a new version` (the App Store updates the app)
   and keep only the version line?
10. **Pull to refresh on You and Achievements**: worth adding (they mostly
    read the store), or only on Friends, profiles, notifications and the
    leaderboard?
11. **Agent access in iOS v1** (00 I-39). Its default ("not in v1, no web
    screen uses it") no longer holds: the web's Settings has it (§12.11).
    Options: build it in v1, Settings only, as the web; leave it for later.
    **This spec's default: build it in v1** (one sheet over 05's tested
    `AgentInstructions`, the pasteboard and a file export; nothing is sent,
    so no new privacy surface).
12. **I-80: a workout's count goal in Discover** (§19.1 item 27).
    **Closed on 2026-12-31**: the owner took the goal off Discover's tiles,
    so neither wording is printed. It asked whether to keep the web's `A
    workout · 3 entries a week` or say the sport's nouns, `A workout · 3
    runs a week`.

---

## 20. Logic that belongs in TrackerKit (pure or cache, unit-testable)

Each takes `now`, locale and the store's slices as arguments; no UI. Mirror
the web's check scripts as Swift Testing suites (`check-social-models`,
`check-moderation`, `check-referrals`, `check-spaces`, `check-you`, plus the
groups and friends checks in `check-tracker-models`).

| TrackerKit type | Ports | Used by |
|---|---|---|
| `FriendsFeed` (`itemTime`, `whenWords`, `checkinWords`, `amountText`, `itemReading`, `itemNote`, `rowWords`, `occurrenceIndex`, `clusterItems` (with `leads`), `cardLikes` (`known`, `unliked`), `answerableItem`, `hasCounts`, `withCounts`, `cardFigures` (`likesKnown`, `unliked`; a landed thread's own like of the lead), `listWords`, `entryNames`, `offProfileWords`, `cardWords`, `cardGate` (`own`; no viewer allows nothing), `mergeOwnItems`, `dailyTarget`, `decorateOwnItem`, `decorateAppItem`, `SESSION_GAP_MIN`; since `ddecb23` `rowWords(schema, fields, holder)` (a measured column in the reader's units, the holder's pin only for its owner), `cardRoute`; the web also re-exports `dates.js#routeDayWords` here, which Swift reads from 04's `Dates`) | `utils/friendsFeed.js` | Friends, activity, profile check-ins, Home friends |
| `FriendsOccurrences` (`localDay`, `dayAfter`, `occurrenceCursor`, `isOccurrenceOf`, `checkinIds`, `authorsToRead`, `pageFor`) + `AuthorOccurrences` cache | `utils/friendsOccurrences.js`, `hooks/useFriendsOccurrences.js` | feed, profile |
| `FriendsGroups` (`ordinal`, `challengeEntries`, `ENDED_KEEP_DAYS`, `featuredChallenge`, `featuredFromDiscovery`, `featuredLine`, `firstName`, `featuredKicker`, `challengeFigure`, `figureText`, `membersText`, `rankOf`) | `utils/friendsGroups.js` | Friends strip, rail |
| `FriendsBluesky` (`midSentence`, `tracksLine`, `blueskySuggestions`, `SUGGEST_MAX`) | `utils/friendsBluesky.js` | Bluesky card |
| `FriendsProfile` (`PROFILE_TABS`, `PEOPLE_TABS`, `profileTab`, `isPeopleTab`, `countWords`, `levelChip`, `streakWords`, `bestStreak`, `latestEntry`, `trackerTile`, `kindWords`, `discoverTile`, `DISCOVER_KINDS`, `matchesKind`, `tileLabel`, `tileNames`; since `ddecb23` the workout kind (`A workout`, `mode: workout`), the workout tile and measured amounts in the reader's units) | `utils/friendsProfile.js` | profile, Discover |
| `FeedItem` (`myFeedItems`, `feedItemFromRecords`, `entriesFromItems`, `runningItem`, `trackerFromRow`) | `utils/feedItem.js` | feed, activity, profile week |
| `Engagement` (`ENGAGEMENT_MODES`, `ENGAGEMENT_OPTIONS`, `engagementLabel`, `effectiveEngagement`, `engagementToSave`, `engagementOptions`, `canEngage` (no viewer: false), `needsOwnerEdge`, `needsViewerEdge`, `followsUnknown` (web `FOLLOWS_UNKNOWN`), `followWaits` (web `FOLLOW_WAITS`), `engagementBlockedReason`, `likeCountWithLocal` (`known`, `unliked`)) | `utils/engagement.js` | cards, thread, Follow, settings |
| `ThreadGate` (the reason rules and constants of `useThread`: no viewer, running, in a space, blocked, follows unknown, limited) | `hooks/useThread.js` | `ThreadModel` |
| `Groups` (`ordinal`, `peopleWords`, `memberWords`, `joinedCount`, `dayOf`, `dayIso`, `phaseOf`, `windowDays`, `whenWords`, `longDay`, `dayMonth`, `monthOf`, `wholeMonth`, `fmtFor`, `hasTarget`, `whatWords`, `ruleLine`, `ruleSentence`, `rowLine` (replaces `rowSubtitle`), `challengeColor`, `colorTrackerFor`, `challengeEmoji` (`challengeGlyph` until D-37), `rankOrder`, `rankRows`, `gapWords` (`Level with 1st`), `daysLogged`, `standingFor`, `boardMeasure`, `boardSelfValue`, `boardValue`, `eyebrowFor`, `boardNote`, `togetherWords`, `tidTime`, `groupChoices`, `groupLine`, `joinable`, `notInvited`, `actionWords`, `qualifyWords`, `copyWords`, `joinSentence`, `joinModel`, `checkinWords`, `SCRATCH_KINDS`, `sourceTrackers`, `metricOf`, `winOptions`, `targetKind`, `goalForWin`, `scratchTemplate`, `defaultDates`, `emptyDraft`, `draftProblem`, `bindsAsIs`, `takePartWords`, `setupLeaves`, `challengeFields`, `draftRule`, `NAME_MAX`; since `ddecb23` `challengeUnit`, `challengeMeasured`, `metricTarget`, and the measured, workout and moving-time readings of `fmtFor`, `whatWords`, `standingFor` (nil when stopped), `gapWords`, `togetherWords`, `boardNote`, `qualifyWords`, `joinSentence`, `winOptions`, `goalForWin`, `metricOf`, `scratchTemplate`, `emptyDraft` (`dimension`); since `7ad3c23` `challengeFigure` (the pace's figure formatter, 06; not `FriendsGroups.challengeFigure`)) | `utils/groups.js` | Groups, challenge, join, New challenge, Home rail, intents, widget |
| `Challenge` (`rankDescriptor`, `challengeProgressFor`, `rankParticipants`, `TEMPLATE_KEYS`, `CHALLENGE_SUBSTRATES`, `templateFromTracker`, `templateFromDraft`, `buildTemplate`, `metricFor`, `goalAggregation`, `compatibleTrackers`; since `ddecb23` `challengeStoppedWords`, the `stopped` status, `TEMPLATE_KEYS` with `dimension`, and `compatibleTrackers`' dimension, workout and private-column rules; since `7ad3c23` `challengeProgressFor` counts a tracker's own goal over the challenge's days, its `countFrom` and `startDate` dropped, 06) | `utils/challenge.js` | store, boards, join |
| `ChallengeEdit` (`EditLock` (web `LOCK`) with `laterUnknown`, `othersJoined`, `targetField`, `targetToStored` (measured, moving time and workout counts since `ddecb23`), `editModel`, `editFields` (an untouched measured target writes nothing), `leaveModel` (`participations`, `nameOf` → `LeaveModel.also`, `.note`)) | `utils/challengeEdit.js` | edit and leave sheets |
| `ChallengeReadings` (06; `heroReading`, `readingText`, `paceLine`, `valueFormatter`, `challengeCount`; `readingFormat` since `ddecb23`; since `7ad3c23` `paceLine`'s `withTarget`, the page's pace in §7.4 taking none) | `utils/challengeView.js` | entries, Home, the challenge page's pace |
| `GroupsNotes` (`NOTE_MAX`, `mergeNotes`, `noteAuthor`, `notesPrivacy`) | `utils/groupsNotes.js` | notes |
| `SpacesView` (`spaceGate`, `recheckWords`, `spacesRowValue`, `trackersInSpace`, `personalWords` (`columns:`, `routes:` since `ddecb23`), `formsWithPrivateColumns` (its subtitles over 04's `JSFormat.namesWords`, which the web re-exports here), `groupRowWords`, `GROUP_NAME_MAX`, `GROUP_ABOUT_MAX`, `groupDraftHasContent`, `newGroupProblem`, `cleanGroupDraft`, `newGroupWhy`, `afterFailedCreate`, `halfMadeGroup`, `halfMadeWords`, `deleteGroupWords`, `groupBoardRows`, `groupPlace`, `boardLine`, `remoteSpaceWhy`, `spaceReadReason`) | `utils/spacesView.js` | spaces, groups, New group |
| `SpacesCreate` (`groupMembersToAdd`, `runGroupSteps`) | `utils/spacesCreate.js` | `spaceStore.createGroupSteps` |
| `Notifications` (`TYPE_WORD`, `notificationTime`, `textFor`, `targetFor`, `clockFor`, `groupByDay`) and `YouNotifications` (`notificationTitle`, `notificationQuote`, `notificationMeta`, `actorInitials`) | `utils/notifications.js`, `utils/youNotifications.js` | notifications, intents |
| `NotificationStore` (items, `lastSeen` per device, `refresh`, `markAllRead`, `unreadCount`; an account change reads `lastSeen` for the new DID and drops `items`, §1.3) | `state/notificationStore.js` | You badge, settings row, notifications |
| `Moderation` (`REPORT_TYPES`, `whoWords`, `personWords`, `blockWords`, `ownerWords`, `snippet`, `canReportTarget`, `reportSubject`, `reportTitle`, `reportDetail`, `reportFailure`, `FAILURE_WORDS`, `reportDraftKey`) and `ReportService` (`REPORT_REASONS`, `REPORT_DETAILS_MAX`, `submit`) | `utils/moderation.js`, `services/reportService.js` | report sheet, menus, block |
| `Leveling` (`XP`, `cumulativeXpForLevel`, `levelForXp`, `levelProgress`, `TITLES`, `titleForLevel`, `BADGES` with tests, `deriveStats` (`groupNames` since `ddecb23`), `computeXp` (the `Areas` and `Groups you named` sources), `levelingFromXp`, `deriveLeveling`) and `LevelText.levelWords` | `utils/leveling.js`, `utils/levelText.js` | You, Achievements, profile, leaderboard, level-up effect |
| `YouSettings` (`checkinsWord`, `defaultVisibilityOf`, `visibilityWord`, `visibilityChoices`, `engagementOf`, `engagementWord`, `engagementChoices`, `ENGAGEMENT_SHEET_WORDS`, `engagementAppliedWords`, `showStreakOf`, `onOffWord`, `STREAK_HONESTY_FULL`, `streakChoices`, `THEME_WORDS`, `themeWord`, `themeChoices`, `unitsOf`, `unitsWord`, `unitsChoices` (since `ddecb23`), `shortcutChoices`, `autoShareChoices`, `notificationsWord`, `blockedWord`, `dayAfterKey`, `startOfDayKey`, `longDay`, `shortDay`, `pauseOf`, `pauseWord`, `pauseChoices`, `pauseEnd`, `yourStreak`, `streakNote`, `levelCardProps`, `nextTitle`, `levelNote`, `badgeLook`, `badgeGallery`, `stackOrder`, `badgesWord`, `xpRows`, `xpRowsTotal`, `xpDifferenceWords`, `signOutWarning`, `hasDeviceCheckinSettings`, `SIGN_OUT_DEVICE_LINE`, `signOutMessage` (its third argument `next` since `2ac5180`, over 03 §1.24's `carryOnWords`), `youName`, `shortDid`, `blockedAccountWords`, `YOUR_DATA_WORDS`, `AGENT_ACCESS_WORDS`, `agentTrackersWords`, `agentSpaceWords`, `updateCheckWords`, `engagementTargets`) (owner 05, 00 §4.1) | `utils/youSettings.js` | You, Settings, Achievements, Blocked, Agent access |
| `AgentInstructions` (`loggableTrackers`, `spaceTrackersLeftOut`, `build`, `skillFile`, `AgentContext`; owner 05) | `utils/agentInstructions.js` | Agent access |
| `OwnRecords.ownRecordsState(_:online:)` (owner 05) and the store helper `ownBlockRead() -> (blockedDids, localOutgoing)` (owner 02) | `utils/ownRecords.js`, `hooks/useOwnRecords.js` | every wait in §1.3 |
| `SettingsRowsModel.rows(...)` (the row table of §11.2 as data, with the shown conditions; `units`, `privacy`, `terms`, `contact` since `ddecb23`, the legal rows given the `LegalPage` URLs so a nil one is left out; `accounts` since `2ac5180`, given the count signed in here, its value not held for the first load) | `settings/SettingsRows.jsx#useRows` | You, Settings |
| `Referrals` (`REFERRAL_BADGE_IDS`, `OMITTED_REWARDS`, `badgeThreshold`, `referralSteps`, `stepWords`, `peopleWords`, `nextStep`, `countWords`, `invitesModel`, `answerWords`, `inviteQuestion`, `INVITE_PUBLIC`, `INVITES_PUBLIC`) and `ReferralService` (`REFERRAL_XP`, `REFERRAL_TIERS`, `referralTier`, `referralPerks`, `captureRef`, pending ref) | `utils/referrals.js`, `services/referralService.js` | Invites, referral sheet, first run |
| `FirstRunProfile.inviterName/inviterHandle` | `utils/firstRunProfile.js` | referral model |
| `EffectiveProfile` (06; `displayNameMax`, `bioMax`, `resolve`) | `utils/profile.js` | You, profile, edit, sidebar |
| `ShareText` (`challengeInvitePayload`, `referralInvitePayload`, `cleanMentions`, `challengeSharePath`, `recordSharePath`, `profileSharePath`, `inSpace`; its `APP_NAME` now re-exports `constants/app.js`, so Swift reads `AppInfo.name`, owner 01) and `OG` (`ogImageUrl`), `AppLinks.buildAppLink` | `utils/shareText.js`, `utils/og.js` | share, invites, composer |
| `TrackerPage.foreignCopy` and `mainAction` (the latter specified by the tracker page file) | `utils/trackerPage.js` | Track this too, challenge foot |
| `EntryActions` (`editTargetFor`, `deleteActionFor`, `photoCount`, `deletedWords`, `delete`, `liveEntryFor`, `readingOf`) | `utils/entryActions.js` | card menus |
| `ExportData.allJson`, `exportDocument` (`entryParts`, `folderParts`), `accountPartsHold`, `accountExportNote` (owner 05) | `utils/exportData.js` | Your data |
| `TrackThisToo.waits` (`TRACK_TOO_WAITS`) | `screens/friends/trackToo.js` | Track this too, tiles |
| `AppViewTrust` (configured, live, state, `markLive`) | `hooks/useFriendsAppView.js` | every social screen |
| `SocialCaches` (actor): `edges`, `supporters` (`prime`, `request`, TTL 5 min), `userLevels`, `handleToDid`, `peopleStreaks`, `remoteChallenges` (`readChallenge`, `readState`, `cachedChallenge`, persisted public copies), `groupChallenges` (`load`, `of`, `byUri`, `forget`, version), `blockEdges` (`{ outgoing, incoming }` per viewer, kept only when answered, in-flight shared; replaces `blockedBy`), `unliked` (subject URIs, the session), `blueskySuggestions`, `referralInvites`, `challengeNotesKept`, `spaceFieldShare` (400 ms) | the module caches in `useSupporters`, `useUserLevel`, `usePeopleActor`, `usePeopleStreak`, `useChallengeRecord`, `useGroupsChallenges`, `useChallengeBlocks`, `useUnliked`, `useFriendsBluesky`, `useReferralInvite`, `useChallengeNotes`, `useSpaceField`, `useFriendsFeed`'s edge map | view models |
| `ActorSearch` (debounce 220 ms, min length, exclude, stale-drop, `failed`, `retry()`) | `hooks/useActorSearch.js` | search, picker, sign-in |
| Board readers: `ChallengeStandings.load(uri, v)` (+ `standingValue`, a record number through 07's `figures.recordScale` since `ddecb23`; `failed`, `retry`, reconnect re-read), `ChallengePeople.count` (`failed`, `retry`), `ChallengeDiscovery.open(...)` (`enabled`), `GroupBoard.score(field, challenge, mine)` (the scoring of `useSpaceLeaderboard`, with your own row from the store; `retry`) | `hooks/useChallengeStandings.js`, `useChallengePeople.js`, `useChallengeDiscovery.js`, `useSpaceLeaderboard.js` | boards |
| `SupportStatus` (shared reading, `readStatus`; its `isSupporter` reads 24's `SupportSheetModel.isSupporter`, 24 §6.1; the re-check at 3/8/15 s is `SupportModel.recheckAfterPurchase`, 00 §5, 24 §6.7; `supporter.sources`, since S0.7, is 03's `SupporterInfo`, 24 §6.6; the web sheet's `appStoreOnly` and `supportActions` (§12.7) have no port, since 24 §8 draws the iOS sheet) | `hooks/useSupportInfo.js`, `useSupportReturn.js` | You, Settings |

View models in the app target stay thin: they observe the store and these
caches, call these functions with `now`, and perform the effects (store
actions, navigation, toasts, haptics, sheets).

### 20.1 Test vectors for the web code added since 80b1978

Computed by running the JS at HEAD (`71efad6`) with Node 22.23.5,
`LANG=en_GB.UTF-8 TZ=Europe/London` (the utils imported as modules;
`seedInvitees` and `orWords`, which live inside JSX files, extracted from
the file text and evaluated unchanged). Each is a Swift Testing case.

`YouSettings.engagementAppliedWords(mode, n)`:

| mode | n = 1 | n = 10 |
|---|---|---|
| `everyone` | `Anyone can like and reply on your tracker now.` | `Anyone can like and reply on all 10 trackers now.` |
| `followers` | `Only people who follow you can like and reply on your tracker now.` | `Only people who follow you can like and reply on all 10 trackers now.` |
| `following` | `Only people you follow can like and reply on your tracker now.` | `Only people you follow can like and reply on all 10 trackers now.` |
| `mutuals` | `Only people you follow who follow you back can like and reply on your tracker now.` | `Only people you follow who follow you back can like and reply on all 10 trackers now.` |
| `nobody` | `No one can like or reply on your tracker now.` | `No one can like or reply on any of your 10 trackers now.` |

and `("weird", 3)` → `Anyone can like and reply on all 3 trackers now.`;
`("nobody", 0)` → `No one can like or reply on any of your 0 trackers now.`

`YouSettings.xpDifferenceWords(counted, xp)`: `(1140, 1140)` → `""`;
`(1240, 1140)` → `""`; `(1140, 1240)` →
`This device counts 1,140 XP. Your total, 1,240 XP, comes from the server,
which also sees what other people’s records add.`; `(0, 5)` → `This device
counts 0 XP. Your total, 5 XP, comes from the server, which also sees what
other people’s records add.`

`YouSettings.levelCardProps({ level: 9, title: "Committed", progress: {
into: 360, span: 700 }, xp: 4160 })` → `xpToNext` 340 (a number),
`nextLevel` 10, `progress` 0.5142857142857142, `label` `Level 9,
Committed. 340 XP to 10.`

`agentTrackersWords(n)` / `agentSpaceWords(n)`: 0 → `""` / `""`; 1 → `They
name the one tracker you log by hand.` / `Your tracker in a space isn’t in
them, because what an agent logs is public.`; 2 → `They name the 2 trackers
you log by hand.` / `Your 2 trackers in a space aren’t in them, because what
an agent logs is public.`; 12 → `They name the 12 trackers you log by hand.`
/ `Your 12 trackers in a space aren’t in them, because what an agent logs is
public.`

`ChallengeEdit.leaveModel` for a copy (`joinedVia: clone`, its `source` the
challenge) with 12 entries, `nameOf` naming only `…/c2` (`100 km in
November`): participations [this one] → `{ copy: true, entries: 12, label:
"Also delete my copy (12 entries)", also: 0, note: "" }`; + one on `…/c2` →
`also: 1`, `note` `It also counts for 100 km in November.`; + one on an
unnamed `…/c3` → `also: 1`, `It also counts for another challenge.`; + both
→ `also: 2`, `It also counts for 2 other challenges.`

`ChallengeEdit.editModel` for a running number challenge (start
`2026-10-01T12:00Z`, end `2026-10-31T12:00Z`, reach 1000 at scale 1) at
`2026-10-20T12:00` local: `others: nil` → end `{ editable: true, reason: "It
can only move later until who has joined can be read.", min: "2026-10-31"
}`; `others: 0` → `{ editable: true, reason: "", min: "2026-10-20" }`;
`others: 2` → `{ editable: true, reason: "Someone else has joined, so it can
only move later.", min: "2026-10-31" }`; start in all three `{ editable:
false, reason: "Fixed once it starts." }`. `editFields` with end
`2026-10-25` and `others: nil` → `{ fields: nil, problem: { field: "end",
message: "It can only move later until who has joined can be read." } }`.

`Groups.rowLine(v, now)` for the same challenge → `{ rule: "Reach 100 km
between 1 and 31 October", when: "11 days left", words: "Reach 100 km
between 1 and 31 October · 11 days left" }`.

`Groups.gapWords` (the same template, km at scale 1, default formatter):
[you 10 rank 1, other 10 rank 1] → `Level with 1st`; [you 10 r1, other 10
r1, other 5 r3] → `5.0 km ahead of 3rd`; [you 10 r1, other 4 r2] → `6.0 km
ahead of 2nd`. A streak board with `daysFmt` and no unit: [other 7 r1, you
5 r2] → `2 days to 1st`; [you 7 r1, other 5 r2] → `2 days ahead of 2nd`.
`daysFmt(1)` → `1 day`, `daysFmt(5)` → `5 days`.

`FriendsFeed.cardGate(card, viewerDid: me, follows: { _ in false }, edge:
nil, own:)` for a card by someone else (`reason` / `needsEdge`):

| mode | `.known` | `.wait` | `.failed` | `.offline` |
|---|---|---|---|---|
| `everyone` | allowed, `""` | allowed | allowed | allowed |
| `followers` | `Only followers can respond here.` | `""` | `Likes and replies wait for who you follow, which couldn’t be loaded.` | `Likes and replies wait for who you follow, which loads when you’re back online.` |
| `following` | `Only people the owner follows can respond here.` (needsEdge) | the same | the same | the same |
| `mutuals` | `Only mutuals can respond here.` (needsEdge) | `""` | the `.failed` wait words | the `.offline` wait words |
| `nobody` | `Responses are turned off here.` | the same | the same | the same |

`mutuals` with `edge: false` and `.failed` → `Only mutuals can respond
here.`; no viewer, `everyone` → `{ allowed: false, reason: "", needsEdge:
false }`; `Engagement.canEngage` with no viewer, `everyone` → false.

`Engagement.likeCountWithLocal({ uri: "u1", likeCount: 3, likedByMe: true
}, likes: [], "u1")` → `{ liked: false, count: 2 }`; with `known: false` →
`{ liked: true, count: 3 }`; with `known: false, unliked: ["u1"]` → `{
liked: false, count: 2 }`.

`seedInvitees(list, "did:plc:me")` for [Mira `did:plc:mira` (handle, name,
avatar), Mira again, you, `not-a-did`, `did:web:sam.example` (name `Sam`, no
handle), `did:plc:anon` (no handle, no name)] → `[{ did: "did:plc:mira",
handle: "mira.bsky.social", displayName: "Mira Okafor" }, { did:
"did:web:sam.example", handle: "", displayName: "Sam" }]`; a non-array → `[]`.

The profile's `orWords`: [report, block, invite to a challenge, open on
Bluesky] → `report, block, invite to a challenge or open on Bluesky`;
[unblock, open on Bluesky] → `unblock or open on Bluesky`; [block, invite to
a challenge, open on Bluesky] → `block, invite to a challenge or open on
Bluesky`; [open on Bluesky] → `open on Bluesky`.


### 20.2 Test vectors for the web code added since 71efad6

Computed by running the JS at HEAD (`ddecb23`) with Node 22.23.5 and
`TZ=Europe/London`; the scripts import `src/utils/*.js` unchanged (scratch
`v1.mjs` to `v5.mjs` and `t0.mjs` for this update). Groups A and B ran in
Node's default locale, `en-US` (so a date reads `October 1`); groups C and
D with `LANG=en_GB.UTF-8`. "Metric" and "imperial" set the store's units
viewer (07's `units.setUnitsViewer({ system, did })`, the viewer `did:plc:me`,
never the owner of the records read); a Swift case passes the same as
`viewer: UnitsViewer(system:, did:)` to each call (07's C-156). The bench rows come from
`scripts/check-friends.mjs` at HEAD. Each is a Swift Testing case.

**A. Spaces, challenges stopped, XP (en-US).**

`SpacesView.personalWords`:

| input | words |
|---|---|
| `{ exists: false }` | `Not made yet` |
| `{ exists: true }` | `Nothing in it yet` |
| `{ exists: true, count: 1 }` | `1 tracker` |
| `{ exists: true, count: 0, columns: 1 }` | `1 column` |
| `{ exists: true, count: 2, columns: 3 }` | `2 trackers and 3 columns` |
| `{ exists: true, routes: 1 }` | `Routes of 1 workout` |
| `{ exists: true, count: 1, routes: 1 }` | `1 tracker and routes of 1 workout` |
| `{ exists: true, columns: 2, routes: 1 }` | `2 columns and routes of 1 workout` |
| `{ exists: true, count: 1, columns: 1, routes: 1 }` | `1 tracker, 1 column and routes of 1 workout` |
| `{ exists: true, count: 4, columns: 0, routes: 0 }` | `4 trackers` |

`SpacesView.formsWithPrivateColumns(trackers, spaceOf:)` over six public
forms and one in the personal space (left out), one with an unlisted column
(not counted), sorted by name: `Cycling` (routes private, no private
column) → columns `[]`, subtitle `Routes`; `Lifts` → `Heart rate and
Power`; `Ride` → `Heart rate`; `Running` (routes private) → `Heart rate
and routes`; `Swims` (four private columns, the fourth with no label, key
`b`; routes private) → columns `["Heart rate", "Calories", "A", "b"]`,
subtitle `Heart rate, Calories, 2 more and routes`; `Three` (routes
private) → `Heart rate, Calories and routes`.

`Challenge.challengeStoppedWords(status, name)`: `stopped: { key: "hr",
label: "Heart rate" }`, `Ride` → `Heart rate is private now, so Ride
doesn’t count here.`; label `""`, name `""` → `hr is private now, so your
tracker doesn’t count here.`; no label nor key, name blank → `What it
counts is private now, so your tracker doesn’t count here.`; a status with
no `stopped` → `""`. `Challenge.challengeProgressFor` for a joined form
whose bound column `hr` went private → `{ type: "reach", met: nil,
progress: nil, current: nil, target: nil, min: nil, max: nil, unit: "",
direction: nil, label: "", indeterminate: true, stopped: { code:
"private", key: "hr", label: "Heart rate" } }`; `Groups.standingFor` on it
→ nil.

`Leveling.computeXp` with 3 days logged by hand (60 XP), 2 trackers and 3
folders, one a group's descriptor (`groupNames: 1`) → sources `Days logged` 3 /
60, `Trackers` 2 / 40, `Areas` 2 / 16, `Groups you named` 1 / 8 (`each: 8`).
`YouSettings.xpRows` of those, in order: `Logging` / `3 days, up to 40 XP each`
/ `60 XP`; `Trackers` / `2 trackers × 20 XP` / `40 XP`; `Areas` / `2 areas × 8
XP` / `16 XP`; `Groups you named` / `1 group named × 8 XP` / `8 XP`.

`YouSettings`: `unitsChoices()` → `Metric` / `km, kg, °C`, `Imperial` /
`mi, lb, °F`; `unitsWord("metric")` → `Metric`, `("imperial")` →
`Imperial`, an unknown value → `Metric`; `unitsOf({})` on an `en-US`
device → `imperial` (the region decides until the account chooses);
`YOUR_DATA_WORDS` → `Your trackers and entries, check-ins, areas,
challenges, boards, follows, likes, blocks, profile and settings as one
file, saved to this device. Your replies aren’t in it yet. Your account
keeps it all; this is a copy.` 07's `units` dimension labels in
`MEASURE_OPTIONS`' order: `Distance`, `Weight` (mass), `Volume`, `Length`,
`Elevation`, `Temperature`, `Speed`.

`ExportData.accountExportNote`: `{ hold: "loading", names: ["Ride’s Heart
rate"] }` → `The file waits for Ride’s Heart rate: it’s kept in your
private space, which hasn’t loaded yet.`; `{ hold: "unavailable", names:
["Ride’s Heart rate", "Running’s routes"] }` → `The file won’t have Ride’s
Heart rate and Running’s routes: they’re kept in your private space, which
isn’t available here.`; nil → `""` (05 has the rest).

**B. Challenge figures by units (en-US; `now` 18 October 2026 12:00, the
window 1 to 31 October).** Templates: `kmTarget` a number amount measuring
distance (`unit: m, scale: 3`), reach 100 km (`targetValue: 100000000`);
`kmMost` the same, a race to the most; `runsMost` / `runsTarget` a run
workout counting rows (target 12); `moving` a run workout, reach on
`moving` 18000 s; `distField` a ride workout, reach 400 km on `distance`;
`freeKm` a free-text amount, `unit: km, scale: 1`, target 1000.

| `Groups.` | metric | imperial |
|---|---|---|
| `challengeUnit(kmTarget)` | `km` | `mi` |
| `whatWords(kmTarget)` | `Reach 100 km` | `Reach 62.14 mi` |
| `whatWords(kmMost)` | `Most km` | `Most mi` |
| `rowLine(kmMost, now).words` | `Most km in October · 13 days left` | `Most mi in October · 13 days left` |
| `boardNote(kmTarget)` | `Totals in km, from each person’s tracker for this challenge.` | `Totals in mi, from each person’s tracker for this challenge.` |
| `fmtFor(kmTarget, reach)(47600)` | `47.60` | `29.58` |
| `ChallengeEdit.targetField(kmTarget)` | `{ amount, 100, km, step 0.1 }` | `{ amount, 62.14, mi, step 0.1 }` |
| `joinSentence(kmTarget)` | `Joining is public: your name and October km show on the board. Leave any time; what you log stays yours.` | the same with `October mi` |
| `qualifyWords(kmTarget, Run)` | `What you log in Run from October 1 counts, so you log once. It’s public and measures distance, so it qualifies.` | the same |
| `standingFor(kmTarget, current 47600)` | `47.60` + `of 100 km` | `29.58` + `of 62.14 mi` |
| `standingFor(kmMost, 47600)` | `47.60` + `km` | `29.58` + `mi` |
| `togetherWords(kmMost, 100000 and 260500)` | `361 km together` | `224 mi together` |
| `gapWords(kmMost)`, you 2nd (47600; 1st 52000) | `4.40 km to 1st` | `2.73 mi to 1st` |
| `gapWords(kmMost)`, you 1st (52000; 2nd 47600) | `4.40 km ahead of 2nd` | `2.73 mi ahead of 2nd` |
| `whatWords(distField)` | `Reach 400 km` | `Reach 248.55 mi` |
| `fmtFor(distField, reach)(47600)` | `47.6` | `29.58` |

The same in either system: `runsMost` → unit `""`, `Most runs`, `Most
runs in October · 13 days left`, `Entries, from each person’s tracker for
this challenge.`, join `your progress`, qualify `… and is set up the same
way, so it qualifies.`, standing `5` + `runs`, `8 runs together`;
`runsTarget` → `Reach 12 runs`, `targetField` `{ count, 12, runs, step 1
}`, standing `5` + `of 12 runs`; `moving` → `Reach 5h`, `Totals in hours
and minutes, from each person’s tracker for this challenge.`,
`fmtFor(47600)` `13h 13m`, `targetField` `{ hours, 5, hours, step 0.5 }`,
join `October time`, standing (current 9000) `2h 30m` + `of 5h`; `freeKm`
→ `Reach 100 km`, qualify `… It’s public and uses km, so it qualifies.`,
`fmtFor(47600)` `47,600.0` (a free-text figure is a real number already).

**C. New challenge (en-GB).**

`sourceWords(t)` (the screen's helper over 05's `kindOf`, 07's
`figureUnit`): metric / imperial: `Running` (run workout) `A workout · km`
/ `A workout · mi`; `Pool swims` `A workout · m` / `A workout · yd`;
`Rowing` (no distance column) `A workout`; `Run` (measured km) `An amount ·
km` / `An amount · mi`; `Run2` (your own, pinned `mi`) `An amount · mi` in
both; `Reading` `An amount · pages`; `Meditate` (a toggle in your space)
`Yes or no · A private space`; `Strength` (a form) `A form`.

`Groups.metricOf` and what follows from it:

| draft | metric | `winOptions` (metric; imperial) | rules unit | `metricTarget` | `goalForWin(reach, 10)` `targetValue` |
|---|---|---|---|---|---|
| your run workout | `{ dataset, form, unit "", scale 0, entryMode workout, sport run }` | `Most runs`, `Reach a target`, `Every day` | `runs` | `{ "", 1, nil }` | `10` (`basis: count`) |
| your measured km tracker | `{ number, value, unit m, scale 3, dimension distance }` | `Most km`; `Most mi` | `km`; `mi` | `{ km, 0.1, 2 }`; `{ mi, 0.1, 2 }` | `10000000`; `16093440` |
| your form | `{ dataset, form }` | `Most rows`, … | `rows` | `{ "", 1, nil }` | `10` (`basis: count`) |
| scratch amount, Distance | as the km tracker; `scratchTemplate` `{ value, unit m, scale 3, dimension distance }` | `Most km`; `Most mi` | `km`; `mi` | as above | as above |
| scratch amount, `pages`, scale 1 | `{ number, value, unit pages, scale 1 }` | `Most pages`, … | `pages` | `{ pages, 0.1, nil }` | `100` |
| scratch amount, Weight | `{ number, value, unit g, scale 1, dimension mass }` | `Most kg`; `Most lb` | `kg`; `lb` | `{ kg, 0.1, 1 }`; `{ lb, 0.1, 1 }` | `100000`; `45359` |

`Groups.SCRATCH_KINDS`: `amount` `An amount` (`value`), `count` `A count`
(`counter`), `yesno` `Yes or no` (`toggle`), `time` `Time spent`
(`clock`), `notes` `Entries` (`note`). 07's `units.recogniseUnit` (the
offer under Unit): `km` → distance/km, `mi` and `miles` → distance/mi, `m`
→ distance/m, `kg` → mass/kg, `lbs` → mass/lb, `°C` → temperature/°C;
`10 km`, `pages`, `steps` → nil (no offer).

**D. Profile tiles and Discover (en-GB; `now` 18 October 2026).** Mira's
records read by you (`did:plc:me`), so no pin applies:

| `FriendsProfile.` | metric | imperial |
|---|---|---|
| `trackerTile` run workout, public distance, 27.5 km this week | `27.5` `km` `this week` | `17.09` `mi` `this week` |
| the same, `partial` | `27.5` `km` `lately` | `17.09` `mi` `lately` |
| the distance column unlisted, 3 runs | `3` `runs` `this week` | the same |
| no row this week says how far, 1 run | `1` `run` `this week` | the same |
| a swim workout, 1500 m | `1,500` `m` | `1,640` `yd` |
| a measured km amount, 5.23 + 10 km, sum goal | `15.23` `km` `this week` | `9.46` `mi` `this week` |
| `discoverTile(row).note` of that measured amount, goal 20 km a week | `An amount` | the same |
| `discoverTile(row).note` of the run workout | `A workout` | the same |

`kindWords` of a workout → `A workout`. `DISCOVER_KINDS` labels: `Any
kind`, `Yes or no`, `A count`, `An amount`, `A rating`, `Time spent`,
`Notes`, `A form`, `A workout`, `A project`, `A game`. `matchesKind`: a
workout under `workout` true, under `dataset` false; a plain form under
`dataset` true, under `workout` false.

**E. The bench (`scripts/check-friends.mjs` at HEAD).** Mira's run of
5.23 km (metres at scale 3): `itemReading` `3.25 mi` for an imperial
viewer, `5.23 km` for a metric one, the card's chip `Run 3.25 mi`; her pin
on `mi` reads `3.25 mi` for her on metric and `5.23 km` for a friend on
metric; your own pinned run reads your pin. A lift's note on imperial
`Squat · 5 × 5 · 176.4 lb`. A card's route (`cardWords(...).route`):
`{ polyline, color: brick, label: Route of the run today, 10.2 km }`, then
`Route of the run yesterday, 10.2 km`, `Route of the run on Thursday, 10.2
km`, `Route of the run on 2 Oct, 10.2 km`; another person's public route
in their colour (`slate`); an item in a space draws none; with no public
distance column the label has no distance.

### 20.3 Test vectors for the web code added since ddecb23

Computed by running the JS at `2ac5180` (this branch adds S0.7's
`sources`) with Node 22.23.5 and `TZ=Europe/London` (scratch `so.mjs`,
`acc.mjs` and `supp.mjs` for this reconcile). F and G are Swift Testing
cases: F in 05's `YouSettingsTests`, G in 03 §5.2a's `AccountListTests`.
H reads the web's inline expressions and has no Swift case (no Swift
port, §20).

**F. Sign out with another account signed in** (`signOutMessage(pending,
hasDevice, next)`, §12.10; `next = { did: 'did:plc:b', handle:
'mira.test' }`):

| pending, hasDevice, next | warning |
|---|---|
| 0, false, `next` | `You’ll carry on as @mira.test.` |
| 1, true, `next` | `One change hasn’t synced yet. It stays on this device and syncs the next time you sign in here. This device forgets your check-in times and anything saved for later. Signing back in won’t bring them back. You’ll carry on as @mira.test.` |
| 2, false, nil | `2 changes haven’t synced yet. They stay on this device and sync the next time you sign in here.` |
| 0, false, (absent) | `''` (signs out at once) |
| 0, true, `{ did, displayName: 'Zed' }` | the device line, then `You’ll carry on as Zed.` |

**G. The Accounts row and the carry-on words** (`utils/accounts.js`, 03
§1.24): `accountsRowValue` 0 → `''`, 1 → `''`, 2 → `2 signed in`, 3 → `3
signed in`, `'x'` → `''`, -1 → `''`. `carryOnWords`: `{ handle: 'b.test' }`
→ `You’ll carry on as @b.test.`; nil → `''`; `{ displayName: 'Zed' }` (no
handle) → `You’ll carry on as Zed.`; a DID alone → `You’ll carry on as
did:plc:z.` `nextAccountAfter` over `[a (active), b (signed in), c
(signed out)]` → `b`; over `[a, c]` → nil, so signing out of `a` there
returns to the landing.

**H. The web's support sheet** (§12.7; `isSupporter` true unless said):

| supporter | Stripe on | Patreon URL | `appStoreOnly` | `supportActions` | the sheet shows |
|---|---|---|---|---|---|
| `sources: [stripe]` | yes | | false | true | `Manage your support` |
| `sources: [apple]` | yes | | true | false | the App Store note, only `Done` |
| `sources: [apple, stripe]` | yes | | false | true | `Manage your support` |
| `sources: [apple]` | no | | true | false | the App Store note |
| `source: patreon`, `sources: [patreon]` | yes | yes | false | true | `Manage on Patreon` |
| `source: patreon`, `sources: [apple, patreon]` | yes | yes | true | true | `Manage on Patreon` (checked first) |
| `source: stripe`, no `sources` (an older backend) | yes | | false | true | `Manage your support` |
| `source: patreon`, `sources: [patreon, stripe]` | yes | yes | false | true | `Manage your support` (a Stripe plan counts) |
| `source: patreon`, `sources: [patreon, stripe]` | no | yes | false | true | `Manage on Patreon` |
| `source: patreon`, `sources: [patreon]` | yes | no | false | false | only `Done` |
| `source: apple`, `sources: [apple, patreon]` | yes | yes | true | false | the App Store note |
| `source: stripe`, `sources: [stripe]` | no | | false | false | only `Done` |
| `source: patreon`, no `sources` (an older backend) | yes | yes | false | true | `Manage on Patreon` |
| not a supporter | yes | | false | true | `Monthly`, `Yearly` |

---

## Verification log

Adversarial pass against the source (`src/screens/{friends,profile,groups,challenge,leaderboard,notifications,moderation,achievements,you,settings}/**`, the hooks they call, and the utils/services those reach), 2026-10-20. Pure helpers were re-run with node (a stub loader for bare imports and `import.meta.env`; default locale en-US, `TZ` set where a day edge mattered); the Swift shapes in §1.3 were compiled with `/usr/local/bin/swiftc -swift-version 6 -strict-concurrency=complete` on Linux.

### What was checked (about 260 claims)

| Category | Checked | Wrong or incomplete |
|---|---|---|
| Constants and enums (page sizes, delays, caps, TTLs, XP weights, titles, limits, tiers, reasons) | 48 | 4 |
| Algorithms and test vectors re-run with node (`joinedCount`, both `ordinal`s, `deleteGroupWords`, `halfMadeWords`, `groupRowWords`, `snippet`, `reportDetail`, `reportDraftKey`, `referralSteps`/`stepWords`/`nextStep`/`answerWords`, `featuredKicker`/`featuredLine`/`firstName`/`membersText`, `friendsFeed.whenWords`, `offProfileWords`, `ruleLine`/`ruleSentence`/`rowSubtitle`/`whenWords`, `gapWords`, `standingFor`, `eyebrowFor`, `joinSentence`, `qualifyWords`, `actionWords`, `togetherWords`, `boardNote`, `editModel`, `checkinWords`, `formatDurationPadded`, `challengeEntries` vs `phaseOf` at a day edge) | 78 | 5 |
| Verbatim user-visible strings (titles, empty states, toasts, menu labels, sheet copy) | 95 | 3 |
| Endpoint, table and query contracts (report POST, notifications query, open challenges, leaderboard, discovery, route table and legacy redirects) | 12 | 1 (incomplete) |
| Store-action side effects and error paths (follow, block/undo, like, reply, join/leave/delete, edit, group add/remove/name/delete, profile save/import, pause, engagement apply, support) | 22 | 5 |
| Navigation (routes, default stacks, hints, back targets) | 9 | 0 (2 cross-spec conflicts) |
| Swift sanity (Swift 6 strict concurrency, Linux build) | 4 | 2 |

### Corrections made (old -> new)

1. §1.3 `AppViewTrust` "an `@Observable` singleton" -> `@MainActor @Observable public final class` with `static let shared` (compiled clean under Swift 6 strict concurrency on Linux); noted the web flag is never reset on sign-out.
2. §1.3 `SocialCaches` "an actor ... each cache exposes a version counter the views observe" -> an actor cannot be observed by SwiftUI: either a `@MainActor @Observable` class, or an actor plus a `@MainActor @Observable` version mirror (both compiled).
3. §2.4 rail challenge row value "**strong** then `compact ?? rest` (a streak's compact `in a row`)" -> **strong** then `rest` (the web's `fig.compact` is never set; `compact` lives only in the unused `challengeFigure`).
4. §2.4 entries' `when`/`lifecycle` presented as plain words -> documented that they come from the instant-based `challengeLifecycle` + `ChallengeView.whenText`, not `Groups.phaseOf`/`whenWords`, with the verified day-edge disagreement.
5. §2.6 photo-delete confirm copy "`Delete this entry?` / `Its {n} photos go too. This can’t be undone.` / `Keep it` / `Delete`" (invented) -> file 12's `DeletePhotosSheet` words from `journal.js#deleteEntryWords`: `Delete “{title}”?` or `Delete this entry?`, `Its photo goes with it. This can’t be undone.` / `Its {n} photos go with it. …`, `Cancel` / `Delete the entry` (busy `Deleting`). Same fix in §19.1 item 2.
6. §2.7 thread gate "Owner always allowed; a running clock → …" -> a running clock or a space URI closes the gate for everyone **including the owner** (`allowed = uri && !live && !inSpace && !blockedOwner && canEngage`); added the default mode `everyone`, the edge-read conditions and the exact `ready` formula.
7. §2.9 `ActorSearch` "under 2 characters nothing is searched" -> `minLength` defaults to 1; Friends' search and Find people pass 2, the sign-in field 2 (limit 6), `PeoplePicker` keeps 1 (limit 6).
8. §5.7 `FollowButton` "following → secondary (or the given variant) … else primary `Follow`" -> a given variant applies to **both** states (people rows' Follow is secondary); `this account` is the fallback in all three accessible labels; default size `.lg`.
9. §5.5 Badges tab `LevelCard` -> progress is `levelWords.pct / 100` (whole-percent rounded) and `xpToNext` the raw number, unlike You's.
10. §6.3 "A group's own challenges are left out here" -> only a challenge that is some group row's **named** challenge is left out; the group's other challenges still list; record-less items sort last.
11. §6.3 Starting soon meta ` · {1.2k} joined` always -> only when `joined > 0`; name fallback `A challenge`; `joinedCount` rounding pinned with vectors (1000 → `1k`, 9950 → `10k`).
12. §6.4 row subtitle example "`20 minutes a day in October`" (not producible by `whatWords`) -> `Every day in October · 13 days left`, `Under 20m a day between 1 and 31 October · 13 days left` (node).
13. §6.4 group row "else `4 members · {running}`, else, with no challenge and the read done, `Nothing running yet`" -> `groupLine` joins the known member count and `together || running`; `Nothing running yet` only when that line is empty, there is no row challenge and the read isn't loading; `running` blank once the challenge ended.
14. §4.3 notification avatar "else initials of their name, else `actorInitials(n)`: two letters of the handle …" -> the Avatar's own initials from the display name, else from `actor_handle`; `actorInitials` (DID's last part, else `?`) only with neither.
15. §3.2 not-set-up state "title and detail as above" -> the detail line alone as the description (no privacy note); `Close` is full width.
16. §7.3 board outputs -> `kind: public` only when ranked rows exist; an empty public board is `kind: none` carrying `measure`, `answered` and `error: "failed"`.
17. §7.6 "the AppView proven live and a board measure" stated as the condition -> the web's condition is `(people.answered || board.answered) && board.measure`; the live gate is the port's p618 fix.
18. §7.9 and §8.5 "the copy takes the challenge's colour when it has none" -> only when that colour is not `grey`; §8.5 uses `challengeColor(challenge, colorTrackerFor(challenge, nil, …))`.
19. §7.9 "VoiceOver focus starts on the chosen card" -> on the first card (first compatible tracker, else the copy), which is the default.
20. §7.11 name "clipped to 100 graphemes", about "clipped to 1500" -> 100 and 1500 **Unicode scalars** (`Array.from`); the end-date `laterOnly` hint shows whenever `others != 0`, **including unknown**.
21. §7.12 `NOTE_MAX` "1500 graphemes" -> 1500 Unicode scalars; §8.4 challenge name "100 graphemes" -> 100 Unicode scalars (matches file 06 §2.0.1).
22. §9.3 "You’re not in the top {20} yet" -> `{n}` = rows shown now; §9.2 noted that the block filter runs on the shown slice.

### Added

- §1.4: a map of every export in the scoped screens to its Swift home (found missing by name: `copyText`, `GroupsCard`, `DISCOVER_DEFAULTS`, `cardPath`, `useMarkNotificationsRead`, `blockLine`, `reportItem`, `trackThisToo`); `copyLink` default `what` and 3 s error toast; `ref`/`name` fall-through on empty strings.
- §2.6: visibility rule for an entry (own `visibility`, else the tracker's); the photo count source; `onDeleted` only for the lead.
- §2.7: the thread's own `toggleLike`; `reply()` busy/nil paths and the kept row's shape.
- §2.11: `midSentence` rule, who is asked about vs listed.
- §2.12: name fallback `It`, the public/off-profile condition, substrate source.
- §3.2: the full `/moderation/report` request (headers, body keys, nulls, throws before the request), `reportFailure` code aliases, `reportDraftKey` format and draft restore rules.
- §4.2: notification time field, `markAllRead` max rule, unread rule, the exact Supabase query; the 0.8 s wait starts after `refresh()` settles.
- §5.3: `Open on Bluesky` percent-encoding; the invite carries the Bluesky avatar URL.
- §5.5: tracker tile rules in full (mean divides by distinct days, latest by day then write time, linked project steps never count, `lately` replacement of a trailing `this week`).
- §6.6: `spaceStore`'s own failure toasts (name, remove, delete); delete words without entries and `Untitled`; the add sheet's toast and close behaviour.
- §7.8: leave/delete title fallbacks, when the checkbox shows and when the copy is deleted.
- §7.10: the web disables the invite primary offline (the p618 fix keeps it tappable).
- §7.11: target field units, steps, rounding and storage.
- §10.3: the XP list's label `XP by where it came from`, the `× {w} XP` rule, tie order, the `source == appview` test.
- §10.4: badge glyph sizes (13/17/22), the stack ring colours, the iPad worn size, an unknown badge's look, `SupporterBadge` sizes and semantics.
- §12.7: `RECENT_MS` 1.5 s dedupe, sign-out clear, recheck stop, button disabling and Patreon/Stripe manage conditions, the sign-in toast's kind and length.
- §15.2 and §15.3: lexicon limits for name and bio vs the web's UTF-16 `maxLength`; dirty/changed rules; the refused-write paths of save and import.
- §19.1 items 22 to 26 (new findings): the strip/Groups day-edge disagreement, `Add it to the your check-in`, the end-date hint while who joined is unknown, the never-set `compact`, the add toast naming the first picked person.

### Cross-spec conflicts (noted, not resolved)

1. Route shape: file 11 §1.2 declares `.activity(did:, rkey:)`; this file uses `.activity(uri:)`.
2. Movers: file 11 lists `openChallenge(uri)`, `openNewChallenge()` and `openActivity(…)`; this file needs `openChallenge(uri, join:, value:)`, `openNewChallenge(group:, invite:)`, `openActivity(uri, card:)`.
3. `PersonRef`: file 06 declares `struct PersonRef { handle, name }` (no DID) for moderation words; this file's `NewChallengeHint(invitees: [PersonRef])`, `BlockWithUndo.block(person)` and `ModerationController.block(person)` need `did` (and invitees `displayName`, `avatar`).
4. Person naming: this file says `PersonWords.person(_:)`; file 06 declares `Moderation.personWords(_:)`.
5. `utils/challengeView.js`: §20 here calls it `ChallengeView`; file 06 declares `ChallengeReadings`.
6. `utils/profile.js`: here `Profile.effective`; file 06 renames it `EffectiveProfile` (and says so).
7. AppView trust state: file 06 declares `enum AppViewState { dark, unknown, live }` (Referrals); this file's `AppViewTrust.state` has the same three cases plus a profile-only `.offline`; one enum should serve both.
8. `UserLevelCache`: file 03 owns it (an `actor` in the services layer); this file folds user levels into `SocialCaches`. Ownership overlaps, and an actor needs the same observation bridge as §1.3.
9. The photo-delete confirm belongs to file 12 (`DeletePhotosSheet`, `Journal.deleteEntryWords`); this file now reuses it rather than defining a second confirm.
10. `ConfirmSheet` is defined here (§1.4) but not in file 10's design system; if files 11 and 12 build their own confirms, the reconciliation should pick one owner.

### Residual concerns

- Layout numbers (paddings, widths, rail 300–340 pt, type sizes) were spot-checked against the CSS modules (carousel card 169×108, padding 12/14, gap 10, feed gap 10, 680 pt columns, notifications' 24 pt day gap), not exhaustively; the artboard PNGs were not re-read.
- Node ran with the en-US default locale, so date words in vectors read `October 31`; the web reads the reader's locale (`toLocaleDateString(undefined, …)`), so en-GB devices read `31 October` as the spec's examples do.
- The Foundation Models `@Generable`/`@Guide` sketch in §8.8, `GCKeyboard.coalesced`, `CHHapticEngine.capabilitiesForHardware()` and `UNUserNotificationCenter.setBadgeCount` are Apple-only and were not compiled here (no Apple SDK on Linux).
- Several p618 "fix" copies in this file are proposals (leaderboard error, older-page error, the end-date unknown hint, the referral and badge privacy sentences); they need the owner's words before shipping.
- `useSpaceRecord` is listed in the hooks table but no screen in this slice uses it; it belongs to the tracker pages (file 12).

## Update log (2026-11-22: web 80b1978 → 71efad6)

Brought up to date with the web at `71efad6` (PRs #158 to #164) by reading
`git diff 80b1978 HEAD` for `src/screens/{friends,profile,groups,challenge,notifications,achievements,leaderboard,you,settings,moderation}/**`,
the hooks they call (`useThread`, `useUnliked`, `useActivityItem`,
`useFriendsFeed`, `useFeed`, `useFriendsCounts`, `useFriendsGroups`,
`useFeaturedChallenge`, `useFriendsBluesky`, `useActorSearch`,
`useResolvedDid`, `useUserProfile`, `useUserLevel`, `usePeopleWeek`,
`useChallengeBlocks`, `useChallengeNotes`, `useChallengePeople`,
`useChallengeStandings`, `useChallengeRecord`, `useChallengeBoard`,
`useChallengeDiscovery`, `useSpaceLeaderboard`, `useGroups`,
`useLeaderboard`, `useLeveling`, `useReferralStats`, `useYouFollows`,
`useOwnRecords`, `useLoadRetry`, `useRetryFocus`, `useSignedOut`,
`useYouBack`), the utils and services they reach (`engagement.js`,
`friendsFeed.js`, `groups.js`, `challengeEdit.js`, `youSettings.js`,
`referrals.js`, `spacesView.js`, `shareText.js`, `agentInstructions.js`,
`ownRecords.js`, `feedService.js#loadBlockEdges`/`loadBlockExclusion`,
`notificationService.js`, `levelingService.js`, `bskyService.js`,
`referralService.js`), `nav.js#usePublicBack`/`isPushed`, spec §6
"Signed-out public pages" and §10.5, and decisions D-8, D-22, D-23. Every
string added was copied from the JSX or util at HEAD; the vectors in §20.1
were computed with Node 22.23.5 (`LANG=en_GB.UTF-8 TZ=Europe/London`).

Per section:

- **Scope, Read with**: the new hooks and helpers; spec §6's public pages,
  §10.5, §10.24 and data-map §5.7.
- **§1.1**: new files `Friends/ReadFailed`, `FeedSkeleton`,
  `UnresolvedLink`, `OlderPager`; `Groups/ChallengeLine`, `OwnUnknown`;
  `You/YouFollowsViewModel`, `LoadFailed`; `Settings/AgentSheet`,
  `NotLoadedNote`.
- **§1.2**: Notifications' web back now `useYouBack('you')`; record
  permalinks hand 11's `RecordUriState` (`useRecordUriState` over
  `useResolvedActor`); which routes are public signed out.
- **§1.3**: blocks rewritten over `loadBlockEdges` (`blockEdges` cache,
  `blockedBy`'s `{ known, blocked, iBlocked, failed, busy, retry }`,
  `unblockAccount`, failing closed, `ownBlockRead`); new bullets for
  `ownRecordsState`, failed reads (`onError`, Try again, reconnect re-read,
  focus after a retry), signed out; offline controls stay in reach with
  their reason (spec §10.5); `SocialCaches.unliked`.
- **§1.4**: new shared components (`ReadFailed`, `FeedSkeleton`,
  `UnresolvedLink`, `OwnUnknown`/`StoreRetry`, `LoadFailed`,
  `NotLoadedNote`, `ChallengeLine`, `OlderPager`) with their words and
  focus rules; their web exports.
- **§1.5 (new)**: D-22's public pages in this slice: what each drops and
  keeps, Back (`usePublicBack`), likes and replies as figures, the
  navigation title.
- **§2.2–§2.4**: filter label `Show`; iPad rail `Groups, challenges and
  people`; `See all groups and challenges`; `own` and `OwnUnknown` in the
  carousel and rail card; featured nil until your list is known; the group
  card's link to the group is now the web's.
- **§2.5**: `localOutgoing`, `moreFailed`, `moreNeedsNet`, `refreshing`,
  reconnect re-read; `cardGate(own:)` and the follows-unknown words; the
  failed-over-cards line now `ReadFailed` (`Couldn’t load other people’s
  check-ins.`); Show older's status line, `Try again`, offline hold and
  `OlderPager`.
- **§2.6**: likes known/unliked, the thread's figures only from an online,
  unfailed read; the photo delete confirm is now the web's (`photosOf`);
  `metaInHeading`; the signed-out card.
- **§2.7**: `failed`/`readOnline`/`retry`, the reply-shaped loading row and
  `Couldn’t load the replies.`; no viewer allows nothing; follows-unknown
  reason; `Reply sent.` / `Reply saved. It goes when you’re back online.`
  (the spec said nothing was announced); signed out read only and `No
  replies yet.`.
- **§2.8**: cold read failure vs gone (`remoteReadFailure`), block read
  held/failed, `unblockAccount`, `UnresolvedLink`, new `MissingRecord`
  states (`This check-in is gone`, `This check-in didn’t load`, `This
  check-in needs a connection`) replacing `This check-in can’t be shown`;
  counts not applied after a failed read; signed out.
- **§2.9, §2.11, §2.12**: search `failed`/`retry` and `Couldn’t search just
  now.`; the Bluesky card waits for your follows; `TrackThisToo.waits`.
- **§3.1**: no report item with no viewer.
- **§4.2, §4.3**: the read fails when the block read fails; reconnect
  re-read; failed empty state now alert icon and `The social feed didn’t
  answer just now.` (was `The server didn’t answer. Your notifications are
  safe; try again in a moment.`), offline icon; busy buttons; loading shape
  only for the first read; the stale line is `ReadFailed`; days are
  headings, not landmarks.
- **§5.1–§5.8**: reads with `onError` and `failed`/`retry`/`olderFailed`;
  blocks (`iBlocked`, `theyBlocked`, `held`, `blockFailed`); `useUserLevel`'s
  new shape; More label `More for {person}: …` (`orWords`), unblock with
  Undo and its focus; `This profile isn’t available` with the shipped
  message; level chip skeleton; counts minus blocked; each tab's loading
  and failed states (`StateEmpty`), `FeedSkeleton`, older pages; Track this
  too and Follow wait states; people lists' block and failed states; signed
  out throughout.
- **§6.2–§6.8**: discovery `enabled`; `OwnUnknown` for Your challenges;
  `rowLine`/`ChallengeLine` wrapping (replaces the truncated
  `rowSubtitle`); iPad rail order (start card, then Starting soon); the
  group page's `ReadFailed` lines and offline controls in reach (new lines
  and toasts); the name placeholder removed (New group, the name sheet);
  `PeoplePicker`'s search failure, hidden announcements, chip list label,
  row names and arrow keys.
- **§7.1–§7.14**: `uriStatus`, `members` signed out; board/people/standings
  `retry`, reconnect re-read, `markLive`; hero loading shape and days
  format; `placeUnknown` (reason line, foot Try again, Join held); failure
  lines in Standings and the people-count line; the "nobody has logged"
  and `others` gates are now the web's; iPad rail label and `CountedWith`
  as one row; focus after Join; leave's `note`; invite sheet's in-reach
  primary; `EditLock.laterUnknown`; notes' failed/loading states; the
  unavailable page's signed-out words; a11y notes.
- **§8.1, §8.3, §8.4, §8.6**: `seedInvitees`; steps slide (native
  transition); the group name placeholder removed; done step `Share it to
  Bluesky so people can find it.` and `Share to Bluesky` (were `Share it on
  Bluesky so people can find it, or send them the link.` and `Share on
  Bluesky`), offline status line.
- **§9**: `failed`, `settled`, reconnect re-read; the failed state's shipped
  words; the `Your level` row named by its words (its custom label is
  gone).
- **§10.2–§10.4**: `now` in the derivation; `LoadFailed`; the level card's
  label `… XP to {10}.`; the badge privacy sentence (shipped words, placed
  before the choice); `xpDifferenceWords`; `SupporterBadge`'s ` · `.
- **§11.2–§11.4**: `blocked` and `data` values; the `agent` row; rows that
  open a sheet; section headings; Agent access built (no longer out of
  scope).
- **§12.4, §12.7–§12.10, §12.11 (new)**: `engagementAppliedWords`; the
  support sheet's foot `Done` / `Not now` and 24's ownership (C-93); Your
  data's `NotLoadedNote` (the `Your account is still loading…` line is
  gone); `Signed in as` on Settings only; Agent access in full.
- **§13.2**: followers and following (`useYouFollows` rules), the meta row,
  `LoadFailed`, `handleInHead`.
- **§14.2**: the referral payload's words now carry `Ethogram` and
  `APP_TAGLINE` (`AppInfo`); the count's loading line, failed status and
  Count again busy/focus; the reader's locale.
- **§15.2**: first run's vocabulary (`Picture`, `Choose a picture`,
  `About you`, …) and the new offline, hint and import words.
- **§16.3**: D-8's sentence. **§17.2**: the unloaded and waiting states.
- **§19.1**: items marked fixed on the web, with the shipped words where
  they differ from 13's proposals; items 18, 21, 22, 23, 25, 26 still
  open (re-checked at HEAD). **§19.2**: questions 1, 2, 3, 5, 6 closed;
  11 (Agent access in v1) added.
- **§20**: the TrackerKit table's new members (`cardGate(own:)`,
  `needsViewerEdge`, `followsUnknown`, `followWaits`, `rowLine`,
  `EditLock.laterUnknown`, `LeaveModel.also/note`, the new `YouSettings`
  words, `AgentInstructions.spaceTrackersLeftOut`, `ownRecordsState`,
  `ownBlockRead`, `SocialCaches.blockEdges`/`unliked`, `ActorSearch`'s
  `failed`/`retry`); **§20.1 (new)** test vectors.
- Coordinator naming applied: `Engagement.followsUnknown` /
  `followWaits` (`[OwnRecordsState: String]`), `RowLine`, `EditLock`,
  `RemoteSpaceReason.signedOut`, `ownBlockRead()` as the store helper
  (owner 02), 03's `localOutgoing:` and `onError:`.

Checked and found unchanged: `Discover.jsx`, `BlueskyCard.jsx`,
`share.js`, `profile/Moderation.jsx`, `moderation/ReportSheet.jsx` and
`block.js`, `settings/ReferralSheet.jsx`, `ChoiceSheet.jsx`,
`PauseSheet.jsx`, `Settings.jsx`, `Spaces.jsx` (beyond D-8 and the group
link), `you/BadgeIcon.jsx`, `useReferralInvite`, `useSupportInfo`,
`useSupportReturn`, `useSpaceSettings`, `useProfileDraft`,
`usePeopleActor`, `useFriendsDiscover`, `friendsGroups.js` (§19.1 item 22
stands), `groups.js#joinModel` (item 23 stands), GroupPage's add toast
(item 26 stands), the Badges tab's legacy catalog (item 18 stands). Web
mechanism with no port, said where it touches: `document.title`
(`useDocumentTitle`), `useRevealField`, the Replies link's new-tab
behaviour, the tabs' replace-not-push, `<wbr>` handle breaks (ported as a
line-break rule), the view transitions (mapped to native motion). Not
used by this slice's screens: `useJoinedChallenge` (Home's rail and the
check-in summary, file 11).

## Update log (2026-12-16: web 71efad6 → ddecb23)

Brought up to date with the web at `ddecb23` (Phase 8: units D-24 and
D-25, metrics D-26, private form columns P8.3, Areas P8.4 and D-27,
workouts P8.5 and P8.7 and routes P8.6, D-28; the legal pages, #168) by
reading `git diff 71efad6 ddecb23` (HEAD in this log means `ddecb23`) for this slice's screens (seven files
changed: `friends/FriendCard.jsx`, `groups/Groups.jsx`,
`groups/GroupPage.jsx`, `groups/NewChallenge.jsx`,
`challenge/Challenge.jsx`, `settings/SettingsRows.jsx`,
`settings/Spaces.jsx`), the hooks they call that changed
(`useChallengeStandings`, `useFriendsDiscover`, `useSpaceSettings`), and
the utils and services they reach (`groups.js`, `challenge.js`,
`challengeEdit.js`, `friendsFeed.js`, `friendsProfile.js`,
`friendsGroups.js`, `spacesView.js`, `youSettings.js`, `leveling.js`,
`exportData.js`, `shareText.js`, `feedItem.js`, `feedService.js`,
`challengeService.js`), with `ui/ListRow.jsx` for the compact rows and
`screens/tracker/settings/FieldsEditor.jsx` for `MEASURE_OPTIONS` and
`measureOfferWords`. Every string added was copied from the JSX or util at
HEAD; the vectors in §20.2 were computed by running that code with Node
22.23.5 (`TZ=Europe/London`; the locale named per group), the rest quoted
from `scripts/check-friends.mjs` at HEAD. Phase 8's own util specs are
cited by JS name (07 `units.js`, `figures.js`; 08 `fieldPrivacy.js`; 09
`workout.js`, `route.js`), never re-specified here.

| Section | Change | Web source at HEAD |
|---|---|---|
| Read with | D-24 to D-28, spec §6 "Workouts" and "Routes", 07, 08, 09, 12's `RouteFigureView` and area page | `docs/design/decisions.md`, `spec.md` |
| §1.1 | new files `Groups/ChallengeRow.swift` (`ChallengeRow`, `UnreadRow`, `compact`) and `Settings/UnitsSheet.swift`; the legal rows open 11's Safari sheet; the card's route is 12's view | `groups/Groups.jsx`, `settings/SettingsRows.jsx` |
| §1.3 | two runtime rules: Units (the viewer's system, templates never read a pin, compute on record numbers) and Private parts (`partsState`; broadcast surfaces print public columns and routes only) | `units.js`, `figures.js`, `trackerStore.js#usePartsState`, `feedService.js`, `feedItem.js` |
| §2.4 | the strip's and rail's figure is `Groups.standingFor` (was misnamed `FriendsGroups.`), measured in the viewer's units, nil when stopped | `friends/GroupsStrip.jsx`, `groups.js#standingFor` |
| §2.6 | chips and notes in the reader's units (a pin only for its owner), public columns only, a workout's row figure; the **Route** bullet (`cardWords.route`, `FeedCard`'s `media`, the label words) | `friends/FriendCard.jsx`, `friendsFeed.js#cardRoute`, `rowWords`, `feedService.js#routeOfRow` |
| §2.10 | Kind `A workout` after `A form`; `matchesKind` by `entryMode`; measured and workout `discoverLine` | `friendsProfile.js#DISCOVER_KINDS`, `matchesKind`, `useFriendsDiscover.js` |
| §5.5 | measured amounts in the reader's units; the workout tile (public distance, else rows in sport nouns; a swim in m or yd) | `friendsProfile.js#weekTile`, `workoutTile` |
| §6.4 | `ChallengeRow`/`UnreadRow` exported with `compact` (36 pt tile, tracker density); measured, workout and moving-time lines and values; `togetherWords` in the viewer's units; no value when stopped | `groups/Groups.jsx`, `ui/ListRow.jsx`, `groups.js` |
| §6.6 | the group board's unit is `Groups.challengeUnit(v)`; its line measured | `groups/GroupPage.jsx`, `spacesView.js#boardLine` |
| §7.3 | the `stopped` status; `standingValue` a record number through `figures.recordScale`; the view leaves out other dimensions | `challenge.js#challengeProgressFor`, `useChallengeStandings.js`, `challengeService.js` |
| §7.4 | the hero's unit `challengeUnit`, measured figures and gaps, no figure when stopped; no reason line when stopped | `challenge/Challenge.jsx` |
| §7.5 | `Joined with` in place of `Counted with` when stopped | `challenge/Challenge.jsx#CountedWith` |
| §7.6 | the stopped line (`challengeStoppedWords`, ` Join again to count with another.`), where it sits in both branches | `challenge/Challenge.jsx#StandingsBlock`, `challenge.js#challengeStoppedWords` |
| §7.7 | no main action when stopped; `ctx.partsState`; `Join again` when stopped | `challenge/Challenge.jsx` |
| §7.9 | `compatibleTrackers`' dimension, workout and private-column rules; `qualifyWords`' `measures distance`; `joinSentence` in the viewer's unit; a copy keeps `dimension`, `entryMode`, `sport` | `challenge.js#compatibleTrackers`, `groups.js` |
| §7.10 | the invite post's unit in the composer's units | `shareText.js#challengeInvitePayload` |
| §7.11 | measured targets in the viewer's unit, an untouched one writes nothing; moving time in hours; workout counts | `challengeEdit.js#targetField`, `targetToStored`, `editFields` |
| §8.2 | `dimension` in the draft; `metricOf`, `metricTarget`, `goalForWin` measured and workout | `groups.js#emptyDraft`, `metricOf`, `metricTarget`, `goalForWin` |
| §8.4 | `sourceWords` (workout kind, measured and workout units); Measures, the hidden Unit and How precise, the `Measure as …` offer; win options and target unit | `groups/NewChallenge.jsx#sourceWords`, `WhatStep`, `RulesStep` |
| §10.2, §10.3 | `groupNames`; the XP rows `Areas` and `Groups you named` (`each`) | `leveling.js#deriveStats`, `computeXp`, `youSettings.js#xpRows` |
| §11.2–§11.4 | the `units` row; `Privacy policy`, `Terms of use`, `Contact` (Settings only, 11's `openLegal`, left out without a URL); units among the sheet rows | `settings/SettingsRows.jsx#useRows`, `constants/legal.js` |
| §12.6 | the Units sheet (its own view: the device default selected until chosen, a tap on it is a choice) | `settings/SettingsRows.jsx#UnitsSheet`, `youSettings.js#unitsChoices`, `units.js#defaultSystem` |
| §12.9 | `areas` in the words; the parts' note and the download held while `loading`; `entryParts`, `folderParts` in the file | `settings/SettingsRows.jsx`, `exportData.js#accountPartsHold`, `accountExportNote`, `exportDocument` |
| §16.2, §16.3 | `personal.forms` and the words counting columns and routes; the forms list (`Columns only you can open`, `Columns and routes only you can open`) | `useSpaceSettings.js`, `settings/Spaces.jsx#FormColumns`, `spacesView.js#formsWithPrivateColumns`, `personalWords` |
| §19.1, §19.2 | item 27 (Discover's `3 entries a week` for a workout); question 12, I-80 | `friendsProfile.js#discoverLine` |
| §20 | the table's new members (see the rows); **§20.2 (new)** test vectors | the utils above |

**Checked and unchanged.** `Discover.jsx`, `Profile.jsx`,
`PublicTiles.jsx`, `Activity.jsx`, `FeedThread.jsx`,
`GroupsStrip.jsx` (its figure changed only through `standingFor`),
`notifications/Notifications.jsx`, `leaderboard/Leaderboard.jsx`,
`you/You.jsx`, `you/EditProfile.jsx`, `achievements/Achievements.jsx`,
`settings/AgentSheet.jsx` (what the instructions say about private columns
and a workout's sport is 05's `AgentInstructions`), `settings/Invites.jsx`,
`settings/Blocked.jsx`, `ChoiceSheet.jsx`, `PauseSheet.jsx`,
`moderation/*`, `groups/NewGroup.jsx`, `challenge/JoinSheet.jsx`,
`InviteSheet.jsx`, `Notes.jsx`; the notification, leaderboard, level,
referral and support hooks. `friendsGroups.js#challengeFigure` is
measured now and still unused by any screen (§2.4's rail reads
`standingFor`); §19.1 items 18, 21, 22, 23, 25 and 26 re-checked and
still open.

**Not verified.** No Swift was compiled and no screen was shot. The
measured, workout and stopped states were read from the code and the
vectors, not seen in the harness (`--variant metrics`, `workouts`,
`routes`, `private-fields`, `--units imperial`). The `en-US` vectors'
dates (`October 1`) are Node's default locale, not a claim about the
port's formatting (§19.2 item 4).

**Verification (adversarial), 2026-12-16.** Every in-scope web file was
diffed `71efad6..ddecb23` (seven screens and three hooks changed, as
listed above; the other files named as unchanged are unchanged), and about
80 concrete claims were re-checked against `ddecb23` (not today's HEAD,
a WIP snapshot whose `SettingsRows.jsx` App Store line, `useSupportInfo`
`sources` and `legal.js` date are not web main and are rightly not
described here): every row of §20.2's groups A to D re-run with Node 22,
`TZ=Europe/London`, en-US or en-GB as each group says, all matching;
`check-friends.mjs`' chip, note, route-label and route-colour cases; the
group board's line and rows (`361 km together`, `260.50` / `161.87`);
`MEASURE_OPTIONS`' order, `IMPERIAL_REGIONS`, `SHOWN = 5`, the measure
handler, `compatibleTrackers`' workout and private-column branches, the
stopped page's branches in `Challenge.jsx`, and the new files' basenames
against 00 and the other specs. Corrections made in place:
- §1.3, §12.6: the device default is 07's C-158
  (`Units.deviceSystem(locale:)`), not a ruling of 13's, and Swift has no
  units registry (07's C-156): figures take `viewer:` from 02's
  `TrackerStore.unitsViewer`; `unitsOf` is 05's `unitsOf(_:locale:)`.
- §5.5: `TrackerPage.workoutWeek` is 05's (12 draws the head), not 12's.
- §7.3: there is no `Challenge.progressFor`; it is 06's
  `challengeProgressFor` (Swift `Challenge.progress(_:tracker:entries:now:engine:)`).
- §7.3: `sql/025` also leaves out a free-text tracker on a measured
  challenge and the reverse (`IS NOT DISTINCT FROM`).
- §6.4, §7.4: measured figures print at the unit's places (km and mi at
  2; a workout's distance column drops trailing zeros, `47.6`), not the
  target's.
- §7.6: the rows' unit is `challengeUnit(v)` and measured values are in
  the viewer's unit; a stop hides the standings failure line only, the
  people-count line still applies.
- §7.9: a workout still counts for a plain form's challenge, and a column
  off your profile still counts (only a private one stops it).
- §8.4: `Something else` clears the target too; the options and the offer
  words spelled from 07's `DIMENSION_ORDER` and labels (`Measure as
  weight` for mass).
- §2.6: a route shows only while its tracker's routes are Public now,
  your own items included; a part's route never.
- §2.8: your own item (`myFeedItems(includeUnlisted: true)`) carries only
  the row's public values and a public route, never an unlisted or private
  column.
- §11.2: the legal rows are the one exception to §11.3's no-link-trait
  rule for a row that opens a sheet; the Release checks cited exactly.
- §20.2: `gapWords`' inputs stated; the Swift `viewer:` form named.
- This log: "HEAD" pinned to `ddecb23`; "For 00 and the README" below
  updated (C-207 withdrawn; the dependencies, all now named by their
  owners).
Still unverified: no Swift compiled, no screen shot, and the measured,
workout and stopped states not seen in the harness; the en-US dates are
Node's default locale; 12's `UnreadRow(compact: true)` shorthand against
the init this file gives; `personalWords`' older `forms` parameter
(`Private columns of 1 form`), which no screen here uses (06's); and
C-158's one difference from the web (a region extension, `rg`),
which no vector here exercises.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read `git diff ddecb23 2ac5180` for this slice (P9.1, D-29: several
accounts on one device; `SettingsRows.jsx` gained the `accounts` row,
`SignOut.jsx` and `youSettings.js#signOutMessage` the carry-on) and this
branch's S0.7 web side (`SettingsRows.jsx`' `appStoreOnly` and
`supportActions`, `useSupportInfo`'s `sources`, `supporterService.js`,
`backend/api/stripe/status.js`), with `utils/accounts.js`, `useAuth.js`,
`screens/accounts/*` and `notificationStore.js` for what an account
change means here. 03 §2.2a and §3.4, 05 §2.31.4, 11 §2.1, §2.8, §7.4,
§11.1 and §11.3 (C-196, C-197), 24 §6.6 to §8.3 and §11.3, and
25 §3.5 as they stand at this reconcile. Vectors (§20.3) re-run with Node
22.23.5; `check-you` (62), `check-shell` (870), `check-referrals` (21),
`check-social-models` (434) and `check-friends` (77) pass; TrackerKit's
`SpaceURITests` (8, `sameRepo` among them) pass with Swift 6.4.1.

| Section | Change | Web source at HEAD |
|---|---|---|
| Header, Read with | `2ac5180` and D-29, spec §6 "Sign in and accounts" and §10.32, 03 §2.2a, 11 §11.3; the Accounts row's sheet is 11's | `docs/design/decisions.md`, `spec.md` |
| §1.3 | Session caches clear on an account change too; new **An account change** rule: view models rebuilt (Home, or the sign-in's return address), `SocialCaches` and `AppViewTrust` reset, `NotificationStore` per DID with `items` dropped, the per-DID device keys kept, `SupportModel` per 24 §6.7, overlays closed and the report sheet's kept draft with them | `hooks/useAuth.js`, `state/notificationStore.js#initNotifications`, `moderation/ReportSheet.jsx` |
| §4.2 | an answer for an account switched away from is dropped too | `state/notificationStore.js#refreshNotifications` |
| §7.9 | the Health consent box only where a board reads stored entries (25 C-234) | 25 §3.5 |
| §8.5 | step 3 binds on `Groups.bindsAsIs` alone; the web's `sameRepo(tracker.uri, challenge.uri)` is always true (build report: TrackerKit's `SpaceURI.sameRepo` compares two space URIs) | `groups/NewChallenge.jsx`, `utils/spaceUri.js#sameRepo` |
| §11.2 | the `accounts` row: `accountsRowValue` over the accounts signed in here, not held for the first load, opens 11's `.accounts` overlay; the `support` row's Shown, web and iOS (24 §8.1) | `settings/SettingsRows.jsx`, `utils/accounts.js` |
| §11.3 | `accounts` opens a sheet (11's) | `settings/SettingsRows.jsx` |
| §12.7 | the reading's `sources` and the backend's `appStoreConfigured`; `appStoreOnly`'s note and `supportActions`; `startCheckout` posts `{ plan, session_token }`; the iOS paragraph now points at 24 §8 (24 §11.3), keeping C-93's row for existing supporters until StoreKit is attached | `settings/SettingsRows.jsx`, `hooks/useSupportInfo.js`, `services/supporterService.js`, `backend/api/stripe/status.js` |
| §12.8 | the web's return kept (only a success re-reads), "On iOS" none (24 §11.3) | `hooks/useSupportReturn.js` |
| §12.10 | `signOutMessage(pending, hasDevice, next)`, who `next` is, the confirm shown for the carry-on alone; `logout()` → `{ ok, reason?, next }`, carrying on in process to Home, else the landing; this account's device settings and reminders go either way, the next account's are planned (11 §7.4); the clock toast and its 60 s window | `settings/SignOut.jsx`, `utils/youSettings.js`, `hooks/useAuth.js#signOutEverywhere`, `state/trackerStore.js#resetTrackers` |
| §13.2 | the public supporters read is a view since `sql/027` | `services/supporterService.js#readSupporterSet` |
| §18 | each native addition acts as the account you're in (21 §3.5, C-222) | `hooks/useAuth.js` |
| §20 | `YouSettings.signOutMessage`'s `next`; `SettingsRowsModel`'s `accounts`; `NotificationStore` per DID; `SupportStatus` names 24's `SupportSheetModel`, `recheckAfterPurchase` (00 §5) and `sources` | as above |
| §20.3 | new: groups F (sign out), G (the row value, the carry-on, `nextAccountAfter`), H (the web's support sheet); F and G's suites named, H has none | `utils/youSettings.js`, `utils/accounts.js`, `settings/SettingsRows.jsx` |

Not changed: 13 draws no part of the Accounts sheet (11 §11.3 draws it,
from `screens/accounts/*`; 03 §1.24 ports `accounts.js` and 11
`signInIdentity.js`, C-196); the legal pages are not quoted here
(the rows open the web's own pages, C-194), so their App Store lines
and `POLICY_DATE` change nothing in this file; §14.2's and §16.3's
Atmosphere wording was already `2ac5180`'s (#173 edited them); #172 (the
launch reveal) touches nothing here. Still unverified: no Swift of this
file's compiled and no screen shot.

### For 00 and the README

- **New files** (app target, owner 13): `Tracker/Screens/Groups/ChallengeRow.swift`
  (`ChallengeRow`, `UnreadRow`, each with `compact:`; also used by 12's
  area page, whose spec already calls them by these names);
  `Tracker/Screens/Settings/UnitsSheet.swift` (`UnitsSheet`). Both basenames
  are new to the tree. No renames.
- **Cross-spec dependencies this update adds** (carried by their owners,
  not by 13): 10's `ListRow(density: .tracker)` and `RowIcon(size: 36)`,
  and `FeedCard`'s `media` slot (the web's `ui/ListRow.jsx` and `FeedCard`
  at `ddecb23`); 12's `RouteFigureView` (the web's
  `screens/shared/RouteFigure.jsx`), `MEASURE_OPTIONS` and
  `measureOfferWords` (the web's `settings/FieldsEditor.jsx`; in Swift over
  07's `MeasureDimension.pickerOrder` and `label`); 11's `openLegal(_:)` and
  `LegalPage.url(_:)`; 02's `setUnits(_:)`, `unitsViewer` (the computed
  viewer every figure call here takes as `viewer:`, 07's C-156) and
  `partsState`; 05's `ExportData.accountPartsHold`, `accountExportNote`,
  `exportDocument` and `YouSettings.unitsOf(_:locale:)`, `unitsWord`,
  `unitsChoices`; 06's `Groups.challengeUnit`, `challengeMeasured`,
  `metricTarget`, `Challenge.challengeStoppedWords` (Swift
  `stoppedWords(_:trackerName:)`) and `challengeProgressFor` (Swift
  `progress(_:tracker:entries:now:engine:)`),
  `SpacesView.formsWithPrivateColumns`, `FriendsFeed.cardRoute`,
  `FeedItem.myFeedItems` (public values and a public route only); 04's
  `Leveling` `groupNames` split; 07's `Units.deviceSystem(locale:)`
  (C-158). At verification (2026-12-16) every one of these is named
  in its owner's spec.
- **Proposed ruling C-206**: the Settings page's `Privacy policy`,
  `Terms of use` and `Contact` rows open 11's `openLegal(_:)` (the Safari
  sheet of C-194), drawn as rows with the link trait and a chevron,
  Settings only (not You), each left out when its `LegalPage` URL is nil;
  iOS draws no legal page.
- **C-207 withdrawn**: the device's default unit system is 07's
  C-158 (`Units.deviceSystem(locale:)`, the Region against
  `IMPERIAL_REGIONS`, never `Locale.measurementSystem`); 13 proposes no
  ruling of its own for it.
- **Owner question I-80** (§19.2 item 12): a workout's count goal in
  Discover reads `A workout · 3 entries a week` (default, the web's) or
  the sport's nouns `A workout · 3 runs a week`.
- **Build plan**: the Units row and sheet after 07's `figures`/`units` and
  02's `setUnits` and `unitsViewer`; the stopped challenge (§7.6) after 08's
  `challengeCountProblem` and 06's `challengeProgressFor`; the card's route
  after 12's `RouteFigureView` and 09's `route.js`; the compact rows before
  12's area page; Your data's parts hold after 05's `accountPartsHold`.

Added by the reconcile:

- **New files**: none. The Accounts sheet's files
  (`Tracker/Screens/Accounts/`) are 11's (11 §11.3); 13 only opens it.
- **Renames**: none new. §20's `SupportStatus` row now uses 00 §5's
  `recheckAfterPurchase` (was `recheckAfterCheckout`).
- **Pitfall for §6.4**: a web check that hands two URI strings to
  `sameRepo` (which compares their `.space` fields) is always true; port
  what it means (`SpaceURI.sameRepo(SpaceURI.spaceOf(a), SpaceURI.spaceOf(b))`)
  or drop it where another check already holds (13 §8.5 drops it), never
  the call as written.
- **C-new and I-new**: none new or changed (C-206 and I-80
  stand; C-207 stays withdrawn). Applied from other specs: 11's
  C-196 (owners 03, 11, 13: 13 keeps the Accounts row and Sign
  out's carry-on line and points at 11 §11.3), C-197 and 02's
  C-127 (§1.3's account change, §12.10's reminders), 21's
  C-222 (§18) and 25's C-234 (owners 13, 25: §7.9). No
  conflict.
- **Dependencies this adds** (carried by their owners, each already named
  in its owner's spec at this reconcile): 03's `AuthSession.accounts`,
  `SignOutResult.next` (§3.4) and `AccountList`'s `accountsRowValue`,
  `carryOnWords`, `accountLabel` and `nextAccountAfter` (§1.24, tested in
  §5.2a's `AccountListTests`); 05's `YouSettings.signOutMessage(_:_:hasHealth:next:)`
  (§2.31.4, `next: AccountEntry?`; `hasHealth` 25's, C-236); 11's `openAccounts()`, the
  `.accounts` overlay (§2.8) and the Accounts sheet (§11.3), §2.1's
  start-over on an account change and §7.4's reminders; 24 §6.7's
  account-change rule for `SupportModel`.
- **Build plan**: the `accounts` row after 03's `AuthSession` accounts and
  11's `.accounts` overlay and sheet; §12.10's carry-on after 03's
  `SignOutResult.next` and 05's `signOutMessage(_:_:hasHealth:next:)`;
  §1.3's account-change resets with 03's
  `SignOutCoordinator.switchStores(to:)` (02's `StoreSignOut`,
  C-127) and their rows of 02's account-change hub (C-129).

**Update (2026-12-17, PR #174's review).** §12.7 and table H follow the
web's `supportSheetChoice` (`hooks/useSupportInfo.js`): `Manage on
Patreon` yields to `Manage your support` while a Stripe plan counts and
Stripe is on (a supporter through both, Patreon newest, could not cancel
the Stripe plan from the sheet before), and `Manage your support` shows
only while a Stripe plan counts (a Patreon supporter with no Patreon link
now has nothing to press, where the portal answered 404). Table H gains
six rows. iOS is unaffected: 24 §8 draws its own sheet.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Brought up to the web at `7ad3c23` (main) by reading `git diff 2ac5180
9c1794f` (#177, P9.2 and P9.3, D-30) and `git diff 3ecea517 7ad3c23e`
(#176, P10, D-31, and the scroll edges) for this slice. Seven screen files
changed: `challenge/Challenge.jsx` (in both), `friends/GroupsStrip.jsx`,
`groups/Groups.jsx`, `groups/NewChallenge.jsx`, `moderation/ReportSheet.jsx`
(and its CSS), `you/EditProfile.jsx`; with `utils/challenge.js`,
`challengeView.js`, `groups.js` (#177) and `hooks/useAuth.js` (#176) where
they reach these screens. Every string is copied from the JSX at
`7ad3c23`; the vectors are bench literals.

| Section | Change | Rests on |
|---|---|---|
| Header | Update (2026-12-17, web `7ad3c23`): the file follows `7ad3c23`; a paragraph naming where #177 and #176 reach these screens | `git diff 2ac5180 9c1794f`, `git diff 3ecea517 7ad3c23e` |
| §2.4 | Update (2026-12-17, web `7ad3c23`): the carousel takes `.scrollEdges(.horizontal)`, each side fading 24 pt while cards are hidden there; the row's 5 pt vertical padding keeps the ring shadow inside the mask | `GroupsStrip.jsx` `useScrollEdges('x')`, `Friends.module.css` `.gcRow`; 10 §6.5 |
| §3.2 | Update (2026-12-17, web `7ad3c23`): item 4 is every sheet's body edges (`SheetScaffold`'s `.scrollEdges()`), the sheet's own fade and hairline gone; a draft holds the sheet with `.interactiveDismissDisabled(true)` alone, no overlay claim | `ReportSheet.jsx`, `ReportSheet.module.css`; 10 §9.7, §6.5; 11 §2.8; C-186 |
| §6.3 | Update (2026-12-17, web `7ad3c23`): the phone's foot is a `.scrollFoot` in `Palette.page` | `Groups.jsx`, `Groups.module.css` `.foot`; 10 §6.5 |
| §7.4 | Update (2026-12-17, web `7ad3c23`): your pace is the band's note (`SolidHero`'s `note`): joined, the tracker here, not stopped, not counting days; `ChallengeReadings.paceLine` without the target over `Groups.phaseOf`; its words and vectors; item 5's foot is a `.scrollFoot` | `Challenge.jsx` L573, L580, L582, L605, L756, L888; check-home L1159; check-social-models L805; 06 §2.25, §3.6, §5.15; 04 §2.21.10; 10 §9.6, §6.5 |
| §7.5 | Update (2026-12-17, web `7ad3c23`): the iPad band carries your pace too; its foot is not sticky, so no `.scrollFoot` | `Challenge.module.css` `.deskFoot` |
| §7.7 | Update (2026-12-17, web `7ad3c23`): the foot's placement: a `.scrollFoot` on a phone, after the band on iPad; no hint | `Challenge.jsx#Foot`, `.stickyFoot` |
| §7.7 | Update (2026-12-17, web `7ad3c23`): the main action's `library` kind (Books and Films): `Add a book: Books`, `Log a film: Films`; a press opens 14's library sheet, where the web falls through to the refusing log sheet | `trackerPage.js#mainAction`, `groups.js#actionWords`, `Challenge.jsx#Foot`, `TrackerFoot.jsx` L76; `1113w/challengefoot.mjs` |
| §8.3 | Update (2026-12-17, web `7ad3c23`): the steps' foot is `.scrollFoot(hint: step)`, `Palette.page` with the hairline on a phone, `Palette.canvas` without it on iPad; the hint flashes the scroll indicators, no arrow | `NewChallenge.jsx` `<ScrollFoot hint={step}>`, `NewChallenge.module.css` `.foot`; 10 §6.5 |
| §8.6 | Update (2026-12-17, web `7ad3c23`): the done state's foot is a `.scrollFoot` with no hint | `NewChallenge.jsx` |
| §12.10 | Update (2026-12-17, web `7ad3c23`): sign out also resets the Books and Films records read (14's `LibraryStore`) | `useAuth.js#signOutEverywhere` `resetLibraries()`; 03 §3.4; 02 |
| §15.1 | Update (2026-12-17, web `7ad3c23`): the toolbar is the web's foot; the navigation bar's edge is the system's, nothing drawn at the foot | `EditProfile.jsx`; 10 §6.5 |
| §15.2 | Update (2026-12-17, web `7ad3c23`): item 8's foot, when used, is a `.scrollFoot`: `Palette.page` on a phone, `Palette.surface` on iPad | `EditProfile.jsx`, `EditProfile.module.css` `.foot` |
| §19.1 | Update (2026-12-17, web `7ad3c23`): item 22 still open; #177 moved Home's rail, the summary's race and the page's pace to `phaseOf`, not the strip; new item 28, a Books or Films tracker's foot on a challenge | `friendsGroups.js` L58, L71; `challenge.js#compatibleTrackers`; `1113w/challengefoot.mjs` |
| §20 | Update (2026-12-17, web `7ad3c23`): `Groups.challengeFigure`, `challengeProgressFor`'s own-goal rule and `paceLine`'s `withTarget` named; `ChallengeReadings` is used by the challenge page | `groups.js`, `challenge.js`, `challengeView.js`; 06 |
| §3.2 | Reconcile (2026-12-17, web `7ad3c23`): not set up, the head's × stays beside the foot's `Close`, both named `Close` and both closing the sheet; the foot's `Close` carries `.keyboardShortcut(.cancelAction)`, the × not (10 §9.7's foot `Close` rule) | `ReportSheet.jsx` L217-L228 (`footer` `Close`), `Sheet.jsx` L114 `showClose = true` and L348 `ResponsiveSheet` passing every prop to `Modal`; 10 §9.7 |
| §7.4, For 00 and the README | Reconcile (2026-12-17, web `7ad3c23`): the pace's lifecycle is `ChallengeLifecycle(Groups.phaseOf(v, now: now, cal: cal))`, 06 §3.7's initializer (case for case, never failing); no `rawValue` lookup, no force unwrap, and nothing left for 06 to give | `Challenge.jsx` L582, L756; 06 §3.6, §3.7 (fact 5); 11 §3.8 |
| §3.2 | Critic (2026-12-18): item 4's parenthesis cites 10 §9.7 and §6.5 alone; the sheet's own fade and hairline, which #176 replaced with every sheet's body edges, are told only in this log (the §3.2 Update row above) | `ReportSheet.jsx` at `7ad3c23` (no `useHiddenParts`; its comment "every sheet's scroll edges (ui/Sheet.jsx, base.css)"), `git diff 3ecea517 7ad3c23e -- src/screens/moderation/`; 10 §9.7, §6.5 |
| For 00 and the README | Critic (2026-12-18): the dependency is 11 §1.2's `OverlayCenter.openLibrarySheet(_:uri:film:)`, the mover 11 §1.2 and 00 §3.14 declare (`_ trackerUri: String, uri: String? = nil, film: FilmWork? = nil`); §7.7 calls it with the tracker's URI alone | 11 §1.2, §2.8; 00 §3.14; 12 §1.2; `overlays.js#openLibrarySheet(trackerUri, { uri, film })` at `7ad3c23` |

Verified with Node 22 (`/opt/node22/bin/node`), `TZ=Europe/London`, en-US:
`check-social-models` 470 checks passed and `check-home` 60 passed, 0
failed; scratch `1113w/challengefoot.mjs` (node, the same zone) gives
§7.7's and §19.1 item 28's words. Not changed: the Friends feed, profiles,
Discover and You draw no Books or Films surface of their own (`friendsProfile.js`, `friendsFeed.js`
and `feedItem.js` are unchanged by #176; a Books tracker's glyph is 10's
and 05's `trackerGlyph`); New group's foot is not a `ScrollFoot` at
`7ad3c23`. Still unverified: no Swift of this file compiled and no screen
shot.

The reconcile (scratch `reconcile/f13/`) applied the two items other
specs sent here: 10's foot `Close` rule on the report sheet's not-set-up
state (§3.2) and 06 §3.7's `ChallengeLifecycle(_:)` for the page's pace
(§7.4 and the dependencies below). Both were checked against the JSX at
`7ad3c23` and the spec they came from.

### For 00 and the README

- **New files**: none. **New suites**: none (the pace's vectors are 06's
  `ChallengeReadings` and 04's `GoalPace` suites; the scroll edges are
  10's).
- **Renames**: none.
- **Rulings and owner questions**: none new. C-186 already covers the
  report sheet (§3.2 now follows it: no overlay claim). §7.7's `library`
  case departs from the web where the web is broken (§19.1 item 28, a web
  fault for the owner); the port does what the tracker's own foot does.
- **Dependencies this adds** (carried by their owners): 10 §6.5's
  `.scrollFoot(background:endPadding:hint:_:)` and `.scrollEdges(_:)`, and
  10 §9.6's `SolidHero` `note`; 11 §1.2's `OverlayCenter.openLibrarySheet(_:uri:film:)`
  (§7.7 calls it with the tracker's URI alone) and 14's library sheet
  (§7.7); 06's `ChallengeReadings.paceLine(_:status:lifecycle:now:withTarget:cal:locale:viewer:)`
  and `Groups.phaseOf(_:now:cal:)`, with 06 §3.7's
  `ChallengeLifecycle.init(_ phase: Groups.Phase)`: the page passes
  `ChallengeLifecycle(Groups.phaseOf(v, now: now, cal: cal))` where
  `paceLine` takes a lifecycle (§7.4), as 11 §3.8's Home card does.
- **Build plan**: the challenge page's pace after 06's `paceLine` and 04's
  `GoalPace.challengePaceWords`; the foots' `.scrollFoot` after 10 §6.5.
- **The reconcile (f13)**: no new file, suite, ruling, owner question or
  build-plan item. §3.2 follows 10 §9.7 and §7.4 calls 06 §3.7's
  initializer, both already in their owners' specs.
- **The critic (x13)**: no new file, suite, ruling, owner question or
  build-plan item, and no markers. §3.2's item 4 states the behaviour
  alone, and the dependency names the mover as 11 §1.2 declares it.

### Merge (2026-12-18: main d56a583, #179's GPX scanner)

Main moved from `7ad3c23` to `d56a583` with #179: `routeParse.js`'s GPX
tokenizer became a linear scanner (with a TEST-ONLY `gpxTokensForTest`),
`check-routes.mjs` gained two groups, and `data-map.md` §4.10's routes row
names the new export; 09 alone cites those parts (00's Web baseline). None
of this spec's web files changed, so nothing in it changes but the front
matter, which now names main (`git diff 7ad3c23e d56a5833`).

## Update log (2026-12-25: as built)

Built (README A5.11 to A5.17, K2.8, K2.9, K3.6, K3.8). Corrected in place:
§1.3, §8's `setEntryVisibility`, §9.1's link rule, §11.2, §15.2 item 4, §18. The
rest, where this spec and the files differ:

| Section | As built |
|---|---|
| §1.2 | a public challenge opened cold has no bar on an iPad, as on the web |
| §1.3 | `SocialCaches` is a class; what strangers' records can hold is capped (C-240) |
| §3 | a report's draft outlives the app being stopped behind the sign-in; it goes once sent, closed, or the account changes |
| §7, §14 | `FriendsGroupsModel` and `SpaceSettingsModel` are TrackerKit's (`Store/Social/`) |
| §10 | the badge someone wears is drawn with `BadgeIcon` (the web's too since) |
| §11.4 | no Check for a new version; Acknowledgements follows the version line |
| §12.1 | VoiceOver starts on the sheet's title, as in every sheet |
| §17 | blocking and unblocking queue their write and can't fail there, so the two "Couldn’t …" toasts have nothing to say them |
| §19.1 item 23 | mended here: a nameless check-in reads "Add it to a check-in" (`JoinCheckin.name` is optional) |
| §20 | `SettingsRows` names what a row opens by `SettingsRows.Opens`; `ThreadGate.edgeKey` is nil where the web's is `""`; `SupportStatus` is part of 24's `SupportModel` |

Small headings are Gabarito (C-245).

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: §1.3 and §5.1 (a handle whose lookup got no
answer says so, never "not found"), §6.6, §6.7 and §8.5 (who went in; a group that
stopped part way), §7.6 (`Groups.boardRows`, C-252), §8.4 (a target in whole
things), §19.1 items 18, 23, 26 and 28. Someone you blocked stays blocked on
every page while your own list is out, by the AppView's row (C-251). The rows
above that name `usePeopleActor` or `groupBoardRows` are the record of what
was read then: `useResolvedActor` and `groups.js#boardRows` took their place. The
second round: §2.4 (the strip's days are Groups' days), §19.1 items 22 and 23,
the leaderboard's row without the emoji nothing drew, and a private group made
after its flow was left, which opens nothing (`AppRouter.pageHere()`, 00
C-269); a deleted challenge's or group's page puts Groups in its place
(C-270); and Edit profile says when your Bluesky profile didn't load (§15).

## Update log (2026-12-26: Delete account)

00 I-110 settled, C-258. Here: the row `Delete account` (§11.2) and its page
(§12.12). Suites: `AccountDeletionTests`, `DeleteAccountTests` and, in the
simulator, `DeleteAccountUITests`. The bodies were read at the largest text; no
real VoiceOver has been heard on them.

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2. Here: `ConfirmSheet`'s 0.6 s (§1.4, 00 C-275), figures in
the reader's signs (00 C-274), Sign out, whose second press on "Sign out again
to discard it." counts after the same 0.6 s (03 §3.4), and `fmtDate`,
`windowText`, `whenText` and `challengeWindow`, which are gone (06 §2.25).

## Update log (2026-12-26: keeping a file)

§12.9 and §12.11: the app presents the system's picker itself and removes the
file it wrote for it; `.fileExporter` left the account's in the temporary folder.
Suites: `FileSaverTests` and, in the simulator,
`SettingsTests.testDownloadAsksWhereToKeepTheFile`.

## Update log (2026-12-28: your Bluesky follows and blocks)

`27-bluesky-graph.md` §4.2 to §4.4 is the spec (00 C-284). Here: §2.11 (no "You
follow them on Bluesky" while they count here), §5.3 (Unblock's toast), §5.7 and
§5.8 (Following, pressed or swiped, says when Bluesky still has the follow),
§11.2 (the row after Blocked accounts, on the Settings page alone), §12 (its
sheet), §17 (the list, the line under it, Unblock's words), and Unblock on a
check-in's page. Someone else's tracker (12 §9) says it too. What such a block does
in a group is 27 §4.5. Written without Xcode, and run in it the same day.

## Update log (2026-12-27: spaces in the live form)

00 C-290. Here: someone in a group they didn't make sees who else is in it
(§6.6, from the list the group publishes; a preview's `-spaces member`
and `member-closed` draw it both ways), and Private spaces' line is
`SPACE_COPY.beta` (§16.3). C-283's words are gone with its gate (§2.4, §16.3).

## Update log (2026-12-28: Atmosphere Groups, the lists and a group's page)

00 C-294. §6.10 new. §2.4: the strip shows a group as itself. §4.3: the three rows
about a group. §6.2: a space's name, and the private lists without these groups
(§16.2 too). The screens are not here yet.

## Update log (2026-12-28: Atmosphere Groups, the sheets, New group and a challenge in one)

00 C-294. §6.10, "The sheets over it"; §6.7, which kind of group and the form for
one of its own; §8.2, §8.4 and §8.5, a challenge in a group's tracker space. The
screens are not here yet.

## Update log (2026-12-28: Atmosphere Groups, the data layer gone over again)

00 C-297. §6.10, "The sheets over it": a save writes only what was changed in the
sheet, over what another admin has written since. The models' own API is as it was.

## Update log (2026-12-28: Atmosphere Groups, a group's page)

00 C-298. Here: §1.1, §1.2 (a group's address), §3.1, §6.10's "What is drawn".
Asking to join and the questions are drawn too; the sheets that run the group
have their files and their titles. Suites:
`DeepLinkTests`, `AppRouterTests` and, in the simulator, `GroupsUITests`.

## Update log (2026-12-28: Atmosphere Groups, the list, New group and the rest of the app)

00 C-294. Drawn: §6.10's list with Join a group and Find a group, §6.7's form for a
group of its own, §8.4's Who step for a challenge in one, and §2.4, §4.3 and §6.2
where one is met elsewhere. §2.4: the strip's sentence about a space no longer says
"private groups" over Atmosphere Groups alone. §8.2: `groupsWithoutTracking` is
gone, as the web says nothing of them. Suites: `AtGroupSpacesTests`,
`NewChallengeModelTests` and, in the simulator, `GroupsUITests`.

## Update log (2026-12-28: Atmosphere Groups, the sheets drawn)

§6.10, "What is drawn in them". 10 §9.4 and §9.7: more room in a row of
checkboxes, as the web's has since these sheets, and a wrong field's problem kept
in sight over the keyboard. README A4.3: `-groups hold|error` and `-offline <s>`.
Suites: `GroupsUITests` (`testRunningAGroup`, `testASheetThatCantBeRead` and the
sheets' two audits), `PreviewArgumentsTests`, `PreviewGroupClientTests`.

## Update log (2026-12-28: Atmosphere Groups, met by a finger)

§6.10, "Suites". New: `AtGroupsUITests`, 24 tests, and in it what `GroupsUITests`
had of these groups (`testRunningAGroup`, `testASheetThatCantBeRead` and the audits
of the page, the list, the form and the sheets). `GroupsUITests` keeps the private
groups. A sheet the preview has no name for, Join a group and a member's roles, is
opened from its page and audited like the rest. README A4.3: `-offline told`.
They found nothing wrong in the app.

## Update log (2026-12-28: Atmosphere Groups, gone over by others)

00 C-299 and C-300. §6.10: a rule says its place and where a move took it, moves from its
row's actions, and opens with a chevron like the web's; VoiceOver's place after Join,
after signing in as the group and between a sheet's pages; the rows that wait for a
connection say so; a page something else has come over says how things are now; one
group's page opened from another's starts anew; a group you left, or that put you out, is no
row of yours, whatever your host goes on listing. §6.2: a private group's row reads
its own challenge's figure again when the list is come back to. §7.7: Invite on a
challenge in a group is for a group on your own account. Suites:
`AtGroupsListModelTests`, `AtGroupPageModelTests`, `AtGroupRulesModelTests`,
`ChallengePageTests`; what
VoiceOver says and where it goes was heard in the simulator, which no suite does.

## Update log (2026-12-29: a group's rules, and their order)

§6.10. Move up, Move down and Remove stood under every rule as bare words. A rule only
opens now: `Change the order` is a page of its own, saved once, and `Remove this rule`
is in the editor, as on the web. Suites: `AtGroupRulesModelTests` and, in the
simulator, `AtGroupsUITests` (`testTheRulesOfAGroup` and the sheets' two audits); what
VoiceOver says and where it goes was heard on the iPhone.

## Update log (2026-12-29: a group's actions look like buttons)

§6.6, §6.10. `Turn down`, `Take back`, `Sign out as the group` and `Delete the group`
were bare words; they are filled, as on the web. A member's `Roles` and `Remove`, in
either kind of group, are in three dots on the row: as buttons they crowded a list of
people, two to a row. Suites: `AtGroupsUITests`, `GroupsUITests`,
`GroupPageTests`.

## Update log (2026-12-31: someone else's tracker's tile)

§2.10, §5.6, from the web's `e49254e4` (web spec §10.46). A tile on Discover and
on a profile's Trackers leads with the tracker's emoji on a chip, the dots level
with it and ending on the words' edge; the name is at a section's size; on
Discover what it tracks breaks between its phrases, and whose it is stands at the
foot over Track this too, so a row of tiles lines up. A tile is 30 taller with its
action (212 on a phone) and 54 taller signed out (160). The loading tiles and the
boot screen's profile take the new heights. Model: `TrackerTile.emoji`,
`FriendsProfile.discoverParts`, `DiscoverPage.Words.phrases` (`FriendsProfileTests`,
`DiscoverPageTests`). No ruling: the two apps draw the same.

## Update log (2026-12-31: a Discover tile says only its kind)

§2.10, §5.6, §19.1 item 27, §19.2 item 12 and §20's rows, from the web's change
of the same day (web spec §10.46; the owner: Discover should show a tracker's
type, not its description or the detail of how it is set up). A Discover tile
is its emoji, its name, what kind of tracker it is, whose it is and Track this
too: `FriendsProfile.discoverTile` (06 §2.5) in place of `trackerTile` with no
entries, which said the description, and of `discoverLine`, which said the goal.
Every tile is 202 high on a phone and 206 on an iPad, and so are the blocks that
stand for them. `DiscoverPage.Words` is gone (`DiscoverPage.byline` gives the
foot), with `PublicTile.notes` and 10 §9.9's `TileNote`, which only Discover
used. A profile's tiles are as they were. The change tables and log rows above
that name `discoverLine`, `discoverParts` or `Words.phrases` are the record of
what was read then. I-80 is closed (00 §8). No ruling: the two apps draw the
same. Suites: `FriendsProfileTests`, `DiscoverPageTests`, `TileTests`
(`aDiscoverTileSaysItsKind`).

## Update log (2026-12-31: a Discover tile's sheet)

The owner's word the same day (web spec §10.46): a press on a Discover tile
opens the rest of what it is in a sheet. §2.10 has it: the tile as a button
(item 3) and "A tile's sheet". New in the app: `Screens/Friends/
DiscoverSheet.swift`; `DiscoverSection` presents it and does what was pressed
in it once it has closed; `PublicTile` takes a `target` and a `linkLabel`,
which `PublicTilesGrid` hands to `Tile`. A profile's tile is as it was. C-306
(00 §7) is where it differs from the web's. Tests: `FriendsUITests`'
`testADiscoverTilesSheet` (the tile's name and value, the rows, Whose it is to
their profile, Track this too from the sheet, then the sheet leading to the
copy); the model's are 06's.

## Update log (2026-12-31: badges in families)

Web D-46, P21.3 and P21.4. §10.3: the choice has the furthest badge of each family, Still
to earn the next one with how far along it is, and the XP rows for what was reached.
§10.4: the looks are 05's table. `LevelingModel.earned(by:locale:)` gives 11 §5 its line.

## Update log (2027-01-01: a profile's tile opens the sheet)

The owner's word (web spec §10.46): a tile on a profile's Trackers opens the
sheet a Discover tile does. §2.10, §5.5 and §5.6 have it. In the app the
presenting and what follows a press moved out of `DiscoverSection` into
`View.discoverSheet(_:showsOwner:)` (`DiscoverSheet.swift`), which
`ProfileTrackersTab` uses too, with Whose it is left out. Signed out the sheet
opens with no foot and no line about a copy. C-306 covers both screens; no new
ruling. Tests: `ProfileTests.testATilesSheet` and a step in
`PublicPagesUITests.testAProfile`. Written on Linux: the Swift was parsed, not
built or run.

## Update log (2027-01-01: long boards, the email rows and Your week)

- §7.5's public boards: the first 200 in order, and your own place past them
  (03 §2.8.8). §7.7: Invite on a group's challenge, now the web's rule too.
- §11.2 and the new §12.6a: Email newsletter and Email notifications (D-41).
- The new §13.2a: Your week (22 §11.3).
