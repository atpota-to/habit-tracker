# 13 · Port spec: Friends, profiles, groups and challenges, notifications, moderation, achievements, You and Settings

Scope of this file (the "social-you" slice of the native port):

| Web source | What it is | iOS home |
|---|---|---|
| `src/screens/friends/*` | Friends (D11 phone, DD5 iPad), the activity page, people search, Find people, Discover, the groups strip, the Bluesky card, share helpers, "Track this too", the line a failed read leaves (`ReadFailed`), Show older's words (`useOlder`), the feed's skeleton (`FeedSkeleton`), a permalink whose handle didn't resolve (`UnresolvedLink`) | `ios/Tracker/Screens/Friends/` |
| `src/screens/profile/*` | Someone's profile (D15), their followers and following, `FollowButton`, `PublicTiles`, the block confirm (`Moderation.jsx`) | `ios/Tracker/Screens/Profile/` |
| `src/screens/groups/*` | Groups and challenges (D12), a private group's page, New group, Start something together, `PeoplePicker`, `ChallengeIcon`, a challenge row's line (`ChallengeLine`), your challenges while they can't be read (`OwnUnknown`) | `ios/Tracker/Screens/Groups/` |
| `src/screens/challenge/*` | A challenge (D13), Join (D14), Invite, the owner's Edit, Notes | `ios/Tracker/Screens/Challenge/` |
| `src/screens/leaderboard` | The XP leaderboard | `ios/Tracker/Screens/Leaderboard/` |
| `src/screens/notifications` | Notifications | `ios/Tracker/Screens/Notifications/` |
| `src/screens/moderation` | The one report sheet, report menu items, block with Undo | `ios/Tracker/Screens/Moderation/` |
| `src/screens/achievements` | Achievements | `ios/Tracker/Screens/Achievements/` |
| `src/screens/you` | You (D16), Edit profile, `BadgeIcon`, `SupporterBadge`, the failed-load card (`LoadFailed`) | `ios/Tracker/Screens/You/` |
| `src/screens/settings` | Settings and its rows (shared with You), the choice and pause sheets, Sign out, Blocked accounts, Private spaces, Invite friends, the referral sheet, Agent access (`AgentSheet`), the not-loaded note (`NotLoadedNote`) | `ios/Tracker/Screens/Settings/` |
| hooks used by these | `useOwnRecords` (`ownBlockRead`), `useUnliked`, `useYouFollows`, `useLoadRetry`, `useRetryFocus`, `useSignedOut`, `usePublicBack`, `useRecordUri` (`useRecordUriState`), `useFriendsFeed`, `useFeed`, `useFriendsAppView`, `useFriendsPull`, `useFriendsGroups`, `useFriendsOccurrences`, `useFriendsCounts`, `useFriendsDiscover`, `useFriendsBluesky`, `useThread`, `useActivityItem`, `useActorSearch`, `useProfiles`, `useSupporters`, `useFeaturedChallenge`, `useHomeChallenges`, `useChallengeBoard`, `useChallengeBlocks` (`useBlockedBy`, `unblockAccount`), `useChallengeDiscovery`, `useChallengeList`, `useChallengeNotes`, `useChallengePeople`, `useChallengeRecord`, `useChallengeStandings`, `useGroups` (`useGroupRows`, `useGroupBoard`, `useGroup`), `useGroupsChallenges`, `useSpaceLeaderboard`, `useSpaceField`, `useSpaceSettings`, `useSpaceRecord`, `useLeaderboard`, `useLeveling`, `useUserLevel`, `useUserProfile`, `usePeopleActor`, `usePeopleWeek`, `usePeopleStreak`, `useResolvedDid`, `useAvatarUrl`, `useProfileDraft`, `useReferralInvite`, `useReferralStats`, `useSupportInfo`, `useSupportReturn`, `useYouBack`, `useYouRail`, `useYouStreak`, `useSettingsTheme` | view models in the app target; the pure logic and the session caches in TrackerKit (§20) |

Read with: `docs/design/spec.md` (binding: §4 layout, §5 components, §6
screens, §7 copy, §8 accessibility, §10 known gaps), `data-map.md` §2.14
(challenges), §2.15 (social), §2.16 (preferences, profile, progress), §2.18
(referral), §2.20 (spaces), §3.1 to §3.11 (services and their dark states),
§6.9 to §6.12 and §6.15 (feature inventory), `decisions.md` (D-3, D-8, D-9,
D-10, D-12, D-16, D-17, D-20, D-22, D-23 matter most here),
`docs/ios/port/02-store.md` (every store action this file names),
`docs/ios/port/10-design-system.md` (the primitives: `FeedCard`,
`FeedRepliesView`, `Standings`, `LevelCard`, `SolidHero`/`SolidPanel`, `Tile`,
`Board`, `PrivacyNote`, `EmptyState`, `Skeleton*`, `MoreMenu`, `SheetScaffold`,
`ChoiceCard`, `Segmented`, `ListRow`, `RowIcon`, `Chip`, `Avatar`,
`ProgressBar`, `Field`, `TextArea`, `SearchField`, `Checkbox`, `StepList`,
`Card`, `Section`) and `docs/ios/port/11-screens-home-checkin.md` (§1.2
`AppRouter`, §2.4 screen chrome, §2.5 flows, §2.6 sync status, §2.8
overlays, §2.9 the Bluesky composer, §2.10 toasts and `LoadRetry`, §2.15
the signed-out public pages: `PublicShell`, `PublicBar`, `PublicBack`),
`docs/ios/port/12-screens-trackers.md` §7.10 (`MissingRecordView`,
`TryAgainButton`) and `docs/ios/port/05-utils-trackers.md` §2.5.8
(`OwnRecords.state`, `TrackerPage.remoteReadFailure`). Artboards D11, D12, D13,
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
    FeedSkeleton.swift             two card shapes while check-ins read (FeedSkeleton.jsx; shared with a profile's Check-ins)
    ReadFailedLine.swift           a read that didn't come back: the words, then Try again (ReadFailed.jsx)
    ShowOlder.swift                Show older, its failed and offline line, the count it brought (useOlder.js)
    UnresolvedLinkView.swift       a permalink whose handle didn't resolve (UnresolvedLink.jsx, over 12's MissingRecordView)
    Unliked.swift                  the likes you took back this session: `Unliked.shared` (`set`, `unlike(uri)`)
                                   over `SocialCaches.unliked`, cleared with it at sign-out (hooks/useUnliked.js)
    FriendCardView.swift           one card: FeedCard + like/replies/more + gate (FriendCard.jsx)
    FeedThreadView.swift           replies + reply field (FeedThread.jsx)
    ThreadModel.swift              port of useThread (likes, replies, the gate)
    ActivityView.swift             /activity/:did/:rkey (Activity.jsx)
    ActivityModel.swift            useActivityItem + useFriendsCounts + BlockedBy (§1.3)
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
    TrackThisToo.swift             the copy action (trackToo.js)
  Profile/
    ProfileView.swift              /profile/:actor[/:tab] (route dispatch, head, tabs, states)
    ProfileModel.swift             useUserProfile + usePeopleWeek + usePeopleStreak + useUserLevel + BlockedBy (§1.3)
    ProfileHeader.swift
    ProfileTrackersTab.swift  ProfileCheckinsTab.swift  ProfileBadgesTab.swift
    PeopleListView.swift           followers / following
    FollowButton.swift
    PublicTilesGrid.swift          PublicTiles.jsx (shared with Discover)
    ModerationController.swift     useModeration: the block confirm sheet
  Groups/
    GroupsView.swift               D12
    GroupPageView.swift            a private group
    NewGroupFlow.swift             + NewGroupModel.swift
    NewChallengeFlow.swift         + NewChallengeModel.swift, WhatStep, RulesStep, WhoStep, ChallengePreview
    PeoplePicker.swift
    ChallengeIcon.swift
    ChallengeLine.swift            a challenge row's line: the rule, then the time kept whole (ChallengeLine.jsx)
    OwnUnknownView.swift           your challenges while the store can't say (OwnUnknown.jsx), + StoreRetry
    HeardFromView.swift            a group board read in part: the members heard from, no rank, then the one line (HeardFrom.jsx)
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
                 LoadFailedCard.swift (LoadFailed.jsx), YouFollowsModel.swift (useYouFollows)
  Settings/      SettingsView.swift, SettingsRows.swift, SettingsRowsModel.swift, ChoiceSheet.swift,
                 PauseCheckinsSheet.swift, SupportSheet.swift, YourDataSheet.swift, SignOutSection.swift,
                 AgentAccessSheet.swift (AgentSheet.jsx), NotLoadedNote.swift (NotLoadedNote.jsx),
                 BlockedAccountsView.swift, PrivateSpacesView.swift, SpaceSettingsModel.swift,
                 InvitesView.swift, ReferralStatsModel.swift, ReferralSheet.swift, ReferralInviteModel.swift
```

`ReferralPromptCard` (the first-run card form of the referral question) lives
in `Settings/ReferralSheet.swift` and is used by first run (file 11 §9.2).
`SpaceLinkConfirmView` and its `StatePage` (the web's
`screens/shared/SpaceLinkConfirm.jsx`) live in `Screens/Shared/SpaceLinkConfirmView.swift`
(00 §4.3), since file 12's `RemoteTrackerView` uses them too.

### 1.2 Routes in this slice

`AppRoute` cases this file adds or fills (file 11 §1.2 owns the enum), and
the web paths they serve:

| Web path | AppRoute / FlowRoute | Tab | Default stack for a cold deep link |
|---|---|---|---|
| `/friends` (`/feed`, `/feed/*` redirect) | Friends tab root | Friends | `[]` |
| `/friends/groups` (`/challenges`, `/challenges/*` redirect) | `.groups` | Friends | `[.groups]` |
| `/friends/groups?group=<space uri>` | `.group(uri:, handoff: GroupHandoff?)` | Friends | `[.groups, .group]` |
| `/friends/groups/new` (`/challenges/new` redirect) | `FlowRoute.newChallenge(hint: NewChallengeHint)` cover | none | cover over Friends › Groups |
| `/friends/groups/new-group` | `FlowRoute.newGroup` cover | none | cover over Friends › Groups |
| `/challenge/:did/:rkey`, a challenge's `/profile/:did/to.atpota.tracker.challenge/:rkey` and `/space/…` permalink | `.challenge(uri:)` | Friends | `[.groups, .challenge]` (the web's back is "Groups and challenges") |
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
  `openNewGroup()`.
- **Back labels.** The web's `useYouBack` exists because a page under You
  (Blocked accounts, Private spaces, Invite friends, Achievements,
  Notifications) can be opened from You or from Settings and its "‹ You"
  link had to say where it really goes. A native `NavigationStack` back
  button already names the screen underneath, so `useYouBack`,
  `FromYouLink` and `FromSettingsLink` have no port; this also fixes the
  p618 finding that Notifications and Check-ins print "‹ You" when opened
  from Settings (§19).
- **Your own handle** in a profile link goes to You (`isMe` by DID or
  handle, TrackerKit `RouteParser.isMe`), except the people tabs, which stay
  `PeopleListView` so You can link to them (§13 adds that link). Signed out
  there is no `isMe`: any DID or handle is just a profile.
- **Signed out (I-3, D-22, P6.19).** `.profile` (and its tabs), `.challenge`
  and `.activity` (the kept paths and the record permalinks, never the
  `/space/…` form) are public
  pages: file 11 §2.15's `PublicShell` draws them read only, under its
  `PublicBar`, with no tab bar. Each screen's "Signed out" rows say what it
  drops (§2.8, §5.9, §7.15). Every other route in this table shows the
  sign-in at that address (`GatePhase.signedOutView`). A profile and a
  challenge are the root of a shared link (`PublicBack(parent: nil)`: on a
  phone opened cold, `What is [App name]?` to the landing); an activity
  page's parent is its owner's profile.
- **A record permalink whose handle doesn't resolve.** `RecordURIState(uri,
  status: .ready | .resolving | .missing | .offline | .failed, retry)`
  (file 12 §7.1, the port of `useRecordUriState`) hands `.challenge` and
  `.activity` a nil URI and its status; each draws `UnresolvedLinkView`
  (§1.4) rather than loading for ever.

### 1.3 Runtime concerns shared by every screen here (TrackerKit)

- **`AppViewTrust`** (port of `useFriendsAppView`; declare it
  `@MainActor @Observable public final class AppViewTrust` with `public
  static let shared`, which compiles under Swift 6 strict concurrency on
  Linux, so views read it synchronously): `configured` (a Supabase client
  exists, `!!supabase`), `live` (any AppView read this session came back
  with something: `markLive()` from every read that returns rows,
  idempotent; `live` is reported only while `configured`), and `state`:
  `.dark` (not configured: say it is coming online), `.unknown`
  (configured, nothing seen: hedge), `.live` (an empty answer is true).
  Profile and its lists add `.offline` when `SyncState.online == false` and
  not live (§5.1). An empty table **never** prints as a fact while `state
  != .live` (data-map §3.1). The web's flag is module-global and is never
  reset on sign-out; resetting it with the store is harmless (it only makes
  the next account hedge until its first non-empty read). It is the app's
  one AppView signal: file 11 §3.6 (Home's Friends, which calls it
  `useFriendsAppView`'s `live`) and §3.8 (the challenge rail) read and mark
  the same `AppViewTrust.shared`. What marks it (the web's
  `markAppViewLive()` callers): a feed page with items (Friends', Home's
  Following, Discover, a profile's week), a thread holding a like or a
  reply, another entry's like or reply count above 0, a profile count, row
  or level above 0, a public board with rows, a challenge's people count
  above 0, your own follow counts above 0, and a referral count above 0
  (or, at 0, your own level row).
- **Session caches** (`SocialCaches`; cleared on sign-out with the store
  reset). An `actor` cannot be observed by SwiftUI (its state can't be read
  synchronously from a view), so either make the caches a `@MainActor
  @Observable final class` (they are small; the reads run in `Task`s), or
  keep the data in an `actor` and publish each cache's version counter
  through a `@MainActor @Observable` mirror the views observe. Contents:
  owner→viewer follow edges (`readEdge`, an unknown edge is
  asked again next visit), other authors' check-in occurrences (§2.6),
  Bluesky follow suggestions, supporters (5 min TTL, one batched read per
  list, a failed read records nothing, never prime a `false`), user levels
  (`primeUserLevels`), handle→DID (`usePeopleActor`), people's streaks,
  remote challenge reads (`readChallenge`, with public challenges persisted
  per account, the web's `tracker-challenges-read-<did>`), group challenges
  per space, the AppView's block edges (per viewer, never a failed read),
  the likes you took back (`Unliked`), referral inviter profiles and
  answers, your posted challenge notes (`tracker-challenge-notes-<did>`, 30
  per challenge). Each cache exposes a version counter the views observe, as
  the web's `useSyncExternalStore` versions do.
- **Your own records** (`OwnRecords.state(store, online:)` → `OwnRecordsState`
  `known | wait | offline | failed`, file 05 §2.5.8; the web's
  `useOwnRecords`). The store's lists of your own social records (the
  challenges you made and joined, your follows, your blocks; for Track this
  too, your trackers) are read as the whole of them only when `.known`; an
  absence means none only then. Until then a screen waits (`.wait`: a
  shape, or a busy control), or says they didn't load (`.failed`, with Try
  again that loads the store again) or that they load once the device is
  back online (`.offline`). So it never offers Join on a challenge you are
  in, Follow to someone you follow, "No one is blocked", or a second copy
  of a tracker you already track. A record the store does hold is yours
  whatever the load did, so only an absence waits. A screen that draws its
  own card for this holds `.loadErrorCard(active:)` (file 02 §3.8) while it
  shows, so file 11's app-wide failed-load toast stands aside. The lists
  that hold records kept in spaces (your challenges and participations) ask
  with `spaces: true` (`OwnRecords.state(store, online:, spaces: true)`,
  02's `ownSpaceRecordsState`; final sweep S6): after a whole load, while a
  load merges a set of spaces the last one didn't (your groups' first
  listing, a group joined), they read `.wait` (`.offline` offline), and
  `.failed` once no load is left to merge it, so Your challenges never says
  `No challenges yet` and a challenge's page never offers Join for that
  load's length. Groups and challenges (Your challenges and the discovery
  it gates), a challenge's page (`placeUnknown`, Join, `trackerGone`) and the
  Friends strip (`useFriendsGroups`) ask this way; follows, blocks and Track
  this too don't.
- **Blocks both ways, failing closed.** `BlockSet.both(viewer:)` = the
  store's own blocks (fresh from a tap or an Unblock) ∪ the AppView's block
  edges (`feedService.loadBlockEdges(viewer, onError:)` → `BlockEdges {
  outgoing, incoming }`, read once per session per viewer; port of
  `useChallengeBlocks`): `incoming` always, and `outgoing` too while your
  own records aren't `.known` (after a failed first load the AppView's row
  of your block still counts). A failed edge read is never kept: the next
  screen, a Try again or coming back online reads again, so one hiccup
  never stands for "nobody blocked you". Every list of people, every feed,
  the board, Starting soon, the leaderboard, Discover, the picker and
  notifications drop that set. A blocked pair never sees each other.
  - AppView reads that leave blocked accounts out (the feeds, a thread,
    notes, the activity page's counts, notifications, a profile's
    check-ins and week) take `blockedDids: store.blockedDids()` and
    `localOutgoing: OwnRecords.state(store, online:) == .known` together
    (the web's `ownBlockRead()`), never a hard-coded `true`; a failed block
    read fails that read (`onError`), so it shows as failed rather than
    showing someone it couldn't check (file 03 §2.8.7).
  - **`BlockedBy`** (port of `useBlockedBy(viewer, owner)`): one account's
    side of the same edges, `{ known, blocked, iBlocked, failed, busy,
    retry }`. `known` is false until the read answers, and stays false
    after a failure (with `failed`); `blocked` is "they blocked you";
    `iBlocked` is the AppView's row of you blocking them, which a screen
    counts only while your own records aren't `.known`; `busy` while a read
    runs (a Try again keeps the failure on screen until it answers). With no
    viewer (signed out), yourself or no owner it is `known` at once and
    false. Dark (no AppView) it is known and false.
  - **Unblock from a blocked state** (`unblockAccount(viewer, did)`):
    `unblockUser(did)` through the store, and drop that DID from the cached
    `outgoing` for the session (it stays in the AppView until the consumer
    indexes the delete), so the unblock counts at once whichever half said
    it.
- **A read that failed** (`ReadFailedLine`, §1.4) is said where its content
  would be, never as "nobody" or "nothing yet", and every such read is read
  again by itself when `SyncState.online` turns true after a failure.
- **Naming people.** TrackerKit `PersonWords.person(_:)` (moderation's
  `personWords`: the name unless it is empty, starts with `@` or is
  `Someone`, else `@handle` (a leading `@` stripped first), else `this
  account`; file 06 declares it as `Moderation.personWords(_:)`) for menus,
  confirms and toasts; cards and rows use the display name, else
  `@handle`, else `Someone` / `An account` as each section says.
- **Online.** `SyncState.online` (file 11 §2.6). NET actions are disabled
  offline **with a line saying why** (architecture rule 8); prefer
  `.accessibilityHint` plus a visible line over a bare disabled control.
  Where the web keeps the control in reach and says why (a line beside it,
  or a toast on a press: the band's Share, the invite sheet's primary, the
  done step's share, a held Follow, a held Track this too), do the same:
  not `.disabled`, which would swallow the press.
- **Now.** A minute clock (`MinuteClock`, the port of `useMinute`) drives
  "13 days left", "Yesterday 20:12", phase changes at midnight.
- **Signed out** (`auth.signedOut`, file 11 §2.15; the web's `useSignedOut`).
  The public pages of this slice (a profile and its people tabs, a
  challenge, an activity page) read what is already public with no viewer
  DID and draw no control that writes. Behind them the store refuses every
  mutation with no account, silently and before any optimistic change (file
  02 §1.3), `OverlayCenter` refuses compose, log and report, `ReportItems`
  returns nil, and engagement with no viewer is never allowed (file 06
  `canEngage`), so no Like, reply field or line about who may respond.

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
| `ReadFailedLine(words:, offline:, onRetry:, busy:, align:)` | `friends/ReadFailed.jsx` | the thread, notes, standings, the feed and notifications over earlier ones, the strip, a challenge's place, Find people |
| `ShowOlder(failed:, needsNet:, busy:, onLoad:)` + the count it brought | `Friends.jsx`'s foot, `friends/useOlder.js` | Friends' feed, a profile's Check-ins |
| `FeedSkeleton(label:)` | `friends/FeedSkeleton.jsx` | Friends' feed, a profile's Check-ins |
| `UnresolvedLinkView(status:, retry:, what:, action:)` | `friends/UnresolvedLink.jsx` | the activity page, a challenge |
| `OwnUnknownView(own:, label:)` and `StoreRetry` | `groups/OwnUnknown.jsx` (`useStoreRetry`) | the strip, the rail card, Groups' Your challenges, the challenge's foot |
| `LoadFailedCard(again:)` | `you/LoadFailed.jsx` | You, Achievements |
| `NotLoadedNote(what:, again:)` | `settings/NotLoadedNote.jsx` | Your data, Agent access |
| `MissingRecordView`, `TryAgainButton` (file 12 §7.10; reused, not redefined) | `shared/MissingRecord.jsx` | the activity page, `UnresolvedLinkView` |
| `HeardFromView(rows:, unit:, compact:, label:, color:, onRetry:, busy:, line:)` | `groups/HeardFrom.jsx` | a group's page (each partial board), a challenge's Standings |
| `SpaceLinkConfirmView(name:, uri:, back:, onOpen:)` and `StatePage(name:, title:, kicker:, back:, announce:)` (`Screens/Shared/`) | `shared/SpaceLinkConfirm.jsx` | a group's page (its one-state pages and the ask), the activity page, a challenge, file 12's `RemoteTrackerView` |

**`ReadFailedLine`** (port of `ReadFailed.jsx`): one line where the content
would be, ink with the 16 pt alert icon (never red, spec 10.5), the words,
then a `text` sm `Try again` (busy `Loading again`) while online, in ink like
the words whatever style the caller gives the line (a group page's `dim`
lines; file 10 §9.6). Offline
Try again could only fail, so it isn't offered, and `offline` (when given)
replaces the words, with the offline icon. A polite status whose words
arrive about 60 ms after it appears, so VoiceOver hears it once. A Try
again that brings the content back takes the line away: VoiceOver focus
then goes to the screen's title (the web's `useRetryFocus` sends it to
`<main>`), never to nothing.

**`ShowOlder`** (port of Show older's foot in `Friends.jsx` and a profile's
Check-ins, and `useOlder`): a status line above the button, empty until a
page fails: online and the last older page didn't come back → the alert
icon and `Couldn’t load older check-ins.`, and the button reads `Try
again`; offline while the next page needs the network → the offline icon
and `Older check-ins need a connection.`, and the button stays in reach (a
hint carrying that line, not `.disabled`) and does nothing. Otherwise the
button reads `Show older` (secondary sm, busy `Loading older check-ins`).
When a page lands, announce `{n} older check-in(s)` ("18 older check-ins",
`1 older check-in`) from a status kept outside the button's box, and when
the last page takes the button away while it held focus, move focus to the
first of the new cards.

**`UnresolvedLinkView`** (port of `UnresolvedLink.jsx`, over file 12's
`MissingRecordView`; `what` is `check-in` or `challenge`): `.missing` →
`MissingRecordView(why: .gone, title: "No account has that handle", live:
true)` / `The link may be mistyped, or the handle may have changed.` with
`action` (a way on); `.offline` → `.offline`, `This {what} needs a
connection` / `It opens once you’re back online.`; `.failed` → `.failed`,
`This {what} didn’t load` with its default line and `TryAgainButton(onRetry:
retry)` (the resolve again).

**`OwnUnknownView`** (port of `OwnUnknown.jsx`) for your own challenges
while `OwnRecords.state` isn't `.known`: `.wait` → `LoadingRegion` (label
default `Loading your challenges`) holding one skeleton row; `.failed` →
`ReadFailedLine` `Couldn’t load your challenges.` (`OWN_FAILED`) with Try
again through `StoreRetry`; `.offline` → `Your challenges load when you’re
back online.` (`OWN_OFFLINE`). It holds `.loadErrorCard(active:)` while
failed or offline. **`StoreRetry`** (`useStoreRetry`): `retry()` runs `await
store.refresh()`; `busy` while it does and while `store.retrying` (the
store loading again on its own); a press while busy does nothing.

**`LoadFailedCard`** (port of `you/LoadFailed.jsx`), in place of the level
card when the account's first load failed with nothing on the device
(`store.status == .error`): `EmptyState` (alert, live, keyed by the retry
attempt so a second failure is said again) `Your trackers didn’t load`;
online `Your level and badges come from them. Check the connection and try
again.` with `Try again` (secondary, busy `Loading`); offline `Your level
and badges show once they load, when you’re back online.` and no button.
Its Try again is file 11 §2.10's `LoadRetry`, kept by the screen so it
outlives the card; when the load lands focus goes to what took its place.

**`NotLoadedNote`** (port of `settings/NotLoadedNote.jsx`), in a sheet that
makes a file from the account while it isn't loaded (inside the shell that
means its first load failed): a status line (alert icon) online `Your
trackers didn’t load, so there’s nothing to put in {what} yet.` with `Try
again` (secondary sm, busy `Loading`; `LoadRetry`, focus to the sheet's
primary when it lands), offline `Your trackers didn’t load. They load when
you’re back online.` and no button.

**`HeardFromView`** (port of `HeardFrom.jsx`): a group board some members
couldn't be read for (a server that didn't answer, a read that ran out of
time or room, or a writer list cut short). `rows` are
`SpacesView.heardFromRows(ranked, v, days:, hrefFor:)`: yours first, then the
others by name (named before unnamed), so the order is never read as a
ranking; no rank and no bar against a leader. With rows, a list labelled
`label` (default `Figures so far`) on the challenge's colour (`data-label`):
each row (sm when `compact`, else md with a 32 pt avatar, yours the ink
`You`) titled `You` or the name (else `A member`), value the figure (yours
**strong**, the unit as hidden words), no chevron, yours `.isSelected`, a
member's row a link (their tracker in the group, else their profile). Then
the caller's line (what the figures are), then, unless `line` is false, a
`ReadFailedLine` `SpacesView.partialBoardWords()` (`Not every member could be
read, so someone may be missing. Places show once they can be.`) with Try
again (`onRetry`, busy while it reads). With nobody heard from, only that
line (an empty list says nothing). Never a place, a lead or a total
(architecture rule 9).

**`SpaceLinkConfirmView`** (port of `SpaceLinkConfirm.jsx`): the ask before
anything of a group that isn't one of yours is read (a group's page, and a
link into one: a member's tracker, a check-in, a challenge; `SpaceStore
.linkState(space) == .confirm`), because reading tells whoever runs the group
who you are. A `StatePage` titled `SpacesView.openGroupWords(kind, handle:,
did:).title`, `Open this group?`; a `Card` (pad list) holding a one-row list
labelled `The group`: title `A private group` (an app-made group) or `A
group` (hosted), subtitle `Made by @{handle}` (else `Made by {did}`) for an
app-made group, the hosted group's handle (else its DID), leading a neutral
lock `RowIcon`; the handle from the authority's profile. Then the lede
`SPACE_COPY.openUnknown` (`Opening it tells whoever runs the group who you
are.`, body 600 `ink2`) and the actions in a wrapping row: `Back` (secondary,
the screen's back) and `Open it` (primary, busy `Opening`). Offline `Open it`
stays in reach, a press toasts `Opening it needs a connection.` (info,
`OPEN_NEEDS_NET`) and the status line under the actions says the same
(caption 600 `dim`). Open it runs `onOpen` (the group page's
`confirm()`, a record screen's `SpaceStore.confirmLink(space)` then its
read again). **Focus**: the page that replaces this one may pass through its
own loading page first, so for 8 s, until a key or a tap, VoiceOver focus
that lands on nothing goes to the new screen (the web's `keepFocusOnMain`
over a `MutationObserver`; on iOS post `.screenChanged` with the new
screen's title after each swap in that window).

**`StatePage`**: a page that is one state (a group's loading, refused and
didn't-open pages, the ask): the screen's header (back, optional kicker,
the title as `h1`), then the body (14 pt under the title on a phone, a
column max 560 pt in line with the title's words; on iPad no inset) with
16 pt between its parts. One page turning into another says the new one
politely: `announce` (the title and line), posted about 60 ms after it
appears so VoiceOver hears it once.

`ConfirmSheet` is a `SheetScaffold` with a content-sized detent: title,
message (the web's `description`), an optional body (a checkbox), and the
foot "keep" secondary on the left and the confirming primary `full` on the
right. Use it, not `.confirmationDialog`, for every confirm in this slice:
the copy is long, several carry a control in the body, and the look is
D14's sheet. VoiceOver focus starts on the title.

**Share and copy** (`ShareActions`, port of `friends/share.js`):

- `inviteLink(session)` = TrackerKit `OG.shareUrl(kind: "referral", title:
  "Track with me", handle:, ref: handle ?? did, to: "/")`;
  `profileLink(person, session)` = `shareUrl(kind: "profile", title: name ??
  handle ?? "A profile", handle:, ref:, to: Paths.profile(handle ?? did))`.
- iOS always has a share sheet, so `canShare()` is true: present
  `ShareLink(item: url, subject: Text(title), message: Text(text))` (or a
  `UIActivityViewController` when it must be triggered from a menu item). A
  cancelled share says nothing.
- `copyLink(url, what = "Link")`: `UIPasteboard.general.url = url`, then
  toast `{what} copied` (success, 3 s); a failure toasts `Couldn’t copy the
  link` (error, 3 s). Fire `.sensoryFeedback(.success)`. (`copyText`, the
  web's clipboard fallback chain, has no port: the pasteboard is enough.)
- `ref` is `session.handle`, else `session.did` (the web uses `||`, so an
  empty handle falls through to the DID); `name ?? handle` likewise treats an
  empty string as missing.

**Web exports in this slice and their Swift homes** (so none is missed):
`share.js` `inviteLink`/`profileLink`/`copyLink`/`shareLink`/`canShare` →
`ShareActions` (`copyText` has no port); `trackToo.js#trackThisToo` →
`TrackThisToo.copy`, `#TRACK_TOO_WAITS` → `TrackThisToo.waits` (§2.12);
`ReadFailed.jsx` → `ReadFailedLine`; `useOlder.js` → `ShowOlder`;
`FeedSkeleton.jsx` → `FeedSkeleton`; `UnresolvedLink.jsx`
`UnresolvedLink`/`unresolved` → `UnresolvedLinkView`/`RecordURIState.status`
not `.ready` or `.resolving`; `groups/OwnUnknown.jsx`
`OwnUnknown`/`useStoreRetry`/`OWN_FAILED`/`OWN_OFFLINE` →
`OwnUnknownView`/`StoreRetry`; `groups/ChallengeLine.jsx` → `ChallengeLine`;
`you/LoadFailed.jsx` → `LoadFailedCard`; `groups/HeardFrom.jsx` →
`HeardFromView`; `shared/SpaceLinkConfirm.jsx`
`SpaceLinkConfirm`/`StatePage`/`OPEN_NEEDS_NET` →
`SpaceLinkConfirmView`/`StatePage`/`SpaceLinkConfirmView.needsNet`; `settings/AgentSheet.jsx` →
`AgentAccessSheet`; `settings/NotLoadedNote.jsx` → `NotLoadedNote`;
`hooks/useUnliked.js` `unlike`/`useUnliked` → `Unliked`; `GroupsStrip.jsx` `GroupsCarousel`/`GroupsCard`/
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
`BadgeStack`.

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
holds; the first card is a region of its own); padding top 32, bottom 48.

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
  when the hour changes. **Parity trap:** `lifecycle` is
  `Challenge.lifecycle(_:now:)` (the web's `challengeLifecycle`: local days
  on the date part, as `Groups.phaseOf`, file 06 fact 5), but `when` does
  NOT use `Groups.whenWords`: it is
  `ChallengeView.whenText(lifecycle, challengeWindow(v, now))` (`Starts in
  {ceil((start − now)/day)} day(s)` with the start parsed as local noon of
  its date part, `{round((end − now)/day)} day(s) left`, `Ends today` at 0,
  never `Starts tomorrow`), falling back to `Ended` for an ended one. An
  ended challenge stays while `now − (endDate's date part at local
  23:59:59) ≤ 7 days`; ties sort by end/start instant then name
  (`localeCompare`). So at the same instant the strip can say `Starts in
  2 days` while Groups' row says `Starts tomorrow`; the two now agree on
  the phase, so the old `Ended` against `Ends today` no longer happens
  (node at UTC−7, 2026-11-01: now `2026-10-20T17:00Z`; start
  `2026-10-21T12:00Z` → `Starts in 2 days` / `Starts tomorrow`; end
  `2026-10-20T12:00Z` → `Ends today` both; `friendsGroups.js:47-80`). Port
  it as the web does and log it (§19.1 item 22).
- `groups`: only when spaces are supported (`SpaceStore.supported`), both
  kinds (D-24): each row `{ uri, kind, mine, joined, added, handle, name,
  members }`. `name` (`FriendsGroups.groupName(row, labels:)`): the label
  or the row's name, else a hosted group's handle, else `A group` (hosted:
  its admins may have opened it, so never "private"), else `A private
  group`. `members`: the members list's length when it holds anyone (an
  app-made group's published member list, which every member can read),
  else a hosted row's `memberCount` above 0, else nil. For each app-made
  row the label and the members are read once (`loadLabel`, `loadMembers`:
  the store dedupes and caches them). The strip then shows only
  `FriendsGroups.stripGroups(groups, refusedBySpace)`: never a group
  closed to you (`not-member`, `closed-to-members`, `deleted`,
  `deactivated`), and a hosted group only once it added this app or you
  hold data there, while it isn't switched off, still lists you
  (`vouched != false`) and a host knows it (no `hostRefused`); a hosted row
  takes its name from the store (`labelsBySpace`, else the host's name,
  else its handle, else `A group`) and `open` from the row. The others wait
  on Groups and challenges.
- `own`: `OwnRecords.state(store, online:, spaces: true)` (§1.3; your
  challenges in your groups too, `useFriendsGroups.js:88`, final sweep S6):
  an empty `entries` means none only once it is `.known`.
- `featured`: nil until `own == .known` (discovery reads nothing until
  then: its `exclude` would leave yours in, and it would offer Join on one
  you are in); then the next upcoming challenge of yours you haven't joined, else
  the soonest public one from the AppView you could join
  (`challengeService.loadOpenChallenges(exclude: entries' URIs, blocked:,
  viewerDid:, limit: 3)`, AV), with `people` (how many are in) and
  `including` (the first name of the first person you follow who is in it,
  `challengeService.firstFollowedIn` then `getProfiles`, `firstName`: the
  display name's first word, else `@handle`). Nil while dark: never sample
  data.

**Each challenge's figure** (shared rule with Groups' rows and the
challenge page: `ChallengeBoardModel`, port of `useChallengeBoard`, §7.3):
only when joined; while the board is still being read, a skeleton (72×28,
radius 8, hidden from VoiceOver) rather than your own figure that turns
into a rank a moment later; then `FriendsGroups.standingFor(v:, status:,
board: ranked.count > 1 ? ranked : nil, entries:, now:)` → `{ strong, rest
}` ("3rd" "of 6", "17" "of 18 days", "47.6" "km"); nil prints nothing.

**Each challenge's colour**: `Groups.challengeColor(challenge, colorTracker)`
where `colorTracker` is the tracker you count it with, else the first of
yours that could count (`compatibleTrackers`), else a stable pick from its
URI. **Its icon**: `ChallengeIcon` (§6.9).

**Phone: `GroupsCarousel` (D11).**

- Head row: `Groups and challenges` (section heading, display 19/24 at
  800, header trait) at the 22 pt title inset, and `See all` (13 pt 700,
  44 pt target) at the right 12 pt from the edge → `.groups`. Its
  accessibility label is `See all groups and challenges`.
- With nothing and `own != .known`: `OwnUnknownView(own:)` (§1.4) in the
  carousel's place, never the start row (that would be a guess).
- With nothing and `own == .known`: one card-variant `ListRow` (as a link) titled `Start a
  challenge`, subtitle `Run it with friends, in public or in a private
  group` → New challenge cover.
- Otherwise a horizontal `ScrollView` full bleed (content inset 16, spacing
  10, `.scrollTargetBehavior(.viewAligned)`, `.scrollIndicators(.hidden)`),
  challenges first, then groups. Each card 169×108 pt, padding 12/14, radius
  `--r-choice`, the whole card one link:
  - **Challenge card**: background the label's solid with on-solid text
    and the solid ring shadow. Kicker (micro, 700, one line, truncated):
    `{Group | Challenge} · {when}` (a space challenge says `Group`, e.g.
    `Challenge · 13 days left`). Name (row-sm 800, two lines max). Figure at
    the foot (display 26/28 at 800): `{strong}` then `{rest}` at secondary
    size 700 ("3rd of 6"). Tap → `.challenge(uri:)`.
  - **Group card**: `fill` background. Words `FriendsGroups.groupTileWords
    (group)`: kicker (in `ink3`) a 12 pt lock glyph and `Private group`, or,
    for a hosted group its admins opened to anyone, a globe and `Group`.
    Name. At the foot (caption 600 `ink3`) the `line`: an app-made group's
    members (`4 members` / `1 member`, TrackerKit `membersText`, empty when
    unknown); a hosted group's handle (when it isn't the name) then its
    members, joined by ` · `. Tap → **the group's page** `.group(uri:)` (the
    web does too since P6.18, `groupPagePath`; §19.1 item 6).
  - Accessibility: each card one element, label `"{kicker}, {name}, {figure}"`;
    the group card `"{kicker}, {name}, {line}"`.
- Under the cards, when any group or any group challenge shows: the one
  privacy note, `PrivacyNote(kind: .space(notEncrypted:
  SPACE_COPY.notEncrypted))` led by `SpacesView.groupsNoteLead(groups,
  standings: true)`: `Only members can open a group and see its
  standings.`, or, with a hosted group shown, `Only members can open a
  group, unless its admins open it to anyone.`

**iPad: `GroupsRailCard` (DD5).** A `Card` titled `Groups and challenges`
with the action `See all` (→ `.groups`), padding "list".

- Empty and `own != .known`: `OwnUnknownView(own:)`.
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
  the challenge); a group row (title the name, subtitle `groupTileWords`'
  `subtitle`: `Private group` for an app-made group; a hosted group's handle
  (when it isn't the name), else its kicker (`Private group`, or `Group`
  when open to anyone); leading neutral `RowIcon` with
  a 16 pt lock, or a globe when open; value the members text; links to the
  group page).
- The same privacy note under the list.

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
  follows' subjects, blockedDids:, localOutgoing:, limit: 40, before:)` or
  `loadGlobalFeed(viewerDid:, blockedDids:, localOutgoing:, limit: 40,
  before:)` (the pair from §1.3, so a failed block read fails the page),
  both with an `onError` so a failed read is `failed`, not empty. Each AppView
  read is one attempt with a 15 s deadline over the whole answer (file 03,
  `APPVIEW_TIMEOUT_MS`), so a read that hangs says it didn't load. Paged
  newest first on `(indexedAt, uri)` (each item's `cursor`, `feedCursor`):
  Following says itself whether an older page may follow (`hasMore` from its
  own reads: past 100 followed accounts it reads each part of 100 for keys
  only, merges them, then the page's own rows, 50 URIs a read; file 03
  owns the two-step read), All when a page is full (40); `loadMore()` reads
  before the last item's cursor and drops items already held (by `id`); an
  older page that doesn't come back keeps `hasMore` and sets `moreFailed`,
  so `loadMore()` asks for it again. The
  read key includes your local follows (Following) and blocks, so a fresh
  follow or block counts at once. An answer for a scope you have left is
  dropped. A refresh that fails keeps what was shown; coming back online
  after a failed first page reads it again by itself. `settled` is false
  until the scope's first read comes back; until then the feed shows its
  skeleton, never your own cards alone.
- **Your own items in All** (OFF): TrackerKit `FeedItem.mine(trackers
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
  stretch of entries within 60 minutes on one day. `occurrenceOf`: your own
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
  edge:, own: OwnRecords.state(store, online:))` (file 06; while your
  follows aren't `.known`, a gate that needs your follow says why it waits,
  `Engagement.followsUnknown[own]`; with no viewer the gate is closed and
  gives no sentence); when a card's mode needs the owner→viewer edge (`following`,
  `mutuals`), read it once per owner (`feedService.loadRelationship`, cached
  in `SocialCaches`, an unknown edge denies and is asked again next visit).
- Outputs: `cards`, `settled`, `failed`, `refreshing` (the first page read
  again after the first: Try again, pull to refresh), `loadingMore`,
  `hasMore`, `moreFailed`, `moreNeedsNet` (settled, configured and
  `hasMore`: the next older page is the AppView's, while your own older
  items read offline),
  `configured` (`AppViewTrust.configured`), `live`, `followingCount`
  (configured: the Following read's count; dark: `follows.count`),
  `followsKnown` (`OwnRecords.state(store, online:) == .known`: the store has
  read your own follows),
  `ownOnly` (All, settled, not failed, and dark or the AppView returned
  nothing), `online`, `refresh()`, `loadMore()`. Any read with items calls
  `AppViewTrust.markLive()`.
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
   - `failed` with cards: `ReadFailedLine` (§1.4) `Couldn’t load other
     people’s check-ins.` with `Try again` (busy `Loading again` while
     `refreshing`; → `refresh()`), offline `You’re offline. These are from
     earlier.`
2. Not settled: `FeedSkeleton(label: "Loading check-ins")`, two card shapes (a 40 pt circle, a 45% × 14
   and a 30% × 12 line, three chips 96/80/72 × 32 radius 12), in a
   `LoadingRegion`.
3. Cards: `FriendCardView` (§2.6), heading level 3; on iPad each card holds
   its own expanded state and remembers the reply count its inline thread
   showed (`threadCount`).
4. No cards: `FeedEmptyState` (below).
5. `hasMore` and cards: a centred `ShowOlder(failed: moreFailed, needsNet:
   moreNeedsNet, busy: loadingMore, onLoad: loadMore)` (§1.4): `Show
   older` (secondary sm, busy `Loading older check-ins`), `Try again` after
   a failed page, `Older check-ins need a connection.` offline.

**`FeedEmptyState`** (`FeedEmpty`), first branch that applies:

| Condition | Icon | Title | Message | Action / extra |
|---|---|---|---|---|
| offline | offline | `You’re offline` (live) | `Friends’ check-ins load when you’re back online.` | none |
| `failed` | alert | `Couldn’t load check-ins` (live) | `The social feed didn’t answer just now.` | `Try again` (secondary sm, busy `Loading again` while `refreshing`) → refresh; when it brings cards, focus goes to the title |
| not configured, `followingCount > 0` | people | `Friends’ check-ins are coming online` | `You follow {n} {person|people}. Their public check-ins will show here once the social feed is switched on.` | `Find people` (secondary sm, search glyph) |
| not configured, Following and you follow nobody (known) | people | `Friends’ check-ins are coming online` | `Find people to follow now. Their public check-ins will show here once the social feed is switched on.` | then `FindPeopleSection` (§2.9) |
| not configured, All, you follow nobody | people | `Friends’ check-ins are coming online` | the same `Find people to follow now. …` | `Find people` |
| Following and you follow nobody (known) | people | `You don’t follow anyone yet` | `Find people by name or handle, or see everyone’s check-ins in All.` | then `FindPeopleSection` |
| otherwise, `live` | people | `Nothing here yet` | Following: `The people you follow haven’t shared a check-in lately.`; All: `No one has shared a public check-in lately.` | none |
| otherwise, not live | people | `Nothing here yet` | `Check-ins show here once people share them. The social feed may still be coming online.` | none |

`Find people` opens the phone search row (iPad: focuses the header field).
(`people(n)`: `1 person`, `{n} people`.) "You follow nobody (known)" is
`FriendsFeed.followsNobody(scope:, followingCount:, followsKnown:, live:)`:
Following, a count of 0, and either the store read your follows
(`followsKnown`) or the AppView answered (`live`). A failed first load with
the AppView dark lists nobody without meaning it, so then it never says
`You don’t follow anyone yet`: not configured, the coming-online row says
`Find people to follow now. …` with its `Find people` button and no finder
under it; configured, `Nothing here yet`.

### 2.6 One card (`FriendCardView`, port of `FriendCard.jsx`)

Built on the DesignSystem `FeedCard` (file 10 §9.10). Inputs: the card,
`viewerDid`, `now`, layout, heading level, thread mode (`.link` phone feed,
`.toggle` iPad feed, `.open` activity page), expanded, the remembered
`threadCount`, `countsReady` (activity page), `onDeleted`.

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
- **Notes** (`cardWords.notes`): each attached to its tracker, prefix `On`
  + tracker name in the label's ink ("On Run Canal loop, finally dry."); a
  list's `{title} · {note}`; a dataset row's words (`Squat · 5 × 5 · 80 kg`).
- **Answerable**: the lead has a URI, isn't a running clock (`live`) and
  isn't a project step. Only an answerable, allowed card shows Like and
  Replies. The gate (`allowed`, `reason`) is the card's `gate`, or, while a
  thread is open and ready, the thread's own (so the buttons agree with the
  thread under them).
- **Like**: `FriendsFeed.cardFigures(card, likes:, known: AppViewTrust.live,
  likesKnown: own == .known, unliked: Unliked.shared.set, thread:,
  needThread:, countsReady:, threadCount:)` gives `liked`,
  `likedUris`, `likes`, `replies`; a figure prints only above 0 and only
  when known (a 0 is no figure; the buttons stay, named `Like` and
  `Replies`). The open thread's reading (`ThreadReading`, with its own
  `liked`) is passed only when its read landed, didn't fail and was made
  online (`readOnline`: one made online stands while offline after).
  Until the store has read your likes (`own != .known`) the AppView's
  `likedByMe` stands for yours unless you took it back this session.
  Toggle: not allowed → toast the reason (or `Responses are
  limited here.`, info); liked → `Unliked.unlike(uri)` for every liked
  entry on the card (it remembers the subject, then `unlikeSubject(uri)`;
  port of `hooks/useUnliked.js`, a session set, so the heart lets go at
  once and the next press likes again); else `likeSubject({ subjectUri: lead.uri, subjectDid:
  actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })` (OFF, a light
  haptic from the store). Pressed state: filled brick heart.
- **Replies**: `.link` (phone) → `openActivity(lead.uri, card:)` (the hint
  carries the lead and all the card's items); `.toggle` (iPad) → expand or
  collapse the inline thread (Expanded/Collapsed value); `.open` → focus the
  reply field.
- **Gate note**: answerable, not allowed and a reason → a caption 600 `dim`
  line in place of the buttons (`Only followers can respond here.`, `Only
  people the owner follows can respond here.`, `Only mutuals can respond
  here.`, `Responses are turned off here.`, in a space by where it is
  (`FriendsFeed.spaceEngageWords(uri, viewerDid:)`, 06: `Likes and replies
  aren’t available in {a private group | a group | your private space | a
  private space} yet.`: a group this app made, an Open Social group, your
  own space, someone else's); while your follows aren't `.known`
  and the mode needs your follow, `Likes and replies wait for who you
  follow, which couldn’t be loaded.` / `Likes and replies wait for who you
  follow, which loads when you’re back online.`, file 06's
  `FOLLOWS_UNKNOWN`).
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
    (2)"). It calls `setEntryVisibility(tracker, entry, "unlisted" |
    "public")` (OFF) and on success (`ok`) toasts (info, 4 s) `{long name}
    is public: on your profile and in friends’ feeds.` or `{long name} is
    off your profile. It can still be looked up.` An entry's visibility is
    its own `visibility`, else the tracker's; anything but `public` reads as
    off the profile.
  - then one `Delete {long name}` per entry (xmark; a separator before the
    first; `role: .destructive`). It runs TrackerKit `EntryActions.delete
    (tracker, entry, actions:, confirm:)`: number → `clearDay`, time →
    `deleteTimeEntry`, list → `deleteListEntry`, dataset → `deleteRow`, game
    → `deleteGameSession`; toast `Entry deleted` (6 s) with `Undo` →
    `restoreEntry(tracker, entry)`; an entry with photos has no Undo, toasts
    `Entry and its photo deleted` / `Entry and its {n} photos deleted`
    (info, default length), and **asks first** (the web's card has passed
    a `confirm` since P6.18, §19.1 item 2: the PDS lets go of the photos
    with the record): reuse file
    12's `DeletePhotosSheet` and `Journal.deleteEntryWords(item)` so the
    words match History and the journal: title `Delete “{title}”?` (else
    `Delete this entry?`), text `Its photo goes with it. This can’t be
    undone.` / `Its {n} photos go with it. This can’t be undone.`, buttons
    `Cancel` / `Delete the entry` (busy `Deleting`). Photos counted by
    `EntryActions.photoCount` (`images` with a blob). A milestone item is
    never in this menu (`ownEntryOf` drops steps), so `toggleMilestone` is
    not reached from here. Deleting the lead on the activity page leaves the
    page (`onDeleted`, only when the deleted entry is the lead).
  - The menu's label: `More: who can see or delete {listWords(long names)}`
    ("Run, Water and Stretch").
- **More menu on someone else's card** (only with a `ModerationController`
  and the actor's DID): one report item per entry (lead first, not steps or
  live), `Report this check-in` when there is one, else `Report {long
  name}` each (target `{ type: entry, uri, did, collection: entry NSID,
  handle, name, label: long name }`), then `Block {personWords}` (block
  glyph; a separator when there is more than one report) → the block
  confirm. Label `More: report or block {name}`, or `More: block {name}`
  when no report item applies (no backend, `ReportItems` returns none).
- **Long press**: the same items as a `.contextMenu` on the card (an iOS
  idiom the web can't offer), plus `Like`/`Unlike` and `Replies` where
  allowed.
- **Every card the same person's** (a profile's Check-ins, `metaInHeading`):
  the card's heading also carries the meta line, so skimming by heading
  tells the cards apart: the header element's label reads `{name} · {meta}`
  ("Mira Okafor · Evening check-in · 20:12").
- **Signed out** (a public page: a profile's Check-ins, the activity page)
  the card only reads, wherever it is drawn: the likes are file 10's
  `FeedLikes.readOnly(count:)` (a figure only where the count is known; nil
  draws nothing), Replies still opens the thread (`.link` to the activity
  page on a phone, the read-only inline thread on iPad; on the activity
  page, where the thread is always open, `FeedReplies.readOnly(count:)`),
  and there is no More, no gate note, no reply field and no context menu.
- **Privacy sentence** passed to the thread on your own card:
  `FriendsFeed.offProfileWords(off names, total)`: none → the default;
  all off → `This check-in is off your profile. Replies are public.`; some
  → `{Mood} is off your profile. The rest, and replies, are public.` /
  `{Mood and Sleep} are off your profile. The rest, and replies, are
  public.`

### 2.7 The thread (`FeedThreadView`, `ThreadModel`; port of `FeedThread.jsx`, `useThread.js`)

**Model** (`ThreadModel(uri:, item:)`):

- Reads `feedService.loadEngagement(uri, viewerDid, blockedDids,
  localOutgoing:, onError:)` (AV; the pair from §1.3)
  unless the item is a running clock or the URI is in a space; `loaded` once
  it lands for this URI; `found` when it held a like or a reply and didn't
  fail (→ `AppViewTrust.markLive()`). `failed`: the read came back with an
  error (offline, or the AppView not answering), which is not the same as
  nobody answering; it keeps the replies an earlier read showed.
  `readOnline`: the read that landed was made online, so its figures stand
  while the device is offline after. `retry()` reads again (`retrying`
  while it does, keeping what it showed); coming back online after a failed
  read reads again by itself.
- The gate: nothing is allowed until the item and its owner are known (a
  cold item lands after a PDS read). `allowed = viewerDid != nil && uri != nil && !live &&
  !inSpace && !blockedOwner && canEngage(...)`, so a running clock or a
  space URI closes it for **everyone, the owner included** (canEngage
  itself always lets the owner in), and signed out nobody may (reason `""`:
  the thread says nothing about why). Reasons, first that applies: a running
  clock → `Still running. It files when you stop the clock.`; in a space →
  `FriendsFeed.spaceEngageWords(uri, viewerDid:)` with the viewer, as the
  card's gate does (`useThread.js:171`, final sweep S1; the inline thread
  shows `thread.reason` as it is, `FeedThread.jsx`): `Likes and replies
  aren’t available in a private group yet.` in a group this app made, `… in
  a group yet.` in an Open Social group, `… in your private space yet.` on
  your own private-space entry, else `… in a private space yet.`; you blocked
  the owner (and it isn't yours) → `You blocked this account, so you can’t
  like or reply.`; item not known yet → `""`; your follows not `.known`
  (the item known, the gate closed, not yours, signed in,
  `needsViewerEdge(mode)` (`followers`, `mutuals`), you don't follow the
  owner in the store, and not a `mutuals` gate whose owner edge is known
  false) → `Engagement.followsUnknown[own]` (`Likes and replies wait for who
  you follow, which couldn’t be loaded.` / `… which loads when you’re back
  online.`; `.wait` says nothing); otherwise
  `engagementBlockedReason(mode)` else `Responses are limited here.` The
  mode is the item's `engagement`, else `everyone`. `canEngage({ ownerDid,
  viewerDid, mode, rel: { viewerFollowsOwner: isFollowing(owner),
  ownerFollowsViewer: edge } })` with the edge read only when the item is
  known, not yours, signed in and `needsOwnerEdge(mode)` (`following`,
  `mutuals`) via `loadRelationship`, tagged `"{viewer} {owner}"` so a stale
  answer for another owner never opens it (unknown = nil denies). `ready`
  = `uri != nil && (live || inSpace || blockedOwner || (known &&
  edgeSettled))`.
- `toggleLike()` (the thread's own; the card's button uses its own toggle):
  no owner or no viewer → nothing; not allowed → toast the reason (info); liked →
  `Unliked.unlike(uri)`; else `likeSubject(...)`.
- Likes: `Engagement.likeCountWithLocal(likeCount: eng.likeCount,
  likedByMe: eng.likedByMe, uri: uri, likes: store.likes, known: own ==
  .known, unliked: Unliked.shared.set)` (file 06's signature; the web's
  `likeCountWithLocal(eng, likes, uri, { known, unliked })`; your fresh tap counted at once,
  never twice; until the store has read your likes the AppView's
  `likedByMe` counts as yours unless you took it back).
- Replies: the AppView's comments without blocked authors (except yours),
  plus yours held for the session until indexed (`myReplies[viewerDid][uri]`
  in `SocialCaches`). `reply(text)`: trimmed, not empty, owner known, a
  viewer, allowed (else toast the reason); `postComment({ subjectUri: uri,
  subjectDid: owner, subjectCollection: FEED_SUBJECT_COLLECTION, text })`
  (OFF: rides the outbox); keep the row; error toast `Couldn’t post the
  reply` (error).
- Publishes `{ allowed, ready, reason, liked, likeCount, replies, loaded,
  failed, readOnline }` to the card (`onState`; the card builds its
  `ThreadReading` from it) and the reply count (`onCount`).

**View** (DesignSystem `FeedRepliesView`):

- Rows (`replyRows`): each reply's name: yours → your display name, else
  `@{handle}`, else `You`; someone else's → their Bluesky display name
  (`ProfilesCache` batch), else `@{handle}`, else `Someone`; the supporter
  badge after the name (one batched supporter read for the thread); a More
  menu on someone else's indexed reply: `More: {who}’s reply` with `Report
  this reply` (target `{ type: comment, uri, did, collection: comment NSID,
  handle, name, label: text }`) and `Block {who}`; none with no viewer.
- While the read is out (not a running clock, not a space URI): a
  reply-shaped placeholder holds the replies' place, so the field doesn't
  jump when they land (a 32 pt circle and a 60% × 14 line in a
  `LoadingRegion` labelled `Loading the replies`). A failed read:
  `ReadFailedLine` `Couldn’t load the replies.` (offline `The replies load
  when you’re back online.`) with Try again (`retry`, busy while
  `retrying`) above the field, never a thread nobody answered.
- Not allowed: replies read-only, then the reason (or a caller's
  `readOnlyNote`) as a caption line.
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
  `.submitLabel(.send)`; after a post announce politely (WCAG 4.1.3) `Reply
  sent.`, or offline `Reply saved. It goes when you’re back online.` (a
  status kept beside the field, so the same words twice are said twice),
  and keep focus in the field.
- **Signed out** it reads only: the placeholder or the failed line, the
  replies (`FeedRepliesView(readOnly: true)`), and, when the read landed
  without failing, nobody has replied and `AppViewTrust.live`, the caption
  `No replies yet.`; before the AppView is proven live an empty answer
  proves nothing, so it draws nothing at all (and the card draws no rule
  over it). No field, no privacy sentence, no line about who may respond,
  no More on a reply.

### 2.8 The activity page (`Activity.jsx`, `useActivityItem`, `useFriendsCounts`)

**Entry**: `/activity/:did/:rkey` (kept public permalink), an entry's record
permalink (`/profile/:did/to.atpota.tracker.entry/:rkey`, and its `/space/…`
form; a handle in it resolves through `RecordURIState`, §1.2), a phone feed
card's Replies, a notification (like, reply). Tab: Friends. Signed out it
is a public page (below).

**Model** (`ActivityModel`; port of `useActivityItem` → `{ uri, item,
loading, failed, refused, cut, confirm, open(), busy, retry }`):

- The item: the card the app opened it from (hint), else your own entry
  from the store (offline, off-profile included: it is your thread), else
  someone else's read cold: `getRecordFromPds(did, entry, rkey)`, then its
  tracker (if its `tracker` is a public at-uri) and `getProfiles([did])`,
  built with `FeedItem.fromRecords(entry, tracker, profile, did:, rkey:)`.
  The cold read is tagged with the entry it was made for, so a page reused
  for another entry never shows the last one's, and until it answers for
  this entry the page is `loading` (never a moment of "gone" first). A read
  that came back without it is one of two answers
  (`TrackerPage.remoteReadFailure(error)`, file 05): `.missing` (no such
  record or account: it is gone) or `.failed` (no answer: a network or
  server error), which `retry()` reads again (`busy` while it does, the
  failed state kept so its Try again keeps focus) and which is read again
  by itself once the device is back online.
- **An entry in a group** (a `/space/…` permalink): someone else's is read
  through `/spaces/read` in its one-record form,
  `SpaceService.readAcrossMembers(space:collections: [entry], dids: [did],
  record: SpaceRecordKey(did:collection:rkey:))` (03 §3.8;
  `useActivityItem.js:72-76`), then its tracker the same way when the entry
  names one of that member's trackers in the same space (a tracker that
  doesn't read is no name), and the link's group decides first, from
  `SpaceStore` (signed in):
  - spaces don't work on this account (the check answered no): nothing is
    read and nothing asked; `failed` with `refused: unsupported` and
    `retry()` reads nothing;
  - the spaces check got no answer (`reason == nil` and the client can read
    spaces): `failed` with no `refused` (it didn't load), and `retry()`
    checks spaces again (`refresh(force: true)`);
  - a group that isn't one of yours (`linkState(space) == .confirm`):
    `confirm` (and `failed`), nothing read; `open()` confirms the link
    (`SpaceStore.confirmLink(space)`) and reads;
  - read: a refusal carries its code (`refused`): `not-member`, `deleted`
    and `deactivated` mean gone, any other is `failed` with that code; a
    listing of the owner's records in the group that stopped short of this
    one for good (they hold more there than one read brings back; file 03's
    `readCutShort`) is `failed` with `cut` (reading again brings the same,
    but Try again stays).
- Blocked by you: the store's blocks hold the owner, or (while your own
  records aren't `.known`) `BlockedBy.iBlocked`. Blocked by them: (not
  you, not blocked by you) `BlockedBy(viewer: mine ? nil : viewer, owner:)
  .blocked` (§1.3). Until that read answers nothing of theirs is shown (the
  page stays loading, as their tracker, their profile and the feed do);
  failed, it says it didn't load.
- The card: your own → `decorateOwnItem` with your name/avatar; someone
  else's cold → `decorateAppItem`. The card's other items: the hint's
  items; or, for your own, the other **public** entries of the same check-in
  occurrence (`occurrenceIndex`). Cluster, then make **this entry** the lead
  whatever the card's newest is; gate with `cardGate(..., own:)`.
- The other entries' counts (`FriendCounts`, port of `useFriendsCounts`):
  for answerable items without counts (not in a space), one
  `loadEngagement` each (AV, with the §1.3 block pair and `onError`),
  `ready` false while reading, offline, and after a read that failed (it
  answers 0, a figure the app doesn't know); merged with `withCounts`. Any
  count above 0 marks the AppView live.

**Layout** (phone and iPad: a sub-page, the native back `Friends`; content
in a narrow column):

- Title: blocked either way, or the block read still out or failed →
  `Check-in`; a card → yours `Your check-in`,
  else `{owner name}’s check-in`; else `Check-in`. Use it as the large
  in-content title and the navigation title.
- Body, first that applies (the `MissingRecordView` and `TryAgainButton`
  are file 12 §7.10's):
  - the permalink's handle didn't resolve: `UnresolvedLinkView(status:,
    retry:, what: "check-in")` (§1.4); still resolving: the loading state.
  - blocked by you: `EmptyState` (block icon) `You blocked {person}`,
    message `You won’t see each other’s check-ins, likes or replies here.`,
    action `Unblock` (secondary sm) → `unblockAccount(viewer, owner)` (§1.3; OFF).
  - blocked by them: `This check-in isn’t available` (live), `You and this
    account can’t see each other’s check-ins, likes or replies here.`
  - `confirm` and no card: the whole page is `SpaceLinkConfirmView(name:
    "activity", uri: the entry's space, onOpen: open)` (§1.4).
  - the block read failed: offline `MissingRecordView(why: .offline,
    title: "This check-in needs a connection")` / `It opens once you’re
    back online.`; else `MissingRecordView(why: .failed, title: "This
    check-in didn’t load", onRetry: BlockedBy.retry, busy: BlockedBy.busy)`
    (its default line).
  - the block read still out: the loading state.
  - a card: `FriendCardView` with thread `.open`, heading level 2,
    `countsReady`, `onDeleted` → go back (fallback Friends).
  - loading: `LoadingRegion` `Loading the check-in` with three skeleton
    lines.
  - the cold read failed: `SpacesView.activityFailWords(offline:, cut:,
    refused:, gate:, group:)` → `MissingRecordView(why:, title:, onRetry:
    why == .failed ? retry : nil, busy:)` with its line. `gate` is
    `spaceGate` (signed in, a space URI, and `refused == unsupported` or,
    with nothing refused, the spaces check answered no); `group` the URI's
    group kind (`GroupKind?`, `Activity.jsx:284`; final sweep S2), which
    words the place: `a private group` for one this app made, `a group` for
    an Open Social group (the lines below show a group this app made):
    - offline → `.offline`, `This check-in needs a connection` / `It opens
      once you’re back online.`;
    - spaces don't work here (`refused == unsupported`, or the gate is off):
      the gate's words for a check-in, `.unread`, no Try again: `This
      check-in can’t be opened here` / `It’s kept in a private group, and
      private spaces aren’t available on this account.` (a sign-in that
      doesn't cover them: `It’s kept in a private group. Sign out and back
      in to open it.`); where the spaces check had no answer, `.failed`
      with Try again: `Couldn’t check whether groups work here` / the gate's
      line;
    - another refusal the read named → `.failed`, `This check-in can’t be
      opened here` / `SpacesView.remoteSpaceWhy(code, group:)` (the
      words file 12 gives a member's tracker: `It’s kept in a private group, and only its members can open
      it. This account isn’t one of them.`, in an Open Social group `It’s
      kept in a group, and only its members can open it. This account isn’t
      one of them.`, …), never that the server didn't answer;
    - `cut` → `.failed`, `This check-in can’t be opened here` / `Its owner
      has more in this group than [App name] can read at once.`;
    - otherwise → `.failed`, `This check-in didn’t load` / `Its owner’s
      server didn’t answer. Try again in a moment.`
  - otherwise (an answer without it, after the loading state):
    `MissingRecordView(why: .gone, title: "This check-in is gone", live:
    true)` / `It may have been deleted, or the link is wrong.`
- **Signed out** (a public page, I-3; data-map §6.9): the card and its
  replies read only (§2.6, §2.7): no Like button, no reply field, no
  privacy sentence and no More on the card or a reply; the replies are a
  figure here too, since the thread is always open; `No replies yet.` only
  once the AppView has proven live. No block applies (no viewer:
  `BlockedBy` is known at once). Back (`PublicBack`, file 11 §2.15) is the
  owner's profile, labelled `Profile` (the permalink's actor until it
  resolves), never Friends, which isn't public. A link whose handle no
  account has has no owner to go back to: its card offers `What is [App
  name]?` (secondary sm, → the landing; `AppWords.name`, I-2) unless the
  back slot already is that link (a phone, opened cold). Window title
  `{title} · [App name]` ("Mira Okafor’s check-in · [App name]").

### 2.9 Finding people (`PeopleSearch.jsx`, `FindPeople.jsx`, `useActorSearch`)

**`ActorSearch`** (TrackerKit, port of `useActorSearch(query, { limit = 8,
minLength = 1, exclude = [], delay = 220 })`): the query trimmed, a leading
`@` dropped; under `max(1, minLength)` characters nothing is searched and
results clear (Friends' header search and Find people pass `minLength: 2`,
the sign-in field 2 with limit 6; `PeoplePicker` keeps the default 1 with
limit 6); each change waits 220 ms; a late answer for an older query is
dropped; the last answer stays while the next is pending; `exclude` (DIDs
or `{ did }` rows) filters without searching again. Calls
`bskyService.searchActorsTypeahead(q, limit, onError:)` (PDS, the public Bluesky
AppView via `appViewService`, never throws; `onError` hears a search that
didn't answer). `results`, `loading`, `settled`
(the answer for the current query is in), `failed` (that answer was the
search not answering, not "nobody matches"), `retry()` (asks again with the
same query; `failed` holds while it does, with `loading`, so the line and
its Try again stay put until the new answer lands). Implement with an `AsyncStream`
of queries + `.debounce` (Swift Async Algorithms) or a `Task` that sleeps
220 ms and checks cancellation.

**Status words** (both surfaces), first that applies: offline → `Searching needs a connection.`;
loading with no results → `Searching…`; failed → `Couldn’t search just
now.`; settled, none → `No one on Bluesky
matches “{typed}”.`; settled with results → `{n} {person|people} found`
(announced only, not shown). Announce status changes politely.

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
plus the announcement; a search that didn't answer (online, 2+ characters)
shows instead `ReadFailedLine` `Couldn’t search just now.` with Try again
(→ `retry()`, busy while it asks), which is its own status.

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
  `timer`).
- `savedCopy(uri)`: your tracker whose `source.uri` is that row, from the
  store (so a remount can't offer the same save twice).

**Layout** (a section labelled `Trackers to discover`, hidden header):

1. Tools (hidden while dark), a search region labelled `Search public
   trackers`: `SearchField(size: .sm)` labelled `Search public trackers`,
   placeholder `Search by name`; then two outline `SelectMenu`s: `Kind`
   (lead word `Kind`; options `Any kind`, `Yes or no`, `A count`, `An
   amount`, `A rating`, `Time spent`, `Notes`, `A form`, `A project`, `A
   game`) and `Sort by` (lead `Sort`; `Most saved`, `Newest`). Native: a
   `Menu` with a `Picker` inside each.
2. Content:

| State | Icon | Title | Message | Action |
|---|---|---|---|---|
| dark | globe | `Discover is coming online` | `Public trackers other people made will show here once the social feed is switched on, each one ready to track too.` | |
| offline | offline | `You’re offline` (live) | `Discover loads when you’re back online.` | |
| error | alert | `Couldn’t load Discover` (live) | `The list didn’t come back. It may be a moment’s hiccup.` | `Try again` → retry |
| loading or searching, nothing held | | skeleton: four 150 pt tiles radius 24 in two columns, `Loading trackers to discover` | | |
| none, narrowed (search or kind) | search | `No trackers match` (live) | `Try another name, or any kind.` | |
| none, live | globe | `Nothing to discover yet` | `When people make public trackers, they show here.` | |
| none, not live | globe | `Nothing to show yet` | `Discover may still be coming online.` | |

3. Items: `PublicTilesGrid` (§5.6) where each tile's note is three lines:
   `discoverLine(row)` ("An amount · 20 km a week", "Yes or no · every day",
   "A project · 9 steps", "Notes"), the description when it has one, and
   `@{handle}`; each tile's More menu `More: report {name}` with `Report
   this tracker` (target `{ type: tracker, uri, did, collection, handle,
   label: title }`). Names tell same-named tiles apart (`tileNames(rows,
   ownerOf: "@handle")`: "Run by @jonasberg.bsky.social", then "(2)").
4. `hasMore`: centred `Show more` (secondary sm), busy `Loading more
   trackers`.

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
  Nothing is read until your own follows are `.known` (§1.3): "whom you
  don't follow here yet" holds only then.
- View: a `Card` titled `You follow them on Bluesky`, a list labelled
  `People you follow on Bluesky`; each row: title the display name (else
  `@handle`, else `An account`), subtitle the `Tracks …` line, leading 36 pt
  avatar, row → profile, trailing `FollowButton(.sm, .secondary)`.

### 2.12 "Track this too" (`trackToo.js`)

`TrackThisToo.copy(row)`: needs a URI, a record and a known substrate; one
copy at a time per URI. Until the store has loaded your trackers
(`OwnRecords.state(store, online:) != .known`) no copy in it proves
nothing, so it holds rather than make a second copy: it toasts (info)
`TrackThisToo.waits[own].toast` and returns nil. `TRACK_TOO_WAITS`,
verbatim, by state, each with a lower-case phrase for a button's name
(file 12 §9.3 and §13.1 quote the same table):

| `OwnRecordsState` | Toast | Phrase for the name |
|---|---|---|
| `.wait` | `Your trackers are still loading.` | `your trackers are still loading` |
| `.failed` | `Couldn’t load your trackers, so whether you track this already isn’t known.` | `your trackers couldn’t be loaded` |
| `.offline` | `Your trackers load when you’re back online, and then you can track this too.` | `your trackers load when you’re back online` |

Then `visibility = store.getDefaultVisibility()` (D-20);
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
  `Groups and challenges` (the iPad rail around them is `Groups,
  challenges and people`); the feed a section labelled `Check-ins`.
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
you), no backend (`reportingEnabled` =
`BACKEND_URL` set), a target without a DID or a record, or the viewer's own
(`Moderation.canReportTarget`). The label defaults to the sheet's title.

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
  note`); challenge → `Report this challenge`.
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
4. A fade and hairline at the foot of the body while more is below, and at
   its top once scrolled (native: `.scrollEdgeEffectStyle` / a
   `.mask` gradient bound to `onScrollGeometryChange`).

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
draft key and cleared once sent or closed). A throw starting sign-in toasts
the error message or `Couldn’t start signing in.`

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
focus moves to it).

**The block offer** (sent and not-set-up states, only when not already
blocked): a secondary sm button `Block {person}` and under it
`BlockWords.line(following:)` (§3.3). It closes the sheet and runs
`BlockWithUndo.block(person)`.

**While it holds a draft** (a reason or a note, not sent) the overlay is
busy (`OverlayCenter.setBusy(id, true)`) so an app update waits, and
`.interactiveDismissDisabled(true)` stops a swipe from losing it. Cancel
always discards the draft, as on the web.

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
You tab (file 11 §2.3). Native back names the screen underneath (You or
Settings).

### 4.2 Data (`NotificationStore`, port of `state/notificationStore.js`)

- `items` (the newest 50 `trackerapp_notifications` rows for you, blocked
  actors removed both ways: `notificationService.loadNotificationsResult(did,
  50, blockedDids)`, AV), `lastSeen` (per device:
  `tracker-notif-seen-<did>` in UserDefaults), `loading`, `failed` (the last
  read didn't answer; `items` are from earlier).
- `refresh()`: offline → `failed = true`, items kept; else read; a failed
  read keeps the items; an answer for an account that has since signed out
  is dropped. A row's time (`tsOf`/`notificationTime`) is `indexed_at`,
  else `created_at`, in ms (0 when neither: such rows group as `Earlier`).
  `markAllRead()` stores `max(lastSeen, newest item's time)`.
  `unreadCount(items, lastSeen)` = rows with time > `lastSeen`; it feeds the
  tab badge and the settings row. The read is `trackerapp_notifications`
  `select *`, `recipient_did = did`, `order indexed_at desc`, `limit 50`, in
  parallel with `loadBlockExclusion(did, store blocks, localOutgoing:,
  onError:)` (`localOutgoing` the §1.3 pair's, `OwnRecords.state(...) ==
  .known`; the service's default); `{ ok: false }` when unconfigured, on a
  PostgREST error, a failed block read (it can't say whom to leave out) or
  a throw.
- **On appear**: capture `seenAtOpen = lastSeen`, `refresh()`, and once it
  has settled (success or not) wait 0.8 s (`SEEN_AFTER_MS`) and
  `markAllRead()` (the badge clears, but lines that were new when the page
  opened stay marked New until you leave). Cancel on disappear. Only that
  first read shows the loading shape (`settled` once it has come back):
  Try again keeps the page it has, busy. Coming back online after a read
  that failed reads it again by itself.

### 4.3 Layout

Phone: sub-page, large title `Notifications`, the list. iPad: a 680 pt
column centred; each day is a surface panel (radius `--r-card-lg`, a 1 pt
`fill2` ring, padding 12/20/8).

Body, first that applies:

| Condition | Icon | Title | Message | Action |
|---|---|---|---|---|
| no AppView (`!configured`) | bell | `Notifications are coming online` | `When someone follows you, likes or replies to what you logged, or invites you to a challenge, it shows here once the social side is switched on.` | |
| loading, no items, first read not settled | | `LoadingRegion` `Loading your notifications`, three skeleton rows | | |
| no items, offline | offline | `You’re offline` (live) | `Notifications need a connection. They show here when you’re back.` | |
| no items, failed | alert | `Couldn’t load your notifications` (live) | `The social feed didn’t answer just now.` | `Try again` (busy `Loading again`) → refresh; when it brings lines, focus goes to the title |
| no items | bell | `Nothing yet` (live) | `When someone follows you, likes or replies to what you logged, or invites you to a challenge, it shows here. The social side may still be coming online.` | `Check again` (busy `Loading again`) → refresh |
| items | | the days (below) | | |

**The days** (24 pt apart): when `failed`, a `ReadFailedLine` first
(§1.4): online `Couldn’t check for new ones. These are from earlier.` with
Try again (busy while it reads), offline `You’re offline. These are from
earlier.` Then one `Section`
per day (`Notifications.groupByDay(items, now)`; a heading over its list,
not a region of its own): title `Today`,
`Yesterday`, or the long date (`Monday 19 October`, locale), or `Earlier`
for rows with no time; a hidden count `{n} notification(s)` read with the
heading. Each day is a list (labelled by the day) of lines.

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
| other | `{who} sent you a notification` |

Subtitle: a reply's own words (`notificationQuote`, whitespace collapsed,
body 400 `ink2`, two lines max), then the meta line: `New` (800 `ink`) when
its time is after `seenAtOpen`, ` · `, and the clock `18:50`
(`clockFor`, 24-hour). The line opens `Notifications.target(n)` (the web's `targetFor`):
follow/referral → the actor's profile (`.profile(actor: handle ?? did)`);
invite/join or a challenge subject → `.challenge(uri:)`; like or an entry
subject → `.activity(uri:)`; anything else → the record's permalink route
(`RouteParser.recordPath(uri)`), or no link.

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
  4. Resolve the actor (`PeopleActor`, port of `usePeopleActor`: a DID is
     ready at once; a handle → `resolveHandleToDid`, cached; `resolving` vs
     `missing`). Resolving: title `@{actor}` (else `This account`),
     `LoadingRegion` `Finding the account` (three lines). Missing: title
     `Can’t find this account`, `EmptyState` (people, live) `{@actor} can’t
     be found` / `This account can’t be found`, message offline `Finding
     someone needs a connection. Try again once you’re back online.` else
     `The handle may have changed, or the account may be gone.`
  5. A people tab → `PeopleListView` (§5.8); else `ProfileView`.
- The hint (handle, display name, avatar) from the opener paints the head
  until the profile read lands; a handle in the URL is a hint too. An empty
  hint is ignored (it must not stand in for "loaded").
- **`avState`** (port of `useAvState(found)`): `.dark` when not configured;
  `.live` when `AppViewTrust.live` or this page found anything (a count
  above 0, a feed item, a public tracker, XP above 0, which also marks the
  AppView live); else `.offline` when offline, else `.unknown`. Each empty
  tab words itself by this state (below); offline adds the offline icon and
  is announced.
- **`StateEmpty`** (port of the page's `StateEmpty`): an empty tab or list
  in the words its state allows, `{ title, text }` per state (dark,
  offline, unknown, live). A read that came back with an error (`failed:
  { title, retry, busy }`) says so online: `EmptyState` (alert, live) with
  that title, `The social feed didn’t answer just now.` and `Try again`
  (secondary sm, busy `Loading` while it reads again; when it brings
  content, focus goes to the title); offline the offline words.

### 5.2 Model (`ProfileModel`, port of `useUserProfile` + friends)

- Seven reads in parallel on appear (or when the DID changes): Bluesky
  profile (`getProfiles([did])`, PDS), `loadFollowCounts(did, onError:)`,
  `loadSupporterSet([did])`, `loadUserFeed({ did, viewerDid, blockedDids,
  localOutgoing, limit: 30, onError })` (the §1.3 pair),
  `loadPublicTrackers(did, 30, onError:)`, `loadFollowerDids(did, 200,
  onError:)`, `loadFollowingDids(did, onError:)` (all AV, never throw;
  each `onError` is a `ReadFailure`, file 03, recording which read failed
  in `failed: { counts, feed, trackers, people }`, which is not the same as
  nothing to show), plus their custom profile
  record `getRecordFromPds(did, TRACKER_COLLECTIONS.profile, "self")` (PDS;
  yours comes from the store). `effective = Profile.effective(custom,
  bsky)` (field by field: the custom record wins; avatar blob → URL with the
  owner's PDS `getBlob`, else the Bluesky avatar URL).
- `followerCount = max(counts.followers, followerDids.count)`;
  `followingCount` = yours: `store.follows.count`; else `max(counts.following,
  followingDids.count)`. `countsKnown`: followers when configured, loaded
  and neither `failed.counts` nor `failed.people` (a failed read answers 0
  too); following when yours, or the same.
- `retry()` reads all seven again, keeping what is on screen until they
  land; coming back online after any failed read does so by itself.
- `loadOlder()`: the next page of 30 before the last `indexedAt`, deduped.
  A page that doesn't come back keeps `feedMore` and sets `olderFailed`, so
  the tab can say so and offer it again (§1.4 `ShowOlder`).
- `blocked` (you blocked them: the store, or `BlockedBy.iBlocked` while
  your own records aren't `.known`). **Blocked by them**:
  `BlockedBy(viewer, did)` (§1.3; the web since P6.18, §19.1 item 3). Until
  it is `known` nothing of theirs (week, streak, level) is read and every
  tab holds its loading shape (`held`); `blocked` → the unavailable state;
  a failed block read holds every tab on its failed state (`blockFailed`),
  and its Try again reads everything again: the block read, the level and
  the seven reads (`busy` while the block read runs again).
- `level` (`UserLevelCache.level(for:)` → `(level, failed)`, file 03; port of
  `useUserLevel` → `{ level, loading, failed, retrying, retry }`:
  `levelingService.loadLevel(did, onError:)` AV, cached per DID, never a
  failed read, which the next mount, a Try again or coming back online
  reads again): `{ xp, equippedBadge }` or nil; read only once the block
  read says the profile is open.
- `streak` (`PeopleStreak`, port of `usePeopleStreak`, PDS, cached per DID):
  only when their `preferences.showStreak == true` (D-10, D-16): their
  `…checkins/self` and up to 5 pages of 100 occurrence records, the longest
  current streak across their check-ins (`FriendsProfile.bestStreak`), `{
  length, unit }` or nil.
- `week` (`PeopleWeek`, port of `usePeopleWeek`, AV, the §1.3 block pair):
  one lean read, `FeedService.loadUserWeek(did:from:viewerDid:blockedDids:
  localOutgoing:limit:)` (03 §2.8.7), of their public entries (backfill
  left out) dated from this week's Monday (`weekWindow(now, now)`'s first
  day, D-18) on, at most `WEEK_LIMIT` (`WEEK_ROWS`, 1000) rows and none of
  the feeds' enrichment; their blocked pair answers nothing. The entries
  dated this week are grouped by tracker (`FeedItem.entries(from:)`, the web's `entriesFromItems`);
  `partial` when the limit came back full (tiles then say "lately"). Any
  entry marks the AppView live; a failed read reads as no entries, not
  partial (`usePeopleWeek.js:44-50`, `feedService.js:327-369`).

### 5.3 Phone layout (D15), top to bottom

1. **Navigation bar** (system, transparent, no inline title until the name
   scrolls under it): the back button (`Friends`, or whatever is
   underneath); trailing items: the sync pill (phone only) and the More menu
   (`MoreMenu`, dots, bare) named for every action behind it (the web
   since P6.18): `More for {person}: {actions}`, the present ones in order
   joined with commas and a final `or` ("More for Mira Okafor: report,
   block, invite to a challenge or open on Bluesky"; blocked: `unblock`
   for `block` and no invite; no report item: no `report`). Items:
   - `Report {person}` (flag) when reporting applies (target `{ type:
     account, did, handle, name }`);
   - not blocked: `Block {person}` (block) → the block confirm; blocked:
     `Unblock {person}` → unblock with Undo (below);
   - not blocked either way: `Invite to a challenge` (trophy) → `openNewChallenge(invite:
     [{ did, handle, displayName, avatar }])`;
   - `Open on Bluesky` (globe, separated) → `openURL("https://bsky.app/profile/{handle ?? did}")`,
     the path segment percent-encoded as `encodeURIComponent` does
     (file 06 `URIComponent`; a DID's `:` becomes `%3A`).
   - The invite item's person carries the Bluesky avatar URL
     (`effective.bskyAvatarUrl`), not the custom blob.
   - **Unblock with Undo** (the banner's `Unblock` and More's):
     `unblockAccount(viewer, did)` (§1.3), toast `Unblocked {person}.`
     (info, 6 s) with `Undo` → `blockUser(did)`; failures toast `Couldn’t
     unblock. Try again.` / `Couldn’t block again. Try again.` (error). The
     profile comes back under the toast. Focus: once the profile is back,
     to Follow (else the title); after Undo, back to the banner's
     `Unblock`; either only if nothing else has taken it.
2. **Who** (padding 6 top, 22 left, 16 right): 76 pt `Avatar`; the name as
   the screen's `h1` (subtitle size, display 800, tight; while loading and
   nameless a 180×28 skeleton with the hidden words `Loading the
   profile`); the name is the display name, else `@handle`, else `An
   account`. The handle line `@{handle}` (secondary 500 `dim`), else a
   150×14 skeleton while loading, else the DID (never the DID while the
   profile read is out). The bio (body) when there is
   one and not blocked either way.
3. **Meta** (not blocked either way; 10 pt below; two groups that wrap whole):
   - chips (`Chip(tone: .neutral, size: .sm)`, caption 800 `ink`): while
     the level reads, or the block read is still out, a 128×28 (radius 14)
     skeleton in the level chip's place, so the counts barely move when it
     lands; the
     level chip `Level {14 · Dedicated}` (`FriendsProfile.levelChip`: only
     with XP above 0), the streak chip `23-day streak` / `6-week streak`
     (`streakWords`), and `Supporter` with a heart (when the supporter read
     says so);
   - the counts, each a link with a 44 pt target: `**212** followers` →
     `.profile(actor, .followers)`, `**180** following` → `.following`.
     Each counts what the list it opens shows: the count less anyone in
     its DID list who is blocked either way (`BlockSet.both`). A figure
     prints only while `avState == .live` and the count is known.
     Unknown counts read `Followers` / `Following` with no figure
     (`countWords`: never a false 0; a followers count of 0 while you follow
     them is unknown). Singular `1 follower`; `following` never changes.
4. **Actions** (not blocked either way, signed in; 8 pt below; full width, iPad max 420):
   `FollowButton(full, size: .md)` and a 44 pt `Share profile` icon button
   (share glyph) → share sheet with `profileLink` (title the display name,
   else `@handle`, else `A profile`; copy fallback `Profile link`).
5. **Tabs** (not blocked; 16 pt below, 16 inset): `Segmented(kind: .nav)`
   labelled `Profile`: `Trackers`, `Check-ins`, `Badges`. Switching a tab
   swaps the content in place (the route's tab is the initial value; keep
   it in `@State` and update the route for state restoration with
   `replace`), focus moves to the newly current segment.
6. **Content** 12 pt below: the tab (§5.5), or the blocked state (no tabs
   then): you blocked them → `EmptyState` (block icon) `You blocked {person}`, `You won’t see each
   other’s check-ins, likes or replies here.`, action `Unblock` (unblock
   with Undo, above); they blocked you → `EmptyState` (block icon, live)
   `This profile isn’t available`, `You and this account can’t see each
   other’s trackers, check-ins or replies here.`

### 5.4 iPad layout

The phone's column centred at 800 pt (padding 40 top, 48 bottom); the name
at title size (34/40); actions and tabs max 420 pt wide; tabs 24 pt below
the head; content 16 pt below.

### 5.5 The tabs

**Trackers** (their public trackers):

- Loading (the block read still out, or `loading` and none yet and the
  trackers read not failed, or trackers but the week still
  loading): four 150 pt tile skeletons in two columns (the tiles' own grid,
  so nothing reflows), `Loading their trackers`.
- Failed (the block read, or `failed.trackers` with none): `StateEmpty`'s
  failed state, title `Couldn’t load their trackers`, its Try again busy
  while the profile or the block read runs again.
- None, by `avState`: dark `Their trackers are coming online` / `Public
  trackers show here once the social feed is switched on, each one ready to
  track too.` (signed out: `Public trackers show here once the social feed
  is switched on.`); offline `You’re offline` / `Their public trackers load when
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
  logged`; rating `3.4` (one decimal) `of 5` "average this week"; yes/no
  `5` `days` (`1 day`; days with a value ≥ 1) "this week"; dataset `{n}`
  `rows`/`row` "this week"; game `{n}` `matches`/`match` "this week";
  project `{done}` `of {n} steps` (linked steps, those with a
  `trackerUri`, never count as done; no steps → the description); a list
  quotes its latest note or title, this week or not, else the description;
  nothing this week → the description; `partial` → a trailing "this week"
  becomes "lately" (so "average this week" → "average lately"). Each
  tile's More menu `More: report {name}` with `Report this
  tracker`; names via `tileNames` ("Run (2)").

**Check-ins** (their public check-ins, drawn as the feed draws them):

- Cards from `loadUserFeed` items: `decorateAppItem`, their occurrences off
  their PDS (`AuthorOccurrences`), `clusterItems` with kept leads,
  `cardWords.shown`, `cardGate(..., own:)` with the owner→viewer edge read once when any
  item's mode is `following` or `mutuals`.
- Loading (the block read still out, or loading with none and the feed
  read not failed): `FeedSkeleton(label: "Loading their check-ins")`, the
  feed's own two card shapes.
- Failed (the block read, or `failed.feed` with none): `StateEmpty`'s
  failed state, title `Couldn’t load their check-ins`.
- None, by `avState`: dark `Their check-ins are coming online` / `Public
  check-ins show here once the social feed is switched on.`; offline
  `You’re offline` / `Their public check-ins load when you’re back online.`;
  unknown `No public check-ins to show` / `The social feed may still be
  coming online.`; live `No public check-ins yet` / `What they share in
  public shows here.` Icon people.
- A hidden `h2` `Check-ins`; cards (`FriendCardView`, heading level 3,
  `metaInHeading` (§2.6), phone
  replies link to the activity page, iPad inline); `ShowOlder` (§1.4) when
  `feedMore`: `failed: olderFailed`, and offline it always says `Older
  check-ins need a connection.` (every older page here is the AppView's).

**Badges**:

- Loading (the block read still out, or the level reading): `LoadingRegion`
  `Loading their level` (three lines).
- Failed (the block read, or the level read): `StateEmpty`'s failed state,
  title `Couldn’t load their level`, its Try again busy while it reads.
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
10 §9.9) on each tracker's colour, size auto, min height 150, value size
`.sm`. Each tile: title, optional `meta` (a More menu), value and unit, the
note (Discover's three lines, or a list's quote `“{text}”` clamped to three
lines, or the tile's note), and **one action**:

- not copied: `+ Track this too` (accessible `Track this too: {name}`) →
  `TrackThisToo.copy(row)` (§2.12); while your trackers aren't `.known` it
  stays and says why it holds: named `Track this too: {name} ({phrase})`
  ("Track this too: Run (your trackers are still loading)", §2.12's
  phrases), `TileAction(busy: true)` while they load (`.wait`), `held:
  true` when they couldn't load or wait on a connection (a press still runs
  and toasts why, file 10's `TileAction`);
- copied (`savedCopy`): `✓ Tracking it` (accessible `Tracking it. Open your
  copy of {name}`) → `openTracker(copy.uri)`.
- signed out: no action (there is no account to copy it into); the
  profile's loading tiles take the height of a tile without one.

Accessibility: each tile one container labelled `tileLabel(tile)` ("Run,
32.1 km this week") with the action and the More menu as its children.

### 5.7 `FollowButton` (`FollowButton.jsx`)

Observes the store. Signed out it draws nothing (there is no account to
follow from). `who = name ?? "this account"` in every label. Blocked
→ a disabled secondary `Blocked` (accessible `You blocked {who}`);
following → `Following` (accessible `Following {who}. Unfollow`) →
`unfollowUser(did)`; not following while your follows aren't `.known`
(§1.3; not following them proves nothing yet): `.wait` → a busy secondary
`Follow` (busy label `Loading`), `.failed` / `.offline` → a held secondary
`Follow` (in reach, not `.disabled`) whose press toasts (info)
`Engagement.followWaits[own]`: `Who you follow couldn’t be loaded.` / `Who
you follow loads when you’re back online.` (file 06's `FOLLOW_WAITS`),
both named `Follow {who}`; else `Follow` (accessible `Follow {who}`) →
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
- Either side of a block with them (not yours): their lists aren't shown;
  the profile's blocked state (§5.3 item 6) with its Unblock with Undo
  (focus waits on the title for the list, and after Undo goes back to the
  banner's Unblock). Their lists wait for the block read as the profile
  does: still out → the loading rows; failed → `StateEmpty`'s failed state
  (Try again → `BlockedBy.retry`).
- Failed (the block read, or `failed.people`): title `Couldn’t load your
  followers` (yours) / `Couldn’t load their followers` / `Couldn’t load who
  they follow`, Try again → `retry()` (busy while it reads).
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
  and a swipe action `Follow` / `Unfollow` mirroring the button (none
  signed out).

### 5.9 Signed out (a public page; I-3, D-22; data-map §6.10)

A visitor reads the same public reads with no viewer, so no block applies
(`BlockedBy` is known at once) and there is no `isMe` (your own DID or
handle is just a profile). Inside file 11 §2.15's `PublicShell`:

- **Head**: no Follow (in the head or on the people lists) and no Actions
  row, so `Share profile` (icon, bare) moves up into the back row beside
  More. More holds only `Open on Bluesky`, named `More for {person}: open
  on Bluesky` ("More for Mira Okafor: open on Bluesky"); no Report, Block,
  Unblock or Invite (each needs an account).
- **Tabs**: no Track this too and no tile menus (§5.6; the loading tiles
  take a bare tile's height); the Trackers tab's dark text drops `, each
  one ready to track too.`; the Check-ins cards read only (§2.6: the likes
  a figure, Replies still opens the activity page on a phone and the
  read-only thread inline on iPad), with no block menu. A tab press
  replaces the page rather than pushing one, so Back never steps through
  the tabs (the web replaces the address, `FIRST_OF_VISIT`).
- **Back** (`PublicBack(parent: nil)`): pushed within the public stack, the
  system back; opened cold, on a phone `What is [App name]?` (file 10's
  `BackLink(link: true)`, to the landing), on iPad none (the banner's brand
  goes there). A people tab's back is the profile, a public page.
- **Window title**: `{name} · [App name]` ("Mira Okafor · [App name]"),
  `Followers · Mira Okafor · [App name]`, `Can’t find this account · [App
  name]` (`AppWords.name`, I-2), once the page can name itself.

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
  participation?, tracker?, mine, state: ready | loading | confirm | missing
  | unreachable }`. `confirm` is a challenge you joined in a group that isn't
  one of yours and that this session hasn't said to open
  (`SpaceStore.linkState(space) == .confirm`, file 02 §3.8): nothing is read
  (reading would tell whoever runs the group who you are), so it is never
  `loading`; once that link opens (`linkState == .open`) the list reads it.
  Sorted: running (ending soonest), upcoming (starting soonest), ended (most
  recent first); same day → the one you joined or made first, then by name.
  Recompute on day change, when any remote read lands and when the spaces
  store changes (a link opening).
- **`GroupRowsModel`** (port of `useGroupRows(now)`): `supported`,
  `status`, `hosted` (`SpaceStore.hosted`: `{ status: off | idle | loading |
  ready | error, truncated }`), `lookup` (this device looks your groups up on
  the group host) and `groups`: one row per `SpaceStore.groups` entry, both
  kinds (decision D-24: a group this app made, `kind: .own`, and an Open
  Social group on a group host, `kind: .hosted`, file 02 §1.17's row), each
  with:
  - `name`: `labelsBySpace[uri]`, else the row's own name (a hosted group's
    host name or handle);
  - `members`: the members list's length when it holds anyone, else a
    hosted row's `memberCount` above 0, else nil (never a false 0);
    `memberList` (nil while unread); `membersPartial`
    (`membersPartialBySpace`: the last read of who is in it came back in
    part, so `members` and `memberList` are who was found);
  - `refused`: `refusedBySpace[uri]`, else the challenges read's refusal;
  - `challenge` (the one the row names: one you joined that hasn't ended,
    else the first of running, upcoming, latest ended), `challenges`,
    `challengesState: loading | ready | error | refused`,
    `challengesPartial` (the last challenges read came back in part, so one
    may be missing).

  A row is **readable** when it is `.own`, or `.hosted` and added (a hosted
  group's space exists only once this app was added to it); a hosted group
  not added has nothing to read. For each readable row, when the list
  changes: `loadLabel(uri)` unless labelled; for an `.own` row
  `loadMembers(uri)` when it was never read and no read is out (one read in
  flight per space, shared by every caller); and the group's challenges
  across every member's repo (`GroupChallenges.load(space, force:)`, port
  of `useGroupsChallenges.loadGroupChallenges`: the BFF's `/spaces/read`
  for the challenge collection; cached per space; a failed read keeps what
  it had and says `error`) when never read, failed, or read in part (`force:
  true` then, since the cache keeps a partial read as ready). Your own
  records in the space (the store's) are folded in, so a fresh one shows
  before the read. Offline the last known name, count and challenges stay.
- **`ChallengeDiscoveryModel`** (port of `useChallengeDiscovery`):
  `challengeService.loadOpenChallenges(exclude: listed URIs, blocked:
  BlockSet.both, viewerDid:, limit: 6)` (AV): upcoming public challenges
  soonest first, then running ones, each with `joined` (an exact count);
  invite-only ones without you, games and blocked owners left out; empty
  while dark (the section hides: never sample data). It reads nothing
  (`enabled: false`) until your own challenges are `.known` (§1.3): until
  then `exclude` would leave yours in.
- **`GroupBoardModel`** (port of `useGroupBoard(challenge, myDid, active)`
  over `useSpaceLeaderboard`, §7.3): the board's rows ranked by
  `Groups.rankRows`, each `{ id, did, name, trackerUri, current, progress,
  status, you, rank }`. Names never come from the participant record (it is
  self-declared): a hosted group's from its host's roster (`name`, else
  `@handle`), an app-made group's from each member's profile (display name,
  else `@handle`), else nil. `active: false` reads nothing.

### 6.3 Phone layout (D12)

The page fills the screen so the foot sits at the bottom even when short;
the tab bar is hidden on this page (`.toolbarVisibility(.hidden, for:
.tabBar)`, the web's `data-tabbar="off"`) and the foot is a
`.safeAreaInset(edge: .bottom)`.

1. Navigation bar: back `Friends`; the large in-content title `Groups and
   challenges` (sub-page header, 28 pt).
2. Sections 16 pt apart (14 under the title). Section heads are 19/24
   display 800 at the 22 pt title inset, rows straight under them.
3. **Your challenges** (`Section`): a list labelled `Your challenges` of
   challenge rows (§6.4); a row still being read is a skeleton row; a row
   whose record isn't here is an unread row. Empty and your own records not
   `.known`: `OwnUnknownView(own:)` (§1.4), never a guess. Empty while your
   groups aren't listed yet this session (`SpacesView.challengesGroupsWait(
   status: SpaceStore.status, listing:)` true: whether spaces work isn't
   known yet, a first launch with no spaces cache, or your own groups'
   listing hasn't come back; a challenge in a group is read only once it
   is listed), and nothing short to say: `OwnUnknownView` as well, in its
   waiting form (`offline` when the device is offline), never `No
   challenges yet` (`Groups.jsx#YourChallenges`'s `groupsWait`, wave 6e,
   `a1a2ca3`). The own-records state here is read with `spaces: true`
   (§1.3), so the load that merges your groups once they are listed is
   waited for too (`Groups.jsx:424`, final sweep S6). Empty: `EmptyState` (heading
   level 3) `No challenges yet` / `Start one with friends, or open one
   someone shares with you.` Left out here: a challenge in a space that is
   **some group row's named challenge** (`group.challenge?.uri == it.uri`,
   it shows under that group); the group's other challenges still list
   here. Items with no record sort last.
4. **Private groups** (only when spaces are supported, or rows exist):
   `Section` with the action `New group` (→ New group cover). The rows in
   `Groups.sortGroupRows` order (yours, then the ones you joined, then a
   hosted group that added this app, then one that hasn't or didn't finish,
   and one closed to you last; stable within each). What shows in their
   place is `SpacesView.groupsListState(count:, listing:
   SpaceStore.ownListing, hostWaits:)`, where `hostWaits` = the lookup is
   on and `hosted.status` is `idle`, `loading` or `error` (architecture
   rule 9: none known is not none):
   - `.list`: a list labelled `Private groups` of group rows (§6.4);
   - `.failed` (your own listing didn't come back): `ReadFailedLine`
     `Couldn’t load your groups.`, offline `Your groups need a
     connection.`, Try again → `SpaceStore.refresh(force: true)` (busy
     while it runs);
   - `.waiting` (not back yet this session): `LoadingRegion` `Loading your
     groups` holding one skeleton row;
   - `.host` (yours are known, the host's part is still being read and says
     so itself): nothing;
   - `.none`: the line `No private groups yet. Start something together and
     keep it to a group.` (secondary 600 `dim`).

   With rows but your own groups' listing out (`ownListing == .error`: the
   rows are a group host's, or what this device listed last),
   `SpacesView.groupsListShort(count:, listing:)` adds a `ReadFailedLine`
   under the list: `Couldn’t load all your groups, so some may be missing.`,
   offline `Your groups need a connection.`, with the same Try again. And
   while that listing is out, Your challenges (item 3) says
   `SpacesView.challengesGroupsShort(listing)`, `A challenge in one of your
   groups may be missing.`, whether or not the groups section shows (a first
   launch whose spaces check got no answer shows none, and its groups
   weren't listed either) (a `ReadFailedLine` with no Try again of its own:
   under the list when it has rows, in place of `No challenges yet` when it
   has none), since a challenge in a group the store doesn't know of isn't
   read.

   Then **the group host's part** (`HostedPart`; `host` = the first of
   `capabilities.groupHosts`, else a hosted row's `host`, else
   `opensocial.fyi`, worded by `SpacesView.hostLabel`, which drops the
   scheme and any path):
   - `hosted.status == .off` (this sign-in reaches no group host): nothing.
   - The lookup off on this device: a row (not a link) titled
     `SpacesView.hostedLookUpTitle(host)` (`Your groups on
     opensocial.fyi`), subtitle `hostedLookUpWords(host)` (`This asks
     opensocial.fyi which groups you’re in.`, `SPACE_COPY.hostedLookUp`
     for the default host), leading a neutral search `RowIcon`; under it
     `Look them up` (secondary sm, busy `Looking`, its hint the row's
     subtitle) → `SpaceStore.setHostedLookup(true)` (the web's
     `lookUpHostedGroups`: on for this account on this device, then read).
     Offline it stays in reach, a press toasts `Looking up your groups on
     opensocial.fyi needs a connection.` (info) and the status line beside
     it says the same.
   - On, `.loading` and no hosted row the host has answered for:
     `LoadingRegion` `Looking up your groups on opensocial.fyi` (one
     skeleton row).
   - On, `.error`: `ReadFailedLine` `Couldn’t look up your groups on
     opensocial.fyi.`, offline `Looking up your groups on opensocial.fyi
     needs a connection.`, Try again → `SpaceStore.refreshHosted(force:
     true)`.
   - On, `.ready` and `truncated`: `You’re in more groups on
     opensocial.fyi than this shows.`

   Then the one privacy note, `PrivacyNote(kind: .space(notEncrypted:
   SPACE_COPY.notEncrypted))` (13/18 500 `ink3`, 8 under the rows) leading
   with `SpacesView.groupsNoteLead(groups)`: `Only members can open a
   group.`, or, when any row is hosted, `Only members can open a group,
   unless its admins open it to anyone.`
5. **Starting soon** (only when discovery has items): `h2` `Starting soon`,
   a two-column grid (gap 10) of tinted cards (min height 96, padding
   12/14, radius 20, the label's tint, `ink`): the name (row 800; else `A
   challenge`) and, at the foot, the meta (caption 600 in the label's deep
   ink): `Starts {Sunday 1 November}` (`Groups.longDay`) for an upcoming one
   with a start, else `whenWords(v, now)` (`13 days left`, `Ends today`),
   then, only when `joined > 0`, ` · {1.2k} joined` (`Groups.joinedCount`:
   exact under 1000, then thousands with one decimal below 10k and whole
   from 10k: 1000 → `1k`, 1234 → `1.2k`, 9950 → `10k`, 12345 → `12k`;
   verified with node). Each card →
   `openChallenge(uri, join: true, value:)`. Its colour:
   `challengeColor` with `colorTrackerFor`.
6. **The foot**: the one primary, `Start something together` (lg, full) →
   New challenge cover; a hairline on top; padding 12/16/max(30, safe area +
   12).

### 6.4 The rows

**Challenge row** (`ListRow`, 64 pt):

- title the name (else `Challenge`); subtitle `ChallengeLine` over
  `Groups.rowLine(v, now)` → `RowLine { rule, when, words }` (the web's
  `rowLine`, which replaced `rowSubtitle`): the rule, ` · `, then the time
  in a span kept whole; a rule too long for one line wraps rather than
  cutting off the time (WCAG 1.4.10), so `13 days left` stays whole on
  whichever line it lands, never `13 days…`. VoiceOver reads `words`:
  `Most km in October ·
  13 days left`, `Every day in October · 13 days left`, `Under 20m a day
  between 1 and 31 October · 13 days left` (the rule `ruleLine` then
  `whenWords`; verified with node);
- leading `RowIcon(color:)` with `ChallengeIcon(challenge, tracker)`;
- value: joined and the board loading → a 56×14 skeleton; a standing →
  **strong** then rest (`3rd of 6`, `17 of 18 days`, `47.6 km`, `47.6 of
  100 km`); a board read in part gives your own figure, never a place
  (`Groups.rankedBoard`); joined with nothing to read → no value and a
  chevron; not joined → `Not joined`;
- the board is the challenge page's (`ChallengeBoardModel`, active only
  when joined), so the row and the page agree; → `.challenge(uri:)`.

**Unread row** (a joined challenge whose record isn't here; leading a
neutral trophy `RowIcon`), worded by `Groups.unreadChallengeWords(state,
online:)`: `missing` → title `A challenge that’s gone`, subtitle `It was
deleted. Open it to take it off your list.`; `confirm` → title `A challenge
you joined`, subtitle `It’s in a group you haven’t opened here yet. Open it
to see it.` (its page asks first, §7.1); otherwise title `A challenge you
joined`, subtitle online `Its host didn’t answer. Open it to try again or
remove it.`, offline `It needs a connection to load. Open it to remove
it.` → `.challenge(uri:)` (its unavailable page offers the removal,
§7.13).

**Group row** (both kinds): title the name, else a hosted group's handle,
else `A group` (hosted: its admins may have opened it, so never "private")
or `A private group` (own). Subtitle `SpacesView.groupListLine(row,
members: SpacesView.shownMemberCount(members, partial: membersPartial),
together:, running:, idle:, hostDown: hosted.status == .error)` on one
line, first that applies:

- closed to you (`SpacesView.rowClosedCode`: the row's `refused` when it
  closes it, else a hosted row switched off or no longer listing you,
  `vouched == false`): `Not open to you` (`not-member`,
  `closed-to-members`), `Deleted`, `Switched off`;
- a hosted row none of this app's hosts knows (`hostRefused`): `Can’t be
  opened here`;
- a hosted row the host hasn't answered for yet (`known == false`: it
  comes from your own listing alone): `Its host didn’t answer` when
  `hostDown`, else nothing (never `Not added yet`);
- hosted: stuck → `Didn’t finish adding`; not added → `Not added yet`;
  added → the parts `{handle}` (only when it isn't the name), `{n}
  member(s)` and `together || running`, joined by ` · `
  (`rainshadow-riders.opensocial.fyi · 12 members`);
- own: the parts `{n} member(s)` and `together || running`, joined by ` ·
  `, e.g. `4 members · 268 km together` (decision D-9: a combined total
  with no target), `4 members · {the row challenge's name}`, or just `4
  members`; when that is empty and `idle` (no row challenge,
  `challengesState == ready` and not `challengesPartial`), `Nothing running
  yet`; else no subtitle.

`together` is `Groups.togetherWords(board.rows, v)` from the row's
`GroupBoardModel` (the row challenge's board), only when that board isn't
partial (a total over the members heard from isn't the group's) and only
when the goal adds up: never for a streak, a range, a mean, the latest
reading or a project. `running` is the row challenge's name while it hasn't
ended. Members come only from a whole read (`shownMemberCount`). Leading a
neutral `RowIcon` with an 18 pt lock, or a globe for a hosted group its
admins opened to anyone (`open`); → `.group(uri:)`.

**Swipe actions** (native addition): none on these rows (leaving or
deleting asks on the challenge page).

### 6.5 iPad layout

`PageColumns`: the main column holds `Your challenges` and `Private groups`
as surface `Card`s (`pad: list`; the groups card carries the `New group`
action, the host's part and the privacy note), gap 24; the rail, labelled
`Start something together`, holds a sunken start `Card`: the line (body 600
`ink2`) `A challenge with anyone on Bluesky, or a private group with people
you invite.` (spaces unsupported: `A challenge with anyone on Bluesky.`) and
the `Start something together` button (md); then `Starting soon` (a
one-column stack of the same tinted cards, only with items), after the
primary so its landing never moves it. No foot; the tab bar/sidebar
stays.

### 6.6 A group's page (`GroupPage.jsx`; not drawn, D12's rows)

**Entry**: `.group(uri:)` from a group row, the carousel card, Private
spaces' group rows, a link someone shared (the page is always
`?group=<space uri>`; a hosted group's space URI is fixed before the space
exists, `SpaceURI.hostedSpaceUri(groupDid)`), New group (with an optional
handoff `{ add: [person], name }` from a group that was made but not
finished).

**Model** (`GroupPageModel`, port of `useGroup(uri, now)` → `{ status,
refused, group, confirm(), join(), joining, membersLoaded, retry() }`):

| When | `status` |
|---|---|
| no URI, or not a group's space URI | `.refused`, `not-member` |
| the spaces store not `ready` or `unsupported` yet | `.loading` |
| spaces don't work on this account | `.refused`, `unsupported` |
| in your list: the row's `refused`, else a hosted row's `hostRefused`; a hosted row no longer listing you (`vouched == false`) → `not-member`; `not-member` on a hosted row that still lists you (`vouched == true`) → `closed-to-members`; a hosted row switched off → `deactivated` | `.refused` with that code, else `.ready` |
| not in your list, no visit yet | `SpaceStore.linkConfirmed(uri)` ? `.loading` : `.confirm` |
| a visit (`SpaceStore.visit(uri)`) loading / error / refused | `.loading` / `.error` / `.refused` (its code, else `not-member`) |
| a visit that read it | `refusedBySpace[uri]` → `.refused`; else `.invitee` (an app-made group you can read but haven't joined) or `.ready` |

`group` is the listed row, else (a visit that read it) the store's row for
it (`SpaceStore.groupRow(for:)`) built out as §6.2's rows are. Opened
with a group (and again on `retry()`): a hosted group is read afresh from
its host
(`refreshHostedGroup(uri)`: whether this app is added, who can read it, who
is in it), added or not; an app-made group's members are read again
(`loadMembers`); and a readable group's challenges (`GroupChallenges.load
(force: true)`). `membersLoaded` turns true once that first read settles.
`confirm()` is `SpaceStore.openGroup(uri)`; `retry()` opens a visit that
failed again, and reads again.

**The page by status.** Every state but `.ready` and `.invitee` is one
`StatePage` (§1.4: the header with back `Groups and challenges`, an
optional kicker, the title as `h1`, and a body column max 560 at the title's
inset, its new state announced once):

- `.loading`: title the row's name, else `SpacesView.groupWaitTitle(kind)`
  (`A group` for a hosted URI, `A private group` for an app-made one);
  `LoadingRegion` `Loading the group` (three lines).
- `.confirm`: `SpaceLinkConfirmView(uri:, onOpen: confirm)` (§1.4).
- `.error`: title `This group didn’t open`; `ReadFailedLine` `Couldn’t open
  the group.`, offline `Opening the group needs a connection.`, Try again →
  `retry()`.
- `.refused` (or no row): the refused page (below).
- `.ready`, `.invitee`: the body (below).

**The refused page.** Words `SpacesView.groupRefusedPage(code, gate:
SpacesView.spaceGate(..., online:), hostedOff:)` (`hostedOff`: a hosted URI
while `capabilities.groups` is false):

| Code | Title | Line |
|---|---|---|
| `not-member` | `This group isn’t open to you` | `It may have been deleted, or you’re not in it.` |
| `closed-to-members` | `[App name] isn’t open to this group’s members right now` | `Its admins can change that on the group’s site.` |
| `deleted` | `This group was deleted` | none |
| `deactivated` | `This group is switched off` | none |
| `unknown-host` | `This group can’t be opened here` | `It’s on a server [App name] doesn’t know.` |
| `app-refused` | `This group can’t be opened here` | `It doesn’t let [App name] open it.` |
| `version` | `This group can’t be opened here` | `It’s on a server [App name] can’t read yet.` |
| `scope` | `Sign in again to open it` | `The server that hosts your account says your sign-in doesn’t cover private spaces. Sign out and back in to use them.` |
| `unsupported`, spaces work here | `This group can’t be opened here` | `hostedOff`: `Groups on other servers aren’t available on this account.`; else `It’s on a server [App name] can’t read yet.` |
| `unsupported`, the check had no answer | `Couldn’t check whether groups work here` | the gate's line, with Check again |
| `unsupported`, a gate failed | `Groups aren’t available here` | the gate's line, then its `after` when it has one |
| anything else | `This group can’t be opened here` | none |

- Kicker: the group's name or handle, else `SpacesView.groupKicker(row)`,
  else `Private group` for an app-made URI.
- Check again (only for the no-answer row): secondary sm, busy `Checking`,
  disabled offline → `SpaceStore.refresh(force: true)`; online and still no
  answer, the status line `Still no answer. Try again in a moment.`
- `Open the group’s site` (secondary sm, opens Safari): a hosted group,
  `closed-to-members`, with a `url`.
- **Delete what I wrote**: when the code closes the group to you
  (`Groups.isClosedCode`, the seven `CLOSED_SPACE_CODES`: `not-member`,
  `closed-to-members`, `deleted`, `deactivated`, `unknown-host`,
  `app-refused`, `version`; the delete is your own PDS's
  `clearRecords` under your own sign-in and asks nothing of the group's
  authority or host), it wasn't cleared this session
  (`SpaceStore.cleared[uri]`), this sign-in covers the group's space type
  (`SpaceStore.typeCovered(type)`, the web's `spaceTypeCovered`: an Open
  Social group needs its grant, which a server with no group hosts, the
  usual `unknown-host`, doesn't give; `GroupPage.jsx:761-766`) and the store
  holds records of yours there (`Groups.myRecordsIn(uri,
  store, spaceOf:)` → `{ trackers, entries, other }`, any above 0): the
  button `Delete what I wrote` (secondary sm; offline it stays in reach, a
  press toasts `Deleting it needs a connection.` (info) and the status line
  under it says so) → a `ConfirmSheet`: title `Delete what you wrote in
  {name}?` (else `Delete what you wrote in this group?`), message
  `SpacesView.deleteMyDataWords(mine).description`: `Your {1 tracker, 12
  entries and 2 other records} in it go for good. What others have already
  read can’t be recalled.` (the parts present, joined by `, ` and a last `
  and `), buttons `Keep it` / `Delete what I wrote` (busy `Deleting`).
  `SpaceStore.deleteMyData(uri)` (NET); success → toast `What you wrote in
  {name | the group} is deleted.` (success) and the sheet closes.

**The body** (`.ready`, `.invitee`):

- `owner` = an app-made group whose authority is you (`kind == .own &&
  mine`). `name` = the row's name, else (owner) the name on your own
  descriptor folder in the space (the store holds it, so it stands in until
  the label read lands), else a hosted group's handle or `A group`, else `A
  private group`. `unnamed` = owner, no name, no descriptor, the store
  ready. `canStart` = `.ready` and the row is in
  `SpaceStore.writableGroups`.
- A hosted group's part: the host hasn't answered for it (`known ==
  false`) → `off` when `hosted.status == .off`, else `unreached` once
  `membersLoaded`, else `waiting`; stuck → `stuck`; not added →
  `not-added`; else `added`.
- **Head**: back `Groups and challenges`; kicker
  `SpacesView.groupKicker(row, shownMemberCount(members, partial:))`: an
  app-made group `Private group · 4 members` (`Private group` with no
  count); a hosted group its handle when that isn't the title, then the
  count (`rainshadow-riders.opensocial.fyi · 12 members`), or nothing; title
  `name`; when `unnamed`, a trailing `Name it` (secondary sm) in the back
  row: offline it stays in reach, its accessibility label `Name it (needs a
  connection)`, and a press toasts `Naming it needs a connection.` (info).
- **Invitee** (`.invitee`): a `Card` (md) first: `SpacesView.inviteeWords
  (name)` (`You were added to {name}.`, else `You were added to this
  group.`), then `Join` (primary, busy `Joining`; offline it stays in reach
  and the status line under it says `Joining needs a connection.`) →
  `join()` (`SpaceStore.joinGroup`: a network write of your membership
  record, which toasts its own offline `Joining needs a connection.` and
  failure `Couldn’t join the group. Try again.`); joined → toast `You’re in
  {name} now.` (success), the members read again, VoiceOver focus to the
  screen (Join goes with the card).
- **Challenges** (`Section`/iPad `Card` titled `Challenges`): a hosted
  group's part other than `added` draws the hosted block (below); else:
  - none and `challengesState == loading` → `LoadingRegion` `Loading the
    group’s challenges`;
  - none and `error` → `ReadFailedLine` `Couldn’t load its challenges.`,
    offline `Its challenges need a connection.`, Try again → `retry()`;
  - none and `challengesPartial` → `ReadFailedLine`
    `SpacesView.partialChallengesWords()` (`Not every member could be read,
    so a challenge may be missing.`), the same offline words; never `Nothing
    running yet`;
  - none → `Nothing running yet.`
  - else a list labelled `The group’s challenges` (each below); then, when
    `challengesPartial`, a `ReadFailedLine` under the list:
    `SpacesView.partialGroupPageWords(list: true, boards:)` when any of the
    boards is partial too (`Not every member could be read, so a challenge
    or someone’s figures may be missing. Places show once they can be.`,
    its Try again reads the list and every partial board again, and the
    boards then leave out their own line), else `partialChallengesWords()`
    with Try again → `retry()`.
  - `canStart`: `Start a challenge here` (secondary sm, plus) →
    `openNewChallenge(group: uri)`.
- **Each challenge**:
  - the row (as §6.4, as a non-list row): title, `ChallengeLine`, icon (the
    colour and glyph from the tracker you count it with); value your place
    `{2nd} of {3}` (`SpacesView.groupPlace(ranked, partial:)`: a board of 2+
    with your figure, never on a partial board), else on a partial board
    your own figure (`standingFor`), else a chevron; → `.challenge(uri:)`.
  - under it, the board foot, first that applies:
    - ended and not asked: a text button `See how it ended` (accessible
      `See how {name} ended`); asking reads its board (an ended one is read
      only when asked);
    - loading and no rows: `LoadingRegion` `Loading the standings for
      {name}` (two lines);
    - no rows and (a read error, or not partial): error → `ReadFailedLine`
      `Couldn’t load its standings.`, offline `Its standings need a
      connection.` (busy while the board reads); else `Nobody in the group
      has joined it yet.`
    - partial: `HeardFromView` (§1.4) with `SpacesView.heardFromRows(ranked,
      v, hrefFor:)`, compact, labelled `Figures so far, {name}`, the
      challenge's colour and the unit (none for time), Try again →
      `board.retry()`; with rows, the line `SpacesView.boardLine(ranked, v,
      partial: true)` (only what the figures are: no total); its own partial
      line left out when the page's one line says it;
    - rows: 2+ rows and any has a figure → compact `Standings` (label
      `Standings, {name}`) and the line `SpacesView.boardLine(ranked, v)`:
      `{together}. {boardNote}` (`103 km together. Totals in km, from each
      person’s tracker for this challenge.`; `Averages in km, …` for a goal
      on the mean and `Latest figures in kg, …` for the latest, which have
      no total); one row → yours `Only you so far. The standings show once
      someone else joins.`, else `One member has joined so far.`; several
      without figures → `Nobody has logged anything for it yet.`
    - a member's row opens their tracker in the group (`trackerUri`), else
      their profile.
- **The hosted block** (titled `Challenges`), by the part:
  - `waiting`: `LoadingRegion` `Loading the group` (two lines);
  - `unreached`: `ReadFailedLine` `Couldn’t reach the group’s host.`,
    offline `The group’s host needs a connection.`, Try again →
    `SpaceStore.refreshHostedGroup(uri)`, **busy while it asks** (its own
    `asking` flag, so a second press does nothing);
  - `off`: `Groups on other servers aren’t available on this account.`
  - `stuck`: `SpacesView.hostedStateWords(row).line` (`Adding [App name]
    didn’t finish, or the group removed it. Its admins can sort it out on
    the group’s site.`); where you may add it (`canAdd`), `Add [App name]
    again` (secondary sm, busy `Adding`) and its status line: offline
    `Adding it needs a connection.`; after a try that came back stuck `It
    still didn’t finish.`; after a refusal `SpacesView.addAppRefusedWords
    (code)`. The button keeps VoiceOver focus while it is still there; a
    refusal that takes it away (`forbidden` turns `canAdd` off,
    `deactivated` or `unknown-host` closes the page) moves focus to the
    screen, never to nothing. Then `Open the group’s site`.
  - `not-added`, `canAdd`: the line `With [App name] in it, its members can
    start challenges here and log to them.` and `Add [App name] to this
    group` (primary sm, plus, busy `Adding`; offline it stays in reach, its
    status line and a press's toast say `Adding it needs a connection.`);
  - `not-added`, not `canAdd`: `An admin of the group can add [App name].`
    and `Open the group’s site`.
  - Adding (`SpaceStore.addAppToGroup(did)`, NET; the store toasts its own
    offline and refusal words): `ok` → toast `[App name] is in {name |
    handle | the group} now.` (success); added, stuck or refused (not from
    Add again), VoiceOver focus moves to the screen (the button goes with
    what it offered). `addAppRefusedWords`: `forbidden` → `An admin of the
    group can add [App name].`; `deactivated` → `This group is switched
    off.`; `unknown-host` → `This group is on a server [App name] doesn’t
    know.`; `not-member` → `This group isn’t open to you.`; `stuck` → the
    stuck line; `offline` → `Adding it needs a connection.`; no answer →
    `Couldn’t add it to the group. Try again.`; any other refusal →
    `Couldn’t add it to the group.`
- **Members** (`Section`/`Card` `Members`; none while the hosted part is
  `waiting`, `unreached` or `off`):
  - no list yet: before `membersLoaded` → `LoadingRegion` `Loading the
    members`; after → `ReadFailedLine` `Couldn’t load the members.`,
    offline `The members need a connection.`, Try again → `retry()`.
  - `Groups.splitMembers(memberList, authority: hosted ? nil :
    authority)` → `joined` (the owner first, then each who joined) and
    `pending` (`joined == false`, never the owner: added, hasn't joined).
    A member whose `joined` is nil (the writer list was cut before them, or
    couldn't be read) is listed with the people in it, never as pending,
    and that read is partial. A list labelled `Members` of `joined`: you →
    title `You`, the ink avatar `You`, no link; others → title the roster's
    `name` (a hosted group's), else the display name, else `@handle`, else
    `A member`; subtitle `@handle` when named; 36 pt avatar; value
    `SpacesView.memberRoleWords(m, authority:)`: `Owner` (the app-made
    group's authority), `Admin` (a hosted member with the `admin` role), else
    none; → profile. Profiles are looked up by DID (`Groups.profilesByDid`),
    never by place, so a list that shifts keeps each name on its row.
  - partial (`membersPartialBySpace[uri]`): under the list,
    `ReadFailedLine` `SpacesView.partialMembersWords()` (`Not every member
    could be read, so someone may be missing.`), offline `Someone may be
    missing. Loading the rest needs a connection.`, busy while the members
    read is out.
  - the owner, with pending people: an `h3` `Added, hasn’t joined yet`
    (`SpacesView.ADDED_NOT_JOINED`) and a list labelled the same.
  - the owner sees a trailing `Remove` text button on each other row
    (accessible `Remove {name} from the group`; offline it stays in reach
    and a press toasts `Changing who’s in it needs a connection.`) → the
    remove confirm. Native: also a swipe action `Remove` (destructive).
  - the owner: `Add people` (secondary sm, invite glyph) → the add sheet,
    and, with pending people, `Copy invite link` (secondary sm, share glyph)
    → `ShareActions.copyLink(the group page's URL, "Invite link")`; offline
    `Add people` stays in reach, a press toasts and the status line says
    `Changing who’s in it needs a connection.`; under them, with pending
    people, `SPACE_COPY.inviteSend` (`Adding someone doesn’t tell them.
    Send them the link privately.`).
  - an app-made group you don't own: `Only the group’s owner can add or
    remove people.` A hosted group: nothing (its admins run it on its site).
- **The site**: a hosted group with a `url`, unless the hosted block
  already offers it (`stuck`, or `not-added` without `canAdd`): `Open the
  group’s site` (secondary sm; Safari).
- **The note**: `PrivacyNote(kind: .space(notEncrypted:))` led by
  `SpacesView.groupPrivacyLead(row)`: an app-made group
  `SPACE_COPY.ownGroupLead` (`Whoever made this group decides who’s in it,
  and anyone in it can read everything here, through any app they use.`);
  a hosted group `hostedLead` (`The group’s host keeps a copy, and the
  group’s admins decide who can read it. They can open it to anyone.`), or
  `hostedOpen` once its admins opened it (`Anyone can read this group’s
  [App name] data.`).
- **Delete** (owner): `Delete the group` (secondary, xmark; phone lg full,
  iPad md; offline it stays in reach, a press toasts and the status line
  says `Deleting the group needs a connection.`) → the delete confirm.
  Leaving a group isn't offered (the alpha has no Leave, spec §10.23), and
  a hosted group never offers Add people or Delete.
- **Order**: phone: the invitee card, Challenges, Members, the site, the
  note, Delete. iPad: the main column (the invitee card, Challenges,
  Members as cards) and a rail labelled `About this group` with a card
  holding the site, the note and Delete.

**Sheets** (the owner's; every write is NET and `SpaceStore` toasts its
own failures):

- **Add people** (opens at once when a handoff carries people): title `Add
  people to {name | the group}`, message `SPACE_COPY.inviteSend`; body
  `PeoplePicker(label: "Who to add", verb: "Add", exclude: current
  members)` (focus the search on open unless touch), offline with people
  picked the line `Adding people needs a connection.`, then
  `PrivacyNote(.space)` with `SPACE_COPY.ownGroupLead`; foot `Cancel` /
  `Add them` (busy `Adding`, disabled with nobody; offline with people it
  stays in reach and a press toasts `Adding people needs a connection.`).
  Send: `addMember(space, did)` for each (failure toast `Couldn’t add
  them. Try again.`); when at least one went in, toast
  `SpacesView.groupDoneWords(.added, name:, count:, who:)`: `Added {name}
  to {group}.` for one, `Added {n} people to {group}.` (`{group}` the
  name, else `the group`; the web names the **first picked** person even
  if a different one was the one that went through: name the one actually
  added); then the picks clear and the sheet closes, even when nobody was
  added; Cancel/close also clears the picks.
- **Name the group**: title `Name the group`; a `Field` `Name`, max 100,
  no placeholder, prefilled from the handoff; error `Give the group a
  name.` on save with nothing; offline line `Naming it needs a
  connection.`; foot `Cancel` / `Save the name` (busy `Saving`; offline it
  stays in reach and a press toasts the offline line). `nameGroup(uri, {
  name: trimmed, clipped to 100 })`; toast `It’s called {name} now.`;
  failure `Couldn’t name the group.`
- **Remove confirm**: title `Remove {name} from {group}?`, message `They
  can’t open the group any more. What their apps have already synced can’t
  be recalled.`, buttons `Keep them` / `Remove` (busy `Removing`; offline
  the body line `Removing them needs a connection.`, and a press toasts
  it). `removeMember`; toast `{name} is out of {group}.`; failure
  `Couldn’t take them out. Try again.`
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
  `Keep it`; busy `Deleting`; offline the body line `Deleting the group
  needs a connection.` `deleteGroup(uri)` (failure `Couldn’t delete the
  group.`); toast `{group} is deleted.`; then replace with `.groups`.

### 6.7 New group (`NewGroup.jsx`; a flow)

**Entry**: `/friends/groups/new-group` → `FlowRoute.newGroup`, a
`fullScreenCover` with `FocusScreen` (file 11 §2.5): bar title `New group`,
exit `Cancel` (accessible `Cancel the new group`) or, on the state pages,
`Close`. Leaving (exit) goes back where it was opened, or to `.groups` when
cold.

**Model** (`NewGroupModel`): draft `{ name, members: [person] }`;
`SpacesView.spaceGate(spaces, online:)`; `newGroupProblem`, `newGroupWhy`,
`cleanGroupDraft`; create = `SpaceStore.createGroupSteps(clean, resume)`
(NET, in this order: the space, its name, then each person; `groupMembersToAdd`
never adds you); outcomes per `SpacesView.afterFailedCreate` and
`halfMadeWords`. A space step that failed lists the spaces again to tell:
found → made but not finished (it carries on from the name); a fresh listing
without it → nothing was made (`Nothing was made. Try again.`); a listing
that failed → it can't tell.

**States** (each a centred page: an `h1`, one lede, a foot with a status
line (announced) and the actions):

| State | Title | Lede | Status (foot) | Actions |
|---|---|---|---|---|
| spaces not known yet (cold link) | `Make a private group` | `LoadingRegion` `Checking whether private spaces work on this account` | | |
| the check had no answer | `Couldn’t check whether groups work here` | `spaceGate.line` (+ ` {after}`): online `The check didn’t get an answer. Check again in a moment.` (+ ` If it keeps happening, sign out and back in.` when refused); offline `You’re offline. Checking needs a connection.` | after a check: `Still no answer. Try again in a moment.` | `Check again` (busy `Checking`, disabled offline) → `refresh(force: true)` |
| spaces off here | `Groups aren’t available here` | `Groups need private spaces, which don’t work on this account yet.` | | `See why` → replace with `.spaces` (§16) |
| made, not finished | `The group is made, but not finished` | `halfMadeWords` (below) | offline `You’re offline. Finishing it needs a connection.`; after a retry `It still didn’t finish. Try again in a moment.` | `Open it as it is` (secondary) → `.group(uri:, handoff: { add: the people not added, name: when unnamed })`; `Finish it` (busy `Finishing`, disabled offline) |
| couldn't tell whether it was made | `Couldn’t tell whether it was made` | `The answer didn’t come back. Check again before trying once more, so you don’t end up with two groups.` | offline `You’re offline. Checking needs a connection.`; after a check `Still couldn’t tell. Try again in a moment.` | `Check again` (busy `Checking`) |

`halfMadeWords` (the name is written before the people, so a stop at the
name means nobody picked is in it yet either): name failed → picked people
→ `It’s made, but its name didn’t save, so it shows as “A private group”
for now, and {the person you picked isn’t | the {n} people you picked
aren’t} in it yet.`, none picked → `It’s made, but its name didn’t save, so
it shows as “A private group” for now.`; stopped with nobody left →
`Setting it up stopped part way.`; else `Adding people stopped part way, so
{the person you picked isn’t | the {n} people you picked aren’t | {k} of
the {n} people you picked {isn’t|aren’t}} in it yet.`

**The form** (phone: one column; iPad: the form max 520 beside a preview):

- `h1` `Make a private group` (32/36 phone, 36/42 iPad).
- `Field` `Name`, max 100, no placeholder, no autocomplete; error (after a
  try) `Give the group a name.`
- `PeoplePicker(label: "Who’s in it", verb: "Add", hint: "You’re in it. You
  can add people later too.")`.
- `PrivacyNote(.space)` with `SPACE_COPY.ownGroupLead`, then
  `notEncrypted`. Adding someone doesn't tell them: the group's page offers
  Copy invite link for the people who haven't joined.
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
- Success: toast `{name} is ready.` and replace with `.group(uri:)`.
- **Leave guard** (exit with a name or people chosen, before it is made):
  `ConfirmSheet` title `Leave without making {name}?` (else `Leave without
  making it?`), message `What you’ve set up so far isn’t kept.`, buttons
  `Keep going` / `Leave`; its close button is named `Keep setting it up`.

### 6.8 `PeoplePicker` (`PeoplePicker.jsx`)

For inviting to a challenge and adding to a group. Value `[{ did, handle,
displayName }]`, max 50.

- `FieldLabel` (`label`), an optional hint line (caption, described-by), the
  chosen as removable chips (a list labelled `Invited` for the verb
  `Invite`, else `To add`; `Chip(.neutral,
  .lg)` showing the display name or `@handle`, remove button `Remove
  {name}`; removing moves focus to the next chip, else the previous, else
  the search field).
- `SearchField` (labelled `label`), placeholder `Find people by name or
  handle`, disabled when full; Return adds the top match (never submits the
  page); ↓ (hardware keyboard) moves from the field into the matches, ↑/↓
  between them, ↑ from the first back to the field; `ActorSearch(limit: 6, minLength: 1)` with `exclude` = chosen +
  `exclude` + `BlockSet.both` + you; nothing is searched offline.
- A status line (always mounted, announced), first that applies: offline `Finding people needs
  a connection.`; a search that didn't answer `Couldn’t search just now.`
  (ink with the alert icon) with a `text` sm `Try again` under it (busy
  `Searching again`; → `ActorSearch.retry()`; when it answers and the
  button goes, focus goes back to the search field, since the picker may
  sit in a sheet); a settled empty search `Nobody matches that yet.`
- A second, hidden status says what the screen shows without words (WCAG
  4.1.3), when the line above says nothing: `Searching` while a query
  loads; `{n} {person|people} found` once its matches land; with no query,
  what the last add or remove did: `{name} added, {n} invited` (verb
  `Invite`) or `{name} added, {n} to add`, and `{name} removed` (said
  once: typing clears it).
- Matches (online, query, results): a list labelled `Matches`, rows (md):
  title the display name or `@handle`, subtitle `@handle` when named, 36 pt
  avatar, no chevron, read with the verb first and then what the row shows
  (`{verb} {name} @{handle}`: the verb a hidden prefix of the title, so the
  name holds the visible words, WCAG 2.5.3); tap adds it,
  clears the query and refocuses the field.

### 6.9 `ChallengeIcon` (`ChallengeIcon.jsx`)

`TrackerGlyph(name: Groups.challengeGlyph(v, trackerGlyph))`: a trophy for
a race, the counted tracker's own glyph for a streak; without a tracker, a
streak wears the glyph its own setup makes (`TrackerGlyph.challengeAsTracker
(v)`). Decorative (`.accessibilityHidden(true)`).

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
(then the request is forgotten).

A challenge in a group, signed in, from a link (not in the store): where
private spaces don't work on this account the page never asks to open the
group (nothing of it could be read): `SpacesOff`, worded by
`SpacesView.unreadSpaceWords("challenge", gate:, group:)` (`group` the
group's kind, `Challenge.jsx:1211`), a page titled
`Challenge` holding an `EmptyState` (live): a sign-in that doesn't cover them
(`not-granted`, `scope`) → `This challenge can’t be opened here` / `It’s
kept in a private group. Sign out and back in to open it.`; another failed
gate → `This challenge can’t be opened here` / `It’s kept in a private
group, and private spaces aren’t available on this account.` (in an Open
Social group each reads `a group`: `It’s kept in a group. Sign out and back
in to open it.`, `It’s kept in a group, and private spaces aren’t
available on this account.`; final sweep S2); the check had
no answer → `Couldn’t check whether groups work here` / the gate's line,
with `Check again` (secondary, busy `Checking`, disabled offline) →
`SpaceStore.refresh(force: true)`; the others' action is `Groups and
challenges` (secondary → `.groups`). Where spaces work and the group isn't
one of yours (`SpaceStore.linkState(space) == .confirm`), the page is
`SpaceLinkConfirmView(name: "challenge", uri: space, onOpen:)` (§1.4):
nothing is read until Open it, which confirms the link
(`SpaceStore.confirmLink(space)`) and reads again.

### 7.2 Reading the record (`ChallengeReads`, port of `useChallengeRecord` + `useGroupsChallenges`)

- Yours: from the store (`challenges`).
- Someone else's public one: `getRecordFromPds(did, collection, rkey)`
  (PDS). A 400/404 answer means **gone** (`missing`); anything else (offline,
  PLC or host not answering) is **unreachable** for now and is tried again
  next time. Public challenges read are kept on this device per account
  (they are public records) so a joined one opens offline.
- One in a group space: read across the group's members
  (`GroupChallenges.load(space)`, through `/spaces/read`): only a whole read
  of the group that didn't hold it, or a refusal that the group is gone for
  you (`not-member`, `deleted`, `deactivated`), says it is gone; any other
  refusal is unreachable for now. `ChallengeReads.readState(uri)` →
  `ready | gone | unreachable | loading | unread`: `unread` while its group
  still waits for Open (nothing was read, so never `unreachable`); a read
  that gave up waiting for the spaces store to know your groups is
  `unreachable`, with Try again.
- One read per URI per session unless `retry()`; deduped while in flight.
- `{ challenge, local, loading, missing, unreachable, members, retry }`
  (`members`: signed out with a space URI; nothing is read, §7.15).
- **The one challenge read.** `ChallengeReads.read(uri)` (over
  `SocialCaches.remoteChallenges`' `readChallenge`: a public one off its
  owner's PDS, once a session, kept on this device per account) is the read
  file 11 §3.8's `JoinedChallenge` (Home's rail and the check-in summary)
  calls for the challenges you joined, so the rail, the summary and this
  page agree; `cachedChallenge(uri, myDid)` names another challenge where
  this device knows it (the leave sheet, §7.8).

**Page state** (first that applies): a permalink whose handle didn't
resolve →
`UnresolvedLinkView(status:, retry:, what: "challenge", action: Groups and
challenges (secondary sm → .groups))` under the title `Challenge` (§1.2);
no URI, or loading with nothing to show, or (not found yet
and the store not ready; signed out the store never loads, so the read
alone says when it is done) → the loading state: title `Challenge`,
`LoadingRegion` `Loading the challenge` (three lines). Before the loading
state: signed out with a space URI → the unavailable page's `members` row
(§7.13); spaces off here → `SpacesOff` (§7.1); a group that asks first →
`SpaceLinkConfirmView` (§7.1). Nothing and not loading → the unavailable
page (§7.13). Else the page.

### 7.3 The board (`ChallengeBoardModel`, port of `useChallengeBoard`; shared with Groups' rows, Friends' cards and Home's rail)

Inputs: the challenge, `myDid`, `joined`, the tracker you count it with,
`active` (false reads nothing), `now`. Output `{ kind: group | public |
none, ranked, loading, partial, error, measure, status, answered, retry }`
(`retry` reads the board again: the standings' Try again). A board read in
part ranks nobody: `Groups.rankedBoard(board)` is empty then, so the hero
gives your own figure and the head no count of people:

- `status` (joined): `store.challengeSelfProgress(challenge)` (the goal
  engine over your tracker's entries inside the window).
- **A group's challenge** → `GroupBoardModel` (port of `useGroupBoard` over
  `useSpaceLeaderboard`): the field from the members' repos
  (`spaceService.loadSpaceChallengeField(oauthClient, space, substrate)`,
  BFF `/spaces/read`; boards of the same space and substrate that mount
  within 400 ms share one read, `useSpaceField`), each participant scored
  by `Challenge.progressFor(v, tracker, entries)` (the same engine as
  yours); **your own row comes from this device** once the store is ready
  (join, leave and log show at once, offline too); after your writes are up
  (online, outbox drained, 700 ms settle) the field is read again. Ranked by
  `Groups.rankRows(rows, v)` (order: `desc`, `asc` for limits with a target
  and decreasing reaches, `progress` for ranges; ties share a rank).
  `partial` when not every member could be read (a server that didn't
  answer, a read that ran out of time or of its call budget, or a writer
  list cut short); `error` a read error. The field is two reads through
  `/spaces/read` (every member's participant records, shared by the boards
  of every substrate on a page that read within 400 ms, then entries and
  trackers only for the participants who count with their own tracker of
  that substrate; file 03 owns the call): either read partial makes the
  board partial, a refusal of either is the board's.
- **A public challenge** → `ChallengeStandings` (port of
  `useChallengeStandings`): only when `Groups.boardMeasure(v)` is `total`
  (a reach that adds up: number sum, list entries) or `days` (a streak, read
  as days logged); `challengeService.loadChallengeStandings(uri)` (AV,
  `trackerapp_challenge_leaderboard`), names from `getProfiles`, values
  `standingValue(row, v)` (unscaled); blocked either way dropped. Your row
  is replaced by `boardSelfValue(v, status:, entries:, now:)` (fresh from
  this device, measured the board's way); you are added when the view hasn't
  caught up with your joining (unless it is invite only without you,
  `notInvited`). `answered` = the AppView answered (an empty board is then
  true **only once the AppView is proven live**: rows mark it live; the
  web since P6.18, §19.1 item 1). `failed`: set up but the read didn't come
  back (offline, or the AppView not answering); `retry()` reads it again,
  and so does `SyncState.online` turning true after a failure (§19.1 item
  19).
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
retry }`: a configured AppView answers 0 until the consumer runs, so a 0
means nobody only once `AppViewTrust.live` (a count above 0 marks it);
`failed` and `retry()` as the standings', and it reads again when the
device comes back online.

### 7.4 Phone layout (D13), top to bottom

The page fills the screen; the tab bar is hidden when there is a foot.

1. **The band** (`SolidHero`, file 10, in the challenge's colour,
   `challengeColor(challenge, colorTrackerFor(...))`). Keep the system
   navigation bar, transparent, tinted on-solid
   (`.toolbarBackground(.hidden)`, `.toolbarColorScheme` dark for every label
   but mustard), so swipe-back works: back `Groups and challenges` (or
   whatever is underneath). Trailing items:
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
   - eyebrow with a 14 pt icon (lock in a group, globe for a public one
     and for a hosted group its admins opened to anyone):
     `Groups.eyebrowFor(space:, isOpen:, visibility:, count:)` (`isOpen` the
     group row's, `SpaceStore.groupRow(for: space)?.hosted?.isOpen`, the
     JS `open`; 00 §5): `Public
     challenge`, `Challenge by link` (unlisted), `Private group`, `Group`
     (open to anyone), with ` · {6 people}` when known (`max(board rows when
     2+, people count)`; none from a board read in part);
   - title the name (else `Challenge`), the screen's `h1`;
   - description `Groups.ruleSentence(v, now)`: `Most km in October. Ends
     Saturday 31 October.`; `Reach 100 km in November. Starts Sunday 1
     November.`; `Reach 400 km from 20 September. Ends Tuesday 20 October.`;
     ended → `… Ended {day}.`;
   - the figure: on a board of 2+ with you on it: value `3rd` and the aside
     **`47.6 km`** over `4.4 km to 2nd` (`gapWords`: `{gap} to {rank}`,
     `{gap} ahead of 2nd`, `Level with {rank}`; ranks, never names); while
     the board is still being read (joined, tracker present, not upcoming,
     no ranked rows yet) no figure: the rank's shape (a 96 pt wide skeleton
     the figure's line height, 60 phone and the hero token on iPad, radius
     12, and beside it two lines 8 apart, 72×16 and 112×12, all filled with
     the label's `l.glass`) with the hidden words `Loading
     your place`, rather than your own figure that turns into a rank a
     moment later (as the Friends card does); else
     (joined, tracker present, not upcoming) your own reading
     `standingFor(...)`: value `17` unit `of 18 days`, `47.6` `of 100 km`,
     `47.6` `km`; else none. A streak, or a board of days logged, counts
     days, never the template's unit: no unit, and days in words (`1 day`,
     `5 days`, the web's `homeModel.daysFmt`).
2. **The panel** (`SolidPanel`, rising over the band, padding 20/16):
   1. the reason line (secondary 600 `ink2`) when there is one, first that
      applies: the tracker you count it with is in a group closed to you
      (joined, not ended: `SpacesView.closedLockOf(tracker)`, else the
      page's `SpaceStore.closedCode(space)` when the tracker is in the
      challenge's group) → the lock line `closedTrackerWords(code)` (file
      12 §7.4), left out when Standings already said the group is closed,
      then ` Stop still works, and keeps the session on this device.`
      (`CLOSED_STOP_WORDS`) when the main action is Stop; archived →
      `{tracker name} is archived. Unarchive it to log again.`; the tracker
      page's own reason (`TrackerPage.mainAction(...).reason`, e.g. "It logs
      itself from another app"); not joined, joinable, invite only →
      `This challenge is invite only. Its board counts only the people it
      invites.` **Your place unknown** (not joined in the store and your
      own records not `.known`, read with `spaces: true`, §1.3, so not being
      in it isn't known: `placeUnknown`):
      no reason line; when the store's load failed or waits on the
      connection and the challenge hasn't ended, a `ReadFailedLine` (no Try
      again of its own: the foot has it) in its place: online `Couldn’t
      load your challenges, so whether you’re in this one isn’t known yet.`,
      offline `Whether you’re in it shows when you’re back online.`; when a
      board row is you (so you are in it and only the tracker is unknown):
      `Couldn’t load your challenges, so the tracker you count it with isn’t
      known yet.` / `The tracker you count it with loads when you’re back
      online.` The page holds `.loadErrorCard(active:)` meanwhile. "The
      tracker you counted it with is gone" (`trackerGone`) is said only
      once your records are `.known`.
   2. **Standings** (§7.6).
   3. **Invited** (§7.6).
   4. **Notes** (§7.12).
   5. **The foot** (§7.7) as a `.safeAreaInset(edge: .bottom)`.

### 7.5 iPad layout

The band as a rounded card (radius 30) at the top of the 1120 pt column
(padding 40/…/48), the reason line and the foot under it (the foot max 560
pt, not sticky), then `PageColumns`: the main column holds Standings and
Notes as cards; a rail labelled `About your place in it` (only when you
count it with a tracker, or it is an invite-only public one; with no
tracker of yours, as a visitor's, the rail holds the Invited card alone and
takes its name from that card's heading, `The people it invites` standing
in while its people read) holds:

- **Counted with** (`Card`): one row under the card's heading (no list of
  one), titled your tracker's name (else
  `Your tracker`), subtitle the tracker page's Who can see it word,
  `SpacesView.trackerVisibility(TrackerPage.visibilityOf(tracker), group:
  row).word` with `row` the group's `SpaceStore.groupRow(for:)` (else a row
  of its kind alone): `A private group` (a group this app made, or an Open
  Social group kept private), `Open to anyone` (an Open Social group its
  admins opened to anyone), `A private space` (your own), `Public` / `Off
  your profile` (`Challenge.jsx#CountedWith`, final sweep S5), leading the
  tracker's `RowIcon` and glyph, → the tracker page.
- **Invited** (as a card; a handle too long for the rail breaks before a
  dot, `@samlee.bsky` / `.social`, and still reads whole).

### 7.6 Standings and Invited

**Standings** (`Section`/iPad `Card` titled `Standings`, 19/800, rows
straight under):

- loading with no rows and no error: `LoadingRegion` `Loading the standings` (three
  lines); a read that failed stays on screen while Try again reads again
  (busy);
- rows: `Standings` (file 10; label `Standings`, colour, unit unless time;
  rows from `boardRows(ranked, v, days:)`: name `You` for yours else the
  name (else `A member`), value formatted by `fmtFor` (time `1h 06m`,
  numbers at the template's decimals, streak/days plain), the bar fraction
  of the leader (or leader/value for an `asc` board), a row → that person's
  profile), then the note `Groups.boardNote(v, days:)`: `Totals in km, from
  each person’s tracker for this challenge.` (`Averages in km, …` for a
  goal on the mean, `Latest figures in kg, …` for the latest, `Days logged,
  …`, `Streaks in days, …`, `Totals in hours and minutes, …` (`Averages in
  hours and minutes, …`), `Entries, …`, `Steps done, …`, `Totals, …`);
  joined but not counted → `It counts only the people it invites, so the
  board leaves you out.`; then the people-count line below when it applies.
- partial (a group's board some members couldn't be read for, with rows or
  without an error): `HeardFromView` (§1.4) with
  `SpacesView.heardFromRows(ranked, v, days:, hrefFor: the profile)`, the
  unit and colour, Try again → `retry` (busy while the board reads), and,
  with rows, the note `Groups.boardNote(v, days:)` before its one line
  (`Not every member could be read, so someone may be missing. Places show
  once they can be.`). No place and no count of people.
- **The read-failed line** (`ReadFailedLine`, §1.4; Try again →
  `board.retry()` and, when the people count failed too,
  `ChallengePeople.retry()`, busy while the board reads): with no rows, a
  public challenge, the tracker not gone, not "joined but not counted", not
  upcoming and `board.error == "failed"`, it takes the note's place:
  joined → online `Couldn’t load everyone’s standings. This is your own
  figure, from {tracker name | your tracker}.`, offline `Everyone’s
  standings need a connection. This is your own figure, from {tracker name
  | your tracker}.`; else `Couldn’t load everyone’s standings.` /
  `Everyone’s standings need a connection.`
- **The people-count line**: when the people count's read failed, not in a
  space, and the board has one row or none (the head's `6 people` is then
  the count's alone): `ReadFailedLine` `Couldn’t load how many people are
  in it.`, offline `How many people are in it shows when you’re back
  online.`, after the note or the rows' notes (never beside the
  read-failed line), sharing the standings' Try again.
- no rows: your own row (joined, a standing, not upcoming, tracker
  present): a one-row list labelled `Your standing`, title `You`, leading the
  ink `You` avatar (32), value **strong** rest, on the label's tint (56 pt,
  radius 16, `.isSelected`); then the read-failed line when it applies,
  else the note, first that applies:
  - tracker gone: `The tracker you counted it with is gone, so nothing
    counts for you now. Join again to count with another.`
  - a group closed to you (`SpaceStore.closedCode(space)`, a code in
    `CLOSED_SPACE_CODES`) whose read failed: the note
    `SpacesView.closedGroupWords(code)`, a definite no, so no Try again:
    `This group isn’t open to you.` (`not-member`), `[App name] isn’t open
    to this group’s members right now.`, `This group was deleted.`, `This
    group is switched off.`, `This group is on a server [App name] doesn’t
    know.` (`unknown-host`), `This group doesn’t let [App name] open it.`
    (`app-refused`), `This group is on a server [App name] can’t read yet.`
    (`version`);
  - a group's: error (not upcoming) → `ReadFailedLine` `Couldn’t load the
    group’s standings.`, offline `The group’s standings need a connection.`;
    upcoming → `The standings start when the challenge does.`; else `Nobody
    in the group has joined yet.`
  - joined, not counted: `It counts only the people it invites, so its
    board leaves you out.`
  - upcoming: `The standings start when the challenge does.`
  - (`a standing` here means `standingFor` gave one: not upcoming, the
    tracker not gone, a status to read)
  - the board's own read answered, the AppView is proven live and a board
    measure (`AppViewTrust.live && board.answered && board.measure`, the
    web's test since P6.18, §19.1 item 1): joined with a standing →
    `Nobody else has logged anything for it yet.`, else `Nobody has logged
    anything for it yet.`
  - otherwise: joined → `Everyone’s standings show here once they’re
    online. Until then this is your own figure, from {tracker name | your
    tracker}.`, else
    `Everyone’s standings show here once they’re online.`
- in a group, under it: `PrivacyNote(.space(notEncrypted:))`, led for an
  app-made group by `Only the group’s members can see these standings and
  notes.` (when you can post notes) or `Only the group’s members can see
  these standings.`, and for a hosted group by
  `SpacesView.hostedStandingsLead(row)` (`hostedLead`, or `hostedOpen` once
  its admins opened it).

**Invited** (an invite-only public challenge: its `allowlist` minus you;
names from `getProfiles`; hidden when none or in a space): `Section`/`Card`
`Invited`, a list labelled `Invited`, rows: title the display name or
`@handle` (else `Someone`), subtitle `@handle` when named, 36 pt avatar,
value `Level {n}` when their XP is known (`UserLevelCache`), → profile.

### 7.7 The foot (`Foot`)

Shown when there is a main action, a join, you can invite, or your place
needs asking again (below); never signed out (§7.15).

- `canInvite`: never in a group closed to you (`SpaceStore.closedCode(space)`
  non-nil); in a group → `Groups.inviteMode(space, myDid)` is non-nil (an
  app-made group: `add` for its owner, `link` for anyone else in it; a
  hosted group: nil, its admins run it on its own site); public → not ended
  and (joined or owner).
- **Your place unknown** (`placeUnknown`, §7.4): neither Join nor Join
  again is offered (Join would rewrite your place in it), and the
  `join: true` request waits for your records. When the store's load
  failed and the challenge hasn't ended, the foot offers `Try again`
  (secondary, full; busy `Loading again`) → `StoreRetry` (§1.4), in Join's
  place.
- **Invite** (secondary; full when it is the only button) → the invite
  sheet.
- **Main action** (`label` variant in the challenge's colour, full):
  joined, the tracker present and not ended → `TrackerPage.mainAction(tracker,
  entries, running, ctx, now)` worded by `Groups.actionWords(main, name)`:
  `Log a run` / `Log Run` (already names it), `Start Reading`, `Stop
  Reading`, `Add a note to Garden log`, `Pick one for Mood`, `Write in
  Journal`, `Unarchive Run`, `{label}: {name}`. Tap: `sheet` → log sheet
  (`OverlayCenter.openLogSheet(trackerUri:)`), `start` → start the clock
  with its toast, `stop` → stop with its toast, `milestone` →
  `toggleMilestone`, `unarchive` → `toggleArchive(tracker)`. With the
  tracker in a group closed to you (above) only Stop on a clock already
  running is offered (the store's one write there, as file 12's
  `LockedFoot`); no other main action (`Challenge.jsx#Page`'s
  `trackerLock`, wave 6e L4, `a1a2ca3`).
- **Join** (`label`, full): not in a group closed to you, joinable (has a
  substrate, not ended, not a game), counted and your place known → not joined: `Join`; joined but the tracker is gone:
  `Join again` → the join sheet (dismissing a "You left" toast first).
  Once you join, the sheet goes with Join: VoiceOver focus moves to the
  foot's new main action ("Log Run") once it is there, unless something
  else has taken it (the sheet's `onJoined`, spec §8, WCAG 2.4.3).
- Sizes: phone lg (56), iPad md.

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
  joined with a copy made for it (`ChallengeEdit.leaveModel(challenge:,
  participation:, tracker:, entries:, participations: store.participations,
  nameOf:)` → `{ copy, entries, label, also, note }`: joined via
  clone and the tracker's `source` is this challenge): a `Checkbox`
  `Also delete my copy ({nothing logged yet | 1 entry | 12 entries})`, off
  by default, described by `LeaveModel.note` when another of your
  challenges counts with the same copy (deleting it takes it out of those
  too): `It also counts for {name}.` (`nameOf` names it from the store's
  challenges or `ChallengeReads.cachedChallenge`), `It also counts for
  another challenge.` (no name known), `It also counts for {n} other
  challenges.` The delete is still offered (the web's answer to §19.1
  item 8). Buttons `Stay in` / `Leave` (`Leave and delete` when ticked),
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
  `{name} is deleted.` (else `The challenge is deleted.`); replaces the page
  with `.groups`.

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
    public for a public challenge): title `Your {Run} tracker`, description
    `Groups.qualifyWords(challenge, tracker)`: `What you log in Run from 1
    November counts, so you log once. It’s public and uses km, so it
    qualifies.` (in a group: `It’s in this group`; no unit: ` and is set up
    the same way`), the tracker's colour and glyph;
  - the copy card: title `A new tracker for this`, description `Starts
    empty, set up exactly like everyone else’s.` plus, when a check-in
    already asks for a compatible tracker, ` Your check-in would ask for it
    as well as {Run}.`; when chosen and a check-in applies (not in a
    space), a `Checkbox` inside it: `Add it to the {Evening} check-in`
    (else `Add it to a check-in`), on by default. The check-in is the one
    that already holds a compatible tracker, else the first valid one. Web
    bug to fix, not copy: `joinModel` stores a nameless check-in's name as
    `"your"`, so `checkinWords` prints `Add it to the your check-in` and
    its `Add it to a check-in` branch is unreachable (verified with node;
    §19.1 item 23): keep `name` nil for a nameless check-in.
  - The default each time it opens: the first compatible tracker, else the
    copy (D-3). Focus starts on the first card (the first compatible
    tracker, else the copy), which is the default.
  - **No copy where the store would refuse one** (wave 6e L1 in
    `a1a2ca3`; the reasons widened by the final sweep's S3):
    `SpacesView.joinCopyLockOf(challenge, group: groupRowFor(space),
    writable: writableGroups contains space, closed:
    SpaceStore.closedCode(space), gate:, covered:)`, with `gate` and
    `covered` from `SpaceStore.groupOfferWhy(space)` (`JoinSheet.jsx:54`
    and `:87`), holds (a group closed to you; an Open Social group its
    admins opened to anyone, one that hasn't added [App name], one where
    private spaces don't work here or this sign-in doesn't cover groups on
    a group host, or one whose row doesn't say yet that it is private): the
    copy card isn't offered, and its `line` stands under the choices, the
    tracker store's own toast word for word (`newTrackerGroupWords`: `This
    group is open to anyone, so a new tracker can’t go in it.`, `This group
    hasn’t added [App name] yet, so a new tracker can’t go in it.`,
    `Groups aren’t available here yet, so a new tracker can’t go in this
    one.`, `Your sign-in doesn’t cover groups yet, so a new tracker can’t go
    in this one. Sign out and back in to use them.`, `Couldn’t check whether
    groups work here, so a new tracker can’t go in this one.`, `Your sign-in
    doesn’t cover groups on other servers, so a new tracker can’t go in this
    one.`, `This group hasn’t loaded, so a new tracker can’t go in it.`;
    closed, `closedGroupWords`). A copy picked
    before the lock came is no pick. With no compatible tracker either,
    nothing can be joined: no choices, no privacy sentence, the line then
    `{line} None of your trackers in the group can count for it.`
    (`JOIN_NONE_IN_GROUP`), and the foot is one `Close` (secondary, full).
    The tracker store's own refusal (`createTracker`, 02) is a backstop, and
    when it answered nil for that reason the sheet adds no second toast.
- The one privacy sentence (`PrivacyNote(size: .md, tone: .ink)`):
  public (globe) `Groups.joinSentence(challenge)`: `Joining is public: your
  name and {November km | your km | October time | your time | your days |
  your progress} show on the board. Leave any time; what you log stays
  yours.`; in a space (lock, + not-encrypted) `Joining shows your name and
  {…} to the group’s members. Leave any time; what you log stays yours.`
  Shown only where you can join.
- Foot `Cancel` / `Join` (busy `Joining`), or `Close` alone when nothing can
  be joined (above).
- Join with a tracker: `joinChallenge({ challengeUri, trackerUri,
  substrate, joinedVia: "bind", displayName: session.displayName })` (OFF;
  the participant rkey is deterministic, so joining again upserts); toast
  `You joined {name}. {tracker} counts for it.`
- Join with a copy: `joinChallengeByClone(challenge, displayName)` (OFF; nil
  → toast `This challenge can’t be joined with a copy.` error); the copy
  takes the challenge's colour (the page's resolved `color`) when that
  colour is not `grey` and the copy has none (`updateTracker(copy, {
  color })`); ticked and not in a space → `toggleCheckinTracker(checkin.id,
  copy.uri)`; toast `You joined {name} with a new tracker.` A bind that
  `joinChallenge` refuses (nil) closes nothing and toasts nothing. Names
  fall back to `the challenge` and `Your tracker` in the toasts.
- Haptic `.success` on join; `onJoined` runs before the sheet closes, so
  the page can move focus to what took Join's place (§7.7).
- **Apple Health (iOS only; file 20, owner decision pending).** When the
  chosen compatible tracker fills from Apple Health and its values are not
  published (they stay on the device by default), the card's description
  adds file 20's consent sentence and a `Checkbox` inside the card (off by
  default), worded by file 20, e.g. `Publish my daily {km} from Apple Health
  to my public record so it counts.` Join stays disabled for that card until
  it is ticked (a hint says why); ticking it turns publishing on for the
  tracker (file 20's reconciler then writes `auto` entries) before
  `joinChallenge`. The copy card needs no consent (it is logged by hand).

### 7.10 Invite (`InviteSheet.jsx`)

What it does follows `mode` (`Groups.inviteMode(space, myDid)`): `public`
(not in a group), `add` (an app-made group you made), `link` (an app-made
group someone else made). A hosted group never opens this sheet (`nil`:
its admins run it on its own site).

- **`link`**: title `Invite people to the group`, message `Only the person
  who made the group can add people. Someone they’ve added joins from its
  link.`; body `PrivacyNote(.space(notEncrypted:))` with
  `SPACE_COPY.ownGroupLead`; foot `Cancel` / `Copy invite link` (primary) →
  `ShareActions.copyLink(the group page's URL, "Invite link")`, closing on
  success.
- **`add`** and **`public`**:
  - Title: `add` → `Add people to the group`; else `Invite people to
    {name}` (else `this challenge`).
  - Message: `add` → `SPACE_COPY.inviteSend` (`Adding someone doesn’t tell
    them. Send them the link privately.`); invite only and not yours
    (`closed`) → `Mention them in a post on Bluesky with a link to it. It
    counts only the people its maker invites, so they can’t count unless its
    maker adds them.`; else `Mention them in a post on Bluesky with a link
    to the challenge.`
  - Body: `PeoplePicker(label: add ? "Who to add" : "Who to invite", verb:
    add ? "Add" : "Invite")` (search focused on open unless touch); then
    `PrivacyNote(.space(notEncrypted:))` with `SPACE_COPY.ownGroupLead`, or
    `PrivacyNote(.public)` `The post is public on Bluesky, like any post.`
  - Foot `Cancel` / `add` → `Add them` (busy `Adding`), else `Write the
    post` (busy `Opening the post`). It is never `.disabled` (architecture
    rule 8, §19.1 item 7): with nobody picked it stays in reach, its hint
    `Pick someone to add first.` (`add`) or `Pick someone to invite first.`,
    and a press moves focus to the search field; offline a press toasts
    (info) `Adding people needs a connection.` (`add`) or `Sharing to
    Bluesky needs a connection.`
  - Send: `add` → `addMember(space, did)` per person (NET; the store toasts
    a failure); when any went in, toast `Added {name} to the group.` (one)
    or `Added {n} people to the group.` (`groupDoneWords`, success, 6 s)
    with the action `Copy invite link` (adding someone doesn't tell them),
    then close. `public` → when you made it and it is invite only, add them
    to the allowlist (`updateChallenge(challenge, { allowlist })`, OFF);
    then close and open the composer with `challengeInvitePayload(challenge:,
    mentions: people, session:)` (the invitees @-mentioned, the link card,
    the OG image). The payload is nil for a challenge in a group (never
    posted: a post would name the group in public).

### 7.11 The owner's edit (`EditSheet`, `utils/challengeEdit.js`)

- Title `Edit {name}` (else `Edit the challenge`); description `What it
  counts and how it’s won stay as they are.` Focus the name on open (not on
  touch).
- Fields (`ChallengeEdit.editModel(challenge, now:, others:)`, where
  `others` = people other than you in it: a group's board rows minus you
  when read cleanly; a public one's people count minus you
  (`othersJoined(count, joined)`) **only when the AppView is proven live
  and the count answered**, else nil (the web since P6.18, §19.1 item 1)):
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
    the current end when that is later, and the hint is `Someone else has
    joined, so it can only move later.` (`EditLock.laterOnly`, `others > 0`) or,
    while who joined is unknown (`others == nil`), `It can only move later
    until who has joined can be read.` (`EditLock.laterUnknown`, the web
    since P6.18, §19.1 item 24));
  - `Target` (only when the goal has one, `targetValue > 0`: number amount
    with its unit, stored scaled (`scale` clamped 0–6, step `1/10^min(scale,
    2)`); `hours` for time (seconds ÷ 3600 rounded to 2 decimals, step 0.5,
    saved `round(h × 3600)`); `entries`/`rows` for list, dataset or a
    `basis: count` goal (whole, saved truncated); editable while `others ==
    0` and not ended; hint the lock reason, else, when your copy was made
    for it, `Your copy takes the new target too.`). A target is saved only
    when it changed, as `goal: { ...goal, targetValue }`.
  Native: `DatePicker` (`.compact`) with `in:` ranges from the model; a
  read-only field shows the date as text with the hint.
- Foot `Cancel` / `Save` (busy `Saving`). `ChallengeEdit.editFields(challenge,
  draft, model)` → problems (`Pick a start.`, `It can’t start in the
  past.`, `Pick an end.`, `The end is before the start.`, `It can’t end in
  the past.`, the end's own lock reason (whichever of `laterOnly` and
  `laterUnknown` applies), `The start is after the end.`, `Give it
  a target above 0.`) mark and focus the field; else `updateChallenge`
  (OFF), and with a new goal and a copy made for it `updateTracker(copy, {
  goal })`; toast `{name} is saved.`

### 7.12 Notes (`Notes.jsx`, `useChallengeNotes`)

**Model** (`ChallengeNotesModel`): a note is a `…comment` with the
challenge as its subject.

- Public challenge: everyone's from the AppView (`loadEngagement(uri, …,
  localOutgoing:, onError:)`'s comments with the §1.3 block pair, dark →
  empty) plus your own read off your repo
  (`agent.com.atproto.repo.listRecords(comment, 3 pages of 100)`, filtered
  to this subject; none signed out), so yours show today on any device.
  Signed out a public challenge's notes are read from the AppView as
  anyone's are.
- `{ notes, loading, failed, retry, retrying, busy, post }`: a read that
  didn't come back (the AppView or your repo not answering, or offline)
  sets `failed`, which is not the same as nobody having left a note: what
  did come back still shows, `retry()` reads again (`retrying` while it
  does, keeping the notes it showed), and it reads again by itself when
  the device comes back online.
- Group challenge: every member's from the group (`readAcrossMembers(space,
  [comment])`, BFF), works today. A read the group refused carries its code
  (`refused`).
- Your posted notes kept on this device until a read returns them
  (`tracker-challenge-notes-<did>`, 30 per challenge). Blocked either way
  dropped (your own blocks at once). Merged and sorted oldest first
  (`GroupsNotes.mergeNotes`).
- `post(text)`: trimmed, clipped to 1500 Unicode scalars (`NOTE_MAX`,
  `Array.from(text).slice(0, 1500)`: code points, not grapheme clusters);
  `postComment({ subjectUri, subjectDid: maker, subjectCollection:
  challenge NSID, text })` (OFF; in a group it is written into the space);
  error toast `Couldn’t post the note. Try again.`

**View** (`Section` titled `Notes` on phone, 20 pt after the section above;
a `Card` on iPad). Hidden when you can't post, there are none and the read
didn't fail (a failed read keeps the card, even for someone who can't post),
and also when the only thing to say is that the group is closed to you and
the page has said it already (`closedSaid`: Standings or the foot's reason
line), so the fact is said once (spec §7).

- Who can post: joined or owner, signed in.
- Above the notes: a failed read in a group closed to you (the read's own
  refusal when it is one of `CLOSED_SPACE_CODES`, else the page's
  `SpaceStore.closedCode(space)`) → the note
  `SpacesView.closedGroupWords(code)` (§7.6's words), unless the page has
  said it (`closedSaid`), a definite no either way: no Try again, no note
  field (the store would refuse the note) and no `Join it to add a note.`; any other failed read → `ReadFailedLine` `Couldn’t load the
  notes.` (offline `The notes load when you’re back online.`) with Try
  again (busy while `retrying`); else, while the first read is out and you
  can post, a note's place (a 32 pt circle and a 60% × 14 line, a
  `LoadingRegion` labelled `Loading the notes`) holds the field where it
  lands.
- Each note: `FeedRepliesView` row: name `GroupsNotes.noteAuthor`: `You`
  (your initials on the avatar), else the display name, else `@handle`,
  else `A member` (group) / `Someone`; someone else's note (once it names a
  record) has a More menu `More: {who}’s note` with `Report this note`
  (target `{ type: comment, noun: note, … }`) and `Block {who}`.
- Can post: the field named `Add a note`, send `Post` (`Posting` while
  busy), the note under it: `notesPrivacy`: public `Notes are public, like
  the challenge.`; unlisted `Notes show to anyone who opens the
  challenge.`; a group's says nothing here (the standings note names
  notes); offline adds `Yours goes when you’re back online.` After a post,
  keep the field in view (`ScrollViewReader.scrollTo` the field).
- Can't post: the notes read-only, then (joinable, counted, your place
  known, signed in) `Join it to add a note.` Signed out: read only, with no
  More on a note and no line under them (the public bar is the way in).

### 7.13 Unavailable (`Unavailable`)

Title `Challenge` in the navigation bar; an `EmptyState` (live):

| Case | Title | Message | Actions |
|---|---|---|---|
| gone | `This challenge is gone` | `It may have been deleted, or it is in a group you are not in.` | joined: `Remove it from your list`; else `Groups and challenges` |
| unreachable, online | `This challenge can’t be reached` | joined: `Its host didn’t answer. Try again, or take it off your list if it doesn’t come back.`; else `Its host didn’t answer. It may load if you try again.` | `Try again` → retry; joined also `Remove it from your list` |
| offline | `This challenge isn’t on this device yet` | joined: `It needs a connection to load. You can still take it off your list.`; else `It needs a connection to load. It opens once you are back online.` | joined: `Remove it from your list`; else `Groups and challenges` |

`Remove it from your list` (busy `Removing`): `leaveChallenge(uri)` (OFF);
toast `It’s off your list.` (info; gone 3.5 s; otherwise 6 s with `Undo` →
`joinChallenge` with the old participation's tracker, kind, `joinedVia`,
display name); then replace with `.groups`.

Signed out there is no place to clear and nothing is kept on the device
for a visitor, so the words are a visitor's and the way on is `What is
[App name]?` (secondary, → the landing; left out where the back slot
already is that link), never Remove or `Groups and challenges`: gone →
`This challenge is gone` / `It may have been deleted, or the link is
wrong.`; unreachable online → as above (`Try again`); offline → `This
challenge needs a connection` / `It opens once you’re back online.` (One
in a group's space is never read signed out and says only that it can't
be shown: title `This challenge can’t be shown`, message
`SpacesView.remoteSpaceWhy("signedout", group: kind)` with the group's
kind (`Challenge.jsx:1100`; final sweep S2): `It’s kept in a private group,
which only its members can open once signed in.` for a group this app made,
`It’s kept in a group, which only its members can open once signed in.` for
an Open Social group, and the same way on.)

### 7.14 Accessibility and idioms

- The band: title `h1`; the figure one element ("3rd, 47.6 km, 4.4 km to
  2nd"); the eyebrow icon hidden.
- Standings: an ordered list, each row one element ("Rank 3, You, 47.6
  km", yours `.isSelected`).
- The foot buttons get `.keyboardShortcut(.defaultAction)` for the main one
  on iPad.
- Native additions: an App Intent and a widget can read your standing
  (§18). Keep the composer behind Share (it adds the mentions, the link card
  and the OG image); a plain `ShareLink` would lose them.

### 7.15 Signed out (a public page; I-3, D-22; data-map §6.11)

A visitor opening a shared link reads the page with no viewer, inside file
11 §2.15's `PublicShell` (both addresses: `/challenge/…` and the record
permalink):

- **Shown**: the band (eyebrow, name, rule sentence; no figure of yours),
  Standings (the public board, as honest about a dark AppView as signed
  in: `AppViewTrust` hedges the same), Invited and the invite-only line
  (`This challenge is invite only. Its board counts only the people it
  invites.`, the one line a visitor's choice turns on), the notes read only
  (§7.12).
- **Not shown**: Share (it posts), More, the sync words, the foot (the
  public bar is the foot), Invite, `Join it to add a note.`, and none of
  the sheets (Join, Invite, Edit, the leave and delete confirms) exists.
  The maker's profile read (only for Report's words) is skipped, and the
  loading state doesn't wait on the store, which never loads.
- **Layout**: on a phone the page no longer fills the screen (the public
  bar's foot follows it, so no `.safeAreaInset` foot); on iPad a rail
  holding only Invited takes that card's heading as its name (§7.5).
- **Back** (`PublicBack(parent: nil)`, handed to the band as it comes):
  pushed, it pops; opened cold on a phone, `What is [App name]?` (file
  10's `BackLink(link: true)`) in the band's on-solid colour; on iPad none
  (the banner's brand is the way to the landing).
- **Unavailable**: §7.13's visitor words.
- **Window title**: `{name} · [App name]` ("100 km in November · [App
  name]"; `Challenge · [App name]` until it shows).

---

## 8. Start something together (`groups/NewChallenge.jsx`; not drawn, D7 to D10 and DD4's language)

### 8.1 Entry

`/friends/groups/new` (`/challenges/new` redirects) →
`FlowRoute.newChallenge(hint: NewChallengeHint(group: String?, invitees:
[PersonRef]))`, a `fullScreenCover` with `FocusScreen`. From Groups' foot or
rail, Friends' empty carousel and rail card, a group's `Start one in this
group` (seeds `group`, starting on "A private group" with it chosen), a
profile's `Invite to a challenge` (seeds `invitees`, as the web does since
P6.18, `seedInvitees`, §19.1 item 4: only a real DID (`^did:[a-z]+:[A-Za-z0-9._:%-]+$`)
with a handle or a name to show, not yours, once each, as `{ did, handle,
displayName }`).

### 8.2 Model (`NewChallengeModel`)

- Draft (`Groups.emptyDraft(now)`): `{ source: nil, trackerUri, kind, unit:
  "", scale: 0, win, target: "", name: "", start: today, end: today + 29
  days, where: "public", group: nil, groupName: "", invitees: [], takePart:
  true }`.
- Steps `what`, `rules`, `who` on one cover. `Groups.metricOf(draft,
  trackers)`; `winOptions(metric)`; `targetKind`; `draftProblem(draft,
  trackers:, now:, step:)` (the last step checks every step);
  `challengeFields(draft, trackers:, myDid:)`; `draftRule`; `bindsAsIs`;
  `takePartWords`; `setupLeaves`; `groupChoices`.
- The groups a challenge can be put in: `SpaceStore.writableGroups` (both
  kinds: an app-made group you made or joined, and a hosted group that
  added this app and keeps it private; never a closed group, nor a hosted
  group its admins opened to anyone; file 02 §3.8), each `{ uri, skey,
  kind, open, name }` with its name (`labelsBySpace`, else the row's;
  `loadLabel` for any app-made one not read yet, since this flow can open
  without Groups having been visited; a hosted group's comes with the
  host's answer).
- A group it opened with (`hint.group`) that isn't among them once the
  groups are known (`status == .ready` and `hosted.status != .loading`)
  reads as unpicked (`group = nil`).
- `netNeed` = `Groups.createNeedsNet(draft, myDid)`: `group` (a new group
  is made now, on the server that hosts your account, not queued), `people`
  (the people picked are added to a group you made, now), or nil (an
  existing group with nobody to add, or a public challenge: the challenge
  and your joining queue like any write).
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
  does it work?`, `Who’s it for?` The steps live in the cover's state, so a
  step change slides the way it goes (file 10's `AnyTransition.flowStep`,
  the web's `stepTransition`: forward on Next, back on Back, a done step
  or a problem's earlier step; none under Reduce Motion); the bar and the
  foot change their words in place.
- The foot (sticky, hairline): when a problem was found, the problem line
  (announced; the same words as the field's error); `Back` (secondary on
  phone, outline on iPad; steps 2 and 3) and the primary (`full`): `Next:
  the rules`, `Next: who it’s for`, then `Create {name}` (else `Create it`),
  busy `Creating`, the `Return` key hint on iPad. A problem marks its field,
  focuses it, and (on the last step, for an earlier step's problem) goes
  back to that step with it marked.

### 8.4 The steps

**1. What it counts** (`WhatStep`):

- `ChoiceGroup` (legend `Start from`, hidden): `One of my trackers` / `How
  it’s set up becomes everyone’s, so all count the same way.` (disabled when
  you have none: `Groups.sourceTrackers`: not archived, a challenge
  substrate (number, time, list, dataset, project; never game), not a
  connected number); `Something new` / `Pick what it counts. Everyone gets a
  tracker set up for it.` Changing resets the win and target.
- Trackers: `ChoiceGroup` legend `Which tracker`, a card per source tracker:
  title its name (else `Untitled`), description `sourceWords(t)`: the kind's
  title, its unit, and `A private space` when in one (`An amount · km`,
  `Yes or no · A private space`), its colour and a 13 pt glyph.
- Something new: `ChoiceGroup` legend `It counts`, a grid (two columns
  phone, three iPad) of tile cards with a 22 pt glyph:
  `An amount` / `Km run, pages read`; `A count` / `Glasses, push-ups`; `Yes
  or no` / `Meditated, no sugar`; `Time spent` / `Reading, practice`;
  `Entries` / `Books finished, walks`. For an amount or a count, a row:
  `Field` `Unit` (max 32; placeholder `km, pages, kg` for an amount,
  `glasses, push-ups` for a count) and, for an amount, `How precise` (a
  radio `Segmented`: `5`, `5.2`, `5.25`, fixed for everyone once made).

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
  - a project: no choice; the lede `The most steps done wins.`
  - When `Reach a target` is chosen, a `Field` inside its card: `Target`
    (`Target, in hours` for time), decimal keyboard, the unit (`h`, `rows`,
    `entries`, or the metric's unit), error `Set a target above 0.`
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
  board.`; `A private group` / `Only the group’s members can open it.`
  (the description only while it isn't chosen: once chosen the privacy note
  under it says who can read the group picked), which when chosen holds:
  `Which group` (a `SelectMenu`, only when there are writable groups: `A new
  group` then those groups, `groupChoices` naming duplicates `Crew, made 3
  October` / `(2)`, a nameless one `A private group`), and with a new group
  a `Field` `Group name`, no placeholder, max 100, error `Name the new
  group, or pick one.`
  Unsupported: the plain line `A public challenge` (one place it can run:
  a line, not a choice of one).
- The privacy sentence: group → `PrivacyNote(.space(notEncrypted:))` with
  `SpacesView.pickedGroupLead(picked, leaves:, setupName:)`: the picked
  group's lead (`groupPrivacyLead`: an app-made group, and a new one,
  `SPACE_COPY.ownGroupLead`; a hosted group `hostedLead`), then, when its
  setup leaves a space (`setupLeaves`), ` Its members see how {tracker name
  | your tracker} is set up.`; public → `PrivacyNote(.public)` `The
  challenge, its board and who joined are public, and so is how {tracker
  name} is set up.` / `The challenge, its board and who joined are public.`
- People: only a public challenge, a new group or a group you made takes
  people here (`inviteMode(group) == .add`): `PeoplePicker`: group → label
  `Add people`, verb `Add`, hint `They become members of the group.`;
  public → `Invite people`, `Invite`, hint `Only the people you invite, and
  you, count on the board. Leave it empty to let anyone join.` Someone
  else's group shows a line instead (secondary 600): a hosted group `The
  group’s admins decide who’s in it.`, an app-made one `Only the person who
  made the group can add people.`
- `Checkbox` (on by default): `takePartWords`: `Take part, counting {Run}`
  when it binds as it is; else `Take part with a tracker set up for it`
  with (when checked) the reason: a tracker in a group (a group is never
  called a space) `{Run} is in a private group, so a new one set up the same
  way counts for you.` for a public challenge, `{Run} is in another group,
  so a new one set up the same way counts for you in the group.` for a
  group challenge; your own space `{Run} is in a private space, so a new one
  set up the same way counts for you{ in the group}.`; `{Run} is off your
  profile, so a new public one set up the same way counts for you.`; `{Run}
  isn’t in the group, so a new one set up the same way counts for you
  there.`
- Offline on this step, when `netNeed` isn't nil, Create stays in reach
  (described by the line) and the foot says why before it is pressed
  (`Groups.createNetWords(netNeed)`, announced): `You’re offline. Making a
  group needs a connection.` (`group`) or `You’re offline. Adding people
  to the group needs a connection.` (`people`).

### 8.5 Create

1. A group: offline with a `netNeed` → toast `createNetWords(netNeed)`
   (error) and stop; a group it can't take (`group` not among the writable
   groups) → toast `You can’t start a challenge in that group.` (error)
   and stop. An existing group you made → `addMember` each invitee (NET;
   failures toast from the store and don't stop it); someone else's group
   takes nobody here. A new group → `SpaceStore.createGroupSteps({ name:
   groupName trimmed, members: invitees' DIDs })` (NET: the space, its name,
   then each person); `stale` or `unsupported` stops silently; no `uri` →
   toast `Couldn’t make the group.` (error) and stop; made part way, it is
   still yours and finished from its page: `failed == name` → toast `The
   group was made, but its name didn’t save. Name it from its page.`,
   `failed == members` → `The group was made, but not everyone was added.
   Add them from its page.` (both error), and it goes on.
2. `createChallenge(challengeFields(...), space:)` (OFF; a public one
   carries the invitees plus you as its `allowlist`; a group's members are
   its list). It returns `RepoRecord?` (file 02): nil (no account) stops
   here, before anything else is written.
3. Take part (`draft.takePart`): binds as it is and same repo
   (`SpaceURI.sameRepo(tracker.uri, challenge.uri)`) → `joinChallenge({
   challengeUri, trackerUri, substrate, joinedVia: "bind", displayName
   })`; else `joinChallengeByClone(challenge, displayName)` and give the
   copy `challengeColor(challenge, colorTrackerFor(challenge, nil,
   trackers, spaceOf))` when that is not `grey` and the copy has no colour.
   The challenge in an existing group (and your joining it) queues like any
   write, offline too; only making a group or adding people needs the
   connection now.
4. Show the done state (the steps all done, the page doesn't jump).

### 8.6 Preview (iPad) and the done state

- **Preview** (`How it will look`, an aside): a card with the challenge's
  row as Groups will show it: title the name, subtitle `draftRule` (`Most km
  in October`), leading `RowIcon` in `challengeColor` with `ChallengeIcon`
  (counted tracker only when it binds as it is and you take part); or
  `Pick what it counts and give it a name to see it here.`
- **Done**: `h1` `{name} is ready` (else `It is ready`); lede: group →
  online `The group’s members can open it now.`, offline (made offline, it
  waits in the outbox) `The group’s members can open it once it syncs.`;
  invitees → `Post the invite so they hear about it. It mentions them on
  Bluesky.`; else `Share it to Bluesky so people can find it.` Foot: group
  → in a group you made, `Copy invite link` (secondary on phone, outline on
  iPad) → `copyLink(the group page's URL, "Invite link")`, with, when you
  added people, the line `SPACE_COPY.inviteSend` above the buttons; then
  `Open it` (primary) → replace with `.challenge(uri:)`; public → a status
  line above the buttons (offline `Sharing to Bluesky needs a
  connection.`, else empty), `Open
  it` (secondary/outline) and the primary `Write the invite post` (with
  invitees) / `Share to Bluesky` → the composer with
  `challengeInvitePayload(challenge:, mentions: invitees, session:)`;
  offline the primary stays in reach (never `.disabled`), its hint that
  line, and a press does nothing (the web since P6.18, §19.1 item 7). The
  exit (`Close`) also opens the challenge.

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

`levelingService.loadLeaderboard(limit: 50, onError:)` (AV, rows with XP above 0 by
XP) once on appear and on `refresh()`, joined with `getProfiles`; shown 20 at
a time (`showMore()` adds 20); each row `{ rank, did, xp, level, title,
flair, name (display name, else handle, else the DID's first 16 + "…"),
handle, avatar, you }` (`level`/`title` from `levelingFromXp(xp)`, `flair`
the equipped badge's legacy emoji, unused by the screen). Blocked either
way are dropped and the ranks close up (`BlockSet.both`); the web filters
the **shown slice** (after the 20-row page), so a page can hold fewer than
20 rows. `loading` starts true; a read that throws still ends `loading`.
`failed`: the last read didn't come back (an error, not an empty board; a
failed refresh keeps the rows it had); `settled`: the first read has come
back, so a refresh keeps the page it has rather than going back to its
loading shape; coming back online after a failed read reads it again by
itself (the web since P6.18, §19.1 item 5).
Supporters: one batched supporter read for the shown
rows. Your own level: `LevelingModel` (§10.2).

### 9.3 Layout

Phone: sub-page, title `Leaderboard`, the list (padding top 16). iPad: a
680 pt column, the board in a surface card (radius `--r-card-lg`, a 1 pt
`fill2` ring).

- Not settled, no rows: `LoadingRegion` `Loading the leaderboard`, four skeleton
  rows in a list labelled `Leaderboard`.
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
  answer just now. Your own level is below.`; else online → trophy, `The
  leaderboard comes online soon` / `Everyone’s levels show here once it’s
  running. Your own level is below.`; offline → trophy, `The leaderboard needs a
  connection` / `It loads once you’re back online. Your own level is
  below.`; action (online and configured) `Try again` (busy `Loading the
  leaderboard`) → refresh; when it brings rows, focus goes to the title.
  Then a one-row list labelled
  `Your level`: you (ink avatar), title your display name (else handle, else
  `You`), subtitle `Level {n} · {title}`, value **XP** ` XP`,
  `.isSelected`, a chevron (it opens), → Achievements. Its accessible name
  is what it shows, in order ("Alex Rivera Level 9 · Committed 4,160 XP",
  the web's comment; WCAG 2.5.3), inside the list named `Your level`; no
  separate label.
- `.refreshable` → refresh.

---

## 10. Achievements (`screens/achievements/Achievements.jsx`; not drawn)

### 10.1 Entry

`/achievements` (You tab), from You's level card and badges row, the level-up
toast's `See it` (any page; file 11 effects), Settings (none today). A cold
link builds `[.achievements]`.

### 10.2 Model (`LevelingModel`, port of `useLeveling`)

- Local: `LevelingCache.derive(_:revisions:now:)` over a `LevelingInput`
  (the store's trackers, entries by tracker, folders, challenges,
  participations, follows and likes as records, dashboards, the referral
  count) with the store's `LevelingRevisions` (04 §2.14.5: the port of
  `cachedDeriveLeveling`, the same answer as `Leveling.derive(_:now:)`,
  reusing what no revision changed; the model owns the cache), recomputed
  when the data changes and when the local day does (streak badges are
  read at `now`, the minute clock) (TrackerKit port of `utils/leveling.js`; XP
  weights mirror the levels view, `sql/017` re-cut through `025`: entry 12,
  autoEntry 3, activeDay 4, milestone 30, tracker 20, folder 8,
  challengeCreated 50, challengeJoined 30, follow 6, like 2, referral 100;
  the counting rules are `deriveStats`', which match `sql/025` exactly (file
  04 §2.14.4: entries count once per tracker, day and `auto` for every
  substrate; `auto`, `backfill` and a step's `done` count only when exactly
  true; a date counts only when it is a real `YYYY-MM-DD`; follows and likes
  count distinct subjects, an object subject counting nothing;
  `challengesJoined` counts every public participant record; records in a
  space earn nothing; backfill excluded); streaks and dashboards feed badges
  only). The curve `50·L·(L−1)`; titles
  `Sprout` 1, `Habitual` 3, `Committed` 6, `Dedicated` 10, `Relentless` 15,
  `Unstoppable` 20, `Legendary` 30.
- `referrals`: `referralService.loadReferralCount(did)` (AV, 0 dark),
  injected into the local derivation.
- The AppView's XP: `levelingService.loadLevel(did)` (AV), re-read when the
  local XP changes, one read shared by every mounted instance on the same
  change (`sharedLevelRead`). What shows is `levelShown(local, remoteXp)`,
  the higher of the two: a total below this device's count (writes not
  indexed yet, which a read made at the moment of a write always is) never
  lowers it (`source: local`); an equal or higher one (referrals, records a
  load here missed) wins, as `levelingFromXp(remoteXp)` for `xp`, `level`,
  `progress`, `title` (`source: appview`); with no answer, local. Swift:
  `LevelShown.make(local:remoteXp:)` (04 §2.14.5).
- `equippedBadge` and `claimedLevel` from the store's `progress` record.

### 10.3 Layout

Phone: sub-page (`Page`) titled `Achievements`; iPad: `PageColumns`, the
main column and a rail.

- **Before the first load** (`store.status != .ready`): hold the shapes, not
  "Level 1 / No badges yet": `LoadingRegion` `Loading your level and
  badges` with a level card shape (55%×26, an 8 pt bar, 40%×13) and a panel
  (45%×18 and two skeleton rows). If that load failed (`status == .error`),
  the page holds `LoadFailedCard` (§1.4) instead, its `LoadRetry` kept by
  the page (it would never fill otherwise).
- **Level panel** (main column): `LevelCard` from
  `YouSettings.levelCardProps(leveling)`: `Level {9}` + title, `{340} XP to
  {10}` (`xpToNext` is an `Int` the card formats in the locale's digits,
  no longer a pre-grouped string), the ink progress, accessible label `Level {9}, {Committed}. {340}
  XP to {10}.` (the card's words in the order it prints them, WCAG 2.5.3;
  the XP in the same digits, `1,140`); note `YouSettings.levelNote`: `{4,160} XP in all ·
  {Dedicated} at level {10}` (no next title at the top). Under it a list
  labelled `More about your level` with one row `Leaderboard`, subtitle
  `Everyone’s levels, ranked by XP` (configured) or `Comes online soon`, →
  `.leaderboard`.
- **The badge you wear** (`Section`, meta `{3} of {13} earned`):
  - none earned and none lost: `EmptyState` (star) `No badges yet` / `Log
    your first entry to earn one. The ones you earn can be worn beside your
    name.`
  - a lost badge (the record names one you no longer hold): a status line
    `You still wear {On fire}, which you no longer hold. Take it off, or
    wear one you have.` and a secondary sm `Take off {On fire}` →
    `equipBadge("")` (OFF), toast `Took off {On fire}.`, focus to `None`.
  - with a badge earned or a lost one, after the lost line: the section's
    one privacy sentence (wearing one writes the public `progress` record,
    so it is said before the choice; the web since P6.18, §19.1 item 12):
    `PrivacyNote(.public)` `The badge you wear is public. It shows beside
    your name wherever your level does.`
  - earned: `ChoiceGroup` (legend `Wear one beside your name`, hidden; described by
    that sentence):
    `None` / `Just your name.`, then each earned badge (`BadgeIcon(24)` as
    its icon, title its name, description how it is earned). Choosing →
    `equipBadge(id)` (OFF, writes the public `progress` record). With a lost
    badge, none is selected (so choosing None is a real change).
- **Still to earn** (`Section`): a list labelled `Badges still to earn`,
  rows (lg): leading `BadgeIcon(44, locked)`, title, subtitle how; or `You
  have every badge there is.`
- **How you earned XP** (`Section` in the rail on iPad, last on phone):
  a list labelled `XP by where it came from` of `YouSettings.xpRows(sources)`
  (sources with `count > 0` only) as rows (lg): title (`Logging`, `From other
  apps`, `Showing up`, `Projects`, `Trackers`, `Folders`, `Challenges you
  started`, `Challenges you joined`, `Following`, `Likes`, `Invites`),
  subtitle `{142} logs × 12 XP` (nouns: logs, days logged for you, active
  days, steps finished, trackers, folders, challenges started, challenges
  joined, people followed, likes given, friends brought in; singular for
  one; the `× {w} XP` part only when the key has a weight), value
  **`{1,704} XP`**; biggest first, ties by title. Under it: when the source
  is the AppView (`source == appview`, i.e. `loadLevel` answered with an
  `xp`), `YouSettings.xpDifferenceWords(xpRowsTotal(rows), leveling.xp)`
  (said only when the server's total is the higher: a total shown from the
  server is never under this device's count, §10.2's max rule, so a device
  that counts more has no note): the server more → `This
  device counts {x} XP. Your total, {y} XP, comes from the server, which
  also sees what other people’s records add.`; otherwise `""`;
  when that is empty, `Streaks and boards earn badges, not XP.` No rows:
  `Nothing yet. Logging, showing up each day and joining challenges all earn
  XP.`

### 10.4 Badges on iOS (`BadgeIcon`, `utils/youSettings.js#badgeLook`)

Each badge id has a look: an icon from the DesignSystem set on a label's
tint, the icon in the label's ink: `firstSteps` garden/moss `First steps`
(`Log your first entry.`); `onFire` run/brick `On fire` (`Keep a tracker’s
streak for 7 days.`); `unstoppable` star/plum `Unstoppable` (`Keep a
tracker’s streak for 30 days.`); `centurion` count/slate `Centurion` (`Log
100 entries.`); `collector` form/kraft `Collector` (`Keep 5 trackers.`);
`finisher` flag/mustard `Finisher` (`Finish a step of a project.`);
`dedicated` calendar/slate `Dedicated` (`Log something on 30 different
days.`); `competitor` trophy/mustard `Competitor` (`Join a challenge.`);
`connected` people/moss `Connected` (`Follow 5 people.`); `analyst`
amount/plum `Analyst` (`Make a board of your own.`); `recruiter`
invite/brick `Recruiter` (`Bring one friend to the app.`); `evangelist`
share/kraft `Evangelist` (`Bring 3 friends to the app.`); `ambassador`
globe/plum `Ambassador` (`Bring 10 friends to the app.`). An unknown id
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
leaderboard rows); never coloured; its accessible text reads `, Supporter`
after the name. Use this look on
someone's profile too (the web's Badges tab still shows the legacy emoji and
Title Case catalog name, "On Fire": port it with `badgeLook` so a badge reads
the same everywhere; §19).

---

## 11. Settings: the page and the shared rows (`settings/Settings.jsx`, `SettingsRows.jsx`)

### 11.1 Entry

`/settings` (You tab): You's `All settings` (the settings section's
action). It is also where Stripe's checkout returns (`?support=success&
session_id=…` or `?support=cancelled`; §12.8). Native back: `You`.

### 11.2 The rows model (`SettingsRowsModel`, port of `useRows`)

One model for both surfaces: You's one list (`layout: .list`) and the
Settings page (`layout: .sections`, `full: true`). Each row `{ id, group,
title, subtitle?, value?, destination | action }`. Before the account's
first load (`store.status != .ready`), account rows print **no value**
(never defaults that may not be yours).

| id | Group | Title | Subtitle | Value | Opens | Shown |
|---|---|---|---|---|---|---|
| `checkins` | When you’re asked | `Check-ins` | | `CheckinsWord`: the count, `None`, or nothing while unknown | `.checkins` (file 11 §6) | always |
| `pause` | When you’re asked | `Pause check-ins` | | `Off`, `Until tomorrow`, `Until {Mon 26 Oct}` | pause sheet (§12.2) | with a check-in, or while paused |
| `visibility` | Sharing | `New trackers start as` | | `Public` / `Off your profile` | choice sheet | always |
| `engagement` | Sharing | `Who can like and reply` | `For new trackers` | `Everyone`, `Followers`, `People you follow`, `Mutuals`, `No one` | choice sheet | always |
| `streak` | Sharing | `Show my streak on my profile` | `Check-in records stay public.` | `On` / `Off` | choice sheet | check-ins unknown or 1+ |
| `spaces` | Sharing | `Private spaces` | | `SpacesView.spacesRowValue`: nothing (checking or no answer), `Not available`, `Just you`, `{2} groups` (a group counts once it is yours to use: an app-made one you made or joined, a hosted one that added this app or where you hold data; never one the host only lists) | `.spaces` (§16) | Settings always; You only where spaces work |
| `autoShare` | Sharing | `Post to Bluesky as you log` | | `On` / `Paused` | choice sheet | Settings only |
| `theme` | Appearance and keys | `Theme` | | `System`, `Light`, `Dark` | choice sheet | always |
| `keys` | Appearance and keys | `Keyboard shortcuts` | | `On` / `Off` | choice sheet | iOS: only when a hardware keyboard is attached (`GCKeyboard.coalesced`) or on iPad |
| `haptics` | Appearance and keys | `Vibrate on a tap` | | `On` / `Off` | choice sheet | Settings only, and only on a device with a haptic engine (`CHHapticEngine.capabilitiesForHardware().supportsHaptics`: iPhone yes, iPad no) |
| `notifications` | Your account | `Notifications` | | `{2} new` or nothing | `.notifications` | always |
| `blocked` | Your account | `Blocked accounts` | | the count; `None` only once your own records are `.known` (§1.3), else nothing | `.blockedAccounts` | always |
| `data` | Your account | `Your data` | | `Download` (nothing before the first load) | data sheet | always |
| `agent` | Your account | `Agent access` | | | Agent access sheet (§11.4) | Settings only (I-39) |
| `support` | Support | `Support the app` | | `Supporter` (not on You, whose head wears the badge) | support sheet | when a way to support exists or you are a supporter (iOS: see §12.7) |
| `referral` | Support | `You were invited` | | the inviter's name | referral sheet (§14.4) | while a `?ref=` invite is unanswered |
| `invite` | Support | `Invite friends` | | | `.invites` | always |
| `replay` | About | `Replay first run` | | | `OnboardingStore.open()` | Settings only |

Groups (Settings page headings, in order): `When you’re asked`, `Sharing`,
`Appearance and keys`, `Your account`, `Support`, `About`.

### 11.3 Row look

D16's row: 50 pt, the title 16/700 (stays 700 with a subtitle), the value
15/600 `dim`, a chevron in `iconDim`; separators are rules. A row with a
destination is a `NavigationLink(value:)`; an action row a `Button`. The row
is one element: "{title}, {value}" with the subtitle as the hint; a
pressed-state highlight. Use a plain `LazyVStack` of `ListRow`s (not a
system `List`/`Form`, whose look is iOS grouped-insets, not D16).

### 11.4 The Settings page layout

- Phone: sub-page titled `Settings`; the sections (24 apart), each a
  `Section` titled by its group, the rows under it (a heading over a list
  the heading names, not a region of its own: six regions would read
  "Sharing region, Sharing heading, Sharing list"); then the About block
  under the About rows; then Sign out (§12.10).
- iPad: a 680 pt column; each section a surface panel (radius
  `--r-card-lg`, a 1 pt `fill2` ring, padding 12/20/8).
- **About** (after `Replay first run`): iOS: `Version {1.0} ({42})` from the
  bundle (`CFBundleShortVersionString`, `CFBundleVersion`), secondary 600
  `dim`. The web's `Check for a new version` button (and its toasts `A new
  version is ready. It opens the next time you come back to the app.`,
  `You have the latest version.`, `Couldn’t check for a new version. Try
  again later.`, offline line `You’re offline. Checking needs a
  connection.`) has no App Store equivalent: drop it (open question 9).
- **Agent access** (built on the web in P6.18; I-39, followed here
  2026-10-31): the `agent` row (Your account, the Settings page only, not
  You) opens `AgentAccessSheet` (port of `settings/AgentSheet.jsx`), a
  `SheetScaffold`:
  - title `Agent access`; description `AGENT_ACCESS_WORDS`: `Instructions
    for an AI agent, like Claude, to read your trackers and log to them in
    your own account. The app isn’t in between.`
  - body, once the store is ready: one note line (caption 600 `dim`), the
    count and the space line joined by a space:
    `YouSettings.agentTrackersWords(AgentInstructions.loggableTrackers(trackers).count)`
    (`They name the one tracker you log by hand.` / `They name the {n}
    trackers you log by hand.`; empty at 0) and
    `agentSpaceWords(AgentInstructions.spaceTrackersLeftOut(trackers))`
    (the list, so the line names the places, file 05 §2.31; `AgentSheet.jsx:76`,
    wave 6e L8 in `a1a2ca3`): `Your tracker in your private space isn’t in
    them, because what an agent logs is public.`, `… in a private group …`
    or `… in a group …` for one; `Your {n} trackers in your private space
    aren’t in them, because what an agent logs is public.`, `… in groups
    …`, `… in your private space and a private group …`, `… in your private
    space and groups …` for several; empty at 0); nothing when both are
    empty.
    While the store isn't ready (inside the shell: its first load failed)
    `NotLoadedNote(what: "the instructions")` (§1.4), its Try again's
    focus target `Download SKILL.md`.
  - foot: `Copy` (secondary, busy `Copying`) and `Download SKILL.md`
    (primary, full, busy `Making the file`; on iOS it saves through the
    system's save or share sheet, I-39), both disabled until the store is
    ready and while the other runs.
  - the host: `resolvePdsEndpoint(did)` (NET) asked once when the sheet
    opens, best effort, raced against 4 s (`PDS_WAIT_MS`), so a press never
    waits long; without it the instructions say how to find the host, so
    both work offline. Both build from `AgentContext { handle, did,
    pdsEndpoint, trackers }` (`AgentInstructions.build(_:)` /
    `skillFile(_:)`, file 05):
    the trackers logged by hand (number, time, list, dataset; never
    archived, connected or in a space). The file is made on the device;
    nothing is sent.
  - Copy → `UIPasteboard.general.string = instructions`, toast `Copied the
    instructions.`, close; a failure toasts `Couldn’t copy them. Download
    the file instead.` (error). Save → a temporary `SKILL.md`
    (`text/markdown`) through `.fileExporter` or a `ShareLink`; done →
    toast `Saved SKILL.md to this device.` and close; a failure toasts
    `Couldn’t make the file. Try again.` (error). A cancelled save says
    nothing.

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

### 12.3 New trackers start as (D-6, D-20)

Title `New trackers start as`; description `Each tracker can change it
later, in its own settings. Copies you make start this way too.`; choices
`Public` / `On your profile and in the feed. Like a Bluesky post, anyone
can read it.` and `Off your profile` / `Kept out of the feed and off your
profile. Still public data, like an unlisted link.` with the badge
`Default`. → `setDefaultVisibility(v)` (OFF).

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
it stamped; one sentence per mode, the web since P6.18, §19.1 item 13):
`{Anyone | Only people who follow you | Only people you follow | Only
people you follow who follow you back} can like and reply on {your tracker
| all {n} trackers} now.` (`everyone`, `followers`, `following`, `mutuals`;
an unknown mode reads as `everyone`), and for `nobody` `No one can like or
reply on {your tracker | any of your {n} trackers} now.`;
failure toast `Couldn’t change every tracker. Try again.`

### 12.5 Show my streak on my profile (D-10, D-16)

Title `Show my streak on my profile`; choices `On` / `Your check-in streak
shows on your profile in this app.` and `Off` / `This app keeps it off your
profile.`; the note `Check-in records are public, so anyone can still work
out your streak.` → `setShowStreak(v == "on")` (OFF).

### 12.6 Post to Bluesky as you log, Theme, Keyboard shortcuts, Vibrate on a tap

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
- `Keyboard shortcuts`: description `On this device only. They never fire
  while you type.`; `On` / `Space starts a check-in on Home, N makes a
  tracker, / searches, and a check-in answers to 1 to 5, N and L.`; `Off` /
  `No single-key shortcuts. Tab and Enter still reach everything.` →
  `CheckinDevice.setKeyboardShortcuts(on)` (per device, D-17).
- `Vibrate on a tap`: description `A short buzz when you log, like or tick
  a step, where the device can.`; `On`, `Off` → `setHaptics(on)` (OFF,
  synced).

### 12.7 Support the app (`useSupportInfo`; BFF)

**Model** (`SupportModel`, port of `useSupportInfo`, one shared reading):
`supporterService.fetchSupportInfo(oauthClient)` when signed in and again 3 s
later (one read in flight at a time; a read within 1.5 s of the last,
`RECENT_MS`, returns the shared reading unless forced); `{ supporter: {
active, tier, source } | nil, stripeConfigured }`; a failed read (`ok:
false`) keeps what this account knew (a supporter is never offered checkout
again on a flaky connection); signing out clears it; another account's
reading never shows. `known` is true once the backend has answered for this
account (until then `supporter: nil` means unknown, never "not a
supporter"); `retry()` asks again. `isSupporter` (`supporter.active`),
`showStripe` (`stripeEnabled && stripeConfigured != false`), `patreonUrl`.
`recheckSupportAfterCheckout()` forces reads at 3, 8 and 15 s, stopping once
`active`.

**The sheet** (title `Support the app`; foot `Done` for a supporter, else
`Not now`, secondary full: not `Close` again, since the sheet's × has that
name; the web since P6.18, and file 24 §8.2 on iOS):

- supporter: description `You’re a supporter. Thank you.`; Patreon-sourced
  with a Patreon URL → `Manage on Patreon` (opens Safari); else, with
  Stripe → `Manage your support` (disabled offline) →
  `openBillingPortal(oauthClient)`.
- not a supporter: description `Support pays for running the app, and a
  supporter badge shows beside your name. Nothing you track depends on it.`
  What it offers is `YouSettings.supportOfferState(support, reading:,
  asked:, pending:)`: `offer` once the status is known (or for a supporter,
  or with Stripe off); else `checking` while a read is out (or the sheet has
  just opened online and nothing was asked yet, `pending`) and no Try again
  was pressed; else `failed`. Opening the sheet with the status unknown
  (online) reads it again (`retry()`), once per opening.
  - `checking`: `LoadingRegion` `Checking your supporter status` (one
    skeleton line), in Monthly and Yearly's place.
  - `failed`: the line (alert icon, the sheet's alert style)
    `YouSettings.supportUnknownWords` (the web's `SUPPORT_UNKNOWN_WORDS`),
    `Your supporter status didn’t load.`, and online `Try again` (secondary sm, busy `Loading`, the
    sheet's first focus); the line is posted once per read that came back
    without the status, from a status that is already there (filled just
    after), not read again on every redraw. When Try again brings the status
    back, focus goes to `Monthly`.
  - `offer`: Stripe → `Monthly` (primary sm; busy `Opening checkout`) and
    `Yearly` (secondary sm) → `startCheckout(oauthClient, plan)`, with the
    note `Checkout shows the price before you pay, and you can stop any
    time.`
  - Patreon (any state) → `On Patreon`.
- offline with something to press: `You’re offline. Supporting needs a
  connection.`
- Errors toast the thrown message, else `Couldn’t start checkout. Try
  again.` / `Couldn’t open billing. Try again.` (error); signed out `Sign in
  first to become a supporter.` (info, 3 s). `Yearly` is also disabled while
  a checkout is starting; on a supporter, `Manage on Patreon` shows only
  when the support came through Patreon (`source == patreon`) and a Patreon
  URL exists, else `Manage your support` only with Stripe on; a supporter
  with neither has only `Done` (focus then starts on the sheet).

**iOS: App Review.** Decided (I-6, owner, 2026-10-20): people subscribe in
the app through StoreKit 2, and `24-supporters-storekit.md` §8 owns the
row and the sheet on iOS (its plans, prices, states, links and toasts),
superseding this section's Stripe and Patreon buttons and §12.8. This
section's server rules (`SupportModel`'s shared reading) still hold (file
24 §6). The wait-until-known rule above holds on iOS too, through 24's own
model rather than `YouSettings.supportOfferState`: `SupportSheetModel`'s
`checking` and `statusFailed` states (24 §6.4) show `Checking your
supporter status` and `Your supporter status didn’t load.` with `Try
again` (24 §8.2), reading again through `SupportModel.retry()` and a
`SupportStatusRead` the sheet holds for each opening.

### 12.8 Stripe's return (`useSupportReturn`)

On the web, `/settings?support=success|cancelled` toasts and re-reads the
status at 3, 8 and 15 s. On iOS the checkout opens in Safari (or an
`ASWebAuthenticationSession` with the app's callback scheme); when it comes
back with `support=success`: toast `Thank you for supporting the app. Your
badge shows once the payment is confirmed.` (info, 6 s) and
`recheckSupportAfterCheckout()`; `cancelled`: `Checkout cancelled. Nothing
was charged.` (4 s). Strip the query from the restored route.

### 12.9 Your data (P6.17)

Title `Your data`; description `Your trackers and entries, check-ins,
folders, challenges, boards, follows, likes, blocks, profile and settings
as one file, saved to this device. Your replies aren’t in it yet. Your
account keeps it all; this is a copy.` (`YOUR_DATA_WORDS`); body: while
the account isn't loaded (inside the shell that means its first load
failed) `NotLoadedNote(what: "the file")` (§1.4: online `Your trackers
didn’t load, so there’s nothing to put in the file yet.` with Try again,
its focus target `Download`; offline `Your trackers didn’t load. They load
when you’re back online.`), then `For one tracker as a spreadsheet, export
it from that tracker’s settings.`; foot `Cancel` / `Download` (disabled
until ready).
iOS: `ExportData.allJson(store)` (TrackerKit) written to a temporary
`tracker-data.json`, then `.fileExporter` (Save to Files) or a `ShareLink`;
on success toast `Saved tracker-data.json to this device.` and close; a
throw toasts `Couldn’t make the file. Try again.`

### 12.10 Sign out (`SignOut.jsx`)

Under the rows on You and on Settings: a secondary sm `Sign out` (busy
`Signing out`) and beside it `Signed in as @{handle}` (caption 600 `dim`),
left out on You, whose head already prints the handle (`handleInHead`; the
web since P6.18, §19.1 item 11).

- The warning (`YouSettings.signOutMessage(pending, hasDevice)`): queued
  changes → `One change hasn’t synced yet. It stays on this device and
  syncs the next time you sign in here.` / `{n} changes haven’t synced yet.
  They stay on this device and sync the next time you sign in here.`; this
  device's check-in settings → `This device forgets your check-in times and
  anything saved for later. Signing back in won’t bring them back.` (both
  when both apply).
- With a warning: `ConfirmSheet` title `Sign out?`, message the warning
  (else `Everything has synced now.`), buttons `Stay signed in` / `Sign out`
  (busy `Signing out`). Without: sign out at once.
- `AuthSession.logout()` (resets the stores, the space store and the
  caches, removes local check-in reminders, returns to the landing); a
  refused sign-out (a clock only this device holds) says why in a toast and
  closes the confirm.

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
   (`BadgeIcon(24)`, accessible `Wearing {On fire}`); under it `@{handle}`
   (secondary 500 `dim`, one line). On a phone the supporter badge
   (`SupporterBadge`, `.sm`) leads the meta row under the name and handle
   (with the counts, item 3), so the pair stays together. `Edit` (secondary sm pill, accessible `Edit
   your profile`) on the right → Edit profile (§15). Supporter = the
   backend's status (`SupportModel.isSupporter`) or the public supporters
   table (`SupporterCache.isSupporter(did)`), whichever knows first.
2. **The sync line** (the sync pill on its own line, nothing while synced).
3. **Followers and following** (built on the web in P6.18, §19.1 item 10;
   `YouFollowsModel`, port of `useYouFollows` → `{ followers, following }`,
   each `FriendsProfile.countWords`'s `{ figure, noun }`): two count links
   in the head's meta row (after Edit in reading order; on a phone the
   supporter badge leads the same row), as the profile head draws them,
   each linking by your DID so the lists open at once and offline
   (`.profile(actor: did, tab: .followers)` / `.following`). Each counts
   what its list shows: anyone blocked either way (`BlockSet.both`) left
   out.
   - `**{n}** following`: your follow records (OFF, at once, offline), a
     figure only once your own records are `.known` or the count is above
     0, so a failed or partial first load says no 0.
   - `**{n}** followers`: the AppView's count (`loadFollowCounts(did,
     onError:)` and `loadFollowerDids(did, 200, onError:)`, read when
     configured and online), less the blocked among those DIDs; a failed
     read counts as unread. A figure only once `AppViewTrust.live` or the
     count is above 0 (a configured AppView answers 0 before the consumer
     runs); dark, offline, failed or unproven it reads `Followers` with no
     figure. A count above 0 marks the AppView live.
4. **Progress** (18 pt below; 10 pt apart):
   - before the first load: the held shapes (`LoadingRegion` `Loading your
     level`: a level card shape and a badges row shape); if that load
     failed (`store.status == .error`), `LoadFailedCard` (§1.4) in their
     place, its `LoadRetry` kept by You; when a Try again lands, focus goes
     to the level card that took its place;
   - `LevelCard` (`levelCardProps`), its note `YouSettings.streakNote
     (yourStreak)`: `{23} days checked in` / `{6} weeks checked in` (D16's
     "only you see this" is dropped: the records are public, D-10); the
     card is a link → `.achievements`;
   - the badges row: a card-variant `ListRow` (60 pt): leading the stack of
     up to three earned badges (the worn one first, `stackOrder`) or a
     locked `firstSteps`; title `{12} badges` / `1 badge` / `No badges yet`
     (16/700) → `.achievements`.
5. **Settings** (`Section` titled `Settings`, 20 pt below; its action `All
   settings` → `.settings`): `SettingsRows(layout: .list, supporterInHead:
   true, handleInHead: true)` (§11.2), then Sign out (§12.10) without
   `Signed in as`.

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
   tracking my habits and goals on {app}, an open app on the AT Protocol
   where your data stays yours.`, the invite link card `Join @{handle} on
   {app}` / `{tagline} Your records stay in your own account, not in the
   app.`, where `{app}` is `AppWords.name` (`[App name]` until D-14) and
   `{tagline}` `AppWords.tagline` (`Check in once or twice a day. Track
   anything.`), the web's `APP_NAME` and `APP_TAGLINE` (I-2); the OG image; disabled
   without a session).
2. **Joined through your link** (`Section`; model `ReferralStatsModel`,
   port of `useReferralStats`: `referralService.readReferralCount(did)` (AV;
   nil = failed, never 0), proof of a live AppView from a count above 0 or
   your own `loadLevel` row; `state` dark | unknown | live; `refresh()`):
   - loading (not dark, and not a Count again's read): one line's shape (a
     60% × 14 skeleton; the common answer is a line), `Counting who joined
     through your link`;
   - a figure (`Referrals.countWords(…, locale:)`, and `invitesModel(…,
     locale:)`, both taking the device locale with no default; the web's
     `toLocaleString()` since P6.18, no longer `en-GB`, §19.1 item 14): the
     figure (display) and the noun
     `person` / `people`, then `{300} XP toward your level so far.` (the
     same locale);
   - else the line: dark `Counting who joined comes online soon. Your link
     works now.`; offline `You’re offline. Counting who joined needs a
     connection.`; failed `Couldn’t count who joined just now.` (an error:
     ink with the alert icon, in a polite status region there from the
     start, so it is announced, and again when a second count fails); unknown
     `Nobody yet, as far as the app can tell. The count may still be coming
     online.`; live `Nobody yet.`
   - `Count again` (secondary sm, busy `Counting`) when online and failed
     or unknown: one button in one place, so a failed count that comes back
     hedged keeps it (and focus); it stays busy from the press until that
     read comes back (the loading shape doesn't take it away), and a count
     that lands without it moves focus to what it reads (the figure or the
     line).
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
a form sheet (≈680 pt wide).

### 15.2 The form (top to bottom, parts 24 apart)

The words are first run's for the same fields (I-35, settled on the web in
P6.18): "Picture" and "About you", never "Photo" or "Bio".

1. **Picture** (a group labelled `Picture`): a 76 pt `Avatar` preview (the
   picked image; after `Remove picture` your Bluesky picture, else initials of
   the name being typed); `Choose a picture` / `Choose another picture`
   (secondary sm,
   disabled offline) → `PhotosPicker(matching: .images)` (only images; the
   web's `That file isn’t a picture. Choose a JPEG, PNG or similar.` toast
   can't happen with PhotosPicker); the second button (text sm): picked and nothing
   saved → `Remove picture` (drops the pick, focus back to Choose); a saved picture
   → `Remove picture` (marks it for removal); marked → `Keep the picture`
   (undoes). While a removal waits: `Your Bluesky picture shows instead.`
   (when there is one).
2. **Banner** (`Banner`): a 3:1 preview (max height 160, radius) showing
   the picked or saved banner, else `No banner`; `Choose a banner` /
   `Choose another banner`; `Remove banner` / `Keep the banner` with the
   same rules (no fallback line).
3. Offline: `You’re offline. A picture needs a connection to save. The rest
   saves now and syncs later.`
4. `Field` `Name` (max 64, `DISPLAY_NAME_MAX`: the lexicon's
   `maxGraphemes: 64` / `maxLength: 640`; the web's `<input maxLength>`
   actually counts UTF-16 units, so it is stricter for emoji; limiting to 64
   grapheme clusters in Swift stays lexicon-valid; `.textContentType(.name)`;
   placeholder your Bluesky name, else `@handle`; hint `Leave it empty to
   use your Bluesky name.` when you have one, else `Leave it empty to show
   your handle.`).
5. `TextArea` `About you`, note `optional`, 4 lines, max 256 (`BIO_MAX`; lexicon
   `maxGraphemes: 256` / `maxLength: 2560`) with a count; hint `Leave it
   empty to use what your Bluesky profile says.` when the session carries a Bluesky bio
   (`session.description`).
6. `Import from Bluesky` (secondary sm, busy `Importing`, disabled offline
   or busy) with `Copies your Bluesky name, picture, banner and words about
   you here. You can still change them after.`: only when a Bluesky profile record exists
   and you have no app profile yet (`getBskyProfileRecord()` probed once
   the store is ready).
7. `PrivacyNote(.public)` `Your profile is public, like a Bluesky profile.`
8. Phone foot (when not using the sheet's toolbar): `Cancel` / `Save`
   (busy `Saving`), with `Saving a new picture needs a connection.` above
   it (announced) while a picture is picked offline. With the sheet's
   toolbar, show that line at the top of the form instead.
9. A text field that keyboard focus lands on (Tab on a hardware keyboard)
   is shown whole, its label, box and the lines under it, clear of the
   foot or the keyboard (WCAG 2.4.11; the web's `useRevealField`): a
   `ScrollViewReader.scrollTo` the field's id on focus; a tap never
   scrolls beyond what the system does.

Field vocabulary: decided (I-35, the web since P6.18; open question 6 is
closed): `Picture` and `About you`, as first run's profile step says.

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
  your profile. Try again.` (error) and keeps the form; a write the store
  refuses (`ok: false`, the profile not loaded yet) keeps the form with no
  toast here (`saveProfile` says why itself).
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

`gate = SpacesView.spaceGate(SpaceStore.gateInput, online:)` (`checking`,
`ready`, or `off` with its `reason`, words and `canRecheck`); `personal`
(`{ uri, exists, trackers (yours in it, by name), words }`); `groups`
(`GroupRowsModel`'s rows, both kinds: yours first, then the ones you're in,
then a hosted group that hasn't added this app); `hosted` and `lookup` (the
group host lookup, as §6.3); `setLookup(on)` (`SpaceStore.setHostedLookup`:
on looks now, off forgets it for this account on this device);
`retryHosted()` (`refreshHosted(force: true)`); `lookUpWords`
(`hostedLookUpWords(host)`); `wildcard` (`capabilities.spacesWildcard`: this
sign-in's grant is the wide development form); `recheck()`
(`refresh(force: true)`, NET) which sets `said` =
`SpacesView.recheckWords(before, after, online:, answered:)`;
`makePersonal()` (`ensurePersonalSpace()`, NET; the store toasts its own
failure `Couldn’t create your private space.`).

### 16.3 Layout (sub-page titled `Private spaces`; iPad 680 pt column, sections as panels)

An always-mounted hidden status that announces `said.text` (the page may
swap between Off and Ready under it).

- **Checking**: `LoadingRegion` `Checking whether private spaces work on
  this account` (two skeleton rows).
- **Off** (`EmptyState`, lock icon): title and words from the gate (the
  line, then ` {after}` when it has one), then, when the store still shows
  trackers from spaces it can't read now, the held line (below):
  - `env-off`: `Not switched on for this app yet` / `This app’s server
    hasn’t turned private spaces on, so everything you track stays on the
    public network for now. Once it does, sign out and back in to use
    them.` No `Check again` (only the app's server and a new sign-in can
    change it).
  - `not-granted`: `Sign in again to use them` / `This app’s server turned
    private spaces on after you signed in, so your sign-in doesn’t cover
    them yet. Sign out and back in to use them.` No `Check again`.
  - `scope`: `Sign in again to use them` / `The server that hosts your
    account says your sign-in doesn’t cover private spaces. Sign out and
    back in to use them.` No `Check again`.
  - `refused` (your account's sign-in server refused the grant; the session
    came from the server's fallback): `Not allowed by your account yet` /
    `Your account’s sign-in server doesn’t allow this yet, so everything you
    track stays on the public network for now. Once it does, sign out and
    back in to use them.` No `Check again`.
  - `pds`: `Your account’s server doesn’t offer them yet` / `A private space
    is kept by the server that hosts your account, and most don’t offer one
    yet. Everything still works on the public network, and this turns on by
    itself once yours does.` with `Check again`.
  - no answer: `Couldn’t check just now` / online `The check didn’t get an
    answer. Check again in a moment.` (+ ` If it keeps happening, sign out
    and back in.` when the last failure was a 401, a 403 or names the scope)
    / offline `You’re offline. Checking needs a connection.`, with `Check
    again`.
  - `Check again` (secondary sm, busy `Checking`, disabled offline; offline
    line `You’re offline. Checking needs a connection.` unless the words
    above already say it), then the shown result (not when quiet): `Checked.
    Nothing has changed.`, `Couldn’t check just now. Try again in a
    moment.`, `Still no answer. Try again in a moment.`; quiet results
    (`Checked. Private spaces work here now.`, `Checked. {new title}.`) are
    announced only. Off offers no space, so no privacy sentence.
- **Ready**, sections:
  1. **Just you** (meta `SpacesView.personalWords`: `Not made yet`,
     `Nothing in it yet`, `1 tracker`, `{n} trackers`): not made → `It’s made
     the first time you keep a tracker in it, or now.` and `Make it now`
     (secondary sm, busy `Making it`, disabled offline; offline `You’re
     offline. Making it needs a connection.`); made and empty → `New
     tracker` (secondary sm, plus) → the New tracker cover with the personal
     space chosen (`?in=personal`); with trackers → a list labelled
     `Trackers only you can open`, the first 5: title the name (else
     `Untitled`), subtitle `Archived` when archived, leading the tracker's
     `RowIcon` and glyph, → the tracker; more → a row `{n} more` / `In
     Trackers` → Trackers.
  2. **Groups** (no count beside the title: the rows are the reading, and
     You's row counts only the groups you can use), in `Groups.sortGroupRows`
     order (one closed to you last), shown by
     `SpacesView.groupsListState(count:, listing:, hostWaits:)` as §6.3
     item 4 is, with `listing` = `SpacesView.listingShown(SpaceStore
     .ownListing, settled)` (a failed listing read again stands until the
     read answers, as on Groups and challenges): `.list` → a list labelled `Your
     groups`: title the name (else a hosted group's handle or `A group`,
     else `A private group`), subtitle `SpacesView.spacesGroupLine(row,
     hostDown: hosted.status == .error)` (closed → `Not open to you`,
     `Deleted`, `Switched off`, or `Can’t be opened here` for `unknown-host`,
     `app-refused` and `version`; a hosted group no host knows `Can’t be
     opened here`; one its host hasn't answered for `Its host didn’t
     answer` or nothing; a hosted group added → `{handle when not the name}
     · {n} members`; else `groupRowWords`: `Yours · 3 members`, `You’re a
     member · 3 members`, `Yours`, `Not added yet`, `Didn’t finish adding`;
     no count from a read in part), leading a neutral lock `RowIcon` (a
     globe for a hosted group open to anyone), → `.group(uri:)`; `.failed`
     → `ReadFailedLine` `Couldn’t load your groups.` / offline `Your groups
     need a connection.` with Try again (`refresh(force: true)`, busy while
     it runs); `.waiting` → `LoadingRegion` `Loading your groups` (one
     skeleton row); `.host` → nothing; `.none` → `No groups yet.` With rows
     but your own listing out, `SpacesView.groupsListShort(count:, listing:)`
     adds a `ReadFailedLine` under the list, `Couldn’t load all your groups,
     so some may be missing.` / offline `Your groups need a connection.`,
     with the same Try again (`settings/Spaces.jsx`, wave 6e L2,
     `a1a2ca3`).
     Then the lookup (unless `hosted.status == .off`): a `Checkbox`
     `SpacesView.hostedLookUpTitle(host, setting: true)` (`Look up my groups
     on opensocial.fyi`), its description `lookUpWords` (`This asks
     opensocial.fyi which groups you’re in.`), checked by `lookup`,
     toggling `setLookup`; under it, while on: loading → `LoadingRegion`
     `Looking up your groups on opensocial.fyi`; error → `ReadFailedLine`
     `Couldn’t look up your groups on opensocial.fyi.` / offline `Looking up
     your groups on opensocial.fyi needs a connection.` with Try again →
     `retryHosted()`; ready and truncated → `You’re in more groups on
     opensocial.fyi than this shows.` Then `New group` (secondary sm, plus) →
     New group cover.
  3. **On this account**: `Private spaces work here. {SPACE_COPY.alpha}`
     (`Spaces are alpha software on the AT Protocol side. Treat anything you
     put in one as testable, not durable.`); the held line when there is
     one; with the wide development grant (`wildcard`),
     `SpacesView.wildcardWords()`: `This sign-in lets [App name] open every private
     space you can, and change or delete the ones you own, whichever app
     made them.`; then `Check again` with its result line.
  4. `PrivacyNote(.space(notEncrypted:))`: with groups, the lead
     `SpacesView.groupsNoteLead(groups)` (`Only members can open a group.`,
     or with a hosted one `Only members can open a group, unless its admins
     open it to anyone.`), then `SPACE_COPY.notEncrypted` verbatim (D-8: `A
     space limits who can ask for the data. It isn’t encrypted: the server
     that hosts your account, and any app you sign in to, can still read
     it.`); with no groups, the sentence alone (it already says a space
     limits who can ask).

**The held line** (`SpacesView.heldSpacesLine(personal:, groups:)`, counted
from the store's trackers whose `held` is a `stale` code,
`SpacesView.heldKind(code) == .stale`: under a definite no from the spaces
check, or a space read that failed for now, so they show as this device
last had them), said once on the page (in Off's message, or in On this
account): one → `Your tracker {in your private space | in groups | in your
private space and in groups} shows as this device last had it.`; several →
`Your {n} trackers {…} show as this device last had them.`; none → nothing.

## 17. Blocked accounts (`settings/Blocked.jsx`)

### 17.1 Entry

`/settings/blocked` (You tab), from the `Blocked accounts` row.

### 17.2 Layout (sub-page titled `Blocked accounts`; iPad 680 pt column, the list in a panel)

An empty list is "No one is blocked" only once your own records are
`.known` (§1.3):

- None and your records `.failed` or `.offline` (a first load that failed
  or came back partial, or offline with nothing on the device):
  `EmptyState` (alert, live, keyed by the retry attempt) `Your blocks
  didn’t load`; online `Check the connection and try again.` with `Try
  again` (secondary, busy `Loading`; file 11 §2.10's `LoadRetry`, which
  holds `.loadErrorCard(active:)` so the app's toast stands aside, and
  sends focus to the title when it lands); offline `They load when you’re
  back online.` and no button.
- None and `.wait` (a painted snapshot's load on its way): `LoadingRegion`
  `Loading your blocks` (one skeleton row in the list's panel).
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
| `AppShortcutsProvider` phrases | "What’s my rank in \(.applicationName)", "Show my \(.applicationName) friends", "Open \(.applicationName) notifications" (the app name is D-14's placeholder until settled) | |
| Widget "Challenge standing" (small, medium; lock screen rectangular) | The challenge ending soonest that you're in: name, `3rd of 6`, your figure, the gap line; tap opens it. The app writes a snapshot to the App Group after each board read; timeline refresh at most hourly | `ChallengeBoardModel` snapshot writer |
| App icon badge | `UNUserNotificationCenter.setBadgeCount(unread)` when notification permission was granted (for reminders); cleared by `markAllRead()` | `NotificationStore` |
| `BGAppRefreshTask` | Refresh notifications (and the widget's board) in the background so the badge is current | `NotificationStore.refresh()` |
| `ShareLink` / activity sheet | Invite links, profile links (§1.4) | `ShareActions` |
| `.contextMenu` on cards, tiles and rows | The More menu's items on long press | `FriendCardView`, `PublicTilesGrid`, member rows |
| Swipe actions | `Unblock` on Blocked accounts, `Remove` on a group's members (owner), `Follow`/`Unfollow` on people lists | §5.8, §6.6, §17 |
| `.refreshable` | Friends, profile, notifications, leaderboard, You | per screen |
| Haptics (`.sensoryFeedback`) | like (light impact), follow (selection), join (success), copy link (success), block (warning) | gated by `preferences.haptics` (`setHaptics`) |
| Foundation Models (on-device) | `Suggest` names in Start something together (§8.8), and optionally a group name in New group; only when `SystemLanguageModel.default.availability == .available`; always a suggestion the user taps, never auto-filled | open question 7 |
| HealthKit | File 20 keeps Health-derived values on the device by default and makes publishing them an explicit per-tracker consent; a challenge's board needs published entries, so "the challenge join flow asks at join time". The join sheet adds that ask for a compatible tracker linked to Apple Health but not published (§7.9). Otherwise a Health-filled tracker qualifies by `compatibleTrackers` like any other | `JoinChallengeSheet`, file 20 |

---

## 19. Known issues to fix in the port, and open questions

### 19.1 Known issues (from the P6.18 findings list, `docs/design/p618-findings.md`, retired in `c80354c`; verified against the code, plus what this mapping found)

Status on `origin/main` (efc5032), checked 2026-10-31: the web's P6.18
(#158) fixed most of these with its own words, and the port takes the
web's shipped behaviour and strings, not the proposals this list first
made (I-34). Each item says which.

1. **Challenge page trusts an empty AppView answer** (`Challenge.jsx`).
   **Fixed on the web:** the "nobody has logged" note needs
   `AppViewTrust.live && board.answered`, and `others` stays nil until
   `AppViewTrust.live && people.answered`, so the start and target lock
   with `Fixed until who has joined can be read.` and the end with `It can
   only move later until who has joined can be read.` (§7.6, §7.11).
2. **Deleting your own photo entry from a feed card asks nothing**
   (`FriendCard.jsx`). **Fixed on the web:** the card passes a confirm, file
   12's `DeletePhotosSheet` with `Journal.deleteEntryWords` (§2.6).
3. **Someone who blocked you still gets a full profile** (`Profile.jsx`).
   **Fixed on the web:** `useBlockedBy` (§1.3 `BlockedBy`): `This profile
   isn’t available` / `You and this account can’t see each other’s
   trackers, check-ins or replies here.`, nothing of theirs read until the
   block read answers, a failed one failing every tab (§5.2, §5.3, §5.8).
4. **"Invite to a challenge" drops the person** (`NewChallenge.jsx`).
   **Fixed on the web:** `seedInvitees` (§8.1), and the profile's More is
   named for every action (§5.3).
5. **Leaderboard has no error state; older pages fail silently**
   (`Leaderboard.jsx`, `useFeed.loadMore`, Profile's `loadOlder`). **Fixed
   on the web:** `Couldn’t load the leaderboard` / `The social feed didn’t
   answer just now. Your own level is below.` with Try again (§9.3); a
   failed older page keeps `hasMore` and says `Couldn’t load older
   check-ins.`, the button reading `Try again` (§1.4 `ShowOlder`).
6. **Group cards link to the list, not the group** (`GroupsStrip.jsx`).
   **Fixed on the web** (`groupPagePath`, §2.4).
7. **Share buttons disabled offline without a reason** (New challenge's done
   step, the invite sheet). **Fixed on the web:** the done step keeps its
   primary in reach with `Sharing to Bluesky needs a connection.` in a
   status line (§8.6); the invite sheet's primary toasts it on a press
   (§7.10).
8. **"Also delete my copy" can delete a tracker another challenge counts**
   (`challengeEdit.leaveModel`). **Fixed on the web, its own way:** the
   delete is still offered, and `LeaveModel.note` says what else the copy
   counts for (`It also counts for {name}.`, §7.8).
9. **Back labels under You** (`Notifications.jsx`, `Checkins.jsx` print
   "‹ You" when opened from Settings): solved by the native stack (the web
   now names the page it pops to, `useYouBack`).
10. **No way to your own followers/following** (`You.jsx`). **Fixed on the
    web** (`useYouFollows`, §13.2 item 3).
11. **Your handle twice on You** (`SignOut.jsx`'s `Signed in as`). **Fixed
    on the web** (`handleInHead`, §12.10).
12. **Achievements' XP note gives the wrong reason when the device counts
    more**, and **wearing a badge has no privacy sentence**. **Fixed on the
    web** (`xpDifferenceWords`, and the privacy sentence before the choice,
    §10.3).
13. **"Use it for all" toast grammar**. **Fixed on the web**
    (`engagementAppliedWords`, §12.4).
14. **Invites formats with `en-GB`**. **Fixed on the web**
    (`toLocaleString()`; `locale:` with no default, §14.2).
15. **Field vocabulary** differs between Edit profile and first run.
    **Decided** (I-35): `Picture` and `About you` (§15.2).
16. **Agent access** row missing. **Built on the web** (I-39, §11.4).
17. **`SPACE_COPY.notEncrypted`** has an em dash and "PDS" (D-8).
    **Decided** (I-1): `A space limits who can ask for the data. It isn’t
    encrypted: the server that hosts your account, and any app you sign in
    to, can still read it.` That is now the constant on the web
    (`constants/spaces.js`), quoted in §16.3.
18. **The profile's Badges tab uses the legacy catalog** (emoji and Title
    Case names, "On Fire", "Reach a 7-day streak") while You and
    Achievements use `badgeLook` ("On fire", "Keep a tracker’s streak for 7
    days."): **still open on the web** (`Profile.jsx` still reads
    `BADGES_BY_ID`'s icon, name and description); the port uses `badgeLook`
    and `BadgeIcon` everywhere (§10.4).
19. **A public board's failed read never retries after reconnecting**
    (`useChallengeStandings` had no online dependency). **Fixed on the
    web:** the standings and the people count read again when the device
    comes back online, with Try again besides (§7.3).
20. **Profile AppView reads can't tell an error from empty** (follow counts,
    public trackers, the user feed). **Fixed on the web:** `failed: {
    counts, feed, trackers, people }` and `retry()`, each tab's
    `Couldn’t load …` with Try again (§5.2, §5.5).
21. **`whenWords` and `clockFor` hard-code 24-hour English** (`20:12`,
    `Sat`, `12 Oct`): still so on the web; see open question 4 (I-29: web
    parity).
22. **Friends' strip and Groups disagree at a day's edge** (found in this
    verification, narrowed 2026-11-01): `challengeLifecycle` now reads local
    days on the date part, as `Groups.phaseOf` does, so the strip no longer
    reads `Ended` on a challenge's last day. Its `when` is still
    `ChallengeView.whenText` over `challengeWindow`'s instants, while
    Groups' rows and the challenge page use `Groups.whenWords` (local
    calendar days): the day before a start the strip reads `Starts in 2
    days` where Groups reads `Starts tomorrow` (node, TZ UTC−7, now
    `2026-10-20T17:00Z`, start `2026-10-21T12:00Z`). Still so on the web;
    port faithfully (I-38); the fix is to build the strip's `when` from
    `whenWords` (owner to confirm).
23. **`Add it to the your check-in`** (`groups.js#joinModel` names a
    nameless check-in `"your"`, so `checkinWords` never reaches `Add it to a
    check-in`): still so on the web; keep the name nil in the port.
24. **The owner's edit shows `Someone else has joined, so it can only move
    later.` while who has joined is still unknown**. **Fixed on the web:**
    `LOCK.laterUnknown` `It can only move later until who has joined can be
    read.` (§7.11).
25. **The rail's challenge row never shows a streak's compact words**
    (`GroupsStrip.jsx` reads `fig.compact`, which `useFigure` never sets):
    still so on the web; harmless; port the visible behaviour (`rest`).
26. **Group page's add toast names the first picked person** even when a
    different one was the one added (`GroupPage.jsx` `AddSheet`, and the
    challenge's invite sheet: both pass `personName(people[0])` to
    `groupDoneWords('added')`): still so on the web (re-checked in the
    spaces pass); the port names the one added (§6.6, §7.10).

### 19.2 Open questions for the owner

1. **Supporting on iOS** (App Review 3.1.1): StoreKit 2 subscriptions
   feeding `trackerapp_supporters` through App Store Server Notifications,
   or hide the purchase paths on iOS and show only an existing supporter's
   status? Patreon links fall under the same rule. **Decided** (I-6,
   2026-10-20): StoreKit 2, file 24 (§12.7).
2. **D-8**: the not-encrypted sentence (one constant either way).
   **Decided** (I-1, the web's owner, 2026-10-20; §19.1 item 17).
3. **D-22**: a universal link to a profile, challenge or activity page
   while signed out: sign in first, or read-only public pages with
   a sign-in bar? **Decided** (I-3, the web's owner, 2026-10-20, built in
   P6.19): read-only public pages (§1.2, §2.8, §5.9, §7.15; file 11
   §2.15).
4. **Times and dates on cards and notifications**: the artboards draw
   24-hour en-GB (`20:12`, `Sat 20:12`, `12 Oct`), the web hard-codes it,
   and spec §7 says times and dates follow the user's locale. Proposal:
   format with the locale (`Date.FormatStyle`: `.hour().minute()`,
   `.weekday(.abbreviated)`), so a US device reads `8:12 PM`.
5. **D-23**: what the referral ladder promises (built to the
   recommendation: only badges, ranks and XP). **Decided** (I-4, the web's
   owner, 2026-10-20: only what exists).
6. **One vocabulary for profile fields**: `Photo`/`Bio` (Edit profile) or
   `picture`/`About you` (first run)? **Decided** (I-35, the web in P6.18):
   `Picture` and `About you` (§15.2).
7. **On-device model suggestions** (challenge and group names): welcome, or
   out of keeping with "copy earns its place"?
8. **Keyboard shortcuts row on iPhone**: hide it unless a hardware keyboard
   is attached (this spec), or always show it?
9. **About**: drop `Check for a new version` (the App Store updates the app)
   and keep only the version line?
10. **Pull to refresh on You and Achievements**: worth adding (they mostly
    read the store), or only on Friends, profiles, notifications and the
    leaderboard?

---

## 20. Logic that belongs in TrackerKit (pure or cache, unit-testable)

Each takes `now`, locale and the store's slices as arguments; no UI. Mirror
the web's check scripts as Swift Testing suites (`check-social-models`,
`check-moderation`, `check-referrals`, `check-spaces`, `check-you`, plus the
groups and friends checks in `check-tracker-models`).

| TrackerKit type | Ports | Used by |
|---|---|---|
| `FriendsFeed` (`itemTime`, `whenWords`, `checkinWords`, `amountText`, `itemReading`, `itemNote`, `rowWords`, `occurrenceIndex`, `clusterItems` (with `leads`), `cardLikes`, `answerableItem`, `hasCounts`, `withCounts`, `cardFigures`, `listWords`, `entryNames`, `offProfileWords`, `cardWords`, `cardGate`, `mergeOwnItems`, `dailyTarget`, `decorateOwnItem`, `decorateAppItem`, `SESSION_GAP_MIN`) | `utils/friendsFeed.js` | Friends, activity, profile check-ins, Home friends |
| `FriendsOccurrences` (`localDay`, `dayAfter`, `occurrenceCursor`, `isOccurrenceOf`, `checkinIds`, `authorsToRead`, `pageFor`) + `AuthorOccurrences` cache | `utils/friendsOccurrences.js`, `hooks/useFriendsOccurrences.js` | feed, profile |
| `FriendsGroups` (`groupName` (from `useFriendsGroups`), `stripGroups`, `groupTileWords`, `ordinal`, `challengeEntries`, `ENDED_KEEP_DAYS`, `featuredChallenge`, `featuredFromDiscovery`, `featuredLine`, `firstName`, `featuredKicker`, `challengeFigure`, `figureText`, `membersText`, `rankOf`) | `utils/friendsGroups.js` | Friends strip, rail |
| `FriendsBluesky` (`midSentence`, `tracksLine`, `blueskySuggestions`, `SUGGEST_MAX`) | `utils/friendsBluesky.js` | Bluesky card |
| `FriendsProfile` (`PROFILE_TABS`, `PEOPLE_TABS`, `profileTab`, `isPeopleTab`, `countWords`, `levelChip`, `streakWords`, `bestStreak`, `latestEntry`, `trackerTile`, `kindWords`, `goalPhrase`, `discoverLine`, `DISCOVER_KINDS`, `matchesKind`, `tileLabel`, `tileNames`) | `utils/friendsProfile.js` | profile, Discover |
| `FeedItem` (`myFeedItems`, `feedItemFromRecords`, `entriesFromItems`, `runningItem`, `trackerFromRow`) | `utils/feedItem.js` | feed, activity, profile week |
| `Engagement` (`ENGAGEMENT_MODES`, `ENGAGEMENT_OPTIONS`, `engagementLabel`, `effectiveEngagement`, `engagementToSave`, `engagementOptions`, `canEngage` (no viewer: never), `needsOwnerEdge`, `needsViewerEdge`, `FOLLOWS_UNKNOWN` (`followsUnknown`), `FOLLOW_WAITS` (`followWaits`), `engagementBlockedReason`, `likeCountWithLocal` (`known:`, `unliked:`)) | `utils/engagement.js` | cards, thread, settings, `FollowButton` |
| `ThreadGate` (the reason rules and constants of `useThread`: running, in a space, blocked, limited) | `hooks/useThread.js` | `ThreadModel` |
| `Groups` (`ordinal`, `peopleWords`, `memberWords`, `joinedCount`, `dayOf`, `dayIso`, `phaseOf`, `windowDays`, `whenWords`, `longDay`, `dayMonth`, `monthOf`, `wholeMonth`, `fmtFor`, `hasTarget`, `whatWords`, `ruleLine`, `ruleSentence`, `rowLine` (→ `RowLine { rule, when, words }`; was `rowSubtitle`), `challengeColor`, `colorTrackerFor`, `challengeGlyph`, `rankOrder`, `rankRows`, `gapWords`, `daysLogged`, `standingFor`, `boardMeasure`, `boardSelfValue`, `boardValue`, `eyebrowFor` (with `open`), `boardNote`, `togetherWords`, `tidTime`, `groupChoices`, `unreadChallengeWords`, `groupLine`, `isClosedCode`, `sortGroupRows`, `splitMembers`, `profilesByDid`, `myRecordsIn`, `inviteMode`, `createNeedsNet`, `createNetWords`, `rankedBoard`, `joinable`, `notInvited`, `actionWords`, `qualifyWords`, `copyWords`, `joinSentence`, `joinModel`, `checkinWords`, `SCRATCH_KINDS`, `sourceTrackers`, `metricOf`, `winOptions`, `targetKind`, `goalForWin`, `scratchTemplate`, `defaultDates`, `emptyDraft`, `draftProblem`, `bindsAsIs`, `takePartWords`, `setupLeaves`, `challengeFields`, `draftRule`, `NAME_MAX`) | `utils/groups.js` | Groups, challenge, join, New challenge, Home rail, intents, widget |
| `Challenge` (`rankDescriptor`, `challengeLifecycle`, `LIFECYCLE_LABEL`, `challengeProgressFor`, `rankParticipants`, `TEMPLATE_KEYS`, `CHALLENGE_SUBSTRATES`, `templateFromTracker`, `templateFromDraft`, `buildTemplate`, `metricFor`, `goalAggregation`, `compatibleTrackers`) | `utils/challenge.js` | store, boards, join |
| `ChallengeEdit` (`LOCK` / `EditLock` with `laterUnknown`, `othersJoined`, `targetField`, `targetToStored`, `editModel`, `editFields`, `leaveModel(…, participations:, nameOf:)` → `LeaveModel { copy, entries, label, also, note }`) | `utils/challengeEdit.js` | edit and leave sheets |
| `ChallengeView` (`fmtDate`, `windowText`, `challengeWindow`, `heroReading`, `readingText`, `paceLine`, `valueFormatter`, `challengeCount`, `whenText`) | `utils/challengeView.js` | entries, Home |
| `GroupsNotes` (`NOTE_MAX`, `mergeNotes`, `noteAuthor`, `notesPrivacy`) | `utils/groupsNotes.js` | notes |
| `SpacesView` (`spaceGate`, `recheckWords`, `spacesRowValue`, `trackersInSpace`, `personalWords`, `groupRowWords`, `groupPrivacyLead`, `groupRefusedWords`, `closedGroupWords`, `hostedStateWords`, `hostLabel`, `hostedLookUpWords`, `hostedLookUpTitle`, `hostedReadWords`, `groupsListState`, `groupClosedLine`, `rowClosedCode`, `spacesGroupLine`, `groupListLine`, `groupKicker`, `groupWaitTitle`, `openGroupWords`, `groupRefusedPage`, `memberRoleWords`, `ADDED_NOT_JOINED`, `pickedGroupLead`, `spaceChoiceLead`, `groupsNoteLead`, `trackerVisibility`, `spaceRowWord`, `joinPrivacy`, `hostedStandingsLead`, `wildcardWords`, `addAppRefusedWords`, `groupDoneWords`, `inviteeWords`, `deleteMyDataWords`, `GROUP_NAME_MAX`, `GROUP_ABOUT_MAX`, `groupDraftHasContent`, `newGroupProblem`, `cleanGroupDraft`, `newGroupWhy`, `afterFailedCreate`, `halfMadeGroup`, `halfMadeWords`, `deleteGroupWords`, `fieldPlaces`, `groupBoardRows`, `groupPlace`, `boardLine`, `partialBoardWords`, `partialMembersWords`, `partialChallengesWords`, `partialGroupPageWords`, `shownMemberCount`, `heardFromRows`, `heldKind`, `closedTrackerWords`, `CLOSED_STOP_WORDS`, `heldRowWords`, `closedLockOf`, `heldRowOf`, `heldSpacesLine`, `remoteSpaceWhy`, `unreadSpaceWords`, `ownSpaceRecordState`, `activityFailWords`, `spaceReadReason`; file 06 owns the Swift) | `utils/spacesView.js` | spaces, groups, New group, a group's page, a challenge, the activity page, file 12's tracker pages |
| `SpacesCreate` (`groupMembersToAdd`, `runGroupSteps`) | `utils/spacesCreate.js` | `SpaceStore.createGroupSteps` |
| `Notifications` (`TYPE_WORD`, `notificationTime`, `textFor`, `targetFor`, `clockFor`, `groupByDay`) and `YouNotifications` (`notificationTitle`, `notificationQuote`, `notificationMeta`, `actorInitials`) | `utils/notifications.js`, `utils/youNotifications.js` | notifications, intents |
| `NotificationStore` (items, `lastSeen` per device, `refresh`, `markAllRead`, `unreadCount`) | `state/notificationStore.js` | You badge, settings row, notifications |
| `Moderation` (`REPORT_TYPES`, `whoWords`, `personWords`, `blockWords`, `ownerWords`, `snippet`, `canReportTarget`, `reportSubject`, `reportTitle`, `reportDetail`, `reportFailure`, `FAILURE_WORDS`, `reportDraftKey`) and `ReportService` (`REPORT_REASONS`, `REPORT_DETAILS_MAX`, `submit`) | `utils/moderation.js`, `services/reportService.js` | report sheet, menus, block |
| `Leveling` (`XP`, `cumulativeXpForLevel`, `levelForXp`, `levelProgress`, `TITLES`, `titleForLevel`, `BADGES` with tests, `deriveStats`, `computeXp`, `levelingFromXp`, `deriveLeveling`), `LevelingCache` (`cachedDeriveLeveling`), `LevelShown` (`levelShown`), `sharedLevelRead` and `LevelText.levelWords` | `utils/leveling.js`, `hooks/useLeveling.js` (its pure exports), `utils/levelText.js` | You, Achievements, profile, leaderboard, level-up effect |
| `YouSettings` (`checkinsWord`, `defaultVisibilityOf`, `visibilityWord`, `visibilityChoices`, `engagementOf`, `engagementWord`, `engagementChoices`, `ENGAGEMENT_SCOPE`, `ENGAGEMENT_SHEET_WORDS`, `showStreakOf`, `onOffWord`, `STREAK_HONESTY`, `STREAK_HONESTY_FULL`, `streakChoices`, `THEME_WORDS`, `themeWord`, `themeChoices`, `shortcutChoices`, `autoShareChoices`, `notificationsWord`, `blockedWord`, `dayAfterKey`, `startOfDayKey`, `longDay`, `shortDay`, `pauseOf`, `pauseWord`, `pauseChoices`, `pauseEnd`, `yourStreak`, `streakNote`, `levelCardProps`, `nextTitle`, `levelNote`, `badgeLook`, `badgeGallery`, `stackOrder`, `badgesWord`, `xpRows`, `xpRowsTotal`, `xpDifferenceWords`, `engagementAppliedWords`, `AGENT_ACCESS_WORDS`, `agentTrackersWords`, `agentSpaceWords`, `signOutWarning`, `hasDeviceCheckinSettings`, `SIGN_OUT_DEVICE_LINE`, `signOutMessage`, `youName`, `shortDid`, `blockedAccountWords`, `YOUR_DATA_WORDS`, `updateCheckWords`, `engagementTargets`) | `utils/youSettings.js` | You, Settings, Achievements, Blocked |
| `SettingsRowsModel.rows(...)` (the row table of §11.2 as data, with the shown conditions) | `settings/SettingsRows.jsx#useRows` | You, Settings |
| `Referrals` (`REFERRAL_BADGE_IDS`, `OMITTED_REWARDS`, `badgeThreshold`, `referralSteps`, `stepWords`, `peopleWords`, `nextStep`, `countWords(…, locale:)`, `invitesModel(…, locale:)`, `answerWords`, `inviteQuestion`, `INVITE_PUBLIC`, `INVITES_PUBLIC`) and `ReferralService` (`REFERRAL_XP`, `REFERRAL_TIERS`, `referralTier`, `referralPerks`, `captureRef`, pending ref) | `utils/referrals.js`, `services/referralService.js` | Invites, referral sheet, first run |
| `FirstRunProfile.inviterName/inviterHandle` | `utils/firstRunProfile.js` | referral model |
| `Profile.effective` (`DISPLAY_NAME_MAX`, `BIO_MAX`, `effectiveProfile`) | `utils/profile.js` | You, profile, edit, sidebar |
| `ShareText` (`challengeInvitePayload`, `referralInvitePayload`, `cleanMentions`, `challengeSharePath`, `recordSharePath`, `profileSharePath`, `inSpace`, `APP_NAME`) and `OG` (`ogImageUrl`, `shareUrl`) | `utils/shareText.js`, `utils/og.js` | share, invites, composer |
| `TrackerPage.foreignCopy`, `remoteReadFailure` (a cold activity read, a handle or DID that didn't resolve) and `mainAction` (the latter specified by the tracker page file) | `utils/trackerPage.js` | Track this too, the activity page, challenge foot |
| `OwnRecords.state(_:online:spaces:)` → `OwnRecordsState` (file 05; `spaces: true` where your challenges are read) | `utils/ownRecords.js`, `hooks/useOwnRecords.js` (`ownBlockRead`) | every "none" reading of your own challenges, follows and blocks; Track this too; the block pair of §1.3 |
| `TrackThisToo.waits` (`TRACK_TOO_WAITS`, §2.12) | `screens/friends/trackToo.js` | Track this too, its tiles' names |
| `AgentInstructions` (`loggableTrackers`, `spaceTrackersLeftOut`, `build(_:)`, `skillFile(_:)`; file 05) | `utils/agentInstructions.js` | Agent access |
| `EntryActions` (`editTargetFor`, `deleteActionFor`, `photoCount`, `deletedWords`, `delete`, `liveEntryFor`, `readingOf`) | `utils/entryActions.js` | card menus |
| `ExportData.allJson` | `utils/exportData.js` | Your data |
| `AppViewTrust` (configured, live, state, `markLive`; the app's one AppView signal) | `hooks/useFriendsAppView.js` | every social screen, Home's Friends and challenge rail (file 11) |
| `SocialCaches` (actor): `edges`, `supporters` (`prime`, `request`, TTL 5 min), `userLevels`, `handleToDid`, `peopleStreaks`, `remoteChallenges` (`readChallenge`, `readState`, `cachedChallenge`, persisted public copies), `groupChallenges` (`load`, `of`, `byUri`, `forget`, version), `blockEdges` (`BlockEdges` per viewer from `loadBlockEdges`, never a failed read; `unblockAccount` drops a DID from `outgoing`), `unliked` (`Unliked`, the likes taken back this session), `blueskySuggestions`, `referralInvites`, `challengeNotesKept`, `spaceFieldShare` (400 ms) | the module caches in `useSupporters`, `useUserLevel`, `usePeopleActor`, `usePeopleStreak`, `useChallengeRecord`, `useGroupsChallenges`, `useChallengeBlocks` (with `useBlockedBy`), `useUnliked`, `useFriendsBluesky`, `useReferralInvite`, `useChallengeNotes`, `useSpaceField`, `useFriendsFeed`'s edge map | view models |
| `ActorSearch` (debounce 220 ms, min length, exclude, stale-drop, `failed`, `retry`) | `hooks/useActorSearch.js` | search, picker, sign-in |
| Board readers: `ChallengeStandings.load(uri, v)` (+ `standingValue`, `failed`, `retry`), `ChallengePeople.count` (+ `failed`, `retry`), `ChallengeDiscovery.open(...)`, `GroupBoard.score(field, challenge, mine)` (the scoring of `useSpaceLeaderboard`, with your own row from the store) | `hooks/useChallengeStandings.js`, `useChallengePeople.js`, `useChallengeDiscovery.js`, `useSpaceLeaderboard.js` | boards |
| `SupportStatus` (shared reading, `readStatus`, `recheckAfterCheckout` 3/8/15 s) | `hooks/useSupportInfo.js`, `useSupportReturn.js` | You, Settings |

View models in the app target stay thin: they observe the store and these
caches, call these functions with `now`, and perform the effects (store
actions, navigation, toasts, haptics, sheets).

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

### 2026-10-31: refreshed against `origin/main` (efc5032)

Sources: the drift report's 13-1 to 13-20 and the notes the other spec
editors raised for this file, each checked against `origin/main`'s JS read
with `git show` (the `80b1978..origin/main` diffs of every screen, hook,
util and service this slice names: `screens/{friends,profile,groups,challenge,leaderboard,notifications,moderation,achievements,you,settings}`,
`hooks/useOwnRecords`, `useUnliked`, `useThread`, `useFeed`,
`useFriendsFeed`, `useActivityItem`, `useChallengeBlocks`,
`useUserProfile`, `useUserLevel`, `useActorSearch`, `useLeaderboard`,
`useChallengeStandings`, `useChallengePeople`, `useChallengeBoard`,
`useChallengeNotes`, `useYouFollows`, `useLoadRetry`, `useRetryFocus`,
`utils/engagement.js`, `youSettings.js`, `challengeEdit.js`,
`referrals.js`, `shareText.js`, `services/feedService.js`,
`notificationService.js`). Owner decisions applied: parity with the web;
I-1, I-2, I-3, I-4, I-6, I-34, I-35 and I-39 as 00 §8 now states them;
the spaces and groups layer left alone for the later pass. Every quoted
string was copied from `origin/main`'s source; nothing was run (no Swift
was added, and no vector changed).

#### Corrections (old -> new)

1. §2.2 the filter's name `Show check-ins from` -> `Show`; §2.3 the iPad
   rail `Groups and challenges` -> `Groups, challenges and people`; §2.4
   See all's name `See all, groups and challenges` -> `See all groups and
   challenges`; the strip, the rail card and Groups' list say `Start a
   challenge` / `No challenges yet` only once your records are known.
2. §2.5 the failed-with-cards line `Other people’s check-ins didn’t load
   just now.` + Try again -> `ReadFailedLine` `Couldn’t load other
   people’s check-ins.`; Show older gained `Couldn’t load older
   check-ins.` (the button then `Try again`), `Older check-ins need a
   connection.` and the count it brought; the feed reads with the block
   pair and re-reads on reconnect.
3. §2.6 `cardFigures(known:)` -> also `likesKnown:`/`unliked:`, the
   thread's reading only when it didn't fail and was made online; unlike
   through `Unliked`; the gate takes `own` and can say `FOLLOWS_UNKNOWN`;
   the photo delete "the web deletes on one tap" -> the web asks too.
4. §2.7 the thread gained `failed`, `readOnline`, `retry`, the
   reply-shaped placeholder and `Couldn’t load the replies.`; "after a
   post announce nothing extra" -> `Reply sent.` / `Reply saved. It goes
   when you’re back online.`; `allowed` needs a viewer; the follows-unknown
   reason.
5. §2.8 `This check-in can’t be shown` with its two messages -> `This
   check-in didn’t load` (Try again; `Its owner’s server didn’t answer.
   Try again in a moment.`), `This check-in needs a connection` / `It
   opens once you’re back online.`, `This check-in is gone` / `It may have
   been deleted, or the link is wrong.`; blocked by them through
   `BlockedBy` (held while out, failed with Try again); Unblock through
   `unblockAccount`.
6. §1.3 `loadBlockExclusion(viewer, [], localOutgoing: true)` (and the
   same in §2.8, §4.2) -> `loadBlockEdges`, `outgoing` counted until your
   records are known, and every AppView read passing the `ownBlockRead()`
   pair; a failed block read fails the read (blocks fail closed).
7. §2.9 status words gained `Couldn’t search just now.`; `ActorSearch`
   gained `failed` and `retry()`.
8. §2.12 Track this too copies at once -> holds by `TRACK_TOO_WAITS`
   (verbatim table, with the lower-case phrases); §5.6 the tile's name
   and its busy or held look; no action signed out.
9. §4.3 failed `The server didn’t answer. Your notifications are safe; try
   again in a moment.` -> `The social feed didn’t answer just now.`; the
   offline and failed icons; busy Try again and Check again; the days'
   failed line gained Try again; loading only before the first read
   settles.
10. §5.3 More `More: report or block {person}` (and its proposed fix) ->
    `More for {person}: {…}` naming the present actions; Unblock `→
    unblockUser(did)` -> Unblock with Undo (`Unblocked {person}.`,
    `Couldn’t unblock. Try again.`, `Couldn’t block again. Try again.`);
    §19.1 item 3's proposed words -> `This profile isn’t available` / `You
    and this account can’t see each other’s trackers, check-ins or replies
    here.`; §5.2 the incoming-edge read -> `BlockedBy`, reads held until
    it answers; "give it an error path" -> `failed`, `retry`,
    `olderFailed`; §5.5 Check-ins' loading "two skeleton rows" -> the
    feed's two card shapes, and each tab's `Couldn’t load …`; §5.7
    FollowButton's wait and held states (`FOLLOW_WAITS`); §5.8 the lists'
    blocked, held and failed states.
11. §6.4 `rowSubtitle` on one line, truncated -> `rowLine` through
    `ChallengeLine` (the rule wraps, the time stays whole; §6.6 renamed
    too); §6.5 Starting soon after the rail's primary; §6.8 the picker
    gained the failed search with Try again, the hidden status, `To add`
    and its rows' names.
12. §7: Join offered only once your place is known, the foot's Try again,
    the place lines; `Everyone’s standings couldn’t be read just now. This
    is your own figure, from {…}.` -> `Couldn’t load everyone’s standings.
    This is your own figure, from {from}.` / `Everyone’s standings need a
    connection. This is your own figure, from {from}.` (and the two
    without a figure); the people-count line; the "nobody has logged" test
    `(people.answered || board.answered)` -> `AppViewTrust.live &&
    board.answered`; `Level with 2nd` -> `Level with {rank}` (06-5); a
    streak or days board in day words; the band's loading shape; Counted
    with as one row; the rail's name; the invite primary disabled offline
    -> in reach, `Pick someone to invite first.`; the end lock while who
    joined is unknown -> `It can only move later until who has joined can
    be read.`; `leaveModel`'s note; notes' failed and loading states.
13. §8.6 `Share it on Bluesky so people can find it, or send them the
    link.` -> `Share it to Bluesky so people can find it.`; `Share on
    Bluesky` -> `Share to Bluesky`; offline a status line, the primary in
    reach; §8.1 "the web drops them" -> the web seeds invitees; §8.5
    `createChallenge` returns `RepoRecord?`; §8.3 steps slide
    (`flowStep`).
14. §9.3 the proposed `The server didn’t answer. Try again in a moment.`
    -> `The social feed didn’t answer just now. Your own level is below.`;
    the Your level row's own label `Your level: level {n}, {title}, {xp}
    XP. Achievements` -> its visible words.
15. §10.3 `… XP to level {10}.` -> `… XP to {10}.` (`xpToNext` an `Int`);
    the XP note -> `xpDifferenceWords`; the proposed badge sentence ->
    `The badge you wear is public. It shows beside your name wherever your
    level does.`, before the choice; a failed first load ->
    `LoadFailedCard`.
16. §11.4 Agent access "out of scope unless the owner asks" -> built
    (I-39); §11.2 the `agent` row, `blocked`'s `None` only once known,
    `data`'s value only once loaded.
17. §12.4 `{10} trackers now use {everyone}.` (and its proposal) ->
    `engagementAppliedWords`; §12.7 the foot `Close` -> `Done` / `Not
    now`, and the App Review paragraph -> file 24 (I-6); §12.9 `Your
    account is still loading. The file is ready once it has.` ->
    `NotLoadedNote`; §12.10 `Signed in as` on You (a proposed fix) -> the
    web's `handleInHead`.
18. §13.2 followers and following "add" -> built through `useYouFollows`
    with its hedging; the phone supporter badge now shares that row.
19. §14.2 `en-GB` -> `locale:` (the device's); Count again on a failed
    count and its busy rule; the invite post's `tracker` -> `AppWords.name`
    and `AppWords.tagline` (I-2).
20. §15.2 `Photo`, `Add a photo`, `Change photo`, `Remove photo`, `Keep
    the photo`, `Your Bluesky photo shows instead.`, `Bio`, `Leave it empty
    to use your Bluesky bio.`, `Copies your Bluesky name, bio, photo and
    banner here. …`, `… Photos need a connection to upload; your name and
    bio save now and sync later.` -> `Picture`, `Choose a picture`,
    `Choose another picture`, `Remove picture`, `Keep the picture`, `Your
    Bluesky picture shows instead.`, `About you`, `Leave it empty to use
    what your Bluesky profile says.`, `Copies your Bluesky name, picture,
    banner and words about you here. …`, `You’re offline. A picture needs a
    connection to save. The rest saves now and syncs later.` (and the
    banner's `Choose a banner` / `Choose another banner`), I-35.
21. §17.2 loading "while the store loads" -> by your own records, and
    `Your blocks didn’t load` with Try again.
22. §19.1 items 1 to 17, 19, 20 and 24 marked fixed or decided on the web,
    18, 21, 22, 23 and 25 re-checked and still open there, 26 left to the
    spaces pass; §19.2 Q1, Q2, Q3, Q5 and Q6 decided.
23. §20 `rowSubtitle` -> `rowLine`; `Engagement` gained `needsViewerEdge`,
    `FOLLOWS_UNKNOWN`, `FOLLOW_WAITS`; new rows `OwnRecords`,
    `TrackThisToo.waits`, `AgentInstructions`; `YouSettings` gained
    `xpDifferenceWords`, `engagementAppliedWords` and the agent words;
    `SocialCaches.blockedBy` -> `blockEdges`, plus `unliked`.

#### Added

- §1.2 the signed-out public pages and `RecordURIState`; §1.3 own records,
  `BlockedBy`, `unblockAccount`, the failed-read rule, signed out; §1.4
  `ReadFailedLine`, `ShowOlder`, `FeedSkeleton`, `UnresolvedLinkView`,
  `OwnUnknownView` and `StoreRetry`, `LoadFailedCard`, `NotLoadedNote`,
  with the reuse of file 12's `MissingRecordView` and `TryAgainButton`.
- The signed-out rows (13-19, I-3): §2.6, §2.7, §2.8, new §5.9 and §7.15,
  §7.13's visitor words, §7.12's read-only notes.
- §1.3 and §7.2: `AppViewTrust` as the app's one AppView signal and
  `ChallengeReads.read` as the one challenge read, which file 11 §3.6 and
  §3.8 use.
- §2.6 `metaInHeading` on a profile's cards; §10.2 `Leveling.derive(…,
  now:)` recomputed at the day's change; §11.4 Settings' headings over
  lists; §15.2 item 9, a focused field shown whole.

#### Skipped, and why

- The spaces and groups layer (owner: a later pass rewrites it): 13-7's
  group-page words (`Adding people needs a connection.`, `Naming it needs
  a connection.`, `Deleting the group needs a connection.`, `Removing them
  needs a connection.`, `Name it (needs a connection)`, `Its standings need
  a connection.`, `Its challenges need a connection.`, `The members need a
  connection.`, `Nobody in the group has joined it yet.`, `Nothing running
  yet.`, `Only the group’s owner can see who’s in it.`) and the rest of
  §6.6, §6.7 and §16 (including §16's quote of the old `notEncrypted`
  constant, now I-1's); 13-8's group standings words (`Couldn’t load the
  group’s standings.` / `The group’s standings need a connection.`) and
  the invite sheet's space words (`Adding people needs a connection.`,
  `Pick someone to add first.`); New challenge's group-name placeholder,
  which main drops; the signed-out challenge in a space (`members`,
  `remoteSpaceWhy('signedout')`), only pointed at in §7.13. §6.6 got only
  the `rowLine` rename, so §20 stays true.

#### Where the drift report was wrong or loose (checked against main)

- 13-8's unavailable words are not replacements: §7.13's signed-in words
  are unchanged on main; `This challenge needs a connection` / `It opens
  once you’re back online.` and `It may have been deleted, or the link is
  wrong.` are the visitor's, and `This challenge can’t be shown` only the
  signed-out space case. Applied that way.
- 13-2's `No replies yet.` belongs to the signed-out thread only; signed
  in, a thread with no replies draws no such line.
- 13-3's `Loading the check-in` and 13-6's `Their trackers are coming
  online` were already in this file; 13-8's `Loading your place` is the
  band's hidden loading words, not the foot's.

#### For other files

- New app-target files for 00 §4.3: `Friends/FeedSkeleton.swift`,
  `Friends/ReadFailedLine.swift`, `Friends/ShowOlder.swift`,
  `Friends/UnresolvedLinkView.swift`, `Friends/Unliked.swift`,
  `Groups/ChallengeLine.swift`, `Groups/OwnUnknownView.swift`,
  `You/LoadFailedCard.swift`, `You/YouFollowsModel.swift`,
  `Settings/AgentAccessSheet.swift`, `Settings/NotLoadedNote.swift`.
- Cross-spec conflict 8 above narrows: file 03 owns `UserLevelCache`, and
  this file calls its `level(for:)` → `(level, failed)` as 03 declares.

#### Residual concerns

- The 2026-10-20 concern that this file's p618 copies were proposals is
  closed: they are now the web's shipped words, except where §19.1 says
  an item is still open.
- Focus after a Try again that takes its own button away goes to the
  screen's title here (the web sends it to `<main>`); the exact VoiceOver
  mechanism is left to each screen.
- Layout numbers new in this pass (the band's loading shape, the
  placeholders) were read from the CSS modules, not from artboards (none
  draws them).

#### Verification pass (same day)

Every hunk of `git diff 42b6ecb~1` for this file was checked against
`origin/main` with `git show` (`Friends.jsx`, `ReadFailed.jsx`,
`useOlder.js`, `FeedSkeleton.jsx`, `UnresolvedLink.jsx`, `GroupsStrip.jsx`,
`FriendCard.jsx`, `FeedThread.jsx`, `Activity.jsx`, `FindPeople.jsx`,
`PeopleSearch.jsx`, `trackToo.js`, `Profile.jsx`, `PublicTiles.jsx`,
`FollowButton.jsx`, `Groups.jsx`, `OwnUnknown.jsx`, `PeoplePicker.jsx`,
`NewChallenge.jsx`, `Challenge.jsx`, `JoinSheet.jsx`, `InviteSheet.jsx`,
`Notes.jsx`, `Leaderboard.jsx`, `Achievements.jsx`, `LevelCard.jsx`,
`Notifications.jsx`, `You.jsx`, `LoadFailed.jsx`, `SettingsRows.jsx`,
`AgentSheet.jsx`, `NotLoadedNote.jsx`, `Blocked.jsx`, `Invites.jsx`,
`EditProfile.jsx`, and the hooks and utils they call). All 112 quoted
strings checked were found verbatim in `src/` (the picture and banner button words
as `EditProfile.jsx`'s `Remove ${what}` / `Choose a ${what}` templates, the
agent space line as `agentSpaceWords`'). The cited 02, 03, 05, 06, 10, 11,
12 and 24 names exist as cited. No spaces-layer text changed beyond the
`rowLine` rename in §6.6 and the parenthesis on the group card's link in
§2.4 (the port's behaviour there is unchanged). No [A] or [B] item of 13-1
to 13-19 was missed. Corrected here:

- §1.3 what marks `AppViewTrust` live: the list now has every
  `markAppViewLive()` caller on the web (Home's Following, Discover and a
  profile's week among the feed pages, another entry's counts, a referral
  count, or your level row at 0).
- §2.7 `likeCountWithLocal` is called with file 06's Swift signature
  (`likeCount:likedByMe:uri:likes:known:unliked:`), not the JS one.
- §1.1 `Unliked.swift` is the face of `SocialCaches.unliked` (§1.3, §20),
  so the set has one home and goes at sign-out.

### 2026-11-01: spaces and groups (pass 2, D-24, D-25)

Re-specified against this branch's web code (the working tree on
`claude/gracious-clarke-i18xpk`, read while waves 6b and 6c were landing):
`screens/groups/{Groups,GroupPage,HeardFrom,NewGroup,NewChallenge}.jsx`,
`screens/shared/SpaceLinkConfirm.jsx`, `screens/settings/Spaces.jsx`,
`screens/challenge/{Challenge,InviteSheet,Notes}.jsx`,
`screens/friends/{GroupsStrip,Activity,Friends,ReadFailed}.jsx`,
`settings/SettingsRows.jsx` (the support sheet), `hooks/useGroups.js`,
`useActivityItem.js`, `useChallengeList.js`, `useChallengeRecord.js`,
`useSpaceSettings.js`, `useFriendsGroups.js`, `useLeveling.js`,
`utils/spacesView.js`, `groups.js`, `friendsGroups.js`, `youSettings.js`,
`constants/spaces.js`, and `state/spaceStore.js` for the store's toasts. The
Swift store names are 02 §3.8's `SpaceStore` (`linkState`, `confirmLink`,
`writableGroups`, `closedCode`, `setHostedLookup`, `refreshHosted(Group)`,
`addAppToGroup`, `joinGroup`, `deleteMyData`, `openGroup`, `visit`), the
words are `SpacesView`'s (06), and the new views are 00 §4.3's
`Groups/HeardFromView.swift` and `Shared/SpaceLinkConfirmView.swift`.

Replaced (each section rewritten, not appended):

- §6.2 to §6.7: both kinds of group. The rows (`groupListLine`, the closed,
  host-down and not-added lines, member counts only from whole reads), the
  list states (`groupsListState`), the group host lookup, the one privacy
  note (`groupsNoteLead`); the group page by `useGroup`'s status (confirm,
  invitee and Join, refused by code with Delete what I wrote, didn't open),
  the hosted block (waiting, unreached with a busy Try again, stuck with Add
  [App name] again that keeps focus, not added), partial boards
  (`HeardFromView`, one page line `partialGroupPageWords`), members read in
  part, added-not-joined, Copy invite link with `inviteSend`, the owner's
  sheets and their offline lines; New group's order (space, name, members)
  and its lede and half-made words.
- §7: SpacesOff and the link confirm before any read, `readState`'s `unread`,
  the eyebrow's `Group`, Counted with's `A private group`, partial standings
  (`HeardFromView`), a closed group's `closedGroupWords` with no Try again in
  Standings and Notes, the hosted standings lead, invite modes (`add`,
  `link`, none), Join and Invite never in a closed group, the signed-out
  space row.
- §8: `writableGroups`, `pickedGroupLead`, people only for a group you made
  or a new one, `createNeedsNet`/`createNetWords` and the offline line above
  Create, `createGroupSteps` and its half-made toasts, Copy invite link on
  the done page, the done lede offline.
- §16: the five gate reasons, the lookup setting and its states, the
  groups list states, `wildcardWords`, the held line, the lead before the
  constant.
- §2.4 (both kinds in the strip, `stripGroups`, `groupTileWords`, the
  standings lead), §2.5 (the 15 s deadline, Following's own `hasMore`, the
  follows-known rule), §2.8 (the activity page's confirm, gate, refusal and
  cut words), §10.2 to §10.3 (the max rule; the removed "hasn’t counted
  your latest" branch), §12.7 (the supporter status states).
- Pass 1's skipped 13-7 and 13-8 words are in (§6.6, §7.6, §7.10). `Only the
  group’s owner can see who’s in it.` is gone from the web (members are
  published, so anyone in the group reads them) and from this file.

Facts not exercised: no Swift was compiled and no harness or check script
was run; every string was copied from the source as it stood when read.
Several lines were still moving in the code round (wave 6b E1, E4 to E6;
wave 6c G1 to G4): where the code had landed, the spec follows it; the
report lists each.

### 2026-11-01: final sweep (working tree over `a1a2ca3`)

Against the final code sweep's working tree over `a1a2ca3` (S1 to S8, uncommitted when read on 2026-11-01; its line numbers are cited as that tree has them). Changed: the thread's gate passes the viewer (S1); the
Activity, Challenge and signed-out lines word an Open Social group `a group`
(S2); the join sheet's lock takes `groupOfferWhy`'s `gate` and `covered`,
with the four new lines (S3, S7); Counted with reads the tracker page's Who
can see it word through `trackerVisibility`, so a group opened to anyone is
`Open to anyone` (S5); §1.3 adds `spaces: true` for your challenges, read by
Your challenges, a challenge's page and the Friends strip (S6); `eyebrowFor`
takes `isOpen` (00 §5); the Agent sheet's line uses the list form, which
the web passes since `a1a2ca3`; the wave 6e notes name `a1a2ca3`.
`check-groups` (111), `check-friends` (60) and `check-store` (271) pass on
that tree. No Swift was compiled.
